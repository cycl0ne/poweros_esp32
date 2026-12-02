// SPDX-License-Identifier: MPL-2.0
//! Task contexts for exec on an x86-64 machine. A switched-out task is its
//! exception frame (trap.Frame), right below its stack pointer: the
//! general registers, the five words an `iretq` takes and the SSE state. A
//! task's context is the frame's address.
//!
//! **A task starts as if it had been called.** The frame is built so that
//! the `iretq` out of the exception enters `entry` with `arg` in the
//! register the first argument is in, on a stack whose top word is a
//! return address of zero - so a return from a task's code faults where it
//! happened instead of wandering off - and with the stack pointer where a
//! called function expects to find it. The frame itself sits below that,
//! on sixteen bytes, which is what FXRSTOR wants of the SSE state in it.
//! A task exception starts the same way, from a frame of its core's own:
//! the stack below the task's frame is still the kernel's while that frame
//! is made, so the exception's first instruction pushes the zero
//! (`pushException`).
//!
//! **The SSE state of a task that has not run yet** is not all zeroes: a
//! zeroed control word would leave every floating-point exception unmasked
//! and the first inexact result would trap. The two control words are set
//! to what the architecture starts a core with.

const std = @import("std");
const cpu = @import("cpu.zig");
const desc = @import("desc.zig");
const exec = @import("../../rom/libs/exec/exec.zig");
const exec_base = @import("../../rom/libs/exec/exec_base.zig");
const trap = @import("trap.zig");
const coretables = @import("coretables.zig");
const rest = @import("rest.zig");

pub var hardware: exec.TaskHardware = .{
    .init_context = initContext,
    .switch_now = switchNow,
    .idle = idle,
    .push_exception = pushException,
    .leave_exception = leaveException,
    .call_on_stack = callOnStack,
    .leaving = &one_leaving,
    .spot = taskSpot,
};

/// The task each core's dispatcher is switching away from, until start.S
/// has moved to the next task's stack, and clears it: one word a core, as
/// many as the machine has (`coretables.zig`). The trap exit reads the
/// pointer rather than an array's address, since the words are not in the
/// kernel's own image.
export var task_leaving_at: [*]usize = &one_leaving;
var one_leaving: [1]usize = .{0};

/// Each core's first context of a task exception (`pushException`), as
/// many as the machine has cores; one core's worth until the cores' tables
/// are laid out.
var exception_frames_at: [*]trap.Frame = &one_exception_frame;
var one_exception_frame: [1]trap.Frame = undefined;

/// This chip's share of the cores' tables.
pub fn layTables(bump: *coretables.Bump, count: u32) void {
    if (bump.take(usize, count)) |at| {
        task_leaving_at = at;
        hardware.leaving = at[0..count];
    }
    if (bump.take(trap.Frame, count)) |at| exception_frames_at = at;
}

/// RFLAGS of a task that has not run yet: bit 1 is always set, and the
/// interrupts are on.
const RFLAGS_START: u64 = 0x2 | cpu.FLAGS_IF;

/// The x87 control word a core starts with: extended precision, every
/// exception masked.
const FCW_START: u16 = 0x037F;
/// The SSE control word a core starts with: every exception masked, no
/// flush to zero, round to nearest.
const MXCSR_START: u32 = 0x1F80;
/// Where the two sit in FXSAVE's area.
const FX_FCW = 0;
const FX_MXCSR = 24;

/// A task's first context. Resuming it enters `entry` with `arg` as its
/// first argument, on the stack that ends at `stack_upper`, with this
/// core's interrupts on and the SSE state as new.
fn initContext(stack_upper: usize, entry: *const anyopaque, arg: *anyopaque) *anyopaque {
    const top = std.mem.alignBackward(usize, stack_upper, 16);
    const sp = top - 8;
    @as(*volatile usize, @ptrFromInt(sp)).* = 0; // a return from entry faults at 0
    const frame: *trap.Frame = @ptrFromInt(std.mem.alignBackward(usize, sp - trap.frame_offset, 16));
    fillContext(frame, sp, entry, arg);
    return frame;
}

