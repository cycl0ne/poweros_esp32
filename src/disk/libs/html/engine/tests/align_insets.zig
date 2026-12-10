// SPDX-License-Identifier: MIT
//! `align-self` and `justify-self` of boxes positioned absolutely
//! between two insets (html.library 1.54): against the boxes Chrome 158
//! gives the same markup, its `getBoundingClientRect`s in pixels from
//! the top left of the nearest `.c` container - of the viewport, 1000
//! by 600, for those in none. Boxes of set sizes stand for text, so no
//! font is measured.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Node = tree.Node;
const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    /// Whether a box was not where Chrome puts it: each told of, the
    /// test failed at its end (`done`).
    failed: bool = false,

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
        try laid.page.layOut(1000, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The border box of `id`, in 64ths, across from the left of its
    /// nearest `.c` container and down from its top - of the page where
    /// it is in none -, less how far that container is scrolled, as
    /// Chrome's `getBoundingClientRect` has it.
    fn rect(laid: *Laid, id: []const u8) ![4]i32 {
        const n = try laid.node(id);
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        var up = n.parent;
        while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse continue;
            var words = std.mem.tokenizeScalar(u8, v, ' ');
            while (words.next()) |word| {
                if (!std.mem.eql(u8, word, "c")) continue;
                const c = laid.page.nodeBox(p) orelse return error.NoBox;
                const s = laid.page.nodeScroll(p);
                const sx = if (s) |sc| sc.x else 0;
                const sy = if (s) |sc| sc.y else 0;
                return .{ r.x - c.x - sx, r.y - c.y - sy, r.width, r.height };
            }
        }
        return .{ r.x, r.y, r.width, r.height };
    }

    /// `id`'s left, top, width and height as Chrome has them, in pixels.
    fn expect(laid: *Laid, id: []const u8, x: f64, y: f64, w: f64, h: f64) !void {
        const got = try laid.rect(id);
        const want = [4]f64{ x, y, w, h };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        var bad = false;
        for (got, want, names) |g, v, name| {
            const in64: i32 = @intFromFloat(@round(v * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ id, name, @as(f64, @floatFromInt(g)) / unit, v });
                bad = true;
            }
        }
        if (bad) laid.failed = true;
    }

    fn done(laid: *Laid) !void {
        if (laid.failed) return error.TestExpectedEqual;
    }
};

const doctype = "<!DOCTYPE html>";

test "align-self of a box positioned absolutely between two insets as Chrome 158 puts it: each value - auto and normal where CSS 2 puts it, its parent's align-items counting for nothing, left and right not taken -, in the room its insets leave, percentages of its containing block's height; one inset alone putting it; where it is the higher, moved back into that room and its containing block - at the block's start where higher than both - unless unsafe, at its start where safe; normal not moved" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.b { width: 100px; height: 50px; position: absolute; top: 0; bottom: 0; left: 0 } .t { height: 300px } .k { width: 60px; height: 30px }
        \\.a { position: absolute; top: 0; bottom: 0; left: 0 }</style>
        \\<div class=c><div id=v_auto class=b style="align-self: auto"></div></div>
        \\<div class=c><div id=v_normal class=b style="align-self: normal"></div></div>
        \\<div class=c><div id=v_stretch class=b style="align-self: stretch"></div></div>
        \\<div class=c><div id=v_start class=b style="align-self: start"></div></div>
        \\<div class=c><div id=v_end class=b style="align-self: end"></div></div>
        \\<div class=c><div id=v_center class=b style="align-self: center"></div></div>
        \\<div class=c><div id=v_sstart class=b style="align-self: self-start"></div></div>
        \\<div class=c><div id=v_send class=b style="align-self: self-end"></div></div>
        \\<div class=c><div id=v_fstart class=b style="align-self: flex-start"></div></div>
        \\<div class=c><div id=v_fend class=b style="align-self: flex-end"></div></div>
        \\<div class=c><div id=v_flowstart class=b style="align-self: flow-start"></div></div>
        \\<div class=c><div id=v_flowend class=b style="align-self: flow-end"></div></div>
        \\<div class=c><div id=v_base class=b style="align-self: baseline"></div></div>
        \\<div class=c><div id=v_fbase class=b style="align-self: first baseline"></div></div>
        \\<div class=c><div id=v_lbase class=b style="align-self: last baseline"></div></div>
        \\<div class=c><div id=v_anchor class=b style="align-self: anchor-center"></div></div>
        \\<div class=c><div id=v_left class=b style="align-self: left"></div></div>
        \\<div class=c><div id=v_right class=b style="align-self: right"></div></div>
        \\<div class=c><div id=v_sb class=b style="align-self: space-between"></div></div>
        \\<div class=c><div id=v_legacy class=b style="align-self: legacy"></div></div>
        \\<div class=c><div id=v_safeend class=b style="align-self: safe end"></div></div>
        \\<div class=c><div id=v_unsafeend class=b style="align-self: unsafe end"></div></div>
        \\<div class=c style="align-items: center"><div id=v_items class=b></div></div>
        \\<div class=c style="align-items: end"><div id=v_items_end class=b style="align-self: auto"></div></div>
        \\<div class=c><div id=p_end class=b style="top: 50px; bottom: 50px; align-self: end"></div></div>
        \\<div class=c><div id=p_center class=b style="top: 50px; bottom: 20px; align-self: center"></div></div>
        \\<div class=c><div id=p_pct class=b style="top: 10%; bottom: 20%; align-self: end"></div></div>
        \\<div class=c><div id=p_pct_c class=b style="top: 10%; bottom: 20%; align-self: center"></div></div>
        \\<div class=c><div id=one_top class=b style="top: 20px; bottom: auto; align-self: end"></div></div>
        \\<div class=c><div id=one_bottom class=b style="top: auto; bottom: 20px; align-self: start"></div></div>
        \\<div class=c><div id=one_bottom_c class=b style="top: auto; bottom: 20px; align-self: center"></div></div>
        \\<div class=c><div id=o_center class="b t" style="align-self: center"></div></div>
        \\<div class=c><div id=o_scenter class="b t" style="align-self: safe center"></div></div>
        \\<div class=c><div id=o_ucenter class="b t" style="align-self: unsafe center"></div></div>
        \\<div class=c><div id=o_end class="b t" style="align-self: end"></div></div>
        \\<div class=c><div id=o_send class="b t" style="align-self: safe end"></div></div>
        \\<div class=c><div id=o_uend class="b t" style="align-self: unsafe end"></div></div>
        \\<div class=c><div id=o_normal class="b t" style="align-self: normal"></div></div>
        \\<div class=c><div id=o_start class="b t" style="align-self: start"></div></div>
        \\<div class=c><div id=o_imcb class=b style="top: 100px; bottom: 50px; height: 300px; align-self: end"></div></div>
        \\<div class=c><div id=o_imcb_c class=b style="top: 100px; bottom: 50px; height: 300px; align-self: center"></div></div>
        \\<div class=c><div id=o_fit_end class=b style="top: 100px; bottom: 50px; height: 100px; align-self: end"></div></div>
        \\<div class=c><div id=o_fit_c class=b style="top: 100px; bottom: 50px; height: 100px; align-self: center"></div></div>
        \\<div class=c><div id=o_fit_s class=b style="top: 150px; bottom: 0px; height: 100px; align-self: start"></div></div>
        \\<div class=c><div id=o_fit_s2 class=b style="top: 150px; bottom: 0px; height: 100px; align-self: safe start"></div></div>
        \\<div class=c><div id=o_fit_us class=b style="top: 150px; bottom: 0px; height: 100px; align-self: unsafe start"></div></div>
        \\<div class=c><div id=o_fit_neg class=b style="top: -50px; bottom: 150px; height: 100px; align-self: end"></div></div>
        \\<div class=c><div id=o_out class=b style="top: 250px; bottom: -150px; height: 50px; align-self: end"></div></div>
        \\<div class=c><div id=o_out_c class=b style="top: 250px; bottom: -150px; height: 50px; align-self: center"></div></div>
        \\<div class=c><div id=o_out_big class=b style="top: 250px; bottom: -150px; height: 150px; align-self: end"></div></div>
        \\<div class=c><div id=o_both_big class=b style="top: -50px; bottom: -50px; height: 400px; align-self: end"></div></div>
        \\<div class=c><div id=o_both_big_c class=b style="top: -50px; bottom: -50px; height: 400px; align-self: center"></div></div>
        \\<div class=c><div id=o_big_normal class=b style="top: 50px; bottom: 50px; height: 400px; align-self: normal"></div></div>
        \\<div class=c><div id=o_big_stretch class=b style="top: 50px; bottom: 50px; height: 400px; align-self: stretch"></div></div>
        \\<div class=c><div id=o_big_base class=b style="top: 50px; bottom: 50px; height: 400px; align-self: baseline"></div></div>
        \\<div class=c><div id=o_big_lbase class=b style="top: 50px; bottom: 50px; height: 400px; align-self: last baseline"></div></div>
        \\<div class=c><div id=o_big_sstart class=b style="top: 50px; bottom: 50px; height: 400px; align-self: self-start"></div></div>
        \\<div class=c><div id=o_big_send class=b style="top: 50px; bottom: 50px; height: 400px; align-self: self-end"></div></div>
        \\<div class=c><div id=o_big_fend class=b style="top: 50px; bottom: 50px; height: 400px; align-self: flex-end"></div></div>
        \\<div class=c><div id=o_big_anchor class=b style="top: 50px; bottom: 50px; height: 400px; align-self: anchor-center"></div></div>
    );
    defer laid.deinit();
    try laid.expect("v_auto", 0, 0, 100, 50);
    try laid.expect("v_normal", 0, 0, 100, 50);
    try laid.expect("v_stretch", 0, 0, 100, 50);
    try laid.expect("v_start", 0, 0, 100, 50);
    try laid.expect("v_end", 0, 150, 100, 50);
    try laid.expect("v_center", 0, 75, 100, 50);
    try laid.expect("v_sstart", 0, 0, 100, 50);
    try laid.expect("v_send", 0, 150, 100, 50);
    try laid.expect("v_fstart", 0, 0, 100, 50);
    try laid.expect("v_fend", 0, 150, 100, 50);
    try laid.expect("v_flowstart", 0, 0, 100, 50);
    try laid.expect("v_flowend", 0, 150, 100, 50);
    try laid.expect("v_base", 0, 0, 100, 50);
    try laid.expect("v_fbase", 0, 0, 100, 50);
    try laid.expect("v_lbase", 0, 150, 100, 50);
    try laid.expect("v_anchor", 0, 75, 100, 50);
    try laid.expect("v_left", 0, 0, 100, 50);
    try laid.expect("v_right", 0, 0, 100, 50);
    try laid.expect("v_sb", 0, 0, 100, 50);
    try laid.expect("v_legacy", 0, 0, 100, 50);
    try laid.expect("v_safeend", 0, 150, 100, 50);
    try laid.expect("v_unsafeend", 0, 150, 100, 50);
    try laid.expect("v_items", 0, 0, 100, 50);
    try laid.expect("v_items_end", 0, 0, 100, 50);
    try laid.expect("p_end", 0, 100, 100, 50);
    try laid.expect("p_center", 0, 90, 100, 50);
    try laid.expect("p_pct", 0, 110, 100, 50);
    try laid.expect("p_pct_c", 0, 65, 100, 50);
    try laid.expect("one_top", 0, 20, 100, 50);
    try laid.expect("one_bottom", 0, 130, 100, 50);
    try laid.expect("one_bottom_c", 0, 130, 100, 50);
    try laid.expect("o_center", 0, 0, 100, 300);
    try laid.expect("o_scenter", 0, 0, 100, 300);
    try laid.expect("o_ucenter", 0, -50, 100, 300);
    try laid.expect("o_end", 0, 0, 100, 300);
    try laid.expect("o_send", 0, 0, 100, 300);
    try laid.expect("o_uend", 0, -100, 100, 300);
    try laid.expect("o_normal", 0, 0, 100, 300);
    try laid.expect("o_start", 0, 0, 100, 300);
    try laid.expect("o_imcb", 0, 0, 100, 300);
    try laid.expect("o_imcb_c", 0, 0, 100, 300);
    try laid.expect("o_fit_end", 0, 50, 100, 100);
    try laid.expect("o_fit_c", 0, 75, 100, 100);
    try laid.expect("o_fit_s", 0, 100, 100, 100);
    try laid.expect("o_fit_s2", 0, 150, 100, 100);
    try laid.expect("o_fit_us", 0, 150, 100, 100);
    try laid.expect("o_fit_neg", 0, -50, 100, 100);
    try laid.expect("o_out", 0, 300, 100, 50);
    try laid.expect("o_out_c", 0, 275, 100, 50);
    try laid.expect("o_out_big", 0, 200, 100, 150);
    try laid.expect("o_both_big", 0, -50, 100, 400);
    try laid.expect("o_both_big_c", 0, -50, 100, 400);
    try laid.expect("o_big_normal", 0, 50, 100, 400);
    try laid.expect("o_big_stretch", 0, 0, 100, 400);
    try laid.expect("o_big_base", 0, 0, 100, 400);
    try laid.expect("o_big_lbase", 0, 0, 100, 400);
    try laid.expect("o_big_sstart", 0, 0, 100, 400);
    try laid.expect("o_big_send", 0, 0, 100, 400);
    try laid.expect("o_big_fend", 0, 0, 100, 400);
    try laid.expect("o_big_anchor", 0, 0, 100, 400);
    try laid.done();
}

