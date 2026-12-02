// SPDX-License-Identifier: MIT
//! The pictures a page names (the plan's §3.5), each fetched and made
//! once, through the picture seam, the first time a box wants it, and
//! kept by its address for as long as the page lives - one that could
//! not be had as well - so that styling the page again, at another
//! width, fetches nothing. An address is kept as the page writes it:
//! the page's address and its `<base>` do not change while it lives, so
//! the same words name the same picture.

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
    /// of.
    width: i32,
    height: i32,
};

const Kept = struct {
    /// The address, the page's words copied.
    address: []u8,
    picture: ?Picture,
};

pub const Pictures = struct {
    memory: Memory,
    /// None: no picture is had, every one is missing.
    seam: ?seam.Pictures = null,
    /// The page's `<base href>`, what its addresses are read against.
    base: ?[]const u8 = null,
    kept: List(*Kept) = .{},

    /// The picture at `address`, as the page writes it: the one kept,
    /// or fetched and made now; null where it cannot be had.
    pub fn find(p: *Pictures, address: []const u8) Error!?*const Picture {
        for (p.kept.items()) |k| {
            if (mem.eql(u8, k.address, address)) return if (k.picture) |*picture| picture else null;
        }
        const k = p.memory.create(Kept) orelse return error.OutOfMemory;
        errdefer p.memory.destroy(Kept, k);
        const copy = p.memory.alloc(u8, address.len) orelse return error.OutOfMemory;
        errdefer p.memory.free(u8, copy);
        @memcpy(copy, address);
        k.* = .{ .address = copy, .picture = null };
        try p.kept.append(p.memory, k);
        const s = p.seam orelse return null;
        var size = seam.Pictures.Size{};
        const handle = s.vtable.open(s.context, address, p.base, &size) orelse return null;
        k.picture = .{ .handle = handle, .width = @max(0, size.width), .height = @max(0, size.height) };
        return &k.picture.?;
    }

    /// Every picture given back to the seam.
    pub fn deinit(p: *Pictures) void {
        for (p.kept.items()) |k| {
            if (k.picture) |picture| {
                const s = p.seam.?;
                s.vtable.close(s.context, picture.handle);
            }
            p.memory.free(u8, k.address);
            p.memory.destroy(Kept, k);
        }
        p.kept.deinit(p.memory);
    }
};
