// SPDX-License-Identifier: MIT
//! A page's `<meta http-equiv="refresh">` (since 1.21, with html.library
//! 1.75's `HPA_Refresh` and html.datatype 2.25): the page tells the hook
//! once it is first laid out - on the object's layout process - where to
//! go and after how many seconds; the hook keeps that and wakes the task,
//! which starts a timer, and when it is due loads the page again or goes
//! where it said, in place of the page, as Chrome does - the page left
//! not remembered for Backspace, as a refresh replaces it in a browser's
//! history. Anything the user goes to meanwhile - a link, an address,
//! Backspace, a file - cancels it (`cancel`).
const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const html = sdk.html;
const timer = sdk.devices.timer;
const links = sdk.http.address;
const ExecBase = sdk.interface.exec.ExecBase;
const TagItem = utility.TagItem;

/// What a refresh asks the task, once it is due.
pub const Due = struct {
    /// Where to go; empty for the page itself.
    address: []const u8,
};

pub const Refresh = struct {
    sys: *ExecBase,
    task: *exec.Task,
    hook: html.RefreshHook = .{ .refresh = refreshed },
    lock: exec.SignalSemaphore = .{},
    /// The signal the hook wakes the task with; -1 for none.
    signal: i8 = -1,
    // Under `lock`, from the hook to the task.
    /// The page asked for one not yet taken.
    asked: bool = false,
    asked_seconds: u32 = 0,
    asked_address: [links.location_most + 1]u8 = @splat(0),
    asked_length: usize = 0,
    // The task's.
    /// The timer, its port, whether it is open and running.
    port: ?*exec.MsgPort = null,
    clock: timer.TimeRequest = .{},
    timed: bool = false,
    running: bool = false,
    /// Where the refresh being timed goes.
    address: [links.location_most + 1]u8 = @splat(0),
    length: usize = 0,

    /// Ready, on MultiView's own task: without a signal or a timer no
    /// object is given the hook (`tag`), and refreshes are not followed.
    pub fn begin(r: *Refresh, sys: *ExecBase) void {
        r.* = .{ .sys = sys, .task = sys.FindTask(null).? };
        r.hook.data = r;
        sys.InitSemaphore(&r.lock);
        r.signal = sys.AllocSignal(-1);
        r.port = sys.CreateMsgPort();
        if (r.port) |port| {
            r.clock.node.message.reply_port = port;
            r.clock.node.message.length = @sizeOf(timer.TimeRequest);
            r.timed = sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &r.clock.node, 0) == 0;
        }
    }

    /// Everything given back, once no page is left to call the hook.
    pub fn end(r: *Refresh) void {
        const sys = r.sys;
        r.stop();
        if (r.timed) sys.CloseDevice(&r.clock.node);
        r.timed = false;
        if (r.port) |port| sys.DeleteMsgPort(port);
        r.port = null;
        if (r.signal >= 0) sys.FreeSignal(r.signal);
        r.signal = -1;
    }

    /// The tag an object is made with: the hook, where refreshes can be
    /// followed.
    pub fn tag(r: *Refresh) TagItem {
        const works = r.signal >= 0 and r.timed;
        return .{ .tag = if (works) html.HPA_Refresh else utility.TAG_IGNORE, .data = @intFromPtr(&r.hook) };
    }

    fn woken(r: *const Refresh) u32 {
        return if (r.signal >= 0) @as(u32, 1) << @intCast(r.signal) else 0;
    }

    /// The signals the task waits for for refreshes: the hook's, the
    /// timer's.
    pub fn signals(r: *const Refresh) u32 {
        var mask = r.woken();
        if (r.port) |port| mask |= port.sigMask();
        return mask;
    }

    /// The hook, on the object's layout process: what the page asked
    /// kept, the task woken.
    fn refreshed(hook: *const html.RefreshHook, address: ?[*:0]const u8, seconds: u32) callconv(.c) void {
        const r: *Refresh = @ptrCast(@alignCast(hook.data.?));
        const sys = r.sys;
        sys.ObtainSemaphore(&r.lock);
        var length: usize = 0;
        if (address) |a| {
            while (a[length] != 0) length += 1;
            if (length > links.location_most) {
                sys.ReleaseSemaphore(&r.lock);
                return;
            }
            @memcpy(r.asked_address[0..length], a[0..length]);
        }
        r.asked_length = length;
        r.asked_seconds = seconds;
        r.asked = true;
        sys.ReleaseSemaphore(&r.lock);
        sys.Signal(r.task, r.woken());
    }

    /// The timer stopped, if it runs.
    fn stop(r: *Refresh) void {
        if (!r.running) return;
        const sys = r.sys;
        if (sys.CheckIO(&r.clock.node) == null) _ = sys.AbortIO(&r.clock.node);
        _ = sys.WaitIO(&r.clock.node);
        r.running = false;
    }

    /// A refresh asked, or timed, forgotten: the user went somewhere.
    pub fn cancel(r: *Refresh) void {
        const sys = r.sys;
        r.stop();
        sys.ObtainSemaphore(&r.lock);
        r.asked = false;
        sys.ReleaseSemaphore(&r.lock);
    }

    /// What the signals `got` say: a refresh the page asked timed - one
    /// already timed given up for it -, and the one that is due now,
    /// returned; null for none.
    pub fn handle(r: *Refresh, got: u32) ?Due {
        const sys = r.sys;
        if (got & r.woken() != 0) {
            sys.ObtainSemaphore(&r.lock);
            const asked = r.asked;
            r.asked = false;
            const seconds = r.asked_seconds;
            if (asked) {
                @memcpy(r.address[0..r.asked_length], r.asked_address[0..r.asked_length]);
                r.length = r.asked_length;
            }
            sys.ReleaseSemaphore(&r.lock);
            if (asked and r.timed) {
                r.stop();
                const port = r.port.?;
                _ = sys.SetSignal(0, port.sigMask());
                r.clock.node.command = timer.TR_ADDREQUEST;
                // At least a tick: a refresh of 0 seconds after the page
                // is shown, as Chrome's.
                r.clock.time = if (seconds == 0) .{ .secs = 0, .micro = 1 } else .{ .secs = seconds, .micro = 0 };
                sys.SendIO(&r.clock.node);
                r.running = true;
            }
        }
        if (r.running) if (r.port) |port| if (got & port.sigMask() != 0) {
            if (sys.CheckIO(&r.clock.node) == null) return null;
            _ = sys.WaitIO(&r.clock.node);
            r.running = false;
            return .{ .address = r.address[0..r.length] };
        };
        return null;
    }
};
