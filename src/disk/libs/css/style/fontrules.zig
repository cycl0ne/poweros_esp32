// SPDX-License-Identifier: MIT
//! A page's own fonts (since 1.12): the `@font-face`,
//! `@font-feature-values` and `@font-palette-values` rules of a
//! cascade's sheets, read when the sheets are put in order (`build` in
//! `cascade.zig`) - those whose media and conditions hold - into what the
//! program and the computed values need of them.
//!
//! **A face** (`css.FontFace`) is a rule with a family and a source the
//! library answers for, its descriptors read as CSS Fonts 4 §4 has them:
//! each of `src`'s entries on its own - one that is none, or of a format
//! or technology the library does not answer for (`supports.zig`), left
//! out (§4.3.1); ranges of weights, widths and angles put in order;
//! `unicode-range` read again with unicode-ranges on. Of a descriptor
//! written twice the last that is one counts; one with `!important` is
//! none. The faces are in the order of their rules, which a later one
//! wins a tie by (§5.1).
//!
//! **Feature values** (§6.9.1) give an alternate's names numbers for
//! families: `font-variant-alternates: swash(fancy)` is `swsh 2` and
//! `cswh 2` for a family of `@font-feature-values Name { @swash { fancy:
//! 2 } }` (`alternates`). **A palette** (§9.2) is the rule its
//! `<dashed-ident>` names: its families, the palette it starts from and
//! the colours it replaces (`palette`). Of two rules of one name, and of
//! two names of one block, the later counts; layers are not looked at.
//!
//! What is read is in an arena of its own, emptied when the sheets are
//! put in order again.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const grammar = @import("grammar.zig");
const Match = grammar.Match;
const properties = @import("properties.zig");
const intern = @import("intern.zig");
const calc = @import("calc.zig");
const colour = @import("colour.zig");
const computed = @import("computed.zig");
const supports = @import("supports.zig");
const sheet_module = @import("sheet.zig");
const Sheet = sheet_module.Sheet;
const Kept = sheet_module.Kept;

pub const Error = error{OutOfMemory};

/// A `@font-palette-values` read.
pub const Palette = struct {
    name: []const u8,
    families: []const [*:0]const u8 = &.{},
    base_kind: css.PaletteBase = .first,
    base: u32 = 0,
    colours: []const css.PaletteColour = &.{},
};

/// The alternates `@font-feature-values` names numbers of, as
/// `font-variant-alternates` names them.
pub const AlternateKind = enum(u8) { stylistic, styleset, character_variant, swash, ornaments, annotation };

const alternate_names = [_]struct { []const u8, AlternateKind }{
    .{ "stylistic", .stylistic }, .{ "styleset", .styleset },   .{ "character-variant", .character_variant },
    .{ "swash", .swash },         .{ "ornaments", .ornaments }, .{ "annotation", .annotation },
};

/// A name of an alternate for a family, and its numbers.
const FeatureValue = struct {
    family: []const u8,
    kind: AlternateKind,
    name: []const u8,
    numbers: []const u32,
};

/// The most features a list holds (`font-feature-settings` with the
/// alternates); those after are passed over.
pub const max_features = 64;

