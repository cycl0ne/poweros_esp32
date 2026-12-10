// SPDX-License-Identifier: MIT
//! MathML's fonts (html.library 1.53): the MATH table read, the operator
//! dictionary, operators stretched - against STIX Two Math where
//! toolchain/fonts/stix-two-math has it (scripts/fetch-fonts.sh), the
//! numbers Chrome lays it out by; skipped without it.
//!
//! `Sfnt` is a font seam for the tests that reads an OpenType file
//! itself - its character map, its advances, its glyphs' boxes, its
//! tables -, every font asked for the one file: what html.library's
//! seam hands from truetype.library, on the host.

const std = @import("std");
const testing = std.testing;
const css = @import("sdk").css;
const test_options = @import("test_options");
const seam = @import("../page/seam.zig");
const flow = @import("../page/flow.zig");
const memory_mod = @import("../memory.zig");
const utf8 = @import("sdk").utility.utf8;
const unicode_tests = @import("_unicode.zig");
const math_font = @import("../page/math/font.zig");
const operators = @import("../page/math/operators.zig");
const stretch = @import("../page/math/stretch.zig");
const mo = @import("../page/math/mo.zig");
const math_paint = @import("../page/math/paint.zig");

const unit = seam.unit;

/// A font seam of one OpenType file, for the tests: each font asked for
/// is the file at the size asked, its glyphs' advances and boxes scaled
/// as html.library's seam scales them (`page/_page.zig`'s `scaledBox`),
/// a text's advances added up at the size and rounded up to a 64th once
/// as Chrome measures text, unkerned; its line's measures from `OS/2`
/// where that asks to be set so (`USE_TYPO_METRICS`), else `hhea`'s.
pub const Sfnt = struct {
    bytes: []const u8,
    upem: i32 = 1000,
    ascender: i32 = 0,
    descender: i32 = 0,
    line_gap: i32 = 0,
    x_height: i32 = 0,
    underline: i32 = 0,
    glyph_count: u32 = 0,
    hmetrics: u32 = 0,
    long_loca: bool = false,
    /// The font a character this one lacks is drawn in, at the same em
    /// on the same baseline, as graphics.library draws a fallback's
    /// glyph (`ink`); none where null.
    fallback: ?*const Sfnt = null,
    /// The fonts opened and not yet closed.
    open_count: usize = 0,
    faces: [32]Face = undefined,
    used: usize = 0,

    /// A face: its em in 64ths of a pixel, and its size in pixels as
    /// asked.
    pub const Face = struct { em: i32, size: f32 };

    /// The file's font; null for bytes that are not one this reads.
    pub fn init(bytes: []const u8) ?Sfnt {
        var f = Sfnt{ .bytes = bytes };
        const head = f.tableNamed("head") orelse return null;
        const hhea = f.tableNamed("hhea") orelse return null;
        const maxp = f.tableNamed("maxp") orelse return null;
        if (head.len < 54 or hhea.len < 36 or maxp.len < 6) return null;
        f.upem = u16At(head, 18);
        f.long_loca = u16At(head, 50) != 0;
        f.ascender = i16At(hhea, 4);
        f.descender = i16At(hhea, 6);
        f.line_gap = i16At(hhea, 8);
        f.hmetrics = @intCast(u16At(hhea, 34));
        f.glyph_count = @intCast(u16At(maxp, 4));
        if (f.tableNamed("OS/2")) |os2| {
            if (os2.len >= 90 and u16At(os2, 0) >= 2) f.x_height = i16At(os2, 86);
            if (os2.len >= 74 and u16At(os2, 62) & 0x80 != 0) {
                f.ascender = i16At(os2, 68);
                f.descender = i16At(os2, 70);
                f.line_gap = i16At(os2, 72);
            }
        }
        if (f.tableNamed("post")) |post| {
            if (post.len >= 12) f.underline = i16At(post, 10);
        }
        if (f.upem <= 0 or f.hmetrics == 0) return null;
        return f;
    }

    pub fn fonts(f: *Sfnt) seam.Fonts {
        return .{ .context = f, .vtable = &.{
            .open = open,
            .close = close,
            .width = width,
            .table = table,
            .glyph = glyph,
            .glyphBox = glyphBox,
            .ink = ink,
        } };
    }

    fn tableNamed(f: *const Sfnt, comptime name: *const [4]u8) ?[]const u8 {
        return f.tableOf(std.mem.readInt(u32, name, .big));
    }

    fn tableOf(f: *const Sfnt, tag: u32) ?[]const u8 {
        if (f.bytes.len < 12) return null;
        const count = u16At(f.bytes, 4);
        for (0..@intCast(count)) |i| {
            const at = 12 + 16 * i;
            if (at + 16 > f.bytes.len) return null;
            if (std.mem.readInt(u32, f.bytes[at..][0..4], .big) != tag) continue;
            const offset = std.mem.readInt(u32, f.bytes[at + 8 ..][0..4], .big);
            const length = std.mem.readInt(u32, f.bytes[at + 12 ..][0..4], .big);
            if (@as(u64, offset) + length > f.bytes.len) return null;
            return f.bytes[offset..][0..length];
        }
        return null;
    }

    /// The glyph of `char` by the character map's subtable of format 12,
    /// or of format 4; 0 for none.
    pub fn glyphOf(f: *const Sfnt, char: u32) u32 {
        const cmap = f.tableNamed("cmap") orelse return 0;
        if (cmap.len < 4) return 0;
        const count = u16At(cmap, 2);
        var format4: ?[]const u8 = null;
        for (0..@intCast(count)) |i| {
            const at = 4 + 8 * i;
            if (at + 8 > cmap.len) break;
            const offset = std.mem.readInt(u32, cmap[at + 4 ..][0..4], .big);
            if (offset + 4 > cmap.len) continue;
            const sub = cmap[offset..];
            const format = u16At(sub, 0);
            if (format == 12) return format12(sub, char);
            if (format == 4 and format4 == null) format4 = sub;
        }
        const sub = format4 orelse return 0;
        if (char > 0xFFFF) return 0;
        const segments: usize = @intCast(@divTrunc(u16At(sub, 6), 2));
        for (0..segments) |i| {
            const end: u32 = @intCast(u16At(sub, 14 + 2 * i));
            if (char > end) continue;
            const start: u32 = @intCast(u16At(sub, 16 + 2 * segments + 2 * i));
            if (char < start) return 0;
            const delta = u16At(sub, 16 + 4 * segments + 2 * i);
            const range_at = 16 + 6 * segments + 2 * i;
            const range: usize = @intCast(u16At(sub, range_at));
            if (range == 0) return @as(u32, @intCast(@as(i32, @intCast(char)) + delta)) & 0xFFFF;
            const g: u32 = @intCast(u16At(sub, range_at + range + 2 * (char - start)));
            if (g == 0) return 0;
            return @as(u32, @intCast(@as(i32, @intCast(g)) + delta)) & 0xFFFF;
        }
        return 0;
    }

    fn format12(sub: []const u8, char: u32) u32 {
        if (sub.len < 16) return 0;
        const groups = std.mem.readInt(u32, sub[12..16], .big);
        for (0..groups) |i| {
            const at = 16 + 12 * i;
            if (at + 12 > sub.len) return 0;
            const first = std.mem.readInt(u32, sub[at..][0..4], .big);
            const last = std.mem.readInt(u32, sub[at + 4 ..][0..4], .big);
            if (char < first or char > last) continue;
            return std.mem.readInt(u32, sub[at + 8 ..][0..4], .big) + (char - first);
        }
        return 0;
    }

    /// A glyph's advance, in the font's units.
    pub fn advanceOf(f: *const Sfnt, g: u32) i32 {
        const hmtx = f.tableNamed("hmtx") orelse return 0;
        const index = @min(g, f.hmetrics - 1);
        if (4 * index + 2 > hmtx.len) return 0;
        return u16At(hmtx, 4 * index);
    }

    /// A glyph's box, in the font's units: x min, y min, x max, y max;
    /// all 0 for one of no outline.
    pub fn boxOf(f: *const Sfnt, g: u32) [4]i32 {
        const loca = f.tableNamed("loca") orelse return .{ 0, 0, 0, 0 };
        const glyf = f.tableNamed("glyf") orelse return .{ 0, 0, 0, 0 };
        if (g >= f.glyph_count) return .{ 0, 0, 0, 0 };
        const start: usize, const end: usize = if (f.long_loca) .{
            std.mem.readInt(u32, loca[4 * g ..][0..4], .big),
            std.mem.readInt(u32, loca[4 * g + 4 ..][0..4], .big),
        } else .{ 2 * @as(usize, @intCast(u16At(loca, 2 * g))), 2 * @as(usize, @intCast(u16At(loca, 2 * g + 2))) };
        if (end <= start or end - start < 10 or end > glyf.len) return .{ 0, 0, 0, 0 };
        const data = glyf[start..end];
        return .{ i16At(data, 2), i16At(data, 4), i16At(data, 6), i16At(data, 8) };
    }

    fn open(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
        const f: *Sfnt = @ptrCast(@alignCast(context));
        if (f.used == f.faces.len) f.used = 0;
        const em = seam.fromPx(font.size);
        f.faces[f.used] = .{ .em = em, .size = font.size };
        const face = &f.faces[f.used];
        f.used += 1;
        f.open_count += 1;
        const ascent = roundUnits(f, f.ascender, em);
        metrics.* = .{
            .ascent = ascent,
            .descent = roundUnits(f, -f.descender, em),
            .line_gap = scaledUnits(f, f.line_gap, em),
            .x_height = scaledUnits(f, f.x_height, em),
            .cap_height = ascent,
            .underline_thickness = scaledUnits(f, f.underline, em),
            .strikeout_thickness = scaledUnits(f, f.underline, em),
            .units_per_em = f.upem,
        };
        return face;
    }

    fn close(context: *anyopaque, _: *anyopaque) void {
        const f: *Sfnt = @ptrCast(@alignCast(context));
        f.open_count -= 1;
    }

    fn width(context: *anyopaque, font: *anyopaque, text: []const u8, _: seam.Spacing, _: bool) i32 {
        const f: *Sfnt = @ptrCast(@alignCast(context));
        const face: *const Face = @ptrCast(@alignCast(font));
        var total: i64 = 0;
        var at: usize = 0;
        while (at < text.len) {
            const read = utf8.read(text[at..]);
            at += @max(1, read.length);
            total += f.advanceOf(f.glyphOf(read.char));
        }
        // At the size asked, not the em in 64ths: 559 units at 16
        // pixels are 8.944, 8.953 rounded up.
        const exact = @as(f64, @floatFromInt(total)) * @as(f64, face.size) * unit / @as(f64, @floatFromInt(f.upem));
        return @intFromFloat(@ceil(std.math.clamp(exact, -1e9, 1e9)));
    }

    fn table(context: *anyopaque, _: *anyopaque, tag: u32) ?[]const u8 {
        const f: *Sfnt = @ptrCast(@alignCast(context));
        return f.tableOf(tag);
    }

    fn glyph(context: *anyopaque, _: *anyopaque, char: u32) u32 {
        const f: *Sfnt = @ptrCast(@alignCast(context));
        return f.glyphOf(char);
    }

    fn glyphBox(context: *anyopaque, font: *anyopaque, g: u32, box: *seam.Fonts.GlyphBox) bool {
        const f: *Sfnt = @ptrCast(@alignCast(context));
        const face: *const Face = @ptrCast(@alignCast(font));
        if (g >= f.glyph_count) return false;
        const b = f.boxOf(g);
        box.* = .{
            .advance = @intCast(@divTrunc(@as(i64, f.advanceOf(g)) * face.em, f.upem)),
            .x_min = nearest(b[0], face.em, f.upem),
            .y_min = nearest(b[1], face.em, f.upem),
            .x_max = nearest(b[2], face.em, f.upem),
            .y_max = nearest(b[3], face.em, f.upem),
        };
        return true;
    }

    /// `units` of a font of `upem` to the em at an em of `em` 64ths, on
    /// the nearest 64th, the half away from 0: as FreeType scales an
    /// outline's points (`page/_page.zig`'s `scaledBox`).
    fn nearest(units: i32, em: i32, upem: i32) i32 {
        const n = @as(i64, units) * em;
        const d: i64 = upem;
        return @intCast(if (n < 0) -@divTrunc(-n + @divTrunc(d, 2), d) else @divTrunc(n + @divTrunc(d, 2), d));
    }

    /// How far the ink of `text` reaches: each character's glyph in this
    /// font, or in the fallback where this one lacks it and that has it
    /// - the glyph of the character Unicode mirrors it to where `rtl`
    /// and the font has that -, its box's sides on the nearest 64th.
    fn ink(context: *anyopaque, font: *anyopaque, text: []const u8, rtl: bool, reach: *seam.Fonts.Ink) bool {
        const f: *Sfnt = @ptrCast(@alignCast(context));
        const face: *const Face = @ptrCast(@alignCast(font));
        var found = false;
        var at: usize = 0;
        while (at < text.len) {
            const read = utf8.read(text[at..]);
            at += @max(1, read.length);
            var drawn_in: *const Sfnt = f;
            var g = f.glyphOf(read.char);
            if (g == 0) {
                if (f.fallback) |other| {
                    const there = other.glyphOf(read.char);
                    if (there != 0) {
                        drawn_in = other;
                        g = there;
                    }
                }
            }
            if (rtl) {
                const mirror = unicode_tests.base().MirrorChar(read.char);
                if (mirror != 0) {
                    const other = drawn_in.glyphOf(mirror);
                    if (other != 0) g = other;
                }
            }
            const b = drawn_in.boxOf(g);
            if (b[2] <= b[0] or b[3] <= b[1]) continue;
            const ascent = nearest(b[3], face.em, drawn_in.upem);
            const descent = -nearest(b[1], face.em, drawn_in.upem);
            if (found) {
                reach.ascent = @max(reach.ascent, ascent);
                reach.descent = @max(reach.descent, descent);
            } else reach.* = .{ .ascent = ascent, .descent = descent };
            found = true;
        }
        return found;
    }

    fn scaledUnits(f: *const Sfnt, units: i32, em: i32) i32 {
        return @intCast(@divTrunc(@as(i64, units) * em, f.upem));
    }

    fn roundUnits(f: *const Sfnt, units: i32, em: i32) i32 {
        return seam.roundPixels(scaledUnits(f, units, em));
    }

    fn u16At(bytes: []const u8, at: usize) i32 {
        if (at + 2 > bytes.len) return 0;
        return std.mem.readInt(u16, bytes[at..][0..2], .big);
    }

    fn i16At(bytes: []const u8, at: usize) i32 {
        if (at + 2 > bytes.len) return 0;
        return std.mem.readInt(i16, bytes[at..][0..2], .big);
    }
};

