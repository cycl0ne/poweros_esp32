// SPDX-License-Identifier: MIT
//! How a line is put together and placed (moved out of line.zig): its
//! fragments built, reordered by their bidi levels, aligned and justified,
//! trimmed at its ends, and its height worked out from its boxes'
//! baselines and annotations.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const unicode = @import("sdk").unicode;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = @import("sdk").utility.utf8;
const memory_mod = @import("../../memory.zig");
const List = memory_mod.List;
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const flow = @import("../flow.zig");
const ruby = @import("../ruby.zig");
const justify_mod = @import("../justify.zig");
const emphasis = @import("../emphasis.zig");
const Box = box_mod.Box;
const Item = box_mod.Item;
const Layout = flow.Layout;
const Error = flow.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;
const line_mod = @import("../line.zig");
const Room = line_mod.Room;
const none = line_mod.none;
const Vertical = line_mod.Vertical;
const controlsOf = line_mod.controlsOf;
const Content = line_mod.Content;
const line_shaping = @import("shaping.zig");
const hangStart = line_shaping.hangStart;
const hangingFrom = line_shaping.hangingFrom;
const boxedAnnotation = line_shaping.boxedAnnotation;
const line_collect = @import("collect.zig");
const Unit = line_collect.Unit;
const hyphenOf = line_collect.hyphenOf;
const spacesHang = line_collect.spacesHang;
const Pen = line_collect.Pen;
const line_breaking = @import("breaking.zig");
const spacingOf = line_breaking.spacingOf;

/// One line's fragments, from x 0 (`indent` in), in the order of the
/// content: its text in one piece for each run of one level, its inline
/// boxes' parts, its inline blocks. `open_boxes` carries the inline
/// boxes a line ends inside to the next. A line of bidirectional text is
/// then put in the order it is drawn in (`reorder`). Answers how far the
/// line reaches.
pub fn buildLine(l: *Layout, c: *Content, units: []const Unit, fragments: *List(box_mod.Fragment), open_boxes: *List(u32), indent: i32, available: i32, hyphenate: bool) Error!i32 {
    const m = l.memory;
    const text = c.text.items();
    const items = c.items.items();
    const line_first: u32 = @intCast(fragments.len);
    var x: i32 = indent;
    // Where its tabs and ruby columns stand (`Pen`).
    var pen: Pen = .{};
    // The boxes open from the line before begin here, without their
    // start side.
    var starts: List(struct { item: u32, fragment: u32 }) = .{};
    defer starts.deinit(m);
    // Each box's part and the fragment after the last of its content.
    var ranges: List(Range) = .{};
    defer ranges.deinit(m);
    // The bidi controls the boxes begun and ended here put in the line.
    var controls: List(Control) = .{};
    defer controls.deinit(m);
    for (open_boxes.items()) |k| {
        try fragments.append(m, .{ .kind = .box, .item = k, .x = x, .has_start = false, .left_edge = false });
        try starts.append(m, .{ .item = k, .fragment = @intCast(fragments.len - 1) });
    }
    // How wide what hangs at its end is (`Fragment.hangs`), and whether
    // it is white space kept, hanging only as far as it overflows on a
    // paragraph's last line (`conditional`).
    var hung: i32 = 0;
    var conditional = false;
    // Of what hangs, the white space kept at the end, after anything
    // else that hangs: what hangs conditionally.
    var hung_kept: i32 = 0;
    // The last unit of text, whose trailing spaces go at the line's end.
    var last_text: usize = units.len;
    // The line's text, which its pieces are shaped within (`aroundIn`).
    var line_from: u32 = std.math.maxInt(u32);
    var line_to: u32 = 0;
    for (units, 0..) |u, i| {
        if (items[u.item].kind == .text) {
            last_text = i;
            line_from = @min(line_from, u.start);
            line_to = @max(line_to, u.end);
        }
        if (items[u.item].kind == .atomic) last_text = units.len;
    }
    // Where what hangs at the end begins: the last unit of text and
    // those before it, past the inline boxes' starts and ends, that are
    // nothing but what hangs - spaces, tabs, ideographic spaces where
    // spaces hang -, and the unit before them, as Blink hangs the
    // trailing white space of each of its items (since 1.78).
    var tail_from: usize = last_text;
    if (last_text < units.len) {
        var k = last_text + 1;
        while (k > 0) {
            k -= 1;
            const t = units[k];
            const it = items[t.item];
            switch (it.kind) {
                .open, .close, .out => continue,
                .text => {
                    tail_from = k;
                    if (spacesHang(it.style) and !c.combined(it) and hangingFrom(text, t.start, t.end) == t.start) continue;
                },
                else => {},
            }
            break;
        }
    }
    var i: usize = 0;
    while (i < units.len) {
        const u = units[i];
        const item = items[u.item];
        switch (item.kind) {
            .open => {
                const b = item.box;
                try fragments.append(m, .{ .kind = .box, .item = u.item, .x = x +| b.margin[left] });
                try starts.append(m, .{ .item = u.item, .fragment = @intCast(fragments.len - 1) });
                if (c.bidi and controlsOf(b.style).enter.len > 0) try controls.append(m, .{ .before = @as(u32, @intCast(fragments.len)) - line_first, .level = c.itemLevel(u.item) });
                try open_boxes.append(m, u.item);
                const w = pen.width(c, units, @intCast(i), x);
                if (u.hang_of != none) c.setEdge(u, w);
                x +|= w;
                i += 1;
            },
            .close => {
                const b = item.box;
                const w = pen.width(c, units, @intCast(i), x);
                if (u.hang_of != none) c.setEdge(u, w);
                x +|= w;
                if (c.bidi and controlsOf(b.style).exit.len > 0) try controls.append(m, .{ .before = @as(u32, @intCast(fragments.len)) - line_first, .level = c.itemLevel(u.item) });
                // The part ends at its end side's border edge.
                var s = starts.len;
                const open_index = openOf(c, u.item);
                while (s > 0) {
                    s -= 1;
                    if (starts.items()[s].item == open_index) {
                        const fragment = starts.items()[s].fragment;
                        const f = &fragments.items()[fragment];
                        f.width = x -| b.margin[right] -| f.x;
                        try ranges.append(m, .{ .box = fragment - line_first, .end = @as(u32, @intCast(fragments.len)) - line_first });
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
                try fragments.append(m, .{ .kind = .atomic, .item = u.item, .x = x +| b.margin[left], .width = b.width, .height = b.height });
                x +|= pen.width(c, units, @intCast(i), x);
                i += 1;
            },
            .line_break => {
                _ = pen.width(c, units, @intCast(i), x);
                i += 1;
            },
            .out => {
                try fragments.append(m, .{ .kind = .out, .item = u.item, .x = x });
                _ = pen.width(c, units, @intCast(i), x);
                i += 1;
            },
            .text => {
                // The units of this run on the line, in one piece - but
                // for each tab, a piece as wide as its stop makes it.
                const level = c.levelAt(u.start);
                var j = i;
                while (j + 1 < units.len and units[j + 1].item == u.item and c.levelAt(units[j + 1].start) == level) j += 1;
                const start = u.start;
                var end = units[j].end;
                // White space kept that hangs: drawn past the line's end.
                var hang_end = end;
                // Kept white space hangs conditionally: only at the end.
                var kept_run = false;
                if (j >= tail_from and j <= last_text) {
                    // White space at the end of the line hangs: what
                    // collapses left out, its ideographic spaces drawn.
                    const kept = item.style.text.white_space_collapse == .preserve;
                    if (spacesHang(item.style) and !c.combined(item)) {
                        while (end > start and (text[end - 1] == ' ' or text[end - 1] == '\t')) end -= 1;
                        if (!kept) hang_end = end;
                        end = hangStart(text, item, start, end);
                    } else if (!kept) hang_end = end;
                    conditional = kept and !hyphenate;
                    kept_run = conditional;
                    // What follows white space kept, and hangs, makes it
                    // hang whatever follows (CSS Text 3's 4.1.3).
                    if (!kept_run and end < units[j].end) hung_kept = 0;
                }
                const spacing = spacingOf(l, item.style);
                // The run's units, walked by the pen as its pieces come
                // to them: a tab measured where it stands.
                var walked = i;
                // A run of nothing but what hangs keeps a place in the
                // line, for a place found there.
                if (start == end and hang_end == end) try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .start = start, .end = end, .level = level });
                var piece = start;
                while (piece < end) {
                    const tab_found: u32 = if (mem.indexOfScalarPos(u8, text[0..end], piece, '\t')) |t| @intCast(t) else end;
                    // A space of the script before it shaped in that
                    // script's run, apart from what follows of another,
                    // as Blink shapes it (`scriptCut`, 1.72): a piece
                    // ends after it, as at a tab.
                    // And where `text-autospace` puts a space (since
                    // 1.73): the piece drawn with it after its end.
                    const script_cut = c.scriptCut(item, piece, tab_found);
                    const cut = c.autospaceCut(piece, script_cut orelse tab_found) orelse script_cut;
                    const tab_at = cut orelse tab_found;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    // A space of `text-autospace` before the piece, after
                    // a run read from right to left (`autospaceAhead`):
                    // room of its own before it, with no glyph.
                    const lead = c.autospaceAhead(piece);
                    if (lead > 0 and tab_at > piece) {
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = lead, .start = piece, .end = piece, .tab = true, .level = level });
                        x +|= lead;
                    }
                    if (cut != null) {
                        const around = c.aroundIn(piece, tab_at, line_from, line_to);
                        const w = c.widthWith(item, piece, tab_at, spacing, around) -| (if (tab_at > piece) lead else 0);
                        const joins = c.joinsAt(piece, tab_at);
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = piece, .end = tab_at, .level = level, .join_before = joins.before, .join_after = joins.after, .around_before = around.before, .around_after = around.after });
                        x +|= w;
                        piece = tab_at;
                        continue;
                    }
                    if (tab_at > piece) {
                        const around = c.aroundIn(piece, tab_at, line_from, line_to);
                        // None of `text-autospace` at the line's end.
                        const unspaced = if (j == last_text and tab_at == end) c.autospaceEnding(end) else 0;
                        const w = c.widthWith(item, piece, tab_at, spacing, around) -| unspaced -| lead;
                        const joins = c.joinsAt(piece, tab_at);
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = piece, .end = tab_at, .level = level, .join_before = joins.before, .join_after = joins.after, .around_before = around.before, .around_after = around.after });
                        x +|= w;
                    }
                    if (tab_at == end) break;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    const w = c.tabAt(&pen, units, &walked, j, tab_at, x);
                    try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = tab_at, .end = tab_at + 1, .tab = true, .level = c.levelAt(tab_at) });
                    x +|= w;
                    piece = tab_at + 1;
                }
                // What hangs after it, its spaces and tabs as they are.
                piece = end;
                while (piece < hang_end) {
                    const tab_at: u32 = if (mem.indexOfScalarPos(u8, text[0..hang_end], piece, '\t')) |t| @intCast(t) else hang_end;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    if (tab_at > piece) {
                        const w = c.widthOf(item, piece, tab_at, spacing);
                        try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = piece, .end = tab_at, .level = level, .hangs = true });
                        x +|= w;
                        hung += w;
                        if (kept_run) hung_kept += w;
                    }
                    if (tab_at == hang_end) break;
                    while (walked <= j and units[walked].start < tab_at) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                    const w = c.tabAt(&pen, units, &walked, j, tab_at, x);
                    try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = w, .start = tab_at, .end = tab_at + 1, .tab = true, .level = c.levelAt(tab_at), .hangs = true });
                    x +|= w;
                    hung += w;
                    if (kept_run) hung_kept += w;
                    piece = tab_at + 1;
                }
                // The line broken at a soft hyphen: its hyphen, in the
                // text's font, after the block's text.
                if (hyphenate and j == last_text and units[j].hyphen > 0) {
                    const hyphen = hyphenOf(item.style);
                    const at: u32 = @intCast(c.text.len + c.after.len);
                    try c.after.appendSlice(m, hyphen);
                    try fragments.append(m, .{ .kind = .text, .item = u.item, .x = x, .width = units[j].hyphen, .start = at, .end = at + @as(u32, @intCast(hyphen.len)), .hyphen = true, .level = level });
                    x +|= units[j].hyphen;
                }
                while (walked <= j) : (walked += 1) _ = pen.width(c, units, @intCast(walked), x);
                i = j + 1;
            },
        }
    }
    // The boxes the line ends inside end here, without their end side.
    for (starts.items()) |s| {
        const f = &fragments.items()[s.fragment];
        f.width = x -| f.x;
        f.has_end = false;
        f.right_edge = false;
        try ranges.append(m, .{ .box = s.fragment - line_first, .end = @as(u32, @intCast(fragments.len)) - line_first });
    }
    const at = if (units.len > 0) units[0].item else 0;
    const para = c.paragraphLevel(at);
    const used = if (c.bidi) try reorder(l, c, fragments, line_first, ranges.items(), controls.items(), indent, para) else x;
    // Ruby: each column's base and annotations spread across it.
    if (c.ruby) try ruby.spread(l, text, items, c.least.items(), fragments, line_first);
    // White space kept at the end of a paragraph's last line, or of one a
    // forced break ends, hangs only as far as it overflows (Blink's
    // conditional hang, since 1.67).
    // What hangs before it hangs only where all of it does (since 1.78).
    if (conditional and hung_kept > 0) {
        const over = @max(0, used - available);
        if (over < hung_kept) hung = over;
    }
    // What hangs at its end past it: at its left where it reads from
    // right to left, where it is put in order (L1).
    if (hung > 0 and c.bidi and para & 1 != 0) {
        for (fragments.items()[line_first..]) |*f| f.x -= hung;
    }
    return used - hung;
}

