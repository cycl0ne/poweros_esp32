// SPDX-License-Identifier: MIT
//! Text decorations as Chrome 159 draws them (html.library 1.73): the
//! styles of the lines - dotted, dashed and wavy as effects drawn as
//! Skia strokes them, a wavy line's pattern begun where its decorating
//! box's content begins so it runs on unbroken across elements, double
//! as two rectangles -; `text-decoration-inset`, none for a css.library
//! before 1.43; an underline beside a mixed column on the side Blink
//! puts it, flipped with the overline to the right in Japanese; where a
//! glyph's outline crosses a line's band (`seam.Fonts.interceptOf`, for
//! `text-decoration-skip-ink`); and what a state draws otherwise kept
//! when a transition it starts draws its first frame; `under` below the
//! em box, and an underline at its decorating box's baseline under a
//! child set off it. Fixed fonts: each
//! character half its size wide.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
const vector = @import("sdk").vector;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
const paint = @import("../page/paint.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8, inset: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .decoration_inset = inset,
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const tree.Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The rectangles of colour drawn for the element `id`, `high`
    /// pixels high (`across`) or wide, in pixels: x, y, width, height.
    fn rects(laid: *Laid, id: []const u8, thick: i32, across: bool, out: *[8][4]i32) !usize {
        const n = try laid.node(id);
        var count: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .rect or item.box.node != n) continue;
            if ((if (across) item.height else item.width) != thick * unit) continue;
            if (count == out.len) break;
            out[count] = .{ @divFloor(item.x, unit), @divFloor(item.y, unit), @divFloor(item.width, unit), @divFloor(item.height, unit) };
            count += 1;
        }
        return count;
    }

    /// The lines of a style drawn as effects for the element `id`.
    fn decoLines(laid: *Laid, id: []const u8, out: *[8]fx.DecoLine) !usize {
        const n = try laid.node(id);
        const effects = laid.page.fx.effects.items();
        var count: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            switch (effects[item.effect]) {
                .deco => |d| {
                    if (count == out.len) break;
                    out[count] = d;
                    count += 1;
                },
                else => {},
            }
        }
        return count;
    }
};

test "dotted, dashed and wavy lines drawn as effects, double as two rectangles, solid as one (1.73)" {
    const styles = [_]struct { css: []const u8, style: ?fx.DecoStyle, rects: usize }{
        .{ .css = "dotted", .style = .dotted, .rects = 0 },
        .{ .css = "dashed", .style = .dashed, .rects = 0 },
        .{ .css = "wavy", .style = .wavy, .rects = 0 },
        .{ .css = "double", .style = null, .rects = 2 },
        .{ .css = "solid", .style = null, .rects = 1 },
    };
    for (styles) |s| {
        var html: [256]u8 = undefined;
        const page = try std.fmt.bufPrint(&html, "<div id=d style=\"font-size: 20px; text-decoration: underline {s}\">XXXX</div>", .{s.css});
        var laid: Laid = undefined;
        try laid.init(page, true);
        defer laid.deinit();
        var lines: [8]fx.DecoLine = undefined;
        const n = try laid.decoLines("d", &lines);
        var boxes: [8][4]i32 = undefined;
        const r = try laid.rects("d", 2, true, &boxes);
        if (s.style) |want| {
            try testing.expectEqual(@as(usize, 1), n);
            try testing.expectEqual(want, lines[0].style);
            try testing.expectEqual(@as(f32, 2), lines[0].thickness);
            try testing.expectEqual(@as(f32, 40), lines[0].length);
        } else {
            try testing.expectEqual(@as(usize, 0), n);
            try testing.expectEqual(s.rects, r);
            // A double line's second three pixels - its thickness and
            // one - below the first.
            if (s.rects == 2) try testing.expectEqual(@as(i32, 3), boxes[1][1] - boxes[0][1]);
        }
    }
}