test "align-self between two insets as Chrome 158 sizes a box: an auto height as its content asks but for normal and stretch, held in by its least and greatest heights, height: stretch whatever puts it; its margins in the room, auto margins first - shared even where negative -; a picture stretched by stretch alone, its width of its ratio; a table by stretch alone; an aspect-ratio box of its width but where stretched" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.b { width: 100px; height: 50px; position: absolute; top: 0; bottom: 0; left: 0 } .k { width: 60px; height: 30px }
        \\.a { position: absolute; top: 0; bottom: 0; left: 0 } canvas { display: block }</style>
        \\<div class=c><div id=h_normal class=a style="align-self: normal"><div class=k></div></div></div>
        \\<div class=c><div id=h_stretch class=a style="align-self: stretch"><div class=k></div></div></div>
        \\<div class=c><div id=h_start class=a style="align-self: start"><div class=k></div></div></div>
        \\<div class=c><div id=h_end class=a style="align-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=h_center class=a style="align-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=h_base class=a style="align-self: baseline"><div class=k></div></div></div>
        \\<div class=c><div id=h_lbase class=a style="align-self: last baseline"><div class=k></div></div></div>
        \\<div class=c><div id=h_sstart class=a style="align-self: self-start"><div class=k></div></div></div>
        \\<div class=c><div id=h_anchor class=a style="align-self: anchor-center"><div class=k></div></div></div>
        \\<div class=c><div id=h_pad class=a style="align-self: center; padding: 5px 0 15px"><div class=k></div></div></div>
        \\<div class=c><div id=h_min class=a style="align-self: end; min-height: 100px"><div class=k></div></div></div>
        \\<div class=c><div id=h_max class=a style="align-self: stretch; max-height: 120px"><div class=k></div></div></div>
        \\<div class=c><div id=h_max_c class=a style="align-self: center; max-height: 20px"><div class=k></div></div></div>
        \\<div class=c><div id=h_max_n class=a style="max-height: 120px"><div class=k></div></div></div>
        \\<div class=c><div id=h_minpct class=a style="align-self: end; min-height: 50%"><div class=k></div></div></div>
        \\<div class=c><div id=h_big class=a style="align-self: end; top: 120px"><div class=k style="height: 150px"></div></div></div>
        \\<div class=c><div id=h_big_s class=a style="align-self: safe end; top: 120px"><div class=k style="height: 150px"></div></div></div>
        \\<div class=c><div id=h_fitcontent class=a style="height: fit-content; align-self: stretch"><div class=k></div></div></div>
        \\<div class=c><div id=h_mincontent class=a style="height: min-content"><div class=k></div></div></div>
        \\<div class=c><div id=h_stretchkw class=a style="height: stretch; align-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=m_center_mt class=b style="align-self: center; margin-top: 20px"></div></div>
        \\<div class=c><div id=m_center_mtb class=b style="align-self: center; margin-top: 20px; margin-bottom: 60px"></div></div>
        \\<div class=c><div id=m_end_mb class=b style="align-self: end; margin-bottom: 30px"></div></div>
        \\<div class=c><div id=m_start_mtauto class=b style="align-self: start; margin-top: auto"></div></div>
        \\<div class=c><div id=m_end_auto class=b style="align-self: end; margin: auto 0"></div></div>
        \\<div class=c><div id=m_center_mbauto class=b style="align-self: center; margin-bottom: auto"></div></div>
        \\<div class=c><div id=m_end_neg class=b style="align-self: end; margin-bottom: -30px"></div></div>
        \\<div class=c><div id=m_center_neg class=b style="align-self: center; margin-top: -60px"></div></div>
        \\<div class=c><div id=m_auto_ovf class=b style="height: 300px; margin: auto 0; align-self: end"></div></div>
        \\<div class=c><div id=m_auto_ovf_n class=b style="height: 300px; margin: auto 0"></div></div>
        \\<div class=c><div id=m_auto_h class=a style="margin: auto 0; align-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=m_auto_h_n class=a style="margin: auto 0"><div class=k></div></div></div>
        \\<div class=c><div id=m_ml_ovf class=b style="align-self: end; margin-top: 180px"></div></div>
        \\<div class=c><canvas id=cv_normal class=a></canvas></div>
        \\<div class=c><canvas id=cv_stretch class=a style="align-self: stretch"></canvas></div>
        \\<div class=c><canvas id=cv_end class=a style="align-self: end" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_center class=a style="align-self: center" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_stretch2 class=a style="align-self: stretch" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_stretch_w class=a style="align-self: stretch; width: 50px" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_stretch_both class=a style="align-self: stretch; justify-self: stretch; right: 0" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_stretch_max class=a style="align-self: stretch; max-height: 100px" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_normal_lr class=a style="right: 0" width=80 height=40></canvas></div>
        \\<div class=c><table id=tb_normal class=a style="border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=tb_stretch class=a style="border-spacing: 0; align-self: stretch"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=tb_end class=a style="border-spacing: 0; align-self: end"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><div id=tb_center class=a style="display: table; align-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=ar_normal class=a style="width: 100px; aspect-ratio: 2"></div></div>
        \\<div class=c><div id=ar_stretch class=a style="width: 100px; aspect-ratio: 2; align-self: stretch"></div></div>
        \\<div class=c><div id=ar_end class=a style="width: 100px; aspect-ratio: 2; align-self: end"></div></div>
        \\<div class=c><div id=ar_auto_n class=a style="aspect-ratio: 2"></div></div>
        \\<div class=c><div id=ar_auto_end class=a style="aspect-ratio: 2; align-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=ar_auto_stretch class=a style="aspect-ratio: 2; align-self: stretch"></div></div>
        \\<div class=c><div id=ar_lr_n class=a style="aspect-ratio: 2; right: 0"></div></div>
        \\<div class=c><div id=ar_lr_end class=a style="aspect-ratio: 2; right: 0; align-self: end"></div></div>
        \\<div class=c><div id=ar_lr_center class=a style="aspect-ratio: 2; right: 0; align-self: center; justify-self: stretch"></div></div>
        \\<div class=c><div id=ar_lr_js class=a style="aspect-ratio: 2; right: 0; justify-self: center"></div></div>
    );
    defer laid.deinit();
    try laid.expect("h_normal", 0, 0, 60, 200);
    try laid.expect("h_stretch", 0, 0, 60, 200);
    try laid.expect("h_start", 0, 0, 60, 30);
    try laid.expect("h_end", 0, 170, 60, 30);
    try laid.expect("h_center", 0, 85, 60, 30);
    try laid.expect("h_base", 0, 0, 60, 30);
    try laid.expect("h_lbase", 0, 170, 60, 30);
    try laid.expect("h_sstart", 0, 0, 60, 30);
    try laid.expect("h_anchor", 0, 85, 60, 30);
    try laid.expect("h_pad", 0, 75, 60, 50);
    try laid.expect("h_min", 0, 100, 60, 100);
    try laid.expect("h_max", 0, 0, 60, 120);
    try laid.expect("h_max_c", 0, 90, 60, 20);
    try laid.expect("h_max_n", 0, 0, 60, 120);
    try laid.expect("h_minpct", 0, 100, 60, 100);
    try laid.expect("h_big", 0, 50, 60, 150);
    try laid.expect("h_big_s", 0, 120, 60, 150);
    try laid.expect("h_fitcontent", 0, 0, 60, 30);
    try laid.expect("h_mincontent", 0, 0, 60, 30);
    try laid.expect("h_stretchkw", 0, 0, 60, 200);
    try laid.expect("m_center_mt", 0, 85, 100, 50);
    try laid.expect("m_center_mtb", 0, 55, 100, 50);
    try laid.expect("m_end_mb", 0, 120, 100, 50);
    try laid.expect("m_start_mtauto", 0, 150, 100, 50);
    try laid.expect("m_end_auto", 0, 75, 100, 50);
    try laid.expect("m_center_mbauto", 0, 0, 100, 50);
    try laid.expect("m_end_neg", 0, 180, 100, 50);
    try laid.expect("m_center_neg", 0, 45, 100, 50);
    try laid.expect("m_auto_ovf", 0, -50, 100, 300);
    try laid.expect("m_auto_ovf_n", 0, -50, 100, 300);
    try laid.expect("m_auto_h", 0, 85, 60, 30);
    try laid.expect("m_auto_h_n", 0, 0, 60, 200);
    try laid.expect("m_ml_ovf", 0, 180, 100, 50);
    try laid.expect("cv_normal", 0, 0, 300, 150);
    try laid.expect("cv_stretch", 0, 0, 400, 200);
    try laid.expect("cv_end", 0, 160, 80, 40);
    try laid.expect("cv_center", 0, 80, 80, 40);
    try laid.expect("cv_stretch2", 0, 0, 400, 200);
    try laid.expect("cv_stretch_w", 0, 0, 50, 200);
    try laid.expect("cv_stretch_both", 0, 0, 400, 200);
    try laid.expect("cv_stretch_max", 0, 0, 200, 100);
    try laid.expect("cv_normal_lr", 0, 0, 80, 40);
    try laid.expect("tb_normal", 0, 0, 60, 30);
    try laid.expect("tb_stretch", 0, 0, 60, 200);
    try laid.expect("tb_end", 0, 170, 60, 30);
    try laid.expect("tb_center", 0, 85, 60, 30);
    try laid.expect("ar_normal", 0, 0, 100, 50);
    try laid.expect("ar_stretch", 0, 0, 100, 200);
    try laid.expect("ar_end", 0, 150, 100, 50);
    try laid.expect("ar_auto_n", 0, 0, 400, 200);
    try laid.expect("ar_auto_end", 0, 170, 60, 30);
    try laid.expect("ar_auto_stretch", 0, 0, 400, 200);
    try laid.expect("ar_lr_n", 0, 0, 400, 200);
    try laid.expect("ar_lr_end", 0, 0, 400, 200);
    try laid.expect("ar_lr_center", 0, 0, 400, 200);
    try laid.expect("ar_lr_js", 0, 0, 400, 200);
    try laid.done();
}

