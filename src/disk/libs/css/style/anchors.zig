// SPDX-License-Identifier: MIT
//! CSS Anchor Positioning 1's keywords (1.42): `position-area`'s, as
//! Chrome 159 reads, writes back and computes them, and the options of
//! `position-try-fallbacks`.
//!
//! A `position-area` is one keyword or two, of axes that go together: a
//! horizontal one (`left`, `x-start`, `self-x-end` ...) with a vertical
//! one, a `block-` one with an `inline-` one, a `self-block-` one with a
//! `self-inline-` one, two of `start`, `end` and their `span-` forms, two
//! of their `self-` forms; `center` and `span-all` with any. Chrome 159
//! writes the pair back with the horizontal and the block keyword first,
//! `center` on the other axis, `span-all` beside a keyword of one axis
//! left out; it computes a `block-`/`inline-` pair to `start`/`end`
//! words, and `start` beside `span-all` to the axis it stands for.

const std = @import("std");
const css = @import("sdk").css;
const grammar = @import("grammar.zig");
const calc = @import("calc.zig");
const computed = @import("computed.zig");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const Kw = css.AreaKeyword;
const Builder = computed.Builder;
const Source = computed.Source;
const Error = computed.Error;

pub const Category = enum { both, x, y, block, @"inline", self_block, self_inline, either, self_either };

/// A keyword's axis.
pub fn categoryOf(k: Kw) Category {
    const i = @intFromEnum(k);
    if (i <= @intFromEnum(Kw.span_all)) return .both;
    if (i <= @intFromEnum(Kw.span_self_x_end)) return .x;
    if (i <= @intFromEnum(Kw.span_self_y_end)) return .y;
    if (i <= @intFromEnum(Kw.span_block_end)) return .block;
    if (i <= @intFromEnum(Kw.span_inline_end)) return .@"inline";
    if (i <= @intFromEnum(Kw.span_self_block_end)) return .self_block;
    if (i <= @intFromEnum(Kw.span_self_inline_end)) return .self_inline;
    if (i <= @intFromEnum(Kw.span_end)) return .either;
    return .self_either;
}

/// The keyword a word is, in any case; null for another word.
pub fn keywordOf(word: []const u8) ?Kw {
    var lower: [32]u8 = undefined;
    if (word.len > lower.len) return null;
    for (word, 0..) |c, i| lower[i] = if (c == '-') '_' else std.ascii.toLower(c);
    const k = std.meta.stringToEnum(Kw, lower[0..word.len]) orelse return null;
    if (k == .none) return null;
    return k;
}

/// A keyword as CSS writes it.
pub fn nameOf(k: Kw) []const u8 {
    return keyword_names[@intFromEnum(k)];
}

const keyword_names = build: {
    const fields = @typeInfo(Kw).@"enum".fields;
    var list: [fields.len][]const u8 = undefined;
    for (fields, 0..) |f, i| {
        var n: [f.name.len]u8 = undefined;
        for (f.name, 0..) |c, j| n[j] = if (c == '_') '-' else c;
        const copy = n;
        list[i] = &copy;
    }
    break :build list;
};

/// Whether two keywords make a `position-area`.
pub fn pairValid(a: Kw, b: Kw) bool {
    const ca = categoryOf(a);
    const cb = categoryOf(b);
    if (a == b) return ca == .both or ca == .either or ca == .self_either;
    if (ca == .both or cb == .both) return true;
    return switch (ca) {
        .x => cb == .y,
        .y => cb == .x,
        .block => cb == .@"inline",
        .@"inline" => cb == .block,
        .self_block => cb == .self_inline,
        .self_inline => cb == .self_block,
        .either => cb == .either,
        .self_either => cb == .self_either,
        .both => unreachable,
    };
}

/// A `position-area` as Chrome 159 writes its specified value back:
/// `second` none where one is left out.
pub fn specifiedOf(a: Kw, b: Kw) css.PositionArea {
    if (b == .none or a == b) return .{ .first = a };
    const ca = categoryOf(a);
    const cb = categoryOf(b);
    if (ca == .both and cb == .both) return .{ .first = a, .second = b };
    if (ca == .both or cb == .both) {
        const c = if (ca == .both) a else b;
        const t = if (ca == .both) b else a;
        const ct = categoryOf(t);
        if (ct == .either or ct == .self_either) return .{ .first = a, .second = b };
        if (c == .span_all) return .{ .first = t };
        return switch (ct) {
            .x, .block, .self_block => .{ .first = t, .second = c },
            else => .{ .first = c, .second = t },
        };
    }
    return switch (ca) {
        .y, .@"inline", .self_inline => .{ .first = b, .second = a },
        else => .{ .first = a, .second = b },
    };
}

