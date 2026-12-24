// SPDX-License-Identifier: MIT
//! Gap decorations (CSS Gap Decorations 1, since 1.72): the rules drawn
//! in the gaps of grid, flex and multi-column containers, worked out as
//! their layout ends and kept on the container (`Box.gap_rules`) in the
//! frame it was laid out in, which painting draws over its background
//! and borders, under what it holds.
//!
//! **A gap** (`Gap`) runs along its centre line from its start to its
//! end: between two columns down the rows, between two rows across the
//! columns, between two flex items across their line, between two flex
//! lines along them, between two columns of a multi-column container,
//! between two of its rows. The gaps crossing it make its junctions,
//! which cut it into segments (§3.1.1, §3.1.2), each beside its two
//! areas - occupied by an item or empty - and crossed by an item that
//! spans it, or not.
//!
//! **Its rules** (§3.1.3): with `rule-break: none` one from its start to
//! its end; else each run of the segments that no item crosses, joined
//! through a junction where `intersection` asks it to be flanked by items
//! spanning the crossing gaps on both sides. `normal` is `none` in a flex
//! container and between a multi-column container's rows,
//! `intersection` between its columns, as the spec says. A segment
//! `rule-visibility-items` leaves bare (§3.4) - beside an empty area -
//! ends a rule as an item crossing it does.
//!
//! **Its ends** (§3.3): moved in by the inset of a junction where another
//! rule drawn meets it there, by the inset of a cap else - a percentage of
//! the crossing gap's width there, none at the container's edge;
//! `overlap-join` half that width and half the crossing rule's width out
//! into the junction, nothing at a cap.
//!
//! **Its values** (§4.6): the gaps of an axis numbered in the order their
//! container places them, each taking its width, style and colour from
//! the lists by that number - an auto repeat filling those its leading
//! and trailing values leave (`valueOf`).
//!
//! **The order they are painted in** (§3.5): the columns' first, then
//! the rows' over them - the other way round for `column-over-row`.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");

const Box = box_mod.Box;
const Layout = flow.Layout;
const GapRule = box_mod.GapRule;
pub const Error = flow.Error;

/// The kind of container whose gaps are decorated: what `normal` means.
pub const Kind = enum { grid, flex, multicol };

/// The axes of gaps: those between columns, those between rows.
pub const Axis = enum { column, row };

/// One end of a gap: at the container's edge (`cross` 0), or where it
/// meets a crossing gap `cross` wide, whose rule there is `cross_rule`
/// wide, drawn (`touched`) or not.
pub const Edge = struct {
    cross: i32 = 0,
    cross_rule: i32 = 0,
    touched: bool = false,
};

/// Where gaps cross a gap: from `from` to `to` along it. `flanked`:
/// items on both sides span all the gaps crossing it there; `touched`:
/// a rule of a crossing gap is drawn there; `cross_rule`: how wide the
/// widest of those is.
pub const Junction = struct {
    from: i32,
    to: i32,
    flanked: bool = false,
    touched: bool = false,
    cross_rule: i32 = 0,
};

/// A stretch of a gap between two junctions, or a junction and its end:
/// an item spans it (`crossed`); the areas on its two sides hold an item
/// (`before`, `after`).
pub const Segment = struct {
    crossed: bool = false,
    before: bool = true,
    after: bool = true,
};

/// A gap: across it from `lo` to `hi` - its breadth -, along it from
/// `start` to `end`, its junctions in order along it and the segments
/// they leave (one more), its ends, and its number in the order the
/// container places its gaps (`index`, of `count` along its axis).
/// `back`: its own start is at `end` - a row gap's in a container that
/// runs right to left, laid out from the left -, which its insets'
/// start and end follow.
pub const Gap = struct {
    lo: i32,
    hi: i32,
    start: i32,
    end: i32,
    junctions: []const Junction = &.{},
    segments: []const Segment = &.{.{}},
    edges: [2]Edge = .{ .{}, .{} },
    index: u32,
    count: u32,
    back: bool = false,
};

/// Whether a style draws rules in any gap: a style but `none` or
/// `hidden` in either axis's list - the column one's initial value is
/// `none`, so is the row one's.
pub fn any(style: *const css.Style) bool {
    const g = style.gaps;
    return listDraws(g.column) or listDraws(g.row);
}

fn listDraws(r: css.GapRules) bool {
    const styles = r.styles.items orelse return false;
    for (styles[0..r.styles.count]) |s| {
        if (s != .none and s != .hidden) return true;
    }
    return false;
}

/// Whether a style uses any of what came with 1.42 for the rules
/// between a multi-column container's columns: more than one value, a
/// rule between its rows, or `rule-break`, the insets or
/// `rule-visibility-items` not initial. Without, the columns' rules are
/// as before (`columns.zig`).
pub fn newInColumns(style: *const css.Style) bool {
    const g = style.gaps;
    if (g.column.widths.count > 1 or g.column.styles.count > 1 or g.column.colours.count > 1) return true;
    if (listDraws(g.row)) return true;
    const c = g.column;
    if (c.rule_break != .normal or c.visibility != .normal) return true;
    for ([_]css.RuleInset{ c.cap[0], c.cap[1], c.junction[0], c.junction[1] }) |i| {
        if (i.overlap_join or i.value.kind != .length or i.value.px != 0) return true;
    }
    return false;
}

/// The values for gap `index` of `count` from a list (§4.6): by its
/// place among the leading values, the trailing ones, or those of the
/// auto repeat between; the list cycled where it has none.
pub fn valueOf(comptime T: type, list: css.GapList(T), index: u32, count: u32, initial: T) T {
    const n = list.count;
    const items = list.items orelse return initial;
    if (n == 0) return initial;
    if (list.auto_count == 0) return items[index % n];
    const leading = list.auto_at;
    const trailing = n - leading - list.auto_count;
    if (index < leading) return items[index];
    const trailing_from = @max(leading, count -| trailing);
    if (index >= trailing_from and trailing > 0) return items[leading + list.auto_count + (index - trailing_from) % trailing];
    return items[leading + (index - leading) % list.auto_count];
}

/// A gap's rule as its lists give it: its width in 64ths, its style
/// and colour; null where it draws none.
pub const Look = struct { width: i32, style: css.BorderStyle, colour: css.Colour };

pub fn lookOf(r: *const css.GapRules, index: u32, count: u32) ?Look {
    const style = valueOf(css.BorderStyle, r.styles, index, count, .none);
    if (style == .none or style == .hidden) return null;
    const width = valueOf(f32, r.widths, index, count, 3);
    if (width <= 0) return null;
    return .{ .width = seam.fromPx(width), .style = style, .colour = valueOf(css.Colour, r.colours, index, count, .{ .current = true }) };
}

/// The rule width a gap draws, 0 for none: what `overlap-join` reaches
/// over.
pub fn widthOf(r: *const css.GapRules, index: u32, count: u32) i32 {
    const look = lookOf(r, index, count) orelse return 0;
    return look.width;
}

/// What `rule-break` comes to in a kind of container (§3.2).
fn breakOf(kind: Kind, axis: Axis, b: css.RuleBreak) css.RuleBreak {
    if (b != .normal) return b;
    return switch (kind) {
        .grid => .normal,
        .flex => .none,
        .multicol => if (axis == .column) .intersection else .none,
    };
}

/// What `rule-visibility-items` comes to (§3.4): `all` for a flex
/// container, which it does not apply to.
fn visibilityOf(kind: Kind, axis: Axis, v: css.RuleVisibility) css.RuleVisibility {
    if (kind == .flex) return .all;
    if (v != .normal) return v;
    return if (kind == .multicol and axis == .column) .between else .all;
}

