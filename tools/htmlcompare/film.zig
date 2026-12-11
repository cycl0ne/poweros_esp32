// SPDX-License-Identifier: MIT
//! htmlcompare's films: what a page's `<video>` names, made for the
//! media seam (`seam.Media`) from a WebM file - Matroska as the web
//! plays it (`parse`) -, its first picture decoded by the disk's VP8
//! decoder as the WebP reader decodes a lossy picture (`Film.open`).
//!
//! **A film stands still.** It is shown at its first picture whatever
//! time it is moved to and whether it plays or not: htmlcompare draws a
//! page as it stands, and the films web-platform-tests' reftests show
//! are of one colour throughout (`/media/white.webm`, 320 by 240 pixels
//! of white for ten seconds), so the first picture is the one each time
//! shows. No other frame is decoded. Its time is where it was last moved
//! to (`Film.seek`); it does not move on by itself, and it never ends.
//!
//! **What is read** of the file: the EBML header, whose document type is
//! `webm` or `matroska`; the Segment, of a size or of none (a live
//! WebM's: to the file's end); its Info's time scale and duration; its
//! Tracks: whether one is of sound, and of the first of pictures its
//! codec, its pictures' size, the size they are displayed at and their
//! rate; and of its Clusters - of a size or of none - the first key frame
//! of that track, in a SimpleBlock or a BlockGroup's Block, laced or
//! not. Everything else is passed over by its size; a file cut short is
//! read as far as it goes. A film whose pictures are not VP8's (VP9's,
//! AV1's) is made with its size and no picture; an MP4, or anything
//! else, is no film here.

const std = @import("std");
const webp = @import("webp");

const Allocator = std.mem.Allocator;
const mem = std.mem;

/// The most pixels a first picture is decoded at; a larger one is left
/// undrawn.
const most_pixels = 1 << 26;

/// The longest side a film's natural size is held to, in pixels.
const most_side = 1 << 20;

/// A film made: its first picture, what it is, and where it is as it is
/// played.
pub const Film = struct {
    /// Its first picture, `width` by `height` pixels of four bytes each:
    /// red, green, blue and coverage (`pictures.Picture`'s). None (0 by
    /// 0) where its pictures are not VP8's or its first could not be
    /// decoded.
    width: u32 = 0,
    height: u32 = 0,
    rgba: []u8 = &.{},
    /// Its pictures' size as Chrome shows them, in pixels: the picture's,
    /// widened or made taller by the pixels' aspect ratio the display
    /// size gives (`naturalSize`); 0 by 0 for a sound.
    natural_width: u32 = 0,
    natural_height: u32 = 0,
    /// How long it plays, in seconds; NaN where the file does not say.
    duration: f64 = std.math.nan(f64),
    /// It has a track of sound.
    sound: bool = false,
    /// Its pictures a second; 0 where the file does not say.
    rate: f64 = 0,
    /// Where it was last moved to, in seconds (`seek`).
    time: f64 = 0,
    /// Played (`play`), not paused; its time does not move on for it.
    playing: bool = false,
    /// Its volume, 0 to 1, and whether it repeats, as last set.
    volume: f32 = 1,
    repeat: bool = false,
    /// How many pictures were put up since it was made: 1 for its first,
    /// one more each time it is moved, so that the page draws it again;
    /// 0 with no picture.
    pictures: u32 = 0,

    /// The film `bytes` are, made in `gpa`: read (`parse`) and its first
    /// picture decoded; null for bytes that are not a WebM, or no memory.
    /// The bytes are not kept.
    pub fn open(gpa: Allocator, bytes: []const u8) ?*Film {
        const parsed = parse(bytes) orelse return null;
        if (!parsed.video and !parsed.sound) return null;
        const film = gpa.create(Film) catch return null;
        film.* = .{ .duration = parsed.duration, .sound = parsed.sound, .rate = parsed.rate };
        if (parsed.frame) |frame| decodeFirst(gpa, film, frame);
        // The size the track says where no picture was decoded.
        const width = if (film.width > 0) film.width else parsed.pixel_width;
        const height = if (film.height > 0) film.height else parsed.pixel_height;
        if (parsed.video) {
            const natural = naturalSize(width, height, parsed);
            film.natural_width = natural[0];
            film.natural_height = natural[1];
        }
        if (film.rgba.len > 0) film.pictures = 1;
        return film;
    }

    /// The film and its picture given back to `gpa`.
    pub fn close(film: *Film, gpa: Allocator) void {
        gpa.free(film.rgba);
        gpa.destroy(film);
    }

    /// Moved to `seconds` in, held within its duration where it has one:
    /// its first picture put up again.
    pub fn seek(film: *Film, seconds: f64) void {
        var t = if (seconds == seconds) @max(0, seconds) else 0;
        if (std.math.isFinite(film.duration)) t = @min(t, film.duration);
        film.time = t;
        if (film.rgba.len == 0) return;
        film.pictures +%= 1;
        if (film.pictures == 0) film.pictures = 1;
    }
};

