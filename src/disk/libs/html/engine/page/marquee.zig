// SPDX-License-Identifier: MIT
//! `<marquee>` (HTML's §16.2, since 1.75): what it holds moved across it
//! as Chrome 159 moves it (Blink's `HTMLMarqueeElement`), through the
//! page's animation frames (`Page.animate`): its box clips what it holds
//! and scrolls it (`overflow: hidden`), and its scroll offset is set
//! from the page's time - what it holds drawn, and found by a point,
//! where it has moved to.
//!
//! **How it moves**: along its `direction` - `left` (the default),
//! `right`, `up`, `down` -, as its `behavior` says: `scroll` (the
//! default) in from one edge and out at the other, `slide` in from one
//! edge until it reaches the other, `alternate` between its two edges
//! and back; `scrollamount` pixels (6) each `scrolldelay` milliseconds
//! (85; less than 60 is 60 without `truespeed`), at an even speed, as
//! Chrome animates it; `loop` times - `-1`, the default, for ever -,
//! standing where the last time ended. Each marquee from the time the
//! page first laid one out.
const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");

const Box = box_mod.Box;
const Node = tree.Node;

const Direction = enum { left, right, up, down };
const Behavior = enum { scroll, slide, alternate };

/// A marquee's attributes as Blink reads them.
const Settings = struct {
    direction: Direction = .left,
    behavior: Behavior = .scroll,
    amount: f64 = 6,
    delay: f64 = 85,
    loop: i64 = -1,
};

fn settingsOf(node: *const Node) Settings {
    var s = Settings{};
    if (tree.attributeValue(node, "direction")) |v| {
        const t = mem.trim(u8, v, " \t\n\r\x0C");
        inline for (.{ "left", "right", "up", "down" }, .{ Direction.left, .right, .up, .down }) |name, d| {
            if (ascii.eqlIgnoreCase(t, name)) s.direction = d;
        }
    }
    if (tree.attributeValue(node, "behavior")) |v| {
        const t = mem.trim(u8, v, " \t\n\r\x0C");
        inline for (.{ "scroll", "slide", "alternate" }, .{ Behavior.scroll, .slide, .alternate }) |name, b| {
            if (ascii.eqlIgnoreCase(t, name)) s.behavior = b;
        }
    }
    if (tree.attributeValue(node, "scrollamount")) |v| if (integer(v)) |n| if (n >= 0) {
        s.amount = @floatFromInt(n);
    };
    if (tree.attributeValue(node, "scrolldelay")) |v| if (integer(v)) |n| if (n >= 0) {
        s.delay = @floatFromInt(n);
    };
    if (s.delay < 60 and tree.attribute(node, "truespeed") == null) s.delay = 60;
    if (tree.attributeValue(node, "loop")) |v| if (integer(v)) |n| {
        s.loop = if (n == 0 or n < -1) -1 else n;
    };
    return s;
}

/// HTML's rules for parsing integers; null for none.
fn integer(text: []const u8) ?i64 {
    const v = mem.trimStart(u8, text, " \t\n\r\x0C");
    var at: usize = 0;
    var negative = false;
    if (at < v.len and (v[at] == '-' or v[at] == '+')) {
        negative = v[at] == '-';
        at += 1;
    }
    const start = at;
    var n: i64 = 0;
    while (at < v.len and ascii.isDigit(v[at])) : (at += 1) n = @min(n * 10 + (v[at] - '0'), 1 << 40);
    if (at == start) return null;
    return if (negative) -n else n;
}