test "align-self and justify-self between two insets down vertical writing modes and right to left as Chrome 158 puts a box: down the containing block's blocks - from its right in vertical-rl, back there where it does not fit -, along its lines from the top - the bottom right to left -, left and right of the line; self-start and self-end by the box's own sides, an orthogonal box's by its direction across and down, its auto height as its content asks" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.b { width: 100px; height: 50px; position: absolute; top: 0; bottom: 0; left: 0 } .k { width: 60px; height: 30px }
        \\.a { position: absolute; top: 0; bottom: 0; left: 0 } .v { writing-mode: vertical-rl } .vl { writing-mode: vertical-lr }
        \\.x { width: 100px; height: 50px; position: absolute; left: 0; right: 0; top: 0 } .y { width: 100px; height: 50px; position: absolute; top: 0; bottom: 0; right: 0 }</style>
        \\<div class="c v"><div id=vr_end class=x style="align-self: end"></div></div>
        \\<div class="c v"><div id=vr_start class=x style="align-self: start"></div></div>
        \\<div class="c v"><div id=vr_center class=x style="align-self: center"></div></div>
        \\<div class="c v"><div id=vr_normal class=x style="align-self: normal"></div></div>
        \\<div class="c v"><div id=vr_sstart class=x style="align-self: self-start"></div></div>
        \\<div class="c v"><div id=vr_send class=x style="align-self: self-end"></div></div>
        \\<div class="c v"><div id=vr_lbase class=x style="align-self: last baseline"></div></div>
        \\<div class="c v"><div id=vr_ovf class=x style="align-self: end; width: 500px"></div></div>
        \\<div class="c v"><div id=vr_ovf_c class=x style="align-self: center; width: 500px"></div></div>
        \\<div class="c v"><div id=vr_ovf_s class=x style="align-self: safe center; width: 500px"></div></div>
        \\<div class="c v"><div id=vr_ovf_u class=x style="align-self: unsafe center; width: 500px"></div></div>
        \\<div class="c v"><div id=vr_ovf_fit class=x style="align-self: start; left: 0; right: 250px; width: 200px"></div></div>
        \\<div class="c v"><div id=vr_ovf_fit_e class=x style="align-self: end; left: 250px; right: 0; width: 200px"></div></div>
        \\<div class="c v"><div id=vr_ovf_normal class=x style="align-self: normal; left: 50px; right: 50px; width: 500px"></div></div>
        \\<div class="c v"><div id=vr_auto_end class=a style="left: 0; right: 0; top: 0; bottom: auto; align-self: end"><div class=k></div></div></div>
        \\<div class="c v"><div id=vr_auto_n class=a style="left: 0; right: 0; top: 0; bottom: auto"><div class=k></div></div></div>
        \\<div class="c v"><div id=vr_js_end class=y style="justify-self: end"></div></div>
        \\<div class="c v"><div id=vr_js_center class=y style="justify-self: center"></div></div>
        \\<div class="c v"><div id=vr_js_left class=y style="justify-self: left"></div></div>
        \\<div class="c v"><div id=vr_js_right class=y style="justify-self: right"></div></div>
        \\<div class="c v"><div id=vr_js_ovf class=y style="justify-self: end; height: 300px"></div></div>
        \\<div class="c v"><div id=vr_js_auto class=a style="top: 0; bottom: 0; right: 0; left: auto; justify-self: end"><div class=k></div></div></div>
        \\<div class="c v" dir=rtl><div id=vrr_js_end class=y style="justify-self: end"></div></div>
        \\<div class="c v" dir=rtl><div id=vrr_js_left class=y style="justify-self: left"></div></div>
        \\<div class="c v" dir=rtl><div id=vrr_as_end class=x style="align-self: end"></div></div>
        \\<div class="c v" dir=rtl><div id=vrr_js_ovf class=y style="justify-self: end; height: 300px"></div></div>
        \\<div class="c vl"><div id=vl_end class=x style="align-self: end"></div></div>
        \\<div class="c vl"><div id=vl_center class=x style="align-self: center"></div></div>
        \\<div class="c vl"><div id=vl_ovf class=x style="align-self: end; width: 500px"></div></div>
        \\<div class="c vl"><div id=vl_ovf_u class=x style="align-self: unsafe end; width: 500px"></div></div>
        \\<div class="c vl"><div id=vl_js_end class=y style="justify-self: end; left: 0; right: auto"></div></div>
        \\<div class="c v"><div id=vr_vl_sstart class="x vl" style="align-self: self-start"></div></div>
        \\<div class="c v"><div id=vr_vl_send class="x vl" style="align-self: self-end"></div></div>
        \\<div class="c vl"><div id=vl_vr_sstart class="x v" style="align-self: self-start"></div></div>
        \\<div class=c><div id=o_vr_sstart class="b v" style="align-self: self-start"></div></div>
        \\<div class=c><div id=o_vr_send class="b v" style="align-self: self-end"></div></div>
        \\<div class=c><div id=o_vr_rtl_sstart class="b v" dir=rtl style="align-self: self-start"></div></div>
        \\<div class=c><div id=o_vr_rtl_send class="b v" dir=rtl style="align-self: self-end"></div></div>
        \\<div class=c><div id=o_vr_end class="b v" style="align-self: end"></div></div>
        \\<div class=c><div id=o_vr_js_sstart class="b v" style="right: 0; justify-self: self-start"></div></div>
        \\<div class=c><div id=o_vr_js_send class="b v" style="right: 0; justify-self: self-end"></div></div>
        \\<div class=c><div id=o_vl_js_sstart class="b vl" style="right: 0; justify-self: self-start"></div></div>
        \\<div class=c><div id=o_vr_auto_n class="a v"><div class=k></div></div></div>
        \\<div class=c><div id=o_vr_auto_c class="a v" style="align-self: center"><div class=k></div></div></div>
        \\<div class=c dir=rtl><div id=r_end class=b style="align-self: end; left: auto; right: 0"></div></div>
        \\<div class=c dir=rtl><div id=r_sstart class=b dir=ltr style="align-self: self-start"></div></div>
        \\<div class=c dir=rtl><div id=r_ovf class=b style="align-self: end; height: 300px"></div></div>
        \\<div class=c dir=rtl><div id=r_js_safe class=b style="left: 100px; right: 200px; width: 150px; justify-self: safe end"></div></div>
        \\<div class=c dir=rtl><div id=r_js_safe_s class=b style="left: 100px; right: 200px; width: 150px; justify-self: safe start"></div></div>
        \\<div class=c><div id=l_js_safe class=b style="left: 100px; right: 200px; width: 150px; justify-self: safe end"></div></div>
        \\<div class=c dir=rtl><div id=r_js_safe_l class=b style="left: 100px; right: 200px; width: 150px; justify-self: safe left"></div></div>
    );
    defer laid.deinit();
    try laid.expect("vr_end", 0, 0, 100, 50);
    try laid.expect("vr_start", 300, 0, 100, 50);
    try laid.expect("vr_center", 150, 0, 100, 50);
    try laid.expect("vr_normal", 300, 0, 100, 50);
    try laid.expect("vr_sstart", 300, 0, 100, 50);
    try laid.expect("vr_send", 0, 0, 100, 50);
    try laid.expect("vr_lbase", 0, 0, 100, 50);
    try laid.expect("vr_ovf", -100, 0, 500, 50);
    try laid.expect("vr_ovf_c", -100, 0, 500, 50);
    try laid.expect("vr_ovf_s", -100, 0, 500, 50);
    try laid.expect("vr_ovf_u", -50, 0, 500, 50);
    try laid.expect("vr_ovf_fit", 0, 0, 200, 50);
    try laid.expect("vr_ovf_fit_e", 200, 0, 200, 50);
    try laid.expect("vr_ovf_normal", -150, 0, 500, 50);
    try laid.expect("vr_auto_end", 0, 0, 60, 30);
    try laid.expect("vr_auto_n", 0, 0, 400, 30);
    try laid.expect("vr_js_end", 300, 150, 100, 50);
    try laid.expect("vr_js_center", 300, 75, 100, 50);
    try laid.expect("vr_js_left", 300, 0, 100, 50);
    try laid.expect("vr_js_right", 300, 150, 100, 50);
    try laid.expect("vr_js_ovf", 300, 0, 100, 300);
    try laid.expect("vr_js_auto", 340, 170, 60, 30);
    try laid.expect("vrr_js_end", 300, 0, 100, 50);
    try laid.expect("vrr_js_left", 300, 0, 100, 50);
    try laid.expect("vrr_as_end", 0, 0, 100, 50);
    try laid.expect("vrr_js_ovf", 300, -100, 100, 300);
    try laid.expect("vl_end", 300, 0, 100, 50);
    try laid.expect("vl_center", 150, 0, 100, 50);
    try laid.expect("vl_ovf", 0, 0, 500, 50);
    try laid.expect("vl_ovf_u", -100, 0, 500, 50);
    try laid.expect("vl_js_end", 0, 150, 100, 50);
    try laid.expect("vr_vl_sstart", 0, 0, 100, 50);
    try laid.expect("vr_vl_send", 300, 0, 100, 50);
    try laid.expect("vl_vr_sstart", 300, 0, 100, 50);
    try laid.expect("o_vr_sstart", 0, 0, 100, 50);
    try laid.expect("o_vr_send", 0, 150, 100, 50);
    try laid.expect("o_vr_rtl_sstart", 0, 150, 100, 50);
    try laid.expect("o_vr_rtl_send", 0, 0, 100, 50);
    try laid.expect("o_vr_end", 0, 150, 100, 50);
    try laid.expect("o_vr_js_sstart", 300, 0, 100, 50);
    try laid.expect("o_vr_js_send", 0, 0, 100, 50);
    try laid.expect("o_vl_js_sstart", 0, 0, 100, 50);
    try laid.expect("o_vr_auto_n", 0, 0, 60, 200);
    try laid.expect("o_vr_auto_c", 0, 85, 60, 30);
    try laid.expect("r_end", 300, 150, 100, 50);
    try laid.expect("r_sstart", 0, 0, 100, 50);
    try laid.expect("r_ovf", 0, 0, 100, 300);
    try laid.expect("r_js_safe", 50, 0, 150, 50);
    try laid.expect("r_js_safe_s", 50, 0, 150, 50);
    try laid.expect("l_js_safe", 100, 0, 150, 50);
    try laid.expect("r_js_safe_l", 50, 0, 150, 50);
    try laid.done();
}

