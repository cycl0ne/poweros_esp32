// SPDX-License-Identifier: MIT
//! An inline `<svg>` without a `viewBox` at another size than its own
//! `width` and `height` (html.library 1.61): drawn a unit a pixel, as
//! Chrome 158 draws it - its file written without them, which
//! svg.datatype 1.19 would stretch it from as Chrome stretches an
//! `<img>`'s -, its natural size and ratio theirs as the page reads
//! them, a foreignObject in it placed unscaled. Against Chrome's
//! getBoundingClientRect, in pixels.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;
const Node = tree.Node;
const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: page_tests.HostPictures = .{},

    fn init(laid: *Laid, text: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = laid.pictures.pictures(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn box(laid: *Laid, id: []const u8) ?*const Box {
        const n = tree.findId(laid.doc.public.node, id) orelse return null;
        return find(laid.page.root orelse return null, n);
    }

    fn find(b: *const Box, n: *const Node) ?*const Box {
        if (b.node == n and b.pseudo == .none and !b.flags.anonymous) return b;
        var c = b.first;
        while (c) |x| : (c = x.next) {
            if (find(x, n)) |f| return f;
        }
        return null;
    }

    /// The size of `id`'s box as Chrome has it, in pixels.
    fn expectSize(laid: *Laid, id: []const u8, width: i32, height: i32) !void {
        const b = laid.box(id) orelse return error.NoBox;
        if (b.width != width * unit or b.height != height * unit) {
            std.debug.print("#{s}: {d}x{d} (64ths), Chrome {d}x{d} pixels\n", .{ id, b.width, b.height, width, height });
            return error.TestExpectedEqual;
        }
    }
};

test "an inline svg's natural size without a viewBox: its width and height attributes, their ratio, 300 by 150 without (Chrome 158)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } svg { display: block }</style>
        \\<svg id=a width=100 height=50></svg>
        \\<svg id=b width=100 height=25 style="width: 200px; height: auto"></svg>
        \\<svg id=c style="width: auto; height: auto"></svg>
        \\<svg id=d width=100 style="height: auto"></svg>
        \\<svg id=e width=2em height=1em style="font-size: 20px; width: auto; height: auto"></svg>
        \\<svg id=f width=50% height=40 style="width: auto"></svg>
        \\<svg id=g width=100 height=100 style="width: 200px"></svg>
    );
    defer laid.deinit();
    try laid.expectSize("a", 100, 50);
    try laid.expectSize("b", 200, 50);
    try laid.expectSize("c", 300, 150);
    try laid.expectSize("d", 100, 150);
    try laid.expectSize("e", 40, 20);
    try laid.expectSize("f", 300, 40);
    try laid.expectSize("g", 200, 100);
}

test "an inline svg's file: without a viewBox written without its width and height, drawn at its box's size a unit a pixel; with one as before" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><svg id=s width=100 height=100 style="width: 200px"><rect width=150 height=10 /></svg>
    );
    var file = laid.pictures.file[0..laid.pictures.file_len];
    try testing.expect(mem.indexOf(u8, file, "<svg") != null);
    try testing.expect(mem.indexOf(u8, file, "width=\"100\"") == null);
    try testing.expect(mem.indexOf(u8, file, "height=\"100\"") == null);
    try testing.expect(mem.indexOf(u8, file, "<rect width=\"150\" height=\"10\"") != null);
    laid.deinit();
    try laid.init(
        \\<!DOCTYPE html><svg id=s width=100 height=100 viewBox="0 0 10 10" style="width: 200px"></svg>
    );
    defer laid.deinit();
    file = laid.pictures.file[0..laid.pictures.file_len];
    try testing.expect(mem.indexOf(u8, file, "width=\"100\" height=\"100\" viewBox=\"0 0 10 10\"") != null);
}

test "a foreignObject in an svg without a viewBox at another size: placed a unit a pixel, not scaled from the svg's width and height (Chrome 158)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg id=s width=100 height=100 style="display: block; width: 200px; height: 50px"><foreignObject id=fo x=10 y=5 width=50 height=20><div>x</div></foreignObject></svg>
    );
    defer laid.deinit();
    try laid.expectSize("s", 200, 50);
    const f = laid.box("fo").?.foreign.?;
    const m = f.matrix;
    const got = [6]f32{ m.a, m.b, m.c, m.d, m.e, m.f };
    const want = [6]f32{ 1, 0, 0, 1, 10, 5 };
    for (got, want) |g, e| {
        if (@abs(g - e) > 1e-3) {
            std.debug.print("#fo: matrix {any}, Chrome {any}\n", .{ got, want });
            return error.TestExpectedEqual;
        }
    }
}
