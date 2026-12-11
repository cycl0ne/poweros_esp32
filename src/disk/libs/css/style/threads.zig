// SPDX-License-Identifier: MIT
//! The helpers a cascade styles ahead with (1.30, `Cascade.styleAhead`)
//! on the host's threads, in place of exec's workers: for the module's
//! tests and for the tools that style pages on the host. css.library
//! never takes this file in; it hands its cascades exec's workers
//! (`cascade/styleahead.zig`).
//!
//! ```zig
//! var threads = style.threads.Threads{ .memory = thread_safe_memory, .cores = 4, .keep = true };
//! defer threads.deinit();
//! const c = try style.cascade.Cascade.initWith(memory, thread_safe_memory, .{ .workers = 4 });
//! c.helpers = threads.helpers();
//! ```
//!
//! `memory` - what each helper's walk styles in, and the kept tables'
//! when it is the cascade's `tables` too - must take allocations from
//! several threads at once. The threads are started for each
//! `styleAhead` and joined before it returns; with `keep`, on Linux,
//! started the first time and kept, asleep, for the next - a thread
//! takes about 80 microseconds to start, which a page styled ahead
//! three times a layout on 8 threads pays 2 milliseconds for -, until
//! `deinit`, which must then be called before `threads` is given back.

const std = @import("std");
const builtin = @import("builtin");
const linux = std.os.linux;
const cascade = @import("cascade.zig");
const memory_module = @import("memory.zig");
const intern = @import("intern.zig");

pub const Threads = struct {
    /// What each helper's walk styles in: several threads' at once.
    memory: memory_module.Memory,
    /// How many threads may run at once, the caller's among them.
    cores: u32,
    /// The threads kept from one `styleAhead` to the next (Linux).
    keep: bool = false,
    threads: [cascade.most_workers]std.Thread = undefined,
    started: u32 = 0,
    spin: intern.SpinLock = .{},
    // Kept threads: how many there are, and what they do.
    kept: u32 = 0,
    /// Each call's number, a kept thread waits for the next of; the
    /// threads wanted in it and how many have run.
    round: u32 = 0,
    wanted: u32 = 0,
    finished: u32 = 0,
    /// The call's number in the high half, the helpers taken in it in
    /// the low: a thread takes one with the call it woke for or none.
    taken: u64 = 0,
    run: ?*const fn (arg: *anyopaque) void = null,
    arg: ?*anyopaque = null,
    quitting: bool = false,

    const keeps = builtin.os.tag == .linux;

    /// What a cascade's `helpers` is set to. `threads` must stay where
    /// it is while the cascade is used.
    pub fn helpers(threads: *Threads) cascade.Helpers {
        return .{
            .context = threads,
            .cores = threads.cores,
            .startFn = start,
            .waitFn = wait,
            .memoryFn = memoryOf,
            .lock = threads.spin.lock(),
        };
    }

    /// The kept threads ended and joined.
    pub fn deinit(threads: *Threads) void {
        if (threads.kept == 0) return;
        @atomicStore(bool, &threads.quitting, true, .release);
        _ = @atomicRmw(u32, &threads.round, .Add, 1, .release);
        wake(&threads.round, std.math.maxInt(i32));
        for (threads.threads[0..threads.kept]) |thread| thread.join();
        threads.kept = 0;
    }

    fn start(context: ?*anyopaque, count: u32, run: *const fn (arg: *anyopaque) void, arg: *anyopaque) u32 {
        const threads: *Threads = @ptrCast(@alignCast(context.?));
        if (keeps and threads.keep) return threads.startKept(count, run, arg);
        threads.started = 0;
        for (0..@min(count, threads.threads.len)) |_| {
            threads.threads[threads.started] = std.Thread.spawn(.{}, call, .{ run, arg }) catch break;
            threads.started += 1;
        }
        return threads.started;
    }

    fn call(run: *const fn (arg: *anyopaque) void, arg: *anyopaque) void {
        run(arg);
    }

    fn wait(context: ?*anyopaque) void {
        const threads: *Threads = @ptrCast(@alignCast(context.?));
        if (keeps and threads.keep) return threads.waitKept();
        for (threads.threads[0..threads.started]) |thread| thread.join();
        threads.started = 0;
    }

    fn memoryOf(context: ?*anyopaque, index: u32) ?memory_module.Memory {
        _ = index;
        const threads: *Threads = @ptrCast(@alignCast(context.?));
        return threads.memory;
    }

    // --- kept threads -----------------------------------------------------------------

    fn startKept(threads: *Threads, count: u32, run: *const fn (arg: *anyopaque) void, arg: *anyopaque) u32 {
        const round = threads.round;
        while (threads.kept < @min(count, threads.threads.len)) : (threads.kept += 1) {
            threads.threads[threads.kept] = std.Thread.spawn(.{}, keptThread, .{ threads, round }) catch break;
        }
        const wanted = @min(count, threads.kept);
        if (wanted == 0) return 0;
        threads.run = run;
        threads.arg = arg;
        threads.wanted = wanted;
        @atomicStore(u32, &threads.finished, 0, .monotonic);
        @atomicStore(u64, &threads.taken, @as(u64, round +% 1) << 32, .release);
        @atomicStore(u32, &threads.round, round +% 1, .release);
        wake(&threads.round, std.math.maxInt(i32));
        return wanted;
    }

    fn waitKept(threads: *Threads) void {
        while (true) {
            const done = @atomicLoad(u32, &threads.finished, .acquire);
            if (done >= threads.wanted) break;
            sleep(&threads.finished, done);
        }
        threads.wanted = 0;
    }

    /// A kept thread: asleep until a call it was not started after
    /// begins, a helper of it where one is still wanted.
    fn keptThread(threads: *Threads, first: u32) void {
        var seen = first;
        while (true) {
            const round = @atomicLoad(u32, &threads.round, .acquire);
            if (round == seen) {
                sleep(&threads.round, seen);
                continue;
            }
            seen = round;
            if (@atomicLoad(bool, &threads.quitting, .acquire)) return;
            var taken = @atomicLoad(u64, &threads.taken, .acquire);
            while (@as(u32, @truncate(taken >> 32)) == round and @as(u32, @truncate(taken)) < threads.wanted) {
                const run = threads.run.?;
                const arg = threads.arg.?;
                taken = @cmpxchgWeak(u64, &threads.taken, taken, taken + 1, .acq_rel, .acquire) orelse {
                    run(arg);
                    _ = @atomicRmw(u32, &threads.finished, .Add, 1, .release);
                    wake(&threads.finished, 1);
                    break;
                };
            }
        }
    }

    fn sleep(word: *const u32, value: u32) void {
        _ = linux.futex(word, .{ .cmd = .WAIT, .private = true }, value, .{ .timeout = null }, null, 0);
    }

    fn wake(word: *const u32, count: i32) void {
        if (!keeps) return;
        _ = linux.futex(word, .{ .cmd = .WAKE, .private = true }, @bitCast(count), .{ .timeout = null }, null, 0);
    }
};
