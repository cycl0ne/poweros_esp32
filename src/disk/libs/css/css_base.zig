// SPDX-License-Identifier: MIT
//! css.library's base: exec's Library header, what it was loaded as, the
//! library it sorts with and the stack the calls that read run on.
//! Everything a call works on - a sheet, a cascade, a selector - is the
//! caller's, so one base is shared by every opener.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const style = @import("css");
const heap_mod = @import("heap");

pub const CSSBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
    /// utility.library, whose SortArray sorts for the module: opened by
    /// the first opener, closed after the last.
    utility_base: ?*UtilityBase = null,
    /// The stack the calls that read run on (`onReadStack`): made by the
    /// first of them after the library was opened, given back by the
    /// last closer.
    read_stack: ?*anyopaque = null,
    /// 1 while a call reads on it: the one call it can hold at a time.
    reading: u32 = 0,
};

/// The base from exec's Library header.
pub fn cssBase(lib: *exec.Library) *CSSBase {
    return @fieldParentPtr("lib", lib);
}

/// Where a sheet's and a cascade's memory comes from: exec's, any kind;
/// and its sort, utility.library's.
pub fn memoryOf(cb: *const CSSBase) style.memory.Memory {
    return .{
        .context = cb.sys_base,
        .allocFn = alloc,
        .freeFn = free,
        .sorter = .{ .context = cb.utility_base, .sortFn = sortArray },
    };
}

fn sortArray(context: ?*anyopaque, array: [*]u8, count: usize, size: usize, hook: *utility.Hook) void {
    const ub: *UtilityBase = @ptrCast(@alignCast(context.?));
    ub.SortArray(array, count, size, hook);
}

fn alloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
    const sys: *ExecBase = @ptrCast(@alignCast(context.?));
    return @ptrCast(@alignCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse return null));
}

fn free(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
    _ = bytes;
    const sys: *ExecBase = @ptrCast(@alignCast(context.?));
    sys.FreeVec(block);
}

/// The module's sheet behind the handle a program holds.
pub fn sheetOf(sheet: anytype) switch (@TypeOf(sheet)) {
    *sdk.css.Sheet => *style.sheet.Sheet,
    *const sdk.css.Sheet => *const style.sheet.Sheet,
    else => @compileError("sheetOf: a css.Sheet pointer"),
} {
    return @ptrCast(@alignCast(sheet));
}

pub fn declarationsOf(declarations: *sdk.css.Declarations) *style.sheet.Declarations {
    return @ptrCast(@alignCast(declarations));
}

/// A cascade as the library hands it out: the style module's, and the
/// stack its calls run on, made with it and given back with it.
pub const Held = struct {
    cascade: *style.cascade.Cascade,
    stack: *anyopaque,
    /// The cascade's memory: all it holds - its order of the sheets, its
    /// walk, every style it made -, given back with it (1.13).
    heap: heap_mod.Heap,
    /// What the helpers that style ahead run with (1.30, `helpersOf`):
    /// exec, the lock the kept tables are added to under, each helper's
    /// heap - made the first time it styles, kept for the next call and
    /// given back with the cascade -, the jobs posted, each with the
    /// stack it runs on for the call, and the port they come back to.
    sys: *ExecBase,
    lock: exec.Lock = .{},
    helpers: [style.cascade.most_workers - 1]?*Helper = @splat(null),
    jobs: [style.cascade.most_workers - 1]HelperJob = undefined,
    posted: u32 = 0,
    port: ?*exec.MsgPort = null,
};

/// A helper's own: the heap its walk styles in. Its stack is taken for
/// each call and given back after it (`startHelpers`).
pub const Helper = struct {
    heap: heap_mod.Heap,
};

/// A helper posted to exec's workers (`PostWork`).
pub const HelperJob = struct {
    job: exec.WorkJob,
    held: *Held,
    stack: *anyopaque,
    run: *const fn (arg: *anyopaque) void,
    arg: *anyopaque,
};

/// A new cascade's `Held` past its cascade, stack and heap (1.30): the
/// lock made ready.
pub fn initHelpers(cb: *const CSSBase, held: *Held) void {
    held.sys = cb.sys_base;
    held.lock = .{};
    held.helpers = @splat(null);
    held.posted = 0;
    held.port = null;
    cb.sys_base.InitLock(&held.lock, "css.library cascade", exec.LOCKORDER_DRIVER, 0);
}

