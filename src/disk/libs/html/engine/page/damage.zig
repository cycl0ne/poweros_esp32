// SPDX-License-Identifier: MIT
//! What a page painted again draws otherwise than it drew: its display
//! list before and after compared, item by item (the tiled compositor's
//! second step). A state or a frame that changes only what is drawn of a
//! few boxes then draws again only where those are, not the whole page.
//! Where a restyle says which boxes it gave new styles, only their items
//! are compared (`ofBoxes`): what else is drawn is drawn as it was, and
//! the lists are walked for those items, not compared whole.

const std = @import("std");
const vector = @import("sdk").vector;
const seam = @import("seam.zig");
const paint = @import("paint.zig");
const fx = @import("fx.zig");
const box_mod = @import("box.zig");
const Memory = @import("../memory.zig").Memory;

const Item = paint.Item;
const Box = box_mod.Box;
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
    /// reads what is drawn under it where it is not known, or the lists
    /// are deeper than is followed.
    all,
};

/// A display list and its effects.
pub const Drawn = struct { items: []const Item, store: *const fx.Store };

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
    return readersOver(.{ .part = s }, &.{ .{ .items = before, .store = before_fx }, .{ .items = after, .store = after_fx } }, viewport);
}

/// Where `after` draws otherwise than `before` drew, where only the
/// boxes in `boxes` were given new styles or pictures since (a
/// restyle's, `Page.restyled`; sorted here): of all else drawn, every
/// item is drawn as it was, in the same order. The items of those boxes
/// are found in each list, and each box's compared: where it has as
/// many in both, each with the one in its place in the other, and where
/// those that differ are drawn, before and after, is what changed;
/// where it has not, where all it draws is, its clips and shifts - a
/// layout's alone - as they were. A group that does something counts
/// as far as it lands and as far as what it holds reaches unmoved: the
/// other list may draw that without it. Where more are found than are
/// kept, or without the memory to keep them in, the lists are compared
/// whole (`between`). What is found is kept in `memory`, not on the
/// stack (since 1.57: 28 KB of it, a program's stack being 32).
pub fn ofBoxes(memory: Memory, before: []const Item, before_fx: *const fx.Store, after: []const Item, after_fx: *const fx.Store, viewport: [4]i32, boxes: []*const Box) Changed {
    std.sort.heap(*const Box, boxes, {}, lower);
    const set = Boxes{ .sorted = boxes };
    const room = memory.alloc(Seen, 2 * Found.most_found) orelse return between(before, before_fx, after, after_fx, viewport);
    defer memory.free(Seen, room);
    var found = [2]Found{ .{ .at = room[0..Found.most_found] }, .{ .at = room[Found.most_found..] } };
    if (!found[0].scan(before, before_fx, viewport, set) or !found[1].scan(after, after_fx, viewport, set))
        return between(before, before_fx, after, after_fx, viewport);
    const was = found[0].byBox();
    const now = found[1].byBox();
    const lists = Lists{ .before = before, .before_fx = before_fx, .after = after, .after_fx = after_fx };
    var out = Union{};
    var i: usize = 0;
    var j: usize = 0;
    while (i < was.len or j < now.len) {
        // The next box, in either list or both.
        const box = if (j == now.len or (i < was.len and @intFromPtr(was[i].box) <= @intFromPtr(now[j].box))) was[i].box else now[j].box;
        var i_end = i;
        while (i_end < was.len and was[i_end].box == box) i_end += 1;
        var j_end = j;
        while (j_end < now.len and now[j_end].box == box) j_end += 1;
        if (!lists.ofBox(was[i..i_end], now[j..j_end], &out)) return .all;
        i = i_end;
        j = j_end;
    }
    const s = out.span orelse return .nothing;
    return readersOver(.{ .part = s }, &.{ .{ .items = before, .store = before_fx }, .{ .items = after, .store = after_fx } }, viewport);
}

