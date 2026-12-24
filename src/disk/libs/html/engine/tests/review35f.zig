// SPDX-License-Identifier: MIT
//! Host tests of round r35's `text-autospace` (CSS Text 4's 6.4,
//! html.library 1.73, `page/line.zig`'s `Content.findAutospaces`), as
//! Chrome 159.0.8154.112 lays it out: an eighth of the font size put
//! after an ideograph before a letter or numeral and after one of those
//! before an ideograph - across the edges of inline boxes, after the
//! character before it, none at the end of a line -, in a text of
//! Chinese after its `!`, `,`, `.` and the like too; none with
//! `no-autospace`, the initial value.
//!
//! The font is the seam's fixed one: each character half the size wide.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

/// An element's border box, measured from its container's: across and
/// down, wide and high; a size of -1 not looked at.
const Rect = struct { []const u8, []const u8, f64, f64, f64, f64 };

const source =
    \\<!DOCTYPE html><style>body { margin: 0; font-size: 40px; line-height: 50px } .n { text-autospace: normal }</style><div id=top>
    \\<div id=a class=n><span id=a1>国X</span><span id=a2>1国</span></div>
    \\<div id=b class=n><span id=b1>国</span><span id=b2>X</span></div>
    \\<div id=c><span id=c1>国</span><span id=c2>X</span></div>
    \\<div id=d class=n style="width: 90px"><span id=d1>国国国国</span><span id=d2>X</span>国</div>
    \\<div id=e class=n lang=zh-Hans><span id=e1>国!</span>国<span id=e2>国(</span>国</div>
    \\<div id=f class=n><span id=f1>国!</span>国<span id=f2>国 </span>X</div>
    \\<div id=g class=n><span id=g1 style="text-autospace: no-autospace">国</span><span id=g2>X</span></div>
    \\</div>
;

/// How many of the numbers of `cases` are not Chrome's, `source` laid
/// out 800 by 600 pixels.
fn mismatchesIn(cases: []const Rect) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const m = tree.findId(doc.public.node, c[1]) orelse return error.NoSuchElement;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const mb = page.nodeBox(m) orelse return error.NoBox;
        const got = [4]i32{ r.x - mb.x, r.y - mb.y, r.width, r.height };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[2], c[3], c[4], c[5] }, names) |g, want, name| {
            if (want < 0) continue;
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.4}, Chrome {d:.4}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

test "text-autospace: an eighth of the size between ideographs and letters, after the character before" {
    const cases = [_]Rect{
        // 20 + 5 + 20 each; the space between X and 1 none.
        .{ "a1", "a", 0, -1, 45, -1 }, .{ "a2", "a", 45, -1, 45, -1 },
        // Across the edge of the inline boxes, in the first.
        .{ "b1", "b", 0, -1, 25, -1 }, .{ "b2", "b", 25, -1, 20, -1 },
        // `no-autospace`, the initial value; and in the box before.
        .{ "c1", "c", 0, -1, 20, -1 }, .{ "c2", "c", 20, -1, 20, -1 },
        .{ "g1", "g", 0, -1, 20, -1 }, .{ "g2", "g", 20, -1, 20, -1 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(&cases));
}

test "text-autospace: none at the end of a line, none across a space" {
    const cases = [_]Rect{
        // 80 fit in 90; with its space and the X 105 do not: the X
        // begins the next line, its space before the 国 after it.
        .{ "d1", "d", 0, -1, 80, -1 },  .{ "d2", "d", 0, -1, 25, -1 },
        .{ "f2", "f", 60, -1, 40, -1 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(&cases));
}

test "text-autospace: Chinese punctuation spaced as letters, brackets not" {
    const cases = [_]Rect{
        .{ "e1", "e", 0, -1, 50, -1 }, .{ "e2", "e", 70, -1, 40, -1 },
        // Not in a text of no language.
        .{ "f1", "f", 0, -1, 40, -1 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(&cases));
}
