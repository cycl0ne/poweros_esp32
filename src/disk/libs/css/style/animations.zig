// SPDX-License-Identifier: MIT
//! The animations group (css.library 1.17, E52): CSS Animations 1 and
//! 2's `animation-*`, CSS Transitions 1 and 2's `transition-*`, and CSS
//! Scroll-driven Animations 1's timelines - what an element animates,
//! how its values change when they change, and the timelines it names -
//! worked out into `css.Animations`, with CSS Easing 2's easing
//! functions. The handlers are computed.zig's slots', which read the
//! values as the other groups' do. Each list keeps its items as written
//! (its count 0 where it is the initial value alone).

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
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

/// The most items a list keeps, as the background's layers.
const most = computed.most_layers;

/// The items of a list into `count` and `list` of the group.
fn put(b: *Builder, comptime T: type, comptime count_name: []const u8, comptime list_name: []const u8, items: []const T) Error!void {
    @field(b.animations, count_name) = @intCast(items.len);
    @field(b.animations, list_name) = if (items.len == 0) null else try computed.keepSlice(b, T, items);
}

/// The first leaf of an item; null for an item a shorthand gave none.
fn leafOf(item: []const Match) ?Match {
    for (item) |m| if (m.role == .leaf) {
        if (m.node == &grammar.initial_item) return null;
        return m;
    };
    return null;
}

/// A name a style keeps: a `<custom-ident>`'s or a string's text.
fn nameOf(b: *Builder, s: Source, m: Match) Error![*:0]const u8 {
    return computed.keep(b, s.values.string(computed.token(s, m).value));
}

/// A list of names: `none` null, each other the name.
fn namesInto(comptime count_name: []const u8, comptime list_name: []const u8) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var list: [most]?[*:0]const u8 = undefined;
            var n: usize = 0;
            var items = computed.Items{ .matches = s.matches };
            while (items.next()) |item| {
                if (n == list.len) break;
                const m = leafOf(item);
                list[n] = if (m == null or m.?.node.kind == .keyword) null else try nameOf(b, s, m.?);
                n += 1;
            }
            try put(b, ?[*:0]const u8, count_name, list_name, list[0..n]);
        }
    }.f;
}

/// `animation-name`.
pub const names = namesInto("name_count", "names");
/// `scroll-timeline-name` and `view-timeline-name`.
pub const scrollTimelineNames = namesInto("scroll_timeline_name_count", "scroll_timeline_names");
pub const viewTimelineNames = namesInto("view_timeline_name_count", "view_timeline_names");

/// A list of times, in seconds; `auto` -1, `infinite` infinity (for
/// `animation-iteration-count`, whose numbers are counts).
fn numbersInto(comptime count_name: []const u8, comptime list_name: []const u8, comptime initial: f32) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var list: [most]f32 = undefined;
            var n: usize = 0;
            var items = computed.Items{ .matches = s.matches };
            while (items.next()) |item| {
                if (n == list.len) break;
                list[n] = if (leafOf(item)) |m| switch (m.node.kind) {
                    .keyword => if (eql(m.node.text, "infinite")) std.math.inf(f32) else -1,
                    else => @floatCast(if (m.node.basic == .time) try computed.secondsOf(b, s, m) else try computed.numberOf(b, s, m)),
                } else initial;
                n += 1;
            }
            try put(b, f32, count_name, list_name, list[0..n]);
        }
    }.f;
}

pub const durations = numbersInto("duration_count", "durations", -1);
pub const iterations = numbersInto("iteration_count", "iterations", 1);
pub const delays = numbersInto("delay_count", "delays", 0);
pub const transitionDurations = numbersInto("transition_duration_count", "transition_durations", 0);
pub const transitionDelays = numbersInto("transition_delay_count", "transition_delays", 0);

/// A list of keywords.
pub fn keywordsInto(comptime T: type, comptime count_name: []const u8, comptime list_name: []const u8) computed.Handler {
    return computed.keywordListIn(.animations, T, count_name, list_name, @enumFromInt(0));
}

/// A list of easing functions.
fn easingsInto(comptime count_name: []const u8, comptime list_name: []const u8) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var list: [most]css.Easing = undefined;
            var n: usize = 0;
            var items = computed.Items{ .matches = s.matches };
            while (items.next()) |item| {
                if (n == list.len) break;
                list[n] = try easingOf(b, s, item);
                n += 1;
            }
            try put(b, css.Easing, count_name, list_name, list[0..n]);
        }
    }.f;
}

