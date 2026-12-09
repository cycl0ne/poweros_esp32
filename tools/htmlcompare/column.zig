// SPDX-License-Identifier: MPL-2.0
//! Text in a column of vertical text on the host, as graphics.library
//! 0.65 sets it (`RPTAG_TextOrientation`) in diskfont 1.20's sizes:
//! what htmlcompare's text seam needs of a font for its `column` and
//! `drawColumn`, kept apart from the tool so that its tests run with
//! `./zig build test`.
//!
//! A text is cut into the stretches that stand upright and those turned
//! with the line by graphics' own code (`cut`, `host_rom`'s
//! `graphics_column`, src/rom/libs/graphics/text/_column.zig), so the
//! host and the machine cut a text alike, by what the unicode.library
//! laid out on the host says of each character. A cluster of vertical
//! orientation Tr stands upright where its font has a form of it for a
//! column (`hasForm`), as graphics asks a font's hook. An upright
//! stretch of a font a size of which shapes its text (`shapes`) is
//! shaped down the column by truetypeshaping's code (`shapeDown`,
//! `TTS_TOP_TO_BOTTOM`) with
//! truetype's measures of a glyph in a column; one of a font that does
//! not stands each cluster in a cell (`cell`). A stretch turned with the
//! line is the line's text, its baseline off the column's middle line by
//! `rise` for a mixed or upright column; `turned` puts a glyph drawn on
//! the line onto the column.

const std = @import("std");
const sdk = @import("sdk");
const tt = @import("truetype");
const shaping = @import("shaping");
const host_rom = @import("host_rom");
const cutting = host_rom.graphics_column;
const tts = sdk.truetypeshaping;
const truetype = sdk.truetype;
const vector = sdk.vector;
const utf8 = sdk.utility.utf8;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;

pub const Orientation = cutting.Orientation;
pub const Stretch = cutting.Stretch;
/// The stretches of a text, as graphics cuts it, by what the
/// unicode.library handed it says of each character:
/// `context.columnForm` answers for a cluster of vertical orientation
/// Tr.
pub const cut = cutting.cut;
pub const cell = cutting.cell;

/// How far a line turned into a mixed or upright column has its
/// baseline left of the column's middle line - right of it for a column
/// read up -, in 64ths of a pixel, from the line's ascent and descent in
/// 64ths: graphics' `_column.rise` of them in whole pixels. A sideways
/// column has its baseline on the point.
pub fn shiftOf(orientation: Orientation, ascent: i32, descent: i32) i32 {
    if (!orientation.centred()) return 0;
    return -cutting.rise(@divFloor(ascent, 64), @divFloor(descent, 64)) * 64;
}

/// Whether a size made of `font` shapes its text, as diskfont.library
/// makes one: the outline has a `GSUB`, `GPOS` or `kern` table. One that
/// does not has no form for a column, and its upright clusters stand in
/// cells.
pub fn shapes(font: *const tt.outline.Font) bool {
    for ([_]*const [4]u8{ "GSUB", "GPOS", "kern" }) |letters| {
        const table = tt.outline.findTableByTag(font, truetype.tableTag(letters)) orelse continue;
        if (table.len != 0) return true;
    }
    return false;
}

/// How a font's text is shaped down a column: its features and its
/// language, as across, where the shaping takes its memory from, and
/// the unicode.library it asks what each character is.
pub const Down = struct {
    unicode_base: *UnicodeBase,
    memory: shaping.buffer.Memory,
    features: []const tts.Feature = &.{},
    language: u32 = tts.TTS_LANGUAGE_DEFAULT,
};