/// A `position-area` as Chrome 159 computes it, from its specified
/// value (`specifiedOf`).
pub fn computedOf(given: css.PositionArea) css.PositionArea {
    const a = given.first;
    const b = given.second;
    if (b == .none) return given;
    const ca = categoryOf(a);
    const cb = categoryOf(b);
    var out = given;
    if ((ca == .block or ca == .self_block) and cb != .both) {
        out = .{ .first = generic(a), .second = generic(b) };
    } else if (ca == .block or ca == .self_block) {
        out.first = generic(a);
    } else if (cb == .@"inline" or cb == .self_inline) {
        out.second = generic(b);
    } else if ((ca == .either or ca == .self_either) and b == .span_all) {
        return .{ .first = specific(a, true) };
    } else if ((cb == .either or cb == .self_either) and a == .span_all) {
        return .{ .first = specific(b, false) };
    }
    if (out.first == out.second) out.second = .none;
    return out;
}

/// A `block-`, `inline-`, `self-block-` or `self-inline-` keyword as its
/// `start`/`end` word.
fn generic(k: Kw) Kw {
    const i = @intFromEnum(k);
    return switch (categoryOf(k)) {
        .block => @enumFromInt(@intFromEnum(Kw.start) + i - @intFromEnum(Kw.block_start)),
        .@"inline" => @enumFromInt(@intFromEnum(Kw.start) + i - @intFromEnum(Kw.inline_start)),
        .self_block => @enumFromInt(@intFromEnum(Kw.self_start) + i - @intFromEnum(Kw.self_block_start)),
        .self_inline => @enumFromInt(@intFromEnum(Kw.self_start) + i - @intFromEnum(Kw.self_inline_start)),
        else => k,
    };
}

/// A `start`/`end` word as the block (or inline) axis's keyword.
pub fn specific(k: Kw, block: bool) Kw {
    const i = @intFromEnum(k);
    return switch (categoryOf(k)) {
        .either => @enumFromInt(@intFromEnum(if (block) Kw.block_start else Kw.inline_start) + i - @intFromEnum(Kw.start)),
        .self_either => @enumFromInt(@intFromEnum(if (block) Kw.self_block_start else Kw.self_inline_start) + i - @intFromEnum(Kw.self_start)),
        else => k,
    };
}

/// Whether each `position-area` in the matches - one, or each of
/// `position-try-fallbacks`' options - is of axes that go together.
pub fn areasValid(matches: []const grammar.Match) bool {
    var run: [2]Kw = undefined;
    var n: usize = 0;
    for (matches) |m| {
        if (m.role == .separator) {
            if (n == 2 and !pairValid(run[0], run[1])) return false;
            n = 0;
            continue;
        }
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const k = keywordOf(m.node.text) orelse continue;
        if (n == 2) return false;
        run[n] = k;
        n += 1;
    }
    return !(n == 2 and !pairValid(run[0], run[1]));
}

/// The keywords of one area in the matches, in the order written.
pub fn areaOf(matches: []const grammar.Match) css.PositionArea {
    var area = css.PositionArea{};
    for (matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const k = keywordOf(m.node.text) orelse continue;
        if (area.first == .none) area.first = k else area.second = k;
    }
    return area;
}

/// Writes an area: its one or two keywords.
pub fn writeArea(out: anytype, area: css.PositionArea) !void {
    if (area.first == .none) return out.writeAll("none");
    try out.writeAll(nameOf(area.first));
    if (area.second != .none) {
        try out.writeByte(' ');
        try out.writeAll(nameOf(area.second));
    }
}

/// A tactic of `position-try-fallbacks` by its word (`css.CSS_TRY_*`);
/// 0 for another word.
pub fn tacticOf(word: []const u8) u8 {
    const words = [_][]const u8{ "flip-block", "flip-inline", "flip-start", "flip-x", "flip-y" };
    for (words, 0..) |w, i| if (std.ascii.eqlIgnoreCase(word, w)) return @as(u8, 1) << @intCast(i);
    return 0;
}

// --- computed values ---------------------------------------------------------------

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// The `<dashed-ident>`s of a value, kept; none for `none` or `all`.
fn namesOf(b: *Builder, s: Source) Error!css.AnchorNames {
    var list: [32][*:0]const u8 = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic or n == list.len) continue;
        const t = computed.token(s, m);
        if (t.kind != .ident) continue;
        list[n] = try computed.keep(b, s.values.string(t.value));
        n += 1;
    }
    if (n == 0) return .{};
    return .{ .count = @intCast(n), .names = try computed.keepSlice(b, [*:0]const u8, list[0..n]) };
}

pub fn anchorName(b: *Builder, s: Source) Error!void {
    b.position.anchor_name = try namesOf(b, s);
}

