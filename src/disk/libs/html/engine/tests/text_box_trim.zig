// SPDX-License-Identifier: MIT
//! `text-box-trim`, `text-box-edge` and `baseline-source` (css.library
//! 1.41, html.library 1.71) laid out as Chrome 159 lays them out: a
//! block's first and last formatted lines trimmed to their root inline
//! box's edges - `text` its font's ascent and descent in whole pixels,
//! `cap` and `ex` the heights on the nearest 64th, `alphabetic` the
//! baseline -, the trim passed on to a first and a last child but not
//! through a border or padding, the lines of a multi-column container
//! trimmed at its columns' breaks, an inline block aligned by its first
//! or its last baseline. The numbers are Chrome's, measured in Ahem
//! (`wpt/fonts/Ahem.ttf`), Liberation Sans and Liberation Serif, the
//! test's font each file read whole (`math_font.zig`'s `Sfnt`) - its
//! capital's and x's heights from its `OS/2` table, as truetype.library
//! reads them; skipped without the files.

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

/// A font file read whole, its capital's and x's heights from its `OS/2`
/// table, in its units; null where it is not there.
const File = struct {
    bytes: []const u8,
    cap: i32,
    x: i32,
    upem: i32,

    fn read(comptime in_wpt: bool, name: []const u8) ?File {
        const dir = if (in_wpt) test_options.wpt_dir else test_options.fonts_dir;
        if (dir.len == 0) return null;
        const path = std.fmt.allocPrint(testing.allocator, "{s}/{s}", .{ dir, name }) catch return null;
        defer testing.allocator.free(path);
        const bytes = std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(16 << 20)) catch return null;
        var f = File{ .bytes = bytes, .cap = 0, .x = 0, .upem = 1000 };
        const os2 = table(bytes, "OS/2") orelse return f;
        if (os2.len >= 90) {
            f.x = std.mem.readInt(i16, os2[86..88], .big);
            f.cap = std.mem.readInt(i16, os2[88..90], .big);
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

/// The test's font: `Sfnt` with the edges `text-box-edge` reads
/// (`seam.Metrics.ex_edge`, `cap_edge`) filled in as html.library's
/// seam fills them.
const Edged = struct {
    sfnt: math_font.Sfnt,
    file: File,
    vtable: seam.Fonts.VTable = undefined,

    var open_of: *const fn (context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque = undefined;
    var current: *const File = undefined;

    fn fonts(e: *Edged) seam.Fonts {
        const inner = e.sfnt.fonts();
        e.vtable = inner.vtable.*;
        open_of = inner.vtable.open;
        current = &e.file;
        e.vtable.open = open;
        return .{ .context = inner.context, .vtable = &e.vtable };
    }

    fn open(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
        const face = open_of(context, font, metrics) orelse return null;
        const em = seam.fromPx(font.size);
        metrics.ex_edge = seam.edgeOf(current.x, em, current.upem);
        metrics.cap_edge = seam.edgeOf(current.cap, em, current.upem);
        return face;
    }
};

/// A page laid out in one font file.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: *page_tests.HostStyler,
    edged: *Edged,

    fn init(file: File, source: []const u8, text_box: bool) !Laid {
        const styler = try testing.allocator.create(page_tests.HostStyler);
        errdefer testing.allocator.destroy(styler);
        styler.* = .{};
        const edged = try testing.allocator.create(Edged);
        errdefer testing.allocator.destroy(edged);
        edged.* = .{ .sfnt = math_font.Sfnt.init(file.bytes) orelse return error.SkipZigTest, .file = file };
        const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
        errdefer doc.destroy();
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = edged.fonts(),
            .unicode_base = unicode_tests.base(),
            .text_box = text_box,
            .baseline_source = text_box,
        });
        return .{ .doc = doc, .page = page, .styler = styler, .edged = edged };
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.allocator.destroy(laid.edged);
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

/// A block of one line, `<span>Hx</span>`, in a font `size` pixels and
/// a line twice as high, trimmed so: Chrome's height of the block.
const Row = struct { edge: []const u8, trim: []const u8, height: f64 };

/// How many of `rows` are not Chrome's in `file` at `size` pixels.
fn heights(file: File, size: []const u8, rows: []const Row) !usize {
    var source: std.ArrayList(u8) = .empty;
    defer source.deinit(testing.allocator);
    try source.print(testing.allocator, "<!DOCTYPE html><style>body{{margin:0}} div{{font-size:{s}px;line-height:2}}</style>", .{size});
    for (rows, 0..) |r, i| try source.print(testing.allocator, "<div id=d{d} style=\"text-box-trim:{s};text-box-edge:{s}\"><span>Hx</span></div>", .{ i, r.trim, r.edge });
    var laid = try Laid.init(file, source.items, true);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    var wrong: usize = 0;
    for (rows, 0..) |r, i| {
        var id_buf: [8]u8 = undefined;
        const id = try std.fmt.bufPrint(&id_buf, "d{d}", .{i});
        const got = (try laid.box(id)).height;
        if (got != px(r.height)) {
            std.debug.print("{s}px {s} {s}: {d:.4}, Chrome {d:.4}\n", .{ size, r.edge, r.trim, @as(f64, @floatFromInt(got)) / unit, r.height });
            wrong += 1;
        }
    }
    return wrong;
}

test "Ahem at 23.5 pixels: a line of 47 trimmed to its ascent and descent of 19 and 5, its capital's 18.797, its baseline" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const rows = [_]Row{
        .{ .edge = "auto", .trim = "none", .height = 47 },
        .{ .edge = "auto", .trim = "trim-start", .height = 36 },
        .{ .edge = "auto", .trim = "trim-end", .height = 35 },
        .{ .edge = "text", .trim = "trim-both", .height = 24 },
        .{ .edge = "cap text", .trim = "trim-start", .height = 35.796875 },
        .{ .edge = "cap text", .trim = "trim-both", .height = 23.796875 },
        .{ .edge = "ex text", .trim = "trim-both", .height = 23.796875 },
        .{ .edge = "text alphabetic", .trim = "trim-end", .height = 30 },
        .{ .edge = "text alphabetic", .trim = "trim-both", .height = 19 },
        .{ .edge = "cap alphabetic", .trim = "trim-both", .height = 18.796875 },
    };
    try testing.expectEqual(@as(usize, 0), try heights(file, "23.5", &rows));
}

test "Liberation Sans at 13 pixels: its capital 8.9375 and its x 6.875 high, on the nearest 64th" {
    const file = File.read(false, "liberation-fonts-ttf-2.1.5/LiberationSans-Regular.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const rows = [_]Row{
        .{ .edge = "auto", .trim = "none", .height = 26 },
        .{ .edge = "text", .trim = "trim-start", .height = 21 },
        .{ .edge = "text", .trim = "trim-end", .height = 20 },
        .{ .edge = "text", .trim = "trim-both", .height = 15 },
        .{ .edge = "cap text", .trim = "trim-start", .height = 17.9375 },
        .{ .edge = "cap text", .trim = "trim-both", .height = 11.9375 },
        .{ .edge = "ex text", .trim = "trim-start", .height = 15.875 },
        .{ .edge = "ex text", .trim = "trim-both", .height = 9.875 },
        .{ .edge = "text alphabetic", .trim = "trim-end", .height = 17 },
        .{ .edge = "cap alphabetic", .trim = "trim-both", .height = 8.9375 },
        .{ .edge = "ex alphabetic", .trim = "trim-both", .height = 6.875 },
    };
    try testing.expectEqual(@as(usize, 0), try heights(file, "13", &rows));
}

test "Liberation Serif at 37 pixels" {
    const file = File.read(false, "liberation-fonts-ttf-2.1.5/LiberationSerif-Regular.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const rows = [_]Row{
        .{ .edge = "auto", .trim = "none", .height = 74 },
        .{ .edge = "auto", .trim = "trim-both", .height = 41 },
        .{ .edge = "cap text", .trim = "trim-start", .height = 49.234375 },
        .{ .edge = "cap text", .trim = "trim-both", .height = 32.234375 },
        .{ .edge = "ex text", .trim = "trim-both", .height = 24.984375 },
        .{ .edge = "text alphabetic", .trim = "trim-end", .height = 49 },
        .{ .edge = "cap alphabetic", .trim = "trim-both", .height = 24.234375 },
        .{ .edge = "ex alphabetic", .trim = "trim-both", .height = 16.984375 },
    };
    try testing.expectEqual(@as(usize, 0), try heights(file, "37", &rows));
}

/// The trim passed on, or not; an inline box's own; the lines of a
/// multi-column container trimmed at its breaks. Ahem 20 pixels, lines
/// of 40.
const passed_on =
    \\<!DOCTYPE html><style>body{margin:0;font:20px/2 Ahem} section{margin-bottom:10px;width:300px} .t{text-box-trim:trim-both}
    \\.mc{columns:3;column-fill:auto;column-gap:0;width:300px;height:70px;orphans:1;widows:1}</style>
    \\<section id=p1 class=t><div id=p1a>A</div><div id=p1b>B</div></section>
    \\<section id=p2 class=t><div id=p2a style="padding-top:1px">A</div><div id=p2b style="border-bottom:1px solid">B</div></section>
    \\<section id=p3 class=t><div></div><div id=p3a>A</div></section>
    \\<section id=p4 class=t><span id=p4a style="display:inline-block">A</span></section>
    \\<section id=p5 class=t style="padding:5px">A</section>
    \\<section id=p6 class=t><div id=p6a style="float:left">A</div>B</section>
    \\<section id=p7 class=t style="display:flow-root"><div id=p7a style="display:flow-root">A</div></section>
    \\<section id=p8 class=t style="text-box-edge: cap alphabetic">A<br>B</section>
    \\<section id=p9 class=t style="line-height:10px">A</section>
    \\<section id=p10 style="text-box: trim-start"><span id=p10a style="text-box: trim-both ex alphabetic; font-size:40px">A</span></section>
    \\<div id=m1 class="mc t"><span id=ma>A</span><br><span id=mb>B</span><br><span id=mc>C</span><br><span id=md>D</span><br><span id=me>E</span></div>
;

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

const passed_on_cases = [_]Case{
    .{ "p1", 0, 0, 300, 60 },
    .{ "p1a", 0, 0, 300, 30 },
    .{ "p1b", 0, 30, 300, 30 },
    .{ "p2", 0, 70, 300, 82 },
    .{ "p2a", 0, 70, 300, 41 },
    .{ "p2b", 0, 111, 300, 41 },
    .{ "p3", 0, 162, 300, 30 },
    .{ "p3a", 0, 162, 300, 30 },
    .{ "p4", 0, 202, 300, 20 },
    .{ "p4a", 0, 192, 20, 40 },
    .{ "p5", 0, 232, 310, 30 },
    .{ "p6", 0, 272, 300, 20 },
    .{ "p6a", 0, 262, 20, 40 },
    .{ "p7", 20, 302, 300, 20 },
    .{ "p7a", 20, 302, 300, 20 },
    .{ "p8", 0, 332, 300, 56 },
    .{ "p9", 0, 398, 300, 20 },
    .{ "p10", 0, 428, 300, 44 },
    .{ "p10a", 0, 412, 40, 32 },
    .{ "m1", 0, 482, 300, 70 },
    .{ "ma", 0, 482, 20, 20 },
    .{ "mb", 0, 522, 20, 20 },
    .{ "mc", 100, 482, 20, 20 },
    .{ "md", 100, 522, 20, 20 },
    .{ "me", 200, 482, 20, 20 },
};

test "the trim passed on to a first and a last child, not through a border or padding nor past an empty first one; an inline block, a float apart; an inline box's own; a multi-column container's lines at its breaks" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    var laid = try Laid.init(file, passed_on, true);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid, &passed_on_cases));
}

