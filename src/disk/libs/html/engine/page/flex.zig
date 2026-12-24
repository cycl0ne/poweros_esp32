// SPDX-License-Identifier: MIT
//! Flex boxes (CSS Flexbox 1): a flex container's children - its flex
//! items - laid out along its main axis, in lines across it.
//!
//! **The items** are its children in the flow, in the order `order`
//! gives them, the tree's where it gives the same; each lays out what it
//! holds as a flow root, floats not, and makes a stacking context of its
//! `z-index` (`build.zig`, which also puts each run of text among them
//! in an anonymous block of its own). A box positioned absolutely among
//! them is no item: its static position is where the container's only
//! item would be, `justify-content` putting it along the main axis and
//! its own `align-self` across (§4.1; `position.zig`'s areas).
//!
//! **Along the main axis** (§9.2 - 9.7): each item's flex base size is
//! its `flex-basis`, else its width (its height in a column), else what
//! its content asks - a picture's by its ratio from a size across that
//! is known -, held in by its least and greatest sizes into its
//! hypothetical main size; an `auto` least size is what its content
//! cannot go below, or the size it is given where that is less, and
//! none for a box that scrolls (§4.5). The items go in lines where the
//! container wraps, as many as fit, and the room left on a line is
//! shared out by `flex-grow`, or taken back by `flex-shrink` weighted by
//! the base sizes, the items that reach a limit frozen there until none
//! does (§9.7). A column whose height is not given is as high as its
//! items want, within its least and greatest heights.
//!
//! **Across** (§9.4): each item laid out at its main size, as thick as
//! its content makes it; a line as thick as its thickest item and as
//! its baselines need, a single line as thick as the container where
//! that is known, else held in by the container's least and greatest
//! sizes; `align-content: stretch` shares out what the lines leave. An
//! item that stretches is laid out again as thick as its line - a size
//! its content takes percentages of. A column's item is as wide as its
//! line where it stretches in a single line, else as its content asks
//! (fit-content).
//!
//! **Put in place** (§9.5, 9.6): `auto` margins take the room left
//! first, then `justify-content` places the items along a line,
//! `align-self` across it and `align-content` the lines across the
//! container, `column-gap` and `row-gap` between them; `safe` keeps an
//! item that overflows at the start. The container's baselines are
//! those of its first line's items that align by them, else its first
//! item's, and of its last line's last (§8.5).
//!
//! **Its own widths** (§9.9): a row's least is its items' least side by
//! side - the largest of them where it wraps -, its greatest their
//! greatest side by side; a column's the largest of its items'.
//!
//! **A `-webkit-box`** (since 1.55) is laid out by its own properties
//! alone, as Chrome 158 (Blink's `is_webkit_box_`) lays it out: a row,
//! or a column where its orient is vertical, reversed by
//! `-webkit-box-direction: reverse`; it never wraps. Its items go in the
//! order of `-webkit-box-ordinal-group` (Blink's: the number as an i32,
//! 2147483648 and more first), grow and shrink by `-webkit-box-flex`
//! (a negative one 0), and have no automatic least size; one whose
//! `flex-basis` and width are `auto` is based in a row on its
//! fit-content width, not its greatest (`flex-basis` itself counts).
//! `-webkit-box-pack` places them along - `justify` as `space-between`
//! -, `-webkit-box-align` across - `baseline` as `start` in a column -,
//! neither safe; `order`, `flex-grow`, `flex-shrink`, `flex-direction`,
//! `flex-wrap`, `justify-content`, `align-items`, `align-self` and
//! `align-content` count for nothing; gaps and `auto` margins do. A box
//! positioned absolutely there has its static position by the box's
//! pack and align. A run of its inline-level children is one anonymous
//! item (`build.zig`).
//!
//! A flex box's scroll origin is where its content starts, at its right
//! or its bottom where its axes run from there (`scrollFlips`, since
//! 1.55).
//!
//! In the flow's own directions: a row runs from the start side of the
//! container's direction, a column down - writing modes wait for their
//! row of the plan.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const frame_mod = @import("frame.zig");
const position = @import("position.zig");
const gaps_mod = @import("gaps.zig");
const seam = @import("seam.zig");
const table = @import("table.zig");

const Box = box_mod.Box;
const Layout = flow.Layout;
const Containing = flow.Containing;
const Sizes = flow.Sizes;
const Share = position.Share;
pub const Error = flow.Error;

const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// More than any page is long: a size not held in.
const infinite: i32 = std.math.maxInt(i32) / 4;

/// How a container's axes lie.
const Axes = struct {
    /// The main axis runs across the page: a row.
    horizontal: bool,
    /// Its direction is reversed: `row-reverse`, `column-reverse`.
    reversed: bool,
    /// The main axis runs from right to left, or bottom to top.
    main_reverse: bool,
    /// The cross axis runs from bottom to top, or right to left.
    cross_reverse: bool,
    /// Its lines go the other way across (`wrap-reverse`).
    wrap_reverse: bool,
    rtl: bool,
    wraps: bool,

    fn of(st: *const css.Style, rtl: bool) Axes {
        const lay = st.layout;
        const dir = direction(lay);
        const horizontal = dir == .row or dir == .row_reverse;
        const reversed = dir == .row_reverse or dir == .column_reverse;
        const wraps = lay.flex_wrap != .nowrap and !lay.webkit_box;
        const wrap_reverse = wraps and lay.flex_wrap == .wrap_reverse;
        return .{
            .horizontal = horizontal,
            .reversed = reversed,
            .main_reverse = if (horizontal) rtl != reversed else reversed,
            .cross_reverse = if (horizontal) wrap_reverse else rtl != wrap_reverse,
            .wrap_reverse = wrap_reverse,
            .rtl = rtl,
            .wraps = wraps,
        };
    }

    /// The physical sides at the start of each axis.
    fn mainStart(a: Axes) usize {
        return if (a.horizontal) (if (a.main_reverse) right else left) else (if (a.main_reverse) bottom else top);
    }
    fn crossStart(a: Axes) usize {
        return if (a.horizontal) (if (a.cross_reverse) bottom else top) else (if (a.cross_reverse) right else left);
    }
};

/// A container's flex direction: a `-webkit-box`'s by its orient and
/// `-webkit-box-direction` (1.55), its `flex-direction` counting for
/// nothing.
pub fn direction(lay: *const css.Layout) css.FlexDirection {
    if (!lay.webkit_box) return lay.flex_direction;
    if (lay.webkit_box_orient_vertical) return if (lay.webkit_box_reverse) .column_reverse else .column;
    return if (lay.webkit_box_reverse) .row_reverse else .row;
}

/// A `-webkit-box`'s item's place in its order (1.55): its ordinal group
/// taken as an i32, as Blink sorts it - 4294967295 is -1 -; an
/// anonymous item's group is 1.
fn ordinalOrder(c: *const Box) i32 {
    if (c.flags.anonymous) return 1;
    return @bitCast(c.style.layout.webkit_box_ordinal_group);
}

fn opposite(side: usize) usize {
    return (side +| 2) % 4;
}

/// Where an item goes across its line, from the line's cross-start.
const Place = enum { start, end, center, stretch, baseline, last_baseline };

