// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

//! Scroll bars styled by their parts' pseudo-elements: `::-webkit-
//! scrollbar`, `-button`, `-track`, `-track-piece`, `-thumb`, `-corner`
//! and `::-webkit-resizer` (css.library 1.49, since 1.79), laid out,
//! drawn and found under the pointer as Blink's `CustomScrollbar` and
//! `CustomScrollbarTheme` have them in Chrome 159.
//!
//! A scroll container whose element has a `::-webkit-scrollbar` style -
//! and whose `scrollbar-width` and `scrollbar-color` are `auto`, which
//! css.library sees to - gets its bars' parts' styles as its element is
//! built (`entered`): each part's for each of its bars, with the part's
//! states (`:horizontal`, `:decrement`, `:single-button` ... as Blink's
//! `CheckScrollbarPseudoClass` gives them) and each of four: as it is,
//! hovered, pressed, and the bar disabled - its content fitting. The
//! viewport's bars - a frame's, which its holder draws - take the
//! body's where it has them, else the root's (Blink's
//! `ScrollbarStyleSource`), kept on the root's box.
//!
//! A bar is as thick as its `::-webkit-scrollbar`'s width - its height
//! for a horizontal one -, 15 pixels where that is `auto`, none where
//! it is `display: none` (the box still scrolls). Along it: a button
//! at each end where `::-webkit-scrollbar-button` is shown - two more
//! inside them where it is `display: block` -, as long as its height
//! (width) or 15 pixels; the track between them less its margins; on
//! the track the thumb, as long of it as what is seen is of all there
//! is, no shorter than its own length (`auto` 17 pixels); the track's
//! pieces before and after the thumb's middle. Each part is drawn as a
//! box in its place: its background colour, clipped as its
//! `background-clip` says, its borders, its corners rounded. Without a
//! `::-webkit-scrollbar-corner` the corner is white.
//!
//! What a part is drawn as follows the pointer (`SetBarState`): its
//! `:hover` and `:active` style while it is under the pointer or
//! pressed - the bar's own while any part of it is, the track's while
//! the thumb or the track is, a track piece's while the pointer is on the
//! track on its side of the thumb (Blink's `kBackTrackPart` and
//! `kForwardTrackPart`; `HTMLHP_TRACK_*` for both, the piece told by
//! where the page was hit last - `Piece`).

const std = @import("std");
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const build = @import("build.zig");
const part_paint = @import("part_paint.zig");
const Box = box_mod.Box;
const Error = memory_mod.Error;

/// A bar's parts, in Blink's names: the bar itself (`kScrollbarBGPart`),
/// its four buttons, its track (`kTrackBGPart`), the track's pieces
/// before and after the thumb, and the thumb.
pub const Part = enum(u4) { bg, back_start, forward_start, back_end, forward_end, track, back_piece, forward_piece, thumb };

pub const part_count = 9;

/// Each part's pseudo-element.
const pseudo_of = [part_count]css.Pseudo{
    .webkit_scrollbar,
    .webkit_scrollbar_button,
    .webkit_scrollbar_button,
    .webkit_scrollbar_button,
    .webkit_scrollbar_button,
    .webkit_scrollbar_track,
    .webkit_scrollbar_track_piece,
    .webkit_scrollbar_track_piece,
    .webkit_scrollbar_thumb,
};

/// A part's style as it is, under the pointer, pressed, and its bar
/// disabled.
pub const Variant = enum(u2) { normal, hover, active, disabled };

/// A scroll container's bars' parts' styles: [0] its horizontal bar's,
/// [1] its vertical one's, each part's in each variant - null where no
/// rule names it so -; its corner's and its resizer's.
pub const Custom = struct {
    styles: [2][part_count][4]?*const css.Style = @splat(@splat(@splat(null))),
    corner: ?*const css.Style = null,
    resizer: ?*const css.Style = null,
    /// `:corner-present`, as the styles were asked: the box scrolls
    /// both ways always, or it resizes.
    corner_present: bool = false,

    /// Whether two are the same: each style the same one - those a box
    /// keeps are those the cascade gave it.
    pub fn same(a: *const Custom, b: *const Custom) bool {
        if (a.corner_present != b.corner_present) return false;
        if (a.corner != b.corner or a.resizer != b.resizer) return false;
        for (a.styles, b.styles) |x, y| for (x, y) |p, q| for (p, q) |s, t| if (s != t) return false;
        return true;
    }

    /// Whether two place their parts alike - each style there in both
    /// or neither, shown and sized alike, its margins the same -, only
    /// how they are painted told apart: what Blink's `CustomScrollbar`
    /// paints again without a layout (r41's review).
    pub fn placesSame(a: *const Custom, b: *const Custom) bool {
        if (a.corner_present != b.corner_present) return false;
        if ((a.corner == null) != (b.corner == null) or (a.resizer == null) != (b.resizer == null)) return false;
        for (a.styles, b.styles) |x, y| for (x, y) |p, q| for (p, q) |s, t| {
            if (s == t) continue;
            const u = s orelse return false;
            const v = t orelse return false;
            if (!sizedAlike(u, v)) return false;
        };
        return true;
    }
};

