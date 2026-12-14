// SPDX-License-Identifier: MIT
//! svg.datatype 1.20: a root's `zoom`, a text's box by its font's
//! ascent and descent rounded at the size it is drawn, and CSS's units
//! of a font and of the page in attributes, as Chrome 159 draws them.

const std = @import("std");
const sdk = @import("sdk");
const Pen = sdk.graphics.Pen;
const svg_tests = @import("svg.zig");
const testing = std.testing;

const Rig = svg_tests.Rig;
const Sources = svg_tests.Sources;

test "a root's zoom: its user units scaled by it where the picture sizes it, its percentages of the viewport zoomed out; a root of a width and a height of its own the same" {
    const rig = try Rig.open();
    defer rig.close() catch {};
    // Drawn the size CSS gives a root of none, 300 by 150, a unit a
    // pixel before its zoom.
    const pens = try testing.allocator.alloc(Pen, 300 * 150);
    defer testing.allocator.free(pens);
    // Zoomed 2: the rect 20 to 60 across, 20 to 40 down; the bar of 50%
    // of 150 units, 75, from 0 to 150 pixels.
    try rig.draw(
        \\<svg xmlns="http://www.w3.org/2000/svg" style="zoom: 2"><rect x="10" y="10" width="20" height="10" fill="#0f0"/><rect y="50" width="50%" height="2" fill="#00f"/></svg>
    , 300, 150, pens);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[25 * 300 + 25]);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[38 * 300 + 58]);
    try testing.expectEqual(@as(Pen, 0), pens[15 * 300 + 15]);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[101 * 300 + 148]);
    try testing.expectEqual(@as(Pen, 0), pens[101 * 300 + 152]);
    // Its own width and height: fitted into the picture whatever its
    // zoom, as Chrome draws it in an image.
    try rig.draw(
        \\<svg xmlns="http://www.w3.org/2000/svg" width="300" height="150" style="zoom: 2"><rect x="10" y="10" width="20" height="10" fill="#0f0"/></svg>
    , 300, 150, pens);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[15 * 300 + 15]);
    try testing.expectEqual(@as(Pen, 0), pens[25 * 300 + 35]);
}

test "a text's box by its font's ascent and descent rounded to whole pixels at the size drawn: a filter's region of it on whole rows" {
    const rig = try Rig.open();
    defer rig.close() catch {};
    var sources: Sources = .{ .library = undefined, .tb = undefined };
    try sources.open();
    defer sources.close();
    var pens: [40 * 40]Pen = undefined;
    // The test font's ascent 0.8 and descent 0.2 of 7 pixels, 5.6 and
    // 1.4, rounded to 6 and 1: the box from 14 to 21 down, its last row
    // 20; unrounded it would reach into 21.
    try rig.drawWith(&sources,
        \\<svg width="40" height="40"><filter id="f" x="0" y="0" width="1" height="1"><feFlood flood-color="#0f0"/></filter>
        \\<text x="2" y="20" font-size="7" filter="url(#f)">A</text></svg>
    , 40, 40, &pens);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[14 * 40 + 4]);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[20 * 40 + 4]);
    try testing.expectEqual(@as(Pen, 0), pens[21 * 40 + 4] & 0xFF000000);
    try testing.expectEqual(@as(Pen, 0), pens[13 * 40 + 4] & 0xFF000000);
}

test "CSS's units of a font and of the page in attributes: rem and rlh the root's, lh the element's, vw and vmin the picture's, ex half an em where the font cannot say" {
    const rig = try Rig.open();
    defer rig.close() catch {};
    const pens = try testing.allocator.alloc(Pen, 200 * 100);
    defer testing.allocator.free(pens);
    // The root's font 10 of a line 2, the group's 4 of a line 3: x 1rem
    // = 10, y 1rlh = 20, width 10vw = 20 of a picture 200 wide, height
    // 1lh = 12; the second rect at 2ex = 4 across, 1vmin = 1 down.
    try rig.draw(
        \\<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100" style="font: 10px/2 serif"><g style="font: 4px/3 serif">
        \\<rect x="1rem" y="1rlh" width="10vw" height="1lh" fill="#0f0"/><rect x="2ex" y="1vmin" width="2" height="2" fill="#00f"/></g></svg>
    , 200, 100, pens);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[20 * 200 + 10]);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[31 * 200 + 29]);
    try testing.expectEqual(@as(Pen, 0), pens[19 * 200 + 10]);
    try testing.expectEqual(@as(Pen, 0), pens[32 * 200 + 29]);
    try testing.expectEqual(@as(Pen, 0), pens[20 * 200 + 30]);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[1 * 200 + 4]);
    try testing.expectEqual(@as(Pen, 0), pens[1 * 200 + 3]);
    try testing.expectEqual(@as(Pen, 0), pens[0 * 200 + 4]);
}
