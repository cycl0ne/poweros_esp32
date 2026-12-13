// SPDX-License-Identifier: MIT
//! media.library's host tests of writing: films copied packet by packet
//! into an MP4 and a Matroska file and read back - the tracks, their
//! setups, every packet's bytes, flags and times the same - seeks in what
//! was written, a file cut off, a file written through a function, a
//! Matroska file's sound as long as what it presents, and what a writer
//! refuses. An Ogg Opus file's pages taken apart - their CRCs, numbers,
//! flags and granule positions, the head's two, packets across pages, the
//! end trimmed - and a WebM's DocType, and the codecs each refuses. A
//! picture cropped: AV1 coded larger than the film, as its sequence
//! header says, written at the size coded with the rest its crop, and
//! read back and copied at the film's size.
//!
//! `frag.mp4` is 0.8 s made by ffmpeg in fragments (`-movflags
//! +frag_keyframe+empty_moov`): H.264 64x48 at 25 frames a second, two
//! B-frames, a key frame every ten, timescale 12800; mono AAC at 44.1 kHz.
//! `hevc_opus.mkv` is 0.8 s of H.265 (two B-frames, a key frame every
//! ten) and mono Opus at 48 kHz in Matroska; `av1_flac.mp4` 0.8 s of AV1
//! and mono FLAC at 22.05 kHz in an MP4 - each made by ffmpeg.
//!
//! With MEDIA_WRITE_DIR set, the copies are left there too, for ffprobe
//! to read; with MEDIA_REMUX_IN - films of the host, their paths apart by
//! commas - and MEDIA_REMUX_OUT, each is copied into an MP4 and a
//! Matroska file there, named after it.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const media = sdk.media;
const utility = sdk.utility;
const host = @import("host_rom");
const kexec = host.exec;
const rigs = @import("media.zig");
const container_modules = @import("modules.zig");

const testing = std.testing;
const MediaBase = sdk.interface.media.MediaBase;
const Rig = rigs.Rig;

const frag_mp4 = @embedFile("frag.mp4");
const hevc_opus_mkv = @embedFile("hevc_opus.mkv");
const av1_flac_mp4 = @embedFile("av1_flac.mp4");

const none = ~@as(u32, 0);

/// frag.mp4's pictures as ffprobe has them: size, and when each is shown
/// in ticks of 1/12800 s; each decoded 512 ticks after the one before.
const frag_sizes = [_]u32{ 1279, 72, 12, 12, 100, 14, 12, 95, 14, 12, 652, 70, 12, 12, 81, 14, 13, 44, 14, 12 };
const frag_shown = [_]i64{ 1024, 2560, 1536, 2048, 4096, 3072, 3584, 5632, 4608, 5120, 6144, 7680, 6656, 7168, 9216, 8192, 8704, 10752, 9728, 10240 };

/// For each track of a film, its number in the copy - `none` where the
/// kind refused it.
const Copied = struct {
    into: [16]u32 = @splat(none),
    tracks: u32 = 0,
};

/// A writer to a file on the disk, of `kind`, with the film's tags.
fn writerTo(mb: *MediaBase, name: [*:0]const u8, kind: u32, title: [*:0]const u8) ?*media.MediaWriter {
    var err: i32 = -1;
    const writer = mb.OpenMediaWriter(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr(name) },
        .{ .tag = media.MDA_Kind, .data = kind },
        .{ .tag = media.MDA_Title, .data = @intFromPtr(title) },
        .{ .tag = media.MDA_Artist, .data = @intFromPtr("The Testers") },
        .{ .tag = media.MDA_Album, .data = @intFromPtr("Small Films") },
        .{ .tag = media.MDA_Year, .data = 2026 },
        .{},
    }, &err);
    if (writer != null) testing.expectEqual(media.MERR_OK, err) catch return null;
    return writer;
}

/// Every track of `film` the writer takes added, then every packet of
/// them written, the tracks side by side in the order they are decoded;
/// the writer closed.
fn copyInto(mb: *MediaBase, film: *media.MediaFile, writer: *media.MediaWriter) !Copied {
    var copied: Copied = .{};
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(film, &info);
    for (0..info.tracks) |n| {
        var track: media.MediaTrack = .{};
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, @intCast(n), &track));
        const into = mb.AddMediaTrack(writer, &track);
        if (into == media.MERR_UNSUPPORTED) continue;
        try testing.expect(into >= 0);
        copied.into[n] = @intCast(into);
        copied.tracks += 1;
    }
    var held: [16]media.MediaPacket = undefined;
    var has: [16]bool = @splat(false);
    for (0..info.tracks) |n| {
        if (copied.into[n] == none) continue;
        has[n] = mb.ReadMediaPacket(film, @intCast(n), &held[n]) == media.MERR_OK;
    }
    while (true) {
        var next: ?usize = null;
        for (0..info.tracks) |n| {
            if (!has[n]) continue;
            if (next == null or held[n].dts < held[next.?].dts) next = n;
        }
        const n = next orelse break;
        try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, copied.into[n], &held[n]));
        has[n] = mb.ReadMediaPacket(film, @intCast(n), &held[n]) == media.MERR_OK;
    }
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    return copied;
}

/// A film on the disk copied into a file of `kind`.
fn copyFile(mb: *MediaBase, from: [*:0]const u8, to: [*:0]const u8, kind: u32) !Copied {
    var err: i32 = -1;
    const film = rigs.openFile(mb, from, &err) orelse return error.NoFilm;
    defer mb.CloseMedia(film);
    const writer = writerTo(mb, to, kind, "Trip") orelse return error.NoWriter;
    return copyInto(mb, film, writer);
}

/// How alike two films' times must be: to the microsecond; to the tick
/// of the copy's track, which turned the times into its ticks; to the
/// millisecond Matroska counts in.
const Times = enum { same, ticks, milliseconds };

/// The copy's tracks what the film's are - kind, codec, setup, size or
/// rate - and every packet of each: its bytes and flags, and when it is
/// shown as `times` says; when it is decoded too where `decoded`.
fn expectAlike(mb: *MediaBase, film: *media.MediaFile, copy: *media.MediaFile, copied: Copied, times: Times, decoded: bool) !void {
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(film, &info);
    var copy_info: media.MediaInfo = .{};
    mb.GetMediaInfo(copy, &copy_info);
    try testing.expectEqual(copied.tracks, copy_info.tracks);
    for (0..info.tracks) |n| {
        const into = copied.into[n];
        if (into == none) continue;
        var was: media.MediaTrack = .{};
        var now: media.MediaTrack = .{};
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, @intCast(n), &was));
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(copy, into, &now));
        try testing.expectEqual(was.kind, now.kind);
        try testing.expectEqual(was.codec, now.codec);
        try testing.expectEqual(was.config_size, now.config_size);
        if (was.config_size != 0) try testing.expectEqualSlices(u8, was.config.?[0..was.config_size], now.config.?[0..now.config_size]);
        try testing.expectEqual(was.width, now.width);
        try testing.expectEqual(was.height, now.height);
        try testing.expectEqual(was.rate, now.rate);
        try testing.expectEqual(was.channels, now.channels);
        try testing.expectEqualStrings(rigs.textOf(&was.language), rigs.textOf(&now.language));
        if (was.kind == media.MTRACK_AUDIO and was.timescale == now.timescale) try testing.expectEqual(was.delay, now.delay);
        const slack: i64 = switch (times) {
            .same => 0,
            .ticks => @divFloor(1_000_000 + now.timescale - 1, now.timescale),
            .milliseconds => 1000,
        };
        const ordered = copy_info.kind == media.MEDIA_MP4;
        var a: media.MediaPacket = .{};
        var b: media.MediaPacket = .{};
        var count: u32 = 0;
        var last_dts: i64 = std.math.minInt(i64);
        while (mb.ReadMediaPacket(film, @intCast(n), &a) == media.MERR_OK) : (count += 1) {
            try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, into, &b));
            try testing.expectEqual(a.size, b.size);
            try testing.expectEqualSlices(u8, a.data.?[0..a.size], b.data.?[0..b.size]);
            try testing.expectEqual(a.flags, b.flags);
            try testing.expect(@abs(a.pts - b.pts) <= @as(u64, @intCast(slack)));
            if (decoded) try testing.expect(@abs(a.dts - b.dts) <= @as(u64, @intCast(slack)));
            // An MP4's packets decoded in order, and none after it is
            // shown; a Matroska file keeps only when each is shown.
            if (ordered) {
                try testing.expect(b.dts >= last_dts);
                try testing.expect(b.dts <= b.pts);
            }
            last_dts = b.dts;
        }
        try testing.expect(count > 0);
        try testing.expectEqual(media.MERR_END, mb.ReadMediaPacket(copy, into, &b));
    }
}

