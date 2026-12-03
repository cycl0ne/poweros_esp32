// SPDX-License-Identifier: MIT
//! What Displays draws. On the canvas, the desk: every display a box to
//! scale where it stands, its number large in its middle and its
//! monitor's name under it where there is room, the one picked in the
//! screen's fill colour and a display being dragged with a stronger edge,
//! over the others. And the badge a display shows its number on while it
//! is identified: a dark square with the number in white, drawn into
//! plain memory for rtg.library's overlay.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const utility = sdk.utility;
const sc = sdk.intuition.screens;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const TagItem = utility.TagItem;
const desk = @import("desk.zig");

/// The colours of the canvas, from the screen's pens.
pub const Pens = struct {
    paper: graphics.Pen = 0xFF_AAAAAA,
    face: graphics.Pen = 0xFF_888888,
    picked: graphics.Pen = 0xFF_6688BB,
    edge: graphics.Pen = 0xFF_000000,
    ink: graphics.Pen = 0xFF_000000,
    picked_ink: graphics.Pen = 0xFF_FFFFFF,

    /// The canvas's colours from a screen's pens.
    pub fn of(pens: [*]const graphics.Pen) Pens {
        const paper = pens[sc.BACKGROUNDPEN];
        return .{
            .paper = mix(paper, pens[sc.SHADOWPEN], 1),
            .face = mix(paper, pens[sc.SHINEPEN], 4),
            .picked = pens[sc.FILLPEN],
            .edge = pens[sc.SHADOWPEN],
            .ink = pens[sc.TEXTPEN],
            .picked_ink = pens[sc.FILLTEXTPEN],
        };
    }
};

/// `under` with `part` eighths of `over` in it, opaque.
fn mix(under: graphics.Pen, over: graphics.Pen, part: u32) graphics.Pen {
    var out: graphics.Pen = 0xFF00_0000;
    var shift: u5 = 0;
    while (shift < 24) : (shift += 8) {
        const beneath = (under >> shift) & 0xFF;
        const above = (over >> shift) & 0xFF;
        out |= ((beneath * (8 - part) + above * part) / 8) << shift;
    }
    return out;
}

/// A display as it is drawn: its box on the desk, its number, the name
/// under it, and whether it is the one picked.
pub const Drawn = struct {
    box: desk.Box,
    number: u32,
    name: [*:0]const u8,
    picked: bool,
};

