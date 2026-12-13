// SPDX-License-Identifier: MPL-2.0
//! What the library keeps of a video layer, and its picture laid into a
//! capture's (`capture/`).
//!
//! A layer's frames go straight to the controller, which reads their
//! planes as it scans the display out: nothing of a film is in any
//! buffer. So that a capture of the display has the film where the
//! monitor shows it, the library keeps, for each layer, the frame last
//! shown, the part of it shown and the place it fills
//! (`ShowVideoFrame`, `MoveVideoLayer`) - the frame by its planes, which
//! stay the caller's: lent until the next `ShowVideoFrame` or
//! `CloseVideoLayer` returns, which is the rule the callers keep anyway.
//! Each board's layers are on a list of its own (`Private.video_list`),
//! changed - and each layer's frame and place changed - with the board's
//! `kept_lock` held, which a capture's read holds for as long as it lays
//! them: a frame is never given back while a read is in it.
//!
//! **Laid into a picture** (`layRow`), a row at a time: each pixel of the
//! layer's place takes the frame's colour there - the part shown scaled
//! into the place, its luma mixed of the four samples round the spot,
//! bilinear, its chroma the sample of the two by two the spot is in -
//! turned into red, green and blue by the frame's matrix and range, at
//! eight bits or ten. A layer under the picture is laid only where the
//! picture has its key colour or one of the shades of it a shadow leaves
//! (each channel no brighter than the key's, and not black where the
//! key's is not), as the controllers key it; one over the picture covers
//! its place.

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const pixels = @import("../compose/_pixels.zig");

/// A layer as the library keeps it: the handle the caller has, and what
/// it shows.
pub const Layer = struct {
    /// What OpenVideoLayer hands out; first, so the handle is the block.
    layer: rtg.RtgVideoLayer,
    /// On its board's `video_list`.
    node: exec.Node = .{},
    /// The frame last shown, its part and the place it fills, and
    /// whether there is one: what a capture lays.
    picture: rtg.RtgYuv = undefined,
    src: rtg.RtgRect = .{},
    place: rtg.RtgRect = .{},
    showing: bool = false,
    /// The driver refused the last frame or place: nothing is seen of the
    /// layer until it takes one.
    refused: bool = false,
};

/// The library's record of a layer.
///
/// INPUTS:
/// - `layer` - what OpenVideoLayer handed out.
pub fn of(layer: *rtg.RtgVideoLayer) *Layer {
    return @fieldParentPtr("layer", layer);
}

/// The layer a link in its board's list belongs to.
///
/// INPUTS:
/// - `node` - the layer's `node`.
pub fn ofNode(node: *exec.Node) *Layer {
    return @fieldParentPtr("node", node);
}

/// Where a layer's picture is seen on the display, or null: no frame,
/// one the driver refused, or no place.
///
/// INPUTS:
/// - `kept` - the layer.
pub fn seen(kept: *const Layer) ?rtg.RtgRect {
    if (!kept.showing or kept.refused) return null;
    if (kept.place.width <= 0 or kept.place.height <= 0) return null;
    if (kept.src.width <= 0 or kept.src.height <= 0) return null;
    return kept.place;
}

// --- the colours ----------------------------------------------------------------

/// How Y, Cb and Cr make red, green and blue, in 65536ths: red, green and
/// blue are `luma` times (Y - `black`), and the chroma's share - Cb and Cr
/// each taken from `middle` - times its factor for each. Ten bits have
/// four times the numbers of eight, and factors of their own.
pub const Colours = struct {
    luma: i32,
    black: i32,
    middle: i32,
    cr_red: i32,
    cb_green: i32,
    cr_green: i32,
    cb_blue: i32,
};

