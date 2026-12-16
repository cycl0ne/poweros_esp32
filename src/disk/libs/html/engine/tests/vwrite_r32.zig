// SPDX-License-Identifier: MIT
//! Orthogonal flows in flex, grid and block layout as Chrome 159 lays
//! them out (html.library 1.70): a `vertical-rl` box in a
//! `horizontal-tb` container has the container's height along its lines
//! where that is definite - a flex item in a row as thick as the line it
//! stretches in, else as its content asks within that height -, else the
//! initial containing block's height (CSS Writing Modes 3's 7.3, Blink's
//! orthogonal fallback inline size). Each element's
//! `getBoundingClientRect` in Chrome, measured in Ahem, whose characters
//! are as wide as their size, as the test's font (`seam.Fixed`) sets each
//! 20 wide at 20 pixels; in pixels across from the left of the section it
//! is in and down from its top.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const data = @import("../data.zig");

const unit = seam.unit;

test "orthogonal flows as Chrome 159 lays them out (1.70): a vertical-rl flex item in a row as tall as the row's definite height, stretched or not, wrapped or not, its margins and paddings; in a column as wide as the column; the initial containing block's height where none is definite; a grid item's area; a block's height and greatest height" {
    const cases = [_]Case{
        .{ "a1", "s1", 0, 0, 60, 100 },
        .{ "b1", "s1", 70, 0, 20, 100 },
        .{ "a2", "s2", 0, 0, 60, 100 },
        .{ "a3", "s3", 0, 0, 40, 600 },
        .{ "a4", "s4", 0, 0, 300, 280 },
        .{ "a5", "s5", 0, 0, 300, 100 },
        .{ "a6", "s6", 0, 0, 60, 100 },
        .{ "a7", "s7", 0, 0, 800, 100 },
        .{ "a8", "s8", 0, 0, 800, 100 },
        .{ "a9", "s9", 0, 0, 800, 860 },
        .{ "a10", "s10", 0, 0, 60, 100 },
        .{ "a11", "s11", 0, 0, 40, 600 },
        .{ "a12", "s12", 0, 0, 60, 100 },
        .{ "a13", "s13", 10, 10, 60, 80 },
        .{ "a14", "s14", 0, 0, 60, 100 },
        .{ "a15", "s15", 0, 0, 20, 280 },
        .{ "a16", "s16", 0, 0, 60, 100 },
        .{ "a17", "s17", 10, 10, 66, 100 },
        .{ "s14", "s14", 0, 0, 60, 100 },
        .{ "s15", "s15", 0, 0, 800, 280 },
        .{ "s17", "s17", 0, 0, 800, 120 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/1 Ahem } .v { writing-mode: vertical-rl } section { margin-bottom: 10px; position: relative }</style>
        \\<section id=s1 style="display:flex; height:100px; gap:10px"><div class=v id=a1>XXXX XXXX XXXX</div><div class=v id=b1>XX</div></section>
        \\<section id=s2 style="display:flex; height:100px; align-items:start"><div class=v id=a2>XXXX XXXX XXXX</div></section>
        \\<section id=s3 style="display:flex"><div class=v id=a3>XXXXXXXXXX XXXXXXXXXX XXXXXXXXXX XXXXXXXXXX</div></section>
        \\<section id=s4 style="display:flex; flex-direction:column; width:300px"><div class=v id=a4>XXXX XXXX XXXX</div></section>
        \\<section id=s5 style="display:flex; flex-direction:column; height:100px; width:300px"><div class=v id=a5>XXXX XXXX XXXX</div></section>
        \\<section id=s6 style="display:flex; height:100px; flex-wrap:wrap; width: 300px"><div class=v id=a6>XXXX XXXX XXXX</div></section>
        \\<section id=s7 style="display:grid; grid-template-rows:100px"><div class=v id=a7>XXXX XXXX XXXX</div></section>
        \\<section id=s8 style="display:grid; height:100px"><div class=v id=a8>XXXX XXXX XXXX</div></section>
        \\<section id=s9 style="display:grid"><div class=v id=a9>XXXXXXXXXX XXXXXXXXXX XXXXXXXXXX XXXXXXXXXX</div></section>
        \\<section id=s10 style="height:100px"><div class=v id=a10>XXXX XXXX XXXX</div></section>
        \\<section id=s11><div class=v id=a11>XXXXXXXXXX XXXXXXXXXX XXXXXXXXXX XXXXXXXXXX</div></section>
        \\<section id=s12 style="max-height:100px"><div class=v id=a12>XXXX XXXX XXXX</div></section>
        \\<section id=s13 style="display:flex; height:100px"><div class=v id=a13 style="margin:10px">XXXX XXXX XXXX</div></section>
        \\<section id=s14 style="display:inline-flex; height:100px"><div class=v id=a14>XXXX XXXX XXXX</div></section>
        \\<section id=s15 style="display:flex; min-height:100px"><div class=v id=a15>XXXX XXXX XXXX</div></section>
        \\<section id=s16 style="display:flex; height:100px; align-items:center"><div class=v id=a16>XXXX XXXX XXXX</div></section>
        \\<section id=s17 style="display:flex; height:100px; padding:5px; border:5px solid"><div class=v id=a17 style="padding:3px">XXXX XXXX XXXX</div></section>
    , &cases));
}

