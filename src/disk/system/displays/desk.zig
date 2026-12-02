// SPDX-License-Identifier: MIT
//! The displays as Displays arranges them: each a box on the desk the
//! pointer goes across - its top left and its size, in pixels - and what
//! becomes of the boxes when one is let go somewhere else or put in
//! another mode. Nothing here calls a library: `displays.zig` reads the
//! boxes from the settings lines and the desk, and writes them back.
//!
//! **Let go**, a display is put against a side of another, flush, since
//! the pointer crosses from one display to the next only where their
//! edges meet: of every such place - beside or above or below each other
//! display, along that side where it was let go, its start, middle or
//! end in line with the other's where it is near that - the one nearest
//! to where it was let go that covers no display. The two share at least
//! a quarter of the shorter of the sides that meet, so that the pointer
//! has room to cross. With no such place it stays where it stood.
//!
//! **Every display reaches the first**, across edges that meet: one left
//! on its own - the display it touched dragged away from it - is put
//! against those that reach the first, nearest first, the same way. One
//! that covers another is put against the others first. **The first
//! stands at 0,0**, and the others round it.
//!
//! **Put in another mode**, a display keeps its top left. Those that
//! touched its right edge move with that edge, and those that touched
//! theirs, and so on; the same for its bottom edge. So what touched it
//! still touches, and nothing comes to cover it.
//!
//! **On the canvas** (`Fit`) the desk is drawn to scale, every display
//! with room round it, in the canvas's middle.

/// The most displays arranged: the desk holds six.
pub const displays_most = 8;

/// A display on the desk: its top left and its size, in pixels.
pub const Box = struct {
    x: i32 = 0,
    y: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,

    pub fn right(box: Box) i32 {
        return box.x + box.width;
    }

    pub fn bottom(box: Box) i32 {
        return box.y + box.height;
    }
};

/// Some of the displays, a bit for each by its index.
pub const Set = u32;

pub fn bit(index: usize) Set {
    return @as(Set, 1) << @intCast(index);
}

/// Every one of `count` displays.
fn every(count: usize) Set {
    return bit(count) - 1;
}

/// How long a stretch two spans share, the one from `one` for `one_size`
/// and the other from `other` for `other_size`: 0 or less where they
/// share none.
fn shared(one: i32, one_size: i32, other: i32, other_size: i32) i32 {
    const end: i32 = @min(one + one_size, other + other_size);
    const start: i32 = @max(one, other);
    return end - start;
}

/// Whether two boxes cover some of the same pixels.
pub fn overlap(one: Box, other: Box) bool {
    return shared(one.x, one.width, other.x, other.width) > 0 and
        shared(one.y, one.height, other.y, other.height) > 0;
}

/// Whether two boxes meet along a stretch of an edge, where the pointer
/// goes from the one to the other. Corners alone do not meet.
pub fn touch(one: Box, other: Box) bool {
    const across = (one.right() == other.x or other.right() == one.x) and
        shared(one.y, one.height, other.y, other.height) > 0;
    const down = (one.bottom() == other.y or other.bottom() == one.y) and
        shared(one.x, one.width, other.x, other.width) > 0;
    return across or down;
}

/// The side of a display another is put against.
const Side = enum { left, right, above, below };
const sides = [_]Side{ .left, .right, .above, .below };

/// The least stretch two displays that meet share: a quarter of the
/// shorter of the sides that meet, a pixel at the least.
fn least(size: i32, other_size: i32) i32 {
    const quarter: i32 = @divTrunc(@min(size, other_size), 4);
    return @max(quarter, 1);
}

/// Where along a side of `other_size` from `other_start` a display of
/// `size` starts that was let go starting at `wanted`: where it shares
/// at least `least` with it, and its start, middle or end in line with
/// the other's where that is within `near`.
fn along(wanted: i32, size: i32, other_start: i32, other_size: i32, near: i32) i32 {
    const share = least(size, other_size);
    const lowest = other_start - size + share;
    const highest = other_start + other_size - share;
    var start: i32 = @max(lowest, @min(wanted, highest));
    const in_line = [_]i32{
        other_start,
        other_start + @divTrunc(other_size - size, 2),
        other_start + other_size - size,
    };
    var nearest = near + 1;
    var lined = start;
    for (in_line) |line| {
        const distance: i32 = @intCast(@abs(line - start));
        if (distance < nearest) {
            nearest = distance;
            lined = line;
        }
    }
    if (nearest <= near) start = lined;
    return start;
}

/// `box` put against `side` of `other`, flush, along it as `along` says.
fn against(box: Box, other: Box, side: Side, wanted_x: i32, wanted_y: i32, near: i32) Box {
    var placed = box;
    switch (side) {
        .left, .right => {
            placed.x = if (side == .left) other.x - box.width else other.right();
            placed.y = along(wanted_y, box.height, other.y, other.height, near);
        },
        .above, .below => {
            placed.y = if (side == .above) other.y - box.height else other.bottom();
            placed.x = along(wanted_x, box.width, other.x, other.width, near);
        },
    }
    return placed;
}

