// SPDX-License-Identifier: MPL-2.0
//! html.library 1.79: what shows of a cut-off picture or a background
//! one copy covers drawn alone, as Chrome 159 draws it (`paint.partOf`,
//! with the area it is drawn in); `url()`s of another SVG file (`external.zig`,
//! `svg_clip.zig`).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const tree = @import("../tree.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const fx = @import("../page/fx.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

test "partOf: a part drawn once reaches out to the whole pixels it touches, its copy grown with it; one repeated is rounded" {
    // Of a 4 pixel wide picture drawn 160 pixels wide, the part from
    // 1.975 to 4 (Chrome 159's `-79px`): from pixel 1, the copy 39
    // pixels further left.
    const tile = paint.Tile{ .x = 0, .y = 0, .width = 81 * unit, .height = 20 * unit };
    const part = paint.partOf(tile, .{ 1.975 / 4.0, 0, 1, 0.5 }, 4, 4, .{ 0, 0, 81 * unit, 20 * unit }).?;
    try testing.expectEqual([4]i32{ 1, 0, 4, 2 }, part.from);
    try testing.expectEqual(@as(i32, -39 * unit), part.tile.x);
    try testing.expectEqual(@as(i32, 120 * unit), part.tile.width);
    try testing.expectEqual(@as(i32, 0), part.tile.y);
    try testing.expectEqual(@as(i32, 20 * unit), part.tile.height);
    // From 2 exactly (`-80px`): pixel 2, nothing of pixel 1.
    const two = paint.partOf(.{ .width = 80 * unit, .height = 20 * unit }, .{ 0.5, 0, 1, 0.5 }, 4, 4, .{ 0, 0, 80 * unit, 20 * unit }).?;
    try testing.expectEqual([4]i32{ 2, 0, 4, 2 }, two.from);
    try testing.expectEqual(@as(i32, 0), two.tile.x);
    // The whole picture: as it is.
    const all = paint.partOf(.{ .x = 5, .width = 64, .height = 64 }, .{ 0, 0, 1, 1 }, 3, 3, .{ 5, 0, 64, 64 }).?;
    try testing.expectEqual([4]i32{ 0, 0, 3, 3 }, all.from);
    try testing.expectEqual(@as(i32, 5), all.tile.x);
    // Repeated (a border-image's slice): rounded, the copies kept.
    const repeated = paint.partOf(.{ .width = 64, .height = 64, .step_x = 64 }, .{ 0.3, 0, 0.7, 1 }, 10, 10, .{ 0, 0, 640, 64 }).?;
    try testing.expectEqual([4]i32{ 3, 0, 7, 10 }, repeated.from);
    try testing.expectEqual(@as(i32, 64), repeated.tile.width);
    // Nothing left.
    try testing.expect(paint.partOf(.{ .width = 64, .height = 64 }, .{ 0.5, 0, 0.5, 1 }, 4, 4, .{ 0, 0, 64, 64 }) == null);
}

test "partOf: of the one copy that covers an item's area, what shows; repeated copies two of which show, and a copy all of which shows, as they are" {
    const whole = [4]f32{ 0, 0, 1, 1 };
    // No repeat, a 4 pixel picture as 160 at -80 in a box 200 by 20: its
    // right half, from pixel 2, onto the box's first 80 pixels.
    const tile = paint.Tile{ .x = -80 * unit, .y = 0, .width = 160 * unit, .height = 160 * unit };
    const half = paint.partOf(tile, whole, 4, 4, .{ 0, 0, 200 * unit, 20 * unit }).?;
    try testing.expectEqual([4]i32{ 2, 0, 4, 1 }, half.from);
    try testing.expectEqual(paint.Tile{ .x = 0, .y = 0, .width = 80 * unit, .height = 40 * unit }, half.tile);
    // At -79: from pixel 1, which it shows a sliver of.
    const sliver = paint.partOf(.{ .x = -79 * unit, .y = 0, .width = 160 * unit, .height = 160 * unit }, whole, 4, 4, .{ 0, 0, 200 * unit, 160 * unit }).?;
    try testing.expectEqual([4]i32{ 1, 0, 4, 4 }, sliver.from);
    try testing.expectEqual(@as(i32, -39 * unit), sliver.tile.x);
    // Repeated across, the area within one copy: that copy's part.
    const one = paint.partOf(.{ .x = -40 * unit, .y = 0, .width = 80 * unit, .height = 80 * unit, .step_x = 80 * unit }, whole, 8, 8, .{ 10 * unit, 0, 20 * unit, 80 * unit }).?;
    try testing.expectEqual([4]i32{ 5, 0, 7, 8 }, one.from);
    try testing.expectEqual(@as(i32, 10 * unit), one.tile.x);
    try testing.expectEqual(@as(i32, 0), one.tile.step_x);
    // Two copies showing: the copies as they are.
    const two = paint.partOf(.{ .x = 0, .y = 0, .width = 80 * unit, .height = 80 * unit, .step_x = 80 * unit }, whole, 8, 8, .{ 0, 0, 200 * unit, 80 * unit }).?;
    try testing.expectEqual([4]i32{ 0, 0, 8, 8 }, two.from);
    try testing.expectEqual(@as(i32, 80 * unit), two.tile.step_x);
    // All of it showing: as it is.
    const all = paint.partOf(tile, whole, 4, 4, .{ -100 * unit, 0, 400 * unit, 400 * unit }).?;
    try testing.expectEqual(tile, all.tile);
}

