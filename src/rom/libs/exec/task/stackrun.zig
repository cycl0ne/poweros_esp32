// SPDX-License-Identifier: MPL-2.0
//! StackRun: runs a function on a stack the caller gives - a block it
//! keeps for its calls that go deep, made once rather than for each call
//! as NewStackRun's is. The task's stack bounds are moved for the call and
//! put back after it, so a stack check sees the right ones - and the check
//! is off while the bounds and the stack pointer disagree: from the moment
//! the bounds move until the code runs on the new stack, and from its
//! return until they are back. The task's own bounds are named meanwhile
//! (`Task.home_lower`, `home_upper`), where Kill starts its end.
//! NewStackRun is the same on a block made for the call (`runOn`).

const sdk = @import("sdk");
const _task = @import("_task.zig");

const ExecBase = @import("../exec.zig").ExecBase;
const Task = sdk.exec.Task;

/// Runs a function on a stack the caller gives, and comes back.
///
/// SYNOPSIS:
/// ```zig
/// fn StackRun(base: *ExecBase, code: sdk.exec.StackFn, arg: ?*anyopaque,
///     stack: *anyopaque, stack_size: u32) i32
/// ```
///
/// SINCE: 1.49. LVO -628.
///
/// INPUTS:
/// - `code` - what to run. It is handed `arg` and answers an `i32`.
/// - `arg` - passed through untouched.
/// - `stack` - the block that is the stack, by its lowest byte.
/// - `stack_size` - the block's bytes. The part from its first 16-byte
///   boundary to its last is the stack, and must be at least a task's
///   smallest (1 KiB).
///
/// RESULT:
/// What `code` answered, or -1 if the block is too small for a stack -
/// and then `code` was not run.
///
/// BEHAVIOR:
/// As NewStackRun, on the caller's block rather than on one made for the
/// call: the running task's `sp_lower` and `sp_upper` follow the block
/// while the code runs and are put back afterwards, so anything that
/// checks how much stack is left sees the right one. It is a call, not a
/// task: the same task runs `code`, on different memory, and control
/// comes back when it returns.
///
/// **The block is guarded** as NewStackRun's stack is: its bottom words
/// are written with the guard - a wide one while memory debugging is on
/// and the block is 4 KiB or more - the dispatcher checks them while
/// `code` runs, and this call checks them once more when it returns. A
/// block `code` ran past the end of is a dead-end alert, `AN_StackProbe`,
/// rather than memory quietly written over below it.
///
/// **On the block already** - the task's bounds are the block's, as they
/// are while `code` calls back in here with the same block - `code` runs
/// where it is, on the stack it is on: nothing moves, and the frames
/// below are not written over from the top of the block again.
///
/// Nothing is allocated: the call costs the switch and the guard's words,
/// little enough for each call of a path that runs often.
///
/// CONTEXT:
/// - Waits: only if `code` does.
/// - Interrupts: no. It runs on a task's stack.
/// - Locks: none needed.
/// - Process: whatever `code` needs. It stays the same task, so a Process
///   is still a Process inside it.
///
/// OWNERSHIP:
/// The block stays the caller's, and holds nothing of worth once the call
/// has returned. It must not be freed while a call runs on it, nor be
/// handed to two tasks at once: each runs from its top.
///
/// NOTES:
/// What a library keeps for its calls that go deep, so that a caller with
/// a small stack - a command, with 32 KiB on the 64-bit boards - can make
/// them: css.library's cascade has a stack of its own for its styling.
/// NewStackRun is this call on a block made for it and freed after it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NewStackRun`, `CreateTask`, `AddTask`
///
/// EXAMPLES:
/// ```zig
/// const stack = sys.AllocMem(64 * 1024, exec.MEMF_ANY) orelse return error.OutOfMemory;
/// defer sys.FreeMem(stack, 64 * 1024);
/// const rc = sys.StackRun(&styleIt, ctx, stack, 64 * 1024);
/// ```
pub fn StackRun(base: *ExecBase, code: sdk.exec.StackFn, arg: ?*anyopaque, stack: *anyopaque, stack_size: u32) i32 {
    const lower = _task.alignUp(@intFromPtr(stack), 16);
    const upper = (@intFromPtr(stack) + stack_size) & ~@as(usize, 15);
    if (upper <= lower or upper - lower < _task.min_stack_size) return -1;
    const task = base.iface().FindTask(null).?;
    if (task.sp_lower == lower and task.sp_upper == upper) return code(arg);
    return runOn(base, task, code, arg, lower, upper);
}

/// `code(arg)` on the stack from `new_lower` to `new_upper`, both on 16
/// bytes, with the task's bounds on it meanwhile and its guard written and
/// checked: StackRun's part, and NewStackRun's on the block it made.
pub fn runOn(base: *ExecBase, task: *Task, code: sdk.exec.StackFn, arg: ?*anyopaque, new_lower: usize, new_upper: usize) i32 {
    // Volatile, in this order: an interrupt on this core may switch the
    // task away between any two of these stores and check what it finds.
    const flags: *volatile u8 = &task.flags;
    const sp_lower: *volatile usize = &task.sp_lower;
    const sp_upper: *volatile usize = &task.sp_upper;
    const lower = sp_lower.*;
    const upper = sp_upper.*;
    // The task's own stack, named while it is on another - before the
    // bounds move and until they are back. A call inside another leaves
    // the outer one's.
    const home_lower: *volatile usize = &task.home_lower;
    const home_upper: *volatile usize = &task.home_upper;
    const outermost = home_upper.* == 0;
    if (outermost) {
        home_lower.* = lower;
        home_upper.* = upper;
    }
    // The task's own stack's guard, put back afterwards; the new stack's is
    // its own - wide while memory debugging is on and there is room, as a
    // task started then gets - and checked while the code runs on it.
    const guard_flags = sdk.exec.TF_GUARDED | sdk.exec.TF_WIDEGUARD;
    const saved = flags.* & guard_flags;
    flags.* &= ~guard_flags;
    const wide = base.mem_debug.on and new_upper - new_lower >= _task.wide_guard_stack;
    const words: usize = if (wide) _task.wide_guard_words else _task.guard_words;
    _task.writeGuard(new_lower, words);
    if (wide) flags.* |= sdk.exec.TF_WIDEGUARD;
    sp_lower.* = new_lower;
    sp_upper.* = new_upper;
    var run: OnNewStack = .{ .code = code, .arg = arg, .flags = flags };
    const result = _task.task_hardware.call_on_stack(new_upper, @ptrCast(&onNewStack), &run);
    sp_lower.* = lower;
    sp_upper.* = upper;
    if (outermost) {
        home_upper.* = 0;
        home_lower.* = 0;
    }
    flags.* = (flags.* & ~guard_flags) | saved;
    if (!_task.guardIntact(new_lower, words)) {
        _task.stackOverrun(new_lower);
    }
    return result;
}

/// What the first frame on the new stack needs: the code and its argument,
/// and the task's flags, whose stack check it turns on and off.
const OnNewStack = struct {
    code: sdk.exec.StackFn,
    arg: ?*anyopaque,
    flags: *volatile u8,
};

/// The code, on the new stack: the dispatcher checks the task against its
/// new bounds from here, where the stack pointer is in them, until just
/// before it leaves them again.
fn onNewStack(arg: ?*anyopaque) callconv(.c) i32 {
    const run: *const OnNewStack = @ptrCast(@alignCast(arg.?));
    run.flags.* |= sdk.exec.TF_GUARDED;
    const result = run.code(run.arg);
    run.flags.* &= ~sdk.exec.TF_GUARDED;
    return result;
}
