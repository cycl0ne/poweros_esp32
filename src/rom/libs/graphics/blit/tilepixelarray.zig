// SPDX-License-Identifier: MPL-2.0
//! TilePixelArray: puts a picture down again and again across a
//! rectangle.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const exec = sdk.exec;
const PixelFormat = rtg.bitmaps.PixelFormat;
const Rect = graphics.Rect;
const Tiling = graphics.Tiling;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const _blit = @import("_blit.zig");
const RastPort = _blit.RastPort;
const drawing = @import("../draw/_draw.zig");
const rastport = @import("../rastport/_rastport.zig");
const rows = @import("../rows/_rows.zig");
const bands = @import("../rows/_bands.zig");
const scalepixelarray = @import("scalepixelarray.zig");

/// Puts a picture down again and again across a rectangle.
///
/// SYNOPSIS:
/// ```zig
/// fn TilePixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const Rect, tiling: *const Tiling, dest_area: *const Rect) void
/// ```
///
/// SINCE: 0.60. LVO -372.
///
/// INPUTS:
/// - `rp` - the RastPort. Its clip and `RPTAG_Smooth` decide the result.
/// - `pixels` - the picture: rows of `pitch` bytes, each pixel in
///   `format`.
/// - `pitch` - bytes from one row of it to the next.
/// - `format` - a `rtg.bitmaps.PixelFormat` with colours.
/// - `src_area` - the part of the picture each copy is made of,
///   half-open, measured in the picture's own pixels.
/// - `tiling` - where the copies lie and how big each is, in 64ths of a
///   pixel (`Tiling`).
/// - `dest_area` - what the copies cover, half-open: nothing outside it
///   is written.
///
/// RESULT:
/// Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a format with
/// no colours in it on either side and `GERR_BAD_SIZE` for copies of no
/// size, and nothing was written; an empty `src_area` or `dest_area`
/// writes nothing and is not an error.
///
/// BEHAVIOR:
/// **Every copy is drawn as `ScalePixelArray` draws a picture into the
/// copy's own rectangle** - the nearest pixel of the source, or under
/// `RPTAG_Smooth` the pixels round its place mixed, laid over what is
/// there by its coverage - and only what lies in `dest_area` is written.
/// A copy's edges are rounded to the nearest pixel, a half up, so copies
/// that meet leave no pixel between them and cover none twice; copies a
/// fraction of a pixel wide come to one pixel more or less than each
/// other, as their edges fall.
///
/// **Copies that meet are mixed across their seams** (since 0.71):
/// under `RPTAG_Smooth`, along a side whose copies follow each other
/// with no room between - a step no longer than a copy -, a copy made
/// larger mixes the pixels at its edge with those of the picture's
/// other edge, the next copy's, as a picture repeated is filtered (Skia's
/// repeat tile mode, which Chrome draws a repeated background with);
/// copies spaced along either side, a side along which one copy covers
/// the place, one alone and copies made smaller keep each copy's own
/// edge pixels, as `ScalePixelArray` does. Copies that meet both
/// ways are mixed in 16ths of a pixel, the place cut down to them, as
/// Chrome draws a background repeated both ways.
///
/// This is what a page asks of a background's picture - repeated,
/// spaced, rounded to fit - in one call rather than one a copy: a
/// picture of a few pixels across a whole window is thousands of copies.
/// Two copies or more of up to 16,384 pixels each are made once at each
/// size they come to - two widths and two heights at the most - and
/// laid row by row, the rows shared out to every core on the machines
/// whose displays read their picture out of RAM. Larger ones, or one
/// alone, are each drawn as `ScalePixelArray` draws one, by the board's
/// engine where it takes a copy whole.
///
/// CONTEXT:
/// - Waits: yes, while another task holds the RastPort's lock
///   (`RPTAG_Lock`), if it has one.
/// - Interrupts: no. The work is unbounded, and it hands the rows it
///   wrote on to the display at the end.
/// - Locks: the RastPort's own, taken here; no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The copies made at their sizes are memory of the call's own, given
/// back before it returns; without it each copy is drawn as a large
/// one is. The picture stays the caller's.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ScalePixelArray`, `BltPattern`
///
/// EXAMPLES:
/// ```zig
/// // A 16 by 16 picture across a box, one copy's corner at (10, 20).
/// const tiling = graphics.Tiling{ .x = 10 * 64, .y = 20 * 64, .width = 16 * 64,
///     .height = 16 * 64, .step_x = 16 * 64, .step_y = 16 * 64 };
/// gb.TilePixelArray(rp, tile.ptr, 16 * 4, @intFromEnum(PixelFormat.bgra32),
///     &.{ .max_x = 16, .max_y = 16 }, &tiling, &box);
/// ```
pub fn TilePixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const Rect, tiling: *const Tiling, dest_area: *const Rect) void {
    const held = rastport.hold(gb, rp);
    defer rastport.letGo(gb, held);
    rp.last_error = graphics.GERR_OK;
    const from: PixelFormat = @enumFromInt(format);
    if (rastport.packPen(from, 0) == null or rastport.packPen(rp.surface.format, 0) == null) {
        rp.last_error = graphics.GERR_BAD_FORMAT;
        return;
    }
    if (tiling.width <= 0 or tiling.height <= 0) {
        rp.last_error = graphics.GERR_BAD_SIZE;
        return;
    }
    if (src_area.isEmpty() or dest_area.isEmpty()) return;

    const across = Axis.of(tiling.x, tiling.width, tiling.step_x);
    const down = Axis.of(tiling.y, tiling.height, tiling.step_y);
    const columns = across.reaching(dest_area.min_x, dest_area.max_x);
    const lines = down.reaching(dest_area.min_y, dest_area.max_y);
    if (columns.isEmpty() or lines.isEmpty()) return;
    const picture = Picture{ .pixels = pixels, .pitch = pitch, .format = from, .area = src_area.*, .smooth = rp.smooth, .wrap = Axis.seams(across, down, columns.count(), lines.count()) };

    var bound = Rect{};
    var any = false;
    if (!layMade(gb, rp, picture, across, down, columns.count() * lines.count(), dest_area.*, &bound, &any)) {
        // Each copy by itself.
        var line = lines.first;
        while (line < lines.end) : (line += 1) {
            var column = columns.first;
            while (column < columns.end) : (column += 1) {
                const copy = Rect{ .min_x = across.start(column), .min_y = down.start(line), .max_x = across.end(column), .max_y = down.end(line) };
                if (copy.isEmpty()) continue;
                drawCopy(gb, rp, picture, copy, dest_area.*, &bound, &any);
            }
        }
    }
    if (any) drawing.handOn(gb, rp, drawing.written(dest_area.*, bound));
}

