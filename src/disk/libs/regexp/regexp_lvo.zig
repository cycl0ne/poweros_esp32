// SPDX-License-Identifier: MIT
//! regexp.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const vec = exec.vec;
const RegExpBase = @import("regexp_base.zig").RegExpBase;
const regexp_init = @import("regexp_init.zig");

const CompileRegExp = @import("compile/compileregexp.zig").CompileRegExp;
const FreeRegExp = @import("compile/freeregexp.zig").FreeRegExp;
const CountRegExpGroups = @import("groups/countregexpgroups.zig").CountRegExpGroups;
const GetRegExpGroupName = @import("groups/getregexpgroupname.zig").GetRegExpGroupName;
const Fault = @import("fault/fault.zig").Fault;
const MatchRegExp = @import("match/matchregexp.zig").MatchRegExp;
const FindRegExpGroup = @import("groups/findregexpgroup.zig").FindRegExpGroup;
const SubstituteRegExp = @import("replace/substituteregexp.zig").SubstituteRegExp;
const ReplaceRegExp = @import("replace/replaceregexp.zig").ReplaceRegExp;
const EscapeRegExp = @import("replace/escaperegexp.zig").EscapeRegExp;

/// regexp.library's interface, as the SDK generates it from
/// sdk/fd/regexp_lib.fd.
const interface = sdk.interface.regexp;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("regexp.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "regexp.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("compile/compileregexp.zig"),
    @embedFile("compile/freeregexp.zig"),
    @embedFile("groups/countregexpgroups.zig"),
    @embedFile("groups/getregexpgroupname.zig"),
    @embedFile("fault/fault.zig"),
    @embedFile("match/matchregexp.zig"),
    @embedFile("groups/findregexpgroup.zig"),
    @embedFile("replace/substituteregexp.zig"),
    @embedFile("replace/replaceregexp.zig"),
    @embedFile("replace/escaperegexp.zig"),
};

fn lvoCompileRegExp(base: *RegExpBase, pattern: [*]const u8, length: usize, flags: u32, report: ?*regexp.Error) callconv(.c) ?*regexp.RegExp {
    return CompileRegExp(base, pattern, length, flags, report);
}
fn lvoFreeRegExp(base: *RegExpBase, re: ?*regexp.RegExp) callconv(.c) void {
    return FreeRegExp(base, re);
}
fn lvoCountRegExpGroups(base: *RegExpBase, re: *const regexp.RegExp) callconv(.c) u32 {
    return CountRegExpGroups(base, re);
}
fn lvoGetRegExpGroupName(base: *RegExpBase, re: *const regexp.RegExp, index: u32) callconv(.c) ?[*:0]const u8 {
    return GetRegExpGroupName(base, re, index);
}
fn lvoFault(base: *RegExpBase, code: i32, header: ?[*:0]const u8, buffer: [*]u8, length: u32) callconv(.c) i32 {
    return Fault(base, code, header, buffer, length);
}
fn lvoMatchRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, start: usize, captures: ?[*]regexp.Capture, flags: u32) callconv(.c) i32 {
    return MatchRegExp(base, re, text, length, start, captures, flags);
}
fn lvoFindRegExpGroup(base: *RegExpBase, re: *const regexp.RegExp, name: [*:0]const u8, captures: ?[*]const regexp.Capture) callconv(.c) i32 {
    return FindRegExpGroup(base, re, name, captures);
}
fn lvoSubstituteRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, captures: [*]const regexp.Capture, replacement: [*:0]const u8, into: ?[*]u8, size: usize) callconv(.c) usize {
    return SubstituteRegExp(base, re, text, length, captures, replacement, into, size);
}
fn lvoReplaceRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, replacement: [*:0]const u8, flags: u32, result_length: ?*usize) callconv(.c) ?[*:0]u8 {
    return ReplaceRegExp(base, re, text, length, replacement, flags, result_length);
}
fn lvoEscapeRegExp(base: *RegExpBase, text: [*]const u8, length: usize, into: ?[*]u8, size: usize) callconv(.c) usize {
    return EscapeRegExp(base, text, length, into, size);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(regexp_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoCompileRegExp),
    vec(lvoFreeRegExp),
    vec(lvoCountRegExpGroups),
    vec(lvoGetRegExpGroupName),
    vec(lvoFault),
    vec(lvoMatchRegExp),
    vec(lvoFindRegExpGroup),
    vec(lvoSubstituteRegExp),
    vec(lvoReplaceRegExp),
    vec(lvoEscapeRegExp),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
    inline for (@typeInfo(LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(@This(), "lvo" ++ d.name)), vectors[index]);
    }
}

test "every wrapper hands its parameters on, in order, to the call it is named after" {
    try exec.libraries.checkForwarding(@embedFile("regexp_lvo.zig"), LVO, &.{});
}
