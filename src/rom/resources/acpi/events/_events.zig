// SPDX-License-Identifier: MPL-2.0
//! The machine's events: what its hardware reports on the one line the
//! fixed description names, and the firmware's methods that answer them.
//!
//! **The fixed events** are bits of the fixed event block - a status bit
//! in its first half, set by the hardware and cleared by writing it back,
//! and an enable bit in its second, which lets the status raise the line.
//! The resource answers three: the firmware giving back the lock it
//! shares with the system, where the machine has that lock; the sleep
//! button, where it is fixed hardware rather than a device the bytecode
//! describes; and the clock's alarm, where the block reports it. The
//! power button is power.resource's, and its bits are never touched here.
//! The start clears the three and turns on the first two; the clock's
//! alarm is only turned on to wake the machine at a time (SetAcpiWake),
//! its status cleared first. A sleep state keeps it on, since entering
//! one leaves the fixed enable bits as they are; an alarm that comes
//! while the machine runs is said and turns it off, the wake it was for
//! past.
//!
//! **The general events** are the bits of the two general event blocks,
//! a status register and an enable register for each eight, numbered
//! from 0 across the first block and from the second block's base across
//! the second. The firmware's method for one is under `\_GPE`: `_Lxx`
//! for an event raised for as long as its cause lasts, `_Exx` for one
//! raised once as it begins, xx its number in hexadecimal. A device's
//! `_PRW` names the event that wakes the machine for it - whether the
//! device is there or not, since one that comes later wakes it with the
//! same event -: such an event, and one without a method, is left off
//! while the machine runs. The buttons and the lid are the exception:
//! their events also tell of a press, or of the lid closed, while the
//! machine runs, and stay events of the running machine. The start
//! turns every event off and clears it, puts the server on the line,
//! and then turns on each event with a method that wakes nothing.
//!
//! **The embedded controller's event** (its `_GPE`, or the ECDT's) is
//! raised once each time the controller's status changes, whatever the
//! firmware's methods say of it, and is on whether a `_PRW` names it or
//! not: what it runs is the controller's queries, each the method the
//! controller's answer names, in place of a method under `\_GPE`
//! (`ec/_ec.zig`).
//!
//! **An event served**: the server reads each status register that has
//! an event turned on with its enable register, turns off what was
//! raised - so that it does not raise the line again before its method
//! has run -, clears an edge one's status at once and marks it for the
//! task (`serve`). The task runs each marked event's method, clears a
//! level one's status after it - its cause dealt with - and turns it on
//! again (`dispatch`). What a method's Notify says reaches whoever asked
//! (`interpreter/notice.zig`).
//!
//! The registers are reached through the machine's `access`: a fixed
//! block's halves as two bytes, a general block's registers a byte each.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const acpi_base = @import("../acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const Events = acpi_base.Events;
const Register = acpi_base.Register;
const Gpe = acpi_base.Gpe;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const interpreter = @import("../interpreter/_interpreter.zig");
const _start = @import("../start/_start.zig");
const identifies = @import("../namespace/nextacpidevice.zig").identifies;
const _ec = @import("../ec/_ec.zig");

/// The fixed events' bits: those the resource answers, and the timer's
/// overflow, which nothing wants and the start turns off.
pub const GLOBAL_LOCK: u16 = @as(u16, 1) << @intCast(acpi.ACPI_FIXED_GLOBAL_LOCK);
pub const SLEEP_BUTTON: u16 = @as(u16, 1) << @intCast(acpi.ACPI_FIXED_SLEEP_BUTTON);
pub const RTC: u16 = @as(u16, 1) << @intCast(acpi.ACPI_FIXED_RTC);
const TIMER: u16 = 1 << 0;
/// Every fixed event's status bit - the timer, bus masters, the lock, the
/// two buttons, the clock, a PCI Express wake and the wake status: what
/// is cleared before a sleep state is entered.
const ALL_FIXED_STATUS: u16 = 0xC731;

/// The fixed events the resource answers, in the order their counts are
/// kept (`Events.fixed_raised`).
pub const FIXED = [_]u16{ acpi.ACPI_FIXED_GLOBAL_LOCK, acpi.ACPI_FIXED_SLEEP_BUTTON, acpi.ACPI_FIXED_RTC };

/// The power button, the lid and the sleep button the bytecode
/// describes: their `_PRW`'s event is one of the running machine too.
const RUNNING_WAKES = [_][*:0]const u8{ "PNP0C0C", "PNP0C0D", "PNP0C0E" };

