// SPDX-License-Identifier: MIT
//! A block's inline content laid out in lines (CSS 2's 9.4.2 and 10.8,
//! CSS Text 3, CSS Inline 3).
//!
//! **The content** is gathered into one text and a list of items
//! (`collect`): each run of text a range of the text, each inline box
//! its beginning and its end, each inline block a U+FFFC in the text
//! and an item, each `<br>` a forced break. White space is collapsed as
//! it goes, as CSS Text's `white-space-collapse` says, across the edges
//! of inline boxes: a space after a space is dropped, and so is one at
//! the start of a line; a line feed is a space, or, where breaks are
//! kept, a forced break. Its characters are written then as
//! `text-transform` asks (`transform.zig`): the lines break, are measured
//! and drawn as they are written. Where a character came to more
//! characters, or to one of another length, an anchor keeps where it was
//! (`box.Anchor`), so that a place in the lines is found in the source
//! again (`sourceOf`) and what was marked is copied as the source has it
//! (`Walk`).
//!
//! **Breaking.** The text's soft wrap opportunities are Unicode's (UAX
//! #14, utility's `lineBreaks`, tailored by `line-break` and
//! `word-break`), none inside text that does not wrap; each inline
//! block has one before and after it. The content is cut into units at
//! them, each measured once through the text seam, and lines are filled
//! as far as they go: a unit that does not fit goes to the next line
//! with what follows it, unless nothing before it on the line could be
//! broken from it, when it overflows. A space at the end of a line hangs
//! and is not counted.
//!
//! **A tab**, where white space is kept, is a unit of its own, as wide
//! as it takes to reach its next stop from where it stands on its line
//! (`Tab`, CSS Text 3's 4.2): the stops are every `tab-size` - spaces of
//! the block's font with the block's letter and word spacing, or a
//! length - from the start of the block's content, before the line is
//! put at its side, and a tab that would come nearer its stop than half
//! a `0` goes on to the next. Its width is worked out where the lines
//! are broken, the least and greatest widths are measured, and the line
//! is built; it hangs at a line's end as a space does, and is drawn as
//! nothing but the room it takes.
//!
//! **A line** is then measured exactly - the part of each text on it in
//! one piece, as graphics will draw it -, put at its side by
//! `text-align` - a justified line by the word spacing graphics adds -,
//! its first line moved by `text-indent`, and given its height: each
//! inline box's ascent and descent with half its leading on each side,
//! as Blink rounds them, put on the baseline `vertical-align` sets it
//! at, the block's own font and line height (the strut) among them. A
//! line of nothing that takes room - no text, no inline block, no break,
//! no inline box with margins, borders or paddings - has no height.
//!
//! Not yet: bidi, soft hyphens shown, breaking inside a word
//! (`overflow-wrap`), `text-wrap: balance` and `pretty`, the quirks of
//! line height.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const unicode = @import("sdk").utility.unicode;
const utf8 = @import("sdk").utility.utf8;
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const counters = @import("counters.zig");
const transform = @import("transform.zig");

const Box = box_mod.Box;
const Face = box_mod.Face;
const Item = box_mod.Item;
const Layout = flow.Layout;
const Error = flow.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

pub const Result = struct {
    height: i32 = 0,
    /// A line takes room.
    nonempty: bool = false,
    first_baseline: i32 = 0,
    last_baseline: i32 = 0,
};

const none: u32 = std.math.maxInt(u32);

/// How an item sits on the line: its ascent and descent with their
/// leading, and its baseline's distance below the block's.
const Vertical = struct {
    /// The inline box it is in (an `open` item's index), or `none` for
    /// the block's own.
    parent: u32 = none,
    ascent: i32 = 0,
    descent: i32 = 0,
    shift: i32 = 0,
    /// The font's own ascent and descent: an inline box's content area.
    font_ascent: i32 = 0,
    font_descent: i32 = 0,
    /// `vertical-align: top` or `bottom`: put on the line's edge once
    /// its height is known.
    edge: enum(u2) { no, top, bottom } = .no,
};

