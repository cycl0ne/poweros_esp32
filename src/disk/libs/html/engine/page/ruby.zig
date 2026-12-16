// SPDX-License-Identifier: MIT
//! Ruby (CSS Ruby 1), laid out across, in horizontal lines, since 1.27,
//! and down columns, in vertical ones, since 1.39.
//!
//! **The boxes** (`form`, CSS Ruby 1's 2): a ruby container's children -
//! an inline `ruby`'s or a `block ruby`'s - are put in pairs once the
//! builder leaves it, by their display roles. Since 1.64 the sheets give
//! `ruby-text` alone, as Chrome 159's own does (`ruby > rt`) and as it
//! reads a page's (css.library 1.35): an `rb`, an `rbc` and an `rtc` are
//! inline content - a run of `rb`s one base an `rt` after it spans, an
//! `rtc`'s `rt`s text of the ruby's size -, and the roles of bases and
//! of their and the annotations' containers below no display a sheet
//! gives. A run of bases - each of the role, or a run of other
//! content, an anonymous base; a base container is looked through - and
//! the annotations after them - a run of `rt`s, or an annotation
//! container - make a segment, and in each segment the annotations of
//! each level pair with the bases in order; a container with no `rt` in
//! it spans them all. White
//! space at the ends of the ruby, of its bases and of its annotations,
//! and between annotations, goes; white space between segments and
//! between bases stays between the pairs. Each base that has an
//! annotation goes into a ruby column (`Flags.ruby_column`) with its
//! annotations: an anonymous inline box in the ruby's style, the base's
//! boxes first and the annotations after them, each an atomic box of its
//! own (`Flags.ruby_annotation`); an annotation with no base left for it
//! gets a column with an empty base, and a base without one stays what
//! it was, inline content of the line. A spanning annotation goes into a
//! column around its whole segment. In a ruby a block is an inline block
//! (`inContext`, 2.1), and an `rt` or an `rtc` out of a ruby gets an
//! anonymous one of its own (`adopt`, 2.2).
//!
//! **On the line** (the hooks `line.zig` marks "Ruby"): a column is an
//! inline box whose content, the base, is laid out with the line's -
//! broken where Unicode's rules break it, reordered by the bidirectional
//! algorithm, justified, measured and drawn as any text of the line -;
//! its annotations are laid out apart, each as wide as its content, and
//! take no room along the line and no place in its text. No line breaks
//! inside a column (`fit`); one may between columns, where the ruby
//! wraps, though its `rb`s do not (`line.zig`'s `wrapsBetween`), and a
//! ruby's text keeps no line feed - and a `<br>` in it is a space, as
//! Blink makes one (since 1.64; nothing from 1.39) (`suppressBreaks`).
//! For the least width of a block, as Chrome 159 measures it, no line
//! breaks before a ruby right after text, nor after one without an
//! annotation before text (`gluedForLeast`, since 1.64). Where an
//! annotation is wider than its base, the column takes its width: the
//! room left is shared out as the base's `ruby-align` says (`shares`) -
//! at the ends, and between its
//! characters for `space-around` and `space-between`, where a line of
//! `text-align: justify` would widen it: after a space, beside a CJK
//! character - and the annotation hangs over what is beside it as Blink
//! has it, its `ruby-overhang` says how (`fit`): for `auto` over text
//! beside it of the ruby's size or less, at most half its font's size
//! and half that text, and not over another column; for `spaces`
//! (since 1.65) over the white space beside it and the blank half of a
//! fullwidth bracket past it - over kept tabs too since 1.67, as wide as
//! they are where they stand, which the line's walk sets as it comes to
//! the column (`line.zig`'s `Pen`) -; for neither further than Blink's inset of
//! the base, and not at all for `space-between` (since 1.65; before,
//! as far as that end's share of the room and the text beside it).
//! Where the base is wider, the annotation takes the
//! column's width, its content set in it as its own `ruby-align` says
//! (`place`). An annotation sits on the base (`vertical`): over the
//! content areas of its base, the ruby's own font among them, and over
//! the annotations before it - those of a ruby in the base too -, or
//! under them for `ruby-position: under`; the line grows where the
//! annotations reach past its half-leading. Over or under inline blocks
//! of the base at the line's top or bottom, it goes there with them, the
//! one set apart from the other (`setApart`). Since 1.39 the annotations
//! on one side are stacked out from the base in their levels' order
//! (`Flags.ruby_level`), a spanning one among those of the bases it
//! spans, those of later levels moved out past it (`stackOutside`), and
//! those of one level in a ruby's columns are flush, as one row
//! (`alignLevel`); the emphasis marks of a base go past its annotations
//! on their side, the line grown for them (`growForMarks`, `reach`).
//!
//! **Down a column** (since 1.39): a vertical line is laid out turned,
//! as any (`frame.zig`), its over side the right in `vertical-rl` and
//! `vertical-lr` alike - the left in `sideways-lr` -, so an annotation
//! goes right of its base, or left for `under`, as long as the column
//! its `ruby-align` and overhang make, and the line widens for it; its
//! text, of the ruby's writing mode, is set down its own column as any
//! (C2). Since 1.64 the annotations of a column's line share rows as
//! across (`line.zig`'s `annotationRows`), each as wide as its font's
//! line split about its central baseline (`toContentArea`).
//!
//! **`inter-character`** (since 1.39, CSS Ruby 1's 3.2) in a horizontal
//! ruby: the annotation is an inline block of its own (`makeInter`,
//! `Flags.ruby_inter`) set down a column, `vertical-rl`, right of its
//! base on the line - taking room there, no line broken before it -,
//! its middle on the base's content box's, or its top on its top for
//! `ruby-align: start` (`interVertical`). In a vertical one it is over.
//!
//! An annotation is painted, hit - before the base's text under it,
//! across and down a column - and given in the page's text as the
//! inline block it is, after its base; since 1.39 it is not transformed
//! (`paint.zig`), and one on a line past the first is drawn out of the
//! first line's style (`offFirstLine`).
//!
//! No forced break is left inside a column to cut it: a ruby's line
//! feeds are suppressed, its `<br>`s made spaces.
//!
//! Not yet: `ruby-merge` (the plan's row 17 left it out).

const std = @import("std");
const css = @import("sdk").css;
const utf8 = @import("sdk").utility.utf8;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Pool = memory_mod.Pool;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const line = @import("line.zig");
const emphasis = @import("emphasis.zig");
const frame_mod = @import("frame.zig");
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;

const Box = box_mod.Box;
const Item = box_mod.Item;
const Fragment = box_mod.Fragment;
const Layout = flow.Layout;
const Error = memory_mod.Error;
const left = box_mod.left;
const right = box_mod.right;

// --- the boxes -----------------------------------------------------------------

/// A ruby container: the box of `display: ruby` or `block ruby`.
pub fn isContainer(box: *const Box) bool {
    const d = box.style.box.display;
    if (d.internal != .none or d.inside != .ruby or box.flags.anonymous) return false;
    if (box.kind != .@"inline" and box.kind != .block) return false;
    return box.part == .none and box.field == .none and !box.flags.replaced;
}

/// Whether what goes into `box` is in a ruby's context, where a block is
/// an inline block (CSS Ruby 1's 2.1): a ruby container, a base, an
/// annotation or a container of either - or an inline box in one, as
/// the browsers inlinify through them.
pub fn inContext(box: *const Box) bool {
    var at: ?*const Box = box;
    while (at) |b| : (at = b.parent) {
        if (isContainer(b)) return true;
        if (b.kind != .@"inline") return false;
        if (!b.flags.anonymous and isInternal(b.style.box.display)) return true;
    }
    return false;
}

fn isInternal(d: css.Display) bool {
    return switch (d.internal) {
        .ruby_base, .ruby_text, .ruby_base_container, .ruby_text_container => true,
        else => false,
    };
}

/// Whether `box`, just left, is a base, an annotation or a container of
/// either out of its place (CSS Ruby 1's 2.2): its parent no ruby
/// container - nor a base container in one -, and for an annotation no
/// annotation container either. Its parent gets an anonymous ruby
/// around it as it is left (`adopt`).
pub fn isOrphan(box: *const Box) bool {
    if (box.kind != .@"inline" or box.flags.anonymous) return false;
    const internal = box.style.box.display.internal;
    if (!isInternal(box.style.box.display)) return false;
    var parent = box.parent orelse return false;
    if (parent.kind == .@"inline" and !parent.flags.anonymous) {
        const of = parent.style.box.display.internal;
        if (internal == .ruby_text and of == .ruby_text_container) return false;
        if (of == .ruby_base_container and internal != .ruby_base_container) parent = parent.parent orelse return true;
    }
    return !isContainer(parent);
}

/// What a ruby container's child is to its pairs.
const Role = enum { other, space, base, bases, annotation, annotations };

fn roleOf(box: *const Box) Role {
    if (box.kind == .text) return if (isCollapsibleSpace(box)) .space else .other;
    if (box.kind != .@"inline" or box.flags.anonymous or box.out != .none) return .other;
    return switch (box.style.box.display.internal) {
        .ruby_base => .base,
        .ruby_base_container => .bases,
        .ruby_text => .annotation,
        .ruby_text_container => .annotations,
        else => .other,
    };
}

/// A text of white space alone that collapses.
fn isCollapsibleSpace(box: *const Box) bool {
    return box.style.text.white_space_collapse == .collapse and isSpaceText(box);
}

/// A text of white space alone.
fn isSpaceText(box: *const Box) bool {
    if (box.kind != .text or box.pseudo != .none) return false;
    for (box.text[box.text_from..]) |c| switch (c) {
        ' ', '\t', '\n', '\r', '\x0C' => {},
        else => return false,
    };
    return true;
}

/// A base of a segment: a run of the ruby's children; white space
/// between two bases is one too, but pairs with nothing.
const Base = struct { first: u32, end: u32, paired: bool = true };

