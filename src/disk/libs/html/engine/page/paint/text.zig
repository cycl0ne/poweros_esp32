// SPDX-License-Identifier: MIT
//! Text as the painter draws it (moved out of paint.zig): runs of text and
//! their shadows, list markers, the text of lines and of vertical columns,
//! emphasis marks, and `text-overflow`'s ellipses.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const memory_mod = @import("../../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("../../tree.zig");
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const flow = @import("../flow.zig");
const fx_mod = @import("../fx.zig");
const line = @import("../line.zig");
const emphasis = @import("../emphasis.zig");
const ruby = @import("../ruby.zig");
const math_paint = @import("../math/paint.zig");
const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const right = box_mod.right;
const left = box_mod.left;
const paint = @import("../paint.zig");
const Item = paint.Item;
const Caret = paint.Caret;
const Area = paint.Area;
const all_sides = paint.all_sides;
const Link = paint.Link;
const isLayer = paint.isLayer;
const toPx = paint.toPx;
const Painter = paint.Painter;
const paint_widgets = @import("widgets.zig");
const colourOf = paint_widgets.colourOf;
const paint_borders = @import("borders.zig");
const hasBackground = paint_borders.hasBackground;
const paint_decorations = @import("decorations.zig");
const ColumnRun = paint_decorations.ColumnRun;
const alongOf = paint_decorations.alongOf;
const underlineRight = paint_decorations.underlineRight;
const Cut = paint_decorations.Cut;
const Kept = paint_decorations.Kept;
const joinsBefore = paint_decorations.joinsBefore;

/// A text's shadows (`text-shadow`, CSS Text Decoration 3's §4),
/// the last listed lowest, under it: `text` - unless it is room
/// alone (`glyphs` false) - and its lines moved and in each shadow's
/// colour, blurred where it says.
/// A run of text: its glyphs filled, and stroked where its style
/// says (`-webkit-text-stroke`), the stroke under the fill where
/// `paint-order` puts it first. As coverage, the glyphs alone.
pub fn addText(p: *Painter, st: *const css.Style, text: Item) Error!void {
    const stroke = (if (p.coverage == null) strokeOf(st, text) else null) orelse return p.add(text);
    const first = strokeFirst(st);
    if (first) try p.add(stroke);
    try p.add(text);
    if (!first) try p.add(stroke);
}

pub fn textShadows(p: *Painter, b: *const Box, st: *const css.Style, text: Item, glyphs: bool, face: *const box_mod.Face, x: i32, baseline: i32, w: i32, first: bool) Error!void {
    const e = st.effects;
    const list = (e.text_shadows orelse return)[0..e.text_shadow_count];
    var i = list.len;
    while (i > 0) {
        i -= 1;
        const sh = list[i];
        const colour = colourOf(st, sh.colour);
        if (colour >> 24 == 0) continue;
        const dx = seam.fromPx(sh.x);
        const dy = seam.fromPx(sh.y);
        var grouped = false;
        if (sh.blur > 0) {
            if (p.fx) |store| {
                const start: u32 = @intCast(store.filters.len);
                try store.filters.append(p.memory, .{ .kind = .blur, .deviation = sh.blur / 2 });
                const index = try store.add(p.memory, .{ .group = .{ .filters = .{ start, 1 } } });
                try p.add(.{ .kind = .group, .box = b, .x = fx_mod.pixels(text.x +| dx) * seam.unit, .y = fx_mod.pixels(text.y +| dy) * seam.unit, .effect = index });
                grouped = true;
            }
        }
        if (glyphs) {
            var shadow = text;
            shadow.x +|= dx;
            shadow.y +|= dy;
            // Down a column its baseline is a line across.
            shadow.baseline +|= if (text.column != 0) dx else dy;
            shadow.colour = colour;
            shadow.lines = null;
            shadow.ink = true;
            try p.add(shadow);
            // A stroked text's shadow is of its stroke too.
            if (strokeOf(st, shadow)) |s| {
                var stroke = s;
                stroke.colour = colour;
                try p.add(stroke);
            }
        }
        p.tint = .{ .dx = dx, .dy = dy, .colour = colour };
        defer p.tint = null;
        try p.decorations(b, face, x, baseline, w, first);
        p.tint = null;
        if (grouped) try p.add(.{ .kind = .ungroup, .box = b, .x = 0, .y = 0 });
    }
}

/// A box's background and borders in `st`, its style, its border box
/// at (`x`, `y`) - a part of it, for an inline box, with the sides
/// `sides` -, its pictures placed in `whole`, the border box its parts
/// make put end to end, where it is given.
pub fn decorate(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area) Error!void {
    if (box.flags.anonymous or box.flags.hidden or p.coverage != null) return;
    // A block broken across columns that clones its decorations: in
    // the piece of the columns painted, the part of it there, with
    // every side, as Chrome 158 paints each of its fragments (since
    // 1.56).
    if (box.kind == .block and whole == null) {
        if (p.span) |sp| {
            if (st.columns.decoration_clone and (y < sp.from or y +| h > sp.to)) {
                const t = @max(y, sp.from);
                const b = @min(y +| h, sp.to);
                if (b > t) try p.decorateBox(box, st, x, t, w, b - t, sides, null);
                return;
            }
            // What of a box broken before its block-end border and
            // padding is none of it, or where a box around it clones
            // its decorations (`box.Gap`), left out: the parts of it
            // between, each within its own clip - its gaps in the
            // order they are down the flow.
            var at = sp.from;
            var gapped = false;
            for (sp.m.gaps) |g| {
                if (g.box != box) continue;
                const g0 = sp.dy +| g.top;
                const g1 = sp.dy +| g.bottom;
                if (g1 <= sp.from or g0 >= sp.to) continue;
                gapped = true;
                if (g0 > at) try p.decorateWithin(box, st, x, y, w, h, sides, whole, at, g0);
                at = @max(at, g1);
            }
            if (gapped) {
                if (sp.to > at) try p.decorateWithin(box, st, x, y, w, h, sides, whole, at, sp.to);
                return;
            }
        }
    }
    try p.decorateBox(box, st, x, y, w, h, sides, whole);
    // A select's arrow, over its ground, at its end.
    if (box.field == .menu and st.ui.appearance != .none) try p.selectArrow(box, st, x, y);
}

/// A box's background and borders (`decorateBox`) drawn from `from`
/// to `to` down the page alone.
pub fn decorateWithin(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area, from: i32, to: i32) Error!void {
    const far = std.math.maxInt(i32) / 4;
    const link = Link{ .box = box, .kind = .clip, .area = .{ .x = -far, .y = from, .width = 2 * far, .height = to -| from } };
    try p.openLink(link);
    try p.decorateBox(box, st, x, y, w, h, sides, whole);
    try p.closeLink(link);
}

/// What is marked in a text field's run (`after` false: under its
/// text), or its caret (`after`): a line a pixel wide in
/// `caret-color`, its text's colour for `auto`. Down a column (since
/// 1.32), along it: the caret a line across it.
pub fn fieldMarks(p: *Painter, b: *const Box, ls: *const box_mod.Lines, f: box_mod.Fragment, text: Item, c: Caret, after: bool) Error!void {
    const it = &ls.items[f.item];
    const font = text.font orelse return;
    // The run's place in what the field shows: from where to where.
    var from: ?u32 = null;
    var to: u32 = 0;
    var w = line.Walk.of(ls.anchors, it);
    while (w.next()) |step| {
        if (step.end <= step.start or step.start < f.start) continue;
        if (step.end > f.end) break;
        if (from == null) from = @intCast(step.from);
        to = @intCast(step.to);
    }
    const low = from orelse return;
    const placeholder = b.pseudo == .placeholder;
    const column: ?seam.Orientation = if (text.column != 0) @enumFromInt(text.column) else null;
    // Read back from its end: right to left, or up a column.
    const back = if (column) |o| (o == .sideways_left) != text.rtl else text.rtl;
    const start = if (column != null) text.y else text.x;
    const length = if (column != null) text.height else text.width;
    // How far into the run a place of what the field shows is.
    const reach = struct {
        fn of(pp: *Painter, lss: *const box_mod.Lines, ff: box_mod.Fragment, item: *const box_mod.Item, t: Item, fnt: *anyopaque, at: u32, o: ?seam.Orientation, from_end: bool, long: i32) i32 {
            var walk = line.Walk.of(lss.anchors, item);
            var pos: u32 = ff.start;
            while (walk.next()) |step| {
                if (step.end <= step.start or step.start < ff.start) continue;
                if (step.end > ff.end) break;
                if (step.from >= at) break;
                pos = step.end;
            }
            const width = if (pos > ff.start) pp.layout.fonts.lengthIn(fnt, lss.text[ff.start..pos], t.spacing, o, t.rtl) else 0;
            return if (from_end) long - width else width;
        }
    }.of;
    if (!after) {
        if (placeholder or c.at == c.anchor) return;
        const lo = @min(c.at, c.anchor);
        const hi = @max(c.at, c.anchor);
        // The line break that ends the run marked: a space's width
        // past its end, as Blink draws it (since 1.36).
        const src = it.box.text;
        if (lo <= to and hi > to and to < src.len and src[to] == '\n') {
            const blank = p.layout.fonts.lengthIn(font, " ", text.spacing, column, text.rtl);
            const edge = if (back) start - blank else start + length;
            if (column != null) {
                try p.add(.{ .kind = .rect, .box = b, .x = text.x, .y = edge, .width = text.width, .height = blank, .colour = c.highlight });
            } else try p.add(.{ .kind = .rect, .box = b, .x = edge, .y = text.y, .width = blank, .height = text.height, .colour = c.highlight });
        }
        const a = @max(lo, low);
        const z = @min(hi, to);
        if (z <= a) return;
        const x0 = reach(p, ls, f, it, text, font, a, column, back, length);
        const x1 = reach(p, ls, f, it, text, font, z, column, back, length);
        const near = start + @min(x0, x1);
        const span = @max(seam.unit, @as(i32, @intCast(@abs(x1 - x0))));
        if (column != null) return p.add(.{ .kind = .rect, .box = b, .x = text.x, .y = near, .width = text.width, .height = span, .colour = c.highlight });
        try p.add(.{ .kind = .rect, .box = b, .x = near, .y = text.y, .width = span, .height = text.height, .colour = c.highlight });
        return;
    }
    // With text marked no caret is drawn, as Blink has it (since
    // 1.36).
    if (!placeholder and c.at != c.anchor) return;
    const at: u32 = if (placeholder) low else c.at;
    if (at < low or at > to) return;
    const st = b.style;
    const colour = if (st.ui.caret_color_auto) textColourOf(st) else colourOf(st, st.ui.caret_color);
    const x = start + (if (placeholder) (if (back) length else 0) else reach(p, ls, f, it, text, font, at, column, back, length));
    const placed = @min(x, start + length) - (if (back) seam.unit else 0);
    if (column != null) return p.add(.{ .kind = .rect, .box = b, .x = text.x, .y = placed, .width = text.width, .height = seam.unit, .colour = colour });
    try p.add(.{ .kind = .rect, .box = b, .x = placed, .y = text.y, .width = seam.unit, .height = text.height, .colour = colour });
}

