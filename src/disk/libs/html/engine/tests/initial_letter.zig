// SPDX-License-Identifier: MIT
//! `initial-letter` (css.library 1.42, html.library 1.72) laid out as
//! Chrome 159 lays it out: a `::first-letter` made an initial letter -
//! its text's font sized so its caps are as tall as the paragraph's
//! and `size - 1` of its lines, the box as wide and high as the ink -,
//! sunk or raised, the lines after wrapping around it as around a
//! float, a paragraph after one that begins with its own below it, in
//! a paragraph read from right to left, with a text-indent, with its
//! own margins and down a column. The numbers are Chrome's, measured in
//! Ahem (`wpt/fonts/Ahem.ttf`) and Liberation Serif, the test's font
//! each file read whole (`math_font.zig`'s `Sfnt`), its capital's
//! height from its `OS/2` table on the 64th below, as truetype.library
//! reads it; skipped without the files.

const std = @import("std");
const testing = std.testing;
const test_options = @import("test_options");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const dom = @import("../dom.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const math_font = @import("math_font.zig");

const unit = seam.unit;
const Rect = page_mod.Rect;

/// A font file read whole, its capital's height from its `OS/2` table,
/// in its units; null where it is not there.
const File = struct {
    bytes: []const u8,
    cap: i32,
    upem: i32,

    fn read(comptime in_wpt: bool, name: []const u8) ?File {
        const dir = if (in_wpt) test_options.wpt_dir else test_options.fonts_dir;
        if (dir.len == 0) return null;
        const path = std.fmt.allocPrint(testing.allocator, "{s}/{s}", .{ dir, name }) catch return null;
        defer testing.allocator.free(path);
        const bytes = std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(16 << 20)) catch return null;
        var f = File{ .bytes = bytes, .cap = 0, .upem = 1000 };
        if (table(bytes, "OS/2")) |os2| {
            if (os2.len >= 90) f.cap = std.mem.readInt(i16, os2[88..90], .big);
        }
        if (table(bytes, "head")) |head| {
            if (head.len >= 20) f.upem = std.mem.readInt(u16, head[18..20], .big);
        }
        return f;
    }

    fn deinit(f: *const File) void {
        testing.allocator.free(f.bytes);
    }

    fn table(bytes: []const u8, comptime tag: *const [4]u8) ?[]const u8 {
        if (bytes.len < 12) return null;
        const count = std.mem.readInt(u16, bytes[4..6], .big);
        for (0..count) |i| {
            const at = 12 + 16 * i;
            if (at + 16 > bytes.len) return null;
            if (!std.mem.eql(u8, bytes[at..][0..4], tag)) continue;
            const offset = std.mem.readInt(u32, bytes[at + 8 ..][0..4], .big);
            const length = std.mem.readInt(u32, bytes[at + 12 ..][0..4], .big);
            if (@as(u64, offset) + length > bytes.len) return null;
            return bytes[offset..][0..length];
        }
        return null;
    }
};

/// The test's font: `Sfnt` with its capital's height from the file, as
/// html.library's seam has it.
const Capped = struct {
    sfnt: math_font.Sfnt,
    file: File,
    vtable: seam.Fonts.VTable = undefined,

    var open_of: *const fn (context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque = undefined;
    var current: *const File = undefined;

    fn fonts(e: *Capped) seam.Fonts {
        const inner = e.sfnt.fonts();
        e.vtable = inner.vtable.*;
        open_of = inner.vtable.open;
        current = &e.file;
        e.vtable.open = open;
        return .{ .context = inner.context, .vtable = &e.vtable };
    }

    fn open(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
        const face = open_of(context, font, metrics) orelse return null;
        const em: i64 = seam.fromPx(font.size);
        if (current.cap > 0) metrics.cap_height = @intCast(@divTrunc(current.cap * em, current.upem));
        return face;
    }
};

/// A page laid out in one font file.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: *page_tests.HostStyler,
    capped: *Capped,

    fn init(file: File, source: []const u8, initial_letter: bool) !Laid {
        const styler = try testing.allocator.create(page_tests.HostStyler);
        errdefer testing.allocator.destroy(styler);
        styler.* = .{};
        const capped = try testing.allocator.create(Capped);
        errdefer testing.allocator.destroy(capped);
        capped.* = .{ .sfnt = math_font.Sfnt.init(file.bytes) orelse return error.SkipZigTest, .file = file };
        const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
        errdefer doc.destroy();
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = capped.fonts(),
            .unicode_base = unicode_tests.base(),
            .initial_letter = initial_letter,
        });
        return .{ .doc = doc, .page = page, .styler = styler, .capped = capped };
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.allocator.destroy(laid.capped);
        testing.allocator.destroy(laid.styler);
    }

    fn box(laid: *Laid, id: []const u8) !Rect {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        return laid.page.nodeBox(n) orelse error.NoBox;
    }
};

