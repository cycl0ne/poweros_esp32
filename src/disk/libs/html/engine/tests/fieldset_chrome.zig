// SPDX-License-Identifier: MIT
//! Fieldsets laid out as Chrome 158 lays them out (html.library 1.55):
//! every fieldset a formatting context of its own, with a rendered
//! legend or without, its `display` mapped as Chrome maps it; flex and
//! grid fieldsets, whose rendered legend is no item, the anonymous box
//! below it the container; scrolling fieldsets, whose anonymous box
//! below the legend scrolls - its scroll bars, its scroll sizes -; and
//! fieldsets and other formatting contexts of their own broken across
//! columns, their legends whole. Each element's `getBoundingClientRect`
//! in Chrome, with classic scroll bars 15 pixels thick, in pixels across
//! from the left of its `.w` wrapper and down from its top - as the
//! element is scrolled, at the start -, and the scroll sizes of the
//! scrollers. A box broken across columns, whose rectangle in Chrome
//! joins its pieces, is not among them; its content is.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

test "fieldsets laid out as Chrome 158 lays them out: each a formatting context of its own - beside floats, its margins not through it, its floats in it, clearing none outside -, its display mapped - inline-level to an inline block, a table, a part of one, a list item, ruby to a block formatting context, contents to its children -, and its inline margins kept where it scrolls at its least width" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .w { position: relative; width: 400px; display: flow-root; margin: 0 0 4px } .i { width: 40px; height: 30px } .l { font-size: 0 } .s { display: inline-block; width: 10px; height: 10px } .t { display: inline-block; width: 20px; height: 20px }</style>
        \\<div class=w><div id=bfcfl_x style="float: left; width: 100px; height: 50px"></div><fieldset id=bfcfl_f style="border: 2px solid; padding: 0; margin: 0"><div id=bfcfl_i class=i></div></fieldset></div>
        \\<div class=w><div id=bfcfr_x style="float: right; width: 100px; height: 50px"></div><fieldset id=bfcfr_f style="border: 2px solid; padding: 0; margin: 0 10px"><legend id=bfcfr_g style="height: 20px; padding: 0; width: 50px"></legend><div id=bfcfr_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=bfcm_f style="border: 0; padding: 0; margin: 0"><div id=bfcm_i class=i style="margin-top: 20px; margin-bottom: 15px"></div></fieldset><div id=bfcm_after class=i></div></div>
        \\<div class=w><div id=bfcm2_before class=i style="margin-bottom: 10px"></div><fieldset id=bfcm2_f style="border: 0; padding: 0; margin: 5px 0 0"><div id=bfcm2_i class=i style="margin-top: 20px"></div></fieldset></div>
        \\<div class=w><fieldset id=bfcin_f style="border: 2px solid; padding: 0; margin: 0"><div id=bfcin_i class=i style="float: left; height: 60px"></div></fieldset><div id=bfcin_after class=i></div></div>
        \\<div class=w><fieldset id=bfcclr_f style="border: 2px solid; padding: 0; margin: 0"><div id=bfcclr_x class=i style="float: left; height: 60px"></div><div id=bfcclr_i class=i style="clear: left"></div></fieldset></div>
        \\<div class=w><div id=bfcout_x style="float: left; width: 100px; height: 50px"></div><fieldset id=bfcout_f style="border: 0; padding: 0; margin: 0; width: 350px"><div id=bfcout_i class=i style="clear: left"></div></fieldset></div>
        \\<div class=w><div class=l><span id=din_s class=s></span><fieldset id=din_f style="display: inline; border: 2px solid; padding: 0; margin: 0"><legend id=din_g style="height: 20px; padding: 0; width: 50px"></legend><span id=din_t class=t></span></fieldset><span id=din_u class=s></span></div></div>
        \\<div class=w><div class=l><span id=dit_s class=s></span><fieldset id=dit_f style="display: inline-table; border: 2px solid; padding: 0; margin: 0"><span id=dit_t class=t></span></fieldset><span id=dit_u class=s></span></div></div>
        \\<div class=w><div class=l><span id=dru_s class=s></span><fieldset id=dru_f style="display: ruby; border: 2px solid; padding: 0; margin: 0"><span id=dru_t class=t></span></fieldset><span id=dru_u class=s></span></div></div>
        \\<div class=w><fieldset id=dt_f style="display: table; border: 2px solid; padding: 0; margin: 0"><span id=dt_t class=t></span></fieldset><div id=dt_after class=i></div></div>
        \\<div class=w><fieldset id=dtw_f style="display: table; border: 2px solid; padding: 0; margin: 0; width: 100px"><legend id=dtw_g style="height: 20px; padding: 0; width: 50px"></legend><div id=dtw_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=dtc_f style="display: table-cell; border: 2px solid; padding: 0; margin: 0 5px"><span id=dtc_t class=t></span></fieldset><span id=dtc_u class=s></span></div>
        \\<div class=w><fieldset id=dtr_f style="display: table-row; border: 2px solid; padding: 3px; margin: 0"><span id=dtr_t class=t></span></fieldset></div>
        \\<div class=w><fieldset id=dtg_f style="display: table-row-group; border: 2px solid; padding: 3px; margin: 0"><span id=dtg_t class=t></span></fieldset></div>
        \\<div class=w><fieldset id=dcap_f style="display: table-caption; border: 2px solid; padding: 0; margin: 0"><span id=dcap_t class=t></span></fieldset></div>
        \\<div class=w><fieldset id=dli_f style="display: list-item; list-style-position: inside; border: 2px solid; padding: 0; margin: 0 40px"><legend id=dli_g style="height: 20px; padding: 0; width: 50px"></legend><span id=dli_t class=t></span></fieldset></div>
        \\<div class=w><fieldset id=dfr_f style="display: flow-root; border: 2px solid; padding: 0; margin: 0"><span id=dfr_t class=t></span></fieldset></div>
        \\<div class=w><fieldset id=dc_f style="display: contents; border: 2px solid; padding: 0; margin: 0"><legend id=dc_g style="height: 20px; padding: 0; width: 50px"></legend><div id=dc_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=mm_f style="border: 2px solid; margin: 10px; padding: 0; width: 200px; overflow: auto; max-height: 30px"><div class=i></div><div class=i></div></fieldset><fieldset id=mm2_f style="border: 2px solid; margin: 10px; padding: 0; width: 200px; overflow: auto; max-height: 30px"><div class=i style="height: 10px"></div></fieldset><div id=mm3_d style="border: 2px solid; margin: 10px 20px; padding: 0; width: 100px; overflow: auto; height: 30px; min-width: min-content"><div class=i></div></div></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 800);
    const cases = [_]Case{
        .{ "bfcfl_x", 0, 0, 100, 50 },
        .{ "bfcfl_f", 100, 0, 300, 34 },
        .{ "bfcfl_i", 102, 2, 40, 30 },
        .{ "bfcfr_x", 300, 0, 100, 50 },
        .{ "bfcfr_f", 10, 0, 290, 52 },
        .{ "bfcfr_g", 12, 0, 50, 20 },
        .{ "bfcfr_i", 12, 20, 40, 30 },
        .{ "bfcm_f", 0, 0, 400, 65 },
        .{ "bfcm_i", 0, 20, 40, 30 },
        .{ "bfcm_after", 0, 65, 40, 30 },
        .{ "bfcm2_before", 0, 0, 40, 30 },
        .{ "bfcm2_f", 0, 40, 400, 50 },
        .{ "bfcm2_i", 0, 60, 40, 30 },
        .{ "bfcin_f", 0, 0, 400, 64 },
        .{ "bfcin_i", 2, 2, 40, 60 },
        .{ "bfcin_after", 0, 64, 40, 30 },
        .{ "bfcclr_f", 0, 0, 400, 94 },
        .{ "bfcclr_x", 2, 2, 40, 60 },
        .{ "bfcclr_i", 2, 62, 40, 30 },
        .{ "bfcout_x", 0, 0, 100, 50 },
        .{ "bfcout_f", 0, 50, 350, 30 },
        .{ "bfcout_i", 0, 50, 40, 30 },
        .{ "din_s", 0, 30, 10, 10 },
        .{ "din_f", 10, 0, 54, 42 },
        .{ "din_g", 12, 0, 50, 20 },
        .{ "din_t", 12, 20, 20, 20 },
        .{ "din_u", 64, 30, 10, 10 },
        .{ "dit_s", 0, 12, 10, 10 },
        .{ "dit_f", 10, 0, 24, 24 },
        .{ "dit_t", 12, 2, 20, 20 },
        .{ "dit_u", 34, 12, 10, 10 },
        .{ "dru_s", 0, 12, 10, 10 },
        .{ "dru_f", 10, 0, 24, 24 },
        .{ "dru_t", 12, 2, 20, 20 },
        .{ "dru_u", 34, 12, 10, 10 },
        .{ "dt_f", 0, 0, 400, 26 },
        .{ "dt_t", 2, 2, 20, 20 },
        .{ "dt_after", 0, 26, 40, 30 },
        .{ "dtw_f", 0, 0, 104, 52 },
        .{ "dtw_g", 2, 0, 50, 20 },
        .{ "dtw_i", 2, 20, 40, 30 },
        .{ "dtc_f", 5, 0, 390, 26 },
        .{ "dtc_t", 7, 2, 20, 20 },
        .{ "dtc_u", 0, 26, 10, 10 },
        .{ "dtr_f", 0, 0, 400, 32 },
        .{ "dtr_t", 5, 5, 20, 20 },
        .{ "dtg_f", 0, 0, 400, 32 },
        .{ "dtg_t", 5, 5, 20, 20 },
        .{ "dcap_f", 0, 0, 400, 26 },
        .{ "dcap_t", 2, 2, 20, 20 },
        .{ "dli_f", 40, 0, 320, 44 },
        .{ "dli_g", 42, 0, 50, 20 },
        .{ "dli_t", 42, 20, 20, 20 },
        .{ "dfr_f", 0, 0, 400, 26 },
        .{ "dfr_t", 2, 2, 20, 20 },
        .{ "dc_g", 0, 0, 50, 20 },
        .{ "dc_i", 0, 20, 40, 30 },
        .{ "mm_f", 10, 10, 204, 34 },
        .{ "mm2_f", 10, 54, 204, 14 },
        .{ "mm3_d", 20, 78, 104, 34 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(page, doc, &cases));
}

