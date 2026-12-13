// SPDX-License-Identifier: MIT
//! wcstof: a number read from a wide string to the float nearest it, as
//! strtof reads it; `end` told where it stopped.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wnumber = @import("_wnumber.zig");
const strtof = @import("../stdlib/strtof.zig").strtof;

/// Reads a number from a wide string to the float nearest it.
///
/// SYNOPSIS:
/// ```zig
/// fn wcstof(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) f32
/// ```
///
/// SINCE: 1.1. LVO -1392.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `end`: told where the number stopped: the first wide character that
///   is not part of it, or `text` when there is no number. Null when that
///   is not wanted.
///
/// RESULT:
/// The number, as `strtof` answers it: rounded once, from the digits to
/// the float. An infinity or 0 with errno ERANGE when it is out of a
/// float's range; 0 when there is none.
///
/// BEHAVIOR:
/// `strtof` for a wide string: white space as `iswspace` has it is passed
/// over, then a decimal or hexadecimal number, `inf`, `infinity` or `nan`
/// is read as that call reads it, and rounded as that call rounds it. A
/// number is written in ASCII: a digit of another script is no digit and
/// ends it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's; a number of
///   80 characters or more takes a block of the opener's heap for the
///   time of the call.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcstod`, `strtof`
pub fn wcstof(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) callconv(.c) f32 {
    var copy: _wnumber.Copy = .{};
    if (!copy.make(base, text)) {
        if (end) |told| told.* = @constCast(text);
        return 0;
    }
    defer copy.free(base);
    var stopped: ?[*:0]u8 = null;
    const value = strtof(base, copy.bytes, &stopped);
    copy.tell(text, end, stopped);
    return value;
}