/// STIX Two Math as fetched, read whole; null without it.
pub fn readStix(allocator: std.mem.Allocator) ?[]const u8 {
    if (test_options.fonts_dir.len == 0) return null;
    const path = std.fmt.allocPrint(allocator, "{s}/stix-two-math/STIXTwoMath-Regular.ttf", .{test_options.fonts_dir}) catch return null;
    defer allocator.free(path);
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, allocator, .limited(8 << 20)) catch null;
}

/// A layout of the fonts `fonts` alone, for what the math modules ask of
/// one: its faces and its pool.
pub const Bench = struct {
    pool: memory_mod.Pool,
    layout: flow.Layout,

    pub fn init(b: *Bench, fonts: seam.Fonts) void {
        b.pool = memory_mod.Pool.init(memory_mod.test_memory);
        b.layout = .{
            .memory = memory_mod.test_memory,
            .pool = &b.pool,
            .fonts = fonts,
            .unicode_base = unicode_tests.base(),
            .styler = undefined,
        };
    }

    pub fn deinit(b: *Bench) void {
        b.layout.deinit();
        b.pool.deinit();
    }
};

const families = [_]css.Family{.{ .name = "math", .generic = .math }};

fn fontAt(size: f32) css.Font {
    return .{ .families = &families, .family_count = 1, .size = size };
}