/// Two files on the disk compared as `expectAlike` does.
fn expectFilesAlike(mb: *MediaBase, from: [*:0]const u8, to: [*:0]const u8, copied: Copied, times: Times, decoded: bool) !void {
    var err: i32 = -1;
    const film = rigs.openFile(mb, from, &err) orelse return error.NoFilm;
    defer mb.CloseMedia(film);
    const copy = rigs.openFile(mb, to, &err) orelse return error.NoCopy;
    defer mb.CloseMedia(copy);
    try testing.expectEqual(media.MERR_OK, err);
    try expectAlike(mb, film, copy, copied, times, decoded);
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(copy, &info);
    try testing.expectEqualStrings("Trip", rigs.textOf(&info.title));
    try testing.expectEqualStrings("The Testers", rigs.textOf(&info.artist));
    try testing.expectEqualStrings("Small Films", rigs.textOf(&info.album));
}

/// A file on the disk read whole into `into`.
fn readBack(rig: *Rig, name: [*:0]const u8, into: []u8) ![]u8 {
    const dl = rig.dosLib();
    const fh = dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    defer _ = dl.Close(fh);
    const got = dl.Read(fh, into.ptr, @intCast(into.len));
    try testing.expect(got > 0 and got < into.len);
    return into[0..@intCast(got)];
}

/// What MEDIA_WRITE_DIR asks: a file written on the disk left on the
/// host for ffprobe.
fn leave(rig: *Rig, name: [*:0]const u8, host_name: []const u8) !void {
    const dir = std.testing.environ.getPosix("MEDIA_WRITE_DIR") orelse return;
    const bytes = try readBack(rig, name, &scratch);
    var path: [512]u8 = undefined;
    const full = try std.fmt.bufPrint(&path, "{s}/{s}", .{ dir, host_name });
    try std.Io.Dir.cwd().writeFile(std.testing.io, .{ .sub_path = full, .data = bytes });
}

var scratch: [1024 * 1024]u8 = undefined;

/// Bytes written by a function, into memory of the test's own: a place
/// to which nothing goes back. `fail_after` makes it refuse past so many.
const Sink = struct {
    bytes: []u8,
    length: usize = 0,
    fail_after: usize = std.math.maxInt(usize),

    fn write(data: ?*anyopaque, buffer: [*]const u8, length: u32) callconv(.c) i32 {
        const sink: *Sink = @ptrCast(@alignCast(data.?));
        if (sink.length + length > sink.fail_after or sink.length + length > sink.bytes.len) return -1;
        @memcpy(sink.bytes[sink.length..][0..length], buffer[0..length]);
        sink.length += length;
        return @intCast(length);
    }

    fn writer(sink: *Sink, mb: *MediaBase, kind: u32, err: *i32) ?*media.MediaWriter {
        return mb.OpenMediaWriter(&[_]utility.TagItem{
            .{ .tag = media.MDA_WriteFunc, .data = @intFromPtr(&Sink.write) },
            .{ .tag = media.MDA_WriteData, .data = @intFromPtr(sink) },
            .{ .tag = media.MDA_Kind, .data = kind },
            .{ .tag = media.MDA_Title, .data = @intFromPtr("Trip") },
            .{ .tag = media.MDA_Artist, .data = @intFromPtr("The Testers") },
            .{ .tag = media.MDA_Album, .data = @intFromPtr("Small Films") },
            .{},
        }, err);
    }
};

var sink_bytes: [256 * 1024]u8 = undefined;

// --- the tests --------------------------------------------------------------------

test "an MP4 written from an MP4: its tracks, setups, tags and every packet as they were; seeks in its fragments" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:film.mp4", rigs.film_mp4);
    const copied = try copyFile(mb, "WORK:film.mp4", "WORK:copy.mp4", media.MEDIA_MP4);
    // The chapters' text track is not written into an MP4.
    try leave(&rig, "WORK:copy.mp4", "film-copy.mp4");
    try testing.expectEqual(@as(u32, 2), copied.tracks);
    try expectFilesAlike(mb, "WORK:film.mp4", "WORK:copy.mp4", copied, .same, true);

    var err: i32 = -1;
    const copy = rigs.openFile(mb, "WORK:copy.mp4", &err) orelse return error.NoCopy;
    defer mb.CloseMedia(copy);
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(copy, &info);
    try testing.expectEqual(media.MEDIA_MP4, info.kind);
    try testing.expectEqual(@as(u64, 800_000), info.duration);
    var year: u32 = 0;
    _ = mb.GetMediaAttrs(copy, &[_]utility.TagItem{ .{ .tag = media.MDA_Year, .data = @intFromPtr(&year) }, .{} });
    try testing.expectEqual(@as(u32, 2026), year);

    // Where presenting starts, and how long, as the film says.
    var picture: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(copy, 0, &picture));
    try testing.expectEqual(@as(u32, 12800), picture.timescale);
    try testing.expectEqual(@as(u32, 1024), picture.delay);
    try testing.expectEqual(@as(u64, 10240), picture.length);
    try testing.expectEqual(@as(u32, 20), picture.packets);
    try testing.expectEqual(@as(u32, 25_000), picture.frame_rate);
    var sound: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(copy, 1, &sound));
    try testing.expectEqual(@as(u32, 1024), sound.delay);
    try testing.expectEqual(@as(u64, 35280), sound.length);
    try testing.expectEqual(@as(u32, 36), sound.packets);

    // Seeks: half a second in is picture 10's key frame, shown at 0.4 s;
    // the sound at 0 is its second packet, past the priming; the end.
    var packet: media.MediaPacket = .{};
    try testing.expectEqual(media.MERR_OK, mb.SeekMedia(copy, 0, 500_000));
    try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, 0, &packet));
    try testing.expectEqual(@as(u32, 10), packet.index);
    try testing.expectEqual(@as(i64, 400_000), packet.pts);
    try testing.expectEqual(@as(u32, 652), packet.size);
    try testing.expectEqual(media.MERR_OK, mb.SeekMedia(copy, 0, 300_000));
    try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, 0, &packet));
    try testing.expectEqual(@as(u32, 0), packet.index);
    try testing.expectEqual(media.MERR_OK, mb.SeekMedia(copy, 1, 0));
    try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, 1, &packet));
    try testing.expectEqual(@as(u32, 1), packet.index);
    try testing.expectEqual(@as(i64, 0), packet.pts);
    try testing.expectEqual(media.MERR_OK, mb.SeekMedia(copy, 1, 10_000_000));
    try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, 1, &packet));
    try testing.expectEqual(@as(u32, 35), packet.index);
    try testing.expectEqual(media.MERR_END, mb.ReadMediaPacket(copy, 1, &packet));
}

test "a Matroska file written from an MP4: every packet as it was, its times to the millisecond, as ffmpeg's own copy has them; seeks at its cues" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:film.mp4", rigs.film_mp4);
    try rig.write("WORK:film.mkv", rigs.film_mkv);
    const copied = try copyFile(mb, "WORK:film.mp4", "WORK:copy.mkv", media.MEDIA_MKV);
    try leave(&rig, "WORK:copy.mkv", "film-copy.mkv");
    try testing.expectEqual(@as(u32, 2), copied.tracks);
    try expectFilesAlike(mb, "WORK:film.mp4", "WORK:copy.mkv", copied, .milliseconds, false);
    // ffmpeg's copy of the same film: the same packets, the times within
    // its millisecond - ffmpeg rounds the sound's time and its priming
    // each on its own, this the time they make together.
    try expectFilesAlike(mb, "WORK:film.mkv", "WORK:copy.mkv", .{ .into = [2]u32{ 0, 1 } ++ [_]u32{none} ** 14, .tracks = 2 }, .milliseconds, true);

    var err: i32 = -1;
    const copy = rigs.openFile(mb, "WORK:copy.mkv", &err) orelse return error.NoCopy;
    defer mb.CloseMedia(copy);
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(copy, &info);
    try testing.expectEqual(media.MEDIA_MKV, info.kind);
    // The segment lasts to the sound's last block's end, its priming with
    // it - 823 ms, as in ffmpeg's own copy - and the pictures, with no
    // DURATION tag of their own, are taken to last as long; the sound
    // presents 0.8 s.
    try testing.expect(info.duration >= 822_000 and info.duration <= 824_000);
    var sound: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(copy, 1, &sound));
    try testing.expectEqual(@as(u32, 1024), sound.delay);
    try testing.expect(sound.duration >= 799_000 and sound.duration <= 801_000);
    var packet: media.MediaPacket = .{};
    try testing.expectEqual(media.MERR_OK, mb.SeekMedia(copy, 0, 500_000));
    try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, 0, &packet));
    try testing.expect(packet.flags & media.MPKT_KEY != 0);
    try testing.expectEqual(@as(i64, 400_000), packet.pts);
    try testing.expectEqual(@as(u32, 652), packet.size);
    try testing.expectEqual(media.MERR_OK, mb.SeekMedia(copy, 1, 400_000));
    try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, 1, &packet));
    try testing.expect(packet.pts <= 400_000 and packet.pts + packet.duration > 400_000);
}

