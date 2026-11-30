// SPDX-License-Identifier: MPL-2.0
//! The firmware's half of `\_GL`: the lock in the firmware's control
//! structure that the system and the firmware's own code each take
//! before they reach what both of them change - the fields declared with
//! the Lock rule among them.
//!
//! The lock is 32 bits that both sides change in place, each change one
//! indivisible exchange: bit 1 says one side holds it, bit 0 that the
//! other waits for it. A side that finds it free takes it; one that finds
//! it held sets the waiting bit, and is told when the holder lets go. The
//! firmware tells the system by raising one of the machine's fixed
//! events, whose server wakes the waiting evaluation at once
//! (`events/_events.zig`); the evaluation looks again after a millisecond
//! all the same, for a machine whose events are not served or a firmware
//! that does not raise it. The system tells the firmware by setting the
//! release bit in the control blocks.
//!
//! The firmware holds the lock for moments. One it keeps past two
//! seconds is given up on: said in the log, and the evaluation that
//! wanted it ends with an error rather than going on without it. A
//! machine with no control structure has no lock to share (`ab.
//! firmware_lock` 0), and `\_GL` is the system's own mutex alone.

const sdk = @import("sdk");
const exec = sdk.exec;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");

/// How long the firmware may keep the lock, in milliseconds.
const PATIENCE_MS = 2000;

/// The control blocks' bit that tells the firmware the lock is free
/// again, and the one that would put the machine to sleep, which a write
/// of the other bits must leave clear.
const RELEASE: u64 = 1 << 2;
const SLEEP_ENABLE: u64 = 1 << 13;

/// The lock taken from the firmware's side: true where it is held now,
/// false where the firmware kept it past the patience - its waiting bit
/// left set, so the firmware still says when it lets go.
pub fn take(ab: *AcpiBase) bool {
    if (ab.firmware_lock == 0) return true;
    const lock: *u32 = @ptrFromInt(ab.firmware_lock);
    const start = ab.machine.time(ab);
    while (true) {
        if (attempt(lock)) return true;
        if (ab.machine.time(ab) - start >= PATIENCE_MS * 10_000) {
            machine.log(ab, exec.LOG_WARNING, "the firmware kept the global lock for %u ms: not taken\n", .{@as(u32, PATIENCE_MS)});
            return false;
        }
        ab.machine.awaitLock(ab, 1);
    }
}

/// One exchange: the lock held, and the waiting bit set where the
/// firmware holds it already. Whether it was free.
fn attempt(lock: *u32) bool {
    var old = @atomicLoad(u32, lock, .seq_cst);
    while (true) {
        const held = old & hardware_acpi.LOCK_OWNED != 0;
        const new = (old & ~hardware_acpi.LOCK_PENDING) | hardware_acpi.LOCK_OWNED | (if (held) hardware_acpi.LOCK_PENDING else 0);
        old = @cmpxchgWeak(u32, lock, old, new, .seq_cst, .seq_cst) orelse return !held;
    }
}

/// The lock given back, and the firmware told where it waits for it.
pub fn give(ab: *AcpiBase) void {
    if (ab.firmware_lock == 0) return;
    const lock: *u32 = @ptrFromInt(ab.firmware_lock);
    var old = @atomicLoad(u32, lock, .seq_cst);
    while (@cmpxchgWeak(u32, lock, old, old & ~(hardware_acpi.LOCK_OWNED | hardware_acpi.LOCK_PENDING), .seq_cst, .seq_cst)) |now| old = now;
    if (old & hardware_acpi.LOCK_PENDING == 0) return;
    for (ab.control) |block| {
        if (block.address == 0) continue;
        var value: u64 = 0;
        var request: machine.Access = .{ .space = block.space, .address = block.address, .width = block.width, .write = false };
        if (!ab.machine.access(ab, &request, &value)) continue;
        value = (value & ~SLEEP_ENABLE) | RELEASE;
        request.write = true;
        _ = ab.machine.access(ab, &request, &value);
    }
}
