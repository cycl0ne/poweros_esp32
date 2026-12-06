// SPDX-License-Identifier: MIT
//! A font sent as WOFF (since 1.19), the W3C's first format of fonts for
//! the web, unpacked to the TrueType or OpenType file it was made of.
//!
//! The file is a header of 44 bytes, a directory of 20 bytes a table -
//! its tag, where it is in the file, its length there and unpacked, its
//! checksum - and the tables, each packed with zlib where that made it
//! shorter, stored as it is where not. The tables are unpacked one by
//! one into a file put together around them (`_sfnt.zig`). The metadata
//! and the private block a file may carry are not read.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const compression = sdk.compression;
const _sfnt = @import("_sfnt.zig");

/// The file's first four bytes.
pub const signature: u32 = 0x774F_4646; // 'wOFF'

/// The most tables a file may have.
pub const most_tables = 1024;

/// The file `data` unpacked, in memory of `flags` the caller frees with
/// FreeVec: the bytes and their length. Null when it is not a sound
/// WOFF file, a table does not unpack to its length, the file would be
/// longer than `most`, or there is not the memory.
///
/// `sys` is exec.library's base, or anything with its `AllocVec` and
/// `FreeVec`; `cb` compression.library's, or anything with its
/// `Uncompress` for zlib - the host's tools hand their own
/// (`fontfiles.zig`).
pub fn unpack(sys: anytype, cb: anytype, data: []const u8, flags: u32, most: u32) ?[]u8 {
    if (data.len < 44 or long(data, 0) != signature) return null;
    const count: u32 = word(data, 12);
    if (count == 0 or count > most_tables or 44 + 20 * count > data.len) return null;
    // The list of tables, and their numbers in a directory's order.
    const scratch = sys.AllocVec(count * (@sizeOf(_sfnt.Table) + 2), exec.MEMF_ANY) orelse return null;
    defer sys.FreeVec(scratch);
    const tables: [*]_sfnt.Table = @ptrCast(@alignCast(scratch));
    const numbers: [*]u16 = @ptrCast(@alignCast(tables + count));
    for (0..count) |index| {
        const entry = 44 + 20 * index;
        const at = long(data, entry + 4);
        const length = long(data, entry + 8);
        const unpacked = long(data, entry + 12);
        if (at > data.len or length > data.len - at or length > unpacked or unpacked > most) return null;
        tables[index] = .{ .tag = long(data, entry), .length = unpacked };
        numbers[index] = @intCast(index);
    }
    const font = [_]_sfnt.Font{.{ .flavor = long(data, 4), .tables = numbers[0..count] }};
    const size = _sfnt.layout(_sfnt.single, &font, tables[0..count], most) orelse return null;
    const memory = sys.AllocVec(size, flags | exec.MEMF_CLEAR) orelse return null;
    const out: [*]u8 = @ptrCast(memory);
    for (0..count) |index| {
        const entry = 44 + 20 * index;
        const from = data[long(data, entry + 4)..][0..long(data, entry + 8)];
        const table = tables[index];
        const into = out[table.at..][0..table.length];
        if (from.len == into.len) {
            @memcpy(into, from);
            continue;
        }
        var stream: compression.Stream = .{ .next_in = from.ptr, .avail_in = @intCast(from.len), .next_out = into.ptr, .avail_out = @intCast(into.len) };
        if (cb.Uncompress(&stream, compression.FORMAT_ZLIB) != compression.COMPRESS_OK or stream.total_out != into.len) {
            sys.FreeVec(memory);
            return null;
        }
    }
    _sfnt.headers(out[0..size], _sfnt.single, &font, tables[0..count]);
    return out[0..size];
}

fn long(data: []const u8, at: usize) u32 {
    return std.mem.readInt(u32, data[at..][0..4], .big);
}

fn word(data: []const u8, at: usize) u16 {
    return std.mem.readInt(u16, data[at..][0..2], .big);
}
