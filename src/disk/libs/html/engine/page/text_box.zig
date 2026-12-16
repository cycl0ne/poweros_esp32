// SPDX-License-Identifier: MIT
//! `text-box-trim` at a column break (CSS Inline 3 §4.1, css.library
//! 1.41; since 1.71), as Chrome 159 trims lines in a multi-column
//! container: the line a column begins with trimmed at its block-start
//! side, the one it ends with at its block-end side, to their root inline
//! box's `text-box-edge` - where the container trims that side itself
//! (each column a fragment of its flow), or where a block they are in
//! does and clones its decorations at a break (`box-decoration-break:
//! clone`). A block's first and last formatted lines - the flow's
//! first and last - are trimmed as it is laid out (`flow.zig`'s
//! `trimOf`, `line.zig`'s `trimEnds`); this is what the breaks
//! `columns.zig` takes add: where a column ends - the line before
//! ending higher (`endCut`) - and where what follows it goes - the line
//! after higher (`startCut`).

const css = @import("sdk").css;
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const line = @import("line.zig");

const Box = box_mod.Box;
const Layout = flow.Layout;
const top = box_mod.top;
const bottom = box_mod.bottom;

/// Which sides of the lines of `holder` are trimmed at a column break:
/// `start` the line after one, `end` the line before.
pub const Sides = struct { start: bool = false, end: bool = false };

/// The sides of `holder`'s lines trimmed at a break of the multi-column
/// container it is in, as Chrome 159 trims them: each side by the
/// nearest block from `holder` up that trims it itself - where it clones
/// its decorations at a break (`box-decoration-break: clone`), at each
/// of its fragments' ends; where it slices them, at its first start and
/// its last end alone, as it is laid out, at no break -, or else by the
/// container's own `text-box-trim`, each column a fragment of its flow.
/// None out of a container, in a block set across (whose lines
/// `line.zig` trims as they are), or with styles that keep no
/// `text-box-trim`.
pub fn sidesOf(l: *const Layout, holder: *const Box) Sides {
    if (!l.text_box or holder.frame.vertical()) return .{};
    var start: ?bool = null;
    var end: ?bool = null;
    var at: ?*const Box = holder;
    while (at) |b| : (at = b.parent) {
        const own = if (b.flags.anonymous) css.TextBoxTrim.none else b.style.layout.text_box_trim;
        const own_start = own == .trim_start or own == .trim_both;
        const own_end = own == .trim_end or own == .trim_both;
        if (b.flags.multicol) return .{
            .start = start orelse own_start,
            .end = end orelse own_end,
        };
        const clone = b.style.columns.decoration_clone;
        if (own_start and start == null) start = clone;
        if (own_end and end == null) end = clone;
    }
    return .{};
}

/// How far the edges `text-box-edge` sets for `holder`'s lines are from
/// their baseline, over and under (`line.edgesOf`); null where its font
/// cannot be had.
fn edgesOf(l: *Layout, holder: *const Box) ?[2]i32 {
    const face = l.face(holder.style.font) catch return null;
    const m = &face.metrics;
    return line.edgesOf(holder.style.text.text_box_edge, m, m.ascent, m.descent, false);
}

/// How much higher the line `ln` of `holder` ends where a column ends
/// after it: from its bottom up to its trimmed end; 0 where it is not
/// trimmed there.
pub fn endCutOf(l: *Layout, holder: *const Box, ln: box_mod.Line) i32 {
    return cutAt(ln, endEdgeOf(l, holder));
}

/// How far under their baseline the lines of `holder` end trimmed where
/// a column ends after one (`endCutOf`); null where they are not trimmed
/// there. Asked once for all a block's lines (1.71's review).
pub fn endEdgeOf(l: *Layout, holder: *const Box) ?i32 {
    if (!sidesOf(l, holder).end) return null;
    const e = edgesOf(l, holder) orelse return null;
    return e[1];
}

/// How much higher the line `ln` ends trimmed `edge` under its baseline
/// (`endEdgeOf`); 0 for none.
pub fn cutAt(ln: box_mod.Line, edge: ?i32) i32 {
    const e = edge orelse return 0;
    return ln.height -| (ln.baseline +| e);
}

/// How much higher the column a break ends - after `a` - ends: as much
/// as its last line is trimmed at its end there (`endCutOf`), where that
/// line ends where it does but for the borders and paddings of the
/// blocks it is in below it (`lastLineOf`); 0 for none.
pub fn endCut(l: *Layout, a: *Box) i32 {
    if (!l.text_box) return 0;
    const found = lastLineOf(a) orelse return 0;
    return @max(0, endCutOf(l, found.holder, found.holder.lines.?.lines[found.index]));
}

