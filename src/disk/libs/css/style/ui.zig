// SPDX-License-Identifier: MIT
//! The UI group (css.library 1.11, E45): what fields, the pointer and
//! scrolling read - CSS UI 4's `appearance`, `accent-color`, the caret,
//! `field-sizing`, `user-select`, `cursor` with its pictures, `resize`
//! and `interactivity`; `touch-action`; CSSOM View's `scroll-behavior`;
//! CSS Overscroll Behavior 1; CSS Scroll Snap 1's snapping, paddings and
//! margins; CSS Scroll Anchoring 1's `overflow-anchor` - worked out into
//! `css.UI`. The handlers are computed.zig's slots', which read the
//! values as the other groups' do.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const effects = @import("effects.zig");
const grammar = @import("grammar.zig");
const Match = grammar.Match;
const Builder = computed.Builder;
const Source = computed.Source;
const Error = computed.Error;

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

fn isWord(m: Match, word: []const u8) bool {
    return m.role == .leaf and m.node.kind == .keyword and eql(m.node.text, word);
}

/// The leaves of a value outside its functions, in order.
const Leaves = struct {
    matches: []const Match,
    at: usize = 0,

    fn next(l: *Leaves) ?Match {
        while (l.at < l.matches.len) {
            const m = l.matches[l.at];
            l.at += 1;
            switch (m.role) {
                .leaf => return m,
                .function => l.at += m.inner,
                else => {},
            }
        }
        return null;
    }
};

/// `accent-color`: `auto`, or a colour (`currentcolor` the element's,
/// which an element that inherits it takes as its own).
pub fn accentColor(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (isWord(m, "auto")) {
        b.ui.accent_color_auto = true;
        b.ui.accent_color = .{};
        return;
    }
    b.ui.accent_color_auto = false;
    b.ui.accent_color = try computed.colourOf(b, s, m);
}

/// `caret-color`: the caret's colour, and the second, of the text under
/// a block caret; `auto` for either is the text's colour.
pub fn caretColor(b: *Builder, s: Source) Error!void {
    var leaves = Leaves{ .matches = s.matches };
    b.ui.caret_color_auto = true;
    b.ui.caret_color = .{ .current = true };
    b.ui.caret_text_auto = true;
    b.ui.caret_text = .{ .current = true };
    var n: usize = 0;
    while (leaves.next()) |m| : (n += 1) {
        const auto = isWord(m, "auto");
        const colour: css.Colour = if (auto) .{ .current = true } else try computed.colourOf(b, s, m);
        if (n == 0) {
            b.ui.caret_color_auto = auto;
            b.ui.caret_color = colour;
        } else {
            b.ui.caret_text_auto = auto;
            b.ui.caret_text = colour;
        }
    }
}

/// `cursor`: its pictures, each with its hot spot where two numbers
/// follow it, and the keyword after them.
pub fn cursor(b: *Builder, s: Source) Error!void {
    var images: [16]css.CursorImage = undefined;
    var n: usize = 0;
    var keyword: css.Cursor = .auto;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        var leaves = Leaves{ .matches = item };
        var numbers: [2]f32 = .{ 0, 0 };
        var count: usize = 0;
        var image = false;
        for (item) |m| {
            if (m.role == .function or (m.role == .leaf and m.node.kind == .basic and m.node.basic == .url)) image = true;
        }
        if (!image) {
            while (leaves.next()) |m| if (m.node.kind == .keyword) {
                if (computed.enumOf(css.Cursor, m.node.text)) |k| keyword = k;
            };
            continue;
        }
        while (leaves.next()) |m| {
            if (m.node.kind != .basic or m.node.basic == .url) continue;
            if (count < 2) numbers[count] = @floatCast(try computed.numberOf(b, s, m));
            count += 1;
        }
        if (n == images.len) continue;
        images[n] = .{
            .image = try effects.imageOf(b, s, item),
            .hotspot = count == 2,
            .x = numbers[0],
            .y = numbers[1],
        };
        n += 1;
    }
    b.ui.cursor = keyword;
    b.ui.cursor_image_count = @intCast(n);
    b.ui.cursor_images = if (n == 0) null else try computed.keepSlice(b, css.CursorImage, images[0..n]);
}

