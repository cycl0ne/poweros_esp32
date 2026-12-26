// SPDX-License-Identifier: MIT
//! Tables laid out (CSS 2's chapter 17, CSS Tables 3), as Blink's
//! TablesNG lays them out.
//!
//! **The grid.** A table box's row groups are taken in the order they
//! are shown - its first header group first, its first footer group
//! last, the others as they come -, each row's cells put in the first
//! slots no cell above holds, spanning the columns their `colspan` and
//! the rows their `rowspan` say (HTML's, on a `td` or a `th`; a
//! `rowspan` of 0, and one past its row group, to that group's end). It
//! has as many columns as its cells reach, or as its columns and column
//! groups say (a `<col>`'s and a `<colgroup>`'s `span`), whichever is
//! more.
//!
//! **Widths.** Each column has a least and a greatest width - those of
//! the cells that span it alone, their content's and their own `width`,
//! and what its column says - and a percentage, a column of a set width
//! keeping to it; a cell that spans more shares its widths out over
//! them, by the guesses below, and its percentage over those that have
//! none, by their greatest widths. A column no cell begins in takes
//! nothing of what is shared out. The table's least width is theirs
//! added up; its greatest that, or as wide as the percentages ask -
//! as wide as a column of a percentage must be for its greatest width
//! to be that much of the whole, and the columns without for theirs to
//! be what is left -, with its borders, paddings and border spacing. An
//! `auto` table is as wide as the room, within those two; one of a set
//! width that, or its least width where that is more; a caption makes
//! it as wide as its least width at least. The width is shared out over
//! the columns by CSS Tables 3's guesses: their least widths; the
//! columns of a percentage that much of the whole; the columns of a set
//! width that width; the others their greatest; past that, the `auto`
//! columns grow by their greatest widths, else those of a set width,
//! else those of a percentage. Between two guesses, each column grows
//! by what it differs between them. `table-layout: fixed`, in a table
//! of a set width, takes the widths of its columns and of its first
//! row's cells alone, and shares what is left out equally.
//!
//! **Heights.** Each cell is laid out as wide as its columns, and a row
//! is as high as its cells that span it alone, and as its own `height`,
//! the cells' baselines (`vertical-align: baseline`, a cell's first
//! line's, else the bottom of its content where it holds any) lined up. A cell that spans rows gives them what it needs
//! more, and a table of a set height gives what is left over to its
//! rows, by Blink's ways (`distribute`). A cell is then as high as its
//! rows, its content put at its top, its middle, its bottom or on its
//! row's baseline.
//!
//! **Borders.** Separated (`border-collapse: separate`), each cell has
//! its own, `border-spacing` between the cells and around them; a row,
//! a row group, a column has none. Collapsed, the borders of the cells,
//! rows, row groups, columns, column groups and the table that meet on
//! an edge of the grid make one (CSS 2's 17.6.2.1): `hidden` hides it,
//! else the widest, else by its style, else the cell's over the row's,
//! the row group's, the column's, the column group's and the table's,
//! the one to the left or above over the other. Half of it is in the
//! box on either side; the table's border is half of those on its
//! edges - its left and right of its first row's -, its padding none.
//!
//! A table's wrapper holds its captions, above or below it as their
//! `caption-side` says, as wide as the table. The table's baseline is
//! its first row's: that of its cells on the baseline that have a line,
//! else the bottom of a cell's content, else its top (Blink's).
//! A MathML table's (`<mtable>`, since 1.53) is its middle on the math
//! axis of its font.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const position = @import("position.zig");
const frame_mod = @import("frame.zig");
const hints = @import("hints.zig");
const math_layout = @import("math/layout.zig");

const Box = box_mod.Box;
const Border = box_mod.Border;
const Layout = flow.Layout;
const Error = flow.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// The most columns a table has: those past it are not laid out.
const most_columns: u32 = 10000;
/// What a width that grows without end is held to: a table whose
/// percentages add up to all of it (Blink's `kTableMaxInlineSize`).
pub const most_width: i32 = 1000000 *| seam.unit;

const Column = struct {
    /// Its least and greatest widths; null where nothing has said them.
    min: ?i32 = null,
    max: ?i32 = null,
    percent: ?f32 = null,
    /// What a cell of a percentage in a fixed table has around its
    /// content: the percentage is of its content box (Blink's
    /// `percent_border_padding`).
    percent_bp: i32 = 0,
    /// A width is set for it.
    constrained: bool = false,
    /// No cell begins in it and it has no width: it takes nothing of
    /// what is shared out, nor room nor spacing (Blink's mergeable
    /// columns).
    mergeable: bool = true,
    collapsed: bool = false,
    /// What it is given of the table's width.
    share: i32 = 0,
    /// Its place and width across the table's border box, as `place`
    /// put it: none for one that takes no room.
    width: i32 = 0,
    x: i32 = 0,
    /// It takes no room: empty, or collapsed.
    hidden: bool = false,
    box: ?*Box = null,
    group: ?*Box = null,

    fn least(c: Column) i32 {
        return c.min orelse 0;
    }

    fn most(c: Column) i32 {
        return c.max orelse 0;
    }

    /// Its percentage of `whole`, with its cells' borders and paddings,
    /// its least width at least.
    fn percentOf(c: Column, whole: i32) i32 {
        return @max(c.least(), flow.percentOf(c.percent.?, whole) +| c.percent_bp);
    }

    /// A cell's widths taken in: Blink's `Column::Encompass`.
    fn encompass(c: *Column, w: Widths) void {
        if (c.min) |m| {
            if (m < w.min) c.min = w.min;
            if (c.constrained) {
                if (w.constrained) {
                    if (c.most() < w.max) c.max = w.max;
                } else if (c.most() < c.least()) c.max = c.min;
            } else if (w.constrained) {
                c.max = w.max;
            } else if (c.most() < w.max) c.max = w.max;
        } else {
            c.min = w.min;
            c.max = w.max;
        }
        if (w.percent) |p| c.percent = @max(c.percent orelse 0, p);
        c.percent_bp = @max(c.percent_bp, w.percent_bp);
        c.constrained = c.constrained or w.constrained;
    }
};

/// A cell's or a column's widths, its borders and paddings in them.
const Widths = struct {
    min: i32 = 0,
    max: i32 = 0,
    percent: ?f32 = null,
    percent_bp: i32 = 0,
    constrained: bool = false,
};

const Row = struct {
    box: *Box,
    group: *Box,
    height: i32 = 0,
    /// Its cells' baseline, from its top, where a cell with a line or
    /// any content is on it, and how far they reach below it.
    baseline: ?i32 = null,
    descent: ?i32 = null,
    /// Where no cell is on it: the least that a cell has below its
    /// content, its baseline that far above its bottom (Blink's
    /// `RowBaselineTabulator`).
    fallback: ?i32 = null,
    percent: ?f32 = null,
    constrained: bool = false,
    /// A cell spanning rows begins in it.
    rowspan_start: bool = false,
    collapsed: bool = false,
    y: i32 = 0,
};

/// The boxes positioned in a table's row groups and rows that are their
/// containing blocks - those positioned, transformed -, waiting since
/// `mark`: laid out once the table is, those of the rows first (since
/// html.library 1.75; left unlaid before).
pub fn layOutPartsWaiting(l: *Layout, wrapper: *Box, mark: usize) Error!void {
    if (l.waiting.len <= mark) return;
    var group = tableOf(wrapper).first;
    while (group) |gb| : (group = gb.next) {
        if (gb.part != .row_group) continue;
        var row = gb.first;
        while (row) |rb| : (row = rb.next) {
            if (rb.part == .row) try position.layOutWaiting(l, rb, mark, false);
        }
        try position.layOutWaiting(l, gb, mark, false);
    }
}

/// An inline block's last baseline where tables give it none, as Blink
/// finds it (`BaselineAlgorithmType::kInlineBlock`, Chrome 159): its last
/// line's, else that of its last block in the flow with one, a block
/// that holds blocks looked into so - through the blocks that begin
/// formatting contexts of their own too -, but no table's. `kept` for
/// one that holds no table on that way: the baseline it has
/// (`Box.last_baseline`). Since html.library 1.75.
pub fn inlineBlockBaseline(box: *const Box, kept: ?i32) ?i32 {
    if (!holdsTableAtEnd(box)) return kept;
    var found: ?i32 = null;
    var c = box.first;
    while (c) |x| : (c = x.next) {
        if (x.kind != .block or x.out != .none or x.flags.spanner or x.part == .wrapper) continue;
        if (box_mod.scrollsAlong(x.style.box.overflow_x) or box_mod.scrollsAlong(x.style.box.overflow_y)) {
            found = x.y +| x.height +| x.margin[bottom];
        } else if (lookedInto(x) and x.frame.vertical() == box.frame.vertical()) {
            if (inlineBlockBaseline(x, x.last_baseline)) |v| found = x.y +| v;
        } else if (x.last_baseline) |v| found = x.y +| v;
    }
    return found;
}

/// A block in the flow `inlineBlockBaseline` looks into: one that holds
/// blocks or lines, not a table, a field, a picture, MathML, a flex or
/// grid container, a multi-column one.
fn lookedInto(x: *const Box) bool {
    return x.part == .none and x.field == .none and !x.flags.replaced and x.math == .none and !x.flags.multicol and !box_mod.holdsItems(x);
}

/// Whether the last block in the flow inside `box`, or inside that
/// one's last, and so on, is a table: one `inlineBlockBaseline` passes.
fn holdsTableAtEnd(box: *const Box) bool {
    if (box.lines != null) return false;
    var last: ?*const Box = null;
    var c = box.first;
    while (c) |x| : (c = x.next) {
        if (x.kind != .block or x.out != .none or x.flags.spanner) continue;
        last = x;
    }
    const x = last orelse return false;
    if (x.part == .wrapper) return true;
    if (!lookedInto(x) or box_mod.scrollsAlong(x.style.box.overflow_x) or box_mod.scrollsAlong(x.style.box.overflow_y)) return false;
    return holdsTableAtEnd(x);
}

/// Where a row's baseline is in its table: its cells' on it, else the
/// bottom of a cell's content, else its top.
fn rowBaseline(r: Row) i32 {
    return r.y +| (r.baseline orelse if (r.fallback) |f| @max(0, r.height -| f) else 0);
}

const Slot = struct {
    box: *Box,
    row: u32,
    column: u32,
    rows: u32,
    columns: u32,
    widths: Widths = .{},
    /// What it needs down - its content's height or its own, the larger
    /// -, its content's own height, and its baseline, from its top.
    height: i32 = 0,
    natural: i32 = 0,
    baseline: i32 = 0,
    on_baseline: bool = true,
    /// Its border-box height as its own `height` sets it.
    set: ?i32 = null,
    /// It is on its row's baseline, and has a line to put it, or content
    /// to put it at the bottom of.
    lined: bool = false,
};

/// The four sides of a box's borders as the collapsing model sees them.
const Candidate = struct {
    width: i32 = 0,
    style: css.BorderStyle = .none,
    colour: u32 = 0,
    /// Table 0, column group 1, column 2, row group 3, row 4, cell 5.
    rank: u8 = 0,
    /// The box's place in the order Blink collapses them in (`orderOf`).
    order: u32 = 0,
};

/// A box's place in the order Blink collapses the borders in, the cells
/// first: its rank's, then its `index` among those of its rank.
fn orderOf(rank: u8, index: usize) u32 {
    return (@as(u32, 5 - rank) << 24) | @as(u32, @intCast(@min(index, 0xFFFFFF)));
}

/// The order of styles where two borders are as wide (CSS 2's
/// 17.6.2.1).
fn stylePriority(s: css.BorderStyle) u8 {
    return switch (s) {
        .double => 8,
        .solid => 7,
        .dashed => 6,
        .dotted => 5,
        .ridge => 4,
        .outset => 3,
        .groove => 2,
        .inset => 1,
        .none, .hidden => 0,
    };
}

