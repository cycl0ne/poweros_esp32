// SPDX-License-Identifier: MIT
//! MathML's boxes laid out (since 1.53), as Chrome lays them out
//! (Blink's `math_*_layout_algorithm.cc`, MathML Core's 3): a box of
//! `display: math` (`Box.math`) places its children - each laid out
//! as wide as its content asks (`flow.layoutAtomic`) - by what it is:
//!
//! - a row (`<math>`, `<mrow>` and every element MathML does not lay
//!   out otherwise, or one of the wrong number of children) side by
//!   side on their baselines, an operator's spaces around it, its
//!   stretchy operators as tall as the rest; `<math display="block">`'s
//!   row in its middle;
//! - a token (`<mi>`, `<mn>`, `<mo>`, `<mtext>`, `<ms>`) of text alone
//!   as high as its text's ink, its line's baseline on it - an operator
//!   drawn at a size of its own by `mo.zig`;
//! - `<mspace>`, `<mpadded>`; `<mfrac>` (its bar a `rule` mark);
//!   `<msqrt>` and `<mroot>` (their sign's glyphs and the bar over them
//!   marks); `<msub>`, `<msup>`, `<msubsup>`, `<mmultiscripts>`;
//!   `<munder>`, `<mover>`, `<munderover>` - as scripts where their base
//!   is an operator of `movablelimits` out of a display;
//! - an `<mtd>`'s cell, whose content is a row in its middle (the
//!   sheet's `text-align: -webkit-center`), else at its start.
//!
//! `<msqrt>`, `<mpadded>` and `<mtd>` hold their children in a row
//! Chrome makes a box of (an anonymous `<mrow>`): here no box, their
//! children placed as that row would place them. Every length is in
//! 64ths of a pixel, worked out in Blink's `LayoutUnit`s; what a box is
//! stretched to passes down through `Layout.math_target`. Lines of the
//! direction `rtl` are laid out from the right, mirrored as Chrome
//! turns its logical places physical.

const std = @import("std");
const sdk_html = @import("sdk").html;
const seam = @import("../seam.zig");
const flow = @import("../flow.zig");
const line = @import("../line.zig");
const position = @import("../position.zig");
const box_mod = @import("../box.zig");
const tree = @import("../../tree.zig");
const font = @import("font.zig");
const operators = @import("operators.zig");
const mo_mod = @import("mo.zig");
const stretch_mod = @import("stretch.zig");
const marks = @import("marks.zig");

const Layout = flow.Layout;
const Box = box_mod.Box;
const Node = tree.Node;
const Error = flow.Error;
const Sizes = flow.Sizes;
const Target = mo_mod.Target;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// What a box is stretched to by the box it is in (`Layout.math_target`):
/// the box, and the size - an operator's, or a row's that holds one and
/// passes it on to it.
pub const Stretch = struct {
    box: ?*const Box = null,
    target: Target = .none,
};

/// The italic correction of the operator laid out last, and its box
/// (`Layout.math_italic`): how far a subscript after it is moved back.
pub const Italic = struct {
    box: ?*const Box = null,
    value: i32 = 0,
};

/// Whether `box` is laid out here: a MathML box, but a token that holds
/// elements, which is laid out as a block of lines is (Blink's
/// `IsTextOnlyToken`).
pub fn handles(box: *const Box) bool {
    return switch (box.math) {
        .none => false,
        .token => textOnly(box),
        else => true,
    };
}

/// How a math box lays out what it holds (Blink's
/// `DetermineMathMLAlgorithmAndRun`): an element of the wrong number of
/// children as a row.
const Algorithm = enum { row, token, space, fraction, radical, padded, scripts, under_over, cell };

fn algorithmOf(l: *Layout, box: *Box) Algorithm {
    return switch (box.math) {
        .none, .row => .row,
        .token => .token,
        .space => .space,
        .fraction => if (inFlowCount(box) == 2) .fraction else .row,
        .sqrt => .radical,
        .root => if (inFlowCount(box) == 2) .radical else .row,
        .padded => .padded,
        .cell => .cell,
        .sub, .sup => if (inFlowCount(box) == 2) .scripts else .row,
        .subsup => if (inFlowCount(box) == 3) .scripts else .row,
        .multiscripts => if (validMultiscripts(box)) .scripts else .row,
        .under, .over => if (inFlowCount(box) == 2) underOverOf(l, box) else .row,
        .underover => if (inFlowCount(box) == 3) underOverOf(l, box) else .row,
    };
}

/// An `<munder>`, `<mover>` or `<munderover>` out of a display whose base
/// is an operator of `movablelimits` is laid out as scripts (Blink's
/// `IsUnderOverLaidOutAsSubSup`).
fn underOverOf(l: *Layout, box: *Box) Algorithm {
    if (box.style.text.math_style == .normal) return .under_over;
    const base = firstInFlow(box) orelse return .under_over;
    const p = embellished(l, base) orelse return .under_over;
    return if (p.movablelimits) .scripts else .under_over;
}

/// A box laid out: how far its baseline is below its border box's top,
/// and how far its border box's bottom is below that.
const Extent = struct { ascent: i32, descent: i32 };

/// `box` - a math box `handles` - laid out in its content box `inner`:
/// its children placed, its baselines set, its marks made. Its content's
/// height, its paddings and borders not counted.
pub fn layout(l: *Layout, box: *Box, inner: flow.Containing) Error!i32 {
    const target: Target = if (l.math_target.box == box) l.math_target.target else .none;
    var f = Frame.of(l, box, inner);
    if (box.math != .token) try f.waitOutOfFlow();
    const e: Extent = switch (algorithmOf(l, box)) {
        .row => try rowBox(&f, target),
        .token => try token(&f, target),
        .space => space(&f),
        .fraction => try fraction(&f),
        .radical => try radical(&f),
        .padded => try padded(&f),
        .scripts => try scripts(&f),
        .under_over => try underOver(&f, target),
        .cell => try cell(&f),
    };
    box.first_baseline = onPage(e.ascent);
    box.last_baseline = onPage(e.ascent);
    return onPage(@max(0, e.ascent +| e.descent -| f.top -| f.bottom));
}

/// The most a size or a place a formula's layout leaves is, in 64ths,
/// either way: as far as a CSS length reaches (`seam.fromPx`), so the
/// layout around it adds its own to it as it adds to one of those. In
/// the layout itself 64ths add and multiply as Blink's `LayoutUnit`s
/// do, saturating, a page's sizes - `<mspace height="99999999px">` -
/// and a font's values however large.
const most: i32 = std.math.maxInt(i32) / 2;

