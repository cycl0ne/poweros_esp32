// SPDX-License-Identifier: MPL-2.0
//! acpi.resource's ROM tag, and the init routine it names: the namespace
//! made with the names it starts with, and the firmware's tables found -
//! loaded only when StartAcpi is called, since their code reaches the
//! machine as it loads.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const st = sdk.expansion.systemtags;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const acpi_lvo = @import("acpi_lvo.zig");
const acpi_base = @import("acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const machine = @import("machine/_machine.zig");
const namespace = @import("namespace/_namespace.zig");

/// The name it is opened by. The SDK's.
pub const RESOURCE_NAME = acpi.ACPINAME;
pub const RESOURCE_VERSION = 1;
pub const RESOURCE_REVISION = 17;
const BUILD_DATE = "30.11.2026";
const RESOURCE_VERSION_STRING =
    "\x00$VER: " ++ RESOURCE_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ RESOURCE_VERSION, RESOURCE_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The pool's puddles, and the size above which a block is a puddle of
/// its own: the namespace is a few thousand blocks of tens of bytes, and
/// a buffer or a package now and then of a few hundred.
const PUDDLE_SIZE = 16 * 1024;
const THRESHOLD = 4 * 1024;

fn acpiBase(lib: *exec.Library) *AcpiBase {
    return @alignCast(@fieldParentPtr("lib", lib));
}

/// What the board's description says the interpreter needs: the
/// firmware's root, as the firmware part names it - null on a board
/// without one, or where it does not hold -, PCI's configuration space,
/// as the host bridge's part names it (`ab.pci_config`; 0 where there is
/// none), and the line the machine's events raise, as the power part
/// names it (`ab.events.line`; 0 where there is none).
fn boardFacts(sys: *ExecBase, ab: *AcpiBase) ?hardware_acpi.Root {
    const utility_lib = sys.OpenLibrary(sdk.interface.utility.NAME, 1) orelse return null;
    defer sys.CloseLibrary(utility_lib);
    const expansion_lib = sys.OpenLibrary(sdk.expansion.EXPANSIONNAME, 1) orelse return null;
    defer sys.CloseLibrary(expansion_lib);
    const ub: *UtilityBase = @ptrCast(utility_lib);
    const eb: *ExpansionBase = @ptrCast(expansion_lib);
    if (eb.FindBoardPart(null, st.PARTKIND_PCI, st.CHIP_PCI_ECAM)) |bridge| {
        ab.pci_config = ub.GetTagData(st.PART_PciConfig, 0, bridge.tags);
    }
    if (eb.FindBoardPart(null, st.PARTKIND_POWER, st.CHIP_ACPI_PM)) |power| {
        ab.events.line = @truncate(ub.GetTagData(st.PART_Irq, 0, power.tags));
    }
    const part = eb.FindBoardPart(null, st.PARTKIND_FIRMWARE, st.CHIP_ACPI) orelse return null;
    return hardware_acpi.rootAt(ub.GetTagData(st.PART_Address, 0, part.tags));
}

/// ResInit: the firmware's root and PCI's configuration space as the
/// board's parts name them, the RAM exec hands out, which a region's
/// access never reaches, and the namespace with the names it starts
/// with. Nothing of the machine is touched: the tables are loaded by
/// StartAcpi. A board without the firmware's tables has the starting
/// names alone; a machine without memory for even those has no
/// namespace, and every call that reads it answers null - the root is
/// found first, so that GetAcpiTableRoot answers it all the same.
///
/// CONTEXT:
/// - Waits: for memory. - Interrupts: no; it runs on the exec task at
///   cold start.
/// - Locks: exec's list of memory, for a moment. - Process: a Task will
///   do.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    _ = seg_list;
    const ab = acpiBase(lib);
    lib.revision = RESOURCE_REVISION;
    ab.sys_base = sys_base;
    ab.machine = &machine.rom;
    ab.pool = null;
    ab.root = null;
    ab.integer_bits = 64;
    ab.tables = 0;
    ab.loaded = .{};
    ab.never = .{};
    ab.firmware = 0;
    ab.pci_config = 0;
    ab.connected = @splat(0);
    ab.notices = .{};
    ab.asked = null;
    ab.events = .{};
    ab.lock_given = .{};
    ab.event_task = .{};
    ab.copies = null;
    ab.started = false;
    ab.firmware_lock = 0;
    ab.bridges = null;
    ab.control = .{ .{}, .{} };
    sys_base.InitSemaphore(&ab.lock);
    sys_base.InitSemaphore(&ab.starting);
    takeRam(sys_base, ab);
    if (boardFacts(sys_base, ab)) |root| ab.firmware = root.at;
    ab.pool = sys_base.CreatePool(exec.MEMF_ANY, PUDDLE_SIZE, THRESHOLD) orelse return lib;
    _ = namespace.make(ab);
    return lib;
}

/// The regions exec hands memory out of, each from its header to the
/// end of what it covers, into `ab.ram`: the first MOST_RAM of them.
fn takeRam(sys: *ExecBase, ab: *AcpiBase) void {
    ab.ram = @splat(.{});
    ab.ram_count = 0;
    const list = sys.LockExecList(exec.EXECLIST_MEMORY) orelse return;
    defer sys.UnlockExecList(exec.EXECLIST_MEMORY);
    var it = list.iterator();
    while (it.next()) |node| {
        if (ab.ram_count == acpi_base.MOST_RAM) break;
        const region: *const exec.MemHeader = @fieldParentPtr("node", node);
        ab.ram[ab.ram_count] = .{ .start = @intFromPtr(region), .end = @intFromPtr(region.upper) };
        ab.ram_count += 1;
    }
}

const init_table = exec.InitTable{
    .data_size = @sizeOf(AcpiBase),
    .vectors = &acpi_lvo.vectors,
    .vector_count = acpi_lvo.vectors.len,
    .init = &init,
};

/// Cold start at 29: after expansion.library, which the firmware's root is
/// found through, and before power.resource, which asks at its own init
/// to be told of the firmware's notifications - its button among them,
/// on a machine whose firmware describes the button as a device.
pub export const acpi_resource_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &acpi_resource_tag,
    .flags = exec.RTF_COLDSTART | exec.RTF_AUTOINIT,
    .version = RESOURCE_VERSION,
    .type = .resource,
    .pri = 29,
    .name = RESOURCE_NAME,
    .id_string = RESOURCE_VERSION_STRING[1..],
    .init = &init_table,
};
