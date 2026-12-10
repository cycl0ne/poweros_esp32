// SPDX-License-Identifier: MIT
//! An element's transitions (css.library 1.17, E52): CSS Transitions 1
//! §3 and CSS Transitions 2 §3. `css.Element.transitions` points to a
//! `Set`; `start` keeps it up as the element's style changes, the
//! cascade shows each transition while it styles the element.
//!
//! A transition holds its two values as copies (interpolate.zig), so
//! that it outlives the styles they came from - a cascade reset gives
//! those back. It is shown, between them at the element's time, while
//! the value the element's style has without it is still its end: once
//! that changes, `start` starts another from where it was.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const properties = @import("properties.zig");
const animations = @import("animations.zig");
const interpolate = @import("interpolate.zig");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const Error = computed.Error;

/// A property's value as a transition keeps it: its slot's groups,
/// copied.
pub const Held = struct {
    main: []align(8) u8 = &.{},
    also: ?[]align(8) u8 = null,

    pub fn value(h: *const Held) interpolate.Value {
        return .{ .main = h.main.ptr, .also = if (h.also) |a| a.ptr else null };
    }

    /// `from` copied, its lists and names the keeper's; null where the
    /// value holds what cannot be copied.
    fn of(k: *interpolate.Keeper, property: properties.Id, from: interpolate.Value) Error!?Held {
        const sizes = interpolate.sizesOf(property);
        var h = Held{};
        h.main = std.mem.sliceAsBytes(try k.alloc(u64, (sizes[0] + 7) / 8))[0..sizes[0]];
        if (sizes[1] > 0) h.also = std.mem.sliceAsBytes(try k.alloc(u64, (sizes[1] + 7) / 8))[0..sizes[1]];
        if (!try interpolate.copy(k, property, from, h.main, h.also)) return null;
        return h;
    }
};

pub const Transition = struct {
    property: properties.Id,
    /// When it begins - the time it was started plus its delay - and how
    /// long it runs, in seconds on the element's timeline.
    begin: f64,
    duration: f64,
    easing: css.Easing,
    from: Held,
    to: Held,
    /// The value a transition that reverses it ends at, and by how much
    /// its time was shortened (CSS Transitions 1 §3, "reversing-adjusted
    /// start value" and "reversing shortening factor").
    reversing_start: Held,
    shortening: f64 = 1,
    /// Shown when the element was styled last: its end is the value the
    /// element's style has without it.
    applied: bool = false,
    keeper: interpolate.Keeper,
};

pub const Set = struct {
    list: List(*Transition) = .{},
};

pub fn setOf(transitions: ?*css.Transitions) ?*Set {
    return @ptrCast(@alignCast(transitions));
}

/// Its output progress at `time`: 0 before it begins (a transition
/// fills backwards), null once it is done.
pub fn progressOf(t: *const Transition, time: f64) ?f64 {
    if (time >= t.begin + t.duration) return null;
    if (time < t.begin) return animations.ease(t.easing, 0);
    return animations.ease(t.easing, (time - t.begin) / t.duration);
}

fn removeAt(list: *List(*Transition), i: usize) void {
    const all = list.items();
    std.mem.copyForwards(*Transition, all[i .. all.len - 1], all[i + 1 ..]);
    list.len -= 1;
}

fn release(m: Memory, t: *Transition) void {
    t.keeper.deinit();
    m.destroy(Transition, t);
}

/// The set and every transition in it given back.
pub fn free(m: Memory, transitions: ?*css.Transitions) void {
    const set = setOf(transitions) orelse return;
    for (set.list.items()) |t| release(m, t);
    set.list.deinit(m);
    m.destroy(Set, set);
}

/// Each longhand a name of `transition-property` names, as `listed`
/// keeps them: `all` every one that is transitioned
/// (`interpolate.transitioned`), a shorthand its
/// longhands, a logical property the physical one it is in the
/// element's writing mode.
fn mark(listed: []u16, name: ?[*:0]const u8, k: u16, style: *const css.Style, physical: *const fn (properties.Id, css.WritingMode, css.Direction) properties.Id) void {
    const text = std.mem.span(name orelse {
        for (listed, 0..) |*l, i| if (interpolate.transitioned(@intCast(i))) {
            l.* = k;
        };
        return;
    });
    const found = properties.lookup(text) orelse return;
    markId(listed, found, k, style, physical);
}

fn markId(listed: []u16, found: properties.Id, k: u16, style: *const css.Style, physical: *const fn (properties.Id, css.WritingMode, css.Direction) properties.Id) void {
    const p = properties.get(found);
    if (p.alias_of) |target| {
        if (properties.lookup(target)) |t| markId(listed, t, k, style, physical);
        return;
    }
    if (p.isShorthand()) {
        for (p.longhands) |longhand| if (properties.lookup(longhand)) |l| markId(listed, l, k, style, physical);
        return;
    }
    const at = if (p.logical != null) physical(found, style.text.writing_mode, style.text.direction) else found;
    if (interpolate.transitioned(at)) listed[at] = k;
}

const unlisted = std.math.maxInt(u16);

fn itemOf(comptime T: type, count: u32, items: ?[*]const T, k: usize, initial: T) T {
    if (count == 0) return initial;
    return items.?[k % count];
}