/// `text` shaped down a column in `font` by truetypeshaping's code, as
/// diskfont 1.20's sizes shape a stretch graphics sets upright
/// (`TEXTDIR_TOP_TO_BOTTOM`): the font's forms for a column, each
/// advance down the column, and each glyph's offsets from the point on
/// the column's middle line at the top of its place - right, and up -,
/// in the font's units, in the order read. The font is read as
/// truetype.library reads it for the shaping: its glyphs' boxes, its
/// em, and their measures in a column (`GlyphVerticalMetrics`). Null
/// without the memory, or where the shaping refuses the text.
pub fn shapeDown(font: *const tt.outline.Font, down: Down, text: []const u8, allocator: std.mem.Allocator) ?[]tts.ShapedGlyph {
    const context: *anyopaque = @ptrCast(@constCast(font));
    const request: shaping.text.Text = .{
        .unicode_base = down.unicode_base,
        .memory = down.memory,
        .font = .{
            .gdef = .{ .bytes = tableOf(font, "GDEF") },
            .gsub = .{ .bytes = tableOf(font, "GSUB") },
            .gpos = .{ .bytes = tableOf(font, "GPOS") },
            .context = context,
            .advanceFn = advanceIn,
            .kerningFn = kerningIn,
            .glyphFn = glyphIn,
            .boxFn = boxIn,
            .variantFn = variantIn,
            .emFn = emIn,
            .columnFn = columnIn,
        },
        .bytes = text,
        .down = true,
        .language = down.language,
        .features = down.features,
    };
    var room: usize = text.len + 8;
    while (true) {
        const glyphs = allocator.alloc(tts.ShapedGlyph, room) catch return null;
        var run = tts.ShapedRun{ .glyphs = glyphs.ptr, .room = @intCast(glyphs.len) };
        const answer = shaping.text.shapeText(&request, &run);
        if (answer == tts.TTS_OK and run.count <= glyphs.len) return fitted(allocator, glyphs, run.count);
        allocator.free(glyphs);
        if (answer != tts.TTSERR_ROOM or run.count <= room) return null;
        room = run.count;
    }
}

/// The first `count` of `glyphs`, in a block as long as they are, which
/// the caller frees.
fn fitted(allocator: std.mem.Allocator, glyphs: []tts.ShapedGlyph, count: usize) ?[]tts.ShapedGlyph {
    if (count == glyphs.len) return glyphs;
    if (count != 0 and allocator.resize(glyphs, count)) return glyphs[0..count];
    defer allocator.free(glyphs);
    return allocator.dupe(tts.ShapedGlyph, glyphs[0..count]) catch null;
}

/// Whether `font` has a form of `cluster` for a column, as graphics
/// 0.65 asks a font's hook (`_shaped.Forms`): the cluster shaped down a
/// column, a glyph that is not the one of the character it stands for -
/// which diskfont names by its number - is the form. A font a size of
/// which does not shape its text has none.
pub fn hasForm(font: *const tt.outline.Font, down: Down, cluster: []const u8, allocator: std.mem.Allocator) bool {
    if (!shapes(font)) return false;
    const glyphs = shapeDown(font, down, cluster, allocator) orelse return false;
    defer allocator.free(glyphs);
    for (glyphs) |glyph| {
        if (glyph.glyph == 0) continue;
        if (glyph.cluster >= cluster.len) return true;
        const char = utf8.read(cluster[glyph.cluster..]).char;
        if (tt.outline.glyphIndex(font, char) != glyph.glyph) return true;
    }
    return false;
}

/// Where a column lies: its point, and how a line is turned onto it.
pub const Turn = struct {
    /// The point: on the column's middle line - or, sideways, on the
    /// turned baseline -, where the text starts.
    x: f32,
    y: f32,
    /// Read up (`TEXTORIENT_SIDEWAYS_LEFT`): the line turned
    /// counter-clockwise; else clockwise, read down.
    up: bool,
    /// The turned baseline right of the point - left of it, read up -,
    /// in pixels (`shiftOf`).
    shift: f32 = 0,

    /// `m`, which draws a glyph on a line whose point is at 0, 0 - x
    /// along it, y down from its baseline -, drawing it on the column:
    /// along the line is down the column (up, read up), down from the
    /// baseline is to the left of it (to the right).
    pub fn turned(turn: Turn, m: vector.Matrix) vector.Matrix {
        if (turn.up) {
            const x = turn.x - turn.shift;
            return .{ .a = m.b, .b = -m.a, .c = m.d, .d = -m.c, .e = x + m.f, .f = turn.y - m.e };
        }
        const x = turn.x + turn.shift;
        return .{ .a = -m.b, .b = m.a, .c = -m.d, .d = m.c, .e = x - m.f, .f = turn.y + m.e };
    }

    /// Where a glyph standing upright has its origin: `along` the
    /// column from the point - down it, or up for one read up - and
    /// `right` of its middle line, in pixels.
    pub fn upright(turn: Turn, along: f32, right: f32) vector.Point {
        return .{ .x = turn.x + right, .y = if (turn.up) turn.y - along else turn.y + along };
    }
};