/// A level of a segment's annotations: an `rtc`, or a run of `rt`s - the
/// children from `first` to `end`, the white space among them dropped.
const Level = struct { container: ?*Box = null, first: u32 = 0, end: u32 = 0 };

/// A ruby's segments formed, as the builder leaves its container
/// `ruby`: its children put in pairs, each in a column, in its place.
pub fn form(memory: Memory, pool: *Pool, ruby: *Box) Error!void {
    var f = Former{ .memory = memory, .pool = pool, .holder = ruby };
    defer f.deinit();
    try f.pair();
}

/// The bases, annotations and containers of either out of their place
/// among `parent`'s children (`isOrphan`): each run of them, with the
/// white space between, in an anonymous ruby of `parent`'s style, put
/// in pairs, as CSS Ruby 1's 2.2 makes it.
pub fn adopt(memory: Memory, pool: *Pool, parent: *Box) Error!void {
    var at = parent.first;
    while (at) |first| {
        if (!isLost(first)) {
            at = first.next;
            continue;
        }
        // The run: to its last box of ruby, past white space between.
        var last = first;
        var scan = first.next;
        while (scan) |x| : (scan = x.next) {
            if (isLost(x)) {
                last = x;
            } else if (!isSpaceText(x)) break;
        }
        const after = last.next;
        var before: ?*Box = null;
        if (parent.first != first) {
            var p = parent.first;
            while (p) |x| : (p = x.next) {
                if (x.next == first) {
                    before = x;
                    break;
                }
            }
        }
        const ruby = pool.create(Box) orelse return error.OutOfMemory;
        ruby.* = .{ .kind = .@"inline", .style = parent.style, .flags = .{ .anonymous = true } };
        var move: ?*Box = first;
        while (move) |x| {
            move = if (x == last) null else x.next;
            ruby.append(x);
        }
        ruby.parent = parent;
        ruby.next = after;
        if (before) |b| b.next = ruby else parent.first = ruby;
        if (after == null) parent.last = ruby;
        var f = Former{ .memory = memory, .pool = pool, .holder = ruby };
        defer f.deinit();
        try f.pair();
        at = after;
    }
}

/// A box of ruby out of its place among its parent's children.
fn isLost(box: *const Box) bool {
    return switch (roleOf(box)) {
        .base, .bases, .annotation, .annotations => isOrphan(box),
        else => false,
    };
}

const Former = struct {
    memory: Memory,
    pool: *Pool,
    /// The ruby container whose children are put in pairs.
    holder: *Box,
    /// Its children, an `rbc`'s in its place.
    kids: List(*Box) = .{},
    bases: List(Base) = .{},
    levels: List(Level) = .{},
    /// What the holder holds once its pairs are made, in order.
    out: List(*Box) = .{},
    /// The annotations of a segment's levels, level by level, and where
    /// each level's begin; and those that span it.
    annotations: List(*Box) = .{},
    level_starts: List(u32) = .{},
    spanning: List(*Box) = .{},
    segment: List(*Box) = .{},

    fn deinit(f: *Former) void {
        const m = f.memory;
        f.kids.deinit(m);
        f.bases.deinit(m);
        f.levels.deinit(m);
        f.out.deinit(m);
        f.annotations.deinit(m);
        f.level_starts.deinit(m);
        f.spanning.deinit(m);
        f.segment.deinit(m);
    }

    fn pair(f: *Former) Error!void {
        const m = f.memory;
        try suppressBreaks(f.pool, f.holder);
        var at = f.holder.first;
        while (at) |kid| : (at = kid.next) {
            if (roleOf(kid) == .bases) {
                var inner = kid.first;
                while (inner) |x| : (inner = x.next) try f.kids.append(m, x);
            } else try f.kids.append(m, kid);
        }
        const kids = f.kids.items();
        const n: u32 = @intCast(kids.len);
        var annotating = false;
        var run_start: ?u32 = null;
        var i: u32 = 0;
        while (i < n) {
            switch (roleOf(kids[i])) {
                .space => {
                    var j = i + 1;
                    while (j < n and roleOf(kids[j]) == .space) j += 1;
                    const next: ?Role = if (j < n) roleOf(kids[j]) else null;
                    const to_annotation = next != null and (next.? == .annotation or next.? == .annotations);
                    if (annotating) {
                        // Between annotations, or at the end: gone.
                        // Between segments: kept between them.
                        if (next != null and !to_annotation) {
                            try f.endSegment();
                            annotating = false;
                            for (kids[i..j]) |kid| try f.out.append(m, kid);
                        }
                    } else if (run_start != null and next != null and next.? == .other) {
                        // Inside an anonymous base.
                    } else {
                        try f.endRun(&run_start, i);
                        // At the start, or before the annotations: gone;
                        // between bases, kept between them.
                        if (next != null and !to_annotation and f.bases.len > 0) {
                            try f.bases.append(m, .{ .first = i, .end = j, .paired = false });
                        }
                    }
                    i = j;
                    continue;
                },
                .other => {
                    if (annotating) {
                        try f.endSegment();
                        annotating = false;
                    }
                    if (run_start == null) run_start = i;
                },
                .base, .bases => {
                    if (annotating) {
                        try f.endSegment();
                        annotating = false;
                    }
                    try f.endRun(&run_start, i);
                    try f.bases.append(m, .{ .first = i, .end = i + 1 });
                },
                .annotation => {
                    try f.endRun(&run_start, i);
                    annotating = true;
                    const levels = f.levels.items();
                    if (levels.len > 0 and levels[levels.len - 1].container == null) {
                        levels[levels.len - 1].end = i + 1;
                    } else try f.levels.append(m, .{ .first = i, .end = i + 1 });
                },
                .annotations => {
                    try f.endRun(&run_start, i);
                    annotating = true;
                    try f.levels.append(m, .{ .container = kids[i] });
                },
            }
            i += 1;
        }
        try f.endRun(&run_start, n);
        try f.endSegment();
        f.holder.first = null;
        f.holder.last = null;
        for (f.out.items()) |box| f.holder.append(box);
    }

    /// An anonymous base ends before `at`.
    fn endRun(f: *Former, run_start: *?u32, at: u32) Error!void {
        const from = run_start.* orelse return;
        run_start.* = null;
        // White space at its end is the base container's: gone.
        var end = at;
        while (end > from and roleOf(f.kids.items()[end - 1]) == .space) end -= 1;
        if (end > from) try f.bases.append(f.memory, .{ .first = from, .end = end });
    }

    /// The segment of the bases and levels gathered put in pairs, into
    /// `out`.
    fn endSegment(f: *Former) Error!void {
        const m = f.memory;
        defer {
            f.bases.len = 0;
            f.levels.len = 0;
        }
        const kids = f.kids.items();
        // The bases' white space at the segment's end pairs with nothing
        // and shows nothing: gone.
        while (f.bases.len > 0 and !f.bases.items()[f.bases.len - 1].paired) f.bases.len -= 1;
        f.annotations.len = 0;
        f.level_starts.len = 0;
        f.spanning.len = 0;
        f.segment.len = 0;
        var most: usize = 0;
        for (f.levels.items(), 0..) |level, index| {
            const start: u32 = @intCast(f.annotations.len);
            try f.level_starts.append(m, start);
            if (level.container) |rtc| {
                if (holdsAnnotation(rtc)) {
                    try f.annotationsIn(rtc);
                } else {
                    rtc.flags.ruby_level = levelOf(index);
                    try f.spanning.append(m, rtc);
                }
            } else {
                for (kids[level.first..level.end]) |kid| {
                    if (roleOf(kid) == .annotation) try f.annotations.append(m, kid);
                }
            }
            most = @max(most, f.annotations.len - start);
        }
        try f.level_starts.append(m, @intCast(f.annotations.len));
        var paired: usize = 0;
        for (f.bases.items()) |base| {
            if (!base.paired) {
                for (kids[base.first..base.end]) |kid| try f.segment.append(m, kid);
                continue;
            }
            if (paired < most) {
                const column = try f.newColumn();
                for (kids[base.first..base.end]) |kid| column.append(kid);
                try f.annotate(column, paired);
                try f.segment.append(m, column);
            } else {
                for (kids[base.first..base.end]) |kid| try f.segment.append(m, kid);
            }
            paired += 1;
        }
        // Annotations past the bases: over empty ones.
        while (paired < most) : (paired += 1) {
            const column = try f.newColumn();
            try f.annotate(column, paired);
            try f.segment.append(m, column);
        }
        if (f.spanning.len > 0) {
            const column = try f.newColumn();
            for (f.segment.items()) |box| column.append(box);
            for (f.spanning.items()) |rtc| {
                makeAnnotation(rtc);
                column.append(rtc);
            }
            f.segment.len = 0;
            try f.segment.append(m, column);
        }
        try f.out.appendSlice(m, f.segment.items());
    }

    /// The annotations of each level paired with the base `index` put in
    /// `column`, after its base.
    fn annotate(f: *Former, column: *Box, index: usize) Error!void {
        const starts = f.level_starts.items();
        for (starts[0 .. starts.len - 1], starts[1..], 0..) |start, end, level| {
            if (start + index >= end) continue;
            const a = f.annotations.items()[start + index];
            a.flags.ruby_level = levelOf(level);
            if (interCharacter(f.holder, a)) {
                try makeInter(f.pool, a);
            } else makeAnnotation(a);
            column.append(a);
        }
    }

    /// The annotations of an `rtc` that holds an `rt`: its `rt`s, and
    /// each run of other content in it an anonymous one; its white space
    /// between them gone, and it no box of its own any more.
    fn annotationsIn(f: *Former, rtc: *Box) Error!void {
        const m = f.memory;
        var at = rtc.first;
        var run: ?*Box = null;
        while (at) |kid| {
            at = kid.next;
            switch (roleOf(kid)) {
                .annotation => {
                    run = null;
                    try f.annotations.append(m, kid);
                },
                .space => if (run) |r| r.append(kid),
                else => {
                    if (run == null) {
                        const anonymous = f.pool.create(Box) orelse return error.OutOfMemory;
                        anonymous.* = .{ .kind = .@"inline", .node = rtc.node, .style = rtc.style, .line = rtc.line, .flags = .{ .anonymous = true } };
                        try f.annotations.append(m, anonymous);
                        run = anonymous;
                    }
                    run.?.append(kid);
                },
            }
        }
        // A run's white space at its end goes.
        for (f.annotations.items()) |a| {
            if (!a.flags.anonymous or a.node != rtc.node) continue;
            trimEnd(a);
        }
    }

    fn newColumn(f: *Former) Error!*Box {
        const column = f.pool.create(Box) orelse return error.OutOfMemory;
        column.* = .{ .kind = .@"inline", .style = f.holder.style, .line = f.holder.line, .flags = .{ .anonymous = true, .ruby_column = true } };
        return column;
    }
};