pub fn markerOf(p: *Painter, item: *const Box, marker: *const Box, x: i32, y: i32) Error!void {
    if (item.flags.hidden) return;
    const run = marker.first orelse return;
    // `list-style-image`'s picture.
    if (run.picture != null) return p.replacedContent(run, x + marker.x + run.x, y + marker.y + run.y);
    const f = try p.layout.face(marker.style.font);
    if (item.frame.vertical()) {
        // Beside a column's first line, set down it (since 1.29): its
        // baseline as far from its block-start side - its right in
        // `vertical-rl` - as `line.placeMarker` put it.
        const o = line.orientationIn(item.style.text.writing_mode, marker.style);
        const from = marker.first_baseline orelse 0;
        const point = x + marker.x + (if (item.frame == .rl) marker.width - from else from);
        var down = Item{
            .kind = .text,
            .box = marker,
            .x = x + marker.x,
            .y = y + marker.y,
            .width = marker.width,
            .height = marker.height,
            .colour = textColourOf(marker.style),
            .font = f.font,
            .text = run.text,
            .baseline = point,
            .column = @intFromEnum(o),
            .spacing = spacingOf(p.layout, marker.style),
        };
        // A disclosure style's triangle, as across (since 1.71); a
        // disc, a circle or a square drawn as Blink draws it down a
        // column, not the font's character, the suffix's space after
        // it not drawn (since 1.71).
        if (p.coverage == null and p.fx != null) {
            const back = (item.frame == .lr_up) != (marker.style.text.direction == .rtl);
            if (disclosureOf(run.text)) |towards| try p.columnDisclosure(&down, f, o, towards, back, symbolMarker(marker));
            if (bulletOf(marker.style, run.text)) |bullet| {
                try p.columnBullet(marker, bullet, f, o, point, item.frame != .lr_up, down.y, down.y +| down.height, back, down.colour);
                if (mem.trim(u8, run.text[std.unicode.utf8ByteSequenceLength(run.text[0]) catch 1 ..], " ").len == 0) return;
            }
        }
        if (down.text.len == 0) return;
        // Its tabs to their stops down the column, as across.
        if (mem.indexOfScalar(u8, run.text, '\t') != null) {
            const back = (item.frame == .lr_up) != (marker.style.text.direction == .rtl);
            const tab = line.markerTab(p.layout, marker.style, f);
            var pen: i32 = 0;
            var it = mem.splitScalar(u8, run.text, '\t');
            var first = true;
            while (it.next()) |piece| {
                if (!first) pen +|= tab.width(pen);
                first = false;
                if (piece.len == 0) continue;
                var one = down;
                one.text = piece;
                one.height = line.markerPiece(p.layout, marker.style, f, piece, down.spacing, o);
                one.y = if (back) down.y +| down.height -| pen -| one.height else down.y +| pen;
                try p.addText(marker.style, one);
                pen +|= one.height;
            }
            return;
        }
        return p.addText(marker.style, down);
    }
    const item_at = Item{
        .kind = .text,
        .box = marker,
        .x = x + marker.x,
        .y = y +| marker.y,
        .width = marker.width,
        .height = marker.height,
        .colour = textColourOf(marker.style),
        .font = f.font,
        .text = run.text,
        .baseline = y +| marker.y +| (marker.first_baseline orelse 0),
        // Its letter and word spacing, as `line.placeMarker` measured
        // it (since 1.78).
        .spacing = spacingOf(p.layout, marker.style),
    };
    // A disclosure style's triangle, a disc, a circle or a square
    // drawn as Blink paints a symbol marker, not the font's
    // character (since 1.71): at the marker's start, the rest of its
    // text after it.
    if (p.coverage == null and p.fx != null) {
        const rtl = marker.style.text.direction == .rtl;
        const towards = disclosureOf(run.text);
        const bullet = bulletOf(marker.style, run.text);
        if (towards != null or bullet != null) {
            const length: usize = if (towards != null) 3 else std.unicode.utf8ByteSequenceLength(run.text[0]) catch 1;
            const advance = p.layout.fonts.width(f.font, run.text[0..length], .{});
            if (towards) |t| {
                const side = disclosureSide(f);
                const gx = if (rtl) item_at.x +| item_at.width -| side else item_at.x;
                try p.addWidget(marker, gx, item_at.baseline -| side, side, side, disclosureWidget(t, item_at.colour));
            } else try p.bulletShape(marker, bullet.?, f, item_at.x, item_at.x +| item_at.width, item_at.baseline, rtl, item_at.colour);
            var rest = item_at;
            rest.text = run.text[length..];
            // The symbol as wide as the marker (`line.symbolWidth`,
            // since 1.71): the rest of no width.
            const used = @min(advance, item_at.width);
            if (!rtl) rest.x +|= used;
            rest.width = @max(rest.width -| used, 0);
            rest.rtl = rtl;
            if (rest.text.len > 0) try p.addText(marker.style, rest);
            return;
        }
    }
    // Its tabs to their stops (`line.markerTab`, since 1.78): the
    // pieces between them drawn one after another from its start - its
    // right where it reads from right to left, as Blink sets a right-
    // to-left marker's tabs from there.
    if (mem.indexOfScalar(u8, run.text, '\t') != null) {
        const rtl = marker.style.text.direction == .rtl;
        const tab = line.markerTab(p.layout, marker.style, f);
        var pen: i32 = 0;
        var it = mem.splitScalar(u8, run.text, '\t');
        var first = true;
        while (it.next()) |piece| {
            if (!first) pen +|= tab.width(pen);
            first = false;
            if (piece.len == 0) continue;
            var one = item_at;
            one.text = piece;
            one.width = line.widthInLevels(p.layout, f.font, piece, item_at.spacing, rtl);
            one.x = if (rtl) item_at.x +| item_at.width -| pen -| one.width else item_at.x +| pen;
            if (!try p.markerRuns(marker, one)) try p.addText(marker.style, one);
            pen +|= one.width;
        }
        return;
    }
    if (try p.markerRuns(marker, item_at)) return;
    try p.addText(marker.style, item_at);
}

/// An outside marker's text drawn in the order the bidirectional
/// algorithm puts it, at the marker's direction - isolated, as CSS
/// Lists 3 makes a marker (since 1.71): its stretches of one level
/// from the left, those of an odd level read from right to left, the
/// white space that ends it at the marker's own level (UAX #9's L1
/// and L2). False where it is all of one level from left to right,
/// or its levels cannot be had: drawn as it is.
pub fn markerRuns(p: *Painter, marker: *const Box, whole: Item) Error!bool {
    const text = whole.text;
    const rtl = marker.style.text.direction == .rtl;
    if (text.len == 0 or text.len > 256) return false;
    if (!rtl) {
        for (text) |c| {
            if (c >= 0x80) break;
        } else return false;
    }
    var levels: [256]u8 = undefined;
    if (!p.layout.fonts.levels(text, if (rtl) .right_to_left else .left_to_right, levels[0..text.len])) return false;
    const para: u8 = @intFromBool(rtl);
    // L1.
    var end = text.len;
    while (end > 0 and (text[end - 1] == ' ' or text[end - 1] == '\t')) : (end -= 1) levels[end - 1] = para;
    // The stretches of one level, in the order of the text.
    const Stretch = struct { from: u16, to: u16, level: u8 };
    var stretches: [64]Stretch = undefined;
    var n: usize = 0;
    var at: usize = 0;
    while (at < text.len) {
        var e = at + 1;
        while (e < text.len and levels[e] == levels[at]) e += 1;
        if (n == stretches.len) return false;
        stretches[n] = .{ .from = @intCast(at), .to = @intCast(e), .level = levels[at] };
        n += 1;
        at = e;
    }
    if (n == 1 and stretches[0].level == 0) return false;
    // L2.
    var highest: u8 = 0;
    var least: u8 = 0xFF;
    for (stretches[0..n]) |st| {
        highest = @max(highest, st.level);
        least = @min(least, st.level);
    }
    var level = highest;
    while (level >= (least | 1)) : (level -= 1) {
        var k: usize = 0;
        while (k < n) {
            if (stretches[k].level < level) {
                k += 1;
                continue;
            }
            var e = k;
            while (e < n and stretches[e].level >= level) e += 1;
            mem.reverse(Stretch, stretches[k..e]);
            k = e;
        }
    }
    var x = whole.x;
    for (stretches[0..n]) |st| {
        const piece = text[st.from..st.to];
        const odd = st.level & 1 != 0;
        const width = p.layout.fonts.widthRead(whole.font.?, piece, whole.spacing, odd);
        var item = whole;
        item.x = x;
        item.width = width;
        item.text = piece;
        item.rtl = odd;
        try p.addText(marker.style, item);
        x +|= width;
    }
    return true;
}

/// A block's lines set down columns (row 17's part C2, since 1.29),
/// as `lines` paints lines across: each line's inline boxes - their
/// line-left side at the top of the column, at its bottom in
/// `sideways-lr` -, its text set down its column with the lines its
/// decorations draw beside it, its inline blocks; a `line-clamp`'s
/// last line, and a line `text-overflow` cuts, end with their mark at
/// the end of the column; a `::first-line`'s background, a summary's
/// triangle, a field's caret and what is marked in it (since 1.32).
pub fn columnLines(p: *Painter, block: *const Box, ls: *const box_mod.Lines, x: i32, y: i32, only: ?u32) Error!void {
    const cx = x +| block.border[left] +| block.padding[left];
    const cy = y +| block.border[top] +| block.padding[top];
    const was_block = p.line_block;
    p.line_block = .{ .box = block, .x = x, .y = y };
    defer p.line_block = was_block;
    const whole = only == null and p.coverage == null and !p.met_skipped and
        (block.marker == null or block.flags.marker_outside) and p.layered.get(block) == null;
    const owners = if (whole) null else try ownersOf(p.memory, ls);
    defer if (owners) |o| p.memory.free(u32, o);
    if (only == null) {
        if (block.line) |line_style| {
            if (hasBackground(line_style)) try p.firstLineColumn(block, line_style, ls, cx, cy);
        }
    }
    const want: u32 = only orelse no_owner;
    const up = ls.frame == .lr_up;
    const high = block.contentHeight();
    const shown = @min(ls.lines.len, @as(usize, block.clamp_lines));
    const overflow_mark = textOverflowOf(block);
    for (ls.lines[0..shown], 0..) |ln, line_index| {
        // In the piece of the columns it begins in (since 1.38).
        if (p.outsideSlice(cx +| ln.x, cy, ln.width)) continue;
        const frags = ls.fragments[ln.first..][0..ln.count];
        const line_style = if (line_index == 0 and frags.len > 0 and frags[0].first_line) block.line orelse block.style else block.style;
        const mark_column = line.orientationIn(block.style.text.writing_mode, line_style);
        var cut: ?Cut = null;
        if ((line_index + 1 == shown and block.clamp_lines != std.math.maxInt(u32)) or line_index + 1 == block.clamp_mark) {
            if (block.clamp_ellipsis) |mark| cut = try p.cutColumn(block, line_style, ls, frags, mark, false, ln.rtl, mark_column, up);
        } else if (overflow_mark) |mark| {
            cut = try p.cutColumn(block, line_style, ls, frags, mark, true, ln.rtl, mark_column, up);
        }
        const faded = only == null and line_index == 0 and frags.len > 0 and frags[0].first_line and block.line != null and
            try p.openFaded(block, block.line.?, cx, cy);
        // In the order its fragments stand from its line-left end
        // where some of it is read from right to left, as `lines`
        // paints one across (Blink paints a line in visual order).
        var order: [most_in_order]u16 = undefined;
        const in_order = columnOrder(frags, high, up, &order);
        for (0..frags.len) |k| {
            const at_k: usize = if (in_order) |o| o[k] else k;
            const g = frags[at_k];
            const index = ln.first + at_k;
            const own = if (owners) |o| o[g.item] else no_owner;
            if (own != want and p.coverage == null) continue;
            const item = ls.items[g.item];
            const b = item.box;
            // Along the line from its line-left end: what the mark
            // takes the place of is not shown, as across.
            const from = alongOf(g, high, up);
            var at = from;
            var length = g.height;
            var start = g.start;
            var end = g.end;
            if (cut) |c| if (g.kind != .out) {
                if (if (c.rtl) at +| length <= c.at else at >= c.at) continue;
                if (if (c.rtl) at < c.at else at +| length > c.at) {
                    const room = if (c.rtl) at +| length -| c.at else c.at -| at;
                    switch (g.kind) {
                        .atomic => continue,
                        .box => length = room,
                        .text => {
                            const kept = p.keptOf(ls, g, room, false, c.rtl) orelse continue;
                            start = kept.start;
                            end = kept.end;
                            length = kept.width;
                        },
                        .out => {},
                    }
                    if (c.rtl) at = from +| g.height -| length;
                }
            };
            const gy = cy +| (if (up) high -| at -| length else at);
            switch (g.kind) {
                .box => {
                    // Its line-left side at the column's top, at its
                    // bottom read up; the sides along it whole.
                    const first = g.left_edge and at == from;
                    const last = g.right_edge and at +| length == from +| g.height;
                    const sides = if (up) [4]bool{ last, true, first, true } else [4]bool{ first, true, last, true };
                    try p.decorate(b, fragmentStyle(b, g), cx +| g.x, gy, g.width, length, sides, wholeDownOf(ls, index, cx +| g.x, cy +| (if (up) high -| from -| g.height else from)));
                },
                .atomic => if (!isLayer(b) or p.coverage != null) try p.atomically(b, x +| b.x, y +| b.y),
                .out => {},
                .text => try p.columnText(ls, g, @intCast(index), cx, gy, length, ls.text[start..end]),
            }
        }
        if (faded) try p.add(.{ .kind = .ungroup, .box = block, .x = 0, .y = 0 });
        if (want != no_owner) continue;
        if (cut) |c| {
            if (block.flags.hidden or textHidden(line_style)) continue;
            try p.columnMark(c, block, line_style, mark_column, cx +| ln.baseline, cy +| (if (up) high -| c.x -| c.width else c.x), up);
        }
    }
}