/// Whether `a` wins over `b`, which was there first.
fn beats(a: Candidate, b: Candidate) bool {
    if (b.style == .hidden) return false;
    if (a.style == .hidden) return true;
    if (a.style == .none) return false;
    if (b.style == .none) return true;
    if (a.width != b.width) return a.width > b.width;
    if (a.style != b.style) return stylePriority(a.style) > stylePriority(b.style);
    return a.rank > b.rank;
}

/// A box's border on side `side` as a candidate for the edge there: its
/// `inset` as `ridge` and its `outset` as `groove`, as CSS 2's 17.6.2
/// collapses them and Blink draws them (since 1.55).
fn candidateOf(box: *const Box, side: usize, rank: u8, index: usize) Candidate {
    if (box.flags.anonymous) return .{ .rank = rank, .order = orderOf(rank, index) };
    const e = box.style.edges;
    const s: css.BorderStyle = switch (e.border_style[side]) {
        .inset => .ridge,
        .outset => .groove,
        else => |k| k,
    };
    return .{
        .width = if (s == .none or s == .hidden) 0 else seam.fromPx(e.border_width[side]),
        .style = s,
        .colour = colourOf(box.style, e.border_color[side]),
        .rank = rank,
        .order = orderOf(rank, index),
    };
}

fn colourOf(style: *const css.Style, c: css.Colour) u32 {
    return if (c.current) style.text.color.argb else c.argb;
}

/// The physical sides a table's columns start and end at: left and
/// right, the other way round where it reads right to left (since 1.55).
fn startSides(t: *const Box) [2]usize {
    return if (t.style.text.direction == .rtl) .{ right, left } else .{ left, right };
}

/// The part of a collapsed border of width `w` before its line - above
/// it, or on the start side of an edge down -, and after it.
fn upper(w: i32) i32 {
    return w -| @divTrunc(w, 2);
}

fn lower(w: i32) i32 {
    return @divTrunc(w, 2);
}

fn mulDiv(a: i32, b: i32, c: i32) i32 {
    if (c == 0) return 0;
    const q = @divTrunc(@as(i64, a) *| b, c);
    return @intCast(std.math.clamp(q, -@as(i64, most_width), @as(i64, most_width)));
}

/// A cell's `colspan` and `rowspan` (HTML's; 0 rows for to the end of
/// its row group) - an `<mtd>`'s `columnspan` and `rowspan`, read as
/// Chrome reads a `<td>`'s (since 1.53) -; 1 and 1 for any other cell.
fn spanOf(cell: *const Box) [2]u32 {
    if (cell.flags.anonymous or cell.pseudo != .none) return .{ 1, 1 };
    const node = cell.node orelse return .{ 1, 1 };
    const tag = tree.tagIn(node);
    const mtd = tree.isNamed(node, tree.NS_MATHML, "mtd");
    if (tag != .td and tag != .th and !mtd) return .{ 1, 1 };
    var columns: u32 = 1;
    var rows: u32 = 1;
    if (tree.attributeValue(node, if (mtd) "columnspan" else "colspan")) |v| {
        if (hints.nonNegative(v)) |n| columns = if (n == 0) 1 else @min(n, 1000);
    }
    if (tree.attributeValue(node, "rowspan")) |v| {
        if (hints.nonNegative(v)) |n| rows = @min(n, 65534);
    }
    return .{ columns, rows };
}

/// A `<col>`'s or a `<colgroup>`'s `span`: the columns it is.
fn columnSpan(box: *const Box) u32 {
    if (box.flags.anonymous or box.pseudo != .none) return 1;
    const node = box.node orelse return 1;
    const tag = tree.tagIn(node);
    if (tag != .col and tag != .colgroup) return 1;
    const v = tree.attributeValue(node, "span") orelse return 1;
    const n = hints.nonNegative(v) orelse return 1;
    return if (n == 0) 1 else @min(n, 1000);
}

/// A width as a border-box length, where it is one: a length, or a
/// calculation of no percentage.
fn fixedOf(l: *Layout, size: css.Size, bp: i32, box_sizing: css.BoxSizing) ?i32 {
    if (size.kind != .length_percentage) return null;
    if (size.value.kind != .length) return null;
    const v = l.length(size.value, 0);
    return if (box_sizing == .border_box) @max(v, bp) else v +| bp;
}

/// A size with a percentage in it as its contribution has it: the
/// percentages of nothing (CSS Sizing 3's 5.2.1, for a least size).
fn percentOfNothing(l: *Layout, size: css.Size, bp: i32, box_sizing: css.BoxSizing) ?i32 {
    if (size.kind != .length_percentage) return null;
    const v = l.length(size.value, 0);
    return if (box_sizing == .border_box) @max(v, bp) else v +| bp;
}

fn percentIn(size: css.Size) ?f32 {
    if (size.kind != .length_percentage or size.value.kind != .percentage) return null;
    const p = size.value.percent;
    return if (p > 0) p else null;
}

/// What a column's or a column group's style says of its width: a
/// length, no less than a `min-width` that is one - its `max-width`
/// not looked at, as Blink's `CreateColumn` has it (since 1.75) -, and
/// that least width, which holds where it has no width; a percentage,
/// held to a percentage `max-width`.
fn widthsOf(l: *Layout, style: *const css.Style) struct { width: ?i32 = null, min: ?i32 = null, percent: ?f32 = null } {
    const b = style.box;
    var w = fixedOf(l, b.width, 0, .content_box);
    const min = fixedOf(l, b.min_width, 0, .content_box);
    if (w) |v| {
        if (min) |least| w = @max(v, least);
    }
    var percent = percentIn(b.width);
    if (percent) |p| {
        if (percentIn(b.max_width)) |most| percent = @min(p, most);
    }
    return .{ .width = w, .min = if (min) |v| (if (v > 0) v else null) else null, .percent = percent };
}

/// The table box a wrapper holds.
pub fn tableOf(wrapper: *const Box) *Box {
    var c = wrapper.first;
    while (c) |x| : (c = x.next) {
        if (x.part == .table) return x;
    }
    unreachable;
}

