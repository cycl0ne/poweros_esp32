// SPDX-License-Identifier: MIT
//! Host tests of vector.library: the library made from its ROM tag on the
//! ROM's exec, every call made through its jump table, and the pens it
//! drew checked. The drawing itself is tested in its module (draw/).

const std = @import("std");
const builtin = @import("builtin");
const sdk = @import("sdk");
const vector = sdk.vector;
const utility = sdk.utility;
const Pen = sdk.graphics.Pen;
const host = @import("host_rom");
const kexec = host.exec;
const vector_init = @import("../vector_init.zig");

const testing = std.testing;
const VectorBase = sdk.interface.vector.VectorBase;

test {
    _ = @import("../vector_lvo.zig");
}

/// The library made and opened; given back by `close`.
const Rig = struct {
    library: *sdk.exec.Library,
    vb: *VectorBase,

    fn open() !Rig {
        try kexec.setUp();
        const sys = kexec.SysBase.iface();
        const made = kexec.InitResident(kexec.SysBase, &vector_init.vector_library_tag, null) orelse return error.NoLibrary;
        const vb: *VectorBase = @ptrCast(sys.OpenLibrary(vector.VECTORNAME, vector.VECTOR_VERSION) orelse return error.NoBase);
        return .{ .library = @ptrCast(@alignCast(made)), .vb = vb };
    }

    fn close(rig: Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.vb.lib());
        _ = sys.RemLibrary(rig.library);
        try kexec.expectNoLeaks();
        kexec.deinit();
    }
};

test "a triangle filled and a line stroked through the jump table, onto the caller's pens" {
    const rig = try Rig.open();
    const vb = rig.vb;
    var pens: [16 * 16]Pen = @splat(0);
    const tags = [_]utility.TagItem{
        .{ .tag = vector.VCA_Width, .data = 16 },
        .{ .tag = vector.VCA_Height, .data = 16 },
        .{ .tag = vector.VCA_Pens, .data = @intFromPtr(&pens) },
        .{},
    };
    const canvas = vb.CreateCanvasTagList(&tags) orelse return error.NoCanvas;
    const path = vb.CreatePath() orelse return error.NoPath;

    // A triangle in quarter pixels: ten pixels along each side.
    vb.MoveTo(path, 0, 0);
    vb.LineTo(path, 40, 0);
    vb.LineTo(path, 0, 40);
    vb.ClosePath(path);
    const quarter = vector.Matrix.scale(0.25, 0.25);
    const red = vector.Paint{ .colour = .{ .r = 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, path, &quarter, &red, vector.RULE_NONZERO));
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[1 * 16 + 1]);
    try testing.expectEqual(@as(Pen, 0), pens[14 * 16 + 14]);
    // On the diagonal, half covered: some red, not all of it.
    const edge = pens[5 * 16 + 4];
    try testing.expect(edge >> 24 != 0 and edge >> 24 != 0xFF);

    // A curve and a line stroked in white, two pixels wide, with round caps.
    vb.ClearPath(path);
    vb.MoveTo(path, 2, 14);
    vb.QuadTo(path, 8, 8, 14, 14);
    vb.CubicTo(path, 14, 15, 15, 15, 15, 15);
    const white = vector.Paint{ .colour = .{ .r = 1, .g = 1, .b = 1 } };
    const line = vector.Stroke{ .width = 2, .cap = vector.CAP_ROUND };
    try testing.expectEqual(vector.VECTOR_OK, vb.StrokePath(canvas, path, null, &white, &line));
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[11 * 16 + 8]);

    // Without pens nothing is drawn.
    vb.SetCanvasPens(canvas, null, 0);
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, path, null, &red, vector.RULE_NONZERO));
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[11 * 16 + 8]);

    vb.DisposePath(path);
    vb.DisposeCanvas(canvas);
    vb.DisposePath(null);
    vb.DisposeCanvas(null);
    try rig.close();
}

test "a canvas's tags: followed through TAG_MORE and TAG_SKIP, and none without a size" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expect(vb.CreateCanvasTagList(null) == null);
    const no_height = [_]utility.TagItem{ .{ .tag = vector.VCA_Width, .data = 4 }, .{} };
    try testing.expect(vb.CreateCanvasTagList(&no_height) == null);

    var pens: [4 * 3]Pen = @splat(0);
    const rest = [_]utility.TagItem{
        .{ .tag = vector.VCA_Height, .data = 3 },
        .{ .tag = vector.VCA_Pens, .data = @intFromPtr(&pens) },
        .{},
    };
    const tags = [_]utility.TagItem{
        .{ .tag = vector.VCA_Width, .data = 4 },
        .{ .tag = utility.TAG_SKIP, .data = 1 },
        .{ .tag = vector.VCA_Width, .data = 4000 },
        .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{ .tag = utility.TAG_MORE, .data = @intFromPtr(&rest) },
    };
    const canvas = vb.CreateCanvasTagList(&tags) orelse return error.NoCanvas;
    const path = vb.CreatePath() orelse return error.NoPath;
    vb.MoveTo(path, 0, 0);
    vb.LineTo(path, 4, 0);
    vb.LineTo(path, 4, 3);
    vb.LineTo(path, 0, 3);
    const blue = vector.Paint{ .colour = .{ .b = 1 } };
    _ = vb.FillPath(canvas, path, null, &blue, vector.RULE_NONZERO);
    for (pens) |pen| try testing.expectEqual(@as(Pen, 0xFF0000FF), pen);
    vb.DisposePath(path);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