pub fn anchorScope(b: *Builder, s: Source) Error!void {
    const word = computed.firstKeyword(s);
    b.position.anchor_scope = .{ .all = if (word) |w| eql(w, "all") else false, .names = try namesOf(b, s) };
}

pub fn positionAnchor(b: *Builder, s: Source) Error!void {
    if (computed.firstKeyword(s)) |w| {
        b.position.position_anchor = .{ .kind = if (eql(w, "auto")) .auto else if (eql(w, "none")) .none else .normal };
        return;
    }
    const names = try namesOf(b, s);
    if (names.count == 0) return;
    b.position.position_anchor = .{ .kind = .name, .name = names.names.?[0] };
}

pub fn positionArea(b: *Builder, s: Source) Error!void {
    const area = areaOf(s.matches);
    b.position.position_area = if (area.first == .none) .{} else computedOf(specifiedOf(area.first, area.second));
}

pub fn positionVisibility(b: *Builder, s: Source) Error!void {
    var v = css.PositionVisibility{ .anchors_visible = false };
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        if (eql(m.node.text, "anchor-visible") or eql(m.node.text, "anchors-visible")) v.anchors_visible = true;
        if (eql(m.node.text, "no-overflow")) v.no_overflow = true;
        if (eql(m.node.text, "anchor-valid")) v.anchor_valid = true;
    }
    b.position.position_visibility = v;
}

pub fn tryFallbacks(b: *Builder, s: Source) Error!void {
    if (computed.firstKeyword(s)) |w| if (eql(w, "none")) {
        b.position.try_count = 0;
        return;
    };
    var n: u32 = 1;
    for (s.matches) |m| {
        if (m.role == .separator) n += 1;
    }
    b.position.try_count = n;
}

pub fn containerType(b: *Builder, s: Source) Error!void {
    b.containment.container_type = .normal;
    b.containment.container_anchored = false;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        if (eql(m.node.text, "size")) b.containment.container_type = .size;
        if (eql(m.node.text, "inline-size")) b.containment.container_type = .inline_size;
        if (eql(m.node.text, "anchored")) b.containment.container_anchored = true;
    }
}

/// The writing mode an element's anchor functions are read by
/// (`calc.anchor_x_high` ...).
pub fn modeOf(writing: css.WritingMode, direction: css.Direction) u8 {
    const rtl = direction == .rtl;
    var mode: u8 = 0;
    switch (writing) {
        .horizontal_tb => if (rtl) {
            mode |= calc.anchor_x_high;
        },
        .vertical_rl, .sideways_rl => {
            mode |= calc.anchor_x_high | calc.anchor_vertical;
            if (rtl) mode |= calc.anchor_y_high;
        },
        .vertical_lr => {
            mode |= calc.anchor_vertical;
            if (rtl) mode |= calc.anchor_y_high;
        },
        .sideways_lr => {
            mode |= calc.anchor_vertical;
            if (!rtl) mode |= calc.anchor_y_high;
        },
    }
    return mode;
}

/// Where an element's anchor functions keep their names as it is styled:
/// in its style's strings.
pub const Keeper = struct {
    b: *Builder,
    values: *const @import("syntax.zig").Values,

    pub fn keepName(context: *anyopaque, token_index: u32) calc.Error!usize {
        const k: *Keeper = @ptrCast(@alignCast(context));
        const t = k.values.items()[token_index];
        const kept = try computed.keep(k.b, k.values.string(t.value));
        return @intFromPtr(kept);
    }
};

/// Whether a length holds an anchor function.
fn anchoredLength(lp: css.LengthPercentage) bool {
    if (lp.kind != .expression) return false;
    const e: *const computed.Expression = @ptrCast(@alignCast(lp.expression.?));
    return calc.hasAnchor(&e.tree, e.root);
}

fn anchoredSize(size: css.Size) bool {
    return (size.kind == .length_percentage or size.kind == .fit_content_of) and anchoredLength(size.value);
}

