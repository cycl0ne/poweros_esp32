// SPDX-License-Identifier: MIT
//! Columns and `text-box-trim` as Chrome 159 lays them out, html.library
//! 1.71's review: lines an anonymous block pushed to the next column
//! growing it - its parent's height, breaks and `clear` not its own -,
//! the blocks after it moved down by as much; boxes positioned
//! relatively broken where the flow has them, each piece offset after,
//! after a forced break too; the line a column begins with after a break
//! before a block trimmed at its start where the container trims, a
//! border, a padding or a margin above it or not, what follows it
//! higher; and a vertical line trimmed to its `cap`, `ex` and
//! `alphabetic` edges as a line across is. Each element's
//! `getBoundingClientRect` in Chrome 159 - for a box broken across
//! columns, the rectangle that joins its pieces -, in pixels across from
//! the left of the box it is measured from and down from its top. And
//! such columns laid out again - restyled, at another width - as they
//! were laid out first.

const std = @import("std");
const testing = std.testing;
const test_options = @import("test_options");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const dom = @import("../dom.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const math_font = @import("math_font.zig");

const unit = seam.unit;

/// Lines pushed out of an anonymous block, boxes positioned relatively
/// broken across columns, each case in columns of its own.
const columns_source =
    \\<!DOCTYPE html><style>body{margin:0}.m{columns:3;column-fill:auto;width:600px;height:100px;gap:0;font:20px/40px monospace;margin-bottom:20px}.o{orphans:1;widows:1}.s{height:30px;margin-top:20px}.u{position:relative;top:-10px}.d{position:relative;top:20px}</style>
    \\<div id=a class="m o">a<br>b<br>c<br>d<br>e<br><div id=as class=s></div></div>
    \\<div id=b class=m>a<br>b<br>c<br>d<br>e<br><div id=bs class=s></div></div>
    \\<div id=c class="m o"><div id=cp style="height:180px">a<br>b<br>c<br>d<br>e<div id=cs style="height:10px"></div></div></div>
    \\<div id=d class="m o" style="height:200px"><div id=d1 class=u>a<br>b<br>c<br></div><div id=d2 class=u style="break-before:column">d<br>e<br></div></div>
    \\<div id=e class="m o"><div id=e1 style="height:30px"></div><div id=e2 class=d style="height:50px"></div>f<br>g<div id=e3 style="height:20px"></div></div>
    \\<div id=f class="m o"><div id=f1 style="height:70px"></div><div id=f2 class=d><div id=f3 style="height:50px"></div></div><div id=f4 style="height:10px"></div></div>
;

test "lines an anonymous block pushed to the next column grow it, the blocks after it moved; boxes positioned relatively broken where the flow has them - as Chrome 159 lays them out (1.71's review)" {
    const cases = [_]Case{
        .{ "as", "a", 400, 60, 200, 30 },
        .{ "bs", "b", 400, 60, 200, 30 },
        .{ "cp", "c", 0, 0, 400, 100 },
        .{ "cs", "c", 400, 40, 200, 10 },
        .{ "d1", "d", 0, -10, 200, 120 },
        .{ "d2", "d", 200, -10, 200, 80 },
        .{ "e1", "e", 0, 0, 200, 30 },
        .{ "e2", "e", 0, 50, 200, 50 },
        .{ "e3", "e", 200, 80, 200, 20 },
        .{ "f1", "f", 0, 0, 200, 70 },
        .{ "f2", "f", 0, 20, 400, 100 },
        .{ "f3", "f", 0, 20, 400, 100 },
        .{ "f4", "f", 200, 20, 200, 10 },
    };
    var laid = try Laid.init(columns_source, null);
    defer laid.deinit();
    try laid.page.layOut(800, 900);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid, &cases));
}

/// The elements of `columns_source` measured.
const column_ids = [_][]const u8{ "as", "bs", "cp", "cs", "d1", "d2", "e1", "e2", "e3", "f1", "f2", "f3", "f4" };

