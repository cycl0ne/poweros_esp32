// SPDX-License-Identifier: MIT
//! EVENTS and WATCH: the machine's events acpi.resource serves, and the
//! notifications the firmware's code sends, as they are sent.
//!
//! **EVENTS** is a line for each event the resource serves
//! (GetAcpiEvents): the fixed ones first - the shared lock given back,
//! the sleep button, the clock's alarm - by name, then each general
//! event by its number; for each its method (`_L19`, `_E02`; `_Qxx`
//! for the embedded controller's, which runs the method each of the
//! controller's answers names; a dash where it has none), whether it is
//! one that wakes the machine and is left off while it runs, whether it
//! is on, and how many times it was raised since the start.
//!
//! **WATCH** asks to be told of every notification (AddAcpiNotify for
//! all nodes) and prints each as it comes: the node's path, the value,
//! and what the value means where every kind of node gives it the same
//! meaning. Ctrl-C ends it.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const acpi = sdk.resources.acpi;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;
const Printf = dos.stdio.Printf;
const resourceOf = @import("start.zig").resourceOf;

/// Room for a path, as acpi.resource writes one.
const PATH_ROOM = 160;

/// The most events listed: both blocks of a machine with as many general
/// events as their numbers reach, and the three fixed ones.
const MOST_EVENTS = 259;

// --- EVENTS ----------------------------------------------------------------------------

/// EVENTS: the command's return code.
pub fn events(sys: *ExecBase, dl: *DosBase) i32 {
    const ab = resourceOf(sys) orelse {
        _ = dl.PutStr("no acpi.resource: this machine has no firmware events\n");
        return dos.RETURN_WARN;
    };
    const list = sys.AllocVec(MOST_EVENTS * @sizeOf(acpi.AcpiEvent), exec.MEMF_ANY) orelse {
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, null);
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(list);
    const found: [*]acpi.AcpiEvent = @ptrCast(@alignCast(list));
    const total = ab.GetAcpiEvents(found, MOST_EVENTS);
    if (total == 0) {
        if (ab.IsAcpiStarted()) {
            _ = dl.PutStr("no events: the machine reports none\n");
        } else {
            _ = dl.PutStr("no events: the firmware's code is not started (Acpi START)\n");
        }
        return dos.RETURN_WARN;
    }
    _ = dl.PutStr("event         method  wakes  on   raised\n");
    for (found[0..@min(total, MOST_EVENTS)]) |event| {
        const wakes: [*:0]const u8 = if (event.flags & acpi.ACPI_EVENTF_WAKE != 0) "wakes" else "-";
        const on: [*:0]const u8 = if (event.flags & acpi.ACPI_EVENTF_ENABLED != 0) "on" else "-";
        if (event.kind == acpi.ACPI_EVENT_FIXED) {
            _ = Printf(dl, "%-13s %-7s %-6s %-4s %u\n", .{ fixedName(event.number), @as([*:0]const u8, "-"), wakes, on, event.raised });
            continue;
        }
        const method = methodName(event);
        _ = Printf(dl, "GPE 0x%02x      %-7s %-6s %-4s %u\n", .{ @as(u32, event.number), @as([*:0]const u8, &method), wakes, on, event.raised });
    }
    if (total > MOST_EVENTS) _ = Printf(dl, "and %u more\n", .{total - MOST_EVENTS});
    return dos.RETURN_OK;
}

fn fixedName(number: u16) [*:0]const u8 {
    return switch (number) {
        acpi.ACPI_FIXED_GLOBAL_LOCK => "lock given",
        acpi.ACPI_FIXED_SLEEP_BUTTON => "sleep button",
        acpi.ACPI_FIXED_RTC => "clock alarm",
        else => "fixed",
    };
}

/// The method's name, as the firmware names it after the event: `_L`
/// for a level one, `_E` for an edge one, then its number in two
/// hexadecimal digits; `_Qxx` for the embedded controller's, which runs
/// the method each of the controller's answers names; a dash where it
/// has none.
fn methodName(event: acpi.AcpiEvent) [4:0]u8 {
    if (event.flags & acpi.ACPI_EVENTF_CONTROLLER != 0) return .{ '_', 'Q', 'x', 'x' };
    if (event.flags & acpi.ACPI_EVENTF_METHOD == 0 or event.number > 0xFF) return .{ '-', 0, 0, 0 };
    const kind: u8 = if (event.flags & acpi.ACPI_EVENTF_LEVEL != 0) 'L' else 'E';
    return .{ '_', kind, hexDigit(@intCast(event.number >> 4)), hexDigit(@intCast(event.number & 0x0F)) };
}