/// Whether a segment shows its rule by its areas.
fn visible(v: css.RuleVisibility, s: Segment) bool {
    return switch (v) {
        .all, .normal => true,
        .around => s.before or s.after,
        .between => s.before and s.after,
    };
}

/// Whether a segment of a gap of an axis of `rules` is drawn: no item
/// spans it, its areas show it. What the gaps crossing it ask of their
/// junctions (`Junction.touched`).
pub fn drawn(kind: Kind, axis: Axis, rules: *const css.GapRules, s: Segment) bool {
    const b = breakOf(kind, axis, rules.rule_break);
    if (b != .none and s.crossed) return false;
    return visible(visibilityOf(kind, axis, rules.visibility), s);
}

/// An inset of one end (§3.3), in 64ths along the gap, inwards.
/// How far a rule down the flow is set in from where a break of the
/// flow ends it - `end` - or begins it again: its cap inset, as at its
/// gap's own edge (`columns.breakGapRules`).
pub fn breakInset(l: *Layout, style: *const css.Style, end: bool) i32 {
    return insetOf(l, style.gaps.column.cap[@intFromBool(end)], false, 0, 0);
}

fn insetOf(l: *Layout, inset: css.RuleInset, junction: bool, cross: i32, cross_rule: i32) i32 {
    if (inset.overlap_join) {
        if (!junction) return 0;
        return -(@divTrunc(cross, 2) +| @divTrunc(cross_rule, 2));
    }
    return l.length(inset.value, cross);
}

/// The rules of `gap`, an axis's of a container of `kind` whose gaps'
/// rules are `rules`, added to `out` - `down` where the gap runs down the
/// frame.
pub fn decorate(l: *Layout, out: *List(GapRule), kind: Kind, axis: Axis, rules: *const css.GapRules, gap: Gap, down: bool) Error!void {
    const look = lookOf(rules, gap.index, gap.count) orelse return;
    const b = breakOf(kind, axis, rules.rule_break);
    const v = visibilityOf(kind, axis, rules.visibility);
    const segs = gap.segments;
    const n = segs.len;
    if (n == 0) return;
    // Where the rule before ended in a junction it joins over: one with
    // the next there, in a flex container.
    var join = Join{ .mark = out.len };
    var i: usize = 0;
    while (i < n) {
        const shown = visible(v, segs[i]) and (b == .none or !segs[i].crossed);
        if (!shown) {
            i += 1;
            continue;
        }
        var j = i;
        while (j + 1 < n) : (j += 1) {
            const next = segs[j + 1];
            if (!visible(v, next)) break;
            if (b != .none) {
                if (next.crossed) break;
                if (b == .intersection and !gap.junctions[j].flanked) break;
            }
        }
        try emit(l, out, kind, axis, rules, gap, look, i, j, b, v, down, &join);
        i = j + 1;
    }
}

/// The rule from segment `a`'s start to segment `z`'s end, its ends
/// inset.
/// The rules of a gap so far (`decorate`): from where in the list, and
/// whether the last ends with `overlap-join` in a junction.
const Join = struct { mark: usize, joined: bool = false };

fn emit(l: *Layout, out: *List(GapRule), kind: Kind, axis: Axis, rules: *const css.GapRules, gap: Gap, look: Look, a: usize, z: usize, b: css.RuleBreak, v: css.RuleVisibility, down: bool, join: *Join) Error!void {
    const segs = gap.segments;
    const shownAt = struct {
        fn f(s: Segment, br: css.RuleBreak, vis: css.RuleVisibility) bool {
            return visible(vis, s) and (br == .none or !s.crossed);
        }
    }.f;
    // The start: the gap's own, or the end of the junction before.
    var from: i32 = gap.start;
    var start_junction = false;
    var start_cross: i32 = 0;
    var start_rule: i32 = 0;
    if (a == 0) {
        const e = gap.edges[0];
        start_cross = e.cross;
        start_rule = e.cross_rule;
        start_junction = e.touched;
    } else {
        const jn = gap.junctions[a - 1];
        from = jn.to;
        start_cross = jn.to -| jn.from;
        start_rule = jn.cross_rule;
        start_junction = jn.touched or shownAt(segs[a - 1], b, v);
    }
    var to: i32 = gap.end;
    var end_junction = false;
    var end_cross: i32 = 0;
    var end_rule: i32 = 0;
    if (z + 1 >= segs.len) {
        const e = gap.edges[1];
        end_cross = e.cross;
        end_rule = e.cross_rule;
        end_junction = e.touched;
    } else {
        const jn = gap.junctions[z];
        to = jn.from;
        end_cross = jn.to -| jn.from;
        end_rule = jn.cross_rule;
        end_junction = jn.touched or shownAt(segs[z + 1], b, v);
    }
    const lo_end: usize = if (gap.back) 1 else 0;
    const hi_end: usize = 1 - lo_end;
    from +|= insetOf(l, if (start_junction) rules.junction[lo_end] else rules.cap[lo_end], start_junction, start_cross, start_rule);
    to -|= insetOf(l, if (end_junction) rules.junction[hi_end] else rules.cap[hi_end], end_junction, end_cross, end_rule);
    const low_inset = if (start_junction) rules.junction[lo_end] else rules.cap[lo_end];
    const high_inset = if (end_junction) rules.junction[hi_end] else rules.cap[hi_end];
    const joins_low = start_junction and low_inset.overlap_join;
    defer join.joined = end_junction and high_inset.overlap_join;
    if (to <= from) return;
    // One rule with the one before where both join over the junction
    // between and so meet, as Chrome 159 draws them in the gaps whose
    // `normal` is `none` - a flex container's, those between a
    // multi-column container's rows -: once, not twice where they
    // overlap (a grid's twice).
    if (breakOf(kind, axis, .normal) == .none and join.joined and joins_low and out.len > join.mark) {
        const prev = &out.items()[out.len - 1];
        const prev_to = if (down) prev.y +| prev.height else prev.x +| prev.width;
        if (from <= prev_to) {
            if (down) prev.height = @max(prev_to, to) -| prev.y else prev.width = @max(prev_to, to) -| prev.x;
            return;
        }
    }
    const middle = gap.lo +| @divTrunc(gap.hi -| gap.lo, 2);
    const at = middle -| @divTrunc(look.width, 2);
    var rule: GapRule = if (down)
        .{ .x = at, .y = from, .width = look.width, .height = to -| from, .style = look.style, .colour = look.colour, .down = true }
    else
        .{ .x = from, .y = at, .width = to -| from, .height = look.width, .style = look.style, .colour = look.colour, .down = false };
    rule.gap_before = at -| gap.lo;
    rule.gap_after = gap.hi -| (at +| look.width);
    try out.append(l.memory, rule);
}

/// The rules made kept in the layout's pool, the columns' and the rows'
/// in the order `rule-overlap` paints them.
pub fn keep(l: *Layout, style: *const css.Style, columns: []const GapRule, rows: []const GapRule) Error![]GapRule {
    const n = columns.len + rows.len;
    if (n == 0) return &.{};
    const kept = l.pool.alloc(GapRule, n) orelse return error.OutOfMemory;
    const first, const second = if (style.gaps.overlap == .column_over_row) .{ rows, columns } else .{ columns, rows };
    @memcpy(kept[0..first.len], first);
    @memcpy(kept[first.len..], second);
    return kept;
}

// --- grids ---------------------------------------------------------------

/// A grid's tracks along one axis as its layout placed them, those an
/// `auto-fit` collapsed left out: where each starts from the content
/// box's start side, and how long it is.
pub const Track = struct { at: i32, size: i32 };

