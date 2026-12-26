// SPDX-License-Identifier: MIT
//! Text decorations as the painter draws them (moved out of paint.zig):
//! underlines, overlines and lines through, where they run and how thick
//! they are, and the ink they skip.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../../memory.zig");
const tree = @import("../../tree.zig");
const states = @import("../../states.zig");
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const justify = @import("../justify.zig");
const utf8 = @import("sdk").utility.utf8;
const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const right = box_mod.right;
const left = box_mod.left;
const paint = @import("../paint.zig");
const toPx = paint.toPx;
const Painter = paint.Painter;
const paint_widgets = @import("widgets.zig");
const colourOf = paint_widgets.colourOf;

/// The lines its decorating boxes draw on a piece of text: each of
/// its ancestors' `text-decoration-line` up to the flow root it is
/// in, in that box's colour, at the place the text's font gives. On
/// a block's first formatted line (`first`), as Blink has it: its
/// inline boxes in their styles there; the blocks whose first line
/// it is with the lines of their `::first-line` rules, all in the
/// colour of the line's own box - the innermost block's `line` -
/// where theirs is `currentcolor`.
pub fn decorations(p: *Painter, text_box: *const Box, face: *const box_mod.Face, x: i32, baseline: i32, w: i32, first: bool) Error!void {
    const from = text_box.parent orelse return;
    for (p.bare) |kept| {
        const k = kept orelse continue;
        if (k.box == from and k.first == first) return;
    }
    var keys: [max_decorations]DecoKey = undefined;
    const n = decorationKeys(text_box, first, if (p.line_block) |lb| lb.box else null, &keys);
    if (n == 0) {
        p.bare[p.bare_next] = .{ .box = from, .first = first };
        p.bare_next = (p.bare_next + 1) % p.bare.len;
        return;
    }
    // A line `text-fit` scaled (`line.Fit`, since 1.73): a block's
    // lines measured by its font at the scale, as Blink measures
    // them by the line's used font; an inline box's by its own.
    if (p.layout.fitted_fonts.len > 0) if (p.deco_at) |at| if (at.index < at.ls.fragments.len) {
        const scale = p.layout.fitOf(at.ls.items[at.ls.fragments[at.index].item].style.font);
        if (scale != 1) for (keys[0..n]) |*key| {
            if (key.box.kind != .@"inline") key.font = try p.layout.fittedFont(key.font, scale);
        };
    };
    // From the outermost decorating box in, each drawn over those
    // outside it, as Blink paints a text's applied decorations in
    // their order (since 1.73).
    var k = n;
    while (k > 0) {
        k -= 1;
        const key = keys[k];
        const i = k;
        var at_x = x;
        var long = w;
        const was = p.column_run;
        defer p.column_run = was;
        // A piece of no length - a space collapsed - draws none.
        if (p.layout.decoration_inset and p.deco_at != null and w > 0 and insetGiven(key.style.box.text_decoration_inset)) {
            const ends = p.insetsOf(key, n - 1 - i, w);
            if (p.column_run) |*run| {
                // Down a column its line-left end is its top, its
                // bottom read up (`sideways-lr`).
                const up = p.deco_at.?.ls.frame == .lr_up;
                run.y += if (up) ends[1] else ends[0];
                run.length = @max(0, run.length - ends[0] - ends[1]);
            } else {
                at_x += ends[0];
                long = @max(0, long - ends[0] - ends[1]);
            }
        }
        p.under_baseline = if (p.column_run == null) p.decoratingBaseline(key, baseline) else null;
        defer p.under_baseline = null;
        _ = try p.decorationLines(key.box, key.style, key.font, key.style.box.text_decoration_line, key.colour, face, at_x, baseline, long);
    }
}

/// The baseline an underline of decorating box `key` is drawn from,
/// on the line of the piece of text (`deco_at`) whose baseline is
/// `baseline`: as Blink's `OffsetFromDecoratingBox` takes it - one
/// line for all the text the box decorates, raised or lowered as it
/// may be (since 1.73) -, an inline box's own baseline, its font's
/// ascent below its content box's top; a block's, its line's.
/// Null where the piece's line is not known.
pub fn decoratingBaseline(p: *Painter, key: DecoKey, baseline: i32) ?i32 {
    const at = p.deco_at orelse return null;
    const ls = at.ls;
    if (at.index >= ls.fragments.len) return null;
    const row = lineOf(ls, at.index);
    if (row >= ls.lines.len) return null;
    const ln = ls.lines[row];
    // The line's top on the page.
    const top_y = baseline -| ls.fragments[at.index].y;
    const b = key.box;
    if (b.kind != .@"inline") return top_y +| ln.baseline;
    // The piece's own baseline where the boxes between it and the
    // decorating box are set on their parents' baselines; else its
    // own text's on the line; else where its content box puts it.
    const own = ls.items[ls.fragments[at.index].item].box;
    var up: ?*const Box = own.parent;
    while (up) |u| : (up = u.parent) {
        if (u == b) return null;
        if (u.kind != .@"inline" or u.style.box.vertical_align.kind != .baseline) break;
    }
    var boxed: ?i32 = null;
    for (ls.fragments[ln.first..][0..ln.count]) |g| {
        const item = ls.items[g.item];
        if (g.kind == .text and item.box.parent == b and item.box.kind == .text) return top_y +| g.y;
        if (g.kind == .box and item.box == b and boxed == null) {
            const ascent = (p.layout.face(key.font) catch return null).metrics.ascent;
            boxed = top_y +| g.y +| b.border[top] +| b.padding[top] +| ascent;
        }
    }
    return boxed;
}

