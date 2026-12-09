// SPDX-License-Identifier: MIT
//! CountRegExpGroups: how many groups a compiled pattern has.

const sdk = @import("sdk");
const regexp = sdk.regexp;
const RegExpBase = @import("../regexp_base.zig").RegExpBase;
const _groups = @import("_groups.zig");

/// Tells how many groups a pattern has, the whole match counted.
///
/// SYNOPSIS:
/// ```zig
/// fn CountRegExpGroups(base: *RegExpBase, re: *const regexp.RegExp) u32
/// ```
///
/// SINCE: 1.0. LVO -28.
///
/// INPUTS:
/// - `re`: a compiled pattern.
///
/// RESULT:
/// The groups, 1 to 255: the whole match, group 0, and each `(...)` and
/// `(?<name>...)` of the pattern, numbered by their `(` from the left.
///
/// BEHAVIOR:
/// Read from the pattern's header.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the pattern only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing changes hands.
///
/// NOTES:
/// It is the number of `Capture`s a match fills in.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetRegExpGroupName`, `CompileRegExp`
///
/// EXAMPLES:
/// ```zig
/// const groups = rb.CountRegExpGroups(re); // 3 for "(a)(?<b>b)"
/// ```
pub fn CountRegExpGroups(_: *RegExpBase, re: *const regexp.RegExp) u32 {
    return _groups.countOf(re);
}