/// The anchor functions of an element's style settled once its values
/// are (`Builder.finish`): on a box positioned absolutely, which of its
/// values hold them (`css.Position.anchored`); on any other - which
/// has no anchor - each function its fallback, a value of one without
/// a fallback `auto`, or the initial value of a size or a margin, as
/// Chrome 159 computes them.
pub fn settle(b: *Builder) Error!void {
    const absolute = b.layout.position == .absolute or b.layout.position == .fixed;
    var bits: u8 = 0;
    const inset = &b.position.inset;
    for (inset, 0..) |*s, i| if (anchoredSize(s.*)) {
        if (absolute) bits |= @as(u8, 1) << @intCast(i) else s.* = try withoutAnchors(b, s.*, .{});
    };
    const box = &b.box;
    const sizes = [_]*css.Size{ &box.width, &box.height, &box.min_width, &box.min_height, &box.max_width, &box.max_height };
    const initial = [_]css.Size{ .{}, .{}, .{}, .{}, .{ .kind = .none }, .{ .kind = .none } };
    for (sizes, initial) |s, init| if (anchoredSize(s.*)) {
        if (absolute) bits |= css.CSS_ANCHORED_SIZE else s.* = try withoutAnchors(b, s.*, init);
    };
    for (&b.edges.margin) |*s| if (anchoredSize(s.*)) {
        if (absolute) bits |= css.CSS_ANCHORED_MARGIN else s.* = try withoutAnchors(b, s.*, .{ .kind = .length_percentage });
    };
    b.position.anchored = bits;
}

/// A size whose anchor functions are their fallbacks: `invalid` where
/// one has none.
fn withoutAnchors(b: *Builder, size: css.Size, invalid: css.Size) Error!css.Size {
    const memory = b.context.memory;
    const e: *const computed.Expression = @ptrCast(@alignCast(size.value.expression.?));
    var scratch: calc.Tree = .{};
    defer scratch.deinit(memory);
    var missing = false;
    const hook = calc.AnchorHook{ .context = &missing, .answer = noAnswer, .invalid = &missing };
    const root = calc.stripAnchors(&e.tree, e.root, &scratch, memory, &hook) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Complex => return invalid,
    };
    if (missing) return invalid;
    var out = size;
    out.value = try computed.keepLength(b, &scratch, root);
    return out;
}

fn noAnswer(_: *const anyopaque, _: calc.Node, _: f64, _: f64) ?f64 {
    return null;
}

/// A calculation kept for the layout worked out with anchors
/// (`CalcValueWith`): NaN where an anchor function without a fallback
/// had no anchor; as `CalcValue` with no query.
pub fn calcValueWith(expression: *const css.Calc, basis: f64, query: ?*const css.AnchorQuery, memory: Memory) f64 {
    const q = query orelse return computed.calcValue(expression, basis, memory);
    const e: *const computed.Expression = @ptrCast(@alignCast(expression));
    var invalid = false;
    const hook = calc.AnchorHook{ .context = q, .answer = answerOf, .invalid = &invalid };
    const result = calc.resolveWith(&e.tree, e.root, memory, basis, .length, null, &hook) catch return 0;
    if (invalid) return std.math.nan(f64);
    return if (std.math.isNan(result)) 0 else result;
}

fn answerOf(context: *const anyopaque, node: calc.Node, percent: f64, basis: f64) ?f64 {
    const q: *const css.AnchorQuery = @ptrCast(@alignCast(context));
    if (node.op == .anchor and q.side > 3) return null;
    const asked = calc.askOf(node, percent, q.axis, q.side) orelse return null;
    const ask: css.AnchorAsk = switch (asked) {
        .at => |p| .{ .kind = .side, .percent = @floatCast(p) },
        .height => |h| .{ .kind = .size, .vertical = h },
    };
    const name: ?[*:0]const u8 = if (node.name != 0) @ptrFromInt(node.name) else null;
    const v = q.function(q.context, name, &ask) orelse return null;
    const at: f64 = v.*;
    if (ask.kind == .side and (q.side == 1 or q.side == 2)) return basis - at;
    return at;
}

// --- areas on the grid -----------------------------------------------------------

/// A `position-area`'s tracks on its 3x3 grid, across (`[0]`) and down
/// (`[1]`): the first and last of the three it spans, 0 the left or top.
pub const Spans = [2][2]u2;

const Rel = enum { start, end, span_start, span_end, center, all };
const Axis = enum { x, y, block, @"inline", either, both };

const Word = struct { axis: Axis, rel: Rel, physical: bool = false };

