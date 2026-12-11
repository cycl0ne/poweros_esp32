// SPDX-License-Identifier: MIT
//! The order a stacking context's content is painted in, and what is
//! found at a point of it, as Chrome 158 has them (html.library 1.56):
//! a block that begins a formatting context of its own - `display:
//! flow-root`, `overflow` other than `visible`, a table, a fieldset, a
//! multi-column container, a flex container, a button, a field, a
//! canvas - painted in its stacking context's phases as the blocks in
//! the flow are, its background with theirs, its lines over all of
//! them, its outline with theirs over all; a flex item, an inline block
//! and a float painted whole, all of its phases at once. Each case a
//! block S overlapped by a later block B (negative margin) - and, the
//! second, overlapping an earlier block P -, each with a float (F,
//! magenta), a block (C, orange) and inline blocks (I, lime; Y,
//! yellow); the third the outlines (O, green). At each point Chrome's
//! colour on top and its `elementFromPoint` - the line boxes first, a
//! later block's before an earlier one's inline block though that is
//! painted over it, then the floats, then the blocks' backgrounds, the
//! later first. Scroll bars painted with their box's background and
//! found before the lines, the scroll corner with the background. A
//! line box found from where what is on it begins to where it ends.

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
const Node = tree.Node;

const order_html =
    \\<!DOCTYPE html><html><head><meta charset=utf-8><style>
    \\body { margin: 0; font: 20px/1 sans-serif }
    \\.w { width: 260px; height: 60px; padding-top: 10px; margin-bottom: 20px }
    \\.S { width: 240px; height: 40px; background: rgb(255, 0, 0); font-size: 0; color: transparent }
    \\.B { width: 240px; height: 40px; margin-top: -30px; background: rgb(0, 0, 255); font-size: 0; padding-top: 20px; box-sizing: border-box }
    \\.J { display: inline-block; width: 20px; height: 40px; margin-left: 120px; background: rgb(0, 255, 0); vertical-align: top }
    \\.P { width: 240px; height: 40px; background: rgb(128, 128, 128); font-size: 0 }
    \\.Ss { padding-top: 20px; box-sizing: border-box }
    \\.F { float: left; width: 30px; height: 40px; background: rgb(255, 0, 255) }
    \\.C { width: 40px; height: 40px; margin-left: 100px; margin-bottom: -40px; background: rgb(255, 170, 0) }
    \\.I { display: inline-block; width: 40px; height: 40px; background: rgb(0, 255, 0); vertical-align: top }
    \\.Y { display: inline-block; width: 20px; height: 20px; margin-left: 80px; background: rgb(255, 255, 0); vertical-align: top }
    \\.O { outline: 4px solid rgb(0, 128, 0) }
    \\.Oi { outline: 4px solid rgb(0, 128, 0); outline-offset: -8px }
    \\.e { display: inline-block; width: 1px; height: 1px }
    \\</style></head><body>
    \\<div class=w id=plain_1><div id=plain_a class="S" style="; margin: 0"><div id=plain_aF class=F></div><div id=plain_aC class=C></div><span id=plain_aI class=I></span><span id=plain_aJ class=J></span></div><div id=plain_b class=B><span id=plain_bY class=Y></span></div></div>
    \\<div class=w id=plain_2><div id=plain_p class=P><div id=plain_pC class=C></div><span id=plain_pI class=I></span><span id=plain_pJ class=J></span></div><div id=plain_s class="S Ss" style="; margin: -30px 0 0"><span id=plain_sY class=Y></span></div></div>
    \\<div class=w id=plain_3><div id=plain_o class="S O" style="; margin: 0"><div id=plain_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=plain_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=plain_obY></span></div></div>
    \\<div class=w id=flowroot_1><div id=flowroot_a class="S" style="display: flow-root; margin: 0"><div id=flowroot_aF class=F></div><div id=flowroot_aC class=C></div><span id=flowroot_aI class=I></span><span id=flowroot_aJ class=J></span></div><div id=flowroot_b class=B><span id=flowroot_bY class=Y></span></div></div>
    \\<div class=w id=flowroot_2><div id=flowroot_p class=P><div id=flowroot_pC class=C></div><span id=flowroot_pI class=I></span><span id=flowroot_pJ class=J></span></div><div id=flowroot_s class="S Ss" style="display: flow-root; margin: -30px 0 0"><span id=flowroot_sY class=Y></span></div></div>
    \\<div class=w id=flowroot_3><div id=flowroot_o class="S O" style="display: flow-root; margin: 0"><div id=flowroot_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=flowroot_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=flowroot_obY></span></div></div>
    \\<div class=w id=hidden_1><div id=hidden_a class="S" style="overflow: hidden; margin: 0"><div id=hidden_aF class=F></div><div id=hidden_aC class=C></div><span id=hidden_aI class=I></span><span id=hidden_aJ class=J></span></div><div id=hidden_b class=B><span id=hidden_bY class=Y></span></div></div>
    \\<div class=w id=hidden_2><div id=hidden_p class=P><div id=hidden_pC class=C></div><span id=hidden_pI class=I></span><span id=hidden_pJ class=J></span></div><div id=hidden_s class="S Ss" style="overflow: hidden; margin: -30px 0 0"><span id=hidden_sY class=Y></span></div></div>
    \\<div class=w id=hidden_3><div id=hidden_o class="S O" style="overflow: hidden; margin: 0"><div id=hidden_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=hidden_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=hidden_obY></span></div></div>
    \\<div class=w id=table_1><div id=table_a class="S" style="display: table; margin: 0"><div id=table_aF class=F></div><div id=table_aC class=C></div><span id=table_aI class=I></span><span id=table_aJ class=J></span></div><div id=table_b class=B><span id=table_bY class=Y></span></div></div>
    \\<div class=w id=table_2><div id=table_p class=P><div id=table_pC class=C></div><span id=table_pI class=I></span><span id=table_pJ class=J></span></div><div id=table_s class="S Ss" style="display: table; margin: -30px 0 0"><span id=table_sY class=Y></span></div></div>
    \\<div class=w id=table_3><div id=table_o class="S O" style="display: table; margin: 0"><div id=table_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=table_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=table_obY></span></div></div>
    \\<div class=w id=fieldset_1><fieldset id=fieldset_a class="S" style="padding: 0; border: 0; min-width: 0; margin: 0"><div id=fieldset_aF class=F></div><div id=fieldset_aC class=C></div><span id=fieldset_aI class=I></span><span id=fieldset_aJ class=J></span></fieldset><div id=fieldset_b class=B><span id=fieldset_bY class=Y></span></div></div>
    \\<div class=w id=fieldset_2><div id=fieldset_p class=P><div id=fieldset_pC class=C></div><span id=fieldset_pI class=I></span><span id=fieldset_pJ class=J></span></div><fieldset id=fieldset_s class="S Ss" style="padding: 0; border: 0; min-width: 0; margin: -30px 0 0"><span id=fieldset_sY class=Y></span></fieldset></div>
    \\<div class=w id=fieldset_3><fieldset id=fieldset_o class="S O" style="padding: 0; border: 0; min-width: 0; margin: 0"><div id=fieldset_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></fieldset><div id=fieldset_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=fieldset_obY></span></div></div>
    \\<div class=w id=multicol_1><div id=multicol_a class="S" style="columns: 1; margin: 0"><div id=multicol_aF class=F></div><div id=multicol_aC class=C></div><span id=multicol_aI class=I></span><span id=multicol_aJ class=J></span></div><div id=multicol_b class=B><span id=multicol_bY class=Y></span></div></div>
    \\<div class=w id=multicol_2><div id=multicol_p class=P><div id=multicol_pC class=C></div><span id=multicol_pI class=I></span><span id=multicol_pJ class=J></span></div><div id=multicol_s class="S Ss" style="columns: 1; margin: -30px 0 0"><span id=multicol_sY class=Y></span></div></div>
    \\<div class=w id=multicol_3><div id=multicol_o class="S O" style="columns: 1; margin: 0"><div id=multicol_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=multicol_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=multicol_obY></span></div></div>
    \\<div class=w id=flex_1><div id=flex_a class="S" style="display: flex; margin: 0"><div id=flex_aF class=F></div><div id=flex_aC class=C></div><span id=flex_aI class=I></span><span id=flex_aJ class=J></span></div><div id=flex_b class=B><span id=flex_bY class=Y></span></div></div>
    \\<div class=w id=flex_2><div id=flex_p class=P><div id=flex_pC class=C></div><span id=flex_pI class=I></span><span id=flex_pJ class=J></span></div><div id=flex_s class="S Ss" style="display: flex; margin: -30px 0 0"><span id=flex_sY class=Y></span></div></div>
    \\<div class=w id=flex_3><div id=flex_o class="S O" style="display: flex; margin: 0"><div id=flex_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=flex_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=flex_obY></span></div></div>
    \\<div class=w id=button_1><button id=button_a class="S" style="display: block; padding: 0; border: 0; text-align: left; margin: 0"><div id=button_aF class=F></div><div id=button_aC class=C></div><span id=button_aI class=I></span><span id=button_aJ class=J></span></button><div id=button_b class=B><span id=button_bY class=Y></span></div></div>
    \\<div class=w id=button_2><div id=button_p class=P><div id=button_pC class=C></div><span id=button_pI class=I></span><span id=button_pJ class=J></span></div><button id=button_s class="S Ss" style="display: block; padding: 0; border: 0; text-align: left; margin: -30px 0 0"><span id=button_sY class=Y></span></button></div>
    \\<div class=w id=button_3><button id=button_o class="S O" style="display: block; padding: 0; border: 0; text-align: left; margin: 0"><div id=button_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></button><div id=button_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=button_obY></span></div></div>
    \\<div class=w id=inlineblock_1><div style="font-size: 0"><div id=inlineblock_a class="S" style="display: inline-block; vertical-align: top; margin: 0"><div id=inlineblock_aF class=F></div><div id=inlineblock_aC class=C></div><span id=inlineblock_aI class=I></span><span id=inlineblock_aJ class=J></span></div></div><div id=inlineblock_b class=B><span id=inlineblock_bY class=Y></span></div></div>
    \\<div class=w id=inlineblock_2><div id=inlineblock_p class=P><div id=inlineblock_pC class=C></div><span id=inlineblock_pI class=I></span><span id=inlineblock_pJ class=J></span></div><div style="font-size: 0; margin-top: -30px"><div id=inlineblock_s class="S" style="display: inline-block; vertical-align: top; margin: 0"><span id=inlineblock_sY class=Y></span></div></div></div>
    \\<div class=w id=inlineblock_3><div style="font-size: 0"><div id=inlineblock_o class="S O" style="display: inline-block; vertical-align: top; margin: 0"><div id=inlineblock_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div></div><div id=inlineblock_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=inlineblock_obY></span></div></div>
    \\<div class=w id=float_1><div id=float_a class="S" style="float: left; margin: 0"><div id=float_aF class=F></div><div id=float_aC class=C></div><span id=float_aI class=I></span><span id=float_aJ class=J></span></div><div id=float_b class=B><span id=float_bY class=Y></span></div></div>
    \\<div class=w id=float_2><div id=float_p class=P><div id=float_pC class=C></div><span id=float_pI class=I></span><span id=float_pJ class=J></span></div><div id=float_s class="S Ss" style="float: left; margin: -30px 0 0"><span id=float_sY class=Y></span></div></div>
    \\<div class=w id=float_3><div id=float_o class="S O" style="float: left; margin: 0"><div id=float_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=float_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=float_obY></span></div></div>
    \\<div class=w id=flexitem_1 style="display: flex; flex-direction: column"><div id=flexitem_a class="S" style="; margin: 0"><div id=flexitem_aF class=F></div><div id=flexitem_aC class=C></div><span id=flexitem_aI class=I></span><span id=flexitem_aJ class=J></span></div><div id=flexitem_b class=B><span id=flexitem_bY class=Y></span></div></div>
    \\<div class=w id=flexitem_2 style="display: flex; flex-direction: column"><div id=flexitem_p class=P><div id=flexitem_pC class=C></div><span id=flexitem_pI class=I></span><span id=flexitem_pJ class=J></span></div><div id=flexitem_s class="S Ss" style="; margin: -30px 0 0"><span id=flexitem_sY class=Y></span></div></div>
    \\<div class=w id=flexitem_3><div id=flexitem_o class="S O" style="; margin: 0"><div id=flexitem_oC class="C Oi" style="margin-left: 160px; height: 36px"></div></div><div id=flexitem_ob class=B style="margin-top: -40px; height: 50px; padding: 0"><span class=Y style="width: 240px; height: 50px; margin: 0" id=flexitem_obY></span></div></div>
    \\<div class=w id=canvas_1><canvas id=canvas_a class="S" style="display: block; margin: 0" width=240 height=40></canvas><div id=canvas_b class=B><span id=canvas_bY class=Y></span></div></div>
    \\<div class=w id=canvas_2><div id=canvas_p class=P><div id=canvas_pC class=C></div><span id=canvas_pI class=I></span><span id=canvas_pJ class=J></span></div><canvas id=canvas_s class="S Ss" style="display: block; margin: -30px 0 0" width=240 height=40></canvas></div>
    \\<div class=w id=input_1><input id=input_a class="S" style="display: block; padding: 0; border: 0; box-sizing: border-box; margin: 0"><div id=input_b class=B><span id=input_bY class=Y></span></div></div>
    \\<div class=w id=input_2><div id=input_p class=P><div id=input_pC class=C></div><span id=input_pI class=I></span><span id=input_pJ class=J></span></div><input id=input_s class="S Ss" style="display: block; padding: 0; border: 0; box-sizing: border-box; margin: -30px 0 0"></div>
    \\</body></html>
