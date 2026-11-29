// SPDX-License-Identifier: MPL-2.0
//! The embedded controller: the small processor beside the chipset that
//! looks after a machine's keyboard, battery, fans, lid and buttons, and
//! that the firmware's code reaches through two ports and a space of 256
//! bytes of its own.
//!
//! **Found** as the first device there with the id PNP0C09 whose `_CRS`
//! names two I/O ports: the data port first, then the one commands are
//! written to and the status is read from. `_GPE` names the general
//! event it raises when it has something to tell, `_GLK` whether each of
//! its transactions takes the lock the firmware shares. The start looks
//! for it once the devices are started and `\_SB._OSC` is asked - their
//! methods find the controller not there yet - and connects its space,
//! so that each region of it is told by its `_REG`, and the controller
//! itself where it has none, since firmware that reaches the controller
//! through memory alone still waits for that word (`region/_region.zig`).
//! A machine whose methods reach the controller before that describes
//! it in the ECDT as well, and that one is reachable from before the
//! tables' first method (`early`); the device found later takes over -
//! but where it names the ECDT's own two ports, the ECDT's event is
//! kept, since that table is written for the controller alone and some
//! machines' `_GPE` names another.
//!
//! **A transaction** is a command byte written to the command port, the
//! bytes it takes written to the data port, and the bytes it answers
//! read from there: each byte written once the status says the one
//! before was taken (the input buffer empty), each read once it says a
//! byte waits (the output buffer full). The status is looked at every
//! 10 µs for at most half a second each time; a controller that takes
//! longer ends the transaction with an error, said in the log. A byte of
//! its space is read with 0x80 and its address, written with 0x81, its
//! address and its value; an access of more bytes is that many
//! transactions. Every caller holds the namespace for itself - a method
//! that reaches the space, the events' task asking -, so there is one
//! transaction at a time.
//!
//! **Its queries.** The controller sets a bit in its status and raises
//! its event when it has something to tell; the events' task asks
//! (0x84), and the byte it answers names the method to run, `_Qxx` under
//! the controller, xx the byte in hexadecimal. 0 is nothing more. The
//! task asks for as long as the status says there is more, at most 32 in
//! a row (`serve`). An answer the firmware has no method for is said the
//! first time it comes: a controller may give one every second.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const acpi_base = @import("../acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const Controller = acpi_base.Controller;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const interpreter = @import("../interpreter/_interpreter.zig");
const Run = interpreter.Run;
const sync = @import("../interpreter/sync.zig");
const region = @import("../region/_region.zig");
const _start = @import("../start/_start.zig");
const identifies = @import("../namespace/nextacpidevice.zig").identifies;
const resourcesOf = @import("../template/getacpiresources.zig").resourcesOf;

/// The id the controller is described by.
const CONTROLLER_ID = "PNP0C09";

/// Its status bits: a byte waits in its output buffer; the last byte
/// written is not taken yet; it has something to tell.
const OUTPUT_FULL: u8 = 0x01;
const INPUT_FULL: u8 = 0x02;
const EVENT_WAITING: u8 = 0x20;

/// Its commands: a byte of its space read, one written, and what it has
/// to tell asked for.
const READ: u8 = 0x80;
const WRITE: u8 = 0x81;
const QUERY: u8 = 0x84;

/// How long it is given for each byte, in milliseconds, and how long
/// between two looks at its status, in microseconds.
const PATIENCE_MS = 500;
const LOOK_US = 10;

/// The most queries asked one after the other for one event, and the
/// most transactions it leaves unanswered that are said in the log.
const MOST_QUERIES = 32;
const MOST_SAID = 4;

/// The ECDT's controller, where the machine has that table: its ports
/// and its event taken, and the controller reachable from now on, before
/// the tables' first method. Its device by the path the table gives,
/// where that is there.
pub fn early(ab: *AcpiBase, root: *Node) void {
    const table = ab.machine.findTable(ab, "ECDT", "", "") orelse return;
    const ecdt = hardware_acpi.readEcdt(@intFromPtr(table.ptr));
    const command = ecdt.ec_control.ioPort() orelse return;
    const data = ecdt.ec_data.ioPort() orelse return;
    ab.controller = .{
        .node = nodeOf(ab, root, ecdt),
        .data = data,
        .command = command,
        .event = ecdt.gpe_bit,
        .reachable = true,
    };
    machine.log(ab, exec.LOG_INFO, "the embedded controller in the ECDT: ports 0x%x and 0x%x, event 0x%02x\n", .{
        @as(u32, ab.controller.data), @as(u32, ab.controller.command), ab.controller.event,
    });
}

