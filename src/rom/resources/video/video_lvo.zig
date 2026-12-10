// SPDX-License-Identifier: MPL-2.0
//! video.resource's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const types = sdk.resources.video;
const vec = exec.vec;
const VideoBase = @import("video_base.zig").VideoBase;
const VideoDecCodecs = @import("decoder/videodeccodecs.zig").VideoDecCodecs;
const OpenVideoDecoder = @import("decoder/openvideodecoder.zig").OpenVideoDecoder;
const CloseVideoDecoder = @import("decoder/closevideodecoder.zig").CloseVideoDecoder;
const FeedVideoDecoder = @import("decoder/feedvideodecoder.zig").FeedVideoDecoder;
const DecodeVideoFrame = @import("decoder/decodevideoframe.zig").DecodeVideoFrame;
const ReleaseVideoFrame = @import("decoder/releasevideoframe.zig").ReleaseVideoFrame;
const GetVideoDecoderInfo = @import("decoder/getvideodecoderinfo.zig").GetVideoDecoderInfo;
const FlushVideoDecoder = @import("decoder/flushvideodecoder.zig").FlushVideoDecoder;

/// video.resource's interface, as the SDK generates it from
/// sdk/fd/video_lib.fd.
const interface = sdk.interface.video;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("video.resource: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "video.resource", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("decoder/videodeccodecs.zig"),
    @embedFile("decoder/openvideodecoder.zig"),
    @embedFile("decoder/closevideodecoder.zig"),
    @embedFile("decoder/feedvideodecoder.zig"),
    @embedFile("decoder/decodevideoframe.zig"),
    @embedFile("decoder/releasevideoframe.zig"),
    @embedFile("decoder/getvideodecoderinfo.zig"),
    @embedFile("decoder/flushvideodecoder.zig"),
};

fn lvoVideoDecCodecs(vb: *VideoBase) callconv(.c) u32 {
    return VideoDecCodecs(vb);
}
fn lvoOpenVideoDecoder(vb: *VideoBase, codec: u32, tags: ?[*]const utility.TagItem, err: ?*u32) callconv(.c) ?*types.VideoDecoder {
    return OpenVideoDecoder(vb, codec, tags, err);
}
fn lvoCloseVideoDecoder(vb: *VideoBase, decoder: ?*types.VideoDecoder) callconv(.c) void {
    CloseVideoDecoder(vb, decoder);
}
fn lvoFeedVideoDecoder(vb: *VideoBase, decoder: *types.VideoDecoder, data: ?[*]const u8, length: u32, time: u64, flags: u32) callconv(.c) u32 {
    return FeedVideoDecoder(vb, decoder, data, length, time, flags);
}
fn lvoDecodeVideoFrame(vb: *VideoBase, decoder: *types.VideoDecoder, frame: *types.VideoDecFrame) callconv(.c) u32 {
    return DecodeVideoFrame(vb, decoder, frame);
}
fn lvoReleaseVideoFrame(vb: *VideoBase, decoder: *types.VideoDecoder, frame: *types.VideoDecFrame) callconv(.c) void {
    ReleaseVideoFrame(vb, decoder, frame);
}
fn lvoGetVideoDecoderInfo(vb: *VideoBase, decoder: *types.VideoDecoder, info: *types.VideoDecInfo) callconv(.c) u32 {
    return GetVideoDecoderInfo(vb, decoder, info);
}
fn lvoFlushVideoDecoder(vb: *VideoBase, decoder: *types.VideoDecoder) callconv(.c) void {
    FlushVideoDecoder(vb, decoder);
}

/// The jump table, in slot order: a resource has no standard vectors, so
/// its first function is in the first slot.
pub const vectors = [_]*const anyopaque{
    vec(lvoVideoDecCodecs),
    vec(lvoOpenVideoDecoder),
    vec(lvoCloseVideoDecoder),
    vec(lvoFeedVideoDecoder),
    vec(lvoDecodeVideoFrame),
    vec(lvoReleaseVideoFrame),
    vec(lvoGetVideoDecoderInfo),
    vec(lvoFlushVideoDecoder),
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
    try exec.libraries.checkForwarding(@embedFile("video_lvo.zig"), LVO, &.{});
}