/// The first frame `frame` decoded into `film`'s picture; none where it
/// cannot be.
fn decodeFirst(gpa: Allocator, film: *Film, frame: []const u8) void {
    const size = webp.Lossy.sizeOf(frame) orelse return;
    if (@as(u64, size[0]) * size[1] > most_pixels) return;
    const memory = gpa;
    const env = webp.Env{ .ctx = @ptrCast(@constCast(&memory)), .alloc = envAlloc, .free = envFree };
    var picture = webp.Lossy.decode(env, frame) catch return;
    defer picture.deinit();
    const total = @as(usize, picture.width) * picture.height;
    if (total == 0 or total > most_pixels) return;
    const rgba = gpa.alloc(u8, total * 4) catch return;
    for (0..picture.height) |y| webp.Lossy.row(&picture, @intCast(y), rgba[y * picture.width * 4 ..].ptr);
    film.width = picture.width;
    film.height = picture.height;
    film.rgba = rgba;
}

/// The VP8 decoder's memory, from the allocator `ctx` points at, on 16
/// bytes.
fn envAlloc(ctx: *anyopaque, length: usize, clear: bool) ?[*]u8 {
    const gpa: *const Allocator = @ptrCast(@alignCast(ctx));
    const block = gpa.alignedAlloc(u8, .@"16", length) catch return null;
    if (clear) @memset(block, 0);
    return block.ptr;
}

fn envFree(ctx: *anyopaque, block: [*]u8, length: usize) void {
    const gpa: *const Allocator = @ptrCast(@alignCast(ctx));
    const aligned: [*]align(16) u8 = @alignCast(block);
    gpa.free(aligned[0..length]);
}

/// A film's natural size from its picture's, `width` by `height`, as
/// Chrome makes it of a WebM: the pixels' aspect ratio FFmpeg reads of
/// the track (its display size against its pixel size, each side's
/// display the pixel side where it is not given), then the picture
/// widened by it where it is above 1, else made taller
/// (`VideoAspectRatio::GetNaturalSize`), each side rounded.
fn naturalSize(width: u32, height: u32, parsed: Parsed) [2]u32 {
    const plain = [2]u32{ @min(width, most_side), @min(height, most_side) };
    if (width == 0 or height == 0 or parsed.pixel_width == 0 or parsed.pixel_height == 0) return plain;
    if (parsed.display_width == null and parsed.display_height == null) return plain;
    const dw: f64 = @floatFromInt(parsed.display_width orelse parsed.pixel_width);
    const dh: f64 = @floatFromInt(parsed.display_height orelse parsed.pixel_height);
    if (dw <= 0 or dh <= 0) return plain;
    const ratio = (@as(f64, @floatFromInt(parsed.pixel_height)) * dw) / (@as(f64, @floatFromInt(parsed.pixel_width)) * dh);
    if (!std.math.isFinite(ratio) or ratio <= 0) return plain;
    var w: f64 = @floatFromInt(width);
    var h: f64 = @floatFromInt(height);
    if (ratio > 1) w *= ratio else h /= ratio;
    return .{ side(w), side(h) };
}

fn side(v: f64) u32 {
    return @intFromFloat(@max(1, @min(@round(v), most_side)));
}