/// `touch-action`: its words as `CSSTA_*` bits, 0 for `auto`.
pub fn touchAction(b: *Builder, s: Source) Error!void {
    const words = [_]struct { []const u8, u32 }{
        .{ "pan-x", css.CSSTA_PAN_X },           .{ "pan-left", css.CSSTA_PAN_LEFT },
        .{ "pan-right", css.CSSTA_PAN_RIGHT },   .{ "pan-y", css.CSSTA_PAN_Y },
        .{ "pan-up", css.CSSTA_PAN_UP },         .{ "pan-down", css.CSSTA_PAN_DOWN },
        .{ "pinch-zoom", css.CSSTA_PINCH_ZOOM }, .{ "manipulation", css.CSSTA_MANIPULATION },
        .{ "none", css.CSSTA_NONE },
    };
    var bits: u32 = 0;
    var leaves = Leaves{ .matches = s.matches };
    while (leaves.next()) |m| {
        if (m.node.kind != .keyword) continue;
        for (words) |w| if (eql(m.node.text, w[0])) {
            bits |= w[1];
        };
    }
    b.ui.touch_action = bits;
}

/// `overscroll-behavior-x` (0) or `-y` (1).
pub fn overscrollInto(comptime index: usize) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const word = computed.firstKeyword(s) orelse return;
            if (computed.enumOf(css.Overscroll, word)) |v| b.ui.overscroll_behavior[index] = v;
        }
    }.f;
}

/// `scroll-snap-type`: the axis, and `mandatory`; `proximity` where
/// neither is written.
pub fn snapType(b: *Builder, s: Source) Error!void {
    b.ui.scroll_snap_type = .none;
    b.ui.scroll_snap_mandatory = false;
    var leaves = Leaves{ .matches = s.matches };
    while (leaves.next()) |m| {
        if (m.node.kind != .keyword) continue;
        if (eql(m.node.text, "mandatory")) {
            b.ui.scroll_snap_mandatory = true;
        } else if (computed.enumOf(css.SnapAxis, m.node.text)) |axis| b.ui.scroll_snap_type = axis;
    }
}

/// `scroll-snap-align`: the block axis's, then the inline axis's - the
/// block axis's again where one is written.
pub fn snapAlign(b: *Builder, s: Source) Error!void {
    var aligns: [2]css.SnapAlign = .{ .none, .none };
    var n: usize = 0;
    var leaves = Leaves{ .matches = s.matches };
    while (leaves.next()) |m| {
        if (m.node.kind != .keyword) continue;
        const v = computed.enumOf(css.SnapAlign, m.node.text) orelse continue;
        if (n < 2) aligns[n] = v;
        n += 1;
    }
    if (n == 1) aligns[1] = aligns[0];
    b.ui.scroll_snap_align = aligns;
}

pub fn snapStop(b: *Builder, s: Source) Error!void {
    b.ui.scroll_snap_stop_always = computed.hasKeyword(s, "always");
}

pub fn overflowAnchor(b: *Builder, s: Source) Error!void {
    b.ui.overflow_anchor_none = computed.hasKeyword(s, "none");
}

/// `scroll-padding-top` and its kin: `auto`, or a length or percentage
/// of the scroll container's scrollport.
pub fn paddingInto(comptime index: usize) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const m = s.matches[0];
            if (isWord(m, "auto")) {
                b.ui.scroll_padding_auto[index] = true;
                b.ui.scroll_padding[index] = .{};
                return;
            }
            b.ui.scroll_padding_auto[index] = false;
            b.ui.scroll_padding[index] = try computed.lengthPercentage(b, s, m);
        }
    }.f;
}

/// `scroll-margin-top` and its kin, in pixels.
pub fn marginInto(comptime index: usize) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const env = b.environment();
            b.ui.scroll_margin[index] = @floatCast(try computed.pixels(b, s, s.matches[0], &env));
        }
    }.f;
}
