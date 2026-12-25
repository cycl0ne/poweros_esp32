// SPDX-License-Identifier: MIT
//! Framesets (HTML's §15.6, since 1.75): a `<frameset>`'s rows and
//! columns, its `<frame>`s and the framesets in it each in a cell of
//! them, and the borders between, as Chrome 159 lays them out and
//! paints them (Blink's `FrameSetLayoutAlgorithm` and
//! `FrameSetPainter`).
//!
//! **Its size**: a frameset fills the viewport whatever its style says -
//! at its margin's place, without its borders and padding -; one in a
//! frameset fills its cell. Its `rows` and `cols` are read as HTML's
//! lists of dimensions; the room left once the borders between are
//! taken is shared as Blink shares it (`axis`): the lengths first, cut
//! in proportion where they do not fit, then the percentages, of the
//! room - cut the same way -, then the rest by the relative `*`s, its
//! remainder to the last of those; room still left goes to the
//! percentages, else the lengths, the last pixels to the last.
//!
//! **Its frames**: its children that are frames or framesets, in the
//! order of the tree, row by row, one to a cell; those past the last
//! cell are not shown, a cell with none left blank. A frame's border
//! box is its cell - its margins are not -, its document laid out in its
//! content (`nested.zig`).
//!
//! **Its borders**: as thick as its `border` - a frameset's in it, else
//! 6 pixels -, none where its `frameborder` - its own, else the
//! frameset's it is in - is `no` or `0`; each between two cells drawn
//! where a frame beside it has a border, in its `bordercolor` or grey
//! (#D0D0D0), a line of #AAAAAA at its start and one of black at its end
//! where it is 3 pixels or more.
const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const hints = @import("hints.zig");
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;

const Box = box_mod.Box;
const Node = tree.Node;
const Layout = flow.Layout;
const Memory = memory_mod.Memory;
const Error = memory_mod.Error;

const left = 3;
const right = 1;
const top = 0;
const bottom = 2;

/// Whether `box` is a frameset's.
pub fn isFrameset(box: *const Box) bool {
    if (box.flags.anonymous) return false;
    const n = box.node orelse return false;
    return tree.isHtml(n, .frameset);
}

/// Whether `box` is one a frameset places in a cell: a frame's or a
/// frameset's.
fn inCell(box: *const Box) bool {
    if (box.flags.anonymous or box.kind != .block) return false;
    const n = box.node orelse return false;
    return tree.isHtml(n, .frame) or tree.isHtml(n, .frameset);
}

/// A row's or column's size as `rows` and `cols` give it (HTML's rules
/// for parsing a list of dimensions).
const Dimension = struct {
    kind: enum { absolute, percentage, relative },
    value: f64,
};

/// The most rows or columns read: what more a list names is not.
const most_tracks = 1000;

/// `rows` or `cols` read: as many as it names, at least one.
fn dimensions(memory: Memory, out: *List(Dimension), text: ?[]const u8) Error!void {
    if (text) |raw| {
        var t = raw;
        if (t.len > 0 and t[t.len - 1] == ',') t = t[0 .. t.len - 1];
        var parts = mem.splitScalar(u8, t, ',');
        while (parts.next()) |part| {
            if (out.len >= most_tracks) break;
            try out.append(memory, dimensionOf(part));
        }
    }
    if (out.len == 0) try out.append(memory, .{ .kind = .relative, .value = 1 });
}

/// One of the list: its number - a fraction too -, then `%` for a
/// percentage, `*` for a relative size, else a length.
fn dimensionOf(part: []const u8) Dimension {
    var at: usize = 0;
    while (at < part.len and isSpace(part[at])) at += 1;
    var value: f64 = 0;
    var seen = false;
    while (at < part.len and ascii.isDigit(part[at])) : (at += 1) {
        value = @min(value * 10 + @as(f64, @floatFromInt(part[at] - '0')), 1e15);
        seen = true;
    }
    if (at < part.len and part[at] == '.') {
        at += 1;
        var scale: f64 = 0.1;
        while (at < part.len and (ascii.isDigit(part[at]) or isSpace(part[at]))) : (at += 1) {
            if (isSpace(part[at])) continue;
            value += scale * @as(f64, @floatFromInt(part[at] - '0'));
            scale /= 10;
            seen = true;
        }
    }
    while (at < part.len and isSpace(part[at])) at += 1;
    if (at < part.len and part[at] == '%') return .{ .kind = .percentage, .value = value };
    if (at < part.len and part[at] == '*') return .{ .kind = .relative, .value = if (seen) value else 1 };
    return .{ .kind = .absolute, .value = value };
}

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0C;
}

