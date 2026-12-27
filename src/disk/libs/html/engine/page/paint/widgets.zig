// SPDX-License-Identifier: MIT
//! What the painter draws for controls (moved out of paint.zig): scroll
//! bars and resize grips, form controls' frames and widgets, media
//! elements' controls, menus and cues, and the native look of controls.

const std = @import("std");
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../../memory.zig");
const tree = @import("../../tree.zig");
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const custom_bars = @import("../custom_bars.zig");
const fx_mod = @import("../fx.zig");
const fields = @import("../fields.zig");
const media_mod = @import("../media.zig");
const cues_mod = @import("../cues.zig");
const controls = @import("../controls.zig");
const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;
const paint = @import("../paint.zig");
const Item = paint.Item;
const Area = paint.Area;
const all_sides = paint.all_sides;
const Painter = paint.Painter;
const snapped = paint.snapped;
const snappedSat = paint.snappedSat;

/// A scroll bar's parts, as Chrome draws its own (Blink's
/// `ScrollbarThemeFluent`, html.library 1.49), in 64ths from the bar's
/// start: an arrow button at each end, 18 pixels long - 12 on a thin
/// bar -, each half the bar where it is shorter than two; the track
/// between them; on it the thumb, as long of the track as what is seen
/// is of all the box holds, rounded, but no shorter than 17 pixels - 11
/// thin - nor longer than the track, and as far along it as the box is
/// scrolled of the most it may be, a pixel at least once it is
/// scrolled at all (cc's `CalculateScrollbarThumbLength`, Blink's
/// `ThumbPosition`). `thumb` 0 where the box holds no more than is seen:
/// Blink's bar disabled, its arrows and no thumb. Across the bar the
/// thumb is drawn 9 pixels thick in its middle - 6 on a thin one -,
/// but found under the pointer the whole bar across, as in Chrome.
pub const BarParts = struct {
    button: i32 = 0,
    track_at: i32 = 0,
    track: i32 = 0,
    thumb_at: i32 = 0,
    thumb: i32 = 0,
    /// Where the thumb is drawn across the bar, and how thick.
    across_at: i32 = 0,
    across: i32 = 0,
};

/// The parts of `box`'s vertical bar (`vertical`) or horizontal one,
/// `length` long and `thickness` thick, in 64ths, as it is scrolled now.
pub fn barParts(box: *const Box, vertical: bool, length: i32, thickness: i32) BarParts {
    const u = seam.unit;
    // Its parts' styles' where it has them (since 1.79): the thumb the
    // whole bar across.
    if (custom_bars.of(box)) |c| {
        const q = custom_bars.partsOf(c, box, vertical, @divTrunc(length, u), @divTrunc(thickness, u));
        return .{ .button = q.button, .track_at = q.track_at, .track = q.track, .thumb_at = q.thumb_at, .thumb = q.thumb, .across_at = 0, .across = q.across };
    }
    // Blink's `Proportion`: a thin bar two thirds of one's size.
    const proportion: f32 = if (box.style.layout.scrollbar_width == .thin) 2.0 / 3.0 else 1.0;
    const long = @divTrunc(length, u);
    const thick = @divTrunc(thickness, u);
    const wanted: i32 = @intFromFloat(@round(18 * proportion));
    const button = if (long < 2 * wanted) @divTrunc(long, 2) else wanted;
    const track = if (long <= 2 * button) 0 else long - 2 * button;
    // `ThumbThickness`: as much thinner than the bar on either side.
    const thumb_wanted: i32 = @intFromFloat(@round(9 * proportion));
    const across = thumb_wanted - @rem(thick - thumb_wanted, 2);
    var out = BarParts{
        .button = button * u,
        .track_at = button * u,
        .track = track * u,
        .across_at = @divTrunc(thick - across, 2) * u,
        .across = across * u,
    };
    const s = box.scroll orelse return out;
    const port = box.scrollport();
    const seen: f32 = @floatFromInt(if (vertical) port[3] else port[2]);
    const whole: f32 = @floatFromInt(if (vertical) s.height else s.width);
    const at: f32 = @floatFromInt(if (vertical) s.y else s.x);
    const most = whole - seen;
    if (most <= 0 or whole <= 0 or track <= 0) return out;
    const least: i32 = @intFromFloat(17 * proportion);
    const proportional: i32 = @intFromFloat(@round(seen / whole * @as(f32, @floatFromInt(track))));
    const length_of = @min(@max(proportional, least), track);
    const place = @max(0, at) * @as(f32, @floatFromInt(track - length_of)) / most;
    const moved: i32 = if (place > 0 and place < 1) 1 else @intFromFloat(@min(place, @as(f32, @floatFromInt(track))));
    out.thumb_at = (button + moved) * u;
    out.thumb = length_of * u;
    return out;
}

/// Where a scroll bar's thumb is, `item` a `thumb` - its bar -, the bar
/// across: what a press finds it at. Null where the content fits: no
/// thumb.
pub fn thumbOf(item: *const Item) ?Area {
    const parts = barParts(item.box, item.vertical, if (item.vertical) item.height else item.width, if (item.vertical) item.width else item.height);
    if (parts.thumb <= 0) return null;
    if (item.vertical) return .{ .x = item.x, .y = item.y + parts.thumb_at, .width = item.width, .height = parts.thumb };
    return .{ .x = item.x + parts.thumb_at, .y = item.y, .width = parts.thumb, .height = item.height };
}

/// A scroll bar's colours (`scrollbar-color`): its track's - its arrow
/// buttons' and its corner's too - and its thumb's - its arrows' too -;
/// Chrome's own where it is `auto`, the light scheme's or the dark's.
pub const BarColours = struct { track: u32, thumb: u32 };

pub fn barColours(box: *const Box, prefers_dark: bool) BarColours {
    const style = barStyle(box);
    const st = style.layout;
    if (!st.scrollbar_color_auto) return .{ .track = colourOf(style, st.scrollbar_track), .thumb = colourOf(style, st.scrollbar_thumb) };
    // css.library's used scheme: dark where only dark is named, or both
    // are and the user prefers it.
    const scheme = style.text.color_scheme;
    const dark = scheme.dark and (!scheme.light or prefers_dark);
    if (dark) return .{ .track = bar_dark_track, .thumb = bar_dark_thumb };
    return .{ .track = bar_light_track, .thumb = bar_light_thumb };
}

/// The style a box's bars take their colours from: its own, a frame's
/// its page's root's - the viewport's bars' - (CSS Scrollbars 1's
/// propagation from the root, since 1.75).
fn barStyle(box: *const Box) *const css.Style {
    if (box.nested) |f| if (f.page) |inner| if (inner.root) |r| return r.style;
    return box.style;
}

/// Chrome's own bars' colours, as its headless shell draws them.
pub const bar_light_track: u32 = 0xFFFCFCFC;

pub const bar_light_thumb: u32 = 0xFF8B8B8B;

pub const bar_light_pressed: u32 = 0xFF636363;

pub const bar_dark_track: u32 = 0xFF2C2C2C;

pub const bar_dark_thumb: u32 = 0xFF9F9F9F;

pub const bar_dark_pressed: u32 = 0xFFD1D1D1;

/// A bar's thumb's or arrow's colour while it is pressed
/// (`SetBarState`): Chrome's own darker - lighter in the dark scheme -;
/// a page's own `scrollbar-color` blended towards white where it is
/// dark, towards Chrome's darkest grey (#202124) where not, until the
/// two stand 1.8 to 1 apart in contrast (ui's `BlendForMinContrast`).
pub fn pressedColour(box: *const Box, colour: u32) u32 {
    if (box.style.layout.scrollbar_color_auto) {
        if (colour == bar_light_thumb) return bar_light_pressed;
        if (colour == bar_dark_thumb) return bar_dark_pressed;
    }
    const dark = luminance(colour) < 0.211692036;
    const target: u32 = if (dark) 0xFFFFFF else 0x202124;
    // The least share of the target, of 255, that stands far enough
    // apart, as ui's search for it finds it.
    var low: u32 = 0;
    var high: u32 = 256;
    var best: u32 = target;
    while (low < high) {
        const share = (low + high) / 2;
        const mixed = mixedBy(target, colour, share);
        if (contrast(mixed, colour) < 1.8) {
            low = share + 1;
        } else {
            best = mixed;
            high = share;
        }
    }
    return (colour & 0xFF000000) | (best & 0xFFFFFF);
}

/// `share` of 255 of `over` laid on `under`, each channel rounded.
pub fn mixedBy(over: u32, under: u32, share: u32) u32 {
    const a: f32 = @as(f32, @floatFromInt(share)) / 255;
    var out: u32 = 0;
    var shift: u5 = 0;
    while (shift < 24) : (shift += 8) {
        const f: f32 = @floatFromInt((over >> shift) & 0xFF);
        const b: f32 = @floatFromInt((under >> shift) & 0xFF);
        out |= @as(u32, @intFromFloat(f * a + b * (1 - a) + 0.5)) << shift;
    }
    return out;
}

/// A colour's relative luminance (WCAG 2's).
pub fn luminance(colour: u32) f32 {
    const Channel = struct {
        fn linear(v: u32) f32 {
            const c: f32 = @as(f32, @floatFromInt(v & 0xFF)) / 255;
            return if (c <= 0.04045) c / 12.92 else std.math.pow(f32, (c + 0.055) / 1.055, 2.4);
        }
    };
    return 0.2126 * Channel.linear(colour >> 16) + 0.7152 * Channel.linear(colour >> 8) + 0.0722 * Channel.linear(colour);
}

/// How far apart two colours stand in contrast (WCAG 2's ratio).
pub fn contrast(a: u32, b: u32) f32 {
    const la = luminance(a);
    const lb = luminance(b);
    return (@max(la, lb) + 0.05) / (@min(la, lb) + 0.05);
}

/// The coverage of a thumb's rounded ends, of 255, as Skia smooths the
/// 9-pixel thumb of a 15-pixel bar and the 6 of a thin one, measured on
/// Chrome's headless shell: by row from the end - the top's and the
/// bottom's of a vertical thumb, the left's and the right's of a
/// horizontal one -, each across the thumb.
pub const Ends = struct { rows: usize, across: usize, first: [5][9]u8, last: [5][9]u8 };

pub const ends_v = Ends{ .rows = 5, .across = 9, .first = .{
    .{ 0, 9, 144, 219, 248, 219, 142, 9, 0 },
    .{ 56, 217, 255, 255, 255, 255, 255, 214, 50 },
    .{ 129, 255, 255, 255, 255, 255, 255, 255, 129 },
    .{ 217, 255, 255, 255, 255, 255, 255, 255, 199 },
    .{ 248, 255, 255, 255, 255, 255, 255, 255, 241 },
}, .last = .{
    .{ 0, 9, 142, 219, 248, 219, 142, 9, 0 },
    .{ 7, 205, 255, 255, 255, 255, 255, 208, 7 },
    .{ 129, 255, 255, 255, 255, 255, 255, 255, 126 },
    .{ 217, 255, 255, 255, 255, 255, 255, 255, 199 },
    .{ 255, 255, 255, 255, 255, 255, 255, 255, 255 },
} };

pub const ends_h = Ends{ .rows = 5, .across = 9, .first = .{
    .{ 0, 56, 129, 217, 248, 217, 129, 7, 0 },
    .{ 9, 217, 255, 255, 255, 255, 255, 205, 9 },
    .{ 144, 255, 255, 255, 255, 255, 255, 255, 142 },
    .{ 219, 255, 255, 255, 255, 255, 255, 255, 219 },
    .{ 255, 255, 255, 255, 255, 255, 255, 255, 255 },
}, .last = .{
    .{ 0, 50, 129, 199, 241, 199, 126, 7, 0 },
    .{ 9, 214, 255, 255, 255, 255, 255, 208, 9 },
    .{ 142, 255, 255, 255, 255, 255, 255, 255, 142 },
    .{ 219, 255, 255, 255, 255, 255, 255, 255, 219 },
    .{ 255, 255, 255, 255, 255, 255, 255, 255, 255 },
} };