/// An inline box's part on a line being built: its fragment, and the
/// one after the last of what is in it in the order of the content -
/// from the line's first.
pub const Range = struct { box: u32, end: u32 };

/// A bidi control a box's start or end puts in a line (`controlsOf`):
/// before the line's fragment `before` in the order of the content, at
/// its own level - as Blink puts one in a line, a placeholder of its
/// level, so an isolate's start and end keep what is in it apart from
/// what is around it when the line is put in order.
pub const Control = struct { before: u32, level: u8 };

/// A part of an inline box on a line put in the order it is drawn in:
/// the stretch of the line it takes (`from` to before `to`, in that
/// order), whether it has the box's left side and its right, and where
/// it reaches from and to, its margins with it.
pub const Part = struct { range: u32, from: u32, to: u32, left_edge: bool = false, right_edge: bool = false, x: i32 = 0, x_end: i32 = 0 };

/// A box's part takes the level of what follows it (`reorder`).
pub const opaque_level: u8 = 0xFF;

/// A line of bidirectional text put in the order it is drawn in, from
/// the fragments of `fragments` from `first` built in the order of the
/// content, as Blink's `BidiReorder` puts a line's items (UAX #9's L1
/// and L2): each at its level - an inline box's part, which takes none,
/// at that of what follows it, or the paragraph's `para` at the line's
/// end -, with the bidi controls its boxes put in it (`controls`) at
/// theirs, the white space that ends the line at the paragraph's, then
/// from the highest level down to the lowest odd one each stretch at
/// that level or above reversed. They are placed from the left in that
/// order, the indent at the paragraph's start side. An inline box takes
/// a part for each stretch of the line that holds what is in it
/// together (Blink's `UpdateAfterReorder`): its left side's margin,
/// border and padding on the leftmost, where it has them on this line,
/// and its right side's on the rightmost (CSS 2's 8.6). The fragments
/// stay in the order of the content, each where it is drawn now; the
/// parts of a box past its first are put after them. Answers how far
/// the line reaches.
pub fn reorder(l: *Layout, c: *Content, fragments: *List(box_mod.Fragment), first: u32, ranges: []const Range, controls: []const Control, indent: i32, para: u8) Error!i32 {
    const m = l.memory;
    const items = c.items.items();
    const text = c.text.items();
    const n = fragments.len - first;
    const rtl_line = para & 1 != 0;
    if (n == 0) return indent;
    // The fragments and the controls in the order of the content - a
    // control as `n` and up -, put in the order they are drawn in; then
    // the fragments alone in that order.
    const total = n + controls.len;
    const room = m.alloc(u32, total + n) orelse return error.OutOfMemory;
    defer m.free(u32, room);
    const seq = room[0..total];
    const order = room[total..][0..n];
    const levels = m.alloc(u8, total) orelse return error.OutOfMemory;
    defer m.free(u8, levels);
    {
        var s: usize = 0;
        var j: usize = 0;
        for (0..n) |k| {
            while (j < controls.len and controls[j].before <= k) : (j += 1) {
                seq[s] = @intCast(n + j);
                s += 1;
            }
            seq[s] = @intCast(k);
            s += 1;
        }
        while (j < controls.len) : (j += 1) {
            seq[s] = @intCast(n + j);
            s += 1;
        }
    }
    {
        const frags = fragments.items()[first..];
        for (frags, levels[0..n]) |f, *level| {
            level.* = switch (f.kind) {
                .text => f.level,
                // Ruby: an annotation, of no text, at its base's end's.
                .atomic => c.levelAt(if (items[f.item].start == items[f.item].end) items[f.item].start -| 1 else items[f.item].start),
                .out => c.itemLevel(f.item),
                .box => opaque_level,
            };
        }
        for (controls, levels[n..]) |control, *level| level.* = control.level;
        // L1: the white space that ends the line, at the paragraph's.
        var k = n;
        while (k > 0) {
            k -= 1;
            const f = frags[k];
            if (f.kind == .box or f.kind == .out) continue;
            if (f.kind != .text or f.hyphen or !onlySpaces(text[f.start..f.end])) break;
            levels[k] = para;
        }
        // A box's part at the level of what follows it.
        var next = para;
        var s = total;
        while (s > 0) {
            s -= 1;
            if (levels[seq[s]] == opaque_level) levels[seq[s]] = next else next = levels[seq[s]];
        }
    }
    // L2.
    var highest: u8 = 0;
    var least: u8 = opaque_level;
    for (levels) |level| {
        highest = @max(highest, level);
        least = @min(least, level);
    }
    var level = highest;
    while (level >= (least | 1)) : (level -= 1) {
        var k: usize = 0;
        while (k < total) {
            if (levels[seq[k]] < level) {
                k += 1;
                continue;
            }
            var e = k;
            while (e < total and levels[seq[e]] >= level) e += 1;
            mem.reverse(u32, seq[k..e]);
            k = e;
        }
    }
    {
        var o: usize = 0;
        for (seq) |e| {
            if (e >= n) continue;
            order[o] = e;
            o += 1;
        }
    }

    // The boxes' parts, in the order the boxes begin in the content:
    // one in another after it.
    var parts: List(Part) = .{};
    defer parts.deinit(m);
    var sorted: List(Range) = .{};
    defer sorted.deinit(m);
    try sorted.appendSlice(m, ranges);
    try memory_mod.sortStable(Range, m, sorted.items(), {}, struct {
        fn less(_: void, a: Range, b: Range) bool {
            return a.box < b.box;
        }
    }.less);
    for (sorted.items(), 0..) |r, ri| {
        const f = fragments.items()[first + r.box];
        const b = items[f.item].box;
        const rtl_box = b.style.text.direction == .rtl;
        // Its sides on this line: its start side where it begins here,
        // its end side where it ends.
        const left_side = if (rtl_box) f.has_end else f.has_start;
        const right_side = if (rtl_box) f.has_start else f.has_end;
        const from_part = parts.len;
        var p: u32 = 0;
        while (p < n) {
            const k = order[p];
            if (k < r.box or k >= r.end) {
                p += 1;
                continue;
            }
            var e = p;
            while (e < n and order[e] >= r.box and order[e] < r.end) e += 1;
            try parts.append(m, .{ .range = @intCast(ri), .from = p, .to = e });
            p = e;
        }
        if (parts.len > from_part) {
            parts.items()[from_part].left_edge = left_side;
            parts.items()[parts.len - 1].right_edge = right_side;
        }
    }

    // Placed from the left.
    var x: i32 = if (rtl_line) 0 else indent;
    const ps = parts.items();
    for (order, 0..) |k, p| {
        // The parts that begin here, the outer first.
        for (ps) |*part| {
            if (part.from != p) continue;
            part.x = x;
            if (part.left_edge) x +|= sideOf(items[fragments.items()[first + sorted.items()[part.range].box].item].box, left);
        }
        const f = &fragments.items()[first + k];
        switch (f.kind) {
            .text => {
                f.x = x;
                x +|= f.width;
            },
            .atomic => {
                const b = items[f.item].box;
                f.x = x +| b.margin[left];
                // Its margin box, or no room for a ruby's annotation.
                x +|= items[f.item].width;
            },
            .out => f.x = x,
            .box => {},
        }
        // The parts that end here, the inner first.
        var q = ps.len;
        while (q > 0) {
            q -= 1;
            const part = &ps[q];
            if (part.to != p + 1) continue;
            if (part.right_edge) x +|= sideOf(items[fragments.items()[first + sorted.items()[part.range].box].item].box, right);
            part.x_end = x;
        }
    }
    // Each box's first part its fragment; the others put right after it,
    // from the left, so each is painted before what is in the box, and
    // its background's pictures go on from the part left of it.
    // The parts are in the order of their boxes, each box's from the
    // left.
    var placed: List(struct { index: u32, fragment: box_mod.Fragment }) = .{};
    defer placed.deinit(m);
    for (ps) |part| {
        const index = first + sorted.items()[part.range].box;
        var f = fragments.items()[index];
        const b = items[f.item].box;
        f.x = part.x +| (if (part.left_edge) b.margin[left] else 0);
        f.width = part.x_end -| (if (part.right_edge) b.margin[right] else 0) -| f.x;
        f.left_edge = part.left_edge;
        f.right_edge = part.right_edge;
        try placed.append(m, .{ .index = index, .fragment = f });
    }
    // From the last, so where each goes is not moved by those put in
    // after it.
    var e = placed.len;
    while (e > 0) {
        e -= 1;
        const one = placed.items()[e];
        if (e == 0 or placed.items()[e - 1].index != one.index) {
            fragments.items()[one.index] = one.fragment;
        } else {
            try fragments.insert(m, one.index + 1, one.fragment);
        }
    }
    return if (rtl_line) x + indent else x;
}

