// SPDX-License-Identifier: MIT
//! Host tests of round r35's `text-fit` (CSS Text 5's 9.1, html.library
//! 1.73, `page/line.zig`'s `Fit`), as Chrome 159.0.8154.112 lays it out
//! (Blink's `MeasurePerBlockScale` and `LineFitter`): lines broken at the
//! fonts' own sizes, then their text grown or shrunk to fill the block -
//! `consistent` (the initial method) all lines by the least scale a line
//! takes, `per-line-all` each line by its own, `per-line` each but the
//! last -, an inline box's padding and fixed letter spacing not scaled,
//! a line height of a length not scaled, one of a number scaled; a
//! percentage the least or the most it scales by.
//!
//! The font is the seam's fixed one set to Ahem's measures: each
//! character an em wide, its ascent four fifths of the em. The numbers
//! are Chrome's, of the same page in Ahem.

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
const utf8 = @import("sdk").utility.utf8;

/// The levels of a text in a paragraph read from left to right: its
/// Hebrew letters' 1, the rest 0 - what the bidirectional algorithm
/// gives the pages here.
fn levelsOf(_: *anyopaque, text: []const u8, base: seam.Base, out: []u8) bool {
    if (base != .left_to_right) return false;
    var at: usize = 0;
    while (at < text.len) {
        const start = at;
        const char = utf8.next(text, &at);
        @memset(out[start..at], if (char >= 0x590 and char <= 0x5FF) 1 else 0);
    }
    return true;
}

/// An element's border box, measured from its container's: across and
/// down, wide and high; a size of -1 not looked at.
const Rect = struct { []const u8, []const u8, f64, f64, f64, f64 };

const source =
    \\<!DOCTYPE html><style>body { margin: 0; font: 10px/normal Ahem } div { width: 120px; margin-bottom: 10px }</style><div id=top>
    \\<div id=a style="text-fit: grow; white-space: pre"><span id=a1>ABCDEF</span>
    \\<span id=a2>GHI</span></div>
    \\<div id=b style="font-size: 20px; text-fit: grow per-line-all"><span id=b1>AAAA BBB</span><span id=b2>CC</span></div>
    \\<div id=c style="font-size: 20px; text-fit: grow per-line"><span id=c1>AAAA</span> <span id=c2>BB</span></div>
    \\<div id=d style="font-size: 20px; text-fit: shrink per-line-all 75%; white-space: pre"><span id=d1>ABCDEFGHIJ</span>
    \\<span id=d2>ABCDEFGH</span></div>
    \\<div id=e style="text-fit: grow per-line-all; white-space: pre; line-height: 20px"><span id=e1>ABC</span>
    \\<span id=e2>DEFGHI</span></div>
    \\<div id=f style="width: 110px; font-size: 20px; text-fit: grow; letter-spacing: 10px; white-space: pre"><span id=f1>A</span><span id=f2 style="letter-spacing: 0">A</span></div>
    \\<div id=g style="width: 130px; text-fit: grow; white-space: pre; line-height: 2"><span id=g1 style="padding: 0 5px">ABC</span>DEF</div>
    \\<div id=h style="text-fit: shrink; white-space: pre"><span id=h1>ABCDEFGHIJKLMNOPQRSTUVWX</span>
    \\<span id=h2>AB</span></div>
    \\</div>
;

/// How many of the numbers of `cases` are not Chrome's, `source` laid
/// out 800 by 600 pixels.
fn mismatchesIn(cases: []const Rect) !usize {
    return mismatchesOf(source, 64, cases);
}

/// `mismatchesIn` of a page `text`, the font's characters `share` 64ths
/// of the em wide.
fn mismatchesOf(text: []const u8, share: i32, cases: []const Rect) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = share };
    const plain = fixed.fonts();
    var vtable = plain.vtable.*;
    vtable.levels = levelsOf;
    const doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = .{ .context = plain.context, .vtable = &vtable },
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

