// SPDX-License-Identifier: MIT
//! wcstombs: a wide string made a multibyte one, `count` bytes at most
//! and no character in part; the bytes stored without the NUL, or
//! (size_t)-1 with errno EILSEQ. A null `to` only counts.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Makes a wide string a multibyte one.
///
/// SYNOPSIS:
/// ```zig
/// fn wcstombs(base: *LibCBase, to: ?[*]u8, from: [*:0]const libc.wchar_t, count: usize) usize
/// ```
///
/// SINCE: 1.1. LVO -1264.
///
/// INPUTS:
/// - `to`: where the bytes go: room for `count`. Null to have them
///   counted only.
/// - `from`: the wide string.
/// - `count`: the most bytes stored, the NUL among them; not looked at
///   when `to` is null.
///
/// RESULT:
/// How many bytes were stored, the NUL not counted. The string was cut
/// when the answer is `count`, or so near it that the next character did
/// not fit; `to` then ends in no NUL. With a null `to`, the bytes the
/// whole string takes. `(size_t)-1` with errno EILSEQ when the string
/// holds a number that is no character; what was stored before it stays.
///
/// BEHAVIOR:
/// Each character is written as its UTF-8, whole or not at all: a
/// character that would be cut by `count` ends the conversion before it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `mbstowcs`, `wcsrtombs`, `wctomb`
pub fn wcstombs(base: *LibCBase, to: ?[*]u8, from: [*:0]const libc.wchar_t, count: usize) callconv(.c) usize {
    var source: ?[*:0]const libc.wchar_t = from;
    return _wide.toBytes(base, to, &source, count);
}
