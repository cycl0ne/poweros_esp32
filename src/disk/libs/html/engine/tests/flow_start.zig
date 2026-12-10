// SPDX-License-Identifier: MIT
//! `flow-start` and `flow-end` (css.library 1.27, html.library 1.54)
//! laid out as Chrome 158 lays them out - as `flex-start` and
//! `flex-end` -: each scenario four times, `flex-start`, `flow-start`,
//! `flex-end`, `flow-end` (ids `_fs_`, `_ws_`, `_fe_`, `_we_`), held
//! against Chrome's `getBoundingClientRect`s in pixels, across from the
//! left of the item's `.c` container and down from its top. Flex boxes
//! along and across - reversed, wrapped in reverse -, grids' tracks and
//! items, blocks' `justify-self` and `justify-items`, boxes positioned
//! absolutely in flex boxes and in blocks.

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

test "flow-start and flow-end laid out as Chrome 158 lays them out: as flex-start and flex-end, in flex boxes, grids, blocks and boxes positioned absolutely" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } .c { position: relative; width: 300px; height: 200px; border: 1px solid; margin: 0 0 2px }
        \\.i { width: 40px; height: 30px } .j { width: 60px; height: 20px }</style>
        \\<div class=c style="display: flex; justify-content: flex-start"><div id=fr_fs_i class=i></div><div id=fr_fs_j class=j></div></div>
        \\<div class=c style="display: flex; justify-content: flow-start"><div id=fr_ws_i class=i></div><div id=fr_ws_j class=j></div></div>
        \\<div class=c style="display: flex; justify-content: flex-end"><div id=fr_fe_i class=i></div><div id=fr_fe_j class=j></div></div>
        \\<div class=c style="display: flex; justify-content: flow-end"><div id=fr_we_i class=i></div><div id=fr_we_j class=j></div></div>
        \\<div class=c dir=rtl style="display: flex; justify-content: flex-start"><div id=frr_fs_i class=i></div><div id=frr_fs_j class=j></div></div>
        \\<div class=c dir=rtl style="display: flex; justify-content: flow-start"><div id=frr_ws_i class=i></div><div id=frr_ws_j class=j></div></div>
        \\<div class=c dir=rtl style="display: flex; justify-content: flex-end"><div id=frr_fe_i class=i></div><div id=frr_fe_j class=j></div></div>
        \\<div class=c dir=rtl style="display: flex; justify-content: flow-end"><div id=frr_we_i class=i></div><div id=frr_we_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; justify-content: flex-start"><div id=frv_fs_i class=i></div><div id=frv_fs_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; justify-content: flow-start"><div id=frv_ws_i class=i></div><div id=frv_ws_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; justify-content: flex-end"><div id=frv_fe_i class=i></div><div id=frv_fe_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: row-reverse; justify-content: flow-end"><div id=frv_we_i class=i></div><div id=frv_we_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; justify-content: flex-start"><div id=fcr_fs_i class=i></div><div id=fcr_fs_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; justify-content: flow-start"><div id=fcr_ws_i class=i></div><div id=fcr_ws_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; justify-content: flex-end"><div id=fcr_fe_i class=i></div><div id=fcr_fe_j class=j></div></div>
        \\<div class=c style="display: flex; flex-direction: column-reverse; justify-content: flow-end"><div id=fcr_we_i class=i></div><div id=fcr_we_j class=j></div></div>
        \\<div class=c style="display: flex; align-items: flex-start"><div id=fai_fs_i class=i></div><div id=fai_fs_j class=j></div></div>
        \\<div class=c style="display: flex; align-items: flow-start"><div id=fai_ws_i class=i></div><div id=fai_ws_j class=j></div></div>
        \\<div class=c style="display: flex; align-items: flex-end"><div id=fai_fe_i class=i></div><div id=fai_fe_j class=j></div></div>
        \\<div class=c style="display: flex; align-items: flow-end"><div id=fai_we_i class=i></div><div id=fai_we_j class=j></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-items: flex-start"><div id=fwai_fs_i class=i style="height: 10px"></div><div id=fwai_fs_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-items: flow-start"><div id=fwai_ws_i class=i style="height: 10px"></div><div id=fwai_ws_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-items: flex-end"><div id=fwai_fe_i class=i style="height: 10px"></div><div id=fwai_fe_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-items: flow-end"><div id=fwai_we_i class=i style="height: 10px"></div><div id=fwai_we_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=fwas_fs_i class=i style="height: 10px; align-self: flex-start"></div><div id=fwas_fs_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=fwas_ws_i class=i style="height: 10px; align-self: flow-start"></div><div id=fwas_ws_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=fwas_fe_i class=i style="height: 10px; align-self: flex-end"></div><div id=fwas_fe_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=fwas_we_i class=i style="height: 10px; align-self: flow-end"></div><div id=fwas_we_j class=j style="height: 40px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-content: flex-start"><div id=fwac_fs_i class=i style="width: 200px"></div><div id=fwac_fs_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-content: flow-start"><div id=fwac_ws_i class=i style="width: 200px"></div><div id=fwac_ws_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-content: flex-end"><div id=fwac_fe_i class=i style="width: 200px"></div><div id=fwac_fe_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse; align-content: flow-end"><div id=fwac_we_i class=i style="width: 200px"></div><div id=fwac_we_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap; align-content: flex-start"><div id=fac_fs_i class=i style="width: 200px"></div><div id=fac_fs_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap; align-content: flow-start"><div id=fac_ws_i class=i style="width: 200px"></div><div id=fac_ws_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap; align-content: flex-end"><div id=fac_fe_i class=i style="width: 200px"></div><div id=fac_fe_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap; align-content: flow-end"><div id=fac_we_i class=i style="width: 200px"></div><div id=fac_we_j class=j style="width: 200px"></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; align-items: flex-start"><div id=fcrw_fs_i class=i></div><div id=fcrw_fs_j class=j></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; align-items: flow-start"><div id=fcrw_ws_i class=i></div><div id=fcrw_ws_j class=j></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; align-items: flex-end"><div id=fcrw_fe_i class=i></div><div id=fcrw_fe_j class=j></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; align-items: flow-end"><div id=fcrw_we_i class=i></div><div id=fcrw_we_j class=j></div></div>
        \\<div class=c style="display: flex; justify-content: safe flex-start"><div id=fsafe_fs_i class=i style="flex: none; width: 400px"></div></div>
        \\<div class=c style="display: flex; justify-content: safe flow-start"><div id=fsafe_ws_i class=i style="flex: none; width: 400px"></div></div>
        \\<div class=c style="display: flex; justify-content: safe flex-end"><div id=fsafe_fe_i class=i style="flex: none; width: 400px"></div></div>
        \\<div class=c style="display: flex; justify-content: safe flow-end"><div id=fsafe_we_i class=i style="flex: none; width: 400px"></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flex-start; align-content: flex-start"><div id=gc_fs_i class=i></div><div id=gc_fs_j class=j></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flow-start; align-content: flow-start"><div id=gc_ws_i class=i></div><div id=gc_ws_j class=j></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flex-end; align-content: flex-end"><div id=gc_fe_i class=i></div><div id=gc_fe_j class=j></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flow-end; align-content: flow-end"><div id=gc_we_i class=i></div><div id=gc_we_j class=j></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flex-start; align-content: flex-start"><div id=gcr_fs_i class=i></div><div id=gcr_fs_j class=j></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flow-start; align-content: flow-start"><div id=gcr_ws_i class=i></div><div id=gcr_ws_j class=j></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flex-end; align-content: flex-end"><div id=gcr_fe_i class=i></div><div id=gcr_fe_j class=j></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 40px 60px; grid-template-rows: 30px; justify-content: flow-end; align-content: flow-end"><div id=gcr_we_i class=i></div><div id=gcr_we_j class=j></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px; justify-items: flex-start; align-items: flex-start"><div id=gi_fs_i class=i></div><div id=gi_fs_j class=j></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px; justify-items: flow-start; align-items: flow-start"><div id=gi_ws_i class=i></div><div id=gi_ws_j class=j></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px; justify-items: flex-end; align-items: flex-end"><div id=gi_fe_i class=i></div><div id=gi_fe_j class=j></div></div>
        \\<div class=c style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px; justify-items: flow-end; align-items: flow-end"><div id=gi_we_i class=i></div><div id=gi_we_j class=j></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px"><div id=gs_fs_i class=i style="justify-self: flex-start; align-self: flex-start"></div><div id=gs_fs_j class=j style="direction: ltr; justify-self: flex-start; align-self: flex-start"></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px"><div id=gs_ws_i class=i style="justify-self: flow-start; align-self: flow-start"></div><div id=gs_ws_j class=j style="direction: ltr; justify-self: flow-start; align-self: flow-start"></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px"><div id=gs_fe_i class=i style="justify-self: flex-end; align-self: flex-end"></div><div id=gs_fe_j class=j style="direction: ltr; justify-self: flex-end; align-self: flex-end"></div></div>
        \\<div class=c dir=rtl style="display: grid; grid-template-columns: 100px 100px; grid-template-rows: 80px"><div id=gs_we_i class=i style="justify-self: flow-end; align-self: flow-end"></div><div id=gs_we_j class=j style="direction: ltr; justify-self: flow-end; align-self: flow-end"></div></div>
        \\<div class=c><div id=bs_fs_i class=i style="justify-self: flex-start"></div><div id=bs_fs_j class=j dir=rtl style="justify-self: flex-start"></div></div>
        \\<div class=c><div id=bs_ws_i class=i style="justify-self: flow-start"></div><div id=bs_ws_j class=j dir=rtl style="justify-self: flow-start"></div></div>
        \\<div class=c><div id=bs_fe_i class=i style="justify-self: flex-end"></div><div id=bs_fe_j class=j dir=rtl style="justify-self: flex-end"></div></div>
        \\<div class=c><div id=bs_we_i class=i style="justify-self: flow-end"></div><div id=bs_we_j class=j dir=rtl style="justify-self: flow-end"></div></div>
        \\<div class=c style="justify-items: flex-start"><div id=bi_fs_i class=i></div><div id=bi_fs_j class=j dir=rtl></div></div>
        \\<div class=c style="justify-items: flow-start"><div id=bi_ws_i class=i></div><div id=bi_ws_j class=j dir=rtl></div></div>
        \\<div class=c style="justify-items: flex-end"><div id=bi_fe_i class=i></div><div id=bi_fe_j class=j dir=rtl></div></div>
        \\<div class=c style="justify-items: flow-end"><div id=bi_we_i class=i></div><div id=bi_we_j class=j dir=rtl></div></div>
        \\<div class=c dir=rtl><div id=bsr_fs_i class=i style="justify-self: flex-start"></div><div id=bsr_fs_j class=j style="justify-self: flex-start; direction: ltr"></div></div>
        \\<div class=c dir=rtl><div id=bsr_ws_i class=i style="justify-self: flow-start"></div><div id=bsr_ws_j class=j style="justify-self: flow-start; direction: ltr"></div></div>
        \\<div class=c dir=rtl><div id=bsr_fe_i class=i style="justify-self: flex-end"></div><div id=bsr_fe_j class=j style="justify-self: flex-end; direction: ltr"></div></div>
        \\<div class=c dir=rtl><div id=bsr_we_i class=i style="justify-self: flow-end"></div><div id=bsr_we_j class=j style="justify-self: flow-end; direction: ltr"></div></div>
        \\<div class=c style="display: flex; justify-content: flex-start; align-items: flex-start"><div id=xf_fs_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; justify-content: flow-start; align-items: flow-start"><div id=xf_ws_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; justify-content: flex-end; align-items: flex-end"><div id=xf_fe_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; justify-content: flow-end; align-items: flow-end"><div id=xf_we_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: row-reverse wrap-reverse; justify-content: flex-start; align-items: flex-start"><div id=xfw_fs_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: row-reverse wrap-reverse; justify-content: flow-start; align-items: flow-start"><div id=xfw_ws_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: row-reverse wrap-reverse; justify-content: flex-end; align-items: flex-end"><div id=xfw_fe_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: row-reverse wrap-reverse; justify-content: flow-end; align-items: flow-end"><div id=xfw_we_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; justify-content: flex-start; align-items: flex-start"><div id=xfc_fs_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; justify-content: flow-start; align-items: flow-start"><div id=xfc_ws_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; justify-content: flex-end; align-items: flex-end"><div id=xfc_fe_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-flow: column-reverse wrap-reverse; justify-content: flow-end; align-items: flow-end"><div id=xfc_we_i class=i style="position: absolute"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=xfs_fs_i class=i style="position: absolute; align-self: flex-start"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=xfs_ws_i class=i style="position: absolute; align-self: flow-start"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=xfs_fe_i class=i style="position: absolute; align-self: flex-end"></div></div>
        \\<div class=c style="display: flex; flex-wrap: wrap-reverse"><div id=xfs_we_i class=i style="position: absolute; align-self: flow-end"></div></div>
        \\<div class=c><div id=xs_fs_i class=i style="position: absolute; inset: 0; justify-self: flex-start; align-self: flex-start"></div><div id=xs_fs_j class=j dir=rtl style="position: absolute; inset: 0; justify-self: flex-start; align-self: flex-start"></div></div>
        \\<div class=c><div id=xs_ws_i class=i style="position: absolute; inset: 0; justify-self: flow-start; align-self: flow-start"></div><div id=xs_ws_j class=j dir=rtl style="position: absolute; inset: 0; justify-self: flow-start; align-self: flow-start"></div></div>
        \\<div class=c><div id=xs_fe_i class=i style="position: absolute; inset: 0; justify-self: flex-end; align-self: flex-end"></div><div id=xs_fe_j class=j dir=rtl style="position: absolute; inset: 0; justify-self: flex-end; align-self: flex-end"></div></div>
        \\<div class=c><div id=xs_we_i class=i style="position: absolute; inset: 0; justify-self: flow-end; align-self: flow-end"></div><div id=xs_we_j class=j dir=rtl style="position: absolute; inset: 0; justify-self: flow-end; align-self: flow-end"></div></div>
        \\<div class=c><div style="height: 50px"></div><div id=xb_fs_i class=i style="position: absolute; justify-self: flex-start; align-self: flex-start"></div></div>
        \\<div class=c><div style="height: 50px"></div><div id=xb_ws_i class=i style="position: absolute; justify-self: flow-start; align-self: flow-start"></div></div>
        \\<div class=c><div style="height: 50px"></div><div id=xb_fe_i class=i style="position: absolute; justify-self: flex-end; align-self: flex-end"></div></div>
        \\<div class=c><div style="height: 50px"></div><div id=xb_we_i class=i style="position: absolute; justify-self: flow-end; align-self: flow-end"></div></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(1000, 600);

    const Case = struct { []const u8, f64, f64, f64, f64 };
    const cases = [_]Case{
        .{ "fr_fs_i", 1, 1, 40, 30 },
        .{ "fr_fs_j", 41, 1, 60, 20 },
        .{ "fr_ws_i", 1, 1, 40, 30 },
        .{ "fr_ws_j", 41, 1, 60, 20 },
        .{ "fr_fe_i", 201, 1, 40, 30 },
        .{ "fr_fe_j", 241, 1, 60, 20 },
        .{ "fr_we_i", 201, 1, 40, 30 },
        .{ "fr_we_j", 241, 1, 60, 20 },
        .{ "frr_fs_i", 261, 1, 40, 30 },
        .{ "frr_fs_j", 201, 1, 60, 20 },
        .{ "frr_ws_i", 261, 1, 40, 30 },
        .{ "frr_ws_j", 201, 1, 60, 20 },
        .{ "frr_fe_i", 61, 1, 40, 30 },
        .{ "frr_fe_j", 1, 1, 60, 20 },
        .{ "frr_we_i", 61, 1, 40, 30 },
        .{ "frr_we_j", 1, 1, 60, 20 },
        .{ "frv_fs_i", 261, 1, 40, 30 },
        .{ "frv_fs_j", 201, 1, 60, 20 },
        .{ "frv_ws_i", 261, 1, 40, 30 },
        .{ "frv_ws_j", 201, 1, 60, 20 },
        .{ "frv_fe_i", 61, 1, 40, 30 },
        .{ "frv_fe_j", 1, 1, 60, 20 },
        .{ "frv_we_i", 61, 1, 40, 30 },
        .{ "frv_we_j", 1, 1, 60, 20 },
        .{ "fcr_fs_i", 1, 171, 40, 30 },
        .{ "fcr_fs_j", 1, 151, 60, 20 },
        .{ "fcr_ws_i", 1, 171, 40, 30 },
        .{ "fcr_ws_j", 1, 151, 60, 20 },
        .{ "fcr_fe_i", 1, 21, 40, 30 },
        .{ "fcr_fe_j", 1, 1, 60, 20 },
        .{ "fcr_we_i", 1, 21, 40, 30 },
        .{ "fcr_we_j", 1, 1, 60, 20 },
        .{ "fai_fs_i", 1, 1, 40, 30 },
        .{ "fai_fs_j", 41, 1, 60, 20 },
        .{ "fai_ws_i", 1, 1, 40, 30 },
        .{ "fai_ws_j", 41, 1, 60, 20 },
        .{ "fai_fe_i", 1, 171, 40, 30 },
        .{ "fai_fe_j", 41, 181, 60, 20 },
        .{ "fai_we_i", 1, 171, 40, 30 },
        .{ "fai_we_j", 41, 181, 60, 20 },
        .{ "fwai_fs_i", 1, 191, 40, 10 },
        .{ "fwai_fs_j", 41, 161, 60, 40 },
        .{ "fwai_ws_i", 1, 191, 40, 10 },
        .{ "fwai_ws_j", 41, 161, 60, 40 },
        .{ "fwai_fe_i", 1, 1, 40, 10 },
        .{ "fwai_fe_j", 41, 1, 60, 40 },
        .{ "fwai_we_i", 1, 1, 40, 10 },
        .{ "fwai_we_j", 41, 1, 60, 40 },
        .{ "fwas_fs_i", 1, 191, 40, 10 },
        .{ "fwas_fs_j", 41, 161, 60, 40 },
        .{ "fwas_ws_i", 1, 191, 40, 10 },
        .{ "fwas_ws_j", 41, 161, 60, 40 },
        .{ "fwas_fe_i", 1, 1, 40, 10 },
        .{ "fwas_fe_j", 41, 161, 60, 40 },
        .{ "fwas_we_i", 1, 1, 40, 10 },
        .{ "fwas_we_j", 41, 161, 60, 40 },
        .{ "fwac_fs_i", 1, 171, 200, 30 },
        .{ "fwac_fs_j", 1, 151, 200, 20 },
        .{ "fwac_ws_i", 1, 171, 200, 30 },
        .{ "fwac_ws_j", 1, 151, 200, 20 },
        .{ "fwac_fe_i", 1, 21, 200, 30 },
        .{ "fwac_fe_j", 1, 1, 200, 20 },
        .{ "fwac_we_i", 1, 21, 200, 30 },
        .{ "fwac_we_j", 1, 1, 200, 20 },
        .{ "fac_fs_i", 1, 1, 200, 30 },
        .{ "fac_fs_j", 1, 31, 200, 20 },
        .{ "fac_ws_i", 1, 1, 200, 30 },
        .{ "fac_ws_j", 1, 31, 200, 20 },
        .{ "fac_fe_i", 1, 151, 200, 30 },
        .{ "fac_fe_j", 1, 181, 200, 20 },
        .{ "fac_we_i", 1, 151, 200, 30 },
        .{ "fac_we_j", 1, 181, 200, 20 },
        .{ "fcrw_fs_i", 261, 171, 40, 30 },
        .{ "fcrw_fs_j", 241, 151, 60, 20 },
        .{ "fcrw_ws_i", 261, 171, 40, 30 },
        .{ "fcrw_ws_j", 241, 151, 60, 20 },
        .{ "fcrw_fe_i", 1, 171, 40, 30 },
        .{ "fcrw_fe_j", 1, 151, 60, 20 },
        .{ "fcrw_we_i", 1, 171, 40, 30 },
        .{ "fcrw_we_j", 1, 151, 60, 20 },
        .{ "fsafe_fs_i", 1, 1, 400, 30 },
        .{ "fsafe_ws_i", 1, 1, 400, 30 },
        .{ "fsafe_fe_i", 1, 1, 400, 30 },
        .{ "fsafe_we_i", 1, 1, 400, 30 },
        .{ "gc_fs_i", 1, 1, 40, 30 },
        .{ "gc_fs_j", 41, 1, 60, 20 },
        .{ "gc_ws_i", 1, 1, 40, 30 },
        .{ "gc_ws_j", 41, 1, 60, 20 },
        .{ "gc_fe_i", 201, 171, 40, 30 },
        .{ "gc_fe_j", 241, 171, 60, 20 },
        .{ "gc_we_i", 201, 171, 40, 30 },
        .{ "gc_we_j", 241, 171, 60, 20 },
        .{ "gcr_fs_i", 261, 1, 40, 30 },
        .{ "gcr_fs_j", 201, 1, 60, 20 },
        .{ "gcr_ws_i", 261, 1, 40, 30 },
        .{ "gcr_ws_j", 201, 1, 60, 20 },
        .{ "gcr_fe_i", 61, 171, 40, 30 },
        .{ "gcr_fe_j", 1, 171, 60, 20 },
        .{ "gcr_we_i", 61, 171, 40, 30 },
        .{ "gcr_we_j", 1, 171, 60, 20 },
        .{ "gi_fs_i", 1, 1, 40, 30 },
        .{ "gi_fs_j", 101, 1, 60, 20 },
        .{ "gi_ws_i", 1, 1, 40, 30 },
        .{ "gi_ws_j", 101, 1, 60, 20 },
        .{ "gi_fe_i", 61, 51, 40, 30 },
        .{ "gi_fe_j", 141, 61, 60, 20 },
        .{ "gi_we_i", 61, 51, 40, 30 },
        .{ "gi_we_j", 141, 61, 60, 20 },
        .{ "gs_fs_i", 261, 1, 40, 30 },
        .{ "gs_fs_j", 141, 1, 60, 20 },
        .{ "gs_ws_i", 261, 1, 40, 30 },
        .{ "gs_ws_j", 141, 1, 60, 20 },
        .{ "gs_fe_i", 201, 51, 40, 30 },
        .{ "gs_fe_j", 101, 61, 60, 20 },
        .{ "gs_we_i", 201, 51, 40, 30 },
        .{ "gs_we_j", 101, 61, 60, 20 },
        .{ "bs_fs_i", 1, 1, 40, 30 },
        .{ "bs_fs_j", 1, 31, 60, 20 },
        .{ "bs_ws_i", 1, 1, 40, 30 },
        .{ "bs_ws_j", 1, 31, 60, 20 },
        .{ "bs_fe_i", 261, 1, 40, 30 },
        .{ "bs_fe_j", 241, 31, 60, 20 },
        .{ "bs_we_i", 261, 1, 40, 30 },
        .{ "bs_we_j", 241, 31, 60, 20 },
        .{ "bi_fs_i", 1, 1, 40, 30 },
        .{ "bi_fs_j", 1, 31, 60, 20 },
        .{ "bi_ws_i", 1, 1, 40, 30 },
        .{ "bi_ws_j", 1, 31, 60, 20 },
        .{ "bi_fe_i", 261, 1, 40, 30 },
        .{ "bi_fe_j", 241, 31, 60, 20 },
        .{ "bi_we_i", 261, 1, 40, 30 },
        .{ "bi_we_j", 241, 31, 60, 20 },
        .{ "bsr_fs_i", 261, 1, 40, 30 },
        .{ "bsr_fs_j", 241, 31, 60, 20 },
        .{ "bsr_ws_i", 261, 1, 40, 30 },
        .{ "bsr_ws_j", 241, 31, 60, 20 },
        .{ "bsr_fe_i", 1, 1, 40, 30 },
        .{ "bsr_fe_j", 1, 31, 60, 20 },
        .{ "bsr_we_i", 1, 1, 40, 30 },
        .{ "bsr_we_j", 1, 31, 60, 20 },
        .{ "xf_fs_i", 1, 1, 40, 30 },
        .{ "xf_ws_i", 1, 1, 40, 30 },
        .{ "xf_fe_i", 261, 171, 40, 30 },
        .{ "xf_we_i", 261, 171, 40, 30 },
        .{ "xfw_fs_i", 261, 171, 40, 30 },
        .{ "xfw_ws_i", 261, 171, 40, 30 },
        .{ "xfw_fe_i", 1, 1, 40, 30 },
        .{ "xfw_we_i", 1, 1, 40, 30 },
        .{ "xfc_fs_i", 261, 171, 40, 30 },
        .{ "xfc_ws_i", 261, 171, 40, 30 },
        .{ "xfc_fe_i", 1, 1, 40, 30 },
        .{ "xfc_we_i", 1, 1, 40, 30 },
        .{ "xfs_fs_i", 1, 171, 40, 30 },
        .{ "xfs_ws_i", 1, 171, 40, 30 },
        .{ "xfs_fe_i", 1, 1, 40, 30 },
        .{ "xfs_we_i", 1, 1, 40, 30 },
        .{ "xs_fs_i", 1, 1, 40, 30 },
        .{ "xs_fs_j", 1, 1, 60, 20 },
        .{ "xs_ws_i", 1, 1, 40, 30 },
        .{ "xs_ws_j", 1, 1, 60, 20 },
        .{ "xs_fe_i", 261, 171, 40, 30 },
        .{ "xs_fe_j", 241, 181, 60, 20 },
        .{ "xs_we_i", 261, 171, 40, 30 },
        .{ "xs_we_j", 241, 181, 60, 20 },
        .{ "xb_fs_i", 1, 51, 40, 30 },
        .{ "xb_ws_i", 1, 51, 40, 30 },
        .{ "xb_fe_i", 261, 21, 40, 30 },
        .{ "xb_we_i", 261, 21, 40, 30 },
    };
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        var up = n.parent;
        const in = outer: while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse continue;
            if (std.mem.eql(u8, v, "c")) break :outer p;
        } else return error.NoContainer;
        const cb = page.nodeBox(in) orelse return error.NoBox;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const got = [4]i32{ r.x - cb.x, r.y - cb.y, r.width, r.height };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[1], c[2], c[3], c[4] }, names) |g, want, name| {
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}
