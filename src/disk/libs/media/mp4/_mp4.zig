// SPDX-License-Identifier: MIT
//! An MP4 - ISO's base media file format, and QuickTime's MOV it comes
//! from - opened: its index found and read, its tracks made out of it.
//!
//! **The file** is a run of boxes, each its size, its kind - four
//! letters - and its body; some hold more boxes. The index is the `moov`
//! box: read whole into memory, wherever it lies in a file. Through a read
//! function the boxes are passed in order, so the index has to come before
//! the packets (`mdat`). A file in fragments - its packets indexed in
//! `moof` boxes among them, `mvex` in the `moov` saying so - has every
//! fragment walked once at open (`fragments.zig`), for each track's
//! totals and the list a seek looks in; it is read where it lies, not
//! through a read function.
//!
//! **A track** (`trak`) is its header (`tkhd`: its number, a picture's
//! size), its media's header (`mdhd`: its timescale, its language), its
//! handler (`hdlr`: pictures, sound or text), its first sample entry
//! (`stsd`: the codec and the setup it wants, a picture's size coded and
//! the part of it shown - its clean aperture, `clap` -, which is the
//! track's size, the rest its crop), its sample tables
//! (`cursor.zig`) and its edits (`elst`): where presenting starts in the
//! track - past an encoder's priming - for how long, and the time of
//! nothing before it. Only the first edit that shows the track is used.
//!
//! The tags - `udta`'s `meta`/`ilst`, the chapters - are `tags.zig`'s.
//! An MP4 is written in fragments by `writer.zig`.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const _file = @import("../file/_file.zig");
const File = _file.File;
const Track = _file.Track;
const be16 = _file.be16;
const be32 = _file.be32;
const be64 = _file.be64;
const cursor = @import("cursor.zig");
const packets = @import("packets.zig");
const tags = @import("tags.zig");
const writer = @import("writer.zig");
const fragments = @import("fragments.zig");

/// The largest index read: a film of hours has a few megabytes.
const max_index: u64 = 256 * 1024 * 1024;

/// A box's kind from its four letters.
pub fn kind(comptime letters: *const [4]u8) u32 {
    return @as(u32, letters[0]) << 24 | @as(u32, letters[1]) << 16 | @as(u32, letters[2]) << 8 | letters[3];
}

pub const Box = struct {
    kind: u32,
    body: []const u8,
};

/// The boxes in a run of bytes, one after the other. A box that says it
/// is larger than what is left ends the run.
pub const Boxes = struct {
    rest: []const u8,

    pub fn next(boxes: *Boxes) ?Box {
        const rest = boxes.rest;
        if (rest.len < 8) return null;
        var size: u64 = be32(rest[0..4]);
        var head: usize = 8;
        if (size == 1) {
            if (rest.len < 16) return null;
            size = be64(rest[8..16]);
            head = 16;
        } else if (size == 0) {
            size = rest.len;
        }
        if (size < head or size > rest.len) {
            boxes.rest = &.{};
            return null;
        }
        const length: usize = @intCast(size);
        boxes.rest = rest[length..];
        return .{ .kind = be32(rest[4..8]), .body = rest[head..length] };
    }
};

/// The body of the first box of `wanted` in `bytes`, or null.
pub fn child(bytes: []const u8, wanted: u32) ?[]const u8 {
    var boxes = Boxes{ .rest = bytes };
    while (boxes.next()) |box| {
        if (box.kind == wanted) return box.body;
    }
    return null;
}

/// The kinds a QuickTime file may begin with, besides ISO's `ftyp`.
fn opening(word: u32) bool {
    return switch (word) {
        kind("ftyp"), kind("moov"), kind("mdat"), kind("wide"), kind("free"), kind("skip"), kind("pnot") => true,
        else => false,
    };
}

/// Whether the first bytes of a file are an MP4's: a box of a kind one
/// begins with, and a size that fits.
pub fn identify(bytes: []const u8) bool {
    if (bytes.len < 8) return false;
    const size = be32(bytes[0..4]);
    if (size != 1 and size < 8) return false;
    return opening(be32(bytes[4..8]));
}