/// A text fragment set down its column (`columnLines`): `text` of
/// it, `length` long from `y` down the column, with its shadows and
/// the lines its decorations draw beside it (`column_run`); a text
/// combined set across in it (`combinedText`).
pub fn columnText(p: *Painter, ls: *const box_mod.Lines, g: box_mod.Fragment, index: u32, cx: i32, y: i32, length: i32, text: []const u8) Error!void {
    const item = ls.items[g.item];
    const b = item.box;
    const st = item.style;
    if (b.flags.hidden or textHidden(st)) return;
    const face = item.face orelse return;
    const o = g.orientation() orelse return;
    var spacing = p.spacingIn(st);
    spacing.word += g.word_spacing;
    const sides = o.sides(&face.metrics);
    const strip = cx +| g.x;
    const right_over = ls.frame != .lr_up;
    const point = strip +| (if (right_over) sides[1] else sides[0]);
    const was = p.column_run;
    p.column_run = .{ .point = point, .y = y, .length = length, .over = sides[0], .under = sides[1], .right = right_over, .orientation = o, .text = text, .start = y, .whole = length };
    defer p.column_run = was;
    const deco_was = p.deco_at;
    p.deco_at = .{ .ls = ls, .index = index };
    defer p.deco_at = deco_was;
    // Its own frame, not the lines': a text combined is rare.
    if (line.combinedFragment(&item, g)) return @call(.never_inline, combinedText, .{ p, ls, g, index, strip, point, y, length, text });
    // Where it is the fragment's whole end, shaped with the text
    // beside it as the fragment was (`Fragment.around_before`), or
    // joined to it (`join_before`), as across (since 1.69).
    const start: usize = @intFromPtr(text.ptr) -| @intFromPtr(ls.text.ptr);
    var run = Item{
        .kind = .text,
        .box = b,
        .x = strip,
        .y = y,
        .width = g.width,
        .height = length,
        .colour = textColourOf(st),
        .font = face.font,
        .text = text,
        .baseline = point,
        .spacing = spacing,
        .lines = ls,
        .fragment = index,
        .rtl = g.rtl(),
        .column = g.column,
        .join_before = g.join_before and start == g.start,
        .join_after = g.join_after and start + text.len == g.end,
        .around_before = if (start == g.start) g.around_before else 0,
        .around_after = if (start + text.len == g.end) g.around_after else 0,
    };
    // A summary's marker: its triangle drawn, as across (since 1.32);
    // a counter's in a disclosure style too (since 1.71).
    if (b.parent != null and (b.parent.?.pseudo == .marker or counterSymbol(b, text)) and p.coverage == null and p.fx != null) {
        if (disclosureOf(text)) |towards| try p.columnDisclosure(&run, face, o, towards, (o == .sideways_left) != run.rtl, symbolMarker(b.parent.?));
        // A marker's disc, circle or square as across, set as Blink
        // sets it down a column (since 1.71).
        if (b.parent.?.pseudo == .marker) {
            if (bulletOf(b.parent.?.style, text)) |bullet| {
                const bytes = std.unicode.utf8ByteSequenceLength(text[0]) catch 1;
                const back = (o == .sideways_left) != run.rtl;
                try p.columnBullet(b, bullet, face, o, point, right_over, y, y +| length, back, run.colour);
                run.text = text[bytes..];
                run.around_before = 0;
                run.join_before = false;
            }
        }
    }
    if (p.coverage == null) try p.textShadows(b, st, run, !g.tab, face, strip, point, length, g.first_line);
    // A field's selection and caret along it (since 1.32).
    const caret = if (p.caret) |c| (if (b.node == c.node and p.coverage == null and (b.pseudo == .value or b.pseudo == .placeholder)) c else null) else null;
    if (caret) |c| try p.fieldMarks(b, ls, g, run, c, false);
    // Its underlines and overlines under its glyphs, its lines
    // through over them (since 1.73).
    p.coverage_lines = p.coverage != null;
    defer p.coverage_lines = false;
    p.deco_pass = .under;
    try p.decorations(b, face, strip, point, length, g.first_line);
    p.deco_pass = .all;
    p.coverage_lines = false;
    if (!g.tab and text.len > 0) try p.addText(st, run);
    if (!g.tab) try p.emphasisMarks(b, st, face, text, spacing, g.rtl(), 0, 0, 0, false, index);
    if (caret) |c| try p.fieldMarks(b, ls, g, run, c, true);
    p.coverage_lines = p.coverage != null;
    p.deco_pass = .through;
    defer p.deco_pass = .all;
    try p.decorations(b, face, strip, point, length, g.first_line);
}

/// A text combined (`line.combinedFragment`, since 1.34) down its
/// column, `length` long from `y`: set across as one upright unit,
/// its middle on the column's middle line `point`, its font's line
/// centred along it, as Blink sets it. Wider than an em, it is set in
/// the font's forms half, a third or a quarter as wide, the first
/// that fits where the font has them (`flow.Layout.Variant`), else
/// squeezed across to an em on a layer, as a transform is drawn - as
/// wide as it is where effects are not drawn. Its letter and word
/// spacing are none; its shadows are squeezed with it, its
/// decorations and its emphasis mark drawn down the column, as one
/// glyph's are.
pub fn combinedText(p: *Painter, ls: *const box_mod.Lines, g: box_mod.Fragment, index: u32, strip: i32, point: i32, y: i32, length: i32, text: []const u8) Error!void {
    const item = ls.items[g.item];
    const b = item.box;
    const st = item.style;
    const face = item.face.?;
    const fonts = p.layout.fonts;
    const rtl = g.rtl();
    const em = face.size;
    var drawn = face;
    var w = fonts.widthRead(face.font, text, .{}, rtl);
    if (w > em) {
        for ([_]flow.Layout.Variant{ .half_width, .third_width, .quarter_width }) |v| {
            const narrow = try p.layout.variant(st.font, v);
            const narrow_w = fonts.widthRead(narrow.font, text, .{}, rtl);
            if (narrow_w <= em) {
                drawn = narrow;
                w = narrow_w;
                break;
            }
        }
    }
    const m = drawn.metrics;
    const baseline = y + seam.roundPixels(@divTrunc(length + m.ascent - m.descent, 2));
    const run = Item{
        .kind = .text,
        .box = b,
        .x = point - @divTrunc(w, 2),
        .y = baseline - m.ascent,
        .width = w,
        .height = m.ascent + m.descent,
        .colour = textColourOf(st),
        .font = drawn.font,
        .text = text,
        .baseline = baseline,
        .lines = ls,
        .fragment = index,
        .rtl = rtl,
    };
    // Squeezed about the column's middle line.
    const squeezed = w > em and p.coverage == null and p.fx != null;
    if (squeezed) {
        const store = p.fx.?;
        const gx = fx_mod.pixels(run.x) * seam.unit;
        const gy = fx_mod.pixels(run.y) * seam.unit;
        const ox = toPx(point - gx);
        const scale = @as(f32, @floatFromInt(em)) / @as(f32, @floatFromInt(w));
        const matrix = vector.Matrix.translate(ox, 0).then(vector.Matrix.scale(scale, 1)).then(vector.Matrix.translate(-ox, 0));
        const at = try store.add(p.memory, .{ .group = .{ .matrix = matrix } });
        try p.add(.{ .kind = .group, .box = b, .x = gx, .y = gy, .width = run.x + w - gx, .height = run.y + run.height - gy, .effect = at });
    }
    if (p.coverage == null) try p.textShadows(b, st, run, true, drawn, strip, point, length, g.first_line);
    if (text.len > 0) try p.addText(st, run);
    if (squeezed) try p.add(.{ .kind = .ungroup, .box = b, .x = 0, .y = 0 });
    try p.emphasisMarks(b, st, face, text, .{}, rtl, 0, 0, 0, true, null);
    p.coverage_lines = p.coverage != null;
    defer p.coverage_lines = false;
    try p.decorations(b, face, strip, point, length, g.first_line);
}

/// A summary's marker set down a column (`columnText`, since 1.32):
/// its triangle drawn in place of the font's character in the
/// middle of the room that takes, `run` left the rest of its text.
/// A marker's disc, circle or square as Blink paints it
/// (`ListMarker::RelativeSymbolMarkerRect`, `PaintSymbol`, since
/// 1.71): a square (⌊2/3 ascent⌋ + 1) / 2 pixels wide, 1 pixel in
/// from the marker's start - its left, its right from right to left
/// -, 3 (ascent - ⌊2/3 ascent⌋) / 2 pixels below the top of its font
/// (ascent in whole pixels); the disc filled, the circle stroked 1
/// pixel wide, the square filled. `from`, `to` - the marker's text
/// across - and `baseline` in 64ths.
pub fn bulletShape(p: *Painter, box: *const Box, bullet: Bullet, face: *const box_mod.Face, from: i32, to: i32, baseline: i32, rtl: bool, colour: u32) Error!void {
    const px: f32 = @floatFromInt(seam.unit);
    const ascent = @divTrunc(face.metrics.ascent, seam.unit);
    const two_thirds = @divTrunc(ascent * 2, 3);
    const side: f32 = @floatFromInt(@divTrunc(two_thirds + 1, 2));
    if (side <= 0) return;
    const above = @as(f32, @floatFromInt(baseline -| face.metrics.ascent)) / px + @as(f32, @floatFromInt(@divTrunc(3 * (ascent - two_thirds), 2)));
    const x = if (rtl) @as(f32, @floatFromInt(to)) / px - 1 - side else @as(f32, @floatFromInt(from)) / px + 1;
    return p.bulletAt(box, bullet, x, above, side, colour);
}

/// A marker's disc, circle or square down a column (since 1.71), as
/// Blink turns its square (`RelativeSymbolMarkerRect`'s transposed
/// one): a pixel from the start of the room `from` to `to` along it,
/// as far from the over side of the font's box about the baseline at
/// `point` as across it from the top of the line - the over side on
/// the right but in `sideways-lr` (`over_right`).
pub fn columnBullet(p: *Painter, box: *const Box, bullet: Bullet, face: *const box_mod.Face, o: seam.Orientation, point: i32, over_right: bool, from: i32, to: i32, back: bool, colour: u32) Error!void {
    const px: f32 = @floatFromInt(seam.unit);
    const ascent = @divTrunc(face.metrics.ascent, seam.unit);
    const two_thirds = @divTrunc(ascent * 2, 3);
    const side: f32 = @floatFromInt(@divTrunc(two_thirds + 1, 2));
    if (side <= 0) return;
    const in: f32 = @floatFromInt(@divTrunc(3 * (ascent - two_thirds), 2));
    const over: f32 = @as(f32, @floatFromInt(o.sides(&face.metrics)[0])) / px;
    const base: f32 = @as(f32, @floatFromInt(point)) / px;
    const x = if (over_right) base + over - in - side else base - over + in;
    const y = if (back) @as(f32, @floatFromInt(to)) / px - 1 - side else @as(f32, @floatFromInt(from)) / px + 1;
    return p.bulletAt(box, bullet, x, y, side, colour);
}

