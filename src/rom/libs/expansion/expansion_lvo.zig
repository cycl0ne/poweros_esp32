// SPDX-License-Identifier: MPL-2.0
//! expansion.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const dos = sdk.dos;
const BoardPart = sdk.expansion.BoardPart;
const PartNotify = sdk.expansion.PartNotify;
const vec = exec.vec;
const expansion_base = @import("expansion_base.zig");
const ExpansionBase = expansion_base.ExpansionBase;
const FindBoardPart = @import("part/findboardpart.zig").FindBoardPart;
const SystemTags = @import("part/systemtags.zig").SystemTags;
const MakeDosNode = @import("boot/makedosnode.zig").MakeDosNode;
const AddBootNode = @import("boot/addbootnode.zig").AddBootNode;
const EnterBootNodes = @import("boot/enterbootnodes.zig").EnterBootNodes;
const ObtainDeviceUnits = @import("device/obtaindeviceunits.zig").ObtainDeviceUnits;
const ReleaseDeviceUnits = @import("device/releasedeviceunits.zig").ReleaseDeviceUnits;
const IsBootPartition = @import("boot/isbootpartition.zig").IsBootPartition;
const NoteBootDrive = @import("boot/notebootdrive.zig").NoteBootDrive;
const BootDrive = @import("boot/bootdrive.zig").BootDrive;
const ClaimBoardPin = @import("pin/claimboardpin.zig").ClaimBoardPin;
const ReleaseBoardPin = @import("pin/releaseboardpin.zig").ReleaseBoardPin;
const SetBoardPin = @import("pin/setboardpin.zig").SetBoardPin;
const AddBoardPart = @import("part/addboardpart.zig").AddBoardPart;
const RemBoardPart = @import("part/remboardpart.zig").RemBoardPart;
const AddPartNotify = @import("part/addpartnotify.zig").AddPartNotify;
const RemPartNotify = @import("part/rempartnotify.zig").RemPartNotify;

/// expansion.library's interface, as the SDK generates it from
/// sdk/fd/expansion_lib.fd.
const interface = sdk.interface.expansion;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("expansion.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "expansion.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("part/findboardpart.zig"),
    @embedFile("part/systemtags.zig"),
    @embedFile("boot/makedosnode.zig"),
    @embedFile("boot/addbootnode.zig"),
    @embedFile("boot/enterbootnodes.zig"),
    @embedFile("device/obtaindeviceunits.zig"),
    @embedFile("device/releasedeviceunits.zig"),
    @embedFile("boot/isbootpartition.zig"),
    @embedFile("boot/notebootdrive.zig"),
    @embedFile("boot/bootdrive.zig"),
    @embedFile("pin/claimboardpin.zig"),
    @embedFile("pin/releaseboardpin.zig"),
    @embedFile("pin/setboardpin.zig"),
    @embedFile("part/addboardpart.zig"),
    @embedFile("part/remboardpart.zig"),
    @embedFile("part/addpartnotify.zig"),
    @embedFile("part/rempartnotify.zig"),
};

fn lvoFindBoardPart(eb: *ExpansionBase, old: ?*const BoardPart, kind: u32, chip: u32) callconv(.c) ?*const BoardPart {
    return FindBoardPart(eb, old, kind, chip);
}
fn lvoSystemTags(eb: *ExpansionBase) callconv(.c) [*]const utility.TagItem {
    return SystemTags(eb);
}
fn lvoMakeDosNode(eb: *ExpansionBase, dos_name: [*:0]const u8, device_name: [*:0]const u8, unit: u32, flags: u32, environ: *const dos.DosEnvec) callconv(.c) ?*dos.DosList {
    return MakeDosNode(eb, dos_name, device_name, unit, flags, environ);
}
fn lvoAddBootNode(eb: *ExpansionBase, boot_pri: i32, node: *dos.DosList) callconv(.c) bool {
    return AddBootNode(eb, boot_pri, node);
}
fn lvoEnterBootNodes(eb: *ExpansionBase) callconv(.c) ?*dos.DosList {
    return EnterBootNodes(eb);
}
fn lvoObtainDeviceUnits(eb: *ExpansionBase, speaks: u32, tags: ?[*]const utility.TagItem) callconv(.c) ?*exec.List {
    return ObtainDeviceUnits(eb, speaks, tags);
}
fn lvoReleaseDeviceUnits(eb: *ExpansionBase, list: ?*exec.List) callconv(.c) void {
    ReleaseDeviceUnits(eb, list);
}
fn lvoIsBootPartition(eb: *ExpansionBase, guid: ?*const [16]u8) callconv(.c) bool {
    return IsBootPartition(eb, guid);
}
fn lvoNoteBootDrive(eb: *ExpansionBase, name: [*:0]const u8, boot_pri: i32) callconv(.c) void {
    NoteBootDrive(eb, name, boot_pri);
}
fn lvoBootDrive(eb: *ExpansionBase) callconv(.c) ?[*:0]const u8 {
    return BootDrive(eb);
}
fn lvoClaimBoardPin(eb: *ExpansionBase, pin: usize, owner: [*:0]const u8) callconv(.c) ?[*:0]const u8 {
    return ClaimBoardPin(eb, pin, owner);
}
fn lvoReleaseBoardPin(eb: *ExpansionBase, pin: usize) callconv(.c) void {
    ReleaseBoardPin(eb, pin);
}
fn lvoSetBoardPin(eb: *ExpansionBase, pin: usize, asserted: bool) callconv(.c) bool {
    return SetBoardPin(eb, pin, asserted);
}
fn lvoAddBoardPart(eb: *ExpansionBase, tags: [*]const utility.TagItem) callconv(.c) ?*const BoardPart {
    return AddBoardPart(eb, tags);
}
fn lvoRemBoardPart(eb: *ExpansionBase, part: ?*const BoardPart) callconv(.c) bool {
    return RemBoardPart(eb, part);
}
fn lvoAddPartNotify(eb: *ExpansionBase, kind: u32, task: *exec.Task, signals: u32) callconv(.c) ?*PartNotify {
    return AddPartNotify(eb, kind, task, signals);
}
fn lvoRemPartNotify(eb: *ExpansionBase, notify: ?*PartNotify) callconv(.c) void {
    RemPartNotify(eb, notify);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(expansion_base.expunge),
    vec(exec.libExtFunc),
    vec(lvoFindBoardPart),
    vec(lvoSystemTags),
    vec(lvoMakeDosNode),
    vec(lvoAddBootNode),
    vec(lvoEnterBootNodes),
    vec(lvoObtainDeviceUnits),
    vec(lvoReleaseDeviceUnits),
    vec(lvoIsBootPartition),
    vec(lvoNoteBootDrive),
    vec(lvoBootDrive),
    vec(lvoClaimBoardPin),
    vec(lvoReleaseBoardPin),
    vec(lvoSetBoardPin),
    vec(lvoAddBoardPart),
    vec(lvoRemBoardPart),
    vec(lvoAddPartNotify),
    vec(lvoRemPartNotify),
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
    try exec.libraries.checkForwarding(@embedFile("expansion_lvo.zig"), LVO, &.{});
}