/// What the kind keeps of a track: the sample tables, where they lie in
/// the index, and where the cursor is in them; where presenting starts in
/// the track's ticks (its edit), and the microseconds of nothing before
/// the track begins; the number of the text track that names this one's
/// chapters (`tref`'s `chap`), 0 for none; its fragments.
pub const Own = struct {
    tables: cursor.Tables,
    at: cursor.Cursor,
    media_start: i64,
    empty_us: i64,
    chapter_ref: u32,
    frag: fragments.Fragments,
};

/// What the kind keeps of a file.
pub const State = struct {
    movie_timescale: u32,
    tracks: [_file.max_tracks]Own,
};

fn stateOf(file: *File) *State {
    return @ptrCast(@alignCast(file.state.?));
}

pub fn own(track: *const Track) *Own {
    return @ptrCast(@alignCast(track.own.?));
}

pub const read = packets.read;
pub const seek = packets.seek;

pub const startWriting = writer.startWriting;
pub const addTrack = writer.addTrack;
pub const writePacket = writer.writePacket;
pub const finishWriting = writer.finishWriting;

/// The memory the kind holds of the file given back: the tracks'
/// fragments.
pub fn free(file: *File) void {
    const state = stateOf(file);
    for (&state.tracks) |*mine| fragments.free(file.base.sys_base, &mine.frag);
}

/// The file's index found and read, its tracks and tags made out of it;
/// with `check`, MERR_UNKNOWN when its first box is not an MP4's.
pub fn open(file: *File, check: bool) i32 {
    const sys = file.base.sys_base;
    const state = _file.stateOf(file, State) orelse return media.MERR_NOMEMORY;
    for (&file.tracks, &state.tracks) |*track, *mine| track.own = mine;
    var at: u64 = 0;
    var header: [16]u8 = undefined;
    while (file.index == null) {
        if (file.size != 0 and at + 8 > file.size) break;
        if (!_file.readAt(file, at, header[0..8])) break;
        if (at == 0 and check and !identify(header[0..8])) return media.MERR_UNKNOWN;
        var size: u64 = be32(header[0..4]);
        const box = be32(header[4..8]);
        var head: u64 = 8;
        if (size == 1) {
            if (!_file.readAt(file, at + 8, header[8..16])) return media.MERR_CORRUPT;
            size = be64(header[8..16]);
            head = 16;
        } else if (size == 0) {
            // To the end of the file.
            if (file.size == 0) {
                if (box != kind("moov")) break;
                return media.MERR_UNSUPPORTED;
            }
            size = file.size - at;
        }
        if (size < head) return media.MERR_CORRUPT;
        switch (box) {
            kind("moov") => {
                const length = size - head;
                if (length > max_index) return media.MERR_UNSUPPORTED;
                const memory = sys.AllocVec(@intCast(length), exec.MEMF_ANY) orelse return media.MERR_NOMEMORY;
                file.index = @ptrCast(memory);
                file.index_size = @intCast(length);
                if (!_file.readAt(file, at + head, file.index.?[0..file.index_size])) return media.MERR_READ;
            },
            // Through a read function the packets would be passed before
            // the index is known.
            kind("mdat") => if (!_file.seekable(file)) return media.MERR_UNSUPPORTED,
            else => {},
        }
        at += size;
    }
    if (file.index == null) return if (at == 0) media.MERR_READ else media.MERR_CORRUPT;
    return movie(file, at);
}

