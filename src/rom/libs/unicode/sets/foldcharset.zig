// SPDX-License-Identifier: MPL-2.0
//! FoldCharSet: a set's image under the simple case folding or the
//! upper case.
//!
//! The members of the set the case runs move are found by walking the
//! runs, about 1 500 characters, each looked for in the set by halves;
//! they and the characters they move to are sorted into a block of
//! their own, then the set without the first is merged with the second.

const sdk = @import("sdk");
const exec = sdk.exec;
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("_sets.zig");

/// A set's image under the simple case folding or the upper case, as
/// ranges.
///
/// SYNOPSIS:
/// ```zig
/// fn FoldCharSet(ub: *UnicodeBase, set: [*]const [2]u32, count: u32, how: u32, into: ?[*][2]u32, capacity: u32) u32
/// ```
///
/// SINCE: 1.2. LVO -112.
///
/// INPUTS:
/// - `set`: ranges `{ first, last }`, both in, sorted, none overlapping
///   another - as `GetCharSet` writes them.
/// - `count`: how many ranges `set` is.
/// - `how`: `CHARSET_FOLD`, the simple case folding (CaseFolding.txt's
///   C and S lines); `CHARSET_UPPER`, the simple upper case where the
///   full one is that one character too, and never from above ASCII
///   into it.
/// - `into`: where the ranges go; null to count them. Not `set`, nor
///   any part of it.
/// - `capacity`: how many ranges `into` holds.
///
/// RESULT:
/// How many ranges the image is, all of them written when `capacity` is
/// that many or more, the first `capacity` of them when it is fewer;
/// `CHARSET_UNKNOWN` for a `how` that is neither, `CHARSET_NOMEMORY`
/// when there was no memory to work in, `CHARSET_ABSENT` where the ROM
/// has no sets.
///
/// BEHAVIOR:
/// The image is what each member of the set is mapped to: a member the
/// mapping leaves as it is stays, one it moves is the character it
/// moves to instead. A text's character, mapped the same way, is in
/// the image when some member of the set is that character mapped - a
/// match that ignores case. The ranges are sorted, and none overlaps or
/// touches another.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no - it allocates.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// A block of up to 12 KB is allocated and freed before it returns;
/// `into` is the caller's.
///
/// NOTES:
/// `CHARSET_FOLD` is the regular expressions' case without care when
/// they read Unicode, `CHARSET_UPPER` when they read code units alone.
/// The sets are in the ROM of the 64-bit machines only.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetCharSet`, `FoldChar`, `UpperChar`
///
/// EXAMPLES:
/// ```zig
/// // [A-Z] without care for case: a-z, which `K` (U+212A) and `ſ` fold into too.
/// const letters = [_][2]u32{.{ 'A', 'Z' }};
/// var folded: [8][2]u32 = undefined;
/// const count = ub.FoldCharSet(&letters, 1, sdk.unicode.CHARSET_FOLD, &folded, folded.len);
/// ```
pub fn FoldCharSet(ub: *UnicodeBase, set: [*]const [2]u32, count: u32, how: u32, into: ?[*][2]u32, capacity: u32) u32 {
    if (!unicode_base.property_tables) return unicode.CHARSET_ABSENT;
    const runs = switch (how) {
        unicode.CHARSET_FOLD => sets.fold_runs,
        unicode.CHARSET_UPPER => sets.upper_runs,
        else => return unicode.CHARSET_UNKNOWN,
    };
    const ranges_in = set[0..count];
    var ranges: sets.Ranges = .{ .into = into, .capacity = capacity };
    const moved = movedMembers(runs, ranges_in, null, null);
    if (moved == 0) {
        for (ranges_in) |range| ranges.add(range[0], range[1]);
        return ranges.end();
    }
    const sys = ub.sys_base;
    const block: [*]u32 = @ptrCast(@alignCast(sys.AllocVec(moved * 2 * @sizeOf(u32), exec.MEMF_ANY) orelse return unicode.CHARSET_NOMEMORY));
    defer sys.FreeVec(block);
    const removed = block[0..moved];
    const images = block[moved..][0..moved];
    _ = movedMembers(runs, ranges_in, removed, images);
    sets.sort(removed);
    sets.sort(images);

    // The set without what moved, the characters moved to between.
    var removed_at: usize = 0;
    var image_at: usize = 0;
    for (ranges_in) |range| {
        var first = range[0];
        while (removed_at < moved and removed[removed_at] <= range[1]) : (removed_at += 1) {
            const member = removed[removed_at];
            if (member > first) addPiece(&ranges, images, &image_at, first, member - 1);
            first = member + 1;
        }
        if (first <= range[1]) addPiece(&ranges, images, &image_at, first, range[1]);
    }
    while (image_at < moved) : (image_at += 1) ranges.add(images[image_at], images[image_at]);
    return ranges.end();
}

/// The members of `set` the runs move, how many; with `removed` and
/// `images`, each and the character it moves to are written there.
fn movedMembers(runs: []const sets.Run, set: []const [2]u32, removed: ?[]u32, images: ?[]u32) usize {
    if (set.len == 0) return 0;
    const lowest = set[0][0];
    const highest = set[set.len - 1][1];
    var found: usize = 0;
    for (runs) |run| {
        const stride: u32 = run.stride;
        const last = run.first + (@as(u32, run.count) - 1) * stride;
        if (last < lowest or run.first > highest) continue;
        var member: u32 = run.first;
        for (0..run.count) |_| {
            if (sets.inSet(set, member)) {
                if (removed) |into| {
                    into[found] = member;
                    images.?[found] = @intCast(@as(i64, member) + run.delta);
                }
                found += 1;
            }
            member += stride;
        }
    }
    return found;
}

/// A piece of the set, after every character moved to that comes before
/// it.
fn addPiece(ranges: *sets.Ranges, images: []const u32, image_at: *usize, first: u32, last: u32) void {
    while (image_at.* < images.len and images[image_at.*] < first) : (image_at.* += 1) {
        ranges.add(images[image_at.*], images[image_at.*]);
    }
    ranges.add(first, last);
}
