// SPDX-License-Identifier: MIT
//! `justify-self` and `justify-items` on block-level boxes in block
//! layout (html.library 1.53), and on boxes positioned absolutely
//! between two insets: against the boxes Chrome 158 gives the same
//! markup, its `getBoundingClientRect`s in pixels, across from the
//! container's left. Where Chrome's text would be measured, a box of a
//! set width stands for it, so no font is measured.

const std = @import("std");
const css = @import("sdk").css;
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
    /// nearest `.c` container and down from its top.
    fn rect(laid: *Laid, id: []const u8) ![4]i32 {
        const n = try laid.node(id);
        var up = n.parent;
        const in = outer: while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse continue;
            var words = std.mem.tokenizeScalar(u8, v, ' ');
            while (words.next()) |word| {
                if (std.mem.eql(u8, word, "c")) break :outer p;
            }
        } else return error.NoContainer;
        const c = laid.page.nodeBox(in) orelse return error.NoBox;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        return .{ r.x - c.x, r.y - c.y, r.width, r.height };
    }

    /// `id`'s left, top, width and height in its container as Chrome
    /// has them, in pixels; null where not compared.
    fn expect(laid: *Laid, id: []const u8, x: f64, y: ?f64, w: ?f64, h: ?f64) !void {
        const got = try laid.rect(id);
        const want = [4]?f64{ x, y, w, h };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, want, names) |g, maybe, name| {
            const v = maybe orelse continue;
            const in64: i32 = @intFromFloat(@round(v * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ id, name, @as(f64, @floatFromInt(g)) / unit, v });
                return error.TestExpectedEqual;
            }
        }
    }

    fn expectX(laid: *Laid, id: []const u8, x: f64) !void {
        return laid.expect(id, x, null, null, null);
    }
};

const head =
    \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px; margin: 0 0 2px; display: flow-root; position: relative }
    \\.b { width: 100px; height: 10px } .w { width: 500px; height: 10px } .h { height: 10px } .k { width: 60px; height: 5px }
    \\.fl { float: left; width: 150px; height: 30px } canvas { display: block }</style>
    \\
;

test "justify-self on a block in block layout as Chrome 158 puts it: each value, safe and unsafe - unsafe the default -, its margins, auto margins first, right to left, self-start and self-end by its own direction, justify-items for auto - legacy inherited -, ahead of the -webkit- text-align values" {
    var laid: Laid = undefined;
    try laid.init(head ++
        \\<div class=c><div id=v_auto class=b style="justify-self: auto"></div></div>
        \\<div class=c><div id=v_normal class=b style="justify-self: normal"></div></div>
        \\<div class=c><div id=v_stretch class=b style="justify-self: stretch"></div></div>
        \\<div class=c><div id=v_start class=b style="justify-self: start"></div></div>
        \\<div class=c><div id=v_end class=b style="justify-self: end"></div></div>
        \\<div class=c><div id=v_center class=b style="justify-self: center"></div></div>
        \\<div class=c><div id=v_left class=b style="justify-self: left"></div></div>
        \\<div class=c><div id=v_right class=b style="justify-self: right"></div></div>
        \\<div class=c><div id=v_sstart class=b style="justify-self: self-start"></div></div>
        \\<div class=c><div id=v_send class=b style="justify-self: self-end"></div></div>
        \\<div class=c><div id=v_fstart class=b style="justify-self: flex-start"></div></div>
        \\<div class=c><div id=v_fend class=b style="justify-self: flex-end"></div></div>
        \\<div class=c><div id=v_flowend class=b style="justify-self: flow-end"></div></div>
        \\<div class=c><div id=v_base class=b style="justify-self: baseline"></div></div>
        \\<div class=c><div id=v_lbase class=b style="justify-self: last baseline"></div></div>
        \\<div class=c><div id=v_anchor class=b style="justify-self: anchor-center"></div></div>
        \\<div class=c><div id=v_legacy class=b style="justify-self: legacy center"></div></div>
        \\<div class=c><div id=v_safecenter class=b style="justify-self: safe center"></div></div>
        \\<div class=c><div id=o_center class=w style="justify-self: center"></div></div>
        \\<div class=c><div id=o_scenter class=w style="justify-self: safe center"></div></div>
        \\<div class=c><div id=o_ucenter class=w style="justify-self: unsafe center"></div></div>
        \\<div class=c><div id=o_end class=w style="justify-self: end"></div></div>
        \\<div class=c><div id=o_send class=w style="justify-self: safe end"></div></div>
        \\<div class=c dir=rtl><div id=o_rtl_end class=w style="justify-self: end"></div></div>
        \\<div class=c dir=rtl><div id=o_rtl_ucenter class=w style="justify-self: unsafe center"></div></div>
        \\<div class=c dir=rtl><div id=o_rtl_start class=w style="justify-self: start"></div></div>
        \\<div class=c><div id=o_end_ml class=b style="justify-self: end; margin-left: 350px"></div></div>
        \\<div class=c><div id=m_center_ml class=b style="justify-self: center; margin-left: 20px"></div></div>
        \\<div class=c><div id=m_center_mlr class=b style="justify-self: center; margin-left: 20px; margin-right: 60px"></div></div>
        \\<div class=c><div id=m_end_mr class=b style="justify-self: end; margin-right: 30px"></div></div>
        \\<div class=c><div id=m_start_mlauto class=b style="justify-self: start; margin-left: auto"></div></div>
        \\<div class=c><div id=m_end_auto class=b style="justify-self: end; margin: 0 auto"></div></div>
        \\<div class=c><div id=m_center_mrauto class=b style="justify-self: center; margin-right: auto"></div></div>
        \\<div class=c><div id=m_end_neg class=b style="justify-self: end; margin-right: -30px"></div></div>
        \\<div class=c><div id=m_center_neg class=b style="justify-self: center; margin-left: -60px"></div></div>
        \\<div class=c dir=rtl><div id=r_start class=b style="justify-self: start"></div></div>
        \\<div class=c dir=rtl><div id=r_end class=b style="justify-self: end"></div></div>
        \\<div class=c dir=rtl><div id=r_left class=b style="justify-self: left"></div></div>
        \\<div class=c dir=rtl><div id=r_right class=b style="justify-self: right"></div></div>
        \\<div class=c dir=rtl><div id=r_sstart class=b style="justify-self: self-start" dir=ltr></div></div>
        \\<div class=c dir=rtl><div id=r_send class=b style="justify-self: self-end" dir=ltr></div></div>
        \\<div class=c><div id=r_sstart2 class=b style="justify-self: self-start" dir=rtl></div></div>
        \\<div class=c><div id=r_send2 class=b style="justify-self: self-end" dir=rtl></div></div>
        \\<div class=c dir=rtl><div id=r_center_ml class=b style="justify-self: center; margin-right: 20px"></div></div>
        \\<div class=c dir=rtl><div id=r_center_odd class=b style="justify-self: center; width: 101px"></div></div>
        \\<div class=c><div id=l_center_odd class=b style="justify-self: center; width: 101px"></div></div>
        \\<div class=c style="justify-items: center"><div id=i_center class=b></div></div>
        \\<div class=c style="justify-items: end"><div id=i_end class=b></div></div>
        \\<div class=c style="justify-items: legacy center"><div id=i_lcenter class=b></div></div>
        \\<div class=c style="justify-items: legacy right"><div id=i_lright class=b></div></div>
        \\<div class=c style="justify-items: center legacy"><div id=i_clegacy class=b></div></div>
        \\<div class=c style="justify-items: legacy"><div id=i_legacy class=b></div></div>
        \\<div class=c style="justify-items: center"><div id=i_c_self class=b style="justify-self: end"></div></div>
        \\<div class=c style="justify-items: legacy center"><div id=i_lc_mid style="justify-items: legacy"><div id=i_lc_inner class=b></div></div></div>
        \\<div class=c style="justify-items: legacy center"><div id=i_lc_mid3 style="justify-items: start"><div id=i_lc_inner3 class=b></div></div></div>
        \\<div class=c dir=rtl style="justify-items: legacy left"><div id=r_i_lleft class=b></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=k_auto class=b></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=k_start class=b style="justify-self: start"></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=k_end class=b style="justify-self: end"></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=k_stretch class=b style="justify-self: stretch"></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=k_base class=b style="justify-self: baseline"></div></div>
        \\<div class=c style="text-align: -webkit-center; justify-items: start"><div id=k_i_start class=b></div></div>
        \\<div class=c style="text-align: -webkit-center; justify-items: legacy left"><div id=k_i_lleft class=b></div></div>
        \\<div class=c style="text-align: -webkit-right"><div id=k_r_center class=b style="justify-self: center"></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=k_o_end class=w style="justify-self: end"></div></div>
        \\<div class=c style="text-align: -webkit-right"><div id=k_o_auto class=w></div></div>
        \\<div class=c style="text-align: center"><div id=k_plain_end class=b style="justify-self: end"></div></div>
    );
    defer laid.deinit();
    const Case = struct { []const u8, f64 };
    const cases = [_]Case{
        .{ "v_auto", 0 },           .{ "v_normal", 0 },         .{ "v_stretch", 0 },        .{ "v_start", 0 },
        .{ "v_end", 300 },          .{ "v_center", 150 },       .{ "v_left", 0 },           .{ "v_right", 300 },
        .{ "v_sstart", 0 },         .{ "v_send", 300 },         .{ "v_fstart", 0 },         .{ "v_fend", 300 },
        .{ "v_flowend", 300 },      .{ "v_base", 0 },           .{ "v_lbase", 0 },          .{ "v_anchor", 150 },
        .{ "v_legacy", 0 },         .{ "v_safecenter", 150 },   .{ "o_center", -50 },       .{ "o_scenter", 0 },
        .{ "o_ucenter", -50 },      .{ "o_end", -100 },         .{ "o_send", 0 },           .{ "o_rtl_end", 0 },
        .{ "o_rtl_ucenter", -50 },  .{ "o_rtl_start", -100 },   .{ "o_end_ml", 300 },       .{ "m_center_ml", 160 },
        .{ "m_center_mlr", 130 },   .{ "m_end_mr", 270 },       .{ "m_start_mlauto", 300 }, .{ "m_end_auto", 150 },
        .{ "m_center_mrauto", 0 },  .{ "m_end_neg", 330 },      .{ "m_center_neg", 120 },   .{ "r_start", 300 },
        .{ "r_end", 0 },            .{ "r_left", 0 },           .{ "r_right", 300 },        .{ "r_sstart", 0 },
        .{ "r_send", 300 },         .{ "r_sstart2", 300 },      .{ "r_send2", 0 },          .{ "r_center_ml", 140 },
        .{ "r_center_odd", 149.5 }, .{ "l_center_odd", 149.5 }, .{ "i_center", 150 },       .{ "i_end", 300 },
        .{ "i_lcenter", 150 },      .{ "i_lright", 300 },       .{ "i_clegacy", 150 },      .{ "i_legacy", 0 },
        .{ "i_c_self", 300 },       .{ "i_lc_inner", 150 },     .{ "i_lc_inner3", 150 },    .{ "r_i_lleft", 0 },
        .{ "k_auto", 150 },         .{ "k_start", 0 },          .{ "k_end", 300 },          .{ "k_stretch", 0 },
        .{ "k_base", 0 },           .{ "k_i_start", 0 },        .{ "k_i_lleft", 0 },        .{ "k_r_center", 150 },
        .{ "k_o_end", -100 },       .{ "k_o_auto", 0 },         .{ "k_plain_end", 300 },
    };
    for (cases) |case| try laid.expectX(case[0], case[1]);
    // A box whose `justify-self: auto` takes a `justify-items` is as
    // wide as its content asks.
    try laid.expect("i_lc_mid", 150, null, 100, null);
    try laid.expect("i_lc_mid3", 150, null, 100, null);
}