fn hexDigit(value: u4) u8 {
    return "0123456789ABCDEF"[value];
}

// --- WATCH -----------------------------------------------------------------------------

/// WATCH: the command's return code.
pub fn watch(sys: *ExecBase, dl: *DosBase) i32 {
    const ab = resourceOf(sys) orelse {
        _ = dl.PutStr("no acpi.resource: this machine has no firmware code to watch\n");
        return dos.RETURN_WARN;
    };
    const bit = sys.AllocSignal(-1);
    if (bit < 0) {
        _ = dl.PutStr("no signal free to be told with\n");
        return dos.RETURN_FAIL;
    }
    defer sys.FreeSignal(bit);
    const told_signal = @as(u32, 1) << @intCast(bit);
    const request = ab.AddAcpiNotify(null, sys.FindTask(null).?, told_signal) orelse {
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, null);
        return dos.RETURN_FAIL;
    };
    defer ab.RemAcpiNotify(request);
    _ = dl.PutStr("the firmware's notifications, as they are sent - Ctrl-C ends it\n");
    while (true) {
        const got = sys.Wait(told_signal | exec.SIGBREAKF_CTRL_C);
        var told: acpi.AcpiNotice = .{};
        while (ab.NextAcpiNotify(request, &told)) show(ab, dl, &told);
        if (got & exec.SIGBREAKF_CTRL_C != 0) break;
    }
    _ = dl.PrintFault(dos.ERROR_BREAK, null);
    return dos.RETURN_OK;
}

/// One notification's line: the node's path, the value, and its meaning.
fn show(ab: *AcpiBase, dl: *DosBase, told: *const acpi.AcpiNotice) void {
    if (told.missed != 0) _ = Printf(dl, "(%u before this one were not kept)\n", .{told.missed});
    var path: [PATH_ROOM]u8 = undefined;
    _ = ab.GetAcpiPath(told.node, &path, PATH_ROOM);
    _ = Printf(dl, "%s  0x%02x  %s\n", .{ @as([*:0]const u8, @ptrCast(&path)), told.value, meaningOf(told.value) });
}

/// What a value means where every kind of node gives it the same
/// meaning.
fn meaningOf(value: u32) [*:0]const u8 {
    return switch (value) {
        acpi.ACPI_NOTIFY_BUS_CHECK => "check the bus",
        acpi.ACPI_NOTIFY_DEVICE_CHECK => "check the device",
        acpi.ACPI_NOTIFY_DEVICE_WAKE => "it woke the machine",
        acpi.ACPI_NOTIFY_EJECT_REQUEST => "asked to be ejected",
        acpi.ACPI_NOTIFY_DEVICE_CHECK_LIGHT => "check the device, not what is below it",
        acpi.ACPI_NOTIFY_FREQUENCY_MISMATCH => "it cannot run at the bus's frequency",
        acpi.ACPI_NOTIFY_BUS_MODE_MISMATCH => "it cannot run in the bus's mode",
        acpi.ACPI_NOTIFY_POWER_FAULT => "its power failed",
        acpi.ACPI_NOTIFY_CAPABILITIES_CHECK => "its capabilities changed",
        acpi.ACPI_NOTIFY_LOCATION_CHECK => "where it is changed",
        acpi.ACPI_NOTIFY_LOCALITY_UPDATE => "its distances changed",
        acpi.ACPI_NOTIFY_SHUTDOWN_REQUEST => "the machine is asked to go off",
        acpi.ACPI_NOTIFY_AFFINITY_UPDATE => "its affinity changed",
        acpi.ACPI_NOTIFY_MEMORY_UPDATE => "its memory changed",
        acpi.ACPI_NOTIFY_DISCONNECT_RECOVER => "it was disconnected and is to be recovered",
        acpi.ACPI_NOTIFY_STARTED => "the firmware's code is started",
        else => if (value >= acpi.ACPI_NOTIFY_DEVICE_SPECIFIC) "the node's kind's own" else "-",
    };
}
