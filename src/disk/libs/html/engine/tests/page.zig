// SPDX-License-Identifier: MIT
//! Host tests of a page: documents read, styled by the `css` module
//! through the styling seam, laid out with a font of fixed advances
//! (`seam.Fixed`: every character half the em across, the ascent four
//! fifths of it), and their boxes, lines and display lists looked at.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const css_module = @import("css");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const paint = @import("../page/paint.zig");
const fx_mod = @import("../page/fx.zig");
const pictures_mod = @import("../page/pictures.zig");
const vector = @import("sdk").vector;
const look = @import("../page/look.zig");
const data = @import("../data.zig");
const unicode_tests = @import("_unicode.zig");
const emphasis = @import("../page/emphasis.zig");

const Box = box_mod.Box;
const Node = tree.Node;
const cm = css_module.memory.test_memory;

/// css.library's calls, as the `css` module answers them.
pub const HostStyler = struct {
    pub fn styler(h: *HostStyler) seam.Styler {
        return .{ .context = h, .vtable = &vtable };
    }

    const vtable = seam.Styler.VTable{
        .parseSheet = parseSheet,
        .disposeSheet = disposeSheet,
        .parseDeclarations = parseDeclarations,
        .parseHints = parseHints,
        .disposeDeclarations = disposeDeclarations,
        .createCascade = createCascade,
        .disposeCascade = disposeCascade,
        .addSheet = addSheet,
        .usesHas = usesHas,
        .markWords = markWords,
        .mark = mark,
        .style = style,
        .stylePseudo = stylePseudo,
        .styleOver = styleOver,
        .leave = leave,
        .enterShadowTree = enterShadowTree,
        .leaveShadowTree = leaveShadowTree,
        .reset = reset,
        .calc = calc,
        .systemColour = systemColour,
        .matchMedia = matchMedia,
        .sourceSize = sourceSize,
        .stateEffects = stateEffects,
        .restart = restart,
        .startTransitions = startTransitions,
        .freeTransitions = freeTransitions,
        .styleCue = styleCue,
        .attachCueSheets = attachCueSheets,
        .counterStyle = counterStyle,
        .calcWith = calcWith,
        .stylePositionTry = stylePositionTry,
    };

    fn cascadeOf(c: *css.Cascade) *css_module.cascade.Cascade {
        return @ptrCast(@alignCast(c));
    }

    fn parseSheet(_: *anyopaque, bytes: []const u8, origin: css.Origin, address: ?[*:0]const u8, media: ?[]const u8, in_tree: u32) ?*css.Sheet {
        const sheet = css_module.sheet.parse(cm, bytes, .{
            .origin = switch (origin) {
                .user_agent => .user_agent,
                .user => .user,
                .author => .author,
            },
            .tree = in_tree,
            .address = if (address) |a| mem.span(a) else null,
            .media = media,
        }) catch return null;
        return @ptrCast(sheet);
    }
    fn disposeSheet(_: *anyopaque, sheet: *css.Sheet) void {
        css_module.sheet.dispose(@ptrCast(@alignCast(sheet)));
    }
    fn parseDeclarations(_: *anyopaque, text: []const u8) ?*css.Declarations {
        return @ptrCast(css_module.sheet.parseDeclarations(cm, text) catch return null);
    }
    fn hintAt(hints: []const css.Hint, i: usize) css_module.sheet.Hint {
        return .{ .name = mem.span(hints[i].name), .value = hints[i].value[0..hints[i].length] };
    }
    fn parseHints(_: *anyopaque, hints: []const css.Hint) ?*css.Declarations {
        return @ptrCast(css_module.sheet.parseHints(cm, hints.len, hints, hintAt) catch return null);
    }
    fn disposeDeclarations(_: *anyopaque, d: *css.Declarations) void {
        css_module.sheet.disposeDeclarations(@ptrCast(@alignCast(d)));
    }
    fn settingsOf(s: *const seam.Settings) css_module.cascade.Settings {
        return .{
            .width = s.width,
            .height = s.height,
            .dark = s.dark,
            .dpi = s.dpi,
            .font_size = s.font_size,
            .monospace_size = s.monospace_size,
            .quirks = s.quirks,
            .palette = s.palette,
            .font_hook = s.font_hook,
            .reduced_motion = s.reduced_motion,
        };
    }
    fn createCascade(_: *anyopaque, settings: *const seam.Settings) ?*css.Cascade {
        return @ptrCast(css_module.cascade.Cascade.init(cm, settingsOf(settings)) catch return null);
    }
    fn disposeCascade(_: *anyopaque, c: *css.Cascade) void {
        cascadeOf(c).deinit();
    }
    fn addSheet(_: *anyopaque, c: *css.Cascade, sheet: *css.Sheet) bool {
        cascadeOf(c).addSheet(@ptrCast(@alignCast(sheet))) catch return false;
        return true;
    }
    fn usesHas(_: *anyopaque, c: *css.Cascade) bool {
        return cascadeOf(c).usesLookAhead() catch false;
    }
    fn markWords(_: *anyopaque, c: *css.Cascade) u32 {
        return cascadeOf(c).markWords() catch 0;
    }
    fn mark(_: *anyopaque, c: *css.Cascade, e: *const css.Element) bool {
        cascadeOf(c).settings.mark_walk = true;
        _ = cascadeOf(c).enter(e) catch return false;
        return true;
    }
    fn style(_: *anyopaque, c: *css.Cascade, e: *const css.Element) ?*const css.Style {
        return cascadeOf(c).enter(e) catch null;
    }
    fn stylePseudo(_: *anyopaque, c: *css.Cascade, pseudo: css.Pseudo) ?*const css.Style {
        return cascadeOf(c).stylePseudo(pseudo) catch null;
    }
    fn styleOver(_: *anyopaque, c: *css.Cascade, pseudo: ?css.Pseudo, up: u32, parent: *const css.Style) ?*const css.Style {
        return cascadeOf(c).styleOver(pseudo, up, parent) catch null;
    }
    fn styleCue(_: *anyopaque, c: *css.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style {
        return cascadeOf(c).styleCue(node, parent) catch null;
    }
    fn attachCueSheets(_: *anyopaque, c: *css.Cascade, sheets: []const *css.Sheet) bool {
        const list: [*]const *const css_module.sheet.Sheet = @ptrCast(sheets.ptr);
        return cascadeOf(c).attachCueSheets(list[0..sheets.len]) catch false;
    }
    fn counterStyle(_: *anyopaque, c: *css.Cascade, name: [*:0]const u8, found: *?*const css.CounterStyle) bool {
        found.* = cascadeOf(c).counterStyle(std.mem.span(name)) catch null;
        return true;
    }
    fn leave(_: *anyopaque, c: *css.Cascade) void {
        cascadeOf(c).leave();
    }
    fn enterShadowTree(_: *anyopaque, c: *css.Cascade) bool {
        cascadeOf(c).enterShadow(null) catch return false;
        return true;
    }
    fn leaveShadowTree(_: *anyopaque, c: *css.Cascade) void {
        cascadeOf(c).leaveShadow();
    }
    fn reset(_: *anyopaque, c: *css.Cascade, settings: *const seam.Settings) void {
        cascadeOf(c).reset(settingsOf(settings));
    }
    fn calc(_: *anyopaque, e: *const css.Calc, basis: f32) f32 {
        return @floatCast(css_module.computed.calcValue(e, basis, cm));
    }
    fn calcWith(_: *anyopaque, e: *const css.Calc, basis: f32, query: *const css.AnchorQuery) f32 {
        return @floatCast(css_module.anchors.calcValueWith(e, basis, query, cm));
    }
    fn stylePositionTry(_: *anyopaque, c: *css.Cascade, own: *const css.Style, index: u32) ?*const css.Style {
        return cascadeOf(c).stylePositionTry(own, index) catch null;
    }
    fn systemColour(_: *anyopaque, c: *css.Cascade, element: *const css.Style, colour: css.SystemColour) u32 {
        const settings = cascadeOf(c).settings;
        const dark = css_module.computed.usedDarkOf(element.text.color_scheme, settings.dark);
        const i = @intFromEnum(colour);
        if (settings.palette) |p| return if (dark) p.dark[i] else p.light[i];
        return if (dark) css_module.colour.dark_palette[i] else css_module.colour.light_palette[i];
    }

    fn matchMedia(_: *anyopaque, c: *css.Cascade, query: []const u8) ?bool {
        return cascadeOf(c).matchMedia(query) catch null;
    }

    fn sourceSize(_: *anyopaque, c: *css.Cascade, sizes: []const u8) ?f32 {
        const size = (cascadeOf(c).sourceSize(sizes) catch return null) orelse return null;
        return @floatCast(size);
    }

    fn stateEffects(_: *anyopaque, c: *css.Cascade, element: *const css.Element, states: css.ElementState) u32 {
        return cascadeOf(c).stateEffects(element, states) catch (css.CSSSE_SELF | css.CSSSE_DESCENDANTS | css.CSSSE_SIBLINGS | css.CSSSE_ANCESTORS);
    }

    fn restart(_: *anyopaque, c: *css.Cascade) void {
        cascadeOf(c).restart();
    }
    fn startTransitions(_: *anyopaque, c: *css.Cascade, e: *css.Element, before: *const css.Style, after: *const css.Style) bool {
        return cascadeOf(c).startTransitions(e, before, after) catch (e.transitions != null);
    }
    fn freeTransitions(_: *anyopaque, c: *css.Cascade, t: *css.Transitions) void {
        cascadeOf(c).freeTransitions(t);
    }
};

/// Pictures as a host test has them: a few addresses with sizes of
/// their own, every other one missing; how many were asked for, made
/// and given back, and the base the last was read against.
pub const HostPictures = struct {
    asked: usize = 0,
    made: usize = 0,
    given_back: usize = 0,
    base: ?[]const u8 = null,
    /// The first pictures asked for, and what each was read against.
    log: [8]Asked = undefined,

    /// The drawn pictures made again at a size (`openIn`), in order.
    sized: [8]Sized = undefined,
    sized_count: usize = 0,
    /// The file of the last `data:` address asked for: an inline
    /// `<svg>`'s, drawn 40 by 20.
    file: [2048]u8 = undefined,
    file_len: usize = 0,

    const Asked = struct { address: []const u8, base: ?[]const u8 };
    const Sized = struct { from: *anyopaque, width: i32, height: i32 };

    const Known = struct { address: []const u8, width: i32, height: i32, orientation: u8 = 1, ratio: u32 = 0, drawn: bool = false };
    const known = [_]Known{
        .{ .address = "wide.png", .width = 120, .height = 80 },
        .{ .address = "square.png", .width = 40, .height = 40 },
        .{ .address = "big.png", .width = 1000, .height = 500 },
        // 80 by 120 in the file, turned a quarter clockwise to stand up.
        .{ .address = "turned.jpg", .width = 120, .height = 80, .orientation = 6 },
        // SVG files' pictures: a ratio of 2 alone, no size nor ratio, a
        // width alone.
        .{ .address = "ratio.svg", .width = 0, .height = 0, .ratio = 2 << 16, .drawn = true },
        .{ .address = "free.svg", .width = 0, .height = 0, .drawn = true },
        .{ .address = "side.svg", .width = 50, .height = 0, .drawn = true },
    };

    var inline_picture: u8 = 0;

    fn fileText(h: *const HostPictures) []const u8 {
        return h.file[0..h.file_len];
    }

    pub fn pictures(h: *HostPictures) seam.Pictures {
        return .{ .context = h, .vtable = &.{ .open = open, .close = close, .openIn = openIn } };
    }

    fn openIn(context: *anyopaque, picture: *anyopaque, width: i32, height: i32) ?*anyopaque {
        const h: *HostPictures = @ptrCast(@alignCast(context));
        if (h.sized_count == h.sized.len) return null;
        h.sized[h.sized_count] = .{ .from = picture, .width = width, .height = height };
        h.sized_count += 1;
        // Given back with `close` as the others.
        h.made += 1;
        return &h.sized[h.sized_count - 1];
    }

    fn open(context: *anyopaque, address: []const u8, base: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const h: *HostPictures = @ptrCast(@alignCast(context));
        if (h.asked < h.log.len) h.log[h.asked] = .{ .address = address, .base = base };
        h.asked += 1;
        h.base = base;
        if (data.room(address)) |room| {
            if (room > h.file.len) return null;
            const bytes = data.decode(address, h.file[0..room]) orelse return null;
            h.file_len = bytes.len;
            size.* = .{ .width = 40 * seam.unit, .height = 20 * seam.unit, .drawn = true };
            h.made += 1;
            return @ptrCast(&inline_picture);
        }
        for (&known) |*k| {
            if (!mem.eql(u8, k.address, address)) continue;
            size.* = .{ .width = k.width * seam.unit, .height = k.height * seam.unit, .orientation = k.orientation, .ratio = k.ratio, .drawn = k.drawn };
            h.made += 1;
            return @ptrCast(@constCast(k));
        }
        return null;
    }

    fn close(context: *anyopaque, _: *anyopaque) void {
        const h: *HostPictures = @ptrCast(@alignCast(context));
        h.given_back += 1;
    }

    /// The handle the seam gave for `address`.
    fn handleOf(address: []const u8) ?*anyopaque {
        for (&known) |*k| {
            if (mem.eql(u8, k.address, address)) return @ptrCast(@constCast(k));
        }
        return null;
    }
};

/// A page read, styled and laid out at `width` by `height`.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: HostPictures = .{},
    hyphenation: HostHyphenation = .{},

    fn init(laid: *Laid, html: []const u8, width: u32, height: u32) !void {
        try laid.initWith(html, width, height, .{});
    }

    const With = struct {
        system: ?look.System = null,
        dark: bool = false,
        /// The fonts' gap between lines (`seam.Fixed.gap`).
        gap: i32 = 0,
        /// Words hyphenated as `HostHyphenation` has them.
        hyphenation: bool = false,
        /// A space and an `A` set closer (`seam.Fixed.kerning`).
        kerning: i32 = 0,
    };

    fn initWith(laid: *Laid, html: []const u8, width: u32, height: u32, with: With) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.fixed.gap = with.gap;
        laid.fixed.kerning = with.kerning;
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .settings = .{ .dark = with.dark },
            .system = with.system,
            .pictures = laid.pictures.pictures(),
            .paths = HostPaths.paths(),
            .hyphenation = if (with.hyphenation) laid.hyphenation.hyphenation() else null,
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(width, height);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.expectEqual(@as(usize, 0), laid.fixed.open_count) catch unreachable;
        testing.expectEqual(laid.pictures.made, laid.pictures.given_back) catch unreachable;
    }

    /// The picture items of the display list, in order.
    fn pictureItems(laid: *Laid, into: []paint.Item) []paint.Item {
        var n: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind == .picture and n < into.len) {
                into[n] = item;
                n += 1;
            }
        }
        return into[0..n];
    }

    /// The background pictures of the display list, in the order drawn.
    fn tilesOf(laid: *Laid, into: []paint.Item) []paint.Item {
        var n: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind == .tiles and n < into.len) {
                into[n] = item;
                n += 1;
            }
        }
        return into[0..n];
    }

    /// The border box of the element `id`, in whole pixels.
    fn rectOf(laid: *Laid, id: []const u8) ![4]i32 {
        const node = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(node) orelse return error.NoBox;
        return .{ px(r.x), px(r.y), px(r.width), px(r.height) };
    }
};

fn px(v: i32) i32 {
    return @divFloor(v, seam.unit);
}

fn expectRect(laid: *Laid, id: []const u8, expected: [4]i32) !void {
    const got = try laid.rectOf(id);
    if (!mem.eql(i32, &got, &expected)) {
        std.debug.print("#{s}: {any}, expected {any}\n", .{ id, got, expected });
        return error.TestExpectedEqual;
    }
}

test "blocks stacked, margins collapsing through the body's top and between siblings" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><html><head><style>
        \\body { margin: 10px } p { margin: 20px 0 }
        \\.box { width: 100px; padding: 5px; border: 2px solid red }
        \\</style></head><body id=b><p id=p>Hello world</p><div id=d class=box>abc def ghi</div></body></html>
    , 400, 300);
    defer laid.deinit();
    // The body's top margin and the paragraph's collapse to 20 pixels.
    try expectRect(&laid, "b", .{ 10, 20, 380, 66 });
    try expectRect(&laid, "p", .{ 10, 20, 380, 16 });
    try expectRect(&laid, "d", .{ 10, 56, 114, 30 });
    try testing.expectEqual(@as(i32, 400 * 64), laid.page.width);
    try testing.expectEqual(@as(i32, 300 * 64), laid.page.height);
}

test "lines broken where they may be, and put at their side" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 100px }</style>
        \\<div id=a>aaaa bbbb cccc dddd</div>
        \\<div id=c style="text-align: center">aaaa bbbb cccc</div>
        \\<div id=r style="text-align: right">aaaa</div>
        \\<div id=n style="white-space: nowrap">aaaa bbbb cccc dddd</div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "a", .{ 0, 0, 100, 32 });
    try expectRect(&laid, "c", .{ 0, 32, 100, 32 });
    try expectRect(&laid, "r", .{ 0, 64, 100, 16 });
    try expectRect(&laid, "n", .{ 0, 80, 100, 16 });
    const lines = laid.page.root.?.first.?.first.?.lines.?;
    try testing.expectEqual(@as(usize, 2), lines.lines.len);
    try testing.expectEqualStrings("aaaa bbbb", lines.text[lines.fragments[0].start..lines.fragments[0].end]);
    try testing.expectEqualStrings("cccc dddd", lines.text[lines.fragments[1].start..lines.fragments[1].end]);
    // The centred block's first line, 72 pixels of 100, 14 in.
    const centred = laid.page.root.?.first.?.first.?.next.?.lines.?;
    try testing.expectEqual(@as(i32, 14 * 64), centred.fragments[0].x);
    // The right one's 32 pixels at the right.
    const right = laid.page.root.?.first.?.first.?.next.?.next.?.lines.?;
    try testing.expectEqual(@as(i32, 68 * 64), right.fragments[0].x);
}

test "an inline block as wide as its content, on the baseline" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px } span { display: inline-block; padding: 4px }</style>
        \\<div id=d>ab <span id=s>cd ef</span> gh</div>
    , 400, 300);
    defer laid.deinit();
    // "ab " is 24 pixels; the block's content "cd ef" 40, with its
    // padding 48 across and 24 down.
    try expectRect(&laid, "s", .{ 24, 0, 48, 24 });
    // The line: the block's baseline (13 below its top, 17 with the
    // padding) on the line's, 4 above the strut's ascent.
    try expectRect(&laid, "d", .{ 0, 0, 400, 24 });
}

test "empty blocks' margins collapse through them; a flow root keeps its children's" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { margin: 10px 0 }</style>
        \\<div id=a>a</div><div id=e style="margin: 30px 0"></div><div id=b>b</div>
        \\<div id=f style="display: flow-root; margin: 0"><div id=g>g</div></div>
        \\<div id=m>m</div><div id=n style="margin-top: -5px">n</div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "a", .{ 0, 10, 400, 16 });
    // The empty block's 30 pixels collapse with both neighbours'.
    try expectRect(&laid, "b", .{ 0, 56, 400, 16 });
    // The flow root's child keeps its margins inside it.
    try expectRect(&laid, "f", .{ 0, 82, 400, 36 });
    try expectRect(&laid, "g", .{ 0, 92, 400, 16 });
    // The flow root's bottom margin of 0 and the next one's 10.
    try expectRect(&laid, "m", .{ 0, 128, 400, 16 });
    // 10 and -5 collapse to 5.
    try expectRect(&laid, "n", .{ 0, 149, 400, 16 });
}

test "a block inside an inline box splits it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=o><span id=s>ab<div id=i>cd</div>ef</span></div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "i", .{ 0, 16, 400, 16 });
    try expectRect(&laid, "o", .{ 0, 0, 400, 48 });
    // The span's two parts joined, with the block between them, as
    // getBoundingClientRect joins them.
    try expectRect(&laid, "s", .{ 0, 0, 400, 48 });
}

test "a list's markers, counted" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<ol><li>a<li>b<li value=7>c<li>d</ol><ul><li>x</ul>
    , 400, 300);
    defer laid.deinit();
    var markers: [8][]const u8 = undefined;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and item.box.pseudo == .marker) {
            markers[n] = item.text;
            n += 1;
        }
    }
    try testing.expectEqual(@as(usize, 5), n);
    try testing.expectEqualStrings("1. ", markers[0]);
    try testing.expectEqualStrings("2. ", markers[1]);
    try testing.expectEqualStrings("7. ", markers[2]);
    try testing.expectEqualStrings("8. ", markers[3]);
    // The disc painted as Blink paints it, a shape, and the space after
    // it (html.library 1.71).
    try testing.expectEqualStrings(" ", markers[4]);
}

/// The texts of a page's markers and generated content, in order.
fn generatedTexts(laid: *Laid, into: [][]const u8) []const []const u8 {
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and item.box.pseudo != .none and n < into.len) {
            into[n] = item.text;
            n += 1;
        }
    }
    return into[0..n];
}

fn expectTexts(laid: *Laid, expected: []const []const u8) !void {
    var room: [32][]const u8 = undefined;
    const got = generatedTexts(laid, &room);
    try testing.expectEqual(expected.len, got.len);
    for (expected, got) |e, g| try testing.expectEqualStrings(e, g);
}

test "the system's look: a page with no look of its own in the system's fonts, spaces and inks" {
    const system = look.System{ .document = "go", .code = "go-mono", .font_size = 20, .monospace_size = 15 };
    const plain =
        \\<!DOCTYPE html><h1 id=h>T</h1><p id=p>x <a href=x>l</a></p><pre id=pre>wxyz</pre>
    ;
    {
        var laid: Laid = undefined;
        try laid.initWith(plain, 400, 300, .{ .system = system });
        defer laid.deinit();
        // The page 1.5 of the document font's em in; a heading 2em with
        // a line of 1.25 and its rule under it; a paragraph's space, 1em,
        // under each block; the first block's above it dropped.
        try expectRect(&laid, "h", .{ 30, 30, 340, 63 });
        try expectRect(&laid, "p", .{ 30, 113, 340, 30 });
        // A listing at 15 of 20 pixels, 1.45 lines and an em round it.
        const pre = try laid.rectOf("pre");
        try testing.expectEqual(@as(i32, 163), pre[1]);
        try testing.expect(pre[3] == 61 or pre[3] == 62);
        const items = laid.page.display.items();
        try testing.expectEqual(@as(u32, 0xFFFFFFFF), items[1].colour);
    }
    {
        // Dark where the user prefers dark.
        var laid: Laid = undefined;
        try laid.initWith(plain, 400, 300, .{ .system = system, .dark = true });
        defer laid.deinit();
        const items = laid.page.display.items();
        try testing.expectEqual(@as(u32, 0xFF0D1117), items[1].colour);
        var text_colour: u32 = 0;
        var link_colour: u32 = 0;
        var underlined = false;
        for (items) |item| {
            if (item.kind == .text and mem.startsWith(u8, item.text, "x")) text_colour = item.colour;
            if (item.kind == .text and mem.eql(u8, item.text, "l")) link_colour = item.colour;
            if (item.kind == .rect and item.colour == 0xFF4493F8) underlined = true;
        }
        try testing.expectEqual(@as(u32, 0xFFF0F6FC), text_colour);
        // A link in the link ink, not underlined: the system's rule
        // over the standard's `:link`.
        try testing.expectEqual(@as(u32, 0xFF4493F8), link_colour);
        try testing.expect(!underlined);
    }
    // A page with a look of its own keeps the standard's defaults: 8
    // pixels round the page, a paragraph 1em from the top.
    const own = [_][]const u8{
        "<!DOCTYPE html><style></style><p id=p>x",
        "<!DOCTYPE html><link rel=stylesheet href=s.css><p id=p>x",
        "<!DOCTYPE html><p id=p style=\"\">x",
        "<!DOCTYPE html><body bgcolor=white><p id=p>x",
        "<!DOCTYPE html><p id=p><font color=red>x</font>",
        "<!DOCTYPE html><table bgcolor=red></table><p id=p>x",
    };
    for (own) |html| {
        var laid: Laid = undefined;
        try laid.initWith(html, 400, 300, .{ .system = system });
        defer laid.deinit();
        const r = try laid.rectOf("p");
        try testing.expectEqual(@as(i32, 8), r[0]);
    }
}

test "the system's look as a sheet: its fonts named, a listing's share of the em" {
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try look.writeSystem(memory_mod.test_memory, &out, .{ .document = "Go \"Sans\"", .code = "go-mono", .font_size = 16, .monospace_size = 12 });
    try testing.expect(mem.indexOf(u8, out.items(), "body { font-family: \"Go \\\"Sans\\\"\", sans-serif; }") != null);
    try testing.expect(mem.indexOf(u8, out.items(), "font-family: \"go-mono\", monospace; font-size: 75.00%; }") != null);
    out.clear();
    try look.writeSystem(memory_mod.test_memory, &out, .{});
    try testing.expect(mem.indexOf(u8, out.items(), "body { font-family: sans-serif; }") != null);
    try testing.expect(mem.indexOf(u8, out.items(), "xmp { font-family: monospace; }") != null);
}

test "a list's numbers: start, reversed and value" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<ol start=3><li>a<li>b</ol>
        \\<ol reversed><li>c<li>d<li>e</ol>
        \\<ol reversed start=20><li>f<li>g</ol>
        \\<ol reversed><li>h<li value=6>i<li>j</ol>
        \\<ol reversed><li>k<div style="counter-increment: list-item -1"></div><li>l</ol>
        \\<ol start="10xyz" type=i><li>m</ol>
    , 400, 600);
    defer laid.deinit();
    try expectTexts(&laid, &.{
        "3. ",  "4. ",
        "3. ",  "2. ",
        "1. ",  "20. ",
        "19. ",
        // li-value-reversed-001 and -004 of web-platform-tests.
        "7. ",
        "6. ",  "5. ",
        "3. ",  "1. ",
        "x. ",
    });
}

test "a reversed counter read before its items are counted" {
    var laid: Laid = undefined;
    // css-lists' counter-reset-reversed-list-item: seven items, the first
    // reading the counter in its ::before.
    try laid.init(
        \\<!DOCTYPE html><style>
        \\.li { display: list-item } ::marker { content: none }
        \\.reset-reversed { counter-reset: reversed(list-item) }
        \\.result::before { content: counter(list-item) }
        \\</style>
        \\<div><span class="li result reset-reversed"></span><span class="li"></span><span class="li"></span><span class="li"></span><span class="li"></span><span class="li"></span><span class="li"></span></div>
    , 400, 300);
    defer laid.deinit();
    try expectTexts(&laid, &.{"7"});
}

test "quotes: q opens and closes them, nested ones in single quotes" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><p>He said <q>she said <q>no</q></q>.</p>
    , 400, 300);
    defer laid.deinit();
    try expectTexts(&laid, &.{ "\u{201C}", "\u{2018}", "\u{2019}", "\u{201D}" });
}

test "the canvas takes the body's background, and text is painted in its colour" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><body style="background-color: #00ff00; color: rgb(1, 2, 3)"><p>x</p>
    , 100, 100);
    defer laid.deinit();
    const items = laid.page.display.items();
    try testing.expect(items.len >= 3);
    try testing.expectEqual(paint.Kind.rect, items[1].kind);
    try testing.expectEqual(@as(u32, 0xFF00FF00), items[1].colour);
    var text_colour: u32 = 0;
    for (items) |item| {
        if (item.kind == .text) text_colour = item.colour;
    }
    try testing.expectEqual(@as(u32, 0xFF010203), text_colour);
}

/// The lines of the `index`th block child of the body.
fn linesOf(laid: *Laid, index: usize) *const box_mod.Lines {
    var b = laid.page.root.?.first.?.first.?;
    var i: usize = 0;
    while (i < index) : (i += 1) b = b.next.?;
    return b.lines.?;
}

fn textOf(lines: *const box_mod.Lines, fragment: usize) []const u8 {
    const f = lines.fragments[fragment];
    return lines.text[f.start..f.end];
}

/// Each line's text as its fragments have it, the lines apart by " / ".
fn lineTexts(lines: *const box_mod.Lines, buf: []u8) []const u8 {
    var n: usize = 0;
    for (lines.lines, 0..) |ln, index| {
        if (index > 0) {
            @memcpy(buf[n..][0..3], " / ");
            n += 3;
        }
        for (lines.fragments[ln.first..][0..ln.count]) |f| {
            if (f.kind != .text) continue;
            const t = lines.text[f.start..f.end];
            @memcpy(buf[n..][0..t.len], t);
            n += t.len;
        }
    }
    return buf[0..n];
}

test "a space kerned with the letters next to it, at a line's end too, as Chrome sets them" {
    var laid: Laid = undefined;
    try laid.initWith(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 54px }</style>
        \\<div>xx AAAA BB</div>
        \\<div style="width: 53px">xx AAAA BB</div>
        \\<div>xx <b>AAAA</b> BB</div>
    , 400, 300, .{ .kerning = 64 });
    defer laid.deinit();
    var buf: [64]u8 = undefined;
    // `xx AAAA` is 56 pixels, 54 with its space before `A` and its `A`
    // before the space that hangs a pixel closer each.
    try testing.expectEqualStrings("xx AAAA / BB", lineTexts(linesOf(&laid, 0), &buf));
    try testing.expectEqualStrings("xx / AAAA / BB", lineTexts(linesOf(&laid, 1), &buf));
    // Text in another font is set apart, kerned with none of it.
    try testing.expectEqualStrings("xx / AAAA / BB", lineTexts(linesOf(&laid, 2), &buf));
}

test "a justified line spread at its spaces, its last line not" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 100px; text-align: justify }</style>
        \\<div>aaaa bbbb cccc dddd</div><div>aaaaaaaaaa bbbb</div>
    , 400, 300);
    defer laid.deinit();
    const a = linesOf(&laid, 0);
    try testing.expectEqual(@as(usize, 2), a.lines.len);
    // "aaaa bbbb" is 72 pixels: the one space takes the 28 left.
    try testing.expectEqual(@as(i32, 28 * 64), a.fragments[0].word_spacing);
    try testing.expectEqual(@as(i32, 100 * 64), a.fragments[0].width);
    try testing.expectEqual(@as(i32, 0), a.fragments[1].word_spacing);
    try testing.expectEqual(@as(i32, 72 * 64), a.fragments[1].width);
    // A line of one word, too long, put at its start.
    const b = linesOf(&laid, 1);
    try testing.expectEqualStrings("aaaaaaaaaa", textOf(b, 0));
    try testing.expectEqual(@as(i32, 0), b.fragments[0].x);
}

test "text-indent: the first line in, or with hanging all others" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 100px; text-indent: 16px }</style>
        \\<div>aaaa bbbb cccc</div><div style="text-indent: 16px hanging">aaaa bbbb cccc dddd</div>
        \\<div style="text-indent: 10%">a</div>
    , 400, 300);
    defer laid.deinit();
    const a = linesOf(&laid, 0);
    try testing.expectEqual(@as(usize, 2), a.lines.len);
    try testing.expectEqual(@as(i32, 16 * 64), a.fragments[0].x);
    try testing.expectEqual(@as(i32, 0), a.fragments[1].x);
    const h = linesOf(&laid, 1);
    try testing.expectEqual(@as(usize, 2), h.lines.len);
    try testing.expectEqualStrings("aaaa bbbb", textOf(h, 0));
    try testing.expectEqual(@as(i32, 0), h.fragments[0].x);
    try testing.expectEqualStrings("cccc dddd", textOf(h, 1));
    try testing.expectEqual(@as(i32, 16 * 64), h.fragments[1].x);
    try testing.expectEqual(@as(i32, 10 * 64), linesOf(&laid, 2).fragments[0].x);
}

test "white space kept, lines broken where the text breaks them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=p style="white-space: pre">a  b
        \\c</div><div id=l style="white-space: pre-line">a  b  
        \\  c</div><div id=b>a<br>b<br><br>c</div>
    , 400, 300);
    defer laid.deinit();
    const p = linesOf(&laid, 0);
    try testing.expectEqual(@as(usize, 2), p.lines.len);
    try testing.expectEqualStrings("a  b", textOf(p, 0));
    try testing.expectEqualStrings("c", textOf(p, 1));
    const l = linesOf(&laid, 1);
    try testing.expectEqual(@as(usize, 2), l.lines.len);
    try testing.expectEqualStrings("a b", textOf(l, 0));
    try testing.expectEqualStrings("c", textOf(l, 1));
    // Two breaks in a row make an empty line of the strut's height.
    try expectRect(&laid, "b", .{ 0, 64, 400, 64 });
}

test "text-transform: the full case, words across inline boxes, full width, full-size kana" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 400px }</style>
        \\<div id=u style="text-transform: uppercase">straße ﬁx</div>
        \\<div style="text-transform: capitalize">hel<b>lo</b> wor'ld don't 3rd _x ǆemal (ok) ß ⅰⅰ Ǆa ⓐⓐ</div>
        \\<div style="text-transform: lowercase">ΟΔΟΣ ΣΑΣ Σ. ΟΔΟ<b>Σ</b> ΟΔΟΣ<b>X</b> ΟΔΟΣ<b>'</b>Α ΟΔΟΣ<br>Α</div>
        \\<div id=f style="text-transform: full-width">ab   c</div>
        \\<div style="text-transform: full-width; white-space: pre">a b</div>
        \\<div style="text-transform: full-size-kana">ァィゥ ｧ</div>
        \\<div style="text-transform: full-width full-size-kana">ｧ</div>
        \\<div style="text-transform: capitalize">a<br>b c</div>
        \\<ol style="text-transform: uppercase; list-style: lower-alpha inside; margin: 0; padding: 0"><li id=li>x</ol>
    , 400, 300);
    defer laid.deinit();
    // One character to two and to three, laid out as they are written:
    // eleven characters, 88 pixels.
    const upper = linesOf(&laid, 0);
    try testing.expectEqualStrings("STRASSE FIX", upper.text);
    try testing.expectEqual(@as(i32, 88 * 64), upper.fragments[0].width);
    // A word goes on across an inline box; an apostrophe between letters
    // is inside one; a digit is the first letter of its word; a low line
    // joins; ǆ has a title case of its own, and ß is Ss; a small Roman
    // numeral is a letter, a capital Ǆ is ǅ (Chrome 159), circled letters are none.
    try testing.expectEqualStrings("Hello Wor'ld Don't 3rd _X ǅemal (Ok) Ss Ⅰⅰ ǅa ⓐⓐ", linesOf(&laid, 1).text);
    // A sigma at a word's end is final, whichever box ends the word; one
    // the next box's text goes on from, past an apostrophe, is not.
    try testing.expectEqualStrings("οδος σας σ. οδος οδοσx οδοσ'α οδοςα", linesOf(&laid, 2).text);
    // A space that collapses is no full-width one; one kept is.
    try testing.expectEqualStrings("ａｂ ｃ", linesOf(&laid, 3).text);
    try testing.expectEqualStrings("ａ\u{3000}ｂ", linesOf(&laid, 4).text);
    try testing.expectEqualStrings("アイウ ｱ", linesOf(&laid, 5).text);
    // Full width first, then full size.
    try testing.expectEqualStrings("ア", linesOf(&laid, 6).text);
    // A forced break ends a word.
    try testing.expectEqualStrings("AB C", linesOf(&laid, 7).text);
    // A marker is written as its list style writes it.
    const list = laid.page.root.?.first.?.first.?.next.?.next.?.next.?.next.?.next.?.next.?.next.?.next.?.first.?;
    try testing.expectEqual(@as(?*const Node, tree.findId(laid.doc.public.node, "li")), list.node);
    try testing.expectEqualStrings("a. X", list.lines.?.text);

    // A place in the lines is found in the source: within the two
    // letters ß came to, at ß; after them, after it.
    const strasse = tree.findId(laid.doc.public.node, "u").?.first.?;
    try testing.expectEqual(@as(?*const Node, strasse), laid.page.hit(41 * 64, 4 * 64).?.place.node);
    try testing.expectEqual(@as(u32, 4), laid.page.hit(41 * 64, 4 * 64).?.place.offset);
    try testing.expectEqual(@as(u32, 6), laid.page.hit(45 * 64, 4 * 64).?.place.offset);
    // The full-width div's line, below the two of the lowercase one.
    try testing.expectEqual(@as(u32, 1), laid.page.hit(9 * 64, 4 * 16 * 64 + 4 * 64).?.place.offset);
    // What is copied is the source's: text-transform changes nothing of
    // it, the white space collapsed as it was laid out.
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{ .node = strasse, .offset = 2 }, .{ .node = strasse, .offset = 8 }, &out);
    try testing.expectEqualStrings("raße ", out.items());
    out.clear();
    const wide = tree.findId(laid.doc.public.node, "f").?.first.?;
    try laid.page.text(.{ .node = wide, .offset = 0 }, .{ .node = wide, .offset = 6 }, &out);
    try testing.expectEqualStrings("ab c", out.items());
}

test "tab-size: a kept tab goes on to its next stop" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { white-space: pre; tab-size: 4 }</style>
        \\<div id=t>abc&#9;y</div>
        \\<div>abcd&#9;y</div>
        \\<div style="tab-size: 3.25">abc&#9;y</div>
        \\<div style="text-indent: 3px">&#9;y</div>
        \\<div style="tab-size: 10">&#9;<span style="tab-size: 4">&#9;A</span></div>
        \\<div style="tab-size: 10">x<span style="font-size: 10px">&#9;</span>y</div>
        \\<div style="tab-size: 8; letter-spacing: 2px; word-spacing: 10px">&#9;A</div>
        \\<div style="tab-size: 20px">ab&#9;y</div>
        \\<div style="tab-size: 0">a&#9;y</div>
        \\<div style="white-space: pre-wrap; width: 60px">abcdef&#9;&#9;y</div>
        \\<div style="white-space: normal">a&#9;y</div>
        \\<div style="width: max-content">ab&#9;c</div>
    , 400, 600);
    defer laid.deinit();
    // The stops are every four spaces, 32 pixels: a tab after three
    // letters is 8 wide; one right at a stop goes on to the next.
    const tab = linesOf(&laid, 0);
    try testing.expectEqual(@as(usize, 3), tab.fragments.len);
    try testing.expect(tab.fragments[1].tab);
    try testing.expectEqual(@as(i32, 24 * 64), tab.fragments[1].x);
    try testing.expectEqual(@as(i32, 8 * 64), tab.fragments[1].width);
    const expected = [_]i32{
        32,
        64,
        // Two pixels to the stop at 26 is less than half a 0: the next.
        52,
        // The stops count from the content's start, not the indent's.
        32,
        // Each tab by its own tab-size: 80, then the next of every 32.
        96,
        // Spaces of the block's font, whatever the tab's own.
        80,
        // A space's advance with the block's letter and word spacing.
        160,
        // A length; four pixels to the stop is half a 0, and enough.
        20,
        8,
    };
    for (expected, 0..) |x, index| {
        const lines = linesOf(&laid, index);
        const last = lines.fragments[lines.fragments.len - 1];
        try testing.expectEqual(x * 64, last.x);
    }
    // Where lines wrap, tabs at a line's end hang there as spaces do.
    const wrap = linesOf(&laid, 9);
    try testing.expectEqual(@as(usize, 2), wrap.lines.len);
    try testing.expectEqualStrings("y", wrap.text[wrap.fragments[wrap.lines[1].first].start..wrap.fragments[wrap.lines[1].first].end]);
    try testing.expectEqual(@as(i32, 0), wrap.fragments[wrap.lines[1].first].x);
    // Where white space collapses, a tab is a space.
    try testing.expectEqualStrings("a y", linesOf(&laid, 10).text);
    // The greatest width counts the tab where the line puts it.
    var sized = laid.page.root.?.first.?.first.?;
    for (0..11) |_| sized = sized.next.?;
    try testing.expectEqual(@as(i32, 40 * 64), sized.width);

    // A place in a tab: before it in its first half, after it in its
    // second; a copy has the tab.
    const text = tree.findId(laid.doc.public.node, "t").?.first.?;
    try testing.expectEqual(@as(u32, 3), laid.page.hit(26 * 64, 4 * 64).?.place.offset);
    try testing.expectEqual(@as(u32, 4), laid.page.hit(30 * 64, 4 * 64).?.place.offset);
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{ .node = text, .offset = 0 }, .{ .node = text, .offset = 5 }, &out);
    try testing.expectEqualStrings("abc\ty", out.items());
}

test "overflow-wrap: a word too long for its line broken where its text lets it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 40px; overflow-wrap: break-word }</style>
        \\<div>aaaaaaaaaaaa</div>
        \\<div>aaa bbbbbbbbbbbb</div>
        \\<div>aaa<b>bbbbbbbbbb</b></div>
        \\<div>aaaaaaaaaa bb</div>
        \\<div style="width: 4px">abc</div>
        \\<div style="white-space: nowrap">aaaaaaaaaaaa</div>
        \\<div style="text-indent: 16px">aaaaaaaaaaaa</div>
        \\<div style="overflow-wrap: normal; word-break: break-word">aaaaaaaaaaaa</div>
        \\<div>a<span style="overflow-wrap: normal">bbbbbbbbbb</span>cc</div>
        \\<div>abcdefg-hijklmno</div>
        \\<div style="overflow-wrap: normal">aaaaaaaaaaaa</div>
        \\<div style="width: min-content; overflow-wrap: anywhere">aaaaaa bbbb</div>
        \\<div style="width: min-content">aaaaaa bbbb</div>
        \\<div style="width: min-content; overflow-wrap: normal; word-break: break-word">aaaaaa bbbb</div>
    , 400, 600);
    defer laid.deinit();
    // Five letters to a line, each 8 pixels in 40.
    const expected = [_][]const u8{
        "aaaaa / aaaaa / aa",
        // A word goes to the next line before it is broken.
        "aaa / bbbbb / bbbbb / bb",
        // A word across an inline box breaks where it is too long.
        "aaabb / bbbbb / bbb",
        // The spaces after a word stay with its rest, and hang.
        "aaaaa / aaaaa / bb",
        // A cluster to a line at least.
        "a / b / c",
        "aaaaaaaaaaaa",
        "aaa / aaaaa / aaaa",
        // word-break: break-word is overflow-wrap: anywhere.
        "aaaaa / aaaaa / aa",
        // Not inside text that lets no word break, nor after it: the
        // line runs on to the first place after it that may.
        "a / bbbbbbbbbbc / c",
        // The places a line may break come first.
        "abcde / fg- / hijkl / mno",
        "aaaaaaaaaaaa",
    };
    var buf: [128]u8 = undefined;
    for (expected, 0..) |text, index| {
        try testing.expectEqualStrings(text, lineTexts(linesOf(&laid, index), &buf));
    }
    // anywhere's breaks count for the least width, break-word's do not.
    var sized = laid.page.root.?.first.?.first.?;
    for (0..11) |_| sized = sized.next.?;
    try testing.expectEqual(@as(i32, 8 * 64), sized.width);
    try testing.expectEqual(@as(i32, 48 * 64), sized.next.?.width);
    try testing.expectEqual(@as(i32, 8 * 64), sized.next.?.next.?.width);
}

test "hyphens: a line broken at a soft hyphen ends with a hyphen" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 40px }</style>
        \\<div id=s>aa&shy;bb&shy;cc&shy;dd</div>
        \\<div style="hyphenate-character: '=='">aaa&shy;bbb</div>
        \\<div style="hyphens: none">aa&shy;bb&shy;cc&shy;dd</div>
        \\<div>aa&shy;aaa&shy;bb</div>
        \\<div style="width: 200px">aa&shy;bb</div>
        \\<div>aa&shy;<br>bb</div>
        \\<div>aaaaa&shy;bb</div>
        \\<div>aa&shy;<i>aaa&shy;</i>bb</div>
        \\<div style="width: min-content">aaa&shy;bb</div>
        \\<div style="width: min-content"><i>aaa&shy;</i>bb</div>
    , 400, 600);
    defer laid.deinit();
    // Five letters to a line; a soft hyphen takes nothing, the hyphen a
    // letter's room.
    const expected = [_][]const u8{
        "aa\u{AD}bb\u{AD}- / cc\u{AD}dd",
        "aaa\u{AD}== / bbb",
        // No place to break at a soft hyphen.
        "aa\u{AD}bb\u{AD}cc\u{AD}dd",
        // Not where the hyphen would leave the line too long.
        "aa\u{AD}- / aaa\u{AD}bb",
        // Nor where the line does not break.
        "aa\u{AD}bb",
        "aa\u{AD} / bb",
        // Where it has no other place, the hyphen past its room.
        "aaaaa\u{AD}- / bb",
        // The hyphen of a box closed on a soft hyphen counts.
        "aa\u{AD}- / aaa\u{AD}bb",
    };
    var buf: [128]u8 = undefined;
    for (expected, 0..) |text, index| {
        try testing.expectEqualStrings(text, lineTexts(linesOf(&laid, index), &buf));
    }
    const hyphenated = linesOf(&laid, 0);
    try testing.expect(hyphenated.fragments[1].hyphen);
    try testing.expectEqual(@as(i32, 32 * 64), hyphenated.fragments[1].x);
    try testing.expectEqual(@as(i32, 8 * 64), hyphenated.fragments[1].width);
    // The least width counts the hyphen of a piece ending at a soft
    // hyphen.
    var sized = laid.page.root.?.first.?.first.?;
    for (0..8) |_| sized = sized.next.?;
    try testing.expectEqual(@as(i32, 32 * 64), sized.width);
    try testing.expectEqual(@as(i32, 32 * 64), sized.next.?.width);

    // A place on the hyphen is after the soft hyphen; a copy has no
    // hyphen.
    const text = tree.findId(laid.doc.public.node, "s").?.first.?;
    try testing.expectEqual(@as(u32, 8), laid.page.hit(34 * 64, 4 * 64).?.place.offset);
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{ .node = text, .offset = 0 }, .{ .node = text, .offset = 14 }, &out);
    try testing.expectEqualStrings("aa\u{AD}bb\u{AD}cc\u{AD}dd", out.items());
}

/// The host's hyphenation for the tests: the places of a few words, as
/// their hyphens have them, in English and German alone - a language
/// from `en` or `de` on -, any case; at least `before` letters before a
/// place and `after` after it.
const HostHyphenation = struct {
    /// The words asked about, and the limits asked last.
    asked: u32 = 0,
    before: u32 = 0,
    after: u32 = 0,

    const words = [_][]const u8{ "ex-am-ple", "am-ple", "hy-phen-ation", "hy-phen-at-ed", "phe-nat-ed", "a-ban-don" };

    fn hyphenation(h: *HostHyphenation) seam.Hyphenation {
        return .{ .context = h, .vtable = &.{ .hyphenate = hyphenate } };
    }

    fn hyphenate(context: *anyopaque, language: []const u8, word: []const u8, points: []u8, before: u32, after: u32) u32 {
        const h: *HostHyphenation = @ptrCast(@alignCast(context));
        h.asked += 1;
        h.before = before;
        h.after = after;
        @memset(points[0..word.len], 0);
        if (!std.ascii.startsWithIgnoreCase(language, "en") and !std.ascii.startsWithIgnoreCase(language, "de")) return 0;
        for (words) |known| {
            var letters: [32]u8 = undefined;
            var n: usize = 0;
            for (known) |ch| {
                if (ch == '-') continue;
                letters[n] = ch;
                n += 1;
            }
            if (!std.ascii.eqlIgnoreCase(letters[0..n], word)) continue;
            var count: u32 = 0;
            var at: usize = 0;
            for (known, 0..) |ch, i| {
                if (ch != '-') {
                    at += 1;
                    continue;
                }
                if (i == 0 or at < before or n - at < after) continue;
                points[at] = 1;
                count += 1;
            }
            return count;
        }
        return 0;
    }
};

test "hyphens: auto breaks the word that overflows its line at its last place that fits" {
    var laid: Laid = undefined;
    try laid.initWith(
        \\<!DOCTYPE html><html lang=en><style>body { margin: 0 } div { hyphens: auto; width: 64px }</style>
        \\<div style="width: 104px">aa example bb</div>
        \\<div>aa example bb</div>
        \\<div style="width: 56px">aa example bb</div>
        \\<div style="width: 16px">example bb</div>
        \\<div style="width: 48px">aaaaa example bb</div>
        \\<div style="width: 40px">example</div>
        \\<div>aa example</div>
        \\<div style="width: 8px">hyphenated</div>
        \\<div style="width: 8px">abandon</div>
        \\<div style="width: 40px">(example), bb</div>
        \\<div style="width: 40px">&#x201C;example&#x201D; bb</div>
        \\<div style="width: 40px">example&#x2019;s bb</div>
        \\<div style="width: 40px">aa Example bb</div>
        \\<div lang=de style="width: 40px">aa Example bb</div>
        \\<div lang=EN-gb style="width: 40px">aa example bb</div>
        \\<div lang=fr style="width: 40px">aa example bb</div>
        \\<div style="width: 40px"><span lang=de><span>example</span> bb</span></div>
        \\<div style="width: 40px; hyphens: manual">aa example bb</div>
        \\<div style="width: 40px; hyphens: none">aa ex&shy;am&shy;ple bb</div>
        \\<div style="width: 40px">aa ex&shy;ample bb</div>
        \\<div style="width: 40px; white-space: nowrap">example bb</div>
        \\<div style="width: 16px; overflow-wrap: break-word">example bb</div>
        \\<div style="width: 40px">exam<b>ple</b> bb</div>
        \\<div style="width: 40px">aa <span style="hyphens: manual">example</span> bb</div>
        \\<div>aa <span>example</span></div>
        \\<div>aa<span> example</span></div>
        \\<div style="width: 40px; text-transform: uppercase">aa example bb</div>
        \\<div style="width: 40px; text-transform: lowercase">aa Example bb</div>
        \\<div style="width: 40px; word-break: break-all">aa example bb</div>
    , 400, 1400, .{ .hyphenation = true });
    defer laid.deinit();
    const expected = [_][]const u8{
        // A word that fits is not broken.
        "aa example bb",
        // One that overflows at its last place where it fits with its
        // hyphen.
        "aa exam- / ple bb",
        "aa ex- / ample / bb",
        // Where none fits and the line has nowhere else to break: at the
        // first, past the room.
        "ex- / am- / ple / bb",
        // Else on the next line, broken there.
        "aaaaa / exam- / ple bb",
        // The last word alone on its line, but not after another.
        "exam- / ple",
        "aa / example",
        // Never fewer than three letters after a hyphen, nor than two
        // before it; the rest of a word broken is hyphenated as a word of
        // its own (`phe-nat-ed`, not `hy-phen-at-ed`'s places).
        "hy- / phe- / nated",
        "aban- / don",
        // Punctuation and quotes read past.
        "(ex- / am- / ple), / bb",
        "\u{201C}ex- / am- / ple\u{201D} / bb",
        // A word with an apostrophe has no letters the patterns know.
        "example\u{2019}s / bb",
        // English words with a capital are not broken, German ones are.
        "aa / Example / bb",
        "aa / Exam- / ple / bb",
        "aa / exam- / ple / bb",
        // A language with no patterns.
        "aa / example / bb",
        // The language of the nearest element with a `lang`.
        "exam- / ple / bb",
        // `manual` and `none` as they were.
        "aa / example / bb",
        "aa / ex\u{AD}am\u{AD}ple / bb",
        // The part after a soft hyphen a word of its own.
        "aa / ex\u{AD}am- / ple / bb",
        // Text that does not wrap.
        "example bb",
        // Where nothing fits, a word that may break does so.
        "ex / am / pl / e / bb",
        // A word across inline boxes, broken inside one: not where they
        // meet.
        "ex- / ample / bb",
        "aa / example / bb",
        // The last word after an inline box's edge, as the first of its
        // text, is broken; after a space in it, not.
        "aa exam- / ple",
        "aa / example",
        // In English a capital is looked for as the text is shown.
        "AA / EXAMPLE / BB",
        "aa / exam- / ple / bb",
        // Where any letter may end a line, none is hyphenated.
        "aa ex / ample / bb",
    };
    var buf: [256]u8 = undefined;
    for (expected, 0..) |text, index| {
        try testing.expectEqualStrings(text, lineTexts(linesOf(&laid, index), &buf));
    }
    // The limits are at least Chrome's patterns': two before, three after.
    try testing.expectEqual(@as(u32, 2), laid.hyphenation.before);
    try testing.expectEqual(@as(u32, 3), laid.hyphenation.after);
    // The hyphen ends the line in the text's font, past its letters.
    const broken = linesOf(&laid, 1);
    const hyphen = broken.fragments[broken.lines[0].first + broken.lines[0].count - 1];
    try testing.expect(hyphen.hyphen);
    try testing.expectEqual(@as(i32, 7 * 8 * 64), hyphen.x);
}

test "hyphens: auto - the limits, the least width, and a page with no language" {
    var laid: Laid = undefined;
    try laid.initWith(
        \\<!DOCTYPE html><style>body { margin: 0 } div { hyphens: auto; width: 8px }</style>
        \\<div lang=en-us>example</div>
        \\<div lang=en-us style="hyphenate-limit-chars: 8">example</div>
        \\<div lang=en-us style="hyphenate-limit-chars: auto 2 2">example</div>
        \\<div lang=en-us style="hyphenate-limit-chars: auto 3 2">example</div>
        \\<div lang=en-us style="hyphenate-limit-chars: auto 2 4">example</div>
        \\<div lang=en-us style="hyphenate-limit-chars: auto 3 4">example</div>
        \\<div>example</div>
        \\<div lang="">example</div>
        \\<div lang=en style="width: min-content">aa hyphenation bb</div>
        \\<div lang=en style="width: min-content; hyphenate-character: '=='">example</div>
        \\<div style="width: min-content">hyphenation</div>
    , 400, 900, .{ .hyphenation = true });
    defer laid.deinit();
    const expected = [_][]const u8{
        "ex- / am- / ple",
        "example",
        "ex- / am- / ple",
        "exam- / ple",
        "ex- / ample",
        "example",
        // No language, nothing to hyphenate by.
        "example",
        "example",
    };
    var buf: [256]u8 = undefined;
    for (expected, 0..) |text, index| {
        try testing.expectEqualStrings(text, lineTexts(linesOf(&laid, index), &buf));
    }
    // The least width: the widest piece, its hyphen with it.
    var sized = laid.page.root.?.first.?.first.?;
    for (0..8) |_| sized = sized.next.?;
    try testing.expectEqual(@as(i32, 5 * 8 * 64), sized.width);
    try testing.expectEqual(@as(i32, 4 * 8 * 64), sized.next.?.width);
    try testing.expectEqual(@as(i32, 11 * 8 * 64), sized.next.?.next.?.width);
}

test "hyphens: auto in the document's language, as its content-language says" {
    const pages = [_]struct { head: []const u8, lines: []const u8 }{
        .{ .head = "<meta http-equiv=content-language content=de>", .lines = "exam- / ple" },
        .{ .head = "<meta http-equiv=Content-Language content=' en-GB '>", .lines = "exam- / ple" },
        // A list of languages names none; an element's `lang`, even an
        // empty one, comes first.
        .{ .head = "<meta http-equiv=content-language content='de, en'>", .lines = "example" },
        .{ .head = "<html lang=''><meta http-equiv=content-language content=de>", .lines = "example" },
        .{ .head = "<html lang=fr><meta http-equiv=content-language content=de>", .lines = "example" },
    };
    var source: [512]u8 = undefined;
    var buf: [256]u8 = undefined;
    for (pages) |page| {
        const html = try std.fmt.bufPrint(&source, "<!DOCTYPE html>{s}<style>body {{ margin: 0 }} div {{ hyphens: auto; width: 40px }}</style><div>example</div>", .{page.head});
        var laid: Laid = undefined;
        try laid.initWith(html, 400, 600, .{ .hyphenation = true });
        defer laid.deinit();
        try testing.expectEqualStrings(page.lines, lineTexts(linesOf(&laid, 0), &buf));
    }
}

test "hyphens: auto with no hyphenation is manual" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><html lang=en><style>body { margin: 0 } div { hyphens: auto; width: 40px }</style>
        \\<div>aa example bb</div>
        \\<div>aa ex&shy;ample bb</div>
    , 400, 600);
    defer laid.deinit();
    var buf: [256]u8 = undefined;
    try testing.expectEqualStrings("aa / example / bb", lineTexts(linesOf(&laid, 0), &buf));
    try testing.expectEqualStrings("aa / ex\u{AD}- / ample / bb", lineTexts(linesOf(&laid, 1), &buf));
    try testing.expectEqual(@as(u32, 0), laid.hyphenation.asked);
}

test "text-wrap: balance evens a block's lines, pretty leaves no word alone at the end" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 160px } .b { text-wrap: balance } .p { text-wrap: pretty; width: 120px }</style>
        \\<div class=b>The quick brown fox jumps</div>
        \\<div class=b style="text-align: center">The quick brown fox jumps</div>
        \\<div class=b style="width: 80px">aa bb cc dd ee ff gg hh ii jj kk ll mm nn oo pp qq rr ss tt uu vv ww xx yy zz a</div>
        \\<div class=p>aaa bbb ccc ddd e</div>
        \\<div class=p>aaa bbb ccc ddd eee fff ggg hhh iii jjj kkk lll mmm nnn ooo ppp qqq rrr sss ttt u</div>
        \\<div class=p>aaa bbb ccc ddd ee f</div>
        \\<div class=p>aaaaaaaaaaaaaa b</div>
        \\<div class=p>aaa bbb ccc ddd e<br>aaa bbb ccc ddd e</div>
        \\<div>aaa bbb ccc ddd e</div>
        \\<div class=b style="width: 64px; text-align: center">aaaaa b c</div>
        \\<div class=b>ee ff gg hh ii jj kk ll mm nn oo pp<br>aaaa bbbb cccc dddd eeee ffff gggg</div>
    , 400, 900);
    defer laid.deinit();
    const expected = [_][]const u8{
        "The quick brown / fox jumps",
        "The quick brown / fox jumps",
        // Nine lines are more than balance evens.
        "aa bb cc / dd ee ff / gg hh ii / jj kk ll / mm nn oo / pp qq rr / ss tt uu / vv ww xx / yy zz a",
        "aaa bbb ccc / ddd e",
        // Only the end of a long paragraph.
        "aaa bbb ccc ddd / eee fff ggg hhh / iii jjj kkk lll / mmm nnn ooo ppp / qqq rrr sss / ttt u",
        // Two words on the last line, or one with nothing to take down.
        "aaa bbb ccc ddd / ee f",
        "aaaaaaaaaaaaaa / b",
        // Each paragraph to a forced break.
        "aaa bbb ccc / ddd e / aaa bbb ccc / ddd e",
        "aaa bbb ccc ddd e",
        // Two places to break at are too few to score: the narrowest room
        // that keeps two lines.
        "aaaaa / b c",
        // Only the block's first paragraph.
        "ee ff gg hh ii jj / kk ll mm nn oo pp / aaaa bbbb cccc dddd / eeee ffff gggg",
    };
    var buf: [256]u8 = undefined;
    for (expected, 0..) |text, index| {
        try testing.expectEqualStrings(text, lineTexts(linesOf(&laid, index), &buf));
    }
    // Balanced, the lines are aligned in the whole room still.
    const centred = linesOf(&laid, 1);
    const second = centred.lines[1];
    try testing.expectEqual(@as(i32, (160 - 9 * 8) * 64 / 2), centred.fragments[second.first].x);
    try testing.expectEqual(@as(i32, (64 - 5 * 8) * 64 / 2), linesOf(&laid, 9).fragments[0].x);
}

/// The block a block child of the body holds first: `index`th of them.
fn innerOf(laid: *Laid, index: usize) *Box {
    var b = laid.page.root.?.first.?.first.?;
    var i: usize = 0;
    while (i < index) : (i += 1) b = b.next.?;
    return b.first.?;
}

/// The style the piece of text `text` of `lines` was laid out in.
fn styleOfText(lines: *const box_mod.Lines, text: []const u8) *const css.Style {
    for (lines.fragments) |f| {
        if (f.kind == .text and mem.eql(u8, lines.text[f.start..f.end], text)) return lines.items[f.item].style;
    }
    std.debug.panic("no text \"{s}\"", .{text});
}

fn colourOfText(lines: *const box_mod.Lines, text: []const u8) u32 {
    const st = styleOfText(lines, text);
    return paint.colourOf(st, st.text.color);
}

fn sizeOfText(lines: *const box_mod.Lines, text: []const u8) f32 {
    return styleOfText(lines, text).font.size;
}

const red_argb: u32 = 0xFFFF0000;
const blue_argb: u32 = 0xFF0000FF;
const lime_argb: u32 = 0xFF00FF00;
const black_argb: u32 = 0xFF000000;

test "::first-line: the first formatted line in its styles, the rest in the boxes' own" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div, p { margin: 0; width: 160px }
        \\.c::first-line { color: red; font-size: 32px } .c b { color: blue }
        \\.d::first-line { color: red } .d p { color: blue }
        \\.e::first-line { color: red } .e p::first-line { color: lime }
        \\.f::first-line { color: red; font-size: 32px } .f span { border: 1px solid }
        \\.h::first-line { font-size: 32px } .h span { font-size: 0.5em }
        \\.a::first-line { color: red } .a::before { content: "bb " } .a::after { content: " cc" }
        \\.t::first-line { text-transform: uppercase }
        \\.i::first-line { color: red } .i span { display: inline-block }
        \\.n::first-line { color: red }
        \\</style>
        \\<p class=c>aaa bbb ccc ddd <b>eee</b></p>
        \\<div class=d><p>aaa bbb ccc ddd eee fff ggg</p></div>
        \\<div class=e><p>aaa bbb ccc ddd eee fff ggg</p></div>
        \\<p class=f>xx <span>aaa bbb ccc ddd</span></p>
        \\<p class=h>aa <span>bbb ccc</span> ddd eee fff ggg <span>hh</span></p>
        \\<p class=a>aaa</p>
        \\<p class=a>aaa bbb ccc ddd eee fff</p>
        \\<p class=t>stra&szlig;e bb cc dd ee ff gg</p>
        \\<p class=i><span>xx</span> yy</p>
        \\<div class=n><p></p>aaa<p>bbb</p></div>
    , 400, 900);
    defer laid.deinit();
    var buf: [256]u8 = undefined;
    // The first line at 32 pixels holds two words, the rest at 16 all
    // three left: the first line's style ends with it.
    const c = linesOf(&laid, 0);
    try testing.expectEqualStrings("aaa bbb / ccc ddd eee", lineTexts(c, &buf));
    try testing.expectEqual(red_argb, colourOfText(c, "aaa bbb"));
    try testing.expectEqual(@as(f32, 32), sizeOfText(c, "aaa bbb"));
    try testing.expectEqual(black_argb, colourOfText(c, "ccc ddd "));
    try testing.expectEqual(@as(f32, 16), sizeOfText(c, "ccc ddd "));
    try testing.expectEqual(blue_argb, colourOfText(c, "eee"));
    try testing.expect(c.fragments[c.lines[0].first].first_line);
    try testing.expect(!c.fragments[c.lines[1].first].first_line);
    // A block's first line is that of the first block in it: its
    // `::first-line` over the inner block's style, the inner one's own
    // over that.
    const d = innerOf(&laid, 1).lines.?;
    try testing.expectEqualStrings("aaa bbb ccc ddd eee / fff ggg", lineTexts(d, &buf));
    try testing.expectEqual(red_argb, colourOfText(d, "aaa bbb ccc ddd eee"));
    try testing.expectEqual(blue_argb, colourOfText(d, "fff ggg"));
    try testing.expectEqual(lime_argb, colourOfText(innerOf(&laid, 2).lines.?, "aaa bbb ccc ddd eee"));
    // An inline box across the line goes on in its own style: its
    // border in its colour there, the next line as high as its text.
    const f = linesOf(&laid, 3);
    try testing.expectEqualStrings("xx aaa / bbb ccc ddd", lineTexts(f, &buf));
    try testing.expectEqual(@as(f32, 16), sizeOfText(f, "bbb ccc ddd"));
    try testing.expectEqual(linesOf(&laid, 0).lines[1].height, f.lines[1].height);
    var span: ?*const Box = null;
    for (f.items) |item| {
        if (item.kind == .open) span = item.box;
    }
    var colours: [8]u32 = undefined;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box == span.? and n < colours.len) {
            colours[n] = item.colour;
            n += 1;
        }
    }
    try testing.expectEqualSlices(u32, &.{ red_argb, red_argb, red_argb, black_argb, black_argb, black_argb }, colours[0..n]);
    // `em` against the first line's font size there.
    const h = linesOf(&laid, 4);
    try testing.expectEqualStrings("aa bbb ccc / ddd eee fff ggg hh", lineTexts(h, &buf));
    try testing.expectEqual(@as(f32, 16), sizeOfText(h, "bbb ccc"));
    try testing.expectEqual(@as(f32, 8), sizeOfText(h, "hh"));
    try testing.expectEqual(@as(f32, 16), sizeOfText(h, "ddd eee fff ggg "));
    // `::before` and `::after` on the first line take its style.
    const a = linesOf(&laid, 5);
    try testing.expectEqual(red_argb, colourOfText(a, "bb "));
    try testing.expectEqual(red_argb, colourOfText(a, " cc"));
    const a2 = linesOf(&laid, 6);
    try testing.expectEqualStrings("bb aaa bbb ccc ddd / eee fff cc", lineTexts(a2, &buf));
    try testing.expectEqual(red_argb, colourOfText(a2, "bb "));
    try testing.expectEqual(black_argb, colourOfText(a2, " cc"));
    // Its `text-transform` writes the text, and the line breaks after it.
    try testing.expectEqualStrings("STRASSE BB CC DD EE / ff gg", lineTexts(linesOf(&laid, 7), &buf));
    // An inline block keeps its own.
    const i = linesOf(&laid, 8);
    try testing.expectEqual(red_argb, colourOfText(i, " yy"));
    const inline_block = innerOf(&laid, 8);
    try testing.expectEqual(black_argb, colourOfText(inline_block.lines.?, "xx"));
    // A first block that makes no line ends the first formatted line
    // all the same (CSS Pseudo 4 2.2, as Chrome 159 holds it): none
    // for the text after it.
    var n_box = innerOf(&laid, 9);
    n_box = n_box.next.?;
    try testing.expectEqual(black_argb, colourOfText(n_box.lines.?, "aaa"));
    try testing.expectEqual(black_argb, colourOfText(n_box.next.?.lines.?, "bbb"));
}

/// The colours of the rectangles drawn for `box`, in order.
fn rectColours(laid: *Laid, box: *const Box, into: []u32) []u32 {
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box == box and n < into.len) {
            into[n] = item.colour;
            n += 1;
        }
    }
    return into[0..n];
}

test "::first-line: its decorations and background as Blink draws them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div, p { margin: 0; width: 160px }
        \\.s { text-decoration: underline } .s::first-line { color: red } .s span { color: green }
        \\.k::first-line { text-decoration: underline } .k p::first-line { color: lime }
        \\.e { text-decoration: underline; text-decoration-color: blue } .e::first-line { color: red }
        \\.y::first-line { background: yellow }
        \\</style>
        \\<p class=s>aaa <span>bbb</span> ccc ddd eee fff ggg</p>
        \\<div class=k><p>aaa bbb ccc ddd eee fff ggg</p></div>
        \\<p class=e>aaa bbb ccc ddd eee fff ggg</p>
        \\<p class=y>aaa bbb ccc ddd eee fff ggg</p>
    , 400, 900);
    defer laid.deinit();
    var colours: [8]u32 = undefined;
    const body = laid.page.root.?.first.?;
    // A block's own lines on its first line in the colour there, under
    // an inline box of another colour too.
    const s = body.first.?;
    try testing.expectEqualSlices(u32, &.{ red_argb, red_argb, red_argb, black_argb }, rectColours(&laid, s, &colours));
    // The lines of an outer block's `::first-line` in the inner one's
    // colour there.
    try testing.expectEqualSlices(u32, &.{lime_argb}, rectColours(&laid, s.next.?, &colours));
    // A colour of their own they keep.
    try testing.expectEqualSlices(u32, &.{ blue_argb, blue_argb }, rectColours(&laid, s.next.?.next.?, &colours));
    // Its background behind the line's content, as high as its font.
    const y = s.next.?.next.?.next.?;
    var found = false;
    for (laid.page.display.items()) |item| {
        if (item.kind != .rect or item.box != y) continue;
        try testing.expectEqual(@as(u32, 0xFFFFFF00), item.colour);
        try testing.expectEqual(@as(i32, 19 * 8 * 64), item.width);
        try testing.expectEqual(@as(i32, 16 * 64), item.height);
        try testing.expectEqual(y.y + y.lines.?.lines[0].baseline - 13 * 64, item.y);
        found = true;
    }
    try testing.expect(found);
}

/// The `index`th box made for a `::first-letter`, in the order of the
/// tree.
fn letterBox(laid: *Laid, index: usize) ?*const Box {
    var count: usize = 0;
    return findLetter(laid.page.root.?, index, &count);
}

fn findLetter(box: *const Box, index: usize, count: *usize) ?*const Box {
    if (box.pseudo == .first_letter) {
        if (count.* == index) return box;
        count.* += 1;
    }
    var child = box.first;
    while (child) |b| : (child = b.next) {
        if (findLetter(b, index, count)) |found| return found;
    }
    return null;
}

fn letterText(box: *const Box) []const u8 {
    const run = box.first.?;
    return run.text[run.text_from..];
}

test "::first-letter: a box of its own, styled over the style its text has" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div, p { margin: 0; width: 300px }
        \\.a::first-letter { font-size: 32px } .a { color: lime } .a em { color: blue }
        \\.q::first-letter { color: red }
        \\.b::first-letter { color: red } .b::before { content: "\BB  " }
        \\.g::first-letter { color: red } .g img { width: 10px; height: 10px }
        \\.n::first-letter { color: red } .o::first-letter { color: red } .o p::first-letter { color: lime }
        \\.l::first-line { color: blue; font-size: 32px } .l::first-letter { font-size: 48px }
        \\</style>
        \\<p class=a><em>Hello</em> world</p>
        \\<p class=q>  "(Quoted) letter</p>
        \\<p class=q>T-shirt</p>
        \\<p class=b>Before</p>
        \\<p class=g><img src="data:,">Image</p>
        \\<div class=n><p>Inner</p></div>
        \\<div class=o><p>Own</p></div>
        \\<p class=l>Line</p>
        \\<p class=q>"<b>Q</b>uote</p>
        \\<p class=q><br>Broken</p>
    , 400, 900);
    defer laid.deinit();
    var buf: [128]u8 = undefined;
    // Inside the inline box its text is in, over that box's style.
    const a = letterBox(&laid, 0).?;
    try testing.expectEqualStrings("H", letterText(a));
    try testing.expectEqual(@as(f32, 32), a.style.font.size);
    try testing.expectEqual(blue_argb, paint.colourOf(a.style, a.style.text.color));
    try testing.expect(a.parent.?.node == innerOf(&laid, 0).node);
    try testing.expectEqualStrings("Hello world", lineTexts(linesOf(&laid, 0), &buf));
    try testing.expectEqual(@as(f32, 16), sizeOfText(linesOf(&laid, 0), "ello"));
    // The spaces and punctuation before it go with it.
    try testing.expectEqualStrings("  \"(Q", letterText(letterBox(&laid, 1).?));
    try testing.expectEqualStrings("\"(Quoted) letter", lineTexts(linesOf(&laid, 1), &buf));
    try testing.expectEqualStrings("T", letterText(letterBox(&laid, 2).?));
    // Punctuation in `::before` alone: its letter in the text after it,
    // the first letter that punctuation.
    const b = letterBox(&laid, 3).?;
    try testing.expectEqualStrings("\u{BB} ", letterText(b));
    try testing.expect(b.parent.?.pseudo == .before);
    // A first letter for the next block in, the innermost one's rules.
    const n = letterBox(&laid, 4).?;
    try testing.expectEqualStrings("I", letterText(n));
    try testing.expectEqual(red_argb, paint.colourOf(n.style, n.style.text.color));
    const o = letterBox(&laid, 5).?;
    try testing.expectEqualStrings("O", letterText(o));
    try testing.expectEqual(lime_argb, paint.colourOf(o.style, o.style.text.color));
    // Over the first line's style.
    const l = letterBox(&laid, 6).?;
    try testing.expectEqual(@as(f32, 48), l.style.font.size);
    try testing.expectEqual(blue_argb, paint.colourOf(l.style, l.style.text.color));
    // Punctuation alone in a text, its letter in the next: the first
    // letter is the punctuation.
    try testing.expectEqualStrings("\"", letterText(letterBox(&laid, 7).?));
    // None after a picture or a forced break.
    try testing.expect(letterBox(&laid, 8) == null);
}

test "spaces at a line's end hang past the end of an inline box" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 64px }</style>
        \\<div>aaaa <i>bbb </i><b>cc</b></div>
        \\<div>aaaa <i>bbb </i></div>
        \\<div style="width: 72px">aaaa <i style="padding-right: 8px">bbb </i>cc</div>
        \\<div>aaaa <i>bbb <u></u></i>cc</div>
        \\<div style="width: min-content">aaa <i>bbbb </i>cc</div>
        \\<div style="width: max-content">aaa <i>bbb </i></div>
    , 400, 600);
    defer laid.deinit();
    const expected = [_][]const u8{ "aaaa bbb / cc", "aaaa bbb", "aaaa bbb / cc", "aaaa bbb / cc" };
    var buf: [128]u8 = undefined;
    for (expected, 0..) |text, index| {
        try testing.expectEqualStrings(text, lineTexts(linesOf(&laid, index), &buf));
    }
    // Nor do they count in the least width or the greatest.
    var sized = laid.page.root.?.first.?.first.?;
    for (0..4) |_| sized = sized.next.?;
    try testing.expectEqual(@as(i32, 32 * 64), sized.width);
    try testing.expectEqual(@as(i32, 56 * 64), sized.next.?.width);
}

test "word-break and hyphens: each piece of text by its own box's" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 40px }</style>
        \\<div>aa<span style="hyphens: none">bb&shy;cc</span>dd</div>
        \\<div style="hyphens: none">aa<span style="hyphens: manual">bb&shy;cc</span>dd</div>
        \\<div style="word-break: break-all">aaa<span style="word-break: normal">bbbbbbbb</span>cc</div>
        \\<div>aaa<span style="word-break: break-all">bbbbbbbb</span></div>
    , 400, 600);
    defer laid.deinit();
    // A place between two boxes is as the text before it has it.
    const expected = [_][]const u8{
        "aabb\u{AD}ccdd",
        "aabb\u{AD}- / ccdd",
        "aaa / bbbbbbbbc / c",
        "aaabb / bbbbb / b",
    };
    var buf: [128]u8 = undefined;
    for (expected, 0..) |text, index| {
        try testing.expectEqualStrings(text, lineTexts(linesOf(&laid, index), &buf));
    }
}

test "vertical-align: super raises a box and the line grows" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=d>a<span style="vertical-align: super; font-size: 10px">2</span></div>
    , 400, 300);
    defer laid.deinit();
    // The box: 8 above its baseline and 2 below, its baseline 16/3 + 1
    // pixels up; the strut 13 above and 3 below.
    const lines = linesOf(&laid, 0);
    try testing.expectEqual(@as(i32, 917 + 192), lines.lines[0].height);
    try testing.expectEqual(@as(i32, 917), lines.lines[0].baseline);
}

test "an inline box's borders and paddings take room at its sides" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div>ab<span id=s style="padding: 0 4px; border-left: 2px solid">cd</span>ef</div>
        \\<ul style="list-style-position: inside; padding: 0; margin: 0"><li>x</ul>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "s", .{ 16, 0, 26, 16 });
    const d = linesOf(&laid, 0);
    try testing.expectEqualStrings("ef", textOf(d, 3));
    try testing.expectEqual(@as(i32, 42 * 64), d.fragments[3].x);
    // The marker inside, before the item's text.
    var texts: [4]paint.Item = undefined;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and n < texts.len and item.y >= 16 * 64) {
            texts[n] = item;
            n += 1;
        }
    }
    try testing.expectEqual(@as(usize, 2), n);
    // Its disc a shape (html.library 1.71), the space after it text.
    try testing.expectEqualStrings(" ", texts[0].text);
    try testing.expectEqualStrings("x", texts[1].text);
    // As wide as Blink makes a disc, a pixel back and an em before the
    // text: -1 + 6 + 16 at an ascent of 13 (html.library 1.71).
    try testing.expectEqual(@as(i32, 21 * 64), texts[1].x);
}

test "what is under a point, and the text between two places" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<p id=p>Hello   <a id=a href="x.html">big <b>world</b></a></p><p id=q>Second  line<br>third</p>
    , 400, 300);
    defer laid.deinit();
    // "Hello big world", 16 pixels down, the paragraph's margin: the
    // point in the "l" of "world" (x 13 * 8 + 5), nearer its start.
    const hit = laid.page.hit((13 * 8 + 3) * 64, 21 * 64).?;
    const b = tree.findId(laid.doc.public.node, "a").?.first.?.next.?;
    try testing.expectEqual(@as(?*const Node, b), hit.node);
    try testing.expectEqual(@as(?*const Node, tree.findId(laid.doc.public.node, "a").?), hit.link);
    try testing.expectEqual(@as(?*const Node, b.first.?), hit.place.node);
    try testing.expectEqual(@as(u32, 3), hit.place.offset);
    // On the space after "Hello", nearer its end: past the three spaces
    // the one stands for in the source.
    const after = laid.page.hit((5 * 8 + 5) * 64, 21 * 64).?;
    const hello = tree.findId(laid.doc.public.node, "p").?.first.?;
    try testing.expectEqual(@as(?*const Node, hello), after.place.node);
    try testing.expectEqual(@as(u32, 8), after.place.offset);

    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{}, .{}, &out);
    try testing.expectEqualStrings("Hello big world\nSecond line\nthird", out.items());
    out.clear();
    try laid.page.text(.{ .node = hello, .offset = 2 }, .{ .node = b.first.?, .offset = 3 }, &out);
    try testing.expectEqualStrings("llo big wor", out.items());
    out.clear();
    // Backwards, and to the end of a node.
    const third = tree.findId(laid.doc.public.node, "q").?.last.?;
    try laid.page.text(.{ .node = third, .offset = 5 }, .{ .node = b.first.?, .offset = 4 }, &out);
    try testing.expectEqualStrings("d\nSecond line\nthird", out.items());
}

test "a <base> is what a <link>'s address is read against" {
    const Fetched = struct {
        var asked: [64]u8 = undefined;
        var asked_len: usize = 0;
        var base: [64]u8 = undefined;
        var base_len: usize = 0;
        fn fetch(_: *anyopaque, address: []const u8, b: ?[]const u8) ?[]const u8 {
            @memcpy(asked[0..address.len], address);
            asked_len = address.len;
            const bb = b orelse "";
            @memcpy(base[0..bb.len], bb);
            base_len = bb.len;
            return "p { margin: 3px }";
        }
        fn release(_: *anyopaque, _: []const u8) void {}
        fn resolve(_: *anyopaque, _: []const u8, _: ?[]const u8, _: []u8) ?[:0]const u8 {
            return null;
        }
    };
    var styler = HostStyler{};
    var fixed = seam.Fixed{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><link rel=stylesheet href="s.css"><base href="http://example.com/a/"><style>body { margin: 0 }</style><p id=p>x
    , .{})).doc;
    defer doc.destroy();
    var context: u8 = 0;
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .fetch = .{ .context = &context, .fetch = Fetched.fetch, .release = Fetched.release, .resolve = Fetched.resolve },
    });
    defer page.destroy();
    try page.layOut(200, 100);
    try testing.expectEqualStrings("s.css", Fetched.asked[0..Fetched.asked_len]);
    try testing.expectEqualStrings("http://example.com/a/", Fetched.base[0..Fetched.base_len]);
    const r = page.nodeBox(tree.findId(doc.public.node, "p").?).?;
    try testing.expectEqual(@as(i32, 3 * 64), r.y);
}

/// A background picture drawn: `address`'s, within `clip` (x, y, width,
/// height), its copies of `tile` (x, y, width, height, step across, step
/// down) - all in 64ths.
fn expectTiles(item: paint.Item, address: []const u8, clip: [4]i32, tile: [6]i32) !void {
    const got_clip = [4]i32{ item.x, item.y, item.width, item.height };
    const t = item.tile;
    const got_tile = [6]i32{ t.x, t.y, t.width, t.height, t.step_x, t.step_y };
    if (item.picture != HostPictures.handleOf(address) or !mem.eql(i32, &got_clip, &clip) or !mem.eql(i32, &got_tile, &tile)) {
        std.debug.print("tiles {any} in {any}, expected {s}'s {any} in {any}\n", .{ got_tile, got_clip, address, tile, clip });
        return error.TestExpectedEqual;
    }
}

/// Pixels in 64ths.
fn u(pixels: i32) i32 {
    return pixels * seam.unit;
}

test "backgrounds' pictures: sized, placed and repeated as their properties say, the bottom layer first" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 200px; height: 100px; border: 4px solid; padding: 6px }</style>
        \\<div style="background: red url(square.png) no-repeat right 10px bottom 5px"></div>
        \\<div style="background: url(wide.png) 0 0 / 50% auto repeat-x content-box"></div>
        \\<div style="background: url(square.png) no-repeat, url(wide.png) space; width: 300px"></div>
        \\<div style="background: url(square.png) 0 0 / 30px round"></div>
        \\<div style="background: url(wide.png) center / contain no-repeat"></div>
        \\<div style="background: url(wide.png) center / cover no-repeat"></div>
        \\<div style="display: none; background: url(big.png)"></div>
        \\<div style="background: url(square.png) 0 0 / 0 auto, url(square.png) 0 0 / 40px 50px no-repeat padding-box content-box"></div>
    , 400, 300);
    defer laid.deinit();
    var room: [10]paint.Item = undefined;
    const tiles = laid.tilesOf(&room);
    try testing.expectEqual(@as(usize, 8), tiles.len);
    // Within the border box; placed in the padding box from its right
    // and bottom, once.
    try expectTiles(tiles[0], "square.png", .{ 0, 0, u(220), u(120) }, .{ u(166), u(71), u(40), u(40), 0, 0 });
    // Its colour under it, in the border box.
    var red = false;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.colour == 0xFFFF0000) red = item.x == 0 and item.y == 0 and item.width == u(220) and item.height == u(120);
    }
    try testing.expect(red);
    // Half the content box across, the height by its ratio - drawn once
    // down, so to whole pixels, 67 for 66.7, as Chrome 159 draws it
    // (since 1.62); across only, within the content box.
    try expectTiles(tiles[1], "wide.png", .{ u(10), u(130), u(200), u(100) }, .{ u(10), u(130), u(100), u(67), u(100), 0 });
    // The bottom layer first: two copies spaced to fill 312 pixels, one
    // down where two do not fit; then the top one.
    try expectTiles(tiles[2], "wide.png", .{ 0, u(240), u(320), u(120) }, .{ u(4), u(244), u(120), u(80), u(192), 0 });
    try expectTiles(tiles[3], "square.png", .{ 0, u(240), u(320), u(120) }, .{ u(4), u(244), u(40), u(40), 0, 0 });
    // Rounded to 7 copies across 212 pixels and 4 down 112.
    try expectTiles(tiles[4], "square.png", .{ 0, u(360), u(220), u(120) }, .{ u(4), u(364), 13568 / 7, u(28), 13568 / 7, u(28) });
    // Contained: as high as the room, centred across.
    try expectTiles(tiles[5], "wide.png", .{ 0, u(480), u(220), u(120) }, .{ u(26), u(484), u(168), u(112), 0, 0 });
    // Covering: as wide as the room, centred down - at whole pixels, as
    // Blink snaps a picture drawn once: 589.3 to 730.7 drawn from 589 to
    // 731 (since 1.62).
    try testing.expectEqual(@as(i32, u(212)), tiles[6].tile.width);
    try testing.expectEqual(@as(i32, u(142)), tiles[6].tile.height);
    try testing.expectEqual(@as(i32, u(589)), tiles[6].tile.y);
    // A layer 0 across is not drawn; one placed in the padding box drawn
    // within the content box.
    try expectTiles(tiles[7], "square.png", .{ u(10), u(730), u(200), u(100) }, .{ u(4), u(724), u(40), u(50), 0, 0 });
    // The box not shown asks for no picture.
    try testing.expectEqual(@as(usize, 2), laid.pictures.asked);
}

test "the canvas takes the body's pictures, placed as the root's; an inline box's run on from part to part; one fixed to the viewport" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px } p { margin: 0; width: 100px }</style>
        \\<body background=" square.png " style="background-position: 5px 7px">
        \\<div style="margin-top: 50px; height: 20px; background: url(square.png) fixed"></div>
        \\<p><span style="background: url(wide.png)">aaaa aaaa aaaa</span></p>
    , 300, 200);
    defer laid.deinit();
    var room: [6]paint.Item = undefined;
    const tiles = laid.tilesOf(&room);
    try testing.expectEqual(@as(usize, 4), tiles.len);
    // The canvas, all of it; the body draws none of its own.
    try expectTiles(tiles[0], "square.png", .{ 0, 0, u(300), u(200) }, .{ u(5), u(7), u(40), u(40), u(40), u(40) });
    try testing.expect(tiles[0].box == laid.page.root.?);
    // Placed in the viewport and drawn over it, under the viewport's
    // shift, within the box's clip before it.
    try expectTiles(tiles[1], "square.png", .{ 0, 0, u(300), u(200) }, .{ 0, 0, u(40), u(40), u(40), u(40) });
    const listed = laid.page.display.items();
    for (listed, 0..) |item, i| {
        if (item.kind != .tiles or item.box != tiles[1].box) continue;
        try testing.expectEqual(paint.Kind.fixed, listed[i - 1].kind);
        try testing.expectEqual(paint.Kind.clip, listed[i - 2].kind);
        try testing.expectEqual([4]i32{ 0, u(50), u(300), u(20) }, [4]i32{ listed[i - 2].x, listed[i - 2].y, listed[i - 2].width, listed[i - 2].height });
    }
    // Two parts on two lines: the second's copies go on where the
    // first's stop.
    try testing.expectEqual(tiles[2].x, tiles[2].tile.x);
    try testing.expectEqual(tiles[3].x - tiles[2].width, tiles[3].tile.x);
    try testing.expect(tiles[3].y > tiles[2].y);
    try testing.expectEqual(tiles[3].y, tiles[3].tile.y);
    // The attribute's address, its spaces left out.
    try testing.expectEqualStrings("square.png", laid.pictures.log[0].address);
}

test "a picture in a <link>'s sheet is read against the sheet's address, one elsewhere against the page's" {
    const Fetched = struct {
        const sheet_address = "http://example.com/css/s.css";
        fn fetch(_: *anyopaque, address: []const u8, _: ?[]const u8) ?[]const u8 {
            if (mem.eql(u8, address, "css/s.css")) return "p { background-image: url(wide.png) }";
            return null;
        }
        fn release(_: *anyopaque, _: []const u8) void {}
        fn resolve(_: *anyopaque, address: []const u8, _: ?[]const u8, into: []u8) ?[:0]const u8 {
            if (!mem.eql(u8, address, "css/s.css")) return null;
            @memcpy(into[0..sheet_address.len], sheet_address);
            into[sheet_address.len] = 0;
            return into[0..sheet_address.len :0];
        }
    };
    var styler = HostStyler{};
    var fixed = seam.Fixed{};
    var pictures = HostPictures{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><link rel=stylesheet href="css/s.css"><style>body { margin: 0 } div { background-image: url(square.png) }</style>
        \\<p>a</p><p>b</p><div>c</div><div style="background-image: url(wide.png)">d</div>
    , .{})).doc;
    defer doc.destroy();
    var context: u8 = 0;
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .fetch = .{ .context = &context, .fetch = Fetched.fetch, .release = Fetched.release, .resolve = Fetched.resolve },
        .pictures = pictures.pictures(),
    });
    try page.layOut(200, 100);
    // Once for the sheet's two paragraphs; the same words in a style
    // attribute are another picture, read against the page's address.
    try testing.expectEqual(@as(usize, 3), pictures.asked);
    try testing.expectEqualStrings("wide.png", pictures.log[0].address);
    try testing.expectEqualStrings(Fetched.sheet_address, pictures.log[0].base.?);
    try testing.expectEqualStrings("square.png", pictures.log[1].address);
    try testing.expectEqual(@as(?[]const u8, null), pictures.log[1].base);
    try testing.expectEqualStrings("wide.png", pictures.log[2].address);
    try testing.expectEqual(@as(?[]const u8, null), pictures.log[2].base);
    // Laid out again: nothing fetched again.
    try page.layOut(300, 100);
    try testing.expectEqual(@as(usize, 3), pictures.asked);
    page.destroy();
    try testing.expectEqual(pictures.made, pictures.given_back);
}

/// Memory that runs out after `left` blocks.
const Failing = struct {
    left: usize,

    fn memory(f: *Failing) memory_mod.Memory {
        return .{ .context = f, .allocFn = alloc, .freeFn = free };
    }

    fn alloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
        const f: *Failing = @ptrCast(@alignCast(context.?));
        if (f.left == 0) return null;
        f.left -= 1;
        return memory_mod.test_memory.allocFn(null, bytes);
    }

    fn free(_: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
        memory_mod.test_memory.freeFn(null, block, bytes);
    }
};

test "memory running out at every block: the page made or not, a layout cut short answering nothing, the next one whole" {
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } li::before { content: "> " }</style>
        \\<p id=p>Some <b>bold <i>and</i></b> plain<span style="display: inline-block">box</span> text.</p>
        \\<ul><li>one<li id=two>two <div>split</div> it</ul><p>The end <img src=wide.png width=60> <img src=gone.png alt=gone>
    , .{})).doc;
    defer doc.destroy();
    const p = tree.findId(doc.public.node, "p").?;
    var styler = HostStyler{};
    var fixed = seam.Fixed{};
    var pictures = HostPictures{};
    var budget: usize = 0;
    var cut: usize = 0;
    while (budget < 10_000) : (budget += 1) {
        var failing = Failing{ .left = budget };
        const page = page_mod.Page.create(failing.memory(), &doc.public, .{ .styler = styler.styler(), .fonts = fixed.fonts(), .unicode_base = unicode_tests.base(), .pictures = pictures.pictures() }) catch continue;
        defer page.destroy();
        page.layOut(400, 300) catch {
            cut += 1;
            try testing.expect(page.hit(5 * 64, 5 * 64) == null);
            try testing.expect(page.nodeBox(p) == null);
            var out: memory_mod.List(u8) = .{};
            try page.text(.{}, .{}, &out);
            try testing.expectEqual(@as(usize, 0), out.len);
            try testing.expectEqual(@as(usize, 0), page.display.len);
            failing.left = std.math.maxInt(usize);
            try page.layOut(400, 300);
            try testing.expect(page.nodeBox(p) != null);
            continue;
        };
        try testing.expect(page.nodeBox(p) != null);
        break;
    }
    // Some layouts were cut short, and one was not.
    try testing.expect(cut > 0);
    try testing.expect(budget < 10_000);
    try testing.expectEqual(@as(usize, 0), fixed.open_count);
    try testing.expect(pictures.made > 0);
    try testing.expectEqual(pictures.made, pictures.given_back);
}

test "pictures: at their natural size on the baseline, a side from the other by the ratio, held in by max-width; each made once" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><base href="pictures/"><style>body { margin: 0; font-size: 16px }</style>
        \\<div id=d>ab <img id=a src="wide.png"> cd</div>
        \\<p id=p2><img id=w src="wide.png" width=60></p>
        \\<p id=p3><img id=h src=" wide.png " style="height: 40px"></p>
        \\<div id=box style="width: 100px"><img id=m src="big.png" style="max-width: 100%"></div>
        \\<img id=both src="wide.png" width=30 height=30>
        \\<img id=again src="wide.png">
    , 400, 600);
    defer laid.deinit();
    // "ab " is 24 pixels; the picture's bottom on the baseline, the line
    // the font's descent below it.
    try expectRect(&laid, "a", .{ 24, 0, 120, 80 });
    try expectRect(&laid, "d", .{ 0, 0, 400, 83 });
    // 60 across, so 40 down; 40 down, so 60 across.
    try expectRect(&laid, "w", .{ 0, 99, 60, 40 });
    try expectRect(&laid, "h", .{ 0, 158, 60, 40 });
    // 1000 by 500 held in to 100 across, its ratio kept.
    try expectRect(&laid, "m", .{ 0, 217, 100, 50 });
    // Both sides given; the two on one line's baseline.
    try expectRect(&laid, "both", .{ 0, 320, 30, 30 });
    try expectRect(&laid, "again", .{ 38, 270, 120, 80 });
    // Two pictures made for six boxes, read against the page's base.
    try testing.expectEqual(@as(usize, 2), laid.pictures.asked);
    try testing.expectEqual(@as(usize, 2), laid.pictures.made);
    try testing.expectEqualStrings("pictures/", laid.pictures.base.?);
    // Drawn into the content boxes, smooth.
    var room: [8]paint.Item = undefined;
    const items = laid.pictureItems(&room);
    try testing.expectEqual(@as(usize, 6), items.len);
    try testing.expectEqual(HostPictures.handleOf("wide.png"), items[0].picture);
    try testing.expectEqual(@as(i32, 24 * 64), items[0].x);
    try testing.expectEqual(@as(i32, 0), items[0].y);
    try testing.expectEqual(@as(i32, 120 * 64), items[0].width);
    try testing.expectEqual(@as(i32, 80 * 64), items[0].height);
    try testing.expect(items[0].smooth);
    try testing.expectEqual(HostPictures.handleOf("big.png"), items[3].picture);
    // Laid out again at another width: nothing fetched again.
    try laid.page.layOut(300, 600);
    try testing.expectEqual(@as(usize, 2), laid.pictures.asked);
    try expectRect(&laid, "m", .{ 0, 217, 100, 50 });
}

test "border-image: a picture cut in nine, the corners in the border's corners, the sides rounded to whole copies, the middle left out; the borders not drawn" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div style="width: 100px; height: 50px; border: 10px solid red; border-image: url(square.png) 10 round"></div>
        \\<div style="width: 100px; height: 50px; border: 10px solid red; border-image: url(square.png) 25% / 20px / 5px space stretch"></div>
    , 400, 600);
    defer laid.deinit();
    var room: [20]paint.Item = undefined;
    const tiles = laid.tilesOf(&room);
    try testing.expectEqual(@as(usize, 16), tiles.len);
    // The top left corner: the picture's 10 by 10 there, in the border's.
    try expectTiles(tiles[0], "square.png", .{ 0, 0, u(10), u(10) }, .{ 0, 0, u(10), u(10), 0, 0 });
    try testing.expectEqual([4]f32{ 0, 0, 0.25, 0.25 }, tiles[0].source);
    // The top: the slice 20 across at the border's 10 down, five whole
    // copies in its 100.
    try expectTiles(tiles[1], "square.png", .{ u(10), 0, u(100), u(10) }, .{ u(10), 0, u(20), u(10), u(20), 0 });
    try testing.expectEqual([4]f32{ 0.25, 0, 0.75, 0.25 }, tiles[1].source);
    // The left: 2.5 copies 20 down in its 50, rounded to 3.
    try expectTiles(tiles[3], "square.png", .{ 0, u(10), u(10), u(50) }, .{ 0, u(10), u(10), @divTrunc(u(50), 3), 0, @divTrunc(u(50), 3) });
    try expectTiles(tiles[7], "square.png", .{ u(110), u(60), u(10), u(10) }, .{ u(110), u(60), u(10), u(10), 0, 0 });
    // The second: 20px widths round its border box grown by 5px; the
    // top's copies 40 across (the slice 20 at twice its size), as many
    // as fit whole in 90 with the room left shared round them; the
    // sides stretched.
    const y0 = u(70) - u(5);
    try expectTiles(tiles[8], "square.png", .{ -u(5), y0, u(20), u(20) }, .{ -u(5), y0, u(20), u(20), 0, 0 });
    try expectTiles(tiles[9], "square.png", .{ u(15), y0, u(90), u(20) }, .{ u(15) + @divTrunc(u(10), 3), y0, u(40), u(20), u(40) + @divTrunc(u(10), 3), 0 });
    try expectTiles(tiles[11], "square.png", .{ -u(5), y0 + u(20), u(20), u(40) }, .{ -u(5), y0 + u(20), u(20), u(40), 0, 0 });
    // No square of the borders' red.
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect) try testing.expect(item.colour != 0xFFFF0000);
    }
}

test "background-clip: text and background-blend-mode: the background shown through the text's glyphs; a layer blended within the box's own group" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px }</style>
        \\<div style="background: green; background-clip: text; color: transparent">ab <span style="position: relative">cd</span></div>
        \\<div style="height: 20px; background: url(square.png) no-repeat red; background-blend-mode: multiply"></div>
    , 400, 600);
    defer laid.deinit();
    const items = laid.page.display.items();
    const groups = laid.page.fx.effects.items();
    // A group with the text in it, opaque - the span positioned
    // relatively's too -, and none of it found again by a mark ...
    var at: usize = 0;
    while (items[at].kind != .group) at += 1;
    try testing.expectEqual(vector.BLEND_NORMAL, groups[items[at].effect].group.blend);
    at += 1;
    var glyphs: usize = 0;
    while (items[at].kind == .text) : (at += 1) {
        try testing.expectEqual(@as(u32, 0xFF000000), items[at].colour);
        try testing.expect(items[at].lines == null);
        glyphs += 1;
    }
    try testing.expectEqual(@as(usize, 2), glyphs);
    // ... then a group laid on only where that is, the green in it.
    try testing.expectEqual(paint.Kind.group, items[at].kind);
    try testing.expectEqual(vector.BLEND_SOURCE_IN, groups[items[at].effect].group.blend);
    try testing.expectEqual(paint.Kind.rect, items[at + 1].kind);
    try testing.expectEqual(@as(u32, 0xFF008000), items[at + 1].colour);
    try testing.expectEqual(paint.Kind.ungroup, items[at + 2].kind);
    try testing.expectEqual(paint.Kind.ungroup, items[at + 3].kind);
    // The second: the red, and the picture multiplied with it, in a
    // group of their own.
    at += 4;
    while (items[at].kind != .group) at += 1;
    try testing.expectEqual(vector.BLEND_NORMAL, groups[items[at].effect].group.blend);
    try testing.expectEqual(paint.Kind.rect, items[at + 1].kind);
    try testing.expectEqual(@as(u32, 0xFFFF0000), items[at + 1].colour);
    try testing.expectEqual(paint.Kind.group, items[at + 2].kind);
    try testing.expectEqual(vector.BLEND_MULTIPLY, groups[items[at + 2].effect].group.blend);
    try testing.expectEqual(paint.Kind.tiles, items[at + 3].kind);
    try testing.expectEqual(paint.Kind.ungroup, items[at + 4].kind);
    try testing.expectEqual(paint.Kind.ungroup, items[at + 5].kind);
}

test "image-orientation: a picture stood up as its Exif says, or as the file has it under none - its sides swapped, turned back as drawn" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } img { display: block }</style>
        \\<img id=up src="turned.jpg">
        \\<img id=file src="turned.jpg" style="image-orientation: none">
        \\<div style="height: 200px; background: url(turned.jpg) no-repeat; image-orientation: none"></div>
    , 400, 600);
    defer laid.deinit();
    try expectRect(&laid, "up", .{ 0, 0, 120, 80 });
    try expectRect(&laid, "file", .{ 0, 80, 80, 120 });
    var room: [4]paint.Item = undefined;
    const items = laid.pictureItems(&room);
    try testing.expectEqual(@as(usize, 2), items.len);
    try testing.expectEqual(@as(u8, 1), items[0].turn);
    // Turned a quarter clockwise to stand up: a quarter the other way
    // back.
    try testing.expectEqual(@as(u8, 8), items[1].turn);
    try testing.expectEqual(u(80), items[1].width);
    var tiles_room: [2]paint.Item = undefined;
    const tiles = laid.tilesOf(&tiles_room);
    try testing.expectEqual(@as(usize, 1), tiles.len);
    try testing.expectEqual(@as(u8, 8), tiles[0].turn);
    try testing.expectEqual(u(80), tiles[0].tile.width);
    try testing.expectEqual(u(120), tiles[0].tile.height);
}

test "srcset, <picture>, image-set(), <object>, content and list-style-image: the picture chosen, at its density" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } img, object, div { display: block }</style>
        \\<img id=one srcset="big.png 2x, wide.png 1x">
        \\<img id=two srcset="big.png 2x">
        \\<picture><source type="image/avif" srcset="square.png"><source media="(max-width: 500px)" srcset="square.png">
        \\<source media="(min-width: 900px)" type="image/png" srcset="big.png 4x"><img id=three src="wide.png"></picture>
        \\<object id=four data="square.png">words</object>
        \\<object id=five data="missing.png" style="width: 50px">words</object>
        \\<div id=six style="content: url(wide.png)">words</div>
        \\<div id=seven style="height: 300px; background: image-set(url(big.png) 2x type('image/png'), url(wide.png) 1x type('image/jxl')) no-repeat"></div>
        \\<ul style="margin: 0; padding-left: 60px"><li style="list-style-image: url(square.png)">item</li></ul>
        \\<img id=eight srcset="big.png 1000w, wide.png 120w" sizes="(max-width: 100px) 10px, (min-width: 900px) calc(400px + 10vw), 1px">
    , 1000, 2000);
    defer laid.deinit();
    // 1x of two; 2x alone, half its size; the third source - the first
    // of a type known whose query holds -, a quarter.
    try expectRect(&laid, "one", .{ 0, 0, 120, 80 });
    try expectRect(&laid, "two", .{ 0, 80, 500, 250 });
    try expectRect(&laid, "three", .{ 0, 330, 250, 125 });
    // An object of a picture shows it; one whose picture cannot be had
    // what it holds.
    try expectRect(&laid, "four", .{ 0, 455, 40, 40 });
    const five = try laid.rectOf("five");
    try testing.expectEqual(@as(i32, 50), five[2]);
    try testing.expect(five[3] > 0 and five[3] < 40);
    // `content` of a picture alone: replaced by it.
    const six = try laid.rectOf("six");
    try testing.expectEqual(@as(i32, 120), six[2]);
    try testing.expectEqual(@as(i32, 80), six[3]);
    // image-set()'s choice of a type known, at its density.
    var tiles_room: [2]paint.Item = undefined;
    const tiles = laid.tilesOf(&tiles_room);
    try testing.expectEqual(@as(usize, 1), tiles.len);
    try testing.expectEqual(HostPictures.handleOf("big.png"), tiles[0].picture);
    try testing.expectEqual(u(500), tiles[0].tile.width);
    try testing.expectEqual(u(250), tiles[0].tile.height);
    // The marker's picture, outside, the last but `eight`: its right
    // edge 7 pixels from the item's content.
    var room: [8]paint.Item = undefined;
    const pictures = laid.pictureItems(&room);
    const marker = pictures[pictures.len - 2];
    try testing.expectEqual(HostPictures.handleOf("square.png"), marker.picture);
    try testing.expectEqual(u(60 - 7), marker.x + marker.width);
    // `sizes`: the second entry holds, 500 pixels - 1000w is 2x.
    const eight = try laid.rectOf("eight");
    try testing.expectEqual(@as(i32, 500), eight[2]);
    try testing.expectEqual(@as(i32, 250), eight[3]);
}

test "SVG pictures: sized by a ratio alone, by no size, by a side; made again at the size each is shown at" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } img, div { display: block }</style>
        \\<img id=r src="ratio.svg">
        \\<img id=f src="free.svg">
        \\<img id=s src="side.svg">
        \\<img id=c src="ratio.svg" style="width: 100px; height: 100px; object-fit: contain">
        \\<div style="width: 200px; height: 100px; background: url(free.svg) no-repeat"></div>
        \\<div style="width: 200px; height: 100px; background: url(ratio.svg) 0 0 / contain no-repeat"></div>
        \\<img id=again src="ratio.svg" style="width: 100px; height: 100px; object-fit: contain">
    , 400, 2000);
    defer laid.deinit();
    // A ratio alone: as wide as the room. Neither: 300 by 150. A width
    // alone: the default height.
    try expectRect(&laid, "r", .{ 0, 0, 400, 200 });
    try expectRect(&laid, "f", .{ 0, 200, 300, 150 });
    try expectRect(&laid, "s", .{ 0, 350, 50, 150 });
    try expectRect(&laid, "c", .{ 0, 500, 100, 100 });
    var room: [8]paint.Item = undefined;
    const items = laid.pictureItems(&room);
    try testing.expectEqual(@as(usize, 5), items.len);
    // Contained in the box by its ratio: 100 by 50, made at that size.
    try testing.expectEqual(u(100), items[3].width);
    try testing.expectEqual(u(50), items[3].height);
    var tiles_room: [4]paint.Item = undefined;
    const tiles = laid.tilesOf(&tiles_room);
    try testing.expectEqual(@as(usize, 2), tiles.len);
    // No size nor ratio: the room; a ratio: contained in it.
    try testing.expectEqual(u(200), tiles[0].tile.width);
    try testing.expectEqual(u(100), tiles[0].tile.height);
    try testing.expectEqual(u(200), tiles[1].tile.width);
    try testing.expectEqual(u(100), tiles[1].tile.height);
    // Each drawn picture made at the size it is shown at - once for the
    // two of one picture alike -, and that is what is drawn.
    const h = &laid.pictures;
    try testing.expectEqual(@as(usize, 6), h.sized_count);
    const Want = struct { address: []const u8, width: i32, height: i32, item: ?usize };
    const wants = [_]Want{
        .{ .address = "ratio.svg", .width = 400, .height = 200, .item = 0 },
        .{ .address = "free.svg", .width = 300, .height = 150, .item = 1 },
        .{ .address = "side.svg", .width = 50, .height = 150, .item = 2 },
        .{ .address = "ratio.svg", .width = 100, .height = 50, .item = 3 },
        .{ .address = "free.svg", .width = 200, .height = 100, .item = null },
        .{ .address = "ratio.svg", .width = 200, .height = 100, .item = null },
    };
    for (wants) |want| {
        const got = for (h.sized[0..h.sized_count]) |*one| {
            if (one.from == HostPictures.handleOf(want.address).? and one.width == u(want.width) and one.height == u(want.height)) break one;
        } else return error.TestUnexpectedResult;
        if (want.item) |i| try testing.expectEqual(@as(?*anyopaque, @ptrCast(got)), items[i].picture);
    }
    try testing.expectEqual(items[3].picture, items[4].picture);
}

test "inline SVG: its subtree written out as a picture, styled in the page's cascade, its references copied in" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; color: #123456 } .a { fill: currentColor } svg text { font-weight: bold }</style>
        \\<svg style="display: none"><symbol id="s"><path d="M0 0h1"/></symbol></svg>
        \\<svg id=i width="50" height="30" class="a" opacity=".5"><style>rect { stroke: red }</style><rect width="10" height="5" fill="green" style="opacity: .5"/><use href="#s"/><text>a&lt;b</text><foreignObject><p>no</p></foreignObject></svg>
    , 400, 300);
    defer laid.deinit();
    // Its width and height its box's; the hidden one asks for nothing.
    try expectRect(&laid, "i", .{ 0, 0, 50, 30 });
    try testing.expectEqual(@as(usize, 1), laid.pictures.asked);
    const file = laid.pictures.fileText();
    const has = struct {
        fn in(text: []const u8, part: []const u8) !void {
            if (mem.indexOf(u8, text, part) == null) {
                std.debug.print("not in the file: {s}\n{s}\n", .{ part, text });
                return error.TestUnexpectedResult;
            }
        }
    }.in;
    // The root: its attributes but its opacity, which its box has - and,
    // without a viewBox, its width and height (1.61) -, and the page's
    // fill, `currentColor` worked out.
    try has(file, "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" id=\"i\" class=\"a\" style=\"fill:#123456;color:#123456;");
    try testing.expect(mem.indexOf(u8, file, "opacity=") == null);
    // Its own declarations, then the computed values: a rule of its own
    // `<style>`, the page's now, and its attribute; the `<style>` left
    // out.
    try has(file, "<rect width=\"10\" height=\"5\" fill=\"green\" style=\"opacity: .5;fill:#008000;stroke:#ff0000;opacity:0.5\"></rect>");
    try testing.expect(mem.indexOf(u8, file, "<style") == null);
    // Text escaped, styled by the page; nothing a foreignObject holds.
    try has(file, "font-weight:700;font-style:normal\">a&lt;b</text>");
    try has(file, "<foreignObject></foreignObject>");
    // The symbol it uses, from the other `<svg>`.
    try has(file, "<defs><symbol id=\"s\"><path d=\"M0 0h1\"></path></symbol></defs></svg>");
    // Drawn at its box's size.
    var room: [2]paint.Item = undefined;
    const items = laid.pictureItems(&room);
    try testing.expectEqual(@as(usize, 1), items.len);
    try testing.expectEqual(@as(usize, 1), laid.pictures.sized_count);
    try testing.expectEqual(u(50), laid.pictures.sized[0].width);
    try testing.expectEqual(u(30), laid.pictures.sized[0].height);
}

test "image-orientation: each of Exif's eight turns undone by the turn a picture is drawn with under none" {
    // A picture 3 by 2, each pixel its own number.
    const file = [6]u8{ 0, 1, 2, 3, 4, 5 };
    for (1..9) |o| {
        const orientation: u8 = @intCast(o);
        const across: u32 = if (orientation >= 5) 2 else 3;
        const down: u32 = if (orientation >= 5) 3 else 2;
        var up: [6]u8 = undefined;
        for (0..down) |y| for (0..across) |x| {
            const at = seam.turnedFrom(orientation, 3, 2, @intCast(x), @intCast(y));
            up[y * across + x] = file[at[1] * 3 + at[0]];
        };
        const picture = pictures_mod.Picture{ .handle = undefined, .width = @intCast(across), .height = @intCast(down), .orientation = orientation };
        try testing.expectEqual([2]i32{ 3, 2 }, picture.sizeAs(true));
        const back = picture.turnAs(true);
        for (0..2) |y| for (0..3) |x| {
            const at = seam.turnedFrom(back, across, down, @intCast(x), @intCast(y));
            try testing.expectEqual(file[y * 3 + x], up[at[1] * across + at[0]]);
        };
        try testing.expectEqual(@as(u8, 1), picture.turnAs(false));
    }
}

test "pictures that cannot be had, as Chrome 158 shows them (1.56): the icon of a broken picture and the alt text in a box of their own, else a frame of the size given, else the icon, else nothing" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px } p { margin: 0 }
        \\#k::before { content: "[" } #k::after { content: "]" }</style>
        \\<p id=p1>x<img id=t src="gone.png" alt="Alt text">y</p>
        \\<p id=p2>x<img id=s src="gone.png" width=50 height=20>y</p>
        \\<p id=p3>x<img id=n src="gone.png" alt="">y</p>
        \\<p id=p4>x<img id=e alt="No source">y</p>
        \\<p id=p5>x<img id=z src="gone.png">y</p>
        \\<p id=p6>x<img id=k src="gone.png" alt="k">y</p>
    , 400, 300);
    defer laid.deinit();
    // The icon, 16 pixels square, and the text, 8 characters of 8
    // pixels, in an atomic box on the line.
    try expectRect(&laid, "t", .{ 8, 0, 80, 16 });
    // No alt and both sides: a frame of that size on the baseline.
    try expectRect(&laid, "s", .{ 8, 16, 50, 20 });
    try expectRect(&laid, "p2", .{ 0, 16, 400, 23 });
    // An empty alt where it names a picture: nothing, an empty box on
    // the baseline.
    try expectRect(&laid, "n", .{ 8, 52, 0, 0 });
    // No source at all: the icon and the alt text.
    try expectRect(&laid, "e", .{ 8, 55, 88, 16 });
    // No alt and no size: the icon alone, its bottom on the baseline.
    try expectRect(&laid, "z", .{ 8, 71, 16, 16 });
    try expectRect(&laid, "p5", .{ 0, 71, 400, 19 });
    // Not replaced: its ::before and ::after are made, the icon floated
    // before them.
    try expectRect(&laid, "k", .{ 8, 90, 40, 16 });
    // The missing picture asked for once, and the icon; the icon drawn
    // five times - in the frame too.
    try testing.expectEqual(@as(usize, 2), laid.pictures.asked);
    var room: [8]paint.Item = undefined;
    try testing.expectEqual(@as(usize, 5), laid.pictureItems(&room).len);
    // The alt text is drawn, not read as the page's text.
    try expectTexts(&laid, &.{ "Alt text", "No source", "[", "k", "]" });
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{}, .{}, &out);
    try testing.expectEqualStrings("xy\nxy\nxy\nxy\nxy\nxy", out.items());
}

test "an <img> that names no picture and says nothing: a light grey line a pixel wide inside its content box, where that is more than 2 pixels each way, as Chrome 158 draws it (1.56)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } img { vertical-align: top }</style>
        \\<img id=a width=100 height=50 style="padding: 3px"><img id=b width=2 height=10><img id=c width=3 height=3>
    , 400, 300);
    defer laid.deinit();
    var lines: [16]paint.Item = undefined;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.colour == 0xFFC0C0C0 and n < lines.len) {
            lines[n] = item;
            n += 1;
        }
    }
    // Four lines for each of the two, none for the one 2 pixels wide.
    try testing.expectEqual(@as(usize, 8), n);
    const one = seam.unit;
    // Along the top of the first's content box, 3 pixels in.
    try testing.expectEqual(@as(i32, 3 * one), lines[0].x);
    try testing.expectEqual(@as(i32, 3 * one), lines[0].y);
    try testing.expectEqual(@as(i32, 100 * one), lines[0].width);
    try testing.expectEqual(@as(i32, one), lines[0].height);
    // Down its right side, between the lines across.
    try testing.expectEqual(@as(i32, 102 * one), lines[3].x);
    try testing.expectEqual(@as(i32, 4 * one), lines[3].y);
    try testing.expectEqual(@as(i32, 48 * one), lines[3].height);
}

test "pictures as blocks: centred by auto margins, held in by min-width, an aspect-ratio of their own, pixelated, sized by the border box" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } img { display: block }</style>
        \\<img id=c src="square.png" style="margin: 0 auto">
        \\<img id=mn src="square.png" style="min-width: 100px">
        \\<img id=ar src="square.png" style="width: 80px; aspect-ratio: 2 / 1">
        \\<img id=px src="square.png" style="image-rendering: pixelated">
        \\<img id=bb src="square.png" style="width: 50px; padding: 5px; border: 2px solid; box-sizing: border-box">
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "c", .{ 180, 0, 40, 40 });
    try expectRect(&laid, "mn", .{ 0, 40, 100, 100 });
    try expectRect(&laid, "ar", .{ 0, 140, 80, 40 });
    try expectRect(&laid, "px", .{ 0, 180, 40, 40 });
    try expectRect(&laid, "bb", .{ 0, 220, 50, 50 });
    var room: [8]paint.Item = undefined;
    const items = laid.pictureItems(&room);
    try testing.expectEqual(@as(usize, 5), items.len);
    try testing.expect(items[2].smooth);
    try testing.expect(!items[3].smooth);
    // Inside the border and the padding.
    try testing.expectEqual(@as(i32, 7 * 64), items[4].x);
    try testing.expectEqual(@as(i32, 227 * 64), items[4].y);
    try testing.expectEqual(@as(i32, 36 * 64), items[4].width);
    try testing.expectEqual(@as(i32, 36 * 64), items[4].height);
    try testing.expectEqual(@as(usize, 1), laid.pictures.made);
}

test "pictures in an inline block: a percentage width lets the block be narrower than the picture" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px }</style>
        \\<div style="width: 300px"><span id=ib style="display: inline-block"><img id=i src="big.png" style="max-width: 100%"></span></div>
        \\<div style="width: 300px"><span id=fixed style="display: inline-block"><img src="square.png"> <img src="square.png"></span></div>
    , 400, 600);
    defer laid.deinit();
    try expectRect(&laid, "i", .{ 0, 0, 300, 150 });
    try testing.expectEqual(@as(i32, 300), (try laid.rectOf("ib"))[2]);
    // Two pictures of 40 and a space: 88 across.
    try testing.expectEqual(@as(i32, 88), (try laid.rectOf("fixed"))[2]);
}

/// The texts the display list draws, in order.
fn drawnTexts(laid: *Laid, into: [][]const u8) []const []const u8 {
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and n < into.len) {
            into[n] = item.text;
            n += 1;
        }
    }
    return into[0..n];
}

fn expectDrawn(laid: *Laid, expected: []const []const u8) !void {
    var room: [32][]const u8 = undefined;
    const got = drawnTexts(laid, &room);
    if (got.len != expected.len) {
        std.debug.print("drawn: {any}\n", .{got});
        return error.TestExpectedEqual;
    }
    for (expected, got) |e, g| try testing.expectEqualStrings(e, g);
}

/// The drawn text item that reads `text`.
fn drawnItem(laid: *Laid, text: []const u8) ?paint.Item {
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and mem.eql(u8, item.text, text)) return item;
    }
    return null;
}

test "text-wrap: balance in a block a clamp cuts balances the lines the clamp keeps, as Blink does; pretty keeps them greedy" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px } div { width: 120px; line-clamp: 2 }</style>
        \\<div style="text-wrap: balance">1 2 3 4 5 6 7 8 9 0 1 2 3456789012345678901234</div>
        \\<div style="text-wrap: pretty">1 2 3 4 5 6 7 8 9 0 1 2 3456789012345678901234</div>
    , 400, 300);
    defer laid.deinit();
    var buf: [256]u8 = undefined;
    // Fifteen characters a line: greedy, eight numbers and four before
    // the long word; the two lines kept balanced among themselves, the
    // ellipsis after them not counted.
    try testing.expectEqualStrings("1 2 3 4 5 6 / 7 8 9 0 1 2 / 3456789012345678901234", lineTexts(linesOf(&laid, 0), &buf));
    try testing.expectEqualStrings("1 2 3 4 5 6 7 8 / 9 0 1 2 / 3456789012345678901234", lineTexts(linesOf(&laid, 1), &buf));
}

test "a line with text read from right to left painted in the order its fragments stand (paint.visualOrder); one all of left to right as it comes" {
    const F = box_mod.Fragment;
    var order: [paint.most_in_order]u16 = undefined;
    // Read from right to left: the text, an inline box after it standing
    // left of it, and the box's text; from the left, the box before what
    // is in it, which stands where it does.
    const rtl = [_]F{
        .{ .kind = .text, .item = 0, .x = 160 * 64, .level = 1 },
        .{ .kind = .box, .item = 1, .x = 140 * 64 },
        .{ .kind = .text, .item = 2, .x = 140 * 64, .level = 1 },
    };
    try testing.expectEqualSlices(u16, &.{ 1, 2, 0 }, paint.visualOrder(&rtl, &order).?);
    // All of level 0: as it comes, even where a negative margin puts
    // something left of what comes before it.
    const ltr = [_]F{
        .{ .kind = .text, .item = 0, .x = 40 * 64 },
        .{ .kind = .text, .item = 1, .x = 30 * 64 },
    };
    try testing.expect(paint.visualOrder(&ltr, &order) == null);
}

test "line-clamp: the lines kept, an ellipsis ending the last; the block as high as they are" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px } div { width: 200px }</style>
        \\<div id=c style="line-clamp: 2">aaa<br>bbb<br>ccc</div>
        \\<div id=n style="line-clamp: 3">aaa<br>bbb</div>
        \\<div id=w style="width: 50px; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 1">ddd eee fff</div>
        \\<div id=f style="height: 100px; line-clamp: 1">ggg<br>hhh</div>
    , 400, 300);
    defer laid.deinit();
    // Two lines of 16 pixels; fewer lines than the clamp as they were.
    try expectRect(&laid, "c", .{ 0, 0, 200, 32 });
    try expectRect(&laid, "n", .{ 0, 32, 200, 32 });
    try expectRect(&laid, "w", .{ 0, 64, 50, 16 });
    try expectRect(&laid, "f", .{ 0, 80, 200, 100 });
    // What comes after the last line kept is not drawn; an ellipsis
    // after it, in the block's font, on its baseline. After the line
    // `-webkit-line-clamp` clamps at, drawn below the block, as Chrome
    // 158 has it (since 1.56).
    try expectDrawn(&laid, &.{ "aaa", "bbb", "\u{2026}", "aaa", "bbb", "ddd", "\u{2026}", "eee", "fff", "ggg", "\u{2026}" });
    const bbb = drawnItem(&laid, "bbb").?;
    var ellipsis: ?paint.Item = null;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and mem.eql(u8, item.text, "\u{2026}")) {
            ellipsis = item;
            break;
        }
    }
    try testing.expectEqual(bbb.x + 3 * 8 * 64, ellipsis.?.x);
    try testing.expectEqual(bbb.baseline, ellipsis.?.baseline);
    // A point on a line clamped away finds the last one kept - past
    // the end of the line of `w`'s drawn over it.
    const f = tree.findId(laid.doc.public.node, "f").?;
    const hit = laid.page.hit(40 * 64, (80 + 16 + 4) * 64).?;
    try testing.expectEqual(@as(?*const Node, f.first.?), hit.place.node);
}

test "text-overflow: a line past its block's end ends in the mark, what the mark covers not drawn" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px } div { width: 80px; overflow: hidden; white-space: nowrap }</style>
        \\<div style="text-overflow: ellipsis">aaaaaaaaaaaaaaaa</div>
        \\<div style="text-overflow: '--'">bbbbbbbbbbbbbbbb</div>
        \\<div style="text-overflow: ellipsis">cccc</div>
        \\<div style="text-overflow: clip">dddddddddddddddd</div>
        \\<div style="text-overflow: ellipsis; overflow: visible">eeeeeeeeeeeeeeee</div>
        \\<div style="text-overflow: ellipsis">fff <span>gggggggggggggggg</span></div>
    , 400, 300);
    defer laid.deinit();
    // Eight pixels a character: nine and the ellipsis in 80, eight and
    // two dashes; one that fits as it is; clipped, or not cut off, whole.
    try expectDrawn(&laid, &.{
        "aaaaaaaaa",        "\u{2026}",
        "bbbbbbbb",         "--",
        "cccc",             "dddddddddddddddd",
        "eeeeeeeeeeeeeeee", "fff ",
        "ggggg",            "\u{2026}",
    });
    const a = drawnItem(&laid, "aaaaaaaaa").?;
    try testing.expectEqual(@as(i32, 9 * 8 * 64), a.width);
    const dashes = drawnItem(&laid, "--").?;
    try testing.expectEqual(@as(i32, 8 * 8 * 64), dashes.x);
}

test "what is under a point: the box on top, one passed through, a scroll box's content, bars and corner, the viewport's fixed box" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px } p { margin: 0 }
        \\#s { width: 100px; height: 50px; overflow: scroll } #s p { height: 40px }</style>
        \\<p id=under>under under</p>
        \\<div id=over style="position: absolute; left: 0; top: 0; width: 50px; height: 20px"></div>
        \\<div id=ghost style="position: absolute; left: 60px; top: 0; width: 50px; height: 20px; pointer-events: none"></div>
        \\<div id=s><p id=one>1</p><p id=two>2</p><p id=three>3</p></div>
        \\<div style="height: 1000px"></div>
        \\<div id=fix style="position: fixed; left: 200px; top: 0; width: 50px; height: 50px"></div>
    , 400, 300);
    defer laid.deinit();
    const doc = laid.doc.public.node;
    const id = struct {
        fn of(root: *const Node, name: []const u8) ?*const Node {
            return tree.findId(root, name);
        }
    }.of;
    const sdk_html = @import("sdk").html;
    // The positioned box is painted over the paragraph; the one that
    // lets the pointer through is not found.
    try testing.expectEqual(id(doc, "over"), laid.page.hit(10 * 64, 8 * 64).?.node);
    try testing.expectEqual(id(doc, "under"), laid.page.hit(70 * 64, 8 * 64).?.node);

    // The scroll box: below the paragraph, its scrollport 85 by 35
    // pixels between its bars of 15; what it holds 120 pixels high.
    const s = id(doc, "s").?;
    const state = laid.page.nodeScroll(s).?;
    try testing.expectEqual(@as(i32, 85 * 64), state.view_width);
    try testing.expectEqual(@as(i32, 35 * 64), state.view_height);
    try testing.expectEqual(@as(i32, 120 * 64), state.height);
    try testing.expectEqual(@as(i32, 85 * 64), state.most_y);
    try testing.expectEqual(@as(i32, 0), state.most_x);
    var hit = laid.page.hit(10 * 64, 26 * 64).?;
    try testing.expectEqual(id(doc, "one"), hit.node);
    try testing.expectEqual(@as(?*const Node, s), hit.scroller);
    try testing.expectEqual(sdk_html.HTMLHP_CONTENT, hit.part);
    // Its vertical bar 35 pixels long, less than two buttons of 18:
    // each half of it, 17, the thumb the pixel of track between (1.49,
    // as Chrome's); the horizontal one's arrows at its ends, its track
    // between; the corner between the bars.
    hit = laid.page.hit(92 * 64, 21 * 64).?;
    try testing.expectEqual(sdk_html.HTMLHP_ARROW_UP, hit.part);
    try testing.expectEqual(@as(?*const Node, s), hit.scroller);
    try testing.expectEqual(sdk_html.HTMLHP_THUMB_V, laid.page.hit(92 * 64, 33 * 64).?.part);
    try testing.expectEqual(sdk_html.HTMLHP_ARROW_DOWN, laid.page.hit(92 * 64, 46 * 64).?.part);
    try testing.expectEqual(sdk_html.HTMLHP_TRACK_H, laid.page.hit(40 * 64, 60 * 64).?.part);
    try testing.expectEqual(sdk_html.HTMLHP_ARROW_LEFT, laid.page.hit(5 * 64, 60 * 64).?.part);
    try testing.expectEqual(sdk_html.HTMLHP_ARROW_RIGHT, laid.page.hit(80 * 64, 60 * 64).?.part);
    try testing.expectEqual(sdk_html.HTMLHP_CORNER, laid.page.hit(92 * 64, 58 * 64).?.part);
    // Outside it: no scroller.
    try testing.expectEqual(@as(?*const Node, null), laid.page.hit(10 * 64, 8 * 64).?.scroller);

    // Scrolled down 45 pixels: the point is in the second paragraph;
    // what is drawn again is the scrollport and its bars.
    const damage = (try laid.page.scrollNode(s, 0, 45 * 64)).?;
    try testing.expectEqual(page_mod.Rect{ .x = 0, .y = 16 * 64, .width = 100 * 64, .height = 50 * 64 }, damage);
    try testing.expectEqual(@as(i32, 45 * 64), laid.page.nodeScroll(s).?.y);
    try testing.expectEqual(id(doc, "two"), laid.page.hit(10 * 64, 26 * 64).?.node);
    // No further than it goes, and not again where it is; nor a box
    // that does not scroll.
    _ = try laid.page.scrollNode(s, 0, 1000 * 64);
    try testing.expectEqual(@as(i32, 85 * 64), laid.page.nodeScroll(s).?.y);
    try testing.expectEqual(@as(?page_mod.Rect, null), try laid.page.scrollNode(s, 0, 85 * 64));
    try testing.expectEqual(@as(?page_mod.Rect, null), try laid.page.scrollNode(id(doc, "under").?, 0, 10));
    try testing.expectEqual(@as(?page_mod.ScrollState, null), laid.page.nodeScroll(id(doc, "under").?));
    // Laid out again, it stays where it was scrolled to.
    try laid.page.layOut(400, 300);
    try testing.expectEqual(@as(i32, 85 * 64), laid.page.nodeScroll(s).?.y);

    // The viewport scrolled down 100 pixels: the fixed box with it.
    const view = (try laid.page.scrollNode(null, 0, 100 * 64)).?;
    try testing.expectEqual(page_mod.Rect{ .x = 0, .y = 100 * 64, .width = 400 * 64, .height = 300 * 64 }, view);
    const viewport = laid.page.nodeScroll(null).?;
    try testing.expectEqual(@as(i32, 100 * 64), viewport.y);
    try testing.expectEqual(@as(i32, (16 + 50 + 1000 - 300) * 64), viewport.most_y);
    try testing.expectEqual(id(doc, "fix"), laid.page.hit(210 * 64, 110 * 64).?.node);
    try testing.expect(laid.page.hit(210 * 64, 10 * 64).?.node != id(doc, "fix"));
}

test "a gradient sized and placed in its box snapped to whole pixels, as Blink sizes a background's tiles" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=g style="margin-left: 9.4px; width: 77.2px; height: 40px; background: linear-gradient(red, blue)"></div>
        \\<div id=h style="margin-left: 9px; width: 77.8px; height: 40px; background: linear-gradient(red, blue) no-repeat; background-size: 100% 20px"></div>
    , 400, 300);
    defer laid.deinit();
    const doc = laid.doc.public.node;
    var seen: u32 = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .effect) continue;
        const tiles = laid.page.fx.effects.items()[item.effect].tiles;
        // 9.4 to 86.6 is 9 to 87: the gradient 78 pixels wide from the
        // effect's corner, 9; 9 to 86.8 the same.
        try testing.expectEqual(@as(i32, 9 * 64), item.x);
        try testing.expectEqual(@as(i32, 78 * 64), item.width);
        try testing.expectEqual(@as(f32, 0), tiles.x);
        try testing.expectEqual(@as(f32, 78), tiles.gradient.width);
        if (item.box.node == tree.findId(doc, "h").?) try testing.expectEqual(@as(f32, 20), tiles.gradient.height);
        seen += 1;
    }
    try testing.expectEqual(@as(u32, 2), seen);
}

test "backgrounds local to a scroll container's content, in its scroll, and fixed to the viewport, under its shift whatever scrolls" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=s style="overflow: hidden; width: 100px; height: 50px; padding: 5px; background: linear-gradient(red, blue) local content-box"><div style="height: 200px"></div></div>
        \\<div id=f style="height: 40px; background: linear-gradient(red, blue) fixed"></div>
    , 400, 300);
    defer laid.deinit();
    const doc = laid.doc.public.node;
    const s = tree.findId(doc, "s").?;
    const f = tree.findId(doc, "f").?;
    const items = laid.page.display.items();
    var local: ?usize = null;
    var fixed: ?usize = null;
    for (items, 0..) |item, i| {
        if (item.kind != .effect) continue;
        if (item.box.node == s) local = i;
        if (item.box.node == f) fixed = i;
    }
    // Local: within its clip, in its scroll; over what its content
    // takes less its padding, 200 pixels high, not its scrollport's 50.
    const l = local.?;
    try testing.expectEqual(paint.Kind.clip, items[l - 2].kind);
    try testing.expectEqual(paint.Kind.scroll, items[l - 1].kind);
    try testing.expectEqual(paint.Kind.unshift, items[l + 1].kind);
    try testing.expectEqual(paint.Kind.unclip, items[l + 2].kind);
    try testing.expectEqual(@as(i32, 5 * 64), items[l].y);
    try testing.expectEqual(@as(i32, 200 * 64), items[l].height);
    // Fixed: within the box's clip, the viewport's shift after it, over
    // the viewport.
    const x = fixed.?;
    try testing.expectEqual(paint.Kind.clip, items[x - 2].kind);
    try testing.expectEqual(@as(i32, 60 * 64), items[x - 2].y);
    try testing.expectEqual(@as(i32, 40 * 64), items[x - 2].height);
    try testing.expectEqual(paint.Kind.fixed, items[x - 1].kind);
    try testing.expectEqual(paint.Kind.unshift, items[x + 1].kind);
    try testing.expectEqual(paint.Kind.unclip, items[x + 2].kind);
    try testing.expectEqual(@as(i32, 0), items[x].y);
    try testing.expectEqual(@as(i32, 300 * 64), items[x].height);
    // The viewport's shift is where the viewport is scrolled to, also in
    // a box that scrolls.
    _ = try laid.page.scrollNode(s, 0, 30 * 64);
    var shifts = paint.Shifts{ .viewport = .{ 0, 100 * 64, 400 * 64, 300 * 64 } };
    try testing.expect(shifts.take(&items[l - 1]));
    try testing.expectEqual(@as(i32, -30 * 64), shifts.y);
    try testing.expect(shifts.take(&items[x - 1]));
    try testing.expectEqual(@as(i32, 100 * 64), shifts.y);
    try testing.expect(shifts.take(&items[x + 1]));
    try testing.expectEqual(@as(i32, -30 * 64), shifts.y);
}

/// The host's paths for the tests: lines of absolute `M`, `L`, `H`, `V`
/// and `Z` alone, measured as `seam.measureWith` measures them.
const HostPaths = struct {
    var context: u8 = 0;

    fn paths() seam.Paths {
        return .{ .context = @ptrCast(&context), .vtable = &.{ .measure = measure } };
    }

    fn measure(_: *anyopaque, text: []const u8, distance: f32, share: bool, closed: bool) ?seam.Paths.Place {
        var points: [16][2]f32 = undefined;
        var n: usize = 0;
        var words = mem.tokenizeAny(u8, text, " ,");
        var verb: u8 = 'M';
        var at = [2]f32{ 0, 0 };
        while (words.next()) |word| {
            if (std.ascii.isAlphabetic(word[0])) {
                verb = word[0];
                if (verb == 'Z' or verb == 'z') {
                    points[n] = points[0];
                    n += 1;
                }
                continue;
            }
            const v = std.fmt.parseFloat(f32, word) catch return null;
            switch (verb) {
                'H' => at[0] = v,
                'V' => at[1] = v,
                else => {
                    at[0] = v;
                    at[1] = std.fmt.parseFloat(f32, words.next() orelse return null) catch return null;
                },
            }
            points[n] = at;
            n += 1;
        }
        if (n == 0) return null;
        var length: f32 = 0;
        for (1..n) |i| length += std.math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]);
        var along = if (share) distance * length else distance;
        along = if (closed and length > 0) @mod(along, length) else std.math.clamp(along, 0, length);
        for (1..n) |i| {
            const a = points[i - 1];
            const b = points[i];
            const span = std.math.hypot(b[0] - a[0], b[1] - a[1]);
            if (span == 0) continue;
            if (along <= span) {
                const t = along / span;
                return .{ .x = a[0] + (b[0] - a[0]) * t, .y = a[1] + (b[1] - a[1]) * t, .angle = std.math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / std.math.pi, .length = length };
            }
            along -= span;
        }
        return .{ .x = points[n - 1][0], .y = points[n - 1][1], .length = length };
    }
};

/// The matrix of the group the box of `node` is drawn in.
fn groupMatrix(laid: *Laid, node: *const Node) ?vector.Matrix {
    for (laid.page.display.items()) |item| {
        if (item.kind != .group or item.box.node != node) continue;
        return laid.page.fx.effects.items()[item.effect].group.matrix;
    }
    return null;
}

fn expectMatrix(got: ?vector.Matrix, expected: [6]f32) !void {
    const m = got orelse return error.TestExpectedEqual;
    const values = [6]f32{ m.a, m.b, m.c, m.d, m.e, m.f };
    for (values, expected) |v, e| {
        if (@abs(v - e) > 0.01) {
            std.debug.print("matrix {any}, expected {any}\n", .{ values, expected });
            return error.TestExpectedEqual;
        }
    }
}

test "text stroked: a stroke item beside its text, after it or under it as paint-order says, in its colour and width; its shadow stroked too" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><body style="margin: 0; color: #000">
        \\<p style="-webkit-text-stroke: 2px #0000ff">a</p>
        \\<p style="-webkit-text-stroke: 1.5px; paint-order: stroke fill; -webkit-text-fill-color: #00ff00">b</p>
        \\<p style="-webkit-text-stroke: 1px #ff0000; text-shadow: 1px 1px #808080">c</p>
        \\<p>d</p>
    , 400, 300);
    defer laid.deinit();
    var kinds: [16]paint.Kind = undefined;
    var items: [16]paint.Item = undefined;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .text and item.kind != .stroke) continue;
        if (n == kinds.len) break;
        kinds[n] = item.kind;
        items[n] = item;
        n += 1;
    }
    // a: its text, then its stroke 2 pixels wide in blue.
    // b: its stroke first, in the text's colour - not the fill's -, then
    // its text in the fill's colour.
    // c: its shadow and the shadow's stroke, then its text and stroke.
    // d: its text alone.
    try testing.expectEqualSlices(paint.Kind, &.{ .text, .stroke, .stroke, .text, .text, .stroke, .text, .stroke, .text }, kinds[0..n]);
    try testing.expectEqual(@as(u32, 0xFF0000FF), items[1].colour);
    try testing.expectEqual(@as(i32, 2 * seam.unit), items[1].stroke);
    try testing.expectEqualStrings("a", items[1].text);
    try testing.expectEqual(items[0].baseline, items[1].baseline);
    try testing.expectEqual(@as(u32, 0xFF000000), items[2].colour);
    try testing.expectEqual(@as(i32, 96), items[2].stroke);
    try testing.expectEqual(@as(u32, 0xFF00FF00), items[3].colour);
    try testing.expectEqual(@as(u32, 0xFF808080), items[4].colour);
    try testing.expectEqual(@as(u32, 0xFF808080), items[5].colour);
    try testing.expectEqual(items[4].baseline, items[5].baseline);
    try testing.expectEqual(@as(u32, 0xFFFF0000), items[7].colour);
}

test "boxes moved along offset paths: a ray from where they are, a path from their corner, a circle on the containing block's box, turned as it goes" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div div { width: 20px; height: 20px; transform-origin: 0 0 }</style>
        \\<div style="position: relative; width: 200px; height: 100px">
        \\<div id=r style="position: absolute; left: 100px; top: 50px; offset-path: ray(90deg); offset-distance: 30px; offset-position: auto"></div>
        \\<div id=p style="position: absolute; left: 10px; top: 10px; offset-path: path('M 0 0 H 100 V 100'); offset-distance: 150px"></div>
        \\<div id=c style="position: absolute; offset-path: circle(50px at 100px 50px); offset-distance: 25%; offset-rotate: 0deg"></div>
        \\<div id=x style="position: absolute; offset-path: inset(0 round 50%); offset-distance: 12.5%; offset-anchor: 0 0"></div>
        \\</div>
    , 400, 300);
    defer laid.deinit();
    const doc = laid.doc.public.node;
    // Right along the ray, 30 pixels, not turned: it goes across.
    try expectMatrix(groupMatrix(&laid, tree.findId(doc, "r").?), .{ 1, 0, 0, 1, 30, 0 });
    // 150 pixels along the path: down its second line, turned to go down.
    try expectMatrix(groupMatrix(&laid, tree.findId(doc, "p").?), .{ 0, 1, -1, 0, 100, 50 });
    // A quarter round the circle from its right: at its bottom, not
    // turned as offset-rotate says.
    try expectMatrix(groupMatrix(&laid, tree.findId(doc, "c").?), .{ 1, 0, 0, 1, 100, 100 });
    // An eighth round a rectangle 200 by 100 with corners of 100 by 50:
    // round the top right corner, going down at 45 degrees there in its
    // ellipse's own measure.
    const x = groupMatrix(&laid, tree.findId(doc, "x").?).?;
    try testing.expect(x.e > 100 and x.e < 200 and x.f > 0 and x.f < 50);
}

test "flex rows: items grown and shrunk by their factors, wrapped onto lines, put along by justify-content and across by align-items" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div div { height: 20px }</style>
        \\<div style="display: flex; width: 300px">
        \\<div id=a style="flex: 1 1 50px"></div><div id=b style="flex: 2 1 50px"></div><div id=c style="width: 50px; flex: none"></div>
        \\</div>
        \\<div style="display: flex; width: 100px">
        \\<div id=d style="flex: 0 1 100px"></div><div id=e style="flex: 0 3 100px"></div>
        \\</div>
        \\<div style="display: flex; flex-wrap: wrap; width: 100px; justify-content: space-between; align-items: flex-end">
        \\<div id=f style="width: 40px; height: 10px"></div><div id=g style="width: 40px; height: 30px"></div><div id=h style="width: 40px"></div>
        \\</div>
    , 400, 300);
    defer laid.deinit();
    // 150 left over: a third to a, two thirds to b.
    try expectRect(&laid, "a", .{ 0, 0, 100, 20 });
    try expectRect(&laid, "b", .{ 100, 0, 150, 20 });
    try expectRect(&laid, "c", .{ 250, 0, 50, 20 });
    // 100 too much: taken back by the shrink factors times the bases.
    try expectRect(&laid, "d", .{ 0, 20, 75, 20 });
    try expectRect(&laid, "e", .{ 75, 20, 25, 20 });
    // Two lines: f and g apart at the ends of the first, at its bottom;
    // h alone on the second.
    try expectRect(&laid, "f", .{ 0, 60, 40, 10 });
    try expectRect(&laid, "g", .{ 60, 40, 40, 30 });
    try expectRect(&laid, "h", .{ 0, 70, 40, 20 });
}

test "flex columns: items in their order, one flexed to fill the height, centred across; an auto margin takes the room left" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div style="display: flex; flex-direction: column; width: 200px; height: 100px; align-items: center">
        \\<div id=p style="width: 50px; height: 20px; order: 2"></div><div id=q style="width: 80px; flex: 1 1 30px; order: 1"></div>
        \\</div>
        \\<div style="display: flex; flex-direction: column; width: 100px; height: 100px">
        \\<div id=r style="width: 30px; height: 20px; margin-top: auto; margin-left: auto"></div>
        \\</div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "q", .{ 60, 0, 80, 80 });
    try expectRect(&laid, "p", .{ 75, 80, 50, 20 });
    try expectRect(&laid, "r", .{ 70, 180, 30, 20 });
}

test "aspect-ratio on boxes that are no pictures: a height of the width, a width of the height, no lower than the content, a max-height carried over to the width, a flex item's width of its stretched height" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=w style="width: 100px; aspect-ratio: 2 / 1"></div>
        \\<div id=grow style="width: 100px; aspect-ratio: 4 / 1"><div style="height: 60px"></div></div>
        \\<div id=most style="aspect-ratio: 1 / 1; max-height: 30px"></div>
        \\<div style="display: flex; height: 50px"><div id=item style="aspect-ratio: 2 / 1"></div></div>
        \\<div id=h style="position: absolute; top: 200px; left: 0; height: 40px; aspect-ratio: 3 / 2"></div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "w", .{ 0, 0, 100, 50 });
    try expectRect(&laid, "grow", .{ 0, 50, 100, 60 });
    try expectRect(&laid, "most", .{ 0, 110, 30, 30 });
    try expectRect(&laid, "item", .{ 0, 140, 100, 50 });
    try expectRect(&laid, "h", .{ 0, 200, 60, 40 });
}

test "grids: tracks fixed and in shares with gaps, items placed by lines, by areas and in turn, aligned in their areas; auto-fill, an abspos box in its area, a grid as wide as its tracks" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div style="display: grid; width: 310px; grid-template-columns: 100px 1fr 2fr; grid-template-rows: 20px auto; gap: 10px 30px">
        \\<div id=a></div><div id=b></div><div id=c style="height: 15px"></div>
        \\<div id=d style="grid-column: 1 / 3; height: 40px"></div><div id=e style="grid-area: 2 / 3"></div>
        \\</div>
        \\<div style="display: grid; grid-template-areas: 'head head' 'side main'; grid-template-columns: 50px 150px; grid-template-rows: 30px 60px">
        \\<div id=m style="grid-area: main; width: 40px; height: 20px; justify-self: center; align-self: end"></div>
        \\<div id=h style="grid-area: head"></div><div id=s style="grid-area: side"></div>
        \\</div>
        \\<div style="display: grid; width: 230px; grid-template-columns: repeat(auto-fill, 50px); grid-auto-rows: 10px; position: relative">
        \\<div></div><div></div><div></div><div id=f4></div><div id=f5></div>
        \\<div id=ab style="position: absolute; grid-column: 2 / 4; grid-row: 1 / 2; top: 0; bottom: 0; left: 0; right: 0"></div>
        \\</div>
        \\<div id=ig style="position: absolute; top: 200px; left: 0; display: grid; grid-template-columns: auto 30px"><div style="width: 70px; height: 10px"></div></div>
    , 400, 300);
    defer laid.deinit();
    // 250 left after the fixed track and the gaps: a third and two.
    try expectRect(&laid, "a", .{ 0, 0, 100, 20 });
    try expectRect(&laid, "b", .{ 130, 0, 50, 20 });
    try expectRect(&laid, "c", .{ 210, 0, 100, 15 });
    try expectRect(&laid, "d", .{ 0, 30, 180, 40 });
    try expectRect(&laid, "e", .{ 210, 30, 100, 40 });
    try expectRect(&laid, "h", .{ 0, 70, 200, 30 });
    try expectRect(&laid, "s", .{ 0, 100, 50, 60 });
    try expectRect(&laid, "m", .{ 105, 140, 40, 20 });
    // Four columns fit; the fifth item on a row of its own.
    try expectRect(&laid, "f4", .{ 150, 160, 50, 10 });
    try expectRect(&laid, "f5", .{ 0, 170, 50, 10 });
    // An abspos box in the area its lines make (an `auto` one would be
    // the padding edge).
    try expectRect(&laid, "ab", .{ 50, 160, 100, 10 });
    try expectRect(&laid, "ig", .{ 0, 200, 100, 10 });
}

test "subgrids: columns sized by a subgrid's items with its padding and its gaps' difference, a line named in it, rows taken from the grid" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div style="display: grid; grid-template-columns: auto 100px auto; column-gap: 10px; justify-content: start">
        \\<div id=sg style="display: grid; grid-column: 1 / 4; grid-template-columns: subgrid [x] [] [y]; column-gap: 20px; padding-left: 5px">
        \\<div id=s1 style="width: 40px; height: 10px"></div><div id=s2 style="grid-column: y; width: 60px; height: 10px"></div>
        \\</div>
        \\<div id=p style="grid-column: 3; height: 5px"></div>
        \\</div>
        \\<div style="display: grid; grid-template-columns: 50px 50px">
        \\<div id=q style="grid-area: 2 / 1; height: 20px"></div>
        \\<div id=rg style="display: grid; grid-area: 1 / 2 / 3; grid-template-rows: subgrid; padding-top: 7px">
        \\<div id=r1 style="height: 15px"></div><div id=r2 style="height: 30px"></div>
        \\</div>
        \\</div>
    , 400, 300);
    defer laid.deinit();
    // 40 and its padding and half the gaps' difference; 60 and that half.
    try expectRect(&laid, "sg", .{ 0, 0, 235, 10 });
    try expectRect(&laid, "s1", .{ 5, 0, 40, 10 });
    try expectRect(&laid, "s2", .{ 175, 0, 60, 10 });
    try expectRect(&laid, "p", .{ 170, 10, 65, 5 });
    // The rows as high as the subgrid's items and its padding make them.
    try expectRect(&laid, "rg", .{ 50, 15, 50, 52 });
    try expectRect(&laid, "r1", .{ 50, 22, 50, 15 });
    try expectRect(&laid, "r2", .{ 50, 37, 50, 30 });
    try expectRect(&laid, "q", .{ 0, 37, 50, 20 });
}

test "fields: a checkbox, a range and a meter at their natural sizes, a line of text as wide as its size, a text field of lines as high as its rows, a closed details' content not laid out" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input, textarea, meter { margin: 0; vertical-align: top }</style>
        \\<div style="height: 20px"><input id=c type=checkbox><input id=r type=range><meter id=m value=0.5></meter></div>
        \\<div style="height: 20px"><input id=t size=10 style="font: 10px/1 monospace; padding: 0; border: 2px solid"></div>
        \\<div style="height: 40px"><textarea id=a rows=3 cols=4 style="font: 10px/1 monospace; padding: 0; border: 0; overflow: hidden"></textarea></div>
        \\<details><summary>s</summary><div id=hidden style="height: 50px">x</div></details>
        \\<details open><summary>s</summary><div id=shown style="height: 50px"></div></details>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "c", .{ 0, 0, 13, 13 });
    try expectRect(&laid, "r", .{ 13, 0, 129, 16 });
    // 5em by 1em of the page's 16 pixels.
    try expectRect(&laid, "m", .{ 142, 0, 80, 16 });
    // Ten of its font's '0' - five pixels in the tests' font -, its
    // border at both sides.
    try expectRect(&laid, "t", .{ 0, 20, 54, 14 });
    // Four characters and the room of a bar, 15 pixels; three lines.
    try expectRect(&laid, "a", .{ 0, 40, 35, 30 });
    // The closed details as high as its summary's line, 16 pixels; the
    // open one's content below its summary.
    try expectRect(&laid, "shown", .{ 0, 112, 400, 50 });
}

const forms_mod = @import("../page/forms.zig");
const html_api = @import("sdk").html;

fn byId(laid: *Laid, id: []const u8) *const Node {
    return tree.findId(laid.doc.public.node, id).?;
}

/// A press in the middle of the element `id`.
fn pressOn(laid: *Laid, id: []const u8) !u32 {
    const node = byId(laid, id);
    const r = laid.page.nodeBox(node).?;
    return laid.page.activate(node, r.x + @divTrunc(r.width, 2), r.y + @divTrunc(r.height, 2));
}

fn typeText(laid: *Laid, text: []const u8) !void {
    const view = try std.unicode.Utf8View.init(text);
    var it = view.iterator();
    while (it.nextCodepoint()) |c| _ = try laid.page.key(c);
}

fn expectValue(laid: *Laid, id: []const u8, expected: []const u8) !void {
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try testing.expect(try laid.page.fieldValue(byId(laid, id), &out));
    try testing.expectEqualStrings(expected, out.items());
}

fn pendingText(list: *const memory_mod.List(u8)) []const u8 {
    const all = list.items();
    return if (all.len > 0 and all[all.len - 1] == 0) all[0 .. all.len - 1] else all;
}

test "forms used: a checkbox ticked by a press and by its label, :checked matching it, a radio button's group, a details opened by its summary" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { margin: 0 } #mark { height: 0 } #c:checked ~ #mark { height: 30px }</style>
        \\<input id=c type=checkbox><label id=l for=c>tick</label><div id=mark></div>
        \\<input id=r1 type=radio name=g checked><input id=r2 type=radio name=g>
        \\<details id=d><summary id=s>s</summary><div id=inside style="height: 50px"></div></details>
    , 400, 300);
    defer laid.deinit();
    const forms = &laid.page.forms;
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "c"));
    try testing.expect(forms_mod.checked(forms, byId(&laid, "c")));
    try testing.expectEqual(byId(&laid, "c"), laid.page.user.focus.?);
    try expectRect(&laid, "mark", .{ 0, 16, 400, 30 });
    // Its label unticks it.
    _ = try pressOn(&laid, "l");
    try testing.expect(!forms_mod.checked(forms, byId(&laid, "c")));
    try expectRect(&laid, "mark", .{ 0, 16, 400, 0 });
    // The second radio button chosen, the first no longer; pressed again,
    // nothing.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "r2"));
    try testing.expect(forms_mod.checked(forms, byId(&laid, "r2")));
    try testing.expect(!forms_mod.checked(forms, byId(&laid, "r1")));
    try testing.expectEqual(html_api.HTMLACT_NONE, try pressOn(&laid, "r2"));
    // An arrow goes round the group and chooses as it goes.
    _ = try laid.page.key(html_api.HTMLKEY_DOWN);
    try testing.expect(forms_mod.checked(forms, byId(&laid, "r1")));
    try testing.expectEqual(byId(&laid, "r1"), laid.page.user.focus.?);
    // The details opened: its content laid out.
    try testing.expect(laid.page.nodeBox(byId(&laid, "inside")) == null);
    _ = try pressOn(&laid, "s");
    try testing.expect(tree.attribute(byId(&laid, "d"), "open") != null);
    try testing.expect(laid.page.nodeBox(byId(&laid, "inside")) != null);
    // And closed by a key on its summary, which has the focus.
    _ = try laid.page.key(' ');
    try testing.expect(tree.attribute(byId(&laid, "d"), "open") == null);
}

test "forms used: text typed into a field - all of it marked as Tab comes to it -, the caret moved, Backspace, maxlength; Enter sends its form as a GET" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><form id=f action="/find#top"><input id=q name=q maxlength=5 value="ab"><input name=h type=hidden value="x y"></form>
    , 400, 300);
    defer laid.deinit();
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.key(html_api.HTMLKEY_TAB));
    try typeText(&laid, "cdef");
    try expectValue(&laid, "q", "cdef");
    _ = try laid.page.key(html_api.HTMLKEY_LEFT);
    _ = try laid.page.key(html_api.HTMLKEY_BACKSPACE);
    try expectValue(&laid, "q", "cdf");
    // Two more characters, and no more.
    try typeText(&laid, "xyz");
    try expectValue(&laid, "q", "cdxyf");
    // Marked to its start and taken out.
    _ = try laid.page.key(html_api.HTMLKEY_HOME | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_DELETE);
    try expectValue(&laid, "q", "f");
    try typeText(&laid, "ü ");
    try testing.expectEqual(html_api.HTMLACT_SUBMIT, try laid.page.key(html_api.HTMLKEY_ENTER));
    const p = &laid.page.pending;
    try testing.expect(!p.post);
    try testing.expectEqualStrings("/find?q=%C3%BC+f&h=x+y#top", pendingText(&p.address));
    try testing.expectEqual(byId(&laid, "f"), p.node.?);
}

test "forms used: a form not sent while a field is not valid; sent as POST, urlencoded, text/plain and multipart; a file field asking for files" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>#n:user-invalid + #bad { height: 10px } #bad { height: 0 }</style>
        \\<form method=post action=/go><input id=n name=n required><div id=bad></div><textarea name=t>a
        \\b</textarea><select name=s><option>one<option selected value=2>two</select>
        \\<input type=checkbox name=c checked><input type=checkbox name=off><button id=b name=go value=1>Go</button><button type=reset id=r>R</button></form>
        \\<form method=post enctype=text/plain><input name=a value="1 2"><button id=pb>p</button></form>
        \\<form method=post enctype=multipart/form-data><input name=a value=v><input type=file name=f id=file><button id=mb>m</button></form>
    , 400, 300);
    defer laid.deinit();
    const p = &laid.page.pending;
    // The empty required field stops it: it has the focus and is shown
    // as not valid.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "b"));
    try testing.expectEqual(html_api.HTMLACT_NONE, p.action);
    try testing.expectEqual(byId(&laid, "n"), laid.page.user.focus.?);
    try testing.expectEqual(@as(i32, 10), (try laid.rectOf("bad"))[3]);
    try testing.expect(try laid.page.setFieldValue(byId(&laid, "n"), "x y&z"));
    try testing.expectEqual(@as(i32, 0), (try laid.rectOf("bad"))[3]);
    try testing.expectEqual(html_api.HTMLACT_SUBMIT, try pressOn(&laid, "b"));
    try testing.expect(p.post);
    try testing.expectEqualStrings("/go", pendingText(&p.address));
    try testing.expectEqualStrings("application/x-www-form-urlencoded", pendingText(&p.content_type));
    try testing.expectEqualStrings("n=x+y%26z&t=a%0D%0Ab&s=2&c=on&go=1", p.body.items());
    // Reset: the field empty again.
    _ = try pressOn(&laid, "r");
    try expectValue(&laid, "n", "");
    try testing.expectEqual(html_api.HTMLACT_SUBMIT, try pressOn(&laid, "pb"));
    try testing.expectEqualStrings("text/plain;charset=UTF-8", pendingText(&p.content_type));
    try testing.expectEqualStrings("a=1 2\r\n", p.body.items());
    // A file field pressed asks for files; given one, it is sent by its
    // name, with nothing to read it empty.
    try testing.expectEqual(html_api.HTMLACT_FILE, try pressOn(&laid, "file"));
    try testing.expectEqual(byId(&laid, "file"), p.node.?);
    try testing.expect(try laid.page.setFieldValue(byId(&laid, "file"), "Work:notes.txt"));
    try expectValue(&laid, "file", "Work:notes.txt");
    try testing.expectEqual(html_api.HTMLACT_SUBMIT, try pressOn(&laid, "mb"));
    const ct = pendingText(&p.content_type);
    try testing.expect(mem.startsWith(u8, ct, "multipart/form-data; boundary="));
    const boundary = ct["multipart/form-data; boundary=".len..];
    const body = p.body.items();
    try testing.expect(mem.indexOf(u8, body, "Content-Disposition: form-data; name=\"a\"\r\n\r\nv\r\n") != null);
    try testing.expect(mem.indexOf(u8, body, "Content-Disposition: form-data; name=\"f\"; filename=\"notes.txt\"\r\nContent-Type: application/octet-stream\r\n\r\n\r\n") != null);
    try testing.expect(mem.endsWith(u8, body, "--\r\n"));
    try testing.expect(mem.indexOf(u8, body, boundary) != null);
}

test "forms used: Tab through the page's order - tabindex first, none for one disabled -, Shift-Tab back, a link followed by Enter, a range moved" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><a id=a href="next.html">a</a><input id=i1><input id=i2 tabindex=1><div id=t tabindex=0>t</div><input id=dis disabled><div tabindex=-1>no</div>
        \\<input id=rg type=range min=0 max=10 value=5 style="margin: 0">
    , 400, 300);
    defer laid.deinit();
    const order = [_][]const u8{ "i2", "a", "i1", "t", "rg", "i2" };
    for (order) |id| {
        _ = try laid.page.key(html_api.HTMLKEY_TAB);
        try testing.expectEqual(byId(&laid, id), laid.page.user.focus.?);
    }
    _ = try laid.page.key(html_api.HTMLKEY_TAB | html_api.HTMLKEYF_SHIFT);
    try testing.expectEqual(byId(&laid, "rg"), laid.page.user.focus.?);
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    try expectValue(&laid, "rg", "6");
    // A press at its left end: its least.
    const r = laid.page.nodeBox(byId(&laid, "rg")).?;
    _ = try laid.page.activate(byId(&laid, "rg"), r.x, r.y + 1);
    try expectValue(&laid, "rg", "0");
    _ = try laid.page.key(html_api.HTMLKEY_LEFT);
    try expectValue(&laid, "rg", "0");
    _ = try laid.page.key(html_api.HTMLKEY_TAB | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_TAB | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_TAB | html_api.HTMLKEYF_SHIFT);
    try testing.expectEqual(byId(&laid, "a"), laid.page.user.focus.?);
    try testing.expectEqual(html_api.HTMLACT_LINK, try laid.page.key(html_api.HTMLKEY_ENTER));
    try testing.expectEqualStrings("next.html", pendingText(&laid.page.pending.address));
    // Pressed, the same.
    try testing.expectEqual(html_api.HTMLACT_LINK, try pressOn(&laid, "a"));
    // Nothing to press: the focus taken away.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.activate(null, 0, 0));
    try testing.expect(laid.page.user.focus == null);
}

test "forms used: the focus shown (1.42) as Blink shows it - after Tab and after any key, in a field typed into after a press too, not on a button pressed, the program's as the last key or press left it -, drawn as its ring: two pixels of #101010 across the edge, white out from them, a pixel further in round a border, its corners 3 pixels or the box's grown" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 60px; height: 30px; margin: 10px }</style>
        \\<div id=d tabindex=0></div><button id=b>b</button><input id=i><div id=e tabindex=0 style="border: 4px solid blue"></div>
        \\<div id=r tabindex=0 style="border-radius: 10px"></div><div id=n tabindex=0 style="outline: none"></div>
    , 400, 400);
    defer laid.deinit();
    const page = laid.page;
    const Ring = struct { x: i32, y: i32, width: i32, radius: f32 };
    const ringOf = struct {
        fn of(l: *Laid, id: []const u8, colour: u32) ?Ring {
            const effects = l.page.fx.effects.items();
            for (l.page.display.items()) |item| {
                if (item.kind != .effect or item.box.node != byId(l, id)) continue;
                switch (effects[item.effect]) {
                    .round => |r| if (r.colours[0] == colour) return .{ .x = item.x, .y = item.y, .width = item.width, .radius = r.outer.radii[0][0] },
                    else => {},
                }
            }
            return null;
        }
    }.of;
    // Tab: shown, round the box - its dark band a pixel out from it and a
    // pixel in, the white one a pixel further out -, corners of 3 pixels.
    _ = try page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual(byId(&laid, "d"), page.user.focus.?);
    try testing.expect(page.user.focus_visible);
    const d = page.nodeBox(byId(&laid, "d")).?;
    const dark = ringOf(&laid, "d", 0xFF101010).?;
    try testing.expectEqual(px(d.x) - 1, px(dark.x));
    try testing.expectEqual(px(d.y) - 1, px(dark.y));
    try testing.expectEqual(@as(i32, 62), px(dark.width));
    try testing.expectEqual(@as(f32, 4), dark.radius);
    const white = ringOf(&laid, "d", 0xFFFFFFFF).?;
    try testing.expectEqual(px(d.x) - 2, px(white.x));
    try testing.expectEqual(@as(i32, 64), px(white.width));
    // A press on the button: its focus not shown; a key then shows it.
    _ = try pressOn(&laid, "b");
    try testing.expectEqual(byId(&laid, "b"), page.user.focus.?);
    try testing.expect(!page.user.focus_visible);
    try testing.expect(ringOf(&laid, "b", 0xFF101010) == null);
    _ = try page.key(html_api.HTMLKEY_RIGHT);
    try testing.expect(page.user.focus_visible);
    try testing.expect(ringOf(&laid, "b", 0xFF101010) != null);
    // A press on a line of text: shown.
    _ = try pressOn(&laid, "i");
    try testing.expect(page.user.focus_visible);
    // The program's, after that press: not shown; after a key: shown.
    _ = try page.setState(byId(&laid, "e"), html_api.HTMLSTATE_FOCUS, html_api.HTMLSTATE_FOCUS);
    try testing.expectEqual(byId(&laid, "e"), page.user.focus.?);
    try testing.expect(!page.user.focus_visible);
    _ = try page.key(html_api.HTMLKEY_RIGHT);
    try testing.expect(page.user.focus_visible);
    // Round a border: a pixel in, the dark band's outer edge the border
    // box's.
    const e = page.nodeBox(byId(&laid, "e")).?;
    const inside = ringOf(&laid, "e", 0xFF101010).?;
    try testing.expectEqual(px(e.x), px(inside.x));
    try testing.expectEqual(px(e.width), px(inside.width));
    // Rounded: the box's radius and a pixel.
    _ = try page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual(byId(&laid, "r"), page.user.focus.?);
    try testing.expectEqual(@as(f32, 11), ringOf(&laid, "r", 0xFF101010).?.radius);
    // outline: none - no ring.
    _ = try page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual(byId(&laid, "n"), page.user.focus.?);
    try testing.expect(ringOf(&laid, "n", 0xFF101010) == null);
}

test "forms used: a resizer (1.43) drawn as Blink draws its own - two lines across its padding box's corner from 3 pixels in, black at 60% with white under them -, bottom left right to left, a textarea's, between two bars, beside one bar alone that it shortens (1.44), over a layer in it; none for resize: none" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { position: absolute; width: 100px; height: 60px; overflow: hidden; resize: both }</style>
        \\<div id=a style="left: 20px; top: 20px"></div>
        \\<div id=b style="left: 160px; top: 20px; border: 5px solid blue"></div>
        \\<div id=r style="left: 300px; top: 20px; direction: rtl"></div>
        \\<div id=n style="left: 440px; top: 20px; resize: none"></div>
        \\<div id=v style="left: 20px; top: 120px; overflow: auto"><p style="height: 200px; margin: 0"></p></div>
        \\<div id=w style="left: 160px; top: 120px; overflow: scroll"></div>
        \\<textarea id=t style="position: absolute; left: 300px; top: 120px"></textarea>
        \\<div id=o style="left: 440px; top: 120px; overflow: auto"><div id=oc style="position: static; width: 100%; height: 100%; background: yellow; will-change: transform"></div></div>
    , 600, 300);
    defer laid.deinit();
    const dark: u32 = 0x99000000;
    const light: u32 = 0x99FFFFFF;
    const Grip = struct {
        fn count(l: *Laid, id: []const u8, colour: u32) usize {
            var n: usize = 0;
            for (l.page.display.items()) |item| {
                if (item.kind == .rect and item.box.node == byId(l, id) and item.colour == colour and px(item.width) == 1 and px(item.height) == 1) n += 1;
            }
            return n;
        }
        fn has(l: *Laid, id: []const u8, colour: u32, x: i32, y: i32) bool {
            for (l.page.display.items()) |item| {
                if (item.kind == .rect and item.box.node == byId(l, id) and item.colour == colour and px(item.x) == x and px(item.y) == y) return true;
            }
            return false;
        }
        /// Both lines of both colours, from the corner (`x`, `y`) -
        /// the padding box's bottom right, its bottom left for `left`.
        fn expect(l: *Laid, id: []const u8, x: i32, y: i32, left: bool) !void {
            try testing.expectEqual(@as(usize, 10), count(l, id, dark));
            try testing.expectEqual(@as(usize, 8), count(l, id, light));
            const Line = struct { up: i32, length: i32, colour: u32 };
            for ([_]Line{ .{ .up = 9, .length = 7, .colour = dark }, .{ .up = 5, .length = 3, .colour = dark }, .{ .up = 8, .length = 6, .colour = light }, .{ .up = 4, .length = 2, .colour = light } }) |line| {
                var i: i32 = 0;
                while (i < line.length) : (i += 1) {
                    const at = if (left) x + 2 + i else x - 3 - i;
                    try testing.expect(has(l, id, line.colour, at, y - line.up + i));
                }
            }
        }
    };
    try Grip.expect(&laid, "a", 120, 80, false);
    // Within its border.
    try Grip.expect(&laid, "b", 265, 85, false);
    // Right to left: at its bottom left, its lines turned.
    try Grip.expect(&laid, "r", 300, 80, true);
    // In the corner between two bars, of the padding box.
    try Grip.expect(&laid, "w", 260, 180, false);
    // A textarea's, of the system's sheet.
    const t = laid.page.nodeBox(byId(&laid, "t")).?;
    try Grip.expect(&laid, "t", px(t.x + t.width) - 1, px(t.y + t.height) - 1, false);
    // None: no resize.
    try testing.expectEqual(@as(usize, 0), Grip.count(&laid, "n", dark));
    // Beside one bar alone (1.44): in the corner it is shortened by, as
    // thick as the bar.
    try Grip.expect(&laid, "v", 120, 180, false);
    for (laid.page.display.items()) |item| {
        if (item.kind == .thumb and item.box.node == byId(&laid, "v")) try testing.expectEqual(@as(i32, 45), px(item.height));
    }
    const vs = laid.page.nodeScroll(byId(&laid, "v")).?;
    // Its track between its arrows (1.49).
    try testing.expectEqual(@as(i32, 45 - 2 * 18), px(vs.track_v));
    try testing.expectEqual(@as(i32, 18), px(vs.track_v_at));
    try testing.expectEqual(@as(i32, 60), px(vs.view_height));
    // Over a layer in it - a box with will-change: transform -, painted
    // after it, as Blink reorders it (wpt css-ui/resize-child-will-change-transform).
    try Grip.expect(&laid, "o", 540, 180, false);
    var yellow: ?usize = null;
    var grip: ?usize = null;
    for (laid.page.display.items(), 0..) |item, i| {
        if (item.kind == .rect and item.box.node == byId(&laid, "oc") and item.colour == 0xFFFFFF00) yellow = i;
        if (item.kind == .rect and item.box.node == byId(&laid, "o") and item.colour == dark and grip == null) grip = i;
    }
    try testing.expect(yellow.? < grip.?);
}

test "forms used: a button's and a colour's frame (1.47) as Chrome's theme's PaintButton draws it at whole pixels - its line along its edges, its ground within, its corners as Chrome covers them -, a list's as its sheet's border 2 pixels round, a button less than 5 pixels a ground alone" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } button, input, select { position: absolute; top: 10px; margin: 0; padding: 0 }</style>
        \\<button id=b style="left: 10px; width: 40px; height: 20px"></button><input id=c type=color style="left: 60px; width: 40px; height: 20px"><select id=l size=2 style="left: 110px; width: 40px; height: 40px"></select><button id=t style="left: 160px; width: 4px; height: 20px"></button>
    , 400, 300);
    defer laid.deinit();
    const Seen = struct { top: bool = false, line: bool = false, corner: bool = false, under: bool = false, rounds: usize = 0, rects: usize = 0 };
    var seen: [4]Seen = @splat(.{});
    for (laid.page.display.items()) |item| {
        if (item.kind != .rect and item.kind != .effect) continue;
        for ([_][]const u8{ "b", "c", "l", "t" }, 0..) |id, n| {
            if (item.box.node != byId(&laid, id)) continue;
            // No rounded fill (a colour's swatch is its own effect).
            if (item.kind == .effect and laid.page.fx.effects.items()[item.effect] == .round) seen[n].rounds += 1;
            if (item.kind != .rect) continue;
            seen[n].rects += 1;
            const b = laid.page.nodeBox(byId(&laid, id)).?;
            const at = [4]i32{ px(item.x) - px(b.x), px(item.y) - px(b.y), px(item.width), px(item.height) };
            // Its line along its top past three pixels of each corner.
            if (item.colour == 0xFF767676 and mem.eql(i32, &at, &.{ 3, 0, 34, 1 })) seen[n].top = true;
            if (item.colour == 0xFF767676) seen[n].line = true;
            // The pixel after its top left one: Chrome's share of the
            // line over its share of the ground.
            if (mem.eql(i32, &at, &.{ 1, 0, 1, 1 })) {
                if (n < 2 and item.colour == 0xAC767676) seen[n].corner = true;
                if (n < 2 and item.colour == 0x21EFEFEF) seen[n].under = true;
                if (n == 2 and item.colour == 0xD9767676) seen[n].corner = true;
                if (n == 2 and item.colour == 0x3EFFFFFF) seen[n].under = true;
            }
        }
    }
    for (seen[0..3]) |s| {
        try testing.expect(s.top and s.corner and s.under);
        try testing.expectEqual(@as(usize, 0), s.rounds);
    }
    // The narrow one: its ground, square, no line.
    try testing.expectEqual(@as(usize, 1), seen[3].rects);
    try testing.expect(!seen[3].line);
    try testing.expectEqual(@as(usize, 0), seen[3].rounds);
}

test "scroll bars (1.49) as Chrome draws its own: an arrow button at each end, 18 pixels long - 12 on a thin bar, 10 thick -, the thumb on the track between as long of it as what is seen of all, 17 at least, as far along as scrolled, found the bar across; pressed darker, a page's own colour until 1.8 to 1 apart" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div.s { overflow-y: scroll; overflow-x: hidden; width: 100px; height: 150px; float: left }</style>
        \\<div class=s id=v><div style="height: 600px"></div></div><div class=s id=m><div style="height: 450px"></div></div>
        \\<div class=s id=t style="scrollbar-width: thin"><div style="height: 600px"></div></div>
        \\<div class=s id=l style="height: 300px"><div style="height: 30000px"></div></div>
        \\<div class=s id=c style="scrollbar-color: #c00000 #ffff80"><div style="height: 600px"></div></div>
        \\<div class=s id=d style="color-scheme: dark"><div style="height: 600px"></div></div>
        \\<div class=s id=e><div style="height: 10px"></div></div>
        \\<div class=s id=r style="direction: rtl; overflow: scroll; width: 120px; height: 120px"><div style="width: 400px; height: 400px"></div></div>
    , 800, 400);
    defer laid.deinit();
    const page = laid.page;
    // 150 pixels of bar: arrows of 18, a track of 114, the thumb a
    // quarter of it, 28.5 rounded.
    var v = page.nodeScroll(byId(&laid, "v")).?;
    try testing.expectEqual(@as(i32, 85), px(v.view_width));
    try testing.expectEqual(@as(i32, 114), px(v.track_v));
    try testing.expectEqual(@as(i32, 18), px(v.track_v_at));
    try testing.expectEqual(@as(i32, 29), px(v.thumb_v));
    try testing.expectEqual(@as(i32, 18), px(v.thumb_v_at));
    try testing.expectEqual(@as(i32, 0), v.thumb_h);
    // Scrolled half way: 38 long, 38 along (Chrome: rows 257 to 294 of
    // its track from 219).
    _ = try page.scrollNode(byId(&laid, "m"), 0, 150 * 64);
    const m = page.nodeScroll(byId(&laid, "m")).?;
    try testing.expectEqual(@as(i32, 38), px(m.thumb_v));
    try testing.expectEqual(@as(i32, 18 + 38), px(m.thumb_v_at));
    // Thin: 10 thick, arrows of 12, a thumb of 31.5 rounded up.
    const t = page.nodeScroll(byId(&laid, "t")).?;
    try testing.expectEqual(@as(i32, 90), px(t.view_width));
    try testing.expectEqual(@as(i32, 12), px(t.track_v_at));
    try testing.expectEqual(@as(i32, 126), px(t.track_v));
    try testing.expectEqual(@as(i32, 32), px(t.thumb_v));
    // A long one's no shorter than 17; nothing to scroll, none.
    try testing.expectEqual(@as(i32, 17), px(page.nodeScroll(byId(&laid, "l")).?.thumb_v));
    try testing.expectEqual(@as(i32, 0), page.nodeScroll(byId(&laid, "e")).?.thumb_v);
    // Found: the arrows, the thumb the bar across, the track.
    try testing.expectEqual(html_api.HTMLHP_ARROW_UP, page.hit(u(92), u(17)).?.part);
    try testing.expectEqual(html_api.HTMLHP_THUMB_V, page.hit(u(85), u(30)).?.part);
    try testing.expectEqual(html_api.HTMLHP_THUMB_V, page.hit(u(99), u(46)).?.part);
    try testing.expectEqual(html_api.HTMLHP_TRACK_V, page.hit(u(92), u(47)).?.part);
    try testing.expectEqual(html_api.HTMLHP_ARROW_DOWN, page.hit(u(92), u(132)).?.part);
    // Drawn: the up arrow a triangle of rows 1, 3, 5, 7 and 9 pixels
    // from its 6th row, each about the bar's middle; the thumb 9 across
    // from 3 in, its ends smoothed as Chrome's.
    const Seen = struct {
        pixels: [150][15]u32 = @splat(@splat(0)),
        fn fill(seen: *@This(), x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
            var y = y0;
            while (y < y1) : (y += 1) {
                var x = x0;
                while (x < x1) : (x += 1) {
                    if (x >= 0 and x < 15 and y >= 0 and y < 150) seen.pixels[@intCast(y)][@intCast(x)] = colour;
                }
            }
        }
        fn of(laid_: *Laid, id_: []const u8) !*const paint.Item {
            for (laid_.page.display.items()) |*item| {
                if (item.kind == .thumb and item.box.node == byId(laid_, id_) and item.vertical) return item;
            }
            return error.TestUnexpectedResult;
        }
    };
    var seen = Seen{};
    const bar = try Seen.of(&laid, "v");
    paint.drawBar(bar, 0, 0, &seen, Seen.fill);
    const widths = [_]usize{ 1, 3, 5, 7, 9 };
    for (widths, 6..) |w, row| {
        var count: usize = 0;
        for (seen.pixels[row]) |c| count += @intFromBool(c == 0xFF8B8B8B);
        try testing.expectEqual(w, count);
        try testing.expectEqual(@as(u32, 0xFF8B8B8B), seen.pixels[row][7]);
    }
    try testing.expectEqual(@as(u32, 0), seen.pixels[5][7]);
    // The thumb: rows 18 to 46, its middle full from column 3 to 11.
    try testing.expectEqual(@as(u32, 0xFF8B8B8B), seen.pixels[30][3]);
    try testing.expectEqual(@as(u32, 0xFF8B8B8B), seen.pixels[30][11]);
    try testing.expectEqual(@as(u32, 0), seen.pixels[30][2]);
    try testing.expectEqual(@as(u32, 0xF88B8B8B), seen.pixels[18][7]);
    try testing.expectEqual(@as(u32, 0), seen.pixels[18][3]);
    try testing.expectEqual(@as(u32, 0), seen.pixels[47][7]);
    // Pressed: the thumb #636363, drawn again where the bar is; again
    // nothing; let go, as it was.
    const area = page.setBarState(byId(&laid, "v"), html_api.HTMLHP_THUMB_V, html_api.HTMLBS_PRESSED).?;
    try testing.expectEqual(@as(i32, 150), px(area.height));
    try testing.expectEqual(@as(i32, 15), px(area.width));
    try testing.expectEqual(@as(?page_mod.Rect, null), page.setBarState(byId(&laid, "v"), html_api.HTMLHP_THUMB_V, html_api.HTMLBS_PRESSED));
    seen = .{};
    paint.drawBar(bar, 0, 0, &seen, Seen.fill);
    try testing.expectEqual(@as(u32, 0xFF636363), seen.pixels[30][7]);
    try testing.expectEqual(@as(u32, 0xFF8B8B8B), seen.pixels[8][7]);
    // Under the pointer: drawn as by itself.
    try testing.expectEqual(@as(?page_mod.Rect, null), page.setBarState(byId(&laid, "v"), html_api.HTMLHP_ARROW_UP, html_api.HTMLBS_HOVER));
    try testing.expect(page.setBarState(byId(&laid, "v"), html_api.HTMLHP_CONTENT, html_api.HTMLBS_NONE) != null);
    // Pressed, a pressed arrow is 7 across: rows 7 to 10 of the down
    // arrow, 7 to 1.
    _ = page.setBarState(byId(&laid, "v"), html_api.HTMLHP_ARROW_DOWN, html_api.HTMLBS_PRESSED);
    seen = .{};
    paint.drawBar(bar, 0, 0, &seen, Seen.fill);
    var pressed_rows: usize = 0;
    for (seen.pixels[132..150]) |row| {
        for (row) |c| {
            if (c == 0xFF636363) {
                pressed_rows += 1;
                break;
            }
        }
    }
    try testing.expectEqual(@as(usize, 4), pressed_rows);
    try testing.expectEqual(@as(u32, 0xFF636363), seen.pixels[132 + 7][4]);
    // A page's own colours: arrows and thumb in its thumb's, the track
    // in its track's; pressed #D86262, as Chrome blends #C00000. The
    // dark scheme's own.
    const c = try Seen.of(&laid, "c");
    try testing.expectEqual(@as(u32, 0xFFC00000), c.colour);
    try testing.expectEqual(@as(u32, 0xFFD86262), paint.pressedColour(c.box, c.colour));
    const d = try Seen.of(&laid, "d");
    try testing.expectEqual(@as(u32, 0xFF9F9F9F), d.colour);
    try testing.expectEqual(@as(u32, 0xFFD1D1D1), paint.pressedColour(d.box, d.colour));
    var track_c = false;
    var track_d = false;
    for (page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == byId(&laid, "c") and item.colour == 0xFFFFFF80) track_c = true;
        if (item.kind == .rect and item.box.node == byId(&laid, "d") and item.colour == 0xFF2C2C2C) track_d = true;
    }
    try testing.expect(track_c and track_d);
    v = page.nodeScroll(byId(&laid, "v")).?;
    try testing.expectEqual(@as(i32, 29), px(v.thumb_v));
    // Right to left: what reaches left past its scrollport to be
    // scrolled back to, its start at the right seen first, the thumb at
    // the end of its track (Chrome: columns 225 to 242 of its bar from
    // 156); its vertical bar at its left.
    const r = page.nodeScroll(byId(&laid, "r")).?;
    try testing.expectEqual(@as(i32, 105), px(r.view_width));
    try testing.expectEqual(@as(i32, 400), px(r.width));
    try testing.expectEqual(@as(i32, 295), px(r.x));
    try testing.expectEqual(@as(i32, 295), px(r.most_x));
    try testing.expectEqual(@as(i32, 18), px(r.track_h_at));
    try testing.expectEqual(@as(i32, 18), px(r.thumb_h));
    try testing.expectEqual(@as(i32, 105 - 18 - 18), px(r.thumb_h_at));
    try testing.expectEqual(html_api.HTMLHP_TRACK_V, page.hit(r.view_x - u(7), r.view_y + u(60)).?.part);
    try testing.expectEqual(html_api.HTMLHP_THUMB_H, page.hit(r.view_x + u(80), r.view_y + u(110)).?.part);
    _ = try page.scrollNode(byId(&laid, "r"), 0, 0);
    try testing.expectEqual(@as(i32, 0), px(page.nodeScroll(byId(&laid, "r")).?.thumb_h_at - page.nodeScroll(byId(&laid, "r")).?.track_h_at));
}

test "spaces at a line's end (1.49): under pre they overflow with it, as Chrome has them; under pre-wrap they hang past its end, drawn, not counted - on a last line only as far as they overflow (1.67); collapsible ones gone" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 40px }</style>
        \\<div id=p style="white-space: pre; overflow-x: auto; scrollbar-width: none">abc   </div>
        \\<div style="white-space: pre-wrap; text-align: right"><span id=s style="background: red">abc   </span></div>
        \\<div style="white-space: pre-wrap; text-align: justify; text-align-last: justify">a bc   </div>
        \\<div>abc   </div>
    , 400, 300);
    defer laid.deinit();
    // Six letters' room, 48 pixels: past its 40, to be scrolled to.
    const pre = linesOf(&laid, 0);
    try testing.expectEqual(@as(usize, 1), pre.fragments.len);
    try testing.expectEqualStrings("abc   ", textOf(pre, 0));
    try testing.expectEqual(@as(i32, 48), px(pre.fragments[0].width));
    try testing.expectEqual(@as(i32, 48), px(laid.page.nodeScroll(byId(&laid, "p")).?.width));
    // At its right, the line's last: the letters and the spaces that fit
    // put there, the spaces' overflow hanging past it (Chrome 159's
    // conditional hang, 1.67), the span's background round both.
    const right_ = linesOf(&laid, 1);
    var hanging: ?box_mod.Fragment = null;
    var letters: ?box_mod.Fragment = null;
    var span: ?box_mod.Fragment = null;
    for (right_.fragments) |f| {
        if (f.kind == .box) span = f;
        if (f.kind == .text and f.hangs) hanging = f;
        if (f.kind == .text and !f.hangs) letters = f;
    }
    try testing.expectEqual(@as(i32, 0), px(letters.?.x));
    try testing.expectEqual(@as(i32, 24), px(hanging.?.x));
    try testing.expectEqual(@as(i32, 24), px(hanging.?.width));
    try testing.expectEqual(@as(i32, 0), px(span.?.x));
    try testing.expectEqual(@as(i32, 48), px(span.?.width));
    // Right to left they hang past its left (L1 puts them at the
    // paragraph's level): wpt's eol-spaces-bidi-002, whose text has
    // levels; these tests' has none.
    // Justified, its last line: the spaces at its end fill it, 16 of
    // them hanging past it - no room left to widen, as in Chrome 159.
    const justified = linesOf(&laid, 2);
    for (justified.fragments) |f| {
        try testing.expectEqual(@as(i32, 0), f.word_spacing);
        if (f.hangs) try testing.expectEqual(@as(i32, 32), px(f.x));
    }
    // Collapsible: none left.
    const normal = linesOf(&laid, 3);
    try testing.expectEqual(@as(usize, 1), normal.fragments.len);
    try testing.expectEqualStrings("abc", textOf(normal, 0));
}

test "scrollable overflow (1.49): a flex or grid container's items with their margins, right to left too; a sticky box whose containing block scrolls held as far as that scrolls" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .f { display: flex; overflow: auto; width: 100px; height: 50px; scrollbar-width: none }
        \\.f > div { width: 150px; flex-shrink: 0; margin: 0 10px 0 5px }</style>
        \\<div class=f id=l><div></div></div><div class=f id=r dir=rtl><div></div></div>
        \\<div class=g id=g style="display: grid; grid-template-columns: 150px; overflow: auto; width: 100px; scrollbar-width: none"><div style="width: 150px; margin-right: 20px"></div></div>
        \\<div id=s style="overflow: auto; height: 100px; scrollbar-width: none"><div id=st style="position: sticky; top: 0; height: 20px"></div><div style="height: 500px"></div></div>
    , 400, 300);
    defer laid.deinit();
    const page = laid.page;
    // 5 + 150 + 10.
    try testing.expectEqual(@as(i32, 165), px(page.nodeScroll(byId(&laid, "l")).?.width));
    // Mirrored: its item's left margin, 10, past 150 at its right.
    const r = page.nodeScroll(byId(&laid, "r")).?;
    try testing.expectEqual(@as(i32, 165), px(r.width));
    try testing.expectEqual(@as(i32, 65), px(r.x));
    try testing.expectEqual(@as(i32, 170), px(page.nodeScroll(byId(&laid, "g")).?.width));
    // Scrolled 300 down: the sticky box at the top of what is seen, not
    // stopped where the scroller's own content box ends.
    const before = (try laid.rectOf("st"))[1];
    _ = try page.scrollNode(byId(&laid, "s"), 0, 300 * 64);
    try testing.expectEqual(before, (try laid.rectOf("st"))[1]);
}

test "forms used: a list (1.47) scrolling down always, as Chrome's sheet has it - no room for a bar under overflow: hidden -, its options as high as its font's ascent and descent and a pixel without one, as Blink's ListBoxDefaultItemHeight" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } select { font: 10px monospace; margin: 0; vertical-align: top }</style>
        \\<select id=e size=2></select><div><select id=h size=2 style="overflow: hidden"><option>abc</select></div><div><select id=n size=2 style="scrollbar-width: none"><option>abc</select></div>
    , 400, 300);
    defer laid.deinit();
    // Its bar's track drawn with nothing to scroll.
    var track = false;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.colour == 0xFFFCFCFC and item.box.node == byId(&laid, "e")) track = true;
    }
    try testing.expect(track);
    // Two of 8 and 2 and 1, its borders.
    try testing.expectEqual(@as(i32, 2 * (8 + 2 + 1) + 2), (try laid.rectOf("e"))[3]);
    // No room for a bar it cannot have (css-overflow's
    // select-size-overflow-001).
    try testing.expectEqual((try laid.rectOf("n"))[2], (try laid.rectOf("h"))[2]);
}

test "forms used: a select's arrow keeping 16 pixels at its end whatever its font's size (1.46), as Chrome's from 10 to 40 pixels - 4 at its start -, neither under appearance: none" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } select { border: 0; padding: 0; margin: 0; vertical-align: top }</style>
        \\<div><select id=a style="font: 10px/1 monospace"><option>abc</select></div><div><select id=b style="font: 40px/1 monospace"><option>abc</select></div><div><select id=c style="font: 10px/1 monospace; appearance: none"><option>abc</select></div>
    , 400, 400);
    defer laid.deinit();
    // Three of its font's '0' of half its size, and 4 and 16.
    try testing.expectEqual(@as(i32, 15 + 4 + 16), (try laid.rectOf("a"))[2]);
    try testing.expectEqual(@as(i32, 60 + 4 + 16), (try laid.rectOf("b"))[2]);
    // Neither without its look, as Blink's `MenuListInternalPadding`.
    try testing.expectEqual(@as(i32, 15), (try laid.rectOf("c"))[2]);
}

test "forms used: a select's line as high as its font's ascent and descent without the gap between lines (1.46), as Chrome's; its line-height taken as normal where it looks as the system draws it" {
    var laid: Laid = undefined;
    try laid.initWith(
        \\<!DOCTYPE html><style>body { margin: 0; font: 16px sans-serif } select { margin: 0; vertical-align: top; font-size: 16px } .n { appearance: none; border: 0; padding: 0 }</style>
        \\<div id=d>eins</div><div><select id=a class=n><option>eins</select></div><div><select id=b><option>eins</select></div><div><select id=c style="line-height: 30px"><option>eins</select></div><div><select id=e class=n style="line-height: 30px"><option>eins</select></div><div style="line-height: 30px"><select id=f class=n><option>eins</select></div>
    , 400, 300, .{ .gap = 8 });
    defer laid.deinit();
    // A block's line: 16 and the font's gap of 2.
    try testing.expectEqual(@as(i32, 18), (try laid.rectOf("d"))[3]);
    // A select's without it: 16; its borders and its pixel above and
    // below about it.
    try testing.expectEqual(@as(i32, 16), (try laid.rectOf("a"))[3]);
    try testing.expectEqual(@as(i32, 16 + 4), (try laid.rectOf("b"))[3]);
    try testing.expectEqual(@as(i32, 16 + 4), (try laid.rectOf("c"))[3]);
    // As its own says without its look; one inherited not taken over
    // HTML's sheet's `initial`.
    try testing.expectEqual(@as(i32, 30), (try laid.rectOf("e"))[3]);
    try testing.expectEqual(@as(i32, 16), (try laid.rectOf("f"))[3]);
}

test "forms used: a line of text's, a textarea's and a select's frame (1.45) as Chrome's theme strokes it without smoothing - a line of its border's colour each side, each corner's pixel left out, the ground square within" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input, textarea, select { position: absolute }</style>
        \\<input id=i style="left: 10px; top: 10px"><textarea id=t style="left: 210px; top: 10px"></textarea><select id=s style="left: 410px; top: 10px"><option>eins</select>
    , 600, 300);
    defer laid.deinit();
    for ([_][]const u8{ "i", "t", "s" }) |id| {
        const b = laid.page.nodeBox(byId(&laid, id)).?;
        const x = px(b.x);
        const y = px(b.y);
        // Its edges at whole pixels, the halves up.
        const w = px(b.x + b.width + seam.unit / 2) - x;
        const h = px(b.y + b.height + seam.unit / 2) - y;
        var sides: u32 = 0;
        var ground = false;
        for (laid.page.display.items()) |item| {
            if (item.kind != .rect or item.box.node != byId(&laid, id)) continue;
            const at = [4]i32{ px(item.x), px(item.y), px(item.width), px(item.height) };
            if (item.colour == 0xFF767676) {
                if (mem.eql(i32, &at, &.{ x + 1, y, w - 2, 1 })) sides |= 1;
                if (mem.eql(i32, &at, &.{ x + 1, y + h - 1, w - 2, 1 })) sides |= 2;
                if (mem.eql(i32, &at, &.{ x, y + 1, 1, h - 2 })) sides |= 4;
                if (mem.eql(i32, &at, &.{ x + w - 1, y + 1, 1, h - 2 })) sides |= 8;
            }
            if (item.colour == 0xFFFFFFFF and mem.eql(i32, &at, &.{ x + 1, y + 1, w - 2, h - 2 })) ground = true;
        }
        try testing.expectEqual(@as(u32, 15), sides);
        try testing.expect(ground);
    }
}

test "forms used: a box resized by its resizer (1.44) as Chrome resizes it - found before what it is over, Blink's pointer there; width and height in pixels in its style attribute, less borders and padding for a content-box one, as far as the pointer moved, no smaller than 15 pixels, only which way it resizes, mirrored right to left; no focus" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { position: absolute; width: 100px; height: 60px; overflow: hidden; resize: both }</style>
        \\<textarea id=t style="position: absolute; left: 20px; top: 20px"></textarea>
        \\<div id=g style="left: 300px; top: 20px; padding: 7px; color: red; width:10px;height : 20px"></div>
        \\<div id=e style="left: 20px; top: 120px; resize: horizontal"></div>
        \\<div id=r style="left: 160px; top: 120px; direction: rtl"></div>
        \\<div id=b style="left: 300px; top: 120px; box-sizing: border-box; padding: 5px; resize: vertical"></div>
        \\<div id=v style="left: 440px; top: 120px; overflow: auto"><p style="height: 200px; margin: 0"></p></div>
    , 600, 300);
    defer laid.deinit();
    const page = laid.page;
    const t0 = page.nodeBox(byId(&laid, "t")).?;
    const right = px(t0.x + t0.width) - 1 - 1;
    const bottom = px(t0.y + t0.height) - 1 - 1;
    // Found: the resizer, its box the scroller, Blink's pointer.
    const on = page.hit(u(right - 3), u(bottom - 3)).?;
    try testing.expectEqual(html_api.HTMLHP_RESIZER, on.part);
    try testing.expectEqual(byId(&laid, "t"), on.scroller.?);
    try testing.expectEqual(@intFromEnum(css.Cursor.se_resize), on.cursor);
    // A pixel past its 15: what it holds.
    try testing.expectEqual(html_api.HTMLHP_CONTENT, page.hit(u(right - 16), u(bottom - 3)).?.part);
    try testing.expectEqual(@intFromEnum(css.Cursor.sw_resize), page.hit(u(162), u(176)).?.cursor);
    try testing.expectEqual(@intFromEnum(css.Cursor.ew_resize), page.hit(u(116), u(176)).?.cursor);
    try testing.expectEqual(@intFromEnum(css.Cursor.ns_resize), page.hit(u(396), u(176)).?.cursor);
    // Beside a bar alone, the corner under it.
    const vh = page.hit(u(535), u(176)).?;
    try testing.expectEqual(html_api.HTMLHP_RESIZER, vh.part);
    try testing.expectEqual(html_api.HTMLHP_ARROW_DOWN, page.hit(u(535), u(160)).?.part);
    // Pressed and dragged 50 across, 30 down: a content-box textarea's
    // size less its border and padding, 3 pixels each side.
    try testing.expect(!try page.resizeNode(u(right - 3), u(bottom - 3), html_api.HTMLRS_DRAG));
    try testing.expect(try page.resizeNode(u(right - 3), u(bottom - 3), html_api.HTMLRS_START));
    try testing.expect(page.user.focus == null);
    try testing.expect(try page.resizeNode(u(right + 47), u(bottom + 27), html_api.HTMLRS_DRAG));
    const t1 = page.nodeBox(byId(&laid, "t")).?;
    try testing.expectEqual(px(t0.width) + 50, px(t1.width));
    try testing.expectEqual(px(t0.height) + 30, px(t1.height));
    var want: [96]u8 = undefined;
    try testing.expectEqualStrings(try std.fmt.bufPrint(&want, "position: absolute; left: 20px; top: 20px; width: {d}px; height: {d}px;", .{ px(t0.width) + 44, px(t0.height) + 24 }), tree.attributeValue(byId(&laid, "t"), "style").?);
    // The same place again: nothing.
    try testing.expect(!try page.resizeNode(u(right + 47), u(bottom + 27), html_api.HTMLRS_DRAG));
    // Dragged up past its corner: 15 pixels its least, its border box.
    try testing.expect(try page.resizeNode(0, 0, html_api.HTMLRS_DRAG));
    try testing.expectEqualStrings("position: absolute; left: 20px; top: 20px; width: 9px; height: 9px;", tree.attributeValue(byId(&laid, "t"), "style").?);
    try testing.expectEqual(@as(i32, 15), px(page.nodeBox(byId(&laid, "t")).?.width));
    // The declarations there kept, width and height in their places.
    try testing.expect(try page.resizeNode(u(320), u(50), html_api.HTMLRS_START));
    try testing.expect(try page.resizeNode(u(330), u(60), html_api.HTMLRS_DRAG));
    try testing.expectEqualStrings("left: 300px; top: 20px; padding: 7px; color: red; width: 20px; height: 30px;", tree.attributeValue(byId(&laid, "g"), "style").?);
    // Across alone.
    try testing.expect(try page.resizeNode(u(116), u(176), html_api.HTMLRS_START));
    try testing.expect(try page.resizeNode(u(146), u(196), html_api.HTMLRS_DRAG));
    try testing.expectEqualStrings("left: 20px; top: 120px; resize: horizontal; width: 130px;", tree.attributeValue(byId(&laid, "e"), "style").?);
    // Right to left: its resizer at its bottom left, the drag left
    // growing it.
    try testing.expect(try page.resizeNode(u(164), u(176), html_api.HTMLRS_START));
    try testing.expect(try page.resizeNode(u(144), u(196), html_api.HTMLRS_DRAG));
    try testing.expectEqualStrings("left: 160px; top: 120px; direction: rtl; width: 120px; height: 80px;", tree.attributeValue(byId(&laid, "r"), "style").?);
    // Border-box, down alone: its border box's height.
    try testing.expect(try page.resizeNode(u(396), u(176), html_api.HTMLRS_START));
    try testing.expect(try page.resizeNode(u(426), u(186), html_api.HTMLRS_DRAG));
    try testing.expectEqualStrings("left: 300px; top: 120px; box-sizing: border-box; padding: 5px; resize: vertical; height: 70px;", tree.attributeValue(byId(&laid, "b"), "style").?);
    // A press on no resizer holds none.
    try testing.expect(!try page.resizeNode(u(330), u(150), html_api.HTMLRS_START));
    try testing.expect(!try page.resizeNode(u(340), u(160), html_api.HTMLRS_DRAG));
}

test "forms used: Tab to a textarea (1.42) - the caret at its start the first time, then where it was left, with its mark, as Blink brings them back; at its end after the program's value; a line of text all marked" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><input id=i value=abc><textarea id=t>first
        \\second</textarea>
    , 400, 300);
    defer laid.deinit();
    const forms = &laid.page.forms;
    _ = try laid.page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual([2]u32{ 3, 0 }, [2]u32{ forms.caret, forms.anchor });
    _ = try laid.page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual(byId(&laid, "t"), laid.page.user.focus.?);
    try testing.expectEqual([2]u32{ 0, 0 }, [2]u32{ forms.caret, forms.anchor });
    // Two characters marked from the start, then away and back.
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_TAB);
    _ = try laid.page.key(html_api.HTMLKEY_TAB | html_api.HTMLKEYF_SHIFT);
    try testing.expectEqual(byId(&laid, "t"), laid.page.user.focus.?);
    try testing.expectEqual([2]u32{ 2, 0 }, [2]u32{ forms.caret, forms.anchor });
    // The program's value: its end.
    _ = try laid.page.key(html_api.HTMLKEY_TAB);
    try testing.expect(try laid.page.setFieldValue(byId(&laid, "t"), "new"));
    _ = try laid.page.key(html_api.HTMLKEY_TAB | html_api.HTMLKEYF_SHIFT);
    try testing.expectEqual([2]u32{ 3, 3 }, [2]u32{ forms.caret, forms.anchor });
}

test "forms used: the caret drawn in the text field with the focus, a pixel wide after its text; what is marked under it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { margin: 0; padding: 0; border: 2px solid; font: 10px/1 monospace; caret-color: rgb(255, 0, 0) }</style>
        \\<input id=q value=abc>
    , 400, 300);
    defer laid.deinit();
    const q = byId(&laid, "q");
    // A press past its text: the caret at its end.
    const r = laid.page.nodeBox(q).?;
    _ = try laid.page.activate(q, r.x + r.width - seam.unit * 3, r.y + seam.unit * 5);
    try testing.expectEqual(@as(u32, 3), laid.page.forms.caret);
    var caret: ?paint.Item = null;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.width == seam.unit and item.colour == 0xFFFF0000) caret = item;
    }
    // After three characters of five pixels, past its border.
    try testing.expectEqual(@as(i32, 17), px(caret.?.x));
    _ = try laid.page.key(html_api.HTMLKEY_LEFT | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_LEFT | html_api.HTMLKEYF_SHIFT);
    var marked: ?paint.Item = null;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == q and item.width == 10 * seam.unit) marked = item;
    }
    try testing.expectEqual(@as(i32, 7), px(marked.?.x));
    // A press on its first character: the caret before it.
    _ = try laid.page.activate(q, r.x + 3 * seam.unit, r.y + seam.unit * 5);
    try testing.expectEqual(@as(u32, 0), laid.page.forms.caret);
}

fn isOpen(laid: *Laid, id: []const u8) bool {
    return laid.page.top.has(byId(laid, id));
}

test "dialogs: one shown modal by commandfor, in the top layer above all, its backdrop over the viewport, the page under it inert, Tab kept in it, Escape closing it and the focus back" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #d { width: 100px; height: 50px; padding: 0; border: 0 } #d::backdrop { background: rgb(255, 0, 0) } #over { position: relative; z-index: 99 }</style>
        \\<button id=open commandfor=d command=show-modal>open</button><div id=over>over</div>
        \\<dialog id=d><button id=inner>in</button><button id=close commandfor=d command=close>x</button></dialog>
    , 400, 300);
    defer laid.deinit();
    const d = byId(&laid, "d");
    try testing.expect(laid.page.nodeBox(d) == null);
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "open"));
    try testing.expect(laid.page.top.isModal(d));
    try testing.expect(tree.attribute(d, "open") != null);
    try testing.expectEqual(byId(&laid, "inner"), laid.page.user.focus.?);
    // In the middle of the viewport.
    try expectRect(&laid, "d", .{ 150, 125, 100, 50 });
    // Its backdrop drawn after what has the highest z-index.
    var over_at: ?usize = null;
    var backdrop_at: ?usize = null;
    for (laid.page.display.items(), 0..) |item, i| {
        if (item.kind == .text and item.box.node.?.parent == byId(&laid, "over")) over_at = i;
        if (item.kind == .rect and item.colour == 0xFFFF0000) backdrop_at = i;
    }
    try testing.expect(backdrop_at.? > over_at.?);
    // What is under it is found as the dialog's backdrop, and is inert.
    try testing.expectEqual(d, laid.page.hit(10 * 64, 20 * 64).?.node);
    try testing.expectEqual(html_api.HTMLACT_NONE, try pressOn(&laid, "over"));
    try testing.expectEqual(byId(&laid, "inner"), laid.page.user.focus.?);
    // Tab goes round what it holds.
    _ = try laid.page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual(byId(&laid, "close"), laid.page.user.focus.?);
    _ = try laid.page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual(byId(&laid, "inner"), laid.page.user.focus.?);
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.key(html_api.HTMLKEY_ESCAPE));
    try testing.expect(!isOpen(&laid, "d"));
    try testing.expect(tree.attribute(d, "open") == null);
    try testing.expectEqual(byId(&laid, "open"), laid.page.user.focus.?);
    try testing.expect(laid.page.nodeBox(d) == null);
    // Shown again and closed by its button.
    _ = try pressOn(&laid, "open");
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "close"));
    try testing.expect(!isOpen(&laid, "d"));
}

test "dialogs: method=dialog closing it, closedby=any closing it on a press outside, closedby=none keeping it on Escape" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } dialog { width: 100px; height: 50px; padding: 0; border: 0 }</style>
        \\<button id=o1 commandfor=d1 command=show-modal>1</button><button id=o2 commandfor=d2 command=show-modal>2</button>
        \\<dialog id=d1 closedby=any><form method=dialog><button id=ok>ok</button></form></dialog>
        \\<dialog id=d2 closedby=none><button id=rc commandfor=d2 command=request-close>x</button></dialog>
    , 400, 300);
    defer laid.deinit();
    _ = try pressOn(&laid, "o1");
    try testing.expect(isOpen(&laid, "d1"));
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "ok"));
    try testing.expect(!isOpen(&laid, "d1"));
    try testing.expectEqual(html_api.HTMLACT_NONE, laid.page.pending.action);
    _ = try pressOn(&laid, "o1");
    // On its backdrop, outside its box.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.activate(byId(&laid, "d1"), 2 * 64, 2 * 64));
    try testing.expect(!isOpen(&laid, "d1"));
    _ = try pressOn(&laid, "o2");
    // The first key shows the focus in it (1.42), and no more.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.key(html_api.HTMLKEY_ESCAPE));
    try testing.expect(laid.page.user.focus_visible);
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.key(html_api.HTMLKEY_ESCAPE));
    try testing.expect(isOpen(&laid, "d2"));
    // Nor a press outside.
    _ = try laid.page.activate(byId(&laid, "d2"), 2 * 64, 2 * 64);
    try testing.expect(isOpen(&laid, "d2"));
    _ = try pressOn(&laid, "rc");
    try testing.expect(!isOpen(&laid, "d2"));
}

test "popovers: shown and hidden by popovertarget, one shown from another kept, the others light dismissed, a manual one staying, Escape hiding the last" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } [popover] { margin: 0; inset: auto; top: 200px; left: 0 }</style>
        \\<button id=b1 popovertarget=p1>1</button><button id=b2 popovertarget=p2>2</button><button id=bm popovertarget=m popovertargetaction=show>m</button>
        \\<div id=p1 popover><button id=b3 popovertarget=p3>3</button></div>
        \\<div id=p2 popover>two</div><div id=p3 popover>three</div><div id=m popover=manual>m</div>
        \\<p id=out>outside</p>
    , 400, 300);
    defer laid.deinit();
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "b1"));
    try testing.expect(isOpen(&laid, "p1"));
    try testing.expect(laid.page.nodeBox(byId(&laid, "p1")) != null);
    // One shown from inside it: both open.
    _ = try pressOn(&laid, "b3");
    try testing.expect(isOpen(&laid, "p1") and isOpen(&laid, "p3"));
    // Another: those two hidden.
    _ = try pressOn(&laid, "b2");
    try testing.expect(!isOpen(&laid, "p1") and !isOpen(&laid, "p3") and isOpen(&laid, "p2"));
    // A press outside hides it; a manual one shown stays.
    _ = try pressOn(&laid, "bm");
    try testing.expect(!isOpen(&laid, "p2") and isOpen(&laid, "m"));
    _ = try pressOn(&laid, "out");
    try testing.expect(isOpen(&laid, "m"));
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.key(html_api.HTMLKEY_ESCAPE));
    // Its button toggles it.
    _ = try pressOn(&laid, "b1");
    try testing.expect(isOpen(&laid, "p1"));
    _ = try pressOn(&laid, "b1");
    try testing.expect(!isOpen(&laid, "p1"));
    _ = try pressOn(&laid, "b1");
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.key(html_api.HTMLKEY_ESCAPE));
    try testing.expect(!isOpen(&laid, "p1") and isOpen(&laid, "m"));
}

test "a select's list: opened by a press under the select and as wide, :open matching it, an option chosen by a press on it, Space and an arrow, closed by Escape and a press elsewhere" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } select { margin: 0; width: 120px } select:open { outline: 3px solid rgb(0, 255, 0) }</style>
        \\<div style="height: 30px"></div><select id=s name=s><option>one<option id=two>two<optgroup label=g><option id=three>three<option id=off disabled>off</optgroup></select>
        \\<p id=out>out</p>
    , 400, 300);
    defer laid.deinit();
    const s = byId(&laid, "s");
    const select_rect = laid.page.nodeBox(s).?;
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try pressOn(&laid, "s"));
    try testing.expectEqual(s, laid.page.forms.picker.?);
    // The list: a box of its own under the select, at least as wide.
    var list: ?*const Box = null;
    var child = laid.page.root.?.first;
    while (child) |c| : (child = c.next) {
        if (c.pseudo == .picker) list = c;
    }
    try testing.expectEqual(select_rect.y + select_rect.height, laid.page.root.?.y + list.?.y);
    try testing.expectEqual(select_rect.x, laid.page.root.?.x + list.?.x);
    try testing.expect(list.?.width >= select_rect.width);
    // Its options laid out in it, the group's label among them.
    const three = laid.page.nodeBox(byId(&laid, "three")).?;
    try testing.expect(three.y > select_rect.y + select_rect.height);
    // :open matches it.
    var green = false;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.colour == 0xFF00FF00) green = true;
    }
    try testing.expect(green);
    // A disabled option chooses nothing and keeps it open.
    try testing.expectEqual(html_api.HTMLACT_NONE, try pressOn(&laid, "off"));
    try testing.expect(laid.page.forms.picker != null);
    _ = try pressOn(&laid, "three");
    try testing.expect(laid.page.forms.picker == null);
    try expectValue(&laid, "s", "three");
    try testing.expect(laid.page.nodeBox(byId(&laid, "three")) == null);
    // The keys: Space opens it, an arrow chooses, Enter closes it.
    _ = try laid.page.key(' ');
    try testing.expectEqual(s, laid.page.forms.picker.?);
    _ = try laid.page.key(html_api.HTMLKEY_UP);
    try expectValue(&laid, "s", "two");
    _ = try laid.page.key(html_api.HTMLKEY_ENTER);
    try testing.expect(laid.page.forms.picker == null);
    _ = try laid.page.key(html_api.HTMLKEY_DOWN | html_api.HTMLKEYF_ALT);
    try testing.expect(laid.page.forms.picker != null);
    _ = try laid.page.key(html_api.HTMLKEY_ESCAPE);
    try testing.expect(laid.page.forms.picker == null);
    // A press elsewhere closes it, and does what it does.
    _ = try pressOn(&laid, "s");
    _ = try pressOn(&laid, "out");
    try testing.expect(laid.page.forms.picker == null);
    try testing.expect(laid.page.user.focus == null);
}

test "the pointer a point asks for: text over text and in a text field, a link's pointer, a box's own, default elsewhere and with user-select none" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 16px/20px monospace } p { margin: 0 } input { margin: 0 }</style>
        \\<p>text</p><p><a href=x>link</a></p><input><div style="cursor: wait; height: 20px"></div><p style="user-select: none">none</p><div style="height: 20px"></div>
    , 400, 300);
    defer laid.deinit();
    const at = struct {
        fn of(l: *Laid, x: i32, y: i32) css.Cursor {
            return @enumFromInt(l.page.hit(x * 64, y * 64).?.cursor);
        }
    }.of;
    try testing.expectEqual(css.Cursor.text, at(&laid, 5, 10));
    // Past the text, on its line: none.
    try testing.expectEqual(css.Cursor.default, at(&laid, 200, 10));
    try testing.expectEqual(css.Cursor.pointer, at(&laid, 5, 30));
    try testing.expectEqual(css.Cursor.wait, at(&laid, 5, 70));
    try testing.expectEqual(css.Cursor.default, at(&laid, 5, 90));
    try testing.expectEqual(css.Cursor.default, at(&laid, 5, 110));
}

test "scrolling: a wheel over the viewport snapped to the next snap area, by proximity only near one; a box's scroll kept to it by overscroll-behavior or carried on to the viewport" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>html { scroll-snap-type: y mandatory } body { margin: 0 } .s { height: 300px; scroll-snap-align: start }</style>
        \\<div class=s></div><div class=s></div><div class=s></div>
    , 400, 300);
    defer laid.deinit();
    var t = (try laid.page.scrollTarget(10 * 64, 10 * 64, 0, 100 * 64)).?;
    try testing.expect(t.node == null and t.y == 300 * 64 and !t.smooth);
    _ = try laid.page.scrollNode(null, 0, 300 * 64);
    t = (try laid.page.scrollTarget(10 * 64, 310 * 64, 0, -50 * 64)).?;
    try testing.expectEqual(@as(i32, 0), t.y);

    var near: Laid = undefined;
    try near.init(
        \\<!DOCTYPE html><style>html { scroll-snap-type: y proximity; scroll-behavior: smooth } body { margin: 0 } .s { height: 300px; scroll-snap-align: start }</style>
        \\<div class=s></div><div class=s></div><div class=s></div>
    , 400, 300);
    defer near.deinit();
    t = (try near.page.scrollTarget(10 * 64, 10 * 64, 0, 50 * 64)).?;
    try testing.expect(t.y == 50 * 64 and t.smooth);
    t = (try near.page.scrollTarget(10 * 64, 10 * 64, 0, 250 * 64)).?;
    try testing.expectEqual(@as(i32, 300 * 64), t.y);

    var boxes: Laid = undefined;
    try boxes.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .b { height: 100px; overflow: auto } .b div { height: 300px }</style>
        \\<div id=kept class=b style="overscroll-behavior-y: contain"><div></div></div><div id=on class=b><div></div></div><div style="height: 1000px"></div>
    , 400, 300);
    defer boxes.deinit();
    const kept = tree.findId(boxes.doc.public.node, "kept").?;
    const on = tree.findId(boxes.doc.public.node, "on").?;
    t = (try boxes.page.scrollTarget(10 * 64, 10 * 64, 0, 100 * 64)).?;
    try testing.expect(t.node == kept and t.y == 100 * 64);
    _ = try boxes.page.scrollNode(kept, 0, 200 * 64);
    try testing.expect((try boxes.page.scrollTarget(10 * 64, 10 * 64, 0, 100 * 64)) == null);
    _ = try boxes.page.scrollNode(on, 0, 200 * 64);
    t = (try boxes.page.scrollTarget(10 * 64, 110 * 64, 0, 100 * 64)).?;
    try testing.expect(t.node == null and t.y == 100 * 64);
}

test "scrolling: an element shown - the box that scrolls it scrolled to it with its scroll-margin and the box's scroll-padding, the viewport's place given back" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #box { height: 100px; overflow: auto; scroll-padding-top: 10px } p { margin: 0; height: 20px; scroll-margin-top: 5px }</style>
        \\<div style="height: 50px"></div><div id=box><div style="height: 250px"></div><p id=t>t</p><div style="height: 300px"></div></div><div style="height: 1000px"></div>
    , 400, 300);
    defer laid.deinit();
    const t = (try laid.page.reveal(tree.findId(laid.doc.public.node, "t").?)).?;
    const box = laid.page.nodeScroll(tree.findId(laid.doc.public.node, "box").?).?;
    try testing.expectEqual(@as(i32, 235 * 64), box.y);
    // Its box's start at the viewport's top, less its margin: 50 + 10.
    try testing.expect(t.node == null);
    try testing.expectEqual(@as(i32, 60 * 64), t.y);
}

test "a fragment's text found: text directives read and searched as the page reads, by words, with a prefix, an end and a suffix, and marked in ::target-text's colours" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 16px/20px monospace } p { margin: 0 } em::target-text { color: lime; background-color: green }</style>
        \\<p id=a>The quick  brown fox</p><p id=b>jumps over the <em>lazy</em> dog</p><p id=c>a foxhole, the fox</p><p id=d>THE END</p>
    , 400, 300);
    defer laid.deinit();
    const root = laid.doc.public.node;
    const text = struct {
        fn of(id: []const u8, r: *const tree.Node) *const tree.Node {
            return tree.findId(r, id).?.first.?;
        }
    }.of;
    // Words: "fox" in a, not "foxhole"; white space collapsed.
    var found = try laid.page.targetText("text=quick%20brown");
    try testing.expectEqual(@as(usize, 1), found.count);
    try testing.expect(found.first != null and found.damage != null);
    var r = laid.page.targets.items()[0];
    try testing.expect(r[0].node == text("a", root) and r[0].offset == 4);
    try testing.expect(r[1].node == text("a", root) and r[1].offset == 16);
    // A prefix across a block's end; the fox after "the" in c.
    found = try laid.page.targetText(":~:text=foxhole%2C%20the-,fox");
    r = laid.page.targets.items()[0];
    try testing.expect(r[0].node == text("c", root) and r[0].offset == 15);
    // An end, past an element, case not told apart; a suffix in the
    // next block, not one further.
    try testing.expectEqual(@as(usize, 0), (try laid.page.targetText("text=jumps,dog,-the%20end")).count);
    found = try laid.page.targetText("#:~:text=jumps,DOG,-a%20foxhole");
    try testing.expectEqual(@as(usize, 1), found.count);
    r = laid.page.targets.items()[0];
    try testing.expect(r[0].node == text("b", root) and r[0].offset == 0);
    const dog = tree.findId(root, "b").?.last.?;
    try testing.expect(r[1].node == dog and r[1].offset == 4);
    // Two, one not there, another kind passed by; the marks in the
    // colours of each run's element.
    found = try laid.page.targetText("text=lazy&text=nothing&other=x&text=over");
    try testing.expectEqual(@as(usize, 2), found.count);
    var lime = false;
    var system = false;
    for (laid.page.target_marks.items()) |m| {
        if (m.ink == 0xFF00FF00 and m.ground == 0xFF008000) lime = true;
        if (m.ground != 0xFF008000) system = true;
    }
    try testing.expect(lime and system);
    // Kept as the page is laid out again; gone for null.
    try laid.page.layOut(400, 300);
    try testing.expectEqual(@as(usize, 2), laid.page.target_marks.len);
    found = try laid.page.targetText(null);
    try testing.expect(found.count == 0 and found.damage != null and laid.page.target_marks.len == 0);
    // Not a directive: none.
    try testing.expectEqual(@as(usize, 0), (try laid.page.targetText("text=-,fox")).count);
    try testing.expectEqual(@as(usize, 0), (try laid.page.targetText("text=fo")).count);
}

test "scrolling: a box that snaps put at a snap position as the page is laid out - mandatory to the nearest, by proximity only near one" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .s { height: 100px; overflow: hidden } .s > div { height: 100px } .a { scroll-snap-align: start }</style>
        \\<div id=m class=s style="scroll-snap-type: y mandatory"><div style="height: 30px"></div><div class=a></div><div class=a></div></div>
        \\<div id=p class=s style="scroll-snap-type: y proximity"><div style="height: 70px"></div><div class=a></div><div></div></div>
    , 400, 300);
    defer laid.deinit();
    const root = laid.doc.public.node;
    try testing.expectEqual(@as(i32, 30 * 64), laid.page.nodeScroll(tree.findId(root, "m").?).?.y);
    // 70 pixels off: more than a third of 100.
    try testing.expectEqual(@as(i32, 0), laid.page.nodeScroll(tree.findId(root, "p").?).?.y);
}

test "the system's look: lists inside lists counted as GitHub counts them, a task's item without its marker" {
    const system = look.System{ .document = "go", .code = "go-mono", .font_size = 20, .monospace_size = 15 };
    var laid: Laid = undefined;
    try laid.initWith(
        \\<!DOCTYPE html>
        \\<ol><li>a<ol><li>b<ol><li>c</ol></ol></ol>
        \\<ul><li>d<ol><li>e</ol></ul>
        \\<ol><li>f<ol type=1><li>g</ol></ol>
        \\<ul><li><input type="checkbox" disabled=""> h</ul>
    , 400, 600, .{ .system = system });
    defer laid.deinit();
    // A list in a list in Roman numerals, one in two in letters; one
    // that says how it counts as it says; the task's item no disc (the
    // disc a shape, its space text: html.library 1.71).
    try expectTexts(&laid, &.{ "1. ", "i. ", "a. ", " ", "i. ", "1. ", "1. " });
}

const state_bits = @import("sdk").html;

/// What the display list draws, without its pointers: each item's kind,
/// place, size, colour, text and effect.
fn drawnHash(page: *const page_mod.Page) u64 {
    var h = std.hash.Wyhash.init(0);
    for (page.display.items()) |item| {
        h.update(mem.asBytes(&item.kind));
        h.update(mem.asBytes(&[_]i32{ item.x, item.y, item.width, item.height, item.baseline, item.stroke }));
        h.update(mem.asBytes(&item.colour));
        h.update(mem.asBytes(&item.effect));
        h.update(&.{ @intFromBool(item.ink), @intFromBool(item.rtl) });
        h.update(item.text);
    }
    h.update(mem.asBytes(&[_]i32{ page.width, page.height }));
    return h.final();
}

/// A state given the element `id` of `laid`, which styles again what it
/// reaches, against a page laid out whole with the same states: drawn
/// the same, and `redrawn` as said.
fn expectRestyled(laid: *Laid, whole: *Laid, id: []const u8, which: u32, set: u32, redrawn: page_mod.Redrawn) !void {
    try testing.expect(try laid.page.setState(byId(laid, id), which, set));
    try testing.expectEqual(redrawn, laid.page.redrawn);
    whole.page.user = .{
        .hover = if (laid.page.user.hover) |n| byId(whole, tree.attributeValue(n, "id").?) else null,
        .active = if (laid.page.user.active) |n| byId(whole, tree.attributeValue(n, "id").?) else null,
        .focus = if (laid.page.user.focus) |n| byId(whole, tree.attributeValue(n, "id").?) else null,
        .target = if (laid.page.user.target) |n| byId(whole, tree.attributeValue(n, "id").?) else null,
    };
    try whole.page.layOut(400, 300);
    if (drawnHash(laid.page) != drawnHash(whole.page)) {
        std.debug.print("#{s}: drawn otherwise than laid out whole\n", .{id});
        return error.TestExpectedEqual;
    }
}

test "states styled again (E50): what a state reaches painted again where only what is drawn changes, laid out again where more does, drawn as a page laid out whole" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } a { color: blue } a:hover { color: red; text-decoration: underline; background: yellow }
        \\.card { padding: 4px; border: 1px solid grey } .card:hover { border-color: red; box-shadow: 0 0 3px black } .card:hover .title { color: green }
        \\li:hover + li { outline: 2px solid blue } .grow:hover { padding: 10px } button:focus { outline: 3px solid orange }
        \\p:target { opacity: 0.5 } .o:hover { opacity: 0.8 } .o:hover::before { content: "!" } .t:hover::after { color: red }
        \\.t::after { content: "?" }
        \\</style>
        \\<p id=p>Text <a id=a href=#>link <b id=b>bold</b></a> more</p>
        \\<div class=card id=c><span class=title id=ti>T</span> <span id=s>x</span></div>
        \\<ul id=u><li id=l1>one<li id=l2>two</ul>
        \\<div class=grow id=g>g</div><button id=f>f</button><div class="o t" id=o style="opacity: 0.9">o</div>
    ;
    var laid: Laid = undefined;
    try laid.init(html, 400, 300);
    defer laid.deinit();
    var whole: Laid = undefined;
    try whole.init(html, 400, 300);
    defer whole.deinit();
    const before = drawnHash(laid.page);
    const hover = state_bits.HTMLSTATE_HOVER;
    // A link's colours and its decoration; what it holds, which no rule
    // of a state reaches, changes nothing.
    try expectRestyled(&laid, &whole, "a", hover, hover, .painted);
    try expectRestyled(&laid, &whole, "b", hover, hover, .nothing);
    // A card's border and shadow, and its title's colour (`.card:hover
    // .title`).
    try expectRestyled(&laid, &whole, "c", hover, hover, .painted);
    // The item after the one hovered (`li:hover + li`).
    try expectRestyled(&laid, &whole, "l1", hover, hover, .painted);
    // A padding: laid out again; and when it goes.
    try expectRestyled(&laid, &whole, "g", hover, hover, .laid_out);
    try expectRestyled(&laid, &whole, "g", hover, 0, .laid_out);
    // Less opaque still, an `::after` coloured; a `::before` that comes
    // is laid out.
    try expectRestyled(&laid, &whole, "o", hover, hover, .laid_out);
    // The focus's outline, a target's opacity from none.
    try expectRestyled(&laid, &whole, "f", state_bits.HTMLSTATE_FOCUS, state_bits.HTMLSTATE_FOCUS, .painted);
    try expectRestyled(&laid, &whole, "p", state_bits.HTMLSTATE_TARGET, state_bits.HTMLSTATE_TARGET, .laid_out);
    try expectRestyled(&laid, &whole, "p", state_bits.HTMLSTATE_TARGET, 0, .laid_out);
    try expectRestyled(&laid, &whole, "f", state_bits.HTMLSTATE_FOCUS, 0, .painted);
    // Back where it began: drawn as it was.
    try expectRestyled(&laid, &whole, "o", hover, 0, .laid_out);
    try testing.expectEqual(before, drawnHash(laid.page));
}

test "states styled again (E50): a state in :has() lays the page out again; one that reaches the elements after another painted again many times over" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } main:has(a:focus) { color: red } i:hover ~ i { color: green } i:hover { background: #ABCDEF }</style>
        \\<main id=m><a id=a href=#>a</a> <i id=i1>1</i><i id=i2>2</i><i id=i3>3</i></main>
    ;
    var laid: Laid = undefined;
    try laid.init(html, 400, 300);
    defer laid.deinit();
    var whole: Laid = undefined;
    try whole.init(html, 400, 300);
    defer whole.deinit();
    const hover = state_bits.HTMLSTATE_HOVER;
    try expectRestyled(&laid, &whole, "a", state_bits.HTMLSTATE_FOCUS, state_bits.HTMLSTATE_FOCUS, .laid_out);
    var round: usize = 0;
    while (round < 20) : (round += 1) {
        try expectRestyled(&laid, &whole, "i1", hover, hover, .painted);
        try expectRestyled(&laid, &whole, "i2", hover, hover, .painted);
        try expectRestyled(&laid, &whole, "i3", hover, hover, .painted);
    }
    try expectRestyled(&laid, &whole, "i3", hover, 0, .painted);
}

test "states styled again (E50): visibility shown and hidden painted again, collapse laid out; a calculation styled the same; what is not shown, and a :has() its element cannot be in, not asked" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } h2 a { visibility: hidden; background: yellow } h2:hover > a { visibility: visible; color: red }
        \\.w { width: min(100%, 20em) } .w:hover { background: yellow } section:has(.never:hover) { padding: 9px } span:hover { color: blue }
        \\tr:hover + tr { visibility: collapse } .hid { display: none } .box:hover .hid { color: red }
        \\</style>
        \\<h2 id=h>Title <a id=ha href=#>#</a></h2><div class=w id=w>w</div>
        \\<section><span id=s>s</span></section>
        \\<table><tr id=r1><td>1</td></tr><tr id=r2><td>2</td></tr></table>
        \\<div class=box id=bx>box <svg class=hid width=10 height=10><rect width=10 height=10 /></svg> <i class=hid>i</i></div>
    ;
    var laid: Laid = undefined;
    try laid.init(html, 400, 300);
    defer laid.deinit();
    var whole: Laid = undefined;
    try whole.init(html, 400, 300);
    defer whole.deinit();
    const before = drawnHash(laid.page);
    const hover = state_bits.HTMLSTATE_HOVER;
    // The heading's link shown, then hidden as the pointer goes on.
    try expectRestyled(&laid, &whole, "h", hover, hover, .painted);
    // A width of `min()` styled the same each time.
    try expectRestyled(&laid, &whole, "w", hover, hover, .painted);
    // `.never:hover` in `:has()`: a span cannot be one.
    try expectRestyled(&laid, &whole, "s", hover, hover, .painted);
    // What `.box:hover .hid` reaches is not shown, before or after.
    try expectRestyled(&laid, &whole, "bx", hover, hover, .painted);
    try expectRestyled(&laid, &whole, "bx", hover, 0, .nothing);
    // A row collapsed: laid out again, and back.
    try expectRestyled(&laid, &whole, "r1", hover, hover, .laid_out);
    try expectRestyled(&laid, &whole, "r1", hover, 0, .laid_out);
    try testing.expectEqual(before, drawnHash(laid.page));
}

fn drawsText(laid: *Laid, text: []const u8) bool {
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and mem.indexOf(u8, item.text, text) != null) return true;
    }
    return false;
}

test "containment (1.10): size containment as large as contain-intrinsic-size says, a grid's tracks without its items; layout containment a formatting context of its own; content-visibility: hidden drawing nothing it holds" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=s style="contain: size; width: 100px"><div style="height: 50px"></div></div>
        \\<div id=i style="contain: size; contain-intrinsic-size: 30px 20px; float: left"><div style="width: 200px; height: 50px"></div></div>
        \\<div id=g style="contain: size; display: grid; grid-template: 40px / 60px; float: left"><div style="width: 300px; height: 300px"></div></div>
        \\<div id=n style="container-type: inline-size; float: left; height: 10px"><div style="width: 300px"></div></div>
        \\<div style="clear: both; height: 10px"><div style="float: left; width: 20px; height: 10px"></div><div id=l style="contain: layout; height: 10px"></div></div>
        \\<div id=h style="content-visibility: hidden; height: 20px"><div style="height: 100px">unseen</div></div>
        \\<div id=v style="contain: paint; height: 20px">seen</div>
    , 400, 300);
    defer laid.deinit();
    // As if it held nothing: no height of its own.
    try expectRect(&laid, "s", .{ 0, 0, 100, 0 });
    try expectRect(&laid, "i", .{ 0, 0, 30, 20 });
    // The grid's one track each way, its item larger.
    try expectRect(&laid, "g", .{ 30, 0, 60, 40 });
    // A container's inline size contained: as narrow as nothing.
    try expectRect(&laid, "n", .{ 90, 0, 0, 10 });
    // Beside the float, which it does not flow around.
    try expectRect(&laid, "l", .{ 20, 40, 380, 10 });
    try expectRect(&laid, "h", .{ 0, 50, 400, 20 });
    try testing.expect(!drawsText(&laid, "unseen"));
    try testing.expect(drawsText(&laid, "seen"));
}

test "containment (1.10): style containment keeping the counters a list's items step and the quotes in it; the body's background its own where it is contained" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; background: rgb(0, 0, 255); contain: style } q { quotes: "A" "Z" "1" "9" }</style>
        \\<ol><li>a</li><li>b</li><div style="contain: style"><li>x</li><li>y</li></div><li>c</li></ol>
        \\<p><q>o<span style="contain: style"><q>i</q><q>j</q></span></q>
    , 400, 300);
    defer laid.deinit();
    try expectTexts(&laid, &.{ "1. ", "2. ", "1. ", "2. ", "3. ", "A", "1", "9", "1", "9", "Z" });
    // The canvas the root's, transparent: the page's ground.
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.flags.root) {
            try testing.expect(item.colour != 0xFF0000FF);
        }
    }
}

test "container queries (1.10): styled again with the containers' sizes as laid out - cq units, a container's width set by another's query, until they stay" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .c { container-type: inline-size; width: 300px }
        \\.t { height: 10px } @container (min-width: 250px) { .t { height: 30px } } .u { height: 10cqw }
        \\.w { width: 100px } @container (min-width: 350px) { .w { width: 300px } }</style>
        \\<div class=c><div id=t class=t></div><div id=u class=u></div></div>
        \\<div class=c style="width: 200px"><div id=t2 class=t></div></div>
        \\<div class=c style="width: 400px"><div class="c w"><div id=m class=t></div></div></div>
    , 500, 300);
    defer laid.deinit();
    try expectRect(&laid, "t", .{ 0, 0, 300, 30 });
    try expectRect(&laid, "u", .{ 0, 30, 300, 30 });
    try expectRect(&laid, "t2", .{ 0, 60, 200, 10 });
    // Its container as wide as the one around it made it, then it as
    // high as that width makes it.
    try expectRect(&laid, "m", .{ 0, 70, 300, 30 });
}

test "content-visibility: auto (1.10): parts far from the view skipped, as high as contain-intrinsic-size; those near laid out, after a scroll too, the view kept to what it shows; the focus's part laid out wherever it is" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } section { content-visibility: auto; contain-intrinsic-size: auto 50px }
        \\section > div { height: 100px }</style>
        \\<section id=s1><div>Near</div></section><section><div></div></section><section><div></div></section>
        \\<section><div></div></section><section><div></div></section><section><div></div></section>
        \\<section id=s7><div></div></section><section id=s8><div>Far</div></section>
        \\<section id=s9><div><a id=f href=#x>Link</a></div></section><section id=s10><div></div></section>
        \\<section><div></div></section><section><div></div></section><section><div></div></section>
        \\<section id=s14><div></div></section><section><div></div></section><section><div></div></section>
        \\<section><div></div></section><section><div></div></section><section><div></div></section>
        \\<section id=s20><div></div></section>
    , 300, 200);
    defer laid.deinit();
    // Within half the viewport's height of it: the first seven, the
    // seventh touching it as they were skipped.
    try expectRect(&laid, "s1", .{ 0, 0, 300, 100 });
    try expectRect(&laid, "s7", .{ 0, 600, 300, 100 });
    try expectRect(&laid, "s8", .{ 0, 700, 300, 50 });
    try expectRect(&laid, "s20", .{ 0, 1300, 300, 50 });
    try testing.expect(drawsText(&laid, "Near"));
    try testing.expect(!drawsText(&laid, "Far"));
    try testing.expect(!laid.page.stale);
    // Scrolled down to 1000: the parts from 850 to 1300 near, and the
    // three above the view grow - the view as far down as they did.
    _ = try laid.page.scrollNode(null, 0, 1000 * 64);
    try testing.expect(laid.page.stale);
    try laid.page.layOutAsked(300, 200);
    try testing.expect(!laid.page.stale);
    try testing.expectEqual(@as(i32, 1150 * 64), laid.page.view[1]);
    try expectRect(&laid, "s10", .{ 0, 800, 300, 50 });
    try expectRect(&laid, "s14", .{ 0, 1150, 300, 100 });
    try expectRect(&laid, "s20", .{ 0, 1750, 300, 100 });
    try testing.expect(!drawsText(&laid, "Link"));
    // The focus given in a part skipped: laid out, above the view.
    try testing.expect(try laid.page.setState(byId(&laid, "f"), state_bits.HTMLSTATE_FOCUS, state_bits.HTMLSTATE_FOCUS));
    try testing.expect(drawsText(&laid, "Link"));
    try expectRect(&laid, "s9", .{ 0, 750, 300, 100 });
    try testing.expectEqual(@as(i32, 1200 * 64), laid.page.view[1]);
    try testing.expect(!drawsText(&laid, "Far"));
}

test "columns (1.11): a flow balanced in three columns, a spanner parting it, a block's room broken across the next set; each line drawn once, in its column, and found there" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/20px sans-serif } .m { columns: 3; column-gap: 10px; width: 320px }</style>
        \\<div id=m class=m>a1<br>a2<br>a3<br>a4<br>a5<br>a6<h2 id=s style="column-span: all; margin: 0; height: 30px">S</h2><div id=t style="height: 90px"></div></div>
    , 400, 300);
    defer laid.deinit();
    // Two lines in each column, then the spanner, then the block's 90
    // shared out as 30 in each - its rectangle the one its pieces make,
    // as Chrome 158's getBoundingClientRect joins them (1.56).
    try expectRect(&laid, "m", .{ 0, 0, 320, 100 });
    try expectRect(&laid, "s", .{ 0, 40, 320, 30 });
    try expectRect(&laid, "t", .{ 0, 70, 320, 30 });
    var drawn: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and mem.eql(u8, item.text, "a3")) drawn += 1;
    }
    try testing.expectEqual(@as(usize, 1), drawn);
    try testing.expectEqual(@as(i32, 110 * 64), drawnItem(&laid, "a3").?.x);
    try testing.expectEqual(@as(i32, 220 * 64), drawnItem(&laid, "a5").?.x);
    // The sixth line, in the third column's second row.
    var a6: ?*const Node = tree.findId(laid.doc.public.node, "m").?.first;
    for (0..10) |_| a6 = a6.?.next;
    try testing.expectEqual(a6, laid.page.hit(230 * 64, 25 * 64).?.place.node);
}

test "columns (1.21): a spanner after a set whose struts pushed the flow down shown right below the set; what the struts pushed drawn once, in its column" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/20px sans-serif } .m { columns: 2; column-gap: 0; width: 200px }</style>
        \\<div id=m class=m>a1<div style="break-inside: avoid">f1<br>f2</div><h2 id=s style="column-span: all; margin: 0; height: 30px">S</h2></div>
    , 400, 300);
    defer laid.deinit();
    // Balanced at 40: a1 alone in the first column, the block that may
    // not break pushed 20 down to the top of the second; the spanner
    // pushed with it, shown at the set's end - not 20 lower, with f2
    // drawn again above it.
    try expectRect(&laid, "m", .{ 0, 0, 200, 70 });
    try expectRect(&laid, "s", .{ 0, 40, 200, 30 });
    var drawn: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and mem.eql(u8, item.text, "f2")) drawn += 1;
    }
    try testing.expectEqual(@as(usize, 1), drawn);
    try testing.expectEqual(@as(i32, 100 * 64), drawnItem(&laid, "f2").?.x);
}

/// A page's clock a test sets.
const TestClock = struct {
    t: f64 = 0,
    fn now(context: ?*anyopaque) f64 {
        const clock: *TestClock = @ptrCast(@alignCast(context.?));
        return clock.t;
    }
};

fn recordStyle(laid: *Laid, id: []const u8) *const css.Style {
    return laid.page.records.get(byId(laid, id)).?.style;
}

test "animations and transitions (1.12): frames at the page's time, laid out again for a size, painted again for what is drawn; a transition from the starting style, one a state starts" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes w { from { width: 100px } to { width: 200px } }
        \\#a { height: 10px; animation: w 2s linear }
        \\#d { height: 10px; width: 100px; transition: width 1s linear } @starting-style { #d { width: 0px } }
        \\</style><div id=a></div><div id=d></div>
    , 400, 300);
    defer laid.deinit();
    var clock = TestClock{};
    laid.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    // At 0: the animation at its start; the transition at its starting
    // style.
    try expectRect(&laid, "a", .{ 0, 0, 100, 10 });
    try expectRect(&laid, "d", .{ 0, 10, 0, 10 });
    clock.t = 0.5;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expectEqual(page_mod.Redrawn.laid_out, laid.page.redrawn);
    try expectRect(&laid, "a", .{ 0, 0, 125, 10 });
    try expectRect(&laid, "d", .{ 0, 10, 50, 10 });
    // Both done: their values, and nothing left to run.
    clock.t = 3;
    try testing.expectEqual(@as(u64, 0), try laid.page.animate());
    try expectRect(&laid, "a", .{ 0, 0, 400, 10 });
    try expectRect(&laid, "d", .{ 0, 10, 100, 10 });
    try testing.expectEqual(@as(u64, 0), try laid.page.animate());
    try testing.expectEqual(page_mod.Redrawn.nothing, laid.page.redrawn);
}

test "animations and transitions (1.12): what is drawn alone painted again; a state's transition shown from where it starts, turned back half way" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes f { from { opacity: 0 } to { opacity: 1 } }
        \\#b { height: 10px; animation: f 1s linear infinite }
        \\#c { height: 10px; background: rgb(0 0 255); transition: background-color 1s linear } #c:hover { background: rgb(255 0 0) }
        \\</style><div id=b></div><div id=c></div>
    , 400, 300);
    defer laid.deinit();
    var clock = TestClock{};
    laid.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    try testing.expectApproxEqAbs(@as(f32, 0), recordStyle(&laid, "b").box.opacity, 1e-5);
    clock.t = 0.25;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
    try testing.expectApproxEqAbs(@as(f32, 0.25), recordStyle(&laid, "b").box.opacity, 1e-5);
    // Hovered: the background goes from blue, shown at once.
    clock.t = 1;
    try testing.expect(try laid.page.setState(byId(&laid, "c"), state_bits.HTMLSTATE_HOVER, state_bits.HTMLSTATE_HOVER));
    try testing.expectEqual(@as(u32, 0xFF0000FF), recordStyle(&laid, "c").background.color.argb);
    clock.t = 1.5;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expectEqual(@as(u32, 0xFF800080), recordStyle(&laid, "c").background.color.argb);
    // Left half way: back to blue from where it was, in half the time.
    try testing.expect(try laid.page.setState(byId(&laid, "c"), state_bits.HTMLSTATE_HOVER, 0));
    try testing.expectEqual(@as(u32, 0xFF800080), recordStyle(&laid, "c").background.color.argb);
    clock.t = 2.1;
    _ = try laid.page.animate();
    try testing.expectEqual(@as(u32, 0xFF0000FF), recordStyle(&laid, "c").background.color.argb);
    // The infinite one still runs.
    try testing.expectApproxEqAbs(@as(f32, 0.1), recordStyle(&laid, "b").box.opacity, 1e-4);
}

test "animations and transitions (1.12): one on a scroll timeline of a viewport that does not scroll not applied - the timeline inactive (1.14) -, one on a view timeline of it applied as Chrome 158 applies it (1.61: 0.935 there), and nothing to run" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes f { from { opacity: 0 } to { opacity: 0 } }
        \\#s { height: 10px; opacity: 0.5; animation: f 1s linear; animation-timeline: scroll() }
        \\#v { height: 10px; opacity: 0.5; animation: f 1s linear; animation-timeline: view() }
        \\</style><div id=s></div><div id=v></div>
    , 400, 300);
    defer laid.deinit();
    var clock = TestClock{};
    laid.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    clock.t = 0.5;
    try testing.expectEqual(@as(u64, 0), try laid.page.animate());
    try testing.expectEqual(page_mod.Redrawn.nothing, laid.page.redrawn);
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "s").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0), recordStyle(&laid, "v").box.opacity, 1e-5);
    clock.t = 1;
    try testing.expectEqual(@as(u64, 0), try laid.page.animate());
    try testing.expectEqual(page_mod.Redrawn.nothing, laid.page.redrawn);
}

test "a link followed: its address read against the page's with the place it names kept, one that names only a place as it is written (1.13)" {
    // As http.address reads an address: the place left off.
    const Fetched = struct {
        fn fetch(_: *anyopaque, _: []const u8, _: ?[]const u8) ?[]const u8 {
            return null;
        }
        fn release(_: *anyopaque, _: []const u8) void {}
        fn resolve(_: *anyopaque, address: []const u8, _: ?[]const u8, into: []u8) ?[:0]const u8 {
            if (address.len == 0 or address[0] == '#') return null;
            const path = address[0 .. mem.indexOfScalar(u8, address, '#') orelse address.len];
            const read = std.fmt.bufPrintZ(into, "http://example.com{s}", .{path}) catch return null;
            return read;
        }
    };
    var styler = HostStyler{};
    var fixed = seam.Fixed{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } a { display: block; height: 20px }</style>
        \\<a id=there href="/news/">n</a><a id=place href=" /#faq ">f</a><a id=here href="#faq">h</a>
    , .{})).doc;
    defer doc.destroy();
    var context: u8 = 0;
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .fetch = .{ .context = &context, .fetch = Fetched.fetch, .release = Fetched.release, .resolve = Fetched.resolve },
    });
    defer page.destroy();
    try page.layOut(200, 100);
    const cases = [_]struct { []const u8, []const u8 }{
        .{ "there", "http://example.com/news/" },
        .{ "place", "http://example.com/#faq" },
        .{ "here", "#faq" },
    };
    for (cases) |c| {
        const node = tree.findId(doc.public.node, c[0]).?;
        const r = page.nodeBox(node).?;
        try testing.expectEqual(html_api.HTMLACT_LINK, try page.activate(node, r.x + 1, r.y + 1));
        try testing.expectEqualStrings(c[1], pendingText(&page.pending.address));
    }
}

test "scroll timelines (1.14): scroll() of the viewport - its progress as the page is laid out, then as it is scrolled, styled again by the layout asked for; a range of it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; height: 1000px } @keyframes f { from { opacity: 0 } to { opacity: 1 } }
        \\#s { height: 10px; opacity: 0.25; animation: f linear; animation-timeline: scroll() }
        \\#r { height: 10px; opacity: 0.25; animation: f linear; animation-timeline: scroll(root block); animation-range: 25% 75% }
        \\</style><div id=s></div><div id=r></div>
    , 400, 300);
    defer laid.deinit();
    // Laid out at its start: the first keyframe; the range's not begun.
    try testing.expectApproxEqAbs(@as(f32, 0), recordStyle(&laid, "s").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.25), recordStyle(&laid, "r").box.opacity, 1e-5);
    try testing.expect(!laid.page.isStale());
    // 700 pixels to scroll: half way.
    _ = try laid.page.scrollNode(null, 0, 350 * 64);
    try testing.expect(laid.page.isStale());
    try laid.page.layOutAsked(400, 300);
    try testing.expect(!laid.page.isStale());
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "s").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "r").box.opacity, 1e-5);
    // At its end the last keyframe, the timeline's boundary; past the
    // range's end not applied.
    _ = try laid.page.scrollNode(null, 0, 700 * 64);
    try laid.page.layOutAsked(400, 300);
    try testing.expectApproxEqAbs(@as(f32, 1), recordStyle(&laid, "s").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.25), recordStyle(&laid, "r").box.opacity, 1e-5);
    // Nothing on the page's clock to run.
    try testing.expectEqual(@as(u64, 0), try laid.page.animate());
}

test "scroll timelines (1.14): view() of an element in a box that scrolls - cover, a named range, an inset; a scroll timeline by its name through timeline-scope, a view timeline by its name above" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes f { from { opacity: 0 } to { opacity: 1 } }
        \\#box { height: 100px; overflow: auto } .gap { height: 200px }
        \\.v { height: 50px; opacity: 0.25; animation: f linear }
        \\#cover { animation-timeline: view() }
        \\#entry { animation-timeline: view(); animation-range: entry }
        \\#inset { animation-timeline: view(block 20px 30px) }
        \\#named { view-timeline: --v }
        \\#inner { height: 10px; opacity: 0.25; animation: f linear; animation-timeline: --v }
        \\#scope { timeline-scope: --t } #sc { height: 100px; overflow: auto; scroll-timeline: --t }
        \\#t { height: 10px; opacity: 0.25; animation: f linear; animation-timeline: --t }
        \\</style>
        \\<div id=box><div class=gap></div><div id=cover class=v></div><div class=gap></div></div>
        \\<div id=box2 style="height: 100px; overflow: auto"><div class=gap></div><div id=entry class=v></div><div class=gap></div></div>
        \\<div style="height: 100px; overflow: auto" id=box3><div class=gap></div><div id=inset class=v></div><div class=gap></div></div>
        \\<div style="height: 100px; overflow: auto" id=box4><div class=gap></div><div id=named style="height: 50px"><div id=inner></div></div><div class=gap></div></div>
        \\<div id=scope><div id=t></div><div id=sc><div style="height: 300px"></div></div></div>
    , 400, 2000);
    defer laid.deinit();
    const byIdOf = struct {
        fn of(l: *Laid, id: []const u8) *const Node {
            return tree.findId(l.doc.public.node, id).?;
        }
    }.of;
    // At the start nothing has come in: not applied.
    try testing.expectApproxEqAbs(@as(f32, 0.25), recordStyle(&laid, "cover").box.opacity, 1e-5);
    // Its start 200 down, 50 high, in a scrollport of 100: covered from
    // a scroll of 100 to one of 250.
    _ = try laid.page.scrollNode(byIdOf(&laid, "box"), 0, 175 * 64);
    // entry from 100 to 150.
    _ = try laid.page.scrollNode(byIdOf(&laid, "box2"), 0, 125 * 64);
    // The scrollport 20 smaller at its start, 30 at its end: covered
    // from 130 to 230.
    _ = try laid.page.scrollNode(byIdOf(&laid, "box3"), 0, 180 * 64);
    _ = try laid.page.scrollNode(byIdOf(&laid, "box4"), 0, 175 * 64);
    // 200 to scroll.
    _ = try laid.page.scrollNode(byIdOf(&laid, "sc"), 0, 100 * 64);
    try testing.expect(laid.page.isStale());
    try laid.page.layOutAsked(400, 2000);
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "cover").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "entry").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "inset").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "inner").box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), recordStyle(&laid, "t").box.opacity, 1e-5);
}

test "dashed and dotted borders, outlines and rules (1.14): a border's sides drawn in their strokes as a rounded border is, a rule and a collapsed border as a line of them; solid ones as squares of colour still" {
    const fx = @import("../page/fx.zig");
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { height: 20px; margin: 10px }</style>
        \\<div id=a style="border: 2px dashed red; border-right-style: dotted; border-left-style: solid"></div>
        \\<div id=b style="outline: 1px dotted blue"></div>
        \\<div id=c style="columns: 2; column-rule: 3px dotted green; height: auto">a<br>b<br>c<br>d</div>
        \\<table style="border-collapse: collapse"><tr><td style="border: 2px dashed black">x</td></tr></table>
        \\<div id=d style="border: 2px solid red"></div>
    , 400, 600);
    defer laid.deinit();
    const effects = laid.page.fx.effects.items();
    var ring: ?[4]fx.Stroke = null;
    var outline: ?[4]fx.Stroke = null;
    var dotted_lines: usize = 0;
    var dashed_lines: usize = 0;
    var solid_red: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.colour == 0xFFFF0000) solid_red += 1;
        if (item.kind != .effect) continue;
        switch (effects[item.effect]) {
            .round => |r| {
                if (r.colours[0] == 0xFFFF0000) ring = r.strokes;
                if (r.colours[0] == 0xFF0000FF) outline = r.strokes;
            },
            .line => |l| {
                if (l.stroke == .dotted and l.colour == 0xFF008000 and l.down) dotted_lines += 1;
                if (l.stroke == .dashed and l.colour == 0xFF000000) dashed_lines += 1;
            },
            else => {},
        }
    }
    try testing.expectEqual([4]fx.Stroke{ .dashed, .dotted, .dashed, .solid }, ring.?);
    try testing.expectEqual([4]fx.Stroke{ .dotted, .dotted, .dotted, .dotted }, outline.?);
    // One rule between the two columns; the cell's four edges.
    try testing.expectEqual(@as(usize, 1), dotted_lines);
    try testing.expectEqual(@as(usize, 4), dashed_lines);
    // The solid border: four squares of red.
    try testing.expectEqual(@as(usize, 4), solid_red);
}

/// Fixed fonts that stop the page's layout as a text with "STOP" in it is
/// measured, as a program's other task would (`Page.abort`): mid-layout.
const Stopping = struct {
    fixed: seam.Fixed = .{},
    page: ?*page_mod.Page = null,
    measured: u32 = 0,

    fn fonts(s: *Stopping) seam.Fonts {
        return .{ .context = s, .vtable = &.{ .open = open, .close = close, .width = width } };
    }

    fn open(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
        const s: *Stopping = @ptrCast(@alignCast(context));
        const f = s.fixed.fonts();
        return f.vtable.open(f.context, font, metrics);
    }

    fn close(context: *anyopaque, font: *anyopaque) void {
        const s: *Stopping = @ptrCast(@alignCast(context));
        const f = s.fixed.fonts();
        f.vtable.close(f.context, font);
    }

    fn width(context: *anyopaque, font: *anyopaque, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
        const s: *Stopping = @ptrCast(@alignCast(context));
        s.measured += 1;
        if (s.page) |page| {
            if (mem.indexOf(u8, text, "STOP") != null) page.abort.store(true, .monotonic);
        }
        const f = s.fixed.fonts();
        return f.vtable.width(f.context, font, text, spacing, rtl);
    }
};

test "page: a layout stopped mid-way (html.library 1.17): the abort set as a text is measured stops it before the next block, error.Aborted, the page not laid; let be, it is laid out as before" {
    var styler = HostStyler{};
    var stopping = Stopping{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } p { margin: 0 } div { height: 10px }</style>
        \\<p>one</p><p>STOP</p><div id=after></div><div id=last></div>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{ .styler = styler.styler(), .fonts = stopping.fonts(), .unicode_base = unicode_tests.base() });
    defer page.destroy();
    stopping.page = page;
    try testing.expectError(error.Aborted, page.layOut(200, 100));
    try testing.expect(stopping.measured > 0);
    try testing.expect(!page.laid);
    try testing.expect(page.nodeBox(tree.findId(doc.public.node, "last").?) == null);
    // Set, the next stops at once: nothing measured.
    const measured = stopping.measured;
    try testing.expectError(error.Aborted, page.layOut(200, 100));
    try testing.expectEqual(measured, stopping.measured);
    // Let be: laid out as before.
    stopping.page = null;
    page.abort.store(false, .monotonic);
    try page.layOut(200, 100);
    try testing.expect(page.laid);
    const r = page.nodeBox(tree.findId(doc.public.node, "last").?).?;
    try testing.expectEqual(page.nodeBox(tree.findId(doc.public.node, "after").?).?.y + 10 * 64, r.y);
}

test "page: flex boxes nested deep, a heading for screen readers absolute in each (GitHub's `.sr-only`), laid out once each, not twice for each box around them (html.library 1.17): the headings where they stand, as again at another width" {
    var styler = HostStyler{};
    var fixed = seam.Fixed{};
    const depth = 12;
    var markup: std.ArrayList(u8) = .empty;
    defer markup.deinit(testing.allocator);
    try markup.appendSlice(testing.allocator,
        \\<!DOCTYPE html><style>body { margin: 0 } .c { display: flex; flex-direction: column } .r { display: flex }
        \\.s { position: absolute; width: 1px; height: 1px; overflow: hidden } .h { height: 10px; width: 50px }</style><div id=top style="position: relative">
    );
    for (0..depth) |k| {
        try markup.print(testing.allocator, "<div class={s}><div><span class=s id=s{d}>{d}</span><div class=h id=h{d}></div>", .{ if (k % 2 == 0) "c" else "r", k, k, k });
    }
    try markup.appendSlice(testing.allocator, "<p style=\"margin: 0\">the end</p>");
    for (0..depth) |_| try markup.appendSlice(testing.allocator, "</div></div>");
    try markup.appendSlice(testing.allocator, "</div>");
    const doc = (try parse.parse(memory_mod.test_memory, markup.items, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{ .styler = styler.styler(), .fonts = fixed.fonts(), .unicode_base = unicode_tests.base() });
    defer page.destroy();

    var at_300: [depth][2]page_mod.Rect = undefined;
    for ([_]u32{ 300, 200, 300 }, 0..) |width, round| {
        const before = page.layout.fresh;
        try page.layOut(width, 100);
        const fresh = page.layout.fresh - before;
        // Each box laid out a few times at most: twice for each box
        // around it, it was 2^12 times for the deepest.
        testing.expect(fresh < 20 * depth) catch |e| {
            std.debug.print("{d} wide: {d} blocks laid out afresh\n", .{ width, fresh });
            return e;
        };
        for (0..depth) |k| {
            var name: [8]u8 = undefined;
            const s = page.nodeBox(tree.findId(doc.public.node, try std.fmt.bufPrint(&name, "s{d}", .{k})).?).?;
            const h = page.nodeBox(tree.findId(doc.public.node, try std.fmt.bufPrint(&name, "h{d}", .{k})).?).?;
            // The heading where it would stand, above the box after it.
            try testing.expectEqual(@as(i32, @intCast(k * 10 * 64)), h.y);
            try testing.expectEqual(page_mod.Rect{ .x = h.x, .y = h.y, .width = 64, .height = 64 }, s);
            if (round == 0) at_300[k] = .{ s, h };
            if (round == 2) {
                try testing.expectEqual(at_300[k][0], s);
                try testing.expectEqual(at_300[k][1], h);
            }
        }
    }
}

test "page: flex rows nested deep, each box's content widths found once a layout - a flex item's asked for its flex base size and its least main size, and again by each flex around it, given again from Box.sizes (GitHub's page measured its text nineteen times over): the items where they were, at another width and as again" {
    var styler = HostStyler{};
    var fixed = seam.Fixed{};
    const depth = 12;
    var markup: std.ArrayList(u8) = .empty;
    defer markup.deinit(testing.allocator);
    try markup.appendSlice(testing.allocator,
        \\<!DOCTYPE html><style>body { margin: 0 } .r { display: flex; flex-wrap: wrap; padding-left: 2px } .t { min-width: min-content }</style>
    );
    for (0..depth) |k| try markup.print(testing.allocator, "<div class=r><span class=t id=t{d}>word {d} and more</span>", .{ k, k });
    try markup.appendSlice(testing.allocator, "<p style=\"margin: 0\">the end</p>");
    for (0..depth) |_| try markup.appendSlice(testing.allocator, "</div>");
    const doc = (try parse.parse(memory_mod.test_memory, markup.items, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{ .styler = styler.styler(), .fonts = fixed.fonts(), .unicode_base = unicode_tests.base() });
    defer page.destroy();

    var at_300: [depth]page_mod.Rect = undefined;
    for ([_]u32{ 300, 200, 300 }, 0..) |width, round| {
        const before = page.layout.sized;
        try page.layOut(width, 100);
        const sized = page.layout.sized - before;
        // Each of the two boxes a level holds sized once, or twice
        // within another measure: it was each level's boxes again for
        // each level around them.
        testing.expect(sized <= 4 * depth + 8) catch |e| {
            std.debug.print("{d} wide: {d} boxes sized afresh\n", .{ width, sized });
            return e;
        };
        for (0..depth) |k| {
            var name: [8]u8 = undefined;
            const t = page.nodeBox(tree.findId(doc.public.node, try std.fmt.bufPrint(&name, "t{d}", .{k})).?).?;
            // Each level's item at least its padding in from the one
            // around it.
            try testing.expect(t.x >= @as(i32, @intCast((k + 1) * 2 * 64)) and t.width > 0);
            if (round == 0) at_300[k] = t;
            if (round == 2) try testing.expectEqual(at_300[k], t);
        }
    }
}

test "page: a scroll container sized as it is laid out keeps its margins - laid out at its widest to see whether its bar shows, it lost them: floats shrunk to fit side by side, their margins between (overflow-area-003), a block its min-content least width in from its own (fieldset-max-block-size)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .f { float: left; overflow: auto; height: 60px; padding: 10px; margin: 8px; display: flex }</style>
        \\<div><div class=f id=a></div> <div class=f id=b><div style="width: 10px; height: 10px"></div></div></div>
        \\<div id=s style="overflow: auto; max-height: 40px; margin: 16px; width: 100px; min-width: min-content; clear: both"><div>foo</div><div>foo</div><div>foo</div></div>
    , 400, 200);
    defer laid.deinit();
    const a = try laid.rectOf("a");
    const b = try laid.rectOf("b");
    try testing.expectEqual([4]i32{ 8, 8, 20, 80 }, a);
    try testing.expectEqual([4]i32{ 44, 8, 30, 80 }, b);
    try testing.expectEqual(@as(i32, 16), (try laid.rectOf("s"))[0]);
}

test "a page painted again (html.library 1.19): what changed found from the items of the boxes given new styles - a block in an inline box faded, a stacking context drawn in the inline box's group of its own, all of it in what changed" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #sp { opacity: 0.8 } #sp:hover { opacity: 0.3 }</style>
        \\<span id=sp>A<div style="height: 8px; background: #0000FF; position: relative; z-index: 1"></div>C</span><div style="height: 2000px"></div>
    , 100, 100);
    defer laid.deinit();
    // The block across the page, not the inline box's letters alone.
    try expectChanged(&laid, "sp", .{ 0, 100 });
}

test "a page painted again (html.library 1.19): a box turned that had no turn - drawn in a group of its own only then -, what it holds as far as it reaches unturned in what changed, as the group comes and as it goes" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #bar { width: 90px; height: 6px; margin: 30px 5px; transform: rotate(0deg) } #bar:hover { transform: rotate(45deg) }</style>
        \\<div id=bar><div style="height: 6px; background: #AA00AA"></div></div><div style="height: 2000px"></div>
    , 100, 100);
    defer laid.deinit();
    try expectChanged(&laid, "bar", .{ 5, 95 });
}

/// `id` hovered and left, each painted again: what changed a part
/// reaching across from `across[0]` to `across[1]` at least.
fn expectChanged(laid: *Laid, id: []const u8, across: [2]i32) !void {
    for ([_]u32{ state_bits.HTMLSTATE_HOVER, 0 }) |set| {
        try testing.expect(try laid.page.setState(byId(laid, id), state_bits.HTMLSTATE_HOVER, set));
        try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
        const part = switch (laid.page.changed) {
            .part => |p| p,
            else => return error.TestUnexpectedResult,
        };
        testing.expect(part[0] <= across[0] and part[2] >= across[1]) catch |e| {
            std.debug.print("#{s} hovered {d}: damaged {any}\n", .{ id, set, part });
            return e;
        };
    }
}

test "a page painted again (html.library 1.20): a state that changes an opacity or a transform alone sets the box's own group in the display list as it is, not painting the page - the list as a page laid out so paints it, what changed where the group landed and lands, in a group that does something as far as that lands" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #t { width: 40px; height: 20px; margin: 20px; background: #00AA00; transform: rotate(10deg) } #t:hover { transform: rotate(40deg) }
        \\#o { height: 10px; background: #0000FF; opacity: 0.8 } #o:hover { opacity: 0.3 }
        \\#w { opacity: 0.9 } #in { height: 10px; background: #FF0000; transform: translateX(5px) } #in:hover { transform: translateX(30px) scale(1.5) }</style>
        \\<div id=t>A</div><div id=o>B</div><div id=w><div id=in>C</div></div><div style="height: 500px"></div>
    , 100, 100);
    defer laid.deinit();
    for ([_][]const u8{ "t", "o", "in" }) |id| {
        for ([_]u32{ state_bits.HTMLSTATE_HOVER, 0 }) |set| try expectSetInPlace(&laid, id, set);
    }
}

test "a page painted again (html.library 1.20): a turn from none - no group of its own drawn before - and an opacity with a colour painted again; a frame of an animation that turns a box sets its group as it is" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #z { height: 10px; background: #00AA00; transform: rotate(0deg) } #z:hover { transform: rotate(30deg) }
        \\#c { height: 10px; background: #0000FF; opacity: 0.8 } #c:hover { opacity: 0.3; background: #FF0000 }
        \\@keyframes spin { to { transform: rotate(360deg) } } #s { width: 20px; height: 20px; background: #000000; animation: spin 1s linear infinite }</style>
        \\<div id=z>A</div><div id=c>B</div><div id=s></div><div style="height: 500px"></div>
    , 100, 100);
    defer laid.deinit();
    var clock = TestClock{};
    laid.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    for ([_][]const u8{ "z", "c" }) |id| {
        try testing.expect(try laid.page.setState(byId(&laid, id), state_bits.HTMLSTATE_HOVER, state_bits.HTMLSTATE_HOVER));
        try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
        try testing.expectEqual(@as(usize, 0), laid.page.moves.count);
        try testing.expect(laid.page.changed == .part);
    }
    clock.t = 0.25;
    try laid.page.layOut(100, 100);
    clock.t = 0.5;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
    try testing.expectEqual(@as(usize, 1), laid.page.moves.count);
    try testing.expect(laid.page.changed == .part);
}

/// `id` given `:hover` as `set` says: painted again with its own group
/// set as it is, the display list as long as it was; the same list, item
/// by item, and the same groups as the page laid out again whole draws;
/// what changed a part.
fn expectSetInPlace(laid: *Laid, id: []const u8, set: u32) !void {
    const len = laid.page.display.len;
    try testing.expect(try laid.page.setState(byId(laid, id), state_bits.HTMLSTATE_HOVER, set));
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
    testing.expect(laid.page.moves.count > 0) catch |e| {
        std.debug.print("#{s} hovered {d}: painted again\n", .{ id, set });
        return e;
    };
    try testing.expectEqual(len, laid.page.display.len);
    const changed = switch (laid.page.changed) {
        .part => |p| p,
        else => return error.TestUnexpectedResult,
    };
    try testing.expect(changed[3] > changed[1] and changed[3] - changed[1] < 200);
    // What it set, kept, held against the page laid out again whole.
    const Kept = struct { kind: paint.Kind, at: [4]i32, opacity: f32, matrix: ?vector.Matrix };
    const kept = try testing.allocator.alloc(Kept, len);
    defer testing.allocator.free(kept);
    for (laid.page.display.items(), kept) |item, *k| {
        k.* = .{ .kind = item.kind, .at = .{ item.x, item.y, item.width, item.height }, .opacity = 1, .matrix = null };
        if (item.kind == .group) {
            const g = laid.page.fx.effects.items()[item.effect].group;
            k.opacity = g.opacity;
            k.matrix = g.matrix;
        }
    }
    try laid.page.layOut(100, 100);
    try testing.expectEqual(len, laid.page.display.len);
    for (laid.page.display.items(), kept, 0..) |item, k, i| {
        testing.expect(item.kind == k.kind and std.meta.eql(k.at, [4]i32{ item.x, item.y, item.width, item.height })) catch |e| {
            std.debug.print("#{s} hovered {d}: item {d} is {s}, laid out again {s}\n", .{ id, set, i, @tagName(k.kind), @tagName(item.kind) });
            return e;
        };
        if (item.kind != .group) continue;
        const g = laid.page.fx.effects.items()[item.effect].group;
        testing.expect(g.opacity == k.opacity and std.meta.eql(g.matrix, k.matrix)) catch |e| {
            std.debug.print("#{s} hovered {d}: group {d} set to {d} {any}, laid out again {d} {any}\n", .{ id, set, i, k.opacity, k.matrix, g.opacity, g.matrix });
            return e;
        };
    }
}

test "a page drawn in parts (html.library 1.20): a box whose animation turns it is drawn apart, as a layer that moves (Layers.moving) - what is drawn after it where it lands over it, in the viewport's part -; a frame that turns it moves it alone (moved_apart); one in a box that scrolls is too - what is drawn after it in that box over it where it is there, at any scroll, what is drawn after the box where the box is -, one that holds a box that scrolls is not" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes spin { from { transform: rotate(10deg) } to { transform: rotate(370deg) } }
        \\#s { width: 20px; height: 20px; margin: 10px; background: #000000; animation: spin 1s linear infinite }
        \\#over { position: relative; height: 10px; margin-top: -25px; background: #FF0000 } #far { height: 10px; margin-top: 60px; background: #00FF00 } #far:hover { background: #0000FF }</style>
        \\<div id=s>A</div><div id=over></div><div id=far>B</div><div style="height: 500px"></div>
    , 100, 100);
    defer laid.deinit();
    var clock = TestClock{};
    laid.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    clock.t = 0.1;
    try laid.page.layOut(100, 100);
    // Two frames: the first finds it running, the next moves it alone.
    for ([_]f64{ 0.2, 0.3, 0.4 }, 0..) |t, i| {
        clock.t = t;
        try testing.expect(try laid.page.animate() > 0);
        try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
        if (i > 0) try testing.expect(laid.page.moved_apart);
    }
    const layers = &laid.page.layers;
    try testing.expect(layers.apart);
    try testing.expectEqual(@as(u32, 1), layers.moving_count);
    const items = laid.page.display.items();
    const s = layers.moving[0];
    try testing.expectEqual(paint.Kind.group, items[s[0]].kind);
    try testing.expectEqual(paint.Kind.ungroup, items[s[1] - 1].kind);
    try testing.expect(items[s[0]].box.node == byId(&laid, "s"));
    // What is drawn after it where it lands - the red strip over its
    // corner - is drawn over it; the green one far below it is not.
    var above = paint.AboveWalk{ .layers = layers };
    var red = false;
    var green = false;
    for (items, 0..) |item, index| {
        if (!paint.draws(item.kind) or item.box.node == null) continue;
        const in_above = above.holds(index);
        if (item.box.node == byId(&laid, "over")) red = in_above;
        if (item.box.node == byId(&laid, "far")) green = green or in_above;
    }
    try testing.expect(red);
    try testing.expect(!green);
    // A hover elsewhere that paints the page again: not moved alone.
    try testing.expect(try laid.page.setState(byId(&laid, "far"), state_bits.HTMLSTATE_HOVER, state_bits.HTMLSTATE_HOVER));
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
    try testing.expect(!laid.page.moved_apart);

    // In a box that scrolls: drawn apart too. What is drawn after it in
    // that box - which scrolls with it - is over it where it is there:
    // the red strip over its corner, not the green one below it, though
    // each is positioned, drawn in the box's shifts opened again; what is
    // drawn after the box, where the box is - the blue badge over its
    // top -, at any scroll; the cyan strip past the box is not.
    var inner: Laid = undefined;
    try inner.init(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes spin { from { transform: rotate(10deg) } to { transform: rotate(370deg) } }
        \\#box { height: 40px; overflow: auto } #in { width: 10px; height: 10px; margin: 5px; background: #000000; animation: spin 1s linear infinite }
        \\#below { position: relative; height: 10px; margin-top: 30px; background: #00FF00 } #near { position: relative; top: -52px; height: 6px; background: #FF0000 }
        \\#badge { position: relative; top: -40px; height: 5px; background: #0000FF } #past { height: 10px; background: #00FFFF } #later { position: relative; height: 10px; background: #808080 }</style>
        \\<div id=box><div id=in></div><div id=below></div><div id=near></div><div id=later></div><div style="height: 100px"></div></div>
        \\<div id=badge></div><div id=past></div><div style="height: 500px"></div>
    , 100, 100);
    defer inner.deinit();
    inner.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    clock.t = 0.1;
    try inner.page.layOut(100, 100);
    for ([_]f64{ 0.2, 0.3, 0.4 }, 0..) |t, i| {
        clock.t = t;
        try testing.expect(try inner.page.animate() > 0);
        try testing.expectEqual(page_mod.Redrawn.painted, inner.page.redrawn);
        if (i > 0) try testing.expect(inner.page.moved_apart);
        // The box scrolled between frames: what is drawn apart, and over
        // it, is the same at any scroll.
        if (i == 1) try testing.expect(try inner.page.scrollNode(byId(&inner, "box"), 0, 20 * 64) != null);
    }
    const inner_layers = &inner.page.layers;
    try testing.expect(inner_layers.apart);
    try testing.expectEqual(@as(u32, 1), inner_layers.moving_count);
    const inner_items = inner.page.display.items();
    try testing.expect(inner_items[inner_layers.moving[0][0]].box.node == byId(&inner, "in"));
    var inner_above = paint.AboveWalk{ .layers = inner_layers };
    var seen = [5]bool{ false, false, false, false, false };
    var over = [5]bool{ false, false, false, false, false };
    for (inner_items, 0..) |item, index| {
        if (!paint.draws(item.kind) or item.box.node == null) continue;
        const in_above = inner_above.holds(index);
        for ([_][]const u8{ "near", "below", "later", "badge", "past" }, 0..) |name, k| {
            if (item.box.node != byId(&inner, name)) continue;
            seen[k] = true;
            over[k] = over[k] or in_above;
        }
    }
    try testing.expectEqual([5]bool{ true, true, true, true, true }, seen);
    // The grey strip after the red one in the box is over neither where
    // it is there - wherever the box puts the red one on the page.
    try testing.expectEqual([5]bool{ true, false, false, true, false }, over);

    // Holding a box that scrolls: in the page's part, and a frame that
    // turns it moves what is not drawn apart.
    var other: Laid = undefined;
    try other.init(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes spin { from { transform: rotate(10deg) } to { transform: rotate(370deg) } }
        \\#holds { width: 10px; height: 10px; animation: spin 1s linear infinite } #scrolls { height: 10px; overflow: auto }</style>
        \\<div id=holds><div id=scrolls><div style="height: 50px"></div></div></div><div style="height: 500px"></div>
    , 100, 100);
    defer other.deinit();
    other.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    clock.t = 0.1;
    try other.page.layOut(100, 100);
    for ([_]f64{ 0.2, 0.3 }) |t| {
        clock.t = t;
        try testing.expect(try other.page.animate() > 0);
        try testing.expectEqual(page_mod.Redrawn.painted, other.page.redrawn);
        try testing.expect(!other.page.moved_apart);
        try testing.expectEqual(@as(u32, 0), other.page.layers.moving_count);
    }

    // Where what is drawn after it, where the box that scrolls it may
    // take it, is more than the viewport's part holds - seventy squares
    // over the box, each after a strip that is not -, it is not drawn
    // apart: the page is drawn in parts as without it.
    var source: std.ArrayList(u8) = .empty;
    defer source.deinit(testing.allocator);
    try source.appendSlice(testing.allocator,
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes spin { from { transform: rotate(10deg) } to { transform: rotate(370deg) } }
        \\#box { height: 40px; overflow: auto } #in { width: 10px; height: 10px; background: #000000; animation: spin 1s linear infinite }
        \\.o { position: absolute; left: 0; top: 0; width: 5px; height: 5px; background: #FF0000 } .n { position: relative; height: 2px; background: #00FF00 }</style>
        \\<div id=box><div id=in></div><div style="height: 100px"></div></div>
    );
    for (0..70) |_| try source.appendSlice(testing.allocator, "<div class=o></div><div class=n></div>");
    var many: Laid = undefined;
    try many.init(source.items, 100, 100);
    defer many.deinit();
    many.page.options.seconds = .{ .context = &clock, .now = TestClock.now };
    clock.t = 0.1;
    try many.page.layOut(100, 100);
    for ([_]f64{ 0.2, 0.3 }) |t| {
        clock.t = t;
        try testing.expect(try many.page.animate() > 0);
        try testing.expect(many.page.layers.apart);
        try testing.expectEqual(@as(u32, 0), many.page.layers.moving_count);
    }
}

/// The group a box's own effects open in the display list.
fn groupOf(laid: *Laid, id: []const u8) ?fx_mod.Group {
    const node = byId(laid, id);
    for (laid.page.display.items()) |item| {
        if (item.kind == .group and item.box.node == node) return laid.page.fx.effects.items()[item.effect].group;
    }
    return null;
}

test "a page drawn in parts (html.library 1.20): a page that filters what is under a box in what scrolls - GitHub's buttons of frosted glass - is drawn in parts, its page's part as far round as the filter reads (Layers.reach); a group that keeps a blend to itself is a layer of its own (fx.Group.isolates), one around what is bound that keeps nothing is none; what reads in what is bound draws the page whole" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #wrap { isolation: isolate } #head { position: fixed; top: 0; width: 100px; height: 10px; background: #FFFFFF }
        \\#glass { width: 20px; height: 20px; margin-top: 20px; backdrop-filter: blur(4px) } #iso { isolation: isolate } #mix { width: 10px; height: 10px; background: #FF0000; mix-blend-mode: multiply }</style>
        \\<div id=wrap><div id=glass></div><div id=iso><div id=mix></div></div><div style="height: 500px"></div><div id=head></div></div>
    , 100, 100);
    defer laid.deinit();
    try testing.expect(laid.page.fx.backdrops);
    const layers = &laid.page.layers;
    try testing.expect(layers.apart);
    try testing.expect(layers.bound);
    try testing.expect(layers.reach >= 4);
    const wrap = groupOf(&laid, "wrap").?;
    try testing.expect(!wrap.isolates);
    try testing.expect(fx_mod.drawnBare(wrap, true));
    const iso = groupOf(&laid, "iso").?;
    try testing.expect(iso.isolates);
    try testing.expect(!fx_mod.drawnBare(iso, true));

    var held: Laid = undefined;
    try held.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #head { position: fixed; top: 0; width: 100px; height: 30px; background: #FFFFFF }
        \\#glass { width: 20px; height: 20px; backdrop-filter: blur(4px) }</style>
        \\<div id=head><div id=glass></div></div><div style="height: 500px"></div>
    , 100, 100);
    defer held.deinit();
    try testing.expect(held.page.fx.backdrops);
    try testing.expect(!held.page.layers.apart);
}

test "a page drawn in parts: the page's part drawn round a piece only where what reads what is under it lands (Layers.readers) - anywhere where it is in a group that moves what it holds" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #head { position: fixed; top: 0; width: 100px; height: 10px; background: #FFFFFF }
        \\#glass { width: 20px; height: 20px; margin-top: 20px; backdrop-filter: blur(4px) } #iso { isolation: isolate; margin-top: 300px }
        \\#mix { width: 10px; height: 10px; background: #FF0000; mix-blend-mode: multiply }</style>
        \\<div id=glass></div><div id=iso><div id=mix></div></div><div style="height: 500px"></div><div id=head></div>
    , 100, 100);
    defer laid.deinit();
    const layers = &laid.page.layers;
    try testing.expect(layers.apart);
    try testing.expect(layers.reach >= 4);
    // The glass at 20 to 40 down, the box that blends at 340 to 350.
    try testing.expect(layers.readsIn(.{ 0, 0, 100, 30 }));
    try testing.expect(layers.readsIn(.{ 0, 300, 100, 400 }));
    try testing.expect(!layers.readsIn(.{ 0, 100, 100, 200 }));
    try testing.expect(!layers.readsIn(.{ 0, 400, 100, 500 }));

    var turned: Laid = undefined;
    try turned.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #head { position: fixed; top: 0; width: 100px; height: 10px; background: #FFFFFF }
        \\#turn { transform: translateY(300px) } #glass { width: 20px; height: 20px; backdrop-filter: blur(4px) }</style>
        \\<div id=turn><div id=glass></div></div><div style="height: 500px"></div><div id=head></div>
    , 100, 100);
    defer turned.deinit();
    try testing.expect(turned.page.layers.apart);
    try testing.expect(turned.page.layers.readsIn(.{ 0, 400, 100, 500 }));
}

test "states styled again (E50): an element's boxes and items of lines found without walking every box - a link over lines, a list item's marker, an inline box a block splits; found again after each layout, a first line's style laid out" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } .n { width: 80px } a:hover { color: red; background: yellow } li:hover::marker { color: green }
        \\#sp { color: blue } #sp:hover { color: red; outline: 1px solid } .fl::first-line { color: black } .fl:hover { background: yellow }
        \\</style>
        \\<p class=n>Some <a id=a href=#>link that goes over lines</a> text</p>
        \\<ul><li id=li>item</li></ul>
        \\<span id=sp>A<div>block</div>C</span>
        \\<p class=fl id=fl>first line</p>
    ;
    var laid: Laid = undefined;
    try laid.init(html, 400, 300);
    defer laid.deinit();
    var whole: Laid = undefined;
    try whole.init(html, 400, 300);
    defer whole.deinit();
    const hover = state_bits.HTMLSTATE_HOVER;
    try expectRestyled(&laid, &whole, "a", hover, hover, .painted);
    try testing.expect(laid.page.owned.made);
    try expectRestyled(&laid, &whole, "li", hover, hover, .painted);
    try expectRestyled(&laid, &whole, "sp", hover, hover, .painted);
    // An element whose first line has a style of its own: laid out
    // again as it is hovered and as it is left, what was found of the
    // boxes given back each time; found again by the next restyle.
    try expectRestyled(&laid, &whole, "fl", hover, hover, .laid_out);
    try testing.expect(!laid.page.owned.made);
    try expectRestyled(&laid, &whole, "a", hover, hover, .laid_out);
    try testing.expect(!laid.page.owned.made);
    try expectRestyled(&laid, &whole, "li", hover, hover, .painted);
    try testing.expect(laid.page.owned.made);
    try expectRestyled(&laid, &whole, "a", hover, hover, .painted);
    try expectRestyled(&laid, &whole, "a", hover, 0, .painted);
}

test "3D transforms (html.library 1.21, row 16): a box turned about y under its parent's perspective is seen through a 3 by 3 transform, its near edge taller; with no perspective it is a 2D transform, narrower; a perspective() in its own transform likewise; one turned away with backface-visibility: hidden is not drawn" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .scene { width: 100px; height: 100px; perspective: 200px } .box { width: 100px; height: 100px; background: #FF0000 }
        \\#y { transform: rotateY(40deg) } #flat { transform: rotateY(60deg) } #own { transform: perspective(200px) rotateX(30deg) } #away { transform: rotateY(180deg); backface-visibility: hidden } #shown { transform: rotateY(180deg) }</style>
        \\<div class=scene><div class=box id=y></div></div><div><div class=box id=flat></div></div><div><div class=box id=own></div></div>
        \\<div class=scene><div class=box id=away></div></div><div class=scene><div class=box id=shown></div></div>
    , 400, 600);
    defer laid.deinit();
    const y = groupOf(&laid, "y").?;
    try testing.expect(y.matrix == null);
    const p = y.seen.?;
    // Turned about its middle: its left edge towards the eye, taller
    // than its right, which is farther off.
    const tl = p.apply(.{ .x = 0, .y = 0 }).?;
    const bl = p.apply(.{ .x = 0, .y = 100 }).?;
    const tr = p.apply(.{ .x = 100, .y = 0 }).?;
    const br = p.apply(.{ .x = 100, .y = 100 }).?;
    try testing.expect(bl.y - tl.y > br.y - tr.y + 1);
    try testing.expect(tr.x - tl.x < 100);
    // Where it lands: narrower than the box, and taller at its near edge.
    const lands = fx_mod.landing(y, .{ 0, 0, 100, 100 });
    try testing.expect(lands[2] - lands[0] < 100);
    try testing.expect(lands[1] < 0 or lands[3] > 100);
    // No perspective: an orthographic turn, half as wide.
    const flat = groupOf(&laid, "flat").?;
    try testing.expect(flat.seen == null);
    const m = flat.matrix.?;
    try testing.expectApproxEqAbs(@as(f32, 0.5), m.a, 1e-4);
    // perspective() in the box's own transform.
    try testing.expect(groupOf(&laid, "own").?.seen != null);
    // Turned away: not drawn, landing nowhere; without hidden, its back
    // seen mirrored.
    const away = groupOf(&laid, "away").?;
    try testing.expect(away.turned_away);
    try testing.expectEqual(fx_mod.Span{ 0, 0, 0, 0 }, fx_mod.landing(away, .{ 0, 0, 100, 100 }));
    try testing.expect(!groupOf(&laid, "shown").?.turned_away);
}

test "3D transforms (html.library 1.21): a 3D rendering context - transform-style: preserve-3d - holds its boxes as planes, each with its transform there; one that a grouping property flattens (opacity, overflow) holds none" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .scene { perspective: 400px } .card { width: 100px; height: 100px; position: relative; transform-style: preserve-3d; transform: rotateY(30deg) }
        \\.face { position: absolute; inset: 0; backface-visibility: hidden } #back { transform: rotateY(180deg) } #faded { opacity: 0.5 } #cut { overflow: hidden }</style>
        \\<div class=scene><div class=card id=card><div class=face id=front></div><div class=face id=back></div></div></div>
        \\<div class=scene><div class=card id=faded><div class=face id=f2 style="transform: rotateY(10deg)"></div></div></div>
        \\<div class=scene><div class=card id=cut><div class=face id=f3 style="transform: rotateY(10deg)"></div></div></div>
    , 400, 600);
    defer laid.deinit();
    const store = &laid.page.fx;
    const card = store.spaceOf(groupOf(&laid, "card").?).?;
    try testing.expect(card.root);
    // Its own transform from its corner: the scene's perspective in it.
    try testing.expect(card.m[3] != 0 or card.m[11] != 0);
    // The face that turns is a plane, turned away where hidden; the one
    // that does not turn is drawn on the card's own plane.
    const back = store.spaceOf(groupOf(&laid, "back").?).?;
    try testing.expect(!back.root);
    try testing.expect(back.hidden_back);
    // Flattened: the card's faces drawn flat into it, the card a box seen
    // with depth itself.
    const faded = groupOf(&laid, "faded").?;
    try testing.expect(store.spaceOf(faded) == null);
    try testing.expect(faded.seen != null);
    try testing.expect(store.spaceOf(groupOf(&laid, "f2").?) == null);
    try testing.expect(store.spaceOf(groupOf(&laid, "cut").?) == null);
}

test "vertical-rl (row 17): blocks laid out from the right, each as high as the viewport where its height is auto, margins collapsing between them; vertical-lr from the left" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>html { writing-mode: vertical-rl } body { margin: 0 } div { width: 50px }
        \\#a { height: 100px; margin-left: 20px } #b { margin-right: 30px }</style>
        \\<body id=body><div id=a></div><div id=b></div></body>
    , 400, 300);
    defer laid.deinit();
    // The first block at the right, 100 pixels down; the second as high
    // as the body, 30 pixels left of the first - the margins between
    // them collapsed.
    try expectRect(&laid, "a", .{ 350, 0, 50, 100 });
    try expectRect(&laid, "b", .{ 270, 0, 50, 300 });
    try expectRect(&laid, "body", .{ 270, 0, 130, 300 });
    try testing.expectEqual(@as(i32, 400 * 64), laid.page.width);

    var lr: Laid = undefined;
    try lr.init(
        \\<!DOCTYPE html><style>html { writing-mode: vertical-lr } body { margin: 0 } div { width: 50px }
        \\#a { height: 100px; margin-left: 20px } #b { margin-right: 30px }</style>
        \\<body id=body><div id=a></div><div id=b></div></body>
    , 400, 300);
    defer lr.deinit();
    // The left margins are the block-start ones now: the first block's
    // collapsed with the body's, the second's right one at its end.
    try expectRect(&lr, "a", .{ 20, 0, 50, 100 });
    try expectRect(&lr, "b", .{ 70, 0, 50, 300 });
    try expectRect(&lr, "body", .{ 20, 0, 100, 300 });
}

test "vertical-rl (row 17): a float at the line-left end is at the top, the block beside it below it; one cleared after it to its left; a table's columns down and its rows from the right" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>html { writing-mode: vertical-rl } body { margin: 0 } #f { float: left; width: 40px; height: 60px }
        \\#beside { width: 20px; overflow: hidden } #below { clear: both; width: 30px; height: 10px }
        \\table { border-spacing: 0 } td { padding: 0; width: 10px; height: 20px }</style>
        \\<body><div id=f></div><div id=beside></div><div id=below></div>
        \\<table id=t><tr><td id=a><td id=b></tr><tr><td id=c><td id=d></tr></table></body>
    , 400, 300);
    defer laid.deinit();
    // `float: left` is line-left: the top. The flow root beside it begins
    // below it; the cleared block left of the float.
    try expectRect(&laid, "f", .{ 360, 0, 40, 60 });
    try expectRect(&laid, "beside", .{ 380, 60, 20, 240 });
    try expectRect(&laid, "below", .{ 330, 0, 30, 10 });
    // A row is a column of the page, the first at the right; a row's
    // cells go down it. A cell's width is still across.
    try expectRect(&laid, "a", .{ 320, 0, 10, 20 });
    try expectRect(&laid, "b", .{ 320, 20, 10, 20 });
    try expectRect(&laid, "c", .{ 310, 0, 10, 20 });
    try expectRect(&laid, "d", .{ 310, 20, 10, 20 });
    try expectRect(&laid, "t", .{ 310, 0, 20, 40 });
}

test "vertical-rl (row 17): <body>'s writing mode is the page's, not a contained root's; a column set's columns down the page; a box of the other vertical mode starts at its own side" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { writing-mode: vertical-rl; margin: 0 } div { width: 50px }
        \\#cols { columns: 3; height: 90px } #cols div { width: 10px } #lr { writing-mode: vertical-lr; width: 100px } #lr div { width: 30px }</style>
        \\<body><div id=a></div><div id=cols><div id=c1></div><div id=c2></div></div>
        \\<div id=lr><div id=l1></div><div id=l2></div></div></body>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "a", .{ 350, 0, 50, 300 });
    // Three columns down the set, 19 1/3 high, balanced 6 2/3 wide as
    // Chrome balances them (1.38; one column before): each block found
    // where it begins, c2 in the second column, its right edge 3 1/3
    // left of the set's.
    try expectRect(&laid, "c1", .{ 340, 0, 10, 19 });
    try expectRect(&laid, "c2", .{ 336, 35, 10, 19 });
    // vertical-lr in vertical-rl: its blocks from its left.
    try expectRect(&laid, "lr", .{ 200, 0, 100, 300 });
    try expectRect(&laid, "l1", .{ 200, 0, 30, 300 });
    try expectRect(&laid, "l2", .{ 230, 0, 30, 300 });

    var contained: Laid = undefined;
    try contained.init(
        \\<!DOCTYPE html><style>html { contain: paint } body { writing-mode: vertical-rl; margin: 0; width: 50px }</style>
        \\<body id=body></body>
    , 400, 300);
    defer contained.deinit();
    // The root's writing mode stays the page's: the body at its left.
    try expectRect(&contained, "body", .{ 0, 0, 50, 0 });
}

test "vertical-rl (row 17): a page wider than the viewport is shown from its right end, and scrolls back to its left (html.library 1.25's PageSize and NodeScroll); a scroller's origin is at its right" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>html { writing-mode: vertical-rl } body { margin: 0 } .b { width: 200px }
        \\#s { width: 100px; height: 100px; overflow: hidden } #in { width: 300px; height: 50px }</style>
        \\<body><div class=b id=first></div><div class=b></div><div class=b id=last></div>
        \\<div id=s><div id=in></div></div></body>
    , 400, 300);
    defer laid.deinit();
    // 700 pixels wide in a viewport of 400: moved right by 300, its
    // coordinates from its left end, the view at the right end.
    try testing.expectEqual(@as(i32, 700 * 64), laid.page.width);
    try expectRect(&laid, "first", .{ 500, 0, 200, 300 });
    try expectRect(&laid, "s", .{ 0, 0, 100, 100 });
    const doc = laid.doc.public.node;
    const view = laid.page.nodeScroll(null).?;
    try testing.expectEqual(@as(i32, 300 * 64), view.x);
    // The scroller's content reaches 200 pixels left of it: its origin
    // there, scrolled to its right end.
    const s = tree.findId(doc, "s").?;
    const state = laid.page.nodeScroll(s).?;
    try testing.expectEqual(@as(i32, 300 * 64), state.width);
    try testing.expectEqual(@as(i32, 200 * 64), state.x);
    try testing.expectEqual(@as(i32, 200 * 64), state.most_x);
    try expectRect(&laid, "in", .{ 0, 0, 300, 50 });
}

test "vertical-rl (row 17): a vertical-lr root in a page that <body> makes vertical-rl is laid out at the right, its content from its left padding" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>html { writing-mode: vertical-lr; padding-left: 10px } body { writing-mode: vertical-rl; margin: 0; width: 50px }</style>
        \\<body id=body></body>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "body", .{ 350, 0, 50, 300 });
}

test "the canvas reaches as far as the page does, past a root as high as the viewport (1.26)" {
    // Wikipedia's: the root and the body as high as the viewport, the
    // page going on past them. The canvas - its ground and the body's
    // colour it took - as large as the page, not as the root.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>html, body { height: 100%; margin: 0 } body { background-color: #f8f9fa } div { height: 500px; margin: 0 20px; background: white }</style><body><div></div>
    , 100, 100);
    defer laid.deinit();
    const items = laid.page.display.items();
    try testing.expect(laid.page.height >= 500 * seam.unit);
    try testing.expectEqual(paint.Kind.rect, items[0].kind);
    try testing.expectEqual(laid.page.width, items[0].width);
    try testing.expectEqual(laid.page.height, items[0].height);
    try testing.expectEqual(paint.Kind.rect, items[1].kind);
    try testing.expectEqual(@as(u32, 0xFFF8F9FA), items[1].colour);
    try testing.expectEqual(laid.page.width, items[1].width);
    try testing.expectEqual(laid.page.height, items[1].height);
}

test "a line breaks between two boxes that do not wrap in one that does, as the box both are in says" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px } span { white-space: nowrap }</style>
        \\<div style="width: 28px"><span id=a>一二</span><span id=b>三四</span></div>
        \\<div style="width: 28px; white-space: nowrap"><span>一二</span><span id=c>三四</span></div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "a", .{ 0, 0, 16, 16 });
    try expectRect(&laid, "b", .{ 0, 16, 16, 16 });
    // In a block that does not wrap, the two on one line.
    try expectRect(&laid, "c", .{ 16, 32, 16, 16 });
}

// Ruby (row 17's D, `page/ruby.zig`): the test font's characters are half
// their size across - 8 pixels at 16, 4 at an annotation's 8 -, its
// ascent 13 pixels at 16 and its descent 3.

test "ruby (row 17): an annotation over its base, or under it, as wide as the base, the line grown by it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px }</style>
        \\<div id=d><ruby>abcd<rt id=t>xy</rt></ruby>e</div>
        \\<div id=u style="ruby-position: under"><ruby>abcd<rt id=v>xy</rt></ruby></div>
    , 400, 300);
    defer laid.deinit();
    // Over the base's content area, 13 pixels over its baseline: the line
    // 8 pixels taller, 24 high, the annotation 8 high at its top, as wide
    // as the base.
    try expectRect(&laid, "t", .{ 0, 0, 32, 8 });
    try expectRect(&laid, "d", .{ 0, 0, 400, 24 });
    // Under it, 3 pixels under its baseline.
    try expectRect(&laid, "u", .{ 0, 24, 400, 24 });
    try expectRect(&laid, "v", .{ 0, 40, 32, 8 });
}

test "ruby (row 17): a wider annotation's room shared out by ruby-align, and hung over the text beside it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px }</style>
        \\<div><span id=p>p</span><ruby><rb id=b>a</rb><rt id=t>wxyz</rt></ruby><span id=n>n</span></div>
        \\<div style="ruby-align: start"><ruby><rb id=b2>a</rb><rt id=t2>wxyz</rt></ruby><span id=n2>n</span></div>
        \\<div style="ruby-align: space-between"><ruby><rb id=b3>一二</rb><rt id=t3>wxyzwxyz</rt></ruby></div>
    , 400, 300);
    defer laid.deinit();
    // 8 pixels left past the base: 4 at each end for space-around, a base
    // with no place to widen centred; each end hangs over the text beside
    // it by half the annotation's size.
    try expectRect(&laid, "p", .{ 0, 8, 8, 16 });
    try expectRect(&laid, "t", .{ 4, 0, 16, 8 });
    try expectRect(&laid, "b", .{ 8, 8, 8, 16 });
    try expectRect(&laid, "n", .{ 16, 8, 8, 16 });
    // All 8 at the end for start, 4 of them over the text after it.
    try expectRect(&laid, "t2", .{ 0, 24, 16, 8 });
    try expectRect(&laid, "b2", .{ 0, 32, 8, 16 });
    try expectRect(&laid, "n2", .{ 12, 32, 8, 16 });
    // space-between: the 16 pixels between the two ideographs.
    try expectRect(&laid, "t3", .{ 0, 48, 32, 8 });
    try expectRect(&laid, "b3", .{ 0, 56, 32, 16 });
}

test "ruby (row 17): no line breaks inside a pair, one may between pairs" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px }</style>
        \\<div style="width: 28px"><ruby><rb id=b1>一二</rb><rt>x</rt><rb id=b2>三四</rb><rt id=t2>y</rt></ruby></div>
    , 400, 300);
    defer laid.deinit();
    // Three ideographs would fit the first line: the second pair goes
    // whole to the next.
    try expectRect(&laid, "b1", .{ 0, 8, 16, 16 });
    try expectRect(&laid, "b2", .{ 0, 32, 16, 16 });
    try expectRect(&laid, "t2", .{ 0, 24, 16, 8 });
}

test "ruby (row 17): bases and annotations paired in order; an rtc, and an rt out of a ruby, inline as Chrome 159 has them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px } rb { display: ruby-base }</style>
        \\<div><ruby>a<rb>b</rb><rt id=t1>x</rt><rt id=t2>y</rt></ruby></div>
        \\<div><ruby><rb>a</rb><rb>b</rb><rtc id=s>xyz</rtc></ruby></div>
        \\<div><rt id=o>x</rt>b</div>
        \\<div><ruby><div id=blk>a</div><rt>x</rt></ruby></div>
    , 400, 300);
    defer laid.deinit();
    // The rb inline - `display: ruby-base` read as Chrome 159 reads it,
    // not at all (css.library 1.35) -: the first rt over the base "ab",
    // the second over an empty one after it.
    try expectRect(&laid, "t1", .{ 0, 0, 16, 8 });
    try expectRect(&laid, "t2", .{ 16, 0, 4, 8 });
    // An rtc inline, its text of the ruby's size (1.64).
    try expectRect(&laid, "s", .{ 16, 24, 24, 16 });
    // An rt out of a ruby inline too.
    try expectRect(&laid, "o", .{ 0, 40, 8, 16 });
    // A block in a ruby an inline block, as wide as what it holds.
    try expectRect(&laid, "blk", .{ 0, 64, 8, 16 });
}

test "ruby (row 17): an rp hidden, the page's text the base's then the annotation's, an annotation hit" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px }</style>
        \\<div id=d><ruby>漢<rp id=rp>(</rp><rt id=t>kan</rt><rp>)</rp></ruby>字</div>
    , 400, 300);
    defer laid.deinit();
    try testing.expect(laid.page.nodeBox(byId(&laid, "rp")) == null);
    try expectRect(&laid, "t", .{ 0, 0, 12, 8 });
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{}, .{}, &out);
    try testing.expectEqualStrings("漢kan字", out.items());
    const hit = laid.page.hit(6 * 64, 4 * 64).?;
    try testing.expectEqual(@as(?*const Node, byId(&laid, "t")), hit.node);
    try testing.expectEqual(@as(?*const Node, byId(&laid, "t").first.?), hit.place.node);
}

test "ruby (row 17): a ruby as wide as its widest annotation for min-content and max-content" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px } div { width: min-content }</style>
        \\<div id=m><ruby>a<rt>wxyzwxyz</rt></ruby></div>
        \\<div id=x style="width: max-content"><ruby>a<rt>wxyzwxyz</rt></ruby>b</div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "m", .{ 0, 0, 32, 24 });
    // Its end hangs 4 pixels over the "b" after it.
    try expectRect(&laid, "x", .{ 0, 24, 36, 24 });
}

test "orthogonal flows (row 17): a vertical box in a horizontal page laid out in its own frame - as high as its content within the viewport's height, as wide as its blocks; percentages of its width of the block it is in, else of the viewport's" {
    var plain: Laid = undefined;
    try plain.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style><body><div id=a>x</div></body>
    , 400, 300);
    defer plain.deinit();
    // No vertical box: no frames given.
    try testing.expect(!plain.page.layout.vertical);

    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .vr { writing-mode: vertical-rl } .h { writing-mode: horizontal-tb; width: 50% }
        \\#v div { width: 30px; height: 50px } .in { height: 10px }
        \\#m { writing-mode: vertical-lr; margin-left: 10%; margin-top: 10% } #m div { width: 30px; height: 20px }
        \\.n { writing-mode: vertical-rl; font-size: 0 } .ib { display: inline-block; width: 10px; height: 80px }</style>
        \\<body><div class=vr id=v><div id=v1></div><div id=v2></div></div>
        \\<div class=vr id=w style="width: 200px"><div class=h id=h><div class=in></div></div></div>
        \\<div class=vr id=w2><div class=h id=h2><div class=in></div></div></div>
        \\<div id=m><div></div></div>
        \\<div style="max-height: 100px"><div class=n id=held><span class=ib></span> <span class=ib></span></div></div>
        \\<div class=n id=free><span class=ib></span> <span class=ib></span></div></body>
    , 400, 300);
    defer laid.deinit();
    try testing.expect(laid.page.layout.vertical);
    // As high as its blocks ask, as wide as they are, from the right.
    try expectRect(&laid, "v", .{ 0, 0, 60, 50 });
    try expectRect(&laid, "v1", .{ 30, 0, 30, 50 });
    try expectRect(&laid, "v2", .{ 0, 0, 30, 50 });
    // A horizontal box in it: half the width of the block it is in,
    // else half the viewport's.
    try expectRect(&laid, "w", .{ 0, 50, 200, 10 });
    try expectRect(&laid, "h", .{ 100, 50, 100, 10 });
    try expectRect(&laid, "w2", .{ 0, 60, 200, 10 });
    try expectRect(&laid, "h2", .{ 0, 60, 200, 10 });
    // Its margins' percentages of the width of the block it is in.
    try expectRect(&laid, "m", .{ 40, 110, 30, 20 });
    // Its lines broken within its container's greatest height, else
    // within the viewport's.
    try expectRect(&laid, "held", .{ 0, 130, 20, 100 });
    try expectRect(&laid, "free", .{ 0, 230, 10, 160 });
}

test "orthogonal flows (row 17): a vertical flex item, grid item and table cell sized by their blocks across and their content down, stretched where they stretch" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .k { width: 30px; height: 40px }</style>
        \\<body><div style="display: flex"><div id=fi style="writing-mode: vertical-rl"><div class=k></div></div></div>
        \\<div style="display: flex; flex-direction: column; width: 200px"><div id=fc style="writing-mode: vertical-lr"><div class=k id=fck></div></div></div>
        \\<div style="display: grid; grid-template: 60px / 100px"><div id=gi style="writing-mode: vertical-rl"><div class=k id=gik></div></div></div>
        \\<table style="border-spacing: 0"><tr><td id=td style="writing-mode: vertical-rl; padding: 0"><div class=k></div></td></tr></table></body>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "fi", .{ 0, 0, 30, 40 });
    // Across a column: stretched.
    try expectRect(&laid, "fc", .{ 0, 40, 200, 40 });
    try expectRect(&laid, "fck", .{ 0, 40, 30, 40 });
    // Stretched in its area both ways, its block at its right.
    try expectRect(&laid, "gi", .{ 0, 80, 100, 60 });
    try expectRect(&laid, "gik", .{ 70, 80, 30, 40 });
    try expectRect(&laid, "td", .{ 0, 140, 30, 40 });
}

test "orthogonal flows (row 17): a vertical scroller's bar along its lines at the physical bottom, read right to left too" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .s { writing-mode: vertical-lr; width: 100px; height: 50px; overflow-x: scroll } .s div { width: 20px }</style>
        \\<body><div class=s><div id=ltr></div></div><div class=s style="direction: rtl"><div id=rtl></div></div></body>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "ltr", .{ 0, 0, 20, 35 });
    try expectRect(&laid, "rtl", .{ 0, 50, 20, 35 });
}

test "positioned across frames (row 17): insets in the containing block's frame, a static position put into it from the block it was met in, an orthogonal one sized down what its insets leave" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .cb { position: relative } #cb { width: 200px; height: 100px }
        \\#v { writing-mode: vertical-rl; width: 50px; height: 80px } .a { position: absolute; width: 10px; height: 10px }
        \\#b { right: 5px; bottom: 5px } #c { position: absolute; writing-mode: vertical-lr; left: 0; top: 0; bottom: 0 }
        \\#c div { width: 20px; height: 30px } #cb2 { writing-mode: vertical-rl; width: 100px; height: 150px }
        \\#h { writing-mode: horizontal-tb; width: 60px; height: 40px } #e { top: 5px; left: 5px }</style>
        \\<body><div class=cb id=cb><div id=v><div class=a id=a></div><div class=a id=b></div></div><div id=c><div></div></div></div>
        \\<div class=cb id=cb2><div id=h><div class=a id=d></div><div class=a id=e></div></div></div></body>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "v", .{ 0, 0, 50, 80 });
    // Met in a vertical-rl block: at its top right.
    try expectRect(&laid, "a", .{ 40, 0, 10, 10 });
    try expectRect(&laid, "b", .{ 185, 85, 10, 10 });
    // As wide as its column of content is high, as high as its insets
    // let it be.
    try expectRect(&laid, "c", .{ 0, 0, 20, 100 });
    // A horizontal block in a vertical-rl containing block: at its left,
    // its top left the static position of what is met in it.
    try expectRect(&laid, "h", .{ 40, 100, 60, 40 });
    try expectRect(&laid, "d", .{ 40, 100, 10, 10 });
    try expectRect(&laid, "e", .{ 5, 105, 10, 10 });
}

/// The text items of the display list, in order.
fn textItems(laid: *Laid, into: []paint.Item) []paint.Item {
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .text or n == into.len) continue;
        into[n] = item;
        n += 1;
    }
    return into[0..n];
}

test "columns (row 17's C2): a vertical-rl block's lines set down columns from the right, each text a strip about its line's middle; vertical-lr's from the left; sideways about the turned baseline" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/40px x } div { height: 80px; width: 200px }
        \\#rl { writing-mode: vertical-rl } #lr { writing-mode: vertical-lr } #s { writing-mode: sideways-rl }</style>
        \\<body><div id=rl>abc defghi</div><div id=lr>abc defghi</div><div id=s>abc</div></body>
    , 400, 300);
    defer laid.deinit();
    var room: [8]paint.Item = undefined;
    const texts = textItems(&laid, &room);
    try testing.expectEqual(@as(usize, 5), texts.len);
    // The first line at the right: its middle 10 pixels of half the
    // leading and half the font's 20 from its right edge; the text the
    // strip the font's line takes about it, from the top down.
    try testing.expectEqualStrings("abc", mem.trimEnd(u8, texts[0].text, " "));
    try testing.expectEqual(@as(u8, @intFromEnum(seam.Orientation.mixed)), texts[0].column);
    try testing.expectEqual(@as(i32, 180), px(texts[0].baseline));
    try testing.expectEqual(@as(i32, 170), px(texts[0].x));
    try testing.expectEqual(@as(i32, 20), px(texts[0].width));
    try testing.expectEqual(@as(i32, 0), px(texts[0].y));
    // The second to its left, ten characters' room down.
    try testing.expectEqualStrings("defghi", texts[1].text);
    try testing.expectEqual(@as(i32, 140), px(texts[1].baseline));
    try testing.expectEqual(@as(i32, 60), px(texts[1].height));
    // vertical-lr: the first line at the left.
    try testing.expectEqual(@as(i32, 20), px(texts[2].baseline));
    try testing.expectEqual(@as(i32, 60), px(texts[3].baseline));
    try testing.expectEqual(@as(i32, 80), px(texts[3].y));
    // sideways-rl: on the turned baseline, the ascent of 16 left of the
    // line's over side at its right, 10 pixels in.
    try testing.expectEqual(@as(u8, @intFromEnum(seam.Orientation.sideways)), texts[4].column);
    try testing.expectEqual(@as(i32, 200 - 10 - 16), px(texts[4].baseline));
    try testing.expectEqual(@as(i32, 200 - 10 - 20), px(texts[4].x));
    // A place found down the column: the second line, two characters
    // and a bit down - after the d and e.
    const text = byId(&laid, "rl").first.?;
    const hit = laid.page.hit(140 * 64, 22 * 64).?;
    try testing.expectEqual(@as(?*const Node, text), hit.place.node);
    try testing.expectEqual(@as(u32, 6), hit.place.offset);
}

test "columns (row 17's C2): an underline beside a column - at the right in Japanese, at the left otherwise -, an inline box's borders round its column, text-overflow's mark at the column's end" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/40px x } div { writing-mode: vertical-rl; height: 100px; width: 40px; float: left }
        \\u { color: #00f } span { border: 5px solid #f00 } #o { white-space: nowrap; overflow: hidden; text-overflow: ellipsis }</style>
        \\<body><div lang=ja><u>ab</u></div><div><u>ab</u></div><div><span>ab</span></div><div id=o>abcdefghijklmn</div></body>
    , 400, 300);
    defer laid.deinit();
    // The underlines: 2 pixels wide - a tenth of the font size, as
    // Blink makes `auto` (1.72) -, 20 long, a pixel past the em box -
    // half the font size from the column's middle - as Chrome 159 draws
    // them (1.73): at the right in Japanese (its middle at 20, so from
    // 31), at the left otherwise (its middle at 60, so up to 49).
    var lines: [4][4]i32 = undefined;
    var n: usize = 0;
    var span_sides: [4][4]i32 = undefined;
    var m: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .rect) continue;
        const r = [4]i32{ px(item.x), px(item.y), px(item.width), px(item.height) };
        if (item.colour == 0xFF0000FF and n < lines.len) {
            lines[n] = r;
            n += 1;
        }
        if (item.colour == 0xFFFF0000 and m < span_sides.len) {
            span_sides[m] = r;
            m += 1;
        }
    }
    try testing.expectEqual(@as(usize, 2), n);
    try testing.expectEqual([4]i32{ 31, 0, 2, 20 }, lines[0]);
    try testing.expectEqual([4]i32{ 47, 0, 2, 20 }, lines[1]);
    // The span's borders: its top and bottom ends across its column -
    // 20 wide and 5 thick about the line's middle at 100 -, its sides
    // the whole of its length down it.
    try testing.expectEqual(@as(usize, 4), m);
    try testing.expectEqual([4]i32{ 85, 0, 30, 5 }, span_sides[0]);
    try testing.expectEqual([4]i32{ 85, 25, 30, 5 }, span_sides[1]);
    try testing.expectEqual([4]i32{ 85, 5, 5, 20 }, span_sides[2]);
    try testing.expectEqual([4]i32{ 110, 5, 5, 20 }, span_sides[3]);
    // The line cut for its ellipsis: what fits before the mark, the mark
    // set down the column on the same middle line, ending at its foot.
    var room: [8]paint.Item = undefined;
    const texts = textItems(&laid, &room);
    const mark = texts[texts.len - 1];
    try testing.expectEqualStrings("\u{2026}", mark.text);
    try testing.expectEqual(@as(i32, 140), px(mark.baseline));
    try testing.expectEqual(@as(i32, 100), px(mark.y + mark.height));
    try testing.expectEqualStrings("abcdefghi", texts[texts.len - 2].text);
}

/// The widget drawn for the element `id`.
fn widgetOf(laid: *Laid, id: []const u8) ?fx_mod.Widget {
    const node = byId(laid, id);
    for (laid.page.display.items()) |item| {
        if (item.kind == .effect and item.box.node == node) {
            switch (laid.page.fx.effects.items()[item.effect]) {
                .widget => |w| return w,
                else => {},
            }
        }
    }
    return null;
}

test "vertical fields (row 17's G): a line of text and a text field of lines down a column - as high as their size, as wide as their lines -, a range, a meter and a select's arrow turned" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input, textarea, meter, select { margin: 0; vertical-align: top } .v { writing-mode: vertical-rl }</style>
        \\<div style="height: 200px"><input id=t class=v size=10 style="font: 10px/1 monospace; padding: 0; border: 2px solid"><textarea id=a class=v rows=3 cols=4 style="font: 10px/1 monospace; padding: 0; border: 0; overflow: hidden"></textarea><input id=r class=v type=range><meter id=m class=v value=0.5></meter><select id=s class=v style="font: 10px/1 monospace; padding: 0; border: 0"><option>abc</select></div>
        \\<input id=h type=range>
    , 400, 400);
    defer laid.deinit();
    // As the horizontal ones turned: ten of its font's '0' of five
    // pixels down, a line across; three lines across, four characters
    // and the room of a bar down.
    try expectRect(&laid, "t", .{ 0, 0, 14, 54 });
    try expectRect(&laid, "a", .{ 14, 0, 30, 35 });
    // 16 by 129; a meter 1em by 5em of the page's 16 pixels.
    try expectRect(&laid, "r", .{ 44, 0, 16, 129 });
    try expectRect(&laid, "m", .{ 60, 0, 16, 80 });
    const r = widgetOf(&laid, "r").?;
    try testing.expectEqual(fx_mod.Widget.Column.leftward, r.column);
    try testing.expect(!r.rtl);
    try testing.expectEqual(fx_mod.Widget.Column.leftward, widgetOf(&laid, "m").?.column);
    try testing.expectEqual(fx_mod.Widget.Column.across, widgetOf(&laid, "h").?.column);
    // The select as wide as its line and a pixel each side; its arrow
    // at the foot of its column, as wide as its inner block.
    const s = try laid.rectOf("s");
    try testing.expectEqual(@as(i32, 10 + 2), s[2]);
    const arrow = widgetOf(&laid, "s").?;
    try testing.expectEqual(fx_mod.Widget.Kind.arrow, arrow.kind);
    try testing.expectEqual(fx_mod.Widget.Column.leftward, arrow.column);
    for (laid.page.display.items()) |item| {
        if (item.kind == .effect and item.box.node == byId(&laid, "s")) {
            try testing.expectEqual(s[1] + s[3], px(item.y + item.height));
            try testing.expectEqual(s[2], px(item.width));
        }
    }
}

test "vertical fields (row 17's G): the arrows turned with a column - Up and Down along it, Left and Right from line to line, a list's options across -, a range stepped and pressed as Blink has it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input, textarea, select { margin: 0 } .v { writing-mode: vertical-rl } .l { writing-mode: vertical-lr }</style>
        \\<input id=q class=v value=abcd><textarea id=t class=v>ab
        \\cd</textarea><textarea id=u class=l>ab
        \\cd</textarea><input id=h value=abcd>
        \\<input id=r class=v type=range min=0 max=10 value=5><input id=w type=range min=0 max=10 value=5 style="writing-mode: sideways-lr">
        \\<select id=s class=v size=3><option>a<option selected>b<option>c</select>
    , 400, 400);
    defer laid.deinit();
    // Down a line of text: Up back a character; Left nothing, as Up
    // across.
    _ = try pressOn(&laid, "q");
    laid.page.forms.caret = 4;
    laid.page.forms.anchor = 4;
    _ = try laid.page.key(html_api.HTMLKEY_UP);
    _ = try laid.page.key(html_api.HTMLKEY_UP);
    _ = try laid.page.key(html_api.HTMLKEY_LEFT);
    try typeText(&laid, "X");
    try expectValue(&laid, "q", "abXcd");
    // Across, Up does nothing in a line of text.
    _ = try pressOn(&laid, "h");
    laid.page.forms.caret = 4;
    laid.page.forms.anchor = 4;
    _ = try laid.page.key(html_api.HTMLKEY_UP);
    try typeText(&laid, "X");
    try expectValue(&laid, "h", "abcdX");
    // In vertical-rl, Left to the next line, Down on along it.
    _ = try pressOn(&laid, "t");
    laid.page.forms.caret = 0;
    laid.page.forms.anchor = 0;
    _ = try laid.page.key(html_api.HTMLKEY_LEFT);
    _ = try laid.page.key(html_api.HTMLKEY_DOWN);
    try typeText(&laid, "X");
    try expectValue(&laid, "t", "ab\ncXd");
    // In vertical-lr, Right to the next line.
    _ = try pressOn(&laid, "u");
    laid.page.forms.caret = 1;
    laid.page.forms.anchor = 1;
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    try typeText(&laid, "X");
    try expectValue(&laid, "u", "ab\ncXd");
    _ = try laid.page.key(html_api.HTMLKEY_LEFT | html_api.HTMLKEYF_SHIFT);
    try testing.expectEqual(@as(u32, 2), laid.page.forms.caret);
    // A range down vertical-rl: up toward its foot and its right side.
    _ = try pressOn(&laid, "r");
    try expectValue(&laid, "r", "5");
    _ = try laid.page.key(html_api.HTMLKEY_DOWN);
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    try expectValue(&laid, "r", "7");
    _ = try laid.page.key(html_api.HTMLKEY_UP);
    _ = try laid.page.key(html_api.HTMLKEY_UP);
    _ = try laid.page.key(html_api.HTMLKEY_LEFT);
    try expectValue(&laid, "r", "4");
    // Pressed at its top: its least; read up from its foot in
    // sideways-lr, its most.
    const rr = laid.page.nodeBox(byId(&laid, "r")).?;
    _ = try laid.page.activate(byId(&laid, "r"), rr.x + seam.unit, rr.y);
    try expectValue(&laid, "r", "0");
    const wr = laid.page.nodeBox(byId(&laid, "w")).?;
    _ = try laid.page.activate(byId(&laid, "w"), wr.x + seam.unit, wr.y);
    try expectValue(&laid, "w", "10");
    _ = try laid.page.key(html_api.HTMLKEY_DOWN);
    try expectValue(&laid, "w", "9");
    // A list's options from the right: Left chooses the next.
    _ = try pressOn(&laid, "s");
    _ = try laid.page.key(html_api.HTMLKEY_LEFT);
    try expectValue(&laid, "s", "c");
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    try expectValue(&laid, "s", "a");
}

test "vertical fields (row 17's G): the caret and what is marked drawn across a column, a press finding its place down it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { margin: 0; padding: 0; border: 2px solid; font: 10px/1 monospace; caret-color: rgb(255, 0, 0); writing-mode: vertical-rl }</style>
        \\<input id=q value=abc>
    , 400, 300);
    defer laid.deinit();
    const q = byId(&laid, "q");
    // A press past its text: the caret at its end.
    const r = laid.page.nodeBox(q).?;
    _ = try laid.page.activate(q, r.x + seam.unit * 5, r.y + r.height - seam.unit * 3);
    try testing.expectEqual(@as(u32, 3), laid.page.forms.caret);
    var caret: ?paint.Item = null;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.height == seam.unit and item.colour == 0xFFFF0000) caret = item;
    }
    // After three characters of five pixels down, past its border; as
    // wide as the column's text.
    try testing.expectEqual(@as(i32, 17), px(caret.?.y));
    try testing.expectEqual(@as(i32, 10), px(caret.?.width));
    _ = try laid.page.key(html_api.HTMLKEY_UP | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_UP | html_api.HTMLKEYF_SHIFT);
    var marked: ?paint.Item = null;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == q and item.height == 10 * seam.unit) marked = item;
    }
    try testing.expectEqual(@as(i32, 7), px(marked.?.y));
    // A press on its second character, nearer its start: before it.
    _ = try laid.page.activate(q, r.x + seam.unit * 5, r.y + 8 * seam.unit);
    try testing.expectEqual(@as(u32, 1), laid.page.forms.caret);
}

test "emphasis marks (row 17's E): a mark half the size centred over each character but spaces, the line grown for its band; under; right of a column" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/20px x } div { width: 200px }</style>
        \\<body><div id=o style="text-emphasis: dot">ab c</div><div id=u style="text-emphasis: dot; text-emphasis-position: under">ab</div>
        \\<div id=v style="writing-mode: vertical-rl; width: auto; height: 100px; text-emphasis: sesame">ab</div></body>
    , 400, 300);
    defer laid.deinit();
    // The font's 16 over the baseline and 4 under it, a band of 10 for
    // the marks over it: the line 30 high, its baseline at 26; under it,
    // its baseline at 16.
    try expectRect(&laid, "o", .{ 0, 0, 200, 30 });
    try expectRect(&laid, "u", .{ 0, 30, 200, 30 });
    var room: [16]paint.Item = undefined;
    var marks: [8]paint.Item = undefined;
    var n: usize = 0;
    for (textItems(&laid, &room)) |t| {
        if (t.lines != null) continue;
        marks[n] = t;
        n += 1;
    }
    // A, b and c each, the space none; a and b under; a and b down the
    // column. The mark's 10-pixel font's line fills the band, its
    // baseline 8 down it; each centred on its character, 5 wide.
    try testing.expectEqual(@as(usize, 7), n);
    try testing.expectEqualStrings("\u{2022}", marks[0].text);
    try testing.expectEqual(@as(i32, 8 * 64), marks[0].baseline);
    try testing.expectEqual([3]i32{ 160, 800, 2080 }, [3]i32{ marks[0].x, marks[1].x, marks[2].x });
    try testing.expectEqual(@as(i32, (30 + 16 + 4 + 8) * 64), marks[3].baseline);
    // Down the column, standing upright right of the text's strip, its
    // middle line 5 into the band of 10 there.
    try testing.expectEqualStrings("\u{FE45}", marks[5].text);
    try testing.expectEqual(@as(u8, @intFromEnum(seam.Orientation.upright)), marks[5].column);
    try testing.expectEqual(@as(i32, 25), px(marks[5].baseline));
    try testing.expectEqual(@as(i32, 60 * 64 + 160), marks[5].y);
    try expectRect(&laid, "v", .{ 0, 60, 30, 100 });
}

test "emphasis marks: the characters they go on" {
    const unicode_base = unicode_tests.base();
    try testing.expect(emphasis.marked(unicode_base, "\u{8A66}"));
    try testing.expect(emphasis.marked(unicode_base, "a"));
    try testing.expect(emphasis.marked(unicode_base, "%"));
    try testing.expect(emphasis.marked(unicode_base, "\u{FF05}"));
    try testing.expect(!emphasis.marked(unicode_base, " "));
    try testing.expect(!emphasis.marked(unicode_base, "\u{3000}"));
    try testing.expect(!emphasis.marked(unicode_base, "\u{3002}"));
    try testing.expect(!emphasis.marked(unicode_base, "("));
    try testing.expect(!emphasis.marked(unicode_base, "-"));
    try testing.expect(!emphasis.marked(unicode_base, "\u{200B}"));
    try testing.expect(emphasis.marked(unicode_base, " \u{301}"));
}

test "text combined (row 17's F): across as one upright unit an em long down its column, its middle on the column's, squeezed to the em where wider; no line broken inside it; one emphasis mark" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/40px x } div { writing-mode: vertical-rl; height: 100px; width: 40px; float: left }
        \\.t { text-combine-upright: all }</style>
        \\<body><div>a<span class=t id=s>12</span>b<span class=t id=w> 1234 </span>c</div><div style="height: 30px; overflow: hidden">ab <span class=t>1 2</span> cd</div>
        \\<div style="text-emphasis: sesame"><span class=t>12</span></div></body>
    , 400, 300);
    defer laid.deinit();
    var room: [16]paint.Item = undefined;
    const texts = textItems(&laid, &room);
    // Each character 10 down the column, a text combined 20 - the em -
    // across the column's middle line at 20: "12" as wide as that, its
    // font's line of 20 the unit's; "1234", its spaces gone, 40 wide,
    // squeezed by half about the middle line.
    try testing.expectEqualStrings("a", texts[0].text);
    try testing.expectEqualStrings("12", texts[1].text);
    try testing.expectEqual(@as(u8, 0), texts[1].column);
    try testing.expectEqual([4]i32{ 10, 10, 20, 20 }, [4]i32{ px(texts[1].x), px(texts[1].y), px(texts[1].width), px(texts[1].height) });
    try testing.expectEqual(@as(i32, 26), px(texts[1].baseline));
    try testing.expectEqualStrings("b", texts[2].text);
    try testing.expectEqual(@as(i32, 30), px(texts[2].y));
    try testing.expectEqualStrings("1234", texts[3].text);
    try testing.expectEqual([3]i32{ 0, 40, 56 }, [3]i32{ px(texts[3].x), px(texts[3].width), px(texts[3].baseline) });
    const squeeze = groupMatrix(&laid, byId(&laid, "w").first.?).?;
    try testing.expectEqual([3]f32{ 0.5, 1, 10 }, [3]f32{ squeeze.a, squeeze.d, squeeze.e });
    try testing.expectEqual(@as(?vector.Matrix, null), groupMatrix(&laid, byId(&laid, "s").first.?));
    try testing.expectEqualStrings("c", texts[4].text);
    try testing.expectEqual(@as(i32, 60), px(texts[4].y));
    // A line breaks round "1 2", not in it: one unit, its space kept.
    var whole: usize = 0;
    var marks: usize = 0;
    for (texts) |t| {
        if (mem.eql(u8, t.text, "1 2")) whole += 1;
        if (mem.eql(u8, t.text, "\u{FE45}")) marks += 1;
    }
    try testing.expectEqual(@as(usize, 1), whole);
    // One mark on the unit, not one on each character.
    try testing.expectEqual(@as(usize, 1), marks);
    // A place in it: before it in its first half, after it in its second.
    // The second block's lines cut off: what overflows it to the left,
    // over the first, is found there in Chrome 158, the later float's.
    const s = byId(&laid, "s").first.?;
    const before = laid.page.hit(15 * 64, 12 * 64).?;
    try testing.expectEqual(@as(?*const Node, s), before.place.node);
    try testing.expectEqual(@as(u32, 0), before.place.offset);
    const after = laid.page.hit(15 * 64, 28 * 64).?;
    try testing.expectEqual(@as(?*const Node, s), after.place.node);
    try testing.expectEqual(@as(u32, 2), after.place.offset);
}

test "forms used (1.35): a range read right to left - a press at its right end its least, at its left its most; Left and Up step it up, Right and Down down" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { margin: 0 }</style>
        \\<input id=rg type=range min=0 max=10 value=5 dir=rtl>
    , 400, 300);
    defer laid.deinit();
    const node = byId(&laid, "rg");
    const r = laid.page.nodeBox(node).?;
    _ = try laid.page.activate(node, r.x + r.width, r.y + seam.unit);
    try expectValue(&laid, "rg", "0");
    _ = try laid.page.key(html_api.HTMLKEY_LEFT);
    try expectValue(&laid, "rg", "1");
    _ = try laid.page.key(html_api.HTMLKEY_UP);
    try expectValue(&laid, "rg", "2");
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    _ = try laid.page.key(html_api.HTMLKEY_DOWN);
    try expectValue(&laid, "rg", "0");
    _ = try laid.page.activate(node, r.x, r.y + seam.unit);
    try expectValue(&laid, "rg", "10");
    // Drawn from its right, its thumb where the press put it.
    const w = widgetOf(&laid, "rg").?;
    try testing.expect(w.rtl);
    try testing.expectEqual(@as(?f32, 1), w.value);
}

test "fields (1.35): a checkbox and a range on their border box's bottom, a radio button too; under appearance: none a checkbox on its margin box's, a range keeping its size, a progress bar drawn plain" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 16px x } .n { appearance: none }</style>
        \\<div id=c>x<input type=checkbox></div><div id=r>x<input type=radio></div><div id=g>x<input type=range></div>
        \\<div id=nc>x<input type=checkbox class=n></div><div id=ng>x<input id=ngr type=range class=n></div><progress id=p class=n value=0.25></progress>
    , 400, 300);
    defer laid.deinit();
    // The font's 13 above its baseline and 3 below: the checkbox's 3
    // and 13 above it, its bottom margin's 3 below; the range's 2 and
    // 16 above, 2 below.
    try testing.expectEqual(@as(i32, 19), (try laid.rectOf("c"))[3]);
    try testing.expectEqual(@as(i32, 19), (try laid.rectOf("r"))[3]);
    try testing.expectEqual(@as(i32, 21), (try laid.rectOf("g"))[3]);
    // Unstyled, a checkbox has no size and a line's height; a range
    // keeps its 129 by 16 and its baseline.
    try testing.expectEqual(@as(i32, 16), (try laid.rectOf("nc"))[3]);
    try testing.expectEqual(@as(i32, 21), (try laid.rectOf("ng"))[3]);
    try testing.expectEqual(@as(i32, 129), (try laid.rectOf("ngr"))[2]);
    const g = widgetOf(&laid, "ngr").?;
    try testing.expect(g.plain and g.kind == .range);
    const p = widgetOf(&laid, "p").?;
    try testing.expect(p.plain and p.kind == .progress);
    try testing.expectEqual(@as(?f32, 0.25), p.value);
}

test "fields (1.35): a line of text and a text field of lines as long as Blink measures them - the font's average, rounded where that makes it larger, and its widest past one; a CJK font's 0" {
    const fields_mod = @import("../page/fields.zig");
    // Liberation Sans at 13.333 pixels - 853 64ths, as FreeType takes
    // it -: an average of 7.72 counted as 8, its box 25 wide.
    var sans = seam.Metrics{ .ascent = 0, .descent = 0, .zero = 7 * seam.unit, .average = 1187, .widest = 3780, .units_per_em = 2048 };
    try testing.expectEqual(@as(i32, 177 * seam.unit), fields_mod.fieldLength(sans, 853, 20, true));
    try testing.expectEqual(@as(i32, 25 * seam.unit), fields_mod.fieldLength(sans, 853, 1, true));
    try testing.expectEqual(@as(i32, 160 * seam.unit), fields_mod.fieldLength(sans, 853, 20, false));
    // At 16 an average of 9.27, as it is: 92.7 and 30 past one, up.
    try testing.expectEqual(@as(i32, 114 * seam.unit), fields_mod.fieldLength(sans, 16 * seam.unit, 10, true));
    try testing.expectEqual(@as(i32, 93 * seam.unit), fields_mod.fieldLength(sans, 16 * seam.unit, 10, false));
    // No average: ten of its 0.
    sans.average = 0;
    try testing.expectEqual(@as(i32, 70 * seam.unit), fields_mod.fieldLength(sans, 853, 10, true));
    // Noto Sans CJK's average as wide as an ideograph: its 0 of 7.4.
    const cjk = seam.Metrics{ .ascent = 0, .descent = 0, .zero = 473, .ideograph = 853, .average = 979, .widest = 3930, .units_per_em = 1000 };
    try testing.expectEqual(@as(i32, 74 * seam.unit), fields_mod.fieldLength(cjk, 853, 10, true));
}

/// Where a press lands a pixel into character `i` of a field drawn in a
/// 10-pixel monospace font past a border of two: across it, or down it.
fn charAt(r: page_mod.Rect, i: i32, down: bool) [2]i32 {
    const along = (2 + 5 * i + 1) * seam.unit;
    return if (down) .{ r.x + 5 * seam.unit, r.y + along } else .{ r.x + along, r.y + 5 * seam.unit };
}

fn expectMark(laid: *Laid, anchor: u32, caret: u32) !void {
    try testing.expectEqual(anchor, laid.page.forms.anchor);
    try testing.expectEqual(caret, laid.page.forms.caret);
}

test "text marked by the pointer (1.36): a drag from the press, past the field's end; a word by a second press - a colon and a full stop between letters ending one, between digits not -, grown by words; all of a line by a third; a key back to characters" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { margin: 0; padding: 0; border: 2px solid; font: 10px/1 monospace; width: 400px }</style>
        \\<input id=q value="hello world, foo.bar 3.14 a:b">
    , 600, 300);
    defer laid.deinit();
    const q = byId(&laid, "q");
    const r = laid.page.nodeBox(q).?;
    // No field has the focus: nothing.
    var at = charAt(r, 2, false);
    try testing.expect(!try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD));
    _ = try laid.page.activate(q, at[0], at[1]);
    try expectMark(&laid, 2, 2);
    // Dragged to the place before the ninth character, then past the
    // field's end; again there, nothing moves.
    at = charAt(r, 8, false);
    try testing.expect(try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND));
    try expectMark(&laid, 2, 8);
    try testing.expect(try laid.page.markField(r.x + r.width + 50 * seam.unit, r.y + 40 * seam.unit, html_api.HTMLMF_EXTEND));
    try expectMark(&laid, 2, 29);
    try testing.expect(!try laid.page.markField(r.x + r.width + 50 * seam.unit, r.y + 40 * seam.unit, html_api.HTMLMF_EXTEND));
    // A second press on "world"; dragged back into "hello", by words
    // from its end; on into "foo" of "foo.bar".
    at = charAt(r, 7, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 6, 11);
    at = charAt(r, 1, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND);
    try expectMark(&laid, 11, 0);
    at = charAt(r, 14, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND);
    try expectMark(&laid, 6, 16);
    // "3.14" one word; "a:b" three.
    at = charAt(r, 23, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 21, 25);
    at = charAt(r, 26, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 26, 27);
    at = charAt(r, 27, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 27, 28);
    // The space after "hello" a word of its own.
    at = charAt(r, 5, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 5, 6);
    // A third press: all of it.
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_LINE);
    try expectMark(&laid, 0, 29);
    // A key: the caret at the mark's end, a drag after it by characters.
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    at = charAt(r, 3, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND);
    try expectMark(&laid, 29, 3);
    // A press: the caret there, the mark gone.
    _ = try laid.page.activate(q, at[0], at[1]);
    try expectMark(&laid, 3, 3);
}

test "text marked by the pointer (1.36): a textarea's paragraph with its line break, grown by paragraphs down and up; a word of it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } textarea { margin: 0; padding: 0; border: 2px solid; font: 10px/1 monospace; width: 200px; height: 60px }</style>
        \\<textarea id=t>first line
        \\second
        \\third</textarea>
    , 600, 300);
    defer laid.deinit();
    const t = byId(&laid, "t");
    const r = laid.page.nodeBox(t).?;
    const line = struct {
        fn at(box: page_mod.Rect, i: i32, n: i32) [2]i32 {
            return .{ box.x + (2 + 5 * i + 1) * seam.unit, box.y + (2 + 10 * n + 5) * seam.unit };
        }
    }.at;
    var at = line(r, 2, 1);
    _ = try laid.page.activate(t, at[0], at[1]);
    try expectMark(&laid, 13, 13);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_LINE);
    try expectMark(&laid, 11, 18);
    // Its line break drawn marked: a space's width past "second".
    var newline: ?paint.Item = null;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == t and item.x == r.x + 32 * seam.unit and item.width == 5 * seam.unit) newline = item;
    }
    try testing.expect(newline != null);
    // And no caret while text is marked - its resizer's pixels aside.
    for (laid.page.display.items()) |item| {
        try testing.expect(!(item.kind == .rect and item.box.node == t and item.width == seam.unit and item.height > seam.unit));
    }
    at = line(r, 1, 2);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND);
    try expectMark(&laid, 11, 23);
    at = line(r, 1, 0);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND);
    try expectMark(&laid, 18, 0);
    at = line(r, 7, 0);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 6, 10);
}

test "text marked by the pointer (1.36): down a column - a drag, a word -; a password's whole value for a word and a line" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { margin: 0; padding: 0; border: 2px solid; font: 10px/1 monospace; display: block }
        \\#v { writing-mode: vertical-rl; height: 200px }</style>
        \\<input id=v value="down the column"><input id=p type=password value="ab cd">
    , 600, 400);
    defer laid.deinit();
    const v = byId(&laid, "v");
    const rv = laid.page.nodeBox(v).?;
    var at = charAt(rv, 1, true);
    _ = try laid.page.activate(v, at[0], at[1]);
    try expectMark(&laid, 1, 1);
    at = charAt(rv, 9, true);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND);
    try expectMark(&laid, 1, 9);
    at = charAt(rv, 6, true);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 5, 8);
    const p = byId(&laid, "p");
    const rp = laid.page.nodeBox(p).?;
    // Pressed past its bullets: the caret at its end, in "cd".
    at = .{ rp.x + rp.width - 3 * seam.unit, rp.y + 5 * seam.unit };
    _ = try laid.page.activate(p, at[0], at[1]);
    try expectMark(&laid, 5, 5);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_WORD);
    try expectMark(&laid, 0, 5);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_LINE);
    try expectMark(&laid, 0, 5);
}

fn expectMarkText(laid: *Laid, expected: ?[]const u8) !void {
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    const marked = try laid.page.fieldMarkText(&out);
    if (expected) |e| {
        try testing.expect(marked);
        try testing.expectEqualStrings(e, out.items());
    } else try testing.expect(!marked);
}

test "text copied and pasted (1.37): what is marked read out - none of a password -; text put in for the mark, a line of text's line breaks spaces but those at its end, a textarea's CR LF and CR an LF; maxlength in UTF-16 code units; none into a field readonly; a cut" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input, textarea { margin: 0; padding: 0; border: 2px solid; font: 10px/1 monospace; display: block; width: 300px }</style>
        \\<input id=q value="hello world"><input id=p type=password value="secret"><textarea id=t>ab
        \\cd</textarea><input id=m maxlength=5 value="ab"><input id=r readonly value="ro">
    , 600, 400);
    defer laid.deinit();
    const q = byId(&laid, "q");
    const r = laid.page.nodeBox(q).?;
    // Nothing has the focus: nothing to read, nowhere to put text.
    try expectMarkText(&laid, null);
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.insertFieldText("x"));
    var at = charAt(r, 2, false);
    _ = try laid.page.activate(q, at[0], at[1]);
    try expectMarkText(&laid, null);
    at = charAt(r, 8, false);
    _ = try laid.page.markField(at[0], at[1], html_api.HTMLMF_EXTEND);
    try expectMarkText(&laid, "llo wo");
    // Put in for "llo wo": the line breaks between spaces, those at the
    // end left out; the caret after it.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.insertFieldText("one\r\ntwo\rx\n\r\n"));
    try expectValue(&laid, "q", "heone two xrld");
    try expectMark(&laid, 11, 11);
    try expectMarkText(&laid, null);
    // Only line breaks: nothing goes in where nothing is marked; what is
    // marked is taken out.
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.insertFieldText("\r\n"));
    _ = try laid.page.key(html_api.HTMLKEY_LEFT | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_LEFT | html_api.HTMLKEYF_SHIFT);
    try expectMarkText(&laid, " x");
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.insertFieldText("\n"));
    try expectValue(&laid, "q", "heone tworld");
    // A cut: the mark read, then Delete.
    _ = try laid.page.key('a' | html_api.HTMLKEYF_CONTROL);
    try expectMarkText(&laid, "heone tworld");
    _ = try laid.page.key(html_api.HTMLKEY_DELETE);
    try expectValue(&laid, "q", "");
    // Bytes that are no UTF-8 a U+FFFD each; tabs and other controls
    // kept, as Blink keeps them.
    _ = try laid.page.insertFieldText("a\xFFb\tc\x01d");
    try expectValue(&laid, "q", "a\u{FFFD}b\tc\x01d");
    // A password: its marked text not read; put into, as any field.
    const p = byId(&laid, "p");
    const rp = laid.page.nodeBox(p).?;
    _ = try laid.page.activate(p, rp.x + 3 * seam.unit, rp.y + 5 * seam.unit);
    _ = try laid.page.markField(rp.x + 3 * seam.unit, rp.y + 5 * seam.unit, html_api.HTMLMF_LINE);
    try expectMark(&laid, 0, 6);
    try expectMarkText(&laid, null);
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.insertFieldText("pass\nword\n"));
    try expectValue(&laid, "p", "pass word");
    // A textarea: its line breaks kept, read out as LF.
    const t = byId(&laid, "t");
    const rt = laid.page.nodeBox(t).?;
    _ = try laid.page.activate(t, rt.x + rt.width - 3 * seam.unit, rt.y + rt.height - 3 * seam.unit);
    try expectMark(&laid, 5, 5);
    _ = try laid.page.insertFieldText("x\r\ny\rz\n");
    try expectValue(&laid, "t", "ab\ncdx\ny\nz\n");
    _ = try laid.page.key('a' | html_api.HTMLKEYF_CONTROL);
    try expectMarkText(&laid, "ab\ncdx\ny\nz\n");
    // maxlength=5 by UTF-16 code units: an emoji two, the second left
    // out with one left; typing past it nothing.
    const m = byId(&laid, "m");
    const rm = laid.page.nodeBox(m).?;
    _ = try laid.page.activate(m, rm.x + rm.width - 3 * seam.unit, rm.y + 5 * seam.unit);
    _ = try laid.page.insertFieldText("\u{1F600}\u{1F600}");
    try expectValue(&laid, "m", "ab\u{1F600}");
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.insertFieldText("\u{1F600}"));
    _ = try laid.page.key('c');
    try expectValue(&laid, "m", "ab\u{1F600}c");
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.key('d'));
    // In place of what is marked, as much as that leaves room for.
    _ = try laid.page.key(html_api.HTMLKEY_LEFT | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.key(html_api.HTMLKEY_LEFT | html_api.HTMLKEYF_SHIFT);
    _ = try laid.page.insertFieldText("XYZ");
    try expectValue(&laid, "m", "abXYZ");
    // Readonly: read out, nothing put in, nothing cut.
    const ro = byId(&laid, "r");
    const rr = laid.page.nodeBox(ro).?;
    _ = try laid.page.activate(ro, rr.x + 3 * seam.unit, rr.y + 5 * seam.unit);
    _ = try laid.page.key('a' | html_api.HTMLKEYF_CONTROL);
    try expectMarkText(&laid, "ro");
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.insertFieldText("x"));
    _ = try laid.page.key(html_api.HTMLKEY_DELETE);
    try expectValue(&laid, "r", "ro");
}

test "text copied and pasted (1.37): a number field takes a number's characters where one may stand, its full-width ones as ASCII, typed or put in, and no maxlength" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { margin: 0; padding: 0; border: 2px solid; font: 10px/1 monospace; display: block; width: 300px }</style>
        \\<input id=n type=number maxlength=2>
    , 600, 300);
    defer laid.deinit();
    _ = try pressOn(&laid, "n");
    _ = try laid.page.insertFieldText("a1b.5e+-2 x");
    try expectValue(&laid, "n", "1.5e+2");
    _ = try laid.page.key('a' | html_api.HTMLKEYF_CONTROL);
    _ = try laid.page.insertFieldText("\u{FF11}\u{FF12}\u{FF0E}\u{FF15}");
    try expectValue(&laid, "n", "12.5");
    // A letter typed: nothing; what is marked taken out by one all the
    // same.
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.key('x'));
    _ = try laid.page.key('a' | html_api.HTMLKEYF_CONTROL);
    _ = try laid.page.key('x');
    try expectValue(&laid, "n", "");
    // A sign at the start, a digit not before it; an `e`, a sign after
    // it, no full stop after it; no third sign.
    _ = try laid.page.insertFieldText("\u{30FC}5");
    try expectValue(&laid, "n", "-5");
    _ = try laid.page.key(html_api.HTMLKEY_HOME);
    try testing.expectEqual(html_api.HTMLACT_NONE, try laid.page.key('3'));
    _ = try laid.page.key(html_api.HTMLKEY_END);
    try typeText(&laid, "e.+-7");
    try expectValue(&laid, "n", "-5e+7");
    // Its maxlength counts for nothing.
    _ = try laid.page.key('a' | html_api.HTMLKEYF_CONTROL);
    _ = try laid.page.insertFieldText("12345");
    try expectValue(&laid, "n", "12345");
}

test "baselines made up down a column (row 17's leftovers, 1.38): a grid item with none of its own aligned by its middle - the central baseline -, as a flex item is; an inline grid and an inline flex container whose item has none on their line's middle" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>html { writing-mode: vertical-rl } body { margin: 0; font: 20px/40px x }
        \\#g { display: grid; grid-template-columns: 50px 50px; align-items: baseline } #e { width: 30px }
        \\.i { width: 30px; height: 30px; vertical-align: baseline } #ig { display: inline-grid } #if { display: inline-flex } .i div { width: 30px }</style>
        \\<body><div id=g><div id=t>ab</div><div id=e></div></div><div id=l>a<span class=i id=ig><div></div></span>b<span class=i id=if><div></div></span></div></body>
    , 400, 300);
    defer laid.deinit();
    // The text's baseline its line's middle, 20 in from its right; the
    // empty item's its middle, 15 in: it moved 5 left of the grid's
    // right, the row as wide as the text's line.
    try expectRect(&laid, "t", .{ 360, 0, 40, 50 });
    try expectRect(&laid, "e", .{ 365, 50, 30, 50 });
    // On the line's middle, 20 in from the line's right: each 15 either
    // side of it.
    const l = try laid.rectOf("l");
    try expectRect(&laid, "ig", .{ l[0] + l[2] - 20 - 15, 10, 30, 30 });
    try expectRect(&laid, "if", .{ l[0] + l[2] - 20 - 15, 50, 30, 30 });
}

test "a box broken down columns (row 17's leftovers, 1.38): its background placed in its parts put end to end down the column, as across - the second part's gradient from as far above it as the first part is long" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/40px x } div { writing-mode: vertical-rl; height: 100px; width: 200px }
        \\span { background: linear-gradient(red, blue) }</style>
        \\<body><div>abcdef <span id=s>ghi jklmnop</span></div></body>
    , 400, 300);
    defer laid.deinit();
    const s = byId(&laid, "s");
    var parts: [2]paint.Item = undefined;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .effect or item.box.node != s or n == parts.len) continue;
        parts[n] = item;
        n += 1;
    }
    try testing.expectEqual(@as(usize, 2), n);
    // The first part at the first line's foot, the second from the top
    // of the next line, to its left.
    try testing.expect(parts[1].x < parts[0].x);
    try testing.expectEqual(@as(i32, 0), px(parts[1].y));
    const first = laid.page.fx.effects.items()[parts[0].effect].tiles;
    const second = laid.page.fx.effects.items()[parts[1].effect].tiles;
    try testing.expectEqual(@as(f32, 0), first.y);
    try testing.expectEqual(-@as(f32, @floatFromInt(px(parts[0].height))), second.y);
    // One gradient as long as both parts.
    try testing.expectEqual(@as(f32, @floatFromInt(px(parts[0].height) + px(parts[1].height))), second.step_y);
}

test "columns down a vertical-rl page (row 17's leftovers, 1.38): the flow across it from the right, its columns below one another, a spanner parting it; each line drawn once, in its column, and found there; the rules across between the columns; so laid out again" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/20px sans-serif } .m { writing-mode: vertical-rl; columns: 3; column-gap: 10px; height: 320px; column-rule: 4px solid rgb(255, 0, 0) }</style>
        \\<div id=m class=m>a1<br>a2<br>a3<br>a4<br>a5<br>a6<h2 id=s style="column-span: all; margin: 0; width: 30px">S</h2><div id=t style="width: 90px"></div></div>
    , 400, 300);
    defer laid.deinit();
    for (0..2) |round| {
        if (round == 1) try laid.page.layOutAsked(390, 300);
        // Two lines in each column, 100 high, from the right; the
        // spanner left of them, then the block's 90 shared out as 30 in
        // each.
        try expectRect(&laid, "m", .{ 0, 0, 100, 320 });
        try expectRect(&laid, "s", .{ 30, 0, 30, 320 });
        var drawn: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and mem.eql(u8, item.text, "a3")) drawn += 1;
        }
        try testing.expectEqual(@as(usize, 1), drawn);
        const a1 = drawnItem(&laid, "a1").?;
        const a3 = drawnItem(&laid, "a3").?;
        const a5 = drawnItem(&laid, "a5").?;
        try testing.expectEqual(a1.x, a3.x);
        try testing.expectEqual(a1.x, a5.x);
        try testing.expectEqual(a1.y + 110 * 64, a3.y);
        try testing.expectEqual(a1.y + 220 * 64, a5.y);
        // The sixth line, in the third column's second line.
        var a6: ?*const Node = tree.findId(laid.doc.public.node, "m").?.first;
        for (0..10) |_| a6 = a6.?.next;
        try testing.expectEqual(a6, laid.page.hit(70 * 64, 230 * 64).?.place.node);
        // The rules: two across each set, in the gaps' middles.
        var rules: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .rect or item.colour != 0xFFFF0000) continue;
            rules += 1;
            try testing.expectEqual(@as(i32, 4), px(item.height));
            if (px(item.x) == 60) {
                try testing.expectEqual(@as(i32, 40), px(item.width));
                try testing.expect(px(item.y) == 103 or px(item.y) == 213);
            } else {
                try testing.expectEqual(@as(i32, 0), px(item.x));
                try testing.expectEqual(@as(i32, 30), px(item.width));
            }
        }
        try testing.expectEqual(@as(usize, 4), rules);
    }
}

test "a vertical-rl scroller laid out again (row 17's leftovers, 1.38): where it was scrolled to kept, what it holds where it was, as far as it may scroll as it was" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/20px sans-serif } #s { writing-mode: vertical-rl; overflow: auto; width: 100px; height: 100px }</style>
        \\<body><div id=s>a1<br>a2<br>a3<br>a4<br>a5<br>a6<br>a7<br>a8<br>a9<br>a10</div></body>
    , 400, 300);
    defer laid.deinit();
    const s = byId(&laid, "s");
    const first = laid.page.nodeScroll(s).?;
    const a1 = drawnItem(&laid, "a1").?;
    // At its scroll origin, its right end.
    try testing.expectEqual(first.most_x, first.x);
    try testing.expect(first.most_x > 0);
    for (0..3) |round| {
        if (round == 1) _ = try laid.page.scrollNode(s, first.x - 30 * 64, 0);
        if (round > 0) try laid.page.layOutAsked(@intCast(400 - 10 * round), 300);
        const now = laid.page.nodeScroll(s).?;
        try testing.expectEqual(if (round == 0) first.x else first.x - 30 * 64, now.x);
        try testing.expectEqual(first.most_x, now.most_x);
        try testing.expectEqual(first.width, now.width);
        try testing.expectEqual(a1.x, drawnItem(&laid, "a1").?.x);
        try testing.expectEqual(a1.y, drawnItem(&laid, "a1").?.y);
    }
}

test "a vertical-rl scroller laid out again at another size (row 17's leftovers, 1.38): as far from its scroll origin, its right end, as it was scrolled, as a browser keeps it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/20px sans-serif } #s { writing-mode: vertical-rl; overflow: auto; width: 50%; height: 100px }</style>
        \\<body><div id=s>a1<br>a2<br>a3<br>a4<br>a5<br>a6<br>a7<br>a8<br>a9<br>a10<br>a11<br>a12<br>a13<br>a14<br>a15<br>a16<br>a17<br>a18<br>a19<br>a20</div></body>
    , 400, 300);
    defer laid.deinit();
    const s = byId(&laid, "s");
    const first = laid.page.nodeScroll(s).?;
    try testing.expectEqual(first.most_x, first.x);
    _ = try laid.page.scrollNode(s, first.x - 30 * 64, 0);
    try laid.page.layOutAsked(300, 300);
    const now = laid.page.nodeScroll(s).?;
    try testing.expect(now.most_x > first.most_x);
    try testing.expectEqual(now.most_x - 30 * 64, now.x);
    // Scrolled back to its origin, kept there.
    _ = try laid.page.scrollNode(s, now.most_x, 0);
    try laid.page.layOutAsked(400, 300);
    const back = laid.page.nodeScroll(s).?;
    try testing.expectEqual(back.most_x, back.x);
}

test "a table cell with content but no line on its row's baseline at the bottom of its content, as Chrome has it (row 17's leftovers, 1.38); one of white space alone not; a vertical-rl table's alike" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } table { border-spacing: 0 } td { padding: 0; vertical-align: baseline } .b { width: 20px; height: 40px }</style>
        \\<body><table id=t1><tr><td><div class=b id=a1></div></td><td><div class=b id=b1 style="height: 60px"></div></td></tr></table>
        \\<table id=t2><tr><td><div class=b id=a2 style="height: 10px"></div></td><td style="padding-top: 30px"><div id=e2></div></td><td style="padding-top: 50px"> </td></tr></table>
        \\<div style="writing-mode: vertical-rl; width: 100px; height: 100px"><table id=t3><tr><td><div class=b id=a3 style="width: 10px"></div></td><td><div class=b id=b3 style="width: 40px"></div></td></tr></table></div></body>
    , 400, 300);
    defer laid.deinit();
    // Neither cell has a line: the row's baseline is the lower bottom of
    // content, the other cell's content moved down to it.
    try expectRect(&laid, "t1", .{ 0, 0, 40, 60 });
    try expectRect(&laid, "a1", .{ 0, 20, 20, 40 });
    try expectRect(&laid, "b1", .{ 20, 0, 20, 60 });
    // An empty block is content: its cell's baseline the bottom of its
    // padding, 30 down. White space alone is not, its 50 of padding
    // left out of the baseline.
    try expectRect(&laid, "t2", .{ 0, 60, 20, 50 });
    try expectRect(&laid, "a2", .{ 0, 80, 20, 10 });
    try expectRect(&laid, "e2", .{ 20, 90, 0, 0 });
    // Down a vertical-rl row the bottom of content is its left: the
    // narrower cell's moved left to the wider's.
    try expectRect(&laid, "t3", .{ 60, 110, 40, 80 });
    try expectRect(&laid, "a3", .{ 60, 110, 10, 40 });
    try expectRect(&laid, "b3", .{ 60, 150, 40, 40 });
}

test "orthogonal subgrids (row 17's leftovers, 1.38): a vertical-rl subgrid's rows the grid's columns from the right, its columns the grid's rows; a vertical-lr one's rows named as its list names them, from the left; one in a vertical-rl grid from the left, a sideways-lr one's columns from the bottom" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .g { display: grid; grid-template-columns: 80px 120px 60px; grid-template-rows: 40px 70px 50px; gap: 6px; width: max-content }
        \\.s { grid-column: 1 / 4; grid-row: 2 / 4; display: grid; writing-mode: vertical-rl; grid-template-columns: subgrid; grid-template-rows: subgrid; padding-right: 4px }
        \\#l { display: grid; grid-template-columns: 30px 50px auto; grid-auto-rows: 20px; width: 200px }
        \\#lr { grid-column: 2 / 4; grid-row: 1 / 3; display: grid; writing-mode: vertical-lr; grid-template-rows: subgrid [a] [b]; grid-auto-columns: 10px; grid-auto-flow: column }</style>
        \\<body><div class=g><div class=s><div id=i1></div><div id=i2></div><div id=i3></div><div id=i4></div><div id=i5></div><div id=i6></div></div></div>
        \\<div id=l><div id=lr><div id=j1 style="grid-row: b"></div><div id=j2 style="width: 70px"></div></div></div></body>
    , 400, 300);
    defer laid.deinit();
    // Its first row the grid's last column, less its padding at the
    // right; its columns down the grid's rows.
    try expectRect(&laid, "i1", .{ 212, 46, 56, 70 });
    try expectRect(&laid, "i2", .{ 212, 122, 56, 50 });
    try expectRect(&laid, "i3", .{ 86, 46, 120, 70 });
    try expectRect(&laid, "i4", .{ 86, 122, 120, 50 });
    try expectRect(&laid, "i5", .{ 0, 46, 80, 70 });
    try expectRect(&laid, "i6", .{ 0, 122, 80, 50 });
    // Its rows the grid's second and third columns, the line named `b`
    // between them; its columns its own, 10 high.
    try expectRect(&laid, "lr", .{ 30, 172, 170, 40 });
    try expectRect(&laid, "j1", .{ 80, 172, 120, 10 });
    try expectRect(&laid, "j2", .{ 30, 182, 70, 10 });

    var turned: Laid = undefined;
    try turned.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .g { display: grid; writing-mode: vertical-rl; grid-template-columns: 40px 60px; grid-template-rows: 30px 50px 70px; height: max-content }
        \\.s { grid-row: 1 / 4; grid-column: 1 / 3; display: grid; writing-mode: vertical-lr; grid-template-rows: subgrid; grid-template-columns: subgrid }
        \\#u { display: grid; grid-template-columns: 50px 80px; grid-template-rows: 30px 40px }
        \\#us { grid-column: 1 / 3; grid-row: 1 / 3; display: grid; writing-mode: sideways-lr; grid-template-rows: subgrid; grid-template-columns: subgrid }</style>
        \\<body><div class=g><div class=s><div id=k1></div><div id=k2></div><div id=k3></div><div id=k4></div></div></div>
        \\<div id=u><div id=us><div id=m1></div><div id=m2></div><div id=m3></div></div></div></body>
    , 400, 300);
    defer turned.deinit();
    // vertical-lr in vertical-rl: its first row the grid's last, at the
    // left.
    try expectRect(&turned, "k1", .{ 0, 0, 70, 40 });
    try expectRect(&turned, "k2", .{ 0, 40, 70, 60 });
    try expectRect(&turned, "k3", .{ 70, 0, 50, 40 });
    try expectRect(&turned, "k4", .{ 70, 40, 50, 60 });
    // sideways-lr in a horizontal grid: its columns up the grid's rows,
    // its rows the grid's columns from the left.
    try expectRect(&turned, "m1", .{ 0, 130, 50, 40 });
    try expectRect(&turned, "m2", .{ 0, 100, 50, 30 });
    try expectRect(&turned, "m3", .{ 50, 130, 80, 40 });
}

test "a subgrid's edge in its edge track where only an item spanning more reaches it, as Chrome sizes it (row 17's leftovers, 1.38)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .g { display: grid; grid-template-columns: repeat(3, auto); justify-content: start }
        \\#s { display: grid; grid-template-columns: subgrid; grid-column: 1 / 4; padding: 0 3px 0 7px; margin-right: 11px }
        \\#s > div { height: 5px }</style>
        \\<body><div class=g><div id=s><div id=a style="grid-column: span 3"></div><div id=b style="width: 100px"></div><div id=c style="width: 40px"></div></div></div></body>
    , 400, 300);
    defer laid.deinit();
    // The last column holds its padding and margin at the right, 14,
    // though only `a` reaches it: the subgrid 150 wide, not 136.
    try expectRect(&laid, "s", .{ 0, 0, 150, 10 });
    try expectRect(&laid, "a", .{ 7, 0, 140, 5 });
    try expectRect(&laid, "b", .{ 7, 5, 100, 5 });
    try expectRect(&laid, "c", .{ 107, 5, 40, 5 });
}

// Ruby down a column (row 17's D in columns, since 1.39): the test font's
// characters 8 pixels long down a column at 16, 4 at an annotation's 8;
// its line of 16 split 8 and 8 about the column's middle line.

test "ruby down a column (row 17): an annotation right of its base in vertical-rl and vertical-lr, left of it under, as long as the base; the line grown by it; hit and in the page's text" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 16px/16px x } div { height: 100px; float: left }
        \\#rl, #u { writing-mode: vertical-rl } #lr { writing-mode: vertical-lr } #u { ruby-position: under }</style>
        \\<body><div id=rl><ruby>abcd<rt id=t>xy</rt></ruby></div><div id=lr><ruby>abcd<rt id=t2>xy</rt></ruby></div><div id=u><ruby>abcd<rt id=v>xy</rt></ruby></div></body>
    , 400, 300);
    defer laid.deinit();
    // The line 8 wider for the annotation, at its right: over the
    // base's strip of 16.
    try expectRect(&laid, "rl", .{ 0, 0, 24, 100 });
    try expectRect(&laid, "t", .{ 16, 0, 8, 32 });
    // vertical-lr: over is the right too.
    try expectRect(&laid, "lr", .{ 24, 0, 24, 100 });
    try expectRect(&laid, "t2", .{ 40, 0, 8, 32 });
    // Under: at the left.
    try expectRect(&laid, "u", .{ 48, 0, 24, 100 });
    try expectRect(&laid, "v", .{ 48, 0, 8, 32 });
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{}, .{}, &out);
    try testing.expectEqualStrings("abcdxy\nabcdxy\nabcdxy", out.items());
    const hit = laid.page.hit(20 * 64, 6 * 64).?;
    try testing.expectEqual(@as(?*const Node, byId(&laid, "t")), hit.node);
    try testing.expectEqual(@as(?*const Node, byId(&laid, "t").first.?), hit.place.node);
}

test "ruby (row 17): emphasis marks past the annotations on their side, the line grown for them; an rtc's rts inline; a <br> in a ruby a space" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px } rb { display: ruby-base }</style>
        \\<div id=e style="text-emphasis: dot"><ruby>ab<rt id=t>x</rt></ruby></div>
        \\<div><ruby><rb>a</rb><rb>b</rb><rtc id=s>xyz</rtc><rtc><rt id=r1>x</rt><rt id=r2>y</rt></rtc></ruby></div>
        \\<div id=br><ruby>a<br>b<rt>x</rt></ruby></div>
    , 400, 300);
    defer laid.deinit();
    // The annotation 8 over the base's 13 above its baseline, the marks'
    // band of 8 past it: the line 16 + 8 + 8 high.
    try expectRect(&laid, "e", .{ 0, 0, 400, 32 });
    try expectRect(&laid, "t", .{ 0, 8, 16, 8 });
    var room: [16]paint.Item = undefined;
    var marks: usize = 0;
    for (textItems(&laid, &room)) |item| {
        if (!mem.eql(u8, item.text, "\u{2022}")) continue;
        marks += 1;
        // In the band over the annotation's top, its line 8 high.
        try testing.expect(item.baseline <= 8 * 64);
    }
    try testing.expectEqual(@as(usize, 2), marks);
    // The rtcs inline, as Chrome 159 has them (1.64), their rts too:
    // "abxyzxy" on one line.
    try expectRect(&laid, "s", .{ 16, 32, 24, 16 });
    try expectRect(&laid, "r1", .{ 40, 32, 8, 16 });
    try expectRect(&laid, "r2", .{ 48, 32, 8, 16 });
    // No line broken at the <br>, a space in its place: one line.
    try expectRect(&laid, "br", .{ 0, 48, 400, 24 });
}

test "ruby (row 17): an inter-character annotation set down a column right of its base, on the line, centred on the base" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px }</style>
        \\<div id=d><ruby style="ruby-position: inter-character"><rb id=b>ab</rb><rt id=t>xy</rt></ruby><span id=c>c</span></div>
        \\<div id=v style="writing-mode: vertical-rl; height: 100px"><ruby style="ruby-position: inter-character">ab<rt id=o>xy</rt></ruby></div>
    , 400, 300);
    defer laid.deinit();
    // As wide as its line of 8, as long as its two characters of 4: its
    // middle on the base's content box's, 5 over the baseline at 13.
    try expectRect(&laid, "b", .{ 0, 0, 16, 16 });
    try expectRect(&laid, "t", .{ 16, 4, 8, 8 });
    try expectRect(&laid, "c", .{ 24, 0, 8, 16 });
    // In a vertical ruby, over: right of the base.
    try expectRect(&laid, "o", .{ 16, 16, 8, 16 });
}

test "br clear and other writing modes (row 17): a <br clear> puts the line after it below the floats, and the block past them where it ends its last line; an inline box of another writing mode an inline block" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px } .f { float: left; width: 10px; height: 50px }</style>
        \\<div><div class=f></div>a<br clear=left><span id=b>b</span></div>
        \\<div id=o><div class=f></div>a<br clear=all></div>
        \\<div style="height: 100px"><span id=v style="writing-mode: vertical-rl">ab</span></div>
    , 400, 300);
    defer laid.deinit();
    try expectRect(&laid, "b", .{ 0, 50, 8, 16 });
    try expectRect(&laid, "o", .{ 0, 66, 400, 50 });
    // Set down a column of its own: as wide as its line, as long as its
    // two characters.
    const v = try laid.rectOf("v");
    try testing.expectEqual(@as(i32, 16), v[2]);
    try testing.expectEqual(@as(i32, 16), v[3]);
}

test "ruby (row 17): a level's annotations flush over bases of other sizes; an annotation not transformed; one past the first line out of its style" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px } #f::first-line { color: red } rb { display: ruby-base }</style>
        \\<div><ruby><rb style="font-size: 32px">a</rb><rb>b</rb><rt id=t1>x</rt><rt id=t2>y</rt></ruby></div>
        \\<div><ruby>a<rt id=r style="transform: translateX(50px)">x</rt></ruby></div>
        \\<div id=f>c<br><ruby>d<rt>q</rt></ruby></div>
    , 400, 300);
    defer laid.deinit();
    const t1 = try laid.rectOf("t1");
    const t2 = try laid.rectOf("t2");
    try testing.expectEqual(t1[1], t2[1]);
    try testing.expect(groupMatrix(&laid, byId(&laid, "r")) == null);
    var room: [32]paint.Item = undefined;
    var first: u32 = 0;
    var base: u32 = 1;
    var annotation: u32 = 2;
    for (textItems(&laid, &room)) |item| {
        if (mem.eql(u8, item.text, "c")) first = item.colour;
        if (mem.eql(u8, item.text, "d")) base = item.colour;
        if (mem.eql(u8, item.text, "q")) annotation = item.colour;
    }
    try testing.expect(first != base);
    try testing.expectEqual(base, annotation);
}

// --- shadow trees from markup (row 19) -------------------------------------------------

const walk_mod = @import("../walk.zig");

/// The element `id` of a page, in its shadow trees too: the first in
/// shadow-including tree order.
fn deepId(laid: *Laid, id: []const u8) *const Node {
    const top = laid.doc.public.node;
    var at: ?*const Node = top;
    while (at) |n| : (at = walk_mod.nextIncludingShadows(n, top)) {
        if (n.kind != tree.ELEMENT) continue;
        if (mem.eql(u8, tree.attributeValue(n, "id") orelse continue, id)) return n;
    }
    std.debug.print("no #{s}\n", .{id});
    unreachable;
}

fn expectDeepRect(laid: *Laid, id: []const u8, expected: [4]i32) !void {
    const r = laid.page.nodeBox(deepId(laid, id)) orelse {
        std.debug.print("#{s}: no box\n", .{id});
        return error.NoBox;
    };
    const got = [4]i32{ px(r.x), px(r.y), px(r.width), px(r.height) };
    if (!mem.eql(i32, &got, &expected)) {
        std.debug.print("#{s}: {any}, expected {any}\n", .{ id, got, expected });
        return error.TestExpectedEqual;
    }
}

/// The style the element `id` was last styled in.
fn styleOf(laid: *Laid, id: []const u8) *const css.Style {
    return laid.page.records.get(deepId(laid, id)).?.style;
}

fn expectInk(laid: *Laid, id: []const u8, argb: u32) !void {
    const got = styleOf(laid, id).text.color.argb;
    if (got != argb) {
        std.debug.print("#{s}: colour {x}, expected {x}\n", .{ id, got, argb });
        return error.TestExpectedEqual;
    }
}

test "shadow trees from markup: the flat tree laid out - a shadow tree in place of its host's children, its slots filled, a fallback where none is assigned, a child assigned to no slot not shown" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 200px }</style>
        \\<div id=h><template shadowrootmode=open><p id=top style="margin: 0">top</p><slot name=a>fallback A</slot><slot>fallback D</slot><slot name=x><b id=fb>fb</b></slot></template><span id=la slot=a>light A</span><span id=no slot=nowhere>gone</span></div>
        \\<div id=w><template shadowrootmode=open><slot>fallback</slot></template>
        \\  </div><div id=e><template shadowrootmode=open><slot>fallback</slot></template><!-- a comment --></div><p id=after style="margin: 0">after</p>
    , 400, 300);
    defer laid.deinit();
    try expectDeepRect(&laid, "top", .{ 0, 0, 200, 16 });
    // The slots of `display: contents`: what they show on one line.
    try expectDeepRect(&laid, "la", .{ 0, 16, 56, 16 });
    try expectDeepRect(&laid, "fb", .{ 136, 16, 16, 16 });
    try expectRect(&laid, "h", .{ 0, 0, 200, 32 });
    try testing.expect(laid.page.nodeBox(byId(&laid, "no")) == null);
    // White space alone is assigned to the default slot, and hides its
    // fallback (as Chrome has it); a comment is not.
    try expectRect(&laid, "w", .{ 0, 32, 200, 0 });
    try expectRect(&laid, "e", .{ 0, 32, 200, 16 });
    try expectRect(&laid, "after", .{ 0, 48, 400, 16 });
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try laid.page.text(.{}, .{}, &out);
    try testing.expectEqualStrings("top\nlight Afallback Dfb\nfallback\nafter", out.items());
    // From a light text before a shadow tree's text to one after it.
    try laid.page.text(.{ .node = byId(&laid, "la").first.?, .offset = 6 }, .{ .node = deepId(&laid, "fb").first.?, .offset = 1 }, &out);
    try testing.expectEqualStrings("Afallback Df", out.items());
}

test "shadow trees from markup: each styled by its own sheets - :host, ::slotted(), ::part() -, inheriting along the flat tree" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } p { color: rgb(255, 0, 0); margin: 0 } #h::part(lbl) { color: rgb(0, 0, 255) } #h { color: rgb(1, 2, 3) }</style>
        \\<div id=h><template shadowrootmode=open><style>:host { display: block; height: 50px; color: rgb(9, 9, 9) } p { color: rgb(0, 128, 0) } ::slotted(span) { color: rgb(0, 0, 255) } span { color: rgb(255, 0, 0) } div { color: rgb(4, 5, 6) }</style><p id=sp>inner</p><span id=pt part=lbl>part</span><div id=wrap><slot></slot></div><i id=si>i</i></template><span id=ls>slotted</span><em id=le>em</em></div><p id=dp>doc</p>
    , 400, 300);
    defer laid.deinit();
    // The tree's own `p`, not the document's; the document's `p` not the
    // tree's.
    try expectInk(&laid, "sp", 0xFF008000);
    try expectInk(&laid, "dp", 0xFFFF0000);
    // The document's rule over `:host`'s for normal declarations; what
    // only `:host` sets. The tree's `p` keeps its margin, which the
    // host's top takes.
    try expectInk(&laid, "h", 0xFF010203);
    try expectRect(&laid, "h", .{ 0, 16, 400, 50 });
    try expectInk(&laid, "si", 0xFF010203);
    // `::slotted(span)`, not the tree's `span`; an element in a slot
    // inherits from the slot, and the slot from what it is in there.
    try expectInk(&laid, "ls", 0xFF0000FF);
    try expectInk(&laid, "le", 0xFF040506);
    // The document's `::part()` over the tree's own rule.
    try expectInk(&laid, "pt", 0xFF0000FF);
}

test "shadow trees from markup: a shadow tree in a shadow tree, a slot put in a slot, a sheet of each tree" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .x { font-size: 8px }</style>
        \\<div id=outer><template shadowrootmode=open><style>.x { color: rgb(0, 128, 0) } div { color: rgb(1, 1, 1) }</style><div id=inner><template shadowrootmode=open><style>::slotted(*) { font-size: 32px } div { color: rgb(2, 2, 2) }</style><div id=in>[<slot></slot>]</div></template><slot id=os></slot></div></template><b id=lb class=x>light</b></div>
    , 400, 300);
    defer laid.deinit();
    // The outer tree's `.x` is not the light `b`'s; the inner tree's
    // `::slotted()` reaches it through the slot put in its slot, over
    // the document's `.x` (both normal: the document's wins).
    try expectInk(&laid, "lb", 0xFF020202);
    try testing.expectEqual(@as(f32, 8), styleOf(&laid, "lb").font.size);
    try expectInk(&laid, "inner", 0xFF010101);
    try expectInk(&laid, "in", 0xFF020202);
    try expectDeepRect(&laid, "lb", .{ 8, 7, 20, 8 });
    try testing.expectEqual(@as(u32, 2), laid.page.trees.count);
}

test "shadow trees from markup: counters and lists along the flat tree" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { counter-reset: c } p { counter-increment: c } p::before { content: counter(c) ". " }</style>
        \\<div id=h><template shadowrootmode=open><style>p { counter-increment: c } p::before { content: counter(c) ": " }</style><p>s</p><slot name=b></slot><slot name=a></slot><ol start=5><slot name=li></slot></ol></template><p slot=a>a</p><p slot=b>b</p><li slot=li>one</li><li slot=li>two</li></div><p>after</p>
    , 400, 300);
    defer laid.deinit();
    try expectTexts(&laid, &.{ "1: ", "2. ", "3. ", "5. ", "6. ", "4. " });
}

test "shadow trees from markup: :hover, :focus and :focus-within up the flat tree - a host has the focus of its shadow tree, but does not show it -, styled again as laid out whole" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } #h:hover { background-color: rgb(0, 255, 0) } #h:focus { color: rgb(0, 0, 255) } #h:focus-visible { outline: 3px solid red }
        \\#h:focus-within { border-color: rgb(1, 2, 3) } #h { border: 1px solid black } #l:hover { color: rgb(255, 0, 0) }</style>
        \\<div id=h><template shadowrootmode=open><style>slot:hover { color: rgb(0, 128, 0) } :host(:hover) { text-decoration: underline }</style><span id=sx>x</span><slot id=sl></slot><input id=f></template><b id=l>l</b><input id=lf></div>
    ;
    var laid: Laid = undefined;
    try laid.init(html, 400, 300);
    defer laid.deinit();
    const hover = state_bits.HTMLSTATE_HOVER;
    // The pointer over the shadow tree's own text: the host hovered, the
    // slot not.
    try testing.expect(try laid.page.setState(deepId(&laid, "sx"), hover, hover));
    try testing.expectEqual(@as(u32, 0xFF00FF00), styleOf(&laid, "h").background.color.argb);
    try expectInk(&laid, "sl", 0xFF000000);
    // The light `b` in the slot: it, its slot and the host hovered.
    try testing.expect(try laid.page.setState(byId(&laid, "l"), hover, hover));
    try expectInk(&laid, "l", 0xFFFF0000);
    try expectInk(&laid, "sl", 0xFF008000);
    try testing.expectEqual(@as(u32, 0xFF00FF00), styleOf(&laid, "h").background.color.argb);
    try testing.expect(try laid.page.setState(byId(&laid, "l"), hover, 0));
    try testing.expectEqual(@as(u32, 0), styleOf(&laid, "h").background.color.argb & 0xFF000000);
    // The focus on a field in a slot: the host has `:focus-within`
    // alone.
    const focus = state_bits.HTMLSTATE_FOCUS;
    _ = try laid.page.setState(byId(&laid, "lf"), focus, focus);
    try expectInk(&laid, "h", 0xFF000000);
    try testing.expectEqual(@as(u32, 0xFF010203), styleOf(&laid, "h").edges.border_color[0].argb);
    // The focus in the shadow tree: the host has `:focus` and
    // `:focus-within`, not `:focus-visible`.
    _ = try laid.page.setState(deepId(&laid, "f"), focus, focus);
    try expectInk(&laid, "h", 0xFF0000FF);
    try testing.expectEqual(@as(u32, 0xFF010203), styleOf(&laid, "h").edges.border_color[0].argb);
    try testing.expectEqual(css.OutlineStyle.none, styleOf(&laid, "h").effects.outline_style);
    // As the page laid out whole with the same states.
    var whole: Laid = undefined;
    try whole.init(html, 400, 300);
    defer whole.deinit();
    whole.page.user.focus = deepId(&whole, "f");
    // A text field shows its focus (`:focus-visible`), however given.
    try testing.expect(laid.page.user.focus_visible);
    whole.page.user.focus_visible = true;
    try whole.page.layOut(400, 300);
    try testing.expectEqual(drawnHash(whole.page), drawnHash(laid.page));
}

test "shadow trees from markup: Tab goes through each shadow tree in its host's place, a slot's elements in the slot's, a host that delegates the focus to its first field" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><a id=a href=x>a</a><input id=b tabindex=1>
        \\<div id=h><template shadowrootmode=open><input id=s1><slot></slot><input id=s2><input id=s3 tabindex=2></template><input id=l1></div>
        \\<div id=d><template shadowrootmode=open shadowrootdelegatesfocus><span id=dt>text</span><input id=t1><input id=t2></template></div>
        \\<div id=e tabindex=0><template shadowrootmode=open><input id=u1></template></div>
        \\<div id=n tabindex=-1><template shadowrootmode=open><input id=skipped></template></div><input id=z>
    , 400, 300);
    defer laid.deinit();
    // As Chrome goes: `b, a, s3, s1, l1, s2, t1, t2, e, u1, z`.
    const order = [_][]const u8{ "b", "a", "s3", "s1", "l1", "s2", "t1", "t2", "e", "u1", "z", "b" };
    for (order) |id| {
        _ = try laid.page.key(html_api.HTMLKEY_TAB);
        try testing.expectEqual(deepId(&laid, id), laid.page.user.focus.?);
    }
    // A press on the text of a host that delegates the focus: its first
    // field; the field it has kept, where it has one already.
    const dt = deepId(&laid, "dt");
    const r = laid.page.nodeBox(dt).?;
    _ = try laid.page.activate(dt.first.?, r.x + 1, r.y + 1);
    try testing.expectEqual(deepId(&laid, "t1"), laid.page.user.focus.?);
    _ = try laid.page.key(html_api.HTMLKEY_TAB);
    try testing.expectEqual(deepId(&laid, "t2"), laid.page.user.focus.?);
    _ = try laid.page.activate(dt.first.?, r.x + 1, r.y + 1);
    try testing.expectEqual(deepId(&laid, "t2"), laid.page.user.focus.?);
}

test "shadow trees from markup: the focus a host delegates - to the field in its tree that says autofocus, through a host in it that delegates it too, past one not shown" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><div id=d><template shadowrootmode=open shadowrootdelegatesfocus><span id=dt>text</span><input id=t1><input id=t2 autofocus></template></div>
        \\<div id=o><template shadowrootmode=open shadowrootdelegatesfocus><span id=ot>text</span><input id=hidden style="display: none"><div id=i><template shadowrootmode=open shadowrootdelegatesfocus><input id=deep></template></div><input id=after></template></div>
    , 400, 300);
    defer laid.deinit();
    for ([_][2][]const u8{ .{ "dt", "t2" }, .{ "ot", "deep" } }) |c| {
        const n = deepId(&laid, c[0]);
        const r = laid.page.nodeBox(n).?;
        _ = try laid.page.activate(n.first.?, r.x + 1, r.y + 1);
        try testing.expectEqual(deepId(&laid, c[1]), laid.page.user.focus.?);
    }
}

test "shadow trees from markup: a host that delegates the focus through thirty hosts in each other that delegate it, none of them with a field: each searched once" {
    var markup: std.ArrayList(u8) = .empty;
    defer markup.deinit(testing.allocator);
    const a = testing.allocator;
    try markup.appendSlice(a, "<!DOCTYPE html><div id=o><template shadowrootmode=open shadowrootdelegatesfocus><span id=t>x</span>");
    for (0..30) |_| try markup.appendSlice(a, "<div autofocus><template shadowrootmode=open shadowrootdelegatesfocus>");
    try markup.appendSlice(a, "<p>end</p>");
    for (0..30) |_| try markup.appendSlice(a, "</template></div>");
    try markup.appendSlice(a, "</template></div>");
    var laid: Laid = undefined;
    try laid.init(markup.items, 400, 300);
    defer laid.deinit();
    const t = deepId(&laid, "t");
    const r = laid.page.nodeBox(t).?;
    _ = try laid.page.activate(t.first.?, r.x + 1, r.y + 1);
    try testing.expect(laid.page.user.focus == null);
}

test "shadow trees from markup: an inline <svg> with a host in its <foreignObject> - the marks of :has() its own elements', past the host's shadow tree" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>rect:has(+ circle) { fill: red } circle:has(+ ellipse) { fill: blue }</style>
        \\<svg id=i width=50 height=30><foreignObject><div><template shadowrootmode=open><b></b><i></i></template></div></foreignObject><rect width=10 height=5 /><circle r=2 /><ellipse rx=1 ry=1 /></svg>
    , 400, 300);
    defer laid.deinit();
    const file = laid.pictures.fileText();
    const rect = mem.indexOf(u8, file, "<rect").?;
    const circle = mem.indexOf(u8, file, "<circle").?;
    const ellipse = mem.indexOf(u8, file, "<ellipse").?;
    if (mem.indexOf(u8, file[rect..circle], "fill:#ff0000") == null or mem.indexOf(u8, file[circle..ellipse], "fill:#0000ff") == null) {
        std.debug.print("{s}\n", .{file});
        return error.TestUnexpectedResult;
    }
}

/// The colours of the squares painted for the element `id`.
fn rectColoursOf(laid: *Laid, id: []const u8, into: []u32) []u32 {
    const node = byId(laid, id);
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == node and n < into.len) {
            into[n] = item.colour;
            n += 1;
        }
    }
    return into[0..n];
}

test "fields disabled (1.57) as Chrome 158 greys them, by their own disabled or a disabled fieldset's, what its first legend holds left enabled: the sheet's colours - a field's #545454 on its faded ground, a button's text faded, a select's GrayText -, the frames of a line of text and of a button drawn in Chrome's own colours for one disabled, a checkbox and a range drawn in them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<input id=t disabled><button id=b disabled>b</button><select id=s disabled><option>o</select><input id=c type=checkbox checked disabled><input id=g type=range disabled>
        \\<fieldset disabled><legend><input id=lt><button id=lb>l</button></legend><input id=ft><button id=fb>f</button><input id=fc type=checkbox></fieldset>
        \\<input id=e><button id=eb>e</button><input id=ec type=checkbox>
    , 600, 300);
    defer laid.deinit();
    try expectInk(&laid, "t", 0xFF545454);
    try expectInk(&laid, "ft", 0xFF545454);
    try expectInk(&laid, "lt", 0xFF000000);
    try expectInk(&laid, "b", 0x4D101010);
    try expectInk(&laid, "fb", 0x4D101010);
    try expectInk(&laid, "lb", 0xFF000000);
    try expectInk(&laid, "s", 0xFF808080);
    try testing.expectEqual(@as(u32, 0x4DEFEFEF), recordStyle(&laid, "t").background.color.argb);
    try testing.expectEqual(@as(u32, 0x4D767676), recordStyle(&laid, "t").edges.border_color[0].argb);
    try testing.expectEqual(@as(u32, 0x4DEFEFEF), recordStyle(&laid, "b").background.color.argb);
    // Drawn as the system draws a field: Chrome's lighter layer under
    // its white, its line faded; a button's fill.
    var colours: [16]u32 = undefined;
    try testing.expectEqualSlices(u32, &.{ 0xADF5F5F5, 0x5E7F7F7F, 0x5E7F7F7F, 0x5E7F7F7F, 0x5E7F7F7F }, rectColoursOf(&laid, "t", &colours));
    try testing.expectEqualSlices(u32, &.{ 0xADF5F5F5, 0x5E7F7F7F, 0x5E7F7F7F, 0x5E7F7F7F, 0x5E7F7F7F }, rectColoursOf(&laid, "ft", &colours));
    try testing.expectEqualSlices(u32, &.{ 0xFFFFFFFF, 0xFF767676, 0xFF767676, 0xFF767676, 0xFF767676 }, rectColoursOf(&laid, "lt", &colours));
    try testing.expectEqual(@as(u32, 0x70D8D8D8), rectColoursOf(&laid, "b", &colours)[0]);
    try testing.expectEqual(@as(u32, 0xFFEFEFEF), rectColoursOf(&laid, "eb", &colours)[0]);
    const c = widgetOf(&laid, "c").?;
    try testing.expect(c.checked);
    try testing.expectEqual(@as(u32, 0x33A9A9A9), c.lighten);
    try testing.expectEqual(@as(u32, 0x99FFFFFF), c.ground);
    try testing.expectEqual(@as(u32, 0x4D767676), c.accent);
    try testing.expectEqual(@as(u32, 0x33A9A9A9), widgetOf(&laid, "fc").?.lighten);
    try testing.expectEqual(@as(u32, 0), widgetOf(&laid, "ec").?.lighten);
    try testing.expectEqual(@as(u32, 0xFFCBCBCB), widgetOf(&laid, "g").?.accent);
}

test "checkboxes, radio buttons and ranges in Chrome 158's colours (1.57): the light scheme's and the dark's - by color-scheme, light-dark() too where the user prefers dark -, enabled and disabled, an accent-color that stands out too little drawn in the other scheme, a file field's button drawn as the system draws a button" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .d { color-scheme: dark }</style>
        \\<input id=lc type=checkbox checked><input id=lg type=range>
        \\<div class=d><input id=dc type=checkbox checked><input id=dr type=radio><input id=dg type=range><input id=dd type=checkbox disabled checked><input id=dgd type=range disabled></div>
        \\<input id=y type=checkbox checked style="accent-color: yellow"><input id=m class=d type=checkbox checked style="accent-color: #800000"><input id=n type=checkbox checked style="accent-color: #800000">
        \\<input id=f type=file>
    , 600, 300);
    defer laid.deinit();
    const lc = widgetOf(&laid, "lc").?;
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), lc.ground);
    try testing.expectEqual(@as(u32, 0xFF767676), lc.frame);
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), lc.on_accent);
    const lg = widgetOf(&laid, "lg").?;
    try testing.expectEqual(@as(u32, 0xFFEFEFEF), lg.track);
    try testing.expectEqual(@as(u32, 0x80767676), lg.frame);
    const dc = widgetOf(&laid, "dc").?;
    try testing.expectEqual(@as(u32, 0xFF3B3B3B), dc.ground);
    try testing.expectEqual(@as(u32, 0xFF99C8FF), dc.accent);
    try testing.expectEqual(@as(u32, 0xFF3B3B3B), dc.on_accent);
    try testing.expectEqual(@as(u32, 0xFF858585), widgetOf(&laid, "dr").?.frame);
    const dg = widgetOf(&laid, "dg").?;
    try testing.expectEqual(@as(u32, 0xFF3B3B3B), dg.track);
    try testing.expectEqual(@as(u32, 0xFF858585), dg.frame);
    try testing.expectEqual(@as(u32, 0xFF99C8FF), dg.accent);
    const dd = widgetOf(&laid, "dd").?;
    try testing.expectEqual(@as(u32, 0xFF3B3B3B), dd.lighten);
    try testing.expectEqual(@as(u32, 0xFF626262), dd.frame);
    try testing.expectEqual(@as(u32, 0xFF757575), dd.accent);
    const dgd = widgetOf(&laid, "dgd").?;
    try testing.expectEqual(@as(u32, 0xFF363636), dgd.track);
    try testing.expectEqual(@as(u32, 0xFF757575), dgd.accent);
    // Yellow on white, dark red on #3B3B3B: in the other scheme.
    const y = widgetOf(&laid, "y").?;
    try testing.expectEqual(@as(u32, 0xFFFFFF00), y.accent);
    try testing.expectEqual(@as(u32, 0xFF3B3B3B), y.on_accent);
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), widgetOf(&laid, "m").?.ground);
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), widgetOf(&laid, "n").?.on_accent);
    var colours: [16]u32 = undefined;
    const f = rectColoursOf(&laid, "f", &colours);
    try testing.expect(f.len >= 2);
    try testing.expectEqual(@as(u32, 0xFFEFEFEF), f[0]);
    try testing.expectEqual(@as(u32, 0xFF767676), f[1]);
}

fn ticksOf(laid: *Laid, id: []const u8, into: [][4]i32) [][4]i32 {
    const node = byId(laid, id);
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == node and n < into.len) {
            into[n] = .{ px(item.x), px(item.y), px(item.width), px(item.height) };
            n += 1;
        }
    }
    return into[0..n];
}

test "a range's tick marks (1.57) as Chrome 158 draws them for its <datalist>: the range 22 pixels high, each tick 1 by 4 pixels in its colour 7 below its middle, where the middle of its thumb is at that value - right to left too -, none for an option disabled, empty, not a valid floating-point number, past its ends or off its step; a checkbox's padding and border taken away, a range's track over its border box and its thumb past a box less high, the page's background and border not drawn under either" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } input { display: block; margin: 0 }</style>
        \\<datalist id=l><option value="0"><option value="-30"><option value="30"><option value="50"><option value="35"><option value="200"><option value="-100"><option value=""><option value="100" disabled><option value=" 80"><option value="+90"><option value="9e1"><option value=".7e2"></datalist>
        \\<input id=a type=range min=-100 max=100 value=0 step=10 list=l>
        \\<input id=e type=range min=-100 max=100 value=0 step=10 list=l dir=rtl>
        \\<input id=f type=range min=-100 max=100 value=0 step=any list=l style="width: 200px">
        \\<input id=n type=range list=none>
        \\<input id=c type=checkbox style="padding: 5px; border: 3px solid red; background: yellow">
        \\<input id=g type=range style="padding: 3px 5px; border: 2px solid red; background: yellow">
        \\<input id=s type=range style="height: 4px">
    , 600, 400);
    defer laid.deinit();
    try expectRect(&laid, "a", .{ 0, 0, 129, 22 });
    try expectRect(&laid, "n", .{ 0, 66, 129, 16 });
    try expectRect(&laid, "c", .{ 0, 82, 13, 13 });
    try expectRect(&laid, "g", .{ 0, 95, 143, 26 });
    var room: [16][4]i32 = undefined;
    const a = ticksOf(&laid, "a", &room);
    try testing.expectEqual(@as(usize, 7), a.len);
    for (a, [_]i32{ 64, 47, 80, 92, 7, 114, 103 }) |t, x| try testing.expectEqual([4]i32{ x, 18, 1, 4 }, t);
    try testing.expectEqual(@as(u32, 0xFF9D968E), styleOf(&laid, "a").text.color.argb);
    const e = ticksOf(&laid, "e", &room);
    try testing.expectEqual(@as(usize, 7), e.len);
    for (e, [_]i32{ 64, 80, 47, 35, 120, 13, 24 }) |t, x| try testing.expectEqual([4]i32{ x, 40, 1, 4 }, t);
    const f = ticksOf(&laid, "f", &room);
    try testing.expectEqual(@as(usize, 8), f.len);
    for (f, [_]i32{ 99, 71, 127, 145, 131, 7, 182, 163 }) |t, x| try testing.expectEqual([4]i32{ x, 62, 1, 4 }, t);
    try testing.expectEqual(@as(usize, 0), ticksOf(&laid, "n", &room).len);
    try testing.expectEqual(@as(usize, 0), ticksOf(&laid, "c", &room).len);
    try testing.expectEqual(@as(usize, 0), ticksOf(&laid, "g", &room).len);
    try testing.expectEqual(@as(f32, 13), widgetOf(&laid, "c").?.width);
    const g = widgetOf(&laid, "g").?;
    try testing.expectEqual([4]f32{ 0, 0, 143, 26 }, [4]f32{ g.x, g.y, g.width, g.height });
    try testing.expectEqual([4]f32{ 7, 5, 129, 16 }, [4]f32{ g.inner.?.x, g.inner.?.y, g.inner.?.width, g.inner.?.height });
    const s = widgetOf(&laid, "s").?;
    try testing.expectEqual([2]f32{ 6, 4 }, [2]f32{ s.y, s.height });
    const valid = @import("../page/fields.zig").validNumber;
    try testing.expectEqual(@as(?f64, -0.5), valid("-.5"));
    try testing.expectEqual(@as(?f64, 70), valid(".7e2"));
    for ([_][]const u8{ "1.", "1e", "+1", " 1", "1 ", "-", ".", "e5", "1x" }) |text| try testing.expectEqual(@as(?f64, null), valid(text));
}

test "a checkbox and a radio button the system draws (1.57) in a style without padding or border, as Blink's AdjustCheckboxStyle resets them: an inline block, a flex container, a grid and a table cell around one as wide as Chrome 158 makes them, one of appearance: none with its own; painted again in that style when hovered" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } div { background: red } .h:hover { outline: 2px solid blue; border-color: green }</style>
        \\<div id=i style="display: inline-block"><input id=c class=h type=checkbox style="padding: 10px; border: 5px solid"></div><br>
        \\<div id=f style="display: inline-flex"><input id=r type=radio style="padding: 10px; border: 5px solid"></div><br>
        \\<div id=g style="display: inline-grid"><input type=checkbox style="padding: 10px; border: 5px solid"></div><br>
        \\<table id=t style="border-spacing: 0"><tr><td style="padding: 0"><input type=checkbox style="padding: 10px; border: 5px solid"></table>
        \\<div id=n style="display: inline-block"><input id=k type=checkbox style="appearance: none; padding: 10px; border: 5px solid"></div>
    ;
    var laid: Laid = undefined;
    try laid.init(html, 400, 300);
    defer laid.deinit();
    var whole: Laid = undefined;
    try whole.init(html, 400, 300);
    defer whole.deinit();
    for ([_][]const u8{ "i", "f", "g", "t", "n" }, [_]i32{ 20, 21, 20, 20, 37 }) |id, width| {
        const r = try laid.rectOf(id);
        if (r[2] != width) {
            std.debug.print("#{s}: {d} wide, expected {d}\n", .{ id, r[2], width });
            return error.TestExpectedEqual;
        }
    }
    // Each where Chrome places it in what holds it: past its margins.
    for ([_][2][]const u8{ .{ "i", "c" }, .{ "f", "r" }, .{ "n", "k" } }, [_][4]i32{ .{ 4, 3, 13, 13 }, .{ 5, 3, 13, 13 }, .{ 4, 3, 30, 30 } }) |pair, at| {
        const outer = try laid.rectOf(pair[0]);
        const inner = try laid.rectOf(pair[1]);
        try testing.expectEqual(at, [4]i32{ inner[0] - outer[0], inner[1] - outer[1], inner[2], inner[3] });
    }
    // What its box is drawn and hit in: no padding, no border, as
    // `getComputedStyle` reads them in Chrome; the cascade's own kept.
    const Find = struct {
        fn of(box: *const Box, node: *const Node) ?*const Box {
            if (box.node == node) return box;
            var child = box.first;
            while (child) |k| : (child = k.next) {
                if (of(k, node)) |found| return found;
            }
            return null;
        }
    };
    const c = Find.of(laid.page.root.?, byId(&laid, "c")).?;
    try testing.expectEqual(@as(f32, 0), c.style.edges.padding[0].px);
    try testing.expectEqual(css.BorderStyle.none, c.style.edges.border_style[0]);
    try testing.expectEqual(@as(f32, 10), styleOf(&laid, "c").edges.padding[0].px);
    try testing.expectEqual(c.style.edges.margin, styleOf(&laid, "c").edges.margin);
    // Its outline and border colour when hovered painted again, in a
    // style made of its new one as its first was.
    const hover = state_bits.HTMLSTATE_HOVER;
    try expectRestyled(&laid, &whole, "c", hover, hover, .painted);
    try testing.expectEqual(css.BorderStyle.none, Find.of(laid.page.root.?, byId(&laid, "c")).?.style.edges.border_style[0]);
    try expectRestyled(&laid, &whole, "c", hover, 0, .painted);
}
