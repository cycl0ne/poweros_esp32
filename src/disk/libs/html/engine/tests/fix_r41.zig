// SPDX-License-Identifier: MIT
//! An SVG `<clipPath>` of an HTML box (html.library 1.79) where
//! vector.library cannot move a path (before 1.11): one whose shapes are
//! moved - `clipPathUnits="objectBoundingBox"`, a `transform` - clips
//! nothing, as before 1.79, rather than everything.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const fx = @import("../page/fx.zig");

const memory = memory_mod.test_memory;

const Old = struct {
    pub fn movesPaths(_: *const Old) bool {
        return false;
    }
};
const New = struct {
    pub fn movesPaths(_: *const New) bool {
        return true;
    }
};

test "an SVG clip with moved shapes is laid only where the library moves paths" {
    var store: fx.Store = .{};
    defer store.deinit(memory);
    try store.clip_parts.append(memory, .{ .text = .{ 0, 0 }, .matrix = .{} });
    try store.clip_parts.append(memory, .{ .text = .{ 0, 0 }, .matrix = .{ .a = 100, .d = 100 } });
    const old = Old{};
    const new = New{};
    const moved = fx.ClipShape{ .kind = .path, .parts = .{ 0, 2 }, .bounds = .{ 0, 0, 0, 0 } };
    try testing.expect(!moved.drawable(&old, &store));
    try testing.expect(moved.drawable(&new, &store));
    // Its shapes in place: laid by either.
    const still = fx.ClipShape{ .kind = .path, .parts = .{ 0, 1 }, .bounds = .{ 0, 0, 0, 0 } };
    try testing.expect(still.drawable(&old, &store));
    // None at all: nothing shows, by either.
    const none = fx.ClipShape{ .kind = .path, .bounds = .{ 0, 0, 0, 0 } };
    try testing.expect(none.drawable(&old, &store));
}

const box_mod = @import("../page/box.zig");
const paint = @import("../page/paint.zig");

test "a column with text read from right to left painted in the order its fragments stand from its line-left end (paint.columnOrder)" {
    const F = box_mod.Fragment;
    var order: [paint.most_in_order]u16 = undefined;
    // Read up a column 200 high: the line-left end at its bottom. The
    // text of level 1 first, standing nearest the top; then a box and
    // its text at the bottom - the box before what is in it.
    const rtl = [_]F{
        .{ .kind = .text, .item = 0, .y = 20 * 64, .height = 30 * 64, .level = 1 },
        .{ .kind = .box, .item = 1, .y = 150 * 64, .height = 50 * 64 },
        .{ .kind = .text, .item = 2, .y = 150 * 64, .height = 40 * 64, .level = 1 },
    };
    try testing.expectEqualSlices(u16, &.{ 1, 2, 0 }, paint.columnOrder(&rtl, 200 * 64, true, &order).?);
    // Read down: from the top.
    try testing.expectEqualSlices(u16, &.{ 0, 1, 2 }, paint.columnOrder(&rtl, 200 * 64, false, &order).?);
    // Nothing of an odd level - a ruby's base of an even one after the
    // annotation standing before it -: as it comes.
    const ltr = [_]F{
        .{ .kind = .atomic, .item = 0, .y = 40 * 64 },
        .{ .kind = .text, .item = 1, .y = 30 * 64, .level = 4 },
    };
    try testing.expect(paint.columnOrder(&ltr, 200 * 64, false, &order) == null);
}
