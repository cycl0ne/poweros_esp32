// SPDX-License-Identifier: MIT
//! Host tests of vector.library 1.11's `TransformPath`, through the jump
//! table: a path moved into other units in place, curves and arcs
//! exactly, and a stroke laid in the screen's units with it.

const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
const utility = sdk.utility;
const Pen = sdk.graphics.Pen;
const host = @import("host_rom");
const kexec = host.exec;
const vector_init = @import("../vector_init.zig");

const testing = std.testing;
const VectorBase = sdk.interface.vector.VectorBase;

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

fn expectNear(want: f32, got: f32) !void {
    try testing.expectApproxEqAbs(want, got, 1e-3);
}

test "a path of curves and arcs moved by a skew: its bounds those it had through the matrix" {
    const rig = try Rig.open();
    const vb = rig.vb;
    const path = vb.CreatePath() orelse return error.NoPath;
    vb.AddEllipse(path, 10, 20, 8, 4);
    vb.MoveTo(path, 0, 0);
    vb.ArcTo(path, 5, 3, 30, vector.ARC_LARGE, 12, 2);
    vb.CubicTo(path, 14, 9, 3, 7, 1, 1);
    vb.ClosePath(path);
    const m = vector.Matrix{ .a = 2, .b = 0.5, .c = 1.25, .d = 0.75, .e = 3, .f = -4 };
    var through: vector.Rect = undefined;
    try testing.expect(vb.PathBounds(path, &m, &through));
    vb.TransformPath(path, &m);
    var moved: vector.Rect = undefined;
    try testing.expect(vb.PathBounds(path, null, &moved));
    try expectNear(through.x, moved.x);
    try expectNear(through.y, moved.y);
    try expectNear(through.width, moved.width);
    try expectNear(through.height, moved.height);
    vb.DisposePath(path);
    try rig.close();
}

test "what is added after the move goes on from where the matrix put the current point and the start" {
    const rig = try Rig.open();
    const vb = rig.vb;
    const path = vb.CreatePath() orelse return error.NoPath;
    vb.MoveTo(path, 1, 1);
    vb.LineTo(path, 3, 1);
    vb.TransformPath(path, &vector.Matrix.translate(10, 20));
    vb.LineTo(path, 13, 30);
    vb.ClosePath(path);
    var vertices: [8]vector.Vertex = undefined;
    const n = vb.PathVertices(path, &vertices, vertices.len);
    try testing.expect(n >= 3);
    try expectNear(11, vertices[0].point.x);
    try expectNear(21, vertices[0].point.y);
    try expectNear(13, vertices[1].point.x);
    try expectNear(21, vertices[1].point.y);
    // The close: back to the start as moved.
    try expectNear(11, vertices[n - 1].point.x);
    try expectNear(21, vertices[n - 1].point.y);
    vb.DisposePath(path);
    try rig.close();
}

test "a line squeezed down four times and stroked with no matrix: two pixels wide on the screen" {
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
    vb.MoveTo(path, 0, 2);
    vb.LineTo(path, 16, 2);
    vb.TransformPath(path, &vector.Matrix.scale(1, 4));
    const paint = vector.Paint{ .colour = .{ .r = 0, .g = 0, .b = 1, .a = 1 } };
    try testing.expectEqual(vector.VECTOR_OK, vb.StrokePath(canvas, path, null, &paint, &.{ .width = 2 }));
    // Rows 7 and 8 covered, 6 and 9 not.
    for (0..16) |row| {
        const alpha = pens[row * 16 + 8] >> 24;
        if (row == 7 or row == 8) try testing.expect(alpha > 0xf0) else try testing.expectEqual(@as(u32, 0), alpha);
    }
    vb.DisposePath(path);
    vb.DisposeCanvas(canvas);
    try rig.close();
}
