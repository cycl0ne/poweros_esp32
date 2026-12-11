// SPDX-License-Identifier: MIT
//! Blocks, flex containers, grids, tables and floats broken across
//! columns as Chrome 158 breaks them (html.library 1.56): each element's
//! `getBoundingClientRect` in Chrome - for a box broken across columns,
//! the rectangle that joins its pieces -, in pixels across from the left
//! of the multi-column container it is in and down from its top.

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

test "blocks broken across columns as Chrome 158 breaks them: a height given kept - the rest of it in the next column, what overflows it too -, a min-height and room below the content the same, an auto height grown with what it holds, a max-height clamping it, the block-end border and padding of one sliced moved to its last piece, and one that clones them (box-decoration-break: clone) as high again by them in each piece, as the columns are filled and as they are balanced" {
    const cases = [_]Case{
        .{ "fx1", "m1", 0, 0, 200, 100 },
        .{ "fx1a", "m1", 0, 0, 100, 80 },
        .{ "fx1b", "m1", 100, 0, 100, 30 },
        .{ "fx1c", "m1", 200, 0, 100, 10 },
        .{ "mn2", "m2", 0, 0, 200, 100 },
        .{ "mn2a", "m2", 0, 0, 100, 80 },
        .{ "mn2b", "m2", 100, 0, 100, 30 },
        .{ "mn2c", "m2", 200, 0, 100, 10 },
        .{ "au3", "m3", 0, 0, 200, 100 },
        .{ "au3a", "m3", 0, 0, 100, 80 },
        .{ "au3b", "m3", 100, 0, 100, 30 },
        .{ "au3c", "m3", 100, 30, 100, 10 },
        .{ "fx4", "m4", 0, 0, 100, 100 },
        .{ "fx4a", "m4", 0, 0, 100, 80 },
        .{ "fx4b", "m4", 100, 0, 100, 30 },
        .{ "fx4c", "m4", 100, 0, 100, 10 },
        .{ "mx5", "m5", 0, 0, 200, 100 },
        .{ "mx5a", "m5", 0, 0, 100, 80 },
        .{ "mx5b", "m5", 100, 0, 100, 30 },
        .{ "mx5c", "m5", 100, 5, 100, 10 },
        .{ "bp6", "m6", 0, 0, 200, 100 },
        .{ "bp6a", "m6", 8, 8, 84, 80 },
        .{ "bp6b", "m6", 108, 0, 84, 30 },
        .{ "bp6c", "m6", 100, 38, 100, 10 },
        .{ "bp7", "m7", 0, 0, 200, 100 },
        .{ "bp7a", "m7", 8, 8, 84, 80 },
        .{ "bp7b", "m7", 108, 0, 84, 30 },
        .{ "bp7c", "m7", 100, 66, 100, 10 },
        .{ "cl8", "m8", 0, 0, 200, 100 },
        .{ "cl8a", "m8", 8, 8, 84, 80 },
        .{ "cl8b", "m8", 108, 8, 84, 30 },
        .{ "cl8c", "m8", 100, 46, 100, 10 },
        .{ "cl9", "m9", 0, 0, 200, 100 },
        .{ "cl9a", "m9", 8, 8, 84, 80 },
        .{ "cl9b", "m9", 108, 8, 84, 30 },
        .{ "cl9c", "m9", 100, 82, 100, 10 },
        .{ "cl10", "m10", 0, 0, 300, 100 },
        .{ "cl10a", "m10", 8, 8, 284, 84 },
        .{ "cl10c", "m10", 200, 18, 100, 10 },
        .{ "cl11", "m11", 0, 0, 300, 100 },
        .{ "cl11a", "m11", 8, 8, 84, 30 },
        .{ "cl11b", "m11", 8, 38, 84, 30 },
        .{ "cl11c", "m11", 108, 8, 84, 30 },
        .{ "cl11d", "m11", 108, 38, 84, 30 },
        .{ "cl11e", "m11", 208, 8, 84, 30 },
        .{ "cl12", "m12", 0, 0, 200, 76 },
        .{ "cl12a", "m12", 8, 8, 84, 30 },
        .{ "cl12b", "m12", 8, 38, 84, 30 },
        .{ "cl12c", "m12", 108, 8, 84, 30 },
        .{ "cl12d", "m12", 108, 38, 84, 30 },
        .{ "sl13", "m13", 0, 0, 200, 68 },
        .{ "sl13a", "m13", 8, 8, 84, 30 },
        .{ "sl13b", "m13", 8, 38, 84, 30 },
        .{ "sl13c", "m13", 108, 0, 84, 30 },
        .{ "sl13d", "m13", 108, 30, 84, 30 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 80px } .j { contain: size; height: 30px } </style>
        \\<div class=mc id=m1><div id=fx1 style="height: 200px; background: green"><div id=fx1a class=k></div><div id=fx1b class=j></div></div><div id=fx1c style="height: 10px"></div></div>
        \\<div class=mc id=m2><div id=mn2 style="min-height: 200px; background: green"><div id=mn2a class=k></div><div id=mn2b class=j></div></div><div id=mn2c style="height: 10px"></div></div>
        \\<div class=mc id=m3><div id=au3 style="background: green"><div id=au3a class=k></div><div id=au3b class=j></div></div><div id=au3c style="height: 10px"></div></div>
        \\<div class=mc id=m4><div id=fx4 style="height: 100px; background: green"><div id=fx4a class=k></div><div id=fx4b class=j></div></div><div id=fx4c style="height: 10px"></div></div>
        \\<div class=mc id=m5><div id=mx5 style="max-height: 105px; background: green"><div id=mx5a class=k></div><div id=mx5b class=j></div></div><div id=mx5c style="height: 10px"></div></div>
        \\<div class=mc id=m6><div id=bp6 style="border: 5px solid; padding: 3px; background: green"><div id=bp6a class=k></div><div id=bp6b class=j></div></div><div id=bp6c style="height: 10px"></div></div>
        \\<div class=mc id=m7><div id=bp7 style="border: 5px solid; padding: 3px; height: 150px; background: green"><div id=bp7a class=k></div><div id=bp7b class=j></div></div><div id=bp7c style="height: 10px"></div></div>
        \\<div class=mc id=m8><div id=cl8 style="border: 5px solid; padding: 3px; box-decoration-break: clone; background: green"><div id=cl8a class=k></div><div id=cl8b class=j></div></div><div id=cl8c style="height: 10px"></div></div>
        \\<div class=mc id=m9><div id=cl9 style="border: 5px solid; padding: 3px; height: 150px; box-decoration-break: clone; background: green"><div id=cl9a class=k></div><div id=cl9b class=j></div></div><div id=cl9c style="height: 10px"></div></div>
        \\<div class=mc id=m10><div id=cl10 style="border: 5px solid; padding: 3px; box-decoration-break: clone; background: green"><div id=cl10a style="height: 170px"></div></div><div id=cl10c style="height: 10px"></div></div>
        \\<div class=mc id=m11 style="columns: 3; width: 300px"><div id=cl11 style="border: 5px solid; padding: 3px; box-decoration-break: clone; background: green"><div id=cl11a class=j></div><div id=cl11b class=j></div><div id=cl11c class=j></div><div id=cl11d class=j></div><div id=cl11e class=j></div></div></div>
        \\<div class=mc id=m12 style="height: auto; column-fill: balance"><div id=cl12 style="border: 5px solid; padding: 3px; box-decoration-break: clone"><div id=cl12a class=j></div><div id=cl12b class=j></div><div id=cl12c class=j></div><div id=cl12d class=j></div></div></div>
        \\<div class=mc id=m13 style="height: auto; column-fill: balance"><div id=sl13 style="border: 5px solid; padding: 3px"><div id=sl13a class=j></div><div id=sl13b class=j></div><div id=sl13c class=j></div><div id=sl13d class=j></div></div></div>
    , &cases));
}