test "flex and grid fieldsets laid out as Chrome 158 lays them out: the rendered legend no item, the anonymous box below it the container, its heights and its least and greatest sizes less the legend's, inline ones as wide as the legend at least" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .w { position: relative; width: 400px; display: flow-root; margin: 0 0 4px } .i { width: 40px; height: 30px } .l { font-size: 0 } .s { display: inline-block; width: 10px; height: 10px } .t { display: inline-block; width: 20px; height: 20px }</style>
        \\<div class=w><fieldset id=fx_f style="display: flex; border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=fx_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fx_i class=i></div><div id=fx_j class=i style="height: 40px"></div></fieldset></div>
        \\<div class=w><fieldset id=fxc_f style="display: flex; flex-direction: column; align-items: center; justify-content: flex-end; border: 2px solid; padding: 3px; margin: 0; width: 300px; height: 150px"><legend id=fxc_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fxc_i class=i></div><div id=fxc_j class=i></div></fieldset></div>
        \\<div class=w><fieldset id=fxs_f style="display: flex; border: 2px solid; padding: 0; margin: 0; width: 300px; height: 100px"><legend id=fxs_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fxs_i style="width: 40px"></div><div id=fxs_j class=i style="align-self: flex-end"></div></fieldset></div>
        \\<div class=w><fieldset id=fxo_f style="display: flex; border: 2px solid; padding: 0; margin: 0; width: 300px"><div id=fxo_i class=i></div><legend id=fxo_g style="height: 20px; padding: 0; width: 50px; order: -1"></legend><div id=fxo_j class=i style="order: -2"></div></fieldset></div>
        \\<div class=w><fieldset id=fxw_f style="display: flex; flex-wrap: wrap; border: 2px solid; padding: 0; margin: 0; width: 100px"><legend id=fxw_g style="height: 20px; padding: 0; width: 80px"></legend><div id=fxw_i class=i></div><div id=fxw_j class=i></div><div id=fxw_k class=i></div></fieldset></div>
        \\<div class=w><fieldset id=gr_f style="display: grid; grid-template-columns: 100px 100px; gap: 5px; border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=gr_g style="height: 20px; padding: 0; width: 50px"></legend><div id=gr_i class=i></div><div id=gr_j class=i></div><div id=gr_k class=i></div></fieldset></div>
        \\<div class=w><fieldset id=grh_f style="display: grid; grid-template-rows: 1fr 1fr; border: 2px solid; padding: 0; margin: 0; width: 300px; height: 120px"><legend id=grh_g style="height: 20px; padding: 0; width: 50px"></legend><div id=grh_i></div><div id=grh_j></div></fieldset></div>
        \\<div class=w><fieldset id=gri_f style="display: inline-grid; grid-template-columns: 100px 100px; border: 2px solid; padding: 0; margin: 0"><legend id=gri_g style="height: 20px; padding: 0; width: 50px"></legend><div id=gri_i class=i></div><div id=gri_j class=i></div></fieldset></div>
        \\<div class=w><fieldset id=fxi_f style="display: inline-flex; border: 2px solid; padding: 0; margin: 0"><legend id=fxi_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fxi_i class=i></div><div id=fxi_j class=i></div></fieldset></div>
        \\<div class=w><fieldset id=fxiw_f style="display: inline-flex; border: 2px solid; padding: 0; margin: 0"><legend id=fxiw_g style="height: 20px; padding: 0; width: 150px"></legend><div id=fxiw_i class=i></div></fieldset></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 800);
    const cases = [_]Case{
        .{ "fx_f", 0, 0, 304, 62 },
        .{ "fx_g", 2, 0, 50, 20 },
        .{ "fx_i", 2, 20, 40, 30 },
        .{ "fx_j", 42, 20, 40, 40 },
        .{ "fxc_f", 0, 0, 310, 160 },
        .{ "fxc_g", 5, 0, 50, 20 },
        .{ "fxc_i", 135, 95, 40, 30 },
        .{ "fxc_j", 135, 125, 40, 30 },
        .{ "fxs_f", 0, 0, 304, 104 },
        .{ "fxs_g", 2, 0, 50, 20 },
        .{ "fxs_i", 2, 20, 40, 82 },
        .{ "fxs_j", 42, 72, 40, 30 },
        .{ "fxo_f", 0, 0, 304, 52 },
        .{ "fxo_i", 42, 20, 40, 30 },
        .{ "fxo_g", 2, 0, 50, 20 },
        .{ "fxo_j", 2, 20, 40, 30 },
        .{ "fxw_f", 0, 0, 104, 82 },
        .{ "fxw_g", 2, 0, 80, 20 },
        .{ "fxw_i", 2, 20, 40, 30 },
        .{ "fxw_j", 42, 20, 40, 30 },
        .{ "fxw_k", 2, 50, 40, 30 },
        .{ "gr_f", 0, 0, 304, 87 },
        .{ "gr_g", 2, 0, 50, 20 },
        .{ "gr_i", 2, 20, 40, 30 },
        .{ "gr_j", 107, 20, 40, 30 },
        .{ "gr_k", 2, 55, 40, 30 },
        .{ "grh_f", 0, 0, 304, 124 },
        .{ "grh_g", 2, 0, 50, 20 },
        .{ "grh_i", 2, 20, 300, 51 },
        .{ "grh_j", 2, 71, 300, 51 },
        .{ "gri_f", 0, 0, 204, 52 },
        .{ "gri_g", 2, 0, 50, 20 },
        .{ "gri_i", 2, 20, 40, 30 },
        .{ "gri_j", 102, 20, 40, 30 },
        .{ "fxi_f", 0, 0, 84, 52 },
        .{ "fxi_g", 2, 0, 50, 20 },
        .{ "fxi_i", 2, 20, 40, 30 },
        .{ "fxi_j", 42, 20, 40, 30 },
        .{ "fxiw_f", 0, 0, 154, 52 },
        .{ "fxiw_g", 2, 0, 150, 20 },
        .{ "fxiw_i", 2, 20, 40, 30 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(page, doc, &cases));
}

