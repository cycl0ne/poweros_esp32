// SPDX-License-Identifier: MIT
//! Borders, outlines and tables as the painter draws them (moved out of
//! paint.zig): rules, outlines and focus rings, border styles,
//! `border-shape`, rounded corners and box shadows, border images, and
//! tables' backgrounds and collapsed borders.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const memory_mod = @import("../../memory.zig");
const tree = @import("../../tree.zig");
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const permission_mod = @import("../permission.zig");
const flow = @import("../flow.zig");
const pictures_mod = @import("../pictures.zig");
const sources = @import("../sources.zig");
const position = @import("../position.zig");
const fx_mod = @import("../fx.zig");
const shape_mod = @import("../shape.zig");
const motion = @import("../motion.zig");
const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;
const paint = @import("../paint.zig");
const Area = paint.Area;
const all_sides = paint.all_sides;
const Link = paint.Link;
const isLayer = paint.isLayer;
const no_link = paint.no_link;
const Lengths = paint.Lengths;
const unite = paint.unite;
const toPx = paint.toPx;
const isNothing = paint.isNothing;
const Painter = paint.Painter;
const snapped = paint.snapped;
const paint_widgets = @import("widgets.zig");
const grown = paint_widgets.grown;
const lightColour = paint_widgets.lightColour;
const themed = paint_widgets.themed;
const nativeLook = paint_widgets.nativeLook;
const colourOf = paint_widgets.colourOf;
const paint_backgrounds = @import("backgrounds.zig");
const smoothOf = paint_backgrounds.smoothOf;
const scaled = paint_backgrounds.scaled;
const ShapedBorder = Painter.ShapedBorder;
const blocks = Painter.blocks;
const inlines = Painter.inlines;

/// What paints a page into a list.
/// A box's border box rounded, in pixels from its corner (`left`,
/// `top`), a whole pixel of the page; its borders' and paddings'
/// widths, top, right, bottom, left.
pub const Rounded = struct {
    left: i32,
    top: i32,
    outer: fx_mod.Round,
    border: [4]f32,
    padding: [4]f32,

    /// The box `which` names, its corners as rounded as is left of them.
    pub fn of(r: Rounded, which: css.VisualBox) fx_mod.Round {
        return switch (which) {
            .border_box => r.outer,
            .padding_box => r.outer.inner(r.border),
            .content_box => r.outer.inner(.{ r.border[0] + r.padding[0], r.border[1] + r.padding[1], r.border[2] + r.padding[2], r.border[3] + r.padding[3] }),
        };
    }
};

/// A length-percentage in pixels, its percentage of `basis` pixels: as
/// the effects ask for one.
/// A box whose outline is still to be drawn: its style, and its border
/// box - or its part's, for an inline box's -; and the clips and scrolls
/// of the boxes it is in that were open where it was painted, which it
/// is drawn within (since 1.56): the innermost of them in the painter's
/// `outline_links` (`chain`, `no_link` for none), and how many they are.
pub const Outline = struct {
    box: *const Box,
    style: *const css.Style,
    area: Area,
    chain: u32 = no_link,
    depth: u32 = 0,
};

/// Where a fieldset's ground and border are drawn under its rendered
/// legend (`flow.legendOf`), its border box `own` (Blink's
/// `FieldsetPaintInfo`, Chrome 158; since 1.54): its border box less
/// half of what the legend's border box is deeper than the border at its
/// block-start side - the top, the right in `vertical-rl` and
/// `sideways-rl`, the left in `vertical-lr` and `sideways-lr` -; and the
/// part of that side its border is not drawn in, as long as the legend's
/// border box along it and as deep as the deeper of the two from the
/// border box's edge - where the legend stands, not moved where it is
/// positioned relatively, as Blink keeps it. Its border box alone, and
/// no part left out, for any other box. Saturating, as the layout's
/// sizes are.
pub const LegendCut = struct { area: Area, hole: ?Area = null };

pub fn legendCut(l: *flow.Layout, box: *const Box, own: Area) LegendCut {
    var out = LegendCut{ .area = own };
    const n = box.node orelse return out;
    if (!tree.isHtml(n, .fieldset)) return out;
    const lg = flow.legendOf(box) orelse return out;
    var lx = own.x +| lg.x;
    var ly = own.y +| lg.y;
    // Where it stands: its relative offset, in the fieldset's content
    // box, taken back.
    if (lg.flags.positioned and lg.style.layout.position == .relative) {
        const cw = @max(0, box.width -| box.border[left] -| box.border[right] -| box.padding[left] -| box.padding[right]);
        const ch = @max(0, box.height -| box.border[top] -| box.border[bottom] -| box.padding[top] -| box.padding[bottom]);
        const d = position.relative(l, lg, cw, ch, box.style.text.direction == .rtl);
        lx -|= d[0];
        ly -|= d[1];
    }
    switch (box.style.text.writing_mode) {
        .horizontal_tb => {
            const b = box.border[top];
            const half = @divTrunc(@max(0, lg.height -| b), 2);
            out.area.y +|= half;
            out.area.height -|= half;
            out.hole = .{ .x = lx, .y = own.y, .width = lg.width, .height = @max(lg.height, b) };
        },
        .vertical_rl, .sideways_rl => {
            const b = box.border[right];
            const deep = @max(lg.width, b);
            out.area.width -|= @divTrunc(@max(0, lg.width -| b), 2);
            out.hole = .{ .x = own.x +| own.width -| deep, .y = ly, .width = deep, .height = lg.height };
        },
        .vertical_lr, .sideways_lr => {
            const b = box.border[left];
            const half = @divTrunc(@max(0, lg.width -| b), 2);
            out.area.x +|= half;
            out.area.width -|= half;
            out.hole = .{ .x = own.x, .y = ly, .width = @max(lg.width, b), .height = lg.height };
        },
    }
    return out;
}

/// How a border, an outline or a rule of `style` is drawn: in dashes,
/// in dots (since html.library 1.14), as two lines, in its colour's
/// shades (since 1.55), else whole.
pub fn lineStroke(style: anytype) fx_mod.Stroke {
    return switch (style) {
        .dashed => .dashed,
        .dotted => .dotted,
        .double => .double,
        .groove => .groove,
        .ridge => .ridge,
        .inset => .inset,
        .outset => .outset,
        else => .solid,
    };
}

/// A column rule's or a collapsed border's style as Blink draws it
/// (since 1.55): `inset` as `ridge`, `outset` as `groove`.
pub fn ruleStroke(style: css.BorderStyle) fx_mod.Stroke {
    return switch (style) {
        .inset => .ridge,
        .outset => .groove,
        else => lineStroke(style),
    };
}

/// The colour side `side` of a box's border is drawn in (since 1.55):
/// its own - but `currentcolor` in a style Blink shades, `inset`,
/// `outset`, `groove` or `ridge`, #EEEEEE whatever the text's colour,
/// as Chrome 158 has it, on any box but a table, a table's cell and its
/// caption. Since 1.56 so too a colour made from `currentcolor`
/// (`via_current`): the colour css.library works out with #EEEEEE put
/// in for `currentcolor` (`border_three_d`), as Chrome does for these
/// styles.
pub fn borderPen(box: *const Box, st: *const css.Style, side: usize) u32 {
    const c = st.edges.border_color[side];
    if (c.current or c.via_current) {
        switch (st.edges.border_style[side]) {
            .inset, .outset, .groove, .ridge => switch (box.part) {
                .table, .cell, .caption => {},
                else => return st.edges.border_three_d[side],
            },
            else => {},
        }
    }
    return colourOf(st, c);
}

/// A width in 64ths as whole pixels, the half up.
pub fn wholePx(v: i32) i32 {
    return @divFloor(v +| seam.unit / 2, seam.unit);
}

/// A rule `w` by `h` - a table's collapsed border, a column rule -
/// along its length, down for `down`: whole, or in dashes or dots
/// (`fx.Line`) where the painter draws effects.
pub fn rule(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32, stroke: fx_mod.Stroke, down: bool) Error!void {
    const store = p.fx orelse return p.rect(box, x, y, w, h, colour);
    if (stroke == .solid or colour >> 24 == 0 or w <= 0 or h <= 0) return p.rect(box, x, y, w, h, colour);
    // The item on whole pixels, the line within it where it is.
    const l = @divFloor(x, seam.unit);
    const t = @divFloor(y, seam.unit);
    // Saturating, as the layout's sizes are.
    const r = @divFloor(x +| w +| (seam.unit - 1), seam.unit);
    const b = @divFloor(y +| h +| (seam.unit - 1), seam.unit);
    const index = try store.add(p.memory, .{ .line = .{
        .x = toPx(x -| l *| seam.unit),
        .y = toPx(y -| t *| seam.unit),
        .length = toPx(if (down) h else w),
        .width = toPx(if (down) w else h),
        .down = down,
        .stroke = stroke,
        .colour = colour,
    } });
    try p.add(.{ .kind = .effect, .box = box, .x = l *| seam.unit, .y = t *| seam.unit, .width = (r -| l) *| seam.unit, .height = (b -| t) *| seam.unit, .effect = index });
}

/// A container's gap decorations (`gaps.zig`, since 1.72), over its
/// background and borders, within its clip and scrolled with what it
/// holds, as column rules are drawn.
pub fn gapRules(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    if (box.flags.hidden) return;
    for (box.gap_rules) |r| {
        try p.sideRule(box, x +| r.x, y +| r.y, r.width, r.height, colourOf(box.style, r.colour), ruleStroke(r.style), r.down);
    }
}

/// A column rule or a table's collapsed border `w` by `h` in
/// `stroke` (since 1.55): a line of dashes or dots (`rule`), else in
/// bands across it as Blink draws the left side of a border where it
/// runs `down` the page, the top side where it runs across it
/// (`fx.bandsOf`) - `double` two lines, `groove` and `ridge` two
/// halves in their shades, the first the larger.
pub fn sideRule(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32, stroke: fx_mod.Stroke, down: bool) Error!void {
    if (stroke == .dashed or stroke == .dotted) return p.rule(box, x, y, w, h, colour, stroke, down);
    const thick = if (down) w else h;
    if (thick <= 0) return;
    const bands = fx_mod.bandsOf(stroke, colour, if (down) left else top, @max(1, wholePx(thick)), false);
    for (bands.items(), 0..) |band, k| {
        const from = band.from * seam.unit;
        // The last reaching the rule's edge, whatever its width in
        // 64ths.
        const t = if (k + 1 == bands.count) thick -| from else (band.to - band.from) * seam.unit;
        if (down) try p.rect(box, x +| from, y, t, h, band.pen) else try p.rect(box, x, y +| from, w, t, band.pen);
    }
}

/// The outlines of the boxes painted since `mark` (CSS UI 4's §4),
/// over what they hold: round the border box, `outline-offset` out
/// from it, its corners rounded as the box's are spread so far.
/// `double` is two lines `(width + 1) / 3` wide each, `dashed` and
/// `dotted` dashes and dots, `groove`, `ridge`, `inset` and
/// `outset` the outline's colour's shades with corners as Blink's
/// border painter draws them (`fx.drawBorder`, since 1.55) - square
/// bands of them where there are no effects -, `auto` as Blink
/// draws a focus ring (`focusRing`).
pub fn drawOutlines(p: *Painter, mark: usize) Error!void {
    defer p.outlines.len = mark;
    // The links opened for the outline drawn last, past those open
    // still, kept open for the next as far as its chain is the same:
    // the outlines of boxes nested drawn within a clip each, not
    // within all those around them again for each (since 1.56).
    p.drawn_chain.clear();
    var i = mark;
    while (i < p.outlines.len) : (i += 1) {
        const o = p.outlines.items()[i];
        // Within the clips and scrolls of the boxes it is in that are
        // shut by now: those open where it was painted, past those
        // open still.
        const from = @min(p.open_links.len, o.depth);
        p.wanted_chain.clear();
        try p.wanted_chain.reserve(p.memory, o.depth - from);
        p.wanted_chain.len = o.depth - from;
        var at = o.chain;
        var k = o.depth;
        while (k > from) {
            k -= 1;
            p.wanted_chain.items()[k - from] = at;
            at = p.outline_links.items()[at].up;
        }
        const drawn = p.drawn_chain.items();
        const wanted = p.wanted_chain.items();
        var same: usize = 0;
        while (same < drawn.len and same < wanted.len and drawn[same] == wanted[same]) same += 1;
        try p.closeChain(same);
        for (wanted[same..]) |id| {
            try p.openLink(p.outline_links.items()[id].link);
            try p.drawn_chain.append(p.memory, id);
        }
        try p.drawOutline(o);
    }
    try p.closeChain(0);
}

