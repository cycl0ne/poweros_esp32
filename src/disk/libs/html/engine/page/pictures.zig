// SPDX-License-Identifier: MIT
//! The pictures a page names (the plan's §3.5) - an `<img>`'s, a
//! background's -, each fetched and made once, through the picture
//! seam, the first time a box wants it, and kept by its address for as
//! long as the page lives - one that could not be had as well - so that
//! styling the page again, at another width, fetches nothing. An address
//! is kept as the page writes it, with the address of the style sheet it
//! is written in, which a `url()` is read against: the page's address
//! and its `<base>` do not change while it lives, so the same words in
//! the same sheet name the same picture.
//!
//! A picture drawn from a description - an SVG file's - is sized by its
//! natural size and ratio as CSS Images 4's 5.3 has it, either of which
//! it may lack (`Natural`, `concrete`), and is shown made again at the
//! size it is shown at (`Pictures.in`), as a browser draws it at its
//! concrete size: the sizes it is made at are kept with it, at most
//! `max_sizes`.
//!
//! **Pictures a page writes** (since 1.62): those of its inline `<svg>`s
//! (`inline_svg.zig`) - the file of each, its slices, coverages and the
//! file the pointer finds its graphics in (`SvgHit`) - are made again
//! whenever the svg is written otherwise, each frame of one that moves.
//! They are kept while a box has them (`findWritten`, `sweep`): after
//! the page is painted, one no box has had at two paintings is given
//! back - the display list painted before the last, which the page
//! keeps to paint into and to compare with, may still name it until the
//! next. One the page also names by its address - a style's `url()` -
//! is kept for its life, as any other.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;
const seam = @import("seam.zig");
const css = @import("sdk").css;
const tree = @import("../tree.zig");
const flow = @import("flow.zig");

/// A picture as a box has it.
pub const Picture = struct {
    /// What the seam made of it: what draws it.
    handle: *anyopaque,
    /// Its natural size, in 64ths of a pixel; 0 for a side it has none
    /// of. As it stands up: turned as its Exif says (`orientation`).
    width: i32,
    height: i32,
    /// How its pixels were turned from the file's, Exif's 1 to 8.
    orientation: u8 = 1,
    /// Its natural ratio, a width and a height, as it stands up; null
    /// for none.
    ratio: ?[2]i64 = null,
    /// Drawn from a description: made again at the size it is shown at.
    drawn: bool = false,
    /// A film's picture, as it plays (`media.Player.film`, since 1.58):
    /// `handle` the media seam's, drawn as a `film` item.
    film: bool = false,

    /// Its natural size as shown: the file's own under
    /// `image-orientation: none` (`none`), standing up otherwise.
    pub fn sizeAs(p: *const Picture, none: bool) [2]i32 {
        if (none and p.orientation >= 5) return .{ p.height, p.width };
        return .{ p.width, p.height };
    }

    /// Its natural size as `sizeAs` gives it, had at `density` pixels of
    /// the file to a CSS pixel (`srcset`'s, `image-set()`'s): divided
    /// by it.
    pub fn sizeAt(p: *const Picture, none: bool, density: f32) [2]i32 {
        const size = p.sizeAs(none);
        if (density == 1 or !(density > 0)) return size;
        return .{ divided(size[0], density), divided(size[1], density) };
    }

    /// Its natural size as `sizeAt` gives it, with its natural ratio.
    pub fn naturalAt(p: *const Picture, none: bool, density: f32) Natural {
        const size = p.sizeAt(none, density);
        var n = Natural{ .width = size[0], .height = size[1] };
        if (p.ratio) |r| n.ratio = if (none and p.orientation >= 5) .{ r[1], r[0] } else r;
        return n;
    }

    fn divided(side: i32, density: f32) i32 {
        const v = @round(@as(f64, @floatFromInt(side)) / density);
        return @intFromFloat(@max(0, @min(v, std.math.maxInt(i32) / 2)));
    }

    /// How its pixels are turned as they are drawn: back to the file's
    /// under `image-orientation: none` (`none`), not at all (1)
    /// otherwise.
    pub fn turnAs(p: *const Picture, none: bool) u8 {
        if (!none) return 1;
        return switch (p.orientation) {
            6 => 8,
            8 => 6,
            else => |o| o,
        };
    }
};

