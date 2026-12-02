// SPDX-License-Identifier: MPL-2.0
//! Task contexts for exec on the Xtensa LX7 (windowed ABI). A switched-out
//! task is its exception frame (trap.Frame, frame_offset below its stack
//! pointer) plus its call chain, which start.S spilled to its stack.

const std = @import("std");
const cpu = @import("cpu.zig");
const exec = @import("../../rom/libs/exec/exec.zig");
const exec_base = @import("../../rom/libs/exec/exec_base.zig");
const trap = @import("trap.zig");

const ps_excm: u32 = 1 << 4;
const ps_um: u32 = 1 << 5;
/// PS.CALLINC = 1: `entry` rotates the window as after a call4.
const ps_callinc_4: u32 = 1 << 16;
const ps_woe: u32 = 1 << 18;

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
/// has written its windows to its stack and moved to the next task's
/// stack, and clears it. Internal memory (.bss).
export var task_leaving: [2]usize = .{ 0, 0 };

/// A task's first context. Resuming it (rfe) enters `entry` as if called
/// with call4 from a frame whose stack pointer is the top of the task's
/// stack, with `arg` as the first argument and interrupts enabled. That
/// calling frame's window stays live, so spills of `entry`'s frame find a
/// valid caller stack pointer.
fn initContext(stack_upper: usize, entry: *const anyopaque, arg: *anyopaque) *anyopaque {
    const sp = std.mem.alignBackward(usize, stack_upper, 16);
    const frame: *trap.Frame = @ptrFromInt(sp - trap.frame_offset);
    fillContext(frame, sp, entry, arg);
    return frame;
}

/// `frame` made a first context: `entry(arg)` as if called with call4 from
/// a frame whose stack pointer is `sp`.
fn fillContext(frame: *trap.Frame, sp: usize, entry: *const anyopaque, arg: *anyopaque) void {
    frame.* = std.mem.zeroes(trap.Frame);
    frame.pc = @intCast(@intFromPtr(entry));
    frame.ps = ps_excm | ps_um | ps_callinc_4 | ps_woe;
    frame.a[1] = @intCast(sp);
    frame.a[4] = 0; // return address: entry never returns
    frame.a[6] = @intCast(@intFromPtr(arg)); // becomes entry's a2
}

/// Each core's first context of a task exception (`pushException`), one a
/// core. Internal memory (.bss).
var exception_frames: [2]trap.Frame = undefined;

extern fn xtensa_call_on_stack(stack_upper: usize, code: *const anyopaque, arg: ?*anyopaque) callconv(.c) i32;

/// exec's NewStackRun: `code(arg)` on the stack that ends at
/// `stack_upper` (stack.S: the windows spilled first, a1 moved around the
/// call).
fn callOnStack(stack_upper: usize, code: *const anyopaque, arg: ?*anyopaque) i32 {
    return xtensa_call_on_stack(stack_upper, code, arg);
}

/// From task level: a syscall enters the kernel, and exec switches on the
/// way out.
fn switchNow() void {
    _ = trap.syscall(@intFromEnum(trap.Syscall.reschedule), 0);
}

fn idle() void {
    cpu.waitForInterrupt();
}

/// A task exception: a first context as for a new task, whose stack starts
/// right below the frame of where the task was, so that frame and the
/// task's spilled windows above it stay untouched.
///
/// The context itself is the core's own, not on the task's stack: exec
/// pushes an exception on the way into a task, which this core resumes
/// straight away, and the task may be the one the core was interrupted in
/// - its frame is `context`, and the kernel is running right below it, on
/// the same stack, until the resume: the trampoline's frame covers the
/// task's, and the dispatcher's frames are below that. A context there
/// would be written over the kernel's own frames. The resume takes the
/// stack pointer from the context's a1 (start.S) and every other register
/// with exception mode on (PS.EXCM), so nothing else needs it after.
fn pushException(context: *anyopaque, entry: *const anyopaque) *anyopaque {
    const frame = &exception_frames[exec_base.coreId()];
    fillContext(frame, std.mem.alignBackward(usize, @intFromPtr(context), 16), entry, context);
    return frame;
}

/// The kernel drops the exception's context and resumes `context`
/// (start.S spills the exception's windows first, as for a task switch).
fn leaveException(context: *anyopaque) noreturn {
    _ = trap.syscall(@intFromEnum(trap.Syscall.leave_exception), @intCast(@intFromPtr(context)));
    unreachable;
}

/// GetTaskSpot's reading of a context (`TaskHardware.spot`): pc, a1 and
/// a0 from the frame - a0's top two bits are the window's increment, and
/// the address's own are pc's. The frames above are in the register
/// windows until the task switches, so no chain is walked.
fn taskSpot(context: *anyopaque, _: usize, _: usize, spot: *@import("sdk").exec.TaskSpot) void {
    const frame: *const trap.Frame = @ptrCast(@alignCast(context));
    spot.pc = frame.pc;
    spot.sp = frame.a[1];
    if (frame.a[0] != 0) spot.link = (frame.a[0] & 0x3FFF_FFFF) | (frame.pc & 0xC000_0000);
    exec.markRom(spot, inRom);
}

/// Whether an address is the ROM's code: flash text or IRAM.
fn inRom(address: usize) bool {
    const layout = @import("layout.zig");
    return (address >= layout.flashTextStart() and address < layout.flashTextEnd()) or
        (address >= layout.iramStart() and address < layout.iramEnd());
}
