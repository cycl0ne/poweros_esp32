// SPDX-License-Identifier: MIT
//! Boxes of sizes past what 32 bits of 64ths hold - `padding:
//! 99999999px` and the like - laid out without overflowing: their
//! sizes and places add up saturating, as Blink's `LayoutUnit`s do.
//! Each page is laid out, painted, hit at points near and far, its
//! scrollers scrolled as far as they go, laid out again narrower and
//! asked where its probe is.

const std = @import("std");
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const most = std.math.maxInt(i32);
const least = std.math.minInt(i32);

fn layOut(html: []const u8, width: u32) !void {
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(width, 600);
    const probe = tree.findId(doc.public.node, "probe") orelse return error.NoSuchElement;
    // Hit near and far, scrolled as far as may be each way.
    const points = [_][2]i32{ .{ 10 * seam.unit, 10 * seam.unit }, .{ most / 2, most / 2 }, .{ most, most }, .{ least, least }, .{ -most / 2, 300 * seam.unit } };
    for (points) |p| _ = page.hit(p[0], p[1]);
    _ = page.nodeScroll(null);
    _ = page.nodeScroll(probe);
    _ = try page.reveal(probe);
    _ = try page.scrollNode(probe, most, most);
    _ = try page.scrollNode(null, most, most);
    for (points) |p| {
        _ = page.hit(p[0], p[1]);
        _ = try page.scrollTarget(p[0], p[1], most, least);
        _ = try page.scrollTarget(p[0], p[1], least, most);
    }
    _ = try page.scrollNode(probe, least, least);
    // Laid out again at another width, and asked what is where.
    try page.layOut(width / 3, 600);
    _ = page.nodeBox(probe);
    _ = page.hit(5 * seam.unit, 5 * seam.unit);
}

const values = [_][]const u8{ "99999999px", "-99999999px", "3.4e38px", "-3.4e38px", "1e9%" };

fn each(comptime shapes: anytype) !void {
    inline for (shapes) |shape| {
        for (values) |v| {
            var buffer: [8192]u8 = undefined;
            const html = try std.fmt.bufPrint(&buffer, "<!DOCTYPE html><body style=\"margin: 0\">" ++ shape, .{v});
            layOut(html, 800) catch |err| {
                std.debug.print("{s}\n", .{html});
                return err;
            };
        }
    }
}

