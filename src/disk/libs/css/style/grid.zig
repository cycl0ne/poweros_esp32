// SPDX-License-Identifier: MIT
//! The grid group (css.library 1.10, E44): CSS Grid 2's tracks, areas,
//! implicit tracks, flow and lines worked out into `css.Grid`. The
//! handlers are computed.zig's slots', which read the values as the
//! other groups' do; the rows of `grid-template-areas` are read here
//! for the grammar's check as well (`areasValid`).

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const grammar = @import("grammar.zig");
const syntax = @import("syntax.zig");
const memory_module = @import("memory.zig");
const List = memory_module.List;
const Match = grammar.Match;
const Builder = computed.Builder;
const Source = computed.Source;
const Error = computed.Error;
const keep = computed.keep;
const keepSlice = computed.keepSlice;

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

fn isWord(m: Match, word: []const u8) bool {
    return m.role == .leaf and m.node.kind == .keyword and eql(m.node.text, word);
}

/// How many matches are inside a match.
fn innerOf(m: Match) usize {
    return switch (m.role) {
        .function, .property, .group, .part => m.inner,
        else => 0,
    };
}

// --- the rows of areas ----------------------------------------------------------------

/// A cell of a row of `grid-template-areas` (CSS Grid 2 §7.3): a name,
/// an empty cell (a run of full stops), or anything else, which makes
/// the value invalid.
pub const Cell = struct {
    kind: enum { named, empty, trash },
    text: []const u8,
};

/// The cells of a row's string, one after another.
pub const Cells = struct {
    text: []const u8,
    at: usize = 0,

    pub fn next(c: *Cells) ?Cell {
        while (c.at < c.text.len and isSpace(c.text[c.at])) c.at += 1;
        if (c.at >= c.text.len) return null;
        const start = c.at;
        const first = c.text[c.at];
        if (first == '.') {
            while (c.at < c.text.len and c.text[c.at] == '.') c.at += 1;
            return .{ .kind = .empty, .text = c.text[start..c.at] };
        }
        if (isNameCodePoint(first)) {
            while (c.at < c.text.len and isNameCodePoint(c.text[c.at])) c.at += 1;
            return .{ .kind = .named, .text = c.text[start..c.at] };
        }
        c.at += 1;
        return .{ .kind = .trash, .text = c.text[start..c.at] };
    }

    fn count(text: []const u8) usize {
        var cells = Cells{ .text = text };
        var n: usize = 0;
        while (cells.next()) |_| n += 1;
        return n;
    }
};

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0c;
}

/// CSS Syntax 3's name code points; every byte of a character past
/// ASCII is one.
fn isNameCodePoint(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '-' or c == '_' or c >= 0x80;
}

/// The texts of the strings among `matches`, at most `room`.
fn stringsOf(values: *const syntax.Values, matches: []const Match, room: [][]const u8) usize {
    var n: usize = 0;
    for (matches) |m| {
        if (m.role != .leaf or m.node.kind != .basic or m.node.basic != .string) continue;
        if (n == room.len) return room.len + 1;
        room[n] = values.string(values.items()[m.start].value);
        n += 1;
    }
    return n;
}

/// The rows a value of areas may have: more is not read.
const most_rows = 1000;

/// A named area's bounds, lines counted from 0.
const Bounds = struct { row_start: usize, row_end: usize, column_start: usize, column_end: usize };

/// The bounds of every cell named `name`, and whether they are all the
/// cells in them.
fn boundsOf(rows: []const []const u8, name: []const u8) struct { bounds: Bounds, filled: bool } {
    var b = Bounds{ .row_start = std.math.maxInt(usize), .row_end = 0, .column_start = std.math.maxInt(usize), .column_end = 0 };
    var cells_named: usize = 0;
    for (rows, 0..) |row, r| {
        var cells = Cells{ .text = row };
        var c: usize = 0;
        while (cells.next()) |cell| : (c += 1) {
            if (cell.kind != .named or !std.mem.eql(u8, cell.text, name)) continue;
            cells_named += 1;
            b.row_start = @min(b.row_start, r);
            b.row_end = @max(b.row_end, r + 1);
            b.column_start = @min(b.column_start, c);
            b.column_end = @max(b.column_end, c + 1);
        }
    }
    const area = (b.row_end - b.row_start) * (b.column_end - b.column_start);
    return .{ .bounds = b, .filled = cells_named == area };
}