/// A matrix's factors, from its weights for red (`kr`) and blue (`kb`),
/// in a range and at a depth.
fn coloursOf(comptime kr: f64, comptime kb: f64, comptime full: bool, comptime bits: u8) Colours {
    const kg = 1.0 - kr - kb;
    const wider: f64 = @floatFromInt(@as(u32, 1) << (bits - 8));
    const most: f64 = @floatFromInt((@as(u32, 1) << bits) - 1);
    const luma: f64 = if (full) 255.0 / most else 255.0 / (219.0 * wider);
    const chroma: f64 = if (full) 255.0 / most else 255.0 / (224.0 * wider);
    const one = 65536.0;
    return .{
        .luma = @intFromFloat(@round(luma * one)),
        .black = if (full) 0 else @intFromFloat(16.0 * wider),
        .middle = @intFromFloat(128.0 * wider),
        .cr_red = @intFromFloat(@round(2.0 * (1.0 - kr) * chroma * one)),
        .cb_green = @intFromFloat(@round(2.0 * (1.0 - kb) * kb / kg * chroma * one)),
        .cr_green = @intFromFloat(@round(2.0 * (1.0 - kr) * kr / kg * chroma * one)),
        .cb_blue = @intFromFloat(@round(2.0 * (1.0 - kb) * chroma * one)),
    };
}

/// Each matrix in video's range and the whole number's, at eight bits
/// and at ten.
fn matrix(comptime kr: f64, comptime kb: f64) [4]Colours {
    return .{ coloursOf(kr, kb, false, 8), coloursOf(kr, kb, false, 10), coloursOf(kr, kb, true, 8), coloursOf(kr, kb, true, 10) };
}

/// BT.601's, BT.709's and BT.2020's.
const known = matrix(0.299, 0.114) ++ matrix(0.2126, 0.0722) ++ matrix(0.2627, 0.0593);

/// The factors for a frame, or null for a matrix, range or depth they
/// are not known for.
///
/// INPUTS:
/// - `picture` - the frame.
pub fn coloursFor(picture: *const rtg.RtgYuv) ?Colours {
    if (picture.matrix > rtg.RTGYUV_BT2020 or picture.range > rtg.RTGYUV_FULL) return null;
    const wide: usize = switch (picture.depth) {
        8 => 0,
        10 => 1,
        else => return null,
    };
    return known[@as(usize, picture.matrix) * 4 + @as(usize, picture.range) * 2 + wide];
}

/// A channel from 65536ths, held to a byte.
fn byte(value: i32) u32 {
    const whole = value >> 16;
    if (whole < 0) return 0;
    if (whole > 255) return 255;
    return @intCast(whole);
}

/// The colour of one Y, Cb and Cr.
///
/// INPUTS:
/// - `colours` - the frame's factors.
/// - `y`, `cb`, `cr` - the samples, at the frame's depth.
pub fn colourOf(colours: Colours, y: u32, cb: u32, cr: u32) pixels.Colour {
    const l = colours.luma *% (@as(i32, @intCast(y)) - colours.black);
    const u = @as(i32, @intCast(cb)) - colours.middle;
    const v = @as(i32, @intCast(cr)) - colours.middle;
    return .{
        .red = byte(l +% colours.cr_red *% v +% 32768),
        .green = byte(l -% colours.cb_green *% u -% colours.cr_green *% v +% 32768),
        .blue = byte(l +% colours.cb_blue *% u +% 32768),
        .alpha = 255,
    };
}

/// Whether a colour of the picture shows a layer under it: the key, or a
/// shade of it a shadow leaves - each channel no brighter than the
/// key's, and not black where the key's is not.
///
/// INPUTS:
/// - `colour` - the picture's pixel.
/// - `key` - the layer's key, 0x00RRGGBB.
pub fn keyed(colour: pixels.Colour, key: u32) bool {
    const channels = [3]u32{ colour.red, colour.green, colour.blue };
    for (channels, 0..) |value, i| {
        const want = (key >> @intCast(16 - 8 * i)) & 0xFF;
        if (want == 0) {
            if (value != 0) return false;
        } else if (value == 0 or value > want) return false;
    }
    return true;
}

// --- laid into a picture -----------------------------------------------------------

/// How a place of the picture a row is of lies on the display: a
/// capture's picture is offset from it, a picture the library mirrors
/// is turned about an axis.
pub const Map = struct {
    /// Added to a place of the picture, after the turn.
    dx: i64 = 0,
    dy: i64 = 0,
    /// The picture's width, where it is turned left to right, and its
    /// height, where it is turned top to bottom; 0 where it is not.
    turn_width: i64 = 0,
    turn_height: i64 = 0,

    fn x(map: Map, at: i64) i64 {
        return (if (map.turn_width != 0) map.turn_width - 1 - at else at) + map.dx;
    }

    fn y(map: Map, at: i64) i64 {
        return (if (map.turn_height != 0) map.turn_height - 1 - at else at) + map.dy;
    }
};