test "flex containers broken across columns as Chrome 158 breaks them: a row of items each broken where it may at the column's end - a stretched item no higher for it, one aligned to the start as high as its content -, a row of monolithic items that does not fit moved whole to the next column, a column of items broken as blocks are, a container whose first row cannot be broken moved whole, its block-end border and padding moved to its last piece" {
    const cases = [_]Case{
        .{ "r1", "m1", 0, 0, 200, 100 },
        .{ "r1a", "m1", 0, 0, 130, 100 },
        .{ "r1b", "m1", 30, 0, 130, 100 },
        .{ "r1c", "m1", 200, 0, 100, 10 },
        .{ "r2", "m2", 0, 0, 200, 100 },
        .{ "r2a", "m2", 0, 0, 130, 100 },
        .{ "r2b", "m2", 30, 0, 130, 100 },
        .{ "r2c", "m2", 100, 30, 100, 10 },
        .{ "r3", "m3", 0, 0, 200, 100 },
        .{ "r3a", "m3", 0, 0, 130, 100 },
        .{ "r3b", "m3", 30, 0, 130, 100 },
        .{ "r3d", "m3", 60, 0, 130, 100 },
        .{ "r3c", "m3", 100, 60, 100, 10 },
        .{ "r4", "m4", 0, 0, 170, 100 },
        .{ "r4a", "m4", 0, 0, 30, 30 },
        .{ "r4b", "m4", 30, 0, 30, 50 },
        .{ "r4d", "m4", 100, 0, 30, 30 },
        .{ "r4e", "m4", 130, 0, 30, 60 },
        .{ "r4f", "m4", 100, 60, 30, 30 },
        .{ "r4c", "m4", 100, 90, 100, 10 },
        .{ "r5", "m5", 0, 0, 200, 100 },
        .{ "r5a", "m5", 0, 0, 130, 100 },
        .{ "r5b", "m5", 100, 30, 30, 50 },
        .{ "r5d", "m5", 100, 80, 30, 20 },
        .{ "r5c", "m5", 200, 0, 100, 10 },
        .{ "r6", "m6", 0, 0, 200, 100 },
        .{ "r6a", "m6", 0, 0, 30, 100 },
        .{ "r6b", "m6", 100, 0, 30, 50 },
        .{ "r6c", "m6", 100, 50, 100, 10 },
        .{ "r7", "m7", 0, 0, 200, 100 },
        .{ "r7a", "m7", 6, 0, 130, 100 },
        .{ "r7b", "m7", 36, 6, 30, 50 },
        .{ "r7c", "m7", 100, 36, 100, 10 },
        .{ "r8", "m8", 100, 0, 100, 80 },
        .{ "r8a", "m8", 100, 0, 30, 80 },
        .{ "r8b", "m8", 130, 0, 30, 30 },
        .{ "r8c", "m8", 100, 80, 100, 10 },
        .{ "r9", "m9", 0, 0, 160, 100 },
        .{ "r9a", "m9", 0, 50, 30, 30 },
        .{ "r9b", "m9", 30, 50, 30, 30 },
        .{ "r9d", "m9", 100, 0, 30, 30 },
        .{ "r9e", "m9", 130, 0, 30, 30 },
        .{ "r9c", "m9", 100, 30, 100, 10 },
        .{ "r10", "m10", 0, 50, 100, 40 },
        .{ "r10a", "m10", 0, 50, 40, 40 },
        .{ "r10b", "m10", 40, 50, 30, 30 },
        .{ "r10c", "m10", 0, 90, 100, 10 },
        .{ "r11", "m11", 0, 0, 200, 100 },
        .{ "r11a", "m11", 0, 50, 30, 30 },
        .{ "r11b", "m11", 100, 0, 30, 30 },
        .{ "r11d", "m11", 100, 30, 30, 30 },
        .{ "r11c", "m11", 100, 60, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 80px } .j { contain: size; height: 30px } .f { display: flex } .f > div { width: 30px; background: green } </style>
        \\<div class=mc id=m1><div class=f id=r1><div id=r1a><div class=k></div><div class=j></div></div><div id=r1b style="height: 200px"></div></div><div id=r1c style="height: 10px"></div></div>
        \\<div class=mc id=m2><div class=f id=r2><div id=r2a><div class=k></div><div class=j></div></div><div id=r2b style="height: 105px"></div></div><div id=r2c style="height: 10px"></div></div>
        \\<div class=mc id=m3><div class=f id=r3 style="align-items: flex-start"><div id=r3a><div class=k></div><div class=j></div></div><div id=r3b style="height: 105px"></div><div id=r3d><div class=k></div><div class=j></div><div class=j></div></div></div><div id=r3c style="height: 10px"></div></div>
        \\<div class=mc id=m4><div class=f id=r4 style="flex-wrap: wrap; width: 70px"><div id=r4a class=j></div><div id=r4b class=j style="height: 50px"></div><div id=r4d class=j></div><div id=r4e class=j style="height: 60px"></div><div id=r4f class=j></div></div><div id=r4c style="height: 10px"></div></div>
        \\<div class=mc id=m5><div class=f id=r5 style="flex-direction: column"><div id=r5a><div class=k></div><div class=j></div></div><div id=r5b style="height: 50px"></div><div id=r5d style="height: 20px"></div></div><div id=r5c style="height: 10px"></div></div>
        \\<div class=mc id=m6><div class=f id=r6 style="flex-direction: column; height: 150px"><div id=r6a style="flex: 1"></div><div id=r6b style="height: 50px"></div></div><div id=r6c style="height: 10px"></div></div>
        \\<div class=mc id=m7><div class=f id=r7 style="border: 4px solid; padding: 2px"><div id=r7a><div class=k></div><div class=j></div></div><div id=r7b style="height: 50px"></div></div><div id=r7c style="height: 10px"></div></div>
        \\<div class=mc id=m8><div style="height: 50px"></div><div class=f id=r8><div id=r8a class=k></div><div id=r8b style="height: 30px"></div></div><div id=r8c style="height: 10px"></div></div>
        \\<div class=mc id=m9><div style="height: 50px"></div><div class=f id=r9 style="flex-wrap: wrap; width: 60px"><div id=r9a class=j></div><div id=r9b class=j></div><div id=r9d class=j></div><div id=r9e class=j></div></div><div id=r9c style="height: 10px"></div></div>
        \\<div class=mc id=m10><div style="height: 50px"></div><div class=f id=r10><div id=r10a style="font: 20px/1 serif; width: 40px">X X X X</div><div id=r10b style="height: 30px"></div></div><div id=r10c style="height: 10px"></div></div>
        \\<div class=mc id=m11><div style="height: 50px"></div><div class=f id=r11 style="flex-direction: column"><div id=r11a class=j></div><div id=r11b class=j></div><div id=r11d class=j></div></div><div id=r11c style="height: 10px"></div></div>
    , &cases));
}

