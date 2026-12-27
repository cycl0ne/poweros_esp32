// SPDX-License-Identifier: MIT
//! vector.library's calls by their names, straight onto its module: for
//! code that is handed the library's base as `vb: anytype` and calls it
//! by its functions' names - svg.datatype's `draw`, html.library's
//! effects - run on the host by svgcompare and htmlcompare.

const sdk = @import("sdk");
const vector = sdk.vector;
const module = @import("vector");

/// The calls, their memory `memory`'s.
pub fn Direct(comptime memory: module.Memory) type {
    return struct {
        fn pathOf(path: anytype) switch (@TypeOf(path)) {
            *vector.Path => *module.Path,
            *const vector.Path => *const module.Path,
            else => @compileError("a vector.Path pointer"),
        } {
            return @ptrCast(@alignCast(path));
        }

        fn canvasOf(canvas: *vector.Canvas) *module.Canvas {
            return @ptrCast(@alignCast(canvas));
        }

        pub fn ClearPath(_: *@This(), path: *vector.Path) void {
            pathOf(path).clear();
        }
        pub fn MoveTo(_: *@This(), path: *vector.Path, x: f32, y: f32) void {
            pathOf(path).moveTo(.{ .x = x, .y = y });
        }
        pub fn LineTo(_: *@This(), path: *vector.Path, x: f32, y: f32) void {
            pathOf(path).lineTo(.{ .x = x, .y = y });
        }
        pub fn QuadTo(_: *@This(), path: *vector.Path, x1: f32, y1: f32, x: f32, y: f32) void {
            pathOf(path).quadTo(.{ .x = x1, .y = y1 }, .{ .x = x, .y = y });
        }
        pub fn CubicTo(_: *@This(), path: *vector.Path, x1: f32, y1: f32, x2: f32, y2: f32, x: f32, y: f32) void {
            pathOf(path).cubicTo(.{ .x = x1, .y = y1 }, .{ .x = x2, .y = y2 }, .{ .x = x, .y = y });
        }
        pub fn ClosePath(_: *@This(), path: *vector.Path) void {
            pathOf(path).close();
        }
        pub fn AddRect(_: *@This(), path: *vector.Path, rect: *const vector.Rect, rx: f32, ry: f32) void {
            module.shapes.addRect(pathOf(path), rect.*, rx, ry);
        }
        pub fn AddEllipse(_: *@This(), path: *vector.Path, cx: f32, cy: f32, rx: f32, ry: f32) void {
            module.shapes.addEllipse(pathOf(path), .{ .x = cx, .y = cy }, rx, ry);
        }
        pub fn AddPathData(_: *@This(), path: *vector.Path, text: [*]const u8, length: u32) i32 {
            return module.pathdata.add(pathOf(path), text[0..length]);
        }
        pub fn AddSegments(_: *@This(), path: *vector.Path, verbs: [*]const u8, verb_count: u32, points: [*]const vector.Point, point_count: u32) i32 {
            return pathOf(path).addSegments(verbs[0..verb_count], points[0..point_count]);
        }
        pub fn PathBounds(_: *@This(), path: *const vector.Path, matrix: ?*const vector.Matrix, bounds: *vector.Rect) bool {
            bounds.* = module.bounds(pathOf(path), if (matrix) |given| given.* else .{}) orelse return false;
            return true;
        }
        pub fn FillPath(_: *@This(), canvas: *vector.Canvas, path: *const vector.Path, matrix: ?*const vector.Matrix, paint: *const vector.Paint, rule: u32) i32 {
            return canvasOf(canvas).fill(pathOf(path), if (matrix) |given| given.* else .{}, paint, rule);
        }
        pub fn StrokePath(_: *@This(), canvas: *vector.Canvas, path: *const vector.Path, matrix: ?*const vector.Matrix, paint: *const vector.Paint, stroke: *const vector.Stroke) i32 {
            return canvasOf(canvas).stroke(pathOf(path), if (matrix) |given| given.* else .{}, paint, stroke);
        }
        pub fn PushLayer(_: *@This(), canvas: *vector.Canvas, opacity: f32) i32 {
            return canvasOf(canvas).pushLayer(opacity);
        }
        pub fn PopLayer(_: *@This(), canvas: *vector.Canvas) void {
            canvasOf(canvas).popLayer();
        }
        pub fn PushClip(_: *@This(), canvas: *vector.Canvas, path: *const vector.Path, matrix: ?*const vector.Matrix, rule: u32) i32 {
            return canvasOf(canvas).pushClip(pathOf(path), if (matrix) |given| given.* else .{}, rule);
        }
        pub fn PopClip(_: *@This(), canvas: *vector.Canvas) void {
            canvasOf(canvas).popClip();
        }
        pub fn BeginMask(_: *@This(), canvas: *vector.Canvas) i32 {
            return canvasOf(canvas).beginMask();
        }
        pub fn EndMask(_: *@This(), canvas: *vector.Canvas, kind: u32) i32 {
            return canvasOf(canvas).endMask(kind);
        }
        pub fn BlurLayer(_: *@This(), canvas: *vector.Canvas, deviation_x: f32, deviation_y: f32) i32 {
            return canvasOf(canvas).blurLayer(deviation_x, deviation_y);
        }
        pub fn PushBlendLayer(_: *@This(), canvas: *vector.Canvas, opacity: f32, mode: u32) i32 {
            return canvasOf(canvas).pushBlendLayer(opacity, mode);
        }
        pub fn PushBackdropLayer(_: *@This(), canvas: *vector.Canvas, opacity: f32, mode: u32) i32 {
            return canvasOf(canvas).pushBackdropLayer(opacity, mode);
        }
        pub fn FilterLayer(_: *@This(), canvas: *vector.Canvas, primitives: [*]const vector.FilterPrimitive, count: u32, region: *const vector.Rect) i32 {
            return canvasOf(canvas).filterLayer(primitives[0..count], region.*);
        }
        pub fn PathLength(_: *@This(), path: *const vector.Path, matrix: ?*const vector.Matrix) f32 {
            return module.measure.length(pathOf(path), if (matrix) |given| given.* else .{});
        }
        pub fn PathPointAt(_: *@This(), path: *const vector.Path, matrix: ?*const vector.Matrix, distance: f32, point: *vector.Point, angle: *f32) bool {
            const place = module.measure.pointAt(pathOf(path), if (matrix) |given| given.* else .{}, distance) orelse return false;
            point.* = place.point;
            angle.* = place.angle;
            return true;
        }
        pub fn TransformPath(_: *@This(), path: *vector.Path, matrix: *const vector.Matrix) void {
            pathOf(path).transform(matrix.*);
        }
        pub fn PathVertices(_: *@This(), path: *const vector.Path, vertices: ?[*]vector.Vertex, room: u32) u32 {
            var no_room: [0]vector.Vertex = .{};
            const out: []vector.Vertex = if (vertices) |all| all[0..room] else &no_room;
            return module.measure.vertices(pathOf(path), out);
        }
        /// A canvas on the pens the tags give, as `CreateCanvasTagList`
        /// makes one.
        pub fn CreateCanvasTagList(_: *@This(), tags: ?[*]const sdk.utility.TagItem) ?*vector.Canvas {
            var width: u32 = 0;
            var height: u32 = 0;
            var pens: ?[*]sdk.graphics.Pen = null;
            var bytes_per_row: u32 = 0;
            var at = tags orelse return null;
            while (at[0].tag != sdk.utility.TAG_DONE) : (at += 1) {
                const data: u32 = @truncate(at[0].data);
                switch (at[0].tag) {
                    vector.VCA_Width => width = data,
                    vector.VCA_Height => height = data,
                    vector.VCA_Pens => pens = @ptrFromInt(at[0].data),
                    vector.VCA_BytesPerRow => bytes_per_row = data,
                    else => {},
                }
            }
            const canvas = module.Canvas.create(memory, width, height) orelse return null;
            canvas.setPens(pens, if (bytes_per_row != 0) bytes_per_row else width * 4);
            return @ptrCast(canvas);
        }
        pub fn CreatePath(_: *@This()) ?*vector.Path {
            return @ptrCast(module.Path.create(memory) orelse return null);
        }
        pub fn DisposePath(_: *@This(), path: ?*vector.Path) void {
            if (path) |made| pathOf(made).destroy();
        }
        pub fn DisposeCanvas(_: *@This(), canvas: ?*vector.Canvas) void {
            if (canvas) |made| canvasOf(made).destroy();
        }
    };
}