test "justify-self on a block in block layout as Chrome 158 sizes it: an auto width as its content asks (fit-content) but for normal and stretch, within its margins, least and greatest widths; a table's, a picture's and an aspect-ratio box's stretched by stretch alone; other blocks - flex, grid, flow roots, list items, fieldsets, hr - alike" {
    var laid: Laid = undefined;
    try laid.init(head ++
        \\<div class=c><div id=w_center style="justify-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=w_end style="justify-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=w_start style="justify-self: start"><div class=k></div></div></div>
        \\<div class=c><div id=w_stretch style="justify-self: stretch"><div class=k></div></div></div>
        \\<div class=c><div id=w_normal style="justify-self: normal"><div class=k></div></div></div>
        \\<div class=c><div id=w_ml style="justify-self: end; margin-left: 30px; margin-right: 50px"><div class=k></div></div></div>
        \\<div class=c><div id=w_mlauto style="justify-self: end; margin-left: auto"><div class=k></div></div></div>
        \\<div class=c><div id=w_mauto style="justify-self: center; margin: 0 auto"><div class=k></div></div></div>
        \\<div class=c><div id=w_pad style="justify-self: end; padding: 0 10px; border-left: 5px solid"><div class=k></div></div></div>
        \\<div class=c><div id=w_minw style="justify-self: center; min-width: 200px"><div class=k></div></div></div>
        \\<div class=c><div id=w_maxw style="justify-self: center; max-width: 20px"><div class=k></div></div></div>
        \\<div class=c><div id=w_long style="justify-self: center"><div class=k style="display:inline-block"></div> <div class=k style="display:inline-block"></div> <div class=k style="display:inline-block"></div> <div class=k style="display:inline-block"></div> <div class=k style="display:inline-block"></div> <div class=k style="display:inline-block"></div> <div class=k style="display:inline-block"></div></div></div>
        \\<div class=c><div id=w_big style="justify-self: center"><div style="width: 500px; height: 5px"></div></div></div>
        \\<div class=c><div id=w_empty class=h style="justify-self: center"></div></div>
        \\<div class=c><div id=w_pct class=h style="justify-self: center; width: 50%"></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=w_wk_normal class=h></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=w_wk_start style="justify-self: start"><div class=k></div></div></div>
        \\<div class=c style="justify-items: center"><div id=i_c_mid><div id=i_c_inner class=b></div></div></div>
        \\<div class=c><table id=t_center style="width: 100px; justify-self: center; border-spacing: 0"><tr><td style="padding: 0">x</td></tr></table></div>
        \\<div class=c><table id=t_auto style="justify-self: end; border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=t_stretch style="justify-self: stretch; border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=t_stretch_m style="justify-self: stretch; margin: 0 20px; border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><table id=t_mauto style="justify-self: end; margin: 0 auto; border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c style="justify-items: stretch"><table id=t_items_stretch style="border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><canvas id=cv_end style="justify-self: end"></canvas></div>
        \\<div class=c><canvas id=cv_center style="justify-self: center"></canvas></div>
        \\<div class=c><canvas id=cv_stretch style="justify-self: stretch"></canvas></div>
        \\<div class=c><canvas id=cv_stretch_m style="justify-self: stretch; margin: 0 20px; padding: 0 5px"></canvas></div>
        \\<div class=c><canvas id=cv_stretch_h style="justify-self: stretch; height: 50px"></canvas></div>
        \\<div class=c><canvas id=cv_stretch_maxh style="justify-self: stretch; max-height: 50px"></canvas></div>
        \\<div class=c style="justify-items: stretch"><canvas id=cv_items_stretch></canvas></div>
        \\<div class=c><canvas id=cv_normal></canvas></div>
        \\<div class=c><canvas id=cv_wide style="justify-self: center; width: 500px; height: 10px"></canvas></div>
        \\<div class=c><div id=w_ar style="aspect-ratio: 2; justify-self: end; height: 10px"></div></div>
        \\<div class=c><div id=w_ar_s style="aspect-ratio: 2; justify-self: stretch; height: 10px"></div></div>
        \\<div class=c><div id=w_ar_n style="aspect-ratio: 2; height: 10px"></div></div>
        \\<div class=c><div id=x_flex style="display: flex; justify-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=x_grid style="display: grid; justify-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=x_flow_root style="display: flow-root; justify-self: center"><div class=k></div></div></div>
        \\<div class=c><ul style="margin: 0; padding: 0"><li id=x_li style="justify-self: end"><div class=k></div></li></ul></div>
        \\<div class=c><fieldset id=x_fieldset style="justify-self: end; margin: 0; padding: 0; border: 0"><div class=k></div></fieldset></div>
        \\<div class=c><hr id=x_hr style="justify-self: end; margin: 0; width: 100px"></div>
        \\<div class=c><hr id=x_hr_auto style="justify-self: end; margin: 0"></div>
        \\<div class=c><span><div id=x_blockininline class=b style="justify-self: end"></div></span></div>
    );
    defer laid.deinit();
    try laid.expect("w_center", 170, null, 60, null);
    try laid.expect("w_end", 340, null, 60, null);
    try laid.expect("w_start", 0, null, 60, null);
    try laid.expect("w_stretch", 0, null, 400, null);
    try laid.expect("w_normal", 0, null, 400, null);
    try laid.expect("w_ml", 290, null, 60, null);
    try laid.expect("w_mlauto", 340, null, 60, null);
    try laid.expect("w_mauto", 170, null, 60, null);
    try laid.expect("w_pad", 315, null, 85, null);
    try laid.expect("w_minw", 100, null, 200, null);
    try laid.expect("w_maxw", 190, null, 20, null);
    try laid.expect("w_long", 0, null, 400, null);
    try laid.expect("w_big", -50, null, 500, null);
    try laid.expect("w_empty", 200, null, 0, null);
    try laid.expect("w_pct", 100, null, 200, null);
    try laid.expect("w_wk_normal", 0, null, 400, null);
    try laid.expect("w_wk_start", 0, null, 60, null);
    try laid.expect("i_c_mid", 150, null, 100, null);
    try laid.expect("i_c_inner", 150, null, 100, null);
    try laid.expect("t_center", 150, null, 100, null);
    try laid.expect("t_auto", 340, null, 60, null);
    try laid.expect("t_stretch", 0, null, 400, null);
    try laid.expect("t_stretch_m", 20, null, 360, null);
    try laid.expect("t_mauto", 170, null, 60, null);
    try laid.expect("t_items_stretch", 0, null, 400, null);
    try laid.expect("cv_end", 100, 0, 300, 150);
    try laid.expect("cv_center", 50, 0, 300, 150);
    try laid.expect("cv_stretch", 0, 0, 400, 200);
    try laid.expect("cv_stretch_m", 20, 0, 360, 175);
    try laid.expect("cv_stretch_h", 0, 0, 400, 50);
    try laid.expect("cv_stretch_maxh", 0, 0, 400, 50);
    try laid.expect("cv_items_stretch", 0, 0, 400, 200);
    try laid.expect("cv_normal", 0, 0, 300, 150);
    try laid.expect("cv_wide", -50, 0, 500, 10);
    try laid.expect("w_ar", 380, null, 20, 10);
    try laid.expect("w_ar_s", 0, null, 400, 10);
    try laid.expect("w_ar_n", 0, null, 20, 10);
    try laid.expect("x_flex", 340, null, 60, null);
    try laid.expect("x_grid", 340, null, 60, null);
    try laid.expect("x_flow_root", 170, null, 60, null);
    try laid.expect("x_li", 340, null, 60, null);
    try laid.expect("x_fieldset", 340, null, 60, null);
    try laid.expect("x_hr", 298, null, 102, null);
    try laid.expect("x_hr_auto", 398, null, 2, null);
    try laid.expect("x_blockininline", 300, null, 100, null);
}

test "justify-self beside floats as Chrome 158 puts a formatting context of its own in the room they leave: from where its margins put it there, unsafe; fit-content within that room, a table's and a picture's stretched to it; below the floats where it does not fit; a block that does not avoid them as if none were there" {
    var laid: Laid = undefined;
    try laid.init(head ++
        \\<div class=c><div class=fl></div><div id=bf_center class=b style="overflow: hidden; justify-self: center"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_end class=b style="overflow: hidden; justify-self: end"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_center_ml class=b style="overflow: hidden; justify-self: center; margin-left: 20px"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_center_ml200 class=b style="overflow: hidden; justify-self: center; margin-left: 200px"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_end_mr class=b style="overflow: hidden; justify-self: end; margin-right: 30px"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_auto_w style="overflow: hidden; justify-self: end"><div class=k></div></div></div>
        \\<div class=c><div class=fl></div><div id=bf_auto_w_c style="overflow: hidden; justify-self: center"><div class=k></div></div></div>
        \\<div class=c><div class=fl></div><div id=bf_auto_w_s style="overflow: hidden; justify-self: start"><div class=k></div></div></div>
        \\<div class=c><div class=fl></div><div id=bf_plain class=b style="justify-self: end"></div></div>
        \\<div class=c dir=rtl><div class=fl style="float: right"></div><div id=bf_rtl_end class=b style="overflow: hidden; justify-self: end"></div></div>
        \\<div class=c dir=rtl><div class=fl style="float: right"></div><div id=bf_rtl_start class=b style="overflow: hidden; justify-self: start"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_ovf class=b style="overflow: hidden; justify-self: end; width: 300px"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_ovf_c class=b style="overflow: hidden; justify-self: center; width: 280px"></div></div>
        \\<div class=c><div class=fl></div><div id=bf_mlauto class=b style="overflow: hidden; justify-self: start; margin-left: auto"></div></div>
        \\<div class=c style="text-align: -webkit-center"><div class=fl></div><div id=bf_wk_end class=b style="overflow: hidden; justify-self: end"></div></div>
        \\<div class=c style="justify-items: center"><div class=fl></div><div id=bf_items class=b style="overflow: hidden"></div></div>
        \\<div class=c><div class=fl></div><table id=bf_table style="justify-self: end; border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><div class=fl></div><table id=bf_table_s style="justify-self: stretch; border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><div class=fl></div><div id=bf_minw style="overflow: hidden; justify-self: end; min-width: 200px"><div class=k></div></div></div>
        \\<div class=c><div class=fl></div><canvas id=bf_cv_s style="justify-self: stretch; height: 10px"></canvas></div>
        \\<div class=c><div class=fl></div><canvas id=bf_cv_end style="justify-self: end; width: 50px; height: 10px"></canvas></div>
    );
    defer laid.deinit();
    try laid.expect("bf_center", 225, 0, 100, null);
    try laid.expect("bf_end", 300, 0, 100, null);
    try laid.expect("bf_center_ml", 215, 0, 100, null);
    try laid.expect("bf_center_ml200", 175, 0, 100, null);
    try laid.expect("bf_end_mr", 270, 0, 100, null);
    try laid.expect("bf_auto_w", 340, 0, 60, null);
    try laid.expect("bf_auto_w_c", 245, 0, 60, null);
    try laid.expect("bf_auto_w_s", 150, 0, 60, null);
    try laid.expect("bf_plain", 300, 0, 100, null);
    try laid.expect("bf_rtl_end", 0, 0, 100, null);
    try laid.expect("bf_rtl_start", 150, 0, 100, null);
    try laid.expect("bf_ovf", 100, 30, 300, null);
    try laid.expect("bf_ovf_c", 60, 30, 280, null);
    try laid.expect("bf_mlauto", 300, 0, 100, null);
    try laid.expect("bf_wk_end", 300, 0, 100, null);
    try laid.expect("bf_items", 225, 0, 100, null);
    try laid.expect("bf_table", 340, 0, 60, null);
    try laid.expect("bf_table_s", 150, 0, 250, null);
    try laid.expect("bf_minw", 200, 0, 200, null);
    try laid.expect("bf_cv_s", 150, 0, 250, 10);
    try laid.expect("bf_cv_end", 350, 0, 50, 10);
}