/// The room an inline box's margin, border and padding take on a side.
pub fn sideOf(b: *const Box, side: usize) i32 {
    return b.margin[side] + b.border[side] + b.padding[side];
}

/// Whether a text is all spaces and tabs, or nothing.
pub fn onlySpaces(bytes: []const u8) bool {
    for (bytes) |ch| {
        if (ch != ' ' and ch != '\t') return false;
    }
    return true;
}

/// The `open` item of a `close` one.
pub fn openOf(c: *const Content, close: u32) u32 {
    const items = c.items.items();
    const b = items[close].box;
    var k = close;
    while (k > 0) {
        k -= 1;
        if (items[k].kind == .open and items[k].box == b) return k;
    }
    return close;
}

/// A line put at its side by `text-align`; a justified one spread at
/// its opportunities (`justify`), or put at its start where it has none.
/// One too long for its room is put at its start. Its start is its
/// right where it reads from right to left (`rtl`): where its paragraph
/// does. The line's fragments are those of `fragments` from `first`,
/// as many more as justifying cut.
pub fn alignLine(l: *Layout, c: *Content, block: *Box, fragments: *List(box_mod.Fragment), first: u32, width: i32, used: i32, last: bool, rtl: bool) Error!void {
    const t = block.style.text;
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
    const room = width -| used;
    if (how == .justify and room > 0 and try justify(l, c, fragments, first, room, rtl)) return;
    var shift: i32 = switch (how) {
        .left, .webkit_left => 0,
        .right, .webkit_right => room,
        .center, .webkit_center => @divTrunc(room, 2),
        .start, .match_parent, .justify => if (rtl) room else 0,
        .end => if (rtl) 0 else room,
    };
    if (room < 0) shift = if (rtl) room else 0;
    if (shift == 0) return;
    for (fragments.items()[first..]) |*f| f.x += shift;
}

/// What a fragment of a justified line is to `justify`: text whose
/// characters it walks, one character standing for it (an inline
/// block's, a text combined's, a tab), or nothing - with the
/// `text-justify` of its text (`justify.valueOf`).
pub const Justified = union(enum) {
    text: css.TextJustify,
    char: struct { char: u32, value: css.TextJustify = .auto },
    none,
};

/// What fragment `f` is to `justify`, `shorter` the item ranges of the
/// ruby columns on the line whose annotations are wider than their
/// bases: Blink counts such a column as an inline block, and an
/// annotation not at all. A space kept that hangs takes no part (since
/// 1.67). Each text - and inline block - is widened as its own
/// `text-justify` says, not the block's, as Blink widens each item of a
/// line (since 1.68).
pub fn justifiedOf(c: *const Content, f: box_mod.Fragment, shorter: []const [2]u32) Justified {
    const items = c.items.items();
    for (shorter) |r| {
        if (f.item > r[0] and f.item < r[1]) return if (f.kind == .text or f.kind == .atomic) .{ .char = .{ .char = justify_mod.object, .value = justify_mod.valueOf(items[f.item].style, c.l.text_justify) } } else .none;
    }
    return switch (f.kind) {
        .text => {
            if (f.hangs) return .none;
            const value = justify_mod.valueOf(items[f.item].style, c.l.text_justify);
            // A soft hyphen's hyphen is kept after the block's text, not
            // in it (`buildLine`): a character of no opportunity, as
            // Blink's hyphen is.
            if (f.hyphen) return .{ .char = .{ .char = 0x2010, .value = value } };
            if (f.tab) return .{ .char = .{ .char = '\t', .value = value } };
            if (c.combined(items[f.item])) return .{ .char = .{ .char = justify_mod.combined, .value = value } };
            return .{ .text = value };
        },
        .atomic => if (items[f.item].box.flags.ruby_annotation) .none else .{ .char = .{ .char = justify_mod.object, .value = justify_mod.valueOf(items[f.item].style, c.l.text_justify) } },
        else => .none,
    };
}

/// The typographic character units (clusters) of a text fragment as
/// `justify` walks them, each by its first character and whether that
/// is a letter of a cursive script (`justify.isCursive`): from its
/// start, or from its end where `backward` - as Blink's
/// `ShapeResultSpacing` meets them where it widens a line, a fragment
/// read from right to left from its end, as it is drawn; as Blink's
/// `CountOpportunities` counts them, any from the line's end where the
/// line reads from right to left (since 1.68; before, character by
/// character from each one's start).
pub const JustifyUnits = struct {
    unicode_base: *UnicodeBase,
    text: []const u8,
    start: u32,
    end: u32,
    at: u32,
    backward: bool,

    const Step = struct { from: u32, to: u32, char: u32, cursive: bool };

    fn init(c: *const Content, f: box_mod.Fragment, backward: bool) JustifyUnits {
        return .{
            .unicode_base = c.l.unicode_base,
            .text = c.text.items(),
            .start = f.start,
            .end = f.end,
            .at = if (backward) f.end else f.start,
            .backward = backward,
        };
    }

    fn next(u: *JustifyUnits) ?Step {
        var from: u32 = undefined;
        var to: u32 = undefined;
        if (u.backward) {
            if (u.at <= u.start) return null;
            to = u.at;
            from = @intCast(@max(u.start, @min(u.at - 1, u.unicode_base.ClusterStart(u.text.ptr, u.end, u.at - 1))));
            u.at = from;
        } else {
            if (u.at >= u.end) return null;
            from = u.at;
            to = @intCast(@min(u.end, @max(u.at + 1, u.unicode_base.ClusterEnd(u.text.ptr, u.end, u.at))));
            u.at = to;
        }
        var i: usize = from;
        const char = utf8.next(u.text[0..to], &i);
        const cursive = justify_mod.mayBeCursive(char) and justify_mod.isCursive(u.unicode_base.CharScript(char, unicode.UNICODE_SCRIPT));
        return .{ .from = from, .to = to, .char = char, .cursive = cursive };
    }
};