/// One sample of a plane.
fn sample(row: [*]const u8, index: usize, wide: bool) u32 {
    if (!wide) return row[index];
    const at = row + index * 2;
    return (@as(u32, at[0]) | @as(u32, at[1]) << 8) & 0x03FF;
}

/// Where in the frame's part a place of the display falls, in 65536ths of
/// a sample, held inside the part: `step` samples a pixel of the place,
/// counted from the middle of each.
fn spot(offset: i64, step: i64, first: i64, count: i64) i64 {
    const at = (first << 16) + @divFloor(step, 2) - 32768 + offset * step;
    return @min(@max(at, first << 16), (first + count - 1) << 16);
}

/// A layer's frame laid into one row of a picture: the pixels of the row
/// inside the layer's place, under the picture only where it has the
/// key.
///
/// INPUTS:
/// - `kept` - the layer; the board's `kept_lock` is held.
/// - `format` - the picture's format, one `pixels.known` takes; any
///   other is left as it is.
/// - `map` - how the picture lies on the display.
/// - `row_y` - the row's place in the picture.
/// - `first_x` - the place in the picture of the row's first pixel.
/// - `count` - the row's pixels.
/// - `out` - the row's first pixel.
pub fn layRow(kept: *const Layer, format: rtg.PixelFormat, map: Map, row_y: i64, first_x: i64, count: u32, out: [*]u8) void {
    const place = seen(kept) orelse return;
    if (!pixels.known(format)) return;
    const picture = &kept.picture;
    const colours = coloursFor(picture) orelse return;
    const on_y = map.y(row_y);
    if (on_y < place.y or on_y >= @as(i64, place.y) + place.height) return;
    const under = kept.layer.flags & rtg.RTGVLF_UNDER != 0;
    const key = kept.layer.key;
    const bytes = pixels.bytesOf(format);
    const wide = picture.depth == 10;
    const src = kept.src;

    // The rows of the frame this row falls between, and how far from the
    // first.
    const step_y = @divTrunc(@as(i64, src.height) << 16, place.height);
    const at_y = spot(on_y - place.y, step_y, src.y, src.height);
    const row_top: usize = @intCast(at_y >> 16);
    const row_next: usize = @min(row_top + 1, @as(usize, @intCast(src.y + src.height - 1)));
    const weight_y: i64 = at_y & 0xFFFF;
    const top_line = picture.y + row_top * picture.y_pitch;
    const next_line = picture.y + row_next * picture.y_pitch;
    // The chroma's row: the one of the two by two the spot is in.
    const chroma_row: usize = @intCast(((at_y + 32768) >> 16) >> 1);
    const nv12 = picture.layout == rtg.RTGYUV_NV12;
    const cb_line = picture.cb + chroma_row * picture.c_pitch;
    const cr_line = if (nv12) cb_line else (picture.cr orelse return) + chroma_row * picture.c_pitch;
    const step_x = @divTrunc(@as(i64, src.width) << 16, place.width);
    const last_x: usize = @intCast(src.x + src.width - 1);

    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const on_x = map.x(first_x + i);
        if (on_x < place.x or on_x >= @as(i64, place.x) + place.width) continue;
        const at = out + @as(usize, i) * bytes;
        if (under and !keyed(pixels.colourAt(format, at), key)) continue;
        const at_x = spot(on_x - place.x, step_x, src.x, src.width);
        const left: usize = @intCast(at_x >> 16);
        const right = @min(left + 1, last_x);
        const weight_x: i64 = at_x & 0xFFFF;
        const above = @as(i64, sample(top_line, left, wide)) * (65536 - weight_x) + @as(i64, sample(top_line, right, wide)) * weight_x;
        const below = @as(i64, sample(next_line, left, wide)) * (65536 - weight_x) + @as(i64, sample(next_line, right, wide)) * weight_x;
        const luma: u32 = @intCast((above * (65536 - weight_y) + below * weight_y + (1 << 31)) >> 32);
        const column: usize = @intCast(((at_x + 32768) >> 16) >> 1);
        const cb = if (nv12) sample(cb_line, column * 2, wide) else sample(cb_line, column, wide);
        const cr = if (nv12) sample(cr_line, column * 2 + 1, wide) else sample(cr_line, column, wide);
        pixels.put(at, pixels.pack(format, colourOf(colours, luma, cb, cr)), bytes);
    }
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