pub const easings = easingsInto("easing_count", "easings");
pub const transitionEasings = easingsInto("transition_easing_count", "transition_easings");

/// An easing function's item: a keyword, or a function and its
/// arguments.
pub fn easingOf(b: *Builder, s: Source, item: []const Match) Error!css.Easing {
    if (item.len == 0) return .{};
    const first = item[0];
    if (first.role == .leaf) {
        if (first.node == &grammar.initial_item) return .{};
        const word = first.node.text;
        if (eql(word, "step-start")) return .{ .kind = .steps, .position = .start };
        if (eql(word, "step-end")) return .{ .kind = .steps, .position = .end };
        return .{ .kind = computed.enumOf(css.EasingKind, word) orelse .ease };
    }
    if (first.role != .function) return .{};
    const args = item[1..][0..first.inner];
    const name = first.node.text;
    if (eql(name, "cubic-bezier")) {
        var e = css.Easing{ .kind = .cubic_bezier };
        var k: usize = 0;
        for (args) |m| {
            if (m.role != .leaf or m.node.kind != .basic) continue;
            const v: f32 = @floatCast(try computed.numberOf(b, s, m));
            switch (k) {
                0 => e.x1 = v,
                1 => e.y1 = v,
                2 => e.x2 = v,
                3 => e.y2 = v,
                else => {},
            }
            k += 1;
        }
        return e;
    }
    if (eql(name, "steps")) {
        var e = css.Easing{ .kind = .steps };
        var count: i32 = 1;
        for (args) |m| {
            if (m.role != .leaf) continue;
            if (m.node.kind == .keyword) {
                e.position = computed.enumOf(css.StepPosition, m.node.text) orelse .end;
            } else count = try computed.integerOf(b, s, m);
        }
        // A count worked out below the least is the least (CSS Easing 2
        // §2.3).
        const least: i32 = if (e.position == .jump_none) 2 else 1;
        e.steps = @intCast(@max(least, count));
        return e;
    }
    return linearOf(b, s, args);
}

/// `linear()`: its stops, each input given or worked out (CSS Easing 2
/// §2.1.2) - the first 0 and the last 1 where they have none, an input
/// below one before it raised to it, and the stops between two that
/// have one spread evenly.
fn linearOf(b: *Builder, s: Source, args: []const Match) Error!css.Easing {
    var stops: [256]css.LinearStop = undefined;
    var known: [256]bool = undefined;
    var n: usize = 0;
    var entry: usize = 0;
    var i: usize = 0;
    // Each entry: a group of its number and percentages, in any order.
    while (i < args.len) : (i += 1 + innerOf(args[i])) {
        const m = args[i];
        if (m.role == .separator) continue;
        const inner: []const Match = if (m.role == .group) args[i + 1 ..][0..m.inner] else args[i .. i + 1];
        var output: f32 = 0;
        var inputs: [2]f32 = undefined;
        var given: usize = 0;
        for (inner) |leaf| {
            if (leaf.role != .leaf or leaf.node.kind != .basic) continue;
            if (leaf.node.basic == .percentage) {
                if (given < 2) {
                    inputs[given] = @floatCast(try percentOf(b, s, leaf) / 100);
                    given += 1;
                }
            } else output = @floatCast(try computed.numberOf(b, s, leaf));
        }
        entry += 1;
        if (given == 0) {
            if (n == stops.len) break;
            stops[n] = .{ .output = output };
            known[n] = false;
            n += 1;
        } else for (inputs[0..given]) |input| {
            if (n == stops.len) break;
            stops[n] = .{ .output = output, .input = input };
            known[n] = true;
            n += 1;
        }
    }
    if (n == 0) return .{ .kind = .linear };
    if (!known[0]) {
        stops[0].input = 0;
        known[0] = true;
    }
    if (!known[n - 1]) {
        stops[n - 1].input = @max(1, largest(stops[0 .. n - 1], known[0 .. n - 1]));
        known[n - 1] = true;
    }
    var highest: f32 = -std.math.inf(f32);
    for (stops[0..n], known[0..n]) |*stop, k| if (k) {
        if (stop.input < highest) stop.input = highest;
        highest = stop.input;
    };
    var from: usize = 0;
    while (from < n) {
        var to = from + 1;
        while (to < n and !known[to]) to += 1;
        if (to >= n) break;
        const gap: f32 = @floatFromInt(to - from);
        for (from + 1..to) |k| {
            const t: f32 = @as(f32, @floatFromInt(k - from)) / gap;
            stops[k].input = stops[from].input + (stops[to].input - stops[from].input) * t;
        }
        from = to;
    }
    return .{ .kind = .stops, .stop_count = @intCast(n), .stops = try computed.keepSlice(b, css.LinearStop, stops[0..n]) };
}

