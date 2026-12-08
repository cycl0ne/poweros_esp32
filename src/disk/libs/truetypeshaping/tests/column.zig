// SPDX-License-Identifier: MIT
//! Host tests of a run set upright in a column (`TTS_TOP_TO_BOTTOM`), on
//! tables built here: the advances down the column and the offsets to
//! each glyph's own origin, `GPOS`'s lookups down the page, `vert` looked
//! up under any script, the features a text in a column is shaped with,
//! the forms Unicode has for a column, and marks set without `GPOS`.
//!
//! The fonts say every glyph's measures in a column (harness.zig): an
//! advance of 1000 down it, the origin 500 to the right of the glyph's
//! own and 880 above it, but for the glyphs a test lists.

const std = @import("std");
const tts = @import("sdk").truetypeshaping;
const layout = @import("layout.zig");
const subtables = @import("subtables.zig");
const harness = @import("harness.zig");

const File = layout.File;
const shape = harness.shape;
const shapeText = harness.shapeText;
const testing = std.testing;
const X_PLACEMENT = subtables.X_PLACEMENT;
const Y_PLACEMENT = subtables.Y_PLACEMENT;
const X_ADVANCE = subtables.X_ADVANCE;
const Y_ADVANCE = subtables.Y_ADVANCE;

/// Every glyph's place before `GPOS`: from the column's point, left by
/// its origin's 500 and down by its 880.
const point: [2]i32 = .{ -500, -880 };

/// A `GPOS` of one feature with one lookup of one subtable.
fn gposOf(file: *File, kind: u16, flags: u16, subtable: []const u8) []const u8 {
    layout.tableOfOne(file, &.{.{ .kind = kind, .flags = flags, .subtables = &.{subtable} }});
    return file.written();
}

/// 5 and 6 are base glyphs, 50 and 51 are marks.
const kinds = [_]layout.InClass{
    .{ .glyph = 5, .class = 1 },
    .{ .glyph = 6, .class = 1 },
    .{ .glyph = 50, .class = 3 },
    .{ .glyph = 51, .class = 3 },
};

test "a run in a column: each glyph's advance down it, and the way to its own origin" {
    const column: harness.Column = .{ .glyphs = &.{ .{ 6, 600, 300, 700 }, .{ 7, 1200, 450, 1000 } } };
    const run = shape(.{}, &.{ 5, 6, 7 }, .{ .down = true, .column = column });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 5, 6, 7 });
    try run.expectClusters(&.{ 0, 1, 2 });
    try run.expectAdvances(&.{ 1000, 600, 1200 });
    try run.expectOffsets(&.{ point, .{ -300, -700 }, .{ -450, -1000 } });
    // The same in a line: the horizontal advances, no offsets.
    const line = shape(.{}, &.{ 5, 6, 7 }, .{ .column = column });
    try line.expectAdvances(&.{ 1000, 1000, 1000 });
    try line.expectOffsets(&.{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } });
}

test "a font that does not say its glyphs in a column sets no column" {
    const run = shape(.{}, &.{ 5, 6 }, .{ .down = true, .column = .{ .said = false } });
    try testing.expectEqual(tts.TTSERR_DIRECTION, run.result);
    const text = shapeText(.{}, "ab", .{ .down = true, .column = .{ .said = false } });
    try testing.expectEqual(tts.TTSERR_DIRECTION, text.result);
    try testing.expectEqual(@as(u32, 0xDEAD), text.count);
    // A line is set as ever.
    try testing.expectEqual(tts.TTS_OK, shape(.{}, &.{ 5, 6 }, .{ .column = .{ .said = false } }).result);
}

test "single positioning in a column: the advance down the page, not the one across" {
    var subtable: File = .{};
    subtables.positionAll(&subtable, &.{5}, X_PLACEMENT | Y_PLACEMENT | X_ADVANCE | Y_ADVANCE, &.{ 10, 20, -30, -200 });
    var file: File = .{};
    const gpos = gposOf(&file, 1, 0, subtable.written());
    const run = shape(.{ .gpos = gpos }, &.{ 5, 6 }, .{ .down = true });
    try run.expectAdvances(&.{ 800, 1000 });
    try run.expectOffsets(&.{ .{ -490, -860 }, point });
    // In a line the other way round.
    const line = shape(.{ .gpos = gpos }, &.{ 5, 6 }, .{});
    try line.expectAdvances(&.{ 970, 1000 });
    try line.expectOffsets(&.{ .{ 10, 20 }, .{ 0, 0 } });
}

