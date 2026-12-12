// SPDX-License-Identifier: MIT
//! tzset: the local zone read again.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _time = @import("_time.zig");

/// Reads the opener's zone: what `localtime`, `mktime` and `strftime` go
/// by, and what `tzname`, `timezone` and `daylight` say.
///
/// SYNOPSIS:
/// ```zig
/// fn tzset(base: *LibCBase) void
/// ```
///
/// SINCE: 1.1. LVO -1200.
///
/// BEHAVIOR:
/// The zone is looked for in three places, and the first that has one
/// is taken:
/// - the variable `TZ` - the process's own, which the shell's `Set`
///   makes, or ENV:'s - when it holds a POSIX rule: the zone's name and
///   its hours west of UTC, then the summer zone and when it starts and
///   ends, as in `CET-1CEST,M3.5.0,M10.5.0/3`. A colon in front is
///   skipped. A value that is no such rule - a zone's name like
///   `Europe/Berlin` among them, for there is no table of zones - is as
///   good as none;
/// - the system's rule: the first line of `ENV:Sys/timezone` that is
///   not empty and no `#` comment, which is what Prefs writes;
/// - what utility.library says the system clock's zone is. That has
///   offsets and no names: the two zones are named by their hours east,
///   `+01` and `+02`, and the one that is 0, `UTC`. Summer time is told
///   from this year's January and July.
///
/// `tzname[0]` is the standard zone's name and `tzname[1]` the summer
/// zone's, or the standard one's again when there is no summer time;
/// each is cut to 11 characters. `timezone` is the seconds the standard
/// zone is west of UTC, and `daylight` not 0 when the zone has a summer
/// time.
///
/// A call that needs the zone reads it by itself the first time. After
/// that it is read again here and nowhere else: a program that changes
/// `TZ` calls `tzset`.
///
/// CONTEXT:
/// - Waits: yes, for the variable and the file (the file system's
///   packets).
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Process, for the variable and the file; to a Task the
///   zone is utility.library's.
///
/// NOTES:
/// The names move: `tzname`'s two texts are rewritten in place, and a
/// `tm_zone` that `localtime` handed out before says the new name
/// after.
///
/// SEE ALSO:
/// `localtime_r`, `mktime`, `libc_timezone`, `getenv`
pub fn tzset(base: *LibCBase) callconv(.c) void {
    _time.load(base);
}