/// The line feeds white space keeps in a ruby's text spaces (CSS Ruby
/// 1's 3.3, as Blink and Gecko suppress them): in what `box` holds, the
/// inline boxes in it and its bases' and annotations' content - the
/// texts copied, of the same length -; its `<br>`s nothing (since 1.39).
fn suppressBreaks(pool: *Pool, box: *Box) Error!void {
    var at = box.first;
    while (at) |kid| : (at = kid.next) {
        switch (kid.kind) {
            .text => {
                const keeps = switch (kid.style.text.white_space_collapse) {
                    .collapse, .preserve_spaces => false,
                    else => true,
                };
                if (!keeps or std.mem.indexOfScalarPos(u8, kid.text, kid.text_from, '\n') == null) continue;
                const copy = pool.alloc(u8, kid.text.len) orelse return error.OutOfMemory;
                for (kid.text, copy) |c, *d| d.* = if (c == '\n') ' ' else c;
                kid.text = copy;
            },
            .@"inline" => try suppressBreaks(pool, kid),
            .inline_block => if (kid.flags.ruby_annotation) try suppressBreaks(pool, kid),
            // A `<br>`: a space, as Blink makes one in a ruby
            // (`InlineItemsBuilder`'s `anon-gen-unbreak`, since 1.64;
            // nothing from 1.39, as Gecko has it) - no column cut by a
            // forced break in its base, as no annotation by one.
            .line_break => {
                kid.kind = .text;
                kid.text = " ";
                kid.text_from = 0;
            },
            else => {},
        }
    }
}

/// Whether an `rtc` holds an `rt`.
fn holdsAnnotation(rtc: *const Box) bool {
    var at = rtc.first;
    while (at) |kid| : (at = kid.next) {
        if (roleOf(kid) == .annotation) return true;
    }
    return false;
}

/// A box's white space at its end dropped.
fn trimEnd(box: *Box) void {
    while (true) {
        const last = box.last orelse return;
        if (roleOf(last) != .space) return;
        var at = box.first;
        if (at == last) {
            box.first = null;
            box.last = null;
            return;
        }
        while (at) |x| : (at = x.next) {
            if (x.next == last) {
                x.next = null;
                box.last = x;
                break;
            }
        }
    }
}

/// An annotation made an atomic box, laid out apart: a flow root of
/// lines, what it holds being inline.
fn makeAnnotation(box: *Box) void {
    box.kind = .inline_block;
    box.flags.flow_root = true;
    box.flags.ruby_annotation = true;
    box.flags.lines = box.first != null;
}

/// A level's place in `Flags.ruby_level`: the fourth and those past it
/// as one.
fn levelOf(index: usize) u2 {
    return @intCast(@min(index, 3));
}

/// Whether ruby annotation `a` is under its base (`ruby-position:
/// under`): by its ruby's `ruby-position` - its column's, in the ruby's
/// style, its first line's where `first` -, not its own, as Chrome 159
/// reads it (since 1.71).
pub fn isUnder(a: *const Box, first: bool) bool {
    const p = a.parent orelse return a.style.text.ruby_position == .under;
    const from = if (p.flags.ruby_column) p else a;
    const style = if (first) (from.line orelse from.style) else from.style;
    return style.text.ruby_position == .under;
}

/// Whether an annotation of the ruby container `holder` is set between
/// its bases' characters (`ruby-position: inter-character`, CSS Ruby 1's
/// 4.1): in a horizontal ruby; in a vertical one it is over.
fn interCharacter(holder: *const Box, annotation: *const Box) bool {
    return annotation.style.text.ruby_position == .inter_character and holder.style.text.writing_mode == .horizontal_tb;
}

/// An inter-character annotation (CSS Ruby 1's 3.2) made an inline block
/// on the line right of its base, as the base's content is laid out -
/// no line broken between them (`fit`), centred on the base's content
/// box (`interVertical`) -, its text set down a column: its writing mode
/// `vertical-rl`, as the spec forces it, in a copy of its style its
/// text shares. Since 1.39.
fn makeInter(pool: *Pool, box: *Box) Error!void {
    box.kind = .inline_block;
    box.flags.flow_root = true;
    box.flags.ruby_inter = true;
    box.flags.lines = box.first != null;
    const own = box.style;
    const text = pool.create(css.Text) orelse return error.OutOfMemory;
    text.* = own.text.*;
    text.writing_mode = .vertical_rl;
    const style = pool.create(css.Style) orelse return error.OutOfMemory;
    style.* = own.*;
    style.text = text;
    box.style = style;
    var at = box.first;
    while (at) |kid| : (at = kid.next) {
        if (kid.style == own) kid.style = style;
    }
}

/// How an inter-character annotation `b` (`makeInter`), its margin box
/// `outer` high, sits on its line: its middle on that of the content box
/// of the base before it, the column `column`'s font's - its top on that
/// box's for `ruby-align: start` (CSS Ruby 1's 3.2). Since 1.39.
pub fn interVertical(verticals: []const line.Vertical, column: u32, b: *const Box, outer: i32) line.Vertical {
    const cv = verticals[column];
    const ascent = if (b.style.text.ruby_align == .start)
        cv.font_ascent + b.margin[box_mod.top] + b.border[box_mod.top] + b.padding[box_mod.top]
    else
        @divFloor(cv.font_ascent - cv.font_descent + outer, 2);
    return .{ .parent = column, .shift = cv.shift, .ascent = ascent, .descent = outer - ascent, .font_ascent = ascent, .font_descent = outer - ascent };
}

// --- on the line ---------------------------------------------------------------

/// Whether `item` is an annotation of the column `column`.
fn annotationOf(item: Item, column: *const Box) bool {
    return item.kind == .atomic and item.box.flags.ruby_annotation and item.box.parent == column;
}

/// How an annotation `a` sits on its line: on the base of the column it
/// is in, whose `open` item is `column` and whose content is the items
/// after it - over the em boxes of their text, `base`, how far they
/// reach from the block's baseline up and down (`line.Content.baseEm`,
/// as Blink sets an annotation on them since 1.62; their content areas
/// and the column's own font's before), the annotations of rubies in it
/// and those before it in the column too, or under them -; `outer` its
/// margin box's height, as high as its own text's em boxes reach. Of the
/// columns of the bases a spanning annotation spans, it goes over their
/// annotations of the levels before its own alone (since 1.39,
/// `stackOutside`).
pub fn vertical(items: []const Item, verticals: []const line.Vertical, column: u32, a: *const Box, outer: i32, under: bool, base: [2]i32) line.Vertical {
    const cv = verticals[column];
    // From the block's baseline, up and down.
    var above: i32 = base[0];
    var below: i32 = base[1];
    // The tallest of its inline blocks at the line's top, and at its
    // bottom.
    var top: i32 = 0;
    var bottom: i32 = 0;
    for (items[column + 1 ..], verticals[column + 1 ..]) |item, v| {
        switch (item.kind) {
            .atomic => switch (v.edge) {
                .no => {
                    if (outside(item.box, a, under)) continue;
                    above = @max(above, v.ascent - v.shift);
                    below = @max(below, v.descent + v.shift);
                },
                .top => top = @max(top, v.ascent + v.descent),
                .bottom => bottom = @max(bottom, v.ascent + v.descent),
            },
            else => {},
        }
    }
    // A base at the line's top or bottom: the annotation there with it,
    // the line as tall as both (`place` sets them apart).
    if (top > 0) return .{ .parent = column, .edge = .top, .ascent = top + outer };
    if (bottom > 0) return .{ .parent = column, .edge = .bottom, .descent = bottom + outer };
    if (under) return .{ .parent = column, .shift = cv.shift, .ascent = cv.shift - below, .descent = below + outer - cv.shift };
    return .{ .parent = column, .shift = cv.shift, .ascent = above + cv.shift + outer, .descent = -above - cv.shift };
}

/// How high an annotation laid out stands on its base: its margin box,
/// what it holds none where that is out of the flow alone - a float in
/// an `rtc` is no annotation's height, as Gecko has it (since 1.39).
pub fn outerOf(b: *const Box) i32 {
    const edges = b.margin[box_mod.top] + b.margin[box_mod.bottom];
    const ls = b.lines orelse return edges + b.height;
    for (ls.lines) |ln| {
        if (ln.height != 0) return edges + b.height;
    }
    if (ls.lines.len == 0) return edges + b.height;
    return edges + b.border[box_mod.top] + b.padding[box_mod.top] + b.padding[box_mod.bottom] + b.border[box_mod.bottom];
}

/// Whether `x`, an item's box in the base of annotation `a`'s column, is
/// an annotation of a column in that base on `a`'s side (`under`) of a
/// level past `a`'s: one stacked outside it (CSS Ruby 1's 4.1).
pub fn outside(x: *const Box, a: *const Box, under: bool) bool {
    if (!x.flags.ruby_annotation or x.parent == a.parent) return false;
    return x.flags.ruby_level > a.flags.ruby_level and isUnder(x, false) == under;
}

