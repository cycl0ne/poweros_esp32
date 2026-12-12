// SPDX-License-Identifier: MIT
//! The one user: what `getpwuid` and `getpwnam` answer.
//!
//! PowerOS has no users. So that a program that asks who runs it and
//! where its settings go gets an answer, there is one: number 0, named
//! by the variable USER ("root" without one), at home in the directory
//! the variable HOME names (`SYS:` without one). The block is made on
//! the opener's heap at the first question and filled in anew at each,
//! so a variable changed since is seen.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _path = @import("_path.zig");
const getenv = @import("../stdlib/getenv.zig").getenv;

/// The user's number, and its group's.
pub const id: libc.uid_t = 0;

const Block = struct {
    entry: libc.passwd = .{},
    name: [64]u8 = @splat(0),
    home: [libc.PATH_MAX]u8 = @splat(0),
    empty: [1]u8 = .{0},
};

/// The user, filled in. Null with errno ENOMEM.
pub fn get(base: *LibCBase) ?*libc.passwd {
    const block: *Block = if (base.posix.user) |known| @ptrCast(@alignCast(known)) else made: {
        const memory = _heap.alloc(base, @sizeOf(Block)) orelse {
            _errno.set(base, libc.ENOMEM);
            return null;
        };
        const new: *Block = @ptrCast(@alignCast(memory));
        base.posix.user = new;
        break :made new;
    };
    block.* = .{};
    // Asking for a variable that is not there sets errno: it stays.
    const kept = base.errno_value;
    const name: []const u8 = if (getenv(base, "USER")) |value| std.mem.span(value) else "root";
    const home: []const u8 = if (getenv(base, "HOME")) |value| std.mem.span(value) else "SYS:";
    base.errno_value = kept;
    const length = @min(name.len, block.name.len - 1);
    @memcpy(block.name[0..length], name[0..length]);
    if (_path.fromDos(base, home, &block.home, block.home.len) == null) block.home[0] = 0;
    block.entry = .{
        .pw_name = @ptrCast(&block.name),
        .pw_passwd = @ptrCast(&block.empty),
        .pw_uid = id,
        .pw_gid = id,
        .pw_gecos = @ptrCast(&block.empty),
        .pw_dir = @ptrCast(&block.home),
        .pw_shell = @ptrCast(&block.empty),
    };
    return &block.entry;
}
