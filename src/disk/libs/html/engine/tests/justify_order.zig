// SPDX-License-Identifier: MIT
//! A justified line's opportunities counted and given out in Blink's
//! orders (html.library 1.68): counted in the order of the line's text -
//! from its end where the line reads from right to left -, the one
//! after the last taken off (`SetupJustificationOpportunity`); given out
//! in the order of the line's texts, a text read from right to left from
//! its end (`JustifyResults`). A line of Hebrew whose last text in the
//! content begins with a space is justified, its spaces each widened
//! once; an inline block of `inter-character` after cursive letters
//! moves along by what widens before it, and the character after it
//! has none before it then. The numbers are Chrome 159's, measured in
//! Ahem with Liberation Sans for the Hebrew and Noto Sans Arabic for
//! the Arabic, set here in the font of fixed advances (`seam.Fixed`),
//! each character 20 wide at 20 pixels, its levels a small bidirectional
//! algorithm's (`levelsOf`) for Hebrew among Latin letters and spaces.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const utf8 = @import("sdk").utility.utf8;

/// The levels of a text of Hebrew letters (strong right to left),
/// Latin letters and CJK characters (strong left to right) and anything
/// else neutral, by Unicode's bidirectional algorithm as far as such a
/// text takes it (P2, P3, N1, N2, I1, I2): a run of neutrals between two
/// strong characters of one direction of that direction, else the
/// paragraph's.
fn levelsOf(_: *anyopaque, text: []const u8, base: seam.Base, out: []u8) bool {
    const Kind = enum { l, r, n };
    const kindOf = struct {
        fn of(char: u32) Kind {
            return switch (char) {
                0x590...0x5FF, 0x600...0x6FF => .r,
                'A'...'Z', 'a'...'z', 0x3040...0x9FFF => .l,
                else => .n,
            };
        }
    }.of;
    var para: u8 = if (base == .right_to_left) 1 else 0;
    if (base == .first_strong) {
        var at: usize = 0;
        while (at < text.len) {
            switch (kindOf(utf8.next(text, &at))) {
                .l => break,
                .r => {
                    para = 1;
                    break;
                },
                .n => {},
            }
        }
    }
    var at: usize = 0;
    var before: Kind = if (para == 1) .r else .l;
    while (at < text.len) {
        const start = at;
        const kind = kindOf(utf8.next(text, &at));
        var direction = kind;
        if (kind == .n) {
            // The next strong character, or the paragraph's end.
            var ahead = at;
            var after: Kind = if (para == 1) .r else .l;
            while (ahead < text.len) {
                const k = kindOf(utf8.next(text, &ahead));
                if (k != .n) {
                    after = k;
                    break;
                }
            }
            direction = if (before == after) before else if (para == 1) .r else .l;
        } else before = kind;
        const level: u8 = if (direction == .r) 1 else para * 2;
        @memset(out[start..at], level);
    }
    return true;
}

var vtable: seam.Fonts.VTable = undefined;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined, .fixed = .{ .share = 64 } };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = fonts: {
                const plain = laid.fixed.fonts();
                vtable = plain.vtable.*;
                vtable.levels = levelsOf;
                break :fonts .{ .context = plain.context, .vtable = &vtable };
            },
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn box(laid: *Laid, id: []const u8) !page_mod.Rect {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        return laid.page.nodeBox(n) orelse error.NoBox;
    }
};

const style =
    \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; line-height: 20px; width: 300px;
    \\text-align: justify; text-align-last: justify } .c { text-justify: inter-character }
    \\i { display: inline-block; width: 20px; height: 20px }</style>
;

test "a line read from right to left counted from its end: its spaces widened, a text beginning with one last in the content too" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div dir=rtl>אב <span id=a>גד</span> הו</div>
        \\<div dir=rtl><span id=b>אב</span> גד</div>
        \\<div dir=rtl>אב<span id=c> גד</span></div>
    );
    defer laid.deinit();
    // 160 of text, 140 at its two spaces: הו at the left, גד after
    // the first.
    try testing.expectEqual(@as(i32, 130 * unit), (try laid.box("a")).x);
    // 100 of text, 200 at its space, which the last text in the
    // content begins with: אב at the right.
    try testing.expectEqual(@as(i32, 260 * unit), (try laid.box("b")).x);
    // The space in the span, widened: the span from the left to אב.
    try testing.expectEqual(@as(i32, 0), (try laid.box("c")).x);
    try testing.expectEqual(@as(i32, 260 * unit), (try laid.box("c")).width);
}

test "inter-character: one before an inline block after cursive letters, and then none before the character after it" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class=c>X<i id=i></i>مرح <span id=x>X</span></div>
        \\<div class=c>مرح<i id=j></i><span id=y>X</span></div>
    );
    defer laid.deinit();
    // 140 of text, 160 at four places, 40 each: after X, before م,
    // before and after the space.
    try testing.expectEqual(@as(i32, 60 * unit), (try laid.box("i")).x);
    try testing.expectEqual(@as(i32, 280 * unit), (try laid.box("x")).x);
    // 100 of text, 200 counted at two places - before the block and
    // before X -, given out before the block and after X: X right
    // after the block, the rest past it.
    try testing.expectEqual(@as(i32, 160 * unit), (try laid.box("j")).x);
    try testing.expectEqual(@as(i32, 180 * unit), (try laid.box("y")).x);
}