fn onPage(v: i32) i32 {
    return std.math.clamp(v, -most, most);
}

/// A product worked out in 64 bits, saturated to 32.
fn clamped(v: i64) i32 {
    return @intCast(std.math.clamp(v, std.math.minInt(i32), std.math.maxInt(i32)));
}

/// The least and greatest widths of `box`'s content, its paddings and
/// borders not counted (Blink's `ComputeMinMaxSizes`).
pub fn intrinsic(l: *Layout, box: *Box) Error!Sizes {
    const s: Sizes = switch (algorithmOf(l, box)) {
        .row => try rowSizes(l, box, addsSpace(box)),
        .cell, .padded => try rowSizes(l, box, coreOfGroup(box) == null),
        .token => try tokenSizes(l, box),
        .space => .{},
        .fraction, .under_over => try widest(l, box),
        .radical => try radicalSizes(l, box),
        .scripts => try scriptsSizes(l, box),
    };
    return .{ .min = onPage(s.min), .max = onPage(s.max) };
}

/// The baseline of a table that is an `<mtable>`, `height` high from its
/// border box's top: its middle on the math axis of its font (Blink's
/// `MathTableBaseline`).
pub fn tableBaseline(l: *Layout, box: *const Box, height: i32) Error!i32 {
    return onPage(@divTrunc(height, 2) +| (try font.constantsOf(l, box.style.font)).axis_height);
}

/// A math box being laid out, and what its children are laid out in.
const Frame = struct {
    l: *Layout,
    box: *Box,
    inner: flow.Containing,
    /// What each child is laid out in: its content box (Blink's
    /// `ChildAvailableSize`).
    cb: flow.Containing,
    rtl: bool,
    /// Its border and padding at the start of its lines, at its top and
    /// at its bottom.
    start: i32,
    top: i32,
    bottom: i32,
    /// Its content box's width.
    avail: i32,

    fn of(l: *Layout, box: *Box, inner: flow.Containing) Frame {
        const rtl = box.style.text.direction == .rtl;
        return .{
            .l = l,
            .box = box,
            .inner = inner,
            .cb = .{ .width = inner.width, .height = inner.height, .rtl = rtl },
            .rtl = rtl,
            .start = if (rtl) box.border[right] +| box.padding[right] else box.border[left] +| box.padding[left],
            .top = box.border[top] +| box.padding[top],
            .bottom = box.border[bottom] +| box.padding[bottom],
            .avail = inner.width,
        };
    }

    /// A child laid out as wide as its content asks, stretched to
    /// `target`.
    fn child(f: *Frame, c: *Box, target: Target) Error!void {
        const saved = f.l.math_target;
        f.l.math_target = .{ .box = c, .target = target };
        defer f.l.math_target = saved;
        try flow.layoutAtomic(f.l, c, f.cb);
    }

    /// A child's border box put `lx` from the start of the box's lines -
    /// its left, or its right where they run from the right - and `y`
    /// down from its top.
    fn put(f: *const Frame, c: *Box, lx: i32, y: i32) void {
        c.x = onPage(if (f.rtl) f.box.width -| lx -| c.width else lx);
        c.y = onPage(y);
    }

    /// A child's size about its baseline, its margins with it.
    fn metrics(f: *const Frame, c: *const Box) Metrics {
        const b = baselineOf(c);
        return .{
            .width = c.width,
            .ascent = c.margin[top] +| b,
            .descent = c.height -| b +| c.margin[bottom],
            .m_start = if (f.rtl) c.margin[right] else c.margin[left],
            .m_end = if (f.rtl) c.margin[left] else c.margin[right],
            .m_top = c.margin[top],
        };
    }

    /// The boxes positioned out of its flow, at the start of its content
    /// box (`LogicalStaticPosition` of its padding's start).
    fn waitOutOfFlow(f: *Frame) Error!void {
        var c = f.box.first;
        while (c) |x| : (c = x.next) {
            if (x.out.absolutely()) try position.wait(f.l, x, f.box, f.box.border[left] +| f.box.padding[left], f.top);
        }
    }

    /// A child's border box across the middle of the content box.
    fn centred(f: *const Frame, c: *const Box, m: Metrics) i32 {
        return f.start +| m.m_start +| @divTrunc(f.avail -| (c.width +| m.m_start +| m.m_end), 2);
    }

    fn constants(f: *Frame) Error!font.Constants {
        return font.constantsOf(f.l, f.box.style.font);
    }

    fn display(f: *const Frame) bool {
        return f.box.style.text.math_style == .normal;
    }
};

/// A child's size: its border box's width, how far its margin box
/// reaches above its baseline and below it, its margins at the start of
/// the lines, at their end and at the top.
const Metrics = struct {
    width: i32 = 0,
    ascent: i32 = 0,
    descent: i32 = 0,
    m_start: i32 = 0,
    m_end: i32 = 0,
    m_top: i32 = 0,
};

/// A box's baseline from its border box's top, or its bottom where it
/// has none (Blink's `FirstBaselineOrSynthesize`).
fn baselineOf(c: *const Box) i32 {
    return c.first_baseline orelse c.height;
}

fn inFlow(c: *const Box) bool {
    return !c.out.absolutely();
}

fn firstInFlow(box: *const Box) ?*Box {
    var c = box.first;
    while (c) |x| : (c = x.next) {
        if (inFlow(x)) return x;
    }
    return null;
}

fn nextInFlow(c: *const Box) ?*Box {
    var n = c.next;
    while (n) |x| : (n = x.next) {
        if (inFlow(x)) return x;
    }
    return null;
}

fn inFlowCount(box: *const Box) usize {
    var n: usize = 0;
    var c = firstInFlow(box);
    while (c) |x| : (c = nextInFlow(x)) n += 1;
    return n;
}

fn named(box: *const Box, name: []const u8) bool {
    const node = box.node orelse return false;
    return tree.isNamed(node, tree.NS_MATHML, name);
}

/// An `<mmultiscripts>` laid out as one: a base first, its scripts in
/// pairs, one `<mprescripts>` at most between pairs.
fn validMultiscripts(box: *const Box) bool {
    const base = firstInFlow(box) orelse return false;
    if (named(base, "mprescripts")) return false;
    var even = true;
    var prescripts = false;
    var c = nextInFlow(base);
    while (c) |x| : (c = nextInFlow(x)) {
        if (named(x, "mprescripts")) {
            if (!even or prescripts) return false;
            prescripts = true;
            continue;
        }
        even = !even;
    }
    return even;
}