/// The element's transitions kept up as its style changes from `before`
/// to `after` at `element.time` (CSS Transitions 1 §3): those done
/// ended, those of properties `after` does not transition cancelled, one
/// started for each property it transitions whose value changed - but
/// those `animated` (a CSS animation's change starts none). True while
/// one runs.
pub fn start(m: Memory, element: *css.Element, before: *const css.Style, after: *const css.Style, animated: *const std.StaticBitSet(properties.table.len), physical: *const fn (properties.Id, css.WritingMode, css.Direction) properties.Id) Error!bool {
    const time = element.time;
    var set = setOf(element.transitions);
    defer {
        if (set) |s| if (s.list.len == 0) {
            free(m, element.transitions);
            element.transitions = null;
            set = null;
        };
    }
    // Those done.
    if (set) |s| {
        var i: usize = 0;
        while (i < s.list.len) {
            const t = s.list.items()[i];
            if (time >= t.begin + t.duration) {
                release(m, t);
                removeAt(&s.list, i);
            } else i += 1;
        }
    }
    if (before == after) return if (set) |s| s.list.len > 0 else false;
    const a = after.animations;
    var listed: [properties.table.len]u16 = @splat(unlisted);
    if (!a.transition_none) {
        const n = a.transition_property_count;
        if (n == 0) {
            mark(&listed, null, 0, after, physical);
        } else for (0..n) |k| mark(&listed, a.transition_properties.?[k], @intCast(k), after, physical);
    }
    // Those `after` no longer transitions.
    if (set) |s| {
        var i: usize = 0;
        while (i < s.list.len) {
            const t = s.list.items()[i];
            if (listed[t.property] == unlisted) {
                release(m, t);
                removeAt(&s.list, i);
            } else i += 1;
        }
    }
    for (listed, 0..) |k, i| {
        if (k == unlisted) continue;
        const property: properties.Id = @intCast(i);
        if (animated.isSet(property)) continue;
        const was = interpolate.styleValueOf(before, property) orelse continue;
        const now = interpolate.styleValueOf(after, property) orelse continue;
        var running: ?usize = null;
        if (set) |s| for (s.list.items(), 0..) |t, j| if (t.property == property) {
            running = j;
            break;
        };
        // A running one goes on while its end is the value.
        if (running) |j| if (set.?.list.items()[j].applied) continue;
        if (running == null and interpolate.same(property, was, now)) continue;
        const duration: f64 = @max(0, itemOf(f32, a.transition_duration_count, a.transition_durations, k, 0));
        const delay: f64 = itemOf(f32, a.transition_delay_count, a.transition_delays, k, 0);
        const behavior = itemOf(css.TransitionBehavior, a.transition_behavior_count, a.transition_behaviors, k, .normal);
        const easing = itemOf(css.Easing, a.transition_easing_count, a.transition_easings, k, .{});
        const transitions_it = duration + delay > 0 and !interpolate.same(property, was, now) and
            (behavior == .allow_discrete or interpolate.smooth(property, was, now));
        // The one running, cancelled; how much of it ran, for one that
        // goes back to where it began.
        var shortening: f64 = 1;
        var reversing: ?*Transition = null;
        if (running) |j| {
            const old = set.?.list.items()[j];
            if (transitions_it and interpolate.same(property, now, old.reversing_start.value())) {
                const portion = std.math.clamp(progressOf(old, time) orelse 1, 0, 1);
                shortening = std.math.clamp(@abs(portion * old.shortening + 1 - old.shortening), 0, 1);
                reversing = old;
            }
            removeAt(&set.?.list, j);
            if (reversing == null) release(m, old);
        }
        defer if (reversing) |old| release(m, old);
        if (!transitions_it) continue;
        const t = try begin(m, property, was, now, if (reversing) |old| old.to.value() else was, .{
            .begin = time + (if (delay < 0) delay * shortening else delay),
            .duration = duration * shortening,
            .easing = easing,
            .shortening = shortening,
        }) orelse continue;
        if (set == null) {
            const s = m.create(Set) orelse {
                release(m, t);
                return error.OutOfMemory;
            };
            s.* = .{};
            set = s;
            element.transitions = @ptrCast(s);
        }
        if (!set.?.list.append(m, t)) {
            release(m, t);
            return error.OutOfMemory;
        }
    }
    return if (set) |s| s.list.len > 0 else false;
}

const Timing = struct { begin: f64, duration: f64, easing: css.Easing, shortening: f64 };

/// A transition made: its values copied; null where one cannot be.
fn begin(m: Memory, property: properties.Id, from: interpolate.Value, to: interpolate.Value, reversing_start: interpolate.Value, timing: Timing) Error!?*Transition {
    const t = m.create(Transition) orelse return error.OutOfMemory;
    t.* = .{
        .property = property,
        .begin = timing.begin,
        .duration = timing.duration,
        .easing = timing.easing,
        .shortening = timing.shortening,
        .from = .{},
        .to = .{},
        .reversing_start = .{},
        .keeper = .{ .memory = m },
    };
    errdefer release(m, t);
    t.from = (try Held.of(&t.keeper, property, from)) orelse {
        release(m, t);
        return null;
    };
    t.to = (try Held.of(&t.keeper, property, to)) orelse {
        release(m, t);
        return null;
    };
    t.reversing_start = (try Held.of(&t.keeper, property, reversing_start)) orelse {
        release(m, t);
        return null;
    };
    // A `linear()` easing's stops, which are the cascade's.
    if (t.easing.kind == .stops) {
        const stops = try t.keeper.alloc(css.LinearStop, t.easing.stop_count);
        @memcpy(stops, t.easing.stops.?[0..t.easing.stop_count]);
        t.easing.stops = stops.ptr;
    }
    return t;
}