/// A place a justified line widens inside a text fragment, at a CJK
/// character's side: at `at` in the text, `width` wide; at the
/// fragment's start, `lead`, it moves its text along.
pub const Gap = struct { at: u32, width: i32 };

/// The room left on a line given out at its opportunities as Chrome
/// 159 gives it (`justify.zig`, Blink's `ApplyJustification`; since
/// 1.67, before at its spaces only), each text by its own
/// `text-justify` (since 1.68): for `auto` after its spaces and tabs,
/// before and after its CJK ideographs and symbols; for `inter-word`
/// after its spaces; for `inter-character` before and after each
/// character but a cursive script's; none after the line's last
/// character - each the same share, the last what is left. A text's
/// spaces widen by the word spacing graphics adds
/// (`Fragment.word_spacing`) where each takes one share; a text that
/// widens elsewhere is cut into pieces there, each as wide as its text
/// and what widens after it - what widens before a character the piece
/// before it, or moving the text where it begins it -, a text read from
/// right to left from its end, as it is drawn (`cutRtl`); a tab is
/// wider.
/// What a fragment grew moves those right of it and widens the parts of
/// the inline boxes round it, on a line put in the order it is drawn in
/// too. A text combined (since 1.34) is a CJK character, an inline
/// block - and a ruby column whose annotation is wider than its base -
/// nothing that widens. The opportunities are counted in the order of
/// the line's text, from its end where it reads from right to left
/// (`rtl`), and given out in the order of its texts, each in the order
/// it is drawn in, as Blink counts and gives them (since 1.68): an
/// inline block of `inter-character` may move along by one before it.
/// False where the line has nothing to widen.
pub fn justify(l: *Layout, c: *Content, fragments: *List(box_mod.Fragment), first: u32, room: i32, rtl: bool) Error!bool {
    const m = l.memory;
    const items = c.items.items();
    const n = fragments.len - first;
    // The ruby columns whose annotations are wider than their bases.
    var shorter: List([2]u32) = .{};
    defer shorter.deinit(m);
    for (fragments.items()[first..]) |f| {
        if (f.kind != .box) continue;
        const b = items[f.item].box;
        if (!b.flags.ruby_column or (b.padding[left] == 0 and b.padding[right] == 0)) continue;
        var close = f.item + 1;
        while (close < items.len and !(items[close].kind == .close and items[close].box == b)) close += 1;
        try shorter.append(m, .{ f.item, close });
    }
    // How many opportunities, counted as Blink counts them
    // (`SetupJustificationOpportunity`): in the order of the line's
    // content - from its end, each text's units too, where the line
    // reads from right to left -, the one after the last taken off.
    var count: u32 = 0;
    {
        var ctx = justify_mod.Context{};
        const frags = fragments.items()[first..];
        for (0..n) |i| {
            const f = frags[if (rtl) n - 1 - i else i];
            switch (justifiedOf(c, f, shorter.items())) {
                .none => {},
                .char => |one| {
                    const sides = ctx.check(one.char, one.value, false);
                    count += @as(u32, @intFromBool(sides.before)) + @intFromBool(sides.after);
                },
                .text => |value| {
                    var units = JustifyUnits.init(c, f, rtl);
                    while (units.next()) |u| {
                        const sides = ctx.check(u.char, value, u.cursive);
                        count += @as(u32, @intFromBool(sides.before)) + @intFromBool(sides.after);
                    }
                },
            }
        }
        if (ctx.after and count > 0) count -= 1;
    }
    if (count == 0) return false;
    const each = @divTrunc(room, @as(i32, @intCast(count)));
    const rest = room - each * @as(i32, @intCast(count));
    // Each fragment: how much it grows, how far its text moves along
    // where it begins with a gap, the word spacing its spaces get, its
    // gaps (`Gap`) from `gaps_from`, and what widens past its right
    // where it is read from right to left and begins with a gap.
    const scratch = m.alloc(i32, 7 * n) orelse return error.OutOfMemory;
    defer m.free(i32, scratch);
    const grow = scratch[0..n];
    const lead = scratch[n .. 2 * n];
    const word = scratch[2 * n .. 3 * n];
    const gaps_from = scratch[3 * n .. 4 * n];
    const gaps_to = scratch[4 * n .. 5 * n];
    const moved = scratch[5 * n .. 6 * n];
    const trail = scratch[6 * n .. 7 * n];
    @memset(scratch, 0);
    var gaps: List(Gap) = .{};
    defer gaps.deinit(m);
    var cut = false;
    {
        // Given out as Blink's `JustifyResults` gives them: the line's
        // fragments in the order of its content, a text read from right
        // to left from its end - none past the count, which an
        // opportunity met in another order than counted may leave.
        var ctx = justify_mod.Context{};
        var k: u32 = 0;
        for (fragments.items()[first..], 0..) |f, j| {
            gaps_from[j] = @intCast(gaps.len);
            gaps_to[j] = @intCast(gaps.len);
            switch (justifiedOf(c, f, shorter.items())) {
                .none => {},
                .char => |one| {
                    const sides = ctx.check(one.char, one.value, false);
                    if (sides.before and k < count) ctx.took();
                    var before: i32 = 0;
                    var after: i32 = 0;
                    if (sides.before) before = share(&k, count, each, rest);
                    if (sides.after) after = share(&k, count, each, rest);
                    // An inline block moves along by what widens
                    // before it, as Blink's `spacing_before` moves it.
                    lead[j] = before;
                    grow[j] = before + after;
                },
                .text => |value| {
                    // Its spaces widen by word spacing where each takes
                    // one share after it; with `inter-character` one may
                    // take two, and it is cut there as anywhere else - and
                    // where one takes none, met past the count, beside
                    // one that takes a share: walked again so.
                    const was = ctx;
                    const was_k = k;
                    var by_word = value != .inter_character;
                    while (true) {
                        var spaces: u32 = 0;
                        var unshared = false;
                        var units = JustifyUnits.init(c, f, f.rtl());
                        while (units.next()) |u| {
                            const sides = ctx.check(u.char, value, u.cursive);
                            if (sides.before and k < count) ctx.took();
                            // Before a character is its left, its start
                            // where it is read from left to right.
                            const before_at = if (f.rtl()) u.to else u.from;
                            const after_at = if (f.rtl()) u.from else u.to;
                            if (sides.before) try widen(m, &gaps, f, before_at, share(&k, count, each, rest), &lead[j], &trail[j]);
                            if (sides.after) {
                                const w = share(&k, count, each, rest);
                                if (by_word and justify_mod.isSpace(u.char)) {
                                    if (w != 0) spaces += 1 else unshared = true;
                                } else {
                                    try widen(m, &gaps, f, after_at, w, &lead[j], &trail[j]);
                                }
                            }
                        }
                        if (by_word and unshared and spaces > 0) {
                            ctx = was;
                            k = was_k;
                            gaps.len = @intCast(gaps_from[j]);
                            lead[j] = 0;
                            trail[j] = 0;
                            by_word = false;
                            continue;
                        }
                        if (spaces > 0) word[j] = each;
                        break;
                    }
                    gaps_to[j] = @intCast(gaps.len);
                    // Read from right to left, they were met from its
                    // end: in the order of its text.
                    if (f.rtl()) std.mem.reverse(Gap, gaps.items()[@intCast(gaps_from[j])..@intCast(gaps_to[j])]);
                    if (gaps_to[j] > gaps_from[j]) cut = true;
                },
            }
        }
    }
    // How wide each text is now.
    for (fragments.items()[first..], 0..) |f, j| {
        if (f.kind != .text or f.hangs or f.tab or c.combined(items[f.item])) continue;
        if (word[j] == 0 and gaps_to[j] == gaps_from[j] and lead[j] == 0 and trail[j] == 0) continue;
        const item = items[f.item];
        var spacing = spacingOf(l, item.style);
        spacing.word += word[j];
        var width: i32 = lead[j];
        var piece = f.start;
        for (gaps.items()[@intCast(gaps_from[j])..@intCast(gaps_to[j])]) |g| {
            width += c.pieceLength(item, f, piece, g.at, spacing) + g.width;
            piece = g.at;
        }
        width += c.pieceLength(item, f, piece, f.end, spacing);
        grow[j] = width + trail[j] - f.width;
    }
    // What moves each fragment along: what grew left of it; what widens
    // a box's part: what grew in it.
    const frags = fragments.items()[first..];
    for (frags, 0..) |f, j| {
        for (frags, 0..) |o, i| {
            if (i == j or grow[i] == 0) continue;
            if (o.x +| o.width <= f.x) moved[j] +|= grow[i];
        }
    }
    for (frags, 0..) |*f, j| {
        if (f.kind == .box) {
            var within: i32 = 0;
            for (frags, 0..) |o, i| {
                if (i == j or grow[i] == 0) continue;
                if (o.x >= f.x and o.x +| o.width <= f.x +| f.width and o.x +| o.width > f.x) within +|= grow[i];
            }
            f.width +|= within;
        }
    }
    if (!cut) {
        for (frags, 0..) |*f, j| {
            f.x += moved[j];
            if (f.kind == .atomic) f.x += lead[j];
            if (f.kind != .text or f.hangs) continue;
            if (f.tab) {
                f.width += grow[j];
                continue;
            }
            f.word_spacing = word[j];
            if (c.combined(items[f.item])) {
                f.x += lead[j];
                continue;
            }
            f.x += lead[j];
            f.width += grow[j] - lead[j] - trail[j];
        }
        return true;
    }
    // The texts cut at their gaps, in their place on the line.
    var out: List(box_mod.Fragment) = .{};
    defer out.deinit(m);
    for (frags, 0..) |f, j| {
        var g = f;
        g.x += moved[j];
        if (f.kind == .atomic) g.x += lead[j];
        if (f.kind != .text or f.hangs) {
            try out.append(m, g);
            continue;
        }
        if (f.tab) {
            g.width += grow[j];
            try out.append(m, g);
            continue;
        }
        g.word_spacing = word[j];
        g.x += lead[j];
        if (c.combined(items[f.item])) {
            try out.append(m, g);
            continue;
        }
        const own = gaps.items()[@intCast(gaps_from[j])..@intCast(gaps_to[j])];
        if (own.len == 0) {
            g.width += grow[j] - lead[j] - trail[j];
            try out.append(m, g);
            continue;
        }
        const item = items[f.item];
        var spacing = spacingOf(l, item.style);
        spacing.word += word[j];
        if (f.rtl()) {
            try cutRtl(c, &out, g, f, item, own, spacing);
            continue;
        }
        var piece = f.start;
        var x = g.x;
        for (own, 0..) |gap, index| {
            var p = g;
            p.start = piece;
            p.end = gap.at;
            p.x = x;
            p.width = c.pieceLength(item, f, piece, gap.at, spacing) + gap.width;
            // Shaped with the text beside it as the whole was
            // (`pieceAround`). A gap at its end the last piece's: none
            // empty after it.
            const around = c.pieceAround(f, piece, gap.at);
            p.around_before = around.before;
            p.around_after = around.after;
            if (gap.at < f.end) p.join_after = false;
            if (index > 0) p.join_before = false;
            try out.append(m, p);
            x += p.width;
            piece = gap.at;
        }
        if (piece == f.end) continue;
        var p = g;
        p.start = piece;
        p.x = x;
        p.width = c.pieceLength(item, f, piece, f.end, spacing);
        p.join_before = false;
        p.around_before = c.pieceAround(f, piece, f.end).before;
        try out.append(m, p);
    }
    fragments.len = first;
    try fragments.appendSlice(m, out.items());
    return true;
}