test "align-self between two insets in a flex container, a grid's area, a scroll container and across frames as Chrome 158 puts a box: align-items counting for nothing, flex-end and flow-end the end whichever way the flex lines run; past the end sides of a containing block that scrolls - not one that clips -, which hold nothing back; one in a vertical-rl block by its horizontal containing block's sides" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.b { width: 100px; height: 50px; position: absolute; top: 0; bottom: 0; left: 0 } .k { width: 60px; height: 30px }
        \\.a { position: absolute; top: 0; bottom: 0; left: 0 } .f { display: flex } .g { display: grid; grid-template: 50px 150px / 100px 300px }
        \\.s { overflow: auto }</style>
        \\<div class="c f"><div id=f_end class=b style="align-self: end"></div></div>
        \\<div class="c f" style="align-items: center"><div id=f_items class=b></div></div>
        \\<div class="c f" style="align-items: end"><div id=f_items_a class=a><div class=k></div></div></div>
        \\<div class="c f" style="flex-direction: column; align-items: end"><div id=f_col_items class=b></div></div>
        \\<div class="c f" style="flex-direction: column"><div id=f_col_end class=b style="align-self: end"></div></div>
        \\<div class="c f"><div id=f_fend class=b style="align-self: flex-end"></div></div>
        \\<div class="c f" style="flex-wrap: wrap-reverse"><div id=f_wr_fend class=b style="align-self: flex-end"></div></div>
        \\<div class="c f" style="flex-wrap: wrap-reverse"><div id=f_wr_fstart class=b style="align-self: flex-start"></div></div>
        \\<div class="c f" style="flex-direction: column-reverse"><div id=f_cr_js_fend class=b style="right: 0; justify-self: flex-end"></div></div>
        \\<div class="c f"><div id=f_auto_c class=a style="align-self: center"><div class=k></div></div></div>
        \\<div class="c f"><div id=f_auto_n class=a><div class=k></div></div></div>
        \\<div class="c g"><div id=g_end class=b style="align-self: end"></div></div>
        \\<div class="c g" style="align-items: center"><div id=g_items class=b></div></div>
        \\<div class="c g" style="align-items: center"><div id=g_items_a class=a><div class=k></div></div></div>
        \\<div class="c g"><div id=g_area_end class=b style="grid-area: 2 / 2; align-self: end; height: 30px"></div></div>
        \\<div class="c g"><div id=g_area_c class=b style="grid-area: 2 / 2; align-self: center; height: 30px; top: 10px; bottom: 20px"></div></div>
        \\<div class="c g"><div id=g_area_auto class=a style="grid-area: 2 / 2; align-self: end"><div class=k></div></div></div>
        \\<div class="c g"><div id=g_area_n class=a style="grid-area: 2 / 2"><div class=k></div></div></div>
        \\<div class="c g"><div id=g_area_ovf class=b style="grid-area: 1 / 2; align-self: end; height: 80px"></div></div>
        \\<div class="c g"><div id=g_area_ovf_c class=b style="grid-area: 1 / 2; align-self: center; height: 80px"></div></div>
        \\<div class="c g"><div id=g_area_ovf_big class=b style="grid-area: 1 / 2; align-self: end; height: 250px"></div></div>
        \\<div class="c s"><div id=s_end class=b style="align-self: end; height: 300px"></div></div>
        \\<div class="c s"><div id=s_ufit class=b style="top: 150px; bottom: 0; height: 100px; align-self: start"></div></div>
        \\<div class="c s"><div id=s_fit_neg class=b style="top: -50px; bottom: 150px; height: 100px; align-self: end"></div></div>
        \\<div class="c s"><div id=s_js_fit class=b style="left: 300px; right: 0; width: 150px; justify-self: start"></div></div>
        \\<div class="c s"><div id=s_js_neg class=b style="left: -50px; right: 350px; width: 150px; justify-self: end"></div></div>
        \\<div class="c s"><div id=s_center_big class=b style="top: 50px; bottom: 50px; height: 400px; align-self: center"></div></div>
        \\<div class="c" style="overflow: hidden"><div id=h_ufit class=b style="top: 150px; bottom: 0; height: 100px; align-self: start"></div></div>
        \\<div class="c" style="overflow: clip"><div id=cl_ufit class=b style="top: 150px; bottom: 0; height: 100px; align-self: start"></div></div>
        \\<div class=c style="position: static"><div style="position: relative; width: 400px; height: 200px" class=c><div style="writing-mode: vertical-rl; width: 300px; height: 150px"><div id=pa_end class=b style="align-self: end"></div></div></div></div>
        \\<div class=c><div style="writing-mode: vertical-rl; width: 300px; height: 150px"><div id=pa_center class=b style="align-self: center"></div></div></div>
        \\<div class=c><div style="writing-mode: vertical-rl; width: 300px; height: 150px"><div id=pa_js_end class=b style="right: 0; justify-self: end"></div></div></div>
        \\<div class=c><div style="writing-mode: vertical-rl; width: 300px; height: 150px"><div id=pa_js_sstart class=b style="right: 0; justify-self: self-start"></div></div></div>
        \\<div class=c><div style="writing-mode: vertical-rl; width: 300px; height: 150px"><div id=pa_as_sstart class=b style="align-self: self-start"></div></div></div>
        \\<div class=c><div style="writing-mode: vertical-rl; width: 300px; height: 150px"><div id=pa_auto_c class=a style="align-self: center"><div class=k></div></div></div></div>
        \\<div class=c><div style="writing-mode: vertical-rl; width: 300px; height: 150px"><div id=pa_auto_n class=a><div class=k></div></div></div></div>
    );
    defer laid.deinit();
    try laid.expect("f_end", 0, 150, 100, 50);
    try laid.expect("f_items", 0, 0, 100, 50);
    try laid.expect("f_items_a", 0, 0, 60, 200);
    try laid.expect("f_col_items", 0, 0, 100, 50);
    try laid.expect("f_col_end", 0, 150, 100, 50);
    try laid.expect("f_fend", 0, 150, 100, 50);
    try laid.expect("f_wr_fend", 0, 150, 100, 50);
    try laid.expect("f_wr_fstart", 0, 0, 100, 50);
    try laid.expect("f_cr_js_fend", 300, 0, 100, 50);
    try laid.expect("f_auto_c", 0, 85, 60, 30);
    try laid.expect("f_auto_n", 0, 0, 60, 200);
    try laid.expect("g_end", 0, 150, 100, 50);
    try laid.expect("g_items", 0, 0, 100, 50);
    try laid.expect("g_items_a", 0, 0, 60, 200);
    try laid.expect("g_area_end", 100, 170, 100, 30);
    try laid.expect("g_area_c", 100, 105, 100, 30);
    try laid.expect("g_area_auto", 100, 170, 60, 30);
    try laid.expect("g_area_n", 100, 50, 60, 150);
    try laid.expect("g_area_ovf", 100, 120, 100, 80);
    try laid.expect("g_area_ovf_c", 100, 60, 100, 80);
    try laid.expect("g_area_ovf_big", 100, 0, 100, 250);
    try laid.expect("s_end", 0, 0, 100, 300);
    try laid.expect("s_ufit", 0, 150, 100, 100);
    try laid.expect("s_fit_neg", 0, -50, 100, 100);
    try laid.expect("s_js_fit", 300, 0, 150, 50);
    try laid.expect("s_js_neg", -50, 0, 150, 50);
    try laid.expect("s_center_big", 0, 0, 100, 400);
    try laid.expect("h_ufit", 0, 150, 100, 100);
    try laid.expect("cl_ufit", 0, 100, 100, 100);
    try laid.expect("pa_end", 0, 150, 100, 50);
    try laid.expect("pa_center", 0, 75, 100, 50);
    try laid.expect("pa_js_end", 300, 0, 100, 50);
    try laid.expect("pa_js_sstart", 300, 0, 100, 50);
    try laid.expect("pa_as_sstart", 0, 0, 100, 50);
    try laid.expect("pa_auto_c", 0, 85, 60, 30);
    try laid.expect("pa_auto_n", 0, 0, 60, 200);
    try laid.done();
}

