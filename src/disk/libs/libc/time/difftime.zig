// SPDX-License-Identifier: MIT
//! difftime: the seconds between two times.

const std = @import("std");
const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Answers how many seconds `later` is after `earlier`.
///
/// SYNOPSIS:
/// ```zig
/// fn difftime(base: *LibCBase, later: libc.time_t, earlier: libc.time_t) f64
/// ```
///
/// SINCE: 1.1. LVO -1152.
///
/// INPUTS:
/// - `later`, `earlier`: two times, as `time` answers them.
///
/// RESULT:
/// `later` less `earlier` in seconds, below 0 when `later` is the
/// earlier one.
///
/// BEHAVIOR:
/// The difference is taken in whole numbers and made a double after,
/// so it is exact while it is below 2^53 seconds - 285 million years -
/// and the nearest double beyond. Two times so far apart that their
/// difference is no 64-bit number are subtracted as doubles.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `time`, `mktime`
pub fn difftime(base: *LibCBase, later: libc.time_t, earlier: libc.time_t) callconv(.c) f64 {
    _ = base;
    const difference = std.math.sub(i64, later, earlier) catch {
        return @as(f64, @floatFromInt(later)) - @as(f64, @floatFromInt(earlier));
    };
    return @floatFromInt(difference);
}
