// SPDX-License-Identifier: MIT
//! Host tests of round r36's review of the quirks row (html.library
//! 1.74): the percentage height quirk (the Quirks standard's 3.5) as
//! Chrome 159.0.8154.112 lays it out - through blocks of `height: auto`
//! to a flex item stretched as high as its line, not past a column flex
//! container's item; for a height alone, so neither `top: 100%` nor a
//! replaced box's `min-height` and `max-height` take a percentage of
//! the height it passes down. The numbers are Chrome's, of the same
//! pages (scratchpad REVIEW36A/c1, c2).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

/// An element's top from the root's and its height, in pixels.
const Rect = struct { []const u8, f64, f64 };

fn mismatchesOf(text: []const u8, cases: []const Rect) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = 64 };
    const doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    const root = tree.findId(doc.public.node, "root") orelse return error.NoSuchElement;
    const rb = page.nodeBox(root) orelse return error.NoBox;
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const got = [2]i32{ r.y - rb.y, r.height };
        for (got, [2]f64{ c[1], c[2] }, [2][]const u8{ "y", "height" }) |g, want, name| {
            if (want < 0) continue;
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (@abs(g - in64) > 1) {
                std.debug.print("#{s}: {s} {d:.4}, Chrome {d:.4}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

test "quirks mode: a percentage height through auto blocks to a stretched flex item, not a column one's" {
    const page =
        \\<html id=root><body style="margin:0">
        \\<div style="height:80px"><div style="display:flex;flex-direction:column"><div><div><div id=a style="display:inline-block;height:75%;min-height:10px;width:50px;vertical-align:top"></div><div style="display:inline-block;height:50px;width:50px;vertical-align:top"></div></div></div></div></div>
        \\<div style="height:80px"><div style="display:flex"><div><div><div id=b style="display:inline-block;height:75%;min-height:10px;width:50px;vertical-align:top"></div><div style="display:inline-block;height:50px;width:50px;vertical-align:top"></div></div></div></div></div>
        \\<div style="height:80px"><div style="display:grid"><div><div><div id=c style="display:inline-block;height:75%;min-height:10px;width:50px;vertical-align:top"></div><div style="display:inline-block;height:50px;width:50px;vertical-align:top"></div></div></div></div></div>
        \\</body></html>
    ;
    const cases = [_]Rect{ .{ "a", -1, 10 }, .{ "b", -1, 37.5 }, .{ "c", -1, 37.5 } };
    try testing.expectEqual(@as(usize, 0), try mismatchesOf(page, &cases));
}

test "quirks mode: the quirk's height for a height alone - not an inset, nor a replaced box's limits" {
    const page =
        \\<html id=root><body style="margin:0">
        \\<div style="height:200px;width:200px"><div id=p1><div id=rel style="position:relative;height:100%;top:100%"></div></div></div>
        \\<div style="height:200px;width:200px"><div><canvas id=c1 style="display:block;width:50px;height:0px;min-height:100%"></canvas></div></div>
        \\<div style="height:200px;width:200px"><div><canvas id=c2 style="display:block;width:50px;height:50%;min-height:100%"></canvas></div></div>
        \\<div style="height:200px;width:200px"><div><canvas id=c3 style="display:block;width:50px;height:100%;max-height:50%"></canvas></div></div>
        \\<div style="height:200px;width:200px"><div><div id=d1 style="height:0px;min-height:100%"></div></div></div>
        \\</body></html>
    ;
    const cases = [_]Rect{
        // `top: 100%` of the parent's height, which is not known: none.
        .{ "p1", 0, 200 },   .{ "rel", 0, 200 },
        .{ "c1", 200, 0 },   .{ "c2", 400, 100 },
        .{ "c3", 600, 200 },
        // A block's `min-height` takes it, as Chrome 159 has it (its
        // percentage-height-quirk-min-height-002 fails).
        .{ "d1", 800, 200 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesOf(page, &cases));
}

/// An element's left and top from the root's, in pixels.
const Place = struct { []const u8, f64, f64 };

fn misplacedOf(text: []const u8, cases: []const Place) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = 64 };
    const doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    const root = tree.findId(doc.public.node, "root") orelse return error.NoSuchElement;
    const rb = page.nodeBox(root) orelse return error.NoBox;
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const got = [2]i32{ r.x - rb.x, r.y - rb.y };
        for (got, [2]f64{ c[1], c[2] }, [2][]const u8{ "x", "y" }) |g, want, name| {
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (@abs(g - in64) > 1) {
                std.debug.print("#{s}: {s} {d:.4}, Chrome {d:.4}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

test "an inline box positioned relatively moves the floats and the boxes positioned absolutely it holds" {
    // css/CSS2/positioning/abspos-inline-008 and Chrome 159 (REVIEW36A
    // c7): the static positions, inline-level and block-level, and a
    // float, all moved by the span's insets. No text before what is
    // measured across, lines 20px high: the numbers whatever the font.
    const page =
        \\<!doctype html><html id=root><body style="margin:0;line-height:20px">
        \\<div style="position:relative;left:100px;width:100px"><span style="position:relative;left:-50px;top:30px"><div id=a style="position:absolute;display:inline-block;width:10px;height:10px"></div><div id=f style="position:fixed;display:inline-block;width:10px;height:10px"></div><span id=fl style="float:left;width:10px;height:10px"></span>x</span></div>
        \\<div style="width:300px"><span style="position:relative;left:-50px;top:30px">x<div id=b style="position:absolute;width:10px;height:10px"></div></span></div>
        \\</body></html>
    ;
    const cases = [_]Place{ .{ "a", 60, 30 }, .{ "f", 60, 30 }, .{ "fl", 50, 30 }, .{ "b", -50, 70 } };
    try testing.expectEqual(@as(usize, 0), try misplacedOf(page, &cases));
}