/// A text read from right to left cut at its gaps (`own`, in the order
/// of its text) into `out`: each piece with the gap at its end in the
/// text - at its left, as its text is drawn from its right -, put from
/// the left from the text's last piece on.
pub fn cutRtl(c: *const Content, out: *List(box_mod.Fragment), g: box_mod.Fragment, f: box_mod.Fragment, item: Item, own: []const Gap, spacing: seam.Spacing) Error!void {
    var x = g.x;
    var k = own.len + 1;
    while (k > 0) {
        k -= 1;
        const piece_start = if (k > 0) own[k - 1].at else f.start;
        const piece_end = if (k < own.len) own[k].at else f.end;
        if (piece_start >= piece_end) continue;
        var p = g;
        p.start = piece_start;
        p.end = piece_end;
        p.x = x;
        p.width = c.pieceLength(item, f, piece_start, piece_end, spacing) + (if (k < own.len) own[k].width else 0);
        // Shaped with the text beside it as the whole was
        // (`pieceAround`).
        const around = c.pieceAround(f, piece_start, piece_end);
        p.around_before = around.before;
        p.around_after = around.after;
        if (piece_end < f.end) p.join_after = false;
        if (piece_start > f.start) p.join_before = false;
        try out.append(c.l.memory, p);
        x += p.width;
    }
}

/// What widens at `at` in text fragment `f`, `width` wide: where its
/// text begins, moving it along where it is read from left to right
/// (`lead`), past its right else (`trail`); a gap inside it elsewhere.
pub fn widen(m: memory_mod.Memory, gaps: *List(Gap), f: box_mod.Fragment, at: u32, width: i32, lead: *i32, trail: *i32) Error!void {
    if (at == f.start) {
        if (f.rtl()) trail.* += width else lead.* += width;
    } else if (width != 0) {
        try gaps.append(m, .{ .at = at, .width = width });
    }
}

/// The share of opportunity `k.*` of `count`, `k` on past it: `each`,
/// the last what is left too, none past the last.
pub fn share(k: *u32, count: u32, each: i32, rest: i32) i32 {
    defer k.* += 1;
    if (k.* >= count) return 0;
    return if (k.* + 1 == count) each + rest else each;
}

/// Whether a line of `units` reads from right to left: its paragraph
/// does.
pub fn lineRtl(c: *const Content, units: []const Unit) bool {
    if (!c.bidi) return c.block.style.text.direction == .rtl;
    return c.paragraphLevel(if (units.len > 0) units[0].item else 0) & 1 != 0;
}

/// Each character of the text `bidi` that the bidirectional algorithm
/// takes out (X9) at the level of the one after it, as ICU's
/// `adjustWSLevels` puts them and so Blink, where the annex's 5.2 has
/// the one before it: an override begun at the start of an inline box's
/// text is drawn with that text, not apart from it. One in the white
/// space before a separator keeps the paragraph's level (L1), as the
/// separator and that white space have it.
pub fn takeNextLevels(bidi: []const u8, levels: []u8) void {
    var end = bidi.len;
    var next: ?u8 = null;
    while (end > 0) {
        const last = utf8.readLast(bidi[0..end]);
        const start = end - last.length;
        if (next) |level| {
            if (takenOut(last.char)) @memset(levels[start..end], level);
        }
        next = levels[start];
        end = start;
    }
}

/// Whether `char` starts or ends an embedding or an override, which the
/// bidirectional algorithm takes out (X9) and which shows nothing.
pub fn embedding(char: u32) bool {
    return char >= 0x202A and char <= 0x202E;
}

/// Whether the bidirectional algorithm takes `char` out (X9): an
/// embedding's or override's start or their end, or a boundary neutral
/// (Bidi_Class BN in Unicode 16's DerivedBidiClass.txt).
pub fn takenOut(char: u32) bool {
    return switch (char) {
        0x202A...0x202E => true,
        0x0...0x8, 0xE...0x1B, 0x7F...0x84, 0x86...0x9F, 0xAD, 0x180E, 0x200B...0x200D, 0x2060...0x2065, 0x206A...0x206F, 0xFDD0...0xFDEF, 0xFEFF, 0xFFF0...0xFFF8, 0x1BCA0...0x1BCA3, 0x1D173...0x1D17A, 0xE0000...0xE00FF, 0xE01F0...0xE0FFF => true,
        // The last two code points of each plane.
        else => char & 0xFFFE == 0xFFFE and char <= 0x10FFFF,
    };
}

/// A line's height and baseline from what is on it; false for a line
/// that takes no room. `marker`: how far an outside marker - its
/// picture, or its text's line since 1.71 - reaches above the first
/// line's baseline (`Content.markerReach`).
/// `room`: how its annotations reach past its line box and the room its
/// content leaves in it (`Room`), on a page that holds a ruby annotation
/// (`flow.Layout.annotations`); left as it is on others.
/// Whether a line of `units` takes room: it holds text, an inline block,
/// a forced break, or an inline box with a margin, border or padding
/// across - not only boxes out of the flow and inline boxes of nothing.
pub fn takesRoom(c: *const Content, units: []const Unit) bool {
    const items = c.items.items();
    for (units) |u| {
        const item = items[u.item];
        switch (item.kind) {
            .text, .atomic, .line_break => return true,
            .out => {},
            .open, .close => {
                const b = item.box;
                // In quirks and limited-quirks mode a margin alone makes
                // no line (Blink's `IsInlineBoxStartEmpty`, since 1.73).
                // Each of them on its own: a padding a negative margin
                // takes back makes one too (since 1.78).
                const quirks = c.l.line_quirks;
                inline for (.{ left, right }) |side| {
                    if ((!quirks and b.margin[side] != 0) or b.border[side] != 0 or b.padding[side] != 0) return true;
                }
            },
        }
    }
    return false;
}

/// How far `text-box-edge` `edge` is from the baseline toward the over
/// side and the under side, for a font of `metrics` - its `ascent` and
/// `descent` as the line has them - (`Content.textEdges`): `text` those,
/// `cap` and `ex` the heights on the nearest 64th, `alphabetic` the
/// baseline. In a column (`column`) they stand where they stand across,
/// against the font's alphabetic baseline - not the middle line a column
/// set upright has for its baseline, `text` half the font's height each
/// way from that, on the 64th -, as Chrome 159 trims a vertical line
/// (1.71's review).
pub fn edgesOf(edge: css.TextBoxEdge, metrics: ?*const seam.Metrics, ascent: i32, descent: i32, column: bool) [2]i32 {
    var edges = [2]i32{ ascent, descent };
    // How far under the line's baseline the font's alphabetic one is: in
    // a column set about its middle line (its sides not the font's,
    // `seam.Orientation.sides`), the font's ascent less half its height.
    var shift: i32 = 0;
    if (column) {
        if (metrics) |m| {
            if (ascent != m.ascent or descent != m.descent) {
                const half = @divTrunc(m.ascent +| m.descent, 2);
                edges = .{ half, m.ascent +| m.descent -| half };
                shift = m.ascent -| half;
            }
        }
    }
    if (edge.auto) return edges;
    if (metrics) |m| {
        const height = switch (edge.over) {
            .text => 0,
            .cap => m.cap_edge,
            .ex => m.ex_edge,
        };
        if (height > 0) edges[0] = height -| shift;
    }
    if (edge.under == .alphabetic) edges[1] = shift;
    return edges;
}

