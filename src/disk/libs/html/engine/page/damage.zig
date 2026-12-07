// SPDX-License-Identifier: MIT
//! What a page painted again draws otherwise than it drew: its display
//! list before and after compared, item by item (the tiled compositor's
//! second step). A state or a frame that changes only what is drawn of a
//! few boxes then draws again only where those are, not the whole page.

const std = @import("std");
const vector = @import("sdk").vector;
const seam = @import("seam.zig");
const paint = @import("paint.zig");
const fx = @import("fx.zig");

const Item = paint.Item;
const unit = seam.unit;

/// In the page's pixels: least across, least down, most across, most
/// down.
pub const Span = [4]i32;

/// What changed between two display lists.
pub const Changed = union(enum) {
    /// Nothing drawn differs.
    nothing,
    /// What differs is drawn within this, as the viewport is now.
    part: Span,
    /// Not known where: what moves with a scroll changed, or something
    /// reads what is drawn under it, or the lists are deeper than is
    /// followed.
    all,
};

/// Where what `after` draws, its effects in `after_fx`, differs from
/// what `before` drew, its effects in `before_fx`, both of a page laid
/// out the same and its viewport where `viewport` says (`Shifts`). The
/// two lists are lined up at their clips and shifts, which a page laid
/// out the same has alike; between each two, the items the same at the
/// start and at the end are passed by, and of those left, where each
/// list draws them - a group as far as it lands, what a group holds as
/// far as the outermost group that does something lands. Where those
/// left are as many in both, only those that differ. Lists whose clips
/// and shifts are not alike are compared as one stretch.
pub fn between(before: []const Item, before_fx: *const fx.Store, after: []const Item, after_fx: *const fx.Store, viewport: [4]i32) Changed {
    // A backdrop filter reads past where what is under it changed.
    if (before_fx.backdrops or after_fx.backdrops) return .all;
    const lists = Lists{ .before = before, .before_fx = before_fx, .after = after, .after_fx = after_fx };
    var marks = [2]Marks{ .{}, .{} };
    if (!lists.lined(&marks)) {
        marks = .{ .{}, .{} };
        lists.stretch(0, before.len, 0, after.len, &marks);
    }
    if (marks[0].count == 0 and marks[1].count == 0) return .nothing;
    var out = Union{};
    if (!reachOf(before, before_fx, viewport, &marks[0], &out)) return .all;
    if (!reachOf(after, after_fx, viewport, &marks[1], &out)) return .all;
    const s = out.span orelse return .nothing;
    return .{ .part = s };
}

/// The two lists compared.
const Lists = struct {
    before: []const Item,
    before_fx: *const fx.Store,
    after: []const Item,
    after_fx: *const fx.Store,

    fn alike(l: Lists, i: usize, j: usize) bool {
        return same(&l.before[i], l.before_fx, &l.after[j], l.after_fx);
    }

    /// The stretches between each clip or shift and the next compared,
    /// where both lists have them alike; false where not.
    fn lined(l: Lists, marks: *[2]Marks) bool {
        var i: usize = 0;
        var j: usize = 0;
        var from = [2]usize{ 0, 0 };
        while (true) {
            while (i < l.before.len and !bracket(l.before[i].kind)) i += 1;
            while (j < l.after.len and !bracket(l.after[j].kind)) j += 1;
            const ended = [2]bool{ i == l.before.len, j == l.after.len };
            if (ended[0] != ended[1]) return false;
            l.stretch(from[0], i, from[1], j, marks);
            if (ended[0]) return true;
            if (!l.alike(i, j)) return false;
            i += 1;
            j += 1;
            from = .{ i, j };
        }
    }

    /// `before[b0..b1]` against `after[a0..a1]`: the items alike at the
    /// start and at the end passed by; of those left, those that differ
    /// where they are as many in both, else all of them, marked.
    fn stretch(l: Lists, b0: usize, b1: usize, a0: usize, a1: usize, marks: *[2]Marks) void {
        const shorter = @min(b1 - b0, a1 - a0);
        var head: usize = 0;
        while (head < shorter and l.alike(b0 + head, a0 + head)) head += 1;
        var tail: usize = 0;
        while (tail < shorter - head and l.alike(b1 - 1 - tail, a1 - 1 - tail)) tail += 1;
        const b = [2]usize{ b0 + head, b1 - tail };
        const a = [2]usize{ a0 + head, a1 - tail };
        if (b[1] - b[0] == a[1] - a[0]) {
            var k: usize = 0;
            while (k < b[1] - b[0]) : (k += 1) {
                if (l.alike(b[0] + k, a[0] + k)) continue;
                marks[0].add(b[0] + k, b[0] + k + 1);
                marks[1].add(a[0] + k, a[0] + k + 1);
            }
            return;
        }
        marks[0].add(b[0], b[1]);
        marks[1].add(a[0], a[1]);
    }
};

