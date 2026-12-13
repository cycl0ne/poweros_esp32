// SPDX-License-Identifier: MIT
//! usleep: the caller waits for a number of microseconds.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Waits at least `microseconds` millionths of a second.
///
/// SYNOPSIS:
/// ```zig
/// fn usleep(base: *LibCBase, microseconds: libc.useconds_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1692.
///
/// INPUTS:
/// - `microseconds`: how long; a second and more is taken as well.
///
/// RESULT:
/// 0.
///
/// BEHAVIOR:
/// dos's `Delay`, which counts fiftieths of a second: the time is
/// rounded up to the next tick, so the shortest wait that is one is 20
/// milliseconds. 0 does not wait.
///
/// CONTEXT:
/// - Waits: yes.
/// - Interrupts: no.
/// - Locks: none may be held around it.
/// - Process: a Task will do.
///
/// BUGS:
/// No wait is shorter than a tick of 20 ms.
///
/// SEE ALSO:
/// `sleep`
pub fn usleep(base: *LibCBase, microseconds: libc.useconds_t) callconv(.c) c_int {
    const ticks = (@as(u64, microseconds) + 19_999) / 20_000;
    if (ticks != 0) base.dos.Delay(@intCast(ticks));
    return 0;
}