fn wordOf(k: Kw) Word {
    const i = @intFromEnum(k);
    const rels = [4]Rel{ .start, .end, .span_start, .span_end };
    return switch (k) {
        .none, .center => .{ .axis = .both, .rel = .center },
        .span_all => .{ .axis = .both, .rel = .all },
        .left, .right, .span_left, .span_right => .{ .axis = .x, .rel = rels[i - @intFromEnum(Kw.left)], .physical = true },
        .top, .bottom, .span_top, .span_bottom => .{ .axis = .y, .rel = rels[i - @intFromEnum(Kw.top)], .physical = true },
        .x_start, .x_end, .span_x_start, .span_x_end => .{ .axis = .x, .rel = rels[i - @intFromEnum(Kw.x_start)] },
        .self_x_start, .self_x_end, .span_self_x_start, .span_self_x_end => .{ .axis = .x, .rel = rels[i - @intFromEnum(Kw.self_x_start)] },
        .y_start, .y_end, .span_y_start, .span_y_end => .{ .axis = .y, .rel = rels[i - @intFromEnum(Kw.y_start)] },
        .self_y_start, .self_y_end, .span_self_y_start, .span_self_y_end => .{ .axis = .y, .rel = rels[i - @intFromEnum(Kw.self_y_start)] },
        .block_start, .block_end, .span_block_start, .span_block_end => .{ .axis = .block, .rel = rels[i - @intFromEnum(Kw.block_start)] },
        .self_block_start, .self_block_end, .span_self_block_start, .span_self_block_end => .{ .axis = .block, .rel = rels[i - @intFromEnum(Kw.self_block_start)] },
        .inline_start, .inline_end, .span_inline_start, .span_inline_end => .{ .axis = .@"inline", .rel = rels[i - @intFromEnum(Kw.inline_start)] },
        .self_inline_start, .self_inline_end, .span_self_inline_start, .span_self_inline_end => .{ .axis = .@"inline", .rel = rels[i - @intFromEnum(Kw.self_inline_start)] },
        .start, .end, .span_start, .span_end => .{ .axis = .either, .rel = rels[i - @intFromEnum(Kw.start)] },
        .self_start, .self_end, .span_self_start, .span_self_end => .{ .axis = .either, .rel = rels[i - @intFromEnum(Kw.self_start)] },
    };
}

fn spanOf(rel: Rel, high: bool) [2]u2 {
    return switch (rel) {
        .start => if (high) .{ 2, 2 } else .{ 0, 0 },
        .end => if (high) .{ 0, 0 } else .{ 2, 2 },
        .span_start => if (high) .{ 1, 2 } else .{ 0, 1 },
        .span_end => if (high) .{ 0, 1 } else .{ 1, 2 },
        .center => .{ 1, 1 },
        .all => .{ 0, 2 },
    };
}

/// A word on the physical axis it names: 0 across, 1 down.
fn physicalAxis(axis: Axis, mode: u8) u1 {
    const vertical = mode & calc.anchor_vertical != 0;
    return switch (axis) {
        .x => 0,
        .y => 1,
        .block => if (vertical) 0 else 1,
        .@"inline" => if (vertical) 1 else 0,
        else => unreachable,
    };
}

fn placeWord(out: *Spans, word: Word, axis: u1, mode: u8) void {
    const high = !word.physical and (if (axis == 0) mode & calc.anchor_x_high != 0 else mode & calc.anchor_y_high != 0);
    out[axis] = spanOf(word.rel, high);
}

/// A `position-area`'s tracks, its logical words read by the writing
/// mode `mode` (`modeOf`); null for `none`. One word with an axis spans
/// the other axis whole; one without - `center`, `start` ... - is the
/// same on both; two without an axis are the block axis's, then the
/// inline axis's.
pub fn spansOf(area: css.PositionArea, mode: u8) ?Spans {
    if (area.first == .none) return null;
    var out: Spans = .{ .{ 0, 2 }, .{ 0, 2 } };
    const a = wordOf(area.first);
    const block = physicalAxis(.block, mode);
    if (area.second == .none) {
        switch (a.axis) {
            .either, .both => {
                placeWord(&out, a, 0, mode);
                placeWord(&out, a, 1, mode);
            },
            else => placeWord(&out, a, physicalAxis(a.axis, mode), mode),
        }
        return out;
    }
    const b = wordOf(area.second);
    const a_free = a.axis == .either or a.axis == .both;
    const b_free = b.axis == .either or b.axis == .both;
    if (a_free and b_free) {
        placeWord(&out, a, block, mode);
        placeWord(&out, b, 1 - block, mode);
    } else if (a_free) {
        const bx = physicalAxis(b.axis, mode);
        placeWord(&out, b, bx, mode);
        placeWord(&out, a, 1 - bx, mode);
    } else {
        const ax = physicalAxis(a.axis, mode);
        placeWord(&out, a, ax, mode);
        placeWord(&out, b, if (b_free) 1 - ax else physicalAxis(b.axis, mode), mode);
    }
    return out;
}

/// Tracks as a `position-area` of physical words, which `spansOf` reads
/// back to the same in the writing mode `mode`.
pub fn areaOfSpans(spans: Spans, mode: u8) css.PositionArea {
    const x = physicalWord(spans[0], .{ .left, .right, .span_left, .span_right });
    const y = physicalWord(spans[1], .{ .top, .bottom, .span_top, .span_bottom });
    const free = struct {
        fn f(k: Kw) bool {
            return k == .center or k == .span_all;
        }
    }.f;
    if (free(x) and free(y)) {
        return if (physicalAxis(.block, mode) == 1) .{ .first = y, .second = x } else .{ .first = x, .second = y };
    }
    return .{ .first = x, .second = y };
}