/// A block's inline content gathered.
const Content = struct {
    l: *Layout,
    block: *Box,
    inner: flow.Containing,
    text: List(u8) = .{},
    items: List(Item) = .{},
    vertical: List(Vertical) = .{},
    /// For the least and greatest widths: inline blocks not laid out,
    /// their contributions in `least`.
    sizing: bool = false,
    least: List(i32) = .{},
    /// The last character put in was a space that collapses, or nothing
    /// has been: a collapsible space now is dropped.
    after_space: bool = true,
    /// The open inline boxes: their `open` items.
    stack: List(u32) = .{},
    root: Vertical = .{},
    block_face: *const Face = undefined,
    /// The characters `text-transform` wrote otherwise.
    anchors: List(box_mod.Anchor) = .{},
    /// Where in the text the words go on from: after the last forced
    /// break.
    word_start: u32 = 0,
    /// Where in the text a `ς` stands that `lowercase` wrote for a
    /// capital sigma with no letter after it in its box's text: the text
    /// that follows says whether its word ended there (`settleSigma`).
    sigma: ?u32 = null,

    fn deinit(c: *Content) void {
        const m = c.l.memory;
        c.text.deinit(m);
        c.items.deinit(m);
        c.vertical.deinit(m);
        c.least.deinit(m);
        c.stack.deinit(m);
        c.anchors.deinit(m);
    }

    fn parentIndex(c: *const Content) u32 {
        return if (c.stack.len > 0) c.stack.items()[c.stack.len - 1] else none;
    }

    fn parentVertical(c: *const Content) *const Vertical {
        const p = c.parentIndex();
        return if (p == none) &c.root else &c.vertical.items()[p];
    }

    fn addItem(c: *Content, item: Item, v: Vertical) Error!u32 {
        const m = c.l.memory;
        try c.items.append(m, item);
        try c.vertical.append(m, v);
        try c.least.append(m, item.width);
        return @intCast(c.items.len - 1);
    }

    /// The inline content of `parent`, in order.
    fn collect(c: *Content, parent: *Box) Error!void {
        var child = parent.first;
        while (child) |b| : (child = b.next) try c.collectOne(b);
    }

    fn collectOne(c: *Content, b: *Box) Error!void {
        switch (b.kind) {
            .text => try c.addText(b),
            .line_break => {
                var v = c.textVertical();
                v.parent = c.parentIndex();
                const at: u32 = @intCast(c.text.len);
                _ = try c.addItem(.{ .kind = .line_break, .box = b, .start = at, .end = at }, v);
                c.after_space = true;
                c.word_start = at;
                c.sigma = null;
            },
            .@"inline" => {
                flow.resolveEdges(c.l, b, c.inner.width);
                const face = try c.l.face(b.style.font);
                const parent = c.parentVertical().*;
                var v = verticalOf(c.l, b.style, face);
                v.parent = c.parentIndex();
                placeVertically(c.l, &v, b.style, &parent, c.parentFace());
                const at: u32 = @intCast(c.text.len);
                const start = b.margin[left] + b.border[left] + b.padding[left];
                const index = try c.addItem(.{ .kind = .open, .box = b, .start = at, .end = at, .face = face, .width = start }, v);
                try c.stack.append(c.l.memory, index);
                try c.collect(b);
                _ = c.stack.pop();
                const end_at: u32 = @intCast(c.text.len);
                const end = b.margin[right] + b.border[right] + b.padding[right];
                _ = try c.addItem(.{ .kind = .close, .box = b, .start = end_at, .end = end_at, .face = face, .width = end }, v);
            },
            .inline_block => {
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
                    width = b.margin[left] + b.width + b.margin[right];
                    least = width;
                    const outer = b.margin[top] + b.height + b.margin[bottom];
                    // Its baseline: its last line's, else its bottom
                    // margin edge.
                    const baseline: i32 = if (b.last_baseline != null and b.style.box.overflow_x == .visible and b.style.box.overflow_y == .visible and !b.flags.replaced) b.margin[top] + b.last_baseline.? else outer;
                    v.ascent = baseline;
                    v.descent = outer - baseline;
                    v.font_ascent = v.ascent;
                    v.font_descent = v.descent;
                    const parent = c.parentVertical().*;
                    placeVertically(c.l, &v, b.style, &parent, c.parentFace());
                }
                const index = try c.addItem(.{ .kind = .atomic, .box = b, .start = at, .end = @intCast(c.text.len), .width = width }, v);
                c.least.items()[index] = least;
                c.after_space = false;
            },
            .block => {},
        }
    }

    /// The font of the inline box things are put in now: the block's
    /// for its root inline box.
    fn parentFace(c: *const Content) *const Face {
        const p = c.parentIndex();
        return if (p == none) c.block_face else c.items.items()[p].face.?;
    }

    /// How text in the innermost open box sits: on that box's baseline.
    fn textVertical(c: *const Content) Vertical {
        const p = c.parentVertical();
        return .{ .ascent = p.ascent, .descent = p.descent, .shift = p.shift, .font_ascent = p.font_ascent, .font_descent = p.font_descent };
    }

    /// A run of text, its white space collapsed and its characters
    /// transformed as its style says; a line feed kept is a forced break
    /// between two runs.
    fn addText(c: *Content, b: *Box) Error!void {
        const m = c.l.memory;
        const face = try c.l.face(b.style.font);
        const collapse = b.style.text.white_space_collapse;
        const t = b.style.text.text_transform;
        const transforming = transform.active(t);
        var v = c.textVertical();
        v.parent = c.parentIndex();
        var start: u32 = @intCast(c.text.len);
        var run = Run{ .source = 0, .after_space = c.after_space };
        const text = b.text;
        c.settleSigma(text);
        // The letters `capitalize` puts in title case, in order.
        var capitals: List(u32) = .{};
        defer capitals.deinit(m);
        if (t.kind == .capitalize) try transform.capitals(m, c.text.items()[c.word_start..], text, &capitals);
        var next_capital: usize = 0;
        var i: usize = 0;
        while (i < text.len) {
            const ch = text[i];
            if (!isSpace(ch)) {
                c.after_space = false;
                if (!transforming) {
                    try c.text.append(m, ch);
                    i += 1;
                    continue;
                }
                const read = utf8.read(text[i..]);
                const length = @max(1, read.length);
                const title = next_capital < capitals.len and capitals.items()[next_capital] == i;
                if (title) next_capital += 1;
                const final = t.kind == .lowercase and read.char == capital_sigma and
                    unicode.finalSigma(c.text.items()[c.word_start..], text[i + length ..]);
                // Its word may go on in the next box's text.
                if (final and onlyIgnorable(text[i + length ..])) c.sigma = @intCast(c.text.len);
                try c.putTransformed(t, text[i..][0..length], read.char, title, final, i);
                i += length;
                continue;
            }
            i += 1;
            switch (collapse) {
                .collapse => {
                    if (c.after_space) continue;
                    try c.text.append(m, ' ');
                    c.after_space = true;
                },
                .preserve_breaks => {
                    if (ch == '\n') {
                        // The spaces before a kept break go.
                        while (c.text.len > start and c.text.items()[c.text.len - 1] == ' ') c.text.len -= 1;
                        try c.endRun(b, face, v, start, run);
                        const at: u32 = @intCast(c.text.len);
                        _ = try c.addItem(.{ .kind = .line_break, .box = b, .start = at, .end = at }, v);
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
                    if (ch == '\n') {
                        try c.endRun(b, face, v, start, run);
                        const at: u32 = @intCast(c.text.len);
                        _ = try c.addItem(.{ .kind = .line_break, .box = b, .start = at, .end = at }, v);
                        start = at;
                        c.word_start = at;
                        c.after_space = false;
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
        try c.endRun(b, face, v, start, run);
    }

    /// What a box's `text` begins with decides of a `ς` before it
    /// (`sigma`): a letter goes on with its word, so it is a `σ` after
    /// all; anything else but what a word's case reads past ends the
    /// word. A text of nothing but that leaves it to the text after.
    fn settleSigma(c: *Content, text: []const u8) void {
        const at = c.sigma orelse return;
        var i: usize = 0;
        while (i < text.len) {
            const char = utf8.next(text, &i);
            if (unicode.caseIgnorable(char)) continue;
            c.sigma = null;
            if (!unicode.cased(char)) return;
            // `ς` and `σ`, U+03C2 and U+03C3, differ in their last byte.
            const bytes = c.text.items()[at..][0..2];
            if (bytes[0] == 0xCF and bytes[1] == 0x82) bytes[1] = 0x83;
            return;
        }
    }

    /// A character of a box's text, `bytes` at `source` in it, written as
    /// `t` transforms it - `title` and `final` as `transform.apply` takes
    /// them; where that is not one character of its own length, an anchor
    /// keeps where it went.
    fn putTransformed(c: *Content, t: css.TextTransform, bytes: []const u8, char: u32, title: bool, final: bool, source: usize) Error!void {
        const m = c.l.memory;
        var chars: [3]u32 = undefined;
        const out = transform.apply(t, char, title, final, &chars);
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

    /// White space kept, the byte `ch` at `source`: a space in full width
    /// where `t` asks for it, which only kept white space is written in.
    fn putKept(c: *Content, t: css.TextTransform, ch: u8, source: usize) Error!void {
        if (t.full_width and ch == ' ') return c.putTransformed(t, " ", ' ', false, false, source);
        try c.text.append(c.l.memory, ch);
    }

    /// Where a run began in its box's text, and the collapsing then.
    const Run = struct { source: u32, after_space: bool };

    fn endRun(c: *Content, b: *Box, face: *const Face, v: Vertical, start: u32, run: Run) Error!void {
        const end: u32 = @intCast(c.text.len);
        if (end == start) return;
        _ = try c.addItem(.{ .kind = .text, .box = b, .start = start, .end = end, .face = face, .source = run.source, .after_space = run.after_space }, v);
    }
};

fn isSpace(ch: u8) bool {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == '\x0C';
}

/// The capital sigma, which `lowercase` lowers to `ς` at a word's end.
const capital_sigma: u32 = 0x3A3;

/// Whether `text` holds nothing but what a word's case reads past
/// (utility's `caseIgnorable`).
fn onlyIgnorable(text: []const u8) bool {
    var at: usize = 0;
    while (at < text.len) {
        if (!unicode.caseIgnorable(utf8.next(text, &at))) return false;
    }
    return true;
}

/// A walk through a text item's source beside the block's text it came
/// to: its white space collapsed again from where the item began, as
/// `addText` collapsed it, and a character `text-transform` wrote
/// otherwise taken whole, as its anchor says.
pub const Walk = struct {
    src: []const u8,
    collapse: css.WhiteSpaceCollapse,
    /// The anchors from the first at or after the item's start.
    anchors: []const box_mod.Anchor,
    /// The item's end in the block's text.
    end: u32,
    /// The next byte of the source, the byte of the block's text it
    /// comes to, and whether a space that collapses was put in last.
    i: usize,
    out: u32,
    after: bool,

    pub fn of(anchors: []const box_mod.Anchor, item: *const Item) Walk {
        var low: usize = 0;
        var high: usize = anchors.len;
        while (low < high) {
            const middle = low + (high - low) / 2;
            if (anchors[middle].start < item.start) low = middle + 1 else high = middle;
        }
        return .{
            .src = item.box.text,
            .collapse = item.box.style.text.white_space_collapse,
            .anchors = anchors[low..],
            .end = item.end,
            .i = item.source,
            .out = item.start,
            .after = item.after_space,
        };
    }

    /// A byte of the source, a character an anchor holds, or a white
    /// space, and what it came to in the block's text - nothing for a
    /// space that collapsed.
    pub const Step = struct {
        from: usize,
        to: usize,
        start: u32,
        end: u32,
        /// White space, as it was collapsed or kept.
        space: bool,
        /// A character `text-transform` wrote otherwise.
        anchored: bool = false,
    };

    /// The next step; null at the item's end: its end in the block's
    /// text, a line feed kept, or the end of its source.
    pub fn next(w: *Walk) ?Step {
        if (w.i >= w.src.len or w.out >= w.end) return null;
        const from = w.i;
        const start = w.out;
        if (w.anchors.len > 0 and w.anchors[0].source == from and w.anchors[0].start == start) {
            const a = w.anchors[0];
            w.anchors = w.anchors[1..];
            w.i = a.source_end;
            w.out = a.end;
            w.after = false;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = isSpace(w.src[from]), .anchored = true };
        }
        const ch = w.src[from];
        if (!isSpace(ch)) {
            w.i += 1;
            w.out += 1;
            w.after = false;
            return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = false };
        }
        switch (w.collapse) {
            .collapse, .preserve_breaks => {
                if (w.collapse == .preserve_breaks and ch == '\n') return null;
                if (!w.after) {
                    w.out += 1;
                    w.after = true;
                }
            },
            .preserve, .break_spaces => {
                if (ch == '\n') return null;
                w.out += 1;
            },
            .preserve_spaces => w.out += 1,
        }
        w.i += 1;
        return .{ .from = from, .to = w.i, .start = start, .end = w.out, .space = true };
    }
};

/// The byte of its box's text that the place `at` of a text item's text
/// - a byte of the block's text, from `item.start` to `item.end` - came
/// from; a place inside the characters a transformed one came to is
/// that one's start. `anchors` are the block's.
pub fn sourceOf(anchors: []const box_mod.Anchor, item: *const Item, at: u32) u32 {
    var w = Walk.of(anchors, item);
    while (w.out < at) {
        const step = w.next() orelse break;
        if (step.end > at) return @intCast(step.from);
    }
    // Past the spaces that went, to the character the place is at.
    if (w.collapse == .collapse or w.collapse == .preserve_breaks) {
        while (w.i < w.src.len and w.after and isSpace(w.src[w.i]) and w.src[w.i] != '\n') w.i += 1;
    }
    return @intCast(w.i);
}

/// The used line height of a box in `face`: `normal` the font's own,
/// a number times the font's size, a length as it is.
pub fn lineHeight(style: *const css.Style, face: *const Face) i32 {
    const lh = style.font.line_height;
    return switch (lh.kind) {
        .normal => face.metrics.normalLineHeight(),
        .number => seam.fromPx(lh.value * style.font.size),
        .length => seam.fromPx(lh.value),
    };
}

/// A box's ascent and descent with its leading, half above and half
/// below, the half above rounded towards zero, as Blink splits it.
fn verticalOf(l: *Layout, style: *const css.Style, face: *const Face) Vertical {
    _ = l;
    const a = face.metrics.ascent;
    const d = face.metrics.descent;
    const lead = lineHeight(style, face) - (a + d);
    const above = @divTrunc(lead, 2);
    return .{ .ascent = a + above, .descent = d + (lead - above), .font_ascent = a, .font_descent = d };
}

/// Where `vertical-align` puts a box's baseline against its parent's.
fn placeVertically(l: *Layout, v: *Vertical, style: *const css.Style, parent: *const Vertical, parent_face: *const Face) void {
    const va = style.box.vertical_align;
    const size = parent_face.size;
    const x_height = parent_face.metrics.x_height;
    v.shift = parent.shift + switch (va.kind) {
        .baseline => 0,
        .sub => @divTrunc(size, 5) + seam.unit,
        .super => -(@divTrunc(size, 3) + seam.unit),
        .text_top => -parent.font_ascent + v.ascent,
        .text_bottom => parent.font_descent - v.descent,
        .middle => -@divTrunc(x_height, 2) - @divTrunc(v.descent - v.ascent, 2),
        .length => -l.length(va.value, v.ascent + v.descent),
        .top, .bottom => 0,
    };
    v.edge = switch (va.kind) {
        .top => .top,
        .bottom => .bottom,
        else => .no,
    };
}

/// A piece the content is cut into for breaking: an edge, an inline
/// block, a forced break, or text from one soft wrap opportunity to
/// the next within one item.
const Unit = struct {
    item: u32,
    start: u32 = 0,
    end: u32 = 0,
    width: i32 = 0,
    /// Its least width, for the least of the block (an inline block's).
    least: i32 = 0,
    /// What hangs at its end if a line breaks after it: its spaces.
    hang: i32 = 0,
    /// A line may break before it.
    break_before: bool = false,
    forced: bool = false,
    /// A tab kept: its width is where it stands on its line makes it
    /// (`widthAt`), and `width`, `least` and `hang` are not read.
    tab: ?Tab = null,
};

/// A tab where white space is kept (CSS Text 3's 4.2): as wide as it
/// takes to reach the next of its stops, every `size` from the start of
/// the block's content box, and not nearer than `min` to it, else to
/// the stop after.
const Tab = struct {
    size: i32,
    min: i32,
    /// It hangs at the end of a line, as a space does.
    hangs: bool,

    fn width(t: Tab, x: i32) i32 {
        if (t.size <= 0) return 0;
        var w = t.size - @mod(x, t.size);
        if (w < t.min) w += t.size;
        return w;
    }
};

/// The tabs of text in `style`, `face` its font: `tab-size` spaces of
/// the block's font, each with the block's letter and word spacing, or
/// a length; none nearer its stop than half the text's own `0`.
fn tabOf(c: *const Content, style: *const css.Style, face: *const Face) Tab {
    const ts = style.text.tab_size;
    const size = if (ts.is_length) seam.fromPx(ts.value) else blk: {
        const spacing = spacingOf(c.l, c.block.style);
        const space = c.block_face.metrics.space + spacing.letter + spacing.word;
        break :blk seam.fromPx(ts.value * @as(f32, @floatFromInt(space)) / @as(f32, @floatFromInt(seam.unit)));
    };
    const zero = if (face.metrics.zero > 0) face.metrics.zero else face.metrics.space;
    return .{ .size = size, .min = @divTrunc(zero, 2), .hangs = style.text.white_space_collapse != .break_spaces };
}

/// A unit's width where it begins `x` from the start of the block's
/// content.
fn widthAt(u: Unit, x: i32) i32 {
    return if (u.tab) |t| t.width(x) else u.width;
}

/// What hangs at the end of a line that ends with `u`, `width` wide,
/// where `before` hung at the end of the unit before: a tab, and spaces
/// with nothing else in their unit, hang with what hung before them.
fn hangAfter(u: Unit, width: i32, before: i32) i32 {
    if (u.tab) |t| return if (t.hangs) before + width else 0;
    if (u.hang > 0 and u.hang == u.width) return before + u.hang;
    return u.hang;
}

fn spacingOf(l: *Layout, style: *const css.Style) seam.Spacing {
    const t = style.text;
    const size = seam.fromPx(style.font.size);
    return .{
        .letter = if (t.letter_spacing.normal) 0 else l.length(t.letter_spacing.value, size),
        .word = l.length(t.word_spacing, size),
    };
}

fn tailoringOf(style: *const css.Style) unicode.LineTailoring {
    const t = style.text;
    return .{
        .strictness = switch (t.line_break) {
            .strict => .strict,
            .loose => .loose,
            .anywhere => .anywhere,
            else => .normal,
        },
        .word_break = switch (t.word_break) {
            .break_all => .break_all,
            .keep_all => .keep_all,
            else => .normal,
        },
        .soft_hyphens = t.hyphens != .none,
    };
}

/// Whether text in `style` may wrap.
fn wraps(style: *const css.Style) bool {
    return style.text.text_wrap_mode == .wrap;
}

/// The content cut into units, each measured.
fn unitsOf(c: *Content, units: *List(Unit)) Error!void {
    const l = c.l;
    const m = l.memory;
    const text = c.text.items();
    // The soft wrap opportunities, in order.
    var breaks: List(u32) = .{};
    defer breaks.deinit(m);
    var it = unicode.lineBreaks(text, tailoringOf(c.block.style));
    while (it.next()) |br| {
        if (br.at >= text.len) break;
        try breaks.append(m, @intCast(br.at));
    }
    // Those inside text that does not wrap dropped: a line may break
    // between two characters only where both may wrap - an inline
    // block's by the box it is in.
    const items = c.items.items();
    const may_wrap = m.alloc(bool, text.len) orelse return error.OutOfMemory;
    defer m.free(bool, may_wrap);
    @memset(may_wrap, wraps(c.block.style));
    for (items, 0..) |item, index| {
        const style = switch (item.kind) {
            .text => item.box.style,
            .atomic => blk: {
                const parent = c.vertical.items()[index].parent;
                break :blk if (parent == none) c.block.style else items[parent].box.style;
            },
            else => continue,
        };
        @memset(may_wrap[item.start..item.end], wraps(style));
    }
    var kept: usize = 0;
    for (breaks.items()) |at| {
        if (at == 0 or !may_wrap[at - 1] or !may_wrap[at]) continue;
        breaks.items()[kept] = at;
        kept += 1;
    }
    breaks.len = kept;

    var next_break: usize = 0;
    var claimed: u32 = none;
    // The unit after an inline block may begin a line.
    var force_next = false;
    for (items, 0..) |item, index| {
        const i: u32 = @intCast(index);
        switch (item.kind) {
            .open, .atomic => {
                var u = Unit{ .item = i, .start = item.start, .end = item.end, .width = item.width, .least = c.least.items()[index] };
                while (next_break < breaks.len and breaks.items()[next_break] < item.start) next_break += 1;
                if (next_break < breaks.len and breaks.items()[next_break] == item.start and claimed != item.start) {
                    u.break_before = true;
                    claimed = item.start;
                }
                if (item.kind == .atomic and may_wrap[item.start] and item.start > 0 and claimed != item.start) {
                    // Always a soft wrap opportunity beside an inline
                    // block (CSS Text 3's 5.1), where it may wrap.
                    u.break_before = true;
                    claimed = item.start;
                }
                if (force_next and claimed != item.start) {
                    u.break_before = true;
                    claimed = item.start;
                }
                force_next = item.kind == .atomic and may_wrap[item.start];
                try units.append(m, u);
            },
            .close => try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .width = item.width, .least = item.width }),
            .line_break => {
                force_next = false;
                try units.append(m, .{ .item = i, .start = item.start, .end = item.end, .forced = true });
            },
            .text => {
                const face = item.face.?;
                const spacing = spacingOf(l, item.box.style);
                var tab: ?Tab = null;
                var at = item.start;
                while (at < item.end) {
                    while (next_break < breaks.len and breaks.items()[next_break] < at) next_break += 1;
                    var u = Unit{ .item = i, .start = at };
                    if (next_break < breaks.len and breaks.items()[next_break] == at and claimed != at) {
                        u.break_before = true;
                        claimed = at;
                    }
                    if (force_next and claimed != at) {
                        u.break_before = true;
                        claimed = at;
                    }
                    force_next = false;
                    var end = item.end;
                    var n = next_break;
                    while (n < breaks.len and breaks.items()[n] <= at) n += 1;
                    if (n < breaks.len and breaks.items()[n] < end) end = breaks.items()[n];
                    // A tab kept is a unit of its own.
                    if (text[at] == '\t') {
                        if (tab == null) tab = tabOf(c, item.box.style, face);
                        u.end = at + 1;
                        u.tab = tab;
                        try units.append(m, u);
                        at += 1;
                        continue;
                    }
                    if (mem.indexOfScalarPos(u8, text[0..end], at, '\t')) |t| end = @intCast(t);
                    u.end = end;
                    // Its trailing spaces hang.
                    var word_end = end;
                    const hangs = item.box.style.text.white_space_collapse != .break_spaces;
                    if (hangs) {
                        while (word_end > at and text[word_end - 1] == ' ') word_end -= 1;
                    }
                    const spaces: i32 = @intCast(end - word_end);
                    const word = l.fonts.width(face.font, text[at..word_end], spacing);
                    u.hang = spaces * (face.metrics.space + spacing.letter + spacing.word);
                    u.width = word + u.hang;
                    u.least = u.width;
                    try units.append(m, u);
                    at = end;
                }
            },
        }
    }
}

/// The lines: each a range of units, and how far in it begins.
const Span = struct { first: u32, end: u32, indent: i32 };

/// `text-indent`: how far in, and which lines it moves - the first, and
/// each after a forced break too (`each-line`), or all others
/// (`hanging`).
const Indent = struct {
    amount: i32 = 0,
    hanging: bool = false,
    each_line: bool = false,

    fn of(in: Indent, first: bool) i32 {
        return if (first != in.hanging) in.amount else 0;
    }
};

fn breakLines(units: []const Unit, available: i32, indent: Indent, spans: *List(Span), l: *Layout) Error!void {
    var line_start: u32 = 0;
    var first = true;
    var line_indent = indent.of(true);
    var x: i32 = line_indent;
    // What hangs at the line's end if it ends here.
    var hang: i32 = 0;
    var candidate: u32 = none;
    var i: u32 = 0;
    while (i < units.len) : (i += 1) {
        const u = units[i];
        if (i > line_start and u.break_before) candidate = i;
        const w = widthAt(u, x);
        x += w;
        hang = hangAfter(u, w, hang);
        if (u.forced) {
            try spans.append(l.memory, .{ .first = line_start, .end = i + 1, .indent = line_indent });
            line_start = i + 1;
            first = indent.each_line;
            line_indent = indent.of(first);
            x = line_indent;
            hang = 0;
            candidate = none;
            continue;
        }
        while (x - hang > available and candidate != none and candidate > line_start) {
            try spans.append(l.memory, .{ .first = line_start, .end = candidate, .indent = line_indent });
            line_start = candidate;
            first = false;
            line_indent = indent.of(false);
            candidate = none;
            // The units moved to the new line, its tabs where they stand
            // now.
            x = line_indent;
            hang = 0;
            var j = line_start;
            while (j <= i) : (j += 1) {
                if (j > line_start and units[j].break_before) candidate = j;
                const wj = widthAt(units[j], x);
                x += wj;
                hang = hangAfter(units[j], wj, hang);
            }
        }
    }
    if (line_start < units.len) try spans.append(l.memory, .{ .first = line_start, .end = @intCast(units.len), .indent = line_indent });
}

/// A block's inline content laid out in lines `width` wide.
pub fn layout(l: *Layout, block: *Box, width: i32, inner: flow.Containing) Error!Result {
    var c = Content{ .l = l, .block = block, .inner = inner };
    defer c.deinit();
    c.block_face = try l.face(block.style.font);
    c.root = verticalOf(l, block.style, c.block_face);
    if (block.marker) |marker| {
        if (!block.flags.marker_outside) try c.collectOne(marker);
    }
    try c.collect(block);

    var units: List(Unit) = .{};
    defer units.deinit(l.memory);
    try unitsOf(&c, &units);
    const indent_style = block.style.text.text_indent;
    const indent = Indent{ .amount = l.length(indent_style.value, width), .hanging = indent_style.hanging, .each_line = indent_style.each_line };
    var spans: List(Span) = .{};
    defer spans.deinit(l.memory);
    try breakLines(units.items(), width, indent, &spans, l);

    // What the lines leave: in the page's pool.
    const out = l.pool.create(box_mod.Lines) orelse return error.OutOfMemory;
    out.* = .{};
    out.text = (l.pool.dupeZ(c.text.items()) orelse return error.OutOfMemory)[0..c.text.len];
    out.items = l.pool.alloc(Item, c.items.len) orelse return error.OutOfMemory;
    @memcpy(out.items, c.items.items());
    out.lines = l.pool.alloc(box_mod.Line, spans.len) orelse return error.OutOfMemory;
    var fragments: List(box_mod.Fragment) = .{};
    defer fragments.deinit(l.memory);

    var result = Result{};
    var y: i32 = 0;
    var open_boxes: List(u32) = .{};
    defer open_boxes.deinit(l.memory);
    for (spans.items(), 0..) |span, index| {
        const last_line = index + 1 == spans.len;
        const forced = units.items()[span.end - 1].forced;
        var ln = box_mod.Line{ .top = y, .first = @intCast(fragments.len) };
        const used = try buildLine(l, &c, units.items()[span.first..span.end], &fragments, &open_boxes, span.indent);
        ln.count = @as(u32, @intCast(fragments.len)) - ln.first;
        const frags = fragments.items()[ln.first..];
        alignLine(l, &c, block, frags, width, used, last_line or forced);
        const taken = heightOf(&c, units.items()[span.first..span.end], frags, &ln);
        if (taken) {
            if (!result.nonempty) result.first_baseline = ln.top + ln.baseline;
            result.nonempty = true;
            result.last_baseline = ln.top + ln.baseline;
        }
        y += ln.height;
        out.lines[index] = ln;
    }
    out.fragments = l.pool.alloc(box_mod.Fragment, fragments.len) orelse return error.OutOfMemory;
    @memcpy(out.fragments, fragments.items());
    if (c.anchors.len > 0) {
        const anchors = l.pool.alloc(box_mod.Anchor, c.anchors.len) orelse return error.OutOfMemory;
        @memcpy(anchors, c.anchors.items());
        out.anchors = anchors;
    }
    block.lines = out;
    result.height = y;

    // Inline blocks placed in the block's border box.
    const x0 = block.border[left] + block.padding[left];
    const y0 = block.border[top] + block.padding[top];
    for (out.lines) |ln| {
        for (out.fragments[ln.first..][0..ln.count]) |f| {
            if (f.kind != .atomic) continue;
            const b = out.items[f.item].box;
            b.x = x0 + f.x;
            b.y = y0 + ln.top + f.y;
        }
    }
    return result;
}

/// One line's fragments, from x 0 (`indent` in), in the order of the
/// content: its text in one piece for each run, its inline boxes' parts,
/// its inline blocks. `open_boxes` carries the inline boxes a line ends
/// inside to the next.
fn buildLine(l: *Layout, c: *Content, units: []const Unit, fragments: *List(box_mod.Fragment), open_boxes: *List(u32), indent: i32) Error!i32 {
    const m = l.memory;
    const text = c.text.items();
    const items = c.items.items();
    var x: i32 = indent;
    // The boxes open from the line before begin here, without their
    // start side.
    var starts: List(struct { item: u32, fragment: u32 }) = .{};
    defer starts.deinit(m);
    for (open_boxes.items()) |k| {
        try fragments.append(m, .{ .kind = .box, .item = k, .x = x, .has_start = false });
        try starts.append(m, .{ .item = k, .fragment = @intCast(fragments.len - 1) });
    }
    // The last unit of text, whose trailing spaces go at the line's end.
    var last_text: usize = units.len;
    for (units, 0..) |u, i| {
        if (items[u.item].kind == .text) last_text = i;
        if (items[u.item].kind == .atomic) last_text = units.len;
    }
    var i: usize = 0;
    while (i < units.len) {
        const u = units[i];
        const item = items[u.item];
        switch (item.kind) {
            .open => {
                const b = item.box;
                try fragments.append(m, .{ .kind = .box, .item = u.item, .x = x + b.margin[left] });
                try starts.append(m, .{ .item = u.item, .fragment = @intCast(fragments.len - 1) });
                try open_boxes.append(m, u.item);
                x += u.width;
                i += 1;
            },
            .close => {
                const b = item.box;
                x += u.width;
                // The part ends at its end side's border edge.
                var s = starts.len;
                const open_index = openOf(c, u.item);
                while (s > 0) {
                    s -= 1;
                    if (starts.items()[s].item == open_index) {
                        const f = &fragments.items()[starts.items()[s].fragment];
                        f.width = x - b.margin[right] - f.x;
                        _ = starts.orderedRemove(s);
                        break;
                    }
                }
                var o = open_boxes.len;
                while (o > 0) {
                    o -= 1;
                    if (open_boxes.items()[o] == open_index) {
                        _ = open_boxes.orderedRemove(o);
                        break;
                    }
                }
                i += 1;
            },
            .atomic => {
                const b = item.box;
                try fragments.append(m, .{ .kind = .atomic, .item = u.item, .x = x + b.margin[left], .width = b.width, .height = b.height });
                x += u.width;
                i += 1;
            },
            .line_break => i += 1,
            .text => {
                // The units of this run on the line, in one piece - but
                // for each tab, a piece as wide as its stop makes it.
                var j = i;
                while (j + 1 < units.len and units[j + 1].item == u.item) j += 1;
                const start = u.start;
                var end = units[j].end;
                if (j == last_text) {
                    // White space at the end of the line hangs.
                    if (item.box.style.text.white_space_collapse != .break_spaces) {
                        while (end > start and (text[end - 1] == ' ' or text[end - 1] == '\t')) end -= 1;
                    }
                }
                const face = item.face.?;
                const spacing = spacingOf(l, item.box.style);
                // A run of nothing but what hangs keeps a place in the
                // line, for a place found there.
                if (start == end) try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .start = start, .end = end });
                var piece = start;
                while (piece < end) {
                    const tab_at: u32 = if (mem.indexOfScalarPos(u8, text[0..end], piece, '\t')) |t| @intCast(t) else end;
                    if (tab_at > piece) {
                        const w = l.fonts.width(face.font, text[piece..tab_at], spacing);
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = piece, .end = tab_at });
                        x += w;
                    }
                    if (tab_at == end) break;
                    const w = tabOf(c, item.box.style, face).width(x);
                    try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = tab_at, .end = tab_at + 1, .tab = true });
                    x += w;
                    piece = tab_at + 1;
                }
                i = j + 1;
            },
        }
    }
    // The boxes the line ends inside end here, without their end side.
    for (starts.items()) |s| {
        const f = &fragments.items()[s.fragment];
        f.width = x - f.x;
        f.has_end = false;
    }
    return x;
}