/// The helpers given back, once the cascade is.
pub fn freeHelpers(held: *Held) void {
    for (&held.helpers) |*slot| if (slot.*) |helper| {
        helper.heap.deinit();
        held.sys.FreeVec(helper);
        slot.* = null;
    };
}

/// What a cascade styles ahead with (1.30): exec's workers by
/// `PostWork`, one helper a core, each on a stack of its own
/// (`cascade_stack`) and in a heap of its own.
pub fn helpersOf(cb: *const CSSBase, held: *Held) style.cascade.Helpers {
    return .{
        .context = held,
        .cores = cb.sys_base.CoreCount(),
        .startFn = startHelpers,
        .waitFn = waitHelpers,
        .memoryFn = helperMemory,
        .lock = .{ .context = held, .acquireFn = acquireLock, .releaseFn = releaseLock },
    };
}

fn acquireLock(context: ?*anyopaque) void {
    const held: *Held = @ptrCast(@alignCast(context.?));
    held.sys.AcquireLock(&held.lock);
}

fn releaseLock(context: ?*anyopaque) void {
    const held: *Held = @ptrCast(@alignCast(context.?));
    held.sys.ReleaseLock(&held.lock);
}

/// Helper `index`'s heap (from 1), made the first time.
fn helperMemory(context: ?*anyopaque, index: u32) ?style.memory.Memory {
    const held: *Held = @ptrCast(@alignCast(context.?));
    const sys = held.sys;
    const slot = &held.helpers[index - 1];
    if (slot.* == null) {
        const helper: *Helper = @ptrCast(@alignCast(sys.AllocVec(@sizeOf(Helper), exec.MEMF_ANY) orelse return null));
        helper.* = .{ .heap = .{ .sys = sys } };
        slot.* = helper;
    }
    return .{
        .context = &slot.*.?.heap,
        .allocFn = helperAlloc,
        .freeFn = helperFree,
        .sorter = held.cascade.memory.sorter,
    };
}

/// The most a block of a helper's heap holds: a larger one is exec's
/// own, given back to exec when the helper gives it back. A heap keeps
/// every block it cut until the cascade goes, and the lists a helper's
/// walk grows - a rule each, a custom property each - and gives back as
/// each call ends would leave every size they grew through in it.
const helper_block_most = 4 * 1024;

fn helperAlloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
    const heap: *heap_mod.Heap = @ptrCast(@alignCast(context.?));
    if (bytes > helper_block_most) return @ptrCast(@alignCast(heap.sys.AllocVec(bytes, exec.MEMF_ANY) orelse return null));
    return heap_mod.Heap.alloc(context, bytes);
}

fn helperFree(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
    const heap: *heap_mod.Heap = @ptrCast(@alignCast(context.?));
    if (bytes > helper_block_most) return heap.sys.FreeVec(block);
    heap_mod.Heap.free(context, block, bytes);
}

fn startHelpers(context: ?*anyopaque, count: u32, run: *const fn (arg: *anyopaque) void, arg: *anyopaque) u32 {
    const held: *Held = @ptrCast(@alignCast(context.?));
    const sys = held.sys;
    held.posted = 0;
    // A port of the caller's: the task that calls may be another next
    // time.
    held.port = sys.CreateMsgPort() orelse return 0;
    for (0..count) |i| {
        // Helper i: each walk's helper made with its heap; its stack
        // taken for this call, given back once it is over.
        if (held.helpers[i] == null) break;
        const stack = sys.AllocVec(cascade_stack, exec.MEMF_ANY) orelse break;
        const job = &held.jobs[i];
        job.* = .{
            .job = .{ .message = .{ .reply_port = held.port }, .work = &helperJob },
            .held = held,
            .stack = stack,
            .run = run,
            .arg = arg,
        };
        sys.PostWork(&job.job);
        held.posted += 1;
    }
    if (held.posted == 0) {
        sys.DeleteMsgPort(held.port);
        held.port = null;
    }
    return held.posted;
}

fn helperJob(job: *exec.WorkJob) callconv(.c) void {
    const helper: *HelperJob = @fieldParentPtr("job", job);
    if (helper.held.sys.StackRun(&helperOnStack, helper, helper.stack, cascade_stack) < 0) helper.run(helper.arg);
}

fn helperOnStack(arg: ?*anyopaque) callconv(.c) i32 {
    const helper: *HelperJob = @ptrCast(@alignCast(arg.?));
    helper.run(helper.arg);
    return 0;
}