/// On a page that blends a box with what is drawn under it, or filters
/// that (`fx.Store.backdrops`): what changed, grown by where each such
/// box in `lists` lands whose landing, as far round as it reads
/// (`fx.backdropReach`), meets it - it draws otherwise there too -, and
/// again as long as that grows it, a few times at most (since html.library
/// 1.20; before, a change on such a page was all of it). All where that
/// is not known.
pub fn readersOver(changed: Changed, lists: []const Drawn, viewport: [4]i32) Changed {
    var span = switch (changed) {
        .part => |s| s,
        .nothing, .all => return changed,
    };
    var round: usize = 0;
    while (round < most_rounds) : (round += 1) {
        var out = Union{ .span = span };
        for (lists) |l| {
            if (l.store.backdrops and !readersOf(l, viewport, span, &out)) return .all;
        }
        const grown = out.span.?;
        if (std.meta.eql(grown, span)) return .{ .part = span };
        span = grown;
    }
    return .all;
}

/// How often what readers drew otherwise is grown by those it reaches.
const most_rounds = 4;

/// Where each box of `l` that blends or filters what is under it lands,
/// added to `out` where that, as far round as it reads, meets `span`.
/// False where it is not known.
fn readersOf(l: Drawn, viewport: [4]i32, span: Span, out: *Union) bool {
    var w = Walk{ .shifts = .{ .viewport = viewport }, .effects = l.store.effects.items() };
    for (l.items) |*item| {
        if (item.kind == .group) {
            const g = w.effects[item.effect].group;
            if (g.blend != vector.BLEND_NORMAL or g.backdrop[1] > 0) {
                const lands = w.reach(item) orelse return false;
                const r = if (g.backdrop[1] > 0) fx.backdropReach(l.store, g) else 0;
                const read = Span{ lands[0] -| r, lands[1] -| r, lands[2] +| r, lands[3] +| r };
                if (read[0] < span[2] and span[0] < read[2] and read[1] < span[3] and span[1] < read[3]) out.add(lands);
            }
        }
        w.take(item);
        if (w.lost) return false;
    }
    return true;
}

fn lower(_: void, a: *const Box, b: *const Box) bool {
    return @intFromPtr(a) < @intFromPtr(b);
}

/// The boxes given new styles, by where they are in memory.
const Boxes = struct {
    sorted: []const *const Box,

    fn holds(s: Boxes, box: *const Box) bool {
        const n = s.sorted.len;
        if (n == 0) return false;
        const at = @intFromPtr(box);
        if (at < @intFromPtr(s.sorted[0]) or at > @intFromPtr(s.sorted[n - 1])) return false;
        var low: usize = 0;
        var high = n;
        while (low < high) {
            const mid = low + (high - low) / 2;
            const v = @intFromPtr(s.sorted[mid]);
            if (v == at) return true;
            if (v < at) low = mid + 1 else high = mid;
        }
        return false;
    }
};

/// An item of a list a box of the set drew: where it is in the list,
/// and where it draws - a group's as far as it lands, and as far as
/// what it holds reaches unmoved (`plain`) -, null where not known.
const Seen = struct {
    index: usize,
    box: *const Box,
    reach: ?Span,
    plain: ?Span,

    /// Where it draws added to `out`; false where that is not known.
    fn addTo(s: Seen, out: *Union) bool {
        out.add(s.reach orelse return false);
        out.add(s.plain orelse return false);
        return true;
    }

    fn earlier(_: void, a: Seen, b: Seen) bool {
        if (a.box != b.box) return @intFromPtr(a.box) < @intFromPtr(b.box);
        return a.index < b.index;
    }
};

/// Whether `box` is a block in an inline box of the set, cut by it - or
/// a layer painted apart from such a block, seen through the inline
/// boxes' effects alone (`paint.seenThroughAround`, since 1.78) -: the
/// groups it is drawn in are the inline boxes' too (`openSplitGroups`).
fn splitFrom(box: *const Box, set: Boxes) bool {
    const from = if (box.split_from != null) box else paint.seenThroughAround(box) orelse return false;
    var at: ?*const Box = from.split_from;
    while (at) |c| : (at = c.parent) {
        if (c.kind != .@"inline") return false;
        if (set.holds(c)) return true;
    }
    return false;
}

