// SPDX-License-Identifier: MPL-2.0
//! The host bridges the namespace describes, handed to the board's list
//! of parts as the start ends: each device that names itself a PCI
//! Express or a PCI host bridge (PNP0A08, PNP0A03, by its `_HID` or a
//! `_CID`) and is there (`_STA`) becomes a PCI part of the ECAM kind,
//! labelled with its path. Its configuration space is where the board's
//! PCI part says the first segment's is (`ab.pci_config`), moved on to
//! the bridge's first bus (`_BBN`). A bridge of another segment (`_SEG`)
//! gets its part without one, since the board's part names the first
//! segment's alone.
//!
//! Each bridge's tag list, and the path its part is labelled with, are a
//! record of the resource's memory, kept for as long as the machine runs
//! - a part's tags are read for as long as that -, on a chain in the
//! base, which the namespace's discard gives back (`forget`).

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const acpi = sdk.resources.acpi;
const st = sdk.expansion.systemtags;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const interpreter = @import("../interpreter/_interpreter.zig");
const identifies = @import("../namespace/nextacpidevice.zig").identifies;
const _start = @import("_start.zig");

/// A PCI Express host bridge, and a PCI one.
const EXPRESS_ID = "PNP0A08";
const PCI_ID = "PNP0A03";
/// The name its part goes by: the chip's, as the board's own PCI part
/// names it.
const CHIP_NAME = "pcie-ecam";
/// The last bus a segment has.
const LAST_BUS = 0xFF;

/// One host bridge's part: its tag list, the path it is labelled with,
/// and the next bridge's record.
pub const Bridge = extern struct {
    tags: [7]TagItem,
    path: [namespace.PATH_ROOM]u8,
    next: ?*Bridge,
};

/// Each host bridge there handed over as a part, in the namespace's
/// order. The namespace is held.
pub fn hand(ab: *AcpiBase, watch: ?*const _start.Watch, root: *Node, counts: *_start.Counts) void {
    var at: ?*Node = root;
    while (at) |node| : (at = namespace.next(root, node)) {
        if (node.kind() != .device) continue;
        if (!identifies(ab, node, EXPRESS_ID) and !identifies(ab, node, PCI_ID)) continue;
        const status = _start.statusOf(ab, node, watch, counts);
        if (status & acpi.ACPI_STA_PRESENT == 0) continue;
        handOne(ab, watch, node, counts);
    }
}

/// `node`'s part made and handed over, its record kept; said either way.
fn handOne(ab: *AcpiBase, watch: ?*const _start.Watch, node: *Node, counts: *_start.Counts) void {
    const memory = machine.allocBytes(ab, @sizeOf(Bridge)) orelse return;
    const bridge: *Bridge = @ptrCast(@alignCast(memory));
    bridge.path[0] = 0;
    _ = namespace.pathOf(node, &bridge.path);
    const path: [*:0]const u8 = @ptrCast(&bridge.path);
    const segment = integerOf(ab, watch, node, "_SEG", counts) orelse 0;
    const bus = integerOf(ab, watch, node, "_BBN", counts) orelse 0;
    const config: usize = if (segment == 0 and bus <= LAST_BUS and ab.pci_config != 0)
        ab.pci_config + (@as(usize, @intCast(bus)) << 20)
    else
        0;
    bridge.tags = .{
        .{ .tag = st.PART_Kind, .data = st.PARTKIND_PCI },
        .{ .tag = st.PART_Chip, .data = st.CHIP_PCI_ECAM },
        .{ .tag = st.PART_ChipName, .data = @intFromPtr(CHIP_NAME) },
        .{ .tag = st.PART_Bus, .data = st.BUS_MEMORY },
        if (config != 0) .{ .tag = st.PART_PciConfig, .data = config } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{ .tag = st.PART_Label, .data = @intFromPtr(path) },
        .{ .tag = utility.TAG_DONE, .data = 0 },
    };
    if (!ab.machine.addPart(ab, &bridge.tags)) {
        machine.log(ab, exec.LOG_WARNING, "the host bridge %s: no part for it\n", .{path});
        machine.freeBytes(ab, memory, @sizeOf(Bridge));
        return;
    }
    bridge.next = ab.bridges;
    ab.bridges = bridge;
    if (config != 0) {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s: a PCI part, its configuration space at 0x%lx\n", .{ path, @as(u64, config) });
    } else {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s: a PCI part, without its configuration space (segment %lu, bus %lu)\n", .{ path, segment, bus });
    }
}

/// The integer `name` under `scope` is or answers; null where it has no
/// such name or that is no integer.
fn integerOf(ab: *AcpiBase, watch: ?*const _start.Watch, scope: *Node, comptime name: *const [4]u8, counts: *_start.Counts) ?u64 {
    const node = _start.childOf(scope, name) orelse return null;
    const answer = _start.evaluate(ab, watch, node, &.{}) catch {
        counts.failed += 1;
        return null;
    };
    defer interpreter.release(ab, answer);
    return _start.integerIn(answer);
}

/// Every bridge's record given back: the namespace's discard's, on a
/// machine whose parts go with it - the host tests' and the tool's.
pub fn forget(ab: *AcpiBase) void {
    var at = ab.bridges;
    while (at) |bridge| {
        at = bridge.next;
        machine.freeBytes(ab, @ptrCast(bridge), @sizeOf(Bridge));
    }
    ab.bridges = null;
}