/// The namespace's controller taken over the ECDT's, where there is one,
/// and the controller's space connected: each region of it told by its
/// `_REG`, and the controller itself where it has none.
pub fn start(ab: *AcpiBase, watch: ?*const _start.Watch, root: *Node, counts: *_start.Counts) void {
    const controller = &ab.controller;
    if (find(ab, watch, root, counts)) |found| {
        var taken = found;
        const same = controller.reachable and controller.data == found.data and controller.command == found.command;
        if (same and controller.event != acpi_base.NO_EVENT) taken.event = controller.event;
        taken.unanswered = controller.unanswered;
        taken.unknown = controller.unknown;
        if (controller.node) |old| namespace.unhold(ab, old);
        controller.* = taken;
    }
    if (!controller.reachable) return;
    var where: [namespace.PATH_ROOM]u8 = undefined;
    where[0] = 0;
    if (controller.node) |node| _ = namespace.pathOf(node, &where);
    const name: [*:0]const u8 = @ptrCast(&where);
    if (controller.event == acpi_base.NO_EVENT) {
        machine.log(ab, exec.LOG_INFO, "the embedded controller %s: ports 0x%x and 0x%x, no event\n", .{ name, @as(u32, controller.data), @as(u32, controller.command) });
    } else {
        const locked: [*:0]const u8 = if (controller.global_lock) ", the global lock around each transaction" else "";
        machine.log(ab, exec.LOG_INFO, "the embedded controller %s: ports 0x%x and 0x%x, event 0x%02x%s\n", .{ name, @as(u32, controller.data), @as(u32, controller.command), controller.event, locked });
    }
    if (watch) |seen| seen.connect(ab, hardware_acpi.SPACE_EMBEDDED_CONTROL, false);
    region.connectSpace(ab, hardware_acpi.SPACE_EMBEDDED_CONTROL);
    if (watch) |seen| seen.connect(ab, hardware_acpi.SPACE_EMBEDDED_CONTROL, true);
}

/// The first device there with the controller's id whose `_CRS` names
/// two ports, as the controller it describes; null where there is none.
fn find(ab: *AcpiBase, watch: ?*const _start.Watch, root: *Node, counts: *_start.Counts) ?Controller {
    var at: ?*Node = root;
    while (at) |node| : (at = namespace.next(root, node)) {
        if (node.kind() != .device or !identifies(ab, node, CONTROLLER_ID)) continue;
        const status = _start.statusOf(ab, node, watch, counts);
        if (status & (acpi.ACPI_STA_PRESENT | acpi.ACPI_STA_FUNCTIONING) == 0) continue;
        const ports = portsOf(ab, node) orelse continue;
        const event = integerOf(ab, watch, node, "_GPE", counts);
        const global_lock = integerOf(ab, watch, node, "_GLK", counts) orelse 0;
        return .{
            .node = namespace.hold(node),
            .data = ports[0],
            .command = ports[1],
            .event = if (event) |number| (if (number <= 0xFFFF) @intCast(number) else acpi_base.NO_EVENT) else acpi_base.NO_EVENT,
            .global_lock = global_lock != 0,
            .reachable = true,
        };
    }
    return null;
}

/// The first two I/O ports the device's `_CRS` names: the data port,
/// then the command and status port.
fn portsOf(ab: *AcpiBase, node: *Node) ?[2]u16 {
    var reason: u32 = acpi.ACPIERR_OK;
    const resources = resourcesOf(ab, node, &reason) orelse return null;
    defer machine.freeBytes(ab, @ptrCast(resources), resources.size);
    var ports: [2]u16 = .{ 0, 0 };
    var found: u32 = 0;
    for (resources.items[0..resources.count]) |item| {
        if (item.kind != acpi.ACPI_RES_IO or item.data.range.minimum > 0xFFFF) continue;
        ports[found] = @intCast(item.data.range.minimum);
        found += 1;
        if (found == ports.len) return ports;
    }
    return null;
}