pub const FontRules = struct {
    arena: intern.Arena,
    faces: List(css.FontFace) = .{},
    palettes: List(Palette) = .{},
    feature_values: List(FeatureValue) = .{},

    pub fn init(backing: Memory) FontRules {
        return .{ .arena = .{ .backing = backing } };
    }

    /// Everything given back.
    pub fn clear(f: *FontRules) void {
        f.arena.reset();
        f.faces = .{};
        f.palettes = .{};
        f.feature_values = .{};
    }

    fn memory(f: *FontRules) Memory {
        return f.arena.memory();
    }

    /// A rule of `sheet` read, if it is one of the three; `scratch` for
    /// what is given back before it returns.
    pub fn add(f: *FontRules, sheet: *const Sheet, rule: *const Kept, scratch: Memory) Error!void {
        switch (rule.kind) {
            .font_face => try f.face(sheet, rule, scratch),
            .font_feature_values => try f.featureValues(sheet, rule, scratch),
            .font_palette_values => try f.palette(sheet, rule, scratch),
            else => {},
        }
    }

    /// The palette named `name`: the last rule of the name.
    pub fn paletteNamed(f: *const FontRules, name: []const u8) ?*const Palette {
        var i = f.palettes.len;
        while (i > 0) {
            i -= 1;
            const p = &f.palettes.items()[i];
            if (std.mem.eql(u8, p.name, name)) return p;
        }
        return null;
    }

    /// The numbers `name` of `kind` has in the first of `families` that
    /// names it; the last of its names counts.
    fn numbersOf(f: *const FontRules, families: []const css.Family, kind: AlternateKind, name: []const u8) ?[]const u32 {
        for (families) |family| {
            if (family.generic != .none) continue;
            const wanted = std.mem.span(family.name);
            var i = f.feature_values.len;
            while (i > 0) {
                i -= 1;
                const v = f.feature_values.items()[i];
                if (v.kind == kind and std.mem.eql(u8, v.name, name) and std.ascii.eqlIgnoreCase(v.family, wanted)) return v.numbers;
            }
        }
        return null;
    }

    // --- @font-face ------------------------------------------------------------------

    fn face(f: *FontRules, sheet: *const Sheet, rule: *const Kept, scratch: Memory) Error!void {
        var r = Reader{ .f = f, .scratch = scratch, .values = &sheet.declared.values };
        defer r.store.deinit(scratch);
        var items: List(syntax.Item) = .{};
        defer items.deinit(scratch);
        try syntax.blockContents(scratch, r.values, rule.block, &items);
        var result = css.FontFace{ .family = undefined, .source_count = 0, .sources = undefined };
        var family: ?[*:0]const u8 = null;
        var sources: ?[]const css.FontSource = null;
        for (items.items()) |d| {
            if (d.kind != .declaration or d.important) continue;
            const name = r.values.string(d.name);
            const descriptor = descriptorOf(name) orelse continue;
            switch (descriptor) {
                .font_family => if (try r.match(&family_grammar, d.prelude)) |matches| {
                    family = try r.familyText(matches[0]);
                },
                .src => if (try r.sources(d.prelude)) |list| {
                    sources = list;
                },
                .font_style => if (try r.match(&style_grammar, d.prelude)) |matches| r.style(matches, &result),
                .font_weight => if (try r.match(&weight_grammar, d.prelude)) |matches| {
                    var range = [2]f32{ 400, 400 };
                    var n: usize = 0;
                    var auto = false;
                    for (matches) |m| {
                        if (m.role != .leaf) continue;
                        const value: f32 = if (m.node.kind == .keyword) switch (m.node.text[0] | 0x20) {
                            'a' => blk: {
                                auto = true;
                                break :blk 400;
                            },
                            'b' => 700,
                            else => 400,
                        } else @floatCast(try r.numberOf(m));
                        if (n < 2) range[n] = value;
                        n += 1;
                    }
                    result.weight = ordered(range, n);
                    result.auto.weight = auto;
                },
                .font_width => if (try r.match(&width_grammar, d.prelude)) |matches| {
                    var range = [2]f32{ 100, 100 };
                    var n: usize = 0;
                    var auto = false;
                    for (matches) |m| {
                        if (m.role != .leaf) continue;
                        var value: f32 = 100;
                        if (m.node.kind == .keyword) {
                            if (std.ascii.eqlIgnoreCase(m.node.text, "auto")) auto = true;
                            value = widthOf(m.node.text);
                        } else value = @floatCast(try r.numberOf(m));
                        if (n < 2) range[n] = value;
                        n += 1;
                    }
                    result.width = ordered(range, n);
                    result.auto.width = auto;
                },
                .unicode_range => if (try r.unicodeRanges(d.prelude)) |ranges| {
                    result.range_count = @intCast(ranges.len);
                    result.ranges = ranges.ptr;
                },
                .font_feature_settings => if (try r.match(&features_grammar, d.prelude)) |matches| {
                    var list: [max_features]css.FeatureSetting = undefined;
                    const n = try featureSettings(r.values, matches, &r, &list);
                    result.feature_count = @intCast(n);
                    result.features = if (n == 0) null else (try f.keepList(css.FeatureSetting, list[0..n])).ptr;
                },
                .font_variation_settings => if (try r.match(&variations_grammar, d.prelude)) |matches| {
                    var list: [max_features]css.AxisSetting = undefined;
                    const n = try r.variationSettings(matches, &list);
                    result.variation_count = @intCast(n);
                    result.variations = if (n == 0) null else (try f.keepList(css.AxisSetting, list[0..n])).ptr;
                },
                .font_display => if (try r.match(&display_grammar, d.prelude)) |matches| {
                    result.display = computed.enumOf(css.FontDisplay, matches[0].node.text) orelse .auto;
                },
                .ascent_override, .descent_override, .line_gap_override => if (try r.match(&override_grammar, d.prelude)) |matches| {
                    const value: f32 = if (matches[0].node.kind == .keyword) -1 else @floatCast(try r.numberOf(matches[0]) / 100);
                    switch (descriptor) {
                        .ascent_override => result.ascent_override = value,
                        .descent_override => result.descent_override = value,
                        else => result.line_gap_override = value,
                    }
                },
                .size_adjust => if (try r.match(&size_adjust_grammar, d.prelude)) |matches| {
                    result.size_adjust = @floatCast(try r.numberOf(matches[0]) / 100);
                },
            }
        }
        const family_name = family orelse return;
        const source_list = sources orelse return;
        result.family = family_name;
        result.source_count = @intCast(source_list.len);
        result.sources = source_list.ptr;
        if (sheet.address.len > 0) result.base = try f.text(sheet.address);
        if (!f.faces.append(f.memory(), result)) return error.OutOfMemory;
    }

    // --- @font-feature-values --------------------------------------------------------

    fn featureValues(f: *FontRules, sheet: *const Sheet, rule: *const Kept, scratch: Memory) Error!void {
        var r = Reader{ .f = f, .scratch = scratch, .values = &sheet.declared.values };
        defer r.store.deinit(scratch);
        const families = try r.match(&families_grammar, rule.prelude) orelse return;
        var names: List([]const u8) = .{};
        defer names.deinit(scratch);
        for (families) |m| {
            if (m.role != .leaf) continue;
            if (!names.append(scratch, std.mem.span(try r.familyText(m)))) return error.OutOfMemory;
        }
        var items: List(syntax.Item) = .{};
        defer items.deinit(scratch);
        try syntax.blockContents(scratch, r.values, rule.block, &items);
        for (items.items()) |block| {
            if (block.kind != .at_rule) continue;
            const kind = alternateOf(r.values.string(block.name)) orelse continue;
            const inner = block.block orelse continue;
            var declarations: List(syntax.Item) = .{};
            defer declarations.deinit(scratch);
            try syntax.blockContents(scratch, r.values, syntax.inside(r.values, inner), &declarations);
            for (declarations.items()) |d| {
                if (d.kind != .declaration or d.important) continue;
                var numbers: [8]u32 = undefined;
                var n: usize = 0;
                var cursor = syntax.Cursor.of(r.values, d.prelude);
                const sound = while (true) {
                    cursor.skipWhitespace();
                    if (cursor.done()) break n > 0;
                    const v = cursor.value();
                    if (v.kind != .number or !v.flags.integer or v.number < 0 or n == numbers.len) break false;
                    numbers[n] = @intFromFloat(@min(v.number, 65535));
                    n += 1;
                    cursor.skip();
                };
                // Stylistic, swash, ornaments and annotation take one
                // number, character-variant one or two, styleset any.
                const most: usize = switch (kind) {
                    .styleset => numbers.len,
                    .character_variant => 2,
                    else => 1,
                };
                if (!sound or n > most) continue;
                const name = try f.text(r.values.string(d.name));
                const kept = try f.keepList(u32, numbers[0..n]);
                for (names.items()) |family| {
                    if (!f.feature_values.append(f.memory(), .{ .family = family, .kind = kind, .name = std.mem.span(name), .numbers = kept })) return error.OutOfMemory;
                }
            }
        }
    }

    // --- @font-palette-values --------------------------------------------------------

    fn palette(f: *FontRules, sheet: *const Sheet, rule: *const Kept, scratch: Memory) Error!void {
        var r = Reader{ .f = f, .scratch = scratch, .values = &sheet.declared.values };
        defer r.store.deinit(scratch);
        var cursor = syntax.Cursor.of(r.values, rule.prelude);
        cursor.skipWhitespace();
        if (cursor.kind() != .ident) return;
        const name = r.values.string(cursor.value().value);
        if (!syntax.isCustomName(name)) return;
        cursor.skip();
        cursor.skipWhitespace();
        if (!cursor.done()) return;
        var result = Palette{ .name = try f.slice(name) };
        var items: List(syntax.Item) = .{};
        defer items.deinit(scratch);
        try syntax.blockContents(scratch, r.values, rule.block, &items);
        for (items.items()) |d| {
            if (d.kind != .declaration or d.important) continue;
            const descriptor = r.values.string(d.name);
            if (std.ascii.eqlIgnoreCase(descriptor, "font-family")) {
                const matches = try r.match(&families_grammar, d.prelude) orelse continue;
                var list: List([*:0]const u8) = .{};
                for (matches) |m| {
                    if (m.role != .leaf) continue;
                    if (!list.append(f.memory(), try r.familyText(m))) return error.OutOfMemory;
                }
                result.families = list.items();
            } else if (std.ascii.eqlIgnoreCase(descriptor, "base-palette")) {
                const matches = try r.match(&base_grammar, d.prelude) orelse continue;
                const m = matches[0];
                if (m.node.kind == .keyword) {
                    result.base_kind = if (std.ascii.eqlIgnoreCase(m.node.text, "light")) .light else .dark;
                    result.base = 0;
                } else {
                    result.base_kind = .index;
                    result.base = @intFromFloat(@min(@max(try r.numberOf(m), 0), 65535));
                }
            } else if (std.ascii.eqlIgnoreCase(descriptor, "override-colors")) {
                const matches = try r.match(&colours_grammar, d.prelude) orelse continue;
                var list: List(css.PaletteColour) = .{};
                var index: u32 = 0;
                const sound = for (matches) |m| {
                    if (m.role != .leaf) continue;
                    if (m.node.kind == .basic and m.node.basic == .integer) {
                        index = @intFromFloat(@min(@max(try r.numberOf(m), 0), 65535));
                        continue;
                    }
                    // An absolute colour: one that needs no element.
                    const parsed = r.store.colours.items()[m.payload];
                    const c = switch (parsed) {
                        .colour => |c| c,
                        .later => break false,
                    };
                    if (!list.append(f.memory(), .{ .index = index, .colour = computed.fromColour(c) })) return error.OutOfMemory;
                } else true;
                if (sound) result.colours = list.items();
            }
        }
        if (!f.palettes.append(f.memory(), result)) return error.OutOfMemory;
    }

    // --- copies ----------------------------------------------------------------------

    /// A copy of `bytes` in the arena, a zero after it.
    fn text(f: *FontRules, bytes: []const u8) Error![*:0]const u8 {
        const copy = f.memory().alloc(u8, bytes.len + 1) orelse return error.OutOfMemory;
        @memcpy(copy[0..bytes.len], bytes);
        copy[bytes.len] = 0;
        return @ptrCast(copy.ptr);
    }

    fn slice(f: *FontRules, bytes: []const u8) Error![]const u8 {
        return std.mem.span(try f.text(bytes));
    }

    fn keepList(f: *FontRules, comptime T: type, items: []const T) Error![]const T {
        const kept = f.memory().alloc(T, @max(items.len, 1)) orelse return error.OutOfMemory;
        @memcpy(kept[0..items.len], items);
        return kept[0..items.len];
    }
};