test "boxes of huge paddings, margins, borders and widths - a block, an inline block, a float, a table cell, one positioned absolutely, beside floats, right to left, moved by -webkit-center and justify-self - laid out and painted without overflowing" {
    try each(.{
        \\<div id=probe style="padding: {0s}">x</div><div style="padding-left: {0s}; padding-right: {0s}"><div style="width: 10px">y</div></div>
        ,
        \\<div id=probe style="margin: {0s}">x</div><div style="margin-left: {0s}; margin-right: {0s}; width: 10px">y</div><div style="margin: 0 {0s}"><p>z</p></div>
        ,
        \\<div id=probe style="border: {0s} solid; border-left-width: {0s}">x</div><div style="width: {0s}; min-width: {0s}">y</div><div style="max-width: {0s}; width: max-content">z</div>
        ,
        \\<span id=probe style="display: inline-block; padding: {0s}; margin: {0s}">x</span> <span style="display: inline-block; width: {0s}">y</span> <span style="padding: {0s}; margin: {0s}">z</span>
        ,
        \\<div id=probe style="float: left; padding: {0s}; margin: {0s}">x</div><div style="float: right; width: {0s}">y</div><div style="overflow: hidden; margin-left: {0s}">z</div><div style="display: flow-root; padding: {0s}">w</div>
        ,
        \\<table><tr><td id=probe style="padding: {0s}">x</td><td style="width: {0s}; border: {0s} solid">y</td></tr></table><table style="width: {0s}; margin: {0s}; border-spacing: {0s}"><tr><td>z</td></tr></table>
        ,
        \\<div style="position: relative"><div id=probe style="position: absolute; left: {0s}; right: {0s}; padding: {0s}; margin: {0s}">x</div><div style="position: absolute; width: {0s}; justify-self: center; left: 0; right: 0">y</div></div>
        ,
        \\<div dir=rtl><div id=probe style="padding: {0s}; margin: {0s}; justify-self: end">x</div><div style="display: inline-block; margin-right: {0s}">y</div></div>
        ,
        \\<div style="text-align: -webkit-center"><div id=probe style="width: {0s}; margin-left: {0s}">y</div><div style="justify-self: center; padding: {0s}">z</div></div>
        ,
        \\<div style="width: 100px"><span id=probe style="padding: 0 {0s}; margin: 0 {0s}; border-right: {0s} solid">x y z</span><img style="width: {0s}; height: {0s}"></div><ul><li style="padding: {0s}; text-indent: {0s}">w</li></ul>
        ,
        \\<div style="position: relative"><div id=probe style="position: absolute; padding: {0s}; justify-self: center">x</div><span style="position: absolute; top: {0s}; margin-left: {0s}; justify-self: end">y</span></div>
        ,
        \\<div id=probe style="overflow: auto; width: 100px; height: 100px"><div style="width: {0s}; height: {0s}; margin: {0s}">x</div></div><div style="overflow: scroll; height: 50px; padding: {0s}"><div style="position: sticky; top: {0s}; left: {0s}">y</div></div>
        ,
        \\<div id=probe style="transform: translate({0s}, {0s}); position: relative; left: {0s}; top: {0s}">x</div><div style="transform: translateX({0s}) scale(3.4e38)">y</div><div style="position: fixed; right: {0s}; bottom: {0s}; transform: translateY({0s})">z</div>
        ,
        \\<div style="writing-mode: vertical-rl"><div id=probe style="padding: {0s}; margin: {0s}; justify-self: end">x</div><div style="height: {0s}; width: {0s}">y</div><div style="position: absolute; top: {0s}; bottom: {0s}">z</div></div>
        ,
    });
}

