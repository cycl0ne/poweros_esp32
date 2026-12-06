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