/// A token of text alone: its element holds no element, and its box
/// lines (Blink's `IsTextOnlyToken`).
fn textOnly(box: *const Box) bool {
    const node = box.node orelse return false;
    if (!box.flags.lines) return false;
    var c = node.first;
    while (c) |x| : (c = x.next) {
        switch (x.kind) {
            sdk_html.HTML_TEXT, sdk_html.HTML_COMMENT, sdk_html.HTML_PI => {},
            else => return false,
        }
    }
    return true;
}

// The operators.

/// A row MathML groups by (Blink's `IsGroupingElement`): `<math>`,
/// `<mrow>`, `<mstyle>`, `<merror>`, `<mphantom>`, `<maction>`,
/// `<semantics>`, `<none>`, `<mprescripts>` and the elements MathML does
/// not know - not `<mglyph>`, `<malignmark>`, the annotations or `<a>`.
fn grouping(b: *const Box) bool {
    if (b.math != .row) return false;
    const node = b.node orelse return false;
    const name = tree.nameOf(node);
    for ([_][]const u8{ "mglyph", "malignmark", "annotation", "annotation-xml", "a" }) |n| {
        if (std.mem.eql(u8, name, n)) return false;
    }
    return true;
}

/// The `<mo>` an embellished operator is made of (Blink's
/// `GetCoreOperator`): an `<mo>`; a fraction's or scripts' first child's;
/// a row's or an `<mpadded>`'s one child that is not space-like.
fn coreOf(b: *Box) ?*Box {
    if (b.node == null) return null;
    return switch (b.math) {
        .none, .cell, .space, .sqrt, .root => null,
        .token => if (named(b, "mo")) b else null,
        .fraction, .sub, .sup, .subsup, .under, .over, .underover, .multiscripts => coreOf(firstInFlow(b) orelse return null),
        .padded => coreOfGroup(b),
        .row => if (grouping(b)) coreOfGroup(b) else null,
    };
}

/// The operator a box's children make one of, as a row: its one child
/// that is not space-like's.
fn coreOfGroup(b: *const Box) ?*Box {
    var core: ?*Box = null;
    var c = firstInFlow(b);
    while (c) |x| : (c = nextInFlow(x)) {
        if (spaceLike(x)) continue;
        if (core != null) return null;
        core = coreOf(x) orelse return null;
    }
    return core;
}

/// `<mtext>`, `<mspace>`, and a row or `<mpadded>` of such alone (Blink's
/// `IsSpaceLike`).
fn spaceLike(b: *const Box) bool {
    if (b.node == null) return false;
    return switch (b.math) {
        .space => true,
        .token => named(b, "mtext"),
        .padded => allSpaceLike(b),
        .row => grouping(b) and allSpaceLike(b),
        else => false,
    };
}

fn allSpaceLike(b: *const Box) bool {
    var c = firstInFlow(b);
    while (c) |x| : (c = nextInFlow(x)) {
        if (!spaceLike(x)) return false;
    }
    return true;
}

/// Where an `<mo>` stands, as Chrome infers it without a `form`: by its
/// element's own element siblings - none before and one after, prefix;
/// one before and none after, postfix; else infix.
fn formOf(mo: *const Box) operators.Form {
    const node = mo.node orelse return .infix;
    var before = false;
    var p = node.prev;
    while (p) |x| : (p = x.prev) {
        if (x.kind == sdk_html.HTML_ELEMENT) {
            before = true;
            break;
        }
    }
    var after = false;
    var n = node.next;
    while (n) |x| : (n = x.next) {
        if (x.kind == sdk_html.HTML_ELEMENT) {
            after = true;
            break;
        }
    }
    if (!before and after) return .prefix;
    if (before and !after) return .postfix;
    return .infix;
}

/// The properties of the operator `b` is an embellished one of; null
/// where it is none.
fn embellished(l: *Layout, b: *Box) ?operators.Properties {
    const core = coreOf(b) orelse return null;
    return operators.of(l, core, formOf(core));
}

fn blockStretchy(l: *Layout, b: *Box) bool {
    const p = embellished(l, b) orelse return false;
    return p.stretchy and p.vertical;
}

fn inlineStretchy(l: *Layout, b: *Box) bool {
    const p = embellished(l, b) orelse return false;
    return p.stretchy and !p.vertical;
}

/// A row adds the spaces of the operators in it but where it is an
/// embellished operator itself - but `<math>`.
fn addsSpace(box: *Box) bool {
    return named(box, "math") or coreOf(box) == null;
}

// Rows.

/// A row laid out: how far it reaches across, its baseline, and how far
/// it reaches above and below it (Blink's `max_row_ascent`, which counts
/// a child's top margin twice, and `max_row_descent`).
const Row = struct {
    width: i32 = 0,
    baseline: i32 = 0,
    ascent: i32 = 0,
    descent: i32 = 0,

    fn height(r: Row) i32 {
        return r.ascent +| r.descent;
    }
};

/// `f`'s children laid out as a row (Blink's `LayoutRowItems`): those not
/// stretchy up and down first, then those stretched to the height they
/// make - or to what the row is stretched to. Each child's place along
/// the row is left in its `x`, for `placeRow`.
fn layOutRow(f: *Frame, target: Target, add_space: bool) Error!Row {
    const l = f.l;
    const inherits_block = target == .block;
    const inherits_inline = !inherits_block and target == .inline_size;
    const own = !inherits_block and !inherits_inline;
    var sizes: [2]i32 = .{ 0, 0 };
    if (own) {
        var any = false;
        var c = firstInFlow(f.box);
        while (c) |x| : (c = nextInFlow(x)) {
            if (blockStretchy(l, x)) continue;
            try f.child(x, .none);
            stretchSizes(&sizes, x);
            any = true;
        }
        // All of them stretchy: each to nothing first.
        if (!any) {
            c = firstInFlow(f.box);
            while (c) |x| : (c = nextInFlow(x)) {
                try f.child(x, .{ .block = .{ .ascent = 0, .descent = 0 } });
                stretchSizes(&sizes, x);
            }
        }
    }
    var row = Row{};
    var at: i32 = 0;
    var c = firstInFlow(f.box);
    while (c) |x| : (c = nextInFlow(x)) {
        const stretchy = blockStretchy(l, x);
        if (inherits_block and stretchy) {
            try f.child(x, target);
        } else if (inherits_inline and inlineStretchy(l, x)) {
            try f.child(x, target);
        } else if (own and stretchy) {
            try f.child(x, .{ .block = .{ .ascent = sizes[0], .descent = sizes[1] } });
        } else if (!own) {
            try f.child(x, .none);
        }
        var spaces: [2]i32 = .{ 0, 0 };
        if (add_space) {
            if (embellished(l, x)) |p| spaces = .{ p.lspace, p.rspace };
        }
        const m = f.metrics(x);
        at +|= m.m_start;
        row.baseline = @max(row.baseline, m.ascent);
        at +|= spaces[0];
        x.x = at;
        at +|= x.width +| m.m_end +| spaces[1];
        row.ascent = @max(row.ascent, m.ascent +| m.m_top);
        row.descent = @max(row.descent, x.height +| x.margin[bottom] -| m.ascent);
        row.width = @max(row.width, at);
    }
    return row;
}

