// SPDX-License-Identifier: MIT
//! asctime: a `tm` as a line of text.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Writes a `tm` as "Thu Jan  1 00:00:00 1970\n", in a text the library
/// keeps.
///
/// SYNOPSIS:
/// ```zig
/// fn asctime(base: *LibCBase, fields: *const libc.tm) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -1176.
///
/// INPUTS:
/// - `fields`: the date and time, as they stand.
///
/// RESULT:
/// The opener's text, written as `asctime_r` writes one. Null, errno
/// EOVERFLOW, when the line does not fit in its 26 bytes.
///
/// BEHAVIOR:
/// As `asctime_r`, into the one text of the opener's base.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the text is the opener's one.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The text is the base's: it is not freed. `asctime` and `ctime` share
/// it: the next call of either overwrites what this one answered.
///
/// SEE ALSO:
/// `asctime_r`, `ctime`, `strftime`
pub fn asctime(base: *LibCBase, fields: *const libc.tm) callconv(.c) ?[*:0]u8 {
    if (!_time.describe(fields, &base.time.text)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return @ptrCast(&base.time.text);
}