test "align-self and justify-self between two insets of a box positioned fixed and of one in the initial containing block as Chrome 158 puts them: the viewport holds a fixed box back, the initial containing block's end sides hold nothing" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .b { width: 100px; height: 50px; top: 0; bottom: 0 }</style>
        \\<div id=fx_end class=b style="position: fixed; left: 0; align-self: end"></div>
        \\<div id=fx_center class=b style="position: fixed; left: 100px; align-self: center"></div>
        \\<div id=fx_ovf class=b style="position: fixed; left: 200px; align-self: end; top: 500px; bottom: 0; height: 200px"></div>
        \\<div id=fx_ovf_s class=b style="position: fixed; left: 300px; align-self: start; top: 500px; bottom: 0; height: 200px"></div>
        \\<div id=fx_js_end class=b style="position: fixed; left: 0; right: 0; top: 100px; bottom: auto; justify-self: end"></div>
        \\<div id=ab_end class=b style="position: absolute; left: 400px; align-self: end"></div>
        \\<div id=ab_s class=b style="position: absolute; left: 500px; align-self: start; top: 500px; bottom: 0; height: 200px"></div>
        \\<div id=ab_js_s class=b style="position: absolute; left: 950px; right: 0; top: 200px; bottom: auto; justify-self: start"></div>
        \\<div id=fx_auto_c style="position: fixed; left: 600px; top: 0; bottom: 0; align-self: center"><div style="width: 60px; height: 30px"></div></div>
        \\<div id=fx_auto_n style="position: fixed; left: 700px; top: 0; bottom: 0"><div style="width: 60px; height: 30px"></div></div>
    );
    defer laid.deinit();
    try laid.expect("fx_end", 0, 550, 100, 50);
    try laid.expect("fx_center", 100, 275, 100, 50);
    try laid.expect("fx_ovf", 200, 400, 100, 200);
    try laid.expect("fx_ovf_s", 300, 400, 100, 200);
    try laid.expect("fx_js_end", 900, 100, 100, 50);
    try laid.expect("ab_end", 400, 550, 100, 50);
    try laid.expect("ab_s", 500, 500, 100, 200);
    try laid.expect("ab_js_s", 950, 200, 100, 50);
    try laid.expect("fx_auto_c", 600, 285, 60, 30);
    try laid.expect("fx_auto_n", 700, 0, 60, 600);
    try laid.done();
}

test "pictures, tables and boxes of their content between two insets as Chrome 158 sizes them by align-self: a picture stretched past the room across by its ratio, held in by its least and greatest widths and heights, its borders, paddings and margins out of the room; a table stretched with its borders, paddings and captions in it, not by normal; least and greatest heights against the room; buttons and text fields; flex, grid, flow roots, floats and margins inside" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.k { width: 60px; height: 30px } .a { position: absolute; top: 0; bottom: 0; left: 0 } canvas { display: block }</style>
        \\<div class=c style="width: 300px"><canvas id=cv_lr_st class=a style="right: 0; align-self: stretch" width=80 height=40></canvas></div>
        \\<div class=c style="width: 300px"><canvas id=cv_l_st class=a style="align-self: stretch" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_st_minw class=a style="align-self: stretch; min-width: 450px" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_st_maxw class=a style="align-self: stretch; max-width: 100px" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_st_minh class=a style="align-self: stretch; min-height: 250px" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_st_pad class=a style="align-self: stretch; padding: 10px 0 30px; border: 0 solid; border-top-width: 5px; margin-top: 15px" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_st_mauto class=a style="align-self: stretch; margin: auto 0" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_st_h class=a style="align-self: stretch; height: 50px" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_js_st class=a style="right: 0; top: 0; bottom: auto; justify-self: stretch" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_st_end class=a style="top: 50px; bottom: 50px; align-self: stretch; justify-self: end; right: 0" width=80 height=40></canvas></div>
        \\<div class=c><canvas id=cv_center_big class=a style="top: 50px; bottom: 50px; align-self: center" width=80 height=400></canvas></div>
        \\<div class=c><table id=tb_n_big class=a style="border-spacing: 0; top: 100px"><tr><td style="padding: 0"><div class=k style="height: 150px"></div></td></tr></table></div>
        \\<div class=c><table id=tb_st_big class=a style="border-spacing: 0; top: 100px; align-self: stretch"><tr><td style="padding: 0"><div class=k style="height: 150px"></div></td></tr></table></div>
        \\<div class=c><table id=tb_h class=a style="border-spacing: 0; height: 100px; align-self: center"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=tb_h_n class=a style="border-spacing: 0; height: 100px; top: 20px"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><div id=h_min_n class=a style="min-height: 250px"><div class=k></div></div></div>
        \\<div class=c><div id=h_min_c class=a style="min-height: 250px; align-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=h_max_end class=a style="max-height: 100px; align-self: end"><div class=k style="height: 150px"></div></div></div>
        \\<div class=c><div id=h_n_bp class=a style="padding: 10px; border: 5px solid; margin: 7px"><div class=k></div></div></div>
        \\<div class=c><div id=h_c_bp class=a style="padding: 10px; border: 5px solid; margin: 7px; align-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=h_flex_c class=a style="display: flex; align-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=h_grid_e class=a style="display: grid; align-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=h_fs_e class=a style="display: flow-root; align-self: end"><div class=k style="margin-top: 10px"></div></div></div>
        \\<div class=c><div id=h_mc_e class=a style="align-self: end"><div class=k style="margin: 10px 0"></div></div></div>
        \\<div class=c><div id=h_float_e class=a style="align-self: end"><div class=k style="float: left"></div></div></div>
        \\<div class=c><div id=h_pct_e class=a style="align-self: end"><div class=k style="height: 50%"></div></div></div>
        \\<div class=c><div id=h_pct_n class=a><div class=k style="height: 50%"></div></div></div>
        \\<div class=c><div id=h_abs_e class=a style="align-self: end"><div class=k></div><div style="position: absolute; top: 0; bottom: 0; width: 5px" id=h_abs_e_in></div></div></div>
        \\<div class=c><button id=btn_e class=a style="align-self: end; padding: 0; border: 0"><div class=k></div></button></div>
        \\<div class=c><button id=btn_n class=a style="padding: 0; border: 0"><div class=k></div></button></div>
        \\<div class=c><input id=inp_n class=a style="padding: 0; border: 0; width: 50px; font: 10px/12px monospace"></div>
        \\<div class=c><input id=inp_e class=a style="padding: 0; border: 0; width: 50px; font: 10px/12px monospace; align-self: end"></div>
    );
    defer laid.deinit();
    try laid.expect("cv_lr_st", 0, 0, 400, 200);
    try laid.expect("cv_l_st", 0, 0, 400, 200);
    try laid.expect("cv_st_minw", 0, 0, 450, 200);
    try laid.expect("cv_st_maxw", 0, 0, 100, 200);
    try laid.expect("cv_st_minh", 0, 0, 500, 250);
    try laid.expect("cv_st_pad", 0, 15, 280, 185);
    try laid.expect("cv_st_mauto", 0, 0, 400, 200);
    try laid.expect("cv_st_h", 0, 0, 100, 50);
    try laid.expect("cv_js_st", 0, 0, 400, 200);
    try laid.expect("cv_st_end", 200, 50, 200, 100);
    try laid.expect("cv_center_big", 0, 0, 80, 400);
    try laid.expect("tb_n_big", 0, 100, 60, 150);
    try laid.expect("tb_st_big", 0, 50, 60, 150);
    try laid.expect("tb_h", 0, 50, 60, 100);
    try laid.expect("tb_h_n", 0, 20, 60, 100);
    try laid.expect("h_min_n", 0, 0, 60, 250);
    try laid.expect("h_min_c", 0, 0, 60, 250);
    try laid.expect("h_max_end", 0, 100, 60, 100);
    try laid.expect("h_n_bp", 7, 7, 90, 186);
    try laid.expect("h_c_bp", 7, 70, 90, 60);
    try laid.expect("h_flex_c", 0, 85, 60, 30);
    try laid.expect("h_grid_e", 0, 170, 60, 30);
    try laid.expect("h_fs_e", 0, 160, 60, 40);
    try laid.expect("h_mc_e", 0, 150, 60, 50);
    try laid.expect("h_float_e", 0, 170, 60, 30);
    try laid.expect("h_pct_e", 0, 200, 60, 0);
    try laid.expect("h_pct_n", 0, 0, 60, 200);
    try laid.expect("h_abs_e", 0, 170, 60, 30);
    try laid.expect("h_abs_e_in", 0, 170, 5, 30);
    try laid.expect("btn_e", 0, 170, 60, 30);
    try laid.expect("btn_n", 0, 0, 60, 200);
    try laid.expect("inp_n", 0, 0, 50, 200);
    try laid.expect("inp_e", 0, 188, 50, 12);
    try laid.done();
}

test "aspect-ratio boxes between both pairs of insets as Chrome 158 sizes them: stretched across by normal and its height of its ratio, its width of the height stretch makes - normal across - or of the room down where justify-self puts it, no narrower than its content; stretched both ways by stretch both ways; as its content asks where align-self puts it" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 100px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.k { width: 60px; height: 30px } .a { position: absolute; top: 0; bottom: 0; left: 0; right: 0; aspect-ratio: 2 } .n { right: auto }</style>
        \\<div class=c><div id=r_nn class=a></div></div>
        \\<div class=c><div id=r_ns class=a style="align-self: stretch"></div></div>
        \\<div class=c><div id=r_cn class=a style="justify-self: center"></div></div>
        \\<div class=c><div id=r_ss class=a style="justify-self: stretch; align-self: stretch"></div></div>
        \\<div class=c><div id=r_sn class=a style="justify-self: stretch"></div></div>
        \\<div class=c><div id=r_sc class=a style="justify-self: stretch; align-self: center"></div></div>
        \\<div class=c><div id=r_nc class=a style="align-self: center"></div></div>
        \\<div class=c><div id=r_cc class=a style="align-self: center; justify-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=r_ce class=a style="align-self: end; justify-self: center"><div class=k></div></div></div>
        \\<div class=c style="width: 150px"><div id=r_cn_narrow class=a style="justify-self: center"></div></div>
        \\<div class=c style="width: 150px"><div id=r_ns_narrow class=a style="align-self: stretch"></div></div>
        \\<div class=c style="width: 150px"><div id=r_nn_narrow class=a></div></div>
        \\<div class=c><div id=r_l_n class="a n"></div></div>
        \\<div class=c><div id=r_l_c class="a n" style="align-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=r_l_s class="a n" style="align-self: stretch"></div></div>
        \\<div class=c><div id=r_l_s_k class="a n" style="align-self: stretch"><div class=k style="width: 300px"></div></div></div>
        \\<div class=c><div id=r_l_n_k class="a n"><div class=k style="width: 300px"></div></div></div>
        \\<div class=c><div id=r_w_n class="a" style="width: 100px"></div></div>
        \\<div class=c><div id=r_w_s class="a" style="width: 100px; align-self: stretch"></div></div>
        \\<div class=c><div id=r_w_e class="a" style="width: 100px; align-self: end"></div></div>
        \\<div class=c><div id=r_h_n class="a" style="height: 40px"></div></div>
        \\<div class=c><div id=r_h_c class="a" style="height: 40px; justify-self: center"></div></div>
    );
    defer laid.deinit();
    try laid.expect("r_nn", 0, 0, 400, 200);
    try laid.expect("r_ns", 0, 0, 200, 100);
    try laid.expect("r_cn", 100, 0, 200, 100);
    try laid.expect("r_ss", 0, 0, 400, 100);
    try laid.expect("r_sn", 0, 0, 400, 200);
    try laid.expect("r_sc", 0, 0, 400, 200);
    try laid.expect("r_nc", 0, 0, 400, 200);
    try laid.expect("r_cc", 170, 35, 60, 30);
    try laid.expect("r_ce", 170, 70, 60, 30);
    try laid.expect("r_cn_narrow", 0, 0, 200, 100);
    try laid.expect("r_ns_narrow", 0, 0, 200, 100);
    try laid.expect("r_nn_narrow", 0, 0, 150, 75);
    try laid.expect("r_l_n", 0, 0, 200, 100);
    try laid.expect("r_l_c", 0, 35, 60, 30);
    try laid.expect("r_l_s", 0, 0, 200, 100);
    try laid.expect("r_l_s_k", 0, 0, 300, 100);
    try laid.expect("r_l_n_k", 0, 0, 300, 150);
    try laid.expect("r_w_n", 0, 0, 100, 50);
    try laid.expect("r_w_s", 0, 0, 100, 100);
    try laid.expect("r_w_e", 0, 50, 100, 50);
    try laid.expect("r_h_n", 0, 0, 80, 40);
    try laid.expect("r_h_c", 160, 0, 80, 40);
    try laid.done();
}

