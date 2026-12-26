// SPDX-License-Identifier: MIT
//! Grids (CSS Grid 2): a grid container's children - its grid items -
//! placed in the cells of its rows and columns, the tracks sized to what
//! is in them.
//!
//! **The items** are its children in the flow, in the order `order`
//! gives them, the tree's where it gives the same; each lays out what it
//! holds as a flow root, floats not, and makes a stacking context of its
//! `z-index` (`build.zig`, which puts each run of text among them in an
//! anonymous block of its own, as it does a flex container's).
//!
//! **The explicit grid** (§7) is what `grid-template-columns` and
//! `-rows` write, `repeat()` written out - `auto-fill` and `auto-fit` as
//! many times as fit the content box, or its greatest size, else as
//! reach its least, else once -, and `grid-template-areas`' rows and
//! columns where they are more, those sized by `grid-auto-columns` and
//! `-rows`. Its lines are named as the lists name them, and each named
//! area's edges `name-start` and `name-end`.
//!
//! **Placed** (§8): an item's lines as `grid-row-start` and its kin say
//! - a number, counted from the end where it is negative, the nth line
//! of a name, an area's edge, a span to a line or of a name -, and
//! those it does not settle by the auto-placement of §8.5, by rows or by
//! columns as `grid-auto-flow` says, filling holes (`dense`) or not.
//! The tracks past the explicit grid, before it or after, are implicit:
//! sized by `grid-auto-columns` and `-rows` in turn, from the explicit
//! grid's edge out. An `auto-fit` track no item is in collapses, and the
//! gaps beside it.
//!
//! **The tracks sized** (§11): the columns, then the rows at the widths
//! the columns give the items. Each track's base size and growth limit
//! from its sizing functions, the items in tracks of what their content
//! asks taken in by their contributions - those of one track first,
//! then those that span more, then those in a share (`fr`) -, the room
//! left shared out to the growth limits, the shares sized from what is
//! left (or, where the room is not known, from what the tracks and
//! items in them ask), and `auto` tracks stretched where the content
//! is distributed `normal` or `stretch`. An item's least size where it is
//! `auto` is what its content cannot go below, where it spans a track of
//! an `auto` least size, held in by the fixed tracks it spans (§6.6).
//!
//! **Put in place** (§10, CSS Align 3): `justify-content` and
//! `align-content` place the tracks in the content box, the room they
//! leave between them or around for the `space-` values; each item's
//! `justify-self` and `align-self` place it in its area - `auto` its
//! container's `justify-items` and `align-items` -, stretched where it is
//! `normal` and has no ratio of its own, by its first or last baseline
//! shared with the items of its row, or after its `auto` margins take
//! the room left. `safe` keeps an item that overflows its area at its
//! start. A grid's baselines are those of its first row's items aligned
//! by them, else its first item's, and of its last row's last (§10.8).
//!
//! **Positioned absolutely**: a box whose containing block is the grid
//! container has its grid area for one, its lines as an item's are
//! named and counted, those not in the grid and `auto` the container's
//! padding edges; a child of it is placed in that area as its alignment
//! says. A child whose containing block is further out has its static
//! position in the container's content box, as the grid's only item
//! would have it (§9.2).
//!
//! **Its own widths** (§12.1): its columns sized as if it were as narrow
//! as it can be, and as wide as its content asks.
//!
//! **Subgrids** (§9): an item that is a grid whose columns or rows are
//! `subgrid` takes the tracks it spans for its own along that axis, as
//! many as it spans - auto-placed, as many as its lines' names name, else
//! one -, its lines named as its list names them and as the grid's are;
//! its items are held in those tracks. They are sized with the grid's: the
//! subgrid's items stand in its sizing as items of its own (`Item.virtual`)
//! in the tracks they are in, their edges at the subgrid's edges grown by
//! its margin, border and padding there, those within by half the
//! difference of its gaps and the grid's; one with none alone in an edge
//! track - but one spanning more - has an empty one there, with the
//! subgrid's edge alone. They share the baselines of the grid's rows
//! they are in. The subgrid is stretched
//! along that axis, its own sizes there not looked at, and its lines are
//! the grid's moved in by the same (`Frame`) - a track less than none
//! where they cross, as Blink places them; its columns numbered from the
//! other side where its direction is not the grid's. One whose writing
//! mode crosses the grid's takes the tracks along the axis of its own
//! that lies along theirs - its rows the grid's columns, its columns the
//! grid's rows -, numbered from the side its own run from; its items
//! stand in there by their sizes in its own frame, its baselines its
//! own (since 1.38).
//!
//! In the flow's own directions: the columns run from the start side of
//! the container's direction, the rows down - writing modes wait for
//! their row of the plan.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const position = @import("position.zig");
const frame_mod = @import("frame.zig");
const gaps_mod = @import("gaps.zig");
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

/// More than any page is long: a growth limit without end.
const infinite: i32 = std.math.maxInt(i32) / 4;

/// The lines a grid reaches each way from its explicit grid's first, as
/// Firefox holds them: a placement past them is held in.
const most_lines: i32 = 10000;

/// The axes: the columns run across, the rows down.
const column = 0;
const row = 1;

/// A track's sizing function at one end, as it is used: a length, a
/// share of the room left, or what the content asks.
const Breadth = union(enum) {
    fixed: i32,
    flex: f32,
    min_content,
    max_content,
    auto,

    fn intrinsic(b: Breadth) bool {
        return switch (b) {
            .min_content, .max_content, .auto => true,
            else => false,
        };
    }
};

/// A track as it is sized and placed, in 64ths.
const Track = struct {
    min: Breadth = .auto,
    max: Breadth = .auto,
    /// `fit-content()`'s limit: its max is `max-content` up to that.
    fit: ?i32 = null,
    base: i32 = 0,
    /// The growth limit; `infinite` while none is known.
    limit: i32 = infinite,
    /// A growth limit made finite as items' least contributions were
    /// taken in, which their greatest may still grow (§11.5).
    growable: bool = false,
    planned: i32 = 0,
    incurred: i32 = 0,
    frozen: bool = false,
    touched: bool = false,
    /// An `auto-fit` track no item is in: no size, no gaps beside it.
    collapsed: bool = false,
    /// The gap after it - none after the last that shows -, and whether
    /// a track that shows follows it, the gap between theirs.
    gap_after: i32 = 0,
    joins: bool = false,
    /// Where it starts, from the content box's start side.
    at: i32 = 0,

    fn flexible(t: Track) bool {
        return t.max == .flex;
    }

    fn factor(t: Track) f32 {
        return switch (t.max) {
            .flex => |f| f,
            else => 0,
        };
    }

    /// Its max sizing function is a length.
    fn fixedMax(t: Track) ?i32 {
        return switch (t.max) {
            .fixed => |v| v,
            else => null,
        };
    }

    /// What holds an item's contribution in: a length its max sizing
    /// function is, or `fit-content()`'s limit.
    fn limitingMax(t: Track) ?i32 {
        return t.fit orelse t.fixedMax();
    }
};

/// What an item adds to the tracks it spans along one axis: its outer
/// min-content and max-content contributions, and what goes into its
/// least one (§6.6).
const Contribution = struct {
    min: i32 = 0,
    max: i32 = 0,
    /// Its margin box at no size: margins, borders and paddings.
    floor: i32 = 0,
    /// Its size is given: its least contribution is its min-content one.
    definite: bool = false,
    /// A least size given, as its margin box.
    least: ?i32 = null,
    /// What its content cannot go below, as its margin box.
    content: i32 = 0,
    scrolls: bool = false,
};

/// Where an item goes in its area along one axis.
const Place = enum { start, end, center, stretch, baseline, last_baseline };

const Alignment = struct { place: Place, safe: bool };

/// A grid item as it is placed and laid out.
const Item = struct {
    box: *Box,
    order: i32,
    index: u32,
    /// Its first line along each axis - in the explicit grid's numbering
    /// (from 1) as it is placed, then the index of its first track - and
    /// how many tracks it spans; whether its place is known before
    /// auto-placement.
    start: [2]i32 = .{ 0, 0 },
    span: [2]i32 = .{ 1, 1 },
    definite: [2]bool = .{ false, false },
    placed: bool = false,
    contribution: [2]Contribution = .{ .{}, .{} },
    /// Its least contribution along each axis where the grid's size is
    /// contained there, and its tracks sized without it: what it is
    /// stretched to no less than (`containedSizes`).
    contained_min: [2]i32 = .{ 0, 0 },
    align_x: Alignment = .{ .place = .stretch, .safe = false },
    align_y: Alignment = .{ .place = .stretch, .safe = false },
    /// Its border-box width as it was laid out, and along each axis its
    /// baseline as its baseline-sharing group sees it (`baselineOf`):
    /// from its margin edge at the side the group aligns to, and from
    /// there to its other margin edge; the group, the major one - aligned
    /// to the tracks' start side - or the minor one.
    width: i32 = 0,
    ascent: [2]i32 = .{ 0, 0 },
    descent: [2]i32 = .{ 0, 0 },
    major: [2]bool = .{ true, true },
    /// How its ascent grows with its size along the axis, in halves: a
    /// baseline made up at its far edge from its group's side (2), at
    /// its middle (1), else none (0).
    grows: [2]u8 = .{ 0, 0 },
    /// The room its baseline group asks beyond its own (§11.4's shim).
    shim: [2]i32 = .{ 0, 0 },
    /// A subgrid along each axis: its tracks there the grid's it spans.
    sub: [2]bool = .{ false, false },
    /// An item of a subgrid's standing in this grid's sizing along one
    /// axis: the subgrid (`Grid.subs`), and its index in it - `none` for
    /// an empty one in an edge track that holds no item.
    virtual: ?usize = null,
    sub_index: u32 = 0,
    inner: u32 = 0,
    /// An orthogonal flow's least and greatest widths along its own
    /// lines, found once for the grid (`alongOf`).
    along: ?Sizes = null,

    const none: u32 = std.math.maxInt(u32);

    fn before(_: void, a: Item, b: Item) bool {
        if (a.order != b.order) return a.order < b.order;
        return a.index < b.index;
    }

    fn end(it: Item, a: usize) i32 {
        return it.start[a] +| it.span[a];
    }

    fn grid(it: Item) *const css.Grid {
        return if (it.box.flags.anonymous) &css.no_grid else it.box.style.grid;
    }

    /// Whether the tracks of an axis are sized by what it asks: not a
    /// subgrid's along it, which its items stand in for; an item that
    /// stands in along that axis alone.
    fn sizes(it: *const Item, a: usize) bool {
        if (it.virtual) |v| return v == a;
        return !it.sub[a];
    }
};

/// What a subgrid takes from the grid it is in along the axes it is a
/// subgrid in (`on`), by its own axes: how many tracks, its lines' names
/// in its own numbering, its tracks' sizes and where they start in its
/// content box where they are `known` - the grid's, less its margin,
/// border and padding at its edges and half the difference of the gaps
/// within -, and the grid's gaps, for its own `normal` ones.
pub const Frame = struct {
    box: *const Box,
    on: [2]bool = .{ false, false },
    count: [2]i32 = .{ 0, 0 },
    names: [2]List(Named) = .{ .{}, .{} },
    sizes: [2]List(i32) = .{ .{}, .{} },
    at: [2]List(i32) = .{ .{}, .{} },
    /// Its items' shims along each of its axes, by their order in it,
    /// where its tracks there are the grid's (columns since 1.75): their
    /// baselines shared with the grid's items there.
    shims: [2]List(i32) = .{ .{}, .{} },
    known: [2]bool = .{ false, false },
    gap: [2]i32 = .{ 0, 0 },
    /// Its writing mode crosses the grid's: its rows' baselines are its
    /// own (since 1.38).
    crossed: bool = false,
};

/// A subgrid of the grid's: its item, its own grid as it is placed and
/// measured, what it takes from the grid, and its margin, border and
/// padding at the grid's start and end sides along each axis. By the
/// grid's axes: `own`, the axis of its own along each - the other where
/// its writing mode crosses the grid's (`cross`) -, and `flip`, whether
/// that runs the other way, its tracks numbered from the other side: its
/// direction not the grid's, its blocks the other way round.
const Sub = struct {
    item: u32,
    grid: *Grid,
    frame: Frame,
    edges: [2][2]i32 = .{ .{ 0, 0 }, .{ 0, 0 } },
    own: [2]usize = .{ column, row },
    flip: [2]bool = .{ false, false },
    cross: bool = false,

    /// The track of the grid's, from the subgrid's first, that a span of
    /// the subgrid's from `start`, `span` long, starts at along `a`.
    fn outer(sub: *const Sub, a: usize, n: i32, start: i32, span: i32) i32 {
        return if (sub.flip[a]) n -| start -| span else start;
    }

    /// Whether its tracks along the grid's axis `a` are the grid's.
    fn shares(sub: *const Sub, a: usize) bool {
        return sub.frame.on[sub.own[a]];
    }
};

/// The name a line has: as a list names it, or a named area's edge -
/// `name-start`, `name-end` - its implicit name.
const Suffix = enum { none, start, end };
const Named = struct { name: []const u8, suffix: Suffix = .none, line: i32 };

/// One axis of the grid.
const Axis = struct {
    /// The tracks of the explicit grid, and the sizes its template gives
    /// the first of them.
    explicit: i32 = 0,
    sizes: List(css.TrackSize) = .{},
    names: List(Named) = .{},
    /// An `auto-fit` repeat's tracks, counted from 0 in the explicit
    /// grid.
    fit_first: i32 = 0,
    fit_count: i32 = 0,
    /// The implicit grid: its first line in the explicit grid's
    /// numbering, and its tracks.
    first: i32 = 1,
    tracks: List(Track) = .{},
    gap: i32 = 0,
    /// Its tracks' sizes are known: the axis sized.
    sized: bool = false,
    /// A percentage of a size not known was taken as `auto`.
    unresolved: bool = false,

    fn deinit(ax: *Axis, l: *Layout) void {
        ax.sizes.deinit(l.memory);
        ax.names.deinit(l.memory);
        ax.tracks.deinit(l.memory);
    }

    fn count(ax: *const Axis) i32 {
        return @intCast(ax.tracks.len);
    }

    /// Whether line `at` has the name `name` with `suffix` after it.
    fn hasName(ax: *const Axis, at: i32, name: []const u8, suffix: Suffix) bool {
        for (ax.names.items()) |n| {
            if (n.line == at and sameName(n, name, suffix)) return true;
        }
        return false;
    }

    /// The first line named `name` and `suffix`.
    fn firstNamed(ax: *const Axis, name: []const u8, suffix: Suffix) ?i32 {
        var best: ?i32 = null;
        for (ax.names.items()) |n| {
            if (!sameName(n, name, suffix)) continue;
            if (best == null or n.line < best.?) best = n.line;
        }
        return best;
    }

    /// The `n`th line named `name` after line `from` (`n` > 0), or
    /// before it (`n` < 0); where there are not as many, the lines past
    /// the explicit grid that way are taken to have the name (§8.3).
    fn nthNamed(ax: *const Axis, name: []const u8, n: i32, from: i32) i32 {
        const last_line = ax.explicit +| 1;
        var found: i32 = 0;
        if (n > 0) {
            var at = from +| 1;
            while (at <= last_line) : (at +|= 1) {
                if (!ax.hasName(at, name, .none)) continue;
                found +|= 1;
                if (found == n) return at;
            }
            return @max(last_line, from) +| (n -| found);
        }
        var at = from -| 1;
        while (at >= 1) : (at -|= 1) {
            if (!ax.hasName(at, name, .none)) continue;
            found +|= 1;
            if (found == -n) return at;
        }
        return @min(1, from) -| (-n -| found);
    }

    /// A line of an item's (`start` its start's): in the explicit grid's
    /// numbering.
    fn lineOf(ax: *const Axis, gl: css.GridLine, start: bool) i32 {
        if (gl.name) |nm| {
            const name = std.mem.span(nm);
            if (gl.number == 0) {
                // A named area's edge first, then the first line of the name.
                if (ax.firstNamed(name, if (start) .start else .end)) |at| return at;
                return ax.nthNamed(name, 1, 0);
            }
            return if (gl.number > 0) ax.nthNamed(name, gl.number, 0) else ax.nthNamed(name, gl.number, ax.explicit +| 2);
        }
        if (gl.number > 0) return gl.number;
        return ax.explicit +| 2 +| gl.number;
    }

    /// The size of what spans `n` tracks from track `first`: theirs and
    /// the gaps between.
    fn spanned(ax: *const Axis, first: i32, n: i32) i32 {
        const tracks = ax.tracks.items();
        var sum: i32 = 0;
        var i = first;
        while (i < first +| n) : (i +|= 1) {
            const t = tracks[@intCast(i)];
            sum +|= t.base;
            if (i +| 1 < first +| n) sum +|= t.gap_after;
        }
        return sum;
    }

    fn gapsIn(ax: *const Axis, first: i32, n: i32) i32 {
        const tracks = ax.tracks.items();
        var sum: i32 = 0;
        var i = first;
        while (i +| 1 < first +| n) : (i +|= 1) sum +|= tracks[@intCast(i)].gap_after;
        return sum;
    }

    /// The tracks' sizes with the gaps between.
    /// Where its last track ends, as its tracks are placed.
    fn end(ax: *const Axis) i32 {
        var v: i32 = 0;
        for (ax.tracks.items()) |t| v = @max(v, t.at +| t.base);
        return v;
    }

    fn total(ax: *const Axis) i32 {
        var sum: i32 = 0;
        for (ax.tracks.items()) |t| sum +|= t.base +| t.gap_after;
        return sum;
    }

    /// Where line `i` (0 the implicit grid's first) is from the content
    /// box's start side, as an area's `start` edge or its end edge: a
    /// track's start, or the end of the one before - the gap between
    /// is neither's.
    fn lineAt(ax: *const Axis, i: i32, start: bool) i32 {
        const tracks = ax.tracks.items();
        if (tracks.len == 0) return 0;
        if (start and i < tracks.len) return tracks[@intCast(i)].at;
        if (i == 0) return tracks[0].at;
        const t = tracks[@intCast(i -| 1)];
        return t.at +| t.base;
    }
};