/// An item's area in the tracks shown: its first column and row, and
/// one past its last.
pub const Area = struct { c0: u32, c1: u32, r0: u32, r1: u32 };

/// The most cells a grid's rules are worked out for.
const most_cells = 1 << 20;

/// The rules of a grid laid out: `columns` and `rows` its tracks shown,
/// `areas` its items', in a content box `width` wide at (`x0`, `y0`) in
/// its border box - from the right where `rtl`.
pub fn ofGrid(l: *Layout, box: *Box, columns: []const Track, rows: []const Track, areas: []const Area, x0: i32, y0: i32, width: i32, rtl: bool) Error!void {
    box.gap_rules = &.{};
    const nc = columns.len;
    const nr = rows.len;
    if (nc == 0 or nr == 0 or nc * nr > most_cells) return;
    const memory = l.memory;
    const cells = try cellsOf(memory, areas, nc, nr);
    defer memory.free(u32, cells);
    var col_rules: List(GapRule) = .{};
    defer col_rules.deinit(memory);
    var row_rules: List(GapRule) = .{};
    defer row_rules.deinit(memory);
    try gridRules(l, box.style, &col_rules, &row_rules, columns, rows, 0, @intCast(nr), cells);
    // Into the border box: from the right where it runs right to left.
    for (col_rules.items()) |*r| place(r, x0, y0, width, rtl);
    for (row_rules.items()) |*r| place(r, x0, y0, width, rtl);
    box.gap_rules = try keep(l, box.style, col_rules.items(), row_rules.items());
}

/// Which item holds each cell of a grid `nc` columns by `nr` rows wide,
/// row by row; `maxInt` for none. In `memory`, the caller's to free.
fn cellsOf(memory: memory_mod.Memory, areas: []const Area, nc: usize, nr: usize) Error![]u32 {
    const cells = memory.alloc(u32, nc * nr) orelse return error.OutOfMemory;
    @memset(cells, std.math.maxInt(u32));
    for (areas, 0..) |ar, k| {
        var r = ar.r0;
        while (r < @min(ar.r1, nr)) : (r += 1) {
            var c = ar.c0;
            while (c < @min(ar.c1, nc)) : (c += 1) cells[r * nc + c] = @intCast(k);
        }
    }
    return cells;
}

/// The rules of a grid's gaps along a stretch of its rows - all of them,
/// or those of one piece of it a break of the flow leaves
/// (`ofGridBroken`) -: `rows` those shown in it from the grid's row
/// `first_row` on, of `all_rows`, its gaps between those alone; `cells`
/// the whole grid's (`cellsOf`). In the content box, from its left.
fn gridRules(l: *Layout, style: *const css.Style, col_rules: *List(GapRule), row_rules: *List(GapRule), columns: []const Track, rows: []const Track, first_row: u32, all_rows: u32, cells: []const u32) Error!void {
    const nc = columns.len;
    const nr = rows.len;
    if (nc == 0 or nr == 0) return;
    const memory = l.memory;
    const none = std.math.maxInt(u32);
    const at = struct {
        fn f(cs: []const u32, w: usize, r: usize, c: usize) u32 {
            return cs[r * w + c];
        }
    }.f;
    const g = style.gaps;
    var junctions: List(Junction) = .{};
    defer junctions.deinit(memory);
    var segments: List(Segment) = .{};
    defer segments.deinit(memory);
    const base: usize = first_row;
    const top = rows[0].at;
    const bottom = rows[nr - 1].at +| rows[nr - 1].size;
    const first = columns[0].at;
    const last = columns[nc - 1].at +| columns[nc - 1].size;
    const row_count: u32 = all_rows -| 1;
    // A row gap's segment beside column `c` drawn: what a column gap's
    // junction there asks.
    const rowSeg = struct {
        fn f(cs: []const u32, w: usize, j: usize, c: usize) Segment {
            const a = cs[j * w + c];
            const z = cs[(j + 1) * w + c];
            return .{ .crossed = a != std.math.maxInt(u32) and a == z, .before = a != std.math.maxInt(u32), .after = z != std.math.maxInt(u32) };
        }
    }.f;
    const colSeg = struct {
        fn f(cs: []const u32, w: usize, r: usize, k: usize) Segment {
            const a = cs[r * w + k];
            const z = cs[r * w + k + 1];
            return .{ .crossed = a != std.math.maxInt(u32) and a == z, .before = a != std.math.maxInt(u32), .after = z != std.math.maxInt(u32) };
        }
    }.f;
    // The gaps between columns, down the rows.
    if (listDraws(g.column) and nc > 1) {
        const count: u32 = @intCast(nc - 1);
        for (0..nc - 1) |k| {
            junctions.clear();
            segments.clear();
            for (0..nr) |lr| {
                const r = base + lr;
                try segments.append(memory, colSeg(cells, nc, r, k));
                if (lr + 1 < nr) {
                    const j_from = rows[lr].at +| rows[lr].size;
                    const j_to = rows[lr + 1].at;
                    // Flanked: an item on each side spans the row gap.
                    const left_item = at(cells, nc, r, k);
                    const right_item = at(cells, nc, r, k + 1);
                    const flanked = left_item != none and left_item == at(cells, nc, r + 1, k) and right_item != none and right_item == at(cells, nc, r + 1, k + 1);
                    const row_index: u32 = @intCast(r);
                    const touched = listDraws(g.row) and lookOf(&g.row, row_index, row_count) != null and
                        (drawn(.grid, .row, &g.row, rowSeg(cells, nc, r, k)) or drawn(.grid, .row, &g.row, rowSeg(cells, nc, r, k + 1)));
                    try junctions.append(memory, .{ .from = j_from, .to = j_to, .flanked = flanked, .touched = touched, .cross_rule = widthOf(&g.row, row_index, row_count) });
                }
            }
            const lo = columns[k].at +| columns[k].size;
            const hi = columns[k + 1].at;
            try decorate(l, col_rules, .grid, .column, &g.column, .{
                .lo = lo,
                .hi = hi,
                .start = top,
                .end = bottom,
                .junctions = junctions.items(),
                .segments = segments.items(),
                .index = @intCast(k),
                .count = count,
            }, true);
        }
    }
    // The gaps between rows, across the columns.
    if (listDraws(g.row) and nr > 1) {
        for (0..nr - 1) |lj| {
            const j = base + lj;
            junctions.clear();
            segments.clear();
            for (0..nc) |c| {
                try segments.append(memory, rowSeg(cells, nc, j, c));
                if (c + 1 < nc) {
                    const j_from = columns[c].at +| columns[c].size;
                    const j_to = columns[c + 1].at;
                    const above = at(cells, nc, j, c);
                    const below = at(cells, nc, j + 1, c);
                    const flanked = above != none and above == at(cells, nc, j, c + 1) and below != none and below == at(cells, nc, j + 1, c + 1);
                    const col_index: u32 = @intCast(c);
                    const col_count: u32 = @intCast(nc - 1);
                    const touched = listDraws(g.column) and lookOf(&g.column, col_index, col_count) != null and
                        (drawn(.grid, .column, &g.column, colSeg(cells, nc, j, c)) or drawn(.grid, .column, &g.column, colSeg(cells, nc, j + 1, c)));
                    try junctions.append(memory, .{ .from = j_from, .to = j_to, .flanked = flanked, .touched = touched, .cross_rule = widthOf(&g.column, col_index, col_count) });
                }
            }
            const lo = rows[lj].at +| rows[lj].size;
            const hi = rows[lj + 1].at;
            try decorate(l, row_rules, .grid, .row, &g.row, .{
                .lo = lo,
                .hi = hi,
                .start = first,
                .end = last,
                .junctions = junctions.items(),
                .segments = segments.items(),
                .index = @intCast(j),
                .count = row_count,
            }, false);
        }
    }
}