;

/// Chrome 158's colour on top at a point of `order_html` - S red, B
/// blue, P grey, F magenta, C orange, I lime, Y yellow, O green, W
/// white - and what `elementFromPoint` finds there: its `id`, or its
/// tag.
const order_chrome = [_]struct { i32, i32, u8, []const u8 }{
    .{ 15, 30, 'F', "plain_aF" },         .{ 50, 30, 'I', "plain_aI" },           .{ 120, 30, 'B', "plain_a" },
    .{ 200, 30, 'I', "plain_aJ" },        .{ 225, 30, 'B', "plain_b" },           .{ 15, 45, 'F', "plain_aF" },
    .{ 50, 45, 'I', "plain_b" },          .{ 120, 45, 'Y', "plain_bY" },          .{ 200, 45, 'I', "plain_aJ" },
    .{ 90, 45, 'B', "plain_b" },          .{ 225, 45, 'B', "plain_b" },           .{ 20, 120, 'I', "plain_pI" },
    .{ 120, 120, 'S', "plain_p" },        .{ 170, 120, 'I', "plain_pJ" },         .{ 225, 120, 'S', "plain_s" },
    .{ 20, 135, 'I', "plain_s" },         .{ 120, 135, 'S', "plain_p" },          .{ 170, 135, 'I', "plain_pJ" },
    .{ 90, 135, 'Y', "plain_sY" },        .{ 225, 135, 'S', "plain_s" },          .{ 120, 232, 'O', "plain_obY" },
    .{ 166, 208, 'O', "plain_obY" },      .{ 15, 300, 'F', "flowroot_aF" },       .{ 50, 300, 'I', "flowroot_aI" },
    .{ 120, 300, 'B', "flowroot_a" },     .{ 200, 300, 'I', "flowroot_aJ" },      .{ 225, 300, 'B', "flowroot_b" },
    .{ 15, 315, 'F', "flowroot_b" },      .{ 50, 315, 'I', "flowroot_b" },        .{ 120, 315, 'B', "flowroot_a" },
    .{ 200, 315, 'I', "flowroot_aJ" },    .{ 90, 315, 'Y', "flowroot_bY" },       .{ 225, 315, 'B', "flowroot_b" },
    .{ 20, 390, 'I', "flowroot_pI" },     .{ 120, 390, 'S', "flowroot_p" },       .{ 170, 390, 'I', "flowroot_pJ" },
    .{ 225, 390, 'S', "flowroot_s" },     .{ 20, 405, 'I', "flowroot_s" },        .{ 120, 405, 'S', "flowroot_p" },
    .{ 170, 405, 'I', "flowroot_pJ" },    .{ 90, 405, 'Y', "flowroot_sY" },       .{ 225, 405, 'S', "flowroot_s" },
    .{ 120, 502, 'O', "flowroot_obY" },   .{ 166, 478, 'O', "flowroot_obY" },     .{ 15, 570, 'F', "hidden_aF" },
    .{ 50, 570, 'I', "hidden_aI" },       .{ 120, 570, 'B', "hidden_a" },         .{ 200, 570, 'I', "hidden_aJ" },
    .{ 225, 570, 'B', "hidden_b" },       .{ 15, 585, 'F', "hidden_b" },          .{ 50, 585, 'I', "hidden_b" },
    .{ 120, 585, 'B', "hidden_a" },       .{ 200, 585, 'I', "hidden_aJ" },        .{ 90, 585, 'Y', "hidden_bY" },
    .{ 225, 585, 'B', "hidden_b" },       .{ 20, 660, 'I', "hidden_pI" },         .{ 120, 660, 'S', "hidden_p" },
    .{ 170, 660, 'I', "hidden_pJ" },      .{ 225, 660, 'S', "hidden_s" },         .{ 20, 675, 'I', "hidden_s" },
    .{ 120, 675, 'S', "hidden_p" },       .{ 170, 675, 'I', "hidden_pJ" },        .{ 90, 675, 'Y', "hidden_sY" },
    .{ 225, 675, 'S', "hidden_s" },       .{ 120, 772, 'O', "hidden_obY" },       .{ 166, 748, 'O', "hidden_obY" },
    .{ 15, 840, 'F', "table_aF" },        .{ 50, 840, 'I', "table_aI" },          .{ 120, 840, 'B', "table_a" },
    .{ 200, 840, 'I', "table_aJ" },       .{ 225, 840, 'B', "table_b" },          .{ 15, 855, 'F', "table_b" },
    .{ 50, 855, 'I', "table_b" },         .{ 120, 855, 'B', "table_a" },          .{ 200, 855, 'I', "table_aJ" },
    .{ 90, 855, 'Y', "table_bY" },        .{ 225, 855, 'B', "table_b" },          .{ 20, 930, 'I', "table_pI" },
    .{ 120, 930, 'S', "table_p" },        .{ 170, 930, 'I', "table_pJ" },         .{ 225, 930, 'S', "table_s" },
    .{ 20, 945, 'I', "table_s" },         .{ 120, 945, 'S', "table_p" },          .{ 170, 945, 'I', "table_pJ" },
    .{ 90, 945, 'Y', "table_sY" },        .{ 225, 945, 'S', "table_s" },          .{ 120, 1042, 'O', "table_obY" },
    .{ 166, 1018, 'O', "table_obY" },     .{ 15, 1110, 'F', "fieldset_aF" },      .{ 50, 1110, 'I', "fieldset_aI" },
    .{ 120, 1110, 'B', "fieldset_a" },    .{ 200, 1110, 'I', "fieldset_aJ" },     .{ 225, 1110, 'B', "fieldset_b" },
    .{ 15, 1125, 'F', "fieldset_b" },     .{ 50, 1125, 'I', "fieldset_b" },       .{ 120, 1125, 'B', "fieldset_a" },
    .{ 200, 1125, 'I', "fieldset_aJ" },   .{ 90, 1125, 'Y', "fieldset_bY" },      .{ 225, 1125, 'B', "fieldset_b" },
    .{ 20, 1200, 'I', "fieldset_s" },     .{ 120, 1200, 'S', "fieldset_p" },      .{ 170, 1200, 'I', "fieldset_pJ" },
    .{ 225, 1200, 'S', "fieldset_s" },    .{ 20, 1215, 'I', "fieldset_pI" },      .{ 120, 1215, 'S', "fieldset_p" },
    .{ 170, 1215, 'I', "fieldset_pJ" },   .{ 90, 1215, 'S', "fieldset_p" },       .{ 225, 1215, 'S', "fieldset_s" },
    .{ 120, 1312, 'O', "fieldset_obY" },  .{ 166, 1288, 'O', "fieldset_obY" },    .{ 15, 1380, 'F', "multicol_aF" },
    .{ 50, 1380, 'I', "multicol_aI" },    .{ 120, 1380, 'B', "multicol_a" },      .{ 200, 1380, 'I', "multicol_aJ" },
    .{ 225, 1380, 'B', "multicol_b" },    .{ 15, 1395, 'F', "multicol_b" },       .{ 50, 1395, 'I', "multicol_b" },
    .{ 120, 1395, 'B', "multicol_a" },    .{ 200, 1395, 'I', "multicol_aJ" },     .{ 90, 1395, 'Y', "multicol_bY" },
    .{ 225, 1395, 'B', "multicol_b" },    .{ 20, 1470, 'I', "multicol_pI" },      .{ 120, 1470, 'S', "multicol_p" },
    .{ 170, 1470, 'I', "multicol_pJ" },   .{ 225, 1470, 'S', "multicol_s" },      .{ 20, 1485, 'I', "multicol_s" },
    .{ 120, 1485, 'S', "multicol_p" },    .{ 170, 1485, 'I', "multicol_pJ" },     .{ 90, 1485, 'Y', "multicol_sY" },
    .{ 225, 1485, 'S', "multicol_s" },    .{ 120, 1582, 'O', "multicol_obY" },    .{ 166, 1558, 'O', "multicol_obY" },
    .{ 2, 1650, 'F', "flex_aF" },         .{ 114, 1650, 'I', "flex_aI" },         .{ 108, 1650, 'C', "flex_aC" },
    .{ 238, 1650, 'I', "flex_aJ" },       .{ 225, 1650, 'B', "flex_b" },          .{ 2, 1665, 'F', "flex_b" },
    .{ 114, 1665, 'I', "flex_aI" },       .{ 108, 1665, 'C', "flex_aC" },         .{ 238, 1665, 'I', "flex_aJ" },
    .{ 90, 1665, 'Y', "flex_bY" },        .{ 225, 1665, 'B', "flex_b" },          .{ 20, 1740, 'I', "flex_pI" },
    .{ 120, 1740, 'S', "flex_p" },        .{ 170, 1740, 'I', "flex_pJ" },         .{ 225, 1740, 'S', "flex_s" },
    .{ 20, 1755, 'I', "flex_pI" },        .{ 120, 1755, 'S', "flex_p" },          .{ 170, 1755, 'I', "flex_pJ" },
    .{ 90, 1755, 'Y', "flex_sY" },        .{ 225, 1755, 'S', "flex_s" },          .{ 120, 1852, 'O', "flex_obY" },
    .{ 166, 1828, 'Y', "flex_obY" },      .{ 15, 1920, 'F', "button_aF" },        .{ 50, 1920, 'I', "button_aI" },
    .{ 120, 1920, 'B', "button_a" },      .{ 200, 1920, 'I', "button_aJ" },       .{ 225, 1920, 'B', "button_b" },
    .{ 15, 1935, 'F', "button_b" },       .{ 50, 1935, 'I', "button_b" },         .{ 120, 1935, 'B', "button_a" },
    .{ 200, 1935, 'I', "button_aJ" },     .{ 90, 1935, 'Y', "button_bY" },        .{ 225, 1935, 'B', "button_b" },
    .{ 20, 2010, 'I', "button_s" },       .{ 120, 2010, 'S', "button_p" },        .{ 170, 2010, 'I', "button_pJ" },
    .{ 225, 2010, 'S', "button_s" },      .{ 20, 2025, 'I', "button_s" },         .{ 120, 2025, 'S', "button_p" },
    .{ 170, 2025, 'I', "button_pJ" },     .{ 90, 2025, 'Y', "button_sY" },        .{ 225, 2025, 'S', "button_s" },
    .{ 120, 2122, 'O', "button_obY" },    .{ 166, 2118, 'O', "button_obY" },      .{ 15, 2190, 'F', "inlineblock_aF" },
    .{ 50, 2190, 'I', "inlineblock_aI" }, .{ 120, 2190, 'C', "inlineblock_a" },   .{ 200, 2190, 'I', "inlineblock_aJ" },
    .{ 225, 2190, 'S', "inlineblock_a" }, .{ 15, 2205, 'F', "inlineblock_b" },    .{ 50, 2205, 'I', "inlineblock_b" },
    .{ 120, 2205, 'C', "inlineblock_a" }, .{ 200, 2205, 'I', "inlineblock_aJ" },  .{ 90, 2205, 'Y', "inlineblock_bY" },
    .{ 225, 2205, 'S', "inlineblock_a" }, .{ 20, 2280, 'S', "inlineblock_s" },    .{ 120, 2280, 'S', "inlineblock_s" },
    .{ 170, 2280, 'S', "inlineblock_s" }, .{ 225, 2280, 'S', "inlineblock_s" },   .{ 20, 2295, 'S', "inlineblock_s" },
    .{ 120, 2295, 'S', "inlineblock_s" }, .{ 170, 2295, 'S', "inlineblock_s" },   .{ 90, 2295, 'S', "inlineblock_s" },
    .{ 225, 2295, 'S', "inlineblock_s" }, .{ 120, 2392, 'Y', "inlineblock_obY" }, .{ 166, 2368, 'Y', "inlineblock_obY" },
    .{ 15, 2460, 'F', "float_aF" },       .{ 50, 2460, 'I', "float_aI" },         .{ 120, 2460, 'C', "float_a" },
    .{ 200, 2460, 'I', "float_aJ" },      .{ 225, 2460, 'S', "float_a" },         .{ 15, 2475, 'F', "float_aF" },
    .{ 50, 2475, 'I', "float_aI" },       .{ 120, 2475, 'C', "float_a" },         .{ 200, 2475, 'I', "float_aJ" },
    .{ 90, 2475, 'S', "float_a" },        .{ 225, 2475, 'S', "float_a" },         .{ 20, 2550, 'I', "float_pI" },
    .{ 120, 2550, 'S', "float_p" },       .{ 170, 2550, 'I', "float_pJ" },        .{ 225, 2550, 'S', "float_s" },
    .{ 20, 2565, 'I', "float_pI" },       .{ 120, 2565, 'S', "float_p" },         .{ 170, 2565, 'I', "float_pJ" },
    .{ 90, 2565, 'Y', "float_p" },        .{ 225, 2565, 'S', "float_s" },         .{ 120, 2662, 'Y', "float_obY" },
    .{ 166, 2638, 'O', "float_oC" },      .{ 15, 2730, 'B', "flexitem_b" },       .{ 50, 2730, 'B', "flexitem_b" },
    .{ 120, 2730, 'B', "flexitem_b" },    .{ 200, 2730, 'B', "flexitem_b" },      .{ 225, 2730, 'B', "flexitem_b" },
    .{ 15, 2745, 'B', "flexitem_b" },     .{ 50, 2745, 'B', "flexitem_b" },       .{ 120, 2745, 'B', "flexitem_b" },
    .{ 200, 2745, 'B', "flexitem_b" },    .{ 90, 2745, 'Y', "flexitem_bY" },      .{ 225, 2745, 'B', "flexitem_b" },
    .{ 20, 2820, 'S', "flexitem_s" },     .{ 120, 2820, 'S', "flexitem_s" },      .{ 170, 2820, 'S', "flexitem_s" },
    .{ 225, 2820, 'S', "flexitem_s" },    .{ 20, 2835, 'S', "flexitem_s" },       .{ 120, 2835, 'S', "flexitem_s" },
    .{ 170, 2835, 'S', "flexitem_s" },    .{ 90, 2835, 'Y', "flexitem_sY" },      .{ 225, 2835, 'S', "flexitem_s" },
    .{ 120, 2932, 'O', "flexitem_obY" },  .{ 166, 2908, 'O', "flexitem_obY" },    .{ 225, 3000, 'B', "canvas_a" },
    .{ 90, 3015, 'Y', "canvas_bY" },      .{ 225, 3015, 'B', "canvas_a" },        .{ 20, 3090, 'I', "canvas_s" },
    .{ 120, 3090, 'S', "canvas_s" },      .{ 170, 3090, 'I', "canvas_s" },        .{ 225, 3090, 'S', "canvas_s" },
    .{ 20, 3105, 'I', "canvas_s" },       .{ 120, 3105, 'S', "canvas_s" },        .{ 170, 3105, 'I', "canvas_s" },
    .{ 90, 3105, 'S', "canvas_s" },       .{ 225, 3105, 'S', "canvas_s" },        .{ 225, 3180, 'B', "input_b" },
    .{ 90, 3195, 'Y', "input_bY" },       .{ 225, 3195, 'B', "input_b" },         .{ 20, 3270, 'I', "input_pI" },
    .{ 120, 3270, 'S', "input_p" },       .{ 170, 3270, 'I', "input_pJ" },        .{ 225, 3270, 'S', "input_s" },
    .{ 20, 3285, 'I', "input_pI" },       .{ 120, 3285, 'S', "input_p" },         .{ 170, 3285, 'I', "input_pJ" },
    .{ 90, 3285, 'S', "input_p" },        .{ 225, 3285, 'S', "input_s" },
};

