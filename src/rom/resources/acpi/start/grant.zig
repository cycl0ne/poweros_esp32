// SPDX-License-Identifier: MPL-2.0
//! What the firmware hands over to the system: of PCI Express behind
//! each host bridge, by the bridge's `_OSC`, and of USB4's tunnels, by
//! `\_SB._OSC`.
//!
//! **A host bridge's** is asked twice. First as a query, which changes
//! nothing, for every control there is - a slot's native hot plug, an
//! SHPC's, the power management events, AER, the capability structure,
//! LTR, DPC - with what the system supports: the firmware's regions of
//! PCI's configuration space past a function's first 256 bytes (the
//! resource's reach the whole 4 KiB) and MSI. Then for what of the offer
//! the system takes (`TAKEN`): the capability structure, whose largest
//! payload pci.library sets. The rest stays the firmware's, since nothing
//! here would do it in its place - taking a control has the firmware stop
//! doing it, serving a slot's hot plug or reporting a link's errors. What
//! was granted is the bridge's part's PART_PciGrant; a bridge without an
//! `_OSC`, or whose `_OSC` refuses or answers no three words, grants
//! nothing.
//!
//! **USB4's** is asked as a query alone, for the four tunnels - USB 3,
//! DisplayPort, PCI Express, and between two hosts: what the firmware
//! would hand over is said, and nothing is taken, since nothing here runs
//! the tunnels. A firmware that does not know USB4 says nothing of it.

const sdk = @import("sdk");
const exec = sdk.exec;
const st = sdk.expansion.systemtags;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const interpreter = @import("../interpreter/_interpreter.zig");
const Item = interpreter.Item;
const _start = @import("_start.zig");

/// A PCI host bridge's `_OSC`, 33DB4D5B-1FF7-401C-9657-7441C03DD766, and
/// USB4's, 23A0D13A-26AB-486C-9C5F-0FFA525A575A, in the byte order
/// ToUUID writes.
const HOST_UUID = [16]u8{ 0x5B, 0x4D, 0xDB, 0x33, 0xF7, 0x1F, 0x1C, 0x40, 0x96, 0x57, 0x74, 0x41, 0xC0, 0x3D, 0xD7, 0x66 };
const USB4_UUID = [16]u8{ 0x3A, 0xD1, 0xA0, 0x23, 0xAB, 0x26, 0x6C, 0x48, 0x9C, 0x5F, 0x0F, 0xFA, 0x52, 0x5A, 0x57, 0x5A };

/// The first word: a query, and the errors an answer reports in it - the
/// method failed, the UUID or the revision is not its, and the controls
/// asked for were not all given (which a query's answer always may be).
const OSC_QUERY: u32 = 1 << 0;
const OSC_FAILED: u32 = 1 << 1;
const OSC_UNKNOWN_UUID: u32 = 1 << 2;
const OSC_UNKNOWN_REVISION: u32 = 1 << 3;
const OSC_REFUSED = OSC_FAILED | OSC_UNKNOWN_UUID | OSC_UNKNOWN_REVISION;

/// The second word of a host bridge's: what the system supports - the
/// firmware's regions of the configuration space past its first 256
/// bytes, and MSI.
const SUPPORT_EXTENDED_CONFIG: u32 = 1 << 0;
const SUPPORT_MSI: u32 = 1 << 4;
const SUPPORT = SUPPORT_EXTENDED_CONFIG | SUPPORT_MSI;

/// The third word of a host bridge's: the controls.
const CONTROL_HOTPLUG: u32 = 1 << 0;
const CONTROL_SHPC: u32 = 1 << 1;
const CONTROL_PME: u32 = 1 << 2;
const CONTROL_AER: u32 = 1 << 3;
const CONTROL_CAPABILITY: u32 = 1 << 4;
const CONTROL_LTR: u32 = 1 << 5;
const CONTROL_DPC: u32 = 1 << 7;
const CONTROL_ALL = CONTROL_HOTPLUG | CONTROL_SHPC | CONTROL_PME | CONTROL_AER | CONTROL_CAPABILITY | CONTROL_LTR | CONTROL_DPC;
/// What the system takes of what is offered (see the top of the file).
const TAKEN = CONTROL_CAPABILITY;

/// The third word of USB4's: its four tunnels.
const USB4_TUNNELS: u32 = 0xF;