/// A grid laid out in a multi-column container's flow, as its rules are
/// worked out again once the flow is broken (`ofGridBroken`): its tracks
/// shown and its items' areas (`ofGrid`), its items and where their
/// margin boxes were down its border box (`was`), in the layout's memory
/// till the container's layout ends (`Layout.gap_grids`).
pub const GridPlan = struct {
    box: *Box,
    columns: []Track,
    rows: []Track,
    areas: []Area,
    items: []*Box,
    was: [][2]i32,
    x0: i32,
    y0: i32,
    width: i32,
    rtl: bool,

    pub fn destroy(kept: *GridPlan, memory: memory_mod.Memory) void {
        memory.free(Track, kept.columns);
        memory.free(Track, kept.rows);
        memory.free(Area, kept.areas);
        memory.free(*Box, kept.items);
        memory.free([2]i32, kept.was);
        memory.destroy(GridPlan, kept);
    }
};

/// A grid's or a flex container's plan (`GridPlan`, `FlexPlan`).
pub const Plan = union(enum) {
    grid: *GridPlan,
    flex: *FlexPlan,

    fn box(p: Plan) *Box {
        return switch (p) {
            inline else => |x| x.box,
        };
    }

    fn destroy(p: Plan, memory: memory_mod.Memory) void {
        switch (p) {
            inline else => |x| x.destroy(memory),
        }
    }
};

/// The grids and flex containers laid out in a multi-column container's
/// flow (`Layout.gap_grids`), the last of a box its own.
pub const Plans = struct {
    list: List(Plan) = .{},

    pub fn deinit(plans: *Plans, memory: memory_mod.Memory) void {
        for (plans.list.items()) |p| p.destroy(memory);
        plans.list.deinit(memory);
    }
};

/// A grid's plan kept where it is laid out in a multi-column
/// container's flow (`Layout.gap_grids`); none else.
pub fn plan(l: *Layout, box: *Box, columns: []const Track, rows: []const Track, areas: []const Area, items: []const *Box, x0: i32, y0: i32, width: i32, rtl: bool) Error!void {
    const plans = l.gap_grids orelse return;
    const memory = l.memory;
    const p = memory.create(GridPlan) orelse return error.OutOfMemory;
    p.* = .{ .box = box, .columns = &.{}, .rows = &.{}, .areas = &.{}, .items = &.{}, .was = &.{}, .x0 = x0, .y0 = y0, .width = width, .rtl = rtl };
    errdefer p.destroy(memory);
    p.columns = try dupe(Track, memory, columns);
    p.rows = try dupe(Track, memory, rows);
    p.areas = try dupe(Area, memory, areas);
    p.items = try dupe(*Box, memory, items);
    p.was = memory.alloc([2]i32, items.len) orelse return error.OutOfMemory;
    for (items, p.was) |it, *w| w.* = marginBox(it);
    try plans.list.append(memory, .{ .grid = p });
}

fn dupe(comptime T: type, memory: memory_mod.Memory, from: []const T) Error![]T {
    const out = memory.alloc(T, from.len) orelse return error.OutOfMemory;
    @memcpy(out, from);
    return out;
}

/// A box's margin box down its parent's border box: its top and bottom.
fn marginBox(b: *const Box) [2]i32 {
    return .{ b.y -| b.margin[box_mod.top], b.y +| b.height +| b.margin[box_mod.bottom] };
}

/// The plan kept last for a box (`plan`, `planFlex`); null for none.
pub fn planOf(plans: *const Plans, box: *const Box) ?Plan {
    var i = plans.list.len;
    while (i > 0) {
        i -= 1;
        const p = plans.list.items()[i];
        if (p.box() == box) return p;
    }
    return null;
}

/// The rules of a box whose border box is `fy` down a multi-column
/// container's flow broken into `pieces`, by its plan (`ofGridBroken`,
/// `ofFlexBroken`); null where no break goes through it.
pub fn ofBroken(l: *Layout, p: Plan, fy: i32, pieces: []const Stretch) Error!?[]GapRule {
    return switch (p) {
        .grid => |g| ofGridBroken(l, g, fy, pieces),
        .flex => |f| ofFlexBroken(l, f, fy, pieces),
    };
}

/// Whether a break between `pieces` goes through a box `fy` down the
/// flow, `height` high.
fn through(fy: i32, height: i32, pieces: []const Stretch) bool {
    if (pieces.len < 2) return false;
    for (pieces[0 .. pieces.len - 1]) |pc| {
        if (pc.bottom > fy and pc.bottom < fy +| height) return true;
    }
    return false;
}

/// A piece of the flow a break of it leaves: from `top` to `bottom`
/// down it (`box.Piece`).
pub const Stretch = struct { top: i32, bottom: i32 };

/// The rules of a grid whose border box is `fy` down a multi-column
/// container's flow broken into `pieces`, as Chrome 159 draws them
/// (csswg-drafts#11520): each piece of the grid a grid of its own rows,
/// its rules down it from the piece's start to its end; a row gap a
/// break is in or at the edge of suppressed - no rule in it, nor a
/// junction -; the rows where its items were moved to, an empty one
/// after the row before as far as before, at the next piece's top where
/// a break is in the gap between. Null where no break goes through it.
pub fn ofGridBroken(l: *Layout, p: *const GridPlan, fy: i32, pieces: []const Stretch) Error!?[]GapRule {
    const nc = p.columns.len;
    const nr = p.rows.len;
    if (nc == 0 or nr == 0 or nc * nr > most_cells or pieces.len < 2) return null;
    const box = p.box;
    if (!through(fy, box.height, pieces)) return null;
    const memory = l.memory;
    // Each row's top and end down the flow as the items were moved.
    const tops = memory.alloc(i32, nr) orelse return error.OutOfMemory;
    defer memory.free(i32, tops);
    const ends = memory.alloc(i32, nr) orelse return error.OutOfMemory;
    defer memory.free(i32, ends);
    for (0..nr) |r| {
        const old_top = p.y0 +| p.rows[r].at;
        const old_end = old_top +| p.rows[r].size;
        var top: ?i32 = null;
        for (p.areas, p.items, p.was) |ar, it, w| {
            if (ar.r0 != r) continue;
            const now = marginBox(it);
            const t = old_top +| (now[0] -| w[0]);
            top = if (top) |x| @min(x, t) else t;
        }
        var t = if (top) |x| fy +| x else if (r == 0) fy +| old_top else empty: {
            const prev_old_end = p.y0 +| p.rows[r - 1].at +| p.rows[r - 1].size;
            const from = ends[r - 1];
            const to = from +| (old_top -| prev_old_end);
            // A break in the gap: the row at the next piece's top.
            for (pieces[0 .. pieces.len - 1], pieces[1..]) |pc, next| {
                if (from <= pc.bottom and to >= pc.bottom) break :empty next.top;
            }
            break :empty to;
        };
        if (r > 0) t = @max(t, ends[r - 1]);
        tops[r] = t;
        var e = t +| (old_end -| old_top);
        // Grown where an item that ends in it was broken.
        for (p.areas, p.items, p.was) |ar, it, w| {
            if (ar.r1 != r + 1) continue;
            const now = marginBox(it);
            e = @max(e, fy +| now[1] +| (old_end -| w[1]));
        }
        ends[r] = e;
    }
    const cells = try cellsOf(memory, p.areas, nc, nr);
    defer memory.free(u32, cells);
    var col_rules: List(GapRule) = .{};
    defer col_rules.deinit(memory);
    var row_rules: List(GapRule) = .{};
    defer row_rules.deinit(memory);
    var local: List(Track) = .{};
    defer local.deinit(memory);
    const grid_top = tops[0];
    const grid_end = ends[nr - 1];
    // Whether the gap after row `r` is suppressed: a break in it or at
    // its edge.
    const Suppressed = struct {
        fn of(ps: []const Stretch, ts: []const i32, es: []const i32, r: usize) bool {
            for (ps[0 .. ps.len - 1]) |pc| {
                if (es[r] <= pc.bottom and ts[r + 1] >= pc.bottom) return true;
            }
            return false;
        }
    };
    var r: usize = 0;
    for (pieces, 0..) |pc, k| {
        const last_piece = k + 1 == pieces.len;
        const from = @max(grid_top, if (k == 0) grid_top else pc.top);
        const to = if (last_piece) grid_end else @min(grid_end, pc.bottom);
        if (to <= from or r >= nr) continue;
        // The rows in it: from the first that ends below its top.
        while (r < nr and ends[r] <= from and !(ends[r] == tops[r] and tops[r] == from)) r += 1;
        if (r >= nr) break;
        const first = r;
        local.clear();
        var lr = r;
        while (lr < nr and tops[lr] < to) : (lr += 1) {
            if (lr > first and Suppressed.of(pieces, tops, ends, lr - 1)) break;
            const t = @max(tops[lr], from);
            const e = @min(ends[lr], to);
            try local.append(memory, .{ .at = t -| fy -| p.y0, .size = @max(0, e -| t) });
        }
        if (local.len == 0) continue;
        // To the piece's end where the grid goes on past it.
        const tail = &local.items()[local.len - 1];
        if (!last_piece and grid_end > pc.bottom) tail.size = @max(tail.size, to -| fy -| p.y0 -| tail.at);
        try gridRules(l, box.style, &col_rules, &row_rules, p.columns, local.items(), @intCast(first), @intCast(nr), cells);
        // The next piece from the row this one ends in, where it goes on.
        r = lr;
        if (lr > first and lr - 1 < nr and ends[lr - 1] > to) r = lr - 1;
    }
    for (col_rules.items()) |*rule| place(rule, p.x0, p.y0, p.width, p.rtl);
    for (row_rules.items()) |*rule| place(rule, p.x0, p.y0, p.width, p.rtl);
    return try keep(l, box.style, col_rules.items(), row_rules.items());
}

