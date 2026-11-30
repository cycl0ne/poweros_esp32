// SPDX-License-Identifier: MPL-2.0
//! EnterAcpiState: the machine put into a sleep state its firmware
//! describes - off (S5), for now.
//!
//! The firmware is told first, by the methods it has for it: `\_TTS`, the
//! state the system is going to; `\_PTS`, to prepare for it - where a
//! machine's embedded controller learns that it goes off -; and
//! `\_SI._SST`, its indicators. Then every general event is turned off
//! and every status cleared, the wake status among them - the fixed
//! events' enable bits kept, so that the clock's alarm wakes the machine
//! where SetAcpiWake turned it on -, and the two values the state's
//! `\_S5` holds are written into the control blocks, each block
//! its own: the sleep type first, and then, in a second write, with the
//! bit that enters the state, since some chipsets take the type only when
//! it is written apart from that bit.
//!
//! A machine still running after that is asked once more after ten
//! seconds, for chipsets that look at the register that seldom; one still
//! running a second after that will not go, and the call says so with its
//! events back on.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const acpi_base = @import("../acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const Register = acpi_base.Register;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const interpreter = @import("../interpreter/_interpreter.zig");
const _start = @import("../start/_start.zig");
const _events = @import("../events/_events.zig");

/// The control block's sleep type, three bits from bit 10, and the bit
/// that enters the state the type names.
const SLEEP_TYPE_SHIFT = 10;
const SLEEP_TYPE: u64 = 0x7 << SLEEP_TYPE_SHIFT;
const SLEEP_ENABLE: u64 = 1 << 13;

/// `\_SI._SST`'s value for a machine going off: its indicators off.
const INDICATORS_OFF = 0;

/// How long a machine that is still running is given before it is asked
/// again, and after that before the call gives up.
const ASK_AGAIN_MS = 10_000;
const GIVE_UP_MS = 1_000;

/// The machine put into the sleep state `state`, as its firmware
/// describes it.
///
/// SYNOPSIS:
/// ```zig
/// fn EnterAcpiState(ab: *AcpiBase, state: u32) u32
/// ```
///
/// SINCE: 1.7. LVO -52.
///
/// INPUTS:
/// - `state` - the sleep state (ACPI_STATE_*): ACPI_STATE_OFF, the one
///   this enters.
///
/// RESULT:
/// None where the machine goes off: the call does not return. Where it
/// returns, why the machine is still running - ACPIERR_NOT_STARTED, the
/// firmware's code not started; ACPIERR_NO_STATE, no `\_S5` that holds
/// two values, no control block, or another state than off;
/// ACPIERR_NOT_ENTERED, the machine asked and still running.
///
/// BEHAVIOR:
/// The firmware is told first: `\_TTS(5)` and `\_PTS(5)` where it has
/// them, and `\_SI._SST(0)`, its indicators off; a method that ends with
/// an error is said in the log, and the machine goes off all the same.
/// Then every general event is turned off and cleared, and every fixed
/// event's status - the wake status among them - cleared, so that nothing
/// raised before wakes the machine at once; the fixed events' enable bits
/// are kept, so that the clock's alarm, where SetAcpiWake turned it on,
/// wakes the machine as it comes. `\_S5`'s two values - a
/// package's first two integers, or the two low bytes of a single one -
/// are written into the two control blocks as their sleep type, the
/// first into the first and the second into the second, and then again
/// with the bit that enters the state; the rest of each block is kept.
/// Nothing is asked of the drives: the caller has stopped them.
///
/// A machine still running ten seconds after the write is asked again,
/// and one still running a second after that is given its events back,
/// and the call answers ACPIERR_NOT_ENTERED.
///
/// CONTEXT:
/// - Waits: for the namespace, while another reads or changes it; for as
///   long as the firmware's methods take; up to eleven seconds where the
///   machine does not go off.
/// - Interrupts: no - from a task.
/// - Locks: takes the namespace for itself, and holds the event server
///   off for the two writes.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// It is a service's to call - power.resource's PowerOff, on a machine
/// whose firmware describes its sleep states - and not a program's: a
/// program turns the machine off through power.resource, which stops the
/// drives first and goes another way where there is no `\_S5`.
///
/// BUGS:
/// The sleeping states S1 to S4 are not entered: ACPIERR_NO_STATE. A
/// machine that leaves its control blocks out of the fixed description
/// and has sleep registers of its own instead is not put to sleep either.
///
/// SEE ALSO:
/// `StartAcpi`, `SetAcpiWake`, power.resource's `PowerOff`
///
/// EXAMPLES:
/// ```zig
/// const why = ab.EnterAcpiState(acpi.ACPI_STATE_OFF);
/// // still here: why says what kept the machine on
/// ```
pub fn EnterAcpiState(ab: *AcpiBase, state: u32) u32 {
    if (state != acpi.ACPI_STATE_OFF) return acpi.ACPIERR_NO_STATE;
    if (!ab.started) return acpi.ACPIERR_NOT_STARTED;
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    const root = ab.root orelse return acpi.ACPIERR_NOT_STARTED;
    if (ab.control[0].address == 0) return acpi.ACPIERR_NO_STATE;
    const types = sleepTypes(ab, root) orelse {
        machine.log(ab, exec.LOG_WARNING, "off: the firmware has no \\_S5 that holds two values: not entered\n", .{});
        return acpi.ACPIERR_NO_STATE;
    };
    tell(ab, root, "_TTS", state);
    tell(ab, root, "_PTS", state);
    if (_start.childOf(root, "_SI_")) |indicators| tell(ab, indicators, "_SST", INDICATORS_OFF);
    machine.log(ab, exec.LOG_INFO, "off: \\_S5's 0x%x and 0x%x into the control blocks\n", .{ @as(u32, @intCast(types.first)), @as(u32, @intCast(types.second)) });
    _events.silence(ab);
    enter(ab, types);
    ab.machine.sleep(ab, ASK_AGAIN_MS);
    enter(ab, types);
    ab.machine.sleep(ab, GIVE_UP_MS);
    _events.restore(ab);
    machine.log(ab, exec.LOG_WARNING, "off: the machine is still running after \\_S5 was written twice\n", .{});
    return acpi.ACPIERR_NOT_ENTERED;
}