test "orthogonal flows as Chrome 159 lays them out (1.70): a flex container's greatest height, a percentage one of none, a height held in by its limits, its paddings in a border box; an item's own height, flex-basis and width; inline flex and grid containers as wide as their items laid out down their height" {
    const cases = [_]Case{
        .{ "s1", "s1", 0, 0, 800, 100 },
        .{ "a1", "s1", 0, 0, 60, 100 },
        .{ "s2", "s2", 0, 0, 60, 100 },
        .{ "a2", "s2", 0, 0, 60, 100 },
        .{ "s3", "s3", 0, 0, 800, 280 },
        .{ "a3", "s3", 0, 0, 20, 280 },
        .{ "s4", "s4", 0, 0, 300, 100 },
        .{ "a4", "s4", 0, 0, 300, 100 },
        .{ "s5", "s5", 0, 0, 60, 100 },
        .{ "a5", "s5", 0, 0, 60, 100 },
        .{ "s6", "s6", 0, 0, 800, 100 },
        .{ "a6", "s6", 10, 10, 60, 80 },
        .{ "s7", "s7", 0, 0, 80, 100 },
        .{ "a7", "s7", 10, 10, 60, 80 },
        .{ "s8", "s8", 0, 0, 60, 100 },
        .{ "a8", "s8", 0, 0, 60, 100 },
        .{ "s9", "s9", 0, 0, 60, 100 },
        .{ "a9", "s9", 0, 0, 60, 100 },
        .{ "s10", "s10", 0, 0, 800, 100 },
        .{ "a10", "s10", 0, 0, 100, 100 },
        .{ "s11", "s11", 0, 0, 800, 100 },
        .{ "a11", "s11", 0, 0, 60, 100 },
        .{ "a12", "s12", 0, 0, 60, 60 },
        .{ "a13", "s13", 0, 0, 60, 100 },
        .{ "a14", "s14", 0, 0, 30, 100 },
        .{ "s15", "s15", 0, 0, 100, 100 },
        .{ "a15", "s15", 0, 0, 60, 100 },
        .{ "b15", "s15", 60, 0, 40, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/1 Ahem } .v { writing-mode: vertical-rl } section { margin-bottom: 10px; position: relative }</style>
        \\<section id=s1 style="display:flex; max-height:100px"><div class=v id=a1>XXXX XXXX XXXX</div></section>
        \\<section id=s2 style="display:inline-flex; max-height:100px"><div class=v id=a2>XXXX XXXX XXXX</div></section>
        \\<section id=s3 style="display:flex; height:50%"><div class=v id=a3>XXXX XXXX XXXX</div></section>
        \\<section id=s4 style="display:flex; flex-direction:column; max-height:100px; width: 300px"><div class=v id=a4>XXXX XXXX XXXX</div></section>
        \\<section id=s5 style="display:inline-block; height:100px"><div class=v id=a5>XXXX XXXX XXXX</div></section>
        \\<section id=s6 style="display:flex; height:100px; box-sizing:border-box; padding:10px"><div class=v id=a6>XXXX XXXX XXXX</div></section>
        \\<section id=s7 style="display:inline-flex; height:100px; box-sizing:border-box; padding:10px"><div class=v id=a7>XXXX XXXX XXXX</div></section>
        \\<section id=s8 style="display:inline-grid; height:100px"><div class=v id=a8>XXXX XXXX XXXX</div></section>
        \\<section id=s9 style="display:inline-grid; grid-template-rows: 100px"><div class=v id=a9>XXXX XXXX XXXX</div></section>
        \\<section id=s10 style="display:flex; max-height:100px; height: 200px"><div class=v id=a10>XXXX XXXX XXXX XXXX XXXX</div></section>
        \\<section id=s11 style="display:flex; min-height:100px; height: 60px"><div class=v id=a11>XXXX XXXX XXXX</div></section>
        \\<section id=s12 style="display:flex; height:100px"><div class=v id=a12 style="height:60px">XXXX XXXX XXXX</div></section>
        \\<section id=s13 style="display:flex; height:100px"><div class=v id=a13 style="flex-basis: 30px">XXXX XXXX XXXX</div></section>
        \\<section id=s14 style="display:flex; height:100px"><div class=v id=a14 style="width: 30px">XXXX XXXX XXXX</div></section>
        \\<section id=s15 style="display:inline-flex; height:100px; flex-wrap: wrap"><div class=v id=a15>XXXX XXXX XXXX</div><div class=v id=b15>XXXX XXXX</div></section>
    , &cases));
}

