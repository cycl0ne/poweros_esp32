// SPDX-License-Identifier: MIT
//! localtime: a time as the calendar has it, in the local zone.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Splits a time into year, month, day, hour, minute and second in the
/// local zone, in a `tm` the library keeps.
///
/// SYNOPSIS:
/// ```zig
/// fn localtime(base: *LibCBase, when: *const libc.time_t) ?*libc.tm
/// ```
///
/// SINCE: 1.1. LVO -1164.
///
/// INPUTS:
/// - `when`: seconds since 1 January 1970, 00:00 UTC.
///
/// RESULT:
/// The opener's `tm`, filled in as `localtime_r` fills one. Null, errno
/// EOVERFLOW and the `tm` as it was, when the year is none an int holds.
///
/// BEHAVIOR:
/// As `localtime_r`, into the one `tm` of the opener's base.
///
/// CONTEXT:
/// - Waits: at the opener's first call, which reads the zone; no after
///   that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Process, for the variable and the file the zone is read
///   from.
///
/// OWNERSHIP:
/// The `tm` is the base's: it may be read and written, and is not
/// freed. `gmtime` and `localtime` share it: the next call of either
/// overwrites what this one answered.
///
/// SEE ALSO:
/// `localtime_r`, `gmtime`, `mktime`, `tzset`
pub fn localtime(base: *LibCBase, when: *const libc.time_t) callconv(.c) ?*libc.tm {
    if (!_time.zoned(base, when.*, &base.time.tm)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return &base.time.tm;
}