test "math modules compile" {
    testing.refAllDecls(math_font);
    testing.refAllDecls(operators);
    testing.refAllDecls(stretch);
    testing.refAllDecls(mo);
    testing.refAllDecls(math_paint);
}

test "STIX Two Math's MATH constants, each truncated to a 64th" {
    const bytes = readStix(testing.allocator) orelse return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var sfnt = Sfnt.init(bytes) orelse return error.TestUnexpectedResult;
    var bench: Bench = undefined;
    bench.init(sfnt.fonts());
    defer bench.deinit();
    const l = &bench.layout;
    const at16 = fontAt(16);
    const face = try l.face(&at16);
    const c = math_font.constants(l, face);
    try testing.expect(c.from_table);
    try testing.expectEqual(@as(i32, 70), c.script_percent_scale_down);
    try testing.expectEqual(@as(i32, 55), c.script_script_percent_scale_down);
    // 258 units at 16 pixels: 4.128, 4.125 as a 64th.
    try testing.expectEqual(@as(i32, 264), c.axis_height);
    try testing.expectEqual(@as(i32, 1843), c.display_operator_min_height);
    // 68 units: 1.088, 1.078.
    try testing.expectEqual(@as(i32, 69), c.fraction_rule_thickness);
    // -335 units: -5.36, -5.359 - toward 0.
    try testing.expectEqual(@as(i32, -343), c.radical_kern_after_degree);
    try testing.expectEqual(@as(i32, 55), c.radical_degree_bottom_raise_percent);
    // MathVariants' MinConnectorOverlap, 100 units.
    try testing.expectEqual(@as(i32, 102), c.min_connector_overlap);
    // At a script's 11.2 pixels, scaled to the size exact: 258 units are
    // 2.8896 pixels, 184.9 64ths.
    const at11 = fontAt(11.2);
    const exact = try math_font.constantsOf(l, &at11);
    try testing.expectEqual(@as(i32, 184), exact.axis_height);
    try testing.expectEqual(@as(i32, 11), math_font.wholeSize(11.2));
    try testing.expectEqual(@as(i32, 9), math_font.wholeSize(8.8));
}