/// Whether the strings among `matches` are rows of areas (CSS Grid 2
/// §7.3): each a cell at least, all as many, no character that is not a
/// cell's, and each name's cells a rectangle. True for `none`.
pub fn areasValid(values: *const syntax.Values, matches: []const Match) bool {
    var room: [most_rows][]const u8 = undefined;
    const n = stringsOf(values, matches, &room);
    if (n > room.len) return false;
    const rows = room[0..n];
    if (rows.len == 0) return true;
    const columns = Cells.count(rows[0]);
    if (columns == 0) return false;
    for (rows) |row| {
        if (Cells.count(row) != columns) return false;
        var cells = Cells{ .text = row };
        while (cells.next()) |cell| if (cell.kind == .trash) return false;
    }
    for (rows) |row| {
        var cells = Cells{ .text = row };
        while (cells.next()) |cell| {
            if (cell.kind == .named and !boundsOf(rows, cell.text).filled) return false;
        }
    }
    return true;
}

/// Whether a subgrid's names repeat to fill it at most once (CSS Grid 2
/// §9); true for what is no subgrid.
pub fn subgridValid(matches: []const Match) bool {
    if (matches.len == 0 or !isWord(matches[0], "subgrid")) return true;
    var fills: usize = 0;
    var i: usize = 0;
    while (i < matches.len) : (i += 1) {
        const m = matches[i];
        if (m.role != .function or !eql(m.node.text, "repeat")) continue;
        for (matches[i + 1 ..][0..m.inner]) |leaf| {
            if (isWord(leaf, "auto-fill")) fills += 1;
        }
    }
    return fills <= 1;
}

// --- computing -------------------------------------------------------------------------

fn breadthOf(b: *Builder, s: Source, m: Match) Error!css.TrackBreadth {
    if (m.node.kind == .keyword) {
        if (eql(m.node.text, "min-content")) return .{ .kind = .min_content };
        if (eql(m.node.text, "max-content")) return .{ .kind = .max_content };
        return .{ .kind = .auto };
    }
    if (m.node.basic == .flex) {
        const fr: f64 = if (m.is_calc) try computed.numberOf(b, s, m) else computed.token(s, m).number;
        return .{ .kind = .flex, .fr = @floatCast(@max(fr, 0)) };
    }
    return .{ .kind = .length_percentage, .value = try computed.lengthPercentage(b, s, m) };
}

/// A track's size: `m` a breadth's leaf or `minmax()` or `fit-content()`
/// with the matches inside it.
fn sizeOf(b: *Builder, s: Source, m: Match, inside: []const Match) Error!css.TrackSize {
    if (m.role == .leaf) {
        const one = try breadthOf(b, s, m);
        return .{ .kind = .breadth, .min = one, .max = one };
    }
    var leaves: [2]css.TrackBreadth = .{ .{}, .{} };
    var n: usize = 0;
    for (inside) |leaf| {
        if (leaf.role != .leaf or n == 2) continue;
        leaves[n] = try breadthOf(b, s, leaf);
        n += 1;
    }
    if (eql(m.node.text, "fit-content")) return .{ .kind = .fit_content, .min = .{}, .max = leaves[0] };
    return .{ .kind = .minmax, .min = leaves[0], .max = leaves[1] };
}