test "scrolling fieldsets laid out as Chrome 158 lays them out: the anonymous box below the legend scrolled, its scroll bars and sizes its, the legend as wide as the fieldset's content box whatever the bars, boxes positioned absolutely in it, right to left, vertical, a reversed flex box's scroll origin at its end" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .w { position: relative; width: 400px; display: flow-root; margin: 0 0 4px } .i { width: 40px; height: 30px; background: green; flex: none } legend { background: blue }</style>
        \\<div class=w><fieldset id=sc_f style="overflow: auto; height: 60px; border: 4px solid black; padding: 0; margin: 0; width: 300px"><legend id=sc_g style="height: 20px; padding: 0; width: 50px"></legend><div id=sc_i class=i></div><div id=sc_j class=i></div><div id=sc_k class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=sl_f style="overflow: auto; height: 60px; border: 4px solid black; padding: 0; margin: 0; width: 300px"><legend id=sl_g style="height: 20px; padding: 0; width: 100%"></legend><div id=sl_i class=i></div><div id=sl_j class=i></div><div id=sl_k class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=sa_f style="overflow: auto; height: 60px; border: 4px solid black; padding: 0; margin: 0; width: 300px"><legend id=sa_g style="height: 20px; padding: 0"><span style="display: inline-block; width: 290px; height: 10px"></span></legend><div id=sa_i class=i></div><div id=sa_j class=i></div></fieldset></div>
        \\<div class=w><fieldset id=sp_f style="overflow: auto; height: 60px; border: 4px solid black; padding: 6px 8px; margin: 0; width: 300px"><legend id=sp_g style="height: 20px; padding: 0; width: 50px"></legend><div id=sp_i class=i></div><div id=sp_j class=i></div><div id=sp_k class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=ss_f style="overflow: scroll; height: 60px; border: 4px solid black; padding: 0; margin: 0; width: 300px"><legend id=ss_g style="height: 20px; padding: 0; width: 50px"></legend><div id=ss_i class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=sx_f style="overflow: auto; height: 80px; border: 4px solid black; padding: 0; margin: 0; width: 300px; min-inline-size: 0"><legend id=sx_g style="height: 20px; padding: 0; width: 50px"></legend><div id=sx_i class=i style="width: 500px"></div></fieldset></div>
        \\<div class=w><fieldset id=sh_f style="overflow: hidden; height: 60px; border: 4px solid black; padding: 0; margin: 0; width: 300px"><legend id=sh_g style="height: 20px; padding: 0; width: 50px"></legend><div id=sh_i class=i></div><div id=sh_j class=i></div><div id=sh_k class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=sn_f style="overflow: auto; border: 4px solid black; padding: 0; margin: 0; width: 300px; max-height: 60px"><legend id=sn_g style="height: 20px; padding: 0; width: 50px"></legend><div id=sn_i class=i></div><div id=sn_j class=i></div><div id=sn_k class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=st_f style="overflow: auto; height: 60px; border: 30px solid black; padding: 0; margin: 0; width: 300px"><legend id=st_g style="height: 20px; padding: 0; width: 50px"></legend><div id=st_i class=i></div><div id=st_j class=i></div><div id=st_k class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=sv_f style="writing-mode: vertical-rl; overflow: auto; width: 60px; border: 4px solid black; padding: 0; margin: 0; height: 200px"><legend id=sv_g style="width: 20px; padding: 0; height: 50px"></legend><div id=sv_i class=i style="width: 30px; height: 40px"></div><div id=sv_j class=i style="width: 30px; height: 40px"></div><div id=sv_k class=i style="width: 30px; height: 40px"></div></fieldset></div>
        \\<div class=w><fieldset id=rx_f dir=rtl style="overflow: auto; height: 80px; border: 4px solid black; padding: 0; margin: 0; width: 300px; min-inline-size: 0"><legend id=rx_g style="height: 20px; padding: 0; width: 50px"></legend><div id=rx_i class=i style="width: 500px"></div></fieldset></div>
        \\<div class=w><fieldset id=ry_f dir=rtl style="overflow: auto; height: 60px; border: 4px solid black; padding: 0; margin: 0; width: 300px"><legend id=ry_g style="height: 20px; padding: 0; width: 50px"></legend><div id=ry_i class=i></div><div id=ry_j class=i></div><div id=ry_k class=i style="width: auto"></div></fieldset></div>
        \\<div class=w><fieldset id=ab_f style="position: relative; overflow: auto; height: 60px; border: 4px solid black; padding: 0; margin: 0; width: 300px"><legend id=ab_g style="height: 20px; padding: 0; width: 50px"></legend><div id=ab_i class=i></div><div id=ab_a style="position: absolute; top: 0; left: 0; width: 10px; height: 10px"></div><div id=ab_b style="position: absolute; bottom: 0; right: 0; width: 10px; height: 10px"></div><div class=i style="height: 100px"></div></fieldset></div>
        \\<div class=w><fieldset id=av_f style="position: relative; border: 4px solid black; padding: 0; margin: 0; width: 300px; height: 60px"><legend id=av_g style="height: 20px; padding: 0; width: 50px"></legend><div id=av_a style="position: absolute; top: 0; left: 0; width: 10px; height: 10px"></div><div id=av_b style="position: absolute; bottom: 0; right: 0; width: 10px; height: 10px"></div></fieldset></div>
        \\<div class=w><fieldset id=cr_f style="display: flex; flex-direction: column-reverse; overflow: auto; height: 60px; border: 4px solid black; padding: 3px; margin: 0; width: 300px"><legend id=cr_g style="height: 20px; padding: 0; width: 50px"></legend><div id=cr_i class=i></div><div id=cr_j class=i></div><div id=cr_k class=i></div></fieldset></div>
        \\<div class=w><fieldset id=rr_f style="display: flex; flex-direction: row-reverse; overflow: auto; height: 60px; border: 4px solid black; padding: 3px; margin: 0; width: 100px"><legend id=rr_g style="height: 20px; padding: 0; width: 50px"></legend><div id=rr_i class=i></div><div id=rr_j class=i></div><div id=rr_k class=i></div></fieldset></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 800);
    const cases = [_]Case{
        .{ "sc_f", 0, 0, 308, 68 },
        .{ "sc_g", 4, 0, 50, 20 },
        .{ "sc_i", 4, 20, 40, 30 },
        .{ "sc_j", 4, 50, 40, 30 },
        .{ "sc_k", 4, 80, 285, 30 },
        .{ "sl_f", 0, 0, 308, 68 },
        .{ "sl_g", 4, 0, 300, 20 },
        .{ "sl_i", 4, 20, 40, 30 },
        .{ "sl_j", 4, 50, 40, 30 },
        .{ "sl_k", 4, 80, 285, 30 },
        .{ "sa_f", 0, 0, 308, 68 },
        .{ "sa_g", 4, 0, 290, 20 },
        .{ "sa_i", 4, 20, 40, 30 },
        .{ "sa_j", 4, 50, 40, 30 },
        .{ "sp_f", 0, 0, 324, 80 },
        .{ "sp_g", 12, 0, 50, 20 },
        .{ "sp_i", 12, 26, 40, 30 },
        .{ "sp_j", 12, 56, 40, 30 },
        .{ "sp_k", 12, 86, 285, 30 },
        .{ "ss_f", 0, 0, 308, 68 },
        .{ "ss_g", 4, 0, 50, 20 },
        .{ "ss_i", 4, 20, 285, 30 },
        .{ "sx_f", 0, 0, 308, 88 },
        .{ "sx_g", 4, 0, 50, 20 },
        .{ "sx_i", 4, 20, 500, 30 },
        .{ "sh_f", 0, 0, 308, 68 },
        .{ "sh_g", 4, 0, 50, 20 },
        .{ "sh_i", 4, 20, 40, 30 },
        .{ "sh_j", 4, 50, 40, 30 },
        .{ "sh_k", 4, 80, 300, 30 },
        .{ "sn_f", 0, 0, 308, 68 },
        .{ "sn_g", 4, 0, 50, 20 },
        .{ "sn_i", 4, 20, 40, 30 },
        .{ "sn_j", 4, 50, 40, 30 },
        .{ "sn_k", 4, 80, 285, 30 },
        .{ "st_f", 0, 0, 360, 120 },
        .{ "st_g", 30, 5, 50, 20 },
        .{ "st_i", 30, 30, 40, 30 },
        .{ "st_j", 30, 60, 40, 30 },
        .{ "st_k", 30, 90, 285, 30 },
        .{ "sv_f", 0, 0, 68, 208 },
        .{ "sv_g", 48, 4, 20, 50 },
        .{ "sv_i", 18, 4, 30, 40 },
        .{ "sv_j", -12, 4, 30, 40 },
        .{ "sv_k", -42, 4, 30, 40 },
        .{ "rx_f", 0, 0, 308, 88 },
        .{ "rx_g", 254, 0, 50, 20 },
        .{ "rx_i", -196, 20, 500, 30 },
        .{ "ry_f", 0, 0, 308, 68 },
        .{ "ry_g", 254, 0, 50, 20 },
        .{ "ry_i", 264, 20, 40, 30 },
        .{ "ry_j", 264, 50, 40, 30 },
        .{ "ry_k", 19, 80, 285, 30 },
        .{ "ab_f", 0, 0, 308, 68 },
        .{ "ab_g", 4, 0, 50, 20 },
        .{ "ab_i", 4, 20, 40, 30 },
        .{ "ab_a", 4, 20, 10, 10 },
        .{ "ab_b", 279, 54, 10, 10 },
        .{ "av_f", 0, 0, 308, 68 },
        .{ "av_g", 4, 0, 50, 20 },
        .{ "av_a", 4, 20, 10, 10 },
        .{ "av_b", 294, 54, 10, 10 },
        .{ "cr_f", 0, 0, 314, 74 },
        .{ "cr_g", 7, 0, 50, 20 },
        .{ "cr_i", 7, 37, 40, 30 },
        .{ "cr_j", 7, 7, 40, 30 },
        .{ "cr_k", 7, -23, 40, 30 },
        .{ "rr_f", 0, 0, 134, 74 },
        .{ "rr_g", 7, 0, 50, 20 },
        .{ "rr_i", 87, 23, 40, 30 },
        .{ "rr_j", 47, 23, 40, 30 },
        .{ "rr_k", 7, 23, 40, 30 },
    };
    var wrong = try mismatches(page, doc, &cases);

    // The scroll sizes, at least the scrollport's - the anonymous box's
    // below the legend: Chrome's `scrollWidth` and `scrollHeight` - and
    // how far each scrolls, from its start; Chrome's `scrollLeft` from
    // the most it scrolls to 0 where its lines start at the right, its
    // `scrollTop` so where a reversed column starts at the bottom.
    const Scrolled = struct { []const u8, i32, i32, i32, i32 };
    const scrolled = [_]Scrolled{
        .{ "sc_f", 285, 90, 0, 46 },
        .{ "sl_f", 285, 90, 0, 46 },
        .{ "sa_f", 285, 60, 0, 16 },
        .{ "sp_f", 301, 102, 0, 46 },
        .{ "ss_f", 285, 30, 0, 1 },
        .{ "sx_f", 500, 49, 200, 0 },
        .{ "sh_f", 300, 90, 0, 46 },
        .{ "sn_f", 285, 90, 0, 46 },
        .{ "st_f", 285, 90, 0, 30 },
        .{ "sv_f", 90, 185, 46, 0 },
        .{ "rx_f", 500, 49, 200, 0 },
        .{ "ry_f", 285, 90, 0, 46 },
        .{ "ab_f", 285, 130, 0, 86 },
        .{ "cr_f", 291, 96, 0, 46 },
        .{ "rr_f", 126, 50, 0, 0 },
    };
    for (scrolled) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const b = page_mod.scrollerOf(page.root orelse return error.NoBox, n) orelse return error.NoScroller;
        const s = b.scroll.?;
        const port = b.scrollport();
        const most = s.most(port[2], port[3]);
        const got = [4]i32{ @max(s.width, port[2]), @max(s.height, port[3]), most[0], most[1] };
        const names = [4][]const u8{ "scrollWidth", "scrollHeight", "most across", "most down" };
        for (got, [4]i32{ c[1], c[2], c[3], c[4] }, names) |g, want, name| {
            if (g != want * unit) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    // The bars below the legend: the vertical one as high as the
    // anonymous box's scrollport, down from the legend's bottom.
    const bars = [_]struct { []const u8, i32, i32 }{ .{ "sc_f", 20, 44 }, .{ "sp_f", 20, 56 }, .{ "st_f", 30, 60 } };
    for (bars) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const b = page_mod.scrollerOf(page.root orelse return error.NoBox, n) orelse return error.NoScroller;
        const v = paint.barPlaces(b).v orelse return error.NoBar;
        if (v.y != c[1] * unit or v.height != c[2] * unit) {
            std.debug.print("#{s}: bar down from {d:.3}, {d:.3} high\n", .{ c[0], @as(f64, @floatFromInt(v.y)) / unit, @as(f64, @floatFromInt(v.height)) / unit });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "fieldsets and other formatting contexts of their own broken across columns as Chrome 158 breaks them: flow roots, overflow: clip, paint containment and fieldsets broken, their legends, scrollers and inline blocks whole, a break between a legend and the content below it taken only where there is no other" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .w { position: relative; width: 400px; display: flow-root; margin: 0 0 4px } .mc { columns: 3; column-gap: 0; column-fill: auto; height: 100px; width: 300px } .i { height: 60px; background: green } .k { break-inside: avoid; height: 40px; background: blue }</style>
        \\<div class=w><div class=mc><div id=fr_r style="display: flow-root"><div id=fr_a class=i></div><div id=fr_b class=i></div><div id=fr_c class=i></div></div></div></div>
        \\<div class=w><div class=mc><div id=oh_r style="overflow: hidden"><div id=oh_a class=i></div><div id=oh_b class=i></div><div id=oh_c class=i></div></div></div></div>
        \\<div class=w><div class=mc><div id=oc_r style="overflow: clip"><div id=oc_a class=i></div><div id=oc_b class=i></div><div id=oc_c class=i></div></div></div></div>
        \\<div class=w><div class=mc><div id=oa_r style="overflow: auto"><div id=oa_a class=i></div><div id=oa_b class=i></div><div id=oa_c class=i></div></div></div></div>
        \\<div class=w><div class=mc><fieldset id=fs_r style="margin: 0; padding: 0; border: 0"><div id=fs_a class=i></div><div id=fs_b class=i></div><div id=fs_c class=i></div></fieldset></div></div>
        \\<div class=w><div class=mc><fieldset id=fsb_r style="margin: 0; padding: 5px; border: 3px solid"><div id=fsb_a class=k></div><div id=fsb_b class=k></div><div id=fsb_c class=k></div><div id=fsb_d class=k></div></fieldset></div></div>
        \\<div class=w><div class=mc><fieldset id=fsl_r style="margin: 0; padding: 0; border: 2px solid"><legend id=fsl_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fsl_a class=k></div><div id=fsl_b class=k></div><div id=fsl_c class=k></div></fieldset></div></div>
        \\<div class=w><div class=mc><div style="height: 70px"></div><fieldset id=fsl2_r style="margin: 0; padding: 0; border: 2px solid"><legend id=fsl2_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fsl2_a class=k></div><div id=fsl2_b class=k></div></fieldset></div></div>
        \\<div class=w><div class=mc><div id=ib_r style="display: inline-block; width: 100%"><div id=ib_a class=i></div><div id=ib_b class=i></div></div></div></div>
        \\<div class=w><div class=mc><div id=fl_r style="float: left; width: 100%"><div id=fl_a class=i></div><div id=fl_b class=i></div></div></div></div>
        \\<div class=w><div class=mc><div id=ac_r style="align-content: center; height: 150px"><div id=ac_a class=k></div><div id=ac_b class=k></div></div></div></div>
        \\<div class=w><div class=mc><div id=fx_r style="display: flex; flex-direction: column"><div id=fx_a class=i></div><div id=fx_b class=i></div></div></div></div>
        \\<div class=w><div class=mc><fieldset id=fsf_r style="margin: 0; padding: 0; border: 0; display: flex; flex-direction: column"><div id=fsf_a class=i></div><div id=fsf_b class=i></div></fieldset></div></div>
        \\<div class=w><div class=mc><div id=cp_r style="contain: paint"><div id=cp_a class=i></div><div id=cp_b class=i></div><div id=cp_c class=i></div></div></div></div>
        \\<div class=w><div class=mc><div id=ocx_r style="overflow-x: clip"><div id=ocx_a class=i></div><div id=ocx_b class=i></div><div id=ocx_c class=i></div></div></div></div>
        \\<div class=w><div class=mc><div style="height: 70px"></div><fieldset id=l3_r style="margin: 0; padding: 0; border: 2px solid"><legend id=l3_g style="height: 20px; padding: 0; width: 50px"></legend><div id=l3_a class=i></div><div id=l3_b class=i></div></fieldset></div></div>
        \\<div class=w><div class=mc><div style="height: 70px"></div><fieldset id=l4_r style="margin: 0; padding: 0; border: 2px solid"><legend id=l4_g style="height: 20px; padding: 0; width: 50px"></legend><img id=l4_a style="display: block; width: 50px; height: 40px"><div id=l4_b class=i></div></fieldset></div></div>
        \\<div class=w><div class=mc><div style="height: 70px"></div><fieldset id=l5_r style="margin: 0; padding: 0; border: 2px solid"><legend id=l5_g style="height: 20px; padding: 0; width: 50px"></legend><div id=l5_a class=k style="break-before: column"></div></fieldset></div></div>
        \\<div class=w><div class=mc><div style="height: 85px"></div><fieldset id=l6_r style="margin: 0; padding: 0; border: 2px solid"><legend id=l6_g style="height: 20px; padding: 0; width: 50px"></legend><div id=l6_a class=i></div></fieldset></div></div>
        \\<div class=w><div class=mc><div style="height: 70px"></div><div id=d7_r style="border-top: 20px solid"><div id=d7_a class=k></div><div id=d7_b class=k></div></div></div></div>
        \\<div class=w><div class=mc><div style="height: 70px"></div><div id=d8_r style="display: flow-root"><div id=d8_h style="height: 20px"></div><div id=d8_a class=k></div><div id=d8_b class=k></div></div></div></div>
        \\<div class=w><div class=mc><div style="height: 70px"></div><fieldset id=l9_r style="margin: 0; padding: 0; border: 2px solid"><div id=l9_h style="height: 18px"></div><div id=l9_a class=k></div><div id=l9_b class=k></div></fieldset></div></div>
        \\<div class=w><div class=mc><div style="height: 50px"></div><fieldset id=la_r style="margin: 0; padding: 0; border: 0"><legend id=la_g style="height: 100px; padding: 0; width: 50px"></legend><div id=la_a class=k></div><div id=la_b class=k></div></fieldset></div></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 800);
    const cases = [_]Case{
        .{ "fr_a", 0, 0, 100, 60 },
        .{ "fr_c", 100, 20, 100, 60 },
        .{ "oh_r", 0, 0, 100, 180 },
        .{ "oh_a", 0, 0, 100, 60 },
        .{ "oh_b", 0, 60, 100, 60 },
        .{ "oh_c", 0, 120, 100, 60 },
        .{ "oc_a", 0, 0, 100, 60 },
        .{ "oc_c", 100, 20, 100, 60 },
        .{ "oa_r", 0, 0, 100, 180 },
        .{ "oa_a", 0, 0, 100, 60 },
        .{ "oa_b", 0, 60, 100, 60 },
        .{ "oa_c", 0, 120, 100, 60 },
        .{ "fs_a", 0, 0, 100, 60 },
        .{ "fs_c", 100, 20, 100, 60 },
        .{ "fsb_a", 8, 8, 84, 40 },
        .{ "fsb_b", 8, 48, 84, 40 },
        .{ "fsb_c", 108, 0, 84, 40 },
        .{ "fsb_d", 108, 40, 84, 40 },
        .{ "fsl_g", 2, 0, 50, 20 },
        .{ "fsl_a", 2, 20, 96, 40 },
        .{ "fsl_b", 2, 60, 96, 40 },
        .{ "fsl_c", 102, 0, 96, 40 },
        .{ "fsl2_g", 102, 0, 50, 20 },
        .{ "fsl2_a", 102, 20, 96, 40 },
        .{ "fsl2_b", 202, 0, 96, 40 },
        .{ "ib_r", 0, 0, 100, 120 },
        .{ "ib_a", 0, 0, 100, 60 },
        .{ "ib_b", 0, 60, 100, 60 },
        .{ "fl_a", 0, 0, 100, 60 },
        .{ "fx_a", 0, 0, 100, 60 },
        .{ "fsf_a", 0, 0, 100, 60 },
        .{ "cp_a", 0, 0, 100, 60 },
        .{ "cp_c", 100, 20, 100, 60 },
        .{ "ocx_a", 0, 0, 100, 60 },
        .{ "ocx_c", 100, 20, 100, 60 },
        .{ "l3_g", 2, 70, 50, 20 },
        .{ "l4_g", 102, 0, 50, 20 },
        .{ "l4_a", 102, 20, 50, 40 },
        .{ "l5_r", 100, 0, 100, 62 },
        .{ "l5_g", 102, 0, 50, 20 },
        .{ "l5_a", 102, 20, 96, 40 },
        .{ "l6_r", 100, 0, 100, 82 },
        .{ "l6_g", 102, 0, 50, 20 },
        .{ "l6_a", 102, 20, 96, 60 },
        .{ "d7_r", 100, 0, 100, 100 },
        .{ "d7_a", 100, 20, 100, 40 },
        .{ "d7_b", 100, 60, 100, 40 },
        .{ "d8_h", 0, 70, 100, 20 },
        .{ "d8_a", 100, 0, 100, 40 },
        .{ "d8_b", 100, 40, 100, 40 },
        .{ "l9_h", 2, 72, 96, 18 },
        .{ "l9_a", 102, 0, 96, 40 },
        .{ "l9_b", 102, 40, 96, 40 },
        .{ "la_g", 100, 0, 50, 100 },
        .{ "la_a", 200, 0, 100, 40 },
        .{ "la_b", 200, 40, 100, 40 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(page, doc, &cases));
}

test "a scroller right to left measured at its least width, where what it holds reached past its left, laid out again at its scroll origin, as Chrome 158 has it" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .w { position: relative; width: 400px; display: flow-root; margin: 0 0 4px }</style>
        \\<div class=w><div id=st_d dir=rtl style="width: 300px; min-width: min-content; overflow: auto; height: 50px"><div id=st_c style="width: 200%; max-width: 250px; height: 10px"></div></div></div>
        \\<div class=w><div id=su_d dir=rtl style="float: left; width: 300px; min-width: min-content; overflow: auto; height: 50px"><div id=su_c style="width: 200%; max-width: 250px; height: 10px"></div></div></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 800);
    const cases = [_]Case{
        .{ "st_d", 0, 0, 300, 50 },
        .{ "st_c", 50, 0, 250, 10 },
        .{ "su_d", 0, 0, 300, 50 },
        .{ "su_c", 50, 0, 250, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(page, doc, &cases));
    // Not scrolled: Chrome's `scrollLeft` 0, as far as it may go.
    for ([_][]const u8{ "st_d", "su_d" }) |id| {
        const n = tree.findId(doc.public.node, id) orelse return error.NoSuchElement;
        const b = page_mod.scrollerOf(page.root orelse return error.NoBox, n) orelse return error.NoScroller;
        try testing.expectEqual(@as(i32, 0), b.scroll.?.x);
    }
}