test "the fallbacks without a MATH table, of the em in whole pixels" {
    const m = seam.Metrics{ .ascent = 14 * unit, .descent = 4 * unit, .x_height = 458, .underline_thickness = 50 };
    const c = math_font.fallback(&m, 1024);
    try testing.expect(!c.from_table);
    try testing.expectEqual(@as(i32, 229), c.axis_height);
    // A fifth of 16 whole pixels: 3.
    try testing.expectEqual(@as(i32, 3 * unit), c.space_after_script);
    try testing.expectEqual(@as(i32, 3 * unit), c.sub_superscript_gap_min);
    // 5/18 and -10/18 of 16 pixels: 4.444 and -8.889, truncated.
    try testing.expectEqual(@as(i32, 284), c.radical_kern_before_degree);
    try testing.expectEqual(@as(i32, -568), c.radical_kern_after_degree);
    // At 11.2 pixels, of 11: a fifth 2.
    const small = math_font.fallback(&m, seam.fromPx(11.2));
    try testing.expectEqual(@as(i32, 2 * unit), small.space_after_script);
}

test "STIX Two Math's ( stretched: its variants, then its assembly" {
    const bytes = readStix(testing.allocator) orelse return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var sfnt = Sfnt.init(bytes) orelse return error.TestUnexpectedResult;
    var bench: Bench = undefined;
    bench.init(sfnt.fonts());
    defer bench.deinit();
    const l = &bench.layout;
    const at16 = fontAt(16);
    const face = try l.face(&at16);
    // The glyph and its variants' heights of ink as Chrome measures them.
    const heights = [_]f64{ 16, 20, 24, 28, 31, 35, 39, 43, 47, 51, 55, 58, 62 };
    for (heights, 0..) |h, i| {
        const s = (try stretch.shape(l, face, '(', true, h, false)).?;
        try testing.expectEqual(@as(usize, 1), s.glyphs.len);
        try testing.expectEqual(i != 0, s.changed);
        try testing.expectEqual(h, s.ascent + s.descent);
        // A pixel less takes the same.
        const less = (try stretch.shape(l, face, '(', true, h - 1, false)).?;
        try testing.expectEqual(s.glyphs[0].id, less.glyphs[0].id);
    }
    // Past the largest, an assembly: 64 pixels asked are 69.42 of ink,
    // all of it above the baseline before it is centred.
    const a = (try stretch.shape(l, face, '(', true, 64, false)).?;
    try testing.expect(a.glyphs.len >= 3);
    try testing.expectEqual(@as(f64, 0), a.descent);
    try testing.expectEqual(@as(i32, 4443), @as(i32, @intFromFloat(@floor(a.ascent * unit))));
    // Its box as wide as its widest variant or part: 10.125.
    try testing.expectEqual(@as(i32, 648), stretch.widestVertical(l, face, '(', false));
}

