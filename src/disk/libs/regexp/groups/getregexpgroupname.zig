// SPDX-License-Identifier: MIT
//! GetRegExpGroupName: a group's name.

const sdk = @import("sdk");
const regexp = sdk.regexp;
const RegExpBase = @import("../regexp_base.zig").RegExpBase;
const _groups = @import("_groups.zig");

/// Gives a group's name.
///
/// SYNOPSIS:
/// ```zig
/// fn GetRegExpGroupName(base: *RegExpBase, re: *const regexp.RegExp, index: u32) ?[*:0]const u8
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `re`: a compiled pattern.
/// - `index`: the group, from 1; 0 is the whole match.
///
/// RESULT:
/// The name, UTF-8 with a NUL after it, as `(?<name>...)` gave it, its
/// `\u` escapes undone; null for a group without a name, for the whole
/// match, and past the last group.
///
/// BEHAVIOR:
/// The names follow the pattern's program, in the order of the groups.
/// Two groups may have one name where they are in different
/// alternatives.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the pattern only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The name is the pattern's, there until `FreeRegExp`.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CountRegExpGroups`, `CompileRegExp`
///
/// EXAMPLES:
/// ```zig
/// var index: u32 = 1;
/// while (index < rb.CountRegExpGroups(re)) : (index += 1) {
///     if (rb.GetRegExpGroupName(re, index)) |name| _ = dos.Printf(dl, "%lu: %s\n", .{ @as(u64, index), name });
/// }
/// ```
pub fn GetRegExpGroupName(_: *RegExpBase, re: *const regexp.RegExp, index: u32) ?[*:0]const u8 {
    return _groups.nameOf(re, index);
}
