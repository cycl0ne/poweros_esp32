// SPDX-License-Identifier: MIT
//! WriteMediaPacket: a packet of a track written.

const sdk = @import("sdk");
const media = sdk.media;
const MediaBase = @import("../media_base.zig").MediaBase;
const _writer = @import("_writer.zig");

/// Writes a packet of a track into a file being written.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteMediaPacket(base: *MediaBase, writer: *media.MediaWriter, track: u32, packet: *const media.MediaPacket) i32
/// ```
///
/// SINCE: 1.13. LVO -64.
///
/// INPUTS:
/// - `writer`: what OpenMediaWriter made.
/// - `track`: the track, as AddMediaTrack numbered it.
/// - `packet`: the packet, as ReadMediaPacket describes one: its bytes,
///   coded, `MPKT_KEY` on one a decoder can start at, when it is shown
///   (`pts`) and decoded (`dts`) in microseconds - below 0 for priming -
///   and how long it lasts (`duration`); and `padding_ns`, which a
///   Matroska file keeps with the block, and an MP4 - a track's last
///   packet's, where its length is not given - as its edit's length,
///   where the file can go back (mp4.container 1.6). `index` and `ticks`
///   are not looked at.
///
/// RESULT:
/// MERR_OK; MERR_NOTRACK for a track not added; MERR_WRITE when the
/// bytes could not be written, MERR_NOMEMORY - each kept, and answered by
/// every call after it.
///
/// BEHAVIOR:
/// Each track's packets are handed in the order they are decoded; the
/// tracks side by side, by when they are decoded, as a reader hands them
/// out. The first packet fixes the tracks and writes the file's head.
///
/// An MP4's packets are held until their fragment is written: when a key
/// picture of the first track of pictures begins the next - for a file of
/// sound alone, after two seconds - or when the fragment has 8 MiB. Its
/// times are counted in the track's ticks: a time made of ticks by a
/// reader is turned back into the very ticks. A track whose decode times
/// go back - a Matroska file's pictures, which keep only when each is
/// shown - is given decode times of its own from when its pictures are
/// shown, and an edit that starts it at its first.
///
/// A Matroska file's packets are written as they come, a block each, in
/// clusters that begin at the first track of pictures' key pictures - or
/// every two seconds - each block at its time to the millisecond.
///
/// CONTEXT:
/// - Waits: yes, on the file.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process for a file; a task will do with MDA_WriteFunc.
///
/// OWNERSHIP:
/// The bytes are copied or written: the packet is the caller's again when
/// the call returns.
///
/// NOTES:
/// A packet a reader handed out can be written as it is, before the
/// track's next is read.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddMediaTrack`, `CloseMediaWriter`, `ReadMediaPacket`
///
/// EXAMPLES:
/// ```zig
/// var packet: media.MediaPacket = .{};
/// while (mb.ReadMediaPacket(film, info.video, &packet) == media.MERR_OK) {
///     const wrote = mb.WriteMediaPacket(copy, picture_track, &packet);
///     if (wrote != media.MERR_OK) break;
/// }
/// ```
pub fn WriteMediaPacket(_: *MediaBase, writer: *media.MediaWriter, track: u32, packet: *const media.MediaPacket) i32 {
    const own = _writer.writerOf(writer);
    if (own.failed != media.MERR_OK) return own.failed;
    if (track >= own.track_count) return media.MERR_NOTRACK;
    own.started = true;
    const result = _writer.moduleOf(own).?.WriteContainerPacket(own, track, packet);
    if (result != media.MERR_OK) return _writer.fail(own, result);
    return media.MERR_OK;
}