/// An inline box's content area trimmed by its own `text-box-trim` (CSS
/// Inline 3 §4.1, since 1.71) to its `text-box-edge`, on each line it is
/// on: its background, its border, where it is - the line not, as Blink
/// sizes an inline box's fragment. On a line turned over (`flipped`) its
/// block-start is the under side.
pub fn trimBox(c: *const Content, item: *const box_mod.Item, v: Vertical, f: *box_mod.Fragment) void {
    const own = item.style.layout.text_box_trim;
    const face = item.face orelse return;
    const edges = edgesOf(item.style.text.text_box_edge, &face.metrics, v.font_ascent, v.font_descent, c.column);
    const starts = own == .trim_start or own == .trim_both;
    const ends = own == .trim_end or own == .trim_both;
    const over: i32 = if (if (c.flipped) ends else starts) v.font_ascent -| edges[0] else 0;
    const under: i32 = if (if (c.flipped) starts else ends) v.font_descent -| edges[1] else 0;
    f.y +|= over;
    f.height -|= over +| under;
}

/// A line that takes room trimmed as `text-box-trim` trims it (CSS
/// Inline 3 §4.1, since 1.71), as Blink trims a line box
/// (`InlineLayoutAlgorithm`'s `text-box-trim`): at its block-start side
/// where `start` - the block's first formatted line -, at its block-end
/// side where `end` - its last -, to its root inline box's `text-box-edge`
/// there: what it holds keeps its place against the baseline, the line
/// box ends at the edge - less high, or higher where the edge is past its
/// line height. A line turned over (`flipped`) has its under side at its
/// block-start. What it cut at the start: how far the line's floats go
/// up with it.
pub fn trimEnds(c: *Content, ln: *box_mod.Line, frags: []box_mod.Fragment, first: bool, start: bool, end: bool) Error!i32 {
    const edges = try c.textEdges(first);
    const at_start = if (c.flipped) edges[1] else edges[0];
    const at_end = if (c.flipped) edges[0] else edges[1];
    var cut: i32 = 0;
    if (start) {
        cut = ln.baseline -| at_start;
        ln.height -|= cut;
        ln.baseline -|= cut;
        for (frags) |*f| {
            if (f.kind != .out) f.y -|= cut;
        }
    }
    if (end) ln.height = ln.baseline +| at_end;
    return cut;
}

/// A trimmed line's annotations reaching past it at a trimmed end taking
/// no room there, as Chrome 159 lays them out.
pub fn ignoreRoom(room: *Room, start: bool, end: bool) void {
    if (start) {
        room.over = 0;
        room.space_over = 0;
    }
    if (end) {
        room.under = 0;
        room.space_under = 0;
    }
}

pub fn heightOf(c: *Content, units: []const Unit, frags: []box_mod.Fragment, ln: *box_mod.Line, first: bool, marker: i32, room: *Room) bool {
    const items = c.items.items();
    const root = if (first) c.root_first else c.root;
    const taken = takesRoom(c, units);
    if (!taken) {
        ln.height = 0;
        ln.baseline = 0;
        ln.annotation_room = 0;
        for (frags) |*f| f.y = 0;
        return false;
    }
    // A ruby annotation's line as high as the em boxes of its text and
    // its atomic boxes reach, its line heights and its inline boxes
    // counting nothing; one with a padding, a border or a margin above or
    // below as high as its own font's content area - as Blink sizes one
    // by its em boxes, or by its box where it has those (`emReach`,
    // `AnnotationBoxBlockAxisMargins`, since 1.62).
    const annotation = c.block.flags.ruby_annotation;
    const boxed = annotation and boxedAnnotation(c.block);
    // In quirks and limited-quirks mode the block's strut counts only on
    // a line with text or a forced break of the block's own - or of a
    // list item -, an inline box's only where it has those on the line or
    // a border or a padding at a side it has there (`Texted`; Blink's
    // `LineHeightMode::kQuirk`).
    const quirky = c.l.line_quirks and !annotation and !c.block.flags.list_item;
    const texts: Texted = if (quirky) .of(c, frags, units, first) else .{};
    const strut_counts = !quirky or texts.counts(c, none, null);
    // Without the strut the line reaches nothing yet - not 0, which a
    // `<br>` of a negative leading would not go below (Blink's empty
    // metrics).
    const unreached = Edges.nothing;
    var above: i32 = if (boxed) root.font_ascent else if (annotation) 0 else if (!strut_counts) unreached else root.ascent;
    var below: i32 = if (boxed) root.font_descent else if (annotation) 0 else if (!strut_counts) unreached else root.descent;
    var edge_height: i32 = 0;
    // The same without the ruby annotations (`Line.annotation_room`).
    var plain_above = above;
    var plain_below = below;
    // And without the emphasis marks' bands either: Blink's line box
    // (`Room`).
    var box_above = above -| if (boxed or annotation or !strut_counts) 0 else root.marks[0];
    var box_below = below -| if (boxed or annotation or !strut_counts) 0 else root.marks[1];
    // Ruby: the annotations of all the rubies on the line in rows, each
    // moved out by what `annotationRows` leaves in its fragment's `y`.
    const rows = c.ruby;
    if (rows) annotationRows(c, frags, first);
    // The inline boxes at the top or the bottom, each as high as it and
    // what is in it reach about its baseline (`Edges`); a picture there
    // as high as it is (`Edges.of`).
    var edges: Edges = .{};
    for (frags) |f| {
        if (f.kind != .box or annotation) continue;
        const v = c.verticalAt(f.item, first);
        if (v.edge == .no) continue;
        // In quirks mode an inline box's own height only as `Texted`
        // counts it.
        edges.add(f.item, v, !(quirky and !texts.counts(c, f.item, &f)));
    }
    for (frags) |f| {
        var v = c.verticalAt(f.item, first);
        if (rows and f.kind == .atomic and items[f.item].box.flags.ruby_annotation) rise(&v, f.y);
        if (f.kind == .out) continue;
        // An initial letter counts nothing (`placeLetter`), as Blink
        // leaves it out of the line's metrics (`PlaceInitialLetterBox`).
        if (f.kind == .atomic and f.item == c.letter) continue;
        if (annotation and (f.kind == .box or (boxed and f.kind == .text))) continue;
        if (f.kind == .text) {
            // The fallback fonts its text is drawn in, counted with its
            // box's own font where its line height is `normal` (1.57).
            const reach = if (annotation) c.emReach(items[f.item], f.start, f.end) else c.fallbackReach(items[f.item], f.start, f.end) orelse continue;
            const parent = c.verticalAt(v.parent, first);
            if (edges.len > 0 or parent.edge != .no) {
                if (edges.within(c, v.parent, first)) |e| {
                    e.reach(reach[0] -| parent.shift, reach[1] +| parent.shift);
                    continue;
                }
            }
            above = @max(above, reach[0] -| parent.shift);
            below = @max(below, reach[1] +| parent.shift);
            plain_above = @max(plain_above, reach[0] -| parent.shift);
            plain_below = @max(plain_below, reach[1] +| parent.shift);
            box_above = @max(box_above, reach[0] -| parent.shift);
            box_below = @max(box_below, reach[1] +| parent.shift);
            continue;
        }
        if (quirky and f.kind == .box and !texts.counts(c, f.item, &f)) {
            // But one at its parent's text top or bottom is a point of
            // no height there (Blink's pending empty metrics made
            // `FontHeight()` and moved; since 1.73).
            const kind = items[f.item].box.style.box.vertical_align.kind;
            if (kind != .text_top and kind != .text_bottom) continue;
            const at = if (kind == .text_top) v.ascent -| v.shift else -(v.descent +| v.shift);
            v.ascent = at;
            v.descent = -at;
            v.shift = 0;
            v.marks = .{ 0, 0 };
        }
        if (v.edge != .no) continue;
        if (edges.len > 0) {
            if (edges.within(c, v.parent, first)) |e| {
                e.reach(v.ascent -| v.shift, v.descent +| v.shift);
                continue;
            }
        }
        above = @max(above, v.ascent -| v.shift);
        below = @max(below, v.descent +| v.shift);
        if (f.kind == .atomic and items[f.item].box.flags.ruby_annotation) continue;
        plain_above = @max(plain_above, v.ascent -| v.shift);
        plain_below = @max(plain_below, v.descent +| v.shift);
        box_above = @max(box_above, v.ascent -| v.marks[0] -| v.shift);
        box_below = @max(box_below, v.descent -| v.marks[1] +| v.shift);
    }
    // In quirks mode the `<br>`s that give the line a height (`Texted`).
    for (texts.breaks[0..texts.breaks_len]) |index| {
        const v = c.verticalAt(index, first);
        // One in a box at the top or the bottom part of that box's height.
        if (edges.len > 0) {
            if (edges.within(c, v.parent, first)) |e| {
                e.reach(v.ascent -| v.shift, v.descent +| v.shift);
                continue;
            }
        }
        above = @max(above, v.ascent -| v.shift);
        below = @max(below, v.descent +| v.shift);
        plain_above = @max(plain_above, v.ascent -| v.shift);
        plain_below = @max(plain_below, v.descent +| v.shift);
        box_above = @max(box_above, v.ascent -| v.shift);
        box_below = @max(box_below, v.descent +| v.shift);
    }
    // What reaches nothing yet, nothing.
    inline for (.{ &above, &below, &plain_above, &plain_below, &box_above, &box_below }) |v| {
        if (v.* <= unreached / 2) v.* = 0;
    }
    // An outside marker's picture on the first line, its bottom on the
    // baseline: the line as high as it reaches, as Blink lays the
    // marker out in the line (since 1.62); a text marker's line as far
    // above the baseline as its ascent (since 1.71).
    above = @max(above, marker);
    plain_above = @max(plain_above, marker);
    box_above = @max(box_above, marker);
    for (frags) |f| {
        const e = edges.of(c, f, first, annotation) orelse continue;
        edge_height = @max(edge_height, e.height());
    }
    if (quirky) {
        // In quirks mode an inline box that gives the line no height
        // itself (`Texted`) but holds another box or a picture there is
        // as high as its line height for those at the top or the bottom
        // to align against - Blink's box fragments in its
        // `MetricsForTopAndBottomAlign` (since 1.73).
        var tops = false;
        var bottoms = false;
        for (frags) |f| {
            const e = edges.of(c, f, first, annotation) orelse continue;
            if (e.at == .top) tops = true;
            if (e.at == .bottom) bottoms = true;
        }
        for (frags) |f| {
            if (!tops and !bottoms) break;
            if (f.kind != .box or texts.counts(c, f.item, &f)) continue;
            const v = c.verticalAt(f.item, first);
            if (v.edge != .no or edges.within(c, v.parent, first) != null) continue;
            const parent_of = for (frags) |g| {
                if ((g.kind == .box or g.kind == .atomic) and c.verticalAt(g.item, first).parent == f.item) break true;
            } else false;
            if (!parent_of) continue;
            if (tops) above = @max(above, v.ascent -| v.shift);
            if (bottoms) below = @max(below, v.descent +| v.shift);
        }
    }
    if (edge_height > 0) {
        // The boxes at the top or bottom, in order, each against what
        // the line reaches so far, as Blink aligns them
        // (`ApplyBaselineShift`): one at the top taller than that
        // reaches further down, the rest keeping to the top; one at the
        // bottom further up, the rest keeping to the bottom.
        for (frags) |f| {
            const e = edges.of(c, f, first, annotation) orelse continue;
            const height = e.height();
            switch (e.at) {
                .no => {},
                .top => below = @max(below, height -| above),
                .bottom => above = @max(above, height -| below),
            }
        }
    }
    ln.height = above +| below;
    ln.annotation_room = @max(0, ln.height -| @max(plain_above +| plain_below, edge_height));
    ln.baseline = above;
    for (frags) |*f| {
        const item = items[f.item];
        var v = c.verticalAt(f.item, first);
        if (rows and f.kind == .atomic and item.box.flags.ruby_annotation) rise(&v, f.y);
        var shift = v.shift;
        // A box at the top or the bottom where all it holds reaches to
        // there; what is in it moved with it (since 1.73).
        if (v.edge != .no and f.kind != .text) {
            if (edges.of(c, f.*, first, annotation)) |e| shift = e.placed(above, below);
        }
        const moved = if (edges.len > 0 and (f.kind == .text or v.edge == .no)) edges.moveOf(c, v.parent, first, above, below) else 0;
        if (f.kind != .text) shift +|= moved;
        switch (f.kind) {
            .text => {
                const parent = c.verticalAt(v.parent, first);
                f.y = above +| parent.shift +| moved;
            },
            .box => {
                const b = item.box;
                f.y = above +| shift -| v.font_ascent -| b.padding[top] -| b.border[top];
                f.height = v.font_ascent +| v.font_descent +| b.padding[top] +| b.padding[bottom] +| b.border[top] +| b.border[bottom];
                if (c.l.text_box and item.style.layout.text_box_trim != .none and !b.flags.anonymous) trimBox(c, &item, v, f);
            },
            .atomic => {
                const b = item.box;
                f.y = above +| shift -| v.ascent +| b.margin[top];
            },
            // Where a box out of the flow would have been: the line's top.
            .out => f.y = 0,
        }
    }
    if (!annotation and edge_height == 0 and (c.ruby or c.marked or c.l.annotations)) {
        room.* = roomOf(c, frags, ln, first, above -| box_above, above +| box_below);
        if (c.flipped) room.* = .{ .over = room.under, .under = room.over, .space_over = room.space_under, .space_under = room.space_over };
    }
    if (c.flipped) flipLine(items, frags, ln);
    return true;
}