test "flex containers and items of huge paddings, margins, borders, gaps, bases and factors - in a row and down a column, wrapped and reversed, inline, right to left and down vertical lines, positioned absolutely in one, moved by insets and transforms, scrolled - laid out and painted without overflowing" {
    try each(.{
        \\<div id=probe style="display: flex; padding: {0s}; margin: {0s}; border: {0s} solid; gap: {0s}"><div style="flex: 1 1 {0s}; margin: {0s}; padding: {0s}">x</div><div style="width: {0s}; min-width: {0s}">y</div><div style="flex-basis: {0s}; max-width: {0s}">z</div></div>
        ,
        \\<div style="display: flex; flex-direction: column; height: {0s}; row-gap: {0s}"><div id=probe style="flex: 1 0 {0s}; height: {0s}; margin: {0s} auto">x</div><div style="flex-grow: 3.4e38; min-height: {0s}">y</div><div style="flex-shrink: 3.4e38; height: {0s}">z</div></div>
        ,
        \\<div style="display: flex; flex-wrap: wrap; width: 300px; gap: {0s} {0s}; align-content: space-between; justify-content: space-around"><div id=probe style="width: {0s}; height: {0s}">x</div><div style="width: 100px; margin: auto; padding: {0s}">y</div><div style="flex: 3.4e38 3.4e38 {0s}">z</div><div style="order: 2147483647; align-self: center; margin-top: {0s}">w</div></div>
        ,
        \\<div dir=rtl style="display: flex; flex-flow: column-reverse wrap; height: 100px; align-items: baseline; justify-content: flex-end"><div id=probe style="height: {0s}; margin: {0s}; padding-top: {0s}">x</div><div style="flex: 1 1 {0s}; width: {0s}">y</div><div style="margin: auto; height: {0s}">z</div></div>
        ,
        \\<span style="display: inline-flex; flex-flow: row-reverse wrap-reverse; align-items: stretch; padding: {0s}; column-gap: {0s}"><span id=probe style="flex: 0 1 {0s}; margin: 0 {0s}; align-self: last baseline">x</span><span style="padding: {0s}; flex-grow: 1">y</span></span> <span style="display: inline-flex; vertical-align: {0s}; height: {0s}">z</span>
        ,
        \\<div style="display: flex; position: relative; justify-content: center; align-items: end; width: {0s}; height: 100px"><div id=probe style="position: absolute; left: {0s}; top: {0s}; width: {0s}; margin: {0s}">x</div><div style="position: absolute; padding: {0s}">y</div><div style="position: absolute; right: {0s}; bottom: {0s}; margin: auto">z</div></div>
        ,
        \\<div style="display: flex; align-items: center; justify-content: space-evenly"><div id=probe style="transform: translate({0s}, {0s}); position: relative; left: {0s}; top: {0s}">x</div><div style="transform: translateX({0s}) scale(3.4e38)">y</div><div style="position: sticky; left: {0s}; margin-left: {0s}">z</div></div>
        ,
        \\<div id=probe style="display: flex; overflow: auto; width: 100px; height: 100px; flex-wrap: wrap"><div style="flex: none; width: {0s}; height: {0s}; margin: {0s}">x</div><div style="flex: 1 1 {0s}">y</div></div><div style="display: flex; flex-direction: column; overflow: scroll; height: 50px; justify-content: end"><div style="height: {0s}; margin-bottom: {0s}">z</div></div>
        ,
        \\<div style="writing-mode: vertical-rl; display: flex; height: {0s}; gap: {0s}"><div id=probe style="flex: 1 1 {0s}; margin: {0s}">x</div><div style="writing-mode: horizontal-tb; width: {0s}; height: {0s}">y</div><div style="flex-basis: {0s}; align-self: stretch">z</div></div>
        ,
        \\<div dir=rtl style="display: flex; flex-wrap: wrap; justify-content: space-between; align-content: stretch; height: {0s}"><div id=probe style="margin-right: {0s}; padding-left: {0s}; flex-basis: {0s}">x</div><div style="margin-left: auto; width: {0s}">y</div></div>
        ,
        \\<div style="display: flex; aspect-ratio: 1"><img id=probe style="flex: 1 1 {0s}; min-width: 0; aspect-ratio: 2; height: {0s}"><canvas style="flex-basis: {0s}; aspect-ratio: 1e30"></canvas><div style="aspect-ratio: 0.0000001; width: {0s}"></div></div>
        ,
    });
}