test "STIX Two Math's large operators and arrows" {
    const bytes = readStix(testing.allocator) orelse return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var sfnt = Sfnt.init(bytes) orelse return error.TestUnexpectedResult;
    var bench: Bench = undefined;
    bench.init(sfnt.fonts());
    defer bench.deinit();
    const l = &bench.layout;
    const at16 = fontAt(16);
    const face = try l.face(&at16);
    const tall = @as(f64, @floatFromInt(math_font.constants(l, face).display_operator_min_height)) / unit;
    // A display's sum: its 22 pixels' variant, the largest, 17.781 wide.
    const sum = (try stretch.shape(l, face, 0x2211, true, tall, false)).?;
    try testing.expect(sum.changed);
    try testing.expectEqual(@as(f64, 22), sum.ascent + sum.descent);
    try testing.expectEqual(@as(i32, 1138), seam.fromPx(@floatCast(sum.advance)));
    // An integral: its 38 pixels' variant, 16.5 wide.
    const integral = (try stretch.shape(l, face, 0x222B, true, tall, false)).?;
    try testing.expectEqual(@as(f64, 38), integral.ascent + integral.descent);
    try testing.expectEqual(@as(i32, 1056), seam.fromPx(@floatCast(integral.advance)));
    // Across: ← is made of parts as wide as asked; → and ↔ are not, their
    // assemblies' connectors shorter than MinConnectorOverlap.
    const left = (try stretch.shape(l, face, 0x2190, false, 100, false)).?;
    try testing.expect(left.glyphs.len > 1);
    try testing.expect(left.advance >= 100);
    const right = (try stretch.shape(l, face, 0x2192, false, 100, false)).?;
    try testing.expectEqual(@as(usize, 1), right.glyphs.len);
    try testing.expect(right.advance < 100);
    const both = (try stretch.shape(l, face, 0x2194, false, 100, false)).?;
    try testing.expectEqual(@as(usize, 1), both.glyphs.len);
    try testing.expect(both.advance < 100);
}

test "the operator dictionary as Chrome has it" {
    const Case = struct { text: []const u8, form: operators.Form, lspace: u3, rspace: u3, stretchy: bool = false, largeop: bool = false };
    const cases = [_]Case{
        .{ .text = "+", .form = .infix, .lspace = 4, .rspace = 4 },
        .{ .text = "+", .form = .prefix, .lspace = 0, .rspace = 0 },
        .{ .text = "=", .form = .prefix, .lspace = 5, .rspace = 5 },
        .{ .text = "(", .form = .infix, .lspace = 0, .rspace = 0, .stretchy = true },
        .{ .text = ")", .form = .prefix, .lspace = 0, .rspace = 0, .stretchy = true },
        .{ .text = "|", .form = .infix, .lspace = 5, .rspace = 5 },
        .{ .text = "|", .form = .prefix, .lspace = 0, .rspace = 0, .stretchy = true },
        .{ .text = ",", .form = .infix, .lspace = 0, .rspace = 3 },
        .{ .text = "\u{2211}", .form = .prefix, .lspace = 3, .rspace = 3, .largeop = true },
        .{ .text = "\u{222B}", .form = .infix, .lspace = 3, .rspace = 3, .largeop = true },
        .{ .text = "\u{2202}", .form = .infix, .lspace = 3, .rspace = 0 },
        .{ .text = "\u{2192}", .form = .infix, .lspace = 5, .rspace = 5, .stretchy = true },
        .{ .text = "^", .form = .postfix, .lspace = 0, .rspace = 0, .stretchy = true },
        .{ .text = "^", .form = .infix, .lspace = 3, .rspace = 3 },
        .{ .text = "\u{223C}", .form = .infix, .lspace = 5, .rspace = 5 },
        .{ .text = "\u{223C}", .form = .prefix, .lspace = 0, .rspace = 0 },
        .{ .text = "++", .form = .infix, .lspace = 0, .rspace = 0 },
        .{ .text = "->", .form = .infix, .lspace = 5, .rspace = 5 },
        .{ .text = "lim", .form = .prefix, .lspace = 5, .rspace = 5 },
        .{ .text = " + ", .form = .infix, .lspace = 5, .rspace = 5 },
        .{ .text = "\u{2061}", .form = .infix, .lspace = 0, .rspace = 0 },
        .{ .text = "\u{2062}", .form = .infix, .lspace = 0, .rspace = 0 },
        .{ .text = "!", .form = .postfix, .lspace = 0, .rspace = 0 },
        .{ .text = "\u{00D7}", .form = .infix, .lspace = 3, .rspace = 3 },
        .{ .text = "/", .form = .infix, .lspace = 4, .rspace = 4 },
    };
    for (cases) |c| {
        const s = operators.spacingOf(operators.lookUp(c.text, c.form, false));
        errdefer std.debug.print("{s} as {t}: {d}/{d}\n", .{ c.text, c.form, s.lspace, s.rspace });
        try testing.expectEqual(c.lspace, s.lspace);
        try testing.expectEqual(c.rspace, s.rspace);
        try testing.expectEqual(c.stretchy, s.stretchy);
        try testing.expectEqual(c.largeop, s.largeop);
    }
    // A form given is not left for another: a ) as a prefix is not in
    // the dictionary.
    try testing.expectEqual(operators.Category.none, operators.lookUp(")", .prefix, true));
    try testing.expect(operators.isVertical('('));
    try testing.expect(!operators.isVertical(0x2192));
    try testing.expect(!operators.isVertical(0x23DE));
}

/// A style of the font `font`, its text's values initial: all an
/// operator's layout reads of one.
fn styleOf(font: *const css.Font) css.Style {
    const groups = struct {
        const text = css.Text{};
    };
    var style: css.Style = undefined;
    style.font = font;
    style.text = &groups.text;
    return style;
}