test "justify-self where Chrome 158 has it put nothing - a float, an anonymous block, a block in an inline under justify-items, a legend, a box positioned absolutely by one inset - and where it puts a box positioned absolutely between two: its own alone, fit-content, stretch, staying in its containing block where not unsafe" {
    var laid: Laid = undefined;
    try laid.init(head ++
        \\<div class=c><div id=f_float class=b style="float: left; justify-self: center"></div></div>
        \\<div class=c><div id=f_floatr class=b style="float: right; justify-self: start"></div></div>
        \\<div class=c style="justify-items: center"><span id=an_text>xx</span><div id=an_block class=b></div></div>
        \\<div class=c style="justify-items: center"><span><div id=bi class=b></div></span></div>
        \\<div class=c style="justify-items: legacy center"><span><div id=bi2 class=b></div></span></div>
        \\<div class=c><fieldset style="margin: 0; padding: 0; border: 0"><legend id=x_legend_c style="justify-self: center; width: 100px; padding: 0">xx</legend></fieldset></div>
        \\<div class=c><div id=a_insets class=b style="position: absolute; left: 0; right: 0; justify-self: center"></div></div>
        \\<div class=c><div id=a_insets_end class=b style="position: absolute; left: 0; right: 0; justify-self: end"></div></div>
        \\<div class=c><div id=a_insets_normal class=h style="position: absolute; left: 0; right: 0"></div></div>
        \\<div class=c><div id=a_left_only class=b style="position: absolute; left: 20px; justify-self: center"></div></div>
        \\<div class=c><div id=as_right_only class=b style="position: absolute; right: 20px; justify-self: center"></div></div>
        \\<div class=c><div id=a_insets_partial class=b style="position: absolute; left: 50px; right: 50px; justify-self: end"></div></div>
        \\<div class=c style="justify-items: center"><div id=a_items class=b style="position: absolute; left: 0; right: 0"></div></div>
        \\<div class=c style="justify-items: legacy center"><div id=a_items_legacy class=b style="position: absolute; left: 0; right: 0"></div></div>
        \\<div class=c><div id=a_insets_mauto class=b style="position: absolute; left: 0; right: 0; margin: 0 auto; justify-self: end"></div></div>
        \\<div class=c><div id=a_ovf class=w style="position: absolute; left: 0; right: 0; justify-self: center"></div></div>
        \\<div class=c dir=rtl><div id=a_rtl_end class=b style="position: absolute; left: 0; right: 0; justify-self: end"></div></div>
        \\<div class=c><div id=a_left_right class=b style="position: absolute; left: 0; right: 0; justify-self: right"></div></div>
        \\<div class=c style="text-align: -webkit-center"><div id=as_wk class=b style="position: absolute; left: 0; right: 0"></div></div>
        \\<div class=c><div id=as_insets_ml class=b style="position: absolute; left: 0; right: 0; margin-left: 40px; justify-self: center"></div></div>
        \\<div class=c><div id=as_insets_ovf_u class=b style="position: absolute; left: 0; right: 0; width: 500px; justify-self: unsafe center"></div></div>
        \\<div class=c><div id=as_insets_ovf_e class=b style="position: absolute; left: 0; right: 0; width: 500px; justify-self: end"></div></div>
        \\<div class=c><div id=as_insets_ovf_fit class=b style="position: absolute; left: 200px; right: 100px; justify-self: end; width: 150px"></div></div>
        \\<div class=c><div id=as_insets_ovf_fit_c class=b style="position: absolute; left: 200px; right: 100px; justify-self: center; width: 150px"></div></div>
        \\<div class=c><div id=as_insets_sstart class=b dir=rtl style="position: absolute; left: 0; right: 0; justify-self: self-start"></div></div>
        \\<div class=c><div id=as_insets_minw class=b style="position: absolute; left: 0; right: 0; width: auto; min-width: 150px; justify-self: center"></div></div>
        \\<div class=c><div id=as_insets_baseline class=b style="position: absolute; left: 0; right: 0; justify-self: baseline"></div></div>
        \\<div class=c><div id=as_insets_lbaseline class=b style="position: absolute; left: 0; right: 0; justify-self: last baseline"></div></div>
        \\<div class=c><div id=as_ovf_imcb class=b style="position: absolute; left: 200px; right: 100px; width: 500px; justify-self: end"></div></div>
        \\<div class=c><div id=as_ovf_imcb_c class=b style="position: absolute; left: 200px; right: 100px; width: 500px; justify-self: center"></div></div>
        \\<div class=c dir=rtl><div id=as_ovf_rtl class=b style="position: absolute; left: 100px; right: 200px; width: 500px; justify-self: center"></div></div>
        \\<div class=c dir=rtl><div id=as_ovf_fit_rtl class=b style="position: absolute; left: 100px; right: 200px; width: 150px; justify-self: start"></div></div>
        \\<div class=c><div id=as_ovf_fit_s class=b style="position: absolute; left: 300px; right: 0px; width: 150px; justify-self: start"></div></div>
        \\<div class=c><div id=as_ovf_fit_s2 class=b style="position: absolute; left: 300px; right: 0px; width: 150px; justify-self: safe start"></div></div>
        \\<div class=c><div id=as_ovf_fit_neg class=b style="position: absolute; left: -50px; right: 350px; width: 150px; justify-self: end"></div></div>
        \\<div class=c><div id=as_ovf_out class=b style="position: absolute; left: 450px; right: -150px; width: 50px; justify-self: end"></div></div>
        \\<div class=c><div id=as_ovf_out_c class=b style="position: absolute; left: 450px; right: -150px; width: 50px; justify-self: center"></div></div>
        \\<div class=c><div id=as_neg_ml class=b style="position: absolute; left: 0; right: 0; margin-left: -50px; justify-self: start"></div></div>
        \\<div class=c><div id=as_ml_end class=b style="position: absolute; left: 0; right: 0; margin-right: 30px; justify-self: end"></div></div>
        \\<div class=c><div id=as_ml_ovf class=b style="position: absolute; left: 0; right: 0; margin-left: 350px; justify-self: end"></div></div>
        \\<div class=c><div id=as_ar class=b style="position: absolute; left: 0; right: 0; width: auto; height: 10px; aspect-ratio: 2; justify-self: end"></div></div>
        \\<div class=c><canvas id=as_cv_s style="position: absolute; left: 0; right: 0; justify-self: stretch"></canvas></div>
        \\<div class=c><canvas id=as_cv_e style="position: absolute; left: 0; right: 0; justify-self: end"></canvas></div>
        \\<div class=c><div id=as_k style="position: absolute; left: 0; right: 0; justify-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=as_k_pad style="position: absolute; left: 10px; right: 20px; padding: 0 5px; justify-self: center"><div class=k></div></div></div>
        \\<div class=c><div id=as_k_max style="position: absolute; left: 0; right: 0; max-width: 30px; justify-self: end"><div class=k></div></div></div>
        \\<div class=c><div id=as_k_min style="position: absolute; left: 0; right: 0; min-width: 100px; justify-self: end"><div class=k></div></div></div>
        \\<div class=c><table id=as_tbl style="position: absolute; left: 0; right: 0; justify-self: stretch; border-spacing: 0"><tr><td style="padding: 0"><div class=k></div></td></tr></table></div>
        \\<div class=c><div id=as_tbl_c style="position: absolute; left: 0; right: 0; display: table; justify-self: center"><div class=k></div></div></div>
        \\<div class=c style="height: 30px"><div id=as_rel class=b style="position: relative; left: 10px; justify-self: center"></div></div>
    );
    defer laid.deinit();
    try laid.expect("f_float", 0, null, 100, null);
    try laid.expect("f_floatr", 300, null, 100, null);
    try laid.expectX("an_text", 0);
    try laid.expectX("an_block", 150);
    try laid.expectX("bi", 0);
    try laid.expectX("bi2", 0);
    try laid.expect("x_legend_c", 0, null, 100, null);
    try laid.expect("a_insets", 150, null, 100, null);
    try laid.expect("a_insets_end", 300, null, 100, null);
    try laid.expect("a_insets_normal", 0, null, 400, null);
    try laid.expectX("a_left_only", 20);
    try laid.expectX("as_right_only", 280);
    try laid.expectX("a_insets_partial", 250);
    try laid.expectX("a_items", 0);
    try laid.expectX("a_items_legacy", 0);
    try laid.expectX("a_insets_mauto", 150);
    try laid.expect("a_ovf", 0, null, 500, null);
    try laid.expectX("a_rtl_end", 0);
    try laid.expectX("a_left_right", 300);
    try laid.expectX("as_wk", 0);
    try laid.expectX("as_insets_ml", 170);
    try laid.expectX("as_insets_ovf_u", -50);
    try laid.expectX("as_insets_ovf_e", 0);
    try laid.expectX("as_insets_ovf_fit", 150);
    try laid.expectX("as_insets_ovf_fit_c", 175);
    try laid.expectX("as_insets_sstart", 300);
    try laid.expect("as_insets_minw", 125, null, 150, null);
    try laid.expectX("as_insets_baseline", 0);
    try laid.expectX("as_insets_lbaseline", 300);
    try laid.expectX("as_ovf_imcb", 0);
    try laid.expectX("as_ovf_imcb_c", 0);
    try laid.expectX("as_ovf_rtl", -100);
    try laid.expectX("as_ovf_fit_rtl", 50);
    try laid.expectX("as_ovf_fit_s", 250);
    try laid.expectX("as_ovf_fit_s2", 300);
    try laid.expectX("as_ovf_fit_neg", -50);
    try laid.expectX("as_ovf_out", 500);
    try laid.expectX("as_ovf_out_c", 475);
    try laid.expectX("as_neg_ml", -50);
    try laid.expectX("as_ml_end", 270);
    try laid.expectX("as_ml_ovf", 350);
    try laid.expect("as_ar", 380, null, 20, 10);
    try laid.expect("as_cv_s", 0, null, 400, 200);
    try laid.expect("as_cv_e", 100, null, 300, 150);
    try laid.expect("as_k", 340, null, 60, null);
    try laid.expect("as_k_pad", 160, null, 70, null);
    try laid.expect("as_k_max", 370, null, 30, null);
    try laid.expect("as_k_min", 300, null, 100, null);
    try laid.expect("as_tbl", 0, null, 400, null);
    try laid.expect("as_tbl_c", 170, null, 60, null);
    try laid.expectX("as_rel", 160);
}

