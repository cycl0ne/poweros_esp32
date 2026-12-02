// SPDX-License-Identifier: MIT
//! Host tests of Displays' arrangement: a display let go put flush
//! against the nearest, edges put in line when near, every display made
//! to reach the first, which stands at 0,0, the displays beyond a display
//! put in another mode moved with its edges, and the desk fitted to the
//! canvas.

const std = @import("std");
const desk = @import("../desk.zig");
const testing = std.testing;
const Box = desk.Box;

fn box(x: i32, y: i32, width: i32, height: i32) Box {
    return .{ .x = x, .y = y, .width = width, .height = height };
}

fn expectBox(expected: Box, actual: Box) !void {
    try testing.expectEqual(expected.x, actual.x);
    try testing.expectEqual(expected.y, actual.y);
    try testing.expectEqual(expected.width, actual.width);
    try testing.expectEqual(expected.height, actual.height);
}

test "edges meet along a stretch, corners do not" {
    try testing.expect(desk.touch(box(0, 0, 10, 10), box(10, 5, 10, 10)));
    try testing.expect(desk.touch(box(0, 0, 10, 10), box(5, 10, 10, 10)));
    try testing.expect(!desk.touch(box(0, 0, 10, 10), box(10, 10, 10, 10)));
    try testing.expect(!desk.touch(box(0, 0, 10, 10), box(11, 0, 10, 10)));
    try testing.expect(desk.overlap(box(0, 0, 10, 10), box(9, 9, 10, 10)));
    try testing.expect(!desk.overlap(box(0, 0, 10, 10), box(10, 0, 10, 10)));
}

test "let go beside another: flush against its side, where it was let go along it, in line when near" {
    var boxes = [_]Box{ box(0, 0, 1024, 768), box(3000, 3000, 1280, 800) };
    desk.letGo(&boxes, 1, 0, 1100, 50, 40);
    try expectBox(box(1024, 50, 1280, 800), boxes[1]);
    // Nearer than `near` to the tops in line: in line.
    desk.letGo(&boxes, 1, 0, 1100, 30, 40);
    try expectBox(box(1024, 0, 1280, 800), boxes[1]);
    // Its middle in line with the other's: (768 - 800) / 2.
    desk.letGo(&boxes, 1, 0, 1100, -20, 40);
    try expectBox(box(1024, -16, 1280, 800), boxes[1]);
    // Its bottom in line with the other's: 768 - 800.
    desk.letGo(&boxes, 1, 0, 1100, -30, 40);
    try expectBox(box(1024, -32, 1280, 800), boxes[1]);
    // Left of it.
    desk.letGo(&boxes, 1, 0, -1500, 10, 40);
    try expectBox(box(-1280, 0, 1280, 800), boxes[1]);
    // Below it, where it was let go along it.
    desk.letGo(&boxes, 1, 0, 500, 2000, 40);
    try expectBox(box(500, 768, 1280, 800), boxes[1]);
    // Too far along to share a quarter of the shorter side: held where
    // it does.
    desk.letGo(&boxes, 1, 0, 900, 2000, 40);
    try expectBox(box(1024 - 256, 768, 1280, 800), boxes[1]);
}

test "let go over another: the nearest place flush against it that covers nothing" {
    var boxes = [_]Box{ box(0, 0, 1024, 768), box(1024, 0, 1280, 800) };
    desk.letGo(&boxes, 1, 0, 500, 100, 40);
    try expectBox(box(1024, 100, 1280, 800), boxes[1]);
    // Between two others, the place free of both.
    var three = [_]Box{ box(0, 0, 100, 100), box(100, 0, 100, 100), box(0, 100, 100, 100) };
    desk.letGo(&three, 2, 0, 100, 100, 10);
    try expectBox(box(100, 100, 100, 100), three[2]);
}

test "the first let go elsewhere: the first stands at 0,0 again, the others round it" {
    var boxes = [_]Box{ box(0, 0, 1024, 768), box(1024, 0, 1280, 800) };
    desk.letGo(&boxes, 0, 0, 2400, 0, 40);
    try expectBox(box(0, 0, 1024, 768), boxes[0]);
    try expectBox(box(-1280, 0, 1280, 800), boxes[1]);
    // On its own, at 0,0 wherever it is let go.
    var alone = [_]Box{box(0, 0, 800, 600)};
    desk.letGo(&alone, 0, 0, 500, 500, 40);
    try expectBox(box(0, 0, 800, 600), alone[0]);
}