test "an operator stretched up and down as Chrome lays it out" {
    const bytes = readStix(testing.allocator) orelse return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var sfnt = Sfnt.init(bytes) orelse return error.TestUnexpectedResult;
    var bench: Bench = undefined;
    bench.init(sfnt.fonts());
    defer bench.deinit();
    const l = &bench.layout;
    const at16 = fontAt(16);
    const style = styleOf(&at16);
    const box_mod = @import("../page/box.zig");
    const paren = operators.Properties{
        .form = .prefix,
        .lspace = 0,
        .rspace = 0,
        .stretchy = true,
        .symmetric = true,
        .largeop = false,
        .movablelimits = false,
        .accent = false,
        .fence = false,
        .separator = false,
        .char = '(',
    };
    var box = box_mod.Box{ .kind = .block, .style = &style };
    // Alone - a row of nothing that does not stretch -: its least size,
    // its glyph's 16 pixels, about the axis: 12.125 and 3.875, 10.125
    // wide (Chrome's boxes, chrome-rules 0.8).
    var op = try mo.stretch(l, &box, paren, .{ .block = .{ .ascent = 0, .descent = 0 } }, false);
    try testing.expect(op.stretched);
    try testing.expectEqual(@as(i32, 776), op.ascent);
    try testing.expectEqual(@as(i32, 248), op.descent);
    try testing.expectEqual(@as(i32, 648), box.width);
    try testing.expectEqual(@as(?i32, 776), box.first_baseline);
    try testing.expectEqual(@as(usize, 1), box.marks.len);
    // Beside 10, 20, 30 and 40 pixels above the baseline, symmetric and
    // not.
    const Case = struct { height: i32, symmetric: bool, ascent: f32, descent: f32 };
    const cases = [_]Case{
        .{ .height = 10, .symmetric = true, .ascent = 12.125, .descent = 3.875 },
        .{ .height = 20, .symmetric = true, .ascent = 21.625, .descent = 13.375 },
        .{ .height = 30, .symmetric = true, .ascent = 31.625, .descent = 23.375 },
        .{ .height = 40, .symmetric = true, .ascent = 40.3125, .descent = 32.0625 },
        .{ .height = 10, .symmetric = false, .ascent = 13.515625, .descent = 2.484375 },
        .{ .height = 20, .symmetric = false, .ascent = 20, .descent = 0 },
        .{ .height = 30, .symmetric = false, .ascent = 30.5, .descent = 0.5 },
        .{ .height = 40, .symmetric = false, .ascent = 41.5, .descent = 1.5 },
    };
    for (cases) |c| {
        var p = paren;
        p.symmetric = c.symmetric;
        box = .{ .kind = .block, .style = &style };
        op = try mo.stretch(l, &box, p, .{ .block = .{ .ascent = c.height * unit, .descent = 0 } }, false);
        errdefer std.debug.print("{d} pixels, symmetric {}: {d}/{d}\n", .{ c.height, c.symmetric, op.ascent, op.descent });
        try testing.expectEqual(seam.fromPx(c.ascent), op.ascent);
        try testing.expectEqual(seam.fromPx(c.descent), op.descent);
        try testing.expectEqual(@as(i32, 648), box.width);
    }
    // Beside what reaches h/2 above the axis and below it: the
    // variants, then the assemblies (chrome-rules 4.2).
    const Tall = struct { char: u21, height: i32, ascent: i32, descent: i32 };
    const talls = [_]Tall{
        .{ .char = '(', .height = 24, .ascent = 1032, .descent = 504 },
        .{ .char = '(', .height = 56, .ascent = 2120, .descent = 1592 },
        .{ .char = '(', .height = 64, .ascent = 2486, .descent = 1957 },
        .{ .char = '(', .height = 80, .ascent = 2999, .descent = 2470 },
        .{ .char = '(', .height = 100, .ascent = 3512, .descent = 2983 },
        .{ .char = '(', .height = 120, .ascent = 4124, .descent = 3596 },
        .{ .char = '[', .height = 64, .ascent = 2331, .descent = 1803 },
        .{ .char = '|', .height = 64, .ascent = 2349, .descent = 1821 },
        .{ .char = 0x2016, .height = 64, .ascent = 2470, .descent = 1941 },
        .{ .char = 0x27E8, .height = 64, .ascent = 2248, .descent = 1720 },
    };
    for (talls) |t| {
        var p = paren;
        p.char = t.char;
        box = .{ .kind = .block, .style = &style };
        op = try mo.stretch(l, &box, p, .{ .block = .{ .ascent = t.height * 32 + 264, .descent = t.height * 32 - 264 } }, false);
        errdefer std.debug.print("U+{X:0>4} {d} pixels: {d}/{d}\n", .{ t.char, t.height, op.ascent, op.descent });
        try testing.expectEqual(t.ascent, op.ascent);
        try testing.expectEqual(t.descent, op.descent);
    }
    // A display's sum, large and symmetric: 17.781 wide, 15.125 and
    // 6.875 about its baseline.
    const sum = operators.Properties{
        .form = .prefix,
        .lspace = 0,
        .rspace = 0,
        .stretchy = false,
        .symmetric = true,
        .largeop = true,
        .movablelimits = true,
        .accent = false,
        .fence = false,
        .separator = false,
        .char = 0x2211,
    };
    box = .{ .kind = .block, .style = &style };
    op = try mo.stretch(l, &box, sum, .none, true);
    try testing.expectEqual(@as(i32, 1138), box.width);
    try testing.expectEqual(seam.fromPx(15.125), op.ascent);
    try testing.expectEqual(seam.fromPx(6.875), op.descent);
}

