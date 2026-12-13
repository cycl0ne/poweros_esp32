// SPDX-License-Identifier: MIT
//! getpid: a number for the process.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// A number that stands for the process that opened the library.
///
/// SYNOPSIS:
/// ```zig
/// fn getpid(base: *LibCBase) libc.pid_t
/// ```
///
/// SINCE: 1.2. LVO -1680.
///
/// RESULT:
/// The number: above 0, and no other process running has it.
///
/// BEHAVIOR:
/// A process a shell runs answers its CLI number, the one `Status`
/// lists it by. Any other task answers a number above 1073741823 made
/// from the address of its task structure. exec has no process
/// numbers, and no call takes one: the number is for a program that
/// wants one in a file's name or a random seed.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `getuid`
pub fn getpid(base: *LibCBase) callconv(.c) libc.pid_t {
    if (base.task.node.type == .process) {
        const process: *dos.Process = @fieldParentPtr("task", base.task);
        if (process.task_num != 0 and process.task_num < 0x4000_0000) return @intCast(process.task_num);
    }
    return @intCast(0x4000_0000 | ((@intFromPtr(base.task) >> 4) & 0x3FFF_FFFF));
}