fn physicalWord(span: [2]u2, words: [4]Kw) Kw {
    if (span[0] == span[1]) return switch (span[0]) {
        0 => words[0],
        1 => .center,
        else => words[1],
    };
    if (span[0] == 0 and span[1] == 2) return .span_all;
    return if (span[0] == 0) words[2] else words[3];
}

// --- try tactics ------------------------------------------------------------------

/// A flip of the box's sides: the value of side `s` (0 top, 1 right, 2
/// bottom, 3 left) goes to side `p[s]`.
pub const Flip = [4]u2;

const unflipped: Flip = .{ 0, 1, 2, 3 };
const flip_x: Flip = .{ 0, 3, 2, 1 };
const flip_y: Flip = .{ 2, 1, 0, 3 };
/// Top with left, right with bottom.
const transpose: Flip = .{ 3, 2, 1, 0 };
/// Top with right, bottom with left.
const transpose_other: Flip = .{ 1, 0, 3, 2 };

fn then(a: Flip, b: Flip) Flip {
    var out: Flip = undefined;
    for (0..4) |s| out[s] = b[a[s]];
    return out;
}

/// The flip the tactics make, one after the other as written, in the
/// writing mode `mode`.
pub fn flipOf(tactics: []const u8, mode: u8) Flip {
    const vertical = mode & calc.anchor_vertical != 0;
    var p = unflipped;
    for (tactics) |t| {
        const step: Flip = switch (t) {
            css.CSS_TRY_FLIP_BLOCK => if (vertical) flip_x else flip_y,
            css.CSS_TRY_FLIP_INLINE => if (vertical) flip_y else flip_x,
            css.CSS_TRY_FLIP_X => flip_x,
            css.CSS_TRY_FLIP_Y => flip_y,
            else => start: {
                // Block-start with inline-start.
                const bs: u2 = if (!vertical) 0 else if (mode & calc.anchor_x_high != 0) 1 else 3;
                const is: u2 = if (vertical) (if (mode & calc.anchor_y_high != 0) 2 else 0) else (if (mode & calc.anchor_x_high != 0) 1 else 3);
                break :start if (transpose[bs] == is) transpose else transpose_other;
            },
        };
        p = then(p, step);
    }
    return p;
}

fn swapsAxes(p: Flip) bool {
    return p[0] == 1 or p[0] == 3;
}

/// The axis a side is on: 0 across, 1 down.
fn axisOfSide(s: u2) u1 {
    return if (s == 1 or s == 3) 0 else 1;
}

/// Whether a flip turns an axis over: its low side to the high one of
/// the axis it goes to.
fn reverses(p: Flip, axis: u1) bool {
    const low: u2 = if (axis == 0) 3 else 0;
    return p[low] == 1 or p[low] == 2;
}

/// A builder's insets, margins, sizes, self-alignment and
/// `position-area` flipped: an option of `position-try-fallbacks`' tactics
/// applied (1.42), the anchor functions in them flipped too.
pub fn applyFlip(b: *Builder, p: Flip) Error!void {
    if (std.mem.eql(u2, &p, &unflipped)) return;
    const mode = modeOf(b.text.writing_mode, b.text.direction);
    const insets = b.position.inset;
    for (insets, 0..) |v, s| b.position.inset[p[s]] = try flipSize(b, v, p, @intCast(s));
    const margins = b.edges.margin;
    for (margins, 0..) |v, s| b.edges.margin[p[s]] = try flipSize(b, v, p, @intCast(s));
    const box = &b.box;
    const sizes = [6]css.Size{ box.width, box.height, box.min_width, box.min_height, box.max_width, box.max_height };
    var flipped: [6]css.Size = undefined;
    for (sizes, 0..) |v, i| flipped[i] = try flipSize(b, v, p, null);
    const swap = swapsAxes(p);
    box.width = flipped[if (swap) 1 else 0];
    box.height = flipped[if (swap) 0 else 1];
    box.min_width = flipped[if (swap) 3 else 2];
    box.min_height = flipped[if (swap) 2 else 3];
    box.max_width = flipped[if (swap) 5 else 4];
    box.max_height = flipped[if (swap) 4 else 5];
    // Self-alignment: align-self is the block axis's, justify-self the
    // inline axis's.
    const block = physicalAxis(.block, mode);
    const l = &b.layout;
    const old = [2]css.Alignment{ l.align_self, l.justify_self };
    var aligned = old;
    for (0..2) |i| {
        const axis: u1 = if (i == 0) block else 1 - block;
        const to: u1 = if (swap) 1 - axis else axis;
        const to_index: usize = if (to == block) 0 else 1;
        var v = old[i];
        if (reverses(p, axis)) v.kind = flipAlign(v.kind);
        aligned[to_index] = v;
    }
    l.align_self = aligned[0];
    l.justify_self = aligned[1];
    if (spansOf(b.position.position_area, mode)) |spans| {
        var out: Spans = undefined;
        for (0..2) |axis| {
            const a: u1 = @intCast(axis);
            const to: u1 = if (swap) 1 - a else a;
            const span = spans[axis];
            out[to] = if (reverses(p, a)) .{ 2 - span[1], 2 - span[0] } else span;
        }
        b.position.position_area = areaOfSpans(out, mode);
    }
}