// --- since 1.1 ---------------------------------------------------------------------

fn canvasOver(vb: *VectorBase, pens: []Pen, width: u32, height: u32) !*vector.Canvas {
    const tags = [_]utility.TagItem{
        .{ .tag = vector.VCA_Width, .data = width },
        .{ .tag = vector.VCA_Height, .data = height },
        .{ .tag = vector.VCA_Pens, .data = @intFromPtr(pens.ptr) },
        .{},
    };
    return vb.CreateCanvasTagList(&tags) orelse error.NoCanvas;
}

test "revision 1: arcs, rectangles, ellipses and path data, measured by their bounds" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expect(rig.library.revision >= 1);
    const path = vb.CreatePath() orelse return error.NoPath;
    var box: vector.Rect = undefined;
    try testing.expect(!vb.PathBounds(path, null, &box));

    vb.MoveTo(path, 0, 10);
    vb.ArcTo(path, 10, 10, 0, vector.ARC_SWEEP, 20, 10);
    try testing.expect(vb.PathBounds(path, null, &box));
    try testing.expectApproxEqAbs(@as(f32, 0), box.y, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 20), box.width, 0.01);

    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = 1, .y = 2, .width = 30, .height = 20 }, 5, 5);
    vb.AddEllipse(path, 50, 10, 5, 8);
    const twice = vector.Matrix.scale(2, 2);
    try testing.expect(vb.PathBounds(path, &twice, &box));
    try testing.expectApproxEqAbs(@as(f32, 2), box.x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 4), box.y, 0.01);
    // The ellipse's right, 55, twice.
    try testing.expectApproxEqAbs(@as(f32, 110), box.x + box.width, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 44), box.y + box.height, 0.01);

    vb.ClearPath(path);
    const d = "M10 10h20v-5a5 5 0 0 1 5 5 z m0 0 L 1 1 x";
    try testing.expectEqual(vector.VECTORERR_SYNTAX, vb.AddPathData(path, d, d.len));
    try testing.expect(vb.PathBounds(path, null, &box));
    try testing.expectApproxEqAbs(@as(f32, 1), box.x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 35), box.x + box.width, 0.01);
    vb.DisposePath(path);
    try rig.close();
}

test "a radial gradient filled and a dashed stroke drawn through the jump table" {
    const rig = try Rig.open();
    const vb = rig.vb;
    var pens: [20 * 20]Pen = @splat(0);
    const canvas = try canvasOver(vb, &pens, 20, 20);
    const path = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(path, &.{ .width = 20, .height = 20 }, 0, 0);
    const stops = [_]vector.Stop{
        .{ .offset = 0, .colour = .{ .r = 1, .g = 1, .b = 1 } },
        .{ .offset = 1, .colour = .{ .a = 1 } },
    };
    const glow = vector.Paint{ .kind = vector.PAINT_RADIAL, .stops = &stops, .stop_count = 2, .cx = 10, .cy = 10, .r = 10, .fx = 10, .fy = 10 };
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, path, null, &glow, vector.RULE_NONZERO));
    // White at the middle, black at the corners, between half way.
    try testing.expect(pens[10 * 20 + 10] & 0xFF > 0xE0);
    try testing.expectEqual(@as(Pen, 0xFF000000), pens[0]);
    const half = pens[10 * 20 + 15] & 0xFF;
    try testing.expect(half > 0x60 and half < 0xA0);

    @memset(&pens, 0);
    vb.ClearPath(path);
    const d = "M0 10 H20";
    _ = vb.AddPathData(path, d, d.len);
    const dashes = [_]f32{ 3, 2 };
    const line = vector.Stroke{ .width = 2, .dashes = &dashes, .dash_count = 2, .dash_offset = 1 };
    const white = vector.Paint{ .colour = .{ .r = 1, .g = 1, .b = 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.StrokePath(canvas, path, null, &white, &line));
    // From 1 in: 0-2 on, 2-4 off, 4-7 on, 7-9 off.
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[10 * 20 + 1]);
    try testing.expectEqual(@as(Pen, 0), pens[10 * 20 + 3]);
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[10 * 20 + 5]);
    try testing.expectEqual(@as(Pen, 0), pens[10 * 20 + 8]);
    vb.DisposePath(path);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

test "shapes on a layer overlap once at its opacity, and one left pushed goes with the canvas" {
    const rig = try Rig.open();
    const vb = rig.vb;
    var pens: [10 * 10]Pen = @splat(0);
    const canvas = try canvasOver(vb, &pens, 10, 10);
    const a = vb.CreatePath() orelse return error.NoPath;
    const b = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(a, &.{ .width = 6, .height = 6 }, 0, 0);
    vb.AddRect(b, &.{ .x = 4, .y = 4, .width = 6, .height = 6 }, 0, 0);
    const blue = vector.Paint{ .colour = .{ .b = 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.PushLayer(canvas, 0.5));
    _ = vb.FillPath(canvas, a, null, &blue, vector.RULE_NONZERO);
    _ = vb.FillPath(canvas, b, null, &blue, vector.RULE_NONZERO);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 10 + 5]);
    vb.PopLayer(canvas);
    try testing.expectEqual(@as(Pen, 0x800000FF), pens[1 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0x800000FF), pens[5 * 10 + 5]);
    vb.PopLayer(canvas);
    _ = vb.PushLayer(canvas, 1);
    vb.DisposePath(a);
    vb.DisposePath(b);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

// --- since 1.2 ---------------------------------------------------------------------

