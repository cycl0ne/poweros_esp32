// SPDX-License-Identifier: MIT
//! AddMediaTrack: a track added to a file being written.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const MediaBase = @import("../media_base.zig").MediaBase;
const _writer = @import("_writer.zig");
const av1header = @import("av1header");

/// Adds a track to a file being written, before its first packet.
///
/// SYNOPSIS:
/// ```zig
/// fn AddMediaTrack(base: *MediaBase, writer: *media.MediaWriter, track: *const media.MediaTrack) i32
/// ```
///
/// SINCE: 1.13. LVO -60.
///
/// INPUTS:
/// - `writer`: what OpenMediaWriter made.
/// - `track`: the track, as GetMediaTrack describes one: `kind` and
///   `codec`, `config` and `config_size` - the setup in the form
///   GetMediaTrack hands it out for the codec (the avcC, hvcC or av1C
///   record, the AudioSpecificConfig, Opus's dOps, FLAC's metadata blocks)
///   - `timescale`, a picture's `width`, `height` - the size shown -,
///   `frame_rate` and crop (`crop_left` ...), a
///   sound's `rate`, `channels` and `bits`, the ticks of priming before
///   what is presented (`delay`) and how many are presented (`length`, 0
///   for all of it), `bitrate`, `max_packet`, the colours, `language` and
///   `name`. `id`, `packets` and `duration` are not looked at.
///
/// RESULT:
/// The track's number, from 0, which WriteMediaPacket is given; or
/// MERR_UNSUPPORTED for a codec the kind cannot carry, a codec without
/// the setup it must have, a 17th track, or a track added after the
/// first packet; MERR_NOMEMORY; or the error the writing met before.
///
/// BEHAVIOR:
/// An MP4 carries H.264, H.265, AV1 and Motion JPEG pictures, and AAC,
/// MP3, Opus, FLAC and ALAC sound. A Matroska file carries them all and
/// VP8, VP9, MPEG-4 Part 2, Vorbis, AC-3, E-AC-3, DTS and the subtitles
/// SubRip, SubStation Alpha and PGS; text tracks of an MP4's own form
/// are not written. A WebM carries VP8, VP9 and AV1 pictures and Opus and
/// Vorbis sound alone; an Ogg Opus file one track of Opus, whose setup is
/// its dOps (SINCE 1.15).
///
/// A timescale of 0 is made the sound's rate, or 90000 for pictures; an
/// MP4's track counts in it, so a track copied from an MP4 keeps its
/// ticks. A Matroska file counts in milliseconds, its sound's priming as
/// the track's CodecDelay.
///
/// A picture's crop is written as the kind says one (SINCE 1.16): a
/// Matroska file's PixelCrop with the size coded, an MP4's clean
/// aperture (`clap`) with the size coded in the sample entry and the
/// track's header and its pixels said square (`pasp`) - square to a
/// reader that sets a size against the whole picture.
/// A track of AV1 whose av1C's sequence header says its frames are
/// larger than the track's size with its crop - by less than 64 each
/// way, an encoder's padding to whole blocks, as an AMD graphics
/// device's encoder codes 64 columns at a time - is given the rest as
/// its crop at the right and the bottom, so a player that crops as the
/// container says shows the film at its size whatever it makes of the
/// stream's render size.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The setup is copied: `track` and what it points to are the caller's
/// again when the call returns.
///
/// NOTES:
/// A track copied from a file a reader opened, as GetMediaTrack filled
/// it in, is written as it was: its packets read back from the copy have
/// the bytes, the key flags and the times they had - to the millisecond
/// in a Matroska file, which counts in them.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenMediaWriter`, `WriteMediaPacket`, `GetMediaTrack`
///
/// EXAMPLES:
/// ```zig
/// var track: media.MediaTrack = .{};
/// _ = mb.GetMediaTrack(film, info.video, &track);
/// const into = mb.AddMediaTrack(copy, &track);
/// if (into < 0) return into;
/// ```
pub fn AddMediaTrack(_: *MediaBase, writer: *media.MediaWriter, track: *const media.MediaTrack) i32 {
    const own = _writer.writerOf(writer);
    const sys = own.base.sys_base;
    if (own.failed != media.MERR_OK) return own.failed;
    if (own.started or own.track_count == own.tracks.len) return media.MERR_UNSUPPORTED;
    const number = own.track_count;
    const slot = &own.tracks[number];
    slot.* = .{ .info = track.*, .own = null };
    if (track.config != null and track.config_size != 0) {
        const copy: [*]u8 = @ptrCast(sys.AllocVec(track.config_size, exec.MEMF_ANY) orelse {
            slot.info.config = null;
            return media.MERR_NOMEMORY;
        });
        @memcpy(copy[0..track.config_size], track.config.?[0..track.config_size]);
        slot.info.config = copy;
    } else {
        slot.info.config = null;
        slot.info.config_size = 0;
    }
    if (slot.info.timescale == 0) {
        slot.info.timescale = if (track.kind == media.MTRACK_AUDIO and track.rate != 0) track.rate else 90000;
    }
    if (slot.info.kind == media.MTRACK_VIDEO and slot.info.codec == media.MCODEC_AV1) {
        if (slot.info.config) |config| cropCoded(&slot.info, config[0..slot.info.config_size]);
    }
    const result = _writer.moduleOf(own).?.AddContainerTrack(own, number);
    if (result != media.MERR_OK) {
        if (slot.info.config) |config| sys.FreeVec(@ptrCast(@constCast(config)));
        slot.* = .{ .info = .{}, .own = null };
        return result;
    }
    own.track_count += 1;
    return @intCast(number);
}

/// The rest of the frames an AV1 track's sequence header says it codes
/// made the track's crop at the right and the bottom: where they are
/// larger than its size with its crop by less than 64 each way.
fn cropCoded(info: *media.MediaTrack, config: []const u8) void {
    const coded = av1FrameSize(config) orelse return;
    const width = info.width + info.crop_left + info.crop_right;
    const height = info.height + info.crop_top + info.crop_bottom;
    if (info.width == 0 or info.height == 0 or coded[0] < width or coded[1] < height) return;
    if (coded[0] - width >= 64 or coded[1] - height >= 64) return;
    info.crop_right += coded[0] - width;
    info.crop_bottom += coded[1] - height;
}

/// The size an av1C's sequence header OBU says the frames are coded at -
/// max_frame_width_minus_1 + 1 and max_frame_height_minus_1 + 1 - or
/// null where the record holds none it reads: its four bytes, then OBUs.
fn av1FrameSize(config: []const u8) ?[2]u32 {
    if (config.len < 4 or config[0] != 0x81) return null;
    var at: usize = 4;
    while (at < config.len) {
        const unit = av1header.obu(config[at..]) catch return null;
        if (unit.kind == av1header.OBU_SEQUENCE_HEADER) {
            const sequence = av1header.sequence(unit.payload) catch return null;
            return .{ sequence.max_frame_width, sequence.max_frame_height };
        }
        at += unit.len;
    }
    return null;
}