/// The items of a list the boxes of a set drew, in room for `most_found`.
const Found = struct {
    at: []Seen,
    count: usize = 0,

    const most_found = 256;

    /// Those of `list` found, walked whole; false where there are more
    /// than are kept.
    fn scan(f: *Found, list: []const Item, store: *const fx.Store, viewport: [4]i32, set: Boxes) bool {
        var w = Walk{ .shifts = .{ .viewport = viewport }, .effects = store.effects.items() };
        for (list, 0..) |*item, index| {
            // What closes has no box of its own.
            const owned = switch (item.kind) {
                .unclip, .unshift, .ungroup => false,
                else => true,
            };
            if (owned and (set.holds(item.box) or (item.kind == .group and splitFrom(item.box, set)))) {
                if (f.count == most_found) return false;
                const reach = w.reach(item);
                const plain = if (item.kind == .group) (if (w.inkOf(item)) |ink| w.within(ink) else null) else reach;
                f.at[f.count] = .{ .index = index, .box = item.box, .reach = reach, .plain = plain };
                f.count += 1;
            }
            w.take(item);
        }
        return true;
    }

    /// Those found, box by box, each box's in the list's order: no two
    /// alike, so sorted in place, not by `std.mem.sort` and the 28 KB of
    /// them its block sort keeps on the stack.
    fn byBox(f: *Found) []const Seen {
        const all = f.at[0..f.count];
        std.sort.heap(Seen, all, {}, Seen.earlier);
        return all;
    }
};

/// The groups of their own (`fx.Group.own`) the boxes in `boxes` (sorted
/// here) are drawn in, in a list: where each is, and as far as it lands
/// as its effects are now.
pub const Owned = struct {
    at: [most_owned]Group = undefined,
    count: usize = 0,

    pub const most_owned = 64;
    pub const Group = struct { index: usize, reach: ?Span };
};

/// The groups of their own `list` draws `boxes` in, into `out`; false
/// where there are more than are kept.
pub fn ownGroups(list: []const Item, store: *const fx.Store, viewport: [4]i32, boxes: []*const Box, out: *Owned) bool {
    std.sort.heap(*const Box, boxes, {}, lower);
    const set = Boxes{ .sorted = boxes };
    var w = Walk{ .shifts = .{ .viewport = viewport }, .effects = store.effects.items() };
    out.count = 0;
    for (list, 0..) |*item, index| {
        if (item.kind == .group and set.holds(item.box) and w.effects[item.effect].group.own) {
            if (out.count == Owned.most_owned) return false;
            out.at[out.count] = .{ .index = index, .reach = w.reach(item) };
            out.count += 1;
        }
        w.take(item);
    }
    return true;
}

/// What changed where groups were set as they are: as far as each
/// landed `before` and lands `after`; all of it where that is not known.
pub fn landed(before: *const Owned, after: *const Owned) Changed {
    var out = Union{};
    for ([2]*const Owned{ before, after }) |o| {
        for (o.at[0..o.count]) |g| out.add(g.reach orelse return .all);
    }
    const s = out.span orelse return .nothing;
    return .{ .part = s };
}

/// The two lists compared.
const Lists = struct {
    before: []const Item,
    before_fx: *const fx.Store,
    after: []const Item,
    after_fx: *const fx.Store,

    /// What one box drew before (`was`) and draws now, where it differs,
    /// added to `out` (`ofBoxes`). False where that is not known.
    fn ofBox(l: Lists, was: []const Seen, now: []const Seen, out: *Union) bool {
        if (was.len == now.len) {
            for (was, now) |x, y| {
                if (l.alike(x.index, y.index)) continue;
                if (!x.addTo(out) or !y.addTo(out)) return false;
            }
            return true;
        }
        // Not as many: its clips and shifts as they were, one by one.
        var p: usize = 0;
        var q: usize = 0;
        while (true) {
            while (p < was.len and !holding(l.before[was[p].index].kind)) p += 1;
            while (q < now.len and !holding(l.after[now[q].index].kind)) q += 1;
            if (p == was.len or q == now.len) {
                if (p != was.len or q != now.len) return false;
                break;
            }
            if (!l.alike(was[p].index, now[q].index)) return false;
            p += 1;
            q += 1;
        }
        for (was) |x| if (!holding(l.before[x.index].kind) and !x.addTo(out)) return false;
        for (now) |y| if (!holding(l.after[y.index].kind) and !y.addTo(out)) return false;
        return true;
    }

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

/// What a box holds what it draws in, and only a layout changes: its
/// clips and shifts.
fn holding(kind: paint.Kind) bool {
    return switch (kind) {
        .clip, .scroll, .fixed, .sticky => true,
        else => false,
    };
}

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
    var w = Walk{ .shifts = .{ .viewport = viewport }, .effects = store.effects.items() };
    // Nothing after the last that differs to look at.
    const last = if (marks.count > 0) marks.at[marks.count - 1][1] else 0;
    for (list[0..@min(last, list.len)], 0..) |*item, index| {
        while (mark < marks.count and marks.at[mark][1] <= index) mark += 1;
        if (mark < marks.count and marks.at[mark][0] <= index) out.add(w.reach(item) orelse return false);
        w.take(item);
        if (w.lost) return false;
    }
    return true;
}

