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
//!
//! **Back on at a time** is the clock's alarm, set on the clock's own
//! count (battclock.resource) and turned on as what wakes the machine
//! from that state (SetAcpiWake): where the fixed event block reports the
//! alarm, which the start's events say. The machine going off with a wake
//! set checks the clock first: an alarm less than two seconds ahead
//! would come before the machine is off and only come round again a day,
//! a month or a year later, so it is taken away and the machine goes off
//! without it.

const sdk = @import("sdk");
const exec = sdk.exec;
const power = sdk.resources.power;
const acpi = sdk.resources.acpi;
const battclock = sdk.resources.battclock;
const AcpiBase = acpi.AcpiBase;
const BattClockBase = battclock.BattClockBase;
const PowerBase = @import("../power_base.zig").PowerBase;

/// The ids the button and the sleep button are described by.
const POWER_BUTTON = "PNP0C0C";
const SLEEP_BUTTON = "PNP0C0E";
/// What the firmware's code notifies a button with when it is pressed.
const PRESSED = acpi.ACPI_NOTIFY_DEVICE_SPECIFIC;
/// How far ahead of the clock a wake has to be as the machine goes off:
/// the firmware's methods and the writes that put it off take well under
/// a second.
const WAKE_LEAD: u32 = 2;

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
    keepWake(pb);
    _ = ab.EnterAcpiState(acpi.ACPI_STATE_OFF);
}

/// The machine woken `seconds` from now once it is off: the clock's alarm
/// set to the clock's own date that far on, and the firmware's code told
/// to wake the machine on it. 0 takes both away. POWERERR_*; under the
/// resource's semaphore.
pub fn wake(pb: *PowerBase, seconds: u32) u32 {
    if (seconds == 0) {
        forget(pb);
        return power.POWERERR_OK;
    }
    if (pb.abilities & power.POWERF_WAKE == 0) return power.POWERERR_NO_WAKE;
    const ab = pb.acpi orelse return power.POWERERR_NO_WAKE;
    const clock = clockOf(pb) orelse return power.POWERERR_NO_WAKE;
    const now = clock.ReadBattClock();
    if (now == 0) return power.POWERERR_NO_WAKE;
    const at = now +| seconds;
    switch (clock.WriteBattAlarm(at)) {
        battclock.BATTALARM_SET => {},
        battclock.BATTALARM_FAR => return power.POWERERR_TOO_FAR,
        else => {
            forget(pb);
            return power.POWERERR_NO_WAKE;
        },
    }
    pb.wake_at = at;
    if (ab.SetAcpiWake(acpi.ACPI_WAKEF_ALARM) != acpi.ACPIERR_OK) {
        forget(pb);
        return power.POWERERR_NO_WAKE;
    }
    return power.POWERERR_OK;
}

/// A wake taken away: the clock's alarm, and the machine's waking on it.
/// Nothing is touched where none was set, so that an alarm the firmware
/// set for itself stays.
fn forget(pb: *PowerBase) void {
    if (pb.wake_at == 0) return;
    pb.wake_at = 0;
    if (clockOf(pb)) |clock| _ = clock.WriteBattAlarm(0);
    if (pb.acpi) |ab| _ = ab.SetAcpiWake(0);
}

/// A wake looked at as the machine goes off: said, where it is still far
/// enough ahead; taken away and said, where it is not.
fn keepWake(pb: *PowerBase) void {
    const sys = pb.sys_base;
    sys.ObtainSemaphore(&pb.lock);
    defer sys.ReleaseSemaphore(&pb.lock);
    if (pb.wake_at == 0) return;
    const now = if (clockOf(pb)) |clock| clock.ReadBattClock() else 0;
    if (now != 0 and now +| WAKE_LEAD < pb.wake_at) {
        exec.klog(sys, exec.LOG_INFO, "power: off, the clock's alarm to wake the machine in %u s\n", .{pb.wake_at - now});
        return;
    }
    exec.klog(sys, exec.LOG_WARNING, "power: the wake's time has come before the machine is off: it goes off without it\n", .{});
    forget(pb);
}

/// battclock.resource, which keeps the clock whose alarm wakes the
/// machine; null where there is none.
fn clockOf(pb: *PowerBase) ?*BattClockBase {
    const resource = pb.sys_base.OpenResource(battclock.BATTCLOCKNAME) orelse return null;
    return @ptrCast(@alignCast(resource));
}

/// Whether the clock's alarm can wake the machine from its off state:
/// the fixed event block reports it - it is among the fixed events the
/// start answers, which come first - and the clock holds a date to count
/// an alarm from.
fn alarmWakes(pb: *PowerBase, ab: *AcpiBase) bool {
    var events: [3]acpi.AcpiEvent = undefined;
    const listed = @min(ab.GetAcpiEvents(&events, events.len), events.len);
    for (events[0..listed]) |event| {
        if (event.kind != acpi.ACPI_EVENT_FIXED or event.number != acpi.ACPI_FIXED_RTC) continue;
        const clock = clockOf(pb) orelse return false;
        return clock.ReadBattClock() != 0;
    }
    return false;
}

/// What the started code describes taken into the abilities: a button
/// that is a device, the off state, and the clock's alarm waking the
/// machine from it. The button and the wake are said once, as they are
/// first found.
fn look(pb: *PowerBase, ab: *AcpiBase) void {
    if (pb.abilities & power.POWERF_BUTTON == 0 and ab.NextAcpiDevice(null, POWER_BUTTON) != null) {
        pb.abilities |= power.POWERF_BUTTON;
        exec.klog(pb.sys_base, exec.LOG_INFO, "power: the power button the firmware describes is heard\n", .{});
    }
    if (ab.FindAcpiNode(null, "\\_S5_") == null) return;
    pb.abilities |= power.POWERF_OFF;
    if (pb.abilities & power.POWERF_WAKE == 0 and alarmWakes(pb, ab)) {
        pb.abilities |= power.POWERF_WAKE;
        exec.klog(pb.sys_base, exec.LOG_INFO, "power: the clock's alarm wakes the machine from off\n", .{});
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