// --- the file ---------------------------------------------------------------------------

/// What `parse` reads of a WebM file.
pub const Parsed = struct {
    /// How long it plays, in seconds; NaN where it does not say.
    duration: f64 = std.math.nan(f64),
    /// It has a track of sound.
    sound: bool = false,
    /// It has a track of pictures; the first one's are what follow.
    video: bool = false,
    /// Its pictures' size, in pixels; 0 where it does not say.
    pixel_width: u32 = 0,
    pixel_height: u32 = 0,
    /// The size they are displayed at, where it is given.
    display_width: ?u32 = null,
    display_height: ?u32 = null,
    /// Its pictures a second; 0 where it does not say.
    rate: f64 = 0,
    /// They are VP8's (`V_VP8`).
    vp8: bool = false,
    /// Its first key frame, where they are VP8's and the file holds one:
    /// a slice of the bytes read.
    frame: ?[]const u8 = null,
};

const id_ebml = 0x1A45DFA3;
const id_doc_type = 0x4282;
const id_segment = 0x18538067;
const id_info = 0x1549A966;
const id_timecode_scale = 0x2AD7B1;
const id_duration = 0x4489;
const id_tracks = 0x1654AE6B;
const id_track_entry = 0xAE;
const id_track_number = 0xD7;
const id_track_type = 0x83;
const id_codec_id = 0x86;
const id_default_duration = 0x23E383;
const id_video = 0xE0;
const id_pixel_width = 0xB0;
const id_pixel_height = 0xBA;
const id_display_width = 0x54B0;
const id_display_height = 0x54BA;
const id_frame_rate = 0x2383E3;
const id_cluster = 0x1F43B675;
const id_block_group = 0xA0;
const id_block = 0xA1;
const id_simple_block = 0xA3;

const track_video = 1;
const track_audio = 2;

/// What a WebM (or Matroska) file is, as far as htmlcompare shows it;
/// null for bytes that are not one.
pub fn parse(bytes: []const u8) ?Parsed {
    var top = Elements{ .bytes = bytes, .at = 0 };
    const header = top.next() orelse return null;
    if (header.id != id_ebml or !knownDocType(header.body)) return null;
    // The Segment, after the header and anything beside it.
    const segment = while (top.next()) |e| {
        if (e.id == id_segment) break e;
    } else return null;
    var parsed = Parsed{};
    var scale: u64 = 1_000_000;
    var duration: ?f64 = null;
    var number: ?u64 = null;
    var walk = Elements{ .bytes = bytes[0 .. segment.start + segment.body.len], .at = segment.start };
    while (walk.next()) |e| switch (e.id) {
        // Entered: what they hold is read as it comes, whatever their
        // size - a live WebM's Clusters have none.
        id_cluster, id_block_group => walk.at = e.start,
        id_info => readInfo(e.body, &scale, &duration),
        id_tracks => readTracks(e.body, &parsed, &number),
        id_simple_block, id_block => if (number) |n| if (e.whole) if (firstFrame(e.body, n)) |frame| {
            parsed.frame = frame;
            break;
        },
        else => {},
    };
    if (duration) |d| {
        const seconds = d * @as(f64, @floatFromInt(scale)) / 1e9;
        if (std.math.isFinite(seconds) and seconds >= 0) parsed.duration = seconds;
    }
    return parsed;
}

/// The header's document type `webm` or `matroska` (its default).
fn knownDocType(header: []const u8) bool {
    var each = Elements{ .bytes = header, .at = 0 };
    while (each.next()) |e| {
        if (e.id != id_doc_type or !e.whole) continue;
        const doc = mem.trimEnd(u8, e.body, "\x00");
        return mem.eql(u8, doc, "webm") or mem.eql(u8, doc, "matroska");
    }
    return true;
}

/// The Info's time scale - nanoseconds a tick - and duration in ticks.
fn readInfo(info: []const u8, scale: *u64, duration: *?f64) void {
    var each = Elements{ .bytes = info, .at = 0 };
    while (each.next()) |e| {
        if (!e.whole) continue;
        switch (e.id) {
            id_timecode_scale => if (unsigned(e.body)) |v| if (v > 0) {
                scale.* = v;
            },
            id_duration => if (float(e.body)) |v| {
                duration.* = v;
            },
            else => {},
        }
    }
}

