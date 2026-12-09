// SPDX-License-Identifier: MIT
//! The case a match without care for it compares by. With `u` or `v` a
//! character stands for its simple case folding; without, for its upper
//! case where that is one character and does not go from above ASCII
//! into it. A text's character is mapped when it is read; a class's
//! members are mapped once, when it is compiled, so that it holds what
//! the text's characters are mapped to. A set of runs is mapped as a
//! whole by unicode.library's FoldCharSet, and character by character
//! where the ROM has no sets.

const sdk = @import("sdk");
const exec = sdk.exec;
const unicode = sdk.unicode;
const ExecBase = sdk.interface.exec.ExecBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _ranges = @import("_ranges.zig");
const Ranges = _ranges.Ranges;
const Error = _ranges.Error;

/// The last character Unicode has; above it nothing has a case.
const last_char: u32 = 0x10FFFF;

/// What `char` stands for: by the simple case folding where `unicode`,
/// else by the upper case that is one character and does not go from
/// above ASCII into it.
pub fn canonical(ub: *UnicodeBase, char: u32, unicode_rule: bool) u32 {
    // ASCII by both rules: only the letters move, down or up.
    if (char < 0x80) {
        if (unicode_rule) return if (char >= 'A' and char <= 'Z') char + 32 else char;
        return if (char >= 'a' and char <= 'z') char - 32 else char;
    }
    if (char > last_char) return char;
    if (unicode_rule) return ub.FoldChar(char);
    var upper: [3]u32 = undefined;
    if (ub.FullCase(char, unicode.UNICODE_UPPER, &upper) != 1) return char;
    if (char >= 0x80 and upper[0] < 0x80) return char;
    return upper[0];
}

/// The set made what its members stand for: each that moves replaced by
/// the character it moves to.
pub fn mapRanges(ranges: *Ranges, sys: *ExecBase, ub: *UnicodeBase, unicode_rule: bool) Error!void {
    const count = ranges.len / 2;
    if (count == 0) return;
    const pairs: [*][2]u32 = @ptrCast(@alignCast(sys.AllocVec(@as(usize, count) * @sizeOf([2]u32), exec.MEMF_ANY) orelse return error.NoMemory));
    defer sys.FreeVec(pairs);
    ranges.toPairs(pairs);
    const how = if (unicode_rule) unicode.CHARSET_FOLD else unicode.CHARSET_UPPER;
    const needed = ub.FoldCharSet(pairs, count, how, null, 0);
    if (needed == unicode.CHARSET_ABSENT) return mapByCharacter(ranges, sys, ub, unicode_rule);
    if (needed >= unicode.CHARSET_NOMEMORY) return error.NoMemory;
    var result: Ranges = .{};
    errdefer result.free(sys);
    if (needed != 0) {
        const image: [*][2]u32 = @ptrCast(@alignCast(sys.AllocVec(@as(usize, needed) * @sizeOf([2]u32), exec.MEMF_ANY) orelse return error.NoMemory));
        defer sys.FreeVec(image);
        const written = ub.FoldCharSet(pairs, count, how, image, needed);
        if (written != needed) return error.NoMemory;
        try result.addPairs(sys, image[0..needed]);
    }
    ranges.free(sys);
    ranges.* = result;
}

/// The highest character either rule moves; above it every character
/// stands for itself. The host tests hold it against unicode.library.
pub const last_moved: u32 = 0x1E943;

/// `mapRanges` one character at a time, for a ROM without sets: the
/// members that stay are kept as runs, and what those that move are
/// moved to is gathered, sorted and joined to them.
pub fn mapByCharacter(ranges: *Ranges, sys: *ExecBase, ub: *UnicodeBase, unicode_rule: bool) Error!void {
    var result: Ranges = .{};
    errdefer result.free(sys);
    // The characters moved to, one point each, in the order met.
    var images: Ranges = .{};
    defer images.free(sys);
    const points = ranges.slice();
    var index: usize = 0;
    while (index + 1 < points.len) : (index += 2) {
        const first = points[index];
        const past = points[index + 1];
        var kept_from = first;
        var char = first;
        const moving_past = @min(past, last_moved + 1);
        while (char < moving_past) : (char += 1) {
            const image = canonical(ub, char, unicode_rule);
            if (image == char) continue;
            if (char > kept_from) try result.addRun(sys, kept_from, char);
            try images.addPoint(sys, image);
            kept_from = char + 1;
        }
        if (past > kept_from) try result.addRun(sys, kept_from, past);
    }
    if (images.len != 0) {
        const moved = images.points.?[0..images.len];
        sort(moved);
        var runs: Ranges = .{};
        defer runs.free(sys);
        var at: usize = 0;
        while (at < moved.len) {
            const start = moved[at];
            var last = start;
            at += 1;
            while (at < moved.len and moved[at] <= last + 1) : (at += 1) last = moved[at];
            try runs.addRun(sys, start, last + 1);
        }
        try result.apply(sys, runs.slice(), .join);
    }
    ranges.free(sys);
    ranges.* = result;
}

/// `values` in rising order: a shell sort, with Ciura's gaps.
fn sort(values: []u32) void {
    const gaps = [_]usize{ 701, 301, 132, 57, 23, 10, 4, 1 };
    for (gaps) |gap| {
        var index = gap;
        while (index < values.len) : (index += 1) {
            const value = values[index];
            var place = index;
            while (place >= gap and values[place - gap] > value) : (place -= gap) values[place] = values[place - gap];
            values[place] = value;
        }
    }
}
