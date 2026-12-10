// SPDX-License-Identifier: MIT
//! A host bridge described after its walk: the library's task, which
//! hears of each PCI part that arrives (AddPartNotify) and takes what one
//! that describes a host bridge the library walked says - what its
//! firmware grants, its windows and where its lines go (`_host.take`) -,
//! each function's line moved where it is routed elsewhere (routes.zig).
//! A machine started by UEFI firmware has its tables read after the
//! library walked its buses, and its host bridges come as such parts. A
//! part that describes no host bridge the library walked is said and
//! passed over: its buses are not walked under drivers that have started.
//!
//! The task is started only where a host bridge's firmware placed it
//! (PART_PciPlaced), whose description is the firmware's to bring, and
//! stays as the library does.

const sdk = @import("sdk");
const exec = sdk.exec;
const pci = sdk.pci;
const st = sdk.expansion.systemtags;
const BoardPart = sdk.expansion.BoardPart;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const _base = @import("../pci_base.zig");
const PCIBase = _base.PCIBase;
const _host = @import("_host.zig");
const Host = _host.Host;
const routes = @import("routes.zig");

/// The task's frames: a search of the parts, a tag read, a line moved and a
/// line said; as every task's, 16 KiB on the 32-bit chips, 32 KiB on the
/// 64-bit ones.
const stack_size: u32 = 4096 * @sizeOf(usize);
const task_pri = 0;
const task_name = pci.PCINAME;

/// The task started. False without memory for its stack.
pub fn start(base: *PCIBase) bool {
    const sys = base.sys_base;
    const stack = sys.AllocMem(stack_size, exec.MEMF_CLEAR | exec.MEMF_SYSTEM) orelse return false;
    base.stack = stack;
    base.task = .{
        .node = .{ .type = .task, .pri = task_pri, .name = task_name },
        .sp_lower = @intFromPtr(stack),
        .sp_upper = @intFromPtr(stack) + stack_size,
    };
    _ = sys.AddTask(&base.task, &listen, null);
    return true;
}

fn listen(sys: *ExecBase) callconv(.c) void {
    const base: *PCIBase = @alignCast(@fieldParentPtr("task", sys.FindTask(null).?));
    const utility_lib = sys.OpenLibrary(sdk.interface.utility.NAME, 1) orelse return;
    const ub: *UtilityBase = @ptrCast(utility_lib);
    const expansion_lib = sys.OpenLibrary(sdk.expansion.EXPANSIONNAME, 1) orelse return;
    const eb: *ExpansionBase = @ptrCast(expansion_lib);
    const signal = sys.AllocSignal(-1);
    if (signal < 0) return;
    const arrived = @as(u32, 1) << @intCast(signal);
    // Asked first, then looked: a part that arrives between the two is
    // not missed.
    _ = eb.AddPartNotify(st.PARTKIND_PCI, &base.task, arrived) orelse return;
    while (true) {
        look(base, ub, eb);
        _ = sys.Wait(arrived);
    }
}

/// Each PCI part not taken yet taken: into the host bridge it describes,
/// or said and passed over.
fn look(base: *PCIBase, ub: *UtilityBase, eb: *ExpansionBase) void {
    var part = eb.FindBoardPart(null, st.PARTKIND_PCI, st.CHIP_ANY);
    while (part) |it| : (part = eb.FindBoardPart(it, st.PARTKIND_PCI, st.CHIP_ANY)) {
        if (wasTaken(base, it)) continue;
        if (!remember(base, it)) return;
        const host = hostOf(base, ub, it) orelse {
            exec.klog(base.sys_base, exec.LOG_INFO, "%s: %s describes no host bridge walked: passed over\n", .{ pci.PCINAME, labelOf(ub, it) });
            continue;
        };
        describe(host, ub, it);
    }
}

/// What `part` says of `host` taken into it, and said.
pub fn describe(host: *Host, ub: *UtilityBase, part: *const BoardPart) void {
    const routed = _host.take(ub, host, part.tags);
    const moved = if (routed) routes.reroute(host) else 0;
    exec.klog(host.sys, exec.LOG_INFO, "%s: host bridge %u described by %s: granted 0x%x, %u lines routed, %u moved\n", .{
        pci.PCINAME,                         @as(u32, host.segment),
        labelOf(ub, part),                   host.grant,
        @as(u32, @intCast(host.routes.len)), moved,
    });
}

/// The host bridge `part` describes; null where it describes none.
pub fn hostOf(base: *PCIBase, ub: *UtilityBase, part: *const BoardPart) ?*Host {
    for (base.hosts) |slot| {
        const host = slot orelse continue;
        if (host.part == part) continue;
        if (_host.describes(ub, host, part.tags)) return host;
    }
    return null;
}

fn wasTaken(base: *const PCIBase, part: *const BoardPart) bool {
    for (base.taken[0..base.taken_count]) |taken| {
        if (taken == part) return true;
    }
    return false;
}

/// `part` kept among those taken; false where there is no room left.
pub fn remember(base: *PCIBase, part: *const BoardPart) bool {
    if (base.taken_count == _base.max_taken) return false;
    base.taken[base.taken_count] = part;
    base.taken_count += 1;
    return true;
}

fn labelOf(ub: *UtilityBase, part: *const BoardPart) [*:0]const u8 {
    const label = ub.GetTagData(st.PART_Label, 0, part.tags);
    return if (label != 0) @ptrFromInt(label) else "a PCI part";
}
