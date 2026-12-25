// SPDX-License-Identifier: MIT
//! How a block's inline content becomes a paragraph (moved out of
//! line.zig): its boxes collected in order, their text put down with its
//! spaces collapsed, transformed and trimmed; the units the text is cut
//! into, tabs, and the pen that measures them.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const utf8 = @import("sdk").utility.utf8;
const memory_mod = @import("../../memory.zig");
const List = memory_mod.List;
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const flow = @import("../flow.zig");
const table_mod = @import("../table.zig");
const transform = @import("../transform.zig");
const ruby = @import("../ruby.zig");
const trim = @import("../trim.zig");
const emphasis = @import("../emphasis.zig");
const letter_mod = @import("../letter.zig");
const tree = @import("../../tree.zig");
const Box = box_mod.Box;
const Face = box_mod.Face;
const Item = box_mod.Item;
const Error = flow.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;
const line_mod = @import("../line.zig");
const none = line_mod.none;
const Later = line_mod.Later;
const Vertical = line_mod.Vertical;
const Content = line_mod.Content;
const markerAbove = line_mod.markerAbove;
const line_shaping = @import("shaping.zig");
const hangStart = line_shaping.hangStart;
const spaceIn = line_shaping.spaceIn;
const ignoredIn = line_shaping.ignoredIn;
const ideographic = line_shaping.ideographic;
const capital_sigma = line_shaping.capital_sigma;
const mayPresent = line_shaping.mayPresent;
const selectorFor = line_shaping.selectorFor;
const onlyIgnorable = line_shaping.onlyIgnorable;
const emSides = line_shaping.emSides;
const placesAll = line_shaping.placesAll;
const fieldBaseline = line_shaping.fieldBaseline;
const lineHeight = line_shaping.lineHeight;
const verticalOf = line_shaping.verticalOf;
const orientationIn = line_shaping.orientationIn;
const combinedIn = line_shaping.combinedIn;
const verticalAbout = line_shaping.verticalAbout;
const verticalLed = line_shaping.verticalLed;
const placeVertically = line_shaping.placeVertically;
const line_breaking = @import("breaking.zig");
const spacingOf = line_breaking.spacingOf;
const RubyMeasure = line_breaking.RubyMeasure;
const Points = line_breaking.Points;
const languageOf = line_breaking.languageOf;
const line_placing = @import("placing.zig");
const edgesOf = line_placing.edgesOf;

/// How a text in `style` stands in the block's columns; null where
/// its lines run across.
pub fn columnOf(c: *const Content, style: *const css.Style) ?seam.Orientation {
    if (!c.column) return null;
    return orientationIn(c.block.style.text.writing_mode, style);
}

/// Whether a text in `style` stands upright down a column - mixed or
/// upright -, which `text-spacing-trim` sorts and halves as Blink's
/// vertical flow does (`vhal`); turned sideways it is as across
/// (since 1.67).
pub fn standsDown(c: *const Content, style: *const css.Style) bool {
    const o = c.columnOf(style) orelse return false;
    return o.central();
}

/// A box's ascent and descent with its leading (`verticalOf`): in a
/// block of columns, its font's line split about the line its text
/// stands on as its orientation splits it - the central baseline for
/// mixed and upright text (`seam.Orientation.sides`). Its emphasis
/// marks' band beside its font's line in it (`node` its box's), as
/// a ruby's annotation is (since 1.33) - since 1.62 beside its
/// font's em box (`emSides`), as Blink grows a line for them.
pub fn verticalIn(c: *const Content, style: *const css.Style, face: *const Face, node: ?*const tree.Node) Vertical {
    var v = if (c.columnOf(style)) |o| blk: {
        const sides = o.sides(&face.metrics);
        break :blk verticalAbout(style, face, sides[0], sides[1]);
    } else if (c.menuLine(style)) verticalLed(face.metrics.ascent + face.metrics.descent, face.metrics.ascent, face.metrics.descent) else verticalOf(c.l, style, face);
    if (emphasis.markOf(c.l.unicode_base, style) != null) {
        const band = emphasis.room(style);
        const em = emSides(c.l.fonts, face, "", c.columnOf(style));
        if (emphasis.overSide(style, c.block.style.text.writing_mode, node)) {
            v.marks[0] = @max(0, em[0] + band - v.ascent);
            v.ascent += v.marks[0];
        } else {
            v.marks[1] = @max(0, em[1] + band - v.descent);
            v.descent += v.marks[1];
        }
    }
    return v;
}

/// How far the block's marker outside it reaches above its first
/// line's baseline (`markerAbove`); 0 without one, or in a column of
/// a vertical block.
pub fn markerReach(c: *const Content) Error!i32 {
    if (c.column or c.block.flags.ruby_annotation) return 0;
    return markerAbove(c.l, c.block);
}

/// How far the root inline box's `text-box-edge` is from the line's
/// baseline toward its over side and its under side (CSS Inline 3
/// §4.2, since 1.71), on the first line in its style there: `text`
/// the font's ascent and descent - about the middle line in a column
/// set upright -, `cap` and `ex` the heights of a capital and of an x
/// on the nearest 64th, as Blink takes them, `alphabetic` the baseline
/// itself - in a column too, where they stand as across (`edgesOf`).
pub fn textEdges(c: *const Content, first: bool) Error![2]i32 {
    // At the scale `text-fit` put the content in at (since 1.73).
    const style = c.fitStyle(if (first) (c.block.line orelse c.block.style) else c.block.style);
    const root = if (first) c.root_first else c.root;
    const edge = style.text.text_box_edge;
    if (!c.column and (edge.auto or edge.over == .text)) return edgesOf(edge, null, root.font_ascent, root.font_descent, false);
    return edgesOf(edge, &(try c.l.face(style.font)).metrics, root.font_ascent, root.font_descent, c.column);
}

/// The first line's content in: from here on the boxes' own styles,
/// the inline boxes open here measured again in theirs, each against
/// the one it is in.
pub fn endFirst(c: *Content) Error!void {
    c.first = false;
    c.switched_item = @intCast(c.items.len);
    c.root_first = c.root;
    const block_style = c.styleOf(c.block);
    c.block_face = try c.l.face(block_style.font);
    c.root = c.verticalIn(block_style, c.block_face, c.block.node);
    for (c.stack.items(), 0..) |k, depth| {
        const b = c.items.items()[k].box;
        const own = c.styleOf(b);
        const face = try c.l.face(own.font);
        const parent: Vertical = if (depth == 0) c.root else c.later.items()[depth - 1].v;
        const parent_face = if (depth == 0) c.block_face else c.later.items()[depth - 1].face;
        var v = c.verticalIn(own, face, b.node);
        v.parent = if (depth == 0) none else c.stack.items()[depth - 1];
        if (b.flags.ruby_column) {
            v.shift = parent.shift;
        } else placeVertically(c.l, &v, own, &parent, parent_face);
        try c.later.append(c.l.memory, .{ .item = k, .v = v, .face = face });
    }
}

/// An inline box open where the first line's content ended, past
/// that line: null for any other item.
pub fn laterOf(c: *const Content, item: u32) ?*const Later {
    for (c.later.items()) |*x| {
        if (x.item == item) return x;
    }
    return null;
}

/// How item `index` sits on a line, the first or a later one.
pub fn verticalAt(c: *const Content, index: u32, first: bool) Vertical {
    if (index == none) return if (first) c.root_first else c.root;
    if (!first) {
        if (c.laterOf(index)) |x| return x.v;
    }
    return c.vertical.items()[index];
}