test "grids broken across columns as Chrome 158 breaks them: each row's items broken where they may at the column's end, a row of monolithic items that does not fit moved whole to the next column, a row gap at the break dropped" {
    const cases = [_]Case{
        .{ "g1", "m1", 0, 0, 200, 100 },
        .{ "g1a", "m1", 0, 0, 130, 100 },
        .{ "g1b", "m1", 30, 0, 130, 100 },
        .{ "g1c", "m1", 200, 0, 100, 10 },
        .{ "g2", "m2", 0, 0, 200, 100 },
        .{ "g2a", "m2", 0, 0, 130, 100 },
        .{ "g2b", "m2", 30, 0, 130, 100 },
        .{ "g2c", "m2", 100, 30, 100, 10 },
        .{ "g3", "m3", 0, 0, 200, 100 },
        .{ "g3a", "m3", 0, 0, 30, 30 },
        .{ "g3b", "m3", 30, 0, 30, 50 },
        .{ "g3d", "m3", 100, 0, 30, 30 },
        .{ "g3e", "m3", 130, 0, 30, 60 },
        .{ "g3f", "m3", 100, 60, 30, 30 },
        .{ "g3c", "m3", 100, 90, 100, 10 },
        .{ "g4", "m4", 100, 0, 100, 80 },
        .{ "g4a", "m4", 100, 0, 30, 80 },
        .{ "g4b", "m4", 130, 0, 30, 30 },
        .{ "g4c", "m4", 100, 80, 100, 10 },
        .{ "g5", "m5", 0, 0, 200, 100 },
        .{ "g5a", "m5", 0, 0, 30, 40 },
        .{ "g5b", "m5", 30, 0, 30, 40 },
        .{ "g5d", "m5", 0, 50, 30, 40 },
        .{ "g5e", "m5", 30, 0, 130, 100 },
        .{ "g5c", "m5", 100, 20, 100, 10 },
        .{ "g6", "m6", 0, 0, 200, 100 },
        .{ "g6a", "m6", 0, 0, 130, 100 },
        .{ "g6b", "m6", 30, 0, 30, 30 },
        .{ "g6d", "m6", 0, 60, 30, 30 },
        .{ "g6c", "m6", 100, 20, 100, 10 },
        .{ "g7", "m7", 0, 0, 200, 100 },
        .{ "g7a", "m7", 0, 0, 130, 100 },
        .{ "g7b", "m7", 30, 0, 30, 60 },
        .{ "g7d", "m7", 130, 0, 30, 60 },
        .{ "g7c", "m7", 100, 60, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 80px } .j { contain: size; height: 30px } .g { display: grid; grid-template-columns: 30px 30px 30px } .g > div { background: green } </style>
        \\<div class=mc id=m1><div class=g id=g1><div id=g1a><div class=k></div><div class=j></div></div><div id=g1b style="height: 200px"></div></div><div id=g1c style="height: 10px"></div></div>
        \\<div class=mc id=m2><div class=g id=g2><div id=g2a><div class=k></div><div class=j></div></div><div id=g2b style="height: 105px"></div></div><div id=g2c style="height: 10px"></div></div>
        \\<div class=mc id=m3><div class=g id=g3 style="grid-template-columns: 30px 30px"><div id=g3a class=j></div><div id=g3b class=j style="height: 50px"></div><div id=g3d class=j></div><div id=g3e class=j style="height: 60px"></div><div id=g3f class=j></div></div><div id=g3c style="height: 10px"></div></div>
        \\<div class=mc id=m4><div style="height: 50px"></div><div class=g id=g4><div id=g4a class=k></div><div id=g4b style="height: 30px"></div></div><div id=g4c style="height: 10px"></div></div>
        \\<div class=mc id=m5><div class=g id=g5 style="grid-template-columns: 30px 30px; row-gap: 10px"><div id=g5a style="height: 40px"></div><div id=g5b style="height: 40px"></div><div id=g5d style="height: 40px"></div><div id=g5e style="height: 70px"></div></div><div id=g5c style="height: 10px"></div></div>
        \\<div class=mc id=m6><div class=g id=g6 style="grid-template-rows: 60px 60px; align-items: start"><div id=g6a><div class=k></div><div class=j></div></div><div id=g6b class=j></div><div id=g6d style="grid-row: 2" class=j></div></div><div id=g6c style="height: 10px"></div></div>
        \\<div class=mc id=m7><div class=g id=g7 style="grid-template-columns: 30px 30px"><div id=g7a style="grid-row: span 2"><div class=k></div><div class=j></div></div><div id=g7b class=j style="height: 60px"></div><div id=g7d class=j style="height: 60px"></div></div><div id=g7c style="height: 10px"></div></div>
    , &cases));
}