// --- what the fixed description says ---------------------------------------------

/// The blocks, out of the fixed description, and which fixed events are
/// the resource's: before the tables load, the shared lock's control
/// structure read (`ab.firmware_lock`).
pub fn facts(ab: *AcpiBase, fixed: *const hardware_acpi.Fadt) void {
    const events = &ab.events;
    events.fixed = .{ halvesOf(fixed.pm1a_evt_blk, fixed.pm1_evt_len), halvesOf(fixed.pm1b_evt_blk, fixed.pm1_evt_len) };
    events.general = .{ blockOf(fixed.gpe0_blk, fixed.gpe0_blk_len, 0), blockOf(fixed.gpe1_blk, fixed.gpe1_blk_len, fixed.gpe1_base) };
    if (events.fixed[0].status.address == 0) return;
    var served: u16 = 0;
    if (ab.firmware_lock != 0) served |= GLOBAL_LOCK;
    if (fixed.flags & hardware_acpi.FLAG_SLP_BUTTON == 0) served |= SLEEP_BUTTON;
    if (fixed.flags & hardware_acpi.FLAG_FIX_RTC == 0) served |= RTC;
    events.fixed_served = served;
}

/// A fixed event block's two halves, each a register of two bytes: the
/// status bits are the first sixteen of the first half, the enable bits
/// the first sixteen of the second.
fn halvesOf(block: hardware_acpi.Register, length: u8) acpi_base.EventRegisters {
    if (!block.present() or length < 4) return .{};
    const status: Register = .{ .address = block.address, .space = block.space_id, .width = 2 };
    var enable = status;
    enable.address += length / 2;
    return .{ .status = status, .enable = enable };
}

/// A general event block: half its bytes status registers, half enable
/// registers.
fn blockOf(block: hardware_acpi.Register, length: u8, first: u8) acpi_base.GeneralBlock {
    if (!block.present() or length < 2) return .{};
    return .{ .address = block.address, .space = block.space_id, .registers = length / 2, .base = first };
}

// --- the start's step ------------------------------------------------------------

/// What the step found.
const Found = struct {
    /// Events with a method, those of them a `_PRW` names, and those
    /// turned on - the embedded controller's among the last.
    methods: u32 = 0,
    wake: u32 = 0,
    enabled: u32 = 0,
    /// Methods under `\_GPE` for an event the blocks do not have, and
    /// `_PRW`s naming an event of another block than the fixed
    /// description's.
    outside: u32 = 0,
    elsewhere: u32 = 0,
};

/// The events found and served, as the start's last step: the general
/// events' methods found, the wake events marked, the embedded
/// controller's marked, everything turned off and cleared, the server put
/// on the line, and then the events with a method that wake nothing and
/// the controller's turned on, with the fixed events the
/// resource answers. A machine without the blocks has none; one the
/// board names no line for, or whose task does not start, has them all
/// left off. Said in the log.
pub fn start(ab: *AcpiBase, watch: ?*const _start.Watch, root: *Node, counts: *_start.Counts) void {
    const events = &ab.events;
    if (events.fixed[0].status.address == 0 and events.general[0].registers == 0 and events.general[1].registers == 0) return;
    if (!makeTable(ab)) {
        machine.log(ab, exec.LOG_WARNING, "events: no memory for their table: none served\n", .{});
        return;
    }
    var found: Found = .{};
    findMethods(ab, root, &found);
    findWakes(ab, watch, root, counts, &found);
    markController(ab);
    quiet(ab);
    if (events.line == 0) {
        machine.log(ab, exec.LOG_WARNING, "events: the board names no line for them: none served\n", .{});
        return;
    }
    if (!ab.machine.startEvents(ab, events.line)) {
        machine.log(ab, exec.LOG_WARNING, "events: their task did not start: none served\n", .{});
        return;
    }
    events.serving = true;
    turnOn(ab, &found);
    machine.log(ab, exec.LOG_INFO, "events: %u general, %u with a method, %u waking the machine, %u on; fixed events on 0x%x; on line %u\n", .{
        events.count, found.methods, found.wake, found.enabled, @as(u32, events.fixed_enabled), events.line,
    });
    if (found.outside + found.elsewhere != 0) {
        machine.log(ab, exec.LOG_INFO, "events: %u methods for events the blocks do not have, %u _PRWs naming another block's\n", .{ found.outside, found.elsewhere });
    }
}

