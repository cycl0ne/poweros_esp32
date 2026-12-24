// SPDX-License-Identifier: MIT
//! Round r35's second review (html.library 1.73): text decorations down
//! a column in their styles - dotted, dashed and wavy drawn as effects
//! turned onto the column as Blink turns a vertical text's frame,
//! double as two bands -, where across they were already; the rules of
//! case of a text's language (`transform.applyIn`). Fixed fonts: each
//! character half its size wide.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
const unicode_tests = @import("_unicode.zig");
const transform = @import("../page/transform.zig");
const css = @import("sdk").css;
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const tree.Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The lines of a style drawn as effects for the element `id`, with
    /// their items' corners (64ths).
    fn decoLines(laid: *Laid, id: []const u8, out: *[8]fx.DecoLine, corners: *[8][2]i32) !usize {
        const n = try laid.node(id);
        const effects = laid.page.fx.effects.items();
        var count: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            switch (effects[item.effect]) {
                .deco => |d| {
                    if (count == out.len) break;
                    out[count] = d;
                    corners[count] = .{ item.x, item.y };
                    count += 1;
                },
                else => {},
            }
        }
        return count;
    }

    /// The bands drawn for the element `id` down a column, `wide`
    /// pixels wide: their lefts, in pixels.
    fn bands(laid: *Laid, id: []const u8, wide: i32, out: *[8]i32) !usize {
        const n = try laid.node(id);
        var count: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .rect or item.box.node != n or item.width != wide * unit) continue;
            if (count == out.len) break;
            out[count] = @divFloor(item.x, unit);
            count += 1;
        }
        return count;
    }
};

test "dotted, dashed and wavy decorations down a column drawn turned, clockwise or in sideways-lr counterclockwise (1.73)" {
    const modes = [_]struct { mode: []const u8, turn: u8 }{
        .{ .mode = "vertical-rl", .turn = 1 },
        .{ .mode = "vertical-lr", .turn = 1 },
        .{ .mode = "sideways-rl", .turn = 1 },
        .{ .mode = "sideways-lr", .turn = 2 },
    };
    for (modes) |m| {
        for ([_][]const u8{ "dotted", "dashed", "wavy" }) |style| {
            var html: [320]u8 = undefined;
            const page = try std.fmt.bufPrint(&html, "<div style=\"writing-mode: {s}; font-size: 20px\"><span id=s style=\"text-decoration: underline {s}\">XXXX</span></div>", .{ m.mode, style });
            var laid: Laid = undefined;
            try laid.init(page);
            defer laid.deinit();
            var lines: [8]fx.DecoLine = undefined;
            var corners: [8][2]i32 = undefined;
            try testing.expectEqual(@as(usize, 1), try laid.decoLines("s", &lines, &corners));
            try testing.expectEqual(m.turn, lines[0].turn);
            // Along the text's 40 pixels, down the column.
            try testing.expectEqual(@as(f32, 40), lines[0].length);
            const box = laid.page.nodeBox(try laid.node("s")) orelse return error.NoBox;
            // Turned about the item's corner: the line's start where the
            // text's line-left end is - its top, its bottom read up.
            const start_y: f32 = if (m.turn == 1)
                @as(f32, @floatFromInt(corners[0][1])) / unit + lines[0].x
            else
                @as(f32, @floatFromInt(corners[0][1])) / unit - lines[0].x;
            const want: f32 = @as(f32, @floatFromInt(if (m.turn == 1) box.y else box.y + box.height)) / unit;
            try testing.expectApproxEqAbs(want, start_y, 1);
        }
    }
}

test "a double decoration down a column is two bands, the second the thickness and a pixel further from the text (1.73)" {
    var laid: Laid = undefined;
    try laid.init("<div style=\"writing-mode: vertical-rl; font-size: 20px\"><span id=u style=\"text-decoration: underline double\">XXXX</span><span id=o style=\"text-decoration: overline double\">XXXX</span></div>");
    defer laid.deinit();
    var under: [8]i32 = undefined;
    var over: [8]i32 = undefined;
    try testing.expectEqual(@as(usize, 2), try laid.bands("u", 2, &under));
    try testing.expectEqual(@as(usize, 2), try laid.bands("o", 2, &over));
    // Down `vertical-rl` the under side is the left: the underline's
    // second band further left, the overline's further right, three
    // pixels - two of thickness and one - from the first.
    try testing.expectEqual(@as(i32, -3), under[1] - under[0]);
    try testing.expectEqual(@as(i32, 3), over[1] - over[0]);
}