/// The sizes, in whole pixels, of `grid`'s rows or columns in
/// `available` pixels, as Blink's `FrameSetLayoutAlgorithm::LayoutAxis`
/// shares them.
fn axis(sizes: []i64, grid: []const Dimension, available: i64) void {
    var total_fixed: i64 = 0;
    var total_percent: i64 = 0;
    var total_relative: i64 = 0;
    var fixed: usize = 0;
    var percent: usize = 0;
    var relative: usize = 0;
    for (grid, sizes) |d, *s| switch (d.kind) {
        .absolute => {
            s.* = @intFromFloat(@min(@max(0, @floor(d.value)), 1 << 40));
            total_fixed += s.*;
            fixed += 1;
        },
        .percentage => {
            s.* = @intFromFloat(@min(@max(0, @floor(d.value * @as(f64, @floatFromInt(available)) / 100)), 1 << 40));
            total_percent += s.*;
            percent += 1;
        },
        .relative => {
            s.* = 0;
            total_relative += @intFromFloat(@min(@max(1, @floor(d.value)), std.math.maxInt(i32)));
            relative += 1;
        },
    };
    var remaining = available;
    if (total_fixed > remaining) {
        const room = remaining;
        for (grid, sizes) |d, *s| if (d.kind == .absolute) {
            s.* = @divTrunc(s.* * room, total_fixed);
            remaining -= s.*;
        };
    } else remaining -= total_fixed;
    if (total_percent > remaining) {
        const room = remaining;
        for (grid, sizes) |d, *s| if (d.kind == .percentage) {
            s.* = @divTrunc(s.* * room, total_percent);
            remaining -= s.*;
        };
    } else remaining -= total_percent;
    if (relative > 0) {
        const room = remaining;
        var last: usize = 0;
        for (grid, sizes, 0..) |d, *s, i| if (d.kind == .relative) {
            const share: i64 = @intFromFloat(@min(@max(1, @floor(d.value)), std.math.maxInt(i32)));
            s.* = @divTrunc(share * room, total_relative);
            remaining -= s.*;
            last = i;
        };
        if (remaining != 0) {
            sizes[last] += remaining;
            remaining = 0;
        }
    }
    if (remaining != 0) {
        if (percent > 0 and total_percent != 0) {
            const room = remaining;
            for (grid, sizes) |d, *s| if (d.kind == .percentage) {
                const change = @divTrunc(s.* * room, total_percent);
                s.* += change;
                remaining -= change;
            };
        } else if (total_fixed != 0) {
            const room = remaining;
            for (grid, sizes) |d, *s| if (d.kind == .absolute) {
                const change = @divTrunc(s.* * room, total_fixed);
                s.* += change;
                remaining -= change;
            };
        }
    }
    if (remaining != 0 and percent > 0) {
        const change = @divTrunc(remaining, @as(i64, @intCast(percent)));
        for (grid, sizes) |d, *s| if (d.kind == .percentage) {
            s.* += change;
            remaining -= change;
        };
    } else if (remaining != 0 and fixed > 0) {
        const change = @divTrunc(remaining, @as(i64, @intCast(fixed)));
        for (grid, sizes) |d, *s| if (d.kind == .absolute) {
            s.* += change;
            remaining -= change;
        };
    }
    if (remaining != 0) sizes[sizes.len - 1] += remaining;
}

/// A frameset's borders' thickness in pixels: its `border`, else the
/// frameset's it is in, else 6; 0 where it has no frame borders.
fn borderOf(node: *const Node) i64 {
    if (!framesBordered(node)) return 0;
    var at: ?*const Node = node;
    while (at) |n| : (at = n.parent) {
        if (!tree.isHtml(n, .frameset)) break;
        if (tree.attributeValue(n, "border")) |v| return @max(0, @min(parseInteger(v) orelse 6, 1 << 20));
    }
    return 6;
}

