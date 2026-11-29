// SPDX-License-Identifier: MPL-2.0
//! The firmware's own code, through acpi.resource: the power button the
//! machine's tables describe where it is not the chipset's fixed one, and
//! the off state they describe.
//!
//! **The button** is then a device (PNP0C0C), and the firmware's code
//! says a press by notifying it with 0x80 - from the method an event
//! runs, the embedded controller's query, or a pin's. The resource's task
//! asks to be told of every notification (AddAcpiNotify) and takes such a
//! one for a press, as the fixed button's server would wake it. A sleep
//! button (PNP0C0E) is heard and said in the log; what pressing it does
//! is the sleep states'.
//!
//! **What the tables describe is there only once their code is started**,
//! by StartAcpi, which a program runs after the cold start. The start's
//! own notification says so (ACPI_NOTIFY_STARTED), and the button and
//! the off state are looked for then - and at once as the task asks,
//! where the code was started before it.
//!
//! **Off** is the state `\_S5` describes, entered by acpi.resource
//! (EnterAcpiState), which tells the firmware first: what it looks
//! after, an embedded controller among it, learns that the machine goes
//! off. Where the code was never started, or has no such state, it
//! answers so, and the machine goes off by the firmware's own call
//! (`machine/_machine.zig`).

const sdk = @import("sdk");
const exec = sdk.exec;
const power = sdk.resources.power;
const acpi = sdk.resources.acpi;
const AcpiBase = acpi.AcpiBase;
const PowerBase = @import("../power_base.zig").PowerBase;

/// The ids the button and the sleep button are described by.
const POWER_BUTTON = "PNP0C0C";
const SLEEP_BUTTON = "PNP0C0E";
/// What the firmware's code notifies a button with when it is pressed.
const PRESSED = acpi.ACPI_NOTIFY_DEVICE_SPECIFIC;

/// acpi.resource, where the machine has firmware code to run; null on
/// every other.
pub fn open(pb: *PowerBase) ?*AcpiBase {
    const resource = pb.sys_base.OpenResource(acpi.ACPINAME) orelse return null;
    return @ptrCast(@alignCast(resource));
}

/// The task told of every notification with `pb.notice_signal`, and the
/// button and the off state looked for, in case the code was started
/// already. From the task, before anything can wake it.
pub fn listen(pb: *PowerBase) void {
    const ab = pb.acpi orelse return;
    pb.acpi_notify = ab.AddAcpiNotify(null, &pb.task, pb.notice_signal);
    if (pb.acpi_notify == null) return;
    look(pb, ab);
}

/// Every notification that waits taken: whether one of them was a press
/// of the button. The start's notification has the button and the off
/// state looked for; the sleep button's press is said.
pub fn heard(pb: *PowerBase) bool {
    const ab = pb.acpi orelse return false;
    const notify = pb.acpi_notify orelse return false;
    var pressed = false;
    var notice: acpi.AcpiNotice = .{};
    while (ab.NextAcpiNotify(notify, &notice)) {
        if (notice.value == acpi.ACPI_NOTIFY_STARTED) {
            look(pb, ab);
            continue;
        }
        if (notice.value != PRESSED) continue;
        const node = notice.node orelse continue;
        if (isA(ab, node, POWER_BUTTON)) {
            pressed = true;
        } else if (isA(ab, node, SLEEP_BUTTON)) {
            exec.klog(pb.sys_base, exec.LOG_INFO, "power: the sleep button was pressed\n", .{});
        }
    }
    return pressed;
}

/// The machine into the off state its firmware describes. It returns
/// where the firmware's code was not started, describes no such state,
/// or was asked and left the machine running: acpi.resource has said
/// which in the log.
pub fn off(pb: *PowerBase) void {
    const ab = pb.acpi orelse return;
    _ = ab.EnterAcpiState(acpi.ACPI_STATE_OFF);
}

/// What the started code describes taken into the abilities: a button
/// that is a device, and the off state. Each is said once, as it is
/// first found.
fn look(pb: *PowerBase, ab: *AcpiBase) void {
    if (pb.abilities & power.POWERF_BUTTON == 0 and ab.NextAcpiDevice(null, POWER_BUTTON) != null) {
        pb.abilities |= power.POWERF_BUTTON;
        exec.klog(pb.sys_base, exec.LOG_INFO, "power: the power button the firmware describes is heard\n", .{});
    }
    if (pb.abilities & power.POWERF_OFF == 0 and ab.FindAcpiNode(null, "\\_S5_") != null) {
        pb.abilities |= power.POWERF_OFF;
    }
}

/// Whether `node` is one of the devices that are there with `id`.
fn isA(ab: *AcpiBase, node: *acpi.AcpiNode, id: [*:0]const u8) bool {
    var at = ab.NextAcpiDevice(null, id);
    while (at) |device| : (at = ab.NextAcpiDevice(device, id)) {
        if (device == node) return true;
    }
    return false;
}
