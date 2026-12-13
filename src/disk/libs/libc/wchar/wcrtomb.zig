// SPDX-License-Identifier: MIT
//! wcrtomb: a wide character written at `to` as a multibyte one; the
//! bytes written, (size_t)-1 with errno EILSEQ for a number that is no
//! character. A null `to` writes the NUL nowhere: 1.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");
const _errno = @import("../context/_errno.zig");

/// Writes a wide character as a multibyte one, with a state.
///
/// SYNOPSIS:
/// ```zig
/// fn wcrtomb(base: *LibCBase, to: ?[*]u8, character: libc.wchar_t, state: ?*libc.mbstate_t) usize
/// ```
///
/// SINCE: 1.1. LVO -1288.
///
/// INPUTS:
/// - `to`: where the bytes go: room for `MB_CUR_MAX` (4). Null to end a
///   string nowhere, which answers 1.
/// - `character`: the character: a Unicode code point. Not looked at when
///   `to` is null.
/// - `state`: a conversion state, or null; it is set to the state between
///   two characters.
///
/// RESULT:
/// The bytes written, 1 to 4 - 1 for the NUL character. `(size_t)-1` with
/// errno EILSEQ for a number that is no character; nothing is written
/// then. 1 for a null `to`.
///
/// BEHAVIOR:
/// The character's UTF-8, as `wctomb` writes it. Writing UTF-8 needs no
/// state: the one handed in is only put back between two characters, as C
/// has the NUL character do.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wctomb`, `mbrtowc`, `wcsrtombs`
pub fn wcrtomb(base: *LibCBase, to: ?[*]u8, character: libc.wchar_t, state: ?*libc.mbstate_t) callconv(.c) usize {
    if (state) |one| one.* = .{};
    const out = to orelse return 1;
    var bytes: [4]u8 = undefined;
    const length = _wide.encode(character, &bytes);
    if (length == 0) {
        _errno.set(base, libc.EILSEQ);
        return _wide.invalid;
    }
    @memcpy(out[0..length], bytes[0..length]);
    return length;
}