/// A picture's natural size, in 64ths, 0 for a side it has none of,
/// and its ratio, a width and a height, null for none.
pub const Natural = struct {
    width: i32 = 0,
    height: i32 = 0,
    ratio: ?[2]i64 = null,
};

/// `v` taken through a ratio, `v` times `to` over `from`.
fn through(v: i32, to: i64, from: i64) i32 {
    if (from == 0) return 0;
    const q = @divTrunc(@as(i64, v) * to, from);
    return @intCast(std.math.clamp(q, 0, std.math.maxInt(i32) / 2));
}

/// The largest size of ratio `r` that fits in `room` (`contain`), or the
/// least that covers it (`cover`).
pub fn fitted(r: [2]i64, room: [2]i32, cover: bool) [2]i32 {
    if (r[0] <= 0 or r[1] <= 0) return room;
    // Wider than the room's shape: its width the room's for contain.
    const wider = @as(i128, r[0]) * room[1] > @as(i128, r[1]) * room[0];
    if (wider != cover) return .{ room[0], through(room[0], r[1], r[0]) };
    return .{ through(room[1], r[0], r[1]), room[1] };
}

/// CSS Images 4's default sizing algorithm (5.3): a picture's concrete
/// size from the sides given (`given_w`, `given_h`; null for `auto`),
/// its natural size and ratio, and the default size `default` - the
/// room a background is placed in, the box a replaced element's
/// picture is fitted into.
pub fn concrete(n: Natural, given_w: ?i32, given_h: ?i32, default: [2]i32) [2]i32 {
    if (given_w) |w| {
        if (given_h) |h| return .{ w, h };
        return .{ w, if (n.ratio) |r| through(w, r[1], r[0]) else if (n.height > 0) n.height else default[1] };
    }
    if (given_h) |h| return .{ if (n.ratio) |r| through(h, r[0], r[1]) else if (n.width > 0) n.width else default[0], h };
    if (n.width > 0 and n.height > 0) return .{ n.width, n.height };
    if (n.width > 0) return .{ n.width, if (n.ratio) |r| through(n.width, r[1], r[0]) else default[1] };
    if (n.height > 0) return .{ if (n.ratio) |r| through(n.height, r[0], r[1]) else default[0], n.height };
    if (n.ratio) |r| return fitted(r, default, false);
    return default;
}

/// The part of a picture `object-view-box` shows (CSS Images 5, since
/// 1.77): left, top, width and height in 64ths from the corner of its
/// natural size `natural`, as large as the style's insets leave it - a
/// negative inset reaching past the picture, room with nothing in it.
/// Null for `none`, a picture without a natural width or height, and a
/// view box of no width or height, which Chrome 159 shows the whole
/// picture for. A percentage is of the natural width across, the height
/// down; `calc()` worked out by `styler` (null: none, where only
/// whether there is a ratio is asked).
pub fn viewBox(view: css.ObjectViewBox, natural: [2]i32, styler: ?*const seam.Styler) ?[4]i32 {
    if (view.none or natural[0] <= 0 or natural[1] <= 0) return null;
    const top = insetOf(view.inset[0], natural[1], styler);
    const right = insetOf(view.inset[1], natural[0], styler);
    const bottom = insetOf(view.inset[2], natural[1], styler);
    const left = insetOf(view.inset[3], natural[0], styler);
    const w = natural[0] -| left -| right;
    const h = natural[1] -| top -| bottom;
    if (w <= 0 or h <= 0) return null;
    return .{ left, top, w, h };
}