/// The links opened as outlines are drawn (`drawn_chain`) shut,
/// the innermost first, but for the first `keep`.
pub fn closeChain(p: *Painter, keep: usize) Error!void {
    while (p.drawn_chain.len > keep) {
        const id = p.drawn_chain.pop().?;
        try p.closeLink(p.outline_links.items()[id].link);
    }
}

/// One outline (`drawOutlines`).
pub fn drawOutline(p: *Painter, o: Outline) Error!void {
    if (o.style.effects.outline_style == .auto) {
        try p.focusRing(o);
        return;
    }
    const e = o.style.effects;
    const colour = if (e.outline_color_auto) colourOf(o.style, .{ .current = true }) else colourOf(o.style, e.outline_color);
    if (colour >> 24 == 0) return;
    const width = seam.fromPx(e.outline_width);
    // `inset`: inside the border box by its width.
    const offset = if (e.outline_offset_inset) -width else seam.fromPx(e.outline_offset);
    const kind = fx_mod.effective(lineStroke(e.outline_style), wholePx(width));
    // Along a border shape where it is solid or double, as Chrome 159
    // draws it; its other styles around the border box as ever.
    if (e.outline_style == .solid or e.outline_style == .double) {
        if (p.borderShapeOf(o.box, o.style)) |bs| return p.shapedOutline(o, bs, colour, @round(toPx(width)), @round(toPx(offset)), e.outline_style == .double);
    }
    const plain = kind == .solid or kind == .double;
    if (p.roundOf(o.box, o.style, o.area, all_sides, !plain)) |r| {
        const outer = r.outer.spread(toPx(offset +| width));
        const inner = r.outer.spread(toPx(offset));
        // Rounded dashes and dots as before Blink's painter; the
        // rest - square ones too, since 1.55 - as it draws a
        // border, which it draws an outline as.
        const dashes = kind == .dashed or kind == .dotted;
        try p.ring(o.box, r, outer, inner, colour, kind, kind != .solid and (!dashes or (outer.isSquare() and inner.isSquare())));
        return;
    }
    // Square: each band a ring of squares.
    const a = o.area;
    const out = offset +| width;
    const ox = a.x -| out;
    const oy = a.y -| out;
    const ow = a.width +| 2 *| out;
    const oh = a.height +| 2 *| out;
    if (ow <= 0 or oh <= 0) return;
    const bands = fx_mod.bandsOf(kind, colour, top, wholePx(width), false);
    for (0..bands.count) |k| {
        var pens: [4]u32 = undefined;
        var from: [4]i32 = undefined;
        var thick: [4]i32 = undefined;
        for (0..4) |side| {
            const b = fx_mod.bandsOf(kind, colour, side, wholePx(width), false).bands[k];
            pens[side] = b.pen;
            from[side] = b.from * seam.unit;
            thick[side] = (b.to - b.from) * seam.unit;
        }
        // The last band reaching the outline's edge, whatever
        // its width in 64ths.
        if (k + 1 == bands.count) {
            for (&thick, from) |*t, f| t.* = width -| f;
        }
        try p.bandRing(o.box, ox, oy, ow, oh, from, thick, pens);
    }
}

/// A ring of squares `ow` by `oh` from (`ox`, `oy`), each side's
/// `from[side]` in from the edge and `thick[side]` wide, in its pen:
/// the top and the bottom across, the left and the right between.
pub fn bandRing(p: *Painter, box: *const Box, ox: i32, oy: i32, ow: i32, oh: i32, from: [4]i32, thick: [4]i32, pens: [4]u32) Error!void {
    const l = ox +| from[left];
    const r = ox +| ow -| from[right];
    const t = oy +| from[top];
    const b = oy +| oh -| from[bottom];
    if (r <= l or b <= t) return;
    const between = b -| t -| thick[top] -| thick[bottom];
    try p.rect(box, l, t, r -| l, thick[top], pens[top]);
    try p.rect(box, l, b -| thick[bottom], r -| l, thick[bottom], pens[bottom]);
    try p.rect(box, l, t +| thick[top], thick[left], between, pens[left]);
    try p.rect(box, r -| thick[right], t +| thick[top], thick[right], between, pens[right]);
}

/// An outline `auto` drawn as Blink draws a focus ring (since 1.42),
/// whatever its width: two pixels of the outline's colour across the
/// edge `outline-offset` out from the border box - a pixel further in
/// where the box has a border all round, all of it within the border
/// box for `inset` -, and a pixel of white round
/// them - of #101010 round a light ring, as in a dark scheme. Its
/// corners are the border box's grown as far where it has radii, a
/// circle round a radio button, 2 pixels round a checkbox, a colour
/// and a field drawn as the system draws it (`nativeLook`), else 3.
pub fn focusRing(p: *Painter, o: Outline) Error!void {
    const st = o.style;
    const e = st.effects;
    const colour = if (e.outline_color_auto) colourOf(st, .{ .current = true }) else colourOf(st, e.outline_color);
    if (colour >> 24 == 0) return;
    var offset: f32 = e.outline_offset;
    var thinnest = o.box.border[0];
    for (o.box.border[1..]) |b| thinnest = @min(thinnest, b);
    if (thinnest >= seam.unit) offset -= 1;
    // `inset`: all of it, the white too, within the border box.
    if (e.outline_offset_inset) offset = -2;
    const halo: u32 = if (lightColour(colour)) 0xFF101010 else 0xFFFFFFFF;
    // Along a border shape's outer edge, as Chrome 159 draws it
    // (since 1.73).
    if (p.borderShapeOf(o.box, st)) |bs| {
        const set = try p.shapeSet(p.fx.?, o.box, st, bs, o.area, fx_mod.pixels(o.area.x) * seam.unit, fx_mod.pixels(o.area.y) * seam.unit) orelse return;
        try p.shapedBand(o, set, offset + 2, offset + 1, halo);
        try p.shapedBand(o, set, offset + 1, offset - 1, colour);
        return;
    }
    const r = p.roundOf(o.box, st, o.area, all_sides, true) orelse {
        // No effects: the two bands square.
        const at = seam.fromPx(offset);
        for ([2]struct { from: i32, to: i32, colour: u32 }{
            .{ .from = at + seam.unit, .to = at + 2 * seam.unit, .colour = halo },
            .{ .from = at - seam.unit, .to = at + seam.unit, .colour = colour },
        }) |band| {
            const a = o.area;
            const ox = a.x - band.to;
            const oy = a.y - band.to;
            const ow = a.width + 2 * band.to;
            const oh = a.height + 2 * band.to;
            const t = band.to - band.from;
            if (ow <= 0 or oh <= 0) continue;
            try p.rect(o.box, ox, oy, ow, t, band.colour);
            try p.rect(o.box, ox, oy + oh - t, ow, t, band.colour);
            try p.rect(o.box, ox, oy + t, t, oh - 2 * t, band.colour);
            try p.rect(o.box, ox + ow - t, oy + t, t, oh - 2 * t, band.colour);
        }
        return;
    };
    var path = r.outer;
    if (path.isSquare()) {
        path = path.spread(offset);
        const radius: f32 = switch (o.box.field) {
            .radio => if (st.ui.appearance != .none) @min(path.width, path.height) / 2 else 3,
            .checkbox, .color => if (st.ui.appearance != .none) 2 else 3,
            .text, .button, .textarea => if (nativeLook(o.box, st)) 2 else 3,
            else => 3,
        };
        path.radii = @splat(.{ radius, radius });
        path = path.fitted();
    } else path = grown(path, offset);
    try p.ring(o.box, r, grown(path, 2), path, halo, .solid, false);
    try p.ring(o.box, r, grown(path, 1), grown(path, -1), colour, .solid, false);
}

/// What is between two rounded shapes, `r`'s box's corner their
/// (0, 0), in one colour, whole or in dashes or dots - or as Blink
/// draws a border (`border`, since 1.55): an item as large as the
/// outer one.
pub fn ring(p: *Painter, box: *const Box, r: Rounded, outer: fx_mod.Round, inner: fx_mod.Round, colour: u32, stroke: fx_mod.Stroke, border: bool) Error!void {
    const store = p.fx orelse return;
    if (outer.width <= 0 or outer.height <= 0) return;
    const dx = @floor(outer.x);
    const dy = @floor(outer.y);
    const index = try store.add(p.memory, .{ .round = .{
        .outer = outer.moved(-dx, -dy).fitted(),
        .inner = if (inner.width > 0 and inner.height > 0) inner.moved(-dx, -dy).fitted() else null,
        .colours = @splat(colour),
        .strokes = @splat(stroke),
        .border = border,
    } });
    try p.add(.{
        .kind = .effect,
        .box = box,
        // Saturating, as the layout's sizes are.
        .x = (r.left +| @as(i32, @intFromFloat(dx))) *| seam.unit,
        .y = (r.top +| @as(i32, @intFromFloat(dy))) *| seam.unit,
        .width = @as(i32, @intFromFloat(@ceil(outer.width + outer.x - dx))) *| seam.unit,
        .height = @as(i32, @intFromFloat(@ceil(outer.height + outer.y - dy))) *| seam.unit,
        .effect = index,
        .ink = true,
    });
}

/// A box's outline, where its style gives it one, kept to be drawn
/// over the content of the stacking context it is in, within the
/// clips and scrolls open as it is painted (`drawOutlines`).
pub fn outlineOf(p: *Painter, box: *const Box, st: *const css.Style, area: Area) Error!void {
    const e = st.effects;
    if (e.outline_style != .auto and (e.outline_style == .none or e.outline_width <= 0)) return;
    // The links open kept as its chain, each once: those kept for
    // an outline before it shared.
    var up: u32 = no_link;
    for (p.open_links.items(), p.open_ids.items()) |link, *id| {
        if (id.* == no_link) {
            id.* = @intCast(p.outline_links.len);
            try p.outline_links.append(p.memory, .{ .link = link, .up = up });
        }
        up = id.*;
    }
    try p.outlines.append(p.memory, .{ .box = box, .style = st, .area = area, .chain = up, .depth = @intCast(p.open_links.len) });
}

pub fn decorateBox(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area) Error!void {
    const border_box = Area{ .x = x, .y = y, .width = w, .height = h };
    // A table's outline round its wrapper, its captions too, as
    // Chrome 158 draws it (since 1.56).
    if (box.part == .none or box.part == .caption or box.part == .wrapper) try p.outlineOf(box, st, border_box);
    // A table's wrapper draws nothing else of the table's style; its
    // parts are drawn by the table (`table`).
    if (box.part != .none and box.part != .caption) return;
    // A fieldset's under its rendered legend (`legendCut`).
    const cut = legendCut(p.layout, box, border_box);
    const own = cut.area;
    // Its shadows: those outside under all, those inset over its
    // background (CSS Backgrounds 3 §7.1).
    // A border shape (since 1.73): all of it along the shape, but on
    // a box broken across lines or columns.
    if (p.borderShapeOf(box, st)) |bs| {
        if (sides[top] and sides[right] and sides[bottom] and sides[left] and cut.hole == null) return p.shapedBox(box, st, bs, own, whole orelse own);
    }
    const shadows = p.fx != null and st.effects.box_shadow_count > 0;
    if (shadows) try p.boxShadows(box, st, own, sides, false);
    // A checkbox, a radio button and a range drawn as the system
    // draws them: in place of their background and their border, as
    // Blink's theme painter draws them whatever the page gives them
    // - their shadows drawn (since 1.57).
    if (themed(box, st)) {
        if (shadows) try p.boxShadows(box, st, own, sides, true);
        return;
    }
    // A field the page leaves as the system sheet has it is drawn as
    // the system draws it.
    if (box.field != .none and p.fx != null and nativeLook(box, st)) return p.fieldFrame(box, st, own);
    if (p.canvas_from != box) try p.background(box, st, own, sides, whole orelse own, null);
    if (shadows) try p.boxShadows(box, st, own, sides, true);
    const hole = cut.hole orelse return p.borderLines(box, st, own, sides, whole);
    // Around the legend: the border drawn in each part of its box
    // the legend's leaves.
    const hole_end = [2]i32{ hole.x +| hole.width, hole.y +| hole.height };
    const parts = [4]Area{
        .{ .x = own.x, .y = own.y, .width = own.width, .height = hole.y -| own.y },
        .{ .x = own.x, .y = hole_end[1], .width = own.width, .height = (own.y +| own.height) -| hole_end[1] },
        .{ .x = own.x, .y = hole.y, .width = hole.x -| own.x, .height = hole.height },
        .{ .x = hole_end[0], .y = hole.y, .width = (own.x +| own.width) -| hole_end[0], .height = hole.height },
    };
    for (parts) |part| {
        if (part.width <= 0 or part.height <= 0) continue;
        try p.pushClip(box, part);
        try p.borderLines(box, st, own, sides, whole);
        try p.popClip(box);
    }
}