/// The integer `name` under `scope` is or answers; null where it has no
/// such name or that is no integer - a package, for an event of a block
/// device, which nothing here serves.
fn integerOf(ab: *AcpiBase, watch: ?*const _start.Watch, scope: *Node, comptime name: *const [4]u8, counts: *_start.Counts) ?u64 {
    const node = _start.childOf(scope, name) orelse return null;
    const answer = _start.evaluate(ab, watch, node, &.{}) catch {
        counts.failed += 1;
        return null;
    };
    defer interpreter.release(ab, answer);
    return _start.integerIn(answer);
}

/// The device the ECDT's path names, held; null where it names none.
fn nodeOf(ab: *AcpiBase, root: *Node, ecdt: hardware_acpi.Ecdt) ?*Node {
    if (ecdt.ec_id_length == 0 or ecdt.ec_id_length >= namespace.PATH_ROOM) return null;
    var text: [namespace.PATH_ROOM]u8 = undefined;
    const from: [*]const u8 = @ptrFromInt(ecdt.ec_id);
    @memcpy(text[0..ecdt.ec_id_length], from[0..ecdt.ec_id_length]);
    text[ecdt.ec_id_length] = 0;
    var path: namespace.TextPath = undefined;
    if (!namespace.parseText(@ptrCast(&text), &path)) return null;
    const node = namespace.find(ab, root, path.path, .exact) orelse return null;
    return namespace.hold(node);
}

// --- its space -------------------------------------------------------------------------

/// `width` bytes of the controller's space at the request's address, read
/// or written a byte a transaction: the machine's access for the
/// EmbeddedControl space. False where there is no controller, the bytes
/// go past its 256, or it did not answer.
pub fn access(ab: *AcpiBase, request: *const machine.Access, value: *u64) bool {
    if (!ab.controller.reachable or request.address > 0xFF or request.address + request.width > 0x100) return false;
    var result: u64 = 0;
    var index: u8 = 0;
    while (index < request.width) : (index += 1) {
        const address: u8 = @intCast(request.address + index);
        if (request.write) {
            const byte: u8 = @truncate(value.* >> @intCast(@as(u32, index) * 8));
            if (!transfer(ab, WRITE, &[_]u8{ address, byte }, &.{})) return false;
        } else {
            var byte = [1]u8{0};
            if (!transfer(ab, READ, &[_]u8{address}, &byte)) return false;
            result |= @as(u64, byte[0]) << @intCast(@as(u32, index) * 8);
        }
    }
    if (!request.write) value.* = result;
    return true;
}

// --- its queries -----------------------------------------------------------------------

/// What the controller has to tell, each time its event is raised: asked
/// for as long as its status says there is more, at most MOST_QUERIES in
/// a row, and each answer's method run. From the events' task.
pub fn serve(ab: *AcpiBase) void {
    const controller = &ab.controller;
    if (!controller.reachable) return;
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    var asked: u32 = 0;
    while (asked < MOST_QUERIES) : (asked += 1) {
        const status = readPort(ab, controller.command) orelse return;
        if (status & EVENT_WAITING == 0) return;
        const answer = ask(ab) orelse return;
        if (answer == 0) return;
        controller.queries +%= 1;
        runQuery(ab, answer);
    }
}

/// The question: what the controller has to tell, a byte - `\_GL` held
/// for it where the controller's `_GLK` asks for the lock.
fn ask(ab: *AcpiBase) ?u8 {
    var run: Run = .{ .ab = ab };
    defer run.deinit();
    const lock = if (ab.controller.global_lock) region.globalMutex(ab) else null;
    if (lock) |mutex| {
        const timed_out = sync.take(&run, mutex, sync.FOREVER) catch return null;
        if (timed_out) return null;
    }
    defer if (lock) |mutex| sync.give(&run, mutex);
    var answer = [1]u8{0};
    if (!transfer(ab, QUERY, &.{}, &answer)) return null;
    return answer[0];
}