const bars_html =
    \\<!DOCTYPE html><style>body { margin: 0 } .w { width: 260px; height: 60px; padding-top: 10px; margin-bottom: 20px }
    \\.S { width: 240px; height: 40px; background: rgb(255, 0, 0); font-size: 0 } .B { width: 240px; height: 40px; margin-top: -30px; background: rgb(0, 0, 255) }
    \\.P { width: 240px; height: 40px; background: rgb(128, 128, 128); font-size: 0 } .I { display: inline-block; width: 240px; height: 40px; background: rgb(0, 255, 0); vertical-align: top }
    \\.tall { height: 200px; width: 10px }</style>
    \\<div class=w><div id=a1 class=S style="overflow: auto"><div class=tall></div></div><div class=B id=b1></div></div>
    \\<div class=w><div id=p2 class=P><span class=I id=i2></span></div><div id=a2 class=S style="overflow: auto; margin-top: -30px"><div class=tall></div></div></div>
    \\<div class=w><div id=a3 class=S style="overflow: scroll"></div><div class=B id=b3></div></div>
    \\<div class=w><div id=p4 class=P><span class=I id=i4></span></div><div id=a4 class=S style="overflow: scroll; margin-top: -30px"></div></div>
    \\<div class=w><div id=a5 class=S style="overflow: auto; resize: both"><div class=tall></div></div><div class=B id=b5></div></div>