fn stretchSizes(sizes: *[2]i32, c: *const Box) void {
    const ascent = baselineOf(c);
    sizes[0] = @max(sizes[0], ascent);
    sizes[1] = @max(sizes[1], c.height -| ascent);
}

/// The children `layOutRow` laid out put in place: the row's start `lx`
/// from the start of the box's lines, its baseline `baseline` down.
fn placeRow(f: *const Frame, lx: i32, baseline: i32) void {
    var c = firstInFlow(f.box);
    while (c) |x| : (c = nextInFlow(x)) f.put(x, lx +| x.x, baseline -| baselineOf(x));
}

/// A row's widths: its children's and their operators' spaces.
fn rowSizes(l: *Layout, box: *Box, add_space: bool) Error!Sizes {
    var s = Sizes{};
    var c = firstInFlow(box);
    while (c) |x| : (c = nextInFlow(x)) {
        const cs = try flow.contributionOf(l, x);
        s.min +|= cs.min;
        s.max +|= cs.max;
        if (add_space) {
            if (embellished(l, x)) |p| {
                s.min +|= p.lspace +| p.rspace;
                s.max +|= p.lspace +| p.rspace;
            }
        }
    }
    return .{ .min = @max(s.min, 0), .max = @max(s.max, 0) };
}

/// A row's box (Blink's `MathRowLayoutAlgorithm`): `<math
/// display="block">`'s in its middle.
fn rowBox(f: *Frame, target: Target) Error!Extent {
    const box = f.box;
    const row = try layOutRow(f, target, addsSpace(box));
    var centre: i32 = 0;
    const d = box.style.box.display;
    if (named(box, "math") and d.outside == .block and d.inside == .math) centre = @max(0, @divTrunc(box.width -| row.width, 2));
    placeRow(f, f.start +| centre, f.top +| row.baseline);
    return .{ .ascent = f.top +| row.baseline, .descent = row.height() -| row.baseline +| f.bottom };
}

/// An `<mtd>`'s cell: its children a row, at its top, put across as a
/// block is by its `text-align`'s `-webkit-` values (css.library 1.26
/// keeps them): in the middle of it for the sheet's `-webkit-center`, at
/// its left or right side for `-webkit-left` and `-webkit-right`, else
/// at its start - Chrome moves the row, a block, by those alone, not by
/// `left`, `right` or `center`; one wider than the cell at its start.
fn cell(f: *Frame) Error!Extent {
    const row = try layOutRow(f, .none, coreOfGroup(f.box) == null);
    const free = @max(0, f.avail -| row.width);
    // Across from its start, which is its right where it runs right to
    // left.
    const offset: i32 = switch (f.box.style.text.text_align) {
        .webkit_center => @divTrunc(free, 2),
        .webkit_left => if (f.rtl) free else 0,
        .webkit_right => if (f.rtl) 0 else free,
        else => 0,
    };
    placeRow(f, f.start +| offset, f.top +| row.baseline);
    return .{ .ascent = f.top +| row.baseline, .descent = row.height() -| row.baseline +| f.bottom };
}

// Tokens.

/// A token of text (Blink's `MathTokenLayoutAlgorithm`): as high as its
/// text's ink, its line's baseline at its top; an operator drawn at a
/// size of its own as `mo.zig` makes it (`MathOperatorLayoutAlgorithm`).
fn token(f: *Frame, target: Target) Error!Extent {
    const l = f.l;
    const box = f.box;
    const r = try line.layout(l, box, box.contentWidth(), f.inner);
    if (named(box, "mo")) {
        const props = operators.of(l, box, formOf(box));
        l.math_italic = .{ .box = box, .value = 0 };
        if (mo_mod.shapes(l, box, props)) {
            const op = try mo_mod.stretch(l, box, props, target, f.display());
            if (op.stretched) {
                l.math_italic.value = op.italic_correction;
                // Its text, which is not drawn, on its baseline.
                if (r.nonempty) shiftLines(box, op.ascent -| (f.top +| r.first_baseline));
                return .{ .ascent = op.ascent, .descent = op.descent };
            }
        }
    }
    // As high as its text's ink (`font.tokenInk`: Blink's
    // `ComputeInkMetrics`, of the text before `text-transform`, each
    // character in the font that has it), its line's baseline on it.
    const face = try l.face(box.style.font);
    const ink = try font.tokenInk(l, box, face) orelse seam.Fonts.Ink{};
    const ascent = f.top +| ink.ascent;
    if (r.nonempty) shiftLines(box, ascent -| (f.top +| r.first_baseline));
    return .{ .ascent = ascent, .descent = ink.descent +| f.bottom };
}

/// A token's lines moved down `dy`, its baselines as they are.
fn shiftLines(box: *Box, dy: i32) void {
    const first = box.first_baseline;
    const last = box.last_baseline;
    box.first_baseline = null;
    box.last_baseline = null;
    flow.shiftContent(box, dy);
    box.first_baseline = first;
    box.last_baseline = last;
}

fn tokenSizes(l: *Layout, box: *Box) Error!Sizes {
    if (named(box, "mo")) {
        const props = operators.of(l, box, formOf(box));
        if (mo_mod.shapes(l, box, props)) {
            const w = mo_mod.preferredWidth(l, box, props, box.style.text.math_style == .normal);
            return .{ .min = w, .max = w };
        }
    }
    return line.intrinsic(l, box);
}

// mspace and mpadded.

