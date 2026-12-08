// SPDX-License-Identifier: MIT
//! Blocks laid out in vertical writing modes (CSS Writing Modes 3, row
//! 17's part C1), by turning the frame they are laid out in.
//!
//! **The frame turned.** A box whose writing mode is vertical is laid
//! out by the code that lays out horizontal ones, in a frame of its own
//! (`box.Frame`): x along its lines, from their line-left end - the top
//! in `vertical-rl`, `sideways-rl` and `vertical-lr`, the bottom in
//! `sideways-lr` -, y along its blocks, from its block-start side - the
//! right in `vertical-rl` and `sideways-rl`, the left in the other two.
//! While it is laid out it has its style seen in that frame (`Styles`):
//! a copy that shares every group with its own but those whose values
//! are physical - its width and height swapped, with their least and
//! greatest, `overflow-x` and `-y`, `aspect-ratio` and
//! `contain-intrinsic-*`; its margins, paddings, borders and insets
//! turned, line-left becoming left, line-right right, block-start top
//! and block-end bottom; `border-spacing`'s two lengths swapped. What is
//! line-relative or logical already needs nothing: `float`, `clear`,
//! `text-align`'s left and right, `caption-side`, the axes of flex, grid
//! and columns, `direction` (inline-start at the bottom is the turned
//! frame's right). A picture's natural size is turned as it is looked
//! at (`flow.naturalOf`). The copies are kept per style and frame, as
//! the faces are, till the page is styled again. Painting, hit testing
//! and scrolling see the box's own style. A multi-column container is
//! one column for now: its columns' pieces would be cut across, which
//! painting and hit testing do not do yet.
//!
//! **The put-back.** What the layout leaves stays in the frame it was
//! laid out in while the page is laid out - a box given again from its
//! `Laid` is as it was, and a box's size may still change after its own
//! layout (a cell as high as its row, an item stretched) -, and is put
//! onto the physical frame once the root is placed (`settle`): each
//! box's place, size and edges, its lines and their pieces, its scroll
//! state - a `vertical-rl` scroller's origin at its right -, a table's
//! grid. Then every box has its own style again.
//!
//! **Which frame.** The root's writing mode is the principal one:
//! `<body>`'s where the root holds one, else its own (CSS Writing Modes
//! 3's 8); the initial containing block is laid out in it. A box whose
//! writing mode is vertical the other way round - `vertical-lr` in
//! `vertical-rl` - is a formatting context of its own, its content in a
//! frame of its own (`layoutFramed`). One whose writing mode crosses the
//! frame it is in - an orthogonal flow - is laid out in that frame for
//! now: orthogonal flows are part C3's. So is a box positioned in a
//! block of another frame. A page whose principal writing mode is
//! `horizontal-tb` runs none of this.
//!
//! **A page that starts at its right** - `vertical-rl`, or read right to
//! left - is moved right by as far as what it draws reaches left of the
//! viewport (`lead`): its coordinates begin at the leftmost thing it
//! draws, and the page shows its right end first (`PageSize`,
//! `NodeScroll`, since html.library 1.24).

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const position = @import("position.zig");

const Memory = memory_mod.Memory;
const PointerMap = memory_mod.PointerMap;
const List = memory_mod.List;
const Box = box_mod.Box;
const Frame = box_mod.Frame;
const Layout = flow.Layout;
const Error = memory_mod.PageError;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

// --- sides and places --------------------------------------------------

/// The physical side each side of frame `f` is: its top (block-start),
/// right (line-right), bottom (block-end) and left (line-left).
fn sidesOf(f: Frame) [4]usize {
    return switch (f) {
        .horizontal => .{ top, right, bottom, left },
        .rl => .{ right, bottom, left, top },
        .lr => .{ left, bottom, right, top },
        .lr_up => .{ left, top, right, bottom },
    };
}

/// Four values of the physical sides seen in frame `f`.
pub fn turned(comptime T: type, v: [4]T, f: Frame) [4]T {
    const s = sidesOf(f);
    return .{ v[s[0]], v[s[1]], v[s[2]], v[s[3]] };
}

