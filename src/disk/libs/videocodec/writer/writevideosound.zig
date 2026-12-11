// SPDX-License-Identifier: MIT
//! WriteVideoSound: a piece of a film's sound coded and put beside its
//! pictures.

const sdk = @import("sdk");
const vc = sdk.videocodec;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _writer = @import("_writer.zig");

/// Codes samples into the sound track of a film being written, or ends
/// the sound.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteVideoSound(base: *VideoCodecBase, writer: *vc.VideoWriter, samples: ?[*]const i16, frames: u32) i32
/// ```
///
/// SINCE: 1.16. LVO -96.
///
/// INPUTS:
/// - `writer`: what OpenVideoWriter made with `VCA_SoundRate`.
/// - `samples`: 16-bit samples, the channels interleaved, at the rate and
///   in the channels the writer was opened with - as `DecodeVideoSound`
///   hands them out - or null for the end of the sound.
/// - `frames`: how many frames `samples` holds; any number, 0 too.
///
/// RESULT:
/// VCERR_OK. VCERR_NOSOUND for a writer opened without sound, VCERR_END
/// for samples after the end - the film as it was. What broke the film,
/// answered by every call after it: VCERR_WRITE when the file could not
/// be written, VCERR_NOMEMORY, or the encoder's error (VCERR_CORRUPT).
///
/// BEHAVIOR:
/// The sound is one stream from the film's start: its first frame is
/// heard when the first picture is shown, and each frame after it
/// 1 / rate of a second later - whatever times the pictures carry, so a
/// program converting a film whose pictures begin late leaves out the
/// sound before them. The samples are coded by audiocodec.library's
/// encoder - AAC: a packet every 1024 frames, the first after 1024 frames
/// of priming, which the track's edit leaves out - and each packet is
/// written beside the pictures, the two tracks' packets in the order they
/// are decoded. A track's packets wait for the other's while that one
/// may still bring an earlier packet, up to a second of their own; past
/// that they are written all the same, and the file stays right.
///
/// The end (null) codes the last frames, filled up with silence to a
/// whole packet that says how much of it is played, and writes what the
/// encoder held back; the pictures after it go to the file as they come.
/// `CloseVideoWriter` ends a sound that was not ended.
///
/// CONTEXT:
/// - Waits: yes, on the file.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process for a file; a task will do with MDA_WriteFunc.
///
/// OWNERSHIP:
/// The samples are the caller's again when the call returns. A packet
/// waiting for the other track is a copy, the writer's, freed when it is
/// written or with the writer.
///
/// NOTES:
/// A program decoding a film hands the sound up to each frame's end after
/// the frame - `DecodeVideoSound` for `rate * frame duration` frames -
/// so neither track waits long for the other. The sound's own length is
/// kept to the frame: an MP4's edit says how much of its last packet is
/// played where the file can go back, a Matroska file's last block says
/// it with its padding.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoWriter`, `WriteVideoFrame`, `CloseVideoWriter`,
/// `DecodeVideoSound`
///
/// EXAMPLES:
/// ```zig
/// var samples: [1024 * 2]i16 = undefined;
/// const got = vcb.DecodeVideoSound(film, &samples, 1024);
/// if (got > 0) {
///     const wrote = vcb.WriteVideoSound(copy, &samples, @intCast(got));
///     if (wrote != vc.VCERR_OK) return wrote;
/// } else {
///     _ = vcb.WriteVideoSound(copy, null, 0);
/// }
/// ```
pub fn WriteVideoSound(_: *VideoCodecBase, writer: *vc.VideoWriter, samples: ?[*]const i16, frames: u32) i32 {
    const film = _writer.of(writer);
    if (film.broken != vc.VCERR_OK) return film.broken;
    const encoder = film.sound.encoder orelse return vc.VCERR_NOSOUND;
    if (film.lines[_writer.sound_line].ended) return vc.VCERR_END;
    const given = samples orelse return _writer.endSound(film);
    const acb = film.sound.acb.?;
    const channels: usize = film.sound.info.channels;
    var at: u32 = 0;
    while (at < frames) {
        const took = acb.EncodeAudio(encoder, given + @as(usize, at) * channels, frames - at);
        if (took < 0) return _writer.broke(film, _writer.fromAudio(took));
        at += @intCast(took);
        film.sound.frames += @intCast(took);
        // A packet's frames coded once they are in, which makes room for
        // the next.
        const drained = _writer.drainSound(film);
        if (drained != vc.VCERR_OK) return drained;
    }
    return vc.VCERR_OK;
}
