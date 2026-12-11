// SPDX-License-Identifier: MIT
//! ctime_r: a time as a line of text in the local zone, into the
//! caller's buffer.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Writes a time as "Thu Jan  1 00:00:00 1970\n", in the local zone.
///
/// SYNOPSIS:
/// ```zig
/// fn ctime_r(base: *LibCBase, when: *const libc.time_t, text: *[26]u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -1188.
///
/// INPUTS:
/// - `when`: seconds since 1 January 1970, 00:00 UTC.
/// - `text`: room for 26 bytes.
///
/// RESULT:
/// `text`. Null, errno EOVERFLOW, when the year is none an int holds or
/// the line does not fit in 26 bytes - a year past 9999.
///
/// BEHAVIOR:
/// What `localtime_r` and then `asctime_r` do, with a `tm` of the
/// call's own: the opener's `tm` is not touched.
///
/// CONTEXT:
/// - Waits: at the opener's first call, which reads the zone; no after
///   that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Process, for the variable and the file the zone is read
///   from.
///
/// SEE ALSO:
/// `ctime`, `localtime_r`, `asctime_r`, `strftime`
pub fn ctime_r(base: *LibCBase, when: *const libc.time_t, text: *[_time.text_size]u8) callconv(.c) ?[*:0]u8 {
    var fields: libc.tm = .{};
    if (!_time.zoned(base, when.*, &fields) or !_time.describe(&fields, text)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return @ptrCast(text);
}
