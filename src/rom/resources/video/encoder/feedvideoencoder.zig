// SPDX-License-Identifier: MPL-2.0
//! FeedVideoEncoder: one picture into an encoder.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const Backend = encoding.Backend;

/// Feeds an encoder one picture.
///
/// SYNOPSIS:
/// ```zig
/// fn FeedVideoEncoder(vb: *VideoBase, encoder: *VideoEncoder,
///     picture: *const VideoEncPicture) u32
/// ```
///
/// SINCE: 1.14. LVO -48.
///
/// INPUTS:
/// - `encoder` - the encoder.
/// - `picture` - the picture's planes in the encoder's format, its time
///   and kind; where the chip does not write the headers, its slice
///   header - or AV1's frame header - as bits with the places of the
///   fields the chip fills in, and the units to put in front of it (see
///   VideoEncPicture).
///
/// RESULT:
/// VDERR_OK; VDERR_FULL when every place for a picture holds one the
/// chip has not finished, or whose packet was not received - a
/// ReceiveVideoPacket makes room, then the picture is fed again - and on
/// the VideoCore's firmware also when every packet is lent and the
/// firmware has more (a ReleaseVideoPacket first), or after
/// FlushVideoEncoder while packets are still to be received;
/// VDERR_UNSUPPORTED for a picture the encoder does not take - a plane
/// missing, a pitch narrower than a row, no slice header where the chip
/// wants one, a slice kind other than I or P, a slice header longer
/// than the chip copies, an AV1 frame the chip does not code (see
/// below), a quantiser past the codec's; VDERR_CORRUPT for a slice
/// header whose marks do not lie inside it in order, or whose kind is
/// not the one `kind` asks for, or a picture that refers to the one
/// before where there is none; or the error the encoder stopped on
/// before (on the firmware
/// VDERR_CORRUPT when it reported an error or did not answer in time,
/// VDERR_NO_ENGINE when its service closed).
///
/// BEHAVIOR:
/// The picture's planes are copied into memory the chip reads - an I420
/// picture's two colour planes interleaved on the way, into NV12 - and
/// the rows past its bottom, up to the size coded, repeat its last row.
/// The units to go in front of it are copied too. The chip is handed
/// the picture to encode and the call returns: ReceiveVideoPacket waits
/// for it.
///
/// A picture with a slice header is the kind its header says: an IDR
/// unit is a key picture, which refers to nothing; otherwise an I or a P
/// picture, a P picture referring to the last picture that is a
/// reference (H.264's nal_ref_idc not 0; in H.265 every unit but
/// TRAIL_N). VEPIC_KEY and VEPIC_NOT_KEY are checked against it. Under
/// VERC_CQP a picture's `qp` other than 0 codes it at that quantiser,
/// its slice header's slice_qp_delta written by the chip to match. A
/// P010 picture's planes are copied as they are, their samples at the
/// top of their 16 bits.
///
/// An AV1 frame (SINCE 1.18) is a frame OBU, shown: a key frame, or an
/// inter frame referring to the frame before it, which it takes its CDFs
/// from (primary_ref_frame LAST_FRAME's) unless it is error resilient,
/// when it starts from the default ones. Every frame is a reference, and
/// one with disable_cdf_update, an intra-only frame, a frame shown again
/// or one not shown is VDERR_UNSUPPORTED. The chip writes the OBU's
/// size, the parts the marks name - from its own quantisers, loop
/// filter, CDEF and tiles - and the tile group; its `qp` is a qindex.
///
/// On the VideoCore's firmware, which writes the headers itself, the
/// picture's `slice` and `units` are not read and its `qp` neither: the
/// picture is copied into one of the firmware's input buffers, in its
/// layout, and handed over, waiting while every buffer is with the
/// firmware and nothing is to be received first. VEPIC_KEY has the
/// firmware asked for a key picture first; otherwise its period of key
/// pictures decides. A picture fed after FlushVideoEncoder's packets
/// were all received starts the stream again: a key picture.
///
/// CONTEXT:
/// - Waits: yes, for the chip to take the command; on the VideoCore's
///   firmware for an input buffer, 3 seconds at the most.
/// - Interrupts: no.
/// - Locks: the resource's, around the chip. - Process: a Task will do.
///
/// OWNERSHIP:
/// Everything `picture` points at is copied: the caller's again when the
/// call returns.
///
/// NOTES:
/// A stream starts with a key picture. The headers a picture's slice
/// header is written against - its SPS and PPS - must say what
/// GetVideoEncoderInfo says. AV1's sequence header must say the size,
/// profile, level and bits it says, 64 x 64 superblocks, CDEF, and none
/// of filter intra, the intra edge filter, inter-intra, masked or
/// distance-weighted compound, warped motion, the dual filter, motion
/// vectors from references, superres or loop restoration; screen
/// content tools 0.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReceiveVideoPacket`, `GetVideoEncoderInfo`, `FlushVideoEncoder`
///
/// EXAMPLES:
/// ```zig
/// while (vb.FeedVideoEncoder(enc, &picture) == video.VDERR_FULL) {
///     if (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
///         write(&packet);
///         vb.ReleaseVideoPacket(enc, &packet);
///     }
/// }
/// ```
pub fn FeedVideoEncoder(vb: *VideoBase, encoder: *types.VideoEncoder, picture: *const types.VideoEncPicture) u32 {
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    return Backend.feed(encoding.of(encoder), picture);
}
