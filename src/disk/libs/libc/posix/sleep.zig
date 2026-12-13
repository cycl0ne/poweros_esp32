// SPDX-License-Identifier: MIT
//! sleep: the caller waits for a number of seconds.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Waits `seconds` seconds.
///
/// SYNOPSIS:
/// ```zig
/// fn sleep(base: *LibCBase, seconds: c_uint) c_uint
/// ```
///
/// SINCE: 1.2. LVO -1688.
///
/// INPUTS:
/// - `seconds`: how long.
///
/// RESULT:
/// 0: the whole time has passed.
///
/// BEHAVIOR:
/// dos's `Delay`, 50 ticks for each second; other tasks run meanwhile.
/// Nothing cuts the wait short: no signal interrupts a call here.
///
/// CONTEXT:
/// - Waits: yes.
/// - Interrupts: no.
/// - Locks: none may be held around it.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `usleep`
pub fn sleep(base: *LibCBase, seconds: c_uint) callconv(.c) c_uint {
    var left = seconds;
    while (left != 0) {
        const part = @min(left, 3600);
        base.dos.Delay(part * 50);
        left -= part;
    }
    return 0;
}