/// Copies of at most this many pixels are made once at each size and
/// laid from there.
const most_made = 16384;

/// The picture each copy is made of, and how.
const Picture = struct {
    pixels: [*]const u8,
    pitch: u32,
    format: PixelFormat,
    area: Rect,
    smooth: bool,
    /// Across, down: whether the copies meet along that side, a copy's
    /// edge mixed with the next one's (`Axis.meets`).
    wrap: [2]bool = .{ false, false },

    /// Whether a copy `wide` by `tall` is mixed across its seams: made
    /// larger, smooth, along a side whose copies meet.
    fn wraps(p: Picture, wide: i32, tall: i32) bool {
        if (!p.smooth or p.area.width() > wide or p.area.height() > tall) return false;
        return p.wrap[0] and p.area.width() < wide or p.wrap[1] and p.area.height() < tall;
    }
};

/// A pixel of the picture between its pixels, as `_blit.sampleBetween`
/// mixes it, the pixels past its edge along a side it wraps (`wrap`)
/// those of its other edge.
fn sampleAround(picture: Picture, fx: i64, fy: i64) graphics.Pen {
    const area = picture.area;
    const xs = around(fx, area.min_x, area.max_x, picture.wrap[0]);
    const ys = around(fy, area.min_y, area.max_y, picture.wrap[1]);
    const bytes = @max(rastport.formatBits(picture.format) / 8, 1);
    var corners: [4]graphics.Pen = undefined;
    for (0..2) |j| for (0..2) |i| {
        const where = picture.pixels + @as(usize, @intCast(ys.at[j])) * picture.pitch + @as(usize, @intCast(xs.at[i])) * bytes;
        corners[j * 2 + i] = rastport.unpackPen(picture.format, drawing.getPixel(where, bytes));
    };
    // Copies that meet both ways are mixed in 16ths, the place's
    // fraction cut down to them, as Chrome 159's repeat both ways is.
    const sixteenths: u5 = if (picture.wrap[0] and picture.wrap[1]) 4 else 0;
    const wx = xs.weight >> sixteenths << sixteenths;
    const wy = ys.weight >> sixteenths << sixteenths;
    const weights = [4]u32{ (256 - wx) * (256 - wy), wx * (256 - wy), (256 - wx) * wy, wx * wy };
    var mixed: graphics.Pen = 0;
    var shift: u5 = 0;
    while (true) : (shift += 8) {
        var sum: u32 = 0;
        for (corners, weights) |c, w| sum += ((c >> shift) & 0xFF) * w;
        mixed |= ((sum + 32768) >> 16) << shift;
        if (shift == 24) break;
    }
    return mixed;
}