fn waitHelpers(context: ?*anyopaque) void {
    const held: *Held = @ptrCast(@alignCast(context.?));
    const sys = held.sys;
    const port = held.port orelse return;
    var back: u32 = 0;
    while (back < held.posted) {
        _ = sys.WaitPort(port);
        while (sys.GetMsg(port)) |_| back += 1;
    }
    for (held.jobs[0..held.posted]) |*job| sys.FreeVec(job.stack);
    sys.DeleteMsgPort(port);
    held.port = null;
    held.posted = 0;
}

/// A sheet's memory: a heap of its own, given back when the sheet is
/// disposed of (`Memory.releaseFn`); null without memory for it (1.13).
pub fn sheetMemoryOf(cb: *const CSSBase) ?style.memory.Memory {
    const heap: *heap_mod.Heap = @ptrCast(@alignCast(cb.sys_base.AllocVec(@sizeOf(heap_mod.Heap), exec.MEMF_ANY) orelse return null));
    heap.* = .{ .sys = cb.sys_base };
    var memory = heapMemoryOf(cb, heap);
    memory.releaseFn = releaseHeap;
    return memory;
}

/// A sheet's heap given back, and with it all the sheet held.
pub fn releaseHeap(context: ?*anyopaque) void {
    const heap: *heap_mod.Heap = @ptrCast(@alignCast(context.?));
    const sys = heap.sys;
    heap.deinit();
    sys.FreeVec(heap);
}

/// The memory of a cascade: its heap; the sort utility.library's.
pub fn heapMemoryOf(cb: *const CSSBase, heap: *heap_mod.Heap) style.memory.Memory {
    return .{
        .context = heap,
        .allocFn = heap_mod.Heap.alloc,
        .freeFn = heap_mod.Heap.free,
        .sorter = .{ .context = cb.utility_base, .sortFn = sortArray },
    };
}

/// The stack a cascade's calls run on, and the one the calls that read
/// run on: twice the most the deepest the library's limits let
/// them go took on RV64 - SYS:Tests/css/Deep.css, every nesting at its
/// deepest, read and styled in QEMU (2026-12-01): 117600 bytes to read
/// it, 128576 to style it. Reading goes as deep as 32 rules in each
/// other, an `@supports` 32 parentheses deep in the innermost, 24
/// colours in each other in that and 32 calculations in the innermost
/// colour; styling as deep as 32 substitutions down to a registered
/// colour as deep, or 33 lists of selectors in each other. The font hook
/// is called on the cascade's stack, with what that leaves.
pub const cascade_stack: u32 = 256 * 1024;
pub const read_stack: u32 = 256 * 1024;

/// A calculation no deeper than this many nodes is worked out where
/// `CalcValue` is called; a deeper one on a stack of its own.
pub const calc_direct_depth = 4;

pub fn heldOf(cascade: anytype) *Held {
    // A cascade asked only a question still builds its index the first
    // time: the handle is the library's to change.
    return @ptrCast(@alignCast(@constCast(cascade)));
}

pub fn cascadeOf(cascade: anytype) *style.cascade.Cascade {
    return heldOf(cascade).cascade;
}

fn Answer(comptime function: anytype) type {
    return @typeInfo(@TypeOf(function)).@"fn".return_type.?;
}

/// A call as exec runs code on another stack: its arguments, and its
/// answer once it has run.
fn Call(comptime function: anytype) type {
    return struct {
        args: std.meta.ArgsTuple(@TypeOf(function)),
        answer: Answer(function) = undefined,

        fn run(arg: ?*anyopaque) callconv(.c) i32 {
            const call: *@This() = @ptrCast(@alignCast(arg.?));
            call.answer = @call(.auto, function, call.args);
            return 0;
        }
    };
}

/// `function(args)` on the cascade's stack (exec's `StackRun`), however
/// little the caller's has left; where it is, when it is on it already.
pub fn onCascadeStack(cb: *const CSSBase, cascade: anytype, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function))) Answer(function) {
    var call = Call(function){ .args = args };
    // -1 only for a block too small to be a stack, which this one is not.
    if (cb.sys_base.StackRun(&Call(function).run, &call, heldOf(cascade).stack, cascade_stack) < 0) {
        return @call(.auto, function, args);
    }
    return call.answer;
}