test "tables broken across columns as Chrome 158 breaks them: a row of monolithic cells that does not fit moved whole to the next column, a row of cells that break each broken and as high again, its header and footer not repeated, the border spacing at the break dropped, a caption above" {
    const cases = [_]Case{
        .{ "t1", "m1", 0, 0, 160, 100 },
        .{ "t1r1", "m1", 0, 0, 60, 40 },
        .{ "t1a", "m1", 0, 0, 30, 40 },
        .{ "t1b", "m1", 30, 0, 30, 40 },
        .{ "t1r2", "m1", 0, 40, 60, 40 },
        .{ "t1d", "m1", 0, 40, 30, 40 },
        .{ "t1e", "m1", 30, 40, 30, 40 },
        .{ "t1r3", "m1", 100, 0, 60, 30 },
        .{ "t1f", "m1", 100, 0, 30, 30 },
        .{ "t1c", "m1", 100, 30, 100, 10 },
        .{ "t2", "m2", 0, 0, 160, 100 },
        .{ "t2a", "m2", 0, 0, 130, 100 },
        .{ "t2b", "m2", 30, 0, 130, 100 },
        .{ "t2c", "m2", 100, 30, 100, 10 },
        .{ "t3", "m3", 0, 0, 130, 100 },
        .{ "t3h", "m3", 0, 0, 30, 20 },
        .{ "t3a", "m3", 0, 20, 30, 30 },
        .{ "t3b", "m3", 0, 50, 30, 30 },
        .{ "t3d", "m3", 100, 0, 30, 30 },
        .{ "t3e", "m3", 100, 30, 30, 30 },
        .{ "t3f", "m3", 100, 60, 30, 10 },
        .{ "t3c", "m3", 100, 70, 100, 10 },
        .{ "t4", "m4", 0, 0, 146, 100 },
        .{ "t4a", "m4", 8, 8, 30, 30 },
        .{ "t4b", "m4", 8, 43, 30, 30 },
        .{ "t4d", "m4", 108, 0, 30, 30 },
        .{ "t4c", "m4", 100, 38, 100, 10 },
        .{ "t5", "m5", 100, 0, 60, 80 },
        .{ "t5a", "m5", 100, 0, 30, 80 },
        .{ "t5b", "m5", 130, 0, 30, 80 },
        .{ "t5c", "m5", 100, 80, 100, 10 },
        .{ "t6", "m6", 0, 0, 130, 100 },
        .{ "t6p", "m6", 0, 0, 30, 20 },
        .{ "t6a", "m6", 0, 20, 30, 30 },
        .{ "t6b", "m6", 0, 50, 30, 30 },
        .{ "t6d", "m6", 100, 0, 30, 30 },
        .{ "t6c", "m6", 100, 30, 100, 10 },
        .{ "t7", "m7", 0, 0, 160, 100 },
        .{ "t7a", "m7", 0, 0, 130, 100 },
        .{ "t7b", "m7", 30, 0, 130, 100 },
        .{ "t7c", "m7", 100, 30, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 80px } .j { contain: size; height: 30px } table { border-spacing: 0 } td { padding: 0; width: 30px; background: green; vertical-align: top } </style>
        \\<div class=mc id=m1><table id=t1><tr id=t1r1><td id=t1a><div class=j></div></td><td id=t1b><div class=j style="height: 40px"></div></td></tr><tr id=t1r2><td id=t1d><div class=j style="height: 40px"></div></td><td id=t1e><div class=j></div></td></tr><tr id=t1r3><td id=t1f><div class=j></div></td></tr></table><div id=t1c style="height: 10px"></div></div>
        \\<div class=mc id=m2><table id=t2><tr><td id=t2a><div class=k></div><div class=j></div></td><td id=t2b><div class=j></div></td></tr></table><div id=t2c style="height: 10px"></div></div>
        \\<div class=mc id=m3><table id=t3><thead><tr><td id=t3h><div class=j style="height: 20px"></div></td></tr></thead><tbody><tr><td id=t3a><div class=j></div></td></tr><tr><td id=t3b><div class=j></div></td></tr><tr><td id=t3d><div class=j></div></td></tr><tr><td id=t3e><div class=j></div></td></tr></tbody><tfoot><tr><td id=t3f><div class=j style="height: 10px"></div></td></tr></tfoot></table><div id=t3c style="height: 10px"></div></div>
        \\<div class=mc id=m4><table id=t4 style="border-spacing: 5px; border: 3px solid"><tr><td id=t4a><div class=j></div></td></tr><tr><td id=t4b><div class=j></div></td></tr><tr><td id=t4d><div class=j></div></td></tr></table><div id=t4c style="height: 10px"></div></div>
        \\<div class=mc id=m5><div style="height: 50px"></div><table id=t5><tr><td id=t5a><div class=k></div></td><td id=t5b><div class=j></div></td></tr></table><div id=t5c style="height: 10px"></div></div>
        \\<div class=mc id=m6><table id=t6><caption id=t6p><div class=j style="height: 20px"></div></caption><tr><td id=t6a><div class=j></div></td></tr><tr><td id=t6b><div class=j></div></td></tr><tr><td id=t6d><div class=j></div></td></tr></table><div id=t6c style="height: 10px"></div></div>
        \\<div class=mc id=m7><table id=t7><tr><td id=t7a style="vertical-align: middle"><div class=j></div></td><td id=t7b><div class=k></div><div class=j></div></td></tr></table><div id=t7c style="height: 10px"></div></div>
    , &cases));
}

