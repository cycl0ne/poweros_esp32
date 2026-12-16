// SPDX-License-Identifier: MIT
//! svg.datatype 1.24's review: `text-spacing-trim` in a `text` beside
//! what else sets its characters, as Chrome 159 sets them - Noto Sans
//! CJK JP at 20 pixels: a chunk anchored in its middle and at its end
//! set from its width with the halves dropped, `letter-spacing` added
//! after each, a `dx` moving a bracket that drops its half, a bracket
//! of another size halved at that size, closing brackets and dots in a
//! row, `space-first`; down a column a text set sideways, a dot before
//! a closing bracket, a chunk's first bracket kept whole.

const std = @import("std");
const sdk = @import("sdk");
const test_options = @import("test_options");
const Pen = sdk.graphics.Pen;
const svg_tests = @import("svg.zig");
const testing = std.testing;

const Rig = svg_tests.Rig;
const Sources = svg_tests.Sources;

const width = 260;
const height = 260;

/// The fonts' file, read; `error.SkipZigTest` where they are not
/// fetched.
fn readFont() ![]u8 {
    if (test_options.fonts_dir.len == 0) return error.SkipZigTest;
    var path_buffer: [1024]u8 = undefined;
    const path = try std.fmt.bufPrint(&path_buffer, "{s}/noto/NotoSansCJK-Regular.ttc", .{test_options.fonts_dir});
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(64 << 20)) catch |err| switch (err) {
        error.FileNotFound => return error.SkipZigTest,
        else => return err,
    };
}

/// Where the ink of what `svg` draws starts: its leftmost column
/// (`down` false) or its top row, of a pixel more than half covered.
fn inkStart(rig: Rig, sources: *Sources, svg: []const u8, pens: []Pen, down: bool) !u32 {
    try rig.drawWith(sources, svg, width, height, pens);
    var best: u32 = std.math.maxInt(u32);
    for (0..height) |y| for (0..width) |x| {
        if (pens[y * width + x] >> 24 < 0x80) continue;
        best = @min(best, @as(u32, @intCast(if (down) y else x)));
    };
    return best;
}

test "text-spacing-trim in a text beside anchors, spacing, shifts and sizes, as Chrome 159 sets it (1.24's review)" {
    const font = try readFont();
    defer testing.allocator.free(font);
    const rig = try Rig.open();
    defer rig.close() catch {};
    var sources: Sources = .{ .library = undefined, .tb = undefined };
    try sources.open();
    defer sources.close();
    // Noto Sans CJK JP for "sans.font", in place of the test font.
    sources.tb.CloseOutline(sources.face.outline);
    sources.face.outline = sources.tb.OpenOutline(font.ptr, @intCast(font.len), null) orelse return error.NotRead;
    const pens = try testing.allocator.alloc(Pen, width * height);
    defer testing.allocator.free(pens);

    const head =
        \\<svg xmlns="http://www.w3.org/2000/svg" width="260" height="260" lang="ja"><text font-family="sans-serif" font-size="20" fill="none"
    ;
    const Case = struct { svg: []const u8, at: u32 };
    // The ink of a 国 at 0; each case's blue 国 where Chrome 159 puts
    // it, less the 10 its text was moved by there.
    const alone = try inkStart(rig, &sources, head ++ " x=\"0\" y=\"30\"><tspan fill=\"#00f\">国</tspan></text></svg>", pens, false);
    const cases = [_]Case{
        // `国）。国（（国`, 120 wide with its halves dropped: anchored in
        // its middle at 130 it starts at 70; at its end at 250, at 130.
        .{ .svg = " x=\"130\" y=\"30\" text-anchor=\"middle\">国）。国（（<tspan fill=\"#00f\">国</tspan>", .at = 170 },
        .{ .svg = " x=\"250\" y=\"30\" text-anchor=\"end\">国）。国（（<tspan fill=\"#00f\">国</tspan>", .at = 230 },
        // Five more after each of the six before it.
        .{ .svg = " x=\"0\" y=\"30\" letter-spacing=\"5\">国）。国（（<tspan fill=\"#00f\">国</tspan>", .at = 130 },
        // The `（` after the `）` drops its half, moved on 10.
        .{ .svg = " x=\"0\" y=\"30\">国）<tspan dx=\"10\">（</tspan><tspan fill=\"#00f\">国</tspan>", .at = 60 },
        // A `（` at 30 pixels, 15 wide.
        .{ .svg = " x=\"0\" y=\"30\">国）<tspan font-size=\"30\">（</tspan><tspan fill=\"#00f\">国</tspan>", .at = 55 },
        // `）、。」（`: the first three halved, 80 in all.
        .{ .svg = " x=\"0\" y=\"30\">国）、。」（<tspan fill=\"#00f\">国</tspan>", .at = 80 },
        // `space-first`: the first `（` whole, the second after `）`
        // halved - 70.
        .{ .svg = " x=\"0\" y=\"30\" style=\"text-spacing-trim: space-first\">（国）（<tspan fill=\"#00f\">国</tspan>", .at = 70 },
    };
    for (cases) |case| {
        var room: [512]u8 = undefined;
        const svg = try std.fmt.bufPrint(&room, "{s}{s}</text></svg>", .{ head, case.svg });
        const got = try inkStart(rig, &sources, svg, pens, false);
        if (got != alone + case.at) std.debug.print("{s}: ink from {d}, want {d}\n", .{ case.svg, got, alone + case.at });
        try testing.expectEqual(alone + case.at, got);
    }
    // Down a column: set sideways, the same 100; `国、」` the `、`
    // halved, 50; a `「` that starts a chunk at 200 whole after the
    // `」` - the 国 after it at 220.
    const column = head ++ " x=\"100\" y=\"0\" style=\"writing-mode: vertical-rl";
    const top = try inkStart(rig, &sources, column ++ "\"><tspan fill=\"#00f\">国</tspan></text></svg>", pens, true);
    const down = [_]Case{
        .{ .svg = "; text-orientation: sideways\">国）。国（（<tspan fill=\"#00f\">国</tspan>", .at = 100 },
        .{ .svg = "\">国、」<tspan fill=\"#00f\">国</tspan>", .at = 50 },
        .{ .svg = "\">国」<tspan y=\"200\">「</tspan><tspan fill=\"#00f\">国</tspan>", .at = 220 },
    };
    for (down) |case| {
        var room: [512]u8 = undefined;
        const svg = try std.fmt.bufPrint(&room, "{s}{s}</text></svg>", .{ column, case.svg });
        const got = try inkStart(rig, &sources, svg, pens, true);
        if (got != top + case.at) std.debug.print("{s}: ink from {d}, want {d}\n", .{ case.svg, got, top + case.at });
        try testing.expectEqual(top + case.at, got);
    }
}