/// A style of the font `font` read from right to left (`direction:
/// rtl`), its text's other values initial.
fn styleRtl(font: *const css.Font) css.Style {
    const groups = struct {
        const text = css.Text{ .direction = .rtl };
    };
    var style: css.Style = undefined;
    style.font = font;
    style.text = &groups.text;
    return style;
}

test "operators read from right to left as Chrome draws them" {
    const bytes = readStix(testing.allocator) orelse return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var sfnt = Sfnt.init(bytes) orelse return error.TestUnexpectedResult;
    var bench: Bench = undefined;
    bench.init(sfnt.fonts());
    defer bench.deinit();
    const l = &bench.layout;
    const at16 = fontAt(16);
    const face = try l.face(&at16);
    // The brackets Unicode mirrors are drawn as their mirror images'
    // glyphs, variants and assemblies (Chrome 158: an rtl `(` beside 0.4
    // to 4 ems is pixel for pixel the ltr `)`).
    const Pair = struct { char: u21, mirror: u21 };
    const pairs = [_]Pair{ .{ .char = '(', .mirror = ')' }, .{ .char = ')', .mirror = '(' }, .{ .char = '[', .mirror = ']' }, .{ .char = '{', .mirror = '}' }, .{ .char = 0x27E8, .mirror = 0x27E9 } };
    for (pairs) |p| {
        for ([_]f64{ 0, 20, 31, 47, 64, 100 }) |h| {
            const rtl = (try stretch.shape(l, face, p.char, true, h, true)).?;
            const ltr = (try stretch.shape(l, face, p.mirror, true, h, false)).?;
            const own = (try stretch.shape(l, face, p.char, true, h, false)).?;
            errdefer std.debug.print("U+{X:0>4} at {d}\n", .{ p.char, h });
            try testing.expectEqual(ltr.glyphs.len, rtl.glyphs.len);
            for (ltr.glyphs, rtl.glyphs) |a, b| try testing.expectEqual(a, b);
            try testing.expectEqual(ltr.advance, rtl.advance);
            try testing.expectEqual(ltr.ascent, rtl.ascent);
            try testing.expect(own.glyphs[0].id != rtl.glyphs[0].id);
        }
        try testing.expectEqual(stretch.widestVertical(l, face, p.mirror, false), stretch.widestVertical(l, face, p.char, true));
    }
    // What Unicode mirrors to nothing, in a font of no `rtlm`, stays as it
    // is: ∑, ∫ and √ up and down, ← and → across.
    const Same = struct { char: u21, vertical: bool, size: f64 };
    const same = [_]Same{ .{ .char = 0x2211, .vertical = true, .size = 30 }, .{ .char = 0x222B, .vertical = true, .size = 30 }, .{ .char = 0x221A, .vertical = true, .size = 64 }, .{ .char = 0x2190, .vertical = false, .size = 100 }, .{ .char = 0x2192, .vertical = false, .size = 100 } };
    for (same) |c| {
        const rtl = (try stretch.shape(l, face, c.char, c.vertical, c.size, true)).?;
        const ltr = (try stretch.shape(l, face, c.char, c.vertical, c.size, false)).?;
        try testing.expectEqual(ltr.glyphs.len, rtl.glyphs.len);
        for (ltr.glyphs, rtl.glyphs) |a, b| try testing.expectEqual(a, b);
    }
    // An `<mo>(` of `direction: rtl` drawn with `)`'s glyphs, as wide.
    const box_mod = @import("../page/box.zig");
    const paren = operators.Properties{
        .form = .prefix,
        .lspace = 0,
        .rspace = 0,
        .stretchy = true,
        .symmetric = true,
        .largeop = false,
        .movablelimits = false,
        .accent = false,
        .fence = false,
        .separator = false,
        .char = '(',
    };
    const ltr_style = styleOf(&at16);
    const rtl_style = styleRtl(&at16);
    var closing = paren;
    closing.char = ')';
    var ltr_box = box_mod.Box{ .kind = .block, .style = &ltr_style };
    var rtl_box = box_mod.Box{ .kind = .block, .style = &rtl_style };
    const target = mo.Target{ .block = .{ .ascent = 64 * 32 + 264, .descent = 64 * 32 - 264 } };
    const ltr_op = try mo.stretch(l, &ltr_box, closing, target, false);
    const rtl_op = try mo.stretch(l, &rtl_box, paren, target, false);
    try testing.expectEqual(ltr_op.ascent, rtl_op.ascent);
    try testing.expectEqual(ltr_op.descent, rtl_op.descent);
    try testing.expectEqual(ltr_box.width, rtl_box.width);
    try testing.expectEqual(mo.preferredWidth(l, &ltr_box, closing, false), mo.preferredWidth(l, &rtl_box, paren, false));
    const ltr_glyphs = ltr_box.marks[0].glyphs.glyphs;
    const rtl_glyphs = rtl_box.marks[0].glyphs.glyphs;
    try testing.expectEqual(ltr_glyphs.len, rtl_glyphs.len);
    for (ltr_glyphs, rtl_glyphs) |a, b| try testing.expectEqual(a.id, b.id);
}