test "anonymous blocks grown and boxes positioned relatively in columns laid out again after a restyle and at another width as they were laid out first (1.71's review)" {
    const styles = [_][2][]const u8{
        .{ "as", "height:30px;margin-top:10px" },
        .{ "cp", "height:140px" },
        .{ "d2", "break-before:column;top:-20px" },
        .{ "e2", "height:60px;top:30px" },
        .{ "f2", "top:-5px" },
    };
    try testing.expectEqual(@as(usize, 0), try again(columns_source, null, &styles, &column_ids, 900));
}

/// The lines of a multi-column container trimmed at its block-start
/// (`text-box-trim: trim-both`) where a column begins after a break
/// before a block - a block's first line, or one in a block it begins -,
/// in Ahem.
const trim_source =
    \\<!DOCTYPE html><style>body{margin:0}.m{columns:3;column-fill:auto;width:640px;height:400px;gap:20px;text-box-trim:trim-both;font-size:50px;line-height:100px;orphans:2;widows:1;margin-bottom:20px}.c{height:226px}</style>
    \\<div id=a class=m><div class=c></div><div id=a1>x<br>x<br>x<br>x<br></div></div>
    \\<div id=b class=m><div class=c></div><div id=b1>x<br>x</div><div id=b2>x</div></div>
    \\<div id=c class=m><div id=c0>x</div><div id=c1 style="break-before:column;border-top:5px solid">x<br>x</div><div id=c2>x</div></div>
    \\<div id=d class=m><div id=d0>x</div><div id=d1 style="break-before:column;padding-top:10px"><div id=d2>x<br>x</div></div><div id=d3>x</div></div>
    \\<div id=e class=m><div id=e0>x</div><div id=e1 style="break-before:column;margin-top:10px">x<br>x</div><div id=e2>x</div></div>
    \\<div id=f class=m><div style="height:300px"></div>x<br>x<br>x<br>x<br>x<div id=f1>x</div></div>
;

test "a column beginning after a break before a block: its first line trimmed at its start, what follows higher - as Chrome 159 trims it (1.71's review)" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const cases = [_]Case{
        .{ "a1", "a", 220, 0, 200, 350 },
        .{ "b1", "b", 220, 0, 200, 175 },
        .{ "b2", "b", 220, 175, 200, 75 },
        .{ "c0", "c", 0, 0, 200, 75 },
        .{ "c1", "c", 220, 0, 200, 180 },
        .{ "c2", "c", 220, 180, 200, 75 },
        .{ "d0", "d", 0, 0, 200, 75 },
        .{ "d1", "d", 220, 0, 200, 185 },
        .{ "d2", "d", 220, 10, 200, 175 },
        .{ "d3", "d", 220, 185, 200, 75 },
        .{ "e0", "e", 0, 0, 200, 75 },
        .{ "e1", "e", 220, 10, 200, 175 },
        .{ "e2", "e", 220, 185, 200, 75 },
        .{ "f1", "f", 440, 75, 200, 75 },
    };
    var laid = try Laid.init(trim_source, file);
    defer laid.deinit();
    try laid.page.layOut(800, 2600);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid, &cases));
}

test "lines trimmed where a column begins laid out again after a restyle and at another width as they were laid out first (1.71's review)" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const ids = [_][]const u8{ "a1", "b1", "b2", "c0", "c1", "c2", "d0", "d1", "d2", "d3", "e0", "e1", "e2", "f1" };
    const styles = [_][2][]const u8{
        .{ "b1", "padding-top:3px" },
        .{ "c1", "break-before:column;border-top:9px solid" },
        .{ "e1", "break-before:auto;margin-top:10px" },
    };
    try testing.expectEqual(@as(usize, 0), try again(trim_source, file, &styles, &ids, 2600));
}

