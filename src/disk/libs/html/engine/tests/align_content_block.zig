// SPDX-License-Identifier: MIT
//! `align-content` on block containers (html.library 1.54) laid out as
//! Chrome 158 lays it out: their content moved down as a whole - plain
//! blocks, with padding, a least height, overflowing (`safe` and
//! `unsafe`), scrolling; their margins kept in and their floats their
//! own (a formatting context of their own), floats outside avoided and
//! cleared; floats and the static positions of boxes positioned
//! absolutely moved with the content; vertical writing modes, right to
//! left; multi-column containers balanced and filled; fieldsets with and
//! without a legend; items of flex boxes and grids, list items, inline
//! blocks and their baselines, a box positioned absolutely; table cells,
//! where a value other than `normal` stands for `vertical-align`;
//! buttons, which centre their content whatever it says. Each element's
//! `getBoundingClientRect` in Chrome, in pixels across from the left of
//! its `.w` wrapper and down from its top, and the scroll sizes of the
//! scrollers. Then fieldsets' rendered legends (html.library 1.54), which
//! a fieldset's `align-content` leaves where they are: in the
//! fieldset's block-start border, its content below them.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

test "align-content on block containers laid out as Chrome 158 lays it out: blocks, scrollers, floats, boxes positioned absolutely, writing modes, columns, fieldsets, items, cells and buttons" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .w { position: relative; width: 320px; display: flow-root; margin: 0 0 4px }
        \\.c { width: 300px; height: 200px; border: 1px solid; padding: 0 } .i { width: 40px; height: 30px } .j { width: 60px; height: 20px }
        \\.l { font-size: 0 } .s { display: inline-block; width: 10px; height: 10px } .t { display: inline-block; width: 20px; height: 20px }</style>
        \\<div class=w><div class=c id=plain_0_c style="align-content: normal"><div class=i id=plain_0_i></div><div class=j id=plain_0_j></div></div></div>
        \\<div class=w><div class=c id=plain_1_c style="align-content: start"><div class=i id=plain_1_i></div><div class=j id=plain_1_j></div></div></div>
        \\<div class=w><div class=c id=plain_2_c style="align-content: end"><div class=i id=plain_2_i></div><div class=j id=plain_2_j></div></div></div>
        \\<div class=w><div class=c id=plain_3_c style="align-content: center"><div class=i id=plain_3_i></div><div class=j id=plain_3_j></div></div></div>
        \\<div class=w><div class=c id=plain_4_c style="align-content: flex-end"><div class=i id=plain_4_i></div><div class=j id=plain_4_j></div></div></div>
        \\<div class=w><div class=c id=plain_5_c style="align-content: flow-end"><div class=i id=plain_5_i></div><div class=j id=plain_5_j></div></div></div>
        \\<div class=w><div class=c id=plain_6_c style="align-content: space-between"><div class=i id=plain_6_i></div><div class=j id=plain_6_j></div></div></div>
        \\<div class=w><div class=c id=plain_7_c style="align-content: space-around"><div class=i id=plain_7_i></div><div class=j id=plain_7_j></div></div></div>
        \\<div class=w><div class=c id=plain_8_c style="align-content: space-evenly"><div class=i id=plain_8_i></div><div class=j id=plain_8_j></div></div></div>
        \\<div class=w><div class=c id=plain_9_c style="align-content: stretch"><div class=i id=plain_9_i></div><div class=j id=plain_9_j></div></div></div>
        \\<div class=w><div class=c id=plain_10_c style="align-content: baseline"><div class=i id=plain_10_i></div><div class=j id=plain_10_j></div></div></div>
        \\<div class=w><div class=c id=plain_11_c style="align-content: safe end"><div class=i id=plain_11_i></div><div class=j id=plain_11_j></div></div></div>
        \\<div class=w><div class=c id=plain_12_c style="align-content: unsafe end"><div class=i id=plain_12_i></div><div class=j id=plain_12_j></div></div></div>
        \\<div class=w><div class=c id=plain_13_c style="align-content: unsafe center"><div class=i id=plain_13_i></div><div class=j id=plain_13_j></div></div></div>
        \\<div class=w><div class=c id=over_0_c style="height: 20px; align-content: center"><div class=i id=over_0_i></div><div class=j id=over_0_j></div></div></div>
        \\<div class=w><div class=c id=over_1_c style="height: 20px; align-content: end"><div class=i id=over_1_i></div><div class=j id=over_1_j></div></div></div>
        \\<div class=w><div class=c id=over_2_c style="height: 20px; align-content: unsafe center"><div class=i id=over_2_i></div><div class=j id=over_2_j></div></div></div>
        \\<div class=w><div class=c id=over_3_c style="height: 20px; align-content: unsafe end"><div class=i id=over_3_i></div><div class=j id=over_3_j></div></div></div>
        \\<div class=w><div class=c id=over_4_c style="height: 20px; align-content: space-around"><div class=i id=over_4_i></div><div class=j id=over_4_j></div></div></div>
        \\<div class=w><div class=c id=over_5_c style="height: 20px; align-content: space-evenly"><div class=i id=over_5_i></div><div class=j id=over_5_j></div></div></div>
        \\<div class=w><div class=c id=scroll_0_c style="height: 20px; overflow: hidden; align-content: center"><div class=i id=scroll_0_i></div><div class=j id=scroll_0_j></div></div></div>
        \\<div class=w><div class=c id=scroll_1_c style="height: 20px; overflow: hidden; align-content: unsafe center"><div class=i id=scroll_1_i></div><div class=j id=scroll_1_j></div></div></div>
        \\<div class=w><div class=c id=scroll_2_c style="height: 20px; overflow: hidden; align-content: unsafe end"><div class=i id=scroll_2_i></div><div class=j id=scroll_2_j></div></div></div>
        \\<div class=w><div class=c id=scrollbig_0_c style="overflow: hidden; align-content: center"><div class=i id=scrollbig_0_i></div><div class=j id=scrollbig_0_j></div></div></div>
        \\<div class=w><div class=c id=scrollbig_1_c style="overflow: hidden; align-content: end"><div class=i id=scrollbig_1_i></div><div class=j id=scrollbig_1_j></div></div></div>
        \\<div class=w><div class=c id=scrollpad_0_c style="height: 20px; padding: 10px 0; overflow: hidden; align-content: unsafe center"><div class=i id=scrollpad_0_i></div><div class=j id=scrollpad_0_j></div></div></div>
        \\<div class=w><div class=c id=scrollpad_1_c style="height: 20px; padding: 10px 0; overflow: hidden; align-content: unsafe end"><div class=i id=scrollpad_1_i></div><div class=j id=scrollpad_1_j></div></div></div>
        \\<div class=w><div class=c id=minh_0_c style="height: auto; min-height: 200px; align-content: center"><div class=i id=minh_0_i></div><div class=j id=minh_0_j></div></div></div>
        \\<div class=w><div class=c id=minh_1_c style="height: auto; min-height: 200px; align-content: end"><div class=i id=minh_1_i></div><div class=j id=minh_1_j></div></div></div>
        \\<div class=w><div class=c id=maxh_0_c style="height: 300px; max-height: 200px; align-content: end"><div class=i id=maxh_0_i></div></div></div>
        \\<div class=w><div class=c id=auto_0_c style="height: auto; align-content: end"><div class=i id=auto_0_i></div><div class=j id=auto_0_j></div></div></div>
        \\<div class=w><div class=c id=pad_0_c style="padding: 10px 0 30px; align-content: center"><div class=i id=pad_0_i></div><div class=j id=pad_0_j></div></div></div>
        \\<div class=w><div class=c id=pad_1_c style="padding: 10px 0 30px; align-content: end"><div class=i id=pad_1_i></div><div class=j id=pad_1_j></div></div></div>
        \\<div class=w><div class=c id=mtop_0_c style="border: 0; align-content: normal"><div class=i id=mtop_0_i style="margin-top: 20px; margin-bottom: 10px"></div></div></div>
        \\<div class=w><div class=c id=mtop_1_c style="border: 0; align-content: start"><div class=i id=mtop_1_i style="margin-top: 20px; margin-bottom: 10px"></div></div></div>
        \\<div class=w><div class=c id=mtop_2_c style="border: 0; align-content: center"><div class=i id=mtop_2_i style="margin-top: 20px; margin-bottom: 10px"></div></div></div>
        \\<div class=w><div class=c id=mtop_3_c style="border: 0; align-content: end"><div class=i id=mtop_3_i style="margin-top: 20px; margin-bottom: 10px"></div></div></div>
        \\<div class=w><div class=c id=mtop_4_c style="border: 0; align-content: stretch"><div class=i id=mtop_4_i style="margin-top: 20px; margin-bottom: 10px"></div></div></div>
        \\<div class=w><div class=c id=mauto_0_c style="height: auto; border: 0; align-content: normal"><div class=i id=mauto_0_i style="margin-top: 20px; margin-bottom: 10px"></div></div><div class=j id=mauto_0_after></div></div>
        \\<div class=w><div class=c id=mauto_1_c style="height: auto; border: 0; align-content: start"><div class=i id=mauto_1_i style="margin-top: 20px; margin-bottom: 10px"></div></div><div class=j id=mauto_1_after></div></div>
        \\<div class=w><div class=c id=mauto_2_c style="height: auto; border: 0; align-content: end"><div class=i id=mauto_2_i style="margin-top: 20px; margin-bottom: 10px"></div></div><div class=j id=mauto_2_after></div></div>
        \\<div class=w><div class=c id=nested_0_c style="border: 0; align-content: normal"><div id=nested_0_k style="margin-top: 15px"><div class=i id=nested_0_i style="margin-top: 25px"></div></div></div></div>
        \\<div class=w><div class=c id=nested_1_c style="border: 0; align-content: end"><div id=nested_1_k style="margin-top: 15px"><div class=i id=nested_1_i style="margin-top: 25px"></div></div></div></div>
        \\<div class=w><div class=c id=floatin_0_c style="height: auto; align-content: normal"><div class=i id=floatin_0_i style="float: left; height: 50px"></div></div><div class=j id=floatin_0_after></div></div>
        \\<div class=w><div class=c id=floatin_1_c style="height: auto; align-content: start"><div class=i id=floatin_1_i style="float: left; height: 50px"></div></div><div class=j id=floatin_1_after></div></div>
        \\<div class=w><div class=j id=floatout_0_f style="float: left; height: 100px"></div><div class=c id=floatout_0_c style="width: auto; height: 50px; align-content: normal"><div class=i id=floatout_0_i></div></div></div>
        \\<div class=w><div class=j id=floatout_1_f style="float: left; height: 100px"></div><div class=c id=floatout_1_c style="width: auto; height: 50px; align-content: start"><div class=i id=floatout_1_i></div></div></div>
        \\<div class=w><div class=j id=floatout_2_f style="float: left; height: 100px"></div><div class=c id=floatout_2_c style="width: auto; height: 50px; align-content: end"><div class=i id=floatout_2_i></div></div></div>
        \\<div class=w><div class=c id=floatmove_0_c style="align-content: center"><div class=i id=floatmove_0_i style="float: left; height: 50px"></div><div class=j id=floatmove_0_j></div></div></div>
        \\<div class=w><div class=c id=floatmove_1_c style="align-content: end"><div class=i id=floatmove_1_i style="float: left; height: 50px"></div><div class=j id=floatmove_1_j></div></div></div>
        \\<div class=w><div class=j id=clear_0_f style="float: left; height: 100px"></div><div class=c id=clear_0_c style="align-content: normal"><div class=i id=clear_0_i style="clear: left"></div></div></div>
        \\<div class=w><div class=j id=clear_1_f style="float: left; height: 100px"></div><div class=c id=clear_1_c style="align-content: start"><div class=i id=clear_1_i style="clear: left"></div></div></div>
        \\<div class=w><div class=j id=clear_2_f style="float: left; height: 100px"></div><div class=c id=clear_2_c style="align-content: end"><div class=i id=clear_2_i style="clear: left"></div></div></div>
        \\<div class=w><div class=c id=abs_0_c style="position: relative; align-content: center"><div class=i id=abs_0_i></div><div class=j id=abs_0_j style="position: absolute"></div></div></div>
        \\<div class=w><div class=c id=abs_1_c style="position: relative; align-content: end"><div class=i id=abs_1_i></div><div class=j id=abs_1_j style="position: absolute"></div></div></div>
        \\<div class=w><div class=c id=abs2_0_c style="position: relative; align-content: center"><div class=j id=abs2_0_j style="position: absolute"></div><div class=i id=abs2_0_i></div></div></div>
        \\<div class=w><div class=c id=abs2_1_c style="position: relative; align-content: end"><div class=j id=abs2_1_j style="position: absolute"></div><div class=i id=abs2_1_i></div></div></div>
        \\<div class=w><div class=c id=vrl_0_c style="writing-mode: vertical-rl; align-content: normal"><div class=i id=vrl_0_i></div><div class=j id=vrl_0_j></div></div></div>
        \\<div class=w><div class=c id=vrl_1_c style="writing-mode: vertical-rl; align-content: center"><div class=i id=vrl_1_i></div><div class=j id=vrl_1_j></div></div></div>
        \\<div class=w><div class=c id=vrl_2_c style="writing-mode: vertical-rl; align-content: end"><div class=i id=vrl_2_i></div><div class=j id=vrl_2_j></div></div></div>
        \\<div class=w><div class=c id=vlr_0_c style="writing-mode: vertical-lr; align-content: center"><div class=i id=vlr_0_i></div><div class=j id=vlr_0_j></div></div></div>
        \\<div class=w><div class=c id=vlr_1_c style="writing-mode: vertical-lr; align-content: end"><div class=i id=vlr_1_i></div><div class=j id=vlr_1_j></div></div></div>
        \\<div class=w><div class=c id=rtl_0_c dir=rtl style="align-content: end"><div class=i id=rtl_0_i></div><div class=j id=rtl_0_j></div></div></div>
        \\<div class=w><div class=c id=cols_0_c style="columns: 2; column-gap: 0; align-content: normal"><div class=i id=cols_0_i style="break-inside: avoid"></div><div class=i id=cols_0_j style="break-inside: avoid"></div></div></div>
        \\<div class=w><div class=c id=cols_1_c style="columns: 2; column-gap: 0; align-content: center"><div class=i id=cols_1_i style="break-inside: avoid"></div><div class=i id=cols_1_j style="break-inside: avoid"></div></div></div>
        \\<div class=w><div class=c id=cols_2_c style="columns: 2; column-gap: 0; align-content: end"><div class=i id=cols_2_i style="break-inside: avoid"></div><div class=i id=cols_2_j style="break-inside: avoid"></div></div></div>
        \\<div class=w><div class=c id=colsauto_0_c style="columns: 2; column-gap: 0; column-fill: auto; align-content: center"><div class=i id=colsauto_0_i></div><div class=j id=colsauto_0_j></div></div></div>
        \\<div class=w><div class=c id=colsauto_1_c style="columns: 2; column-gap: 0; column-fill: auto; align-content: end"><div class=i id=colsauto_1_i></div><div class=j id=colsauto_1_j></div></div></div>
        \\<div class=w><fieldset class=c id=fieldset_0_c style="margin: 0; padding: 5px; align-content: center"><div class=i id=fieldset_0_i></div></fieldset></div>
        \\<div class=w><fieldset class=c id=fieldset_1_c style="margin: 0; padding: 5px; align-content: end"><div class=i id=fieldset_1_i></div></fieldset></div>
        \\<div class=w><fieldset class=c id=legend_0_c style="margin: 0; padding: 0 5px; align-content: normal"><legend id=legend_0_g style="height: 20px; padding: 0; width: 50px"></legend><div class=i id=legend_0_i></div></fieldset></div>
        \\<div class=w><fieldset class=c id=legend_1_c style="margin: 0; padding: 0 5px; align-content: center"><legend id=legend_1_g style="height: 20px; padding: 0; width: 50px"></legend><div class=i id=legend_1_i></div></fieldset></div>
        \\<div class=w><fieldset class=c id=legend_2_c style="margin: 0; padding: 0 5px; align-content: end"><legend id=legend_2_g style="height: 20px; padding: 0; width: 50px"></legend><div class=i id=legend_2_i></div></fieldset></div>
        \\<div class=w><div class=c style="display: flex"><div id=flexitem_0_c style="width: 100px; align-content: center"><div class=i id=flexitem_0_i></div></div></div></div>
        \\<div class=w><div class=c style="display: flex"><div id=flexitem_1_c style="width: 100px; align-content: end"><div class=i id=flexitem_1_i></div></div></div></div>
        \\<div class=w><div class=c style="display: grid"><div id=griditem_0_c style="align-content: center"><div class=i id=griditem_0_i></div></div></div></div>
        \\<div class=w><div class=c style="display: grid"><div id=griditem_1_c style="align-content: end"><div class=i id=griditem_1_i></div></div></div></div>
        \\<div class=w><ul style="margin: 0; padding-left: 40px; list-style: none"><li class=c id=li_0_c style="align-content: center"><div class=i id=li_0_i></div></li></ul></div>
        \\<div class=w><ul style="margin: 0; padding-left: 40px; list-style: none"><li class=c id=li_1_c style="align-content: end"><div class=i id=li_1_i></div></li></ul></div>
        \\<div class=w><div class=l><div class=c id=ib_0_c style="display: inline-block; align-content: center"><div class=i id=ib_0_i></div></div></div></div>
        \\<div class=w><div class=l><div class=c id=ib_1_c style="display: inline-block; align-content: end"><div class=i id=ib_1_i></div></div></div></div>
        \\<div class=w><div class=c style="position: relative"><div id=absself_0_c style="position: absolute; top: 0; height: 100px; width: 50px; align-content: center"><div class=i id=absself_0_i></div></div></div></div>
        \\<div class=w><div class=c style="position: relative"><div id=absself_1_c style="position: absolute; top: 0; height: 100px; width: 50px; align-content: end"><div class=i id=absself_1_i></div></div></div></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_0_c style="padding: 0; width: 100px; vertical-align: top"><div class=i id=cell_0_i></div></td><td><div id=cell_0_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_1_c style="padding: 0; width: 100px; vertical-align: middle"><div class=i id=cell_1_i></div></td><td><div id=cell_1_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_2_c style="padding: 0; width: 100px; vertical-align: bottom"><div class=i id=cell_2_i></div></td><td><div id=cell_2_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_3_c style="padding: 0; width: 100px; vertical-align: baseline"><div class=i id=cell_3_i></div></td><td><div id=cell_3_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_4_c style="padding: 0; width: 100px; align-content: start"><div class=i id=cell_4_i></div></td><td><div id=cell_4_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_5_c style="padding: 0; width: 100px; align-content: center"><div class=i id=cell_5_i></div></td><td><div id=cell_5_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_6_c style="padding: 0; width: 100px; align-content: end"><div class=i id=cell_6_i></div></td><td><div id=cell_6_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_7_c style="padding: 0; width: 100px; vertical-align: bottom; align-content: start"><div class=i id=cell_7_i></div></td><td><div id=cell_7_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_8_c style="padding: 0; width: 100px; vertical-align: middle; align-content: end"><div class=i id=cell_8_i></div></td><td><div id=cell_8_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_9_c style="padding: 0; width: 100px; vertical-align: top; align-content: center"><div class=i id=cell_9_i></div></td><td><div id=cell_9_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_10_c style="padding: 0; width: 100px; vertical-align: bottom; align-content: normal"><div class=i id=cell_10_i></div></td><td><div id=cell_10_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_11_c style="padding: 0; width: 100px; vertical-align: baseline; align-content: end"><div class=i id=cell_11_i></div></td><td><div id=cell_11_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_12_c style="padding: 0; width: 100px; vertical-align: middle; align-content: space-between"><div class=i id=cell_12_i></div></td><td><div id=cell_12_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_13_c style="padding: 0; width: 100px; vertical-align: bottom; align-content: space-evenly"><div class=i id=cell_13_i></div></td><td><div id=cell_13_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cell_14_c style="padding: 0; width: 100px; vertical-align: bottom; align-content: baseline"><div class=i id=cell_14_i></div></td><td><div id=cell_14_o style="height: 10px; width: 10px"></div></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cellbase_0_c style="padding: 0; width: 100px; height: 100px; vertical-align: baseline"><div class=l><span class=s id=cellbase_0_i></span></div></td><td class=l style="padding: 0; vertical-align: baseline"><span class=t id=cellbase_0_o></span></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cellbase_1_c style="padding: 0; width: 100px; height: 100px; vertical-align: baseline; align-content: end"><div class=l><span class=s id=cellbase_1_i></span></div></td><td class=l style="padding: 0; vertical-align: baseline"><span class=t id=cellbase_1_o></span></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cellbase_2_c style="padding: 0; width: 100px; height: 100px; vertical-align: bottom; align-content: baseline"><div class=l><span class=s id=cellbase_2_i></span></div></td><td class=l style="padding: 0; vertical-align: baseline"><span class=t id=cellbase_2_o></span></td></tr></table></div>
        \\<div class=w><table style="border-spacing: 0"><tr><td class=c id=cellbase_3_c style="padding: 0; width: 100px; height: 100px; align-content: center"><div class=l><span class=s id=cellbase_3_i></span></div></td><td class=l style="padding: 0; vertical-align: baseline"><span class=t id=cellbase_3_o></span></td></tr></table></div>
        \\<div class=w><div style="display: table"><div class=c id=celldisp_0_c style="display: table-cell; align-content: center"><div class=i id=celldisp_0_i></div></div></div></div>
        \\<div class=w><div style="display: table"><div class=c id=celldisp_1_c style="display: table-cell; align-content: end"><div class=i id=celldisp_1_i></div></div></div></div>
        \\<div class=w><div class="c l" id=lines_0_c style="align-content: normal"><span class=s id=lines_0_s></span><span class=t id=lines_0_t></span></div></div>
        \\<div class=w><div class="c l" id=lines_1_c style="align-content: center"><span class=s id=lines_1_s></span><span class=t id=lines_1_t></span></div></div>
        \\<div class=w><div class="c l" id=lines_2_c style="align-content: end"><span class=s id=lines_2_s></span><span class=t id=lines_2_t></span></div></div>
        \\<div class=w><div class="c l" id=lines_3_c style="align-content: unsafe end"><span class=s id=lines_3_s></span><span class=t id=lines_3_t></span></div></div>
        \\<div class=w><div class="c l" id=abslines_0_c style="position: relative; align-content: normal"><span class=s id=abslines_0_s></span><span class=s id=abslines_0_a style="position: absolute"></span></div></div>
        \\<div class=w><div class="c l" id=abslines_1_c style="position: relative; align-content: center"><span class=s id=abslines_1_s></span><span class=s id=abslines_1_a style="position: absolute"></span></div></div>
        \\<div class=w><div class="c l" id=abslines_2_c style="position: relative; align-content: end"><span class=s id=abslines_2_s></span><span class=s id=abslines_2_a style="position: absolute"></span></div></div>
        \\<div class=w><div class="c l" id=floatlines_0_c style="align-content: normal"><span class=s id=floatlines_0_s></span><span id=floatlines_0_f style="float: left; width: 20px; height: 40px"></span><span class=s id=floatlines_0_s2></span></div></div>
        \\<div class=w><div class="c l" id=floatlines_1_c style="align-content: center"><span class=s id=floatlines_1_s></span><span id=floatlines_1_f style="float: left; width: 20px; height: 40px"></span><span class=s id=floatlines_1_s2></span></div></div>
        \\<div class=w><div class="c l" id=floatlines_2_c style="align-content: end"><span class=s id=floatlines_2_s></span><span id=floatlines_2_f style="float: left; width: 20px; height: 40px"></span><span class=s id=floatlines_2_s2></span></div></div>
        \\<div class=w><div class=l id=ibbase_0_c0><span class=s id=ibbase_0_x></span><div id=ibbase_0_c style="display: inline-block; width: 50px; height: 100px; align-content: normal"><span class=t id=ibbase_0_t></span></div><span class=s id=ibbase_0_z></span></div></div>
        \\<div class=w><div class=l id=ibbase_1_c0><span class=s id=ibbase_1_x></span><div id=ibbase_1_c style="display: inline-block; width: 50px; height: 100px; align-content: center"><span class=t id=ibbase_1_t></span></div><span class=s id=ibbase_1_z></span></div></div>
        \\<div class=w><div class=l id=ibbase_2_c0><span class=s id=ibbase_2_x></span><div id=ibbase_2_c style="display: inline-block; width: 50px; height: 100px; align-content: end"><span class=t id=ibbase_2_t></span></div><span class=s id=ibbase_2_z></span></div></div>
        \\<div class=w><div class=c id=csize_0_c style="contain: size; align-content: center"><div class=i id=csize_0_i></div></div></div>
        \\<div class=w><div class=c id=cisize_0_c style="contain: size; contain-intrinsic-height: 100px; height: auto; min-height: 200px; align-content: end"><div class=i id=cisize_0_i></div></div></div>
        \\<div class=w><div class=c id=frac_0_c style="height: 200.5px; align-content: center"><div class=i id=frac_0_i style="height: 33.3px"></div></div></div>
        \\<div class=w><div class=c id=frac_1_c style="height: 200.5px; align-content: end"><div class=i id=frac_1_i style="height: 33.3px"></div></div></div>
        \\<div class=w><div class=c id=frac_2_c style="height: 200.5px; align-content: space-around"><div class=i id=frac_2_i style="height: 33.3px"></div></div></div>
        \\<div class=w><div class=c id=body_0_c style="align-content: center"><p id=body_0_p style="margin: 16px 0; height: 10px"></p></div></div>
        \\<div class=w><div class=c id=body_1_c style="align-content: end"><p id=body_1_p style="margin: 16px 0; height: 10px"></p></div></div>
        \\<div class=w><div class=c id=empty_0_c style="align-content: end"></div><div class=j id=empty_0_after></div></div>
        \\<div class=w><details open class=c id=details_0_c style="align-content: end"><summary id=details_0_s style="display: block; height: 20px"></summary><div class=i id=details_0_i></div></details></div>
        \\<div class=w><button class=c id=button_0_c style="display: block; margin: 0; padding: 0; align-content: normal"><div class=i id=button_0_i style="display: block"></div></button></div>
        \\<div class=w><button class=c id=button_1_c style="display: block; margin: 0; padding: 0; align-content: end"><div class=i id=button_1_i style="display: block"></div></button></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 600);

    const cases = [_]Case{
        .{ "plain_0_c", 0, 0, 302, 202 },
        .{ "plain_0_i", 1, 1, 40, 30 },
        .{ "plain_0_j", 1, 31, 60, 20 },
        .{ "plain_1_c", 0, 0, 302, 202 },
        .{ "plain_1_i", 1, 1, 40, 30 },
        .{ "plain_1_j", 1, 31, 60, 20 },
        .{ "plain_2_c", 0, 0, 302, 202 },
        .{ "plain_2_i", 1, 151, 40, 30 },
        .{ "plain_2_j", 1, 181, 60, 20 },
        .{ "plain_3_c", 0, 0, 302, 202 },
        .{ "plain_3_i", 1, 76, 40, 30 },
        .{ "plain_3_j", 1, 106, 60, 20 },
        .{ "plain_4_c", 0, 0, 302, 202 },
        .{ "plain_4_i", 1, 151, 40, 30 },
        .{ "plain_4_j", 1, 181, 60, 20 },
        .{ "plain_5_c", 0, 0, 302, 202 },
        .{ "plain_5_i", 1, 151, 40, 30 },
        .{ "plain_5_j", 1, 181, 60, 20 },
        .{ "plain_6_c", 0, 0, 302, 202 },
        .{ "plain_6_i", 1, 1, 40, 30 },
        .{ "plain_6_j", 1, 31, 60, 20 },
        .{ "plain_7_c", 0, 0, 302, 202 },
        .{ "plain_7_i", 1, 76, 40, 30 },
        .{ "plain_7_j", 1, 106, 60, 20 },
        .{ "plain_8_c", 0, 0, 302, 202 },
        .{ "plain_8_i", 1, 76, 40, 30 },
        .{ "plain_8_j", 1, 106, 60, 20 },
        .{ "plain_9_c", 0, 0, 302, 202 },
        .{ "plain_9_i", 1, 1, 40, 30 },
        .{ "plain_9_j", 1, 31, 60, 20 },
        .{ "plain_10_c", 0, 0, 302, 202 },
        .{ "plain_10_i", 1, 1, 40, 30 },
        .{ "plain_10_j", 1, 31, 60, 20 },
        .{ "plain_11_c", 0, 0, 302, 202 },
        .{ "plain_11_i", 1, 151, 40, 30 },
        .{ "plain_11_j", 1, 181, 60, 20 },
        .{ "plain_12_c", 0, 0, 302, 202 },
        .{ "plain_12_i", 1, 151, 40, 30 },
        .{ "plain_12_j", 1, 181, 60, 20 },
        .{ "plain_13_c", 0, 0, 302, 202 },
        .{ "plain_13_i", 1, 76, 40, 30 },
        .{ "plain_13_j", 1, 106, 60, 20 },
        .{ "over_0_c", 0, 0, 302, 22 },
        .{ "over_0_i", 1, 1, 40, 30 },
        .{ "over_0_j", 1, 31, 60, 20 },
        .{ "over_1_c", 0, 0, 302, 22 },
        .{ "over_1_i", 1, 1, 40, 30 },
        .{ "over_1_j", 1, 31, 60, 20 },
        .{ "over_2_c", 0, 0, 302, 22 },
        .{ "over_2_i", 1, -14, 40, 30 },
        .{ "over_2_j", 1, 16, 60, 20 },
        .{ "over_3_c", 0, 0, 302, 22 },
        .{ "over_3_i", 1, -29, 40, 30 },
        .{ "over_3_j", 1, 1, 60, 20 },
        .{ "over_4_c", 0, 0, 302, 22 },
        .{ "over_4_i", 1, 1, 40, 30 },
        .{ "over_4_j", 1, 31, 60, 20 },
        .{ "over_5_c", 0, 0, 302, 22 },
        .{ "over_5_i", 1, 1, 40, 30 },
        .{ "over_5_j", 1, 31, 60, 20 },
        .{ "scroll_0_c", 0, 0, 302, 22 },
        .{ "scroll_0_i", 1, 1, 40, 30 },
        .{ "scroll_0_j", 1, 31, 60, 20 },
        .{ "scroll_1_c", 0, 0, 302, 22 },
        .{ "scroll_1_i", 1, -14, 40, 30 },
        .{ "scroll_1_j", 1, 16, 60, 20 },
        .{ "scroll_2_c", 0, 0, 302, 22 },
        .{ "scroll_2_i", 1, -29, 40, 30 },
        .{ "scroll_2_j", 1, 1, 60, 20 },
        .{ "scrollbig_0_c", 0, 0, 302, 202 },
        .{ "scrollbig_0_i", 1, 76, 40, 30 },
        .{ "scrollbig_0_j", 1, 106, 60, 20 },
        .{ "scrollbig_1_c", 0, 0, 302, 202 },
        .{ "scrollbig_1_i", 1, 151, 40, 30 },
        .{ "scrollbig_1_j", 1, 181, 60, 20 },
        .{ "scrollpad_0_c", 0, 0, 302, 42 },
        .{ "scrollpad_0_i", 1, -4, 40, 30 },
        .{ "scrollpad_0_j", 1, 26, 60, 20 },
        .{ "scrollpad_1_c", 0, 0, 302, 42 },
        .{ "scrollpad_1_i", 1, -19, 40, 30 },
        .{ "scrollpad_1_j", 1, 11, 60, 20 },
        .{ "minh_0_c", 0, 0, 302, 202 },
        .{ "minh_0_i", 1, 76, 40, 30 },
        .{ "minh_0_j", 1, 106, 60, 20 },
        .{ "minh_1_c", 0, 0, 302, 202 },
        .{ "minh_1_i", 1, 151, 40, 30 },
        .{ "minh_1_j", 1, 181, 60, 20 },
        .{ "maxh_0_c", 0, 0, 302, 202 },
        .{ "maxh_0_i", 1, 171, 40, 30 },
        .{ "auto_0_c", 0, 0, 302, 52 },
        .{ "auto_0_i", 1, 1, 40, 30 },
        .{ "auto_0_j", 1, 31, 60, 20 },
        .{ "pad_0_c", 0, 0, 302, 242 },
        .{ "pad_0_i", 1, 86, 40, 30 },
        .{ "pad_0_j", 1, 116, 60, 20 },
        .{ "pad_1_c", 0, 0, 302, 242 },
        .{ "pad_1_i", 1, 161, 40, 30 },
        .{ "pad_1_j", 1, 191, 60, 20 },
        .{ "mtop_0_c", 0, 20, 300, 200 },
        .{ "mtop_0_i", 0, 20, 40, 30 },
        .{ "mtop_1_c", 0, 0, 300, 200 },
        .{ "mtop_1_i", 0, 20, 40, 30 },
        .{ "mtop_2_c", 0, 0, 300, 200 },
        .{ "mtop_2_i", 0, 90, 40, 30 },
        .{ "mtop_3_c", 0, 0, 300, 200 },
        .{ "mtop_3_i", 0, 160, 40, 30 },
        .{ "mtop_4_c", 0, 0, 300, 200 },
        .{ "mtop_4_i", 0, 20, 40, 30 },
        .{ "mauto_0_c", 0, 20, 300, 30 },
        .{ "mauto_0_i", 0, 20, 40, 30 },
        .{ "mauto_0_after", 0, 60, 60, 20 },
        .{ "mauto_1_c", 0, 0, 300, 60 },
        .{ "mauto_1_i", 0, 20, 40, 30 },
        .{ "mauto_1_after", 0, 60, 60, 20 },
        .{ "mauto_2_c", 0, 0, 300, 60 },
        .{ "mauto_2_i", 0, 20, 40, 30 },
        .{ "mauto_2_after", 0, 60, 60, 20 },
        .{ "nested_0_c", 0, 25, 300, 200 },
        .{ "nested_0_k", 0, 25, 300, 30 },
        .{ "nested_0_i", 0, 25, 40, 30 },
        .{ "nested_1_c", 0, 0, 300, 200 },
        .{ "nested_1_k", 0, 170, 300, 30 },
        .{ "nested_1_i", 0, 170, 40, 30 },
        .{ "floatin_0_c", 0, 0, 302, 2 },
        .{ "floatin_0_i", 1, 1, 40, 50 },
        .{ "floatin_0_after", 0, 2, 60, 20 },
        .{ "floatin_1_c", 0, 0, 302, 52 },
        .{ "floatin_1_i", 1, 1, 40, 50 },
        .{ "floatin_1_after", 0, 52, 60, 20 },
        .{ "floatout_0_f", 0, 0, 60, 100 },
        .{ "floatout_0_c", 0, 0, 320, 52 },
        .{ "floatout_0_i", 1, 1, 40, 30 },
        .{ "floatout_1_f", 0, 0, 60, 100 },
        .{ "floatout_1_c", 60, 0, 260, 52 },
        .{ "floatout_1_i", 61, 1, 40, 30 },
        .{ "floatout_2_f", 0, 0, 60, 100 },
        .{ "floatout_2_c", 60, 0, 260, 52 },
        .{ "floatout_2_i", 61, 21, 40, 30 },
        .{ "floatmove_0_c", 0, 0, 302, 202 },
        .{ "floatmove_0_i", 1, 76, 40, 50 },
        .{ "floatmove_0_j", 1, 76, 60, 20 },
        .{ "floatmove_1_c", 0, 0, 302, 202 },
        .{ "floatmove_1_i", 1, 151, 40, 50 },
        .{ "floatmove_1_j", 1, 151, 60, 20 },
        .{ "clear_0_f", 0, 0, 60, 100 },
        .{ "clear_0_c", 0, 0, 302, 202 },
        .{ "clear_0_i", 1, 100, 40, 30 },
        .{ "clear_1_f", 0, 0, 60, 100 },
        .{ "clear_1_c", 0, 100, 302, 202 },
        .{ "clear_1_i", 1, 101, 40, 30 },
        .{ "clear_2_f", 0, 0, 60, 100 },
        .{ "clear_2_c", 0, 100, 302, 202 },
        .{ "clear_2_i", 1, 271, 40, 30 },
        .{ "abs_0_c", 0, 0, 302, 202 },
        .{ "abs_0_i", 1, 86, 40, 30 },
        .{ "abs_0_j", 1, 116, 60, 20 },
        .{ "abs_1_c", 0, 0, 302, 202 },
        .{ "abs_1_i", 1, 171, 40, 30 },
        .{ "abs_1_j", 1, 201, 60, 20 },
        .{ "abs2_0_c", 0, 0, 302, 202 },
        .{ "abs2_0_j", 1, 86, 60, 20 },
        .{ "abs2_0_i", 1, 86, 40, 30 },
        .{ "abs2_1_c", 0, 0, 302, 202 },
        .{ "abs2_1_j", 1, 171, 60, 20 },
        .{ "abs2_1_i", 1, 171, 40, 30 },
        .{ "vrl_0_c", 0, 0, 302, 202 },
        .{ "vrl_0_i", 261, 1, 40, 30 },
        .{ "vrl_0_j", 201, 1, 60, 20 },
        .{ "vrl_1_c", 0, 0, 302, 202 },
        .{ "vrl_1_i", 161, 1, 40, 30 },
        .{ "vrl_1_j", 101, 1, 60, 20 },
        .{ "vrl_2_c", 0, 0, 302, 202 },
        .{ "vrl_2_i", 61, 1, 40, 30 },
        .{ "vrl_2_j", 1, 1, 60, 20 },
        .{ "vlr_0_c", 0, 0, 302, 202 },
        .{ "vlr_0_i", 101, 1, 40, 30 },
        .{ "vlr_0_j", 141, 1, 60, 20 },
        .{ "vlr_1_c", 0, 0, 302, 202 },
        .{ "vlr_1_i", 201, 1, 40, 30 },
        .{ "vlr_1_j", 241, 1, 60, 20 },
        .{ "rtl_0_c", 0, 0, 302, 202 },
        .{ "rtl_0_i", 261, 151, 40, 30 },
        .{ "rtl_0_j", 241, 181, 60, 20 },
        .{ "cols_0_c", 0, 0, 302, 202 },
        .{ "cols_0_i", 1, 1, 40, 30 },
        .{ "cols_0_j", 151, 1, 40, 30 },
        .{ "cols_1_c", 0, 0, 302, 202 },
        .{ "cols_1_i", 1, 86, 40, 30 },
        .{ "cols_1_j", 151, 86, 40, 30 },
        .{ "cols_2_c", 0, 0, 302, 202 },
        .{ "cols_2_i", 1, 171, 40, 30 },
        .{ "cols_2_j", 151, 171, 40, 30 },
        .{ "colsauto_0_c", 0, 0, 302, 202 },
        .{ "colsauto_0_i", 1, 76, 40, 30 },
        .{ "colsauto_0_j", 1, 106, 60, 20 },
        .{ "colsauto_1_c", 0, 0, 302, 202 },
        .{ "colsauto_1_i", 1, 151, 40, 30 },
        .{ "colsauto_1_j", 1, 181, 60, 20 },
        .{ "fieldset_0_c", 0, 0, 312, 212 },
        .{ "fieldset_0_i", 6, 91, 40, 30 },
        .{ "fieldset_1_c", 0, 0, 312, 212 },
        .{ "fieldset_1_i", 6, 176, 40, 30 },
        .{ "legend_0_c", 0, 0, 312, 202 },
        .{ "legend_0_g", 6, 0, 50, 20 },
        .{ "legend_0_i", 6, 20, 40, 30 },
        .{ "legend_1_c", 0, 0, 312, 202 },
        .{ "legend_1_g", 6, 0, 50, 20 },
        .{ "legend_1_i", 6, 95.5, 40, 30 },
        .{ "legend_2_c", 0, 0, 312, 202 },
        .{ "legend_2_g", 6, 0, 50, 20 },
        .{ "legend_2_i", 6, 171, 40, 30 },
        .{ "flexitem_0_c", 1, 1, 100, 200 },
        .{ "flexitem_0_i", 1, 86, 40, 30 },
        .{ "flexitem_1_c", 1, 1, 100, 200 },
        .{ "flexitem_1_i", 1, 171, 40, 30 },
        .{ "griditem_0_c", 1, 1, 300, 200 },
        .{ "griditem_0_i", 1, 86, 40, 30 },
        .{ "griditem_1_c", 1, 1, 300, 200 },
        .{ "griditem_1_i", 1, 171, 40, 30 },
        .{ "li_0_c", 40, 0, 302, 202 },
        .{ "li_0_i", 41, 86, 40, 30 },
        .{ "li_1_c", 40, 0, 302, 202 },
        .{ "li_1_i", 41, 171, 40, 30 },
        .{ "ib_0_c", 0, 0, 302, 202 },
        .{ "ib_0_i", 1, 86, 40, 30 },
        .{ "ib_1_c", 0, 0, 302, 202 },
        .{ "ib_1_i", 1, 171, 40, 30 },
        .{ "absself_0_c", 1, 1, 50, 100 },
        .{ "absself_0_i", 1, 36, 40, 30 },
        .{ "absself_1_c", 1, 1, 50, 100 },
        .{ "absself_1_i", 1, 71, 40, 30 },
        .{ "cell_0_c", 0, 0, 102, 202 },
        .{ "cell_0_i", 1, 1, 40, 30 },
        .{ "cell_0_o", 103, 96, 10, 10 },
        .{ "cell_1_c", 0, 0, 102, 202 },
        .{ "cell_1_i", 1, 86, 40, 30 },
        .{ "cell_1_o", 103, 96, 10, 10 },
        .{ "cell_2_c", 0, 0, 102, 202 },
        .{ "cell_2_i", 1, 171, 40, 30 },
        .{ "cell_2_o", 103, 96, 10, 10 },
        .{ "cell_3_c", 0, 0, 102, 202 },
        .{ "cell_3_i", 1, 1, 40, 30 },
        .{ "cell_3_o", 103, 96, 10, 10 },
        .{ "cell_4_c", 0, 0, 102, 202 },
        .{ "cell_4_i", 1, 1, 40, 30 },
        .{ "cell_4_o", 103, 96, 10, 10 },
        .{ "cell_5_c", 0, 0, 102, 202 },
        .{ "cell_5_i", 1, 86, 40, 30 },
        .{ "cell_5_o", 103, 96, 10, 10 },
        .{ "cell_6_c", 0, 0, 102, 202 },
        .{ "cell_6_i", 1, 171, 40, 30 },
        .{ "cell_6_o", 103, 96, 10, 10 },
        .{ "cell_7_c", 0, 0, 102, 202 },
        .{ "cell_7_i", 1, 1, 40, 30 },
        .{ "cell_7_o", 103, 96, 10, 10 },
        .{ "cell_8_c", 0, 0, 102, 202 },
        .{ "cell_8_i", 1, 171, 40, 30 },
        .{ "cell_8_o", 103, 96, 10, 10 },
        .{ "cell_9_c", 0, 0, 102, 202 },
        .{ "cell_9_i", 1, 86, 40, 30 },
        .{ "cell_9_o", 103, 96, 10, 10 },
        .{ "cell_10_c", 0, 0, 102, 202 },
        .{ "cell_10_i", 1, 171, 40, 30 },
        .{ "cell_10_o", 103, 96, 10, 10 },
        .{ "cell_11_c", 0, 0, 102, 202 },
        .{ "cell_11_i", 1, 171, 40, 30 },
        .{ "cell_11_o", 103, 96, 10, 10 },
        .{ "cell_12_c", 0, 0, 102, 202 },
        .{ "cell_12_i", 1, 1, 40, 30 },
        .{ "cell_12_o", 103, 96, 10, 10 },
        .{ "cell_13_c", 0, 0, 102, 202 },
        .{ "cell_13_i", 1, 86, 40, 30 },
        .{ "cell_13_o", 103, 96, 10, 10 },
        .{ "cell_14_c", 0, 0, 102, 202 },
        .{ "cell_14_i", 1, 1, 40, 30 },
        .{ "cell_14_o", 103, 96, 10, 10 },
        .{ "cellbase_0_c", 0, 0, 102, 102 },
        .{ "cellbase_0_i", 1, 10, 10, 10 },
        .{ "cellbase_0_o", 102, 0, 20, 20 },
        .{ "cellbase_1_c", 0, 0, 102, 102 },
        .{ "cellbase_1_i", 1, 91, 10, 10 },
        .{ "cellbase_1_o", 102, 0, 20, 20 },
        .{ "cellbase_2_c", 0, 0, 102, 102 },
        .{ "cellbase_2_i", 1, 10, 10, 10 },
        .{ "cellbase_2_o", 102, 0, 20, 20 },
        .{ "cellbase_3_c", 0, 0, 102, 102 },
        .{ "cellbase_3_i", 1, 46, 10, 10 },
        .{ "cellbase_3_o", 102, 0, 20, 20 },
        .{ "celldisp_0_c", 0, 0, 302, 202 },
        .{ "celldisp_0_i", 1, 86, 40, 30 },
        .{ "celldisp_1_c", 0, 0, 302, 202 },
        .{ "celldisp_1_i", 1, 171, 40, 30 },
        .{ "lines_0_c", 0, 0, 302, 202 },
        .{ "lines_0_s", 1, 11, 10, 10 },
        .{ "lines_0_t", 11, 1, 20, 20 },
        .{ "lines_1_c", 0, 0, 302, 202 },
        .{ "lines_1_s", 1, 101, 10, 10 },
        .{ "lines_1_t", 11, 91, 20, 20 },
        .{ "lines_2_c", 0, 0, 302, 202 },
        .{ "lines_2_s", 1, 191, 10, 10 },
        .{ "lines_2_t", 11, 181, 20, 20 },
        .{ "lines_3_c", 0, 0, 302, 202 },
        .{ "lines_3_s", 1, 191, 10, 10 },
        .{ "lines_3_t", 11, 181, 20, 20 },
        .{ "abslines_0_c", 0, 0, 302, 202 },
        .{ "abslines_0_s", 1, 1, 10, 10 },
        .{ "abslines_0_a", 11, 1, 10, 10 },
        .{ "abslines_1_c", 0, 0, 302, 202 },
        .{ "abslines_1_s", 1, 96, 10, 10 },
        .{ "abslines_1_a", 11, 96, 10, 10 },
        .{ "abslines_2_c", 0, 0, 302, 202 },
        .{ "abslines_2_s", 1, 191, 10, 10 },
        .{ "abslines_2_a", 11, 191, 10, 10 },
        .{ "floatlines_0_c", 0, 0, 302, 202 },
        .{ "floatlines_0_s", 21, 1, 10, 10 },
        .{ "floatlines_0_f", 1, 1, 20, 40 },
        .{ "floatlines_0_s2", 31, 1, 10, 10 },
        .{ "floatlines_1_c", 0, 0, 302, 202 },
        .{ "floatlines_1_s", 21, 81, 10, 10 },
        .{ "floatlines_1_f", 1, 81, 20, 40 },
        .{ "floatlines_1_s2", 31, 81, 10, 10 },
        .{ "floatlines_2_c", 0, 0, 302, 202 },
        .{ "floatlines_2_s", 21, 161, 10, 10 },
        .{ "floatlines_2_f", 1, 161, 20, 40 },
        .{ "floatlines_2_s2", 31, 161, 10, 10 },
        .{ "ibbase_0_c0", 0, 0, 320, 100 },
        .{ "ibbase_0_x", 0, 10, 10, 10 },
        .{ "ibbase_0_c", 10, 0, 50, 100 },
        .{ "ibbase_0_t", 10, 0, 20, 20 },
        .{ "ibbase_0_z", 60, 10, 10, 10 },
        .{ "ibbase_1_c0", 0, 0, 320, 100 },
        .{ "ibbase_1_x", 0, 50, 10, 10 },
        .{ "ibbase_1_c", 10, 0, 50, 100 },
        .{ "ibbase_1_t", 10, 40, 20, 20 },
        .{ "ibbase_1_z", 60, 50, 10, 10 },
        .{ "ibbase_2_c0", 0, 0, 320, 100 },
        .{ "ibbase_2_x", 0, 90, 10, 10 },
        .{ "ibbase_2_c", 10, 0, 50, 100 },
        .{ "ibbase_2_t", 10, 80, 20, 20 },
        .{ "ibbase_2_z", 60, 90, 10, 10 },
        .{ "csize_0_c", 0, 0, 302, 202 },
        .{ "csize_0_i", 1, 86, 40, 30 },
        .{ "cisize_0_c", 0, 0, 302, 202 },
        .{ "cisize_0_i", 1, 171, 40, 30 },
        .{ "frac_0_c", 0, 0, 302, 202.5 },
        .{ "frac_0_i", 1, 84.59375, 40, 33.296875 },
        .{ "frac_1_c", 0, 0, 302, 202.5 },
        .{ "frac_1_i", 1, 168.203125, 40, 33.296875 },
        .{ "frac_2_c", 0, 0, 302, 202.5 },
        .{ "frac_2_i", 1, 84.59375, 40, 33.296875 },
        .{ "body_0_c", 0, 0, 302, 202 },
        .{ "body_0_p", 1, 96, 300, 10 },
        .{ "body_1_c", 0, 0, 302, 202 },
        .{ "body_1_p", 1, 175, 300, 10 },
        .{ "empty_0_c", 0, 0, 302, 202 },
        .{ "empty_0_after", 0, 202, 60, 20 },
        .{ "details_0_c", 0, 0, 302, 202 },
        .{ "details_0_s", 1, 151, 300, 20 },
        .{ "details_0_i", 1, 171, 40, 30 },
        .{ "button_0_c", 0, 0, 300, 200 },
        .{ "button_0_i", 1, 85, 40, 30 },
        .{ "button_1_c", 0, 0, 300, 200 },
        .{ "button_1_i", 1, 85, 40, 30 },
    };
    var wrong = try mismatches(page, doc, &cases);

    // The scrollers' scroll sizes, at least their padding boxes: Chrome's
    // `scrollWidth` and `scrollHeight`.
    const Scrolled = struct { []const u8, i32, i32 };
    const scrolled = [_]Scrolled{
        .{ "scroll_0_c", 300, 50 },
        .{ "scroll_1_c", 300, 35 },
        .{ "scroll_2_c", 300, 20 },
        .{ "scrollbig_0_c", 300, 200 },
        .{ "scrollbig_1_c", 300, 200 },
        .{ "scrollpad_0_c", 300, 55 },
        .{ "scrollpad_1_c", 300, 40 },
    };
    for (scrolled) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const b = page_mod.scrollerOf(page.root orelse return error.NoBox, n) orelse return error.NoScroller;
        const s = b.scroll.?;
        const got = [2]i32{ @max(s.width, b.width -| b.border[1] -| b.border[3]), @max(s.height, b.height -| b.border[0] -| b.border[2]) };
        for (got, [2]i32{ c[1], c[2] }, [2][]const u8{ "scrollWidth", "scrollHeight" }) |g, want, name| {
            if (g != want * unit) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

const Case = struct { []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's: each
/// element's border box across from the left of its `.w` wrapper and
/// down from its top, in pixels.
fn mismatches(page: *const page_mod.Page, doc: anytype, cases: []const Case) !usize {
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        var up = n.parent;
        const in = outer: while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse continue;
            if (std.mem.eql(u8, v, "w")) break :outer p;
        } else return error.NoWrapper;
        const wb = page.nodeBox(in) orelse return error.NoBox;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const got = [4]i32{ r.x - wb.x, r.y - wb.y, r.width, r.height };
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

test "fieldsets' rendered legends laid out as Chrome 158 lays them out: in the block-start border, the content below, across by their margins and text-align, in columns, vertical writing modes, fixed, least and greatest heights" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } .w { position: relative; width: 400px; display: flow-root; margin: 0 0 4px } .i { width: 40px; height: 30px }</style>
        \\<div class=w><fieldset id=tall_f style="border: 1px solid; padding: 0; margin: 0; width: 300px"><legend id=tall_g style="height: 20px; padding: 0; width: 50px"></legend><div id=tall_i class=i></div></fieldset><div id=tall_after class=i></div></div>
        \\<div class=w><fieldset id=thick_f style="border: 10px solid; padding: 0; margin: 0; width: 300px"><legend id=thick_g style="height: 4px; padding: 0; width: 50px"></legend><div id=thick_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=margins_f style="border: 2px solid; padding: 3px 7px; margin: 0; width: 300px"><legend id=margins_g style="height: 20px; margin: 5px 4px 6px 9px; padding: 0; width: 50px"></legend><div id=margins_i class=i style="margin-top: 8px"></div></fieldset></div>
        \\<div class=w><fieldset id=auto_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=auto_g style="height: 20px; padding: 0; width: 50px; margin-inline: auto"></legend><div id=auto_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=autol_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=autol_g style="height: 20px; padding: 0; width: 50px; margin-left: auto"></legend><div id=autol_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=marg_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=marg_g style="height: 20px; padding: 0; width: 50px; margin-left: 10px; margin-right: 30px; margin-inline-start: auto"></legend></fieldset></div>
        \\<div class=w><fieldset id=wideauto_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 100px"><legend id=wideauto_g style="height: 20px; padding: 0; width: 150px; margin-inline: auto"></legend></fieldset></div>
        \\<div class=w><fieldset id=rtl_f dir=rtl style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=rtl_g style="height: 20px; padding: 0; width: 50px"></legend><div id=rtl_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=aligncenter_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=aligncenter_g align=center style="height: 20px; padding: 0; width: 50px"></legend><div id=aligncenter_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=alignright_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=alignright_g align=right style="height: 20px; padding: 0; width: 50px"></legend><div id=alignright_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=alrtl_f dir=rtl style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=alrtl_g align=left style="height: 20px; padding: 0; width: 50px"></legend></fieldset></div>
        \\<div class=w><fieldset id=ta_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=ta_g style="height: 20px; padding: 0; width: 50px; text-align: center"></legend></fieldset></div>
        \\<div class=w><fieldset id=tr_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=tr_g style="height: 20px; padding: 0; width: 50px; text-align: right"></legend></fieldset></div>
        \\<div class=w><fieldset id=inh_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px; text-align: center"><legend id=inh_g style="height: 20px; padding: 0; width: 50px"></legend></fieldset></div>
        \\<div class=w><fieldset id=tend_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=tend_g style="height: 20px; padding: 0; width: 50px; text-align: end"></legend></fieldset></div>
        \\<div class=w><fieldset id=js_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=js_g style="height: 20px; padding: 0; width: 50px; justify-self: center"></legend></fieldset></div>
        \\<div class=w><fieldset id=shrink_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=shrink_g style="padding: 0; font-size: 0"><span style="display: inline-block; width: 70px; height: 12px"></span></legend><div id=shrink_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=fixed_f style="border: 1px solid; padding: 4px; margin: 0; width: 300px; height: 200px"><legend id=fixed_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fixed_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=fixedbb_f style="box-sizing: border-box; border: 1px solid; padding: 4px; margin: 0; width: 300px; height: 200px"><legend id=fixedbb_g style="height: 20px; padding: 0; width: 50px"></legend><div id=fixedbb_i class=i style="height: 50%"></div></fieldset></div>
        \\<div class=w><fieldset id=minh_f style="border: 2px solid; padding: 0; margin: 0; width: 300px; min-height: 100px"><legend id=minh_g style="height: 20px; padding: 0; width: 50px"></legend><div id=minh_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=float_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=float_g style="float: left; height: 20px; padding: 0; width: 50px"></legend><div id=float_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=abs_f style="position: relative; border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=abs_g style="position: absolute; height: 20px; padding: 0; width: 50px"></legend><div id=abs_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=second_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><div id=second_i class=i></div><legend id=second_g style="height: 20px; padding: 0; width: 50px"></legend></fieldset></div>
        \\<div class=w><fieldset id=two_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=two_g style="height: 20px; padding: 0; width: 50px"></legend><legend id=two_h style="height: 10px; padding: 0; width: 50px"></legend><div id=two_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=cols_f style="border: 2px solid; padding: 0; margin: 0; width: 300px; columns: 2; column-gap: 0"><legend id=cols_g style="height: 20px; padding: 0; width: 50px"></legend><div id=cols_i class=i></div><div id=cols_j class=i></div></fieldset></div>
        \\<div class=w><fieldset id=vrl_f style="writing-mode: vertical-rl; border: 2px solid; padding: 0; margin: 0; height: 200px"><legend id=vrl_g style="width: 20px; padding: 0; height: 50px"></legend><div id=vrl_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=vlr_f style="writing-mode: vertical-lr; border: 2px solid; padding: 0; margin: 0; height: 200px"><legend id=vlr_g style="width: 20px; padding: 0; height: 50px"></legend><div id=vlr_i class=i></div></fieldset></div>
        \\<div class=w><div style="font-size: 0"><span id=ib_x style="display: inline-block; width: 10px; height: 10px"></span><fieldset id=ib_f style="display: inline-block; border: 2px solid; padding: 0; margin: 0; width: 100px"><legend id=ib_g style="height: 20px; padding: 0; width: 50px"></legend><span id=ib_t style="display: inline-block; width: 10px; height: 10px"></span></fieldset></div></div>
        \\<div class=w><fieldset id=mbneg_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=mbneg_g style="height: 20px; padding: 0; width: 50px; margin-bottom: -10px"></legend><div id=mbneg_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=rel_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=rel_g style="position: relative; top: 5px; left: 5px; height: 20px; padding: 0; width: 50px"></legend><div id=rel_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=empty_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=empty_g style="height: 20px; padding: 0; width: 50px"></legend></fieldset></div>
        \\<div class=w><fieldset id=wide_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 100px"><legend id=wide_g style="height: 20px; padding: 0; width: 150px"></legend><div id=wide_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=pct_f style="border: 2px solid; padding: 0 5px; margin: 0; width: 300px"><legend id=pct_g style="height: 20px; padding: 0; width: 50%"></legend><div id=pct_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=lgbfc_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=lgbfc_g style="padding: 0; width: 50px"><div id=lgbfc_k style="margin: 10px 0; height: 10px"></div></legend><div id=lgbfc_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=ibleg_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=ibleg_g style="display: inline-block; width: 30px; height: 20px; padding: 0"></legend><div id=ibleg_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=inleg_f style="border: 2px solid; padding: 0; margin: 0; width: 300px; font-size: 0"><legend id=inleg_g style="display: inline; padding: 0"><span id=inleg_s style="display: inline-block; width: 30px; height: 20px"></span></legend><div id=inleg_i class=i></div></fieldset></div>
        \\<div class=w><fieldset style="display: contents"><legend id=contents_g style="height: 20px; padding: 0; width: 50px"></legend><div id=contents_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=floatin_f style="border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=floatin_g style="height: 20px; padding: 0; width: 50px"></legend><div id=floatin_fl style="float: left; width: 20px; height: 50px"></div><div id=floatin_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=absin_f style="position: relative; border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=absin_g style="height: 20px; padding: 0; width: 50px"></legend><div id=absin_i class=i></div><div id=absin_a class=i style="position: absolute"></div></fieldset></div>
        \\<div class=w><fieldset id=tallfix_f style="height: 30px; border: 20px solid; padding: 7px 0; margin: 0; width: 300px"><legend id=tallfix_g style="height: 160px; padding: 0; width: 50px"></legend><div id=tallfix_i class=i></div></fieldset><div id=tallfix_after class=i></div></div>
        \\<div class=w><fieldset id=tallmax_f style="max-height: 30px; border: 20px solid; padding: 0; margin: 0; width: 300px"><legend id=tallmax_g style="height: 160px; padding: 0; width: 50px"></legend><div id=tallmax_i class=i></div></fieldset><div id=tallmax_after class=i></div></div>
        \\<div class=w><fieldset id=h0_f style="height: 0; border: 1px solid; padding: 0; margin: 0; width: 300px"><legend id=h0_g style="height: 20px; padding: 0; width: 50px"></legend><div id=h0_i class=i></div></fieldset><div id=h0_after class=i></div></div>
        \\<div class=w><fieldset id=acend_f style="border: 2px solid; padding: 0; margin: 0; width: 300px; height: 100px; align-content: end"><legend id=acend_g style="height: 20px; padding: 0; width: 50px"></legend><div id=acend_i class=i></div></fieldset></div>
        \\<div class=w><fieldset id=rcols_f dir=rtl style="border: 2px solid; padding: 0; margin: 0; width: 300px; columns: 2; column-gap: 0"><legend id=rcols_g style="height: 20px; padding: 0; width: 50px"></legend><div id=rcols_i class=i></div><div id=rcols_j class=i></div></fieldset></div>
        \\<div class=w><fieldset id=icols_f style="border: 2px solid; padding: 0; margin: 0; width: 300px; columns: 2; column-gap: 0"><legend id=icols_g style="height: 20px; padding: 0; width: 50px; position: relative; left: 3px"><div id=icols_k style="position: relative; height: 5px"></div></legend><div id=icols_i class=i></div><div id=icols_j class=i></div></fieldset></div>
        \\<div class=w><fieldset id=absins_f style="position: relative; border: 2px solid; padding: 3px; margin: 0; width: 300px"><legend id=absins_g style="height: 20px; padding: 0; width: 50px; margin-bottom: 4px"></legend><div id=absins_i class=i></div><div id=absins_a style="position: absolute; top: 0; left: 0; width: 5px; height: 5px"></div><div id=absins_b style="position: absolute; top: 0; bottom: 0; right: 0; width: 5px"></div><div id=absins_c style="position: absolute; bottom: 0; left: 10px; width: 5px; height: 50%"></div></fieldset></div>
        \\<div class=w><fieldset id=absthick_f style="position: relative; border: 20px solid; padding: 0; margin: 0; width: 300px"><legend id=absthick_g style="height: 4px; padding: 0; width: 50px"></legend><div id=absthick_i class=i></div><div id=absthick_a style="position: absolute; top: 0; left: 0; width: 5px; height: 5px"></div></fieldset></div>
        \\<div class=w><fieldset id=absrel_f style="position: relative; border: 2px solid; padding: 0; margin: 0; width: 300px"><legend id=absrel_g style="height: 20px; padding: 0; width: 50px; position: relative; top: 10px"></legend><div id=absrel_i class=i></div><div id=absrel_a style="position: absolute; top: 0; left: 0; width: 5px; height: 5px"></div></fieldset></div>
        \\<div class=w><fieldset id=absvrl_f style="position: relative; writing-mode: vertical-rl; border: 2px solid; padding: 0; margin: 0; height: 200px"><legend id=absvrl_g style="width: 20px; padding: 0; height: 50px"></legend><div id=absvrl_i class=i></div><div id=absvrl_a style="position: absolute; top: 0; right: 0; width: 5px; height: 5px"></div><div id=absvrl_b style="position: absolute; top: 0; left: 0; width: 5px; height: 5px"></div></fieldset></div>
        \\<div class=w><fieldset id=absfix_f style="position: relative; border: 2px solid; padding: 0; margin: 0; width: 300px; height: 100px"><legend id=absfix_g style="height: 20px; padding: 0; width: 50px"></legend><div id=absfix_a style="position: absolute; bottom: 0; left: 0; width: 5px; top: 0"></div></fieldset></div>
        \\<div class=w><fieldset id=scl_f style="overflow: auto; height: 60px; border: 4px solid; padding: 0; margin: 0; width: 300px"><legend id=scl_g style="height: 20px; padding: 0; width: 50px"></legend><div id=scl_i class=i></div><div id=scl_j class=i></div><div class=i></div></fieldset></div>
        \\<div class=w><fieldset id=lgabs_f style="position: relative; border: 10px solid; padding: 20px; margin: 0; width: 300px"><legend id=lgabs_g style="height: 30px; padding: 0; width: 50px"><span id=lgabs_a style="position: absolute; top: 0; left: 0; width: 6px; height: 6px"></span><span id=lgabs_b style="position: absolute; bottom: 0; right: 0; width: 6px; height: 6px"></span><span id=lgabs_c style="position: absolute; top: 0; left: 0; width: 6px; height: 50%"></span></legend><div id=lgabs_d style="position: absolute; top: 0; left: 0; width: 6px; height: 6px"></div><div id=lgabs_i class=i></div></fieldset></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 600);
    const cases = [_]Case{
        .{ "tall_f", 0, 0, 302, 51 },
        .{ "tall_g", 1, 0, 50, 20 },
        .{ "tall_i", 1, 20, 40, 30 },
        .{ "tall_after", 0, 51, 40, 30 },
        .{ "thick_f", 0, 0, 320, 50 },
        .{ "thick_g", 10, 3, 50, 4 },
        .{ "thick_i", 10, 10, 40, 30 },
        .{ "margins_f", 0, 0, 318, 72 },
        .{ "margins_g", 18, 0, 50, 20 },
        .{ "margins_i", 9, 37, 40, 30 },
        .{ "auto_f", 0, 0, 314, 52 },
        .{ "auto_g", 132, 0, 50, 20 },
        .{ "auto_i", 7, 20, 40, 30 },
        .{ "autol_f", 0, 0, 314, 52 },
        .{ "autol_g", 257, 0, 50, 20 },
        .{ "autol_i", 7, 20, 40, 30 },
        .{ "marg_f", 0, 0, 314, 22 },
        .{ "marg_g", 227, 0, 50, 20 },
        .{ "wideauto_f", 0, 0, 164, 22 },
        .{ "wideauto_g", 7, 0, 150, 20 },
        .{ "rtl_f", 0, 0, 314, 52 },
        .{ "rtl_g", 257, 0, 50, 20 },
        .{ "rtl_i", 267, 20, 40, 30 },
        .{ "aligncenter_f", 0, 0, 314, 52 },
        .{ "aligncenter_g", 132, 0, 50, 20 },
        .{ "aligncenter_i", 7, 20, 40, 30 },
        .{ "alignright_f", 0, 0, 314, 52 },
        .{ "alignright_g", 257, 0, 50, 20 },
        .{ "alignright_i", 7, 20, 40, 30 },
        .{ "alrtl_f", 0, 0, 314, 22 },
        .{ "alrtl_g", 7, 0, 50, 20 },
        .{ "ta_f", 0, 0, 314, 22 },
        .{ "ta_g", 132, 0, 50, 20 },
        .{ "tr_f", 0, 0, 314, 22 },
        .{ "tr_g", 257, 0, 50, 20 },
        .{ "inh_f", 0, 0, 314, 22 },
        .{ "inh_g", 132, 0, 50, 20 },
        .{ "tend_f", 0, 0, 314, 22 },
        .{ "tend_g", 7, 0, 50, 20 },
        .{ "js_f", 0, 0, 314, 22 },
        .{ "js_g", 7, 0, 50, 20 },
        .{ "shrink_f", 0, 0, 314, 44 },
        .{ "shrink_g", 7, 0, 70, 12 },
        .{ "shrink_i", 7, 12, 40, 30 },
        .{ "fixed_f", 0, 0, 310, 210 },
        .{ "fixed_g", 5, 0, 50, 20 },
        .{ "fixed_i", 5, 24, 40, 30 },
        .{ "fixedbb_f", 0, 0, 300, 200 },
        .{ "fixedbb_g", 5, 0, 50, 20 },
        .{ "fixedbb_i", 5, 24, 40, 85.5 },
        .{ "minh_f", 0, 0, 304, 104 },
        .{ "minh_g", 2, 0, 50, 20 },
        .{ "minh_i", 2, 20, 40, 30 },
        .{ "float_f", 0, 0, 304, 34 },
        .{ "float_g", 2, 2, 50, 20 },
        .{ "float_i", 2, 2, 40, 30 },
        .{ "abs_f", 0, 0, 304, 34 },
        .{ "abs_g", 2, 2, 50, 20 },
        .{ "abs_i", 2, 2, 40, 30 },
        .{ "second_f", 0, 0, 304, 52 },
        .{ "second_i", 2, 20, 40, 30 },
        .{ "second_g", 2, 0, 50, 20 },
        .{ "two_f", 0, 0, 304, 62 },
        .{ "two_g", 2, 0, 50, 20 },
        .{ "two_h", 2, 20, 50, 10 },
        .{ "two_i", 2, 30, 40, 30 },
        .{ "cols_f", 0, 0, 304, 52 },
        .{ "cols_g", 2, 0, 50, 20 },
        .{ "cols_i", 2, 20, 40, 30 },
        .{ "cols_j", 152, 20, 40, 30 },
        .{ "vrl_f", 0, 0, 62, 204 },
        .{ "vrl_g", 42, 2, 20, 50 },
        .{ "vrl_i", 2, 2, 40, 30 },
        .{ "vlr_f", 0, 0, 62, 204 },
        .{ "vlr_g", 0, 2, 20, 50 },
        .{ "vlr_i", 20, 2, 40, 30 },
        .{ "ib_x", 0, 20, 10, 10 },
        .{ "ib_f", 10, 0, 104, 32 },
        .{ "ib_g", 12, 0, 50, 20 },
        .{ "ib_t", 12, 20, 10, 10 },
        .{ "mbneg_f", 0, 0, 304, 42 },
        .{ "mbneg_g", 2, 0, 50, 20 },
        .{ "mbneg_i", 2, 10, 40, 30 },
        .{ "rel_f", 0, 0, 304, 52 },
        .{ "rel_g", 7, 5, 50, 20 },
        .{ "rel_i", 2, 20, 40, 30 },
        .{ "empty_f", 0, 0, 304, 22 },
        .{ "empty_g", 2, 0, 50, 20 },
        .{ "wide_f", 0, 0, 164, 52 },
        .{ "wide_g", 7, 0, 150, 20 },
        .{ "wide_i", 7, 20, 40, 30 },
        .{ "pct_f", 0, 0, 314, 52 },
        .{ "pct_g", 7, 0, 150, 20 },
        .{ "pct_i", 7, 20, 40, 30 },
        .{ "lgbfc_f", 0, 0, 304, 62 },
        .{ "lgbfc_g", 2, 0, 50, 30 },
        .{ "lgbfc_k", 2, 10, 50, 10 },
        .{ "lgbfc_i", 2, 30, 40, 30 },
        .{ "ibleg_f", 0, 0, 304, 52 },
        .{ "ibleg_g", 2, 0, 30, 20 },
        .{ "ibleg_i", 2, 20, 40, 30 },
        .{ "inleg_f", 0, 0, 304, 52 },
        .{ "inleg_g", 2, 0, 30, 20 },
        .{ "inleg_s", 2, 0, 30, 20 },
        .{ "inleg_i", 2, 20, 40, 30 },
        .{ "contents_g", 0, 0, 50, 20 },
        .{ "contents_i", 0, 20, 40, 30 },
        .{ "floatin_f", 0, 0, 304, 72 },
        .{ "floatin_g", 2, 0, 50, 20 },
        .{ "floatin_fl", 2, 20, 20, 50 },
        .{ "floatin_i", 2, 20, 40, 30 },
        .{ "absin_f", 0, 0, 304, 52 },
        .{ "absin_g", 2, 0, 50, 20 },
        .{ "absin_i", 2, 20, 40, 30 },
        .{ "absin_a", 2, 50, 40, 30 },
        .{ "tallfix_f", 0, 0, 340, 194 },
        .{ "tallfix_g", 20, 0, 50, 160 },
        .{ "tallfix_i", 20, 167, 40, 30 },
        .{ "tallfix_after", 0, 194, 40, 30 },
        .{ "tallmax_f", 0, 0, 340, 180 },
        .{ "tallmax_g", 20, 0, 50, 160 },
        .{ "tallmax_i", 20, 160, 40, 30 },
        .{ "tallmax_after", 0, 180, 40, 30 },
        .{ "h0_f", 0, 0, 302, 21 },
        .{ "h0_g", 1, 0, 50, 20 },
        .{ "h0_i", 1, 20, 40, 30 },
        .{ "h0_after", 0, 21, 40, 30 },
        .{ "acend_f", 0, 0, 304, 104 },
        .{ "acend_g", 2, 0, 50, 20 },
        .{ "acend_i", 2, 72, 40, 30 },
        // In columns its flow runs right to left in: in the fieldset's
        // border, not moved with the first column.
        .{ "rcols_f", 0, 0, 304, 52 },
        .{ "rcols_g", 252, 0, 50, 20 },
        .{ "rcols_i", 262, 20, 40, 30 },
        .{ "rcols_j", 112, 20, 40, 30 },
        .{ "icols_f", 0, 0, 304, 52 },
        .{ "icols_g", 5, 0, 50, 20 },
        .{ "icols_k", 5, 0, 50, 5 },
        .{ "icols_i", 2, 20, 40, 30 },
        .{ "icols_j", 152, 20, 40, 30 },
        // What is positioned absolutely in a fieldset: in the padding
        // box below its legend, where that reaches below its border -
        // where it stands, not where it is moved to.
        .{ "absins_f", 0, 0, 310, 62 },
        .{ "absins_g", 5, 0, 50, 20 },
        .{ "absins_i", 5, 27, 40, 30 },
        .{ "absins_a", 2, 24, 5, 5 },
        .{ "absins_b", 303, 24, 5, 36 },
        .{ "absins_c", 12, 42, 5, 18 },
        .{ "absthick_f", 0, 0, 340, 70 },
        .{ "absthick_g", 20, 8, 50, 4 },
        .{ "absthick_i", 20, 20, 40, 30 },
        .{ "absthick_a", 20, 20, 5, 5 },
        .{ "absrel_f", 0, 0, 304, 52 },
        .{ "absrel_g", 2, 10, 50, 20 },
        .{ "absrel_i", 2, 20, 40, 30 },
        .{ "absrel_a", 2, 20, 5, 5 },
        .{ "absvrl_f", 0, 0, 62, 204 },
        .{ "absvrl_g", 42, 2, 20, 50 },
        .{ "absvrl_i", 2, 2, 40, 30 },
        .{ "absvrl_a", 37, 2, 5, 5 },
        .{ "absvrl_b", 2, 2, 5, 5 },
        .{ "absfix_f", 0, 0, 304, 104 },
        .{ "absfix_g", 2, 0, 50, 20 },
        .{ "absfix_a", 2, 20, 5, 82 },
        // What is positioned absolutely in the legend: in the
        // fieldset's padding box.
        .{ "lgabs_f", 0, 0, 360, 110 },
        .{ "lgabs_g", 30, 0, 50, 30 },
        .{ "lgabs_a", 10, 10, 6, 6 },
        .{ "lgabs_b", 344, 94, 6, 6 },
        .{ "lgabs_c", 10, 10, 6, 45 },
        .{ "lgabs_d", 10, 30, 6, 6 },
        .{ "lgabs_i", 30, 50, 40, 30 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(page, doc, &cases));
    // Found where it is shown: the legend in columns its flow runs right
    // to left in, in the fieldset's border.
    const legend = tree.findId(doc.public.node, "rcols_g") orelse return error.NoSuchElement;
    const at = page.nodeBox(legend) orelse return error.NoBox;
    const hit = page.hit(at.x +| 10 * unit, at.y +| 10 * unit) orelse return error.NoHit;
    try testing.expectEqual(@as(?*const tree.Node, legend), hit.node);
    // A fieldset that scrolls: its legend neither scrolled nor cut off,
    // its content cut off below it; as far as it scrolls as Chrome has
    // it (46px). Chrome's `elementFromPoint` scrolled 15px down.
    const scl = tree.findId(doc.public.node, "scl_f") orelse return error.NoSuchElement;
    const f = page.nodeBox(scl) orelse return error.NoBox;
    _ = try page.scrollNode(scl, 0, 1000 * unit);
    try testing.expectEqual(@as(i32, 46 * unit), (page.nodeScroll(scl) orelse return error.NoScroller).y);
    _ = try page.scrollNode(scl, 0, 15 * unit);
    const points = [_]struct { i32, i32, []const u8 }{ .{ 10, 10, "scl_g" }, .{ 10, 18, "scl_g" }, .{ 10, 22, "scl_i" }, .{ 60, 10, "scl_f" }, .{ 10, 63, "scl_j" } };
    for (points) |pt| {
        const want = tree.findId(doc.public.node, pt[2]) orelse return error.NoSuchElement;
        const got = page.hit(f.x +| pt[0] * unit, f.y +| pt[1] * unit) orelse return error.NoHit;
        if (got.node != want) {
            std.debug.print("hit at {d}, {d}: not #{s}\n", .{ pt[0], pt[1], pt[2] });
            return error.TestExpectedEqual;
        }
    }
}

