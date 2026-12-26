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
//! and block-end bottom. What is
//! line-relative or logical already needs nothing: `border-spacing`
//! (since 1.75), `float`, `clear`,
//! `text-align`'s left and right, `caption-side`, the axes of flex, grid
//! and columns, `direction` (inline-start at the bottom is the turned
//! frame's right). A picture's natural size is turned as it is looked
//! at (`flow.naturalOf`). The copies are kept per style and frame, as
//! the faces are, till the page is styled again. Painting, hit testing
//! and scrolling see the box's own style. A multi-column container's
//! columns are laid out as across, its flow then running across the page
//! and its columns down it - from the right in `vertical-rl` (since
//! 1.38; one column before).
//!
//! **The put-back.** What the layout leaves stays in the frame it was
//! laid out in while the page is laid out - a box given again from its
//! `Laid` is as it was, and a box's size may still change after its own
//! layout (a cell as high as its row, an item stretched) -, and is put
//! onto the physical frame once the root is placed (`settle`): each
//! box's place, size and edges, its lines and their pieces, its scroll
//! state - a `vertical-rl` scroller's origin at its right -, a table's
//! grid, a multi-column container's pieces and rules. Then every box has
//! its own style again.
//!
//! **Which frame.** The root's writing mode is the principal one:
//! `<body>`'s where the root holds one, else its own (CSS Writing Modes
//! 3's 8); the initial containing block is laid out in it. A box whose
//! writing mode is vertical the other way round - `vertical-lr` in
//! `vertical-rl` - is a formatting context of its own, its content in a
//! frame of its own (`layoutFramed`). So is one whose writing mode
//! crosses the frame it is in - an orthogonal flow (CSS Writing Modes
//! 3's 7.3): laid out in its own frame as wide as the block it is in is
//! high where that is known, else as the initial containing block is
//! along its lines, as wide as its content asks within that; its width
//! and height then swapped into its parent's frame, where it has no
//! baseline but what aligns it makes of its edges. What it adds to its
//! parent's widths is its height so laid out (`crossingSizes`). A
//! picture and a form control drawn whole - a checkbox, a range, a
//! meter - stay in their parent's frame, their natural sizes along
//! their own lines and across them (`flow.naturalOf`); a field with
//! content of its own - a line of text, a text field of lines, a
//! button, a select - has a frame as any element does (since 1.32). A
//! page whose boxes are all `horizontal-tb` runs none of this: one that
//! is not is met as the page is laid out, which is then laid out again
//! with its boxes in their frames (`note`, `Page.layOutRoot`).
//!
//! **Positioned across frames.** A box positioned absolutely whose
//! containing block lays its content out in another frame than a box
//! between them does (`Flags.placed_across`) is laid out in its
//! containing block's frame - its insets and its size seen there, its
//! own content in its own frame -, its static position put into that
//! frame from the block it was met in, the sides it is put at turned
//! with it (`toAnchor`, `axisFrom`). Its place is kept from its
//! containing block's border box till the page is put back
//! (`placeBack`).
//!
//! **A page that starts at its right** - `vertical-rl`, or read right to
//! left - is moved right by as far as what it draws reaches left of the
//! viewport (`lead`): its coordinates begin at the leftmost thing it
//! draws, and the page shows its right end first (`PageSize`,
//! `NodeScroll`, since html.library 1.25).

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const position = @import("position.zig");
const line = @import("line.zig");
const table = @import("table.zig");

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
pub fn sidesOf(f: Frame) [4]usize {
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
/// physically, put onto the physical frame. Saturating, as the
/// layout's sizes are.
pub fn back(f: Frame, r: Rect, width: i32, height: i32) Rect {
    return switch (f) {
        .horizontal => r,
        .rl => .{ .x = width -| r.y -| r.height, .y = r.x, .width = r.height, .height = r.width },
        .lr => .{ .x = r.y, .y = r.x, .width = r.height, .height = r.width },
        .lr_up => .{ .x = r.y, .y = height -| r.x -| r.width, .width = r.height, .height = r.width },
    };
}

/// A physical rectangle in a box physically `width` by `height` put
/// into frame `f` (`back` undone).
pub fn into(f: Frame, r: Rect, width: i32, height: i32) Rect {
    return switch (f) {
        .horizontal => r,
        .rl => .{ .x = r.y, .y = width -| r.x -| r.width, .width = r.height, .height = r.width },
        .lr => .{ .x = r.y, .y = r.x, .width = r.height, .height = r.width },
        .lr_up => .{ .x = height -| r.y -| r.height, .y = r.x, .width = r.height, .height = r.width },
    };
}

/// How an axis of a frame lies on the physical ones: across (0) or down
/// (1), and whether it runs the other way.
const Lie = struct { physical: usize, back: bool };

fn liesOf(f: Frame) [2]Lie {
    return switch (f) {
        .horizontal => .{ .{ .physical = 0, .back = false }, .{ .physical = 1, .back = false } },
        .rl => .{ .{ .physical = 1, .back = false }, .{ .physical = 0, .back = true } },
        .lr => .{ .{ .physical = 1, .back = false }, .{ .physical = 0, .back = false } },
        .lr_up => .{ .{ .physical = 1, .back = true }, .{ .physical = 0, .back = false } },
    };
}

/// Which axis of frame `from` - x (0) or y (1) - lies along axis `a` of
/// frame `to`, and whether it runs the other way there.
pub fn axisFrom(from: Frame, to: Frame, a: usize) struct { axis: usize, flipped: bool } {
    const t = liesOf(to)[a];
    const f = liesOf(from);
    const i: usize = if (f[0].physical == t.physical) 0 else 1;
    return .{ .axis = i, .flipped = f[i].back != t.back };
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
    text: css.Text,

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
        e.border_three_d = turned(u32, e.border_three_d, f);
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
        // `border-spacing` not turned: its first length across the
        // table's columns, its second between its rows, as Chrome 159
        // reads it in any writing mode (css-writing-modes'
        // border-spacing-vrl-002; since html.library 1.75).
        // Upright in a column, read from left to right whatever its
        // `direction` (CSS Writing Modes 3's 5.1, since 1.29).
        const tx = own.text;
        if (tx.direction == .rtl and tx.text_orientation == .upright and (tx.writing_mode == .vertical_rl or tx.writing_mode == .vertical_lr)) {
            t.text = tx.*;
            t.text.direction = .ltr;
            t.style.text = &t.text;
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

/// A box met as a page not known to hold a vertical one is laid out:
/// where it may have a frame of its own and its writing mode is
/// vertical, the page is to be laid out again with its boxes in their
/// frames (`Layout.vertical`). Its style is read as it is laid out.
pub inline fn note(l: *Layout, b: *const Box) void {
    if (b.style.text.writing_mode != .horizontal_tb and !l.vertical and mayTurn(b)) l.met_vertical = true;
}

/// The frame a box lays its content out in, laid out itself in `outer`:
/// that of its writing mode, which only an element's box of its own
/// has - not an anonymous box, an inline one, a row or a column, nor a
/// picture or a form control drawn whole, whose sizes are physical ones
/// (`mayTurn`). The root is not an orthogonal flow: where its writing
/// mode crosses the principal one, it lays its content out in that, as
/// Blink has it (CSS Writing Modes 3's 8, csswg-drafts issue 3066).
fn frameFor(b: *const Box, outer: Frame) Frame {
    if (!mayTurn(b)) return outer;
    const own = Frame.of(b.style.text.writing_mode);
    if (b.parent == null and own.vertical() != outer.vertical()) return outer;
    return own;
}

/// Whether a box may have a frame of its own (`frameFor`): from what
/// the box itself says, its style not read.
fn mayTurn(b: *const Box) bool {
    if (b.flags.anonymous or b.kind == .@"inline" or b.kind == .text or b.kind == .line_break) return false;
    if (b.flags.replaced) return false;
    return switch (b.part) {
        .row_group, .row, .column_group, .column => false,
        else => true,
    };
}

/// The frame a box is laid out in: its parent's, the principal one for
/// the root - its containing block's for one placed across frames; for
/// a drawn `<foreignObject>`, its svg's user space, a horizontal one
/// (since 1.59).
pub fn outerOf(l: *const Layout, b: *const Box) Frame {
    if (b.foreign != null) return .horizontal;
    if (b.flags.placed_across) return placedFrame(l, position.containingBlockOf(b));
    return if (b.parent) |p| p.frame else l.principal;
}

/// The frame the boxes positioned in containing block `cb` are placed
/// in: its content's - the principal one for the initial containing
/// block.
fn placedFrame(l: *const Layout, cb: ?*const Box) Frame {
    return if (cb) |c| c.frame else l.principal;
}

/// The box whose border box the places in containing block `cb` are
/// kept from: the block an inline one is in; none for the initial
/// containing block.
fn anchorOf(cb: ?*Box) ?*Box {
    const c = cb orelse return null;
    return if (c.kind == .@"inline") position.containerOf(c) else c;
}

/// Whether a box positioned absolutely is placed across frames: a box
/// between it and its containing block lays its content out in another
/// frame than that block does.
fn placedAcross(l: *const Layout, b: *const Box) bool {
    const cb = position.containingBlockOf(b);
    const f = placedFrame(l, cb);
    const anchor = anchorOf(cb);
    var at = position.containerOf(b);
    while (at) |x| : (at = position.containerOf(x)) {
        if (x == anchor) return false;
        if (x.frame != f) return true;
    }
    return false;
}

/// A rectangle in `from`'s content - of its frame, from the top left of
/// its border box there - put into the content of `anchor`, a box above
/// it, through the frames of the boxes between (the page's, in the
/// principal frame, for none). Their places and sizes are as their
/// containers laid them out, in the frames they are laid out in.
pub fn toAnchor(l: *const Layout, from: *const Box, rect: Rect, anchor: ?*const Box) Rect {
    var r = rect;
    var at: ?*const Box = from;
    while (at) |x| {
        if (x == anchor) break;
        const o = outerOf(l, x);
        if (x.frame != o) {
            const w, const h = if (o.vertical()) .{ x.height, x.width } else .{ x.width, x.height };
            r = into(o, back(x.frame, r, w, h), w, h);
        }
        r.x += x.x;
        r.y += x.y;
        at = if (x.flags.placed_across) anchorOf(position.containingBlockOf(x)) else position.containerOf(x);
    }
    return r;
}

/// Whether a box has its style seen in its own frame now - it is being
/// laid out or measured in it -, not in the one it is laid out in.
pub fn inOwn(l: *const Layout, b: *const Box) bool {
    const s = &l.frames;
    if (b.frame == .horizontal) return s.own.get(b.style) == null;
    const t = s.of[@intFromEnum(b.frame) - 1].get(s.ownOf(b.style)) orelse return false;
    return t.* == b.style;
}

/// Whether a box is an orthogonal flow seen from the frame it is laid
/// out in: its own frame crosses that one, and its style is seen there.
pub fn crossing(l: *const Layout, b: *const Box) bool {
    if (b.frame.vertical() == outerOf(l, b).vertical()) return false;
    return !inOwn(l, b);
}

/// The initial containing block's size along the lines of frame `f`:
/// the viewport's width for a horizontal one, its height for a vertical
/// one - the viewport turned while a vertical page is placed.
fn icbAlong(l: *const Layout, f: Frame) i32 {
    return if (f.vertical() == l.principal.vertical()) l.viewport_width else l.viewport_height;
}

/// The room an orthogonal flow has along its lines (CSS Writing Modes
/// 3's 7.3): the height of the block it is in - `known`, else as that
/// block's style gives it in length -, held in by that block's least
/// and greatest heights; where none is known, that block's greatest
/// height, no less than its least, within the initial containing
/// block's along its lines - else the initial containing block's (as
/// web-platform-tests' available-size tests have it). A flex item's
/// the same of its container's (Blink's available inline size, and its
/// orthogonal fallback, since 1.70); a grid item's block is its area,
/// which its container's style does not give. Percentages of the flow's
/// width are of that room - a flex item's too, as Chrome 159 takes a
/// `height: 50%` of a vertical item of a row of no height as 300 pixels
/// of a viewport 600 high -, but a grid item's where its area is not
/// known yet, as it is measured, where they are none (`Room.known`). A
/// box positioned absolutely has what its containing block's height and
/// its insets leave it.
fn roomAlong(l: *Layout, b: *Box, known: ?i32) Room {
    const icb = icbAlong(l, b.frame);
    const p = position.containerOf(b) orelse return .{ .width = known orelse icb };
    if (b.out.absolutely() or box_mod.isGridContainer(p)) return .{ .width = known orelse icb, .known = known != null };
    // Seen in the frame `b` is laid out in, which `p` lays out in.
    const st = p.style.box;
    const bp = flow.fixedBorderPadding(p.style, top, bottom);
    const given = known orelse flow.specifiedSize(l, p, st.height, null, bp);
    const least = flow.specifiedSize(l, p, st.min_height, null, bp) orelse 0;
    const most: ?i32 = if (st.max_height.kind == .none) null else flow.specifiedSize(l, p, st.max_height, null, bp);
    if (given) |h| return .{ .width = @max(if (most) |m| @min(h, m) else h, least) };
    if (most) |m| return .{ .width = @min(@max(m, least), icb) };
    return .{ .width = icb };
}

/// The room an orthogonal flow has along its lines where its block does
/// not give it one as it is laid out (`roomAlong`): what percentages of
/// its own width are of - in a flex column of no height, its height's
/// (since 1.70).
pub fn roomOf(l: *Layout, b: *Box) i32 {
    return roomAlong(l, b, null).width;
}

const Room = struct {
    width: i32,
    /// Percentages of the flow's width are of `width`.
    known: bool = true,
};

/// `b` and the boxes in it given their frames - `b` laid out in `outer`,
/// or in its containing block's frame where it is placed across frames
/// - and the styles they are laid out with, seen in the frame they are
/// laid out in; a frame root's in its own frame made ready. Not a drawn
/// `<foreignObject>` in it, whose boxes are laid out once all else is
/// placed, in the frames given them then (`flow.layOutForeigns`, since
/// 1.59).
pub fn enter(l: *Layout, b: *Box, parent_frame: Frame) Error!void {
    var outer = parent_frame;
    b.flags.placed_across = b.out.absolutely() and placedAcross(l, b);
    if (b.flags.placed_across) outer = placedFrame(l, position.containingBlockOf(b));
    // One positioned absolutely in a frame turned: of no size till it
    // is laid out, as at first - not as wide and high as it was put
    // back the last time the page was laid out, across the frame, which
    // the multi-column container it is in would balance its columns by
    // (`columns.positionedNeed`; css-position's position-absolute-in-
    // inline-012; since 1.78).
    if (b.out.absolutely() and outer != .horizontal) {
        b.width = 0;
        b.height = 0;
    }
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
    while (at) |c| : (at = c.next) {
        if (c.foreign == null) try enter(l, c, b.frame);
    }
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
    const crosses = b.frame.vertical() != outer.vertical();
    if (crosses) {
        layoutCrossing(l, b, cb) catch |e| {
            b.style = seen;
            return e;
        };
    } else {
        _ = flow.layoutFresh(l, b, cb) catch |e| {
            b.style = seen;
            return e;
        };
    }
    b.style = seen;
    putInto(b, outer);
    if (crosses) {
        // Its width along its parent's lines its height, its height down
        // its parent's blocks its width; no baseline of its own across
        // its parent's lines - what aligns it makes one of its edges (CSS
        // Writing Modes 3's 4.3).
        std.mem.swap(i32, &b.width, &b.height);
        b.own_baselines = .{ b.first_baseline, b.last_baseline };
        b.first_baseline = null;
        b.last_baseline = null;
        acrossOuter(b, cb);
    } else if (opposite(b.frame, outer)) {
        // Its baselines from the side its parent's blocks start at.
        if (b.first_baseline) |*v| v.* = b.height - v.*;
        if (b.last_baseline) |*v| v.* = b.height - v.*;
    }
    var out = flow.Outcome{};
    out.top.add(b.margin[top]);
    out.bottom.add(b.margin[bottom]);
    return out;
}

/// A box's edges, of its own frame, put into frame `outer`.
fn putInto(b: *Box, outer: Frame) void {
    b.margin = turned(i32, physical(i32, b.margin, b.frame), outer);
    b.border = turned(i32, physical(i32, b.border, b.frame), outer);
    b.padding = turned(i32, physical(i32, b.padding, b.frame), outer);
    // A cell's collapsed borders stay as its table has them, in its
    // frame (`flow.resolveEdges`).
}

/// An orthogonal flow laid out in its own frame (CSS Writing Modes 3's
/// 7.3), `cb` given in its parent's: as wide as its content asks within
/// the room its parent's block has down its blocks where that is known,
/// else within the initial containing block's along its lines; a height
/// its parent gives it is its width, a width its parent gives it its
/// height - one measured for the height its content makes it (a flex
/// item's) as wide as its content asks, its own width not applied; an
/// `auto` width its ratio's of a height given.
/// Percentages of its paddings and margins are of the width of the
/// block it is in, as are those of its height. A table is a flex item's
/// as its width is given.
fn layoutCrossing(l: *Layout, b: *Box, cb: flow.Containing) Error!void {
    const basis = cb.percent_basis orelse cb.width;
    flow.resolveEdges(l, b, basis);
    // Saturating, as the layout's sizes are.
    const bp_across = b.border[left] +| b.border[right] +| b.padding[left] +| b.padding[right];
    const bp_down = b.border[top] +| b.border[bottom] +| b.padding[top] +| b.padding[bottom];
    // A box positioned absolutely, its width `auto`: the room its
    // containing block's height and its insets leave it, as it was
    // measured in (`crossingSizes`; since 1.55) - none past the block's
    // end, where Chrome 158 makes it as narrow as its content can be. A
    // width given is a percentage of the block's height still.
    const narrowed = l.crossing.box == b and b.style.box.width.kind == .auto;
    const room = roomAlong(l, b, if (narrowed) l.crossing.room else cb.height);
    var in = flow.Containing{
        .width = room.width,
        .unknown_width = !room.known,
        .height = basis,
        .percent_basis = basis,
        .shrink = true,
        .rtl = b.style.text.direction == .rtl,
    };
    const kept = l.crossing;
    defer l.crossing = kept;
    l.crossing = if (room.known) .{ .box = b, .room = room.width } else .{};
    if (cb.forced_height) |h| {
        in.width = h +| bp_across;
        in.exact = true;
        in.shrink = false;
        in.item = cb.item;
    } else if (cb.exact and b.style.box.width.kind == .auto and flow.ratioOf(b) != null) {
        // Its height given, an `auto` width its ratio makes of it.
        in.width = flow.ratioOf(b).?.widthOf(@max(0, cb.width -| bp_down), bp_across, bp_down) +| bp_across;
        in.exact = true;
        in.shrink = false;
    } else if (cb.unsized and b.part != .wrapper) {
        const s = try flow.intrinsic(l, b);
        const free = in.width -| b.margin[left] -| b.margin[right] -| bp_across;
        in.width = @min(s.max, @max(s.min, free)) +| bp_across;
        in.exact = true;
        in.shrink = false;
    }
    // `justify-self: stretch` in a block: its height, its block size, as
    // wide as its parent's lines less its margins, as Chrome 159
    // stretches an orthogonal block (justify-self-htb-ltr-vlr; since
    // html.library 1.76) - not where a margin is `auto`.
    const margins = b.style.edges.margin;
    if (!cb.exact and cb.forced_height == null and b.style.box.height.kind == .auto and margins[top].kind != .auto and margins[bottom].kind != .auto and flow.justifyStretches(b, cb)) {
        in.forced_height = @max(0, cb.width -| b.margin[top] -| b.margin[bottom] -| bp_down);
    }
    if (cb.exact) {
        if (b.part == .wrapper and ((cb.item and in.exact) or b.out.absolutely())) {
            // A grid or flex item's table given its size both ways: as
            // high as it is given less its table box's edges down, which
            // its wrapper has not (since html.library 1.75). A table
            // positioned absolutely given its width - stretched by its
            // `justify-self` - so high too, as wide as its content asks
            // where its length along its lines is not given, as Chrome
            // 159 stretches it (css-align's table-justify-self-stretch;
            // since html.library 1.76).
            in.item = cb.item and in.exact;
            in.forced_height = @max(0, cb.width -| (try table.edgesOf(l, b, in.width))[1]);
        } else in.forced_height = @max(0, cb.width -| bp_down);
    }
    _ = try flow.layoutFresh(l, b, in);
}

/// An orthogonal flow's margins along its parent's lines, its width
/// there known: as a block's of that width has them (CSS 2's 10.3.3),
/// beside the floats where it is to avoid them.
fn acrossOuter(b: *Box, cb: flow.Containing) void {
    if (cb.exact) {
        b.margin[left] = 0;
        b.margin[right] = 0;
        return;
    }
    const margins = b.style.edges.margin;
    const bp = b.border[left] +| b.border[right] +| b.padding[left] +| b.padding[right];
    const used = flow.solve(b, cb, b.width -| bp, margins[left].kind == .auto, margins[right].kind == .auto, bp);
    if (cb.room) |room| _ = flow.avoid(b, cb, room, used, false, bp);
}

/// An orthogonal flow's least and greatest widths in the frame it is
/// laid out in: its height laid out in its own frame, as wide as its
/// content asks within the height its parent's block is known to have,
/// else within the initial containing block's along its lines, both
/// alike (CSS Writing Modes 3's 7.3) - its paddings and borders down
/// not counted. Its edges are left as they were.
pub fn crossingSizes(l: *Layout, b: *Box) Error!flow.Sizes {
    // The room it has where that is known: one its containing block
    // gives it (`position.layOut`), else the height of the block it is
    // in as it is measured.
    const known: ?i32 = if (l.crossing.box == b) l.crossing.room else if (l.measure.box == b) l.measure.own_basis else null;
    const h = (try crossingLaid(l, b, known, 0)).height;
    if (l.crossed_depth > 0) try l.crossed_sized.put(l.memory, b, {});
    return .{ .min = h, .max = h };
}

/// An orthogonal flow laid out in its own frame as `crossingSizes` lays
/// it out: its content-box height, and as its content alone makes it -
/// its own height, least and greatest not applied (Blink's intrinsic
/// block size): what its content cannot go below along a flex row, whose
/// main axis runs down its blocks (`flex.automaticLeast`, since 1.70) -;
/// and its borders and paddings down its blocks as it was so laid out.
pub const Laid = struct { height: i32, content: i32, edges: i32 = 0 };

/// An orthogonal flex item laid out so (`Laid`), in the room `room` its
/// container's height gives it along its lines, else the room it has
/// (`roomAlong`); its percentages of the width of its container `basis`
/// - its margins and paddings, which leave its lines the less room
/// (Chrome 159 lays an item with `padding: 5%` of a row 100 high out in
/// columns 20 high, the row 800 wide).
pub fn crossingItem(l: *Layout, b: *Box, room: ?i32, basis: i32) Error!Laid {
    return crossingLaid(l, b, room orelse if (l.measure.box == b) l.measure.own_basis else null, basis);
}

/// `crossingSizes`' layout, in room `known` along its lines where that is
/// known, its percentages of `basis`.
fn crossingLaid(l: *Layout, b: *Box, known: ?i32, basis: i32) Error!Laid {
    const kept = .{ b.width, b.height, b.margin, b.border, b.padding };
    defer {
        b.width = kept[0];
        b.height = kept[1];
        b.margin = kept[2];
        b.border = kept[3];
        b.padding = kept[4];
    }
    const measure = l.measure;
    defer l.measure = measure;
    const subgrid = l.subgrid;
    defer l.subgrid = subgrid;
    const spans = l.spans;
    defer l.spans = spans;
    const waiting_mark = l.waiting.len;
    defer l.waiting.len = waiting_mark;
    l.measure = .{};
    // A subgrid measured in the tracks its grid gives it (since 1.38).
    l.subgrid = if (subgrid) |f| (if (f.box == b) f else null) else null;
    l.spans = null;
    // Measured so before while the flex or grid container it is in is
    // laid out or measured: as it was then (`Layout.crossed`, since
    // 1.70) - not a subgrid in its grid's tracks, nor a MathML box
    // stretched, nor in a block `-webkit-line-clamp` counts the lines of.
    // As wide as its room, stretched there (`Layout.Crossing.exact`).
    const stretched = l.crossing.box == b and l.crossing.exact and known != null and known.? == l.crossing.room;
    const memo = l.crossed_depth > 0 and l.subgrid == null and l.math_target.box == null and l.webkit_clamp.container == null and !stretched;
    if (memo) {
        if (l.crossed.get(b)) |last| {
            for (last) |e| {
                if (e.set and e.known == known and e.basis == basis) return .{ .height = e.height, .content = e.content, .edges = e.edges };
            }
        }
    }
    const seen = b.style;
    b.style = try l.frames.turn(l.memory, seen, b.frame);
    defer b.style = seen;
    const room = roomAlong(l, b, known);
    const crossing_kept = l.crossing;
    defer l.crossing = crossing_kept;
    l.crossing = if (room.known) .{ .box = b, .room = room.width } else .{};
    _ = try flow.layoutBlock(l, b, .{
        .width = room.width,
        .unknown_width = !room.known,
        .percent_basis = basis,
        .shrink = !stretched,
        .rtl = b.style.text.direction == .rtl,
    });
    const edges = b.border[top] +| b.border[bottom] +| b.padding[top] +| b.padding[bottom];
    const h = b.height -| edges;
    const content = @max(0, l.natural);
    if (memo) {
        var held: [4]Layout.Crossed = if (l.crossed.get(b)) |last| last.* else @splat(.{});
        std.mem.copyBackwards(Layout.Crossed, held[1..], held[0..3]);
        held[0] = .{ .known = known, .basis = basis, .height = h, .content = content, .edges = edges, .set = true };
        try l.crossed.put(l.memory, b, held);
    }
    return .{ .height = h, .content = content, .edges = edges };
}

/// An orthogonal flow's least and greatest sizes along its own lines -
/// its min- and max-content widths in its own frame, its paddings and
/// borders not counted -: what it adds to the rows of a grid it is an
/// item of, which run along them (CSS Grid 2's 11.5, as Blink sizes
/// them; since 1.70). Its edges are left as they were.
pub fn alongSizes(l: *Layout, b: *Box) Error!flow.Sizes {
    const measure = l.measure;
    defer l.measure = measure;
    l.measure = .{};
    const crossing_kept = l.crossing;
    defer l.crossing = crossing_kept;
    l.crossing = .{};
    // A formatting context of its own: no spanner in it spans a
    // multi-column container it is in, no subgrid's frame its.
    const subgrid = l.subgrid;
    defer l.subgrid = subgrid;
    l.subgrid = null;
    const spans = l.spans;
    defer l.spans = spans;
    l.spans = null;
    // Found before while the page is placed: as they were then
    // (`Layout.crossed_along`).
    const memo = l.crossed_depth > 0 and l.math_target.box == null and l.webkit_clamp.container == null;
    if (memo) {
        if (l.crossed_along.get(b)) |s| return s.*;
    }
    const seen = b.style;
    b.style = try l.frames.turn(l.memory, seen, b.frame);
    defer b.style = seen;
    const s = try flow.intrinsic(l, b);
    if (memo) try l.crossed_along.put(l.memory, b, s);
    return s;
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
        if (b.multicol) |m| multicolBack(b, m, f);
        gapRulesBack(b, f);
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
        // A drawn foreignObject's settled as it is laid out, last
        // (`flow.layOutForeigns`).
        if (c.foreign != null) continue;
        switch (c.kind) {
            .@"inline" => {
                // Its edges physical, as the fragments of its lines are
                // painted with them (since 1.29).
                if (f.vertical()) {
                    c.margin = physical(i32, c.margin, f);
                    c.border = physical(i32, c.border, f);
                    c.padding = physical(i32, c.padding, f);
                }
                restoreOwn(l, c);
                try settleIn(l, container, c, f);
            },
            .text, .line_break => restore(l, c),
            .block, .inline_block => {
                if (c.flags.placed_across) {
                    placeBack(l, c, container);
                } else if (f.vertical()) ownBack(c, f, container.width, container.height);
                try settle(l, c);
            },
        }
    }
}

/// A box placed across frames put onto the physical frame: its place,
/// size and edges, of its containing block's frame from the border box
/// of the box they are kept from (`anchorOf`), put back there and then
/// kept from `container`'s, as every box's - both physical already.
fn placeBack(l: *const Layout, b: *Box, container: *const Box) void {
    const cb = position.containingBlockOf(b);
    const anchor = anchorOf(cb);
    const w, const h = if (anchor) |a| .{ a.width, a.height } else .{ l.viewport_width, l.viewport_height };
    ownBack(b, placedFrame(l, cb), w, h);
    const at = position.originIn(container, anchor);
    b.x -= at[0];
    b.y -= at[1];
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
/// whole content box, across where it is, its baseline where it is
/// across it; each piece where it is, from the content box's top left -
/// a text set down its column (part C2, since 1.29) as the strip its
/// font's line takes across the column, split about its baseline as its
/// orientation splits it (`seam.Orientation.sides`) - the over side at
/// the top of the turned frame, or in a `vertical-lr` block, whose lines
/// were turned over (`line.flipLine`), at its bottom -, and where it
/// runs down the column.
fn linesBack(b: *const Box, ls: *box_mod.Lines, f: Frame) void {
    const w = b.contentWidth();
    const h = b.contentHeight();
    const mode = b.style.text.writing_mode;
    ls.frame = f;
    for (ls.lines) |*ln| {
        const t = ln.top;
        for (ls.fragments[ln.first..][0..ln.count]) |*g| {
            switch (g.kind) {
                .text => {
                    const item = &ls.items[g.item];
                    const m: seam.Metrics = if (item.face) |face| face.metrics else .{ .ascent = 0, .descent = 0 };
                    const o = line.orientationIn(mode, item.style);
                    const sides = o.sides(&m);
                    const before = if (f == .lr) sides[1] else sides[0];
                    const r = back(f, .{ .x = g.x, .y = t + g.y - before, .width = g.width, .height = sides[0] + sides[1] }, w, h);
                    g.x = r.x;
                    g.y = r.y;
                    g.width = r.width;
                    g.height = r.height;
                    g.column = @intFromEnum(o);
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
        ln.baseline = back(f, .{ .x = 0, .y = t + ln.baseline, .width = 0, .height = 0 }, w, h).x;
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
    // Its lines running up: what it holds moved down as far as it
    // reaches up, and scrolled that far (`flow.layoutBlock`, since 1.77).
    s.x = 0;
    s.y = 0;
    s.lead = 0;
    if (t.lead > 0) {
        s.y = t.lead;
        s.lead_down = t.lead;
    }
    if (f != .rl) return;
    const port = b.scrollport();
    const lead_by = s.width - port[2];
    if (lead_by <= 0) return;
    moveContent(b, b, lead_by);
    s.x = lead_by;
    s.lead = lead_by;
}

/// What `container` holds and scrolls moved right by `dx`: its lines'
/// pieces, the boxes kept in its border box but those positioned in a
/// block outside it and a fieldset's rendered legend (since 1.55),
/// which do not scroll with it; a multi-column
/// container's pieces and rules with its flow. A horizontal box reading
/// right to left's too (`flow.layoutBlock`, since 1.49).
pub fn moveContent(container: *Box, parent: *Box, dx: i32) void {
    if (parent == container) {
        if (container.lines) |ls| {
            for (ls.lines) |*ln| ln.x +|= dx;
            for (ls.fragments) |*g| g.x +|= dx;
        }
        if (container.multicol) |m| {
            for (m.pieces) |*p| {
                if (m.across) {
                    p.top +|= dx;
                    p.bottom +|= dx;
                } else p.left +|= dx;
            }
            for (m.rules) |*r| r.x +|= dx;
        }
        for (container.gap_rules) |*r| r.x +|= dx;
    }
    var at = parent.first;
    while (at) |c| : (at = c.next) {
        switch (c.kind) {
            .@"inline" => moveContent(container, c, dx),
            .text, .line_break => {},
            .block, .inline_block => {
                if (c.out.absolutely() and !holdsWithin(container, c)) continue;
                // A fieldset's rendered legend, which its content
                // scrolls below (`Box.scrollport`, since 1.55).
                if (c.flags.legend and parent == container) continue;
                c.x +|= dx;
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

/// A multi-column container's pieces and rules put onto the physical
/// frame (since 1.38): each piece a band of its flow across the page -
/// the first at the right in `vertical-rl`, which runs back
/// (`Multicol.back`) -, shown moved across and down as its turned shift
/// says, the columns down the page; the rules between them across it.
fn multicolBack(b: *const Box, m: *box_mod.Multicol, f: Frame) void {
    const w = b.width;
    const h = b.height;
    const origin = back(f, .{ .x = 0, .y = 0, .width = 0, .height = 0 }, w, h);
    for (m.pieces) |*p| {
        const band = back(f, .{ .x = p.left, .y = p.top, .width = p.width, .height = p.bottom - p.top }, w, h);
        const shift = back(f, .{ .x = p.dx, .y = p.dy, .width = 0, .height = 0 }, w, h);
        p.* = .{
            .top = band.x,
            .bottom = band.x + band.width,
            .dx = shift.x - origin.x,
            .dy = shift.y - origin.y,
            .left = band.y,
            .width = band.height,
        };
    }
    for (m.rules) |*r| {
        const turned_back = back(f, .{ .x = r.x, .y = r.y, .width = r.width, .height = r.height }, w, h);
        r.* = .{ .x = turned_back.x, .y = turned_back.y, .width = turned_back.width, .height = turned_back.height };
    }
    m.across = true;
    m.back = f == .rl;
}

/// A container's gap decorations put onto the physical frame (since
/// 1.72): a rule down its frame then across the page, and the other way.
fn gapRulesBack(b: *Box, f: Frame) void {
    for (b.gap_rules) |*r| {
        const turned_back = back(f, .{ .x = r.x, .y = r.y, .width = r.width, .height = r.height }, b.width, b.height);
        r.x = turned_back.x;
        r.y = turned_back.y;
        r.width = turned_back.width;
        r.height = turned_back.height;
        r.down = !r.down;
        r.gap_before = 0;
        r.gap_after = 0;
    }
}

/// A table box's grid put onto the physical frame: its columns rows and
/// its rows columns - the first at the right in `vertical-rl` -, its
/// collapsed borders with them. Its column boxes are not a physical
/// column's: kept as the turned columns' (`Grid.column_box`), as a cell
/// knows its column (`Cell.column`), their backgrounds behind the cells
/// in them (since html.library 1.75).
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
    g.row_box = &.{};
    g.parted = &.{};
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