test "a wavy line's waves run on across the elements it decorates (1.73)" {
    var laid: Laid = undefined;
    try laid.init("<div id=d style=\"font-size: 20px; text-decoration: underline wavy\">XX<span>XX</span>XX</div>", true);
    defer laid.deinit();
    var lines: [8]fx.DecoLine = undefined;
    const n = try laid.decoLines("d", &lines);
    try testing.expectEqual(@as(usize, 3), n);
    var shifts: [3]f32 = .{ lines[0].shift, lines[1].shift, lines[2].shift };
    std.mem.sort(f32, &shifts, {}, std.sort.asc(f32));
    // Each piece 20 pixels on from the content's start.
    try testing.expectEqual([3]f32{ 0, 20, 40 }, shifts);
}

test "text-decoration-inset shortens the line at its ends, not before css.library 1.43 (1.73)" {
    const cases = [_]struct { css: []const u8, inset: bool, want: [2]i32 }{
        // 40 pixels of text from x 8.
        .{ .css = "5px", .inset = true, .want = .{ 13, 30 } },
        .{ .css = "5px 10px", .inset = true, .want = .{ 13, 25 } },
        .{ .css = "-4px", .inset = true, .want = .{ 4, 48 } },
        .{ .css = "25%", .inset = true, .want = .{ 18, 20 } },
        // `auto`: half the thickness, a pixel at least.
        .{ .css = "auto", .inset = true, .want = .{ 9, 38 } },
        .{ .css = "5px", .inset = false, .want = .{ 8, 40 } },
    };
    for (cases) |c| {
        var html: [256]u8 = undefined;
        const page = try std.fmt.bufPrint(&html, "<body style=\"margin: 8px\"><div style=\"font-size: 20px\"><span id=s style=\"text-decoration: underline; text-decoration-inset: {s}\">XXXX</span></div>", .{c.css});
        var laid: Laid = undefined;
        try laid.init(page, c.inset);
        defer laid.deinit();
        var boxes: [8][4]i32 = undefined;
        const r = try laid.rects("s", 2, true, &boxes);
        try testing.expectEqual(@as(usize, 1), r);
        try testing.expectEqual(c.want, [2]i32{ boxes[0][0], boxes[0][2] });
    }
}

test "text-underline-position: under puts the line below the em box, its offset further (1.73)" {
    const rows = [_][]const u8{ "auto", "under", "under; text-underline-offset: 3px" };
    var ys: [3]i32 = undefined;
    for (rows, 0..) |row, i| {
        var html: [256]u8 = undefined;
        const page = try std.fmt.bufPrint(&html, "<div id=d style=\"font-size: 20px; text-decoration: underline; text-underline-position: {s}\">XXXX</div>", .{row});
        var laid: Laid = undefined;
        try laid.init(page, true);
        defer laid.deinit();
        var boxes: [8][4]i32 = undefined;
        try testing.expectEqual(@as(usize, 1), try laid.rects("d", 2, true, &boxes));
        ys[i] = boxes[0][1];
    }
    try testing.expect(ys[1] > ys[0]);
    try testing.expectEqual(ys[1] + 3, ys[2]);
}

test "an underline drawn at its decorating box's baseline under a child set off it (1.73)" {
    var laid: Laid = undefined;
    try laid.init("<div style=\"font-size: 20px\"><span id=s style=\"text-decoration: underline\">XX<span id=up style=\"vertical-align: 10px\">XX</span></span></div>", true);
    defer laid.deinit();
    // The raised piece's line drawn for the span at its own text's
    // baseline, not 10 pixels up with the piece.
    var lines: [8][4]i32 = undefined;
    const n = try laid.rects("s", 2, true, &lines);
    try testing.expect(n >= 2);
    for (lines[1..n]) |r| try testing.expectEqual(lines[0][1], r[1]);
}