;

/// Chrome 158 at points of `bars_html`, its bars classic, 15 wide: on
/// each box's vertical bar - at its corner where it has two -, and
/// inside it.
const bars_chrome = [_]struct { i32, i32, u8, []const u8 }{
    .{ 233, 35, 'B', "a1" },
    .{ 50, 35, 'B', "b1" },
    .{ 233, 135, 'I', "a2" },
    .{ 50, 135, 'I', "i2" },
    .{ 233, 215, 'B', "b3" },
    .{ 50, 215, 'B', "a3" },
    .{ 233, 315, 'I', "i4" },
    .{ 50, 315, 'I', "a4" },
    .{ 233, 395, 'B', "a5" },
    .{ 50, 395, 'B', "b5" },
};

const lines_html =
    \\<!DOCTYPE html><style>body { margin: 0 } .A { height: 40px; font-size: 0 } .I { display: inline-block; width: 40px; height: 40px; background: rgb(0,255,0) }
    \\.B { height: 40px; margin-top: -40px; font-size: 0; width: 300px } .Y { display: inline-block; width: 20px; height: 20px; background: rgb(255,255,0) }</style>
    \\<div class=A id=a1><span class=I id=i1></span></div><div class=B id=b1 style="text-align: center"><span class=Y id=y1></span></div>
    \\<div style="height: 20px"></div>
    \\<div class=A id=a2><span class=I id=i2></span></div><div class=B id=b2 style="text-indent: 100px"><span class=Y id=y2></span></div>
    \\<div style="height: 20px"></div>
    \\<div class=A id=a3><span class=I id=i3></span><span class=I id=j3 style="margin-left: 200px"></span></div><div class=B id=b3 style="text-align: right"><span class=Y id=y3></span></div>
    \\<div style="height: 20px"></div>
    \\<div class=A id=a4><span class=I id=i4></span></div><div class=B id=b4 style="direction: rtl"><span class=Y id=y4></span></div>