test "a css.library before 1.41: no line trimmed, an inline block on its last baseline" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    var laid = try Laid.init(file, passed_on ++ "<section id=s1><i id=b1 style=\"display:inline-block;width:10px;height:10px\"></i><div style=\"display:inline-block;font-size:30px;line-height:1;baseline-source:first\">A<br>B</div></section>", false);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    try testing.expectEqual(@as(i32, 80 * unit), (try laid.box("p1")).height);
    try testing.expectEqual(@as(i32, 10 * unit), (try laid.box("p9")).height);
    try testing.expectEqual(@as(i32, 44 * unit), (try laid.box("b1")).y - (try laid.box("s1")).y);
}

test "baseline-source: an inline block on its first or its last baseline, a scroll container's no lower than its bottom" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const source =
        \\<!DOCTYPE html><style>body{margin:0;font:20px/1 Ahem} section{margin-bottom:10px;width:400px}
        \\i{display:inline-block;width:10px;height:10px} .ib{display:inline-block;font-size:30px}</style>
        \\<section id=s1><i id=b1></i><div class=ib style="baseline-source:first">A<br>B</div></section>
        \\<section id=s2><i id=b2></i><div class=ib style="baseline-source:last">A<br>B</div></section>
        \\<section id=s3><i id=b3></i><div class=ib>A<br>B</div></section>
        \\<section id=s4><i id=b4></i><div class=ib style="display:inline-flex;flex-direction:column;baseline-source:last"><div>A</div><div>B</div></div></section>
        \\<section id=s5><i id=b5></i><div class=ib style="display:inline-flex;flex-direction:column"><div>A</div><div>B</div></div></section>
        \\<section id=s6><i id=b6></i><div class=ib style="overflow:hidden;height:40px;baseline-source:first">A<br>B</div></section>
        \\<section id=s7><i id=b7></i><div class=ib style="overflow:hidden;height:40px;baseline-source:last">A<br>B</div></section>
    ;
    var laid = try Laid.init(file, source, true);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    const chrome = [_]f64{ 14, 44, 44, 44, 14, 14, 30 };
    var wrong: usize = 0;
    for (chrome, 1..) |want, i| {
        var b_buf: [4]u8 = undefined;
        var s_buf: [4]u8 = undefined;
        const b = try laid.box(try std.fmt.bufPrint(&b_buf, "b{d}", .{i}));
        const s = try laid.box(try std.fmt.bufPrint(&s_buf, "s{d}", .{i}));
        if (b.y - s.y != px(want)) {
            std.debug.print("#b{d}: {d:.3}, Chrome {d:.3}\n", .{ i, @as(f64, @floatFromInt(b.y - s.y)) / unit, want });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "trimmed blocks laid out again after a restyle and at another width as they were laid out first" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const ids = [_][]const u8{ "p1", "p1a", "p1b", "p2", "p2a", "p3", "p3a", "p4", "p4a", "p5", "p6", "p7", "p8", "p9", "p10", "p10a", "m1", "ma", "mb", "mc", "md", "me" };
    var again = try Laid.init(file, passed_on, true);
    defer again.deinit();
    try again.page.layOut(800, 600);
    try restyle(again.doc);
    try again.page.layOut(800, 600);
    try again.page.layOut(500, 600);
    try again.page.layOut(800, 600);
    var fresh = try Laid.init(file, passed_on, true);
    defer fresh.deinit();
    try restyle(fresh.doc);
    try fresh.page.layOut(800, 600);
    var wrong: usize = 0;
    for (ids) |id| {
        const a = try again.box(id);
        const b = try fresh.box(id);
        if (a.x != b.x or a.y != b.y or a.width != b.width or a.height != b.height) {
            std.debug.print("#{s}: laid out again {d},{d} {d}x{d}, first {d},{d} {d}x{d}\n", .{ id, a.x, a.y, a.width, a.height, b.x, b.y, b.width, b.height });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
    // The restyle took: the first trimmed at its start alone, the
    // second at its end by cap and alphabetic.
    try testing.expectEqual(@as(i32, 70 * unit), (try fresh.box("p1")).height);
}

/// Trims and edges changed, one block's padding gone.
fn restyle(doc: *tree.Doc) !void {
    const styles = [_][2][]const u8{
        .{ "p1", "text-box-trim: trim-start" },
        .{ "p2a", "padding-top: 0" },
        .{ "p8", "text-box: trim-end cap alphabetic" },
        .{ "p10a", "text-box: none" },
        .{ "m1", "text-box-trim: trim-end" },
    };
    for (styles) |s| {
        const n: *tree.Node = @constCast(tree.findId(doc.public.node, s[0]) orelse return error.NoSuchElement);
        try testing.expect(dom.setAttribute(doc, n, "style", s[1]));
    }
}