/// Whether two parts' styles lay a part out alike: their `display`,
/// their sizes and their margins.
fn sizedAlike(a: *const css.Style, b: *const css.Style) bool {
    const x = a.box;
    const y = b.box;
    return std.meta.eql(x.display, y.display) and
        std.meta.eql(x.width, y.width) and std.meta.eql(x.height, y.height) and
        std.meta.eql(x.min_width, y.min_width) and std.meta.eql(x.min_height, y.min_height) and
        std.meta.eql(x.max_width, y.max_width) and std.meta.eql(x.max_height, y.max_height) and
        std.meta.eql(a.edges.margin, b.edges.margin);
}

/// The states a part is asked with (Blink's `CheckScrollbarPseudoClass`
/// on Linux, whose theme has buttons: `:single-button` for the outer
/// buttons and the pieces, never `:double-button` nor `:no-button`).
fn stateOf(part: Part, vertical: bool, variant: Variant, corner_present: bool) css.ElementState {
    var s: css.ElementState = .{};
    s.bar_horizontal = !vertical;
    s.bar_vertical = vertical;
    s.bar_corner_present = corner_present;
    s.bar_decrement = part == .back_start or part == .back_end or part == .back_piece;
    s.bar_increment = part == .forward_start or part == .forward_end or part == .forward_piece;
    s.bar_start = part == .back_start or part == .forward_start or part == .back_piece;
    s.bar_end = part == .back_end or part == .forward_end or part == .forward_piece;
    s.bar_single_button = part == .back_start or part == .forward_end or part == .back_piece or part == .forward_piece;
    s.enabled = variant != .disabled;
    s.disabled = variant == .disabled;
    s.hover = variant == .hover or variant == .active;
    s.active = variant == .active;
    return s;
}

/// The parts' styles of the element the cascade entered last, `element`
/// as it was entered (its states put back after): false where it has no
/// `::-webkit-scrollbar` in any variant - its bars are its theme's.
pub fn ask(styler: seam.Styler, cascade: *css.Cascade, element: *css.Element, corner_present: bool, out: *Custom) bool {
    const was = element.state;
    defer element.state = was;
    out.* = .{ .corner_present = corner_present };
    var any = false;
    for (0..2) |axis| {
        for (0..4) |v| {
            const variant: Variant = @enumFromInt(v);
            element.state = withBar(was, stateOf(.bg, axis == 1, variant, corner_present));
            const st = styler.vtable.stylePseudo(styler.context, cascade, .webkit_scrollbar);
            out.styles[axis][0][v] = st;
            if (st != null) any = true;
        }
    }
    if (!any) return false;
    for (0..2) |axis| {
        for (1..part_count) |p| {
            for (0..4) |v| {
                const variant: Variant = @enumFromInt(v);
                element.state = withBar(was, stateOf(@enumFromInt(p), axis == 1, variant, corner_present));
                out.styles[axis][p][v] = styler.vtable.stylePseudo(styler.context, cascade, pseudo_of[p]);
            }
        }
    }
    // The corner and the resizer: no bar's, none of the bar's states.
    element.state = withBar(was, .{});
    out.corner = styler.vtable.stylePseudo(styler.context, cascade, .webkit_scrollbar_corner);
    out.resizer = styler.vtable.stylePseudo(styler.context, cascade, .webkit_resizer);
    return true;
}

/// The element's states with a part's: its `bar_*`, `:hover`,
/// `:active`, `:enabled` and `:disabled` the part's.
fn withBar(own: css.ElementState, part: css.ElementState) css.ElementState {
    var s = own;
    s.hover = part.hover;
    s.active = part.active;
    s.enabled = part.enabled;
    s.disabled = part.disabled;
    s.bar_horizontal = part.bar_horizontal;
    s.bar_vertical = part.bar_vertical;
    s.bar_decrement = part.bar_decrement;
    s.bar_increment = part.bar_increment;
    s.bar_start = part.bar_start;
    s.bar_end = part.bar_end;
    s.bar_double_button = part.bar_double_button;
    s.bar_single_button = part.bar_single_button;
    s.bar_no_button = part.bar_no_button;
    s.bar_corner_present = part.bar_corner_present;
    return s;
}