;

/// Chrome 158 at points of `lines_html`: a later block's line box found
/// only from where what is on it begins - after its `text-indent`, where
/// `text-align` puts it - to where it ends, an earlier block's inline
/// block found beside it.
const lines_chrome = [_]struct { i32, i32, u8, []const u8 }{
    .{ 20, 10, 'I', "i1" },  .{ 20, 30, 'I', "i1" },   .{ 20, 70, 'I', "i2" },  .{ 20, 90, 'I', "i2" },
    .{ 20, 130, 'I', "i3" }, .{ 220, 130, 'W', "a3" }, .{ 20, 190, 'I', "i4" }, .{ 20, 210, 'I', "i4" },
};

/// The colour on top at the pixel (`x`, `y`) of a page's display list:
/// the last rectangle filled over it within the clips it is in, named
/// as `order_chrome` names it.
fn colourAt(page: *page_mod.Page, x: i32, y: i32) u8 {
    const px = x * unit + unit / 2;
    const py = y * unit + unit / 2;
    var shut: [1024]bool = undefined;
    var depth: usize = 0;
    var closed: usize = 0;
    var found: u32 = 0xFFFFFFFF;
    for (page.display.items()) |item| {
        const in = px >= item.x and py >= item.y and px < item.x +| item.width and py < item.y +| item.height;
        switch (item.kind) {
            .clip => {
                shut[depth] = !in;
                if (!in) closed += 1;
                depth += 1;
            },
            .unclip => {
                depth -= 1;
                if (shut[depth]) closed -= 1;
            },
            .rect => if (in and closed == 0 and item.colour >> 24 == 0xFF) {
                found = item.colour;
            },
            else => {},
        }
    }
    const names = [_]struct { u32, u8 }{
        .{ 0xFFFF0000, 'S' }, .{ 0xFF0000FF, 'B' }, .{ 0xFF808080, 'P' }, .{ 0xFFFF00FF, 'F' }, .{ 0xFFFFAA00, 'C' },
        .{ 0xFF00FF00, 'I' }, .{ 0xFFFFFF00, 'Y' }, .{ 0xFF008000, 'O' }, .{ 0xFFFFFFFF, 'W' },
    };
    for (names) |n| {
        if (n[0] == found) return n[1];
    }
    return '?';
}

