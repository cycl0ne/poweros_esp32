// SPDX-License-Identifier: MIT
//! MathML laid out (html.library 1.53, `page/math/layout.zig`): rows,
//! tokens, fractions, radicals, scripts, under and over, `mspace`,
//! `mpadded` and tables, against the boxes Chrome 158 gives the same
//! markup in STIX Two Math at 16 pixels (where toolchain/fonts has it),
//! and with the fixed test font what does not hang on a font's values.
//! Chrome's numbers are its `getBoundingClientRect`s, in 64ths: across
//! from the `<math>`'s left, down from the line's baseline.

const std = @import("std");
const css = @import("sdk").css;
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const lengths = @import("../page/math/lengths.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const math_font = @import("math_font.zig");

const Node = tree.Node;
const unit = seam.unit;

/// A page read, styled and laid out: in STIX Two Math, or in the fixed
/// test font.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    sfnt: ?math_font.Sfnt = null,
    bytes: ?[]const u8 = null,
    hook: css.FontHook = .{ .function = stixMeasures },

    fn init(laid: *Laid, html: []const u8, width: u32, stix: bool) !void {
        return laid.initPatched(html, width, stix, null);
    }

    /// As `init`, STIX Two Math's bytes changed by `patch` first.
    fn initPatched(laid: *Laid, html: []const u8, width: u32, stix: bool, patch: ?*const fn ([]u8) void) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        var fonts = laid.fixed.fonts();
        if (stix) {
            laid.bytes = math_font.readStix(testing.allocator) orelse return error.SkipZigTest;
            errdefer testing.allocator.free(laid.bytes.?);
            if (patch) |change| change(@constCast(laid.bytes.?));
            laid.sfnt = math_font.Sfnt.init(laid.bytes.?) orelse return error.SkipZigTest;
            fonts = laid.sfnt.?.fonts();
            laid.hook.data = &laid.sfnt.?;
        }
        errdefer if (laid.bytes) |b| testing.allocator.free(b);
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = fonts,
            .unicode_base = unicode_tests.base(),
            .settings = .{ .font_hook = if (stix) &laid.hook else null },
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(width, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        if (laid.bytes) |b| testing.allocator.free(b);
    }

    fn node(laid: *Laid, id: []const u8) !*const Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The border box of the element `id`, in 64ths: across from the
    /// left of `#m`, down from the top of `#bl` - an empty inline block
    /// on the line's baseline -, its width and height.
    fn rel(laid: *Laid, id: []const u8) ![4]i32 {
        const m = laid.page.nodeBox(try laid.node("m")) orelse return error.NoBox;
        const bl = laid.page.nodeBox(try laid.node("bl")) orelse return error.NoBox;
        const r = laid.page.nodeBox(try laid.node(id)) orelse return error.NoBox;
        return .{ r.x - m.x, r.y - bl.y, r.width, r.height };
    }

    /// The box of `id` as Chrome has it, `x`, `ascent`, `width`,
    /// `descent` in pixels, within `slack` 64ths.
    fn expect(laid: *Laid, id: []const u8, x: f64, ascent: f64, width: f64, descent: f64, slack: i32) !void {
        const got = try laid.rel(id);
        const want = [4]i32{ to64(x), -to64(ascent), to64(width), to64(ascent) + to64(descent) };
        for (got, want) |g, w| {
            if (@abs(g - w) > slack) {
                std.debug.print("#{s}: x {d:.3} y {d:.3} w {d:.3} h {d:.3}, Chrome x {d:.3} y {d:.3} w {d:.3} h {d:.3}\n", .{
                    id,          px(got[0]),  px(got[1]),  px(got[2]),  px(got[3]),
                    px(want[0]), px(want[1]), px(want[2]), px(want[3]),
                });
                return error.TestExpectedEqual;
            }
        }
    }

    fn boxOf(laid: *Laid, id: []const u8) !*const box_mod.Box {
        const n = try laid.node(id);
        return findBox(laid.page.root.?, n) orelse error.NoBox;
    }
};