/// Four values of frame `f`'s sides put onto the physical ones.
pub fn physical(comptime T: type, v: [4]T, f: Frame) [4]T {
    const s = sidesOf(f);
    var out: [4]T = undefined;
    for (0..4) |i| out[s[i]] = v[i];
    return out;
}

pub const Rect = struct { x: i32, y: i32, width: i32, height: i32 };

/// A rectangle of frame `f`, in a box that is `width` by `height`
/// physically, put onto the physical frame.
pub fn back(f: Frame, r: Rect, width: i32, height: i32) Rect {
    return switch (f) {
        .horizontal => r,
        .rl => .{ .x = width - r.y - r.height, .y = r.x, .width = r.height, .height = r.width },
        .lr => .{ .x = r.y, .y = r.x, .width = r.height, .height = r.width },
        .lr_up => .{ .x = r.y, .y = height - r.x - r.width, .width = r.height, .height = r.width },
    };
}

/// Whether two vertical frames run their blocks opposite ways.
fn opposite(a: Frame, b: Frame) bool {
    return (a == .rl) != (b == .rl);
}

// --- styles seen in a frame --------------------------------------------

/// A style seen in a vertical frame, and the groups it does not share
/// with its own.
const Turned = struct {
    style: css.Style,
    own: *const css.Style,
    box: css.Box,
    edges: css.Edges,
    position: css.Position,
    containment: css.Containment,
    layout: css.Layout,
    columns: css.Columns,

    fn fill(t: *Turned, own: *const css.Style, f: Frame) void {
        t.own = own;
        t.style = own.*;
        t.box = own.box.*;
        const b = &t.box;
        std.mem.swap(css.Size, &b.width, &b.height);
        std.mem.swap(css.Size, &b.min_width, &b.min_height);
        std.mem.swap(css.Size, &b.max_width, &b.max_height);
        std.mem.swap(css.Overflow, &b.overflow_x, &b.overflow_y);
        std.mem.swap(f32, &b.aspect_ratio.width, &b.aspect_ratio.height);
        t.style.box = &t.box;
        t.edges = own.edges.*;
        const e = &t.edges;
        e.margin = turned(css.Size, e.margin, f);
        e.padding = turned(css.LengthPercentage, e.padding, f);
        e.border_width = turned(f32, e.border_width, f);
        e.border_style = turned(css.BorderStyle, e.border_style, f);
        e.border_color = turned(css.Colour, e.border_color, f);
        t.style.edges = &t.edges;
        t.position = own.position.*;
        t.position.inset = turned(css.Size, t.position.inset, f);
        t.style.position = &t.position;
        const c = own.containment;
        if (!std.meta.eql(c.intrinsic_width, c.intrinsic_height)) {
            t.containment = c.*;
            std.mem.swap(css.IntrinsicSize, &t.containment.intrinsic_width, &t.containment.intrinsic_height);
            t.style.containment = &t.containment;
        }
        const lay = own.layout;
        if (lay.border_spacing[0] != lay.border_spacing[1]) {
            t.layout = lay.*;
            std.mem.swap(f32, &t.layout.border_spacing[0], &t.layout.border_spacing[1]);
            t.style.layout = &t.layout;
        }
        // A multi-column container one column: its columns would be cut
        // across, which what draws them does not do yet.
        const co = own.columns;
        if (!co.width_auto or co.count > 1) {
            t.columns = co.*;
            t.columns.width_auto = true;
            t.columns.count = 1;
            t.style.columns = &t.columns;
        }
    }
};