/// The annotations of the columns in the base of annotation `a`'s that
/// are stacked outside it (`outside`) moved out past it, `v` how it
/// sits: each past it and past those before it in its own column.
/// Since 1.39.
pub fn stackOutside(items: []const Item, verticals: []line.Vertical, v: line.Vertical, a: *const Box, under: bool) void {
    if (v.parent == std.math.maxInt(u32) or v.edge != .no) return;
    // How far out it reaches from the block's baseline, up or down.
    const out_to = if (under) v.descent + v.shift else v.ascent - v.shift;
    var column: u32 = std.math.maxInt(u32);
    var floor = out_to;
    for (items[v.parent + 1 ..], verticals[v.parent + 1 ..]) |item, *x| {
        if (item.kind != .atomic or x.edge != .no or !outside(item.box, a, under)) continue;
        if (x.parent != column) {
            column = x.parent;
            floor = out_to;
        }
        // Its inner edge, and how far it goes out past the floor.
        const inner = if (under) x.shift - x.ascent else -(x.descent + x.shift);
        const by = @max(0, floor - inner);
        if (under) {
            x.ascent -= by;
            x.descent += by;
            floor = x.descent + x.shift;
        } else {
            x.ascent += by;
            x.descent -= by;
            floor = x.ascent - x.shift;
        }
    }
}

/// Whether `x`, how the item `item` sits, is an annotation of another
/// column of the ruby annotation `a`'s column is in, of `a`'s level and on
/// its side (`under`), and not at the line's top or bottom.
fn sameRow(item: Item, x: line.Vertical, a: *const Box, under: bool) bool {
    if (item.kind != .atomic or x.edge != .no) return false;
    const b = item.box;
    if (!b.flags.ruby_annotation or b.parent == a.parent or b.flags.ruby_level != a.flags.ruby_level) return false;
    if (isUnder(b, false) != under) return false;
    const column = b.parent orelse return false;
    return column.parent != null and column.parent == a.parent.?.parent;
}

/// How far from the block's baseline the inner edge of an annotation
/// sitting as `x` is: up to its bottom over the base, or down to its top
/// under it.
pub fn innerOf(x: line.Vertical, under: bool) i32 {
    return if (under) x.shift - x.ascent else -(x.descent + x.shift);
}

/// An annotation sitting as `x` moved out from the base by `by`.
fn moveOut(x: *line.Vertical, by: i32, under: bool) void {
    if (under) {
        x.ascent -= by;
        x.descent += by;
    } else {
        x.ascent += by;
        x.descent -= by;
    }
}

/// The annotations of one level on one side of a ruby's columns set
/// flush, their inner edges as far out as the farthest's, as Blink and
/// Gecko lay a level out as one row (CSS Ruby 1's 4.1): `v`, how
/// annotation `a` sits, moved out to those before it, or they - and those
/// stacked out past them in their columns - to it. Since 1.39.
pub fn alignLevel(items: []const Item, verticals: []line.Vertical, v: *line.Vertical, a: *const Box, under: bool) void {
    if (v.parent == std.math.maxInt(u32) or v.edge != .no or a.parent == null or a.parent.?.parent == null) return;
    // Its ruby's items alone: from where the box its column is in opens.
    const holder = a.parent.?.parent.?;
    var from = v.parent;
    while (from > 0 and !(items[from].kind == .open and items[from].box == holder)) from -= 1;
    const own = items[from..];
    const own_verticals = verticals[from..items.len];
    var inner = innerOf(v.*, under);
    var any = false;
    for (own, own_verticals) |item, x| {
        if (!sameRow(item, x, a, under)) continue;
        inner = @max(inner, innerOf(x, under));
        any = true;
    }
    if (!any) return;
    moveOut(v, inner - innerOf(v.*, under), under);
    for (own, own_verticals, 0..) |item, *x, i| {
        if (!sameRow(item, x.*, a, under)) continue;
        const by = inner - innerOf(x.*, under);
        if (by <= 0) continue;
        moveOut(x, by, under);
        // Those of its column's later levels on its side with it.
        for (own[i + 1 ..], own_verticals[i + 1 ..]) |later, *y| {
            const lb = later.box;
            if (later.kind != .atomic or y.edge != .no or !lb.flags.ruby_annotation or lb.parent != item.box.parent) continue;
            if (lb.flags.ruby_level <= item.box.flags.ruby_level or isUnder(lb, false) != under) continue;
            moveOut(y, by, under);
        }
    }
}

/// The annotations on a line past its block's first, laid out before it
/// was known which line they would go on, out of the first line's style
/// (`::first-line`, CSS Pseudo 4's 2.3): what their own lines hold drawn
/// in its own style, as laid out (a first line's sizes kept). Since 1.39.
pub fn offFirstLine(items: []const Item, frags: []const Fragment) void {
    for (frags) |f| {
        if (f.kind != .atomic) continue;
        const b = items[f.item].box;
        if (!b.flags.ruby_annotation and !b.flags.ruby_inter) continue;
        const ls = b.lines orelse continue;
        for (ls.items) |*item| {
            if (item.box.line != null and item.style == item.box.line.?) item.style = item.box.style;
        }
        for (ls.fragments) |*g| g.first_line = false;
    }
}

/// The line grown for the emphasis marks of a column's base that go on
/// the side of its annotation `v` (CSS Text Decoration 3's 3.5): past
/// it (`reach`), the column reaching on that side as far as the
/// annotation and their band beyond it. `mode` the block's writing
/// mode. Since 1.39.
pub fn growForMarks(unicode_base: *UnicodeBase, items: []const Item, verticals: []line.Vertical, v: line.Vertical, under: bool, mode: css.WritingMode) void {
    if (v.parent == std.math.maxInt(u32) or v.edge != .no) return;
    var band: i32 = 0;
    for (items[v.parent + 1 ..]) |item| {
        if (item.kind != .text or emphasis.markOf(unicode_base, item.style) == null) continue;
        if (emphasis.overSide(item.style, mode, item.box.node) == under) continue;
        band = @max(band, emphasis.room(item.style));
    }
    if (band == 0) return;
    const cv = &verticals[v.parent];
    if (under) {
        cv.descent = @max(cv.descent, v.descent + band);
    } else cv.ascent = @max(cv.ascent, v.ascent + band);
}

/// How far the annotations beside the text of fragment `index` of a
/// block's lines reach on one side, for its emphasis marks to go past
/// them (CSS Text Decoration 3's 3.5): those of the ruby columns its
/// box is in, on its line, on the line's over side (`over`) or its under
/// side. From the block's content box: across, the top of the highest
/// over it, or the bottom of the lowest under it - the line put back
/// in a column, the farthest right of them where `rightward`, else the
/// farthest left. Null where none is. Since 1.39.
pub fn reach(ls: *const box_mod.Lines, index: u32, over: bool, rightward: bool) ?i32 {
    const text_box = ls.items[ls.fragments[index].item].box;
    if (!inColumn(text_box)) return null;
    const ln = lineOf(ls, index) orelse return null;
    const across = !ls.frame.vertical();
    var edge: ?i32 = null;
    for (ls.fragments[ln.first..][0..ln.count]) |g| {
        if (g.kind != .atomic) continue;
        const b = ls.items[g.item].box;
        if (!b.flags.ruby_annotation or b.style.text.visibility == .collapse) continue;
        if (isUnder(b, false) == over) continue;
        if (!encloses(b.parent, text_box)) continue;
        // Past its em boxes, as the annotations stacked past it go (not
        // what it grew to its content area by: `Box.grown`, 1.64) - down
        // a column, what it grew by up its frame on its block-start side.
        const mode = b.style.text.writing_mode;
        const start_right = mode == .vertical_rl or mode == .sideways_rl;
        const e = if (across)
            ln.top + (if (over) g.y - b.margin[box_mod.top] + b.grown[0] else g.y + g.height + b.margin[box_mod.bottom] - b.grown[1])
        else if (rightward) g.x + g.width + b.margin[right] - b.grown[if (start_right) 0 else 1] else g.x - b.margin[left] + b.grown[if (start_right) 1 else 0];
        const farther = if (across) over else !rightward;
        edge = if (edge) |was| (if (farther) @min(was, e) else @max(was, e)) else e;
    }
    return edge;
}

/// Whether `box` is in a ruby column, in the block whose lines hold it.
fn inColumn(box: *const Box) bool {
    var at = box.parent;
    while (at) |b| : (at = b.parent) {
        if (b.kind != .@"inline") return false;
        if (b.flags.ruby_column) return true;
    }
    return false;
}

/// Whether `box` is `column` or in it.
fn encloses(column: ?*const Box, box: *const Box) bool {
    const c = column orelse return false;
    var at: ?*const Box = box;
    while (at) |b| : (at = b.parent) {
        if (b == c) return true;
        if (b.kind != .@"inline" and b.kind != .text) return false;
    }
    return false;
}

/// The line that holds fragment `index`.
fn lineOf(ls: *const box_mod.Lines, index: u32) ?*const box_mod.Line {
    var lo: usize = 0;
    var hi: usize = ls.lines.len;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        const ln = &ls.lines[mid];
        if (index < ln.first) {
            hi = mid;
        } else if (index >= ln.first + ln.count) {
            lo = mid + 1;
        } else return ln;
    }
    return null;
}

/// How the room a column's annotation leaves past its base is shared
/// out: before the base, at each opportunity in it, and after it.
pub const Shares = struct { start: i32 = 0, gap: i32 = 0, end: i32 = 0 };

/// `ruby-align` (CSS Ruby 1's 4.3): `extra` shared out over a content of
/// `n` opportunities - for `space-around` half a gap at each end, for
/// `space-between` none; either centred where there is no opportunity.
pub fn shares(extra: i32, n: u32, how: css.RubyAlign) Shares {
    if (extra <= 0) return .{};
    const count: i32 = @intCast(n);
    switch (how) {
        .start => return .{ .end = extra },
        .center => {},
        .space_between => if (count > 0) {
            const gap = @divTrunc(extra, count);
            return .{ .gap = gap, .end = extra - gap * count };
        },
        .space_around => if (count > 0) {
            const share = @divTrunc(extra, 2 * count + 2);
            return .{ .start = share, .gap = 2 * share, .end = extra - share - 2 * share * count };
        },
    }
    const half = @divTrunc(extra, 2);
    return .{ .start = half, .end = extra - half };
}