/// A bullet's shape, `side` pixels square at `x`, `above` in pixels.
pub fn bulletAt(p: *Painter, box: *const Box, bullet: Bullet, x: f32, above: f32, side: f32, colour: u32) Error!void {
    switch (bullet) {
        .disc => try p.mediaRound(box, x, above, side, side, side / 2, colour),
        .square => try p.mediaRound(box, x, above, side, side, 0, colour),
        .circle => {
            // Stroked along its edge: half a pixel out, half in.
            const store = p.fx orelse return;
            if (colour >> 24 == 0) return;
            const l: i32 = @intFromFloat(@floor(x - 0.5));
            const t: i32 = @intFromFloat(@floor(above - 0.5));
            const r: i32 = @intFromFloat(@ceil(x + side + 0.5));
            const b: i32 = @intFromFloat(@ceil(above + side + 0.5));
            const ox = x - @as(f32, @floatFromInt(l));
            const oy = above - @as(f32, @floatFromInt(t));
            const out = (side + 1) / 2;
            const in = @max(side - 1, 0) / 2;
            const outer = fx_mod.Round{ .x = ox - 0.5, .y = oy - 0.5, .width = side + 1, .height = side + 1, .radii = .{ .{ out, out }, .{ out, out }, .{ out, out }, .{ out, out } } };
            const inner = fx_mod.Round{ .x = ox + 0.5, .y = oy + 0.5, .width = @max(side - 1, 0), .height = @max(side - 1, 0), .radii = .{ .{ in, in }, .{ in, in }, .{ in, in }, .{ in, in } } };
            const index = try store.add(p.memory, .{ .round = .{ .outer = outer, .inner = inner, .colours = .{ colour, colour, colour, colour } } });
            try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index });
        },
    }
}

/// A disclosure triangle down a column, at the start of `run` - its
/// end where it reads `back`, up or from right to left -: a marker's
/// Blink sets as a symbol (`symbol`, `line.symbolOf`) as long as its
/// square, at its start (since 1.71); a counter's in generated
/// content centred on its character's advance.
pub fn columnDisclosure(p: *Painter, run: *Item, face: *const box_mod.Face, o: seam.Orientation, towards: Pointing, back: bool, symbol: bool) Error!void {
    const side = disclosureSide(face);
    const advance = if (symbol) side else p.layout.fonts.lengthIn(face.font, run.text[0..3], .{}, o, run.rtl);
    const gx = run.x + @divTrunc(run.width - side, 2);
    const gy = (if (back) run.y + run.height - advance else run.y) + @divTrunc(advance - side, 2);
    try p.addWidget(run.box, gx, gy, side, side, disclosureWidget(towards, run.colour));
    run.text = run.text[3..];
    run.around_before = 0;
    run.join_before = false;
    if (!back) run.y += advance;
    run.height -= advance;
}

/// A block's first formatted line's own box (`::first-line`) down a
/// column (`firstLineBox`, since 1.32): its background behind the
/// line's content, as wide as its font's line about the baseline.
pub fn firstLineColumn(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, cx: i32, cy: i32) Error!void {
    if (ls.lines.len == 0) return;
    const ln = ls.lines[0];
    const frags = ls.fragments[ln.first..][0..ln.count];
    if (frags.len == 0 or !frags[0].first_line) return;
    const high = block.contentHeight();
    const up = ls.frame == .lr_up;
    var from: i32 = std.math.maxInt(i32);
    var to: i32 = std.math.minInt(i32);
    for (frags) |g| {
        const at = alongOf(g, high, up);
        from = @min(from, at);
        to = @max(to, at + g.height);
    }
    const face = try p.layout.face(st.font);
    const sides = line.orientationIn(block.style.text.writing_mode, st).sides(&face.metrics);
    const point = cx + ln.baseline;
    const area = Area{ .x = point - (if (up) sides[0] else sides[1]), .y = cy + (if (up) high - to else from), .width = sides[0] + sides[1], .height = to - from };
    try p.background(block, st, area, all_sides, area, null);
}

/// A text's emphasis marks (`emphasis.zig`, since 1.33): `text` in
/// `face`, set from `x` across, `width` wide, on the baseline at
/// `baseline` - or down its column as `column_run` has it -, read
/// from right to left where `rtl`. A mark centred on each cluster
/// that gets one, in the band on the side `text-emphasis-position`
/// names - centred on its glyphs, the letter spacing after them
/// left out -; standing upright in a column, beside a sideways text
/// turned with it as Blink draws them (since 1.39). Beside a ruby's
/// base, past its annotations on that side (`index` the text's
/// fragment of its block's lines, `ruby.reach`, since 1.39). A text
/// combined (`whole`, since 1.34) gets one, on its middle, as one
/// glyph does.
pub fn emphasisMarks(p: *Painter, b: *const Box, st: *const css.Style, face: *const box_mod.Face, text: []const u8, spacing: seam.Spacing, rtl: bool, x: i32, baseline: i32, width: i32, whole: bool, index: ?u32) Error!void {
    const mark = emphasis.markOf(p.layout.unicode_base, st) orelse return;
    const colour = colourOf(st, st.text.text_emphasis_colour);
    if (colour >> 24 == 0 and p.coverage == null) return;
    const lb = p.line_block orelse return;
    const block = lb.box;
    const fonts = p.layout.fonts;
    const mf = try p.layout.variant(st.font, .mark);
    const over = emphasis.overSide(st, block.style.text.writing_mode, b.node);
    const run = p.column_run;
    const turned: ?seam.Orientation = if (run) |r| (if (r.orientation.central()) .upright else r.orientation) else null;
    const ms = if (turned) |o| o.sides(&mf.metrics) else [2]i32{ mf.metrics.ascent, mf.metrics.descent };
    // Blink's: past the em boxes of the text's fonts by the em box
    // of the mark's, out to a whole pixel (`TextPainter::SetEmphasisMark`).
    const em = line.emSides(fonts, face, text, if (run) |r| r.orientation else null);
    const mark_em = line.markEm(fonts, mf, mark, if (turned) |o| o.central() else false);
    const long = fonts.lengthIn(mf.font, mark, .{}, turned, false);
    const toward_right = if (run) |r| over == r.right else false;
    const beyond = if (index) |i| (if (block.lines) |ls| ruby.reach(ls, i, over, toward_right) else null) else null;
    var item = Item{ .kind = .text, .box = b, .x = 0, .y = 0, .colour = colour, .font = mf.font, .text = mark };
    // The line the marks stand on: across, a baseline; down a
    // column, the middle line of their strip - a sideways one's
    // turned baseline.
    if (run) |r| {
        const s: i32 = if (r.right) 1 else -1;
        var reach_over = em[0];
        var reach_under = em[1];
        if (beyond) |e| {
            const d = s * (lb.x + block.border[left] + block.padding[left] + e - r.point);
            if (over) reach_over = @max(reach_over, d) else reach_under = @max(reach_under, -d);
        }
        item.baseline = if (over) r.point + s * line.wholeUp(reach_over + mark_em[1]) else r.point - s * line.wholeUp(reach_under + mark_em[0]);
        item.x = item.baseline - (if (r.right) ms[1] else ms[0]);
        item.width = ms[0] + ms[1];
        item.height = long;
        item.column = @intFromEnum(turned.?);
    } else {
        var over_edge = baseline - em[0];
        var under_edge = baseline + em[1];
        if (beyond) |e| {
            const at = lb.y + block.border[top] + block.padding[top] + e;
            if (over) over_edge = @min(over_edge, at) else under_edge = @max(under_edge, at);
        }
        item.baseline = if (over) baseline - line.wholeUp(baseline - over_edge + mark_em[1]) else baseline + line.wholeUp(under_edge - baseline + mark_em[0]);
        item.y = item.baseline - ms[0];
        item.width = long;
        item.height = ms[0] + ms[1];
    }
    const up = if (run) |r| (r.orientation == .sideways_left) != rtl else false;
    var at: usize = 0;
    var from: i32 = 0;
    while (at < text.len) {
        const next = p.layout.unicode_base.ClusterEnd(text.ptr, text.len, at);
        const to = if (whole) 0 else fonts.lengthIn(face.font, text[0..next], spacing, if (run) |r| r.orientation else null, rtl);
        defer {
            from = to;
            at = next;
        }
        if (!emphasis.marked(p.layout.unicode_base, text[at..next])) continue;
        if (whole) {
            const r = run orelse return;
            item.y = r.y + @divTrunc(r.length - long, 2);
            return p.add(item);
        }
        // On the cluster's glyphs, not the letter spacing after them.
        const mid = @divTrunc(from + to - spacing.letter, 2);
        if (run) |r| {
            item.y = (if (up) r.y + r.length - mid else r.y + mid) - @divTrunc(long, 2);
        } else {
            item.x = (if (rtl) x + width - mid else x + mid) - @divTrunc(long, 2);
        }
        try p.add(item);
    }
}

/// Where a line set down a column is cut for `mark` (`cutLine`):
/// its fragments seen along it from its line-left end, the mark set
/// as `column` says.
pub fn cutColumn(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, frags: []const box_mod.Fragment, mark: []const u8, overflows: bool, rtl: bool, column: seam.Orientation, up: bool) Error!?Cut {
    const high = block.contentHeight();
    const seen = p.memory.alloc(box_mod.Fragment, frags.len) orelse return error.OutOfMemory;
    defer p.memory.free(box_mod.Fragment, seen);
    for (frags, seen) |g, *a| {
        a.* = g;
        a.x = alongOf(g, high, up);
        a.width = g.height;
    }
    return p.cutLine(block, st, ls, seen, null, mark, overflows, rtl, column, 0);
}

/// The mark a line set down a column is cut for (`cutColumn`), from
/// `y` down it - from its line-left end, up from its bottom in
/// `sideways-lr` -, on the line's baseline at `point`: in the block's
/// font and colour, one run.
pub fn columnMark(p: *Painter, c: Cut, block: *const Box, st: *const css.Style, o: seam.Orientation, point: i32, y: i32, up: bool) Error!void {
    const sides = o.sides(&c.face.metrics);
    try p.addText(st, .{
        .kind = .text,
        .box = block,
        .x = point - (if (up) sides[0] else sides[1]),
        .y = y,
        .width = sides[0] + sides[1],
        .height = c.width,
        .colour = textColourOf(st),
        .font = c.face.font,
        .text = c.text,
        .baseline = point,
        .spacing = spacingOf(p.layout, st),
        .rtl = c.rtl,
        .column = @intFromEnum(o),
    });
}

/// How thick the lines of a text decoration are, in 64ths of a pixel,
/// as Blink has them (1.72): `auto` a tenth of the font size, a
/// pixel at least, unrounded; `from-font` the font's underline
/// thickness, unrounded; a length - a percentage of the font size -
/// rounded to whole pixels, a pixel at least. Drawn as many whole
/// pixels as it covers, one at least.
pub fn decorationThickness(p: *Painter, deco: *const css.Style, m: seam.Metrics, em: i32) i32 {
    const given = deco.box.text_decoration_thickness;
    const auto_thickness = @max(seam.unit, @divTrunc(em, 10));
    return switch (given.kind) {
        .auto => auto_thickness,
        .from_font => if (m.underline_thickness > 0) @max(seam.unit, m.underline_thickness) else auto_thickness,
        .length => @max(seam.unit, seam.roundPixels(p.layout.length(given.value, em))),
    };
}