/// The two pixels along one side a place `f` (256ths) falls between,
/// and how far it is toward the second: past the edges the edge pixel
/// itself, or where `wrap` the other edge's.
fn around(f: i64, min: i32, max: i32, wrap: bool) struct { at: [2]i32, weight: u32 } {
    const first = @divFloor(f, 256);
    if (wrap) {
        const size: i64 = max - min;
        const a: i32 = @intCast(min + @mod(first - min, size));
        const b: i32 = @intCast(min + @mod(first + 1 - min, size));
        return .{ .at = .{ a, b }, .weight = @intCast(f - first * 256) };
    }
    const a: i32 = @intCast(@max(@min(first, max - 1), min));
    return .{ .at = .{ a, @min(a + 1, max - 1) }, .weight = @intCast(@max(@min(f - @as(i64, a) * 256, 255), 0)) };
}

/// One copy drawn by itself into `copy`, within `within`: as
/// `ScalePixelArray` draws it, but for the pixels at its edges a copy
/// mixed across its seams takes (`Picture.wraps`), drawn here.
fn drawCopy(gb: *GraphicsBase, rp: *RastPort, picture: Picture, copy: Rect, within: Rect, bound: *Rect, any: *bool) void {
    const wide = copy.width();
    const tall = copy.height();
    if (!picture.wraps(wide, tall)) {
        scalepixelarray.scaleInto(gb, rp, picture.pixels, picture.pitch, picture.format, picture.area, copy, within, bound, any);
        return;
    }
    const src = picture.area;
    // The pixels whose places fall past the middles of the edge pixels
    // along a side that wraps: the strips at its edges.
    var inner = copy;
    if (picture.wrap[0]) {
        const edge = edgeOf(wide, src.width());
        inner.min_x += edge;
        inner.max_x -= edge;
    }
    if (picture.wrap[1]) {
        const edge = edgeOf(tall, src.height());
        inner.min_y += edge;
        inner.max_y -= edge;
    }
    // The rest as `ScalePixelArray` draws it, each pixel the one it
    // puts there.
    if (!inner.isEmpty()) scalepixelarray.scaleInto(gb, rp, picture.pixels, picture.pitch, picture.format, src, copy, Rect.intersect(within, inner), bound, any);
    var it = drawing.visible(rp, Rect.intersect(copy, within));
    while (it.next()) |r| {
        const to_format = r.surface.format;
        const to_bytes = _blit.pixelBytes(r.surface);
        const keep = drawing.keepsAlpha(r.surface);
        var y: i32 = r.rect.min_y;
        while (y < r.rect.max_y) : (y += 1) {
            const row_inner = y >= inner.min_y and y < inner.max_y;
            const fy = _blit.sourceOf(y, copy.min_y, tall, src.min_y, src.height());
            const to = r.surface.pixels.? + @as(usize, @intCast(y + r.dy)) * r.surface.pitch;
            var x: i32 = r.rect.min_x;
            var wrote = false;
            while (x < r.rect.max_x) : (x += 1) {
                if (row_inner and x >= inner.min_x and x < inner.max_x) {
                    x = inner.max_x - 1;
                    continue;
                }
                const pen = sampleAround(picture, _blit.sourceOf(x, copy.min_x, wide, src.min_x, src.width()), fy);
                _blit.blendPixel(to + @as(usize, @intCast(x + r.dx)) * to_bytes, to_bytes, to_format, pen, keep);
                wrote = true;
            }
            if (wrote) drawing.grow(bound, y, any);
        }
    }
}