test "grid containers and items of huge paddings, margins, gaps and track sizes - fixed, fr, minmax, fit-content, auto and repeated tracks, spans, subgrids, items aligned and positioned absolutely, right to left and down vertical lines - laid out and painted without overflowing" {
    try each(.{
        \\<div id=probe style="display: grid; grid-template-columns: {0s} 1fr minmax({0s}, {0s}) auto; grid-template-rows: {0s} auto; gap: {0s}; padding: {0s}"><div style="grid-column: span 2; margin: {0s}">x</div><div style="width: {0s}; height: {0s}">y</div><div style="padding: {0s}">z</div><div>w</div></div>
        ,
        \\<div style="display: grid; grid-template-columns: 1e30fr 3.4e38fr {0s}; grid-auto-rows: minmax({0s}, auto); width: {0s}"><div id=probe style="grid-row: span 3; height: {0s}">x</div><div style="grid-column: 1 / -1; margin-left: {0s}">y</div><div style="justify-self: center; align-self: end; width: {0s}">z</div></div>
        ,
        \\<div style="display: inline-grid; grid-template-columns: repeat(auto-fill, minmax({0s}, 1fr)); grid-auto-flow: dense; justify-content: space-evenly; align-content: center; height: {0s}"><div id=probe style="grid-column: span 1000; min-width: {0s}">x</div><div style="grid-row: 1000 / span 2; margin: {0s}">y</div><div style="justify-self: stretch; min-height: {0s}">z</div></div>
        ,
        \\<div style="display: grid; grid-template-columns: fit-content({0s}) repeat(3, minmax(auto, {0s})) 1fr; grid-template-rows: fit-content({0s}) 0.0000001fr; height: 200px; row-gap: {0s}"><div id=probe style="grid-column: 2 / span 3; padding: {0s}; justify-self: end; align-self: baseline">x</div><div style="grid-row: span 2; width: {0s}">y</div></div>
        ,
        \\<div style="display: grid; position: relative; grid-template: {0s} {0s} / {0s} {0s}"><div id=probe style="position: absolute; grid-area: 2 / 2; left: {0s}; right: {0s}; justify-self: center; align-self: center">x</div><div style="position: absolute; grid-column: 1 / -1; margin: {0s}; top: {0s}">y</div><div style="grid-area: 1 / 1 / 3 / 3; transform: translate({0s}, 1e9%)">z</div></div>
        ,
        \\<div style="display: grid; grid-template-columns: {0s} {0s} {0s}; grid-template-rows: {0s} {0s}"><div style="display: grid; grid-column: span 2; grid-row: span 2; grid-template-columns: subgrid; grid-template-rows: subgrid; column-gap: {0s}; padding: {0s}"><div id=probe style="margin: {0s}">x</div><div style="grid-row: 2; width: {0s}">y</div></div></div>
        ,
        \\<div dir=rtl style="display: grid; grid-template-columns: {0s} {0s}; justify-items: end; justify-content: end"><div id=probe style="margin-right: {0s}; grid-column: 2">x</div><div style="justify-self: left; width: {0s}">y</div></div>
        ,
        \\<div style="writing-mode: vertical-rl; display: grid; grid-template-columns: {0s} 1fr; grid-template-rows: {0s} minmax(0, {0s}); gap: {0s}"><div id=probe style="padding: {0s}; justify-self: end">x</div><div style="writing-mode: horizontal-tb; width: {0s}; align-self: center">y</div></div>
        ,
        \\<div id=probe style="display: grid; overflow: auto; height: 50px; width: 50px; grid-template-columns: {0s}; grid-auto-columns: {0s}; grid-auto-flow: column"><div style="margin: {0s}">y</div><div style="position: sticky; top: {0s}">z</div><div style="grid-column: 5; padding: {0s}">w</div></div>
        ,
        \\<div style="display: grid; grid-template-columns: repeat(auto-fit, {0s}); grid-template-rows: masonry; gap: {0s}"><div id=probe style="height: {0s}">x</div><div>y</div></div><div style="display: grid-lanes; grid-template-columns: {0s} 1fr; gap: {0s}"><div style="height: {0s}">z</div><div style="margin: {0s}">w</div></div>
        ,
    });
}