fn sameName(n: Named, name: []const u8, suffix: Suffix) bool {
    const tail: []const u8 = switch (suffix) {
        .none => "",
        .start => "-start",
        .end => "-end",
    };
    const own_tail: []const u8 = switch (n.suffix) {
        .none => "",
        .start => "-start",
        .end => "-end",
    };
    if (n.name.len +| own_tail.len != name.len +| tail.len) return false;
    var i: usize = 0;
    while (i < name.len +| tail.len) : (i +|= 1) {
        const a = if (i < n.name.len) n.name[i] else own_tail[i -| n.name.len];
        const b = if (i < name.len) name[i] else tail[i -| name.len];
        if (a != b) return false;
    }
    return true;
}

/// How the tracks are sized: to lay the grid out, or to find its least
/// or greatest width (under a min-content or max-content constraint).
const Mode = enum { layout, min_content, max_content };

/// The container being laid out, and what is known of it.
const Grid = struct {
    l: *Layout,
    box: *Box,
    st: *const css.Style,
    rtl: bool,
    items: List(Item) = .{},
    axes: [2]Axis = .{ .{}, .{} },
    /// The rectangles of the items placed: their first lines and their
    /// ends, columns then rows.
    taken: List([4]i32) = .{},
    order: List(u32) = .{},
    /// What it takes from the grid it is a subgrid of, where it is one.
    frame: ?*const Frame = null,
    /// Its items that are subgrids.
    subs: List(*Sub) = .{},
    /// What `align-content` puts between its rows where they are all
    /// fixed and its height known: in the heights of the areas its items
    /// are measured in before its columns are sized (`rowSpread`).
    row_spread: i32 = 0,

    fn deinit(g: *Grid) void {
        const memory = g.l.memory;
        for (g.subs.items()) |sub| {
            sub.grid.deinit();
            memory.destroy(Grid, sub.grid);
            for (0..2) |a| {
                sub.frame.names[a].deinit(memory);
                sub.frame.sizes[a].deinit(memory);
                sub.frame.at[a].deinit(memory);
            }
            sub.frame.shims[0].deinit(memory);
            sub.frame.shims[1].deinit(memory);
            memory.destroy(Sub, sub);
        }
        g.subs.deinit(memory);
        g.items.deinit(memory);
        g.axes[0].deinit(g.l);
        g.axes[1].deinit(g.l);
        g.taken.deinit(memory);
        g.order.deinit(memory);
    }

    /// The subgrid an item is, where it is one.
    fn subOf(g: *const Grid, index: usize) ?*Sub {
        for (g.subs.items()) |sub| {
            if (sub.item == index) return sub;
        }
        return null;
    }
};

/// The items of `box`, a grid container whose content box is `inner`'s
/// width, and `height` high where that is known - `inner`'s height what
/// its items' percentages are of -, placed and laid out; `least` and
/// `most` its least and greatest content heights. The answer is how
/// high its rows are.
/// A grid laid out: the height its rows make, and how far its tracks
/// reach across and down from its content box's top left, which its
/// scrollable overflow takes in (CSS Overflow 3's 2.2).
pub const Made = struct {
    height: i32,
    reach: [2]i32,
};

pub fn layout(l: *Layout, box: *Box, inner: Containing, height_in: ?i32, least: i32, most: ?i32) Error!Made {
    // Its orthogonal items measured once in each room (`Layout.crossed`).
    l.enterMeasured();
    defer l.leaveMeasured();
    const mark = l.waiting.len;
    // A height given, held in by the least and greatest.
    var height: ?i32 = if (height_in) |h| @max(least, if (most) |m| @min(h, m) else h) else null;
    var g = Grid{ .l = l, .box = box, .st = box.style, .rtl = inner.rtl, .frame = frameFor(l, box) };
    defer g.deinit();
    // Its items' frames are its own to give.
    const outer_frame = l.subgrid;
    l.subgrid = null;
    defer l.subgrid = outer_frame;
    const lay = box.style.layout;
    g.axes[column].gap = gapFor(&g, column, inner.width);
    // A percentage of a height not known is one of its least height (as
    // Blink takes it).
    g.axes[row].gap = gapFor(&g, row, height orelse least);
    try collect(&g);
    // `auto-fill`'s room: the content box, else its greatest size, else
    // its least.
    try explicitGrid(&g, column, inner.width, null, inner.width);
    const most_rows: ?i32 = height orelse if (most) |m| @max(m, least) else null;
    try explicitGrid(&g, row, most_rows, if (least > 0) least else null, height);
    try place(&g);
    try addSubgrids(&g);
    try buildTracks(&g, column, inner.width);
    try buildTracks(&g, row, height);
    g.row_spread = rowSpread(&g, height);

    // Size containment: the grid's own size as if it held no items
    // (`intrinsic`, and its rows here where its height is not known),
    // its tracks then sized in it with them, as Blink lays it out
    // (contain-size-grid-003; since html.library 1.76).
    try columnContributions(&g);
    try sizeTracks(&g, column, inner.width, .layout, 0, null);
    // The items' widths with the room `justify-content` puts between the
    // columns.
    alignTracks(&g, column, inner.width);
    try rowContributions(&g);
    var contained_height: ?i32 = null;
    if (height == null and box_mod.heightContained(box)) {
        containedSizes(&g, row);
        try sizeTracks(&g, row, null, .layout, least, most);
        var h = g.axes[row].total();
        if (most) |m| h = @min(h, m);
        h = @max(h, least);
        contained_height = h;
        height = h;
        for (g.items.items()) |*it| it.contained_min[row] = 0;
        try rowContributions(&g);
        try buildTracks(&g, row, h);
        g.row_spread = rowSpread(&g, h);
    }
    try sizeTracks(&g, row, height, .layout, least, most);

    const rows_total = contained_height orelse g.axes[row].total();
    var content_height = height orelse rows_total;
    if (height == null) {
        if (most) |m| content_height = @min(content_height, m);
        content_height = @max(content_height, least);
        // Percentages of the height its rows made taken as `auto` to make
        // it, then of it (§7.2.1); shares then of the room it has, which
        // shares of less than one in all fill but in part (as Blink sizes
        // them).
        if (g.axes[row].unresolved or hasFlexible(&g.axes[row])) {
            try buildTracks(&g, row, content_height);
            try sizeTracks(&g, row, content_height, .layout, least, most);
        }
    }
    // Columns sized once more where an item's widths hang on the rows'
    // heights (§12.1's third step), the rows then again (its fourth).
    if (try remeasure(&g)) {
        try sizeTracks(&g, column, inner.width, .layout, 0, null);
        alignTracks(&g, column, inner.width);
        try rowContributions(&g);
        try sizeTracks(&g, row, if (height == null) null else content_height, .layout, least, most);
        if (height == null) {
            content_height = g.axes[row].total();
            if (most) |m| content_height = @min(content_height, m);
            content_height = @max(content_height, least);
        }
    }
    // A percentage row gap of the height its rows made, the rows laid
    // out with it as they were sized (as Blink has it).
    if (height == null and !lay.row_gap.normal and lay.row_gap.value.kind != .length) {
        g.axes[row].gap = gapFor(&g, row, content_height);
        for (g.axes[row].tracks.items()) |*t| {
            if (t.joins) t.gap_after = g.axes[row].gap;
        }
    }
    alignTracks(&g, row, content_height);
    try layOutItems(&g, inner.width);
    try decorateGaps(&g, inner.width);
    baselines(&g);
    try waitAbsolute(&g, mark, inner.width, content_height);
    return .{ .height = rows_total, .reach = .{ g.axes[column].end(), g.axes[row].end() } };
}

/// A grid container's least and greatest content widths (§12.1): its
/// columns sized under a min-content constraint, and a max-content one.
pub fn intrinsic(l: *Layout, box: *Box) Error!Sizes {
    l.enterMeasured();
    defer l.leaveMeasured();
    const st = box.style;
    var g = Grid{ .l = l, .box = box, .st = st, .rtl = st.text.direction == .rtl, .frame = frameFor(l, box) };
    defer g.deinit();
    const outer_frame = l.subgrid;
    l.subgrid = null;
    defer l.subgrid = outer_frame;
    g.axes[column].gap = gapFor(&g, column, 0);
    g.axes[row].gap = gapFor(&g, row, 0);
    try collect(&g);
    // `auto-fill`'s room across: its greatest width, else its least -
    // not a width given, which its content sizes do not see (as Blink
    // has them); down: a height given, else the greatest, else the least.
    const bp = fixedEdges(st, left, right, false);
    const bp_h = fixedEdges(st, top, bottom, false);
    var least = fixedSize(st, st.box.min_width, bp);
    var most = fixedSize(st, st.box.max_width, bp);
    // An orthogonal flow's, of the room it has along its lines (as Blink
    // has them).
    if (l.crossing.box == box) {
        least = least orelse ofRoom(l, box, st.box.min_width, bp);
        most = most orelse ofRoom(l, box, st.box.max_width, bp);
    }
    // A least height carried over by its ratio.
    if (flow.ratioOf(box)) |ra| {
        if (fixedSize(st, st.box.min_height, bp_h)) |h| least = @max(least orelse 0, ra.widthOf(h, bp, bp_h));
    }
    try explicitGrid(&g, column, roomOfSizes(null, most, least), least, null);
    const least_h = fixedSize(st, st.box.min_height, bp_h);
    try explicitGrid(&g, row, roomOfSizes(fixedSize(st, st.box.height, bp_h), fixedSize(st, st.box.max_height, bp_h), least_h), least_h, null);
    try place(&g);
    try addSubgrids(&g);
    try buildTracks(&g, column, null);
    // Its rows, for the heights of items whose rows are fixed.
    try buildTracks(&g, row, fixedSize(st, st.box.height, bp_h));
    g.row_spread = rowSpread(&g, fixedSize(st, st.box.height, bp_h));
    try columnContributions(&g);
    containedSizes(&g, column);
    var s = Sizes{};
    try sizeTracks(&g, column, null, .min_content, 0, null);
    // An orthogonal item's width hangs on its rows' height: the rows
    // sized in the height given, it measured in them, the columns once
    // more (as Blink's additional pass has them; since 1.70).
    const crossed = hasCrossing(&g);
    // The columns the rows were sized at: under the max-content
    // constraint the rows sized again only where the columns are not
    // those, which would size them as they are.
    var rows_at: List(i32) = .{};
    defer rows_at.deinit(l.memory);
    if (crossed) {
        try keepColumns(&g, &rows_at);
        if (try rowsThenColumns(&g)) try sizeTracks(&g, column, null, .min_content, 0, null);
    }
    s.min = g.axes[column].total();
    try sizeTracks(&g, column, null, .max_content, 0, null);
    if (crossed and !sameColumns(&g, rows_at.items())) {
        if (try rowsThenColumns(&g)) try sizeTracks(&g, column, null, .max_content, 0, null);
    }
    s.max = @max(s.min, g.axes[column].total());
    return s;
}

/// The columns' sizes as they are, kept in `into`.
fn keepColumns(g: *Grid, into: *List(i32)) Error!void {
    into.clear();
    for (g.axes[column].tracks.items()) |t| try into.append(g.l.memory, t.base);
}

/// Whether the columns' sizes are those `kept`.
fn sameColumns(g: *Grid, kept: []const i32) bool {
    const tracks = g.axes[column].tracks.items();
    if (tracks.len != kept.len) return false;
    for (tracks, kept) |t, v| {
        if (t.base != v) return false;
    }
    return true;
}

/// Whether a grid has an item that is an orthogonal flow, its rows not
/// all fixed.
fn hasCrossing(g: *Grid) bool {
    for (g.items.items()) |*it| {
        if (it.virtual != null or it.sub[column] or it.sub[row]) continue;
        if (fixedRows(g, it) == null and frame_mod.crossing(g.l, it.box)) return true;
    }
    return false;
}

/// As a grid's widths are found (`intrinsic`): its rows sized at the
/// columns sized last, in the height its style gives, and the items whose
/// widths hang on them measured again; whether one changed.
fn rowsThenColumns(g: *Grid) Error!bool {
    const st = g.st;
    const bp_h = fixedEdges(st, top, bottom, false);
    const least = fixedSize(st, st.box.min_height, bp_h) orelse 0;
    const most = fixedSize(st, st.box.max_height, bp_h);
    const height: ?i32 = if (fixedSize(st, st.box.height, bp_h)) |h| @max(least, if (most) |m| @min(h, m) else h) else null;
    try rowContributions(g);
    containedSizes(g, row);
    try sizeTracks(g, row, height, .layout, least, most);
    if (!try remeasure(g)) return false;
    containedSizes(g, column);
    return true;
}

/// Size containment: the tracks along what is contained sized as if the
/// grid had no items - its columns along its width, its rows along its
/// height -, which are laid out in them (CSS Contain 2's 3.3).
fn containedSizes(g: *Grid, a: usize) void {
    const contained = if (a == column) box_mod.widthContained(g.box) else box_mod.heightContained(g.box);
    if (!contained) return;
    for (g.items.items()) |*it| {
        it.contained_min[a] = it.contribution[a].min;
        it.contribution[a] = .{};
    }
}

/// A least or greatest width of an orthogonal flow's as a content-box
/// size, a percentage or `stretch` of the room it has along its lines
/// (`Layout.crossing`); null where it is neither.
fn ofRoom(l: *Layout, box: *Box, size: css.Size, bp: i32) ?i32 {
    const room = l.crossing.room;
    if (size.kind == .stretch) return @max(0, room -| box.margin[left] -| box.margin[right] -| bp);
    if (size.kind != .length_percentage) return null;
    return flow.specifiedSize(l, box, size, room, bp);
}

/// The room `auto-fill` fills: a size given, else the greatest, held in
/// by the least.
fn roomOfSizes(given: ?i32, most: ?i32, least: ?i32) ?i32 {
    const v = given orelse most orelse return null;
    return @max(v, least orelse 0);
}

fn gapOf(l: *Layout, gap: css.Gap, basis: i32) i32 {
    if (gap.normal) return 0;
    return @max(0, l.length(gap.value, basis));
}

/// A grid's gap along an axis: its own, of `basis` - the grid's it is a
/// subgrid of there where its own is `normal`.
fn gapFor(g: *const Grid, a: usize, basis: i32) i32 {
    const gap = if (a == column) g.st.layout.column_gap else g.st.layout.row_gap;
    if (gap.normal) {
        if (g.frame) |f| {
            if (f.on[a]) return f.gap[a];
        }
    }
    return gapOf(g.l, gap, basis);
}

/// What the grid a box is a subgrid of gives it, where the box is one
/// being laid out or measured.
fn frameFor(l: *const Layout, box: *const Box) ?*const Frame {
    const f = l.subgrid orelse return null;
    return if (f.box == box) f else null;
}

/// A size its style gives as a length, as a content-box size; null for
/// any other.
fn fixedSize(st: *const css.Style, size: css.Size, bp: i32) ?i32 {
    if (size.kind != .length_percentage or size.value.kind != .length) return null;
    const v = seam.fromPx(size.value.px);
    return if (st.box.box_sizing == .border_box) @max(0, v -| bp) else @max(0, v);
}

/// The paddings and borders - and the margins, with `margins` - a style
/// gives two sides as lengths.
fn fixedEdges(st: *const css.Style, a: usize, b: usize, margins: bool) i32 {
    var sum: i32 = 0;
    const e = st.edges;
    for ([_]usize{ a, b }) |side| {
        if (e.padding[side].kind == .length) sum +|= seam.fromPx(e.padding[side].px);
        if (e.border_style[side] != .none and e.border_style[side] != .hidden) sum +|= seam.fromPx(e.border_width[side]);
        if (margins and e.margin[side].kind == .length_percentage and e.margin[side].value.kind == .length) sum +|= seam.fromPx(e.margin[side].value.px);
    }
    return sum;
}

// --- the items, and the explicit grid ---------------------------------------------------

/// The items, in the order `order` gives.
fn collect(g: *Grid) Error!void {
    var index: u32 = 0;
    var child = g.box.first;
    while (child) |c| : (child = c.next) {
        index +|= 1;
        if (c.out.absolutely() or c.kind != .block) continue;
        const order = if (c.flags.anonymous) 0 else c.style.layout.order;
        try g.items.append(g.l.memory, .{ .box = c, .order = order, .index = index });
    }
    std.sort.pdq(Item, g.items.items(), {}, Item.before);
}