/// The decorating boxes of a piece of text in `text_box` that name a
/// line, into `out` from the innermost out, each with the style it
/// decorates in, the font its lines are measured by and their colour
/// (`decorations`): its ancestors up to the flow root it is in. On a
/// block's first formatted line (`first`), as Blink has it: its
/// inline boxes in their styles there; the blocks whose first line
/// it is with the lines of their `::first-line` rules, all in the
/// colour of the line's own box - the innermost block's `line` -
/// where theirs is `currentcolor`. How many.
pub fn decorationKeys(text_box: *const Box, first: bool, lines_of: ?*const Box, out: *[max_decorations]DecoKey) usize {
    var n: usize = 0;
    const from = text_box.parent orelse return 0;
    var at: ?*const Box = from;
    // The blocks walked are those whose first line this is.
    var chain = first;
    var line_style: ?*const css.Style = null;
    // The root inline box of the block whose line this is: what a
    // block's lines are drawn by, as Blink propagates them to it
    // (its font the lines' measures, 1.72).
    var root_style: ?*const css.Style = null;
    while (at) |b| : (at = upOf(b, lines_of)) {
        if (b.kind == .@"inline") {
            if (!b.flags.anonymous) {
                const st = if (first) b.line orelse b.style else b.style;
                addKey(out, &n, .{ .box = b, .style = st, .font = st.font, .colour = colourOf(st, st.box.text_decoration_color) });
            }
        } else {
            if (chain and line_style == null) line_style = b.line;
            const colours = if (chain) line_style orelse b.style else b.style;
            if (root_style == null) root_style = if (first) b.line orelse b.style else b.style;
            const root_font = root_style.?.font;
            if (!b.flags.anonymous) addKey(out, &n, .{ .box = b, .style = b.style, .font = root_font, .colour = colourOf(colours, b.style.box.text_decoration_color) });
            if (chain and b.flags.first_line_rules) {
                if (b.line) |ln| addKey(out, &n, .{ .box = b, .style = ln, .font = root_font, .colour = colourOf(colours, ln.box.text_decoration_color) });
            }
            chain = chain and (b.flags.continues_line or (b.flags.anonymous and b.line != null));
        }
        if (stopsDecorations(b)) break;
        // A block put out of inline boxes (CSS 2's 9.2.1.1) - a table
        // too - takes their decorations, as Blink propagates them in its
        // styles to an inline box's in-flow children (r36): measured by
        // its lines' root inline box, as a block's are.
        if (b.kind != .@"inline") {
            var split = b.split_from;
            while (split) |ib| : (split = ib.parent) {
                if (ib.kind != .@"inline") break;
                if (!ib.flags.anonymous) addKey(out, &n, .{ .box = ib, .style = ib.style, .font = if (root_style) |r| r.font else ib.style.font, .colour = colourOf(ib.style, ib.style.box.text_decoration_color) });
            }
        }
    }
    return n;
}

/// The box a decorating box is in: its parent; an inside marker's, which
/// has none, the block whose line it is in (`lines_of`), as Blink
/// propagates a list item's decorations to its inside `::marker`
/// (since 1.78). An outside marker takes none.
fn upOf(b: *const Box, lines_of: ?*const Box) ?*const Box {
    if (b.parent) |up| return up;
    if (b.pseudo != .marker) return null;
    const block = lines_of orelse return null;
    if (block.marker != b or block.flags.marker_outside) return null;
    return block;
}

pub fn addKey(out: *[max_decorations]DecoKey, n: *usize, key: DecoKey) void {
    const l = key.style.box.text_decoration_line;
    if (!(l.underline or l.overline or l.line_through) or n.* == out.len) return;
    out[n.*] = key;
    n.* += 1;
}

/// How far in from its line-left and its line-right end the lines of
/// decoration `key` - the `outer`th of the text's from the outermost
/// - start and end on the piece of text `deco_at` names, `w` long,
/// in 64ths, as Chrome 159 insets them (Blink's
/// `TextDecorationInfo::ResolveDecorationInsets`, since 1.73):
/// `auto` half the lines' thickness, 1 to 2 pixels, at both ends of
/// every piece; else, where the decorating box's
/// `box-decoration-break` is `slice`, its insets - a percentage of
/// the run its lines go on unbroken, the pieces beside it in the
/// order they stand, on its line and on into the lines before and
/// after, that are decorated alike, and at least all of its text
/// node - from the run's ends: a positive
/// one what of it reaches past the pieces before, a negative one on
/// the first piece alone; where it is `clone`, a percentage of the
/// piece, at an end where the piece beside it is not a text decorated
/// alike. Swapped where the text reads from right to left.
pub fn insetsOf(p: *Painter, key: DecoKey, outer: usize, w: i32) [2]i32 {
    const at = p.deco_at.?;
    const ls = at.ls;
    const given = key.style.box.text_decoration_inset;
    const f = ls.fragments[at.index];
    const item = ls.items[f.item];
    var ends: [2]i32 = .{ 0, 0 };
    if (given.auto) {
        const m = (p.layout.face(key.font) catch return ends).metrics;
        const thickness = p.decorationThickness(key.style, m, seam.fromPx(key.font.size));
        const auto = std.math.clamp(@divTrunc(thickness, 2), seam.unit, 2 * seam.unit);
        return .{ auto, auto };
    }
    const vertical = ls.frame.vertical();
    const slice = !key.style.columns.decoration_clone;
    // The leaves before the piece and after it, nearest first - its
    // line's texts and atomic boxes in the order they stand, and for
    // `slice` on into the lines before and after, as Blink's
    // `MoveToPreviousInlineLeaf` walks them -, while they carry the
    // decoration on.
    var before: i32 = 0;
    var after: i32 = 0;
    var prev_alike = false;
    var next_alike = false;
    for ([2]bool{ false, true }) |forward| {
        var k = at.index;
        var nearest = true;
        while (leafBeside(ls, k, forward, slice)) |next| : (k = next) {
            const alike = p.continuesRun(ls, next, key, outer);
            if (nearest) {
                nearest = false;
                // Beside it on its line, a text with some length.
                const on_line = alike and lengthOf(ls.fragments[next], vertical) > 0 and lineOf(ls, next) == lineOf(ls, at.index);
                if (forward) next_alike = on_line else prev_alike = on_line;
            }
            if (!alike or !slice) break;
            if (forward) after += lengthOf(ls.fragments[next], vertical) else before += lengthOf(ls.fragments[next], vertical);
        }
    }
    if (slice) {
        // At least the rest of its text node, on every line.
        var node_before: i32 = 0;
        var node_after: i32 = 0;
        for (ls.fragments, 0..) |g, k| {
            if (g.kind != .text or ls.items[g.item].box != item.box or k == at.index) continue;
            if (k < at.index) node_before += lengthOf(g, vertical) else node_after += lengthOf(g, vertical);
        }
        before = @max(before, node_before);
        after = @max(after, node_after);
        const total = before + w + after;
        ends[0] = insetForPiece(p.layout.length(given.start, total), before);
        ends[1] = insetForPiece(p.layout.length(given.end, total), after);
    } else {
        if (prev_alike and next_alike) return ends;
        if (!prev_alike) ends[0] = p.layout.length(given.start, w);
        if (!next_alike) ends[1] = p.layout.length(given.end, w);
    }
    if (item.style.text.direction == .rtl) std.mem.swap(i32, &ends[0], &ends[1]);
    return ends;
}