/// Whether item `index` is in the inline box `box` (an `open` item's
/// index; every item is in `none`, the block's own).
pub fn within(c: *const Content, index: u32, box: u32, first: bool) bool {
    var up = c.verticalAt(index, first).parent;
    var depth: usize = 0;
    while (depth < 256) : (depth += 1) {
        if (up == box) return true;
        if (up == none) return false;
        up = c.verticalAt(up, first).parent;
    }
    return false;
}

/// Whether what item `index`, in the inline box `box`, gives the line
/// is part of `box`'s height before `box` ends: not where a box at the
/// top or the bottom is between them - its height waits for the
/// nearest such box round it, or the line's (Blink's pending
/// descendants, `ApplyBaselineShift`) -, unless `box` is that or the
/// block's own (since 1.73).
pub fn unitesInto(c: *const Content, index: u32, box: u32, first: bool) bool {
    if (box == none or c.verticalAt(box, first).edge != .no) return true;
    var up = index;
    var depth: usize = 0;
    while (up != box and up != none and depth < 256) : (depth += 1) {
        const v = c.verticalAt(up, first);
        if (v.edge != .no) return false;
        up = v.parent;
    }
    return true;
}

/// Before an item is put in: the first line's content ends here
/// where it ended the first time.
pub fn reachSwitch(c: *Content) Error!void {
    if (c.first and c.items.len >= c.switch_item and c.text.len >= c.switch_at) try c.endFirst();
}

pub fn parentIndex(c: *const Content) u32 {
    return if (c.stack.len > 0) c.stack.items()[c.stack.len - 1] else none;
}

pub fn parentVertical(c: *const Content) *const Vertical {
    const p = c.parentIndex();
    if (p == none) return &c.root;
    if (c.laterOf(p)) |x| return &x.v;
    return &c.vertical.items()[p];
}

pub fn addItem(c: *Content, item: Item, v: Vertical) Error!u32 {
    const m = c.l.memory;
    try c.items.append(m, item);
    try c.vertical.append(m, v);
    try c.least.append(m, item.width);
    return @intCast(c.items.len - 1);
}

/// The inline content of `parent`, in order.
pub fn collect(c: *Content, parent: *Box) Error!void {
    var child = parent.first;
    while (child) |b| : (child = b.next) try c.collectOne(b);
}

pub fn collectOne(c: *Content, b: *Box) Error!void {
    if (b.out != .none) return c.addOut(b);
    switch (b.kind) {
        .text => try c.addText(b),
        .line_break => {
            try c.reachSwitch();
            var v = c.textVertical();
            v.parent = c.parentIndex();
            // In quirks mode its own line height where it gives the
            // line one (`Texted`): its box's font led as it says
            // (Blink's `EnsureTextMetrics` of its style; since 1.73).
            if (c.l.line_quirks) {
                const st = c.fitStyle(b.style);
                const face = try c.l.face(st.font);
                const own = verticalLed(lineHeight(st, face), v.font_ascent, v.font_descent);
                v.ascent = own.ascent;
                v.descent = own.descent;
            }
            const at: u32 = @intCast(c.text.len);
            _ = try c.addItem(.{ .kind = .line_break, .box = b, .style = b.style, .start = at, .end = at }, v);
            c.after_space = true;
            c.word_start = at;
            c.sigma = null;
        },
        .@"inline" => {
            try c.reachSwitch();
            flow.resolveEdges(c.l, b, c.inner.width);
            const st = c.styleOf(b);
            const face = try c.l.face(st.font);
            const v = try c.boxVertical(st, face, b.node, b.flags.ruby_column);
            const at: u32 = @intCast(c.text.len);
            // Its start side is its right where it reads from right
            // to left.
            const rtl = b.style.text.direction == .rtl;
            const start_side: usize = if (rtl) right else left;
            const end_side: usize = if (rtl) left else right;
            // An inside marker set as a symbol: set off as Blink sets
            // it (`ListMarker::InlineMarginsForInside`, since 1.71) -
            // a bullet a pixel back and an em before the text, a
            // disclosure triangle 0.4 of an em before it.
            if (c.symbol) |symbol| if (b == c.block.marker) {
                b.margin[start_side] = if (symbol == .bullet) -seam.unit else 0;
                b.margin[end_side] = if (symbol == .bullet) face.size else @divTrunc(face.size * 2, 5);
            };
            const start = b.margin[start_side] + b.border[start_side] + b.padding[start_side];
            const index = try c.addItem(.{ .kind = .open, .box = b, .style = st, .start = at, .end = at, .face = face, .width = start }, v);
            try c.stack.append(c.l.memory, index);
            try c.collect(b);
            _ = c.stack.pop();
            // It ends past the first line in its own style.
            try c.reachSwitch();
            const end_style = c.styleOf(b);
            const end_face = if (end_style == st) face else try c.l.face(end_style.font);
            const end_v = if (end_style == st) v else try c.boxVertical(end_style, end_face, b.node, b.flags.ruby_column);
            const end_at: u32 = @intCast(c.text.len);
            const end = b.margin[end_side] +| b.border[end_side] +| b.padding[end_side];
            _ = try c.addItem(.{ .kind = .close, .box = b, .style = end_style, .start = end_at, .end = end_at, .face = end_face, .width = end }, end_v);
        },
        // Ruby: an annotation (`ruby.zig`).
        .inline_block => if (b.flags.ruby_annotation) try c.addAnnotation(b) else {
            try c.reachSwitch();
            // An initial letter, its text's font sized the first
            // time (since 1.72).
            const initial = letter_mod.isLetter(c.l, b);
            if (initial) try letter_mod.size(c.l, b, c.block);
            const at: u32 = @intCast(c.text.len);
            try c.text.appendSlice(c.l.memory, "\u{FFFC}");
            c.sigma = null;
            var width: i32 = 0;
            var least: i32 = 0;
            var v = Vertical{ .parent = c.parentIndex() };
            if (c.sizing) {
                const s = try flow.contributionOf(c.l, b);
                width = s.max;
                least = s.min;
            } else {
                try flow.layoutAtomic(c.l, b, c.inner);
                width = b.margin[left] +| b.width +| b.margin[right];
                least = width;
                const outer = b.margin[top] +| b.height +| b.margin[bottom];
                // Its baseline: its last line's, else its bottom
                // margin edge - a flex or grid container's first (CSS
                // Flexbox 1's 8.5, CSS Grid 2's 10.8), whatever its
                // overflow, a table's its first row's (CSS 2's
                // 10.8.1), and a MathML box's its own (since 1.53).
                // The edge where it is a scroll container: `clip`
                // cuts off as `visible` places, as Blink has it
                // (`IsOverflowVisibleOrClip`, since 1.56).
                const field_baseline = fieldBaseline(b);
                // `baseline-source` (CSS Inline 3 §5.3, since 1.71):
                // `first` and `last` its first or last baseline,
                // whatever box it is, a scroll container too, as
                // Chrome 159 aligns it - a text field of lines its
                // first line's for `first`, its bottom margin edge
                // still for `last` -; none of a picture, another
                // field.
                const source: css.BaselineSource = if (c.l.baseline_source and !b.flags.replaced and (b.field == .none or (b.field == .textarea and b.style.layout.baseline_source == .first)) and b.math == .none) b.style.layout.baseline_source else .auto;
                // A scroll container's no lower than its bottom
                // margin edge, as Blink clamps it.
                const scrolls = b.field == .textarea or !placesAll(b.style.box.overflow_x) or !placesAll(b.style.box.overflow_y);
                const baseline: i32 = if (source == .first)
                    (if (b.first_baseline) |fb| (if (scrolls) @min(outer, b.margin[top] +| fb) else b.margin[top] +| fb) else outer)
                else if (source == .last)
                    (if (b.last_baseline) |lb| (if (scrolls) @min(outer, b.margin[top] +| lb) else b.margin[top] +| lb) else outer)
                else if (box_mod.holdsItems(b) or b.part == .wrapper or b.math != .none)
                    (if (b.first_baseline) |fb| b.margin[top] + fb else outer)
                else if (field_baseline != null)
                    b.margin[top] + field_baseline.?
                else if (table_mod.inlineBlockBaseline(b, b.last_baseline)) |lb| (if (placesAll(b.style.box.overflow_x) and placesAll(b.style.box.overflow_y) and !b.flags.replaced) b.margin[top] +| lb else outer) else outer;
                // One with none of its own, down a column whose
                // baseline is the central one: that line through its
                // middle, the larger half toward the over side, as
                // Blink makes one up (`BaselineMetrics`). A line of a
                // `vertical-lr` block is turned over once laid out
                // (`flipLine`): a baseline of its content is then as
                // far from its over side as it was from its
                // block-start side.
                const central = c.column and (c.columnOf(c.block.style) orelse seam.Orientation.sideways).central();
                v.ascent = if (baseline == outer and central)
                    outer - @divTrunc(outer, 2)
                else if (((b.field == .checkbox or b.field == .radio) and b.style.ui.appearance != .none) or (b.field == .range and !c.column))
                    // A checkbox's or a radio button's drawn as the
                    // system draws it, and a range's: its border
                    // box's under side, as Blink has them - across
                    // (since 1.35) and down a column read sideways
                    // (since 1.32).
                    (if (c.flipped) b.margin[bottom] else b.margin[top]) + b.height
                else if (c.flipped and baseline != outer) outer - baseline else baseline;
                v.descent = outer - v.ascent;
                v.font_ascent = v.ascent;
                v.font_descent = v.descent;
                const parent = c.parentVertical().*;
                placeVertically(c.l, &v, b.style, &parent, c.parentFace());
                // Ruby: an inter-character annotation beside its base.
                if (b.flags.ruby_inter and v.parent != none) v = ruby.interVertical(c.vertical.items(), v.parent, b, outer);
            }
            const index = try c.addItem(.{ .kind = .atomic, .box = b, .style = b.style, .start = at, .end = @intCast(c.text.len), .width = width }, v);
            c.least.items()[index] = least;
            // An initial letter is opaque to the white space about it:
            // a space after it at the block's start goes, as Blink
            // collapses it (`AppendOpaque`).
            if (!initial) c.after_space = false;
            if (initial and c.letter == none) c.letter = index;
        },
        .block => {},
    }
}

