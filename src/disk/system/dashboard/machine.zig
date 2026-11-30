// SPDX-License-Identifier: MIT
//! The machine's picture, by the kind of case its firmware names
//! (`SYSTAG_Machine`'s `kind`): a mini PC, a tower, a laptop, a screen
//! with the computer in it, a tablet, a server's units - and a board,
//! for a machine that names none.
//!
//! **A picture** is laid out in a square 100 units a side, which `Box`
//! puts where it goes. Each part is drawn as the palette builds a shape
//! (`docs/colors.md`): its rim in the hue's dark tone, its body set in by
//! the rim from the light tone at its top to the hue at its bottom, and a
//! gloss of white fading out by its middle. Its shadow is the same parts
//! in black (`Part.shadow`), drawn onto a layer that is blurred and put
//! down under it (`view.zig`).

const sdk = @import("sdk");
const st = sdk.expansion.systemtags;
const draw = @import("draw.zig");
const Brush = draw.Brush;
const Tones = draw.Tones;
const rgb = draw.rgb;

/// Which of a picture is drawn.
pub const Part = enum { picture, shadow };

/// Where a picture goes: its square's top left and side, in pixels.
pub const Box = struct {
    x: f32,
    y: f32,
    size: f32,

    fn at(box: Box, units: f32) f32 {
        return units * box.size / 100;
    }
};

/// A rounded rectangle in the picture's units.
const Shape = struct { x: f32, y: f32, width: f32, height: f32, radius: f32 };

fn rr(x: f32, y: f32, width: f32, height: f32, radius: f32) Shape {
    return .{ .x = x, .y = y, .width = width, .height = height, .radius = radius };
}

/// The picture of a machine of `kind` (`MACHINE_*`) in `box`.
pub fn picture(brush: *const Brush, kind: u32, box: Box, part: Part) void {
    switch (kind) {
        st.MACHINE_MINI => mini(brush, box, part),
        st.MACHINE_DESKTOP => tower(brush, box, part),
        st.MACHINE_LAPTOP => laptop(brush, box, part),
        st.MACHINE_ALL_IN_ONE => allInOne(brush, box, part),
        st.MACHINE_TABLET => tablet(brush, box, part),
        st.MACHINE_SERVER => server(brush, box, part),
        else => board(brush, box, part),
    }
}

/// A box lower than it is wide, its ports in a dark strip along its
/// front, its lamp lit.
fn mini(brush: *const Brush, box: Box, part: Part) void {
    solid(brush, box, rr(8, 24, 84, 54, 12), draw.metal, part);
    if (part == .shadow) return;
    solid(brush, box, rr(16, 58, 68, 12, 4), draw.iron, part);
    for ([_]f32{ 22, 36 }) |x| flat(brush, box, rr(x, 62, 10, 4, 1), draw.metal.light);
    flat(brush, box, rr(52, 61.5, 6, 5, 1.5), draw.metal.base);
    lamp(brush, box, 76, 36, 3.5);
}

/// A tower: a drive's bay at its top, its button lit below.
fn tower(brush: *const Brush, box: Box, part: Part) void {
    solid(brush, box, rr(26, 6, 48, 88, 7), draw.metal, part);
    if (part == .shadow) return;
    solid(brush, box, rr(33, 15, 34, 9, 2), draw.iron, part);
    for (0..4) |row| {
        const y = 36 + @as(f32, @floatFromInt(row)) * 7;
        flat(brush, box, rr(36, y, 28, 2.4, 1.2), draw.metal.dark);
    }
    lamp(brush, box, 50, 78, 5);
}

/// A laptop opened: its screen lit, its base under it.
fn laptop(brush: *const Brush, box: Box, part: Part) void {
    solid(brush, box, rr(16, 14, 68, 50, 5), draw.iron, part);
    solid(brush, box, rr(5, 64, 90, 11, 4), draw.metal, part);
    if (part == .shadow) return;
    screen(brush, box, rr(20, 18, 60, 41, 2));
    flat(brush, box, rr(41, 64.5, 18, 3, 1.5), draw.metal.dark);
}

/// A screen with the computer in it, on its foot.
fn allInOne(brush: *const Brush, box: Box, part: Part) void {
    solid(brush, box, rr(44, 62, 12, 22, 0), draw.metal, part);
    solid(brush, box, rr(28, 82, 44, 8, 4), draw.metal, part);
    solid(brush, box, rr(6, 8, 88, 60, 6), draw.iron, part);
    if (part == .shadow) return;
    screen(brush, box, rr(10, 12, 80, 50, 2));
}

/// A tablet standing: its screen lit.
fn tablet(brush: *const Brush, box: Box, part: Part) void {
    solid(brush, box, rr(25, 5, 50, 90, 9), draw.iron, part);
    if (part == .shadow) return;
    screen(brush, box, rr(29, 12, 42, 72, 3));
    brush.circle(box.x + box.at(50), box.y + box.at(89.5), box.at(2.2));
    brush.fill(&draw.solid(rgb(draw.metal.base, 1)));
}

/// Three units of a server: each its drives and its lamp.
fn server(brush: *const Brush, box: Box, part: Part) void {
    for (0..3) |unit| {
        const y = 14 + @as(f32, @floatFromInt(unit)) * 25;
        solid(brush, box, rr(5, y, 90, 21, 4), draw.metal, part);
    }
    if (part == .shadow) return;
    for (0..3) |unit| {
        const y = 14 + @as(f32, @floatFromInt(unit)) * 25;
        for ([_]f32{ 12, 36 }) |x| flat(brush, box, rr(x, y + 6.5, 20, 8, 2), draw.iron.base);
        brush.circle(box.x + box.at(82), box.y + box.at(y + 10.5), box.at(3));
        brush.fill(&draw.solid(rgb(draw.green.light, 1)));
    }
}