const Grid = struct {
    l: *Layout,
    table: *Box,
    collapse: bool,
    fixed: bool,
    /// Its columns' percentages make its greatest width (`minMax`): not
    /// where it is `width: max-content`, nor, measured, in a cell, a flex
    /// or a grid container (Blink's `AllowColumnPercentages`, since 1.73).
    percents: bool = true,
    /// Across and down; none where borders collapse.
    spacing: [2]i32 = .{ 0, 0 },
    columns: List(Column) = .{},
    rows: List(Row) = .{},
    cells: List(Slot) = .{},
    /// The row groups, in the order they are shown.
    groups: List(*Box) = .{},
    /// The collapsed borders: `across[r * columns + c]` above row `r` in
    /// column `c`, `down[r * (columns + 1) + c]` left of column `c` in
    /// row `r`.
    across: []Candidate = &.{},
    down: []Candidate = &.{},

    fn init(l: *Layout, table: *Box, width: ?i32) Error!Grid {
        const st = table.style;
        const collapse = st.layout.border_collapse == .collapse;
        var g = Grid{
            .l = l,
            .table = table,
            .collapse = collapse,
            .fixed = !table.flags.anonymous and st.layout.table_layout == .fixed and st.box.width.kind != .auto,
        };
        if (!collapse) g.spacing = .{ seam.fromPx(st.layout.border_spacing[0]), seam.fromPx(st.layout.border_spacing[1]) };
        errdefer g.deinit();
        try g.build();
        g.edges(width orelse 0);
        if (collapse) try g.collapseBorders();
        return g;
    }

    fn deinit(g: *Grid) void {
        const m = g.l.memory;
        g.columns.deinit(m);
        g.rows.deinit(m);
        g.cells.deinit(m);
        g.groups.deinit(m);
        m.free(Candidate, g.across);
        m.free(Candidate, g.down);
    }

    fn columnCount(g: *const Grid) u32 {
        return @intCast(g.columns.len);
    }

    fn rowCount(g: *const Grid) u32 {
        return @intCast(g.rows.len);
    }

    /// The row groups in their order, the columns, and the cells in
    /// their slots.
    fn build(g: *Grid) Error!void {
        const m = g.l.memory;
        const t = g.table;
        var header: ?*Box = null;
        var footer: ?*Box = null;
        var c = t.first;
        while (c) |x| : (c = x.next) {
            if (x.part != .row_group or x.flags.anonymous) continue;
            const internal = x.style.box.display.internal;
            if (internal == .table_header_group and header == null) header = x;
            if (internal == .table_footer_group and footer == null) footer = x;
        }
        if (header) |h| try g.groups.append(m, h);
        c = t.first;
        while (c) |x| : (c = x.next) {
            if (x.part == .row_group and x != header and x != footer) try g.groups.append(m, x);
        }
        if (footer) |f| try g.groups.append(m, f);

        // The columns its columns and column groups say.
        c = t.first;
        while (c) |x| : (c = x.next) {
            switch (x.part) {
                .column => try g.addColumns(x, null, columnSpan(x)),
                .column_group => {
                    var any = false;
                    var k = x.first;
                    while (k) |col| : (k = col.next) {
                        if (col.part != .column) continue;
                        any = true;
                        try g.addColumns(col, x, columnSpan(col));
                    }
                    if (!any) try g.addColumns(null, x, columnSpan(x));
                },
                else => {},
            }
        }

        // The cells, each in the first slot free.
        var held: List(u32) = .{};
        defer held.deinit(m);
        var row_index: u32 = 0;
        for (g.groups.items()) |group| {
            var count: u32 = 0;
            var r = group.first;
            while (r) |x| : (r = x.next) {
                if (x.part == .row) count +|= 1;
            }
            const end_row = row_index +| count;
            r = group.first;
            while (r) |row| : (r = row.next) {
                if (row.part != .row) continue;
                try g.rows.append(m, .{ .box = row, .group = group, .collapsed = row.style.text.visibility == .collapse or group.style.text.visibility == .collapse });
                var col: u32 = 0;
                var cell = row.first;
                while (cell) |x| : (cell = x.next) {
                    if (x.part != .cell) continue;
                    while (col < held.len and held.items()[col] > row_index) col +|= 1;
                    if (col >= most_columns) col = most_columns -| 1;
                    const span = spanOf(x);
                    const columns = @min(span[0], most_columns -| col);
                    var rows = if (span[1] == 0) end_row -| row_index else @min(span[1], end_row -| row_index);
                    if (rows == 0) rows = 1;
                    while (held.len < col +| columns) try held.append(m, 0);
                    for (held.items()[col..][0..columns]) |*h| h.* = @max(h.*, row_index +| rows);
                    try g.cells.append(m, .{ .box = x, .row = row_index, .column = col, .rows = rows, .columns = columns });
                    x.cell = .{ .row = row_index, .column = col, .rows = rows, .columns = columns };
                    if (rows > 1) g.rows.items()[row_index].rowspan_start = true;
                    col +|= columns;
                }
                row_index +|= 1;
            }
        }
        while (g.columns.len < held.len) try g.columns.append(m, .{ .mergeable = !g.fixed });
        const cols = g.columns.items();
        if (g.fixed) return;
        // A column a cell begins in takes room - of a cell that spans,
        // the first of its columns not collapsed (Blink's `Encompass`
        // and `EnsureDistributableColumnExists`) -; those past the
        // cells' that take none are no columns.
        for (g.cells.items()) |s| {
            const span = cols[s.column..][0..@min(s.columns, cols.len -| s.column)];
            var which: usize = 0;
            if (span.len > 1) {
                for (span, 0..) |c_, k| {
                    if (!c_.collapsed) {
                        which = k;
                        break;
                    }
                }
            }
            span[which].mergeable = false;
        }
        var count = g.columns.len;
        while (count > held.len and cols[count -| 1].mergeable) count -|= 1;
        g.columns.len = count;
    }

    fn addColumns(g: *Grid, col: ?*Box, group: ?*Box, span: u32) Error!void {
        const m = g.l.memory;
        // A column's width, or its group's where it says none and the
        // table is not fixed (Blink's `ColumnConstraintsBuilder`).
        const from: ?*Box = if (col) |x| (if (x.flags.anonymous) null else x) else group;
        var column = Column{ .box = col, .group = group };
        if (from) |x| {
            var size = widthsOf(g.l, x.style);
            if (size.width == null and col != null and group != null and !g.fixed) size.width = widthsOf(g.l, group.?.style).width;
            if (size.width) |w| {
                column.min = 0;
                column.max = w;
                column.constrained = true;
            }
            if (size.min) |least| column.min = least;
            column.percent = size.percent;
            column.collapsed = x.style.text.visibility == .collapse;
        }
        // One with a width or a percentage of its own is not merged
        // (Blink's `CreateColumn`).
        column.mergeable = !g.fixed and (column.max orelse 0) == 0 and column.percent == null;
        var i: u32 = 0;
        while (i < span and g.columns.len < most_columns) : (i +|= 1) try g.columns.append(m, column);
    }

    /// The edges of the table box and its cells that do not depend on
    /// the collapsed borders: the table's paddings, the cells'.
    fn edges(g: *Grid, width: i32) void {
        const t = g.table;
        flow.resolveEdges(g.l, t, width);
        t.margin = .{ 0, 0, 0, 0 };
        if (g.collapse) t.padding = .{ 0, 0, 0, 0 };
        for (g.cells.items()) |*s| s.box.cell.collapsed = g.collapse;
    }

    // --- collapsed borders ------------------------------------------

    fn acrossAt(g: *Grid, r: u32, c: u32) *Candidate {
        return &g.across[r *| g.columnCount() +| c];
    }

    fn downAt(g: *Grid, r: u32, c: u32) *Candidate {
        return &g.down[r *| (g.columnCount() +| 1) +| c];
    }

    fn take(edge: *Candidate, c: Candidate) void {
        if (beats(c, edge.*)) edge.* = c;
    }

    /// Each edge's border, of all that meet on it: the edges down a
    /// column's inline-start side `left` of it, its right in a table
    /// that reads right to left (since 1.55), so its cells' and its own
    /// start sides are there.
    fn collapseBorders(g: *Grid) Error!void {
        const m = g.l.memory;
        const cols = g.columnCount();
        const rows = g.rowCount();
        g.across = m.alloc(Candidate, (rows +| 1) *| cols) orelse return error.OutOfMemory;
        @memset(g.across, .{});
        g.down = m.alloc(Candidate, rows *| (cols +| 1)) orelse return error.OutOfMemory;
        @memset(g.down, .{});
        if (cols == 0 or rows == 0) return;
        const t = g.table;
        const sides = startSides(t);
        // The table's, on its edges.
        for (0..cols) |c| {
            take(g.acrossAt(0, @intCast(c)), candidateOf(t, top, 0, 0));
            take(g.acrossAt(rows, @intCast(c)), candidateOf(t, bottom, 0, 0));
        }
        for (0..rows) |r| {
            take(g.downAt(@intCast(r), 0), candidateOf(t, sides[0], 0, 0));
            take(g.downAt(@intCast(r), cols), candidateOf(t, sides[1], 0, 0));
        }
        // The column groups' and the columns'.
        var c: u32 = 0;
        while (c < cols) {
            const column = g.columns.items()[c];
            if (column.group) |group| {
                var end = c +| 1;
                while (end < cols and g.columns.items()[end].group == group) end +|= 1;
                g.columnSides(group, c, end, 1, c);
                c = end;
            } else c +|= 1;
        }
        for (g.columns.items(), 0..) |column, i| {
            if (column.box) |box| g.columnSides(box, @intCast(i), @intCast(i +| 1), 2, i);
        }
        // The row groups' and the rows'.
        var r: u32 = 0;
        while (r < rows) {
            const group = g.rows.items()[r].group;
            var end = r +| 1;
            while (end < rows and g.rows.items()[end].group == group) end +|= 1;
            g.rowSides(group, r, end, 3, r);
            r = end;
        }
        for (g.rows.items(), 0..) |row, i| g.rowSides(row.box, @intCast(i), @intCast(i +| 1), 4, i);
        // The cells'.
        for (g.cells.items(), 0..) |s, i| {
            const box = s.box;
            for (s.column..s.column +| s.columns) |x| {
                take(g.acrossAt(s.row, @intCast(x)), candidateOf(box, top, 5, i));
                take(g.acrossAt(s.row +| s.rows, @intCast(x)), candidateOf(box, bottom, 5, i));
            }
            for (s.row..s.row +| s.rows) |y| {
                take(g.downAt(@intCast(y), s.column), candidateOf(box, sides[0], 5, i));
                take(g.downAt(@intCast(y), s.column +| s.columns), candidateOf(box, sides[1], 5, i));
            }
        }
        // None inside a cell that spans.
        for (g.cells.items()) |s| {
            for (s.row +| 1..s.row +| s.rows) |y| {
                for (s.column..s.column +| s.columns) |x| g.acrossAt(@intCast(y), @intCast(x)).* = .{ .style = .hidden };
            }
            for (s.row..s.row +| s.rows) |y| {
                for (s.column +| 1..s.column +| s.columns) |x| g.downAt(@intCast(y), @intCast(x)).* = .{ .style = .hidden };
            }
        }
        // What the table and the cells keep of them: of an edge down, the
        // part before its line on the start side.
        var most_top: i32 = 0;
        var most_bottom: i32 = 0;
        for (0..cols) |x| {
            most_top = @max(most_top, upper(g.acrossAt(0, @intCast(x)).width));
            most_bottom = @max(most_bottom, lower(g.acrossAt(rows, @intCast(x)).width));
        }
        // The start and end sides the largest halves of any row, as
        // Chrome 158 has them (since 1.55; the first row's before).
        t.border = .{ most_top, 0, most_bottom, 0 };
        for (0..rows) |y| {
            t.border[sides[0]] = @max(t.border[sides[0]], upper(g.downAt(@intCast(y), 0).width));
            t.border[sides[1]] = @max(t.border[sides[1]], lower(g.downAt(@intCast(y), cols).width));
        }
        for (g.cells.items()) |s| {
            var b: box_mod.Sides = .{ 0, 0, 0, 0 };
            for (s.column..s.column +| s.columns) |x| {
                b[top] = @max(b[top], lower(g.acrossAt(s.row, @intCast(x)).width));
                b[bottom] = @max(b[bottom], upper(g.acrossAt(s.row +| s.rows, @intCast(x)).width));
            }
            for (s.row..s.row +| s.rows) |y| {
                b[sides[0]] = @max(b[sides[0]], lower(g.downAt(@intCast(y), s.column).width));
                b[sides[1]] = @max(b[sides[1]], upper(g.downAt(@intCast(y), s.column +| s.columns).width));
            }
            s.box.cell.border = b;
            s.box.border = b;
        }
    }

    fn columnSides(g: *Grid, box: *const Box, from: u32, to: u32, rank: u8, index: usize) void {
        const rows = g.rowCount();
        const sides = startSides(g.table);
        for (from..to) |x| {
            take(g.acrossAt(0, @intCast(x)), candidateOf(box, top, rank, index));
            take(g.acrossAt(rows, @intCast(x)), candidateOf(box, bottom, rank, index));
        }
        for (0..rows) |y| {
            take(g.downAt(@intCast(y), from), candidateOf(box, sides[0], rank, index));
            take(g.downAt(@intCast(y), to), candidateOf(box, sides[1], rank, index));
        }
    }

    fn rowSides(g: *Grid, box: *const Box, from: u32, to: u32, rank: u8, index: usize) void {
        const cols = g.columnCount();
        const sides = startSides(g.table);
        for (0..cols) |x| {
            take(g.acrossAt(from, @intCast(x)), candidateOf(box, top, rank, index));
            take(g.acrossAt(to, @intCast(x)), candidateOf(box, bottom, rank, index));
        }
        for (from..to) |y| {
            take(g.downAt(@intCast(y), 0), candidateOf(box, sides[0], rank, index));
            take(g.downAt(@intCast(y), cols), candidateOf(box, sides[1], rank, index));
        }
    }

    // --- widths ------------------------------------------------------

    /// A cell's borders and paddings across, its paddings of a length
    /// alone (a percentage is of a width not known yet).
    fn cellEdges(g: *Grid, cell: *const Box) i32 {
        var v: i32 = 0;
        if (cell.flags.anonymous) return if (g.collapse) cell.cell.border[left] +| cell.cell.border[right] else 0;
        const e = cell.style.edges;
        for ([_]usize{ left, right }) |side| {
            if (e.padding[side].kind == .length) v +|= seam.fromPx(e.padding[side].px);
            if (g.collapse) {
                v +|= cell.cell.border[side];
            } else if (e.border_style[side] != .none and e.border_style[side] != .hidden) {
                v +|= seam.fromPx(e.border_width[side]);
            }
        }
        return v;
    }

    /// What an orthogonal cell's width, least and greatest given take on
    /// top across the table: its borders and paddings along its own lines
    /// - down them in the table's frame -, a collapsed border the table's
    /// across (as Blink's `InlineSizesFromStyle` adds the sums of the
    /// cell's own logical edges: a `horizontal-tb` cell of a `vertical-rl`
    /// table as long as its `height` and its left and right paddings).
    fn crossedEdges(g: *Grid, cell: *const Box) i32 {
        var v: i32 = 0;
        const e = cell.style.edges;
        for ([_]usize{ top, bottom }) |side| {
            if (e.padding[side].kind == .length) v +|= seam.fromPx(e.padding[side].px);
            if (!g.collapse and e.border_style[side] != .none and e.border_style[side] != .hidden) {
                v +|= seam.fromPx(e.border_width[side]);
            }
        }
        if (g.collapse) v +|= cell.cell.border[left] +| cell.cell.border[right];
        return v;
    }

    /// A cell's widths (Blink's `CreateCellInlineConstraint`).
    fn cellWidths(g: *Grid, cell: *Box) Error!Widths {
        const l = g.l;
        const bp_content = g.cellEdges(cell);
        // Its sizes given with its own edges where it is orthogonal.
        const bp = if (!cell.flags.anonymous and frame_mod.crossing(l, cell)) g.crossedEdges(cell) else bp_content;
        if (cell.flags.anonymous) {
            if (g.fixed) return .{};
            const s = try flow.intrinsic(l, cell);
            return .{ .min = s.min +| bp_content, .max = @max(s.min, s.max) +| bp_content };
        }
        const st = cell.style.box;
        const given = fixedOf(l, st.width, bp, st.box_sizing);
        const percent = percentIn(st.width);
        const least = fixedOf(l, st.min_width, bp, st.box_sizing);
        const most = if (st.max_width.kind == .none) null else fixedOf(l, st.max_width, bp, st.box_sizing);
        var content = flow.Sizes{};
        if (!g.fixed) content = try flow.intrinsic(l, cell);
        var min: i32 = 0;
        if (!g.fixed) {
            min = @max(content.min +| bp_content, least orelse 0);
            // The quirk of a cell that does not wrap: its width its
            // least.
            if (given != null and l.quirks) {
                if (cell.node) |n| {
                    if (tree.attributeValue(n, "nowrap") != null) min = @max(min, given.?);
                }
            }
        }
        var max = given orelse (@max(content.min, content.max) +| bp_content);
        if (most) |m| {
            max = @min(max, m);
            min = @min(min, m);
        }
        if (least) |m| max = @max(max, m);
        return .{
            .min = min,
            .max = @max(min, max),
            .percent = percent,
            // Only a fixed table's percentages take the cell's border
            // and padding on top, as Blink's do.
            .percent_bp = if (g.fixed and percent != null and st.box_sizing == .content_box) bp else 0,
            .constrained = given != null,
        };
    }

    /// Each column's least and greatest width and its percentage, from
    /// its cells.
    fn columnWidths(g: *Grid) Error!void {
        const cols = g.columns.items();
        if (g.fixed) {
            // Its columns, and its first row's cells.
            for (cols) |*c| {
                if (!c.constrained) {
                    c.min = 0;
                    c.max = 0;
                } else c.min = c.max;
            }
            for (g.cells.items()) |*s| {
                if (s.row != 0) continue;
                const w = try g.cellWidths(s.box);
                s.widths = w;
                const span = s.columns;
                const inner = g.spacing[0] *| @as(i32, @intCast(span -| 1));
                for (cols[s.column..][0..span], 0..) |*c, k| {
                    if (c.constrained or c.percent != null) continue;
                    if (w.constrained) {
                        const each = @divTrunc(@max(0, w.max -| inner), @as(i32, @intCast(span)));
                        const rest: i32 = @max(0, w.max -| inner) -| each *| @as(i32, @intCast(span));
                        const v = each +| if (k +| 1 == span) rest else 0;
                        c.min = v;
                        c.max = v;
                        c.constrained = true;
                    } else if (w.percent) |p| {
                        c.percent = p / @as(f32, @floatFromInt(span));
                        c.percent_bp = @divTrunc(w.percent_bp, @as(i32, @intCast(span)));
                    }
                }
            }
            g.holdPercentages();
            return;
        }
        for (g.cells.items()) |*s| s.widths = try g.cellWidths(s.box);
        for (g.cells.items()) |s| {
            if (s.columns == 1) cols[s.column].encompass(s.widths);
        }
        // Cells that span, the fewest columns first.
        var order: List(u32) = .{};
        defer order.deinit(g.l.memory);
        for (g.cells.items(), 0..) |s, i| {
            if (s.columns > 1) try order.append(g.l.memory, @intCast(i));
        }
        const cells = g.cells.items();
        std.sort.insertion(u32, order.items(), cells, struct {
            fn less(list: []Slot, a: u32, b: u32) bool {
                if (list[a].columns != list[b].columns) return list[a].columns < list[b].columns;
                return list[a].column < list[b].column;
            }
        }.less);
        var room: List(i32) = .{};
        defer room.deinit(g.l.memory);
        for (order.items()) |i| {
            const s = cells[i];
            try g.spread(s, &room);
        }
        for (cols) |*c| {
            if (c.max) |mx| c.max = @max(mx, c.least());
        }
        g.holdPercentages();
    }

    /// Percentages held to 100% all told, the first columns first.
    fn holdPercentages(g: *Grid) void {
        var total: f32 = 0;
        for (g.columns.items()) |*c| {
            if (c.percent) |p| {
                const v = @min(p, @max(0, 100 - total));
                c.percent = if (v > 0) v else null;
                total += v;
            }
        }
    }

    /// A cell that spans columns: its percentage given to those of them
    /// without one, its least and greatest widths shared out over them
    /// (Blink's `DistributeColspanCellToColumnsAuto`).
    fn spread(g: *Grid, s: Slot, room: *List(i32)) Error!void {
        const all = g.columns.items();
        const span = @min(s.columns, @as(u32, @intCast(all.len)) -| s.column);
        const cols = all[s.column..][0..span];
        // The spacing between its columns that take room.
        var inner: i32 = 0;
        var first = true;
        for (cols) |c| {
            if (c.mergeable) continue;
            if (first) first = false else inner +|= g.spacing[0];
        }
        const min: i32 = @max(0, s.widths.min -| inner);
        const max: i32 = @max(0, s.widths.max -| inner);
        for (cols) |*c| {
            if (c.min == null) c.min = 0;
            if (c.max == null) c.max = 0;
        }
        if (s.widths.percent) |cell_percent| {
            var columns_percent: f32 = 0;
            var all_count: u32 = 0;
            var percent_count: u32 = 0;
            var plain_count: u32 = 0;
            var plain_max: i32 = 0;
            for (cols) |c| {
                if (c.mergeable) continue;
                all_count +|= 1;
                if (c.percent) |p| {
                    percent_count +|= 1;
                    columns_percent += p;
                } else {
                    plain_count +|= 1;
                    plain_max +|= c.most();
                }
            }
            const surplus = cell_percent - columns_percent;
            if (surplus > 0 and all_count > percent_count) {
                for (cols) |*c| {
                    if (c.percent != null or c.mergeable) continue;
                    c.percent = if (plain_max != 0)
                        surplus * @as(f32, @floatFromInt(c.most())) / @as(f32, @floatFromInt(plain_max))
                    else
                        surplus / @as(f32, @floatFromInt(plain_count));
                }
            }
        }
        room.clear();
        try room.reserve(g.l.memory, span);
        room.len = span;
        @memset(room.items(), 0);
        distributeAuto(min, cols, true, room.items());
        for (cols, room.items()) |*c, v| c.min = @max(c.least(), v);
        @memset(room.items(), 0);
        distributeAuto(max, cols, false, room.items());
        for (cols, room.items()) |*c, v| c.max = @max(@max(c.least(), c.most()), v);
    }

    /// The table's least and greatest widths, its border box's: its
    /// columns', with its borders, paddings and spacing (Blink's
    /// `ComputeGridInlineMinMax`).
    fn minMax(g: *Grid) flow.Sizes {
        var min: i32 = 0;
        var max: i32 = 0;
        var percent_estimate: i32 = 0;
        var plain_max: i32 = 0;
        var percent_sum: f32 = 0;
        for (g.columns.items()) |c| {
            const percent = if (g.percents) c.percent else null;
            if (c.min) |m| {
                min +|= if (g.fixed and c.constrained) c.most() else m;
                if (percent) |p| {
                    if (p > 0 and c.most() > 0) percent_estimate = @max(percent_estimate, estimate(c.most(), 100 / p));
                } else plain_max +|= c.most();
            }
            if (c.max) |m| max +|= m;
            if (percent) |p| percent_sum += p;
        }
        percent_sum = @min(percent_sum, 100);
        if (plain_max != 0 and percent_sum != 0) {
            percent_estimate = @max(percent_estimate, if (percent_sum >= 100) most_width else estimate(plain_max, 100 / (100 - percent_sum)));
        }
        max = @max(max, percent_estimate);
        max = @max(min, max);
        const around = g.outside();
        return .{ .min = min +| around, .max = @min(max, most_width) +| around };
    }

    /// What the table's width has besides its columns: its borders,
    /// paddings and spacing.
    fn outside(g: *const Grid) i32 {
        const t = g.table;
        return t.border[left] +| t.border[right] +| t.padding[left] +| t.padding[right] +| spacingOf(g);
    }

    /// The columns' places across the table's border box for their
    /// shares: a column no cell begins in that has none, and with
    /// `shrink` a collapsed one, takes no room and no spacing (Blink's
    /// `ComputeLocationsFromColumns`). The table's width as they put it.
    /// From its start side: its right where it reads right to left, the
    /// places turned round once its cells are laid out.
    fn place(g: *Grid, shrink: bool) i32 {
        const t = g.table;
        const sides = startSides(t);
        var x = t.border[sides[0]] +| t.padding[sides[0]] +| g.spacing[0];
        var first = true;
        for (g.columns.items()) |*c| {
            c.hidden = (c.mergeable and c.share == 0) or (shrink and c.collapsed);
            if (c.hidden) {
                c.x = x;
                c.width = 0;
                continue;
            }
            if (first) first = false else x +|= g.spacing[0];
            c.x = x;
            c.width = c.share;
            x +|= c.share;
        }
        return x +| g.spacing[0] +| t.padding[sides[1]] +| t.border[sides[1]];
    }

    fn anyCollapsed(g: *const Grid) bool {
        for (g.columns.items()) |c| {
            if (c.collapsed) return true;
        }
        return false;
    }

    /// The columns' widths for a table `width` wide, its border box.
    fn share(g: *Grid, width: i32) Error!void {
        const cols = g.columns.items();
        const target: i32 = @max(0, width -| g.outside());
        const out = g.l.memory.alloc(i32, cols.len) orelse return error.OutOfMemory;
        defer g.l.memory.free(i32, out);
        @memset(out, 0);
        if (g.fixed) distributeFixed(target, cols, out) else distributeAuto(target, cols, true, out);
        for (cols, out) |*c, v| c.share = v;
    }
};