test "more of align-self and justify-self between two insets as Chrome 158 has them: aspect-ratio boxes held in by their least and greatest sizes; past the left end of a scroll container read right to left and of a vertical-rl one; a box fixed in a transformed block; paddings and borders of the containing block; a box inside one aligned; an orthogonal box's height as its content asks; tables stretched with borders, paddings and captions; content-sized heights" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.b { width: 100px; height: 50px; position: absolute; top: 0; bottom: 0; left: 0 } .k { width: 60px; height: 30px }
        \\.a { position: absolute; top: 0; bottom: 0; left: 0 } .v { writing-mode: vertical-rl } .s { overflow: auto }
        \\.x { width: 100px; height: 50px; position: absolute; left: 0; right: 0; top: 0 }</style>
        \\<div class=c><div id=ar_maxh class=a style="aspect-ratio: 2; max-height: 50px"></div></div>
        \\<div class=c><div id=ar_minh class=a style="aspect-ratio: 2; min-height: 250px"></div></div>
        \\<div class=c><div id=ar_maxh_s class=a style="aspect-ratio: 2; max-height: 50px; align-self: stretch"></div></div>
        \\<div class=c><div id=ar_maxw class=a style="aspect-ratio: 2; max-width: 100px"></div></div>
        \\<div class=c><div id=ar_maxw_s class=a style="aspect-ratio: 2; max-width: 100px; align-self: stretch"></div></div>
        \\<div class="c s" dir=rtl><div id=sr_js_s class=b style="left: 0; right: 300px; width: 150px; justify-self: start"></div></div>
        \\<div class="c" dir=rtl><div id=nr_js_s class=b style="left: 0; right: 300px; width: 150px; justify-self: start"></div></div>
        \\<div class="c s" dir=rtl><div id=sr_js_e class=b style="left: 300px; right: 0; width: 150px; justify-self: end"></div></div>
        \\<div class="c s v"><div id=sv_as_s class=x style="left: 0; right: 300px; width: 150px; align-self: start"></div></div>
        \\<div class="c v"><div id=nv_as_s class=x style="left: 0; right: 300px; width: 150px; align-self: start"></div></div>
        \\<div class="c s v"><div id=sv_as_e class=x style="left: 300px; right: 0; width: 150px; align-self: end"></div></div>
        \\<div class="c s"><div id=s_as_ovf_both class=b style="top: 50px; bottom: 50px; height: 400px; align-self: end"></div></div>
        \\<div class=c style="transform: translateX(0)"><div id=fx_tr class=b style="position: fixed; align-self: end"></div></div>
        \\<div class=c style="transform: translateX(0)"><div id=fx_tr_ovf class=b style="position: fixed; top: 150px; height: 100px; align-self: start"></div></div>
        \\<div class=c><div id=k_safe_center class=a style="top: 150px; align-self: safe center"><div class=k style="height: 100px"></div></div></div>
        \\<div class=c style="padding: 10px 20px; border: 3px solid"><div id=pb_end class=b style="align-self: end"></div></div>
        \\<div class=c style="padding: 10px 20px; border: 3px solid"><div id=pb_ovf class=b style="top: 150px; height: 100px; align-self: start"></div></div>
        \\<div class=c><div id=nest class=a style="align-self: center; left: 100px"><div class=k></div><div id=nest_in class=b style="align-self: end; height: 10px"></div></div></div>
        \\<div class=c><div id=o_vr_k class="a v" style="align-self: end"><div style="width: 20px; height: 70px"></div></div></div>
        \\<div class=c><div id=o_vr_kn class="a v"><div style="width: 20px; height: 70px"></div></div></div>
        \\<div class=c><div id=o_vr_k_lr class="a v" style="align-self: end; right: 0"><div style="width: 20px; height: 70px"></div></div></div>
        \\<div class=c><table id=tb_st_b class=a style="border-spacing: 0; align-self: stretch; border: 5px solid; padding: 3px"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=tb_st_cap class=a style="border-spacing: 0; align-self: stretch"><caption style="height: 20px; padding: 0">x</caption><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=tb_st_lr class=a style="border-spacing: 0; align-self: stretch; right: 0; justify-self: center"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><div id=mc_e class=a style="align-self: end; height: min-content"><div class=k></div></div></div>
        \\<div class=c><div id=fc_n class=a style="height: fit-content"><div class=k></div></div></div>
        \\<div class=c><div id=maxfc_s class=a style="align-self: stretch; max-height: fit-content"><div class=k></div></div></div>
        \\<div class=c><div id=maxfc_e class=a style="align-self: end; max-height: fit-content"><div class=k></div></div></div>
    );
    defer laid.deinit();
    try laid.expect("ar_maxh", 0, 0, 100, 50);
    try laid.expect("ar_minh", 0, 0, 500, 250);
    try laid.expect("ar_maxh_s", 0, 0, 100, 50);
    try laid.expect("ar_maxw", 0, 0, 100, 50);
    try laid.expect("ar_maxw_s", 0, 0, 100, 200);
    try laid.expect("sr_js_s", -50, 0, 150, 50);
    try laid.expect("nr_js_s", 0, 0, 150, 50);
    try laid.expect("sr_js_e", 250, 0, 150, 50);
    try laid.expect("sv_as_s", -50, 0, 150, 50);
    try laid.expect("nv_as_s", 0, 0, 150, 50);
    try laid.expect("sv_as_e", 250, 0, 150, 50);
    try laid.expect("s_as_ovf_both", 0, 0, 100, 400);
    try laid.expect("fx_tr", 0, 150, 100, 50);
    try laid.expect("fx_tr_ovf", 0, 100, 100, 100);
    try laid.expect("k_safe_center", 0, 150, 60, 100);
    try laid.expect("pb_end", 3, 173, 100, 50);
    try laid.expect("pb_ovf", 3, 123, 100, 100);
    try laid.expect("nest", 100, 85, 60, 30);
    try laid.expect("nest_in", 100, 105, 100, 10);
    try laid.expect("o_vr_k", 0, 130, 20, 70);
    try laid.expect("o_vr_kn", 0, 0, 20, 200);
    try laid.expect("o_vr_k_lr", 0, 130, 400, 70);
    try laid.expect("tb_st_b", 0, 0, 76, 200);
    try laid.expect("tb_st_cap", 0, 0, 60, 200);
    try laid.expect("tb_st_lr", 170, 0, 60, 200);
    try laid.expect("mc_e", 0, 170, 60, 30);
    try laid.expect("fc_n", 0, 0, 60, 30);
    try laid.expect("maxfc_s", 0, 0, 60, 30);
    try laid.expect("maxfc_e", 0, 170, 60, 30);
    try laid.done();
}

test "insets that leave less than no room as Chrome 158 has them between: no room, the inset at the containing block's end side giving way - the left right to left -, whatever the alignment; auto margins shared in none" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.b { width: 100px; height: 30px; position: absolute; top: 150px; bottom: 100px; left: 0 } .k { width: 60px; height: 30px }
        \\.x { width: 30px; height: 50px; position: absolute; left: 300px; right: 200px; top: 0 }</style>
        \\<div class=c><div id=n_normal class=b></div></div>
        \\<div class=c><div id=n_start class=b style="align-self: start"></div></div>
        \\<div class=c><div id=n_end class=b style="align-self: end"></div></div>
        \\<div class=c><div id=n_center class=b style="align-self: center"></div></div>
        \\<div class=c><div id=n_send class=b style="align-self: safe end"></div></div>
        \\<div class=c><div id=n_uend class=b style="align-self: unsafe end"></div></div>
        \\<div class=c><div id=n_ucenter class=b style="align-self: unsafe center"></div></div>
        \\<div class=c><div id=n_stretch class=b style="align-self: stretch"></div></div>
        \\<div class=c><div id=n_auto_h class=b style="height: auto; align-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=n_auto_hn class=b style="height: auto"><div class=k></div></div></div>
        \\<div class=c><div id=n_mauto class=b style="margin: auto 0"></div></div>
        \\<div class=c><div id=n_big_end class=b style="top: 250px; bottom: 50px; align-self: end"></div></div>
        \\<div class=c><div id=n_big_uend class=b style="top: 250px; bottom: 50px; align-self: unsafe end"></div></div>
        \\<div class=c><div id=n_big_ustart class=b style="top: 250px; bottom: 50px; align-self: unsafe start"></div></div>
        \\<div class=c><div id=n_big_ucenter class=b style="top: 250px; bottom: 50px; align-self: unsafe center"></div></div>
        \\<div class=c><div id=x_normal class=x></div></div>
        \\<div class=c><div id=x_end class=x style="justify-self: end"></div></div>
        \\<div class=c><div id=x_uend class=x style="justify-self: unsafe end"></div></div>
        \\<div class=c><div id=x_ucenter class=x style="justify-self: unsafe center"></div></div>
        \\<div class=c><div id=x_ustart class=x style="justify-self: unsafe start"></div></div>
        \\<div class=c><div id=x_auto class=x style="width: auto; justify-self: unsafe end"><div class=k></div></div></div>
        \\<div class=c><div id=x_auto_n class=x style="width: auto"><div class=k></div></div></div>
        \\<div class=c dir=rtl><div id=xr_normal class=x></div></div>
        \\<div class=c dir=rtl><div id=xr_ustart class=x style="justify-self: unsafe start"></div></div>
        \\<div class=c dir=rtl><div id=xr_uend class=x style="justify-self: unsafe end"></div></div>
    );
    defer laid.deinit();
    try laid.expect("n_normal", 0, 150, 100, 30);
    try laid.expect("n_start", 0, 150, 100, 30);
    try laid.expect("n_end", 0, 120, 100, 30);
    try laid.expect("n_center", 0, 135, 100, 30);
    try laid.expect("n_send", 0, 150, 100, 30);
    try laid.expect("n_uend", 0, 120, 100, 30);
    try laid.expect("n_ucenter", 0, 135, 100, 30);
    try laid.expect("n_stretch", 0, 150, 100, 30);
    try laid.expect("n_auto_h", 0, 120, 100, 30);
    try laid.expect("n_auto_hn", 0, 150, 100, 0);
    try laid.expect("n_mauto", 0, 135, 100, 30);
    try laid.expect("n_big_end", 0, 220, 100, 30);
    try laid.expect("n_big_uend", 0, 220, 100, 30);
    try laid.expect("n_big_ustart", 0, 250, 100, 30);
    try laid.expect("n_big_ucenter", 0, 235, 100, 30);
    try laid.expect("x_normal", 300, 0, 30, 50);
    try laid.expect("x_end", 270, 0, 30, 50);
    try laid.expect("x_uend", 270, 0, 30, 50);
    try laid.expect("x_ucenter", 285, 0, 30, 50);
    try laid.expect("x_ustart", 300, 0, 30, 50);
    try laid.expect("x_auto", 240, 0, 60, 50);
    try laid.expect("x_auto_n", 300, 0, 0, 50);
    try laid.expect("xr_normal", 170, 0, 30, 50);
    try laid.expect("xr_ustart", 170, 0, 30, 50);
    try laid.expect("xr_uend", 200, 0, 30, 50);
    try laid.done();
}

