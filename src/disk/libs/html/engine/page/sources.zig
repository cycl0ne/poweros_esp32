// SPDX-License-Identifier: MIT
//! Which of the pictures a page offers it shows (the plan's §3.5):
//! an `<img>`'s, from its `srcset` and `src` and the `<source>`s of the
//! `<picture>` it is in (HTML's 4.8.4.3, "selecting an image source"),
//! and `image-set()`'s choices (CSS Images 4 §2.4). Each is had at a
//! density - pixels of the file to a CSS pixel -, which its natural
//! size is divided by: `photo-2x.jpg 2x` is shown half its file's size.
//!
//! The screen is one dot a CSS pixel: of the choices, the one of the
//! lowest density at least 1 is taken, the first of several of one
//! density; where none reaches 1, the densest - as Blink picks at a
//! device scale of 1. A `w` descriptor's density is its width over the
//! width the picture will be shown at, which `sizes` gives; without
//! `sizes` (or `sizes="auto"`, whose layout comes later) that is the
//! viewport's width.
//!
//! **Not yet:** a `<source>` whose `media` names a query, and the media
//! conditions of `sizes`, are passed over - css.library has no call that
//! answers a query outside a sheet -, so a `<picture>` shows its first
//! source without a query, or its `<img>`'s own; `sizes`' lengths are
//! read when they are pixels or `vw`.
const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const tree = @import("../tree.zig");
const Node = tree.Node;

/// An address chosen, as the page writes it, and the density it is had
/// at.
pub const Choice = struct {
    address: []const u8,
    density: f32 = 1,
};

/// Whether a MIME type is one of the kinds of picture the datatypes
/// make: PNG, JPEG, GIF, WebP, SVG, BMP and IFF ILBM. `type()` and
/// `<source type>` name it; parameters after a `;` are not read.
pub fn knownType(mime: []const u8) bool {
    const bare = mem.trim(u8, if (mem.indexOfScalar(u8, mime, ';')) |at| mime[0..at] else mime, " \t\n\r\x0C");
    const known = [_][]const u8{ "image/png", "image/apng", "image/jpeg", "image/jpg", "image/pjpeg", "image/gif", "image/webp", "image/svg+xml", "image/bmp", "image/x-bmp", "image/x-ms-bmp", "image/x-ilbm" };
    for (known) |k| if (std.ascii.eqlIgnoreCase(bare, k)) return true;
    return false;
}

/// One candidate of a `srcset`: its address and its descriptor, a
/// density (`x`) or a width (`w`), or neither (1x).
const Candidate = struct {
    address: []const u8,
    density: ?f32 = null,
    width: ?u32 = null,
};

const most_candidates = 32;

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == '\x0C';
}

/// A `srcset` read as HTML's 4.8.4.3.10 reads it, into `into`: its
/// candidates in order, those with descriptors it does not know dropped.
fn parseSrcset(text: []const u8, into: []Candidate) []Candidate {
    var n: usize = 0;
    var at: usize = 0;
    while (at < text.len and n < into.len) {
        // Spaces and commas before an address.
        while (at < text.len and (isSpace(text[at]) or text[at] == ',')) at += 1;
        if (at >= text.len) break;
        const start = at;
        while (at < text.len and !isSpace(text[at])) at += 1;
        var address = text[start..at];
        var c = Candidate{ .address = address };
        var valid = true;
        if (address.len > 0 and address[address.len - 1] == ',') {
            // An address ended by commas has no descriptors.
            while (address.len > 0 and address[address.len - 1] == ',') address = address[0 .. address.len - 1];
            c.address = address;
        } else {
            // Its descriptors: words up to a comma outside parentheses.
            var depth: u32 = 0;
            var word_start: ?usize = null;
            var height = false;
            while (at <= text.len) : (at += 1) {
                const ch: u8 = if (at < text.len) text[at] else ',';
                const ends = (isSpace(ch) or ch == ',') and depth == 0;
                if (ch == '(') depth += 1;
                if (ch == ')' and depth > 0) depth -= 1;
                if (ends) {
                    if (word_start) |ws| {
                        if (!descriptor(text[ws..at], &c, &height)) valid = false;
                        word_start = null;
                    }
                    if (ch == ',') {
                        at += 1;
                        break;
                    }
                } else if (word_start == null) word_start = at;
            }
            // A height alone, or with a density, is no candidate.
            if (height and c.width == null) valid = false;
        }
        if (valid and c.address.len > 0) {
            into[n] = c;
            n += 1;
        }
    }
    return into[0..n];
}