/// STIX Two Math's measures as html.library's font hook reads them: its
/// x-height, and its scripts' sizes from its MATH table, 70 and 55
/// percent.
fn stixMeasures(hook: *const css.FontHook, _: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
    const sfnt: *const math_font.Sfnt = @ptrCast(@alignCast(hook.data.?));
    metrics.x_height = size * @as(f32, @floatFromInt(sfnt.x_height)) / @as(f32, @floatFromInt(sfnt.upem));
    metrics.script_scale_down = 0.70;
    metrics.script_script_scale_down = 0.55;
    return true;
}

fn findBox(box: *const box_mod.Box, n: *const Node) ?*const box_mod.Box {
    if (box.node == n) return box;
    var c = box.first;
    while (c) |x| : (c = x.next) {
        if (findBox(x, n)) |b| return b;
    }
    return null;
}

fn to64(v: f64) i32 {
    return @intFromFloat(@round(v * unit));
}

fn px(v: i32) f64 {
    return @as(f64, @floatFromInt(v)) / unit;
}

/// A page of one formula, on a line of its own.
fn formula(comptime math: []const u8) []const u8 {
    return "<!DOCTYPE html><style>body { margin: 0; font: 16px math }</style><div><span id=bl style=\"display: inline-block\"></span>" ++ math ++ "</div>";
}

test "lengths of MathML attributes" {
    _ = lengths;
}

test "an mspace's height and depth in any unit of CSS's: its baseline where its height ends, as its box is as high as the hint makes it" {
    // The page 600 pixels high: 10 of its small, large or dynamic
    // viewport's block size - or of a container's, of none - are 60.
    // (`ex`, `cap`, `ch` and `ic` are the face's measures, which
    // html.library's font hook tells css.library: the fixed font tells
    // it none here.)
    const units = [_][]const u8{ "60px", "1rlh", "1lh", "10vb", "10svh", "10lvb", "10dvh", "10cqb", "10vmax", "2em", "1rem", "45pt" };
    inline for (units) |u| {
        var laid: Laid = undefined;
        try laid.init(formula("<math id=m><mspace id=s width=\"1px\" height=\"" ++ u ++ "\" depth=\"" ++ u ++ "\"/></math>"), 400, false);
        defer laid.deinit();
        const r = try laid.rel("s");
        try testing.expect(r[3] > 0);
        // Its top its height above the baseline, half its box.
        try testing.expectEqual(@divTrunc(r[3], 2), -r[1]);
        if (comptime std.mem.endsWith(u8, u, "vb") or std.mem.endsWith(u8, u, "vh") or std.mem.endsWith(u8, u, "cqb") or std.mem.endsWith(u8, u, "px") or std.mem.endsWith(u8, u, "pt")) {
            try testing.expectEqual(@as(i32, 120 * unit), r[3]);
        }
    }
}

test "a fraction: its parts in the middle, about the axis" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mfrac id=f><mi id=a>a</mi><mi id=b>b</mi></mfrac></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("f", 0, 15.359, 8.219, 10.359, 2);
    try laid.expect("a", 1, 15.359, 6.219, -8.359, 2);
    try laid.expect("b", 1.203, -1.359, 5.797, 10.359, 2);
    // Its bar: across its content box, its middle on the axis.
    const f = try laid.boxOf("f");
    try testing.expectEqual(@as(usize, 1), f.marks.len);
    const bar = f.marks[0].rule;
    try testing.expectEqual(@as(i32, unit), bar.x);
    try testing.expectEqual(f.first_baseline.? - 264, bar.y);
    try testing.expectEqual(@as(i32, 69), bar.height);
}

