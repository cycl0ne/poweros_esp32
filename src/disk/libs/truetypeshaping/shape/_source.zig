// SPDX-License-Identifier: MIT
//! What a call's shaping reaches the system and the font through: exec's
//! memory, and truetype.library for the font's tables, its glyphs and
//! their measures. `Source` is the context every callback of `Memory`
//! and `Font` gets.
//!
//! A variable font is shaped where its outline was opened: the place is
//! asked of truetype.library, a coordinate an axis, and kept here for
//! the call, for the conditions a table replaces features under. A font
//! at its default, one without axes, and one of more axes than there is
//! room for here - which truetype.library reads at its default - are
//! shaped with no place. The advances are the ones of the outline's
//! place whatever it is, and what an item of a store of deltas adds
//! there is truetype.library's to say (`VariationDelta`). So are a
//! glyph's measures in a column (`GlyphVerticalMetrics`), which a
//! truetype.library older than 1.17 does not have: with it no column is
//! set.

const sdk = @import("sdk");
const exec = sdk.exec;
const truetype = sdk.truetype;
const TrueTypeShapingBase = @import("../truetypeshaping_base.zig").TrueTypeShapingBase;
const Table = @import("_tables.zig").Table;
const _buffer = @import("_buffer.zig");
const _shape = @import("_shape.zig");

/// How many axes a font's place is kept for: as many as truetype.library
/// reads a font away from its default with.
const axis_room = 32;

pub const Source = struct {
    sb: *TrueTypeShapingBase,
    outline: *truetype.Outline,
    /// The outline's place on its axes: filled in by `font`.
    coords: [axis_room]i16 = undefined,

    /// The memory a call shapes with.
    pub fn memory(source: *Source) _buffer.Memory {
        return .{ .context = source, .allocFn = allocate, .freeFn = release };
    }

    /// The font as the shaping reads it.
    pub fn font(source: *Source) _shape.Font {
        return .{
            .gdef = tableOf(source, "GDEF"),
            .gsub = tableOf(source, "GSUB"),
            .gpos = tableOf(source, "GPOS"),
            .coords = placeOf(source),
            .context = source,
            .advanceFn = advanceOf,
            .kerningFn = kerningOf,
            .glyphFn = glyphOf,
            .boxFn = boxOf,
            .variantFn = variantOf,
            .emFn = emOf,
            .deltaFn = deltaOf,
            .columnFn = if (columnsRead(source)) columnOf else null,
        };
    }
};

/// The revision of truetype.library 1 that has `GlyphVerticalMetrics`.
const column_revision = 17;

/// Whether truetype.library reads a glyph's measures in a column: a
/// column is not set without them.
fn columnsRead(source: *Source) bool {
    const library = source.sb.truetype_base.lib();
    return library.version > truetype.TRUETYPE_VERSION or library.revision >= column_revision;
}

fn columnOf(context: *anyopaque, glyph: u32) truetype.VerticalMetrics {
    const source: *Source = @ptrCast(@alignCast(context));
    var metrics: truetype.VerticalMetrics = .{};
    _ = source.sb.truetype_base.GlyphVerticalMetrics(source.outline, glyph, &metrics);
    return metrics;
}

fn allocate(context: *anyopaque, bytes: usize) ?[*]u8 {
    const source: *Source = @ptrCast(@alignCast(context));
    const block = source.sb.sys_base.AllocVec(bytes, exec.MEMF_ANY) orelse return null;
    return @ptrCast(block);
}

fn release(context: *anyopaque, block: [*]u8) void {
    const source: *Source = @ptrCast(@alignCast(context));
    source.sb.sys_base.FreeVec(block);
}

/// The outline's place on its axes, in `source`; of no length for a
/// font at its default.
fn placeOf(source: *Source) []const i16 {
    const axes = source.sb.truetype_base.FontCoordinates(source.outline, &source.coords, axis_room);
    if (axes == 0 or axes > axis_room) return &.{};
    const coords = source.coords[0..axes];
    for (coords) |coord| {
        if (coord != 0) return coords;
    }
    return &.{};
}

fn advanceOf(context: *anyopaque, glyph: u32) i32 {
    const source: *Source = @ptrCast(@alignCast(context));
    return source.sb.truetype_base.GlyphAdvance(source.outline, glyph);
}

fn kerningOf(context: *anyopaque, left: u32, right: u32) i32 {
    const source: *Source = @ptrCast(@alignCast(context));
    return source.sb.truetype_base.Kerning(source.outline, left, right);
}

fn glyphOf(context: *anyopaque, char: u32) u32 {
    const source: *Source = @ptrCast(@alignCast(context));
    return source.sb.truetype_base.GlyphIndex(source.outline, char);
}

fn boxOf(context: *anyopaque, glyph: u32, box: *_shape.Box) bool {
    const source: *Source = @ptrCast(@alignCast(context));
    var metrics: truetype.GlyphMetrics = .{};
    if (!source.sb.truetype_base.GlyphMetrics(source.outline, glyph, &metrics)) return false;
    if (metrics.x_min == metrics.x_max and metrics.y_min == metrics.y_max) return false;
    box.* = .{ .x_min = metrics.x_min, .y_min = metrics.y_min, .x_max = metrics.x_max, .y_max = metrics.y_max };
    return true;
}

fn variantOf(context: *anyopaque, char: u32, selector: u32) u32 {
    const source: *Source = @ptrCast(@alignCast(context));
    return source.sb.truetype_base.GlyphVariant(source.outline, char, selector);
}

fn emOf(context: *anyopaque) u32 {
    const source: *Source = @ptrCast(@alignCast(context));
    var metrics: truetype.FontMetrics = .{};
    source.sb.truetype_base.FontMetrics(source.outline, &metrics);
    return metrics.units_per_em;
}

fn deltaOf(context: *anyopaque, store: []const u8, item: u32, regions: *u32) i32 {
    const source: *Source = @ptrCast(@alignCast(context));
    return source.sb.truetype_base.VariationDelta(source.outline, store.ptr, @intCast(store.len), item, regions);
}

/// The font's table of the tag `letters`; of no length when it has none.
fn tableOf(source: *Source, comptime letters: *const [4]u8) Table {
    var length: u32 = 0;
    const start = source.sb.truetype_base.FontTable(source.outline, truetype.tableTag(letters), &length) orelse return Table.none;
    return .{ .bytes = start[0..length] };
}