fn largest(stops: []const css.LinearStop, known: []const bool) f32 {
    var most_input: f32 = -std.math.inf(f32);
    for (stops, known) |stop, k| if (k) {
        most_input = @max(most_input, stop.input);
    };
    return most_input;
}

fn percentOf(b: *Builder, s: Source, m: Match) Error!f64 {
    if (m.is_calc) return computed.percentOf(b, s, m);
    return computed.token(s, m).number;
}

fn innerOf(m: Match) usize {
    return switch (m.role) {
        .function, .property, .group, .part => m.inner,
        else => 0,
    };
}

/// `animation-timeline`.
pub fn timelines(b: *Builder, s: Source) Error!void {
    var list: [most]css.Timeline = undefined;
    var n: usize = 0;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        list[n] = try timelineOf(b, s, item);
        n += 1;
    }
    try put(b, css.Timeline, "timeline_count", "timelines", list[0..n]);
}

fn timelineOf(b: *Builder, s: Source, item: []const Match) Error!css.Timeline {
    if (item.len == 0) return .{};
    const first = item[0];
    if (first.role == .leaf) {
        if (first.node == &grammar.initial_item) return .{};
        if (first.node.kind == .keyword) return .{ .kind = if (eql(first.node.text, "none")) .none else .auto };
        return .{ .kind = .named, .name = try nameOf(b, s, first) };
    }
    if (first.role != .function) return .{};
    const view = eql(first.node.text, "view");
    var t = css.Timeline{ .kind = if (view) .view else .scroll };
    var insets: [2]css.Inset = undefined;
    var inset_count: usize = 0;
    for (item[1..][0..first.inner]) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (computed.enumOf(css.TimelineAxis, m.node.text)) |axis| {
                t.axis = axis;
            } else if (computed.enumOf(css.Scroller, m.node.text)) |scroller| {
                t.scroller = scroller;
            } else if (eql(m.node.text, "auto") and inset_count < 2) {
                insets[inset_count] = .{};
                inset_count += 1;
            }
        } else if (inset_count < 2) {
            insets[inset_count] = .{ .auto = false, .length = try computed.lengthPercentage(b, s, m) };
            inset_count += 1;
        }
    }
    if (inset_count > 0) t.inset = .{ .start = insets[0], .end = insets[inset_count - 1] };
    return t;
}

/// `animation-range-start` and `-end`.
fn rangesInto(comptime count_name: []const u8, comptime list_name: []const u8) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            var list: [most]css.RangeEdge = undefined;
            var n: usize = 0;
            var items = computed.Items{ .matches = s.matches };
            while (items.next()) |item| {
                if (n == list.len) break;
                var edge = css.RangeEdge{};
                for (item) |m| {
                    if (m.role != .leaf or m.node == &grammar.initial_item) continue;
                    if (m.node.kind == .keyword) {
                        edge.name = computed.enumOf(css.RangeName, m.node.text) orelse .normal;
                    } else {
                        edge.given = true;
                        edge.offset = try computed.lengthPercentage(b, s, m);
                    }
                }
                list[n] = edge;
                n += 1;
            }
            try put(b, css.RangeEdge, count_name, list_name, list[0..n]);
        }
    }.f;
}

pub const rangeStarts = rangesInto("range_start_count", "range_starts");
pub const rangeEnds = rangesInto("range_end_count", "range_ends");

/// `transition-property`: `none`, or names - `all` null.
pub fn transitionProperties(b: *Builder, s: Source) Error!void {
    var list: [most]?[*:0]const u8 = undefined;
    var n: usize = 0;
    b.animations.transition_none = false;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        const m = leafOf(item) orelse {
            list[n] = null;
            n += 1;
            continue;
        };
        if (isWord(m, "none")) {
            b.animations.transition_none = true;
            break;
        }
        list[n] = if (m.node.kind == .keyword) null else try nameOf(b, s, m);
        n += 1;
    }
    if (b.animations.transition_none) n = 0;
    try put(b, ?[*:0]const u8, "transition_property_count", "transition_properties", list[0..n]);
}