test "align-content on a pseudo-element's block and on a details element's content making each a formatting context of its own, beside a float, as Chrome 158 has them" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } #c::before { content: ""; display: block; height: 50px; align-content: end } #d::details-content { display: block; height: 50px; align-content: end }</style>
        \\<div style="width: 300px"><div style="float: left; width: 100px; height: 200px"></div><div id=c></div><details id=d open><summary style="display: block; height: 10px"></summary><div id=k style="height: 10px"></div></details></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 600);
    // Chrome: `::before` 200px wide, beside the float.
    const c = tree.findId(doc.public.node, "c") orelse return error.NoSuchElement;
    const before = beforeOf(page.root orelse return error.NoBox, c) orelse return error.NoBox;
    try testing.expectEqual(@as(i32, 100 * unit), before.x);
    try testing.expectEqual(@as(i32, 200 * unit), before.width);
    // Chrome: #k at 100, 100, 200 by 10.
    const k = tree.findId(doc.public.node, "k") orelse return error.NoSuchElement;
    const r = page.nodeBox(k) orelse return error.NoBox;
    try testing.expectEqual([4]i32{ 100 * unit, 100 * unit, 200 * unit, 10 * unit }, [4]i32{ r.x, r.y, r.width, r.height });
}

/// The `::before` box of element `n`, found from `box` down.
fn beforeOf(box: *const box_mod.Box, n: *const tree.Node) ?*const box_mod.Box {
    if (box.node == n and box.pseudo == .before) return box;
    var c = box.first;
    while (c) |x| : (c = x.next) {
        if (beforeOf(x, n)) |b| return b;
    }
    return null;
}
