// SPDX-License-Identifier: MPL-2.0
//! acpi.resource's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vec = exec.vec;
const acpi = sdk.resources.acpi;
const AcpiBase = @import("acpi_base.zig").AcpiBase;
const FindAcpiNode = @import("namespace/findacpinode.zig").FindAcpiNode;
const NextAcpiDevice = @import("namespace/nextacpidevice.zig").NextAcpiDevice;
const GetAcpiResources = @import("template/getacpiresources.zig").GetAcpiResources;
const FreeAcpiResources = @import("template/freeacpiresources.zig").FreeAcpiResources;
const StartAcpi = @import("start/startacpi.zig").StartAcpi;
const EvaluateAcpi = @import("evaluate/evaluateacpi.zig").EvaluateAcpi;
const FreeAcpiValue = @import("evaluate/freeacpivalue.zig").FreeAcpiValue;
const GetAcpiPath = @import("namespace/getacpipath.zig").GetAcpiPath;
const AddAcpiNotify = @import("notify/addacpinotify.zig").AddAcpiNotify;
const NextAcpiNotify = @import("notify/nextacpinotify.zig").NextAcpiNotify;
const RemAcpiNotify = @import("notify/remacpinotify.zig").RemAcpiNotify;
const GetAcpiEvents = @import("events/getacpievents.zig").GetAcpiEvents;
const EnterAcpiState = @import("sleep/enteracpistate.zig").EnterAcpiState;
const SetAcpiWake = @import("sleep/setacpiwake.zig").SetAcpiWake;
const NextAcpiZone = @import("namespace/nextacpizone.zig").NextAcpiZone;
const IsAcpiStarted = @import("start/isacpistarted.zig").IsAcpiStarted;
const GetAcpiTableRoot = @import("tables/getacpitableroot.zig").GetAcpiTableRoot;
const FormatAcpiValue = @import("evaluate/formatacpivalue.zig").FormatAcpiValue;

/// acpi.resource's interface, as the SDK generates it from
/// sdk/fd/acpi_lib.fd.
const interface = sdk.interface.acpi;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("acpi.resource: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "acpi.resource", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("namespace/findacpinode.zig"),
    @embedFile("namespace/nextacpidevice.zig"),
    @embedFile("template/getacpiresources.zig"),
    @embedFile("template/freeacpiresources.zig"),
    @embedFile("start/startacpi.zig"),
    @embedFile("evaluate/evaluateacpi.zig"),
    @embedFile("evaluate/freeacpivalue.zig"),
    @embedFile("namespace/getacpipath.zig"),
    @embedFile("notify/addacpinotify.zig"),
    @embedFile("notify/nextacpinotify.zig"),
    @embedFile("notify/remacpinotify.zig"),
    @embedFile("events/getacpievents.zig"),
    @embedFile("sleep/enteracpistate.zig"),
    @embedFile("sleep/setacpiwake.zig"),
    @embedFile("namespace/nextacpizone.zig"),
    @embedFile("start/isacpistarted.zig"),
    @embedFile("tables/getacpitableroot.zig"),
    @embedFile("evaluate/formatacpivalue.zig"),
};

