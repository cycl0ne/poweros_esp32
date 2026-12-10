// SPDX-License-Identifier: MIT
//! CloseMediaWriter: a file being written finished and closed.

const sdk = @import("sdk");
const media = sdk.media;
const MediaBase = @import("../media_base.zig").MediaBase;
const _writer = @import("_writer.zig");

/// Finishes a file being written, closes it and frees the writer.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseMediaWriter(base: *MediaBase, writer: ?*media.MediaWriter) i32
/// ```
///
/// SINCE: 1.13. LVO -68.
///
/// INPUTS:
/// - `writer`: what OpenMediaWriter made, or null.
///
/// RESULT:
/// MERR_OK when the whole file was written; else the first error the
/// writing met - MERR_WRITE, MERR_NOMEMORY - or MERR_WRITE when the file
/// made would not close.
///
/// BEHAVIOR:
/// What is held is written - an MP4's last fragment, a Matroska file's
/// last cluster - then the file's index at its end: an MP4's `mfra`, a
/// Matroska file's cues. Where the file can go back, what was known only
/// at the end is put in its place: an MP4's length, a Matroska file's
/// length and the sizes of its segment and its last cluster. A writer
/// with no packet written still writes the file's head: a file of
/// tracks without packets.
///
/// After an error nothing more is written: what was written before stays
/// - an MP4's fragments up to the failure can be read.
///
/// CONTEXT:
/// - Waits: yes, on the file.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process for a file; a task will do with MDA_WriteFunc.
///
/// OWNERSHIP:
/// The writer is gone after the call, whatever it answers. A file made
/// with MDA_Name is closed; a handle the program gave (MDA_FileHandle)
/// is still the program's, its place past the container's end.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenMediaWriter`, `WriteMediaPacket`
///
/// EXAMPLES:
/// ```zig
/// const done = mb.CloseMediaWriter(copy);
/// if (done != media.MERR_OK) _ = Printf(dl, "%s\n", .{mb.MediaErrorText(done)});
/// ```
pub fn CloseMediaWriter(_: *MediaBase, writer: ?*media.MediaWriter) i32 {
    const public = writer orelse return media.MERR_OK;
    const own = _writer.writerOf(public);
    var result = _writer.moduleOf(own).?.CloseContainerWriter(own);
    _ = _writer.flush(own);
    if (own.failed != media.MERR_OK) result = own.failed;
    if (!_writer.destroy(own) and result == media.MERR_OK) result = media.MERR_WRITE;
    return result;
}