/// A box's border lines in its border box `own`: its border image,
/// else its borders - square where they are solid in one colour,
/// else as Blink's border painter draws them (`fx.drawBorder`, since
/// 1.55), or in square bands of their shades where there are no
/// effects.
pub fn borderLines(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, whole: ?Area) Error!void {
    const x = own.x;
    const y = own.y;
    const w = own.width;
    const h = own.height;
    if (!p.border_mask and try p.borderImage(box, st, own, sides, whole orelse own)) return;
    // No border on any side: none to draw, square or round.
    const b = box.border;
    if (b[top] == 0 and b[right] == 0 and b[bottom] == 0 and b[left] == 0) return;
    const e = st.edges;
    var pens: [4]u32 = undefined;
    var plain = true;
    var first: ?u32 = null;
    for (0..4) |side| {
        pens[side] = if (p.border_mask) 0xFF000000 else borderPen(box, st, side);
        if (!sides[side] or b[side] == 0) continue;
        if (lineStroke(e.border_style[side]) != .solid) plain = false;
        if (first) |f| {
            if (f != pens[side]) plain = false;
        } else first = pens[side];
    }
    if (p.roundOf(box, st, own, sides, !plain)) |r| return p.roundBorders(box, st, r);
    // Each side's bands, the top's and the bottom's across, the
    // left's and the right's between them - the whole of it where a
    // fragment of a column has no top or bottom (since 1.29).
    const over = if (sides[top]) b[top] else 0;
    const under = if (sides[bottom]) b[bottom] else 0;
    for ([_]usize{ top, bottom, left, right }) |side| {
        if (!sides[side] or b[side] == 0) continue;
        const bands = fx_mod.bandsOf(lineStroke(e.border_style[side]), pens[side], side, wholePx(b[side]), false);
        for (bands.items(), 0..) |band, k| {
            const from = band.from * seam.unit;
            // The last reaching the side's edge, whatever its width
            // in 64ths.
            const t = if (k + 1 == bands.count) b[side] -| from else (band.to - band.from) * seam.unit;
            switch (side) {
                top => try p.rect(box, x, y +| from, w, t, band.pen),
                bottom => try p.rect(box, x, y +| h -| from -| t, w, t, band.pen),
                left => try p.rect(box, x +| from, y +| over, t, h -| over -| under, band.pen),
                else => try p.rect(box, x +| w -| from -| t, y +| over, t, h -| over -| under, band.pen),
            }
        }
    }
}

/// A box's rounded border box as its background is clipped to it:
/// where its border hides the background's edge all round - each
/// side there, opaque, neither dotted nor dashed -, in from its edge by
/// half the borders' widths, a sixth where one is double, as Blink
/// shrinks it so that the two edges' antialiasing does not show
/// through (`kBackgroundBleedShrinkBackground`; since 1.73). Only a
/// box with rounded corners, as Blink's, and none with a border
/// image, which Blink's `BorderObscuresBackgroundEdge` takes as
/// hiding nothing.
pub fn bleedShrunk(box: *const Box, st: *const css.Style, rounded: ?Rounded, sides: [4]bool) ?Rounded {
    var r = rounded orelse return null;
    if (r.outer.isSquare()) return r;
    if (st.effects.border_image.source.kind != .none) return r;
    const e = st.edges;
    var fraction: f32 = 0.5;
    for (0..4) |side| {
        // A side a fragment leaves out has no edge, as Blink's.
        if (r.border[side] <= 0 or !sides[side]) return r;
        switch (e.border_style[side]) {
            .none, .hidden, .dotted, .dashed => return r,
            .double => fraction = 1.0 / 6.0,
            else => {},
        }
        if (borderPen(box, st, side) >> 24 != 0xFF) return r;
    }
    var inset: [4]f32 = undefined;
    for (&inset, r.border) |*v, b| v.* = b * fraction;
    r.outer = r.outer.inner(inset);
    for (&r.border, inset) |*b, v| b.* -= v;
    return r;
}

// --- border shapes (CSS Borders 4's `border-shape`, since 1.73) ---

/// A box's `border-shape` where css.library keeps it, the painter
/// draws effects and the box is no inline box's part nor anonymous;
/// null where it has none.
pub fn borderShapeOf(p: *const Painter, box: *const Box, st: *const css.Style) ?*const css.BorderShape {
    if (p.fx == null or !p.layout.border_shape) return null;
    if (box.flags.anonymous or box.kind == .@"inline") return null;
    const bs = &st.effects.border_shape;
    if (bs.count == 0 or bs.count > 2 or bs.shapes[0].kind != .shape) return null;
    if (bs.count == 2 and bs.shapes[1].kind != .shape) return null;
    return bs;
}

/// The box shape `i` of a border shape is on, of the border box
/// `own`: the one written after it, else - as Chrome 159 has it - for
/// one shape the box halfway between the border box and the padding
/// box (`half-border-box`), for two the border box and the padding
/// box.
pub fn shapeArea(box: *const Box, bs: *const css.BorderShape, i: usize, own: Area) Area {
    const c = bs.shapes[i];
    var a = own;
    var inset = [4]i32{ 0, 0, 0, 0 };
    if (!c.box_given and bs.count == 1) {
        for (&inset, box.border) |*v, b| v.* = @divTrunc(b, 2);
    } else {
        const g: css.GeometryBox = if (c.box_given) c.box else if (i == 1) .padding_box else .border_box;
        switch (g) {
            .margin_box => for (&inset, box.margin) |*v, m| {
                v.* = -m;
            },
            .padding_box => inset = box.border,
            .content_box, .fill_box => for (&inset, box.border, box.padding) |*v, b, pd| {
                v.* = b +| pd;
            },
            // Halfway into its border (css.library 1.44's
            // `half-border-box`, as Chrome 159 has it).
            .half_border_box => for (&inset, box.border) |*v, b| {
                v.* = @divTrunc(b, 2);
            },
            else => {},
        }
    }
    a.x +|= inset[left];
    a.y +|= inset[top];
    a.width = @max(0, a.width -| inset[left] -| inset[right]);
    a.height = @max(0, a.height -| inset[top] -| inset[bottom]);
    return a;
}

/// A basic shape laid on `a`, from (`gx`, `gy`), in pixels, as a
/// clip-path's is (`clipPathOf`); null for one not taken.
pub fn shapeClip(p: *Painter, store: *fx_mod.Store, box: *const Box, so: css.ShapeOutside, a: Area, gx: i32, gy: i32) Error!?fx_mod.ClipShape {
    const px = struct {
        fn of(v: i32, from: i32) f32 {
            return toPx(v - from);
        }
    }.of;
    if (so.kind == .path or so.kind == .shape) {
        const start: u32 = @intCast(store.texts.len);
        var scale: f32 = box.zoom;
        if (so.kind == .path) {
            try store.texts.appendSlice(p.memory, mem.span(so.path orelse return null));
        } else {
            const room = p.memory.alloc(u8, 8192) orelse return error.OutOfMemory;
            defer p.memory.free(u8, room);
            const data = motion.commandsOutline(p.layout, so, .{ .x = 0, .y = 0, .width = toPx(a.width), .height = toPx(a.height) }, room) orelse return null;
            try store.texts.appendSlice(p.memory, data.text);
            scale = 1;
        }
        const length: u32 = @intCast(store.texts.len - start);
        const x0 = px(a.x, gx);
        const y0 = px(a.y, gy);
        const w = toPx(a.width);
        const h = toPx(a.height);
        // Its reach unknown till it is drawn: its box's thrice over.
        return .{ .kind = .path, .text = .{ start, length }, .scale = scale, .cx = x0, .cy = y0, .evenodd = so.fill_rule == .evenodd, .bounds = .{ x0 - w, y0 - h, 3 * w, 3 * h } };
    }
    const ref = [4]i32{ a.x, a.y, a.x +| a.width, a.y +| a.height };
    const s = shape_mod.shapeIn(p.layout, box, so, .border_box, ref, ref) orelse return null;
    switch (s.kind) {
        .rect => {
            var radii: fx_mod.Corners = undefined;
            for (&radii, s.radii) |*r, given| r.* = .{ toPx(given[0]), toPx(given[1]) };
            const round = (fx_mod.Round{ .x = px(s.rect[0], gx), .y = px(s.rect[1], gy), .width = @max(0, toPx(s.rect[2] - s.rect[0])), .height = @max(0, toPx(s.rect[3] - s.rect[1])), .radii = radii }).fitted();
            return .{ .kind = .round, .round = round, .bounds = .{ round.x, round.y, round.width, round.height } };
        },
        .ellipse => {
            const cx = px(s.cx, gx);
            const cy = px(s.cy, gy);
            const rx = toPx(s.rx);
            const ry = toPx(s.ry);
            return .{ .kind = .ellipse, .cx = cx, .cy = cy, .rx = rx, .ry = ry, .bounds = .{ cx - rx, cy - ry, 2 * rx, 2 * ry } };
        },
        .polygon => {
            const start: u32 = @intCast(store.points.len);
            var lo = [2]f32{ 0, 0 };
            var hi = [2]f32{ 0, 0 };
            for (s.points, 0..) |q, k| {
                const at = [2]f32{ px(q[0], gx), px(q[1], gy) };
                try store.points.append(p.memory, at);
                lo = if (k == 0) at else .{ @min(lo[0], at[0]), @min(lo[1], at[1]) };
                hi = if (k == 0) at else .{ @max(hi[0], at[0]), @max(hi[1], at[1]) };
            }
            return .{ .kind = .polygon, .points = .{ start, @intCast(s.points.len) }, .evenodd = so.fill_rule == .evenodd, .bounds = .{ lo[0], lo[1], hi[0] - lo[0], hi[1] - lo[1] } };
        },
    }
}

/// The border side a border shape takes its stroke from, as Blink's
/// `RelevantSideForBorderShape`: the first of block-start,
/// inline-start, block-end and inline-end whose style is not `none`,
/// else block-start.
pub fn shapeSide(st: *const css.Style) usize {
    const t = st.text;
    const rtl = t.direction == .rtl;
    const order: [4]usize = switch (t.writing_mode) {
        .horizontal_tb => .{ top, if (rtl) right else left, bottom, if (rtl) left else right },
        .vertical_rl, .sideways_rl => .{ right, if (rtl) bottom else top, left, if (rtl) top else bottom },
        .vertical_lr => .{ left, if (rtl) bottom else top, right, if (rtl) top else bottom },
        .sideways_lr => .{ left, if (rtl) top else bottom, right, if (rtl) bottom else top },
    };
    for (order) |side| if (st.edges.border_style[side] != .none) return side;
    return order[0];
}

/// A border shape's regions (`fx.Region`): its first shape as it is,
/// and its second where it has one; the stroke the first is drawn
/// with where it has not, its width and colour those of the side
/// `shapeSide` names.
pub const ShapeSet = struct {
    base: fx_mod.Region,
    second: ?fx_mod.Region,
    stroke: f32,
    pen: u32,
    style: css.BorderStyle,

    /// Blink's `OuterPathWithOffset`: the outer edge grown by `e`.
    fn offset(set: ShapeSet, e: f32) fx_mod.Region {
        var r = set.base;
        r.extent = e + if (set.second == null) set.stroke / 2 else 0;
        return r;
    }

    /// The border's outer edge (Blink's `OuterPath`).
    pub fn outer(set: ShapeSet) fx_mod.Region {
        return set.offset(0);
    }

    /// Its inner edge (`InnerPath`).
    pub fn inner(set: ShapeSet) fx_mod.Region {
        if (set.second) |r| return r;
        var r = set.base;
        r.extent = -set.stroke / 2;
        return r;
    }
};