/// Where a list is lined up with the other: its clips and shifts.
fn bracket(kind: paint.Kind) bool {
    return switch (kind) {
        .clip, .unclip, .scroll, .fixed, .sticky, .unshift => true,
        else => false,
    };
}

/// The stretches of a list that differ, in order: index from, index to.
/// Past the most kept, the last grows to hold what comes.
const Marks = struct {
    at: [most_marks][2]usize = undefined,
    count: usize = 0,

    const most_marks = 64;

    fn add(m: *Marks, from: usize, to: usize) void {
        if (to <= from) return;
        if (m.count > 0 and m.at[m.count - 1][1] >= from) {
            m.at[m.count - 1][1] = @max(m.at[m.count - 1][1], to);
            return;
        }
        if (m.count == most_marks) {
            m.at[m.count - 1][1] = to;
            return;
        }
        m.at[m.count] = .{ from, to };
        m.count += 1;
    }
};

/// Spans gathered into the least that holds them.
const Union = struct {
    span: ?Span = null,

    fn add(u: *Union, s: Span) void {
        if (s[2] <= s[0] or s[3] <= s[1]) return;
        const now = u.span orelse {
            u.span = s;
            return;
        };
        u.span = .{ @min(now[0], s[0]), @min(now[1], s[1]), @max(now[2], s[2]), @max(now[3], s[3]) };
    }
};

const most_depth = 64;
const far = std.math.maxInt(i32) / 4;

