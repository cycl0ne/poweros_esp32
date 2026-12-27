// SPDX-License-Identifier: MIT
//! Host tests of css.library: the library made from its ROM tag on the
//! ROM's exec, every call made through its jump table, and nothing left
//! behind. The reading and the cascade themselves are tested in their
//! module (style/).

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const utility = sdk.utility;
const host = @import("host_rom");
const kexec = host.exec;
const css_init = @import("../css_init.zig");

const testing = std.testing;
const CSSBase = sdk.interface.css.CSSBase;

test {
    _ = @import("../css_lvo.zig");
    _ = @import("left_r41.zig");
}

/// Memory lent to exec, for the sheets, the cascade and its styles.
var lent: [1024 * 1024]u8 align(16) = undefined;

/// The library made and opened, with utility.library it sorts with;
/// given back by `close`.
const Rig = struct {
    region: *sdk.exec.MemHeader,
    library: *sdk.exec.Library,
    utility_library: *sdk.exec.Library,
    cb: *CSSBase,

    fn open() !Rig {
        try kexec.setUp();
        const sys = kexec.SysBase.iface();
        const region = sys.AddMemList(lent.len, sdk.exec.MEMF_ANY, 0, &lent, "lent").?;
        _ = try host.unicode.makeForTests();
        const utility_made = kexec.InitResident(kexec.SysBase, &host.utility.utility_library_tag, null) orelse return error.NoUtility;
        const made = kexec.InitResident(kexec.SysBase, &css_init.css_library_tag, null) orelse return error.NoLibrary;
        const cb: *CSSBase = @ptrCast(sys.OpenLibrary(css.CSSNAME, css.CSS_VERSION) orelse return error.NoBase);
        return .{ .region = region, .library = @ptrCast(@alignCast(made)), .utility_library = @ptrCast(@alignCast(utility_made)), .cb = cb };
    }

    fn close(rig: Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.cb.lib());
        _ = sys.RemLibrary(rig.library);
        // The last closer closed utility.library: nothing has it open.
        try testing.expectEqual(@as(u16, 0), rig.utility_library.open_cnt);
        host.utility.freeForTests(@ptrCast(@alignCast(rig.utility_library)));
        try kexec.expectNoLeaks();
        // Every sheet, cascade and selector given back.
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        sys.Remove(&rig.region.node);
        kexec.deinit();
    }
};

test "a selector's :has() through the jump table: added, and answered after the walk that looks ahead" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const cascade = cb.CreateCascadeTagList(null).?;
    const text = "div:has(> p.x), p:nth-last-child(1 of .x)";
    const query = cb.ParseSelector(text, text.len).?;
    const plain_text = "p";
    const plain = cb.ParseSelector(plain_text, plain_text.len).?;
    try testing.expect(!cb.CascadeUsesHas(cascade));
    try testing.expect(cb.AddSelector(cascade, plain));
    try testing.expect(!cb.CascadeUsesHas(cascade));
    try testing.expect(cb.AddSelector(cascade, query));
    try testing.expect(cb.CascadeUsesHas(cascade));
    try testing.expectEqual(@as(u32, 1), cb.CascadeMarkWords(cascade));

    // <div><p class=x/><p/></div><div><p/></div>, each with its word.
    var marks = [_]u32{0} ** 5;
    const x = [_][*:0]const u8{"x"};
    var nodes = [_]css.Element{
        .{ .name = "div", .flags = .{ .root = true }, .index = 1, .count = 2 },
        .{ .name = "p", .classes = &x, .class_count = 1, .index = 1, .count = 2, .type_index = 1, .type_count = 2, .flags = .{ .empty = true } },
        .{ .name = "p", .index = 2, .count = 2, .type_index = 2, .type_count = 2, .flags = .{ .empty = true } },
        .{ .name = "div", .flags = .{ .root = true }, .index = 2, .count = 2, .type_index = 2, .type_count = 2 },
        .{ .name = "p", .flags = .{ .empty = true } },
    };
    for (&nodes, 0..) |*n, i| n.marks = marks[i..].ptr;
    // Which nodes the walk enters inside which: 0 (1 2) 3 (4).
    const Walk = struct {
        fn run(base: *CSSBase, c: *css.Cascade, all: []const css.Element, styles: bool, q: *const css.Selector, found: *[5]bool) !void {
            const shape = [_]struct { node: usize, children: []const usize }{
                .{ .node = 0, .children = &.{ 1, 2 } },
                .{ .node = 3, .children = &.{4} },
            };
            for (shape) |top| {
                try enter(base, c, &all[top.node], styles);
                if (styles) found[top.node] = base.MatchSelector(c, q);
                for (top.children) |child| {
                    try enter(base, c, &all[child], styles);
                    if (styles) found[child] = base.MatchSelector(c, q);
                    base.LeaveElement(c);
                }
                base.LeaveElement(c);
            }
        }
        fn enter(base: *CSSBase, c: *css.Cascade, e: *const css.Element, styles: bool) !void {
            if (styles) {
                _ = base.StyleElement(c, e) orelse return error.NoStyle;
            } else if (!base.MarkElement(c, e)) return error.NoMark;
        }
    };
    var found = [_]bool{false} ** 5;
    try Walk.run(cb, cascade, &nodes, false, query, &found);
    cb.ResetCascade(cascade, null);
    try Walk.run(cb, cascade, &nodes, true, query, &found);
    // The first div has a p.x child; the p.x is the last of the .x.
    try testing.expectEqualSlices(bool, &.{ true, true, false, false, false }, &found);

    // `:scope` the element made it while it is open; before and after
    // it, the root.
    const scoped_text = ":scope";
    const scoped = cb.ParseSelector(scoped_text, scoped_text.len).?;
    cb.ResetCascade(cascade, null);
    var scope_found = [_]bool{false} ** 3;
    _ = cb.StyleElement(cascade, &nodes[0]).?;
    scope_found[0] = cb.MatchSelector(cascade, scoped);
    _ = cb.StyleElement(cascade, &nodes[1]).?;
    cb.ScopeElement(cascade);
    scope_found[1] = cb.MatchSelector(cascade, scoped);
    cb.LeaveElement(cascade);
    _ = cb.StyleElement(cascade, &nodes[2]).?;
    scope_found[2] = cb.MatchSelector(cascade, scoped);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    try testing.expectEqualSlices(bool, &.{ true, true, false }, &scope_found);
    cb.DisposeSelector(scoped);

    cb.DisposeCascade(cascade);
    cb.DisposeSelector(query);
    cb.DisposeSelector(plain);
    try rig.close();
}

test "a page styled through the jump table: sheets, an import, a style attribute, a pseudo-element" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const system = "p { display: block; margin: 1em 0 } a { color: blue }";
    const page = "@import 'base.css' layer(base); @media (min-width: 1200px) { p { color: green } } .intro::before { content: 'x'; color: red }";
    const base = "p { color: purple !important } p.intro { font-size: 2em }";
    const system_tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Origin, .data = @intFromEnum(css.Origin.user_agent) },
        .{},
    };
    const system_sheet = cb.ParseSheetTagList(system, system.len, &system_tags).?;
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    try testing.expectEqualStrings("base.css", std.mem.span(cb.SheetImport(page_sheet, 0).?));
    try testing.expect(cb.SheetImport(page_sheet, 1) == null);
    const base_sheet = cb.ParseSheetTagList(base, base.len, null).?;
    try testing.expect(cb.ImportSheet(page_sheet, 0, base_sheet));
    try testing.expect(!cb.ImportSheet(page_sheet, 1, base_sheet));

    const tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Width, .data = 800 },
        .{ .tag = css.CSSA_Height, .data = 600 },
        .{},
    };
    const cascade = cb.CreateCascadeTagList(&tags).?;
    try testing.expect(cb.AddSheet(cascade, system_sheet));
    try testing.expect(cb.AddSheet(cascade, page_sheet));
    try testing.expect(!cb.CascadeUsesHas(cascade));
    try testing.expectEqual(@as(u32, 0), cb.CascadeMarkWords(cascade));

    const attribute = "margin-left: 3px";
    const block = cb.ParseDeclarations(attribute, attribute.len).?;
    const classes = [_][*:0]const u8{"intro"};
    const body = css.Element{ .name = "body", .flags = .{ .root = true } };
    const p = css.Element{ .name = "p", .classes = &classes, .class_count = 1, .style = block, .flags = .{ .empty = true } };

    const body_style = cb.StyleElement(cascade, &body).?;
    const p_style = cb.StyleElement(cascade, &p).?;
    // The import's important declaration over the system's and the
    // page's; the size from the import's layer; the attribute's margin.
    try testing.expectEqual(@as(u32, 0xFF800080), p_style.text.color.argb);
    try testing.expectEqual(@as(f32, 32), p_style.font.size);
    try testing.expectEqual(@as(f32, 3), p_style.edges.margin[3].value.px);
    try testing.expectEqual(@as(f32, 32), p_style.edges.margin[0].value.px);
    try testing.expectEqual(css.DisplayOutside.block, p_style.box.display.outside);
    try testing.expectEqual(@as(f32, 16), body_style.font.size);
    const before = cb.StylePseudo(cascade, css.CSSPE_BEFORE).?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), before.text.color.argb);
    try testing.expect(cb.StylePseudo(cascade, css.CSSPE_AFTER) == null);
    try testing.expect(cb.StylePseudo(cascade, 999) == null);

    const selector_text = "body > p.intro:first-child";
    const selector = cb.ParseSelector(selector_text, selector_text.len).?;
    try testing.expect(cb.MatchSelector(cascade, selector));
    const wrong = "body > p.other";
    const other = cb.ParseSelector(wrong, wrong.len).?;
    try testing.expect(!cb.MatchSelector(cascade, other));
    try testing.expect(cb.ParseSelector("p >", 3) == null);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    // Nothing open: nothing matches, and leaving again does nothing.
    try testing.expect(!cb.MatchSelector(cascade, selector));
    cb.LeaveElement(cascade);

    // A wider window: the media rule holds now, below the import's
    // important colour still.
    const wider = [_]utility.TagItem{
        .{ .tag = css.CSSA_Width, .data = 1600 },
        .{},
    };
    cb.ResetCascade(cascade, &wider);
    _ = cb.StyleElement(cascade, &body).?;
    const plain = css.Element{ .name = "p" };
    const wide = cb.StyleElement(cascade, &plain).?;
    try testing.expectEqual(@as(u32, 0xFF800080), wide.text.color.argb);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeSelector(selector);
    cb.DisposeSelector(other);
    cb.DisposeSelector(null);
    cb.DisposeDeclarations(block);
    cb.DisposeDeclarations(null);
    cb.DisposeCascade(cascade);
    cb.DisposeCascade(null);
    cb.DisposeSheet(system_sheet);
    cb.DisposeSheet(page_sheet);
    cb.DisposeSheet(null);
    try rig.close();
}

test "the first line and the first letter (1.7): StyleOver, and the properties they take" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\div::first-line { color: red; margin-left: 9px }
        \\p::first-line { font-size: 24px; text-indent: 5px }
        \\p::first-letter { font-size: 30px; margin-left: 4px; display: block; --mark: yes }
        \\em { color: blue; font-size: 0.5em }
        \\em::before { content: 'x'; font-weight: bold }
    ;
    const sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const attribute = "letter-spacing: 2px";
    const block = cb.ParseDeclarations(attribute, attribute.len).?;
    const div = css.Element{ .name = "div", .flags = .{ .root = true } };
    const p = css.Element{ .name = "p" };
    const em = css.Element{ .name = "em", .style = block };

    const div_style = cb.StyleElement(cascade, &div).?;
    // The block's own first line: its colour, but not a margin.
    const div_line = cb.StyleOver(cascade, css.CSSPE_FIRST_LINE, 0, div_style).?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), div_line.text.color.argb);
    try testing.expectEqual(@as(f32, 0), div_line.edges.margin[3].value.px);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_FIRST_LETTER, 0, div_style) == null);

    const p_style = cb.StyleElement(cascade, &p).?;
    // div's first line is p's: div's ::first-line over p's style, then
    // p's own over that. Not `text-indent`, which is the block's.
    const over_p = cb.StyleOver(cascade, css.CSSPE_FIRST_LINE, 1, p_style).?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), over_p.text.color.argb);
    const p_line = cb.StyleOver(cascade, css.CSSPE_FIRST_LINE, 0, over_p).?;
    try testing.expectEqual(@as(f32, 24), p_line.font.size);
    try testing.expectEqual(@as(u32, 0xFFFF0000), p_line.text.color.argb);
    try testing.expectEqual(@as(f32, 0), p_line.text.text_indent.value.px);
    // StylePseudo takes only the first line's properties as well.
    const p_pseudo = cb.StylePseudo(cascade, css.CSSPE_FIRST_LINE).?;
    try testing.expectEqual(@as(f32, 24), p_pseudo.font.size);
    try testing.expectEqual(@as(f32, 0), p_pseudo.text.text_indent.value.px);

    // The em on p's first line: its own rules and its style attribute,
    // over p's first line - half of 24 pixels.
    _ = cb.StyleElement(cascade, &em).?;
    const em_line = cb.StyleOver(cascade, css.CSSPE_NONE, 0, p_line).?;
    try testing.expectEqual(@as(u32, 0xFF0000FF), em_line.text.color.argb);
    try testing.expectEqual(@as(f32, 12), em_line.font.size);
    try testing.expectEqual(@as(f32, 2), em_line.text.letter_spacing.value.px);
    // p's first letter, in the em: its colour the em's; its margin, but
    // not its display.
    const letter = cb.StyleOver(cascade, css.CSSPE_FIRST_LETTER, 1, em_line).?;
    try testing.expectEqual(@as(f32, 30), letter.font.size);
    try testing.expectEqual(@as(u32, 0xFF0000FF), letter.text.color.argb);
    try testing.expectEqual(@as(f32, 4), letter.edges.margin[3].value.px);
    try testing.expectEqual(css.DisplayOutside.@"inline", letter.box.display.outside);
    try testing.expectEqual(@as(u32, 1), letter.custom.count);
    // Nothing else.
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_FIRST_LETTER, 2, em_line) == null);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_FIRST_LETTER, 3, em_line) == null);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_NONE, 1, em_line) == null);
    // The em's ::before on the line: its own weight, the em's colour
    // there; its ::after has no content.
    const before = cb.StyleOver(cascade, css.CSSPE_BEFORE, 0, em_line).?;
    try testing.expectEqual(@as(f32, 700), before.font.weight);
    try testing.expectEqual(@as(u32, 0xFF0000FF), before.text.color.argb);
    try testing.expectEqual(@as(f32, 12), before.font.size);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_AFTER, 0, em_line) == null);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_BEFORE, 1, em_line) == null);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_MARKER, 0, em_line) == null);
    try testing.expect(cb.StyleOver(cascade, 999, 0, em_line) == null);
    cb.LeaveElement(cascade);
    // An element left since p was entered: p is not styled again.
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_NONE, 0, over_p) == null);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_FIRST_LINE, 0, over_p) != null);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_FIRST_LINE, 0, div_style) == null);

    cb.DisposeDeclarations(block);
    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "a selection's colours (1.7): StyleOver styles ::selection where a rule names it, and only there" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\p::selection { color: white; background-color: navy; margin-left: 3px }
        \\p { color: green }
    ;
    const sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const div = css.Element{ .name = "div", .flags = .{ .root = true } };
    const p = css.Element{ .name = "p" };

    // No rule names the div's: no style made for it.
    const div_style = cb.StyleElement(cascade, &div).?;
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_SELECTION, 0, div_style) == null);
    const p_style = cb.StyleElement(cascade, &p).?;
    const marked = cb.StyleOver(cascade, css.CSSPE_SELECTION, 0, p_style).?;
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), marked.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF000080), marked.background.color.argb);
    // Only of the element entered last.
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_SELECTION, 1, p_style) == null);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

/// A hint of its name and value, the value's length worked out.
fn hint(comptime name: [*:0]const u8, comptime value: []const u8) css.Hint {
    return .{ .name = name, .value = value.ptr, .length = value.len };
}

