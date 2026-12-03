// SPDX-License-Identifier: MPL-2.0
//! Task contexts for exec on a RISC-V 64 machine in supervisor mode. A
//! switched-out task is its trap frame (trap.Frame), right below its stack
//! pointer: the integer registers, the trap's CSRs and, when the task has
//! used the FPU, the FPU's registers. A task's context is the frame's
//! address.

const std = @import("std");
const cpu = @import("cpu.zig");
const exec = @import("../../rom/libs/exec/exec.zig");
const exec_base = @import("../../rom/libs/exec/exec_base.zig");
const timer = @import("timer.zig");
const trap = @import("trap.zig");
const systimer = @import("sdk").hardware.systimer;

pub const hardware: exec.TaskHardware = .{
    .init_context = initContext,
    .switch_now = switchNow,
    .idle = idle,
    .push_exception = pushException,
    .leave_exception = leaveException,
    .call_on_stack = callOnStack,
    .leaving = &task_leaving,
    .spot = taskSpot,
};

/// The task each core's dispatcher is switching away from, until start.S
/// has moved to the next task's stack, and clears it.
export var task_leaving: [cpu.max_cores]usize = @splat(0);

/// A task's first context. Resuming it (sret) enters `entry` with `arg`
/// as its first argument, on a stack whose top is `stack_upper` rounded
/// down to 16 bytes, in supervisor mode with interrupts on and the FPU
/// unused.
fn initContext(stack_upper: usize, entry: *const anyopaque, arg: *anyopaque) *anyopaque {
    const sp = std.mem.alignBackward(usize, stack_upper, 16);
    const frame: *trap.Frame = @ptrFromInt(sp - trap.frame_offset);
    fillContext(frame, sp, entry, arg);
    return frame;
}

/// `frame` made a first context: `entry(arg)` on the stack from `sp` down.
fn fillContext(frame: *trap.Frame, sp: usize, entry: *const anyopaque, arg: *anyopaque) void {
    frame.* = std.mem.zeroes(trap.Frame);
    frame.sepc = @intFromPtr(entry);
    frame.sstatus = cpu.SSTATUS_SPP_S | cpu.SSTATUS_SPIE | cpu.SSTATUS_FS_INITIAL;
    frame.x[2] = sp;
    frame.x[1] = 0; // return address: entry never returns
    frame.x[10] = @intFromPtr(arg);
}

/// Each core's first context of a task exception (`pushException`).
var exception_frames: [cpu.max_cores]trap.Frame = undefined;

extern fn riscv_call_on_stack(stack_upper: usize, code: *const anyopaque, arg: ?*anyopaque) callconv(.c) i32;

/// exec's NewStackRun: `code(arg)` on the stack that ends at `stack_upper`.
fn callOnStack(stack_upper: usize, code: *const anyopaque, arg: ?*anyopaque) i32 {
    return riscv_call_on_stack(stack_upper, code, arg);
}

/// From task level: a syscall enters the kernel, and exec switches on the
/// way out.
fn switchNow() void {
    _ = trap.syscall(@intFromEnum(trap.Syscall.reschedule), 0);
}

/// The idle task's sleep. exec counts a core's time in cycles, and the
/// U74's cycle counter stops in `wfi`, so the sleep is timed on `time` as
/// well and what the counter missed counted to idle (exec's `idleSlept`) -
/// with the interrupts masked over it, so before the interrupt that ends
/// it is taken. `wfi` wakes for any interrupt sie lets through, masked or
/// not. Where the counter runs on (QEMU), it misses nothing.
fn idle() void {
    _ = cpu.disableInterrupts();
    const time_before = timer.now();
    const cycles_before = exec_base.cycles();
    cpu.waitForInterrupt();
    const counted = exec_base.cycles() -% cycles_before;
    const slept = cyclesIn(time_before, timer.now());
    if (slept > counted) exec.idleSlept(exec.SysBase, @intCast(@min(slept - counted, std.math.maxInt(u32))));
    cpu.enableInterrupts();
}

/// The CPU's cycles in the system counter's time from `before` to `after`:
/// none if the counter reads lower after, and at most what 64 bits hold.
/// The ticks times the clock's rate pass 64 bits after a sleep of some
/// minutes, which a hart's `wfi` lasts where the tick has not ended it - a
/// virtual machine whose host slept.
fn cyclesIn(before: u64, after: u64) u64 {
    const ticks = if (after > before) after - before else 0;
    const hz = timer.timebase_hz;
    return (ticks / hz) *| timer.cpu_hz +| (ticks % hz) * timer.cpu_hz / hz;
}

/// A task exception: a first context as for a new task, whose stack starts
/// right below the frame of where the task was, so that frame stays
/// untouched.
///
/// The context itself is the core's own, not on the task's stack: exec
/// pushes an exception on the way into a task, which this core resumes
/// straight away, and the task may be the one the core was interrupted in
/// - its frame is `context`, and the kernel is running right below it, on
/// the same stack, until the resume. A context there would be written over
/// the kernel's own frames. The resume reads every register from the
/// context with the interrupts off, so nothing else needs it after.
fn pushException(context: *anyopaque, entry: *const anyopaque) *anyopaque {
    const frame = &exception_frames[exec_base.coreId()];
    fillContext(frame, std.mem.alignBackward(usize, @intFromPtr(context), 16), entry, context);
    return frame;
}

/// The kernel drops the exception's context and resumes `context`.
fn leaveException(context: *anyopaque) noreturn {
    _ = trap.syscall(@intFromEnum(trap.Syscall.leave_exception), @intFromPtr(context));
    unreachable;
}

/// GetTaskSpot's reading of a context (`TaskHardware.spot`): sepc, sp and
/// ra from the frame, and the frame records up from s0 - the RISC-V
/// frame keeps the frame pointer before 16 below its own and the return
/// address 8 below it.
fn taskSpot(context: *anyopaque, lower: usize, upper: usize, spot: *@import("sdk").exec.TaskSpot) void {
    const frame: *const trap.Frame = @ptrCast(@alignCast(context));
    spot.pc = frame.sepc;
    spot.sp = frame.x[2];
    spot.link = frame.x[1];
    exec.walkFrames(u64, spot, frame.x[8], lower, upper, -16, -8);
    exec.markRom(spot, @import("layout.zig").inKernel);
}