/// The explicit grid along an axis: its track list written out, and its
/// lines' names - `room` the size `auto-fill` fills where it is known,
/// else `least` the size it reaches; `basis` what percentages are of.
fn explicitGrid(g: *Grid, a: usize, room: ?i32, least: ?i32, basis: ?i32) Error!void {
    const grid = g.st.grid;
    const ax = &g.axes[a];
    // A subgrid's: the tracks it spans, its lines named as the grid it is
    // in gives them - and as its areas do.
    var framed = false;
    if (g.frame) |f| {
        if (f.on[a]) {
            ax.explicit = f.count[a];
            for (f.names[a].items()) |n| try ax.names.append(g.l.memory, n);
            framed = true;
        }
    }
    const list = if (a == column) grid.template_columns else grid.template_rows;
    const memory = g.l.memory;
    if (!framed and list.kind == .tracks and list.count > 0) {
        const items = list.items.?[0..list.count];
        const repeats = repetitions(g, a, items, room, least, basis);
        var line: i32 = 1;
        var i: usize = 0;
        while (i < items.len and ax.sizes.len < most_lines) : (i +|= 1) {
            const item = items[i];
            switch (item.kind) {
                .names => try addNames(g, a, item, line),
                .size => {
                    try ax.sizes.append(memory, item.size);
                    line +|= 1;
                },
                .repeat => {
                    var end = i +| 1;
                    while (end < items.len and items[end].kind != .repeat_end) end +|= 1;
                    const body = items[i +| 1..end];
                    const times: i32 = if (item.repeat == .count) @intCast(@max(1, @min(item.times, @as(u32, most_lines)))) else repeats;
                    if (item.repeat == .auto_fit) ax.fit_first = line -| 1;
                    var n: i32 = 0;
                    while (n < times and ax.sizes.len < most_lines) : (n +|= 1) {
                        for (body) |b| switch (b.kind) {
                            .names => try addNames(g, a, b, line),
                            .size => {
                                try ax.sizes.append(memory, b.size);
                                line +|= 1;
                            },
                            else => {},
                        };
                    }
                    if (item.repeat == .auto_fit) ax.fit_count = line -| 1 -| ax.fit_first;
                    i = end;
                },
                .repeat_end => {},
            }
        }
    }
    if (!framed) ax.explicit = @intCast(ax.sizes.len);
    // The areas' rows and columns, and their edges' names.
    const areas = grid.template_areas;
    if (areas.rows > 0) {
        const n: i32 = @intCast(if (a == column) areas.columns else areas.rows);
        if (!framed) ax.explicit = @max(ax.explicit, @min(n, most_lines));
        if (areas.areas) |list_of| {
            for (list_of[0..areas.count]) |area| {
                const name = std.mem.span(area.name);
                var s: i32 = @intCast(if (a == column) area.column_start else area.row_start);
                var e: i32 = @intCast(if (a == column) area.column_end else area.row_end);
                // A subgrid's held in its lines.
                if (framed) {
                    s = @min(s, ax.explicit +| 1);
                    e = @min(e, ax.explicit +| 1);
                }
                try ax.names.append(memory, .{ .name = name, .suffix = .start, .line = s });
                try ax.names.append(memory, .{ .name = name, .suffix = .end, .line = e });
            }
        }
    }
}

fn addNames(g: *Grid, a: usize, item: css.TrackItem, line: i32) Error!void {
    const names = item.names orelse return;
    for (names[0..item.name_count]) |n| try g.axes[a].names.append(g.l.memory, .{ .name = std.mem.span(n), .line = line });
}

/// A track's size as `auto-fill` counts it: its max sizing function
/// where that is a length - no less than its min where that is one too -,
/// else its min (§7.2.3.2).
fn fixedOf(g: *Grid, size: css.TrackSize, basis: ?i32) i32 {
    const most = fixedBreadth(g, size.max, basis);
    const least = if (size.kind == .fit_content) null else fixedBreadth(g, size.min, basis);
    if (most) |m| return @max(m, least orelse 0);
    return least orelse 0;
}

fn fixedBreadth(g: *Grid, b: css.TrackBreadth, basis: ?i32) ?i32 {
    if (b.kind != .length_percentage) return null;
    if (b.value.kind != .length and basis == null) return null;
    return @max(0, g.l.length(b.value, basis orelse 0));
}

/// How many times an `auto-fill` or `auto-fit` repeat is written out:
/// as many as fit `room`, one at least; else as reach `least`; else once.
fn repetitions(g: *Grid, a: usize, items: []const css.TrackItem, room: ?i32, least: ?i32, basis: ?i32) i32 {
    var others: i64 = 0;
    var others_count: i64 = 0;
    var body: i64 = 0;
    var body_count: i64 = 0;
    var in_repeat = false;
    var auto = false;
    var times: i64 = 1;
    var has_auto = false;
    for (items) |it| switch (it.kind) {
        .repeat => {
            in_repeat = true;
            auto = it.repeat != .count;
            if (auto) has_auto = true;
            times = @max(1, it.times);
        },
        .repeat_end => in_repeat = false,
        .size => {
            const v: i64 = fixedOf(g, it.size, basis);
            if (in_repeat and auto) {
                body +|= v;
                body_count +|= 1;
            } else if (in_repeat) {
                others +|= v *| times;
                others_count +|= times;
            } else {
                others +|= v;
                others_count +|= 1;
            }
        },
        .names => {},
    };
    if (!has_auto or body_count == 0) return 1;
    const gap: i64 = g.axes[a].gap;
    const per = body +| body_count *| gap;
    if (per <= 0) return 1;
    // All the tracks with the gaps between: `fixed` and `per` a repeat.
    const fixed = others +| others_count *| gap -| gap;
    const most_times = @divTrunc(most_lines -| others_count, body_count);
    if (room) |r| {
        const n = @divFloor(@as(i64, r) -| fixed, per);
        return @intCast(std.math.clamp(n, 1, @max(1, most_times)));
    }
    if (least) |r| {
        const n = std.math.divCeil(i64, @max(0, @as(i64, r) -| fixed), per) catch 1;
        return @intCast(std.math.clamp(n, 1, @max(1, most_times)));
    }
    return 1;
}

// --- placing ------------------------------------------------------------------------------

/// Where an item's lines put it along one axis, before auto-placement:
/// its first line and span, known or not (§8.3, §8.3.1).
const Span = struct { start: i32 = 0, span: i32 = 1, definite: bool = false };

fn resolveSpan(ax: *const Axis, start_in: css.GridLine, end_in: css.GridLine) Span {
    const s = start_in;
    var e = end_in;
    // Two spans: the end's goes.
    if (s.kind == .span and e.kind == .span) e = .{};
    if (s.kind == .line) {
        const a = ax.lineOf(s, true);
        if (e.kind == .line) {
            const b = ax.lineOf(e, false);
            if (a == b) return .{ .start = a, .span = 1, .definite = true };
            return .{ .start = @min(a, b), .span = @intCast(@abs(b -| a)), .definite = true };
        }
        if (e.kind == .span) {
            const to = if (e.name) |nm| ax.nthNamed(std.mem.span(nm), @max(1, e.number), a) else a +| @max(1, e.number);
            return .{ .start = a, .span = @max(1, to -| a), .definite = true };
        }
        return .{ .start = a, .span = 1, .definite = true };
    }
    if (e.kind == .line) {
        const b = ax.lineOf(e, false);
        if (s.kind == .span) {
            const from = if (s.name) |nm| ax.nthNamed(std.mem.span(nm), -@as(i32, @max(1, s.number)), b) else b -| @max(1, s.number);
            return .{ .start = from, .span = @max(1, b -| from), .definite = true };
        }
        return .{ .start = b -| 1, .span = 1, .definite = true };
    }
    // Placed automatically: a span of its own, one where it names a line.
    var n: i32 = 1;
    if (s.kind == .span and s.name == null) n = s.number;
    if (e.kind == .span and e.name == null) n = e.number;
    return .{ .span = std.math.clamp(n, 1, most_lines) };
}

/// The items placed (§8.5), and the implicit grid made of where they are.
fn place(g: *Grid) Error!void {
    for (g.items.items()) |*it| {
        const gs = it.grid();
        const spans = [2]Span{
            resolveSpan(&g.axes[column], gs.column_start, gs.column_end),
            resolveSpan(&g.axes[row], gs.row_start, gs.row_end),
        };
        it.sub = subgridAxes(g.box, it.box);
        for (spans, 0..) |s, a| {
            var start = std.math.clamp(s.start, -most_lines, most_lines);
            var span = std.math.clamp(s.span, 1, 2 *| most_lines);
            // A subgrid placed automatically: as many tracks as its lines'
            // names name.
            if (it.sub[a] and !s.definite) {
                const ends = if (a == column) [2]css.GridLine{ gs.column_start, gs.column_end } else [2]css.GridLine{ gs.row_start, gs.row_end };
                if (ends[0].kind == .auto and ends[1].kind == .auto) {
                    const own_columns = (a == column) != crossesGrid(g.box, it.box);
                    const list = if (own_columns) gs.template_columns else gs.template_rows;
                    span = std.math.clamp(namedLines(list) -| 1, 1, most_lines);
                }
            }
            if (s.definite and start +| span > most_lines +| 1) {
                span = @max(1, most_lines +| 1 -| start);
                if (start +| span > most_lines +| 1) start = most_lines;
            }
            // In a subgrid's tracks before the others are placed (as
            // Blink has it).
            if (g.frame) |f| {
                if (f.on[a]) {
                    const n = @max(1, f.count[a]);
                    if (s.definite) {
                        const e = std.math.clamp(start +| span, 2, n +| 1);
                        start = std.math.clamp(start, 1, e -| 1);
                        span = e -| start;
                    } else span = std.math.clamp(span, 1, n);
                }
            }
            it.start[a] = start;
            it.span[a] = span;
            it.definite[a] = s.definite;
        }
    }
    try autoPlace(g);
    // A subgrid's items held in its tracks: it has none of its own past
    // them.
    if (g.frame) |f| {
        for (0..2) |a| {
            if (!f.on[a]) continue;
            const n = @max(1, f.count[a]);
            for (g.items.items()) |*it| {
                const e = std.math.clamp(it.start[a] +| it.span[a], 2, n +| 1);
                it.start[a] = std.math.clamp(it.start[a], 1, e -| 1);
                it.span[a] = e -| it.start[a];
            }
        }
    }

    // The implicit grid: the explicit one and every item's tracks.
    for (0..2) |a| {
        const ax = &g.axes[a];
        var first: i32 = 1;
        var last: i32 = ax.explicit +| 1;
        for (g.items.items()) |it| {
            first = @min(first, it.start[a]);
            last = @max(last, it.end(a));
        }
        ax.first = first;
        try ax.tracks.reserve(g.l.memory, @intCast(last -| first));
        ax.tracks.len = 0;
        var i = first;
        while (i < last) : (i +|= 1) try ax.tracks.append(g.l.memory, .{});
        for (g.items.items()) |*it| it.start[a] -|= first;
    }
}

/// The axes of `grid`'s a grid item of it is a subgrid along: a grid
/// whose columns or rows are `subgrid` - its rows along the grid's
/// columns, its columns along its rows, where its writing mode crosses
/// the grid's (since 1.38).
fn subgridAxes(grid: *const Box, c: *const Box) [2]bool {
    if (c.flags.anonymous or !box_mod.isGridContainer(c)) return .{ false, false };
    const gs = c.style.grid;
    const own = [2]bool{ gs.template_columns.kind == .subgrid, gs.template_rows.kind == .subgrid };
    if (crossesGrid(grid, c)) return .{ own[row], own[column] };
    return own;
}

/// Whether a box's writing mode crosses that of the grid it is in.
fn crossesGrid(grid: *const Box, c: *const Box) bool {
    return c.frame.vertical() != grid.frame.vertical();
}

/// How many lines a subgrid's list names, `repeat()`s written out -
/// `auto-fill`'s once.
fn namedLines(list: css.TrackList) i32 {
    if (list.kind != .subgrid or list.count == 0) return 0;
    const items = list.items.?[0..list.count];
    var n: i32 = 0;
    var times: i32 = 1;
    for (items) |it| switch (it.kind) {
        .repeat => times = if (it.repeat == .count) @intCast(@max(1, @min(it.times, @as(u32, most_lines)))) else 1,
        .repeat_end => times = 1,
        .names => n +|= times,
        .size => {},
    };
    return @min(n, most_lines);
}

fn overlaps(g: *const Grid, r: [4]i32) bool {
    for (g.taken.items()) |t| {
        if (r[0] < t[2] and t[0] < r[2] and r[1] < t[3] and t[1] < r[3]) return true;
    }
    return false;
}

fn take(g: *Grid, it: *Item) Error!void {
    it.placed = true;
    try g.taken.append(g.l.memory, .{ it.start[column], it.start[row], it.end(column), it.end(row) });
}

fn rectOf(it: *const Item, major: usize, major_at: i32, minor_at: i32) [4]i32 {
    var start = it.start;
    start[major] = major_at;
    start[1 -| major] = minor_at;
    return .{ start[column], start[row], start[column] +| it.span[column], start[row] +| it.span[row] };
}

/// The grid item placement algorithm (§8.5), along rows or columns as
/// `grid-auto-flow` says - the major axis the one the cursor moves
/// along, the minor the one across.
fn autoPlace(g: *Grid) Error!void {
    const grid = g.st.grid;
    const major: usize = if (grid.auto_flow_column) column else row;
    const minor: usize = 1 -| major;
    const dense = grid.auto_flow_dense;
    const items = g.items.items();
    // Those placed already.
    for (items) |*it| {
        if (it.definite[column] and it.definite[row]) try take(g, it);
    }
    // The lines the grid starts at.
    var major_first: i32 = 1;
    var minor_first: i32 = 1;
    var minor_last: i32 = g.axes[minor].explicit +| 1;
    for (items) |it| {
        if (it.definite[major]) major_first = @min(major_first, it.start[major]);
        if (it.definite[minor]) {
            minor_first = @min(minor_first, it.start[minor]);
            minor_last = @max(minor_last, it.end(minor));
        }
    }
    // Those locked to a track of the major axis, each after the last
    // placed in it (sparse).
    var cursors = List([2]i32){};
    defer cursors.deinit(g.l.memory);
    for (items) |*it| {
        if (it.placed or !it.definite[major] or it.definite[minor]) continue;
        var at = minor_first;
        var slot: ?usize = null;
        for (cursors.items(), 0..) |cur, i| {
            if (cur[0] == it.start[major]) slot = i;
        }
        if (!dense) {
            if (slot) |i| at = @max(at, cursors.items()[i][1]);
        }
        while (overlaps(g, rectOf(it, major, it.start[major], at)) and at < most_lines) at +|= 1;
        it.start[minor] = at;
        try take(g, it);
        minor_last = @max(minor_last, it.end(minor));
        if (slot) |i| {
            cursors.items()[i][1] = it.end(minor);
        } else try cursors.append(g.l.memory, .{ it.start[major], it.end(minor) });
    }
    // The minor axis's tracks: as many as the widest of the rest needs.
    for (items) |it| {
        if (!it.placed and !it.definite[minor]) minor_last = @max(minor_last, minor_first +| it.span[minor]);
    }
    // The rest, from the cursor on.
    var cur_major = major_first;
    var cur_minor = minor_first;
    for (items) |*it| {
        if (it.placed) continue;
        if (it.definite[minor]) {
            if (dense) {
                cur_major = major_first;
            } else if (it.start[minor] < cur_minor) {
                cur_major +|= 1;
            }
            cur_minor = it.start[minor];
            while (overlaps(g, rectOf(it, major, cur_major, cur_minor)) and cur_major < most_lines) cur_major +|= 1;
            it.start[major] = cur_major;
            try take(g, it);
            continue;
        }
        if (dense) {
            cur_major = major_first;
            cur_minor = minor_first;
        }
        search: while (cur_major < most_lines) {
            while (cur_minor +| it.span[minor] <= minor_last) : (cur_minor +|= 1) {
                if (!overlaps(g, rectOf(it, major, cur_major, cur_minor))) break :search;
            }
            cur_major +|= 1;
            cur_minor = minor_first;
        }
        it.start[major] = cur_major;
        it.start[minor] = cur_minor;
        try take(g, it);
    }
}

// --- subgrids -----------------------------------------------------------------------------

/// The subgrids among the items, each placed as a grid of its own, and
/// their items standing in this grid's sizing along the axes they are
/// subgrids in.
fn addSubgrids(g: *Grid) Error!void {
    const count = g.items.len;
    var i: usize = 0;
    while (i < count) : (i +|= 1) {
        const it = g.items.items()[i];
        if (it.sub[column] or it.sub[row]) try addSub(g, i);
    }
}

fn addSub(g: *Grid, index: usize) Error!void {
    const memory = g.l.memory;
    const it = g.items.items()[index];
    const c = it.box;
    const st = c.style;
    const sub = memory.create(Sub) orelse return error.OutOfMemory;
    const sg = memory.create(Grid) orelse {
        memory.destroy(Sub, sub);
        return error.OutOfMemory;
    };
    sg.* = .{ .l = g.l, .box = c, .st = st, .rtl = st.text.direction == .rtl };
    sub.* = .{ .item = @intCast(index), .grid = sg, .frame = .{ .box = c } };
    g.subs.append(memory, sub) catch |e| {
        memory.destroy(Grid, sg);
        memory.destroy(Sub, sub);
        return e;
    };
    sg.frame = &sub.frame;
    // Its axes along the grid's, in the frames they lay out in: each from
    // its start side - a column's that of its direction.
    for (0..2) |a| {
        const lie = frame_mod.axisFrom(c.frame, g.box.frame, a);
        sub.own[a] = lie.axis;
        sub.flip[a] = (lie.flipped != (a == column and g.rtl)) != (lie.axis == column and sg.rtl);
        sub.frame.on[lie.axis] = it.sub[a];
    }
    sub.cross = sub.own[column] != column;
    sub.frame.crossed = sub.cross;
    sub.edges = .{ if (g.rtl) edgesOf(st, right, left) else edgesOf(st, left, right), edgesOf(st, top, bottom) };
    for (0..2) |a| {
        if (!it.sub[a]) continue;
        sub.frame.count[sub.own[a]] = it.span[a];
        sub.frame.gap[sub.own[a]] = g.axes[a].gap;
        try subNames(g, sub, a);
    }
    sg.axes[column].gap = gapFor(sg, column, 0);
    sg.axes[row].gap = gapFor(sg, row, 0);
    try collect(sg);
    try explicitGrid(sg, column, null, null, null);
    try explicitGrid(sg, row, null, null, null);
    try place(sg);
    try addSubgrids(sg);
    try buildTracks(sg, column, null);
    try buildTracks(sg, row, null);
    // Its items - and its subgrids' - in this grid's tracks; an empty one
    // in an edge track none is in alone.
    const sub_index: u32 = @intCast(g.subs.len -| 1);
    for (0..2) |a| {
        if (!it.sub[a]) continue;
        const n = it.span[a];
        const oa = sub.own[a];
        var at_start = false;
        var at_end = false;
        for (sg.items.items(), 0..) |child, k| {
            if (!child.sizes(oa)) continue;
            var v = Item{ .box = child.box, .order = 0, .index = 0, .placed = true };
            v.virtual = a;
            v.sub_index = sub_index;
            v.inner = @intCast(k);
            v.start = it.start;
            v.span = it.span;
            const from = sub.outer(a, n, child.start[oa], child.span[oa]);
            v.start[a] = it.start[a] +| from;
            v.span[a] = child.span[oa];
            // In an edge track alone: one spanning more gives its edge to
            // none of them (as Blink sizes them, since 1.38).
            if (from == 0 and child.span[oa] == 1) at_start = true;
            if (from +| child.span[oa] == n and child.span[oa] == 1) at_end = true;
            try g.items.append(memory, v);
        }
        if (!at_start) try addEmpty(g, it, sub_index, a, it.start[a]);
        if (!at_end and (n > 1 or at_start)) try addEmpty(g, it, sub_index, a, it.start[a] +| n -| 1);
    }
}

