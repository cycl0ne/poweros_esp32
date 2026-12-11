// SPDX-License-Identifier: MPL-2.0
//! Waitables (sdk/libs/exec/waitables.zig): SignalWaitable, ResetWaitable
//! and WaitForAny are a file each in this folder; this file is what they
//! share.
//!
//! A task in WaitForAny is on exec's list of waiters (`ExecBase.waiting`)
//! by a record on its own stack: the waitables it waits for, and when its
//! time runs out. SignalWaitable walks the list and wakes every task that
//! waits for the waitable it signalled; `expireWaitables` walks it for the
//! times that ran out. Either wakes a task with SIGF_SINGLE, the signal a
//! task waits on for exec, as it does for a semaphore. All of it is done
//! under Disable, which holds off every core's interrupts as well.
//!
//! **The time** is the system's uptime in microseconds. Core 0's tick
//! looks at it, and so does the kernel's timer at the soonest time limit
//! of all: exec tells the kernel that time (`Clock.wake`) whenever it
//! changes - a waiter with a sooner one, the soonest one's waiter gone,
//! the soonest one run out - and again from each tick while there is
//! one, and the kernel sets core 0's timer for it when it comes before
//! the next tick, which then calls `expireWaitables` at that time. So a
//! limit is kept to the timer's resolution and the time an interrupt
//! takes to be served, never short of it: a wait of 200 us is not one of
//! a tick. `ExecBase.wake_us` is what the kernel was told last; with
//! nobody waiting, or nobody with a limit, it is WAIT_FOREVER and the
//! kernel sets nothing.

const sdk = @import("sdk");
const _interrupt = @import("../interrupt/_interrupt.zig");
const _time = @import("../time/_time.zig");
const Task = sdk.exec.Task;
const Waitable = sdk.exec.Waitable;
const WAIT_FOREVER = sdk.exec.WAIT_FOREVER;

const ExecBase = @import("../exec.zig").ExecBase;

/// A task in WaitForAny.
pub const Record = struct {
    next: ?*Record = null,
    task: *Task,
    waitables: [*]const *Waitable,
    count: u32,
    /// The uptime, in microseconds, at which the time runs out;
    /// WAIT_FOREVER for never.
    deadline: u64,
    /// Set by `expire` when it has.
    timed_out: bool = false,
};

/// Where the first of `count` waitables that is signalled is in the list,
/// or null.
///
/// INPUTS:
/// - `waitables` - the list.
/// - `count` - how many.
pub fn firstSignalled(waitables: [*]const *Waitable, count: u32) ?u32 {
    for (waitables[0..count], 0..) |waitable, i| {
        if (@atomicLoad(u32, &waitable.signalled, .acquire) != 0) return @intCast(i);
    }
    return null;
}

/// `record` on the list of waiters, and the kernel told of its time limit
/// when it is the soonest. The caller has Disable.
///
/// INPUTS:
/// - `base` - exec: the list, and the time the kernel was told.
/// - `record` - the waiting task's record.
pub fn enlist(base: *ExecBase, record: *Record) void {
    record.next = base.waiting;
    base.waiting = record;
    if (record.deadline < base.wake_us) tell(base, record.deadline);
}

/// `record` off the list, if it is on it, and the kernel told of the
/// next soonest time limit when its own was the soonest. The caller has
/// Disable.
///
/// INPUTS:
/// - `base` - exec: the list, and the time the kernel was told.
/// - `record` - the record.
pub fn delist(base: *ExecBase, record: *Record) void {
    var link: *?*Record = &base.waiting;
    while (link.*) |at| : (link = &at.next) {
        if (at != record) continue;
        link.* = at.next;
        if (!record.timed_out and record.deadline == base.wake_us) retell(base);
        return;
    }
}

/// The soonest time limit of the waiters whose time has not run out,
/// WAIT_FOREVER for none. The caller has Disable.
///
/// INPUTS:
/// - `base` - exec: the list.
fn soonest(base: *ExecBase) u64 {
    var first: u64 = WAIT_FOREVER;
    var at = base.waiting;
    while (at) |record| : (at = record.next) {
        if (!record.timed_out and record.deadline < first) first = record.deadline;
    }
    return first;
}

/// The kernel told that the soonest time limit is `when` (`Clock.wake`),
/// and that kept as what it was told. The caller has Disable.
///
/// INPUTS:
/// - `base` - exec: the time the kernel was told.
/// - `when` - the uptime, in microseconds; WAIT_FOREVER for none.
fn tell(base: *ExecBase, when: u64) void {
    base.wake_us = when;
    _time.clock.wake(when);
}

/// The kernel told of the soonest time limit when it is not what it was
/// told last. The caller has Disable.
///
/// INPUTS:
/// - `base` - exec: the list, and the time the kernel was told.
fn retell(base: *ExecBase) void {
    const first = soonest(base);
    if (first != base.wake_us) tell(base, first);
}

/// Every task that waits for `waitable` woken. The caller has Disable.
///
/// INPUTS:
/// - `base` - exec: the list, and the jump table `Signal` goes through.
/// - `waitable` - the waitable signalled.
pub fn wake(base: *ExecBase, waitable: *const Waitable) void {
    var at = base.waiting;
    while (at) |record| : (at = record.next) {
        for (record.waitables[0..record.count]) |one| {
            if (one != waitable) continue;
            base.iface().Signal(record.task, sdk.exec.tasks.SIGF_SINGLE);
            break;
        }
    }
}

/// The waiters whose time has run out by `now` told so, and woken.
/// The caller has Disable.
///
/// INPUTS:
/// - `base` - exec: the list, and the jump table `Signal` goes through.
/// - `now` - the uptime, in microseconds.
pub fn expire(base: *ExecBase, now: u64) void {
    var at = base.waiting;
    while (at) |record| : (at = record.next) {
        if (record.timed_out or now < record.deadline) continue;
        @atomicStore(bool, &record.timed_out, true, .release);
        base.iface().Signal(record.task, sdk.exec.tasks.SIGF_SINGLE);
    }
}

/// The waiters whose time has run out woken, and the kernel told of the
/// soonest time limit left: from core 0's tick, and from the kernel's
/// timer at the time it was told (`Clock.wake`). Nothing is read with
/// nobody waiting.
///
/// The kernel is told even when the time has not changed, while there is
/// one: a kernel that sets its timer only for a time before its next tick
/// sets it from the tick before that time.
///
/// The list is under the system's interrupt lock (`WaitForAny` takes it
/// with Disable), which this takes: the kernel's tick calls it of its
/// own, not through an interrupt chain that would hold it already. A
/// chain that does is let in, as the lock nests.
///
/// INPUTS:
/// - `base` - exec: the list and the lock.
pub fn expireWaitables(base: *ExecBase) void {
    if (base.waiting == null) return;
    _interrupt.takeSystemInterrupts(base, @returnAddress());
    defer _interrupt.dropSystemInterrupts(base);
    expire(base, _time.clock.uptimeUs());
    const first = soonest(base);
    if (first != WAIT_FOREVER or first != base.wake_us) tell(base, first);
}

/// A task removed while it waits taken off the list: its record is on
/// its stack, which goes with it.
///
/// INPUTS:
/// - `base` - exec: the list.
/// - `task` - the task, which does not run.
pub fn withdraw(base: *ExecBase, task: *Task) void {
    const sys = base.iface();
    sys.Disable();
    defer sys.Enable();
    var link: *?*Record = &base.waiting;
    while (link.*) |at| {
        if (at.task == task) {
            link.* = at.next;
        } else {
            link = &at.next;
        }
    }
    retell(base);
}