/// Whether leaf `k` of a line is a piece of text whose `outer`th
/// decoration from the outermost is `key`'s, as Blink's
/// `AppliedTextDecoration` compares them: the same lines, style,
/// colour, thickness, underline offset, inset and
/// `box-decoration-break`.
pub fn continuesRun(p: *Painter, ls: *const box_mod.Lines, k: u32, key: DecoKey, outer: usize) bool {
    const g = ls.fragments[k];
    if (g.kind != .text) return false;
    var keys: [max_decorations]DecoKey = undefined;
    const n = decorationKeys(ls.items[g.item].box, g.first_line, if (p.line_block) |lb| lb.box else null, &keys);
    if (outer >= n) return false;
    const other = keys[n - 1 - outer];
    if (other.box == key.box and other.style == key.style) return true;
    const a = key.style;
    const z = other.style;
    return other.colour == key.colour and
        @as(u8, @bitCast(a.box.text_decoration_line)) == @as(u8, @bitCast(z.box.text_decoration_line)) and
        a.box.text_decoration_style == z.box.text_decoration_style and
        std.meta.eql(a.box.text_decoration_thickness, z.box.text_decoration_thickness) and
        std.meta.eql(a.text.text_underline_offset, z.text.text_underline_offset) and
        std.meta.eql(a.box.text_decoration_inset, z.box.text_decoration_inset) and
        a.columns.decoration_clone == z.columns.decoration_clone;
}

/// The lines `lines_` names on a piece of text, in `colour`, its
/// decorating box `b` in the style `deco` - its own, or its first
/// line's -, measured by the font `font_of`: an inline box's own, a
/// block's that of the root inline box of the block whose line it is,
/// which Blink propagates them to. Whether it names any.
///
/// As Chrome 159 draws them across a line (Blink's
/// `TextDecorationInfo`, since 1.72), by the decorating box's style
/// and that font, not the text's: as thick as its
/// `text-decoration-thickness` - `auto` a tenth of its font size,
/// `from-font` its font's underline's thickness, a length - or a
/// percentage of its font size - rounded to whole pixels -, a pixel
/// at least, and drawn as many whole pixels thick as that holds; an
/// underline its `text-underline-offset` below the baseline, rounded,
/// or for `auto` half its thickness rounded up, a pixel at least -
/// from the font's own underline where `text-underline-position` is
/// `from-font` -; a line through centred a third of its font's ascent
/// above the baseline, its top on the nearest pixel, the half down;
/// an overline growing up from the text's top, as Blink's
/// `ComputeUnderlineOffsetForUnder` puts it (`kTextTop`).
pub fn decorationLines(p: *Painter, b: *const Box, deco: *const css.Style, font_of: *const css.Font, named: css.DecorationLine, colour: u32, face: *const box_mod.Face, x: i32, baseline: i32, w: i32) Error!bool {
    if (!(named.underline or named.overline or named.line_through)) return false;
    // Those of the pass (`deco_pass`): the lines under the text, or
    // the line through it.
    var lines_ = named;
    switch (p.deco_pass) {
        .all => {},
        .under => lines_.line_through = false,
        .through => {
            lines_.underline = false;
            lines_.overline = false;
        },
    }
    if (!(lines_.underline or lines_.overline or lines_.line_through)) return true;
    const m = (try p.layout.face(font_of)).metrics;
    const em = seam.fromPx(font_of.size);
    const thickness = p.decorationThickness(deco, m, em);
    const rows = @max(seam.unit, @divFloor(thickness, seam.unit) * seam.unit);
    if (p.column_run) |run| {
        try p.columnDecorationLines(b, deco, lines_, colour, face, run, thickness, p.underlineBelow(deco, m, em, thickness), em);
        return true;
    }
    if (lines_.underline) {
        const from = p.under_baseline orelse baseline;
        // `under`: a pixel below the em box of the decorating box's
        // font, its offset further, as Blink's
        // `ComputeUnderlineOffsetForUnder` puts it (since 1.73).
        const below = if (deco.text.text_underline_position.under) underBelow: {
            const offset = deco.text.text_underline_offset;
            const by: i32 = if (offset.auto) 0 else seam.roundPixels(p.layout.length(offset.value, em));
            break :underBelow @divFloor(m.emBox(em)[1] + by, seam.unit) * seam.unit + seam.unit;
        } else p.underlineBelow(deco, m, em, thickness);
        try p.skippingInk(b, deco, face, baseline, x, from + below, w, thickness, colour, .under);
    }
    if (lines_.overline) try p.skippingInk(b, deco, face, baseline, x, baseline - m.ascent - rows, w, thickness, colour, .over);
    if (lines_.line_through) {
        const high = baseline - @divTrunc(m.ascent, 3) - @divTrunc(thickness, 2);
        try p.decorationLine(b, deco, x, @divFloor(high + seam.unit / 2, seam.unit) * seam.unit, w, thickness, colour, .through);
    }
    return true;
}

/// How far along the line `x` is from the start of the content of
/// decorating box `b` on it, where a wavy line's pattern is begun so
/// that it runs on unbroken across the pieces it decorates (Blink's
/// `InlineOffsetFromDecoratingBox`): an inline box's part on the line
/// - inside its border and padding where it begins there -, a
/// block's content box. 0 down a column.
pub fn alongDecorating(p: *Painter, b: *const Box, x: i32) i32 {
    const at = p.deco_at orelse return 0;
    if (p.column_run != null) return 0;
    var from = at.cx;
    if (b.kind == .@"inline") {
        const ls = at.ls;
        const row = lineOf(ls, at.index);
        if (row < ls.lines.len) {
            const ln = ls.lines[row];
            for (ls.fragments[ln.first..][0..ln.count]) |g| {
                if (g.kind != .box or ls.items[g.item].box != b) continue;
                from = at.cx +| g.x +| (if (g.left_edge) b.border[left] +| b.padding[left] else 0);
                break;
            }
        }
    }
    return x -| from;
}