/// A flex item as it is laid out: its sizes along the main axis and
/// across - content-box sizes, in 64ths - and where it goes.
const Item = struct {
    box: *Box,
    order: i32,
    index: u32,
    // --- along the main axis ---
    base: i32 = 0,
    /// In a column: its height after flexing is definite to what it
    /// holds - as Blink has it, where its flex base size is: a length
    /// given (as its `flex-basis`, or its height for `auto`), or one its
    /// ratio makes of a size across known before its line is.
    main_definite: bool = false,
    hypothetical: i32 = 0,
    least: i32 = 0,
    most: i32 = infinite,
    target: i32 = 0,
    frozen: bool = false,
    /// What holding it in by its limits last moved it by.
    violation: i32 = 0,
    grow: f32 = 0,
    shrink: f32 = 1,
    bp_main: i32 = 0,
    /// A table's captions, in a column: counted with its borders along
    /// the main axis, though its sizes are its table box's.
    captions: i32 = 0,
    /// The margins at its main-start and main-end, and whether they are
    /// `auto`: those take room left over.
    margin_main: [2]i32 = .{ 0, 0 },
    auto_main: [2]bool = .{ false, false },
    // --- across ---
    bp_cross: i32 = 0,
    margin_cross: [2]i32 = .{ 0, 0 },
    auto_cross: [2]bool = .{ false, false },
    cross: i32 = 0,
    least_cross: i32 = 0,
    most_cross: i32 = infinite,
    /// Its size across is `auto`: it may stretch.
    cross_auto: bool = true,
    place: Place = .stretch,
    safe: bool = false,
    /// Laid out as thick as its line already.
    stretched: bool = false,
    /// Its baseline from its margin edge at its line's cross-start, and
    /// from there to its margin edge at the cross-end.
    ascent: i32 = 0,
    descent: i32 = 0,
    // --- where its margin box goes: from the start of its line along
    // the main axis, from its line's cross-start across ---
    main_at: i32 = 0,
    cross_at: i32 = 0,
    // --- an orthogonal flow's, found once for the container ---
    /// Laid out in its own frame in the room its container gives it
    /// (`laidOf`), and its least and greatest widths along its own
    /// lines (`alongOf`).
    laid: ?frame_mod.Laid = null,
    along: ?Sizes = null,

    fn outerMain(it: Item, size: i32) i32 {
        return size +| it.bp_main +| it.captions +| it.margin_main[0] +| it.margin_main[1];
    }

    fn outerCross(it: Item) i32 {
        return it.cross +| it.bp_cross +| it.margin_cross[0] +| it.margin_cross[1];
    }

    fn clampMain(it: Item, v: i32) i32 {
        return @max(@min(v, it.most), it.least);
    }

    fn clampCross(it: Item, v: i32) i32 {
        return @max(@min(v, it.most_cross), it.least_cross);
    }

    fn aligned(it: Item) bool {
        return (it.place == .baseline or it.place == .last_baseline) and !it.auto_cross[0] and !it.auto_cross[1];
    }

    fn before(_: void, a: Item, b: Item) bool {
        if (a.order != b.order) return a.order < b.order;
        return a.index < b.index;
    }
};

/// A flex line: its items, and how thick it is.
const Line = struct {
    first: usize,
    count: usize,
    cross: i32 = 0,
    /// The largest ascent and descent of its items that align by their
    /// first baselines, and of those by their last.
    ascent: i32 = 0,
    descent: i32 = 0,
    last_ascent: i32 = 0,
    last_descent: i32 = 0,
    /// From the container's cross-start.
    cross_at: i32 = 0,
};

/// The container being laid out, and what is known of it.
const Flex = struct {
    l: *Layout,
    box: *Box,
    axes: Axes,
    /// Its content box: its width, and its height where it is known -
    /// given, or set by the flex container it is an item of.
    width: i32,
    height: ?i32,
    /// The height its items' percentages are of: none where it is not
    /// definite.
    percent_height: ?i32,
    /// Its least and greatest content heights.
    least: i32,
    most: ?i32,
    /// The gaps along the main axis between items, and across between
    /// lines.
    gap_main: i32 = 0,
    gap_cross: i32 = 0,
    items: List(Item) = .{},
    lines: List(Line) = .{},

    fn deinit(f: *Flex) void {
        f.items.deinit(f.l.memory);
        f.lines.deinit(f.l.memory);
    }

    /// Its content box's size along the main axis, where it is known.
    fn mainSize(f: *const Flex) ?i32 {
        return if (f.axes.horizontal) f.width else f.height;
    }

    fn crossSize(f: *const Flex) ?i32 {
        return if (f.axes.horizontal) f.height else f.width;
    }

    /// What its items' percentages along each axis are of.
    fn mainBasis(f: *const Flex) ?i32 {
        return if (f.axes.horizontal) f.width else f.percent_height;
    }

    fn crossBasis(f: *const Flex) ?i32 {
        return if (f.axes.horizontal) f.percent_height else f.width;
    }
};

/// The items of `box`, a flex container whose content box is `inner`'s
/// width, and `height` high where that is known - `inner`'s height
/// what its items' percentages are of -, laid out and placed; `least`
/// and `most` its least and greatest content heights. The answer is how
/// high its content is.
pub fn layout(l: *Layout, box: *Box, inner: Containing, height: ?i32, least: i32, most: ?i32) Error!i32 {
    // Its orthogonal items measured once in each room (`Layout.crossed`).
    l.enterMeasured();
    defer l.leaveMeasured();
    const st = box.style;
    var f = Flex{
        .l = l,
        .box = box,
        .axes = Axes.of(st, inner.rtl),
        .width = inner.width,
        .height = height,
        .percent_height = inner.height,
        .least = least,
        .most = most,
    };
    defer f.deinit();
    const column_gap = gapOf(l, st.layout.column_gap, inner.width);
    const row_gap = gapOf(l, st.layout.row_gap, inner.height orelse 0);
    f.gap_main = if (f.axes.horizontal) column_gap else row_gap;
    f.gap_cross = if (f.axes.horizontal) row_gap else column_gap;

    // The items, in the order `order` gives.
    var index: u32 = 0;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        index +|= 1;
        if (c.out.absolutely() or c.kind != .block) continue;
        const order = if (st.layout.webkit_box) ordinalOrder(c) else if (c.flags.anonymous) 0 else c.style.layout.order;
        try f.items.append(l.memory, .{ .box = c, .order = order, .index = index });
    }
    std.sort.insertion(Item, f.items.items(), {}, Item.before);

    for (f.items.items()) |*it| try sizeItem(&f, it);
    const main_room: i32 = f.mainSize() orelse columnHeight(&f);
    try collectLines(&f, main_room);
    for (f.lines.items()) |ln| resolveLengths(&f, ln, main_room);
    try crossSizes(&f);
    const inner_cross = settleLines(&f);
    try stretchItems(&f);
    for (f.lines.items()) |ln| placeAlong(&f, ln, main_room);
    for (f.lines.items()) |ln| placeAcross(&f, ln);
    place(&f, main_room, inner_cross);
    try decorateGaps(&f, main_room, inner_cross);
    baselines(&f);
    try waitAbsolute(&f, main_room, inner_cross);
    return if (f.axes.horizontal) inner_cross else main_room;
}

fn gapOf(l: *Layout, gap: css.Gap, basis: i32) i32 {
    if (gap.normal) return 0;
    return @max(0, l.length(gap.value, basis));
}