pub fn regionOf(so: css.ShapeOutside, shape: fx_mod.ClipShape, store: *const fx_mod.Store) fx_mod.Region {
    var r = fx_mod.Region{ .shape = shape };
    // Lines alone: miters as long as they come (Blink's
    // `kBorderShapePolygonMiterLimit`); a polygon rounded, round
    // joins.
    const straight = switch (shape.kind) {
        .polygon => true,
        .round => shape.round.isSquare(),
        .ellipse => false,
        .path => fx_mod.linesOnly(store.texts.items()[shape.text[0]..][0..shape.text[1]]),
    };
    if (straight) r.miter = 1e10;
    if (so.kind == .polygon and (so.lengths[0].px != 0 or so.lengths[0].percent != 0)) r.round_join = true;
    return r;
}

pub fn shapeSet(p: *Painter, store: *fx_mod.Store, box: *const Box, st: *const css.Style, bs: *const css.BorderShape, own: Area, gx: i32, gy: i32) Error!?ShapeSet {
    const first = bs.shapes[0].shape;
    const a0 = shapeArea(box, bs, 0, own);
    const s0 = try p.shapeClip(store, box, first, a0, gx, gy) orelse return null;
    var second: ?fx_mod.Region = null;
    if (bs.count == 2) {
        const so = bs.shapes[1].shape;
        const s1 = try p.shapeClip(store, box, so, shapeArea(box, bs, 1, own), gx, gy) orelse return null;
        second = regionOf(so, s1, store);
    }
    const side = shapeSide(st);
    return .{
        .base = regionOf(first, s0, store),
        .second = second,
        .stroke = @round(toPx(box.border[side])),
        .pen = borderPen(box, st, side),
        .style = st.edges.border_style[side],
    };
}

/// A region kept: its index in the store.
pub fn keepRegion(p: *Painter, store: *fx_mod.Store, r: fx_mod.Region) Error!u32 {
    try store.regions.append(p.memory, r);
    return @intCast(store.regions.len - 1);
}

/// What a border shape draws (`fx.Shaped`) as an item of `box`, its
/// regions from (`gx`, `gy`), as far as `reach` (from there, in
/// pixels: left, top, right, bottom) and the blur reach.
pub fn addShaped(p: *Painter, store: *fx_mod.Store, box: *const Box, sh: fx_mod.Shaped, reach: [4]f32, gx: i32, gy: i32) Error!void {
    var shaped = sh;
    const grow = fx_mod.blurReach(sh.blur) + 1;
    const lo = [2]f32{ @min(reach[0], reach[0] + sh.dx) - grow, @min(reach[1], reach[1] + sh.dy) - grow };
    const hi = [2]f32{ @max(reach[2], reach[2] + sh.dx) + grow, @max(reach[3], reach[3] + sh.dy) + grow };
    const l: i32 = @intFromFloat(@floor(std.math.clamp(lo[0], -1e5, 1e5)));
    const t: i32 = @intFromFloat(@floor(std.math.clamp(lo[1], -1e5, 1e5)));
    const r: i32 = @intFromFloat(@ceil(std.math.clamp(hi[0], -1e5, 1e5)));
    const b: i32 = @intFromFloat(@ceil(std.math.clamp(hi[1], -1e5, 1e5)));
    if (r <= l or b <= t) return;
    shaped.at = .{ @floatFromInt(-l), @floatFromInt(-t) };
    const index = try store.add(p.memory, .{ .shaped = shaped });
    try p.add(.{ .kind = .effect, .box = box, .x = gx +| l *| seam.unit, .y = gy +| t *| seam.unit, .width = (r - l) *| seam.unit, .height = (b - t) *| seam.unit, .effect = index, .ink = true });
}

/// A box with a border shape decorated (CSS Borders 4's 3.4, as
/// Chrome 159 paints it, Blink's `BorderShapePainter`): its shadows
/// outside along the outer edge, its background within it - within
/// the inner edge for `padding-box` and `content-box` -, its inset
/// shadows within the inner edge, and its border: the room between
/// its two shapes, or its one shape stroked as wide as its border.
/// Its corners' radii and shapes and its border image are not drawn.
pub fn shapedBox(p: *Painter, box: *const Box, st: *const css.Style, bs: *const css.BorderShape, own: Area, whole: Area) Error!void {
    const store = p.fx.?;
    const gx = fx_mod.pixels(own.x) * seam.unit;
    const gy = fx_mod.pixels(own.y) * seam.unit;
    const set = try p.shapeSet(store, box, st, bs, own, gx, gy) orelse return;
    const outer = set.outer();
    const inner = set.inner();
    const outer_at = try p.keepRegion(store, outer);
    const inner_at = try p.keepRegion(store, inner);
    // What its border draws: the room between its two shapes, or its
    // one stroked.
    var border: ?ShapedBorder = null;
    if (set.second != null) {
        border = .{ .shaped = .{ .plus = try p.keepRegion(store, set.base), .minus = inner_at, .pen = set.pen }, .reach = set.base.reach(), .gx = gx, .gy = gy };
    } else if (set.stroke > 0) {
        border = .{ .shaped = .{ .plus = try p.keepRegion(store, set.base), .stroke = set.stroke, .pen = set.pen }, .reach = outer.reach(), .gx = gx, .gy = gy };
    }
    // Its shadows outside, the last under the others.
    if (st.effects.box_shadows) |list| {
        var i = st.effects.box_shadow_count;
        while (i > 0) {
            i -= 1;
            const sd = list[i];
            if (sd.inset) continue;
            const colour = colourOf(st, sd.colour);
            if (colour >> 24 == 0) continue;
            const spread = set.offset(sd.spread);
            const at = try p.keepRegion(store, spread);
            try p.addShaped(store, box, .{ .plus = at, .outside = outer_at, .pen = colour, .blur = @max(0, sd.blur), .dx = sd.x, .dy = sd.y }, spread.reach(), gx, gy);
        }
    }
    // The background within its shape - its second where it has two
    // -, as Chrome 159 clips it, whatever its `background-clip`
    // names (Blink's background painting with
    // `BorderShapeRenderingAdjustments` off); a layer clipped to
    // the area its border draws (`border-area`) by that alone.
    if (p.canvas_from != box and hasBackground(st)) {
        const layers = @max(1, st.background.image_count);
        const clip = p.layerClip(st, null, layers - 1);
        const area = clip == .area or clip == .area_text;
        const edge = if (set.second) |r| r else set.base;
        if (!area) {
            try p.openPlainGroup(box, own, vector.BLEND_NORMAL);
            try p.addShaped(store, box, .{ .plus = try p.keepRegion(store, edge), .pen = 0xFF000000 }, edge.reach(), gx, gy);
            try p.openPlainGroup(box, own, vector.BLEND_SOURCE_IN);
        }
        const was_border = p.shaped_border;
        p.shaped_border = border;
        defer p.shaped_border = was_border;
        const was_bg = p.shaped_bg;
        p.shaped_bg = true;
        defer p.shaped_bg = was_bg;
        const was_paint = p.shaped_paint;
        p.shaped_paint = null;
        defer p.shaped_paint = was_paint;
        if (border) |b| if (area) {
            p.shaped_paint = unite(own, .{
                .x = gx +| seam.fromPx(@floor(b.reach[0])),
                .y = gy +| seam.fromPx(@floor(b.reach[1])),
                .width = seam.fromPx(@ceil(b.reach[2]) - @floor(b.reach[0])),
                .height = seam.fromPx(@ceil(b.reach[3]) - @floor(b.reach[1])),
            });
        };
        try p.background(box, st, own, all_sides, whole, null);
        if (!area) {
            try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
            try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
        }
    }
    // Its inset shadows within the inner edge: everything but that
    // edge grown in by the spread.
    if (st.effects.box_shadows) |list| {
        var i = st.effects.box_shadow_count;
        while (i > 0) {
            i -= 1;
            const sd = list[i];
            if (!sd.inset) continue;
            const colour = colourOf(st, sd.colour);
            if (colour >> 24 == 0) continue;
            var hole = inner;
            hole.extent -= sd.spread;
            const at = try p.keepRegion(store, hole);
            try p.addShaped(store, box, .{ .plus = at, .invert = true, .within = inner_at, .pen = colour, .blur = @max(0, sd.blur), .dx = sd.x, .dy = sd.y }, inner.reach(), gx, gy);
        }
    }
    // The border.
    const b = border orelse return;
    if (set.pen >> 24 == 0) return;
    try p.addShaped(store, box, b.shaped, b.reach, gx, gy);
}

/// What a box with a border shape cuts off what it holds at: the
/// inner edge of its border (`ShapeSet.inner`), as a link.
pub fn shapedClip(p: *Painter, box: *const Box, bs: *const css.BorderShape, x: i32, y: i32) Error!?Link {
    return shapeLink(p, box, bs, x, y, false);
}

/// What a box with a border shape cuts its background to, its second
/// shape where it has two, else its one (`shapedBox`), as a link: the
/// backgrounds of a table's parts behind a cell so cut (since
/// html.library 1.75).
fn backgroundShapeClip(p: *Painter, box: *const Box, bs: *const css.BorderShape, x: i32, y: i32) Error!?Link {
    return shapeLink(p, box, bs, x, y, true);
}

fn shapeLink(p: *Painter, box: *const Box, bs: *const css.BorderShape, x: i32, y: i32, background: bool) Error!?Link {
    const store = p.fx.?;
    const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
    const gx = fx_mod.pixels(x) * seam.unit;
    const gy = fx_mod.pixels(y) * seam.unit;
    const set = try p.shapeSet(store, box, box.style, bs, own, gx, gy) orelse return null;
    const clip = try fx_mod.regionClip(p.memory, store, if (!background) set.inner() else if (set.second) |r| r else set.base);
    const index = try store.add(p.memory, .{ .group = .{ .clip_path = clip } });
    const b = clip.bounds;
    const reach = unite(.{ .x = gx, .y = gy, .width = box.width, .height = box.height }, .{
        .x = gx +| seam.fromPx(@floor(@max(-1e5, b[0]))),
        .y = gy +| seam.fromPx(@floor(@max(-1e5, b[1]))),
        .width = seam.fromPx(@ceil(@min(1e5, b[2] + 1))),
        .height = seam.fromPx(@ceil(@min(1e5, b[3] + 1))),
    });
    return .{ .box = box, .kind = .shape, .area = reach, .effect = index };
}

/// A box's outline along its border shape (Blink's
/// `BorderShapePainter::PaintOutline`): the band from `offset` to
/// `offset` and its width out from the outer edge; for `double` its
/// outer third and its inner one (`PaintDoubleShapeBand`), where
/// they are a pixel wide.
pub fn shapedOutline(p: *Painter, o: Outline, bs: *const css.BorderShape, colour: u32, width: f32, offset: f32, double: bool) Error!void {
    const store = p.fx.?;
    const own = o.area;
    const gx = fx_mod.pixels(own.x) * seam.unit;
    const gy = fx_mod.pixels(own.y) * seam.unit;
    const set = try p.shapeSet(store, o.box, o.style, bs, own, gx, gy) orelse return;
    const w: i32 = @intFromFloat(width);
    // Blink's `BorderEdge::GetDoubleBorderStripeWidth`.
    const outer_stripe: f32 = @floatFromInt(@divTrunc(w, 3));
    const inner_stripe: f32 = @floatFromInt(@divTrunc(w * 2, 3));
    const bands: [2][2]f32 = .{ .{ offset + width, offset + width - outer_stripe }, .{ offset + width - inner_stripe, offset } };
    const two = double and outer_stripe > 0 and inner_stripe < width;
    for (if (two) bands[0..2] else &[1][2]f32{.{ offset + width, offset }}) |band| try p.shapedBand(o, set, band[0], band[1], colour);
}

/// The band of a border shape `set` between `far` and `near` out
/// from its outer edge, in `colour` (`focusRing`, since 1.73).
pub fn shapedBand(p: *Painter, o: Outline, set: ShapeSet, far: f32, near: f32, colour: u32) Error!void {
    const store = p.fx.?;
    const gx = fx_mod.pixels(o.area.x) * seam.unit;
    const gy = fx_mod.pixels(o.area.y) * seam.unit;
    const out = set.offset(far);
    const far_at = try p.keepRegion(store, out);
    const near_at = try p.keepRegion(store, set.offset(near));
    try p.addShaped(store, o.box, .{ .plus = far_at, .minus = near_at, .pen = colour }, out.reach(), gx, gy);
}