/// An underline or an overline (`decorationLine`) cut where the
/// glyphs of the piece of text it is drawn on (`deco_at`, in `face`,
/// its baseline `baseline`) cross it, as Blink's
/// `TextPainter::ClipDecorationLine` cuts it for the text's
/// `text-decoration-skip-ink` (since 1.73): `none` not; `auto` each
/// glyph's span across the band of the line's bounds less half a
/// pixel at top and bottom (`seam.Fonts.intercepts`) - but a CJK
/// character's, a slash's, a backslash's or a low line's -, widened
/// by the line's thickness at both ends, 13 pixels at most, its ends
/// on the nearest whole pixels; `all` the CJK characters' too. One
/// item with the pieces left (`decorationPieces`), as Blink clips
/// the one line it draws; an item for each where the painter keeps
/// no effects.
pub fn skippingInk(p: *Painter, b: *const Box, deco: *const css.Style, face: *const box_mod.Face, baseline: i32, x: i32, y: i32, w: i32, thickness: i32, colour: u32, which: LineSide) Error!void {
    const at = p.deco_at orelse return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
    const f = at.ls.fragments[at.index];
    const item = at.ls.items[f.item];
    const skip = item.style.text.text_decoration_skip_ink;
    if (skip == .none or p.column_run != null or f.kind != .text or w <= 0) return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
    const text = at.ls.text[f.start..f.end];
    var spacing = p.spacingIn(item.style);
    spacing.word += f.word_spacing;
    const band = decorationBounds(deco.box.text_decoration_style, y, thickness, which);
    var cuts: [most_cuts][2]i32 = undefined;
    // The text's left: the fragment's.
    const cut_n = p.inkCuts(face, skip == .auto, text, spacing, f.rtl(), band[0] - baseline, band[1] - baseline, thickness, at.cx +| f.x, null, &cuts);
    if (cut_n == 0) return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
    var pieces: [most_cuts + 1][2]i32 = undefined;
    const n = piecesBetween(cuts[0..cut_n], x, w, &pieces);
    if (n == 0) return;
    if (n == 1 and pieces[0][0] == 0 and pieces[0][1] == w) return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
    if (p.fx != null and p.coverage == null) return p.decorationPieces(b, deco, x, y, w, thickness, colour, which, pieces[0..n]);
    for (pieces[0..n]) |piece| try p.decorationLine(b, deco, x +| piece[0], y, piece[1] - piece[0], thickness, colour, which);
}

/// Pieces of a line (`decorationPieces`) kept with the effects
/// (`fx.Store.pieces`): where they are. None for none.
pub fn keepPieces(p: *Painter, pieces: []const [2]i32) Error![2]u32 {
    const store = p.fx orelse return .{ 0, 0 };
    if (pieces.len == 0) return .{ 0, 0 };
    const start: u32 = @intCast(store.pieces.len);
    for (pieces) |piece| try store.pieces.append(p.memory, piece);
    return .{ start, @intCast(pieces.len) };
}

/// Pieces of a line from `start` (64ths) kept with the effects as an
/// effect's (`fx.DecoLine.pieces`): from `corner`, each end on the
/// whole pixel it is drawn from, as a clip's is. None for none, or
/// where none is left.
pub fn wholePieces(p: *Painter, pieces: []const [2]i32, start: i32, corner: i32) Error![2]u32 {
    const store = p.fx orelse return .{ 0, 0 };
    const begun: u32 = @intCast(store.pieces.len);
    for (pieces) |piece| {
        const from = @divFloor(start +| piece[0] +| seam.unit / 2, seam.unit) * seam.unit -| corner;
        const to = @divFloor(start +| piece[1] +| seam.unit / 2, seam.unit) * seam.unit -| corner;
        if (to > from) try store.pieces.append(p.memory, .{ from, to });
    }
    return .{ begun, @as(u32, @intCast(store.pieces.len)) - begun };
}

/// A rectangle (`rect`) drawn only in the pieces `kept`
/// (`Item.pieces`), along it across - down for `down` -; whole for
/// none.
pub fn rectIn(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32, kept: [2]u32, down: bool) Error!void {
    if (kept[1] == 0) return p.rect(box, x, y, w, h, colour);
    if (p.tint) |t| {
        if (t.colour >> 24 == 0 or w <= 0 or h <= 0) return;
        return p.add(.{ .kind = .rect, .box = box, .x = x +| t.dx, .y = y +| t.dy, .width = w, .height = h, .colour = t.colour, .ink = true, .pieces = kept, .vertical = down });
    }
    if (colour >> 24 == 0 or w <= 0 or h <= 0) return;
    try p.add(.{ .kind = .rect, .box = box, .x = x, .y = y, .width = w, .height = h, .colour = colour, .pieces = kept, .vertical = down });
}

/// Where a line `high` to `low` below the baseline of `text`
/// (64ths; less than 0 above it) is cut for the ink of its glyphs
/// (`skippingInk`): each glyph's span across the band less half a
/// pixel at top and bottom - but with `auto` a character's that does
/// not skip ink (`inkKept`) -, widened by `thickness`, 13 pixels at
/// most, at both ends, on the nearest whole pixels; from `origin`
/// on, or where the text is read up a column `length` long from
/// `origin` (`up`), back from its end. Into `cuts`, in order: how
/// many.
pub noinline fn inkCuts(p: *Painter, face: *const box_mod.Face, auto: bool, text: []const u8, spacing: seam.Spacing, rtl: bool, high: i32, low: i32, thickness: i32, origin: i32, up: ?i32, cuts: *[most_cuts][2]i32) usize {
    // A text all of characters that skip no ink is not cut.
    if (auto) {
        var i: usize = 0;
        const any = while (i < text.len) {
            const r = utf8.read(text[i..]);
            if (skipsInk(r.char)) break true;
            i += @max(r.length, 1);
        } else false;
        if (!any) return 0;
    }
    var spans: [most_cuts]seam.Fonts.Span = undefined;
    const n = p.layout.fonts.intercepts(face.font, text, spacing, rtl, if (up == null) origin else 0, high + seam.unit / 2, low - seam.unit / 2, &spans);
    if (n == 0) return 0;
    // The spans of the characters whose ink a line does not skip
    // under `auto` taken out.
    if (auto) p.inkKept(face, text, spacing, rtl, spans[0..n]);
    const dilation = @min(thickness, 13 * seam.unit);
    var cut_n: usize = 0;
    for (spans[0..n]) |sp| {
        if (sp.to <= sp.from) continue;
        const from = if (up) |length| origin +| length -| sp.to else origin +| sp.from;
        const to = if (up) |length| origin +| length -| sp.from else origin +| sp.to;
        const l = @divFloor(from -| dilation +| seam.unit / 2, seam.unit) * seam.unit;
        const r = @divFloor(to +| dilation +| seam.unit / 2, seam.unit) * seam.unit;
        if (r > l) {
            // In order by their starts, as they come: insertion, a
            // small frame (`std.mem.sort`'s block sort keeps 4 KB).
            var k = cut_n;
            while (k > 0 and cuts[k - 1][0] > l) : (k -= 1) cuts[k] = cuts[k - 1];
            cuts[k] = .{ l, r };
            cut_n += 1;
        }
    }
    return cut_n;
}