test "an underline beside a mixed column on the left, on the right in Japanese, with the overline on the left (1.73)" {
    for ([_]bool{ false, true }) |ja| {
        var html: [256]u8 = undefined;
        const page = try std.fmt.bufPrint(&html, "<div lang={s} style=\"writing-mode: vertical-rl; font-size: 20px\"><span id=u style=\"text-decoration: underline\">XX</span><span id=o style=\"text-decoration: overline\">XX</span></div>", .{if (ja) "ja" else "en"});
        var laid: Laid = undefined;
        try laid.init(page, true);
        defer laid.deinit();
        var under: [8][4]i32 = undefined;
        var over: [8][4]i32 = undefined;
        try testing.expectEqual(@as(usize, 1), try laid.rects("u", 2, false, &under));
        try testing.expectEqual(@as(usize, 1), try laid.rects("o", 2, false, &over));
        const box = laid.page.nodeBox(try laid.node("u")) orelse return error.NoBox;
        const middle = @divFloor(box.x + @divTrunc(box.width, 2), unit);
        // The under side's line a pixel past the em box's edge, ten
        // pixels from the middle, growing away from it.
        if (ja) {
            try testing.expectEqual(middle + 11, under[0][0]);
            try testing.expectEqual(middle - 13, over[0][0]);
        } else {
            try testing.expectEqual(middle - 13, under[0][0]);
            try testing.expect(over[0][0] >= middle + 8);
        }
    }
}

test "where a glyph's outline crosses a band, as Skia finds it for skip-ink (1.73)" {
    // A square from (10, -20) to (30, 60) in the font's units, y up: at
    // a scale of a half, 5 to 15 pixels across, 30 above the baseline to
    // 10 below it.
    const verbs = [_]u8{ vector.SEG_MOVE, vector.SEG_LINE, vector.SEG_LINE, vector.SEG_LINE, vector.SEG_CLOSE };
    const points = [_]vector.Point{ .{ .x = 10, .y = -20 }, .{ .x = 30, .y = -20 }, .{ .x = 30, .y = 60 }, .{ .x = 10, .y = 60 } };
    const span = seam.Fonts.interceptOf(&verbs, &points, 0.5, 100, 0, 2, 4).?;
    try testing.expectEqual([2]f32{ 105, 115 }, span);
    // A band below the glyph: none.
    try testing.expect(seam.Fonts.interceptOf(&verbs, &points, 0.5, 100, 0, 11, 12) == null);
    // A band of no height its edge alone crosses.
    try testing.expectEqual([2]f32{ 105, 115 }, seam.Fonts.interceptOf(&verbs, &points, 0.5, 100, 0, 3, 3).?);
    // A quadratic bowl dipping to 10 below the baseline at x 20 units.
    const bowl_verbs = [_]u8{ vector.SEG_MOVE, vector.SEG_QUAD, vector.SEG_CLOSE };
    const bowl = [_]vector.Point{ .{ .x = 0, .y = 0 }, .{ .x = 20, .y = -40 }, .{ .x = 40, .y = 0 } };
    const dip = seam.Fonts.interceptOf(&bowl_verbs, &bowl, 0.5, 0, 0, 5, 6).?;
    try testing.expect(dip[0] > 0 and dip[0] < 10 and dip[1] > 10 and dip[1] < 20);
}

test "what a state draws otherwise kept where a transition it starts draws its first frame (1.73)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<style>body { margin: 0 } #a { color: black } #p:hover #a { color: red }
        \\#b { color: black; transition: color 1s } #p:hover #b { color: blue }</style>
        \\<div id=p style="font-size: 20px"><span id=a>A</span>XX<span id=b>B</span></div>
    , true);
    defer laid.deinit();
    _ = try laid.page.setState(try laid.node("p"), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER);
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
    // `#a` from x 0, `#b` from 30: the first frame draws `#b` as it was,
    // but `#a` is drawn red.
    switch (laid.page.changed) {
        .part => |part| try testing.expect(part[0] <= 0),
        .all => {},
        .nothing => return error.TestExpectedEqual,
    }
}