/// What the items of `list` that `marks` holds draw over, added to
/// `out`. False where it is not known.
fn reachOf(list: []const Item, store: *const fx.Store, viewport: [4]i32, marks: *const Marks, out: *Union) bool {
    var mark: usize = 0;
    var shifts = paint.Shifts{ .viewport = viewport };
    var clips: [most_depth]Span = undefined;
    var clip_depth: usize = 0;
    var current = Span{ -far, -far, far, far };
    // The groups open, whether each does something; where the outermost
    // of those that do lands.
    var groups: [most_depth]bool = undefined;
    var group_depth: usize = 0;
    var doing: usize = 0;
    var lands: ?Span = null;
    const effects = store.effects.items();
    // Nothing after the last that differs to look at.
    const last = if (marks.count > 0) marks.at[marks.count - 1][1] else 0;
    for (list[0..@min(last, list.len)], 0..) |*item, index| {
        while (mark < marks.count and marks.at[mark][1] <= index) mark += 1;
        const differs = mark < marks.count and marks.at[mark][0] <= index;
        switch (item.kind) {
            .scroll, .fixed, .sticky, .unshift => {
                // What it moves moved otherwise, or held otherwise.
                if (differs) return false;
                _ = shifts.take(item);
                if (shifts.beyond > 0) return false;
            },
            .clip => {
                if (clip_depth == most_depth) return false;
                const r = pixelsOf(.{ item.x +| shifts.x, item.y +| shifts.y, (item.x +| item.width) +| shifts.x, (item.y +| item.height) +| shifts.y }, 0);
                if (differs) add(out, doing, lands, meet(r, current)) orelse return false;
                clips[clip_depth] = current;
                clip_depth += 1;
                current = meet(current, r);
            },
            .unclip => {
                if (clip_depth == 0) return false;
                clip_depth -= 1;
                current = clips[clip_depth];
            },
            .group => {
                if (group_depth == most_depth) return false;
                const g = effects[item.effect].group;
                // Where it lands: what it holds from its corner, moved.
                const landed: ?Span = if (g.ink) |ink| landing: {
                    var at = ink;
                    if (g.matrix) |m| at = fx.outward(fx.transformedBounds(m, @floatFromInt(ink[0]), @floatFromInt(ink[1]), @floatFromInt(ink[2] - ink[0]), @floatFromInt(ink[3] - ink[1])));
                    const cx = fx.pixels(item.x +| shifts.x);
                    const cy = fx.pixels(item.y +| shifts.y);
                    break :landing meet(.{ cx +| at[0] -| 2, cy +| at[1] -| 2, cx +| at[2] +| 2, cy +| at[3] +| 2 }, current);
                } else null;
                if (differs) add(out, doing, lands, landed orelse return false) orelse return false;
                const does = !fx.isBare(g);
                groups[group_depth] = does;
                group_depth += 1;
                if (does) {
                    if (doing == 0) lands = landed;
                    doing += 1;
                }
            },
            .ungroup => {
                if (group_depth == 0) return false;
                group_depth -= 1;
                if (groups[group_depth]) {
                    doing -= 1;
                    if (doing == 0) lands = null;
                }
            },
            .rect, .text, .stroke, .picture, .tiles, .thumb, .effect => if (differs) {
                const past: i32 = switch (item.kind) {
                    .text => @divTrunc(item.height, 2) +| 2 * unit,
                    .stroke => (@divTrunc(item.height, 2) +| 2 * unit) +| @max(item.stroke, 0),
                    else => 0,
                };
                const r = pixelsOf(.{ (item.x -| past) +| shifts.x, (item.y -| past) +| shifts.y, (item.x +| item.width +| past) +| shifts.x, (item.y +| item.height +| past) +| shifts.y }, 1);
                add(out, doing, lands, meet(r, current)) orelse return false;
            },
        }
    }
    return true;
}

/// `s` added to `out`, or where what holds it lands, inside a group that
/// does something; null where that is not known.
fn add(out: *Union, doing: usize, lands: ?Span, s: Span) ?void {
    if (doing > 0) {
        out.add(lands orelse return null);
        return;
    }
    out.add(s);
}

/// A span in 64ths as the whole pixels it touches, `margin` more round.
fn pixelsOf(s: [4]i32, margin: i32) Span {
    return .{
        @divFloor(s[0], unit) -| margin,
        @divFloor(s[1], unit) -| margin,
        @divFloor(s[2] +| (unit - 1), unit) +| margin,
        @divFloor(s[3] +| (unit - 1), unit) +| margin,
    };
}

fn meet(a: Span, b: Span) Span {
    return .{ @max(a[0], b[0]), @max(a[1], b[1]), @min(a[2], b[2]), @min(a[3], b[3]) };
}

/// Whether two items draw the same: alike in all but where their text
/// and effects are kept, those alike by what they hold.
pub fn same(a: *const Item, a_fx: *const fx.Store, b: *const Item, b_fx: *const fx.Store) bool {
    // Field by field, in the order they are kept - its kind, its box,
    // where it is first -, most of a list being alike.
    inline for (std.meta.fields(Item)) |f| {
        if (comptime std.mem.eql(u8, f.name, "text") or std.mem.eql(u8, f.name, "effect")) continue;
        if (!std.meta.eql(@field(a.*, f.name), @field(b.*, f.name))) return false;
    }
    if (a.text.len != b.text.len) return false;
    if (a.text.ptr != b.text.ptr and !std.mem.eql(u8, a.text, b.text)) return false;
    switch (a.kind) {
        .effect, .group => {
            const ea = a_fx.effects.items();
            const eb = b_fx.effects.items();
            if (a.effect >= ea.len or b.effect >= eb.len) return false;
            if (!sameEffect(a_fx, ea[a.effect], b_fx, eb[b.effect])) return false;
        },
        else => {},
    }
    return true;
}