/// `:corner-present` as a box's style tells it before it is laid out
/// (Blink's `IsScrollCornerVisible`): both bars always, or a resizer.
pub fn cornerPresent(style: *const css.Style) bool {
    return (style.box.overflow_x == .scroll and style.box.overflow_y == .scroll) or style.ui.resize != .none;
}

/// An element entered (`made` its box): where its box scrolls, its
/// bars' parts' styles, where it has any; the root's and the body's
/// for the viewport's (Blink's `ScrollbarStyleSource`): the body's where
/// it has them, else the root's - none where the root's
/// `scrollbar-width` or `scrollbar-color` is not `auto`: the standard
/// properties win. Gives back the element's own, for its record.
pub fn entered(b: *build.Builder, element: *css.Element, made: *Box, root: bool, body: ?*Box) Error!?*const Custom {
    if (!made.flags.scrolls and !root and body == null) return null;
    var found: Custom = .{};
    if (!ask(b.styler, b.cascade, element, cornerPresent(made.style), &found)) return null;
    const kept = b.pool.create(Custom) orelse return error.OutOfMemory;
    kept.* = found;
    if (made.flags.scrolls) made.custom_bars = kept;
    if (root) made.custom_bars = kept;
    if (body) |r| {
        const st = r.style.layout;
        if (st.scrollbar_width == .auto and st.scrollbar_color_auto) r.custom_bars = kept;
    }
    return kept;
}

/// The bars' parts of a box: its own; a frame's holder's, its page's
/// viewport's.
pub fn of(box: *const Box) ?*const Custom {
    if (box.nested) |f| if (f.page) |inner| if (inner.root) |r| return r.custom_bars;
    return box.custom_bars;
}

/// How thick a bar is, in 64ths: its `::-webkit-scrollbar`'s width -
/// its height across a horizontal one -, a percentage of nothing (Blink
/// gives the size 0 to take one of); 15 pixels for `auto`; none where it
/// is not shown.
pub fn thickness(c: *const Custom, vertical: bool) i32 {
    const axis = &c.styles[@intFromBool(vertical)][0];
    const st = axis[@intFromEnum(Variant.normal)] orelse axis[@intFromEnum(Variant.disabled)] orelse axis[1] orelse axis[2] orelse return 0;
    if (st.box.display.box == .none) return 0;
    return sizeAlong(st, !vertical, 0, 15) *| seam.unit;
}

/// A part's size, in whole pixels: across its bar its width - its
/// height (`height`) -, within its min and max, a percentage of
/// `container`; `auto` for `auto` (Blink's `ComputeWidth`).
fn sizeAlong(st: *const css.Style, height: bool, container: i32, auto: i32) i32 {
    const b = st.box;
    const size = if (height) b.height else b.width;
    const least = if (height) b.min_height else b.min_width;
    const most = if (height) b.max_height else b.max_width;
    const v = sizeOf(size, container, auto);
    const low = if (least.kind == .auto) 0 else sizeOf(least, container, auto);
    const high = if (most.kind == .none) v else sizeOf(most, container, auto);
    return @max(low, @min(high, v));
}

fn sizeOf(size: css.Size, container: i32, auto: i32) i32 {
    if (size.kind != .length_percentage) return auto;
    const v = size.value.of(@floatFromInt(container));
    if (!(v > 0)) return 0;
    return @intFromFloat(@min(v, 1e6));
}

/// A part's margins along its bar, in whole pixels: the start's and the
/// end's (Blink's `MarginOutsets`, rounded; a percentage of nothing).
fn marginsAlong(st: *const css.Style, vertical: bool) [2]i32 {
    const m = st.edges.margin;
    const sides: [2]usize = if (vertical) .{ 0, 2 } else .{ 3, 1 };
    var out: [2]i32 = .{ 0, 0 };
    for (sides, 0..) |side, i| {
        if (m[side].kind != .length_percentage) continue;
        out[i] = @intFromFloat(@round(@max(-1e6, @min(1e6, m[side].value.px))));
    }
    return out;
}