/// A column's underline or overline (`columnDecorationLines`), its
/// band `t` thick `from` across the line's baseline toward its over
/// side, `thickness` its decoration's, on the `which` side of the
/// text as Blink has it (an underline put on the over side is an
/// overline to it); cut for the ink of the text's glyphs as across
/// (`skippingInk`) where they are turned - set sideways, or mixed of
/// characters that are all turned -, each piece in the line's style
/// (`columnLine`).
pub fn columnSkipping(p: *Painter, b: *const Box, deco: *const css.Style, face: *const box_mod.Face, run: ColumnRun, from: i32, t: i32, thickness: i32, colour: u32, which: LineSide) Error!void {
    const whole = .{ b, deco, run, from, t, thickness, colour, which, run.y, run.length };
    const d = p.deco_at orelse return @call(.auto, columnLine, .{p} ++ whole);
    const g = d.ls.fragments[d.index];
    const item = d.ls.items[g.item];
    const skip = item.style.text.text_decoration_skip_ink;
    if (skip == .none or run.orientation == .upright or g.kind != .text or run.text.len == 0 or run.length <= 0) return @call(.auto, columnLine, .{p} ++ whole);
    // Mixed: a text turned whole, its alphabetic baseline as far
    // under the column's middle line as half its ascent less its
    // descent, in whole pixels (graphics' `_column.rise`).
    var rise: i32 = 0;
    if (run.orientation == .mixed) {
        var i: usize = 0;
        while (i < run.text.len) {
            const r = utf8.read(run.text[i..]);
            if (r.char >= 0x1100) return @call(.auto, columnLine, .{p} ++ whole);
            i += @max(r.length, 1);
        }
        rise = @divFloor(@divFloor(face.metrics.ascent, seam.unit) - @divFloor(face.metrics.descent, seam.unit), 2) * seam.unit;
    }
    var spacing = p.spacingIn(item.style);
    spacing.word += g.word_spacing;
    var cuts: [most_cuts][2]i32 = undefined;
    const up = d.ls.frame == .lr_up;
    // The line's bounds across, below the baseline as across: a
    // wavy one's ribbon, a double one's two bands.
    const style = deco.box.text_decoration_style;
    const band = decorationBounds(style, -(from + t), thickness, which);
    const cut_n = p.inkCuts(face, skip == .auto, run.text, spacing, g.rtl(), band[0] - rise, band[1] - rise, t, run.start, if (up) run.whole else null, &cuts);
    if (cut_n == 0) return @call(.auto, columnLine, .{p} ++ whole);
    var pieces: [most_cuts + 1][2]i32 = undefined;
    const n = piecesBetween(cuts[0..cut_n], run.y, run.length, &pieces);
    if (n == 0) return;
    if (n == 1 and pieces[0][0] == 0 and pieces[0][1] == run.length) return @call(.auto, columnLine, .{p} ++ whole);
    if (p.fx != null and p.coverage == null) return p.columnPieces(b, deco, run, from, t, thickness, colour, which, run.y, run.length, pieces[0..n]);
    for (pieces[0..n]) |piece| try p.columnLine(b, deco, run, from, t, thickness, colour, which, run.y +| piece[0], piece[1] - piece[0]);
}

/// A column's line of a decoration (`columnSkipping`), from `y` down
/// `length` long, in its style as across (`decorationLine`) turned
/// onto the column as Blink turns a vertical text's frame - clockwise,
/// counterclockwise in `sideways-lr` -: `solid` its band; `double` a
/// second band the thickness and a pixel further from the text, on
/// the nearest pixel; `dotted`, `dashed` and `wavy` as `fx.drawDeco`
/// draws them turned (since 1.73).
pub fn columnLine(p: *Painter, b: *const Box, deco: *const css.Style, run: ColumnRun, from: i32, t: i32, thickness: i32, colour: u32, which: LineSide, y: i32, length: i32) Error!void {
    return p.columnPieces(b, deco, run, from, t, thickness, colour, which, y, length, &.{});
}

/// A column's line (`columnLine`) drawn only in `pieces` of it, from
/// `y` down (64ths) - all of it for none -, where it is cut for the
/// ink of its text (`columnSkipping`): one item.
pub fn columnPieces(p: *Painter, b: *const Box, deco: *const css.Style, run: ColumnRun, from: i32, t: i32, thickness: i32, colour: u32, which: LineSide, y: i32, length: i32, pieces: []const [2]i32) Error!void {
    const at = run.band(from, t);
    const style = deco.box.text_decoration_style;
    const away = thickness + seam.unit;
    // A frame's y down - toward the under side - is the page's left
    // turned clockwise, its right counterclockwise.
    const across: i32 = if (run.right) -1 else 1;
    switch (style) {
        .solid => return p.rectIn(b, at, y, t, length, colour, try p.keepPieces(pieces), true),
        .double => {
            const kept = try p.keepPieces(pieces);
            try p.rectIn(b, at, y, t, length, colour, kept, true);
            const off = switch (which) {
                .under => away,
                .over => -away,
                .through => @divFloor(away, seam.unit) * seam.unit,
            };
            return p.rectIn(b, @divFloor(at + across * off + seam.unit / 2, seam.unit) * seam.unit, y, t, length, colour, kept, true);
        },
        .dotted, .dashed, .wavy => {},
    }
    const store = p.fx orelse return p.rect(b, at, y, t, length, colour);
    if (p.coverage != null) return p.rect(b, at, y, t, length, colour);
    var colour_ = colour;
    var dx: i32 = 0;
    var dy: i32 = 0;
    if (p.tint) |tint| {
        colour_ = tint.colour;
        dx = tint.dx;
        dy = tint.dy;
    }
    if (colour_ >> 24 == 0 or length <= 0) return;
    const shift: i32 = if (style == .wavy) switch (which) {
        .under => away,
        .over => -away,
        .through => 0,
    } else 0;
    // The page's box about the line, on whole pixels.
    const reach = (if (style == .wavy) 4 * thickness + 8 * seam.unit else thickness + 2 * seam.unit) + @as(i32, @intCast(@abs(shift)));
    const l = @divFloor(at +| dx -| reach, seam.unit) - 1;
    const t_row = @divFloor(y +| dy, seam.unit) - 2;
    const r = @divFloor(at +| dx +| t +| reach, seam.unit) + 2;
    const b_row = @divFloor(y +| dy +| length, seam.unit) + 3;
    const cx = l *| seam.unit;
    const cy = t_row *| seam.unit;
    // The line's rectangle in its turned frame, from the item's
    // corner: along from its line-left end, its top the band's edge
    // on the over side.
    const fx: i32 = if (run.right) y +| dy -| cy else cy -| (y +| dy +| length);
    const fy: i32 = (if (run.right) cx -| (at +| dx +| t) else at +| dx -| cx) + shift;
    // The pieces down the page on whole pixels from the item's top,
    // moved with the line.
    const kept = try p.wholePieces(pieces, y +| dy, cy);
    if (pieces.len > 0 and kept[1] == 0) return;
    const index = try store.add(p.memory, .{ .deco = .{
        .x = toPx(fx),
        .y = toPx(fy),
        .length = toPx(length),
        .thickness = toPx(thickness),
        .style = switch (style) {
            .dotted => .dotted,
            .dashed => .dashed,
            else => .wavy,
        },
        .turn = if (run.right) 1 else 2,
        .colour = colour_,
        .pieces = kept,
    } });
    try p.add(.{ .kind = .effect, .box = b, .x = cx, .y = cy, .width = (r -| l) *| seam.unit, .height = (b_row -| t_row) *| seam.unit, .effect = index, .ink = p.tint != null });
}