test "rendered legends blockified as Chrome 158 makes them: a table's part and a ruby's part a block, an inline box a block, an inline flex box or grid one that is a block, an inline list item a block one" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .w { position: relative; width: 400px; display: flow-root; margin: 0 0 4px } fieldset { margin: 0; padding: 0; border: 2px solid } legend { width: 200px; height: 20px; padding: 0; box-sizing: border-box; font-size: 0 } .i { width: 40px; height: 30px } .p { padding-left: 50px } .m { margin-left: 50px } .t { display: inline-block; width: 20px; height: 10px }</style>
        \\<div class=w><fieldset id=p1_f><legend id=p1_g class=p style="display: table-row-group"><span id=p1_s class=t></span></legend><div id=p1_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=p2_f><legend id=p2_g class=p style="display: table-header-group"><span id=p2_s class=t></span></legend><div id=p2_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=p3_f><legend id=p3_g class=p style="display: table-footer-group"><span id=p3_s class=t></span></legend><div id=p3_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=p4_f><legend id=p4_g class=p style="display: table-row"><span id=p4_s class=t></span></legend><div id=p4_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=p5_f><legend id=p5_g class=p style="display: table-column-group"><span id=p5_s class=t></span></legend><div id=p5_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=p6_f><legend id=p6_g class=p style="display: table-column"><span id=p6_s class=t></span></legend><div id=p6_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=p7_f><legend id=p7_g class=p style="display: table-caption"><span id=p7_s class=t></span></legend><div id=p7_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m1_f><legend id=m1_g class=m style="display: table-cell"><span id=m1_s class=t></span></legend><div id=m1_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m2_f><legend id=m2_g class=m style="display: inline"><span id=m2_s class=t></span></legend><div id=m2_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m3_f><legend id=m3_g class=m style="display: inline-block"><span id=m3_s class=t></span></legend><div id=m3_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m4_f><legend id=m4_g class=m style="display: run-in"><span id=m4_s class=t></span></legend><div id=m4_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m5_f><legend id=m5_g class=m style="display: ruby-base"><span id=m5_s class=t></span></legend><div id=m5_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m6_f><legend id=m6_g class=m style="display: ruby-text"><span id=m6_s class=t></span></legend><div id=m6_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m7_f><legend id=m7_g class=m style="display: ruby-base-container"><span id=m7_s class=t></span></legend><div id=m7_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=m8_f><legend id=m8_g class=m style="display: ruby-text-container"><span id=m8_s class=t></span></legend><div id=m8_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=fx_f><legend id=fx_g style="display: inline-flex; justify-content: flex-end"><span id=fx_s class=t></span></legend><div id=fx_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=gr_f><legend id=gr_g style="display: inline-grid; grid-template-columns: 50px 50px"><span id=gr_s class=t></span><span id=gr_u class=t></span></legend><div id=gr_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=li_f><legend id=li_g style="display: inline list-item; list-style: none"><span id=li_s class=t></span></legend><div id=li_i class=i></div></fieldset></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 800);
    const cases = [_]Case{
        .{ "p1_f", 0, 0, 400, 52 },
        .{ "p1_g", 2, 0, 200, 20 },
        .{ "p1_s", 52, 0, 20, 10 },
        .{ "p1_i", 2, 20, 40, 30 },
        .{ "p2_f", 0, 0, 400, 52 },
        .{ "p2_g", 2, 0, 200, 20 },
        .{ "p2_s", 52, 0, 20, 10 },
        .{ "p2_i", 2, 20, 40, 30 },
        .{ "p3_f", 0, 0, 400, 52 },
        .{ "p3_g", 2, 0, 200, 20 },
        .{ "p3_s", 52, 0, 20, 10 },
        .{ "p3_i", 2, 20, 40, 30 },
        .{ "p4_f", 0, 0, 400, 52 },
        .{ "p4_g", 2, 0, 200, 20 },
        .{ "p4_s", 52, 0, 20, 10 },
        .{ "p4_i", 2, 20, 40, 30 },
        .{ "p5_f", 0, 0, 400, 52 },
        .{ "p5_g", 2, 0, 200, 20 },
        .{ "p5_s", 52, 0, 20, 10 },
        .{ "p5_i", 2, 20, 40, 30 },
        .{ "p6_f", 0, 0, 400, 52 },
        .{ "p6_g", 2, 0, 200, 20 },
        .{ "p6_s", 52, 0, 20, 10 },
        .{ "p6_i", 2, 20, 40, 30 },
        .{ "p7_f", 0, 0, 400, 52 },
        .{ "p7_g", 2, 0, 200, 20 },
        .{ "p7_s", 52, 0, 20, 10 },
        .{ "p7_i", 2, 20, 40, 30 },
        .{ "m1_f", 0, 0, 400, 52 },
        .{ "m1_g", 52, 0, 200, 20 },
        .{ "m1_s", 52, 0, 20, 10 },
        .{ "m1_i", 2, 20, 40, 30 },
        .{ "m2_f", 0, 0, 400, 52 },
        .{ "m2_g", 52, 0, 200, 20 },
        .{ "m2_s", 52, 0, 20, 10 },
        .{ "m2_i", 2, 20, 40, 30 },
        .{ "m3_f", 0, 0, 400, 52 },
        .{ "m3_g", 52, 0, 200, 20 },
        .{ "m3_s", 52, 0, 20, 10 },
        .{ "m3_i", 2, 20, 40, 30 },
        .{ "m4_f", 0, 0, 400, 52 },
        .{ "m4_g", 52, 0, 200, 20 },
        .{ "m4_s", 52, 0, 20, 10 },
        .{ "m4_i", 2, 20, 40, 30 },
        .{ "m5_f", 0, 0, 400, 52 },
        .{ "m5_g", 52, 0, 200, 20 },
        .{ "m5_s", 52, 0, 20, 10 },
        .{ "m5_i", 2, 20, 40, 30 },
        .{ "m6_f", 0, 0, 400, 52 },
        .{ "m6_g", 52, 0, 200, 20 },
        .{ "m6_s", 52, 0, 20, 10 },
        .{ "m6_i", 2, 20, 40, 30 },
        .{ "m7_f", 0, 0, 400, 52 },
        .{ "m7_g", 52, 0, 200, 20 },
        .{ "m7_s", 52, 0, 20, 10 },
        .{ "m7_i", 2, 20, 40, 30 },
        .{ "m8_f", 0, 0, 400, 52 },
        .{ "m8_g", 52, 0, 200, 20 },
        .{ "m8_s", 52, 0, 20, 10 },
        .{ "m8_i", 2, 20, 40, 30 },
        .{ "fx_f", 0, 0, 400, 52 },
        .{ "fx_g", 2, 0, 200, 20 },
        .{ "fx_s", 182, 0, 20, 10 },
        .{ "fx_i", 2, 20, 40, 30 },
        .{ "gr_f", 0, 0, 400, 52 },
        .{ "gr_g", 2, 0, 200, 20 },
        .{ "gr_s", 2, 0, 20, 10 },
        .{ "gr_u", 52, 0, 20, 10 },
        .{ "gr_i", 2, 20, 40, 30 },
        .{ "li_f", 0, 0, 400, 52 },
        .{ "li_g", 2, 0, 200, 20 },
        .{ "li_s", 2, 0, 20, 10 },
        .{ "li_i", 2, 20, 40, 30 },
    };
    const wrong = try mismatches(page, doc, &cases);
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "a fieldset's rendered legend painted in its fieldset's phases, its background under the content after it, as Chrome 158 paints it" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } fieldset { margin: 0 0 10px; padding: 0; border: 0; width: 80px } legend { padding: 0; width: 40px; height: 20px; background: grey; margin-bottom: -10px } .c { height: 10px; background: lightgrey }</style>
        \\<fieldset><legend id=a_g></legend><div id=a_c class=c></div></fieldset>
        \\<fieldset><legend id=b_g style="display: flow-root"></legend><div id=b_c class=c></div></fieldset>
        \\<fieldset><legend id=c_g><span>L</span></legend><span id=c_c style="background: lightgrey">text</span></fieldset>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    for ([_][2][]const u8{ .{ "a_g", "a_c" }, .{ "b_g", "b_c" }, .{ "c_g", "c_c" } }) |pair| {
        const legend = tree.findId(doc.public.node, pair[0]) orelse return error.NoSuchElement;
        const after = tree.findId(doc.public.node, pair[1]) orelse return error.NoSuchElement;
        var legend_at: ?usize = null;
        var after_at: ?usize = null;
        for (page.display.items(), 0..) |item, i| {
            if (item.kind != .rect) continue;
            if (item.box.node == legend and legend_at == null) legend_at = i;
            if (item.box.node == after and after_at == null) after_at = i;
        }
        try testing.expect(legend_at.? < after_at.?);
    }
}