/// How far below the baseline an underline `thickness` thick begins,
/// in whole pixels, as Blink puts it (1.72): `text-underline-offset`
/// `auto` half its thickness rounded up, a pixel at least; one given
/// that far, rounded; with `text-underline-position: from-font`
/// from the font's underline position.
pub fn underlineBelow(p: *Painter, deco: *const css.Style, m: seam.Metrics, em: i32, thickness: i32) i32 {
    const offset = deco.text.text_underline_offset;
    const from_font = deco.text.text_underline_position.from_font;
    const gap = @max(seam.unit, @divFloor(@divTrunc(thickness, 2) + seam.unit - 1, seam.unit) * seam.unit);
    const base: i32 = if (from_font) m.underline_offset else if (offset.auto) gap else 0;
    const by: i32 = if (offset.auto) 0 else p.layout.length(offset.value, em);
    return seam.roundPixels(base + by);
}

/// The lines `lines_` names beside a text set down a column, in
/// `colour` (CSS Text Decoration 3's 2.2 and 2.6): an underline as
/// `text-underline-position` puts it - beside a mixed or upright
/// text at its right in Japanese and Korean, at its left in the
/// other languages, unless it says
/// `left` or `right`; a sideways one's as across, by the font -, an
/// overline at the over
/// side of the font's line, a line through its middle - a sideways
/// one's by the font -, as Blink draws them.
/// As thick as across (`decorationThickness`, 1.72); a sideways
/// text's underline `below` its baseline as across
/// (`underlineBelow`).
///
/// Beside a mixed or upright text as Blink's
/// `ComputeUnderlineOffsetForUnder` puts them about the central
/// baseline (since 1.73), its font `em` large: an underline on the
/// under side a pixel past its em box's edge, its
/// `text-underline-offset` further, growing away from the text; an
/// overline growing over from the top of the font's line. Where the
/// underline goes to the over side (`right`, or Japanese and Korean)
/// the two change places, as Blink flips them: the underline a pixel
/// past the em box's over edge, its offset further, the overline on
/// the under side with no offset.
pub fn columnDecorationLines(p: *Painter, b: *const Box, deco: *const css.Style, lines_: css.DecorationLine, colour: u32, face: *const box_mod.Face, run: ColumnRun, thickness: i32, below: i32, em: i32) Error!void {
    const m = face.metrics;
    const t = @max(seam.unit, @divFloor(thickness, seam.unit) * seam.unit);
    const pos = deco.text.text_underline_position;
    if (run.orientation.central()) {
        const flip = if (underlineRight(b)) !pos.left else pos.right;
        const offset = deco.text.text_underline_offset;
        const by: i32 = if (offset.auto) 0 else seam.roundPixels(p.layout.length(offset.value, em));
        const half = @divTrunc(em, 2);
        // The line on the under side, `off` past the em box.
        const under_from = struct {
            fn of(e: i32, off: i32, thick: i32) i32 {
                return -(@divFloor(e + off, seam.unit) * seam.unit + seam.unit) - thick;
            }
        }.of;
        if (lines_.underline) {
            const from = if (flip) -@divFloor(-(half + by), seam.unit) * seam.unit + seam.unit else under_from(half, by, t);
            try p.columnSkipping(b, deco, face, run, from, t, thickness, colour, if (flip) .over else .under);
        }
        if (lines_.overline) {
            const from = if (flip) under_from(half, 0, t) else run.over;
            try p.columnSkipping(b, deco, face, run, from, t, thickness, colour, if (flip) .under else .over);
        }
    } else {
        if (lines_.underline) {
            const from = if (pos.under) -run.under else -(below + t);
            try p.columnSkipping(b, deco, face, run, from, t, thickness, colour, .under);
        }
        if (lines_.overline) try p.columnSkipping(b, deco, face, run, run.over - t, t, thickness, colour, .over);
    }
    if (lines_.line_through) {
        const from = if (run.orientation.central()) -@divTrunc(t, 2 * seam.unit) * seam.unit else seam.roundPixels(m.strikeout_offset);
        try p.columnLine(b, deco, run, from, t, thickness, colour, .through, run.y, run.length);
    }
}

/// A block's lines: each line's inline boxes, text and inline
/// blocks, in order - in the order they stand where a line holds
/// text read from right to left (`visualOrder`) -, but what is inside
/// an inline box painted as a layer of its own; with `only`, the
/// `open` item of such a box, what is inside it alone (`ownersOf`).
pub fn lines(p: *Painter, block: *const Box, x: i32, y: i32, only: ?u32) Error!void {
    const ls = block.lines orelse return;
    // An operator drawn as glyphs of its own: they stand for its
    // text (since 1.53).
    if (block.marks.len > 0 or block.node == null) {
        if (math_paint.hidesText(block)) return;
    }
    // Apart: its own order of a line's fragments inlined here would
    // grow this frame near 4 KB.
    if (ls.frame.vertical()) return @call(.never_inline, columnLines, .{ p, block, ls, x, y, only });
    const cx = x +| block.border[left] +| block.padding[left];
    const cy = y +| block.border[top] +| block.padding[top];
    const was_block = p.line_block;
    p.line_block = .{ .box = block, .x = x, .y = y };
    defer p.line_block = was_block;
    // Lines with no layer in them, as the walk for layers of the
    // stacking context they are painted in found them - an inside
    // marker is no box of theirs it walks -, are painted whole.
    const whole = only == null and p.coverage == null and !p.met_skipped and
        (block.marker == null or block.flags.marker_outside) and p.layered.get(block) == null;
    const owners = if (whole) null else try ownersOf(p.memory, ls);
    defer if (owners) |o| p.memory.free(u32, o);
    if (only == null) {
        if (block.line) |line_style| {
            if (hasBackground(line_style)) try p.firstLineBox(block, line_style, ls, cx, cy);
        }
    }
    const want: u32 = only orelse no_owner;
    // A `line-clamp` shows its first lines only, an ellipsis ending
    // the last; `text-overflow` one where a line reaches past the
    // block's end edge.
    const shown = @min(ls.lines.len, @as(usize, block.clamp_lines));
    const overflow_mark = textOverflowOf(block);
    for (ls.lines[0..shown], 0..) |ln, line_index| {
        // Saturating, as the layout's sizes are.
        const ly = cy +| ln.top;
        // In the piece of the columns it begins in.
        if (p.outsideSlice(cx, ly, 0)) continue;
        const frags = ls.fragments[ln.first..][0..ln.count];
        var cut: ?Cut = null;
        // The mark in the line's style: `::first-line`'s on the first.
        const line_style = if (line_index == 0 and frags.len > 0 and frags[0].first_line) block.line orelse block.style else block.style;
        if ((line_index + 1 == shown and block.clamp_lines != std.math.maxInt(u32)) or line_index + 1 == block.clamp_mark) {
            if (block.clamp_ellipsis) |mark| cut = try p.cutLine(block, line_style, ls, frags, breakEnding(ls, line_index), mark, false, ln.rtl, null, ln.end_inset);
        } else if (overflow_mark) |mark| {
            cut = try p.cutLine(block, line_style, ls, frags, null, mark, true, ln.rtl, null, ln.end_inset);
        }
        // `::first-line`'s opacity: the line laid down as one.
        const faded = only == null and line_index == 0 and frags.len > 0 and frags[0].first_line and block.line != null and
            try p.openFaded(block, block.line.?, cx, ly);
        // A line with text read from right to left painted in the
        // order its fragments stand, as Blink paints a line in its
        // visual order: where two meet, what is painted later lies
        // over the other as it does in a line of the same text not
        // reordered.
        var order: [most_in_order]u16 = undefined;
        const in_order = visualOrder(frags, &order);
        // The mark where the line is cut goes with it in that order,
        // before what stands right of it; else after the line.
        var marked = false;
        for (0..frags.len) |k| {
            const at: usize = if (in_order) |o| o[k] else k;
            const f = frags[at];
            const index = ln.first + at;
            if (in_order != null and !marked and !faded and want == no_owner) {
                if (cut) |c| {
                    if (c.x < f.x) {
                        marked = true;
                        try p.lineMark(c, block, line_style, cx, ly +| ln.baseline);
                    }
                }
            }
            // The box of a fragment a few on asked of memory now, so
            // that it is at hand when its turn comes: what a line
            // does for one is more than the processor looks ahead.
            if (index + ahead < ls.fragments.len) fetchAhead(ls.items[ls.fragments[index + ahead].item].box);
            const own = if (owners) |o| o[f.item] else no_owner;
            // As coverage, what is in an inline box painted as a
            // layer of its own too: its glyphs are the block's.
            if (own != want and p.coverage == null) continue;
            const item = ls.items[f.item];
            const b = item.box;
            // What the ellipsis takes the place of is not shown: on
            // the line's end side of where it cuts, its right where
            // the line reads from left to right, its left where from
            // right to left.
            var fx = f.x;
            var width = f.width;
            var start = f.start;
            var end = f.end;
            if (cut) |c| {
                if (f.kind != .out) {
                    const gone = if (c.rtl) f.x + f.width <= c.at else f.x >= c.at;
                    if (gone) continue;
                    const across = if (c.rtl) f.x < c.at else f.x + f.width > c.at;
                    if (across) {
                        const room = if (c.rtl) f.x + f.width - c.at else c.at - f.x;
                        switch (f.kind) {
                            .atomic => continue,
                            .box => width = room,
                            .text => {
                                const kept = p.keptOf(ls, f, room, false, c.rtl) orelse continue;
                                start = kept.start;
                                end = kept.end;
                                width = kept.width;
                            },
                            .out => {},
                        }
                        if (c.rtl) fx = f.x + f.width - width;
                    }
                }
            }
            switch (f.kind) {
                .box => try p.decorate(b, fragmentStyle(b, f), cx +| fx, ly +| f.y, width, f.height, .{ true, f.right_edge and fx +| width == f.x +| f.width, true, f.left_edge and fx == f.x }, wholeOf(ls, index, cx +| f.x, ly +| f.y)),
                .atomic => if (!isLayer(b) or p.coverage != null) try p.atomically(b, x +| b.x, y +| b.y),
                .out => {},
                .text => {
                    const st = item.style;
                    if (b.flags.hidden or textHidden(st)) continue;
                    const face = item.face.?;
                    const colour = textColourOf(st);
                    // Its decorations' insets from the run it is in.
                    const deco_was = p.deco_at;
                    p.deco_at = .{ .ls = ls, .index = @intCast(index), .cx = cx };
                    defer p.deco_at = deco_was;
                    var spacing = p.spacingIn(st);
                    spacing.word += f.word_spacing;
                    const text = Item{
                        .kind = .text,
                        .box = b,
                        .x = cx +| fx,
                        .y = ly +| f.y -| face.metrics.ascent,
                        .width = width,
                        .height = face.metrics.ascent + face.metrics.descent,
                        .colour = colour,
                        .font = face.font,
                        .text = ls.text[start..end],
                        .baseline = ly +| f.y,
                        .spacing = spacing,
                        .lines = ls,
                        .fragment = @intCast(index),
                        .rtl = f.rtl(),
                        .join_before = f.join_before and start == f.start,
                        .join_after = f.join_after and end == f.end,
                        .around_before = if (start == f.start) f.around_before else 0,
                        .around_after = if (end == f.end) f.around_after else 0,
                    };
                    // A summary's marker: its triangle drawn, as Blink
                    // draws it, the font's character or none; a
                    // counter's in a disclosure style too, as Blink
                    // paints a counter that is a symbol (since 1.71).
                    var drawn = text;
                    if (b.parent != null and (b.parent.?.pseudo == .marker or counterSymbol(b, text.text)) and p.coverage == null and p.fx != null) {
                        // Its square as Blink sizes it: 0.66 of the
                        // font's size, its bottom on the baseline, at
                        // the marker's start (since 1.71).
                        if (disclosureOf(text.text)) |towards| {
                            const advance = p.layout.fonts.width(face.font, text.text[0..3], .{});
                            const side = disclosureSide(face);
                            const gx = if (f.rtl()) cx +| fx +| width -| side else cx +| fx;
                            try p.addWidget(b, gx, ly +| f.y -| side, side, side, disclosureWidget(towards, colour));
                            drawn.text = text.text[3..];
                            drawn.around_before = 0;
                            // A marker's square as wide as all of it
                            // (`line.symbolWidth`): the rest of no
                            // width (since 1.71).
                            const used = if (symbolMarker(b.parent.?)) @min(advance, width) else advance;
                            if (!f.rtl()) drawn.x += used;
                            drawn.width = @max(drawn.width - used, 0);
                        }
                    }
                    // A marker's disc, circle or square, as Blink
                    // paints it (since 1.71).
                    if (b.parent != null and b.parent.?.pseudo == .marker and p.coverage == null and p.fx != null) {
                        if (bulletOf(b.parent.?.style, text.text)) |bullet| {
                            const length = std.unicode.utf8ByteSequenceLength(text.text[0]) catch 1;
                            const advance = p.layout.fonts.width(face.font, text.text[0..length], .{});
                            try p.bulletShape(b, bullet, face, cx +| fx, cx +| fx +| width, ly +| f.y, f.rtl(), colour);
                            drawn.text = text.text[length..];
                            drawn.around_before = 0;
                            const used = @min(advance, width);
                            if (!f.rtl()) drawn.x += used;
                            drawn.width = @max(drawn.width - used, 0);
                        }
                    }
                    // As coverage the glyphs and their lines, no shadow.
                    if (p.coverage == null) try p.textShadows(b, st, drawn, !f.tab, face, cx +| fx, ly +| f.y, width, f.first_line);
                    const caret = if (p.caret) |c| (if (b.node == c.node and p.coverage == null and (b.pseudo == .value or b.pseudo == .placeholder)) c else null) else null;
                    if (caret) |c| try p.fieldMarks(b, ls, f, text, c, false);
                    // Its underlines and overlines under its glyphs,
                    // its lines through over them (since 1.73).
                    p.coverage_lines = p.coverage != null;
                    defer p.coverage_lines = false;
                    p.deco_pass = .under;
                    try p.decorations(b, face, cx +| fx, ly +| f.y, width, f.first_line);
                    p.deco_pass = .all;
                    p.coverage_lines = false;
                    // A tab is room, with the text's lines across it.
                    if (!f.tab and drawn.text.len > 0) try p.addText(st, drawn);
                    if (!f.tab) try p.emphasisMarks(b, st, face, text.text, spacing, f.rtl(), cx +| fx, ly +| f.y, width, false, @intCast(index));
                    if (caret) |c| try p.fieldMarks(b, ls, f, text, c, true);
                    p.coverage_lines = p.coverage != null;
                    p.deco_pass = .through;
                    defer p.deco_pass = .all;
                    try p.decorations(b, face, cx +| fx, ly +| f.y, width, f.first_line);
                },
            }
        }
        if (faded) try p.add(.{ .kind = .ungroup, .box = block, .x = 0, .y = 0 });
        if (want != no_owner or marked) continue;
        if (cut) |c| try p.lineMark(c, block, line_style, cx, ly +| ln.baseline);
    }
}

