// SPDX-License-Identifier: MIT
//! svg.datatype 1.24: `text-spacing-trim` in a `text`, as Chrome 159
//! sets it - Noto Sans CJK JP, a font of `halt` and `vhal`, at 20
//! pixels: a fullwidth bracket or dot beside another drawn half as
//! wide, across and down a column; a chunk's edges and `space-all`
//! keeping them whole; an opening bracket at the text's start dropped
//! for `trim-start` alone.

const std = @import("std");
const sdk = @import("sdk");
const test_options = @import("test_options");
const Pen = sdk.graphics.Pen;
const svg_tests = @import("svg.zig");
const testing = std.testing;

const Rig = svg_tests.Rig;
const Sources = svg_tests.Sources;

test {
    _ = @import("../trim.zig");
}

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

test "text-spacing-trim in a text as Chrome 159 sets it (1.24): pairs across and down, a chunk's edges, trim-start, space-all" {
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
    const Case = struct { svg: []const u8, at: u32, down: bool = false };
    // The ink of a 国 at 0, and of one after the text before it: where
    // Chrome 159 puts it, less the 10 its text is moved by.
    const alone = try inkStart(rig, &sources, head ++ " x=\"0\" y=\"30\"><tspan fill=\"#00f\">国</tspan></text></svg>", pens, false);
    const cases = [_]Case{
        // `国）。国（（国`: the `）` before the `。` and the second `（`
        // half as wide, 120 in all.
        .{ .svg = " x=\"0\" y=\"30\">国）。国（（<tspan fill=\"#00f\">国</tspan>", .at = 100 },
        // Their spans' edges passed over.
        .{ .svg = " x=\"0\" y=\"30\">国）<tspan>。</tspan>国<tspan>（</tspan>（<tspan fill=\"#00f\">国</tspan>", .at = 100 },
        // Each character at a place of its own: none of the first five
        // dropped, the sixth after the fifth.
        .{ .svg = " x=\"0 40 80 120 160\" y=\"30\">国）。国（（<tspan fill=\"#00f\">国</tspan>", .at = 190 },
        // `trim-start`: the text's first `（` dropped, not one that
        // starts a chunk, nor one after a space.
        .{ .svg = " x=\"0\" y=\"30\" style=\"text-spacing-trim: trim-start\">（<tspan fill=\"#00f\">国</tspan>", .at = 10 },
        .{ .svg = " x=\"0\" y=\"30\" style=\"text-spacing-trim: trim-start\">国）<tspan x=\"200\">（</tspan><tspan fill=\"#00f\">国</tspan>", .at = 220 },
        // `normal` and `space-first` keep the text's first.
        .{ .svg = " x=\"0\" y=\"30\">（<tspan fill=\"#00f\">国</tspan>", .at = 20 },
        .{ .svg = " x=\"0\" y=\"30\" style=\"text-spacing-trim: space-first\">（<tspan fill=\"#00f\">国</tspan>", .at = 20 },
        // `space-all` on the span the second `（` is in keeps it.
        .{ .svg = " x=\"0\" y=\"30\">国）。国<tspan style=\"text-spacing-trim: space-all\">（（</tspan><tspan fill=\"#00f\">国</tspan>", .at = 110 },
        // `、「` and `」。` and `・「`: the brackets dropped, 210 in all.
        .{ .svg = " x=\"0\" y=\"30\">国、「国」。国：国・「<tspan fill=\"#00f\">国</tspan>", .at = 190 },
    };
    for (cases) |case| {
        var room: [512]u8 = undefined;
        const svg = try std.fmt.bufPrint(&room, "{s}{s}</text></svg>", .{ head, case.svg });
        const got = try inkStart(rig, &sources, svg, pens, false);
        if (got != alone + case.at) std.debug.print("{s}: ink from {d}, want {d}\n", .{ case.svg, got, alone + case.at });
        try testing.expectEqual(alone + case.at, got);
    }
    // Down a column, `vertical-rl`: the same 100 to the last 国, and
    // for `trim-start` the first `（` dropped, the `「` after the `、`
    // too - 60 to the 国 after them.
    const column = head ++ " x=\"100\" y=\"0\" style=\"writing-mode: vertical-rl";
    const top = try inkStart(rig, &sources, column ++ "\"><tspan fill=\"#00f\">国</tspan></text></svg>", pens, true);
    const down = [_]Case{
        .{ .svg = "\">国）。国（（<tspan fill=\"#00f\">国</tspan>", .at = 100, .down = true },
        .{ .svg = "; text-spacing-trim: trim-start\">（国、「<tspan fill=\"#00f\">国</tspan>", .at = 60, .down = true },
    };
    for (down) |case| {
        var room: [512]u8 = undefined;
        const svg = try std.fmt.bufPrint(&room, "{s}{s}</text></svg>", .{ column, case.svg });
        const got = try inkStart(rig, &sources, svg, pens, true);
        if (got != top + case.at) std.debug.print("{s}: ink from {d}, want {d}\n", .{ case.svg, got, top + case.at });
        try testing.expectEqual(top + case.at, got);
    }
}
