// SPDX-License-Identifier: MIT
//! wcstod: a number read from a wide string to the double nearest it, as
//! strtod reads it; `end` told where it stopped.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wnumber = @import("_wnumber.zig");
const strtod = @import("../stdlib/strtod.zig").strtod;

/// Reads a number from a wide string to the double nearest it.
///
/// SYNOPSIS:
/// ```zig
/// fn wcstod(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) f64
/// ```
///
/// SINCE: 1.1. LVO -1388.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `end`: told where the number stopped: the first wide character that
///   is not part of it, or `text` when there is no number. Null when that
///   is not wanted.
///
/// RESULT:
/// The number, correctly rounded. An infinity with errno ERANGE when it
/// is too large, 0 or the smallest numbers with ERANGE when too small; 0
/// when there is none.
///
/// BEHAVIOR:
/// `strtod` for a wide string: white space as `iswspace` has it is passed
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
/// `wcstof`, `wcstold`, `strtod`
pub fn wcstod(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) callconv(.c) f64 {
    var copy: _wnumber.Copy = .{};
    if (!copy.make(base, text)) {
        if (end) |told| told.* = @constCast(text);
        return 0;
    }
    defer copy.free(base);
    var stopped: ?[*:0]u8 = null;
    const value = strtod(base, copy.bytes, &stopped);
    copy.tell(text, end, stopped);
    return value;
}