test "Matroska written from Matroska, and an MP4 from Matroska: decode times of its own for pictures that keep only when each is shown" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:film.mkv", rigs.film_mkv);
    const again = try copyFile(mb, "WORK:film.mkv", "WORK:again.mkv", media.MEDIA_MKV);
    try leave(&rig, "WORK:again.mkv", "film-mkv-copy.mkv");
    try expectFilesAlike(mb, "WORK:film.mkv", "WORK:again.mkv", again, .same, true);
    const copied = try copyFile(mb, "WORK:film.mkv", "WORK:copy.mp4", media.MEDIA_MP4);
    try leave(&rig, "WORK:copy.mp4", "film-mkv-copy.mp4");
    try expectFilesAlike(mb, "WORK:film.mkv", "WORK:copy.mp4", copied, .ticks, false);

    var err: i32 = -1;
    const copy = rigs.openFile(mb, "WORK:copy.mp4", &err) orelse return error.NoCopy;
    defer mb.CloseMedia(copy);
    var packet: media.MediaPacket = .{};
    try testing.expectEqual(media.MERR_OK, mb.SeekMedia(copy, 0, 500_000));
    try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(copy, 0, &packet));
    try testing.expectEqual(@as(i64, 400_000), packet.pts);
    try testing.expectEqual(@as(u32, 652), packet.size);
}

test "H.265 with Opus, and AV1 with FLAC: each into both kinds, setups and packets as they were" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:hevc.mkv", hevc_opus_mkv);
    try rig.write("WORK:av1.mp4", av1_flac_mp4);
    const cases = [_]struct { from: [*:0]const u8, to: [*:0]const u8, kind: u32, times: Times, decoded: bool, left: []const u8 }{
        .{ .from = "WORK:hevc.mkv", .to = "WORK:hevc.mp4", .kind = media.MEDIA_MP4, .times = .ticks, .decoded = false, .left = "hevc-opus.mp4" },
        .{ .from = "WORK:hevc.mkv", .to = "WORK:hevc2.mkv", .kind = media.MEDIA_MKV, .times = .same, .decoded = true, .left = "hevc-opus.mkv" },
        .{ .from = "WORK:av1.mp4", .to = "WORK:av1.mkv", .kind = media.MEDIA_MKV, .times = .milliseconds, .decoded = false, .left = "av1-flac.mkv" },
        .{ .from = "WORK:av1.mp4", .to = "WORK:av1b.mp4", .kind = media.MEDIA_MP4, .times = .same, .decoded = true, .left = "av1-flac.mp4" },
    };
    for (cases) |case| {
        const copied = try copyFile(mb, case.from, case.to, case.kind);
        try leave(&rig, case.to, case.left);
        try testing.expectEqual(@as(u32, 2), copied.tracks);
        try expectFilesAlike(mb, case.from, case.to, copied, case.times, case.decoded);
        try testing.expect(rig.dosLib().DeleteFile(case.to));
    }

    // The Opus setup in Matroska is its OpusHead again, which ffmpeg's
    // own file has: the copy's sound is the film's.
    var err: i32 = -1;
    const film = rigs.openFile(mb, "WORK:hevc.mkv", &err) orelse return error.NoFilm;
    defer mb.CloseMedia(film);
    var sound: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, 1, &sound));
    try testing.expectEqual(media.MCODEC_OPUS, sound.codec);
    try testing.expectEqual(@as(u32, 48000), sound.rate);
}

test "an MP4 in fragments as ffmpeg writes it: every packet as ffprobe has it, seeks by the fragments, copied into both kinds" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:frag.mp4", frag_mp4);
    var err: i32 = -1;
    {
        const film = rigs.openFile(mb, "WORK:frag.mp4", &err) orelse return error.NoFilm;
        defer mb.CloseMedia(film);
        try testing.expectEqual(media.MERR_OK, err);
        var info: media.MediaInfo = .{};
        mb.GetMediaInfo(film, &info);
        try testing.expectEqual(@as(u32, 2), info.tracks);
        var picture: media.MediaTrack = .{};
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, 0, &picture));
        try testing.expectEqual(media.MCODEC_H264, picture.codec);
        try testing.expectEqual(@as(u32, 20), picture.packets);
        try testing.expectEqual(@as(u32, 1279), picture.max_packet);
        try testing.expectEqual(@as(u32, 25_000), picture.frame_rate);
        var sound: media.MediaTrack = .{};
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, 1, &sound));
        try testing.expectEqual(media.MCODEC_AAC, sound.codec);
        try testing.expectEqual(@as(u32, 36), sound.packets);

        var packet: media.MediaPacket = .{};
        for (frag_sizes, frag_shown, 0..) |size, shown, n| {
            try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(film, 0, &packet));
            try testing.expectEqual(size, packet.size);
            try testing.expectEqual(@as(u32, @intCast(n)), packet.index);
            try testing.expectEqual(n % 10 == 0, packet.flags & media.MPKT_KEY != 0);
            try testing.expectEqual(@divFloor(shown * 1_000_000, 12800), packet.pts);
            try testing.expectEqual(@divFloor(@as(i64, @intCast(n)) * 512 * 1_000_000, 12800), packet.dts);
        }
        try testing.expectEqual(media.MERR_END, mb.ReadMediaPacket(film, 0, &packet));
        var count: u32 = 0;
        while (mb.ReadMediaPacket(film, 1, &packet) == media.MERR_OK) count += 1;
        try testing.expectEqual(@as(u32, 36), count);

        // Seeks: by the fragments' list, to their key frames.
        try testing.expectEqual(media.MERR_OK, mb.SeekMedia(film, 0, 500_000));
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(film, 0, &packet));
        try testing.expectEqual(@as(u32, 10), packet.index);
        try testing.expectEqual(@as(u32, 652), packet.size);
        try testing.expectEqual(media.MERR_OK, mb.SeekMedia(film, 0, 350_000));
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(film, 0, &packet));
        try testing.expectEqual(@as(u32, 0), packet.index);
        try testing.expectEqual(media.MERR_OK, mb.SeekMedia(film, 1, 500_000));
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(film, 1, &packet));
        try testing.expect(packet.pts <= 500_000 and packet.pts + packet.duration > 500_000);
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(film, 1, &packet));
        try testing.expect(packet.pts > 500_000);
    }
    const copied = try copyFile(mb, "WORK:frag.mp4", "WORK:copy.mp4", media.MEDIA_MP4);
    try leave(&rig, "WORK:copy.mp4", "frag-copy.mp4");
    try expectFilesAlike(mb, "WORK:frag.mp4", "WORK:copy.mp4", copied, .same, true);
    const into_mkv = try copyFile(mb, "WORK:frag.mp4", "WORK:copy.mkv", media.MEDIA_MKV);
    try leave(&rig, "WORK:copy.mkv", "frag-copy.mkv");
    try expectFilesAlike(mb, "WORK:frag.mp4", "WORK:copy.mkv", into_mkv, .milliseconds, false);
}