test "scripts: a subscript and a superscript after the base" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><msubsup id=s><mi id=x>x</mi><mi id=i>i</mi><mn id=n>2</mn></msubsup></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("s", 0, 14.078, 15.125, 4.312, 2);
    try laid.expect("x", 0, 8, 8.953, 0, 2);
    try laid.expect("i", 8.953, 3.688, 3.078, 4.312, 2);
    try laid.expect("n", 8.953, 14.078, 5.547, -6.078, 2);
}

test "a square root: the base after the sign, the box as wide as its widest" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><msqrt id=r><mi id=x>x</mi></msqrt></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("r", 0, 11.672, 28.344, 9.562, 2);
    try laid.expect("x", 12.703, 8, 8.953, 0, 2);
}

test "a root: its index raised and kerned before the sign" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mroot id=r><mi id=x>x</mi><mn id=i>3</mn></mroot></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("r", 0, 11.672, 29.375, 9.562, 2);
    try laid.expect("x", 13.734, 8, 8.953, 0, 2);
    try laid.expect("i", 1.031, 8.375, 4.359, -1.375, 2);
}

test "multiscripts: the prescripts before the base, each pair as wide as its wider" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mmultiscripts id=s><mi id=X>X</mi><mi id=a>a</mi><mi id=b>b</mi><mprescripts/><mi id=c>c</mi><mi id=d>d</mi></mmultiscripts></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("s", 0, 15.328, 23.906, 4.359, 4);
    try laid.expect("X", 6.859, 11, 10.203, 0, 2);
    try laid.expect("a", 17.062, 2.641, 6.219, 4.359, 4);
    try laid.expect("b", 17.062, 15.328, 5.797, -6.328, 4);
    try laid.expect("c", 2.219, 2.641, 4.641, 4.359, 2);
    try laid.expect("d", 0.625, 15.328, 6.234, -6.328, 2);
}

test "a large operator in a display: its limits under and over it, spaced by the dictionary" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m displaystyle=true><munderover id=u><mo id=s>\u{2211}</mo><mrow id=r><mi id=i>i</mi><mo id=e>=</mo><mn id=n>1</mn></mrow><mi id=t>n</mi></munderover></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("m", 0, 25.922, 28.094, 17.594, 4);
    try laid.expect("u", 2.656, 25.922, 22.781, 17.594, 4);
    try laid.expect("s", 5.156, 15.125, 17.781, 6.875, 2);
    try laid.expect("r", 2.656, -9.594, 22.781, 17.594, 4);
    try laid.expect("e", 8.781, -12.594, 8.062, 16.594, 2);
    try laid.expect("t", 10.875, 25.922, 6.328, -19.922, 2);
}

test "an accent over its base, as the attribute says" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mover id=o accent=true><mi id=x>x</mi><mo id=h>^</mo></mover></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("o", 0, 16.078, 8.953, 0, 2);
    try laid.expect("h", 0.641, 15, 7.672, -8, 2);
}

test "an accent stretched across its base: as tall as the ink of the variant drawn, as FreeType scales it" {
    var laid: Laid = undefined;
    // U+0302 at 11.2 pixels stretched to 10: its variant 1002 units
    // wide, its ink from 536 to 754 units - 6.003 to 8.445 pixels, 6
    // to 9 whole ones as Chrome rounds them.
    try laid.init(formula("<math id=m><mover id=o><mspace id=s width=\"10px\" height=\"5px\"/><mo id=h>&#x302;</mo></mover></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("o", 0, 11.875, 10, 0, 2);
    try laid.expect("s", 0, 5, 10, 0, 0);
    try laid.expect("h", 5, 10.797, 0, -7.797, 2);
}

test "mpadded: its width, height and depth, its content moved by lspace and voffset" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mpadded id=p width=\"30px\" height=\"20px\" depth=\"10px\" lspace=\"5px\" voffset=\"3px\"><mi id=x>x</mi></mpadded></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("p", 0, 20, 30, 10, 0);
    try laid.expect("x", 5, 11, 8.953, -3, 2);
}

test "a table of MathML: its cells padded, its middle on the axis" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mtable id=t><mtr><mtd id=c1><mi id=a>a</mi></mtd><mtd><mi id=b>b</mi></mtd></mtr><mtr><mtd><mi id=c>c</mi></mtd><mtd><mi id=d>d</mi></mtd></mtr></mtable></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("t", 0, 24.688, 43.359, 16.438, 2);
    try laid.expect("c1", 0, 24.688, 21.672, -4.125, 2);
    try laid.expect("a", 6.391, 16.906, 8.891, -7.906, 2);
    try laid.expect("d", 28.062, 0.344, 8.906, 12.656, 2);
}

