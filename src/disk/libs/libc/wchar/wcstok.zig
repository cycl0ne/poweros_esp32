// SPDX-License-Identifier: MIT
//! wcstok: the next token of a wide string cut at `separators`, the place
//! kept in `state`; null when there are no more.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Cuts the next token off a wide string, the place kept by the caller.
///
/// SYNOPSIS:
/// ```zig
/// fn wcstok(base: *LibCBase, text: ?[*:0]libc.wchar_t, separators: [*:0]const libc.wchar_t, state: *?[*:0]libc.wchar_t) ?[*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1356.
///
/// INPUTS:
/// - `text`: the wide string to cut, for its first token; null to go on
///   with the string of the call before.
/// - `separators`: the characters that stand between tokens. They may
///   differ from call to call.
/// - `state`: where the place is kept between calls: the caller's own.
///
/// RESULT:
/// The token, a wide string; null when the string has no more.
///
/// BEHAVIOR:
/// `strtok_r` for wide strings - C's `wcstok` has had the third argument
/// from the start. Separators in front of a token are passed over, the
/// token ends at the next separator, which is made a NUL, and `state` is
/// told where to go on. A string of separators alone has no token.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The token is a part of the caller's own string, which is written into.
///
/// NOTES:
/// The set is looked through for each character of the text: the time
/// grows with the product of the two lengths.
///
/// SEE ALSO:
/// `wcsspn`, `wcscspn`, `strtok_r`
pub fn wcstok(_: *LibCBase, text: ?[*:0]libc.wchar_t, separators: [*:0]const libc.wchar_t, state: *?[*:0]libc.wchar_t) callconv(.c) ?[*:0]libc.wchar_t {
    var at: [*:0]libc.wchar_t = text orelse state.* orelse return null;
    while (at[0] != 0 and has(separators, at[0])) at += 1;
    if (at[0] == 0) {
        state.* = null;
        return null;
    }
    const token = at;
    while (at[0] != 0 and !has(separators, at[0])) at += 1;
    if (at[0] == 0) {
        state.* = null;
    } else {
        at[0] = 0;
        state.* = at + 1;
    }
    return token;
}

/// Whether `character` is one of a set's.
fn has(set: [*:0]const libc.wchar_t, character: libc.wchar_t) bool {
    var at: usize = 0;
    while (set[at] != 0) : (at += 1) {
        if (set[at] == character) return true;
    }
    return false;
}