test "columns a fieldset's rendered legend is higher than: the legend shown whole past the first, the next beginning below it; what is positioned absolutely in it broken by the columns' height alone, as Chrome 158 breaks them (css-break/fieldset-004 and fieldset-009)" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=a_m style="column-count: 3; column-fill: auto; column-gap: 10px; width: 500px; height: 200px"><fieldset id=a_f style="border: 10px solid pink; margin: 0; padding: 0; height: 590px; background: lightblue"><legend style="padding: 0; margin: 0; width: 50px; height: 300px; background: blueviolet"></legend></fieldset></div>
        \\<div id=b_m style="columns: 4; column-fill: auto; gap: 0; width: 100px; height: 100px; background: red"><fieldset style="position: relative; margin: 0; border: none; padding: 0"><legend><div id=b_1 style="left: 0; position: absolute; width: 100%; height: 120px; background: green"></div><div style="height: 120px"></div><div id=b_2 style="left: 0; position: absolute; width: 100%; height: 70%; background: green"></div><div style="height: 280px"></div></legend></fieldset></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    // Where each piece's background is drawn, from the multi-column
    // container's top left: the fieldset's - from its border, 145 down
    // its flow - shifted by where its flow is at the top of each column,
    // 0, 300 and 500, as Chrome's fragments of it are 300, 200 and 110
    // high; what is positioned in the legend by each 100 down it.
    const Drawn = struct { []const u8, []const u8, u32, []const [2]i32 };
    const drawn = [_]Drawn{
        .{ "a_f", "a_m", 0xFFADD8E6, &.{ .{ 0, 145 }, .{ 170, 145 - 300 }, .{ 340, 145 - 500 } } },
        .{ "b_1", "b_m", 0xFF008000, &.{ .{ 0, 0 }, .{ 25, -100 } } },
        .{ "b_2", "b_m", 0xFF008000, &.{ .{ 25, 20 }, .{ 50, -80 }, .{ 75, -180 } } },
    };
    for (drawn) |d| {
        const n = tree.findId(doc.public.node, d[0]) orelse return error.NoSuchElement;
        const m = page.nodeBox(tree.findId(doc.public.node, d[1]) orelse return error.NoSuchElement) orelse return error.NoBox;
        var count: usize = 0;
        for (page.display.items()) |item| {
            if (item.kind != .rect or item.box.node != n or item.colour != d[2]) continue;
            if (count < d[3].len) {
                try testing.expectEqual(d[3][count][0] * unit, item.x - m.x);
                try testing.expectEqual(d[3][count][1] * unit, item.y - m.y);
            }
            count += 1;
        }
        try testing.expectEqual(d[3].len, count);
    }
}

const Case = struct { []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's: each
/// element's border box across from the left of its `.w` wrapper and
/// down from its top, in pixels, moved as the boxes it is in that scroll
/// are scrolled - but a fieldset's rendered legend, which its fieldset
/// does not scroll.
fn mismatches(page: *const page_mod.Page, doc: anytype, cases: []const Case) !usize {
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const r = page.nodeBox(n) orelse return error.NoBox;
        var got = [4]i32{ r.x, r.y, r.width, r.height };
        var up = n.parent;
        const in = outer: while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse "";
            if (std.mem.eql(u8, v, "w")) break :outer p;
            if (p == n.parent and tree.isHtml(n, .legend) and tree.isHtml(p, .fieldset)) continue;
            if (page_mod.scrollerOf(page.root orelse return error.NoBox, p)) |b| {
                got[0] -= b.scroll.?.x;
                got[1] -= b.scroll.?.y;
            }
        } else return error.NoWrapper;
        const wb = page.nodeBox(in) orelse return error.NoBox;
        got[0] -= wb.x;
        got[1] -= wb.y;
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[1], c[2], c[3], c[4] }, names) |g, want, name| {
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}