/// A page's fetches from a table of files.
const Files = struct {
    const File = struct { address: []const u8, bytes: []const u8 };
    files: []const File,
    fetched: u32 = 0,

    fn fetch(context: *anyopaque, address: []const u8, base: ?[]const u8) ?[]const u8 {
        _ = base;
        const f: *Files = @ptrCast(@alignCast(context));
        for (f.files) |file| if (std.mem.eql(u8, file.address, address)) {
            f.fetched += 1;
            return file.bytes;
        };
        return null;
    }

    fn release(context: *anyopaque, bytes: []const u8) void {
        _ = context;
        _ = bytes;
    }

    fn resolve(context: *anyopaque, address: []const u8, base: ?[]const u8, into: []u8) ?[:0]const u8 {
        _ = context;
        _ = base;
        if (address.len + 1 > into.len) return null;
        @memcpy(into[0..address.len], address);
        into[address.len] = 0;
        return into[0..address.len :0];
    }
};

fn clipShapes(html: []const u8, files: *Files, out: []fx.ClipShape) !usize {
    var styler = page_tests.HostStyler{};
    var fixed = seam.Fixed{};
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .fetch = .{ .context = files, .fetch = Files.fetch, .release = Files.release, .resolve = Files.resolve },
    });
    defer page.destroy();
    try page.layOut(800, 600);
    var n: usize = 0;
    for (page.fx.effects.items()) |e| switch (e) {
        .group => |g| if (g.clip_path) |c| {
            if (c.kind != .path or n == out.len) continue;
            out[n] = c;
            n += 1;
        },
        else => {},
    };
    return n;
}

test "clip-path: url() of another SVG file's clipPath (1.79): fetched once and its shapes clip, as Chrome 159 clips; a missing one or another origin's clips nothing away" {
    var files = Files{ .files = &.{
        .{ .address = "clips.svg", .bytes = "<svg xmlns='http://www.w3.org/2000/svg'><clipPath id='c'><rect x='10' y='10' width='50' height='50'/><circle cx='80' cy='80' r='10' transform='translate(5 0)'/></clipPath></svg>" },
    } };
    var seen: [4]fx.ClipShape = undefined;
    const n = try clipShapes(
        \\<div style="width: 100px; height: 100px; background: blue; clip-path: url(clips.svg#c)"></div>
        \\<div style="width: 100px; height: 100px; background: blue; clip-path: url(clips.svg#c)"></div>
    , &files, &seen);
    try testing.expectEqual(@as(usize, 2), n);
    // Two shapes, the second moved: as parts of one path.
    try testing.expectEqual(@as(u32, 2), seen[0].parts[1]);
    try testing.expectEqual(@as(u32, 1), files.fetched);

    var none = Files{ .files = &.{} };
    try testing.expectEqual(@as(usize, 0), try clipShapes(
        \\<div style="width: 100px; height: 100px; background: blue; clip-path: url(missing.svg#c)"></div>
    , &none, &seen));
    try testing.expectEqual(@as(usize, 0), try clipShapes(
        \\<div style="width: 100px; height: 100px; background: blue; clip-path: url(http://elsewhere.example/clips.svg#c)"></div>
    , &files, &seen));
}