// --- the descriptors' grammars ---------------------------------------------------------

const compile = grammar.compile;
const family_grammar = compile("<family-name>");
const families_grammar = compile("<family-name>#");
const source_grammar = compile("<url> [ format( [ <string> | <ident> ] ) ]? [ tech( <ident># ) ]? | local( <family-name> )");
const style_grammar = compile("auto | normal | italic | oblique [ <angle [-90deg,90deg]>{1,2} ]?");
const weight_grammar = compile("auto | <font-weight-absolute>{1,2}");
const width_grammar = compile("auto | [ normal | <percentage [0,∞]> | ultra-condensed | extra-condensed | condensed | semi-condensed | semi-expanded | expanded | extra-expanded | ultra-expanded ]{1,2}");
const features_grammar = compile("normal | <feature-tag-value>#");
const variations_grammar = compile("normal | [ <opentype-tag> <number> ]#");
const display_grammar = compile("auto | block | swap | fallback | optional");
const override_grammar = compile("normal | <percentage [0,∞]>");
const size_adjust_grammar = compile("<percentage [0,∞]>");
const base_grammar = compile("light | dark | <integer [0,∞]>");
const colours_grammar = compile("[ <integer [0,∞]> <color> ]#");

const Descriptor = enum {
    font_family,
    src,
    font_style,
    font_weight,
    font_width,
    unicode_range,
    font_feature_settings,
    font_variation_settings,
    font_display,
    ascent_override,
    descent_override,
    line_gap_override,
    size_adjust,
};