test "multicol containers of huge gaps, rules, widths, paddings and contents - counted and of a width, filled and balanced, with spanners, right to left and down vertical lines - laid out and painted without overflowing" {
    try each(.{
        \\<div id=probe style="column-count: 3; column-gap: {0s}; column-rule: {0s} solid; padding: {0s}">a b c d<div style="height: {0s}">x</div><p style="margin: {0s}">y</p></div>
        ,
        \\<div style="column-width: {0s}; height: 100px; column-fill: auto"><div id=probe style="height: {0s}; padding: {0s}">x</div><h1 style="column-span: all; margin: {0s}; padding: {0s}">s</h1><div style="height: 300px">z</div></div>
        ,
        \\<div style="columns: 1000 {0s}; width: {0s}; column-gap: {0s}"><div id=probe style="margin-top: {0s}; break-inside: avoid">x</div><div style="break-before: column; height: {0s}">y</div></div>
        ,
        \\<div style="column-count: 2; height: {0s}; column-rule: {0s} double; column-rule-width: {0s}"><div id=probe style="display: inline-block; height: {0s}; width: {0s}">x</div><div style="position: relative; top: {0s}; left: {0s}">y</div><div style="float: left; height: {0s}">z</div></div>
        ,
        \\<div dir=rtl style="columns: 2; column-rule: {0s} double; column-gap: {0s}"><div id=probe style="width: {0s}; margin-right: {0s}">z</div><div style="column-span: all; padding-right: {0s}">s</div><div style="height: {0s}">w</div></div>
        ,
        \\<div style="writing-mode: vertical-rl; column-count: 2; column-gap: {0s}; height: 300px"><div id=probe style="width: {0s}; margin: {0s}">x</div><div style="column-span: all; width: {0s}">s</div></div>
        ,
        \\<div style="position: relative; columns: 3; height: 100px; column-fill: auto"><div style="height: {0s}"></div><div id=probe style="position: absolute; top: {0s}; left: {0s}; height: {0s}">x</div><div style="transform: translate({0s}, {0s})">y</div></div>
        ,
        \\<div id=probe style="columns: 2; overflow: auto; height: 50px; column-gap: {0s}"><div style="height: {0s}; margin: {0s}">x</div></div>
        ,
    });
}

test "flex, grid, multicol and table boxes of huge sizes nested in each other - laid out and painted without overflowing" {
    try each(.{
        \\<table><tr><td><div style="columns: 2; column-gap: {0s}"><div style="display: grid; grid-template-columns: {0s} auto"><div id=probe style="display: flex; gap: {0s}; padding: {0s}"><div style="flex-basis: {0s}">x</div></div></div></div></td></tr></table>
        ,
        \\<div style="display: flex; flex-direction: column"><div style="display: grid; grid-template-rows: {0s}; margin: {0s}"><div id=probe style="display: flex; flex-wrap: wrap; width: {0s}"><span>x</span><table style="width: {0s}"><tr><td style="padding: {0s}">y</td></tr></table></div></div></div>
        ,
        \\<div style="display: grid; grid-template-columns: 1fr {0s}"><div style="columns: 3; column-rule: {0s} solid"><div style="display: flex; flex-direction: column; height: {0s}"><div id=probe style="flex: 1 1 {0s}; margin: {0s}">x</div></div></div></div>
        ,
        \\<div style="display: flex"><table style="margin: {0s}; border-spacing: {0s}"><tr><td style="display: grid; grid-template-columns: {0s}"><div id=probe style="columns: 2; column-width: {0s}">x y</div></td></tr></table><div style="display: grid; flex: 1 1 {0s}; grid-template-columns: minmax({0s}, 1fr)">z</div></div>
        ,
        \\<div dir=rtl style="writing-mode: vertical-rl; display: grid; grid-template-columns: {0s}"><div style="display: flex; flex-wrap: wrap; gap: {0s}"><div id=probe style="columns: 2; column-gap: {0s}; height: {0s}">x</div><div style="flex-basis: {0s}; display: table">y</div></div></div>
        ,
        \\<div style="display: flex; flex-direction: column; overflow: auto; height: 100px"><div style="display: grid; position: relative; grid-template-columns: {0s}"><div id=probe style="position: absolute; inset: {0s}; display: flex; margin: {0s}"><div style="columns: 2; flex-basis: {0s}; transform: translate({0s})">x</div></div></div></div>
        ,
    });
}