/// An item's sizes as far as they are known before it is flexed: its
/// edges, its limits, how it is aligned, its flex base size and its
/// hypothetical main size.
fn sizeItem(f: *Flex, it: *Item) Error!void {
    const l = f.l;
    const c = it.box;
    const cst = c.style;
    const axes = f.axes;
    const anonymous = c.flags.anonymous;
    flow.resolveEdges(l, c, f.width);
    const ms = axes.mainStart();
    const me = opposite(ms);
    const cs = axes.crossStart();
    const ce = opposite(cs);
    it.bp_main = c.border[ms] +| c.border[me] +| c.padding[ms] +| c.padding[me];
    it.bp_cross = c.border[cs] +| c.border[ce] +| c.padding[cs] +| c.padding[ce];
    // A table's are its table box's: its wrapper has none.
    if (c.part == .wrapper) {
        const e = try table.edgesOf(l, c, f.width);
        it.bp_main = if (axes.horizontal) e[0] else e[1];
        it.bp_cross = if (axes.horizontal) e[1] else e[0];
    }
    it.margin_main = .{ c.margin[ms], c.margin[me] };
    it.margin_cross = .{ c.margin[cs], c.margin[ce] };
    const b = cst.box;
    const main_prop: css.Size = if (anonymous) .{} else if (axes.horizontal) b.width else b.height;
    // A `-webkit-box`'s anonymous item flexes not (1.55).
    if (f.box.style.layout.webkit_box) it.shrink = 0;
    if (!anonymous) {
        const margins = cst.edges.margin;
        it.auto_main = .{ margins[ms].kind == .auto, margins[me].kind == .auto };
        it.auto_cross = .{ margins[cs].kind == .auto, margins[ce].kind == .auto };
        if (!f.box.style.layout.webkit_box) {
            it.grow = cst.layout.flex_grow;
            it.shrink = cst.layout.flex_shrink;
        } else {
            // `-webkit-box-flex` both ways, a negative one none (1.55).
            const flex = @max(0, cst.layout.webkit_box_flex);
            it.grow = flex;
            it.shrink = flex;
        }
        const cross_prop = if (axes.horizontal) b.height else b.width;
        const least_prop = if (axes.horizontal) b.min_height else b.min_width;
        const most_prop = if (axes.horizontal) b.max_height else b.max_width;
        it.least_cross = flow.specifiedSize(l, c, least_prop, f.crossBasis(), it.bp_cross) orelse 0;
        it.most_cross = @max(it.least_cross, flow.specifiedSize(l, c, most_prop, f.crossBasis(), it.bp_cross) orelse infinite);
        it.cross_auto = cross_prop.kind == .auto;
    }
    const a = alignOf(f, c);
    it.place = a.place;
    it.safe = a.safe;
    // A column's item is laid out as wide as it is to be.
    if (!axes.horizontal) {
        it.cross = try columnWidth(f, it);
        if (c.part == .wrapper) it.captions = try table.captionsHeight(l, c, it.cross +| it.bp_cross);
    }

    // Its flex base size (§9.2.3).
    var basis: css.Size = if (anonymous) .{} else cst.layout.flex_basis;
    if (basis.kind == .auto) basis = main_prop;
    var base: ?i32 = null;
    if (basis.kind == .length_percentage) base = flow.specifiedSize(l, c, basis, if (cst.layout.flex_basis.kind == .auto) mainBasisOf(f, it) else f.mainBasis(), it.bp_main);
    it.main_definite = base != null;
    var measured: ?i32 = null;
    if (base == null and basis.kind == .auto and !c.flags.replaced) {
        // A box with a ratio: of a size across known before its line is.
        if (knownCross(f, it)) |x| {
            base = byRatio(f, it, x, true);
            it.main_definite = base != null;
        }
    }
    if (base == null) {
        measured = try contentMain(f, it, basis);
        base = measured;
    }
    it.base = @max(0, base.?);

    // Its least and greatest main sizes.
    if (!anonymous) {
        const least_prop = if (axes.horizontal) b.min_width else b.min_height;
        const most_prop = if (axes.horizontal) b.max_width else b.max_height;
        if (flow.needsSizes(most_prop)) {
            it.most = flow.specified(l, c, most_prop, mainBasisOf(f, it), it.bp_main, try mainSizes(f, it, measured), f.mainSize() orelse infinite) orelse infinite;
        } else {
            it.most = flow.specifiedSize(l, c, most_prop, mainBasisOf(f, it), it.bp_main) orelse infinite;
        }
        if (least_prop.kind == .auto) {
            // None in a `-webkit-box` (1.55).
            it.least = if (f.box.style.layout.webkit_box) 0 else try automaticLeast(f, it, main_prop, measured);
        } else if (flow.needsSizes(least_prop)) {
            it.least = flow.specified(l, c, least_prop, mainBasisOf(f, it), it.bp_main, try mainSizes(f, it, measured), f.mainSize() orelse infinite) orelse 0;
        } else {
            it.least = flow.specifiedSize(l, c, least_prop, mainBasisOf(f, it), it.bp_main) orelse 0;
        }
    } else {
        it.least = if (f.box.style.layout.webkit_box) 0 else try automaticLeast(f, it, main_prop, measured);
    }
    // A table is no narrower than its columns let it be - not one whose
    // columns run down a row, an orthogonal flow's (as Chrome 159 sizes
    // a `vertical-lr` table of a row by its `flex-basis`; since 1.70).
    if (c.part == .wrapper and axes.horizontal and !frame_mod.crossing(l, c)) it.least = @max(it.least, (try widths(f, it)).min);
    it.hypothetical = @max(0, it.clampMain(it.base));
}

/// What an item's height, least and greatest heights' percentages are
/// of along the main axis: the container's (`Flex.mainBasis`) - but an
/// orthogonal flow's in a column of no height the room it has along its
/// lines, as a block's of no height has it (`frame.roomOf`): Chrome 159
/// makes a vertical item's `height: 50%` there 300 pixels of a viewport
/// 600 high (since 1.70). Its `flex-basis` is the container's.
fn mainBasisOf(f: *Flex, it: *Item) ?i32 {
    const b = f.mainBasis();
    if (b != null or f.axes.horizontal or !frame_mod.crossing(f.l, it.box)) return b;
    return frame_mod.roomOf(f.l, it.box);
}

/// An item's least and greatest content sizes along the main axis: its
/// widths in a row, its height as it is laid out in a column.
fn mainSizes(f: *Flex, it: *Item, measured: ?i32) Error!Sizes {
    if (f.axes.horizontal) return widths(f, it);
    if (frame_mod.crossing(f.l, it.box)) return alongOf(f, it);
    const h = measured orelse try measureHeight(f, it);
    return .{ .min = h, .max = h };
}

/// An item's least and greatest content widths: a table's less its
/// table box's borders and paddings, which its wrapper's hold; a
/// greatest width without end - a table's whose columns' percentages
/// leave no room - the room the container has.
fn widths(f: *Flex, it: *Item) Error!Sizes {
    // An orthogonal flow's room along its lines the container's height
    // where that is definite - a row's line's, which it stretches in or
    // fits its content to -, else the initial containing block's (CSS
    // Writing Modes 3's 7.3; Blink's available inline size, its
    // orthogonal fallback). Chrome 159 lays a vertical item of a row 100
    // high out in columns 100 high.
    var s = if (frame_mod.crossing(f.l, it.box)) crossed: {
        const h = (try laidOf(f, it)).height;
        break :crossed Sizes{ .min = h, .max = h };
    } else try flow.intrinsic(f.l, it.box);
    const bp = if (f.axes.horizontal) it.bp_main else it.bp_cross;
    if (it.box.part == .wrapper) {
        s.min = @max(0, s.min -| bp);
        s.max = @max(0, s.max -| bp);
    }
    if (s.max >= table.most_width) {
        const margins = if (f.axes.horizontal) it.margin_main[0] +| it.margin_main[1] else it.margin_cross[0] +| it.margin_cross[1];
        s.max = @max(s.min, f.width -| margins -| bp);
    }
    return s;
}

/// An orthogonal item laid out in its own frame (`frame.crossingItem`)
/// in the room `widths` gives it - its margins and paddings percentages
/// of the container's width -, once for the container: its height and
/// its content's (`automaticLeast`). One measured before for what it
/// adds to the container's widths (`Layout.crossed_sized`), where the
/// container is as wide as its content asks, is laid out as it was then,
/// its percentages of none, and its border box kept, its paddings now
/// within it: Blink keeps that layout, its cache blind to the basis of
/// percentages of the item's width - Chrome 159 makes a vertical item
/// with `padding: 10%` of an `inline-flex` 20 wide, as its text alone.
fn laidOf(f: *Flex, it: *Item) Error!frame_mod.Laid {
    if (it.laid) |v| return v;
    const kept = f.l.crossed_sized.get(it.box) != null;
    var v = try frame_mod.crossingItem(f.l, it.box, f.height, if (kept) 0 else f.width);
    if (kept) {
        const bp = if (f.axes.horizontal) it.bp_main else it.bp_cross;
        v.height = @max(0, v.height +| v.edges -| bp);
        v.content = @max(0, v.content +| v.edges -| bp);
    }
    it.laid = v;
    return v;
}

/// An orthogonal item's least and greatest widths along its own lines
/// (`frame.alongSizes`), once for the container: in a column, whose main
/// axis runs along them, its min- and max-content sizes there (as
/// Blink's `MainAxisIsInlineAxis` has them, since 1.70).
fn alongOf(f: *Flex, it: *Item) Error!Sizes {
    if (it.along) |s| return s;
    const s = try frame_mod.alongSizes(f.l, it.box);
    it.along = s;
    return s;
}

