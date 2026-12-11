// SPDX-License-Identifier: MPL-2.0
//! video.resource's ROM tag, and the init routine it names: the
//! JH7110's WAVE511 found among the board's parts and the server on its
//! interrupt. The chip is woken, and its firmware read and started, by
//! the first OpenVideoDecoder, so its power domain stays off until a
//! video is decoded.
//!
//! On x86-64 the decoder is an AMD graphics device's, found through
//! amdgpu.resource - by reading only: it is powered, its firmware loaded
//! and started by the first OpenVideoDecoder. It is driven for H.264,
//! H.265, VP9 and AV1.
//!
//! On the BCM2711 (the Compute Module 4) the decoder is the chip's H.265
//! block, found among the board's parts: its clock is set and its
//! interrupt hooked by the first OpenVideoDecoder. H.264 is the VideoCore
//! firmware's, offered where the board lists the firmware's queue
//! (`CHIP_BCM2711_VCHIQ`); each H.264 decoder opens vchiq.resource.
//!
//! On a chip or board without the decoder (the host the tests run on) the
//! resource is made all the same, without it: VideoDecCodecs answers 0,
//! OpenVideoDecoder VDERR_NO_ENGINE. The encoder is whatever backend
//! `encoder/_encoder.zig` chooses for the chip; a chip without one has
//! VideoEncCodecs answer 0 and OpenVideoEncoder VDERR_UNSUPPORTED. On the
//! BCM2711 the encoder is the VideoCore firmware's, where the board lists
//! its queue: init asks expansion.library once.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const types = sdk.resources.video;
const hardware = sdk.hardware;
const ExecBase = sdk.interface.exec.ExecBase;
const video_lvo = @import("video_lvo.zig");
const base = @import("video_base.zig");
const VideoBase = base.VideoBase;
const Decoder = @import("decoder/_decoder.zig").Decoder;
const wave511 = @import("codec/_wave511.zig");
const vcn = @import("codec/_vcn.zig");
const bcm2711 = @import("codec/_bcm2711.zig");
const videocore = @import("encoder/_videocore.zig");

/// The name it is opened by. The SDK's.
pub const RESOURCE_NAME = types.VIDEONAME;
pub const RESOURCE_VERSION = 1;
pub const RESOURCE_REVISION = 20;
const BUILD_DATE = "11.12.2026";
const RESOURCE_VERSION_STRING =
    "\x00$VER: " ++ RESOURCE_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ RESOURCE_VERSION, RESOURCE_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The video block the chip may have: the JH7110's WAVE511 - where the
/// board lists it - an AMD graphics device's on x86-64, the BCM2711's
/// H.265 block and its VideoCore firmware, or none.
pub const Engine = enum { none, wave511, vcn, bcm2711 };
pub const engine: Engine = engineOf(hardware.chip);

/// The video block of `chip`.
pub fn engineOf(chip: hardware.Chip) Engine {
    return switch (chip) {
        .rv64sbi => .wave511,
        .x64uefi => .vcn,
        .a64v80 => .bcm2711,
        else => .none,
    };
}

/// Whether a decoder is a session over videoparse.library - an AMD
/// graphics device's, the H.265 block's - and its type.
pub const sessions = engine == .vcn or engine == .bcm2711;
pub const Session = switch (engine) {
    .bcm2711 => @import("decoder/_bcm2711.zig").Session,
    else => @import("decoder/_session.zig").Session,
};

fn videoBase(lib: *exec.Library) *VideoBase {
    return @alignCast(@fieldParentPtr("lib", lib));
}