/// A descriptor put into `c`; false for one that is not known, or one
/// of a kind given twice, or a width and a density together.
fn descriptor(word: []const u8, c: *Candidate, height: *bool) bool {
    if (word.len < 2) return false;
    const unit = word[word.len - 1];
    const number = word[0 .. word.len - 1];
    switch (unit) {
        'w' => {
            if (c.width != null or c.density != null) return false;
            const w = std.fmt.parseInt(u32, number, 10) catch return false;
            if (w == 0 or number[0] == '+') return false;
            c.width = w;
        },
        'x' => {
            if (c.width != null or c.density != null or height.*) return false;
            const d = std.fmt.parseFloat(f32, number) catch return false;
            if (!(d >= 0) or number[0] == '+' or std.math.isInf(d)) return false;
            c.density = d;
        },
        'h' => {
            if (height.* or c.density != null) return false;
            const h = std.fmt.parseInt(u32, number, 10) catch return false;
            if (h == 0) return false;
            height.* = true;
        },
        else => return false,
    }
    return true;
}

/// The width in CSS pixels `sizes` gives, the viewport `viewport`
/// pixels wide: its last length without a media condition - the
/// conditions are not read yet (see above), so an entry with one is
/// passed over -, in pixels or `vw`; the viewport's width where it
/// gives none of those.
fn sourceSize(sizes: ?[]const u8, viewport: f32) f32 {
    const text = sizes orelse return viewport;
    var it = mem.splitScalar(u8, text, ',');
    while (it.next()) |entry| {
        const e = mem.trim(u8, entry, " \t\n\r\x0C");
        if (e.len == 0 or e[e.len - 1] == ')') continue;
        // The entry's last word is its length; anything before it is a
        // condition.
        const last = if (mem.lastIndexOfAny(u8, e, " \t\n\r\x0C")) |at| e[at + 1 ..] else e;
        if (last.len != e.len) continue;
        if (std.ascii.eqlIgnoreCase(last, "auto")) return viewport;
        if (mem.endsWith(u8, last, "px")) {
            const v = std.fmt.parseFloat(f32, last[0 .. last.len - 2]) catch continue;
            if (v >= 0) return v;
        } else if (mem.endsWith(u8, last, "vw")) {
            const v = std.fmt.parseFloat(f32, last[0 .. last.len - 2]) catch continue;
            if (v >= 0) return v * viewport / 100;
        } else if (mem.eql(u8, last, "0")) return 0;
    }
    return viewport;
}

/// The candidate of `list` shown, with its density: as the module's
/// head says. `src` joins them as 1x where no candidate has that
/// density and none has a width.
fn pick(list: []const Candidate, src: ?[]const u8, sizes: ?[]const u8, viewport: f32) ?Choice {
    var room: [most_candidates + 1]Choice = undefined;
    var n: usize = 0;
    var widths = false;
    for (list) |c| if (c.width != null) {
        widths = true;
    };
    const size = sourceSize(sizes, viewport);
    for (list) |c| {
        const density: f32 = if (c.width) |w| (if (size > 0) @as(f32, @floatFromInt(w)) / size else std.math.inf(f32)) else c.density orelse 1;
        // The first of a density is kept.
        const seen = for (room[0..n]) |r| {
            if (r.density == density) break true;
        } else false;
        if (seen) continue;
        room[n] = .{ .address = c.address, .density = density };
        n += 1;
    }
    if (src) |s| {
        const has_one = for (room[0..n]) |r| {
            if (r.density == 1) break true;
        } else false;
        if (s.len > 0 and !widths and !has_one) {
            room[n] = .{ .address = s, .density = 1 };
            n += 1;
        }
    }
    if (n == 0) return null;
    return densest(room[0..n]);
}

/// Of choices, the first of the lowest density at least 1; the densest
/// where none reaches 1.
fn densest(list: []const Choice) Choice {
    var best: ?Choice = null;
    var most = list[0];
    for (list) |c| {
        if (c.density > most.density) most = c;
        if (c.density >= 1 and (best == null or c.density < best.?.density)) best = c;
    }
    return best orelse most;
}

/// The address an `<img>` shows and its density: of the `<picture>`
/// it is in, the first `<source>` before it that is for it - a
/// `srcset`, a `type` that is a picture's, no `media` -, else its own
/// `srcset` and `src`; null where none names one. `viewport` is the
/// viewport's width in CSS pixels.
pub fn ofImage(img: *const Node, viewport: f32) ?Choice {
    var room: [most_candidates]Candidate = undefined;
    if (img.parent) |parent| {
        if (tree.tagIn(parent) == .picture and parent.space == tree.NS_HTML) {
            var at = parent.first;
            while (at) |child| : (at = child.next) {
                if (child == img) break;
                if (child.kind != tree.ELEMENT or tree.tagIn(child) != .source or child.space != tree.NS_HTML) continue;
                const srcset = tree.attributeValue(child, "srcset") orelse continue;
                if (tree.attributeValue(child, "media")) |m| {
                    if (mem.trim(u8, m, " \t\n\r\x0C").len > 0) continue;
                }
                if (tree.attributeValue(child, "type")) |t| {
                    if (!knownType(t)) continue;
                }
                const list = parseSrcset(srcset, &room);
                if (list.len == 0) continue;
                return pick(list, null, tree.attributeValue(child, "sizes"), viewport);
            }
        }
    }
    const src: ?[]const u8 = if (tree.attributeValue(img, "src")) |s| mem.trim(u8, s, " \t\n\r\x0C") else null;
    const list = if (tree.attributeValue(img, "srcset")) |s| parseSrcset(s, &room) else room[0..0];
    if (list.len == 0) {
        const s = src orelse return null;
        if (s.len == 0) return null;
        return .{ .address = s };
    }
    return pick(list, src, tree.attributeValue(img, "sizes"), viewport);
}