/// The tracks: whether one is of sound, and the first of pictures; its
/// number in `number` where its pictures are VP8's.
fn readTracks(tracks: []const u8, parsed: *Parsed, number: *?u64) void {
    var each = Elements{ .bytes = tracks, .at = 0 };
    while (each.next()) |e| {
        if (e.id != id_track_entry) continue;
        const t = Track.read(e.body);
        if (t.kind == track_audio or mem.startsWith(u8, t.codec, "A_")) parsed.sound = true;
        if (parsed.video or !(t.kind == track_video or mem.startsWith(u8, t.codec, "V_"))) continue;
        parsed.video = true;
        parsed.pixel_width = t.pixel_width;
        parsed.pixel_height = t.pixel_height;
        parsed.display_width = t.display_width;
        parsed.display_height = t.display_height;
        if (t.default_duration > 0) {
            parsed.rate = 1e9 / @as(f64, @floatFromInt(t.default_duration));
        } else if (t.frame_rate > 0 and std.math.isFinite(t.frame_rate)) {
            parsed.rate = t.frame_rate;
        }
        parsed.vp8 = mem.eql(u8, t.codec, "V_VP8");
        if (parsed.vp8) number.* = t.number;
    }
}

/// What a TrackEntry says.
const Track = struct {
    number: u64 = 0,
    kind: u64 = 0,
    codec: []const u8 = "",
    default_duration: u64 = 0,
    pixel_width: u32 = 0,
    pixel_height: u32 = 0,
    display_width: ?u32 = null,
    display_height: ?u32 = null,
    frame_rate: f64 = 0,

    fn read(entry: []const u8) Track {
        var t = Track{};
        var each = Elements{ .bytes = entry, .at = 0 };
        while (each.next()) |e| {
            if (!e.whole and e.id != id_video) continue;
            switch (e.id) {
                id_track_number => t.number = unsigned(e.body) orelse 0,
                id_track_type => t.kind = unsigned(e.body) orelse 0,
                id_codec_id => t.codec = mem.trimEnd(u8, e.body, "\x00"),
                id_default_duration => t.default_duration = unsigned(e.body) orelse 0,
                id_video => {
                    var video = Elements{ .bytes = e.body, .at = 0 };
                    while (video.next()) |v| {
                        if (!v.whole) continue;
                        switch (v.id) {
                            id_pixel_width => t.pixel_width = small(v.body) orelse 0,
                            id_pixel_height => t.pixel_height = small(v.body) orelse 0,
                            id_display_width => t.display_width = small(v.body),
                            id_display_height => t.display_height = small(v.body),
                            id_frame_rate => t.frame_rate = float(v.body) orelse 0,
                            else => {},
                        }
                    }
                },
                else => {},
            }
        }
        return t;
    }
};

/// The first frame a SimpleBlock or Block holds, where it is of track
/// `number` and a VP8 key frame; null for another track's, another
/// frame, or a broken block.
fn firstFrame(block: []const u8, number: u64) ?[]const u8 {
    const track = vint(block) orelse return null;
    if (track.value != number) return null;
    // The track, the time from the Cluster's (two bytes), the flags.
    const head = track.length + 3;
    if (head > block.len) return null;
    const lacing = (block[head - 1] >> 1) & 3;
    const frame = if (lacing == 0) block[head..] else laced(block[head..], lacing) orelse return null;
    if (webp.Lossy.sizeOf(frame) == null) return null;
    return frame;
}