/// A line's names, after the line names before it where those end
/// there too (`"a" [b] [c] "d"` of `grid-template`): one line's.
fn addNames(b: *Builder, s: Source, items: *List(css.TrackItem), inside: []const Match, subgrid: bool) Error!void {
    const memory = b.context.memory;
    var names: List([*:0]const u8) = .{};
    defer names.deinit(memory);
    const last = if (items.len > 0) &items.items()[items.len - 1] else null;
    const merge = !subgrid and last != null and last.?.kind == .names;
    if (merge) if (last.?.names) |list| for (list[0..last.?.name_count]) |name| {
        if (!names.append(memory, name)) return error.OutOfMemory;
    };
    for (inside) |m| {
        if (m.role != .leaf) continue;
        const text = s.values.string(computed.token(s, m).value);
        if (!names.append(memory, try keep(b, text))) return error.OutOfMemory;
    }
    if (names.len == 0 and !subgrid) return;
    const item = css.TrackItem{
        .kind = .names,
        .name_count = @intCast(names.len),
        .names = if (names.len > 0) try keepSlice(b, [*:0]const u8, names.items()) else null,
    };
    if (merge) {
        last.?.* = item;
    } else if (!items.append(memory, item)) return error.OutOfMemory;
}

/// The items of a track list from `matches[from..to]`, at one level.
fn addItems(b: *Builder, s: Source, items: *List(css.TrackItem), matches: []const Match, subgrid: bool) Error!void {
    const memory = b.context.memory;
    var i: usize = 0;
    while (i < matches.len) {
        const m = matches[i];
        const inner = innerOf(m);
        const inside = matches[i + 1 ..][0..inner];
        i += 1 + inner;
        if (m.role == .separator or isWord(m, "subgrid")) continue;
        if (m.role == .function and m.node.text[0] == '[') {
            try addNames(b, s, items, inside, subgrid);
            continue;
        }
        if (m.role == .function and eql(m.node.text, "repeat")) {
            // Its count, the comma, what it repeats.
            var repeat = css.TrackItem{ .kind = .repeat, .times = 1 };
            var comma: usize = inside.len;
            for (inside, 0..) |leaf, k| {
                if (leaf.role == .separator) {
                    comma = k;
                    break;
                }
                if (leaf.role != .leaf) continue;
                if (isWord(leaf, "auto-fill")) {
                    repeat.repeat = .auto_fill;
                } else if (isWord(leaf, "auto-fit")) {
                    repeat.repeat = .auto_fit;
                } else {
                    const n = @round(try computed.numberOf(b, s, leaf));
                    repeat.times = @intFromFloat(std.math.clamp(n, 1, 1_000_000));
                }
            }
            if (!items.append(memory, repeat)) return error.OutOfMemory;
            if (comma < inside.len) try addItems(b, s, items, inside[comma + 1 ..], subgrid);
            if (!items.append(memory, .{ .kind = .repeat_end })) return error.OutOfMemory;
            continue;
        }
        if (!items.append(memory, .{ .kind = .size, .size = try sizeOf(b, s, m, inside) })) return error.OutOfMemory;
    }
}

fn trackList(b: *Builder, s: Source) Error!css.TrackList {
    if (s.matches.len == 0 or isWord(s.matches[0], "none")) return .{};
    const memory = b.context.memory;
    const subgrid = isWord(s.matches[0], "subgrid");
    var items: List(css.TrackItem) = .{};
    defer items.deinit(memory);
    try addItems(b, s, &items, s.matches, subgrid);
    return .{
        .kind = if (subgrid) .subgrid else .tracks,
        .count = @intCast(items.len),
        .items = if (items.len > 0) try keepSlice(b, css.TrackItem, items.items()) else null,
    };
}

pub fn templateColumns(b: *Builder, s: Source) Error!void {
    b.grid.template_columns = try trackList(b, s);
}

pub fn templateRows(b: *Builder, s: Source) Error!void {
    b.grid.template_rows = try trackList(b, s);
}