/// `view-timeline-inset`: each item one inset or two.
pub fn viewInsets(b: *Builder, s: Source) Error!void {
    var list: [most]css.ViewInset = undefined;
    var n: usize = 0;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        var insets: [2]css.Inset = .{ .{}, .{} };
        var k: usize = 0;
        for (item) |m| {
            if (m.role != .leaf or m.node == &grammar.initial_item or k == 2) continue;
            insets[k] = if (m.node.kind == .keyword) .{} else .{ .auto = false, .length = try computed.lengthPercentage(b, s, m) };
            k += 1;
        }
        list[n] = .{ .start = insets[0], .end = if (k > 1) insets[1] else insets[0] };
        n += 1;
    }
    try put(b, css.ViewInset, "view_timeline_inset_count", "view_timeline_insets", list[0..n]);
}

/// `timeline-scope`: `none`, `all`, or names.
pub fn timelineScope(b: *Builder, s: Source) Error!void {
    var list: [most][*:0]const u8 = undefined;
    var n: usize = 0;
    b.animations.timeline_scope_all = false;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node == &grammar.initial_item) continue;
        if (m.node.kind == .keyword) {
            b.animations.timeline_scope_all = eql(m.node.text, "all");
            continue;
        }
        if (n == list.len) break;
        list[n] = try nameOf(b, s, m);
        n += 1;
    }
    b.animations.timeline_scope_count = @intCast(n);
    b.animations.timeline_scope = if (n == 0) null else try computed.keepSlice(b, [*:0]const u8, list[0..n]);
}

// --- running them (1.17) -------------------------------------------------------------

/// An animation's timing: the items of its lists at its place, as CSS
/// Animations 1 §4 takes a list with fewer items again from its first.
pub const Timing = struct {
    duration: f64 = 0,
    delay: f64 = 0,
    iterations: f64 = 1,
    direction: css.AnimationDirection = .normal,
    fill: css.FillMode = .none,
    easing: css.Easing = .{},
    composition: css.Composition = .replace,
    /// On a scroll or view timeline: the time is a progress through the
    /// animation's range, which its iterations share, and the delays
    /// none.
    progress: bool = false,
};

fn itemOf(comptime T: type, count: u32, items: ?[*]const T, k: usize, initial: T) T {
    if (count == 0) return initial;
    return items.?[k % count];
}

pub fn timingOf(a: *const css.Animations, k: usize) Timing {
    const timeline = itemOf(css.Timeline, a.timeline_count, a.timelines, k, .{});
    const progress = timeline.kind == .scroll or timeline.kind == .view or timeline.kind == .named;
    var duration: f64 = itemOf(f32, a.duration_count, a.durations, k, -1);
    if (duration < 0) duration = if (progress) 1 else 0;
    return .{
        .duration = duration,
        .delay = if (progress) 0 else itemOf(f32, a.delay_count, a.delays, k, 0),
        .iterations = itemOf(f32, a.iteration_count, a.iterations, k, 1),
        .direction = itemOf(css.AnimationDirection, a.direction_count, a.directions, k, .normal),
        .fill = itemOf(css.FillMode, a.fill_mode_count, a.fill_modes, k, .none),
        .easing = itemOf(css.Easing, a.easing_count, a.easings, k, .{}),
        .composition = itemOf(css.Composition, a.composition_count, a.compositions, k, .replace),
        .progress = progress,
    };
}

/// Where an animation is at `time` (Web Animations 1 §4.8): its
/// iteration's progress from 0 to 1, its direction applied; null where
/// it has no effect - before its delay or after its end without a fill
/// that keeps it.
pub fn progressOf(t: Timing, time: f64) ?f64 {
    const count = @max(0, t.iterations);
    if (t.progress) return progressAlong(t, count, time);
    const local = time;
    const active = if (t.duration == 0 or count == 0) 0 else t.duration * count;
    const Phase = enum { before, active, after };
    const phase: Phase = if (local < t.delay) .before else if (active > 0 and local < t.delay + active) .active else .after;
    var overall: f64 = undefined;
    switch (phase) {
        .before => {
            if (t.fill != .backwards and t.fill != .both) return null;
            overall = 0;
        },
        .after => {
            if (t.fill != .forwards and t.fill != .both) return null;
            if (std.math.isInf(count)) return null;
            overall = count;
        },
        .active => overall = (local - t.delay) / t.duration,
    }
    return directed(t, overall, count, phase == .after);
}