/// What Chrome's `elementFromPoint` says is at a point: the element's
/// `id`, or its tag.
fn named(found: ?*const Node, buffer: []u8) []const u8 {
    const n = found orelse return "none";
    if (tree.attributeValue(n, "id")) |id| return id;
    const name = tree.nameOf(n);
    return std.ascii.upperString(buffer[0..@min(buffer.len, name.len)], name[0..@min(buffer.len, name.len)]);
}

/// How many of `chrome`'s points of `html`, laid out `width` by
/// `height`, are not Chrome's: each printed.
fn wrongIn(html: []const u8, width: u32, height: u32, chrome: []const struct { i32, i32, u8, []const u8 }) !usize {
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
    try page.layOut(width, height);
    var wrong: usize = 0;
    for (chrome) |at| {
        const colour = colourAt(page, at[0], at[1]);
        var buffer: [16]u8 = undefined;
        const hit = page.hit(at[0] * unit, at[1] * unit);
        const got = named(if (hit) |h| h.node else null, &buffer);
        if (colour != at[2] or !std.mem.eql(u8, got, at[3])) {
            std.debug.print("at {d},{d}: {c} {s}, Chrome {c} {s}\n", .{ at[0], at[1], colour, got, at[2], at[3] });
            wrong += 1;
        }
    }
    return wrong;
}

