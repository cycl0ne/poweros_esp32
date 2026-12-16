// SPDX-License-Identifier: MIT
//! Orthogonal flex items as Chrome 159 lays them out (html.library 1.70's
//! review): a vertical item's margins and paddings of a percentage, of
//! its row's width, leaving its lines the less room; in a column, whose
//! main axis runs along its lines, its flex base size its max-content
//! width along them and its least size its min-content one; its
//! `height`, `min-height` and `max-height` percentages, of a container of
//! no height, of the room it has along its lines - the viewport's height;
//! in a container as wide as its content asks, its paddings' and
//! margins' percentages of none as it is measured, its flex base size so
//! measured.
//! Each element's `offsetLeft`, `offsetTop`, `offsetWidth` and
//! `offsetHeight` in Chrome 159 at 800 by 600, measured in Ahem, whose
//! characters are as wide as their size, as the test's font (`seam.Fixed`)
//! sets each 20 wide at 20 pixels; in pixels from the section it is in.
//! A block's least width counting its `text-indent`, as Chrome 159
//! counts it. And grids and flex containers of crossing writing modes
//! nested deep
//! laid out in time, and laid out again - restyled, at another size - as
//! they are laid out first.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const dom = @import("../dom.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const style =
    \\<!DOCTYPE html><style>body { margin: 0; font: 20px/1 Ahem } .v { writing-mode: vertical-rl } .l { writing-mode: vertical-lr } section { margin-bottom: 10px; position: relative } .f { display: flex }</style>
;