/// `value` pixels as Chrome has them, in 64ths.
fn px(value: f64) i32 {
    return @intFromFloat(@round(value * unit));
}

/// An element and its border box in Chrome: across, down, wide, high.
const Case = struct { []const u8, f64, f64, f64, f64 };

fn mismatches(laid: *Laid, cases: []const Case) !usize {
    var wrong: usize = 0;
    for (cases) |c| {
        const r = try laid.box(c[0]);
        const got = [4]i32{ r.x, r.y, r.width, r.height };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[1], c[2], c[3], c[4] }, names) |g, want, name| {
            if (g != px(want)) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

/// Paragraphs of Ahem 20 pixels on lines of 24, each beginning with an
/// initial letter three lines tall: dropped, `2.5 2`, raised, `2 5`,
/// with margins, read from right to left, after a text-indent; a short
/// one and a paragraph after it, which wraps around its letter; a short
/// one and one with a letter of its own, which goes below it; one down
/// columns from right to left.
const page_source =
    \\<!DOCTYPE html><style>body{margin:0}
    \\div{font:20px/24px Ahem;width:230px;border:1px solid;margin-bottom:10px}
    \\.a::first-letter{initial-letter:3}
    \\#d2::first-letter{initial-letter:2.5 2} #d3::first-letter{initial-letter:3 raise}
    \\#d4::first-letter{initial-letter:2 5} #d5::first-letter{margin:10px 45px 30px 15px}
    \\#d6{direction:rtl} #d7{text-indent:10px} #d10{writing-mode:vertical-rl;height:230px;width:auto}</style>
    \\<div class=a id=d1>A<span id=t1>bc</span><br><span id=u1>def</span><br><span id=v1>ghi</span><br><span id=w1>jkl</span><br><span id=x1>mno</span></div>
    \\<div class=a id=d2>A<span id=t2>bc</span><br><span id=u2>def</span><br><span id=v2>ghi</span><br><span id=w2>jkl</span><br><span id=x2>mno</span></div>
    \\<div class=a id=d3>A<span id=t3>bc</span><br><span id=u3>def</span><br><span id=v3>ghi</span><br><span id=w3>jkl</span><br><span id=x3>mno</span></div>
    \\<div class=a id=d4>A<span id=t4>bc</span><br><span id=u4>def</span><br><span id=v4>ghi</span><br><span id=w4>jkl</span><br><span id=x4>mno</span><br><span id=y4>pqr</span></div>
    \\<div class=a id=d5>A<span id=t5>bc</span><br><span id=u5>def</span><br><span id=v5>ghi</span><br><span id=w5>jkl</span><br><span id=x5>mno</span></div>
    \\<div class=a id=d6>A<span id=t6>bc</span><br><span id=u6>def</span><br><span id=v6>ghi</span><br><span id=w6>jkl</span><br><span id=x6>mno</span></div>
    \\<div class=a id=d7>A<span id=t7>bc</span><br><span id=u7>def</span><br><span id=v7>ghi</span><br><span id=w7>jkl</span><br><span id=x7>mno</span></div>
    \\<section><div class=a id=d8 style="margin:0">A<span id=t8>b</span></div><div id=d8b style="margin:0"><span id=t8b>cd</span><br><span id=u8b>ef</span><br><span id=v8b>gh</span></div></section>
    \\<section><div class=a id=d9 style="margin:0">A<span id=t9>b</span></div><div class=a id=d9b style="margin:0">C<span id=t9b>d</span></div></section>
    \\<div class=a id=d10>A<span id=t10>bc</span><br><span id=u10>def</span><br><span id=v10>ghi</span><br><span id=w10>jkl</span></div>
;

/// Chrome's boxes. Of the paragraph read from right to left its block
/// and its last line alone: the test's fonts tell no levels of the
/// bidirectional algorithm (`seam.Fonts.levels`), so its Latin text is
/// not read from left to right inside it as Chrome reads it.
const chrome_cases = [_]Case{
    .{ "d1", 0, 0, 232, 122 },    .{ "t1", 81, 3, 40, 20 },     .{ "u1", 81, 27, 60, 20 },
    .{ "w1", 81, 75, 60, 20 },    .{ "x1", 1, 99, 60, 20 },     .{ "d2", 0, 132, 232, 134 },
    .{ "t2", 66, 147, 40, 20 },   .{ "v2", 66, 195, 60, 20 },   .{ "w2", 1, 219, 60, 20 },
    .{ "d3", 0, 276, 232, 170 },  .{ "t3", 81, 327, 40, 20 },   .{ "u3", 81, 351, 60, 20 },
    .{ "v3", 1, 375, 60, 20 },    .{ "d4", 0, 456, 232, 146 },  .{ "t4", 51, 459, 40, 20 },
    .{ "x4", 51, 555, 60, 20 },   .{ "y4", 1, 579, 60, 20 },    .{ "d5", 0, 612, 232, 122 },
    .{ "t5", 141, 615, 40, 20 },  .{ "x5", 141, 711, 60, 20 },  .{ "d6", 0, 744, 232, 122 },
    .{ "x6", 171, 843, 60, 20 },  .{ "t7", 101, 879, 40, 20 },  .{ "w7", 101, 951, 60, 20 },
    .{ "x7", 1, 975, 60, 20 },    .{ "d8", 0, 1008, 232, 26 },  .{ "t8", 81, 1011, 20, 20 },
    .{ "d8b", 0, 1034, 232, 74 }, .{ "t8b", 81, 1037, 40, 20 }, .{ "v8b", 81, 1085, 40, 20 },
    .{ "d9", 0, 1108, 232, 26 },  .{ "d9b", 0, 1134, 232, 82 }, .{ "t9b", 81, 1193, 20, 20 },
    .{ "d10", 0, 1273, 98, 232 }, .{ "t10", 75, 1354, 20, 40 }, .{ "u10", 51, 1354, 20, 60 },
    .{ "w10", 3, 1354, 20, 60 },
};

test "initial letters dropped, raised and sunk, with margins, from right to left, indented, beside a short paragraph and the next, down a column, as Chrome 159 places them" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    var laid = try Laid.init(file, page_source, true);
    defer laid.deinit();
    try laid.page.layOut(800, 1400);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid, &chrome_cases));
}