test "revision 2: a path handed over whole fills as the same path built a segment at a time" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expect(rig.library.revision >= 2);
    var whole_pens: [12 * 12]Pen = @splat(0);
    var one_pens: [12 * 12]Pen = @splat(0);
    const whole_canvas = try canvasOver(vb, &whole_pens, 12, 12);
    const one_canvas = try canvasOver(vb, &one_pens, 12, 12);
    const whole = vb.CreatePath() orelse return error.NoPath;
    const one = vb.CreatePath() orelse return error.NoPath;

    const verbs = [_]u8{ vector.SEG_MOVE, vector.SEG_LINE, vector.SEG_CUBIC, vector.SEG_QUAD, vector.SEG_CLOSE };
    const points = [_]vector.Point{
        .{ .x = 1, .y = 1 },  .{ .x = 10, .y = 1 },
        .{ .x = 12, .y = 5 }, .{ .x = 8, .y = 11 },
        .{ .x = 5, .y = 10 }, .{ .x = 0, .y = 9 },
        .{ .x = 2, .y = 5 },
    };
    try testing.expectEqual(vector.VECTOR_OK, vb.AddSegments(whole, &verbs, verbs.len, &points, points.len));
    vb.MoveTo(one, 1, 1);
    vb.LineTo(one, 10, 1);
    vb.CubicTo(one, 12, 5, 8, 11, 5, 10);
    vb.QuadTo(one, 0, 9, 2, 5);
    vb.ClosePath(one);
    const green = vector.Paint{ .colour = .{ .g = 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(whole_canvas, whole, null, &green, vector.RULE_NONZERO));
    _ = vb.FillPath(one_canvas, one, null, &green, vector.RULE_NONZERO);
    try testing.expectEqualSlices(Pen, &one_pens, &whole_pens);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), whole_pens[5 * 12 + 5]);

    // A quadratic curve one point short: what came before it is kept.
    vb.ClearPath(whole);
    try testing.expectEqual(vector.VECTORERR_SYNTAX, vb.AddSegments(whole, &verbs, 4, &points, 6));
    vb.ClearPath(one);
    vb.MoveTo(one, 1, 1);
    vb.LineTo(one, 10, 1);
    vb.CubicTo(one, 12, 5, 8, 11, 5, 10);
    var box: vector.Rect = undefined;
    var want: vector.Rect = undefined;
    try testing.expect(vb.PathBounds(whole, null, &box));
    try testing.expect(vb.PathBounds(one, null, &want));
    try testing.expectEqual(want, box);
    // Nothing at all.
    vb.ClearPath(whole);
    try testing.expectEqual(vector.VECTOR_OK, vb.AddSegments(whole, &verbs, 0, &points, 0));
    try testing.expect(!vb.PathBounds(whole, null, &box));

    vb.DisposePath(whole);
    vb.DisposePath(one);
    vb.DisposeCanvas(whole_canvas);
    vb.DisposeCanvas(one_canvas);
    try rig.close();
}

// --- since 1.3 ---------------------------------------------------------------------

test "revision 3: a clip and a mask through the jump table, and both left pushed go with the canvas" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expect(rig.library.revision >= 3);
    var pens: [10 * 10]Pen = @splat(0);
    const canvas = try canvasOver(vb, &pens, 10, 10);
    const all = vb.CreatePath() orelse return error.NoPath;
    const round = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(all, &.{ .width = 10, .height = 10 }, 0, 0);
    vb.AddEllipse(round, 0.5, 0.5, 0.4, 0.4);
    const twice = vector.Matrix.scale(10, 10);
    const red = vector.Paint{ .colour = .{ .r = 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.PushClip(canvas, round, &twice, vector.RULE_NONZERO));
    _ = vb.FillPath(canvas, all, null, &red, vector.RULE_NONZERO);
    vb.PopClip(canvas);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[5 * 10 + 5]);
    try testing.expectEqual(@as(Pen, 0), pens[0]);

    // Half a grey: a mask by luminance lets half through.
    @memset(&pens, 0);
    const grey = vector.Paint{ .colour = .{ .r = 0.5, .g = 0.5, .b = 0.5 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.BeginMask(canvas));
    _ = vb.FillPath(canvas, all, null, &grey, vector.RULE_NONZERO);
    try testing.expectEqual(vector.VECTOR_OK, vb.EndMask(canvas, vector.MASK_LUMINANCE));
    _ = vb.FillPath(canvas, all, null, &red, vector.RULE_NONZERO);
    vb.PopClip(canvas);
    try testing.expectEqual(@as(Pen, 0x80FF0000), pens[5 * 10 + 5]);

    _ = vb.PushClip(canvas, round, &twice, vector.RULE_NONZERO);
    _ = vb.BeginMask(canvas);
    vb.DisposePath(all);
    vb.DisposePath(round);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

// --- since 1.4 ---------------------------------------------------------------------

test "revision 4: an image painted, placed by its matrix; a layer blurred; neither without what it needs" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expect(rig.library.revision >= 4);
    var pens: [16 * 16]Pen = @splat(0);
    const canvas = try canvasOver(vb, &pens, 16, 16);
    const square = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(square, &.{ .x = 4, .y = 4, .width = 8, .height = 8 }, 0, 0);

    // Two by two pixels spread over the square: each a quarter of it.
    const image = [_]Pen{ 0xFFFF0000, 0xFF00FF00, 0xFF0000FF, 0xFFFFFFFF };
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .image = &image,
        .image_width = 2,
        .image_height = 2,
        .image_bytes_per_row = 8,
        .matrix = (vector.Matrix.translate(4, 4)).then(vector.Matrix.scale(4, 4)),
    };
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, square, null, &paint, vector.RULE_NONZERO));
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[4 * 16 + 4]);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[4 * 16 + 11]);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[11 * 16 + 4]);
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[11 * 16 + 11]);
    // Between them, a mix; outside the square, nothing.
    const between = pens[4 * 16 + 8];
    try testing.expect((between >> 16) & 0xFF > 0 and (between >> 8) & 0xFF > 0);
    try testing.expectEqual(@as(Pen, 0), pens[2 * 16 + 2]);

    // A layer blurred: the square spreads past its edge, softer inside.
    @memset(&pens, 0);
    try testing.expectEqual(vector.VECTORERR_DEPTH, vb.BlurLayer(canvas, 1, 1));
    const red = vector.Paint{ .colour = .{ .r = 1 } };
    _ = vb.PushLayer(canvas, 1);
    _ = vb.FillPath(canvas, square, null, &red, vector.RULE_NONZERO);
    try testing.expectEqual(vector.VECTOR_OK, vb.BlurLayer(canvas, 1.5, 1.5));
    vb.PopLayer(canvas);
    try testing.expect(pens[8 * 16 + 2] >> 24 > 0);
    try testing.expect(pens[4 * 16 + 4] >> 24 < 0xFF);
    // Four pixels in from the edge, a Gaussian of 1.5 leaves a little out.
    try testing.expect(pens[8 * 16 + 8] >> 24 >= 0xF0);
    try testing.expectEqual(@as(u32, 0xFF0000), pens[8 * 16 + 8] & 0xFFFFFF);
    try testing.expectEqual(@as(u32, 0xFF0000), pens[8 * 16 + 2] & 0xFFFFFF);

    vb.DisposePath(square);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