pub const ends_thin_v = Ends{ .rows = 3, .across = 6, .first = .{
    .{ 25, 162, 232, 232, 162, 25, 0, 0, 0 },
    .{ 167, 255, 255, 255, 255, 167, 0, 0, 0 },
    .{ 241, 255, 255, 255, 255, 241, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
}, .last = .{
    .{ 25, 162, 232, 232, 162, 25, 0, 0, 0 },
    .{ 167, 255, 255, 255, 255, 167, 0, 0, 0 },
    .{ 241, 255, 255, 255, 255, 241, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
} };

pub const ends_thin_h = Ends{ .rows = 3, .across = 6, .first = .{
    .{ 25, 167, 241, 241, 167, 25, 0, 0, 0 },
    .{ 162, 255, 255, 255, 255, 162, 0, 0, 0 },
    .{ 232, 255, 255, 255, 255, 232, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
}, .last = .{
    .{ 25, 167, 241, 241, 167, 25, 0, 0, 0 },
    .{ 162, 255, 255, 255, 255, 162, 0, 0, 0 },
    .{ 232, 255, 255, 255, 255, 232, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
} };

/// A bar item (`thumb`) drawn as Chrome draws its bar over the track
/// painted under it: its two arrows and its thumb, each in its pressed
/// colour where it is the part pressed (`SetBarState`); in whole
/// pixels, (`bar_x`, `bar_y`) the bar's top left, by `fill(context, x0,
/// y0, x1, y1, colour)` - a colour with less than full alpha laid over
/// what is there.
pub fn drawBar(item: *const Item, bar_x: i32, bar_y: i32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    const u = seam.unit;
    const box = item.box;
    const vertical = item.vertical;
    const long = @divTrunc(if (vertical) item.height else item.width, u);
    const thick = @divTrunc(if (vertical) item.width else item.height, u);
    // Each of its parts as a box of its style where it has them (since
    // 1.79).
    if (custom_bars.of(box)) |c| return custom_bars.draw(c, box, vertical, long, thick, bar_x, bar_y, context, fill);
    const parts = barParts(box, vertical, if (vertical) item.height else item.width, if (vertical) item.width else item.height);
    const pressed: u32 = if (box.scroll) |s| s.pressed else 0;
    const button = @divTrunc(parts.button, u);
    if (button > 0) {
        const back: u32 = if (vertical) sdk_html.HTMLHP_ARROW_UP else sdk_html.HTMLHP_ARROW_LEFT;
        const forth: u32 = if (vertical) sdk_html.HTMLHP_ARROW_DOWN else sdk_html.HTMLHP_ARROW_RIGHT;
        for ([2]u32{ back, forth }) |part| {
            const start = if (part == back) 0 else long - button;
            const x0 = if (vertical) bar_x else bar_x + start;
            const y0 = if (vertical) bar_y + start else bar_y;
            const w = if (vertical) thick else button;
            const h = if (vertical) button else thick;
            const down = pressed == part;
            drawArrow(x0, y0, w, h, part, down, if (down) pressedColour(box, item.colour) else item.colour, context, fill);
        }
    }
    if (parts.thumb <= 0) return;
    const thumb_pressed = pressed == (if (vertical) sdk_html.HTMLHP_THUMB_V else sdk_html.HTMLHP_THUMB_H);
    const colour = if (thumb_pressed) pressedColour(box, item.colour) else item.colour;
    const thumb_from = @divTrunc(parts.thumb_at, u);
    const length = @divTrunc(parts.thumb, u);
    const across_at = @divTrunc(parts.across_at, u);
    const across = @divTrunc(parts.across, u);
    const ends: ?*const Ends = if (across == 9 and length >= 10)
        (if (vertical) &ends_v else &ends_h)
    else if (across == 6 and length >= 6)
        (if (vertical) &ends_thin_v else &ends_thin_h)
    else
        null;
    // In the thumb's own frame: `a` along the bar, `c` across it.
    const Thumb = struct {
        x: i32,
        y: i32,
        vertical: bool,
        fn put(t: @This(), ctx: @TypeOf(context), a0: i32, c0: i32, a1: i32, c1: i32, col: u32) void {
            if (t.vertical) fill(ctx, t.x + c0, t.y + a0, t.x + c1, t.y + a1, col) else fill(ctx, t.x + a0, t.y + c0, t.x + a1, t.y + c1, col);
        }
    };
    const t = Thumb{ .x = if (vertical) bar_x + across_at else bar_x + thumb_from, .y = if (vertical) bar_y + thumb_from else bar_y + across_at, .vertical = vertical };
    if (ends) |e| {
        const rows: i32 = @intCast(e.rows);
        t.put(context, rows, 0, length - rows, across, colour);
        for (0..e.rows) |r| {
            const ri: i32 = @intCast(r);
            putRow(t, context, ri, &e.first[r], e.across, colour);
            putRow(t, context, length - 1 - ri, &e.last[r], e.across, colour);
        }
        return;
    }
    // Short of its ends' rows - a track shorter than the least thumb -:
    // a rounded rectangle as round as it is thin, each pixel covered as
    // much as 16 points in it are.
    const radius: f32 = @as(f32, @floatFromInt(@min(length, across))) / 2;
    var a: i32 = 0;
    while (a < length) : (a += 1) {
        var c: i32 = 0;
        while (c < across) : (c += 1) {
            var count: u32 = 0;
            for (0..4) |i| {
                for (0..4) |j| {
                    const pa = @as(f32, @floatFromInt(a)) + (@as(f32, @floatFromInt(i)) + 0.5) / 4;
                    const pc = @as(f32, @floatFromInt(c)) + (@as(f32, @floatFromInt(j)) + 0.5) / 4;
                    if (inRounded(pa, pc, @floatFromInt(length), @floatFromInt(across), radius)) count += 1;
                }
            }
            if (count > 0) t.put(context, a, c, a + 1, c + 1, shareOf(colour, @intCast(count * 255 / 16)));
        }
    }
}

/// A vertical thumb of a bar 15 wide, 9 across from (`x`, `y`) and
/// `length` long, its ends rounded as `drawBar` rounds them (since 1.64:
/// a media list's bar).
pub fn thumbRows(x: i32, y: i32, length: i32, colour: u32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    const Thumb = struct {
        x: i32,
        y: i32,
        fn put(t: @This(), ctx: @TypeOf(context), a0: i32, c0: i32, a1: i32, c1: i32, col: u32) void {
            fill(ctx, t.x + c0, t.y + a0, t.x + c1, t.y + a1, col);
        }
    };
    const t = Thumb{ .x = x, .y = y };
    if (length < 10) {
        t.put(context, 0, 0, length, 9, colour);
        return;
    }
    const e = &ends_v;
    const rows: i32 = @intCast(e.rows);
    t.put(context, rows, 0, length - rows, 9, colour);
    for (0..e.rows) |r| {
        const ri: i32 = @intCast(r);
        putRow(t, context, ri, &e.first[r], e.across, colour);
        putRow(t, context, length - 1 - ri, &e.last[r], e.across, colour);
    }
}

/// One row of a thumb's end across it, from `table`'s shares, each run
/// of one share as one rectangle.
pub fn putRow(t: anytype, context: anytype, a: i32, row: *const [9]u8, across: usize, colour: u32) void {
    var c: usize = 0;
    while (c < across) {
        var end = c + 1;
        while (end < across and row[end] == row[c]) end += 1;
        if (row[c] > 0) t.put(context, a, @intCast(c), a + 1, @intCast(end), if (row[c] == 255) colour else shareOf(colour, row[c]));
        c = end;
    }
}

/// Whether a point is in a `w` by `h` rectangle at 0, 0 with every
/// corner rounded by `r`.
pub fn inRounded(x: f32, y: f32, w: f32, h: f32, r: f32) bool {
    const cx = std.math.clamp(x, r, w - r);
    const cy = std.math.clamp(y, r, h - r);
    const dx = x - cx;
    const dy = y - cy;
    return dx * dx + dy * dy <= r * r;
}

/// A bar's arrow, in its button `w` by `h` at (`x0`, `y0`), as Chrome
/// draws one where it has no font of arrows (Fluent's `GetArrowRect`,
/// the base theme's `PathForArrow`): a triangle 9 pixels on its side -
/// 7 while pressed - as the button is to 18 pixels, centred in it and a
/// pixel towards its end, filled unsmoothed - each pixel whose middle it
/// holds.
pub fn drawArrow(x0: i32, y0: i32, w: i32, h: i32, part: u32, pressed: bool, colour: u32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    if (w <= 0 or h <= 0) return;
    const least = @min(w, h);
    const scale: f32 = @as(f32, @floatFromInt(@max(w, h))) / 18;
    const unscaled: f32 = if (pressed) 7 else 9;
    var side: i32 = @intFromFloat(@ceil(unscaled * scale));
    side += @rem(least - side, 2);
    const aw: f32 = @floatFromInt(@min(w, side));
    const ah: f32 = @floatFromInt(@min(h, side));
    var ax: f32 = @floor((@as(f32, @floatFromInt(w)) - aw) / 2);
    var ay: f32 = @floor((@as(f32, @floatFromInt(h)) - ah) / 2);
    const back = part == sdk_html.HTMLHP_ARROW_UP or part == sdk_html.HTMLHP_ARROW_LEFT;
    const offset = @round((if (back) @as(f32, -1) else 1) * scale);
    const up_down = part == sdk_html.HTMLHP_ARROW_UP or part == sdk_html.HTMLHP_ARROW_DOWN;
    if (up_down) ay += offset else ax += offset;
    var pts: [3][2]f32 = undefined;
    if (up_down) {
        const rise: i32 = @divTrunc(@as(i32, @intFromFloat(@round(ah))), 2) + 1;
        const base_y = ay + ah - @as(f32, @floatFromInt(@divTrunc(rise, 2))) + 1;
        pts = .{ .{ ax, base_y }, .{ ax + aw, base_y }, .{ ax + aw / 2, base_y - @as(f32, @floatFromInt(rise)) } };
        if (part == sdk_html.HTMLHP_ARROW_DOWN) {
            const cy = ay + ah / 2;
            for (&pts) |*q| q[1] = 2 * cy - q[1];
        }
    } else {
        const run: i32 = @divTrunc(@as(i32, @intFromFloat(@round(aw))), 2) + 1;
        const base_x = ax + @as(f32, @floatFromInt(@divTrunc(run, 2)));
        pts = .{ .{ base_x, ay }, .{ base_x, ay + ah }, .{ base_x + @as(f32, @floatFromInt(run)), ay + ah / 2 } };
        if (part == sdk_html.HTMLHP_ARROW_LEFT) {
            const cx = ax + aw / 2;
            for (&pts) |*q| q[0] = 2 * cx - q[0];
        }
    }
    var y: i32 = 0;
    while (y < h) : (y += 1) {
        var x: i32 = 0;
        while (x < w) {
            if (!inTriangle(pts, @as(f32, @floatFromInt(x)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5)) {
                x += 1;
                continue;
            }
            var end = x + 1;
            while (end < w and inTriangle(pts, @as(f32, @floatFromInt(end)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5)) end += 1;
            fill(context, x0 + x, y0 + y, x0 + end, y0 + y + 1, colour);
            x = end;
        }
    }
}

/// Whether a point is in a triangle or on its edge.
pub fn inTriangle(pts: [3][2]f32, x: f32, y: f32) bool {
    const Side = struct {
        fn of(a: [2]f32, b: [2]f32, px: f32, py: f32) f32 {
            return (px - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (py - b[1]);
        }
    };
    const d1 = Side.of(pts[0], pts[1], x, y);
    const d2 = Side.of(pts[1], pts[2], x, y);
    const d3 = Side.of(pts[2], pts[0], x, y);
    const negative = d1 < 0 or d2 < 0 or d3 < 0;
    const positive = d1 > 0 or d2 > 0 or d3 > 0;
    return !(negative and positive);
}

/// Where a scroll container's bars are, from its border box's corner,
/// in 64ths (`barPlaces`): each bar's track, its corner, null for what
/// it has not.
pub const BarPlaces = struct {
    v: ?Area = null,
    h: ?Area = null,
    /// The corner where its two bars meet; or, where it resizes, its
    /// resizer's (`resizer`) - where they would meet, as thick as the
    /// bar it has, 15 pixels square with none.
    corner: ?Area = null,
    resizer: bool = false,
};

/// Where a scroll container's bars and its corner are, as Blink places
/// them (its `CornerRect`, `HorizontalScrollbarStart`): the vertical bar
/// down its right side - its left, right to left - and the horizontal
/// one along its bottom, within its border; where it resizes (`resize`)
/// and is shown, its resizer's corner at their end, the bottom right of
/// its padding box - its bottom left right to left -, which a bar alone
/// is shortened by (since 1.44). Not a `::before`'s or an `::after`'s,
/// which `resize` does not apply to (CSS UI 4's 5.1; as Chrome 158 has
/// it, since 1.56).
pub fn barPlaces(box: *const Box) BarPlaces {
    const s = box.scroll orelse return .{};
    const port = box.scrollport();
    const resizes = box.style.ui.resize != .none and !box.flags.hidden and box.pseudo == .none;
    // Saturating, as the layout's sizes are: a fieldset's scrollport is
    // below its legend (`Box.scrollport`), however far down that reaches.
    const pad_left = port[0] -| (if (s.bar_left) s.bar_v else 0);
    const pad_right = port[0] +| port[2] +| (if (s.bar_left) 0 else s.bar_v);
    const pad_bottom = port[1] +| port[3] +| s.bar_h;
    var out = BarPlaces{ .resizer = resizes };
    if (resizes or (s.bar_v > 0 and s.bar_h > 0)) {
        const w = if (s.bar_v > 0) s.bar_v else if (s.bar_h > 0) s.bar_h else 15 * seam.unit;
        const h = if (s.bar_h > 0) s.bar_h else if (s.bar_v > 0) s.bar_v else 15 * seam.unit;
        out.corner = .{ .x = if (s.bar_left) pad_left else pad_right -| w, .y = pad_bottom -| h, .width = w, .height = h };
    }
    if (s.bar_v > 0) {
        const short = if (resizes and s.bar_h == 0) out.corner.?.height else 0;
        out.v = .{ .x = if (s.bar_left) pad_left else pad_right -| s.bar_v, .y = port[1], .width = s.bar_v, .height = @max(0, port[3] -| short) };
    }
    if (s.bar_h > 0) {
        const short = if (resizes and s.bar_v == 0) out.corner.?.width else 0;
        out.h = .{ .x = port[0] +| (if (s.bar_left) short else 0), .y = port[1] +| port[3], .width = @max(0, port[2] -| short), .height = s.bar_h };
    }
    return out;
}

/// Which way a box resizes (`resize`; Blink's `UsedResize`): `block` and
/// `inline` as its writing mode turns them; null for none.
pub fn usedResize(box: *const Box) ?enum { both, horizontal, vertical } {
    const across = !box_mod.Frame.of(box.style.text.writing_mode).vertical();
    return switch (box.style.ui.resize) {
        .none => null,
        .both => .both,
        .horizontal => .horizontal,
        .vertical => .vertical,
        .block => if (across) .vertical else .horizontal,
        .@"inline" => if (across) .horizontal else .vertical,
    };
}

/// A field's frame as the system draws it (`nativeLook`): its ground
/// within a line of its border's colour, the corners rounded, as
/// Chrome draws them:
/// - a line of text, a search field, a textarea, a select's button
///   as its theme's `NativeThemeBase::PaintTextField` (since 1.45):
///   a rectangle 2 pixels round half a pixel in, stroked a pixel
///   wide without smoothing - each corner's pixel left out, the
///   ground square within it;
/// - a button and a colour's as its `PaintButton` (since 1.47): the
///   same rectangle filled and stroked smoothed, the line - a pixel
///   wide - as Skia's hairline: at whole pixels a line along each
///   edge, the ground within and each corner as Chrome covers it
///   (`button_corner`); a ground alone, square, for one less than 5
///   pixels across or down, as `PaintButton` has it, and for one of
///   5 the rectangle's line 2.5 round at the box's edge and 1.5 a
///   pixel in;
/// - a list as its sheet's border 2 pixels round: the same, its
///   corners as Chrome's (`list_corner`), 2 round and 1 within one
///   less than 6 pixels.
pub fn fieldFrame(p: *Painter, box: *const Box, st: *const css.Style, own: Area) Error!void {
    var ground = colourOf(st, st.background.color);
    var frame = colourOf(st, st.edges.border_color[top]);
    // Disabled: in Chrome's own colours, not the sheet's (since
    // 1.57) - a field's ground its lighter layer under its white, a
    // button's under its fill, their lines faded; in the dark scheme
    // grey -; a list in the sheet's, its faded line over its ground.
    // A scroll button (since 1.77) disabled at its scroller's end: by
    // its sheet's faded ground, `::scroll-button(*):disabled`'s.
    const disabled = if (box.pseudo.scrollButton()) ground >> 24 == 0x4D else if (box.node) |node| fields.isDisabled(node) else false;
    if (disabled) {
        if (box.field == .list) {
            frame = laidOver(frame, ground);
        } else {
            const dark = ground == 0xFF3B3B3B or ground == 0x4D3B3B3B or ground == 0x4D130101;
            const field = box.field == .text or box.field == .textarea or box.field == .menu;
            ground = if (dark) (if (field) 0xFF3B3B3B else 0xFF363636) else (if (field) 0xADF5F5F5 else 0x70D8D8D8);
            frame = if (dark) (if (field) 0xFF626262 else 0xFF363636) else (if (field) 0x5E7F7F7F else 0x75999999);
        }
    }
    if (box.field == .text or box.field == .textarea or box.field == .menu) {
        const u = seam.unit;
        const x0 = snapped(own.x);
        const y0 = snapped(own.y);
        const w = snapped(own.x + own.width) - x0;
        const h = snapped(own.y + own.height) - y0;
        if (w < 2 * u or h < 2 * u) return;
        if (box.zoom != 1) return p.zoomedFrame(box, x0, y0, w, h, ground, frame);
        try p.rect(box, x0 + u, y0 + u, w - 2 * u, h - 2 * u, ground);
        try p.rect(box, x0 + u, y0, w - 2 * u, u, frame);
        try p.rect(box, x0 + u, y0 + h - u, w - 2 * u, u, frame);
        try p.rect(box, x0, y0 + u, u, h - 2 * u, frame);
        try p.rect(box, x0 + w - u, y0 + u, u, h - 2 * u, frame);
        return;
    }
    const u = seam.unit;
    const x0 = snapped(own.x);
    const y0 = snapped(own.y);
    const w = snapped(own.x + own.width) - x0;
    const h = snapped(own.y + own.height) - y0;
    const list = box.field == .list;
    if (!list and (w < 5 * u or h < 5 * u)) return p.rect(box, x0, y0, w, h, ground);
    if (box.zoom != 1) return p.zoomedButton(box, st, own, ground, frame, list);
    if (w >= 6 * u and h >= 6 * u) return p.cornered(box, x0, y0, w, h, ground, frame, if (list) &list_corner else &button_corner);
    var r = p.roundOf(box, st, own, all_sides, true) orelse return;
    const grounds = [4]u32{ ground, ground, ground, ground };
    const frames = [4]u32{ frame, frame, frame, frame };
    if (list) {
        r.outer.radii = @splat(.{ 2, 2 });
        r.outer = r.outer.fitted();
        try p.roundFill(box, r, r.outer, null, grounds, @splat(.solid));
        const inner = insetRound(r.outer, 1, 1);
        if (inner.width > 0 and inner.height > 0) try p.roundFill(box, r, r.outer, inner, frames, @splat(.solid));
        return;
    }
    r.outer.radii = @splat(.{ 2.5, 2.5 });
    r.outer = r.outer.fitted();
    try p.roundFill(box, r, insetRound(r.outer, 0.5, 2), null, grounds, @splat(.solid));
    try p.roundFill(box, r, r.outer, insetRound(r.outer, 1, 1.5), frames, @splat(.solid));
}

/// A button's, a colour's or a list's frame at a zoom (since 1.67):
/// a button's and a colour's as Chrome 159 zooms `PaintButton` - its
/// line the zoom wide and its rectangle half the line in, twice the
/// zoom round, each to a whole pixel down and at least one, filled
/// and stroked smoothed; a list's as CSS zooms its sheet's border,
/// as wide as its border and twice the zoom round.
pub fn zoomedButton(p: *Painter, box: *const Box, st: *const css.Style, own: Area, ground: u32, frame: u32, list: bool) Error!void {
    const z: f32 = box.zoom;
    var r = p.roundOf(box, st, own, all_sides, true) orelse return;
    const grounds = [4]u32{ ground, ground, ground, ground };
    const frames = [4]u32{ frame, frame, frame, frame };
    if (list) {
        const width: f32 = @as(f32, @floatFromInt(box.border[top])) / seam.unit;
        const radius = 2 * z;
        r.outer.radii = @splat(.{ radius, radius });
        r.outer = r.outer.fitted();
        try p.roundFill(box, r, r.outer, null, grounds, @splat(.solid));
        const inner = insetRound(r.outer, width, @max(radius - width, 0));
        if (inner.width > 0 and inner.height > 0) try p.roundFill(box, r, r.outer, inner, frames, @splat(.solid));
        return;
    }
    const stroke = @max(@floor(z), 1);
    const radius = @max(@floor(2 * z), 1);
    r.outer.radii = @splat(.{ radius + stroke / 2, radius + stroke / 2 });
    r.outer = r.outer.fitted();
    try p.roundFill(box, r, insetRound(r.outer, stroke / 2, radius), null, grounds, @splat(.solid));
    const inner = insetRound(r.outer, stroke, @max(radius - stroke / 2, 0));
    if (inner.width > 0 and inner.height > 0) try p.roundFill(box, r, r.outer, inner, frames, @splat(.solid));
}

/// A line of text's, a textarea's or a select's frame at a zoom
/// (since 1.62), as Chrome zooms `PaintTextField`'s: its rectangle
/// half the line in, 2 × zoom round, stroked `zoom` wide without
/// smoothing - a pixel of the line where its centre is -, the ground
/// square within the line's whole pixels. `w` by `h` whole pixels at
/// (`x0`, `y0`).
pub fn zoomedFrame(p: *Painter, box: *const Box, x0: i32, y0: i32, w: i32, h: i32, ground: u32, frame: u32) Error!void {
    const u = seam.unit;
    const z: f64 = box.zoom;
    const wp = @divTrunc(w, u);
    const hp = @divTrunc(h, u);
    // The line's whole pixels along a straight side.
    const thick: i32 = @max(1, @as(i32, @intFromFloat(@ceil(z - 0.5))));
    if (wp <= 2 * thick or hp <= 2 * thick) return p.rect(box, x0, y0, w, h, frame);
    try p.rect(box, x0 + thick * u, y0 + thick * u, w - 2 * thick * u, h - 2 * thick * u, ground);
    // The corners' centres from the edges, the line's outer and
    // inner edges round them.
    const centre = 2.5 * z;
    const outer = 2.5 * z;
    const inner = 1.5 * z;
    // The rows by a corner, at the top and at the bottom.
    const rows: i32 = @min(@divTrunc(hp, 2), @as(i32, @intFromFloat(@ceil(centre - 0.5))));
    var j: i32 = 0;
    while (j < hp) : (j += 1) {
        if (j == rows and hp - rows > rows) {
            // Between the corners: the straight sides.
            try p.rect(box, x0, y0 + rows * u, thick * u, (hp - 2 * rows) * u, frame);
            try p.rect(box, x0 + w - thick * u, y0 + rows * u, thick * u, (hp - 2 * rows) * u, frame);
            j = hp - rows - 1;
            continue;
        }
        const cy = @as(f64, @floatFromInt(@min(j, hp - 1 - j))) + 0.5;
        const dy = centre - cy;
        if (dy >= outer) continue;
        const xo: f64 = if (dy > 0) centre - @sqrt(outer * outer - dy * dy) else 0;
        const start: i32 = @intFromFloat(@ceil(xo - 0.5));
        // A row the inner edge does not reach: the line all along.
        var end: i32 = wp - start;
        if (dy <= 0) {
            end = thick;
        } else if (dy < inner) {
            end = @intFromFloat(@ceil(centre - @sqrt(inner * inner - dy * dy) - 0.5));
        }
        const y = y0 + j * u;
        if (end >= wp - start) {
            try p.rect(box, x0 + start * u, y, (wp - 2 * start) * u, u, frame);
        } else if (end > start) {
            try p.rect(box, x0 + start * u, y, (end - start) * u, u, frame);
            try p.rect(box, x0 + w - end * u, y, (end - start) * u, u, frame);
        }
    }
}

/// A field's frame of whole pixels `w` by `h` at (`x0`, `y0`), at
/// least 6 each: a line of `frame` along each edge between its
/// corners, `ground` within, each corner's three by three pixels as
/// `corner` covers them - the ground's share under the line's.
pub fn cornered(p: *Painter, box: *const Box, x0: i32, y0: i32, w: i32, h: i32, ground: u32, frame: u32, corner: *const Corner) Error!void {
    const u = seam.unit;
    try p.rect(box, x0 + u, y0 + u, w - 2 * u, h - 2 * u, ground);
    try p.rect(box, x0 + 3 * u, y0, w - 6 * u, u, frame);
    try p.rect(box, x0 + 3 * u, y0 + h - u, w - 6 * u, u, frame);
    try p.rect(box, x0, y0 + 3 * u, u, h - 6 * u, frame);
    try p.rect(box, x0 + w - u, y0 + 3 * u, u, h - 6 * u, frame);
    for ([_][2]bool{ .{ false, false }, .{ true, false }, .{ false, true }, .{ true, true } }) |at| {
        for (corner, 0..) |row, down| {
            for (row, 0..) |cover, across| {
                const i: i32 = @intCast(across);
                const j: i32 = @intCast(down);
                const x = if (at[0]) x0 + w - u - i * u else x0 + i * u;
                const y = if (at[1]) y0 + h - u - j * u else y0 + j * u;
                // Within, the ground is there already.
                if ((i == 0 or j == 0) and cover[1] > 0) try p.rect(box, x, y, u, u, shareOf(ground, cover[1]));
                if (cover[0] > 0) try p.rect(box, x, y, u, u, shareOf(frame, cover[0]));
            }
        }
    }
}

/// A select's arrow, in the room its inner block keeps at its end
/// (`fields.arrowRoom`), in its text's colour: at the end of its
/// column in a vertical writing mode (since 1.32).
pub fn selectArrow(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32) Error!void {
    const room = fields.menuRoom(box.zoom).end;
    const inner_top = y + box.border[top] + box.padding[top];
    const inner_h = box.height - box.border[top] - box.padding[top] - box.border[bottom] - box.padding[bottom];
    const arrow = fx_mod.Widget{ .kind = .arrow, .x = 0, .y = 0, .width = 0, .height = 0, .accent = st.text.color.argb, .zoom = box.zoom };
    const f = box_mod.Frame.of(st.text.writing_mode);
    if (f.vertical()) {
        const inner_left = x + box.border[left] + box.padding[left];
        const inner_w = box.width - box.border[left] - box.padding[left] - box.border[right] - box.padding[right];
        var down = arrow;
        down.column = columnOf(f);
        const at_top = (f == .lr_up) != (st.text.direction == .rtl);
        return p.addWidget(box, inner_left, if (at_top) inner_top else inner_top + inner_h - room, inner_w, room, down);
    }
    const ax = if (st.text.direction == .rtl)
        x + box.border[left] + box.padding[left]
    else
        x + box.width - box.border[right] - box.padding[right] - room;
    try p.addWidget(box, ax, inner_top, room, inner_h, arrow);
}

/// A field drawn whole in its content box (`fx.Widget`): a checkbox,
/// a radio button, a range, a meter, a progress bar, a colour's
/// swatch; under `appearance: none` nothing but a progress bar's and
/// a range's parts as Blink draws them unstyled (since 1.35).
pub fn fieldWidget(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    if (box.flags.hidden) return;
    const st = box.style;
    const plain = st.ui.appearance == .none;
    if (plain and box.field != .progress and box.field != .range) return;
    const node = box.node orelse return;
    const cx = x +| box.border[left] +| box.padding[left];
    const cy = y +| box.border[top] +| box.padding[top];
    const accent = if (st.ui.accent_color_auto) p.accent else colourOf(st, st.ui.accent_color);
    var w = fx_mod.Widget{ .kind = .checkbox, .x = 0, .y = 0, .width = 0, .height = 0, .accent = accent, .on_accent = onAccent(accent), .plain = plain };
    switch (box.field) {
        .checkbox, .radio, .range => {
            w.kind = switch (box.field) {
                .checkbox => .checkbox,
                .radio => .radio,
                else => .range,
            };
            if (box.field == .range) {
                w.value = fields.rangePosition(p.forms, node);
            } else w.checked = fields.isChecked(p.forms, node);
            const disabled = fields.isDisabled(node);
            const n = nativeColours(box, p.dark, if (st.ui.accent_color_auto) null else accent, disabled);
            w.lighten = n.lighten;
            w.ground = n.ground;
            w.frame = if (box.field == .range) n.slider_border else n.border;
            w.accent = if (box.field == .range) n.slider else n.accent;
            w.on_accent = n.ground;
            w.track = n.fill;
            // The system's accent in the light scheme where it is
            // `auto`.
            if (st.ui.accent_color_auto and !disabled and n.accent == 0xFF0075FF) {
                w.accent = p.accent;
                w.on_accent = onAccent(p.accent);
            }
        },
        .meter => {
            w.kind = .meter;
            const g = fields.meterGauge(node);
            w.value = g.at;
            // Blink's green, yellow and red.
            w.accent = switch (g.region) {
                .optimum => 0xFF107C10,
                .suboptimal => 0xFFFFB900,
                .even_less_good => 0xFFD13438,
            };
        },
        .progress => {
            w.kind = .progress;
            w.value = fields.progressPosition(node);
        },
        .color => {
            w.kind = .colour;
            w.accent = fields.colourValue(p.forms, node);
            w.frame = 0xFF777777;
            w.zoom = box.zoom;
        },
        else => return,
    }
    // A colour's swatch disabled: framed faded.
    if (w.kind == .colour and fields.isDisabled(node)) w.frame = (w.frame & 0x00FFFFFF) | 0x4D000000;
    w.rtl = st.text.direction == .rtl;
    // Down a column in a vertical writing mode (since 1.32), from its
    // inline-start side: its bottom read up, or right to left.
    const f = box_mod.Frame.of(st.text.writing_mode);
    if (f.vertical()) {
        w.column = columnOf(f);
        w.rtl = (f == .lr_up) != w.rtl;
    }
    // A range's tick marks under it (since 1.57).
    if (w.kind == .range and !plain) try p.rangeTicks(box, node, st, x, y, w.column != .across, w.rtl);
    if (w.kind == .range) return p.addRange(box, x, y, cx, cy, w);
    try p.addWidget(box, cx, cy, box.contentWidth(), box.contentHeight(), w);
}

/// A range's drawing put in the list (since 1.57): its track over its
/// border box at (`x`, `y`), as Chrome draws it, its thumb in its
/// content box at (`cx`, `cy`) (`fx.Widget.inner`) - over the whole
/// pixels round both, and round the thumb's 16 pixel square where
/// that reaches past them, as it does across a range less high.
pub fn addRange(p: *Painter, box: *const Box, x: i32, y: i32, cx: i32, cy: i32, w: fx_mod.Widget) Error!void {
    const store = p.fx orelse return;
    const bl = fx_mod.pixels(x);
    const bt = fx_mod.pixels(y);
    const br = bl + fx_mod.pixels(box.width);
    const bb = bt + fx_mod.pixels(box.height);
    if (br <= bl or bb <= bt) return;
    const il = fx_mod.pixels(cx);
    const it = fx_mod.pixels(cy);
    const ir = il + @max(0, fx_mod.pixels(box.contentWidth()));
    const ib = it + @max(0, fx_mod.pixels(box.contentHeight()));
    const thumb: i32 = 16;
    var l = @min(bl, il);
    var t = @min(bt, it);
    var r = @max(br, ir);
    var b = @max(bb, ib);
    if (w.column != .across) {
        l = @min(l, @divFloor(il + ir - thumb, 2));
        r = @max(r, @divFloor(il + ir + thumb + 1, 2));
        b = @max(b, it + thumb);
    } else {
        t = @min(t, @divFloor(it + ib - thumb, 2));
        b = @max(b, @divFloor(it + ib + thumb + 1, 2));
        r = @max(r, il + thumb);
    }
    var placed = w;
    placed.x = @floatFromInt(bl - l);
    placed.y = @floatFromInt(bt - t);
    placed.width = @floatFromInt(br - bl);
    placed.height = @floatFromInt(bb - bt);
    placed.inner = .{ .x = @floatFromInt(il - l), .y = @floatFromInt(it - t), .width = @floatFromInt(ir - il), .height = @floatFromInt(ib - it) };
    const index = try store.add(p.memory, .{ .widget = placed });
    try p.add(.{
        .kind = .effect,
        .box = box,
        .x = l * seam.unit,
        .y = t * seam.unit,
        .width = (r - l) * seam.unit,
        .height = (b - t) * seam.unit,
        .effect = index,
    });
}

/// A range's tick marks, where it has a `<datalist>` (`fields.Ticks`),
/// as Blink's `PaintSliderTicks` places them (since 1.57): 1 by 4
/// pixels in its colour; across it 7 past the middle of its border
/// box on whole pixels - before it in `sideways-rl`, its lines' under
/// side to the left -; along it where the middle of its 16 pixel
/// thumb is at that value on its track (its content box, its start
/// ceiled and its length floored to whole pixels), rounded - from
/// its end where it runs from there (`flip`).
pub fn rangeTicks(p: *Painter, box: *const Box, node: *const tree.Node, st: *const css.Style, x: i32, y: i32, down: bool, flip: bool) Error!void {
    var ticks = fields.rangeTicks(node) orelse return;
    const px: f64 = @floatFromInt(seam.unit);
    const thumb: f64 = 16;
    const near: i32 = if (down) x else y;
    const from = @round(@as(f64, @floatFromInt(near)) / px);
    const length = @round(@as(f64, @floatFromInt(near +| (if (down) box.width else box.height))) / px) - from;
    const offset: f64 = @floatFromInt(fields.tick_offset);
    const long: f64 = @floatFromInt(fields.tick_length);
    const middle = from + length / 2;
    const across = @floor(if (down and st.text.writing_mode == .sideways_rl) middle - offset - long else middle + offset);
    const start: i32 = if (down) y +| box.border[top] +| box.padding[top] else x +| box.border[left] +| box.padding[left];
    const track = @floor(@as(f64, @floatFromInt(if (down) box.contentHeight() else box.contentWidth())) / px);
    const margin = @trunc(@ceil(@as(f64, @floatFromInt(start)) / px) + (thumb - 1) / 2);
    const c: i32 = @intFromFloat(std.math.clamp(across, -1e6, 1e6));
    while (ticks.next()) |at| {
        const place = @round(margin + (track - thumb) * (if (flip) 1 - at else at));
        const a: i32 = @intFromFloat(std.math.clamp(place, -1e6, 1e6));
        if (down) {
            try p.rect(box, c * seam.unit, a * seam.unit, fields.tick_length * seam.unit, seam.unit, st.text.color.argb);
        } else try p.rect(box, a * seam.unit, c * seam.unit, seam.unit, fields.tick_length * seam.unit, st.text.color.argb);
    }
}

/// A field's drawing put in the list: over the whole pixels around
/// (`x`, `y`, `width`, `height`), in 64ths, `w` placed in them.
pub fn addWidget(p: *Painter, box: *const Box, x: i32, y: i32, width: i32, height: i32, w: fx_mod.Widget) Error!void {
    const store = p.fx orelse return;
    if (width <= 0 or height <= 0) return;
    // As large wherever it is on the pixels.
    const l = fx_mod.pixels(x);
    const t = fx_mod.pixels(y);
    const r = l + fx_mod.pixels(width);
    const b = t + fx_mod.pixels(height);
    if (r <= l or b <= t) return;
    var placed = w;
    placed.x = 0;
    placed.y = 0;
    placed.width = @floatFromInt(r - l);
    placed.height = @floatFromInt(b - t);
    const index = try store.add(p.memory, .{ .widget = placed });
    try p.add(.{
        .kind = .effect,
        .box = box,
        .x = l * seam.unit,
        .y = t * seam.unit,
        .width = (r - l) * seam.unit,
        .height = (b - t) * seam.unit,
        .effect = index,
    });
}

/// A scroll container's bars, where it shows them: each its track -
/// its arrow buttons' ground -, then its arrows and its thumb as it
/// is scrolled when drawn (`thumb`), in `scrollbar-color`'s or
/// Chrome's colours (`barColours`), and the corner where the two
/// meet; then its resizer (`grip`).
pub fn bars(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    const s = box.scroll orelse return;
    if (box.flags.hidden) return;
    if (s.bar_v > 0 or s.bar_h > 0) try p.barsOf(box, x, y);
    for (p.overlays.items()) |o| if (o.box == box) return;
    // A `::-webkit-resizer` drawn for it in its corner (`barsOf`).
    if (custom_bars.of(box)) |c| if (c.resizer != null) {
        if (barPlaces(box).corner) |corner| try p.rect(box, x +| corner.x, y +| corner.y, corner.width, corner.height, custom_bars.cornerColour(c, true));
        return;
    };
    try p.grip(box, s, x, y);
}

pub fn barsOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    const colours = barColours(box, p.dark);
    const track = colours.track;
    const thumb = colours.thumb;
    const places = barPlaces(box);
    // Bars of their parts' styles (since 1.79): each drawn whole by its
    // item (`drawBar`), the corner its `::-webkit-scrollbar-corner`'s,
    // white without one.
    if (custom_bars.of(box)) |c| {
        if (places.v) |v| try p.add(.{ .kind = .thumb, .box = box, .x = x +| v.x, .y = y +| v.y, .width = v.width, .height = v.height, .colour = thumb, .vertical = true });
        if (places.h) |h| try p.add(.{ .kind = .thumb, .box = box, .x = x +| h.x, .y = y +| h.y, .width = h.width, .height = h.height, .colour = thumb });
        if (places.corner) |k| try p.rect(box, x +| k.x, y +| k.y, k.width, k.height, custom_bars.cornerColour(c, false));
        return;
    }
    if (places.v) |v| {
        try p.rect(box, x +| v.x, y +| v.y, v.width, v.height, track);
        try p.add(.{ .kind = .thumb, .box = box, .x = x +| v.x, .y = y +| v.y, .width = v.width, .height = v.height, .colour = thumb, .vertical = true });
    }
    if (places.h) |h| {
        try p.rect(box, x +| h.x, y +| h.y, h.width, h.height, track);
        try p.add(.{ .kind = .thumb, .box = box, .x = x +| h.x, .y = y +| h.y, .width = h.width, .height = h.height, .colour = thumb });
    }
    // The corner where they meet, or beside one alone its resizer's.
    if (places.corner) |c| try p.rect(box, x +| c.x, y +| c.y, c.width, c.height, track);
}

/// A scroll container's resizer, where its `resize` gives it one
/// (CSS UI 4's 5.1), drawn as Blink draws its own (its
/// `DrawPlatformResizerImage`, as Chrome draws it at one pixel to
/// the pixel): two lines across the corner of its padding box where
/// its bars meet - bottom right; bottom left where its vertical bar
/// is on the left -, from 3 pixels in, 7 and 3 pixels long, of black
/// at 60%, each with a line of white at 60% under it, to be seen on
/// a dark ground as on a light one; whichever way it resizes. Beside
/// one bar alone, in the corner that bar is shortened by (since
/// 1.44, `barPlaces`).
pub fn grip(p: *Painter, box: *const Box, s: *const box_mod.Scroll, x: i32, y: i32) Error!void {
    const places = barPlaces(box);
    if (!places.resizer) return;
    const c = places.corner.?;
    const u = seam.unit;
    const foot = snapped(y + c.y + c.height);
    const edge = if (s.bar_left) snapped(x + c.x) else snapped(x + c.x + c.width);
    // Each from its end at the corner's side, `up` pixels up from its
    // bottom, down a pixel for each across.
    const Line = struct { up: i32, length: i32, colour: u32 };
    const strokes = [_]Line{
        .{ .up = 9, .length = 7, .colour = 0x99000000 },
        .{ .up = 5, .length = 3, .colour = 0x99000000 },
        .{ .up = 8, .length = 6, .colour = 0x99FFFFFF },
        .{ .up = 4, .length = 2, .colour = 0x99FFFFFF },
    };
    for (strokes) |l| {
        var i: i32 = 0;
        while (i < l.length) : (i += 1) {
            const at = if (s.bar_left) edge + (2 + i) * u else edge - (3 + i) * u;
            try p.rect(box, at, foot - (l.up - i) * u, u, u, l.colour);
        }
    }
}

/// A `<video>`'s or an `<audio>`'s content (row 21, since 1.58): a
/// video's poster or film's picture as `pictureIn` places it - grey
/// where it has controls and neither (`media.defaultPoster`) -, its
/// cues, and its controls over them.
pub fn mediaContent(p: *Painter, box: *const Box, node: *const tree.Node, player: *media_mod.Player, x: i32, y: i32) Error!void {
    const w = box.contentWidth();
    const h = box.contentHeight();
    const cx = x +| box.border[left] +| box.padding[left];
    const cy = y +| box.border[top] +| box.padding[top];
    player.content = .{ cx, cy, w, h };
    if (player.pip) {
        try p.pipInterstitial(box, player, cx, cy, w, h);
    } else if (box.picture) |shown| {
        try p.pictureIn(box, shown, x, y);
    } else if (media_mod.defaultPoster(player, node) and w > 0 and h > 0) {
        try p.add(.{ .kind = .rect, .box = box, .x = cx, .y = cy, .width = w, .height = h, .colour = 0xFF333333 });
    }
    // Its cues over the picture, under the controls - under the
    // interstitial of one in picture in picture, which hides them.
    if (p.cues) |c| {
        const cues = try c.laidOut(node, player, box.style, w, h);
        if (!player.pip) try p.cueBoxes(box, cues, cx, cy, w, h);
    }
    if (media_mod.hasControls(node)) try p.mediaControls(box, player, cx, cy, w, h);
}

/// A video in picture in picture (since 1.65), its content box at
/// (`cx`, `cy`), `w` by `h`, as Chrome 159 draws its interstitial:
/// black; over it its poster stretched over the box - or, where it
/// names none, the grey line Blink draws round a picture it has not
/// got - grey, blurred 5 pixels and at 40% (`grayscale(100%)
/// blur(5px) opacity(40%)`), cut to the box; and "Playing in
/// picture-in-picture" at its top left, white at 0.8, wrapped after
/// a space or a hyphen within its margins (`controls.pip_message`).
pub fn pipInterstitial(p: *Painter, box: *const Box, player: *const media_mod.Player, cx: i32, cy: i32, w: i32, h: i32) Error!void {
    if (w <= 0 or h <= 0) return;
    try p.add(.{ .kind = .rect, .box = box, .x = cx, .y = cy, .width = w, .height = h, .colour = 0xFF000000 });
    if (p.fx) |store| {
        try p.pushClip(box, .{ .x = cx, .y = cy, .width = w, .height = h });
        const start: u32 = @intCast(store.filters.len);
        try store.filters.append(p.memory, .{ .kind = .grayscale, .amount = 1 });
        try store.filters.append(p.memory, .{ .kind = .blur, .deviation = 5 });
        try store.filters.append(p.memory, .{ .kind = .opacity, .amount = 0.4 });
        const index = try store.add(p.memory, .{ .group = .{ .filters = .{ start, 3 } } });
        try p.add(.{ .kind = .group, .box = box, .x = fx_mod.pixels(cx) * seam.unit, .y = fx_mod.pixels(cy) * seam.unit, .width = w, .height = h, .effect = index });
        if (player.backdrop) |poster| {
            try p.add(.{ .kind = .picture, .box = box, .x = cx, .y = cy, .width = w, .height = h, .picture = if (p.pictures) |pictures| pictures.in(poster, w, h) else poster.handle });
        } else {
            const x0 = snappedSat(cx);
            const y0 = snappedSat(cy);
            const cw = snappedSat(cx +| w) -| x0;
            const ch = snappedSat(cy +| h) -| y0;
            const one = seam.unit;
            if (cw > 2 * one and ch > 2 * one) {
                const edges = [4]Area{
                    .{ .x = x0, .y = y0, .width = cw, .height = one },
                    .{ .x = x0, .y = y0 +| ch -| one, .width = cw, .height = one },
                    .{ .x = x0, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
                    .{ .x = x0 +| cw -| one, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
                };
                for (edges) |a| try p.add(.{ .kind = .rect, .box = box, .x = a.x, .y = a.y, .width = a.width, .height = a.height, .colour = 0xFFC0C0C0 });
            }
        }
        try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
        try p.popClip(box);
    }
    // The message, at its size for the box's width.
    const px_unit: f32 = @floatFromInt(seam.unit);
    const wp = @as(f32, @floatFromInt(w)) / px_unit;
    const look = controls.pipMessage(wp);
    const face = try p.layout.face(look.font);
    const asc = @as(f32, @floatFromInt(face.metrics.ascent)) / px_unit;
    const desc = @as(f32, @floatFromInt(face.metrics.descent)) / px_unit;
    const room = @max(0, wp - 2 * look.margin[0]);
    const ox = @as(f32, @floatFromInt(cx)) / px_unit + look.margin[0];
    var top_y = @as(f32, @floatFromInt(cy)) / px_unit + look.margin[1];
    const text = controls.pip_message;
    var at: usize = 0;
    while (at < text.len) {
        // As many pieces - each up to a space or a hyphen and after
        // it - as fit, one at least.
        var end = at;
        var fits = at;
        while (end < text.len) {
            var next = end;
            while (next < text.len and text[next] != ' ' and text[next] != '-') next += 1;
            if (next < text.len) next += 1;
            const shown = std.mem.trimEnd(u8, text[at..next], " ");
            const width = @as(f32, @floatFromInt(p.layout.fonts.width(face.font, shown, .{}))) / px_unit;
            if (fits > at and width > room) break;
            fits = next;
            end = next;
        }
        const line_text = std.mem.trimEnd(u8, text[at..fits], " ");
        const line_width = @as(f32, @floatFromInt(p.layout.fonts.width(face.font, line_text, .{}))) / px_unit;
        try p.mediaText(box, face, line_text, ox, top_y + (look.line - (asc + desc)) / 2 + asc, line_width + 1, 0xCCFFFFFF);
        top_y += look.line;
        at = fits;
    }
}

/// A video's cues laid out (`cues.zig`), cut off at its content box
/// at (`cx`, `cy`), `w` by `h`: each display box painted whole, as
/// Chrome paints a box positioned absolutely in it.
pub fn cueBoxes(p: *Painter, box: *const Box, shown: []const cues_mod.Shown, cx: i32, cy: i32, w: i32, h: i32) Error!void {
    if (shown.len == 0) return;
    try p.pushClip(box, .{ .x = cx, .y = cy, .width = w, .height = h });
    for (shown) |s| try p.context(s.box, cx +| s.x, cy +| s.y, null);
    try p.popClip(box);
}

/// A media element's controls as Chrome 158 draws them
/// (`controls.zig`): in its content box at (`cx`, `cy`), `w` by `h`,
/// as opaque as they are at the page's time; the part under the
/// pointer and the volume slider open as Chrome 159 draws them (since
/// 1.62).
pub fn mediaControls(p: *Painter, box: *const Box, player: *media_mod.Player, cx: i32, cy: i32, w: i32, h: i32) Error!void {
    if (w <= 0 or h <= 0) return;
    const px_unit: f32 = @floatFromInt(seam.unit);
    const wp = @as(f32, @floatFromInt(w)) / px_unit;
    const hp = @as(f32, @floatFromInt(h)) / px_unit;
    const ox = @as(f32, @floatFromInt(cx)) / px_unit;
    const oy = @as(f32, @floatFromInt(cy)) / px_unit;
    var look = player.look(wp, hp);
    const ms = p.media.?;
    const face = try p.layout.face(&controls.time_font);
    // The time played, and the length after a slash.
    const current = controls.formatTime(player.time, player.textRoom(ms.paints, 0));
    var duration: []const u8 = "";
    if (controls.showsDuration(look)) {
        const room = player.textRoom(ms.paints, 1);
        room[0] = '/';
        room[1] = ' ';
        duration = room[0 .. 2 + controls.formatTime(look.duration, room[2..]).len];
    }
    const cw = @as(f32, @floatFromInt(p.layout.fonts.width(face.font, current, .{}))) / px_unit;
    const dw = if (duration.len > 0) @as(f32, @floatFromInt(p.layout.fonts.width(face.font, duration, .{}))) / px_unit else 0;
    // The length alone: what its text wraps to where an open volume
    // slider squeezes it.
    const length = if (duration.len > 2) duration[2..] else duration;
    const lw = if (length.len > 0) @as(f32, @floatFromInt(p.layout.fonts.width(face.font, length, .{}))) / px_unit else 0;
    player.widths = .{ cw, dw, lw };
    look.length_width = lw;
    player.drawn_second = @intFromFloat(@floor(@max(0, @min(player.time, 3.6e9))));
    const bar = controls.layout(look, cw, dw);
    // The parts an open slider pushes past the box's edge cut there.
    const beyond = if (bar.overflow) |r| r.x + r.width > wp + 0.01 else false;
    if (beyond) try p.pushClip(box, .{ .x = cx, .y = cy, .width = w, .height = h });
    const scheme = box.style.text.color_scheme;
    const dark = scheme.dark and (!scheme.light or p.dark);
    const o = player.opacity(p.time);
    const panel = o[0];
    const parts = o[1];
    // A video's: its gradient, white icons and text; an audio's: its
    // pill, black ones (white in the dark).
    const ink: u32 = if (look.audio and !dark) 0xFF000000 else 0xFFFFFFFF;
    if (bar.gradient) |g| if (panel > 0) {
        const top_row = hp - controls.gradient_height;
        var row: f32 = @max(0, @floor(top_row));
        while (row < hp) : (row += 1) {
            const t = (row - top_row + 0.5) / controls.gradient_height;
            const a = gradientAlpha(t) * panel;
            if (a <= 0) continue;
            _ = g;
            try p.add(.{ .kind = .rect, .box = box, .x = cx, .y = cy +| seam.fromPx(row), .width = w, .height = seam.unit, .colour = fadedPen(0xFF000000, a) });
        }
    };
    if (bar.pill) |pill| {
        const ground: u32 = if (dark) 0xE63B3B3B else 0xFFF1F3F4;
        try p.mediaRound(box, ox + pill.x, oy + pill.y, pill.width, pill.height, pill.height / 2, ground);
    }
    if (parts > 0) {
        const off: f32 = 0.3;
        const ready = look.source == .ready;
        const on: f32 = if (look.source == .none) off else 1;
        const icon_size: f32 = 20;
        // Under the pointer (Chrome 159): a circle behind a button
        // that does something - a video's 36 across in the middle of
        // its 48, an audio's its whole 32 -, and the open volume
        // slider's pill under it and the mute button, as dark.
        const hover_ground: u32 = if (look.audio) 0x0F202124 else 0xB5202124;
        const hovered: ?controls.Rect = if (!controls.enabled(look, look.hover)) null else switch (look.hover) {
            .play => bar.play,
            .fullscreen => bar.fullscreen,
            .overflow => bar.overflow,
            else => null,
        };
        if (hovered) |r| {
            const inset: f32 = if (look.audio) 0 else 6;
            try p.mediaRound(box, ox + r.x + inset, oy + r.y + inset, r.width - 2 * inset, r.height - 2 * inset, (r.height - 2 * inset) / 2, fadedPen(hover_ground, parts));
        }
        if (bar.volume_ground) |g| try p.mediaRound(box, ox + g.x, oy + g.y, g.width, g.height, g.height / 2, fadedPen(hover_ground, parts));
        if (bar.play) |r| try p.mediaIcon(box, if (look.playing) controls.icons.pause else controls.icons.play, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * on));
        // Muted, or the volume at 0: the speaker crossed out.
        if (bar.mute) |r| try p.mediaIcon(box, if (look.muted or look.volume <= 0) controls.icons.volume_off else controls.icons.volume_up, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * (if (controls.muteEnabled(look)) @as(f32, 1) else off)));
        if (bar.fullscreen) |r| try p.mediaIcon(box, controls.icons.fullscreen, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * (if (ready) @as(f32, 1) else off)));
        if (bar.overflow) |r| try p.mediaIcon(box, controls.icons.menu, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * on));
        // The times, on the panel's middle line (a video's 48 high,
        // an audio's 16).
        const text_ink: u32 = if (look.audio) (if (dark) 0xDEFFFFFF else 0xDE000000) else 0xFFFFFFFF;
        const m = face.metrics;
        const asc = @as(f32, @floatFromInt(m.ascent)) / px_unit;
        const desc = @as(f32, @floatFromInt(m.descent)) / px_unit;
        if (bar.current) |r| try p.mediaText(box, face, current, ox + r.x, oy + r.y + (r.height - (asc + desc)) / 2 + asc, r.width, fadedPen(text_ink, parts));
        // Squeezed by an open slider, the length's text is wrapped:
        // its last line, the length alone, shown.
        if (bar.duration) |r| try p.mediaText(box, face, if (bar.duration_cut) length else duration, ox + r.x, oy + r.y + (r.height - (asc + desc)) / 2 + asc, r.width, fadedPen(text_ink, parts));
        // The timeline: its track - a video's with a shadow under
        // it -, what is had of the film over it, and what is played;
        // its thumb where the pointer is over it.
        const video = !look.audio;
        const track: u32 = if (video) 0x4DFFFFFF else if (dark) 0x33FFFFFF else 0x33000000;
        const had: u32 = if (video) 0x8AFFFFFF else if (dark) 0x8AFFFFFF else 0x8A000000;
        const played: u32 = if (video) 0xFFFFFFFF else if (dark) 0xDEFFFFFF else 0xDE000000;
        if (bar.track) |t| if (t.width > 0) {
            if (video) try p.mediaShadow(box, ox + t.x, oy + t.y, t.width, t.height, 2, 0, 2, 10, fadedPen(0x80000000, parts));
            try p.mediaRound(box, ox + t.x, oy + t.y, t.width, t.height, 2, fadedPen(track, parts));
            if (ready) try p.mediaRound(box, ox + t.x, oy + t.y, t.width, t.height, 2, fadedPen(had, parts));
            const d = look.duration;
            if (ready and std.math.isFinite(d) and d > 0) {
                const share: f32 = @floatCast(std.math.clamp(look.time / d, 0, 1));
                const pw = share * t.width;
                if (pw > 0) try p.mediaRound(box, ox + t.x, oy + t.y, pw, t.height, @min(t.height / 2, pw / 2), fadedPen(played, parts));
            }
            if (look.hover == .timeline) if (controls.timelineThumb(bar, look)) |r| try p.mediaThumb(box, ox + r.x, oy + r.y, look.audio, dark, parts);
        };
        // The volume slider, open: its track, the volume over it -
        // as a timeline's had part is drawn -, its thumb where the
        // pointer is on it.
        if (bar.volume_track) |t| {
            if (video) try p.mediaShadow(box, ox + t.x, oy + t.y, t.width, t.height, 2, 0, 2, 10, fadedPen(0x80000000, parts));
            try p.mediaRound(box, ox + t.x, oy + t.y, t.width, t.height, 2, fadedPen(track, parts));
            const vw = std.math.clamp(look.volume, 0, 1) * t.width;
            if (vw > 0) try p.mediaRound(box, ox + t.x, oy + t.y, vw, t.height, @min(t.height / 2, vw / 2), fadedPen(had, parts));
            if (look.hover == .volume) if (controls.volumeThumb(bar, look)) |r| try p.mediaThumb(box, ox + r.x, oy + r.y, look.audio, dark, parts);
        }
    }
    if (beyond) try p.popClip(box);
    if (player.menu != .closed) try p.mediaMenu(box, player, ox, oy, wp, hp, dark);
}

/// A thumb of the timeline or the volume slider at (`x`, `y`), 12
/// across: a video's white; an audio's black at 0.87 - white in the
/// dark - glowing white - black - 10 pixels around (Chrome 159's
/// `box-shadow: 0 0 10px`; since 1.62).
pub fn mediaThumb(p: *Painter, box: *const Box, x: f32, y: f32, audio: bool, dark: bool, parts: f32) Error!void {
    const size = controls.thumb_size;
    if (audio) {
        try p.mediaShadow(box, x, y, size, size, size / 2, 0, 0, 10, fadedPen(if (dark) 0xFF000000 else 0xFFFFFFFF, parts));
        try p.mediaRound(box, x, y, size, size, size / 2, fadedPen(if (dark) 0xDEFFFFFF else 0xDE000000, parts));
    } else {
        try p.mediaRound(box, x, y, size, size, size / 2, fadedPen(0xFFFFFFFF, parts));
    }
}

/// The shadow of a rounded rectangle in the page's pixels, as
/// `box-shadow` draws it - outside the rectangle alone -: moved by
/// (`dx`, `dy`), blurred by `blur` (since 1.62).
pub fn mediaShadow(p: *Painter, box: *const Box, x: f32, y: f32, w: f32, h: f32, r: f32, dx: f32, dy: f32, blur: f32, pen: u32) Error!void {
    const store = p.fx orelse return;
    if (w <= 0 or h <= 0 or pen >> 24 == 0) return;
    const reach = fx_mod.blurReach(blur) + 1;
    const l: i32 = @intFromFloat(@floor(@min(x, x + dx) - reach));
    const t: i32 = @intFromFloat(@floor(@min(y, y + dy) - reach));
    const rr: i32 = @intFromFloat(@ceil(@max(x + w, x + w + dx) + reach));
    const b: i32 = @intFromFloat(@ceil(@max(y + h, y + h + dy) + reach));
    const c = @min(r, @min(w, h) / 2);
    const shape = fx_mod.Round{ .x = x - @as(f32, @floatFromInt(l)), .y = y - @as(f32, @floatFromInt(t)), .width = w, .height = h, .radii = .{ .{ c, c }, .{ c, c }, .{ c, c }, .{ c, c } } };
    const index = try store.add(p.memory, .{ .shadow = .{ .box = shape, .inset = false, .x = dx, .y = dy, .blur = blur, .spread = 0, .colour = pen } });
    try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (rr - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index, .ink = true });
}

/// The overflow menu open over a media element's controls, or a list
/// it opened, as Chrome 159 draws them (since 1.64): on a ground with
/// Chrome's shadow, cut to it where it scrolls - its scroll bar at its
/// right -; the row with the focus marked (`Player.menu_row`). The
/// menu's rows an icon 24 square and their names, the Captions row
/// the track shown under its own; a list's header a back arrow and
/// "Options", the Caption settings row a gear, its name and an arrow
/// out of a box over a line, the items their names and the one chosen
/// a check.
pub fn mediaMenu(p: *Painter, box: *const Box, player: *const media_mod.Player, ox: f32, oy: f32, wp: f32, hp: f32, dark: bool) Error!void {
    const open = media_mod.openOf(player, wp, hp) orelse return;
    const m = open.menu;
    const rows = open.rows;
    const ground: u32 = if (dark) 0xFF3B3B3B else 0xFFFFFFFF;
    const text: u32 = if (dark) 0xDEFFFFFF else 0xDE000000;
    const quiet: u32 = if (dark) 0x8AFFFFFF else 0x8A000000;
    const ink: u32 = if (dark) 0xFFFFFFFF else 0xFF000000;
    const divider: u32 = if (dark) 0x1FFFFFFF else 0x1F000000;
    const mx = ox + m.x;
    const my = oy + m.y;
    // `box-shadow: rgba(0, 0, 0, 0.4) 0 1px 9px`.
    try p.mediaShadow(box, mx, my, m.width, m.height, 2, 0, 1, 9, 0x66000000);
    try p.mediaRound(box, mx, my, m.width, m.height, 2, ground);
    const scrolls = m.scrolls();
    if (scrolls) try p.pushClip(box, .{ .x = seam.fromPx(mx), .y = seam.fromPx(my), .width = seam.fromPx(m.width), .height = seam.fromPx(m.height) });
    const face = try p.layout.face(&controls.menu_font);
    const px_unit: f32 = @floatFromInt(seam.unit);
    const asc = @as(f32, @floatFromInt(face.metrics.ascent)) / px_unit;
    const desc = @as(f32, @floatFromInt(face.metrics.descent)) / px_unit;
    const line_height = @as(f32, @floatFromInt(face.metrics.normalLineHeight())) / px_unit;
    const rw = m.rowsWidth();
    var i: u32 = 0;
    while (i < rows.count) : (i += 1) {
        const rh = rows.height(i);
        const from = rows.top(i) - m.scroll;
        if (from + rh <= 0 or from >= m.height) continue;
        const ry = my + from;
        if (i == player.menu_row) try p.mediaRound(box, mx, ry, rw, rh, 0, if (dark) 0xFF545454 else 0xFFE0E0E0);
        // The row with the focus from a key in Chrome's border of its
        // text's colour, what it holds moved in by it (since 1.66).
        const keyed = rows.keyed == i;
        const kb: f32 = if (keyed) media_mod.keyed_border else 0;
        if (keyed) {
            try p.mediaRound(box, mx, ry, rw, kb, 0, text);
            try p.mediaRound(box, mx, ry + rh - kb, rw, kb, 0, text);
            try p.mediaRound(box, mx, ry + kb, kb, rh - 2 * kb, 0, text);
            try p.mediaRound(box, mx + rw - kb, ry + kb, kb, rh - 2 * kb, 0, text);
        }
        const row_x = mx + kb;
        const row_w = rw - 2 * kb;
        const base = ry + (rh - (asc + desc)) / 2 + asc;
        switch (player.menu) {
            .closed => {},
            .main => {
                const row = rows.main[i];
                const icon: []const u8 = switch (row) {
                    .play => if (player.paused) controls.icons.play else controls.icons.pause,
                    .fullscreen => controls.icons.fullscreen,
                    .download => controls.icons.download,
                    .mute => if (player.muted) controls.icons.volume_off else controls.icons.volume_up,
                    .captions => controls.icons.closed_caption,
                    .speed => controls.icons.playback_speed,
                    .picture => controls.icons.picture_in_picture,
                };
                if (row == .picture and player.pip) {
                    // Chrome 159's own icon for leaving it, 22 by 18,
                    // drawn 24 wide in the middle of the 24 square,
                    // at 0.87 (since 1.65).
                    const box_size = controls.icons.picture_in_picture_exit_box;
                    const k = 24 / box_size[0];
                    try p.mediaIcon(box, controls.icons.picture_in_picture_exit, row_x + 16, ry + (rh - 24) / 2 + (24 - box_size[1] * k) / 2, 24 * k, ink & 0x00FFFFFF | 0xDE000000);
                } else try p.mediaIcon(box, icon, row_x + 16, ry + (rh - 24) / 2, 24, ink);
                const name: []const u8 = switch (row) {
                    .play => if (player.paused) "Play" else "Pause",
                    .fullscreen => "Fullscreen",
                    .download => "Download",
                    .mute => if (player.muted) "Unmute" else "Mute",
                    .captions => "Captions",
                    .speed => "Playback speed",
                    .picture => if (player.pip) "Exit picture-in-picture" else "Picture in picture",
                };
                if (row == .captions) {
                    // Its name and the track shown, two lines in the
                    // middle of the row.
                    const top_line = ry + (rh - 2 * line_height) / 2 + (line_height - (asc + desc)) / 2 + asc;
                    try p.mediaText(box, face, name, row_x + 56, top_line, row_w - 72, text);
                    const shown = if (player.captions) |n| trackLabel(player, n) else "Off";
                    try p.mediaText(box, face, shown, row_x + 56, top_line + line_height, row_w - 72, quiet);
                } else try p.mediaText(box, face, name, row_x + 56, base, row_w - 72, text);
            },
            .captions, .speed => {
                const inner = if (player.menu == .captions and i == 1) rh - 1 else rh;
                const icon_y = ry + (inner - 18) / 2;
                if (i == 0) {
                    try p.mediaIcon(box, controls.icons.arrow_back, row_x + 20, icon_y, 18, ink);
                    try p.mediaText(box, face, "Options", row_x + 58, base, row_w - 74, text);
                    continue;
                }
                if (player.menu == .captions and i == 1) {
                    try p.mediaIcon(box, controls.icons.settings, row_x + 20, icon_y, 18, ink);
                    try p.mediaText(box, face, "Caption settings", row_x + 58, ry + (inner - (asc + desc)) / 2 + asc, row_w - 74 - 18, text);
                    try p.mediaIcon(box, controls.icons.open_in_new, row_x + row_w - 16 - 18, icon_y, 18, ink);
                    try p.mediaRound(box, mx, ry + inner, rw, 1, 0, divider);
                    continue;
                }
                const label: []const u8 = if (player.menu == .speed) controls.speed_names[i - 1] else if (i == 2) "Off" else trackLabel(player, i - 3);
                try p.mediaText(box, face, label, row_x + 58, base, row_w - 58 - 16 - 48, text);
                const chosen = if (player.menu == .speed) controls.speeds[i - 1] == player.rate else if (i == 2) player.captions == null else player.captions == i - 3;
                // The check, 18 square 15 in from the row's right
                // padding: Chrome's checkbox's margins.
                if (chosen) try p.mediaIcon(box, controls.icons.check, row_x + row_w - 16 - 15 - 18, icon_y, 18, 0xFF4285F4);
            },
        }
    }
    if (scrolls) {
        try p.popClip(box);
        try p.menuBar(box, m, mx, my, dark);
    }
}

/// A scroll bar drawn by `drawArrow` and `thumbRows` into the list.
pub const MenuFill = struct {
    p: *Painter,
    box: *const Box,
    failed: bool = false,

    fn fill(f: *MenuFill, x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
        if (x1 <= x0 or y1 <= y0) return;
        f.p.add(.{ .kind = .rect, .box = f.box, .x = x0 * seam.unit, .y = y0 * seam.unit, .width = (x1 - x0) * seam.unit, .height = (y1 - y0) * seam.unit, .colour = colour }) catch {
            f.failed = true;
        };
    }
};

/// A list's scroll bar, as Chrome draws a box's own (since 1.64): 15
/// wide at its right, its track, its two arrows and its thumb in the
/// scheme's colours.
pub fn menuBar(p: *Painter, box: *const Box, m: controls.Menu, mx: f32, my: f32, dark: bool) Error!void {
    const track: u32 = if (dark) bar_dark_track else bar_light_track;
    const thumb: u32 = if (dark) bar_dark_thumb else bar_light_thumb;
    const x: i32 = @intFromFloat(@round(mx + m.rowsWidth()));
    const y: i32 = @intFromFloat(@round(my));
    const long: i32 = @intFromFloat(@round(m.height));
    const thick: i32 = @intFromFloat(controls.menu_bar);
    var f = MenuFill{ .p = p, .box = box };
    MenuFill.fill(&f, x, y, x + thick, y + long, track);
    const button: i32 = if (long < 36) @divTrunc(long, 2) else 18;
    drawArrow(x, y, thick, button, sdk_html.HTMLHP_ARROW_UP, false, thumb, &f, MenuFill.fill);
    drawArrow(x, y + long - button, thick, button, sdk_html.HTMLHP_ARROW_DOWN, false, thumb, &f, MenuFill.fill);
    const at = controls.menuThumb(m);
    const length: i32 = @intFromFloat(at[1]);
    if (length > 0) thumbRows(x + 3, y + @as(i32, @intFromFloat(at[0])), length, thumb, &f, MenuFill.fill);
    if (f.failed) return error.OutOfMemory;
}

/// A filled rectangle with round corners, in the page's pixels.
pub fn mediaRound(p: *Painter, box: *const Box, x: f32, y: f32, w: f32, h: f32, r: f32, pen: u32) Error!void {
    const store = p.fx orelse return;
    if (w <= 0 or h <= 0 or pen >> 24 == 0) return;
    const l: i32 = @intFromFloat(@floor(x));
    const t: i32 = @intFromFloat(@floor(y));
    const rr: i32 = @intFromFloat(@ceil(x + w));
    const b: i32 = @intFromFloat(@ceil(y + h));
    const c = @min(r, @min(w, h) / 2);
    const outer = fx_mod.Round{ .x = x - @as(f32, @floatFromInt(l)), .y = y - @as(f32, @floatFromInt(t)), .width = w, .height = h, .radii = .{ .{ c, c }, .{ c, c }, .{ c, c }, .{ c, c } } };
    const index = try store.add(p.memory, .{ .round = .{ .outer = outer, .colours = .{ pen, pen, pen, pen } } });
    try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (rr - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index });
}

/// An icon `size` pixels square from (`x`, `y`), in the page's
/// pixels.
pub fn mediaIcon(p: *Painter, box: *const Box, data: []const u8, x: f32, y: f32, size: f32, pen: u32) Error!void {
    const store = p.fx orelse return;
    if (pen >> 24 == 0) return;
    const l: i32 = @intFromFloat(@floor(x));
    const t: i32 = @intFromFloat(@floor(y));
    const r: i32 = @intFromFloat(@ceil(x + size));
    const b: i32 = @intFromFloat(@ceil(y + size));
    const index = try store.add(p.memory, .{ .icon = .{ .data = data, .x = x - @as(f32, @floatFromInt(l)), .y = y - @as(f32, @floatFromInt(t)), .size = size, .pen = pen } });
    try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index });
}

