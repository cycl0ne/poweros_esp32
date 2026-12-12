// SPDX-License-Identifier: MIT
//! sysconf: one of the system's numbers, by its name.

const sdk = @import("sdk");
const exec = sdk.exec;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");

/// One of the system's limits or sizes.
///
/// SYNOPSIS:
/// ```zig
/// fn sysconf(base: *LibCBase, name: c_int) c_long
/// ```
///
/// SINCE: 1.2. LVO -1696.
///
/// INPUTS:
/// - `name`: one of the _SC_* names below.
///
/// RESULT:
/// The number. -1, errno as it was, for a name that has no limit here;
/// -1 with errno EINVAL for a name the library does not know.
///
/// BEHAVIOR:
/// - _SC_PAGESIZE: 4096. No call here maps memory by pages; it is the
///   size programs round their buffers to.
/// - _SC_OPEN_MAX: 1024, the descriptors an opener can have.
/// - _SC_CLK_TCK: 50, dos's ticks in a second.
/// - _SC_NPROCESSORS_CONF, _SC_NPROCESSORS_ONLN: the cores exec runs
///   tasks on (`CoreCount`).
/// - _SC_PHYS_PAGES, _SC_AVPHYS_PAGES: exec's memory, all of it and
///   what is free now, in units of 4096 bytes.
/// - _SC_HOST_NAME_MAX: 255. _SC_LINE_MAX: 2048.
///   _SC_GETPW_R_SIZE_MAX: 1024. _SC_NGROUPS_MAX: 0.
/// - _SC_ARG_MAX, _SC_CHILD_MAX: -1, no limit of the system's own.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: exec's memory lock, for the two that count memory.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `getpid`
pub fn sysconf(base: *LibCBase, name: c_int) callconv(.c) c_long {
    switch (name) {
        libc._SC_PAGESIZE => return libc.PAGE_SIZE,
        libc._SC_OPEN_MAX => return libc.OPEN_MAX,
        libc._SC_CLK_TCK => return 50,
        libc._SC_NPROCESSORS_CONF, libc._SC_NPROCESSORS_ONLN => return @max(base.sys_base.CoreCount(), 1),
        libc._SC_PHYS_PAGES => return @intCast(base.sys_base.AvailMem(exec.MEMF_TOTAL) / @as(usize, @intCast(libc.PAGE_SIZE))),
        libc._SC_AVPHYS_PAGES => return @intCast(base.sys_base.AvailMem(exec.MEMF_ANY) / @as(usize, @intCast(libc.PAGE_SIZE))),
        libc._SC_HOST_NAME_MAX => return 255,
        libc._SC_LINE_MAX => return 2048,
        libc._SC_GETPW_R_SIZE_MAX => return 1024,
        libc._SC_NGROUPS_MAX => return 0,
        libc._SC_ARG_MAX, libc._SC_CHILD_MAX => return -1,
        else => {},
    }
    _errno.set(base, libc.EINVAL);
    return -1;
}