/// The `open` item of a `close` one.
fn openOf(c: *const Content, close: u32) u32 {
    const items = c.items.items();
    const b = items[close].box;
    var k = close;
    while (k > 0) {
        k -= 1;
        if (items[k].kind == .open and items[k].box == b) return k;
    }
    return close;
}

/// A line put at its side by `text-align`; a justified one spread by
/// the word spacing graphics adds at its spaces, or put at its start
/// where it has none. One too long for its room is put at its start.
fn alignLine(l: *Layout, c: *Content, block: *Box, frags: []box_mod.Fragment, width: i32, used: i32, last: bool) void {
    const t = block.style.text;
    const rtl = t.direction == .rtl;
    var how: css.TextAlign = t.text_align;
    if (last and t.text_align_last != .auto) {
        how = switch (t.text_align_last) {
            .start => .start,
            .end => .end,
            .left => .left,
            .right => .right,
            .center => .center,
            .justify => .justify,
            .match_parent => .match_parent,
            .auto => unreachable,
        };
    } else if (last and how == .justify) {
        how = .start;
    }
    const room = width - used;
    if (how == .justify and room > 0 and justify(l, c, frags, room)) return;
    var shift: i32 = switch (how) {
        .left => 0,
        .right => room,
        .center => @divTrunc(room, 2),
        .start, .match_parent, .justify => if (rtl) room else 0,
        .end => if (rtl) 0 else room,
    };
    if (room < 0) shift = if (rtl) room else 0;
    if (shift == 0) return;
    for (frags) |*f| f.x += shift;
}