/// A text from (`x`, `baseline`), in the page's pixels, `width` wide.
pub fn mediaText(p: *Painter, box: *const Box, face: *const box_mod.Face, text: []const u8, x: f32, baseline: f32, width: f32, pen: u32) Error!void {
    if (text.len == 0 or pen >> 24 == 0) return;
    const m = face.metrics;
    const base = seam.fromPx(baseline);
    try p.add(.{
        .kind = .text,
        .box = box,
        .x = seam.fromPx(x),
        .y = base -| m.ascent,
        .width = seam.fromPx(@max(0, width)),
        .height = m.ascent +| m.descent,
        .colour = pen,
        .font = face.font,
        .text = text,
        .baseline = base,
    });
}

/// An `<img>` that names no picture and says nothing in its place
/// (`build.Missing`): a light grey line a pixel wide within its
/// content box, where that is more than 2 pixels each way, as
/// Blink's `ImagePainter` draws an image it has not got (since
/// 1.56).
pub fn unshown(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    const node = box.node orelse return;
    if (node.space != tree.NS_HTML or tree.tagIn(node) != .img) return;
    const w = box.contentWidth();
    const h = box.contentHeight();
    if (w <= 2 * seam.unit or h <= 2 * seam.unit) return;
    // Snapped saturating, as the layout's sizes are: a picture as
    // large as a box may be, far down the page, has its edges past
    // what an i32 holds.
    const cx = x +| box.border[left] +| box.padding[left];
    const cy = y +| box.border[top] +| box.padding[top];
    const x0 = snappedSat(cx);
    const y0 = snappedSat(cy);
    const cw = snappedSat(cx +| w) -| x0;
    const ch = snappedSat(cy +| h) -| y0;
    const one = seam.unit;
    if (cw <= 2 * one or ch <= 2 * one) return;
    const grey: u32 = 0xFFC0C0C0;
    const edges = [4]Area{
        .{ .x = x0, .y = y0, .width = cw, .height = one },
        .{ .x = x0, .y = y0 +| ch -| one, .width = cw, .height = one },
        .{ .x = x0, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
        .{ .x = x0 +| cw -| one, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
    };
    for (edges) |a| try p.add(.{ .kind = .rect, .box = box, .x = a.x, .y = a.y, .width = a.width, .height = a.height, .colour = grey });
}

/// What is drawn on a field's accent: white, or black on a light one.
/// The colours Chrome 158 draws a checkbox, a radio button and a range
/// in (its `CompleteDefaultWebNativeRendererColorIdsDefinition`, as its
/// headless shell has them; since 1.57): a disabled one's lighter layer
/// under its ground, its ground - a tick's colour too -, its frame, its
/// accent, a range's track, the part of it done and the line round it.
pub const NativeColours = struct { lighten: u32, ground: u32, border: u32, accent: u32, fill: u32, slider: u32, slider_border: u32 };

/// Whether a style's used colour scheme is dark: its `color-scheme`
/// names dark, and light not or the page prefers dark (`prefers_dark`).
pub fn usedDark(st: *const css.Style, prefers_dark: bool) bool {
    const scheme = st.text.color_scheme;
    return scheme.dark and (!scheme.light or prefers_dark);
}

/// A checkbox's, a radio button's or a range's colours as Chrome 158
/// draws them (since 1.57): in the dark scheme where the box's used
/// scheme is dark - `prefers_dark` where its `color-scheme` names both
/// -; with an `accent-color` (`custom`) in the other scheme where the
/// accent stands out from the scheme's ground by less than 3 to 1 and
/// less than from the other's, as Blink's `ThemePainterDefault` flips
/// it; disabled, in its disabled colours, the accent not used.
pub fn nativeColours(box: *const Box, prefers_dark: bool, custom: ?u32, disabled: bool) NativeColours {
    const scheme = box.style.text.color_scheme;
    var dark = scheme.dark and (!scheme.light or prefers_dark);
    if (custom) |c| {
        const with_light = contrast(c, 0xFFFFFFFF);
        const with_dark = contrast(c, 0xFF3B3B3B);
        if (dark and with_dark < 3 and with_dark < with_light) dark = false;
        if (!dark and with_light < 3 and with_light < with_dark) dark = true;
    }
    var n: NativeColours = if (dark) (if (disabled) .{
        .lighten = 0xFF3B3B3B,
        .ground = 0xFF3B3B3B,
        .border = 0xFF626262,
        .accent = 0xFF757575,
        .fill = 0xFF363636,
        .slider = 0xFF757575,
        .slider_border = 0xFF626262,
    } else .{
        .lighten = 0,
        .ground = 0xFF3B3B3B,
        .border = 0xFF858585,
        .accent = 0xFF99C8FF,
        .fill = 0xFF3B3B3B,
        .slider = 0xFF99C8FF,
        .slider_border = 0xFF858585,
    }) else (if (disabled) .{
        .lighten = 0x33A9A9A9,
        .ground = 0x99FFFFFF,
        .border = 0x4D767676,
        .accent = 0x4D767676,
        .fill = 0x4DEFEFEF,
        .slider = 0xFFCBCBCB,
        .slider_border = 0x4D767676,
    } else .{
        .lighten = 0,
        .ground = 0xFFFFFFFF,
        .border = 0xFF767676,
        .accent = 0xFF0075FF,
        .fill = 0xFFEFEFEF,
        .slider = 0xFF0075FF,
        .slider_border = 0x80767676,
    });
    if (custom) |c| {
        if (!disabled) {
            n.accent = c;
            n.slider = c;
        }
    }
    return n;
}

pub fn onAccent(accent: u32) u32 {
    const r: f32 = @floatFromInt((accent >> 16) & 0xFF);
    const g: f32 = @floatFromInt((accent >> 8) & 0xFF);
    const b: f32 = @floatFromInt(accent & 0xFF);
    const light = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255 > 0.6;
    return if (light) 0xFF000000 else 0xFFFFFFFF;
}

/// The side a vertical field's blocks go to (`fx.Widget.column`): the
/// left in `vertical-rl` and `sideways-rl`.
pub fn columnOf(f: box_mod.Frame) fx_mod.Widget.Column {
    return if (f == .rl) .leftward else .rightward;
}

/// A shape grown by `d` on every side - shrunk where it is less than 0
/// -, each radius it has with it, as Skia grows a rounded rectangle.
pub fn grown(r: fx_mod.Round, d: f32) fx_mod.Round {
    // Shaped corners (`corner-shape`) keep the border box's radii.
    if (r.isShaped()) return r.spread(d);
    var out = fx_mod.Round{ .x = r.x - d, .y = r.y - d, .width = @max(0, r.width + 2 * d), .height = @max(0, r.height + 2 * d), .radii = r.radii };
    for (&out.radii) |*c| {
        for (c) |*v| {
            if (v.* > 0) v.* = @max(0, v.* + d);
        }
    }
    return out.fitted();
}

/// Whether a colour is light: a focus ring of it has a dark halo.
pub fn lightColour(argb: u32) bool {
    const red: u32 = (argb >> 16) & 0xFF;
    const green: u32 = (argb >> 8) & 0xFF;
    const blue: u32 = argb & 0xFF;
    return red * 299 + green * 587 + blue * 114 > 128 * 1000;
}

/// How a field's frame covers the three by three pixels of its corner,
/// down and across from it: its line's share and its ground's, in
/// 255ths.
pub const Corner = [3][3][2]u8;

/// Chrome's button at a whole pixel (its theme's `PaintButton`, a pixel
/// wide line drawn as Skia's hairline), measured on a white page and a
/// black one: alike at all four corners, the same for a colour's.
pub const button_corner: Corner = .{
    .{ .{ 0, 0 }, .{ 172, 33 }, .{ 190, 116 } },
    .{ .{ 172, 33 }, .{ 143, 255 }, .{ 0, 255 } },
    .{ .{ 189, 124 }, .{ 0, 255 }, .{ 0, 255 } },
};

/// Chrome's list (`select` with a `size`, its sheet's border 2 pixels
/// round), measured as `button_corner`: its left corners, a scroll bar's
/// track over the right ones' innermost pixel.
pub const list_corner: Corner = .{
    .{ .{ 28, 0 }, .{ 217, 62 }, .{ 255, 255 } },
    .{ .{ 217, 70 }, .{ 78, 255 }, .{ 0, 255 } },
    .{ .{ 255, 255 }, .{ 0, 255 }, .{ 0, 255 } },
};

/// `upper` laid over `lower`, both 0xAARRGGBB (since 1.57).
pub fn laidOver(upper: u32, lower: u32) u32 {
    const at: u32 = upper >> 24;
    const au: u32 = (lower >> 24) * (255 - at) / 255;
    const a = at + au;
    if (a == 0) return 0;
    var out: u32 = a << 24;
    inline for (.{ 16, 8, 0 }) |shift| {
        const t = (upper >> shift) & 0xFF;
        const u = (lower >> shift) & 0xFF;
        out |= ((t * at + u * au + a / 2) / a) << shift;
    }
    return out;
}

/// `colour` with `share` 255ths of its alpha.
pub fn shareOf(colour: u32, share: u8) u32 {
    const alpha: u32 = (colour >> 24) * share / 255;
    return alpha << 24 | (colour & 0xFFFFFF);
}

/// `round` `by` pixels in on each side, its corners `radius` round - no
/// rounder than it was less `by`.
pub fn insetRound(round: fx_mod.Round, by: f32, radius: f32) fx_mod.Round {
    var r = round;
    r.x += by;
    r.y += by;
    r.width -= 2 * by;
    r.height -= 2 * by;
    for (&r.radii) |*corner| corner.* = .{ @max(@min(radius, corner[0] - by), 0), @max(@min(radius, corner[1] - by), 0) };
    return r;
}

/// Whether a field is drawn by the system whatever its background and
/// its border: a checkbox, a radio button or a range under any
/// `appearance` but `none` (Blink's `LayoutTheme::IsControlStyled` never
/// takes their look away). Since 1.57.
pub fn themed(box: *const Box, st: *const css.Style) bool {
    return st.ui.appearance != .none and (box.field == .checkbox or box.field == .radio or box.field == .range);
}

/// Whether a field is drawn as the system draws it: its `appearance`
/// not `none`, its border and its ground the system sheet's
/// (`look.zig`), in the light scheme's colours or the dark's, and no
/// pictures - a page that sets either draws it in CSS's look, as Blink
/// does (`HasAuthorBorder`, `HasAuthorBackground`).
pub fn nativeLook(box: *const Box, st: *const css.Style) bool {
    if (st.ui.appearance == .none) return false;
    // The sheet's colours in the light scheme and the dark, then
    // disabled (since 1.57).
    const Want = struct { style: css.BorderStyle, width: i32, ground: []const u32, frame: []const u32 };
    const field_frame = [_]u32{ 0xFF767676, 0xFF858585, 0x4D767676 };
    const field_ground = [_]u32{ 0xFFFFFFFF, 0xFF3B3B3B, 0x4DEFEFEF, 0x4D3B3B3B };
    const button_ground = [_]u32{ 0xFFEFEFEF, 0xFF6B6B6B, 0x4DEFEFEF, 0x4D130101 };
    const want: Want = switch (box.field) {
        .text, .textarea => .{ .style = if (box.field == .text) .inset else .solid, .width = if (box.field == .text) 2 else 1, .ground = &field_ground, .frame = &field_frame },
        .button => .{ .style = .outset, .width = 2, .ground = &button_ground, .frame = &.{ 0xFF767676, 0xFF6B6B6B, 0x4D767676, 0x4DC3C3C3 } },
        .menu, .list => .{ .style = .solid, .width = 1, .ground = field_ground[0..2], .frame = &field_frame },
        .color => .{ .style = .solid, .width = 1, .ground = &button_ground, .frame = &.{ 0xFF767676, 0xFF858585, 0x4D767676, 0x4DC3C3C3 } },
        else => return false,
    };
    // At a zoom (since 1.62): its border zoomed as css.library zooms
    // one; a line of text, a textarea and a select's button drawn so
    // (`Painter.zoomedFrame`), a button, a colour and a list too (since
    // 1.67, `Painter.zoomedButton`).
    const width: i32 = if (box.zoom == 1) want.width * seam.unit else zoomedBorder(want.width, box.zoom);
    const e = st.edges;
    for (0..4) |side| {
        if (e.border_style[side] != want.style) return false;
        if (box.border[side] != width) return false;
        const c = colourOf(st, e.border_color[side]);
        if (std.mem.indexOfScalar(u32, want.frame, c) == null) return false;
        const r = e.radius[side];
        if (r.horizontal.px != 0 or r.horizontal.percent != 0 or r.horizontal.kind == .expression) return false;
    }
    const ground = colourOf(st, st.background.color);
    if (std.mem.indexOfScalar(u32, want.ground, ground) == null) return false;
    if (st.background.images) |images| {
        for (images[0..st.background.image_count]) |image| {
            if (image.url != null) return false;
        }
    }
    if (st.effects.background_images) |images| {
        for (images[0..st.effects.background_image_count]) |image| {
            if (image.kind != .none) return false;
        }
    }
    return true;
}

/// A border `px` wide at `zoom` as css.library snaps it (whole pixels,
/// at least one), in 64ths.
pub fn zoomedBorder(px: i32, zoom: f32) i32 {
    const v = @as(f64, @floatFromInt(px)) * zoom + 1e-3;
    const w: f64 = if (v < 1) 1 else @floor(v);
    return @intFromFloat(w * seam.unit);
}

pub fn colourOf(style: *const css.Style, c: css.Colour) u32 {
    return if (c.current) style.text.color.argb else c.argb;
}

/// Whether `will-change` names a property that makes a box a backdrop
/// root (Filter Effects 2's §3.4) - what a backdrop filter in it reads
/// stops there, as at a group.
pub fn backdropRoot(st: *const css.Style) bool {
    const names = std.mem.span(st.layout.will_change.names orelse return false);
    var words = std.mem.tokenizeAny(u8, names, ", ");
    while (words.next()) |word| {
        for ([_][]const u8{ "opacity", "filter", "backdrop-filter", "mix-blend-mode", "clip-path", "mask", "mask-image", "mask-border" }) |name| {
            if (std.ascii.eqlIgnoreCase(word, name)) return true;
        }
    }
    return false;
}

/// The root's `body` box, if it is the HTML one: in the boxes the root
/// makes around it too - its table's parts and anonymous cell where it
/// is a table -, as Chrome 159 finds the body element (abspos-
/// containing-block-initial-004e; since html.library 1.77).
pub fn bodyOf(root: *const Box) ?*const Box {
    const n = root.node orelse return null;
    if (!tree.isHtml(n, .html)) return null;
    return bodyIn(root, n);
}

fn bodyIn(b: *const Box, html: *const tree.Node) ?*const Box {
    var child = b.first;
    while (child) |c| : (child = c.next) {
        if (c.pseudo != .none) continue;
        if (c.node) |cn| {
            if (tree.isHtml(cn, .body)) return c;
            if (cn != html and !c.flags.anonymous) continue;
        }
        if (c.first == null) continue;
        if (bodyIn(c, html)) |found| return found;
    }
    return null;
}

/// A pen made `a` as opaque again (0 to 1).
pub fn fadedPen(pen: u32, a: f32) u32 {
    const alpha: f32 = @floatFromInt(pen >> 24);
    const out: u32 = @intFromFloat(@round(std.math.clamp(alpha * a, 0, 255)));
    return (out << 24) | (pen & 0x00FFFFFF);
}

/// How dark a video's controls' gradient is `t` of the way down it,
/// Chrome's steps between (`--gradient-steps`).
pub fn gradientAlpha(t: f32) f32 {
    const stops = [_][2]f32{
        .{ 0, 0 },         .{ 0.081, 0.013 }, .{ 0.155, 0.049 }, .{ 0.225, 0.104 },
        .{ 0.29, 0.175 },  .{ 0.353, 0.259 }, .{ 0.412, 0.352 }, .{ 0.471, 0.45 },
        .{ 0.529, 0.55 },  .{ 0.588, 0.648 }, .{ 0.647, 0.741 }, .{ 0.71, 0.825 },
        .{ 0.775, 0.896 }, .{ 0.845, 0.951 }, .{ 0.919, 0.987 }, .{ 1, 1 },
    };
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    var i: usize = 1;
    while (i < stops.len and stops[i][0] < t) i += 1;
    const a = stops[i - 1];
    const b = stops[i];
    return a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0]);
}

/// The `n`th caption track's name in the menu: its `label`, else its
/// `srclang`, else "Track" and its number.
pub fn trackLabel(player: *const media_mod.Player, n: u32) []const u8 {
    const track = media_mod.captionTrack(player, n) orelse return "";
    if (tree.attributeValue(track, "label")) |l| if (std.mem.trim(u8, l, " \t\n\r\x0C").len > 0) return l;
    if (tree.attributeValue(track, "srclang")) |l| if (l.len > 0) return l;
    return "Track";
}