/// The first of the frames a laced block holds: `lacing` 1 is Xiph's
/// (each size but the last's in bytes summed while they are 255), 2 of
/// one size each, 3 EBML's (the first size, then each next's difference).
fn laced(data: []const u8, lacing: u8) ?[]const u8 {
    if (data.len == 0) return null;
    const count = @as(usize, data[0]) + 1;
    var at: usize = 1;
    if (count == 1) return data[at..];
    var first: usize = 0;
    switch (lacing) {
        1 => for (0..count - 1) |i| {
            var size: usize = 0;
            while (true) {
                if (at >= data.len) return null;
                const b = data[at];
                at += 1;
                size += b;
                if (b != 255) break;
            }
            if (i == 0) first = size;
        },
        2 => {
            const rest = data.len - at;
            if (rest % count != 0) return null;
            first = rest / count;
        },
        else => {
            const size = vint(data[at..]) orelse return null;
            at += size.length;
            if (size.value > data.len) return null;
            first = @intCast(size.value);
            for (0..count - 2) |_| {
                const difference = vint(data[at..]) orelse return null;
                at += difference.length;
            }
        },
    }
    if (first > data.len - at) return null;
    return data[at..][0..first];
}

/// An element: its ID, its body, where the body starts in the bytes it
/// was read from, and whether it is whole there - its size given and
/// within them; one that is not has the rest of the bytes as its body.
const Element = struct {
    id: u32,
    body: []const u8,
    start: usize,
    whole: bool,
};

/// The elements in `bytes` from `at`, one after another: none after one
/// whose head is broken, or that is not whole.
const Elements = struct {
    bytes: []const u8,
    at: usize,

    fn next(e: *Elements) ?Element {
        if (e.at >= e.bytes.len) return null;
        const rest = e.bytes[e.at..];
        // The ID: one to four bytes, its first's leading zeros one fewer
        // than its length.
        const first = rest[0];
        if (first < 0x10) return e.broken();
        const id_length = @as(usize, @clz(first)) + 1;
        if (id_length > rest.len) return e.broken();
        var id: u32 = 0;
        for (rest[0..id_length]) |b| id = id << 8 | b;
        const size = vint(rest[id_length..]) orelse return e.broken();
        const start = e.at + id_length + size.length;
        // All its bits set: of no size, to the end of what holds it.
        const unknown = size.value == (@as(u64, 1) << @intCast(7 * size.length)) - 1;
        const room = e.bytes.len - start;
        if (unknown or size.value > room) {
            e.at = e.bytes.len;
            return .{ .id = id, .body = e.bytes[start..], .start = start, .whole = false };
        }
        const length: usize = @intCast(size.value);
        e.at = start + length;
        return .{ .id = id, .body = e.bytes[start..][0..length], .start = start, .whole = true };
    }

    fn broken(e: *Elements) ?Element {
        e.at = e.bytes.len;
        return null;
    }
};

/// A variable-length number: its value, its marker bit taken off, and
/// its length in bytes (1 to 8).
const Vint = struct { value: u64, length: usize };

fn vint(bytes: []const u8) ?Vint {
    if (bytes.len == 0 or bytes[0] == 0) return null;
    const length = @as(usize, @clz(bytes[0])) + 1;
    if (length > bytes.len) return null;
    var value: u64 = bytes[0] & ((@as(u64, 1) << @intCast(8 - length)) - 1);
    for (bytes[1..length]) |b| value = value << 8 | b;
    return .{ .value = value, .length = length };
}

/// An unsigned integer element's value.
fn unsigned(body: []const u8) ?u64 {
    if (body.len > 8) return null;
    var value: u64 = 0;
    for (body) |b| value = value << 8 | b;
    return value;
}

/// An unsigned integer element's value as a side, in pixels.
fn small(body: []const u8) ?u32 {
    const v = unsigned(body) orelse return null;
    return @intCast(@min(v, most_side));
}

/// A float element's value: 0, 4 or 8 bytes; null for another length or
/// a value that is not a number.
fn float(body: []const u8) ?f64 {
    const v: f64 = switch (body.len) {
        0 => 0,
        4 => @as(f32, @bitCast(mem.readInt(u32, body[0..4], .big))),
        8 => @bitCast(mem.readInt(u64, body[0..8], .big)),
        else => return null,
    };
    return if (v == v) v else null;
}

// --- tests ------------------------------------------------------------------------------

const testing = std.testing;
const test_options = @import("test_options");