/// The clips, shifts and groups open at an item of a list walked from
/// its start: where the items there draw.
const Walk = struct {
    shifts: paint.Shifts,
    effects: []const fx.Effect,
    clips: [most_depth]Span = undefined,
    clip_depth: usize = 0,
    current: Span = .{ -far, -far, far, far },
    // The groups open, whether each does something; where the outermost
    // of those that do lands.
    groups: [most_depth]bool = undefined,
    group_depth: usize = 0,
    doing: usize = 0,
    lands: ?Span = null,
    /// Deeper than is followed, or shifted past what is kept: where
    /// anything from here on is drawn is not known.
    lost: bool = false,

    /// Where `item` draws as what is open stands - inside a group that
    /// does something, as far as the outermost such lands -, nothing for
    /// one that closes; null where it is not known: a shift, which moves
    /// what it holds otherwise.
    fn reach(w: *const Walk, item: *const Item) ?Span {
        if (w.lost) return null;
        return switch (item.kind) {
            .scroll, .fixed, .sticky, .unshift => null,
            .unclip, .ungroup => none,
            .clip => w.within(meet(w.clipOf(item), w.current)),
            .group => w.within(w.landing(item) orelse return null),
            .rect, .text, .stroke, .picture, .film, .tiles, .thumb, .effect => {
                const past: i32 = switch (item.kind) {
                    .text => @divTrunc(item.height, 2) +| 2 * unit,
                    .stroke => (@divTrunc(item.height, 2) +| 2 * unit) +| @max(item.stroke, 0),
                    else => 0,
                };
                const r = pixelsOf(.{ (item.x -| past) +| w.shifts.x, (item.y -| past) +| w.shifts.y, (item.x +| item.width +| past) +| w.shifts.x, (item.y +| item.height +| past) +| w.shifts.y }, 1);
                return w.within(meet(r, w.current));
            },
        };
    }

    /// `s`, or where what holds it lands inside a group that does
    /// something; null where that is not known.
    fn within(w: *const Walk, s: Span) ?Span {
        return if (w.doing > 0) w.lands else s;
    }

    fn clipOf(w: *const Walk, item: *const Item) Span {
        return pixelsOf(.{ item.x +| w.shifts.x, item.y +| w.shifts.y, (item.x +| item.width) +| w.shifts.x, (item.y +| item.height) +| w.shifts.y }, 0);
    }

    /// Where a group lands: what it holds from its corner, moved; null
    /// where what it holds is not known.
    fn landing(w: *const Walk, item: *const Item) ?Span {
        const g = w.effects[item.effect].group;
        // A box of a 3D rendering context: anywhere the context is seen.
        if (g.space != 0) return null;
        const ink = g.ink orelse return null;
        const at = fx.landing(g, ink);
        const cx = fx.pixels(item.x +| w.shifts.x);
        const cy = fx.pixels(item.y +| w.shifts.y);
        return meet(.{ cx +| at[0] -| 2, cy +| at[1] -| 2, cx +| at[2] +| 2, cy +| at[3] +| 2 }, w.current);
    }

    /// Where what a group holds reaches unmoved: its ink from its corner,
    /// without its transform; null where that is not known.
    fn inkOf(w: *const Walk, item: *const Item) ?Span {
        if (w.lost) return null;
        const ink = w.effects[item.effect].group.ink orelse return null;
        const cx = fx.pixels(item.x +| w.shifts.x);
        const cy = fx.pixels(item.y +| w.shifts.y);
        return meet(.{ cx +| ink[0] -| 2, cy +| ink[1] -| 2, cx +| ink[2] +| 2, cy +| ink[3] +| 2 }, w.current);
    }

    /// `item` passed: what it opens or closes.
    fn take(w: *Walk, item: *const Item) void {
        switch (item.kind) {
            .scroll, .fixed, .sticky, .unshift => {
                _ = w.shifts.take(item);
                if (w.shifts.beyond > 0) w.lost = true;
            },
            .clip => {
                if (w.clip_depth == most_depth) {
                    w.lost = true;
                    return;
                }
                w.clips[w.clip_depth] = w.current;
                w.clip_depth += 1;
                w.current = meet(w.current, w.clipOf(item));
            },
            .unclip => {
                if (w.clip_depth == 0) {
                    w.lost = true;
                    return;
                }
                w.clip_depth -= 1;
                w.current = w.clips[w.clip_depth];
            },
            .group => {
                if (w.group_depth == most_depth) {
                    w.lost = true;
                    return;
                }
                const does = !fx.isBare(w.effects[item.effect].group);
                w.groups[w.group_depth] = does;
                w.group_depth += 1;
                if (does) {
                    if (w.doing == 0) w.lands = w.landing(item);
                    w.doing += 1;
                }
            },
            .ungroup => {
                if (w.group_depth == 0) {
                    w.lost = true;
                    return;
                }
                w.group_depth -= 1;
                if (w.groups[w.group_depth]) {
                    w.doing -= 1;
                    if (w.doing == 0) w.lands = null;
                }
            },
            .rect, .text, .stroke, .picture, .film, .tiles, .thumb, .effect => {},
        }
    }
};