/// How many pixels at each end of a copy `size` long, of `src` pixels
/// of the picture, fall past the middle of its edge pixel: those that
/// mix with the next copy's.
fn edgeOf(size: i32, src: i32) i32 {
    var n: i32 = 0;
    while (n < size and _blit.sourceOf(n, 0, size, 0, src) < 0) n += 1;
    return @min(n + 1, @divTrunc(size, 2));
}

/// A place in 64ths of a pixel as a whole pixel: the nearest, a half
/// up, as a page rounds the edges of its boxes.
fn pixel(at: i64) i32 {
    return @intCast(@divFloor(at + 32, 64));
}

/// Some copies along one side: the first and one past the last.
const Span = struct {
    first: i64,
    end: i64,

    fn isEmpty(s: Span) bool {
        return s.end <= s.first;
    }

    fn count(s: Span) i64 {
        return @max(s.end - s.first, 0);
    }
};

/// The copies along one side, in 64ths of a pixel: the n-th starts n
/// steps from `at`, every one `length` long.
const Axis = struct {
    at: i64,
    length: i64,
    /// 0 for the one copy alone.
    step: i64,

    fn of(at: i32, length: i32, step: i32) Axis {
        return .{ .at = at, .length = length, .step = if (step <= 0) 0 else @max(step, length) };
    }

    /// Whether the copies follow each other with no room between.
    fn meets(a: Axis) bool {
        return a.step != 0 and a.step == a.length;
    }

    /// Along which sides copies are mixed across their seams, given how
    /// many copies reach the place each way: those whose copies meet and
    /// more than one reaches, none where copies are spaced either way -
    /// Blink draws spaced copies each by itself, and keeps a side one
    /// copy covers within it (`ComputeTileMode`).
    fn seams(across: Axis, down: Axis, columns: i64, lines: i64) [2]bool {
        if (across.step > across.length or down.step > down.length) return .{ false, false };
        return .{ across.meets() and columns > 1, down.meets() and lines > 1 };
    }

    /// Copy `n`'s first pixel.
    fn start(a: Axis, n: i64) i32 {
        return pixel(a.at + n * a.step);
    }

    /// One past its last.
    fn end(a: Axis, n: i64) i32 {
        return pixel(a.at + n * a.step + a.length);
    }

    /// The copies that reach into the pixels `min` up to `max`. Worked
    /// out on the edges before they are rounded: a copy whose edges do
    /// not reach in has none that does once rounded, and one that is
    /// taken but rounds to nothing there draws nothing.
    fn reaching(a: Axis, min: i32, max: i32) Span {
        const lo = @as(i64, min) * 64;
        const hi = @as(i64, max) * 64;
        if (a.step == 0) return .{ .first = 0, .end = if (a.at < hi and a.at + a.length > lo) 1 else 0 };
        const first = @divFloor(lo - a.at - a.length, a.step) + 1;
        return .{ .first = first, .end = @max(first, @divFloor(hi - a.at - 1, a.step) + 1) };
    }

    /// The copy that holds pixel `p`, or null for a pixel between two.
    /// A copy holds the pixels whose middles lie past its first edge and
    /// up to its last, which is what rounding its edges a half up comes
    /// to; copies never overlap, so the one whose step holds the middle
    /// is the only one that may.
    fn holding(a: Axis, p: i32) ?i64 {
        const middle = @as(i64, p) * 64 + 32;
        const n: i64 = if (a.step == 0) 0 else @divFloor(middle - a.at - 1, a.step);
        return if (a.start(n) <= p and p < a.end(n)) n else null;
    }

    /// The two lengths in whole pixels the copies come to: the length
    /// rounded down, and one more where it is not whole.
    fn sizes(a: Axis) [2]i32 {
        const whole: i32 = @intCast(@divFloor(a.length, 64));
        return .{ whole, if (@mod(a.length, 64) == 0) whole else whole + 1 };
    }
};

