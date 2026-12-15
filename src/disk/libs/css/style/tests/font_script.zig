// SPDX-License-Identifier: MIT
//! Host tests of css.library 1.38's `css.Font.script`: the script of the
//! element's language - its own `lang`, the one above it, else the
//! document's (`CSSA_Language`) - kept in its font group, as
//! `css.FontMetrics.script` has it, for the program to shape its text in
//! that language (Chrome's `locl` forms: a fullwidth colon on the left of
//! its square in simplified Chinese, in its middle in Japanese); two
//! elements of one style but another language's script do not share it;
//! the field sits in what was the struct's padding, so an older
//! css.library's groups are as large.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div, span { display: block }
    \\span { display: inline }
;

fn enter(cascade: *Cascade, name: [*:0]const u8, class: ?[*:0]const u8, lang: ?[*:0]const u8, root: bool) !*const css.Style {
    const classes = [_][*:0]const u8{class orelse ""};
    const e = css.Element{
        .name = name,
        .classes = &classes,
        .class_count = if (class != null) 1 else 0,
        .lang = lang,
        .flags = .{ .root = root },
    };
    return (try cascade.enter(&e)).?;
}

test "css.Font.script (1.38): the script of the element's language - its own, inherited, the document's - in its font group" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800, .language = "zh-TW" });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.c { font: 20px sans-serif }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    // The document's language where none is given.
    const root = try enter(cascade, "html", null, null, true);
    try testing.expectEqual(css.FontScript.zh_hant, root.font.script);
    // Siblings of the same class, each in its own language: the colon
    // and dot test of text-spacing-trim's three columns.
    const ja = try enter(cascade, "div", "c", "ja", false);
    try testing.expectEqual(css.FontScript.ja, ja.font.script);
    // Inherited by what has no language of its own.
    const inner = try enter(cascade, "span", null, null, false);
    try testing.expectEqual(css.FontScript.ja, inner.font.script);
    cascade.leave();
    cascade.leave();
    const hans = try enter(cascade, "div", "c", "zh-hans", false);
    try testing.expectEqual(css.FontScript.zh_hans, hans.font.script);
    // Not the Japanese sibling's group, though all else is the same.
    try testing.expect(hans.font != ja.font);
    try testing.expectEqual(ja.font.size, hans.font.size);
    cascade.leave();
    const hant = try enter(cascade, "div", "c", "zh-Hant", false);
    try testing.expectEqual(css.FontScript.zh_hant, hant.font.script);
    cascade.leave();
    const ko = try enter(cascade, "div", "c", "ko", false);
    try testing.expectEqual(css.FontScript.ko, ko.font.script);
    cascade.leave();
    // A language of no script of its own: none, the document's not
    // taken.
    const en = try enter(cascade, "div", "c", "en", false);
    try testing.expectEqual(css.FontScript.none, en.font.script);
    cascade.leave();
    // Two of one language share as before.
    const again = try enter(cascade, "div", "c", "ja", false);
    try testing.expectEqual(css.FontScript.ja, again.font.script);
    cascade.leave();
    cascade.leave();
}

test "css.Font.script (1.38): none on a page of no language, and in the padding a css.library before 1.38 left" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    try cascade.addSheet(system);
    const root = try enter(cascade, "html", null, null, true);
    try testing.expectEqual(css.FontScript.none, root.font.script);
    const div = try enter(cascade, "div", null, null, false);
    try testing.expectEqual(css.FontScript.none, div.font.script);
    cascade.leave();
    cascade.leave();
    // The field takes no room the struct did not have: a group of an
    // older css.library is as large, its padding read in its place -
    // which is why a program reads it only from 1.38 on.
    const end = @offsetOf(css.Font, "variant_emoji") + @sizeOf(css.VariantEmoji);
    try testing.expectEqual(end, @offsetOf(css.Font, "script"));
    try testing.expectEqual(std.mem.alignForward(usize, end, @alignOf(css.Font)), @sizeOf(css.Font));
}
