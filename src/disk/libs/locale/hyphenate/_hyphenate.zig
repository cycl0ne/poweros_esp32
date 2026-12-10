// SPDX-License-Identifier: MIT
//! The sets of hyphenation patterns the library has read, kept in its
//! base: each read the first time a language asks for it, from
//! `LOCALE:Hyphenation/<set>.patterns`, by the process that asks, and
//! given back when memory runs short and no Hyphenate is under way.

const sdk = @import("sdk");
const exec = sdk.exec;
const hyphenation = sdk.locale.hyphenation;
const prefs = sdk.prefs;
const _base = @import("../locale_base.zig");
const _catalog = @import("../catalog/_catalog.zig");
const LocaleBase = _base.LocaleBase;

/// The set at `index` of `hyphenation.sets` held for a Hyphenate, read
/// first where it has not been; null where it is not there, or cannot
/// be read now - by a task that is no process. `release` lets it go.
pub fn take(lb: *LocaleBase, index: usize) ?*const hyphenation.Patterns {
    const sys = lb.sys_base;
    sys.ObtainSemaphore(&lb.lock);
    if (lb.hyphenation_state[index] == .unread) {
        sys.ReleaseSemaphore(&lb.lock);
        read(lb, index);
        sys.ObtainSemaphore(&lb.lock);
    }
    defer sys.ReleaseSemaphore(&lb.lock);
    if (lb.hyphenation_state[index] != .read) return null;
    lb.hyphenating += 1;
    return &lb.hyphenation[index];
}

/// A set `take` handed out let go.
pub fn release(lb: *LocaleBase) void {
    const sys = lb.sys_base;
    sys.ObtainSemaphore(&lb.lock);
    lb.hyphenating -= 1;
    sys.ReleaseSemaphore(&lb.lock);
}

/// The set read from its file, without the lock - a handler reading it
/// may write a date through the library -, and kept, unless another
/// task kept it meanwhile; marked missing where there is no such file
/// or it is no set. Only a process reads files: a task leaves it unread.
fn read(lb: *LocaleBase, index: usize) void {
    const sys = lb.sys_base;
    const task = sys.FindTask(null) orelse return;
    if (task.node.type != .process) return;
    // `LOCALE:Hyphenation/de-1996.patterns`.
    var path: [64:0]u8 = undefined;
    var at: usize = 0;
    for ([_][]const u8{ hyphenation.DRAWER, "/", hyphenation.sets[index].name, hyphenation.SUFFIX }) |part| {
        @memcpy(path[at..][0..part.len], part);
        at += part.len;
    }
    path[at] = 0;

    const old = _catalog.quiet(lb);
    const file = prefs.loadWhole(sys, lb.dos_base, &path);
    _catalog.loud(lb, old);
    const patterns = if (file) |bytes| hyphenation.Patterns.open(bytes) else null;

    sys.ObtainSemaphore(&lb.lock);
    defer sys.ReleaseSemaphore(&lb.lock);
    if (lb.hyphenation_state[index] != .unread) {
        if (file) |bytes| sys.FreeVec(bytes.ptr);
        return;
    }
    if (patterns) |p| {
        lb.hyphenation[index] = p;
        lb.hyphenation_state[index] = .read;
    } else {
        if (file) |bytes| sys.FreeVec(bytes.ptr);
        lb.hyphenation_state[index] = .missing;
    }
}

/// Every set read given back, and every one found missing looked for
/// again next time - unless a Hyphenate is under way, when they stay.
pub fn flush(lb: *LocaleBase) void {
    const sys = lb.sys_base;
    sys.ObtainSemaphore(&lb.lock);
    defer sys.ReleaseSemaphore(&lb.lock);
    if (lb.hyphenating != 0) return;
    for (&lb.hyphenation, &lb.hyphenation_state) |*p, *state| {
        if (state.* == .read) sys.FreeVec(@constCast(p.bytes));
        state.* = .unread;
    }
}