test "an element's strings the caller's for the call only: the cascade keeps those later selectors read" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const sheet_text = "#outer > .inner + rect[width='10'] { fill: green } g:lang(de) > rect { stroke: blue }";
    const sheet = cb.ParseSheetTagList(sheet_text, sheet_text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    // One room for every element's strings, written again for each, as
    // svg.datatype hands them.
    var room: [64]u8 = undefined;
    const Strings = struct {
        fn put(at: []u8, text: []const u8) [*:0]const u8 {
            @memcpy(at[0..text.len], text);
            at[text.len] = 0;
            return @ptrCast(at.ptr);
        }
    };
    var outer = css.Element{ .name = "g", .id = Strings.put(room[0..], "outer"), .lang = Strings.put(room[8..], "de-AT"), .flags = .{ .not_html = true, .root = true } };
    _ = cb.StyleElement(cascade, &outer).?;
    var classes = [_][*:0]const u8{Strings.put(room[0..], "inner")};
    const inner = css.Element{ .name = "g", .classes = &classes, .class_count = 1, .index = 1, .count = 2, .flags = .{ .not_html = true } };
    _ = cb.StyleElement(cascade, &inner).?;
    cb.LeaveElement(cascade);
    @memset(&room, 'x');
    const attributes = [_]css.Attribute{.{ .name = Strings.put(room[0..], "width"), .value = Strings.put(room[8..], "10") }};
    const rect = css.Element{ .name = "rect", .attributes = &attributes, .attribute_count = 1, .index = 2, .count = 2, .flags = .{ .not_html = true } };
    const style = cb.StyleElement(cascade, &rect).?;
    @memset(&room, 'x');
    try testing.expectEqual(@as(u32, 0xFF008000), style.painting.fill.colour.argb);
    try testing.expectEqual(css.PaintKind.colour, style.painting.stroke.kind);
    try testing.expectEqual(@as(u32, 0xFF0000FF), style.painting.stroke.colour.argb);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "presentational hints (1.2): each value alone, unitless lengths, SVG 1.1's words, an ICC colour" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const hints = [_]css.Hint{
        hint("fill", "red icc-color(acmecmyk, 0.11, 0.48, 0.83, 0.00)"),
        hint("stroke-width", "2"),
        hint("font-size", " 48 "),
        // A `;` is in the value, not the end of it: passed over.
        hint("stroke", "blue; fill: green"),
        hint("fill-opacity", "0.5 !important"),
        hint("writing-mode", "tb"),
        // No property since 1.40, as in Chrome 159.
        hint("glyph-orientation-vertical", "90"),
        hint("kerning", "0"),
        hint("letter-spacing", "3"),
        hint("stop-color", "#00f icc-color(acmecmyk 0.1 0.2)"),
        hint("nonsense", "1"),
        hint("--custom", "1"),
        hint("stroke-dashoffset", ""),
    };
    const block = cb.ParseHints(&hints, hints.len).?;
    // A unitless length is no CSS: in a sheet it is passed over.
    const sheet_text = "rect { font-size: 30 } .later { glyph-orientation-vertical: 0; writing-mode: lr-tb; kerning: 2px } .span { dominant-baseline: no-change; baseline-shift: baseline }";
    const sheet = cb.ParseSheetTagList(sheet_text, sheet_text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const rect = css.Element{ .name = "rect", .hints = block, .flags = .{ .not_html = true, .root = true } };
    const style = cb.StyleElement(cascade, &rect).?;
    try testing.expectEqual(css.PaintKind.colour, style.painting.fill.kind);
    try testing.expectEqual(@as(u32, 0xFFFF0000), style.painting.fill.colour.argb);
    try testing.expectEqual(@as(f32, 2), style.painting.stroke_width.px);
    try testing.expectEqual(@as(f32, 48), style.font.size);
    try testing.expectEqual(css.PaintKind.none, style.painting.stroke.kind);
    try testing.expectEqual(@as(f32, 1), style.painting.fill_opacity);
    try testing.expectEqual(css.WritingMode.vertical_rl, style.text.writing_mode);
    // `glyph-orientation-vertical` is read nowhere (since 1.40), as
    // Chrome 159: its hint leaves the orientation mixed.
    try testing.expectEqual(css.TextOrientation.mixed, style.text.text_orientation);
    try testing.expectEqual(css.OnOff.none, style.font.kerning);
    try testing.expectEqual(@as(f32, 3), style.text.letter_spacing.value.px);
    try testing.expectEqual(@as(u32, 0xFF0000FF), style.shape.stop_color.argb);
    try testing.expectEqual(@as(f32, 0), style.painting.stroke_dashoffset.px);

    // The sheet's words over the hints': `glyph-orientation-vertical: 0`
    // passed over (since 1.40, as Chrome 159), lr-tb is horizontal-tb, a
    // length not 0 kerns.
    const classes = [_][*:0]const u8{"later"};
    const later = css.Element{ .name = "text", .classes = &classes, .class_count = 1, .hints = block, .flags = .{ .not_html = true } };
    const text = cb.StyleElement(cascade, &later).?;
    try testing.expectEqual(css.TextOrientation.mixed, text.text.text_orientation);
    try testing.expectEqual(css.WritingMode.horizontal_tb, text.text.writing_mode);
    try testing.expectEqual(css.OnOff.normal, text.font.kerning);

    // SVG 1.1's baselines and widths: `no-change` the parent's baseline,
    // an edge the text's top, `baseline` no shift, `wider` the width
    // after the parent's - each over a hint that would say otherwise.
    const outer_hints = [_]css.Hint{ hint("dominant-baseline", "text-after-edge"), hint("font-stretch", "condensed") };
    const outer_block = cb.ParseHints(&outer_hints, outer_hints.len).?;
    const span_hints = [_]css.Hint{
        hint("dominant-baseline", "central"), hint("alignment-baseline", "text-before-edge"),
        hint("baseline-shift", "super"),      hint("font-stretch", "wider"),
    };
    const span_block = cb.ParseHints(&span_hints, span_hints.len).?;
    const outer = css.Element{ .name = "text", .hints = outer_block, .flags = .{ .not_html = true } };
    const outer_style = cb.StyleElement(cascade, &outer).?;
    try testing.expectEqual(css.DominantBaseline.text_bottom, outer_style.painting.dominant_baseline);
    try testing.expectEqual(@as(f32, 75), outer_style.font.width);
    const span_classes = [_][*:0]const u8{"span"};
    const span = css.Element{ .name = "tspan", .classes = &span_classes, .class_count = 1, .hints = span_block, .flags = .{ .not_html = true } };
    const inner = cb.StyleElement(cascade, &span).?;
    try testing.expectEqual(css.DominantBaseline.text_bottom, inner.painting.dominant_baseline);
    try testing.expectEqual(css.AlignmentBaseline.text_top, inner.shape.alignment_baseline);
    try testing.expectEqual(css.BaselineShiftKind.length, inner.shape.baseline_shift);
    try testing.expectEqual(@as(f32, 0), inner.shape.baseline_shift_value.px);
    try testing.expectEqual(@as(f32, 87.5), inner.font.width);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    cb.DisposeDeclarations(block);
    cb.DisposeDeclarations(outer_block);
    cb.DisposeDeclarations(span_block);
    try rig.close();
}

test "shadow trees (1.2): selectors that see nothing outside, inheritance from the host, rem of the document's root" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const sheet_text =
        \\g rect { fill: red }
        \\svg rect { opacity: 0.5 }
        \\rect { letter-spacing: 1rem }
        \\g + rect { stroke-opacity: 0.25 }
        \\rect + rect { stroke-width: 5px }
        \\use { fill: green; --tone: 3px }
        \\use + circle { fill: blue }
        \\use { transform: translate(10px, 50%) rotate(90deg) scale(2) skewX(30deg) matrix(1, 0, 0, 1, 5, 6) }
    ;
    const sheet = cb.ParseSheetTagList(sheet_text, sheet_text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const root_hints = [_]css.Hint{hint("font-size", "20")};
    const root_block = cb.ParseHints(&root_hints, root_hints.len).?;

    const svg = css.Element{ .name = "svg", .hints = root_block, .flags = .{ .not_html = true, .root = true } };
    const g = css.Element{ .name = "g", .count = 3, .flags = .{ .not_html = true } };
    const rect = css.Element{ .name = "rect", .flags = .{ .not_html = true } };
    const use = css.Element{ .name = "use", .index = 2, .count = 3, .flags = .{ .not_html = true } };
    const circle = css.Element{ .name = "circle", .index = 3, .count = 3, .flags = .{ .not_html = true } };

    _ = cb.StyleElement(cascade, &svg).?;
    _ = cb.StyleElement(cascade, &g).?;
    const in_g = cb.StyleElement(cascade, &rect).?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), in_g.painting.fill.colour.argb);
    try testing.expectEqual(@as(f32, 0.5), in_g.box.opacity);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    const use_style = cb.StyleElement(cascade, &use).?;
    try testing.expectEqual(@as(u32, 5), use_style.box.transform_count);
    const t = use_style.box.transforms.?;
    try testing.expectEqual(css.TransformKind.translate, t[0].kind);
    try testing.expectEqual(@as(f32, 10), t[0].x.px);
    try testing.expectEqual(css.LengthKind.percentage, t[0].y.kind);
    try testing.expectEqual(@as(f32, 50), t[0].y.percent);
    try testing.expectEqual(css.TransformKind.rotate, t[1].kind);
    try testing.expectEqual(@as(f32, 90), t[1].values[0]);
    try testing.expectEqual(css.TransformKind.scale, t[2].kind);
    try testing.expectEqual(@as(f32, 2), t[2].values[1]);
    try testing.expectEqual(css.TransformKind.skew, t[3].kind);
    try testing.expectEqual(@as(f32, 30), t[3].values[0]);
    try testing.expectEqual(@as(f32, 0), t[3].values[1]);
    try testing.expectEqual(css.TransformKind.matrix, t[4].kind);
    try testing.expectEqual(@as(f32, 6), t[4].values[5]);

    // What the `use` draws: no `g` nor `svg` above it, nor the `g`
    // before it; the `use`'s fill and custom property inherited, and the
    // root's font for rem.
    try testing.expect(cb.EnterShadowTree(cascade, null));
    const instance = cb.StyleElement(cascade, &rect).?;
    try testing.expectEqual(@as(u32, 0xFF008000), instance.painting.fill.colour.argb);
    try testing.expectEqual(@as(f32, 1), instance.box.opacity);
    try testing.expectEqual(@as(f32, 20), instance.text.letter_spacing.value.px);
    try testing.expectEqual(@as(f32, 1), instance.painting.stroke_opacity);
    try testing.expectEqual(@as(f32, 1), instance.painting.stroke_width.px);
    try testing.expectEqual(@as(u32, 1), instance.custom.count);
    try testing.expectEqualStrings("--tone", std.mem.span(instance.custom.properties.?[0].name));
    try testing.expectEqual(@as(u32, 0), instance.box.transform_count);
    cb.LeaveElement(cascade);
    // A second top element: the first one is the sibling before it.
    const second = cb.StyleElement(cascade, &rect).?;
    try testing.expectEqual(@as(f32, 5), second.painting.stroke_width.px);
    // The `use` left with its tree still entered: the tree goes with it,
    // and the circle after it has the `use` before it.
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    const after = cb.StyleElement(cascade, &circle).?;
    try testing.expectEqual(@as(u32, 0xFF0000FF), after.painting.fill.colour.argb);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    // Nothing entered: leaving does nothing.
    cb.LeaveShadowTree(cascade);

    // A host outside the walk: its style given.
    try testing.expect(cb.EnterShadowTree(cascade, use_style));
    const alone = cb.StyleElement(cascade, &rect).?;
    try testing.expectEqual(@as(u32, 0xFF008000), alone.painting.fill.colour.argb);
    try testing.expectEqual(@as(f32, 20), alone.text.letter_spacing.value.px);
    try testing.expectEqual(@as(u32, 1), alone.custom.count);
    try testing.expectEqualStrings("3px", std.mem.span(alone.custom.properties.?[0].value));
    // Two inside it, of the element entered last.
    try testing.expect(cb.EnterShadowTree(cascade, null));
    try testing.expect(cb.EnterShadowTree(cascade, null));
    const nested = cb.StyleElement(cascade, &rect).?;
    try testing.expectEqual(@as(u32, 0xFF008000), nested.painting.fill.colour.argb);
    cb.LeaveShadowTree(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    cb.DisposeDeclarations(root_block);
    try rig.close();
}

/// A sheet of the shadow tree `tree` (`CSSA_Tree`).
fn treeSheet(cb: *CSSBase, text: []const u8, tree: u32) !*css.Sheet {
    const tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Tree, .data = tree },
        .{},
    };
    return cb.ParseSheetTagList(text.ptr, text.len, &tags) orelse error.NoSheet;
}

test "shadow trees from markup (1.25): a tree's own sheets and layers, its host featureless to them, :host() and :host-context(), the contexts' order" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\@layer b, a;
        \\p { color: rgb(255, 0, 0) }
        \\:host { font-size: 50px }
        \\x-host { color: rgb(0, 0, 255); opacity: 0.5 !important }
    ;
    const shadow =
        \\@import 'more.css';
        \\p { font-size: 20px }
        \\* { stroke-width: 9px }
        \\:host { color: rgb(0, 128, 0); opacity: 0.25 !important; font-size: 30px; letter-spacing: 2px !important }
        \\:host(.big) { font-size: 40px }
        \\:host.big, :host:not(.x), div :host, x-host, :host + p, .dark :host { stroke-opacity: 0.5 }
        \\:is(:host) { fill-opacity: 0.5 }
        \\:host::before { content: 'h'; color: rgb(0, 0, 7) }
        \\::before { content: 'all'; color: rgb(0, 0, 8) }
        \\:host > p { opacity: 0.75 }
        \\:host-context(.dark) p { color: rgb(0, 0, 1) }
        \\:host-context(.light) p { letter-spacing: 7px }
        \\@layer a, b;
        \\@layer b { p { flood-opacity: 0.25 } }
        \\@layer a { p { flood-opacity: 0.75 } }
    ;
    const more = "p { stop-opacity: 0.5 }";
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const shadow_sheet = try treeSheet(cb, shadow, 1);
    // An import is of its importer's tree, whatever it says.
    const more_sheet = cb.ParseSheetTagList(more, more.len, null).?;
    try testing.expect(cb.ImportSheet(shadow_sheet, 0, more_sheet));
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, page_sheet));
    try testing.expect(cb.AddSheet(cascade, shadow_sheet));

    const dark = [_][*:0]const u8{"dark"};
    const big = [_][*:0]const u8{"big"};
    const attribute = "color: rgb(9, 9, 9); letter-spacing: 5px !important";
    const block = cb.ParseDeclarations(attribute, attribute.len).?;
    const root = css.Element{ .name = "div", .classes = &dark, .class_count = 1, .flags = .{ .root = true } };
    const x_host = css.Element{ .name = "x-host", .classes = &big, .class_count = 1, .style = block, .shadow_tree = 1 };
    const p = css.Element{ .name = "p", .flags = .{ .empty = true } };

    _ = cb.StyleElement(cascade, &root).?;
    const h = cb.StyleElement(cascade, &x_host).?;
    // The style attribute over the page's rules, in the page's context:
    // over the tree's `:host` too, which is further in - but for what
    // that holds important.
    try testing.expectEqual(@as(u32, 0xFF090909), h.text.color.argb);
    try testing.expectEqual(@as(f32, 2), h.text.letter_spacing.value.px);
    try testing.expectEqual(@as(f32, 0.25), h.box.opacity);
    // `:host(.big)` over `:host`; the page's `:host` nothing.
    try testing.expectEqual(@as(f32, 40), h.font.size);
    // Featureless: nothing but `:host` and its kind matches it.
    try testing.expectEqual(@as(f32, 1), h.painting.stroke_opacity);
    try testing.expectEqual(@as(f32, 1), h.painting.stroke_width.px);
    try testing.expectEqual(@as(f32, 0.5), h.painting.fill_opacity);
    // Its pseudo-elements by `:host::before`, not by `::before` alone.
    try testing.expectEqual(@as(u32, 0xFF000007), cb.StylePseudo(cascade, css.CSSPE_BEFORE).?.text.color.argb);

    try testing.expect(cb.EnterShadowTree(cascade, null));
    const inside = cb.StyleElement(cascade, &p).?;
    // The tree's rules, not the page's; inheriting from the host.
    try testing.expectEqual(@as(u32, 0xFF000001), inside.text.color.argb);
    try testing.expectEqual(@as(f32, 20), inside.font.size);
    try testing.expectEqual(@as(f32, 0.75), inside.box.opacity);
    try testing.expectEqual(@as(f32, 9), inside.painting.stroke_width.px);
    try testing.expectEqual(@as(f32, 2), inside.text.letter_spacing.value.px);
    try testing.expectEqual(@as(f32, 0.5), inside.shape.stop_opacity);
    // Its layers its own: b after a, whatever the page's say.
    try testing.expectEqual(@as(f32, 0.25), inside.shape.flood_opacity);
    cb.LeaveElement(cascade);
    // The next top element has the first before it, the host above.
    const second = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(f32, 1), second.painting.stroke_opacity);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);

    // The page's p: none of the tree's rules.
    const outside = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), outside.text.color.argb);
    try testing.expectEqual(@as(f32, 16), outside.font.size);
    try testing.expectEqual(@as(f32, 1), outside.box.opacity);
    try testing.expectEqual(@as(f32, 1), outside.shape.stop_opacity);
    try testing.expectEqual(@as(f32, 1), outside.shape.flood_opacity);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    // A tree entered after an element that hosts none is the page's, as
    // SVG's `use` draws: the page's rules.
    _ = cb.StyleElement(cascade, &root).?;
    _ = cb.StyleElement(cascade, &css.Element{ .name = "use" }).?;
    try testing.expect(cb.EnterShadowTree(cascade, null));
    const drawn = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), drawn.text.color.argb);
    try testing.expectEqual(@as(f32, 1), drawn.box.opacity);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeDeclarations(block);
    cb.DisposeSheet(page_sheet);
    cb.DisposeSheet(shadow_sheet);
    try rig.close();
}

test "shadow trees from markup (1.25): ::slotted() of the slot's tree and of the slots it is put in, the element the host's child to the page's rules, inheriting from the slot" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\x-host > p { opacity: 0.5 !important; font-size: 12px }
        \\p + p { letter-spacing: 2px }
        \\span { color: rgb(1, 1, 1) }
        \\x-inner { flood-opacity: 0.5 }
    ;
    const one =
        \\slot { --from-slot: yes; color: rgb(0, 0, 255) }
        \\::slotted(p) { opacity: 0.25 !important; font-size: 20px; stroke-opacity: 0.5 }
        \\slot::slotted(.b) { stroke-width: 3px }
        \\.wrap > slot::slotted(p) { fill-opacity: 0.5 }
        \\:host(.big) ::slotted(p)::before { content: 'x'; color: rgb(0, 9, 0) }
        \\span, p { stop-opacity: 0.5 }
    ;
    const outer =
        \\::slotted(p) { color: rgb(0, 0, 255); stroke-opacity: 0.5 }
    ;
    const inner =
        \\::slotted(p) { color: rgb(0, 255, 0); font-size: 30px; stroke-opacity: 0.25 !important }
        \\::slotted(slot) { opacity: 0.5 }
        \\::slotted(*) { flood-opacity: 0.25 }
    ;
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const sheets = [_]*css.Sheet{ try treeSheet(cb, one, 1), try treeSheet(cb, outer, 2), try treeSheet(cb, inner, 3) };
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, page_sheet));
    for (sheets) |s| try testing.expect(cb.AddSheet(cascade, s));

    const big = [_][*:0]const u8{"big"};
    const wrap = [_][*:0]const u8{"wrap"};
    const a = [_][*:0]const u8{"a"};
    const b = [_][*:0]const u8{"b"};
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const x_host = css.Element{ .name = "x-host", .classes = &big, .class_count = 1, .shadow_tree = 1 };
    const div = css.Element{ .name = "div", .classes = &wrap, .class_count = 1 };
    const slot = css.Element{ .name = "slot" };
    const pa = css.Element{ .name = "p", .classes = &a, .class_count = 1, .index = 1, .count = 2, .type_index = 1, .type_count = 2, .flags = .{ .slotted = true } };
    const span = css.Element{ .name = "span", .flags = .{ .empty = true } };
    const pb = css.Element{ .name = "p", .classes = &b, .class_count = 1, .index = 2, .count = 2, .type_index = 2, .type_count = 2, .flags = .{ .slotted = true, .empty = true } };

    _ = cb.StyleElement(cascade, &html).?;
    _ = cb.StyleElement(cascade, &x_host).?;
    try testing.expect(cb.EnterShadowTree(cascade, null));
    _ = cb.StyleElement(cascade, &div).?;
    _ = cb.StyleElement(cascade, &slot).?;
    const first = cb.StyleElement(cascade, &pa).?;
    // The page's rules see it as the host's child; the slot's tree's
    // `::slotted()` reaches it, further in: under the page's but for
    // what it holds important.
    try testing.expectEqual(@as(f32, 0.25), first.box.opacity);
    try testing.expectEqual(@as(f32, 12), first.font.size);
    try testing.expectEqual(@as(f32, 0.5), first.painting.stroke_opacity);
    try testing.expectEqual(@as(f32, 1), first.painting.stroke_width.px);
    try testing.expectEqual(@as(f32, 0.5), first.painting.fill_opacity);
    try testing.expectEqual(@as(f32, 0), first.text.letter_spacing.value.px);
    // The slot's tree's own rules do not; it inherits from the slot.
    try testing.expectEqual(@as(f32, 1), first.shape.stop_opacity);
    try testing.expectEqual(@as(u32, 0xFF0000FF), first.text.color.argb);
    try testing.expectEqualStrings("yes", customOf(first, "--from-slot").?);
    const before = cb.StylePseudo(cascade, css.CSSPE_BEFORE).?;
    try testing.expectEqual(@as(u32, 0xFF000900), before.text.color.argb);
    // What it holds is the page's: no `::slotted()` reaches it.
    const in_p = cb.StyleElement(cascade, &span).?;
    try testing.expectEqual(@as(u32, 0xFF010101), in_p.text.color.argb);
    try testing.expectEqual(@as(f32, 1), in_p.shape.stop_opacity);
    try testing.expectEqual(@as(f32, 1), in_p.box.opacity);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    // The second: the first before it among the host's children.
    const second = cb.StyleElement(cascade, &pb).?;
    try testing.expectEqual(@as(f32, 3), second.painting.stroke_width.px);
    try testing.expectEqual(@as(f32, 2), second.text.letter_spacing.value.px);
    // A selector on its own sees it where the page's rules do.
    const text = "x-host > p.a + p.b:last-child";
    const query = cb.ParseSelector(text, text.len).?;
    try testing.expect(cb.MatchSelector(cascade, query));
    cb.DisposeSelector(query);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);

    // <x-outer> [ <x-inner> [ <slot> ] <slot> ] <p>: the p put in the
    // outer tree's slot, that slot in the inner tree's.
    const x_outer = css.Element{ .name = "x-outer", .index = 2, .count = 2, .shadow_tree = 2 };
    const x_inner = css.Element{ .name = "x-inner", .shadow_tree = 3 };
    const inner_slot = css.Element{ .name = "slot" };
    const outer_slot = css.Element{ .name = "slot", .flags = .{ .slotted = true } };
    const p = css.Element{ .name = "p", .flags = .{ .slotted = true, .empty = true } };
    _ = cb.StyleElement(cascade, &x_outer).?;
    try testing.expect(cb.EnterShadowTree(cascade, null));
    const in_outer = cb.StyleElement(cascade, &x_inner).?;
    try testing.expectEqual(@as(f32, 1), in_outer.shape.flood_opacity);
    try testing.expect(cb.EnterShadowTree(cascade, null));
    _ = cb.StyleElement(cascade, &inner_slot).?;
    const put = cb.StyleElement(cascade, &outer_slot).?;
    // A slot put in a slot is none of its `::slotted()`.
    try testing.expectEqual(@as(f32, 1), put.box.opacity);
    try testing.expectEqual(@as(f32, 1), put.shape.flood_opacity);
    const nested = cb.StyleElement(cascade, &p).?;
    // Both trees' `::slotted()`: the outer one's first.
    try testing.expectEqual(@as(u32, 0xFF0000FF), nested.text.color.argb);
    try testing.expectEqual(@as(f32, 30), nested.font.size);
    try testing.expectEqual(@as(f32, 0.25), nested.painting.stroke_opacity);
    try testing.expectEqual(@as(f32, 0.25), nested.shape.flood_opacity);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);

    // <x-inner> [ <slot> ] <slot>: a slot of the document's, put in the
    // tree's slot, is an element as any to its `::slotted()`.
    const page_host = css.Element{ .name = "x-inner", .index = 3, .count = 3, .shadow_tree = 3 };
    const page_slot = css.Element{ .name = "slot", .flags = .{ .slotted = true } };
    _ = cb.StyleElement(cascade, &page_host).?;
    try testing.expect(cb.EnterShadowTree(cascade, null));
    _ = cb.StyleElement(cascade, &inner_slot).?;
    const plain = cb.StyleElement(cascade, &page_slot).?;
    try testing.expectEqual(@as(f32, 0.5), plain.box.opacity);
    try testing.expectEqual(@as(f32, 0.25), plain.shape.flood_opacity);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(page_sheet);
    for (sheets) |s| cb.DisposeSheet(s);
    try rig.close();
}

