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

const Kept = struct {
    /// The address, the page's words copied, and the address of the
    /// sheet it is read against; null for one read against the page's.
    address: []u8,
    sheet: ?[]u8,
    picture: ?Picture,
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
        k.picture = .{ .handle = handle, .width = @max(0, size.width), .height = @max(0, size.height), .orientation = if (size.orientation >= 1 and size.orientation <= 8) size.orientation else 1 };
        return &k.picture.?;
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
                s.vtable.close(s.context, picture.handle);
            }
            p.memory.free(u8, k.address);
            if (k.sheet) |a| p.memory.free(u8, a);
            p.memory.destroy(Kept, k);
        }
        p.kept.deinit(p.memory);
    }
};
