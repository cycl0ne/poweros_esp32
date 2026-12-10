// SPDX-License-Identifier: MIT
//! videoparse.library's jump table: every `lvo<Name>` wrapper, the table
//! of them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vp = sdk.videoparse;
const utility = sdk.utility;
const vec = exec.vec;
const VideoParseBase = @import("videoparse_base.zig").VideoParseBase;
const videoparse_init = @import("videoparse_init.zig");

const OpenVideoParser = @import("parser/openvideoparser.zig").OpenVideoParser;
const CloseVideoParser = @import("parser/closevideoparser.zig").CloseVideoParser;
const ParseVideoPacket = @import("parser/parsevideopacket.zig").ParseVideoPacket;
const NextVideoEvent = @import("parser/nextvideoevent.zig").NextVideoEvent;
const ReleaseVideoSlot = @import("parser/releasevideoslot.zig").ReleaseVideoSlot;
const ResetVideoParser = @import("parser/resetvideoparser.zig").ResetVideoParser;
const WriteH264Sps = @import("writer/writeh264sps.zig").WriteH264Sps;
const WriteH264Pps = @import("writer/writeh264pps.zig").WriteH264Pps;
const WriteH264Slice = @import("writer/writeh264slice.zig").WriteH264Slice;
const WriteHevcVps = @import("writer/writehevcvps.zig").WriteHevcVps;
const WriteHevcSps = @import("writer/writehevcsps.zig").WriteHevcSps;
const WriteHevcPps = @import("writer/writehevcpps.zig").WriteHevcPps;
const WriteHevcSlice = @import("writer/writehevcslice.zig").WriteHevcSlice;
const WriteAv1Sequence = @import("writer/writeav1sequence.zig").WriteAv1Sequence;
const WriteAv1Frame = @import("writer/writeav1frame.zig").WriteAv1Frame;
const WriteNalUnit = @import("writer/writenalunit.zig").WriteNalUnit;
const WriteObu = @import("writer/writeobu.zig").WriteObu;
const WriteVideoDelimiter = @import("writer/writevideodelimiter.zig").WriteVideoDelimiter;
const WriteVideoConfig = @import("writer/writevideoconfig.zig").WriteVideoConfig;

/// videoparse.library's interface, as the SDK generates it from
/// sdk/fd/videoparse_lib.fd.
const interface = sdk.interface.videoparse;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("videoparse.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "videoparse.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("parser/openvideoparser.zig"),
    @embedFile("parser/closevideoparser.zig"),
    @embedFile("parser/parsevideopacket.zig"),
    @embedFile("parser/nextvideoevent.zig"),
    @embedFile("parser/releasevideoslot.zig"),
    @embedFile("parser/resetvideoparser.zig"),
    @embedFile("writer/writeh264sps.zig"),
    @embedFile("writer/writeh264pps.zig"),
    @embedFile("writer/writeh264slice.zig"),
    @embedFile("writer/writehevcvps.zig"),
    @embedFile("writer/writehevcsps.zig"),
    @embedFile("writer/writehevcpps.zig"),
    @embedFile("writer/writehevcslice.zig"),
    @embedFile("writer/writeav1sequence.zig"),
    @embedFile("writer/writeav1frame.zig"),
    @embedFile("writer/writenalunit.zig"),
    @embedFile("writer/writeobu.zig"),
    @embedFile("writer/writevideodelimiter.zig"),
    @embedFile("writer/writevideoconfig.zig"),
};