/// The table of the general events, and the server's three rows of a
/// byte per status register; false without memory. A second block whose
/// numbers overlap the first's is left out, as its events could not be
/// told apart.
fn makeTable(ab: *AcpiBase) bool {
    const events = &ab.events;
    const second = events.general[1];
    if (second.registers != 0 and second.base < @as(u32, events.general[0].registers) * 8) {
        machine.log(ab, exec.LOG_WARNING, "events: the second block's numbers overlap the first's: left out\n", .{});
        events.general[1] = .{};
    }
    const registers = @as(u32, events.general[0].registers) + events.general[1].registers;
    if (registers == 0) return true;
    const table = machine.allocArray(ab, Gpe, registers * 8) orelse return false;
    const rows = machine.allocArray(ab, u8, registers * 3) orelse {
        machine.freeArray(ab, Gpe, table, registers * 8);
        return false;
    };
    for (table[0 .. registers * 8]) |*gpe| gpe.* = .{};
    @memset(rows[0 .. registers * 3], 0);
    events.table = table;
    events.count = registers * 8;
    events.registers = registers;
    events.levels = rows;
    events.wanted = rows + registers;
    events.pending = rows + registers * 2;
    return true;
}

/// Each method under `\_GPE` named for an event, given to its event.
fn findMethods(ab: *AcpiBase, root: *Node, found: *Found) void {
    const scope = _start.childOf(root, "_GPE") orelse return;
    var at = scope.first;
    while (at) |node| : (at = node.next) {
        if (node.kind() != .method) continue;
        const text = namespace.textOf(node.name);
        if (text[0] != '_' or (text[1] != 'L' and text[1] != 'E')) continue;
        const number = hexOf(text[2], text[3]) orelse continue;
        const slot = slotOf(&ab.events, number) orelse {
            found.outside += 1;
            continue;
        };
        const gpe = &ab.events.table.?[slot];
        if (gpe.method != null) {
            const spelled = nameText(node.name);
            machine.log(ab, exec.LOG_WARNING, "events: \\_GPE.%s: event 0x%02x has a method already\n", .{ @as([*:0]const u8, &spelled), number });
            continue;
        }
        gpe.method = namespace.hold(node);
        gpe.flags |= acpi.ACPI_EVENTF_METHOD;
        if (text[1] == 'L') {
            gpe.flags |= acpi.ACPI_EVENTF_LEVEL;
            ab.events.levels.?[slot / 8] |= bitOf(slot);
        }
        found.methods += 1;
    }
}

/// Each device, processor and thermal zone with a `_PRW`, there or not:
/// the event it names marked as one that wakes the machine, but for the
/// buttons' and the lid's.
fn findWakes(ab: *AcpiBase, watch: ?*const _start.Watch, root: *Node, counts: *_start.Counts, found: *Found) void {
    var at = namespace.next(root, root);
    while (at) |node| {
        switch (node.kind()) {
            .device, .processor, .thermal_zone => if (_start.childOf(node, "_PRW")) |wake| {
                if (!wakesWhileRunning(ab, node)) markWake(ab, watch, wake, counts, found);
            },
            .method => {
                at = namespace.after(root, node);
                continue;
            },
            else => {},
        }
        at = namespace.next(root, node);
    }
}

/// Whether `node` is a button or the lid, whose wake event is one of the
/// running machine as well.
fn wakesWhileRunning(ab: *AcpiBase, node: *Node) bool {
    if (node.kind() != .device) return false;
    for (RUNNING_WAKES) |id| {
        if (identifies(ab, node, id)) return true;
    }
    return false;
}

/// The event a `_PRW` names, its package's first element: the number of
/// one of the fixed description's blocks, or a block device and an event
/// of its own, which is not this resource's to serve.
fn markWake(ab: *AcpiBase, watch: ?*const _start.Watch, method: *Node, counts: *_start.Counts, found: *Found) void {
    const answer = _start.evaluate(ab, watch, method, &.{}) catch {
        counts.failed += 1;
        return;
    };
    defer interpreter.release(ab, answer);
    const held = switch (answer) {
        .object => |held| held,
        else => return,
    };
    const package = switch (held.value) {
        .package => |package| package,
        else => return,
    };
    if (package.count < 2) return;
    const first = package.elements[0] orelse return;
    const number = switch (first.value) {
        .integer => |value| value,
        .package => {
            found.elsewhere += 1;
            return;
        },
        else => return,
    };
    if (number > 0xFFFF) return;
    const slot = slotOf(&ab.events, @intCast(number)) orelse return;
    const gpe = &ab.events.table.?[slot];
    if (gpe.flags & acpi.ACPI_EVENTF_WAKE == 0) found.wake += 1;
    gpe.flags |= acpi.ACPI_EVENTF_WAKE;
}