test "pair positioning in a column: the first glyph's advance down the page" {
    var subtable: File = .{};
    subtables.pairs(&subtable, &.{5}, X_ADVANCE | Y_ADVANCE, Y_PLACEMENT, &.{
        &.{.{ .second = 6, .values = &.{ -40, -100, 30 } }},
    });
    var file: File = .{};
    const run = shape(.{ .gpos = gposOf(&file, 2, 0, subtable.written()) }, &.{ 5, 6, 6 }, .{ .down = true });
    try run.expectAdvances(&.{ 900, 1000, 1000 });
    try run.expectOffsets(&.{ point, .{ -500, -850 }, point });
}

const joints = [_]subtables.Joint{
    .{ .exit = .{ .x = 600, .y = 100 } },
    .{ .entry = .{ .x = 50, .y = 300 }, .exit = .{ .x = 500, .y = 0 } },
};

test "cursive attachment in a column: the anchors meet down it, the later glyph follows across" {
    var subtable: File = .{};
    subtables.cursive(&subtable, &.{ 5, 6 }, &joints);
    var file: File = .{};
    const gpos = gposOf(&file, 3, 0, subtable.written());
    // The earlier glyph's exit is 780 under the point, so its advance;
    // the later one's entry, 300 over its origin, lies on the new point,
    // and its exit 300 under it. Across, the later glyph's origin moves
    // so that its entry stands where the earlier one's exit does.
    const two = shape(.{ .gpos = gpos }, &.{ 5, 6 }, .{ .down = true });
    try two.expectAdvances(&.{ 780, 420 });
    try two.expectOffsets(&.{ point, .{ 50, -300 } });
    const three = shape(.{ .gpos = gpos }, &.{ 5, 6, 6 }, .{ .down = true });
    try three.expectAdvances(&.{ 780, 300, 420 });
    try three.expectOffsets(&.{ point, .{ 50, -300 }, .{ 500, -300 } });
}

test "cursive attachment in a column: with the lookup's flag the earlier glyph follows the later" {
    var subtable: File = .{};
    subtables.cursive(&subtable, &.{ 5, 6 }, &joints);
    var file: File = .{};
    const gpos = gposOf(&file, 3, 0x0001, subtable.written());
    const two = shape(.{ .gpos = gpos }, &.{ 5, 6 }, .{ .down = true });
    try two.expectAdvances(&.{ 780, 420 });
    try two.expectOffsets(&.{ .{ -1050, -880 }, .{ -500, -300 } });
}

const marks = [_]subtables.Mark{
    .{ .class = 0, .anchor = .{ .x = 100, .y = 0 } },
    .{ .class = 1, .anchor = .{ .x = 200, .y = -50 } },
};

test "mark-to-base attachment in a column: from the glyph's origin, the advances between above the mark" {
    var gdef: File = .{};
    layout.gdef(&gdef, .{ .kinds = &kinds });
    var subtable: File = .{};
    subtables.markToBase(&subtable, &.{ 50, 51 }, &marks, &.{5}, 2, &.{
        &.{ .{ .x = 300, .y = 700 }, .{ .x = 250, .y = -100 } },
    });
    var file: File = .{};
    const tables: harness.Tables = .{ .gdef = gdef.written(), .gpos = gposOf(&file, 4, 0, subtable.written()) };
    // The mark's origin is the glyph's, 500 left and 880 down, and 200
    // right and 700 up by the anchors; its point is the glyph's advance
    // further down.
    const one = shape(tables, &.{ 5, 50 }, .{ .down = true });
    try one.expectAdvances(&.{ 1000, 1000 });
    try one.expectOffsets(&.{ point, .{ -300, 820 } });
    // A second mark is two advances down.
    const two = shape(tables, &.{ 5, 50, 51 }, .{ .down = true });
    try two.expectOffsets(&.{ point, .{ -300, 820 }, .{ -450, 1070 } });
    // A mark with nothing to sit on keeps its own place.
    try shape(tables, &.{ 50, 5 }, .{ .down = true }).expectOffsets(&.{ point, point });
}