/// How high an item's content is laid out as wide as it is to be.
fn measureHeight(f: *Flex, it: *Item) Error!i32 {
    try layOutItem(f, it, it.cross +| it.bp_cross, null, false, true);
    return @max(0, it.box.height -| it.bp_main -| it.captions);
}

/// What an item's content asks along the main axis, for a `flex-basis`
/// of `content`, or of `auto` where its width or height is `auto`: in a
/// row its greatest width (`max-content`) - in a `-webkit-box` for
/// `auto` its fit-content width in the container less its margins, as
/// Blink has it (1.55) -, or that of the keyword; in a column its
/// height laid out as wide as it is; a picture's as its ratio and its
/// size across, or its style and its natural size, make it.
fn contentMain(f: *Flex, it: *Item, basis: css.Size) Error!i32 {
    const c = it.box;
    if (c.flags.replaced) return replacedMain(f, it);
    if (!f.axes.horizontal) {
        // An orthogonal flow's height in a column its width along its
        // own lines: its greatest, as its content asks, not what its
        // lines make of the room it is laid out in (Chrome 159 makes a
        // vertical item of a column 100 high, its text 280 long, 280
        // high before it flexes).
        if (!frame_mod.crossing(f.l, c)) return measureHeight(f, it);
        const s = try alongOf(f, it);
        if (flow.needsSizes(basis)) return flow.specified(f.l, c, basis, f.mainBasis(), it.bp_main, s, f.mainSize() orelse infinite) orelse s.max;
        return s.max;
    }
    const s = try widths(f, it);
    if (flow.needsSizes(basis)) return flow.specified(f.l, c, basis, f.width, it.bp_main, s, f.width) orelse s.max;
    if (f.box.style.layout.webkit_box and basis.kind == .auto) {
        const room = @max(0, f.width -| it.margin_main[0] -| it.margin_main[1] -| it.bp_main);
        return @min(s.max, @max(s.min, room));
    }
    return s.max;
}

/// A picture's size along the main axis: from its size across by its
/// ratio where that is known before its line is - given, or stretched in
/// a single line as thick as its container -, else its natural size,
/// its least and greatest main sizes not applied but those across
/// through its ratio.
fn replacedMain(f: *Flex, it: *Item) i32 {
    const c = it.box;
    const horizontal = f.axes.horizontal;
    if (knownCross(f, it)) |x| {
        if (flow.throughRatio(c, x, horizontal)) |v| return v;
    }
    const bp_w = c.border[left] +| c.border[right] +| c.padding[left] +| c.padding[right];
    const n = flow.naturalSize(c, f.width, bp_w);
    var v = if (horizontal) n[0] else n[1];
    if (it.most_cross < infinite) {
        if (flow.throughRatio(c, it.most_cross, horizontal)) |most| v = @min(v, most);
    }
    if (flow.throughRatio(c, it.least_cross, horizontal)) |least| v = @max(v, least);
    return v;
}

/// An item's size across known before its line is: stretched in a
/// single line as thick as its container, or given, held in by its
/// least and greatest across; null for any other.
fn knownCross(f: *Flex, it: *Item) ?i32 {
    if (definiteStretch(f, it)) |x| return x;
    const c = it.box;
    const prop = if (f.axes.horizontal) c.style.box.height else c.style.box.width;
    if (flow.specifiedSize(f.l, c, prop, f.crossBasis(), it.bp_cross)) |given| return it.clampCross(given);
    return null;
}

/// The size along one axis that the ratio of an item that is no
/// picture makes of `size` along the other (CSS Sizing 4's 5.1): its
/// main size of a size across (`main`), or its size across of a main
/// size; null where it has no ratio of its own.
fn byRatio(f: *const Flex, it: *const Item, size: i32, main: bool) ?i32 {
    const ra = flow.ratioOf(it.box) orelse return null;
    const bp_w = if (f.axes.horizontal) it.bp_main else it.bp_cross;
    const bp_h = if (f.axes.horizontal) it.bp_cross else it.bp_main;
    // A row's main size is a width, a column's size across.
    return if (f.axes.horizontal == main) ra.widthOf(size, bp_w, bp_h) else ra.heightOf(size, bp_w, bp_h);
}

/// A picture's content box as its style and its natural size make it.
fn replaced(f: *Flex, it: *Item) [2]i32 {
    const c = it.box;
    const bp_w = c.border[left] +| c.border[right] +| c.padding[left] +| c.padding[right];
    const bp_h = c.border[top] +| c.border[bottom] +| c.padding[top] +| c.padding[bottom];
    return flow.replacedSize(f.l, c, f.width, f.percent_height, bp_w, bp_h);
}

/// An item's least main size where it is `auto` (§4.5): none for a box
/// that scrolls along the main axis; else what its content cannot go
/// below - its least
/// width in a row, its height in a column -, no more than its greatest
/// size, nor than a size it is given.
fn automaticLeast(f: *Flex, it: *Item, main_prop: css.Size, measured: ?i32) Error!i32 {
    const c = it.box;
    // None for one that scrolls along the main axis; `clip` there, beside
    // a side that scrolls, keeps it.
    const along = if (f.axes.horizontal) c.style.box.overflow_x else c.style.box.overflow_y;
    const beside = if (f.axes.horizontal) c.style.box.overflow_y else c.style.box.overflow_x;
    if (c.flags.scrolls and (box_mod.scrollsAlong(along) or (along == .visible and box_mod.scrollsAlong(beside)))) return 0;
    var content: i32 = 0;
    if (c.flags.replaced) {
        content = replacedMain(f, it);
    } else {
        // An orthogonal flow's in a row its height as its content makes
        // it, its own not applied (Blink's intrinsic block size; since
        // 1.70): a `vertical-lr` box 500 wide of nothing flexes to its
        // basis of 100, as Chrome 159 flexes it.
        // In a column its least width along its own lines, which run
        // down it (its min-content size).
        const crossed = frame_mod.crossing(f.l, c);
        content = if (f.axes.horizontal)
            (if (crossed) (try laidOf(f, it)).content else (try widths(f, it)).min)
        else if (crossed)
            (try alongOf(f, it)).min
        else
            measured orelse try measureHeight(f, it);
        // A box with a ratio no smaller than that makes of a size across
        // known before its line is; held in by its least and greatest
        // sizes across through it.
        if (f.axes.horizontal) {
            if (knownCross(f, it)) |x| {
                if (byRatio(f, it, x, true)) |v| content = @max(content, v);
            }
        }
        if (it.most_cross < infinite) {
            if (byRatio(f, it, it.most_cross, true)) |v| content = @min(content, v);
        }
        if (it.least_cross > 0) {
            if (byRatio(f, it, it.least_cross, true)) |v| content = @max(content, v);
        }
    }
    content = @min(content, it.most);
    if (flow.specifiedSize(f.l, c, main_prop, mainBasisOf(f, it), it.bp_main)) |given| content = @min(content, given);
    return @max(0, content);
}

/// How wide a column's item is laid out: as its style says; else as
/// wide as its line where it stretches in a single line; else as its
/// content asks within the column (fit-content).
fn columnWidth(f: *Flex, it: *Item) Error!i32 {
    const l = f.l;
    const c = it.box;
    if (definiteStretch(f, it)) |w| return w;
    if (c.flags.replaced) return replaced(f, it)[0];
    const room = @max(0, f.width -| it.margin_cross[0] -| it.margin_cross[1] -| it.bp_cross);
    var width: ?i32 = null;
    if (!c.flags.anonymous) {
        const w = c.style.box.width;
        width = flow.specifiedSize(l, c, w, f.width, it.bp_cross);
        if (width == null and flow.needsSizes(w)) width = flow.specified(l, c, w, f.width, it.bp_cross, try widths(f, it), room +| it.bp_cross);
    }
    if (width == null) {
        const s = try widths(f, it);
        width = @min(s.max, @max(s.min, room));
    }
    return it.clampCross(width.?);
}

/// Whether an item is to be as thick as its line.
fn stretches(it: Item) bool {
    return it.place == .stretch and it.cross_auto and !it.auto_cross[0] and !it.auto_cross[1];
}