test "fieldsets with rendered legends, blocks of align-content and boxes positioned absolutely between insets by align-self and justify-self, of huge sizes - scrolled, in columns, positioned relatively, right to left and down vertical lines, beside floats, table cells - laid out and painted without overflowing" {
    try each(.{
        \\<fieldset id=probe style="overflow: hidden; border: {0s} solid; padding: {0s}"><legend style="width: {0s}; padding: {0s}; margin: {0s}; border: {0s} solid">x</legend>y</fieldset><fieldset style="overflow: auto; height: 50px"><legend style="height: {0s}; margin-bottom: {0s}">x</legend><div style="height: {0s}">y</div></fieldset>
        ,
        \\<fieldset style="writing-mode: vertical-rl; overflow: hidden; border: {0s} solid"><legend id=probe style="width: {0s}; height: {0s}; margin: {0s} auto; position: relative; left: {0s}; top: {0s}">x</legend>y</fieldset><fieldset dir=rtl style="columns: 2; column-gap: {0s}; height: {0s}"><legend style="margin-left: auto; width: {0s}">x</legend><p style="margin: {0s}">y</p></fieldset>
        ,
        \\<div id=probe style="height: {0s}; align-content: center; padding: {0s}"><div style="height: {0s}; margin: {0s}">x</div></div><div style="height: 10px; overflow: auto; align-content: unsafe end"><div style="height: {0s}">y</div></div><div style="columns: 2; height: {0s}; align-content: end; column-fill: auto">z<div style="height: {0s}"></div></div>
        ,
        \\<div style="height: 100px; align-content: space-evenly; position: relative">a<div id=probe style="float: left; height: {0s}; margin-top: {0s}">x</div><span style="position: absolute; top: {0s}">y</span></div><table><tr><td style="align-content: end; height: {0s}; padding: {0s}">z</td><td style="align-content: baseline; vertical-align: {0s}">w</td></tr></table>
        ,
        \\<div style="position: relative; width: {0s}; height: {0s}"><div id=probe style="position: absolute; top: {0s}; bottom: {0s}; left: {0s}; right: {0s}; align-self: center; justify-self: end; margin: {0s}; padding: {0s}">x</div><div style="position: absolute; inset: 0; align-self: unsafe end; justify-self: safe center; height: {0s}; width: {0s}">y</div></div>
        ,
        \\<div style="position: relative; overflow: auto; height: 100px; display: flex; flex-flow: row-reverse wrap-reverse"><div id=probe style="position: absolute; inset: {0s} 0 0 {0s}; align-self: end; justify-self: start; height: {0s}; width: {0s}; margin: {0s}">x</div><img style="position: absolute; inset: 0; align-self: stretch; justify-self: stretch; aspect-ratio: 1; min-height: {0s}; max-width: {0s}"></div>
        ,
        \\<div dir=rtl style="writing-mode: vertical-lr; position: relative; overflow: scroll; height: {0s}"><div id=probe style="position: absolute; inset: {0s}; align-self: self-end; justify-self: self-start; padding: {0s}; writing-mode: horizontal-tb">x</div><table style="position: absolute; inset: 0 {0s}; align-self: stretch; border: {0s} solid"><caption>c</caption><tr><td>t</td></tr></table></div>
        ,
    });
}