/// A `@font-face` descriptor by its name, in any case; `font-stretch` is
/// `font-width`'s old name.
fn descriptorOf(name: []const u8) ?Descriptor {
    if (std.ascii.eqlIgnoreCase(name, "font-stretch")) return .font_width;
    return computed.enumOf(Descriptor, name);
}

fn alternateOf(name: []const u8) ?AlternateKind {
    for (alternate_names) |pair| if (std.ascii.eqlIgnoreCase(name, pair[0])) return pair[1];
    return null;
}

/// A width's keyword as a percentage (CSS Fonts 4 §2.4).
fn widthOf(word: []const u8) f32 {
    const table = [_]struct { []const u8, f32 }{
        .{ "ultra-condensed", 50 },  .{ "extra-condensed", 62.5 }, .{ "condensed", 75 },       .{ "semi-condensed", 87.5 },
        .{ "semi-expanded", 112.5 }, .{ "expanded", 125 },         .{ "extra-expanded", 150 }, .{ "ultra-expanded", 200 },
    };
    for (table) |pair| if (std.ascii.eqlIgnoreCase(word, pair[0])) return pair[1];
    return 100;
}

/// A range of one or two values, the lower first.
fn ordered(range: [2]f32, n: usize) [2]f32 {
    if (n < 2) return .{ range[0], range[0] };
    return .{ @min(range[0], range[1]), @max(range[0], range[1]) };
}