test "shadow trees from markup (1.25): a page with no sheet of a shadow tree - its rules filed with the user agent's, looked up once -: its trees styled by the user agent's alone, its ::part(), its host not featureless to it" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const system = "span { stroke-opacity: 0.5 } :is(*) { stop-opacity: 0.5 }";
    const page =
        \\span { color: rgb(1, 1, 1) }
        \\* { flood-opacity: 0.5 }
        \\x-host::part(t) { opacity: 0.5 }
        \\::slotted(*) { letter-spacing: 3px }
        \\:scope { opacity: 0.25 }
    ;
    const system_tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Origin, .data = @intFromEnum(css.Origin.user_agent) },
        .{},
    };
    const system_sheet = cb.ParseSheetTagList(system, system.len, &system_tags).?;
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, system_sheet));
    try testing.expect(cb.AddSheet(cascade, page_sheet));

    const t = [_]css.Attribute{.{ .name = "part", .value = "t" }};
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const x_host = css.Element{ .name = "x-host", .shadow_tree = 1 };
    const span = css.Element{ .name = "span", .attributes = &t, .attribute_count = 1, .flags = .{ .empty = true }, .count = 2 };
    const slot = css.Element{ .name = "slot", .index = 2, .count = 2 };
    const p = css.Element{ .name = "p", .flags = .{ .slotted = true, .empty = true } };

    const root = cb.StyleElement(cascade, &html).?;
    try testing.expectEqual(@as(f32, 0.25), root.box.opacity);
    const h = cb.StyleElement(cascade, &x_host).?;
    // The page's rules, its `:scope` not of the host.
    try testing.expectEqual(@as(f32, 0.5), h.shape.flood_opacity);
    try testing.expectEqual(@as(f32, 0.5), h.shape.stop_opacity);
    try testing.expectEqual(@as(f32, 1), h.box.opacity);
    try testing.expect(cb.EnterShadowTree(cascade, null));
    // The user agent's rules alone, and the page's `::part()`.
    const part = cb.StyleElement(cascade, &span).?;
    try testing.expectEqual(@as(u32, 0xFF000000), part.text.color.argb);
    try testing.expectEqual(@as(f32, 1), part.shape.flood_opacity);
    try testing.expectEqual(@as(f32, 0.5), part.shape.stop_opacity);
    try testing.expectEqual(@as(f32, 0.5), part.painting.stroke_opacity);
    try testing.expectEqual(@as(f32, 0.5), part.box.opacity);
    cb.LeaveElement(cascade);
    const s = cb.StyleElement(cascade, &slot).?;
    try testing.expectEqual(@as(f32, 1), s.shape.flood_opacity);
    // The host's child to the page's rules; none of its `::slotted()`.
    const light = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(f32, 0.5), light.shape.flood_opacity);
    try testing.expectEqual(@as(f32, 0), light.text.letter_spacing.value.px);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(page_sheet);
    cb.DisposeSheet(system_sheet);
    try rig.close();
}

test "shadow trees from markup (1.25): ::part() from outside and with :host inside, exportparts renaming level by level, what may follow it" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\x-host::part(label) { color: rgb(0, 0, 255); stroke-opacity: 0.25 !important }
        \\::part(inner-label) { font-size: 22px }
        \\x-host::part(label):hover { opacity: 0.5 }
        \\x-host::part(label)::before { content: 'x'; color: rgb(1, 2, 3) }
        \\x-host::part(raw), x-host::part(ip) { letter-spacing: 5px }
        \\x-host::part(label) span { letter-spacing: 6px }
    ;
    const outer =
        \\::part(label) { font-size: 40px }
        \\:host::part(label) { letter-spacing: 8px; stroke-opacity: 0.75 !important; color: rgb(255, 0, 0) }
        \\x-inner::part(ip) { color: rgb(0, 255, 0) }
        \\:host::part(inner-label) { opacity: 0.25 }
        \\:host::part(ip) { fill-opacity: 0.5 }
    ;
    const inner = "b { stroke-width: 2px }";
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const sheets = [_]*css.Sheet{ try treeSheet(cb, outer, 1), try treeSheet(cb, inner, 2) };
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, page_sheet));
    for (sheets) |s| try testing.expect(cb.AddSheet(cascade, s));

    const label = [_]css.Attribute{.{ .name = "part", .value = "label" }};
    const exports = [_]css.Attribute{.{ .name = "exportparts", .value = "ip : inner-label, raw2, *, ::before" }};
    const ip = [_]css.Attribute{.{ .name = "part", .value = "ip" }};
    const raw = [_]css.Attribute{.{ .name = "part", .value = " raw " }};
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const x_host = css.Element{ .name = "x-host", .shadow_tree = 1 };
    const span = css.Element{ .name = "span", .attributes = &label, .attribute_count = 1, .flags = .{ .empty = true }, .count = 2 };
    const hovered = css.Element{ .name = "span", .attributes = &label, .attribute_count = 1, .flags = .{ .empty = true }, .count = 2, .state = .{ .hover = true } };
    const x_inner = css.Element{ .name = "x-inner", .attributes = &exports, .attribute_count = 1, .index = 2, .count = 2, .shadow_tree = 2 };
    const b = css.Element{ .name = "b", .attributes = &ip, .attribute_count = 1, .flags = .{ .empty = true }, .count = 2 };
    const i = css.Element{ .name = "i", .attributes = &raw, .attribute_count = 1, .flags = .{ .empty = true }, .index = 2, .count = 2 };

    _ = cb.StyleElement(cascade, &html).?;
    _ = cb.StyleElement(cascade, &x_host).?;
    try testing.expect(cb.EnterShadowTree(cascade, null));
    const part = cb.StyleElement(cascade, &span).?;
    // The page's `::part()` further out than the tree's own
    // `:host::part()`: over it but for what that holds important.
    try testing.expectEqual(@as(u32, 0xFF0000FF), part.text.color.argb);
    try testing.expectEqual(@as(f32, 0.75), part.painting.stroke_opacity);
    try testing.expectEqual(@as(f32, 8), part.text.letter_spacing.value.px);
    // The tree's own `::part()` is not of its elements.
    try testing.expectEqual(@as(f32, 16), part.font.size);
    try testing.expectEqual(@as(f32, 1), part.box.opacity);
    const before = cb.StylePseudo(cascade, css.CSSPE_BEFORE).?;
    try testing.expectEqual(@as(u32, 0xFF010203), before.text.color.argb);
    cb.LeaveElement(cascade);
    // Hovered: what follows `::part()` asks the part.
    const hover = cb.StyleElement(cascade, &hovered).?;
    try testing.expectEqual(@as(f32, 0.5), hover.box.opacity);
    cb.LeaveElement(cascade);
    _ = cb.StyleElement(cascade, &x_inner).?;
    try testing.expect(cb.EnterShadowTree(cascade, null));
    const exported = cb.StyleElement(cascade, &b).?;
    // The tree it is in, its host's `x-inner::part(ip)`; the page by the
    // name x-inner gives it, not the inner one.
    try testing.expectEqual(@as(u32, 0xFF00FF00), exported.text.color.argb);
    try testing.expectEqual(@as(f32, 22), exported.font.size);
    try testing.expectEqual(@as(f32, 0), exported.text.letter_spacing.value.px);
    try testing.expectEqual(@as(f32, 0.25), exported.box.opacity);
    try testing.expectEqual(@as(f32, 1), exported.painting.fill_opacity);
    try testing.expectEqual(@as(f32, 2), exported.painting.stroke_width.px);
    cb.LeaveElement(cascade);
    // Not exported: nothing outside its tree's host reaches it.
    const kept = cb.StyleElement(cascade, &i).?;
    try testing.expectEqual(@as(f32, 0), kept.text.letter_spacing.value.px);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    // What changes with a part's state reaches it.
    var hover_state = css.ElementState{};
    hover_state.hover = true;
    try testing.expect(cb.StateEffects(cascade, &span, &hover_state) & css.CSSSE_SELF != 0);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(page_sheet);
    for (sheets) |s| cb.DisposeSheet(s);
    try rig.close();
}

test "shadow trees from markup (1.25): a tree's @keyframes for its own rules alone, its @font-face and @property left out" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\@keyframes doc { from { opacity: 0.5 } to { opacity: 0.5 } }
        \\@font-face { font-family: D; src: url(d.woff) }
        \\@property --len { syntax: '<length>'; inherits: false; initial-value: 7px }
        \\p { animation: tree 1s linear both }
        \\em { animation: doc 1s linear both }
    ;
    const shadow =
        \\@keyframes tree { from { opacity: 0.25 } to { opacity: 0.25 } }
        \\@font-face { font-family: X; src: url(x.woff) }
        \\@property --tree { syntax: '<length>'; inherits: false; initial-value: 3px }
        \\i { animation: doc 1s linear both }
        \\b { animation: tree 1s linear both }
    ;
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const shadow_sheet = try treeSheet(cb, shadow, 1);
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, page_sheet));
    try testing.expect(cb.AddSheet(cascade, shadow_sheet));
    try testing.expectEqualStrings("D", std.mem.span(cb.FontFace(cascade, 0).?.family));
    try testing.expect(cb.FontFace(cascade, 1) == null);

    const times = [_]f64{0.5};
    const named = "animation: tree 1s linear both";
    const block = cb.ParseDeclarations(named, named.len).?;
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const x_host = css.Element{ .name = "x-host", .shadow_tree = 1 };
    const p = css.Element{ .name = "p", .animation_time_count = 1, .animation_times = &times };
    const em = css.Element{ .name = "em", .animation_time_count = 1, .animation_times = &times };
    const b = css.Element{ .name = "b", .animation_time_count = 1, .animation_times = &times };
    const i = css.Element{ .name = "i", .animation_time_count = 1, .animation_times = &times };
    const s = css.Element{ .name = "s", .style = block, .animation_time_count = 1, .animation_times = &times };

    const root = cb.StyleElement(cascade, &html).?;
    // The page's registration alone.
    try testing.expectEqualStrings("7px", customOf(root, "--len").?);
    try testing.expect(customOf(root, "--tree") == null);
    // The page's rules, the page's @keyframes.
    try testing.expectEqual(@as(f32, 1), cb.StyleElement(cascade, &p).?.box.opacity);
    cb.LeaveElement(cascade);
    try testing.expectEqual(@as(f32, 0.5), cb.StyleElement(cascade, &em).?.box.opacity);
    cb.LeaveElement(cascade);
    _ = cb.StyleElement(cascade, &x_host).?;
    try testing.expect(cb.EnterShadowTree(cascade, null));
    try testing.expectEqual(@as(f32, 0.25), cb.StyleElement(cascade, &b).?.box.opacity);
    cb.LeaveElement(cascade);
    try testing.expectEqual(@as(f32, 1), cb.StyleElement(cascade, &i).?.box.opacity);
    cb.LeaveElement(cascade);
    // A style attribute's: its element's tree's.
    const own = cb.StyleElement(cascade, &s).?;
    try testing.expectEqual(@as(f32, 0.25), own.box.opacity);
    try testing.expect(customOf(own, "--tree") == null);
    cb.LeaveElement(cascade);
    cb.LeaveShadowTree(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeDeclarations(block);
    cb.DisposeSheet(page_sheet);
    cb.DisposeSheet(shadow_sheet);
    try rig.close();
}

test "shadow trees from markup (1.25): the walk that looks ahead through trees - :host:has() of the tree, :has() of the page over the host's children -, @scope at the host, StateEffects" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\html:has(.x) { color: rgb(255, 0, 0) }
        \\x-host:has(.x) { letter-spacing: 3px }
        \\x-host:has(.light) { opacity: 0.5 }
        \\@scope (x-host) { :scope { stroke-opacity: 0.5 } div { fill-opacity: 0.5 } }
    ;
    const shadow =
        \\:host:has(.x) { color: rgb(0, 0, 255) }
        \\:host:has(.light) { font-size: 30px }
        \\:host:has(> div) { flood-opacity: 0.5 }
        \\div:has(> .x) { stop-opacity: 0.5 }
        \\@scope { :scope { stroke-width: 4px } div { letter-spacing: 2px } }
        \\:host-context(.a:hover) div { color: rgb(0, 0, 1) }
        \\:host(:focus) { color: rgb(0, 0, 2) }
        \\::slotted(p:hover) { color: rgb(0, 0, 3) }
        \\slot:focus-within { color: rgb(0, 0, 4) }
        \\slot:active::slotted(*) { color: rgb(0, 0, 5) }
        \\span::part(t):checked { color: rgb(0, 0, 6) }
        \\:host(:target)::part(t) { color: rgb(0, 0, 7) }
    ;
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const shadow_sheet = try treeSheet(cb, shadow, 1);
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, page_sheet));
    try testing.expect(cb.AddSheet(cascade, shadow_sheet));
    try testing.expect(cb.CascadeUsesHas(cascade));
    const words = cb.CascadeMarkWords(cascade);
    try testing.expect(words > 0 and words <= 8);

    // <html> <x-host> [ <div> <span.x> </div> <slot> ] <p.light> </x-host>,
    // the p put in the slot; each with its marks.
    var marks: [6][8]u32 = @splat(@splat(0));
    const x = [_][*:0]const u8{"x"};
    const light = [_][*:0]const u8{"light"};
    const nodes = [6]css.Element{
        .{ .name = "html", .flags = .{ .root = true }, .marks = &marks[0] },
        .{ .name = "x-host", .shadow_tree = 1, .marks = &marks[1] },
        .{ .name = "div", .count = 2, .marks = &marks[2] },
        .{ .name = "span", .classes = &x, .class_count = 1, .flags = .{ .empty = true }, .marks = &marks[3] },
        .{ .name = "slot", .index = 2, .count = 2, .marks = &marks[4] },
        .{ .name = "p", .classes = &light, .class_count = 1, .flags = .{ .slotted = true, .empty = true }, .marks = &marks[5] },
    };
    const Walk = struct {
        /// The tree walked in the flat tree's order, the same way in both
        /// walks; what `StyleElement` made of each, in the second.
        fn run(lib: *CSSBase, c: *css.Cascade, all: *const [6]css.Element, styles: bool) ![6]?*const css.Style {
            var got: [6]?*const css.Style = @splat(null);
            try enter(lib, c, &all[0], styles, &got[0]);
            try enter(lib, c, &all[1], styles, &got[1]);
            if (!lib.EnterShadowTree(c, null)) return error.NoTree;
            try enter(lib, c, &all[2], styles, &got[2]);
            try enter(lib, c, &all[3], styles, &got[3]);
            lib.LeaveElement(c);
            lib.LeaveElement(c);
            try enter(lib, c, &all[4], styles, &got[4]);
            try enter(lib, c, &all[5], styles, &got[5]);
            lib.LeaveElement(c);
            lib.LeaveElement(c);
            lib.LeaveShadowTree(c);
            lib.LeaveElement(c);
            lib.LeaveElement(c);
            return got;
        }
        fn enter(lib: *CSSBase, c: *css.Cascade, e: *const css.Element, styles: bool, got: *?*const css.Style) !void {
            if (styles) {
                got.* = lib.StyleElement(c, e) orelse return error.NoStyle;
            } else if (!lib.MarkElement(c, e)) return error.NoMark;
        }
    };
    _ = try Walk.run(cb, cascade, &nodes, false);
    cb.ResetCascade(cascade, null);
    const got = try Walk.run(cb, cascade, &nodes, true);
    // The page's `:has()` sees the host's children, not its tree.
    try testing.expectEqual(@as(u32, 0xFF000000), got[0].?.text.color.argb);
    try testing.expectEqual(@as(f32, 0), got[1].?.text.letter_spacing.value.px);
    try testing.expectEqual(@as(f32, 0.5), got[1].?.box.opacity);
    // The tree's `:host:has()` its tree, not the host's children.
    try testing.expectEqual(@as(u32, 0xFF0000FF), got[1].?.text.color.argb);
    try testing.expectEqual(@as(f32, 16), got[1].?.font.size);
    try testing.expectEqual(@as(f32, 0.5), got[1].?.shape.flood_opacity);
    try testing.expectEqual(@as(f32, 0.5), got[2].?.shape.stop_opacity);
    // A tree's `@scope` with no prelude is rooted at its host; the page's
    // `@scope (x-host)` reaches the host and not into its tree.
    try testing.expectEqual(@as(f32, 4), got[1].?.painting.stroke_width.px);
    try testing.expectEqual(@as(f32, 2), got[2].?.text.letter_spacing.value.px);
    try testing.expectEqual(@as(f32, 0.5), got[1].?.painting.stroke_opacity);
    try testing.expectEqual(@as(f32, 1), got[2].?.painting.fill_opacity);

    // What a state reaches, by the rules of every tree: through
    // `:host-context()` the host and its tree, through `:host()` the
    // host; through `::slotted()`'s compound the element in the slot,
    // through the slot before it what the slot holds in the flat tree;
    // through `::part()`'s compound the part, through the host before it
    // what the host holds.
    const a = [_][*:0]const u8{"a"};
    const above = css.Element{ .name = "section", .classes = &a, .class_count = 1 };
    const self = css.CSSSE_SELF;
    const inside = css.CSSSE_DESCENDANTS;
    try testing.expectEqual(self | inside, cb.StateEffects(cascade, &above, &.{ .hover = true }));
    try testing.expectEqual(self, cb.StateEffects(cascade, &nodes[1], &.{ .focus = true }));
    try testing.expectEqual(self, cb.StateEffects(cascade, &nodes[5], &.{ .hover = true }));
    try testing.expectEqual(self, cb.StateEffects(cascade, &nodes[4], &.{ .focus_within = true }));
    try testing.expectEqual(inside, cb.StateEffects(cascade, &nodes[4], &.{ .active = true }));
    try testing.expectEqual(self, cb.StateEffects(cascade, &nodes[3], &.{ .checked = true }));
    try testing.expectEqual(inside, cb.StateEffects(cascade, &nodes[1], &.{ .target = true }));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &nodes[2], &.{ .active = true }));

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(page_sheet);
    cb.DisposeSheet(shadow_sheet);
    try rig.close();
}