/// The method the controller's answer names run - `_Qxx` under the
/// controller, xx the answer in hexadecimal - where it has one; one it
/// has none for is said the first time.
fn runQuery(ab: *AcpiBase, answer: u8) void {
    const controller = ab.controller.node orelse return;
    const name = [4]u8{ '_', 'Q', hexDigit(answer >> 4), hexDigit(answer & 0x0F) };
    const method = namespace.child(controller, namespace.segmentAt(&name)) orelse {
        const word = &ab.controller.unknown[answer >> 5];
        const bit = @as(u32, 1) << @intCast(answer & 31);
        if (word.* & bit != 0) return;
        word.* |= bit;
        machine.log(ab, exec.LOG_INFO, "the embedded controller's query 0x%02x has no method: said once\n", .{@as(u32, answer)});
        return;
    };
    const result = _start.evaluate(ab, null, method, &.{}) catch |err| {
        machine.log(ab, exec.LOG_WARNING, "the embedded controller's query 0x%02x: its method ended with an error (%s)\n", .{ @as(u32, answer), @errorName(err).ptr });
        return;
    };
    interpreter.release(ab, result);
}

fn hexDigit(value: u8) u8 {
    return "0123456789ABCDEF"[value];
}

/// The controller let go of: what discarding the namespace does first.
pub fn forget(ab: *AcpiBase) void {
    if (ab.controller.node) |node| namespace.unhold(ab, node);
    ab.controller = .{};
}

// --- transactions ----------------------------------------------------------------------

/// One transaction: `command`, the bytes `out` after it, and the bytes it
/// answers read into `in` - each byte written once the controller took
/// the one before, each read once it waits. False where the controller
/// did not take or give one within the patience, which is said.
fn transfer(ab: *AcpiBase, command: u8, out: []const u8, in: []u8) bool {
    const controller = &ab.controller;
    if (!waitFor(ab, INPUT_FULL, 0)) return gaveUp(ab, command);
    if (!writePort(ab, controller.command, command)) return false;
    for (out) |byte| {
        if (!waitFor(ab, INPUT_FULL, 0)) return gaveUp(ab, command);
        if (!writePort(ab, controller.data, byte)) return false;
    }
    for (in) |*byte| {
        if (!waitFor(ab, OUTPUT_FULL, OUTPUT_FULL)) return gaveUp(ab, command);
        byte.* = readPort(ab, controller.data) orelse return false;
    }
    if (in.len == 0 and !waitFor(ab, INPUT_FULL, 0)) return gaveUp(ab, command);
    return true;
}

/// The status looked at until the bits of `mask` are `wanted`, for at
/// most the patience.
fn waitFor(ab: *AcpiBase, mask: u8, wanted: u8) bool {
    const begun = ab.machine.time(ab);
    while (true) {
        const status = readPort(ab, ab.controller.command) orelse return false;
        if (status & mask == wanted) return true;
        if (ab.machine.time(ab) - begun >= PATIENCE_MS * 10_000) return false;
        ab.machine.stall(ab, LOOK_US);
    }
}

/// A transaction the controller left unanswered counted, the first few
/// said: always false.
fn gaveUp(ab: *AcpiBase, command: u8) bool {
    const controller = &ab.controller;
    controller.unanswered +%= 1;
    if (controller.unanswered <= MOST_SAID) {
        machine.log(ab, exec.LOG_WARNING, "the embedded controller did not answer command 0x%02x within %u ms\n", .{ @as(u32, command), @as(u32, PATIENCE_MS) });
    }
    return false;
}

fn readPort(ab: *AcpiBase, port: u16) ?u8 {
    var value: u64 = 0;
    const request: machine.Access = .{ .space = hardware_acpi.SPACE_SYSTEM_IO, .address = port, .width = 1, .write = false };
    if (!ab.machine.access(ab, &request, &value)) return null;
    return @truncate(value);
}

fn writePort(ab: *AcpiBase, port: u16, byte: u8) bool {
    var value: u64 = byte;
    const request: machine.Access = .{ .space = hardware_acpi.SPACE_SYSTEM_IO, .address = port, .width = 1, .write = true };
    return ab.machine.access(ab, &request, &value);
}
