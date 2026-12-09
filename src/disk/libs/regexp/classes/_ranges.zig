// SPDX-License-Identifier: MIT
//! A set of characters as a list of points: sorted, each pair the first
//! character of a run and the one after its last, so that a character is
//! in the set when an odd number of points are at or below it. Two lists
//! are joined, intersected or subtracted by one walk over both that
//! keeps a point wherever being in the result changes; a list is
//! inverted by a point at 0 in front and one past every character at
//! the end. Runs left empty and runs that touch are merged after each.
//! The points are in a block of exec's, which grows by half again: a new
//! block and a copy.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;

/// The point after every character: where an inverted list ends.
pub const past_last: u32 = 0xFFFF_FFFF;

/// The one thing a list can run out of.
pub const Error = error{NoMemory};

/// How a list is put together with another.
pub const Op = enum {
    /// Every character in either.
    join,
    /// Every character in both.
    intersect,
    /// Every character in the first and not in the second.
    subtract,
};

/// A set of characters as runs. Empty as it is made; `free` gives its
/// block back.
pub const Ranges = struct {
    points: ?[*]u32 = null,
    /// The points in use: even, but while a run is being added.
    len: u32 = 0,
    /// The points the block holds.
    size: u32 = 0,

    /// The points, first of a run and the one after its last in turn.
    pub fn slice(ranges: *const Ranges) []const u32 {
        const points = ranges.points orelse return &.{};
        return points[0..ranges.len];
    }

    /// The block given back; the list is empty again.
    pub fn free(ranges: *Ranges, sys: *ExecBase) void {
        sys.FreeVec(ranges.points);
        ranges.* = .{};
    }

    /// Whether `char` is in the set.
    pub fn contains(ranges: *const Ranges, char: u32) bool {
        const points = ranges.slice();
        var low: usize = 0;
        var high: usize = points.len;
        // The number of points at or below `char` is `low` at the end.
        while (low < high) {
            const middle = low + (high - low) / 2;
            if (points[middle] <= char) low = middle + 1 else high = middle;
        }
        return low & 1 != 0;
    }

    /// Room for `wanted` points.
    fn reserve(ranges: *Ranges, sys: *ExecBase, wanted: u32) Error!void {
        if (wanted <= ranges.size) return;
        const size = @max(wanted, ranges.size + ranges.size / 2);
        const block: [*]u32 = @ptrCast(@alignCast(sys.AllocVec(@as(usize, size) * @sizeOf(u32), exec.MEMF_ANY) orelse return error.NoMemory));
        if (ranges.points) |old| {
            @memcpy(block[0..ranges.len], old[0..ranges.len]);
            sys.FreeVec(old);
        }
        ranges.points = block;
        ranges.size = size;
    }

    /// A point after the last.
    pub fn addPoint(ranges: *Ranges, sys: *ExecBase, point: u32) Error!void {
        try ranges.reserve(sys, ranges.len + 1);
        ranges.points.?[ranges.len] = point;
        ranges.len += 1;
    }

    /// The run from `first` up to `past`, not with it, after the last.
    pub fn addRun(ranges: *Ranges, sys: *ExecBase, first: u32, past: u32) Error!void {
        try ranges.reserve(sys, ranges.len + 2);
        const points = ranges.points.?;
        points[ranges.len] = first;
        points[ranges.len + 1] = past;
        ranges.len += 2;
    }

    /// The characters from `first` to `last`, both in, joined wherever
    /// they fall.
    pub fn joinRun(ranges: *Ranges, sys: *ExecBase, first: u32, last: u32) Error!void {
        const run = [2]u32{ first, last + 1 };
        try ranges.apply(sys, &run, .join);
    }

    /// Ranges `{ first, last }`, both in, as unicode.library writes them -
    /// sorted, none touching another - after the last.
    pub fn addPairs(ranges: *Ranges, sys: *ExecBase, pairs: []const [2]u32) Error!void {
        try ranges.reserve(sys, ranges.len + @as(u32, @intCast(pairs.len)) * 2);
        for (pairs) |pair| try ranges.addRun(sys, pair[0], pair[1] + 1);
    }

    /// The runs as `{ first, last }` pairs, `len / 2` of them.
    pub fn toPairs(ranges: *const Ranges, into: [*][2]u32) void {
        const points = ranges.slice();
        var index: usize = 0;
        while (index + 1 < points.len) : (index += 2) {
            into[index / 2] = .{ points[index], points[index + 1] - 1 };
        }
    }

    /// The same set in a block of its own.
    pub fn copy(ranges: *const Ranges, sys: *ExecBase) Error!Ranges {
        var result: Ranges = .{};
        if (ranges.len == 0) return result;
        try result.reserve(sys, ranges.len);
        @memcpy(result.points.?[0..ranges.len], ranges.slice());
        result.len = ranges.len;
        return result;
    }

    /// The list made what `op` makes of it and `other`'s points. On
    /// failure it is as it was.
    pub fn apply(ranges: *Ranges, sys: *ExecBase, other: []const u32, op: Op) Error!void {
        var result: Ranges = .{};
        errdefer result.free(sys);
        try result.combine(sys, ranges.slice(), other, op);
        ranges.free(sys);
        ranges.* = result;
    }

    /// `first` and `second` put together by `op`, written into the list,
    /// which is empty.
    fn combine(into: *Ranges, sys: *ExecBase, first: []const u32, second: []const u32, op: Op) Error!void {
        var first_at: usize = 0;
        var second_at: usize = 0;
        while (true) {
            // The next point of either, in order; one both have is taken
            // from both.
            var point: u32 = undefined;
            if (first_at < first.len and second_at < second.len) {
                if (first[first_at] < second[second_at]) {
                    point = first[first_at];
                    first_at += 1;
                } else if (first[first_at] == second[second_at]) {
                    point = first[first_at];
                    first_at += 1;
                    second_at += 1;
                } else {
                    point = second[second_at];
                    second_at += 1;
                }
            } else if (first_at < first.len) {
                point = first[first_at];
                first_at += 1;
            } else if (second_at < second.len) {
                point = second[second_at];
                second_at += 1;
            } else break;
            // After an odd number of its points, a list is in a run.
            const in_first = first_at & 1 != 0;
            const in_second = second_at & 1 != 0;
            const in_result = switch (op) {
                .join => in_first or in_second,
                .intersect => in_first and in_second,
                .subtract => in_first and !in_second,
            };
            if (in_result != (into.len & 1 != 0)) try into.addPoint(sys, point);
        }
        into.compress();
    }

    /// Every character not in the set in it, and every one in it out.
    pub fn invert(ranges: *Ranges, sys: *ExecBase) Error!void {
        const len = ranges.len;
        try ranges.reserve(sys, len + 2);
        const points = ranges.points.?;
        var index = len;
        while (index > 0) : (index -= 1) points[index] = points[index - 1];
        points[0] = 0;
        points[len + 1] = past_last;
        ranges.len = len + 2;
        ranges.compress();
    }

    /// Empty runs taken out, and runs where one ends as the next starts
    /// made one.
    fn compress(ranges: *Ranges) void {
        const points = ranges.points orelse return;
        const len = ranges.len;
        var read: u32 = 0;
        var kept: u32 = 0;
        while (read + 1 < len) {
            if (points[read] == points[read + 1]) {
                read += 2;
                continue;
            }
            var last = read;
            while (last + 3 < len and points[last + 1] == points[last + 2]) last += 2;
            points[kept] = points[read];
            points[kept + 1] = points[last + 1];
            kept += 2;
            read = last + 2;
        }
        ranges.len = kept;
    }
};