/// Ruby: an annotation of the column it ends (`ruby.zig`), an atomic
/// item laid out apart, over or under the column's base, that takes
/// no room along the line and no place in its text; its width kept
/// as its least, for `ruby.fit`.
pub fn addAnnotation(c: *Content, b: *Box) Error!void {
    try c.reachSwitch();
    c.ruby = true;
    const at: u32 = @intCast(c.text.len);
    var width: i32 = 0;
    var v = Vertical{ .parent = c.parentIndex() };
    // One of `visibility: collapse` takes no room at all.
    const collapsed = b.style.text.visibility == .collapse;
    if (c.sizing) {
        if (!collapsed) width = (try flow.contributionOf(c.l, b)).max;
    } else {
        try flow.layoutAtomic(c.l, b, c.inner);
        if (!collapsed) width = b.margin[left] + b.width + b.margin[right];
        const outer = if (collapsed) 0 else ruby.outerOf(b);
        if (v.parent != none) {
            const under = ruby.isUnder(b, c.first);
            v = ruby.vertical(c.items.items(), c.vertical.items(), v.parent, b, outer, under, c.baseEm(v.parent));
            // Flush with its level's in the ruby's other columns.
            ruby.alignLevel(c.items.items(), c.vertical.items(), &v, b, under);
            // The annotations of later levels in the bases it spans
            // out past it, its base's emphasis marks on its side too.
            ruby.stackOutside(c.items.items(), c.vertical.items(), v, b, under);
            ruby.growForMarks(c.l.unicode_base, c.items.items(), c.vertical.items(), v, under, c.block.style.text.writing_mode);
        }
    }
    const index = try c.addItem(.{ .kind = .atomic, .box = b, .style = b.style, .start = at, .end = at }, v);
    c.least.items()[index] = width;
}

/// A box out of the flow where it stands: an item that takes no
/// room. A float is laid out here, as wide as its content asks in
/// the block's room - for the least and greatest widths, its own
/// are kept: the least as the item's least, the greatest as its
/// width -; one positioned absolutely once its containing block is.
/// White space collapses across it.
pub fn addOut(c: *Content, b: *Box) Error!void {
    try c.reachSwitch();
    const at: u32 = @intCast(c.text.len);
    var width: i32 = 0;
    var least: i32 = 0;
    if (b.out.floats()) {
        c.has_floats = true;
        if (c.sizing) {
            const s = try flow.contributionOf(c.l, b);
            width = s.max;
            least = s.min;
        } else {
            try flow.layoutAtomic(c.l, b, c.inner);
        }
    }
    const index = try c.addItem(.{ .kind = .out, .box = b, .style = b.style, .start = at, .end = at, .width = width }, .{ .parent = c.parentIndex() });
    c.least.items()[index] = least;
}

/// An inline box's measures in `st`, placed against the box it is in
/// - a ruby column (`column`) on its baseline: the anonymous box
/// Blink puts in a ruby, whose `vertical-align` is the ruby's alone
/// (since 1.63).
pub fn boxVertical(c: *const Content, st: *const css.Style, face: *const Face, node: ?*const tree.Node, column: bool) Error!Vertical {
    const parent = c.parentVertical().*;
    var v = c.verticalIn(st, face, node);
    v.parent = c.parentIndex();
    if (column) {
        v.shift = parent.shift;
    } else placeVertically(c.l, &v, st, &parent, c.parentFace());
    return v;
}

/// The font of the inline box things are put in now: the block's
/// for its root inline box.
pub fn parentFace(c: *const Content) *const Face {
    const p = c.parentIndex();
    if (p == none) return c.block_face;
    if (c.laterOf(p)) |x| return x.face;
    return c.items.items()[p].face.?;
}

/// How text in the innermost open box sits: on that box's baseline.
pub fn textVertical(c: *const Content) Vertical {
    const p = c.parentVertical();
    return .{ .ascent = p.ascent, .descent = p.descent, .shift = p.shift, .font_ascent = p.font_ascent, .font_descent = p.font_descent };
}

/// The character `-webkit-text-security` masks a style's text with -
/// Blink's disc, white bullet or black square -; null for none, and
/// where css.library keeps no such property (`flow.Layout.text_security`).
fn secureMask(l: *const flow.Layout, st: *const css.Style) ?u32 {
    if (!l.text_security) return null;
    return switch (st.text.text_security) {
        .none => null,
        .disc => 0x2022,
        .circle => 0x25E6,
        .square => 0x25A0,
    };
}