/// Whether `box`, standing for `boxes[moved]`, covers another display.
fn coversAny(boxes: []const Box, moved: usize, box: Box) bool {
    for (boxes, 0..) |other, index| {
        if (index != moved and overlap(box, other)) return true;
    }
    return false;
}

/// The place for `boxes[moved]` flush against a display of `to` nearest
/// to `wanted_x`, `wanted_y`, covering no display; null where there is
/// none.
fn nearestAgainst(boxes: []const Box, moved: usize, to: Set, wanted_x: i32, wanted_y: i32, near: i32) ?Box {
    const box = boxes[moved];
    var best: ?Box = null;
    var best_distance: i64 = 0;
    for (boxes, 0..) |other, index| {
        if (index == moved or to & bit(index) == 0) continue;
        for (sides) |side| {
            const placed = against(box, other, side, wanted_x, wanted_y, near);
            if (coversAny(boxes, moved, placed)) continue;
            const dx: i64 = placed.x - wanted_x;
            const dy: i64 = placed.y - wanted_y;
            const distance = dx * dx + dy * dy;
            if (best == null or distance < best_distance) {
                best = placed;
                best_distance = distance;
            }
        }
    }
    return best;
}

/// The displays `from` reaches across edges that meet, itself among them.
pub fn reached(boxes: []const Box, from: usize) Set {
    var set = bit(from);
    var grew = true;
    while (grew) {
        grew = false;
        for (boxes, 0..) |box, index| {
            if (set & bit(index) != 0) continue;
            for (boxes, 0..) |other, at| {
                if (set & bit(at) == 0 or !touch(box, other)) continue;
                set |= bit(index);
                grew = true;
                break;
            }
        }
    }
    return set;
}

/// The squared gap between `box` and the nearest display of `set`: 0
/// where it meets or covers one.
fn gapTo(boxes: []const Box, set: Set, box: Box) i64 {
    var nearest: ?i64 = null;
    for (boxes, 0..) |other, index| {
        if (set & bit(index) == 0) continue;
        const gap_x: i64 = @max(other.x - box.right(), box.x - other.right(), 0);
        const gap_y: i64 = @max(other.y - box.bottom(), box.y - other.bottom(), 0);
        const gap = gap_x * gap_x + gap_y * gap_y;
        if (nearest == null or gap < nearest.?) nearest = gap;
    }
    return nearest orelse 0;
}

/// Each display that covers another put against the others, nearest to
/// where it stands - the first stays.
fn untangle(boxes: []Box, first: usize, near: i32) void {
    for (boxes, 0..) |box, index| {
        if (index == first or !coversAny(boxes, index, box)) continue;
        const others = every(boxes.len) & ~bit(index);
        boxes[index] = nearestAgainst(boxes, index, others, box.x, box.y, near) orelse continue;
    }
}

/// Every display made to reach `first`: of those that do not, the one
/// nearest to those that do is put against them, nearest to where it
/// stands, until all do - or one has nowhere to go, which stays.
pub fn connect(boxes: []Box, first: usize, near: i32) void {
    while (true) {
        const set = reached(boxes, first);
        if (set == every(boxes.len)) return;
        var nearest: ?usize = null;
        var nearest_gap: i64 = 0;
        for (boxes, 0..) |box, index| {
            if (set & bit(index) != 0) continue;
            const gap = gapTo(boxes, set, box);
            if (nearest == null or gap < nearest_gap) {
                nearest = index;
                nearest_gap = gap;
            }
        }
        const index = nearest orelse return;
        const box = boxes[index];
        boxes[index] = nearestAgainst(boxes, index, set, box.x, box.y, near) orelse return;
    }
}

/// Every display moved alike, so that the first stands at 0,0.
pub fn normalize(boxes: []Box, first: usize) void {
    const dx = boxes[first].x;
    const dy = boxes[first].y;
    for (boxes) |*box| {
        box.x -= dx;
        box.y -= dy;
    }
}

/// `boxes[moved]` let go with its top left at `wanted_x`, `wanted_y`:
/// put flush against the display nearest, every display made to reach
/// the first, which then stands at 0,0, as the file says. `near` is how
/// far apart, in desk pixels, edges are put in line.
pub fn letGo(boxes: []Box, moved: usize, first: usize, wanted_x: i32, wanted_y: i32, near: i32) void {
    const others = every(boxes.len) & ~bit(moved);
    if (others == 0) {
        boxes[moved].x = 0;
        boxes[moved].y = 0;
        return;
    }
    if (nearestAgainst(boxes, moved, others, wanted_x, wanted_y, near)) |placed| boxes[moved] = placed;
    untangle(boxes, first, near);
    connect(boxes, first, near);
    normalize(boxes, first);
}