test "orthogonal flows as Chrome 159 flexes them (1.70): a vertical-lr item of a row no less than its content's height, not its own width - empty, of text, a table -, nor less than its content where its basis is less" {
    const cases = [_]Case{
        .{ "a1", "s1", 0, 0, 100, 100 },
        .{ "a2", "s2", 0, 0, 100, 100 },
        .{ "a3", "s3", 0, 0, 100, 100 },
        .{ "a4", "s4", 0, 0, 100, 100 },
        .{ "a5", "s5", 0, 0, 100, 100 },
        .{ "a6", "s6", 0, 0, 10, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/1 Ahem } .v { writing-mode: vertical-lr } section { margin-bottom: 10px; position: relative; display: flex; height: 100px }</style>
        \\<section id=s1><div class=v id=a1 style="width: 500px; flex: 0 0 100px"></div></section>
        \\<section id=s2><div class=v id=a2 style="width: 500px; flex: 0 0 100px">XX XX XX XX XX XX XX XX</div></section>
        \\<section id=s3><div class=v id=a3 style="display: table; width: 500px; flex: 0 0 100px"></div></section>
        \\<section id=s4><div class=v id=a4 style="width: 50px; flex: 0 0 100px">XX XX XX XX XX XX XX XX XX XX</div></section>
        \\<section id=s5><div class=v id=a5 style="flex: 0 0 10px">XX XX XX XX XX XX XX XX XX XX</div></section>
        \\<section id=s6><div class=v id=a6 style="min-width: 0; flex: 0 0 10px">XX XX XX XX XX XX XX XX XX XX</div></section>
    , &cases));
}

test "self-start and self-end of orthogonal flows as Chrome 159 places them (1.70): a vertical item's in a row its lines' start, read right to left too, wrap-reverse; in a column its block's start, vertical-rl's at the right, vertical-lr's at the left, in a column read right to left; in a grid its block's across, its lines' down" {
    const cases = [_]Case{
        .{ "a1", "s1", 0, 0, 20, 30 },
        .{ "b1", "s1", 20, 70, 20, 30 },
        .{ "c1", "s1", 40, 70, 20, 30 },
        .{ "d1", "s1", 60, 0, 20, 30 },
        .{ "a2", "s2", 180, 0, 20, 25 },
        .{ "b2", "s2", 0, 25, 20, 25 },
        .{ "c2", "s2", 0, 50, 20, 25 },
        .{ "d2", "s2", 180, 75, 20, 25 },
        .{ "a3", "s3", 180, 0, 20, 30 },
        .{ "b3", "s3", 180, 30, 20, 30 },
        .{ "c3", "s3", 180, 60, 20, 30 },
        .{ "a4", "s4", 0, 0, 20, 30 },
        .{ "b4", "s4", 20, 70, 20, 30 },
        .{ "a5", "s5", 80, 0, 20, 30 },
        .{ "b5", "s5", 100, 20, 20, 30 },
        .{ "c5", "s5", 0, 70, 20, 30 },
        .{ "d5", "s5", 180, 50, 20, 30 },
        .{ "a6", "s6", 180, 20, 20, 30 },
        .{ "b6", "s6", 0, 0, 20, 30 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 Ahem } section { margin-bottom: 10px; position: relative; display: flex; width: 200px; height: 100px } section > div { width: 20px; height: 30px } .rl { writing-mode: vertical-rl } .lr { writing-mode: vertical-lr } .rtl { direction: rtl } .c { flex-direction: column } .g { display: grid; grid-template-columns: 100px 100px; grid-template-rows: 50px 50px }</style>
        \\<section id=s1><div id=a1 class=rl style="align-self:self-start"></div><div id=b1 class=rl style="align-self:self-end"></div><div id=c1 class="rl rtl" style="align-self:self-start"></div><div id=d1 class="rl rtl" style="align-self:self-end"></div></section>
        \\<section id=s2 class=c><div id=a2 class=rl style="align-self:self-start"></div><div id=b2 class=rl style="align-self:self-end"></div><div id=c2 class=lr style="align-self:self-start"></div><div id=d2 class=lr style="align-self:self-end"></div></section>
        \\<section id=s3 class="c rtl"><div id=a3 class=rl style="align-self:self-start"></div><div id=b3 class=lr style="align-self:self-end"></div><div id=c3 class=rl style="align-self:start"></div></section>
        \\<section id=s4 style="flex-wrap: wrap-reverse"><div id=a4 class=rl style="align-self:self-start"></div><div id=b4 class="rl rtl" style="align-self:self-start"></div></section>
        \\<section id=s5 class=g><div id=a5 class=rl style="justify-self:self-start; align-self:self-start"></div><div id=b5 class=lr style="justify-self:self-start; align-self:self-end"></div><div id=c5 class="rl rtl" style="justify-self:self-end; align-self:self-start"></div><div id=d5 class="lr rtl" style="justify-self:self-end; align-self:self-end"></div></section>
        \\<section id=s6 class="g rtl"><div id=a6 class=rl style="justify-self:self-start; align-self:self-start"></div><div id=b6 class=lr style="justify-self:self-start; align-self:self-end"></div></section>
    , &cases));
}