/// Where the character as a reader counts it at `from` of `text` ends:
/// its code point and those that join it - combining marks, variation
/// selectors, an emoji's modifiers, a second regional indicator, what a
/// zero width joiner joins.
fn clusterEnd(text: []const u8, from: usize) usize {
    const first = utf8.read(text[from..]);
    var end = from + @max(1, first.length);
    var prev = first.char;
    var indicators: u32 = if (first.char >= 0x1F1E6 and first.char <= 0x1F1FF) 1 else 0;
    while (end < text.len) {
        const r = utf8.read(text[end..]);
        const c = r.char;
        const mark = (c >= 0x300 and c <= 0x36F) or (c >= 0x1AB0 and c <= 0x1AFF) or (c >= 0x1DC0 and c <= 0x1DFF) or
            (c >= 0x20D0 and c <= 0x20FF) or (c >= 0xFE00 and c <= 0xFE0F) or (c >= 0xFE20 and c <= 0xFE2F) or
            (c >= 0x1F3FB and c <= 0x1F3FF) or (c >= 0xE0100 and c <= 0xE01EF) or (c >= 0xE0020 and c <= 0xE007F) or c == 0x200D;
        const indicator = c >= 0x1F1E6 and c <= 0x1F1FF and indicators == 1;
        if (!mark and !indicator and prev != 0x200D) break;
        if (indicator) indicators += 1;
        end += @max(1, r.length);
        prev = c;
    }
    return end;
}

/// A run of text, its white space collapsed and its characters
/// transformed as its style says; a line feed kept is a forced break
/// between two runs. A text combined (`combinedIn`, since 1.34) is
/// one run: its white space that collapses goes at either end - in an
/// inline box, one space kept where nothing else is, the unit an em
/// long still, as Blink keeps it -, and a line feed or a tab kept is
/// a space in it.
pub fn addText(c: *Content, b: *Box) Error!void {
    const m = c.l.memory;
    var st = c.styleOf(b);
    var face = try c.l.face(st.font);
    const collapse = b.style.text.white_space_collapse;
    var t = st.text.text_transform;
    var transforming = transforms(t, b);
    var v = c.textVertical();
    v.parent = c.parentIndex();
    var start: u32 = @intCast(c.text.len);
    const combining = c.column and combinedIn(c.block.style.text.writing_mode, st);
    const trims = combining and (collapse == .collapse or collapse == .preserve_breaks);
    if (combining) c.combines = true;
    if (trims) c.after_space = true;
    var run = Run{ .source = b.text_from, .after_space = c.after_space };
    const text = b.text;
    c.settleSigma(text[b.text_from..]);
    // The letters `capitalize` puts in title case, in order.
    var capitals: List(u32) = .{};
    defer capitals.deinit(m);
    if (t.kind == .capitalize) try transform.capitals(m, c.l.unicode_base, c.text.items()[c.word_start..], text, &capitals);
    var next_capital: usize = 0;
    while (next_capital < capitals.len and capitals.items()[next_capital] < b.text_from) next_capital += 1;
    // The rules of case of its language (since 1.73).
    const tailoring = if (transforming) transform.tailoringOf(languageOf(c.l, b)) else .none;
    var title_i_end: usize = 0;
    var i: usize = b.text_from;
    while (i < text.len) {
        if (c.first and c.items.len == c.switch_item and c.text.len >= c.switch_at) {
            // The first line ends here: the rest in the box's own
            // style.
            try c.endRun(b, st, face, v, start, run);
            try c.endFirst();
            st = c.styleOf(b);
            face = try c.l.face(st.font);
            t = st.text.text_transform;
            transforming = transforms(t, b);
            v = c.textVertical();
            v.parent = c.parentIndex();
            start = @intCast(c.text.len);
            run = .{ .source = @intCast(i), .after_space = c.after_space };
            capitals.len = 0;
            next_capital = 0;
            if (t.kind == .capitalize) try transform.capitals(m, c.l.unicode_base, c.text.items()[c.word_start..], text, &capitals);
            while (next_capital < capitals.len and capitals.items()[next_capital] < i) next_capital += 1;
        }
        const ch = text[i];
        if (ignoredIn(collapse, ch)) {
            // Blink's control item that is not shaped: no room,
            // nothing drawn (since 1.62).
            i += 1;
            continue;
        }
        // Masked (`-webkit-text-security`, since 1.74): each character
        // as a reader counts it - its marks with it -, its spaces too,
        // one disc, circle or square, before white space is collapsed,
        // as Blink's `LayoutText::SecureText` masks it.
        // Its text transformed first, each character `text-transform`
        // makes masked: `ß` upper case two (Blink's
        // `TransformAndSecureOriginalText`).
        if (secureMask(c.l, st)) |mask| {
            const end = clusterEnd(text, i);
            const one = utf8.read(text[i..end]);
            var count: usize = 1;
            if (transforming) {
                const title = next_capital < capitals.len and capitals.items()[next_capital] == i;
                if (title) next_capital += 1;
                var chars: [3]u32 = undefined;
                const first = utf8.read(text[i..]);
                count = std.math.clamp(transform.applyIn(c.l.unicode_base, t, tailoring, text, i, first.char, title, false, false, &chars).chars.len, 1, 3);
            }
            const masks = [3]u32{ mask, mask, mask };
            c.after_space = false;
            try c.putChars(text[i..end], if (one.length == end - i) one.char else none, masks[0..count], i);
            i = end;
            continue;
        }
        if (!spaceIn(collapse, ch)) {
            const before_space = c.after_space;
            c.after_space = false;
            if (!transforming and !combining and trim.mayBegin(ch)) {
                if (try c.trimmedChar(b, st, face, v, &start, &run, i, before_space)) |length| {
                    i += length;
                    continue;
                }
            }
            const presents = mayPresent(st.font.variant_emoji, ch);
            if (!transforming and !presents) {
                try c.text.append(m, ch);
                i += 1;
                continue;
            }
            const read = utf8.read(text[i..]);
            const length = @max(1, read.length);
            const written: u32 = @intCast(c.text.len);
            if (transforming) {
                const title = next_capital < capitals.len and capitals.items()[next_capital] == i;
                if (title) next_capital += 1;
                const final = t.kind == .lowercase and read.char == capital_sigma and c.endsWord(text[i + length ..]);
                // Its word may go on in the next box's text.
                if (final and onlyIgnorable(c.l.unicode_base, text[i + length ..])) c.sigma = @intCast(c.text.len);
                if (tailoring == .none) {
                    try c.putTransformed(t, text[i..][0..length], read.char, title, final, i);
                } else {
                    var chars: [3]u32 = undefined;
                    const out = transform.applyIn(c.l.unicode_base, t, tailoring, text, i, read.char, title, final, i == title_i_end and i > 0, &chars);
                    if (title and (read.char == 'i' or read.char == 'I')) title_i_end = i + out.length;
                    if (out.length != length) {
                        // The marks after it went into it.
                        try c.putChars(text[i..][0..out.length], none, out.chars, i);
                        i += out.length;
                        continue;
                    }
                    try c.putChars(text[i..][0..length], read.char, out.chars, i);
                }
                // A fullwidth bracket or dot `full-width` made, set
                // apart as one written so is (since 1.70).
                if (!combining and !presents and try c.trimmedPut(b, st, face, v, &start, &run, i, length, written, before_space)) {
                    i += length;
                    continue;
                }
            } else try c.text.appendSlice(m, text[i..][0..length]);
            if (presents) try c.putSelector(st.font.variant_emoji, text, i, length, read.char, written);
            i += length;
            continue;
        }
        i += 1;
        switch (collapse) {
            .collapse => {
                if (c.after_space) continue;
                // A segment break beside a zero width space goes, its
                // spaces with it, as Blink's `ShouldRemoveNewline`
                // removes it (since 1.76).
                if (zeroSpaceBreak(c.text.items(), text, i - 1, collapse)) |end| {
                    i = end;
                    c.after_space = true;
                    continue;
                }
                try c.text.append(m, ' ');
                c.after_space = true;
            },
            .preserve_breaks => {
                if (ch == '\n' and combining) {
                    if (c.after_space) continue;
                    try c.putFeedSpace(i - 1);
                    c.after_space = true;
                    continue;
                }
                if (ch == '\n') {
                    // The spaces before a kept break go.
                    while (c.text.len > start and c.text.items()[c.text.len - 1] == ' ') c.text.len -= 1;
                    try c.endRun(b, st, face, v, start, run);
                    const at: u32 = @intCast(c.text.len);
                    _ = try c.addItem(.{ .kind = .line_break, .box = b, .style = st, .start = at, .end = at }, v);
                    start = at;
                    c.word_start = at;
                    c.after_space = true;
                    run = .{ .source = @intCast(i), .after_space = true };
                    continue;
                }
                if (c.after_space) continue;
                try c.text.append(m, ' ');
                c.after_space = true;
            },
            .preserve, .break_spaces => {
                if (combining) {
                    if (ch == '\n') try c.putFeedSpace(i - 1) else try c.putKept(t, ' ', i - 1);
                    c.after_space = false;
                    continue;
                }
                if (ch == '\n') {
                    try c.endRun(b, st, face, v, start, run);
                    const at: u32 = @intCast(c.text.len);
                    _ = try c.addItem(.{ .kind = .line_break, .box = b, .style = st, .start = at, .end = at }, v);
                    start = at;
                    c.word_start = at;
                    // A collapsible space after it is at a line's
                    // start: dropped, as after a `<br>` (since 1.73).
                    c.after_space = true;
                    run = .{ .source = @intCast(i), .after_space = false };
                    continue;
                }
                try c.putKept(t, ch, i - 1);
                c.after_space = false;
            },
            .preserve_spaces => {
                try c.putKept(t, ' ', i - 1);
                c.after_space = false;
            },
        }
    }
    if (trims) {
        while (c.text.len > start and c.text.items()[c.text.len - 1] == ' ') c.text.len -= 1;
        const in_inline = if (b.parent) |up| up.kind == .@"inline" else false;
        if (c.text.len == start and b.text_from < text.len and in_inline) try c.text.append(m, ' ');
    }
    // What follows a text combined collapses on its own.
    if (combining) c.after_space = false;
    try c.endRun(b, st, face, v, start, run);
}

