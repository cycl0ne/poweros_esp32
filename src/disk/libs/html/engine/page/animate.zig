// SPDX-License-Identifier: MIT
//! A page's animations and transitions run (css.library 1.17's; the
//! html and css plan's E53).
//!
//! **The clock.** A page has a time, in seconds, from what tells it
//! (`Options.seconds`; html.library reads timer.device) - without one it
//! stands still at 0, as the host tools have it. The page takes the time
//! when it is laid out, when a state changes, and when it is animated
//! (`animate`).
//!
//! **An element's animations.** Each element whose style names an
//! animation is kept (`Motion`): for each place in its `animation-name`
//! the name and when it began - the time it first came into the
//! element's style, a name kept in a style as it changes going on where
//! it was -, or for one paused (`animation-play-state`) how far it had
//! come. The cascade is told, as the element is described, each
//! animation's time since it began (`css.Element.animation_times`); one
//! the element did not have before has just begun. One on a scroll or
//! view timeline is told its progress through its range as the page was
//! last laid out and scrolled (`timelines.zig`, since 1.14): none - not
//! applied - until the page has been laid out with it.
//!
//! **Its transitions.** Where a state given an element changes its
//! style, or the page is styled again for one, the cascade is asked to
//! start the element's transitions from its style before to its style
//! now (css.library's `StartTransitions`); an element first styled - as
//! the page is laid out the first time - starts them from its starting
//! style (`@starting-style`). The cascade keeps them; the element keeps
//! the pointer (`css.Element.transitions`).
//!
//! **A frame.** `animate` styles again the elements whose animations or
//! transitions ran at the last frame, as a state given them would
//! (`restyle.zig`): where only what is drawn changed, the page is
//! painted again, else laid out again whole. It answers how long until
//! the next frame is due: none where nothing runs. The cascade keeps the
//! styles of each frame painted again until it is reset: every so many
//! frames the page is styled again whole, and they are given back.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const PointerMap = memory_mod.PointerMap;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");

const Node = tree.Node;
const Error = memory_mod.Error;

/// A frame's time, in microseconds: sixty a second.
pub const frame_us: u64 = 16_667;

/// Frames painted again before the page is styled again whole, which
/// gives back the styles the cascade kept for them.
pub const frames_kept: u32 = 600;

/// One of an element's animations, by its place in `animation-name`.
pub const Run = struct {
    /// Its name, the page's copy; empty for `none`.
    name: []const u8,
    /// When it began, on the page's clock; for one paused, how far it
    /// had come when it was.
    start: f64,
    paused: bool = false,
    /// On the document's timeline, as its style last said
    /// (`animation-timeline: auto`); else on a scroll or view timeline.
    timed: bool = true,
    /// On a scroll or view timeline: its progress through its range,
    /// as `timelines.follow` last took it - NaN for none yet, or a
    /// timeline that is inactive.
    progress: f64 = std.math.nan(f64),
};

/// What an element's animations and transitions keep.
pub const Motion = struct {
    node: *const Node,
    runs: List(Run) = .{},
    /// The times the cascade is told, one for each run.
    times: List(f64) = .{},
    transitions: ?*css.Transitions = null,
    /// Styled at the page's stamp: an element styled before it and not
    /// since is gone from the page.
    stamp: u32 = 0,
    /// One of them ran at the last frame: the element is styled again
    /// at the next.
    live: bool = false,
    /// One of its animations is on a scroll or view timeline.
    driven: bool = false,
    /// An element of an inline `<svg>`'s: the style it was last styled
    /// with, which its transitions start from (`Motions.styledInSvg`,
    /// since 1.64) - it has no record (`restyle.Record`) that keeps one.
    style: ?*const css.Style = null,
};