/// The tracks and the tags out of the index; the fragments from
/// `fragments_at` on - the box after the index - where it says there are.
fn movie(file: *File, fragments_at: u64) i32 {
    const index = file.index.?[0..file.index_size];
    var duration: u64 = 0;
    if (child(index, kind("mvhd"))) |mvhd| {
        if (mvhd.len >= 20 and mvhd[0] == 0) {
            stateOf(file).movie_timescale = be32(mvhd[12..16]);
            duration = be32(mvhd[16..20]);
        } else if (mvhd.len >= 32) {
            stateOf(file).movie_timescale = be32(mvhd[20..24]);
            duration = be64(mvhd[24..32]);
        }
    }
    var traks: [_file.max_tracks][]const u8 = undefined;
    var boxes = Boxes{ .rest = index };
    while (boxes.next()) |box| {
        if (box.kind != kind("trak") or file.track_count == _file.max_tracks) continue;
        const track = &file.tracks[file.track_count];
        if (makeTrack(file, box.body, track)) {
            traks[file.track_count] = box.body;
            file.track_count += 1;
        }
    }
    var totals: [_file.max_tracks]fragments.Totals = @splat(.{});
    if (child(index, kind("mvex"))) |mvex| {
        const scanned = fragments.scan(file, mvex, fragments_at, totals[0..file.track_count]);
        if (scanned != media.MERR_OK) return scanned;
    }
    for (file.tracks[0..file.track_count], traks[0..file.track_count], totals[0..file.track_count]) |*track, trak, *total| {
        measure(file, trak, track, total);
    }

    const info = &file.info;
    info.kind = media.MEDIA_MP4;
    info.tracks = file.track_count;
    info.seekable = @intFromBool(_file.seekable(file));
    info.duration = @intCast(@max(0, _file.micros(@intCast(duration), stateOf(file).movie_timescale)));
    for (file.tracks[0..file.track_count], 0..) |*track, n| {
        info.duration = @max(info.duration, track.info.duration);
        if (track.info.kind == media.MTRACK_VIDEO and info.video == ~@as(u32, 0)) info.video = @intCast(n);
        if (track.info.kind == media.MTRACK_AUDIO and info.audio == ~@as(u32, 0)) info.audio = @intCast(n);
    }
    tags.read(file, index);
    _file.copyName(&info.title, &file.tags.title);
    _file.copyName(&info.artist, &file.tags.artist);
    _file.copyName(&info.album, &file.tags.album);
    return media.MERR_OK;
}

/// A track out of its `trak` box: false for one with no media in it.
fn makeTrack(file: *File, trak: []const u8, track: *Track) bool {
    const out = &track.info;
    // What a track says nothing of is what MediaTrack says it is - the
    // colours "unspecified", not the zero the memory came as.
    out.* = .{};
    if (child(trak, kind("tkhd"))) |tkhd| {
        if (tkhd.len >= 84 and tkhd[0] == 0) {
            out.id = be32(tkhd[12..16]);
            out.width = be32(tkhd[76..80]) >> 16;
            out.height = be32(tkhd[80..84]) >> 16;
        } else if (tkhd.len >= 96) {
            out.id = be32(tkhd[20..24]);
            out.width = be32(tkhd[88..92]) >> 16;
            out.height = be32(tkhd[92..96]) >> 16;
        }
    }
    if (child(trak, kind("tref"))) |tref| {
        if (child(tref, kind("chap"))) |chap| {
            if (chap.len >= 4) own(track).chapter_ref = be32(chap[0..4]);
        }
    }
    const mdia = child(trak, kind("mdia")) orelse return false;
    const mdhd = child(mdia, kind("mdhd")) orelse return false;
    var language: u16 = 0;
    if (mdhd.len >= 24 and mdhd[0] == 0) {
        out.timescale = be32(mdhd[12..16]);
        language = be16(mdhd[20..22]);
    } else if (mdhd.len >= 34) {
        out.timescale = be32(mdhd[20..24]);
        language = be16(mdhd[32..34]);
    } else return false;
    if (out.timescale == 0) return false;
    languageOf(language, &out.language);

    if (child(mdia, kind("hdlr"))) |hdlr| {
        if (hdlr.len >= 12) {
            out.kind = switch (be32(hdlr[8..12])) {
                kind("vide") => media.MTRACK_VIDEO,
                kind("soun") => media.MTRACK_AUDIO,
                kind("text"), kind("sbtl"), kind("subt") => media.MTRACK_TEXT,
                else => media.MTRACK_OTHER,
            };
        }
        if (hdlr.len > 24) handlerName(file, hdlr[24..], &out.name);
    }
    const minf = child(mdia, kind("minf")) orelse return false;
    const stbl = child(minf, kind("stbl")) orelse return false;
    if (child(stbl, kind("stsd"))) |stsd| sampleEntry(track, stsd);
    readTables(&own(track).tables, stbl);
    if (!own(track).tables.sound()) own(track).tables = .{};
    return true;
}