/// Where the white space at `from` in `text` ends, if it holds a line
/// feed and a zero width space is just before it (the end of `before`,
/// the text laid out so far) or just after it: the segment break CSS
/// Text removes there; null otherwise.
fn zeroSpaceBreak(before: []const u8, text: []const u8, from: usize, collapse: css.WhiteSpaceCollapse) ?usize {
    const zwsp = "\u{200B}";
    var end = from;
    var feed = false;
    while (end < text.len and spaceIn(collapse, text[end])) : (end += 1) {
        if (text[end] == '\n') feed = true;
    }
    if (!feed) return null;
    if (std.mem.endsWith(u8, before, zwsp) or std.mem.startsWith(u8, text[end..], zwsp)) return end;
    return null;
}

/// A line feed kept in a text combined, at `source` in its box's
/// text: a space, an anchor holding where it came from (`Walk` ends a
/// run at a line feed).
pub fn putFeedSpace(c: *Content, source: usize) Error!void {
    const m = c.l.memory;
    const at: u32 = @intCast(c.text.len);
    try c.text.append(m, ' ');
    try c.anchors.append(m, .{ .source = @intCast(source), .source_end = @intCast(source + 1), .start = at, .end = at + 1 });
}

/// For the least width: a text unit `u` whose clusters may each end a
/// line (`overflow-wrap: anywhere`), after a run `run` wide that
/// nothing ends before it. The widest piece goes into `least`; the
/// answer is the run after it, its spaces.
pub fn leastOfClusters(c: *Content, u: Unit, run: i32, least: *i32) i32 {
    const l = c.l;
    const text = c.text.items();
    const item = c.items.items()[u.item];
    const spacing = spacingOf(l, item.style);
    var word_end = u.end;
    word_end = hangStart(text, item, u.start, word_end);
    var before = run;
    var at: usize = u.start;
    while (at < word_end) {
        const next = c.l.unicode_base.ClusterEnd(text.ptr, word_end, at);
        least.* = @max(least.*, before +| c.widthOf(item, @intCast(at), @intCast(next), spacing));
        before = 0;
        at = next;
    }
    return if (word_end == u.start) run +| u.hang else u.hang;
}

/// For the least width: a text unit `u`, unit `k`, its word broken
/// at `points` inside it with a hyphen (`hyphens: auto`), after a run
/// `run` wide that nothing ends before it. The widest piece, its
/// hyphen with it, goes into `least`; the answer is the run after the
/// last place, its spaces.
pub fn leastOfPoints(c: *Content, u: Unit, k: u32, points: *const Points, run: i32, least: *i32) i32 {
    const text = c.text.items();
    const item = c.items.items()[u.item];
    const spacing = spacingOf(c.l, item.style);
    const hyphen = c.lengthOf(item, hyphenOf(item.style), spacing, false);
    var before = run;
    var at = u.start;
    for (points.at[0..points.count], points.unit[0..points.count]) |place, unit| {
        if (unit != k) continue;
        least.* = @max(least.*, before +| c.widthOf(item, at, place, spacing) +| hyphen);
        before = 0;
        at = place;
    }
    var word_end = u.end;
    word_end = hangStart(text, item, at, word_end);
    return c.wordWidth(item, at, word_end, u.end, spacing) +| u.hang;
}

/// What a box's `text` begins with decides of a `ς` before it
/// (`sigma`): a letter goes on with its word, so it is a `σ` after
/// all; anything else but what a word's case reads past ends the
/// word. A text of nothing but that leaves it to the text after.
pub fn settleSigma(c: *Content, text: []const u8) void {
    const at = c.sigma orelse return;
    var i: usize = 0;
    while (i < text.len) {
        const char = utf8.next(text, &i);
        if (c.l.unicode_base.IsCaseIgnorable(char)) continue;
        c.sigma = null;
        if (!c.l.unicode_base.IsCased(char)) return;
        // `ς` and `σ`, U+03C2 and U+03C3, differ in their last byte.
        const bytes = c.text.items()[at..][0..2];
        if (bytes[0] == 0xCF and bytes[1] == 0x82) bytes[1] = 0x83;
        return;
    }
}

/// Whether `t` changes a character of `b`'s text: `math-auto` only
/// a text of one character it has an italic for (since 1.53).
pub fn transforms(t: css.TextTransform, b: *const Box) bool {
    return transform.active(t) or (t.kind == .math_auto and transform.mathAuto(b.text) != null);
}

/// Whether a capital sigma before `after` ends the word the block's
/// text has open (unicode.library's `IsFinalSigma`).
pub fn endsWord(c: *Content, after: []const u8) bool {
    const before = c.text.items()[c.word_start..];
    return c.l.unicode_base.IsFinalSigma(before.ptr, before.len, after.ptr, after.len);
}

/// A character of a box's text, `bytes` at `source` in it, written as
/// `t` transforms it - `title` and `final` as `transform.apply` takes
/// them; where that is not one character of its own length, an anchor
/// keeps where it went.
pub fn putTransformed(c: *Content, t: css.TextTransform, bytes: []const u8, char: u32, title: bool, final: bool, source: usize) Error!void {
    var chars: [3]u32 = undefined;
    const out = transform.apply(c.l.unicode_base, t, char, title, final, &chars);
    return c.putChars(bytes, char, out, source);
}