test "a line through down a column in a style of its own (1.73)" {
    var laid: Laid = undefined;
    try laid.init("<div style=\"writing-mode: vertical-rl; font-size: 20px\"><span id=s style=\"text-decoration: line-through wavy\">XXXX</span></div>");
    defer laid.deinit();
    var lines: [8]fx.DecoLine = undefined;
    var corners: [8][2]i32 = undefined;
    try testing.expectEqual(@as(usize, 1), try laid.decoLines("s", &lines, &corners));
    try testing.expectEqual(fx.DecoStyle.wavy, lines[0].style);
}

/// `text` written in `kind` by the rules of `lang`, as UTF-8 into `out`.
fn cased(kind: css.TextTransformKind, lang: []const u8, text: []const u8, out: []u8) ![]const u8 {
    const t = css.TextTransform{ .kind = kind };
    const tailoring = transform.tailoringOf(lang);
    var n: usize = 0;
    var i: usize = 0;
    var word_start = true;
    var title_i_end: usize = 0;
    while (i < text.len) {
        const r = std.unicode.utf8Decode(text[i..][0..try std.unicode.utf8ByteSequenceLength(text[i])]) catch unreachable;
        const title = kind == .capitalize and word_start and r != ' ';
        var into: [3]u32 = undefined;
        const done = transform.applyIn(unicode_tests.base(), t, tailoring, text, i, r, title, false, i == title_i_end and i > 0, &into);
        for (done.chars) |c| n += try std.unicode.utf8Encode(@intCast(c), out[n..]);
        if (title and (r == 'i' or r == 'I')) title_i_end = i + done.length;
        word_start = r == ' ';
        i += done.length;
    }
    return out[0..n];
}

test "the rules of case of a text's language: Turkish, Lithuanian, Greek and Dutch (1.73)" {
    var buffer: [64]u8 = undefined;
    try testing.expectEqualStrings("İI", try cased(.uppercase, "tr", "iı", &buffer));
    try testing.expectEqualStrings("iıi", try cased(.lowercase, "az-Latn", "İII\u{307}", &buffer));
    try testing.expectEqualStrings("i\u{307}\u{300}j\u{307}\u{301}", try cased(.lowercase, "lt", "ÌJ\u{301}", &buffer));
    try testing.expectEqualStrings("I\u{300}", try cased(.uppercase, "lt", "i\u{307}\u{300}", &buffer));
    try testing.expectEqualStrings("ΚΑΛΗΜΕΡΑ ΑΥΡΙΟ", try cased(.uppercase, "el", "καλημέρα αύριο", &buffer));
    try testing.expectEqualStrings("ΝΕΡΑΪΔΑ", try cased(.uppercase, "el", "Νεράιδα", &buffer));
    try testing.expectEqualStrings("ΗΣΟΥΝ Ή ΕΓΩ", try cased(.uppercase, "el", "ήσουν ή εγώ", &buffer));
    try testing.expectEqualStrings("IJsland", try cased(.capitalize, "nl", "ijsland", &buffer));
    // Without a language, Unicode's own case.
    try testing.expectEqualStrings("ΚΑΛΗΜΈΡΑ", try cased(.uppercase, "", "καλημέρα", &buffer));
    try testing.expectEqualStrings("Ijsland", try cased(.capitalize, "en", "ijsland", &buffer));
    // Turkish in another script than Latin: Unicode's own.
    try testing.expectEqualStrings("i\u{307}", try cased(.lowercase, "tr-Cyrl", "İ", &buffer));
    try testing.expectEqualStrings("ı", try cased(.lowercase, "tr-Latn-TR", "I", &buffer));
}

test "an anonymous block after a block is no first formatted line: not indented (1.73)" {
    var laid: Laid = undefined;
    try laid.init("<body style=\"margin: 0\"><div style=\"text-indent: 40px; width: 400px\">AA<div>B</div>CC</div>");
    defer laid.deinit();
    // The block, its anonymous blocks and the one between.
    const outer = laid.page.root.?.first.?.first.?;
    const first = outer.first.?;
    const after = first.next.?.next.?;
    try testing.expectEqual(@as(i32, 40 * unit), first.lines.?.fragments[0].x);
    try testing.expectEqual(@as(i32, 40 * unit), first.next.?.lines.?.fragments[0].x);
    try testing.expectEqual(@as(i32, 0), after.lines.?.fragments[0].x);
}

test "white space kept in a table's own parts is no content of the table (1.73)" {
    var laid: Laid = undefined;
    try laid.init("<div id=t style=\"display: table; white-space: pre\">\n  <div style=\"display: table-row\">\n  <div style=\"display: table-cell\">x</div>\n  </div>\n</div>");
    defer laid.deinit();
    // The table's one part, its row group; the row's one, its cell.
    var table = laid.page.root.?.first.?.first.?;
    while (table.part != .table) table = table.first.?;
    const group = table.first.?;
    try testing.expect(group.next == null);
    const row = group.first.?;
    try testing.expect(row.next == null);
    try testing.expect(row.first.?.next == null);
}