/// The last line of `a` - in the last block in its flow, and so on -
/// where it ends where `a` does but for the borders and paddings of the
/// blocks it is in below it - no room, nor a block whose height is given,
/// which is broken below the line trimmed (`columns.zig`'s `collect`) -,
/// as Chrome 159 trims the line a column ends with above them (1.71's
/// review; `endCut`).
fn lastLineOf(a: *Box) ?Found {
    var b = a;
    var by: i32 = 0;
    var below: i32 = 0;
    while (true) {
        if (b.out != .none or b.flags.replaced or heightGiven(b)) return null;
        below +|= b.border[bottom] +| b.padding[bottom];
        if (b.lines) |ls| {
            var k = ls.lines.len;
            while (k > 0) {
                k -= 1;
                const ln = ls.lines[k];
                if (ln.height <= 0) continue;
                if (by +| b.border[top] +| b.padding[top] +| ln.top +| ln.height +| below != a.height) return null;
                return .{ .holder = b, .index = k };
            }
            return null;
        }
        var last: ?*Box = null;
        var c = b.first;
        while (c) |ch| : (c = ch.next) {
            if (ch.kind == .block and ch.out == .none) last = ch;
        }
        const next = last orelse return null;
        by +|= next.y;
        b = next;
    }
}

/// The block a column of the multi-column container `container` ends
/// right after, `end` down its flow, at its last line trimmed at its end
/// there (`endCut`), where it ends past the column's end, `limit`: that
/// line's box less high by as much - what it holds where it is -, and the
/// blocks it ends with - but one whose height is given -, as Chrome 159
/// makes the piece of a block a column ends after end at its last line
/// trimmed where that line fits the column trimmed alone; not one that
/// fits it as it is (1.71's review).
pub fn trimAtEnd(l: *Layout, container: *Box, end: i32, limit: i32) void {
    if (!l.text_box) return;
    var b = container;
    var by: i32 = 0;
    while (b.lines == null) {
        var into: ?*Box = null;
        var c = b.first;
        while (c) |ch| : (c = ch.next) {
            if (ch.kind != .block or ch.out != .none) continue;
            const cy = by +| ch.y;
            if (cy < end and end <= cy +| ch.height) {
                into = ch;
                break;
            }
        }
        const a = into orelse return;
        by +|= a.y;
        if (lastLineOf(a)) |found| {
            const ln = &found.holder.lines.?.lines[found.index];
            const cut = endCutOf(l, found.holder, ln.*);
            if (cut > 0 and by +| a.height -| cut == end) {
                if (by +| a.height <= limit) return;
                ln.height -|= cut;
                var at: *Box = found.holder;
                while (true) {
                    // Its last layout not given again (`columns.zig`'s
                    // `changed`).
                    if (at.laid) |was| was.valid = false;
                    at.height -|= cut;
                    if (at == a) break;
                    at = at.parent orelse break;
                }
                return;
            }
        }
        b = a;
    }
}

/// Whether the height of `b` is given by its style - not an anonymous
/// block's, which has its parent's style -: not made less high for a line
/// trimmed in it (`trimAtStart`, `lastLineOf`).
pub fn heightGiven(b: *const Box) bool {
    return !b.flags.anonymous and b.style.box.height.kind != .auto;
}

/// A line of the flow of the multi-column container `container` that
/// begins `y` down its border box, in a block that begins above it - one
/// after another of that block's lines -: that block, and the line's
/// index.
const Found = struct { holder: *Box, index: usize };

fn lineAt(container: *Box, y: i32) ?Found {
    var b = container;
    var by: i32 = 0;
    while (true) {
        if (b.lines) |ls| {
            const cy = by +| b.border[top] +| b.padding[top];
            var after_one = false;
            for (ls.lines, 0..) |ln, k| {
                if (ln.height <= 0) continue;
                const at = cy +| ln.top;
                if (at > y) return null;
                if (at == y) return if (after_one) .{ .holder = b, .index = k } else null;
                after_one = true;
            }
            return null;
        }
        var into: ?*Box = null;
        var c = b.first;
        while (c) |ch| : (c = ch.next) {
            if (ch.kind != .block or ch.out != .none) continue;
            const cy = by +| ch.y;
            if (cy < y and y < cy +| ch.height) {
                into = ch;
                break;
            }
        }
        const next = into orelse return null;
        by +|= next.y;
        b = next;
    }
}

