// SPDX-License-Identifier: MIT
//! Host tests of where a line of Chinese, Japanese or Korean text may
//! break (unicode.library 1.10's `LineTailoring.cjk`, html.library
//! 1.53): U+301C WAVE DASH and U+30A0 KATAKANA-HIRAGANA DOUBLE HYPHEN
//! start a line only in text of those languages, as Chrome 158 breaks
//! it - `<p style="width: 0">中〜中</p>` measured there in each language
//! and `line-break`. Laid out with the font of fixed advances
//! (`seam.Fixed`): every character half the em across.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

/// How many lines the paragraph `<p lang=LANG style="line-break: BREAK;
/// width: 0">TEXT</p>` is laid out in; no `lang` where `lang` is null.
fn linesOf(lang: ?[]const u8, line_break: []const u8, text: []const u8) !usize {
    var room: [256]u8 = undefined;
    const html = if (lang) |l|
        try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0\"><p lang=\"{s}\" style=\"line-break: {s}; width: 0\">{s}</p>", .{ l, line_break, text })
    else
        try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0\"><p style=\"line-break: {s}; width: 0\">{s}</p>", .{ line_break, text });
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);
    const p = page.root.?.first.?.first.?;
    return (p.lines orelse return error.TestUnexpectedResult).lines.len;
}

test "a wave dash starts a line in Japanese, Chinese and Korean with line-break: normal, not in text of no language" {
    // Chrome: 中 / 〜 / 中 in ja, zh and ko; 中〜 / 中 without a language.
    try testing.expectEqual(@as(usize, 3), try linesOf("ja", "normal", "中〜中"));
    try testing.expectEqual(@as(usize, 3), try linesOf("ja-JP", "normal", "中〜中"));
    try testing.expectEqual(@as(usize, 3), try linesOf("zh", "normal", "中〜中"));
    try testing.expectEqual(@as(usize, 3), try linesOf("ko", "normal", "中〜中"));
    try testing.expectEqual(@as(usize, 2), try linesOf(null, "normal", "中〜中"));
    try testing.expectEqual(@as(usize, 2), try linesOf("en", "normal", "中〜中"));
    // The double hyphen as the wave dash.
    try testing.expectEqual(@as(usize, 3), try linesOf("ja", "normal", "中゠中"));
    try testing.expectEqual(@as(usize, 2), try linesOf(null, "normal", "中゠中"));
}

test "a wave dash starts a line with line-break: loose too, with auto only in Chinese, never with strict" {
    try testing.expectEqual(@as(usize, 3), try linesOf("ja", "loose", "中〜中"));
    try testing.expectEqual(@as(usize, 2), try linesOf(null, "loose", "中〜中"));
    try testing.expectEqual(@as(usize, 2), try linesOf("ja", "auto", "中〜中"));
    try testing.expectEqual(@as(usize, 2), try linesOf("ko", "auto", "中〜中"));
    try testing.expectEqual(@as(usize, 3), try linesOf("zh", "auto", "中〜中"));
    try testing.expectEqual(@as(usize, 3), try linesOf("zh-Hant", "auto", "中〜中"));
    try testing.expectEqual(@as(usize, 2), try linesOf("ja", "strict", "中〜中"));
}