test "the walk that looks ahead: MarkElement, CascadeMarkWords, and the marks read by the walk that styles" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = "ul { font-size: 20px } ul:has(.y) { color: red } li:has(> b) { color: green } li:nth-last-child(1 of .x) { color: blue }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    try testing.expect(cb.CascadeUsesHas(cascade));
    const words = cb.CascadeMarkWords(cascade);
    try testing.expect(words > 0 and words <= 8);

    // ul > (li.x > b), li.x, li.y; each with its marks.
    var marks: [5][8]u32 = @splat(@splat(0));
    const x = [_][*:0]const u8{"x"};
    const y = [_][*:0]const u8{"y"};
    const ul = css.Element{ .name = "ul", .flags = .{ .root = true }, .marks = &marks[0] };
    const li1 = css.Element{ .name = "li", .classes = &x, .class_count = 1, .index = 1, .count = 3, .type_index = 1, .type_count = 3, .marks = &marks[1] };
    const b = css.Element{ .name = "b", .flags = .{ .empty = true }, .marks = &marks[2] };
    const li2 = css.Element{ .name = "li", .classes = &x, .class_count = 1, .index = 2, .count = 3, .type_index = 2, .type_count = 3, .flags = .{ .empty = true }, .marks = &marks[3] };
    const li3 = css.Element{ .name = "li", .classes = &y, .class_count = 1, .index = 3, .count = 3, .type_index = 3, .type_count = 3, .flags = .{ .empty = true }, .marks = &marks[4] };

    const Walk = struct {
        /// The tree walked, each element handed to `enter`; what each
        /// call answered.
        fn tree(lib: *CSSBase, c: *css.Cascade, comptime enter: anytype, e: [5]*const css.Element) [5]Answer(@TypeOf(enter)) {
            var got: [5]Answer(@TypeOf(enter)) = undefined;
            got[0] = enter(lib, c, e[0]);
            got[1] = enter(lib, c, e[1]);
            got[2] = enter(lib, c, e[2]);
            lib.LeaveElement(c);
            lib.LeaveElement(c);
            got[3] = enter(lib, c, e[3]);
            lib.LeaveElement(c);
            got[4] = enter(lib, c, e[4]);
            lib.LeaveElement(c);
            lib.LeaveElement(c);
            return got;
        }
        fn Answer(comptime F: type) type {
            return @typeInfo(F).@"fn".return_type.?;
        }
        /// Entered, and no style made in this walk.
        fn mark(lib: *CSSBase, c: *css.Cascade, e: *const css.Element) bool {
            if (!lib.MarkElement(c, e)) return false;
            return lib.StylePseudo(c, css.CSSPE_BEFORE) == null;
        }
        fn style(lib: *CSSBase, c: *css.Cascade, e: *const css.Element) ?*const css.Style {
            return lib.StyleElement(c, e);
        }
    };
    const elements = [5]*const css.Element{ &ul, &li1, &b, &li2, &li3 };
    for (Walk.tree(cb, cascade, Walk.mark, elements)) |entered| try testing.expect(entered);
    cb.ResetCascade(cascade, null);

    var styled = Walk.tree(cb, cascade, Walk.style, elements);
    const red: u32 = 0xFFFF0000;
    try testing.expectEqual(red, styled[0].?.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF008000), styled[1].?.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF008000), styled[2].?.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), styled[3].?.text.color.argb);
    try testing.expectEqual(red, styled[4].?.text.color.argb);

    // Walked once, with no marks set, no such selector matches.
    marks = @splat(@splat(0));
    cb.ResetCascade(cascade, null);
    styled = Walk.tree(cb, cascade, Walk.style, elements);
    const black: u32 = 0xFF000000;
    for (styled) |one| try testing.expectEqual(black, one.?.text.color.argb);

    // A walk that styles is not turned into one that marks: the element
    // is refused, and its LeaveElement passes over it, the ul still open.
    cb.ResetCascade(cascade, null);
    _ = cb.StyleElement(cascade, &ul).?;
    try testing.expect(!cb.MarkElement(cascade, &li1));
    cb.LeaveElement(cascade);
    const child = cb.StyleElement(cascade, &li3).?;
    try testing.expectEqual(@as(f32, 20), child.font.size);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "quirks and the document's language, from the cascade's tags" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = ".Foo { color: green } :lang(de) { font-size: 20px }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const classes = [_][*:0]const u8{"foo"};
    const p = css.Element{ .name = "p", .classes = &classes, .class_count = 1, .flags = .{ .root = true } };

    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const plain = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 0xFF000000), plain.text.color.argb);
    try testing.expectEqual(@as(f32, 16), plain.font.size);
    cb.LeaveElement(cascade);

    const quirky = [_]utility.TagItem{
        .{ .tag = css.CSSA_Quirks, .data = 1 },
        .{ .tag = css.CSSA_Language, .data = @intFromPtr("de-AT") },
        .{},
    };
    cb.ResetCascade(cascade, &quirky);
    const both = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 0xFF008000), both.text.color.argb);
    try testing.expectEqual(@as(f32, 20), both.font.size);
    cb.LeaveElement(cascade);

    // The quirks off again; the language kept.
    const standard = [_]utility.TagItem{
        .{ .tag = css.CSSA_Quirks, .data = 0 },
        .{},
    };
    cb.ResetCascade(cascade, &standard);
    const strict = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 0xFF000000), strict.text.color.argb);
    try testing.expectEqual(@as(f32, 20), strict.font.size);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "the deepest sheet, Deep.css: every nesting at its deepest read and matched" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = @embedFile("../../../tests/css/Deep.css");
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    // The style attribute of Deep.outline's last paragraph.
    const outline = @embedFile("../../../tests/css/Deep.outline");
    const start = std.mem.indexOf(u8, outline, "[style=\"").? + "[style=\"".len;
    const end = std.mem.indexOfPos(u8, outline, start, "\"]").?;
    const block = cb.ParseDeclarations(outline[start..].ptr, end - start).?;
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const body = css.Element{ .name = "body" };
    _ = cb.StyleElement(cascade, &html).?;
    _ = cb.StyleElement(cascade, &body).?;
    // Each paragraph green: its rule read and matched.
    const green: u32 = 0xFF008000;
    const names = [_][*:0]const u8{ "a", "b", "c", "d" };
    for (&names, 0..) |*class, i| {
        const p = css.Element{ .name = "p", .classes = class[0..1], .class_count = 1, .index = @intCast(i + 1), .count = 5 };
        const style = cb.StyleElement(cascade, &p).?;
        testing.expectEqual(green, style.text.color.argb) catch |err| {
            std.debug.print("p.{s}\n", .{class.*});
            return err;
        };
        if (i == 3) try testing.expectEqual(@as(f32, 50), style.box.width.value.px);
        cb.LeaveElement(cascade);
    }
    const p = css.Element{ .name = "p", .style = block, .index = 5, .count = 5 };
    try testing.expectEqual(green, cb.StyleElement(cascade, &p).?.text.color.argb);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.DisposeDeclarations(block);
    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "a calculation of a style worked out with CalcValue" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = "p { font-size: 20px; width: min(10%, 3em); padding-left: calc(50% + 4px) }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const p = css.Element{ .name = "p", .flags = .{ .root = true } };
    const got = cb.StyleElement(cascade, &p).?;
    // 3em is 60 pixels: the smaller of it and a tenth of the basis.
    const width = got.box.width.value;
    try testing.expectEqual(css.LengthKind.expression, width.kind);
    try testing.expectEqual(@as(f32, 60), cb.CalcValue(width.expression.?, 1000));
    try testing.expectEqual(@as(f32, 5), cb.CalcValue(width.expression.?, 50));
    // A sum of the two is no calculation: its two numbers hold it.
    const padding = got.edges.padding[3];
    try testing.expectEqual(css.LengthKind.both, padding.kind);
    try testing.expectEqual(@as(f32, 54), padding.of(100));
    cb.LeaveElement(cascade);
    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);

    // One six nodes deep, deeper than is worked out where CalcValue is
    // called: on a stack of its own, to the same answer.
    const deep_text = "div { width: min(10%, max(1px, min(20%, max(2px, min(30%, 40px))))) }";
    const deep_sheet = cb.ParseSheetTagList(deep_text, deep_text.len, null).?;
    const deep_cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(deep_cascade, deep_sheet));
    const div = css.Element{ .name = "div", .flags = .{ .root = true } };
    const deep = cb.StyleElement(deep_cascade, &div).?.box.width.value;
    try testing.expectEqual(css.LengthKind.expression, deep.kind);
    try testing.expect(@import("css").computed.calcDepth(deep.expression.?) > @import("../css_base.zig").calc_direct_depth);
    try testing.expectEqual(@as(f32, 10), cb.CalcValue(deep.expression.?, 100));
    try testing.expectEqual(@as(f32, 40), cb.CalcValue(deep.expression.?, 1000));
    cb.LeaveElement(deep_cascade);
    cb.DisposeCascade(deep_cascade);
    cb.DisposeSheet(deep_sheet);
    try rig.close();
}

/// A custom property of a style, by name; null when it has none.
fn customOf(style: *const css.Style, name: []const u8) ?[]const u8 {
    const group = style.custom;
    const list = group.properties orelse return null;
    for (list[0..group.count]) |p| {
        if (std.mem.eql(u8, std.mem.span(p.name), name)) return std.mem.span(p.value);
    }
    return null;
}

test "custom properties in the style: as written, a registered one computed, shared, in a pseudo-element" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\@property --size { syntax: "<length>"; inherits: true; initial-value: 0px }
        \\@property --tint { syntax: "<color>"; inherits: false; initial-value: red }
        \\html { --x: a  b ; --size: 2em; font-size: 10px; color: blue }
        \\p { --tint: currentcolor; width: var(--size) }
        \\p::before { content: 'x'; --y: var(--x) }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const p = css.Element{ .name = "p", .count = 2, .flags = .{ .empty = true } };
    const q = css.Element{ .name = "q", .index = 2, .count = 2, .flags = .{ .empty = true } };

    const root = cb.StyleElement(cascade, &html).?;
    // Sorted by name; --x as written, its ends trimmed; --size in
    // pixels; --tint's initial value, which it does not inherit.
    try testing.expectEqual(@as(u32, 3), root.custom.count);
    const names = root.custom.properties.?;
    try testing.expectEqualStrings("--size", std.mem.span(names[0].name));
    try testing.expectEqualStrings("--tint", std.mem.span(names[1].name));
    try testing.expectEqualStrings("--x", std.mem.span(names[2].name));
    try testing.expectEqualStrings("a  b", customOf(root, "--x").?);
    try testing.expectEqualStrings("20px", customOf(root, "--size").?);
    try testing.expectEqualStrings("rgb(255, 0, 0)", customOf(root, "--tint").?);

    const p_style = cb.StyleElement(cascade, &p).?;
    // --size inherited as it computed: 20px, not 2em of the p's font;
    // --tint `currentcolor`, as Chrome 158 keeps it (1.29).
    try testing.expectEqualStrings("20px", customOf(p_style, "--size").?);
    try testing.expectEqualStrings("currentcolor", customOf(p_style, "--tint").?);
    try testing.expectEqual(@as(f32, 20), p_style.box.width.value.px);
    // The pseudo-element's: the p's, and its own.
    const before = cb.StylePseudo(cascade, css.CSSPE_BEFORE).?;
    try testing.expectEqualStrings("a  b", customOf(before, "--y").?);
    try testing.expectEqualStrings("20px", customOf(before, "--size").?);
    cb.LeaveElement(cascade);

    // A sibling that declares none: the root's values, --tint's initial
    // again - the root's group, shared.
    const q_style = cb.StyleElement(cascade, &q).?;
    try testing.expect(q_style.custom == root.custom);
    try testing.expect(customOf(q_style, "--y") == null);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

/// The colour `cascade` gives an element with the class `class`.
fn colourOfClass(cb: *CSSBase, cascade: *css.Cascade, class: [*:0]const u8) !u32 {
    const classes = [_][*:0]const u8{class};
    const e = css.Element{ .name = "p", .classes = &classes, .class_count = 1, .flags = .{ .root = true } };
    const got = cb.StyleElement(cascade, &e) orelse return error.NoStyle;
    defer cb.LeaveElement(cascade);
    return got.text.color.argb;
}

test "a sheet's media and its encoding, from its tags" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const green: u32 = 0xFF008000;
    const black: u32 = 0xFF000000;
    // `.é { color: green }` in ISO 8859-1, and the same after an
    // `@charset` that names it.
    const latin = ".\xE9 { color: green }";
    const declared = "@charset \"iso-8859-1\"; .\xE9 { color: green }";
    const Case = struct { text: []const u8, tags: []const utility.TagItem, matches: bool };
    const cases = [_]Case{
        // Read as UTF-8, the byte is no character: no class matches.
        .{ .text = latin, .tags = &.{.{}}, .matches = false },
        .{ .text = latin, .tags = &.{ .{ .tag = css.CSSA_Charset, .data = @intFromPtr("ISO-8859-1") }, .{} }, .matches = true },
        .{ .text = latin, .tags = &.{ .{ .tag = css.CSSA_DocumentCharset, .data = @intFromPtr("windows-1252") }, .{} }, .matches = true },
        // The protocol's name over the sheet's and the document's.
        .{ .text = declared, .tags = &.{ .{ .tag = css.CSSA_Charset, .data = @intFromPtr("utf-8") }, .{} }, .matches = false },
        // The sheet's own over the document's.
        .{ .text = declared, .tags = &.{ .{ .tag = css.CSSA_DocumentCharset, .data = @intFromPtr("utf-8") }, .{} }, .matches = true },
    };
    for (cases) |case| {
        const sheet = cb.ParseSheetTagList(case.text.ptr, case.text.len, case.tags.ptr).?;
        const cascade = cb.CreateCascadeTagList(null).?;
        try testing.expect(cb.AddSheet(cascade, sheet));
        try testing.expectEqual(if (case.matches) green else black, try colourOfClass(cb, cascade, "\xC3\xA9"));
        cb.DisposeCascade(cascade);
        cb.DisposeSheet(sheet);
    }

    // A sheet for wide windows only, as `<link media>` names one.
    const wide = ".w { color: green }";
    const media = [_]utility.TagItem{
        .{ .tag = css.CSSA_Media, .data = @intFromPtr("screen and (min-width: 1200px)") },
        .{},
    };
    const sheet = cb.ParseSheetTagList(wide, wide.len, &media).?;
    const narrow = [_]utility.TagItem{
        .{ .tag = css.CSSA_Width, .data = 800 },
        .{},
    };
    const cascade = cb.CreateCascadeTagList(&narrow).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    try testing.expectEqual(black, try colourOfClass(cb, cascade, "w"));
    const wider = [_]utility.TagItem{
        .{ .tag = css.CSSA_Width, .data = 1600 },
        .{},
    };
    cb.ResetCascade(cascade, &wider);
    try testing.expectEqual(green, try colourOfClass(cb, cascade, "w"));
    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

/// The measures a font hook gives: of a size, a quarter of it for the
/// x-height, three quarters for a capital, five eighths for `0` and
/// seven eighths for `水`; the calls counted.
const Measures = struct {
    calls: u32 = 0,

    fn measure(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const measures: *Measures = @ptrCast(@alignCast(hook.data.?));
        measures.calls += 1;
        if (font.size != size) return false;
        metrics.* = .{ .x_height = size / 4, .cap_height = size * 3 / 4, .zero_advance = size * 5 / 8, .ideograph_advance = size * 7 / 8 };
        return true;
    }
};

test "the font hook: ex, cap, ch and ic from the font, CSS's fallbacks without it" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = "p { font-size: 32px; padding: 1cap 4ch 2ic 2ex } span { font-size: 16px; padding-left: 1rex; padding-right: 1ex }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    var measures = Measures{};
    const hook = css.FontHook{ .function = Measures.measure, .data = &measures };
    const with_hook = [_]utility.TagItem{
        .{ .tag = css.CSSA_FontHook, .data = @intFromPtr(&hook) },
        .{},
    };
    const p = css.Element{ .name = "p", .flags = .{ .root = true } };
    const span = css.Element{ .name = "span" };

    const cascade = cb.CreateCascadeTagList(&with_hook).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const p_style = cb.StyleElement(cascade, &p).?;
    // At 32 pixels: a capital 24, `0` 20, `水` 28, an x 8.
    try testing.expectEqual(@as(f32, 24), p_style.edges.padding[0].px);
    try testing.expectEqual(@as(f32, 80), p_style.edges.padding[1].px);
    try testing.expectEqual(@as(f32, 56), p_style.edges.padding[2].px);
    try testing.expectEqual(@as(f32, 16), p_style.edges.padding[3].px);
    try testing.expect(measures.calls > 0);
    // `rex` the root's x-height, `ex` the span's own at 16 pixels.
    const span_style = cb.StyleElement(cascade, &span).?;
    try testing.expectEqual(@as(f32, 8), span_style.edges.padding[3].px);
    try testing.expectEqual(@as(f32, 4), span_style.edges.padding[1].px);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.DisposeCascade(cascade);

    // No hook: an x and `0` half an em, a capital seven tenths, `水` one.
    const plain = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(plain, sheet));
    const fallback = cb.StyleElement(plain, &p).?;
    try testing.expectApproxEqAbs(@as(f32, 22.4), fallback.edges.padding[0].px, 0.001);
    try testing.expectEqual(@as(f32, 64), fallback.edges.padding[1].px);
    try testing.expectEqual(@as(f32, 64), fallback.edges.padding[2].px);
    try testing.expectEqual(@as(f32, 32), fallback.edges.padding[3].px);
    cb.LeaveElement(plain);
    cb.DisposeCascade(plain);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "colours read on their own" {
    const rig = try Rig.open();
    const cb = rig.cb;
    var argb: u32 = 0x12345678;
    const Case = struct { []const u8, ?u32 };
    const cases = [_]Case{
        .{ "rebeccapurple", 0xFF663399 },
        .{ "#0f08", 0x8800FF00 },
        .{ " rgb(255 128 0 / 50%) ", 0x80FF8000 },
        .{ "oklch(62.796% 0.25768 29.2339)", 0xFFFF0000 },
        .{ "color-mix(in srgb, red, blue)", 0xFF800080 },
        .{ "transparent", 0x00000000 },
        .{ "red blue", null },
        .{ "", null },
    };
    for (cases) |case| {
        const ok = cb.ParseColour(case[0].ptr, case[0].len, &argb);
        if (case[1]) |expected| {
            try testing.expect(ok);
            try testing.expectEqual(expected, argb);
        } else try testing.expect(!ok);
    }
    try rig.close();
}