test "written through a function, which cannot go back: read again whole, and cut off - every fragment and cluster before the cut read" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:film.mp4", rigs.film_mp4);
    for ([_]u32{ media.MEDIA_MP4, media.MEDIA_MKV }) |kind| {
        var sink = Sink{ .bytes = &sink_bytes };
        var err: i32 = -1;
        const copied = copy: {
            const film = rigs.openFile(mb, "WORK:film.mp4", &err) orelse return error.NoFilm;
            defer mb.CloseMedia(film);
            const writer = sink.writer(mb, kind, &err) orelse return error.NoWriter;
            break :copy try copyInto(mb, film, writer);
        };
        try rig.write("WORK:streamed", sink.bytes[0..sink.length]);
        try expectFilesAlike(mb, "WORK:film.mp4", "WORK:streamed", copied, if (kind == media.MEDIA_MP4) .same else .milliseconds, kind == media.MEDIA_MP4);

        // Three quarters of it: what lies before the cut is read, the
        // same as the film's, up to it.
        try rig.write("WORK:cut", sink.bytes[0 .. sink.length * 3 / 4]);
        const film = rigs.openFile(mb, "WORK:film.mp4", &err) orelse return error.NoFilm;
        defer mb.CloseMedia(film);
        const cut = rigs.openFile(mb, "WORK:cut", &err) orelse return error.NoCut;
        defer mb.CloseMedia(cut);
        try testing.expectEqual(media.MERR_OK, err);
        var a: media.MediaPacket = .{};
        var b: media.MediaPacket = .{};
        var counts: [2]u32 = .{ 0, 0 };
        for (&counts, 0..) |*count, track| {
            while (mb.ReadMediaPacket(cut, @intCast(track), &b) == media.MERR_OK) : (count.* += 1) {
                try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(film, @intCast(track), &a));
                try testing.expectEqualSlices(u8, a.data.?[0..a.size], b.data.?[0..b.size]);
            }
        }
        // The first fragment or cluster whole, not all of the rest.
        try testing.expect(counts[0] >= 10);
        try testing.expect(counts[0] + counts[1] < 20 + 36);
    }
}

test "an MP4 of pictures at times of their own: the picture before a still stretch lasts until the key picture after it, across the fragments" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:film.mp4", rigs.film_mp4);
    var track: media.MediaTrack = .{};
    {
        var err: i32 = -1;
        const film = rigs.openFile(mb, "WORK:film.mp4", &err) orelse return error.NoFilm;
        defer mb.CloseMedia(film);
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, 0, &track));
        try testing.expectEqual(media.MTRACK_VIDEO, track.kind);
        // A recording's: as long as its packets, from the start.
        track.delay = 0;
        track.length = 0;
        track.duration = 0;
        track.packets = 0;
        const writer = writerTo(mb, "WORK:sparse.mp4", media.MEDIA_MP4, "Sparse") orelse return error.NoWriter;
        try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &track));
        // A key picture, two more, still until 5 s; a key picture and one
        // more. Each says a frame's length at 25 a second.
        const times = [_]i64{ 0, 40_000, 80_000, 5_000_000, 5_040_000 };
        const keys = [_]bool{ true, false, false, true, false };
        var bytes: [16]u8 = @splat(0x5A);
        for (times, keys) |time, key| {
            const packet: media.MediaPacket = .{ .data = &bytes, .size = bytes.len, .pts = time, .dts = time, .duration = 40_000, .flags = if (key) media.MPKT_KEY else 0 };
            try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &packet));
        }
        try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    }
    var err: i32 = -1;
    const back = rigs.openFile(mb, "WORK:sparse.mp4", &err) orelse return error.NoFilm;
    defer mb.CloseMedia(back);
    const lengths = [_]u32{ 40_000, 40_000, 4_920_000, 40_000, 40_000 };
    const shown = [_]i64{ 0, 40_000, 80_000, 5_000_000, 5_040_000 };
    var packet: media.MediaPacket = .{};
    // To a tick of the track's.
    const tick = @divFloor(1_000_000, @as(i64, track.timescale)) + 1;
    for (lengths, shown) |length, time| {
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(back, 0, &packet));
        try testing.expect(@abs(packet.pts - time) <= tick);
        try testing.expect(@abs(@as(i64, packet.duration) - length) <= tick);
    }
    try testing.expect(mb.ReadMediaPacket(back, 0, &packet) != media.MERR_OK);
}

test "Matroska sound as long as it presents: its priming and its last packet's padding not in its length, each packet as long as it was" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    const writer = writerTo(mb, "WORK:padded.mka", media.MEDIA_MKV, "Padded") orelse return error.NoWriter;
    // Opus at 48 kHz: 312 frames of priming, 6.5 ms, and five packets of
    // 20 ms, the last 12 ms of it padding - 3912 frames presented.
    const setup = [_]u8{ 0, 2, 0x01, 0x38, 0, 0, 0xBB, 0x80, 0, 0, 0 };
    const sound: media.MediaTrack = .{
        .kind = media.MTRACK_AUDIO,
        .codec = media.MCODEC_OPUS,
        .timescale = 48000,
        .rate = 48000,
        .channels = 2,
        .delay = 312,
        .config = &setup,
        .config_size = setup.len,
    };
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &sound));
    const frame = [_]u8{ 0xFC, 0xFF, 0xFE };
    for (0..5) |n| {
        const shown = @as(i64, @intCast(n)) * 20_000 - 6_500;
        const packet: media.MediaPacket = .{
            .data = &frame,
            .size = frame.len,
            .flags = media.MPKT_KEY,
            .pts = shown,
            .dts = shown,
            .duration = 20_000,
            .padding_ns = if (n == 4) 12_000_000 else 0,
        };
        try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &packet));
    }
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    try leave(&rig, "WORK:padded.mka", "padded.mka");
    const whole = (try readBack(&rig, "WORK:padded.mka", &scratch)).len;

    var err: i32 = -1;
    const file = rigs.openFile(mb, "WORK:padded.mka", &err) orelse return error.NoFile;
    defer mb.CloseMedia(file);
    // The segment ends 88 ms in, where the last packet's sound does, and
    // half a frame past (10.4 us); less the priming, the sound and the
    // file last 81.5 ms - 3912 frames.
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(file, &info);
    try testing.expectEqual(@as(u64, 81_510), info.duration);
    var track: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(file, 0, &track));
    try testing.expectEqual(@as(u32, 312), track.delay);
    try testing.expectEqual(@as(u64, 81_510), track.duration);
    try testing.expectEqual(@as(u64, 3912), track.length);
    // No tag says its bit rate: the clusters' bytes over its 81.51 ms,
    // more than its packets' 15 bytes and less than the whole file's.
    try testing.expect(track.bitrate > 15 * 8 * 1_000_000 / 81_510);
    try testing.expect(track.bitrate < whole * 8 * 1_000_000 / 81_510);
    // Each packet as long as its frame, the last with its padding: its
    // block says the 8 ms it presents.
    var packet: media.MediaPacket = .{};
    for (0..5) |n| {
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(file, 0, &packet));
        try testing.expectEqual(@as(i64, @intCast(n)) * 20_000 - 6_500, packet.pts);
        try testing.expectEqual(@as(u32, 20_000), packet.duration);
        try testing.expectEqual(@as(i64, if (n == 4) 12_000_000 else 0), packet.padding_ns);
    }
    try testing.expectEqual(media.MERR_END, mb.ReadMediaPacket(file, 0, &packet));
}