pub const Motions = struct {
    list: List(*Motion) = .{},
    /// Each element's place in `list`.
    index: PointerMap(u32) = .{},
    stamp: u32 = 1,

    pub fn of(ms: *const Motions, node: *const Node) ?*Motion {
        const at = ms.index.get(node) orelse return null;
        return ms.list.items()[at.*];
    }

    fn make(ms: *Motions, m: Memory, node: *const Node) Error!*Motion {
        if (ms.of(node)) |motion| return motion;
        const motion = m.create(Motion) orelse return error.OutOfMemory;
        motion.* = .{ .node = node };
        ms.list.append(m, motion) catch {
            m.destroy(Motion, motion);
            return error.OutOfMemory;
        };
        try ms.index.put(m, node, @intCast(ms.list.len - 1));
        return motion;
    }

    fn release(m: Memory, styler: seam.Styler, cascade: ?*css.Cascade, motion: *Motion) void {
        for (motion.runs.items()) |r| freeName(m, r.name);
        motion.runs.deinit(m);
        motion.times.deinit(m);
        if (motion.transitions) |t| if (cascade) |c| if (styler.vtable.freeTransitions) |free| free(styler.context, c, t);
        m.destroy(Motion, motion);
    }

    /// Every element's given back: the page goes, or its cascade.
    pub fn deinit(ms: *Motions, m: Memory, styler: seam.Styler, cascade: ?*css.Cascade) void {
        for (ms.list.items()) |motion| release(m, styler, cascade, motion);
        ms.list.deinit(m);
        ms.index.deinit(m);
        ms.* = .{};
    }

    /// A walk of the whole page begun: what it does not style again is
    /// gone after it (`sweep`).
    pub fn begin(ms: *Motions) void {
        ms.stamp +%= 1;
        if (ms.stamp == 0) ms.stamp = 1;
    }

    /// The elements the last walk of the whole page did not style given
    /// back.
    pub fn sweep(ms: *Motions, m: Memory, styler: seam.Styler, cascade: ?*css.Cascade) Error!void {
        var kept: usize = 0;
        const all = ms.list.items();
        for (all) |motion| {
            if (motion.stamp == ms.stamp) {
                all[kept] = motion;
                kept += 1;
            } else release(m, styler, cascade, motion);
        }
        ms.list.len = kept;
        ms.index.clear();
        for (ms.list.items(), 0..) |motion, i| try ms.index.put(m, motion.node, @intCast(i));
    }

    /// The element described for the cascade at `time`: its animations'
    /// times, its transitions.
    pub fn describe(ms: *Motions, m: Memory, node: *const Node, time: f64, e: *css.Element) Error!void {
        e.time = time;
        const motion = ms.of(node) orelse return;
        motion.times.clear();
        for (motion.runs.items()) |r| try motion.times.append(m, if (!r.timed) r.progress else if (r.paused) r.start else time - r.start);
        e.animation_time_count = @intCast(motion.times.len);
        e.animation_times = if (motion.times.len > 0) motion.times.items().ptr else null;
        e.transitions = motion.transitions;
    }

    /// The element styled at `time`: its animations kept up with the
    /// names and play states its style has - one of a name it had going
    /// on, one it did not have beginning now -, and whether one runs.
    /// `left` is the transitions the cascade left the element.
    pub fn styled(ms: *Motions, m: Memory, node: *const Node, style: *const css.Style, time: f64, left: ?*css.Transitions) Error!void {
        const a = style.animations;
        var named = false;
        for (0..a.name_count) |k| {
            if (a.names.?[k] != null) named = true;
        }
        if (!named and left == null and ms.of(node) == null) return;
        const motion = try ms.make(m, node);
        motion.stamp = ms.stamp;
        motion.transitions = left;
        // The runs as the names now are, each taken from the old ones by
        // its name.
        var old = motion.runs;
        motion.runs = .{};
        defer {
            for (old.items()) |r| freeName(m, r.name);
            old.deinit(m);
        }
        // One on a scroll or view timeline is given its progress after
        // the layout (`timelines.follow`), and styled again then.
        motion.driven = false;
        if (named) for (0..a.name_count) |k| {
            const name: []const u8 = if (a.names.?[k]) |n| std.mem.span(n) else "";
            var run: ?Run = null;
            for (old.items()) |*r| {
                if (r.start < 0 or !std.mem.eql(u8, r.name, name)) continue;
                run = r.*;
                // Taken: its name is the new run's now.
                r.start = -1;
                r.name = "";
                break;
            }
            // One the element did not have was styled as just begun: at
            // 0 on a scroll or view timeline as well.
            var r = run orelse blk: {
                if (name.len == 0) break :blk Run{ .name = "", .start = time, .progress = 0 };
                const copy = m.alloc(u8, name.len) orelse return error.OutOfMemory;
                @memcpy(copy, name);
                break :blk Run{ .name = copy, .start = time, .progress = 0 };
            };
            r.timed = itemOf(css.Timeline, a.timeline_count, a.timelines, k, .{}).kind == .auto;
            if (!r.timed and name.len > 0) motion.driven = true;
            const play = if (a.play_state_count == 0) css.PlayState.running else a.play_states.?[k % a.play_state_count];
            if (play == .paused and !r.paused) {
                r.start = time - r.start;
                r.paused = true;
            } else if (play == .running and r.paused) {
                r.start = time - r.start;
                r.paused = false;
            }
            motion.runs.append(m, r) catch {
                freeName(m, r.name);
                return error.OutOfMemory;
            };
        };
        motion.live = running(motion, style, time);
    }

    /// An element of an inline `<svg>` styled at `time` (since 1.64),
    /// as Chrome 159 runs its transitions: where `changed` - a state
    /// changed, the cascade holding its styles before -, its
    /// transitions started from the style it was last styled with to
    /// `style`, where that transitions; its animations kept up
    /// (`styled`); its style kept for the next. Whether a transition
    /// started.
    pub fn styledInSvg(ms: *Motions, m: Memory, styler: seam.Styler, cascade: *css.Cascade, node: *const Node, element: *css.Element, style: *const css.Style, time: f64, changed: bool) Error!bool {
        var started = false;
        if (changed) if (styler.vtable.startTransitions) |start| if (ms.of(node)) |motion| if (motion.style) |was| {
            if (was != style and (motion.transitions != null or transitions(style))) {
                started = start(styler.context, cascade, element, was, style);
            }
        };
        try ms.styled(m, node, style, time, element.transitions);
        if (ms.of(node) == null and !transitions(style)) return started;
        const motion = try ms.make(m, node);
        motion.stamp = ms.stamp;
        motion.style = style;
        return started;
    }
};