fn estimate(v: i32, factor: f32) i32 {
    const f = @as(f64, @floatFromInt(v)) * factor;
    return @intFromFloat(std.math.clamp(f, 0, @as(f64, @floatFromInt(most_width))));
}

/// `target` shared out over the columns by CSS Tables 3's guesses
/// (Blink's `DistributeInlineSizeToComputedInlineSizeAuto`); a column
/// no cell begins in gets none.
fn distributeAuto(target_in: i32, cols: []const Column, constrained_target: bool, out: []i32) void {
    const min_guess = 0;
    const percent_guess = 1;
    const specified_guess = 2;
    const max_guess = 3;
    var guess = [4]i32{ 0, 0, 0, 0 };
    var increase = [4]i32{ 0, 0, 0, 0 };
    var percent_count: i32 = 0;
    var fixed_count: i32 = 0;
    var auto_count: i32 = 0;
    var total_percent: f32 = 0;
    var auto_max: i32 = 0;
    var fixed_max: i32 = 0;
    for (cols) |c| {
        if (c.mergeable) continue;
        if (c.percent) |p| {
            percent_count +|= 1;
            total_percent += p;
            const v = c.percentOf(target_in);
            guess[min_guess] +|= c.least();
            guess[percent_guess] +|= v;
            guess[specified_guess] +|= v;
            guess[max_guess] +|= v;
            increase[percent_guess] +|= v -| c.least();
        } else if (c.constrained) {
            fixed_count +|= 1;
            fixed_max +|= c.most();
            guess[min_guess] +|= c.least();
            guess[percent_guess] +|= c.least();
            guess[specified_guess] +|= c.most();
            guess[max_guess] +|= c.most();
            increase[specified_guess] +|= c.most() -| c.least();
        } else {
            auto_count +|= 1;
            auto_max +|= c.most();
            guess[min_guess] +|= c.least();
            guess[percent_guess] +|= c.least();
            guess[specified_guess] +|= c.least();
            guess[max_guess] +|= c.most();
            increase[max_guess] +|= c.most() -| c.least();
        }
    }
    const target = @max(target_in, guess[min_guess]);
    var starting: usize = 4;
    for (guess, 0..) |v, i| {
        if (v >= target) {
            starting = i;
            break;
        }
    }
    var last: ?usize = null;
    var deficit: i32 = 0;
    switch (starting) {
        min_guess => for (cols, 0..) |c, i| {
            if (!c.mergeable) out[i] = c.least();
        },
        percent_guess => {
            const room = target -| guess[min_guess];
            deficit = room;
            for (cols, 0..) |c, i| {
                if (c.mergeable) continue;
                if (c.percent != null) {
                    const grows = c.percentOf(target) -| c.least();
                    const delta = if (increase[percent_guess] > 0) mulDiv(room, grows, increase[percent_guess]) else @divTrunc(room, percent_count);
                    deficit -|= delta;
                    out[i] = c.least() +| delta;
                    last = i;
                } else out[i] = c.least();
            }
        },
        specified_guess => {
            const room = target -| guess[percent_guess];
            deficit = room;
            for (cols, 0..) |c, i| {
                if (c.mergeable) continue;
                if (c.percent != null) {
                    out[i] = c.percentOf(target);
                } else if (c.constrained) {
                    const grows = c.most() -| c.least();
                    const delta = if (increase[specified_guess] > 0) mulDiv(room, grows, increase[specified_guess]) else @divTrunc(room, fixed_count);
                    deficit -|= delta;
                    out[i] = c.least() +| delta;
                    last = i;
                } else out[i] = c.least();
            }
        },
        max_guess => {
            const room = target -| guess[specified_guess];
            // Exactly as wide: each column its greatest, with no
            // rounding to wrap a line.
            const exact = target == guess[max_guess];
            deficit = if (exact) 0 else room;
            for (cols, 0..) |c, i| {
                if (c.mergeable) continue;
                if (c.percent != null) {
                    out[i] = c.percentOf(target);
                } else if (c.constrained or exact) {
                    out[i] = c.most();
                } else {
                    const grows = c.most() -| c.least();
                    const delta = if (increase[max_guess] > 0) mulDiv(room, grows, increase[max_guess]) else @divTrunc(room, auto_count);
                    deficit -|= delta;
                    out[i] = c.least() +| delta;
                    last = i;
                }
            }
        },
        else => {
            const room = target -| guess[max_guess];
            deficit = room;
            if (auto_count > 0) {
                for (cols, 0..) |c, i| {
                    if (c.mergeable) continue;
                    if (c.percent != null) {
                        out[i] = c.percentOf(target);
                    } else if (c.constrained) {
                        out[i] = c.most();
                    } else {
                        const delta = if (auto_max > 0) mulDiv(room, c.most(), auto_max) else @divTrunc(room, auto_count);
                        deficit -|= delta;
                        out[i] = c.most() +| delta;
                        last = i;
                    }
                }
            } else if (fixed_count > 0 and constrained_target) {
                for (cols, 0..) |c, i| {
                    if (c.mergeable) continue;
                    if (c.percent != null) {
                        out[i] = c.percentOf(target);
                    } else {
                        const delta = if (fixed_max > 0) mulDiv(room, c.most(), fixed_max) else @divTrunc(room, fixed_count);
                        deficit -|= delta;
                        out[i] = c.most() +| delta;
                        last = i;
                    }
                }
            } else if (percent_count > 0) {
                for (cols, 0..) |c, i| {
                    if (c.mergeable) continue;
                    const p = c.percent orelse continue;
                    const delta = if (total_percent != 0) @as(i32, @intFromFloat(@as(f32, @floatFromInt(room)) * p / total_percent)) else @divTrunc(room, percent_count);
                    deficit -|= delta;
                    out[i] = c.percentOf(target) +| delta;
                    last = i;
                }
            } else {
                for (cols, 0..) |c, i| {
                    if (!c.mergeable) out[i] = c.most();
                }
                deficit = 0;
            }
        },
    }
    if (deficit != 0) {
        if (last) |i| out[i] +|= deficit;
    }
}

