// SPDX-License-Identifier: MIT
//! wcstold: a number read from a wide string as wcstod reads it, answered
//! as a long double.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wnumber = @import("_wnumber.zig");
const strtold = @import("../stdlib/strtold.zig").strtold;

/// Reads a number from a wide string, answered as a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn wcstold(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1396.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `end`: told where the number stopped: the first wide character that
///   is not part of it, or `text` when there is no number. Null when that
///   is not wanted.
///
/// RESULT:
/// The number `wcstod` reads, widened; its errors are that call's.
///
/// BEHAVIOR:
/// `strtold` for a wide string: white space as `iswspace` has it is
/// passed over, then a decimal or hexadecimal number, `inf`, `infinity`
/// or `nan` is read as that call reads it, and rounded as that call
/// rounds it. A number is written in ASCII: a digit of another script is
/// no digit and ends it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's; a number of
///   80 characters or more takes a block of the opener's heap for the
///   time of the call.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// The number is computed as a double, as `strtold`'s is: digits past a
/// double's precision are lost, and a number beyond a double's range is
/// an infinity or 0 though a long double could hold it.
///
/// SEE ALSO:
/// `wcstod`, `strtold`
pub fn wcstold(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t) callconv(.c) c_longdouble {
    var copy: _wnumber.Copy = .{};
    if (!copy.make(base, text)) {
        if (end) |told| told.* = @constCast(text);
        return 0;
    }
    defer copy.free(base);
    var stopped: ?[*:0]u8 = null;
    const value = strtold(base, copy.bytes, &stopped);
    copy.tell(text, end, stopped);
    return value;
}
