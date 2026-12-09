// SPDX-License-Identifier: MIT
//! FindRegExpGroup: the group a name names.

const sdk = @import("sdk");
const regexp = sdk.regexp;
const RegExpBase = @import("../regexp_base.zig").RegExpBase;
const _groups = @import("_groups.zig");

/// Finds the group a name names.
///
/// SYNOPSIS:
/// ```zig
/// fn FindRegExpGroup(base: *RegExpBase, re: *const regexp.RegExp, name: [*:0]const u8, captures: ?[*]const regexp.Capture) i32
/// ```
///
/// SINCE: 1.1. LVO -44.
///
/// INPUTS:
/// - `re`: a compiled pattern.
/// - `name`: the group's name, UTF-8, as `(?<name>...)` gave it.
/// - `captures`: a match's groups, as `MatchRegExp` filled them in; null
///   for none.
///
/// RESULT:
/// The group's index, from 1; -1 when no group has the name.
///
/// BEHAVIOR:
/// Groups in different alternatives may share a name, and at most one
/// of them takes part in a match. With `captures` the call answers the
/// one that took part; without, or where none did, the first group so
/// called.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the pattern only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is kept.
///
/// NOTES:
/// The names are compared byte for byte.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetRegExpGroupName`, `MatchRegExp`, `CountRegExpGroups`
///
/// EXAMPLES:
/// ```zig
/// if (rb.MatchRegExp(re, text.ptr, text.len, 0, &groups, 0) == 1) {
///     const year = rb.FindRegExpGroup(re, "year", &groups);
///     if (year > 0 and groups[@intCast(year)].start != regexp.REGEXP_UNSET) {
///         const digits = text[groups[@intCast(year)].start..groups[@intCast(year)].end];
///         _ = digits;
///     }
/// }
/// ```
pub fn FindRegExpGroup(_: *RegExpBase, re: *const regexp.RegExp, name: [*:0]const u8, captures: ?[*]const regexp.Capture) i32 {
    var first: i32 = -1;
    const count = _groups.countOf(re);
    var index: u32 = 1;
    while (index < count) : (index += 1) {
        const group_name = _groups.nameOf(re, index) orelse continue;
        if (!same(group_name, name)) continue;
        const list = captures orelse return @intCast(index);
        if (list[index].start != regexp.REGEXP_UNSET) return @intCast(index);
        if (first < 0) first = @intCast(index);
    }
    return first;
}

fn same(left: [*:0]const u8, right: [*:0]const u8) bool {
    var at: usize = 0;
    while (left[at] == right[at]) : (at += 1) {
        if (left[at] == 0) return true;
    }
    return false;
}
