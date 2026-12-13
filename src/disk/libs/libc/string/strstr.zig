// SPDX-License-Identifier: MIT
//! strstr: the first place `part` stands in a string.
//!
//! The search is the two-way one of Crochemore and Perrin ("Two-way
//! string-matching", 1991): the part is cut in two at a place its own
//! build gives, its right half compared forwards and its left half
//! backwards, and what a failed comparison has shown says how far the
//! part may be moved on. It takes time in proportion to the two lengths
//! whatever the bytes are - a part of a thousand `a` in a text of a
//! million does not cost their product - and no memory beyond a few
//! numbers.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Finds the first place `part` stands in a string.
///
/// SYNOPSIS:
/// ```zig
/// fn strstr(base: *LibCBase, text: [*:0]const u8, part: [*:0]const u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -128.
///
/// INPUTS:
/// - `text`: the string looked through.
/// - `part`: the string looked for.
///
/// RESULT:
/// The first place in `text` where the bytes of `part` stand one after
/// the other: a string itself, the rest of `text` from there. `text`
/// itself for an empty `part`. Null when `part` is nowhere in it.
///
/// BEHAVIOR:
/// Bytes are compared as they are, capitals and all; neither NUL takes
/// part. A UTF-8 character is found whole, as UTF-8 never has one
/// character's bytes begin inside another's. The time taken grows with
/// the length of `text` and of `part` added, never with their product.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The result is not `const` though the string is, as C has it.
///
/// SEE ALSO:
/// `strchr`, `strpbrk`, `strncmp`
pub fn strstr(_: *LibCBase, text: [*:0]const u8, part: [*:0]const u8) callconv(.c) ?[*:0]u8 {
    if (part[0] == 0) return @constCast(text);
    // Nothing before the first place of the part's first byte can be
    // where it stands, and a text without that byte holds no part.
    var from = text;
    while (from[0] != part[0]) : (from += 1) {
        if (from[0] == 0) return null;
    }
    const part_length = _bytes.lengthOf(part);
    if (part_length == 1) return @constCast(from);
    const length = _bytes.lengthOf(from);
    if (length < part_length) return null;
    const at = find(from[0..length], part[0..part_length]) orelse return null;
    return @constCast(from + at);
}

/// Where a part's maximal suffix begins, and that suffix's period.
const Suffix = struct { start: usize, period: usize };

/// The suffix of `part` that stands last of all its suffixes in the
/// order of bytes, or in that order turned round (`reversed`).
fn maximalSuffix(part: []const u8, comptime reversed: bool) Suffix {
    var start: usize = 0;
    var candidate: usize = 0;
    var matched: usize = 1;
    var period: usize = 1;
    while (candidate + matched < part.len) {
        const a = part[candidate + matched];
        const b = part[start + matched - 1];
        if (if (reversed) a > b else a < b) {
            candidate += matched;
            matched = 1;
            period = candidate + 1 - start;
        } else if (a == b) {
            if (matched != period) {
                matched += 1;
            } else {
                candidate += period;
                matched = 1;
            }
        } else {
            start = candidate + 1;
            candidate = start;
            matched = 1;
            period = 1;
        }
    }
    return .{ .start = start, .period = period };
}

/// The first place `part` stands in `text`; null for none. `part` has
/// two bytes at least and `text` is no shorter than it.
pub fn find(text: []const u8, part: []const u8) ?usize {
    const ordered = maximalSuffix(part, false);
    const turned = maximalSuffix(part, true);
    // Where the part is cut: `left` bytes before the cut.
    const cut = if (ordered.start > turned.start) ordered else turned;
    const left = cut.start;
    const last = text.len - part.len;
    var at: usize = 0;

    if (same(part[0..left], part[cut.period..][0..left])) {
        // The whole part repeats with `cut.period`. After a move by that
        // period its first `known` bytes are known to match already.
        var known: usize = 0;
        while (at <= last) {
            var i = @max(left, known);
            while (i < part.len and part[i] == text[at + i]) i += 1;
            if (i < part.len) {
                at += i - left + 1;
                known = 0;
                continue;
            }
            i = left;
            while (i > known and part[i - 1] == text[at + i - 1]) i -= 1;
            if (i <= known) return at;
            at += cut.period;
            known = part.len - cut.period;
        }
        return null;
    }

    // The halves share no period: a failure in the left half moves the
    // part on by more than the longer half.
    const step = @max(left, part.len - left) + 1;
    while (at <= last) {
        var i = left;
        while (i < part.len and part[i] == text[at + i]) i += 1;
        if (i < part.len) {
            at += i - left + 1;
            continue;
        }
        i = left;
        while (i > 0 and part[i - 1] == text[at + i - 1]) i -= 1;
        if (i == 0) return at;
        at += step;
    }
    return null;
}

fn same(a: []const u8, b: []const u8) bool {
    for (a, b) |x, y| {
        if (x != y) return false;
    }
    return true;
}
