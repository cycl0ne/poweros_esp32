// SPDX-License-Identifier: MPL-2.0
//! What the calls about a character's writing share: the script it is
//! written in (_script_table.zig), how it joins its neighbours
//! (_joining_table.zig), and its class in the bidirectional algorithm
//! with the brackets that pair (_bidi_table.zig). Each list is where a
//! value changes, found by halves; the brackets are a list of pairs,
//! sorted by the opening one.
//!
//! Only the 64-bit machines link them (`property_tables`).

const script_table = @import("_script_table.zig");
const joining_table = @import("_joining_table.zig");
const bidi_table = @import("_bidi_table.zig");

/// The place of the entry at or below `char` in a `code << 8 | value`
/// list; the first starts at 0.
fn placeOf(starts: []const u32, char: u32) usize {
    var low: usize = 0;
    var high: usize = starts.len;
    while (high - low > 1) {
        const middle = low + (high - low) / 2;
        if (starts[middle] >> 8 <= char) low = middle else high = middle;
    }
    return low;
}

/// A script's four letters in a u32, the first in the top byte.
fn lettersOf(number: u8) u32 {
    const letters = script_table.codes[number];
    return @as(u32, letters[0]) << 24 | @as(u32, letters[1]) << 16 | @as(u32, letters[2]) << 8 | letters[3];
}

/// The script `char` is written in, by its four letters. One of no
/// script known is `Zzzz`, or where `neighbours` the script on both
/// sides of its stretch when that is one, `Zyyy` when it is not.
pub fn scriptOf(char: u32, neighbours: bool) u32 {
    const starts = &script_table.starts;
    const place = placeOf(starts, char);
    var number: u8 = @truncate(starts[place]);
    if (number == script_table.unknown and neighbours) {
        const before: u8 = if (place > 0) @truncate(starts[place - 1]) else script_table.unknown;
        const after: u8 = if (place + 1 < starts.len) @truncate(starts[place + 1]) else script_table.unknown;
        number = if (before == after and before != script_table.unknown) before else script_table.common;
    }
    return lettersOf(number);
}

/// How `char` joins its neighbours: `joining_table`'s types, which are
/// `UNICODE_JOIN_*`.
pub fn joiningOf(char: u32) u32 {
    const starts = &joining_table.starts;
    return starts[placeOf(starts, char)] & 0xFF;
}

/// The class of `char` in the bidirectional algorithm: `bidi_table`'s,
/// which are `UNICODE_BIDI_*`.
pub fn bidiOf(char: u32) u32 {
    const starts = &bidi_table.starts;
    return starts[placeOf(starts, char)] & 0xFF;
}

/// Whether `char` opens a pair of brackets, closes one, or neither
/// (`UNICODE_BRACKET_*`), and the bracket it pairs with into `other`.
pub fn bracketOf(char: u32, other: *u32) u32 {
    const pairs = &bidi_table.brackets;
    var low: usize = 0;
    var high: usize = pairs.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        const opening: u32 = @intCast(pairs[middle] >> 21);
        if (opening == char) {
            other.* = @intCast(pairs[middle] & 0x1F_FFFF);
            return 1;
        }
        if (opening < char) low = middle + 1 else high = middle;
    }
    for (pairs) |pair| {
        if (pair & 0x1F_FFFF == char) {
            other.* = @intCast(pair >> 21);
            return 2;
        }
    }
    other.* = 0;
    return 0;
}