test "html.library 1.55's boxes of huge sizes - flex boxes and -webkit-boxes scrolled from their bottom or right, scrolling flex and grid fieldsets, columns a legend is higher than, flow roots broken across them, borders and outlines in every style, collapsed borders, column rules, sticky stacking contexts - laid out and painted without overflowing" {
    try each(.{
        \\<div id=probe style="display: flex; flex-flow: column-reverse wrap-reverse; overflow: auto; height: {0s}; padding: {0s}; border: {0s} solid; gap: {0s}; position: relative"><div style="height: {0s}; margin: {0s}; flex: none">x</div><div style="position: absolute; top: {0s}; height: {0s}">y</div></div><div dir=rtl style="display: flex; flex-direction: row-reverse; overflow: scroll; width: 100px"><div style="width: {0s}; margin-right: {0s}; flex: none">z</div></div>
        ,
        \\<div style="display: -webkit-box; -webkit-box-orient: vertical; -webkit-box-direction: reverse; -webkit-box-pack: justify; -webkit-box-align: center; overflow: auto; height: 100px; width: {0s}"><div id=probe style="-webkit-box-flex: 3; -webkit-box-ordinal-group: 4294967295; height: {0s}; margin: {0s}">x</div>text <b>bold</b><div style="-webkit-box-ordinal-group: 2147483648; width: {0s}">y</div></div><div style="display: -webkit-box; -webkit-box-direction: reverse; overflow: auto; width: 100px">a<span style="padding: {0s}">b</span><div style="width: {0s}">c</div></div>
        ,
        \\<fieldset id=probe style="display: flex; flex-direction: column-reverse; overflow: auto; height: 100px; border: {0s} solid; padding: {0s}"><legend style="height: {0s}; margin-bottom: {0s}">x</legend><div style="height: {0s}">y</div><div>z</div></fieldset><fieldset dir=rtl style="display: grid; overflow: scroll; grid-template-columns: {0s}; scrollbar-gutter: stable both-edges; min-width: min-content"><legend style="width: {0s}; margin-left: {0s}">l</legend>g</fieldset>
        ,
        \\<div style="columns: 3; column-fill: auto; height: 100px; column-gap: {0s}"><fieldset style="position: relative; margin: 0; border: {0s} solid; padding: 0"><legend style="height: {0s}"><div id=probe style="position: absolute; top: {0s}; height: {0s}; width: 100%">x</div><div style="height: 300px"></div></legend><div style="height: {0s}">c</div></fieldset><div style="display: flow-root; height: {0s}; overflow: clip; margin-top: {0s}">f<div style="height: {0s}"></div></div></div>
        ,
        \\<div id=probe style="border: {0s} double red; border-top-style: groove; border-right-style: ridge; border-bottom: {0s} dotted rgba(0,0,0,.5); border-left: {0s} dashed green; border-radius: {0s}; outline: {0s} inset; outline-offset: {0s}; width: {0s}; height: {0s}">x</div><div style="border: {0s} outset; width: 0; height: 0; outline: {0s} groove"></div><hr color=red style="border-width: {0s}">
        ,
        \\<table dir=rtl style="border-collapse: collapse; border: {0s} ridge blue"><tr><td id=probe style="border: {0s} inset red; width: {0s}">a</td><td style="border: {0s} dotted">b</td></tr><tr><td colspan=2 style="border: {0s} double; height: {0s}">c</td></tr></table><table style="border-collapse: collapse; writing-mode: vertical-rl"><tr><td style="border: {0s} groove; padding: {0s}">d</td></tr></table><table style="border-collapse: collapse"><tr><td style="border: {0s} dashed">d</td><td style="border: 3px dotted">e</td></tr></table>
        ,
        \\<div id=probe style="columns: 3; column-rule: {0s} ridge red; column-gap: {0s}; height: {0s}">a b c<div style="height: {0s}"></div></div><div style="columns: 2; column-rule: {0s} dotted; writing-mode: vertical-rl">x y</div><div style="columns: 2; column-rule: 3px dashed; height: {0s}">x y</div>
        ,
        \\<div style="overflow: auto; height: 100px"><div style="position: sticky; top: {0s}; z-index: 2"><div id=probe style="position: relative; top: {0s}; height: {0s}; z-index: 1">x</div></div><div style="height: {0s}"></div></div>
        ,
    });
    // (The lines of a block below boxes as high as a page may be are
    // painted at its saturated top, `paint.lines`.)
    // What is positioned absolutely in columns a legend is higher than,
    // far up inside a container far down: where it is shown, and asked
    // where it is (`paint.spreadOver`, `Finder`).
    try layOut(
        \\<!DOCTYPE html><body style="margin: 0"><div style="padding-top: 1000000000px"><div style="padding-top: 1000000000px">
        \\<div style="columns: 4; column-fill: auto; gap: 0; width: 100px; height: 100px"><fieldset style="position: relative; top: -1000000000px; margin: -1000000000px 0 0; border: none; padding: 0"><legend><div id=probe style="left: 0; top: -1000000000px; margin-top: -1000000000px; position: absolute; width: 100%; height: 120px; background: green"></div><div style="height: 280px"></div></legend></fieldset></div></div></div>
    , 800);
}