test "Liberation Serif at 16 pixels: a T three lines tall, its box as wide as its ink" {
    const file = File.read(false, "liberation-fonts-ttf-2.1.5/LiberationSerif-Regular.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const source =
        \\<!DOCTYPE html><style>body{margin:0} div{font-size:16px;line-height:18px;width:230px;border:1px solid} div::first-letter{initial-letter:3}</style>
        \\<div id=d>T<span id=t>he</span> <span id=u>quick</span><br><span id=v>brown</span><br><span id=w>fox</span><br><span id=x>jumps</span></div>
    ;
    var laid = try Laid.init(file, source, true);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    // Chrome 159: the text beside the letter from 43 on, the fourth line
    // below it, the block four lines of 18 high.
    const cases = [_]Case{ .{ "d", 0, 0, 232, 74 }, .{ "t", 43, 1, 15.109375, 17 } };
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid, &cases));
    // Where the lines after begin (their widths the test font's).
    for ([_]Case{ .{ "v", 43, 19, 0, 0 }, .{ "w", 43, 37, 0, 0 }, .{ "x", 1, 55, 0, 0 } }) |c| {
        const r = try laid.box(c[0]);
        try testing.expectEqual(px(c[1]), r.x);
        try testing.expectEqual(px(c[2]), r.y);
    }
}

test "a css.library before 1.42: a first letter an inline box as before" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    var laid = try Laid.init(file, page_source, false);
    defer laid.deinit();
    try laid.page.layOut(800, 1400);
    const cases = [_]Case{ .{ "d1", 0, 0, 232, 122 }, .{ "t1", 21, 3, 40, 20 }, .{ "u1", 1, 27, 60, 20 } };
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid, &cases));
}

/// Line heights and letters changed.
fn restyle(doc: *tree.Doc) !void {
    const styles = [_][2][]const u8{
        .{ "d1", "line-height: 30px" },
        .{ "d4", "font-size: 10px" },
        .{ "d6", "direction: ltr" },
        .{ "d9", "width: 100px" },
    };
    for (styles) |s| {
        const n: *tree.Node = @constCast(tree.findId(doc.public.node, s[0]) orelse return error.NoSuchElement);
        try testing.expect(dom.setAttribute(doc, n, "style", s[1]));
    }
}

test "initial letters laid out again after a restyle and at another width as they were laid out first" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    var again = try Laid.init(file, page_source, true);
    defer again.deinit();
    try again.page.layOut(800, 1400);
    try restyle(again.doc);
    try again.page.layOut(800, 1400);
    try again.page.layOut(500, 1400);
    try again.page.layOut(800, 1400);
    var fresh = try Laid.init(file, page_source, true);
    defer fresh.deinit();
    try restyle(fresh.doc);
    try fresh.page.layOut(800, 1400);
    var wrong: usize = 0;
    for (chrome_cases) |c| {
        const a = try again.box(c[0]);
        const b = try fresh.box(c[0]);
        if (a.x != b.x or a.y != b.y or a.width != b.width or a.height != b.height) {
            std.debug.print("#{s}: laid out again {d},{d} {d}x{d}, first {d},{d} {d}x{d}\n", .{ c[0], a.x, a.y, a.width, a.height, b.x, b.y, b.width, b.height });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
    // The restyle took: the five lines 30 high.
    try testing.expectEqual(@as(i32, px(5 * 30 + 2)), (try fresh.box("d1")).height);
}