/// The spans of `spans` (`seam.Fonts.intercepts`, across `text`)
/// of characters whose ink an underline does not skip under
/// `text-decoration-skip-ink: auto` (Blink's
/// `CanTextDecorationSkipInk`) - CJK ideographs and symbols, Hangul,
/// Linear B's ideograms, `/`, `\` and `_` - made empty: those whose
/// middle is within one, every one of them along the text.
pub fn inkKept(p: *Painter, face: *const box_mod.Face, text: []const u8, spacing: seam.Spacing, rtl: bool, spans: []seam.Fonts.Span) void {
    const fonts = p.layout.fonts;
    var total: ?i32 = null;
    // The width of the text before the character, where it was
    // measured for the one before it.
    var before: ?i32 = null;
    var i: usize = 0;
    while (i < text.len) {
        const r = utf8.read(text[i..]);
        const next = i + @max(r.length, 1);
        if (skipsInk(r.char)) {
            before = null;
            i = next;
            continue;
        }
        const a = before orelse fonts.widthRead(face.font, text[0..i], spacing, rtl);
        const z = fonts.widthRead(face.font, text[0..next], spacing, rtl);
        before = z;
        if (rtl and total == null) total = fonts.widthRead(face.font, text, spacing, rtl);
        const k: [2]i32 = if (rtl) .{ total.? - z, total.? - a } else .{ a, z };
        for (spans) |*sp| {
            const mid = @divTrunc(sp.from + sp.to, 2);
            if (sp.to > sp.from and mid >= k[0] and mid < k[1]) sp.to = sp.from;
        }
        i = next;
    }
}

/// A line of a text decoration, its rectangle from (`x`, `y`) `w`
/// long and `thickness` thick, in its decorating style's
/// `text-decoration-style`, as Blink's `DecorationLinePainter` draws
/// it (since 1.73): `solid` as many whole pixels thick as the
/// thickness holds, one at least; `double` that and a second as
/// thick, the thickness and a pixel further from the text -
/// below an underline, above an overline, below a line through by
/// whole pixels -, on the nearest pixel; `dotted`, `dashed` and
/// `wavy` as `fx.drawDeco` draws them, a wavy one the thickness and
/// a pixel off the text too (the middle of a line through). Where
/// no effects are drawn, solid.
pub fn decorationLine(p: *Painter, b: *const Box, deco: *const css.Style, x: i32, y: i32, w: i32, thickness: i32, colour: u32, which: LineSide) Error!void {
    return p.decorationPieces(b, deco, x, y, w, thickness, colour, which, &.{});
}

/// A decoration's line (`decorationLine`) drawn only in `pieces` of
/// it, from `x` (64ths) - all of it for none -, where it is cut for
/// the ink of its text (`skippingInk`): one item, the pieces kept
/// with the effects (`fx.Store.pieces`), as Blink clips the one line
/// it draws (since 1.73).
pub fn decorationPieces(p: *Painter, b: *const Box, deco: *const css.Style, x: i32, y: i32, w: i32, thickness: i32, colour: u32, which: LineSide, pieces: []const [2]i32) Error!void {
    const rows = @max(seam.unit, @divFloor(thickness, seam.unit) * seam.unit);
    const style = deco.box.text_decoration_style;
    const away = thickness + seam.unit;
    switch (style) {
        .solid => return p.rectIn(b, x, y, w, rows, colour, try p.keepPieces(pieces), false),
        .double => {
            const kept = try p.keepPieces(pieces);
            try p.rectIn(b, x, y, w, rows, colour, kept, false);
            const off = switch (which) {
                .under => away,
                .over => -away,
                .through => @divFloor(away, seam.unit) * seam.unit,
            };
            return p.rectIn(b, x, @divFloor(y + off + seam.unit / 2, seam.unit) * seam.unit, w, rows, colour, kept, false);
        },
        .dotted, .dashed, .wavy => {},
    }
    const store = p.fx orelse return p.rect(b, x, y, w, rows, colour);
    if (p.coverage != null) return p.rect(b, x, y, w, rows, colour);
    var at_y = y;
    if (style == .wavy) at_y += switch (which) {
        .under => away,
        .over => -away,
        .through => 0,
    };
    var colour_ = colour;
    var dx: i32 = 0;
    var dy: i32 = 0;
    if (p.tint) |t| {
        colour_ = t.colour;
        dx = t.dx;
        dy = t.dy;
    }
    if (colour_ >> 24 == 0 or w <= 0) return;
    // Room for its dots and waves about the rectangle, on whole
    // pixels.
    const reach = if (style == .wavy) 4 * thickness + 8 * seam.unit else thickness + 2 * seam.unit;
    const l = @divFloor(x +| dx, seam.unit) - 2;
    const t = @divFloor(at_y +| dy -| reach, seam.unit);
    const r = @divFloor(x +| dx +| w, seam.unit) + 3;
    const bt = @divFloor(at_y +| dy +| thickness +| reach, seam.unit) + 1;
    // The pieces across on whole pixels from the item's left, moved
    // with the line.
    const kept = try p.wholePieces(pieces, x +| dx, l *| seam.unit);
    if (pieces.len > 0 and kept[1] == 0) return;
    const index = try store.add(p.memory, .{ .deco = .{
        .shift = if (style == .wavy) toPx(p.alongDecorating(b, x)) else 0,
        .x = toPx(x +| dx -| l *| seam.unit),
        .y = toPx(at_y +| dy -| t *| seam.unit),
        .length = toPx(w),
        .thickness = toPx(thickness),
        .style = switch (style) {
            .dotted => .dotted,
            .dashed => .dashed,
            else => .wavy,
        },
        .colour = colour_,
        .pieces = kept,
    } });
    try p.add(.{ .kind = .effect, .box = b, .x = l *| seam.unit, .y = t *| seam.unit, .width = (r -| l) *| seam.unit, .height = (bt -| t) *| seam.unit, .effect = index, .ink = p.tint != null });
}