test "blocks broken across columns before their block-end border or padding as Chrome 158 breaks them: the piece before the break ending where what they hold ends, not at the column's end - auto, its height or min-height given, a padding, a box pushed to the next column first -, the border or padding alone in the next" {
    const cases = [_]Case{
        .{ "a1", "m1", 0, 0, 200, 70 },
        .{ "a2", "m1", 100, 50, 100, 10 },
        .{ "b1", "m2", 0, 0, 200, 70 },
        .{ "b2", "m2", 100, 50, 100, 10 },
        .{ "c1", "m3", 0, 0, 200, 70 },
        .{ "c2", "m3", 100, 50, 100, 10 },
        .{ "d1", "m4", 0, 0, 200, 70 },
        .{ "d2", "m4", 100, 50, 100, 10 },
        .{ "e1", "m5", 100, 0, 220, 70 },
        .{ "e2", "m5", 200, 60, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 0; column-fill: auto; height: 100px; width: 300px; margin-bottom: 10px; position: relative }</style>
        \\<div class=mc id=m1><div id=a1 style="border-bottom: 50px solid; background: green"><div style="height: 70px"></div></div><div id=a2 style="height: 10px"></div></div>
        \\<div class=mc id=m2><div id=b1 style="border-bottom: 50px solid; height: 70px; background: green"></div><div id=b2 style="height: 10px"></div></div>
        \\<div class=mc id=m3><div id=c1 style="border-bottom: 50px solid; min-height: 70px; background: green"></div><div id=c2 style="height: 10px"></div></div>
        \\<div class=mc id=m4><div id=d1 style="padding-bottom: 50px; background: green"><div style="height: 70px"></div></div><div id=d2 style="height: 10px"></div></div>
        \\<div class=mc id=m5><div style="height: 50px"></div><div id=e1 style="border: 60px solid; height: 10px; background: green"></div><div id=e2 style="height: 10px"></div></div>
    , &cases));
}

test "what is positioned absolutely in a fieldset's rendered legend higher than the columns broken by their height alone, its rectangle the one its pieces make, as Chrome 158 has it (css-break/fieldset-009)" {
    const cases = [_]Case{
        .{ "b_1", "b_m", 0, 0, 50, 100 },
        .{ "b_2", "b_m", 25, 0, 75, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=b_m style="columns: 4; column-fill: auto; gap: 0; width: 100px; height: 100px; background: red"><fieldset style="position: relative; margin: 0; border: none; padding: 0"><legend><div id=b_1 style="left: 0; position: absolute; width: 100%; height: 120px; background: green"></div><div style="height: 120px"></div><div id=b_2 style="left: 0; position: absolute; width: 100%; height: 70%; background: green"></div><div style="height: 280px"></div></legend></fieldset></div>
    , &cases));
}

test "what a block that clones its decorations holds broken across columns as Chrome 158 breaks it: each piece between the clone's block-start and block-end decorations, a block with a border of its own and a monolithic block in it" {
    const cases = [_]Case{
        .{ "c1", "m1", 0, 0, 300, 100 },
        .{ "c1a", "m1", 8, 8, 284, 84 },
        .{ "c2", "m2", 0, 0, 300, 100 },
        .{ "c2a", "m2", 8, 8, 284, 84 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 0; column-fill: auto; height: 100px; width: 300px; margin-bottom: 10px; position: relative }</style>
        \\<div class=mc id=m1><div id=c1 style="border: 5px solid blue; padding: 3px; box-decoration-break: clone; background: yellow"><div id=c1a style="height: 170px; background: green"></div></div></div>
        \\<div class=mc id=m2><div id=c2 style="border: 5px solid blue; padding: 3px; box-decoration-break: clone"><div id=c2a style="background: green; border-top: 4px solid red"><div style="height: 60px"></div><div style="height: 60px; contain: size"></div><div style="height: 40px"></div></div></div></div>
    , &cases));
}

test "pictures that cannot be had in columns as Chrome 158 breaks them: an image shown by its fallback content - a frame of its size, its icon and its text - or by its grey line monolithic, moved whole to the next column" {
    const cases = [_]Case{
        .{ "a1", "m1", 0, 0, 100, 30 },
        .{ "i1", "m1", 100, 0, 100, 50 },
        .{ "a2", "m2", 0, 0, 100, 30 },
        .{ "i2", "m2", 100, 0, 100, 50 },
        .{ "a3", "m3", 0, 0, 100, 30 },
        .{ "i3", "m3", 100, 0, 100, 50 },
        .{ "a4", "m4", 0, 0, 100, 30 },
        .{ "i4", "m4", 0, 30, 80, 16 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; width: 200px; height: 60px; margin-bottom: 10px; position: relative }</style>
        \\<div class=mc id=m1><div id=a1 style="height: 30px"></div><img id=i1 src="missing.png" width=100 height=50 style="display: block"></div>
        \\<div class=mc id=m2><div id=a2 style="height: 30px"></div><img id=i2 width=100 height=50 style="display: block"></div>
        \\<div class=mc id=m3><div id=a3 style="height: 30px"></div><img id=i3 src="missing.png" alt="Hello world" width=100 height=50 style="display: block"></div>
        \\<div class=mc id=m4><div id=a4 style="height: 30px"></div><img id=i4 src="missing.png" alt="Hello world" style="display: block; width: 80px"></div>
    , &cases));
}