fn addEmpty(g: *Grid, it: Item, sub_index: u32, a: usize, track: i32) Error!void {
    var v = Item{ .box = it.box, .order = 0, .index = 0, .placed = true };
    v.virtual = a;
    v.sub_index = sub_index;
    v.inner = Item.none;
    v.start = it.start;
    v.span = it.span;
    v.start[a] = track;
    v.span[a] = 1;
    try g.items.append(g.l.memory, v);
}

/// The margin, border and padding a style gives two sides as lengths.
fn edgesOf(st: *const css.Style, a: usize, b: usize) [2]i32 {
    var v: [2]i32 = .{ 0, 0 };
    const e = st.edges;
    for ([_]usize{ a, b }, 0..) |side, i| {
        if (e.padding[side].kind == .length) v[i] +|= seam.fromPx(e.padding[side].px);
        if (e.border_style[side] != .none and e.border_style[side] != .hidden) v[i] +|= seam.fromPx(e.border_width[side]);
        if (e.margin[side].kind == .length_percentage and e.margin[side].value.kind == .length) v[i] +|= seam.fromPx(e.margin[side].value.px);
    }
    return v;
}

/// A subgrid's lines' names along an axis, from 1: its list's, then those
/// of the grid's lines it spans.
fn subNames(g: *Grid, sub: *Sub, a: usize) Error!void {
    const memory = g.l.memory;
    const it = g.items.items()[sub.item];
    const n = it.span[a];
    const names = &sub.frame.names[sub.own[a]];
    const list = if (sub.own[a] == column) it.box.style.grid.template_columns else it.box.style.grid.template_rows;
    if (list.kind == .subgrid and list.count > 0) {
        const items = list.items.?[0..list.count];
        // `auto-fill`'s names as many times as fill the lines the others
        // leave.
        var fixed: i32 = 0;
        var body: i32 = 0;
        var in_fill = false;
        var times: i32 = 1;
        for (items) |item| switch (item.kind) {
            .repeat => {
                in_fill = item.repeat != .count;
                times = if (in_fill) 1 else @intCast(@max(1, @min(item.times, @as(u32, most_lines))));
            },
            .repeat_end => {
                in_fill = false;
                times = 1;
            },
            .names => if (in_fill) {
                body +|= 1;
            } else {
                fixed +|= times;
            },
            .size => {},
        };
        const repeats: i32 = if (body > 0) @max(0, @divTrunc(n +| 1 -| fixed, body)) else 0;
        var line: i32 = 1;
        var i: usize = 0;
        while (i < items.len and line <= n +| 1) : (i +|= 1) {
            const item = items[i];
            switch (item.kind) {
                .names => {
                    try addLineNames(memory, names, item, line);
                    line +|= 1;
                },
                .repeat => {
                    var end = i +| 1;
                    while (end < items.len and items[end].kind != .repeat_end) end +|= 1;
                    const count: i32 = if (item.repeat == .count) @intCast(@max(1, @min(item.times, @as(u32, most_lines)))) else repeats;
                    var k: i32 = 0;
                    while (k < count and line <= n +| 1) : (k +|= 1) {
                        for (items[i +| 1..end]) |b| {
                            if (b.kind != .names or line > n +| 1) continue;
                            try addLineNames(memory, names, b, line);
                            line +|= 1;
                        }
                    }
                    i = end;
                },
                else => {},
            }
        }
    }
    // The grid's lines it spans, its first line the grid's at its start.
    const ax = &g.axes[a];
    const first = it.start[a] +| ax.first;
    for (ax.names.items()) |nm| {
        if (nm.line < first or nm.line > first +| n) continue;
        const line = nm.line -| first +| 1;
        try names.append(memory, .{ .name = nm.name, .suffix = nm.suffix, .line = if (sub.flip[a]) n +| 2 -| line else line });
    }
}

fn addLineNames(memory: memory_mod.Memory, names: *List(Named), item: css.TrackItem, line: i32) Error!void {
    const list = item.names orelse return;
    for (list[0..item.name_count]) |nm| try names.append(memory, .{ .name = std.mem.span(nm), .line = line });
}

/// Half the difference of a subgrid's gap `gap` and the grid's gap after
/// track `t` of the grid: what a track of the subgrid's beside it gives
/// up - none where its gap is `normal`, the grid's then, the room its
/// content distribution puts there with it.
fn halfGap(gap: ?i32, t: Track) i32 {
    const v = gap orelse return 0;
    return @divTrunc(v -| t.gap_after, 2);
}

/// A subgrid's own gap along the grid's axis `a`, of `basis`; null where
/// it is `normal`.
fn subGap(sub: *const Sub, a: usize, basis: i32) ?i32 {
    const st = sub.grid.st;
    const gap = if (sub.own[a] == column) st.layout.column_gap else st.layout.row_gap;
    if (gap.normal) return null;
    return gapOf(sub.grid.l, gap, basis);
}

/// A subgrid's tracks along an axis, of this grid's placed tracks it
/// spans: their lines its margin, border and padding in at its edges, and
/// half the gaps' difference within; where each starts from its content
/// box.
fn subSizes(g: *Grid, sub: *Sub, a: usize) Error!void {
    const memory = g.l.memory;
    const it = g.items.items()[sub.item];
    const tracks = g.axes[a].tracks.items()[@intCast(it.start[a])..][0..@intCast(it.span[a])];
    const oa = sub.own[a];
    const sizes = &sub.frame.sizes[oa];
    const at = &sub.frame.at[oa];
    sizes.len = 0;
    at.len = 0;
    // Its gap as it is laid out: a percentage of its content box there.
    sub.frame.gap[oa] = g.axes[a].gap;
    const content = g.axes[a].spanned(it.start[a], it.span[a]) -| sub.edges[a][0] -| sub.edges[a][1];
    const gap = subGap(sub, a, @max(0, content));
    const origin = tracks[0].at +| sub.edges[a][0];
    const last = tracks[tracks.len -| 1];
    const far = last.at +| last.base -| sub.edges[a][1];
    try sizes.reserve(memory, tracks.len);
    try at.reserve(memory, tracks.len);
    sizes.len = tracks.len;
    at.len = tracks.len;
    for (tracks, 0..) |t, i| {
        const from = if (i == 0) origin else t.at +| halfGap(gap, tracks[i -| 1]);
        const to = if (i +| 1 == tracks.len) far else t.at +| t.base -| halfGap(gap, t);
        // Its own, from its start side - less than none where its gaps or
        // edges take more than the track has (as Blink places its lines).
        const k: usize = if (sub.flip[a]) tracks.len -| 1 -| i else i;
        sizes.items()[k] = to -| from;
        at.items()[k] = if (sub.flip[a]) far -| to else from -| origin;
    }
    sub.frame.known[oa] = true;
}

/// A subgrid's rows fixed where this grid's that it spans are, before
/// they are sized: its items' widths may hang on them.
fn fixSubRows(g: *const Grid, sub: *Sub) void {
    const it = g.items.items()[sub.item];
    const tracks = g.axes[row].tracks.items()[@intCast(it.start[row])..][0..@intCast(it.span[row])];
    const own = sub.grid.axes[row].tracks.items();
    if (own.len != tracks.len) return;
    const gap = subGap(sub, row, 0);
    for (tracks, own, 0..) |t, *o, i| {
        const f = switch (t.min) {
            .fixed => |v| v,
            else => continue,
        };
        switch (t.max) {
            .fixed => |v| if (v != f) continue,
            else => continue,
        }
        var v = f;
        v -|= if (i == 0) sub.edges[row][0] else halfGap(gap, tracks[i -| 1]);
        v -|= if (i +| 1 == tracks.len) sub.edges[row][1] else halfGap(gap, t);
        o.min = .{ .fixed = @max(0, v) };
        o.max = .{ .fixed = @max(0, v) };
    }
}

/// The shims a subgrid's items take as they stand in this grid's tracks
/// along `a`.
fn subShims(g: *Grid, sub: *Sub, a: usize) Error!void {
    const memory = g.l.memory;
    const shims = &sub.frame.shims[sub.own[a]];
    const n = sub.grid.items.len;
    shims.len = 0;
    try shims.reserve(memory, n);
    shims.len = n;
    @memset(shims.items(), 0);
    const index: u32 = for (g.subs.items(), 0..) |other, i| {
        if (other == sub) break @intCast(i);
    } else return;
    for (g.items.items()) |*it| {
        if (it.virtual != a or it.sub_index != index or it.inner == Item.none) continue;
        if (it.inner < n) shims.items()[it.inner] = it.shim[a];
    }
}

/// What an item of a subgrid's adds to this grid's tracks along `a`: its
/// own contribution, and its edges' - the subgrid's margin, border and
/// padding at the subgrid's edges, half the gaps' difference within.
fn virtualContribution(g: *const Grid, v: *const Item, a: usize) Contribution {
    const sub = g.subs.items()[v.sub_index];
    const it = g.items.items()[sub.item];
    const tracks = g.axes[a].tracks.items();
    const from = v.start[a] -| it.start[a];
    const to = v.end(a) -| it.start[a];
    // An empty one has the subgrid's edges alone (as Blink has it).
    const empty = v.inner == Item.none;
    var extra: i32 = 0;
    if (from == 0) {
        extra +|= sub.edges[a][0];
    } else if (!empty) extra +|= halfGap(subGap(sub, a, 0), tracks[@intCast(v.start[a] -| 1)]);
    if (to == it.span[a]) {
        extra +|= sub.edges[a][1];
    } else if (!empty) extra +|= halfGap(subGap(sub, a, 0), tracks[@intCast(v.end(a) -| 1)]);
    var k = if (v.inner == Item.none) Contribution{ .definite = true } else sub.grid.items.items()[v.inner].contribution[sub.own[a]];
    k.min +|= extra;
    k.max +|= extra;
    k.content +|= extra;
    k.floor +|= extra;
    if (k.least) |least| k.least = least +| extra;
    return k;
}

// --- the tracks ---------------------------------------------------------------------------

/// The implicit grid's tracks along an axis, their sizing functions
/// resolved - percentages of `basis`, `auto` where it is not known -, and
/// the gaps between those that show.
fn buildTracks(g: *Grid, a: usize, basis: ?i32) Error!void {
    const ax = &g.axes[a];
    ax.unresolved = false;
    const grid = g.st.grid;
    const auto_count = if (a == column) grid.auto_column_count else grid.auto_row_count;
    const auto_sizes = if (a == column) grid.auto_columns else grid.auto_rows;
    const sizes = ax.sizes.items();
    const tracks = ax.tracks.items();
    for (tracks, 0..) |*t, i| {
        const e: i32 = ax.first +| @as(i32, @intCast(i)) -| 1;
        var size = css.TrackSize{};
        if (e >= 0 and e < sizes.len) {
            size = sizes[@intCast(e)];
        } else if (auto_count > 0) {
            const n: i32 = @intCast(auto_count);
            const k: usize = @intCast(if (e >= 0) @mod(e -| @as(i32, @intCast(sizes.len)), n) else n -| 1 -| @mod(-e -| 1, n));
            size = auto_sizes.?[k];
        }
        t.* = trackOf(g, ax, size, basis);
    }
    // A subgrid's: the sizes the grid it is in gives them.
    if (g.frame) |f| {
        if (f.on[a] and f.known[a]) {
            const given = f.sizes[a].items();
            for (tracks, 0..) |*t, i| {
                if (i >= given.len) break;
                t.* = .{ .min = .{ .fixed = given[i] }, .max = .{ .fixed = given[i] } };
            }
        }
    }
    // `auto-fit`'s tracks no item is in.
    if (ax.fit_count > 0) {
        for (tracks, 0..) |*t, i| {
            const e: i32 = ax.first +| @as(i32, @intCast(i)) -| 1;
            if (e < ax.fit_first or e >= ax.fit_first +| ax.fit_count) continue;
            t.collapsed = true;
        }
        // A grid whose size along the axis is contained, of none known
        // there: sized as if it held no items, its `auto-fit` tracks all
        // collapsed (contain-size-grid-003; since html.library 1.76).
        const contained = if (a == column) box_mod.widthContained(g.box) else box_mod.heightContained(g.box);
        if (!(contained and basis == null)) for (g.items.items()) |it| {
            var i = it.start[a];
            while (i < it.end(a)) : (i +|= 1) tracks[@intCast(i)].collapsed = false;
        };
        for (tracks) |*t| {
            if (!t.collapsed) continue;
            t.min = .{ .fixed = 0 };
            t.max = .{ .fixed = 0 };
            t.fit = null;
        }
    }
    // A gap before each track that shows but the first: after the track
    // before it, collapsed or not - collapsed tracks' lines are where the
    // track that shows before them ends.
    var shown = false;
    for (tracks) |*t| {
        t.gap_after = 0;
        t.joins = false;
    }
    for (tracks, 0..) |t, i| {
        if (t.collapsed) continue;
        if (shown) {
            tracks[i -| 1].gap_after = ax.gap;
            tracks[i -| 1].joins = true;
        }
        shown = true;
    }
}

fn breadthOf(g: *Grid, ax: *Axis, b: css.TrackBreadth, basis: ?i32) Breadth {
    return switch (b.kind) {
        .auto => .auto,
        .min_content => .min_content,
        .max_content => .max_content,
        .flex => .{ .flex = @max(0, b.fr) },
        .length_percentage => if (b.value.kind != .length and basis == null) blk: {
            ax.unresolved = true;
            break :blk .auto;
        } else .{ .fixed = @max(0, g.l.length(b.value, basis orelse 0)) },
    };
}

fn trackOf(g: *Grid, ax: *Axis, s: css.TrackSize, basis: ?i32) Track {
    var t = Track{};
    switch (s.kind) {
        .breadth, .minmax => {
            t.min = breadthOf(g, ax, s.min, basis);
            t.max = breadthOf(g, ax, s.max, basis);
            // A share is no least size.
            if (t.min == .flex) t.min = .auto;
        },
        .fit_content => {
            t.min = .auto;
            t.max = .max_content;
            switch (breadthOf(g, ax, s.max, basis)) {
                .fixed => |v| t.fit = v,
                else => {},
            }
        },
    }
    return t;
}

// --- what the items ask -------------------------------------------------------------------

/// The items' contributions across: their widths, as their content and
/// their style make them.
fn columnContributions(g: *Grid) Error!void {
    // A subgrid's items' first, which stand in for them here - its rows
    // fixed where this grid's are.
    for (g.subs.items()) |sub| {
        if (!sub.shares(column)) continue;
        if (sub.cross) {
            try crossRows(g, sub);
            continue;
        }
        if (sub.shares(row)) fixSubRows(g, sub);
        try columnContributions(sub.grid);
    }
    for (g.items.items(), 0..) |*it, index| {
        if (it.virtual) |v| {
            if (v == column) it.contribution[column] = virtualContribution(g, it, column);
            continue;
        }
        if (it.sub[column]) {
            it.contribution[column] = .{};
            continue;
        }
        // A subgrid along its rows alone measured with them.
        const kept_frame = g.l.subgrid;
        defer g.l.subgrid = kept_frame;
        g.l.subgrid = if (g.subOf(index)) |sb| &sb.frame else null;
        // Percentages of its height of its rows, where they are fixed
        // (§12.1's first pass); stretched, as high as they are.
        it.contribution[column] = try columnContribution(g, it, measureIn(g, it, fixedRows(g, it)));
    }
    try columnBaselines(g);
}

/// The items aligned by their baselines across (`justify-self`), their
/// baselines found before the columns are sized: each laid out in the
/// columns it spans where they are fixed, else as wide as it asks - the
/// room its group asks beyond its own then added to what it contributes
/// (CSS Grid 2's 11.4, as Blink's `ComputeGridItemBaselines` has it for
/// the columns; since 1.75).
fn columnBaselines(g: *Grid) Error!void {
    var any = false;
    for (g.items.items()) |*it| {
        it.shim[column] = 0;
        if (it.virtual) |v| {
            // A subgrid's item's as it found them.
            if (v == column) virtualBaselines(g, it, column);
        } else if (sharesBaseline(it, column)) {
            it.align_x = alignOf(g, it.box, column);
            normalAcross(g, it);
        }
        if (sharesBaseline(it, column) and byBaseline(it.align_x)) any = true;
    }
    if (!any) return;
    for (g.items.items(), 0..) |*it, index| {
        if (it.virtual != null) continue;
        if (!sharesBaseline(it, column) or !byBaseline(it.align_x)) continue;
        const c = it.box;
        const kept_frame = g.l.subgrid;
        defer g.l.subgrid = kept_frame;
        g.l.subgrid = if (g.subOf(index)) |sb| &sb.frame else null;
        const area_h = fixedRows(g, it);
        // Its baseline found as narrow as its content can be (as Blink
        // lays an item out in a width not known).
        const area_w = fixedSpan(g, column, it) orelse it.contribution[column].min;
        const w = try itemWidth(g, it, area_w, area_h);
        const kept = c.margin;
        try layOutItem(g, it, w, area_w, area_h, null, false, true);
        c.margin = kept;
        baselineOf(g, it, column);
    }
    shimBaselines(g, column);
    for (g.items.items()) |*it| {
        if (!sharesBaseline(it, column) or !byBaseline(it.align_x)) continue;
        withShim(&it.contribution[column], it, column);
    }
}