fn place(r: *GapRule, x0: i32, y0: i32, width: i32, rtl: bool) void {
    r.x = if (rtl) x0 +| width -| r.x -| r.width else x0 +| r.x;
    r.y +|= y0;
}

// --- flex containers -----------------------------------------------------

/// A flex line as its container placed it: from its cross-start, the
/// stretch across it holds; its items' margin boxes along the main axis
/// from the main-start (`FlexItem`), in their order.
pub const FlexLine = struct { cross: [2]i32, first: usize, count: usize };
pub const FlexItem = [2]i32;

/// How a flex container lies: its main axis across its frame
/// (`horizontal`), each axis's start at its end, its content box's size
/// along each, and where that is in its border box. `rtl`: its lines run
/// right to left.
pub const FlexFrame = struct {
    horizontal: bool,
    main_reverse: bool,
    cross_reverse: bool,
    main: i32,
    cross: i32,
    x0: i32,
    y0: i32,
    rtl: bool,
};

fn turned(at: [2]i32, size: i32, reverse: bool) [2]i32 {
    return if (reverse) .{ size -| at[1], size -| at[0] } else at;
}

/// The rules of a flex container laid out (§3.1 for flex containers):
/// between the items of each line - its gaps along the main axis, as
/// long as the line is thick -, and between the lines, along the whole
/// main axis, crossed where the gaps of the lines beside meet them.
/// The gaps of each kind numbered across the lines in the order they
/// are placed (§4.6).
pub fn ofFlex(l: *Layout, box: *Box, lines: []const FlexLine, items: []const FlexItem, f: FlexFrame) Error!void {
    box.gap_rules = &.{};
    const memory = l.memory;
    // Each line's stretch across, and each item along, where they are
    // in the frame.
    const spans = memory.alloc([2]i32, lines.len) orelse return error.OutOfMemory;
    defer memory.free([2]i32, spans);
    for (lines, spans) |ln, *sp| sp.* = turned(ln.cross, f.cross, f.cross_reverse);
    const along = memory.alloc(FlexItem, items.len) orelse return error.OutOfMemory;
    defer memory.free(FlexItem, along);
    for (items, along) |it, *a| a.* = turned(it, f.main, f.main_reverse);
    const gap_after = memory.alloc(u32, items.len) orelse return error.OutOfMemory;
    defer memory.free(u32, gap_after);
    const main_count = gapsAfter(lines, gap_after);
    const line_index = memory.alloc(u32, lines.len) orelse return error.OutOfMemory;
    defer memory.free(u32, line_index);
    for (line_index, 0..) |*x, k| x.* = @intCast(k);
    var main_out: List(GapRule) = .{};
    defer main_out.deinit(memory);
    var cross_out: List(GapRule) = .{};
    defer cross_out.deinit(memory);
    try flexRules(l, box.style, &main_out, &cross_out, .{
        .lines = lines,
        .spans = spans,
        .along = along,
        .gap_after = gap_after,
        .line_index = line_index,
        .main_count = main_count,
        .cross_count = @intCast(lines.len -| 1),
        .main_from = 0,
        .main_to = f.main,
    }, f);
    box.gap_rules = try keepFlex(l, box.style, &main_out, &cross_out, f);
}

/// The number of the gap after each item in its line (`gap_after`),
/// none for its last; how many there are.
fn gapsAfter(lines: []const FlexLine, gap_after: []u32) u32 {
    @memset(gap_after, none_gap);
    var n: u32 = 0;
    for (lines) |ln| {
        if (ln.count < 2) continue;
        for (ln.first..ln.first + ln.count - 1) |i| {
            gap_after[i] = n;
            n += 1;
        }
    }
    return n;
}

const none_gap = std.math.maxInt(u32);

/// The rules made into the border box (`f.x0`, `f.y0`), kept in the
/// order they are painted (`keep`).
fn keepFlex(l: *Layout, style: *const css.Style, main_out: *List(GapRule), cross_out: *List(GapRule), f: FlexFrame) Error![]GapRule {
    // `decorate` lays a gap down the frame or across it, so its rules
    // are in the frame already.
    for ([_][]GapRule{ main_out.items(), cross_out.items() }) |list| {
        for (list) |*r| {
            r.x +|= f.x0;
            r.y +|= f.y0;
        }
    }
    const columns_out, const rows_out = if (f.horizontal) .{ main_out.items(), cross_out.items() } else .{ cross_out.items(), main_out.items() };
    return keep(l, style, columns_out, rows_out);
}

/// What a flex container's rules are worked out from (`flexRules`): its
/// lines - all, or those of a piece a break of the flow leaves - and
/// their stretches across in the frame (`spans`), its items' along it
/// (`along`), each item's gap after it in its line by its number
/// (`gap_after`, `none_gap` for none) and each line's (`line_index`),
/// how many of each kind the container has, and from where to where
/// along the main axis the gaps between lines run.
const FlexView = struct {
    lines: []const FlexLine,
    spans: []const [2]i32,
    along: []const FlexItem,
    gap_after: []const u32,
    line_index: []const u32,
    main_count: u32,
    cross_count: u32,
    main_from: i32,
    main_to: i32,
};