test "floats broken across columns as Chrome 158 breaks them: each where it may at the column's end, beside the flow broken where it breaks - one whose height is given too -, one that avoids a break in it or cannot break before the column's end moved whole to the next, an image moved whole, a clearance below the float's last piece" {
    const cases = [_]Case{
        .{ "f1", "m1", 0, 0, 130, 100 },
        .{ "f1b", "m1", 40, 0, 160, 100 },
        .{ "f1c", "m1", 100, 50, 100, 10 },
        .{ "f2", "m2", 0, 0, 130, 100 },
        .{ "f2c", "m2", 0, 50, 100, 10 },
        .{ "f3", "m3", 0, 0, 130, 100 },
        .{ "f3b", "m3", 40, 0, 160, 100 },
        .{ "f3c", "m3", 100, 30, 100, 10 },
        .{ "f4", "m4", 100, 0, 30, 60 },
        .{ "f4b", "m4", 40, 0, 160, 100 },
        .{ "f5", "m5", 100, 0, 30, 50 },
        .{ "f5b", "m5", 0, 0, 200, 100 },
        .{ "f6", "m6", 0, 0, 200, 100 },
        .{ "f6b", "m6", 200, 0, 0, 30 },
        .{ "f7", "m7", 100, 0, 30, 70 },
        .{ "f7b", "m7", 0, 0, 200, 100 },
        .{ "f8", "m8", 0, 0, 30, 30 },
        .{ "f8b", "m8", 0, 0, 100, 90 },
        .{ "f8d", "m8", 100, 0, 30, 30 },
        .{ "f8e", "m8", 0, 0, 200, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 80px } .j { contain: size; height: 30px } .fl { float: left; width: 30px; background: green } </style>
        \\<div class=mc id=m1><div class=fl id=f1><div class=k></div><div class=j></div></div><div id=f1b style="height: 150px; margin-left: 40px; background: blue"></div><div id=f1c style="height: 10px"></div></div>
        \\<div class=mc id=m2><div style="height: 50px"></div><div class=fl id=f2 style="height: 120px"></div><div id=f2c style="height: 10px"></div></div>
        \\<div class=mc id=m3><div style="height: 50px"></div><div class=fl id=f3><div class=j></div><div class=j></div></div><div id=f3b style="height: 80px; margin-left: 40px"></div><div id=f3c style="clear: left; height: 10px"></div></div>
        \\<div class=mc id=m4><div style="height: 50px"></div><div class=fl id=f4 style="break-inside: avoid; height: 60px"></div><div id=f4b style="height: 80px; margin-left: 40px"></div></div>
        \\<div class=mc id=m5><div style="height: 90px"></div><div class=fl id=f5 style="border-top: 20px solid blue"><div class=j></div></div><div id=f5b style="height: 30px"></div></div>
        \\<div class=mc id=m6><div style="height: 50px"></div><div class=fl id=f6 style="width: 100%"><div class=j></div><div class=j></div></div><div id=f6b style="display: flow-root; height: 80px"></div></div>
        \\<div class=mc id=m7><div style="height: 50px"></div><img class=fl id=f7 style="height: 70px"><div id=f7b style="height: 80px"></div></div>
        \\<div class=mc id=m8><div class=fl id=f8 style="height: 30px"></div><div id=f8b style="height: 90px"></div><div class=fl id=f8d style="height: 30px"><div class=j></div></div><div id=f8e style="height: 30px"></div></div>
    , &cases));
}

test "boxes broken across columns found where Chrome 158 finds them: one positioned absolutely in a fieldset's rendered legend higher than the columns in each column it is broken into by their height alone (css-break/fieldset-009)" {
    const points = [_]Point{
        .{ 10, 50, "b_1" },
        .{ 30, 10, "b_1" },
        .{ 30, 50, "b_2" },
        .{ 60, 50, "b_2" },
        .{ 90, 90, "b_2" },
    };
    try testing.expectEqual(@as(usize, 0), try misses(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=b_m style="columns: 4; column-fill: auto; gap: 0; width: 100px; height: 100px; background: red"><fieldset style="position: relative; margin: 0; border: none; padding: 0"><legend><div id=b_1 style="left: 0; position: absolute; width: 100%; height: 120px; background: green"></div><div style="height: 120px"></div><div id=b_2 style="left: 0; position: absolute; width: 100%; height: 70%; background: green"></div><div style="height: 280px"></div></legend></fieldset></div>
    , &points));
}

test "boxes broken across columns before their block-end border or padding not found below where what they hold ends in the column, as Chrome 158 finds them, and found where the border or padding is in the next" {
    const points = [_]Point{
        .{ 50, 85, "m1" },
        .{ 150, 25, "a1" },
        .{ 150, 55, "a2" },
        .{ 50, 195, "m2" },
        .{ 150, 140, "b1" },
        .{ 150, 165, "b2" },
        .{ 50, 305, "m3" },
        .{ 150, 395, "m4" },
        .{ 150, 445, "e1" },
        .{ 250, 445, "e1" },
        .{ 250, 470, "e1" },
        .{ 250, 505, "e2" },
    };
    try testing.expectEqual(@as(usize, 0), try misses(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 0; column-fill: auto; height: 100px; width: 300px; margin-bottom: 10px; position: relative }</style>
        \\<div class=mc id=m1><div id=a1 style="border-bottom: 50px solid; background: green"><div style="height: 70px"></div></div><div id=a2 style="height: 10px"></div></div>
        \\<div class=mc id=m2><div id=b1 style="border-bottom: 50px solid; height: 70px; background: green"></div><div id=b2 style="height: 10px"></div></div>
        \\<div class=mc id=m3><div id=c1 style="border-bottom: 50px solid; min-height: 70px; background: green"></div><div id=c2 style="height: 10px"></div></div>
        \\<div class=mc id=m4><div id=d1 style="padding-bottom: 50px; background: green"><div style="height: 70px"></div></div><div id=d2 style="height: 10px"></div></div>
        \\<div class=mc id=m5><div style="height: 50px"></div><div id=e1 style="border: 60px solid; height: 10px; background: green"></div><div id=e2 style="height: 10px"></div></div>
    , &points));
}