fn byBaseline(al: Alignment) bool {
    return al.place == .baseline or al.place == .last_baseline;
}

/// An item's contribution across, its heights known as `m` says.
fn columnContribution(g: *Grid, it: *Item, m: flow.Measure) Error!Contribution {
    const c = it.box;
    const kept = g.l.measure;
    defer g.l.measure = kept;
    g.l.measure = m;
    const s = try flow.contributionOf(g.l, c);
    var k = Contribution{ .min = s.min, .max = s.max, .content = s.min, .scrolls = scrollsIn(c, column) };
    if (!c.flags.anonymous) {
        const st = c.style;
        k.floor = fixedEdges(st, left, right, true);
        const w = st.box.width;
        k.definite = (w.kind == .length_percentage and w.value.kind == .length) or flow.needsSizes(w);
        const bp = fixedEdges(st, left, right, false);
        const mw = st.box.min_width;
        if (fixedSize(st, mw, bp)) |v| {
            k.least = v +| k.floor;
        } else if (flow.needsSizes(mw)) {
            // `min-content` and its like: what its content asks.
            const own = try flow.intrinsic(g.l, c);
            k.least = (flow.specified(g.l, c, mw, null, bp, own, own.max +| bp) orelse 0) +| k.floor;
        } else if (mw.kind != .auto) k.least = k.floor;
    }
    return k;
}

/// Whether an item scrolls along an axis, as its style there says (as
/// Blink has it): its automatic minimum size there none.
fn scrollsIn(c: *const Box, a: usize) bool {
    if (!c.flags.scrolls or c.flags.anonymous) return false;
    const st = c.style.box;
    return box_mod.scrollsAlong(if (a == column) st.overflow_x else st.overflow_y);
}

/// §12.1's third step: the items whose contributions across hang on
/// their rows' heights measured again with the rows sized; whether one
/// changed.
fn remeasure(g: *Grid) Error!bool {
    const rows = &g.axes[row];
    var changed = false;
    // A subgrid's items in its rows, which are this grid's.
    for (g.subs.items()) |sub| {
        if (sub.cross or !sub.shares(column) or !sub.shares(row)) continue;
        if (!try remeasureSub(g, sub)) continue;
        changed = true;
        for (g.items.items()) |*it| {
            if (it.virtual == column) it.contribution[column] = virtualContribution(g, it, column);
        }
    }
    for (g.items.items()) |*it| {
        if (it.virtual != null or it.sub[column] or it.sub[row]) continue;
        // An orthogonal flow's widths hang on its rows' height, its room
        // along its lines (since 1.70) - not measured again where its
        // columns are all fixed, which take nothing of it.
        if (fixedRows(g, it) != null or !(hangsOnRows(it) or frame_mod.crossing(g.l, it.box))) continue;
        if (fixedSpan(g, column, it) != null) continue;
        const area_h = rows.spanned(it.start[row], it.span[row]);
        var k = try columnContribution(g, it, measureIn(g, it, area_h));
        // With the room its baseline group asks.
        if (byBaseline(it.align_x)) withShim(&k, it, column);
        const was = it.contribution[column];
        if (k.min == was.min and k.max == was.max) continue;
        it.contribution[column] = k;
        changed = true;
    }
    return changed;
}

/// §12.1's third step for a subgrid's items: its rows this grid's sized
/// ones, less its edges and the gaps' difference; whether one changed.
fn remeasureSub(g: *Grid, sub: *Sub) Error!bool {
    const it = g.items.items()[sub.item];
    const tracks = g.axes[row].tracks.items()[@intCast(it.start[row])..][0..@intCast(it.span[row])];
    const sg = sub.grid;
    const own = sg.axes[row].tracks.items();
    if (own.len != tracks.len) return false;
    const gap = subGap(sub, row, 0);
    for (tracks, own, 0..) |t, *o, i| {
        var v = t.base;
        v -|= if (i == 0) sub.edges[row][0] else halfGap(gap, tracks[i -| 1]);
        v -|= if (i +| 1 == tracks.len) sub.edges[row][1] else halfGap(gap, t);
        o.min = .{ .fixed = @max(0, v) };
        o.max = .{ .fixed = @max(0, v) };
    }
    var changed = false;
    for (sg.items.items()) |*inner| {
        if (inner.virtual != null or inner.sub[column] or inner.sub[row]) continue;
        if (!hangsOnRows(inner)) continue;
        const k = try columnContribution(sg, inner, measureIn(sg, inner, fixedRows(sg, inner)));
        const was = inner.contribution[column];
        if (k.min == was.min and k.max == was.max) continue;
        inner.contribution[column] = k;
        changed = true;
    }
    return changed;
}

/// Whether an item's widths may hang on its area's height: it takes a
/// percentage of it, or is stretched to it, and it has a ratio, or holds
/// a box that takes a percentage of its height or has a ratio.
fn hangsOnRows(it: *const Item) bool {
    const c = it.box;
    if (c.flags.anonymous) return false;
    const h = c.style.box.height;
    const percent = h.kind == .length_percentage and h.value.kind != .length;
    if (!percent and !stretchesDown(it)) return false;
    if (c.flags.replaced or flow.ratioOf(c) != null) return true;
    var child = c.first;
    while (child) |k| : (child = k.next) {
        if (k.flags.anonymous or k.out.absolutely()) continue;
        const kh = k.style.box.height;
        if (kh.kind == .length_percentage and kh.value.kind != .length) return true;
        if (k.flags.replaced or flow.ratioOf(k) != null) return true;
    }
    return false;
}

/// What an item's heights' percentages are of as its widths are found:
/// its area's height `area_h`, where that is known; and the height it is
/// stretched to there.
fn measureIn(g: *const Grid, it: *Item, area_h: ?i32) flow.Measure {
    const h = area_h orelse return .{};
    var m = flow.Measure{ .basis = h };
    it.align_y = alignOf(g, it.box, row);
    if (stretchesDown(it)) {
        var v = h;
        if (!it.box.flags.anonymous) {
            const margins = it.box.style.edges.margin;
            for ([_]usize{ top, bottom }) |side| {
                if (margins[side].kind == .length_percentage and margins[side].value.kind == .length) v -|= seam.fromPx(margins[side].value.px);
            }
        }
        m.stretched = @max(0, v);
    }
    return m;
}

/// How tall the rows an item spans are, where each has a fixed size;
/// null where one has not.
fn fixedRows(g: *Grid, it: *const Item) ?i32 {
    return fixedSpan(g, row, it);
}

/// How long the tracks an item spans along axis `a` are, where each has
/// a fixed size; null where one has not.
fn fixedSpan(g: *Grid, a: usize, it: *const Item) ?i32 {
    const tracks = g.axes[a].tracks.items();
    const first: usize = @intCast(it.start[a]);
    const n: usize = @intCast(it.span[a]);
    if (first +| n > tracks.len) return null;
    var v: i32 = 0;
    for (tracks[first..][0..n], 0..) |t, i| {
        const size = switch (t.min) {
            .fixed => |f| f,
            else => return null,
        };
        switch (t.max) {
            .fixed => |f| if (f != size) return null,
            else => return null,
        }
        v +|= size;
        if (i +| 1 < n) {
            v +|= t.gap_after;
            if (a == row and t.joins) v +|= g.row_spread;
        }
    }
    return v;
}

/// What `align-content` puts between rows all fixed in a content box
/// `height` high, as Blink's set geometry has it for the areas its items
/// are measured in (since 1.75): 0 for none, or a height not known.
fn rowSpread(g: *const Grid, height: ?i32) i32 {
    const h = height orelse return 0;
    if (g.frame) |f| {
        if (f.on[row]) return 0;
    }
    const tracks = g.axes[row].tracks.items();
    var total: i32 = 0;
    var shown: i32 = 0;
    for (tracks) |t| {
        const size = switch (t.min) {
            .fixed => |f| f,
            else => return 0,
        };
        switch (t.max) {
            .fixed => |f| if (f != size) return 0,
            else => return 0,
        }
        total +|= size;
        if (t.joins) total +|= g.axes[row].gap;
        if (!t.collapsed) shown +|= 1;
    }
    const free = h -| total;
    if (free <= 0) return 0;
    return switch (g.st.box.align_content) {
        .space_between => if (shown > 1) @divTrunc(free, shown -| 1) else 0,
        .space_around => if (shown > 0) @divTrunc(free, shown) else 0,
        .space_evenly => @divTrunc(free, shown +| 1),
        else => 0,
    };
}

/// The items' contributions down: each laid out as wide as the columns
/// make it, its height then; the room its row's baseline asks with it.
fn rowContributions(g: *Grid) Error!void {
    const cols = &g.axes[column];
    // A subgrid's items' first, laid out in its columns, which stand in
    // for them here.
    for (g.subs.items()) |sub| {
        if (!sub.shares(row)) continue;
        if (sub.cross) try crossColumns(g, sub) else try subRows(g, sub);
    }
    for (g.items.items(), 0..) |*it, index| {
        if (it.virtual != null) continue;
        const c = it.box;
        const area_w = cols.spanned(it.start[column], it.span[column]);
        it.align_x = alignOf(g, c, column);
        normalAcross(g, it);
        it.align_y = alignOf(g, c, row);
        subAlign(it);
        it.shim[row] = 0;
        if (it.sub[row]) continue;
        const sub = g.subOf(index);
        if (sub) |sb| {
            if (sb.shares(column)) try subSizes(g, sb, column);
        }
        const kept_frame = g.l.subgrid;
        defer g.l.subgrid = kept_frame;
        g.l.subgrid = if (sub) |sb| &sb.frame else null;
        const w = try itemWidth(g, it, area_w, null);
        it.width = w;
        const h_given = if (c.flags.anonymous) false else heightGiven(c.style.box.height);
        // An orthogonal flow's height not given: its least and greatest
        // widths along its own lines, which run down the rows (as Blink
        // sizes them; since 1.70) - a vertical item of an `auto` row as
        // high as its text on one line where the grid's height is not
        // known. Its edges are its own (`itemWidth`): it is not laid out
        // for what a layout would make of its height, but where its
        // baseline is shared along its row - laid out once each time the
        // grid is, not once for each time the rows are sized.
        const along = sub == null and !h_given and frame_mod.crossing(g.l, c);
        const shares = byBaseline(it.align_y);
        const kept = c.margin;
        // One aligned by its baseline laid out to find it, as narrow
        // along its lines as its content can be (as Chrome 159 measures
        // it: an orthogonal item of a `max-content` row aligned so is as
        // high as its longest word).
        const edges_down = c.margin[top] +| c.margin[bottom] +| c.border[top] +| c.border[bottom] +| c.padding[top] +| c.padding[bottom];
        const room: ?i32 = if (along and shares) (try alongOf(g, it)).min +| edges_down else null;
        if (!along or shares) try layOutItem(g, it, w, area_w, room, null, false, true);
        c.margin = kept;
        const margins = c.margin[top] +| c.margin[bottom];
        const bp = c.border[top] +| c.border[bottom] +| c.padding[top] +| c.padding[bottom];
        var outer = c.height +| margins;
        var k = Contribution{ .scrolls = scrollsIn(c, row) };
        k.floor = margins +| bp;
        k.definite = h_given;
        if (!c.flags.anonymous) {
            const st = c.style;
            if (fixedSize(st, st.box.min_height, bp)) |v| {
                k.least = v +| k.floor;
            } else if (st.box.min_height.kind != .auto) k.least = k.floor;
        }
        if (along) {
            const s = try alongOf(g, it);
            if (!shares) outer = s.min +| k.floor;
            k.min = s.min +| k.floor;
            k.max = @max(s.min, s.max) +| k.floor;
            k.content = k.min;
        } else {
            k.min = outer;
            k.max = outer;
            k.content = outer;
        }
        it.contribution[row] = k;
        if (shares) baselineOf(g, it, row);
    }
    for (g.items.items()) |*it| {
        if (it.virtual == row) virtualBaselines(g, it, row);
    }
    // Baseline groups: the items of one row aligned by their first
    // baselines, and of one by their last, as high as their shared
    // baseline makes them - a subgrid's in its rows too.
    shimBaselines(g, row);
    for (g.items.items()) |*it| {
        if (it.virtual) |v| {
            if (v == row) {
                it.contribution[row] = virtualContribution(g, it, row);
                it.contribution[row].min +|= it.shim[row];
                it.contribution[row].max +|= it.shim[row];
                it.contribution[row].content +|= it.shim[row];
            }
            continue;
        }
        if (it.sub[row]) {
            it.contribution[row] = .{};
            continue;
        }
        if (byBaseline(it.align_y)) withShim(&it.contribution[row], it, row);
    }
}

/// An item's contribution along `a` with the room its baseline group
/// asks beyond its own: its shim, found as it was laid out to find its
/// baseline - as narrow as its content can be -, its greatest
/// contribution less what its ascent grows by as wide as it asks (as
/// Blink's shim of a baseline found so comes out: an orthogonal item
/// aligned by a baseline made up at its block-end edge contributes
/// to a `max-content` row as its longest word does).
fn withShim(k: *Contribution, it: *const Item, a: usize) void {
    const grown = @divTrunc((k.max -| k.min) *| it.grows[a], 2);
    k.min +|= it.shim[a];
    k.content +|= it.shim[a];
    k.max = @max(k.min, k.max +| it.shim[a] -| grown);
}

/// Whether an item's contribution down is its height given: a length,
/// or a keyword that asks for what it holds.
fn heightGiven(h: css.Size) bool {
    return (h.kind == .length_percentage and h.value.kind == .length) or flow.needsSizes(h);
}

/// An orthogonal flow's least and greatest widths along its own lines
/// (`frame.alongSizes`): what it holds alone makes them, so found once
/// for the grid however often its rows are sized.
fn alongOf(g: *Grid, it: *Item) Error!Sizes {
    if (it.along) |s| return s;
    const s = try frame_mod.alongSizes(g.l, it.box);
    it.along = s;
    return s;
}

/// Whether an item takes part in the baseline groups along axis `a`:
/// not a subgrid along it, whose items do, standing in.
fn sharesBaseline(it: *const Item, a: usize) bool {
    if (it.sub[a]) return false;
    if (it.virtual) |v| return v == a and it.inner != Item.none;
    return true;
}

/// A subgrid's item's baselines as it stands in this grid's tracks along
/// `a`: its own, the subgrid's edges or half the gaps' difference beside
/// it.
fn virtualBaselines(g: *const Grid, v: *Item, a: usize) void {
    const al = if (a == row) &v.align_y else &v.align_x;
    al.* = .{ .place = .start, .safe = false };
    v.ascent[a] = 0;
    v.descent[a] = 0;
    v.major[a] = true;
    v.grows[a] = 0;
    if (v.inner == Item.none) return;
    const sub = g.subs.items()[v.sub_index];
    const it = g.items.items()[sub.item];
    const inner = sub.grid.items.items()[v.inner];
    // Its baselines along the subgrid's axis that lies along this one:
    // the other where its writing mode crosses the grid's (since 1.75).
    const ia = sub.own[a];
    const tracks = g.axes[a].tracks.items();
    const gap = subGap(sub, a, 0);
    const before = if (v.start[a] == it.start[a]) sub.edges[a][0] else halfGap(gap, tracks[@intCast(v.start[a] -| 1)]);
    const after = if (v.end(a) == it.end(a)) sub.edges[a][1] else halfGap(gap, tracks[@intCast(v.end(a) -| 1)]);
    al.* = if (ia == row) inner.align_y else inner.align_x;
    // Its group's side the other one of this grid's where the subgrid's
    // tracks run the other way.
    v.major[a] = inner.major[ia] != sub.flip[a];
    v.grows[a] = inner.grows[ia];
    // From the side its group aligns to.
    const near = if (v.major[a]) before else after;
    const far = if (v.major[a]) after else before;
    v.ascent[a] = near +| inner.ascent[ia];
    v.descent[a] = inner.descent[ia] +| far;
}

/// A subgrid stretched along the axes it is one along: its tracks there
/// are the grid's.
fn subAlign(it: *Item) void {
    if (it.sub[column]) it.align_x = .{ .place = .stretch, .safe = false };
    if (it.sub[row]) it.align_y = .{ .place = .stretch, .safe = false };
}

/// A subgrid's items' heights, for its rows that are this grid's: its
/// columns sized in the width its area gives it - this grid's where they
/// are -, its items laid out in them.
fn subRows(g: *Grid, sub: *Sub) Error!void {
    const it = &g.items.items()[sub.item];
    const c = it.box;
    const sg = sub.grid;
    const area_w = g.axes[column].spanned(it.start[column], it.span[column]);
    it.align_x = alignOf(g, c, column);
    subAlign(it);
    if (sub.shares(column)) try subSizes(g, sub, column);
    const kept_frame = g.l.subgrid;
    defer g.l.subgrid = kept_frame;
    g.l.subgrid = &sub.frame;
    const w = try itemWidth(g, it, area_w, null);
    const inner_w = @max(0, w -| c.border[left] -| c.border[right] -| c.padding[left] -| c.padding[right]);
    sg.axes[column].gap = gapFor(sg, column, inner_w);
    try buildTracks(sg, column, inner_w);
    if (!sub.shares(column)) try columnContributions(sg);
    try sizeTracks(sg, column, inner_w, .layout, 0, null);
    alignTracks(sg, column, inner_w);
    g.l.subgrid = null;
    try rowContributions(sg);
}