/// A stretch along a bar, in whole pixels from its start.
pub const Span = struct { at: i32 = 0, len: i32 = 0 };

/// Where a bar's parts are along it, in whole pixels, as it is scrolled
/// and pointed at now; each part's style as it is drawn, null for a part
/// not drawn.
pub const Geometry = struct {
    long: i32 = 0,
    styles: [part_count]?*const css.Style = @splat(null),
    spans: [part_count]Span = @splat(.{}),
    /// The track (Blink's `TrackRect`), and that less its pieces'
    /// margins, what the thumb moves along.
    track: Span = .{},
    along: Span = .{},
    /// The thumb, drawn or not: what a press finds (Blink's `ThumbRect`).
    thumb: Span = .{},
    buttons: bool = false,
};

fn isBlock(st: *const css.Style) bool {
    const d = st.box.display;
    return d.box == .normal and d.outside == .block and d.inside == .flow and !d.list_item;
}

/// The variant of `part` drawn: disabled where the bar's content fits,
/// else pressed where it is the part pressed, hovered where it is under
/// the pointer.
fn variantOf(part: Part, vertical: bool, disabled: bool, hovered: [2]u32, pressed: [2]u32) Variant {
    if (disabled) return .disabled;
    if (holds(part, vertical, pressed[0], @intCast(pressed[1]))) return .active;
    if (holds(part, vertical, hovered[0], @intCast(hovered[1]))) return .hover;
    return .normal;
}

/// Which of the track's pieces the track found at a point is
/// (`Scroll.hovered_piece`): none, the one before the thumb, the one
/// after it - Blink's `SplitTrack` at the thumb's ends.
pub const Piece = struct {
    pub const none: u8 = 0;
    pub const back: u8 = 1;
    pub const forward: u8 = 2;
};

/// Whether `part` is hovered or pressed where `hp` (`HTMLHP_*`) is: the
/// bar where any part of it is, the track where the thumb or the track
/// is, a button where its arrow is, a piece where the track is on its
/// side of the thumb (`piece`, `Piece`).
fn holds(part: Part, vertical: bool, hp: u32, piece: u8) bool {
    const back: u32 = if (vertical) sdk_html.HTMLHP_ARROW_UP else sdk_html.HTMLHP_ARROW_LEFT;
    const forth: u32 = if (vertical) sdk_html.HTMLHP_ARROW_DOWN else sdk_html.HTMLHP_ARROW_RIGHT;
    const thumb: u32 = if (vertical) sdk_html.HTMLHP_THUMB_V else sdk_html.HTMLHP_THUMB_H;
    const track: u32 = if (vertical) sdk_html.HTMLHP_TRACK_V else sdk_html.HTMLHP_TRACK_H;
    const on = hp == back or hp == forth or hp == thumb or hp == track;
    if (!on) return false;
    return switch (part) {
        .bg => true,
        .track => hp == thumb or hp == track,
        .back_start, .back_end => hp == back,
        .forward_start, .forward_end => hp == forth,
        .thumb => hp == thumb,
        .back_piece => hp == track and piece == Piece.back,
        .forward_piece => hp == track and piece == Piece.forward,
    };
}