/// A track's totals - its packets, its length and where presenting
/// starts, its largest packet, its rate - from its sample tables and the
/// fragments counted after them, and its cursor at the first packet.
fn measure(file: *File, trak: []const u8, track: *Track, fragmented: *const fragments.Totals) void {
    const out = &track.info;
    const t = &own(track).tables;
    out.packets = t.samples + fragmented.packets;
    const total = @max(cursor.totalTicks(t), fragmented.end);
    edits(file, trak, track, total);
    out.duration = @intCast(_file.micros(@intCast(out.length), out.timescale) + own(track).empty_us);
    var bytes: u64 = fragmented.bytes;
    var largest: u32 = fragmented.largest;
    for (0..t.samples) |n| {
        const size = t.sizeOf(@intCast(n));
        bytes += size;
        largest = @max(largest, size);
    }
    out.max_packet = largest;
    if (total != 0) {
        if (out.bitrate == 0) out.bitrate = @intCast(@min(bytes * 8 * out.timescale / total, std.math.maxInt(u32)));
        if (out.kind == media.MTRACK_VIDEO) out.frame_rate = @intCast(@min(@as(u64, out.packets) * 1000 * out.timescale / total, std.math.maxInt(u32)));
    }
    cursor.reset(t, &own(track).at);
}

/// Where presenting starts in the track and for how long, from its edits:
/// edits of nothing before it are time before the track begins; the
/// first that shows the track says where in it, and for how long in the
/// movie's timescale. Without edits, all of it from the start - or what
/// iTunes's own note of the priming says.
fn edits(file: *File, trak: []const u8, track: *Track, total: u64) void {
    const out = &track.info;
    var start: i64 = 0;
    var length: ?u64 = null;
    var empty: u64 = 0;
    const elst = if (child(trak, kind("edts"))) |edts| child(edts, kind("elst")) else null;
    if (elst) |list| {
        if (list.len >= 8) {
            const wide = list[0] == 1;
            const size: usize = if (wide) 20 else 12;
            const count = be32(list[4..8]);
            var n: usize = 0;
            while (n < count and 8 + (n + 1) * size <= list.len) : (n += 1) {
                const entry = list[8 + n * size ..];
                const span: u64 = if (wide) be64(entry[0..8]) else be32(entry[0..4]);
                const time: i64 = if (wide) @bitCast(be64(entry[8..16])) else @as(i32, @bitCast(be32(entry[4..8])));
                if (time == -1) {
                    empty += span;
                    continue;
                }
                start = time;
                if (span != 0 and stateOf(file).movie_timescale != 0) {
                    length = (span * out.timescale + stateOf(file).movie_timescale / 2) / stateOf(file).movie_timescale;
                }
                break;
            }
        }
    }
    if (elst == null and out.kind == media.MTRACK_AUDIO) {
        if (tags.priming(file.index.?[0..file.index_size])) |gap| {
            start = gap.delay;
            length = gap.length;
        }
    }
    if (start < 0) start = 0;
    own(track).media_start = start;
    own(track).empty_us = _file.micros(@intCast(empty), stateOf(file).movie_timescale);
    out.delay = @intCast(@min(start, std.math.maxInt(u32)));
    // What is left after the start: frames shown after they are decoded
    // (`ctts`) are shown up to the start's ticks later, so for them the
    // decode times' whole length.
    const shown_later = own(track).tables.ctts.len != 0 or own(track).frag.shown_later;
    const rest: u64 = if (shown_later) total else total -| @as(u64, @intCast(start));
    out.length = if (length) |presented| @min(presented, rest) else rest;
}

/// ISO 639-2 from the three letters mdhd packs in five bits each; "und"
/// for none, or QuickTime's numbers of a Macintosh language.
fn languageOf(packed_letters: u16, into: *[4]u8) void {
    if (packed_letters < 0x400) {
        const code = if (packed_letters < macintosh_languages.len) macintosh_languages[packed_letters] else "und";
        into.* = (code ++ "\x00").*;
        return;
    }
    if (packed_letters == 0x7FFF) {
        into.* = "und\x00".*;
        return;
    }
    into[0] = @intCast(((packed_letters >> 10) & 0x1F) + 0x60);
    into[1] = @intCast(((packed_letters >> 5) & 0x1F) + 0x60);
    into[2] = @intCast((packed_letters & 0x1F) + 0x60);
    into[3] = 0;
}