/// The mark a line is cut for (`cutLine`), in the block's font and
/// colour on the line's baseline, the line's content box's left at
/// `cx`.
pub fn lineMark(p: *Painter, c: Cut, block: *const Box, line_style: *const css.Style, cx: i32, baseline: i32) Error!void {
    if (block.flags.hidden or textHidden(line_style)) return;
    try p.addMark(c, block, line_style, cx +| c.x, baseline);
}

/// Where a line is cut for `mark` - `block-ellipsis` or
/// `text-overflow`'s - at the block's end edge: where what is shown
/// of it ends and the mark goes. For `text-overflow` (`overflows`),
/// only a line that reaches past the edge is; a clamp's last line
/// has the mark after its content where that leaves room for it.
/// Characters and atomic boxes go whole, as many as the mark needs
/// (CSS Overflow 3's 3.1). The end is the line's: its left where it
/// reads from right to left (`rtl`), as Blink's `NGLineTruncator`
/// takes it - each paragraph's own under `unicode-bidi: plaintext`.
///
/// Down columns (`column`, since 1.29) `frags` are the line's along
/// it - `x` and `width` where each runs from the line-left end -, the
/// mark set as `column` says, and the edge the block's content box's
/// end down the column.
///
/// A clamp's mark that fits goes where what it is put after ends, as
/// Blink's `NGLineTruncator` places it next to that child (since
/// 1.56): the `<br>` the line ends with (`ending`) - past the inline
/// boxes ended before it, with their end margins -, else the text or
/// atomic box reaching furthest, an inline box's end padding,
/// border and margin after that under the mark.
pub fn cutLine(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, frags: []const box_mod.Fragment, ending: ?*const Box, mark: []const u8, overflows: bool, rtl: bool, column: ?seam.Orientation, inset: i32) Error!?Cut {
    return cutIn(p.layout, block, st, ls, frags, ending, mark, overflows, rtl, column, inset);
}

/// `cutLine` measured in `layout`'s fonts, for `endMark` as well
/// (since 1.56): with the fragment the mark is put after - the one
/// shown furthest towards the line's end -, or whether it follows
/// the `<br>` the line ends with.
pub fn cutIn(layout: *flow.Layout, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, frags: []const box_mod.Fragment, ending: ?*const Box, mark: []const u8, overflows: bool, rtl: bool, column: ?seam.Orientation, inset: i32) Error!?Cut {
    const face = try layout.face(st.font);
    const spacing = spacingOf(layout, st);
    const mark_width = layout.fonts.lengthIn(face.font, mark, spacing, column, false);
    // Short of the floats beside the line at its end, as Blink's
    // `NGLineTruncator` cuts a line at its available width (`inset`,
    // `Line.end_inset`, since 1.76).
    const edge = (if (column != null) block.contentHeight() else block.contentWidth()) -| (if (rtl) 0 else inset);
    const far = std.math.maxInt(i32) / 4;
    // Its lines moved right by as far as they reach left past its
    // scrollport, for it to be scrolled back to (`Scroll.lead`,
    // since 1.49): measured from where they were. A vertical one's
    // lines running up moved down so (`Scroll.lead_down`, since 1.77).
    const shift: i32 = if (block.scroll) |s| (if (column == null) s.lead else s.lead_down) else 0;
    const cut = Cut{ .at = 0, .x = 0, .text = mark, .face = face, .width = mark_width, .rtl = rtl, .shift = shift };
    // Each fragment measured from the line's start side's edge - the
    // left, or the right where the line reads from right to left -:
    // how far the content reaches.
    var reach: i32 = 0;
    // The text or atomic box reaching furthest, the last of those as
    // far: what the mark follows, as Blink's `NGLineTruncator` puts
    // it after the last child it can.
    var last = Furthest{ .rtl = rtl };
    for (frags, 0..) |f, i| {
        if (f.kind == .out or f.hangs) continue;
        const r = if (rtl) edge - (f.x - shift) else (f.x - shift) + f.width;
        reach = @max(reach, r);
        if (f.kind == .atomic or (f.kind == .text and f.end > f.start)) last.offer(i, r);
    }
    if (overflows and reach <= edge) return null;
    const limit = edge - mark_width;
    if (!overflows) {
        // Where what it is put after ends: the `<br>`, else the text
        // or atomic box reaching furthest - else the line's end.
        const after_end = if (ending) |br| breakReach(ls, frags, br, edge, shift, rtl) else if (last.index != null) last.reach else reach;
        if (after_end <= limit) {
            var placed = cut.place(far, after_end, edge);
            if (ending == null) placed.after = last.index;
            placed.after_break = ending != null;
            return placed;
        }
    }
    // What fits before the mark.
    var shown = Furthest{ .rtl = rtl };
    for (frags, 0..) |f, i| {
        const near = if (rtl) edge - ((f.x - shift) + f.width) else (f.x - shift);
        const far_end = near + f.width;
        switch (f.kind) {
            .out, .box => {},
            .atomic => if (far_end <= limit) {
                shown.offer(i, far_end);
            },
            .text => {
                if (near >= limit) continue;
                if (far_end <= limit) {
                    shown.offer(i, far_end);
                    continue;
                }
                const kept = keptIn(layout, ls, f, limit - near, false, rtl) orelse continue;
                shown.offer(i, near + kept.width);
            },
        }
    }
    if (shown.reach > 0) {
        var placed = cut.place(limit, shown.reach, edge);
        placed.after = shown.index;
        return placed;
    }
    // The first character or atomic box of a line is cut off, not
    // taken away: the mark after it. The first is the one nearest
    // the line's start side.
    var first: ?usize = null;
    var first_near: i32 = far;
    for (frags, 0..) |f, i| {
        switch (f.kind) {
            .out, .box => {},
            .atomic, .text => {
                if (f.kind == .text and f.end == f.start) continue;
                const near = if (rtl) edge - ((f.x - shift) + f.width) else (f.x - shift);
                if (near < first_near) {
                    first = i;
                    first_near = near;
                }
            },
        }
    }
    if (first) |i| {
        const f = frags[i];
        const wide = if (f.kind == .atomic) f.width else if (keptIn(layout, ls, f, far, true, rtl)) |kept| kept.width else 0;
        var placed = cut.place(first_near + wide, first_near + wide, edge);
        placed.after = i;
        return placed;
    }
    return cut.place(limit, 0, edge);
}

/// The fragment of a line reaching furthest from its start side
/// (`cutIn`): of those as far, the last towards its end - the
/// right, the left where it reads from right to left -, offered in
/// the order they stand from the left.
pub const Furthest = struct {
    rtl: bool,
    index: ?usize = null,
    reach: i32 = 0,

    fn offer(f: *Furthest, i: usize, reach: i32) void {
        if (f.index != null and (reach < f.reach or (reach == f.reach and f.rtl))) return;
        f.index = i;
        f.reach = reach;
    }
};

/// The mark a line is cut for (`cutLine`) from `x` on the baseline
/// at `baseline`: in runs of one level each, as the bidirectional
/// algorithm finds them in it with the line's direction its
/// paragraph's, put in the order they are drawn in (L2), each read
/// in its direction - as Blink shapes a line's ellipsis in the
/// line's direction.
pub fn addMark(p: *Painter, c: Cut, block: *const Box, st: *const css.Style, x: i32, baseline: i32) Error!void {
    const fonts = p.layout.fonts;
    const spacing = spacingOf(p.layout, st);
    var one = Item{
        .kind = .text,
        .box = block,
        .x = x,
        .y = baseline - c.face.metrics.ascent,
        .width = c.width,
        .height = c.face.metrics.ascent + c.face.metrics.descent,
        .colour = textColourOf(st),
        .font = c.face.font,
        .text = c.text,
        .baseline = baseline,
        .spacing = spacing,
        .rtl = c.rtl,
    };
    // Only a mark with a letter that may read from right to left, or
    // in a line that does, has levels to find.
    var bidi = c.rtl;
    for (c.text) |byte| bidi = bidi or byte >= 0xD6;
    if (!bidi or c.text.len == 0) {
        one.rtl = false;
        return p.addText(st, one);
    }
    const levels = p.memory.alloc(u8, c.text.len) orelse return error.OutOfMemory;
    defer p.memory.free(u8, levels);
    if (!fonts.levels(c.text, if (c.rtl) .right_to_left else .left_to_right, levels)) @memset(levels, @intFromBool(c.rtl));
    // Its runs, in the order of the text.
    var runs: List(struct { start: u32, end: u32, level: u8 }) = .{};
    defer runs.deinit(p.memory);
    var start: u32 = 0;
    for (1..c.text.len + 1) |at| {
        if (at < c.text.len and levels[at] == levels[start]) continue;
        try runs.append(p.memory, .{ .start = start, .end = @intCast(at), .level = levels[start] });
        start = @intCast(at);
    }
    // L2: from the highest level down to the lowest odd one, each
    // stretch at that level or above reversed.
    const rs = runs.items();
    var highest: u8 = 0;
    var least: u8 = 0xFF;
    for (rs) |r| {
        highest = @max(highest, r.level);
        least = @min(least, r.level);
    }
    var level = highest;
    while (level >= (least | 1)) : (level -= 1) {
        var k: usize = 0;
        while (k < rs.len) {
            if (rs[k].level < level) {
                k += 1;
                continue;
            }
            var e = k;
            while (e < rs.len and rs[e].level >= level) e += 1;
            mem.reverse(@TypeOf(rs[0]), rs[k..e]);
            k = e;
        }
    }
    var at = x;
    for (rs) |r| {
        one.x = at;
        one.text = c.text[r.start..r.end];
        one.rtl = r.level & 1 != 0;
        one.width = fonts.widthRead(c.face.font, one.text, spacing, one.rtl);
        try p.addText(st, one);
        at += one.width;
    }
}