test "justify-self down a vertical writing mode as Chrome 158 puts it: along the lines, top to bottom - bottom to top right to left -, fit-content there; an orthogonal box in its parent's lines, by its own self-end; beside a float" {
    var laid: Laid = undefined;
    try laid.init(head ++
        \\<style>.v { writing-mode: vertical-rl; height: 400px; width: 30px }</style>
        \\<div class="c v"><div id=vt_center style="width: 10px; height: 100px; justify-self: center"></div></div>
        \\<div class="c v"><div id=vt_end style="width: 10px; height: 100px; justify-self: end"></div></div>
        \\<div class="c v"><div id=vt_left style="width: 10px; height: 100px; justify-self: left"></div></div>
        \\<div class="c v"><div id=vt_right style="width: 10px; height: 100px; justify-self: right"></div></div>
        \\<div class=c style="writing-mode: vertical-lr; height: 400px; width: 30px"><div id=vl_end style="width: 10px; height: 100px; justify-self: end"></div></div>
        \\<div class="c v"><div id=vt_w_end style="width: 20px; justify-self: end"><div style="width: 5px; height: 60px"></div></div></div>
        \\<div class="c v"><div id=vt_orth style="writing-mode: horizontal-tb; width: 10px; height: 100px; justify-self: end"></div></div>
        \\<div class="c v"><div id=vt_orth_s style="writing-mode: horizontal-tb; width: 10px; height: 100px; justify-self: self-end"></div></div>
        \\<div class=c><div id=h_orth style="writing-mode: vertical-rl; width: 100px; height: 10px; justify-self: end"></div></div>
        \\<div class="c v" dir=rtl><div id=vt_rtl_end style="width: 10px; height: 100px; justify-self: end"></div></div>
        \\<div class="c v" style="justify-items: legacy center"><div id=vt_items style="width: 10px; height: 100px"></div></div>
        \\<div class="c v" style="text-align: -webkit-center"><div id=vt_wk_start style="width: 10px; height: 100px; justify-self: start"></div></div>
        \\<div class=c style="writing-mode: vertical-lr; height: 400px; width: 30px"><div style="float: left; width: 10px; height: 150px"></div><div id=vl_bf style="overflow: hidden; width: 10px; height: 100px; justify-self: center"></div></div>
    );
    defer laid.deinit();
    try laid.expect("vt_center", 20, 150, 10, 100);
    try laid.expect("vt_end", 20, 300, 10, 100);
    try laid.expect("vt_left", 20, 0, 10, 100);
    try laid.expect("vt_right", 20, 300, 10, 100);
    try laid.expect("vl_end", 0, 300, 10, 100);
    try laid.expect("vt_w_end", 10, 340, 20, 60);
    try laid.expect("vt_orth", 20, 300, 10, 100);
    try laid.expect("vt_orth_s", 20, 300, 10, 100);
    try laid.expect("h_orth", 300, 0, 100, 10);
    try laid.expect("vt_rtl_end", 20, 0, 10, 100);
    try laid.expect("vt_items", 20, 150, 10, 100);
    try laid.expect("vt_wk_start", 20, 0, 10, 100);
    try laid.expect("vl_bf", 0, 225, 10, 100);
}