fn flexRules(l: *Layout, style: *const css.Style, main_out: *List(GapRule), cross_out: *List(GapRule), v: FlexView, f: FlexFrame) Error!void {
    const memory = l.memory;
    const g = style.gaps;
    // Between items: column gaps in a row, row gaps in a column.
    const main_axis: Axis = if (f.horizontal) .column else .row;
    const cross_axis: Axis = if (f.horizontal) .row else .column;
    const main_rules = if (f.horizontal) &g.column else &g.row;
    const cross_rules = if (f.horizontal) &g.row else &g.column;
    const spans = v.spans;
    var main_gaps: List(MainGap) = .{};
    defer main_gaps.deinit(memory);
    for (v.lines, 0..) |ln, k| {
        if (ln.count < 2) continue;
        for (ln.first..ln.first + ln.count - 1) |i| {
            const index = v.gap_after[i];
            if (index == none_gap) continue;
            const a = v.along[i];
            const z = v.along[i + 1];
            const between: [2]i32 = if (a[1] <= z[0]) .{ a[1], z[0] } else .{ z[1], a[0] };
            try main_gaps.append(memory, .{ .line = @intCast(k), .index = index, .along = .{ @min(between[0], between[1]), @max(between[0], between[1]) } });
        }
    }
    // Whether the lines `k` and `k + 1` of the view have a gap between
    // them: they are next to each other in the container.
    const nextTo = struct {
        fn of(li: []const u32, k: usize) bool {
            return li[k + 1] == li[k] + 1;
        }
    }.of;
    // The gap between lines `k` and `k + 1` in the frame.
    const crossGap = struct {
        fn of(sp: []const [2]i32, k: usize) [2]i32 {
            const a = sp[k];
            const b = sp[k + 1];
            return if (a[1] <= b[0]) .{ a[1], b[0] } else .{ b[1], a[0] };
        }
    }.of;
    if (listDraws(main_rules.*)) {
        for (main_gaps.items()) |mg| {
            const k = mg.line;
            const span = spans[k];
            var edges: [2]Edge = .{ .{}, .{} };
            // The gaps between lines its ends meet.
            for ([_]?usize{ if (k > 0) k - 1 else null, if (k + 1 < v.lines.len) k else null }) |maybe| {
                const c = maybe orelse continue;
                if (!nextTo(v.line_index, c)) continue;
                const cg = crossGap(spans, c);
                const look = lookOf(cross_rules, v.line_index[c], v.cross_count);
                const edge = Edge{ .cross = cg[1] -| cg[0], .cross_rule = if (look) |lk| lk.width else 0, .touched = look != null };
                if (cg[1] <= span[0]) edges[0] = edge else edges[1] = edge;
            }
            try decorate(l, main_out, .flex, main_axis, main_rules, .{
                .lo = mg.along[0],
                .hi = mg.along[1],
                .start = span[0],
                .end = span[1],
                .edges = edges,
                .index = mg.index,
                .count = v.main_count,
                .back = !f.horizontal and f.rtl,
            }, f.horizontal);
        }
    }
    if (listDraws(cross_rules.*) and v.lines.len > 1) {
        var junctions: List(Junction) = .{};
        defer junctions.deinit(memory);
        var segments: List(Segment) = .{};
        defer segments.deinit(memory);
        for (0..v.lines.len - 1) |k| {
            if (!nextTo(v.line_index, k)) continue;
            junctions.clear();
            segments.clear();
            // Where the gaps of the lines beside meet it, merged where
            // they overlap.
            for (main_gaps.items()) |mg| {
                if (mg.line != k and mg.line != k + 1) continue;
                const look = lookOf(main_rules, mg.index, v.main_count);
                try addJunction(memory, &junctions, .{ .from = mg.along[0], .to = mg.along[1], .touched = look != null, .cross_rule = if (look) |lk| lk.width else 0 });
            }
            for (0..junctions.len + 1) |_| try segments.append(memory, .{});
            const cg = crossGap(spans, k);
            try decorate(l, cross_out, .flex, cross_axis, cross_rules, .{
                .lo = cg[0],
                .hi = cg[1],
                .start = v.main_from,
                .end = v.main_to,
                .junctions = junctions.items(),
                .segments = segments.items(),
                .index = v.line_index[k],
                .count = v.cross_count,
                .back = f.horizontal and f.rtl,
            }, !f.horizontal);
        }
    }
}

const MainGap = struct { line: u32, index: u32, along: [2]i32 };

/// A flex container laid out in a multi-column container's flow, as its
/// rules are worked out again once the flow is broken (`ofFlexBroken`):
/// its lines and its items as `ofFlex` has them, its item boxes and
/// where their margin boxes were down its border box (`was`).
pub const FlexPlan = struct {
    box: *Box,
    lines: []FlexLine,
    items: []FlexItem,
    boxes: []*Box,
    was: [][2]i32,
    frame: FlexFrame,

    pub fn destroy(kept: *FlexPlan, memory: memory_mod.Memory) void {
        memory.free(FlexLine, kept.lines);
        memory.free(FlexItem, kept.items);
        memory.free(*Box, kept.boxes);
        memory.free([2]i32, kept.was);
        memory.destroy(FlexPlan, kept);
    }
};

/// A flex container's plan kept where it is laid out in a multi-column
/// container's flow (`Layout.gap_grids`); none else, nor in a vertical
/// frame.
pub fn planFlex(l: *Layout, box: *Box, lines: []const FlexLine, items: []const FlexItem, boxes: []const *Box, f: FlexFrame) Error!void {
    const plans = l.gap_grids orelse return;
    const memory = l.memory;
    const p = memory.create(FlexPlan) orelse return error.OutOfMemory;
    p.* = .{ .box = box, .lines = &.{}, .items = &.{}, .boxes = &.{}, .was = &.{}, .frame = f };
    errdefer p.destroy(memory);
    p.lines = try dupe(FlexLine, memory, lines);
    p.items = try dupe(FlexItem, memory, items);
    p.boxes = try dupe(*Box, memory, boxes);
    p.was = memory.alloc([2]i32, boxes.len) orelse return error.OutOfMemory;
    for (boxes, p.was) |it, *w| w.* = marginBox(it);
    try plans.list.append(memory, .{ .flex = p });
}