/// The line a column ends with after a block trimmed at its end
/// (`text-box-trim: trim-end`) where it fits the column trimmed alone, in
/// Ahem: the block made to end there, nested or not, a border and a
/// padding below it kept; one whose height is given broken below that
/// line; one that fits as it is not trimmed.
const trim_end_source =
    \\<!DOCTYPE html><style>body{margin:0}.mc{columns:2;column-fill:auto;width:420px;height:75px;gap:20px;text-box-trim:trim-end;text-box-edge:cap alphabetic;font-size:20px;line-height:40px;orphans:1;widows:1;margin-bottom:20px}p{margin:0}</style>
    \\<div id=a class=mc><p id=a1>x</p><p id=a2>x</p><p id=a3>x</p></div>
    \\<div id=d class=mc><div id=d0><p id=d1>x</p><p id=d2>x</p></div><p id=d3>x</p></div>
    \\<div id=e class=mc><p id=e1>x</p><p id=e2 style="height:40px">x</p><p id=e3>x</p></div>
    \\<div id=f class=mc><p id=f1>x</p><div id=f2 style="border-bottom:3px solid;padding-bottom:1px"><p id=f3 style="padding-bottom:2px">x</p></div><p id=f4>x</p></div>
    \\<div id=g class=mc style="text-box-trim:trim-both"><p id=g1>x</p><p id=g2>x</p><p id=g3>x</p><p id=g4>x</p></div>
;

test "a column ending after a block whose last line fits it trimmed alone: the block ending at that line trimmed, its border and padding below it kept - as Chrome 159 trims it (1.71's review)" {
    const file = File.read(true, "fonts/Ahem.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const cases = [_]Case{
        .{ "a1", "a", 0, 0, 200, 40 },
        .{ "a2", "a", 0, 40, 200, 26 },
        .{ "a3", "a", 220, 0, 200, 26 },
        .{ "d0", "d", 0, 0, 200, 66 },
        .{ "d2", "d", 0, 40, 200, 26 },
        .{ "d3", "d", 220, 0, 200, 26 },
        .{ "e2", "e", 0, 0, 420, 75 },
        .{ "e3", "e", 220, 5, 200, 26 },
        .{ "f1", "f", 0, 0, 200, 40 },
        .{ "f2", "f", 0, 40, 200, 32 },
        .{ "f3", "f", 0, 40, 200, 28 },
        .{ "f4", "f", 220, 0, 200, 26 },
        .{ "g1", "g", 0, 0, 200, 30 },
        .{ "g2", "g", 0, 30, 200, 40 },
        .{ "g3", "g", 220, 0, 200, 30 },
        .{ "g4", "g", 220, 30, 200, 26 },
    };
    var laid = try Laid.init(trim_end_source, file);
    defer laid.deinit();
    try laid.page.layOut(800, 700);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid, &cases));
}