test "what a writer refuses: no place, no kind, no module, a track it cannot carry, a track late, a write that fails" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    const dl = rig.dosLib();
    var err: i32 = -1;
    try testing.expect(mb.OpenMediaWriter(&[_]utility.TagItem{ .{ .tag = media.MDA_Kind, .data = media.MEDIA_MP4 }, .{} }, &err) == null);
    try testing.expectEqual(media.MERR_OPEN, err);
    try testing.expect(writerTo(mb, "WORK:unknown", media.MEDIA_UNKNOWN, "x") == null);
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(null));
    try testing.expectEqualStrings("it could not be written", std.mem.span(mb.MediaErrorText(media.MERR_WRITE)));

    // No module that writes Matroska: refused, and the file made for it
    // gone again.
    container_modules.hide(media.MEDIA_MKV);
    try testing.expect(mb.OpenMediaWriter(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr("WORK:none.mkv") },
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
        .{},
    }, &err) == null);
    try testing.expectEqual(media.MERR_UNSUPPORTED, err);
    try testing.expect(dl.Lock("WORK:none.mkv", dos.SHARED_LOCK) == null);
    container_modules.showAll();

    // A module that reads MP4 and writes nothing is not asked to write.
    try container_modules.addRefuser(kexec);
    const writer = writerTo(mb, "WORK:late.mp4", media.MEDIA_MP4, "Late") orelse return error.NoWriter;
    try testing.expectEqual(@as(u32, 0), container_modules.refused());
    container_modules.dropRefuser(rig.sysLib());

    const config = [_]u8{ 0x12, 0x08 };
    var text: media.MediaTrack = .{ .kind = media.MTRACK_TEXT, .codec = media.MCODEC_SRT };
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &text));
    var bare: media.MediaTrack = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_H264, .width = 64, .height = 48 };
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &bare));
    var sound: media.MediaTrack = .{ .kind = media.MTRACK_AUDIO, .codec = media.MCODEC_AAC, .rate = 44100, .channels = 1, .config = &config, .config_size = config.len };
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &sound));
    const frame = [_]u8{ 0x21, 0x10, 0x04, 0x60, 0x8C, 0x1C };
    const packet = media.MediaPacket{ .data = &frame, .size = frame.len, .flags = media.MPKT_KEY, .duration = 23_219 };
    try testing.expectEqual(media.MERR_NOTRACK, mb.WriteMediaPacket(writer, 3, &packet));
    try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &packet));
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &sound));
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    {
        const late = rigs.openFile(mb, "WORK:late.mp4", &err) orelse return error.NoFile;
        defer mb.CloseMedia(late);
        var info: media.MediaInfo = .{};
        mb.GetMediaInfo(late, &info);
        try testing.expectEqual(@as(u32, 1), info.tracks);
        try testing.expectEqualStrings("Late", rigs.textOf(&info.title));
        var read: media.MediaPacket = .{};
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(late, 0, &read));
        try testing.expectEqualSlices(u8, &frame, read.data.?[0..read.size]);
        try testing.expectEqual(media.MERR_END, mb.ReadMediaPacket(late, 0, &read));
    }

    // A Matroska file of tracks and no packet: its head alone, read.
    const empty = writerTo(mb, "WORK:empty.mkv", media.MEDIA_MKV, "Empty") orelse return error.NoWriter;
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(empty, &sound));
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(empty));
    {
        const read_back = rigs.openFile(mb, "WORK:empty.mkv", &err) orelse return error.NoFile;
        defer mb.CloseMedia(read_back);
        var info: media.MediaInfo = .{};
        mb.GetMediaInfo(read_back, &info);
        try testing.expectEqual(@as(u32, 1), info.tracks);
        var read: media.MediaPacket = .{};
        try testing.expect(mb.ReadMediaPacket(read_back, 0, &read) != media.MERR_OK);
    }

    // A function that stops taking bytes: the error kept and answered.
    var sink = Sink{ .bytes = &sink_bytes, .fail_after = 100 };
    const failing = sink.writer(mb, media.MEDIA_MKV, &err) orelse return error.NoWriter;
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(failing, &sound));
    var answer: i32 = media.MERR_OK;
    for (0..20000) |_| {
        answer = mb.WriteMediaPacket(failing, 0, &packet);
        if (answer != media.MERR_OK) break;
    }
    try testing.expectEqual(media.MERR_WRITE, answer);
    try testing.expectEqual(media.MERR_WRITE, mb.WriteMediaPacket(failing, 0, &packet));
    try testing.expectEqual(media.MERR_WRITE, mb.CloseMediaWriter(failing));
}

// --- Ogg Opus and WebM ------------------------------------------------------------

/// A page of an Ogg stream as it lies in the file.
const OggPage = struct {
    flags: u8,
    granule: i64,
    serial: u32,
    sequence: u32,
    lacing: []const u8,
    body: []const u8,
};

/// Ogg's CRC over a page, its own field taken as 0, worked out bit by
/// bit.
fn oggCrc(page: []const u8) u32 {
    var crc: u32 = 0;
    for (page, 0..) |value, at| {
        const byte: u8 = if (at >= 22 and at < 26) 0 else value;
        crc ^= @as(u32, byte) << 24;
        for (0..8) |_| crc = if (crc & 0x8000_0000 != 0) (crc << 1) ^ 0x04C1_1DB7 else crc << 1;
    }
    return crc;
}

/// The pages of an Ogg file, each checked: its capture pattern, its
/// version, its CRC, its length within the file.
fn oggPages(bytes: []const u8, into: []OggPage) ![]OggPage {
    var at: usize = 0;
    var count: usize = 0;
    while (at < bytes.len) {
        try testing.expect(bytes.len - at >= 27);
        try testing.expectEqualStrings("OggS", bytes[at..][0..4]);
        try testing.expectEqual(@as(u8, 0), bytes[at + 4]);
        const segments = bytes[at + 26];
        const lacing = bytes[at + 27 ..][0..segments];
        var body_length: usize = 0;
        for (lacing) |value| body_length += value;
        const length = 27 + @as(usize, segments) + body_length;
        try testing.expect(at + length <= bytes.len);
        const page = bytes[at..][0..length];
        try testing.expectEqual(std.mem.readInt(u32, page[22..26], .little), oggCrc(page));
        into[count] = .{
            .flags = page[5],
            .granule = std.mem.readInt(i64, page[6..14], .little),
            .serial = std.mem.readInt(u32, page[14..18], .little),
            .sequence = std.mem.readInt(u32, page[18..22], .little),
            .lacing = lacing,
            .body = page[27 + @as(usize, segments) ..],
        };
        count += 1;
        at += length;
    }
    return into[0..count];
}

/// The packets the pages hold, joined across pages where one goes on, in
/// `room`; their ends, as offsets in it.
fn oggPackets(pages: []const OggPage, room: []u8, ends: []usize) ![]usize {
    var length: usize = 0;
    var count: usize = 0;
    var open = false;
    for (pages) |page| {
        try testing.expectEqual(open, page.flags & 1 != 0);
        var at: usize = 0;
        for (page.lacing) |value| {
            @memcpy(room[length..][0..value], page.body[at..][0..value]);
            length += value;
            at += value;
            open = value == 255;
            if (!open) {
                ends[count] = length;
                count += 1;
            }
        }
    }
    try testing.expect(!open);
    return ends[0..count];
}

/// An Opus track's dOps: two channels, 312 frames of pre-skip, 48 kHz.
const opus_setup = [_]u8{ 0, 2, 0x01, 0x38, 0, 0, 0xBB, 0x80, 0, 0, 0 };

fn opusTrack(length: u64) media.MediaTrack {
    return .{
        .kind = media.MTRACK_AUDIO,
        .codec = media.MCODEC_OPUS,
        .timescale = 48000,
        .rate = 48000,
        .channels = 2,
        .delay = 312,
        .length = length,
        .config = &opus_setup,
        .config_size = opus_setup.len,
    };
}

/// A packet of `size` bytes of CELT at 20 ms (TOC 0xFC), the rest of its
/// bytes counted from its number.
fn opusPacket(into: []u8, number: usize, size: usize) []const u8 {
    into[0] = 0xFC;
    for (into[1..size], 1..) |*byte, at| byte.* = @truncate(number *% 31 +% at);
    return into[0..size];
}

/// The sizes of the packets of the Ogg file: small ones, one of 600
/// bytes, one of exactly 510 - two whole segments and an empty one - and
/// one of 66000, which no page holds whole.
fn oggSize(number: usize) usize {
    return switch (number) {
        5 => 600,
        6 => 510,
        7 => 66000,
        else => 3 + number % 5,
    };
}

var ogg_room: [512 * 1024]u8 = undefined;
var ogg_ends: [256]usize = undefined;
var ogg_pages: [64]OggPage = undefined;
var ogg_packet: [66000]u8 = undefined;
var ogg_wanted: [66000]u8 = undefined;

