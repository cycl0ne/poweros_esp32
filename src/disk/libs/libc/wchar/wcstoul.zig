// SPDX-License-Identifier: MIT
//! wcstoul: an unsigned whole number read from a wide string in base
//! `radix`, as strtoul reads it; `end` told where it stopped.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wnumber = @import("_wnumber.zig");
const strtoul = @import("../stdlib/strtoul.zig").strtoul;

/// Reads an unsigned whole number from a wide string.
///
/// SYNOPSIS:
/// ```zig
/// fn wcstoul(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t, radix: c_int) c_ulong
/// ```
///
/// SINCE: 1.1. LVO -1384.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `end`: told where the number stopped: the first wide character that
///   is not part of it, or `text` when there is no number. Null when that
///   is not wanted.
/// - `radix`: the base, 2 to 36, or 0 to take it from the number's
///   prefix.
///
/// RESULT:
/// The number; one with a `-` in front is negated as an unsigned one, as
/// `strtoul` has it. `ULONG_MAX` with errno ERANGE when it does not fit;
/// 0 when there is none, and 0 with errno EINVAL for a base that is none.
///
/// BEHAVIOR:
/// `strtoul` for a wide string: white space as `iswspace` has it is
/// passed over, then the sign, the prefix and the digits are read as that
/// call reads them. A number is written in ASCII: a digit of another
/// script, or a full-width one, is no digit and ends it. `wcstoull` and
/// `wcstoumax` are this call under second names.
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
/// `wcstol`, `strtoul`
pub fn wcstoul(base: *LibCBase, text: [*:0]const libc.wchar_t, end: ?*?[*:0]libc.wchar_t, radix: c_int) callconv(.c) c_ulong {
    var copy: _wnumber.Copy = .{};
    if (!copy.make(base, text)) {
        if (end) |told| told.* = @constCast(text);
        return 0;
    }
    defer copy.free(base);
    var stopped: ?[*:0]u8 = null;
    const value = strtoul(base, copy.bytes, &stopped, radix);
    copy.tell(text, end, stopped);
    return value;
}
