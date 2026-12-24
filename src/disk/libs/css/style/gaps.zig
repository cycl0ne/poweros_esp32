// SPDX-License-Identifier: MIT
//! The gaps group (css.library 1.42): CSS Gap Decorations 1's rules in
//! the gaps of grid, flex and multi-column containers worked out into
//! `css.Gaps` - each axis's lists of widths, styles and colours, where
//! the rules break, their ends' insets, which stretches of a gap get
//! one, and which axis's are drawn over the other's. The handlers are
//! computed.zig's slots', which read the values as the other groups' do.
//!
//! A list keeps its `repeat(n, ...)`s written out and its `repeat(auto,
//! ...)` as a run of its items (`css.GapList`); an empty list is the
//! property's initial value. The column lists' first values are
//! `css.Columns`' rule too, as a reader older than 1.42 reads it.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const grammar = @import("grammar.zig");
const Match = grammar.Match;
const Builder = computed.Builder;
const Source = computed.Source;
const Error = computed.Error;

/// The most items a list keeps written out: a `repeat()` of more is cut
/// there, as more gaps than that a container hardly has.
pub const most_items = 4096;

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

fn innerOf(m: Match) usize {
    return switch (m.role) {
        .function, .property, .group, .part => m.inner,
        else => 0,
    };
}

/// The kinds of a rule's values.
const Kind = enum { width, style, colour };

fn TypeOf(comptime kind: Kind) type {
    return switch (kind) {
        .width => f32,
        .style => css.BorderStyle,
        .colour => css.Colour,
    };
}

/// One value of a list: the initial one where a shorthand gave none
/// (`grammar.initial_item`).
fn valueOf(comptime kind: Kind, b: *Builder, s: Source, at: usize) Error!TypeOf(kind) {
    const m = s.matches[at];
    const initial = m.node == &grammar.initial_item;
    switch (kind) {
        .width => {
            if (initial) return computed.borderWidth(b, .{ .values = s.values, .store = s.store, .matches = &.{.{ .node = &medium, .role = .leaf, .start = m.start, .end = m.end }} });
            var one = s;
            one.matches = s.matches[at..][0..1];
            return computed.borderWidth(b, one);
        },
        .style => {
            if (initial) return .none;
            return computed.enumOf(css.BorderStyle, m.node.text) orelse .none;
        },
        .colour => {
            if (initial) return .{ .current = true };
            return computed.colourOf(b, s, m);
        },
    }
}

/// `medium`, a shorthand's width where it gives none.
const medium = grammar.Node{ .kind = .keyword, .text = "medium" };

/// A list as `css.GapList` keeps it.
fn listOf(comptime kind: Kind, b: *Builder, s: Source) Error!css.GapList(TypeOf(kind)) {
    const T = TypeOf(kind);
    const memory = b.context.memory;
    const room = memory.alloc(T, most_items) orelse return error.OutOfMemory;
    defer memory.free(T, room);
    var n: usize = 0;
    var auto_at: u32 = 0;
    var auto_count: u32 = 0;
    var i: usize = 0;
    while (i < s.matches.len) {
        const m = s.matches[i];
        switch (m.role) {
            .leaf => {
                if (n < room.len) {
                    room[n] = try valueOf(kind, b, s, i);
                    n += 1;
                }
                i += 1;
            },
            .function => {
                // `repeat()`: its count or `auto`, then its values.
                const end = i + 1 + m.inner;
                var j = i + 1;
                var times: usize = 1;
                var auto = false;
                if (j < end and s.matches[j].role == .leaf) {
                    const count = s.matches[j];
                    if (count.node.kind == .keyword and eql(count.node.text, "auto")) {
                        auto = true;
                    } else {
                        times = @intCast(@max(1, try computed.integerOf(b, s, count)));
                    }
                    j += 1;
                }
                const from = n;
                var k = j;
                while (k < end) : (k += 1 + innerOf(s.matches[k])) {
                    if (s.matches[k].role != .leaf or n >= room.len) continue;
                    room[n] = try valueOf(kind, b, s, k);
                    n += 1;
                }
                const once = n - from;
                if (auto) {
                    auto_at = @intCast(from);
                    auto_count = @intCast(once);
                } else {
                    var t: usize = 1;
                    while (t < times and n + once <= room.len) : (t += 1) {
                        @memcpy(room[n..][0..once], room[from..][0..once]);
                        n += once;
                    }
                }
                i = end;
            },
            else => i += 1,
        }
    }
    if (n == 0) return .{};
    return .{ .count = @intCast(n), .items = try computed.keepSlice(b, T, room[0..n]), .auto_at = auto_at, .auto_count = auto_count };
}

/// The first value of a list, the initial one where it is empty.
pub fn first(comptime T: type, list: css.GapList(T), initial: T) T {
    if (list.count == 0) return initial;
    return list.items.?[0];
}

/// `column-rule-width`, `-style`, `-color` and the `row-` ones: a list
/// into the axis's rules; the column's first value into `css.Columns`
/// too.
pub fn listInto(comptime axis: enum { column, row }, comptime kind: Kind) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const list = try listOf(kind, b, s);
            const rules = if (axis == .column) &b.gaps.column else &b.gaps.row;
            switch (kind) {
                .width => rules.widths = list,
                .style => rules.styles = list,
                .colour => rules.colours = list,
            }
            if (axis != .column) return;
            switch (kind) {
                .width => b.columns.rule_width = first(f32, list, 3),
                .style => b.columns.rule_style = first(css.BorderStyle, list, .none),
                .colour => b.columns.rule_color = first(css.Colour, list, .{ .current = true }),
            }
        }
    }.f;
}

/// An inset of a rule's end: `overlap-join`, or a length-percentage.
pub fn insetInto(comptime axis: enum { column, row }, comptime which: enum { cap, junction }, comptime end: usize) computed.Handler {
    return struct {
        fn f(b: *Builder, s: Source) Error!void {
            const m = computed.firstLeaf(s) orelse return;
            var inset = css.RuleInset{};
            if (m.node.kind == .keyword and eql(m.node.text, "overlap-join")) {
                inset.overlap_join = true;
            } else inset.value = try computed.lengthPercentage(b, s, m);
            const rules = if (axis == .column) &b.gaps.column else &b.gaps.row;
            if (which == .cap) rules.cap[end] = inset else rules.junction[end] = inset;
        }
    }.f;
}

/// The colours of both axes' lists with `currentcolor` made the
/// element's colour, kept again where that changes them; where `again`,
/// a colour made from it worked out again (`Builder.settleColour`).
pub fn settle(b: *Builder, again: bool) Error!void {
    for ([_]*css.GapRules{ &b.gaps.column, &b.gaps.row }) |rules| {
        const list = rules.colours.items orelse continue;
        const count = rules.colours.count;
        var changed = false;
        for (list[0..count]) |c| {
            if (c.current and c.argb != b.text.color.argb) changed = true;
            if (again and c.made != 0) changed = true;
        }
        if (!changed) continue;
        const memory = b.context.memory;
        const copy = memory.alloc(css.Colour, count) orelse return error.OutOfMemory;
        defer memory.free(css.Colour, copy);
        @memcpy(copy, list[0..count]);
        for (copy) |*c| try b.settleColour(c, again);
        rules.colours.items = try computed.keepSlice(b, css.Colour, copy);
    }
}
