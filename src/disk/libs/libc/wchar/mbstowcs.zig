// SPDX-License-Identifier: MIT
//! mbstowcs: a multibyte string made a wide one, `count` wide characters
//! at most; how many were stored without the NUL, or (size_t)-1 with
//! errno EILSEQ. A null `to` only counts.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Makes a multibyte string a wide one.
///
/// SYNOPSIS:
/// ```zig
/// fn mbstowcs(base: *LibCBase, to: ?[*]libc.wchar_t, from: [*:0]const u8, count: usize) usize
/// ```
///
/// SINCE: 1.1. LVO -1260.
///
/// INPUTS:
/// - `to`: where the wide characters go: room for `count`. Null to have
///   them counted only.
/// - `from`: the string, in UTF-8.
/// - `count`: the most wide characters stored, the NUL among them; not
///   looked at when `to` is null.
///
/// RESULT:
/// How many wide characters were stored, the NUL not counted: `count`
/// when the string has that many or more, and `to` then ends in no NUL.
/// With a null `to`, how many the whole string makes. `(size_t)-1` with
/// errno EILSEQ when the string holds bytes that are no character; what
/// was stored before them stays.
///
/// BEHAVIOR:
/// Each character's UTF-8 becomes its code point, up to and with the NUL,
/// or until `count` are stored. A string of ASCII makes as many wide
/// characters as it has bytes; any other makes fewer.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcstombs`, `mbsrtowcs`, `mbtowc`
pub fn mbstowcs(base: *LibCBase, to: ?[*]libc.wchar_t, from: [*:0]const u8, count: usize) callconv(.c) usize {
    var source: ?[*:0]const u8 = from;
    var state: libc.mbstate_t = .{};
    return _wide.toWide(base, to, &source, count, &state);
}
