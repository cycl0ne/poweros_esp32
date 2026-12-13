// SPDX-License-Identifier: MIT
//! The glyphs of a face drawn bolder than its outline (since 1.25,
//! `DFA_Embolden`), rendered here and not by truetype.library, which
//! has no call for it: the glyph's outline read (`GlyphSegments`), its
//! points put where truetype.library puts them at the size - the
//! baseline, the small letters' and the capitals' heights on rows'
//! edges (`_embolden.Fit`) -, the outline grown by half Skia's pen
//! (`_embolden.embolden`) and filled by the area of each pixel inside
//! it, as truetype.library fills one. The advance is the one
//! truetype.library gives the glyph at the size, so a face drawn
//! bolder takes the room its plain self takes.
//!
//! It runs in the size's `render` hook (`_font.makeGlyph`), on the task
//! that draws, and waits for nothing: what it renders in it allocates
//! and gives back, and the outline is the record's.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const truetype = sdk.truetype;
const vector = sdk.vector;
const fontimage = graphics.fontimage;
const TrueTypeBase = sdk.interface.truetype.TrueTypeBase;
const ExecBase = sdk.interface.exec.ExecBase;
const _font = @import("_font.zig");
const _embolden = @import("_embolden.zig");
const P = _embolden.P;

/// `record`, a size of `outline` made at its `size`, set to be drawn
/// bolder: the half pen at its em, where its points go, and the room a
/// glyph's outline is read into. A font without outlines - one of
/// pictures - is drawn as it is (`segment_room` 0), though it is
/// described as asked.
pub fn setUp(tb: *TrueTypeBase, record: *_font.DiskFont, outline: *truetype.Outline) void {
    var metrics = truetype.FontMetrics{};
    tb.FontMetrics(outline, &metrics);
    const outlined = hasOutlines(tb, outline);
    const heights = [2]i32{
        fitHeight(tb, outline, outlined, metrics.x_height, 'x'),
        fitHeight(tb, outline, outlined, metrics.cap_height, 'H'),
    };
    const fit = _embolden.Fit.of(metrics.units_per_em, metrics.ascender, metrics.descender, heights, record.size) orelse {
        // A line truetype.library renders nothing at: drawn as it is.
        record.bolder = 1;
        return;
    };
    const em = fit.factor * @as(f32, @floatFromInt(metrics.units_per_em));
    record.fit = fit;
    record.bolder = @max(_embolden.penOf(em) / 2, 1.0 / 1024.0);
    if (outlined) record.segment_room = .{ @max(metrics.most_verbs, 4), @max(metrics.most_points, 4) };
}

/// A height truetype.library fits to the rows: what the font says, or
/// for a font that says nothing the top of the box of `letter` - none
/// for a font of no outlines, or one whose glyphs have deltas (`gvar`).
fn fitHeight(tb: *TrueTypeBase, outline: *truetype.Outline, outlined: bool, given: i32, letter: u32) i32 {
    if (given > 0) return given;
    if (!outlined or hasTable(tb, outline, "gvar")) return 0;
    const glyph = tb.GlyphIndex(outline, letter);
    if (glyph == 0) return 0;
    var box = truetype.GlyphMetrics{};
    if (!tb.GlyphMetrics(outline, glyph, &box)) return 0;
    return @max(box.y_max, 0);
}

fn hasOutlines(tb: *TrueTypeBase, outline: *truetype.Outline) bool {
    return hasTable(tb, outline, "glyf") or hasTable(tb, outline, "CFF ") or hasTable(tb, outline, "CFF2");
}

fn hasTable(tb: *TrueTypeBase, outline: *truetype.Outline, name: *const [4]u8) bool {
    var length: u32 = 0;
    return tb.FontTable(outline, truetype.tableTag(name), &length) != null and length != 0;
}

