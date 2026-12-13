// SPDX-License-Identifier: MIT
//! wcsrtombs: a wide string made a multibyte one, `count` bytes at most
//! and no character in part, and `from` told where it stopped; the bytes
//! stored, or (size_t)-1 with errno EILSEQ.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Makes a wide string a multibyte one, and says where it stopped.
///
/// SYNOPSIS:
/// ```zig
/// fn wcsrtombs(base: *LibCBase, to: ?[*]u8, from: *?[*:0]const libc.wchar_t, count: usize, state: ?*libc.mbstate_t) usize
/// ```
///
/// SINCE: 1.1. LVO -1296.
///
/// INPUTS:
/// - `to`: where the bytes go: room for `count`. Null to have them
///   counted only; `from` is then left as it is.
/// - `from`: where the wide string is, and - when `to` is not null - told
///   where the conversion stopped: null after the NUL, which was stored;
///   else the first character not stored.
/// - `count`: the most bytes stored; not looked at when `to` is null.
/// - `state`: a conversion state, or null: UTF-8 is written without one,
///   and it is not looked at.
///
/// RESULT:
/// How many bytes were stored, the NUL not counted; with a null `to`, the
/// bytes the string takes. `(size_t)-1` with errno EILSEQ for a number
/// that is no character.
///
/// BEHAVIOR:
/// `wcstombs` that can be gone on with. A character is written whole or
/// not at all: one that `count` would cut ends the call before it, and
/// `from` points at it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcstombs`, `mbsrtowcs`, `wcrtomb`
pub fn wcsrtombs(base: *LibCBase, to: ?[*]u8, from: *?[*:0]const libc.wchar_t, count: usize, state: ?*libc.mbstate_t) callconv(.c) usize {
    _ = state;
    return _wide.toBytes(base, to, from, count);
}
