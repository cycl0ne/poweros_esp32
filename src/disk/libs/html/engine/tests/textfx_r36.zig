// SPDX-License-Identifier: MIT
//! Host tests of round r36's text and effects work (html.library 1.74,
//! css.library 1.44), as Chrome 159.0.8154.112 draws the same pages:
//!
//! - `-webkit-text-security`: each character as a reader counts it - a
//!   letter with its marks, an emoji, a space - masked by one disc,
//!   before white space is collapsed (Blink's `LayoutText::SecureText`);
//!   Chrome's widths of the same spans, in characters.
//! - `-webkit-box-reflect`: the box painted again in a group mirrored
//!   across its edge, its offset away, under it (Blink's reflection
//!   transform).
//! - `backdrop-filter`: a box with one is the containing block of those
//!   positioned in it, fixed ones too (Filter Effects 2's 3.1).
//! - `filter: url()` on an HTML box: the page's `<filter>` run on it.
//!
//! The font is the seam's fixed one, each character an em wide.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{ .share = 64 },
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(laid: *Laid, text: []const u8) !void {
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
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

    /// An element's border box: across, down, wide, high, in pixels.
    fn box(laid: *Laid, id: []const u8) ![4]f32 {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        return .{ @as(f32, @floatFromInt(r.x)) / unit, @as(f32, @floatFromInt(r.y)) / unit, @as(f32, @floatFromInt(r.width)) / unit, @as(f32, @floatFromInt(r.height)) / unit };
    }
};

test "-webkit-text-security (1.74): one disc each for a letter, a space - not collapsed -, a letter with its mark and an emoji, as Chrome 159 masks them" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/10px sans-serif } span { -webkit-text-security: disc }</style>
        \\<div><span id=a>a b</span></div><div><span id=b>a  b</span></div><div><span id=c>a&#x1F600;b</span></div>
        \\<div><span id=d>e&#x301;x</span></div><div><span id=e style="-webkit-text-security: none">a  b</span></div>
    );
    defer laid.deinit();
    // Chrome's: 3, 4, 3 and 2 discs; unmasked, the spaces collapse.
    try testing.expectApproxEqAbs(@as(f32, 30), (try laid.box("a"))[2], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 40), (try laid.box("b"))[2], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 30), (try laid.box("c"))[2], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 20), (try laid.box("d"))[2], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 30), (try laid.box("e"))[2], 0.5);
}

test "-webkit-box-reflect (1.74): a group mirrored below the box, its offset away, laid down before the box's own background" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #r { position: absolute; left: 10px; top: 20px; width: 80px; height: 50px; background: rgb(255, 0, 0); -webkit-box-reflect: below 10px }</style>
        \\<div id=r></div>
    );
    defer laid.deinit();
    const effects = laid.page.fx.effects.items();
    var mirrored: ?usize = null;
    var red: ?usize = null;
    for (laid.page.display.items(), 0..) |item, i| switch (item.kind) {
        .group => switch (effects[item.effect]) {
            .group => |g| if (g.matrix) |m| if (m.d == -1 and mirrored == null) {
                // Across the bottom edge, 50 down, 10 more away: 2 * 50
                // + 10 from the group's corner.
                try testing.expectApproxEqAbs(@as(f32, 110), m.f, 0.01);
                mirrored = i;
            },
            else => {},
        },
        .rect => if (item.colour == 0xFFFF0000 and red == null) {
            red = i;
        },
        else => {},
    };
    try testing.expect(mirrored != null and red != null);
    // The reflection first, under the box.
    try testing.expect(mirrored.? < red.?);
}

test "backdrop-filter (1.74): the containing block of the boxes positioned in it, fixed ones too, as Chrome 159 has it" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #c { margin: 30px 0 0 40px; width: 200px; height: 10px; backdrop-filter: invert(1) } #f { position: fixed; top: 0; left: 0; width: 100%; height: 20px } #a { position: absolute; top: 0; left: 210px; width: 100%; height: 20px }</style>
        \\<div id=c><div id=f></div><div id=a></div></div>
    );
    defer laid.deinit();
    const f = try laid.box("f");
    const a = try laid.box("a");
    try testing.expectApproxEqAbs(@as(f32, 40), f[0], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 30), f[1], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 200), f[2], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 250), a[0], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 200), a[2], 0.5);
}

test "filter: url() on an HTML box (1.74): the page's <filter> run as primitives of the group; one that names no filter leaves the box unfiltered" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 50px; height: 50px; background: rgb(0, 128, 0) }</style>
        \\<div id=x style="filter: url(#inv)"></div><div id=y style="filter: url(#none)"></div>
        \\<svg width=0 height=0><filter id=inv><feColorMatrix type=matrix values="-1 0 0 0 1 0 -1 0 0 1 0 0 -1 0 1 0 0 0 1 0"/></filter></svg>
    );
    defer laid.deinit();
    const effects = laid.page.fx.effects.items();
    var graphs: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .group) continue;
        switch (effects[item.effect]) {
            .group => |g| for (laid.page.fx.filtersOf(g)) |f| {
                if (f.kind == .url and f.graph[1] == 1) graphs += 1;
            },
            else => {},
        }
    }
    try testing.expectEqual(@as(usize, 1), graphs);
}