test "balanced columns of flex items side by side broken each where it may, as Chrome 158 balances them: what the items grow by where they break taken into the columns' height - laid out again the higher where they came out in more columns than there are -, a container laid out twice in a column flex not pushing its items' content down twice (html.library 1.56's review)" {
    const cases = [_]Case{
        .{ "m1", "m1", 0, 0, 200, 120 },
        .{ "r1", "m1", 0, 0, 200, 120 },
        .{ "r1a", "m1", 0, 0, 145, 120 },
        .{ "r1b", "m1", 50, 0, 145, 120 },
        .{ "r1c", "m1", 100, 97, 100, 20 },
        .{ "m2", "m2", 0, 0, 200, 290 },
        .{ "r2", "m2", 0, 0, 200, 120 },
        .{ "r2a", "m2", 0, 0, 145, 120 },
        .{ "r2b", "m2", 50, 0, 145, 120 },
        .{ "r2c", "m2", 100, 97, 100, 20 },
        .{ "m3", "m3", 0, 0, 300, 80 },
        .{ "r3", "m3", 0, 0, 300, 80 },
        .{ "r3a", "m3", 0, 0, 45, 60 },
        .{ "r3b", "m3", 50, 0, 145, 80 },
        .{ "r3d", "m3", 100, 0, 145, 80 },
        .{ "r3e", "m3", 150, 0, 145, 80 },
        .{ "r3c", "m3", 200, 60, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; width: 200px; margin-bottom: 10px } .f { display: flex; gap: 5px } .f > div { width: 45px; background: green } .k { contain: size; height: 10px }</style>
        \\<div class=mc id=m1><div class=f id=r1><div id=r1a><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div><div id=r1b><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div></div><div style="height: 7px"></div><div id=r1c style="height: 20px"></div></div>
        \\<div style="display: flex; flex-direction: column; height: 300px"><div class=mc id=m2 style="flex: 1"><div class=f id=r2><div id=r2a><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div><div id=r2b><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div></div><div style="height: 7px"></div><div id=r2c style="height: 20px"></div></div></div>
        \\<div class=mc id=m3 style="columns: 3; width: 300px"><div class=f id=r3 style="flex-wrap: wrap; width: 100px"><div id=r3a style="height: 60px"></div><div id=r3b><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div><div id=r3d style="height: 50px"></div><div id=r3e><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div></div><div id=r3c style="height: 10px"></div></div>
    , &cases));
}

test "balanced columns whose content ends in margins, as Chrome 158 balances them (html.library 1.57): the first guess at their height taken with the margins at the end, collapsed, each one after it grown by the least that more content needs, the margins at the end of a column truncated" {
    const cases = [_]Case{
        .{ "m1", "m1", 0, 0, 200, 75 },
        .{ "b1", "m1", 0, 0, 200, 75 },
        .{ "m2", "m2", 0, 0, 200, 80 },
        .{ "b2z", "m2", 100, 70, 100, 0 },
        .{ "m3", "m3", 0, 0, 200, 80 },
        .{ "m4", "m4", 0, 0, 200, 80 },
        .{ "b4z", "m4", 100, 20, 100, 50 },
        .{ "m5", "m5", 0, 0, 200, 75 },
        .{ "b5a", "m5", 0, 0, 200, 75 },
        .{ "m6", "m6", 0, 0, 200, 75 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 10px }</style>
        \\<div class=mc id=m1><div id=b1 style="margin-bottom: 50px"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div></div>
        \\<div class=mc id=m2><div id=b2 style="margin-bottom: 50px"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div><div id=b2z></div></div>
        \\<div class=mc id=m3><div id=b3 style="padding-bottom: 50px"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div></div>
        \\<div class=mc id=m4><div id=b4><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div><div id=b4z style="height: 50px"></div></div>
        \\<div class=mc id=m5><div id=b5 style="margin-bottom: 50px"><div id=b5a style="margin-bottom: 30px"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div></div></div>
        \\<div class=mc id=m6 style="columns: 3"><div id=b6 style="margin-bottom: 25px"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></div></div>
    , &cases));
}