fn freeName(m: Memory, name: []const u8) void {
    if (name.len > 0) m.free(u8, @constCast(name));
}

fn itemOf(comptime T: type, count: u32, items: ?[*]const T, k: usize, initial: T) T {
    if (count == 0) return initial;
    return items.?[k % count];
}

/// Whether one of the element's animations or transitions runs at
/// `time` - is waiting for its delay or before its end -: one on the
/// document's timeline and not paused; a transition until the cascade
/// ends it.
pub fn running(motion: *const Motion, style: *const css.Style, time: f64) bool {
    if (motion.transitions != null) return true;
    const a = style.animations;
    for (motion.runs.items(), 0..) |r, k| {
        if (r.paused or r.name.len == 0) continue;
        const timeline = itemOf(css.Timeline, a.timeline_count, a.timelines, k, .{});
        if (timeline.kind != .auto) continue;
        const duration: f64 = @max(0, itemOf(f32, a.duration_count, a.durations, k, -1));
        const delay: f64 = itemOf(f32, a.delay_count, a.delays, k, 0);
        const iterations: f64 = @max(0, itemOf(f32, a.iteration_count, a.iterations, k, 1));
        if (std.math.isInf(iterations) and duration > 0) return true;
        if (time - r.start < delay + duration * iterations) return true;
    }
    return false;
}

/// Whether a style transitions a property: one listed with a duration
/// or a delay.
pub fn transitions(style: *const css.Style) bool {
    const a = style.animations;
    if (a.transition_none) return false;
    const n = @max(a.transition_duration_count, a.transition_delay_count, a.transition_property_count, 1);
    for (0..n) |k| {
        const duration: f64 = @max(0, itemOf(f32, a.transition_duration_count, a.transition_durations, k, 0));
        const delay: f64 = itemOf(f32, a.transition_delay_count, a.transition_delays, k, 0);
        if (duration + delay > 0) return true;
    }
    return false;
}
