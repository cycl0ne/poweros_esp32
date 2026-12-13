// SPDX-License-Identifier: MIT
//! strtok: the next token of a string, the place kept in the opener's
//! base.

const LibCBase = @import("../libc_base.zig").LibCBase;
const strtok_r = @import("strtok_r.zig").strtok_r;

/// Cuts the next token off a string, the place kept for the opener.
///
/// SYNOPSIS:
/// ```zig
/// fn strtok(base: *LibCBase, text: ?[*:0]u8, separators: [*:0]const u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -156.
///
/// INPUTS:
/// - `text`: the string to cut, for its first token; null to go on with
///   the string of the call before.
/// - `separators`: the bytes that stand between tokens. They may differ
///   from call to call.
///
/// RESULT:
/// The token, or null when the string has no more.
///
/// BEHAVIOR:
/// `strtok_r` with a place of the opener's own, kept in its base: what C
/// keeps in a hidden static. The string is written into - a NUL is put
/// behind each token.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the place is one for the whole opener.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The token is a part of the caller's own string.
///
/// NOTES:
/// One place for an opener: two strings cannot be cut in turns, and a
/// library of Zig's that carries C code shares it among all its callers.
/// `strtok_r` has neither limit.
///
/// SEE ALSO:
/// `strtok_r`, `strspn`, `strcspn`
pub fn strtok(base: *LibCBase, text: ?[*:0]u8, separators: [*:0]const u8) callconv(.c) ?[*:0]u8 {
    return strtok_r(base, text, separators, &base.token);
}
