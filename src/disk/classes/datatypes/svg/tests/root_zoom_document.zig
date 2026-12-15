// SPDX-License-Identifier: MIT
//! svg.datatype 1.22: a file shown by itself, its root zoomed, as large
//! as Chrome 159 shows it - its own width and height that many times,
//! what it draws scaled with them -, as a page's picture the size it
//! was (`zoom_text.zig`).

const std = @import("std");
const sdk = @import("sdk");
const Pen = sdk.graphics.Pen;
const vector = sdk.vector;
const utility = sdk.utility;
const svg_tests = @import("svg.zig");
const document = @import("../document.zig");
const drawing = @import("../draw.zig");
const testing = std.testing;

const Rig = svg_tests.Rig;

/// `text` sized as svg.datatype sizes a file shown by itself, and drawn
/// so into `pens`, which it allocates: the size.
fn shown(rig: Rig, text: []const u8, pens: *[]Pen) ![2]u32 {
    const copy = try testing.allocator.dupe(u8, text);
    defer testing.allocator.free(copy);
    const counts = document.count(copy) orelse return error.NotSvg;
    const bytes = document.bytesFor(counts);
    const block = try testing.allocator.alignedAlloc(u8, .@"8", @max(bytes, 8));
    defer testing.allocator.free(block);
    const doc = document.build(copy, counts, block[0..bytes], document.host_sorter);
    const work = try testing.allocator.create(drawing.Work);
    defer testing.allocator.destroy(work);
    var without = drawing.Without{};
    const size = drawing.intrinsic(&doc);
    var full = drawing.fullSize(size);
    const media = drawing.styles.Media{ .width = @floatFromInt(full[0]), .height = @floatFromInt(full[1]) };
    full = drawing.zoomedSize(&doc, full, drawing.rootZoomOf(&without, rig.cb, &doc, work, media));
    pens.* = try testing.allocator.alloc(Pen, full[0] * full[1]);
    @memset(pens.*, 0);
    const tags = [_]utility.TagItem{
        .{ .tag = vector.VCA_Width, .data = full[0] },
        .{ .tag = vector.VCA_Height, .data = full[1] },
        .{ .tag = vector.VCA_Pens, .data = @intFromPtr(pens.ptr) },
        .{},
    };
    const canvas = rig.vb.CreateCanvasTagList(&tags) orelse return error.NoCanvas;
    defer rig.vb.DisposeCanvas(canvas);
    drawing.draw(rig.vb, &without, rig.cb, &doc, canvas, full, rig.path, work, drawing.baseMatrix(size, full[0], full[1]), size.viewport, media);
    return full;
}

test "a file shown by itself, its root zoomed, twice as large where its width and height are its own, by a style sheet too" {
    const rig = try Rig.open();
    defer rig.close() catch {};
    var pens: []Pen = &.{};
    // 100 by 50 zoomed 2: 200 by 100, the rect from 20 to 60.
    var size = try shown(rig,
        \\<svg xmlns="http://www.w3.org/2000/svg" width="100" height="50" style="zoom: 2"><rect x="10" y="10" width="20" height="20" fill="#00f"/></svg>
    , &pens);
    try testing.expectEqual([2]u32{ 200, 100 }, size);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[30 * 200 + 30]);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[58 * 200 + 58]);
    try testing.expectEqual(@as(Pen, 0), pens[62 * 200 + 62]);
    testing.allocator.free(pens);
    // A viewBox fitted into the box zoomed; a zoom of a sheet's.
    size = try shown(rig,
        \\<svg xmlns="http://www.w3.org/2000/svg" width="100" height="50" viewBox="0 0 50 25" style="zoom: 2"><rect x="5" y="5" width="10" height="10" fill="#00f"/></svg>
    , &pens);
    try testing.expectEqual([2]u32{ 200, 100 }, size);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[30 * 200 + 30]);
    try testing.expectEqual(@as(Pen, 0), pens[62 * 200 + 62]);
    testing.allocator.free(pens);
    size = try shown(rig,
        \\<svg xmlns="http://www.w3.org/2000/svg" width="100" height="50"><style>svg { zoom: 3 }</style><rect x="10" y="10" width="20" height="20" fill="#00f"/></svg>
    , &pens);
    try testing.expectEqual([2]u32{ 300, 150 }, size);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[88 * 300 + 88]);
    testing.allocator.free(pens);
    // No zoom: as it was.
    size = try shown(rig,
        \\<svg xmlns="http://www.w3.org/2000/svg" width="100" height="50"><rect width="10" height="10" fill="#00f"/></svg>
    , &pens);
    try testing.expectEqual([2]u32{ 100, 50 }, size);
    testing.allocator.free(pens);
}