test "revision 5: a layer multiplied down, filtered, a path measured and its vertices read" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expect(rig.library.revision >= 5);
    var pens: [16 * 16]Pen = @splat(0xFFFFFF00);
    const canvas = try canvasOver(vb, &pens, 16, 16);
    const square = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(square, &.{ .x = 4, .y = 4, .width = 8, .height = 8 }, 0, 0);

    // Cyan multiplied onto yellow: green.
    const cyan = vector.Paint{ .colour = .{ .g = 1, .b = 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.PushBlendLayer(canvas, 1, vector.BLEND_MULTIPLY));
    _ = vb.FillPath(canvas, square, null, &cyan, vector.RULE_NONZERO);
    vb.PopLayer(canvas);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[8 * 16 + 8]);
    try testing.expectEqual(@as(Pen, 0xFFFFFF00), pens[1 * 16 + 1]);

    // A filter: the square moved two pixels right, in a flood's colour
    // where it was, and cut to the region.
    @memset(&pens, 0);
    const region = vector.Rect{ .x = 0, .y = 0, .width = 13, .height = 16 };
    const steps = [_]vector.FilterPrimitive{
        .{ .kind = vector.FILTER_OFFSET, .region = region, .flags = 0, .as = .{ .offset = .{ .dx = 2, .dy = 0 } } },
    };
    try testing.expectEqual(vector.VECTORERR_DEPTH, vb.FilterLayer(canvas, &steps, steps.len, &region));
    const red = vector.Paint{ .colour = .{ .r = 1 } };
    _ = vb.PushLayer(canvas, 1);
    _ = vb.FillPath(canvas, square, null, &red, vector.RULE_NONZERO);
    try testing.expectEqual(vector.VECTOR_OK, vb.FilterLayer(canvas, &steps, steps.len, &region));
    vb.PopLayer(canvas);
    try testing.expectEqual(@as(Pen, 0), pens[8 * 16 + 4]);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[8 * 16 + 6]);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[8 * 16 + 12]);
    try testing.expectEqual(@as(Pen, 0), pens[8 * 16 + 13]);

    // The square is 32 round; 10 along is the right side's middle-ish,
    // going down.
    try testing.expectApproxEqAbs(@as(f32, 32), vb.PathLength(square, null), 0.001);
    const twice = vector.Matrix.scale(2, 2);
    try testing.expectApproxEqAbs(@as(f32, 64), vb.PathLength(square, &twice), 0.001);
    var at: vector.Point = undefined;
    var angle: f32 = undefined;
    try testing.expect(vb.PathPointAt(square, null, 10, &at, &angle));
    try testing.expectEqual(vector.Point{ .x = 12, .y = 6 }, at);
    try testing.expectApproxEqAbs(@as(f32, 90), angle, 0.001);
    try testing.expect(!vb.PathPointAt(square, null, 33, &at, &angle));
    var room: [8]vector.Vertex = undefined;
    const count = vb.PathVertices(square, &room, room.len);
    try testing.expectEqual(count, vb.PathVertices(square, null, 0));
    try testing.expect(count >= 5);
    try testing.expect(room[0].flags & vector.VERTEXF_START != 0);
    try testing.expect(room[count - 1].flags & vector.VERTEXF_END != 0);

    vb.DisposePath(square);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

