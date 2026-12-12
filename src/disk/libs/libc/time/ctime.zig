// SPDX-License-Identifier: MIT
//! ctime: a time as a line of text in the local zone.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Writes a time as "Thu Jan  1 00:00:00 1970\n", in the local zone, in
/// a text the library keeps.
///
/// SYNOPSIS:
/// ```zig
/// fn ctime(base: *LibCBase, when: *const libc.time_t) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -1180.
///
/// INPUTS:
/// - `when`: seconds since 1 January 1970, 00:00 UTC.
///
/// RESULT:
/// The opener's text. Null, errno EOVERFLOW, when the year is none a
/// `tm` holds or the line does not fit in the text's 26 bytes.
///
/// BEHAVIOR:
/// `asctime(localtime(when))`, as C has it: both of the opener's own,
/// its `tm` and its text, are written.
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
/// The text is the base's: it is not freed. `asctime` and `ctime` share
/// it, and `ctime` writes the `tm` that `gmtime` and `localtime` share
/// as well.
///
/// SEE ALSO:
/// `ctime_r`, `localtime`, `asctime`, `strftime`
pub fn ctime(base: *LibCBase, when: *const libc.time_t) callconv(.c) ?[*:0]u8 {
    const state = &base.time;
    if (!_time.zoned(base, when.*, &state.tm) or !_time.describe(&state.tm, &state.text)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return @ptrCast(&state.text);
}