test "an Ogg Opus file written: its head's pages, every page's number, CRC and granule position, packets across pages, the end trimmed" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    const writer = writerTo(mb, "WORK:song.opus", media.MEDIA_OGG, "Opus Song") orelse return error.NoWriter;
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &opusTrack(0)));
    // 70 packets of 20 ms, the last 12 ms of it padding.
    for (0..70) |n| {
        const shown = @as(i64, @intCast(n)) * 20_000 - 6_500;
        const bytes = opusPacket(&ogg_packet, n, oggSize(n));
        const packet: media.MediaPacket = .{
            .data = bytes.ptr,
            .size = @intCast(bytes.len),
            .flags = media.MPKT_KEY,
            .pts = shown,
            .dts = shown,
            .duration = 20_000,
            .padding_ns = if (n == 69) 12_000_000 else 0,
        };
        try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &packet));
    }
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    try leave(&rig, "WORK:song.opus", "song.opus");

    const bytes = try readBack(&rig, "WORK:song.opus", &scratch);
    const pages = try oggPages(bytes, &ogg_pages);
    // The head's two pages; seven packets (11 segments) before the one no
    // page holds whole; its first 255 segments, where no packet ends; its
    // rest and a second of packets after it; the last 13, the end 12 ms
    // short of their sound.
    const Expected = struct { flags: u8, granule: i64, segments: usize };
    const expected = [_]Expected{
        .{ .flags = 0x02, .granule = 0, .segments = 1 },
        .{ .flags = 0x00, .granule = 0, .segments = 1 },
        .{ .flags = 0x00, .granule = 7 * 960, .segments = 11 },
        .{ .flags = 0x00, .granule = -1, .segments = 255 },
        .{ .flags = 0x01, .granule = 57 * 960, .segments = 4 + 49 },
        .{ .flags = 0x04, .granule = 70 * 960 - 576, .segments = 13 },
    };
    try testing.expectEqual(expected.len, pages.len);
    for (pages, expected, 0..) |page, want, number| {
        try testing.expectEqual(want.flags, page.flags);
        try testing.expectEqual(want.granule, page.granule);
        try testing.expectEqual(want.segments, page.lacing.len);
        try testing.expectEqual(pages[0].serial, page.serial);
        try testing.expectEqual(@as(u32, @intCast(number)), page.sequence);
    }
    // The OpusHead: version 1, two channels, the pre-skip and the rate
    // little-endian, no gain, family 0.
    try testing.expectEqualSlices(u8, "OpusHead" ++ [_]u8{ 1, 2, 0x38, 0x01, 0x80, 0xBB, 0, 0, 0, 0, 0 }, pages[0].body);
    // The OpusTags: the vendor, then the writer's tags.
    const tags = pages[1].body;
    try testing.expectEqualStrings("OpusTags", tags[0..8]);
    const vendor_length = std.mem.readInt(u32, tags[8..12], .little);
    try testing.expectEqualStrings("PowerOS media.library", tags[12..][0..vendor_length]);
    var at: usize = 12 + vendor_length;
    const count = std.mem.readInt(u32, tags[at..][0..4], .little);
    at += 4;
    const wanted = [_][]const u8{ "TITLE=Opus Song", "ARTIST=The Testers", "ALBUM=Small Films", "DATE=2026" };
    try testing.expectEqual(@as(u32, wanted.len), count);
    for (wanted) |field| {
        const length = std.mem.readInt(u32, tags[at..][0..4], .little);
        try testing.expectEqualStrings(field, tags[at + 4 ..][0..length]);
        at += 4 + length;
    }
    try testing.expectEqual(tags.len, at);
    // Every packet back whole, across the pages it lies on.
    const ends = try oggPackets(pages, &ogg_room, &ogg_ends);
    try testing.expectEqual(@as(usize, 72), ends.len);
    var start = ends[1];
    for (ends[2..], 0..) |end, n| {
        try testing.expectEqualSlices(u8, opusPacket(&ogg_wanted, n, oggSize(n)), ogg_room[start..end]);
        start = end;
    }
}

test "an Ogg Opus file's end held to the track's length; what an Ogg file refuses; a file of no packet" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    const dl = rig.dosLib();
    var packet_bytes: [8]u8 = undefined;
    // Three packets of 20 ms and no padding said: the track's length -
    // 2000 frames after the pre-skip - ends it; a length that ends before
    // the last packet begins ends it where that begins.
    for ([_]u64{ 2000, 100 }, [_]i64{ 312 + 2000, 2 * 960 }) |length, end| {
        const writer = writerTo(mb, "WORK:short.opus", media.MEDIA_OGG, "Short") orelse return error.NoWriter;
        try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &opusTrack(length)));
        for (0..3) |n| {
            const bytes = opusPacket(&packet_bytes, n, 5);
            const packet: media.MediaPacket = .{ .data = bytes.ptr, .size = 5, .flags = media.MPKT_KEY, .duration = 20_000 };
            try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &packet));
        }
        try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
        const pages = try oggPages(try readBack(&rig, "WORK:short.opus", &scratch), &ogg_pages);
        try testing.expectEqual(@as(usize, 3), pages.len);
        try testing.expectEqual(@as(u8, 0x04), pages[2].flags);
        try testing.expectEqual(end, pages[2].granule);
    }

    // One track of Opus, its dOps whole, and no other.
    const writer = writerTo(mb, "WORK:refused.opus", media.MEDIA_OGG, "Refused") orelse return error.NoWriter;
    var pictures: media.MediaTrack = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_AV1, .width = 64, .height = 48 };
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &pictures));
    const aac_setup = [_]u8{ 0x12, 0x08 };
    var aac: media.MediaTrack = .{ .kind = media.MTRACK_AUDIO, .codec = media.MCODEC_AAC, .rate = 44100, .channels = 1, .config = &aac_setup, .config_size = aac_setup.len };
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &aac));
    var short = opusTrack(0);
    short.config_size = 10;
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &short));
    const six = [_]u8{ 0, 6, 0x01, 0x38, 0, 0, 0xBB, 0x80, 0, 0, 0 };
    var surround = opusTrack(0);
    surround.config = &six;
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &surround));
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &opusTrack(0)));
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &opusTrack(0)));
    // Closed with no packet: its head, and an empty page that ends it.
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    const pages = try oggPages(try readBack(&rig, "WORK:refused.opus", &scratch), &ogg_pages);
    try testing.expectEqual(@as(usize, 3), pages.len);
    try testing.expectEqual(@as(u8, 0x04), pages[2].flags);
    try testing.expectEqual(@as(usize, 0), pages[2].lacing.len);
    try testing.expect(dl.DeleteFile("WORK:refused.opus"));
}

test "no Ogg file without compression.library: MERR_UNSUPPORTED, and nothing left behind" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const sys = rig.sysLib();
    _ = sys.RemLibrary(rig.packer);
    try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, sdk.compression.COMPRESSIONNAME) == null);
    var err: i32 = 0;
    try testing.expect(rig.mb.OpenMediaWriter(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr("WORK:none.opus") },
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_OGG },
        .{},
    }, &err) == null);
    try testing.expectEqual(media.MERR_UNSUPPORTED, err);
    const dl = rig.dosLib();
    try testing.expect(dl.Lock("WORK:none.opus", dos.SHARED_LOCK) == null);
    rig.packer = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &rigs.compression_init.compression_library_tag, null) orelse return error.NoCompression));
}

test "a WebM written: its DocType webm, read back as Matroska; a track of a codec WebM does not carry refused" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    const writer = writerTo(mb, "WORK:clip.webm", media.MEDIA_WEBM, "Clip") orelse return error.NoWriter;
    const avc = [_]u8{ 1, 0x42, 0xC0, 0x1E, 0xFF, 0xE0, 0, 0xE0 };
    var h264: media.MediaTrack = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_H264, .width = 64, .height = 48, .config = &avc, .config_size = avc.len };
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &h264));
    const aac_setup = [_]u8{ 0x12, 0x08 };
    var aac: media.MediaTrack = .{ .kind = media.MTRACK_AUDIO, .codec = media.MCODEC_AAC, .rate = 44100, .channels = 1, .config = &aac_setup, .config_size = aac_setup.len };
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &aac));
    var text: media.MediaTrack = .{ .kind = media.MTRACK_TEXT, .codec = media.MCODEC_SRT };
    try testing.expectEqual(media.MERR_UNSUPPORTED, mb.AddMediaTrack(writer, &text));
    var av1: media.MediaTrack = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_AV1, .width = 64, .height = 48, .frame_rate = 25000 };
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &av1));
    try testing.expectEqual(@as(i32, 1), mb.AddMediaTrack(writer, &opusTrack(0)));
    const picture = [_]u8{ 0x12, 0x00, 0x0A, 0x0B };
    var sound_bytes: [8]u8 = undefined;
    const sound = opusPacket(&sound_bytes, 0, 5);
    for (0..3) |n| {
        const at = @as(i64, @intCast(n)) * 40_000;
        const frame: media.MediaPacket = .{ .data = &picture, .size = picture.len, .flags = if (n == 0) media.MPKT_KEY else 0, .pts = at, .dts = at, .duration = 40_000 };
        try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &frame));
        for (0..2) |half| {
            const heard = at + @as(i64, @intCast(half)) * 20_000 - 6_500;
            const packet: media.MediaPacket = .{ .data = sound.ptr, .size = 5, .flags = media.MPKT_KEY, .pts = heard, .dts = heard, .duration = 20_000 };
            try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 1, &packet));
        }
    }
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    try leave(&rig, "WORK:clip.webm", "clip.webm");
    const doc_type: []const u8 = &([_]u8{ 0x42, 0x82, 0x84 } ++ "webm".*);
    const bytes = try readBack(&rig, "WORK:clip.webm", &scratch);
    try testing.expect(std.mem.indexOf(u8, bytes[0..64], doc_type) != null);
    // Read as what it is, Matroska - found by its bytes or asked for as a
    // WebM.
    var err: i32 = -1;
    for ([_]u32{ media.MEDIA_UNKNOWN, media.MEDIA_WEBM }) |kind| {
        const file = mb.OpenMedia(&[_]utility.TagItem{
            .{ .tag = media.MDA_Name, .data = @intFromPtr("WORK:clip.webm") },
            .{ .tag = media.MDA_Kind, .data = kind },
            .{},
        }, &err) orelse return error.NoFile;
        defer mb.CloseMedia(file);
        var info: media.MediaInfo = .{};
        mb.GetMediaInfo(file, &info);
        try testing.expectEqual(media.MEDIA_MKV, info.kind);
        try testing.expectEqual(@as(u32, 2), info.tracks);
        var packet: media.MediaPacket = .{};
        try testing.expectEqual(media.MERR_OK, mb.ReadMediaPacket(file, 0, &packet));
        try testing.expectEqualSlices(u8, &picture, packet.data.?[0..packet.size]);
    }
    // Opus alone, asked for as Matroska: a WebM too, by its codecs.
    const sound_only = writerTo(mb, "WORK:sound.mka", media.MEDIA_MKV, "Sound") orelse return error.NoWriter;
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(sound_only, &opusTrack(0)));
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(sound_only));
    try testing.expect(std.mem.indexOf(u8, (try readBack(&rig, "WORK:sound.mka", &scratch))[0..64], doc_type) != null);
}