fn parseInteger(text: []const u8) ?i64 {
    const v = mem.trimStart(u8, text, " \t\n\r\x0C");
    var at: usize = 0;
    var negative = false;
    if (at < v.len and (v[at] == '-' or v[at] == '+')) {
        negative = v[at] == '-';
        at += 1;
    }
    var value: i64 = 0;
    const start = at;
    while (at < v.len and ascii.isDigit(v[at])) : (at += 1) value = @min(value * 10 + (v[at] - '0'), 1 << 40);
    if (at == start) return null;
    return if (negative) -value else value;
}

/// Whether a frame or frameset has frame borders: its `frameborder`,
/// else the frameset's it is in, `no` and `0` saying not.
fn framesBordered(node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| : (at = n.parent) {
        if (!tree.isHtml(n, .frameset) and !tree.isHtml(n, .frame)) break;
        if (tree.attributeValue(n, "frameborder")) |v| {
            const t = mem.trim(u8, v, " \t\n\r\x0C");
            return !(ascii.eqlIgnoreCase(t, "no") or (parseInteger(t) orelse 1) == 0);
        }
    }
    return true;
}

/// A frameset's rows and columns laid out in `width` by `height`, in
/// 64ths: their sizes, and its borders' thickness.
const Grid = struct {
    rows: []i64,
    cols: []i64,
    border: i64,

    fn deinit(g: *Grid, memory: Memory) void {
        memory.free(i64, g.rows);
        memory.free(i64, g.cols);
    }
};

fn gridOf(memory: Memory, node: *const Node, width: i32, height: i32) Error!Grid {
    var row_dims: List(Dimension) = .{};
    defer row_dims.deinit(memory);
    try dimensions(memory, &row_dims, tree.attributeValue(node, "rows"));
    var col_dims: List(Dimension) = .{};
    defer col_dims.deinit(memory);
    try dimensions(memory, &col_dims, tree.attributeValue(node, "cols"));
    const border = borderOf(node);
    const rows = memory.alloc(i64, row_dims.len) orelse return error.OutOfMemory;
    errdefer memory.free(i64, rows);
    const cols = memory.alloc(i64, col_dims.len) orelse return error.OutOfMemory;
    const w: i64 = @divTrunc(width, seam.unit);
    const h: i64 = @divTrunc(height, seam.unit);
    axis(cols, col_dims.items(), @max(0, w - border * @as(i64, @intCast(cols.len - 1))));
    axis(rows, row_dims.items(), @max(0, h - border * @as(i64, @intCast(rows.len - 1))));
    return .{ .rows = rows, .cols = cols, .border = border };
}

/// A frameset's frames and framesets each laid out in its cell, its own
/// size `box.width` by `height`.
pub fn layOut(l: *Layout, box: *Box, height: i32) Error!void {
    const node = box.node orelse return;
    var g = try gridOf(l.memory, node, box.width, height);
    defer g.deinit(l.memory);
    var child = box.first;
    var y: i64 = 0;
    for (g.rows) |rh| {
        var x: i64 = 0;
        for (g.cols) |cw| {
            while (child) |c| {
                if (inCell(c)) break;
                hide(c);
                child = c.next;
            }
            const c = child orelse return;
            child = c.next;
            try place(l, c, x, y, cw, rh);
            x += cw + g.border;
        }
        y += rh + g.border;
    }
    // Those past the last cell are not shown.
    while (child) |c| : (child = c.next) hide(c);
}

fn hide(c: *Box) void {
    c.x = 0;
    c.y = 0;
    c.width = 0;
    c.height = 0;
    c.border = .{ 0, 0, 0, 0 };
    c.padding = .{ 0, 0, 0, 0 };
    c.margin = .{ 0, 0, 0, 0 };
    c.flags.hidden = true;
}