test "mark-to-mark attachment in a column: the upper mark takes in the lower one's place" {
    var gdef: File = .{};
    layout.gdef(&gdef, .{ .kinds = &kinds });
    var on_base: File = .{};
    subtables.markToBase(&on_base, &.{50}, marks[0..1], &.{5}, 1, &.{&.{.{ .x = 300, .y = 700 }}});
    var on_mark: File = .{};
    subtables.markToBase(&on_mark, &.{51}, &.{.{ .class = 0, .anchor = .{ .x = 10, .y = 0 } }}, &.{50}, 1, &.{&.{.{ .x = 20, .y = 300 }}});
    var file: File = .{};
    layout.tableOfOne(&file, &.{
        .{ .kind = 4, .subtables = &.{on_base.written()} },
        .{ .kind = 6, .subtables = &.{on_mark.written()} },
    });
    const tables: harness.Tables = .{ .gdef = gdef.written(), .gpos = file.written() };
    // The upper mark's origin: the lower one's, 10 right and 300 up.
    const run = shape(tables, &.{ 5, 50, 51 }, .{ .down = true });
    try run.expectOffsets(&.{ point, .{ -300, 820 }, .{ -290, 2120 } });
}

/// A `GSUB` of the scripts `scripts`, each of whose default languages
/// lists the features of the numbers its entry names, with a feature
/// for each of `tags` - the feature of number n holding the one lookup
/// n - and the lookups `lookups`.
fn gsubOf(file: *File, scripts: []const layout.Script, comptime tags: []const *const [4]u8, lookups: []const layout.Lookup) []const u8 {
    const numbers = comptime made: {
        var list: [tags.len][1]u16 = undefined;
        for (&list, 0..) |*entry, index| entry[0] = index;
        break :made list;
    };
    var features: [tags.len]layout.Feature = undefined;
    for (tags, 0..) |tag, index| features[index] = .{ .tag = tag, .lookups = &numbers[index] };
    layout.tableOf(file, scripts, &features, lookups);
    return file.written();
}

/// The ideographic comma and full stop, and their forms for a column.
const comma = 0x3001;
const stop = 0x3002;
const comma_down = 0xFE11;
const stop_down = 0xFE12;

test "vert is looked for under any script where the text's script has none" {
    var comma_turned: File = .{};
    subtables.singleList(&comma_turned, &.{comma}, &.{comma_down});
    const lookups = [_]layout.Lookup{.{ .kind = 1, .subtables = &.{comma_turned.written()} }};
    // The text is of kana; the table lists `vert` for the ideographs alone.
    var file: File = .{};
    const gsub = gsubOf(&file, &.{.{ .tag = "hani", .languages = &.{.{ .features = &.{0} }} }}, &.{"vert"}, &lookups);
    const text = "\u{3042}\u{3001}";
    var run = shapeText(.{ .gsub = gsub }, text, .{ .down = true });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 0x3042, comma_down });
    // Not in a line, where it is no feature of the text's.
    run = shapeText(.{ .gsub = gsub }, text, .{});
    try run.expectGlyphs(&.{ 0x3042, comma });
    // Nor where the text's script - here `DFLT`, which it falls back to
    // - lists `vert`: the one it lists is applied, not another.
    var stop_turned: File = .{};
    subtables.singleList(&stop_turned, &.{comma}, &.{stop_down});
    var listed: File = .{};
    const both = gsubOf(&listed, &.{
        .{ .tag = "DFLT", .languages = &.{.{ .features = &.{1} }} },
        .{ .tag = "hani", .languages = &.{.{ .features = &.{0} }} },
    }, &.{ "vert", "vert" }, &.{ lookups[0], .{ .kind = 1, .subtables = &.{stop_turned.written()} } });
    run = shapeText(.{ .gsub = both }, text, .{ .down = true });
    try run.expectGlyphs(&.{ 0x3042, stop_down });
    // A run of glyphs given `vert` is looked up the same way.
    const glyphs = harness.shape(.{ .gsub = gsub }, &.{ 0x3042, comma }, .{
        .down = true,
        .script = tts.scriptTag("kana"),
        .features = &.{.{ .tag = tts.featureTag("vert") }},
    });
    try glyphs.expectGlyphs(&.{ 0x3042, comma_down });
}

