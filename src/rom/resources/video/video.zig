// SPDX-License-Identifier: MPL-2.0
//! video.resource: the chip's video block - its decoder, the JH7110's
//! WAVE511 (the VisionFive 2's), an AMD graphics device's on x86-64, or
//! the BCM2711's H.265 block and its VideoCore firmware's H.264 (the
//! Compute Module 4's): a stream fed a picture at a time and its frames
//! handed out in the order they are shown; and its encoder, pictures fed
//! and their packets handed out in the same order.
//!
//! OpenVideoDecoder makes an instance on the chip, waking it and starting
//! its firmware for the first; FeedVideoDecoder copies a picture into the
//! instance's ring; DecodeVideoFrame has the chip decode until a frame is
//! due and lends it; ReleaseVideoFrame gives it back; FlushVideoDecoder
//! drops what is queued; CloseVideoDecoder ends the instance. The chip's
//! commands go one caller at a time, under the resource's semaphore; the
//! chip answers the queued ones (a sequence, a picture) on its interrupt,
//! whose server signals the instance's waitable.
//!
//! The chip is `codec/_wave511.zig`; a decoder's ring, times, frames and
//! waits `decoder/_decoder.zig`. An AMD graphics device's decoder is
//! `codec/_vcn.zig`, a stream on it `decoder/_session.zig`; the BCM2711's
//! H.265 block is `codec/_bcm2711.zig`, a stream on it
//! `decoder/_bcm2711.zig`, which hands an H.264 stream on to the
//! firmware's decoder through vchiq.resource (`decoder/_mmal.zig`); each
//! call hands such a decoder to its own path. Each call is a file of its
//! own under `decoder/`. The jump table is video_lvo.zig, the ROM tag and init
//! video_init.zig, the base video_base.zig.
//!
//! An encoder is a session of the chip's encoder backend
//! (`encoder/_encoder.zig` chooses it and checks its shape): an AMD
//! graphics device's (`encoder/_vcn.zig`, its indirect buffers written
//! by `codec/_vcnenc.zig`), or the VideoCore firmware's on the BCM2711
//! (`encoder/_videocore.zig`, the firmware's component driven by
//! `encoder/_mmal.zig`). Each encoding call is a file of its own under
//! `encoder/`, which takes the resource's semaphore and hands the
//! encoder to its backend. A chip without an encoder has none: no
//! codecs, every open refused.
//!
//! This file holds the names the rest of the kernel reaches the resource
//! by, and the tests of it working as a whole - on the host, without the
//! chip.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const types = sdk.resources.video;

const video_base = @import("video_base.zig");
const video_init = @import("video_init.zig");

// The tag is an export in .resident, found there by its address; this
// keeps it in whatever is built from video.resource.
comptime {
    _ = &video_init.video_resource_tag;
}

/// The resource's base.
pub const VideoBase = video_base.VideoBase;
/// What the resource is on exec's list as.
pub const RESOURCE_NAME = video_init.RESOURCE_NAME;
/// The ROM tag, for the host tests that make the resource from it.
pub const video_resource_tag = video_init.video_resource_tag;

// --- tests ------------------------------------------------------------------------

const testing = std.testing;
const kexec = @import("../../libs/exec/exec.zig");
const VideoDecCodecs = @import("decoder/videodeccodecs.zig").VideoDecCodecs;
const OpenVideoDecoder = @import("decoder/openvideodecoder.zig").OpenVideoDecoder;
const CloseVideoDecoder = @import("decoder/closevideodecoder.zig").CloseVideoDecoder;
const VideoEncCodecs = @import("encoder/videoenccodecs.zig").VideoEncCodecs;
const OpenVideoEncoder = @import("encoder/openvideoencoder.zig").OpenVideoEncoder;
const CloseVideoEncoder = @import("encoder/closevideoencoder.zig").CloseVideoEncoder;

test {
    _ = video_base;
    _ = video_init;
    _ = @import("video_lvo.zig");
    _ = @import("codec/_wave511.zig");
    _ = @import("codec/_vcn.zig");
    _ = @import("codec/_bcm2711.zig");
    _ = @import("codec/_mmal.zig");
    _ = @import("decoder/_decoder.zig");
    _ = @import("decoder/_session.zig");
    _ = @import("decoder/_mmal.zig");
    _ = @import("decoder/_bcm2711.zig");
    _ = @import("encoder/_encoder.zig");
    _ = @import("encoder/_mmal.zig");
    _ = @import("encoder/_videocore.zig");
    _ = @import("encoder/_vcn.zig");
    _ = @import("codec/_vcnenc.zig");
    _ = @import("codec/_av1cdf.zig");
}

fn setUp() !*VideoBase {
    try kexec.setUp();
    const made = kexec.InitResident(kexec.SysBase, &video_resource_tag, null) orelse return error.NoResource;
    return @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));
}

fn tearDown(vb: *VideoBase) !void {
    kexec.RemResource(kexec.SysBase, @ptrCast(&vb.lib));
    kexec.freeLibraryMemory(kexec.SysBase, &vb.lib);
    try kexec.expectNoLeaks();
}

test "without the chip: no codecs, and a decoder is refused for any" {
    const vb = try setUp();
    defer kexec.deinit();

    try testing.expectEqual(@as(u32, 0), VideoDecCodecs(vb));
    var err: u32 = 99;
    try testing.expectEqual(@as(?*types.VideoDecoder, null), OpenVideoDecoder(vb, types.VDCODEC_H264, null, &err));
    try testing.expectEqual(types.VDERR_NO_ENGINE, err);
    try testing.expectEqual(@as(?*types.VideoDecoder, null), OpenVideoDecoder(vb, types.VDCODEC_H265, null, null));
    CloseVideoDecoder(vb, null);
    try tearDown(vb);
}

test "without the chip: no encoder, and an encoder is refused for any codec" {
    const vb = try setUp();
    defer kexec.deinit();

    var limits: types.VideoEncLimits = .{ .most_width = 7 };
    try testing.expectEqual(@as(u32, 0), VideoEncCodecs(vb, types.VDCODEC_H264, &limits));
    try testing.expectEqual(@as(u32, 7), limits.most_width);
    try testing.expectEqual(@as(u32, 0), VideoEncCodecs(vb, 0, null));
    var err: u32 = 99;
    const params: types.VideoEncParams = .{ .width = 1920, .height = 1080 };
    try testing.expectEqual(@as(?*types.VideoEncoder, null), OpenVideoEncoder(vb, &params, &err));
    try testing.expectEqual(types.VDERR_UNSUPPORTED, err);
    err = 99;
    const h265: types.VideoEncParams = .{ .codec = types.VDCODEC_H265, .width = 1280, .height = 720 };
    try testing.expectEqual(@as(?*types.VideoEncoder, null), OpenVideoEncoder(vb, &h265, &err));
    try testing.expectEqual(types.VDERR_UNSUPPORTED, err);
    const two: types.VideoEncParams = .{ .codec = types.VDCODEC_H264 | types.VDCODEC_H265, .width = 64, .height = 64 };
    try testing.expectEqual(@as(?*types.VideoEncoder, null), OpenVideoEncoder(vb, &two, null));
    CloseVideoEncoder(vb, null);
    try tearDown(vb);
}
