// SPDX-License-Identifier: MIT
//! Host tests of ruby as Chrome 159 lays it out (html.library 1.64): its
//! own sheet's rules for ruby and nothing more (`look.zig`) - an `rtc`
//! inline, the `rt`s in it inline text of the ruby's size, white space
//! and `unicode-bidi` as inherited -, an annotation never wrapped, a
//! `<br>` in a ruby a space, the least width of a block with a ruby
//! as Chrome measures it (`ruby.gluedForLeast`), and the families of
//! text in Japanese, Korean and Chinese (`langfont.zig`). Laid out with
//! the font of fixed advances (`seam.Fixed`): every character half the
//! em across.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;

/// A page of `body`, laid out 400 wide, its boxes walked by the caller.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: *page_tests.HostStyler,
    fixed: *seam.Fixed,

    fn of(body: []const u8) !Laid {
        var room: [1024]u8 = undefined;
        const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0; font-size: 20px\">{s}", .{body});
        const styler = try testing.allocator.create(page_tests.HostStyler);
        styler.* = .{};
        const fixed = try testing.allocator.create(seam.Fixed);
        fixed.* = .{};
        const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        try page.layOut(400, 300);
        return .{ .doc = doc, .page = page, .styler = styler, .fixed = fixed };
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
        testing.allocator.destroy(l.styler);
        testing.allocator.destroy(l.fixed);
    }

    /// The first box from the root down of the element named `tag`.
    fn find(l: *const Laid, tag: []const u8) ?*Box {
        return findIn(l.page.root.?, tag);
    }
};

fn findIn(b: *Box, tag: []const u8) ?*Box {
    if (b.node) |n| {
        if (n.name) |name| {
            if (!b.flags.anonymous and b.pseudo == .none and mem.eql(u8, mem.span(name), tag)) return b;
        }
    }
    var at = b.first;
    while (at) |k| : (at = k.next) {
        if (findIn(k, tag)) |found| return found;
    }
    return null;
}

/// The text of the boxes from `b` down, in their order.
fn textOf(b: *const Box, out: *std.ArrayList(u8)) !void {
    if (b.kind == .text) try out.appendSlice(testing.allocator, b.text);
    var at = b.first;
    while (at) |k| : (at = k.next) try textOf(k, out);
}

test "an rtc is inline as Chrome 159 has it, the rts in it inline text of the ruby's size" {
    var l = try Laid.of("<p><ruby><rb>GG</rb><rb>HHHH</rb><rtc><rt>m</rt><rt>n</rt></rtc></ruby>");
    defer l.deinit();
    const rtc = l.find("rtc") orelse return error.TestUnexpectedResult;
    try testing.expectEqual(box_mod.Kind.@"inline", rtc.kind);
    try testing.expect(!rtc.flags.ruby_annotation);
    const rt = l.find("rt") orelse return error.TestUnexpectedResult;
    try testing.expect(!rt.flags.ruby_annotation);
    try testing.expectEqual(@as(f32, 20), rt.style.font.size);
    // Read as "GGHHHHmn".
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    try textOf(l.find("p").?, &text);
    try testing.expectEqualStrings("GGHHHHmn", text.items);
}

test "an rt inherits white space and unicode-bidi, and is half the ruby's size" {
    var l = try Laid.of("<p style=\"white-space: pre-wrap; unicode-bidi: normal\"><ruby>a<rt>x</rt></ruby>");
    defer l.deinit();
    const rt = l.find("rt") orelse return error.TestUnexpectedResult;
    try testing.expect(rt.flags.ruby_annotation);
    try testing.expectEqual(css.WhiteSpaceCollapse.preserve, rt.style.text.white_space_collapse);
    try testing.expectEqual(css.UnicodeBidi.normal, rt.style.box.unicode_bidi);
    try testing.expectEqual(@as(f32, 10), rt.style.font.size);
    const ruby = l.find("ruby") orelse return error.TestUnexpectedResult;
    try testing.expectEqual(css.UnicodeBidi.normal, ruby.style.box.unicode_bidi);
}

