// SPDX-License-Identifier: MIT
//! A place on a page, as the HTML standard reads the part of an address
//! after its `#` (since 1.15).
//!
//! The object finds the element the place names (`DTM_GOTO`): the first
//! whose `id` it is, else the first `<a>` whose `name` it is, and then
//! the same again with what it says read back from its `%`s. Where none
//! is found and the name, read back, is `top` in any case, the place is
//! the top of the page (`isTop`); where it is not, there is no place, and
//! a browser leaves the page where it is without a word.

const std = @import("std");

/// Whether `name`, its `%`s read back, is `top`, in any case: the top of
/// the page where nothing on it is called so.
pub fn isTop(name: []const u8) bool {
    var read: [3]u8 = undefined;
    var count: usize = 0;
    var at: usize = 0;
    while (at < name.len) {
        if (count == read.len) return false;
        var byte = name[at];
        at += 1;
        if (byte == '%' and at + 2 <= name.len) {
            const high = std.fmt.charToDigit(name[at], 16) catch null;
            const low = std.fmt.charToDigit(name[at + 1], 16) catch null;
            if (high != null and low != null) {
                byte = high.? * 16 + low.?;
                at += 2;
            }
        }
        read[count] = byte;
        count += 1;
    }
    return count == read.len and std.ascii.eqlIgnoreCase(&read, "top");
}

test "top, in any case and written with %s, is the top of the page" {
    const testing = std.testing;
    for ([_][]const u8{ "top", "TOP", "Top", "%74op", "t%4Fp", "%74%6F%70" }) |name| try testing.expect(isTop(name));
    for ([_][]const u8{ "", "to", "tops", "top ", "%7", "%74o", "t%op", "on-the-board", "%2574op" }) |name| try testing.expect(!isTop(name));
}