test "the system's colours (1.5): the palette's, in the element's scheme" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = "html { color-scheme: light dark } p { color-scheme: light }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    // The user prefers dark.
    const tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Scheme, .data = @intFromEnum(css.Scheme.dark) },
        .{},
    };
    const cascade = cb.CreateCascadeTagList(&tags).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const p = css.Element{ .name = "p" };
    const root_style = cb.StyleElement(cascade, &html).?;
    try testing.expectEqual(@as(u32, 0xFF121212), cb.SystemColour(cascade, root_style, css.CSSSC_CANVAS));
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), cb.SystemColour(cascade, root_style, css.CSSSC_CANVAS_TEXT));
    const p_style = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 0xFFFFFFFF), cb.SystemColour(cascade, p_style, css.CSSSC_CANVAS));
    try testing.expectEqual(@as(u32, 0xFF0000EE), cb.SystemColour(cascade, p_style, css.CSSSC_LINK_TEXT));
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    // Null: the scheme the user prefers; a colour the library does not
    // know, 0.
    try testing.expectEqual(@as(u32, 0xFF121212), cb.SystemColour(cascade, null, css.CSSSC_CANVAS));
    try testing.expectEqual(@as(u32, 0), cb.SystemColour(cascade, null, 19));
    cb.DisposeCascade(cascade);

    // A page that names no scheme is light for a user who prefers dark;
    // the caller's palette.
    var palette = css.Palette{ .light = @splat(0xFF000001), .dark = @splat(0xFF000002) };
    palette.light[css.CSSSC_CANVAS] = 0xFFFAFAFA;
    const plain_tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Scheme, .data = @intFromEnum(css.Scheme.dark) },
        .{ .tag = css.CSSA_Palette, .data = @intFromPtr(&palette) },
        .{},
    };
    const plain = cb.CreateCascadeTagList(&plain_tags).?;
    const plain_root = cb.StyleElement(plain, &html).?;
    try testing.expectEqual(@as(u32, 0xFFFAFAFA), cb.SystemColour(plain, plain_root, css.CSSSC_CANVAS));
    try testing.expectEqual(@as(u32, 0xFF000001), cb.SystemColour(plain, plain_root, css.CSSSC_LINK_TEXT));
    try testing.expectEqual(@as(u32, 0xFF000002), cb.SystemColour(plain, null, css.CSSSC_LINK_TEXT));
    cb.LeaveElement(plain);
    cb.DisposeCascade(plain);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "the calls that read: on the library's stack, made by the first and kept for the rest, on one of their own while another task's is on it" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const sys = kexec.SysBase.iface();
    const own = @import("../css_base.zig").cssBase(cb.lib());
    const declarations = "color: red; margin: 0 auto";
    const selector = "ul > li:nth-child(2n of .a)";
    const sheet = "@media (width > 1px) { p { color: green } }";
    var argb: u32 = 0;

    // Memory left for what is read, and not for a stack.
    const Hog = struct {
        fn take(region: *sdk.exec.MemHeader) *anyopaque {
            return kexec.SysBase.iface().AllocVec(region.free - 96 * 1024, sdk.exec.MEMF_ANY).?;
        }
    };

    // No stack before the first read; without the memory for one, a read
    // answers null.
    try testing.expect(own.read_stack == null);
    var hog = Hog.take(rig.region);
    try testing.expect(cb.ParseDeclarations(declarations.ptr, declarations.len) == null);
    try testing.expect(own.read_stack == null);
    sys.FreeVec(hog);

    // The first read makes it.
    cb.DisposeDeclarations(cb.ParseDeclarations(declarations.ptr, declarations.len) orelse return error.NotRead);
    const stack = own.read_stack orelse return error.NoStack;

    // Made, it is the next reads' - each call's, CalcValue's deep one's
    // too - with no more memory than what they read.
    hog = Hog.take(rig.region);
    cb.DisposeDeclarations(cb.ParseDeclarations(declarations.ptr, declarations.len) orelse return error.NotRead);
    cb.DisposeSelector(cb.ParseSelector(selector.ptr, selector.len) orelse return error.NotRead);
    cb.DisposeSheet(cb.ParseSheetTagList(sheet.ptr, sheet.len, null) orelse return error.NotRead);
    try testing.expect(cb.ParseColour("color-mix(in srgb, red, blue)", 29, &argb));
    try testing.expectEqual(@as(u32, 0xFF800080), argb);
    try testing.expectEqual(stack, own.read_stack.?);

    // While another task reads on it, a read takes a stack of its own:
    // none without the memory, ...
    own.reading = 1;
    try testing.expect(cb.ParseDeclarations(declarations.ptr, declarations.len) == null);
    sys.FreeVec(hog);
    // ... one with it, the library's left as it was.
    cb.DisposeDeclarations(cb.ParseDeclarations(declarations.ptr, declarations.len) orelse return error.NotRead);
    try testing.expectEqual(@as(u32, 1), own.reading);
    try testing.expectEqual(stack, own.read_stack.?);
    own.reading = 0;

    // The last closer gives it back: `close` finds the memory whole.
    try rig.close();
}

test "a fragment's text found (1.11): StyleOver styles ::target-text where a rule names it, and only there" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\p::target-text { color: lime; background-color: green }
    ;
    const sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const div = css.Element{ .name = "div", .flags = .{ .root = true } };
    const p = css.Element{ .name = "p" };

    const div_style = cb.StyleElement(cascade, &div).?;
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_TARGET_TEXT, 0, div_style) == null);
    const p_style = cb.StyleElement(cascade, &p).?;
    const found = cb.StyleOver(cascade, css.CSSPE_TARGET_TEXT, 0, p_style).?;
    try testing.expectEqual(@as(u32, 0xFF00FF00), found.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF008000), found.background.color.argb);
    // Not a selection's.
    try testing.expect(cb.StyleOver(cascade, css.CSSPE_SELECTION, 0, p_style) == null);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "a page's own fonts (1.12): FontFace answers the sheets' @font-face faces, a style its features and palette" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\@font-face { font-family: Page Sans; src: url(a.woff2) format(woff2), url(a.eot) format(embedded-opentype); font-weight: 700 300 }
        \\@supports font-format(woff) and font-tech(palettes) { @font-face { font-family: Page Serif; src: url(b.woff) format(woff) } }
        \\@font-face { font-family: Page Mono }
        \\p { font-feature-settings: "smcp", "onum" 0; font-palette: dark }
    ;
    const address = "styles/site.css";
    const tags = [_]utility.TagItem{ .{ .tag = css.CSSA_Address, .data = @intFromPtr(address) }, .{} };
    const sheet = cb.ParseSheetTagList(page, page.len, &tags).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    // The faces in their order, the source the library does not answer
    // for left out; a rule without a source no face.
    const sans = cb.FontFace(cascade, 0).?;
    try testing.expectEqualStrings("Page Sans", std.mem.span(sans.family));
    try testing.expectEqualStrings(address, std.mem.span(sans.base.?));
    try testing.expectEqual(@as(u32, 1), sans.source_count);
    try testing.expectEqualStrings("a.woff2", std.mem.span(sans.sources[0].text));
    try testing.expectEqual(css.FontFormat.woff2, sans.sources[0].format);
    try testing.expectEqual([2]f32{ 300, 700 }, sans.weight);
    const serif = cb.FontFace(cascade, 1).?;
    try testing.expectEqualStrings("Page Serif", std.mem.span(serif.family));
    try testing.expect(cb.FontFace(cascade, 2) == null);

    const p = css.Element{ .name = "p", .flags = .{ .root = true } };
    const style = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 2), style.font.feature_count);
    try testing.expectEqual(css.FeatureSetting{ .tag = "onum".*, .value = 0 }, style.font.features.?[0]);
    try testing.expectEqual(css.FeatureSetting{ .tag = "smcp".* }, style.font.features.?[1]);
    try testing.expectEqual(css.FontPaletteKind.dark, style.font.palette.kind);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "what a state reaches (1.14): StateEffects answers from the compounds that test it, nested, through & and :has()" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const page =
        \\a:hover { color: red }
        \\nav li:hover > ul { display: block }
        \\.card:focus-within + .card { outline: 1px solid }
        \\:is(.menu:hover, .bar) span { color: blue }
        \\.tab { &:checked ~ .panel { display: block } }
        \\p:hover::before { content: "x" }
        \\:read-only { color: grey }
        \\@media (width > 100000px) { em:active { color: red } }
        \\li:nth-child(odd of :focus) { color: red }
        \\li:nth-last-child(1 of .x:focus-visible) { color: red }
    ;
    const sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const hover = css.ElementState{ .hover = true };

    // The subject: the element itself; one of its pseudo-elements too.
    const a = css.Element{ .name = "a" };
    try testing.expectEqual(css.CSSSE_SELF, cb.StateEffects(cascade, &a, &hover));
    try testing.expectEqual(css.CSSSE_SELF, cb.StateEffects(cascade, &css.Element{ .name = "p" }, &hover));
    // Followed by a child combinator: what it holds.
    try testing.expectEqual(css.CSSSE_DESCENDANTS, cb.StateEffects(cascade, &css.Element{ .name = "LI" }, &hover));
    // By its class, in a list a compound holds that is not the subject.
    const menu_classes = [_][*:0]const u8{ "x", "menu" };
    const menu = css.Element{ .name = "div", .classes = &menu_classes, .class_count = 2 };
    try testing.expectEqual(css.CSSSE_DESCENDANTS, cb.StateEffects(cascade, &menu, &hover));
    // A sibling combinator after it: its later siblings.
    const card_classes = [_][*:0]const u8{"card"};
    const card = css.Element{ .name = "section", .classes = &card_classes, .class_count = 1 };
    try testing.expectEqual(css.CSSSE_SIBLINGS, cb.StateEffects(cascade, &card, &.{ .focus_within = true }));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &card, &hover));
    // Through `&`: the outer rule's compound, before `~`.
    const tab_classes = [_][*:0]const u8{"tab"};
    const tab = css.Element{ .name = "input", .classes = &tab_classes, .class_count = 1 };
    try testing.expectEqual(css.CSSSE_SIBLINGS, cb.StateEffects(cascade, &tab, &.{ .checked = true }));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &css.Element{ .name = "input" }, &.{ .checked = true }));
    // `:read-only` tests `read_write`; a rule that does not hold, nothing.
    try testing.expectEqual(css.CSSSE_SELF, cb.StateEffects(cascade, &css.Element{ .name = "input" }, &.{ .read_write = true }));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &css.Element{ .name = "em" }, &.{ .active = true }));
    // An element no compound may match, and a state no rule tests.
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &css.Element{ .name = "div" }, &hover));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &a, &.{ .target = true }));
    // Counted by `:nth-child(... of S)`: the later siblings too; by
    // `:nth-last-child()`, the earlier: any element, where it may be
    // one of S.
    try testing.expectEqual(css.CSSSE_SELF | css.CSSSE_SIBLINGS, cb.StateEffects(cascade, &css.Element{ .name = "li" }, &.{ .focus = true }));
    const all_four = css.CSSSE_SELF | css.CSSSE_DESCENDANTS | css.CSSSE_SIBLINGS | css.CSSSE_ANCESTORS;
    const x_classes = [_][*:0]const u8{"x"};
    try testing.expectEqual(all_four, cb.StateEffects(cascade, &css.Element{ .name = "b", .classes = &x_classes, .class_count = 1 }, &.{ .focus_visible = true }));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &a, &.{ .focus_visible = true }));

    // A state in `:has()` reaches any element, from the elements its
    // compound may match: the sheets asked again once one is added.
    const more = "main:has(img:hover) { color: red } @scope (.box:focus) { p { color: red } }";
    const second = cb.ParseSheetTagList(more, more.len, null).?;
    try testing.expect(cb.AddSheet(cascade, second));
    const all = css.CSSSE_SELF | css.CSSSE_DESCENDANTS | css.CSSSE_SIBLINGS | css.CSSSE_ANCESTORS;
    try testing.expectEqual(all, cb.StateEffects(cascade, &css.Element{ .name = "img" }, &hover));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &css.Element{ .name = "div" }, &hover));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &css.Element{ .name = "img" }, &.{ .target = true }));
    const box_classes = [_][*:0]const u8{"box"};
    try testing.expectEqual(all, cb.StateEffects(cascade, &css.Element{ .name = "div", .classes = &box_classes, .class_count = 1 }, &.{ .focus = true }));

    // In `:not()`, of the element the compound that holds it is of: an
    // element that cannot be a `.stack` reaches nothing by it.
    const third_text = ".stack:not(:active) > .more { color: red } :is(.right .body):active:not([x]) .avatar { color: red } .icon:where(:not(:active)) { color: red }";
    const third = cb.ParseSheetTagList(third_text, third_text.len, null).?;
    try testing.expect(cb.AddSheet(cascade, third));
    const stack_classes = [_][*:0]const u8{"stack"};
    try testing.expectEqual(css.CSSSE_DESCENDANTS, cb.StateEffects(cascade, &css.Element{ .name = "div", .classes = &stack_classes, .class_count = 1 }, &.{ .active = true }));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &css.Element{ .name = "html" }, &.{ .active = true }));
    // `defined`, true by default, changes where it is given false.
    const fourth_text = "x-y:not(:defined) + p { color: red }";
    const fourth = cb.ParseSheetTagList(fourth_text, fourth_text.len, null).?;
    try testing.expect(cb.AddSheet(cascade, fourth));
    try testing.expectEqual(@as(u32, 0), cb.StateEffects(cascade, &css.Element{ .name = "x-y" }, &.{ .hover = true }));
    try testing.expectEqual(css.CSSSE_SIBLINGS, cb.StateEffects(cascade, &css.Element{ .name = "x-y" }, &.{ .defined = false }));
    // `:where()` names nothing itself: `.icon` holds it.
    const icon_classes = [_][*:0]const u8{"icon"};
    try testing.expectEqual(css.CSSSE_SELF, cb.StateEffects(cascade, &css.Element{ .name = "span", .classes = &icon_classes, .class_count = 1 }, &.{ .active = true }));
    // Its name in `:is()`.
    const body_classes = [_][*:0]const u8{"body"};
    try testing.expectEqual(css.CSSSE_DESCENDANTS, cb.StateEffects(cascade, &css.Element{ .name = "div", .classes = &body_classes, .class_count = 1 }, &.{ .active = true }));

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(fourth);
    cb.DisposeSheet(third);
    cb.DisposeSheet(second);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "a walk begun again (1.14): RestartCascade keeps the styles, the same style answered as the same pointer" {
    const rig = try Rig.open();
    const cb = rig.cb;
    // A calculation the same each time too: kept once.
    const page = "a { color: blue } a:hover { color: red } p + a { color: green } p { width: min(100%, 30em) }";
    const sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const root = css.Element{ .name = "div", .flags = .{ .root = true } };
    const first = css.Element{ .name = "p", .index = 1, .count = 3 };
    var link = css.Element{ .name = "a", .index = 2, .count = 3 };
    const last = css.Element{ .name = "a", .index = 3, .count = 3 };
    const styles = struct {
        fn walk(b: *CSSBase, c: *css.Cascade, r: *const css.Element, kids: [3]*const css.Element) [4]*const css.Style {
            var out: [4]*const css.Style = undefined;
            out[0] = b.StyleElement(c, r).?;
            for (kids, 1..) |kid, i| {
                out[i] = b.StyleElement(c, kid).?;
                b.LeaveElement(c);
            }
            b.LeaveElement(c);
            return out;
        }
    };
    const was = styles.walk(cb, cascade, &root, .{ &first, &link, &last });
    try testing.expectEqual(@as(u32, 0xFF008000), was[2].text.color.argb);
    try testing.expectEqual(css.LengthKind.expression, was[1].box.width.value.kind);

    // Again, the link hovered: its style new, the others' the same, the
    // old one kept; the sibling before it entered first as before.
    cb.RestartCascade(cascade);
    link.state.hover = true;
    const now = styles.walk(cb, cascade, &root, .{ &first, &link, &last });
    try testing.expect(now[0] == was[0]);
    try testing.expect(now[1] == was[1]);
    try testing.expect(now[2] != was[2]);
    try testing.expect(now[3] == was[3]);
    try testing.expectEqual(@as(u32, 0xFFFF0000), now[2].text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF008000), was[2].text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), now[3].text.color.argb);

    // Left again: the first walk's style answered again.
    cb.RestartCascade(cascade);
    link.state.hover = false;
    const back = styles.walk(cb, cascade, &root, .{ &first, &link, &last });
    try testing.expect(back[2] == was[2]);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "custom properties styled again: the same values in the group they were in, and with a sheet added that registers one, its initial value too" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = "html { --a: 1px; --b: var(--a) x } p { --c: y }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const p = css.Element{ .name = "p", .flags = .{ .empty = true } };

    const root = cb.StyleElement(cascade, &html).?;
    const p_style = cb.StyleElement(cascade, &p).?;
    try testing.expectEqualStrings("1px x", customOf(p_style, "--b").?);
    try testing.expectEqualStrings("y", customOf(p_style, "--c").?);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    // Styled again, each one's custom properties worked out anew: the
    // groups they were in.
    cb.RestartCascade(cascade);
    try testing.expect(cb.StyleElement(cascade, &html).?.custom == root.custom);
    try testing.expect(cb.StyleElement(cascade, &p).?.custom == p_style.custom);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    // A sheet that registers --d: the same values, with its initial
    // value, in new groups.
    const more = "@property --d { syntax: '<length>'; inherits: true; initial-value: 3px }";
    const registers = cb.ParseSheetTagList(more, more.len, null).?;
    try testing.expect(cb.AddSheet(cascade, registers));
    cb.RestartCascade(cascade);
    const again = cb.StyleElement(cascade, &html).?;
    try testing.expectEqualStrings("3px", customOf(again, "--d").?);
    try testing.expectEqualStrings("1px x", customOf(again, "--b").?);
    const p_again = cb.StyleElement(cascade, &p).?;
    try testing.expectEqualStrings("3px", customOf(p_again, "--d").?);
    try testing.expectEqualStrings("y", customOf(p_again, "--c").?);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(registers);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "custom properties styled again: the map of the same parent's and declarations taken again, a style attribute's by its text, another state's worked out" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = "html { --a: 1px } p { --b: var(--a) x } p:hover { --b: 2px } em { --d: var(--c) }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    const first = "--c: one; color: red";
    var block = cb.ParseDeclarations(first, first.len).?;
    var p = css.Element{ .name = "p", .style = block };
    const em = css.Element{ .name = "em", .flags = .{ .empty = true } };

    const root = cb.StyleElement(cascade, &html).?;
    const p_style = cb.StyleElement(cascade, &p).?;
    const em_style = cb.StyleElement(cascade, &em).?;
    try testing.expectEqualStrings("1px x", customOf(p_style, "--b").?);
    try testing.expectEqualStrings("one", customOf(em_style, "--d").?);
    for (0..3) |_| cb.LeaveElement(cascade);

    // Styled again as they were: the same groups.
    cb.RestartCascade(cascade);
    try testing.expect(cb.StyleElement(cascade, &html).?.custom == root.custom);
    try testing.expect(cb.StyleElement(cascade, &p).?.custom == p_style.custom);
    try testing.expect(cb.StyleElement(cascade, &em).?.custom == em_style.custom);
    for (0..3) |_| cb.LeaveElement(cascade);

    // A style attribute given back and another read, which may be where
    // it was: its text, and what is in it.
    const attributes = [_][]const u8{ "--c: two", "--c: one; color: red", "--c: three" };
    const values = [_][]const u8{ "two", "one", "three" };
    for (attributes, values) |attribute, value| {
        cb.DisposeDeclarations(block);
        block = cb.ParseDeclarations(attribute.ptr, attribute.len).?;
        p.style = block;
        cb.RestartCascade(cascade);
        _ = cb.StyleElement(cascade, &html).?;
        const again = cb.StyleElement(cascade, &p).?;
        const em_again = cb.StyleElement(cascade, &em).?;
        try testing.expectEqualStrings(value, customOf(again, "--c").?);
        try testing.expectEqualStrings(value, customOf(em_again, "--d").?);
        try testing.expectEqualStrings("1px x", customOf(again, "--b").?);
        for (0..3) |_| cb.LeaveElement(cascade);
    }

    // Hovered, and not: each state's declarations.
    p.state.hover = true;
    cb.RestartCascade(cascade);
    _ = cb.StyleElement(cascade, &html).?;
    try testing.expectEqualStrings("2px", customOf(cb.StyleElement(cascade, &p).?, "--b").?);
    for (0..2) |_| cb.LeaveElement(cascade);
    p.state.hover = false;
    cb.RestartCascade(cascade);
    _ = cb.StyleElement(cascade, &html).?;
    try testing.expectEqualStrings("1px x", customOf(cb.StyleElement(cascade, &p).?, "--b").?);
    for (0..2) |_| cb.LeaveElement(cascade);

    // The root's own changed: its children's worked out again from it.
    const root_attribute = "--a: 3px";
    const root_block = cb.ParseDeclarations(root_attribute, root_attribute.len).?;
    const html_styled = css.Element{ .name = "html", .style = root_block, .flags = .{ .root = true } };
    cb.RestartCascade(cascade);
    _ = cb.StyleElement(cascade, &html_styled).?;
    try testing.expectEqualStrings("3px x", customOf(cb.StyleElement(cascade, &p).?, "--b").?);
    for (0..2) |_| cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeDeclarations(root_block);
    cb.DisposeDeclarations(block);
    cb.DisposeSheet(sheet);
    try rig.close();
}