fn lvoFindAcpiNode(ab: *AcpiBase, scope: ?*acpi.AcpiNode, path: [*:0]const u8) callconv(.c) ?*acpi.AcpiNode {
    return FindAcpiNode(ab, scope, path);
}
fn lvoNextAcpiDevice(ab: *AcpiBase, old: ?*acpi.AcpiNode, id: ?[*:0]const u8) callconv(.c) ?*acpi.AcpiNode {
    return NextAcpiDevice(ab, old, id);
}
fn lvoGetAcpiResources(ab: *AcpiBase, node: ?*acpi.AcpiNode, err: ?*u32) callconv(.c) ?*acpi.AcpiResources {
    return GetAcpiResources(ab, node, err);
}
fn lvoFreeAcpiResources(ab: *AcpiBase, resources: ?*acpi.AcpiResources) callconv(.c) void {
    FreeAcpiResources(ab, resources);
}
fn lvoStartAcpi(ab: *AcpiBase) callconv(.c) u32 {
    return StartAcpi(ab);
}
fn lvoEvaluateAcpi(ab: *AcpiBase, scope: ?*acpi.AcpiNode, path: ?[*:0]const u8, args: ?[*]const acpi.AcpiValue, count: u32, err: ?*u32) callconv(.c) ?*acpi.AcpiValue {
    return EvaluateAcpi(ab, scope, path, args, count, err);
}
fn lvoFreeAcpiValue(ab: *AcpiBase, value: ?*acpi.AcpiValue) callconv(.c) void {
    FreeAcpiValue(ab, value);
}
fn lvoGetAcpiPath(ab: *AcpiBase, node: ?*acpi.AcpiNode, buffer: [*]u8, size: u32) callconv(.c) u32 {
    return GetAcpiPath(ab, node, buffer, size);
}
fn lvoAddAcpiNotify(ab: *AcpiBase, node: ?*acpi.AcpiNode, task: *exec.Task, signals: u32) callconv(.c) ?*acpi.AcpiNotify {
    return AddAcpiNotify(ab, node, task, signals);
}
fn lvoNextAcpiNotify(ab: *AcpiBase, notify: *acpi.AcpiNotify, notice: *acpi.AcpiNotice) callconv(.c) bool {
    return NextAcpiNotify(ab, notify, notice);
}
fn lvoRemAcpiNotify(ab: *AcpiBase, notify: ?*acpi.AcpiNotify) callconv(.c) void {
    RemAcpiNotify(ab, notify);
}
fn lvoGetAcpiEvents(ab: *AcpiBase, events: ?[*]acpi.AcpiEvent, count: u32) callconv(.c) u32 {
    return GetAcpiEvents(ab, events, count);
}
fn lvoEnterAcpiState(ab: *AcpiBase, state: u32) callconv(.c) u32 {
    return EnterAcpiState(ab, state);
}
fn lvoSetAcpiWake(ab: *AcpiBase, wakes: u32) callconv(.c) u32 {
    return SetAcpiWake(ab, wakes);
}
fn lvoNextAcpiZone(ab: *AcpiBase, old: ?*acpi.AcpiNode) callconv(.c) ?*acpi.AcpiNode {
    return NextAcpiZone(ab, old);
}
fn lvoIsAcpiStarted(ab: *AcpiBase) callconv(.c) bool {
    return IsAcpiStarted(ab);
}
fn lvoGetAcpiTableRoot(ab: *AcpiBase) callconv(.c) usize {
    return GetAcpiTableRoot(ab);
}
fn lvoFormatAcpiValue(ab: *AcpiBase, value: ?*const acpi.AcpiValue, flags: u32, buffer: [*]u8, size: u32) callconv(.c) u32 {
    return FormatAcpiValue(ab, value, flags, buffer, size);
}

/// The jump table, in slot order: a resource has no standard vectors, so
/// its first function is in the first slot.
pub const vectors = [_]*const anyopaque{
    vec(lvoFindAcpiNode),
    vec(lvoNextAcpiDevice),
    vec(lvoGetAcpiResources),
    vec(lvoFreeAcpiResources),
    vec(lvoStartAcpi),
    vec(lvoEvaluateAcpi),
    vec(lvoFreeAcpiValue),
    vec(lvoGetAcpiPath),
    vec(lvoAddAcpiNotify),
    vec(lvoNextAcpiNotify),
    vec(lvoRemAcpiNotify),
    vec(lvoGetAcpiEvents),
    vec(lvoEnterAcpiState),
    vec(lvoSetAcpiWake),
    vec(lvoNextAcpiZone),
    vec(lvoIsAcpiStarted),
    vec(lvoGetAcpiTableRoot),
    vec(lvoFormatAcpiValue),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: this resource's own, from the first slot" {
    try testing.expectEqual(@as(usize, @typeInfo(LVO).@"struct".decls.len), vectors.len);
    inline for (@typeInfo(LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(@This(), "lvo" ++ d.name)), vectors[index]);
    }
}

test "every wrapper hands its parameters on, in order, to the call it is named after" {
    try exec.libraries.checkForwarding(@embedFile("acpi_lvo.zig"), LVO, &.{});
}