/// The rules of a flex container whose border box is `fy` down a
/// multi-column container's flow broken into `pieces`, as Chrome 159
/// draws them: each piece of it a flex container of its own - in a row
/// its lines there, cut to it, the gaps between those alone; in a column
/// its items there, cut to it, the gaps between those of a line alone,
/// and the gaps between its lines along the piece -, a gap a break is in
/// none. Null where no break goes through it.
pub fn ofFlexBroken(l: *Layout, p: *const FlexPlan, fy: i32, pieces: []const Stretch) Error!?[]GapRule {
    const box = p.box;
    const f = p.frame;
    if (p.lines.len == 0 or !through(fy, box.height, pieces)) return null;
    const memory = l.memory;
    const n_lines = p.lines.len;
    const n_items = p.boxes.len;
    // Down the content box from its top, as the frame has it.
    const top0 = fy +| f.y0;
    const spans = memory.alloc([2]i32, n_lines) orelse return error.OutOfMemory;
    defer memory.free([2]i32, spans);
    const along = memory.alloc(FlexItem, n_items) orelse return error.OutOfMemory;
    defer memory.free(FlexItem, along);
    for (p.lines, spans) |ln, *sp| sp.* = turned(ln.cross, f.cross, f.cross_reverse);
    for (p.items, along) |it, *a| a.* = turned(it, f.main, f.main_reverse);
    if (f.horizontal) {
        // A row's lines down the frame where their items were moved to.
        for (p.lines, spans) |ln, *sp| {
            const old = sp.*;
            var d: ?i32 = null;
            for (ln.first..ln.first + ln.count) |i| {
                const dy = marginBox(p.boxes[i])[0] -| p.was[i][0];
                d = if (d) |x| @min(x, dy) else dy;
            }
            const shift = d orelse 0;
            var e = old[1] +| shift;
            for (ln.first..ln.first + ln.count) |i| e = @max(e, marginBox(p.boxes[i])[1] -| f.y0 +| (old[1] -| (p.was[i][1] -| f.y0)));
            sp.* = .{ old[0] +| shift, e };
        }
    } else {
        // A column's items down the frame where they were moved to.
        for (p.boxes, along) |b, *a| {
            const m = marginBox(b);
            a.* = .{ m[0] -| f.y0, m[1] -| f.y0 };
        }
    }
    const gap_after = memory.alloc(u32, n_items) orelse return error.OutOfMemory;
    defer memory.free(u32, gap_after);
    const main_count = gapsAfter(p.lines, gap_after);
    const cross_count: u32 = @intCast(n_lines -| 1);
    var main_out: List(GapRule) = .{};
    defer main_out.deinit(memory);
    var cross_out: List(GapRule) = .{};
    defer cross_out.deinit(memory);
    var lines: List(FlexLine) = .{};
    defer lines.deinit(memory);
    var lspans: List([2]i32) = .{};
    defer lspans.deinit(memory);
    var litems: List(FlexItem) = .{};
    defer litems.deinit(memory);
    var lgaps: List(u32) = .{};
    defer lgaps.deinit(memory);
    var lindex: List(u32) = .{};
    defer lindex.deinit(memory);
    // The content box down the flow, from its top to its end.
    const bottom_edges = box.border[box_mod.bottom] +| box.padding[box_mod.bottom];
    var content: [2]i32 = .{ top0, fy +| box.height -| bottom_edges };
    if (f.horizontal) {
        content = .{ std.math.maxInt(i32), std.math.minInt(i32) };
        for (spans) |sp| content = .{ @min(content[0], top0 +| sp[0]), @max(content[1], top0 +| sp[1]) };
    }
    for (pieces, 0..) |pc, k| {
        const from = if (k == 0) content[0] else @max(content[0], pc.top);
        const to = if (k + 1 == pieces.len) content[1] else @min(content[1], pc.bottom);
        if (to <= from) continue;
        // From the content box's top.
        const lo = from -| top0;
        const hi = to -| top0;
        lines.clear();
        lspans.clear();
        litems.clear();
        lgaps.clear();
        lindex.clear();
        for (p.lines, spans, 0..) |ln, sp, li| {
            if (f.horizontal) {
                if (sp[1] <= lo or sp[0] >= hi) continue;
                // A line in a gap a break is in: none of the piece's.
                try lspans.append(memory, .{ @max(sp[0], lo), @min(sp[1], hi) });
                const first = litems.len;
                for (ln.first..ln.first + ln.count) |i| {
                    try litems.append(memory, along[i]);
                    try lgaps.append(memory, gap_after[i]);
                }
                try lines.append(memory, .{ .cross = .{ 0, 0 }, .first = first, .count = ln.count });
            } else {
                try lspans.append(memory, sp);
                const first = litems.len;
                var prev: ?usize = null;
                for (ln.first..ln.first + ln.count) |i| {
                    const a = along[i];
                    if (a[1] <= lo or a[0] >= hi) {
                        if (!(a[0] == a[1] and a[0] >= lo and a[0] < hi)) continue;
                    }
                    // The gap before it the one after the item before.
                    if (prev) |q| {
                        if (q + 1 != i) lgaps.items()[lgaps.len - 1] = none_gap;
                    }
                    try litems.append(memory, .{ @max(a[0], lo), @min(a[1], hi) });
                    try lgaps.append(memory, gap_after[i]);
                    prev = i;
                }
                if (lgaps.len > first) lgaps.items()[lgaps.len - 1] = none_gap;
                try lines.append(memory, .{ .cross = .{ 0, 0 }, .first = first, .count = litems.len - first });
            }
            try lindex.append(memory, @intCast(li));
        }
        if (lines.len == 0) continue;
        // In a row, the gap between two lines of the piece where no break
        // is in it - one is, between lines in pieces apart.
        try flexRules(l, box.style, &main_out, &cross_out, .{
            .lines = lines.items(),
            .spans = lspans.items(),
            .along = litems.items(),
            .gap_after = lgaps.items(),
            .line_index = lindex.items(),
            .main_count = main_count,
            .cross_count = cross_count,
            .main_from = if (f.horizontal) 0 else lo,
            .main_to = if (f.horizontal) f.main else hi,
        }, f);
    }
    return try keepFlex(l, box.style, &main_out, &cross_out, f);
}

/// A junction added in order along its gap, merged with those it
/// overlaps.
fn addJunction(memory: memory_mod.Memory, list: *List(Junction), j: Junction) Error!void {
    var i: usize = 0;
    while (i < list.len) : (i += 1) {
        const o = list.items()[i];
        if (j.to < o.from) break;
        if (j.from <= o.to) {
            const merged = Junction{
                .from = @min(o.from, j.from),
                .to = @max(o.to, j.to),
                .touched = o.touched or j.touched,
                .cross_rule = @max(o.cross_rule, j.cross_rule),
            };
            list.orderedRemove(i);
            return addJunction(memory, list, merged);
        }
    }
    try list.insert(memory, i, j);
}

// --- multi-column containers ---------------------------------------------

const ColumnRow = box_mod.ColumnRow;

/// Where column `k` of a row begins (`columns.Set.columnLeft`).
fn columnLeft(r: ColumnRow, k: u32) i32 {
    const n: i64 = @max(1, r.count);
    const share: i64 = @as(i64, @max(0, r.room)) +| r.gap;
    const along: i64 = if (r.width > 0)
        @divFloor(2 *| share *| k +| n, 2 *| n)
    else
        (@as(i64, r.width) +| r.gap) *| k;
    const x: i64 = if (r.rtl) @as(i64, r.x0) +| r.room -| r.width -| along else @as(i64, r.x0) +| along;
    return @intCast(std.math.clamp(x, std.math.minInt(i32) / 4, std.math.maxInt(i32) / 4));
}

/// The gap between columns `k` and `k + 1` of a row, left to right.
fn columnGap(r: ColumnRow, k: u32) [2]i32 {
    const a = columnLeft(r, k);
    const b = columnLeft(r, k + 1);
    return if (r.rtl) .{ b +| r.width, a } else .{ a +| r.width, b };
}

/// How many columns a row shows: as many as its `column-count` gives,
/// or as its flow fills - those alone where it gives none, as Chrome 159
/// has the gaps between them.
fn columnsOf(r: ColumnRow) u32 {
    return if (r.given) @max(r.count, r.used) else r.used;
}

/// Where a multi-column container is broken by one it is in: its first
/// break `first` down its border box, the next each `each` further
/// (`columns.Rows`); none where it is not.
pub const Outer = ?[2]i32;

/// Whether a break of the container it is in is from `from` to `to`
/// down a multi-column container, or at either end.
fn brokenAt(outer: Outer, from: i32, to: i32) bool {
    const o = outer orelse return false;
    if (o[1] <= 0) return from <= o[0] and o[0] <= to;
    if (to < o[0]) return false;
    const k = if (from <= o[0]) 0 else @divFloor(from -| o[0] +| o[1] -| 1, o[1]);
    return o[0] +| k *| o[1] <= to;
}

