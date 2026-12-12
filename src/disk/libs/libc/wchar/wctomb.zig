// SPDX-License-Identifier: MIT
//! wctomb: a wide character written at `to` as a multibyte one; the bytes
//! written, -1 with errno EILSEQ for a number that is no character. Null
//! asks whether the encoding has states: 0.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");
const _errno = @import("../context/_errno.zig");

/// Writes a wide character as a multibyte one.
///
/// SYNOPSIS:
/// ```zig
/// fn wctomb(base: *LibCBase, to: ?[*]u8, character: libc.wchar_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1256.
///
/// INPUTS:
/// - `to`: where the bytes go: room for `MB_CUR_MAX` (4) of them. Null to
///   ask whether the encoding has shift states.
/// - `character`: the character: a Unicode code point.
///
/// RESULT:
/// The bytes written, 1 to 4 - 1 for the NUL character, whose byte is
/// written. -1 with errno EILSEQ for a number that is no character: half
/// of a UTF-16 pair (U+D800 to U+DFFF) or above U+10FFFF; nothing is
/// written then. For a null `to`: 0.
///
/// BEHAVIOR:
/// The character's UTF-8, in its shortest form. No NUL is added behind
/// it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `mbtowc`, `wcrtomb`, `wcstombs`
pub fn wctomb(base: *LibCBase, to: ?[*]u8, character: libc.wchar_t) callconv(.c) c_int {
    const out = to orelse return 0;
    var bytes: [4]u8 = undefined;
    const length = _wide.encode(character, &bytes);
    if (length == 0) {
        _errno.set(base, libc.EILSEQ);
        return -1;
    }
    @memcpy(out[0..length], bytes[0..length]);
    return @intCast(length);
}