/// What draws on the canvas.
pub const Painter = struct {
    gb: *GraphicsBase,
    rp: *graphics.RastPort,
    width: i32,
    height: i32,
    pens: Pens,
    /// The numbers' font, and the names': the screen's.
    number_font: ?*graphics.TextFont,
    name_font: ?*graphics.TextFont,

    fn setPen(painter: *const Painter, pen: graphics.Pen) void {
        painter.gb.SetRPAttrs(painter.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = pen }, .{} });
    }

    fn attr(painter: *const Painter, tag: utility.Tag) i32 {
        var value: u32 = 0;
        painter.gb.GetRPAttrs(painter.rp, &[_]TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} });
        return @intCast(value);
    }

    fn fill(painter: *const Painter, area: graphics.Rect, pen: graphics.Pen, radius: u32) void {
        if (area.max_x <= area.min_x or area.max_y <= area.min_y) return;
        painter.setPen(pen);
        painter.gb.FillRoundRect(painter.rp, &area, radius);
    }

    /// `text` in `font`, its middle at `middle_x` and its top at `top`,
    /// where it fits in `room` pixels across; false where it does not.
    fn label(painter: *const Painter, font: ?*graphics.TextFont, text: []const u8, middle_x: i32, top: i32, room: i32, pen: graphics.Pen) bool {
        if (text.len == 0) return false;
        if (font) |chosen| graphics.SetFont(painter.gb, painter.rp, chosen);
        const width = painter.gb.TextLength(painter.rp, text.ptr, @intCast(text.len));
        if (width > room) return false;
        painter.setPen(pen);
        painter.gb.Move(painter.rp, middle_x - @divTrunc(width, 2), top + painter.attr(graphics.RPTAG_FontBaseline));
        painter.gb.Text(painter.rp, text.ptr, @intCast(text.len));
        return true;
    }

    /// The desk drawn: the ground, then every display, the one `held`
    /// last and with a stronger edge, where it is being dragged.
    pub fn show(painter: *const Painter, drawn: []const Drawn, fit: desk.Fit, held: ?usize) void {
        painter.fill(.{ .max_x = painter.width, .max_y = painter.height }, painter.pens.paper, 0);
        for (drawn, 0..) |one, index| {
            if (held != index) painter.display(one, fit, false);
        }
        if (held) |index| painter.display(drawn[index], fit, true);
    }

    /// One display: its face with an edge round it, its number in the
    /// middle and its name under that, each where it fits.
    fn display(painter: *const Painter, one: Drawn, fit: desk.Fit, held: bool) void {
        const area = graphics.Rect{
            .min_x = fit.x(one.box.x),
            .min_y = fit.y(one.box.y),
            .max_x = fit.x(one.box.right()),
            .max_y = fit.y(one.box.bottom()),
        };
        const edge: i32 = if (held) 3 else 1;
        painter.fill(area, painter.pens.edge, 4);
        const face = graphics.Rect{
            .min_x = area.min_x + edge,
            .min_y = area.min_y + edge,
            .max_x = area.max_x - edge,
            .max_y = area.max_y - edge,
        };
        painter.fill(face, if (one.picked) painter.pens.picked else painter.pens.face, 3);
        const ink = if (one.picked) painter.pens.picked_ink else painter.pens.ink;
        const room = face.max_x - face.min_x - 8;
        const middle_x = @divTrunc(face.min_x + face.max_x, 2);

        var digits: [12]u8 = undefined;
        const number = numberText(one.number, &digits);
        var number_height: i32 = 0;
        var name_height: i32 = 0;
        if (painter.number_font) |font| {
            graphics.SetFont(painter.gb, painter.rp, font);
            number_height = painter.attr(graphics.RPTAG_FontHeight);
        }
        if (painter.name_font) |font| {
            graphics.SetFont(painter.gb, painter.rp, font);
            name_height = painter.attr(graphics.RPTAG_FontHeight);
        }
        const name = spanOf(one.name);
        const both = number_height + 4 + name_height;
        const face_height = face.max_y - face.min_y;
        if (both + 8 <= face_height) {
            const top = face.min_y + @divTrunc(face_height - both, 2);
            if (painter.label(painter.number_font, number, middle_x, top, room, ink)) {
                _ = painter.label(painter.name_font, name, middle_x, top + number_height + 4, room, ink);
                return;
            }
        }
        // Room for one line: the number alone, in the smaller font where
        // the large one does not fit.
        const top_large = face.min_y + @divTrunc(face_height - number_height, 2);
        if (number_height + 4 <= face_height and painter.label(painter.number_font, number, middle_x, top_large, room, ink)) return;
        const top_small = face.min_y + @divTrunc(face_height - name_height, 2);
        _ = painter.label(painter.name_font, number, middle_x, top_small, room, ink);
    }
};

/// `number` in decimal, into `into`.
pub fn numberText(number: u32, into: *[12]u8) []const u8 {
    var at: usize = into.len;
    var left = number;
    while (true) {
        at -= 1;
        into[at] = '0' + @as(u8, @intCast(left % 10));
        left /= 10;
        if (left == 0) break;
    }
    return into[at..];
}

fn spanOf(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

/// The badge's size, each way: room for a large number, within what an
/// overlay may be (`RTG_OVERLAY_MAX`).
pub const badge_size: u32 = 128;

/// The badge for `number` drawn into `surface`, `badge_size` square in
/// `bgra32`: a dark square with rounded corners - outside them clear -
/// its edge in `rim`, the number in white in `font` in its middle. False
/// where graphics.library made no RastPort for it.
pub fn badge(gb: *GraphicsBase, surface: *const rtg.Surface, font: ?*graphics.TextFont, number: u32, rim: graphics.Pen) bool {
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) }, .{} };
    const rp = gb.CreateRastPortTagList(&tags) orelse return false;
    defer gb.FreeRastPort(rp);
    const painter = Painter{
        .gb = gb,
        .rp = rp,
        .width = @intCast(surface.width),
        .height = @intCast(surface.height),
        .pens = .{},
        .number_font = font,
        .name_font = null,
    };
    const size: i32 = @intCast(badge_size);
    painter.fill(.{ .max_x = size, .max_y = size }, rim | 0xFF00_0000, 18);
    painter.fill(.{ .min_x = 6, .min_y = 6, .max_x = size - 6, .max_y = size - 6 }, 0xFF_202020, 13);
    var digits: [12]u8 = undefined;
    const text = numberText(number, &digits);
    if (font) |chosen| graphics.SetFont(gb, rp, chosen);
    const height = painter.attr(graphics.RPTAG_FontHeight);
    _ = painter.label(font, text, @divTrunc(size, 2), @divTrunc(size - height, 2), size - 12, 0xFF_FFFFFF);
    return true;
}
