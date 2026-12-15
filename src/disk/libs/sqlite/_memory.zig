// SPDX-License-Identifier: MIT
//! SQLite's memory: exec's blocks (`SQLITE_CONFIG_MALLOC`). SQLite is
//! built with SQLITE_ZERO_MALLOC, so it has no allocator of its own and
//! never calls the C library's `malloc`.
//!
//! A block is `AllocVec`'s, 16 bytes more than SQLite asks for: the size
//! it asked for is kept in front, for `xSize`, and what SQLite gets keeps
//! the 16-byte alignment exec gives a block on the 64-bit machines. The
//! block is the calling task's, as exec counts it - a database's memory is
//! its user's - and not its private memory, so nothing of it goes when
//! that task ends while another uses the database.

const sdk = @import("sdk");
const exec = sdk.exec;
const c = @import("_c.zig");
const _base = @import("sqlite_base.zig");

const header = 16;

fn malloc(size: c_int) callconv(.c) ?*anyopaque {
    if (size <= 0) return null;
    const bytes: usize = @intCast(size);
    const block: [*]u8 = @ptrCast(_base.the.sys_base.AllocVec(bytes + header, exec.MEMF_ANY) orelse return null);
    @as(*usize, @ptrCast(@alignCast(block))).* = bytes;
    return block + header;
}

fn sizeOf(memory: *anyopaque) usize {
    const block: [*]u8 = @as([*]u8, @ptrCast(memory)) - header;
    return @as(*const usize, @ptrCast(@alignCast(block))).*;
}

fn free(memory: ?*anyopaque) callconv(.c) void {
    const kept = memory orelse return;
    _base.the.sys_base.FreeVec(@as([*]u8, @ptrCast(kept)) - header);
}

fn realloc(memory: ?*anyopaque, size: c_int) callconv(.c) ?*anyopaque {
    const kept = memory orelse return malloc(size);
    const now = sizeOf(kept);
    const wanted: usize = @intCast(@max(size, 0));
    if (wanted <= now and wanted + 256 > now) return kept;
    const moved = malloc(size) orelse return null;
    @memcpy(@as([*]u8, @ptrCast(moved))[0..@min(now, wanted)], @as([*]const u8, @ptrCast(kept))[0..@min(now, wanted)]);
    free(kept);
    return moved;
}

fn blockSize(memory: ?*anyopaque) callconv(.c) c_int {
    return @intCast(sizeOf(memory orelse return 0));
}

fn roundup(wanted: c_int) callconv(.c) c_int {
    return (wanted + 7) & ~@as(c_int, 7);
}

fn init(data: ?*anyopaque) callconv(.c) c_int {
    _ = data;
    return c.SQLITE_OK;
}

fn shutdown(data: ?*anyopaque) callconv(.c) void {
    _ = data;
}

pub const methods: c.MemMethods = .{
    .malloc = &malloc,
    .free = &free,
    .realloc = &realloc,
    .size = &blockSize,
    .roundup = &roundup,
    .init = &init,
    .shutdown = &shutdown,
};