/// A box's border box with its corners rounded (CSS Backgrounds 3
/// §5): where it has radii, or for `always`; null where it has none,
/// or there are no effects. The corners of a part of an inline box
/// at the sides it lacks are square.
pub fn roundOf(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, always: bool) ?Rounded {
    if (p.fx == null or p.shaped_bg) return null;
    var radii: fx_mod.Corners = undefined;
    var any = false;
    // The two sides each corner is between.
    const at = [4][2]usize{ .{ top, left }, .{ top, right }, .{ bottom, right }, .{ bottom, left } };
    for (&st.edges.radius, at, 0..) |*r, between, i| {
        radii[i] = .{ 0, 0 };
        if (!sides[between[0]] or !sides[between[1]]) continue;
        // A corner with a radius of nothing either way is square
        // whatever the box's size.
        if (isNothing(r.horizontal) or isNothing(r.vertical)) continue;
        var across = toPx(p.layout.length(r.horizontal, own.width));
        var down = toPx(p.layout.length(r.vertical, own.height));
        if (across <= 0 or down <= 0) continue;
        // A permission element's corner not as round one way as the
        // other: at most a quarter of its width across, half its height
        // down, as Chrome 159 has it (`permission.zig`, since 1.77).
        if (!std.meta.eql(r.horizontal, r.vertical) and permission_mod.isElementBox(box)) {
            across = @min(across, toPx(p.layout.length(.{ .percent = 25 }, own.width)));
            down = @min(down, toPx(p.layout.length(.{ .percent = 50 }, own.height)));
        }
        radii[i] = .{ across, down };
        any = true;
    }
    if (!any and !always) return null;
    const l = fx_mod.pixels(own.x);
    const t = fx_mod.pixels(own.y);
    // Saturating, as the layout's sizes are.
    const w = fx_mod.pixels(own.x +| own.width) -| l;
    const h = fx_mod.pixels(own.y +| own.height) -| t;
    var out = Rounded{
        .left = l,
        .top = t,
        // Its corners' shapes where css.library keeps them (since
        // 1.73).
        .outer = (fx_mod.Round{ .x = 0, .y = 0, .width = @floatFromInt(@max(0, w)), .height = @floatFromInt(@max(0, h)), .radii = radii, .shape = if (p.layout.corner_shape) st.edges.corner_shape else .{ 1, 1, 1, 1 } }).fitted(),
        .border = .{ 0, 0, 0, 0 },
        .padding = .{ 0, 0, 0, 0 },
    };
    // The borders' and the paddings' widths as the squares of colour
    // put their edges.
    const near = [4]i32{ own.y, own.x +| own.width, own.y +| own.height, own.x };
    const inward = [4]i32{ 1, -1, -1, 1 };
    for (0..4) |side| {
        if (!sides[side]) continue;
        const b = box.border[side];
        const pad = box.padding[side];
        const edge = fx_mod.pixels(near[side]);
        const border_edge = fx_mod.pixels(near[side] +| inward[side] *| b);
        const padding_edge = fx_mod.pixels(near[side] +| inward[side] *| (b +| pad));
        out.border[side] = @floatFromInt(@abs(border_edge -| edge));
        out.padding[side] = @floatFromInt(@abs(padding_edge -| border_edge));
    }
    return out;
}

/// A rounded box filled, less `hole` where there is one: each side in
/// its own colour of `colours`, top, right, bottom, left.
pub fn roundFill(p: *Painter, box: *const Box, r: Rounded, shape: fx_mod.Round, hole: ?fx_mod.Round, colours: [4]u32, strokes: [4]fx_mod.Stroke) Error!void {
    return p.addRoundFill(box, r, .{ .outer = shape, .inner = hole, .colours = colours, .strokes = strokes });
}

/// A rounded fill as `roundFill` adds one, as it is given.
pub fn addRoundFill(p: *Painter, box: *const Box, r: Rounded, f: fx_mod.RoundFill) Error!void {
    const store = p.fx orelse return;
    const seen = for (f.colours) |c| {
        if (c >> 24 != 0) break true;
    } else false;
    if (!seen or f.outer.width <= 0 or f.outer.height <= 0) return;
    const index = try store.add(p.memory, .{ .round = f });
    try p.add(.{
        .kind = .effect,
        .box = box,
        // Saturating, as the layout's sizes are.
        .x = r.left *| seam.unit,
        .y = r.top *| seam.unit,
        .width = @as(i32, @intFromFloat(r.outer.width)) *| seam.unit,
        .height = @as(i32, @intFromFloat(r.outer.height)) *| seam.unit,
        .effect = index,
    });
}

/// A box's borders, rounded or as Blink draws them: the ring between
/// its border box and its padding box, each side in its colour
/// (`borderPen`) and style, as Blink's border painter draws them
/// (`fx.drawBorder`, since 1.55).
pub fn roundBorders(p: *Painter, box: *const Box, st: *const css.Style, r: Rounded) Error!void {
    if (r.border[0] == 0 and r.border[1] == 0 and r.border[2] == 0 and r.border[3] == 0) return;
    const e = st.edges;
    var colours: [4]u32 = undefined;
    var strokes: [4]fx_mod.Stroke = undefined;
    for (&colours, &strokes, 0..) |*c, *k, side| {
        c.* = if (r.border[side] == 0) 0 else if (p.border_mask) 0xFF000000 else borderPen(box, st, side);
        k.* = lineStroke(e.border_style[side]);
    }
    try p.addRoundFill(box, r, .{ .outer = r.outer, .inner = r.of(.padding_box), .colours = colours, .strokes = strokes, .border = true });
}

/// A box's shadows (`box-shadow`), those `inset` or those not: the
/// first listed on top.
pub fn boxShadows(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, inset: bool) Error!void {
    const store = p.fx orelse return;
    const list = st.effects.box_shadows orelse return;
    const r = p.roundOf(box, st, own, sides, true) orelse return;
    var i = st.effects.box_shadow_count;
    while (i > 0) {
        i -= 1;
        const s = list[i];
        if (s.inset != inset) continue;
        const colour = colourOf(st, s.colour);
        if (colour >> 24 == 0) continue;
        const shape = if (inset) r.of(.padding_box) else r.outer;
        // An empty box's outer shadow drawn as far as it spreads (since
        // 1.76), as Chrome 159 draws it.
        const swell: f32 = if (inset) 0 else 2 * @max(0, s.spread);
        if (shape.width < 0 or shape.height < 0 or shape.width + swell <= 0 or shape.height + swell <= 0) continue;
        // Where it may draw, from the border box's corner: inside
        // the padding box, or as far as the shadow's blur reaches.
        var ink = [4]f32{ shape.x, shape.y, shape.x + shape.width, shape.y + shape.height };
        if (!inset) {
            const reach = fx_mod.blurReach(@max(0, s.blur)) + @max(0, s.spread) + 1;
            ink = .{
                @min(ink[0], ink[0] + s.x - reach),
                @min(ink[1], ink[1] + s.y - reach),
                @max(ink[2], ink[2] + s.x + reach),
                @max(ink[3], ink[3] + s.y + reach),
            };
        }
        const l: i32 = @intFromFloat(@floor(std.math.clamp(ink[0], -1e6, 1e6)));
        const t: i32 = @intFromFloat(@floor(std.math.clamp(ink[1], -1e6, 1e6)));
        const w: i32 = @as(i32, @intFromFloat(@ceil(std.math.clamp(ink[2], -1e6, 1e6)))) - l;
        const h: i32 = @as(i32, @intFromFloat(@ceil(std.math.clamp(ink[3], -1e6, 1e6)))) - t;
        const index = try store.add(p.memory, .{ .shadow = .{
            .box = shape.moved(@floatFromInt(-l), @floatFromInt(-t)),
            .inset = inset,
            .x = s.x,
            .y = s.y,
            .blur = @max(0, s.blur),
            .spread = s.spread,
            .colour = colour,
        } });
        try p.add(.{
            .kind = .effect,
            .box = box,
            // Saturating, as the layout's sizes are.
            .x = (r.left +| l) *| seam.unit,
            .y = (r.top +| t) *| seam.unit,
            .width = w *| seam.unit,
            .height = h *| seam.unit,
            .effect = index,
            .ink = true,
        });
    }
}

/// A table box (CSS 2's 17.5.1): its background and borders; then,
/// cell by cell, the backgrounds of its column group, its column,
/// its row group and its row behind it, and its own background and
/// borders; the backgrounds and borders of the blocks in the cells;
/// the collapsed borders over them all; then the rest of the cells'
/// content (Blink's order).
pub fn table(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    try p.tableBackground(box, x, y);
    try p.cellContent(box, x, y, .inlines);
}

/// What a table paints with the backgrounds of the blocks in the
/// flow (`table`): its background and borders, its parts' and cells'
/// backgrounds, the blocks' in its cells, its collapsed borders.
pub fn tableBackground(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    const g = box.grid orelse return;
    if (!box.flags.anonymous and !box.flags.hidden) {
        const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
        if (g.collapsed) {
            try p.background(box, box.style, own, all_sides, own, null);
        } else {
            try p.borders(box, box.style, x, y, box.width, box.height, all_sides, own);
        }
    }
    var group = box.first;
    while (group) |gb| : (group = gb.next) {
        if (gb.part != .row_group) continue;
        const ga = Area{ .x = x +| gb.x, .y = y +| gb.y, .width = gb.width, .height = gb.height };
        // A row group's and a row's outlines, over the content of the
        // stacking context, as a cell's are (since html.library 1.75).
        if (!isLayer(gb)) try partOutline(p, gb, ga);
        var row = gb.first;
        while (row) |rb| : (row = rb.next) {
            const ra = Area{ .x = ga.x + rb.x, .y = ga.y + rb.y, .width = rb.width, .height = rb.height };
            if (!isLayer(gb) and !isLayer(rb)) try partOutline(p, rb, ra);
            var cell = rb.first;
            while (cell) |cb| : (cell = cb.next) {
                if (cb.cell.gone) continue;
                const ca = Area{ .x = ra.x + cb.x, .y = ra.y + cb.y, .width = cb.width, .height = cb.height };
                // Of a row group, a row or a cell positioned or making a
                // stacking context, what is behind it: it paints its own
                // as a layer (`tablePart`, since 1.75).
                const upto = (layerLevel(gb, rb, cb, .columns) orelse Level.content).before();
                try cellBackgroundsOf(p, g, x, y, gb, ga, rb, ra, cb, ca, .columns, upto);
            }
        }
    }
    try p.cellContent(box, x, y, .blocks);
    // A table not shown shows none of its collapsed borders.
    if (g.collapsed and !box.flags.hidden) try p.collapsedBorders(box, g, x, y);
}

/// A table's header or footer row group shown again where the columns
/// of a multi-column container break the table (`box.Repeat`; since
/// 1.74): what `tableBackground` and `cellContent` paint of it, for
/// `backgrounds` its parts' and cells' backgrounds and the blocks' in its
/// cells, else the rest of what its cells hold - the table's own
/// background and borders, and its collapsed borders, not again. The
/// table's border box at (`x`, `y`), as moved for it.
pub fn repeatedGroup(p: *Painter, box: *const Box, group: *const Box, x: i32, y: i32, backgrounds: bool) Error!void {
    const g = box.grid orelse return;
    const gb = group;
    const ga = Area{ .x = x +| gb.x, .y = y +| gb.y, .width = gb.width, .height = gb.height };
    var row = gb.first;
    while (row) |rb| : (row = rb.next) {
        const ra = Area{ .x = ga.x + rb.x, .y = ga.y + rb.y, .width = rb.width, .height = rb.height };
        var cell = rb.first;
        while (cell) |cb| : (cell = cb.next) {
            if (cb.cell.gone) continue;
            if (backgrounds) {
                const ca = Area{ .x = ra.x + cb.x, .y = ra.y + cb.y, .width = cb.width, .height = cb.height };
                const upto = (layerLevel(gb, rb, cb, .columns) orelse Level.content).before();
                try cellBackgroundsOf(p, g, x, y, gb, ga, rb, ra, cb, ca, .columns, upto);
            }
        }
    }
    row = gb.first;
    while (row) |rb| : (row = rb.next) {
        var cell = rb.first;
        while (cell) |cb| : (cell = cb.next) {
            if (cb.cell.gone or layerLevel(gb, rb, cb, .columns) != null) continue;
            const cx = x +| gb.x +| rb.x +| cb.x;
            const cy = y +| gb.y +| rb.y +| cb.y;
            if (cb.cell.clipped) try p.pushClip(cb, .{ .x = cx, .y = cy, .width = cb.width, .height = cb.height });
            const opened = try p.openLinksOf(cb, cx, cy);
            if (backgrounds) {
                try p.blocks(cb, cx, cy);
            } else {
                try p.floatsOf(cb, cx, cy);
                try p.inlines(cb, cx, cy);
            }
            try p.closeLinks(opened);
            if (!backgrounds) try p.bars(cb, cx, cy);
            if (cb.cell.clipped) try p.popClip(cb);
        }
    }
}

