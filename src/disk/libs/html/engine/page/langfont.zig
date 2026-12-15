// SPDX-License-Identifier: MIT
//! The families of text in Japanese, Korean or Chinese, as Chrome 159
//! picks them on Linux (since 1.64): its generic families have a family
//! of their own for each of those scripts (Chrome's font preferences,
//! `webkit.webprefs.fonts.*.Jpan` and the rest, by `GenericFontFamily
//! Settings`) - the standard one, CSS's initial value, `sans-serif`,
//! `cursive` and `fantasy` Noto Sans CJK of the language's region,
//! `monospace` in Japanese Noto Sans Mono CJK JP, `serif` Noto Serif
//! CJK of the region (since 1.68, which the 64-bit disks have; Hong
//! Kong's and Macao's the traditional one, Taiwan's, as fontconfig
//! gives Chrome) -, and a list none of whose families the system has
//! ends in the standard one. So a page in `lang=ja` is drawn in Noto
//! Sans CJK JP, its Latin letters too, and its lines are as high as that
//! font makes them.
//!
//! A box's language is its element's `lang` (`xml:lang`), or that of
//! the nearest element over it that has one, else the document's own -
//! its `<meta http-equiv="content-language">`'s (`pragmaScript`), as
//! Chrome 159 takes it; its script is the one
//! Chrome takes the families by: `ja` Japanese, `ko` Korean, `zh`
//! Chinese - traditional for Taiwan, Hong Kong and Macao or `Hant`,
//! simplified else -, a script subtag deciding where there is one.
//!
//! The boxes in such a language are given a style of their own before
//! they are laid out (`apply`): the cascade's, its font a copy whose
//! families are those Chrome tries, the family of the script named
//! before the generic one it stands for - one the disk has not is
//! passed over as any. The copies are kept by the cascade's style and
//! the script (`Cache`), so boxes that shared a style share its copy,
//! and a box laid out again keeps the one it has; a style the page is
//! given again for a state (`restyle.zig`) is turned the same way. The standard family is CSS's initial `font-family`,
//! which css.library names `-webkit-standard` (since 1.35), as Chrome
//! does, its generic family `serif`.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const Pool = memory_mod.Pool;
const PointerMap = memory_mod.PointerMap;
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const states = @import("../states.zig");
const box_mod = @import("box.zig");
const Box = box_mod.Box;
const Node = tree.Node;
const Error = memory_mod.Error;

/// The scripts whose generic families are their own.
pub const Script = enum(u8) {
    none,
    japanese,
    korean,
    simplified,
    traditional,

    /// The family Chrome's standard and `sans-serif` families are for
    /// the script, as the system has it.
    pub fn sans(s: Script) [:0]const u8 {
        return switch (s) {
            .none => "",
            .japanese => "Noto Sans CJK JP",
            .korean => "Noto Sans CJK KR",
            .simplified => "Noto Sans CJK SC",
            .traditional => "Noto Sans CJK TC",
        };
    }

    /// Its `monospace` family where it has one of its own: Japanese
    /// alone (Chrome's `IDS_FIXED_FONT_FAMILY_JAPANESE`).
    pub fn mono(s: Script) ?[:0]const u8 {
        return if (s == .japanese) "Noto Sans Mono CJK JP" else null;
    }

    /// Its `serif` family, as Chrome 159 on Linux takes it (fontconfig's
    /// `serif:lang=ja` and the rest; since 1.68).
    pub fn serif(s: Script) [:0]const u8 {
        return switch (s) {
            .none => "",
            .japanese => "Noto Serif CJK JP",
            .korean => "Noto Serif CJK KR",
            .simplified => "Noto Serif CJK SC",
            .traditional => "Noto Serif CJK TC",
        };
    }
};

/// The name css.library gives CSS's initial `font-family`, Chrome's
/// standard family; a page may name it too.
pub const standard_name = "-webkit-standard";

/// The script of the language `lang`, a BCP 47 tag, that Chrome picks a
/// generic family by.
pub fn scriptOfLanguage(lang: []const u8) Script {
    var parts = mem.tokenizeAny(u8, lang, "-_");
    const primary = parts.next() orelse return .none;
    var script: ?[]const u8 = null;
    var region: ?[]const u8 = null;
    // BCP 47: extended language subtags of three letters, a script of
    // four, a region of two letters or three digits.
    while (parts.next()) |part| {
        if (part.len == 4 and script == null and region == null) {
            script = part;
        } else if (region == null and (part.len == 2 or (part.len == 3 and std.ascii.isDigit(part[0])))) {
            region = part;
        } else if (part.len > 4 or part.len == 1) {
            break;
        }
    }
    if (script) |s| {
        if (eq(s, "jpan") or eq(s, "hira") or eq(s, "kana") or eq(s, "hrkt")) return .japanese;
        if (eq(s, "kore") or eq(s, "hang")) return .korean;
        if (eq(s, "hans")) return .simplified;
        if (eq(s, "hant")) return .traditional;
        if (!eq(s, "hani")) return .none;
    }
    if (eq(primary, "ja")) return .japanese;
    if (eq(primary, "ko")) return .korean;
    if (eq(primary, "zh")) {
        if (region) |r| {
            if (eq(r, "tw") or eq(r, "hk") or eq(r, "mo")) return .traditional;
        }
        return .simplified;
    }
    return .none;
}