/// An `<mspace>` (Blink's `MathSpaceLayoutAlgorithm`): as high as its
/// style says (its `height` and `depth` are hints), its baseline its
/// `height` below its top.
fn space(f: *Frame) Extent {
    const h = lengthAttribute(f.l, f.box, "height", false) orelse 0;
    const ascent = f.top +| h;
    return .{ .ascent = ascent, .descent = f.top +| f.bottom -| ascent };
}

/// An `<mpadded>` (Blink's `MathPaddedLayoutAlgorithm`): its children a
/// row, its `height` above the baseline and its `depth` below it where
/// it gives them, the row moved right by its `lspace` and up by its
/// `voffset`. Its `width` is a hint.
fn padded(f: *Frame) Error!Extent {
    const l = f.l;
    const box = f.box;
    const row = try layOutRow(f, .none, coreOfGroup(box) == null);
    const content_ascent = row.baseline;
    const content_descent = row.height() -| row.baseline;
    const ascent = f.top +| (lengthAttribute(l, box, "height", false) orelse content_ascent);
    const descent = (lengthAttribute(l, box, "depth", false) orelse content_descent) +| f.bottom;
    const lspace = lengthAttribute(l, box, "lspace", false) orelse 0;
    const voffset = lengthAttribute(l, box, "voffset", true) orelse 0;
    placeRow(f, f.start +| @max(0, lspace), ascent -| voffset);
    return .{ .ascent = ascent, .descent = descent };
}

/// A length attribute as Chrome takes it for `<mspace>` and `<mpadded>`:
/// no percentage, and no length below 0 but where `negative`; null
/// where it is not given so.
fn lengthAttribute(l: *Layout, box: *const Box, name: []const u8, negative: bool) ?i32 {
    const node = box.node orelse return null;
    const size = operators.lengthOf(l, box, tree.attributeValue(node, name)) orelse return null;
    const v = switch (size) {
        .length => |v| v,
        else => return null,
    };
    if (v < 0 and !negative) return null;
    return v;
}

// Fractions.

/// An `<mfrac>` (Blink's `MathFractionLayoutAlgorithm`): its numerator
/// over its denominator about the math axis, a bar between them as thick
/// as its `linethickness` says - or, of none, stacked.
fn fraction(f: *Frame) Error!Extent {
    const box = f.box;
    const num = firstInFlow(box).?;
    const den = nextInFlow(num).?;
    try f.child(num, .none);
    try f.child(den, .none);
    const n = f.metrics(num);
    const d = f.metrics(den);
    const c = try f.constants();
    const display = f.display();
    const t = thicknessOf(f.l, box, c.fraction_rule_thickness);
    const axis = c.axis_height;
    var up: i32 = 0;
    var down: i32 = 0;
    if (t != 0) {
        up = @max(
            if (display) c.fraction_numerator_display_style_shift_up else c.fraction_numerator_shift_up,
            axis +| @divTrunc(t, 2) +| (if (display) c.fraction_num_display_style_gap_min else c.fraction_numerator_gap_min) +| n.descent,
        );
        down = @max(
            if (display) c.fraction_denominator_display_style_shift_down else c.fraction_denominator_shift_down,
            @divTrunc(t, 2) +| (if (display) c.fraction_denom_display_style_gap_min else c.fraction_denominator_gap_min) +| d.ascent -| axis,
        );
    } else {
        up = if (display) c.stack_top_display_style_shift_up else c.stack_top_shift_up;
        down = if (display) c.stack_bottom_display_style_shift_down else c.stack_bottom_shift_down;
        const gap_min = if (display) c.stack_display_style_gap_min else c.stack_gap_min;
        const gap = down -| d.ascent +| up -| n.descent;
        if (gap < gap_min) {
            const diff = gap_min -| gap;
            const delta = @divTrunc(diff, 2);
            up +|= delta;
            down +|= diff -| delta;
        }
    }
    const ascent = @max(0, @max(up +| n.ascent, d.ascent -| down)) +| f.top;
    const descent = @max(0, @max(n.descent -| up, down +| d.descent)) +| f.bottom;
    f.put(num, f.centred(num, n), n.m_top +| ascent -| up -| n.ascent);
    f.put(den, f.centred(den, d), d.m_top +| ascent +| down -| d.ascent);
    // The bar across its content box, its middle on the axis (Chrome's
    // `PaintFractionBar`; the paint snaps it as `PaintBar` does).
    if (t > 0) {
        const list = f.l.pool.alloc(marks.Mark, 1) orelse return error.OutOfMemory;
        const sides = box.border[left] +| box.padding[left];
        list[0] = .{ .rule = .{
            .x = sides,
            .y = onPage(ascent -| axis),
            .width = onPage(box.width -| sides -| box.border[right] -| box.padding[right]),
            .height = onPage(t),
        } };
        box.marks = list;
    }
    return .{ .ascent = ascent, .descent = descent };
}

/// A fraction's bar's thickness (Blink's `FractionLineThickness`): its
/// `linethickness`, a length or a percentage of `default`, else that;
/// never below 0.
fn thicknessOf(l: *Layout, box: *const Box, default: i32) i32 {
    const node = box.node orelse return default;
    const size = operators.lengthOf(l, box, tree.attributeValue(node, "linethickness")) orelse return @max(0, default);
    return @max(0, switch (size) {
        .length => |v| v,
        .percent => |p| flow.percentOf(p, default),
        .auto => default,
    });
}

fn widest(l: *Layout, box: *Box) Error!Sizes {
    var s = Sizes{};
    var c = firstInFlow(box);
    while (c) |x| : (c = nextInFlow(x)) {
        const cs = try flow.contributionOf(l, x);
        s.min = @max(s.min, cs.min);
        s.max = @max(s.max, cs.max);
    }
    return s;
}

// Radicals.