test "justify-self of a box positioned absolutely with neither inset across as Chrome 158 puts it at its static position: one that was block-level met in block layout in its block's content box - its own, else the block's justify-items -, fit-content in the room that leaves it, unsafe but where safe; one met on a line about its point - by its own alone, at the point alone on its line; right to left, its own direction for self-start and self-end; down a vertical writing mode; a flex container's and a grid's as wide as the room its static position leaves, safe by its own justify-self and align-self alone" {
    var laid: Laid = undefined;
    try laid.init(head ++
        \\<style>.p { margin-left: 50px; width: 200px; padding: 0 10px; border-left: 5px solid; min-height: 12px } .a { position: absolute; width: 100px; height: 10px }
        \\.aw { position: absolute; width: 300px; height: 10px } .ib { display: inline-block; width: 20px; height: 5px } .wr { display: flex; flex-wrap: wrap } .wr > div { width: 60px; height: 5px; flex: none }
        \\.f { display: flex; margin-left: 50px; width: 200px; padding: 0 10px; border-left: 5px solid; height: 12px } .v { writing-mode: vertical-rl; width: 30px; height: 400px }</style>
        \\<div class=c><div class=p><div id=st_auto class=a style="justify-self: auto"></div></div></div>
        \\<div class=c><div class=p><div id=st_normal class=a style="justify-self: normal"></div></div></div>
        \\<div class=c><div class=p><div id=st_start class=a style="justify-self: start"></div></div></div>
        \\<div class=c><div class=p><div id=st_end class=a style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p><div id=st_center class=a style="justify-self: center"></div></div></div>
        \\<div class=c><div class=p><div id=st_left class=a style="justify-self: left"></div></div></div>
        \\<div class=c><div class=p><div id=st_right class=a style="justify-self: right"></div></div></div>
        \\<div class=c><div class=p><div id=st_sstart class=a style="justify-self: self-start"></div></div></div>
        \\<div class=c><div class=p><div id=st_send class=a style="justify-self: self-end"></div></div></div>
        \\<div class=c><div class=p><div id=st_fend class=a style="justify-self: flex-end"></div></div></div>
        \\<div class=c><div class=p><div id=st_stretch class=a style="justify-self: stretch"></div></div></div>
        \\<div class=c><div class=p><div id=st_base class=a style="justify-self: baseline"></div></div></div>
        \\<div class=c><div class=p><div id=st_lbase class=a style="justify-self: last baseline"></div></div></div>
        \\<div class=c><div class=p><div id=st_anchor class=a style="justify-self: anchor-center"></div></div></div>
        \\<div class=c><div class=p><div id=st_scenter class=a style="justify-self: safe center"></div></div></div>
        \\<div class=c><div class=p><div id=st_send_rtl class=a dir=rtl style="justify-self: self-end"></div></div></div>
        \\<div class=c><div class=p><div id=st_end_rtl class=a dir=rtl style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p><div id=so_center class=aw style="justify-self: center"></div></div></div>
        \\<div class=c><div class=p><div id=so_end class=aw style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p><div id=so_send class=aw style="justify-self: safe end"></div></div></div>
        \\<div class=c><div class=p><div id=so_uend class=aw style="justify-self: unsafe end"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 0"><div id=so0_center class=aw style="justify-self: center"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 0"><div id=so0_scenter class=aw style="justify-self: safe center"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 0"><div id=so0_send class=aw style="justify-self: safe end"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 0"><div id=so0_wide class=aw style="justify-self: end; width: 500px"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 200px"><div id=so200_end class=aw style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 200px"><div id=so200_center class=aw style="justify-self: center"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 200px"><div id=so200_scenter class=aw style="justify-self: safe center"></div></div></div>
        \\<div class=c><div class=p style="margin-left: 200px"><div id=so200_start class=aw style="justify-self: start"></div></div></div>
        \\<div class=c><div class=p><div id=sw_normal style="position: absolute"><div class=k></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_center style="position: absolute; justify-self: center"><div class=k></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_end style="position: absolute; justify-self: end"><div class=k></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_stretch style="position: absolute; justify-self: stretch"><div class=k></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_stretch_e style="position: absolute; justify-self: stretch; height: 10px"></div></div></div>
        \\<div class=c><div class=p><div id=sw_wrap_n style="position: absolute"><div class=wr><div></div><div></div><div></div><div></div><div></div><div></div></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_wrap_c style="position: absolute; justify-self: center"><div class=wr><div></div><div></div><div></div><div></div><div></div><div></div></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_wrap_e style="position: absolute; justify-self: end"><div class=wr><div></div><div></div><div></div><div></div><div></div><div></div></div></div></div></div>
        \\<div class=c><div class=p style="margin-left: 200px"><div id=sw_wrap_c200 style="position: absolute; justify-self: center"><div class=wr><div></div><div></div><div></div><div></div><div></div><div></div></div></div></div></div>
        \\<div class=c><div class=p style="margin-left: 0"><div id=sw_minw style="position: absolute; justify-self: center; min-width: 300px"><div class=k></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_pct class=a style="justify-self: end; width: 50%"></div></div></div>
        \\<div class=c><div class=p><div id=sw_bp style="position: absolute; justify-self: end; padding: 0 7px; border-right: 3px solid"><div class=k></div></div></div></div>
        \\<div class=c><div class=p><div id=sw_ar style="position: absolute; justify-self: end; aspect-ratio: 2; height: 10px"></div></div></div>
        \\<div class=c><div class=p><div id=sw_table style="position: absolute; display: table; justify-self: center"><div class=k></div></div></div></div>
        \\<div class=c><div class=p><div id=sm_center_ml class=a style="justify-self: center; margin-left: 20px"></div></div></div>
        \\<div class=c><div class=p><div id=sm_end_mr class=a style="justify-self: end; margin-right: 30px"></div></div></div>
        \\<div class=c><div class=p><div id=sm_end_mauto class=a style="justify-self: end; margin: 0 auto"></div></div></div>
        \\<div class=c><div class=p><div id=sm_end_neg class=a style="justify-self: end; margin-right: -40px"></div></div></div>
        \\<div class=c><div class=p><div id=sm_end_pct class=a style="justify-self: end; margin-right: 10%"></div></div></div>
        \\<div class=c><div class=p dir=rtl><div id=sr_auto class=a></div></div></div>
        \\<div class=c><div class=p dir=rtl><div id=sr_start class=a style="justify-self: start"></div></div></div>
        \\<div class=c><div class=p dir=rtl><div id=sr_end class=a style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p dir=rtl><div id=sr_center class=a style="justify-self: center"></div></div></div>
        \\<div class=c><div class=p dir=rtl><div id=sr_left class=a style="justify-self: left"></div></div></div>
        \\<div class=c><div class=p dir=rtl><div id=sr_right class=a style="justify-self: right"></div></div></div>
        \\<div class=c><div class=p dir=rtl><div id=sr_sstart_ltr class=a dir=ltr style="justify-self: self-start"></div></div></div>
        \\<div class=c><div class=p dir=rtl style="margin-left: 0"><div id=sr_send class=aw style="justify-self: safe end"></div></div></div>
        \\<div class=c><div class=p dir=rtl style="margin-left: 0"><div id=sr_scenter class=aw style="justify-self: safe center"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0 50px 0 0"><div id=src_auto class=a></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0 50px 0 0"><div id=src_end class=a style="justify-self: end"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0 50px 0 0"><div id=src_center class=a style="justify-self: center"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0 50px 0 0"><div id=src_left class=a style="justify-self: left"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0 50px 0 0" dir=ltr><div id=src_ltr_end class=a style="justify-self: end"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0 50px 0 0" dir=ltr><div id=src_ltr_left class=a style="justify-self: left"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0"><div id=src_send class=aw style="justify-self: safe end"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0"><div id=src_scenter class=aw style="justify-self: safe center"></div></div></div>
        \\<div class=c dir=rtl><div class=p style="margin: 0"><div id=src_uend class=aw style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p style="justify-items: center"><div id=si_center class=a></div></div></div>
        \\<div class=c><div class=p style="justify-items: legacy center"><div id=si_lcenter class=a></div></div></div>
        \\<div class=c><div class=p style="justify-items: last baseline"><div id=si_lbase class=a></div></div></div>
        \\<div class=c><div class=p style="justify-items: legacy right"><div id=si_lright class=a></div></div></div>
        \\<div class=c><div class=p style="justify-items: safe end"><div id=si_safe_end class=aw></div></div></div>
        \\<div class=c><div class=p style="justify-items: end"><div id=si_own class=a style="justify-self: start"></div></div></div>
        \\<div class=c><div class=p style="text-align: -webkit-center"><div id=sk_center class=a></div></div></div>
        \\<div class=c><div class=p style="text-align: -webkit-right"><div id=sk_end class=a style="justify-self: end"></div></div></div>
        \\<div class=c style="padding: 0 20px; width: 360px"><div id=sc_end class=a style="justify-self: end"></div></div>
        \\<div class=c style="padding: 0 20px; width: 360px; border-left: 7px solid"><div id=sc_center class=a style="justify-self: center"></div></div>
        \\<div class=c><div class=p><div style="float: left; width: 150px; height: 30px"></div><div id=sf_center class=a style="justify-self: center"></div></div></div>
        \\<div class=c><div class=p><div style="margin-left: 30px; width: 100px; padding-left: 7px"><div id=sn_center class=a style="justify-self: center"></div></div></div></div>
        \\<div class=c><div class=p><div style="width: 300px; overflow: hidden"><div style="width: 150px"><div id=sn_scroll class=a style="justify-self: end"></div></div></div></div></div>
        \\<div class=c><div class=p><table style="border-spacing: 0"><tr><td style="padding: 0 0 0 10px; width: 150px"><div id=sn_td class=a style="justify-self: end"></div></td></tr></table></div></div>
        \\<div class=c><div class=p style="display: flow-root"><div style="float: left; width: 50px; height: 5px"></div><div style="overflow: hidden; height: 12px"><div id=sn_bfc class=a style="justify-self: end"></div></div></div></div>
        \\<div class=c><div class=p><ul style="margin: 0; padding: 0 0 0 20px; list-style: none"><li style="padding-left: 10px"><div id=sn_li class=a style="justify-self: end"></div></li></ul></div></div>
        \\<div class=c><div class=p><span class=ib></span><div id=sl_center class=a style="justify-self: center"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><div id=sl_end class=a style="justify-self: end"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p><div id=sl_first_end class=a style="justify-self: end"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><div id=sl_last_end class=a style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p style="justify-items: center"><span class=ib></span><div id=sl_items class=a></div><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><div id=sl_sstart_rtl class=a dir=rtl style="justify-self: self-start"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><div id=sl_send_ltr class=a style="justify-self: self-end"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><span id=sl_in_end class=a style="justify-self: end"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><span id=sl_in_center class=a style="justify-self: center"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><span id=sl_in_left class=a style="justify-self: left"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><span id=sl_in_right class=a style="justify-self: right"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><span id=sl_in_safe_end class=a style="justify-self: safe end"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><span id=sl_in_stretch style="position: absolute; justify-self: stretch; height: 10px"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p style="justify-items: center"><span class=ib></span><span id=sl_in_items class=a></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><span id=sl_in_wrap_c style="position: absolute; justify-self: center"><span class=wr><span class=k></span></span></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><img id=sl_in_img class=a style="justify-self: end"><span class=ib></span></div></div>
        \\<div class=c><div class=p style="text-align: center"><span class=ib></span><span id=sl_in_ta class=a style="justify-self: end"></span></div></div>
        \\<div class=c><div class=p><span id=sl_alone_end class=a style="justify-self: end"></span></div></div>
        \\<div class=c><div class=p style="text-align: center"><span id=sl_alone_ta class=a style="justify-self: end"></span></div></div>
        \\<div class=c><div class=p><canvas id=sl_alone_cv style="position: absolute; justify-self: center; width: 50px; height: 10px"></canvas></div></div>
        \\<div class=c><div class=p> <div id=sl_space class=a style="justify-self: end"></div> </div></div>
        \\<div class=c><div class=p dir=rtl><span class=ib></span><div id=slr_center class=a style="justify-self: center"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p dir=rtl><span class=ib></span><div id=slr_end class=a style="justify-self: end"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p dir=rtl><span class=ib></span><div id=slr_normal class=a></div><span class=ib></span></div></div>
        \\<div class=c><div class=p dir=rtl><span class=ib></span><span id=slr_in_end class=a style="justify-self: end"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p dir=rtl><span class=ib></span><span id=slr_in_normal class=a></span><span class=ib></span></div></div>
        \\<div class=c><div class=p dir=rtl><span class=ib></span><span id=slr_in_center class=a style="justify-self: center"></span><span class=ib></span></div></div>
        \\<div class=c><div class=p><span class=ib></span><div style="height: 5px"></div><div id=sa_end class=a style="justify-self: end"></div><span class=ib></span></div></div>
        \\<div class=c><div class=p><span><span class=ib></span><div style="height: 5px"></div><div id=sa_bis_end class=a style="justify-self: end"></div><span class=ib></span></span></div></div>
        \\<div class=c><div class=f style="justify-content: flex-end"><div id=sx_flex_end style="position: absolute"><div class=wr><div></div><div></div><div></div><div></div><div></div><div></div></div></div></div></div>
        \\<div class=c><div class=f style="justify-content: center"><div id=sx_flex_center style="position: absolute"><div class=wr><div></div><div></div><div></div><div></div><div></div><div></div></div></div></div></div>
        \\<div class=c><div class=f style="justify-content: flex-start"><div id=sx_flex_start style="position: absolute"><div class=wr><div></div><div></div><div></div><div></div><div></div><div></div></div></div></div></div>
        \\<div class=c><div class=f style="justify-content: safe flex-end; margin-left: 0"><div id=sx_flex_send class=aw></div></div></div>
        \\<div class=c><div class=f style="justify-content: flex-end; margin-left: 0"><div id=sx_flex_own class=aw style="justify-self: safe end"></div></div></div>
        \\<div class=c><div class=f style="margin-left: 0; height: 50px; align-items: safe end"><div id=sx_flex_items class=aw style="height: 80px"></div></div></div>
        \\<div class=c><div class=f style="margin-left: 0; height: 50px; flex-direction: column; justify-content: flex-end"><div id=sx_col_own class=aw style="height: 80px; align-self: safe end"></div></div></div>
        \\<div class=c><div class=f style="margin-left: 0; height: 50px; flex-direction: column; justify-content: flex-end"><div id=sx_col_main class=aw style="height: 80px; justify-self: safe end"></div></div></div>
        \\<div class=c><div class=f style="display: grid; margin-left: 0; justify-items: safe end"><div id=sx_grid_items class=aw></div></div></div>
        \\<div class=c><div class=f style="display: grid; margin-left: 0"><div id=sx_grid_own class=aw style="justify-self: safe end"></div></div></div>
        \\<div class="c v"><div class=p style="margin: 50px 0 0; height: 200px; width: auto; padding: 10px 0; border: 0; border-top: 5px solid; min-height: 0; min-width: 12px"><div id=sv_center style="position: absolute; width: 10px; height: 100px; justify-self: center"></div></div></div>
        \\<div class="c v"><div class=p style="margin: 50px 0 0; height: 200px; width: auto; padding: 10px 0; border: 0; border-top: 5px solid; min-height: 0; min-width: 12px"><div id=sv_end style="position: absolute; width: 10px; height: 100px; justify-self: end"></div></div></div>
        \\<div class="c v"><div class=p style="margin: 50px 0 0; height: 200px; width: auto; padding: 10px 0; border: 0; border-top: 5px solid; min-height: 0; min-width: 12px"><div id=sv_auto style="position: absolute; width: 10px; justify-self: end"><div style="width: 5px; height: 60px"></div></div></div></div>
        \\<div class=c style="height: 300px"><div class=p style="writing-mode: vertical-rl; height: 200px; width: 30px; padding: 10px 0; border: 0; border-top: 5px solid; margin-top: 20px"><div id=sv_orth style="position: absolute; width: 10px; height: 100px; justify-self: end"></div></div></div>
        \\<div class="c v"><div class=p style="writing-mode: horizontal-tb; margin: 50px 0 0 0"><div id=sv_orth2 class=a style="justify-self: end"></div></div></div>
        \\<div class=c><div class=p><div id=sp_fixed class=a style="position: fixed; justify-self: end"></div></div></div>
        \\<div class=c><div class=p><div id=sp_left class=a style="justify-self: end; left: 10px"></div></div></div>
    );
    defer laid.deinit();
    // Down a line, Chrome's baselines and ours differ by the fixed font's
    // metrics: across alone there.
    const Case = struct { []const u8, f64, ?f64, f64, f64 };
    const cases = [_]Case{
        .{ "st_auto", 65, 0, 100, 10 },
        .{ "st_normal", 65, 0, 100, 10 },
        .{ "st_start", 65, 0, 100, 10 },
        .{ "st_end", 165, 0, 100, 10 },
        .{ "st_center", 115, 0, 100, 10 },
        .{ "st_left", 65, 0, 100, 10 },
        .{ "st_right", 165, 0, 100, 10 },
        .{ "st_sstart", 65, 0, 100, 10 },
        .{ "st_send", 165, 0, 100, 10 },
        .{ "st_fend", 165, 0, 100, 10 },
        .{ "st_stretch", 65, 0, 100, 10 },
        .{ "st_base", 65, 0, 100, 10 },
        .{ "st_lbase", 165, 0, 100, 10 },
        .{ "st_anchor", 115, 0, 100, 10 },
        .{ "st_scenter", 115, 0, 100, 10 },
        .{ "st_send_rtl", 65, 0, 100, 10 },
        .{ "st_end_rtl", 165, 0, 100, 10 },
        .{ "so_center", 15, 0, 300, 10 },
        .{ "so_end", -35, 0, 300, 10 },
        .{ "so_send", 0, 0, 300, 10 },
        .{ "so_uend", -35, 0, 300, 10 },
        .{ "so0_center", -35, 0, 300, 10 },
        .{ "so0_scenter", 0, 0, 300, 10 },
        .{ "so0_send", 0, 0, 300, 10 },
        .{ "so0_wide", -285, 0, 500, 10 },
        .{ "so200_end", 115, 0, 300, 10 },
        .{ "so200_center", 165, 0, 300, 10 },
        .{ "so200_scenter", 230, 0, 300, 10 },
        .{ "so200_start", 215, 0, 300, 10 },
        .{ "sw_normal", 65, 0, 60, 5 },
        .{ "sw_center", 135, 0, 60, 5 },
        .{ "sw_end", 205, 0, 60, 5 },
        .{ "sw_stretch", 65, 0, 60, 5 },
        .{ "sw_stretch_e", 65, 0, 0, 10 },
        .{ "sw_wrap_n", 65, 0, 335, 10 },
        .{ "sw_wrap_c", 0, 0, 330, 10 },
        .{ "sw_wrap_e", 0, 0, 265, 10 },
        .{ "sw_wrap_c200", 230, 0, 170, 15 },
        .{ "sw_minw", -35, 0, 300, 5 },
        .{ "sw_pct", 65, 0, 200, 10 },
        .{ "sw_bp", 188, 0, 77, 5 },
        .{ "sw_ar", 245, 0, 20, 10 },
        .{ "sw_table", 135, 0, 60, 5 },
        .{ "sm_center_ml", 125, 0, 100, 10 },
        .{ "sm_end_mr", 135, 0, 100, 10 },
        .{ "sm_end_mauto", 165, 0, 100, 10 },
        .{ "sm_end_neg", 205, 0, 100, 10 },
        .{ "sm_end_pct", 125, 0, 100, 10 },
        .{ "sr_auto", 165, 0, 100, 10 },
        .{ "sr_start", 165, 0, 100, 10 },
        .{ "sr_end", 65, 0, 100, 10 },
        .{ "sr_center", 115, 0, 100, 10 },
        .{ "sr_left", 165, 0, 100, 10 },
        .{ "sr_right", 65, 0, 100, 10 },
        .{ "sr_sstart_ltr", 65, 0, 100, 10 },
        .{ "sr_send", 15, 0, 300, 10 },
        .{ "sr_scenter", 0, 0, 300, 10 },
        .{ "src_auto", 240, 0, 100, 10 },
        .{ "src_end", 140, 0, 100, 10 },
        .{ "src_center", 190, 0, 100, 10 },
        .{ "src_left", 240, 0, 100, 10 },
        .{ "src_ltr_end", 240, 0, 100, 10 },
        .{ "src_ltr_left", 140, 0, 100, 10 },
        .{ "src_send", 100, 0, 300, 10 },
        .{ "src_scenter", 100, 0, 300, 10 },
        .{ "src_uend", 190, 0, 300, 10 },
        .{ "si_center", 115, 0, 100, 10 },
        .{ "si_lcenter", 115, 0, 100, 10 },
        .{ "si_lbase", 165, 0, 100, 10 },
        .{ "si_lright", 165, 0, 100, 10 },
        .{ "si_safe_end", -35, 0, 300, 10 },
        .{ "si_own", 65, 0, 100, 10 },
        .{ "sk_center", 65, 0, 100, 10 },
        .{ "sk_end", 165, 0, 100, 10 },
        .{ "sc_end", 280, 0, 100, 10 },
        .{ "sc_center", 157, 0, 100, 10 },
        .{ "sf_center", 115, 0, 100, 10 },
        .{ "sn_center", 102, 0, 100, 10 },
        .{ "sn_scroll", 115, 0, 100, 10 },
        .{ "sn_td", 125, 0, 100, 10 },
        .{ "sn_bfc", 165, 0, 100, 10 },
        .{ "sn_li", 165, 0, 100, 10 },
        .{ "sl_center", 15, null, 100, 10 },
        .{ "sl_end", -35, null, 100, 10 },
        .{ "sl_first_end", -35, 0, 100, 10 },
        .{ "sl_last_end", -35, null, 100, 10 },
        .{ "sl_items", 65, null, 100, 10 },
        .{ "sl_sstart_rtl", -35, null, 100, 10 },
        .{ "sl_send_ltr", -35, null, 100, 10 },
        .{ "sl_in_end", -15, 0, 100, 10 },
        .{ "sl_in_center", 35, 0, 100, 10 },
        .{ "sl_in_left", 85, 0, 100, 10 },
        .{ "sl_in_right", -15, 0, 100, 10 },
        .{ "sl_in_safe_end", 0, 0, 100, 10 },
        .{ "sl_in_stretch", 85, 0, 0, 10 },
        .{ "sl_in_items", 85, 0, 100, 10 },
        .{ "sl_in_wrap_c", 55, 0, 60, 5 },
        .{ "sl_in_img", -15, 0, 100, 10 },
        .{ "sl_in_ta", 75, 0, 100, 10 },
        .{ "sl_alone_end", 65, 0, 100, 10 },
        .{ "sl_alone_ta", 165, 0, 100, 10 },
        .{ "sl_alone_cv", 140, 0, 50, 10 },
        .{ "sl_space", 165, 0, 100, 10 },
        .{ "slr_center", 215, null, 100, 10 },
        .{ "slr_end", 265, null, 100, 10 },
        .{ "slr_normal", 165, null, 100, 10 },
        .{ "slr_in_end", 245, 0, 100, 10 },
        .{ "slr_in_normal", 145, 0, 100, 10 },
        .{ "slr_in_center", 195, 0, 100, 10 },
        .{ "sa_end", -35, null, 100, 10 },
        .{ "sa_bis_end", -35, null, 100, 10 },
        .{ "sx_flex_end", 0, 0, 265, 10 },
        .{ "sx_flex_center", 0, 0, 330, 10 },
        .{ "sx_flex_start", 65, 0, 335, 10 },
        .{ "sx_flex_send", -85, 0, 300, 10 },
        .{ "sx_flex_own", 0, 0, 300, 10 },
        .{ "sx_flex_items", 15, -30, 300, 80 },
        .{ "sx_col_own", 0, -30, 300, 80 },
        .{ "sx_col_main", 15, 0, 300, 80 },
        .{ "sx_grid_items", -85, 0, 300, 10 },
        .{ "sx_grid_own", 0, 0, 300, 10 },
        .{ "sv_center", 20, 115, 10, 100 },
        .{ "sv_end", 20, 165, 10, 100 },
        .{ "sv_auto", 20, 205, 10, 60 },
        .{ "sv_orth", 70, 135, 10, 100 },
        .{ "sv_orth2", -80, 50, 100, 10 },
        .{ "sp_fixed", 165, 0, 100, 10 },
        .{ "sp_left", 10, 0, 100, 10 },
    };
    var wrong: usize = 0;
    for (cases) |c| laid.expect(c[0], c[1], c[2], c[3], c[4]) catch {
        wrong += 1;
    };
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "align-self of a box positioned absolutely with neither inset down as Chrome 158 puts it at its static position: its own alone - the block's align-items counting for nothing -, its height as its content asks, stretch its start; one met in block layout about the point it is met at; one on a line in its line box, one that was block-level after the line's content - an empty inline box that ends before it too - in a box as high below it; none for one in a block of nothing in the flow, or between blocks; unsafe but where safe, then at its containing block's start; self-start and self-end by its own sides, an orthogonal box's by its direction; down vertical writing modes across; a flex container's and a grid's area as theirs" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px; height: 200px; margin: 0 0 2px; display: flow-root; position: relative } .cv { writing-mode: vertical-rl } .cl { writing-mode: vertical-lr }
        \\.q { margin: 40px 0 0 50px; width: 200px; padding: 10px; border-top: 5px solid } .pre { height: 30px } .post { height: 20px }
        \\.qv { margin: 50px 0 0 0; height: 150px; padding: 10px; border-right: 5px solid } .qv > .pre { width: 30px; height: auto }
        \\.a { position: absolute; width: 100px; height: 20px } .t { height: 300px } .ah { height: auto } .ah > div { height: 15px } .av { position: absolute; width: 20px; height: 100px } .wt { width: 300px }
        \\.ln { font-size: 0; line-height: 0 } .ib { display: inline-block; width: 20px; height: 20px } .il { display: inline-block }
        \\.fx { display: flex; margin: 40px 0 0 50px; width: 200px; height: 60px; padding: 10px; border-top: 5px solid } .gr { display: grid; margin: 40px 0 0 50px; width: 200px; height: 60px; padding: 10px; border-top: 5px solid }</style>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_auto class=a style="align-self: auto"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_normal class=a style="align-self: normal"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_start class=a style="align-self: start"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_end class=a style="align-self: end"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_center class=a style="align-self: center"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_sstart class=a style="align-self: self-start"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_send class=a style="align-self: self-end"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_fstart class=a style="align-self: flex-start"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_fend class=a style="align-self: flex-end"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_base class=a style="align-self: baseline"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_lbase class=a style="align-self: last baseline"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_stretch class=a style="align-self: stretch"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_anchor class=a style="align-self: anchor-center"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_safe_end class=a style="align-self: safe end"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_unsafe_end class=a style="align-self: unsafe end"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_safe_center class=a style="align-self: safe center"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q style="align-items: end"><div class=pre></div><div id=ab_items_end class=a></div></div></div>
        \\<div class="c"><div class=q style="align-items: center"><div class=pre></div><div id=ab_items_center class=a></div></div></div>
        \\<div class="c"><div class=q style="align-items: safe end"><div class=pre></div><div id=ab_items_safe_end class="a t"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_end class="a t" style="align-self: end"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_center class="a t" style="align-self: center"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_safe_end class="a t" style="align-self: safe end"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_safe_center class="a t" style="align-self: safe center"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_unsafe_center class="a t" style="align-self: unsafe center"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_start class="a t" style="align-self: start"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_send class="a t" style="align-self: self-end"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_h_stretch class="a ah" style="align-self: stretch"><div></div></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_h_normal class="a ah" style="align-self: normal"><div></div></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_h_end class="a ah" style="align-self: end"><div></div></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_h_center class="a ah" style="align-self: center"><div></div></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_h0_stretch class="a" style="height: auto; align-self: stretch"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_m_end class=a style="align-self: end; margin: 5px 0 7px"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_m_center class=a style="align-self: center; margin: 5px 0 7px"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_mauto_end class=a style="align-self: end; margin: auto 0 7px"></div></div></div>
        \\<div class="c"><div class=q><div id=ab_top_end class=a style="align-self: end"></div><div class=pre></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_pct_end class=a style="align-self: end; height: 10%"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_maxh_stretch class="a ah" style="align-self: stretch; max-height: 5px"><div></div></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_left_end class=a style="align-self: end; left: 0"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_top_set class=a style="align-self: end; top: 0"></div></div></div>
        \\<div class="c"><div class=q dir=rtl><div class=pre></div><div id=ab_rtl_end class=a style="align-self: end"></div></div></div>
        \\<div class="c"><div class=q dir=rtl><div class=pre></div><div id=ab_rtl_sstart class=a style="align-self: self-start"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_orth_sstart class=a style="writing-mode: vertical-rl; align-self: self-start"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_orth_send class=a style="writing-mode: vertical-rl; align-self: self-end"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_orth_end class=a style="writing-mode: vertical-rl; align-self: end"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_orth_rtl_sstart class=a style="writing-mode: vertical-rl; direction: rtl; align-self: self-start"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_vlr_send class=a style="writing-mode: vertical-lr; direction: rtl; align-self: self-end"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div><div id=ab_deep_end class=a style="align-self: end"></div></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div style="align-items: center"><div id=ab_anon_items class=a></div></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_auto class="a il" style="align-self: auto"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_start class="a il" style="align-self: start"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_end class="a il" style="align-self: end"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_center class="a il" style="align-self: center"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_stretch class="a il" style="align-self: stretch"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_send class="a il" style="align-self: self-end"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_sstart class="a il" style="align-self: self-start"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_base class="a il" style="align-self: baseline"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_lbase class="a il" style="align-self: last baseline"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln" style="align-items: end"><div class=pre></div><span class=ib></span><div id=al_items_end class="a il"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_tall_end class="a il t" style="align-self: end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_tall_safe_end class="a il t" style="align-self: safe end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_h_stretch class="a il ah" style="align-self: stretch"><div></div></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_b_end class=a style="align-self: end"></div><span class=ib></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_b_center class=a style="align-self: center"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_b_last_end class=a style="align-self: end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span></span><div id=al_alone_end class="a il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><br><div id=al_br_end class="a il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class="q ln" dir=rtl><div class=pre></div><span class=ib></span><div id=al_rtl_end class="a il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class=q style="font-size: 20px; line-height: 30px"><div class=pre></div><span class=ib></span><div id=al_text_end class="a il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_auto class=a style="align-self: auto"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_end class=a style="align-self: end"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_center class=a style="align-self: center"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_stretch class=a style="align-self: stretch"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_sstart class=a style="align-self: self-start"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_send class=a style="align-self: self-end"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_base class=a style="align-self: baseline"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_lbase class=a style="align-self: last baseline"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_fend class=a style="align-self: flex-end"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_h_stretch class="a ah" style="align-self: stretch"><div></div></div></div></div>
        \\<div class="c"><div class=fx><div id=af_h_normal class="a ah"><div></div></div></div></div>
        \\<div class="c"><div class=fx><div id=af_h_end class="a ah" style="align-self: end"><div></div></div></div></div>
        \\<div class="c"><div class=fx style="align-items: end"><div id=af_items_end class=a></div></div></div>
        \\<div class="c"><div class=fx><div id=af_tall_end class="a" style="height: 100px; align-self: end"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_tall_safe_end class="a" style="height: 100px; align-self: safe end"></div></div></div>
        \\<div class="c"><div class=fx><div id=af_tall_safe_center class="a" style="height: 100px; align-self: safe center"></div></div></div>
        \\<div class="c"><div class=fx style="flex-wrap: wrap-reverse"><div id=af_wr_start class=a style="align-self: start"></div></div></div>
        \\<div class="c"><div class=fx style="flex-wrap: wrap-reverse"><div id=af_wr_fstart class=a style="align-self: flex-start"></div></div></div>
        \\<div class="c"><div class=fx style="flex-direction: column; justify-content: center"><div id=af_col_center class=a style="align-self: end"></div></div></div>
        \\<div class="c"><div class=fx style="flex-direction: column"><div id=af_col_h class="a ah" style="align-self: end"><div></div></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_auto class=a style="align-self: auto"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_end class=a style="align-self: end"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_center class=a style="align-self: center"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_stretch class=a style="align-self: stretch"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_sstart class=a style="align-self: self-start"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_send class=a style="align-self: self-end"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_base class=a style="align-self: baseline"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_lbase class=a style="align-self: last baseline"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_normal class=a style="align-self: normal"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_h_stretch class="a ah" style="align-self: stretch"><div></div></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_h_normal class="a ah"><div></div></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_h_end class="a ah" style="align-self: end"><div></div></div></div></div>
        \\<div class="c"><div class=gr style="align-items: end"><div id=ag_items_end class=a></div></div></div>
        \\<div class="c"><div class=gr style="align-items: stretch"><div id=ag_items_stretch class="a ah"><div></div></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_tall_end class="a" style="height: 100px; align-self: end"></div></div></div>
        \\<div class="c"><div class=gr><div id=ag_tall_safe_end class="a" style="height: 100px; align-self: safe end"></div></div></div>
        \\<div class="c"><div class=gr style="align-content: end; grid-template-rows: 20px"><div id=ag_content_end class=a style="align-self: end"></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_auto class=av style="align-self: auto"></div><div class=pre></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_start class=av style="align-self: start"></div><div class=pre></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_end class=av style="align-self: end"></div><div class=pre></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_center class=av style="align-self: center"></div><div class=pre></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_sstart class=av style="align-self: self-start"></div><div class=pre></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_send class=av style="align-self: self-end"></div><div class=pre></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_safe_end class=av style="align-self: safe end"></div><div class=pre></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_tall_end class="av wt" style="align-self: end"></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_tall_safe_end class="av wt" style="align-self: safe end"></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_h_stretch class="av" style="width: auto; align-self: stretch"><div style="width: 15px"></div></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_orth_send class="av" style="writing-mode: horizontal-tb; align-self: self-end"></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_orth_sstart class="av" style="writing-mode: horizontal-tb; align-self: self-start"></div></div></div>
        \\<div class="c cl"><div class=qv><div class=pre></div><div id=avl_end class=av style="align-self: end"></div></div></div>
        \\<div class="c cl"><div class=qv><div class=pre></div><div id=avl_center class=av style="align-self: center"></div></div></div>
        \\<div class="c cv"><div class="qv ln"><div class=pre></div><span class=ib></span><div id=avn_end class="av il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_tall_safe_start class="a t" style="align-self: safe start"></div></div></div>
        \\<div class="c"><div class=q><div class=pre style="height: 105px"></div><div id=ab_low_safe_center class="a" style="height: 120px; align-self: safe center"></div></div></div>
        \\<div class="c"><div class=q><div class=pre style="height: 105px"></div><div id=ab_low_center class="a" style="height: 120px; align-self: center"></div></div></div>
        \\<div class="c"><div class=q><div class=pre style="height: 105px"></div><div id=ab_low_safe_send class="a" style="height: 170px; align-self: safe self-end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_b_start class=a></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib></span><div id=al_b_safe_end class="a t" style="align-self: safe end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span></span><div id=al_alone_center class="a il" style="align-self: center"></div></div></div>
        \\<div class="c"><div class=q style="font-size: 20px; line-height: 30px"><div class=pre></div><span></span><div id=al_alone_text class="a il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class=q style="font-size: 20px; line-height: 30px"><div class=pre></div><div id=al_only_end class="a il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class=q style="font-size: 20px; line-height: 30px"><div class=pre></div>  <div id=al_only_b_end class="a" style="align-self: end"></div>  </div></div>
        \\<div class="c"><div class=fx style="flex-wrap: wrap-reverse"><div id=af_wr_end class=a style="align-self: end"></div></div></div>
        \\<div class="c"><div class=fx style="flex-wrap: wrap-reverse"><div id=af_wr_auto class=a></div></div></div>
        \\<div class="c"><div class=fx style="flex-wrap: wrap-reverse; align-items: center"><div id=af_wr_center class=a></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_tall_center class="av wt" style="align-self: center"></div></div></div>
        \\<div class="c cv"><div class=qv><div class=pre></div><div id=av_tall_safe_center class="av wt" style="align-self: safe center"></div></div></div>
        \\<div class="c cv"><div class="qv ln"><div class=pre></div><span class=ib style="width: 40px"></span><div id=avn_end2 class="av il" style="align-self: end"></div></div></div>
        \\<div class="c cv"><div class="qv ln"><div class=pre></div><span class=ib style="width: 40px"></span><div id=avn_center class="av il" style="align-self: center"></div></div></div>
        \\<div class="c"><div class="c" style="height: auto"><div class=q><div class=pre></div><div id=ab_cbauto_end class=a style="align-self: end"></div></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib style="height: 40px"></span><div id=al_b40_start class=a></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib style="height: 40px"></span><div id=al_b40_end class=a style="align-self: end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib style="height: 40px"></span><div id=al_b40_center class=a style="align-self: center"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib style="height: 40px"></span><div id=al_b40_tall_safe class="a t" style="align-self: safe end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib style="height: 40px"></span><div id=al_b40_tall_end class="a t" style="align-self: end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib style="height: 40px"></span><br><span class=ib></span><div id=al_l2_end class="a il" style="align-self: end"></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span class=ib style="height: 40px"></span><div id=al_bmid_end class=a style="align-self: end"></div><span class=ib style="height: 10px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><div id=al_bfirst_end class=a style="align-self: end"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><div id=al_bfirst_center class=a style="align-self: center"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><div id=al_bfirst_start class=a></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span></span><div id=al_bempty_end class=a style="align-self: end"></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_il_between_end class="a il" style="align-self: end"></div><div class=post></div></div></div>
        \\<div class="c"><div class=q><div class=pre></div><div id=ab_il_between_center class="a il" style="align-self: center; justify-self: end"></div><div class=post></div></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span></span><div id=al_bempty_start class=a></div><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span><div id=al_bopen_start class=a style="align-self: end"></div></span><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><span><span></span><div id=al_bnest_end class=a style="align-self: end"></div></span><span class=ib style="height: 40px"></span></div></div>
        \\<div class="c"><div class=q style="font-size: 20px; line-height: 30px"><div class=pre></div><span></span><div id=al_bempty_text class=a></div>x</div></div>
        \\<div class="c"><div class=q style="font-size: 20px; line-height: 30px"><div class=pre></div><div id=al_bfirst_text class=a></div>x</div></div>
        \\<div class="c"><div class="q ln"><div class=pre></div><br><div id=al_bbr_end class=a style="align-self: end"></div><span class=ib style="height: 40px"></span></div></div>
    );
    defer laid.deinit();
    const Case = struct { []const u8, f64, f64, f64, f64 };
    const cases = [_]Case{
        .{ "ab_auto", 60, 85, 100, 20 },
        .{ "ab_normal", 60, 85, 100, 20 },
        .{ "ab_start", 60, 85, 100, 20 },
        .{ "ab_end", 60, 65, 100, 20 },
        .{ "ab_center", 60, 75, 100, 20 },
        .{ "ab_sstart", 60, 85, 100, 20 },
        .{ "ab_send", 60, 65, 100, 20 },
        .{ "ab_fstart", 60, 85, 100, 20 },
        .{ "ab_fend", 60, 65, 100, 20 },
        .{ "ab_base", 60, 85, 100, 20 },
        .{ "ab_lbase", 60, 65, 100, 20 },
        .{ "ab_stretch", 60, 85, 100, 20 },
        .{ "ab_anchor", 60, 75, 100, 20 },
        .{ "ab_safe_end", 60, 65, 100, 20 },
        .{ "ab_unsafe_end", 60, 65, 100, 20 },
        .{ "ab_safe_center", 60, 75, 100, 20 },
        .{ "ab_items_end", 60, 85, 100, 20 },
        .{ "ab_items_center", 60, 85, 100, 20 },
        .{ "ab_items_safe_end", 60, 85, 100, 300 },
        .{ "ab_tall_end", 60, -215, 100, 300 },
        .{ "ab_tall_center", 60, -65, 100, 300 },
        .{ "ab_tall_safe_end", 60, 0, 100, 300 },
        .{ "ab_tall_safe_center", 60, 0, 100, 300 },
        .{ "ab_tall_unsafe_center", 60, -65, 100, 300 },
        .{ "ab_tall_start", 60, 85, 100, 300 },
        .{ "ab_tall_send", 60, -215, 100, 300 },
        .{ "ab_h_stretch", 60, 85, 100, 15 },
        .{ "ab_h_normal", 60, 85, 100, 15 },
        .{ "ab_h_end", 60, 70, 100, 15 },
        .{ "ab_h_center", 60, 77.5, 100, 15 },
        .{ "ab_h0_stretch", 60, 85, 100, 0 },
        .{ "ab_m_end", 60, 58, 100, 20 },
        .{ "ab_m_center", 60, 74, 100, 20 },
        .{ "ab_mauto_end", 60, 58, 100, 20 },
        .{ "ab_top_end", 60, 35, 100, 20 },
        .{ "ab_pct_end", 60, 65, 100, 20 },
        .{ "ab_maxh_stretch", 60, 85, 100, 5 },
        .{ "ab_left_end", 0, 65, 100, 20 },
        .{ "ab_top_set", 60, 0, 100, 20 },
        .{ "ab_rtl_end", 160, 65, 100, 20 },
        .{ "ab_rtl_sstart", 160, 85, 100, 20 },
        .{ "ab_orth_sstart", 60, 85, 100, 20 },
        .{ "ab_orth_send", 60, 65, 100, 20 },
        .{ "ab_orth_end", 60, 65, 100, 20 },
        .{ "ab_orth_rtl_sstart", 60, 65, 100, 20 },
        .{ "ab_vlr_send", 60, 85, 100, 20 },
        .{ "ab_deep_end", 60, 65, 100, 20 },
        .{ "ab_anon_items", 60, 85, 100, 20 },
        .{ "al_auto", 80, 85, 100, 20 },
        .{ "al_start", 80, 85, 100, 20 },
        .{ "al_end", 80, 105, 100, 20 },
        .{ "al_center", 80, 95, 100, 20 },
        .{ "al_stretch", 80, 85, 100, 20 },
        .{ "al_send", 80, 105, 100, 20 },
        .{ "al_sstart", 80, 85, 100, 20 },
        .{ "al_base", 80, 85, 100, 20 },
        .{ "al_lbase", 80, 105, 100, 20 },
        .{ "al_items_end", 80, 85, 100, 20 },
        .{ "al_tall_end", 80, -195, 100, 300 },
        .{ "al_tall_safe_end", 80, 0, 100, 300 },
        .{ "al_h_stretch", 80, 85, 100, 15 },
        .{ "al_b_end", 60, 105, 100, 20 },
        .{ "al_b_center", 60, 105, 100, 20 },
        .{ "al_b_last_end", 60, 105, 100, 20 },
        .{ "al_alone_end", 60, 65, 100, 20 },
        .{ "al_br_end", 60, 85, 100, 20 },
        .{ "al_text_end", 80, 95, 100, 20 },
        .{ "af_auto", 60, 55, 100, 20 },
        .{ "af_end", 60, 95, 100, 20 },
        .{ "af_center", 60, 75, 100, 20 },
        .{ "af_stretch", 60, 55, 100, 20 },
        .{ "af_sstart", 60, 55, 100, 20 },
        .{ "af_send", 60, 95, 100, 20 },
        .{ "af_base", 60, 55, 100, 20 },
        .{ "af_lbase", 60, 95, 100, 20 },
        .{ "af_fend", 60, 95, 100, 20 },
        .{ "af_h_stretch", 60, 55, 100, 15 },
        .{ "af_h_normal", 60, 55, 100, 15 },
        .{ "af_h_end", 60, 100, 100, 15 },
        .{ "af_items_end", 60, 95, 100, 20 },
        .{ "af_tall_end", 60, 15, 100, 100 },
        .{ "af_tall_safe_end", 60, 15, 100, 100 },
        .{ "af_tall_safe_center", 60, 35, 100, 100 },
        .{ "af_wr_start", 60, 55, 100, 20 },
        .{ "af_wr_fstart", 60, 95, 100, 20 },
        .{ "af_col_center", 160, 75, 100, 20 },
        .{ "af_col_h", 160, 55, 100, 15 },
        .{ "ag_auto", 60, 55, 100, 20 },
        .{ "ag_end", 60, 95, 100, 20 },
        .{ "ag_center", 60, 75, 100, 20 },
        .{ "ag_stretch", 60, 55, 100, 20 },
        .{ "ag_sstart", 60, 55, 100, 20 },
        .{ "ag_send", 60, 95, 100, 20 },
        .{ "ag_base", 60, 55, 100, 20 },
        .{ "ag_lbase", 60, 95, 100, 20 },
        .{ "ag_normal", 60, 55, 100, 20 },
        .{ "ag_h_stretch", 60, 55, 100, 15 },
        .{ "ag_h_normal", 60, 55, 100, 15 },
        .{ "ag_h_end", 60, 100, 100, 15 },
        .{ "ag_items_end", 60, 95, 100, 20 },
        .{ "ag_items_stretch", 60, 55, 100, 15 },
        .{ "ag_tall_end", 60, 15, 100, 100 },
        .{ "ag_tall_safe_end", 60, 15, 100, 100 },
        .{ "ag_content_end", 60, 95, 100, 20 },
        .{ "av_auto", 335, 60, 20, 100 },
        .{ "av_start", 335, 60, 20, 100 },
        .{ "av_end", 355, 60, 20, 100 },
        .{ "av_center", 345, 60, 20, 100 },
        .{ "av_sstart", 335, 60, 20, 100 },
        .{ "av_send", 355, 60, 20, 100 },
        .{ "av_safe_end", 355, 60, 20, 100 },
        .{ "av_tall_end", 355, 60, 300, 100 },
        .{ "av_tall_safe_end", 100, 60, 300, 100 },
        .{ "av_h_stretch", 340, 60, 15, 100 },
        .{ "av_orth_send", 335, 60, 20, 100 },
        .{ "av_orth_sstart", 355, 60, 20, 100 },
        .{ "avl_end", 20, 60, 20, 100 },
        .{ "avl_center", 30, 60, 20, 100 },
        .{ "avn_end", 335, 80, 20, 100 },
        .{ "ab_tall_safe_start", 60, 85, 100, 300 },
        .{ "ab_low_safe_center", 60, 120, 100, 120 },
        .{ "ab_low_center", 60, 100, 100, 120 },
        .{ "ab_low_safe_send", 60, 0, 100, 170 },
        .{ "al_b_start", 60, 105, 100, 20 },
        .{ "al_b_safe_end", 60, 0, 100, 300 },
        .{ "al_alone_center", 60, 75, 100, 20 },
        .{ "al_alone_text", 60, 65, 100, 20 },
        .{ "al_only_end", 60, 85, 100, 20 },
        .{ "al_only_b_end", 60, 65, 100, 20 },
        .{ "af_wr_end", 60, 95, 100, 20 },
        .{ "af_wr_auto", 60, 95, 100, 20 },
        .{ "af_wr_center", 60, 75, 100, 20 },
        .{ "av_tall_center", 205, 60, 300, 100 },
        .{ "av_tall_safe_center", 100, 60, 300, 100 },
        .{ "avn_end2", 315, 80, 20, 100 },
        .{ "avn_center", 325, 80, 20, 100 },
        .{ "ab_cbauto_end", 60, 65, 100, 20 },
        .{ "al_b40_start", 60, 125, 100, 20 },
        .{ "al_b40_end", 60, 145, 100, 20 },
        .{ "al_b40_center", 60, 135, 100, 20 },
        .{ "al_b40_tall_safe", 60, 0, 100, 300 },
        .{ "al_b40_tall_end", 60, -135, 100, 300 },
        .{ "al_l2_end", 80, 125, 100, 20 },
        .{ "al_bmid_end", 60, 145, 100, 20 },
        .{ "al_bfirst_end", 60, 105, 100, 20 },
        .{ "al_bfirst_center", 60, 95, 100, 20 },
        .{ "al_bfirst_start", 60, 85, 100, 20 },
        .{ "al_bempty_end", 60, 145, 100, 20 },
        .{ "ab_il_between_end", 60, 85, 100, 20 },
        .{ "ab_il_between_center", 60, 85, 100, 20 },
        .{ "al_bempty_start", 60, 125, 100, 20 },
        .{ "al_bopen_start", 60, 105, 100, 20 },
        .{ "al_bnest_end", 60, 145, 100, 20 },
        .{ "al_bempty_text", 60, 115, 100, 20 },
        .{ "al_bfirst_text", 60, 85, 100, 20 },
        .{ "al_bbr_end", 60, 105, 100, 20 },
    };
    var wrong: usize = 0;
    for (cases) |c| laid.expect(c[0], c[1], c[2], c[3], c[4]) catch {
        wrong += 1;
    };
    try testing.expectEqual(@as(usize, 0), wrong);
}