/// `frame` made a first context: `entry(arg)` with the stack pointer at
/// `sp`, this core's interrupts on and the SSE state as new.
fn fillContext(frame: *trap.Frame, sp: usize, entry: *const anyopaque, arg: *anyopaque) void {
    frame.* = std.mem.zeroes(trap.Frame);
    frame.rip = @intFromPtr(entry);
    frame.cs = desc.GDT_CODE;
    frame.rflags = RFLAGS_START;
    frame.rsp = sp;
    frame.ss = desc.GDT_DATA;
    frame.rdi = @intFromPtr(arg);
    frame.rbp = 0; // the frame-pointer chain ends here
    writeWord(frame, FX_FCW, FCW_START);
    writeLong(frame, FX_MXCSR, MXCSR_START);
}

/// A task exception's first instructions (start.S): the return address of
/// zero pushed, and on to the entry in RAX.
extern const x64_exception_start: u8;

fn writeWord(frame: *trap.Frame, at: usize, value: u16) void {
    frame.fx[at] = @truncate(value);
    frame.fx[at + 1] = @truncate(value >> 8);
}

fn writeLong(frame: *trap.Frame, at: usize, value: u32) void {
    for (0..4) |byte| frame.fx[at + byte] = @truncate(value >> @intCast(8 * byte));
}

extern fn x64_call_on_stack(stack_upper: usize, code: *const anyopaque, arg: ?*anyopaque) callconv(.c) i32;

/// exec's NewStackRun: `code(arg)` on the stack that ends at `stack_upper`.
fn callOnStack(stack_upper: usize, code: *const anyopaque, arg: ?*anyopaque) i32 {
    return x64_call_on_stack(stack_upper, code, arg);
}

/// From task level: a syscall enters the kernel, and exec switches on the
/// way out.
fn switchNow() void {
    _ = trap.syscall(@intFromEnum(trap.Syscall.reschedule), 0);
}

/// The idle task's sleep, in the deepest of the core's idle states it is
/// expected to stay in long enough (`rest.zig`), or the halt. The core's
/// counter runs through every state the core keeps - it counts at a fixed
/// rate whatever the core is doing, which is what makes it this machine's
/// clock as well - so the time asleep is counted to the idle task, which is
/// where it belongs, and nothing has to be credited back the way it is on a
/// chip whose counter stops.
fn idle() void {
    rest.rest();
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
/// the kernel's own frames, and so would the return address of zero a new
/// task's stack starts with: until the resume, the word below the frame
/// holds the return address of the kernel's own call. So the exception
/// starts at x64_exception_start, which pushes the zero onto the
/// exception's stack and goes on to `entry`, in RAX. The resume reads every
/// register from the context with the interrupts masked - a non-maskable
/// interrupt or a machine check comes on a stack of the core's own - so
/// nothing else needs it after.
fn pushException(context: *anyopaque, entry: *const anyopaque) *anyopaque {
    const frame = &exception_frames_at[exec_base.coreId()];
    fillContext(frame, std.mem.alignBackward(usize, @intFromPtr(context), 16), &x64_exception_start, context);
    frame.rax = @intFromPtr(entry);
    return frame;
}

/// The kernel drops the exception's context and resumes `context`.
fn leaveException(context: *anyopaque) noreturn {
    _ = trap.syscall(@intFromEnum(trap.Syscall.leave_exception), @intFromPtr(context));
    unreachable;
}

/// GetTaskSpot's reading of a context (`TaskHardware.spot`): rip and rsp
/// from the frame, and the frame records up from rbp - the frame pointer
/// before at rbp, the return address 8 above it. The CPU keeps no return
/// address in a register, so `link` stays 0.
fn taskSpot(context: *anyopaque, lower: usize, upper: usize, spot: *@import("sdk").exec.TaskSpot) void {
    const frame: *const trap.Frame = @ptrCast(@alignCast(context));
    spot.pc = frame.rip;
    spot.sp = frame.rsp;
    exec.walkFrames(u64, spot, frame.rbp, lower, upper, 0, 8);
    exec.markRom(spot, @import("layout.zig").inKernel);
}