// --- a picture cropped ----------------------------------------------------------------

/// Bits written from the top of each byte on, for a sequence header made
/// by hand.
const TestBits = struct {
    bytes: [64]u8 = @splat(0),
    at: usize = 0,

    fn put(bits: *TestBits, value: u64, count: u6) void {
        var left = count;
        while (left > 0) {
            left -= 1;
            if ((value >> left) & 1 != 0) bits.bytes[bits.at / 8] |= @as(u8, 0x80) >> @intCast(bits.at % 8);
            bits.at += 1;
        }
    }

    fn bitsFor(value: u32) u6 {
        return @intCast(@max(1, 32 - @clz(value)));
    }
};

/// An av1C whose sequence header codes frames `width` x `height`: Main,
/// one operating point - or, `timed`, with its timing, a decoder model
/// and two operating points that say their delays, a picture's ticks
/// as uvlc() writes them.
fn av1Config(into: []u8, width: u32, height: u32, timed: bool) []const u8 {
    var bits: TestBits = .{};
    bits.put(0, 3); // seq_profile
    bits.put(0, 1); // still_picture
    bits.put(0, 1); // reduced_still_picture_header
    bits.put(@intFromBool(timed), 1); // timing_info_present_flag
    if (timed) {
        bits.put(1001, 32);
        bits.put(30000, 32);
        bits.put(1, 1); // equal_picture_interval
        bits.put(0b00100, 5); // uvlc: 3
        bits.put(1, 1); // decoder_model_info_present_flag
        bits.put(9, 5); // buffer_delay_length_minus_1
        bits.put(1, 32);
        bits.put(0, 5);
        bits.put(0, 5);
    }
    bits.put(@intFromBool(timed), 1); // initial_display_delay_present_flag
    bits.put(if (timed) 1 else 0, 5); // operating_points_cnt_minus_1
    for (0..@as(usize, if (timed) 2 else 1)) |_| {
        bits.put(0, 12);
        bits.put(if (timed) 9 else 5, 5); // seq_level_idx, a tier past 7
        if (timed) {
            bits.put(0, 1);
            bits.put(1, 1); // decoder_model_present_for_this_op
            bits.put(0x155, 10);
            bits.put(0x2AA, 10);
            bits.put(0, 1);
            bits.put(1, 1); // initial_display_delay_present_for_this_op
            bits.put(3, 4);
        }
    }
    const width_bits = TestBits.bitsFor(width - 1);
    const height_bits = TestBits.bitsFor(height - 1);
    bits.put(width_bits - 1, 4);
    bits.put(height_bits - 1, 4);
    bits.put(width - 1, width_bits);
    bits.put(height - 1, height_bits);
    // The rest, 22 bits of zeros: no frame ids, 64 x 64 superblocks,
    // every tool off, 8 bits, 4:2:0 in video's range, no film grain.
    bits.at += 22;
    const payload = (bits.at + 7) / 8;
    into[0] = 0x81;
    into[1] = 0x08;
    into[2] = 0x0C;
    into[3] = 0;
    into[4] = 0x0A; // OBU_SEQUENCE_HEADER, its size given
    into[5] = @intCast(payload);
    @memcpy(into[6..][0..payload], bits.bytes[0..payload]);
    return into[0 .. 6 + payload];
}

/// A Matroska file of one AV1 track - `track`, with no packet - written
/// and read back: the track as the reader describes it.
fn writtenTrack(rig: *Rig, track: *const media.MediaTrack) !media.MediaTrack {
    const mb = rig.mb;
    const writer = writerTo(mb, "WORK:crop.mkv", media.MEDIA_MKV, "Crop") orelse return error.NoWriter;
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, track));
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
    var err: i32 = -1;
    const file = rigs.openFile(mb, "WORK:crop.mkv", &err) orelse return error.NoFile;
    var read: media.MediaTrack = .{};
    const got = mb.GetMediaTrack(file, 0, &read);
    mb.CloseMedia(file);
    try testing.expectEqual(media.MERR_OK, got);
    try testing.expect(rig.dosLib().DeleteFile("WORK:crop.mkv"));
    // Its setup was the file's: gone with it.
    read.config = null;
    read.config_size = 0;
    return read;
}