/// `function(args)` on the library's stack for reading (exec's
/// `StackRun`): made by the first call that reads, so that a call costs
/// no allocation, and held by one call at a time - one made meanwhile,
/// by another task, runs on a stack of its own (`onNewStack`). `failed`
/// when there is not the memory for the stack.
pub fn onReadStack(cb: *CSSBase, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function)), failed: Answer(function)) Answer(function) {
    if (@cmpxchgStrong(u32, &cb.reading, 0, 1, .acquire, .monotonic) != null) return onNewStack(cb, function, args, failed);
    defer @atomicStore(u32, &cb.reading, 0, .release);
    // The library's, not the task's that happens to make it: it outlives
    // the task, until the last closer.
    const stack = cb.read_stack orelse
        (cb.sys_base.AllocVec(read_stack, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return failed);
    cb.read_stack = stack;
    var call = Call(function){ .args = args };
    // -1 only for a block too small to be a stack, which this one is not.
    if (cb.sys_base.StackRun(&Call(function).run, &call, stack, read_stack) < 0) {
        return @call(.auto, function, args);
    }
    return call.answer;
}

/// `function(args)` on a stack of its own (exec's `NewStackRun`), or
/// `failed` when there is not the memory for one.
pub fn onNewStack(cb: *const CSSBase, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function)), failed: Answer(function)) Answer(function) {
    var call = Call(function){ .args = args };
    if (cb.sys_base.NewStackRun(&Call(function).run, &call, read_stack) < 0) return failed;
    return call.answer;
}

/// The module's selector list read on its own behind the handle.
pub fn selectorOf(selector: anytype) switch (@TypeOf(selector)) {
    *sdk.css.Selector => *style.cascade.Standalone,
    *const sdk.css.Selector => *const style.cascade.Standalone,
    else => @compileError("selectorOf: a css.Selector pointer"),
} {
    return @ptrCast(@alignCast(selector));
}

/// A tag list walked as utility.library's NextTagItem walks one: past
/// TAG_IGNORE and what TAG_SKIP passes over, on through TAG_MORE, to
/// TAG_DONE.
pub const Tags = struct {
    at: ?[*]const utility.TagItem,

    pub fn next(walk: *Tags) ?utility.TagItem {
        while (walk.at) |list| {
            const item = list[0];
            switch (item.tag) {
                utility.TAG_DONE => {
                    walk.at = null;
                    return null;
                },
                utility.TAG_IGNORE => walk.at = list + 1,
                utility.TAG_MORE => walk.at = @ptrFromInt(item.data),
                utility.TAG_SKIP => walk.at = list + item.data + 1,
                else => {
                    walk.at = list + 1;
                    return item;
                },
            }
        }
        return null;
    }
};

/// A tag's data as a C string; null for none.
pub fn textOf(data: usize) ?[]const u8 {
    if (data == 0) return null;
    const text: [*:0]const u8 = @ptrFromInt(data);
    return std.mem.span(text);
}

/// The cascade's settings from the tags of `CreateCascadeTagList` or
/// `ResetCascade`, over `settings`.
pub fn settingsOf(tags: ?[*]const utility.TagItem, settings: style.cascade.Settings) style.cascade.Settings {
    const css = sdk.css;
    var s = settings;
    var walk = Tags{ .at = tags };
    while (walk.next()) |item| switch (item.tag) {
        css.CSSA_Width => s.width = @floatFromInt(item.data),
        css.CSSA_Height => s.height = @floatFromInt(item.data),
        css.CSSA_Scheme => s.dark = item.data == @intFromEnum(css.Scheme.dark),
        css.CSSA_Dpi => s.dpi = if (item.data == 0) 96 else @floatFromInt(item.data),
        css.CSSA_FontSize => s.font_size = if (item.data == 0) 16 else @floatFromInt(item.data),
        css.CSSA_MonospaceSize => s.monospace_size = if (item.data == 0) 13 else @floatFromInt(item.data),
        css.CSSA_ReducedMotion => s.reduced_motion = item.data != 0,
        css.CSSA_Palette => s.palette = @ptrFromInt(item.data),
        css.CSSA_Workers => s.workers = @intCast(@max(1, @min(item.data, style.cascade.most_workers))),
        css.CSSA_FontHook => s.font_hook = @ptrFromInt(item.data),
        css.CSSA_Quirks => s.quirks = item.data != 0,
        css.CSSA_Language => s.language = textOf(item.data) orelse "",
        else => {},
    };
    return s;
}

const std = @import("std");