/// An inset of `basis`, as `flow.Layout.length` works one out.
fn insetOf(v: css.LengthPercentage, basis: i32, styler: ?*const seam.Styler) i32 {
    if (v.kind == .expression) {
        const e = v.expression orelse return 0;
        const s = styler orelse return 0;
        return seam.fromPx(s.vtable.calc(s.context, e, @as(f32, @floatFromInt(basis)) / seam.unit));
    }
    if (v.kind == .length) return seam.fromPx(v.px);
    return seam.fromPx(v.px) +| flow.percentOf(v.percent, basis);
}

/// The most sizes a drawn picture is made at; past them it is shown at
/// the nearest made.
pub const max_sizes = 8;

/// A drawn picture made again at a size, in 64ths.
const Sized = struct { width: i32, height: i32, handle: *anyopaque };

const Kept = struct {
    /// The address, the page's words copied, and the address of the
    /// sheet it is read against; null for one read against the page's.
    address: []u8,
    sheet: ?[]u8,
    picture: ?Picture,
    /// A drawn picture made again at the sizes it is shown at.
    sized: [max_sizes]Sized = undefined,
    sized_count: u32 = 0,
    /// Written by the page and had by boxes alone (`findWritten`): given
    /// back where no box has it (`sweep`), at the second painting it is
    /// not had at (`unseen`).
    written: bool = false,
    unseen: u8 = 0,
    /// Made with its texts drawn as their glyphs' cells (`findHits`).
    hit_boxes: bool = false,
    /// Made as in a dark colour scheme (`findSchemed`).
    dark: bool = false,
    /// Fetched in CORS mode (`findCors`).
    cors: bool = false,
    /// A document's picture, which fetches what it names in other files
    /// (`findDocument`, since 1.79).
    fetches: bool = false,
};

/// How a picture is had (`Pictures.findAs`): written by the page, its
/// texts as their glyphs' cells, as in a dark colour scheme, fetched in
/// CORS mode - each kept apart.
const As = struct { written: bool = false, hit_boxes: bool = false, dark: bool = false, cors: bool = false, fetches: bool = false };

/// An inline `<svg>`'s graphics as the pointer finds them, as Chrome 159
/// finds them (`Box.svg_hit`, since 1.62): its file written again with
/// each graphic the pointer may be on drawn in a colour of its own,
/// which names it (`inline_svg.Svg.Written.hit`), and those graphics.
/// Kept by the page's pictures (`keepHit`) while a box has it
/// (`sweep`), its picture made the first time a point is looked for in
/// it (`inline_svg.hitAt`).
pub const SvgHit = struct {
    /// The svg's element.
    root: *const tree.Node,
    /// The file: `file[0..split]` its root's start tag and what comes
    /// before all it draws, `file[close..]` its root's end tag.
    file: []u8,
    split: usize,
    close: usize,
    /// The graphics, the first named by the colour numbered 1, each with
    /// its style.
    targets: []Target,
    /// The file's two pictures as they were last made
    /// (`inline_svg.hitAt`), the size of the content box they were made
    /// for and where in a pixel the point looked for was, in 64ths.
    pictures: [2]?*const Picture = .{ null, null },
    size: [2]i32 = .{ 0, 0 },
    phase: [2]i32 = .{ -1, -1 },

    pub const Target = struct { node: *const tree.Node, style: *const css.Style };
};

