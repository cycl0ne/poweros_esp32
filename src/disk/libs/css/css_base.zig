// SPDX-License-Identifier: MIT
//! css.library's base: exec's Library header, what it was loaded as and
//! the library it sorts with. Everything a call works on - a sheet, a
//! cascade, a selector - is the caller's, so one base is shared by every
//! opener and holds nothing else.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const style = @import("css");

pub const CSSBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
    /// utility.library, whose SortArray sorts for the module: opened by
    /// the first opener, closed after the last.
    utility_base: ?*UtilityBase = null,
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
};

/// The stack a cascade's calls run on, and the one a call that reads
/// gets for itself: twice the most the deepest the library's limits let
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
        css.CSSA_Palette => s.palette = @ptrFromInt(item.data),
        css.CSSA_FontHook => s.font_hook = @ptrFromInt(item.data),
        css.CSSA_Quirks => s.quirks = item.data != 0,
        css.CSSA_Language => s.language = textOf(item.data) orelse "",
        else => {},
    };
    return s;
}

const std = @import("std");
