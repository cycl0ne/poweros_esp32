// SPDX-License-Identifier: MIT
//! Host tests of css.library 1.37: CSS Text 4's `text-spacing-trim` as
//! Chrome 159 reads it - `normal | space-all | space-first | trim-start`,
//! nothing more (not `trim-both`, `trim-all`, `auto`, nor two words),
//! inherited, `normal` at first -; the script of each element's language
//! the font hook is told (`css.FontMetrics.script`): its own `lang`, the
//! one above it, else the document's (`CSSA_Language`), the parent's for
//! `font-size` in `ex`, the root's for `rex`, as Chrome 159 measures
//! them (`ex` of `sans-serif` 10.86 at 20px in `lang=ja`, Noto Sans CJK
//! JP's; 10.566 in English, Liberation Sans'); and `css.Box.
//! effective_zoom`: an element's `zoom` times its parent's on up to the
//! root, 1 for an SVG element in an `<svg>`.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const element = @import("../element.zig");
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const serialize = @import("../serialize.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div, svg, g, rect, foreignObject { display: block }
;

const svg_namespace = "http://www.w3.org/2000/svg";

fn enterWith(cascade: *Cascade, name: [*:0]const u8, namespace: ?[*:0]const u8, class: ?[*:0]const u8, lang: ?[*:0]const u8, root: bool) !*const css.Style {
    const classes = [_][*:0]const u8{class orelse ""};
    const e = css.Element{
        .name = name,
        .namespace = namespace,
        .classes = &classes,
        .class_count = if (class != null) 1 else 0,
        .lang = lang,
        .flags = .{ .root = root },
    };
    return (try cascade.enter(&e)).?;
}

fn enter(cascade: *Cascade, class: ?[*:0]const u8, lang: ?[*:0]const u8, root: bool) !*const css.Style {
    return enterWith(cascade, if (root) "html" else "div", null, class, lang, root);
}

/// `text` read as `name`'s value and written back as a specified value;
/// null where it is not read.
fn expectSpecified(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse return testing.expect(!read);
    try testing.expect(read);
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    const declaration = out.items()[0];
    try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(want, writer.buffered());
}

test "text-spacing-trim read as Chrome 159 reads it (1.37): its four keywords, in any case; not the draft's others nor two words" {
    try expectSpecified("text-spacing-trim", "normal", "normal");
    try expectSpecified("text-spacing-trim", "space-all", "space-all");
    try expectSpecified("text-spacing-trim", "space-first", "space-first");
    try expectSpecified("text-spacing-trim", "trim-start", "trim-start");
    try expectSpecified("text-spacing-trim", "Trim-Start", "trim-start");
    try expectSpecified("text-spacing-trim", "NORMAL", "normal");
    for ([_][]const u8{ "trim-both", "trim-all", "auto", "trim-end", "allow-end", "trim-adjacent", "no-compress", "trim-start allow-end", "space-all trim-start", "space-first allow-end", "none", "0" }) |refused| {
        try expectSpecified("text-spacing-trim", refused, null);
    }
    try testing.expect(properties.lookup("text-spacing") == null);
}

test "text-spacing-trim computed (1.37): normal at first, inherited, initial and an unread value as Chrome 159 has them" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { text-spacing-trim: trim-start }
        \\.b { text-spacing-trim: space-all }
        \\.c { text-spacing-trim: trim-both }
        \\.d { text-spacing-trim: initial }
        \\.e { text-spacing-trim: space-first }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, null, null, true);
    try testing.expectEqual(css.TextSpacingTrim.normal, root.text.text_spacing_trim);
    const a = try enter(cascade, "a", null, false);
    try testing.expectEqual(css.TextSpacingTrim.trim_start, a.text.text_spacing_trim);
    // Inherited, and not set again by a value not read.
    const c = try enter(cascade, "c", null, false);
    try testing.expectEqual(css.TextSpacingTrim.trim_start, c.text.text_spacing_trim);
    const d = try enter(cascade, "d", null, false);
    try testing.expectEqual(css.TextSpacingTrim.normal, d.text.text_spacing_trim);
    cascade.leave();
    cascade.leave();
    const b = try enter(cascade, "b", null, false);
    try testing.expectEqual(css.TextSpacingTrim.space_all, b.text.text_spacing_trim);
    cascade.leave();
    const e = try enter(cascade, "e", null, false);
    try testing.expectEqual(css.TextSpacingTrim.space_first, e.text.text_spacing_trim);
    cascade.leave();
    cascade.leave();
    cascade.leave();
}

test "the script of a BCP 47 language that Chrome picks a generic family by (1.37)" {
    try testing.expectEqual(css.FontScript.ja, element.scriptOfLanguage("ja"));
    try testing.expectEqual(css.FontScript.ja, element.scriptOfLanguage("ja-JP"));
    try testing.expectEqual(css.FontScript.none, element.scriptOfLanguage("ja-Latn"));
    try testing.expectEqual(css.FontScript.ko, element.scriptOfLanguage("ko-KR"));
    try testing.expectEqual(css.FontScript.ko, element.scriptOfLanguage("und-Hang"));
    try testing.expectEqual(css.FontScript.zh_hans, element.scriptOfLanguage("zh"));
    try testing.expectEqual(css.FontScript.zh_hans, element.scriptOfLanguage("zh-CN"));
    try testing.expectEqual(css.FontScript.zh_hant, element.scriptOfLanguage("zh-TW"));
    try testing.expectEqual(css.FontScript.zh_hant, element.scriptOfLanguage("zh-hk"));
    try testing.expectEqual(css.FontScript.zh_hant, element.scriptOfLanguage("zh-Hant"));
    try testing.expectEqual(css.FontScript.zh_hans, element.scriptOfLanguage("zh-Hans-TW"));
    try testing.expectEqual(css.FontScript.none, element.scriptOfLanguage("en"));
    try testing.expectEqual(css.FontScript.none, element.scriptOfLanguage(""));
}