/// A file of web-platform-tests' media (scripts/fetch-wpt.sh); the test
/// skips without them.
fn wptMedia(name: []const u8) ![]u8 {
    if (test_options.wpt_dir.len == 0) return error.SkipZigTest;
    var buffer: [512]u8 = undefined;
    const full = try std.fmt.bufPrint(&buffer, "{s}/media/{s}", .{ test_options.wpt_dir, name });
    return std.Io.Dir.cwd().readFileAlloc(testing.io, full, testing.allocator, .limited(16 << 20)) catch |err| switch (err) {
        error.FileNotFound => return error.SkipZigTest,
        else => return err,
    };
}

test "white.webm: 320 by 240, ten seconds, no sound, its first picture white" {
    const bytes = try wptMedia("white.webm");
    defer testing.allocator.free(bytes);
    const film = Film.open(testing.allocator, bytes) orelse return error.NotMade;
    defer film.close(testing.allocator);
    try testing.expectEqual(@as(u32, 320), film.natural_width);
    try testing.expectEqual(@as(u32, 240), film.natural_height);
    try testing.expectEqual(@as(u32, 320), film.width);
    try testing.expectEqual(@as(u32, 240), film.height);
    try testing.expectApproxEqAbs(@as(f64, 10), film.duration, 1e-9);
    try testing.expect(!film.sound);
    try testing.expectEqual(@as(u32, 1), film.pictures);
    for (0..film.rgba.len / 4) |at| {
        const px = film.rgba[at * 4 ..][0..4];
        try testing.expect(px[0] >= 0xF0 and px[1] >= 0xF0 and px[2] >= 0xF0 and px[3] == 0xFF);
    }
    // Moved: its time held within its ten seconds, the picture put up
    // again.
    film.seek(4.5);
    try testing.expectEqual(@as(f64, 4.5), film.time);
    try testing.expectEqual(@as(u32, 2), film.pictures);
    film.seek(99);
    try testing.expectEqual(@as(f64, 10), film.time);
    film.seek(std.math.nan(f64));
    try testing.expectEqual(@as(f64, 0), film.time);
}

test "2x2-green.webm: a film with sound; an MP4 is no film here" {
    const bytes = try wptMedia("2x2-green.webm");
    defer testing.allocator.free(bytes);
    const film = Film.open(testing.allocator, bytes) orelse return error.NotMade;
    defer film.close(testing.allocator);
    try testing.expect(film.sound);
    try testing.expectEqual(@as(u32, 2), film.natural_width);
    try testing.expectEqual(@as(u32, 2), film.natural_height);
    try testing.expectEqual(@as(usize, 2 * 2 * 4), film.rgba.len);
    const g = film.rgba[0..4];
    try testing.expect(g[1] > 0x60 and g[0] < 0x40 and g[2] < 0x40);
    const mp4 = try wptMedia("white.mp4");
    defer testing.allocator.free(mp4);
    try testing.expect(Film.open(testing.allocator, mp4) == null);
}

test "a file cut short, or broken, is read as far as it goes" {
    const bytes = try wptMedia("white.webm");
    defer testing.allocator.free(bytes);
    const whole = parse(bytes) orelse return error.NotRead;
    const frame = whole.frame orelse return error.NoFrame;
    const frame_end = @intFromPtr(frame.ptr) + frame.len - @intFromPtr(bytes.ptr);
    // Each part from its start: the first frame there only once the
    // whole of it is.
    for (0..bytes.len + 1) |length| {
        const cut = parse(bytes[0..length]) orelse continue;
        if (cut.frame) |f| {
            try testing.expect(length >= frame_end);
            try testing.expectEqualSlices(u8, frame, f);
        } else try testing.expect(length < frame_end);
    }
    // Made of the parts up to a little beyond it: no leak, no fault.
    for (0..@min(bytes.len, frame_end + 32) + 1) |length| {
        if (Film.open(testing.allocator, bytes[0..length])) |film| film.close(testing.allocator);
    }
    // Each byte before the frame changed, read.
    const copy = try testing.allocator.dupe(u8, bytes);
    defer testing.allocator.free(copy);
    var random = std.Random.DefaultPrng.init(0x5EED);
    for (0..frame_end - frame.len) |at| {
        for (0..4) |_| {
            copy[at] = random.random().int(u8);
            _ = parse(copy);
        }
        copy[at] = bytes[at];
    }
}