const Case = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's, the page
/// `source` laid out 800 by 600 pixels in a font whose characters are as
/// wide as their size.
fn mismatches(source: []const u8, cases: []const Case) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = 64 };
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

/// The SVG files of a page's pictures, each `data:` address decoded and
/// kept, for a test to look into.
const SvgFiles = struct {
    rooms: [8][]u8 = undefined,
    files: [8][]u8 = undefined,
    count: usize = 0,

    fn deinit(p: *SvgFiles) void {
        for (p.rooms[0..p.count]) |f| testing.allocator.free(f);
    }

    fn pictures(p: *SvgFiles) seam.Pictures {
        return .{ .context = p, .vtable = &.{ .open = open, .close = close } };
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const p: *SvgFiles = @ptrCast(@alignCast(context));
        const room = data.room(address) orelse return null;
        if (p.count == p.files.len) return null;
        const bytes = testing.allocator.alloc(u8, room) catch return null;
        const file = data.decode(address, bytes) orelse {
            testing.allocator.free(bytes);
            return null;
        };
        p.rooms[p.count] = bytes;
        p.files[p.count] = file;
        p.count += 1;
        size.* = .{ .width = 200 * unit, .height = 100 * unit, .drawn = true };
        return @ptrCast(&p.files[p.count - 1]);
    }

    fn close(_: *anyopaque, _: *anyopaque) void {}
};

test "text-spacing-trim reaches an inline svg's text (1.70), as Chrome 159 trims it there: the page's rules and what its text inherits written into the file svg.datatype 1.24 draws, as the computed value - normal not written, space-all where the font's own settings space it" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = 64 };
    var files: SvgFiles = .{};
    defer files.deinit();
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>#a { text-spacing-trim: trim-start } #c { font-feature-settings: "halt" }</style>
        \\<div style="text-spacing-trim: space-first"><svg width="200" height="100"><text id="a" y="20">（国</text><text id="b" y="40">（国</text><text id="c" y="60">（国</text></svg></div>
        \\<svg width="200" height="100"><text id="d" y="20">（国</text></svg>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .pictures = files.pictures(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    try testing.expectEqual(@as(usize, 2), files.count);
    const first = files.files[0];
    // The root inherits space-first from the div, its texts from it: #b
    // has nothing of its own written, #a its rule's trim-start, #c the
    // space-all its `halt` makes of it.
    try testing.expect(std.mem.indexOf(u8, first, "<svg xmlns=\"http://www.w3.org/2000/svg\"") != null);
    try testing.expect(std.mem.indexOf(u8, first, "text-spacing-trim:space-first") != null);
    try testing.expect(std.mem.indexOf(u8, first, "id=\"a\" y=\"20\" style=\"text-spacing-trim:trim-start\"") != null);
    try testing.expect(std.mem.indexOf(u8, first, "id=\"c\" y=\"60\" style=\"text-spacing-trim:space-all\"") != null);
    try testing.expect(std.mem.indexOf(u8, first, "id=\"b\" y=\"40\">") != null);
    // The second svg's normal is written nowhere.
    try testing.expect(std.mem.indexOf(u8, files.files[1], "text-spacing-trim") == null);
}
