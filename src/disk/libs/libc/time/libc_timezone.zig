// SPDX-License-Identifier: MIT
//! libc_timezone: where the opener's `tzname`, `timezone` and
//! `daylight` are.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _time = @import("_time.zig");

/// Answers the address of the opener's `tzname`, `timezone` and
/// `daylight`.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_timezone(base: *LibCBase) *libc.TimeZone
/// ```
///
/// SINCE: 1.1. LVO -1224.
///
/// RESULT:
/// The address, the same for as long as the base is open.
///
/// BEHAVIOR:
/// C has the three as variables of the program. They are the opener's
/// here, kept in its base, and `time.h` makes each name a look through
/// this address: `tzname` the two names, `timezone` the seconds west of
/// UTC in standard time, `daylight` whether there is a summer time.
/// `tzset` fills them in; when the zone was never read, this call reads
/// it first, so what is found there is never empty.
///
/// CONTEXT:
/// - Waits: at the opener's first call that needs the zone, which
///   reads it; no after that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Process, for the variable and the file the zone is read
///   from.
///
/// OWNERSHIP:
/// The three are the base's, and go with it at `CloseLibrary`. A
/// program reads them; what it writes there is overwritten by the next
/// `tzset` and changes nothing about how times are told.
///
/// SEE ALSO:
/// `tzset`, `localtime_r`
pub fn libc_timezone(base: *LibCBase) callconv(.c) *libc.TimeZone {
    return &_time.zone(base).public;
}