test "a table of MathML: an mtd's columnspan and rowspan" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mtable id=t><mtr><mtd id=wide columnspan=2><mi>a</mi></mtd></mtr><mtr><mtd><mi>b</mi></mtd><mtd id=tall rowspan=2><mi>c</mi></mtd></mtr><mtr><mtd><mi>d</mi></mtd></mtr></mtable></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("wide", 0, 32.969, 41.094, -16.406, 2);
    try laid.expect("tall", 21.688, 16.406, 19.406, 24.719, 2);
}

test "a table of MathML: an mtd's row in its middle, at its start where text-align says another" {
    var laid: Laid = undefined;
    const rows = "<mtr><mtd><mspace width=\"100px\" height=\"2px\"/></mtd></mtr>";
    try laid.init(formula("<math id=m><mtable>" ++ rows ++ "<mtr><mtd id=c><mi id=x>x</mi></mtd></mtr>" ++ rows ++
        "<mtr><mtd id=d style=\"text-align: left\"><mi id=y>x</mi></mtd></mtr></mtable></math>"), 400, true);
    defer laid.deinit();
    const c = try laid.rel("c");
    const x = try laid.rel("x");
    try testing.expect(@abs(x[0] - c[0] - to64(6.391 + (100 - 8.953) / 2.0)) <= 2);
    const d = try laid.rel("d");
    const y = try laid.rel("y");
    try testing.expect(@abs(y[0] - d[0] - to64(6.391)) <= 1);
}

test "MathML attributes as hints, as strict as Chrome reads them" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mstyle mathsize=\"2em\"><mi id=a>x</mi></mstyle><mstyle mathsize=\"3\"><mi id=b>x</mi></mstyle>" ++
        "<mstyle mathsize=\"big\"><mi id=c>x</mi></mstyle><mspace id=s width=\"5\" height=\" 7px \"/></math>"), 400, true);
    defer laid.deinit();
    try testing.expect(@abs((try laid.rel("a"))[2] - to64(17.906)) <= 2);
    try testing.expect(@abs((try laid.rel("b"))[2] - to64(8.953)) <= 2);
    try testing.expect(@abs((try laid.rel("c"))[2] - to64(8.953)) <= 2);
    const space = try laid.rel("s");
    try testing.expectEqual(@as(i32, 0), space[2]);
    try testing.expectEqual(to64(7), space[3]);
}

test "right to left: a row and its scripts mirrored" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m style=\"direction: rtl\"><mi id=a>a</mi><mo id=p>+</mo><mfrac id=f><mi>b</mi><mi>c</mi></mfrac><msup id=s><mi id=x>x</mi><mn id=n>2</mn></msup></math>"), 400, true);
    defer laid.deinit();
    try laid.expect("m", 0, 17.359, 50.438, 10.359, 8);
    try laid.expect("a", 41.547, 8, 8.891, 1, 8);
    try laid.expect("p", 26.469, 9, 11.531, 1, 6);
    try laid.expect("f", 15.125, 17.359, 7.797, 10.359, 4);
    try laid.expect("x", 6.172, 8, 8.953, 0, 2);
    try laid.expect("n", 0.625, 13.75, 5.547, -5.75, 2);
}

