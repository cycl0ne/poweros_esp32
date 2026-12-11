// SPDX-License-Identifier: MIT
//! CloseVideoWriter: a film being written finished - what its encoders
//! held back written, both tracks' packets in order - and its file
//! closed.

const sdk = @import("sdk");
const media = sdk.media;
const vc = sdk.videocodec;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _writer = @import("_writer.zig");

/// Writes what the encoders held back, finishes and closes the film's
/// file, and frees the writer.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseVideoWriter(base: *VideoCodecBase, writer: ?*vc.VideoWriter) i32
/// ```
///
/// SINCE: 1.15. LVO -92.
///
/// INPUTS:
/// - `writer`: what OpenVideoWriter made, or null.
///
/// RESULT:
/// VCERR_OK, or the first error that broke the film - an encoder's, or
/// VCERR_WRITE, VCERR_NOMEMORY from its file - which is what the file
/// lacks. VCERR_OK for null.
///
/// BEHAVIOR:
/// The pictures' encoder is told the film ended, and the sound's that
/// the sound did, where `WriteVideoSound` did not say so; the packets
/// they held back, and those that waited for the other track, are
/// written in the order they are decoded. The encoders are closed, and
/// the pictures' module with it, to be expunged once nothing has it open.
/// The file is finished as media.library's CloseMediaWriter finishes one
/// - an MP4's last fragment, the index of its fragments and its sound's
/// length, a Matroska file's cues - and closed where the writer made it
/// (VCA_Name). A film that broke on the way is finished as well, with
/// what it got.
///
/// CONTEXT:
/// - Waits: yes, on the file.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process for a file; a task will do with MDA_WriteFunc.
///
/// OWNERSHIP:
/// Everything the writer had is freed. A file handle given with
/// VCA_FileHandle is the program's again, still open.
///
/// NOTES:
/// A film without a frame is a file of its head alone: a track of
/// pictures that has none.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoWriter`, `WriteVideoFrame`, `GetVideoWriterInfo`
///
/// EXAMPLES:
/// ```zig
/// const done = vcb.CloseVideoWriter(copy);
/// if (done != vc.VCERR_OK) _ = Printf(dl, "%s\n", .{vcb.VideoErrorText(done)});
/// ```
pub fn CloseVideoWriter(_: *VideoCodecBase, writer: ?*vc.VideoWriter) i32 {
    const film = _writer.of(writer orelse return vc.VCERR_OK);
    const sys = film.sys;
    if (film.broken == vc.VCERR_OK) {
        // The end, and what the encoder held back.
        while (true) {
            const sent = film.vb.SendVEncoderFrame(film.encoder, null);
            if (sent == vc.VCERR_FULL) {
                if (_writer.drain(film) != vc.VCERR_OK) break;
                continue;
            }
            if (sent == vc.VCERR_OK) _ = _writer.drain(film);
            break;
        }
    }
    if (film.broken == vc.VCERR_OK) _ = _writer.endSound(film);
    // What still waits, in order - as much as the file takes.
    _ = _writer.finish(film);
    _writer.dropHeld(film);
    _writer.closeSound(sys, &film.sound);
    film.vb.CloseVEncoder(film.encoder);
    sys.CloseLibrary(film.lib);
    const closed = film.mb.CloseMediaWriter(film.file);
    sys.CloseLibrary(film.media_lib);
    const result = if (film.broken != vc.VCERR_OK) film.broken else if (closed != media.MERR_OK) _writer.fromMedia(closed) else vc.VCERR_OK;
    sys.FreeVec(film.planes);
    sys.FreeVec(film);
    return result;
}