/// The room left on a line given to its spaces; false where it has
/// none.
fn justify(l: *Layout, c: *Content, frags: []box_mod.Fragment, room: i32) bool {
    const text = c.text.items();
    var spaces: i32 = 0;
    for (frags) |f| {
        if (f.kind != .text) continue;
        for (text[f.start..f.end]) |ch| {
            if (ch == ' ') spaces += 1;
        }
    }
    if (spaces == 0) return false;
    const each = @divTrunc(room, spaces);
    var moved: i32 = 0;
    for (frags) |*f| {
        f.x += moved;
        if (f.kind != .text) continue;
        var own: i32 = 0;
        for (text[f.start..f.end]) |ch| {
            if (ch == ' ') own += 1;
        }
        if (own == 0) continue;
        const item = c.items.items()[f.item];
        var spacing = spacingOf(l, item.box.style);
        spacing.word += each;
        f.word_spacing = each;
        const w = l.fonts.width(item.face.?.font, text[f.start..f.end], spacing);
        moved += w - f.width;
        f.width = w;
    }
    return true;
}

/// A line's height and baseline from what is on it; false for a line
/// that takes no room.
fn heightOf(c: *Content, units: []const Unit, frags: []box_mod.Fragment, ln: *box_mod.Line) bool {
    const items = c.items.items();
    const vertical = c.vertical.items();
    var taken = false;
    for (units) |u| {
        const item = items[u.item];
        switch (item.kind) {
            .text, .atomic, .line_break => taken = true,
            .open, .close => {
                const b = item.box;
                if (b.margin[left] + b.border[left] + b.padding[left] != 0 or b.margin[right] + b.border[right] + b.padding[right] != 0) taken = true;
            },
        }
    }
    if (!taken) {
        ln.height = 0;
        ln.baseline = 0;
        for (frags) |*f| f.y = 0;
        return false;
    }
    var above: i32 = c.root.ascent;
    var below: i32 = c.root.descent;
    var edge_height: i32 = 0;
    for (frags) |f| {
        const v = vertical[f.item];
        if (f.kind == .text) continue;
        if (v.edge != .no) {
            edge_height = @max(edge_height, v.ascent + v.descent);
            continue;
        }
        above = @max(above, v.ascent - v.shift);
        below = @max(below, v.descent + v.shift);
    }
    ln.height = @max(above + below, edge_height);
    if (edge_height > above + below) {
        // A box at the top or bottom taller than the rest: the rest
        // keeps to the top.
        below = edge_height - above;
    }
    ln.baseline = above;
    for (frags) |*f| {
        const item = items[f.item];
        const v = vertical[f.item];
        var shift = v.shift;
        if (v.edge == .top) shift = v.ascent - above;
        if (v.edge == .bottom) shift = below - v.descent;
        switch (f.kind) {
            .text => {
                const parent: Vertical = if (v.parent == none) c.root else vertical[v.parent];
                f.y = above + parent.shift;
            },
            .box => {
                const b = item.box;
                f.y = above + shift - v.font_ascent - b.padding[top] - b.border[top];
                f.height = v.font_ascent + v.font_descent + b.padding[top] + b.padding[bottom] + b.border[top] + b.border[bottom];
            },
            .atomic => {
                const b = item.box;
                f.y = above + shift - v.ascent + b.margin[top];
            },
        }
    }
    return true;
}