/// A character of a box's text, `bytes` at `source` in it, written as
/// `out`; where that is not one character of its own length, an
/// anchor keeps where it went.
pub fn putChars(c: *Content, bytes: []const u8, char: u32, out: []const u32, source: usize) Error!void {
    const m = c.l.memory;
    if (out.len == 1 and out[0] == char) return c.text.appendSlice(m, bytes);
    const start: u32 = @intCast(c.text.len);
    var encoded: [12]u8 = undefined;
    var length: usize = 0;
    for (out) |o| length += utf8.encode(o, encoded[length..][0..4]);
    try c.text.appendSlice(m, encoded[0..length]);
    if (out.len != 1 or length != bytes.len) {
        try c.anchors.append(m, .{ .source = @intCast(source), .source_end = @intCast(source + bytes.len), .start = start, .end = @intCast(c.text.len) });
    }
}

/// `font-variant-emoji` (css.library 1.30): behind an emoji the text
/// wrote as `char`, `length` bytes at `source` in `text` and from
/// `written` in the block's, the variation selector its value asks
/// for (`selectorFor`) - an anchor keeps where both came from.
/// Where `text-transform` made it another character, none.
pub fn putSelector(c: *Content, shown: css.VariantEmoji, text: []const u8, source: usize, length: usize, char: u32, written: u32) Error!void {
    const m = c.l.memory;
    if (!std.mem.eql(u8, c.text.items()[written..], text[source..][0..length])) return;
    const selector = selectorFor(c.l.unicode_base, shown, text, source, length, char) orelse return;
    var bytes: [4]u8 = undefined;
    try c.text.appendSlice(m, bytes[0..utf8.encode(selector, &bytes)]);
    try c.anchors.append(m, .{ .source = @intCast(source), .source_end = @intCast(source + length), .start = written, .end = @intCast(c.text.len) });
}

/// White space kept, the byte `ch` at `source`: a space in full width
/// where `t` asks for it, which only kept white space is written in.
pub fn putKept(c: *Content, t: css.TextTransform, ch: u8, source: usize) Error!void {
    if (t.full_width and ch == ' ') return c.putTransformed(t, " ", ' ', false, false, source);
    try c.text.append(c.l.memory, ch);
}

/// Where a run began in its box's text, and the collapsing then.
pub const Run = struct { source: u32, after_space: bool };

/// A fullwidth bracket or dot of `text-spacing-trim` (`trims`): its
/// text item, its class - `open`, `close` or `dot` -, its value, its
/// font group's face and the one of its `halt` forms, whether the
/// character beside it drops its half (`trimBeside`), and how wide
/// it is whole and halved (`unitsOf`).
pub const Trimmed = struct {
    item: u32,
    class: trim.Class,
    value: css.TextSpacingTrim,
    plain: *const Face,
    halted: *const Face,
    beside: bool = false,
    whole: i32 = 0,
    half: i32 = 0,
};

pub fn endRun(c: *Content, b: *Box, st: *const css.Style, face: *const Face, v: Vertical, start: u32, run: Run) Error!void {
    const end: u32 = @intCast(c.text.len);
    if (end == start) return;
    _ = try c.addItem(.{ .kind = .text, .box = b, .style = st, .start = start, .end = end, .face = face, .source = run.source, .after_space = run.after_space }, v);
}

/// `text-spacing-trim` (`trim.zig`, since 1.66): the character at
/// byte `i` of `b`'s text put in as a text item of its own where it
/// is a fullwidth bracket or dot that its font draws half as wide in
/// its `halt` form and `st`'s value may drop its half - the run
/// before it ended (`start`, `run`), the next begun after it; how
/// many bytes it took, else null. Down a column, since 1.67, one
/// standing upright in its `vhal` form, sorted by its glyphs set for
/// the column (`standsDown`), as Blink's vertical flow has it.
pub fn trimmedChar(c: *Content, b: *Box, st: *const css.Style, face: *const Face, v: Vertical, start: *u32, run: *Run, i: usize, before_space: bool) Error!?usize {
    const value = trim.valueOf(st);
    if (value == .space_all) return null;
    const read = utf8.read(b.text[i..]);
    if (read.broken or trim.candidateIndex(read.char) == null) return null;
    const down = c.standsDown(st);
    if (!try c.l.trimmable(st.font, read.char, c.columnOf(st))) return null;
    const class = (try c.l.hanKerning(st.font, down)).classOf(read.char);
    if (class != .open and class != .close and class != .dot) return null;
    const halted = try c.l.variant(st.font, if (down) .vertical_halt else .halt);
    const m = c.l.memory;
    try c.endRun(b, st, face, v, start.*, run.*);
    const at: u32 = @intCast(c.text.len);
    try c.text.appendSlice(m, b.text[i..][0..read.length]);
    const k = try c.addItem(.{ .kind = .text, .box = b, .style = st, .start = at, .end = @intCast(c.text.len), .face = face, .source = @intCast(i), .after_space = before_space }, v);
    try c.trims.append(m, .{ .item = k, .class = class, .value = value, .plain = face, .halted = halted });
    start.* = @intCast(c.text.len);
    run.* = .{ .source = @intCast(i + read.length), .after_space = false };
    return read.length;
}

/// `trimmedChar` for a character text-transform put at `written`
/// in the text, from the `length` bytes at `i` of `b`'s text: the
/// one `full-width` makes of a `(` or a `.` set apart as a fullwidth
/// bracket or dot written so is, as Blink trims the text it shapes,
/// transformed (since 1.70; 1.66 to 1.69 dropped no half of a
/// transformed text's). False, the text as it was, for any other.
pub fn trimmedPut(c: *Content, b: *Box, st: *const css.Style, face: *const Face, v: Vertical, start: *u32, run: *Run, i: usize, length: usize, written: usize, before_space: bool) Error!bool {
    const put = c.text.items()[written..];
    const read = utf8.read(put);
    if (read.broken or read.length != put.len or trim.candidateIndex(read.char) == null) return false;
    const value = trim.valueOf(st);
    if (value == .space_all) return false;
    const down = c.standsDown(st);
    if (!try c.l.trimmable(st.font, read.char, c.columnOf(st))) return false;
    const class = (try c.l.hanKerning(st.font, down)).classOf(read.char);
    if (class != .open and class != .close and class != .dot) return false;
    const halted = try c.l.variant(st.font, if (down) .vertical_halt else .halt);
    const m = c.l.memory;
    var bytes: [4]u8 = undefined;
    @memcpy(bytes[0..put.len], put);
    const n = put.len;
    c.text.len = @intCast(written);
    try c.endRun(b, st, face, v, start.*, run.*);
    const at: u32 = @intCast(c.text.len);
    try c.text.appendSlice(m, bytes[0..n]);
    const k = try c.addItem(.{ .kind = .text, .box = b, .style = st, .start = at, .end = @intCast(c.text.len), .face = face, .source = @intCast(i), .after_space = before_space }, v);
    try c.trims.append(m, .{ .item = k, .class = class, .value = value, .plain = face, .halted = halted });
    start.* = @intCast(c.text.len);
    run.* = .{ .source = @intCast(i + length), .after_space = false };
    return true;
}