test "AV1 coded larger than the film, as its sequence header says: written at the size coded, the rest cropped; read back and copied at the film's size" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const mb = rig.mb;
    try rig.write("WORK:av1.mp4", av1_flac_mp4);
    var err: i32 = -1;
    const film = rigs.openFile(mb, "WORK:av1.mp4", &err) orelse return error.NoFilm;
    defer mb.CloseMedia(film);
    var coded: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, 0, &coded));
    try testing.expectEqual(media.MCODEC_AV1, coded.codec);
    try testing.expectEqual(@as(u32, 64), coded.width);
    try testing.expectEqual(@as(u32, 48), coded.height);
    try testing.expectEqual(@as(u32, 0), coded.crop_right);

    // The film 58 x 44, its frames coded 64 x 48 as its av1C's sequence
    // header says: each kind writes 64 x 48 and the crop, and reads back
    // 58 x 44 with 6 columns and 4 rows cropped.
    const cases = [_]struct { name: [*:0]const u8, copy: [*:0]const u8, kind: u32, left: []const u8 }{
        .{ .name = "WORK:crop.mp4", .copy = "WORK:crop2.mp4", .kind = media.MEDIA_MP4, .left = "av1-cropped.mp4" },
        .{ .name = "WORK:crop.mkv", .copy = "WORK:crop2.mkv", .kind = media.MEDIA_MKV, .left = "av1-cropped.mkv" },
        .{ .name = "WORK:crop.webm", .copy = "WORK:crop2.webm", .kind = media.MEDIA_WEBM, .left = "av1-cropped.webm" },
    };
    for (cases) |case| {
        const writer = writerTo(mb, case.name, case.kind, "Crop") orelse return error.NoWriter;
        var track = coded;
        track.width = 58;
        track.height = 44;
        try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &track));
        try testing.expectEqual(@as(i64, 0), mb.SeekMedia(film, 0, 0));
        var packet: media.MediaPacket = .{};
        var count: u32 = 0;
        while (mb.ReadMediaPacket(film, 0, &packet) == media.MERR_OK) : (count += 1) {
            try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &packet));
        }
        try testing.expectEqual(@as(u32, 20), count);
        try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
        try leave(&rig, case.name, case.left);

        const bytes = try readBack(&rig, case.name, &scratch);
        if (case.kind == media.MEDIA_MP4) {
            // The sample entry 64 x 48, its pixels square, the clean
            // aperture 58 x 44 a centre 3 columns and 2 rows left and up
            // of the picture's - the box next -, the track's header 64 x
            // 48.
            const entry = std.mem.indexOfPos(u8, bytes, std.mem.indexOf(u8, bytes, "stsd").?, "av01").?;
            try testing.expectEqualSlices(u8, &.{ 0, 64, 0, 48 }, bytes[entry + 4 + 24 ..][0..4]);
            const pasp = std.mem.indexOf(u8, bytes, "pasp").?;
            try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 40 }, bytes[pasp + 4 ..][0..12]);
            const clap = std.mem.indexOf(u8, bytes, "clap").?;
            try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 58, 0, 0, 0, 1, 0, 0, 0, 44, 0, 0, 0, 1, 0xFF, 0xFF, 0xFF, 0xFA, 0, 0, 0, 2, 0xFF, 0xFF, 0xFF, 0xFC, 0, 0, 0, 2 }, bytes[clap + 4 ..][0..32]);
            const tkhd = std.mem.indexOf(u8, bytes, "tkhd").?;
            try testing.expectEqualSlices(u8, &.{ 0, 64, 0, 0, 0, 48, 0, 0 }, bytes[tkhd + 4 + 76 ..][0..8]);
        } else {
            // PixelWidth 64, PixelHeight 48, PixelCropBottom 4,
            // PixelCropRight 6, and no display size.
            const sizes = [_]u8{ 0xB0, 0x81, 64, 0xBA, 0x81, 48, 0x54, 0xAA, 0x81, 4, 0x54, 0xDD, 0x81, 6 };
            const at = std.mem.indexOf(u8, bytes, &sizes).?;
            try testing.expect(!std.mem.eql(u8, bytes[at + sizes.len ..][0..2], &.{ 0x54, 0xB0 }));
        }

        const copy = rigs.openFile(mb, case.name, &err) orelse return error.NoCopy;
        var read: media.MediaTrack = .{};
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(copy, 0, &read));
        mb.CloseMedia(copy);
        try testing.expectEqual(@as(u32, 58), read.width);
        try testing.expectEqual(@as(u32, 44), read.height);
        try testing.expectEqual(@as(u32, 0), read.crop_left);
        try testing.expectEqual(@as(u32, 0), read.crop_top);
        try testing.expectEqual(@as(u32, 6), read.crop_right);
        try testing.expectEqual(@as(u32, 4), read.crop_bottom);
        try testing.expectEqualSlices(u8, coded.config.?[0..coded.config_size], read.config.?[0..read.config_size]);

        // Copied as it was read: the crop kept, every packet the same.
        const copied = try copyFile(mb, case.name, case.copy, if (case.kind == media.MEDIA_WEBM) media.MEDIA_MKV else case.kind);
        const again = rigs.openFile(mb, case.copy, &err) orelse return error.NoCopy;
        var kept: media.MediaTrack = .{};
        try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(again, 0, &kept));
        mb.CloseMedia(again);
        try testing.expectEqual(@as(u32, 58), kept.width);
        try testing.expectEqual(@as(u32, 6), kept.crop_right);
        try testing.expectEqual(@as(u32, 4), kept.crop_bottom);
        try expectFilesAlike(mb, case.name, case.copy, copied, if (case.kind == media.MEDIA_MP4) .same else .milliseconds, case.kind == media.MEDIA_MP4);
        try testing.expect(rig.dosLib().DeleteFile(case.name));
        try testing.expect(rig.dosLib().DeleteFile(case.copy));
    }
}

test "a crop given, and the sequence header read past its timing, its decoder model and its operating points; no crop where the frames are 64 or more larger" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    var room: [96]u8 = undefined;

    // 1234 x 644 coded 1280 x 656, a header with all its parts: 46
    // columns and 12 rows cropped.
    var track: media.MediaTrack = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_AV1, .width = 1234, .height = 644, .frame_rate = 30000 };
    var config = av1Config(&room, 1280, 656, true);
    track.config = config.ptr;
    track.config_size = @intCast(config.len);
    var read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 1234), read.width);
    try testing.expectEqual(@as(u32, 644), read.height);
    try testing.expectEqual(@as(u32, 46), read.crop_right);
    try testing.expectEqual(@as(u32, 12), read.crop_bottom);

    // 1920 x 1080 coded 1920 x 1082: two rows.
    config = av1Config(&room, 1920, 1082, false);
    track = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_AV1, .width = 1920, .height = 1080, .config = config.ptr, .config_size = @intCast(config.len) };
    read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 1080), read.height);
    try testing.expectEqual(@as(u32, 0), read.crop_right);
    try testing.expectEqual(@as(u32, 2), read.crop_bottom);

    // A crop given - a letterbox - and the frames two rows taller still:
    // the two rows added at the bottom.
    track.height = 800;
    track.crop_top = 140;
    track.crop_bottom = 140;
    read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 800), read.height);
    try testing.expectEqual(@as(u32, 140), read.crop_top);
    try testing.expectEqual(@as(u32, 142), read.crop_bottom);

    // Frames 64 columns wider than the film - another size, not an
    // encoder's padding - or smaller: nothing cropped.
    config = av1Config(&room, 1344, 656, false);
    track = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_AV1, .width = 1280, .height = 650, .config = config.ptr, .config_size = @intCast(config.len) };
    read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 1280), read.width);
    try testing.expectEqual(@as(u32, 650), read.height);
    try testing.expectEqual(@as(u32, 0), read.crop_right + read.crop_bottom);
    config = av1Config(&room, 1200, 640, false);
    track.config = config.ptr;
    track.config_size = @intCast(config.len);
    read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 1280), read.width);
    try testing.expectEqual(@as(u32, 0), read.crop_right + read.crop_bottom);
    // A sequence header cut short, and an av1C without one: nothing.
    config = av1Config(&room, 1280, 656, true);
    room[5] = 12;
    track.config_size = 6 + 12;
    track.width = 1234;
    track.config = config.ptr;
    read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 0), read.crop_right + read.crop_bottom);
    track.config_size = 4;
    read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 0), read.crop_right + read.crop_bottom);
    // Not AV1: as given.
    const avc = [_]u8{ 1, 0x42, 0xC0, 0x1E, 0xFF, 0xE0, 0, 0xE0 };
    track = .{ .kind = media.MTRACK_VIDEO, .codec = media.MCODEC_H264, .width = 1234, .height = 644, .config = &avc, .config_size = avc.len };
    read = try writtenTrack(&rig, &track);
    try testing.expectEqual(@as(u32, 1234), read.width);
    try testing.expectEqual(@as(u32, 0), read.crop_right + read.crop_bottom);
}

/// More memory for a film of the host's, lent only when one is asked
/// for.
var more: [64 * 1024 * 1024]u8 align(16) = undefined;

test "films of the host's copied into both kinds, with MEDIA_REMUX_IN and MEDIA_REMUX_OUT" {
    const list = std.testing.environ.getPosix("MEDIA_REMUX_IN") orelse return;
    const out = std.testing.environ.getPosix("MEDIA_REMUX_OUT") orelse return;
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    const region = rig.sysLib().AddMemList(more.len, exec.MEMF_ANY, 0, &more, "more").?;
    defer rig.sysLib().Remove(&region.node);
    const mb = rig.mb;
    const dl = rig.dosLib();
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const room = try arena.allocator().alloc(u8, 32 << 20);
    var paths = std.mem.splitScalar(u8, list, ',');
    while (paths.next()) |in| {
        const bytes = try std.Io.Dir.cwd().readFileAlloc(testing.io, in, arena.allocator(), .limited(24 << 20));
        try rig.write("WORK:in", bytes);
        const name = std.fs.path.basename(in);
        for ([_]u32{ media.MEDIA_MP4, media.MEDIA_MKV }) |kind| {
            const to: [*:0]const u8 = if (kind == media.MEDIA_MP4) "WORK:out.mp4" else "WORK:out.mkv";
            _ = try copyFile(mb, "WORK:in", to, kind);
            const fh = dl.Open(to, dos.MODE_OLDFILE) orelse return error.NoFile;
            const got = dl.Read(fh, room.ptr, @intCast(room.len));
            _ = dl.Close(fh);
            var path: [512]u8 = undefined;
            const full = try std.fmt.bufPrint(&path, "{s}/{s}.{s}", .{ out, name, if (kind == media.MEDIA_MP4) "mp4" else "mkv" });
            try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = full, .data = room[0..@intCast(got)] });
            try testing.expect(dl.DeleteFile(to));
        }
        try testing.expect(dl.DeleteFile("WORK:in"));
    }
}
