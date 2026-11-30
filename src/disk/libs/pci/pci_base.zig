// SPDX-License-Identifier: MIT
//! pci.library's base: exec's Library header, the host bridges and the
//! functions it found, and the task that hears of the parts that arrive
//! after them. There is one base, shared by every opener; the host
//! bridges and the functions are made once, as the library starts, and
//! stay.

const sdk = @import("sdk");
const exec = sdk.exec;
const pci = sdk.pci;
const BoardPart = sdk.expansion.BoardPart;
const ExecBase = sdk.interface.exec.ExecBase;
const _host = @import("host/_host.zig");
const Host = _host.Host;

/// How many parts the library remembers having taken: each host bridge's
/// own, and each one that described one later or was passed over.
pub const max_taken = 8;

pub const PCIBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made. The library stays once loaded, so it is never
    /// handed back.
    seg_list: ?*anyopaque = null,
    /// The first function, in the order the walk found them.
    first: ?*pci.PCIDevice = null,
    /// Claims are taken and given back under it.
    claim_lock: exec.SignalSemaphore = .{},
    /// The host bridges walked, in the order of their parts.
    hosts: [_host.max_hosts]?*Host = @splat(null),
    /// The parts taken (see `max_taken`), which are not taken again.
    taken: [max_taken]?*const BoardPart = @splat(null),
    taken_count: u32 = 0,
    /// The task that takes the parts which describe a host bridge after
    /// its walk (host/describe.zig), and its stack; none where no host
    /// bridge waits for one.
    task: exec.Task = .{},
    stack: ?*anyopaque = null,
};

pub fn pciBase(lib: *exec.Library) *PCIBase {
    return @fieldParentPtr("lib", lib);
}
