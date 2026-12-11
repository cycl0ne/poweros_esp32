// SPDX-License-Identifier: MIT
//! strtok_r: the next token of a string cut at `separators`, the place
//! kept in `state`.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Cuts the next token off a string at `separators`, the place kept in
/// `state`.
///
/// SYNOPSIS:
/// ```zig
/// fn strtok_r(base: *LibCBase, text: ?[*:0]u8, separators: [*:0]const u8, state: *?[*:0]u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -112.
///
/// INPUTS:
/// - `text`: the string to cut, on the first call; null on every call
///   after it, to go on where `state` says.
/// - `separators`: the bytes that stand between tokens, as a string in
///   any order. It may be another on every call.
/// - `state`: the caller's own pointer, which keeps the place between
///   calls. Its content does not matter on a call with a `text`.
///
/// RESULT:
/// The next token: a string of one byte or more, none of them a
/// separator, standing in `text`'s own memory. Null when only separators
/// are left, or nothing.
///
/// BEHAVIOR:
/// Separators in front of the token are passed over, so several in a row
/// count as one and no token is empty. The token runs to the next
/// separator, which is overwritten with a NUL: the string is changed,
/// and must be one that may be. `state` is set behind that NUL, or at
/// the string's own NUL when the token was the last; after a null it
/// stays at the string's end, and every further call answers null.
/// A call with a null `text` and a null in `state` answers null.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads its inputs and writes into the string.
/// - Locks: none; the place is the caller's, so two strings may be cut
///   in turns, and one in two tasks each with a `state` of its own.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The tokens are parts of the caller's string, not copies: they go when
/// it goes.
///
/// SEE ALSO:
/// `strspn`, `strcspn`, `strpbrk`
pub fn strtok_r(_: *LibCBase, text: ?[*:0]u8, separators: [*:0]const u8, state: *?[*:0]u8) callconv(.c) ?[*:0]u8 {
    var token = text orelse state.* orelse return null;
    const between = _bytes.Set.of(separators);
    // The NUL is in no set: it ends both loops.
    while (between.has(token[0])) token += 1;
    if (token[0] == 0) {
        state.* = token;
        return null;
    }
    var end = token + 1;
    while (end[0] != 0 and !between.has(end[0])) end += 1;
    if (end[0] == 0) {
        state.* = end;
    } else {
        end[0] = 0;
        state.* = end + 1;
    }
    return token;
}
