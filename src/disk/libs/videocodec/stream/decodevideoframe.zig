// SPDX-License-Identifier: MIT
//! DecodeVideoFrame: the next frame to be shown.

const sdk = @import("sdk");
const vc = sdk.videocodec;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _stream = @import("_stream.zig");
const _codec = @import("../codec/_codec.zig");
const _ahead = @import("../ahead/_ahead.zig");

/// Hands out the next frame in the order frames are shown.
///
/// SYNOPSIS:
/// ```zig
/// fn DecodeVideoFrame(base: *VideoCodecBase, stream: *vc.VideoStream, frame: *vc.VideoFrame) i32
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `stream`: what OpenVideoStream made.
/// - `frame`: where the frame goes.
///
/// RESULT:
/// VCERR_OK and the frame in `frame`; VCERR_END when every frame has been
/// handed out; VCERR_BUSY with VIDEO_HELD_FRAMES frames held; VCERR_CORRUPT
/// for a picture the decoder stopped on - called again, it goes on with
/// the next; VCERR_UNSUPPORTED, VCERR_READ, VCERR_NOMEMORY.
///
/// BEHAVIOR:
/// The picture track's packets are decoded until the next frame comes
/// out: the codec module's decoder is sent them a packet at a time while
/// it wants more, and hands out its frames in the order they are shown -
/// the chip's fed a picture at a time, a Motion JPEG picture unpacked into
/// its planes. A frame due before what the film presents, or before the
/// key frame a seek landed on, is passed over. At the end of the track the
/// decoder hands out the frames it still holds back, and then VCERR_END.
/// A decoder that refuses the stream before its first frame - the chip
/// and 10-bit H.264 - gives way to the next module that decodes the codec,
/// which starts at the key frame again (SINCE 1.4, and since 1.10 also
/// when it refuses a packet sent; not for a film read through a
/// function). The frame's `time` is when it is due, and `number`
/// counts the frames handed out since the stream was opened or moved.
///
/// Where the container crops the pictures (SINCE 1.22: a Matroska
/// file's PixelCrop, an MP4's clean aperture, media.library's
/// `MediaTrack.crop_left` ...), the frame is the part shown - its width
/// and height that much less, its planes starting at the part's top
/// left, at the left and the top by whole pairs of pixels -, as a film
/// whose stream is coded larger than its pictures is shown at its own
/// size: AV1 from an AMD graphics device's encoder, coded 64 columns at
/// a time.
///
/// A stream opened with VCA_DecodeAhead (SINCE 1.14) has its pictures
/// decoded by a process of the library's into a queue: the frame is
/// taken from its front, and the call waits only while it is empty - for
/// the frame being decoded. The process decodes the next as soon as there
/// is room. What the decoder said instead of a frame - the end, an error -
/// comes through the queue in its place; after the end, or an error the
/// decoder does not go past, the call says it again until a seek.
///
/// CONTEXT:
/// - Waits: yes, on the file and the chip - decoded ahead, for the next
///   frame while none is ready.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process for a file; a task will do with VCA_Memory (SINCE
///   1.18) and VCA_ReadFunc, or when the pictures are decoded ahead.
///
/// OWNERSHIP:
/// The frame's planes are the decoder's, lent until ReleaseVideoFrame
/// gives them back; they do not change while lent. The pictures are
/// asked for by one task at a time, which may be another than the one
/// that decodes the sound.
///
/// NOTES:
/// The chip decodes 1080p H.264 at about 150 frames a second. Motion JPEG
/// is decoded on the calling task, about a second for a 1080p picture on
/// the VisionFive 2: for small pictures. A frame decoded ahead costs the
/// decoder a frame's memory for each place in the queue.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReleaseVideoFrame`, `SeekVideo`, graphics' `WriteYUVPixelArray`
///
/// EXAMPLES:
/// ```zig
/// var frame: vc.VideoFrame = .{};
/// while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) {
///     waitUntil(frame.time);
///     _ = gfx.WriteYUVPixelArray(rp, &frame.picture, 0, 0, &.{ .x = 0, .y = 0, .w = frame.width, .h = frame.height });
///     vcb.ReleaseVideoFrame(film, &frame);
/// }
/// ```
pub fn DecodeVideoFrame(base: *VideoCodecBase, stream: *vc.VideoStream, frame: *vc.VideoFrame) i32 {
    const s = _stream.of(stream);
    var slot: u32 = 0;
    if (s.ahead) |ahead| {
        if (_stream.heldCount(s) >= _stream.held_frames) return vc.VCERR_BUSY;
        const result = _ahead.take(ahead, frame, &slot);
        if (result != vc.VCERR_OK) return result;
    } else {
        slot = _stream.freeSlot(s) orelse return vc.VCERR_BUSY;
        const result = _codec.decode(s, frame, slot);
        if (result != vc.VCERR_OK) return result;
    }
    _stream.tellColours(base, &s.picture, &frame.picture);
    _stream.cropFrame(&s.picture, frame);
    s.held[slot] = true;
    frame.number = s.number;
    frame.private = .{ slot + 1, _stream.frame_mark, 0 };
    s.number += 1;
    return vc.VCERR_OK;
}