test "an annotation is never wrapped, though its white space lets it" {
    var l = try Laid.of("<p style=\"width: 20px\"><ruby>a<rt>xx yy zz</rt></ruby>");
    defer l.deinit();
    const rt = l.find("rt") orelse return error.TestUnexpectedResult;
    const lines = rt.lines orelse return error.TestUnexpectedResult;
    try testing.expectEqual(@as(usize, 1), lines.lines.len);
    // Eight characters of 5 pixels.
    try testing.expectEqual(seam.fromPx(40), rt.width);
}

test "a br in a ruby is a space, as Blink makes one" {
    var l = try Laid.of("<p><ruby>a<br>b<rt>x</rt></ruby>");
    defer l.deinit();
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    try textOf(l.find("ruby").?, &text);
    try testing.expectEqualStrings("a bx", text.items);
    try testing.expect(l.find("br") == null or l.find("br").?.kind == .text);
}

test "the least width of a ruby: no break before one after text, none after one without an annotation, as Chrome 159 measures it" {
    // Ten pixels a character. Chrome: お<ruby>あいう</ruby> 40, the same
    // the other way round 40, both ways 40 too; お<ruby>あい<rt>x</rt>
    // </ruby>お 60; two rubies with annotations 20.
    const cases = [_]struct { []const u8, i32 }{
        .{ "お<ruby>あいう</ruby>", 20 },
        .{ "<ruby>あいう</ruby>お", 20 },
        .{ "お<ruby>あいう</ruby>お", 20 },
        .{ "<ruby>あいう</ruby>", 10 },
        .{ "お<ruby>あい<rt>x</rt></ruby>お", 30 },
        .{ "<ruby>あ<rt>x</rt></ruby><ruby>い<rt>y</rt></ruby>", 10 },
        .{ "お <ruby>あい</ruby> お", 10 },
    };
    for (cases) |case| {
        var room: [256]u8 = undefined;
        const body = try std.fmt.bufPrint(&room, "<div style=\"width: min-content\" lang=\"en\">{s}</div>", .{case[0]});
        var l = try Laid.of(body);
        defer l.deinit();
        const div = l.find("div") orelse return error.TestUnexpectedResult;
        testing.expectEqual(seam.fromPx(@floatFromInt(case[1])), div.width) catch |e| {
            std.debug.print("{s}\n", .{case[0]});
            return e;
        };
    }
}

test "text in Japanese, Korean and Chinese is given the families Chrome 159 takes for its script" {
    var l = try Laid.of("<p lang=\"ja\">あ<span lang=\"en\">a</span><b style=\"font-family: monospace\">b</b></p><p lang=\"zh-TW\">中</p><p>x</p>");
    defer l.deinit();
    const ja = l.find("p") orelse return error.TestUnexpectedResult;
    const f = ja.style.font;
    try testing.expectEqual(@as(u32, 2), f.family_count);
    try testing.expectEqualStrings("Noto Sans CJK JP", mem.span(f.families[0].name));
    try testing.expectEqual(css.Generic.serif, f.families[1].generic);
    // In English again, the cascade's.
    const en = l.find("span") orelse return error.TestUnexpectedResult;
    try testing.expectEqual(@as(u32, 1), en.style.font.family_count);
    try testing.expectEqualStrings("-webkit-standard", mem.span(en.style.font.families[0].name));
    // Japanese monospace: Noto Sans Mono CJK JP, then the standard one's.
    const mono = l.find("b") orelse return error.TestUnexpectedResult;
    try testing.expectEqualStrings("Noto Sans Mono CJK JP", mem.span(mono.style.font.families[0].name));
    try testing.expectEqualStrings("Noto Sans CJK JP", mem.span(mono.style.font.families[mono.style.font.family_count - 1].name));
    const tw = ja.next orelse return error.TestUnexpectedResult;
    try testing.expectEqualStrings("Noto Sans CJK TC", mem.span(tw.style.font.families[0].name));
    const plain = tw.next orelse return error.TestUnexpectedResult;
    try testing.expectEqual(@as(u32, 1), plain.style.font.family_count);
}