/// The embedded controller's event marked as the controller's: raised
/// once as its status changes, whatever its method's name says, and
/// served by the controller's queries. One the blocks do not have is
/// said, and the controller's queries are never asked.
fn markController(ab: *AcpiBase) void {
    const controller = &ab.controller;
    if (!controller.reachable or controller.event == acpi_base.NO_EVENT) return;
    const slot = slotOf(&ab.events, controller.event) orelse {
        machine.log(ab, exec.LOG_WARNING, "events: the embedded controller's event 0x%02x is not in the blocks: its queries are never asked\n", .{controller.event});
        return;
    };
    const gpe = &ab.events.table.?[slot];
    gpe.flags = (gpe.flags | acpi.ACPI_EVENTF_CONTROLLER) & ~(acpi.ACPI_EVENTF_LEVEL | acpi.ACPI_EVENTF_METHOD);
    ab.events.levels.?[slot / 8] &= ~bitOf(slot);
}

/// Every general event off and its status cleared; the fixed events the
/// resource answers and the timer's overflow off and cleared, the rest of
/// the fixed block - the power button's bits among it - as it was.
fn quiet(ab: *AcpiBase) void {
    const events = &ab.events;
    var register: u32 = 0;
    while (register < events.registers) : (register += 1) {
        write(ab, enableAt(events, register), 0);
        write(ab, statusAt(events, register), 0xFF);
    }
    const off = TIMER | events.fixed_served;
    for (events.fixed) |half| {
        if (half.status.address == 0) continue;
        const enable = read(ab, half.enable) orelse continue;
        write(ab, half.enable, enable & ~@as(u64, off));
        write(ab, half.status, off);
    }
}

/// The general events with a method that wake nothing turned on, the
/// embedded controller's, and the fixed events the resource answers but
/// the clock's alarm, with the server kept out.
fn turnOn(ab: *AcpiBase, found: *Found) void {
    const events = &ab.events;
    var slot: u32 = 0;
    while (slot < events.count) : (slot += 1) {
        const gpe = &events.table.?[slot];
        const served = gpe.flags & acpi.ACPI_EVENTF_METHOD != 0 and gpe.flags & acpi.ACPI_EVENTF_WAKE == 0;
        if (!served and gpe.flags & acpi.ACPI_EVENTF_CONTROLLER == 0) continue;
        gpe.flags |= acpi.ACPI_EVENTF_ENABLED;
        events.wanted.?[slot / 8] |= bitOf(slot);
        found.enabled += 1;
    }
    const on = events.fixed_served & ~RTC;
    ab.machine.holdServer(ab);
    defer ab.machine.releaseServer(ab);
    var register: u32 = 0;
    while (register < events.registers) : (register += 1) {
        const wanted = events.wanted.?[register];
        if (wanted != 0) write(ab, enableAt(events, register), wanted);
    }
    events.fixed_enabled = on;
    for (events.fixed) |half| {
        if (half.status.address == 0) continue;
        const enable = read(ab, half.enable) orelse continue;
        write(ab, half.enable, enable | on);
    }
}

/// Every general event off and its status cleared, and every fixed
/// event's status, the wake status among them: what entering a sleep
/// state does before it writes the control blocks, so that nothing raised
/// before wakes the machine at once. The server is held off for it.
pub fn silence(ab: *AcpiBase) void {
    const events = &ab.events;
    ab.machine.holdServer(ab);
    defer ab.machine.releaseServer(ab);
    var register: u32 = 0;
    while (register < events.registers) : (register += 1) {
        write(ab, enableAt(events, register), 0);
        write(ab, statusAt(events, register), 0xFF);
    }
    for (events.fixed) |half| {
        if (half.status.address != 0) write(ab, half.status, ALL_FIXED_STATUS);
    }
}

/// The clock's alarm turned on - its status cleared first, so that an
/// alarm that came before does not count - or off, in each fixed block,
/// the server kept out: what SetAcpiWake does. False where the block
/// does not report the alarm, and nothing is changed.
pub fn setAlarm(ab: *AcpiBase, on: bool) bool {
    const events = &ab.events;
    if (events.fixed_served & RTC == 0) return false;
    ab.machine.holdServer(ab);
    defer ab.machine.releaseServer(ab);
    for (events.fixed) |half| {
        if (half.status.address == 0) continue;
        const enable = read(ab, half.enable) orelse continue;
        if (on) {
            write(ab, half.status, RTC);
            write(ab, half.enable, enable | RTC);
        } else {
            write(ab, half.enable, enable & ~@as(u64, RTC));
        }
    }
    if (on) events.fixed_enabled |= RTC else events.fixed_enabled &= ~RTC;
    return true;
}

