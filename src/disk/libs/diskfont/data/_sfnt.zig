// SPDX-License-Identifier: MIT
//! A font file put together (since 1.19): the header and table directory
//! of a TrueType or OpenType file, or the header of a collection and a
//! directory for each of its fonts, before the tables - what a font sent
//! as WOFF or WOFF2 is unpacked to (`_woff.zig`, `_woff2.zig`).
//!
//! The tables are laid out first (`layout`): each where it goes, behind
//! the headers, on four bytes. The caller writes them into memory it
//! cleared, so the padding is zeros, and then the headers (`headers`),
//! whose directories hold each table's checksum as written.

const std = @import("std");

/// One table of the file: its tag, its length, and where it starts.
pub const Table = struct {
    tag: u32,
    length: u32,
    at: u32 = 0,
};

/// One font of the file: its version (0x00010000, 'OTTO') and the
/// tables it has, by their number in the file's list.
pub const Font = struct {
    flavor: u32,
    tables: []u16,
};

/// `version` of a file that is no collection.
pub const single: u32 = 0;

/// The second version of a collection, whose header ends in three
/// longwords about a signature.
const collection_two: u32 = 0x0002_0000;

/// Where each of `tables` goes, behind the headers, on four bytes, and
/// each font's tables sorted by their tags, as a directory lists them:
/// the file's size, or null past `most` bytes.
///
/// INPUTS:
/// - `version` - `single`, or the collection's version.
/// - `fonts` - the file's fonts; one for a single font.
/// - `tables` - every table of the file, its `length` set: `at` is set
///   here.
/// - `most` - the largest file made.
pub fn layout(version: u32, fonts: []const Font, tables: []Table, most: u32) ?u32 {
    var at: u64 = if (version == single) 0 else 12 + 4 * @as(u64, fonts.len) + if (version >= collection_two) @as(u64, 12) else 0;
    for (fonts) |font| {
        std.mem.sort(u16, font.tables, tables, byTag);
        at += 12 + 16 * @as(u64, font.tables.len);
    }
    for (tables) |*table| {
        at = (at + 3) & ~@as(u64, 3);
        if (at > most) return null;
        table.at = @intCast(at);
        at += table.length;
    }
    at = (at + 3) & ~@as(u64, 3);
    if (at > most) return null;
    return @intCast(at);
}

fn byTag(tables: []Table, a: u16, b: u16) bool {
    return tables[a].tag < tables[b].tag;
}

/// The headers of the file whose tables are written into `out`, as
/// `layout` placed them.
pub fn headers(out: []u8, version: u32, fonts: []const Font, tables: []const Table) void {
    var at: usize = 0;
    if (version != single) {
        put(out, 0, 0x7474_6366); // 'ttcf'
        put(out, 4, version);
        put(out, 8, @intCast(fonts.len));
        at = 12 + 4 * fonts.len;
        // A collection's second version says it has no signature.
        if (version >= collection_two) {
            put(out, at, 0);
            put(out, at + 4, 0);
            put(out, at + 8, 0);
            at += 12;
        }
    }
    for (fonts, 0..) |font, index| {
        if (version != single) put(out, 12 + 4 * index, @intCast(at));
        const count: u16 = @intCast(font.tables.len);
        // The largest power of two at or below the count, and its log.
        var power: u16 = 1;
        var log: u16 = 0;
        while (power * 2 <= count) : (log += 1) power *= 2;
        put(out, at, font.flavor);
        putWord(out, at + 4, count);
        putWord(out, at + 6, power * 16);
        putWord(out, at + 8, log);
        putWord(out, at + 10, count * 16 - power * 16);
        at += 12;
        for (font.tables) |number| {
            const table = tables[number];
            put(out, at, table.tag);
            put(out, at + 4, checksum(out[table.at..][0 .. (table.length + 3) & ~@as(u32, 3)]));
            put(out, at + 8, table.at);
            put(out, at + 12, table.length);
            at += 16;
        }
    }
}

/// A table's checksum: its longwords added, the last padded with zeros.
fn checksum(bytes: []const u8) u32 {
    var sum: u32 = 0;
    var at: usize = 0;
    while (at + 4 <= bytes.len) : (at += 4) sum +%= std.mem.readInt(u32, bytes[at..][0..4], .big);
    return sum;
}

fn put(out: []u8, at: usize, value: u32) void {
    std.mem.writeInt(u32, out[at..][0..4], value, .big);
}

fn putWord(out: []u8, at: usize, value: u16) void {
    std.mem.writeInt(u16, out[at..][0..2], value, .big);
}