/// The size across of an item that stretches in a single line as thick
/// as its container is known to be: definite before its line is
/// settled (§9.8); null for any other.
fn definiteStretch(f: *const Flex, it: *const Item) ?i32 {
    if (!stretches(it.*) or f.axes.wraps) return null;
    const outer = f.crossSize() orelse return null;
    return it.clampCross(@max(0, outer -| it.margin_cross[0] -| it.margin_cross[1] -| it.bp_cross));
}

const Alignment = struct { place: Place, safe: bool };

/// Where an item goes across its line: its `align-self`, or its
/// container's `align-items` for `auto` - an anonymous item's; in a
/// `-webkit-box` its container's `-webkit-box-align` alone, never safe,
/// `baseline` the start in a column (1.55).
fn alignOf(f: *const Flex, item: *const Box) Alignment {
    if (f.box.style.layout.webkit_box) {
        const p: Place = switch (f.box.style.layout.webkit_box_align) {
            .stretch => .stretch,
            .start => .start,
            .end => .end,
            .center => .center,
            .baseline => if (f.axes.horizontal) .baseline else .start,
        };
        return .{ .place = p, .safe = false };
    }
    var a: css.Alignment = if (item.flags.anonymous) .{ .kind = .auto } else item.style.layout.align_self;
    if (a.kind == .auto) a = f.box.style.layout.align_items;
    const axes = f.axes;
    // `start` and `end` are the container's own sides across, which
    // `wrap-reverse` turns from its lines'; `self-start` and `self-end`
    // the item's - an orthogonal flow's across a row its lines', across
    // a column its block's (since 1.70).
    const turned = axes.wrap_reverse;
    const cross: usize = if (axes.horizontal) 1 else 0;
    const lie = frame_mod.axisFrom(item.frame, f.box.frame, cross);
    const self_flipped = (lie.flipped != (cross == 0 and axes.rtl)) != (lie.axis == 0 and item.style.text.direction == .rtl);
    const self_turned = turned != self_flipped;
    const p: Place = switch (a.kind) {
        .normal, .stretch => .stretch,
        // `flow-start` and `flow-end` (css.library 1.27) as `flex-start`
        // and `flex-end`, as Chrome 158 lays them out.
        .flex_start, .flow_start => .start,
        .flex_end, .flow_end => .end,
        .start, .left, .right => if (turned) .end else .start,
        .end => if (turned) .start else .end,
        .self_start => if (self_turned) .end else .start,
        .self_end => if (self_turned) .start else .end,
        .center, .anchor_center => .center,
        // A column's items by baselines their borders give them.
        .baseline => .baseline,
        .last_baseline => .last_baseline,
        else => .start,
    };
    return .{ .place = p, .safe = a.overflow == .safe };
}

/// An item laid out: `border_width` wide, as high as `content_height`
/// where that is given - a size its content takes percentages of where
/// `definite` - and as its content makes it where not. `measuring`: it
/// is laid out only to be measured, and the boxes positioned in it are
/// not kept.
fn layOutItem(f: *Flex, it: *Item, border_width: i32, content_height: ?i32, definite: bool, measuring: bool) Error!void {
    const c = it.box;
    const kept = c.margin;
    const waiting_mark = f.l.waiting.len;
    _ = try flow.layoutBlock(f.l, c, .{
        .width = border_width,
        .exact = true,
        .percent_basis = f.width,
        .height = f.percent_height,
        .rtl = c.style.text.direction == .rtl,
        .forced_height = if (content_height) |h| h +| it.captions else null,
        .forced_indefinite = !definite,
        .item = true,
        .unsized = measuring,
    });
    c.margin = kept;
    if (measuring) f.l.waiting.len = waiting_mark;
}

/// The height a column whose own is not known is flexed into: what its
/// items want - their hypothetical sizes, with the gaps between them -
/// within its least and greatest heights.
fn columnHeight(f: *Flex) i32 {
    var sum: i32 = 0;
    for (f.items.items(), 0..) |it, i| {
        if (i > 0) sum +|= f.gap_main;
        sum +|= it.outerMain(it.hypothetical);
    }
    if (f.most) |m| sum = @min(sum, m);
    return @max(sum, f.least);
}

/// The items put in lines (§9.3): one where the container does not
/// wrap; else as many in each as fit in `room` along it, one at least.
fn collectLines(f: *Flex, room: i32) Error!void {
    const items = f.items.items();
    if (items.len == 0) return;
    if (!f.axes.wraps) {
        try f.lines.append(f.l.memory, .{ .first = 0, .count = items.len });
        return;
    }
    var first: usize = 0;
    var used: i32 = 0;
    for (items, 0..) |it, i| {
        const outer = it.outerMain(it.hypothetical);
        if (i > first and used +| f.gap_main +| outer > room) {
            try f.lines.append(f.l.memory, .{ .first = first, .count = i -| first });
            first = i;
            used = outer;
            continue;
        }
        used +|= (if (i > first) f.gap_main else 0) +| outer;
    }
    try f.lines.append(f.l.memory, .{ .first = first, .count = items.len -| first });
}

/// The room on a line shared out among its items, or taken back from
/// them (§9.7): their target main sizes.
fn resolveLengths(f: *Flex, ln: Line, room: i32) void {
    const items = f.items.items()[ln.first..][0..ln.count];
    const gaps: i64 = @as(i64, f.gap_main) *| @as(i64, @intCast(ln.count -| 1));
    // Grow, or shrink.
    var wanted: i64 = gaps;
    for (items) |it| wanted +|= it.outerMain(it.hypothetical);
    const growing = wanted < room;
    // Those that do not flex frozen at their hypothetical sizes.
    for (items) |*it| {
        it.frozen = false;
        it.target = it.base;
        const factor = if (growing) it.grow else it.shrink;
        if (factor == 0 or (growing and it.base > it.hypothetical) or (!growing and it.base < it.hypothetical)) {
            it.frozen = true;
            it.target = it.hypothetical;
        }
    }
    const initial_free = freeSpace(items, room, gaps);
    var rounds: usize = 0;
    while (rounds <= items.len) : (rounds +|= 1) {
        var factors: f64 = 0;
        var weighted: f64 = 0;
        var any = false;
        for (items) |it| {
            if (it.frozen) continue;
            any = true;
            factors += if (growing) it.grow else it.shrink;
            weighted += @as(f64, it.shrink) * @as(f64, @floatFromInt(it.base));
        }
        if (!any) break;
        var free: f64 = @floatFromInt(freeSpace(items, room, gaps));
        if (factors < 1) {
            const scaled = @as(f64, @floatFromInt(initial_free)) * factors;
            if (@abs(scaled) < @abs(free)) free = scaled;
        }
        // Shared out by the factors - shrinking, weighted by the base
        // sizes.
        for (items) |*it| {
            if (it.frozen) continue;
            var extra: f64 = 0;
            if (growing and free > 0 and factors > 0) {
                extra = free * it.grow / factors;
            } else if (!growing and free < 0 and weighted > 0) {
                extra = free * @as(f64, it.shrink) * @as(f64, @floatFromInt(it.base)) / weighted;
            }
            it.target = it.base;
            if (std.math.isFinite(extra)) it.target +|= seam.clampUnits(@round(extra));
        }
        // Held in by their limits: those held in the way that moved them
        // most are frozen.
        var total: i64 = 0;
        for (items) |*it| {
            if (it.frozen) continue;
            const limited = @max(0, it.clampMain(it.target));
            it.violation = limited -| it.target;
            total +|= it.violation;
            it.target = limited;
        }
        for (items) |*it| {
            if (it.frozen) continue;
            if (total == 0 or (total > 0 and it.violation > 0) or (total < 0 and it.violation < 0)) it.frozen = true;
        }
        if (total == 0) break;
    }
}

/// The room a line's items leave: those frozen at their targets, the
/// others at their base sizes.
fn freeSpace(items: []const Item, room: i32, gaps: i64) i64 {
    var used: i64 = gaps;
    for (items) |it| used +|= it.outerMain(if (it.frozen) it.target else it.base);
    return @as(i64, room) -| used;
}