/// The styles seen in vertical frames: made as a page is laid out, kept
/// till it is styled again (`Layout.deinit`).
pub const Styles = struct {
    /// Each style's turned one, by its own, for each vertical frame.
    of: [3]PointerMap(*const css.Style) = .{ .{}, .{}, .{} },
    /// Each turned style's own.
    own: PointerMap(*const css.Style) = .{},
    made: List(*Turned) = .{},

    pub fn deinit(s: *Styles, memory: Memory) void {
        for (s.made.items()) |t| memory.destroy(Turned, t);
        s.made.deinit(memory);
        for (&s.of) |*m| m.deinit(memory);
        s.own.deinit(memory);
        s.* = .{};
    }

    /// A style's own: itself where it is not a turned one.
    pub fn ownOf(s: *const Styles, st: *const css.Style) *const css.Style {
        return if (s.own.get(st)) |o| o.* else st;
    }

    /// A style - its own - seen in frame `f`.
    pub fn turn(s: *Styles, memory: Memory, st: *const css.Style, f: Frame) Error!*const css.Style {
        const own = s.ownOf(st);
        if (f == .horizontal) return own;
        const map = &s.of[@intFromEnum(f) - 1];
        if (map.get(own)) |t| return t.*;
        const t = memory.create(Turned) orelse return error.OutOfMemory;
        s.made.append(memory, t) catch |e| {
            memory.destroy(Turned, t);
            return e;
        };
        t.fill(own, f);
        // Known as turned before it is handed out, that it is always
        // given back.
        try s.own.put(memory, &t.style, own);
        try map.put(memory, own, &t.style);
        return &t.style;
    }
};

// --- frames given --------------------------------------------------------

/// The frame of the page's principal writing mode: that of `<body>`,
/// where the root holds it, else the root's own (CSS Writing Modes 3's
/// 8) - the root's where it or the body is contained, as Blink has it
/// (CSS Contain 2).
pub fn principalOf(root: *const Box) Frame {
    const own = Frame.of(root.style.text.writing_mode);
    if (contained(root)) return own;
    var at = root.first;
    while (at) |c| : (at = c.next) {
        const n = c.node orelse continue;
        if (c.flags.anonymous or c.pseudo != .none) continue;
        if (!tree.isHtml(n, .body) or n.parent != root.node) continue;
        if (contained(c)) return own;
        return Frame.of(c.style.text.writing_mode);
    }
    return own;
}

fn contained(b: *const Box) bool {
    return box_mod.containOf(b) != 0;
}

/// The frame a box lays its content out in, laid out itself in `outer`:
/// that of its writing mode, which only an element's box of its own
/// has - not an anonymous box, an inline one, a row or a column - and
/// where that does not cross `outer` (an orthogonal flow is part C3's).
fn frameFor(b: *const Box, outer: Frame) Frame {
    if (b.flags.anonymous or b.kind == .@"inline" or b.kind == .text or b.kind == .line_break) return outer;
    switch (b.part) {
        .row_group, .row, .column_group, .column => return outer,
        else => {},
    }
    const own = Frame.of(b.style.text.writing_mode);
    if (own.vertical() != outer.vertical()) return outer;
    return own;
}

/// `b` and the boxes in it given their frames - `b` laid out in `outer`
/// - and the styles they are laid out with, seen in the frame they are
/// laid out in; a frame root's in its own frame made ready.
pub fn enter(l: *Layout, b: *Box, outer: Frame) Error!void {
    b.frame = frameFor(b, outer);
    if (b.frame != outer) {
        // A writing mode of its own: a formatting context of its own
        // (CSS Writing Modes 3's 3.2).
        b.flags.flow_root = true;
        _ = try l.frames.turn(l.memory, b.style, b.frame);
    }
    b.style = try l.frames.turn(l.memory, b.style, outer);
    if (b.line) |st| b.line = try l.frames.turn(l.memory, st, b.frame);
    if (b.marker) |m| try enter(l, m, b.frame);
    var at = b.first;
    while (at) |c| : (at = c.next) try enter(l, c, b.frame);
}

/// Every box in `b`'s tree with its own style again, and the items of
/// its lines.
pub fn restore(l: *Layout, b: *Box) void {
    restoreOwn(l, b);
    if (b.marker) |m| restore(l, m);
    var at = b.first;
    while (at) |c| : (at = c.next) restore(l, c);
}