/// A subgrid whose writing mode crosses the grid's, its rows along this
/// grid's columns: its items' heights in its own frame, which stand in
/// for them here - its columns, along this grid's rows not sized yet,
/// sized as its content asks (since 1.38).
fn crossRows(g: *Grid, sub: *Sub) Error!void {
    const sg = sub.grid;
    const kept_frame = g.l.subgrid;
    defer g.l.subgrid = kept_frame;
    g.l.subgrid = null;
    try buildTracks(sg, column, null);
    try columnContributions(sg);
    try sizeTracks(sg, column, null, .layout, 0, null);
    alignTracks(sg, column, sg.axes[column].total());
    try rowContributions(sg);
}

/// A subgrid whose writing mode crosses the grid's, its columns along
/// this grid's rows: its items' widths in its own frame, which stand in
/// for them here - its rows this grid's columns, sized, where they are
/// (since 1.38).
fn crossColumns(g: *Grid, sub: *Sub) Error!void {
    const sg = sub.grid;
    if (sub.shares(column)) {
        try subSizes(g, sub, column);
        try buildTracks(sg, row, null);
    }
    try columnContributions(sg);
}

/// The shims along axis `a` (§11.4): in each baseline-sharing group -
/// the items aligned by their baselines in the major group of the track
/// they start in, or in the minor group of the one they end in - each
/// item's the room the group's greatest ascent leaves above its own.
fn shimBaselines(g: *Grid, a: usize) void {
    const items = g.items.items();
    // A subgrid's tracks are the grid's: the grid shares its items'
    // baselines.
    if (g.frame) |f| {
        if (f.on[a]) {
            const given = f.shims[a].items();
            for (items, 0..) |*it, i| it.shim[a] = if (i < given.len) given[i] else 0;
            return;
        }
    }
    const n = g.axes[a].tracks.len;
    // The greatest ascent of each track's groups, major and minor, on
    // the stack for a grid of few tracks, else in the layout's memory -
    // one pass over the items each way, for a grid of many.
    var few: [2][32]i32 = undefined;
    var many: List(i32) = .{};
    defer many.deinit(g.l.memory);
    var most: [2][]i32 = undefined;
    if (n <= 32) {
        most = .{ few[0][0..n], few[1][0..n] };
    } else {
        many.reserve(g.l.memory, n *| 2) catch {
            for (items) |*it| it.shim[a] = 0;
            return;
        };
        many.len = n *| 2;
        most = .{ many.items()[0..n], many.items()[n..][0..n] };
    }
    @memset(most[0], 0);
    @memset(most[1], 0);
    for (items) |*it| {
        it.shim[a] = 0;
        if (!sharesBaseline(it, a)) continue;
        if (!byBaseline(if (a == row) it.align_y else it.align_x)) continue;
        const t = groupTrack(it, a, n) orelse continue;
        const m = &most[@intFromBool(!it.major[a])][t];
        m.* = @max(m.*, it.ascent[a]);
    }
    for (items) |*it| {
        if (!sharesBaseline(it, a)) continue;
        if (!byBaseline(if (a == row) it.align_y else it.align_x)) continue;
        const t = groupTrack(it, a, n) orelse continue;
        it.shim[a] = most[@intFromBool(!it.major[a])][t] -| it.ascent[a];
    }
}

/// The track whose baseline-sharing group an item is in along `a`: the
/// one it starts in for the major group, the one it ends in for the
/// minor (as Blink keys them).
fn groupTrack(it: *const Item, a: usize, n: usize) ?usize {
    const t = if (it.major[a]) it.start[a] else it.end(a) -| 1;
    if (t < 0 or t >= n) return null;
    return @intCast(t);
}

/// An item's baseline along axis `a` as it is laid out (CSS Align 3's
/// 9.1 and 9.3), as Blink finds it (`DetermineBaselineWritingMode`,
/// `DetermineBaselineGroup`, `GetLogicalBaseline`; since 1.75): read in
/// a writing mode - down the rows its own where it is parallel to the
/// container's, else the container's; across the columns its own where
/// it is orthogonal, else `vertical-lr` (`vertical-rl` in a grid from
/// right to left) for a `horizontal-tb` item and `horizontal-tb` for a
/// vertical one -, the item's own baseline where that writing mode is
/// its own (an orthogonal flow's down its blocks, `Box.own_baselines`;
/// a scroll container's held in its border box), else one made up of
/// its border box: its middle where the container's baseline is the
/// central one, its block-start edge in `vertical-lr`, else its
/// block-end edge. Its group the major one where that writing mode is
/// the container's (down the rows), or runs the way the container's
/// direction does (across), its last baseline turning it; its ascent
/// from its margin edge at the side its group aligns to. One whose
/// baseline is made up, whose size along the axis hangs on tracks that
/// size to their content or share the room (a percentage, `stretch`),
/// takes no part in its group (§10.5's cyclic dependency): aligned to
/// its group's side instead, safe (Blink's `SetAlignmentFallback`).
fn baselineOf(g: *const Grid, it: *Item, a: usize) void {
    const c = it.box;
    const al = if (a == row) &it.align_y else &it.align_x;
    const last = al.place == .last_baseline;
    const cmode = g.st.text.writing_mode;
    const own_mode = c.style.text.writing_mode;
    const ltr = !g.rtl;
    const parallel = (own_mode == .horizontal_tb) == (cmode == .horizontal_tb);
    const mode: css.WritingMode = if (a == row)
        (if (parallel) own_mode else cmode)
    else if (!parallel)
        own_mode
    else if (own_mode == .horizontal_tb)
        (if (ltr) .vertical_lr else .vertical_rl)
    else
        .horizontal_tb;
    const major = if (a == row) (mode == cmode) != last else switch (mode) {
        .horizontal_tb, .vertical_lr, .sideways_lr => ltr != last,
        .vertical_rl, .sideways_rl => ltr == last,
    };
    // The physical side the axis starts at, in the container's frame.
    const sides = frame_mod.sidesOf(g.box.frame);
    const start_side = if (a == row) sides[0] else if (g.rtl) sides[1] else sides[3];
    const size = if (a == row) c.height else c.width;
    // Its baseline from the axis' start edge of its border box.
    var from: ?i32 = null;
    if (mode == own_mode) {
        if (frame_mod.crossing(g.l, c)) {
            if (if (last) c.own_baselines[1] else c.own_baselines[0]) |b| {
                from = if (blockStartOf(own_mode) == start_side) b else size -| b;
            }
        } else if (if (last) c.last_baseline else c.first_baseline) |b| {
            // From its top in the container's frame.
            from = if (a == row) b else null;
        }
        if (from) |*b| {
            if (c.flags.scrolls) b.* = std.math.clamp(b.*, 0, size);
        }
    }
    const made_up = from == null;
    const p = from orelse made: {
        const cst = g.st.text;
        const central = g.box.frame.vertical() and cst.text_orientation != .sideways and
            (cst.writing_mode == .vertical_rl or cst.writing_mode == .vertical_lr);
        if (central) break :made @divTrunc(size, 2);
        // The block-start edge in `vertical-lr`, else the block-end one.
        const at_start = (blockStartOf(mode) == start_side) == (mode == .vertical_lr);
        break :made if (at_start) 0 else size;
    };
    const m_start = if (a == row) c.margin[top] else if (g.rtl) c.margin[right] else c.margin[left];
    const m_end = if (a == row) c.margin[bottom] else if (g.rtl) c.margin[left] else c.margin[right];
    it.major[a] = major;
    const d = if (major) p else size -| p;
    it.grows[a] = if (!made_up or d == 0) 0 else if (d == size) 2 else 1;
    it.ascent[a] = if (major) m_start +| p else m_end +| (size -| p);
    it.descent[a] = m_start +| size +| m_end -| it.ascent[a];
    if (made_up and spansContentSized(g, a, it) and hangsOnTracks(c, a)) {
        al.* = .{ .place = if (major) .start else .end, .safe = true };
    }
}

/// The physical side a writing mode's blocks start at.
fn blockStartOf(mode: css.WritingMode) usize {
    return switch (mode) {
        .horizontal_tb => top,
        .vertical_rl, .sideways_rl => right,
        .vertical_lr, .sideways_lr => left,
    };
}

/// Whether an item spans a track along `a` sized by its content or by
/// a share of the room.
fn spansContentSized(g: *const Grid, a: usize, it: *const Item) bool {
    const tracks = g.axes[a].tracks.items();
    const first: usize = @intCast(@max(0, it.start[a]));
    const n: usize = @intCast(@max(0, it.span[a]));
    if (first >= tracks.len) return false;
    for (tracks[first..@min(tracks.len, first +| n)]) |t| {
        if (t.min.intrinsic() or t.max.intrinsic() or t.flexible()) return true;
    }
    return false;
}

/// Whether an item's size along `a` hangs on its area's: its size, its
/// least or its greatest a percentage of it, or `stretch` (Blink's
/// `HasPercentOrStretch` of all three).
fn hangsOnTracks(c: *const Box, a: usize) bool {
    if (c.flags.anonymous) return false;
    const b = c.style.box;
    const sizes = if (a == row) [3]css.Size{ b.height, b.min_height, b.max_height } else [3]css.Size{ b.width, b.min_width, b.max_width };
    for (sizes) |s| {
        if ((s.kind == .length_percentage and s.value.kind != .length) or s.kind == .stretch) return true;
    }
    return false;
}

/// An item's least contribution along an axis (§6.6): its min-content
/// one where its size is given; else its least size's margin box, its
/// content's where that is `auto` and it spans a track of an `auto` least
/// size - held in by the tracks it spans where their max sizing functions
/// are all lengths -, and none for one that scrolls.
fn minimumOf(g: *const Grid, a: usize, it: *const Item) i32 {
    const k = it.contribution[a];
    if (k.definite) return k.min;
    // The room its baseline group asks beyond its own as a margin of its
    // (as Blink adds it): past what holds its content in.
    const shim = it.shim[a];
    if (k.least) |v| return v +| shim;
    if (k.scrolls) return k.floor +| shim;
    const tracks = g.axes[a].tracks.items()[@intCast(it.start[a])..][0..@intCast(it.span[a])];
    var auto_min = false;
    var flexible = false;
    var fixed = true;
    var fixed_sum: i32 = g.axes[a].gapsIn(it.start[a], it.span[a]);
    for (tracks) |t| {
        if (t.min == .auto) auto_min = true;
        if (t.flexible()) flexible = true;
        if (t.fixedMax()) |v| fixed_sum +|= v else fixed = false;
    }
    if (!auto_min) return k.floor +| shim;
    if (tracks.len > 1 and flexible) return k.floor +| shim;
    var v = k.content;
    if (fixed) v = @min(v -| shim, @max(k.floor, fixed_sum -| shim)) +| shim;
    return v;
}

/// An item's contribution held in by the fixed max sizing functions of
/// the tracks it spans, where all are fixed - and no less than its least
/// one: its limited contribution (§11.5).
fn limited(g: *const Grid, a: usize, it: *const Item, v: i32) i32 {
    const tracks = g.axes[a].tracks.items()[@intCast(it.start[a])..][0..@intCast(it.span[a])];
    var sum: i32 = g.axes[a].gapsIn(it.start[a], it.span[a]);
    var held = v;
    for (tracks) |t| {
        if (t.limitingMax()) |m| sum +|= m else break;
    } else held = @min(held, sum);
    return @max(held, minimumOf(g, a, it));
}

fn crossesFlexible(g: *const Grid, a: usize, it: *const Item) bool {
    const tracks = g.axes[a].tracks.items()[@intCast(it.start[a])..][0..@intCast(it.span[a])];
    for (tracks) |t| {
        if (t.flexible()) return true;
    }
    return false;
}

// --- sizing the tracks --------------------------------------------------------------------

/// The steps of §11.5 that take items' contributions in.
const Phase = enum { intrinsic_min, content_min, max_content_min, intrinsic_max, max_content_max };

fn isMaxPhase(p: Phase) bool {
    return p == .intrinsic_max or p == .max_content_max;
}

fn affected(t: Track, phase: Phase, mode: Mode) bool {
    return switch (phase) {
        .intrinsic_min => t.min.intrinsic(),
        .content_min => t.min == .min_content or t.min == .max_content,
        .max_content_min => t.min == .max_content or (mode == .max_content and t.min == .auto),
        .intrinsic_max => t.max.intrinsic(),
        .max_content_max => t.max == .max_content or t.max == .auto,
    };
}

fn contributionFor(g: *const Grid, a: usize, it: *const Item, phase: Phase, mode: Mode) i32 {
    const k = it.contribution[a];
    return switch (phase) {
        .intrinsic_min => if (mode == .layout) minimumOf(g, a, it) else limited(g, a, it, k.min),
        .content_min, .intrinsic_max => k.min,
        .max_content_min => if (mode == .max_content) limited(g, a, it, k.max) else k.max,
        .max_content_max => k.max,
    };
}

/// The size a step grows: the base size, or the growth limit - the base
/// size where that has none.
fn affectedSize(t: Track, phase: Phase) i32 {
    if (!isMaxPhase(phase)) return t.base;
    return if (t.limit >= infinite) t.base else t.limit;
}

/// How far a step may grow a track before it is frozen (§11.5's
/// "distribute space up to limits").
fn limitOf(t: Track, phase: Phase) i32 {
    if (!isMaxPhase(phase)) {
        var lim = t.limit;
        if (t.fit) |f| lim = @min(lim, @max(f, t.base));
        return lim;
    }
    if (t.limit < infinite and !t.growable) return t.limit;
    if (t.fit) |f| return @max(f, t.base);
    return infinite;
}

/// The tracks of an axis sized (§11.3 - 11.8): `available` the room
/// they have where it is known, `least` and `most` the container's least
/// and greatest content sizes along the axis.
fn sizeTracks(g: *Grid, a: usize, available: ?i32, mode: Mode, least: i32, most: ?i32) Error!void {
    const ax = &g.axes[a];
    const tracks = ax.tracks.items();
    for (tracks) |*t| {
        t.base = switch (t.min) {
            .fixed => |v| v,
            else => 0,
        };
        t.limit = switch (t.max) {
            .fixed => |v| v,
            else => infinite,
        };
        if (t.limit < t.base) t.limit = t.base;
        t.growable = false;
    }
    // The items in tracks of what their content asks, by span; then
    // those in shares.
    var widest: i32 = 0;
    for (g.items.items()) |*it| {
        if (it.sizes(a) and !crossesFlexible(g, a, it)) widest = @max(widest, it.span[a]);
    }
    var span: i32 = 1;
    while (span <= widest) : (span +|= 1) try takeIn(g, a, mode, span, false);
    try takeIn(g, a, mode, 0, true);
    for (tracks) |*t| {
        if (t.limit >= infinite) t.limit = t.base;
        t.growable = false;
    }
    try maximize(g, a, available, mode);
    try expandFlexible(g, a, available, mode, least, most);
    stretchAuto(g, a, available, mode, least);
    ax.sized = true;
}

/// One round of §11.5: the items that span `span` tracks, none of a
/// share - or, with `flexible`, all that span one, their room going to
/// the shares alone.
fn takeIn(g: *Grid, a: usize, mode: Mode, span: i32, flexible: bool) Error!void {
    const phases = [_]Phase{ .intrinsic_min, .content_min, .max_content_min, .intrinsic_max, .max_content_max };
    const tracks = g.axes[a].tracks.items();
    var any = false;
    for (g.items.items()) |*it| {
        if (!it.sizes(a)) continue;
        const crosses = crossesFlexible(g, a, it);
        if (flexible != crosses) continue;
        if (!flexible and it.span[a] != span) continue;
        any = true;
    }
    if (!any) return;
    for (phases) |phase| {
        if (phase == .intrinsic_max) {
            for (tracks) |*t| {
                if (t.limit < infinite and t.limit < t.base) t.limit = t.base;
            }
            // The shares' max is no content size: nothing more for them.
            if (flexible) break;
        }
        try distribute(g, a, mode, phase, span, flexible);
    }
    for (tracks) |*t| t.growable = false;
}