test "paint order (1.56): a block beginning a formatting context of its own painted in its stacking context's phases - its background under a later block's, its lines over it, its outline over all -, a flex item, an inline block and a float painted whole; what is at a point found as Chrome 158 finds it, the lines first, then the floats, then the backgrounds" {
    try testing.expectEqual(@as(usize, 0), try wrongIn(order_html, 400, 3400, &order_chrome));
}

test "scroll bars (1.56): painted with their box's background, under a later block's and an earlier block's lines; found before the lines, but for the scroll corner, found with the box's background" {
    try testing.expectEqual(@as(usize, 0), try wrongIn(bars_html, 400, 500, &bars_chrome));
}

test "line boxes (1.56): found from where what is on them begins to where it ends, not across the whole line, as Chrome 158 finds them" {
    try testing.expectEqual(@as(usize, 0), try wrongIn(lines_html, 400, 300, &lines_chrome));
}

test "outlines (1.56): those of boxes nested each within the clips of those around them drawn within each clip once, the display list growing with the boxes, not with how deep each is" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    var html: std.ArrayList(u8) = .empty;
    defer html.deinit(testing.allocator);
    const depth = 200;
    try html.appendSlice(testing.allocator, "<!DOCTYPE html><style>body { margin: 0 } div { overflow: hidden; outline: 1px solid rgb(0, 128, 0); padding: 1px }</style>");
    for (0..depth) |_| try html.appendSlice(testing.allocator, "<div>");
    try html.appendSlice(testing.allocator, "x");
    for (0..depth) |_| try html.appendSlice(testing.allocator, "</div>");
    const doc = (try parse.parse(memory_mod.test_memory, html.items, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    try testing.expect(page.display.len < 40 * depth);
    // Each still drawn within the clips of the boxes around it: the
    // innermost's outline, inside its parent's padding box, shown.
    try testing.expectEqual(@as(u8, 'O'), colourAt(page, depth - 2, depth + 4));
}