/// QuickTime's first Macintosh languages, by number, in ISO 639-2.
const macintosh_languages = [_]*const [3]u8{
    "eng", "fra", "deu", "ita", "nld", "swe", "spa", "dan", "por", "nor",
    "heb", "jpn", "ara", "fin", "ell", "isl", "mlt", "tur", "hrv", "zho",
    "urd", "hin", "tha", "kor", "lit", "pol", "hun", "est", "lav", "sme",
};

/// A handler's name: NUL-terminated in an MP4, a counted string in a MOV.
fn handlerName(file: *const File, bytes: []const u8, into: *[64]u8) void {
    var text = bytes;
    if (text.len > 0 and text[0] == text.len - 1) text = text[1..];
    _file.copyUtf8(file, into, text);
}

/// The sample tables of a track's `stbl`, where they lie.
fn readTables(t: *cursor.Tables, stbl: []const u8) void {
    t.stts = entries(child(stbl, kind("stts")), 8, 8);
    t.ctts = entries(child(stbl, kind("ctts")), 8, 8);
    t.stsc = entries(child(stbl, kind("stsc")), 8, 12);
    if (child(stbl, kind("stco"))) |stco| {
        t.chunks = entries(stco, 8, 4);
        t.chunk_count = @intCast(t.chunks.len / 4);
    } else if (child(stbl, kind("co64"))) |co64| {
        t.chunks = entries(co64, 8, 8);
        t.chunk_count = @intCast(t.chunks.len / 8);
        t.wide_chunks = true;
    }
    if (child(stbl, kind("stss"))) |stss| {
        t.syncs = entries(stss, 8, 4);
        t.has_syncs = true;
    }
    if (child(stbl, kind("stsz"))) |stsz| {
        if (stsz.len < 12) return;
        t.fixed_size = be32(stsz[4..8]);
        t.samples = be32(stsz[8..12]);
        t.sizes = stsz[12..];
        t.size_bits = 32;
    } else if (child(stbl, kind("stz2"))) |stz2| {
        if (stz2.len < 12) return;
        t.size_bits = stz2[7];
        if (t.size_bits != 4 and t.size_bits != 8 and t.size_bits != 16) return;
        t.samples = be32(stz2[8..12]);
        t.sizes = stz2[12..];
    }
}

/// A table's entries: its body past the version, the flags and the count,
/// as many whole entries as the count says and the body holds.
fn entries(body: ?[]const u8, head: usize, size: usize) []const u8 {
    const table = body orelse return &.{};
    if (table.len < head) return &.{};
    const count: usize = be32(table[head - 4 .. head]);
    const room = (table.len - head) / size;
    return table[head..][0 .. @min(count, room) * size];
}

/// The codec of a track's first sample entry, and what it says of the
/// picture or the sound.
fn sampleEntry(track: *Track, stsd: []const u8) void {
    if (stsd.len < 8 or be32(stsd[4..8]) == 0) return;
    var boxes = Boxes{ .rest = stsd[8..] };
    const entry = boxes.next() orelse return;
    switch (track.info.kind) {
        media.MTRACK_AUDIO => soundEntry(&track.info, entry.kind, entry.body),
        media.MTRACK_VIDEO => pictureEntry(&track.info, entry.kind, entry.body),
        media.MTRACK_TEXT => {
            if (entry.kind == kind("tx3g") or entry.kind == kind("text")) track.info.codec = media.MCODEC_TEXT;
        },
        else => {},
    }
}