test "tables broken across columns as Chrome 158 breaks them (html.library 1.57): its head and its foot not repeated, the foot after the last body row whatever its place in the source, a row broken where its cells' content is, and the cells of a row broken laid at their tops whatever their vertical-align" {
    const cases = [_]Case{
        .{ "c1", "m1", 0, 0, 200, 10 },
        .{ "h1r", "m1", 0.5, 10.5, 199, 21 },
        .{ "r1", "m1", 0.5, 31.5, 199, 21 },
        .{ "r4", "m1", 0.5, 94.5, 199, 21 },
        .{ "r5", "m1", 0.5, 0, 419, 120 },
        .{ "r6", "m1", 220.5, 16.5, 199, 21 },
        .{ "r8", "m1", 220.5, 58.5, 199, 21 },
        .{ "f1r", "m1", 220.5, 79.5, 199, 21 },
        .{ "s1", "m2", 0.5, 70.5, 199, 21 },
        .{ "s2", "m2", 0.5, 0, 419, 120 },
        .{ "s2m", "m2", 100.5, 92, 98.5, 10 },
        .{ "s3", "m2", 220.5, 40.5, 199, 21 },
        .{ "u2m", "m3", 100.5, 92, 98.5, 10 },
        .{ "u3", "m3", 220.5, 40.5, 199, 21 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 20px; width: 640px; height: 120px; column-fill: auto; margin-bottom: 10px; position: relative } table { border-collapse: collapse; width: 100% } td { padding: 0; height: 20px; border: 1px solid } .k { contain: size; height: 10px }</style>
        \\<div class=mc id=m1><table id=t1><caption id=c1><div class=k></div></caption><thead id=h1><tr id=h1r><td></td></tr></thead><tfoot id=f1><tr id=f1r><td></td></tr></tfoot><tbody><tr id=r1><td></td></tr><tr id=r2><td></td></tr><tr id=r3><td></td></tr><tr id=r4><td></td></tr><tr id=r5><td></td></tr><tr id=r6><td></td></tr><tr id=r7><td></td></tr><tr id=r8><td></td></tr></tbody></table></div>
        \\<div class=mc id=m2><div style="height: 70px"></div><table id=t2><tr id=s1><td></td><td></td></tr><tr id=s2><td style="height: auto"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></td><td style="vertical-align: middle"><div id=s2m class=k></div></td></tr><tr id=s3><td></td><td></td></tr></table></div>
        \\<div class=mc id=m3><div style="height: 70px"></div><table id=t3><tr id=u1><td></td><td></td></tr><tr id=u2><td style="height: auto"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div></td><td style="vertical-align: bottom"><div id=u2m class=k></div></td></tr><tr id=u3><td></td><td></td></tr></table></div>
    , &cases));
}

test "a table row spanning rows broken across columns as Chrome 158 breaks it (html.library 1.57): the rows after it broken as the flow breaks them, what the spanning cell holds broken where it breaks at the column's end" {
    const cases = [_]Case{
        .{ "g1", "m1", 0.5, 60.5, 199, 21 },
        .{ "g2a", "m1", 0.5, 81.5, 99.5, 23.65625 },
        .{ "sk", "m1", 320.5, 0, 98.5, 10 },
        .{ "g3", "m1", 0.5, 0, 419, 120 },
        .{ "g4", "m1", 220.5, 8.8125, 199, 23.6875 },
        .{ "g5", "m1", 220.5, 32.5, 199, 21 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 20px; width: 640px; height: 120px; column-fill: auto; position: relative } table { border-collapse: collapse; width: 100% } td { padding: 0; height: 20px; border: 1px solid } .k { contain: size; height: 10px }</style>
        \\<div class=mc id=m1><div style="height: 60px"></div><table><tr id=g1><td></td><td></td></tr><tr id=g2><td id=g2a></td><td rowspan=3 style="height: auto"><div class=k></div><div class=k></div><div class=k></div><div id=sk class=k></div><div class=k></div><div class=k></div><div class=k></div></td></tr><tr id=g3><td></td></tr><tr id=g4><td></td></tr><tr id=g5><td></td><td></td></tr></table></div>
    , &cases));
}

test "columns placed as Chrome 158 places them (html.library 1.57): each the room and a gap shared out among them so many times, on the nearest 64th of a pixel, each as wide as the share less the gap rounded down" {
    const cases = [_]Case{
        .{ "a1", "m2", 0, 0, 186.65625, 50 },
        .{ "a2", "m2", 206.671875, 0, 186.65625, 50 },
        .{ "a3", "m2", 413.328125, 0, 186.65625, 50 },
        .{ "b2", "m3", 87.71875, 0, 74.703125, 50 },
        .{ "b3", "m3", 175.421875, 0, 74.703125, 50 },
        .{ "b4", "m3", 263.140625, 0, 74.703125, 50 },
        .{ "b5", "m3", 350.859375, 0, 74.703125, 50 },
        .{ "b6", "m3", 438.578125, 0, 74.703125, 50 },
        .{ "b7", "m3", 526.28125, 0, 74.703125, 50 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0 } .mc { columns: 3; column-gap: 20px; width: 600px; height: 50px; column-fill: auto; position: relative } .mc div { height: 50px }</style>
        \\<div class=mc id=m2><div id=a1></div><div id=a2></div><div id=a3></div></div>
        \\<div class=mc id=m3 style="width: 601px; columns: 7; column-gap: 13px"><div id=b1></div><div id=b2></div><div id=b3></div><div id=b4></div><div id=b5></div><div id=b6></div><div id=b7></div></div>
    , &cases));
}

/// An element, the multi-column container it is in, and its rectangle in
/// Chrome from that container's border box: across, down, wide, high.
const Case = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's, the page
/// `source` laid out 800 by 600 pixels.
fn mismatches(source: []const u8, cases: []const Case) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const m = tree.findId(doc.public.node, c[1]) orelse return error.NoSuchElement;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const mb = page.nodeBox(m) orelse return error.NoBox;
        const got = [4]i32{ r.x - mb.x, r.y - mb.y, r.width, r.height };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[2], c[3], c[4], c[5] }, names) |g, want, name| {
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

/// A point on the page, in pixels, and the element Chrome finds there
/// (`document.elementFromPoint`).
const Point = struct { i32, i32, []const u8 };

/// How many of `points` the page `source`, laid out 800 by 600 pixels,
/// does not find Chrome's element at.
fn misses(source: []const u8, points: []const Point) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    var wrong: usize = 0;
    for (points) |pt| {
        const want = tree.findId(doc.public.node, pt[2]) orelse return error.NoSuchElement;
        const got = if (page.hit(pt[0] * unit, pt[1] * unit)) |h| h.node else null;
        if (got != want) {
            const name = if (got) |g| tree.attributeValue(g, "id") orelse "?" else "none";
            std.debug.print("({d}, {d}): #{s}, Chrome #{s}\n", .{ pt[0], pt[1], name, pt[2] });
            wrong += 1;
        }
    }
    return wrong;
}
