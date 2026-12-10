// SPDX-License-Identifier: MIT
//! Except: a task's exception code, run in the middle of what the task is
//! doing.
//!
//! The program's own task sets its exception code on a signal of its own
//! (SetExcept) and computes, never waiting. A helper task signals it -
//! SIGNALS times, 500 without it - and waits after each for the exception
//! code's answer before it sends the next, so each signal runs the code
//! once. On a machine of more than one core the helper runs on another
//! core and its signal finds the task running: exec brings the exception
//! code in on the task's own core, between two of its instructions, on its
//! stack below where it was. On one core the code runs as the task is
//! switched back in. The code counts itself, answers the helper and leaves
//! the exception on.
//!
//! What it checks: the code ran once for every signal, and what the task
//! computed meanwhile - a sum it keeps in its registers, round after round
//! - comes out as the sum of the rounds it counted, so every exception
//! gave the task back as it was.
//!
//! The helper is made waiting for the go, and its end message is set
//! (SetTaskEndMsg) before it is let go: the program goes on - and its code
//! may go - only once that message is back. Ctrl-C ends the run early: the
//! exception goes off first, then the helper is told, so no exception code
//! answers a helper that has gone.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const Task = exec.Task;
const Printf = dos.stdio.Printf;

const NAME = "Except";
const VERSION_STRING = "\x00$VER: Except 1.1 (10.12.2026)\r\n";
const TEMPLATE = "SIGNALS/N";

const default_signals = 500;
const helper_stack = 4096 * @sizeOf(usize);
/// The helper's signals: ones every new task has free.
const go_signal: u32 = 1 << 30;
const answer_signal: u32 = 1 << 31;
/// How many rounds the task computes between two looks for Ctrl-C.
const rounds_between_looks = 1 << 20;

/// What the task, its exception code and the helper share.
const Run = struct {
    sys: *ExecBase = undefined,
    /// The task the signals go to, and the signal its exception is on.
    task: ?*Task = null,
    except_signal: u32 = 0,
    helper: ?*Task = null,
    wanted: u32 = default_signals,
    /// Signals the helper sent, and times the exception code ran.
    sent: u32 = 0,
    ran: u32 = 0,
    /// Set by the helper once it sends no more.
    done: bool = false,
};
var run: Run = .{};

/// The exception code, on the task, in the middle of its computing:
/// counted, the helper answered, the exception left on.
fn exceptionCode(signals: u32, data: ?*anyopaque) callconv(.c) u32 {
    const state: *Run = @ptrCast(@alignCast(data.?));
    const ran: *volatile u32 = &state.ran;
    ran.* += 1;
    state.sys.Signal(state.helper.?, answer_signal);
    return signals;
}

/// The helper: a signal to the task, then a wait for the exception code's
/// answer, as many times as wanted or until Ctrl-C.
fn helperCode(sys: *ExecBase) callconv(.c) void {
    _ = sys.Wait(go_signal);
    const sent: *volatile u32 = &run.sent;
    while (sent.* < run.wanted) {
        sys.Signal(run.task.?, run.except_signal);
        sent.* += 1;
        if (sys.Wait(answer_signal | exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0) break;
    }
    @as(*volatile bool, &run.done).* = true;
}

/// 0 + 1 + ... + (count - 1), wrapping as the task's sum does: the even
/// one of count and count - 1 halved first.
fn sumBelow(count: u64) u64 {
    if (count == 0) return 0;
    return if (count % 2 == 0) (count / 2) *% (count - 1) else count *% ((count - 1) / 2);
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [1]usize = @splat(0);
    const rda = dl.ReadArgs(TEMPLATE, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const signals_given = dos.rdargs.number(argv[0]) orelse default_signals;
    if (signals_given < 1) {
        _ = Printf(dl, "%s: SIGNALS is at least 1\n", .{@as([*:0]const u8, NAME)});
        return dos.RETURN_ERROR;
    }

    run = .{ .sys = sys, .wanted = @intCast(signals_given) };
    const task = sys.FindTask(null).?;
    const bit = sys.AllocSignal(-1);
    if (bit < 0) return dos.RETURN_FAIL;
    defer sys.FreeSignal(bit);
    const ended = sys.CreateMsgPort() orelse return dos.RETURN_FAIL;
    defer sys.DeleteMsgPort(ended);

    // The helper, waiting for the go until its end message is set.
    const helper = sys.CreateTask("Except helper", 0, &helperCode, helper_stack) orelse return dos.RETURN_FAIL;
    var helper_ended: exec.Message = .{ .reply_port = ended };
    sys.SetTaskEndMsg(helper, &helper_ended);
    run.task = task;
    run.helper = helper;
    run.except_signal = @as(u32, 1) << @intCast(bit);

    // The code set before the signal is put in the exception set.
    const old_code = task.except_code;
    const old_data = task.except_data;
    task.except_data = &run;
    task.except_code = &exceptionCode;
    _ = sys.SetExcept(run.except_signal, run.except_signal);
    sys.Signal(helper, go_signal);

    // Computing, never waiting, until the helper is done.
    const done: *volatile bool = &run.done;
    var rounds: u64 = 0;
    var sum: u64 = 0;
    var stopped = false;
    while (!done.*) : (rounds += 1) {
        sum +%= rounds;
        if (rounds % rounds_between_looks == 0 and !stopped and dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) {
            stopped = true;
            _ = sys.SetExcept(0, run.except_signal);
            sys.Signal(helper, exec.SIGBREAKF_CTRL_C);
        }
    }
    _ = sys.SetExcept(0, run.except_signal);
    _ = sys.SetSignal(0, run.except_signal);
    task.except_code = old_code;
    task.except_data = old_data;
    // The helper gone - its end message back - before its code may go.
    _ = sys.WaitPort(ended);
    _ = sys.GetMsg(ended);

    const sent = @as(*volatile u32, &run.sent).*;
    const ran = @as(*volatile u32, &run.ran).*;
    const sum_right = sum == sumBelow(rounds);
    _ = Printf(dl, "%u signals sent, the exception code ran %u times\n", .{ sent, ran });
    _ = Printf(dl, "%lu rounds computed meanwhile, their sum %s\n", .{ rounds, @as([*:0]const u8, if (sum_right) "right" else "WRONG") });
    if (stopped) {
        _ = dl.PrintFault(dos.ERROR_BREAK, null);
        return if (sum_right) dos.RETURN_WARN else dos.RETURN_FAIL;
    }
    const failed = ran != sent or !sum_right;
    _ = Printf(dl, "%s\n", .{@as([*:0]const u8, if (failed) "FAILED" else "passed")});
    return if (failed) dos.RETURN_FAIL else dos.RETURN_OK;
}

export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