/// A sound's sample entry: its channels, its bits and its rate - in the
/// layout of each of QuickTime's versions - and its codec's own box.
fn soundEntry(out: *media.MediaTrack, format: u32, body: []const u8) void {
    if (body.len < 28) return;
    const version = be16(body[8..10]);
    out.channels = be16(body[16..18]);
    out.bits = be16(body[18..20]);
    out.rate = be32(body[24..28]) >> 16;
    var extra: usize = 28;
    if (version == 1) extra = 44;
    if (version == 2 and body.len >= 64) {
        extra = 64;
        out.rate = @intFromFloat(@as(f64, @bitCast(be64(body[32..40]))));
        out.channels = be32(body[40..44]);
        out.bits = be32(body[48..52]);
    }
    if (out.rate == 0) out.rate = out.timescale;
    const children = if (body.len >= extra) body[extra..] else &[_]u8{};
    switch (format) {
        kind("mp4a") => {
            var esds = child(children, kind("esds"));
            if (esds == null) {
                if (child(children, kind("wave"))) |wave| esds = child(wave, kind("esds"));
            }
            if (esds) |box| elementary(out, box);
            if (out.codec == media.MCODEC_AAC) out.bits = 0;
        },
        kind(".mp3") => {
            out.codec = media.MCODEC_MP3;
            out.bits = 0;
        },
        kind("alac") => {
            out.codec = media.MCODEC_ALAC;
            if (child(children, kind("alac"))) |cookie| setup(out, cookie, 4);
        },
        kind("ac-3") => out.codec = media.MCODEC_AC3,
        kind("ec-3") => out.codec = media.MCODEC_EAC3,
        kind("dtsc"), kind("dtsh"), kind("dtsl") => out.codec = media.MCODEC_DTS,
        kind("Opus") => {
            out.codec = media.MCODEC_OPUS;
            if (child(children, kind("dOps"))) |dops| setup(out, dops, 0);
        },
        kind("fLaC") => {
            out.codec = media.MCODEC_FLAC;
            if (child(children, kind("dfLa"))) |dfla| setup(out, dfla, 4);
        },
        else => {},
    }
}

/// A picture's sample entry: its size, and its codec's setup box.
fn pictureEntry(out: *media.MediaTrack, format: u32, body: []const u8) void {
    if (body.len < 78) return;
    const width = be16(body[24..26]);
    const height = be16(body[26..28]);
    if (width != 0) out.width = width;
    if (height != 0) out.height = height;
    const children = body[78..];
    switch (format) {
        kind("avc1"), kind("avc3") => {
            out.codec = media.MCODEC_H264;
            if (child(children, kind("avcC"))) |avcc| setup(out, avcc, 0);
        },
        kind("hvc1"), kind("hev1") => {
            out.codec = media.MCODEC_H265;
            if (child(children, kind("hvcC"))) |hvcc| setup(out, hvcc, 0);
        },
        kind("mp4v") => {
            out.codec = media.MCODEC_MPEG4V;
            if (child(children, kind("esds"))) |esds| elementary(out, esds);
        },
        kind("vp08") => out.codec = media.MCODEC_VP8,
        kind("vp09") => out.codec = media.MCODEC_VP9,
        kind("av01") => {
            out.codec = media.MCODEC_AV1;
            if (child(children, kind("av1C"))) |av1c| setup(out, av1c, 0);
        },
        kind("jpeg"), kind("mjpa"), kind("mjpb"), kind("MJPG") => out.codec = media.MCODEC_MJPEG,
        else => {},
    }
    colours(out, children);
    if (child(children, kind("clap"))) |clap| aperture(out, clap);
}

/// The clean aperture (`clap`, ISO 14496-12 12.1.4): the part of the
/// picture shown, its width and height, and its centre's offset from the
/// picture's, each a fraction. The track's size becomes the part's, the
/// rest its crop - where the part lies on whole pixels inside the
/// picture; else the whole picture is shown.
fn aperture(out: *media.MediaTrack, clap: []const u8) void {
    if (clap.len < 32) return;
    const width = whole(be32(clap[0..4]), be32(clap[4..8])) orelse return;
    const height = whole(be32(clap[8..12]), be32(clap[12..16])) orelse return;
    if (width == 0 or height == 0 or width > out.width or height > out.height) return;
    // The left edge, in halves: twice the offset, and the width left
    // over.
    const left = halves(be32(clap[16..20]), be32(clap[20..24])) orelse return;
    const top = halves(be32(clap[24..28]), be32(clap[28..32])) orelse return;
    const left_twice = left + (@as(i64, out.width) - width);
    const top_twice = top + (@as(i64, out.height) - height);
    if (left_twice < 0 or top_twice < 0 or @rem(left_twice, 2) != 0 or @rem(top_twice, 2) != 0) return;
    const crop_left: u32 = @intCast(@divExact(left_twice, 2));
    const crop_top: u32 = @intCast(@divExact(top_twice, 2));
    if (crop_left + width > out.width or crop_top + height > out.height) return;
    out.crop_left = crop_left;
    out.crop_top = crop_top;
    out.crop_right = out.width - width - crop_left;
    out.crop_bottom = out.height - height - crop_top;
    out.width = width;
    out.height = height;
}