/// Each item laid out at its main size and measured across, with its
/// baselines; each line as thick as its items make it.
fn crossSizes(f: *Flex) Error!void {
    const axes = f.axes;
    for (f.lines.items()) |*ln| {
        const items = f.items.items()[ln.first..][0..ln.count];
        for (items) |*it| {
            const c = it.box;
            if (axes.horizontal) {
                if (definiteStretch(f, it)) |cross| {
                    // As high as a single line it is known to fill.
                    it.cross = cross;
                    try layOutItem(f, it, it.target +| it.bp_main, cross, true, false);
                    it.stretched = true;
                } else {
                    try layOutItem(f, it, it.target +| it.bp_main, null, false, false);
                    it.cross = @max(0, c.height -| it.bp_cross);
                }
            } else {
                // A picture, or a box with a ratio, as wide as that makes
                // it at the height it is flexed to, where nothing else
                // sets its width: its hypothetical size across, which a
                // line it stretches in is as thick as.
                if (c.style.box.width.kind == .auto and definiteStretch(f, it) == null) {
                    const across = if (c.flags.replaced) flow.throughRatio(c, it.target, true) else byRatio(f, it, it.target, false);
                    if (across) |w| it.cross = it.clampCross(w);
                }
                try layOutItem(f, it, it.cross +| it.bp_cross, it.target, f.percent_height != null or it.main_definite, false);
            }
            if (!it.aligned()) continue;
            // Its baseline from its margin edge at the cross-start: from
            // its top, or its bottom where the lines go up. A column's
            // item has none across it, and is given one at its border
            // box's line-left edge - its left, whichever way its lines
            // run (as Blink has it). One with none of its own in a
            // vertical container whose baseline is the central one is
            // given one through its middle (since 1.29).
            const outer = it.outerCross();
            const made_up = box_mod.madeUpBaseline(f.box, c);
            const from_start = if (axes.horizontal)
                c.margin[top] +| (if (it.place == .baseline) c.first_baseline orelse made_up else c.last_baseline orelse made_up)
            else
                c.margin[left];
            it.ascent = if (axes.cross_reverse) outer -| from_start else from_start;
            it.descent = outer -| it.ascent;
        }
        // The line as thick as its items, and as its baselines need.
        var thickest: i32 = 0;
        var first_group = false;
        var last_group = false;
        for (items) |it| {
            if (it.aligned() and it.place == .baseline) {
                first_group = true;
                ln.ascent = @max(ln.ascent, it.ascent);
                ln.descent = @max(ln.descent, it.descent);
            } else if (it.aligned()) {
                last_group = true;
                ln.last_ascent = @max(ln.last_ascent, it.ascent);
                ln.last_descent = @max(ln.last_descent, it.descent);
            } else {
                thickest = @max(thickest, it.outerCross());
            }
        }
        if (first_group) thickest = @max(thickest, ln.ascent +| ln.descent);
        if (last_group) thickest = @max(thickest, ln.last_ascent +| ln.last_descent);
        ln.cross = thickest;
    }
}

/// The lines' thicknesses settled (§9.4 steps 8 and 15): a single line
/// as thick as the container where that is known, held in by its least
/// and greatest sizes where not; `align-content: stretch` sharing out
/// what the lines leave. The answer is the container's content size
/// across.
fn settleLines(f: *Flex) i32 {
    const lines = f.lines.items();
    const known = f.crossSize();
    if (lines.len == 0) return known orelse held(f, 0);
    if (!f.axes.wraps) {
        lines[0].cross = known orelse held(f, lines[0].cross);
        return lines[0].cross;
    }
    var sum: i32 = f.gap_cross *| @as(i32, @intCast(lines.len -| 1));
    for (lines) |ln| sum +|= ln.cross;
    const inner = known orelse held(f, sum);
    const ac = f.box.style.box.align_content;
    if ((ac == .normal or ac == .stretch) and inner > sum) {
        const each = @divTrunc(inner -| sum, @as(i32, @intCast(lines.len)));
        for (lines) |*ln| ln.cross +|= each;
    }
    return inner;
}

/// A content size across held in by the container's least and greatest
/// heights, a row's; a column's width is known.
fn held(f: *const Flex, v: i32) i32 {
    if (!f.axes.horizontal) return v;
    var used = v;
    if (f.most) |m| used = @min(used, m);
    return @max(used, f.least);
}

/// The items that stretch laid out again as thick as their lines (§9.4
/// step 11), a size their content takes percentages of.
fn stretchItems(f: *Flex) Error!void {
    const axes = f.axes;
    for (f.lines.items()) |ln| {
        const items = f.items.items()[ln.first..][0..ln.count];
        for (items) |*it| {
            if (!stretches(it.*) or it.stretched) continue;
            it.stretched = true;
            const want = it.clampCross(@max(0, ln.cross -| it.margin_cross[0] -| it.margin_cross[1] -| it.bp_cross));
            if (axes.horizontal) {
                it.cross = want;
                try layOutItem(f, it, it.target +| it.bp_main, want, true, false);
            } else if (want != it.cross) {
                it.cross = want;
                try layOutItem(f, it, it.cross +| it.bp_cross, it.target, f.percent_height != null or it.main_definite, false);
            }
        }
    }
}

/// Where a line's items go along it as `justify-content` puts them: at
/// the main-start, in the middle, at the main-end.
fn packOf(f: *const Flex, kind: css.AlignKind) Share {
    const axes = f.axes;
    return switch (kind) {
        .flex_start, .flow_start => .start,
        .flex_end, .flow_end => .end,
        .center, .space_around, .space_evenly => .center,
        // The container's own start and end, which a reversed direction
        // turns from the line's.
        .start => if (axes.reversed) .end else .start,
        .end => if (axes.reversed) .start else .end,
        // The page's left and right along a row; along a column, start.
        .left => if (axes.horizontal) (if (axes.mainStart() == left) .start else .end) else (if (axes.reversed) .end else .start),
        .right => if (axes.horizontal) (if (axes.mainStart() == right) .start else .end) else (if (axes.reversed) .end else .start),
        else => .start,
    };
}

/// A container's `justify-content`; a `-webkit-box`'s
/// `-webkit-box-pack` as Blink maps it (1.55): `start` and `end` the
/// box's own along it, reversed with it, `justify` as `space-between`,
/// none safe.
fn justifyOf(box: *const Box) css.Alignment {
    const lay = box.style.layout;
    if (!lay.webkit_box) return lay.justify_content;
    return .{ .kind = switch (lay.webkit_box_pack) {
        .start => .flex_start,
        .end => .flex_end,
        .center => .center,
        .justify => .space_between,
    } };
}

/// A line's items put along it (§9.5): `auto` margins take what is
/// left, else `justify-content` places them.
fn placeAlong(f: *Flex, ln: Line, room: i32) void {
    const items = f.items.items()[ln.first..][0..ln.count];
    const n: i32 = @intCast(ln.count);
    var used: i32 = f.gap_main *| (n -| 1);
    var autos: i32 = 0;
    for (items) |it| {
        used +|= it.outerMain(it.target);
        if (it.auto_main[0]) autos +|= 1;
        if (it.auto_main[1]) autos +|= 1;
    }
    var free = room -| used;
    if (autos > 0) {
        if (free > 0) {
            const each = @divTrunc(free, autos);
            for (items) |*it| {
                if (it.auto_main[0]) it.margin_main[0] +|= each;
                if (it.auto_main[1]) it.margin_main[1] +|= each;
            }
        }
        free = 0;
    }
    const jc = justifyOf(f.box);
    // `safe`: where they overflow, at the container's start.
    const kind: css.AlignKind = if (free < 0 and jc.overflow == .safe) .start else jc.kind;
    var offset: i32 = switch (packOf(f, kind)) {
        .start => 0,
        .center => @divTrunc(free, 2),
        .end => free,
    };
    var between: i32 = 0;
    switch (kind) {
        .space_between => {
            offset = 0;
            if (free > 0 and n > 1) between = @divTrunc(free, n -| 1);
        },
        .space_around => if (free > 0) {
            between = @divTrunc(free, n);
            offset = @divTrunc(free, 2 *| n);
        },
        .space_evenly => if (free > 0) {
            between = @divTrunc(free, n +| 1);
            offset = between;
        },
        else => {},
    }
    var at = offset;
    for (items) |*it| {
        it.main_at = at;
        at +|= it.outerMain(it.target) +| f.gap_main +| between;
    }
}