/// What reads one rule's descriptors: the sheet's values, matched with a
/// store of its own.
const Reader = struct {
    f: *FontRules,
    scratch: Memory,
    values: *const syntax.Values,
    store: grammar.Store = .{},

    /// The matches of `range` against `node`; null when it does not
    /// match. They stay until the next call.
    fn match(r: *Reader, node: *const grammar.Node, range: syntax.Range) Error!?[]const Match {
        const trimmed = syntax.trim(r.values, range);
        if (trimmed.isEmpty()) return null;
        r.store.matches.len = 0;
        var matcher = grammar.Matcher{ .values = r.values, .store = &r.store, .memory = r.scratch, .lookup = properties.grammars };
        if (!try matcher.matchAll(node, trimmed)) return null;
        return r.store.matches.items();
    }

    /// A number, percentage or angle (in degrees); a math function worked
    /// out with the default font's sizes.
    pub fn number(r: *Reader, m: Match) Error!f64 {
        return r.numberOf(m);
    }

    fn numberOf(r: *Reader, m: Match) Error!f64 {
        const t = &r.values.items()[m.start];
        if (!m.is_calc) {
            if (t.kind == .dimension) return colour.degrees(t.number, r.values.string(t.value)) orelse t.number;
            return t.number;
        }
        const env = calc.Environment{};
        var scratch: calc.Tree = .{};
        defer scratch.deinit(r.scratch);
        const root = calc.simplify(&r.store.tree, m.payload, &scratch, r.scratch, .{ .environment = &env }) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Complex => return 0,
        };
        const n = calc.numeric(&scratch, root) orelse return 0;
        return if (std.math.isNan(n.number)) 0 else n.number;
    }

    /// A family's name: a string's text, or the words one space apart.
    fn familyText(r: *Reader, m: Match) Error![*:0]const u8 {
        const items = r.values.items();
        if (items[m.start].kind == .string) return r.f.text(r.values.string(items[m.start].value));
        var words: List(u8) = .{};
        defer words.deinit(r.scratch);
        var cursor = syntax.Cursor.of(r.values, .{ .start = m.start, .end = m.end });
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done()) break;
            if (words.len > 0 and !words.append(r.scratch, ' ')) return error.OutOfMemory;
            for (r.values.string(cursor.value().value)) |c| if (!words.append(r.scratch, c)) return error.OutOfMemory;
            cursor.skip();
        }
        return r.f.text(words.items());
    }

    /// `src`: each entry between commas matched on its own, those that
    /// are none or that ask what the library does not answer for left
    /// out; null when none is left.
    fn sources(r: *Reader, range: syntax.Range) Error!?[]const css.FontSource {
        var list: List(css.FontSource) = .{};
        var cursor = syntax.Cursor.of(r.values, range);
        while (!cursor.done()) {
            const start = cursor.at;
            while (!cursor.done() and cursor.kind() != .comma) cursor.skip();
            const entry = syntax.Range{ .start = start, .end = cursor.at };
            if (!cursor.done()) cursor.skip();
            const matches = try r.match(&source_grammar, entry) orelse continue;
            const source = try r.sourceOf(matches) orelse continue;
            if (!list.append(r.f.memory(), source)) return error.OutOfMemory;
        }
        if (list.len == 0) return null;
        return list.items();
    }

    fn sourceOf(r: *Reader, matches: []const Match) Error!?css.FontSource {
        var result = css.FontSource{ .kind = .url, .text = "" };
        var function: []const u8 = "";
        var function_end: usize = 0;
        for (matches, 0..) |m, i| {
            if (i >= function_end) function = "";
            switch (m.role) {
                .function => {
                    function = m.node.text;
                    function_end = i + 1 + m.inner;
                    if (std.ascii.eqlIgnoreCase(function, "local")) result.kind = .local;
                },
                .leaf => {
                    const t = &r.values.items()[m.start];
                    if (m.node.kind == .basic and m.node.basic == .url) {
                        result.text = try r.f.text(grammar.urlText(r.values, m.start));
                    } else if (m.node.kind == .basic and m.node.basic == .family_name) {
                        result.text = try r.familyText(m);
                    } else if (std.ascii.eqlIgnoreCase(function, "format")) {
                        result.format = formatOf(r.values.string(t.value)) orelse return null;
                    } else if (std.ascii.eqlIgnoreCase(function, "tech")) {
                        if (!techInto(&result.techs, r.values.string(t.value))) return null;
                    }
                },
                else => {},
            }
        }
        return result;
    }

    fn style(r: *Reader, matches: []const Match, result: *css.FontFace) void {
        var angles = [2]f32{ 14, 14 };
        var n: usize = 0;
        result.auto.style = false;
        result.style = .normal;
        result.angle = .{ 0, 0 };
        for (matches) |m| {
            if (m.role != .leaf) continue;
            if (m.node.kind == .keyword) {
                const word = m.node.text;
                if (std.ascii.eqlIgnoreCase(word, "auto")) {
                    result.auto.style = true;
                } else if (std.ascii.eqlIgnoreCase(word, "italic")) {
                    result.style = .italic;
                } else if (std.ascii.eqlIgnoreCase(word, "oblique")) {
                    result.style = .oblique;
                }
            } else {
                const value: f32 = @floatCast(r.numberOf(m) catch 0);
                if (n < 2) angles[n] = value;
                n += 1;
            }
        }
        if (result.style == .oblique) result.angle = if (n == 0) angles else ordered(angles, n);
    }

    /// `font-variation-settings` of a face: each axis once, the last
    /// setting of it kept, in the order of their tags.
    fn variationSettings(r: *Reader, matches: []const Match, list: *[max_features]css.AxisSetting) Error!usize {
        var n: usize = 0;
        var pending: ?[4]u8 = null;
        for (matches) |m| {
            if (m.role != .leaf or m.node.kind != .basic) continue;
            if (m.node.basic == .opentype_tag) {
                pending = r.values.string(r.values.items()[m.start].value)[0..4].*;
            } else if (pending) |tag| {
                const value: f32 = @floatCast(try r.numberOf(m));
                pending = null;
                for (list[0..n]) |*setting| {
                    if (std.mem.eql(u8, &setting.tag, &tag)) {
                        setting.value = value;
                        break;
                    }
                } else if (n < list.len) {
                    list[n] = .{ .tag = tag, .value = value };
                    n += 1;
                }
            }
        }
        std.sort.insertion(css.AxisSetting, list[0..n], {}, struct {
            fn less(_: void, one: css.AxisSetting, two: css.AxisSetting) bool {
                return std.mem.order(u8, &one.tag, &two.tag) == .lt;
            }
        }.less);
        return n;
    }

    /// `unicode-range`: the descriptor's text read again with
    /// unicode-ranges on, ranges between commas; null when one is not a
    /// range of code points, its end before its start or past U+10FFFF.
    fn unicodeRanges(r: *Reader, range: syntax.Range) Error!?[]const css.UnicodeRange {
        const trimmed = syntax.trim(r.values, range);
        if (trimmed.isEmpty()) return null;
        const items = r.values.items();
        const from = items[trimmed.start].from;
        const to = items[trimmed.end - 1].to;
        var again = try syntax.read(r.scratch, r.values.text[from..to], .{ .unicode_ranges = true });
        defer again.deinit(r.scratch);
        var list: List(css.UnicodeRange) = .{};
        var cursor = syntax.Cursor.of(&again, again.all());
        while (true) {
            cursor.skipWhitespace();
            if (cursor.kind() != .unicode_range) return null;
            const v = cursor.value();
            const first: u32 = @intFromFloat(v.number);
            const last = v.repr;
            if (first > last or last > 0x10FFFF) return null;
            if (!list.append(r.f.memory(), .{ .first = first, .last = last })) return error.OutOfMemory;
            cursor.skip();
            cursor.skipWhitespace();
            if (cursor.done()) break;
            if (cursor.kind() != .comma) return null;
            cursor.skip();
        }
        return list.items();
    }
};