/// Where nothing is drawn.
const none = Span{ 0, 0, 0, 0 };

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
        if (comptime std.mem.eql(u8, f.name, "text") or std.mem.eql(u8, f.name, "effect") or std.mem.eql(u8, f.name, "pieces")) continue;
        if (!std.meta.eql(@field(a.*, f.name), @field(b.*, f.name))) return false;
    }
    if (a.text.len != b.text.len) return false;
    if (a.text.ptr != b.text.ptr and !std.mem.eql(u8, a.text, b.text)) return false;
    // A line's pieces (since 1.73): what they are.
    if (!samePieces(a_fx, a.pieces, b_fx, b.pieces)) return false;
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
        .deco => |d| {
            if (!samePieces(a_fx, d.pieces, b_fx, b.deco.pieces)) return false;
            var x = d;
            var y = b.deco;
            x.pieces = .{ 0, 0 };
            y.pieces = .{ 0, 0 };
            return std.meta.eql(x, y);
        },
        .icon => |i| return std.meta.eql(i.data.ptr, b.icon.data.ptr) and i.data.len == b.icon.data.len and i.x == b.icon.x and i.y == b.icon.y and i.size == b.icon.size and i.pen == b.icon.pen,
        .tiles => |t| return sameTiles(a_fx, t, b_fx, b.tiles),
        .shaped => |sh| {
            // Its regions compared, what their shapes read with them.
            var x = sh;
            var y = b.shaped;
            inline for (.{ "plus", "minus", "within", "outside" }) |name| {
                const i = @field(x, name);
                const k = @field(y, name);
                if ((i == fx.no_region) != (k == fx.no_region)) return false;
                if (i != fx.no_region and !sameRegion(a_fx, i, b_fx, k)) return false;
                @field(x, name) = 0;
                @field(y, name) = 0;
            }
            return std.meta.eql(x, y);
        },
        // Kept out of this frame: two groups' copies are large.
        .group => |*g| return sameGroup(a_fx, g, b_fx, &b.group),
    }
}

/// Two groups alike (`sameEffect`), what their places in the store
/// hold compared.
noinline fn sameGroup(a_fx: *const fx.Store, a: *const fx.Group, b_fx: *const fx.Store, b: *const fx.Group) bool {
    var x = a.*;
    var y = b.*;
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
        const at = slice(u8, a_fx.texts.items(), x.clip_path.?.text) orelse return false;
        const bt = slice(u8, b_fx.texts.items(), y.clip_path.?.text) orelse return false;
        if (!std.mem.eql(u8, at, bt)) return false;
        x.clip_path.?.text = .{ 0, 0 };
        y.clip_path.?.text = .{ 0, 0 };
    }
    x.filters = .{ 0, 0 };
    y.filters = .{ 0, 0 };
    x.backdrop = .{ 0, 0 };
    y.backdrop = .{ 0, 0 };
    x.masks = .{ 0, 0 };
    y.masks = .{ 0, 0 };
    // A place in a 3D rendering context: what it is compared.
    const as = a_fx.spaceOf(x);
    const bs = b_fx.spaceOf(y);
    if ((as == null) != (bs == null)) return false;
    if (as != null and !std.meta.eql(as.?, bs.?)) return false;
    x.space = 0;
    y.space = 0;
    // As far as what it holds reaches: what it holds compared.
    x.ink = null;
    y.ink = null;
    return std.meta.eql(x, y);
}