/// A fraction that is a whole number of pixels, or null.
fn whole(numerator: u32, denominator: u32) ?u32 {
    if (denominator == 0 or numerator % denominator != 0) return null;
    return numerator / denominator;
}

/// Twice a signed fraction, where that is whole, or null.
fn halves(numerator: u32, denominator: u32) ?i64 {
    const signed: i64 = @as(i32, @bitCast(numerator));
    const below: i64 = denominator;
    if (below == 0 or @rem(2 * signed, below) != 0) return null;
    return @divExact(2 * signed, below);
}

/// What the sample entry says its numbers mean: the `colr` box (ISO
/// 14496-12, `nclx` or QuickTime's `nclc`), VP9's `vpcC` where there is
/// one - a VP9 stream says none of this itself - and the two boxes of
/// HDR10's light, `mdcv` (the mastering display) and `clli` (the
/// brightest pixel). All of it in H.273's numbering, as `MediaTrack`
/// keeps it.
fn colours(out: *media.MediaTrack, children: []const u8) void {
    if (child(children, kind("colr"))) |box| {
        const what = if (box.len >= 4) be32(box[0..4]) else 0;
        if ((what == kind("nclx") or what == kind("nclc")) and box.len >= 10) {
            out.primaries = small(be16(box[4..6]));
            out.transfer = small(be16(box[6..8]));
            out.matrix = small(be16(box[8..10]));
            // nclx has a byte more, the full range flag at its top.
            if (what == kind("nclx") and box.len >= 11) out.range = if (box[10] & 0x80 != 0) 2 else 1;
        }
    }
    if (child(children, kind("vpcC"))) |box| {
        if (box.len >= 10) {
            out.range = if (box[6] & 1 != 0) 2 else 1;
            out.primaries = box[7];
            out.transfer = box[8];
            out.matrix = box[9];
        }
    }
    var mastering: u32 = 0;
    var content: u32 = 0;
    if (child(children, kind("mdcv"))) |box| {
        // Three primaries and the white point first, six words of them,
        // then the maximum in ten-thousandths of a candela.
        if (box.len >= 24) mastering = be32(box[16..20]) / 10000;
    }
    if (child(children, kind("clli"))) |box| {
        if (box.len >= 4) content = be16(box[0..2]);
    }
    const peak = if (mastering != 0 and content != 0)
        @min(mastering, content)
    else if (mastering != 0) mastering else content;
    if (peak != 0) out.peak = @truncate(@min(peak, 10000));
}

/// A number as a description, which is a byte: anything larger is a file
/// saying something no standard has, and nothing.
fn small(value: u32) u8 {
    return if (value <= 255) @truncate(value) else 2;
}

/// A box's body, past `skip` bytes of its own header, as the setup.
fn setup(out: *media.MediaTrack, body: []const u8, skip: usize) void {
    if (body.len <= skip) return;
    out.config = body[skip..].ptr;
    out.config_size = @intCast(body.len - skip);
}

/// An `esds` box: the elementary stream's descriptor, the decoder's
/// config in it - what codec, at what rate - and the codec's own setup
/// in that.
fn elementary(out: *media.MediaTrack, esds: []const u8) void {
    if (esds.len < 4) return;
    var at: usize = 4;
    var descriptor = descriptorAt(esds, &at) orelse return;
    if (descriptor.tag == 0x03) {
        // ES_Descriptor: its number, its flags, what they add.
        const body = descriptor.body;
        if (body.len < 3) return;
        var inner: usize = 3;
        const flags = body[2];
        if (flags & 0x80 != 0) inner += 2;
        if (flags & 0x40 != 0) {
            if (inner >= body.len) return;
            inner += 1 + @as(usize, body[inner]);
        }
        if (flags & 0x20 != 0) inner += 2;
        if (inner > body.len) return;
        descriptor = descriptorAt(body, &inner) orelse return;
    }
    if (descriptor.tag != 0x04 or descriptor.body.len < 13) return;
    const config = descriptor.body;
    out.codec = switch (config[0]) {
        0x40, 0x66, 0x67, 0x68 => media.MCODEC_AAC,
        0x69, 0x6B => media.MCODEC_MP3,
        0xA5 => media.MCODEC_AC3,
        0xA6 => media.MCODEC_EAC3,
        0xA9, 0xAA, 0xAB => media.MCODEC_DTS, // DTS, and DTS-HD with a core
        0x20 => media.MCODEC_MPEG4V,
        0x6C => media.MCODEC_MJPEG,
        else => out.codec,
    };
    const average = be32(config[9..13]);
    if (average != 0) out.bitrate = average;
    var inner: usize = 13;
    if (descriptorAt(config, &inner)) |specific| {
        if (specific.tag == 0x05 and specific.body.len > 0) {
            out.config = specific.body.ptr;
            out.config_size = @intCast(specific.body.len);
        }
    }
}

