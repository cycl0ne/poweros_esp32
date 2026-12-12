// SPDX-License-Identifier: MIT
//! gmtime: a time as the calendar has it, in UTC.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Splits a time into year, month, day, hour, minute and second in UTC,
/// in a `tm` the library keeps.
///
/// SYNOPSIS:
/// ```zig
/// fn gmtime(base: *LibCBase, when: *const libc.time_t) ?*libc.tm
/// ```
///
/// SINCE: 1.1. LVO -1160.
///
/// INPUTS:
/// - `when`: seconds since 1 January 1970, 00:00 UTC.
///
/// RESULT:
/// The opener's `tm`, filled in as `gmtime_r` fills one. Null, errno
/// EOVERFLOW and the `tm` as it was, when the year is none a `tm` holds.
///
/// BEHAVIOR:
/// As `gmtime_r`, into the one `tm` of the opener's base.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the `tm` is the opener's one.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The `tm` is the base's: it may be read and written, and is not
/// freed. `gmtime` and `localtime` share it: the next call of either
/// overwrites what this one answered.
///
/// SEE ALSO:
/// `gmtime_r`, `localtime`, `timegm`
pub fn gmtime(base: *LibCBase, when: *const libc.time_t) callconv(.c) ?*libc.tm {
    if (!_time.universal(when.*, &base.time.tm)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return &base.time.tm;
}