test "revision 6: a gradient mixed in OkLCh the longer way, a layer that starts as what is under it" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expect(rig.library.revision >= 6);
    var pens: [16 * 16]Pen = @splat(0xFFFFFFFF);
    const canvas = try canvasOver(vb, &pens, 16, 16);
    const all = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(all, &.{ .x = 0, .y = 0, .width = 16, .height = 16 }, 0, 0);

    // Red to blue across: the shorter way round in OkLCh goes through
    // magenta, the longer through green; as written, red and blue alone.
    const stops = [_]vector.Stop{ .{ .offset = 0, .colour = .{ .r = 1 } }, .{ .offset = 1, .colour = .{ .b = 1 } } };
    var paint = vector.Paint{ .kind = vector.PAINT_LINEAR, .stops = &stops, .stop_count = 2, .x1 = 0, .x2 = 16, .flags = vector.PAINTF_SPACE, .space = vector.SPACE_OKLCH };
    _ = vb.FillPath(canvas, all, null, &paint, vector.RULE_NONZERO);
    const shorter = pens[8 * 16 + 8];
    try testing.expect(shorter & 0xFF > shorter >> 8 & 0xFF and shorter >> 16 & 0xFF > shorter >> 8 & 0xFF);
    paint.hue = vector.HUE_LONGER;
    _ = vb.FillPath(canvas, all, null, &paint, vector.RULE_NONZERO);
    const longer = pens[8 * 16 + 8];
    try testing.expect(longer >> 8 & 0xFF > longer & 0xFF);
    // Without the flag the space is not read.
    paint.flags = 0;
    _ = vb.FillPath(canvas, all, null, &paint, vector.RULE_NONZERO);
    const plain = pens[8 * 16 + 8];
    try testing.expectEqual(@as(u32, 0), plain >> 8 & 0xFF);
    try testing.expect(@abs(@as(i32, @intCast(plain >> 16 & 0xFF)) + @as(i32, @intCast(plain & 0xFF)) - 255) <= 2);

    // A backdrop: the gradient under it, copied, cut by a filter to the
    // left half, put down again: nothing changes.
    const before = pens;
    try testing.expectEqual(vector.VECTOR_OK, vb.PushBackdropLayer(canvas, 1, vector.BLEND_NORMAL));
    const region = vector.Rect{ .x = 0, .y = 0, .width = 8, .height = 16 };
    const steps = [_]vector.FilterPrimitive{
        .{ .kind = vector.FILTER_OFFSET, .region = region, .flags = 0, .as = .{ .offset = .{ .dx = 0, .dy = 0 } } },
    };
    try testing.expectEqual(vector.VECTOR_OK, vb.FilterLayer(canvas, &steps, steps.len, &region));
    vb.PopLayer(canvas);
    for (0..16) |y| for (0..16) |x| try testing.expectEqual(before[y * 16 + x], pens[y * 16 + x]);

    vb.DisposePath(all);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

// --- since 1.7 ---------------------------------------------------------------------

/// Six by five pixels of every kind: colours, a half covered one, a
/// clear one.
const varied = [_]Pen{
    0xFFFF0000, 0xFF00FF00, 0xFF0000FF, 0xFFFFFFFF, 0xFF000000, 0xFF808080,
    0xFF102030, 0x80FF8000, 0xFF40C0FF, 0xFFC0C000, 0x00FFFFFF, 0xFF7F007F,
    0xFF00FFFF, 0xFFFF00FF, 0xFF3060A0, 0xFFA06030, 0xFF20E020, 0xFFE02020,
    0xFF2020E0, 0xFF909090, 0xFF606060, 0x40000000, 0xFFFFFF00, 0xFF00C080,
    0xFF8000C0, 0xFFC08000, 0xFF0080C0, 0xFF80C000, 0xFFC00080, 0xFF00FF80,
};

fn variedPaint() vector.Paint {
    return .{ .kind = vector.PAINT_IMAGE, .image = &varied, .image_width = 6, .image_height = 5, .image_bytes_per_row = 24 };
}

test "revision 7: an image placed by a projective matrix with no depth paints as the matrix does" {
    const rig = try Rig.open();
    const vb = rig.vb;
    try testing.expectEqual(@as(u16, 7), rig.library.revision);
    var flat_pens: [40 * 40]Pen = @splat(0);
    var deep_pens: [40 * 40]Pen = @splat(0);
    const flat_canvas = try canvasOver(vb, &flat_pens, 40, 40);
    const deep_canvas = try canvasOver(vb, &deep_pens, 40, 40);
    const all = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(all, &.{ .x = -10, .y = -10, .width = 60, .height = 60 }, 0, 0);
    const drawn = vector.Matrix.translate(3, 1).then(vector.Matrix.scale(1.5, 1.25));
    // Turned and enlarged (one read), turned and shrunk (reads in a
    // grid), only moved (the pixel the centre falls in), and each spread.
    const places = [_]vector.Matrix{
        vector.Matrix.translate(12, 4).then(vector.Matrix.rotate(25)).then(vector.Matrix.scale(4, 3.5)),
        vector.Matrix.translate(20, 2).then(vector.Matrix.rotate(-40)).then(vector.Matrix.scale(0.4, 0.7)),
        vector.Matrix.translate(5, 7),
    };
    for (places) |place| for ([_]u32{ vector.SPREAD_PAD, vector.SPREAD_REFLECT, vector.SPREAD_REPEAT }) |spread| for ([_]u32{ 0, vector.PAINTF_NEAREST }) |flags| {
        @memset(&flat_pens, 0xFF203040);
        @memset(&deep_pens, 0xFF203040);
        var flat = variedPaint();
        flat.matrix = place;
        flat.spread = spread;
        flat.flags = flags;
        flat.opacity = 0.75;
        // Its matrix not read under the flag.
        var deep = flat;
        deep.matrix = .{ .a = 7, .d = 0.1 };
        deep.flags = flags | vector.PAINTF_PROJECTIVE;
        deep.projective = vector.Projective.fromMatrix(place);
        try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(flat_canvas, all, &drawn, &flat, vector.RULE_NONZERO));
        try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(deep_canvas, all, &drawn, &deep, vector.RULE_NONZERO));
        try testing.expectEqualSlices(Pen, &flat_pens, &deep_pens);
        // Its every entry doubled, W 2: the same transform, and the
        // same pixels, halving being exact.
        for (&deep.projective.m) |*entry| entry.* *= 2;
        @memset(&deep_pens, 0xFF203040);
        _ = vb.FillPath(deep_canvas, all, &drawn, &deep, vector.RULE_NONZERO);
        try testing.expectEqualSlices(Pen, &flat_pens, &deep_pens);
    };
    vb.DisposePath(all);
    vb.DisposeCanvas(flat_canvas);
    vb.DisposeCanvas(deep_canvas);
    try rig.close();
}

