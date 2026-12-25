// SPDX-License-Identifier: MIT
//! Host tests of round r36's review of the effects work (html.library
//! 1.74), as Chrome 159.0.8154.112 lays out and draws the same pages:
//!
//! - `-webkit-text-security` after `text-transform`: a character the
//!   transform makes two - `ß` upper-cased - is masked by two discs
//!   (Blink's `LayoutText::SecureText` runs on the transformed text).
//! - A self-collapsing block that is relatively positioned moves the
//!   boxes positioned in it (CSS 2's 9.4.3).
//! - `mask-image: url(#id)` on an HTML box: the SVG `<mask>`'s region,
//!   of the box or in its pixels, and the file it is drawn from.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const tree = @import("../tree.zig");
const inline_svg = @import("../page/inline_svg.zig");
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

test "-webkit-text-security after text-transform (1.74): an upper-cased ß masked by two discs, as Chrome 159's six for 'ß abc'" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/10px sans-serif } span { -webkit-text-security: square }</style>
        \\<div><span id=a style="text-transform: uppercase">&#xDF; abc</span></div><div><span id=b>&#xDF; abc</span></div>
    );
    defer laid.deinit();
    try testing.expectApproxEqAbs(@as(f32, 60), (try laid.box("a"))[2], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 50), (try laid.box("b"))[2], 0.5);
}

test "a relatively positioned self-collapsing block (1.74): the boxes positioned in it moved with it" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #r { position: relative; top: 100px; left: 30px } #a { position: absolute; top: 0; left: 0; width: 10px; height: 10px }</style>
        \\<div id=r><div id=a></div></div>
    );
    defer laid.deinit();
    const a = try laid.box("a");
    try testing.expectApproxEqAbs(@as(f32, 30), a[0], 0.5);
    try testing.expectApproxEqAbs(@as(f32, 100), a[1], 0.5);
}

test "mask-image: url(#id) on an HTML box (1.74): the <mask>'s region - of the box by default, -10 % and 120 %; in its pixels with userSpaceOnUse - and its file" {
    const parsed = try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><svg><mask id=m><rect width=50 height=50 fill=#fff /></mask>
        \\<mask id=u maskUnits=userSpaceOnUse x=-100 y=-100 width=300 height=300></mask><mask id=p x=10% y=0 width=0.5 height=1></mask></svg>
    , .{});
    const doc = parsed.doc;
    defer doc.destroy();
    const top = doc.public.node;
    const m = tree.findId(top, "m").?;
    const r = inline_svg.maskRegion(m, 100, 50);
    try testing.expectApproxEqAbs(@as(f32, -10), r[0], 0.001);
    try testing.expectApproxEqAbs(@as(f32, -5), r[1], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 120), r[2], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 60), r[3], 0.001);
    const u = inline_svg.maskRegion(tree.findId(top, "u").?, 100, 50);
    try testing.expectEqual([4]f32{ -100, -100, 300, 300 }, u);
    const q = inline_svg.maskRegion(tree.findId(top, "p").?, 100, 50);
    try testing.expectEqual([4]f32{ 10, 0, 50, 50 }, q);
    const address = try inline_svg.maskFile(memory_mod.test_memory, null, m, "m", r, true);
    defer memory_mod.test_memory.free(u8, address);
    try testing.expect(std.mem.startsWith(u8, address, "data:image/svg+xml;base64,"));
    const coded = address["data:image/svg+xml;base64,".len..];
    var file: [1024]u8 = undefined;
    const size = try std.base64.standard.Decoder.calcSizeForSlice(coded);
    try std.base64.standard.Decoder.decode(file[0..size], coded);
    const text = file[0..size];
    // The region as its viewBox (its numbers as f32 has them).
    try testing.expect(std.mem.indexOf(u8, text, " viewBox=\"-10") != null);
    try testing.expect(std.mem.indexOf(u8, text, "mask-type:luminance") != null);
    try testing.expect(std.mem.indexOf(u8, text, "<mask id=\"m\"") != null);
    try testing.expect(std.mem.indexOf(u8, text, "mask=\"url(#m)\"") != null);
}