/// Whether text in a base or an annotation may widen between `a` and
/// `b`, as `text-align: justify` would: after white space, and beside a
/// CJK character (Gecko's ranges of them).
fn opportunity(a: u32, b: u32) bool {
    if (b == ' ') return false;
    if (a == ' ') return true;
    return isCjk(a) or isCjk(b);
}

fn isCjk(c: u32) bool {
    return (c >= 0x1100 and c <= 0x11FF) or (c >= 0x2E80 and c <= 0x312F) or (c >= 0x3190 and c <= 0xABFF) or
        (c >= 0xAC00 and c <= 0xD7AF) or (c >= 0xF900 and c <= 0xFAFF) or (c >= 0xFF5E and c <= 0xFF9F) or
        (c >= 0x20000 and c <= 0x3FFFF);
}

const no_char: u32 = std.math.maxInt(u32);

/// The opportunities in `text`, `prev` the character before it, and
/// left the last of it.
fn opportunitiesIn(text: []const u8, prev: *u32) u32 {
    var n: u32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        const c = utf8.next(text, &at);
        if (prev.* != no_char and opportunity(prev.*, c)) n += 1;
        prev.* = c;
    }
    return n;
}

/// Each column of a block's content made one piece for breaking - no
/// line breaks inside it -, as wide as its widest annotation where that
/// is wider than its base: its base's `ruby-align` sets the room left at
/// its ends, less what the annotation hangs over what is beside it
/// (`ruby-overhang`, as Blink has it), in the column's padding, the
/// opportunities' gaps put with its end (`spread` puts them in place).
/// An annotation's width is in `least`; it breaks nothing and takes
/// nothing, for the least width too. `measure` measures a piece of a
/// text item as it is laid out: `width(item, start, end)`, and a tab
/// where it stands: `tab(unit, x)`.
///
/// What hangs, never for `space-between` nor over an empty base, each
/// end no further than Blink's inset of the base - the room shared out
/// as for `space-around` (`ComputeRubyBaseInset`): for `auto` at most
/// half the annotation's font size, over the text right beside it of
/// the ruby's size or less, and no further than half that text's item;
/// for `start` only at the end. For `spaces` (since 1.65; `none` is
/// read as it, css.library 1.36, as Chrome 159 reads it) over the
/// spaces beside it (`roomBefore`, `roomAfter`) and the blank half of a
/// fullwidth bracket or the quarter of a middle dot past them, at the
/// start not over what the column before hung over; for `start` only at
/// the end, as far as twice the inset. Since 1.67 over kept tabs too,
/// whose widths are where they stand: each column's measures go in
/// `hangs`, its edges' units point at them (`Unit.hang_of`), and where
/// a tab is in the white space beside it - or the column before hangs
/// over one - the line's walk sets its edges as it comes to them
/// (`hangBefore`, `hangAfter`).
pub fn fit(m: Memory, text: []const u8, items: []Item, units: []line.Unit, least: []const i32, hangs: *List(Hang), measure: anytype) Error!void {
    // The last column's close, and how far it hangs past it over spaces.
    var last_close: usize = units.len;
    var last_hang: i32 = 0;
    var last_measured = false;
    for (units, 0..) |u, i| {
        const column = items[u.item].box;
        if (items[u.item].kind != .open or !column.flags.ruby_column) continue;
        var j = i + 1;
        while (j < units.len) : (j += 1) {
            const it = items[units[j].item];
            if (it.kind == .close and it.box == column) break;
        }
        if (j == units.len) continue;
        units[j].break_before = false;
        var base: i32 = 0;
        var widest: i32 = 0;
        var widest_box: ?*Box = null;
        var n: u32 = 0;
        var prev = no_char;
        var based = false;
        for (units[i + 1 .. j]) |*v| {
            v.break_before = false;
            const it = items[v.item];
            if (annotationOf(it, column)) {
                if (widest_box == null or least[v.item] > widest) {
                    widest = least[v.item];
                    widest_box = it.box;
                }
                v.least = 0;
                continue;
            }
            if (v.tab != null) continue;
            base += v.width;
            switch (it.kind) {
                .text => {
                    n += opportunitiesIn(text[v.start..v.end], &prev);
                    if (v.end > v.start) based = true;
                },
                .atomic => {
                    prev = no_char;
                    based = true;
                },
                else => {},
            }
        }
        const extra = widest - base;
        if (extra <= 0) continue;
        const how = column.style.text.ruby_align;
        const s = shares(extra, n, how);
        const inset = shares(extra, n, .space_around).start;
        const size = column.style.font.size;
        const half = @divTrunc(seam.fromPx(widest_box.?.style.font.size), 2);
        var h = Hang{ .box = column, .start = s.start, .end = s.end + s.gap * @as(i32, @intCast(n)), .size = size };
        // Over an empty base, and for `space-between`, nothing hangs.
        if (based and how != .space_between) switch (column.style.text.ruby_overhang) {
            .auto => {
                const most_start = if (how == .start) 0 else @min(inset, half);
                const most_end = if (how == .start) @min(extra, half) else @min(inset, half);
                if (textBeside(items, units, i, -1, size)) |w| h.hang_start = @min(most_start, @divTrunc(w, 2));
                if (textBeside(items, units, j, 1, size)) |w| h.hang_end = @min(most_end, @divTrunc(w, 2));
            },
            .spaces, .none => {
                h.spaces = true;
                h.most_start = if (how == .start) 0 else inset;
                h.most_end = if (how == .start) @min(extra, 2 * inset) else inset;
                const before_last = last_close < i and columnBefore(items, units, i) == last_close;
                const past = if (before_last) last_hang else 0;
                h.hang_start = hangBefore(text, items, units, i, h, 0, past, measure);
                h.hang_end = roomAfter(text, items, units, j, size, h.most_end, measure);
                h.measured_start = h.most_start > 0 and (tabBefore(text, items, units, i) or (before_last and last_measured));
                h.measured_end = tabAfter(text, items, units, j, size);
            },
        };
        last_close = j;
        last_hang = if (column.style.text.ruby_overhang == .auto) 0 else h.hang_end;
        last_measured = h.measured_end;
        const rtl = column.style.text.direction == .rtl;
        const start_side: usize = if (rtl) right else left;
        const end_side: usize = if (rtl) left else right;
        column.padding[start_side] = h.start - h.hang_start;
        column.padding[end_side] = h.end - h.hang_end;
        items[units[i].item].width = column.padding[start_side];
        items[units[j].item].width = column.padding[end_side];
        units[i].width = column.padding[start_side];
        units[i].least = units[i].width;
        units[j].width = column.padding[end_side];
        units[j].least = units[j].width;
        if (h.spaces) {
            const at: u32 = @intCast(hangs.len);
            try hangs.append(m, h);
            units[i].hang_of = at;
            units[j].hang_of = at;
        }
    }
}

/// A column of `ruby-overhang: spaces` whose annotation hangs (since
/// 1.67): what its edges are set from as a line's walk comes to them,
/// beside kept tabs, and how far it hangs past its end for the column
/// after it.
pub const Hang = struct {
    box: *Box,
    /// The room its base's `ruby-align` leaves at its start, and at its
    /// end with its opportunities' gaps.
    start: i32,
    end: i32,
    /// The ruby's font size: text larger stops what hangs.
    size: f32,
    /// It hangs as `spaces` has it, as far as these at its ends.
    spaces: bool = false,
    most_start: i32 = 0,
    most_end: i32 = 0,
    /// What hangs as `fit` found it, tabs taken as nothing.
    hang_start: i32 = 0,
    hang_end: i32 = 0,
    /// A tab is in the white space before it, or the column before
    /// hangs over one: its start is set as the walk comes to it.
    measured_start: bool = false,
    /// A tab is in the white space after it.
    measured_end: bool = false,
};

/// How far the annotation of a column of `ruby-overhang: spaces`, as
/// `h` holds it, whose start is unit `at`, hangs before it: over the
/// white space before it (`roomBefore`), its tabs `tabs` wide, as far as
/// `h.most_start`, and not over the `past` the column before hung over
/// (Blink's `GetOverhang`).
pub fn hangBefore(text: []const u8, items: []const Item, units: []const line.Unit, at: usize, h: Hang, tabs: i32, past: i32, measure: anytype) i32 {
    if (h.most_start <= 0) return 0;
    const before = roomBefore(text, items, units, at, h.size, measure);
    const room = before.room +| tabs;
    const walked = before.walked +| tabs;
    return @max(0, @min(@min(h.most_start, room), walked - past));
}