/// The class (`trim.Class`) of the character beside text item `k`:
/// before its first, or after its last - in the text items beside
/// it across the edges of inline boxes; none at a forced break, an
/// inline block, a box out of the flow, the block's start or end.
pub fn classBeside(c: *Content, k: u32, side: enum { before, after }) Error!trim.Class {
    const text = c.text.items();
    var j = k;
    while (true) {
        if (side == .before) {
            if (j == 0) return .other;
            j -= 1;
        } else {
            j += 1;
            if (j >= c.items.len) return .other;
        }
        const it = c.items.items()[j];
        switch (it.kind) {
            .open, .close => continue,
            .text => {
                if (it.end == it.start) continue;
                const piece = text[it.start..it.end];
                const char = if (side == .before) utf8.readLast(piece).char else utf8.read(piece).char;
                const data = (try c.l.hanKerning(it.style.font, c.standsDown(it.style))).*;
                return data.classOf(char);
            },
            else => return .other,
        }
    }
}

/// Each of `trims` drawn half as wide where the character beside it
/// asks (`trim.opensAfter`, `trim.closesBefore`), else whole - till
/// its line's start or end says otherwise (`trimLine`).
pub fn trimBeside(c: *Content) Error!void {
    for (c.trims.items()) |*t| {
        t.beside = switch (t.class) {
            .open => trim.opensAfter(try c.classBeside(t.item, .before)),
            else => trim.closesBefore(try c.classBeside(t.item, .after)),
        };
        c.items.items()[t.item].face = if (t.beside) t.halted else t.plain;
    }
}

/// How much wider unit `i` is at the start of a line - begun at unit
/// `line_start`, by a soft wrap where `soft` - than it is in the text:
/// an opening bracket of `trims` its value drops the half of there
/// (`trim.startTrimmed`), or keeps whole where the character before
/// it dropped it. 0 for any other, and past the line's first content.
pub fn startDelta(c: *const Content, units: []const Unit, line_start: u32, i: u32, soft: bool) i32 {
    const u = units[i];
    if (u.trimmed == none) return 0;
    const t = c.trims.items()[u.trimmed];
    if (t.class != .open or !c.firstContent(units, line_start, i)) return 0;
    const now = if (t.beside) t.half else t.whole;
    const there = if (trim.startTrimmed(t.value, soft)) t.half else t.whole;
    return there - now;
}

/// A ruby column's edge `u` as wide as the line's walk set it
/// (`Pen`, since 1.67): its padding there, for `ruby.spread` and the
/// paint.
pub fn setEdge(c: *Content, u: Unit, w: i32) void {
    const it = &c.items.items()[u.item];
    it.width = w;
    const rtl = it.box.style.text.direction == .rtl;
    it.box.padding[if ((it.kind == .open) != rtl) left else right] = w;
}

/// The tab at `at` in the text, of a run of the line's units up to
/// `last`, `walked` the next the pen comes to: its width where it
/// stands, at `x`, the pen on past it.
pub fn tabAt(c: *const Content, pen: *Pen, units: []const Unit, walked: *usize, last: usize, at: u32, x: i32) i32 {
    if (walked.* <= last and units[walked.*].start == at and units[walked.*].tab != null) {
        walked.* += 1;
        return pen.width(c, units, @intCast(walked.* - 1), x);
    }
    // Not a unit of its own: a tab as wide as its stop makes it.
    const item = c.items.items()[units[last].item];
    return tabOf(c, item.style).width(x);
}

/// Whether nothing comes before unit `i` on a line begun at unit
/// `line_start` but the edges of inline boxes, boxes out of the flow
/// and empty texts.
pub fn firstContent(c: *const Content, units: []const Unit, line_start: u32, i: u32) bool {
    const items = c.items.items();
    var j = line_start;
    while (j < i) : (j += 1) {
        switch (items[units[j].item].kind) {
            .open, .close, .out => {},
            .text => if (units[j].end > units[j].start) return false,
            else => return false,
        }
    }
    return true;
}

/// What a line that ends with unit `u` may give back to fit, where it
/// might give `before` after the unit before: the blank half of a
/// closing bracket of `trims` not dropped beside what follows it, its
/// value letting it go (`trim.endTrimmed`); past an inline box's
/// edge, a box out of the flow or spaces that hang, what it might
/// before.
pub fn giveAfter(c: *const Content, u: Unit, before: i32) i32 {
    if (c.trims.len == 0) return 0;
    const item = c.items.items()[u.item];
    if (u.edge or item.kind == .out) return before;
    if (item.kind == .text and (u.end == u.start or (u.hang > 0 and u.hang == u.width))) return before;
    if (u.trimmed == none) return 0;
    const t = c.trims.items()[u.trimmed];
    if (t.class != .close or t.beside or !trim.endTrimmed(t.value)) return 0;
    return t.whole - t.half;
}

/// The faces of the brackets and dots of `trims` on a line of
/// `units`, `available` wide from `indent`, begun by a soft wrap where
/// `soft`: each as the characters beside it ask (`trimBeside`), but
/// an opening bracket that begins it as its value says there
/// (`startDelta`), and a closing bracket that ends it half as wide
/// where the line would not fit else (`giveAfter`) - as Blink's line
/// breaker sets them.
pub fn trimLine(c: *Content, units: []const Unit, available: i32, indent: i32, soft: bool) void {
    if (c.trims.len == 0) return;
    const items = c.items.items();
    var x: i32 = indent;
    var pen: Pen = .{};
    var hang: i32 = 0;
    var give: i32 = 0;
    var giver: ?u32 = null;
    var opener: ?u32 = null;
    for (units, 0..) |u, k| {
        const index: u32 = @intCast(k);
        const delta = c.startDelta(units, 0, index, soft);
        if (u.trimmed != none) {
            const t = c.trims.items()[u.trimmed];
            items[t.item].face = if (t.beside) t.halted else t.plain;
            if (t.class == .open and c.firstContent(units, 0, index)) opener = u.trimmed;
        }
        const w = pen.width(c, units, index, x) +| delta;
        x +|= w;
        hang = hangAfter(u, w, hang);
        give = c.giveAfter(u, give);
        if (give == 0) giver = null else if (u.trimmed != none) giver = u.trimmed;
    }
    if (opener) |o| {
        const t = c.trims.items()[o];
        items[t.item].face = if (trim.startTrimmed(t.value, soft)) t.halted else t.plain;
    }
    if (giver) |g| {
        if (x -| hang > available) {
            const t = c.trims.items()[g];
            items[t.item].face = t.halted;
        }
    }
}

/// A piece the content is cut into for breaking: an edge, an inline
/// block, a forced break, or text from one soft wrap opportunity to
/// the next within one item.
pub const Unit = struct {
    item: u32,
    start: u32 = 0,
    end: u32 = 0,
    width: i32 = 0,
    /// Its least width, for the least of the block (an inline block's).
    least: i32 = 0,
    /// What hangs at its end if a line breaks after it: its spaces.
    hang: i32 = 0,
    /// Those spaces are kept (`pre-wrap`, `pre`): at the end of a line
    /// not broken they hang only where it would overflow, and count in
    /// its greatest width (CSS Text 3's 4.1.3).
    kept: bool = false,
    /// A line may break before it.
    break_before: bool = false,
    /// It is the rest of a word broken inside to fit, with a hyphen
    /// (`hyphenationOf`) or where its text lets a word break
    /// (`splitUnit`): a line breaks before it, but its word began
    /// before it.
    inside: bool = false,
    forced: bool = false,
    /// A tab kept: its width is where it stands on its line makes it
    /// (`widthAt`), and `width`, `least` and `hang` are not read.
    tab: ?Tab = null,
    /// What a line that ends after it adds: the hyphen it ends with,
    /// where its text ends with a soft hyphen or its word was broken
    /// there with a hyphen - or the text before a box it closes.
    hyphen: i32 = 0,
    /// An inline box's start or end: what hangs before it at a line's
    /// end hangs past it (`hangAfter`). A box out of the flow too.
    edge: bool = false,
    /// A float's: placed, or put off to below its line, as its line was
    /// broken (`layoutAround`).
    placed: bool = false,
    /// Its text is a bracket or dot of `text-spacing-trim`: its place in
    /// `Content.trims`, else `none` (since 1.66).
    trimmed: u32 = none,
    /// The start or end of a ruby column whose annotation hangs as
    /// `ruby-overhang: spaces` has it: its place in `Content.hangs`,
    /// else `none` (since 1.67; `Pen`).
    hang_of: u32 = none,
    /// What hangs at its end has ideographic spaces (`hangingFrom`):
    /// Chrome counts it in the block's least and greatest widths (since
    /// 1.67).
    ideographic: bool = false,
};

