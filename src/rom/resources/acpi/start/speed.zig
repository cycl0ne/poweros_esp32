// SPDX-License-Identifier: MPL-2.0
//! The cores' speed, read beside their idle states in the start's last
//! step: each processor's `_CPC`, and the frequencies it gives the core's
//! levels handed to the core (`handTo`), whose speed the system sets from
//! then on (platform.resource's SetSpeedScale).
//!
//! **A `_CPC`** is a package: how many entries it has, its revision, then
//! the core's registers and figures in the order the revision fixes - the
//! highest, nominal, lowest nonlinear and lowest levels first, the
//! counters, the enable and the energy preference's register later, and
//! from revision 3 on the lowest and the nominal frequency in MHz. The
//! count must be at least 2 and no more than the package's elements, and
//! the revision's own: 21 for revision 2, 23 for 3, 25 for 4, more than 25
//! above it (read as 4); a revision below 2 is not read. Each entry past
//! the first two is an integer or a buffer with a generic register's
//! descriptor. An integer is what its entry allows: a level or a frequency
//! below 2^32, the counters' wrap any, the autonomous selection 0 or 1, 0
//! for an entry that may be absent; the energy preference's register is at
//! least 8 bits wide. Where an entry is anything else, nothing of the
//! `_CPC` is read.
//!
//! The registers are the chip's to reach - a core that keeps its control
//! in its model registers is driven by those, as CPUID says it has them -
//! so what is handed over is the two frequencies, and only where both are
//! there. A processor without a `_CPC`, or whose `_CPC` is not read, keeps
//! its speed as the firmware set it.
//!
//! What the step found is a line in the log, each processor's frequencies
//! one at the debug level.

const sdk = @import("sdk");
const exec = sdk.exec;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const interpreter = @import("../interpreter/_interpreter.zig");
const Item = interpreter.Item;
const _start = @import("_start.zig");

/// The entries of a `_CPC` by its revision.
const ENTRIES_REVISION_2 = 21;
const ENTRIES_REVISION_3 = 23;
const ENTRIES_REVISION_4 = 25;

/// Where an entry is, counted from the third element: the registers and
/// figures by the order every revision keeps.
const DESIRED = 5;
const COUNTER_WRAP = 10;
const AUTONOMOUS = 15;
const PREFERENCE = 17;
const REFERENCE_LEVEL = 18;
const LOWEST_MHZ = 19;
const NOMINAL_MHZ = 20;

/// The entries that may be absent, a bit each: the guaranteed level, the
/// least and the most, the tolerance, the window, the counters' wrap, the
/// enable, the autonomous selection and its window, the preference, the
/// reference level, the two frequencies and what came after them.
const OPTIONAL: u32 = 0x7F_C7D0;

/// A generic register's descriptor: its tag, the length its header gives,
/// its whole size with the tag and the length word, and where its width
/// is.
const REGISTER_TAG: u8 = 0x82;
const REGISTER_LENGTH: u8 = 12;
const REGISTER_BYTES = 15;
const REGISTER_WIDTH = 4;

/// What the step found.
pub const Found = struct {
    /// Processors whose `_CPC` was read and gave both frequencies.
    described: u32 = 0,
    /// Cores whose speed the system sets now.
    handed: u32 = 0,
};

/// The frequencies of the `_CPC` that `node`, a processor, holds, handed
/// to its core, the one whose controller is `controller`; the evaluations
/// that end with an error counted in `counts`.
pub fn handTo(ab: *AcpiBase, watch: ?*const _start.Watch, node: *Node, controller: ?u32, counts: *_start.Counts, found: *Found) void {
    const method = _start.childOf(node, "_CPC") orelse return;
    const answer = _start.evaluate(ab, watch, method, &.{}) catch {
        counts.failed += 1;
        return;
    };
    defer interpreter.release(ab, answer);
    var where: [namespace.PATH_ROOM]u8 = undefined;
    _ = namespace.pathOf(node, &where);
    const path: [*:0]const u8 = @ptrCast(&where);
    const frequencies = frequenciesOf(answer) orelse {
        machine.log(ab, exec.LOG_DEBUG, "%s: its _CPC gives no frequencies the system reads\n", .{path});
        return;
    };
    found.described += 1;
    machine.log(ab, exec.LOG_DEBUG, "%s: _CPC: %u MHz at the least, %u at the nominal level\n", .{ path, frequencies.lowest_mhz, frequencies.nominal_mhz });
    const core = controller orelse return;
    if (ab.machine.speedScale(ab, core, frequencies.lowest_mhz, frequencies.nominal_mhz)) found.handed += 1;
}