/// `target` shared out in a table laid out fixed: each column of a set
/// width that width, each of a percentage that much of it, the others
/// what is left in equal parts; what is left past that to the columns
/// of no width, else of a set width, else of a percentage.
fn distributeFixed(target: i32, cols: []const Column, out: []i32) void {
    var percent_count: i32 = 0;
    var fixed_count: i32 = 0;
    var auto_count: i32 = 0;
    var total_percent: f32 = 0;
    var taken: i32 = 0;
    var fixed_total: i32 = 0;
    for (cols) |c| {
        if (c.percent) |p| {
            percent_count +|= 1;
            total_percent += p;
            taken +|= c.percentOf(target);
        } else if (c.constrained) {
            fixed_count +|= 1;
            fixed_total +|= c.most();
            taken +|= c.most();
        } else auto_count +|= 1;
    }
    const room: i32 = @max(0, target -| taken);
    var deficit = room;
    var last: ?usize = null;
    for (cols, 0..) |c, i| {
        if (c.percent != null) {
            out[i] = c.percentOf(target);
            if (auto_count == 0 and fixed_count == 0 and room > 0) {
                const delta = if (total_percent != 0) @as(i32, @intFromFloat(@as(f32, @floatFromInt(room)) * c.percent.? / total_percent)) else @divTrunc(room, percent_count);
                out[i] +|= delta;
                deficit -|= delta;
                last = i;
            }
        } else if (c.constrained) {
            out[i] = c.most();
            if (auto_count == 0 and room > 0) {
                const delta = if (fixed_total > 0) mulDiv(room, c.most(), fixed_total) else @divTrunc(room, fixed_count);
                out[i] +|= delta;
                deficit -|= delta;
                last = i;
            }
        } else {
            const delta = @divTrunc(room, auto_count);
            out[i] = delta;
            deficit -|= delta;
            last = i;
        }
    }
    if (deficit != 0 and room > 0) {
        if (last) |i| out[i] +|= deficit;
    }
}

/// `want` shared out over the rows `rows` - its spacing between them
/// taken out first - where they are less (Blink's
/// `DistributeExcessBlockSizeToRows`): to the rows a cell that spans
/// begins in, for a cell that spans rows; else to the rows of a
/// percentage up to it; else to the rows of no set height that have
/// some, by their heights; else to empty rows; else to all of them by
/// their heights.
fn distribute(rows: []Row, want: i32, spacing: i32, rowspan: bool, basis: ?i32) void {
    if (rows.len == 0) return;
    var total: i32 = 0;
    var with_rowspan: i32 = 0;
    var percent_deficit: i32 = 0;
    var free_count: i32 = 0;
    var free_total: i32 = 0;
    var empty_count: i32 = 0;
    var free_empty: i32 = 0;
    for (rows, 0..) |r, i| {
        total +|= r.height;
        if (rowspan and i != 0 and r.rowspan_start) with_rowspan +|= 1;
        if (r.percent != null and basis != null) percent_deficit +|= @max(0, flow.percentOf(r.percent.?, basis.?) -| r.height);
        if (!r.constrained and r.height != 0) {
            free_count +|= 1;
            free_total +|= r.height;
        }
        if (r.height == 0) {
            empty_count +|= 1;
            if (!r.constrained) free_empty +|= 1;
        }
    }
    var room = want -| spacing *| @as(i32, @intCast(rows.len -| 1)) -| total;
    if (room <= 0) return;
    if (with_rowspan > 0) {
        var left_over = room;
        var last: ?usize = null;
        for (rows, 0..) |*r, i| {
            if (i == 0 or !r.rowspan_start) continue;
            const each = @divTrunc(room, with_rowspan);
            r.height +|= each;
            left_over -|= each;
            last = i;
        }
        if (last) |i| rows[i].height +|= left_over;
        return;
    }
    if (percent_deficit > 0) {
        const give = @min(room, percent_deficit);
        var given: i32 = 0;
        var last: ?usize = null;
        for (rows, 0..) |*r, i| {
            const p = r.percent orelse continue;
            const short: i32 = @max(0, flow.percentOf(p, basis.?) -| r.height);
            if (short == 0) continue;
            const delta = mulDiv(give, short, percent_deficit);
            r.height +|= delta;
            given +|= delta;
            last = i;
        }
        if (last) |i| rows[i].height +|= give -| given;
        room -|= give;
        if (room <= 0) return;
    }
    if (free_count > 0) {
        var given: i32 = 0;
        var last: ?usize = null;
        for (rows, 0..) |*r, i| {
            if (r.constrained or r.height == 0) continue;
            const delta = mulDiv(room, r.height, free_total);
            r.height +|= delta;
            given +|= delta;
            last = i;
        }
        if (last) |i| rows[i].height +|= room -| given;
        return;
    }
    if (empty_count > 0 and (empty_count == rows.len or total == 0)) {
        var given: i32 = 0;
        var last: ?usize = null;
        for (rows, 0..) |*r, i| {
            if (r.height != 0) continue;
            const delta = @divTrunc(room, empty_count);
            r.height +|= delta;
            given +|= delta;
            last = i;
        }
        if (last) |i| rows[i].height +|= room -| given;
        return;
    }
    if (free_empty > 0) {
        var given: i32 = 0;
        var last: ?usize = null;
        for (rows, 0..) |*r, i| {
            if (r.height != 0 or r.constrained) continue;
            const delta = @divTrunc(room, free_empty);
            r.height +|= delta;
            given +|= delta;
            last = i;
        }
        if (last) |i| rows[i].height +|= room -| given;
        return;
    }
    var given: i32 = 0;
    var last: ?usize = null;
    for (rows, 0..) |*r, i| {
        if (r.height == 0) continue;
        const delta = mulDiv(room, r.height, total);
        r.height +|= delta;
        given +|= delta;
        last = i;
    }
    if (last) |i| rows[i].height +|= room -| given;
}

/// Where the rows of the group the row `at` is in end in `rows`, which
/// holds each group's rows one after another.
fn groupEnd(rows: []const Row, at: usize) usize {
    var end = at;
    while (end < rows.len and rows[end].group == rows[at].group) end += 1;
    return end;
}

/// The height a row group's style gives it: its `height` where that is
/// a length - as Chrome 159 lays a table section out, its `min-height`
/// and `max-height` not, its borders and padding none of it.
fn groupHeight(l: *Layout, group: *const Box) ?i32 {
    if (group.flags.anonymous) return null;
    const size = group.style.box.height;
    if (size.kind != .length_percentage or size.value.kind != .length) return null;
    return fixedOf(l, size, 0, .content_box);
}

/// `extra` shared out among the row groups of a table of a set height,
/// where one of them has one of its own (`groupHeight`): among those of
/// none, by their heights - among all of them where each has one -, and
/// each group's among its rows (`distribute`), as Chrome 159 does
/// (Blink's `DistributeTableBlockSizeToSections`; since 1.62).
fn distributeGroups(l: *Layout, rows: []Row, extra: i32, spacing: i32, basis: i32) void {
    var free_total: i32 = 0;
    var free_count: i32 = 0;
    var all_total: i32 = 0;
    var at: usize = 0;
    while (at < rows.len) {
        const end = groupEnd(rows, at);
        const h = groupRowsHeight(rows[at..end], spacing);
        all_total +|= h;
        if (groupHeight(l, rows[at].group) == null) {
            free_total +|= h;
            free_count +|= 1;
        }
        at = end;
    }
    const only_free = free_count > 0;
    const total = if (only_free) free_total else all_total;
    var given: i32 = 0;
    var last: ?[2]usize = null;
    at = 0;
    while (at < rows.len) {
        const end = groupEnd(rows, at);
        defer at = end;
        if (only_free and groupHeight(l, rows[at].group) != null) continue;
        const h = groupRowsHeight(rows[at..end], spacing);
        const share = if (total > 0) mulDiv(extra, h, total) else @divTrunc(extra, @max(1, if (only_free) free_count else @as(i32, @intCast(rows.len))));
        given +|= share;
        distribute(rows[at..end], h +| share, spacing, false, basis);
        last = .{ at, end };
    }
    if (last) |r| {
        const left_over = extra -| given;
        if (left_over > 0) distribute(rows[r[0]..r[1]], groupRowsHeight(rows[r[0]..r[1]], spacing) +| left_over, spacing, false, basis);
    }
}

/// How high a group's rows are with the spacing between them.
fn groupRowsHeight(rows: []const Row, spacing: i32) i32 {
    var h: i32 = 0;
    for (rows) |r| h +|= r.height;
    return h +| spacing *| @as(i32, @intCast(rows.len -| 1));
}

/// The borders and paddings of a wrapper's table box, across and down,
/// as its grid has them: what a table that is a flex item is sized
/// without.
pub fn edgesOf(l: *Layout, wrapper: *Box, width: i32) Error![2]i32 {
    const t = tableOf(wrapper);
    var g = try Grid.init(l, t, width);
    defer g.deinit();
    return .{
        t.border[left] +| t.border[right] +| t.padding[left] +| t.padding[right],
        t.border[top] +| t.border[bottom] +| t.padding[top] +| t.padding[bottom],
    };
}