/// A bar of `box`'s, `long` by `thick` pixels, laid out as Blink's
/// `CustomScrollbar` places its parts (`PositionScrollbarParts`).
pub fn geometry(c: *const Custom, box: *const Box, vertical: bool, long: i32, thick: i32) Geometry {
    _ = thick;
    var g = Geometry{ .long = long };
    var seen: f32 = 0;
    var whole: f32 = 0;
    var at: f32 = 0;
    var hovered: [2]u32 = .{ 0, 0 };
    var pressed: [2]u32 = .{ 0, 0 };
    if (box.scroll) |s| {
        const port = box.scrollport();
        seen = @floatFromInt(if (vertical) port[3] else port[2]);
        whole = @floatFromInt(if (vertical) s.height else s.width);
        at = @floatFromInt(if (vertical) s.y else s.x);
        hovered = .{ s.hovered, s.hovered_piece };
        pressed = .{ s.pressed, s.pressed_piece };
    }
    const disabled = whole - seen <= 0 or whole <= 0;
    const axis = &c.styles[@intFromBool(vertical)];
    for (0..part_count) |p| {
        const part: Part = @enumFromInt(p);
        const st = axis[p][@intFromEnum(variantOf(part, vertical, disabled, hovered, pressed))] orelse continue;
        if (st.box.display.box == .none) continue;
        // The inner buttons only where they are blocks, the outer where
        // the theme has buttons - Linux's has.
        if ((part == .back_end or part == .forward_start) and !isBlock(st)) continue;
        g.styles[p] = st;
    }
    g.spans[0] = .{ .at = 0, .len = long };
    var lengths: [part_count]i32 = @splat(0);
    for ([_]Part{ .back_start, .forward_start, .back_end, .forward_end }) |part| {
        const st = g.styles[@intFromEnum(part)] orelse continue;
        lengths[@intFromEnum(part)] = sizeAlong(st, vertical, long, 15);
    }
    const bs = lengths[@intFromEnum(Part.back_start)];
    const fs = lengths[@intFromEnum(Part.forward_start)];
    const be = lengths[@intFromEnum(Part.back_end)];
    const fe = lengths[@intFromEnum(Part.forward_end)];
    g.buttons = bs + fs + be + fe <= long;
    if (g.buttons) {
        g.spans[@intFromEnum(Part.back_start)] = .{ .at = 0, .len = bs };
        g.spans[@intFromEnum(Part.forward_start)] = .{ .at = bs, .len = fs };
        g.spans[@intFromEnum(Part.forward_end)] = .{ .at = long - fe, .len = fe };
        g.spans[@intFromEnum(Part.back_end)] = .{ .at = long - fe - be, .len = be };
        const margins = if (g.styles[@intFromEnum(Part.track)]) |st| marginsAlong(st, vertical) else [2]i32{ 0, 0 };
        const start = bs + fs + margins[0];
        const end = be + fe + margins[1];
        g.track = .{ .at = start, .len = @max(0, long - start - end) };
    } else {
        for ([_]Part{ .back_start, .forward_start, .back_end, .forward_end }) |part| g.styles[@intFromEnum(part)] = null;
        g.track = .{ .at = 0, .len = long };
    }
    g.spans[@intFromEnum(Part.track)] = g.track;
    // The track less the pieces' margins (`ConstrainTrackRectToTrackPieces`).
    var from = g.track.at;
    var to = g.track.at + g.track.len;
    if (g.styles[@intFromEnum(Part.back_piece)]) |st| from += marginsAlong(st, vertical)[0];
    if (g.styles[@intFromEnum(Part.forward_piece)]) |st| to -= marginsAlong(st, vertical)[1];
    g.along = .{ .at = from, .len = @max(0, to - from) };
    const track = g.along.len;
    // The thumb: as long of the track as what is seen is of all there
    // is, rounded, no shorter than its own length nor longer than the
    // track (cc's `CalculateScrollbarThumbLength`), as far along as the
    // box is scrolled of the most it may be, a pixel at least once it
    // is scrolled at all (`ThumbPosition`).
    var length: i32 = 0;
    var moved: i32 = 0;
    if (!disabled and track > 0) {
        const least = if (g.styles[@intFromEnum(Part.thumb)]) |st| sizeAlong(st, vertical, long, 17) else 0;
        const proportional: i32 = @intFromFloat(@round(seen / whole * @as(f32, @floatFromInt(track))));
        length = @min(@max(proportional, least), track);
        const place = @max(0, at) * @as(f32, @floatFromInt(track - length)) / (whole - seen);
        moved = if (place > 0 and place < 1) 1 else @intFromFloat(@min(place, @as(f32, @floatFromInt(track))));
    }
    g.thumb = .{ .at = from + moved, .len = length };
    g.spans[@intFromEnum(Part.thumb)] = g.thumb;
    if (length == 0) g.styles[@intFromEnum(Part.thumb)] = null;
    const before = moved + @divTrunc(length, 2);
    g.spans[@intFromEnum(Part.back_piece)] = .{ .at = from, .len = before };
    g.spans[@intFromEnum(Part.forward_piece)] = .{ .at = from + before, .len = @max(0, to - (from + before)) };
    return g;
}