test "text-fit consistent: every line by the least scale, a number's line height with it" {
    const cases = [_]Rect{
        // 60 and 30 of 120: both twice as large.
        .{ "a", "top", 0, 0, 120, 40 },   .{ "a1", "a", 0, 0, 120, 20 }, .{ "a2", "a", 0, 20, 60, 20 },
        // The padding is not scaled: (130 - 10) / 60.
        .{ "g", "top", 0, 324, 130, 40 }, .{ "g1", "g", 0, 10, 70, 20 },
        // Shrunk by the longest line's half, the short line too.
        .{ "h1", "h", 0, 0, 120, 5 },
        .{ "h2", "h", 0, 5, 10, 5 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(&cases));
}

test "text-fit per-line-all and per-line: each line by its own, the last kept" {
    const cases = [_]Rect{
        // `AAAA` 1.5 times, `BBBCC` 1.2 times: the span cut between the
        // lines, its second part as large as the text after it.
        .{ "b", "top", 0, 50, 120, 54 }, .{ "b2", "b", 72, 30, 48, 24 },
        // The last line not grown.
        .{ "c1", "c", 0, 0, 120, 30 },   .{ "c2", "c", 0, 30, 40, 20 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(&cases));
}

test "text-fit: a percentage the least, a fixed line height and fixed spacing not scaled" {
    const cases = [_]Rect{
        // 0.6 kept at 0.75; the next line's 0.75 its own.
        .{ "d", "top", 0, 174, 120, 30 }, .{ "d1", "d", 0, 0, 150, 15 },   .{ "d2", "d", 0, 15, 120, 15 },
        // 40 pixel letters on a line 20 high.
        .{ "e", "top", 0, 214, 120, 40 }, .{ "e1", "e", 0, -10, 120, 40 }, .{ "e2", "e", 0, 20, 120, 20 },
        // (110 - 10) / 40: 50 pixel letters, the spacing 10 still.
        .{ "f1", "f", 0, 0, 60, 50 },     .{ "f2", "f", 60, 0, 50, 50 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(&cases));
}

// `text-autospace` beside a run read from right to left (review of
// REVIEW35F's 1.73): the space after an ideograph before the run at the
// ideograph's end, the one after the run before the ideograph after it
// - in that ideograph's span, not the run's (Chrome: the span 45 wide
// at 40 pixels) -, as Blink puts a space at an item's
// boundary into the item before it only where that reads from left to
// right (`TextAutoSpace::InsertSpaceBefore`); before, the second space
// was the run's, drawn at its left with the first (wpt
// text-autospace-mixed-001). Each character 20 pixels, a space 5.
test "text-autospace: a run read from right to left between ideographs spaced on both sides" {
    const page =
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 40px; line-height: 50px }</style><div id=top>
        \\<div id=m style="text-autospace: normal">国国<span id=m1>אבג</span><span id=m2>国</span>国</div>
        \\</div>
    ;
    const cases = [_]Rect{
        .{ "m1", "m", 45, -1, 60, -1 }, .{ "m2", "m", 105, -1, 25, -1 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesOf(page, 32, &cases));
}

// `text-fit: per-line` keeps a paragraph's last line as it is - one a
// forced break ends too, as Blink's `LineFitter::MeasureScale` asks
// `LineInfo::IsLastLine` (Chrome 159, Ahem at 10 pixels, 120 wide):
// "aaaa" before the `<br>` not grown, "bbb bbbb" grown to the width
// (its line 15 high), "cccccc" last.
test "text-fit per-line: a line a forced break ends kept as it is" {
    const page =
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 sans-serif } #f { width: 120px; text-fit: grow per-line }</style>
        \\<div id=top><div id=f><span id=f1>aaaa</span><br><span id=f2>bbb bbbb</span> <span id=f3>cccccc</span></div></div>
    ;
    const cases = [_]Rect{
        .{ "f", "top", 0, 0, 120, 35 }, .{ "f1", "f", 0, 0, 40, 10 },
        .{ "f2", "f", 0, 10, 120, 15 }, .{ "f3", "f", 0, 25, 60, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesOf(page, 64, &cases));
}