/// A line's items put across it (§9.6): `auto` margins take what is
/// left, else `align-self` places them.
fn placeAcross(f: *Flex, ln: Line) void {
    const items = f.items.items()[ln.first..][0..ln.count];
    for (items) |*it| {
        const free = ln.cross -| it.outerCross();
        if (it.auto_cross[0] or it.auto_cross[1]) {
            if (free > 0) {
                if (it.auto_cross[0] and it.auto_cross[1]) {
                    const half = @divTrunc(free, 2);
                    it.margin_cross[0] +|= half;
                    it.margin_cross[1] +|= half;
                } else if (it.auto_cross[0]) {
                    it.margin_cross[0] +|= free;
                } else {
                    it.margin_cross[1] +|= free;
                }
            }
            it.cross_at = 0;
            continue;
        }
        // `safe`: where it overflows, at the container's start across.
        const at: Place = if (free < 0 and it.safe) (if (f.axes.wrap_reverse) .end else .start) else it.place;
        it.cross_at = switch (at) {
            .start, .stretch => 0,
            .end => free,
            .center => @divTrunc(free, 2),
            .baseline => ln.ascent -| it.ascent,
            .last_baseline => ln.cross -| ln.last_descent -| it.ascent,
        };
    }
}

/// The lines put across the container (`align-content`), then every
/// item where it goes: its border box placed in the container's border
/// box, its margins as they are used.
fn place(f: *Flex, content_main: i32, inner_cross: i32) void {
    const axes = f.axes;
    const lines = f.lines.items();
    const n: i32 = @intCast(lines.len);
    var sum: i32 = f.gap_cross *| @max(0, n -| 1);
    for (lines) |ln| sum +|= ln.cross;
    const free = inner_cross -| sum;
    var offset: i32 = 0;
    var between: i32 = 0;
    if (axes.wraps and n > 0) {
        // `start` and `end` are the container's own sides across, which
        // `wrap-reverse` turns from the lines'.
        const turned = axes.wrap_reverse;
        // `safe` lines that overflow put at the start (css.library 1.8).
        const safe = f.box.style.layout.align_content_overflow == .safe;
        const ac: css.AlignContent = if (free < 0 and safe) .start else f.box.style.box.align_content;
        switch (ac) {
            .flex_end, .flow_end => offset = free,
            .end => offset = if (turned) 0 else free,
            .start => offset = if (turned) free else 0,
            .center => offset = @divTrunc(free, 2),
            .space_between => {
                if (free > 0 and n > 1) between = @divTrunc(free, n -| 1);
            },
            .space_around => {
                if (free > 0) {
                    between = @divTrunc(free, n);
                    offset = @divTrunc(free, 2 *| n);
                } else offset = @divTrunc(free, 2);
            },
            .space_evenly => {
                if (free > 0) {
                    between = @divTrunc(free, n +| 1);
                    offset = between;
                } else offset = @divTrunc(free, 2);
            },
            else => {},
        }
    }
    var at = offset;
    for (lines) |*ln| {
        ln.cross_at = at;
        at +|= ln.cross +| f.gap_cross +| between;
    }

    const box = f.box;
    const x0 = box.border[left] +| box.padding[left];
    const y0 = box.border[top] +| box.padding[top];
    const ms = axes.mainStart();
    const cs = axes.crossStart();
    for (lines) |ln| {
        for (f.items.items()[ln.first..][0..ln.count]) |*it| {
            const c = it.box;
            c.margin[ms] = it.margin_main[0];
            c.margin[opposite(ms)] = it.margin_main[1];
            c.margin[cs] = it.margin_cross[0];
            c.margin[opposite(cs)] = it.margin_cross[1];
            const main_outer = it.outerMain(it.target);
            const cross_outer = it.outerCross();
            const along = if (axes.main_reverse) content_main -| it.main_at -| main_outer else it.main_at;
            const at_line = ln.cross_at +| it.cross_at;
            const across = if (axes.cross_reverse) inner_cross -| at_line -| cross_outer else at_line;
            if (axes.horizontal) {
                c.x = x0 +| along +| c.margin[left];
                c.y = y0 +| across +| c.margin[top];
            } else {
                c.x = x0 +| across +| c.margin[left];
                c.y = y0 +| along +| c.margin[top];
            }
            // Moved where it is positioned relatively.
            if (c.flags.positioned and c.style.layout.position == .relative) {
                const d = position.relative(f.l, c, f.width, f.percent_height, axes.rtl);
                c.x +|= d[0];
                c.y +|= d[1];
            }
        }
    }
}

/// The rules in its gaps (`gaps.zig`, since 1.72): from its lines and
/// its items' margin boxes in them.
noinline fn decorateGaps(f: *Flex, content_main: i32, inner_cross: i32) Error!void {
    const l = f.l;
    const box = f.box;
    box.gap_rules = &.{};
    if (!l.gaps or !gaps_mod.any(box.style)) return;
    const memory = l.memory;
    const lines = memory.alloc(gaps_mod.FlexLine, f.lines.len) orelse return error.OutOfMemory;
    defer memory.free(gaps_mod.FlexLine, lines);
    for (f.lines.items(), lines) |ln, *out| out.* = .{ .cross = .{ ln.cross_at, ln.cross_at +| ln.cross }, .first = ln.first, .count = ln.count };
    const items = memory.alloc(gaps_mod.FlexItem, f.items.len) orelse return error.OutOfMemory;
    defer memory.free(gaps_mod.FlexItem, items);
    for (f.items.items(), items) |it, *out| out.* = .{ it.main_at, it.main_at +| it.outerMain(it.target) };
    const axes = f.axes;
    const frame: gaps_mod.FlexFrame = .{
        .horizontal = axes.horizontal,
        .main_reverse = axes.main_reverse,
        .cross_reverse = axes.cross_reverse,
        .main = content_main,
        .cross = inner_cross,
        .x0 = box.border[left] +| box.padding[left],
        .y0 = box.border[top] +| box.padding[top],
        .rtl = axes.rtl,
    };
    try gaps_mod.ofFlex(l, box, lines, items, frame);
    // In a multi-column container's flow: kept for its rules where a
    // break goes through it (`gaps.ofFlexBroken`).
    if (box.gap_rules.len > 0 and l.gap_grids != null) {
        const boxes = memory.alloc(*Box, f.items.len) orelse return error.OutOfMemory;
        defer memory.free(*Box, boxes);
        for (f.items.items(), boxes) |it, *out| out.* = it.box;
        try gaps_mod.planFlex(l, box, lines, items, boxes, frame);
    }
}

/// The container's baselines (§8.5), as Blink has them: its first
/// line's items' that align by their first baselines - else by their
/// last -, else its first item's; its last line's that align by their
/// last - else by their first -, else its last item's: an item's border
/// box's bottom where it has none. Its first line and item are the ones
/// it shows first - its last line first for `wrap-reverse`, a line's
/// last item first for a reversed direction -, and its last the ones it
/// shows last. A column's are those items' always: its items' baselines
/// are not the ones they align by. One an item has not is made up of its
/// border box (`box.madeUpBaseline`: its middle in a column set on its
/// middle line, since 1.38).
fn baselines(f: *Flex) void {
    const box = f.box;
    box.first_baseline = null;
    box.last_baseline = null;
    const lines = f.lines.items();
    if (lines.len == 0) return;
    const items = f.items.items();
    const axes = f.axes;
    const shown_first = lines[if (axes.wrap_reverse) lines.len -| 1 else 0];
    const first_line = items[shown_first.first..][0..shown_first.count];
    box.first_baseline = if (alignedBy(f, first_line, .baseline) orelse alignedBy(f, first_line, .last_baseline)) |at|
        at
    else fallback: {
        const it = first_line[if (axes.reversed) first_line.len -| 1 else 0];
        break :fallback it.box.y +| (it.box.first_baseline orelse box_mod.madeUpBaseline(box, it.box));
    };
    const shown_last = lines[if (axes.wrap_reverse) 0 else lines.len -| 1];
    const last_line = items[shown_last.first..][0..shown_last.count];
    box.last_baseline = if (alignedBy(f, last_line, .last_baseline) orelse alignedBy(f, last_line, .baseline)) |at|
        at
    else fallback: {
        const it = last_line[if (axes.reversed) 0 else last_line.len -| 1];
        break :fallback it.box.y +| (it.box.last_baseline orelse box_mod.madeUpBaseline(box, it.box));
    };
}