/// Where an animation on a scroll or view timeline is at `p`, its
/// progress through its range (Web Animations 2's progress-based
/// timelines, since 1.18): its iterations share the range alike - a
/// duration in seconds as well as `auto`, as Web Animations 2 makes
/// times proportions of it -, and it is active at both ends of it, as
/// Blink keeps one at such a timeline's boundary. A duration of 0 or
/// iterations without end make it end where it begins.
fn progressAlong(t: Timing, count: f64, p: f64) ?f64 {
    const empty = t.duration == 0 or count == 0 or std.math.isInf(count);
    if (empty or p > 1) {
        if (t.fill != .forwards and t.fill != .both) return null;
        if (std.math.isInf(count)) return null;
        return directed(t, count, count, true);
    }
    if (p < 0) {
        if (t.fill != .backwards and t.fill != .both) return null;
        return directed(t, 0, count, false);
    }
    return directed(t, p * count, count, p == 1);
}

/// The progress through the iteration `overall` falls in, its direction
/// applied; `at_end` where the animation is at its end, an iteration's
/// end the end of the last.
fn directed(t: Timing, overall: f64, count: f64, at_end: bool) f64 {
    var iteration = @floor(overall);
    var simple = overall - iteration;
    if (at_end and simple == 0 and count > 0) {
        simple = 1;
        iteration -= 1;
    }
    const odd = @mod(iteration, 2) == 1;
    return switch (t.direction) {
        .normal => simple,
        .reverse => 1 - simple,
        .alternate => if (odd) 1 - simple else simple,
        .alternate_reverse => if (odd) simple else 1 - simple,
    };
}

/// An easing function's output at `x` (CSS Easing 2 §2).
pub fn ease(e: css.Easing, x: f64) f64 {
    return switch (e.kind) {
        .linear => x,
        .ease => bezier(0.25, 0.1, 0.25, 1, x),
        .ease_in => bezier(0.42, 0, 1, 1, x),
        .ease_out => bezier(0, 0, 0.58, 1, x),
        .ease_in_out => bezier(0.42, 0, 0.58, 1, x),
        .cubic_bezier => bezier(e.x1, e.y1, e.x2, e.y2, x),
        .steps => steps(e, x),
        .stops => linear(e.stops.?[0..e.stop_count], x),
    };
}

/// A cubic Bézier curve from (0, 0) to (1, 1) at `x`: its parameter
/// found by Newton's method, by halving where that does not settle;
/// outside 0 to 1 the line its end goes on in (§2.2).
fn bezier(x1: f64, y1: f64, x2: f64, y2: f64, x: f64) f64 {
    if (x <= 0) {
        if (x1 > 0) return y1 / x1 * x;
        if (y1 == 0 and x2 > 0) return y2 / x2 * x;
        return 0;
    }
    if (x >= 1) {
        if (x2 < 1) return 1 + (y2 - 1) / (x2 - 1) * (x - 1);
        if (y2 == 1 and x1 < 1) return 1 + (y1 - 1) / (x1 - 1) * (x - 1);
        return 1;
    }
    const cx = 3 * x1;
    const bx = 3 * (x2 - x1) - cx;
    const ax = 1 - cx - bx;
    const cy = 3 * y1;
    const by = 3 * (y2 - y1) - cy;
    const ay = 1 - cy - by;
    const curveX = struct {
        fn at(a: f64, b: f64, c: f64, t: f64) f64 {
            return ((a * t + b) * t + c) * t;
        }
    }.at;
    var t = x;
    var i: usize = 0;
    while (i < 8) : (i += 1) {
        const err = curveX(ax, bx, cx, t) - x;
        if (@abs(err) < 1e-7) return curveX(ay, by, cy, t);
        const slope = (3 * ax * t + 2 * bx) * t + cx;
        if (@abs(slope) < 1e-6) break;
        t -= err / slope;
    }
    var low: f64 = 0;
    var high: f64 = 1;
    t = x;
    i = 0;
    while (i < 40) : (i += 1) {
        const v = curveX(ax, bx, cx, t);
        if (@abs(v - x) < 1e-7) break;
        if (v < x) low = t else high = t;
        t = (low + high) / 2;
    }
    return curveX(ay, by, cy, t);
}

/// `steps()` at `x` (§2.3).
fn steps(e: css.Easing, x: f64) f64 {
    const n: f64 = @floatFromInt(e.steps);
    var step = @floor(x * n);
    switch (e.position) {
        .start, .jump_start, .jump_both => step += 1,
        else => {},
    }
    if (x >= 0 and step < 0) step = 0;
    const jumps: f64 = switch (e.position) {
        .jump_both => n + 1,
        .jump_none => n - 1,
        else => n,
    };
    if (x <= 1 and step > jumps) step = jumps;
    return step / jumps;
}