/// A board: its chip in the middle, the chip's legs, the holes it is
/// held by and a socket.
fn board(brush: *const Brush, box: Box, part: Part) void {
    solid(brush, box, rr(6, 16, 88, 68, 6), draw.green, part);
    if (part == .shadow) return;
    for (0..5) |leg| {
        const along = 37 + @as(f32, @floatFromInt(leg)) * 6;
        flat(brush, box, rr(along, 31, 2.6, 5, 0.8), draw.metal.base);
        flat(brush, box, rr(along, 64, 2.6, 5, 0.8), draw.metal.base);
        flat(brush, box, rr(31, along, 5, 2.6, 0.8), draw.metal.base);
        flat(brush, box, rr(64, along, 5, 2.6, 0.8), draw.metal.base);
    }
    solid(brush, box, rr(35, 35, 30, 30, 3), draw.iron, part);
    for ([_][2]f32{ .{ 13, 23 }, .{ 87, 23 }, .{ 13, 77 }, .{ 87, 77 } }) |hole| {
        brush.circle(box.x + box.at(hole[0]), box.y + box.at(hole[1]), box.at(3));
        brush.fill(&draw.solid(rgb(draw.metal.light, 1)));
        brush.circle(box.x + box.at(hole[0]), box.y + box.at(hole[1]), box.at(1.6));
        brush.fill(&draw.solid(rgb(draw.green.dark, 1)));
    }
    solid(brush, box, rr(72, 52, 16, 20, 2), draw.metal, part);
}

// --- the layers -----------------------------------------------------------------------

/// A shape as the palette builds one: its rim, its body, its gloss - or,
/// for the shadow, the shape in black.
fn solid(brush: *const Brush, box: Box, shape: Shape, tones: Tones, part: Part) void {
    const x = box.x + box.at(shape.x);
    const y = box.y + box.at(shape.y);
    const width = box.at(shape.width);
    const height = box.at(shape.height);
    const radius = box.at(shape.radius);
    brush.roundRect(x, y, width, height, radius);
    if (part == .shadow) {
        brush.fill(&draw.solid(rgb(draw.black, 1)));
        return;
    }
    brush.fill(&draw.solid(rgb(tones.dark, 1)));
    // The rim: a pixel up to 63 pixels, a 32nd of the size above.
    const rim = if (box.size < 64) 1 else box.size / 32;
    const inner_radius = @max(radius - rim, 0);
    brush.roundRect(x + rim, y + rim, width - 2 * rim, height - 2 * rim, inner_radius);
    const body = draw.two(rgb(tones.light, 1), rgb(tones.base, 1));
    brush.fill(&draw.linear(&body, 0, y, 0, y + height));
    brush.roundRect(x + rim, y + rim, width - 2 * rim, height - 2 * rim, inner_radius);
    const gloss = draw.two(rgb(draw.white, 0.5), rgb(draw.white, 0));
    brush.fill(&draw.linear(&gloss, 0, y, 0, y + height / 2));
}

/// A detail in one colour.
fn flat(brush: *const Brush, box: Box, shape: Shape, colour: u32) void {
    brush.roundRect(box.x + box.at(shape.x), box.y + box.at(shape.y), box.at(shape.width), box.at(shape.height), box.at(shape.radius));
    brush.fill(&draw.solid(rgb(colour, 1)));
}

/// A screen that is on: blue, lighter at its top, a sheen across it.
fn screen(brush: *const Brush, box: Box, shape: Shape) void {
    const x = box.x + box.at(shape.x);
    const y = box.y + box.at(shape.y);
    const width = box.at(shape.width);
    const height = box.at(shape.height);
    brush.roundRect(x, y, width, height, box.at(shape.radius));
    const glass = draw.two(rgb(draw.blue.light, 1), rgb(draw.blue.dark, 1));
    brush.fill(&draw.linear(&glass, 0, y, 0, y + height));
    const path = brush.begin();
    brush.vb.MoveTo(path, x, y);
    brush.vb.LineTo(path, x + width * 0.55, y);
    brush.vb.LineTo(path, x + width * 0.25, y + height);
    brush.vb.LineTo(path, x, y + height);
    brush.vb.ClosePath(path);
    brush.fill(&draw.solid(rgb(draw.white, 0.14)));
}

/// A lamp that is lit: a glow, the lamp, a spark of light on it.
fn lamp(brush: *const Brush, box: Box, x: f32, y: f32, radius: f32) void {
    const centre_x = box.x + box.at(x);
    const centre_y = box.y + box.at(y);
    const glow = draw.two(rgb(draw.blue.light, 0.55), rgb(draw.blue.light, 0));
    brush.circle(centre_x, centre_y, box.at(radius * 2.4));
    brush.fill(&draw.radial(&glow, centre_x, centre_y, box.at(radius * 2.4)));
    brush.circle(centre_x, centre_y, box.at(radius));
    const light = draw.two(rgb(draw.white, 1), rgb(draw.blue.base, 1));
    brush.fill(&draw.radial(&light, centre_x - box.at(radius * 0.3), centre_y - box.at(radius * 0.3), box.at(radius * 1.2)));
}