/// An `<msqrt>` - its children a row - or an `<mroot>` of a base and an
/// index (Blink's `MathRadicalLayoutAlgorithm`): the sign of a root as
/// tall as its base and the gap and bar over it, the base after the
/// sign as it is drawn, the index raised over the sign's start. The sign
/// and the bar are its marks.
fn radical(f: *Frame) Error!Extent {
    const l = f.l;
    const box = f.box;
    const has_index = box.math == .root;
    const c = try f.constants();
    const rule = c.radical_rule_thickness;
    const gap = if (f.display()) c.radical_display_style_vertical_gap else c.radical_vertical_gap;
    const extra = c.radical_extra_ascender;
    const raise_percent: i32 = if (has_index) c.radical_degree_bottom_raise_percent else 0;

    // The base: the first child, or the row of them all.
    var base: ?*Box = null;
    var index: ?*Box = null;
    var row = Row{};
    var base_ascent: i32 = 0;
    var base_descent: i32 = 0;
    var base_width: i32 = 0;
    var base_m = Metrics{};
    var base_baseline: i32 = 0;
    if (has_index) {
        base = firstInFlow(box).?;
        index = nextInFlow(base.?).?;
        try f.child(base.?, .none);
        base_m = f.metrics(base.?);
        base_ascent = base_m.ascent;
        base_descent = base_m.descent;
        base_width = base.?.width;
        base_baseline = baselineOf(base.?);
    } else {
        row = try layOutRow(f, .none, coreOfGroup(box) == null);
        base_ascent = row.baseline;
        base_descent = row.height() -| row.baseline;
        base_width = row.width;
        base_baseline = row.baseline;
    }
    var index_width: i32 = 0;
    var index_m = Metrics{};
    var kern_before: i32 = 0;
    var kern_after: i32 = 0;
    if (index) |x| {
        try f.child(x, .none);
        index_m = f.metrics(x);
        index_width = x.width +| index_m.m_start +| index_m.m_end;
        kern_before = @max(c.radical_kern_before_degree, 0);
        kern_after = @max(c.radical_kern_after_degree, 0 -| index_width);
    }

    // The sign, as tall as the base, the gap and the bar.
    const sign = try stretch_mod.radical(l, box, base_ascent +| base_descent +| gap +| rule);
    const advance: i32 = if (sign) |s| s.advance else 0;
    const sign_ascent: i32 = if (sign) |s| s.ascent else 0;
    const sign_size: i32 = if (sign) |s| s.ascent +| s.descent else 0;
    // The percentage a `LayoutUnit` (55% is 35/64), times the sign's
    // height.
    const raise_unit = @divTrunc(raise_percent *| seam.unit, 100);
    const raise = clamped(@divTrunc(@as(i64, raise_unit) * sign_size, seam.unit));

    var ascent = base_ascent +| gap +| rule +| extra;
    var descent = @max(base_descent, sign_size +| extra -| ascent);
    if (index != null) {
        const index_height = index_m.ascent +| index_m.descent;
        ascent = @max(ascent, raise +| index_height -| descent);
        descent = @max(descent, descent -| raise +| index_height);
    }
    ascent +|= f.top;

    const operator_offset = index_width +| kern_before +| kern_after;
    if (base) |b| {
        f.put(b, f.start +| advance +| operator_offset +| base_m.m_start, base_m.m_top -| base_ascent +| ascent);
    } else {
        placeRow(f, f.start +| advance, ascent);
    }
    if (index) |x| {
        f.put(x, f.start +| index_m.m_start +| kern_before, index_m.m_top +| ascent +| descent -| raise -| index_m.descent -| index_m.ascent);
    }

    // Its marks (Chrome's `PaintRadicalSymbol`): the sign from its
    // padding's left - its start where its lines run from the right -
    // its bar's top `gap` over the base's ascent (and its start margin,
    // as Blink adds it).
    if (sign) |s| {
        const block_offset = ascent -| gap -| (base_baseline +| base_m.m_start);
        const inline_offset = box.border[left] +| box.padding[left] +| operator_offset;
        const sign_x = if (f.rtl) box.width -| inline_offset -| advance else inline_offset;
        const sign_y = block_offset +| sign_ascent;
        const placed = l.pool.alloc(marks.Glyph, s.glyphs.len) orelse return error.OutOfMemory;
        for (s.glyphs, placed) |g, *p| p.* = .{ .id = g.id, .x = onPage(sign_x +| g.x), .y = onPage(sign_y +| g.y) };
        const count: usize = if (rule != 0) 2 else 1;
        const list = l.pool.alloc(marks.Mark, count) orelse return error.OutOfMemory;
        list[0] = .{ .glyphs = .{ .font = s.font, .size = s.font.size, .glyphs = placed } };
        if (rule != 0) {
            const bar_width = base_width +| base_m.m_start +| base_m.m_end;
            const bar_x = inline_offset +| advance;
            list[1] = .{ .rule = .{
                .x = onPage(if (f.rtl) box.width -| bar_x -| bar_width else bar_x),
                .y = onPage(block_offset),
                .width = onPage(bar_width),
                .height = onPage(rule),
            } };
        }
        box.marks = list;
    }
    return .{ .ascent = ascent, .descent = descent +| f.bottom };
}

fn radicalSizes(l: *Layout, box: *Box) Error!Sizes {
    var s = Sizes{};
    const has_index = box.math == .root;
    if (has_index) {
        const index = nextInFlow(firstInFlow(box).?).?;
        const c = try font.constantsOf(l, box.style.font);
        s.min +|= @max(0, c.radical_kern_before_degree);
        s.max +|= @max(0, c.radical_kern_before_degree);
        const is = try flow.contributionOf(l, index);
        s.min +|= is.min +| @max(0 -| is.min, c.radical_kern_after_degree);
        s.max +|= is.max +| @max(0 -| is.max, c.radical_kern_after_degree);
    }
    const sign = stretch_mod.radicalWidth(l, box);
    s.min +|= sign;
    s.max +|= sign;
    const bs = if (has_index) try flow.contributionOf(l, firstInFlow(box).?) else try rowSizes(l, box, coreOfGroup(box) == null);
    s.min +|= bs.min;
    s.max +|= bs.max;
    return s;
}

// Scripts.

/// A pair of scripts: a subscript (or what is under) and a superscript
/// (or what is over); either may be missing.
const Pair = struct {
    sub: ?*Box = null,
    sup: ?*Box = null,
};

/// The children of scripts: the base, the pairs - those after the base,
/// then from `first_pre` on those before it -, `<mprescripts>`.
const Gathered = struct {
    base: *Box,
    pairs: []Pair,
    first_pre: usize,
    prescripts: ?*Box = null,
};

fn gather(l: *Layout, box: *Box) Error!Gathered {
    const base = firstInFlow(box).?;
    const pairs = l.pool.alloc(Pair, inFlowCount(box) / 2 + 1) orelse return error.OutOfMemory;
    @memset(pairs, .{});
    var g = Gathered{ .base = base, .pairs = pairs[0..1], .first_pre = 0 };
    var even = true;
    var c = nextInFlow(base);
    while (c) |x| : (c = nextInFlow(x)) {
        switch (box.math) {
            .sub, .under => g.pairs[0].sub = x,
            .sup, .over => g.pairs[0].sup = x,
            .subsup, .underover => {
                if (g.pairs[0].sub == null) g.pairs[0].sub = x else g.pairs[0].sup = x;
            },
            else => {
                if (named(x, "mprescripts")) {
                    g.first_pre = g.pairs.len - 1;
                    g.prescripts = x;
                    continue;
                }
                const last = &g.pairs[g.pairs.len - 1];
                if (last.sub == null) last.sub = x else last.sup = x;
                even = !even;
                if (even) g.pairs = pairs[0 .. g.pairs.len + 1];
            },
        }
    }
    return g;
}

