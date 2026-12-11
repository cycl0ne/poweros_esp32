// SPDX-License-Identifier: MIT
//! WriteVideoFrame: a frame of a film encoded and written.

const sdk = @import("sdk");
const vc = sdk.videocodec;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _writer = @import("_writer.zig");

/// Encodes a frame and writes it into the film.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteVideoFrame(base: *VideoCodecBase, writer: *vc.VideoWriter, frame: *const vc.VideoFrame) i32
/// ```
///
/// SINCE: 1.15. LVO -80.
///
/// INPUTS:
/// - `writer`: what OpenVideoWriter made.
/// - `frame`: the frame, as DecodeVideoFrame hands one out: its `picture`
///   NV12 or I420 in 8 bits, its numbers meaning what the writer was
///   opened with; `width` and `height` the film's; `time` when it is
///   shown, in microseconds, read where the writer takes the frames'
///   times (`VCA_FrameTimes`). `number` and `private` are not read.
///
/// RESULT:
/// VCERR_OK. A frame refused, the film as it was: VCERR_UNSUPPORTED for
/// one of another size, layout or depth; VCERR_CORRUPT for a time not
/// after the frame before's. What broke the film, answered by every call
/// after it: VCERR_WRITE when the file could not be written,
/// VCERR_NOMEMORY, or the encoder's error.
///
/// BEHAVIOR:
/// The frame is encoded, and every packet the encoder has ready is
/// written into the file, in the order they are decoded. An encoder that
/// holds frames back writes their packets later; CloseVideoWriter writes
/// the last of them.
///
/// CONTEXT:
/// - Waits: yes, on the file.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process for a file; a task will do with MDA_WriteFunc.
///
/// OWNERSHIP:
/// The frame is the caller's again when the call returns: a frame
/// DecodeVideoFrame lent is given back with ReleaseVideoFrame after it.
///
/// NOTES:
/// A frame of software decoders is I420, a chip's NV12: either is taken
/// as it is. h264.vcodec codes a frame in the call - on the caller's core
/// and a worker task on each other core `VCA_Cores` allows - and writes
/// its packet before it returns.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoWriter`, `WriteVideoPicture`, `CloseVideoWriter`,
/// `DecodeVideoFrame`
///
/// EXAMPLES:
/// ```zig
/// var frame: vc.VideoFrame = .{};
/// while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) {
///     const written = vcb.WriteVideoFrame(copy, &frame);
///     vcb.ReleaseVideoFrame(film, &frame);
///     if (written != vc.VCERR_OK) break;
/// }
/// ```
pub fn WriteVideoFrame(_: *VideoCodecBase, writer: *vc.VideoWriter, frame: *const vc.VideoFrame) i32 {
    return _writer.send(_writer.of(writer), frame);
}