/// Where what a marquee holds is moved to at `elapsed` seconds from
/// its start, in pixels along its direction from its content box's
/// start, as Blink's `HTMLMarqueeElement::GetAnimationParameters` has
/// it - `container` its content box's size that way, `content` what it
/// holds -, and whether it moves on after; null where it does not move.
fn offsetAt(s: Settings, container: f64, content: f64, elapsed: f64) ?struct { at: f64, moving: bool } {
    const reversed = s.direction == .right or s.direction == .down;
    const inner = container - content;
    var begin: f64 = 0;
    var end: f64 = 0;
    var distance: f64 = 0;
    switch (s.behavior) {
        .alternate => {
            const low = @min(inner, 0);
            const high = @max(inner, 0);
            begin = if (reversed) low else high;
            end = if (reversed) high else low;
            distance = @abs(inner);
        },
        .slide => {
            begin = if (reversed) -content else container;
            end = if (reversed) inner else 0;
            distance = container;
        },
        .scroll => {
            begin = if (reversed) -content else container;
            end = if (reversed) container else -content;
            distance = container + content;
        },
    }
    if (s.amount <= 0 or distance <= 0) return null;
    const duration = distance * s.delay / s.amount / 1000;
    if (duration <= 0) return null;
    const t = @max(0, elapsed);
    const round = @floor(t / duration);
    if (s.loop > 0 and round >= @as(f64, @floatFromInt(s.loop))) {
        const last = @as(f64, @floatFromInt(s.loop)) - 1;
        const back = s.behavior == .alternate and @mod(last, 2) == 1;
        return .{ .at = if (back) begin else end, .moving = false };
    }
    const frac = (t - round * duration) / duration;
    const back = s.behavior == .alternate and @mod(round, 2) == 1;
    const from = if (back) end else begin;
    const to = if (back) begin else end;
    return .{ .at = from + (to - from) * frac, .moving = true };
}

/// What a marquee box's scroll is set to at `elapsed` seconds: its
/// box, and whether it moves on.
pub const Moved = struct { changed: bool, moving: bool };

/// `box`, a marquee's, scrolled to where what it holds is at `elapsed`
/// seconds from its start.
pub fn place(box: *Box, elapsed: f64) Moved {
    const node = box.node orelse return .{ .changed = false, .moving = false };
    const s = box.scroll orelse return .{ .changed = false, .moving = false };
    const settings = settingsOf(node);
    const across = settings.direction == .left or settings.direction == .right;
    const u: f64 = @floatFromInt(seam.unit);
    // Its content box that way, and what it holds as far as that
    // reaches - its max-content size, as the nowrap of its sheet lays a
    // horizontal one's out.
    const container: f64 = @as(f64, @floatFromInt(if (across) box.contentWidth() else box.contentHeight())) / u;
    const reach = flow.overflowOf(box, 0);
    const held = if (across) reach[0] -| box.padding[box_mod.left] -| box.padding[box_mod.right] else reach[1] -| box.padding[box_mod.top] -| box.padding[box_mod.bottom];
    const content: f64 = @as(f64, @floatFromInt(@max(0, held))) / u;
    const o = offsetAt(settings, container, content, elapsed) orelse return .{ .changed = false, .moving = false };
    // Moved by whole pixels, as the drawn scroll is.
    const at: i32 = @intFromFloat(std.math.clamp(@round(o.at), -1e6, 1e6));
    const scroll = -at * seam.unit;
    var changed = false;
    if (across and s.x != scroll) {
        s.x = scroll;
        s.y = 0;
        changed = true;
    } else if (!across and s.y != scroll) {
        s.y = scroll;
        s.x = 0;
        changed = true;
    }
    return .{ .changed = changed, .moving = o.moving };
}

/// Whether `box` is a marquee's that moves what it holds.
pub fn isMarquee(box: *const Box) bool {
    if (box.flags.anonymous or box.scroll == null) return false;
    const n = box.node orelse return false;
    return tree.isHtml(n, .marquee);
}

test "a marquee's offsets as Blink's animation has them" {
    const s = Settings{};
    // 100 pixels wide, 20 of text: in from 100, out at -20, 6 pixels
    // each 85 ms.
    const a = offsetAt(s, 100, 20, 0).?;
    try std.testing.expectEqual(@as(f64, 100), a.at);
    const half = 120.0 * 85.0 / 6.0 / 1000.0 / 2.0;
    try std.testing.expectApproxEqAbs(@as(f64, 40), offsetAt(s, 100, 20, half).?.at, 0.001);
    const once = Settings{ .behavior = .slide, .loop = 1 };
    const done = offsetAt(once, 100, 20, 100).?;
    try std.testing.expect(!done.moving);
    try std.testing.expectEqual(@as(f64, 0), done.at);
}