const Descriptor = struct {
    tag: u8,
    body: []const u8,
};

/// The descriptor at `at`: its tag, its length in up to four bytes of
/// seven bits, its body; `at` moved past it.
fn descriptorAt(bytes: []const u8, at: *usize) ?Descriptor {
    if (at.* >= bytes.len) return null;
    const tag = bytes[at.*];
    at.* += 1;
    var length: usize = 0;
    for (0..4) |_| {
        if (at.* >= bytes.len) return null;
        const byte = bytes[at.*];
        at.* += 1;
        length = length << 7 | (byte & 0x7F);
        if (byte & 0x80 == 0) break;
    }
    if (at.* + length > bytes.len) return null;
    const body = bytes[at.*..][0..length];
    at.* += length;
    return .{ .tag = tag, .body = body };
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

/// A box - its length, its kind, its body - written into `out`.
fn written(out: []u8, what: []const u8, body: []const u8) usize {
    const length = 8 + body.len;
    std.mem.writeInt(u32, out[0..4], @intCast(length), .big);
    @memcpy(out[4..8], what);
    @memcpy(out[8..][0..body.len], body);
    return length;
}

test "a sample entry's colours: the colr box, VP9's own, and HDR10's two lights" {
    var bytes: [128]u8 = @splat(0);
    var at: usize = 0;
    // BT.2020 both ways, PQ, the whole byte.
    at += written(bytes[at..], "colr", &[_]u8{ 'n', 'c', 'l', 'x', 0, 9, 0, 16, 0, 9, 0x80 });
    // A mastering display of a thousand candelas, in ten-thousandths.
    var mdcv: [24]u8 = @splat(0);
    std.mem.writeInt(u32, mdcv[16..20], 10_000_000, .big);
    at += written(bytes[at..], "mdcv", &mdcv);
    // The brightest pixel in the film, lower: that is what is mapped from.
    at += written(bytes[at..], "clli", &[_]u8{ 0x03, 0x34, 0x01, 0x2C });
    var track: media.MediaTrack = .{};
    colours(&track, bytes[0..at]);
    try testing.expectEqual(@as(u8, 9), track.matrix);
    try testing.expectEqual(@as(u8, 16), track.transfer);
    try testing.expectEqual(@as(u8, 9), track.primaries);
    try testing.expectEqual(@as(u8, 2), track.range);
    try testing.expectEqual(@as(u16, 820), track.peak);

    // VP9's `vpcC`: ten bits, video's range, BT.2020 and PQ - a VP9
    // stream says none of it itself.
    var vp: [128]u8 = @splat(0);
    const vpcc = [_]u8{ 1, 0, 0, 0, 2, 10, 0xA2, 9, 16, 9 };
    const len = written(&vp, "vpcC", &vpcc);
    var vp9: media.MediaTrack = .{};
    colours(&vp9, vp[0..len]);
    try testing.expectEqual(@as(u8, 9), vp9.matrix);
    try testing.expectEqual(@as(u8, 16), vp9.transfer);
    try testing.expectEqual(@as(u8, 9), vp9.primaries);
    try testing.expectEqual(@as(u8, 1), vp9.range);
    try testing.expectEqual(@as(u16, 0), vp9.peak);

    // A sample entry with none of those boxes says nothing, and what the
    // stream itself says stands.
    var plain: media.MediaTrack = .{};
    colours(&plain, &.{});
    try testing.expectEqual(@as(u8, 2), plain.matrix);
    try testing.expectEqual(@as(u8, 2), plain.transfer);
    try testing.expectEqual(@as(u8, 2), plain.primaries);
    try testing.expectEqual(@as(u8, 0), plain.range);
}