test "vertical lines trimmed to their cap, ex, alphabetic and text edges as lines across are - upright, sideways, from either side - as Chrome 159 trims them (1.71's review)" {
    const file = File.read(false, "liberation-fonts-ttf-2.1.5/LiberationSans-Regular.ttf") orelse return error.SkipZigTest;
    defer file.deinit();
    const modes = [_][]const u8{ "vertical-rl", "vertical-rl;text-orientation:upright", "vertical-lr", "sideways-rl", "sideways-lr" };
    const edges = [_][2][]const u8{
        .{ "cap alphabetic", "trim-both" },
        .{ "ex alphabetic", "trim-both" },
        .{ "text alphabetic", "trim-end" },
        .{ "cap text", "trim-start" },
        .{ "ex text", "trim-both" },
    };
    // Chrome's widths, mode by mode: each edge's block, then an inline
    // box trimmed to `cap alphabetic`.
    const widths = [modes.len][edges.len + 1]f64{
        .{ 34.9375, 32.875, 43.5, 43.4375, 35.875, 8.9375 },
        .{ 34.9375, 32.875, 43.5, 43.4375, 35.875, 8.9375 },
        .{ 34.9375, 32.875, 46.5, 46.5, 35.875, 8.9375 },
        .{ 34.9375, 32.875, 43, 43.9375, 35.875, 8.9375 },
        .{ 34.9375, 32.875, 43, 43.9375, 35.875, 8.9375 },
    };
    var source: std.ArrayList(u8) = .empty;
    defer source.deinit(testing.allocator);
    try source.appendSlice(testing.allocator, "<!DOCTYPE html><style>body{margin:0;font-size:13px;line-height:2}.t{margin:0 6px 0 0;height:100px;float:left}</style>");
    for (modes, 0..) |mode, m| {
        for (edges, 0..) |e, k| try source.print(testing.allocator, "<div id=w{d}_{d} class=t style=\"writing-mode:{s};text-box:{s} {s}\">Hx<br>Hx</div>", .{ m, k, mode, e[1], e[0] });
        try source.print(testing.allocator, "<div class=t style=\"writing-mode:{s}\"><span id=w{d}_{d} style=\"text-box:trim-both cap alphabetic\">Hx</span></div>", .{ mode, m, edges.len });
    }
    var laid = try Laid.init(source.items, file);
    defer laid.deinit();
    try laid.page.layOut(1200, 400);
    var wrong: usize = 0;
    for (widths, 0..) |row, m| {
        for (row, 0..) |want, k| {
            var id_buf: [16]u8 = undefined;
            const id = try std.fmt.bufPrint(&id_buf, "w{d}_{d}", .{ m, k });
            const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
            const r = laid.page.nodeBox(n) orelse return error.NoBox;
            if (r.width != px(want)) {
                std.debug.print("#{s}: width {d:.4}, Chrome {d:.4}\n", .{ id, @as(f64, @floatFromInt(r.width)) / unit, want });
                wrong += 1;
            }
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

/// How many of the elements `ids` of `source` laid out, restyled as
/// `styles` says, then laid out again - at 500 pixels wide and back -
/// are not where the page laid out once with those styles has them.
fn again(source: []const u8, file: ?File, styles: []const [2][]const u8, ids: []const []const u8, high: u32) !usize {
    var twice = try Laid.init(source, file);
    defer twice.deinit();
    try twice.page.layOut(800, high);
    try restyle(twice.doc, styles);
    try twice.page.layOut(800, high);
    try twice.page.layOut(500, high);
    try twice.page.layOut(800, high);
    var fresh = try Laid.init(source, file);
    defer fresh.deinit();
    try restyle(fresh.doc, styles);
    try fresh.page.layOut(800, high);
    var wrong: usize = 0;
    for (ids) |id| {
        const a = twice.page.nodeBox(tree.findId(twice.doc.public.node, id).?) orelse return error.NoBox;
        const b = fresh.page.nodeBox(tree.findId(fresh.doc.public.node, id).?) orelse return error.NoBox;
        if (a.x != b.x or a.y != b.y or a.width != b.width or a.height != b.height) {
            std.debug.print("#{s}: laid out again {d},{d} {d}x{d}, first {d},{d} {d}x{d}\n", .{ id, a.x, a.y, a.width, a.height, b.x, b.y, b.width, b.height });
            wrong += 1;
        }
    }
    return wrong;
}

fn restyle(doc: *tree.Doc, styles: []const [2][]const u8) !void {
    for (styles) |s| {
        const n: *tree.Node = @constCast(tree.findId(doc.public.node, s[0]) orelse return error.NoSuchElement);
        try testing.expect(dom.setAttribute(doc, n, "style", s[1]));
    }
}

/// An element, the box it is measured from, and its rectangle in Chrome
/// from that box's border box: across, down, wide, high.
const Case = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's on `laid`.
fn mismatches(laid: *Laid, cases: []const Case) !usize {
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(laid.doc.public.node, c[0]) orelse return error.NoSuchElement;
        const m = tree.findId(laid.doc.public.node, c[1]) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        const mb = laid.page.nodeBox(m) orelse return error.NoBox;
        const got = [4]i32{ r.x - mb.x, r.y - mb.y, r.width, r.height };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[2], c[3], c[4], c[5] }, names) |g, want, name| {
            if (g != px(want)) {
                std.debug.print("#{s}: {s} {d:.4}, Chrome {d:.4}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

/// `value` pixels as Chrome has them, in 64ths.
fn px(value: f64) i32 {
    return @intFromFloat(@round(value * unit));
}

/// A font file read whole, its capital's and x's heights from its `OS/2`
/// table, in its units (as `text_box_trim.zig` reads it).
const File = struct {
    bytes: []const u8,
    cap: i32,
    x: i32,
    upem: i32,

    fn read(comptime in_wpt: bool, name: []const u8) ?File {
        const dir = if (in_wpt) test_options.wpt_dir else test_options.fonts_dir;
        if (dir.len == 0) return null;
        const path = std.fmt.allocPrint(testing.allocator, "{s}/{s}", .{ dir, name }) catch return null;
        defer testing.allocator.free(path);
        const bytes = std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(16 << 20)) catch return null;
        var f = File{ .bytes = bytes, .cap = 0, .x = 0, .upem = 1000 };
        const os2 = table(bytes, "OS/2") orelse return f;
        if (os2.len >= 90) {
            f.x = std.mem.readInt(i16, os2[86..88], .big);
            f.cap = std.mem.readInt(i16, os2[88..90], .big);
        }
        if (table(bytes, "head")) |head| {
            if (head.len >= 20) f.upem = std.mem.readInt(u16, head[18..20], .big);
        }
        return f;
    }

    fn deinit(f: *const File) void {
        testing.allocator.free(f.bytes);
    }

    fn table(bytes: []const u8, comptime tag: *const [4]u8) ?[]const u8 {
        if (bytes.len < 12) return null;
        const count = std.mem.readInt(u16, bytes[4..6], .big);
        for (0..count) |i| {
            const at = 12 + 16 * i;
            if (at + 16 > bytes.len) return null;
            if (!std.mem.eql(u8, bytes[at..][0..4], tag)) continue;
            const offset = std.mem.readInt(u32, bytes[at + 8 ..][0..4], .big);
            const length = std.mem.readInt(u32, bytes[at + 12 ..][0..4], .big);
            if (@as(u64, offset) + length > bytes.len) return null;
            return bytes[offset..][0..length];
        }
        return null;
    }
};

/// A font file's `Sfnt` with the edges `text-box-edge` reads
/// (`seam.Metrics.ex_edge`, `cap_edge`) filled in as html.library's seam
/// fills them.
const Edged = struct {
    sfnt: math_font.Sfnt,
    file: File,
    vtable: seam.Fonts.VTable = undefined,

    var open_of: *const fn (context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque = undefined;
    var current: *const File = undefined;

    fn fonts(e: *Edged) seam.Fonts {
        const inner = e.sfnt.fonts();
        e.vtable = inner.vtable.*;
        open_of = inner.vtable.open;
        current = &e.file;
        e.vtable.open = open;
        return .{ .context = inner.context, .vtable = &e.vtable };
    }

    fn open(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
        const face = open_of(context, font, metrics) orelse return null;
        const em = seam.fromPx(font.size);
        metrics.ex_edge = seam.edgeOf(current.x, em, current.upem);
        metrics.cap_edge = seam.edgeOf(current.cap, em, current.upem);
        return face;
    }
};

/// A page and its document, laid out in a font file's font - `text-box-trim`
/// read - or on the host's fonts.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: *page_tests.HostStyler,
    fixed: *seam.Fixed,
    edged: ?*Edged,

    fn init(source: []const u8, file: ?File) !Laid {
        const styler = try testing.allocator.create(page_tests.HostStyler);
        errdefer testing.allocator.destroy(styler);
        styler.* = .{};
        const fixed = try testing.allocator.create(seam.Fixed);
        errdefer testing.allocator.destroy(fixed);
        fixed.* = .{};
        var edged: ?*Edged = null;
        errdefer if (edged) |e| testing.allocator.destroy(e);
        if (file) |f| {
            const e = try testing.allocator.create(Edged);
            e.* = .{ .sfnt = math_font.Sfnt.init(f.bytes) orelse {
                testing.allocator.destroy(e);
                return error.SkipZigTest;
            }, .file = f };
            edged = e;
        }
        const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
        errdefer doc.destroy();
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = if (edged) |e| e.fonts() else fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .text_box = true,
            .baseline_source = true,
        });
        return .{ .doc = doc, .page = page, .styler = styler, .fixed = fixed, .edged = edged };
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        if (laid.edged) |e| testing.allocator.destroy(e);
        testing.allocator.destroy(laid.fixed);
        testing.allocator.destroy(laid.styler);
    }
};