test "a text in a column is shaped with vert and not with the features of a line" {
    var lists: [9]File = undefined;
    var subtable_lists: [9][1][]const u8 = undefined;
    var lookups: [9]layout.Lookup = undefined;
    for (&lists, 0..) |*list, index| {
        list.* = .{};
        subtables.singleDelta(list, &.{@intCast('a' + index)}, 0x100);
        subtable_lists[index][0] = list.written();
        lookups[index] = .{ .kind = 1, .subtables = &subtable_lists[index] };
    }
    var file: File = .{};
    const all = [_]u16{ 0, 1, 2, 3, 4, 5, 6, 7, 8 };
    const gsub = gsubOf(&file, &.{.{ .tag = "DFLT", .languages = &.{.{ .features = &all }} }}, &.{ "calt", "ccmp", "clig", "liga", "rclt", "rlig", "ltra", "vert", "vrt2" }, &lookups);
    const up = 0x100;
    const text = "abcdefghi";
    // In a column `ccmp`, `rlig` and `vert`; `vrt2` only when asked for.
    var run = shapeText(.{ .gsub = gsub }, text, .{ .down = true });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 'a', 'b' + up, 'c', 'd', 'e', 'f' + up, 'g', 'h' + up, 'i' });
    run = shapeText(.{ .gsub = gsub }, text, .{ .down = true, .features = &.{.{ .tag = tts.featureTag("vrt2") }} });
    try run.expectGlyphs(&.{ 'a', 'b' + up, 'c', 'd', 'e', 'f' + up, 'g', 'h' + up, 'i' + up });
    // A feature of a line the caller names is applied, and `vert` the
    // caller switches off is not.
    run = shapeText(.{ .gsub = gsub }, text, .{ .down = true, .features = &.{
        .{ .tag = tts.featureTag("liga") },
        .{ .tag = tts.featureTag("vert"), .value = 0 },
    } });
    try run.expectGlyphs(&.{ 'a', 'b' + up, 'c', 'd' + up, 'e', 'f' + up, 'g', 'h', 'i' });
    // In a line those of a line, and neither of a column's.
    run = shapeText(.{ .gsub = gsub }, text, .{});
    try run.expectGlyphs(&.{ 'a' + up, 'b' + up, 'c' + up, 'd' + up, 'e' + up, 'f' + up, 'g' + up, 'h', 'i' });
}

test "a text in a column: GPOS's features of a column only when asked for, and no kern table" {
    var lists: [4]File = undefined;
    var subtable_lists: [4][1][]const u8 = undefined;
    var lookups: [4]layout.Lookup = undefined;
    for (&lists, 0..) |*list, index| {
        list.* = .{};
        subtables.positionAll(list, &.{@intCast('a' + index)}, X_ADVANCE | Y_ADVANCE, &.{ 10, -100 });
        subtable_lists[index][0] = list.written();
        lookups[index] = .{ .kind = 1, .subtables = &subtable_lists[index] };
    }
    var file: File = .{};
    const gpos = gsubOf(&file, &.{.{ .tag = "DFLT", .languages = &.{.{ .features = &.{ 0, 1, 2, 3 } }} }}, &.{ "kern", "mark", "vkrn", "vhal" }, &lookups);
    var run = shapeText(.{ .gpos = gpos }, "abcd", .{ .down = true });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectAdvances(&.{ 1000, 900, 1000, 1000 });
    run = shapeText(.{ .gpos = gpos }, "abcd", .{ .down = true, .features = &.{
        .{ .tag = tts.featureTag("vkrn") },
        .{ .tag = tts.featureTag("vhal") },
    } });
    try run.expectAdvances(&.{ 1000, 900, 900, 900 });
    // The kern table's pairs are for a line.
    run = shapeText(.{}, "AV", .{ .down = true, .kerning = &.{.{ 'A', 'V', -80 }} });
    try run.expectAdvances(&.{ 1000, 1000 });
    try run.expectOffsets(&.{ point, point });
}

