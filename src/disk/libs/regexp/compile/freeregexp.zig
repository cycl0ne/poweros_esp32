// SPDX-License-Identifier: MIT
//! FreeRegExp: a compiled pattern given back.

const sdk = @import("sdk");
const regexp = sdk.regexp;
const RegExpBase = @import("../regexp_base.zig").RegExpBase;

/// Gives a compiled pattern back.
///
/// SYNOPSIS:
/// ```zig
/// fn FreeRegExp(base: *RegExpBase, re: ?*regexp.RegExp) void
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `re`: what `CompileRegExp` made, or null.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The pattern's block goes back to exec. Null does nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The pattern is gone: no match may be running with it, nor start.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CompileRegExp`
///
/// EXAMPLES:
/// ```zig
/// const re = rb.CompileRegExp(pattern.ptr, pattern.len, 0, null) orelse return;
/// defer rb.FreeRegExp(re);
/// ```
pub fn FreeRegExp(base: *RegExpBase, re: ?*regexp.RegExp) void {
    base.sys_base.FreeVec(re);
}