/// `linear()` at `x` (§2.1.3): between the stops it falls between, the
/// last of those at its input; before the first and after the last, on
/// the line the two there make.
fn linear(stops: []const css.LinearStop, x: f64) f64 {
    if (stops.len == 1) return stops[0].output;
    var i: usize = 0;
    // The last pair whose first stop is at x or before.
    while (i + 2 < stops.len and stops[i + 1].input <= x) i += 1;
    const a = stops[i];
    const b = stops[i + 1];
    if (b.input == a.input) return if (x < a.input) a.output else b.output;
    return a.output + (b.output - a.output) * (x - a.input) / (b.input - a.input);
}

test "easing functions and an animation's progress (1.17)" {
    const testing = std.testing;
    try testing.expectApproxEqAbs(@as(f64, 0.5), ease(.{ .kind = .linear }, 0.5), 1e-9);
    // ease-in-out is symmetric.
    try testing.expectApproxEqAbs(@as(f64, 0.5), ease(.{ .kind = .ease_in_out }, 0.5), 1e-6);
    try testing.expectApproxEqAbs(@as(f64, 0.8024033877399112), ease(.{ .kind = .ease }, 0.5), 1e-5);
    try testing.expectEqual(@as(f64, 0.25), ease(.{ .kind = .steps, .steps = 4 }, 0.3));
    try testing.expectEqual(@as(f64, 0.5), ease(.{ .kind = .steps, .steps = 4, .position = .start }, 0.3));
    try testing.expectEqual(@as(f64, 1.0 / 3.0), ease(.{ .kind = .steps, .steps = 4, .position = .jump_none }, 0.3));
    const stops = [_]css.LinearStop{ .{ .output = 0, .input = 0 }, .{ .output = 1, .input = 0.5 }, .{ .output = 0, .input = 1 } };
    try testing.expectEqual(@as(f64, 0.5), ease(.{ .kind = .stops, .stop_count = 3, .stops = &stops }, 0.75));
    const t = Timing{ .duration = 2, .delay = 1, .iterations = 2, .direction = .alternate };
    try testing.expectEqual(@as(?f64, null), progressOf(t, 0.5));
    try testing.expectEqual(@as(?f64, 0.25), progressOf(t, 1.5));
    try testing.expectEqual(@as(?f64, 0.75), progressOf(t, 3.5));
    try testing.expectEqual(@as(?f64, null), progressOf(t, 6));
    const kept = Timing{ .duration = 2, .iterations = 1.5, .fill = .both };
    try testing.expectEqual(@as(?f64, 0.5), progressOf(kept, 10));
    try testing.expectEqual(@as(?f64, 0), progressOf(.{ .duration = 1, .delay = 1, .fill = .backwards }, 0));
}

test "an animation on a scroll or view timeline: its iterations share its range, active at both ends (1.18)" {
    const testing = std.testing;
    // Two iterations, alternating, of a duration given in seconds: each
    // half the range.
    const t = Timing{ .duration = 3, .iterations = 2, .direction = .alternate, .progress = true };
    try testing.expectEqual(@as(?f64, 0), progressOf(t, 0));
    try testing.expectEqual(@as(?f64, 0.5), progressOf(t, 0.25));
    try testing.expectEqual(@as(?f64, 0.5), progressOf(t, 0.75));
    // At the end of the range the end of the last iteration: alternated,
    // its start.
    try testing.expectEqual(@as(?f64, 0), progressOf(t, 1));
    try testing.expectEqual(@as(?f64, 1), progressOf(.{ .duration = 1, .progress = true }, 1));
    // Outside it only as its fill keeps it.
    try testing.expectEqual(@as(?f64, null), progressOf(t, -0.1));
    try testing.expectEqual(@as(?f64, null), progressOf(t, 1.1));
    const both = Timing{ .duration = 1, .fill = .both, .progress = true };
    try testing.expectEqual(@as(?f64, 0), progressOf(both, -0.5));
    try testing.expectEqual(@as(?f64, 1), progressOf(both, 1.5));
    // Iterations without end: none.
    try testing.expectEqual(@as(?f64, null), progressOf(.{ .duration = 1, .iterations = std.math.inf(f64), .progress = true }, 0.5));
}