/// The two sleep types, the control blocks' first and second.
const Types = struct { first: u64, second: u64 };

/// `\_S5`'s two values: a package's first two integers, or the two low
/// bytes of the one integer a package of one holds; null where it has
/// neither.
fn sleepTypes(ab: *AcpiBase, root: *Node) ?Types {
    const node = _start.childOf(root, "_S5_") orelse return null;
    const answer = _start.evaluate(ab, null, node, &.{}) catch return null;
    defer interpreter.release(ab, answer);
    const held = switch (answer) {
        .object => |held| held,
        else => return null,
    };
    const package = switch (held.value) {
        .package => |package| package,
        else => return null,
    };
    if (package.count == 0) return null;
    const first = integerOf(package.elements[0]) orelse return null;
    if (package.count == 1) return .{ .first = first & 0x7, .second = (first >> 8) & 0x7 };
    const second = integerOf(package.elements[1]) orelse return null;
    return .{ .first = first & 0x7, .second = second & 0x7 };
}

fn integerOf(element: ?*object.Object) ?u64 {
    const held = element orelse return null;
    return switch (held.value) {
        .integer => |value| value,
        else => null,
    };
}

/// The method `name` under `scope` run with `value`, where the firmware
/// has it; an error said, and gone past.
fn tell(ab: *AcpiBase, scope: *Node, comptime name: *const [4:0]u8, value: u64) void {
    const method = _start.childOf(scope, name) orelse return;
    const answer = _start.evaluate(ab, null, method, &.{.{ .integer = value }}) catch |err| {
        machine.log(ab, exec.LOG_WARNING, "off: %s ended with an error (%s), and the machine goes off all the same\n", .{ @as([*:0]const u8, name), @errorName(err).ptr });
        return;
    };
    interpreter.release(ab, answer);
}

/// The sleep types written into the control blocks, the first block's
/// value read and kept but for the type and the bit: then again with the
/// bit, the event server held off for both.
fn enter(ab: *AcpiBase, types: Types) void {
    var kept: u64 = 0;
    if (!access(ab, ab.control[0], false, &kept)) return;
    kept &= ~(SLEEP_TYPE | SLEEP_ENABLE);
    ab.machine.holdServer(ab);
    defer ab.machine.releaseServer(ab);
    write(ab, types, kept);
    write(ab, types, kept | SLEEP_ENABLE);
}

/// `value` with each block's sleep type into the control blocks: the
/// first, and the second where the machine has one.
fn write(ab: *AcpiBase, types: Types, value: u64) void {
    var first = value | (types.first << SLEEP_TYPE_SHIFT);
    _ = access(ab, ab.control[0], true, &first);
    if (ab.control[1].address == 0) return;
    var second = value | (types.second << SLEEP_TYPE_SHIFT);
    _ = access(ab, ab.control[1], true, &second);
}

fn access(ab: *AcpiBase, register: Register, write_it: bool, value: *u64) bool {
    const request: machine.Access = .{ .space = register.space, .address = register.address, .width = register.width, .write = write_it };
    return ab.machine.access(ab, &request, value);
}
