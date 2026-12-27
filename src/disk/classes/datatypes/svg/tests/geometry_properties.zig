// SPDX-License-Identifier: MIT
//! svg.datatype 1.28: SVG 2's geometry properties - `x`, `y`, `cx`,
//! `cy`, `r`, `rx`, `ry` and `d` (css.library 1.49) - drawn as an
//! element's style has them, as Chrome 159 draws them: a sheet's over
//! the attribute's hint, a percentage of the viewport's width, height
//! or normalized diagonal, an invalid attribute's initial value.

const std = @import("std");
const sdk = @import("sdk");
const Pen = sdk.graphics.Pen;
const svg_tests = @import("svg.zig");
const testing = std.testing;

const blue: Pen = 0xFF0000FF;

/// The rig, its css.library given out as 1.49 at least: the
/// revision whose `css.Shape` has the geometry properties, which
/// svg.datatype asks for before it reads them (`draw.geometryRoom`).
fn open() !svg_tests.Rig {
    const rig = try svg_tests.Rig.open();
    const lib = rig.cb.lib();
    lib.revision = @max(lib.revision, 49);
    return rig;
}

test "geometry properties: a sheet's x, y, cx, cy, r, rx and ry over the attributes, percentages of the viewport" {
    const rig = try open();
    var pens: [100 * 60]Pen = undefined;
    // The rect moved from (0, 0) to (10, 6) by the sheet, the circle
    // put at 60% by 50% of the 100 by 60 viewport with r 10% of its
    // normalized diagonal (8.2...).
    try rig.draw(
        \\<svg xmlns="http://www.w3.org/2000/svg" width="100" height="60">
        \\  <style>rect { x: 10px; y: 10% } circle { cx: 60%; cy: 50%; r: 10% }</style>
        \\  <rect x="50" y="50" width="10" height="10" fill="#00f"/>
        \\  <circle cx="5" cy="5" r="2" fill="#00f"/>
        \\</svg>
    , 100, 60, &pens);
    try testing.expectEqual(blue, pens[8 * 100 + 12]);
    try testing.expectEqual(@as(Pen, 0), pens[55 * 100 + 55]);
    try testing.expectEqual(blue, pens[30 * 100 + 60]);
    try testing.expectEqual(blue, pens[30 * 100 + 67]);
    try testing.expectEqual(@as(Pen, 0), pens[30 * 100 + 70]);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 100 + 5]);
    try rig.close();
}

test "geometry properties: an invalid radius's initial value - r 0 draws nothing, rx auto takes ry's -, attributes in em" {
    const rig = try open();
    var pens: [60 * 40]Pen = undefined;
    try rig.draw(
        \\<svg xmlns="http://www.w3.org/2000/svg" width="60" height="40">
        \\  <circle cx="10" cy="10" r="-5" fill="#00f"/>
        \\  <rect x="20" y="0" width="40" height="40" rx="-1" ry="20" fill="#00f"/>
        \\  <ellipse style="font-size: 10px" cx="1em" cy="3em" rx="0.5em" ry="5" fill="#00f"/>
        \\</svg>
    , 60, 40, &pens);
    try testing.expectEqual(@as(Pen, 0), pens[10 * 60 + 10]);
    // rx auto: ry's 20, the rect a circle - its corner not drawn.
    try testing.expectEqual(@as(Pen, 0), pens[1 * 60 + 21]);
    try testing.expectEqual(blue, pens[20 * 60 + 40]);
    try testing.expectEqual(blue, pens[30 * 60 + 10]);
    try testing.expectEqual(blue, pens[30 * 60 + 13]);
    try testing.expectEqual(@as(Pen, 0), pens[30 * 60 + 15]);
    try rig.close();
}

test "geometry properties: d's path() over the attribute, none drawing nothing, an attribute drawn up to its error" {
    const rig = try open();
    var pens: [40 * 20]Pen = undefined;
    try rig.draw(
        \\<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20">
        \\  <path style="d: path('M 0 0 H 10 V 10 H 0 Z')" d="M 30 10 h 5 v 5 z" fill="#00f"/>
        \\  <path style="d: none" d="M 30 0 h 10 v 10 h -10 z" fill="#00f"/>
        \\  <path d="M 10 10 H 20 V 20 H 10 Z x 5" fill="#00f"/>
        \\</svg>
    , 40, 20, &pens);
    try testing.expectEqual(blue, pens[5 * 40 + 5]);
    try testing.expectEqual(@as(Pen, 0), pens[14 * 40 + 31]);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 40 + 35]);
    try testing.expectEqual(blue, pens[15 * 40 + 15]);
    try rig.close();
}

test "geometry properties: a use's x from a sheet, a nested svg's x and y its attributes' as Chrome 159 draws it" {
    const rig = try open();
    var pens: [40 * 40]Pen = undefined;
    try rig.draw(
        \\<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40">
        \\  <style>use { x: 20px } svg svg { y: 20px }</style>
        \\  <defs><rect id="r" width="5" height="5" fill="#00f"/></defs>
        \\  <use href="#r" x="0" y="0"/>
        \\  <svg x="0" y="0" width="10" height="10"><rect width="5" height="5" fill="#00f"/></svg>
        \\</svg>
    , 40, 40, &pens);
    try testing.expectEqual(blue, pens[2 * 40 + 22]);
    // The nested svg stays where its attributes put it.
    try testing.expectEqual(blue, pens[2 * 40 + 2]);
    try testing.expectEqual(@as(Pen, 0), pens[22 * 40 + 2]);
    try rig.close();
}