/// Scripts (Blink's `MathScriptsLayoutAlgorithm`): the subscripts
/// shifted down and the superscripts up from the base's baseline, by the
/// font's MATH constants, each pair a column after the base - before it,
/// those after `<mprescripts>` -, `SpaceAfterScript` after each.
fn scripts(f: *Frame) Error!Extent {
    const l = f.l;
    const box = f.box;
    const g = try gather(l, box);
    // Laid out as Blink does, the base last.
    if (g.prescripts) |p| try f.child(p, .none);
    for (g.pairs) |p| {
        if (p.sub) |x| try f.child(x, .none);
        if (p.sup) |x| try f.child(x, .none);
    }
    l.math_italic = .{};
    try f.child(g.base, .none);
    const base = f.metrics(g.base);
    const italic_laid = if (l.math_italic.box == g.base) l.math_italic.value else 0;

    const c = try f.constants();
    const compact = box.style.text.math_shift == .compact;
    const shift_up = if (compact) c.superscript_shift_up_cramped else c.superscript_shift_up;
    var sub_shift: i32 = 0;
    var sup_shift: i32 = 0;
    var top_reach: i32 = 0;
    var bottom_reach: i32 = 0;
    const kind = box.math;
    if (kind == .sub or kind == .subsup or kind == .multiscripts or kind == .under)
        sub_shift = @max(c.subscript_shift_down, base.descent +| c.subscript_baseline_drop_min);
    if (kind == .sup or kind == .subsup or kind == .multiscripts or kind == .over)
        sup_shift = @max(shift_up, base.ascent -| c.superscript_baseline_drop_max);
    switch (kind) {
        .sub, .under => {
            const s = f.metrics(g.pairs[0].sub.?);
            bottom_reach = s.descent;
            sub_shift = @max(sub_shift, s.ascent -| c.subscript_top_max);
        },
        .sup, .over => {
            const s = f.metrics(g.pairs[0].sup.?);
            top_reach = s.ascent;
            sup_shift = @max(sup_shift, c.superscript_bottom_min +| s.descent);
        },
        else => for (g.pairs) |p| {
            const sub_box = p.sub orelse continue;
            const sup_box = p.sup orelse continue;
            const sub = f.metrics(sub_box);
            const sup = f.metrics(sup_box);
            top_reach = @max(top_reach, sup.ascent);
            bottom_reach = @max(bottom_reach, sub.descent);
            var down = @max(c.subscript_shift_down, base.descent +| c.subscript_baseline_drop_min);
            down = @max(down, sub.ascent -| c.subscript_top_max);
            var up = @max(shift_up, base.ascent -| c.superscript_baseline_drop_max);
            up = @max(up, c.superscript_bottom_min +| sup.descent);
            var between = (down -| sub.ascent) +| (up -| sup.descent);
            if (between < c.sub_superscript_gap_min) {
                var delta = c.superscript_bottom_max_with_subscript -| (up -| sup.descent);
                if (delta > 0) {
                    delta = @min(delta, c.sub_superscript_gap_min -| between);
                    up +|= delta;
                    between +|= delta;
                }
                if (between < c.sub_superscript_gap_min) down +|= c.sub_superscript_gap_min -| between;
            }
            sub_shift = @max(sub_shift, down);
            sup_shift = @max(sup_shift, up);
        },
    }
    const ascent = @max(0, @max(base.ascent, top_reach +| sup_shift)) +| f.top;
    const descent = @max(0, @max(base.descent, bottom_reach +| sub_shift)) +| f.bottom;
    const italic = @min(base.width, italic_laid);
    const space_after = c.space_after_script;

    var at = f.start;
    const posts = if (g.prescripts != null) g.first_pre else g.pairs.len;
    if (g.prescripts != null) {
        for (g.pairs[g.first_pre..]) |p| {
            const sub_box = p.sub orelse continue;
            const sup_box = p.sup orelse continue;
            const sub = f.metrics(sub_box);
            const sup = f.metrics(sup_box);
            at +|= space_after +| @max(sub.width, sup.width);
            f.put(sub_box, at -| sub.width +| sub.m_start, ascent +| sub_shift -| sub.ascent +| sub.m_top);
            f.put(sup_box, at -| sup.width +| sup.m_start, ascent -| sup_shift -| sup.ascent +| sup.m_top);
        }
    }
    at +|= base.m_start;
    f.put(g.base, at, ascent -| base.ascent +| base.m_top);
    if (g.prescripts) |p| {
        const pm = f.metrics(p);
        f.put(p, at, ascent -| pm.ascent +| pm.m_top);
    }
    at +|= base.width +| base.m_end;
    for (g.pairs[0..posts]) |p| {
        if (p.sub == null and p.sup == null) continue;
        var widest_script: i32 = 0;
        if (p.sub) |x| {
            const s = f.metrics(x);
            f.put(x, @max(0, at +| s.m_start -| italic), ascent +| sub_shift -| s.ascent +| s.m_top);
            widest_script = s.width;
        }
        if (p.sup) |x| {
            const s = f.metrics(x);
            f.put(x, at +| s.m_start, ascent -| sup_shift -| s.ascent +| s.m_top);
            widest_script = @max(widest_script, s.width);
        }
        at +|= space_after +| widest_script;
    }
    return .{ .ascent = ascent, .descent = descent };
}

fn scriptsSizes(l: *Layout, box: *Box) Error!Sizes {
    const g = try gather(l, box);
    var s = try flow.contributionOf(l, g.base);
    const space_after = (try font.constantsOf(l, box.style.font)).space_after_script;
    switch (box.math) {
        .sub, .sup, .under, .over => {
            const p = g.pairs[0];
            const cs = try flow.contributionOf(l, (p.sub orelse p.sup).?);
            s.min +|= cs.min +| space_after;
            s.max +|= cs.max +| space_after;
        },
        else => {
            // Blink's pair size is never reset: each pair adds the widest
            // of those before it too.
            var pair = Sizes{};
            for (g.pairs) |p| {
                const sub = p.sub orelse continue;
                const sub_s = try flow.contributionOf(l, sub);
                pair.min = @max(pair.min, sub_s.min);
                pair.max = @max(pair.max, sub_s.max);
                const sup = p.sup orelse continue;
                const sup_s = try flow.contributionOf(l, sup);
                pair.min = @max(pair.min, sup_s.min);
                pair.max = @max(pair.max, sup_s.max);
                s.min +|= pair.min +| space_after;
                s.max +|= pair.max +| space_after;
            }
        },
    }
    return s;
}