/// How much higher what follows a break at `y` down the flow of the
/// multi-column container `container` goes, the next column beginning
/// with it: as much as the line that begins at `y` is trimmed at its
/// start there (`lineAt`); 0 where none does, or it is not trimmed.
/// Where it is, the line is trimmed once moved (`trimMoved`).
pub fn startCut(l: *Layout, container: *Box, y: i32) i32 {
    if (!l.text_box) return 0;
    const found = lineAt(container, y) orelse return 0;
    if (!sidesOf(l, found.holder).start) return 0;
    const e = edgesOf(l, found.holder) orelse return 0;
    const ln = found.holder.lines.?.lines[found.index];
    return ln.baseline -| e[0];
}

/// Where the next column begins in the flow, the break's `start` and the
/// line there trimmed by `cut` (`startCut`): where it would (`held`),
/// what follows moved down to the line's trimmed top there; or, where
/// that is below the trimmed top - the column before ending higher at
/// its own trimmed line -, at that top, nothing moved up.
pub fn columnStart(held: i32, start: i32, cut: i32) i32 {
    if (cut == 0 or held -| cut >= start) return held;
    return start +| cut;
}

/// The first line of the flow of the multi-column container `container`
/// at or below `y` down its border box, where a column begins - nothing
/// but margins, borders and paddings above it in the column, no block
/// without lines -: its block, and the line's index.
fn firstLineBelow(container: *Box, y: i32) ?Found {
    var b = container;
    var by: i32 = 0;
    while (true) {
        if (b.lines) |ls| {
            const cy = by +| b.border[top] +| b.padding[top];
            for (ls.lines, 0..) |ln, k| {
                if (ln.height <= 0 or cy +| ln.top < y) continue;
                return .{ .holder = b, .index = k };
            }
            return null;
        }
        if (b != container and (b.flags.replaced or b.flags.multicol or b.part != .none or box_mod.holdsItems(b) or b.field != .none)) return null;
        var into: ?*Box = null;
        var c = b.first;
        while (c) |ch| : (c = ch.next) {
            if (ch.kind != .block or ch.out != .none or ch.height <= 0) continue;
            if (by +| ch.y +| ch.height <= y) continue;
            into = ch;
            break;
        }
        const next = into orelse return null;
        by +|= next.y;
        b = next;
    }
}

/// The first line of a column of the multi-column container `container`
/// that begins `y` down its flow after a break before a block - that
/// block's first line, or one in a block it begins, whatever margins,
/// borders and paddings are above it - trimmed at its start where the
/// container trims its start, each column a fragment of its flow, as
/// Chrome 159 trims it: its line box less high, what it holds higher by
/// as much, as its lines after it are, the blocks it is in - but one
/// whose height is given - less high, and what follows each in the flow
/// higher. How much; 0 where nothing is trimmed, or the line was as its
/// block was laid out (`flow.zig`'s `trimOf`), or after one of its
/// block's lines (`startCut`). Since 1.71's review.
pub fn trimAtStart(l: *Layout, container: *Box, y: i32) i32 {
    if (!l.text_box or container.frame.vertical()) return 0;
    const own = container.style.layout.text_box_trim;
    if (own != .trim_start and own != .trim_both) return 0;
    const found = firstLineBelow(container, y) orelse return 0;
    if (!sidesOf(l, found.holder).start) return 0;
    const e = edgesOf(l, found.holder) orelse return 0;
    const ls = found.holder.lines.?;
    const ln = &ls.lines[found.index];
    const cut = ln.baseline -| e[0];
    if (cut <= 0) return 0;
    ln.height -|= cut;
    ln.baseline -|= cut;
    for (ls.fragments[ln.first..][0..ln.count]) |*f| {
        if (f.kind != .out) f.y -|= cut;
    }
    for (ls.lines[found.index + 1 ..]) |*after| after.top -|= cut;
    var b: *Box = found.holder;
    while (b != container) {
        // Its last layout not given again (`columns.zig`'s `changed`).
        if (b.laid) |was| was.valid = false;
        if (!b.flags.anonymous and b.style.box.height.kind != .auto) break;
        b.height -|= cut;
        var sibling = b.next;
        while (sibling) |n| : (sibling = n.next) {
            if (n.kind == .block and !n.out.absolutely()) n.y -|= cut;
        }
        b = b.parent orelse break;
    }
    return cut;
}

/// The line `startCut` measured, moved to `y` down the flow, trimmed by
/// `cut` at its start: its line box beginning so much lower - in the
/// column it begins -, what it holds where it is.
pub fn trimMoved(container: *Box, y: i32, cut: i32) void {
    if (cut == 0) return;
    const found = lineAt(container, y) orelse return;
    const ls = found.holder.lines.?;
    const ln = &ls.lines[found.index];
    ln.top +|= cut;
    ln.height -|= cut;
    ln.baseline -|= cut;
    for (ls.fragments[ln.first..][0..ln.count]) |*f| {
        if (f.kind != .out) f.y -|= cut;
    }
}
