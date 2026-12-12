// SPDX-License-Identifier: MIT
//! btowc: the wide character a single byte is, for a byte of ASCII; WEOF
//! for EOF and for any other byte.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Makes a single byte a wide character.
///
/// SYNOPSIS:
/// ```zig
/// fn btowc(base: *LibCBase, byte: c_int) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1268.
///
/// INPUTS:
/// - `byte`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// The character, for 0 to 127. `WEOF` for `EOF`, and for 128 to 255: in
/// UTF-8 such a byte is a part of a character and never one by itself.
///
/// BEHAVIOR:
/// A byte of ASCII is its own code point.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wctob`, `mbrtowc`
pub fn btowc(_: *LibCBase, byte: c_int) callconv(.c) libc.wint_t {
    if (byte < 0 or byte > 0x7F) return libc.WEOF;
    return @intCast(byte);
}