/// The backgrounds and borders of the blocks in a table's cells, or
/// the rest of what is in them - without their floats, `foreground`,
/// where the stacking context the table is painted in the phases of
/// paints them (since 1.56) -; a cell over collapsed rows or columns
/// cut to what is left of it.
pub fn cellContent(p: *Painter, box: *const Box, x: i32, y: i32, phase: enum { blocks, inlines, foreground }) Error!void {
    var group = box.first;
    while (group) |gb| : (group = gb.next) {
        if (gb.part != .row_group) continue;
        var row = gb.first;
        while (row) |rb| : (row = rb.next) {
            var cell = rb.first;
            while (cell) |cb| : (cell = cb.next) {
                // One positioned, or in a row or row group positioned,
                // paints what is in it as a layer of its own.
                if (cb.cell.gone or layerLevel(gb, rb, cb, .columns) != null) continue;
                const cx = x +| gb.x +| rb.x +| cb.x;
                const cy = y +| gb.y +| rb.y +| cb.y;
                if (cb.cell.clipped) try p.pushClip(cb, .{ .x = cx, .y = cy, .width = cb.width, .height = cb.height });
                // Within its clip, scrolled where it scrolls.
                const opened = try p.openLinksOf(cb, cx, cy);
                switch (phase) {
                    .blocks => try p.blocks(cb, cx, cy),
                    .inlines => {
                        try p.floatsOf(cb, cx, cy);
                        try p.inlines(cb, cx, cy);
                    },
                    .foreground => try p.inlines(cb, cx, cy),
                }
                try p.closeLinks(opened);
                if (phase != .blocks) try p.bars(cb, cx, cy);
                if (cb.cell.clipped) try p.popClip(cb);
            }
        }
    }
}

/// A table's row group, row or cell positioned or making a stacking
/// context, `part` with its border box at (`x`, `y`), painted as a layer
/// of its own (as Blink's self-painting table parts): for each cell in
/// it, the backgrounds of its row group, its row and the cell from its
/// own level in, and its own background and borders - those of a part
/// in it that is a layer itself left to that one -, then what is in the
/// cells: the backgrounds of their blocks, their floats, their lines.
pub fn tablePart(p: *Painter, part: *const Box, x: i32, y: i32) Error!void {
    const level: Level = switch (part.part) {
        .row_group => .group,
        .row => .row,
        else => .cell,
    };
    // The table, and its border box's top left.
    var tx = x -| part.x;
    var ty = y -| part.y;
    var table_box: ?*const Box = part.parent;
    while (table_box) |t| : (table_box = t.parent) {
        if (t.part == .table) break;
        tx -|= t.x;
        ty -|= t.y;
    }
    const t = table_box orelse return;
    const g = t.grid orelse return;
    if (level != .cell) try partOutline(p, part, .{ .x = x, .y = y, .width = part.width, .height = part.height });
    var group = t.first;
    while (group) |gb| : (group = gb.next) {
        if (gb.part != .row_group) continue;
        if (level == .group and gb != part) continue;
        const ga = Area{ .x = tx +| gb.x, .y = ty +| gb.y, .width = gb.width, .height = gb.height };
        var row = gb.first;
        while (row) |rb| : (row = rb.next) {
            if (level == .row and rb != part) continue;
            const ra = Area{ .x = ga.x + rb.x, .y = ga.y + rb.y, .width = rb.width, .height = rb.height };
            var cell = rb.first;
            while (cell) |cb| : (cell = cb.next) {
                if (level == .cell and cb != part) continue;
                if (cb.cell.gone) continue;
                // Collapsed, within each cell's padding box: the table's
                // borders, painted where they are before, not covered,
                // as Chrome 159 leaves them (collapsed-border-positioned-
                // tr-td).
                const whole_cell = Area{ .x = ra.x + cb.x, .y = ra.y + cb.y, .width = cb.width, .height = cb.height };
                const ca = if (g.collapsed) whole_cell.inner(cb, all_sides, .padding_box) else whole_cell;
                const upto = (layerLevel(gb, rb, cb, level) orelse Level.content).before();
                try cellBackgroundsOf(p, g, tx, ty, gb, ga, rb, ra, cb, ca, level, upto);
            }
        }
    }
    for ([_]bool{ true, false }) |backgrounds| {
        group = t.first;
        while (group) |gb| : (group = gb.next) {
            if (gb.part != .row_group) continue;
            if (level == .group and gb != part) continue;
            var row = gb.first;
            while (row) |rb| : (row = rb.next) {
                if (level == .row and rb != part) continue;
                var cell = rb.first;
                while (cell) |cb| : (cell = cb.next) {
                    if (level == .cell and cb != part) continue;
                    if (cb.cell.gone or layerLevel(gb, rb, cb, level) != null) continue;
                    const cx = tx +| gb.x +| rb.x +| cb.x;
                    const cy = ty +| gb.y +| rb.y +| cb.y;
                    if (cb.cell.clipped) try p.pushClip(cb, .{ .x = cx, .y = cy, .width = cb.width, .height = cb.height });
                    const opened = try p.openLinksOf(cb, cx, cy);
                    if (backgrounds) {
                        try p.blocks(cb, cx, cy);
                    } else {
                        try p.floatsOf(cb, cx, cy);
                        try p.inlines(cb, cx, cy);
                        try p.bars(cb, cx, cy);
                    }
                    try p.closeLinks(opened);
                    if (cb.cell.clipped) try p.popClip(cb);
                }
            }
        }
    }
}

/// A row group's or a row's outline, its border box `area`, where it
/// has one shown.
fn partOutline(p: *Painter, part: *const Box, area: Area) Error!void {
    if (p.coverage != null or part.flags.anonymous or part.flags.hidden) return;
    if (part.style.effects.outline_style == .none) return;
    try p.outlineOf(part, part.style, area);
}

/// What is drawn behind a cell's content: the backgrounds of its
/// column group, column, row group and row within it, then its own
/// background and borders. Nothing for an empty cell whose
/// `empty-cells` hides it, borders separated.
pub fn cellBackgrounds(p: *Painter, table_box: *const Box, g: *const box_mod.Grid, tx: i32, ty: i32, gb: *const Box, ga: Area, rb: *const Box, ra: Area, cell: *const Box, ca: Area) Error!void {
    _ = table_box;
    return cellBackgroundsOf(p, g, tx, ty, gb, ga, rb, ra, cell, ca, .columns, .cell);
}

/// The levels of what a table paints behind a cell's content, outer to
/// inner: its columns' backgrounds, its row group's, its row's, the
/// cell's own background and borders - and then what is in it.
pub const Level = enum(u8) {
    columns,
    group,
    row,
    cell,
    content,

    fn before(l: Level) Level {
        return @enumFromInt(@intFromEnum(l) -| 1);
    }
};

/// The outermost of a cell's row group, row and the cell itself, inside
/// level `inside`, that paints as a layer of its own: one positioned or
/// making a stacking context.
pub fn layerLevel(gb: *const Box, rb: *const Box, cb: *const Box, inside: Level) ?Level {
    if (@intFromEnum(inside) < @intFromEnum(Level.group) and isLayer(gb)) return .group;
    if (@intFromEnum(inside) < @intFromEnum(Level.row) and isLayer(rb)) return .row;
    if (@intFromEnum(inside) < @intFromEnum(Level.cell) and isLayer(cb)) return .cell;
    return null;
}

/// `cellBackgrounds` from level `from` to level `to`.
fn cellBackgroundsOf(p: *Painter, g: *const box_mod.Grid, tx: i32, ty: i32, gb: *const Box, ga: Area, rb: *const Box, ra: Area, cell: *const Box, ca: Area, from: Level, to: Level) Error!void {
    if (@intFromEnum(to) < @intFromEnum(from)) return;
    if (!g.collapsed and cell.style.layout.empty_cells == .hide and emptyCell(cell)) return;
    const has = struct {
        fn of(f: Level, t: Level, l: Level) bool {
            return @intFromEnum(f) <= @intFromEnum(l) and @intFromEnum(l) <= @intFromEnum(t);
        }
    }.of;
    // The parts' backgrounds behind a cell of a border shape cut to
    // that shape's inner edge, as Chrome 159 cuts them
    // (clip-border-shape-table-part-background; since html.library 1.75).
    const shape_link: ?Link = if (@intFromEnum(from) < @intFromEnum(Level.cell) and p.coverage == null and !cell.flags.anonymous)
        (if (p.borderShapeOf(cell, cell.style)) |bs| try backgroundShapeClip(p, cell, bs, ca.x, ca.y) else null)
    else
        null;
    if (shape_link) |link| try p.openLink(link);
    const c = cell.cell.column;
    if (has(from, to, .columns) and c < g.column_box.len) {
        if (g.column_group[c]) |cg| {
            const area = Area{ .x = tx + cg.x, .y = ty + cg.y, .width = cg.width, .height = cg.height };
            try p.behind(cg, area, ca);
            if (g.column_box[c]) |col| {
                if (col.parent == cg) try p.behind(col, .{ .x = area.x + col.x, .y = area.y + col.y, .width = col.width, .height = col.height }, ca);
            }
        } else if (g.column_box[c]) |col| {
            try p.behind(col, .{ .x = tx + col.x, .y = ty + col.y, .width = col.width, .height = col.height }, ca);
        }
    }
    if (has(from, to, .group)) try p.behind(gb, ga, ca);
    if (has(from, to, .row)) try p.behind(rb, ra, ca);
    if (shape_link) |link| try p.closeLink(link);
    if (!has(from, to, .cell)) return;
    if (cell.flags.anonymous or cell.flags.hidden) return;
    // Its outline, over its stacking context's content (since 1.56).
    if (p.coverage == null) try p.outlineOf(cell, cell.style, ca);
    // Its shadows (since html.library 1.75): those outside under its
    // background, those inset over it and under its borders, from the
    // inner edge of its borders - a collapsed border's half, which its
    // box has (CSS Backgrounds 3 §7.1, css-tables' box-shadow-001).
    const shadows = p.fx != null and p.coverage == null and cell.style.effects.box_shadow_count > 0;
    if (shadows) try p.boxShadows(cell, cell.style, ca, all_sides, false);
    if (g.collapsed) {
        if (p.canvas_from != cell) try p.background(cell, cell.style, ca, all_sides, ca, null);
        if (shadows) try p.boxShadows(cell, cell.style, ca, all_sides, true);
    } else if (shadows) {
        if (p.canvas_from != cell) try p.background(cell, cell.style, ca, all_sides, ca, null);
        try p.boxShadows(cell, cell.style, ca, all_sides, true);
        try p.borderLines(cell, cell.style, ca, all_sides, ca);
    } else {
        try p.borders(cell, cell.style, ca.x, ca.y, ca.width, ca.height, all_sides, ca);
    }
}

/// The background of a part of a table, `whole` its own area, drawn
/// within a cell's.
pub fn behind(p: *Painter, part: *const Box, whole: Area, cell: Area) Error!void {
    if (part.flags.anonymous or part.flags.hidden) return;
    if (!hasBackground(part.style)) return;
    try p.background(part, part.style, cell, all_sides, whole, null);
}

/// A box's background and its borders, as `decorate` draws them, for
/// the parts of a table it passes over.
pub fn borders(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: Area) Error!void {
    if (p.coverage != null) return;
    const own = Area{ .x = x, .y = y, .width = w, .height = h };
    if (p.canvas_from != box) try p.background(box, st, own, sides, whole, null);
    // Its border lines as any box's are drawn (since 1.55: its
    // styles, its corners rounded).
    try p.borderLines(box, st, own, sides, whole);
}