/// Whether the row after `a` among `rows` is below it in the same set,
/// a gap between - one a break of the container it is in takes, which
/// has its number still, as Chrome 159 counts it.
fn rowGapAfter(rows: []const ColumnRow, i: usize, outer: Outer) bool {
    if (i + 1 >= rows.len) return false;
    const a = rows[i];
    const b = rows[i + 1];
    if (a.set != b.set or a.continues) return false;
    return b.y > a.y +| a.height or brokenAt(outer, a.y +| a.height, b.y);
}

/// Whether the gap after row `i` is suppressed: a break of the container
/// it is in is in it, or at its edge (csswg-drafts#11520).
fn rowGapBroken(rows: []const ColumnRow, i: usize, outer: Outer) bool {
    const a = rows[i];
    return brokenAt(outer, a.y +| a.height, rows[i + 1].y);
}

/// The segment of column gap `k` of a row: the columns beside it hold
/// its flow, or not.
fn columnSegment(r: ColumnRow, k: u32) Segment {
    return .{ .before = k < r.used, .after = k + 1 < r.used };
}

/// The segment of a row gap beside column `c`: the columns above and
/// below hold the flow, or not.
fn rowSegment(a: ColumnRow, b: ColumnRow, c: u32) Segment {
    return .{ .before = c < a.used, .after = c < b.used };
}

/// The rules of a multi-column container laid out (`columns.zig`): in
/// the gaps between the columns of each of its rows, as high as the row,
/// numbered within it; in the gaps between its rows of a set that wraps
/// (`column-wrap`), across its content box, crossed where the gaps of
/// the rows above and below meet them, numbered down the container.
pub noinline fn ofMulticol(l: *Layout, box: *Box, rows: []const ColumnRow, outer: Outer) Error!void {
    box.gap_rules = &.{};
    const style = box.style;
    if (!any(style) or rows.len == 0) return;
    const memory = l.memory;
    const g = style.gaps;
    var row_count: u32 = 0;
    for (0..rows.len) |i| {
        if (rowGapAfter(rows, i, outer)) row_count += 1;
    }
    var col_out: List(GapRule) = .{};
    defer col_out.deinit(memory);
    var row_out: List(GapRule) = .{};
    defer row_out.deinit(memory);
    // The row gaps' numbers, by the row above each.
    const row_index = memory.alloc(u32, rows.len) orelse return error.OutOfMemory;
    defer memory.free(u32, row_index);
    var n: u32 = 0;
    for (0..rows.len) |i| {
        row_index[i] = n;
        if (rowGapAfter(rows, i, outer)) n += 1;
    }
    // Whether a row gap's segment beside column `c` is drawn.
    const rowDrawn = struct {
        fn of(gs: *const css.Gaps, rs: []const ColumnRow, i: usize, c: u32, index: u32, count: u32) bool {
            if (lookOf(&gs.row, index, count) == null) return false;
            if (c >= columnsOf(rs[i])) return false;
            return drawn(.multicol, .row, &gs.row, rowSegment(rs[i], rs[i + 1], c));
        }
    }.of;
    const colDrawn = struct {
        fn of(gs: *const css.Gaps, r: ColumnRow, k: u32) bool {
            const count = columnsOf(r) -| 1;
            if (k >= count or lookOf(&gs.column, k, count) == null) return false;
            return drawn(.multicol, .column, &gs.column, columnSegment(r, k));
        }
    }.of;
    if (listDraws(g.column)) {
        var columns: u32 = 0;
        for (rows) |r| columns = @max(columns, columnsOf(r));
        const count = columns -| 1;
        var junctions: List(Junction) = .{};
        defer junctions.deinit(memory);
        var segments: List(Segment) = .{};
        defer segments.deinit(memory);
        var k: u32 = 0;
        while (k < count) : (k += 1) {
            junctions.clear();
            segments.clear();
            // Down the rows: each a segment; a row gap between two of a
            // set a junction; a spanner between two sets a segment its
            // item crosses.
            for (rows, 0..) |r, i| {
                try segments.append(memory, if (k + 1 < columnsOf(r)) columnSegment(r, k) else .{ .before = false, .after = false });
                if (i + 1 >= rows.len) break;
                const below = rows[i + 1];
                const end = r.y +| r.height;
                if (rowGapAfter(rows, i, outer)) {
                    const index = row_index[i];
                    const broken = rowGapBroken(rows, i, outer);
                    try junctions.append(memory, .{
                        .from = end,
                        .to = below.y,
                        .touched = !broken and (rowDrawn(g, rows, i, k, index, row_count) or rowDrawn(g, rows, i, k + 1, index, row_count)),
                        .cross_rule = widthOf(&g.row, index, row_count),
                    });
                } else {
                    // The spanner crosses it where it is within the
                    // content box, as the spanner is - not a gap between
                    // columns past it.
                    const gap_at = columnGap(r, k);
                    const within = gap_at[0] >= r.x0 and gap_at[1] <= r.x0 +| r.room;
                    try junctions.append(memory, .{ .from = end, .to = end });
                    try segments.append(memory, if (within) .{ .crossed = true } else .{ .before = false, .after = false });
                    try junctions.append(memory, .{ .from = @max(end, below.y), .to = @max(end, below.y) });
                }
            }
            // Where the widest row has it.
            var at: [2]i32 = .{ 0, 0 };
            for (rows) |r| {
                if (k + 1 < columnsOf(r)) {
                    at = columnGap(r, k);
                    break;
                }
            }
            const last = rows[rows.len - 1];
            try decorate(l, &col_out, .multicol, .column, &g.column, .{
                .lo = at[0],
                .hi = at[1],
                .start = rows[0].y,
                .end = last.y +| last.height,
                .junctions = junctions.items(),
                .segments = segments.items(),
                .index = k,
                .count = count,
            }, true);
        }
    }
    if (listDraws(g.row) and row_count > 0) {
        var junctions: List(Junction) = .{};
        defer junctions.deinit(memory);
        var segments: List(Segment) = .{};
        defer segments.deinit(memory);
        for (0..rows.len) |i| {
            if (!rowGapAfter(rows, i, outer) or rowGapBroken(rows, i, outer)) continue;
            const a = rows[i];
            const b = rows[i + 1];
            junctions.clear();
            segments.clear();
            const columns = @max(columnsOf(a), columnsOf(b));
            // Left to right: the columns, and the gaps between.
            var p: u32 = 0;
            while (p < columns) : (p += 1) {
                const c = if (a.rtl) columns - 1 - p else p;
                try segments.append(memory, rowSegment(a, b, c));
                if (p + 1 < columns) {
                    const k = if (a.rtl) c - 1 else c;
                    const at = columnGap(a, k);
                    const above = colDrawn(g, a, k);
                    const below = colDrawn(g, b, k);
                    const a_count = columnsOf(a) -| 1;
                    const b_count = columnsOf(b) -| 1;
                    const wide = @max(if (k < a_count) widthOf(&g.column, k, a_count) else 0, if (k < b_count) widthOf(&g.column, k, b_count) else 0);
                    try junctions.append(memory, .{ .from = at[0], .to = at[1], .touched = above or below, .cross_rule = wide });
                }
            }
            try decorate(l, &row_out, .multicol, .row, &g.row, .{
                .lo = a.y +| a.height,
                .hi = b.y,
                .start = a.x0,
                .end = a.x0 +| a.room,
                .junctions = junctions.items(),
                .segments = segments.items(),
                .index = row_index[i],
                .count = row_count,
                .back = a.rtl,
            }, false);
        }
    }
    box.gap_rules = try keep(l, style, col_out.items(), row_out.items());
}