fn flipAlign(kind: css.AlignKind) css.AlignKind {
    return switch (kind) {
        .start => .end,
        .end => .start,
        .self_start => .self_end,
        .self_end => .self_start,
        .flex_start => .flex_end,
        .flex_end => .flex_start,
        .left => .right,
        .right => .left,
        .flow_start => .flow_end,
        .flow_end => .flow_start,
        else => kind,
    };
}

/// A value's anchor functions flipped: those of an inset or a margin
/// on side `side`, of a size where it is null.
fn flipSize(b: *Builder, size: css.Size, p: Flip, side: ?u2) Error!css.Size {
    if (!anchoredSize(size)) return size;
    const memory = b.context.memory;
    const e: *const computed.Expression = @ptrCast(@alignCast(size.value.expression.?));
    var scratch: calc.Tree = .{};
    defer scratch.deinit(memory);
    const root = flipTree(&e.tree, e.root, &scratch, memory, p, side) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Complex => return size,
    };
    var out = size;
    out.value = try computed.keepLength(b, &scratch, root);
    return out;
}

fn flipTree(from: *const calc.Tree, root: u32, to: *calc.Tree, memory: Memory, p: Flip, side: ?u2) calc.Fail!u32 {
    var node = from.node(root);
    var kids: [64]u32 = undefined;
    const count = from.children(root).len;
    if (count > kids.len) return error.Complex;
    @memcpy(kids[0..count], from.children(root));
    for (kids[0..count]) |*k| k.* = try flipTree(from, k.*, to, memory, p, side);
    if (node.op == .anchor_size and swapsAxes(p)) {
        const s: calc.AnchorSize = @enumFromInt(node.side);
        node.side = @intFromEnum(@as(calc.AnchorSize, switch (s) {
            .implied => .implied,
            .width => .height,
            .height => .width,
            .block => .@"inline",
            .@"inline" => .block,
            .self_block => .self_inline,
            .self_inline => .self_block,
        }));
    } else if (node.op == .anchor) if (side) |at| {
        const s: calc.AnchorSide = @enumFromInt(node.side);
        const axis = axisOfSide(at);
        const to_axis: u1 = axisOfSide(p[at]);
        const high = if (axis == 0) node.mode & calc.anchor_x_high != 0 else node.mode & calc.anchor_y_high != 0;
        const to_high = if (to_axis == 0) node.mode & calc.anchor_x_high != 0 else node.mode & calc.anchor_y_high != 0;
        // How far along its axis, from the left or top.
        const along: ?f64 = switch (s) {
            .left, .top => 0,
            .right, .bottom => 100,
            .center => 50,
            .start, .self_start => if (high) 100 else 0,
            .end, .self_end => if (high) 0 else 100,
            .percent => if (high) 100 - node.number else node.number,
            else => null,
        };
        if (along) |f| {
            const g = if (reverses(p, axis)) 100 - f else f;
            if (g == 0) {
                node.side = @intFromEnum(if (to_axis == 0) calc.AnchorSide.left else .top);
            } else if (g == 100) {
                node.side = @intFromEnum(if (to_axis == 0) calc.AnchorSide.right else .bottom);
            } else if (g == 50) {
                node.side = @intFromEnum(calc.AnchorSide.center);
            } else {
                node.side = @intFromEnum(calc.AnchorSide.percent);
                node.number = if (to_high) 100 - g else g;
            }
        }
    };
    return to.add(memory, node, kids[0..count]);
}

/// One option of `position-try-fallbacks`: its rule's name, its tactics
/// as written, or a `position-area`.
pub const TryOption = struct {
    name: ?[]const u8 = null,
    tactics: [8]u8 = undefined,
    tactic_count: u8 = 0,
    area: css.PositionArea = .{},
};