/// One copy made at one size, as `bgra32` rows.
const Made = struct {
    pixels: [*]u8,
    pitch: usize,
};

/// The copies made at the sizes they come to, by width and height.
const Copies = struct {
    widths: [2]i32,
    heights: [2]i32,
    made: [2][2]?Made = .{ .{ null, null }, .{ null, null } },

    /// The copy made `wide` by `tall`; null for one of no pixels.
    fn of(c: *const Copies, wide: i32, tall: i32) ?Made {
        const i: usize = if (wide == c.widths[0]) 0 else if (wide == c.widths[1]) 1 else return null;
        const j: usize = if (tall == c.heights[0]) 0 else if (tall == c.heights[1]) 1 else return null;
        return c.made[i][j];
    }
};

/// The copies laid from copies made once at each size: true when they
/// were. False for few copies or large ones, or no memory for them;
/// nothing is drawn then.
///
/// INPUTS:
/// - `gb` - the library, for exec's memory and workers.
/// - `rp` - the RastPort, held.
/// - `picture` - what each copy is made of.
/// - `across` - the copies across.
/// - `down` - the copies down.
/// - `count` - how many reach into `area`.
/// - `area` - what they cover.
/// - `bound` - the rows written so far, grown by these.
/// - `any` - whether any were.
fn layMade(gb: *GraphicsBase, rp: *RastPort, picture: Picture, across: Axis, down: Axis, count: i64, area: Rect, bound: *Rect, any: *bool) bool {
    const widths = across.sizes();
    const heights = down.sizes();
    if (count < 2 or @as(i64, widths[1]) * heights[1] > most_made) return false;

    // One piece of memory for all of them, each a size it comes to that
    // has pixels; the same size twice is made once.
    var copies = Copies{ .widths = widths, .heights = heights };
    var total: usize = 0;
    for (0..2) |i| for (0..2) |j| {
        if (!wanted(widths, heights, i, j)) continue;
        total += @as(usize, @intCast(widths[i])) * @as(usize, @intCast(heights[j])) * 4;
    };
    if (total == 0) return true;
    const sys = gb.sys_base;
    const block = sys.AllocVec(total, exec.MEMF_ANY) orelse return false;
    defer sys.FreeVec(block);
    const memory: [*]u8 = @ptrCast(block);
    var at: usize = 0;
    for (0..2) |i| for (0..2) |j| {
        if (!wanted(widths, heights, i, j)) continue;
        const made = Made{ .pixels = memory + at, .pitch = @as(usize, @intCast(widths[i])) * 4 };
        make(picture, made, widths[i], heights[j]);
        copies.made[i][j] = made;
        at += made.pitch * @as(usize, @intCast(heights[j]));
    };

    var it = drawing.visible(rp, area);
    while (it.next()) |r| {
        const on = r.on(r.rect);
        const bytes = _blit.pixelBytes(r.surface);
        const job = Lay{
            .column = r.surface.pixels.? + @as(usize, @intCast(on.min_x)) * bytes,
            .pitch = r.surface.pitch,
            .bytes = bytes,
            .format = r.surface.format,
            .keep = drawing.keepsAlpha(r.surface),
            .left = r.rect.min_x,
            .right = r.rect.max_x,
            .dy = r.dy,
            .across = across,
            .down = down,
            .columns = across.reaching(r.rect.min_x, r.rect.max_x),
            .copies = &copies,
        };
        bands.share(sys, Lay, &job, bands.Rows.of(@intCast(on.min_y), @intCast(on.max_y), r.surface.pitch), _blit.pixelsOf(on));
        drawing.grow(bound, r.rect.min_y, any);
        drawing.grow(bound, r.rect.max_y - 1, any);
    }
    return true;
}