fn sameEffect(a_fx: *const fx.Store, a: fx.Effect, b_fx: *const fx.Store, b: fx.Effect) bool {
    if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
    switch (a) {
        .round, .line, .shadow, .widget => return std.meta.eql(a, b),
        .tiles => |t| return sameTiles(a_fx, t, b_fx, b.tiles),
        .group => |g| {
            var x = g;
            var y = b.group;
            if (!sameFilters(a_fx, x.filters, b_fx, y.filters)) return false;
            if (!sameFilters(a_fx, x.backdrop, b_fx, y.backdrop)) return false;
            const am = slice(fx.MaskLayer, a_fx.masks.items(), x.masks) orelse return false;
            const bm = slice(fx.MaskLayer, b_fx.masks.items(), y.masks) orelse return false;
            if (am.len != bm.len) return false;
            for (am, bm) |p, q| {
                if (p.composite != q.composite or p.luminance != q.luminance or p.none != q.none) return false;
                if (!sameTiles(a_fx, p.tiles, b_fx, q.tiles)) return false;
            }
            if (x.clip_path != null and y.clip_path != null) {
                const ap = slice([2]f32, a_fx.points.items(), x.clip_path.?.points) orelse return false;
                const bp = slice([2]f32, b_fx.points.items(), y.clip_path.?.points) orelse return false;
                if (ap.len != bp.len) return false;
                for (ap, bp) |p, q| if (p[0] != q[0] or p[1] != q[1]) return false;
                x.clip_path.?.points = .{ 0, 0 };
                y.clip_path.?.points = .{ 0, 0 };
            }
            x.filters = .{ 0, 0 };
            y.filters = .{ 0, 0 };
            x.backdrop = .{ 0, 0 };
            y.backdrop = .{ 0, 0 };
            x.masks = .{ 0, 0 };
            y.masks = .{ 0, 0 };
            // As far as what it holds reaches: what it holds compared.
            x.ink = null;
            y.ink = null;
            return std.meta.eql(x, y);
        },
    }
}

fn sameTiles(a_fx: *const fx.Store, a: fx.Tiles, b_fx: *const fx.Store, b: fx.Tiles) bool {
    var x = a;
    var y = b;
    if ((x.picture == null) != (y.picture == null)) return false;
    if (x.picture == null) {
        // Drawn from its gradient: the gradient's stops compared.
        const as = slice(vector.Stop, a_fx.stops.items(), x.gradient.stops) orelse return false;
        const bs = slice(vector.Stop, b_fx.stops.items(), y.gradient.stops) orelse return false;
        if (as.len != bs.len) return false;
        for (as, bs) |p, q| if (!std.meta.eql(p, q)) return false;
        x.gradient.stops = .{ 0, 0 };
        y.gradient.stops = .{ 0, 0 };
    } else {
        // A picture's: its gradient is not set.
        x.gradient = std.mem.zeroes(fx.Gradient);
        y.gradient = std.mem.zeroes(fx.Gradient);
    }
    return std.meta.eql(x, y);
}

fn sameFilters(a_fx: *const fx.Store, a: [2]u32, b_fx: *const fx.Store, b: [2]u32) bool {
    const p = slice(fx.Filter, a_fx.filters.items(), a) orelse return false;
    const q = slice(fx.Filter, b_fx.filters.items(), b) orelse return false;
    if (p.len != q.len) return false;
    for (p, q) |f, g| if (!std.meta.eql(f, g)) return false;
    return true;
}

/// The `range` - start and count - of `all`; null where it is not in it.
fn slice(comptime T: type, all: []const T, range: [2]u32) ?[]const T {
    if (range[1] == 0) return all[0..0];
    if (@as(u64, range[0]) + range[1] > all.len) return null;
    return all[range[0]..][0..range[1]];
}