/// The part of text fragment `f` that shows in `room` from the side
/// of the line a mark leaves - its left where the line reads from
/// left to right (`rtl` false), its right where from right to left:
/// the start of its text where it reads as the line does, its end
/// where it reads the other way; whole characters, the first alone
/// where `one`. Null for none.
pub fn keptOf(p: *Painter, ls: *const box_mod.Lines, f: box_mod.Fragment, room: i32, one: bool, rtl: bool) ?Kept {
    return keptIn(p.layout, ls, f, room, one, rtl);
}

/// `keptOf` measured in `layout`'s fonts (since 1.56).
pub fn keptIn(layout: *flow.Layout, ls: *const box_mod.Lines, f: box_mod.Fragment, room: i32, one: bool, rtl: bool) ?Kept {
    const item = ls.items[f.item];
    const face = item.face orelse return null;
    var spacing = spacingOf(layout, item.style);
    spacing.word += f.word_spacing;
    const text = ls.text[f.start..f.end];
    if (f.rtl() == rtl) {
        const fit = fitText(layout.fonts, face.font, text, spacing, room, one, f.rtl(), f.orientation());
        if (fit.len == 0) return null;
        return .{ .start = f.start, .end = f.start + @as(u32, @intCast(fit.len)), .width = fit.width };
    }
    const tail = fitTail(layout.fonts, face.font, text, spacing, room, one, f.rtl(), f.orientation());
    if (tail.start == text.len) return null;
    return .{ .start = f.start + @as(u32, @intCast(tail.start)), .end = f.end, .width = tail.width };
}

/// A block's first formatted line's own box (`::first-line`): its
/// background behind the line's content, as high as its font.
pub fn firstLineBox(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, cx: i32, cy: i32) Error!void {
    if (ls.lines.len == 0) return;
    const ln = ls.lines[0];
    const frags = ls.fragments[ln.first..][0..ln.count];
    if (frags.len == 0 or !frags[0].first_line) return;
    var from: i32 = std.math.maxInt(i32);
    var to: i32 = std.math.minInt(i32);
    for (frags) |f| {
        from = @min(from, f.x);
        to = @max(to, f.x + f.width);
    }
    const m = (try p.layout.face(st.font)).metrics;
    const area = Area{ .x = cx + from, .y = cy + ln.top + ln.baseline - m.ascent, .width = to - from, .height = m.ascent + m.descent };
    try p.background(block, st, area, all_sides, area, null);
}

/// The letter and word spacing of a text in `style` (`spacingOf`).
pub fn spacingIn(p: *Painter, style: *const css.Style) seam.Spacing {
    if (p.spaced) |s| if (s.style == style) return s.spacing;
    const spacing = spacingOf(p.layout, style);
    p.spaced = .{ .style = style, .spacing = spacing };
    return spacing;
}

/// As much of `text` as fits in `room`, whole characters - a character
/// and the marks that join it -: how many bytes, and how wide, read
/// from right to left where `rtl`.
pub fn fitText(fonts: seam.Fonts, font: *anyopaque, text: []const u8, spacing: seam.Spacing, room: i32, one: bool, rtl: bool, column: ?seam.Orientation) struct { len: usize, width: i32 } {
    var best: usize = 0;
    var best_width: i32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        var next = at + (std.unicode.utf8ByteSequenceLength(text[at]) catch 1);
        // Combining marks go with the character before them.
        while (next < text.len) {
            const n = std.unicode.utf8ByteSequenceLength(text[next]) catch 1;
            if (next + n > text.len) break;
            const cp = std.unicode.utf8Decode(text[next..][0..n]) catch break;
            if (!joinsBefore(cp)) break;
            next += n;
        }
        next = @min(next, text.len);
        const w = fonts.lengthIn(font, text[0..next], spacing, column, rtl);
        if (w > room) break;
        best = next;
        best_width = w;
        at = next;
        if (one) break;
    }
    return .{ .len = best, .width = best_width };
}

/// As much of the end of `text` as fits in `room`, whole characters -
/// `fitText` from the other end: where it begins, and how wide it is.
pub fn fitTail(fonts: seam.Fonts, font: *anyopaque, text: []const u8, spacing: seam.Spacing, room: i32, one: bool, rtl: bool, column: ?seam.Orientation) struct { start: usize, width: i32 } {
    var best: usize = text.len;
    var best_width: i32 = 0;
    var at: usize = text.len;
    while (at > 0) {
        // The character before `at`, with the marks that join it.
        var from = at;
        while (from > 0) {
            var back = from - 1;
            while (back > 0 and text[back] & 0xC0 == 0x80) back -= 1;
            const cp = std.unicode.utf8Decode(text[back..from]) catch {
                from = back;
                break;
            };
            from = back;
            if (!joinsBefore(cp)) break;
        }
        const w = fonts.lengthIn(font, text[from..], spacing, column, rtl);
        if (w > room) break;
        best = from;
        best_width = w;
        at = from;
        if (one) break;
    }
    return .{ .start = best, .width = best_width };
}

/// The mark `text-overflow` ends a line that reaches past the end edge
/// of `block` with: its own where it cuts off what it holds along its
/// lines, or its parent's for an anonymous block (as Blink has it);
/// null for none - `clip`. A string's runs of line breaks - line feeds,
/// carriage returns, form feeds, line tabulations, next lines and line
/// and paragraph separators - are each one space, as Chrome shows them
/// (since 1.76): as the block's lines were laid out with it, after
/// their text (`line.overflowString`).
pub fn textOverflowOf(block: *const Box) ?[]const u8 {
    const owner = if (block.flags.anonymous) (block.parent orelse return null) else block;
    // A block container's: not a flex or a grid container's, whose
    // anonymous items are blocks of their own.
    const inside = owner.style.box.display.inside;
    if (inside != .flow and inside != .flow_root) return null;
    if (!owner.flags.clips) return null;
    // A field focused as the page opens (`autofocus`) shows its text
    // unmarked, as one being typed in.
    if (owner.field != .none) {
        if (owner.node) |n| if (tree.attribute(n, "autofocus") != null) return null;
    }
    const o = box_mod.usedOverflow(owner.style.box.overflow_x, owner.style.box.overflow_y);
    // Its overflow along its lines: down them where they are columns
    // (since 1.29).
    const axis: usize = if (block.lines) |ls| (if (ls.frame.vertical()) 1 else 0) else 0;
    if (o[axis] == .visible) return null;
    const lay = owner.style.layout;
    // One value is the end edge's; two the left's and the right's.
    const end = if (lay.text_overflow_pair) lay.text_overflow[if (owner.style.text.direction == .rtl) 0 else 1] else lay.text_overflow[0];
    return switch (end.kind) {
        .clip => null,
        .ellipsis => flow.ellipsis,
        .string => if (end.string) |s| marked: {
            const ls = block.lines orelse break :marked std.mem.span(s);
            break :marked if (ls.mark[1] > ls.mark[0]) ls.text[ls.mark[0]..ls.mark[1]] else std.mem.span(s);
        } else null,
    };
}

/// The mark a line ends with (`endMark`): its box, from the top left of
/// its block's content box - as high as its font -, and the box of what
/// it is put after.
pub const EndMark = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    /// A text's box, an atomic box, or the `<br>` the line ends with;
    /// null for none.
    after: ?*const Box,
};

/// The mark line `index` of `block` ends with as `Painter.lines` draws
/// it - a clamp's ellipsis, or `text-overflow`'s on a line reaching past
/// the end edge -, and what it is put after, whose the ellipsis is as
/// Blink's `NGLineTruncator` makes it its child's: the text or atomic
/// box shown furthest towards the line's end, or the `<br>` ending the
/// line where it follows all the line holds (since 1.56). Null for
/// none, and down columns.
pub fn endMark(layout: *flow.Layout, block: *const Box, index: usize) Error!?EndMark {
    const ls = block.lines orelse return null;
    if (ls.frame.vertical()) return null;
    const shown = @min(ls.lines.len, @as(usize, block.clamp_lines));
    if (index >= shown) return null;
    const clamped = (index + 1 == shown and block.clamp_lines != std.math.maxInt(u32)) or index + 1 == block.clamp_mark;
    const mark = (if (clamped) block.clamp_ellipsis else textOverflowOf(block)) orelse return null;
    const ln = ls.lines[index];
    const frags = ls.fragments[ln.first..][0..ln.count];
    const line_style = if (index == 0 and frags.len > 0 and frags[0].first_line) block.line orelse block.style else block.style;
    const ending = if (clamped) breakEnding(ls, index) else null;
    const cut = (try Painter.cutIn(layout, block, line_style, ls, frags, ending, mark, !clamped, ln.rtl, null, ln.end_inset)) orelse return null;
    const m = cut.face.metrics;
    var after: ?*const Box = if (cut.after_break) ending else null;
    if (cut.after) |i| after = ls.items[frags[i].item].box;
    return .{ .x = cut.x, .y = ln.top + ln.baseline - m.ascent, .width = cut.width, .height = m.ascent + m.descent, .after = after };
}

/// The `<br>` line `index` of `ls` ends with, if one does: the first
/// forced break among the items after the line's and before those the
/// next line shows.
pub fn breakEnding(ls: *const box_mod.Lines, index: usize) ?*const Box {
    const ln = ls.lines[index];
    if (ln.count == 0) return null;
    var after: u32 = 0;
    for (ls.fragments[ln.first..][0..ln.count]) |f| after = @max(after, f.item);
    // An inline box's part on a line is of the item it begins with,
    // before that line's.
    var before: usize = ls.items.len;
    for (ls.lines[index + 1 ..]) |n| {
        for (ls.fragments[n.first..][0..n.count]) |f| {
            if (f.kind != .box) before = @min(before, f.item);
        }
        if (before < ls.items.len) break;
    }
    var i: usize = after + 1;
    while (i < before) : (i += 1) {
        if (ls.items[i].kind == .line_break) return ls.items[i].box;
    }
    return null;
}

/// How far from a line's start side the `<br>` it ends with stands
/// (`Painter.cutIn`): past the texts and atomic boxes before it, and the
/// inline boxes ending before it with their end margins - not those it
/// is in -, measured as `cutIn` measures, `edge` wide, `shift` right.
pub fn breakReach(ls: *const box_mod.Lines, frags: []const box_mod.Fragment, br: *const Box, edge: i32, shift: i32, rtl: bool) i32 {
    var reach: i32 = 0;
    for (frags) |f| {
        if (f.kind == .out or f.hangs) continue;
        var r = if (rtl) edge - (f.x - shift) else (f.x - shift) + f.width;
        if (f.kind == .box) {
            const b = ls.items[f.item].box;
            if (!f.has_end or inBox(b, br)) continue;
            r += b.margin[if (rtl) left else right];
        }
        reach = @max(reach, r);
    }
    return reach;
}

/// Whether `inner` is in `outer`.
pub fn inBox(outer: *const Box, inner: *const Box) bool {
    var up = inner.parent;
    while (up) |u| : (up = u.parent) {
        if (u == outer) return true;
    }
    return false;
}