/// A font hook whose `ex` is that of Noto Sans CJK JP at the size where
/// it is asked for a CJK script, and Liberation Sans' else; it counts
/// what it was asked for each script.
const ScriptHook = struct {
    hook: css.FontHook = .{ .function = measures },
    asked: [5]u32 = @splat(0),

    fn measures(hook: *const css.FontHook, _: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const h: *ScriptHook = @constCast(@fieldParentPtr("hook", hook));
        const at = @min(@intFromEnum(metrics.script), 4);
        h.asked[at] += 1;
        // Chrome 159 at 20px: 10.86 in Japanese, 10.566 else.
        metrics.x_height = size * (if (metrics.script == .none) @as(f32, 0.5283) else 0.543);
        return true;
    }
};

test "the font hook told the script of the element's language (1.37): its own lang, inherited, the document's; the parent's for font-size, the root's for rex" {
    var probe = ScriptHook{};
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800, .font_hook = &probe.hook, .font_size = 20 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.w { width: 100ex }
        \\.f { font-size: 2ex }
        \\.r { width: 100rex }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    _ = try enter(cascade, null, null, true);
    // No language anywhere: Latin.
    const plain = try enter(cascade, "w", null, false);
    try testing.expectApproxEqAbs(@as(f32, 1056.6), plain.box.width.value.px, 0.1);
    cascade.leave();
    // Its own lang.
    const ja = try enter(cascade, "w", "ja", false);
    try testing.expectApproxEqAbs(@as(f32, 1086), ja.box.width.value.px, 0.1);
    // Inherited.
    const inner = try enter(cascade, "w", null, false);
    try testing.expectApproxEqAbs(@as(f32, 1086), inner.box.width.value.px, 0.1);
    cascade.leave();
    // `font-size` in ex: the parent's font in the parent's language
    // (Chrome's 21.72 at 20px).
    const en = try enter(cascade, "f", "en", false);
    try testing.expectApproxEqAbs(@as(f32, 21.72), en.font.size, 0.01);
    cascade.leave();
    // rex: the root's, in its language.
    const r = try enter(cascade, "r", null, false);
    try testing.expectApproxEqAbs(@as(f32, 1056.6), r.box.width.value.px, 0.1);
    cascade.leave();
    cascade.leave();
    cascade.leave();
    try testing.expect(probe.asked[@intFromEnum(css.FontScript.ja)] > 0);
}

test "the document's language reaches the fonts' script where no lang does (1.37), as Chrome's content-language does" {
    var probe = ScriptHook{};
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800, .font_hook = &probe.hook, .font_size = 20, .language = "ja-JP" });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.w { width: 100ex }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    _ = try enter(cascade, null, null, true);
    const w = try enter(cascade, "w", null, false);
    try testing.expectApproxEqAbs(@as(f32, 1086), w.box.width.value.px, 0.1);
    cascade.leave();
    const en = try enter(cascade, "w", "en", false);
    try testing.expectApproxEqAbs(@as(f32, 1056.6), en.box.width.value.px, 0.1);
    cascade.leave();
    cascade.leave();
}

test "css.Box.effective_zoom (1.37): zoom times the parent's up to the root, 1 in an svg's drawing, its foreignObject's content its own again" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\html { zoom: 2 }
        \\.half { zoom: 50% }
        \\.three { zoom: 3 }
        \\.zero { zoom: 0 }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, null, null, true);
    try testing.expectEqual(@as(f32, 2), root.box.effective_zoom);
    const plain = try enter(cascade, null, null, false);
    try testing.expectEqual(@as(f32, 2), plain.box.effective_zoom);
    try testing.expectEqual(@as(f32, 1), plain.box.zoom);
    const half = try enter(cascade, "half", null, false);
    try testing.expectEqual(@as(f32, 1), half.box.effective_zoom);
    const three = try enter(cascade, "three", null, false);
    try testing.expectEqual(@as(f32, 3), three.box.effective_zoom);
    // `zoom: 0` is 1.
    const zero = try enter(cascade, "zero", null, false);
    try testing.expectEqual(@as(f32, 3), zero.box.effective_zoom);
    cascade.leave();
    // The outermost svg zooms; what it draws is in its user units.
    const svg = try enterWith(cascade, "svg", svg_namespace, "half", null, false);
    try testing.expectEqual(@as(f32, 1.5), svg.box.effective_zoom);
    const g = try enterWith(cascade, "g", svg_namespace, "three", null, false);
    try testing.expectEqual(@as(f32, 1), g.box.effective_zoom);
    cascade.leave();
    const foreign = try enterWith(cascade, "foreignObject", svg_namespace, null, null, false);
    try testing.expectEqual(@as(f32, 1), foreign.box.effective_zoom);
    const html_in = try enter(cascade, "three", null, false);
    try testing.expectEqual(@as(f32, 3), html_in.box.effective_zoom);
    cascade.leave();
    cascade.leave();
    cascade.leave();
    cascade.leave();
    cascade.leave();
    cascade.leave();
}