fn eq(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// Whether `f` is the standard family: CSS's initial value, or a page's
/// `-webkit-standard`.
fn isStandard(f: css.Family) bool {
    return mem.eql(u8, mem.span(f.name), standard_name);
}

/// The families Chrome tries for `families` in a language of `script`:
/// the script's own before the standard, `sans-serif` and `serif`
/// families - and `monospace` where it has one -, the standard one's
/// after the last. Into `out`, which holds `families.len * 2 + 1`: how
/// many.
pub fn familiesFor(families: []const css.Family, script: Script, out: []css.Family) usize {
    const sans = css.Family{ .name = script.sans().ptr };
    var n: usize = 0;
    var last_sans = false;
    for (families) |f| {
        // `cursive` and `fantasy` too: Chrome has none of its own for
        // the script, and takes the standard one.
        if (isStandard(f) or f.generic == .sans_serif or f.generic == .cursive or f.generic == .fantasy) {
            if (!last_sans) {
                out[n] = sans;
                n += 1;
            }
        } else if (f.generic == .monospace) {
            if (script.mono()) |name| {
                out[n] = .{ .name = name.ptr };
                n += 1;
            }
        } else if (f.generic == .serif) {
            out[n] = .{ .name = script.serif().ptr };
            n += 1;
        }
        out[n] = f;
        n += 1;
        last_sans = false;
        if (out[n - 1].generic == .none and mem.eql(u8, mem.span(out[n - 1].name), script.sans())) last_sans = true;
    }
    // None had: the standard family's.
    var named = false;
    for (out[0..n]) |f| {
        if (f.generic == .none and mem.eql(u8, mem.span(f.name), script.sans())) named = true;
    }
    if (!named) {
        out[n] = sans;
        n += 1;
    }
    return n;
}

/// A style made for a script: the cascade's it was made of.
pub const Made = struct { original: *const css.Style, script: Script };

/// The styles and fonts made for the scripts, by the cascade's and the
/// script; the scripts of the elements met. In the page's boxes' pool,
/// forgotten with them (`clear`).
pub const Cache = struct {
    styles: [4]PointerMap(*const css.Style) = @splat(.{}),
    fonts: [4]PointerMap(*const css.Font) = @splat(.{}),
    made: PointerMap(Made) = .{},
    /// Each element's script, one more than `Script`'s value; 0 not
    /// found yet.
    scripts: PointerMap(u8) = .{},
    /// Whether the document has an element whose language has a script
    /// of its own, or its own language has: null not looked for since
    /// its boxes were made.
    any: ?bool = null,
    /// The script of the document's own language (`pragmaScript`),
    /// which an element no `lang` reaches is in: found with `any`.
    document: Script = .none,

    pub fn clear(c: *Cache) void {
        for (&c.styles) |*m| m.clear();
        for (&c.fonts) |*m| m.clear();
        c.made.clear();
        c.scripts.clear();
        c.any = null;
        c.document = .none;
    }

    pub fn deinit(c: *Cache, memory: Memory) void {
        for (&c.styles) |*m| m.deinit(memory);
        for (&c.fonts) |*m| m.deinit(memory);
        c.made.deinit(memory);
        c.scripts.deinit(memory);
    }

    /// `style` as boxes in a language of `script` are given it.
    pub fn styleFor(c: *Cache, memory: Memory, pool: *Pool, style: *const css.Style, script: Script) Error!*const css.Style {
        if (script == .none or c.made.get(style) != null) return style;
        const at = @intFromEnum(script) - 1;
        if (c.styles[at].get(style)) |made| return made.*;
        const font = try c.fontFor(memory, pool, style.font, script);
        const own = pool.create(css.Style) orelse return error.OutOfMemory;
        own.* = style.*;
        own.font = font;
        try c.styles[at].put(memory, style, own);
        try c.made.put(memory, own, .{ .original = style, .script = script });
        return own;
    }

    fn fontFor(c: *Cache, memory: Memory, pool: *Pool, font: *const css.Font, script: Script) Error!*const css.Font {
        const at = @intFromEnum(script) - 1;
        if (c.fonts[at].get(font)) |made| return made.*;
        const families = font.families[0..font.family_count];
        const room = pool.alloc(css.Family, families.len * 2 + 1) orelse return error.OutOfMemory;
        const n = familiesFor(families, script, room);
        const own = pool.create(css.Font) orelse return error.OutOfMemory;
        own.* = font.*;
        own.families = room.ptr;
        own.family_count = @intCast(n);
        try c.fonts[at].put(memory, font, own);
        return own;
    }

    /// The cascade's style `style` was made of, else `style`.
    pub fn originalOf(c: *const Cache, style: *const css.Style) *const css.Style {
        const made = c.made.get(style) orelse return style;
        return made.original;
    }

    /// The script of `node`'s language, by the nearest element from it
    /// up that has a `lang`, else the document's.
    fn scriptOfNode(c: *Cache, memory: Memory, node: *const Node) Error!Script {
        var at: ?*const Node = node;
        var found: Script = c.document;
        while (at) |n| : (at = flat.parentOf(n)) {
            if (n.kind != tree.ELEMENT) continue;
            if (c.scripts.get(n)) |s| {
                if (s.* != 0) {
                    found = @enumFromInt(s.* - 1);
                    break;
                }
            }
            if (states.languageOf(n)) |lang| {
                found = scriptOfLanguage(mem.span(lang));
                break;
            }
        }
        // Each element passed on the way in it.
        at = node;
        while (at) |n| : (at = flat.parentOf(n)) {
            if (n.kind != tree.ELEMENT) continue;
            if (c.scripts.get(n)) |s| if (s.* != 0) break;
            try c.scripts.put(memory, n, @intFromEnum(found) + 1);
            if (states.languageOf(n) != null) break;
        }
        return found;
    }

    /// Each box from `root` down given the style of its language's
    /// script: its own, its first line's and its marker's. Boxes made
    /// for a script keep theirs.
    pub fn apply(c: *Cache, memory: Memory, pool: *Pool, root: *Box, document: *const Node) Error!void {
        c.lookFor(document);
        if (!c.any.?) return;
        var at: ?*Box = root;
        var script: Script = .none;
        while (at) |b| {
            script = if (b.node) |n| try c.scriptOfNode(memory, n) else if (b.parent) |p| scriptOfBox(c, p) else .none;
            if (script != .none) {
                b.style = try c.styleFor(memory, pool, b.style, script);
                if (b.line) |l| b.line = try c.styleFor(memory, pool, l, script);
            }
            if (b.marker) |marker| {
                if (script != .none) marker.style = try c.styleFor(memory, pool, marker.style, script);
            }
            // Down, else on, else up and on.
            if (b.first) |f| {
                at = f;
                continue;
            }
            var up: ?*Box = b;
            at = null;
            while (up) |u| {
                if (u == root) break;
                if (u.next) |n| {
                    at = n;
                    break;
                }
                up = u.parent;
            }
        }
    }

    /// Whether the document has an element in a language with a script
    /// of its own, and its own language's script, found once.
    fn lookFor(c: *Cache, document: *const Node) void {
        if (c.any != null) return;
        c.document = pragmaScript(document);
        c.any = c.document != .none or holdsScript(document);
    }

    /// The script of `node`'s language, as `apply` finds its box's
    /// (since 1.65): for what is written out rather than laid out as
    /// boxes - an inline `<svg>`, its text and its units of a font
    /// (`inline_svg.Units`).
    pub fn scriptAt(c: *Cache, memory: Memory, node: *const Node) Error!Script {
        var top = node;
        while (top.parent) |p| top = p;
        c.lookFor(top);
        if (!c.any.?) return .none;
        return c.scriptOfNode(memory, node);
    }

    /// The script a box's style was made for, else none.
    fn scriptOfBox(c: *Cache, b: *const Box) Script {
        const made = c.made.get(b.style) orelse return .none;
        return made.script;
    }
};

/// The script of the document's own language, HTML's pragma-set default
/// language, as Chrome 159 picks the families of an element no `lang`
/// reaches by it: the `content` of its last `<meta
/// http-equiv="content-language">` - its first run of what is not white
/// space -, one that holds a comma passed over, as `line.zig`'s
/// `documentLanguage` reads it for hyphenation.
fn pragmaScript(document: *const Node) Script {
    const tag = pragmaLanguage(document) orelse return .none;
    return scriptOfLanguage(tag);
}

/// The document's own language, HTML's pragma-set default language
/// (4.2.5.3), as `pragmaScript` reads it: the tag in the `content` of its
/// last `<meta http-equiv="content-language">` that has one; null for
/// none. What the page's cascade is told (`seam.Settings.
/// document_language`, since 1.66): `:lang()` and the script its fonts
/// are measured in take it, as Chrome 159's do.
pub fn pragmaLanguage(document: *const Node) ?[]const u8 {
    const white = " \t\n\r\x0C";
    var found: ?[]const u8 = null;
    var at: ?*const Node = document;
    while (at) |n| : (at = tree.nextInTree(n, document)) {
        if (!tree.isHtml(n, .meta)) continue;
        const equiv = tree.attributeValue(n, "http-equiv") orelse continue;
        if (!std.ascii.eqlIgnoreCase(equiv, "content-language")) continue;
        const content = tree.attributeValue(n, "content") orelse continue;
        if (mem.indexOfScalar(u8, content, ',') != null) continue;
        const from = mem.trimStart(u8, content, white);
        const tag = from[0 .. mem.indexOfAny(u8, from, white) orelse from.len];
        if (tag.len == 0) continue;
        found = tag;
    }
    return found;
}

/// Whether an element from `node` down has a language with a script of
/// its own.
fn holdsScript(node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| {
        if (n.kind == tree.ELEMENT) {
            if (states.languageOf(n)) |lang| {
                if (scriptOfLanguage(mem.span(lang)) != .none) return true;
            }
        }
        if (n.first) |f| {
            at = f;
            continue;
        }
        var up: ?*const Node = n;
        at = null;
        while (up) |u| {
            if (u == node) break;
            if (u.next) |x| {
                at = x;
                break;
            }
            up = u.parent;
        }
    }
    return false;
}

// --- tests ---------------------------------------------------------------------

test "the script Chrome picks a generic family by" {
    const t = std.testing;
    try t.expectEqual(Script.japanese, scriptOfLanguage("ja"));
    try t.expectEqual(Script.japanese, scriptOfLanguage("ja-JP"));
    try t.expectEqual(Script.none, scriptOfLanguage("ja-Latn"));
    try t.expectEqual(Script.korean, scriptOfLanguage("ko-KR"));
    try t.expectEqual(Script.simplified, scriptOfLanguage("zh"));
    try t.expectEqual(Script.simplified, scriptOfLanguage("zh-CN"));
    try t.expectEqual(Script.traditional, scriptOfLanguage("zh-TW"));
    try t.expectEqual(Script.traditional, scriptOfLanguage("zh-HK"));
    try t.expectEqual(Script.traditional, scriptOfLanguage("zh-Hant"));
    try t.expectEqual(Script.simplified, scriptOfLanguage("zh-Hans-TW"));
    try t.expectEqual(Script.none, scriptOfLanguage("zh-yue-Latn"));
    try t.expectEqual(Script.traditional, scriptOfLanguage("zh-yue-HK"));
    try t.expectEqual(Script.none, scriptOfLanguage("en"));
    try t.expectEqual(Script.none, scriptOfLanguage(""));
}

test "the families Chrome tries in Japanese" {
    const t = std.testing;
    var out: [16]css.Family = undefined;
    const initial = [_]css.Family{.{ .name = standard_name, .generic = .serif }};
    var n = familiesFor(&initial, .japanese, &out);
    try t.expectEqual(@as(usize, 2), n);
    try t.expectEqualStrings("Noto Sans CJK JP", mem.span(out[0].name));
    try t.expectEqual(css.Generic.serif, out[1].generic);
    // `serif` Noto Serif CJK of the region first (since 1.68).
    const serif = [_]css.Family{.{ .name = "serif", .generic = .serif }};
    n = familiesFor(&serif, .japanese, &out);
    try t.expectEqual(@as(usize, 3), n);
    try t.expectEqualStrings("Noto Serif CJK JP", mem.span(out[0].name));
    try t.expectEqual(css.Generic.serif, out[1].generic);
    try t.expectEqualStrings("Noto Sans CJK JP", mem.span(out[2].name));
    n = familiesFor(&serif, .traditional, &out);
    try t.expectEqualStrings("Noto Serif CJK TC", mem.span(out[0].name));
    try t.expectEqualStrings("Noto Sans CJK TC", mem.span(out[2].name));
    const mono = [_]css.Family{ .{ .name = "Foo" }, .{ .name = "monospace", .generic = .monospace } };
    n = familiesFor(&mono, .japanese, &out);
    try t.expectEqual(@as(usize, 4), n);
    try t.expectEqualStrings("Foo", mem.span(out[0].name));
    try t.expectEqualStrings("Noto Sans Mono CJK JP", mem.span(out[1].name));
    try t.expectEqual(css.Generic.monospace, out[2].generic);
    try t.expectEqualStrings("Noto Sans CJK JP", mem.span(out[3].name));
    n = familiesFor(&mono, .korean, &out);
    try t.expectEqual(@as(usize, 3), n);
    try t.expectEqualStrings("Noto Sans CJK KR", mem.span(out[2].name));
}