/// What the host bridge `bridge`, at `path`, grants (PCIGRANT_*), asked
/// as the top of the file says, and said.
pub fn askBridge(ab: *AcpiBase, watch: ?*const _start.Watch, bridge: *Node, path: [*:0]const u8, counts: *_start.Counts) u32 {
    const method = _start.childOf(bridge, "_OSC") orelse {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s has no _OSC: PCI Express stays the firmware's\n", .{path});
        return 0;
    };
    const offer = ask(ab, watch, method, &HOST_UUID, .{ OSC_QUERY, SUPPORT, CONTROL_ALL }, counts) orelse {
        machine.log(ab, exec.LOG_WARNING, "the host bridge %s: _OSC answered no three words\n", .{path});
        return 0;
    };
    if (offer[0] & OSC_REFUSED != 0) {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s: _OSC refused (0x%x)\n", .{ path, offer[0] & OSC_REFUSED });
        return 0;
    }
    const offered = offer[2] & CONTROL_ALL;
    const wanted = offered & TAKEN;
    if (wanted == 0) {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s: _OSC offers 0x%x, none of what the system takes\n", .{ path, offered });
        return 0;
    }
    const answer = ask(ab, watch, method, &HOST_UUID, .{ 0, SUPPORT, wanted }, counts) orelse {
        machine.log(ab, exec.LOG_WARNING, "the host bridge %s: _OSC answered no three words\n", .{path});
        return 0;
    };
    if (answer[0] & OSC_REFUSED != 0) {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s: _OSC refused 0x%x (0x%x)\n", .{ path, wanted, answer[0] & OSC_REFUSED });
        return 0;
    }
    const granted = answer[2] & wanted;
    machine.log(ab, exec.LOG_INFO, "the host bridge %s: _OSC offers 0x%x, granted 0x%x of 0x%x\n", .{ path, offered, granted, wanted });
    return grantOf(granted);
}

/// What USB4's `_OSC` would hand over, asked as a query and said, where
/// the firmware has `\_SB._OSC` and it knows USB4.
pub fn askUsb4(ab: *AcpiBase, watch: ?*const _start.Watch, system_bus: *Node, counts: *_start.Counts) void {
    const method = _start.childOf(system_bus, "_OSC") orelse return;
    const offer = ask(ab, watch, method, &USB4_UUID, .{ OSC_QUERY, 0, USB4_TUNNELS }, counts) orelse return;
    if (offer[0] & OSC_REFUSED != 0) return;
    machine.log(ab, exec.LOG_INFO, "USB4's _OSC offers the tunnels 0x%x of 0x%x: none taken, they stay the firmware's\n", .{
        offer[2] & USB4_TUNNELS, USB4_TUNNELS,
    });
}

/// What `method` answers for `uuid` and the three words `words`, at the
/// revision 1: the three words of its answer, or null where it ends with
/// an error (counted) or answers no buffer of three words.
fn ask(ab: *AcpiBase, watch: ?*const _start.Watch, method: *Node, uuid: *const [16]u8, words: [3]u32, counts: *_start.Counts) ?[3]u32 {
    const id = _start.bufferOf(ab, uuid) orelse return null;
    defer object.release(ab, id);
    var bytes: [12]u8 = undefined;
    for (words, 0..) |word, index| _start.putWord(&bytes, index, word);
    const capabilities = _start.bufferOf(ab, &bytes) orelse return null;
    defer object.release(ab, capabilities);
    const args = [_]Item{ .{ .object = id }, .{ .integer = 1 }, .{ .integer = 3 }, .{ .object = capabilities } };
    const answer = _start.evaluate(ab, watch, method, &args) catch {
        counts.failed += 1;
        return null;
    };
    defer interpreter.release(ab, answer);
    const answered = _start.bytesIn(answer) orelse return null;
    if (answered.len < 12) return null;
    return .{ _start.wordOf(answered, 0), _start.wordOf(answered, 1), _start.wordOf(answered, 2) };
}

/// The controls `control` names, as PART_PciGrant has them.
fn grantOf(control: u32) u32 {
    var grant: u32 = 0;
    if (control & CONTROL_CAPABILITY != 0) grant |= st.PCIGRANT_CAPABILITY;
    if (control & CONTROL_HOTPLUG != 0) grant |= st.PCIGRANT_HOTPLUG;
    if (control & CONTROL_PME != 0) grant |= st.PCIGRANT_PME;
    if (control & CONTROL_AER != 0) grant |= st.PCIGRANT_AER;
    if (control & CONTROL_LTR != 0) grant |= st.PCIGRANT_LTR;
    if (control & CONTROL_DPC != 0) grant |= st.PCIGRANT_DPC;
    return grant;
}