/// The general events that are to be on turned on again: what a sleep
/// state the machine did not enter leaves behind.
pub fn restore(ab: *AcpiBase) void {
    const events = &ab.events;
    const wanted = events.wanted orelse return;
    ab.machine.holdServer(ab);
    defer ab.machine.releaseServer(ab);
    var register: u32 = 0;
    while (register < events.registers) : (register += 1) {
        if (wanted[register] != 0) write(ab, enableAt(events, register), wanted[register]);
    }
}

/// The table given back and each method let go of: what discarding the
/// namespace does first.
pub fn forget(ab: *AcpiBase) void {
    const events = &ab.events;
    const table = events.table orelse return;
    for (table[0..events.count]) |gpe| {
        if (gpe.method) |method| namespace.unhold(ab, method);
    }
    machine.freeArray(ab, Gpe, table, events.count);
    machine.freeArray(ab, u8, events.levels.?, events.registers * 3);
    events.table = null;
    events.levels = null;
    events.wanted = null;
    events.pending = null;
    events.count = 0;
    events.registers = 0;
}

// --- the server and the task -----------------------------------------------------

/// The server's work: what the hardware raised taken - a fixed event the
/// resource answers cleared and counted, the lock's waiter woken; a
/// general event turned off, an edge one cleared, and marked for the
/// task - and the task woken where it has something to do. Whether
/// anything was taken.
pub fn serve(ab: *AcpiBase) bool {
    const events = &ab.events;
    var took = false;
    var wake = false;
    if (events.fixed_served != 0) {
        var raised: u16 = 0;
        for (events.fixed) |half| {
            if (half.status.address == 0) continue;
            const status = read(ab, half.status) orelse continue;
            if (status & events.fixed_served == 0) continue;
            const enable = read(ab, half.enable) orelse continue;
            const fired: u16 = @as(u16, @truncate(status & enable)) & events.fixed_served;
            if (fired == 0) continue;
            write(ab, half.status, fired);
            // The clock's alarm has come: the wake it was turned on for
            // is past.
            if (fired & RTC != 0) write(ab, half.enable, enable & ~@as(u64, RTC));
            raised |= fired;
        }
        if (raised != 0) {
            took = true;
            if (raised & GLOBAL_LOCK != 0) {
                events.fixed_raised[0] +%= 1;
                ab.machine.lockGiven(ab);
            }
            if (raised & SLEEP_BUTTON != 0) events.fixed_raised[1] +%= 1;
            if (raised & RTC != 0) {
                events.fixed_raised[2] +%= 1;
                events.fixed_enabled &= ~RTC;
            }
            const said = raised & (SLEEP_BUTTON | RTC);
            if (said != 0) {
                _ = @atomicRmw(u32, &events.fixed_pending, .Or, said, .seq_cst);
                wake = true;
            }
        }
    }
    var register: u32 = 0;
    while (register < events.registers) : (register += 1) {
        if (events.wanted.?[register] == 0) continue;
        const status = read(ab, statusAt(events, register)) orelse continue;
        if (status == 0) continue;
        const enable = read(ab, enableAt(events, register)) orelse continue;
        const fired: u8 = @truncate(status & enable);
        if (fired == 0) continue;
        write(ab, enableAt(events, register), enable & ~@as(u64, fired));
        const edges = fired & ~events.levels.?[register];
        if (edges != 0) write(ab, statusAt(events, register), edges);
        _ = @atomicRmw(u8, &events.pending.?[register], .Or, fired, .seq_cst);
        took = true;
        wake = true;
    }
    if (wake) ab.machine.wakeEvents(ab);
    return took;
}

