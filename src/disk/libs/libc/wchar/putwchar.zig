// SPDX-License-Identifier: MIT
//! putwchar: a wide character written to the standard output, as fputwc
//! writes it.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");

/// Writes a wide character to the standard output.
///
/// SYNOPSIS:
/// ```zig
/// fn putwchar(base: *LibCBase, character: libc.wchar_t) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1412.
///
/// INPUTS:
/// - `character`: the character.
///
/// RESULT:
/// As `fputwc`: the character, or `WEOF`.
///
/// BEHAVIOR:
/// `fputwc(character, stdout)`.
///
/// CONTEXT:
/// - Waits: yes, when dos's buffer is written out: for the file's
///   handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it.
/// - Process: a Task will do for a stream of `fopen`; a standard stream
///   is a Process's.
///
/// SEE ALSO:
/// `fputwc`, `getwchar`, `putchar`
pub fn putwchar(base: *LibCBase, character: libc.wchar_t) callconv(.c) libc.wint_t {
    return _wstream.put(base, &base.streams.standard[1], character);
}