/// A text set down a column as the lines its decorations draw see it
/// (`Painter.column_run`): the line its glyphs stand on, where it runs
/// down the column, how far its font's line reaches toward the over and
/// the under side, which side the over side is, and how it stands.
pub const ColumnRun = struct {
    point: i32,
    y: i32,
    length: i32,
    over: i32,
    under: i32,
    /// The over side is the right: in all but `sideways-lr`.
    right: bool,
    orientation: seam.Orientation,
    /// The fragment's text set down the column, from `start` `whole`
    /// long: where its glyphs are, which its underline skips the ink of
    /// (`Painter.columnSkipping`).
    text: []const u8 = &.{},
    start: i32 = 0,
    whole: i32 = 0,

    /// The left of a band `t` thick from `from` toward the over side of
    /// the line the glyphs stand on.
    fn band(r: ColumnRun, from: i32, t: i32) i32 {
        return if (r.right) r.point + from else r.point - from - t;
    }
};

/// Whether the decorations of a box's ancestors stop at it, as Blink's
/// `StopPropagateTextDecorations` stops them (CSS Text Decoration 3's
/// 2.1, since 1.73): at an atomic inline-level box, a float, a box
/// positioned out of the flow, ruby's text; not at a block that is a
/// formatting context of its own - a flex or grid container, a table,
/// a box with a writing mode of its own, one that scrolls -, whose
/// in-flow children they go on to.
pub fn stopsDecorations(b: *const Box) bool {
    return b.kind == .inline_block or b.out != .none or b.flags.replaced or b.style.box.display.internal == .ruby_text;
}

/// The most places a line is cut for ink in a piece of text
/// (`Painter.inkCuts`).
pub const most_cuts = 128;

/// The pieces of a line from `start` `length` long (64ths) left between
/// `cuts`, in order by their starts (`Painter.inkCuts`): from `start`,
/// into `out`; how many.
pub fn piecesBetween(cuts: []const [2]i32, start: i32, length: i32, out: *[most_cuts + 1][2]i32) usize {
    var n: usize = 0;
    var from = start;
    const end = start +| length;
    var k: usize = 0;
    while (from < end) {
        while (k < cuts.len and cuts[k][1] <= from) k += 1;
        const to = if (k < cuts.len) @min(end, @max(from, cuts[k][0])) else end;
        if (to > from and n < out.len) {
            out[n] = .{ from - start, to - start };
            n += 1;
        }
        if (k >= cuts.len) break;
        from = @max(from, cuts[k][1]);
        k += 1;
    }
    return n;
}

/// Which line of a text's decorations (`Painter.decorationLine`).
pub const LineSide = enum { under, over, through };

/// Whether an underline skips a character's ink under
/// `text-decoration-skip-ink: auto` (Blink's `CanTextDecorationSkipInk`):
/// not a CJK ideograph or symbol (`justify.isCjk`), Hangul, Linear B's
/// ideograms, `/`, `\\` or `_`.
pub fn skipsInk(c: u32) bool {
    if (c == '/' or c == '\\' or c == '_') return false;
    if (justify.isCjk(c)) return false;
    return switch (c) {
        0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7AF, 0xA960...0xA97F, 0xD7B0...0xD7FF, 0x10080...0x100FF => false,
        else => true,
    };
}

/// The bounds across of a decoration's line in `style`, from `y` and
/// `thickness` thick (64ths), as Blink's `DecorationLinePainter::Bounds`
/// has them: a solid line's rectangle; a double one's with the second
/// line's; a dotted or dashed one's about the middle pixel row, its
/// thickness rounded; a wavy one's ribbon, whole pixels.
pub fn decorationBounds(style: css.DecorationStyle, y: i32, thickness: i32, which: LineSide) [2]i32 {
    const away = thickness + seam.unit;
    switch (style) {
        .solid => return .{ y, y + thickness },
        .double => {
            const off: i32 = switch (which) {
                .under => away,
                .over => -away,
                .through => @divFloor(away, seam.unit) * seam.unit,
            };
            return .{ @min(y, y + off), @max(y, y + off) + thickness };
        },
        .dotted, .dashed => {
            const t = @divFloor(thickness + seam.unit / 2, seam.unit) * seam.unit;
            const mid = @divFloor(y + @max(@divTrunc(thickness, 2), seam.unit / 2), seam.unit) * seam.unit;
            return .{ mid - @divTrunc(t, 2), mid + @divTrunc(t, 2) };
        },
        .wavy => {
            const tf = @max(1.0, @as(f32, @floatFromInt(thickness)) / seam.unit);
            const cp = 0.5 + @round(3 * tf + 0.5);
            const reach = 0.2887 * cp + tf / 2;
            const line_y = y + switch (which) {
                .under => away,
                .over => -away,
                .through => 0,
            };
            return .{ line_y + seam.fromPx(@floor(0.5 - reach)), line_y + seam.fromPx(@ceil(0.5 + reach)) };
        },
    }
}

/// The most decorating boxes a piece of text's lines are drawn for.
pub const max_decorations = 16;

/// A decorating box of a piece of text (`Painter.decorationKeys`): the
/// style it decorates in, the font its lines are measured by, their
/// colour.
pub const DecoKey = struct {
    box: *const Box,
    style: *const css.Style,
    font: *const css.Font,
    colour: u32,
};