/// A layer under the picture with the key the drivers use, showing
/// `picture` from (0, 0) by `width` by `height` in `place`.
fn testLayer(picture: rtg.RtgYuv, width: i32, height: i32, place: rtg.RtgRect) Layer {
    return .{
        .layer = .{ .board = undefined, .flags = rtg.RTGVLF_UNDER, .key = 0x0008_0008 },
        .picture = picture,
        .src = .{ .width = width, .height = height },
        .place = place,
        .showing = true,
    };
}

test "a frame of eight bits laid where the picture has the key, and nowhere else" {
    // Four by four, NV12: white above, black below, no colour.
    var luma = [_]u8{ 235, 235, 235, 235, 235, 235, 235, 235, 16, 16, 16, 16, 16, 16, 16, 16 };
    var chroma = [_]u8{ 128, 128, 128, 128, 128, 128, 128, 128 };
    const kept = testLayer(.{ .y = &luma, .cb = &chroma, .y_pitch = 4, .c_pitch = 4 }, 4, 4, .{ .x = 2, .y = 0, .width = 6, .height = 4 });
    // A row of RGB565: the key on six pixels, then black and red - all
    // but the first two in the layer's place.
    const key: u16 = 0x0801;
    var row = [_]u16{ key, key, key, key, key, key, 0x0000, 0xF800 };
    layRow(&kept, .rgb565, .{}, 0, 0, 8, @ptrCast(&row));
    // Left of the place the key stays; in it the white of the frame's top
    // row where the key was; black and red, which are not the key, are
    // the picture's own.
    try testing.expectEqualSlices(u16, &.{ key, key, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0x0000, 0xF800 }, &row);
    var bottom = [_]u16{ key, key, key, key };
    layRow(&kept, .rgb565, .{ .dx = 2 }, 3, 0, 4, @ptrCast(&bottom));
    try testing.expectEqualSlices(u16, &.{ 0, 0, 0, 0 }, &bottom);
    // A row past the place is not touched.
    var past = [_]u16{ key, key };
    layRow(&kept, .rgb565, .{}, 4, 2, 2, @ptrCast(&past));
    try testing.expectEqualSlices(u16, &.{ key, key }, &past);
}

test "a frame of ten bits in two chroma planes, scaled up, and over the picture" {
    // Two by two, I420 at ten bits: one sample of colour - BT.709's
    // red, in video's range.
    var luma = [_]u16{ 250, 250, 250, 250 };
    var cb = [_]u16{409};
    var cr = [_]u16{960};
    const picture = rtg.RtgYuv{ .y = @ptrCast(&luma), .cb = @ptrCast(&cb), .cr = @ptrCast(&cr), .y_pitch = 4, .c_pitch = 2, .layout = rtg.RTGYUV_I420, .depth = 10 };
    var kept = testLayer(picture, 2, 2, .{ .width = 4, .height = 4 });
    kept.layer.flags = 0;
    var row: [4 * 4]u8 = @splat(0x55);
    layRow(&kept, .bgra32, .{}, 2, 0, 4, &row);
    var i: usize = 0;
    while (i < 4) : (i += 1) {
        const colour = pixels.colourAt(.bgra32, row[i * 4 ..].ptr);
        try testing.expect(colour.red > 240 and colour.green < 16 and colour.blue < 16);
    }
}

test "the key and its shades" {
    try testing.expect(keyed(.{ .red = 8, .green = 0, .blue = 8 }, 0x0008_0008));
    try testing.expect(keyed(.{ .red = 1, .green = 0, .blue = 4 }, 0x0008_0008));
    try testing.expect(!keyed(.{ .red = 0, .green = 0, .blue = 0 }, 0x0008_0008));
    try testing.expect(!keyed(.{ .red = 9, .green = 0, .blue = 8 }, 0x0008_0008));
    try testing.expect(!keyed(.{ .red = 8, .green = 1, .blue = 8 }, 0x0008_0008));
}