/// How far the annotation of a column of `ruby-overhang: spaces`, as
/// `h` holds it, whose close is unit `at`, hangs past its end, the
/// column ending at `x` were it not to hang (Blink's
/// `CommitPendingEndOverhang`): as `roomAfter`, but over each run of
/// tabs as wide as they are measured from where the column would put
/// them - Blink measures a run of tabs (its control item) before it
/// pulls it back over it, from where the line stands before -, by
/// `measure.tab(unit, x)`. Where unit `target` is a tab of the white
/// space it hangs over, also where Blink measures it.
pub fn hangAfter(text: []const u8, items: []const Item, units: []const line.Unit, at: usize, h: Hang, x: i32, target: u32, measure: anytype) struct { hang: i32, at: ?i32 = null } {
    var hung: i32 = 0;
    var rest = h.most_end;
    var pos = x;
    var k = at + 1;
    while (k < units.len and rest > 0) {
        const u = units[k];
        const it = items[u.item];
        switch (it.kind) {
            .open, .close => if (it.box.flags.ruby_column) break,
            .text => {
                if (it.style.font.size > h.size) break;
                if (u.tab != null) {
                    // The run of tabs of one item, measured from `pos`.
                    var run: i32 = 0;
                    var g = k;
                    while (g < units.len and units[g].tab != null and units[g].item == u.item) : (g += 1) {
                        if (g == target) return .{ .hang = 0, .at = pos +| run };
                        run +|= measure.tab(units[g], pos +| run);
                    }
                    const take = @min(rest, run);
                    hung += take;
                    rest -= take;
                    pos +|= run - take;
                    k = g;
                    continue;
                }
                if (u.end == u.start) {
                    k += 1;
                    continue;
                }
                var sp = u.start;
                while (sp < u.end) {
                    var next: usize = sp;
                    if (!isSpaceSeparator(utf8.next(text[0..u.end], &next))) break;
                    sp = @intCast(next);
                }
                var room: i32 = if (sp == u.end) u.width else if (sp > u.start) measure.width(u.item, u.start, sp) else 0;
                if (sp < u.end) {
                    var next: usize = sp;
                    const char = utf8.next(text[0..u.end], &next);
                    const font = seam.fromPx(it.style.font.size);
                    if (kerningClass(char) == .open and fullWidth(measure, u.item, sp, @intCast(next), font) and !kernsFirst(text, sp, char, it.style)) {
                        room += @divTrunc(font, 2);
                    } else if (kerningClass(char) == .middle) {
                        room += @divTrunc(font, 4);
                    }
                }
                const take = @min(rest, room);
                hung += take;
                if (sp < u.end) break;
                rest -= take;
                pos +|= u.width - take;
            },
            else => break,
        }
        k += 1;
    }
    return .{ .hang = hung };
}

/// Whether a tab is in the white space before the column whose start
/// is unit `at`, as `roomBefore` walks back over it.
fn tabBefore(text: []const u8, items: []const Item, units: []const line.Unit, at: usize) bool {
    var first = true;
    var k = at;
    while (k > 0) {
        k -= 1;
        const u = units[k];
        const it = items[u.item];
        switch (it.kind) {
            .open, .close => {
                if (first and !it.box.flags.ruby_column) continue;
                return false;
            },
            .text => {
                if (u.tab != null) return true;
                first = false;
                if (u.end == u.start or !allSpaces(text[u.start..u.end])) return false;
            },
            else => return false,
        }
    }
    return false;
}

/// Whether a tab is in the white space after the column whose close is
/// unit `at`, as `hangAfter` walks on over it, of the ruby's `size` or
/// less.
fn tabAfter(text: []const u8, items: []const Item, units: []const line.Unit, at: usize, size: f32) bool {
    var k = at + 1;
    while (k < units.len) : (k += 1) {
        const u = units[k];
        const it = items[u.item];
        switch (it.kind) {
            .open, .close => if (it.box.flags.ruby_column) return false,
            .text => {
                if (it.style.font.size > size) return false;
                if (u.tab != null) return true;
                if (!allSpaces(text[u.start..u.end])) return false;
            },
            else => return false,
        }
    }
    return false;
}

/// Whether the break before unit `at` is none for the least width of
/// the block, as Chrome 159 measures it (since 1.64): none before a ruby
/// right after text - not after its space -, nor after a ruby without
/// an annotation before text or another ruby. It lays the line out
/// broken there all the same.
pub fn gluedForLeast(text: []const u8, items: []const Item, units: []const line.Unit, at: usize) bool {
    // The edges at the break: closes before it, opens from it.
    var opens_ruby = false;
    var k = at;
    while (k < units.len and units[k].edge) : (k += 1) {
        const it = items[units[k].item];
        if (it.kind != .open) break;
        if (isContainer(it.box)) opens_ruby = true;
    }
    const after_text = k < units.len and items[units[k].item].kind == .text;
    var j = at;
    while (j > 0) {
        j -= 1;
        const u = units[j];
        const it = items[u.item];
        switch (it.kind) {
            .open => continue,
            .close => {
                if (it.box.flags.ruby_column) return false;
                if (isContainer(it.box)) return !annotated(it.box) and (after_text or opens_ruby);
                continue;
            },
            .text => {
                if (!opens_ruby or u.end == u.start) return false;
                const last = text[u.end - 1];
                return last != ' ' and last != '\t' and last != '\n';
            },
            else => return false,
        }
    }
    return false;
}

/// Whether a ruby container has an annotation of its own.
fn annotated(ruby: *const Box) bool {
    var at = ruby.first;
    while (at) |b| : (at = b.next) {
        if (b.flags.ruby_annotation) return true;
        if (b.flags.ruby_column and annotated(b)) return true;
    }
    return false;
}

/// The width of the text beside the unit `at`, before it (`step` -1) or
/// after it (1), that an annotation may hang over: past the edges of
/// inline boxes but a column's, of a size no larger than `size` - the
/// whole of its item's units there, as Blink takes an item's width.
fn textBeside(items: []const Item, units: []const line.Unit, at: usize, step: isize, size: f32) ?i32 {
    var k: isize = @intCast(at);
    while (true) {
        k += step;
        if (k < 0 or k >= units.len) return null;
        const u = units[@intCast(k)];
        const it = items[u.item];
        switch (it.kind) {
            .open, .close => if (it.box.flags.ruby_column) return null,
            .text => {
                if (u.tab != null or u.end == u.start or it.style.font.size > size) return null;
                var width = u.width;
                var m = k + step;
                while (m >= 0 and m < units.len) : (m += step) {
                    const v = units[@intCast(m)];
                    if (v.item != u.item or v.tab != null) break;
                    width += v.width;
                }
                return width;
            },
            else => return null,
        }
    }
}

/// The room spaces leave before a column of `ruby-overhang: spaces`
/// whose start is unit `at` (Blink's `GetOverhang`), and how wide what
/// it walked back over is: the white space at the end of the text before
/// it - of the ruby's size or less - and of the units of nothing else
/// before that, up to an inline box's edge; where that ends in a
/// fullwidth closing bracket that kerns with nothing after it, half the
/// bracket's font size more, in a middle dot, a quarter. It walks on
/// over a tab, which it counts as nothing: its width is where it stands,
/// which the caller adds (`hangBefore`).
fn roomBefore(text: []const u8, items: []const Item, units: []const line.Unit, at: usize, size: f32, measure: anytype) struct { room: i32 = 0, walked: i32 = 0 } {
    var room: i32 = 0;
    var walked: i32 = 0;
    var first = true;
    var k = at;
    while (k > 0) {
        k -= 1;
        const u = units[k];
        const it = items[u.item];
        switch (it.kind) {
            .open, .close => {
                if (first and !it.box.flags.ruby_column) continue;
                break;
            },
            .text => {
                if (u.end == u.start) break;
                if (u.tab != null) {
                    first = false;
                    continue;
                }
                if (first and it.style.font.size > size) break;
                first = false;
                walked += u.width;
                var sp = u.end;
                while (sp > u.start) {
                    const last = utf8.readLast(text[u.start..sp]);
                    if (!isSpaceSeparator(last.char)) break;
                    sp -= @intCast(last.length);
                }
                if (sp == u.start) {
                    room += u.width;
                    continue;
                }
                if (sp < u.end) room += measure.width(u.item, sp, u.end);
                const last = utf8.readLast(text[u.start..sp]);
                const from = sp - @as(u32, @intCast(last.length));
                const font = seam.fromPx(it.style.font.size);
                if (kerningClass(last.char) == .close and fullWidth(measure, u.item, from, sp, font) and !kernsLast(text, sp, last.char, it.style)) {
                    room += @divTrunc(font, 2);
                } else if (kerningClass(last.char) == .middle) {
                    room += @divTrunc(font, 4);
                }
                break;
            },
            else => break,
        }
    }
    return .{ .room = room, .walked = walked };
}

/// The close of the column before the one whose start is unit `at`,
/// where only text and the edges of inline boxes are between them (Blink's
/// `FindPreviousRubyIndex`); else `units.len`.
pub fn columnBefore(items: []const Item, units: []const line.Unit, at: usize) usize {
    var k = at;
    while (k > 0) {
        k -= 1;
        const it = items[units[k].item];
        switch (it.kind) {
            .open => {},
            .close => if (it.box.flags.ruby_column) return k,
            .text => {},
            else => return units.len,
        }
    }
    return units.len;
}

/// How far an annotation of `ruby-overhang: spaces` whose column closes
/// at unit `at` hangs past its end, at most `most` (Blink's
/// `CommitPendingEndOverhang`): over the white space at the start of
/// the text after it, past the edges of inline boxes, and on over the
/// units of nothing else after that; where that space is followed by a
/// fullwidth opening bracket that kerns with nothing before it, half
/// its font size more, by a middle dot a quarter. Text larger than the
/// ruby, a tab, or another column stops it.
fn roomAfter(text: []const u8, items: []const Item, units: []const line.Unit, at: usize, size: f32, most: i32, measure: anytype) i32 {
    var hung: i32 = 0;
    var rest = most;
    var k = at + 1;
    while (k < units.len and rest > 0) : (k += 1) {
        const u = units[k];
        const it = items[u.item];
        switch (it.kind) {
            .open, .close => if (it.box.flags.ruby_column) break,
            .text => {
                if (u.tab != null or it.style.font.size > size) break;
                if (u.end == u.start) continue;
                var sp = u.start;
                while (sp < u.end) {
                    var next: usize = sp;
                    if (!isSpaceSeparator(utf8.next(text[0..u.end], &next))) break;
                    sp = @intCast(next);
                }
                var room: i32 = if (sp == u.end) u.width else if (sp > u.start) measure.width(u.item, u.start, sp) else 0;
                if (sp < u.end) {
                    var next: usize = sp;
                    const char = utf8.next(text[0..u.end], &next);
                    const font = seam.fromPx(it.style.font.size);
                    if (kerningClass(char) == .open and fullWidth(measure, u.item, sp, @intCast(next), font) and !kernsFirst(text, sp, char, it.style)) {
                        room += @divTrunc(font, 2);
                    } else if (kerningClass(char) == .middle) {
                        room += @divTrunc(font, 4);
                    }
                }
                const take = @min(rest, room);
                hung += take;
                if (sp < u.end) break;
                rest -= take;
            },
            else => break,
        }
    }
    return hung;
}