fn restoreOwn(l: *Layout, b: *Box) void {
    const s = &l.frames;
    b.style = s.ownOf(b.style);
    if (b.line) |st| b.line = s.ownOf(st);
    if (b.lines) |ls| {
        for (ls.items) |*item| item.style = s.ownOf(item.style);
    }
}

/// A box whose frame is not the one its parent lays it out in, `outer`,
/// laid out in `cb`: its content in its own frame, its own edges put
/// into `outer` then. A formatting context of its own (`enter`).
pub fn layoutFramed(l: *Layout, b: *Box, cb: flow.Containing, outer: Frame) Error!flow.Outcome {
    const seen = b.style;
    b.style = try l.frames.turn(l.memory, seen, b.frame);
    defer b.style = seen;
    _ = try flow.layoutFresh(l, b, cb);
    b.margin = turned(i32, physical(i32, b.margin, b.frame), outer);
    b.border = turned(i32, physical(i32, b.border, b.frame), outer);
    b.padding = turned(i32, physical(i32, b.padding, b.frame), outer);
    b.cell.border = turned(i32, physical(i32, b.cell.border, b.frame), outer);
    // Its baselines from the side its parent's blocks start at.
    if (opposite(b.frame, outer)) {
        if (b.first_baseline) |*v| v.* = b.height - v.*;
        if (b.last_baseline) |*v| v.* = b.height - v.*;
    }
    var out = flow.Outcome{};
    out.top.add(b.margin[top]);
    out.bottom.add(b.margin[bottom]);
    return out;
}

// --- the put-back --------------------------------------------------------

/// The root laid out in frame `f`, in an initial containing block
/// `width` by `height` physically, put onto the physical frame with all
/// it holds, every style its own again.
pub fn settleRoot(l: *Layout, root: *Box, f: Frame, width: i32, height: i32) Error!void {
    ownBack(root, f, width, height);
    try settle(l, root);
}

/// What the layout left in `b`'s tree put onto the physical frame -
/// `b`'s own place, size and edges there already -, and every style in
/// it its own again.
fn settle(l: *Layout, b: *Box) Error!void {
    const f = b.frame;
    if (f.vertical()) {
        if (b.lines) |ls| linesBack(b, ls, f);
        if (b.grid) |g| try gridBack(l, b, g, f);
        // Its one column shown where it is laid out.
        b.multicol = null;
    }
    try settleIn(l, b, b, f);
    if (b.marker) |m| {
        if (f.vertical()) {
            ownBack(m, f, b.width, b.height);
            if (m.first) |run| {
                if (run.picture != null) ownBack(run, f, m.width, m.height);
            }
        }
        restore(l, m);
    }
    if (f.vertical()) {
        if (b.scroll) |s| scrollBack(b, s, f);
    }
    restoreOwn(l, b);
}

/// The boxes whose places are kept in `container`'s border box, laid
/// out in its frame `f`: `parent`'s children, and those of the inline
/// boxes among them.
fn settleIn(l: *Layout, container: *Box, parent: *Box, f: Frame) Error!void {
    var at = parent.first;
    while (at) |c| : (at = c.next) {
        switch (c.kind) {
            .@"inline" => {
                restoreOwn(l, c);
                try settleIn(l, container, c, f);
            },
            .text, .line_break => restore(l, c),
            .block, .inline_block => {
                if (f.vertical()) ownBack(c, f, container.width, container.height);
                try settle(l, c);
            },
        }
    }
}

/// A box's own place, size and edges, of frame `f` in a box `width` by
/// `height`, put onto the physical frame.
fn ownBack(b: *Box, f: Frame, width: i32, height: i32) void {
    const r = back(f, .{ .x = b.x, .y = b.y, .width = b.width, .height = b.height }, width, height);
    b.x = r.x;
    b.y = r.y;
    b.width = r.width;
    b.height = r.height;
    b.margin = physical(i32, b.margin, f);
    b.border = physical(i32, b.border, f);
    b.padding = physical(i32, b.padding, f);
    b.cell.border = physical(i32, b.cell.border, f);
}