fn tableOf(font: *const tt.outline.Font, comptime letters: *const [4]u8) []const u8 {
    const table = tt.outline.findTableByTag(font, truetype.tableTag(letters)) orelse return &.{};
    return (font.data + table.at)[0..table.len];
}

fn fontIn(context: *anyopaque) *const tt.outline.Font {
    return @ptrCast(@alignCast(context));
}
fn advanceIn(context: *anyopaque, glyph: u32) i32 {
    return tt.outline.advanceOf(fontIn(context), glyph);
}
fn kerningIn(context: *anyopaque, left: u32, right: u32) i32 {
    return tt.outline.kerningOf(fontIn(context), left, right);
}
fn glyphIn(context: *anyopaque, char: u32) u32 {
    return tt.outline.glyphIndex(fontIn(context), char);
}
fn variantIn(context: *anyopaque, char: u32, selector: u32) u32 {
    return tt.outline.glyphVariant(fontIn(context), char, selector);
}
fn emIn(context: *anyopaque) u32 {
    return fontIn(context).units_per_em;
}

/// A glyph's box as truetype.library's `GlyphMetrics` has it; false for
/// one of no ink.
fn boxIn(context: *anyopaque, glyph: u32, box: *shaping.shape.Box) bool {
    const font = fontIn(context);
    if (glyph >= font.glyph_count) return false;
    const b = tt.outline.boxOf(font, glyph);
    if (b[0] == b[2] and b[1] == b[3]) return false;
    box.* = .{ .x_min = b[0], .y_min = b[1], .x_max = b[2], .y_max = b[3] };
    return true;
}

/// A glyph's measures in a column, as truetype.library's
/// `GlyphVerticalMetrics` answers them: its box read only where the
/// font needs it (truetype 1.20, `needsBox`) - a glyph of cubic curves
/// is run for its box.
fn columnIn(context: *anyopaque, glyph: u32) truetype.VerticalMetrics {
    const font = fontIn(context);
    if (glyph >= font.glyph_count) return .{};
    var box: truetype.GlyphMetrics = .{ .advance = tt.outline.advanceOf(font, glyph) };
    if (tt.vertical.needsBox(font)) {
        const b = tt.outline.boxOf(font, glyph);
        box.left_bearing = tt.outline.leftBearingOf(font, glyph);
        box.x_min = b[0];
        box.y_min = b[1];
        box.x_max = b[2];
        box.y_max = b[3];
    }
    const measures: truetype.FontMetrics = .{ .units_per_em = font.units_per_em, .ascender = font.ascender, .descender = font.descender };
    return tt.vertical.measure(font, glyph, &box, &measures);
}

// --- tests ------------------------------------------------------------------------------

const testing = std.testing;
const test_options = @import("test_options");

/// unicode.library laid out on the host, as htmlcompare lays it out:
/// what the cut and the shaping ask of each character.
var unicode_block: [host_rom.unicode.host_size]u8 align(8) = undefined;
fn unicodeBase() *UnicodeBase {
    return host_rom.unicode.makeOnHost(&unicode_block);
}