test "orthogonal flex items as Chrome 159 lays them out (1.70's review): margins and paddings of a percentage of a row's width leave a vertical item's lines the less room, aligned or stretched" {
    const cases = [_]Case{
        .{ "p3a", "p3", 0, 0, 120, 100 },
        .{ "p6a", "p6", 20, 20, 40, 60 },
        .{ "q8a", "q8", 0, 0, 200, 160 },
        .{ "q8b", "q8", 216, 16, 40, 68 },
        .{ "q10a", "q10", 0, 0, 120, 120 },
        .{ "t10a", "t10", 16, 16, 120, 80 },
        .{ "t11a", "t11", 4, 4, 60, 92 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(style ++
        \\<section id=p3 class=f style="height:100px"><div class=v id=p3a style="padding:5%">XX XX</div></section>
        \\<section id=p6 class=f style="height:100px; width:400px"><div class=v id=p6a style="margin:5%">XX XX</div></section>
        \\<section id=q8 class=f style="height:100px"><div class=v id=q8a style="padding:10%">XX XX</div><div class=l id=q8b style="margin:2%">XX XX</div></section>
        \\<section id=q10 class=f style="height:100px; align-items:start"><div class=v id=q10a style="padding:5%">XX XX</div></section>
        \\<section id=t10 class=f style="height:100px"><div class=v id=t10a style="padding:5%; margin:2%">XX XX</div></section>
        \\<section id=t11 class=f style="height:100px; width:200px"><div class=v id=t11a style="padding:5%; margin:2%">XX XX</div></section>
    , &cases));
}

test "orthogonal items of a flex column as Chrome 159 flexes them (1.70's review): a vertical item's flex base size its text on one line, shrunk no lower than its longest word, grown from a basis of none; flex-basis content and a length; height min-content and max-content" {
    const cases = [_]Case{
        .{ "c2a", "c2", 0, 0, 300, 80 },
        .{ "c2b", "c2", 0, 80, 300, 40 },
        .{ "c5a", "c5", 0, 40, 300, 160 },
        .{ "c5b", "c5", 0, 0, 300, 40 },
        .{ "q12a", "q12", 0, 0, 300, 80 },
        .{ "q12b", "q12", 0, 80, 300, 40 },
        .{ "q13a", "q13", 0, 0, 300, 260 },
        .{ "q13b", "q13", 0, 260, 300, 40 },
        .{ "q15a", "q15", 0, 0, 300, 80 },
        .{ "q15b", "q15", 0, 80, 300, 100 },
        .{ "q19a", "q19", 0, 0, 300, 80 },
        .{ "q19b", "q19", 0, 80, 300, 70 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(style ++
        \\<section id=c2 class=f style="flex-direction:column; height:100px; width:300px"><div class=v id=c2a style="flex-grow:1">XXXX XXXX XXXX</div><div class=v id=c2b>XX</div></section>
        \\<section id=c5 class=f style="flex-direction:column-reverse; height:200px; width:300px"><div class=v id=c5a>XXXX XXXX XXXX</div><div class=v id=c5b>XX</div></section>
        \\<section id=q12 class=f style="flex-direction:column; height:100px; width:300px"><div class=v id=q12a>XXXX XXXX XXXX</div><div class=v id=q12b>XX</div></section>
        \\<section id=q13 class=f style="flex-direction:column; height:300px; width:300px"><div class=v id=q13a style="flex:1">XXXX XXXX XXXX</div><div class=v id=q13b>XX</div></section>
        \\<section id=q15 class=f style="flex-direction:column; width:300px"><div class=v id=q15a style="flex-basis:50px">XXXX XXXX XXXX</div><div class=v id=q15b style="flex-basis:content">XX XX</div></section>
        \\<section id=q19 class=f style="flex-direction:column; height:150px; width:300px"><div class=v id=q19a style="height:min-content">XXXX XXXX XXXX</div><div class=v id=q19b style="height:max-content">XX XX</div></section>
    , &cases));
}

test "percentages of an orthogonal flex item's height as Chrome 159 takes them (1.70's review): in a row or a column of no height, of one of a least height, of the viewport's height; in one of a greatest height, of that" {
    const cases = [_]Case{
        .{ "p4a", "p4", 0, 0, 20, 300 },
        .{ "c6a", "c6", 0, 0, 300, 300 },
        .{ "t1a", "t1", 0, 0, 60, 50 },
        .{ "t2a", "t2", 0, 0, 20, 300 },
        .{ "t4a", "t4", 0, 0, 800, 300 },
        .{ "t5a", "t5", 0, 0, 20, 300 },
        .{ "t7a", "t7", 0, 0, 20, 300 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(style ++
        \\<section id=p4 class=f><div class=v id=p4a style="height:50%">XX XX XX</div></section>
        \\<section id=c6 class=f style="flex-direction:column; width:300px"><div class=v id=c6a style="height:50%">XXXX XXXX XXXX</div></section>
        \\<section id=t1 class=f style="max-height:100px"><div class=v id=t1a style="height:50%">XX XX XX</div></section>
        \\<section id=t2 class=f style="min-height:100px"><div class=v id=t2a style="height:50%">XX XX XX</div></section>
        \\<section id=t4 class=f style="flex-direction:column"><div class=v id=t4a style="max-height:50%">XX XX XX XX XX XX XX XX XX XX XX XX XX XX XX XX XX</div></section>
        \\<section id=t5 class=f><div class=v id=t5a style="min-height:50%">XX XX</div></section>
        \\<section id=t7 class=f style="align-items:start"><div class=v id=t7a style="height:50%">XX XX XX</div></section>
    , &cases));
}

test "orthogonal items of a flex container as wide as its content asks as Chrome 159 lays them out (1.70's review): a vertical item's paddings and margins of a percentage of none as it is measured - its flex base size so measured, as Blink's layout cache keeps it -, its own room the container's height; of a container of a width given, of that" {
    const cases = [_]Case{
        .{ "y1a", "y1", 0, 0, 20, 100 },
        .{ "y1b", "y1", 0, 0, 20, 100 },
        .{ "y3b", "y3", 2, 2, 20, 96 },
        .{ "y4a", "y4", 0, 0, 40, 100 },
        .{ "y4b", "y4", 0, 0, 40, 100 },
        .{ "y8a", "y8", 0, 0, 60, 100 },
        .{ "y8b", "y8", 0, 0, 60, 100 },
        .{ "y12b", "y12", 0, 0, 20, 100 },
        .{ "z1b", "z1", 0, 0, 20, 100 },
        .{ "z2b", "z2", 0, 0, 44, 100 },
        .{ "z5a", "z5", 0, 0, 40, 100 },
        .{ "z7a", "z7", 0, 0, 50, 100 },
        .{ "z7b", "z7", 0, 0, 20, 100 },
        .{ "z7c", "z7", 20, 0, 30, 100 },
        .{ "w1b", "w1", 0, 0, 20, 100 },
        .{ "w3b", "w3", 0, 0, 20, 100 },
        .{ "w7b", "w7", 0, 0, 44, 100 },
        .{ "w8a", "w8", 0, 0, 30, 100 },
        .{ "w8b", "w8", 0, 0, 20, 100 },
        .{ "w10c", "w10", 20, 0, 20, 100 },
        .{ "w12b", "w12", 0, 0, 20, 100 },
        .{ "n3a", "n3", 0, 0, 40, 100 },
        .{ "n3c", "n3", 0, 0, 40, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(style ++
        \\<style>section { width: 200px; height: 100px } .i { display: inline-flex; height: 100% } .h { writing-mode: horizontal-tb }</style>
        \\<section id=y1><div id=y1a class=i><div class=v id=y1b style="padding:10%">XX XX</div></div></section>
        \\<section id=y3><div id=y3a class=i><div class=v id=y3b style="margin:10%">XX XX</div></div></section>
        \\<section id=y4><div id=y4a class=i><div class=v id=y4b style="padding:10%">XX XX XX</div></div></section>
        \\<section id=y8><div id=y8a class=i><div class=v id=y8b style="padding:10px">XX XX</div></div></section>
        \\<section id=y12><div id=y12a class=i><div class=v id=y12b style="padding:10%">XX</div></div></section>
        \\<section id=z1><div id=z1a class=i><div class=v id=z1b style="padding:10%; flex-shrink:0">XX XX</div></div></section>
        \\<section id=z2><div id=z2a style="display:flex; width:20px; height:100%"><div class=v id=z2b style="padding:10%">XX XX</div></div></section>
        \\<section id=z5><div id=z5a class=i><div class=v id=z5b style="padding:10%; flex-shrink:0">XX XX XX</div></div></section>
        \\<section id=z7><div id=z7a class=i><div class=v id=z7b style="padding:10%; flex-grow:1">XX XX</div><div id=z7c style="width:30px"></div></div></section>
        \\<section id=w1 style="display:flex"><div style="display:flex; height:100px"><div class=v id=w1b style="padding:10%">XX XX</div></div></section>
        \\<section id=w3 style="display:grid; grid-template-columns:auto 1fr"><div style="display:flex; height:100px"><div class=v id=w3b style="padding:10%">XX XX</div></div></section>
        \\<section id=w7><div style="display:inline-flex; width:20px; height:100px"><div class=v id=w7b style="padding:10%">XX XX</div></div></section>
        \\<section id=w8><div id=w8a style="display:inline-flex; min-width:30px; height:100px"><div class=v id=w8b style="padding:10%">XX XX</div></div></section>
        \\<section id=w10><div style="display:inline-flex; height:100px"><div class=v style="padding:10%">XX XX</div><div class=v id=w10c style="padding:10%">XX XX</div></div></section>
        \\<section id=w12><div style="display:inline-flex; height:100px"><div class=v id=w12b style="padding:10%; flex-basis:30px">XX XX</div></div></section>
        \\<section id=n3><div class=v id=n3a style="display:inline-block; height:100%"><div class=h style="display:flex; height:100%"><div class=v id=n3c>XX XX XX XX</div></div></div></section>
    , &cases));
}

test "a block's least width as Chrome 159 measures it (1.70's review): its first line's run as far in as text-indent sets it - a hanging one not, each-line's after a forced break too" {
    const cases = [_]Case{
        .{ "i1", "i1", 0, 0, 50, 40 },
        .{ "i2", "i2", 0, 0, 60, 40 },
        .{ "i3", "i3", 0, 0, 40, 40 },
        .{ "i4", "i4", 0, 0, 60, 40 },
        .{ "i5", "i5", 0, 0, 70, 40 },
        .{ "i6", "i6", 0, 0, 40, 40 },
        .{ "i7", "i7", 0, 0, 50, 40 },
        .{ "i8", "i8", 0, 0, 40, 40 },
        .{ "i9", "f9", 0, 0, 110, 20 },
        .{ "i10", "s10", 30, 0, 50, 40 },
        .{ "i11", "i11", 0, 0, 30, 40 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/1 Ahem } div { margin-bottom: 4px } .mc { width: min-content } .ib { display: inline-block }</style>
        \\<div id=i1 class=mc style="text-indent: 10px">XX XX</div>
        \\<div id=i2 class=mc style="text-indent: 30px">X XXX</div>
        \\<div id=i3 class=mc style="text-indent: -10px">XX XX</div>
        \\<div id=i4 class=mc style="text-indent: 10px">XX<br>XXX</div>
        \\<div id=i5 class=mc style="text-indent: 50px; overflow-wrap: anywhere">XX</div>
        \\<div id=i6 class=mc style="text-indent: 10%">XX XX</div>
        \\<div id=i7 class=mc style="text-indent: 10px each-line">XX<br>XX</div>
        \\<div id=i8 class=mc style="text-indent: 10px hanging">XX XX</div>
        \\<div id=f9 style="display: flex; text-indent: 10px"><div id=i9>XX XX</div></div>
        \\<div id=s10 style="width: 0; text-indent: 30px"><span id=i10 class=ib>X XX</span></div>
        \\<div id=i11 class=mc style="text-indent: 10px; word-break: break-all">XX</div>
    , &cases));
}

/// Grids, inline grids and flex containers, each an item of the one it
/// is in, their writing modes crossing at each level, `depth` deep.
fn nested(comptime depth: usize, comptime open: []const u8) []const u8 {
    comptime var s: []const u8 = "XX XXX XX";
    inline for (0..depth) |i| {
        s = open ++ " class=" ++ (if (i % 2 == 0) "v" else "h") ++ ">" ++ s ++ "<div>X XX</div></div>";
    }
    return s;
}

test "grids and flex containers of crossing writing modes nested twelve deep laid out in time (1.70's review): each orthogonal item measured once in each room while the page is placed, not again for each time its grid's rows are sized, nor at each level above" {
    const source = comptime style ++ "<style>.h { writing-mode: horizontal-tb }</style>" ++
        nested(12, "<div style=\"display: grid; grid-template-columns: auto auto\"") ++
        nested(12, "<div style=\"display: inline-grid; grid-template-columns: auto auto\"") ++
        nested(12, "<div style=\"display: flex\"");
    var laid = try Laid.init(source);
    defer laid.deinit();
    const before = laid.page.layout.fresh;
    try laid.page.layOut(800, 600);
    const fresh = laid.page.layout.fresh - before;
    // Some 25,000 blocks, nearly all in the layout that finds the page
    // holds a vertical box, which lays it out as one that holds none - a
    // grid's items twice at each level: 2 ^ 12 for each. html.library
    // 1.70 as first written laid out some 4 ^ 12 blocks for each in the
    // layout again, 1.69 some 3 ^ 12.
    try testing.expect(fresh < 50_000);
}

/// Orthogonal flows in flex containers and grids - their rooms from the
/// containers' heights, the viewport's, rows sized by them - and a box
/// (`w`) whose writing mode is changed.
const relaid_page = style ++
    \\<style>.g { display: grid; grid-template-columns: auto auto }</style>
    \\<section id=s1 class=f style="height:100px"><div class=v id=a1 style="padding:5%">XXXX XXXX XXXX</div><div id=w>XX XX XX</div></section>
    \\<section id=s2 class=f><div class=v id=a2>XXXX XXXX XXXX XXXX XXXX XXXX XXXX XXXX</div></section>
    \\<section id=s3 class=g><div class=v id=a3>XXXX XXXX XXXX</div><div class=v id=b3 style="grid-row: span 2">XX XX XX XX</div><div id=c3>XX</div></section>
    \\<section id=s4 class=f style="flex-direction:column; width:300px"><div class=v id=a4 style="height:50%">XXXX XXXX XXXX XXXX XXXX XXXX XXXX XXXX</div></section>
;

const relaid_ids = [_][]const u8{ "s1", "a1", "w", "s2", "a2", "s3", "a3", "b3", "c3", "s4", "a4" };

test "orthogonal flows laid out again (1.70's review): a box made vertical and horizontal again by its style, the viewport made lower and as it was - each as laid out first so" {
    var again = try Laid.init(relaid_page);
    defer again.deinit();
    try again.page.layOut(800, 600);
    try again.restyle("w", "writing-mode: vertical-lr");
    try again.page.layOut(800, 600);
    try again.page.layOut(800, 300);
    // Laid out first at 800 by 300, its box vertical.
    var lower = try Laid.init(relaid_page);
    defer lower.deinit();
    try lower.restyle("w", "writing-mode: vertical-lr");
    try lower.page.layOut(800, 300);
    try testing.expectEqual(@as(usize, 0), try differences(&again, &lower));
    try again.page.layOut(800, 600);
    var first = try Laid.init(relaid_page);
    defer first.deinit();
    try first.restyle("w", "writing-mode: vertical-lr");
    try first.page.layOut(800, 600);
    try testing.expectEqual(@as(usize, 0), try differences(&again, &first));
    // Horizontal again, as it was.
    try again.restyle("w", "writing-mode: horizontal-tb");
    try again.page.layOut(800, 600);
    var plain = try Laid.init(relaid_page);
    defer plain.deinit();
    try plain.page.layOut(800, 600);
    try testing.expectEqual(@as(usize, 0), try differences(&again, &plain));
}

/// How many of `relaid_ids` are not where and as large in `a` as in `b`.
fn differences(a: *Laid, b: *Laid) !usize {
    var wrong: usize = 0;
    for (relaid_ids) |id| {
        const x = a.page.nodeBox(tree.findId(a.doc.public.node, id) orelse return error.NoSuchElement) orelse return error.NoBox;
        const y = b.page.nodeBox(tree.findId(b.doc.public.node, id) orelse return error.NoSuchElement) orelse return error.NoBox;
        if (x.x != y.x or x.y != y.y or x.width != y.width or x.height != y.height) {
            std.debug.print("#{s}: laid out again {d},{d} {d}x{d}, first {d},{d} {d}x{d}\n", .{ id, x.x, x.y, x.width, x.height, y.x, y.y, y.width, y.height });
            wrong += 1;
        }
    }
    return wrong;
}

/// A page and its document, laid out on the test's font.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: *page_tests.HostStyler,
    fixed: *seam.Fixed,

    fn init(source: []const u8) !Laid {
        const styler = try testing.allocator.create(page_tests.HostStyler);
        errdefer testing.allocator.destroy(styler);
        styler.* = .{};
        const fixed = try testing.allocator.create(seam.Fixed);
        errdefer testing.allocator.destroy(fixed);
        fixed.* = .{ .share = 64 };
        const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
        errdefer doc.destroy();
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        return .{ .doc = doc, .page = page, .styler = styler, .fixed = fixed };
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
        testing.allocator.destroy(l.fixed);
        testing.allocator.destroy(l.styler);
    }

    fn restyle(l: *Laid, id: []const u8, given: []const u8) !void {
        const n: *tree.Node = @constCast(tree.findId(l.doc.public.node, id) orelse return error.NoSuchElement);
        if (!dom.setAttribute(l.doc, n, "style", given)) return error.OutOfMemory;
    }
};

const Case = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's, the page
/// `source` laid out 800 by 600 pixels in a font whose characters are as
/// wide as their size.
fn mismatches(source: []const u8, cases: []const Case) !usize {
    var laid = try Laid.init(source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    const doc = laid.doc;
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const m = tree.findId(doc.public.node, c[1]) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        const mb = laid.page.nodeBox(m) orelse return error.NoBox;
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