fn place(l: *Layout, c: *Box, x: i64, y: i64, w: i64, h: i64) Error!void {
    const unit: i64 = seam.unit;
    c.x = @intCast(@min(x * unit, std.math.maxInt(i32)));
    c.y = @intCast(@min(y * unit, std.math.maxInt(i32)));
    c.width = @intCast(@min(@max(0, w) * unit, std.math.maxInt(i32)));
    c.height = @intCast(@min(@max(0, h) * unit, std.math.maxInt(i32)));
    if (isFrameset(c)) {
        c.border = .{ 0, 0, 0, 0 };
        c.padding = .{ 0, 0, 0, 0 };
        c.margin = .{ 0, 0, 0, 0 };
        return layOut(l, c, c.height);
    }
    flow.resolveEdges(l, c, c.width);
    c.margin = .{ 0, 0, 0, 0 };
    // Its border and padding within its cell.
    for ([_][2]usize{ .{ left, right }, .{ top, bottom } }, [_]i32{ c.width, c.height }) |pair, room| {
        const want = c.border[pair[0]] +| c.border[pair[1]] +| c.padding[pair[0]] +| c.padding[pair[1]];
        if (want > room) {
            c.padding[pair[0]] = 0;
            c.padding[pair[1]] = 0;
        }
    }
}

/// A frameset's borders between its cells, painted by `p` with the
/// frameset at (`x`, `y`).
pub fn paintBorders(p: anytype, box: *const Box, x: i32, y: i32) Error!void {
    if (box.flags.hidden) return;
    const node = box.node orelse return;
    var g = try gridOf(p.memory, node, box.width, box.height);
    defer g.deinit(p.memory);
    if (g.border == 0) return;
    const u = seam.unit;
    const thick: i32 = @intCast(@min(g.border, 1 << 20) * u);
    // Where a frame beside it has a border: in any row, the column
    // border at the end of a cell's column or its start.
    const cols_allowed = p.memory.alloc(bool, g.cols.len) orelse return error.OutOfMemory;
    defer p.memory.free(bool, cols_allowed);
    const rows_allowed = p.memory.alloc(bool, g.rows.len) orelse return error.OutOfMemory;
    defer p.memory.free(bool, rows_allowed);
    @memset(cols_allowed, false);
    @memset(rows_allowed, false);
    {
        var child = box.first;
        var r: usize = 0;
        outer: while (r < g.rows.len) : (r += 1) {
            var c: usize = 0;
            while (c < g.cols.len) : (c += 1) {
                while (child) |b| {
                    if (inCell(b)) break;
                    child = b.next;
                }
                const b = child orelse break :outer;
                child = b.next;
                if (!framesBordered(b.node.?)) continue;
                // The borders after its column and row, and before.
                cols_allowed[c] = true;
                if (c > 0) cols_allowed[c - 1] = true;
                rows_allowed[r] = true;
                if (r > 0) rows_allowed[r - 1] = true;
            }
        }
    }
    const fill: u32 = if (tree.attributeValue(node, "bordercolor")) |v| (if (hints.legacyColour(v)) |c| 0xFF000000 | c else 0xFFD0D0D0) else 0xFFD0D0D0;
    // The column borders, down the whole frameset.
    var at: i64 = 0;
    for (g.cols[0 .. g.cols.len - 1], 0..) |cw, c| {
        at += cw;
        if (cols_allowed[c]) {
            const bx = x +| @as(i32, @intCast(@min(at, 1 << 20) * u));
            try p.rect(box, bx, y, thick, box.height, fill);
            if (g.border >= 3) {
                try p.rect(box, bx, y, u, box.height, 0xFFAAAAAA);
                try p.rect(box, bx + thick - u, y, u, box.height, 0xFF000000);
            }
        }
        at += g.border;
    }
    at = 0;
    for (g.rows[0 .. g.rows.len - 1], 0..) |rh, r| {
        at += rh;
        if (rows_allowed[r]) {
            const by = y +| @as(i32, @intCast(@min(at, 1 << 20) * u));
            try p.rect(box, x, by, box.width, thick, fill);
            if (g.border >= 3) {
                try p.rect(box, x, by, box.width, u, 0xFFAAAAAA);
                try p.rect(box, x, by + thick - u, box.width, u, 0xFF000000);
            }
        }
        at += g.border;
    }
}