// Under and over.

/// `<munder>`, `<mover>`, `<munderover>` (Blink's
/// `MathUnderOverLayoutAlgorithm`): what is over above the base and what
/// is under below it, each across the middle; those stretchy across as
/// wide as the widest of the rest.
fn underOver(f: *Frame, target: Target) Error!Extent {
    const l = f.l;
    const box = f.box;
    const base = firstInFlow(box).?;
    var under: ?*Box = null;
    var over: ?*Box = null;
    const second = nextInFlow(base).?;
    switch (box.math) {
        .under => under = second,
        .over => over = second,
        else => {
            under = second;
            over = nextInFlow(second).?;
        },
    }
    const props = embellished(l, base);
    const large = if (props) |p| p.largeop else false;
    const across = if (props) |p| p.stretchy and !p.vertical else false;
    const inherits_block = target == .block;
    const inherits_inline = !inherits_block and target == .inline_size;
    const c = try f.constants();
    const p = parametersOf(c, large, across);

    // What those stretchy across stretch to: the widest of the rest.
    var widest_box: i32 = 0;
    var laid: [3]bool = .{ false, false, false };
    const children = [3]?*Box{ base, second, if (box.math == .underover) over else null };
    var any = false;
    for (children, 0..) |maybe, i| {
        const x = maybe orelse continue;
        if (inlineStretchy(l, x)) continue;
        try f.child(x, .none);
        laid[i] = true;
        widest_box = @max(widest_box, x.width);
        any = true;
    }
    if (!any) {
        for (children) |maybe| {
            const x = maybe orelse continue;
            if (x == base and (inherits_block or inherits_inline)) continue;
            try f.child(x, .{ .inline_size = 0 });
            widest_box = @max(widest_box, x.width);
        }
    }
    // Each laid out as it is to be: the base stretched as the box is,
    // where it may be.
    for (children, 0..) |maybe, i| {
        const x = maybe orelse continue;
        var t: Target = .none;
        if (x == base and inherits_block and blockStretchy(l, x)) {
            t = target;
        } else if (x == base and inherits_inline and inlineStretchy(l, x)) {
            t = target;
        } else if ((x != base or !(inherits_block or inherits_inline)) and inlineStretchy(l, x)) {
            t = .{ .inline_size = widest_box };
        }
        if (t == .none and laid[i]) continue;
        try f.child(x, t);
    }

    const base_baseline = baselineOf(base);
    var ascent: i32 = 0;
    if (over) |o| {
        const m = f.metrics(o);
        ascent +|= p.over_extra_ascender +| m.m_top;
        f.put(o, f.centred(o, m), f.top +| ascent);
        if (p.bar_fallback) {
            ascent +|= o.height;
            if (accentOf(box, "accent")) {
                if (base_baseline < p.accent_base_height) ascent +|= p.accent_base_height -| base_baseline;
            } else {
                ascent +|= p.over_gap_min;
            }
        } else {
            ascent +|= @max(o.height +| p.over_gap_min, baselineOf(o) +| p.over_shift_min);
        }
        ascent +|= o.margin[bottom];
    }
    const bm = f.metrics(base);
    ascent +|= bm.m_top;
    f.put(base, f.centred(base, bm), f.top +| ascent);
    ascent +|= base_baseline;
    ascent = @max(0, ascent) +| f.top;
    var descent = base.height -| base_baseline +| base.margin[bottom];
    if (under) |u| {
        const m = f.metrics(u);
        descent +|= m.m_top;
        if (p.bar_fallback) {
            if (!accentOf(box, "accentunder")) descent +|= p.under_gap_min;
        } else {
            descent +|= @max(p.under_gap_min, p.under_shift_min -| baselineOf(u));
        }
        f.put(u, f.centred(u, m), ascent +| descent);
        descent +|= u.height +| p.under_extra_descender +| u.margin[bottom];
    }
    descent = @max(0, descent) +| f.bottom;
    return .{ .ascent = ascent, .descent = descent };
}

/// The gaps and shifts of under and over (Blink's
/// `GetUnderOverVerticalParameters`): a large operator's limits', those
/// of a stack over an operator stretched across, else the bars' -
/// Chrome's fallback, accents set on the base's ascent.
const UnderOverParameters = struct {
    bar_fallback: bool = false,
    under_gap_min: i32 = 0,
    over_gap_min: i32 = 0,
    under_shift_min: i32 = 0,
    over_shift_min: i32 = 0,
    under_extra_descender: i32 = 0,
    over_extra_ascender: i32 = 0,
    accent_base_height: i32 = 0,
};

fn parametersOf(c: font.Constants, large: bool, across: bool) UnderOverParameters {
    if (large) return .{
        .under_gap_min = c.lower_limit_gap_min,
        .over_gap_min = c.upper_limit_gap_min,
        .under_shift_min = c.lower_limit_baseline_drop_min,
        .over_shift_min = c.upper_limit_baseline_rise_min,
    };
    if (across) return .{
        .under_gap_min = c.stretch_stack_gap_below_min,
        .over_gap_min = c.stretch_stack_gap_above_min,
        .under_shift_min = c.stretch_stack_bottom_shift_down,
        .over_shift_min = c.stretch_stack_top_shift_up,
    };
    return .{
        .bar_fallback = true,
        .under_gap_min = c.underbar_vertical_gap,
        .over_gap_min = c.overbar_vertical_gap,
        .under_extra_descender = c.underbar_extra_descender,
        .over_extra_ascender = c.overbar_extra_ascender,
        .accent_base_height = c.accent_base_height,
    };
}

/// An `accent` or `accentunder` attribute of `true`, in any case - the
/// element's own; an operator's `accent` is not taken.
fn accentOf(box: *const Box, name: []const u8) bool {
    const node = box.node orelse return false;
    const v = tree.attributeValue(node, name) orelse return false;
    return std.ascii.eqlIgnoreCase(v, "true");
}