/// A block's lines put onto the physical frame: each line box down the
/// whole content box, across where it is; each piece where it is, from
/// the content box's top left - a text's at the top left of its place
/// down the line, its baseline its ascent below that (its glyphs are
/// set down a column by part C2).
fn linesBack(b: *const Box, ls: *box_mod.Lines, f: Frame) void {
    const w = b.contentWidth();
    const h = b.contentHeight();
    for (ls.lines) |*ln| {
        const t = ln.top;
        for (ls.fragments[ln.first..][0..ln.count]) |*g| {
            switch (g.kind) {
                .text => {
                    const m: seam.Metrics = if (ls.items[g.item].face) |face| face.metrics else .{ .ascent = 0, .descent = 0 };
                    const r = back(f, .{ .x = g.x, .y = t + g.y - m.ascent, .width = g.width, .height = m.ascent + m.descent }, w, h);
                    g.x = r.x;
                    g.y = r.y + m.ascent;
                },
                .box, .atomic => {
                    const r = back(f, .{ .x = g.x, .y = t + g.y, .width = g.width, .height = g.height }, w, h);
                    g.x = r.x;
                    g.y = r.y;
                    g.width = r.width;
                    g.height = r.height;
                },
                .out => {
                    const r = back(f, .{ .x = g.x, .y = t + g.y, .width = 0, .height = 0 }, w, h);
                    g.x = r.x;
                    g.y = r.y;
                },
            }
        }
        const across = back(f, .{ .x = 0, .y = t, .width = h, .height = ln.height }, w, h);
        ln.x = across.x;
        ln.width = across.width;
        ln.top = 0;
        ln.height = h;
    }
}

/// A scroll container's state put onto the physical frame: what it
/// scrolls along turned, its bars with it - the one along its blocks at
/// its block-end side -, and a `vertical-rl` one's origin at its right:
/// what it holds moved right by as far as it reaches past its scrollport
/// at the left, and scrolled that far, so that it may be scrolled back
/// to see that.
fn scrollBack(b: *Box, s: *box_mod.Scroll, f: Frame) void {
    const t = s.*;
    s.width = t.height;
    s.height = t.width;
    s.bar_v = t.bar_h;
    s.bar_h = t.bar_v;
    s.bar_left = f == .rl;
    s.along_x = t.along_y;
    s.along_y = t.along_x;
    s.x = 0;
    s.y = 0;
    if (f != .rl) return;
    const port = b.scrollport();
    const lead_by = s.width - port[2];
    if (lead_by <= 0) return;
    moveContent(b, b, lead_by);
    s.x = lead_by;
}

/// What `container` holds and scrolls moved right by `dx`: its lines'
/// pieces, the boxes kept in its border box but those positioned in a
/// block outside it, which do not scroll with it.
fn moveContent(container: *Box, parent: *Box, dx: i32) void {
    if (parent == container) {
        if (container.lines) |ls| {
            for (ls.lines) |*ln| ln.x += dx;
            for (ls.fragments) |*g| g.x += dx;
        }
    }
    var at = parent.first;
    while (at) |c| : (at = c.next) {
        switch (c.kind) {
            .@"inline" => moveContent(container, c, dx),
            .text, .line_break => {},
            .block, .inline_block => {
                if (c.out.absolutely() and !holdsWithin(container, c)) continue;
                c.x += dx;
            },
        }
    }
}

/// Whether a box positioned absolutely has its containing block in
/// `container` or is it.
fn holdsWithin(container: *const Box, c: *const Box) bool {
    var at = position.containingBlockOf(c);
    while (at) |a| : (at = a.parent) {
        if (a == container) return true;
    }
    return false;
}