/// Memory for the shaping, from the testing allocator: each block's
/// length kept in the 16 bytes before it.
const Lender = struct {
    fn memory() shaping.buffer.Memory {
        return .{ .context = @ptrCast(@constCast(&lender_context)), .allocFn = lend, .freeFn = giveBack };
    }
    var lender_context: u8 = 0;
    fn lend(_: *anyopaque, bytes: usize) ?[*]u8 {
        const block = testing.allocator.alignedAlloc(u8, .@"16", bytes + 16) catch return null;
        std.mem.writeInt(usize, block[0..@sizeOf(usize)], bytes, .little);
        return block.ptr + 16;
    }
    fn giveBack(_: *anyopaque, block: [*]u8) void {
        const start: [*]align(16) u8 = @alignCast(block - 16);
        const bytes = std.mem.readInt(usize, start[0..@sizeOf(usize)], .little);
        testing.allocator.free(start[0 .. bytes + 16]);
    }
};

/// A font of the fetched ones (scripts/fetch-fonts.sh), the `index`th of
/// its file; the test skips without them.
fn fetched(path: []const u8, index: u32, font: *tt.outline.Font) ![]u8 {
    if (test_options.fonts_dir.len == 0) return error.SkipZigTest;
    var buffer: [512]u8 = undefined;
    const full = try std.fmt.bufPrint(&buffer, "{s}/{s}", .{ test_options.fonts_dir, path });
    const bytes = std.Io.Dir.cwd().readFileAlloc(testing.io, full, testing.allocator, .limited(64 << 20)) catch |err| switch (err) {
        error.FileNotFound => return error.SkipZigTest,
        else => return err,
    };
    errdefer testing.allocator.free(bytes);
    if (!tt.outline.open(font, bytes.ptr, @intCast(bytes.len), index, null, 0)) return error.NotAFont;
    return bytes;
}

/// What `cut` asks, answered by a font.
const Forms = struct {
    font: *const tt.outline.Font,
    unicode_base: *UnicodeBase,

    pub fn columnForm(forms: *Forms, cluster: []const u8) bool {
        return hasForm(forms.font, .{ .unicode_base = forms.unicode_base, .memory = Lender.memory() }, cluster, testing.allocator);
    }
};

test "a column in Noto Sans CJK: its forms for one, advances down it, its stretches cut as graphics cuts them" {
    var font: tt.outline.Font = undefined;
    const bytes = try fetched("noto/NotoSansCJK-Regular.ttc", 0, &font);
    defer testing.allocator.free(bytes);
    try testing.expect(shapes(&font));
    const ub = unicodeBase();
    const down = Down{ .unicode_base = ub, .memory = Lender.memory() };

    // The long vowel mark and the full-width bracket (Tr) have forms
    // for a column; an ideograph (U) and a Latin letter (R) have none.
    try testing.expect(hasForm(&font, down, "\u{30FC}", testing.allocator));
    try testing.expect(hasForm(&font, down, "\u{FF08}", testing.allocator));
    try testing.expect(!hasForm(&font, down, "\u{6F22}", testing.allocator));
    try testing.expect(!hasForm(&font, down, "a", testing.allocator));

    // Down the column each glyph moves the point an em, and its origin
    // is half its advance across left of the middle line, below the top
    // of its place.
    const glyphs = shapeDown(&font, down, "\u{6F22}\u{30FC}", testing.allocator) orelse return error.NotShaped;
    defer testing.allocator.free(glyphs);
    try testing.expectEqual(@as(usize, 2), glyphs.len);
    for (glyphs) |glyph| {
        try testing.expectEqual(@as(i32, @intCast(font.units_per_em)), glyph.advance);
        try testing.expectEqual(-@divFloor(tt.outline.advanceOf(&font, glyph.glyph), 2), glyph.x_offset);
        try testing.expect(glyph.y_offset < 0 and glyph.y_offset > -@as(i32, @intCast(font.units_per_em)));
    }
    try testing.expectEqual(tt.outline.glyphIndex(&font, 0x6F22), glyphs[0].glyph);
    try testing.expect(glyphs[1].glyph != tt.outline.glyphIndex(&font, 0x30FC));
    try testing.expectEqual(@as(u32, 3), glyphs[1].cluster);

    // A mixed text cut: the kana and the mark upright, the Latin word
    // turned, the bracket upright for its form; turned whole in a
    // sideways column.
    const text = "\u{304B}\u{30FC}abc\u{FF08}\u{6F22}";
    var forms = Forms{ .font = &font, .unicode_base = ub };
    var stretches = cut(ub, text, .mixed, &forms);
    const want = [_]Stretch{
        .{ .start = 0, .end = 6, .upright = true },
        .{ .start = 6, .end = 9, .upright = false },
        .{ .start = 9, .end = text.len, .upright = true },
    };
    for (want) |stretch| try testing.expectEqual(stretch, stretches.next().?);
    try testing.expect(stretches.next() == null);
    var sideways = cut(ub, text, .sideways, &forms);
    try testing.expectEqual(Stretch{ .start = 0, .end = text.len, .upright = false }, sideways.next().?);
    try testing.expect(sideways.next() == null);
}