/// A block's least and greatest widths: its widest unit that cannot be
/// broken, and its widest line broken only where it must be.
pub fn intrinsic(l: *Layout, block: *Box) Error!flow.Sizes {
    var c = Content{ .l = l, .block = block, .inner = .{ .width = 0 }, .sizing = true };
    defer c.deinit();
    c.block_face = try l.face(block.style.font);
    c.root = verticalOf(l, block.style, c.block_face);
    if (block.marker) |marker| {
        if (!block.flags.marker_outside) try c.collectOne(marker);
    }
    try c.collect(block);
    var units: List(Unit) = .{};
    defer units.deinit(l.memory);
    try unitsOf(&c, &units);
    var s = flow.Sizes{};
    var run: i32 = 0;
    var run_hang: i32 = 0;
    var line_width: i32 = 0;
    var line_hang: i32 = 0;
    const indent = l.length(block.style.text.text_indent.value, 0);
    line_width = indent;
    for (units.items()) |u| {
        if (u.break_before) {
            s.min = @max(s.min, run - run_hang);
            run = 0;
            run_hang = 0;
        }
        // A tab as wide as its stop makes it: on a line of its own run
        // for the least width, on its line for the greatest.
        const least = if (u.tab) |t| t.width(run) else u.least;
        run += least;
        run_hang = hangAfter(u, least, run_hang);
        const w = widthAt(u, line_width);
        line_width += w;
        line_hang = hangAfter(u, w, line_hang);
        if (u.forced) {
            s.max = @max(s.max, line_width - line_hang);
            line_width = 0;
            line_hang = 0;
            s.min = @max(s.min, run - run_hang);
            run = 0;
        }
    }
    s.min = @max(s.min, run - run_hang);
    s.max = @max(s.max, line_width - line_hang);
    s.max = @max(s.max, s.min);
    return s;
}

/// A list item's marker outside it: beside its first line, at the
/// item's start side, the symbols of `disc` and its like set off as
/// Blink sets them.
pub fn placeMarker(l: *Layout, item: *Box) Error!void {
    const marker = item.marker orelse return;
    if (!item.flags.marker_outside) return;
    const run = marker.first orelse return;
    const face = try l.face(marker.style.font);
    const spacing = spacingOf(l, marker.style);
    const w = l.fonts.width(face.font, run.text, spacing);
    const a = face.metrics.ascent;
    const symbol = marker.style.generated.content == .normal and marker.style.list.list_style_type.kind == .counter_style and counters.isSymbolic(mem.span(marker.style.list.list_style_type.name));
    const content_start = item.border[left] + item.padding[left];
    const offset: i32 = if (symbol) (@divTrunc(@divTrunc(a, seam.unit) * 2, 3) + 8) * seam.unit else w;
    marker.width = w;
    marker.height = a + face.metrics.descent;
    marker.x = if (item.style.text.direction == .rtl) item.width - item.border[right] - item.padding[right] + offset - w else content_start - offset;
    const baseline = item.first_baseline orelse (item.border[top] + item.padding[top] + a);
    marker.y = baseline - a;
    marker.first_baseline = a;
}