/// What the step found, said.
pub fn report(ab: *AcpiBase, found: *const Found) void {
    machine.log(ab, exec.LOG_INFO, "speeds: %u processors with a _CPC, %u cores handed their scale\n", .{ found.described, found.handed });
}

const Frequencies = struct {
    lowest_mhz: u32,
    nominal_mhz: u32,
};

/// The two frequencies of the `_CPC` answer `answer`; null where it is
/// not read (see the file's header) or does not give both.
fn frequenciesOf(answer: Item) ?Frequencies {
    const held = switch (answer) {
        .object => |held| held,
        else => return null,
    };
    const package = switch (held.value) {
        .package => |package| package,
        else => return null,
    };
    if (package.count < 2) return null;
    const count = integerOf(package.elements[0]) orelse return null;
    const revision = integerOf(package.elements[1]) orelse return null;
    if (count < 2 or count > package.count or revision > 0xFF or revision < 2) return null;
    const fits = switch (revision) {
        2 => count == ENTRIES_REVISION_2,
        3 => count == ENTRIES_REVISION_3,
        4 => count == ENTRIES_REVISION_4,
        else => count > ENTRIES_REVISION_4,
    };
    if (!fits) return null;
    const entries = package.elements[2..@min(count, ENTRIES_REVISION_4)];
    for (entries, 0..) |element, index| {
        if (!entryValid(element, @intCast(index))) return null;
    }
    if (entries.len <= NOMINAL_MHZ) return null;
    const lowest = integerOf(entries[LOWEST_MHZ]) orelse return null;
    const nominal = integerOf(entries[NOMINAL_MHZ]) orelse return null;
    if (lowest == 0 or nominal == 0) return null;
    return .{ .lowest_mhz = @intCast(lowest), .nominal_mhz = @intCast(nominal) };
}

/// Whether `element` is what entry `index` may be (see the file's
/// header).
fn entryValid(element: ?*Object, index: u5) bool {
    const held = element orelse return false;
    switch (held.value) {
        .integer => |value| return switch (index) {
            0...3, REFERENCE_LEVEL, LOWEST_MHZ, NOMINAL_MHZ => value <= 0xFFFF_FFFF,
            COUNTER_WRAP => true,
            AUTONOMOUS => value <= 1,
            DESIRED => value == 0,
            else => value == 0 and OPTIONAL & (@as(u32, 1) << index) != 0,
        },
        .buffer => |buffer| {
            const bytes = buffer.slice();
            if (bytes.len < REGISTER_BYTES or bytes[0] != REGISTER_TAG or bytes[1] != REGISTER_LENGTH or bytes[2] != 0) return false;
            if (index == PREFERENCE and bytes[REGISTER_WIDTH] < 8 and !isNull(bytes)) return false;
            return true;
        },
        else => return false,
    }
}

/// Whether a register's descriptor names no register: memory at 0, no
/// width, no offset, no access size.
fn isNull(bytes: []const u8) bool {
    if (bytes[3] != sdk.hardware.acpi.SPACE_SYSTEM_MEMORY) return false;
    for (bytes[4..REGISTER_BYTES]) |byte| {
        if (byte != 0) return false;
    }
    return true;
}

/// The integer `element` is; null for anything else.
fn integerOf(element: ?*Object) ?u64 {
    const held = element orelse return null;
    return switch (held.value) {
        .integer => |value| value,
        else => null,
    };
}