/// How high a wrapper's captions are laid out `width` wide, margins and
/// all: what a table that is an item of a flex column has beside its
/// table box.
pub fn captionsHeight(l: *Layout, wrapper: *Box, width: i32) Error!i32 {
    var h: i32 = 0;
    var c = wrapper.first;
    while (c) |x| : (c = x.next) {
        if (x.part != .caption) continue;
        _ = try flow.layoutBlock(l, x, .{ .width = width, .rtl = wrapper.style.text.direction == .rtl });
        h +|= x.margin[top] +| x.height +| x.margin[bottom];
    }
    return h;
}

/// A table wrapper's least and greatest widths: its table's border
/// box's, its captions' least widths at least.
pub fn intrinsic(l: *Layout, wrapper: *Box) Error!flow.Sizes {
    return intrinsicOf(l, wrapper, true);
}

/// A table's least and greatest widths as its columns and captions make
/// them, its own widths not counted: what a flex item's automatic least
/// width is of (Blink's content-size suggestion), Chrome 159 flexing a
/// table of `width: 500px` and `flex: 0 0 100px` to 100 pixels
/// (table-as-item-specified-width; since 1.73).
pub fn contentIntrinsic(l: *Layout, wrapper: *Box) Error!flow.Sizes {
    return intrinsicOf(l, wrapper, false);
}

fn intrinsicOf(l: *Layout, wrapper: *Box, own: bool) Error!flow.Sizes {
    const table = tableOf(wrapper);
    var g = try Grid.init(l, table, null);
    defer g.deinit();
    g.percents = percentsMeasured(wrapper, table);
    try g.columnWidths();
    var s = g.minMax();
    if (own and !table.flags.anonymous) {
        const st = table.style.box;
        const bp = g.outside() -| spacingOf(&g);
        if (fixedOf(l, st.width, bp, st.box_sizing)) |w| {
            const v = @max(w, s.min);
            s = .{ .min = v, .max = v };
        }
        // Its greatest width holding its greatest, never below its least
        // (CSS Tables 3's used min-width of a table).
        if (st.max_width.kind != .none) {
            if (fixedOf(l, st.max_width, bp, st.box_sizing)) |w| s.max = @max(s.min, @min(s.max, w));
        }
        // Its least width's percentages of nothing, as a block's
        // (`flow.contributionWithin`): Chrome 159 makes an inline block
        // hold a table of `min-width: calc(100px + 10%)` 100 wide
        // (since html.library 1.78: none with a percentage).
        if (fixedOf(l, st.min_width, bp, st.box_sizing) orelse percentOfNothing(l, st.min_width, bp, st.box_sizing)) |w| {
            s.min = @max(s.min, w);
            s.max = @max(s.max, w);
        }
        // A fixed table of a percentage width as wide as all the room
        // there is (Blink's `kTableMaxInlineSize`): Chrome 159 makes a
        // float holding an empty one of `width: 100%` as wide as its
        // containing block, a `max-content` flex box a million pixels
        // (since 1.73).
        if (g.fixed and st.width.kind == .length_percentage and st.width.value.kind != .length) s.max = @max(s.min, most_width);
    }
    var c = wrapper.first;
    while (c) |x| : (c = x.next) {
        if (x.part != .caption) continue;
        const cs = try flow.contributionOf(l, x);
        s.min = @max(s.min, cs.min);
        s.max = @max(s.max, cs.min);
    }
    return s;
}

/// Whether a table's columns' percentages make its greatest width as it
/// is measured (Blink's `AllowColumnPercentages`): not where its width
/// is `max-content`, nor where it is in a cell, a flex or a grid
/// container - Chrome 159 makes a flex row's table of two cells of
/// `width: 100%` as wide as their text, not as its row
/// (table-as-item-percent-width-cell-001), a float's as its containing
/// block.
fn percentsMeasured(wrapper: *const Box, table: *const Box) bool {
    if (!table.flags.anonymous and table.style.box.width.kind == .max_content) return false;
    var up = wrapper.parent;
    while (up) |p| : (up = p.parent) {
        if (p.part == .cell or box_mod.holdsItems(p)) return false;
    }
    return true;
}

/// The spacing across a table: before, between and after its columns
/// that take room (Blink's `ComputeUndistributableTableSpace`).
fn spacingOf(g: *const Grid) i32 {
    if (g.columns.len == 0) return 0;
    var taking: i32 = 0;
    for (g.columns.items()) |c| {
        if (!c.mergeable) taking +|= 1;
    }
    return g.spacing[0] *| @max(2, taking +| 1);
}

/// A table's wrapper laid out in `cb`: the table as wide as its columns
/// ask within the room, its captions above and below it.
pub fn layoutWrapper(l: *Layout, wrapper: *Box, cb: flow.Containing) Error!flow.Outcome {
    flow.resolveEdges(l, wrapper, cb.width);
    wrapper.border = .{ 0, 0, 0, 0 };
    wrapper.padding = .{ 0, 0, 0, 0 };
    const table = tableOf(wrapper);
    var g = try Grid.init(l, table, cb.width);
    defer g.deinit();
    g.percents = table.flags.anonymous or table.style.box.width.kind != .max_content;
    try g.columnWidths();
    const sizes = g.minMax();
    var least = sizes.min;
    var caption_least: i32 = 0;
    var c = wrapper.first;
    while (c) |x| : (c = x.next) {
        if (x.part == .caption) caption_least = @max(caption_least, (try flow.contributionOf(l, x)).min);
    }
    // Beside floats, an `auto` width takes the room they leave.
    var room = cb.width -| wrapper.margin[left] -| wrapper.margin[right];
    if (cb.room) |r| room = @min(room, r[1] -| r[0]);
    var width: i32 = undefined;
    const st = table.style.box;
    const bp = g.outside() -| spacingOf(&g);
    const basis = cb.percent_basis orelse cb.width;
    const given: ?i32 = if (table.flags.anonymous) null else givenWidth(l, st.width, basis, bp, st.box_sizing);
    // `min-content`, `max-content` and `fit-content`: of its columns'
    // widths, as Chrome 159 sizes a table of two cells of `width: 100%`
    // and `width: min-content` as their text (since 1.73).
    const keyword: ?i32 = if (table.flags.anonymous) null else switch (st.width.kind) {
        .min_content => sizes.min,
        .max_content => sizes.max,
        .fit_content => @min(sizes.max, @max(sizes.min, room)),
        else => null,
    };
    if (given) |w| {
        width = @max(w, least);
    } else if (keyword) |w| {
        width = @max(w, least);
    } else if (flow.justifyStretches(wrapper, cb) or (cb.exact and wrapper.out.absolutely() and wrapper.style.layout.justify_self.kind == .stretch)) {
        // `justify-self: stretch`: as wide as the room it has - between
        // its insets where it is positioned absolutely (Chrome 158).
        width = @max(least, room);
    } else {
        width = @min(sizes.max, @max(least, room));
    }
    if (!table.flags.anonymous) {
        if (st.max_width.kind != .none) {
            if (givenWidth(l, st.max_width, basis, bp, st.box_sizing)) |m| width = @min(width, m);
        }
        if (givenWidth(l, st.min_width, basis, bp, st.box_sizing)) |m| width = @max(width, m);
    }
    least = @max(least, caption_least);
    // A flex item's, as its container sizes it.
    if (cb.item) width = cb.width;
    width = @max(width, least);
    // The columns' shares; collapsed columns taken out, the table as
    // narrow as what is left (Blink's `ComputeTableInlineSize`).
    try g.share(width);
    const before = width;
    if (g.columns.len > 0 and g.anyCollapsed()) width = @max(g.place(true), caption_least);
    const margins = table.style.edges.margin;
    _ = flow.solve(wrapper, cb, width, !wrapper.flags.anonymous and margins[left].kind == .auto, !wrapper.flags.anonymous and margins[right].kind == .auto, 0);
    // Its border box put in the room the floats leave.
    if (cb.room) |r| _ = flow.avoid(wrapper, cb, r, width, false, 0);
    wrapper.width = width;

    // The captions above, the table, the captions below.
    var y: i32 = 0;
    const inner = flow.Containing{ .width = width, .rtl = wrapper.style.text.direction == .rtl, .align_blocks = flow.alignsWithin(wrapper, cb.align_blocks) };
    // A flex item's table as high as its container makes it, less its
    // captions.
    var grid_cb = cb;
    grid_cb.align_blocks = inner.align_blocks;
    // An orthogonal one positioned absolutely as high as it is given
    // (`frame.layoutCrossing`, since 1.76).
    if (cb.item or wrapper.out.absolutely()) {
        if (cb.forced_height) |forced| {
            var captions: i32 = 0;
            c = wrapper.first;
            while (c) |x| : (c = x.next) {
                if (x.part != .caption) continue;
                _ = try flow.layoutBlock(l, x, inner);
                captions +|= x.margin[top] +| x.height +| x.margin[bottom];
            }
            grid_cb.forced_height = forced -| captions;
        }
    } else {
        grid_cb.forced_height = null;
    }
    wrapper.first_baseline = null;
    wrapper.last_baseline = null;
    c = wrapper.first;
    while (c) |x| : (c = x.next) {
        if (x.part == .table) {
            x.x = 0;
            x.y = y;
            try layOutGrid(&g, before, width, grid_cb);
            y +|= x.height;
            if (x.first_baseline) |b| wrapper.first_baseline = x.y +| b;
            if (x.last_baseline) |b| wrapper.last_baseline = x.y +| b;
            continue;
        }
        _ = try flow.layoutBlock(l, x, inner);
        x.x = x.margin[left];
        x.y = y +| x.margin[top];
        y = x.y +| x.height +| x.margin[bottom];
        // A caption positioned relatively moved so, after it is placed
        // (since html.library 1.75).
        if (x.flags.positioned and x.style.layout.position == .relative) {
            const d = position.relative(l, x, inner.width, null, inner.rtl);
            x.x +|= d[0];
            x.y +|= d[1];
        }
    }
    wrapper.height = y;
    // A MathML table's middle on the math axis, as Blink's
    // `MathTableBaseline` has it (since 1.53).
    const grid_box = tableOf(wrapper);
    if (grid_box.node) |n| {
        if (n.space == tree.NS_MATHML) {
            const b = try math_layout.tableBaseline(l, grid_box, y);
            wrapper.first_baseline = b;
            wrapper.last_baseline = b;
        }
    }
    var out = flow.Outcome{};
    out.top.add(wrapper.margin[top]);
    out.bottom.add(wrapper.margin[bottom]);
    return out;
}

/// A width a table's style gives, as its border box, of `basis` where it
/// is a percentage; null for `auto` and what only its content says.
fn givenWidth(l: *Layout, size: css.Size, basis: i32, bp: i32, box_sizing: css.BoxSizing) ?i32 {
    if (size.kind != .length_percentage) return null;
    const v = l.length(size.value, basis);
    return if (box_sizing == .border_box) @max(v, bp) else v +| bp;
}