/// The boxes a line's text and forced breaks are in, for quirks mode's
/// line heights (`heightOf`): the first few - all of them counted where
/// there are more, as outside quirks mode.
pub const Texted = struct {
    boxes: [32]u32 = undefined,
    len: usize = 0,
    all: bool = false,
    /// The line's `<br>`s that give it a height of their own (`of`).
    breaks: [4]u32 = undefined,
    breaks_len: usize = 0,

    fn of(c: *const Content, frags: []const box_mod.Fragment, units: []const Unit, first: bool) Texted {
        var t: Texted = .{};
        for (frags) |f| {
            if (f.kind != .text or f.end <= f.start) continue;
            t.add(c.verticalAt(f.item, first).parent);
        }
        // A `<br>` gives a height of its own line height (`collectOne`)
        // where nothing before it on the line in its box - text, an
        // atomic box, an inline box with a border or a padding - has
        // given that box one (Blink's control items, since 1.73).
        const items = c.items.items();
        for (units, 0..) |u, k| {
            if (items[u.item].kind != .line_break) continue;
            const parent = c.verticalAt(u.item, first).parent;
            const sized = t.all or std.mem.indexOfScalar(u32, t.boxes[0..t.len], parent) != null or for (units[0..k]) |e| {
                const item = items[e.item];
                const gives = switch (item.kind) {
                    .text => e.end > e.start,
                    .atomic => true,
                    .open => item.box.border[left] != 0 or item.box.padding[left] != 0,
                    else => false,
                };
                if (gives and (e.item == parent or c.within(e.item, parent, first)) and c.unitesInto(e.item, parent, first)) break true;
            } else false;
            if (!sized and t.breaks_len < t.breaks.len) {
                t.breaks[t.breaks_len] = u.item;
                t.breaks_len += 1;
            }
        }
        return t;
    }

    fn add(t: *Texted, parent: u32) void {
        if (t.all or std.mem.indexOfScalar(u32, t.boxes[0..t.len], parent) != null) return;
        if (t.len == t.boxes.len) {
            t.all = true;
            return;
        }
        t.boxes[t.len] = parent;
        t.len += 1;
    }

    /// Whether the box of item `index` - the block's own for `none` -
    /// counts towards the line's height: it has text on the line, or an
    /// inline box, its part `frag`, a border or a padding at a side that
    /// part has - not a margin (Blink's empty items in quirks mode,
    /// `IsInlineBoxStartEmpty`).
    fn counts(t: *const Texted, c: *const Content, index: u32, frag: ?*const box_mod.Fragment) bool {
        if (t.all) return true;
        if (index != none) {
            const b = c.items.items()[index].box;
            const f = frag orelse return true;
            if (f.left_edge and (b.border[left] != 0 or b.padding[left] != 0)) return true;
            if (f.right_edge and (b.border[right] != 0 or b.padding[right] != 0)) return true;
        }
        return std.mem.indexOfScalar(u32, t.boxes[0..t.len], index) != null;
    }
};

/// A line's boxes at the top or the bottom (`vertical-align`), for
/// `heightOf`: each as high as it and what it holds reach about its
/// baseline - the boxes and text in it, but those in a box at the top
/// or the bottom in it, which is one of its own -, as Blink unites a
/// box's children's metrics into it and aligns it by them
/// (`ApplyBaselineShift`; since 1.73). The first few; what is in more
/// counts as it sits.
pub const Edges = struct {
    const Edge = struct {
        item: u32,
        at: @FieldType(Vertical, "edge"),
        /// Its baseline's distance below the block's as it sat.
        shift: i32,
        ascent: i32,
        descent: i32,

        /// What is in it reaching `a` above the block's baseline and `d`
        /// below, as it sat.
        fn reach(e: *Edge, a: i32, d: i32) void {
            e.ascent = @max(e.ascent, a +| e.shift);
            e.descent = @max(e.descent, d -| e.shift);
        }

        /// Its baseline's distance below the block's once put at the top
        /// or the bottom of a line reaching `above` and `below`.
        fn placed(e: *const Edge, above: i32, below: i32) i32 {
            return if (e.at == .top) counted(e.ascent) -| above else below -| counted(e.descent);
        }

        fn height(e: *const Edge) i32 {
            return counted(e.ascent) +| counted(e.descent);
        }

        /// A reach that counts nothing yet as none.
        fn counted(v: i32) i32 {
            return if (v <= nothing / 2) 0 else v;
        }
    };

    /// A box's height that counts not yet.
    const nothing: i32 = std.math.minInt(i32) / 4;

    boxes: [16]Edge = undefined,
    len: usize = 0,

    fn add(es: *Edges, item: u32, v: Vertical, counts: bool) void {
        if (es.len == es.boxes.len or es.find(item) != null) return;
        es.boxes[es.len] = .{ .item = item, .at = v.edge, .shift = v.shift, .ascent = if (counts) v.ascent else nothing, .descent = if (counts) v.descent else nothing };
        es.len += 1;
    }

    /// The box at the top or the bottom fragment `f` is of, where it is
    /// one: an inline box as `add` took it up - as high as it alone
    /// where more than `boxes` holds are on the line -, a picture as
    /// high as it is; none for an annotation's inline box nor the
    /// initial letter.
    fn of(es: *Edges, c: *const Content, f: box_mod.Fragment, first: bool, annotation: bool) ?Edge {
        if (f.kind != .box and f.kind != .atomic) return null;
        if (annotation and f.kind == .box) return null;
        if (f.kind == .atomic and f.item == c.letter) return null;
        const v = c.verticalAt(f.item, first);
        if (v.edge == .no) return null;
        if (f.kind == .box) {
            if (es.find(f.item)) |e| return e.*;
        }
        return .{ .item = f.item, .at = v.edge, .shift = v.shift, .ascent = v.ascent, .descent = v.descent };
    }

    fn find(es: *Edges, item: u32) ?*Edge {
        for (es.boxes[0..es.len]) |*e| {
            if (e.item == item) return e;
        }
        return null;
    }

    /// The box at the top or the bottom nearest round what is in the
    /// inline box `index` (or is it): one of the line's, put in where
    /// it has no part of its own on it.
    fn within(es: *Edges, c: *const Content, index: u32, first: bool) ?*Edge {
        var up = index;
        var depth: usize = 0;
        while (up != none and depth < 256) : (depth += 1) {
            const v = c.verticalAt(up, first);
            if (v.edge != .no) {
                if (es.find(up)) |e| return e;
                es.add(up, v, true);
                return es.find(up);
            }
            up = v.parent;
        }
        return null;
    }

    /// How far what is in the inline box `index` moves with the box at
    /// the top or the bottom nearest round it; 0 in none.
    fn moveOf(es: *Edges, c: *const Content, index: u32, first: bool, above: i32, below: i32) i32 {
        const e = es.within(c, index, first) orelse return 0;
        return e.placed(above, below) -| e.shift;
    }
};