test "a column in Liberation Sans: shaped down it without vertical metrics - the line's height an advance, the glyph centred in its place" {
    var font: tt.outline.Font = undefined;
    const bytes = try fetched("liberation-fonts-ttf-2.1.5/LiberationSans-Regular.ttf", 0, &font);
    defer testing.allocator.free(bytes);
    try testing.expect(shapes(&font));
    const ub = unicodeBase();
    const glyphs = shapeDown(&font, .{ .unicode_base = ub, .memory = Lender.memory() }, "A", testing.allocator) orelse return error.NotShaped;
    defer testing.allocator.free(glyphs);
    try testing.expectEqual(@as(usize, 1), glyphs.len);
    const height = font.ascender - font.descender;
    try testing.expectEqual(height, glyphs[0].advance);
    const box = tt.outline.boxOf(&font, glyphs[0].glyph);
    try testing.expectEqual(-(box[3] + @divFloor(height - (box[3] - box[1]), 2)), glyphs[0].y_offset);
    try testing.expect(!hasForm(&font, .{ .unicode_base = ub, .memory = Lender.memory() }, "(", testing.allocator));
}

test "a line turned onto a column: down it clockwise, up it the other way; the baseline off the middle line for a mixed one" {
    // A glyph's pixel one right of the line's point and two above its
    // baseline: clockwise, a row down and two columns right of the
    // turned baseline; read up, a row up and two to its left.
    const m = vector.Matrix{ .a = 1, .d = -1, .e = 1 };
    const down = Turn{ .x = 10, .y = 20, .up = false, .shift = -3 };
    const p = down.turned(m).apply(.{ .x = 0, .y = 2 });
    try testing.expectEqual(vector.Point{ .x = 9, .y = 21 }, p);
    const up = Turn{ .x = 10, .y = 20, .up = true, .shift = -3 };
    const q = up.turned(m).apply(.{ .x = 0, .y = 2 });
    try testing.expectEqual(vector.Point{ .x = 11, .y = 19 }, q);
    try testing.expectEqual(vector.Point{ .x = 7, .y = 25 }, down.upright(5, -3));
    try testing.expectEqual(vector.Point{ .x = 7, .y = 15 }, up.upright(5, -3));

    // A line 15 pixels above its baseline and 5 below: its baseline 5
    // left of the middle of a mixed column, on the point of a sideways
    // one.
    try testing.expectEqual(@as(i32, -5 * 64), shiftOf(.mixed, 15 * 64, 5 * 64));
    try testing.expectEqual(@as(i32, -5 * 64), shiftOf(.upright, 15 * 64, 5 * 64));
    try testing.expectEqual(@as(i32, 0), shiftOf(.sideways, 15 * 64, 5 * 64));
    try testing.expectEqual(@as(i32, 0), shiftOf(.sideways_left, 15 * 64, 5 * 64));
}