/// The grid laid out for a table `width` wide: the columns' widths, the
/// cells laid out in them, the rows' heights, and each box put in its
/// place.
fn layOutGrid(g: *Grid, before: i32, width: i32, cb: flow.Containing) Error!void {
    const l = g.l;
    const t = g.table;
    t.width = width;
    const rtl = t.style.text.direction == .rtl;
    const cols = g.columns.items();
    // The columns' places as the cells are laid out and the rows made
    // as high as they ask: collapsed ones in still, the table as wide
    // as it was before they were taken out (Blink's `Layout`).
    _ = g.place(false);
    const bp_inline = t.border[left] +| t.border[right] +| t.padding[left] +| t.padding[right];
    const content_width: i32 = @max(0, before -| bp_inline);

    // Each cell laid out as wide as its columns; one of a set height
    // with what is in it taking percentages of that.
    for (g.cells.items()) |*s| {
        const cell = s.box;
        flow.resolveEdges(l, cell, content_width);
        s.set = null;
        if (!cell.flags.anonymous) {
            const bp_block = cell.border[top] +| cell.border[bottom] +| cell.padding[top] +| cell.padding[bottom];
            // A cell's height is its border box's in quirks mode (the
            // table cell height box sizing quirk).
            s.set = fixedOf(l, cell.style.box.height, bp_block, if (l.quirks) .border_box else cell.style.box.box_sizing);
        }
        // Measured with percentages of no height, then laid out with
        // those of the height it is given: what grows taller by them
        // overflows it, its row not made higher, as Blink measures a
        // cell (css-tables' td-box-sizing-003; since html.library 1.75).
        try layOutCell(g, s, content_width, null);
        if (s.set != null) {
            const natural = s.natural;
            try layOutCell(g, s, content_width, s.set);
            s.natural = natural;
        }
        s.height = @max(s.natural, s.set orelse 0);
        if (!cell.flags.anonymous) s.on_baseline = cellAlignment(cell) == .baseline;
    }

    // The rows' heights: their own, their cells' that span them alone,
    // the baselines lined up.
    const rows = g.rows.items();
    for (rows) |*r| {
        r.height = 0;
        r.baseline = null;
        r.descent = null;
        r.fallback = null;
        if (r.box.flags.anonymous) continue;
        const h = r.box.style.box.height;
        if (h.kind == .length_percentage) {
            if (h.value.kind == .length) {
                r.height = @max(0, l.length(h.value, 0));
                r.constrained = true;
            } else if (h.value.kind == .percentage) {
                r.percent = h.value.percent;
            }
        }
    }
    for (g.cells.items()) |*s| {
        const r = &rows[s.row];
        // A cell on the baseline with a line in it puts the row's
        // baseline, one with content but no line the bottom of that
        // content; until one does, the others' bottoms of content.
        s.lined = s.on_baseline and (s.box.first_baseline != null or holdsContent(s.box));
        if (s.lined) {
            r.baseline = @max(r.baseline orelse std.math.minInt(i32), s.baseline);
            if (s.rows == 1) {
                r.descent = @max(r.descent orelse std.math.minInt(i32), s.natural -| s.baseline);
            } else if (r.descent == null) r.descent = 0;
        }
        if (r.baseline == null) {
            const below = s.box.padding[bottom] +| s.box.border[bottom];
            r.fallback = @min(r.fallback orelse std.math.maxInt(i32), below);
        }
        if (s.rows == 1) {
            if (!s.box.flags.anonymous and fixedOf(l, s.box.style.box.height, 0, .content_box) != null) r.constrained = true;
        }
    }
    for (g.cells.items()) |s| {
        if (s.rows != 1) continue;
        const r = &rows[s.row];
        r.height = @max(r.height, s.height);
    }
    for (rows) |*r| {
        if (r.baseline) |b| r.height = @max(r.height, b +| (r.descent orelse 0));
    }
    // Cells that span rows, the fewest rows first.
    var order: List(u32) = .{};
    defer order.deinit(l.memory);
    for (g.cells.items(), 0..) |s, i| {
        if (s.rows > 1) try order.append(l.memory, @intCast(i));
    }
    std.sort.insertion(u32, order.items(), g.cells.items(), struct {
        fn less(list: []Slot, a: u32, b: u32) bool {
            if (list[a].rows != list[b].rows) return list[a].rows < list[b].rows;
            return list[a].row < list[b].row;
        }
    }.less);
    for (order.items()) |i| {
        const s = g.cells.items()[i];
        distribute(rows[s.row..][0..s.rows], s.height, g.spacing[1], true, null);
    }
    // A row group of a set height - a length; not its `min-height` nor
    // `max-height`, nor a percentage -: what its rows and the spacing
    // between them lack of it shared out among its rows, as Chrome 159
    // does (Blink's `DistributeSectionFixedBlockSizeToRows`; since
    // 1.62).
    var any_set = false;
    {
        var at: usize = 0;
        while (at < rows.len) {
            const end = groupEnd(rows, at);
            if (groupHeight(l, rows[at].group)) |want| {
                any_set = true;
                distribute(rows[at..end], want, g.spacing[1], false, null);
            }
            at = end;
        }
    }
    // A table of a set height: what is left over to its rows.
    const n_rows: i32 = @intCast(rows.len);
    const spacing_down = if (n_rows > 0) g.spacing[1] *| (n_rows +| 1) else 0;
    var rows_total: i32 = 0;
    for (rows) |r| rows_total +|= r.height;
    const bp_block = t.border[top] +| t.border[bottom] +| t.padding[top] +| t.padding[bottom];
    var given: ?i32 = null;
    if (!t.flags.anonymous and !cb.unsized) {
        const st = t.style.box;
        if (st.height.kind == .length_percentage and (st.height.value.kind == .length or cb.height != null)) {
            given = givenWidth(l, st.height, cb.height orelse 0, bp_block, st.box_sizing);
            // A height of its own is held to its `max-height` (Blink's
            // `ComputeBlockSizeForFragment`); one of its content is not.
            if (st.max_height.kind == .length_percentage and (st.max_height.value.kind == .length or cb.height != null)) {
                if (givenWidth(l, st.max_height, cb.height orelse 0, bp_block, st.box_sizing)) |m| given = @min(given.?, m);
            }
        }
        if (st.min_height.kind == .length_percentage and (st.min_height.value.kind == .length or cb.height != null)) {
            if (givenWidth(l, st.min_height, cb.height orelse 0, bp_block, st.box_sizing)) |m| given = @max(given orelse 0, m);
        }
    }
    // A flex item's height, as its container sizes it.
    // A grid item's stretched held to its `max-height` and `min-height`
    // (since 1.75).
    if (cb.forced_height) |forced| {
        given = forced +| bp_block;
        const st = t.style.box;
        if (!t.flags.anonymous and st.max_height.kind == .length_percentage and st.max_height.value.kind == .length) {
            if (givenWidth(l, st.max_height, 0, bp_block, st.box_sizing)) |m| given = @min(given.?, m);
        }
        if (!t.flags.anonymous and st.min_height.kind == .length_percentage and st.min_height.value.kind == .length) {
            if (givenWidth(l, st.min_height, 0, bp_block, st.box_sizing)) |m| given = @max(given.?, m);
        }
    }
    if (given) |h| {
        const want = h -| bp_block -| spacing_down;
        if (want > rows_total and rows.len > 0) {
            if (any_set) {
                distributeGroups(l, rows, want -| rows_total, g.spacing[1], @max(0, h -| bp_block));
            } else {
                distribute(rows, want +| g.spacing[1] *| (n_rows -| 1), g.spacing[1], false, @max(0, h -| bp_block));
            }
        }
    }
    // Collapsed rows have no height, and take what they had, and a
    // spacing, off the table's (Blink's `ComputeRows`).
    for (rows) |*r| {
        if (!r.collapsed) continue;
        if (given) |h| given = h -| r.height -| (if (rows.len > 1) g.spacing[1] else 0);
        r.height = 0;
    }

    // Collapsed columns taken out: the cells that span them laid out
    // again as narrow as what is left of them, as high as they were,
    // and what reaches past them cut off; those all in them not shown.
    if (cols.len > 0 and g.anyCollapsed()) {
        _ = g.place(true);
        for (g.cells.items()) |*s| {
            const span = cols[s.column..][0..s.columns];
            var some = false;
            var all = true;
            for (span) |c| {
                if (c.collapsed) some = true else all = false;
            }
            if (all) {
                s.box.cell.gone = true;
                continue;
            }
            if (!some) continue;
            s.box.cell.clipped = true;
            try layOutCell(g, s, content_width, s.set);
        }
    }
    // In a table of a set height, a cell its rows made higher laid out
    // again, what is in it taking percentages of its height now
    // (Blink's `ComputeCellBlockSize`).
    if (given != null) {
        for (g.cells.items()) |*s| {
            if (s.box.cell.gone) continue;
            const h = rowsHeight(g, s.*);
            if (h > s.natural) try layOutCell(g, s, content_width, h);
        }
    }
    // An orthogonal cell laid out again as long along its own lines as
    // its rows are high: what aligns its lines, `text-align`, in that
    // room, as Blink lays it out at its row's block size (since
    // html.library 1.75).
    for (g.cells.items()) |*s| {
        const cell = s.box;
        if (cell.cell.gone or cell.frame.vertical() == t.frame.vertical()) continue;
        const h = rowsHeight(g, s.*);
        if (h == cell.height) continue;
        const natural = s.natural;
        const baseline = s.baseline;
        const edges = cell.border[top] +| cell.border[bottom] +| cell.padding[top] +| cell.padding[bottom];
        try layOutCellAs(g, s, content_width, h, @max(0, h -| edges));
        s.natural = natural;
        s.baseline = baseline;
    }
    if (rtl) {
        for (cols) |*c| c.x = width -| c.x -| c.width;
    }
    const final_content: i32 = @max(0, width -| bp_inline);

    // The rows down the table, in their groups: a spacing before each
    // group with rows and after the last, and between rows, but none
    // before a collapsed row or the first not collapsed in its group
    // (Blink's table and section layout).
    var y = t.border[top] +| t.padding[top];
    const group_x = t.border[left] +| t.padding[left] +| (if (cols.len > 0) g.spacing[0] else 0);
    const group_width = if (cols.len > 0) @max(0, final_content -| 2 *| g.spacing[0]) else final_content;
    var at: usize = 0;
    var any_rows = false;
    for (g.groups.items()) |group| {
        group.x = group_x;
        group.width = group_width;
        group.margin = .{ 0, 0, 0, 0 };
        group.padding = .{ 0, 0, 0, 0 };
        group.border = .{ 0, 0, 0, 0 };
        if (at < rows.len and rows[at].group == group) {
            y +|= g.spacing[1];
            any_rows = true;
        }
        group.y = y;
        var first = true;
        while (at < rows.len and rows[at].group == group) : (at +|= 1) {
            const r = &rows[at];
            if (!first and !r.collapsed) y +|= g.spacing[1];
            first = first and r.collapsed;
            r.y = y;
            const row = r.box;
            row.x = 0;
            row.y = y -| group.y;
            row.width = group_width;
            row.height = r.height;
            row.margin = .{ 0, 0, 0, 0 };
            row.padding = .{ 0, 0, 0, 0 };
            row.border = .{ 0, 0, 0, 0 };
            y +|= r.height;
        }
        group.height = y -| group.y;
    }
    if (any_rows) y +|= g.spacing[1];
    t.height = y +| t.padding[bottom] +| t.border[bottom];
    if (given) |h| t.height = @max(t.height, h);

    // Each cell as high as its rows, its content put in it.
    for (g.cells.items()) |s| {
        const cell = s.box;
        const first_row = rows[s.row];
        const last_row = rows[s.row +| s.rows -| 1];
        const h = last_row.y +| last_row.height -| first_row.y;
        cell.x = @min(cols[s.column].x, cols[s.column +| s.columns -| 1].x) -| group_x;
        cell.y = 0;
        cell.width = spanWidthOf(g, s);
        var shift: i32 = 0;
        var aligned = false;
        if (!cell.flags.anonymous and cell.frame.vertical() != t.frame.vertical()) {
            // An orthogonal cell's content put down its own blocks, which
            // run along the table's lines, in the room its column leaves
            // it: by its `vertical-align` too, a baseline as the top, as
            // Chrome 159 puts it (since html.library 1.75).
            const room = cell.width -| cell.border[left] -| cell.border[right] -| cell.padding[left] -| cell.padding[right];
            const free = room -| crossedContentHeight(cell, t.frame);
            switch (cellAlignment(cell)) {
                .top, .baseline => {},
                .middle => shift = @divTrunc(free, 2),
                .bottom => shift = free,
            }
            if (shift > 0) flow.shiftContent(cell, shift);
            cell.height = h;
            if (first_row.collapsed) cell.cell.gone = true;
            for (rows[s.row..][0..s.rows]) |r| {
                if (r.collapsed) cell.cell.clipped = true;
            }
            continue;
        }
        if (!cell.flags.anonymous) {
            switch (cellAlignment(cell)) {
                .top => {},
                .middle => {
                    shift = @divTrunc(h -| s.natural, 2);
                    aligned = true;
                },
                .bottom => {
                    shift = h -| s.natural;
                    aligned = true;
                },
                .baseline => if (s.lined) {
                    shift = first_row.baseline.? -| s.baseline;
                },
            }
        } else if (s.lined) shift = first_row.baseline.? -| s.baseline;
        if (shift > 0) flow.shiftContent(cell, shift);
        cell.cell.aligned = if (aligned) @max(0, shift) else 0;
        cell.height = h;
        // One that begins in a collapsed row has no height; one that
        // spans one is cut to what is left of it.
        if (first_row.collapsed) cell.cell.gone = true;
        for (rows[s.row..][0..s.rows]) |r| {
            if (r.collapsed) cell.cell.clipped = true;
        }
    }
    // The table's baselines: its first row's - its cells' on it, else
    // the bottom of a cell's content, else its top -, and its last
    // row's (CSS Box Alignment 3's 9.1).
    t.first_baseline = null;
    t.last_baseline = null;
    if (rows.len > 0) {
        t.first_baseline = rowBaseline(rows[0]);
        t.last_baseline = rowBaseline(rows[rows.len -| 1]);
    }

    // Columns and column groups, for their backgrounds.
    // Those in a column group too: a table laid out again places them
    // afresh (since html.library 1.75: a column of a span grew over the
    // place it had before).
    var c = t.first;
    while (c) |box| : (c = box.next) {
        if (box.part != .column and box.part != .column_group) continue;
        clearColumn(box);
        var inner = box.first;
        while (inner) |col| : (inner = col.next) {
            if (col.part == .column) clearColumn(col);
        }
    }
    if (cols.len > 0 and rows.len > 0) {
        const grid_top = rows[0].y;
        const grid_bottom = rows[rows.len -| 1].y +| rows[rows.len -| 1].height;
        var i: usize = 0;
        while (i < cols.len) {
            const col = cols[i];
            if (col.group) |group| {
                var end = i +| 1;
                while (end < cols.len and cols[end].group == group) end +|= 1;
                const x0 = @min(cols[i].x, cols[end -| 1].x);
                const x1 = @max(cols[i].x +| cols[i].width, cols[end -| 1].x +| cols[end -| 1].width);
                group.x = x0;
                group.y = grid_top;
                group.width = x1 -| x0;
                group.height = grid_bottom -| grid_top;
                i = end;
            } else i +|= 1;
        }
        for (cols) |col| {
            const box = col.box orelse continue;
            const parent_x = if (col.group != null and box.parent == col.group) col.group.?.x else 0;
            const parent_y = if (col.group != null and box.parent == col.group) col.group.?.y else 0;
            if (box.width == 0) {
                box.x = col.x -| parent_x;
                box.width = col.width;
            } else {
                // A column of a span: across all its columns.
                const x0 = @min(box.x +| parent_x, col.x);
                const x1 = @max(box.x +| parent_x +| box.width, col.x +| col.width);
                box.x = x0 -| parent_x;
                box.width = x1 -| x0;
            }
            box.y = grid_top -| parent_y;
            box.height = grid_bottom -| grid_top;
        }
    }
    try keepGrid(g);
    // The row groups, rows and cells positioned relatively moved by
    // their insets, a percentage of the height their parent is given
    // (Blink's).
    var group = t.first;
    while (group) |gb| : (group = gb.next) {
        if (gb.part != .row_group) continue;
        moveRelative(l, gb, t, content_width, rtl);
        var row = gb.first;
        while (row) |rb| : (row = rb.next) {
            if (rb.part != .row) continue;
            moveRelative(l, rb, gb, content_width, rtl);
            var cell = rb.first;
            while (cell) |cl| : (cell = cl.next) moveRelative(l, cl, rb, content_width, rtl);
        }
    }
}