test "a display left with no way to the first: put against those that reach it" {
    // B taken from between A and C, below A: C is put beside A.
    var boxes = [_]Box{ box(0, 0, 1000, 1000), box(1000, 0, 1000, 1000), box(2000, 0, 1000, 1000) };
    desk.letGo(&boxes, 1, 0, 0, 1100, 40);
    try expectBox(box(0, 1000, 1000, 1000), boxes[1]);
    try expectBox(box(1000, 0, 1000, 1000), boxes[2]);
    try testing.expectEqual(@as(desk.Set, 0b111), desk.reached(&boxes, 0));
}

test "another mode: those beyond its right and bottom edges move with them, on and on" {
    var boxes = [_]Box{
        box(0, 0, 1024, 768), // the one put in another mode
        box(1024, 0, 1280, 800), // touching its right edge
        box(2304, 0, 800, 600), // touching that one's
        box(0, 768, 1024, 768), // touching its bottom edge
    };
    desk.resize(&boxes, 0, 0, 1280, 1024, 40);
    try expectBox(box(0, 0, 1280, 1024), boxes[0]);
    try expectBox(box(1280, 0, 1280, 800), boxes[1]);
    try expectBox(box(2560, 0, 800, 600), boxes[2]);
    try expectBox(box(0, 1024, 1024, 768), boxes[3]);
    // Smaller again: back where they were.
    desk.resize(&boxes, 0, 0, 1024, 768, 40);
    try expectBox(box(1024, 0, 1280, 800), boxes[1]);
    try expectBox(box(2304, 0, 800, 600), boxes[2]);
    try expectBox(box(0, 768, 1024, 768), boxes[3]);
}

test "another mode that leaves a display no edge to cross: it is put against the others" {
    var boxes = [_]Box{ box(0, 0, 1024, 768), box(1024, 700, 1280, 800) };
    desk.resize(&boxes, 0, 0, 1024, 600, 40);
    try testing.expect(desk.touch(boxes[0], boxes[1]));
    try expectBox(box(1024, 450, 1280, 800), boxes[1]);
}

test "a display with no place: right of the one that ends furthest right, tops in line with it" {
    const boxes = [_]Box{ box(0, 10, 1024, 768), box(1024, 0, 1280, 800), box(0, 0, 0, 0) };
    try expectBox(box(2304, 0, 640, 480), desk.beside(&boxes, 0b011, 640, 480));
    try expectBox(box(0, 0, 640, 480), desk.beside(&boxes, 0, 640, 480));
    // One above the other: beside the wider, below - where it meets it.
    const stacked = [_]Box{ box(0, 0, 1024, 768), box(0, 768, 1280, 800), box(0, 0, 0, 0) };
    try expectBox(box(1280, 768, 640, 480), desk.beside(&stacked, 0b011, 640, 480));
    // Two that end at the same edge: the first of them.
    const even = [_]Box{ box(0, 0, 1024, 768), box(0, 768, 1024, 768), box(0, 0, 0, 0) };
    try expectBox(box(1024, 0, 640, 480), desk.beside(&even, 0b011, 640, 480));
}

test "the desk fitted to the canvas: as large as fits with room round it, in its middle" {
    const boxes = [_]Box{ box(0, 0, 1000, 500), box(1000, 0, 1000, 500) };
    const fit = desk.Fit.of(&boxes, 400, 300, 20);
    try testing.expectEqual(@as(i32, 360), fit.length(2000));
    try testing.expectEqual(@as(i32, 20), fit.x(0));
    try testing.expectEqual(@as(i32, 200), fit.x(1000));
    try testing.expectEqual(@as(i32, 105), fit.y(0));
    try testing.expectEqual(@as(i32, 195), fit.y(500));
    try testing.expectEqual(@as(i32, 100), fit.deskLength(18));
    // Taller than wide: the height decides.
    const tall = [_]Box{box(-500, -1000, 500, 2000)};
    const upright = desk.Fit.of(&tall, 400, 300, 20);
    try testing.expectEqual(@as(i32, 20), upright.y(-1000));
    try testing.expectEqual(@as(i32, 280), upright.y(1000));
    try testing.expectEqual(@as(i32, 167), upright.x(-500));
}
