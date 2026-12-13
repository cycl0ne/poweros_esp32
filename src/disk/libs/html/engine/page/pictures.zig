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

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;
const seam = @import("seam.zig");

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
};

pub const Pictures = struct {
    memory: Memory,
    /// None: no picture is had, every one is missing.
    seam: ?seam.Pictures = null,
    /// The page's `<base href>`, what its addresses are read against.
    base: ?[]const u8 = null,
    kept: List(*Kept) = .{},

    /// The picture at `address`, as the page writes it, read against
    /// `sheet` - the address of the style sheet it is written in, which
    /// the program's fetch hook gave -, or against the page's own and
    /// its `<base>` where null: the one kept, or fetched and made now;
    /// null where it cannot be had.
    pub fn find(p: *Pictures, address: []const u8, sheet: ?[]const u8) Error!?*const Picture {
        for (p.kept.items()) |k| {
            if (!mem.eql(u8, k.address, address)) continue;
            if (k.sheet == null and sheet == null or k.sheet != null and sheet != null and mem.eql(u8, k.sheet.?, sheet.?)) {
                return if (k.picture) |*picture| picture else null;
            }
        }
        const k = p.memory.create(Kept) orelse return error.OutOfMemory;
        errdefer p.memory.destroy(Kept, k);
        const copy = try p.copyOf(address);
        errdefer p.memory.free(u8, copy);
        const sheet_copy: ?[]u8 = if (sheet) |a| try p.copyOf(a) else null;
        errdefer if (sheet_copy) |a| p.memory.free(u8, a);
        k.* = .{ .address = copy, .sheet = sheet_copy, .picture = null };
        try p.kept.append(p.memory, k);
        const s = p.seam orelse return null;
        var size = seam.Pictures.Size{};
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

    fn copyOf(p: *Pictures, text: []const u8) Error![]u8 {
        const copy = p.memory.alloc(u8, text.len) orelse return error.OutOfMemory;
        @memcpy(copy, text);
        return copy;
    }

    /// Every picture given back to the seam.
    pub fn deinit(p: *Pictures) void {
        for (p.kept.items()) |k| {
            if (k.picture) |picture| {
                const s = p.seam.?;
                for (k.sized[0..k.sized_count]) |one| s.vtable.close(s.context, one.handle);
                s.vtable.close(s.context, picture.handle);
            }
            p.memory.free(u8, k.address);
            if (k.sheet) |a| p.memory.free(u8, a);
            p.memory.destroy(Kept, k);
        }
        p.kept.deinit(p.memory);
    }
};