/// The displays that touch `boxes[index]`'s right edge (`side` `.right`)
/// or its bottom edge (`.below`), and those that touch theirs, on and on.
fn beyond(boxes: []const Box, index: usize, side: Side) Set {
    var set = bit(index);
    var grew = true;
    while (grew) {
        grew = false;
        for (boxes, 0..) |box, at| {
            if (set & bit(at) != 0) continue;
            for (boxes, 0..) |other, from| {
                if (set & bit(from) == 0) continue;
                const meets = switch (side) {
                    .right => box.x == other.right() and shared(box.y, box.height, other.y, other.height) > 0,
                    .below => box.y == other.bottom() and shared(box.x, box.width, other.x, other.width) > 0,
                    .left, .above => false,
                };
                if (!meets) continue;
                set |= bit(at);
                grew = true;
                break;
            }
        }
    }
    return set & ~bit(index);
}

/// `boxes[index]` made `width` by `height` - put in another mode - its
/// top left kept, those beyond its right and bottom edges moved with
/// them, as the file says; then untangled, connected and the first at
/// 0,0 as after `letGo`.
pub fn resize(boxes: []Box, index: usize, first: usize, width: i32, height: i32, near: i32) void {
    const right_of = beyond(boxes, index, .right);
    const below = beyond(boxes, index, .below);
    const dx = width - boxes[index].width;
    const dy = height - boxes[index].height;
    boxes[index].width = width;
    boxes[index].height = height;
    for (boxes, 0..) |*box, at| {
        if (right_of & bit(at) != 0) box.x += dx;
        if (below & bit(at) != 0) box.y += dy;
    }
    untangle(boxes, first, near);
    connect(boxes, first, near);
    normalize(boxes, first);
}

/// Where a display with no place of its own stands: right of the one of
/// `placed` that ends furthest right - the first of them where several
/// do - its top in line with that one's, so their edges meet; at 0,0
/// where none is placed. The desk puts a display whose settings line
/// names no place there, and the first display at 0,0.
pub fn beside(boxes: []const Box, placed: Set, width: i32, height: i32) Box {
    var right: ?i32 = null;
    var top: i32 = 0;
    for (boxes, 0..) |box, index| {
        if (placed & bit(index) == 0) continue;
        if (right != null and box.right() <= right.?) continue;
        right = box.right();
        top = box.y;
    }
    return .{ .x = right orelse 0, .y = top, .width = width, .height = height };
}

/// How the desk is drawn on the canvas: a desk pixel `x` is at
/// `offset_x + (x - origin_x) * num / den` on it, and down alike.
pub const Fit = struct {
    origin_x: i32 = 0,
    origin_y: i32 = 0,
    offset_x: i32 = 0,
    offset_y: i32 = 0,
    num: i64 = 1,
    den: i64 = 1,

    /// The boxes as large as they fit `width` by `height` with `margin`
    /// round them, in its middle.
    pub fn of(boxes: []const Box, width: i32, height: i32, margin: i32) Fit {
        if (boxes.len == 0) return .{};
        var min_x = boxes[0].x;
        var min_y = boxes[0].y;
        var max_x = boxes[0].right();
        var max_y = boxes[0].bottom();
        for (boxes[1..]) |box| {
            min_x = @min(min_x, box.x);
            min_y = @min(min_y, box.y);
            max_x = @max(max_x, box.right());
            max_y = @max(max_y, box.bottom());
        }
        const room_width: i64 = @max(width - 2 * margin, 1);
        const room_height: i64 = @max(height - 2 * margin, 1);
        const desk_width: i64 = @max(max_x - min_x, 1);
        const desk_height: i64 = @max(max_y - min_y, 1);
        var fit = Fit{ .origin_x = min_x, .origin_y = min_y };
        if (room_width * desk_height <= room_height * desk_width) {
            fit.num = room_width;
            fit.den = desk_width;
        } else {
            fit.num = room_height;
            fit.den = desk_height;
        }
        fit.offset_x = @divTrunc(width - fit.length(@intCast(desk_width)), 2);
        fit.offset_y = @divTrunc(height - fit.length(@intCast(desk_height)), 2);
        return fit;
    }

    /// A length on the desk, on the canvas.
    pub fn length(fit: Fit, desk: i32) i32 {
        return @intCast(@divFloor(@as(i64, desk) * fit.num, fit.den));
    }

    /// A length on the canvas, on the desk.
    pub fn deskLength(fit: Fit, canvas: i32) i32 {
        return @intCast(@divFloor(@as(i64, canvas) * fit.den, fit.num));
    }

    /// Where a desk pixel is across, and down, on the canvas.
    pub fn x(fit: Fit, desk_x: i32) i32 {
        return fit.offset_x + fit.length(desk_x - fit.origin_x);
    }

    pub fn y(fit: Fit, desk_y: i32) i32 {
        return fit.offset_y + fit.length(desk_y - fit.origin_y);
    }
};