/// A box's `border-image` (CSS Backgrounds 3 §6), drawn in place of
/// its borders: its picture or gradient cut in nine by
/// `border-image-slice`, the corners and sides laid in the widths
/// `border-image-width` gives round its border box grown by
/// `border-image-outset`, the sides - and the middle, for `fill` -
/// stretched, repeated, rounded or spaced as `border-image-repeat`
/// says. A part of an inline box draws its share of the whole's
/// (`whole`, `box-decoration-break: slice`). False where it has
/// none, or its picture cannot be had: its borders are drawn then.
pub fn borderImage(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, whole: Area) Error!bool {
    const bi = &st.effects.border_image;
    // `image-set()`'s choice, at its density.
    const chosen = sources.ofImageSet(bi.source) orelse return false;
    const image = chosen.image;
    var had: ?*const pictures_mod.Picture = null;
    var g: ?*const css.Gradient = null;
    switch (image.kind) {
        .url => {
            const pictures = p.pictures orelse return false;
            const address = mem.span(image.url orelse return false);
            if (address.len == 0) return false;
            const sheet: ?[]const u8 = if (image.base) |b| mem.span(b) else null;
            // As in a dark colour scheme where its used one is (1.74).
            had = try pictures.findSchemed(address, sheet, paint_widgets.usedDark(st, p.dark)) orelse return false;
        },
        .gradient => {
            if (p.fx == null) return false;
            g = image.gradient orelse return false;
        },
        else => return false,
    }
    // The area: the border box, all of it for a part of an inline
    // box, grown by the outsets - numbers of the border's widths, or
    // lengths.
    const b = box.border;
    var grow: [4]i32 = undefined;
    for (0..4) |i| {
        const o = bi.outset[i];
        grow[i] = if (o.length) seam.fromPx(o.value) else scaled(b[i], o.value);
    }
    const area = Area{
        .x = whole.x - grow[left],
        .y = whole.y - grow[top],
        .width = whole.width + grow[left] + grow[right],
        .height = whole.height + grow[top] + grow[bottom],
    };
    if (area.width <= 0 or area.height <= 0) return true;
    // What is drawn of it: the part's own box, grown at the sides it
    // has.
    const shown = Area{
        .x = if (sides[left]) own.x - grow[left] else own.x,
        .y = if (sides[top]) own.y - grow[top] else own.y,
        .width = own.width + (if (sides[left]) grow[left] else 0) + (if (sides[right]) grow[right] else 0),
        .height = own.height + (if (sides[top]) grow[top] else 0) + (if (sides[bottom]) grow[bottom] else 0),
    };
    // The picture's size, its natural one; a gradient's the area's.
    const as_file = st.effects.image_orientation_none;
    var size = [2]i32{ area.width, area.height };
    if (had) |h| size = pictures_mod.concrete(h.naturalAt(as_file, chosen.density / box.zoom), null, null, size);
    // The slices, in the picture's pixels (64ths), none past its side.
    var slice: [4]i32 = undefined;
    for (0..4) |i| {
        const side = if (i == top or i == bottom) size[1] else size[0];
        const s = bi.slice[i];
        const v = if (s.percent) scaled(side, s.value / 100) else seam.fromPx(s.value);
        slice[i] = std.math.clamp(v, 0, side);
    }
    // The widths: numbers of the border's, lengths, shares of the
    // area, or the slice's own size (`auto`; a gradient's too, cut
    // from it at the area's size, as the browsers cut it).
    var width: [4]i32 = undefined;
    for (0..4) |i| {
        const wi = bi.width[i];
        const side = if (i == top or i == bottom) area.height else area.width;
        width[i] = @max(0, switch (wi.kind) {
            .number => scaled(b[i], wi.number),
            .length_percentage => p.layout.length(wi.value, side),
            .auto => slice[i],
        });
    }
    // All scaled down alike where two opposite ones would overlap.
    const across_sum = width[left] + width[right];
    const down_sum = width[top] + width[bottom];
    var f: f64 = 1;
    if (across_sum > area.width) f = @min(f, @as(f64, @floatFromInt(area.width)) / @as(f64, @floatFromInt(across_sum)));
    if (down_sum > area.height) f = @min(f, @as(f64, @floatFromInt(area.height)) / @as(f64, @floatFromInt(down_sum)));
    if (f < 1) {
        for (&width) |*w| w.* = scaled(w.*, f);
    }
    // The nine parts' edges, in the area and in the picture.
    const xs = [4]i32{ area.x, area.x + width[left], area.x + area.width - width[right], area.x + area.width };
    const ys = [4]i32{ area.y, area.y + width[top], area.y + area.height - width[bottom], area.y + area.height };
    const sx = [4]i32{ 0, slice[left], size[0] - slice[right], size[0] };
    const sy = [4]i32{ 0, slice[top], size[1] - slice[bottom], size[1] };
    // How the sides' copies are scaled across them: the middle by
    // the top's and the left's, or the bottom's and the right's where
    // those have none, or not at all.
    const middle_x = factorOf(width[top], slice[top]) orelse factorOf(width[bottom], slice[bottom]) orelse 1;
    const middle_y = factorOf(width[left], slice[left]) orelse factorOf(width[right], slice[right]) orelse 1;
    var resolved: ?fx_mod.Gradient = null;
    if (g) |source| resolved = try fx_mod.resolveGradient(p.memory, p.fx.?, source, toPx(size[0]), toPx(size[1]), Lengths{ .layout = p.layout });
    for (0..3) |row| {
        for (0..3) |column| {
            if (row == 1 and column == 1 and !bi.fill) continue;
            const into = Area{ .x = xs[column], .y = ys[row], .width = xs[column + 1] - xs[column], .height = ys[row + 1] - ys[row] };
            const from = [4]i32{ sx[column], sy[row], sx[column + 1], sy[row + 1] };
            if (into.width <= 0 or into.height <= 0 or from[2] <= from[0] or from[3] <= from[1]) continue;
            const from_w: f64 = @floatFromInt(from[2] - from[0]);
            const from_h: f64 = @floatFromInt(from[3] - from[1]);
            // A copy's size before it is repeated: a corner fills its
            // part; a side keeps the slice's shape at the side's
            // width; the middle is scaled as the sides are.
            var copy_w = into.width;
            var copy_h = into.height;
            if (column == 1 and row != 1) copy_w = scaled(from[2] - from[0], @as(f64, @floatFromInt(into.height)) / from_h);
            if (row == 1 and column != 1) copy_h = scaled(from[3] - from[1], @as(f64, @floatFromInt(into.width)) / from_w);
            if (row == 1 and column == 1) {
                copy_w = scaled(from[2] - from[0], middle_x);
                copy_h = scaled(from[3] - from[1], middle_y);
            }
            const across = if (column == 1) laidAlong(bi.repeat[0], into.x, into.width, copy_w) else Laid{ .start = into.x, .size = into.width };
            const down = if (row == 1) laidAlong(bi.repeat[1], into.y, into.height, copy_h) else Laid{ .start = into.y, .size = into.height };
            if (across.size <= 0 or down.size <= 0) continue;
            const clip = into.meet(shown) orelse continue;
            if (had) |h| {
                const w: f32 = @floatFromInt(size[0]);
                const ht: f32 = @floatFromInt(size[1]);
                try p.add(.{
                    .kind = .tiles,
                    .box = box,
                    .x = clip.x,
                    .y = clip.y,
                    .width = clip.width,
                    .height = clip.height,
                    .picture = if (p.pictures) |pictures| pictures.in(h, size[0], size[1]) else h.handle,
                    .smooth = smoothOf(st),
                    .turn = h.turnAs(as_file),
                    .tile = .{ .x = across.start, .y = down.start, .width = across.size, .height = down.size, .step_x = across.step, .step_y = down.step },
                    .source = .{ @as(f32, @floatFromInt(from[0])) / w, @as(f32, @floatFromInt(from[1])) / ht, @as(f32, @floatFromInt(from[2])) / w, @as(f32, @floatFromInt(from[3])) / ht },
                });
            } else if (resolved) |made| {
                const l = fx_mod.pixels(clip.x);
                const t = fx_mod.pixels(clip.y);
                const r = fx_mod.pixels(clip.x + clip.width);
                const bt = fx_mod.pixels(clip.y + clip.height);
                if (r <= l or bt <= t) continue;
                const index = try p.fx.?.add(p.memory, .{ .tiles = .{
                    .gradient = made,
                    .x = toPx(across.start) - @as(f32, @floatFromInt(l)),
                    .y = toPx(down.start) - @as(f32, @floatFromInt(t)),
                    .width = toPx(across.size),
                    .height = toPx(down.size),
                    .step_x = toPx(across.step),
                    .step_y = toPx(down.step),
                    .source = .{ toPx(from[0]), toPx(from[1]), toPx(from[2]), toPx(from[3]) },
                } });
                try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (bt - t) * seam.unit, .effect = index });
            }
        }
    }
    return true;
}

/// A table's collapsed borders (CSS 2's 17.6.2), each edge on its
/// line of the grid in bands across it as Blink draws the top side of
/// a border where it runs across and the left side where it runs down
/// (`sideRule`), as Blink paints them (since 1.55): over the square
/// the edges that meet at a joint make there where none of them beats
/// it - wider, of a style that wins, or from a box that came first as
/// they were collapsed (`Border.order`) -, else up to that square; in
/// the order Blink paints them.
///
/// A table the columns break between two rows (`columns.zig`) is
/// painted in its pieces, as Chrome 158 paints a table's fragments
/// (Blink's `TablePainter::PaintCollapsedBorders`; since 1.57): the
/// edge across where it breaks drawn twice, its half above its line
/// at the foot of the piece above and its half below at the top of
/// the piece below - each a pixel at least -, the edges down each
/// piece's rows ending there, no edge beyond the break meeting them.
pub fn collapsedBorders(p: *Painter, box: *const Box, g: *const box_mod.Grid, x: i32, y: i32) Error!void {
    const cols = g.columns;
    const rows = g.rows;
    if (cols == 0 or rows == 0) return;
    if (g.across.len != (rows + 1) * cols or g.down.len != rows * (cols + 1)) return;
    var grid_lines = GridLines.of(box, g);
    // In the order Blink paints them: row by row, each
    // column's edge down before its edge across, the row's last edge
    // down after them; the edges across the table's foot last - in
    // that order already, not sorted, nothing held for it as a page
    // is painted. Piece by piece where the columns break it.
    var first: u32 = 0;
    while (first < rows) {
        var end: u32 = first + 1;
        while (end < rows and !grid_lines.parted(end)) end += 1;
        grid_lines.start = first;
        grid_lines.end = end;
        var r = first;
        while (r <= end) : (r += 1) {
            for (0..cols + 1) |c| {
                if (r < end) try p.collapsedDown(box, g, grid_lines, r, @intCast(c), x, y);
                if (c < cols) try p.collapsedAcross(box, g, grid_lines, r, @intCast(c), x, y);
            }
        }
        first = end;
    }
}

/// A table's collapsed edge across on line `r`, in column `c`
/// (`collapsedBorders`).
pub fn collapsedAcross(p: *Painter, box: *const Box, g: *const box_mod.Grid, grid_lines: GridLines, r: u32, c: u32, x: i32, y: i32) Error!void {
    const e = g.across[r * g.columns + c];
    if (e.width <= 0) return;
    const ly = grid_lines.y(r);
    const ends = [2]u32{ c, c + 1 };
    var span: [2]i32 = undefined;
    for (ends, &span) |at, *v| v.* = grid_lines.x(at);
    // Its ends, left and right.
    const low: usize = if (span[0] <= span[1]) 0 else 1;
    const j0 = grid_lines.joint(g, r, ends[low]);
    const j1 = grid_lines.joint(g, r, ends[1 - low]);
    const x0 = if (grid_lines.covers(r, ends[low], e)) j0.x0 else j0.x1;
    const x1 = if (grid_lines.covers(r, ends[1 - low], e)) j1.x1 else j1.x0;
    if (x1 <= x0) return;
    // Where a break parts it, its half on this side of its line, as
    // Blink snaps that to the pixels: from the pixel its start
    // rounds to, as many as its end rounds to past it, one at least
    // (`SnapSizeToPixel`).
    const side = grid_lines.boundary(r);
    if (side == .hidden) return;
    if (side != .none) {
        const u = seam.unit;
        const half = @divTrunc(e.width, 2);
        const from = if (side == .start) y +| ly else y +| ly -| half;
        const at = snapped(from);
        const frac = from -| @divFloor(from, u) *| u;
        const size = @max(u, snapped(frac +| half) -| snapped(frac));
        return p.sideRule(box, x +| x0, at, x1 -| x0, size, e.colour, ruleStroke(e.style), false);
    }
    try p.sideRule(box, x +| x0, y +| ly -| grid_lines.beforeY(e.width), x1 -| x0, e.width, e.colour, ruleStroke(e.style), false);
}