/// A table box's grid put onto the physical frame: its columns rows and
/// its rows columns - the first at the right in `vertical-rl` -, its
/// collapsed borders with them. Its column boxes are not a physical
/// column's, and none is kept.
fn gridBack(l: *Layout, b: *const Box, g: *box_mod.Grid, f: Frame) Error!void {
    const tc = g.columns;
    const tr = g.rows;
    const flip_x = f == .rl;
    const flip_y = f == .lr_up;
    const pool = l.pool;
    const column_x = pool.alloc(i32, tr) orelse return error.OutOfMemory;
    const column_width = pool.alloc(i32, tr) orelse return error.OutOfMemory;
    const row_y = pool.alloc(i32, tc) orelse return error.OutOfMemory;
    const row_height = pool.alloc(i32, tc) orelse return error.OutOfMemory;
    const none = pool.alloc(?*Box, tr) orelse return error.OutOfMemory;
    @memset(none, null);
    // Physical column `j` is the turned row `r`, row `i` the turned
    // column `c`.
    for (0..tr) |r| {
        const j = if (flip_x) tr - 1 - r else r;
        const rect = back(f, .{ .x = 0, .y = g.row_y[r], .width = 0, .height = g.row_height[r] }, b.width, b.height);
        column_x[j] = rect.x;
        column_width[j] = rect.width;
    }
    for (0..tc) |c| {
        const i = if (flip_y) tc - 1 - c else c;
        const rect = back(f, .{ .x = g.column_x[c], .y = 0, .width = g.column_width[c], .height = 0 }, b.width, b.height);
        row_y[i] = rect.y;
        row_height[i] = rect.height;
    }
    var across: []box_mod.Border = &.{};
    var down: []box_mod.Border = &.{};
    if (g.collapsed and tc > 0 and tr > 0) {
        // Turned, `across` has `tr + 1` lines of `tc`, `down` `tr` rows of
        // `tc + 1`; physically the other way round.
        across = pool.alloc(box_mod.Border, (tc + 1) * tr) orelse return error.OutOfMemory;
        down = pool.alloc(box_mod.Border, tc * (tr + 1)) orelse return error.OutOfMemory;
        for (0..tr + 1) |r| {
            const c_line = if (flip_x) tr - r else r;
            for (0..tc) |c| {
                const i = if (flip_y) tc - 1 - c else c;
                down[i * (tr + 1) + c_line] = g.across[r * tc + c];
            }
        }
        for (0..tr) |r| {
            const j = if (flip_x) tr - 1 - r else r;
            for (0..tc + 1) |c| {
                const r_line = if (flip_y) tc - c else c;
                across[r_line * tr + j] = g.down[r * (tc + 1) + c];
            }
        }
    }
    g.columns = tr;
    g.rows = tc;
    g.column_x = column_x;
    g.column_width = column_width;
    g.row_y = row_y;
    g.row_height = row_height;
    g.column_box = none;
    g.column_group = none;
    if (g.collapsed) {
        g.across = across;
        g.down = down;
    }
}

// --- a page that starts at its right -------------------------------------

/// A page whose start is at its right - its principal frame `f` is
/// `vertical-rl`, or it is horizontal and its root reads right to left -
/// moved right by as far as what it draws reaches left of the viewport,
/// in whole pixels (`Layout.lead`): what is fixed to the viewport kept
/// where it is.
pub fn lead(l: *Layout, root: *Box, f: Frame) void {
    const leftwards = f == .rl or (f == .horizontal and root.style.text.direction == .rtl);
    if (!leftwards) return;
    // The root's margin box too, as the page reaches as far right as
    // the root's right margin.
    const least = flow.leftmostOf(root, root.x, root.x - root.margin[left]);
    if (least >= 0) return;
    const by = @divFloor(-least + seam.unit - 1, seam.unit) * seam.unit;
    l.lead = by;
    root.x += by;
    unfix(root, by);
}

/// The boxes fixed to the viewport in `b` moved back left by `dx`: as
/// they were in it.
fn unfix(b: *Box, dx: i32) void {
    var at = b.first;
    while (at) |c| : (at = c.next) {
        if (c.out == .fixed and position.containingBlockOf(c) == null) {
            c.x -= dx;
            continue;
        }
        unfix(c, dx);
    }
}