/// A picture as CSS gives it and the density it is had at: an
/// `image-set()`'s choice - of those whose `type()` is a picture's and
/// whose resolution is above 0, as the module's head says -, any other
/// picture itself at 1. Null for a set with no such choice.
pub const Chosen = struct {
    image: css.Image,
    density: f32 = 1,
};

pub fn ofImageSet(image: css.Image) ?Chosen {
    if (image.kind != .image_set) return .{ .image = image };
    const options = (image.options orelse return null)[0..image.option_count];
    var best: ?Chosen = null;
    var most: ?Chosen = null;
    for (options) |o| {
        if (o.type) |t| {
            if (!knownType(mem.span(t))) continue;
        }
        if (!(o.resolution > 0)) continue;
        if (o.image.kind != .url and o.image.kind != .gradient) continue;
        const c = Chosen{ .image = o.image, .density = o.resolution };
        if (most == null or c.density > most.?.density) most = c;
        if (c.density >= 1 and (best == null or c.density < best.?.density)) best = c;
    }
    return best orelse most;
}

const testing = std.testing;

test "srcset: candidates and their descriptors, as HTML reads them" {
    var room: [most_candidates]Candidate = undefined;
    const list = parseSrcset(" a.png 1x, b.png 2x,c.png,, d.png 300w, e.png 1x 2x, f.png 10h, g.png 100w 50h, h(1).png 3x", &room);
    try testing.expectEqual(@as(usize, 6), list.len);
    try testing.expectEqualStrings("a.png", list[0].address);
    try testing.expectEqual(@as(?f32, 1), list[0].density);
    try testing.expectEqualStrings("b.png", list[1].address);
    try testing.expectEqualStrings("c.png", list[2].address);
    try testing.expectEqual(@as(?f32, null), list[2].density);
    try testing.expectEqual(@as(?u32, 300), list[3].width);
    try testing.expectEqualStrings("g.png", list[4].address);
    try testing.expectEqualStrings("h(1).png", list[5].address);
}

test "srcset: the lowest density at least the screen's, else the densest" {
    var room: [most_candidates]Candidate = undefined;
    const two = pick(parseSrcset("big.png 2x, small.png 0.5x", &room), null, null, 800).?;
    try testing.expectEqualStrings("big.png", two.address);
    try testing.expectEqual(@as(f32, 2), two.density);
    const one = pick(parseSrcset("x2.png 2x", &room), "x1.png", null, 800).?;
    try testing.expectEqualStrings("x1.png", one.address);
    const half = pick(parseSrcset("a.png 0.25x, b.png 0.5x", &room), null, null, 800).?;
    try testing.expectEqualStrings("b.png", half.address);
    // Widths over `sizes`: 400 pixels wide, 800w is 2x, 400w is 1x.
    const w = pick(parseSrcset("w800.png 800w, w400.png 400w", &room), "src.png", "(max-width: 10px) 5px, 400px", 1000).?;
    try testing.expectEqualStrings("w400.png", w.address);
    try testing.expectEqual(@as(f32, 1), w.density);
    // Without `sizes`, the viewport's width: 1000w at 500 is 2x.
    const vw = pick(parseSrcset("w1000.png 1000w", &room), null, null, 500).?;
    try testing.expectEqual(@as(f32, 2), vw.density);
    try testing.expectEqual(@as(f32, 250), sourceSize("50vw", 500));
}

test "image-set(): types known, resolutions above 0" {
    const options = [_]css.ImageOption{
        .{ .image = .{ .kind = .url, .url = "red.png" }, .resolution = 1, .type = "image/unsupported" },
        .{ .image = .{ .kind = .url, .url = "zero.png" }, .resolution = 0 },
        .{ .image = .{ .kind = .url, .url = "two.png" }, .resolution = 2 },
        .{ .image = .{ .kind = .url, .url = "one.png" }, .resolution = 1, .type = "image/png" },
    };
    const set = css.Image{ .kind = .image_set, .option_count = options.len, .options = &options };
    const c = ofImageSet(set).?;
    try testing.expectEqualStrings("one.png", mem.span(c.image.url.?));
    const none = [_]css.ImageOption{.{ .image = .{ .kind = .url, .url = "a.png" }, .resolution = 0 }};
    try testing.expect(ofImageSet(.{ .kind = .image_set, .option_count = 1, .options = &none }) == null);
    const half = [_]css.ImageOption{.{ .image = .{ .kind = .url, .url = "a.png" }, .resolution = 0.5 }};
    try testing.expectEqual(@as(f32, 0.5), ofImageSet(.{ .kind = .image_set, .option_count = 1, .options = &half }).?.density);
}