/// The task's work, each time the server wakes it: the fixed events it
/// marked said, and each general event it turned off run - counted, its
/// method run under the namespace's lock, a level one cleared after it -
/// and turned on again where it is to be on.
pub fn dispatch(ab: *AcpiBase) void {
    const events = &ab.events;
    const said = @atomicRmw(u32, &events.fixed_pending, .Xchg, 0, .seq_cst);
    if (said & SLEEP_BUTTON != 0) machine.log(ab, exec.LOG_INFO, "the sleep button was pressed\n", .{});
    if (said & RTC != 0) machine.log(ab, exec.LOG_INFO, "the clock's alarm was raised\n", .{});
    var register: u32 = 0;
    while (register < events.registers) : (register += 1) {
        const fired = @atomicRmw(u8, &events.pending.?[register], .Xchg, 0, .seq_cst);
        if (fired == 0) continue;
        for (0..8) |index| {
            const mask = @as(u8, 1) << @intCast(index);
            if (fired & mask == 0) continue;
            run(ab, register * 8 + @as(u32, @intCast(index)));
            if (events.levels.?[register] & mask != 0) write(ab, statusAt(events, register), mask);
        }
        const again = fired & events.wanted.?[register];
        if (again == 0) continue;
        ab.machine.holdServer(ab);
        if (read(ab, enableAt(events, register))) |enable| write(ab, enableAt(events, register), enable | again);
        ab.machine.releaseServer(ab);
    }
}

/// The event at `slot` counted, and its method run where it has one -
/// the embedded controller's queries asked for the controller's.
fn run(ab: *AcpiBase, slot: u32) void {
    const gpe = &ab.events.table.?[slot];
    gpe.raised +%= 1;
    if (gpe.flags & acpi.ACPI_EVENTF_CONTROLLER != 0) return _ec.serve(ab);
    const method = gpe.method orelse return;
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    const answer = _start.evaluate(ab, null, method, &.{}) catch |err| {
        machine.log(ab, exec.LOG_WARNING, "event 0x%02x: its method ended with an error (%s)\n", .{ numberOf(&ab.events, slot), @errorName(err).ptr });
        return;
    };
    interpreter.release(ab, answer);
}

// --- the registers ---------------------------------------------------------------

/// Where status register `register` is, counted across both general
/// blocks, and its enable register.
fn statusAt(events: *const Events, register: u32) Register {
    const place = placeOf(events, register);
    return .{ .address = place.block.address + place.index, .space = place.block.space, .width = 1 };
}

fn enableAt(events: *const Events, register: u32) Register {
    const place = placeOf(events, register);
    return .{ .address = place.block.address + place.block.registers + place.index, .space = place.block.space, .width = 1 };
}

fn placeOf(events: *const Events, register: u32) struct { block: acpi_base.GeneralBlock, index: u32 } {
    const first = events.general[0].registers;
    if (register < first) return .{ .block = events.general[0], .index = register };
    return .{ .block = events.general[1], .index = register - first };
}

/// The event numbered `number` in the table: the first block's numbers
/// from 0, the second's from its base; null for a number neither has.
pub fn slotOf(events: *const Events, number: u32) ?u32 {
    const first = @as(u32, events.general[0].registers) * 8;
    if (number < first) return number;
    const second = events.general[1];
    if (second.registers != 0 and number >= second.base and number - second.base < @as(u32, second.registers) * 8) return first + (number - second.base);
    return null;
}

/// The number of the event at `slot`.
pub fn numberOf(events: *const Events, slot: u32) u32 {
    const first = @as(u32, events.general[0].registers) * 8;
    return if (slot < first) slot else events.general[1].base + (slot - first);
}

fn bitOf(slot: u32) u8 {
    return @as(u8, 1) << @intCast(slot % 8);
}

/// One register read; null where the machine cannot reach it.
fn read(ab: *AcpiBase, register: Register) ?u64 {
    var value: u64 = 0;
    const request: machine.Access = .{ .space = register.space, .address = register.address, .width = register.width, .write = false };
    if (!ab.machine.access(ab, &request, &value)) return null;
    return value;
}

fn write(ab: *AcpiBase, register: Register, value: u64) void {
    var written = value;
    const request: machine.Access = .{ .space = register.space, .address = register.address, .width = register.width, .write = true };
    _ = ab.machine.access(ab, &request, &written);
}

/// Two hexadecimal digits, as a name writes them; null where either is
/// not one.
fn hexOf(high: u8, low: u8) ?u32 {
    return @as(u32, digitOf(high) orelse return null) << 4 | (digitOf(low) orelse return null);
}

fn digitOf(char: u8) ?u32 {
    return switch (char) {
        '0'...'9' => char - '0',
        'A'...'F' => char - 'A' + 10,
        else => null,
    };
}

/// A name's four characters with a NUL after them.
fn nameText(name: u32) [4:0]u8 {
    const text = namespace.textOf(name);
    return .{ text[0], text[1], text[2], text[3] };
}