/// §11.5's "distribute extra space" for one step: each item's room
/// beyond the tracks it spans shared out among those the step grows,
/// the largest share each track takes, added.
fn distribute(g: *Grid, a: usize, mode: Mode, phase: Phase, span: i32, flexible: bool) Error!void {
    const ax = &g.axes[a];
    const tracks = ax.tracks.items();
    for (tracks) |*t| {
        t.planned = 0;
        t.touched = false;
    }
    for (g.items.items()) |*it| {
        if (!it.sizes(a)) continue;
        if (crossesFlexible(g, a, it) != flexible) continue;
        if (!flexible and it.span[a] != span) continue;
        const first: usize = @intCast(it.start[a]);
        const spanned = tracks[first..][0..@intCast(it.span[a])];
        var count: usize = 0;
        for (spanned) |*t| {
            t.incurred = 0;
            t.frozen = !(affected(t.*, phase, mode) and (!flexible or t.flexible()));
            if (!t.frozen) count +|= 1;
        }
        if (count == 0) continue;
        for (spanned) |*t| {
            if (!t.frozen) t.touched = true;
        }
        var sum: i32 = ax.gapsIn(it.start[a], it.span[a]);
        for (spanned) |t| sum +|= affectedSize(t, phase);
        var space = contributionFor(g, a, it, phase, mode) -| sum;
        if (space <= 0) continue;
        if (flexible) {
            // In proportion to their shares, else alike.
            var shares: f64 = 0;
            for (spanned) |t| {
                if (!t.frozen) shares += t.factor();
            }
            var left_over = space;
            var n = count;
            for (spanned) |*t| {
                if (t.frozen) continue;
                n -|= 1;
                const part: i32 = if (n == 0) left_over else if (shares > 0) seam.clampUnits(@as(f64, @floatFromInt(space)) * t.factor() / shares) else @divTrunc(space, @as(i32, @intCast(count)));
                t.incurred = part;
                left_over -|= part;
            }
        } else {
            space = try fill(g, spanned, space, phase, true);
            if (space > 0) {
                // Beyond the limits: to the tracks whose max is of what
                // their content asks, else all the step grows.
                var beyond: usize = 0;
                for (spanned) |*t| {
                    const grows = affected(t.*, phase, mode);
                    const wanted = switch (phase) {
                        .intrinsic_min, .content_min => grows and t.max.intrinsic(),
                        .max_content_min => grows and (t.max == .max_content or t.max == .auto),
                        else => grows,
                    };
                    t.frozen = !wanted;
                    if (wanted) beyond +|= 1;
                }
                if (beyond == 0) {
                    for (spanned) |*t| t.frozen = !affected(t.*, phase, mode);
                }
                _ = try fill(g, spanned, space, phase, false);
            }
        }
        for (spanned) |*t| {
            if (affected(t.*, phase, mode) and (!flexible or t.flexible())) t.planned = @max(t.planned, t.incurred);
        }
    }
    for (tracks) |*t| {
        if (!t.touched) continue;
        if (!isMaxPhase(phase)) {
            t.base +|= t.planned;
            continue;
        }
        if (t.limit >= infinite) {
            t.limit = t.base +| t.planned;
            if (phase == .intrinsic_max) t.growable = true;
        } else t.limit +|= t.planned;
    }
}

/// How far a track may still grow in a step: to its limit where
/// `limits` says, else without end - but `fit-content()`'s growth limit,
/// which grows no further than its limit.
fn roomOf(t: Track, phase: Phase, limits: bool) i32 {
    if (!limits) {
        if (phase == .max_content_max) {
            if (t.fit) |f| return @max(0, @max(f, t.base) -| affectedSize(t, phase) -| t.incurred);
        }
        return infinite;
    }
    const most = limitOf(t, phase);
    if (most >= infinite) return infinite;
    return @max(0, most -| affectedSize(t, phase) -| t.incurred);
}

const ByRoom = struct {
    tracks: []const Track,
    phase: Phase,
    limits: bool,

    fn less(ctx: ByRoom, x: u32, y: u32) bool {
        return roomOf(ctx.tracks[x], ctx.phase, ctx.limits) < roomOf(ctx.tracks[y], ctx.phase, ctx.limits);
    }
};

/// `space` shared out alike among the tracks not frozen, each up to its
/// limit where `limits` says, the least room first: what is left.
fn fill(g: *Grid, spanned: []Track, space_in: i32, phase: Phase, limits: bool) Error!i32 {
    g.order.clear();
    for (spanned, 0..) |t, i| {
        if (!t.frozen) try g.order.append(g.l.memory, @intCast(i));
    }
    const order = g.order.items();
    std.sort.pdq(u32, order, ByRoom{ .tracks = spanned, .phase = phase, .limits = limits }, ByRoom.less);
    var space = space_in;
    var n: i32 = @intCast(order.len);
    for (order) |i| {
        const t = &spanned[i];
        const share = @divTrunc(space, n);
        const inc = @min(share, roomOf(t.*, phase, limits));
        t.incurred +|= inc;
        space -|= inc;
        n -|= 1;
    }
    return space;
}

/// §11.6: the room left shared out to the tracks up to their growth
/// limits - all the way where it is not known, or the grid is sized
/// under a max-content constraint. A greatest size is not the room (as
/// Blink has it): the tracks overflow it.
fn maximize(g: *Grid, a: usize, available: ?i32, mode: Mode) Error!void {
    if (mode == .min_content) return;
    const ax = &g.axes[a];
    const tracks = ax.tracks.items();
    const room: ?i32 = if (mode == .layout) available else null;
    const r = room orelse {
        for (tracks) |*t| t.base = @max(t.base, t.limit);
        return;
    };
    const free = r -| ax.total();
    if (free <= 0) return;
    // Alike, the tracks with the least room first.
    for (tracks) |*t| {
        t.incurred = 0;
        t.frozen = t.limit <= t.base;
    }
    _ = try fill(g, tracks, free, .intrinsic_min, true);
    for (tracks) |*t| t.base +|= t.incurred;
}

/// §11.7: the shares sized - from the room left where it is known,
/// else from what the shares' tracks and the items in them ask, then
/// held in by the container's least and greatest sizes.
fn expandFlexible(g: *Grid, a: usize, available: ?i32, mode: Mode, least: i32, most: ?i32) Error!void {
    if (mode == .min_content) return;
    const ax = &g.axes[a];
    const tracks = ax.tracks.items();
    var any = false;
    for (tracks) |t| {
        if (t.flexible()) any = true;
    }
    if (!any) return;
    var fr: f64 = 0;
    if (mode == .layout and available != null) {
        fr = findFr(ax, 0, ax.count(), available.?);
    } else {
        for (tracks) |t| {
            if (!t.flexible()) continue;
            const f = t.factor();
            const base: f64 = @floatFromInt(t.base);
            fr = @max(fr, if (f > 1) base / f else base);
        }
        for (g.items.items()) |*it| {
            if (!it.sizes(a) or !crossesFlexible(g, a, it)) continue;
            fr = @max(fr, findFr(ax, it.start[a], it.span[a], it.contribution[a].max));
        }
        if (mode == .layout) {
            var sum: i64 = ax.total();
            for (tracks) |t| {
                if (t.flexible()) sum +|= @max(0, sized(fr, t) -| t.base);
            }
            if (sum < least) {
                fr = findFr(ax, 0, ax.count(), least);
            } else if (most) |m| {
                if (sum > m) fr = findFr(ax, 0, ax.count(), m);
            }
        }
    }
    // What each share leaves over the 64th it is cut to goes to the next
    // (as Blink has it): the shares fill the room to the last 64th.
    var left_over: f64 = 0;
    for (tracks) |*t| {
        if (!t.flexible()) continue;
        const share = fr * t.factor() + left_over;
        const v = sizedBy(share, 1);
        left_over = if (v > 0 and v < infinite) share - @as(f64, @floatFromInt(v)) else 0;
        t.base = @max(t.base, v);
    }
}

fn hasFlexible(ax: *const Axis) bool {
    for (ax.tracks.items()) |t| {
        if (t.flexible()) return true;
    }
    return false;
}

fn sized(fr: f64, t: Track) i32 {
    return sizedBy(fr, t.factor());
}

/// `fr` times `factor` to the nearest 64th: a factor as `0.7`, a float
/// a little under it, still makes the size it names.
fn sizedBy(fr: f64, factor: f64) i32 {
    const v = fr * factor;
    if (!(v > 0)) return 0;
    return @intFromFloat(@round(@min(v, @as(f64, @floatFromInt(infinite)))));
}

/// §11.7.1, "find the size of an fr": of `n` tracks from `first`, filling
/// `space`.
fn findFr(ax: *Axis, first: i32, n: i32, space: i32) f64 {
    const tracks = ax.tracks.items()[@intCast(first)..][0..@intCast(n)];
    var left_over: f64 = @floatFromInt(space -| ax.gapsIn(first, n));
    var shares: f64 = 0;
    for (tracks) |*t| {
        t.frozen = !t.flexible();
        if (t.frozen) left_over -= @floatFromInt(t.base) else shares += t.factor();
    }
    while (true) {
        const hypothetical = left_over / @max(shares, 1);
        var again = false;
        for (tracks) |*t| {
            if (t.frozen) continue;
            if (hypothetical * t.factor() < @as(f64, @floatFromInt(t.base))) {
                t.frozen = true;
                left_over -= @floatFromInt(t.base);
                shares -= t.factor();
                again = true;
            }
        }
        if (!again) return @max(0, hypothetical);
    }
}

/// §11.8: the room left shared out alike to the tracks of an `auto` max,
/// where the content is distributed `normal` or `stretch` - the room the
/// container's least size makes where its own is not known.
fn stretchAuto(g: *Grid, a: usize, available: ?i32, mode: Mode, least: i32) void {
    if (mode != .layout) return;
    const stretches = if (a == column) blk: {
        const k = g.st.layout.justify_content.kind;
        break :blk k == .normal or k == .stretch;
    } else blk: {
        const k = g.st.box.align_content;
        break :blk k == .normal or k == .stretch;
    };
    if (!stretches) return;
    const ax = &g.axes[a];
    const tracks = ax.tracks.items();
    const room = available orelse (if (least > 0) least else return);
    const free = room -| ax.total();
    if (free <= 0) return;
    var n: i32 = 0;
    for (tracks) |t| {
        if (t.max == .auto and !t.collapsed) n +|= 1;
    }
    var left_over = free;
    for (tracks) |*t| {
        if (t.max != .auto or t.collapsed) continue;
        const share = @divTrunc(left_over, n);
        t.base +|= share;
        left_over -|= share;
        n -|= 1;
    }
}

// --- putting the tracks and the items in place ------------------------------------------

/// The tracks placed in a content box `size` long (CSS Align 3's content
/// distribution): `justify-content` the columns, `align-content` the
/// rows.
fn alignTracks(g: *Grid, a: usize, size: i32) void {
    const ax = &g.axes[a];
    const tracks = ax.tracks.items();
    // A subgrid's tracks along that axis are the grid's: none distributed.
    const in_frame = if (g.frame) |f| f.on[a] else false;
    // The room put between them before taken out again.
    for (tracks) |*t| {
        if (t.joins) t.gap_after = ax.gap;
    }
    var shown: i32 = 0;
    for (tracks) |t| {
        if (!t.collapsed) shown +|= 1;
    }
    const free = size -| ax.total();
    const Kind = enum { start, end, center, between, around, evenly };
    var kind: Kind = .start;
    var safe = false;
    if (a == column) {
        const jc = g.st.layout.justify_content;
        safe = jc.overflow == .safe;
        // `flow-start` and `flow-end` (css.library 1.27) as `flex-start`
        // and `flex-end`, which are `start` and `end` here.
        kind = switch (jc.kind) {
            .end, .flex_end, .flow_end => .end,
            .center => .center,
            .left => if (g.rtl) .end else .start,
            .right => if (g.rtl) .start else .end,
            .space_between => .between,
            .space_around => .around,
            .space_evenly => .evenly,
            else => .start,
        };
    } else {
        safe = g.st.layout.align_content_overflow == .safe;
        kind = switch (g.st.box.align_content) {
            .end, .flex_end, .flow_end, .last_baseline => .end,
            .center => .center,
            .space_between => .between,
            .space_around => .around,
            .space_evenly => .evenly,
            else => .start,
        };
    }
    var offset: i32 = 0;
    var between: i32 = 0;
    if ((free < 0 and safe) or in_frame) {
        kind = .start;
    }
    switch (kind) {
        .start => {},
        .end => offset = free,
        .center => offset = @divTrunc(free, 2),
        .between => {
            if (free > 0 and shown > 1) between = @divTrunc(free, shown -| 1);
        },
        // Their fallback is `safe center`: at the start where the tracks
        // overflow.
        .around => {
            if (free > 0 and shown > 0) {
                between = @divTrunc(free, shown);
                offset = @divTrunc(between, 2);
            } else offset = @max(0, @divTrunc(free, 2));
        },
        .evenly => {
            if (free > 0 and shown > 0) {
                between = @divTrunc(free, shown +| 1);
                offset = between;
            } else offset = @max(0, @divTrunc(free, 2));
        },
    }
    // A subgrid's where the grid it is in puts them.
    if (in_frame and g.frame.?.known[a]) {
        const given = g.frame.?.at[a].items();
        if (given.len == tracks.len and tracks.len > 0) {
            for (tracks, given) |*t, v| t.at = v;
            // Its gaps what its tracks leave between them.
            for (tracks[0..tracks.len -| 1], tracks[1..]) |*t, next| t.gap_after = next.at -| t.at -| t.base;
            return;
        }
    }
    var at = offset;
    for (tracks) |*t| {
        t.at = at;
        at +|= t.base +| t.gap_after;
        if (t.joins) {
            at +|= between;
            t.gap_after +|= between;
        }
    }
}

/// Where an item goes in its area along an axis (CSS Align 3's self
/// alignment): its `justify-self` or `align-self`, its container's
/// `justify-items` or `align-items` for `auto` - an anonymous item's.
fn alignOf(g: *const Grid, item: *const Box, a: usize) Alignment {
    const lay = g.st.layout;
    var al: css.Alignment = .{ .kind = .auto };
    if (!item.flags.anonymous) al = if (a == column) item.style.layout.justify_self else item.style.layout.align_self;
    if (al.kind == .auto) {
        al = if (a == column) lay.justify_items else lay.align_items;
        // `legacy` alone is `normal`; with a position, that position.
        if (al.kind == .legacy) al = .{ .kind = .normal };
    }
    // `normal` stretches all but a picture or a field drawn whole that
    // has a ratio, or a box of an `aspect-ratio` - across, one whose
    // height is a percentage it stretches where its rows are not fixed
    // (`normalAcross`), as Blink's `kStretchImplicit` does (since 1.75).
    const ratio = (item.flags.replaced and (item.field == .none or flow.naturalRatio(item) != null)) or
        (!item.flags.replaced and flow.ratioOf(item) != null and (a == row or !percentHeight(item)));
    // `self-start` and `self-end` the item's own sides along that axis:
    // an orthogonal flow's along a column its block's, along a row its
    // lines' (since 1.70).
    const item_rtl = item.style.text.direction == .rtl;
    const lie = frame_mod.axisFrom(item.frame, g.box.frame, a);
    const self_turned = (lie.flipped != (a == column and g.rtl)) != (lie.axis == column and item_rtl);
    const p: Place = switch (al.kind) {
        .normal => if (ratio) .start else .stretch,
        .stretch => .stretch,
        .start, .flex_start, .flow_start => .start,
        .end, .flex_end, .flow_end => .end,
        .self_start => if (self_turned) .end else .start,
        .self_end => if (self_turned) .start else .end,
        .left => if (a == column and g.rtl) .end else .start,
        .right => if (a == column and !g.rtl) .end else .start,
        .center, .anchor_center => .center,
        .baseline => .baseline,
        .last_baseline => .last_baseline,
        else => .start,
    };
    return .{ .place = p, .safe = al.overflow == .safe };
}

/// Whether a box's height is a percentage, or a calculation that holds
/// one.
fn percentHeight(c: *const Box) bool {
    if (c.flags.anonymous) return false;
    const h = c.style.box.height;
    return h.kind == .length_percentage and h.value.kind != .length;
}

/// An item's alignment across: a box of an `aspect-ratio` whose height
/// is a percentage, `normal` there, stretched where its rows are not
/// fixed - its width, its height not known as the columns are sized -,
/// else at the start, its width its ratio's of its height (Blink's
/// `kStretchImplicit`; since 1.75).
fn normalAcross(g: *Grid, it: *Item) void {
    const c = it.box;
    if (it.align_x.place != .stretch or c.flags.replaced or !percentHeight(c) or flow.ratioOf(c) == null) return;
    var al = c.style.layout.justify_self;
    if (al.kind == .auto) al = g.st.layout.justify_items;
    if (al.kind != .normal and al.kind != .legacy) return;
    if (fixedRows(g, it) != null) it.align_x = .{ .place = .start, .safe = it.align_x.safe };
}

/// An item's border-box width in an area `area_w` wide, `area_h` high
/// where that is known: as its style says; else as wide as the area where
/// it stretches; else as its content asks within it (fit-content).
fn itemWidth(g: *Grid, it: *Item, area_w: i32, area_h: ?i32) Error!i32 {
    const l = g.l;
    const c = it.box;
    flow.resolveEdges(l, c, area_w);
    const bp = c.border[left] +| c.border[right] +| c.padding[left] +| c.padding[right];
    const bp_h = c.border[top] +| c.border[bottom] +| c.padding[top] +| c.padding[bottom];
    const room = @max(0, area_w -| c.margin[left] -| c.margin[right]);
    // A subgrid's columns are the grid's: it is as wide as they are.
    if (it.sub[column]) return room;
    // Text of its own: as wide as the area where it stretches, else as
    // its content asks within it.
    if (c.flags.anonymous) {
        if (it.align_x.place == .stretch) return room;
        const s = try flow.intrinsic(l, c);
        return @min(s.max, @max(s.min, room));
    }
    const st = c.style;
    const margins = st.edges.margin;
    const auto_margin = margins[left].kind == .auto or margins[right].kind == .auto;
    const stretch = it.align_x.place == .stretch and !auto_margin and st.box.width.kind == .auto;
    // Its heights' percentages of its area's height, where that is known
    // (its rows sized, or fixed).
    const measure = measureIn(g, it, area_h orelse fixedRows(g, it));
    var sizes: ?Sizes = null;
    if (needsAny(st.box.width, st.box.min_width, st.box.max_width)) sizes = try flow.intrinsicIn(l, c, measure.basis, measure.stretched);
    var w: ?i32 = null;
    if (c.flags.replaced) {
        if (stretch) {
            w = @max(0, room -| bp);
        } else if (st.box.width.kind == .auto and measure.stretched != null) {
            // Stretched down: the width its ratio makes of that height.
            const h = @max(0, measure.stretched.? -| bp_h);
            w = flow.throughRatio(g.l, c, h, true) orelse return flow.replacedSize(l, c, area_w, area_h, bp, bp_h)[0] +| bp;
        } else return flow.replacedSize(l, c, area_w, area_h, bp, bp_h)[0] +| bp;
    } else {
        w = flow.specified(l, c, st.box.width, area_w, bp, sizes, area_w);
    }
    if (w == null) {
        if (stretch) {
            w = @max(0, room -| bp);
        } else {
            const s = sizes orelse try flow.intrinsicIn(l, c, measure.basis, measure.stretched);
            w = @min(s.max, @max(s.min, room -| bp));
        }
    }
    var used = w.?;
    // A table's least and greatest widths hold its table box's border
    // box: its wrapper has no edges, its table box's taken where they
    // are of its content box (since 1.75).
    const held_bp = if (c.part == .wrapper and !frame_mod.crossing(l, c)) (try table.edgesOf(l, c, area_w))[0] else bp;
    const extra = held_bp -| bp;
    if (st.box.max_width.kind != .none) {
        if (flow.specified(l, c, st.box.max_width, area_w, held_bp, sizes, area_w)) |m| used = @min(used, m +| extra);
    }
    if (flow.specified(l, c, st.box.min_width, area_w, held_bp, sizes, area_w)) |m| used = @max(used, m +| extra);
    return used +| bp;
}