/// Whether `text` is all white space an annotation may hang over.
pub fn allSpaces(text: []const u8) bool {
    var at: usize = 0;
    while (at < text.len) {
        if (!isSpaceSeparator(utf8.next(text, &at))) return false;
    }
    return true;
}

/// White space an annotation may hang over (Unicode's Zs, Blink's
/// `IsSpaceForRubyOverhang`).
fn isSpaceSeparator(c: u32) bool {
    return switch (c) {
        ' ', 0xA0, 0x1680, 0x2000...0x200A, 0x202F, 0x205F, 0x3000 => true,
        else => false,
    };
}

/// A character's class for kerning fullwidth punctuation (CSS Text 4's
/// text-spacing classes, as Blink sorts them for a Japanese font): a
/// fullwidth opening or closing bracket or quotation mark of CJK Symbols
/// and Punctuation or of the fullwidth forms, its narrow kin, and the
/// characters set in the middle of their square.
const Kerning = enum { other, open, close, middle, open_narrow, close_narrow };

fn kerningClass(c: u32) Kerning {
    return switch (c) {
        0x2018, 0x201C, 0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016, 0x3018, 0x301A, 0x301D, 0xFF08, 0xFF3B, 0xFF5B, 0xFF5F => .open,
        0x2019, 0x201D, 0x3009, 0x300B, 0x300D, 0x300F, 0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F, 0xFF09, 0xFF3D, 0xFF5D, 0xFF60 => .close,
        // Ideographic comma and full stop, as a Japanese font has them.
        0x3001, 0x3002, 0xFF0C, 0xFF0E => .close,
        0x3000, 0xB7, 0x2027, 0x30FB, 0xFF1A, 0xFF1B => .middle,
        '(', '[', '{', 0xFF62 => .open_narrow,
        ')', ']', '}', 0xFF63 => .close_narrow,
        else => .other,
    };
}

/// Whether the closing `char` ending at `end` kerns with what follows
/// it, which takes its blank half (Blink's `ShouldKernLast`): never in
/// `style` of `text-spacing-trim: space-all` (Blink's
/// `CanTrimHanKerningClose`, since 1.67).
fn kernsLast(text: []const u8, end: u32, char: u32, style: *const css.Style) bool {
    if (style.text.text_spacing_trim == .space_all) return false;
    if (kerningClass(char) != .close or end >= text.len) return false;
    var at: usize = end;
    return switch (kerningClass(utf8.next(text, &at))) {
        .close, .middle, .close_narrow => true,
        else => false,
    };
}

/// Whether the opening `char` at `start` kerns with what goes before
/// it (Blink's `ShouldKern`): never in `style` of `text-spacing-trim:
/// space-all` (Blink's `CanTrimHanKerningOpen`, since 1.67).
fn kernsFirst(text: []const u8, start: u32, char: u32, style: *const css.Style) bool {
    if (style.text.text_spacing_trim == .space_all) return false;
    if (kerningClass(char) != .open or start == 0) return false;
    return switch (kerningClass(utf8.readLast(text[0..start]).char)) {
        .open, .middle, .close, .open_narrow => true,
        else => false,
    };
}

/// Whether the character from `start` to `end` of text item `item` is
/// set full width: wider than 0.9 of its font's size (Blink's
/// `IsFullWidthGlyph`).
fn fullWidth(measure: anytype, item: u32, start: u32, end: u32, font: i32) bool {
    return measure.width(item, start, end) * 10 > font * 9;
}

/// A line just built, from `first` of `fragments`: each column on it
/// whole spread over its width - its base's pieces moved apart at their
/// opportunities where its annotation is wider, the base's `ruby-align`
/// sharing out the room as `fit` did -, and its annotations put over
/// the column, as wide as it. `least` holds each annotation's width.
pub fn spread(l: *Layout, text: []const u8, items: []const Item, least: []const i32, fragments: *List(Fragment), first: u32) Error!void {
    var k: usize = first;
    while (k < fragments.len) : (k += 1) {
        const f = fragments.items()[k];
        if (f.kind != .box or !f.has_start or !f.has_end) continue;
        const column = items[f.item].box;
        if (!column.flags.ruby_column) continue;
        // A column bidi cut in parts keeps its pieces where they are.
        var parts: usize = 0;
        for (fragments.items()[first..]) |g| {
            if (g.kind == .box and g.item == f.item) parts += 1;
        }
        if (parts != 1) continue;
        try spreadColumn(l, text, items, least, fragments, first, k);
    }
}

fn spreadColumn(l: *Layout, text: []const u8, items: []const Item, least: []const i32, fragments: *List(Fragment), first: u32, at: usize) Error!void {
    const m = l.memory;
    const f = fragments.items()[at];
    const open = f.item;
    const column = items[open].box;
    var close = open + 1;
    while (close < items.len and !(items[close].kind == .close and items[close].box == column)) close += 1;
    const inside = struct {
        fn of(item: u32, o: u32, c: u32) bool {
            return item > o and item < c;
        }
    }.of;
    const rtl = column.style.text.direction == .rtl;
    const base_left = f.x + column.padding[left];
    const base_width = f.width - column.padding[left] - column.padding[right];
    var widest: i32 = 0;
    for (fragments.items()[first..]) |g| {
        if (g.kind == .atomic and inside(g.item, open, close) and annotationOf(items[g.item], column)) widest = @max(widest, least[g.item]);
    }
    const extra = widest - base_width;
    var region_left = base_left;
    var region_width = base_width;
    if (extra > 0) {
        // The base's pieces, from the left; its text cut at its
        // opportunities.
        var pieces: List(u32) = .{};
        defer pieces.deinit(m);
        var k: usize = first;
        while (k < fragments.len) : (k += 1) {
            const g = fragments.items()[k];
            if (!inside(g.item, open, close) or annotationOf(items[g.item], column)) continue;
            if (g.kind == .text and !g.rtl() and !g.hyphen and !g.tab) k += try cutAtOpportunities(l, text, items, fragments, k);
        }
        k = first;
        while (k < fragments.len) : (k += 1) {
            const g = fragments.items()[k];
            if (g.kind == .text and inside(g.item, open, close)) try pieces.append(m, @intCast(k));
        }
        sortByX(fragments.items(), pieces.items());
        // Where the opportunities are, from the left.
        var marks: List(i32) = .{};
        defer marks.deinit(m);
        var prev = no_char;
        for (pieces.items()) |p| {
            const g = fragments.items()[p];
            const bytes = text[g.start..g.end];
            if (bytes.len == 0) continue;
            var c_at: usize = 0;
            const c = utf8.next(bytes, &c_at);
            if (prev != no_char and opportunity(prev, c)) try marks.append(m, g.x);
            var last_at: usize = 0;
            var last = c;
            while (last_at < bytes.len) last = utf8.next(bytes, &last_at);
            prev = if (g.rtl()) c else last;
        }
        const n: u32 = @intCast(marks.len);
        const s = shares(extra, n, column.style.text.ruby_align);
        region_left = base_left - if (rtl) s.end + s.gap * @as(i32, @intCast(n)) else s.start;
        region_width = base_width + extra;
        if (s.gap > 0) {
            for (fragments.items()[first..]) |*g| {
                if (!inside(g.item, open, close) or annotationOf(items[g.item], column)) continue;
                const x0 = shifted(marks.items(), g.x, s.gap, rtl, false);
                if (g.kind == .box) {
                    const x1 = shifted(marks.items(), g.x + g.width, s.gap, rtl, true);
                    g.width = g.width + x1 - x0;
                }
                g.x += x0;
            }
        }
        // Over the ends of its line: not hung over what is not there.
        var line_left: i32 = std.math.maxInt(i32);
        var line_right: i32 = std.math.minInt(i32);
        for (fragments.items()[first..]) |g| {
            if (g.kind == .atomic and items[g.item].box.flags.ruby_annotation) continue;
            if (g.kind == .out) continue;
            line_left = @min(line_left, g.x);
            line_right = @max(line_right, g.x + g.width);
        }
        if (region_left + region_width > line_right) region_left = line_right - region_width;
        if (region_left < line_left) region_left = line_left;
    }
    for (fragments.items()[first..]) |*g| {
        if (g.kind != .atomic or !inside(g.item, open, close) or !annotationOf(items[g.item], column)) continue;
        const b = items[g.item].box;
        g.x = region_left + b.margin[left];
        g.width = @max(b.width, region_width - b.margin[left] - b.margin[right]);
    }
}

/// How far what begins at `x` moves: `gap` for each opportunity left of
/// it, one at `x` too - for content read from right to left, back for
/// each right of it. What ends at `x` (`end`) is before one there.
fn shifted(marks: []const i32, x: i32, gap: i32, rtl: bool, end: bool) i32 {
    var count: i32 = 0;
    for (marks) |mark| {
        if (rtl) {
            if (mark > x or (mark == x and end)) count += 1;
        } else {
            if (mark < x or (mark == x and !end)) count += 1;
        }
    }
    return if (rtl) -gap * count else gap * count;
}

/// The fragments at `indices` put in order of where they are, from the
/// left.
fn sortByX(fragments: []const Fragment, indices: []u32) void {
    const Context = struct {
        frags: []const Fragment,
        fn less(ctx: @This(), a: u32, b: u32) bool {
            return ctx.frags[a].x < ctx.frags[b].x;
        }
    };
    std.sort.insertion(u32, indices, Context{ .frags = fragments }, Context.less);
}