test "a font without vert draws a column with the forms Unicode has for one" {
    // Kana, the comma and the full stop, the corner brackets.
    const text = "\u{3042}\u{3001}\u{3002}\u{300C}\u{300D}";
    var run = shapeText(.{}, text, .{ .down = true });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 0x3042, comma_down, stop_down, 0xFE41, 0xFE42 });
    try run.expectClusters(&.{ 0, 3, 6, 9, 12 });
    // Where the font has the form.
    run = shapeText(.{}, text, .{ .down = true, .glyphs = &.{.{ stop_down, 0 }} });
    try run.expectGlyphs(&.{ 0x3042, comma_down, stop, 0xFE41, 0xFE42 });
    // Not in a line.
    run = shapeText(.{}, text, .{});
    try run.expectGlyphs(&.{ 0x3042, comma, stop, 0x300C, 0x300D });

    // A font with a `vert` under any script draws them by it.
    var anything: File = .{};
    subtables.singleList(&anything, &.{'x'}, &.{'y'});
    var file: File = .{};
    const gsub = gsubOf(&file, &.{.{ .tag = "latn", .languages = &.{.{ .features = &.{0} }} }}, &.{"vert"}, &.{.{ .kind = 1, .subtables = &.{anything.written()} }});
    run = shapeText(.{ .gsub = gsub }, "\u{3001}x", .{ .down = true });
    try run.expectGlyphs(&.{ comma, 'y' });
    // Unless the caller switches `vert` off for the whole text; for a
    // part it stays.
    run = shapeText(.{ .gsub = gsub }, "\u{3001}x", .{ .down = true, .features = &.{.{ .tag = tts.featureTag("vert"), .value = 0 }} });
    try run.expectGlyphs(&.{ comma_down, 'x' });
    run = shapeText(.{ .gsub = gsub }, "\u{3001}x", .{ .down = true, .features = &.{.{ .tag = tts.featureTag("vert"), .value = 0, .first = 0, .last = 2 }} });
    try run.expectGlyphs(&.{ comma, 'y' });
}

test "a space the font lacks is measured down the column" {
    // A figure space as long as a digit is down the column, an em space
    // an em; both drawn with the font's space.
    const column: harness.Column = .{ .glyphs = &.{ .{ '0', 700, 300, 800 }, .{ ' ', 500, 250, 880 } } };
    const run = shapeText(.{}, "a\u{2007}\u{2003}", .{
        .down = true,
        .column = column,
        .em = 1200,
        .glyphs = &.{ .{ 0x2007, 0 }, .{ 0x2003, 0 } },
    });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 'a', ' ', ' ' });
    try run.expectAdvances(&.{ 1000, 700, 1200 });
    try run.expectOffsets(&.{ point, .{ -250, -880 }, .{ -250, -880 } });
}

test "without GPOS a mark in a column is set on its letter from the letter's origin" {
    // The acute's own origin in a column, 100 and 880; its advance 200.
    const column: harness.Column = .{ .glyphs = &.{.{ 0x301, 200, 100, 880 }} };
    const lacking = [_][2]u32{.{ 0xE9, 0 }};
    // Without the boxes it moves up by its advance, onto the letter.
    var run = shapeText(.{}, "e\u{301}x", .{ .down = true, .column = column, .glyphs = &lacking });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 'e', 0x301, 'x' });
    try run.expectAdvances(&.{ 1000, 0, 1000 });
    try run.expectOffsets(&.{ point, .{ -100, -880 + 200 }, point });
    // With them, as in a line: over the middle of the letter's box (400,
    // the mark's own middle 120) and 100 clear of its top, from the
    // letter's origin - 500 left of the point and 880 under it, which is
    // the letter's advance above the mark's point.
    run = shapeText(.{}, "e\u{301}x", .{
        .down = true,
        .column = column,
        .glyphs = &lacking,
        .em = 1600,
        .boxes = &.{ .{ 'e', 100, 0, 700, 500 }, .{ 0x301, 20, 550, 220, 700 } },
    });
    try run.expectAdvances(&.{ 1000, 0, 1000 });
    try run.expectOffsets(&.{ point, .{ 280 - 500, -880 + 1000 + 50 }, point });
}
