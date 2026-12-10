// SPDX-License-Identifier: MIT
//! numeral.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vec = exec.vec;
const NumeralBase = @import("numeral_base.zig").NumeralBase;
const numeral_init = @import("numeral_init.zig");

const FormatDouble = @import("format/formatdouble.zig").FormatDouble;
const ParseDouble = @import("parse/parsedouble.zig").ParseDouble;
const FormatInteger = @import("format/formatinteger.zig").FormatInteger;

/// numeral.library's interface, as the SDK generates it from
/// sdk/fd/numeral_lib.fd.
const interface = sdk.interface.numeral;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("numeral.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "numeral.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("format/formatdouble.zig"),
    @embedFile("parse/parsedouble.zig"),
    @embedFile("format/formatinteger.zig"),
};

fn lvoFormatDouble(base: *NumeralBase, value: f64, radix: u32, digits: u32, flags: u32, into: ?[*]u8, size: usize) callconv(.c) usize {
    return FormatDouble(base, value, radix, digits, flags, into, size);
}
fn lvoParseDouble(base: *NumeralBase, text: [*]const u8, length: usize, radix: u32, flags: u32, used: ?*usize) callconv(.c) f64 {
    return ParseDouble(base, text, length, radix, flags, used);
}
fn lvoFormatInteger(base: *NumeralBase, value: u64, radix: u32, flags: u32, into: ?[*]u8, size: usize) callconv(.c) usize {
    return FormatInteger(base, value, radix, flags, into, size);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(numeral_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoFormatDouble),
    vec(lvoParseDouble),
    vec(lvoFormatInteger),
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
    try exec.libraries.checkForwarding(@embedFile("numeral_lvo.zig"), LVO, &.{});
}