fn needsAny(a: css.Size, b: css.Size, c: css.Size) bool {
    return flow.needsSizes(a) or flow.needsSizes(b) or flow.needsSizes(c);
}

/// An item laid out: `border_width` wide, its percentages of an area
/// `area_w` wide and `area_h` high, as high as `content_height` where
/// that is given - a size its content takes percentages of where
/// `definite` - and as its content makes it where not. `measuring`: it
/// is laid out only to be measured, and the boxes positioned in it are
/// not kept.
fn layOutItem(g: *Grid, it: *Item, border_width: i32, area_w: i32, area_h: ?i32, content_height: ?i32, definite: bool, measuring: bool) Error!void {
    const c = it.box;
    const waiting_mark = g.l.waiting.len;
    _ = try flow.layoutBlock(g.l, c, .{
        .width = border_width,
        .exact = true,
        .percent_basis = area_w,
        .height = area_h,
        .rtl = c.style.text.direction == .rtl,
        .forced_height = content_height,
        .forced_indefinite = !definite,
        .item = true,
        // A subgrid's rows are the grid's: its heights' bounds not its.
        .unsized = it.sub[row] and content_height != null,
    });
    if (measuring) g.l.waiting.len = waiting_mark;
}

/// An item's area: from the content box's start side across - its left
/// for a grid that runs left to right -, and from its top down.
const Area = struct { x: i32, y: i32, width: i32, height: i32 };

fn areaOf(g: *const Grid, it: *const Item) Area {
    const cols = &g.axes[column];
    const rows = &g.axes[row];
    const x0 = cols.lineAt(it.start[column], true);
    const x1 = cols.lineAt(it.end(column), false);
    const y0 = rows.lineAt(it.start[row], true);
    const y1 = rows.lineAt(it.end(row), false);
    return .{ .x = x0, .y = y0, .width = @max(0, x1 -| x0), .height = @max(0, y1 -| y0) };
}

/// The items laid out in their areas and put in place, in a content box
/// `width` wide.
fn layOutItems(g: *Grid, width: i32) Error!void {
    const l = g.l;
    const box = g.box;
    const x0 = box.border[left] +| box.padding[left];
    const y0 = box.border[top] +| box.padding[top];
    for (g.subs.items()) |sub| {
        for (0..2) |a| {
            if (sub.shares(a)) try subSizes(g, sub, a);
        }
        for (0..2) |a| {
            if (sub.shares(a)) try subShims(g, sub, a);
        }
    }
    for (g.items.items(), 0..) |*it, index| {
        if (it.virtual != null) continue;
        const c = it.box;
        const area = areaOf(g, it);
        // A subgrid laid out in the tracks it spans here.
        const kept_frame = l.subgrid;
        defer l.subgrid = kept_frame;
        l.subgrid = if (g.subOf(index)) |sb| &sb.frame else null;
        subAlign(it);
        const w = try itemWidth(g, it, area.width, area.height);
        it.width = w;
        const kept = c.margin;
        var bp_h = c.border[top] +| c.border[bottom] +| c.padding[top] +| c.padding[bottom];
        // A table's are its table box's: its wrapper has none, and it is
        // as high as it is given less them (as a flex item is) - an
        // orthogonal one as wide along its lines as it is given.
        if (c.part == .wrapper and !frame_mod.crossing(l, c)) bp_h = (try table.edgesOf(l, c, w))[1];
        var forced: ?i32 = null;
        if (stretchesDown(it)) {
            // In rows sized without it (size containment), as high as
            // it is at least (its automatic least height).
            const room = @max(area.height, it.contained_min[row]);
            forced = @max(0, room -| c.margin[top] -| c.margin[bottom] -| bp_h);
        }
        try layOutItem(g, it, w, area.width, area.height, forced, true, false);
        c.margin = kept;
        if (byBaseline(it.align_y)) baselineOf(g, it, row);
        if (byBaseline(it.align_x)) baselineOf(g, it, column);
    }
    shimBaselines(g, row);
    shimBaselines(g, column);
    for (g.items.items()) |*it| {
        if (it.virtual != null) continue;
        const c = it.box;
        const area = areaOf(g, it);
        const st = c.style;
        const anonymous = c.flags.anonymous;
        const margins = st.edges.margin;
        // Across: `auto` margins take the room left, else its alignment.
        var ml = c.margin[left];
        var mr = c.margin[right];
        const outer_w = ml +| c.width +| mr;
        const free_x = area.width -| outer_w;
        var off_x: i32 = 0;
        const ml_auto = !anonymous and margins[left].kind == .auto;
        const mr_auto = !anonymous and margins[right].kind == .auto;
        if (ml_auto or mr_auto) {
            if (free_x > 0) {
                if (ml_auto and mr_auto) {
                    ml +|= @divTrunc(free_x, 2);
                    mr +|= free_x -| @divTrunc(free_x, 2);
                } else if (ml_auto) ml +|= free_x else mr +|= free_x;
            }
        } else off_x = offsetIn(it, column, free_x);
        // Down, the same, and the baselines shared.
        var mt = c.margin[top];
        var mb = c.margin[bottom];
        const free_y = area.height -| (mt +| c.height +| mb);
        var off_y: i32 = 0;
        const mt_auto = !anonymous and margins[top].kind == .auto;
        const mb_auto = !anonymous and margins[bottom].kind == .auto;
        if (mt_auto or mb_auto) {
            if (free_y > 0) {
                if (mt_auto and mb_auto) {
                    mt +|= @divTrunc(free_y, 2);
                    mb +|= free_y -| @divTrunc(free_y, 2);
                } else if (mt_auto) mt +|= free_y else mb +|= free_y;
            }
        } else off_y = offsetIn(it, row, free_y);
        c.margin = .{ mt, mr, mb, ml };
        // From the start side: the left, or the right for a grid that
        // runs right to left.
        const outer = ml +| c.width +| mr;
        const at_x = if (g.rtl) width -| (area.x +| off_x) -| outer else area.x +| off_x;
        c.x = x0 +| at_x +| ml;
        c.y = y0 +| area.y +| off_y +| mt;
        if (c.flags.positioned and st.layout.position == .relative) {
            const d = position.relative(l, c, area.width, area.height, g.rtl);
            c.x +|= d[0];
            c.y +|= d[1];
        }
    }
}

/// The rules in its gaps (`gaps.zig`, since 1.72): from its tracks shown
/// and its items' areas in them.
noinline fn decorateGaps(g: *Grid, width: i32) Error!void {
    const l = g.l;
    const box = g.box;
    box.gap_rules = &.{};
    if (!l.gaps or !gaps_mod.any(box.style)) return;
    const memory = l.memory;
    var shown: [2]List(gaps_mod.Track) = .{ .{}, .{} };
    defer for (&shown) |*s| s.deinit(memory);
    // Each track's place among those shown: a collapsed one's the next's.
    var index: [2]List(u32) = .{ .{}, .{} };
    defer for (&index) |*s| s.deinit(memory);
    for (0..2) |a| {
        for (g.axes[a].tracks.items()) |t| {
            try index[a].append(memory, @intCast(shown[a].len));
            if (t.collapsed) continue;
            try shown[a].append(memory, .{ .at = t.at, .size = t.base });
        }
        try index[a].append(memory, @intCast(shown[a].len));
    }
    var areas: List(gaps_mod.Area) = .{};
    defer areas.deinit(memory);
    var boxes: List(*Box) = .{};
    defer boxes.deinit(memory);
    for (g.items.items()) |it| {
        if (it.virtual != null) continue;
        try boxes.append(memory, it.box);
        const ends = [2][2]u32{
            .{ placeIn(index[column].items(), it.start[column]), placeIn(index[column].items(), it.end(column)) },
            .{ placeIn(index[row].items(), it.start[row]), placeIn(index[row].items(), it.end(row)) },
        };
        try areas.append(memory, .{ .c0 = ends[0][0], .c1 = ends[0][1], .r0 = ends[1][0], .r1 = ends[1][1] });
    }
    const x0 = box.border[left] +| box.padding[left];
    const y0 = box.border[top] +| box.padding[top];
    try gaps_mod.ofGrid(l, box, shown[column].items(), shown[row].items(), areas.items(), x0, y0, width, g.rtl);
    // In a multi-column container's flow: kept for its rules where a
    // break goes through it (`gaps.ofGridBroken`).
    if (box.gap_rules.len > 0) try gaps_mod.plan(l, box, shown[column].items(), shown[row].items(), areas.items(), boxes.items(), x0, y0, width, g.rtl);
}

fn placeIn(index: []const u32, line: i32) u32 {
    if (line <= 0) return 0;
    const i: usize = @intCast(line);
    return if (i < index.len) index[i] else index[index.len - 1];
}

/// Whether an item is as high as its area: it stretches, its height is
/// `auto` and its margins down are not.
fn stretchesDown(it: *const Item) bool {
    // A subgrid's rows are the grid's: it is as high as they are.
    if (it.sub[row]) return true;
    if (it.align_y.place != .stretch) return false;
    const c = it.box;
    if (c.flags.anonymous) return true;
    const st = c.style;
    if (st.box.height.kind != .auto) return false;
    return st.edges.margin[top].kind != .auto and st.edges.margin[bottom].kind != .auto;
}

/// Where an item's margin box goes in its area along `a`, `free` the
/// room it leaves, from the area's start side: by its alignment, or by
/// the baseline it shares - the room its group asks beyond its own
/// from the start for the major group, from the end for the minor.
fn offsetIn(it: *const Item, a: usize, free: i32) i32 {
    const al = if (a == row) it.align_y else it.align_x;
    if (!byBaseline(al)) return offsetOf(al, free);
    return if (it.major[a]) it.shim[a] else free -| it.shim[a];
}

/// Where an item's margin box goes in its area, `free` the room it
/// leaves, from the area's start side: `safe` at the start where it
/// overflows.
fn offsetOf(a: Alignment, free: i32) i32 {
    if (free < 0 and a.safe) return 0;
    return switch (a.place) {
        .start, .stretch, .baseline => 0,
        .end, .last_baseline => free,
        .center => @divTrunc(free, 2),
    };
}

/// The container's baselines (§10.8): its first row's items aligned by
/// their first baselines, else by their last, else the first of its
/// items in that row; its last row's aligned by their last, else by their
/// first, else the last there - one made up
/// of an item's border box where it has none (`box.madeUpBaseline`: its
/// middle in a column set on its middle line, since 1.38).
fn baselines(g: *Grid) void {
    const box = g.box;
    box.first_baseline = null;
    box.last_baseline = null;
    const items = g.items.items();
    if (items.len == 0) return;
    var first_row: i32 = std.math.maxInt(i32);
    var last_row: i32 = std.math.minInt(i32);
    for (items) |it| {
        if (it.virtual != null) continue;
        first_row = @min(first_row, it.start[row]);
        last_row = @max(last_row, it.end(row));
    }
    var first: ?*const Item = null;
    var first_aligned: ?*const Item = null;
    var first_other: ?*const Item = null;
    var last: ?*const Item = null;
    var last_aligned: ?*const Item = null;
    var last_other: ?*const Item = null;
    for (items) |*it| {
        if (it.virtual != null) continue;
        // One aligned by its last baseline is aligned in the row it ends
        // in, by its first in the row it begins in.
        if (it.align_y.place == .last_baseline and it.end(row) == first_row +| 1 and first_other == null) first_other = it;
        if (it.align_y.place == .baseline and it.start[row] == last_row -| 1 and last_other == null) last_other = it;
        if (it.start[row] == first_row) {
            if (it.align_y.place == .baseline and first_aligned == null) first_aligned = it;
            if (first == null or it.start[column] < first.?.start[column]) first = it;
        }
        if (it.end(row) == last_row) {
            if (it.align_y.place == .last_baseline and last_aligned == null) last_aligned = it;
            if (last == null or it.start[column] >= last.?.start[column]) last = it;
        }
    }
    // Items aligned by their other baselines in the first or the last
    // row before the first or the last item there: Chrome 159 gives a
    // grid whose last row's items align by their first baselines its last
    // baseline from theirs (flex-align-baseline-grid-001; since 1.73).
    if (first_aligned == null) first_aligned = first_other;
    if (last_aligned == null) last_aligned = last_other;
    if (first_aligned orelse first) |it| {
        const c = it.box;
        box.first_baseline = c.y +| (c.first_baseline orelse box_mod.madeUpBaseline(box, c));
    }
    if (last_aligned orelse last) |it| {
        const c = it.box;
        box.last_baseline = c.y +| (c.last_baseline orelse box_mod.madeUpBaseline(box, c));
    }
}

// --- positioned absolutely ----------------------------------------------------------------

/// The boxes positioned absolutely in the container put aside for their
/// containing blocks: in their grid areas where the container is that,
/// else at their static position in its content box (§9.2). Those put
/// aside further down whose containing block it is take their grid areas
/// as it.
fn waitAbsolute(g: *Grid, mark: usize, width: i32, height: i32) Error!void {
    const l = g.l;
    const box = g.box;
    for (l.waiting.items()[mark..]) |*w| {
        if (w.cb == box) w.grid_frame = frameOf(g, w.box);
    }
    const x0 = box.border[left] +| box.padding[left];
    const y0 = box.border[top] +| box.padding[top];
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (!c.out.absolutely()) continue;
        try position.wait(l, c, box, x0, y0);
        const w = &l.waiting.items()[l.waiting.len -| 1];
        var across = shareOf(alignOf(g, c, column).place);
        const down = shareOf(alignOf(g, c, row).place);
        if (g.rtl) across = flip(across);
        // Safe as its own `justify-self` and `align-self` say - not the
        // container's `justify-items` and `align-items` (as Chrome 158
        // has it).
        const safe_across: ?Share = if (c.style.layout.justify_self.overflow == .safe) (if (g.rtl) Share.end else Share.start) else null;
        const safe_down: ?Share = if (c.style.layout.align_self.overflow == .safe) Share.start else null;
        w.area = .{ .width = width, .height = height, .across = across, .down = down, .safe_across = safe_across, .safe_down = safe_down };
        if (w.cb == box) {
            w.grid_frame = frameOf(g, c);
            w.in_frame = true;
        }
    }
}

fn shareOf(p: Place) Share {
    return switch (p) {
        .end, .last_baseline => .end,
        .center => .center,
        else => .start,
    };
}

fn flip(s: Share) Share {
    return switch (s) {
        .start => .end,
        .center => .center,
        .end => .start,
    };
}

/// The grid area a box positioned absolutely in the container has for
/// its containing block (§9.1): its lines as an item's, those outside the
/// implicit grid and `auto` the container's padding edges - from the top
/// left of the container's border box.
fn frameOf(g: *const Grid, c: *const Box) position.GridFrame {
    const gs = c.style.grid;
    const box = g.box;
    var edges: [2][2]?i32 = .{ .{ null, null }, .{ null, null } };
    const ends = [2][2]css.GridLine{ .{ gs.column_start, gs.column_end }, .{ gs.row_start, gs.row_end } };
    for (0..2) |a| {
        const ax = &g.axes[a];
        var s = ends[a][0];
        var e = ends[a][1];
        // A span against `auto` is `auto` too.
        if (s.kind == .span and e.kind != .line) s = .{};
        if (e.kind == .span and s.kind != .line) e = .{};
        var from: ?i32 = null;
        var to: ?i32 = null;
        if (s.kind == .line or e.kind == .line) {
            const r = resolveSpan(ax, s, e);
            if (s.kind != .auto) from = r.start;
            if (e.kind != .auto) to = r.start +| r.span;
        }
        const count = ax.count();
        if (from) |f| {
            const i = f -| ax.first;
            edges[a][0] = if (i < 0 or i > count) null else ax.lineAt(i, true);
        }
        if (to) |t| {
            const i = t -| ax.first;
            edges[a][1] = if (i < 0 or i > count) null else ax.lineAt(i, false);
        }
    }
    const x0 = box.border[left] +| box.padding[left];
    const y0 = box.border[top] +| box.padding[top];
    var frame = position.GridFrame{};
    if (edges[row][0]) |v| frame.top = y0 +| v;
    if (edges[row][1]) |v| frame.bottom = y0 +| v;
    if (g.rtl) {
        const w = box.width -| box.border[left] -| box.border[right] -| box.padding[left] -| box.padding[right];
        if (edges[column][0]) |v| frame.right = x0 +| w -| v;
        if (edges[column][1]) |v| frame.left = x0 +| w -| v;
    } else {
        if (edges[column][0]) |v| frame.left = x0 +| v;
        if (edges[column][1]) |v| frame.right = x0 +| v;
    }
    return frame;
}