/// A table part moved where it is positioned relatively.
fn moveRelative(l: *Layout, box: *Box, parent: *Box, width: i32, rtl: bool) void {
    if (!box.flags.positioned or box.style.layout.position != .relative) return;
    const height = flow.specifiedSize(l, parent, parent.style.box.height, null, 0);
    const d = position.relative(l, box, width, height, rtl);
    box.x +|= d[0];
    box.y +|= d[1];
}

/// A cell laid out as wide as its columns are placed, as high as
/// `height` for what is in it to take percentages of, where that is
/// known.
fn layOutCell(g: *Grid, s: *Slot, content_width: i32, height: ?i32) Error!void {
    return layOutCellAs(g, s, content_width, height, null);
}

/// `layOutCell`, its content-box height `forced` where that is given.
fn layOutCellAs(g: *Grid, s: *Slot, content_width: i32, height: ?i32, forced: ?i32) Error!void {
    const cell = s.box;
    const inner = flow.Containing{
        .width = spanWidthOf(g, s.*),
        .rtl = cell.style.text.direction == .rtl,
        .exact = true,
        .percent_basis = content_width,
        .cell_height = height,
        .forced_height = forced,
    };
    _ = try flow.layoutBlock(g.l, cell, inner);
    s.natural = cell.height;
    s.baseline = cell.first_baseline orelse (cell.height -| cell.border[bottom] -| cell.padding[bottom]);
}

/// A column or column group box with no place yet.
fn clearColumn(box: *Box) void {
    box.margin = .{ 0, 0, 0, 0 };
    box.padding = .{ 0, 0, 0, 0 };
    box.border = .{ 0, 0, 0, 0 };
    box.width = 0;
    box.height = 0;
}

/// How high an orthogonal cell's content is in its own frame, laid out
/// in that frame and put into the table's, `outer`: from its content
/// box's top to the end of its last line, or of its lowest block.
fn crossedContentHeight(cell: *const Box, outer: box_mod.Frame) i32 {
    const border = frame_mod.turned(i32, frame_mod.physical(i32, cell.border, outer), cell.frame);
    const padding = frame_mod.turned(i32, frame_mod.physical(i32, cell.padding, outer), cell.frame);
    if (cell.lines) |ls| {
        var end: i32 = 0;
        for (ls.lines) |ln| end = @max(end, ln.top +| ln.height);
        return end;
    }
    const top_edge = border[top] +| padding[top];
    var end: i32 = top_edge;
    var c = cell.first;
    while (c) |x| : (c = x.next) {
        if (x.kind != .block or x.out != .none) continue;
        end = @max(end, x.y +| x.height +| x.margin[bottom]);
    }
    return end -| top_edge;
}

/// Where a cell's content goes down it: its `align-content` where that
/// is not `normal` - `start`, `space-between` and `stretch` at the top,
/// `center`, `space-around` and `space-evenly` in the middle, `end`,
/// `flex-end` and `flow-end` at the bottom, a baseline on the row's -,
/// else its `vertical-align`: `top`, `middle`, `bottom`, the rest on the
/// baseline (Blink's `ComputeContentAlignmentForTableCell`, Chrome 158;
/// html.library 1.54).
const CellAlignment = enum { top, middle, bottom, baseline };

fn cellAlignment(cell: *const Box) CellAlignment {
    return switch (cell.style.box.align_content) {
        .normal => switch (cell.style.box.vertical_align.kind) {
            .top => .top,
            .middle => .middle,
            .bottom => .bottom,
            else => .baseline,
        },
        .center, .space_around, .space_evenly => .middle,
        .end, .flex_end, .flow_end, .last_baseline => .bottom,
        .baseline, .first_baseline => .baseline,
        .start, .flex_start, .flow_start, .space_between, .stretch => .top,
    };
}

/// Whether a cell holds a box - an empty one, a float, one positioned
/// out of the flow -, not text of white space alone, which leaves it
/// empty: on its row's baseline without a line, as Blink has it, at the
/// bottom of its content (CSS 2's 17.5.3). Since 1.38.
fn holdsContent(cell: *const Box) bool {
    var c = cell.first;
    while (c) |b| : (c = b.next) {
        if (b.kind != .text) return true;
        for (b.text) |ch| {
            if (!std.ascii.isWhitespace(ch)) return true;
        }
    }
    return false;
}

/// How high a cell's rows make it: theirs, and the spacing between
/// them, the collapsed ones left out (Blink's `ComputeCellBlockSize`).
fn rowsHeight(g: *const Grid, s: Slot) i32 {
    const rows = g.rows.items();
    if (rows[s.row].collapsed) return 0;
    var h: i32 = 0;
    for (rows[s.row..][0..s.rows], 0..) |r, i| {
        if (r.collapsed) continue;
        h +|= r.height;
        if (i != 0) h +|= g.spacing[1];
    }
    return h;
}

/// The grid as the painter needs it, in the page's pool.
fn keepGrid(g: *Grid) Error!void {
    const pool = g.l.pool;
    const cols = g.columns.items();
    const rows = g.rows.items();
    const kept = pool.create(box_mod.Grid) orelse return error.OutOfMemory;
    kept.* = .{ .columns = @intCast(cols.len), .rows = @intCast(rows.len), .collapsed = g.collapse };
    kept.column_x = pool.alloc(i32, cols.len) orelse return error.OutOfMemory;
    kept.column_width = pool.alloc(i32, cols.len) orelse return error.OutOfMemory;
    kept.column_box = pool.alloc(?*Box, cols.len) orelse return error.OutOfMemory;
    kept.column_group = pool.alloc(?*Box, cols.len) orelse return error.OutOfMemory;
    for (cols, 0..) |c, i| {
        kept.column_x[i] = c.x;
        kept.column_width[i] = c.width;
        kept.column_box[i] = c.box;
        kept.column_group[i] = c.group;
    }
    kept.row_y = pool.alloc(i32, rows.len) orelse return error.OutOfMemory;
    kept.row_height = pool.alloc(i32, rows.len) orelse return error.OutOfMemory;
    kept.row_box = pool.alloc(?*Box, rows.len) orelse return error.OutOfMemory;
    for (rows, 0..) |r, i| {
        kept.row_y[i] = r.y;
        kept.row_height[i] = r.height;
        kept.row_box[i] = r.box;
    }
    if (g.collapse) {
        // Each with the order its box came in (`Border.order`).
        kept.across = pool.alloc(Border, g.across.len) orelse return error.OutOfMemory;
        for (g.across, kept.across) |a, *k| k.* = .{ .width = if (a.style == .hidden) 0 else a.width, .style = a.style, .colour = a.colour, .order = a.order };
        kept.down = pool.alloc(Border, g.down.len) orelse return error.OutOfMemory;
        for (g.down, kept.down) |a, *k| k.* = .{ .width = if (a.style == .hidden) 0 else a.width, .style = a.style, .colour = a.colour, .order = a.order };
    }
    g.table.grid = kept;
}

/// How wide a cell is: from the start of its first column to the end
/// of its last, as they are placed (Blink's
/// `SetupTableCellConstraintSpaceBuilder`), either way across.
fn spanWidthOf(g: *const Grid, s: Slot) i32 {
    const cols = g.columns.items();
    const first = cols[s.column];
    const last = cols[s.column +| s.columns -| 1];
    return @max(first.x +| first.width, last.x +| last.width) -| @min(first.x, last.x);
}