test "a font's rtlm and rtla, as HarfBuzz applies them" {
    // A GSUB of the script `latn` alone, its default language with `rtla`
    // (lookup 1: an extension of a single substitution, 9 to 10) and
    // `rtlm` (lookup 0: 5 to 9).
    const gsub = [_]u8{
        0, 1, 0, 0, 0, 10, 0, 32, 0, 58, // header: ScriptList, FeatureList, LookupList
        0, 1, 'l', 'a', 't', 'n', 0, 8, // ScriptList (10)
        0, 4, 0, 0, // Script (18): its default LangSys
        0, 0, 0xFF, 0xFF, 0, 2, 0, 0, 0, 1, // LangSys (22): features 0 and 1
        0, 2, 'r', 't', 'l', 'a', 0, 14, 'r', 't', 'l', 'm', 0, 20, // FeatureList (32)
        0, 0, 0, 1, 0, 1, // rtla (46): lookup 1
        0, 0, 0, 1, 0, 0, // rtlm (52): lookup 0
        0, 2, 0, 6, 0, 28, // LookupList (58)
        0, 1, 0, 0, 0, 1, 0, 8, // lookup 0 (64): single
        0, 2, 0, 8, 0, 1, 0, 9, // format 2 (72): covered to 9
        0, 1, 0, 1, 0, 5, // coverage (80): 5
        0, 7, 0, 0, 0, 1, 0, 8, // lookup 1 (86): extension
        0, 1, 0, 1, 0, 0, 0, 8, // extension (94): of a single substitution
        0, 1, 0, 6, 0, 1, // format 1 (102): one more
        0, 1, 0, 1, 0, 9, // coverage (108): 9
    };
    // Unmirrored: rtlm, then rtla.
    try testing.expectEqual(@as(u32, 10), math_font.rightToLeft(&gsub, 5, true));
    // Drawn as its Unicode mirror: rtla alone.
    try testing.expectEqual(@as(u32, 5), math_font.rightToLeft(&gsub, 5, false));
    try testing.expectEqual(@as(u32, 10), math_font.rightToLeft(&gsub, 9, false));
    try testing.expectEqual(@as(u32, 7), math_font.rightToLeft(&gsub, 7, true));
    // A table cut short changes nothing.
    try testing.expectEqual(@as(u32, 5), math_font.rightToLeft(gsub[0..40], 5, true));
}

/// Liberation Serif as fetched, read whole; null without it.
fn readLiberation(allocator: std.mem.Allocator) ?[]const u8 {
    if (test_options.fonts_dir.len == 0) return null;
    const path = std.fmt.allocPrint(allocator, "{s}/liberation-fonts-ttf-2.1.5/LiberationSerif-Regular.ttf", .{test_options.fonts_dir}) catch return null;
    defer allocator.free(path);
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, allocator, .limited(8 << 20)) catch null;
}

test "a token's ink, a character its font lacks in the font it is drawn in" {
    const bytes = readStix(testing.allocator) orelse return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    const serif_bytes = readLiberation(testing.allocator) orelse return error.SkipZigTest;
    defer testing.allocator.free(serif_bytes);
    const serif = Sfnt.init(serif_bytes) orelse return error.TestUnexpectedResult;
    var sfnt = Sfnt.init(bytes) orelse return error.TestUnexpectedResult;
    sfnt.fallback = &serif;
    var bench: Bench = undefined;
    bench.init(sfnt.fonts());
    defer bench.deinit();
    const l = &bench.layout;
    const at16 = fontAt(16);
    const face = try l.face(&at16);
    // STIX Two Math's x: 8 pixels above the baseline, none below.
    var ink = math_font.inkOf(l, face, "x", false).?;
    try testing.expectEqual(@as(i32, 8 * unit), ink.ascent);
    try testing.expectEqual(@as(i32, 0), ink.descent);
    // Ʒ, which it lacks, in Liberation Serif's glyph: 10.48 and 3.46
    // pixels, rounded out.
    ink = math_font.inkOf(l, face, "\u{01B7}", false).?;
    try testing.expectEqual(@as(i32, 11 * unit), ink.ascent);
    try testing.expectEqual(@as(i32, 4 * unit), ink.descent);
    ink = math_font.inkOf(l, face, "x\u{01B7}", false).?;
    try testing.expectEqual(@as(i32, 11 * unit), ink.ascent);
    try testing.expectEqual(@as(i32, 4 * unit), ink.descent);
    // Read from right to left: ( as ), as tall.
    ink = math_font.inkOf(l, face, "(", true).?;
    try testing.expectEqual(@as(i32, 12 * unit), ink.ascent);
    try testing.expectEqual(@as(i32, 4 * unit), ink.descent);
    // A space has no ink.
    try testing.expectEqual(@as(?seam.Fonts.Ink, null), math_font.inkOf(l, face, " ", false));
    // A seam that tells no ink: the face's own glyphs alone, the one it
    // lacks adding nothing.
    var vtable = sfnt.fonts().vtable.*;
    vtable.ink = null;
    var own: Bench = undefined;
    own.init(.{ .context = &sfnt, .vtable = &vtable });
    defer own.deinit();
    const own_face = try own.layout.face(&at16);
    try testing.expectEqual(@as(?seam.Fonts.Ink, null), math_font.inkOf(&own.layout, own_face, "\u{01B7}", false));
    ink = math_font.inkOf(&own.layout, own_face, "x\u{01B7}", false).?;
    try testing.expectEqual(@as(i32, 8 * unit), ink.ascent);
}