/// Whether an inline box is one Blink makes no box fragment of its own
/// for (`LayoutInline::ComputeInitialShouldCreateBoxFragment`): no
/// background, border, padding, margin, shadow or outline, neither
/// positioned nor a stacking context. Its rectangles are then those of
/// what is in it, the ellipsis a line ends with after something in it
/// one of them (since 1.56).
pub fn culled(box: *const Box) bool {
    if (box.kind != .@"inline" or isLayer(box)) return false;
    for (0..4) |side| {
        if (box.margin[side] != 0 or box.border[side] != 0 or box.padding[side] != 0) return false;
    }
    const st = box.style;
    const e = st.effects;
    if (hasBackground(st) or e.box_shadow_count > 0) return false;
    return e.outline_style == .none or (e.outline_style != .auto and e.outline_width <= 0);
}

pub fn textHidden(st: *const css.Style) bool {
    return st.text.visibility != .visible;
}

pub const no_owner = std.math.maxInt(u32);

/// How many fragments on `lines` asks for a box before it paints it.
pub const ahead = 4;

/// The parts of a box that painting its text reads, asked of memory
/// before they are needed: its flags and the box it is in.
pub fn fetchAhead(b: *const Box) void {
    @prefetch(&b.flags, .{});
    @prefetch(&b.parent, .{});
}

/// For each item of a block's lines, the `open` item of the innermost
/// inline box around it that is painted as a layer of its own - its
/// own `open` and `close` its own -, or `no_owner`; null where there is
/// none.
pub fn ownersOf(memory: Memory, ls: *const box_mod.Lines) Error!?[]u32 {
    var any = false;
    for (ls.items) |item| {
        if (item.kind == .open and isLayer(item.box)) any = true;
    }
    if (!any) return null;
    const owners = memory.alloc(u32, ls.items.len) orelse return error.OutOfMemory;
    var stack: [64]u32 = undefined;
    var depth: usize = 0;
    for (ls.items, 0..) |item, i| {
        if (item.kind == .open and isLayer(item.box) and depth < stack.len) {
            stack[depth] = @intCast(i);
            depth += 1;
        }
        owners[i] = if (depth > 0) stack[depth - 1] else no_owner;
        if (item.kind == .close and depth > 0 and ls.items[stack[depth - 1]].box == item.box) depth -= 1;
    }
    return owners;
}

/// The style an inline box's part is drawn in: its first line's on
/// that line.
pub fn fragmentStyle(b: *const Box, f: box_mod.Fragment) *const css.Style {
    if (f.first_line) {
        if (b.line) |ln| return ln;
    }
    return b.style;
}

/// The border box an inline box's parts make put end to end, the part
/// `index` of a block's fragments at (`x`, `y`): what its background's
/// pictures are placed in, and its border-image cut from. Null for a
/// box with neither.
pub fn wholeOf(ls: *const box_mod.Lines, index: usize, x: i32, y: i32) ?Area {
    const f = ls.fragments[index];
    const b = ls.items[f.item].box;
    const st = fragmentStyle(b, f);
    if (st.background.image_count == 0 and st.effects.border_image.source.kind == .none) return null;
    var before: i32 = 0;
    var length: i32 = 0;
    for (ls.fragments, 0..) |g, at| {
        if (g.kind != .box or ls.items[g.item].box != b) continue;
        if (at < index) before += g.width;
        length += g.width;
    }
    return .{ .x = x - before, .y = y, .width = length, .height = f.height };
}

/// `wholeOf` for a fragment set down a column (`columnLines`), its part
/// of the box at (`x`, `y`): the parts put end to end down the column,
/// in the order they are read - also where the column is read up, as
/// Blink puts them (`InlineBoxFragmentPainterBase`). Since 1.38.
pub fn wholeDownOf(ls: *const box_mod.Lines, index: usize, x: i32, y: i32) ?Area {
    const f = ls.fragments[index];
    const b = ls.items[f.item].box;
    const st = fragmentStyle(b, f);
    if (st.background.image_count == 0 and st.effects.border_image.source.kind == .none) return null;
    var before: i32 = 0;
    var length: i32 = 0;
    for (ls.fragments, 0..) |g, at| {
        if (g.kind != .box or ls.items[g.item].box != b) continue;
        if (at < index) before += g.height;
        length += g.height;
    }
    return .{ .x = x, .y = y - before, .width = f.width, .height = length };
}

/// The most fragments of a line `visualOrder` puts in order.
pub const most_in_order = 256;

/// The order a line's fragments `frags` are painted in where some of
/// its text is read from right to left - of a level of the bidirectional
/// algorithm that is not 0 -: from the left, those that stand at the
/// same place in the order they come, so an inline box before what is
/// in it. Null for a line all of left to right, painted as it comes,
/// and for one of more than `most_in_order` fragments.
pub fn visualOrder(frags: []const box_mod.Fragment, order: *[most_in_order]u16) ?[]const u16 {
    if (frags.len > most_in_order) return null;
    for (frags) |f| {
        if (f.level != 0) break;
    } else return null;
    const indices = order[0..frags.len];
    for (indices, 0..) |*i, at| i.* = @intCast(at);
    const Context = struct {
        frags: []const box_mod.Fragment,
        fn less(ctx: @This(), a: u16, b: u16) bool {
            return ctx.frags[a].x < ctx.frags[b].x;
        }
    };
    std.sort.insertion(u16, indices, Context{ .frags = frags }, Context.less);
    return indices;
}

/// `visualOrder` for a line set down a column (`columnLines`): its
/// fragments by where they stand from its line-left end - the
/// column's top, its bottom read up -, those at the same place in
/// the order they come. Null for a line with nothing read from right
/// to left - of no odd level: a ruby's base, of a level of its own,
/// stays after its annotation - and one of more than `most_in_order`.
pub fn columnOrder(frags: []const box_mod.Fragment, high: i32, up: bool, order: *[most_in_order]u16) ?[]const u16 {
    if (frags.len > most_in_order) return null;
    for (frags) |f| {
        if (f.level & 1 != 0) break;
    } else return null;
    const indices = order[0..frags.len];
    for (indices, 0..) |*i, at| i.* = @intCast(at);
    const Context = struct {
        frags: []const box_mod.Fragment,
        high: i32,
        up: bool,
        fn less(ctx: @This(), a: u16, b: u16) bool {
            return alongOf(ctx.frags[a], ctx.high, ctx.up) < alongOf(ctx.frags[b], ctx.high, ctx.up);
        }
    };
    std.sort.insertion(u16, indices, Context{ .frags = frags, .high = high, .up = up }, Context.less);
    return indices;
}

pub fn spacingOf(l: *flow.Layout, style: *const css.Style) seam.Spacing {
    const t = style.text;
    const size = seam.fromPx(style.font.size);
    return .{
        .letter = if (t.letter_spacing.normal) 0 else l.length(t.letter_spacing.value, size),
        .word = l.length(t.word_spacing, size),
    };
}

/// What a text's glyphs are filled with: `-webkit-text-fill-color`,
/// its `color` unless it names another (CSS Text 4's compatibility
/// properties); its decorations keep `color`.
/// A run of text's outline as `-webkit-text-stroke` asks for it: its
/// `text` item as a `stroke` of the width and colour; null for none.
pub fn strokeOf(style: *const css.Style, text: Item) ?Item {
    const width = style.effects.text_stroke_width;
    if (!(width > 0)) return null;
    var stroke = text;
    stroke.kind = .stroke;
    stroke.colour = colourOf(style, style.effects.text_stroke_color);
    stroke.stroke = seam.fromPx(width);
    if (stroke.colour >> 24 == 0 or stroke.stroke <= 0) return null;
    return stroke;
}

/// Whether `paint-order` puts the stroke under the fill.
pub fn strokeFirst(style: *const css.Style) bool {
    for (style.painting.paint_order) |part| {
        switch (part) {
            .fill => return false,
            .stroke => return true,
            .markers => {},
        }
    }
    return false;
}

pub fn textColourOf(style: *const css.Style) u32 {
    return colourOf(style, style.effects.text_fill_color);
}

/// A colour as drawn: `currentcolor` the element's own.
/// Whether a run of generated content begins with a counter's
/// disclosure triangle (`counters.formatIn`): its `content` writes a
/// counter, and no string of it the triangle, which is the font's
/// character.
pub fn counterSymbol(b: *const Box, text: []const u8) bool {
    // A select's `::picker-icon` and an option's `::checkmark` are
    // generated content too (since 1.77).
    if (b.pseudo != .before and b.pseudo != .after and b.pseudo != .picker_icon and b.pseudo != .checkmark) return false;
    if (disclosureOf(text) == null) return false;
    const g = b.style.generated;
    const items = g.content_items orelse return false;
    var counter = false;
    for (items[0..g.content_count]) |item| switch (item.kind) {
        .counter, .counters => counter = true,
        .string => if (std.mem.indexOf(u8, std.mem.span(item.text), text[0..3]) != null) return false,
        else => {},
    };
    return counter;
}

/// Where a disclosure triangle points.
pub const Pointing = enum { down, up, left, right };

/// Whether `marker` is a marker Blink sets as a symbol (`line.symbolOf`),
/// as long as Blink makes it (`line.symbolWidth`, since 1.71).
pub fn symbolMarker(marker: *const Box) bool {
    return marker.pseudo == .marker and line.symbolOf(marker) != null;
}

/// A marker's text that begins with a disclosure triangle - U+25BE,
/// U+25B4, U+25B8 or U+25C2, as `counters.disclosureTowards` turns
/// `disclosure-open` and `disclosure-closed` to the block's end and the
/// line's (since 1.71) -: where it points.
pub fn disclosureOf(text: []const u8) ?Pointing {
    if (text.len < 3 or text[0] != 0xE2) return null;
    if (text[1] == 0x96 and text[2] == 0xBE) return .down;
    if (text[1] == 0x96 and text[2] == 0xB4) return .up;
    if (text[1] == 0x96 and text[2] == 0xB8) return .right;
    if (text[1] == 0x97 and text[2] == 0x82) return .left;
    return null;
}

/// The disclosure widget of a triangle pointing `towards` (`fx`'s
/// `.disclosure`: open down - to the side of its column -, closed to
/// the end, from right to left to the start).
/// The side of a disclosure triangle's square, as Blink sizes a
/// `disclosure-open` or `-closed` marker (`DisclosureSymbolSize`): 0.66
/// of the font's size, in 64ths (since 1.71).
pub fn disclosureSide(face: *const box_mod.Face) i32 {
    return @divTrunc(face.size * 66, 100);
}

/// A marker's `disc`, `circle` or `square`, which Blink paints as a
/// shape (`ListMarker::PaintSymbol`), not as the font's character: the
/// predefined style's own symbol first in a marker of `content: normal`
/// (since 1.71).
pub const Bullet = enum { disc, circle, square };

pub fn bulletOf(marker_style: *const css.Style, text: []const u8) ?Bullet {
    const t = marker_style.list.list_style_type;
    if (t.kind != .counter_style or marker_style.generated.content != .normal) return null;
    const name = mem.span(t.name);
    const kinds = [_]struct { []const u8, []const u8, Bullet }{
        .{ "disc", "\u{2022}", .disc },
        .{ "circle", "\u{25E6}", .circle },
        .{ "square", "\u{25A0}", .square },
    };
    for (kinds) |k| {
        if (mem.eql(u8, name, k[0]) and mem.startsWith(u8, text, k[1])) return k[2];
    }
    return null;
}

pub fn disclosureWidget(towards: Pointing, colour: u32) fx_mod.Widget {
    var w = fx_mod.Widget{ .kind = .disclosure, .x = 0, .y = 0, .width = 0, .height = 0, .accent = colour };
    switch (towards) {
        .down => w.checked = true,
        .left => w.rtl = true,
        .right => {},
        .up => {
            w.rtl = true;
            w.column = .rightward;
        },
    }
    return w;
}
