// SPDX-License-Identifier: MIT
//! GetVideoWriterInfo: what encodes a film being written, and how much of
//! it is written.

const sdk = @import("sdk");
const vc = sdk.videocodec;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _writer = @import("_writer.zig");

/// Where a module's name says it is in LIBS:codecs/.
const in_codecs = "codecs/";

/// Says which codec module encodes a film being written, and what has
/// been written of it.
///
/// SYNOPSIS:
/// ```zig
/// fn GetVideoWriterInfo(base: *VideoCodecBase, writer: *vc.VideoWriter, info: *vc.VideoWriterInfo) void
/// ```
///
/// SINCE: 1.15. LVO -88.
///
/// INPUTS:
/// - `writer`: what OpenVideoWriter made.
/// - `info`: where it goes.
///
/// RESULT:
/// None; `info` is filled in.
///
/// BEHAVIOR:
/// The module as GetVideoDecoder names a film's decoder: its kind, as its
/// tag says - `VCMOD_CHIP` or `VCMOD_SOFTWARE` - its version and
/// revision as it is loaded, and its file in LIBS:codecs/, cut at 31
/// characters. The stream's codec, and its profile and level as the
/// encoder says them (h264.vcodec: the profile it codes in - 100, High,
/// unless `VCA_Profile` asks for another - and the level the size and
/// rate need). The frames handed in so far, the
/// packets written into the file, the key pictures among them and their
/// bytes - what the pictures take of the file, its own boxes or elements
/// apart. The sound, where the film has it (SINCE 1.16): its codec,
/// channels and bit rate as its encoder says them, its rate as it is
/// handed in (`VCA_SoundRate`, SINCE 1.19), its frames handed in, and its
/// packets written and their bytes. The pictures of red, green and blue
/// the encoder took as they were (SINCE 1.21).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// `info` is the caller's.
///
/// NOTES:
/// An encoder that holds frames back has written fewer packets than it
/// was handed frames until the writer is closed; so has a track whose
/// packets wait for the other's.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoWriter`, `WriteVideoFrame`, `GetVideoDecoder`
///
/// EXAMPLES:
/// ```zig
/// var written: vc.VideoWriterInfo = .{};
/// vcb.GetVideoWriterInfo(copy, &written);
/// const module: [*:0]const u8 = @ptrCast(&written.name);
/// _ = Printf(dl, "%u frames, %lu bytes, by %s\n", .{ written.frames, written.bytes, module });
/// ```
pub fn GetVideoWriterInfo(_: *VideoCodecBase, writer: *vc.VideoWriter, info: *vc.VideoWriterInfo) void {
    const film = _writer.of(writer);
    info.* = .{
        .kind = film.module.kind,
        .version = film.lib.version,
        .revision = film.lib.revision,
        .codec = film.codec,
        .profile = film.profile,
        .level = film.level,
        .frames = film.frames,
        .packets = film.packets,
        .keys = film.keys,
        .bytes = film.bytes,
        .sound_frames = film.sound.frames,
        .sound_packets = film.sound.packets,
        .sound_bytes = film.sound.bytes,
        .unconverted = film.unconverted,
    };
    if (film.sound.encoder != null) {
        info.sound_codec = film.sound.info.codec;
        info.sound_rate = film.sound.rate;
        info.sound_channels = film.sound.info.channels;
        info.sound_bitrate = film.sound.info.bitrate;
    }
    var length: usize = 0;
    while (length < film.module.name.len and film.module.name[length] != 0) length += 1;
    var name: []const u8 = film.module.name[0..length];
    if (name.len >= in_codecs.len and same(name[0..in_codecs.len], in_codecs)) name = name[in_codecs.len..];
    const kept = @min(name.len, info.name.len - 1);
    @memcpy(info.name[0..kept], name[0..kept]);
}

fn same(text: []const u8, word: []const u8) bool {
    for (text, word) |mine, theirs| {
        if (mine != theirs) return false;
    }
    return true;
}