test "hit testing: the token under the point, inside fractions and radicals" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m><mfrac><mi id=a>a</mi><mi id=b>b</mi></mfrac><msqrt><mi id=x>x</mi></msqrt></math>"), 400, true);
    defer laid.deinit();
    for ([_][]const u8{ "a", "b", "x" }) |id| {
        const n = try laid.node(id);
        const r = laid.page.nodeBox(n).?;
        const hit = laid.page.hit(r.x + @divTrunc(r.width, 2), r.y + @divTrunc(r.height, 2)) orelse return error.NoHit;
        try testing.expectEqual(n, hit.node.?);
    }
}

test "MathML's boxes in the fixed font: a row on its baseline, text outside tokens not shown" {
    var laid: Laid = undefined;
    try laid.init(formula("<math id=m>text<mrow id=r><mi id=a>a</mi><mspace id=s width=\"10px\" height=\"6px\" depth=\"2px\"/></mrow></math>"), 400, false);
    defer laid.deinit();
    // `a` of no ink - the fixed font has no glyphs -, its advance wide;
    // the space its height above the baseline and its depth below.
    try laid.expect("a", 0, 0, 8, 0, 0);
    try laid.expect("s", 8, 6, 10, 2, 0);
    try laid.expect("r", 0, 6, 18, 2, 0);
    const m = try laid.boxOf("m");
    try testing.expectEqual(@as(usize, 1), countChildren(m));
}

test "sizes past any page's: saturated as Chrome's LayoutUnits are, never overflowing" {
    const huge = "height=\"99999999px\" depth=\"99999999px\"";
    const cases = [_][]const u8{
        formula("<math id=m><mo id=o>(</mo><mspace " ++ huge ++ "/></math>"),
        formula("<math id=m><mo id=o symmetric=true>(</mo><mspace " ++ huge ++ "/></math>"),
        formula("<math id=m><msqrt id=o><mspace " ++ huge ++ "/></msqrt></math>"),
        formula("<math id=m><mroot id=o><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/></mroot></math>"),
        formula("<math id=m><mfrac id=o><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/></mfrac></math>"),
        formula("<math id=m><msubsup id=o><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/></msubsup></math>"),
        formula("<math id=m><mmultiscripts id=o><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/><mprescripts/><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/></mmultiscripts></math>"),
        formula("<math id=m display=block><munderover id=o><mo>&#x2211;</mo><mspace " ++ huge ++ "/><mspace " ++ huge ++ "/></munderover></math>"),
        formula("<math id=m><mover id=o><mspace width=\"99999999px\" " ++ huge ++ "/><mo>&#x2192;</mo></mover></math>"),
        formula("<math id=m><mpadded id=o width=\"99999999px\" lspace=\"99999999px\" voffset=\"-99999999px\" " ++ huge ++ "><mspace " ++ huge ++ "/></mpadded></math>"),
        formula("<math id=m><mo id=o stretchy=true symmetric=true minsize=\"1000000px\">(</mo><mspace height=\"1px\"/></math>"),
        formula("<math id=m><mo id=o stretchy=true maxsize=\"99999999px\" minsize=\"99999999px\">(</mo><mspace " ++ huge ++ "/></math>"),
    };
    for (cases) |html| {
        for ([_]bool{ false, true }) |stix| {
            var laid: Laid = undefined;
            laid.init(html, 400, stix) catch |e| if (e == error.SkipZigTest) continue else return e;
            defer laid.deinit();
            try expectOnPage(try laid.boxOf("o"));
            try expectOnPage(try laid.boxOf("m"));
        }
    }
}