/// What a press at `along` pixels from a bar's start finds (Blink's
/// `CustomScrollbarTheme::HitTest`), as `HTMLHP_*`: on the track the
/// thumb or the track; off it a button's arrow; the track for the bar
/// around them.
pub fn partAt(c: *const Custom, box: *const Box, vertical: bool, long: i32, thick: i32, along: i32) u32 {
    const g = geometry(c, box, vertical, long, thick);
    const back: u32 = if (vertical) sdk_html.HTMLHP_ARROW_UP else sdk_html.HTMLHP_ARROW_LEFT;
    const forth: u32 = if (vertical) sdk_html.HTMLHP_ARROW_DOWN else sdk_html.HTMLHP_ARROW_RIGHT;
    const thumb: u32 = if (vertical) sdk_html.HTMLHP_THUMB_V else sdk_html.HTMLHP_THUMB_H;
    const track: u32 = if (vertical) sdk_html.HTMLHP_TRACK_V else sdk_html.HTMLHP_TRACK_H;
    const In = struct {
        fn span(s: Span, a: i32) bool {
            return a >= s.at and a < s.at + s.len;
        }
    };
    if (In.span(g.track, along)) return if (In.span(g.thumb, along)) thumb else track;
    for ([_]Part{ .back_start, .forward_end, .back_end, .forward_start }) |part| {
        if (g.styles[@intFromEnum(part)] == null) continue;
        if (!In.span(g.spans[@intFromEnum(part)], along)) continue;
        return if (part == .back_start or part == .back_end) back else forth;
    }
    return track;
}

/// Which of the track's pieces a point at `along` pixels from a bar's
/// start is on (`Piece`): none off the track, on the thumb or where
/// there is no thumb (Blink finds no part on a bar disabled).
pub fn pieceAt(c: *const Custom, box: *const Box, vertical: bool, long: i32, thick: i32, along: i32) u8 {
    const g = geometry(c, box, vertical, long, thick);
    if (g.thumb.len == 0) return Piece.none;
    if (along < g.track.at or along >= g.track.at + g.track.len) return Piece.none;
    if (along < g.thumb.at) return Piece.back;
    if (along >= g.thumb.at + g.thumb.len) return Piece.forward;
    return Piece.none;
}

/// A bar's parts as `widgets.BarParts` has a theme's, in 64ths: its
/// start's buttons, the track the thumb moves along, the thumb across
/// the whole bar.
pub fn partsOf(c: *const Custom, box: *const Box, vertical: bool, long: i32, thick: i32) struct { button: i32, track_at: i32, track: i32, thumb_at: i32, thumb: i32, across: i32 } {
    const g = geometry(c, box, vertical, long, thick);
    const u = seam.unit;
    const button = if (g.buttons) g.spans[@intFromEnum(Part.back_start)].len + g.spans[@intFromEnum(Part.forward_start)].len else 0;
    return .{
        .button = button * u,
        .track_at = g.along.at * u,
        .track = g.along.len * u,
        .thumb_at = if (g.thumb.len > 0) g.thumb.at * u else 0,
        .thumb = g.thumb.len * u,
        .across = thick * u,
    };
}

/// The order Blink paints a bar's parts in
/// (`PaintTrackBackgroundAndButtons`, then the thumb).
const paint_order = [_]Part{ .bg, .back_start, .back_end, .forward_start, .forward_end, .track, .back_piece, .forward_piece, .thumb };

/// A bar `long` by `thick` pixels at (`bar_x`, `bar_y`), each of its
/// parts drawn as a box, by `fill(context, x0, y0, x1, y1, colour)`.
pub fn draw(c: *const Custom, box: *const Box, vertical: bool, long: i32, thick: i32, bar_x: i32, bar_y: i32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    const g = geometry(c, box, vertical, long, thick);
    for (paint_order) |part| {
        const st = g.styles[@intFromEnum(part)] orelse continue;
        const span = g.spans[@intFromEnum(part)];
        if (span.len <= 0) continue;
        // What a part paints beyond itself - its shadows, its outline -
        // within the bar alone.
        const clip = if (vertical) [4]i32{ bar_x, bar_y, bar_x + thick, bar_y + long } else [4]i32{ bar_x, bar_y, bar_x + long, bar_y + thick };
        if (vertical) {
            partBox(st, bar_x, bar_y + span.at, thick, span.len, clip, context, fill);
        } else {
            partBox(st, bar_x + span.at, bar_y, span.len, thick, clip, context, fill);
        }
    }
}

const Rounded = part_paint.Rounded;