/// The format `format()` names, if the library answers for it.
fn formatOf(word: []const u8) ?css.FontFormat {
    for (supports.font_formats) |pair| {
        if (!std.ascii.eqlIgnoreCase(word, pair[0])) continue;
        if (!pair[1]) return null;
        return computed.enumOf(css.FontFormat, word);
    }
    return null;
}

/// A technology `tech()` names set in `techs`; false if the library
/// does not answer for it.
fn techInto(techs: *css.FontTechs, word: []const u8) bool {
    for (supports.font_techs) |pair| {
        if (!std.ascii.eqlIgnoreCase(word, pair[0])) continue;
        if (!pair[1]) return false;
        var lower: [24]u8 = undefined;
        for (word, 0..) |c, i| lower[i] = if (c == '-') '_' else std.ascii.toLower(c);
        inline for (@typeInfo(css.FontTechs).@"struct".fields) |field| {
            if (field.type == bool and std.mem.eql(u8, field.name, lower[0..word.len])) @field(techs, field.name) = true;
        }
        return true;
    }
    return false;
}

// --- features ------------------------------------------------------------------------------

/// `font-feature-settings`' value as CSS Fonts 4 computes it: each
/// feature once, the last setting of it kept, in the order of their tags;
/// a feature without a number, or `on`, 1, `off` 0. `numbers` works out
/// a number's math function (`number(m)`). Those past `list` are passed
/// over.
pub fn featureSettings(values: *const syntax.Values, matches: []const Match, numbers: anytype, list: []css.FeatureSetting) Error!usize {
    var n: usize = 0;
    for (matches, 0..) |m, i| {
        if (m.role != .leaf or m.node.kind != .basic or m.node.basic != .opentype_tag) continue;
        const tag = values.string(values.items()[m.start].value)[0..4].*;
        var value: u32 = 1;
        if (i + 1 < matches.len and matches[i + 1].role == .leaf) {
            const next = matches[i + 1];
            if (next.node.kind == .keyword) {
                if (std.ascii.eqlIgnoreCase(next.node.text, "off")) value = 0;
            } else if (next.node.kind == .basic and next.node.basic == .integer) {
                const number = try numbers.number(next);
                value = if (number <= 0) 0 else @intFromFloat(@min(number, 0xFFFF_FFFF));
            }
        }
        add(list, &n, .{ .tag = tag, .value = value });
    }
    sortFeatures(list[0..n]);
    return n;
}

