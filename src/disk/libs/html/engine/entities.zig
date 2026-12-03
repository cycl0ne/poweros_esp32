// SPDX-License-Identifier: MIT
//! The HTML standard's named character references looked up: the
//! longest name the text begins with, as the tokenizer's named character
//! reference state takes it (`entities_table.zig`, which tools/htmlgen
//! writes).

const table = @import("entities_table.zig");

pub const Match = struct {
    /// The bytes of the name, without its `&`.
    len: usize,
    first: u21,
    /// 0 where the name stands for one code point.
    second: u21,
};

fn nameAt(index: usize) []const u8 {
    const e = table.entities[index];
    return table.names[e.at..][0..e.len];
}

/// The byte `k` of entry `index`'s name; -1 past its end, so that a name
/// sorts before every longer one it begins.
fn byteAt(index: usize, k: usize) i16 {
    const name = nameAt(index);
    return if (k < name.len) name[k] else -1;
}

/// The longest name `text` begins with; null for none.
pub fn longest(text: []const u8) ?Match {
    var lo: usize = 0;
    var hi: usize = table.entities.len;
    var best: ?usize = null;
    var k: usize = 0;
    // The entries from `lo` to `hi` begin with text[0..k]; those whose
    // byte k is text[k] are found by two searches, as they are sorted.
    while (k < text.len and k < table.longest and lo < hi) {
        const c: i16 = text[k];
        var a = lo;
        var b = hi;
        while (a < b) {
            const m = (a + b) / 2;
            if (byteAt(m, k) < c) a = m + 1 else b = m;
        }
        const first = a;
        b = hi;
        while (a < b) {
            const m = (a + b) / 2;
            if (byteAt(m, k) <= c) a = m + 1 else b = m;
        }
        lo = first;
        hi = a;
        k += 1;
        if (lo < hi and table.entities[lo].len == k) best = lo;
    }
    const index = best orelse return null;
    const e = table.entities[index];
    return .{ .len = e.len, .first = e.first, .second = e.second };
}

/// The code points a whole name stands for - with its semicolon -, as
/// XML reads an XHTML page's references; null for none.
pub fn exact(name: []const u8) ?Match {
    const m = longest(name) orelse return null;
    return if (m.len == name.len) m else null;
}

const std = @import("std");
const testing = std.testing;

test "the longest name a text begins with" {
    const amp = longest("amp;rest").?;
    try testing.expectEqual(@as(usize, 4), amp.len);
    try testing.expectEqual(@as(u21, '&'), amp.first);
    // `not` without its semicolon, as a page may write it.
    const not = longest("notit;").?;
    try testing.expectEqual(@as(usize, 3), not.len);
    try testing.expectEqual(@as(u21, 0xAC), not.first);
    try testing.expectEqual(@as(usize, 6), longest("notin;").?.len);
    // Two code points.
    const nvlt = longest("nvlt;").?;
    try testing.expectEqual(@as(u21, '<'), nvlt.first);
    try testing.expectEqual(@as(u21, 0x20D2), nvlt.second);
    try testing.expectEqual(@as(?Match, null), longest("xyzzy;"));
    try testing.expectEqual(@as(?Match, null), longest(""));
    try testing.expect(exact("CounterClockwiseContourIntegral;") != null);
    try testing.expectEqual(@as(?Match, null), exact("amp"[0..2]));
    // Every name of the table found as itself.
    for (0..table.entities.len) |i| {
        const m = longest(nameAt(i)).?;
        try testing.expectEqual(@as(usize, table.entities[i].len), m.len);
    }
}