/// CSS's `perspective(d) rotateY(degrees)` about the middle of a box
/// `width` by `height` at (left, top), as a 4x4 matrix of column vectors,
/// reduced to 3x3 for a plane at z 0: the z row and column dropped.
fn cssTurnedPlane(d: f64, degrees: f64, left: f64, top: f64, width: f64, height: f64) [9]f64 {
    const M4 = [4][4]f64;
    const identity: M4 = .{ .{ 1, 0, 0, 0 }, .{ 0, 1, 0, 0 }, .{ 0, 0, 1, 0 }, .{ 0, 0, 0, 1 } };
    var to_origin = identity;
    to_origin[0][3] = -width / 2;
    to_origin[1][3] = -height / 2;
    var back = identity;
    back[0][3] = left + width / 2;
    back[1][3] = top + height / 2;
    var perspective = identity;
    perspective[3][2] = -1 / d;
    const a = degrees * std.math.pi / 180;
    const turn: M4 = .{ .{ @cos(a), 0, @sin(a), 0 }, .{ 0, 1, 0, 0 }, .{ -@sin(a), 0, @cos(a), 0 }, .{ 0, 0, 0, 1 } };
    var m = back;
    for ([_]M4{ perspective, turn, to_origin }) |next| {
        var out: M4 = undefined;
        for (0..4) |r| for (0..4) |c| {
            var sum: f64 = 0;
            for (0..4) |k| sum += m[r][k] * next[k][c];
            out[r][c] = sum;
        };
        m = out;
    }
    return .{ m[0][0], m[0][1], m[0][3], m[1][0], m[1][1], m[1][3], m[3][0], m[3][1], m[3][3] };
}

fn invert3(m: [9]f64) [9]f64 {
    const c0 = m[4] * m[8] - m[5] * m[7];
    const c1 = m[5] * m[6] - m[3] * m[8];
    const c2 = m[3] * m[7] - m[4] * m[6];
    const k = 1 / (m[0] * c0 + m[1] * c1 + m[2] * c2);
    return .{
        c0 * k, (m[2] * m[7] - m[1] * m[8]) * k, (m[1] * m[5] - m[2] * m[4]) * k,
        c1 * k, (m[0] * m[8] - m[2] * m[6]) * k, (m[2] * m[3] - m[0] * m[5]) * k,
        c2 * k, (m[1] * m[6] - m[0] * m[7]) * k, (m[0] * m[4] - m[1] * m[3]) * k,
    };
}

/// (x, y) through `m` and divided by its W; null behind the eye.
fn seen(m: [9]f64, x: f64, y: f64) ?[2]f64 {
    const w = m[6] * x + m[7] * y + m[8];
    if (!(w > 0)) return null;
    return .{ (m[0] * x + m[1] * y + m[2]) / w, (m[3] * x + m[4] * y + m[5]) / w };
}