pub const Pictures = struct {
    memory: Memory,
    /// None: no picture is had, every one is missing.
    seam: ?seam.Pictures = null,
    /// The page's `<base href>`, what its addresses are read against.
    base: ?[]const u8 = null,
    kept: List(*Kept) = .{},
    /// What the pointer finds in the inline `<svg>`s (`keepHit`).
    hits: List(*SvgHit) = .{},
    /// A picture was written, or one is not had: the next `sweep` looks.
    unswept: bool = false,
    /// The page is the document Chrome makes of a picture shown in a
    /// frame (`nested.madeOf`): its picture fetches what it names in
    /// other files (`seam.Pictures.Size.fetches`, since 1.79).
    fetches: bool = false,

    /// The picture at `address`, as the page writes it, read against
    /// `sheet` - the address of the style sheet it is written in, which
    /// the program's fetch hook gave -, or against the page's own and
    /// its `<base>` where null: the one kept, or fetched and made now;
    /// null where it cannot be had.
    pub fn find(p: *Pictures, address: []const u8, sheet: ?[]const u8) Error!?*const Picture {
        return p.findAs(address, sheet, .{});
    }

    /// The same, drawn as in a dark colour scheme where `dark` - shown
    /// in a box whose used one is (`seam.Pictures.Size.dark`, since
    /// 1.74), as Chrome draws an SVG image there.
    pub fn findSchemed(p: *Pictures, address: []const u8, sheet: ?[]const u8, dark: bool) Error!?*const Picture {
        return p.findAs(address, sheet, .{ .dark = dark });
    }

    /// The same, fetched in CORS mode, as a browser fetches a
    /// `shape-outside` image (`seam.Pictures.Size.cors`, since 1.74): one
    /// of another origin only where its server allows the page's.
    pub fn findCors(p: *Pictures, address: []const u8, sheet: ?[]const u8) Error!?*const Picture {
        return p.findAs(address, sheet, .{ .cors = true });
    }

    /// The picture an `<object>` or `<embed>` shows, as `find` has it -
    /// an SVG file's a document, as Chrome 159 makes one there (Blink's
    /// image types leave SVG out): what it names in other files fetched
    /// (`seam.Pictures.Size.fetches`, since 1.79).
    pub fn findDocument(p: *Pictures, address: []const u8) Error!?*const Picture {
        return p.findAs(address, null, .{ .fetches = true });
    }

    /// The picture of a file the page writes (since 1.62), at its `data:`
    /// address, as `find` has it: kept while a box has it (`sweep`).
    pub fn findWritten(p: *Pictures, address: []const u8) Error!?*const Picture {
        return p.findAs(address, null, .{ .written = true });
    }

    /// The picture of the file an inline svg's graphics are found in
    /// (`inline_svg.hitAt`), as `findWritten` has one, its texts drawn as
    /// their glyphs' cells (`seam.Pictures.Size.hit_boxes`, since 1.65).
    pub fn findHits(p: *Pictures, address: []const u8) Error!?*const Picture {
        return p.findAs(address, null, .{ .written = true, .hit_boxes = true });
    }

    fn findAs(p: *Pictures, address: []const u8, sheet: ?[]const u8, as: As) Error!?*const Picture {
        const written = as.written;
        for (p.kept.items()) |k| {
            if (!mem.eql(u8, k.address, address) or k.hit_boxes != as.hit_boxes or k.dark != as.dark or k.cors != as.cors or k.fetches != as.fetches) continue;
            if (k.sheet == null and sheet == null or k.sheet != null and sheet != null and mem.eql(u8, k.sheet.?, sheet.?)) {
                // Named by the page too: kept for its life.
                if (!written) k.written = false;
                k.unseen = 0;
                return if (k.picture) |*picture| picture else null;
            }
        }
        const k = p.memory.create(Kept) orelse return error.OutOfMemory;
        errdefer p.memory.destroy(Kept, k);
        const copy = try p.copyOf(address);
        errdefer p.memory.free(u8, copy);
        const sheet_copy: ?[]u8 = if (sheet) |a| try p.copyOf(a) else null;
        errdefer if (sheet_copy) |a| p.memory.free(u8, a);
        k.* = .{ .address = copy, .sheet = sheet_copy, .picture = null, .written = written, .hit_boxes = as.hit_boxes, .dark = as.dark, .cors = as.cors, .fetches = as.fetches };
        try p.kept.append(p.memory, k);
        if (written) p.unswept = true;
        const s = p.seam orelse return null;
        var size = seam.Pictures.Size{ .hit_boxes = as.hit_boxes, .dark = as.dark, .cors = as.cors, .fetches = (p.fetches or as.fetches) and !written };
        const handle = s.vtable.open(s.context, address, sheet orelse p.base, &size) orelse return null;
        const w: i32 = @max(0, size.width);
        const h: i32 = @max(0, size.height);
        // Its own ratio, where it gives one; its sides' where it has both.
        var ratio: ?[2]i64 = null;
        if (size.ratio != 0) {
            ratio = [2]i64{ size.ratio, 1 << 16 };
        } else if (w > 0 and h > 0) {
            ratio = [2]i64{ w, h };
        }
        k.picture = .{
            .handle = handle,
            .width = w,
            .height = h,
            .orientation = if (size.orientation >= 1 and size.orientation <= 8) size.orientation else 1,
            .drawn = size.drawn,
            .ratio = ratio,
        };
        return &k.picture.?;
    }

    /// What draws `picture` - one `find` gave - shown `width` by
    /// `height`, in 64ths: a drawn picture made again at that size, kept
    /// for the next time; the one `find` gave for any other picture, and
    /// where it cannot be made.
    pub fn in(p: *Pictures, picture: *const Picture, width: i32, height: i32) *anyopaque {
        if (!picture.drawn) return picture.handle;
        const s = p.seam orelse return picture.handle;
        const open_in = s.vtable.openIn orelse return picture.handle;
        const w = std.math.clamp(width, seam.unit, 16384 * seam.unit);
        const h = std.math.clamp(height, seam.unit, 16384 * seam.unit);
        const k = for (p.kept.items()) |k| {
            if (k.picture) |*had| {
                if (had == picture) break k;
            }
        } else return picture.handle;
        var nearest: ?*anyopaque = null;
        var off: u64 = std.math.maxInt(u64);
        for (k.sized[0..k.sized_count]) |one| {
            if (one.width == w and one.height == h) return one.handle;
            const d = @abs(@as(i64, one.width) - w) + @abs(@as(i64, one.height) - h);
            if (d < off) {
                off = d;
                nearest = one.handle;
            }
        }
        if (k.sized_count == max_sizes) return nearest.?;
        const made = open_in(s.context, picture.handle, w, h) orelse return picture.handle;
        k.sized[k.sized_count] = .{ .width = w, .height = h, .handle = made };
        k.sized_count += 1;
        return made;
    }

    /// How opaque `picture` - one `find` gave - shown `width` by
    /// `height` is at (`x`, `y`) from its corner, all in 64ths of a
    /// pixel, as `in` draws it: 0 to 255; 0 off it, and where the seam
    /// cannot tell (since 1.61).
    pub fn alphaAt(p: *Pictures, picture: *const Picture, width: i32, height: i32, x: i32, y: i32) u8 {
        if (x < 0 or y < 0 or x >= width or y >= height) return 0;
        const s = p.seam orelse return 0;
        const alpha_at = s.vtable.alphaAt orelse return 0;
        return alpha_at(s.context, p.in(picture, width, height), width, height, x, y);
    }

    /// The pixel of `picture` - one `find` gave - shown `width` by
    /// `height` at (`x`, `y`) from its corner, all in 64ths, as `in`
    /// draws it: alpha, red, green and blue, not premultiplied; 0 off
    /// it, and where the seam cannot tell (since 1.62).
    pub fn pixelAt(p: *Pictures, picture: *const Picture, width: i32, height: i32, x: i32, y: i32) u32 {
        if (x < 0 or y < 0 or x >= width or y >= height) return 0;
        const s = p.seam orelse return 0;
        const pixel_at = s.vtable.pixelAt orelse return 0;
        return pixel_at(s.context, p.in(picture, width, height), width, height, x, y);
    }

    /// What the pointer finds in an inline `<svg>` kept (`SvgHit`): the
    /// file - `split` and `close` as there - and the targets copied. Its
    /// picture is made as a point is first looked for in it - one of the
    /// same file found by its address where it is still kept.
    pub fn keepHit(p: *Pictures, root: *const tree.Node, file: []const u8, split: usize, close: usize, targets: []const SvgHit.Target) Error!*SvgHit {
        // The same again - a restyle that changed nothing of the svg -:
        // the one kept, its pictures with it, not one more till the page
        // is painted and they are swept.
        for (p.hits.items()) |had| {
            if (had.root == root and had.split == split and had.close == close and sameTargets(had.targets, targets) and mem.eql(u8, had.file, file)) return had;
        }
        const h = p.memory.create(SvgHit) orelse return error.OutOfMemory;
        errdefer p.memory.destroy(SvgHit, h);
        const bytes = try p.copyOf(file);
        errdefer p.memory.free(u8, bytes);
        const list = p.memory.alloc(SvgHit.Target, targets.len) orelse return error.OutOfMemory;
        errdefer p.memory.free(SvgHit.Target, list);
        @memcpy(list, targets);
        h.* = .{ .root = root, .file = bytes, .split = split, .close = close, .targets = list };
        try p.hits.append(p.memory, h);
        p.unswept = true;
        return h;
    }

    fn sameTargets(a: []const SvgHit.Target, b: []const SvgHit.Target) bool {
        if (a.len != b.len) return false;
        for (a, b) |x, y| {
            if (x.node != y.node or x.style != y.style) return false;
        }
        return true;
    }

    fn dropHit(p: *Pictures, h: *SvgHit) void {
        p.memory.free(u8, h.file);
        p.memory.free(SvgHit.Target, h.targets);
        p.memory.destroy(SvgHit, h);
    }

    /// The pictures written and the `SvgHit`s no box has given back:
    /// `used` the pictures and hits the boxes have (`inline_svg.sweep`),
    /// after the page is painted. A hit at once - only the boxes have
    /// one -, a picture at the second painting no box has it at: the
    /// display list painted before the last may name it till the next.
    pub fn sweep(p: *Pictures, used: *const memory_mod.PointerMap(u8)) void {
        var left = false;
        var n: usize = 0;
        for (p.hits.items()) |h| {
            if (used.get(h) == null) {
                p.dropHit(h);
                continue;
            }
            p.hits.items()[n] = h;
            n += 1;
        }
        p.hits.len = n;
        n = 0;
        for (p.kept.items()) |k| {
            if (k.written) {
                const had = if (k.picture) |*picture| used.get(picture) != null else false;
                if (had) {
                    k.unseen = 0;
                } else {
                    k.unseen +|= 1;
                    // One not had: none can name it; given back at once.
                    if (k.unseen >= 2 or k.picture == null) {
                        p.drop(k);
                        continue;
                    }
                    left = true;
                }
            }
            p.kept.items()[n] = k;
            n += 1;
        }
        p.kept.len = n;
        p.unswept = left;
    }

    fn drop(p: *Pictures, k: *Kept) void {
        if (k.picture) |picture| {
            const s = p.seam.?;
            for (k.sized[0..k.sized_count]) |one| s.vtable.close(s.context, one.handle);
            s.vtable.close(s.context, picture.handle);
        }
        p.memory.free(u8, k.address);
        if (k.sheet) |a| p.memory.free(u8, a);
        p.memory.destroy(Kept, k);
    }

    fn copyOf(p: *Pictures, text: []const u8) Error![]u8 {
        const copy = p.memory.alloc(u8, text.len) orelse return error.OutOfMemory;
        @memcpy(copy, text);
        return copy;
    }

    /// Every picture given back to the seam.
    pub fn deinit(p: *Pictures) void {
        for (p.kept.items()) |k| p.drop(k);
        p.kept.deinit(p.memory);
        for (p.hits.items()) |h| p.dropHit(h);
        p.hits.deinit(p.memory);
    }
};