/// An item sitting as `v` moved up by `by` (down where negative).
pub fn rise(v: *Vertical, by: i32) void {
    v.ascent +|= by;
    v.descent -|= by;
}

/// How a line laid out in `heightOf` stands in its line box, from `top`
/// to `bottom` down from the line's top - the box its content without
/// the ruby annotations makes - as Blink measures it
/// (`ComputeAnnotationOverflow`, since 1.63): how far its annotations
/// reach past the box over and under, and what its content leaves of it
/// there - its text by the em boxes of its fonts (`emReach`; past them
/// on a side its emphasis marks go, by their band), its inline blocks
/// and its annotations by their margin boxes, its inline boxes counting
/// nothing; where that is less than its font's size high, as if it
/// held that much in the middle of the line box.
pub fn roomOf(c: *const Content, frags: []const box_mod.Fragment, ln: *const box_mod.Line, first: bool, top_at: i32, bottom_at: i32) Room {
    const items = c.items.items();
    var over = ln.baseline;
    var under = ln.baseline;
    for (frags) |f| {
        const item = items[f.item];
        switch (f.kind) {
            .text => {
                if (item.kind != .text or f.end <= f.start) continue;
                var em = c.emReach(item, f.start, f.end);
                if (emphasis.markOf(c.l.unicode_base, item.style) != null) {
                    if (emphasis.overSide(item.style, c.block.style.text.writing_mode, item.box.node)) {
                        em[0] +|= emphasis.room(item.style);
                    } else em[1] +|= emphasis.room(item.style);
                }
                over = @min(over, f.y -| em[0]);
                under = @max(under, f.y +| em[1]);
            },
            .atomic => {
                const b = item.box;
                over = @min(over, f.y -| b.margin[top]);
                under = @max(under, f.y +| b.height +| b.margin[bottom]);
            },
            else => {},
        }
    }
    const style = if (first) (c.block.line orelse c.block.style) else c.block.style;
    const size = seam.fromPx(style.font.size);
    if (under -| over < size) {
        const half = @max(0, @divTrunc(bottom_at -| top_at -| size, 2));
        over = top_at +| half;
        under = bottom_at -| half;
    }
    return .{
        .over = top_at,
        .under = @max(0, ln.height -| bottom_at),
        .space_over = @max(0, over -| top_at),
        .space_under = @max(0, bottom_at -| under),
    };
}

/// The ruby annotations of a line in rows across all the rubies on it,
/// as Blink lays them out (`RubyBlockPositionCalculator`, since 1.63):
/// each annotation of a ruby with no other inside its base on its side
/// in the first row, one over those - an annotation of a ruby whose base
/// holds another, of a later level in its column (`Flags.ruby_level`),
/// or stacked out past a spanning one (`ruby.outside`) - in the row past
/// theirs. A row's annotations share a baseline, as far out from the
/// block's as the farthest of them sat (`ruby.vertical`), or the row
/// before it reaches, and as the deepest of them goes in from its
/// baseline: the less deep ones out from their bases. How far each moves
/// up - down for one under - is left in its fragment's `y`, for
/// `heightOf` to set it there. Lines down a column too, as Chrome 159
/// sets them (since 1.64).
pub fn annotationRows(c: *const Content, frags: []box_mod.Fragment, first: bool) void {
    const items = c.items.items();
    // A row's place before the annotation's move is known: its fragment's
    // `y` is `unplaced` and the row.
    const unplaced: i32 = std.math.minInt(i32);
    var deepest: i32 = 0;
    for (frags) |*f| {
        if (f.kind != .atomic or !items[f.item].box.flags.ruby_annotation) continue;
        const v = c.verticalAt(f.item, first);
        f.y = if (v.parent == none or v.edge != .no) 0 else unplaced + 1;
        if (f.y != 0) deepest = 1;
    }
    if (deepest == 0) return;
    // The rows: each past those inside it, as long as one moves - a few
    // times over for annotations of rubies in rubies.
    var pass: u32 = 0;
    var moved = true;
    while (moved and pass < 8) : (pass += 1) {
        moved = false;
        for (frags) |*a| {
            if (a.kind != .atomic or a.y <= unplaced or a.y >= 0) continue;
            const ab = items[a.item].box;
            const va = c.verticalAt(a.item, first);
            const under = ruby.isUnder(ab, first);
            for (frags) |*x| {
                if (x == a or x.kind != .atomic or x.y <= unplaced or x.y >= 0) continue;
                // In its column: its base, and the annotations before it.
                if (x.item <= va.parent or x.item >= a.item) continue;
                const xb = items[x.item].box;
                if (ruby.isUnder(xb, first) != under) continue;
                if (ruby.outside(xb, ab, under)) {
                    if (x.y <= a.y) {
                        x.y = a.y + 1;
                        moved = true;
                    }
                } else if (a.y <= x.y) {
                    a.y = x.y + 1;
                    moved = true;
                }
                deepest = @max(deepest, @max(a.y, x.y) - unplaced);
            }
        }
    }
    for ([_]bool{ false, true }) |under| {
        // How far out the row before reaches from the block's baseline.
        var reach: ?i32 = null;
        var row: i32 = 1;
        while (row <= deepest) : (row += 1) {
            var inner: i32 = reach orelse std.math.minInt(i32);
            var deep: i32 = 0;
            var any = false;
            for (frags) |f| {
                if (f.kind != .atomic or f.y != unplaced + row) continue;
                const b = items[f.item].box;
                if (ruby.isUnder(b, first) != under) continue;
                const v = c.verticalAt(f.item, first);
                inner = @max(inner, ruby.innerOf(v, under));
                deep = @max(deep, depthOf(b, v, under));
                any = true;
            }
            if (!any) continue;
            const baseline = inner +| deep;
            var out = baseline;
            for (frags) |*f| {
                if (f.kind != .atomic or f.y != unplaced + row) continue;
                const b = items[f.item].box;
                if (ruby.isUnder(b, first) != under) continue;
                const v = c.verticalAt(f.item, first);
                const d = depthOf(b, v, under);
                const by: i32 = @max(0, baseline -| d -| ruby.innerOf(v, under));
                f.y = if (under) -by else by;
                out = @max(out, baseline +| (v.ascent +| v.descent -| d));
            }
            reach = out;
        }
    }
    // Any left unplaced (none should be) stays where it was.
    for (frags) |*f| {
        if (f.kind == .atomic and items[f.item].box.flags.ruby_annotation and f.y > unplaced and f.y <= unplaced +| deepest) f.y = 0;
    }
}

/// How far an annotation `b`, sitting as `v`, goes in from its own
/// baseline toward its base: down to its margin box's bottom over the
/// base, up to its top under it.
pub fn depthOf(b: *const Box, v: Vertical, under: bool) i32 {
    const outer = v.ascent +| v.descent;
    const baseline = @min(outer, b.margin[top] +| (b.first_baseline orelse b.height));
    return if (under) baseline else outer -| baseline;
}

/// A line of a `vertical-lr` block, laid out with its over side at the
/// top of the turned frame - its block-start side, the left -, turned
/// over within its height: the over side of a column is its right
/// (CSS Writing Modes 3's 4.1), the block's end here. Its baseline is
/// then as far from its block-start side as its under side reaches.
/// What is out of the flow stays at the line's start. Since 1.29.
pub fn flipLine(items: []const Item, frags: []box_mod.Fragment, ln: *box_mod.Line) void {
    const h = ln.height;
    ln.baseline = h -| ln.baseline;
    for (frags) |*f| switch (f.kind) {
        .text => f.y = h -| f.y,
        .box => f.y = h -| f.y -| f.height,
        .atomic => {
            const b = items[f.item].box;
            const outer = b.margin[top] +| b.height +| b.margin[bottom];
            f.y = h -| f.y -| outer +| 2 *| b.margin[top];
        },
        .out => {},
    };
}