test "revision 7: an image turned about the y axis in perspective, as CSS turns it, read where each pixel sees it" {
    const rig = try Rig.open();
    const vb = rig.vb;
    // 80 by 60 pixels whose colours run straight across and down - read
    // between four pixels, what is read is the same line anywhere -
    // filling a box of 160 by 120 at (30, 20), two of its units a pixel,
    // turned 40 degrees under a perspective of 500.
    const iw = 80;
    const ih = 60;
    var image: [iw * ih]Pen = undefined;
    for (0..ih) |j| for (0..iw) |i| {
        image[j * iw + i] = 0xFF000000 | @as(Pen, @intCast(3 * i)) << 16 | @as(Pen, @intCast(4 * j)) << 8 | @as(Pen, @intCast(255 - 2 * i - j));
    };
    var exact = cssTurnedPlane(500, 40, 30, 20, 2 * iw, 2 * ih);
    for ([_]usize{ 0, 1, 3, 4, 6, 7 }) |i| exact[i] *= 2;
    var paint = vector.Paint{ .kind = vector.PAINT_IMAGE, .image = &image, .image_width = iw, .image_height = ih, .image_bytes_per_row = iw * 4, .flags = vector.PAINTF_PROJECTIVE };
    for (&paint.projective.m, exact) |*entry, value| entry.* = @floatCast(value);
    // What the paint carries, and its corners as they are seen: the far
    // side shorter than the near one.
    var carried: [9]f64 = undefined;
    for (&carried, paint.projective.m) |*entry, value| entry.* = value;
    const corners = [_][2]f64{ .{ 0, 0 }, .{ iw, 0 }, .{ iw, ih }, .{ 0, ih } };
    var seen_corners: [4][2]f64 = undefined;
    for (corners, &seen_corners) |corner, *at| at.* = seen(carried, corner[0], corner[1]).?;
    try testing.expect(seen_corners[2][1] - seen_corners[1][1] < 0.85 * (seen_corners[3][1] - seen_corners[0][1]));

    const cw = 96;
    const ch = 80;
    var pens: [cw * ch]Pen = @splat(0);
    const canvas = try canvasOver(vb, &pens, cw, ch);
    const plane = vb.CreatePath() orelse return error.NoPath;
    vb.MoveTo(plane, @floatCast(seen_corners[0][0]), @floatCast(seen_corners[0][1]));
    for (seen_corners[1..]) |at| vb.LineTo(plane, @floatCast(at[0]), @floatCast(at[1]));
    vb.ClosePath(plane);
    // The path's units to the canvas's pixels, a half each: where the
    // plane is farther off a pixel spans more than one and a quarter of
    // the image's across, and is read twice.
    const shift = -1;
    const half = 0.5;
    const place = vector.Matrix.translate(shift, shift).then(vector.Matrix.scale(half, half));
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, plane, &place, &paint, vector.RULE_NONZERO));

    // Each pixel well inside the plane against the image read at its
    // centre, taken back in f64: within one level a channel.
    const back = invert3(carried);
    var checked: u32 = 0;
    var twice: u32 = 0;
    for (0..ch) |y| for (0..cw) |x| {
        const px: f64 = @floatFromInt(x);
        const py: f64 = @floatFromInt(y);
        // All of the pixel's square lands a pixel or more inside the
        // image: covered whole, and read between four of its pixels.
        var inside = true;
        for ([_][2]f64{ .{ 0, 0 }, .{ 1, 0 }, .{ 0, 1 }, .{ 1, 1 } }) |corner| {
            const at = seen(back, (px + corner[0] - shift) / half, (py + corner[1] - shift) / half) orelse {
                inside = false;
                break;
            };
            if (at[0] < 1 or at[1] < 1 or at[0] > iw - 1 or at[1] > ih - 1) inside = false;
        }
        if (!inside) continue;
        const at = seen(back, (px + 0.5 - shift) / half, (py + 0.5 - shift) / half).?;
        const u = at[0] - 0.5;
        const v = at[1] - 0.5;
        const want = [3]f64{ 3 * u, 4 * v, 255 - 2 * u - v };
        const pen = pens[y * cw + x];
        try testing.expectEqual(@as(Pen, 0xFF), pen >> 24);
        const got = [3]f64{ @floatFromInt(pen >> 16 & 0xFF), @floatFromInt(pen >> 8 & 0xFF), @floatFromInt(pen & 0xFF) };
        for (got, want) |g, w| try testing.expect(@abs(g - w) <= 1);
        // A step across the canvas more than one and a quarter of the
        // image's pixels: read twice.
        if (seen(back, (px + 1.5 - shift) / half, (py + 0.5 - shift) / half).?[0] - at[0] > 1.25) twice += 1;
        checked += 1;
    };
    try testing.expect(checked > 2000 and twice > 1000 and twice < checked - 1000);
    // Outside it, nothing.
    try testing.expectEqual(@as(Pen, 0), pens[0]);
    try testing.expectEqual(@as(Pen, 0), pens[cw * ch - 1]);

    vb.DisposePath(plane);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

test "revision 7: where the image would be behind the eye nothing is painted" {
    const rig = try Rig.open();
    const vb = rig.vb;
    var pens: [16 * 4]Pen = @splat(0);
    const canvas = try canvasOver(vb, &pens, 16, 4);
    const all = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(all, &.{ .width = 16, .height = 4 }, 0, 0);
    // The image's x seen at x / (1 + x / 8): its horizon at the canvas's
    // x 8, past which a pixel looks behind the eye - though the image
    // repeats without end.
    var paint = variedPaint();
    paint.spread = vector.SPREAD_REPEAT;
    paint.flags = vector.PAINTF_PROJECTIVE;
    paint.projective = .{ .m = .{ 1, 0, 0, 0, 1, 0, 0.125, 0, 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, all, null, &paint, vector.RULE_NONZERO));
    for (0..4) |y| {
        try testing.expect(pens[y * 16] >> 24 != 0);
        try testing.expect(pens[y * 16 + 7] >> 24 != 0);
        for (8..16) |x| try testing.expectEqual(@as(Pen, 0), pens[y * 16 + x]);
    }
    // W below 0 everywhere, or 0: nothing at all, filled or stroked.
    @memset(&pens, 0);
    paint.projective = .{ .m = .{ 1, 0, 0, 0, 1, 0, 0, 0, -1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, all, null, &paint, vector.RULE_NONZERO));
    try testing.expectEqual(vector.VECTOR_OK, vb.StrokePath(canvas, all, null, &paint, &.{ .width = 2 }));
    paint.projective.m[8] = 0;
    _ = vb.FillPath(canvas, all, null, &paint, vector.RULE_NONZERO);
    // And a transform that flattens the plane onto a line.
    paint.projective = .{ .m = .{ 1, 2, 0, 2, 4, 0, 0.01, 0.02, 1 } };
    _ = vb.FillPath(canvas, all, null, &paint, vector.RULE_NONZERO);
    for (pens) |pen| try testing.expectEqual(@as(Pen, 0), pen);
    vb.DisposePath(all);
    vb.DisposeCanvas(canvas);
    try rig.close();
}