/// The text fragment at `at`, read from left to right, cut into pieces
/// at its opportunities, each measured; how many were put in after it.
fn cutAtOpportunities(l: *Layout, text: []const u8, items: []const Item, fragments: *List(Fragment), at: usize) Error!usize {
    const m = l.memory;
    const f = fragments.items()[at];
    const item = items[f.item];
    const face = item.face orelse return 0;
    const spacing = line.spacingOf(l, item.style);
    var cuts: [64]u32 = undefined;
    var count: usize = 0;
    var prev = no_char;
    var i: usize = f.start;
    while (i < f.end and count < cuts.len) {
        const here = i;
        const c = utf8.next(text[0..f.end], &i);
        if (prev != no_char and opportunity(prev, c)) {
            cuts[count] = @intCast(here);
            count += 1;
        }
        prev = c;
    }
    if (count == 0) return 0;
    var x = f.x;
    var from = f.start;
    for (0..count + 1) |p| {
        const to = if (p < count) cuts[p] else f.end;
        var piece = f;
        piece.start = from;
        piece.end = to;
        piece.x = x;
        piece.width = l.fonts.widthRead(face.font, text[from..to], spacing, false);
        if (p == 0) fragments.items()[at] = piece else try fragments.insert(m, at + p, piece);
        x += piece.width;
        from = to;
    }
    return count;
}

/// The annotations on the lines of a block just laid out: each as wide
/// as `spread` made its fragment, what it holds set in that room as its
/// own `ruby-align` says.
pub fn place(l: *Layout, out: *box_mod.Lines) Error!void {
    for (out.lines) |ln| {
        const frags = out.fragments[ln.first..][0..ln.count];
        for (frags) |*f| {
            if (f.kind != .atomic) continue;
            const b = out.items[f.item].box;
            if (!b.flags.ruby_annotation) continue;
            setApart(out.items, frags, f);
            try toContentArea(l, b, f);
            if (f.width <= b.width) continue;
            b.width = f.width;
            if (b.lines) |lines| try alignContent(l, b, lines);
        }
    }
}

/// An annotation `b`, its fragment `f`, as high as its font's content
/// area, as Blink's box is - an inline box's -, where it has no padding,
/// border or margin over or under it: laid out as high as its text's em
/// boxes (`line.heightOf`), it grows up past its first line's baseline
/// and down past its last's as far as its font reaches past them, what
/// it holds staying where it was. Laid out, and placed on its line, as
/// high as before. One of text alone, and in the frame of its line - not
/// an inter-character one, nor one of another writing mode. Since 1.63;
/// down a column too since 1.64.
fn toContentArea(l: *Layout, b: *Box, f: *Fragment) Error!void {
    b.grown = .{ 0, 0 };
    if (b.flags.ruby_inter or frame_mod.crossing(l, b) or line.boxedAnnotation(b)) return;
    const ls = b.lines orelse return;
    if (ls.lines.len == 0) return;
    // Its text alone: one holding an inline block keeps its box.
    for (ls.fragments) |g| {
        if (g.kind != .text and g.kind != .box) return;
    }
    const face = try l.face(b.style.font);
    // Down a column, its font's line split about the line its text
    // stands on, as its line's are (`seam.Orientation.sides`).
    const sides = if (b.frame.vertical()) line.orientationIn(b.style.text.writing_mode, b.style).sides(&face.metrics) else [2]i32{ face.metrics.ascent, face.metrics.descent };
    const first = ls.lines[0];
    const last = ls.lines[ls.lines.len - 1];
    const up = @max(0, sides[0] - (first.top + first.baseline));
    const down = @max(0, sides[1] - (b.height - (last.top + last.baseline)));
    if (up != 0 or down != 0) {
        b.height += up + down;
        f.y -= up;
        f.height = b.height;
        if (b.first_baseline) |v| b.first_baseline = v + up;
        if (b.last_baseline) |v| b.last_baseline = v + up;
        for (ls.lines) |*ln| ln.top += up;
    }
    // What it grew by in all, its lines starting at its top as laid out:
    // the same whether grown now or when it was laid out before.
    b.grown = .{ first.top + up, @max(0, b.height - (last.top + up + last.height)) };
}

/// An annotation `a` put on the line's top or bottom with inline blocks
/// of its base there (`vertical`), and those inline blocks, set apart:
/// the one over or under the others.
fn setApart(items: []const Item, frags: []Fragment, a: *Fragment) void {
    const b = items[a.item].box;
    var open = a.item;
    while (open > 0 and !(items[open].kind == .open and items[open].box == b.parent)) open -= 1;
    var top: i32 = 0;
    var bottom: i32 = 0;
    for (frags) |g| {
        if (g.kind != .atomic or g.item <= open or g.item >= a.item) continue;
        const x = items[g.item].box;
        if (x.flags.ruby_annotation) continue;
        const height = x.margin[box_mod.top] + x.height + x.margin[box_mod.bottom];
        switch (x.style.box.vertical_align.kind) {
            .top => top = @max(top, height),
            .bottom => bottom = @max(bottom, height),
            else => {},
        }
    }
    if (top == 0 and bottom == 0) return;
    const outer = if (b.style.text.visibility == .collapse) 0 else b.margin[box_mod.top] + b.height + b.margin[box_mod.bottom];
    const under = isUnder(b, false);
    const edge: css.VerticalAlignKind = if (top > 0) .top else .bottom;
    // Over the base: it goes down past the annotation at the top, stays
    // at the bottom; under it: the annotation goes down past it, and the
    // base up at the bottom.
    if (under) a.y += if (top > 0) top else bottom;
    const shift: i32 = if (!under and top > 0) outer else if (under and top == 0) -outer else 0;
    if (shift == 0) return;
    for (frags) |*g| {
        if (g.kind != .atomic or g.item <= open or g.item >= a.item) continue;
        const x = items[g.item].box;
        if (!x.flags.ruby_annotation and x.style.box.vertical_align.kind == edge) g.y += shift;
    }
}

/// An annotation's lines set in its content box, wider than they were
/// laid out in: each line's room shared out as its `ruby-align` says.
fn alignContent(l: *Layout, b: *Box, lines: *box_mod.Lines) Error!void {
    const m = l.memory;
    const how = b.style.text.ruby_align;
    const rtl = b.style.text.direction == .rtl;
    var all: List(Fragment) = .{};
    defer all.deinit(m);
    const new_lines = l.pool.alloc(box_mod.Line, lines.lines.len) orelse return error.OutOfMemory;
    for (lines.lines, new_lines) |ln, *nl| {
        nl.* = ln;
        nl.first = @intCast(all.len);
        const first: u32 = @intCast(all.len);
        try all.appendSlice(m, lines.fragments[ln.first..][0..ln.count]);
        var k: usize = first;
        while (k < all.len) : (k += 1) {
            const g = all.items()[k];
            if (g.kind == .text and !g.rtl() and !g.hyphen and !g.tab) k += try cutAtOpportunities(l, lines.text, lines.items, &all, k);
        }
        nl.count = @as(u32, @intCast(all.len)) - first;
        const frags = all.items()[first..];
        var pieces: List(u32) = .{};
        defer pieces.deinit(m);
        for (frags, 0..) |g, p| {
            if (g.kind == .text) try pieces.append(m, @intCast(p));
        }
        sortByX(frags, pieces.items());
        var marks: List(i32) = .{};
        defer marks.deinit(m);
        var prev = no_char;
        for (pieces.items()) |p| {
            const g = frags[p];
            const bytes = lines.text[g.start..g.end];
            if (bytes.len == 0) continue;
            var c_at: usize = 0;
            const c = utf8.next(bytes, &c_at);
            if (prev != no_char and opportunity(prev, c)) try marks.append(m, g.x);
            var last_at: usize = 0;
            var last = c;
            while (last_at < bytes.len) last = utf8.next(bytes, &last_at);
            prev = if (g.rtl()) c else last;
        }
        const n: u32 = @intCast(marks.len);
        // What the line had of its room, and what it has now.
        var used: i32 = 0;
        for (frags) |g| used = @max(used, g.x + g.width);
        const room = b.contentWidth() - used;
        const s = shares(room, n, how);
        const lead = if (rtl) s.end + s.gap * @as(i32, @intCast(n)) else s.start;
        for (frags) |*g| {
            const x0 = lead + shifted(marks.items(), g.x, s.gap, rtl, false);
            if (g.kind == .box) {
                const x1 = lead + shifted(marks.items(), g.x + g.width, s.gap, rtl, true);
                g.width = g.width + x1 - x0;
            }
            g.x += x0;
            if (g.kind == .atomic) lines.items[g.item].box.x += x0;
        }
    }
    const fragments = l.pool.alloc(Fragment, all.len) orelse return error.OutOfMemory;
    @memcpy(fragments, all.items());
    lines.fragments = fragments;
    lines.lines = new_lines;
}

// --- tests ---------------------------------------------------------------------

test "ruby-align shares the room as Gecko and the spec do" {
    const t = std.testing;
    try t.expectEqual(Shares{ .start = 32, .end = 32 }, shares(64, 0, .space_around));
    try t.expectEqual(Shares{ .start = 16, .gap = 32, .end = 16 }, shares(64, 1, .space_around));
    try t.expectEqual(Shares{ .gap = 32, .end = 0 }, shares(64, 2, .space_between));
    try t.expectEqual(Shares{ .start = 32, .end = 32 }, shares(64, 0, .space_between));
    try t.expectEqual(Shares{ .end = 64 }, shares(64, 3, .start));
    try t.expectEqual(Shares{ .start = 32, .end = 32 }, shares(64, 3, .center));
    try t.expectEqual(Shares{}, shares(-5, 3, .center));
}

test "opportunities: after a space, beside a CJK character" {
    const t = std.testing;
    var prev = no_char;
    try t.expectEqual(@as(u32, 2), opportunitiesIn("X X X", &prev));
    prev = no_char;
    try t.expectEqual(@as(u32, 2), opportunitiesIn("漢字か", &prev));
    prev = no_char;
    try t.expectEqual(@as(u32, 0), opportunitiesIn("base", &prev));
}