/// Where in the container the baseline is of the first item on a row's
/// line `line` that aligns by baselines as `by` says - the baseline it
/// aligns by -; null where none does, or the container is a column.
fn alignedBy(f: *const Flex, line: []const Item, by: Place) ?i32 {
    if (!f.axes.horizontal) return null;
    for (line) |it| {
        if (!it.aligned() or it.place != by) continue;
        const b = if (by == .baseline) it.box.first_baseline else it.box.last_baseline;
        return it.box.y +| (b orelse box_mod.madeUpBaseline(f.box, it.box));
    }
    return null;
}

/// The boxes positioned absolutely among the items put aside for their
/// containing blocks, their static position the container's content box
/// and where in it the container's only item would go (§4.1).
fn waitAbsolute(f: *Flex, content_main: i32, inner_cross: i32) Error!void {
    const box = f.box;
    const axes = f.axes;
    const x0 = box.border[left] +| box.padding[left];
    const y0 = box.border[top] +| box.padding[top];
    const jc = justifyOf(box);
    var along = packOf(f, jc.kind);
    if (axes.main_reverse) along = flip(along);
    // Where one that overflows goes, `safe`: at the container's own
    // start along each axis - safe as its own `justify-self` says along
    // the main axis, its own `align-self` across, the container's
    // alignment's `safe` counting for nothing there (as Chrome 158 has
    // it).
    const start_main: Share = if (axes.horizontal and axes.rtl) .end else .start;
    const start_cross: Share = if (!axes.horizontal and axes.rtl) .end else .start;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (!c.out.absolutely()) continue;
        try position.wait(f.l, c, box, x0, y0);
        const a = alignOf(f, c);
        var across: Share = switch (a.place) {
            .end => .end,
            .center => .center,
            else => .start,
        };
        if (axes.cross_reverse) across = flip(across);
        // Alone, it has no baseline to share: at the container's own
        // start across, or its end for the last.
        if (a.place == .baseline) across = start_cross;
        if (a.place == .last_baseline) across = flip(start_cross);
        const own = c.style.layout;
        const safe_main: ?Share = if (own.justify_self.overflow == .safe) start_main else null;
        const safe_cross: ?Share = if (own.align_self.overflow == .safe) start_cross else null;
        const w = &f.l.waiting.items()[f.l.waiting.len -| 1];
        w.area = .{
            .width = if (axes.horizontal) content_main else inner_cross,
            .height = if (axes.horizontal) inner_cross else content_main,
            .across = if (axes.horizontal) along else across,
            .down = if (axes.horizontal) across else along,
            .safe_across = if (axes.horizontal) safe_main else safe_cross,
            .safe_down = if (axes.horizontal) safe_cross else safe_main,
        };
    }
}

/// Whether a flex container's scroll origin is at its right and at its
/// bottom, as Chrome 158 has it (since 1.55): where its content starts
/// there - its main axis's start in a row, its cross axis's in a column,
/// and the other way about down -: `row-reverse` left to right, `row`
/// right to left, a column's `wrap-reverse` left to right; down
/// `column-reverse` and a row's `wrap-reverse`; a reversed
/// `-webkit-box`'s too. What it holds reaches past that side as far as
/// one may scroll, past the other side nowhere.
pub fn scrollFlips(box: *const Box) [2]bool {
    const st = box.style;
    const axes = Axes.of(st, st.text.direction == .rtl);
    const x = if (axes.horizontal) axes.main_reverse else axes.cross_reverse;
    const y = if (axes.horizontal) axes.cross_reverse else axes.main_reverse;
    return .{ x, y };
}

/// How far up what a flex container `box` holds reaches, its border box
/// at `y`, of `least`: its items' margin boxes, and the boxes in them
/// as `flow.overflowOf` counts them; not the boxes positioned in a
/// block outside it, which do not scroll with it (since 1.55).
pub fn topmostInside(box: *const Box, y: i32, least: i32) i32 {
    var most_up = least;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .text or c.kind == .line_break) continue;
        if (c.out.absolutely() and !scrollsWith(box, c)) continue;
        most_up = topmostOf(c, y +| c.y, most_up);
        if (c.out == .none) most_up = @min(most_up, y +| c.y -| c.margin[top]);
    }
    return most_up;
}

/// How far up what `box` draws reaches, its border box at `y`: its
/// border box, its lines and what it holds - not past a box that
/// scrolls it or cuts it off down, nor what is fixed to the viewport.
fn topmostOf(box: *const Box, y: i32, least: i32) i32 {
    var most_up = @min(least, y);
    if (box.flags.clamped or box.flags.skipped or box_mod.containOf(box) & css.CSSCN_LAYOUT != 0) return most_up;
    if (box.flags.scrolls) return most_up;
    if (box.flags.clips and (box_mod.containOf(box) & css.CSSCN_PAINT != 0 or box.style.box.overflow_y == .clip)) return most_up;
    if (box.lines) |ls| {
        const cy = y +| box.border[top] +| box.padding[top];
        for (ls.lines) |ln| {
            if (ln.count > 0) most_up = @min(most_up, cy +| ln.top);
        }
    }
    return topmostChildren(box, y, most_up);
}

fn topmostChildren(box: *const Box, y: i32, least: i32) i32 {
    var most_up = least;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => {},
            .@"inline" => most_up = topmostChildren(c, y, most_up),
            .block, .inline_block => if (c.out != .fixed) {
                most_up = topmostOf(c, y +| c.y, most_up);
            },
        }
    }
    return most_up;
}

/// Whether a box positioned absolutely in `container` scrolls with it:
/// its containing block is `container` or in it.
fn scrollsWith(container: *const Box, c: *const Box) bool {
    var at = position.containingBlockOf(c);
    while (at) |a| : (at = a.parent) {
        if (a == container) return true;
    }
    return false;
}

/// What a flex container holds moved down by `dy`, for its scroll origin
/// to be at its bottom (`scrollFlips`; since 1.55): its items, and the
/// boxes positioned absolutely that scroll with it.
pub fn moveDown(box: *Box, dy: i32) void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .text or c.kind == .line_break) continue;
        if (c.out.absolutely() and !scrollsWith(box, c)) continue;
        c.y +|= dy;
    }
}

fn flip(s: Share) Share {
    return switch (s) {
        .start => .end,
        .center => .center,
        .end => .start,
    };
}

/// A flex container's least and greatest content widths (§9.9): a row's
/// items' side by side - their largest least width where it wraps -, a
/// column's largest.
pub fn intrinsic(l: *Layout, box: *Box) Error!Sizes {
    const st = box.style;
    const axes = Axes.of(st, st.text.direction == .rtl);
    var s = Sizes{};
    const gap = if (axes.horizontal) gapOf(l, st.layout.column_gap, 0) else 0;
    var count: i32 = 0;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.out.absolutely() or c.kind != .block) continue;
        const contribution = try flow.contributionOf(l, c);
        if (axes.horizontal) {
            if (count > 0) {
                s.max +|= gap;
                if (!axes.wraps) s.min +|= gap;
            }
            s.max +|= contribution.max;
            if (axes.wraps) s.min = @max(s.min, contribution.min) else s.min +|= contribution.min;
        } else {
            s.min = @max(s.min, contribution.min);
            s.max = @max(s.max, contribution.max);
        }
        count +|= 1;
    }
    return s;
}