test "justify-self and align-self between two insets of orthogonal boxes and down sideways-lr as Chrome 158 puts them: self-start and self-end by the box's own block start along its containing block's lines and its own line start - by its direction - along its blocks; sideways-lr's lines from the bottom, its blocks from the left" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative }
        \\.v { writing-mode: vertical-rl } .vl { writing-mode: vertical-lr } .h { writing-mode: horizontal-tb } .sl { writing-mode: sideways-lr }
        \\.y { width: 100px; height: 50px; position: absolute; top: 0; bottom: 0; right: 0 } .x { width: 100px; height: 50px; position: absolute; left: 0; right: 0; top: 0 }</style>
        \\<div class="c v"><div id=vh_js_sstart class="y h" style="justify-self: self-start"></div></div>
        \\<div class="c v"><div id=vh_js_send class="y h" style="justify-self: self-end"></div></div>
        \\<div class="c v"><div id=vh_rtl_js_sstart class="y h" dir=rtl style="justify-self: self-start"></div></div>
        \\<div class="c v"><div id=vh_as_sstart class="x h" style="align-self: self-start"></div></div>
        \\<div class="c v"><div id=vh_rtl_as_sstart class="x h" dir=rtl style="align-self: self-start"></div></div>
        \\<div class="c v"><div id=vh_as_end class="x h" style="align-self: end"></div></div>
        \\<div class="c sl"><div id=sl_js_end class=y style="justify-self: end"></div></div>
        \\<div class="c sl"><div id=sl_js_left class=y style="justify-self: left"></div></div>
        \\<div class="c sl"><div id=sl_as_end class=x style="align-self: end"></div></div>
        \\<div class="c sl"><div id=sl_js_ovf class=y style="justify-self: center; height: 300px"></div></div>
        \\<div class="c vl" dir=rtl><div id=vlr_js_start class=y style="justify-self: start"></div></div>
        \\<div class="c vl" dir=rtl><div id=vlr_as_start class=x style="align-self: start"></div></div>
        \\<div class=c dir=rtl><div id=r_vr_js_sstart class="v" style="position: absolute; left: 0; right: 0; top: 0; width: 100px; height: 50px; justify-self: self-start"></div></div>
        \\<div class=c dir=rtl><div id=r_vl_js_sstart class="vl" style="position: absolute; left: 0; right: 0; top: 0; width: 100px; height: 50px; justify-self: self-start"></div></div>
    );
    defer laid.deinit();
    try laid.expect("vh_js_sstart", 300, 0, 100, 50);
    try laid.expect("vh_js_send", 300, 150, 100, 50);
    try laid.expect("vh_rtl_js_sstart", 300, 0, 100, 50);
    try laid.expect("vh_as_sstart", 0, 0, 100, 50);
    try laid.expect("vh_rtl_as_sstart", 300, 0, 100, 50);
    try laid.expect("vh_as_end", 0, 0, 100, 50);
    try laid.expect("sl_js_end", 300, 0, 100, 50);
    try laid.expect("sl_js_left", 300, 150, 100, 50);
    try laid.expect("sl_as_end", 300, 0, 100, 50);
    try laid.expect("sl_js_ovf", 300, -100, 100, 300);
    try laid.expect("vlr_js_start", 300, 150, 100, 50);
    try laid.expect("vlr_as_start", 0, 0, 100, 50);
    try laid.expect("r_vr_js_sstart", 300, 0, 100, 50);
    try laid.expect("r_vl_js_sstart", 0, 0, 100, 50);
    try laid.done();
}

