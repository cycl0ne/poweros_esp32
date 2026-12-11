// SPDX-License-Identifier: MIT
//! videoencode.library on the host: the library laid out without exec
//! (`makeOnHost`) for the codecs' tests and the tools that encode on the
//! host, and its ROM tag for the tests that make it on the ROM's exec.
//! The library's own tests are this module's, in `tests/`.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const videoencode_lvo = @import("videoencode_lvo.zig");
const videoencode_init = @import("videoencode_init.zig");
const videoencode_base = @import("videoencode_base.zig");

/// The ROM tag, for the host tests that make the library from it.
pub const videoencode_library_tag = &videoencode_init.videoencode_library_tag;

/// The bytes `makeOnHost` lays the library out in: its jump table, then
/// its base.
pub const host_size = host_table_size + std.mem.alignForward(usize, @sizeOf(videoencode_base.VideoEncodeBase), 8);
const host_table_size = std.mem.alignForward(usize, videoencode_lvo.vectors.len * exec.slot_size, 8);

/// The library laid out in `block`, `host_size` bytes, as exec lays a
/// library out - its jump table in front of the base -, without exec:
/// every call works in the caller's memory, so none needs exec behind
/// it.
pub fn makeOnHost(block: *align(8) [host_size]u8) *sdk.interface.videoencode.VideoEncodeBase {
    @memset(block, 0);
    const vectors = &videoencode_lvo.vectors;
    const table: [*]*const anyopaque = @ptrCast(@alignCast(block[host_table_size - vectors.len * exec.slot_size ..].ptr));
    for (vectors, 0..) |vector, index| table[vectors.len - 1 - index] = vector;
    const lib: *exec.Library = @ptrCast(@alignCast(block[host_table_size..].ptr));
    lib.* = .{ .neg_size = host_table_size, .pos_size = host_size - host_table_size };
    lib.node.name = sdk.videoencode.VIDEOENCODENAME;
    lib.version = videoencode_init.LIBRARY_VERSION;
    lib.revision = videoencode_init.LIBRARY_REVISION;
    return @ptrCast(lib);
}

test {
    _ = videoencode_lvo;
    _ = @import("tests/distortion.zig");
    _ = @import("tests/rate.zig");
    _ = @import("tests/motion.zig");
    _ = @import("tests/cabac.zig");
}