/// `bytes` with the size of the element whose ID starts at `at` made
/// unknown, its length kept.
fn unknownSizeAt(bytes: []u8, at: usize) void {
    const id_length = @as(usize, @clz(bytes[at])) + 1;
    const size_at = at + id_length;
    const length = @as(usize, @clz(bytes[size_at])) + 1;
    const marker = @as(u8, 0x80) >> @intCast(length - 1);
    bytes[size_at] = marker | (marker - 1);
    @memset(bytes[size_at + 1 ..][0 .. length - 1], 0xFF);
}

test "a live WebM: its Segment and Clusters of no size" {
    const bytes = try wptMedia("white.webm");
    defer testing.allocator.free(bytes);
    const copy = try testing.allocator.dupe(u8, bytes);
    defer testing.allocator.free(copy);
    const segment = mem.indexOf(u8, copy, &.{ 0x18, 0x53, 0x80, 0x67 }) orelse return error.NoSegment;
    unknownSizeAt(copy, segment);
    var at: usize = segment;
    while (mem.indexOfPos(u8, copy, at, &.{ 0x1F, 0x43, 0xB6, 0x75 })) |cluster| : (at = cluster + 4) unknownSizeAt(copy, cluster);
    const live = parse(copy) orelse return error.NotRead;
    const whole = parse(bytes).?;
    try testing.expectEqualSlices(u8, whole.frame.?, live.frame.?);
    try testing.expectEqual(whole.pixel_width, live.pixel_width);
}

test "a film's natural size: its pixels' aspect ratio from the display size" {
    var parsed = Parsed{ .video = true, .pixel_width = 320, .pixel_height = 240 };
    try testing.expectEqual([2]u32{ 320, 240 }, naturalSize(320, 240, parsed));
    // Shown twice as wide: widened.
    parsed.display_width = 640;
    parsed.display_height = 240;
    try testing.expectEqual([2]u32{ 640, 240 }, naturalSize(320, 240, parsed));
    // Shown narrower: made taller.
    parsed.display_width = 160;
    try testing.expectEqual([2]u32{ 320, 480 }, naturalSize(320, 240, parsed));
    // The same ratio smaller: as it is.
    parsed.display_width = 160;
    parsed.display_height = 120;
    try testing.expectEqual([2]u32{ 320, 240 }, naturalSize(320, 240, parsed));
}

test "laced blocks: the first frame of each lacing" {
    const frame = [_]u8{ 0x10, 0x02, 0x00, 0x9D, 0x01, 0x2A, 0x02, 0x00, 0x02, 0x00 };
    const other = [_]u8{ 1, 2, 3 };
    // Xiph's: two frames, the first's size.
    const xiph = [_]u8{ 1, frame.len } ++ frame ++ other;
    try testing.expectEqualSlices(u8, &frame, laced(&xiph, 1).?);
    // EBML's: the first's size as a variable-length number.
    const ebml = [_]u8{ 1, 0x80 | frame.len } ++ frame ++ other;
    try testing.expectEqualSlices(u8, &frame, laced(&ebml, 3).?);
    // Of one size: two of ten bytes.
    const fixed = [_]u8{1} ++ frame ++ frame;
    try testing.expectEqualSlices(u8, &frame, laced(&fixed, 2).?);
    // A block of track 1 holding it, Xiph-laced; and another track's.
    const block = [_]u8{ 0x81, 0, 0, 0x02 } ++ xiph;
    try testing.expectEqualSlices(u8, &frame, firstFrame(&block, 1).?);
    try testing.expect(firstFrame(&block, 2) == null);
    // Sizes past the end.
    try testing.expect(laced(&.{ 1, 200, 1, 2 }, 1) == null);
    try testing.expect(laced(&.{ 1, 0x40, 0xFF }, 3) == null);
    try testing.expect(laced(&.{ 2, 1, 2, 3, 4 }, 2) == null);
}
