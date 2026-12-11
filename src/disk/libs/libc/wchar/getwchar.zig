// SPDX-License-Identifier: MIT
//! getwchar: the next wide character of the standard input, as fgetwc
//! reads it.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");

/// Reads the next wide character of the standard input.
///
/// SYNOPSIS:
/// ```zig
/// fn getwchar(base: *LibCBase) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1404.
///
/// RESULT:
/// As `fgetwc`: the character, or `WEOF`.
///
/// BEHAVIOR:
/// `fgetwc(stdin)`.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, or for someone to type.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do for a stream of `fopen`; a standard stream
///   is a Process's.
///
/// SEE ALSO:
/// `fgetwc`, `putwchar`, `getchar`
pub fn getwchar(base: *LibCBase) callconv(.c) libc.wint_t {
    return _wstream.getOrWeof(base, &base.streams.standard[0]);
}