/// The style of a root `div` of `class`, its one animation `time` seconds
/// in, the walk begun again for it.
fn styleAt(cb: *CSSBase, cascade: *css.Cascade, class: [*:0]const u8, time: f64) !*const css.Style {
    const classes = [_][*:0]const u8{class};
    const times = [_]f64{time};
    const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = 1, .animation_times = &times };
    cb.RestartCascade(cascade);
    const got = cb.StyleElement(cascade, &e) orelse return error.NoStyle;
    cb.LeaveElement(cascade);
    return got;
}

test "three dimensions (1.20): transform's 3D functions as they compute, each X, Y and Z form the function of three" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\.f { transform: translate3d(1px, 50%, 3px) translateZ(4px) scale3d(2, 3, 50%) scaleZ(5) rotate3d(1, 2, 3, 0.25turn) rotateX(10deg) rotateY(20deg) rotateZ(30deg) perspective(100px) perspective(none) matrix3d(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 5, 6, 7, 1) translate(2px) }
        \\.bad { transform: rotate(5deg); transform: translate3d(1px, 2px, 3%); transform: perspective(-1px) }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const s = try styleAt(cb, cascade, "f", 0);
    try testing.expectEqual(@as(u32, 12), s.box.transform_count);
    const t = s.box.transforms.?;
    const kinds = [_]css.TransformKind{ .translate3d, .translate3d, .scale3d, .scale3d, .rotate3d, .rotate3d, .rotate3d, .rotate3d, .perspective, .perspective, .matrix3d, .translate };
    for (kinds, t[0..kinds.len]) |kind, f| try testing.expectEqual(kind, f.kind);
    // translate3d(): across and down as lengths or percentages, the
    // depth in pixels the first number; translateZ() the depth alone.
    try testing.expectEqual(@as(f32, 1), t[0].x.px);
    try testing.expectEqual(css.LengthKind.percentage, t[0].y.kind);
    try testing.expectEqual(@as(f32, 50), t[0].y.percent);
    try testing.expectEqual(@as(f32, 3), t[0].values[0]);
    try testing.expectEqual(@as(f32, 0), t[1].x.px);
    try testing.expectEqual(@as(f32, 4), t[1].values[0]);
    // scale3d(): three factors, a percentage as one; scaleZ() 1, 1 and
    // its own.
    try testing.expectEqualSlices(f32, &.{ 2, 3, 0.5 }, t[2].values[0..3]);
    try testing.expectEqualSlices(f32, &.{ 1, 1, 5 }, t[3].values[0..3]);
    // rotate3d(): the axis as written, the angle in degrees; rotateX(),
    // rotateY() and rotateZ() about each axis.
    try testing.expectEqualSlices(f32, &.{ 1, 2, 3, 90 }, t[4].values[0..4]);
    try testing.expectEqualSlices(f32, &.{ 1, 0, 0, 10 }, t[5].values[0..4]);
    try testing.expectEqualSlices(f32, &.{ 0, 1, 0, 20 }, t[6].values[0..4]);
    try testing.expectEqualSlices(f32, &.{ 0, 0, 1, 30 }, t[7].values[0..4]);
    // perspective(): its length, none infinitely far.
    try testing.expectEqual(@as(f32, 100), t[8].values[0]);
    try testing.expect(std.math.isInf(t[9].values[0]) and t[9].values[0] > 0);
    // matrix3d(): its sixteen as written, column by column.
    try testing.expectEqualSlices(f32, &.{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 5, 6, 7, 1 }, &t[10].values);
    try testing.expectEqual(@as(f32, 2), t[11].x.px);

    // A depth in percent and a perspective below 0 are not read: the turn
    // before them stays.
    const bad = try styleAt(cb, cascade, "bad", 0);
    try testing.expectEqual(@as(u32, 1), bad.box.transform_count);
    try testing.expectEqual(css.TransformKind.rotate, bad.box.transforms.?[0].kind);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "three dimensions (1.20): perspective, perspective-origin, transform-style and backface-visibility, none of them inherited, and will-change naming them" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\.a { font-size: 10px; perspective: 2em; perspective-origin: left 10px; transform-style: preserve-3d; backface-visibility: hidden; will-change: transform-style }
        \\.b { perspective: calc(-5px); perspective-origin: right 25%; will-change: perspective }
        \\.c { perspective: 1px; perspective: none; will-change: opacity }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const a_class = [_][*:0]const u8{"a"};
    const a = css.Element{ .name = "div", .classes = &a_class, .class_count = 1, .flags = .{ .root = true } };
    const child = css.Element{ .name = "div", .flags = .{ .empty = true } };
    const a_style = cb.StyleElement(cascade, &a).?;
    const e = a_style.effects;
    try testing.expect(!e.perspective.none);
    try testing.expectEqual(@as(f32, 20), e.perspective.length);
    try testing.expectEqual(css.LengthKind.percentage, e.perspective_origin.x.kind);
    try testing.expectEqual(@as(f32, 0), e.perspective_origin.x.percent);
    try testing.expectEqual(css.LengthKind.length, e.perspective_origin.y.kind);
    try testing.expectEqual(@as(f32, 10), e.perspective_origin.y.px);
    try testing.expectEqual(css.TransformStyle.preserve_3d, e.transform_style);
    try testing.expectEqual(css.BackfaceVisibility.hidden, e.backface_visibility);
    // `transform-style` named: a stacking context and the containing
    // block of what is positioned in it, as `transform` is.
    const w = a_style.layout.will_change;
    try testing.expect(w.stacking and w.fixed_container and w.absolute_container);
    // The child has the initial values.
    const child_style = cb.StyleElement(cascade, &child).?;
    const ce = child_style.effects;
    try testing.expect(ce.perspective.none);
    try testing.expectEqual(@as(f32, 50), ce.perspective_origin.x.percent);
    try testing.expectEqual(@as(f32, 50), ce.perspective_origin.y.percent);
    try testing.expectEqual(css.TransformStyle.flat, ce.transform_style);
    try testing.expectEqual(css.BackfaceVisibility.visible, ce.backface_visibility);
    try testing.expect(!child_style.layout.will_change.stacking);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    // A length below 0 worked out is 0; `perspective` named is both too.
    const b = try styleAt(cb, cascade, "b", 0);
    try testing.expect(!b.effects.perspective.none);
    try testing.expectEqual(@as(f32, 0), b.effects.perspective.length);
    try testing.expectEqual(@as(f32, 100), b.effects.perspective_origin.x.percent);
    try testing.expectEqual(@as(f32, 25), b.effects.perspective_origin.y.percent);
    try testing.expect(b.layout.will_change.stacking and b.layout.will_change.fixed_container);
    const c = try styleAt(cb, cascade, "c", 0);
    try testing.expect(c.effects.perspective.none);
    try testing.expect(c.layout.will_change.stacking and !c.layout.will_change.fixed_container);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "three dimensions (1.20): transforms mixed as CSS Transforms 2 mixes them - a turn about y by its angle, lists that do not pair up as matrices, perspective() by its nearness - and the four properties" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\@keyframes turn { from { transform: rotateY(0deg) } to { transform: rotateY(90deg) } }
        \\@keyframes axes { from { transform: rotateX(90deg) } to { transform: rotateY(90deg) } }
        \\@keyframes apart { from { transform: translateZ(10px) rotate(0deg) } to { transform: scale3d(2, 2, 2) } }
        \\@keyframes eye { from { transform: perspective(100px) } to { transform: perspective(none) } }
        \\@keyframes flat { from { transform: rotate(0deg) } to { transform: scale(2) } }
        \\@keyframes one { from { rotate: x 90deg } to { rotate: y 90deg } }
        \\@keyframes room { from { perspective: 100px; perspective-origin: 0% 0%; transform-style: flat } to { perspective: 300px; perspective-origin: 100% 50%; transform-style: preserve-3d } }
        \\@keyframes far { from { perspective: none } to { perspective: 300px } }
        \\.turn { animation: turn 1s linear both }
        \\.axes { animation: axes 1s linear both }
        \\.apart { animation: apart 1s linear both }
        \\.eye { animation: eye 1s linear both }
        \\.flat { animation: flat 1s linear both }
        \\.one { animation: one 1s linear both }
        \\.room { animation: room 1s linear both }
        \\.far { animation: far 1s linear both }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    // rotateY() to rotateY(): about y by half the angle.
    const turn = try styleAt(cb, cascade, "turn", 0.5);
    try testing.expectEqual(@as(u32, 1), turn.box.transform_count);
    try testing.expectEqual(css.TransformKind.rotate3d, turn.box.transforms.?[0].kind);
    try testing.expectEqualSlices(f32, &.{ 0, 1, 0, 45 }, turn.box.transforms.?[0].values[0..4]);
    // About x to about y: along the arc between them, about x and y
    // alike, by 2 acos(sqrt(2/3)).
    const axes = (try styleAt(cb, cascade, "axes", 0.5)).box.transforms.?[0];
    try testing.expectEqual(css.TransformKind.rotate3d, axes.kind);
    try testing.expectApproxEqAbs(@as(f32, 0.70711), axes.values[0], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 0.70711), axes.values[1], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 0), axes.values[2], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 70.5288), axes.values[3], 1e-3);
    // A depth and a turn to a scale: no primitive in common, the two as
    // matrices, half the depth and half way to twice the size.
    const apart = try styleAt(cb, cascade, "apart", 0.5);
    try testing.expectEqual(@as(u32, 1), apart.box.transform_count);
    const m = apart.box.transforms.?[0];
    try testing.expectEqual(css.TransformKind.matrix3d, m.kind);
    const want = [16]f32{ 1.5, 0, 0, 0, 0, 1.5, 0, 0, 0, 0, 1.5, 0, 0, 0, 5, 1 };
    for (want, m.values) |w, v| try testing.expectApproxEqAbs(w, v, 1e-5);
    // perspective(100px) to none: half as near, 200 pixels.
    const eye = (try styleAt(cb, cascade, "eye", 0.5)).box.transforms.?[0];
    try testing.expectEqual(css.TransformKind.perspective, eye.kind);
    try testing.expectApproxEqAbs(@as(f32, 200), eye.values[0], 1e-3);
    // Two flat lists that do not pair up flip half way, as before.
    try testing.expectEqual(css.TransformKind.rotate, (try styleAt(cb, cascade, "flat", 0.25)).box.transforms.?[0].kind);
    try testing.expectEqual(css.TransformKind.scale, (try styleAt(cb, cascade, "flat", 0.75)).box.transforms.?[0].kind);
    // `rotate` about two axes: along the arc too.
    const one = (try styleAt(cb, cascade, "one", 0.5)).effects.rotate;
    try testing.expect(!one.none);
    try testing.expectApproxEqAbs(@as(f32, 0.70711), one.axis[0], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 0.70711), one.axis[1], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 70.5288), one.angle, 1e-3);
    // `perspective` as a length, `perspective-origin` as a position,
    // `transform-style` flipped half way; none to a length flipped too.
    const room = (try styleAt(cb, cascade, "room", 0.25)).effects;
    try testing.expectApproxEqAbs(@as(f32, 150), room.perspective.length, 1e-3);
    try testing.expectApproxEqAbs(@as(f32, 25), room.perspective_origin.x.percent, 1e-3);
    try testing.expectApproxEqAbs(@as(f32, 12.5), room.perspective_origin.y.percent, 1e-3);
    try testing.expectEqual(css.TransformStyle.flat, room.transform_style);
    try testing.expectEqual(css.TransformStyle.preserve_3d, (try styleAt(cb, cascade, "room", 0.75)).effects.transform_style);
    try testing.expect((try styleAt(cb, cascade, "far", 0.25)).effects.perspective.none);
    const far = (try styleAt(cb, cascade, "far", 0.75)).effects.perspective;
    try testing.expect(!far.none);
    try testing.expectEqual(@as(f32, 300), far.length);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "East Asian text (1.21): the six properties at the end of css.Text, inherited, `open` alone by the element's writing mode, the -webkit- names" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\.a { color: rgb(0 0 255); text-combine-upright: all; ruby-position: inter-character; ruby-align: space-between; text-emphasis: triangle rgb(255 0 0); text-emphasis-position: under left }
        \\.b { color: rgb(0 128 0); writing-mode: vertical-rl; text-emphasis-style: open; text-emphasis-color: currentcolor }
        \\.c { text-combine-upright: digits 2; ruby-position: alternate; text-emphasis-style: filled open; ruby-merge: merge }
        \\.w { -webkit-text-combine: horizontal; -webkit-ruby-position: after; -webkit-writing-mode: vertical-lr; -webkit-text-orientation: vertical-right; -webkit-text-emphasis: "\25B2"; -webkit-text-emphasis-position: auto }
        \\.o { -webkit-ruby-position: before; text-orientation: sideways-right; text-emphasis: sesame }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const a_class = [_][*:0]const u8{"a"};
    const b_class = [_][*:0]const u8{"b"};
    const c_class = [_][*:0]const u8{"c"};
    const a = css.Element{ .name = "div", .classes = &a_class, .class_count = 1, .flags = .{ .root = true } };
    const b = css.Element{ .name = "p", .classes = &b_class, .class_count = 1 };
    const c = css.Element{ .name = "span", .classes = &c_class, .class_count = 1, .flags = .{ .empty = true } };
    const t = cb.StyleElement(cascade, &a).?.text;
    try testing.expectEqual(css.TextCombineUpright.all, t.text_combine_upright);
    try testing.expectEqual(css.RubyPosition.inter_character, t.ruby_position);
    try testing.expectEqual(css.RubyAlign.space_between, t.ruby_align);
    try testing.expectEqual(css.EmphasisShape.triangle, t.text_emphasis_style.shape);
    try testing.expect(!t.text_emphasis_style.open);
    try testing.expectEqual(@as(u32, 0xFFFF0000), t.text_emphasis_colour.argb);
    try testing.expect(!t.text_emphasis_colour.current);
    try testing.expectEqual(css.EmphasisPosition{ .under = true, .left = true }, t.text_emphasis_position);
    // `open` alone in a column: open sesame; `currentcolor` the
    // element's own colour, and kept so for what inherits it.
    const bt = cb.StyleElement(cascade, &b).?.text;
    try testing.expectEqual(css.EmphasisShape.sesame, bt.text_emphasis_style.shape);
    try testing.expect(bt.text_emphasis_style.open);
    try testing.expectEqual(@as(u32, 0xFF008000), bt.text_emphasis_colour.argb);
    try testing.expect(bt.text_emphasis_colour.current);
    // The rest inherited.
    try testing.expectEqual(css.TextCombineUpright.all, bt.text_combine_upright);
    try testing.expectEqual(css.RubyPosition.inter_character, bt.ruby_position);
    try testing.expectEqual(css.RubyAlign.space_between, bt.ruby_align);
    try testing.expectEqual(css.EmphasisPosition{ .under = true, .left = true }, bt.text_emphasis_position);
    // What is left out is not read: each inherited from `b`.
    const ct = cb.StyleElement(cascade, &c).?.text;
    try testing.expectEqual(css.TextCombineUpright.all, ct.text_combine_upright);
    try testing.expectEqual(css.RubyPosition.inter_character, ct.ruby_position);
    try testing.expectEqual(css.EmphasisShape.sesame, ct.text_emphasis_style.shape);
    try testing.expect(ct.text_emphasis_style.open);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    // The -webkit- names, and the initial values where none is given.
    const wt = (try styleAt(cb, cascade, "w", 0)).text;
    try testing.expectEqual(css.TextCombineUpright.all, wt.text_combine_upright);
    try testing.expectEqual(css.RubyPosition.under, wt.ruby_position);
    try testing.expectEqual(css.WritingMode.vertical_lr, wt.writing_mode);
    try testing.expectEqual(css.TextOrientation.mixed, wt.text_orientation);
    try testing.expectEqual(css.EmphasisShape.string, wt.text_emphasis_style.shape);
    try testing.expectEqualStrings("\u{25B2}", std.mem.span(wt.text_emphasis_style.string.?));
    try testing.expect(wt.text_emphasis_colour.current);
    try testing.expectEqual(@as(u32, 0xFF000000), wt.text_emphasis_colour.argb);
    try testing.expectEqual(css.EmphasisPosition{ .auto = true }, wt.text_emphasis_position);
    try testing.expectEqual(css.RubyAlign.space_around, wt.ruby_align);
    const ot = (try styleAt(cb, cascade, "o", 0)).text;
    try testing.expectEqual(css.RubyPosition.over, ot.ruby_position);
    try testing.expectEqual(css.TextOrientation.sideways, ot.text_orientation);
    try testing.expectEqual(css.EmphasisShape.sesame, ot.text_emphasis_style.shape);
    try testing.expect(!ot.text_emphasis_style.open);
    try testing.expectEqual(css.TextCombineUpright.none, ot.text_combine_upright);
    try testing.expectEqual(css.EmphasisPosition{}, ot.text_emphasis_position);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "East Asian text (1.21): text-emphasis-color mixed as colours are, the other five flipped half way" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\@keyframes marks { from { text-emphasis-color: rgb(0 0 0); text-emphasis-style: dot; text-emphasis-position: over; ruby-position: over; ruby-align: start; text-combine-upright: none } to { text-emphasis-color: rgb(200 100 0); text-emphasis-style: "*"; text-emphasis-position: under left; ruby-position: under; ruby-align: center; text-combine-upright: all } }
        \\.m { animation: marks 1s linear both }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const early = (try styleAt(cb, cascade, "m", 0.25)).text;
    try testing.expectEqual(@as(u32, 0xFF321900), early.text_emphasis_colour.argb);
    try testing.expectEqual(css.EmphasisShape.dot, early.text_emphasis_style.shape);
    try testing.expectEqual(css.EmphasisPosition{}, early.text_emphasis_position);
    try testing.expectEqual(css.RubyPosition.over, early.ruby_position);
    try testing.expectEqual(css.RubyAlign.start, early.ruby_align);
    try testing.expectEqual(css.TextCombineUpright.none, early.text_combine_upright);
    const late = (try styleAt(cb, cascade, "m", 0.75)).text;
    try testing.expectEqual(@as(u32, 0xFF964B00), late.text_emphasis_colour.argb);
    try testing.expectEqual(css.EmphasisShape.string, late.text_emphasis_style.shape);
    try testing.expectEqualStrings("*", std.mem.span(late.text_emphasis_style.string.?));
    try testing.expectEqual(css.EmphasisPosition{ .under = true, .left = true }, late.text_emphasis_position);
    try testing.expectEqual(css.RubyPosition.under, late.ruby_position);
    try testing.expectEqual(css.RubyAlign.center, late.ruby_align);
    try testing.expectEqual(css.TextCombineUpright.all, late.text_combine_upright);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

/// The measures of `Measures`, and nine eighths of a size for `0` set
/// upright down a column.
const UprightMeasures = struct {
    fn measure(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        _ = hook;
        if (font.size != size) return false;
        metrics.* = .{ .x_height = size / 4, .cap_height = size * 3 / 4, .zero_advance = size * 5 / 8, .ideograph_advance = size * 7 / 8, .zero_upright = size * 9 / 8 };
        return true;
    }
};