/// A part drawn as a box `w` by `h` pixels at (`x`, `y`): its
/// background colour clipped to its `background-clip`'s box, then its
/// borders, each solid in its colour, the box's corners rounded as its
/// `border-radius` has them (scaled down where they overlap) - each
/// pixel covered as much as 16 points in it are. Its gradients, shadows
/// and outline as `part_paint` paints them (since 1.79), within `clip`.
fn partBox(st: *const css.Style, x: i32, y: i32, w: i32, h: i32, clip_rect: [4]i32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    const e = st.edges;
    const fw: f32 = @floatFromInt(w);
    const fh: f32 = @floatFromInt(h);
    var outer = Rounded{ .x = 0, .y = 0, .w = fw, .h = fh, .r = undefined };
    for (0..4) |i| {
        outer.r[i] = .{ @max(0, e.radius[i].horizontal.of(fw)), @max(0, e.radius[i].vertical.of(fh)) };
    }
    // Radii too large for the box scaled down together (CSS
    // Backgrounds 3's 5.5).
    var f: f32 = 1;
    const sums = [4]f32{ outer.r[0][0] + outer.r[1][0], outer.r[1][1] + outer.r[2][1], outer.r[2][0] + outer.r[3][0], outer.r[3][1] + outer.r[0][1] };
    const sides = [4]f32{ fw, fh, fw, fh };
    for (sums, sides) |sum, side| if (sum > side and sum > 0) {
        f = @min(f, side / sum);
    };
    for (&outer.r) |*r| {
        r[0] *= f;
        r[1] *= f;
    }
    var border: [4]f32 = undefined;
    for (0..4) |i| border[i] = if (e.border_style[i] == .none or e.border_style[i] == .hidden) 0 else @max(0, e.border_width[i]);
    const inner = outer.inset(border);
    const bg = st.background;
    const clip_count = bg.clip_count;
    const layer: u32 = if (bg.image_count > 0) bg.image_count - 1 else 0;
    const clip: css.VisualBox = if (bg.clips) |cl| (if (clip_count > 0) cl[layer % clip_count] else .border_box) else .border_box;
    var padding: [4]f32 = undefined;
    for (0..4) |i| padding[i] = @max(0, e.padding[i].of(fw));
    var colours: [4]u32 = undefined;
    for (0..4) |i| colours[i] = colourOf(st, e.border_color[i]);
    const has_border = border[0] > 0 or border[1] > 0 or border[2] > 0 or border[3] > 0;
    // Under a border solid and opaque all round, the background only
    // within it: none of it seen at the border's rounded edge (Blink's
    // `kBackgroundBleedClipLayer`).
    const covered = for (0..4) |i| {
        if (border[i] <= 0 or e.border_style[i] != .solid or colours[i] >> 24 != 0xFF) break false;
    } else true;
    const ground = switch (clip) {
        .border_box => if (covered) inner else outer,
        .padding_box => inner,
        .content_box => inner.inset(padding),
    };
    const ground_colour = colourOf(st, bg.color);
    if (part_paint.fancy(st)) {
        fancyBox(st, x, y, w, h, clip_rect, &outer, &inner, &ground, ground_colour, border, colours, covered, context, fill);
        return;
    }
    const Run = struct {
        colour: u32 = 0,
        from: i32 = 0,
        fn flush(r: *@This(), ctx: @TypeOf(context), to: i32, at_y: i32, ox: i32, oy: i32) void {
            if (r.colour >> 24 != 0 and to > r.from) fill(ctx, ox + r.from, oy + at_y, ox + to, oy + at_y + 1, r.colour);
        }
    };
    var py: i32 = 0;
    while (py < h) : (py += 1) {
        // Under a border all round, the border first - its whole outer
        // shape - and the background within it over it; else the
        // background, then the border's ring over it.
        for (0..2) |pass| {
            const ground_pass = (pass == 0) != covered;
            if (ground_pass and ground_colour >> 24 == 0) continue;
            if (!ground_pass and !has_border) continue;
            var run = Run{};
            var px: i32 = 0;
            while (px < w) : (px += 1) {
                var colour: u32 = 0;
                if (ground_pass) {
                    const n = ground.cover(px, py);
                    colour = if (n == 0) 0 else if (n == 16) ground_colour else shareOf(ground_colour, @intCast(n * 255 / 16));
                } else {
                    const n_out = outer.cover(px, py);
                    const n_in = if (covered) 0 else inner.cover(px, py);
                    const n = if (n_out > n_in) n_out - n_in else 0;
                    if (n > 0) {
                        const side = sideAt(@as(f32, @floatFromInt(px)) + 0.5, @as(f32, @floatFromInt(py)) + 0.5, fw, fh, border);
                        const c = colours[side];
                        colour = if (n == 16) c else shareOf(c, @intCast(n * 255 / 16));
                    }
                }
                if (colour != run.colour) {
                    run.flush(context, px, py, x, y);
                    run = .{ .colour = colour, .from = px };
                }
            }
            run.flush(context, w, py, x, y);
        }
    }
}