test "revision 7: without its flag a paint's projective matrix is not read, nor by a gradient with it" {
    const rig = try Rig.open();
    const vb = rig.vb;
    var plain_pens: [20 * 20]Pen = @splat(0);
    var wild_pens: [20 * 20]Pen = @splat(0);
    const plain_canvas = try canvasOver(vb, &plain_pens, 20, 20);
    const wild_canvas = try canvasOver(vb, &wild_pens, 20, 20);
    const square = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(square, &.{ .x = 2, .y = 2, .width = 16, .height = 16 }, 0, 0);
    var plain = variedPaint();
    plain.matrix = vector.Matrix.translate(3, 2).then(vector.Matrix.scale(2.5, 3));
    var wild = plain;
    wild.projective = .{ .m = @splat(std.math.nan(f32)) };
    _ = vb.FillPath(plain_canvas, square, null, &plain, vector.RULE_NONZERO);
    _ = vb.FillPath(wild_canvas, square, null, &wild, vector.RULE_NONZERO);
    try testing.expectEqualSlices(Pen, &plain_pens, &wild_pens);
    try testing.expect(wild_pens[10 * 20 + 10] != 0);
    wild.projective = .{ .m = .{ 0, 0, 0, 0, 0, 0, 0, 0, -1 } };
    @memset(&wild_pens, 0);
    _ = vb.FillPath(wild_canvas, square, null, &wild, vector.RULE_NONZERO);
    try testing.expectEqualSlices(Pen, &plain_pens, &wild_pens);
    // A gradient with the flag: it is read by an image paint alone.
    const stops = [_]vector.Stop{ .{ .offset = 0, .colour = .{ .r = 1, .a = 1 } }, .{ .offset = 1, .colour = .{ .b = 1, .a = 1 } } };
    var ramp = vector.Paint{ .kind = vector.PAINT_LINEAR, .stops = &stops, .stop_count = 2, .x1 = 2, .x2 = 18 };
    _ = vb.FillPath(plain_canvas, square, null, &ramp, vector.RULE_NONZERO);
    ramp.flags = vector.PAINTF_PROJECTIVE;
    ramp.projective = .{ .m = @splat(std.math.nan(f32)) };
    _ = vb.FillPath(wild_canvas, square, null, &ramp, vector.RULE_NONZERO);
    try testing.expectEqualSlices(Pen, &plain_pens, &wild_pens);
    vb.DisposePath(square);
    vb.DisposeCanvas(plain_canvas);
    vb.DisposeCanvas(wild_canvas);
    try rig.close();
}

test "revision 7: a paint of 1.6, which ends before the projective matrix, is not read past its end" {
    if (builtin.os.tag != .linux) return error.SkipZigTest;
    const rig = try Rig.open();
    const vb = rig.vb;
    // A page of the host's own with one after it that nothing may read:
    // a paint as 1.6 laid it out put where that page begins. A read past
    // its end ends the test run.
    const linux = std.os.linux;
    const page = std.heap.pageSize();
    const memory = try std.posix.mmap(null, 2 * page, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    defer std.posix.munmap(memory);
    if (linux.errno(linux.mprotect(memory.ptr + page, page, .{})) != .SUCCESS) return error.NotClosed;
    const old_size = @offsetOf(vector.Paint, "projective");
    try testing.expect(old_size % @alignOf(vector.Paint) == 0);
    const at = memory[page - old_size .. page];

    var pens: [20 * 20]Pen = @splat(0);
    var want: [20 * 20]Pen = @splat(0);
    const canvas = try canvasOver(vb, &pens, 20, 20);
    const want_canvas = try canvasOver(vb, &want, 20, 20);
    const square = vb.CreatePath() orelse return error.NoPath;
    vb.AddRect(square, &.{ .x = 2, .y = 2, .width = 16, .height = 16 }, 0, 0);
    const stops = [_]vector.Stop{ .{ .offset = 0, .colour = .{ .r = 1, .a = 1 } }, .{ .offset = 1, .colour = .{ .b = 1, .a = 1 } } };
    var image = variedPaint();
    image.matrix = vector.Matrix.translate(3, 2).then(vector.Matrix.scale(2.5, 3));
    var nearest = image;
    nearest.flags = vector.PAINTF_NEAREST;
    const paints = [_]vector.Paint{
        image,
        nearest,
        .{ .kind = vector.PAINT_LINEAR, .stops = &stops, .stop_count = 2, .x1 = 2, .x2 = 18, .flags = vector.PAINTF_SPACE, .space = vector.SPACE_OKLCH },
        .{ .colour = .{ .g = 1 } },
    };
    for (paints) |paint| {
        @memcpy(at, std.mem.asBytes(&paint)[0..old_size]);
        const old: *const vector.Paint = @ptrCast(@alignCast(at.ptr));
        @memset(&pens, 0);
        @memset(&want, 0);
        try testing.expectEqual(vector.VECTOR_OK, vb.FillPath(canvas, square, null, old, vector.RULE_NONZERO));
        _ = vb.StrokePath(canvas, square, null, old, &.{ .width = 1.5 });
        _ = vb.FillPath(want_canvas, square, null, &paint, vector.RULE_NONZERO);
        _ = vb.StrokePath(want_canvas, square, null, &paint, &.{ .width = 1.5 });
        try testing.expectEqualSlices(Pen, &want, &pens);
    }
    vb.DisposePath(square);
    vb.DisposeCanvas(canvas);
    vb.DisposeCanvas(want_canvas);
    try rig.close();
}