test "html.library 1.56's boxes of huge sizes - pictures that cannot be had shown by their grey line, their frame and icon or their text, image buttons likewise, flex rows, grids, tables and floats broken across columns, boxes cloning their decorations and broken before their block-end border in them, outlines within clips, borders shaded from currentcolor - laid out and painted without overflowing" {
    try each(.{
        \\<div style="margin: {0s}; padding: {0s}"><img id=probe style="width: {0s}; height: {0s}; margin: {0s}; padding: {0s}; border: {0s} solid"><img alt="" style="width: {0s}; height: {0s}"><img src="none.png" style="width: {0s}; height: {0s}; border: {0s} solid"></div>
        ,
        \\<div style="position: absolute; left: {0s}; top: {0s}"><img id=probe alt="words" src="none.png" style="width: {0s}; height: 30px; padding: {0s}"><img title="t" style="height: {0s}; aspect-ratio: 1"><input type=image style="width: {0s}; height: {0s}; margin: {0s}"><input type=image alt="a" src="none.png" style="padding: {0s}"></div>
        ,
        \\<div style="columns: 3; column-fill: auto; height: 100px; column-gap: {0s}"><div id=probe style="display: flex; flex-wrap: wrap; gap: {0s}; padding: {0s}"><div style="height: {0s}; width: 40%">a b c</div><div style="height: 50px; margin: {0s}">d</div><img src="none.png" alt="x" style="height: {0s}"></div></div>
        ,
        \\<div style="columns: 2; height: {0s}; column-fill: auto"><div id=probe style="display: grid; grid-template-rows: {0s} 20px; row-gap: {0s}; grid-template-columns: 1fr 1fr"><div style="height: {0s}">a</div><div style="margin-top: {0s}">b c d e f</div><div>g</div></div><table style="border-spacing: {0s}"><tr><td style="height: {0s}">x</td></tr><tr><td style="padding: {0s}">y</td></tr></table></div>
        ,
        \\<div style="columns: 3; column-fill: auto; height: 0"><div style="float: left; width: 50%; height: {0s}; margin: {0s}">f</div><div id=probe style="border: {0s} solid; padding: {0s}; box-decoration-break: clone; height: {0s}">a<br>b<br>c<div style="border-bottom: {0s} solid; padding-bottom: {0s}">d<br>e</div></div></div>
        ,
        \\<div style="columns: 1; column-fill: auto; height: 50px"><div id=probe style="box-decoration-break: clone; border: 3px solid; margin: {0s} 0 {0s}; padding: {0s}"><p style="margin: {0s}">a</p><p style="margin: {0s}; break-before: column">b</p><div style="display: flex; height: {0s}"><div style="break-inside: avoid; height: {0s}">c</div></div></div></div>
        ,
        \\<div style="overflow: hidden; outline: {0s} solid; outline-offset: {0s}; padding: {0s}"><div style="overflow: auto; outline: {0s} dotted; border-radius: {0s}; height: {0s}"><div id=probe style="overflow: clip; outline: 3px auto; width: {0s}; margin: {0s}">x</div></div></div>
        ,
        \\<div id=probe style="color: red; border: {0s} inset; border-top-color: color-mix(in srgb, currentcolor, blue); border-left-style: groove; border-right-style: ridge; border-bottom-style: outset; width: {0s}; height: {0s}; writing-mode: vertical-rl"></div><table><tr><td style="border: {0s} outset currentcolor">t</td></tr></table>
        ,
    });
}