test "ch of an element set upright down a column: its 0 upright, an em without the font's word (1.22)" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text = "p { font-size: 32px; writing-mode: vertical-rl; padding-left: 2ch } .up { text-orientation: upright } .side { writing-mode: sideways-rl; text-orientation: upright } span { font-size: 1ch; padding-left: 1ch }";
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const hook = css.FontHook{ .function = UprightMeasures.measure };
    const with_hook = [_]utility.TagItem{
        .{ .tag = css.CSSA_FontHook, .data = @intFromPtr(&hook) },
        .{},
    };
    const Case = struct { class: ?[*:0]const u8, hooked: f32, plain: f32 };
    // At 32 pixels `0` is 20 across and 36 upright; CSS's fallbacks half
    // an em across, a whole one upright. sideways-rl sets nothing upright.
    const cases = [_]Case{
        .{ .class = null, .hooked = 40, .plain = 32 },
        .{ .class = "up", .hooked = 72, .plain = 64 },
        .{ .class = "side", .hooked = 40, .plain = 32 },
    };
    for ([_]bool{ true, false }) |hooked| {
        const cascade = cb.CreateCascadeTagList(if (hooked) &with_hook else null).?;
        try testing.expect(cb.AddSheet(cascade, sheet));
        for (cases) |case| {
            const classes = [_][*:0]const u8{case.class orelse ""};
            const p = css.Element{ .name = "p", .classes = if (case.class != null) &classes else null, .class_count = if (case.class != null) 1 else 0, .flags = .{ .root = true } };
            const style = cb.StyleElement(cascade, &p).?;
            try testing.expectEqual(if (hooked) case.hooked else case.plain, style.edges.padding[3].px);
            if (hooked and case.class != null and std.mem.eql(u8, std.mem.span(case.class.?), "up")) {
                // A child's `font-size: 1ch` is its parent's `0` upright,
                // its own `ch` its own font's at that size.
                const span = css.Element{ .name = "span" };
                const span_style = cb.StyleElement(cascade, &span).?;
                try testing.expectEqual(@as(f32, 36), span_style.font.size);
                try testing.expectEqual(@as(f32, 40.5), span_style.edges.padding[3].px);
                cb.LeaveElement(cascade);
            }
            cb.LeaveElement(cascade);
        }
        cb.DisposeCascade(cascade);
    }
    cb.DisposeSheet(sheet);
    try rig.close();
}

const mathml_namespace: [*:0]const u8 = "http://www.w3.org/1998/Math/MathML";

test "MathML Core's properties (1.26): math-depth as it computes - auto-add, add(), an integer within -32768 to 32767 -, math-style and math-shift, inherited, and the hints MathML's attributes are sent as" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\.d11 { math-depth: 11 } .c { math-style: compact; math-shift: compact } .n { math-style: normal }
        \\.auto { math-depth: auto-add } .add { math-depth: add(-15) } .add2 { math-depth: ADD(+2) }
        \\.big { math-depth: 2147483648 } .low { math-depth: -9223372036854775808 } .more { math-depth: add(2147483647) }
        \\.calc { --v: 3; math-depth: calc(var(--v) / 2 + 10) } .addcalc { math-depth: add(calc(3 * 4 - 5)) } .neg { math-depth: calc(-2.5) }
        \\.bad { math-depth: 3.14; math-depth: auto; math-depth: add(3, 4); math-depth: add(1px); math-depth: 1 2; math-style: inline; math-shift: auto }
        \\.init { math-depth: initial; math-style: initial } .inh { math-depth: inherit } .var { --a: add(5); math-depth: var(--a) }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const Case = struct { class: [*:0]const u8, depth: i32, style: css.MathStyle = .normal, shift: css.MathShift = .normal };
    // Each a child of `.d11 .c` (11, compact) - or of the root where the
    // root is named.
    const cases = [_]Case{
        .{ .class = "x", .depth = 11, .style = .compact, .shift = .compact },
        .{ .class = "auto", .depth = 12, .style = .compact, .shift = .compact },
        .{ .class = "auto n", .depth = 12, .shift = .compact },
        .{ .class = "add", .depth = -4, .style = .compact, .shift = .compact },
        .{ .class = "add2", .depth = 13, .style = .compact, .shift = .compact },
        .{ .class = "big", .depth = 32767, .style = .compact, .shift = .compact },
        .{ .class = "low", .depth = -32768, .style = .compact, .shift = .compact },
        .{ .class = "more", .depth = 32767, .style = .compact, .shift = .compact },
        .{ .class = "calc", .depth = 12, .style = .compact, .shift = .compact },
        .{ .class = "addcalc", .depth = 18, .style = .compact, .shift = .compact },
        .{ .class = "neg", .depth = -2, .style = .compact, .shift = .compact },
        .{ .class = "bad", .depth = 11, .style = .compact, .shift = .compact },
        .{ .class = "init", .depth = 0, .shift = .compact },
        .{ .class = "inh", .depth = 11, .style = .compact, .shift = .compact },
        .{ .class = "var", .depth = 16, .style = .compact, .shift = .compact },
    };
    const top_classes = [_][*:0]const u8{ "d11", "c" };
    const top = css.Element{ .name = "math", .namespace = mathml_namespace, .classes = &top_classes, .class_count = 2, .flags = .{ .root = true, .not_html = true } };
    const top_style = cb.StyleElement(cascade, &top).?;
    try testing.expectEqual(@as(i32, 11), top_style.text.math_depth);
    try testing.expectEqual(css.MathStyle.compact, top_style.text.math_style);
    try testing.expectEqual(css.MathShift.compact, top_style.text.math_shift);
    for (cases) |case| {
        var words: [2][*:0]const u8 = undefined;
        var n: u32 = 0;
        var it = std.mem.tokenizeScalar(u8, std.mem.span(case.class), ' ');
        var room: [2][16:0]u8 = undefined;
        while (it.next()) |word| : (n += 1) {
            @memcpy(room[n][0..word.len], word);
            room[n][word.len] = 0;
            words[n] = @ptrCast(&room[n]);
        }
        const e = css.Element{ .name = "mi", .namespace = mathml_namespace, .classes = &words, .class_count = n, .flags = .{ .not_html = true } };
        const t = cb.StyleElement(cascade, &e).?.text;
        testing.expectEqual(case.depth, t.math_depth) catch |err| {
            std.debug.print("math-depth of .{s}\n", .{case.class});
            return err;
        };
        try testing.expectEqual(case.style, t.math_style);
        try testing.expectEqual(case.shift, t.math_shift);
        cb.LeaveElement(cascade);
    }
    cb.LeaveElement(cascade);

    // The hints html.library sends for scriptlevel, displaystyle and
    // mathsize: each read as its property's value.
    const hints = [_]css.Hint{
        hint("math-depth", "add(-1)"),
        hint("math-style", "normal"),
        hint("math-shift", "compact"),
        hint("font-size", "math"),
    };
    const block = cb.ParseHints(&hints, hints.len).?;
    const level_hints = [_]css.Hint{hint("math-depth", "3")};
    const level_block = cb.ParseHints(&level_hints, level_hints.len).?;
    const root = css.Element{ .name = "math", .namespace = mathml_namespace, .hints = level_block, .flags = .{ .root = true, .not_html = true } };
    const root_style = cb.StyleElement(cascade, &root).?;
    try testing.expectEqual(@as(i32, 3), root_style.text.math_depth);
    const hinted = css.Element{ .name = "mstyle", .namespace = mathml_namespace, .hints = block, .flags = .{ .not_html = true } };
    const style = cb.StyleElement(cascade, &hinted).?;
    try testing.expectEqual(@as(i32, 2), style.text.math_depth);
    try testing.expectEqual(css.MathStyle.normal, style.text.math_style);
    try testing.expectEqual(css.MathShift.compact, style.text.math_shift);
    // 16 pixels a level up: 16 / 0.71 with no font to say otherwise.
    try testing.expectApproxEqRel(@as(f32, 22.5352), style.font.size, 1e-5);
    try testing.expectEqual(@as(u8, 0), style.font.size_keyword);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    cb.DisposeDeclarations(block);
    cb.DisposeDeclarations(level_block);
    try rig.close();
}

/// A font hook for `font-size: math` (1.26): the MATH table's two
/// scales as it gives them - STIX Two Math's 70 and 55 per cent, or 0
/// for a font without the table -, an x a quarter of the size, and the
/// sizes it was asked for.
const MathMeasures = struct {
    script: f32,
    script_script: f32,
    asked: [8]f32 = @splat(0),
    count: usize = 0,

    fn measure(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        const m: *MathMeasures = @ptrCast(@alignCast(hook.data.?));
        if (font.size != size) return false;
        if (m.count < m.asked.len) m.asked[m.count] = size;
        m.count += 1;
        metrics.* = .{ .x_height = size / 4, .script_scale_down = m.script, .script_script_scale_down = m.script_script };
        return true;
    }
};

test "font-size: math (1.26): the parent's size scaled from its math-depth to the element's by the parent's font's MATH scales, asked of the hook, 0.71 a level where it cannot say; em, ex and percentages of the size as it computes" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\.p { font-size: 100px } .m { font-size: math; width: 1em; padding-left: 1ex } .half { font-size: 50% }
        \\.l-100 { math-depth: -100 } .l-3 { math-depth: -3 } .l-1 { math-depth: -1 } .l0 { math-depth: 0 } .l1 { math-depth: 1 }
        \\.l2 { math-depth: 2 } .l3 { math-depth: 3 } .l5 { math-depth: 5 } .r { font-size: math; math-depth: 2 }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    // From the parent's depth to the child's: the sizes Chrome 158
    // gives with STIX Two Math, and with a font without a MATH table.
    const Case = struct { from: [*:0]const u8, to: [*:0]const u8, stix: f32, plain: f32 };
    const cases = [_]Case{
        .{ .from = "l0", .to = "l1", .stix = 70, .plain = 71 },
        .{ .from = "l0", .to = "l2", .stix = 55, .plain = 50.41 },
        .{ .from = "l0", .to = "l3", .stix = 39.05, .plain = 35.7911 },
        .{ .from = "l1", .to = "l2", .stix = 78.5714, .plain = 71 },
        .{ .from = "l1", .to = "l3", .stix = 55.7857, .plain = 50.41 },
        .{ .from = "l2", .to = "l3", .stix = 71, .plain = 71 },
        .{ .from = "l-1", .to = "l1", .stix = 49.7, .plain = 50.41 },
        .{ .from = "l-3", .to = "l5", .stix = 7.04551, .plain = 6.45753 },
        .{ .from = "l3", .to = "l0", .stix = 256.082, .plain = 279.399 },
        .{ .from = "l2", .to = "l0", .stix = 181.818, .plain = 198.373 },
        .{ .from = "l1", .to = "l0", .stix = 142.857, .plain = 140.845 },
        .{ .from = "l2", .to = "l1", .stix = 127.273, .plain = 140.845 },
        .{ .from = "l0", .to = "l-1", .stix = 140.845, .plain = 140.845 },
        .{ .from = "l5", .to = "l-3", .stix = 1419.34, .plain = 1548.58 },
        .{ .from = "l0", .to = "l0", .stix = 100, .plain = 100 },
        // Never above 10000 pixels.
        .{ .from = "l0", .to = "l-100", .stix = 10000, .plain = 10000 },
    };
    const Hooked = enum { stix, zero, none };
    for ([_]Hooked{ .stix, .zero, .none }) |hooked| {
        var measures = MathMeasures{ .script = if (hooked == .stix) 0.70 else 0, .script_script = if (hooked == .stix) 0.55 else 0 };
        const hook = css.FontHook{ .function = MathMeasures.measure, .data = &measures };
        const with_hook = [_]utility.TagItem{
            .{ .tag = css.CSSA_FontHook, .data = @intFromPtr(&hook) },
            .{},
        };
        const cascade = cb.CreateCascadeTagList(if (hooked == .none) null else &with_hook).?;
        try testing.expect(cb.AddSheet(cascade, sheet));
        for (cases) |case| {
            const parent_classes = [_][*:0]const u8{ "p", case.from };
            const child_classes = [_][*:0]const u8{ "m", case.to };
            const half_classes = [_][*:0]const u8{"half"};
            const parent = css.Element{ .name = "math", .namespace = mathml_namespace, .classes = &parent_classes, .class_count = 2, .flags = .{ .root = true, .not_html = true } };
            const child = css.Element{ .name = "mi", .namespace = mathml_namespace, .classes = &child_classes, .class_count = 2, .flags = .{ .not_html = true } };
            const grandchild = css.Element{ .name = "mi", .namespace = mathml_namespace, .classes = &half_classes, .class_count = 1, .flags = .{ .not_html = true } };
            _ = cb.StyleElement(cascade, &parent).?;
            measures.count = 0;
            const style = cb.StyleElement(cascade, &child).?;
            const expected = if (hooked == .stix) case.stix else case.plain;
            testing.expectApproxEqRel(expected, style.font.size, 1e-5) catch |err| {
                std.debug.print("{s} from {s} to {s}\n", .{ @tagName(hooked), case.from, case.to });
                return err;
            };
            // The hook asked for the parent's font, at its 100 pixels,
            // before anything of the element's own.
            if (hooked != .none and !std.mem.eql(u8, std.mem.span(case.from), std.mem.span(case.to))) try testing.expectEqual(@as(f32, 100), measures.asked[0]);
            // An em the size as it computes, an ex of the element's font
            // at that size; a percentage of it in a child.
            try testing.expectApproxEqRel(expected, style.box.width.value.px, 1e-5);
            const ex = if (hooked == .none) expected / 2 else expected / 4;
            try testing.expectApproxEqRel(ex, style.edges.padding[3].px, 1e-5);
            try testing.expectEqual(@as(u8, 0), style.font.size_keyword);
            try testing.expect(style.font.size_absolute);
            const half = cb.StyleElement(cascade, &grandchild).?;
            try testing.expectApproxEqRel(expected / 2, half.font.size, 1e-5);
            cb.LeaveElement(cascade);
            cb.LeaveElement(cascade);
            cb.LeaveElement(cascade);
            cb.RestartCascade(cascade);
        }
        // At the root: `medium` scaled, the hook asked for the initial
        // font at `medium`.
        const r_classes = [_][*:0]const u8{"r"};
        const r = css.Element{ .name = "math", .namespace = mathml_namespace, .classes = &r_classes, .class_count = 1, .flags = .{ .root = true, .not_html = true } };
        measures.count = 0;
        const r_style = cb.StyleElement(cascade, &r).?;
        try testing.expectApproxEqRel(@as(f32, if (hooked == .stix) 8.8 else 8.0656), r_style.font.size, 1e-5);
        try testing.expect(!r_style.font.size_absolute);
        if (hooked != .none) try testing.expectEqual(@as(f32, 16), measures.asked[0]);
        cb.LeaveElement(cascade);
        cb.DisposeCascade(cascade);
    }
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "display: math (1.26): math and block math only on MathML's elements - inline and block on another's and on a pseudo-element -, a math box's children blocks" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\.i { display: math } .b { display: block math } .ib { display: math inline } .fl { float: left }
        \\.i::before { content: "m"; display: math } .b::after { content: "m"; display: block math }
        \\.flex { display: flex } .row { display: table-row } .contents { display: contents }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    const D = css.Display;
    const inline_math = D{ .inside = .math };
    const block_math = D{ .outside = .block, .inside = .math };
    const inline_flow = D{};
    const block_flow = D{ .outside = .block };
    const body = css.Element{ .name = "body", .flags = .{ .root = true } };
    _ = cb.StyleElement(cascade, &body).?;
    const Case = struct { name: [*:0]const u8, ns: ?[*:0]const u8, class: [*:0]const u8, display: D };
    const svg: [*:0]const u8 = "http://www.w3.org/2000/svg";
    const cases = [_]Case{
        .{ .name = "div", .ns = null, .class = "i", .display = inline_flow },
        .{ .name = "div", .ns = null, .class = "b", .display = block_flow },
        .{ .name = "span", .ns = null, .class = "ib", .display = inline_flow },
        .{ .name = "svg", .ns = svg, .class = "i", .display = inline_flow },
        .{ .name = "svg", .ns = svg, .class = "b", .display = block_flow },
        .{ .name = "div", .ns = null, .class = "i fl", .display = block_flow },
        .{ .name = "math", .ns = mathml_namespace, .class = "i", .display = inline_math },
        .{ .name = "math", .ns = mathml_namespace, .class = "b", .display = block_math },
        .{ .name = "math", .ns = mathml_namespace, .class = "ib", .display = inline_math },
        .{ .name = "math", .ns = mathml_namespace, .class = "i fl", .display = block_math },
    };
    for (cases) |case| {
        var words: [2][*:0]const u8 = undefined;
        var n: u32 = 0;
        var it = std.mem.tokenizeScalar(u8, std.mem.span(case.class), ' ');
        var room: [2][8:0]u8 = undefined;
        while (it.next()) |word| : (n += 1) {
            @memcpy(room[n][0..word.len], word);
            room[n][word.len] = 0;
            words[n] = @ptrCast(&room[n]);
        }
        const e = css.Element{ .name = case.name, .namespace = case.ns, .classes = &words, .class_count = n, .flags = .{ .not_html = case.ns != null } };
        const style = cb.StyleElement(cascade, &e).?;
        testing.expectEqual(case.display, style.box.display) catch |err| {
            std.debug.print("<{s} class=\"{s}\">\n", .{ case.name, case.class });
            return err;
        };
        cb.LeaveElement(cascade);
    }

    // Pseudo-elements are no MathML elements: `math` is `inline` there,
    // `block math` `block`; inside a math box a block, as its child.
    for ([_]?[*:0]const u8{ null, mathml_namespace }) |ns| {
        const i_classes = [_][*:0]const u8{"i"};
        const e = css.Element{ .name = if (ns == null) "div" else "math", .namespace = ns, .classes = &i_classes, .class_count = 1, .flags = .{ .not_html = ns != null } };
        _ = cb.StyleElement(cascade, &e).?;
        const before = cb.StylePseudo(cascade, css.CSSPE_BEFORE).?;
        try testing.expectEqual(if (ns == null) inline_flow else block_flow, before.box.display);
        cb.LeaveElement(cascade);
        const b_classes = [_][*:0]const u8{"b"};
        const f = css.Element{ .name = if (ns == null) "div" else "math", .namespace = ns, .classes = &b_classes, .class_count = 1, .flags = .{ .not_html = ns != null } };
        _ = cb.StyleElement(cascade, &f).?;
        try testing.expectEqual(block_flow, cb.StylePseudo(cascade, css.CSSPE_AFTER).?.box.display);
        cb.LeaveElement(cascade);
    }

    // A math box's children are blocks, past one of `display: contents`;
    // a table-row a block; a div of `display: math` is no math box.
    const i_classes = [_][*:0]const u8{"i"};
    const math = css.Element{ .name = "math", .namespace = mathml_namespace, .classes = &i_classes, .class_count = 1, .flags = .{ .not_html = true } };
    _ = cb.StyleElement(cascade, &math).?;
    const mrow = css.Element{ .name = "mrow", .namespace = mathml_namespace, .classes = &i_classes, .class_count = 1, .flags = .{ .not_html = true } };
    try testing.expectEqual(block_math, cb.StyleElement(cascade, &mrow).?.box.display);
    cb.LeaveElement(cascade);
    const row_classes = [_][*:0]const u8{"row"};
    const mtr = css.Element{ .name = "mtr", .namespace = mathml_namespace, .classes = &row_classes, .class_count = 1, .flags = .{ .not_html = true } };
    try testing.expectEqual(block_flow, cb.StyleElement(cascade, &mtr).?.box.display);
    cb.LeaveElement(cascade);
    const contents_classes = [_][*:0]const u8{"contents"};
    const contents = css.Element{ .name = "mrow", .namespace = mathml_namespace, .classes = &contents_classes, .class_count = 1, .flags = .{ .not_html = true } };
    try testing.expectEqual(css.DisplayBox.contents, cb.StyleElement(cascade, &contents).?.box.display.box);
    const span = css.Element{ .name = "span" };
    try testing.expectEqual(block_flow, cb.StyleElement(cascade, &span).?.box.display);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    const div = css.Element{ .name = "div", .classes = &i_classes, .class_count = 1 };
    _ = cb.StyleElement(cascade, &div).?;
    try testing.expectEqual(inline_flow, cb.StyleElement(cascade, &span).?.box.display);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    // In a flex box `math` is `block math`.
    const flex_classes = [_][*:0]const u8{"flex"};
    const flex = css.Element{ .name = "div", .classes = &flex_classes, .class_count = 1 };
    _ = cb.StyleElement(cascade, &flex).?;
    try testing.expectEqual(block_math, cb.StyleElement(cascade, &math).?.box.display);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    try rig.close();
}