test "a font's values past any page's: a root's index raised 327 times the sign, an axis far below" {
    const cases = [_][]const u8{
        formula("<math id=m><mroot id=o><mspace height=\"110000px\" depth=\"1px\"/><mn>3</mn></mroot></math>"),
        formula("<math id=m><mroot id=o><mspace height=\"99999999px\" depth=\"99999999px\"/><mn>3</mn></mroot></math>"),
        formula("<math id=m><mo id=o stretchy=true symmetric=true minsize=\"1000000px\">(</mo><mspace height=\"1px\"/></math>"),
        formula("<math id=m><mo id=o symmetric=true>(</mo><mspace height=\"99999999px\" depth=\"99999999px\"/></math>"),
        formula("<math id=m><mfrac id=o><mspace height=\"99999999px\"/><mspace depth=\"99999999px\"/></mfrac></math>"),
    };
    for (cases) |html| {
        var laid: Laid = undefined;
        try laid.initPatched(html, 400, true, hostile);
        defer laid.deinit();
        try expectOnPage(try laid.boxOf("o"));
        try expectOnPage(try laid.boxOf("m"));
    }
}

/// STIX Two Math made hostile: its `RadicalDegreeBottomRaisePercent` the
/// most an `int16` holds, its `AxisHeight` 32 ems below the baseline.
fn hostile(bytes: []u8) void {
    const count = std.mem.readInt(u16, bytes[4..6], .big);
    for (0..count) |i| {
        const r = 12 + 16 * i;
        if (!std.mem.eql(u8, bytes[r..][0..4], "MATH")) continue;
        const math = std.mem.readInt(u32, bytes[r + 8 ..][0..4], .big);
        const constants = math + std.mem.readInt(u16, bytes[math + 4 ..][0..2], .big);
        std.mem.writeInt(i16, bytes[constants + 12 ..][0..2], -32000, .big);
        std.mem.writeInt(i16, bytes[constants + 8 + 4 * 51 ..][0..2], 32767, .big);
    }
}

/// A box no larger, and placed no further, than a CSS length reaches.
fn expectOnPage(box: *const box_mod.Box) !void {
    const most: i32 = std.math.maxInt(i32) / 2;
    for ([_]i32{ box.x, box.y, box.width, box.height, box.first_baseline orelse 0 }) |v| {
        try testing.expect(v >= -most and v <= most);
    }
    try testing.expect(box.width >= 0 and box.height >= 0);
}

fn countChildren(box: *const box_mod.Box) usize {
    var n: usize = 0;
    var c = box.first;
    while (c) |x| : (c = x.next) n += 1;
    return n;
}

test "a <math> taken out before the page is made and put back after: MathML's sheet added as the page is first styled holding it, as Chrome adds its own when it first meets MathML" {
    const dom = @import("../dom.zig");
    const doc = (try parse.parse(memory_mod.test_memory, "<!DOCTYPE html><body><div id=holder></div><math id=m><mi id=i>x</mi></math>", .{})).doc;
    defer doc.destroy();
    const m: *Node = @constCast(tree.findId(doc.public.node, "m") orelse return error.NoSuchElement);
    const holder: *Node = @constCast(tree.findId(doc.public.node, "holder") orelse return error.NoSuchElement);
    dom.remove(m);
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    try testing.expect(!page.mathml_sheet);
    // Put back, and styled again: its elements in their MathML styles.
    try testing.expect(dom.insertBefore(holder, m, null));
    try page.layOut(800, 600);
    try testing.expect(page.mathml_sheet);
    const math_style = (page.records.get(m) orelse return error.NoStyle).style;
    try testing.expectEqual(css.DisplayInside.math, math_style.box.display.inside);
    const mi = tree.findId(doc.public.node, "i") orelse return error.NoSuchElement;
    const mi_style = (page.records.get(mi) orelse return error.NoStyle).style;
    try testing.expectEqual(css.TextTransformKind.math_auto, mi_style.text.text_transform.kind);
    try testing.expect(page.nodeBox(m) != null);
    // Taken out and put back again: the sheet read once.
    dom.remove(m);
    try page.layOut(800, 600);
    try testing.expect(dom.insertBefore(holder, m, null));
    try page.layOut(800, 600);
    try testing.expectEqual(css.DisplayInside.math, (page.records.get(m) orelse return error.NoStyle).style.box.display.inside);
}