/// Two lines' pieces alike (`fx.Store.pieces`, since 1.73).
fn samePieces(a_fx: *const fx.Store, a: [2]u32, b_fx: *const fx.Store, b: [2]u32) bool {
    if (a[1] != b[1]) return false;
    if (a[1] == 0) return true;
    const ap = slice([2]i32, a_fx.pieces.items(), a) orelse return false;
    const bp = slice([2]i32, b_fx.pieces.items(), b) orelse return false;
    for (ap, bp) |p, q| if (p[0] != q[0] or p[1] != q[1]) return false;
    return true;
}

/// Two regions of border shapes alike (`fx.Region`, since 1.73): their
/// polygons' points and their paths' data compared.
fn sameRegion(a_fx: *const fx.Store, i: u32, b_fx: *const fx.Store, k: u32) bool {
    if (i >= a_fx.regions.len or k >= b_fx.regions.len) return false;
    var x = a_fx.regions.items()[i];
    var y = b_fx.regions.items()[k];
    const ap = slice([2]f32, a_fx.points.items(), x.shape.points) orelse return false;
    const bp = slice([2]f32, b_fx.points.items(), y.shape.points) orelse return false;
    if (ap.len != bp.len) return false;
    for (ap, bp) |p, q| if (p[0] != q[0] or p[1] != q[1]) return false;
    const at = slice(u8, a_fx.texts.items(), x.shape.text) orelse return false;
    const bt = slice(u8, b_fx.texts.items(), y.shape.text) orelse return false;
    if (!std.mem.eql(u8, at, bt)) return false;
    x.shape.points = .{ 0, 0 };
    y.shape.points = .{ 0, 0 };
    x.shape.text = .{ 0, 0 };
    y.shape.text = .{ 0, 0 };
    return std.meta.eql(x, y);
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
    for (p, q) |f, g| {
        var x = f;
        var y = g;
        // An SVG filter's primitives compared, and what they read.
        if (f.kind == .url and g.kind == .url) {
            if (!sameGraph(a_fx, f.graph, b_fx, g.graph)) return false;
            x.graph = .{ 0, 0 };
            y.graph = .{ 0, 0 };
        }
        if (!std.meta.eql(x, y)) return false;
    }
    return true;
}

fn sameGraph(a_fx: *const fx.Store, a: [2]u32, b_fx: *const fx.Store, b: [2]u32) bool {
    const p = slice(fx.Primitive, a_fx.primitives.items(), a) orelse return false;
    const q = slice(fx.Primitive, b_fx.primitives.items(), b) orelse return false;
    if (p.len != q.len) return false;
    for (p, q) |x, y| {
        if (!std.mem.eql(u8, std.mem.asBytes(&x.p), std.mem.asBytes(&y.p))) return false;
        for (x.tables, y.tables) |s, t| {
            const sn = slice(f32, a_fx.numbers.items(), s) orelse return false;
            const tn = slice(f32, b_fx.numbers.items(), t) orelse return false;
            if (!std.mem.eql(f32, sn, tn)) return false;
        }
        const si = slice(i32, a_fx.inputs.items(), x.inputs) orelse return false;
        const ti = slice(i32, b_fx.inputs.items(), y.inputs) orelse return false;
        if (!std.mem.eql(i32, si, ti)) return false;
    }
    return true;
}

/// The `range` - start and count - of `all`; null where it is not in it.
fn slice(comptime T: type, all: []const T, range: [2]u32) ?[]const T {
    if (range[1] == 0) return all[0..0];
    if (@as(u64, range[0]) + range[1] > all.len) return null;
    return all[range[0]..][0..range[1]];
}
