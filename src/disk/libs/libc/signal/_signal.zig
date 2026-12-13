// SPDX-License-Identifier: MIT
//! Signals, as C has them, on a system that has none of that kind.
//!
//! **What there is.** A signal of C's is a number and a handler. Nothing
//! in PowerOS sends a program one: a fault of the processor is exec's
//! own affair, and no task is stopped by another. So five of C's six
//! signals happen when the program raises them itself (`raise`, and
//! `abort` for SIGABRT), and the sixth, SIGINT, is the Ctrl-C of the
//! console: the break signal of exec that dos's commands look at
//! (`SIGBREAKF_CTRL_C`).
//!
//! **Nothing interrupts.** A handler runs when the library looks, on
//! the program's own task and stack, between two things the program
//! does: at `raise`, when a stream is read or written (`poll`, which
//! the streams call first), when a console's line is waited for
//! (`consoleRead`), and when `nanosleep` is broken off. A program that
//! computes without reading or writing anything is not broken into.
//! So a handler may do what any function may - call the library, leave
//! by `longjmp` - and `sig_atomic_t` is safe by being an int.
//!
//! **The default action ends the program**, and a library cannot leave
//! a program: its start can (`sdk/libc/start.zig`, by `longjmp` to
//! where `main` was called). The start hands the library that way out
//! once, before `main` (`libc_way_out`), and the default action goes
//! through it. An opener that handed none - C code that is part of a
//! library, with no program of its own to end - has no default action,
//! and is not listened for either: its task's Ctrl-C belongs to whoever
//! runs it.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const libc_complain = @import("../context/libc_complain.zig").libc_complain;

/// What an opener's base holds of signals.
pub const State = extern struct {
    /// Each signal's handler, by its number: a function's address,
    /// SIG_DFL or SIG_IGN.
    handlers: [libc.NSIG]libc.SignalHandler = @splat(libc.SIG_DFL),
    /// The way out of the program, once its start handed it over.
    leave: ?libc.LeaveFn = null,
    /// What a console's READ goes out on (`consoleRead`), made at the
    /// first: its port is the reading task's.
    request: ?*dos.DosRequest = null,
};

/// Whether `number` is one of C's six signals.
pub fn known(number: c_int) bool {
    return switch (number) {
        libc.SIGINT, libc.SIGILL, libc.SIGABRT, libc.SIGFPE, libc.SIGSEGV, libc.SIGTERM => true,
        else => false,
    };
}

/// Whether Ctrl-C is this opener's to take: it has a way out for the
/// default action, or said itself what SIGINT is to do.
pub fn listening(base: *LibCBase) bool {
    return base.signals.leave != null or base.signals.handlers[@intCast(libc.SIGINT)] != libc.SIG_DFL;
}

/// Looks whether Ctrl-C was pressed, and raises SIGINT if so: the break
/// signal is taken from the task. Called where nothing is held that the
/// program's end would lose - by the streams before a read and before
/// a write.
pub fn poll(base: *LibCBase) void {
    if (!listening(base)) return;
    if (base.sys_base.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C == 0) return;
    _ = deliver(base, libc.SIGINT);
}

/// Up to `length` bytes read from a console, as dos's `Read` reads
/// them, with Ctrl-C heard while the line is waited for: the READ goes
/// out without waiting (`StartRead`), and a break that comes meanwhile
/// asks the console for it back (`AbortPkt`) and is delivered as
/// SIGINT. When the program lives on - SIGINT handled or ignored - the
/// READ goes out again, and what was typed before the break is still on
/// the line. The count, or -1 with IoErr. An opener that is not
/// listened for, or that can have no request, reads as `Read` does; a
/// console that cannot give a READ back (before dos.library 1.32)
/// keeps it until its line comes, and the break is delivered then.
pub fn consoleRead(base: *LibCBase, handle: *dos.FileHandle, dest: [*]u8, length: isize) isize {
    if (!listening(base)) return base.dos.Read(handle, dest, length);
    const request = requestOf(base) orelse return base.dos.Read(handle, dest, length);
    const mask = request.port.?.sigMask() | exec.SIGBREAKF_CTRL_C;
    while (true) {
        poll(base);
        if (!base.dos.StartRead(handle, dest, length, request)) return -1;
        var broken = false;
        while (!base.dos.CheckRequest(request)) {
            const got = base.sys_base.Wait(mask);
            if (got & exec.SIGBREAKF_CTRL_C != 0 and !broken) {
                broken = true;
                if (handle.task) |handler| base.dos.AbortPkt(handler, &request.packet);
            }
        }
        const count = base.dos.WaitRequest(request);
        if (!broken) return count;
        const code = base.dos.IoErr();
        // The break back on the task, for `poll`: at the loop's top when
        // the READ was given back, at the next read or write when its
        // line had come first.
        _ = base.sys_base.SetSignal(exec.SIGBREAKF_CTRL_C, exec.SIGBREAKF_CTRL_C);
        if (count >= 0 or code != dos.ERROR_BREAK) return count;
    }
}

/// The opener's request for `consoleRead`, made at the first call.
fn requestOf(base: *LibCBase) ?*dos.DosRequest {
    if (base.signals.request) |request| return request;
    const made = base.dos.AllocDosObject(dos.DOS_REQUEST, null) orelse return null;
    const request: *dos.DosRequest = @ptrCast(@alignCast(made));
    if (request.port == null) {
        base.dos.FreeDosObject(dos.DOS_REQUEST, made);
        return null;
    }
    base.signals.request = request;
    return request;
}

/// What an opener's signals hold let go, when the library is closed.
pub fn close(base: *LibCBase) void {
    if (base.signals.request) |request| base.dos.FreeDosObject(dos.DOS_REQUEST, request);
    base.signals.request = null;
}

/// What the signal `number`, one of the six, does now: nothing when it
/// is ignored, its handler called, or the default action, which does
/// not come back. False when the default action has no way out of the
/// program.
pub fn deliver(base: *LibCBase, number: c_int) bool {
    const handler = base.signals.handlers[@intCast(number)];
    if (handler == libc.SIG_IGN) return true;
    if (handler != libc.SIG_DFL) {
        const function: libc.SignalFn = @ptrFromInt(handler);
        function(number);
        return true;
    }
    const leave = base.signals.leave orelse return false;
    if (number == libc.SIGINT) {
        // As dos's own commands answer Ctrl-C: the line, and a warning
        // for the shell.
        const line = "***Break\n";
        _ = _stream.write(base, &base.streams.standard[2], line, line.len);
        leave(dos.RETURN_WARN);
    }
    libc_complain(base, switch (number) {
        libc.SIGABRT => "aborted",
        libc.SIGFPE => "arithmetic error",
        libc.SIGILL => "illegal instruction",
        libc.SIGSEGV => "invalid memory access",
        else => "terminated",
    });
    leave(libc.EXIT_FAILURE);
}