/// Whether the size `i`, `j` is one to make: it has pixels, and is not
/// the size before it again.
fn wanted(widths: [2]i32, heights: [2]i32, i: usize, j: usize) bool {
    if (widths[i] <= 0 or heights[j] <= 0) return false;
    if (i == 1 and widths[1] == widths[0]) return false;
    if (j == 1 and heights[1] == heights[0]) return false;
    return true;
}

/// The picture made `wide` by `tall`, each pixel the one `ScalePixelArray`
/// puts at that place of a copy that size: the nearest of the source,
/// or under `RPTAG_Smooth` the ones round it mixed, the mean of what it
/// covers where the picture is made smaller.
fn make(picture: Picture, made: Made, wide: i32, tall: i32) void {
    const src = picture.area;
    const src_w = src.width();
    const src_h = src.height();
    const src_bytes = rastport.formatBits(picture.format) / 8;
    const shrinks = src_w > wide or src_h > tall;
    const wraps = picture.wraps(wide, tall);
    var y: i32 = 0;
    while (y < tall) : (y += 1) {
        const to = made.pixels + @as(usize, @intCast(y)) * made.pitch;
        const sy = src.min_y + @as(i32, @intCast(@divTrunc(@as(i64, y) * src_h, tall)));
        const row = picture.pixels + @as(usize, @intCast(sy)) * picture.pitch;
        const fy = _blit.sourceOf(y, 0, tall, src.min_y, src_h);
        const span_y = _blit.spanOf(y, 0, tall, src.min_y, src_h);
        var x: i32 = 0;
        while (x < wide) : (x += 1) {
            const pen = if (!picture.smooth) nearest: {
                const sx = src.min_x + @as(i32, @intCast(@divTrunc(@as(i64, x) * src_w, wide)));
                break :nearest rastport.unpackPen(picture.format, drawing.getPixel(row + @as(usize, @intCast(sx)) * src_bytes, src_bytes));
            } else if (shrinks)
                _blit.sampleOver(picture.pixels, picture.pitch, picture.format, src, _blit.spanOf(x, 0, wide, src.min_x, src_w), span_y)
            else if (wraps)
                sampleAround(picture, _blit.sourceOf(x, 0, wide, src.min_x, src_w), fy)
            else
                _blit.sampleBetween(picture.pixels, picture.pitch, picture.format, src, _blit.sourceOf(x, 0, wide, src.min_x, src_w), fy);
            rows.store(to + @as(usize, @intCast(x)) * 4, 4, rastport.packPen(.bgra32, pen) orelse 0);
        }
    }
}

/// A piece's rows laid from the copies made: for each row the copy down
/// that holds it, and along it every copy across that reaches into the
/// piece.
const Lay = struct {
    /// The piece's first column in the surface's row 0.
    column: [*]u8,
    pitch: u32,
    bytes: u32,
    format: PixelFormat,
    /// The surface keeps its alpha (since 0.63).
    keep: bool,
    /// The piece's columns, in the RastPort's coordinates.
    left: i32,
    right: i32,
    /// The surface's row less this is the RastPort's.
    dy: i32,
    across: Axis,
    down: Axis,
    /// The copies across that reach into the piece.
    columns: Span,
    copies: *const Copies,

    pub fn band(job: *const Lay, lo: u32, hi: u32) void {
        var s = lo;
        while (s < hi) : (s += 1) {
            const y = @as(i32, @intCast(s)) - job.dy;
            const line = job.down.holding(y) orelse continue;
            const top = job.down.start(line);
            const tall = job.down.end(line) - top;
            const out = job.column + @as(usize, s) * job.pitch;
            var column = job.columns.first;
            while (column < job.columns.end) : (column += 1) {
                const first = job.across.start(column);
                const last = job.across.end(column);
                const from_x = @max(first, job.left);
                const to_x = @min(last, job.right);
                if (to_x <= from_x) continue;
                const made = job.copies.of(last - first, tall) orelse continue;
                const in = made.pixels + @as(usize, @intCast(y - top)) * made.pitch + @as(usize, @intCast(from_x - first)) * 4;
                _blit.blendRow(out + @as(usize, @intCast(from_x - job.left)) * job.bytes, job.format, in, .bgra32, @intCast(to_x - from_x), job.keep);
            }
        }
    }
};
