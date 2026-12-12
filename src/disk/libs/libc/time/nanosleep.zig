// SPDX-License-Identifier: MIT
//! nanosleep: waits a while.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const libc = sdk.libc;
const timer = sdk.devices.timer;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _signal = @import("../signal/_signal.zig");
const _time = @import("_time.zig");

/// Waits for the time given, or until Ctrl-C.
///
/// SYNOPSIS:
/// ```zig
/// fn nanosleep(base: *LibCBase, wanted: *const libc.timespec, left: ?*libc.timespec) c_int
/// ```
///
/// SINCE: 1.1. LVO -1216.
///
/// INPUTS:
/// - `wanted`: how long to wait: seconds, and nanoseconds from 0 to
///   999999999.
/// - `left`: told how much of the wait was left when it was broken off;
///   null tells nothing. Not written when the wait was whole.
///
/// RESULT:
/// 0 when the time has passed. -1 and errno EINTR when Ctrl-C broke the
/// wait off, -1 and EINVAL for a time below 0 or nanoseconds outside
/// their range, -1 and ENOMEM when there is no message port to be had
/// for the wait.
///
/// BEHAVIOR:
/// The wait is timer.device's, in microseconds: the time is rounded up
/// to the next one, and the task sleeps - it does not spin. A wait of
/// 0 comes straight back.
///
/// Ctrl-C breaks the wait off in a program that listens for it: one
/// whose start handed the library its way out (`libc_way_out`), which
/// every C program's does, or one with a handler for SIGINT. The signal
/// is then raised as `raise(SIGINT)` raises it. With the default action
/// the program ends, and the call does not come back; with a handler,
/// the handler runs, and after it the call answers -1 with EINTR and
/// what was left. C code that is part of something else - a library
/// that opened libc.library for itself - is not listened for: its
/// waits are whole, and a Ctrl-C stays with the task for whoever asks.
///
/// CONTEXT:
/// - Waits: yes.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// On a machine without timer.device the wait is dos's `Delay`, in
/// fiftieths of a second, rounded up, and Ctrl-C does not break it off.
///
/// The longest wait is 2^32 seconds, 136 years: a longer one is cut to
/// that.
///
/// SEE ALSO:
/// `clock_gettime`, `signal`, `raise`
pub fn nanosleep(base: *LibCBase, wanted: *const libc.timespec, left: ?*libc.timespec) callconv(.c) c_int {
    if (wanted.tv_sec < 0 or wanted.tv_nsec < 0 or wanted.tv_nsec > 999_999_999) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const seconds: u64 = @min(@as(u64, @intCast(wanted.tv_sec)), std.math.maxInt(u32));
    const micros = seconds * 1_000_000 + (@as(u64, @intCast(wanted.tv_nsec)) + 999) / 1000;
    if (micros == 0) return 0;
    const sys = base.sys_base;
    const opened = _time.timerOf(base) orelse {
        base.dos.Delay(@intCast(@min((micros + 19_999) / 20_000, std.math.maxInt(u32))));
        return 0;
    };
    const port = sys.CreateMsgPort() orelse {
        _errno.set(base, libc.ENOMEM);
        return -1;
    };
    var request: timer.TimeRequest = @as(*timer.TimeRequest, @ptrCast(@alignCast(opened))).*;
    request.node.message.reply_port = port;
    request.node.command = timer.TR_ADDREQUEST;
    request.time = timer.TimeVal.fromMicros(@min(micros, @as(u64, std.math.maxInt(u32)) * 1_000_000));
    const breaks: u32 = if (_signal.listening(base)) exec.SIGBREAKF_CTRL_C else 0;
    const begun = _time.uptime(base);
    sys.SendIO(&request.node);
    const got = sys.Wait(port.sigMask() | breaks);
    const broken = got & breaks != 0 and sys.CheckIO(&request.node) == null;
    if (broken) _ = sys.AbortIO(&request.node);
    _ = sys.WaitIO(&request.node);
    sys.DeleteMsgPort(port);
    if (!broken) {
        // A Ctrl-C that came with the wait's end is not lost: it is the
        // task's again, for the next call that looks.
        if (got & breaks != 0) _ = sys.SetSignal(breaks, breaks);
        return 0;
    }
    if (left) |told| {
        const rest = micros -| (_time.uptime(base) -% begun);
        told.* = .{ .tv_sec = @intCast(rest / 1_000_000), .tv_nsec = @intCast(rest % 1_000_000 * 1000) };
    }
    // Nothing of the wait is held any more: the handler, or the
    // program's end, may come.
    _ = _signal.deliver(base, libc.SIGINT);
    _errno.set(base, libc.EINTR);
    return -1;
}