/// Glyph `number` of the record's outline rendered bolder into the
/// request, as `RenderGlyph` answers - `GLYPH_OK`, `GLYPH_ROOM` with the
/// bytes it needs, `GLYPH_LATER` without the memory to render in. A
/// glyph whose outline cannot be read, or reaches further from its
/// origin than sixteen lines, is one of no ink, with its advance.
pub fn render(sys: *ExecBase, tb: *TrueTypeBase, record: *const _font.DiskFont, outline: *truetype.Outline, number: u32, request: *graphics.GlyphRequest) usize {
    const fit = record.fit;
    request.kind = .alpha4;
    request.size = 0;
    request.glyph = .{ .advance = @intCast(@max(-32767, fit.advanceOf(tb.GlyphAdvance(outline, number)))) };

    // The outline, in the room the font says its largest glyph takes;
    // a glyph of cubic curves larger than that read again into what it
    // says it needs.
    var read = Read.of(sys, record.segment_room[0], record.segment_room[1]) orelse return graphics.GLYPH_LATER;
    defer read.free(sys);
    var answer = tb.GlyphSegments(outline, number, &read.segments);
    if (answer == truetype.TRUETYPEERR_ROOM) {
        const larger = Read.of(sys, read.segments.verb_count, read.segments.point_count) orelse return graphics.GLYPH_LATER;
        read.free(sys);
        read = larger;
        answer = tb.GlyphSegments(outline, number, &read.segments);
    }
    switch (answer) {
        truetype.TRUETYPE_OK => {},
        truetype.TRUETYPEERR_NOMEM => return graphics.GLYPH_LATER,
        else => return graphics.GLYPH_OK,
    }
    const verbs = read.segments.verbs[0..read.segments.verb_count];
    if (verbs.len == 0) return graphics.GLYPH_OK;

    // Its points in pixels, then its lines, then those grown.
    const point_count = read.segments.point_count;
    const room = _embolden.roomOf(verbs);
    const flat_points = room.points / 2;
    const bytes = (@as(u64, point_count) + flat_points + room.points) * @sizeOf(P) + 2 * @as(u64, room.ends) * @sizeOf(u32);
    if (bytes > ~@as(u32, 0)) return graphics.GLYPH_OK;
    const work_memory = sys.AllocVec(@intCast(bytes), exec.MEMF_ANY) orelse return graphics.GLYPH_LATER;
    defer sys.FreeVec(work_memory);
    const all: [*]P = @ptrCast(@alignCast(work_memory));
    const mapped = all[0..point_count];
    const ends: [*]u32 = @ptrCast(@alignCast(all + point_count + flat_points + room.points));
    for (read.segments.points[0..point_count], mapped) |p, *q| q.* = fit.at(p.x, p.y);
    var flat = _embolden.Polygons{ .points = all[point_count..][0..flat_points], .ends = ends[0..room.ends] };
    _embolden.flatten(verbs, mapped, &flat);
    var grown = _embolden.Polygons{ .points = all[point_count + flat_points ..][0..room.points], .ends = ends[room.ends..][0..room.ends] };
    _embolden.embolden(&flat, record.bolder, &grown);
    const box = _embolden.boxOf(&grown, fit.reach) orelse return graphics.GLYPH_OK;

    const area_bytes = _embolden.areaRoom(box) * @sizeOf(f32);
    if (area_bytes > ~@as(u32, 0)) return graphics.GLYPH_OK;
    const area_memory = sys.AllocVec(@intCast(area_bytes), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return graphics.GLYPH_LATER;
    defer sys.FreeVec(area_memory);
    const acc: [*]f32 = @ptrCast(@alignCast(area_memory));
    const ink = _embolden.fill(&grown, box, acc[0..@intCast(_embolden.areaRoom(box))]);
    if (ink.width == 0) return graphics.GLYPH_OK;

    const pitch = fontimage.pitchOf(.alpha4, ink.width);
    request.glyph = .{
        .width = @intCast(ink.width),
        .rows = @intCast(ink.rows),
        .top = @intCast(box.top + ink.top),
        .left = @intCast(box.left + ink.left),
        .advance = request.glyph.advance,
        .pitch = @intCast(pitch),
    };
    request.size = pitch * ink.rows;
    if (request.size > request.room) return graphics.GLYPH_ROOM;
    _embolden.packAlpha4(acc[0..@intCast(_embolden.areaRoom(box))], box, ink, request.pixels, pitch);
    return graphics.GLYPH_OK;
}

/// The room a glyph's outline is read into: its points first, then its
/// verbs.
const Read = struct {
    memory: *anyopaque,
    segments: truetype.Segments,

    fn of(sys: *ExecBase, verbs: u32, points: u32) ?Read {
        const point_bytes = @as(u64, points) * @sizeOf(vector.Point);
        const bytes = point_bytes + verbs;
        if (bytes > ~@as(u32, 0)) return null;
        const memory = sys.AllocVec(@intCast(bytes), exec.MEMF_ANY) orelse return null;
        const base: [*]u8 = @ptrCast(memory);
        return .{
            .memory = memory,
            .segments = .{
                .verbs = base + @as(usize, @intCast(point_bytes)),
                .points = @ptrCast(@alignCast(base)),
                .verb_room = verbs,
                .point_room = points,
            },
        };
    }

    fn free(read: *Read, sys: *ExecBase) void {
        sys.FreeVec(read.memory);
    }
};
