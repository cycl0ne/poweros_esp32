// SPDX-License-Identifier: MIT
//! An inline `<svg>`'s geometry properties (html.library 1.79, with
//! css.library 1.49): `x`, `y`, `cx`, `cy`, `r`, `rx`, `ry` and `d` of
//! the page's sheets written into the file svg.datatype draws, over
//! the element's attributes, as Chrome 159 draws them; an `auto` radius
//! left out so that it takes the other one's.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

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

    fn file(laid: *Laid) []const u8 {
        return laid.pictures.file[0..laid.pictures.file_len];
    }

    fn expectHas(laid: *Laid, part: []const u8) !void {
        if (mem.indexOf(u8, laid.file(), part) == null) {
            std.debug.print("not in the file: {s}\n{s}\n", .{ part, laid.file() });
            return error.TestExpectedEqual;
        }
    }

    fn expectHasNot(laid: *Laid, part: []const u8) !void {
        if (mem.indexOf(u8, laid.file(), part) != null) {
            std.debug.print("in the file: {s}\n{s}\n", .{ part, laid.file() });
            return error.TestExpectedEqual;
        }
    }
};

test "an inline svg's geometry from the page's sheet (1.79): x, cx, r and a percentage over the attributes, an auto rx not written" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>rect { x: 10px; y: 25% } circle { cx: 30px; r: 4px } ellipse { rx: auto }</style>
        \\<svg width=100 height=100 viewBox="0 0 100 100"><rect x=50 y=50 width=10 height=10 /><circle cx=5 cy=6 r=2 /><ellipse cx=5 cy=5 rx=3 ry=4 /></svg>
    );
    defer laid.deinit();
    try laid.expectHas("x=\"10\"");
    try laid.expectHas("y=\"25%\"");
    try laid.expectHasNot("x=\"50\"");
    try laid.expectHas("cx=\"30\"");
    try laid.expectHas("cy=\"6\"");
    try laid.expectHas("r=\"4\"");
    try laid.expectHasNot("rx=\"3\"");
    try laid.expectHas("ry=\"4\"");
}

test "an inline svg's path from the page's sheet (1.79): d's path() written over the attribute, none written as nothing to draw" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>#a { d: path("M 0 0 H 10 V 10 Z") } #b { d: none }</style>
        \\<svg width=100 height=100 viewBox="0 0 100 100"><path id=a d="M 50 50 h 5 v 5 z" /><path id=b d="M 20 20 h 5 v 5 z" /></svg>
    );
    defer laid.deinit();
    try laid.expectHas("M 0 0 H 10 V 10 Z");
    try laid.expectHasNot("M 50 50");
    try laid.expectHasNot("M 20 20");
}