/// The piece of text `Painter.decorations` draws the lines of
/// (`Painter.deco_at`): its block's lines and its fragment's index.
pub const DecoAt = struct {
    ls: *const box_mod.Lines,
    index: u32,
    /// The left of the block's content box on the page, across.
    cx: i32 = 0,
};

/// Whether a `text-decoration-inset` insets: `auto`, or an end not 0.
pub fn insetGiven(v: css.DecorationInset) bool {
    if (v.auto) return true;
    const zero = css.LengthPercentage{};
    return !(std.meta.eql(v.start, zero) and std.meta.eql(v.end, zero));
}

/// Where a leaf of a line stands along it, from its line-left end: its
/// left across; down a column its top, its bottom read up.
pub fn alongLine(g: box_mod.Fragment, vertical: bool, up: bool) i64 {
    if (!vertical) return g.x;
    return if (up) -@as(i64, g.y) - g.height else g.y;
}

/// The index of the line fragment `k` of `ls` is on.
pub fn lineOf(ls: *const box_mod.Lines, k: u32) usize {
    for (ls.lines, 0..) |ln, i| {
        if (k >= ln.first and k < ln.first + ln.count) return i;
    }
    return ls.lines.len;
}

/// The leaf of a line - a text or an atomic box - beside leaf `k` in
/// the order they stand along it, after it where `forward`; with
/// `across`, on into the line before or after where it has none on
/// its own. Null for none.
pub fn leafBeside(ls: *const box_mod.Lines, k: u32, forward: bool, across: bool) ?u32 {
    const vertical = ls.frame.vertical();
    const up = ls.frame == .lr_up;
    var row = lineOf(ls, k);
    if (row == ls.lines.len) return null;
    var from: i64 = alongLine(ls.fragments[k], vertical, up);
    var from_index: u32 = k;
    var fresh = false;
    while (true) {
        const ln = ls.lines[row];
        var best: ?u32 = null;
        var best_at: i64 = 0;
        for (ln.first..ln.first + ln.count) |j_| {
            const j: u32 = @intCast(j_);
            const g = ls.fragments[j];
            if (g.kind != .text and g.kind != .atomic) continue;
            const o = alongLine(g, vertical, up);
            if (!fresh) {
                const beyond = if (forward) (o > from or (o == from and j > from_index)) else (o < from or (o == from and j < from_index));
                if (!beyond) continue;
            }
            const nearer = if (best) |bj| (if (forward) (o < best_at or (o == best_at and j < bj)) else (o > best_at or (o == best_at and j > bj))) else true;
            if (nearer) {
                best = j;
                best_at = o;
            }
        }
        if (best) |j| return j;
        if (!across) return null;
        if (forward) {
            row += 1;
            if (row == ls.lines.len) return null;
        } else {
            if (row == 0) return null;
            row -= 1;
        }
        fresh = true;
        from = 0;
        from_index = 0;
    }
}

/// How long a leaf of a line is along it.
pub fn lengthOf(g: box_mod.Fragment, vertical: bool) i32 {
    return if (vertical) g.height else g.width;
}

/// A piece's inset at an end, from the run's (Blink's
/// `ResolveInsetForFragment`): a negative one at the run's first piece
/// alone, a positive one what reaches past the `before` before it.
pub fn insetForPiece(inset: i32, before: i32) i32 {
    if (inset <= 0) return if (before == 0) inset else 0;
    return @max(inset - before, 0);
}

/// Where a fragment of a line set down a column begins along it, from
/// its line-left end: its top - its bottom, in `sideways-lr`.
pub fn alongOf(g: box_mod.Fragment, high: i32, up: bool) i32 {
    return if (up) high - g.y - g.height else g.y;
}

/// Whether a box's text is in Japanese or Korean (`lang`), whose
/// underline in a column is at its right by default, as Blink's
/// `ResolveUnderlinePosition` puts it for kana and Hangul - Mongolian's
/// at the left, as Chrome 159 draws it (1.73), though CSS Text
/// Decoration 3's 2.6 has it at the right.
pub fn underlineRight(b: *const Box) bool {
    var at = b.node;
    while (at) |n| : (at = n.parent) {
        if (n.kind != tree.ELEMENT) continue;
        const lang = std.mem.span(states.languageOf(n) orelse continue);
        const primary = lang[0 .. std.mem.indexOfScalar(u8, lang, '-') orelse lang.len];
        for ([_][]const u8{ "ja", "ko" }) |one| {
            if (std.ascii.eqlIgnoreCase(primary, one)) return true;
        }
        return false;
    }
    return false;
}

/// A line cut for an ellipsis (`Painter.cutLine`): what starts at or
/// past `at` across the block's content box is not shown, what crosses
/// it shown as far as whole characters fit; `text` drawn from `x` in
/// `face`, `width` wide.
/// Where a line is cut for a mark (`Painter.cutLine`): what is on its
/// end side of `at` is not shown, and the mark is at `x`, from the left
/// of the block's content box. The end side is the right, or the left
/// where the line reads from right to left (`rtl`).
pub const Cut = struct {
    at: i32,
    x: i32,
    text: []const u8,
    face: *const box_mod.Face,
    width: i32,
    rtl: bool = false,
    /// How far right the line was moved after it was laid out
    /// (`Scroll.lead`).
    shift: i32 = 0,
    /// The fragment of the line the mark is put after, its index in
    /// those cut; or whether it is put after the `<br>` the line ends
    /// with (`cutIn`, since 1.56).
    after: ?usize = null,
    after_break: bool = false,

    /// The cut at `at` with the mark from `x`, both measured from the
    /// line's start side's edge of a content box `edge` wide, put from
    /// its left, `shift` to the right.
    pub fn place(c: Cut, at: i32, x: i32, edge: i32) Cut {
        var placed = c;
        placed.at = (if (c.rtl) edge - at else at) + c.shift;
        placed.x = (if (c.rtl) edge - x - c.width else x) + c.shift;
        return placed;
    }
};

/// What shows of a text fragment a mark cuts into: `start` to `end` of
/// the text, `width` wide.
pub const Kept = struct { start: u32, end: u32, width: i32 };

/// Whether `char` joins the character before it where a mark cuts a
/// text: a combining mark or the zero-width joiner.
pub fn joinsBefore(char: u21) bool {
    return (char >= 0x300 and char < 0x370) or (char >= 0x1AB0 and char < 0x1B00) or (char >= 0x20D0 and char < 0x2100) or char == 0x200D;
}