/// A table's collapsed edge down on line `c`, in row `r`
/// (`collapsedBorders`).
pub fn collapsedDown(p: *Painter, box: *const Box, g: *const box_mod.Grid, grid_lines: GridLines, r: u32, c: u32, x: i32, y: i32) Error!void {
    const e = g.down[r * (g.columns + 1) + c];
    if (e.width <= 0) return;
    const lx = grid_lines.x(c);
    const ends = [2]u32{ r, r + 1 };
    var span: [2]i32 = undefined;
    for (ends, &span) |at, *v| v.* = grid_lines.y(at);
    const low: usize = if (span[0] <= span[1]) 0 else 1;
    const j0 = grid_lines.joint(g, ends[low], c);
    const j1 = grid_lines.joint(g, ends[1 - low], c);
    const y0 = if (grid_lines.covers(ends[low], c, e)) j0.y0 else j0.y1;
    const y1 = if (grid_lines.covers(ends[1 - low], c, e)) j1.y1 else j1.y0;
    if (y1 <= y0) return;
    try p.sideRule(box, x +| lx -| grid_lines.beforeX(e.width), y +| y0, e.width, y1 -| y0, e.colour, ruleStroke(e.style), true);
}

/// Where the grid's line left of column `c` is across the table box.
/// Where a table's grid lines are, as its collapsed borders are painted
/// on them (since 1.55): the lines between its columns across it and
/// between its rows down it - from the right where its columns run right
/// to left, from the bottom where its rows run up -, and how an edge's
/// width is shared about its line: the larger half before it, on its
/// row's block-start side or its column's inline-start side, as the
/// layout shares it (`table.zig`'s `upper`).
pub const GridLines = struct {
    g: *const box_mod.Grid,
    /// The columns from the right, the rows from the bottom.
    back_x: bool,
    back_y: bool,
    /// The lines the piece of the table painted begins and ends at
    /// (`collapsedBorders`): where one is parted, its end at the foot of
    /// the row above it.
    start: u32 = 0,
    end: u32 = std.math.maxInt(u32),
    /// The larger half on the left of a line down, on the top of a line
    /// across.
    more_left: bool,
    more_top: bool,

    fn of(box: *const Box, g: *const box_mod.Grid) GridLines {
        const t = box.style.text;
        const rtl = t.direction == .rtl;
        const frame = box_mod.Frame.of(t.writing_mode);
        const vertical = frame.vertical();
        return .{
            .g = g,
            .back_x = if (g.columns > 1) g.column_x[1] < g.column_x[0] else (!vertical and rtl),
            .back_y = if (g.rows > 1) g.row_y[1] < g.row_y[0] else (vertical and (rtl != (frame == .lr_up))),
            .more_left = switch (frame) {
                .horizontal => !rtl,
                .rl => false,
                .lr, .lr_up => true,
            },
            .more_top = switch (frame) {
                .horizontal => true,
                .lr_up => rtl,
                else => !rtl,
            },
        };
    }

    /// Line `c` down: before column `c`, after the last for the last.
    fn x(l: GridLines, c: u32) i32 {
        const g = l.g;
        const last = g.columns - 1;
        if (l.back_x) return if (c <= last) g.column_x[c] +| g.column_width[c] else g.column_x[last];
        return if (c <= last) g.column_x[c] else g.column_x[last] +| g.column_width[last];
    }

    fn y(l: GridLines, r: u32) i32 {
        const g = l.g;
        const last = g.rows - 1;
        if (l.back_y) return if (r <= last) g.row_y[r] +| g.row_height[r] else g.row_y[last];
        if (r == l.end and r > 0 and r <= last) return g.row_y[r - 1] +| g.row_height[r - 1];
        return if (r <= last) g.row_y[r] else g.row_y[last] +| g.row_height[last];
    }

    /// Whether line `r` across, between two rows, is parted: the columns
    /// broke the table there (`Grid.parted`, since 1.57).
    fn parted(l: GridLines, r: u32) bool {
        const g = l.g;
        if (l.back_y or r == 0 or r >= g.rows or r >= g.parted.len) return false;
        return g.parted[r] != .no;
    }

    /// Whether line `r` is where the piece painted begins or ends at a
    /// break (`parted`): where it begins with a cell spanning rows
    /// across the line (`hidden`; since 1.57), its edges across not
    /// painted there, as Chrome 158 has it.
    fn boundary(l: GridLines, r: u32) enum { none, start, hidden, end } {
        if (!l.parted(r)) return .none;
        if (r == l.start) return if (l.g.parted[r] == .spanned) .hidden else .start;
        if (r == l.end) return .end;
        return .none;
    }

    /// The edges that meet where line `r` across crosses line `c` down
    /// (`jointEdges`), in the piece painted: none down beyond a break.
    fn edgesAt(l: GridLines, r: u32, c: u32) [4]?*const box_mod.Border {
        var out = jointEdges(l.g, r, c);
        switch (l.boundary(r)) {
            .start, .hidden => out[2] = null,
            .end => out[3] = null,
            .none => {},
        }
        return out;
    }

    /// Whether the edge `e` covers the joint where line `r` across
    /// crosses line `c` down: no edge there in the piece beats it
    /// (`beatsAtJoint`).
    fn covers(l: GridLines, r: u32, c: u32, e: box_mod.Border) bool {
        for (l.edgesAt(r, c)) |found| {
            const f = found orelse continue;
            if (beatsAtJoint(f.*, e)) return false;
        }
        return true;
    }

    /// The part of an edge `w` wide on the left of its line down, above
    /// its line across.
    fn beforeX(l: GridLines, w: i32) i32 {
        return if (l.more_left) w -| @divTrunc(w, 2) else @divTrunc(w, 2);
    }

    fn beforeY(l: GridLines, w: i32) i32 {
        return if (l.more_top) w -| @divTrunc(w, 2) else @divTrunc(w, 2);
    }

    /// The square the edges meeting where line `r` across crosses line
    /// `c` down make: as wide as the widest edge down there, as high as
    /// the widest across, each about its line.
    fn joint(l: GridLines, g: *const box_mod.Grid, r: u32, c: u32) struct { x0: i32, x1: i32, y0: i32, y1: i32 } {
        var down: i32 = 0;
        var across: i32 = 0;
        for (l.edgesAt(r, c)) |found| {
            const e = found orelse continue;
            if (runsDown(g, e)) down = @max(down, e.width) else across = @max(across, e.width);
        }
        // At a break, none down: the edges down end at its line.
        if (l.boundary(r) != .none) across = 0;
        const lx = l.x(c);
        const ly = l.y(r);
        return .{
            .x0 = lx -| l.beforeX(down),
            .x1 = lx -| l.beforeX(down) +| down,
            .y0 = ly -| l.beforeY(across),
            .y1 = ly -| l.beforeY(across) +| across,
        };
    }
};

/// Whether `e`, one of `g`'s edges, runs down.
pub fn runsDown(g: *const box_mod.Grid, e: *const box_mod.Border) bool {
    const base = @intFromPtr(g.down.ptr);
    const at = @intFromPtr(e);
    return at >= base and at < base + g.down.len * @sizeOf(box_mod.Border);
}

/// The edges with a width that meet where line `r` across crosses line
/// `c` down: across before and after it, down before and after it.
pub fn jointEdges(g: *const box_mod.Grid, r: u32, c: u32) [4]?*const box_mod.Border {
    const cols = g.columns;
    const rows = g.rows;
    var out: [4]?*const box_mod.Border = @splat(null);
    if (c > 0) out[0] = &g.across[r * cols + c - 1];
    if (c < cols) out[1] = &g.across[r * cols + c];
    if (r > 0) out[2] = &g.down[(r - 1) * (cols + 1) + c];
    if (r < rows) out[3] = &g.down[r * (cols + 1) + c];
    for (&out) |*o| {
        if (o.*) |e| {
            if (e.width <= 0) o.* = null;
        }
    }
    return out;
}

/// Whether the edge `a` beats `b` at a joint where they meet, as Blink has
/// it: wider, else of a style that wins (CSS 2's 17.6.2.1), else from a
/// box that came first as the borders were collapsed.
pub fn beatsAtJoint(a: box_mod.Border, b: box_mod.Border) bool {
    if (a.width != b.width) return a.width > b.width;
    const ra = collapsedRank(a.style);
    const rb = collapsedRank(b.style);
    if (ra != rb) return ra > rb;
    return a.order < b.order;
}

pub fn collapsedRank(s: css.BorderStyle) u8 {
    return switch (s) {
        .double => 8,
        .solid => 7,
        .dashed => 6,
        .dotted => 5,
        .ridge => 4,
        .outset => 3,
        .groove => 2,
        .inset => 1,
        .none, .hidden => 0,
    };
}

/// A cell with nothing in it that shows: no children, or lines of
/// nothing.
pub fn emptyCell(cell: *const Box) bool {
    if (cell.first == null) return true;
    if (!cell.flags.lines) return false;
    const ls = cell.lines orelse return true;
    for (ls.lines) |ln| {
        if (ln.height > 0) return false;
    }
    return true;
}

/// Item `i` of a background's list, the list taken again from its first
/// where it has fewer; `initial` for a list of none.
pub fn itemOf(comptime T: type, list: ?[*]const T, count: u32, i: u32, initial: T) T {
    const items = list orelse return initial;
    if (count == 0) return initial;
    return items[i % count];
}

/// Whether a style has a background to draw: a colour that shows, or a
/// picture named.
pub fn hasBackground(style: *const css.Style) bool {
    const bg = style.background;
    if (colourOf(style, bg.color) >> 24 != 0) return true;
    if (bg.images) |images| {
        for (images[0..bg.image_count]) |image| {
            if (image.url != null) return true;
        }
    }
    const e = style.effects;
    const images = e.background_images orelse return false;
    for (images[0..e.background_image_count]) |image| {
        if (image.kind == .gradient or image.kind == .image_set) return true;
    }
    return false;
}

/// How much a slice `slice` long is scaled to be `width` long; null
/// where it is no scale (either is 0).
pub fn factorOf(width: i32, slice: i32) ?f64 {
    if (width <= 0 or slice <= 0) return null;
    return @as(f64, @floatFromInt(width)) / @as(f64, @floatFromInt(slice));
}

/// A border-image's copies along one side: the first's place, their
/// size and the step from one to the next (0: that one alone).
pub const Laid = struct { start: i32, size: i32, step: i32 = 0 };

/// The copies of a border-image's side, `copy` long, along its part
/// from `start` `length` long, as `border-image-repeat` lays them:
/// stretched to fill it; repeated from its middle; scaled to a whole
/// number of them; or as many as fit whole, the room left shared out
/// between and round them - none where not one fits.
pub fn laidAlong(repeat: css.BorderImageRepeat, start: i32, length: i32, copy: i32) Laid {
    if (copy <= 0) return .{ .start = start, .size = 0 };
    switch (repeat) {
        .stretch => return .{ .start = start, .size = length },
        .repeat => return .{ .start = start + @divTrunc(length - copy, 2), .size = copy, .step = copy },
        .round => {
            const n: i32 = @intFromFloat(@max(1, @round(@as(f64, @floatFromInt(length)) / @as(f64, @floatFromInt(copy)))));
            const size = @divTrunc(length, n);
            return .{ .start = start, .size = size, .step = size };
        },
        .space => {
            const n = @divTrunc(length, copy);
            if (n == 0) return .{ .start = start, .size = 0 };
            const gap = @divTrunc(length - n * copy, n + 1);
            return .{ .start = start + gap, .size = copy, .step = copy + gap };
        },
    }
}