/// The soft hyphen, U+00AD, in UTF-8.
pub const soft_hyphen = "\u{AD}";

/// The hyphen a line broken at a soft hyphen in `style` ends with:
/// `hyphenate-character`'s, `-` for `auto`.
pub fn hyphenOf(style: *const css.Style) []const u8 {
    return if (style.text.hyphenate_character) |h| mem.span(h) else "-";
}

/// A tab where white space is kept (CSS Text 3's 4.2): as wide as it
/// takes to reach the next of its stops, every `size` from the start of
/// the block's content box, and not nearer than `min` to it, else to
/// the stop after.
pub const Tab = struct {
    size: i32,
    min: i32,
    /// It hangs at the end of a line, as a space does.
    hangs: bool,

    pub fn width(t: Tab, x: i32) i32 {
        if (t.size <= 0) return 0;
        var w = t.size - @mod(x, t.size);
        if (w < t.min) w += t.size;
        return w;
    }
};

/// The tabs of text in `style`: `tab-size` spaces of the block's font,
/// each with the block's letter and word spacing, or a length; none
/// nearer its stop than half a `0` of the block's font (CSS Text 4's
/// 4.1.2), each of a run of them too - as Blink has it since its
/// `TabStopThresholdCh` (stable after Chrome 159, whose threshold is
/// half a space: tab-stop-threshold-007 tells them apart), from the
/// block's font (`FontForTab`) since 1.67, the text's own before.
pub fn tabOf(c: *const Content, style: *const css.Style) Tab {
    const ts = style.text.tab_size;
    const size = if (ts.is_length) seam.fromPx(ts.value) else blk: {
        const spacing = spacingOf(c.l, c.block.style);
        const space = c.block_face.metrics.space + spacing.letter + spacing.word;
        break :blk seam.fromPx(ts.value * @as(f32, @floatFromInt(space)) / @as(f32, @floatFromInt(seam.unit)));
    };
    const m = c.block_face.metrics;
    const zero = if (m.zero > 0) m.zero else m.space;
    return .{ .size = size, .min = @divTrunc(zero, 2), .hangs = spacesHang(style) };
}

/// Whether the spaces and tabs at the end of a line in `style` hang:
/// not where they are kept as they are - `break-spaces`, and `pre`,
/// whose lines do not wrap and which overflow with them, as Chrome has
/// it (CSS Text 3's 4.1.3; since 1.49).
pub fn spacesHang(style: *const css.Style) bool {
    const t = style.text;
    return switch (t.white_space_collapse) {
        .break_spaces => false,
        .preserve => t.text_wrap_mode == .wrap,
        else => true,
    };
}

/// A walk along a line's units from its start (since 1.67): each
/// measured where it stands, `x` from the start of the block's content
/// - a tab to its stop -, and the edges of a ruby column of
/// `ruby-overhang: spaces` beside tabs set as Blink's line breaker sets
/// them when it comes to them (`ruby.Hang`): its start by the tabs of
/// the white space just walked (`ruby.hangBefore`), its end by those
/// after it, which Blink measures from where the column would end were
/// its annotation not to hang over them, and pulls back then
/// (`ruby.hangAfter`). Each unit of the line is walked once, in order.
pub const Pen = struct {
    /// How wide the tabs of the white space just walked were - before
    /// the edges of inline boxes walked since, where `cut`: past them
    /// only a column's start hangs over it.
    tabs: i32 = 0,
    cut: bool = false,
    /// The last column closed on the line, and how far its annotation
    /// hung past it (Blink's `end_overhang`).
    close: u32 = none,
    hung: i32 = 0,
    /// The column closed whose annotation hangs over the tabs after
    /// it, and where it would have ended had it not.
    over: u32 = none,
    unhung: i32 = 0,

    /// Unit `i`'s width at `x`, the walk on past it.
    pub fn width(p: *Pen, c: *const Content, units: []const Unit, i: u32, x: i32) i32 {
        const u = units[i];
        if (c.hangs.len == 0) return if (u.tab) |t| t.width(x) else u.width;
        const items = c.items.items();
        const item = items[u.item];
        switch (item.kind) {
            .open, .close => {
                if (!item.box.flags.ruby_column) {
                    p.cut = true;
                    return u.width;
                }
                var w = u.width;
                if (item.kind == .close) {
                    p.close = i;
                    p.hung = 0;
                    p.over = none;
                }
                if (u.hang_of != none) {
                    const h = c.hangs.items()[u.hang_of];
                    const measure = RubyMeasure{ .c = c };
                    if (item.kind == .open) {
                        if (h.measured_start) {
                            const past = if (p.close != none and ruby.columnBefore(items, units, i) == p.close) p.hung else 0;
                            w = h.start - ruby.hangBefore(c.text.items(), items, units, i, h, p.tabs, past, measure);
                        }
                    } else if (h.measured_end) {
                        p.unhung = x +| h.end;
                        p.hung = ruby.hangAfter(c.text.items(), items, units, i, h, p.unhung, none, measure).hang;
                        p.over = i;
                        w = h.end - p.hung;
                    } else p.hung = h.hang_end;
                }
                p.tabs = 0;
                p.cut = false;
                return w;
            },
            .text => {
                if (u.tab) |t| {
                    var at = x;
                    if (p.over != none) {
                        const h = c.hangs.items()[units[p.over].hang_of];
                        if (ruby.hangAfter(c.text.items(), items, units, p.over, h, p.unhung, i, RubyMeasure{ .c = c }).at) |a| at = a else p.over = none;
                    }
                    const w = t.width(at);
                    if (p.cut) p.tabs = 0;
                    p.tabs +|= w;
                    p.cut = false;
                    return w;
                }
                if (u.end == u.start or !ruby.allSpaces(c.text.items()[u.start..u.end])) {
                    p.tabs = 0;
                    if (u.end > u.start) p.over = none;
                } else if (p.cut) p.tabs = 0;
                p.cut = false;
                return u.width;
            },
            else => {
                p.tabs = 0;
                p.cut = false;
                p.over = none;
                return u.width;
            },
        }
    }
};

/// What hangs at the end of a line that ends with `u`, `width` wide,
/// where `before` hung at the end of the unit before: a tab, and spaces
/// with nothing else in their unit, hang with what hung before them;
/// past an inline box's start or end, its padding, border and margin
/// counted, what hung before it hangs still.
pub fn hangAfter(u: Unit, width: i32, before: i32) i32 {
    if (u.edge) return before;
    if (u.tab) |t| return if (t.hangs) before +| width else 0;
    if (u.hang > 0 and u.hang == u.width) return before +| u.hang;
    return u.hang;
}