/// A feature put in the list, or its value replaced if it is there.
fn add(list: []css.FeatureSetting, n: *usize, feature: css.FeatureSetting) void {
    for (list[0..n.*]) |*known| {
        if (std.mem.eql(u8, &known.tag, &feature.tag)) {
            known.* = feature;
            return;
        }
    }
    if (n.* == list.len) return;
    list[n.*] = feature;
    n.* += 1;
}

pub fn sortFeatures(list: []css.FeatureSetting) void {
    std.sort.insertion(css.FeatureSetting, list, {}, struct {
        fn less(_: void, one: css.FeatureSetting, two: css.FeatureSetting) bool {
            return std.mem.order(u8, &one.tag, &two.tag) == .lt;
        }
    }.less);
}

/// The features `font-variant-alternates` (`written`, as the computed
/// value keeps it) asks of a font of `families`, added to `list` after
/// its first `n` - a feature there already is not added again (§7.2:
/// `font-feature-settings` wins) -: `historical-forms` is `hist`, the
/// others what `@font-feature-values` numbers their names for the first
/// family of `families` that names them (§6.8): a name none does is
/// passed over. The count of the list is answered; it is not sorted.
pub fn alternates(rules: ?*const FontRules, memory: Memory, families: []const css.Family, written: []const u8, list: []css.FeatureSetting, n: usize) Error!usize {
    var count = n;
    const settings = n;
    var values = try syntax.read(memory, written, .{});
    defer values.deinit(memory);
    var cursor = syntax.Cursor.of(&values, values.all());
    while (true) {
        cursor.skipWhitespace();
        if (cursor.done()) break;
        const v = cursor.value();
        if (v.kind == .ident and std.ascii.eqlIgnoreCase(values.string(v.value), "historical-forms")) {
            alternate(list, settings, &count, "hist".*, 1);
        } else if (v.kind == .function) {
            if (alternateOf(values.string(v.value))) |kind| if (rules) |f| {
                var inner = syntax.Cursor.of(&values, syntax.inside(&values, cursor.at));
                while (true) {
                    inner.skipWhitespace();
                    if (inner.done()) break;
                    if (inner.kind() == .ident) {
                        if (f.numbersOf(families, kind, values.string(inner.value().value))) |numbers| {
                            featuresOf(kind, numbers, list, settings, &count);
                        }
                    }
                    inner.skip();
                }
            };
        }
        cursor.skip();
    }
    return count;
}

