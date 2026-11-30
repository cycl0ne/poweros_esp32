// SPDX-License-Identifier: MPL-2.0
//! StartAcpi: the firmware's tables loaded into the namespace, and the
//! machine started as the firmware asks to be.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const tables = @import("../tables/_tables.zig");
const _start = @import("_start.zig");

/// The firmware's tables loaded, and the machine started.
///
/// SYNOPSIS:
/// ```zig
/// fn StartAcpi(ab: *AcpiBase) u32
/// ```
///
/// SINCE: 1.3. LVO -20.
///
/// INPUTS:
/// None.
///
/// RESULT:
/// ACPIERR_OK where the machine is started, by this call or by one
/// before it; ACPIERR_NO_TABLES where the machine has no firmware tables
/// of bytecode; ACPIERR_NO_MODE where it would not enter ACPI mode;
/// ACPIERR_NO_MEMORY where the resource had no memory for its namespace.
///
/// BEHAVIOR:
/// Until this call the namespace holds the names it starts with alone,
/// and nothing of the firmware's has run: cold start only finds the
/// tables. The call loads them - the DSDT, then each SSDT and PSDT in
/// the root's order, the code at each table's own level run as it loads
/// - and says in the log what loading found. Then it starts the machine
/// in the order the firmware is written for: the machine in ACPI mode,
/// `\_PIC(1)`, `\_INI` and `\_SB._INI`, memory, the ports and PCI's
/// configuration space connected - the `_REG`s of the regions of PCI's
/// configuration space run -, each device's, processor's and thermal
/// zone's `_STA` and, where that says it is present, its `_INI`, in the
/// namespace's order, `\_SB._OSC` asked for the platform's capabilities
/// the system has - the cores' speed by their `_CPC` among them -, and
/// last each processor's `_CST` and `_CPC` read: the idle states the one
/// describes handed to the processor's core (platform.resource's
/// SetIdleStates), which rests in them from then on, and the frequencies
/// the other gives its levels (SetSpeedScale), after which the system sets
/// the core's speed. The log says what the start did, what `\_SB._OSC`
/// granted, and how many cores were handed idle states and a scale.
///
/// A method that ends with an error is said in the log, and the start
/// goes on with the next. A machine that would not enter ACPI mode has
/// its tables loaded and nothing of theirs run; a later call asks for
/// the mode again, and loads nothing twice.
///
/// CONTEXT:
/// - Waits: for the firmware's methods, which may sleep, wait for the
///   machine, or take seconds; for a start another task has under way.
/// - Interrupts: no.
/// - Locks: takes the namespace for itself, given up while a method
///   sleeps.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is handed over.
///
/// NOTES:
/// The firmware's methods reach the machine's hardware, and one that
/// goes wrong can stop the machine. `C:Acpi START` writes
/// ENVARC:Sys/acpi.trying before it calls this and deletes it after, so
/// that a start that never came back is not tried again by itself.
///
/// Each method is said in the log at the debug level before it runs,
/// which `C:Log LEVEL debug` keeps: the last such line of a start that
/// never came back names the method it stopped in.
///
/// BUGS:
/// The machine's events are not heard yet: once it is in ACPI mode, what
/// the firmware reports through them - a button pressed, the embedded
/// controller's requests - waits for nobody.
///
/// SEE ALSO:
/// `EvaluateAcpi`, `NextAcpiDevice`, platform.resource's `GetIdleStates`
/// and `GetCoreSpeed`
///
/// EXAMPLES:
/// ```zig
/// const err = ab.StartAcpi();
/// if (err != acpi.ACPIERR_OK) {
///     // not started; the log says why
/// }
/// ```
pub fn StartAcpi(ab: *AcpiBase) u32 {
    const sys = ab.sys_base;
    sys.ObtainSemaphore(&ab.starting);
    defer sys.ReleaseSemaphore(&ab.starting);
    if (ab.started) return acpi.ACPIERR_OK;
    if (ab.root == null) return acpi.ACPIERR_NO_MEMORY;
    const root = hardware_acpi.rootAt(ab.firmware) orelse return acpi.ACPIERR_NO_TABLES;
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    if (ab.tables == 0) {
        _start.facts(ab);
        tables.loadFirmware(ab, &root);
        sayLoaded(ab);
        if (ab.tables == 0) return acpi.ACPIERR_NO_TABLES;
    }
    const answer = _start.run(ab, null);
    if (answer == acpi.ACPIERR_OK) ab.started = true;
    return answer;
}

/// What loading found, in one line for the whole: the interpreter said
/// each name defined again, each scope that is not there and each term
/// it cannot read as it met them.
fn sayLoaded(ab: *AcpiBase) void {
    const loaded = ab.loaded;
    machine.log(ab, exec.LOG_INFO, "%u tables, %u names; %u terms outside a method run, %u of them ended early; %u defined again, %u not there, %u not known, %u broken\n", .{
        @as(u32, ab.tables), loaded.names, loaded.code, loaded.failed, loaded.again, loaded.missing, loaded.unknown, loaded.broken,
    });
}