/// `grid-template-areas`: the rows' cells, and each name's rectangle.
pub fn templateAreas(b: *Builder, s: Source) Error!void {
    var room: [most_rows][]const u8 = undefined;
    const n = stringsOf(s.values, s.matches, &room);
    if (n == 0 or n > room.len) {
        b.grid.template_areas = .{};
        return;
    }
    const rows = room[0..n];
    const memory = b.context.memory;
    var areas: List(css.GridArea) = .{};
    defer areas.deinit(memory);
    for (rows) |row| {
        var cells = Cells{ .text = row };
        while (cells.next()) |cell| {
            if (cell.kind != .named) continue;
            const seen = for (areas.items()) |a| {
                if (std.mem.eql(u8, std.mem.span(a.name), cell.text)) break true;
            } else false;
            if (seen) continue;
            const found = boundsOf(rows, cell.text).bounds;
            const area = css.GridArea{
                .name = try keep(b, cell.text),
                .row_start = @intCast(found.row_start + 1),
                .row_end = @intCast(found.row_end + 1),
                .column_start = @intCast(found.column_start + 1),
                .column_end = @intCast(found.column_end + 1),
            };
            if (!areas.append(memory, area)) return error.OutOfMemory;
        }
    }
    b.grid.template_areas = .{
        .rows = @intCast(rows.len),
        .columns = @intCast(Cells.count(rows[0])),
        .count = @intCast(areas.len),
        .areas = if (areas.len > 0) try keepSlice(b, css.GridArea, areas.items()) else null,
    };
}

/// The sizes of `grid-auto-columns` or `grid-auto-rows`; none for the
/// initial `auto` alone.
fn autoTracks(b: *Builder, s: Source) Error!struct { count: u32, sizes: ?[*]const css.TrackSize } {
    const memory = b.context.memory;
    var sizes: List(css.TrackSize) = .{};
    defer sizes.deinit(memory);
    var i: usize = 0;
    while (i < s.matches.len) {
        const m = s.matches[i];
        const inner = innerOf(m);
        const inside = s.matches[i + 1 ..][0..inner];
        i += 1 + inner;
        if (m.role != .leaf and m.role != .function) continue;
        if (!sizes.append(memory, try sizeOf(b, s, m, inside))) return error.OutOfMemory;
    }
    if (sizes.len == 0) return .{ .count = 0, .sizes = null };
    if (sizes.len == 1) {
        const one = sizes.items()[0];
        if (one.kind == .breadth and one.min.kind == .auto) return .{ .count = 0, .sizes = null };
    }
    return .{ .count = @intCast(sizes.len), .sizes = try keepSlice(b, css.TrackSize, sizes.items()) };
}

pub fn autoColumns(b: *Builder, s: Source) Error!void {
    const got = try autoTracks(b, s);
    b.grid.auto_column_count = got.count;
    b.grid.auto_columns = got.sizes;
}

pub fn autoRows(b: *Builder, s: Source) Error!void {
    const got = try autoTracks(b, s);
    b.grid.auto_row_count = got.count;
    b.grid.auto_rows = got.sizes;
}

pub fn autoFlow(b: *Builder, s: Source) Error!void {
    b.grid.auto_flow_column = computed.hasKeyword(s, "column");
    b.grid.auto_flow_dense = computed.hasKeyword(s, "dense");
}

/// A grid item's line: auto, a line by its number and name, or a span.
fn lineOf(b: *Builder, s: Source) Error!css.GridLine {
    var span = false;
    var number: ?f64 = null;
    var name: ?[*:0]const u8 = null;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            if (eql(m.node.text, "span")) span = true;
            continue;
        }
        if (m.node.basic == .custom_ident) {
            name = try keep(b, s.values.string(computed.token(s, m).value));
        } else number = @round(try computed.numberOf(b, s, m));
    }
    const limit: f64 = 100_000;
    if (span) return .{ .kind = .span, .number = @intFromFloat(std.math.clamp(number orelse 1, 1, limit)), .name = name };
    if (number == null and name == null) return .{};
    return .{ .kind = .line, .number = @intFromFloat(std.math.clamp(number orelse 0, -limit, limit)), .name = name };
}

pub fn lineInto(comptime name: []const u8) computed.Handler {
    return struct {
        fn handle(b: *Builder, s: Source) Error!void {
            @field(b.grid, name) = try lineOf(b, s);
        }
    }.handle;
}
