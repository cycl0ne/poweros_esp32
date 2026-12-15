// SPDX-License-Identifier: MIT
//! SQLite's mutexes: exec's semaphores (`SQLITE_CONFIG_MUTEX`; SQLite is
//! built with SQLITE_MUTEX_APPDEF, so it has none of its own).
//!
//! A `SignalSemaphore` may be obtained again by the task that holds it,
//! which is what SQLite's recursive mutex is; its fast one, which SQLite
//! never enters twice, is the same. The static mutexes - one for each of
//! SQLITE_MUTEX_STATIC_MAIN to SQLITE_MUTEX_STATIC_VFS3 - are the
//! library's own, made ready when SQLite starts; the others are blocks of
//! exec's, made and freed as SQLite asks.

const sdk = @import("sdk");
const exec = sdk.exec;
const c = @import("_c.zig");
const _base = @import("sqlite_base.zig");

const Lock = extern struct {
    semaphore: exec.SignalSemaphore = .{},
};

const static_count = c.SQLITE_MUTEX_STATIC_VFS3 - c.SQLITE_MUTEX_STATIC_MAIN + 1;
var statics: [static_count]Lock = @splat(.{});

fn lockOf(mutex: ?*c.Mutex) ?*Lock {
    return @ptrCast(@alignCast(mutex));
}

fn init() callconv(.c) c_int {
    for (&statics) |*one| _base.the.sys_base.InitSemaphore(&one.semaphore);
    return c.SQLITE_OK;
}

fn end() callconv(.c) c_int {
    return c.SQLITE_OK;
}

fn alloc(kind: c_int) callconv(.c) ?*c.Mutex {
    const sys = _base.the.sys_base;
    if (kind >= c.SQLITE_MUTEX_STATIC_MAIN) {
        if (kind > c.SQLITE_MUTEX_STATIC_VFS3) return null;
        return @ptrCast(&statics[@intCast(kind - c.SQLITE_MUTEX_STATIC_MAIN)]);
    }
    const lock: *Lock = @ptrCast(@alignCast(sys.AllocVec(@sizeOf(Lock), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null));
    lock.* = .{};
    sys.InitSemaphore(&lock.semaphore);
    return @ptrCast(lock);
}

fn free(mutex: ?*c.Mutex) callconv(.c) void {
    const lock = lockOf(mutex) orelse return;
    const first = @intFromPtr(&statics[0]);
    if (@intFromPtr(lock) >= first and @intFromPtr(lock) < first + @sizeOf(@TypeOf(statics))) return;
    _base.the.sys_base.FreeVec(lock);
}

fn enter(mutex: ?*c.Mutex) callconv(.c) void {
    const lock = lockOf(mutex) orelse return;
    _base.the.sys_base.ObtainSemaphore(&lock.semaphore);
}

fn tryEnter(mutex: ?*c.Mutex) callconv(.c) c_int {
    const lock = lockOf(mutex) orelse return c.SQLITE_OK;
    return if (_base.the.sys_base.AttemptSemaphore(&lock.semaphore)) c.SQLITE_OK else c.SQLITE_BUSY;
}

fn leave(mutex: ?*c.Mutex) callconv(.c) void {
    const lock = lockOf(mutex) orelse return;
    _base.the.sys_base.ReleaseSemaphore(&lock.semaphore);
}

fn held(mutex: ?*c.Mutex) callconv(.c) c_int {
    const lock = lockOf(mutex) orelse return 1;
    return @intFromBool(lock.semaphore.owner == _base.the.sys_base.FindTask(null));
}

fn notHeld(mutex: ?*c.Mutex) callconv(.c) c_int {
    const lock = lockOf(mutex) orelse return 1;
    return @intFromBool(lock.semaphore.owner != _base.the.sys_base.FindTask(null));
}

pub const methods: c.MutexMethods = .{
    .init = &init,
    .end = &end,
    .alloc = &alloc,
    .free = &free,
    .enter = &enter,
    .try_enter = &tryEnter,
    .leave = &leave,
    .held = &held,
    .not_held = &notHeld,
};