/// The `index`th option of a `position-try-fallbacks` value's matches;
/// null past the last and for `none`.
pub fn optionOf(values: *const @import("syntax.zig").Values, matches: []const grammar.Match, index: u32) ?TryOption {
    var n: u32 = 0;
    var i: usize = 0;
    while (i < matches.len) {
        var end = i;
        while (end < matches.len and matches[end].role != .separator) end += 1;
        if (n == index) {
            var option = TryOption{};
            for (matches[i..end]) |m| {
                if (m.role != .leaf) continue;
                if (m.node.kind == .keyword) {
                    if (std.ascii.eqlIgnoreCase(m.node.text, "none")) return null;
                    const t = tacticOf(m.node.text);
                    if (t != 0 and option.tactic_count < option.tactics.len) {
                        option.tactics[option.tactic_count] = t;
                        option.tactic_count += 1;
                    }
                } else if (m.node.kind == .basic) option.name = values.string(values.items()[m.start].value);
            }
            if (option.name == null and option.tactic_count == 0) {
                const area = areaOf(matches[i..end]);
                option.area = computedOf(specifiedOf(area.first, area.second));
            }
            return option;
        }
        n += 1;
        i = end + 1;
    }
    return null;
}

const testing = std.testing;

test "position-area keywords: pairs, as Chrome 159 writes them back and computes them" {
    try testing.expect(pairValid(.left, .top));
    try testing.expect(pairValid(.self_x_end, .y_end));
    try testing.expect(!pairValid(.left, .left));
    try testing.expect(pairValid(.start, .start));
    try testing.expect(!pairValid(.left, .block_start));
    try testing.expect(!pairValid(.start, .self_start));
    try testing.expectEqual(css.PositionArea{ .first = .left, .second = .top }, specifiedOf(.top, .left));
    try testing.expectEqual(css.PositionArea{ .first = .top }, specifiedOf(.span_all, .top));
    try testing.expectEqual(css.PositionArea{ .first = .center, .second = .top }, specifiedOf(.top, .center));
    try testing.expectEqual(css.PositionArea{ .first = .left, .second = .center }, specifiedOf(.center, .left));
    try testing.expectEqual(css.PositionArea{ .first = .span_all, .second = .start }, specifiedOf(.span_all, .start));
    try testing.expectEqual(css.PositionArea{ .first = .block_start, .second = .inline_end }, specifiedOf(.inline_end, .block_start));
    try testing.expectEqual(css.PositionArea{ .first = .start, .second = .end }, computedOf(specifiedOf(.inline_end, .block_start)));
    try testing.expectEqual(css.PositionArea{ .first = .start }, computedOf(specifiedOf(.block_start, .inline_start)));
    try testing.expectEqual(css.PositionArea{ .first = .center, .second = .start }, computedOf(specifiedOf(.inline_start, .center)));
    try testing.expectEqual(css.PositionArea{ .first = .block_start }, computedOf(specifiedOf(.start, .span_all)));
    try testing.expectEqual(css.PositionArea{ .first = .self_inline_start }, computedOf(specifiedOf(.span_all, .self_start)));
    try testing.expectEqual(css.PositionArea{ .first = .span_end }, computedOf(specifiedOf(.span_block_end, .span_inline_end)));
}

test "position-area tracks, and flipped by try tactics" {
    const ltr = modeOf(.horizontal_tb, .ltr);
    const rtl = modeOf(.horizontal_tb, .rtl);
    try testing.expectEqual(Spans{ .{ 0, 2 }, .{ 0, 0 } }, spansOf(.{ .first = .top }, ltr).?);
    try testing.expectEqual(Spans{ .{ 2, 2 }, .{ 0, 0 } }, spansOf(.{ .first = .start }, rtl).?);
    try testing.expectEqual(Spans{ .{ 1, 2 }, .{ 1, 1 } }, spansOf(.{ .first = .center, .second = .span_end }, ltr).?);
    try testing.expectEqual(Spans{ .{ 0, 1 }, .{ 2, 2 } }, spansOf(.{ .first = .span_left, .second = .bottom }, ltr).?);
    try testing.expectEqual(Spans{ .{ 1, 1 }, .{ 0, 2 } }, spansOf(.{ .first = .span_all, .second = .center }, ltr).?);
    try testing.expectEqual(css.PositionArea{ .first = .span_all, .second = .center }, areaOfSpans(.{ .{ 1, 1 }, .{ 0, 2 } }, ltr));
    try testing.expectEqual(flip_y, flipOf(&.{css.CSS_TRY_FLIP_BLOCK}, ltr));
    try testing.expectEqual(transpose, flipOf(&.{css.CSS_TRY_FLIP_START}, ltr));
    try testing.expectEqual(transpose_other, flipOf(&.{css.CSS_TRY_FLIP_START}, rtl));
    try testing.expectEqual(unflipped, flipOf(&.{ css.CSS_TRY_FLIP_X, css.CSS_TRY_FLIP_INLINE }, ltr));
}