test "math-depth and font-size: math mixed as Blink mixes them (1.26): an integer only between two keyframes that give one, a half up, else flipped; no transition but a discrete one; math-style and math-shift flipped" {
    const rig = try Rig.open();
    const cb = rig.cb;
    const text =
        \\@keyframes up { from { math-depth: 0 } to { math-depth: 10 } }
        \\@keyframes across { from { math-depth: -5 } to { math-depth: 5 } }
        \\@keyframes adds { from { math-depth: add(1) } to { math-depth: add(5) } }
        \\@keyframes beneath { to { math-depth: 10 } }
        \\@keyframes styles { from { math-style: normal; math-shift: normal } to { math-style: compact; math-shift: compact } }
        \\@keyframes size { from { font-size: 10px } to { font-size: math } }
        \\@keyframes both { from { font-size: math; math-depth: 0 } to { font-size: math; math-depth: 2 } }
        \\@keyframes z { from { z-index: -5 } to { z-index: 5 } }
        \\@keyframes added { from { math-depth: 0 } to { math-depth: 10 } }
        \\.up { animation: up 1s linear both } .across { animation: across 1s linear both } .adds { animation: adds 1s linear both }
        \\.beneath { animation: beneath 1s linear both } .styles { animation: styles 1s linear both } .size { animation: size 1s linear both; font-size: 100px }
        \\.both { animation: both 1s linear both; font-size: 100px } .z { animation: z 1s linear both; position: relative }
        \\.added { animation: added 1s linear both; animation-composition: add; math-depth: 3 }
    ;
    const sheet = cb.ParseSheetTagList(text, text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));

    // The times Chrome 158 was asked at: 0.1, 0.25, 0.49, 0.51, 0.75.
    const times = [_]f64{ 0.1, 0.25, 0.49, 0.51, 0.75 };
    const Row = struct { class: [*:0]const u8, depths: [5]i32 };
    const rows = [_]Row{
        .{ .class = "up", .depths = .{ 1, 3, 5, 5, 8 } },
        .{ .class = "across", .depths = .{ -4, -2, 0, 0, 3 } },
        // add() flips, a keyframe that gives none flips, the value
        // beneath is not added to.
        .{ .class = "adds", .depths = .{ 1, 1, 1, 5, 5 } },
        .{ .class = "beneath", .depths = .{ 0, 0, 0, 10, 10 } },
        .{ .class = "added", .depths = .{ 1, 3, 5, 5, 8 } },
    };
    for (rows) |row| for (times, row.depths) |time, depth| {
        const s = try styleAt(cb, cascade, row.class, time);
        testing.expectEqual(depth, s.text.math_depth) catch |err| {
            std.debug.print(".{s} at {d}\n", .{ row.class, time });
            return err;
        };
    };
    for (times, [_]i32{ -4, -2, 0, 0, 3 }) |time, z| try testing.expectEqual(z, (try styleAt(cb, cascade, "z", time)).layout.z_index);
    for (times, [_]bool{ false, false, false, true, true }) |time, late| {
        const t = (try styleAt(cb, cascade, "styles", time)).text;
        try testing.expectEqual(if (late) css.MathStyle.compact else .normal, t.math_style);
        try testing.expectEqual(if (late) css.MathShift.compact else .normal, t.math_shift);
    }
    // `font-size: math` in a keyframe flips; shown, it is worked out for
    // the depth mixed (the root's parent size is `medium`, 16).
    for (times, [_]f32{ 10, 10, 10, 16, 16 }) |time, size| try testing.expectApproxEqRel(size, (try styleAt(cb, cascade, "size", time)).font.size, 1e-5);
    for (times, [_]f32{ 16, 11.36, 11.36, 11.36, 8.0656 }) |time, size| try testing.expectApproxEqRel(size, (try styleAt(cb, cascade, "both", time)).font.size, 1e-5);
    // The lent memory holds one cascade's stack at a time.
    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);

    // A transition of math-depth only where it may be discrete, and then
    // flipped half way.
    const tt =
        \\.t { transition: math-depth 1s linear; math-depth: 0 } .t.on { math-depth: 10 }
        \\.d { transition: math-depth 1s linear allow-discrete; math-depth: 0 } .d.on { math-depth: 10 }
    ;
    const t_sheet = cb.ParseSheetTagList(tt, tt.len, null).?;
    const t_cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(t_cascade, t_sheet));
    for ([_][*:0]const u8{ "t", "d" }) |class| {
        const off_classes = [_][*:0]const u8{class};
        const on_classes = [_][*:0]const u8{ class, "on" };
        var e = css.Element{ .name = "div", .classes = &off_classes, .class_count = 1, .flags = .{ .root = true } };
        const before = cb.StyleElement(t_cascade, &e).?;
        cb.LeaveElement(t_cascade);
        cb.RestartCascade(t_cascade);
        e.classes = &on_classes;
        e.class_count = 2;
        const after = cb.StyleElement(t_cascade, &e).?;
        cb.LeaveElement(t_cascade);
        _ = cb.StartTransitions(t_cascade, &e, before, after);
        const discrete = class[0] == 'd';
        try testing.expectEqual(discrete, e.transitions != null);
        for ([_]f64{ 0.25, 0.75 }, [_]i32{ 0, 10 }) |time, depth| {
            e.time = time;
            cb.RestartCascade(t_cascade);
            const s = cb.StyleElement(t_cascade, &e).?;
            cb.LeaveElement(t_cascade);
            try testing.expectEqual(if (discrete) depth else 10, s.text.math_depth);
        }
        cb.FreeTransitions(t_cascade, e.transitions);
        cb.RestartCascade(t_cascade);
    }
    cb.DisposeCascade(t_cascade);
    cb.DisposeSheet(t_sheet);
    try rig.close();
}

test "MathML's user-agent sheet (1.26): Blink's rules read and applied - display, math-style, math-depth and font-size: math down a fraction and a script, a table's parts, writing-mode !important -, and html.library's hints" {
    const rig = try Rig.open();
    const cb = rig.cb;
    // Blink's mathml.css, as Chrome 158 applies it, whole.
    const ua =
        \\@namespace url(http://www.w3.org/1998/Math/MathML);
        \\* { font-size: math; display: block math; writing-mode: horizontal-tb !important; }
        \\math { direction: ltr; text-indent: 0; letter-spacing: normal; line-height: normal; word-spacing: normal;
        \\       font-family: math; font-size: inherit; font-style: normal; font-weight: normal;
        \\       display: inline math; math-shift: normal; math-style: compact; math-depth: 0; }
        \\math[display="block" i] { display: block math; math-style: normal; }
        \\math[display="inline" i] { display: inline math; math-style: compact; }
        \\semantics > :not(:first-child) { display: none; }
        \\maction > :not(:first-child) { display: none; }
        \\merror { border: 1px solid red; background-color: lightYellow; }
        \\mphantom { visibility: hidden; }
        \\mi { text-transform: math-auto; }
        \\mtable { display: inline-table; math-style: compact; }
        \\mtr { display: table-row; }
        \\mtd { display: table-cell; text-align: -webkit-center; padding: 0.5ex 0.4em; }
        \\mfrac { padding-inline-start: 1px; padding-inline-end: 1px; }
        \\mfrac > * { math-depth: auto-add; math-style: compact; }
        \\mfrac > :nth-child(2) { math-shift: compact; }
        \\mroot > :not(:first-child) { math-depth: add(2); math-style: compact; }
        \\mroot, msqrt { math-shift: compact; }
        \\msub > :not(:first-child), msup > :not(:first-child), msubsup > :not(:first-child),
        \\mmultiscripts > :not(:first-child), munder > :not(:first-child), mover > :not(:first-child),
        \\munderover > :not(:first-child) { math-depth: add(1); math-style: compact; }
        \\munder[accentunder="true" i] > :nth-child(2), mover[accent="true" i] > :nth-child(2),
        \\munderover[accentunder="true" i] > :nth-child(2), munderover[accent="true" i] > :nth-child(3) { font-size: inherit; }
        \\msub > :nth-child(2), msubsup > :nth-child(2), mmultiscripts > :nth-child(even),
        \\mmultiscripts > mprescripts ~ :nth-child(odd), mover[accent="true" i] > :first-child,
        \\munderover[accent="true" i] > :first-child { math-shift: compact; }
        \\mmultiscripts > mprescripts ~ :nth-child(even) { math-shift: inherit; }
    ;
    const ua_tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Origin, .data = @intFromEnum(css.Origin.user_agent) },
        .{},
    };
    const sheet = cb.ParseSheetTagList(ua, ua.len, &ua_tags).?;
    const page = "mi { writing-mode: vertical-rl }";
    const page_sheet = cb.ParseSheetTagList(page, page.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    try testing.expect(cb.AddSheet(cascade, page_sheet));

    const ns = mathml_namespace;
    const block_display_math = css.Display{ .outside = .block, .inside = .math };
    const body = css.Element{ .name = "body", .flags = .{ .root = true } };
    _ = cb.StyleElement(cascade, &body).?;
    const display_attribute = [_]css.Attribute{.{ .name = "display", .value = "BLOCK" }};
    for ([_]bool{ false, true }) |block| {
        const math = css.Element{ .name = "math", .namespace = ns, .attributes = &display_attribute, .attribute_count = if (block) 1 else 0, .flags = .{ .not_html = true } };
        const m = cb.StyleElement(cascade, &math).?;
        try testing.expectEqual(css.Display{ .outside = if (block) .block else .@"inline", .inside = .math }, m.box.display);
        try testing.expectEqual(if (block) css.MathStyle.normal else .compact, m.text.math_style);
        try testing.expectEqual(css.Generic.math, m.font.families[0].generic);
        try testing.expectEqual(@as(f32, 16), m.font.size);
        // A fraction's parts: one level down in an inline formula, none
        // in a display one; the denominator's superscripts lower.
        const mfrac = css.Element{ .name = "mfrac", .namespace = ns, .flags = .{ .not_html = true }, .count = 2 };
        const f = cb.StyleElement(cascade, &mfrac).?;
        try testing.expectEqual(css.Display{ .outside = .block, .inside = .math }, f.box.display);
        const num = css.Element{ .name = "mi", .namespace = ns, .flags = .{ .not_html = true }, .index = 1, .count = 2 };
        const n = cb.StyleElement(cascade, &num).?;
        try testing.expectEqual(@as(i32, if (block) 0 else 1), n.text.math_depth);
        try testing.expectApproxEqRel(@as(f32, if (block) 16 else 11.36), n.font.size, 1e-5);
        try testing.expectEqual(css.TextTransformKind.math_auto, n.text.text_transform.kind);
        // The user agent's `!important` over the page's rule.
        try testing.expectEqual(css.WritingMode.horizontal_tb, n.text.writing_mode);
        try testing.expectEqual(css.MathShift.normal, n.text.math_shift);
        cb.LeaveElement(cascade);
        const den = css.Element{ .name = "mn", .namespace = ns, .flags = .{ .not_html = true }, .index = 2, .count = 2 };
        const d = cb.StyleElement(cascade, &den).?;
        try testing.expectEqual(css.MathShift.compact, d.text.math_shift);
        try testing.expectEqual(css.MathStyle.compact, d.text.math_style);
        // A script in the denominator: a level further down.
        const msup = css.Element{ .name = "msup", .namespace = ns, .flags = .{ .not_html = true }, .count = 2 };
        _ = cb.StyleElement(cascade, &msup).?;
        const base = css.Element{ .name = "mi", .namespace = ns, .flags = .{ .not_html = true }, .index = 1, .count = 2 };
        try testing.expectEqual(@as(i32, if (block) 0 else 1), cb.StyleElement(cascade, &base).?.text.math_depth);
        cb.LeaveElement(cascade);
        const script = css.Element{ .name = "mn", .namespace = ns, .flags = .{ .not_html = true }, .index = 2, .count = 2 };
        const s = cb.StyleElement(cascade, &script).?;
        try testing.expectEqual(@as(i32, if (block) 1 else 2), s.text.math_depth);
        try testing.expectApproxEqRel(@as(f32, if (block) 11.36 else 8.0656), s.font.size, 1e-5);
        cb.LeaveElement(cascade);
        cb.LeaveElement(cascade);
        cb.LeaveElement(cascade);
        cb.LeaveElement(cascade);
        cb.LeaveElement(cascade);
    }

    // A table: `inline-table` a table in a math box, its row and cell as
    // they are, the cell's `-webkit-center` kept (it moves its row).
    const math = css.Element{ .name = "math", .namespace = ns, .flags = .{ .not_html = true } };
    _ = cb.StyleElement(cascade, &math).?;
    const mtable = css.Element{ .name = "mtable", .namespace = ns, .flags = .{ .not_html = true } };
    try testing.expectEqual(css.Display{ .outside = .block, .inside = .table }, cb.StyleElement(cascade, &mtable).?.box.display);
    const mtr = css.Element{ .name = "mtr", .namespace = ns, .flags = .{ .not_html = true } };
    try testing.expectEqual(css.DisplayInternal.table_row, cb.StyleElement(cascade, &mtr).?.box.display.internal);
    const mtd = css.Element{ .name = "mtd", .namespace = ns, .flags = .{ .not_html = true } };
    const cell = cb.StyleElement(cascade, &mtd).?;
    try testing.expectEqual(css.DisplayInternal.table_cell, cell.box.display.internal);
    try testing.expectEqual(css.TextAlign.webkit_center, cell.text.text_align);
    try testing.expectApproxEqRel(@as(f32, 6.4), cell.edges.padding[1].px, 1e-5);
    try testing.expectApproxEqRel(@as(f32, 4), cell.edges.padding[0].px, 1e-5);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    // The rest of the sheet, as Chrome 158 computes it: what it hides,
    // frames and pads; a root's index two levels down, an accent's
    // size kept; the shifts of the scripts after a base and before it.
    const Ml = struct {
        fn of(name: [*:0]const u8, index: u32, count: u32) css.Element {
            return .{ .name = name, .namespace = mathml_namespace, .flags = .{ .not_html = true }, .index = index, .count = count };
        }
    };
    const semantics = Ml.of("semantics", 2, 9);
    _ = cb.StyleElement(cascade, &semantics).?;
    try testing.expectEqual(block_display_math, cb.StyleElement(cascade, &Ml.of("mi", 1, 2)).?.box.display);
    cb.LeaveElement(cascade);
    try testing.expectEqual(css.DisplayBox.none, cb.StyleElement(cascade, &Ml.of("annotation", 2, 2)).?.box.display.box);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    const merror = cb.StyleElement(cascade, &Ml.of("merror", 3, 9)).?;
    try testing.expectEqual(@as(f32, 1), merror.edges.border_width[0]);
    try testing.expectEqual(css.BorderStyle.solid, merror.edges.border_style[3]);
    try testing.expectEqual(@as(u32, 0xFFFF0000), merror.edges.border_color[2].argb);
    try testing.expectEqual(@as(u32, 0xFFFFFFE0), merror.background.color.argb);
    cb.LeaveElement(cascade);
    try testing.expectEqual(css.Visibility.hidden, cb.StyleElement(cascade, &Ml.of("mphantom", 4, 9)).?.text.visibility);
    cb.LeaveElement(cascade);
    const frame = cb.StyleElement(cascade, &Ml.of("mfrac", 5, 9)).?;
    try testing.expectEqual(@as(f32, 1), frame.edges.padding[1].px);
    try testing.expectEqual(@as(f32, 1), frame.edges.padding[3].px);
    cb.LeaveElement(cascade);
    _ = cb.StyleElement(cascade, &Ml.of("mroot", 6, 9)).?;
    const radicand = cb.StyleElement(cascade, &Ml.of("mi", 1, 2)).?;
    try testing.expectEqual(css.MathShift.compact, radicand.text.math_shift);
    try testing.expectEqual(@as(i32, 0), radicand.text.math_depth);
    cb.LeaveElement(cascade);
    const index = cb.StyleElement(cascade, &Ml.of("mn", 2, 2)).?;
    try testing.expectEqual(@as(i32, 2), index.text.math_depth);
    try testing.expectApproxEqRel(@as(f32, 8.0656), index.font.size, 1e-5);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    const accent_attribute = [_]css.Attribute{.{ .name = "accent", .value = "TRUE" }};
    var mover = Ml.of("mover", 7, 9);
    mover.attributes = &accent_attribute;
    mover.attribute_count = 1;
    _ = cb.StyleElement(cascade, &mover).?;
    try testing.expectEqual(css.MathShift.compact, cb.StyleElement(cascade, &Ml.of("mi", 1, 2)).?.text.math_shift);
    cb.LeaveElement(cascade);
    const accent = cb.StyleElement(cascade, &Ml.of("mo", 2, 2)).?;
    try testing.expectEqual(@as(i32, 1), accent.text.math_depth);
    try testing.expectEqual(@as(f32, 16), accent.font.size);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    // <mmultiscripts> base, sub, sup, <mprescripts>, sub, sup.
    _ = cb.StyleElement(cascade, &Ml.of("mmultiscripts", 8, 9)).?;
    const names = [_][*:0]const u8{ "mi", "mn", "mn", "mprescripts", "mn", "none" };
    const shifts = [_]css.MathShift{ .normal, .compact, .normal, .compact, .compact, .normal };
    for (names, shifts, 1..) |name, shift, at| {
        const script = cb.StyleElement(cascade, &Ml.of(name, @intCast(at), 6)).?;
        testing.expectEqual(shift, script.text.math_shift) catch |err| {
            std.debug.print("mmultiscripts' child {d}\n", .{at});
            return err;
        };
        try testing.expectEqual(@as(i32, if (at == 1) 0 else 1), script.text.math_depth);
        try testing.expectApproxEqRel(@as(f32, if (at == 1) 16 else 11.36), script.font.size, 1e-5);
        cb.LeaveElement(cascade);
    }
    cb.LeaveElement(cascade);

    // The hints html.library sends for MathML's attributes, `calc()`
    // among them.
    const hints = [_]css.Hint{
        hint("math-depth", "add(+2)"),     hint("math-style", "normal"), hint("direction", "rtl"),
        hint("font-size", "200%"),         hint("color", "red"),         hint("background-color", "#00f"),
        hint("text-transform", "none"),    hint("width", "2em"),         hint("height", "calc(10px + 1em)"),
    };
    const block = cb.ParseHints(&hints, hints.len).?;
    const mstyle = css.Element{ .name = "mstyle", .namespace = ns, .hints = block, .flags = .{ .not_html = true } };
    const h = cb.StyleElement(cascade, &mstyle).?;
    try testing.expectEqual(@as(i32, 2), h.text.math_depth);
    try testing.expectEqual(css.MathStyle.normal, h.text.math_style);
    try testing.expectEqual(css.Direction.rtl, h.text.direction);
    try testing.expectEqual(@as(f32, 32), h.font.size);
    try testing.expectEqual(@as(u32, 0xFFFF0000), h.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), h.background.color.argb);
    try testing.expectEqual(@as(f32, 64), h.box.width.value.px);
    try testing.expectEqual(@as(f32, 42), h.box.height.value.px);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(sheet);
    cb.DisposeSheet(page_sheet);
    cb.DisposeDeclarations(block);
    try rig.close();
}