/// What an alternate's numbers ask (CSS Fonts 4 §6.8): `salt`, `ss01`
/// to `ss99` for each of a styleset's, `cv01` to `cv99` with the second
/// number, `swsh` and `cswh`, `ornm`, `nalt`.
fn featuresOf(kind: AlternateKind, numbers: []const u32, list: []css.FeatureSetting, settings: usize, count: *usize) void {
    if (numbers.len == 0) return;
    switch (kind) {
        .stylistic => alternate(list, settings, count, "salt".*, numbers[0]),
        .styleset => for (numbers) |number| {
            if (number >= 1 and number <= 99) alternate(list, settings, count, numbered("ss", number), 1);
        },
        .character_variant => if (numbers[0] >= 1 and numbers[0] <= 99) {
            alternate(list, settings, count, numbered("cv", numbers[0]), if (numbers.len > 1) numbers[1] else 1);
        },
        .swash => {
            alternate(list, settings, count, "swsh".*, numbers[0]);
            alternate(list, settings, count, "cswh".*, numbers[0]);
        },
        .ornaments => alternate(list, settings, count, "ornm".*, numbers[0]),
        .annotation => alternate(list, settings, count, "nalt".*, numbers[0]),
    }
}

fn numbered(comptime prefix: *const [2]u8, number: u32) [4]u8 {
    return .{ prefix[0], prefix[1], '0' + @as(u8, @intCast(number / 10)), '0' + @as(u8, @intCast(number % 10)) };
}

/// An alternate's feature put after the settings, unless they or the
/// alternates before it have its tag.
fn alternate(list: []css.FeatureSetting, settings: usize, count: *usize, tag: [4]u8, value: u32) void {
    for (list[0..count.*], 0..) |*known, i| {
        if (!std.mem.eql(u8, &known.tag, &tag)) continue;
        if (i >= settings) known.value = value;
        return;
    }
    if (count.* == list.len) return;
    list[count.*] = .{ .tag = tag, .value = value, .alternate = true };
    count.* += 1;
}