/// ResInit: the lock, and on the JH7110 the decoder's part and its
/// interrupt; on x86-64 the AMD graphics device's decoder, if it has one;
/// on the BCM2711 the H.265 block's part, and whether the firmware's queue
/// is there to encode through.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no; it runs on the exec task at cold start.
/// - Locks: none needed. - Process: a Task will do.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    _ = seg_list;
    const vb = videoBase(lib);
    lib.revision = RESOURCE_REVISION;
    vb.sys_base = sys_base;
    sys_base.InitSemaphore(&vb.lock);
    vb.vpu = 0;
    vb.vpu_irq = 0;
    vb.state = base.STATE_ASLEEP;
    vb.codecs = 0;
    vb.firmware = 0;
    vb.code_block = null;
    vb.code_block_size = 0;
    vb.code = 0;
    vb.decoders = @splat(null);
    vb.hooked = false;
    vb.vcn = .{};
    vb.hevc = .{};
    vb.firmware_encoder = false;
    if (comptime engine == .wave511) findVdec(vb, sys_base);
    if (comptime engine == .bcm2711) {
        if (bcm2711.find(sys_base)) |part| {
            vb.vpu = part.regs;
            vb.vpu_irq = part.irq;
            vb.hevc.mailbox = part.mailbox;
            vb.codecs = types.VDCODEC_H265 | if (part.h264) types.VDCODEC_H264 else 0;
        }
        vb.firmware_encoder = videocore.find(sys_base);
    }
    if (comptime engine == .vcn) {
        if (vcn.find(sys_base, &vb.vcn)) vb.codecs = types.VDCODEC_H264 | types.VDCODEC_H265 | types.VDCODEC_VP9 | types.VDCODEC_AV1;
    }
    return lib;
}

/// The JH7110's decoder found on the board and its interrupt hooked; it
/// stays asleep until the first decoder is opened.
fn findVdec(vb: *VideoBase, sys: *ExecBase) void {
    const part = wave511.find(sys) orelse return;
    vb.vpu = part.regs;
    vb.vpu_irq = part.irq;
    vb.codecs = types.VDCODEC_H264 | types.VDCODEC_H265;
    vb.server = .{
        .node = .{ .type = .interrupt, .pri = 0, .name = RESOURCE_NAME },
        .data = vb,
        .code = &vdecServer,
    };
    sys.AddIntServer(part.irq, &vb.server);
    vb.hooked = true;
}

/// The decoder finished a command, or raised something else: what it
/// raised cleared, and each instance whose sequence or picture is done
/// told.
fn vdecServer(is_data: ?*anyopaque, int_number: u32) callconv(.c) i32 {
    _ = int_number;
    const vb: *VideoBase = @ptrCast(@alignCast(is_data.?));
    if (vb.state != base.STATE_RUNNING) return 0;
    const raised = wave511.takeInterrupt(vb.vpu);
    if (raised.reason == 0) return 0;
    for (vb.decoders, 0..) |slot, id| {
        const d: *Decoder = @ptrCast(@alignCast(slot orelse continue));
        const bit = @as(u32, 1) << @intCast(id);
        var done: u32 = 0;
        if (raised.seq_done & bit != 0) done |= wave511.INT_INIT_SEQ;
        if (raised.pic_done & bit != 0) done |= wave511.INT_DEC_PIC;
        if (done == 0) continue;
        d.raised |= done;
        vb.sys_base.SignalWaitable(&d.done);
    }
    return 1;
}

/// The H.265 block ended a phase: what its interrupt controller latched
/// cleared, and the decode waiting told.
pub fn hevcServer(is_data: ?*anyopaque, int_number: u32) callconv(.c) i32 {
    _ = int_number;
    const vb: *VideoBase = @ptrCast(@alignCast(is_data.?));
    const raised = bcm2711.takeInterrupt(vb.vpu) orelse return 0;
    vb.hevc.raised |= raised;
    vb.sys_base.SignalWaitable(&vb.hevc.done);
    return 1;
}

const init_table = exec.InitTable{
    .data_size = @sizeOf(VideoBase),
    .vectors = &video_lvo.vectors,
    .vector_count = video_lvo.vectors.len,
    .init = &init,
};

/// Cold start at 60: after expansion.library (102), which has the
/// JH7110's part. At 40 on x86-64: after amdgpu.resource (45), which
/// holds the graphics device.
pub export const video_resource_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &video_resource_tag,
    .flags = exec.RTF_COLDSTART | exec.RTF_AUTOINIT,
    .version = RESOURCE_VERSION,
    .type = .resource,
    .pri = if (engine == .vcn) 40 else 60,
    .name = RESOURCE_NAME,
    .id_string = RESOURCE_VERSION_STRING[1..],
    .init = &init_table,
};