/// A part with gradients, shadows or an outline, a pixel at a time: its
/// outer shadows, its background colour and gradients, its inset
/// shadows, its borders, its outline - each over the one before.
noinline fn fancyBox(st: *const css.Style, x: i32, y: i32, w: i32, h: i32, clip_rect: [4]i32, outer: *const Rounded, inner: *const Rounded, ground: *const Rounded, ground_colour: u32, border: [4]f32, colours: [4]u32, covered: bool, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    const fw: f32 = @floatFromInt(w);
    const fh: f32 = @floatFromInt(h);
    var laid_buf: [4]part_paint.Laid = undefined;
    const laid = laid_buf[0..part_paint.layOut(st, inner.w, inner.h, &laid_buf)];
    const area = [4]f32{ inner.x, inner.y, inner.w, inner.h };
    const has_border = border[0] > 0 or border[1] > 0 or border[2] > 0 or border[3] > 0;
    const out: i32 = @intFromFloat(part_paint.reach(st));
    const x0 = @max(-out, clip_rect[0] - x);
    const x1 = @min(w + out, clip_rect[2] - x);
    const y0 = @max(-out, clip_rect[1] - y);
    const y1 = @min(h + out, clip_rect[3] - y);
    const base = part_paint.Premul.of(ground_colour);
    var py = y0;
    while (py < y1) : (py += 1) {
        var run_colour: u32 = 0;
        var run_from: i32 = x0;
        var px = x0;
        while (px < x1) : (px += 1) {
            var c = part_paint.outerShadows(st, outer, px, py);
            const n_ground = ground.cover(px, py);
            if (n_ground > 0) {
                var g = part_paint.ground(st, laid, area, px, py, base);
                g = g.under(part_paint.insetShadows(st, inner, px, py));
                c = c.under(g.scaled(@as(f32, @floatFromInt(n_ground)) / 16));
            }
            if (has_border) {
                const n_out = outer.cover(px, py);
                const n_in = if (covered) 0 else inner.cover(px, py);
                const n = if (n_out > n_in) n_out - n_in else 0;
                if (n > 0) {
                    const side = sideAt(@as(f32, @floatFromInt(px)) + 0.5, @as(f32, @floatFromInt(py)) + 0.5, fw, fh, border);
                    const ring = part_paint.Premul.of(colours[side]).scaled(@as(f32, @floatFromInt(n)) / 16);
                    // Under a border all round, the background within
                    // it over it.
                    c = if (covered) ring.under(c) else c.under(ring);
                }
            }
            c = c.under(part_paint.outline(st, outer, px, py));
            const colour = c.argb();
            if (colour != run_colour) {
                if (run_colour >> 24 != 0 and px > run_from) fill(context, x + run_from, y + py, x + px, y + py + 1, run_colour);
                run_colour = colour;
                run_from = px;
            }
        }
        if (run_colour >> 24 != 0 and x1 > run_from) fill(context, x + run_from, y + py, x + x1, y + py + 1, run_colour);
    }
}

/// Which border a point in it is of - top, right, bottom, left -: the
/// one it is nearest of each as far as that border is wide, as a box's
/// corners are split.
fn sideAt(px: f32, py: f32, w: f32, h: f32, border: [4]f32) usize {
    const far = [4]f32{ py, w - px, h - py, px };
    var best: usize = 0;
    var least: f32 = std.math.inf(f32);
    for (0..4) |i| {
        if (border[i] <= 0) continue;
        const d = far[i] / border[i];
        if (d < least) {
            least = d;
            best = i;
        }
    }
    return best;
}

fn colourOf(style: *const css.Style, c: css.Colour) u32 {
    return if (c.current) style.text.color.argb else c.argb;
}

fn shareOf(colour: u32, share: u8) u32 {
    const alpha: u32 = (colour >> 24) * share / 255;
    return alpha << 24 | (colour & 0xFFFFFF);
}

/// The colour a box's corner where its custom bars meet is drawn in: its
/// `::-webkit-scrollbar-corner`'s background, white without one (Blink's
/// `CustomScrollbarTheme::PaintScrollCorner`); its resizer's where it
/// resizes and has a `::-webkit-resizer`.
pub fn cornerColour(c: *const Custom, resizer: bool) u32 {
    if (resizer) if (c.resizer) |st| return colourOf(st, st.background.color);
    if (c.corner) |st| return colourOf(st, st.background.color);
    return 0xFFFFFFFF;
}