fn lvoOpenVideoParser(base: *VideoParseBase, codec: u32, setup: ?[*]const u8, bytes: u32, tags: ?[*]const utility.TagItem, err: ?*i32) callconv(.c) ?*vp.VideoParser {
    return OpenVideoParser(base, codec, setup, bytes, tags, err);
}
fn lvoCloseVideoParser(base: *VideoParseBase, parser: ?*vp.VideoParser) callconv(.c) void {
    return CloseVideoParser(base, parser);
}
fn lvoParseVideoPacket(base: *VideoParseBase, parser: *vp.VideoParser, packet: *const vp.VideoPacket) callconv(.c) i32 {
    return ParseVideoPacket(base, parser, packet);
}
fn lvoNextVideoEvent(base: *VideoParseBase, parser: *vp.VideoParser, event: *vp.VideoEvent) callconv(.c) i32 {
    return NextVideoEvent(base, parser, event);
}
fn lvoReleaseVideoSlot(base: *VideoParseBase, parser: *vp.VideoParser, slot: u32) callconv(.c) void {
    return ReleaseVideoSlot(base, parser, slot);
}
fn lvoResetVideoParser(base: *VideoParseBase, parser: *vp.VideoParser) callconv(.c) void {
    return ResetVideoParser(base, parser);
}
fn lvoWriteH264Sps(base: *VideoParseBase, bits: *vp.VideoBits, sps: *const vp.h264.H264Sps) callconv(.c) i32 {
    return WriteH264Sps(base, bits, sps);
}
fn lvoWriteH264Pps(base: *VideoParseBase, bits: *vp.VideoBits, pps: *const vp.h264.H264Pps, sps: *const vp.h264.H264Sps) callconv(.c) i32 {
    return WriteH264Pps(base, bits, pps, sps);
}
fn lvoWriteH264Slice(base: *VideoParseBase, bits: *vp.VideoBits, header: *const vp.h264.H264SliceHeader, sps: *const vp.h264.H264Sps, pps: *const vp.h264.H264Pps, marks: ?*vp.h264.H264SliceMarks) callconv(.c) i32 {
    return WriteH264Slice(base, bits, header, sps, pps, marks);
}
fn lvoWriteHevcVps(base: *VideoParseBase, bits: *vp.VideoBits, vps: *const vp.hevc.HevcVps) callconv(.c) i32 {
    return WriteHevcVps(base, bits, vps);
}
fn lvoWriteHevcSps(base: *VideoParseBase, bits: *vp.VideoBits, sps: *const vp.hevc.HevcSps) callconv(.c) i32 {
    return WriteHevcSps(base, bits, sps);
}
fn lvoWriteHevcPps(base: *VideoParseBase, bits: *vp.VideoBits, pps: *const vp.hevc.HevcPps) callconv(.c) i32 {
    return WriteHevcPps(base, bits, pps);
}
fn lvoWriteHevcSlice(base: *VideoParseBase, bits: *vp.VideoBits, header: *const vp.hevc.HevcSliceHeader, sps: *const vp.hevc.HevcSps, pps: *const vp.hevc.HevcPps, marks: ?*vp.hevc.HevcSliceMarks) callconv(.c) i32 {
    return WriteHevcSlice(base, bits, header, sps, pps, marks);
}
fn lvoWriteAv1Sequence(base: *VideoParseBase, bits: *vp.VideoBits, seq: *const vp.av1.Av1Sequence) callconv(.c) i32 {
    return WriteAv1Sequence(base, bits, seq);
}
fn lvoWriteAv1Frame(base: *VideoParseBase, bits: *vp.VideoBits, header: *const vp.av1.Av1FrameHeader, seq: *const vp.av1.Av1Sequence, primary: ?*const vp.av1.Av1FrameHeader, marks: ?*vp.av1.Av1FrameMarks) callconv(.c) i32 {
    return WriteAv1Frame(base, bits, header, seq, primary, marks);
}
fn lvoWriteNalUnit(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, nal_type: u32, level: u32, rbsp: ?[*]const u8, bytes: u32, flags: u32) callconv(.c) i32 {
    return WriteNalUnit(base, out, codec, nal_type, level, rbsp, bytes, flags);
}
fn lvoWriteObu(base: *VideoParseBase, out: *vp.VideoBits, obu_type: u32, temporal_id: u32, spatial_id: u32, payload: ?[*]const u8, bytes: u32, flags: u32) callconv(.c) i32 {
    return WriteObu(base, out, obu_type, temporal_id, spatial_id, payload, bytes, flags);
}
fn lvoWriteVideoDelimiter(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, pic_type: u32, flags: u32) callconv(.c) i32 {
    return WriteVideoDelimiter(base, out, codec, pic_type, flags);
}
fn lvoWriteVideoConfig(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, headers: ?[*]const u8, bytes: u32) callconv(.c) i32 {
    return WriteVideoConfig(base, out, codec, headers, bytes);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(videoparse_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoOpenVideoParser),
    vec(lvoCloseVideoParser),
    vec(lvoParseVideoPacket),
    vec(lvoNextVideoEvent),
    vec(lvoReleaseVideoSlot),
    vec(lvoResetVideoParser),
    vec(lvoWriteH264Sps),
    vec(lvoWriteH264Pps),
    vec(lvoWriteH264Slice),
    vec(lvoWriteHevcVps),
    vec(lvoWriteHevcSps),
    vec(lvoWriteHevcPps),
    vec(lvoWriteHevcSlice),
    vec(lvoWriteAv1Sequence),
    vec(lvoWriteAv1Frame),
    vec(lvoWriteNalUnit),
    vec(lvoWriteObu),
    vec(lvoWriteVideoDelimiter),
    vec(lvoWriteVideoConfig),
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
    try exec.libraries.checkForwarding(@embedFile("videoparse_lvo.zig"), LVO, &.{});
}