test "the sides of a scroll container a box between two insets may stick out past as Chrome 158 has them: its end sides by its writing mode and direction - right or left, bottom or top -, a flex container's start side along a reversed main axis and across lines wrapped in reverse, a grid's as a block's; none of one that does not scroll" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; position: relative; overflow: auto; scrollbar-width: none }
        \\.p { position: absolute; width: 150px; height: 100px }</style>
        \\<div class=c style=""><div id=o_blk_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style=""><div id=o_blk_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style=""><div id=o_blk_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style=""><div id=o_blk_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="direction: rtl"><div id=o_blk_rtl_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="direction: rtl"><div id=o_blk_rtl_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="direction: rtl"><div id=o_blk_rtl_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="direction: rtl"><div id=o_blk_rtl_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="writing-mode: vertical-rl"><div id=o_vrl_R class=p style="left: 300px; right: 0; top: 0; align-self: end"></div></div>
        \\<div class=c style="writing-mode: vertical-rl"><div id=o_vrl_L class=p style="left: 0; right: 300px; top: 0; align-self: start"></div></div>
        \\<div class=c style="writing-mode: vertical-rl"><div id=o_vrl_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: left"></div></div>
        \\<div class=c style="writing-mode: vertical-rl"><div id=o_vrl_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: right"></div></div>
        \\<div class=c style="writing-mode: vertical-rl; direction: rtl"><div id=o_vrl_rtl_R class=p style="left: 300px; right: 0; top: 0; align-self: end"></div></div>
        \\<div class=c style="writing-mode: vertical-rl; direction: rtl"><div id=o_vrl_rtl_L class=p style="left: 0; right: 300px; top: 0; align-self: start"></div></div>
        \\<div class=c style="writing-mode: vertical-rl; direction: rtl"><div id=o_vrl_rtl_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: left"></div></div>
        \\<div class=c style="writing-mode: vertical-rl; direction: rtl"><div id=o_vrl_rtl_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: right"></div></div>
        \\<div class=c style="writing-mode: vertical-lr"><div id=o_vlr_R class=p style="left: 300px; right: 0; top: 0; align-self: start"></div></div>
        \\<div class=c style="writing-mode: vertical-lr"><div id=o_vlr_L class=p style="left: 0; right: 300px; top: 0; align-self: end"></div></div>
        \\<div class=c style="writing-mode: vertical-lr"><div id=o_vlr_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: left"></div></div>
        \\<div class=c style="writing-mode: vertical-lr"><div id=o_vlr_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: right"></div></div>
        \\<div class=c style="writing-mode: vertical-lr; direction: rtl"><div id=o_vlr_rtl_R class=p style="left: 300px; right: 0; top: 0; align-self: start"></div></div>
        \\<div class=c style="writing-mode: vertical-lr; direction: rtl"><div id=o_vlr_rtl_L class=p style="left: 0; right: 300px; top: 0; align-self: end"></div></div>
        \\<div class=c style="writing-mode: vertical-lr; direction: rtl"><div id=o_vlr_rtl_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: left"></div></div>
        \\<div class=c style="writing-mode: vertical-lr; direction: rtl"><div id=o_vlr_rtl_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: right"></div></div>
        \\<div class=c style="writing-mode: sideways-lr"><div id=o_slr_R class=p style="left: 300px; right: 0; top: 0; align-self: start"></div></div>
        \\<div class=c style="writing-mode: sideways-lr"><div id=o_slr_L class=p style="left: 0; right: 300px; top: 0; align-self: end"></div></div>
        \\<div class=c style="writing-mode: sideways-lr"><div id=o_slr_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: right"></div></div>
        \\<div class=c style="writing-mode: sideways-lr"><div id=o_slr_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: left"></div></div>
        \\<div class=c style="writing-mode: sideways-lr; direction: rtl"><div id=o_slr_rtl_R class=p style="left: 300px; right: 0; top: 0; align-self: start"></div></div>
        \\<div class=c style="writing-mode: sideways-lr; direction: rtl"><div id=o_slr_rtl_L class=p style="left: 0; right: 300px; top: 0; align-self: end"></div></div>
        \\<div class=c style="writing-mode: sideways-lr; direction: rtl"><div id=o_slr_rtl_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: right"></div></div>
        \\<div class=c style="writing-mode: sideways-lr; direction: rtl"><div id=o_slr_rtl_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex"><div id=o_fr_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex"><div id=o_fr_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex"><div id=o_fr_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex"><div id=o_fr_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse"><div id=o_frr_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse"><div id=o_frr_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse"><div id=o_frr_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse"><div id=o_frr_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: column"><div id=o_fc_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: column"><div id=o_fc_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: column"><div id=o_fc_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: column"><div id=o_fc_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse"><div id=o_fcr_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse"><div id=o_fcr_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse"><div id=o_fcr_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse"><div id=o_fcr_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=o_frw_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=o_frw_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=o_frw_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=o_frw_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: column; flex-wrap: wrap-reverse"><div id=o_fcw_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: column; flex-wrap: wrap-reverse"><div id=o_fcw_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: column; flex-wrap: wrap-reverse"><div id=o_fcw_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: column; flex-wrap: wrap-reverse"><div id=o_fcw_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; direction: rtl"><div id=o_frr_rtl_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; direction: rtl"><div id=o_frr_rtl_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; direction: rtl"><div id=o_frr_rtl_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; direction: rtl"><div id=o_frr_rtl_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; direction: rtl"><div id=o_fcr_rtl_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; direction: rtl"><div id=o_fcr_rtl_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; direction: rtl"><div id=o_fcr_rtl_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; direction: rtl"><div id=o_fcr_rtl_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; flex-wrap: wrap-reverse"><div id=o_frrw_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; flex-wrap: wrap-reverse"><div id=o_frrw_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; flex-wrap: wrap-reverse"><div id=o_frrw_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; flex-wrap: wrap-reverse"><div id=o_frrw_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; writing-mode: vertical-rl"><div id=o_fcr_vrl_R class=p style="left: 300px; right: 0; top: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; writing-mode: vertical-rl"><div id=o_fcr_vrl_L class=p style="left: 0; right: 300px; top: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; writing-mode: vertical-rl"><div id=o_fcr_vrl_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; writing-mode: vertical-rl"><div id=o_fcr_vrl_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; writing-mode: vertical-rl"><div id=o_frr_vrl_R class=p style="left: 300px; right: 0; top: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; writing-mode: vertical-rl"><div id=o_frr_vrl_L class=p style="left: 0; right: 300px; top: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; writing-mode: vertical-rl"><div id=o_frr_vrl_B class=p style="top: 150px; bottom: 0; left: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; writing-mode: vertical-rl"><div id=o_frr_vrl_T class=p style="top: 0; bottom: 150px; left: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-wrap: nowrap; flex-direction: row"><div id=o_fnw_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-wrap: nowrap; flex-direction: row"><div id=o_fnw_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-wrap: nowrap; flex-direction: row"><div id=o_fnw_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-wrap: nowrap; flex-direction: row"><div id=o_fnw_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: grid; direction: rtl"><div id=o_g_rtl_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: grid; direction: rtl"><div id=o_g_rtl_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: grid; direction: rtl"><div id=o_g_rtl_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: grid; direction: rtl"><div id=o_g_rtl_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: grid"><div id=o_g_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: grid"><div id=o_g_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: grid"><div id=o_g_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: grid"><div id=o_g_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: hidden"><div id=o_frr_hid_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: hidden"><div id=o_frr_hid_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: hidden"><div id=o_frr_hid_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: hidden"><div id=o_frr_hid_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: visible"><div id=o_frr_vis_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: visible"><div id=o_frr_vis_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: visible"><div id=o_frr_vis_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; overflow: visible"><div id=o_frr_vis_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; overflow: visible"><div id=o_fcr_vis_R class=p style="left: 300px; right: 0; top: 0; justify-self: left"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; overflow: visible"><div id=o_fcr_vis_L class=p style="left: 0; right: 300px; top: 0; justify-self: right"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; overflow: visible"><div id=o_fcr_vis_B class=p style="top: 150px; bottom: 0; left: 0; align-self: start"></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; overflow: visible"><div id=o_fcr_vis_T class=p style="top: 0; bottom: 150px; left: 0; align-self: end"></div></div>
    );
    defer laid.deinit();
    try laid.expect("o_blk_R", 300, 0, 150, 100);
    try laid.expect("o_blk_L", 0, 0, 150, 100);
    try laid.expect("o_blk_B", 0, 150, 150, 100);
    try laid.expect("o_blk_T", 0, 0, 150, 100);
    try laid.expect("o_blk_rtl_R", 250, 0, 150, 100);
    try laid.expect("o_blk_rtl_L", -50, 0, 150, 100);
    try laid.expect("o_blk_rtl_B", 0, 150, 150, 100);
    try laid.expect("o_blk_rtl_T", 0, 0, 150, 100);
    try laid.expect("o_vrl_R", 250, 0, 150, 100);
    try laid.expect("o_vrl_L", -50, 0, 150, 100);
    try laid.expect("o_vrl_B", 0, 150, 150, 100);
    try laid.expect("o_vrl_T", 0, 0, 150, 100);
    try laid.expect("o_vrl_rtl_R", 250, 0, 150, 100);
    try laid.expect("o_vrl_rtl_L", -50, 0, 150, 100);
    try laid.expect("o_vrl_rtl_B", 0, 100, 150, 100);
    try laid.expect("o_vrl_rtl_T", 0, -50, 150, 100);
    try laid.expect("o_vlr_R", 300, 0, 150, 100);
    try laid.expect("o_vlr_L", 0, 0, 150, 100);
    try laid.expect("o_vlr_B", 0, 150, 150, 100);
    try laid.expect("o_vlr_T", 0, 0, 150, 100);
    try laid.expect("o_vlr_rtl_R", 300, 0, 150, 100);
    try laid.expect("o_vlr_rtl_L", 0, 0, 150, 100);
    try laid.expect("o_vlr_rtl_B", 0, 100, 150, 100);
    try laid.expect("o_vlr_rtl_T", 0, -50, 150, 100);
    try laid.expect("o_slr_R", 300, 0, 150, 100);
    try laid.expect("o_slr_L", 0, 0, 150, 100);
    try laid.expect("o_slr_B", 0, 100, 150, 100);
    try laid.expect("o_slr_T", 0, -50, 150, 100);
    try laid.expect("o_slr_rtl_R", 300, 0, 150, 100);
    try laid.expect("o_slr_rtl_L", 0, 0, 150, 100);
    try laid.expect("o_slr_rtl_B", 0, 150, 150, 100);
    try laid.expect("o_slr_rtl_T", 0, 0, 150, 100);
    try laid.expect("o_fr_R", 300, 0, 150, 100);
    try laid.expect("o_fr_L", 0, 0, 150, 100);
    try laid.expect("o_fr_B", 0, 150, 150, 100);
    try laid.expect("o_fr_T", 0, 0, 150, 100);
    try laid.expect("o_frr_R", 250, 0, 150, 100);
    try laid.expect("o_frr_L", -50, 0, 150, 100);
    try laid.expect("o_frr_B", 0, 150, 150, 100);
    try laid.expect("o_frr_T", 0, 0, 150, 100);
    try laid.expect("o_fc_R", 300, 0, 150, 100);
    try laid.expect("o_fc_L", 0, 0, 150, 100);
    try laid.expect("o_fc_B", 0, 150, 150, 100);
    try laid.expect("o_fc_T", 0, 0, 150, 100);
    try laid.expect("o_fcr_R", 300, 0, 150, 100);
    try laid.expect("o_fcr_L", 0, 0, 150, 100);
    try laid.expect("o_fcr_B", 0, 100, 150, 100);
    try laid.expect("o_fcr_T", 0, -50, 150, 100);
    try laid.expect("o_frw_R", 300, 0, 150, 100);
    try laid.expect("o_frw_L", 0, 0, 150, 100);
    try laid.expect("o_frw_B", 0, 100, 150, 100);
    try laid.expect("o_frw_T", 0, -50, 150, 100);
    try laid.expect("o_fcw_R", 250, 0, 150, 100);
    try laid.expect("o_fcw_L", -50, 0, 150, 100);
    try laid.expect("o_fcw_B", 0, 150, 150, 100);
    try laid.expect("o_fcw_T", 0, 0, 150, 100);
    try laid.expect("o_frr_rtl_R", 300, 0, 150, 100);
    try laid.expect("o_frr_rtl_L", 0, 0, 150, 100);
    try laid.expect("o_frr_rtl_B", 0, 150, 150, 100);
    try laid.expect("o_frr_rtl_T", 0, 0, 150, 100);
    try laid.expect("o_fcr_rtl_R", 250, 0, 150, 100);
    try laid.expect("o_fcr_rtl_L", -50, 0, 150, 100);
    try laid.expect("o_fcr_rtl_B", 0, 100, 150, 100);
    try laid.expect("o_fcr_rtl_T", 0, -50, 150, 100);
    try laid.expect("o_frrw_R", 250, 0, 150, 100);
    try laid.expect("o_frrw_L", -50, 0, 150, 100);
    try laid.expect("o_frrw_B", 0, 100, 150, 100);
    try laid.expect("o_frrw_T", 0, -50, 150, 100);
    try laid.expect("o_fcr_vrl_R", 300, 0, 150, 100);
    try laid.expect("o_fcr_vrl_L", 0, 0, 150, 100);
    try laid.expect("o_fcr_vrl_B", 0, 150, 150, 100);
    try laid.expect("o_fcr_vrl_T", 0, 0, 150, 100);
    try laid.expect("o_frr_vrl_R", 250, 0, 150, 100);
    try laid.expect("o_frr_vrl_L", -50, 0, 150, 100);
    try laid.expect("o_frr_vrl_B", 0, 100, 150, 100);
    try laid.expect("o_frr_vrl_T", 0, -50, 150, 100);
    try laid.expect("o_fnw_R", 300, 0, 150, 100);
    try laid.expect("o_fnw_L", 0, 0, 150, 100);
    try laid.expect("o_fnw_B", 0, 150, 150, 100);
    try laid.expect("o_fnw_T", 0, 0, 150, 100);
    try laid.expect("o_g_rtl_R", 250, 0, 150, 100);
    try laid.expect("o_g_rtl_L", -50, 0, 150, 100);
    try laid.expect("o_g_rtl_B", 0, 150, 150, 100);
    try laid.expect("o_g_rtl_T", 0, 0, 150, 100);
    try laid.expect("o_g_R", 300, 0, 150, 100);
    try laid.expect("o_g_L", 0, 0, 150, 100);
    try laid.expect("o_g_B", 0, 150, 150, 100);
    try laid.expect("o_g_T", 0, 0, 150, 100);
    try laid.expect("o_frr_hid_R", 250, 0, 150, 100);
    try laid.expect("o_frr_hid_L", -50, 0, 150, 100);
    try laid.expect("o_frr_hid_B", 0, 150, 150, 100);
    try laid.expect("o_frr_hid_T", 0, 0, 150, 100);
    try laid.expect("o_frr_vis_R", 250, 0, 150, 100);
    try laid.expect("o_frr_vis_L", 0, 0, 150, 100);
    try laid.expect("o_frr_vis_B", 0, 100, 150, 100);
    try laid.expect("o_frr_vis_T", 0, 0, 150, 100);
    try laid.expect("o_fcr_vis_R", 250, 0, 150, 100);
    try laid.expect("o_fcr_vis_L", 0, 0, 150, 100);
    try laid.expect("o_fcr_vis_B", 0, 100, 150, 100);
    try laid.expect("o_fcr_vis_T", 0, 0, 150, 100);
    try laid.done();
}
