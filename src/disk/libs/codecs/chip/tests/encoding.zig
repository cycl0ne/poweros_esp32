// SPDX-License-Identifier: MIT
//! chip.vcodec's encoder in host tests, on videocodec.library's rig
//! (videocodec/tests/videocodec.zig): where the machine encodes nothing -
//! no video.resource, or the ROM's, whose host build has no encoder -
//! its open is refused and the writer takes h264.vcodec; over a chip a
//! video.resource of the tests' own plays, the frames fed and the packets
//! made, both ways the stream's headers are had - written here from
//! what the chip says, or taken from the chip's own - and through the
//! writer; and the key pictures put where the scene changes, both ways;
//! pictures of RGB fed as they are where the chip converts them as the
//! stream says, NV12 where not; and key pictures by the time where the
//! frames come at times of their own.
//!
//! The fake chip "codes" a picture into a few bytes: where the caller
//! writes the headers, the slice NAL unit it was fed and two bytes after
//! it; where it writes its own, a slice NAL unit of its own, the
//! parameter sets in front of a key picture's. It holds two pictures at
//! most before one is received.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const rtg = sdk.rtg;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const vp = sdk.videoparse;
const utility = sdk.utility;
const video = sdk.resources.video;
const host = @import("host_rom");
const kexec = host.exec;
const h264sets = @import("h264sets");
const videocodec_tests = @import("../../../videocodec/tests/videocodec.zig");
const chip_init = @import("../chip_init.zig");
const h264_init = @import("../../h264/h264_init.zig");
const Rig = videocodec_tests.Rig;
const VCodecBase = sdk.interface.vcodec.VCodecBase;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;
const allocator = testing.allocator;

// --- the fake chip -----------------------------------------------------------------

/// The pictures the chip holds before one is received, and the packets
/// it keeps.
const held_pictures = 2;
const kept_packets = 4;

const Fed = struct {
    kind: u32,
    time: u64,
    had_units: bool,
    slice_bits: u32,
    /// The first luma sample and the first chroma pair.
    luma: u8,
    blue: u8,
    red: u8,
};

const Slot = struct {
    state: enum { free, coded, lent } = .free,
    order: u32 = 0,
    bytes: [160]u8 = undefined,
    length: u32 = 0,
    coded: u32 = 0,
    key: bool = false,
    time: u64 = 0,
};

const Chip = struct {
    own_headers: bool,
    /// The codecs it encodes (VDCODEC_*).
    codecs: u32 = video.VDCODEC_H264,
    /// The widest picture it takes.
    most_width: u32 = 1920,
    /// A profile it does not code - the VideoCore's Baseline - or 0.
    refused_profile: u32 = 0,
    /// The formats of RGB it takes besides NV12 and I420, a bit each.
    rgb_formats: u32 = 0,
    opened: u32 = 0,
    closed: u32 = 0,
    params: video.VideoEncParams = .{},
    fed: [16]Fed = undefined,
    fed_count: u32 = 0,
    flushes: u32 = 0,
    /// Own headers: the next picture is a key picture - the first, the
    /// first after the end, or one asked for here.
    restart: bool = true,
    force_key: bool = false,
    /// The parameter sets it writes, in Annex B.
    sets: [128]u8 = undefined,
    sets_length: u32 = 0,
    slots: [kept_packets]Slot = @splat(.{}),
    next_order: u32 = 0,
    handed: u32 = 0,

    fn coded(chip: *const Chip) u32 {
        var count: u32 = 0;
        for (chip.slots) |slot| {
            if (slot.state == .coded) count += 1;
        }
        return count;
    }

    fn append(slot: *Slot, bytes: []const u8) void {
        @memcpy(slot.bytes[slot.length..][0..bytes.len], bytes);
        slot.length += @intCast(bytes.len);
    }
};

/// The fake resource's base: a library's header, and the chip behind it.
const FakeVideo = extern struct {
    lib: exec.Library,
    chip: *Chip,
};

fn chipOf(base: *FakeVideo) *Chip {
    return base.chip;
}

fn fakeDecCodecs(_: *FakeVideo) callconv(.c) u32 {
    return 0;
}
fn fakeOpenDecoder(_: *FakeVideo, _: u32, _: ?[*]const utility.TagItem, err: ?*u32) callconv(.c) ?*video.VideoDecoder {
    if (err) |into| into.* = video.VDERR_NO_ENGINE;
    return null;
}
fn fakeCloseDecoder(_: *FakeVideo, _: ?*video.VideoDecoder) callconv(.c) void {}
fn fakeFeedDecoder(_: *FakeVideo, _: *video.VideoDecoder, _: ?[*]const u8, _: u32, _: u64, _: u32) callconv(.c) u32 {
    return video.VDERR_NO_ENGINE;
}
fn fakeDecodeFrame(_: *FakeVideo, _: *video.VideoDecoder, _: *video.VideoDecFrame) callconv(.c) u32 {
    return video.VDERR_NO_ENGINE;
}
fn fakeReleaseFrame(_: *FakeVideo, _: *video.VideoDecoder, _: *video.VideoDecFrame) callconv(.c) void {}
fn fakeDecoderInfo(_: *FakeVideo, _: *video.VideoDecoder, _: *video.VideoDecInfo) callconv(.c) u32 {
    return video.VDERR_NO_ENGINE;
}
fn fakeFlushDecoder(_: *FakeVideo, _: *video.VideoDecoder) callconv(.c) void {}

fn fakeEncCodecs(base: *FakeVideo, codec: u32, limits: ?*video.VideoEncLimits) callconv(.c) u32 {
    const chip = chipOf(base);
    if (codec & chip.codecs != 0) {
        if (limits) |into| into.* = .{ .least_width = 16, .least_height = 16, .most_width = 1920, .most_height = 1920, .align_width = 16, .align_height = 16, .formats = 1 << video.VEFMT_NV12 | 1 << video.VEFMT_I420 | chip.rgb_formats };
    }
    return chip.codecs;
}

fn fakeOpenEncoder(base: *FakeVideo, params: *const video.VideoEncParams, err: ?*u32) callconv(.c) ?*video.VideoEncoder {
    const chip = chipOf(base);
    if (params.width > chip.most_width or (chip.refused_profile != 0 and params.profile == chip.refused_profile)) {
        if (err) |into| into.* = video.VDERR_UNSUPPORTED;
        return null;
    }
    chip.params = params.*;
    chip.opened += 1;
    if (err) |into| into.* = video.VDERR_OK;
    return @ptrCast(chip);
}

fn fakeCloseEncoder(base: *FakeVideo, encoder: ?*video.VideoEncoder) callconv(.c) void {
    if (encoder != null) chipOf(base).closed += 1;
}

fn fakeFeed(base: *FakeVideo, _: *video.VideoEncoder, picture: *const video.VideoEncPicture) callconv(.c) u32 {
    const chip = chipOf(base);
    if (chip.coded() >= held_pictures) return video.VDERR_FULL;
    const slot = for (&chip.slots) |*one| {
        if (one.state == .free) break one;
    } else return video.VDERR_FULL;
    if (chip.fed_count < chip.fed.len) {
        chip.fed[chip.fed_count] = .{
            .kind = picture.kind,
            .time = picture.time,
            .had_units = picture.units != null,
            .slice_bits = picture.slice_bits,
            .luma = picture.planes[0].?[0],
            .blue = if (picture.planes[1]) |pairs| pairs[0] else 0,
            .red = if (picture.planes[1]) |pairs| pairs[1] else 0,
        };
    }
    chip.fed_count += 1;
    slot.* = .{ .state = .coded, .order = chip.next_order, .time = picture.time };
    chip.next_order += 1;
    if (chip.own_headers) {
        const key = chip.restart or chip.force_key or picture.kind == video.VEPIC_KEY;
        chip.restart = false;
        chip.force_key = false;
        slot.key = key;
        if (key) Chip.append(slot, chip.sets[0..chip.sets_length]);
        const before = slot.length;
        // A start code of three bytes, as a stream may have them.
        Chip.append(slot, if (key) &[_]u8{ 0, 0, 1, 0x65, 0xB8, 0x10 } else &[_]u8{ 0, 0, 0, 1, 0x41, 0x9A, 0x02 });
        slot.coded = slot.length - before;
    } else if (chip.params.codec == video.VDCODEC_AV1) {
        // The units fed, then the frame OBU: its header byte, its size,
        // the rest of the header fed and two bytes of a tile.
        slot.key = picture.kind == video.VEPIC_KEY;
        if (picture.units) |units| Chip.append(slot, units[0..picture.unit_bytes]);
        const before = slot.length;
        const header_bytes = (picture.slice_bits + 7) / 8;
        Chip.append(slot, &[_]u8{ picture.slice.?[0], @intCast(header_bytes - 1 + 2) });
        Chip.append(slot, picture.slice.?[1..header_bytes]);
        Chip.append(slot, &[_]u8{ 0xAB, 0xCD });
        slot.coded = slot.length - before;
    } else {
        slot.key = picture.kind == video.VEPIC_KEY;
        Chip.append(slot, &[_]u8{ 0, 0, 1 });
        const header_bytes = (picture.slice_bits + 7) / 8;
        Chip.append(slot, picture.slice.?[0..header_bytes]);
        Chip.append(slot, &[_]u8{ 0xAB, 0xCD });
        slot.coded = slot.length;
    }
    return video.VDERR_OK;
}

fn fakeReceive(base: *FakeVideo, _: *video.VideoEncoder, packet: *video.VideoEncPacket) callconv(.c) u32 {
    const chip = chipOf(base);
    var oldest: ?usize = null;
    for (chip.slots, 0..) |slot, index| {
        if (slot.state != .coded) continue;
        if (oldest == null or slot.order < chip.slots[oldest.?].order) oldest = index;
    }
    const index = oldest orelse return video.VDERR_NEED_DATA;
    const slot = &chip.slots[index];
    slot.state = .lent;
    packet.* = .{
        .data = &slot.bytes,
        .length = slot.length,
        .coded = slot.coded,
        .flags = if (slot.key) video.VEPKT_KEY else 0,
        .time = slot.time,
        .number = chip.handed,
        .private = @intCast(index + 1),
    };
    chip.handed += 1;
    return video.VDERR_OK;
}

fn fakeRelease(base: *FakeVideo, _: *video.VideoEncoder, packet: *video.VideoEncPacket) callconv(.c) void {
    const chip = chipOf(base);
    if (packet.private == 0 or packet.private > kept_packets) return;
    chip.slots[packet.private - 1].state = .free;
    packet.data = null;
    packet.private = 0;
}

fn fakeEncoderInfo(base: *FakeVideo, _: *video.VideoEncoder, info: *video.VideoEncInfo) callconv(.c) u32 {
    const chip = chipOf(base);
    const params = &chip.params;
    info.* = .{
        .profile = 77,
        .level = 31,
        .coded_width = (params.width + 15) & ~@as(u32, 15),
        .coded_height = (params.height + 15) & ~@as(u32, 15),
        .references = 1,
        .gop = params.gop,
        .largest_packet = 1000,
        .flags = if (chip.own_headers) video.VEINFO_OWN_HEADERS else video.VEINFO_CABAC,
        .init_qp = if (chip.own_headers) 0 else 26,
    };
    // H.265: Main at level 3.1, coding blocks of 8 to 64, transforms of 4
    // to 32, SAO and a QP for each coding unit.
    if (params.codec == video.VDCODEC_H265) {
        info.profile = 1;
        info.level = 93;
        info.coded_width = (params.width + 63) & ~@as(u32, 63);
        info.flags = video.VEINFO_SAO | video.VEINFO_AMP | video.VEINFO_STRONG_SMOOTHING | video.VEINFO_CU_QP_DELTA;
        info.log2_min_cb = 3;
        info.log2_ctb = 6;
        info.log2_min_tb = 2;
        info.log2_max_tb = 5;
        info.depth_inter = 4;
        info.depth_intra = 4;
    }
    // AV1: Main at level 2.0, 64 columns at a time across, a height of
    // 8 more than 16's coded 2 rows taller.
    if (params.codec == video.VDCODEC_AV1) {
        info.profile = 0;
        info.level = 0;
        info.coded_width = (params.width + 63) & ~@as(u32, 63);
        if (params.height % 16 == 8) info.coded_height = params.height + 2;
        info.flags = 0;
        info.init_qp = 0;
    }
    return video.VDERR_OK;
}

fn fakeFlush(base: *FakeVideo, _: *video.VideoEncoder) callconv(.c) void {
    const chip = chipOf(base);
    chip.flushes += 1;
    if (chip.own_headers) chip.restart = true;
}

const fake_vectors = [_]*const anyopaque{
    exec.vec(fakeDecCodecs),
    exec.vec(fakeOpenDecoder),
    exec.vec(fakeCloseDecoder),
    exec.vec(fakeFeedDecoder),
    exec.vec(fakeDecodeFrame),
    exec.vec(fakeReleaseFrame),
    exec.vec(fakeDecoderInfo),
    exec.vec(fakeFlushDecoder),
    exec.vec(fakeEncCodecs),
    exec.vec(fakeOpenEncoder),
    exec.vec(fakeCloseEncoder),
    exec.vec(fakeFeed),
    exec.vec(fakeReceive),
    exec.vec(fakeRelease),
    exec.vec(fakeEncoderInfo),
    exec.vec(fakeFlush),
};

comptime {
    const interface = sdk.interface.video;
    const functions = .{
        .{ fakeDecCodecs, interface.Fn.VideoDecCodecs },
        .{ fakeOpenDecoder, interface.Fn.OpenVideoDecoder },
        .{ fakeCloseDecoder, interface.Fn.CloseVideoDecoder },
        .{ fakeFeedDecoder, interface.Fn.FeedVideoDecoder },
        .{ fakeDecodeFrame, interface.Fn.DecodeVideoFrame },
        .{ fakeReleaseFrame, interface.Fn.ReleaseVideoFrame },
        .{ fakeDecoderInfo, interface.Fn.GetVideoDecoderInfo },
        .{ fakeFlushDecoder, interface.Fn.FlushVideoDecoder },
        .{ fakeEncCodecs, interface.Fn.VideoEncCodecs },
        .{ fakeOpenEncoder, interface.Fn.OpenVideoEncoder },
        .{ fakeCloseEncoder, interface.Fn.CloseVideoEncoder },
        .{ fakeFeed, interface.Fn.FeedVideoEncoder },
        .{ fakeReceive, interface.Fn.ReceiveVideoPacket },
        .{ fakeRelease, interface.Fn.ReleaseVideoPacket },
        .{ fakeEncoderInfo, interface.Fn.GetVideoEncoderInfo },
        .{ fakeFlush, interface.Fn.FlushVideoEncoder },
    };
    for (functions) |pair| {
        if (!exec.libraries.sameSignature(@TypeOf(&pair[0]), pair[1])) @compileError("the fake's functions are not video.resource's");
    }
    if (interface.LVO.FlushVideoEncoder != exec.libraries.lvo(fake_vectors.len - 1)) @compileError("the fake's table is not video.resource's");
}

/// The fake video.resource added, `chip` behind it.
fn addFake(chip: *Chip) !*exec.Library {
    const lib = kexec.MakeLibrary(kexec.SysBase, &fake_vectors, @sizeOf(FakeVideo), null, null) orelse return error.NoMemory;
    const base: *FakeVideo = @fieldParentPtr("lib", lib);
    base.chip = chip;
    lib.node.name = video.VIDEONAME;
    lib.node.type = .resource;
    lib.version = 1;
    lib.revision = 16;
    kexec.AddResource(kexec.SysBase, lib);
    return lib;
}

fn removeResource(lib: *exec.Library) void {
    kexec.RemResource(kexec.SysBase, lib);
    kexec.freeLibraryMemory(kexec.SysBase, lib);
}

/// The parameter sets a chip that writes its own writes, in Annex B: a
/// High profile sequence of `level`, BT.709, and its picture parameter
/// set.
fn writeSets(rig: *Rig, chip: *Chip, level: u8) !void {
    const sys = rig.sysLib();
    const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoParser);
    defer sys.CloseLibrary(vpb.lib());
    const sps: vp.h264.H264Sps = .{
        .valid = true,
        .profile_idc = 100,
        .level_idc = level,
        .log2_max_frame_num = 4,
        .poc_type = 2,
        .max_num_ref_frames = 1,
        .frame_mbs_only = true,
        .direct_8x8_inference = true,
        .width_mbs = 4,
        .height_map_units = 3,
        .vui_present = true,
        .video_signal_present = true,
        .colour_description_present = true,
        .matrix = 1,
        .colour_primaries = 1,
        .transfer = 1,
    };
    const pps: vp.h264.H264Pps = .{ .valid = true, .cabac = true };
    var rbsp: [64]u8 = undefined;
    var units: vp.VideoBits = .{ .buffer = &chip.sets, .size = chip.sets.len };
    var bits: vp.VideoBits = .{ .buffer = &rbsp, .size = rbsp.len };
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Sps(&bits, &sps));
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteNalUnit(&units, vp.VPCODEC_H264, vp.h264.H264_NAL_SPS, 3, &rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE));
    bits = .{ .buffer = &rbsp, .size = rbsp.len };
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Pps(&bits, &pps, &sps));
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteNalUnit(&units, vp.VPCODEC_H264, vp.h264.H264_NAL_PPS, 3, &rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE));
    chip.sets_length = units.bit_pos / 8;
}

// --- pictures and helpers ----------------------------------------------------------

/// A picture of the test's own memory, NV12 or I420: luma of `luma`, Cb
/// of `blue`, Cr of `red`.
const Picture = struct {
    width: u32,
    height: u32,
    planes: []u8,
    layout: u8,

    fn make(width: u32, height: u32, layout: u8, luma: u8, blue: u8, red: u8) !Picture {
        const planes = try allocator.alloc(u8, width * height * 3 / 2);
        const pixels = width * height;
        @memset(planes[0..pixels], luma);
        if (layout == rtg.RTGYUV_NV12) {
            var at = pixels;
            while (at < planes.len) : (at += 2) {
                planes[at] = blue;
                planes[at + 1] = red;
            }
        } else {
            @memset(planes[pixels..][0 .. pixels / 4], blue);
            @memset(planes[pixels + pixels / 4 ..], red);
        }
        return .{ .width = width, .height = height, .planes = planes, .layout = layout };
    }

    fn free(picture: *Picture) void {
        allocator.free(picture.planes);
    }

    fn frame(picture: *const Picture, time: i64) vc.VideoFrame {
        const pixels = picture.width * picture.height;
        const paired = picture.layout == rtg.RTGYUV_NV12;
        return .{
            .picture = .{
                .y = picture.planes.ptr,
                .cb = picture.planes[pixels..].ptr,
                .cr = if (paired) null else picture.planes[pixels + pixels / 4 ..].ptr,
                .y_pitch = picture.width,
                .c_pitch = if (paired) picture.width else picture.width / 2,
                .layout = picture.layout,
            },
            .width = picture.width,
            .height = picture.height,
            .time = time,
        };
    }
};

/// chip.vcodec opened as videocodec.library opens it.
fn openModule(rig: *Rig) !*VCodecBase {
    return @ptrCast(rig.sysLib().OpenLibrary(chip_init.LIBRARY_NAME, 1) orelse return error.NoModule);
}

/// A film of `count` frames written through videocodec.library's
/// writer: which module wrote it, and what it counted.
fn writeFilm(rig: *Rig, name: [*:0]const u8, width: u32, height: u32, count: u32) !vc.VideoWriterInfo {
    return writeFilmIn(rig, name, width, height, count, 0);
}

/// The same, asked for `profile` (0: the module's choice).
fn writeFilmIn(rig: *Rig, name: [*:0]const u8, width: u32, height: u32, count: u32, profile: u32) !vc.VideoWriterInfo {
    const vcb = rig.vcb;
    var err: i32 = 0;
    const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr(name) },
        .{ .tag = vc.VCA_Width, .data = width },
        .{ .tag = vc.VCA_Height, .data = height },
        .{ .tag = vc.VCA_QP, .data = 30 },
        .{ .tag = vc.VCA_KeyInterval, .data = 3 },
        .{ .tag = vc.VCA_Profile, .data = profile },
        .{},
    }, &err) orelse {
        std.debug.print("OpenVideoWriter: {s}\n", .{vcb.VideoErrorText(err)});
        return error.NoWriter;
    };
    var picture = try Picture.make(width, height, rtg.RTGYUV_I420, 90, 100, 150);
    defer picture.free();
    for (0..count) |_| {
        const frame = picture.frame(0);
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoFrame(film, &frame));
    }
    var info: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(film, &info);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));
    return info;
}

/// The units of a packet, each after its length in four bytes.
fn unitsOf(packet: *const media.MediaPacket) h264sets.nal.Sized {
    return .{ .data = packet.data.?[0..packet.size], .length_size = 4 };
}

/// The brightness of `picture` made one of two scenes, `which` 0 or 1:
/// waves unlike the other's, moved `shift` samples right.
fn paint(picture: *Picture, which: u32, shift: u32) void {
    for (0..picture.height) |row| {
        for (0..picture.width) |column| {
            const across = @as(f64, @floatFromInt(column)) - @as(f64, @floatFromInt(shift));
            const down: f64 = @floatFromInt(row);
            const wave = if (which == 0)
                50 * @cos(across / 23) + 14 * @sin(across / 6 * 1.3) + 10 * @sin(down / 6 * 0.9 + across / 6 * 0.4)
            else
                -50 * @cos(down / 19 + across / 31) + 16 * @sin(across / 6 * 0.5 + down / 6 * 1.7) * @cos(down / 6 * 0.8);
            picture.planes[row * picture.width + column] = @intFromFloat(@round(128 + wave));
        }
    }
}

/// What the parser read of a film's pictures: each one's frame_num and
/// whether it is an IDR picture, in the order coded, and how many it
/// found missing.
const Seen = struct {
    frame_nums: [16]u32 = undefined,
    idr: [16]bool = undefined,
    count: u32 = 0,
    missing: u32 = 0,

    fn parse(seen: *Seen, vpb: *VideoParseBase, parser: *vp.VideoParser, packet: *const media.MediaPacket) !void {
        const given: vp.VideoPacket = .{ .data = packet.data, .bytes = packet.size, .flags = vp.VPPKT_ACCESS_UNIT, .time = packet.pts };
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &given));
        var event: vp.VideoEvent = .{};
        while (true) {
            const next = vpb.NextVideoEvent(parser, &event);
            if (next == vp.VPERR_NEED_DATA) break;
            try testing.expectEqual(vp.VPERR_OK, next);
            switch (event.kind) {
                vp.VPEV_PICTURE => {
                    const picture = event.picture.?;
                    seen.frame_nums[seen.count] = picture.frame_num;
                    seen.idr[seen.count] = picture.idr;
                    seen.count += 1;
                },
                vp.VPEV_MISSING => seen.missing += 1,
                vp.VPEV_FREE => vpb.ReleaseVideoSlot(parser, event.slot),
                else => {},
            }
        }
    }
};

const small: vcodec.VEncParams = .{ .codec = vc.VCODEC_H264, .width = 64, .height = 48, .qp = 26, .key_interval = 3 };

// --- the tests ---------------------------------------------------------------------

test "chip.vcodec encodes nothing without video.resource, nor where its chip has no encoder: the writer takes h264.vcodec" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());
    try testing.expectEqual(@as(u32, 13), vb.lib().revision);

    // No video.resource.
    var err: i32 = 0;
    try testing.expectEqual(@as(?*vcodec.VCodecEncoder, null), vb.OpenVEncoder(&small, &err));
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
    var written = try writeFilm(&rig, "WORK:none.mp4", 64, 48, 4);
    try testing.expectEqualStrings(h264_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
    try testing.expectEqual(vcodec.VCMOD_SOFTWARE, written.kind);
    try testing.expectEqual(@as(u32, 4), written.packets);

    // The ROM's, built for the host: its chip has no encoder.
    const made = kexec.InitResident(kexec.SysBase, &host.video.video_resource_tag, null) orelse return error.NoResource;
    const resource: *exec.Library = @ptrCast(@alignCast(made));
    defer removeResource(resource);
    try testing.expectEqual(@as(?*vcodec.VCodecEncoder, null), vb.OpenVEncoder(&small, &err));
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
    written = try writeFilm(&rig, "WORK:rom.mp4", 64, 48, 4);
    try testing.expectEqualStrings(h264_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
}

test "chip.vcodec over a chip whose headers it writes: the sets from what the chip says, a slice header a picture, NV12 and I420, units after their lengths, the end" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = false };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    // Settings the chip is not given.
    var err: i32 = 0;
    var refused = small;
    refused.qp = 52;
    try testing.expectEqual(@as(?*vcodec.VCodecEncoder, null), vb.OpenVEncoder(&refused, &err));
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    refused = small;
    refused.codec = vc.VCODEC_H265;
    try testing.expectEqual(@as(?*vcodec.VCodecEncoder, null), vb.OpenVEncoder(&refused, &err));
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
    try testing.expectEqual(@as(u32, 0), chip.opened);

    const encoder = vb.OpenVEncoder(&small, &err) orelse return error.NoEncoder;
    errdefer vb.CloseVEncoder(encoder);
    try testing.expectEqual(vc.VCERR_OK, err);
    try testing.expectEqual(@as(u32, video.VEFMT_NV12), chip.params.format);
    try testing.expectEqual(video.VERC_CQP, chip.params.rate_control);
    try testing.expectEqual(@as(u32, 26), chip.params.qp_i);
    try testing.expectEqual(@as(u32, 26), chip.params.qp_p);
    try testing.expectEqual(@as(u32, 3), chip.params.gop);
    try testing.expectEqual(@as(u32, vcodec.VENC_PRESET_MEDIUM), chip.params.preset);
    // Nothing fed at the open: the headers are written here.
    try testing.expectEqual(@as(u32, 0), chip.fed_count);

    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    try testing.expectEqual(@as(u32, 77), info.profile);
    try testing.expectEqual(@as(u32, 31), info.level);
    try testing.expectEqual(@as(u32, 0), info.delay);
    // 48 rows: BT.601's.
    try testing.expectEqual(@as(u8, 6), info.matrix);
    try testing.expectEqual(@as(u8, 1), info.range);
    try testing.expect(info.max_packet >= 1000);
    // The avcC: the sequence of the size, cropped back, and CABAC.
    const config = try h264sets.nal.AvcConfig.parse(info.config.?[0..info.config_size]);
    try testing.expectEqual(@as(u8, 4), config.length_size);
    try testing.expectEqual(@as(u8, 77), info.config.?[1]);
    try testing.expectEqual(@as(u8, 31), info.config.?[3]);
    var sets: h264sets.nal.AvcConfig.Units = .{ .data = config.data };
    const sps_unit = (try sets.next()).?;
    const pps_unit = (try sets.next()).?;
    var rbsp: [256]u8 = undefined;
    var bits = h264sets.bits.Bits.init(rbsp[0..h264sets.nal.unescape(sps_unit[1..], &rbsp)]);
    var sps: vp.h264.H264Sps = .{};
    _ = try h264sets.params.parseSps(&bits, &sps, .{});
    try testing.expectEqual(@as(u32, 64), sps.croppedWidth());
    try testing.expectEqual(@as(u32, 48), sps.croppedHeight());
    try testing.expectEqual(@as(u8, 2), sps.poc_type);
    try testing.expectEqual(@as(u32, 2), sps.time_scale / sps.num_units_in_tick / 25);
    try testing.expectEqual(@as(u8, 8), pps_unit[0] & 0x1F);

    var paired = try Picture.make(64, 48, rtg.RTGYUV_NV12, 50, 60, 70);
    defer paired.free();
    var planar = try Picture.make(64, 48, rtg.RTGYUV_I420, 80, 90, 100);
    defer planar.free();
    for (0..5) |number| {
        const picture = if (number % 2 == 0) &paired else &planar;
        const frame = picture.frame(@as(i64, @intCast(number)) * 40_000);
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &frame));
        const fed = chip.fed[number];
        const key = number % 3 == 0;
        try testing.expectEqual(if (key) video.VEPIC_KEY else video.VEPIC_NOT_KEY, fed.kind);
        try testing.expect(!fed.had_units);
        try testing.expect(fed.slice_bits > 8);
        // I420's chroma woven into pairs.
        try testing.expectEqual(picture.planes[0], fed.luma);
        try testing.expectEqual(@as(u8, if (number % 2 == 0) 60 else 90), fed.blue);
        try testing.expectEqual(@as(u8, if (number % 2 == 0) 70 else 100), fed.red);

        var packet: media.MediaPacket = .{};
        try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
        try testing.expectEqual(key, packet.flags & media.MPKT_KEY != 0);
        try testing.expectEqual(frame.time, packet.pts);
        try testing.expectEqual(frame.time, packet.dts);
        try testing.expectEqual(@as(u32, 40_000), packet.duration);
        try testing.expectEqual(@as(u32, @intCast(number)), packet.index);
        // One unit, after its length: the slice NAL unit fed, and what the
        // chip coded after it.
        var units = unitsOf(&packet);
        const unit = (try units.next()).?;
        try testing.expectEqual(@as(?[]const u8, null), try units.next());
        try testing.expectEqual(@as(u8, if (key) 0x65 else 0x41), unit[0]);
        try testing.expectEqual(@as(usize, (fed.slice_bits + 7) / 8 + 2), unit.len);
        try testing.expectEqualSlices(u8, &.{ 0xAB, 0xCD }, unit[unit.len - 2 ..]);
        try testing.expectEqual(vc.VCERR_NEED_DATA, vb.ReceiveVEncoderPacket(encoder, &packet));
    }

    // A frame of another size, or of ten bits: refused, the film goes on.
    var wide = try Picture.make(80, 48, rtg.RTGYUV_NV12, 50, 60, 70);
    defer wide.free();
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderFrame(encoder, &wide.frame(200_000)));
    var deep = paired.frame(200_000);
    deep.picture.depth = 10;
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderFrame(encoder, &deep));

    // The chip full: the frame is sent again once a packet is taken.
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &paired.frame(200_000)));
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &paired.frame(240_000)));
    try testing.expectEqual(vc.VCERR_FULL, vb.SendVEncoderFrame(encoder, &paired.frame(280_000)));
    try testing.expectEqual(@as(u32, 7), chip.fed_count);
    var packet: media.MediaPacket = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try testing.expectEqual(@as(i64, 200_000), packet.pts);
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &paired.frame(280_000)));
    // The frame sent again is the eighth picture fed: a P picture.
    try testing.expectEqual(video.VEPIC_KEY, chip.fed[6].kind);
    try testing.expectEqual(video.VEPIC_NOT_KEY, chip.fed[7].kind);

    // The end: the chip's stream ended, its packets out, then no more.
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, null));
    try testing.expectEqual(@as(u32, 1), chip.flushes);
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try testing.expectEqual(@as(i64, 240_000), packet.pts);
    try testing.expectEqual(media.MPKT_KEY, packet.flags);
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try testing.expectEqual(@as(i64, 280_000), packet.pts);
    try testing.expectEqual(@as(u32, 0), packet.flags);
    try testing.expectEqual(vc.VCERR_END, vb.ReceiveVEncoderPacket(encoder, &packet));
    try testing.expectEqual(vc.VCERR_END, vb.SendVEncoderFrame(encoder, &paired.frame(320_000)));
    vb.CloseVEncoder(encoder);
    try testing.expectEqual(@as(u32, 1), chip.closed);
}

test "chip.vcodec over a chip that writes its own headers: the sets taken at the open, left out of the packets that repeat them, kept in those that do not" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = true };
    try writeSets(&rig, &chip, 40);
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_H264, .width = 64, .height = 48, .rate_control = vcodec.VENC_RATE_AVERAGE, .bit_rate = 400_000, .preset = vcodec.VENC_PRESET_FASTEST };
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    try testing.expectEqual(video.VERC_ABR, chip.params.rate_control);
    try testing.expectEqual(@as(u32, 400_000), chip.params.bit_rate);
    try testing.expectEqual(@as(u32, video.VEPRESET_SPEED), chip.params.preset);
    // Ten seconds' worth between key pictures.
    try testing.expectEqual(@as(u32, 250), chip.params.gop);
    // A black key picture fed at the open, the stream ended, its packet
    // given back.
    try testing.expectEqual(@as(u32, 1), chip.fed_count);
    try testing.expectEqual(video.VEPIC_KEY, chip.fed[0].kind);
    try testing.expectEqual(@as(u8, 16), chip.fed[0].luma);
    try testing.expectEqual(@as(u8, 128), chip.fed[0].blue);
    try testing.expectEqual(@as(u32, 1), chip.flushes);
    for (chip.slots) |slot| try testing.expect(slot.state == .free);

    // What the chip's sets say.
    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    try testing.expectEqual(@as(u32, 100), info.profile);
    try testing.expectEqual(@as(u32, 40), info.level);
    try testing.expectEqual(@as(u8, 1), info.matrix);
    try testing.expectEqual(@as(u8, 1), info.primaries);
    try testing.expectEqual(@as(u8, 1), info.transfer);
    try testing.expectEqual(@as(u8, 1), info.range);
    try testing.expect(info.max_packet >= 1000 + chip.sets_length);
    const config = try h264sets.nal.AvcConfig.parse(info.config.?[0..info.config_size]);
    var sets: h264sets.nal.AvcConfig.Units = .{ .data = config.data };
    var annexb: h264sets.nal.AnnexB = .{ .data = chip.sets[0..chip.sets_length] };
    try testing.expectEqualSlices(u8, annexb.next().?, (try sets.next()).?);
    try testing.expectEqualSlices(u8, annexb.next().?, (try sets.next()).?);

    var picture = try Picture.make(64, 48, rtg.RTGYUV_NV12, 50, 60, 70);
    defer picture.free();
    var packet: media.MediaPacket = .{};
    // The first frame starts the stream again: a key picture, its sets
    // the avcC's and so left out.
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(0)));
    try testing.expectEqual(video.VEPIC_KEY, chip.fed[1].kind);
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try testing.expectEqual(media.MPKT_KEY, packet.flags);
    try testing.expectEqual(@as(u32, 0), packet.index);
    var units = unitsOf(&packet);
    try testing.expectEqualSlices(u8, &.{ 0x65, 0xB8, 0x10 }, (try units.next()).?);
    try testing.expectEqual(@as(?[]const u8, null), try units.next());

    // The next the chip decides.
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(40_000)));
    try testing.expectEqual(video.VEPIC_AUTO, chip.fed[2].kind);
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try testing.expectEqual(@as(u32, 0), packet.flags);
    units = unitsOf(&packet);
    try testing.expectEqualSlices(u8, &.{ 0x41, 0x9A, 0x02 }, (try units.next()).?);

    // A key picture whose sequence is not the avcC's: it stays, in front;
    // the picture parameter set, the same, is left out.
    try writeSets(&rig, &chip, 41);
    chip.force_key = true;
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(80_000)));
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try testing.expectEqual(media.MPKT_KEY, packet.flags);
    units = unitsOf(&packet);
    annexb = .{ .data = chip.sets[0..chip.sets_length] };
    try testing.expectEqualSlices(u8, annexb.next().?, (try units.next()).?);
    try testing.expectEqualSlices(u8, &.{ 0x65, 0xB8, 0x10 }, (try units.next()).?);
    try testing.expectEqual(@as(?[]const u8, null), try units.next());

    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, null));
    try testing.expectEqual(@as(u32, 2), chip.flushes);
    try testing.expectEqual(vc.VCERR_END, vb.ReceiveVEncoderPacket(encoder, &packet));
}

test "the writer takes the chip's encoder first, and h264.vcodec for a film the chip refuses" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    var chip: Chip = .{ .own_headers = false };
    const fake = try addFake(&chip);
    defer removeResource(fake);

    var written = try writeFilm(&rig, "WORK:chip.mp4", 64, 48, 5);
    try testing.expectEqualStrings(chip_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
    try testing.expectEqual(vcodec.VCMOD_CHIP, written.kind);
    try testing.expectEqual(@as(u32, chip_init.LIBRARY_REVISION), written.revision);
    try testing.expectEqual(@as(u32, 77), written.profile);
    try testing.expectEqual(@as(u32, 5), written.frames);
    try testing.expectEqual(@as(u32, 5), written.packets);
    try testing.expectEqual(@as(u32, 2), written.keys);
    try testing.expectEqual(@as(u32, 1), chip.closed);
    try testing.expectEqual(@as(u32, 1), chip.flushes);

    // A profile the chip does not code - the VideoCore's Baseline: the
    // software's, in that profile.
    chip.refused_profile = 66;
    written = try writeFilmIn(&rig, "WORK:baseline.mp4", 64, 48, 2, 66);
    try testing.expectEqualStrings(h264_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
    try testing.expectEqual(@as(u32, 66), written.profile);
    try testing.expectEqual(@as(u32, 1), chip.opened);
    chip.refused_profile = 0;

    // Wider than the chip takes: the software's.
    chip.most_width = 32;
    written = try writeFilm(&rig, "WORK:wide.mp4", 64, 48, 2);
    try testing.expectEqualStrings(h264_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
    try testing.expectEqual(@as(u32, 1), chip.opened);
}

test "chip.vcodec writes H.265's headers from what the chip says: the hvcC, a slice segment header a picture, which the parser reads" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = false, .codecs = video.VDCODEC_H264 | video.VDCODEC_H265 };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    var params = small;
    params.codec = vc.VCODEC_H265;
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    try testing.expectEqual(video.VDCODEC_H265, chip.params.codec);
    try testing.expectEqual(@as(u32, 26), chip.params.qp_i);

    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    try testing.expectEqual(@as(u32, 1), info.profile);
    try testing.expectEqual(@as(u32, 93), info.level);
    // An hvcC: version 1, Main, the level, lengths of four bytes, an array
    // each of the VPS, the SPS and the PPS.
    const config = info.config.?[0..info.config_size];
    try testing.expectEqual(@as(u8, 1), config[0]);
    try testing.expectEqual(@as(u8, 1), config[1] & 0x1F);
    try testing.expectEqual(@as(u8, 93), config[12]);
    try testing.expectEqual(@as(u8, 3), config[21] & 3);
    try testing.expectEqual(@as(u8, 3), config[22]);

    const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoParser);
    defer sys.CloseLibrary(vpb.lib());
    const parser = vpb.OpenVideoParser(vp.VPCODEC_HEVC, config.ptr, @intCast(config.len), null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);

    var picture = try Picture.make(64, 48, rtg.RTGYUV_NV12, 50, 60, 70);
    defer picture.free();
    var sequence: ?vp.VideoSequence = null;
    var slices: u32 = 0;
    for (0..5) |number| {
        const frame = picture.frame(@as(i64, @intCast(number)) * 40_000);
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &frame));
        const key = number % 3 == 0;
        try testing.expectEqual(if (key) video.VEPIC_KEY else video.VEPIC_NOT_KEY, chip.fed[number].kind);
        var packet: media.MediaPacket = .{};
        try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
        try testing.expectEqual(key, packet.flags & media.MPKT_KEY != 0);
        // One unit after its length: an IDR picture's (IDR_N_LP) or a
        // TRAIL_R picture's, the slice segment header fed and what the
        // chip coded after it.
        var units = unitsOf(&packet);
        const unit = (try units.next()).?;
        try testing.expectEqual(@as(?[]const u8, null), try units.next());
        const nal_type: u32 = unit[0] >> 1;
        try testing.expectEqual(if (key) vp.hevc.HEVC_NAL_IDR_N_LP else vp.hevc.HEVC_NAL_TRAIL_R, nal_type);
        try testing.expectEqual(@as(usize, chip.fed[number].slice_bits / 8 + 2), unit.len);
        try testing.expectEqual(@as(u32, 0), chip.fed[number].slice_bits % 8);

        const given: vp.VideoPacket = .{ .data = packet.data, .bytes = packet.size, .flags = vp.VPPKT_ACCESS_UNIT, .time = packet.pts };
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &given));
        var event: vp.VideoEvent = .{};
        while (true) {
            const next = vpb.NextVideoEvent(parser, &event);
            if (next == vp.VPERR_NEED_DATA) break;
            try testing.expectEqual(vp.VPERR_OK, next);
            switch (event.kind) {
                vp.VPEV_SEQUENCE => sequence = event.sequence.?.*,
                vp.VPEV_SLICE => slices += 1,
                vp.VPEV_FREE => vpb.ReleaseVideoSlot(parser, event.slot),
                else => {},
            }
        }
    }
    const seen = sequence orelse return error.NoSequence;
    try testing.expectEqual(@as(u32, 64), seen.width);
    try testing.expectEqual(@as(u32, 48), seen.height);
    try testing.expectEqual(@as(u32, 5), slices);
}

test "chip.vcodec writes AV1's headers from what the chip says: the av1C, the sequence header before each key frame, a frame header a frame, which the parser reads" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = false, .codecs = video.VDCODEC_AV1 };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    // 64 x 40, which the chip codes as 64 x 42; QP 26 is qindex 94.
    var params = small;
    params.codec = vc.VCODEC_AV1;
    params.height = 40;
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    try testing.expectEqual(video.VDCODEC_AV1, chip.params.codec);
    try testing.expectEqual(@as(u32, 94), chip.params.qp_i);

    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    try testing.expectEqual(@as(u32, 0), info.profile);
    try testing.expectEqual(@as(u32, 0), info.level);
    // An av1C: its marker and version, Main at the level, 4:2:0; then the
    // sequence header OBU with its size.
    const config = info.config.?[0..info.config_size];
    try testing.expectEqual(@as(u8, 0x81), config[0]);
    try testing.expectEqual(@as(u8, 0), config[1]);
    try testing.expectEqual(@as(u8, 0x0C), config[2] & 0x0C);
    try testing.expectEqual(@as(u8, 0x0A), config[4]);
    const sequence_obu = config[4..];

    const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoParser);
    defer sys.CloseLibrary(vpb.lib());
    const parser = vpb.OpenVideoParser(vp.VPCODEC_AV1, config.ptr, @intCast(config.len), null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);

    var picture = try Picture.make(64, 40, rtg.RTGYUV_NV12, 50, 60, 70);
    defer picture.free();
    var sequence: ?vp.VideoSequence = null;
    var pictures: u32 = 0;
    var tiles: u32 = 0;
    for (0..5) |number| {
        const frame = picture.frame(@as(i64, @intCast(number)) * 40_000);
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &frame));
        const key = number % 3 == 0;
        try testing.expectEqual(if (key) video.VEPIC_KEY else video.VEPIC_NOT_KEY, chip.fed[number].kind);
        try testing.expectEqual(key, chip.fed[number].had_units);
        var packet: media.MediaPacket = .{};
        try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
        try testing.expectEqual(key, packet.flags & media.MPKT_KEY != 0);
        // The OBUs as the chip wrote them: a key frame's after the
        // sequence header, the av1C's.
        const data = packet.data.?[0..packet.size];
        const frame_at: usize = if (key) sequence_obu.len else 0;
        if (key) try testing.expectEqualSlices(u8, sequence_obu, data[0..frame_at]);
        try testing.expectEqual(@as(u8, 0x32), data[frame_at]);
        try testing.expectEqual(@as(usize, frame_at + 2 + data[frame_at + 1]), data.len);

        const given: vp.VideoPacket = .{ .data = packet.data, .bytes = packet.size, .flags = vp.VPPKT_ACCESS_UNIT, .time = packet.pts };
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &given));
        var event: vp.VideoEvent = .{};
        while (true) {
            const next = vpb.NextVideoEvent(parser, &event);
            if (next == vp.VPERR_NEED_DATA) break;
            try testing.expectEqual(vp.VPERR_OK, next);
            switch (event.kind) {
                vp.VPEV_SEQUENCE => sequence = event.sequence.?.*,
                vp.VPEV_PICTURE => {
                    // A key frame into every slot, an inter frame from
                    // slot 0 into it with its CDFs, shown at 64 x 40.
                    const header = event.picture.?.av1.?;
                    pictures += 1;
                    try testing.expectEqual(if (key) vp.av1.KEY_FRAME else vp.av1.INTER_FRAME, header.frame_type);
                    try testing.expect(header.show_frame);
                    try testing.expectEqual(@as(u8, if (key) 0xFF else 0x01), header.refresh_frame_flags);
                    try testing.expectEqual(if (key) vp.av1.PRIMARY_REF_NONE else 0, header.primary_ref_frame);
                    try testing.expect(!header.disable_frame_end_update_cdf);
                    try testing.expectEqual(@as(u32, 42), header.frame_height);
                    try testing.expectEqual(@as(u32, 64), header.render_width);
                    try testing.expectEqual(@as(u32, 40), header.render_height);
                },
                vp.VPEV_SLICE => tiles += 1,
                vp.VPEV_FREE => vpb.ReleaseVideoSlot(parser, event.slot),
                else => {},
            }
        }
    }
    const seen = sequence orelse return error.NoSequence;
    try testing.expectEqual(@as(u32, 64), seen.width);
    try testing.expectEqual(@as(u32, 42), seen.height);
    try testing.expectEqual(params.rate_num, seen.rate_num);
    try testing.expectEqual(params.rate_den, seen.rate_den);
    // The sequence: CDEF, without order hints or the tools the chip does
    // not code.
    const av1_seq = seen.av1.?;
    try testing.expect(av1_seq.enable_cdef and !av1_seq.enable_order_hint and !av1_seq.enable_intra_edge_filter);
    try testing.expect(!av1_seq.use_128x128_superblock and !av1_seq.enable_filter_intra and !av1_seq.enable_restoration);
    try testing.expectEqual(@as(u32, 5), pictures);
    try testing.expectEqual(@as(u32, 5), tiles);
}

test "chip.vcodec codes a scene cut as a key picture and counts the key interval from it; a cut the chip had no room for is one when sent again" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = false };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    var params = small;
    params.width = 256;
    params.height = 192;
    params.key_interval = 4;
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoParser);
    defer sys.CloseLibrary(vpb.lib());
    const parser = vpb.OpenVideoParser(vp.VPCODEC_H264, info.config, info.config_size, null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);

    var picture = try Picture.make(256, 192, rtg.RTGYUV_NV12, 0, 128, 128);
    defer picture.free();
    var seen: Seen = .{};
    var packet: media.MediaPacket = .{};
    // The scene and how far it moved, picture by picture: the first a key
    // picture, the cut at 3 one, and the next four after it, at 7 - not
    // at 4 and 8, the interval counted from the first.
    const shots = [_][2]u32{ .{ 0, 0 }, .{ 0, 1 }, .{ 0, 2 }, .{ 1, 0 }, .{ 1, 1 }, .{ 1, 2 }, .{ 1, 3 }, .{ 1, 4 } };
    for (shots, 0..) |shot, number| {
        paint(&picture, shot[0], shot[1]);
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(@as(i64, @intCast(number)) * 40_000)));
        const key = number == 0 or number == 3 or number == 7;
        try testing.expectEqual(if (key) video.VEPIC_KEY else video.VEPIC_NOT_KEY, chip.fed[number].kind);
        try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
        try testing.expectEqual(key, packet.flags & media.MPKT_KEY != 0);
        try seen.parse(vpb, parser, &packet);
    }

    // The chip full when the scene changes: the cut is measured again
    // against the same picture once it has room, and is a key picture.
    paint(&picture, 1, 5);
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(320_000)));
    paint(&picture, 1, 6);
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(360_000)));
    paint(&picture, 0, 0);
    try testing.expectEqual(vc.VCERR_FULL, vb.SendVEncoderFrame(encoder, &picture.frame(400_000)));
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try seen.parse(vpb, parser, &packet);
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(400_000)));
    try testing.expectEqual(@as(u32, 11), chip.fed_count);
    try testing.expectEqual(video.VEPIC_NOT_KEY, chip.fed[8].kind);
    try testing.expectEqual(video.VEPIC_NOT_KEY, chip.fed[9].kind);
    try testing.expectEqual(video.VEPIC_KEY, chip.fed[10].kind);
    paint(&picture, 0, 1);
    try testing.expectEqual(vc.VCERR_FULL, vb.SendVEncoderFrame(encoder, &picture.frame(440_000)));
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    try seen.parse(vpb, parser, &packet);
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(440_000)));
    try testing.expectEqual(video.VEPIC_NOT_KEY, chip.fed[11].kind);
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, null));
    while (vb.ReceiveVEncoderPacket(encoder, &packet) == vc.VCERR_OK) try seen.parse(vpb, parser, &packet);

    // Each picture's frame_num counted from the key picture before it,
    // which is an IDR picture: none missing.
    try testing.expectEqual(@as(u32, 12), seen.count);
    try testing.expectEqualSlices(u32, &.{ 0, 1, 2, 0, 1, 2, 3, 0, 1, 2, 0, 1 }, seen.frame_nums[0..12]);
    try testing.expectEqualSlices(bool, &.{ true, false, false, true, false, false, false, true, false, false, true, false }, seen.idr[0..12]);
    try testing.expectEqual(@as(u32, 0), seen.missing);
}

test "chip.vcodec over a chip that writes its own headers asks it for a key picture where the scene changes, and leaves the others to it" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = true };
    try writeSets(&rig, &chip, 40);
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    var params = small;
    params.width = 256;
    params.height = 192;
    params.key_interval = 4;
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    // The chip's period, and the black key picture fed at the open.
    try testing.expectEqual(@as(u32, 4), chip.params.gop);
    try testing.expectEqual(@as(u32, 1), chip.fed_count);

    var picture = try Picture.make(256, 192, rtg.RTGYUV_NV12, 0, 128, 128);
    defer picture.free();
    var packet: media.MediaPacket = .{};
    // The first picture starts the stream again; the cut at 3 is asked
    // for; the rest, the period's key picture among them, the chip
    // decides.
    const shots = [_][2]u32{ .{ 0, 0 }, .{ 0, 1 }, .{ 0, 2 }, .{ 1, 0 }, .{ 1, 1 }, .{ 1, 2 }, .{ 1, 3 }, .{ 1, 4 }, .{ 1, 5 } };
    for (shots, 0..) |shot, number| {
        paint(&picture, shot[0], shot[1]);
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(@as(i64, @intCast(number)) * 40_000)));
        const key = number == 0 or number == 3;
        try testing.expectEqual(if (key) video.VEPIC_KEY else video.VEPIC_AUTO, chip.fed[1 + number].kind);
        try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
        try testing.expectEqual(key, packet.flags & media.MPKT_KEY != 0);
    }
}

test "chip.vcodec: a film whose scene does not change, moving or flat, has its key pictures every key interval, and no other" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = false, .codecs = video.VDCODEC_H264 | video.VDCODEC_H265 | video.VDCODEC_AV1 };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    var picture = try Picture.make(256, 192, rtg.RTGYUV_NV12, 0, 128, 128);
    defer picture.free();
    for ([_]u32{ vc.VCODEC_H264, vc.VCODEC_H265, vc.VCODEC_AV1 }) |codec| {
        var params = small;
        params.codec = codec;
        params.width = 256;
        params.height = 192;
        var err: i32 = 0;
        const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
        defer vb.CloseVEncoder(encoder);
        chip.fed_count = 0;
        var packet: media.MediaPacket = .{};
        for (0..11) |number| {
            // A scene moving a sample a picture, then a flat one.
            if (number < 8) paint(&picture, 0, @intCast(number)) else @memset(picture.planes[0 .. 256 * 192], 90);
            try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &picture.frame(@as(i64, @intCast(number)) * 40_000)));
            const key = number % 3 == 0;
            try testing.expectEqual(if (key) video.VEPIC_KEY else video.VEPIC_NOT_KEY, chip.fed[number].kind);
            try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
            try testing.expectEqual(key, packet.flags & media.MPKT_KEY != 0);
        }
    }
}

/// One packet taken from `encoder`, its picture's kind: whether it is a
/// key picture.
fn takeKey(vb: *VCodecBase, encoder: *vcodec.VCodecEncoder) !bool {
    var packet: media.MediaPacket = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
    return packet.flags & media.MPKT_KEY != 0;
}

test "chip.vcodec feeds pictures of RGB as they are where its chip converts them as the stream says - BT.709 - and NV12 where not" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = false, .rgb_formats = 1 << video.VEFMT_BGRA32 };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    var pixels: [64 * 48 * 4]u8 = undefined;
    for (&pixels, 0..) |*byte, index| byte.* = @truncate(index * 7 + 0x33);
    const surface: rtg.Surface = .{ .pixels = &pixels, .width = 64, .height = 48, .pitch = 64 * 4, .format = .bgra32 };
    var params = small;
    params.flags = vcodec.VENCF_PICTURES;
    params.picture_format = @intFromEnum(rtg.PixelFormat.bgra32);
    params.matrix = 1;
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    try testing.expectEqual(@as(u32, video.VEFMT_BGRA32), chip.params.format);
    try testing.expectEqual(@as(u32, 0), chip.params.flags & video.VEF_FULL_RANGE);
    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    try testing.expectEqual(@as(u8, 1), info.matrix);
    try testing.expectEqual(@as(u8, 1), info.range);
    try testing.expectEqual(@as(u8, 1), info.pictures);
    // The pixels fed as they are: the chip's plane is the surface.
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderPicture(encoder, &surface, 0));
    try testing.expectEqual(@as(u8, 0x33), chip.fed[0].luma);
    try testing.expectEqual(video.VEPIC_KEY, chip.fed[0].kind);
    try testing.expect(try takeKey(vb, encoder));
    // Frames of NV12, a surface of another format or size: refused, the
    // film goes on.
    var paired = try Picture.make(64, 48, rtg.RTGYUV_NV12, 50, 60, 70);
    defer paired.free();
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderFrame(encoder, &paired.frame(40_000)));
    var other = surface;
    other.format = .rgba32;
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderPicture(encoder, &other, 40_000));
    other = surface;
    other.width = 32;
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderPicture(encoder, &other, 40_000));
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderPicture(encoder, &surface, 40_000));
    try testing.expect(!try takeKey(vb, encoder));
    try testing.expectEqual(@as(u32, 2), chip.fed_count);
    vb.CloseVEncoder(encoder);

    // The whole byte's range: the chip told so.
    params.range = 2;
    var opened = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    try testing.expectEqual(@as(u32, video.VEFMT_BGRA32), chip.params.format);
    try testing.expect(chip.params.flags & video.VEF_FULL_RANGE != 0);
    vb.CloseVEncoder(opened);

    // BT.601 - 48 rows, no matrix said -, a format the chip does not
    // take, or no pictures said: NV12, and the pictures are refused for
    // the writer to convert.
    const cases = [_]struct { matrix: u8, format: rtg.PixelFormat, flags: u32 }{
        .{ .matrix = 2, .format = .bgra32, .flags = vcodec.VENCF_PICTURES },
        .{ .matrix = 1, .format = .rgba32, .flags = vcodec.VENCF_PICTURES },
        .{ .matrix = 1, .format = .bgra32, .flags = 0 },
    };
    for (cases) |case| {
        params.range = 0;
        params.matrix = case.matrix;
        params.picture_format = @intFromEnum(case.format);
        params.flags = case.flags;
        opened = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
        try testing.expectEqual(@as(u32, video.VEFMT_NV12), chip.params.format);
        try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(opened, &info));
        try testing.expectEqual(@as(u8, 0), info.pictures);
        var given = surface;
        given.format = case.format;
        try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderPicture(opened, &given, 0));
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(opened, &paired.frame(0)));
        try testing.expect(try takeKey(vb, opened));
        vb.CloseVEncoder(opened);
    }
}

test "chip.vcodec under frame times: a key picture once the interval's time has passed, however few pictures came, and the sequence says no fixed rate" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    var chip: Chip = .{ .own_headers = false };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vb = try openModule(&rig);
    defer sys.CloseLibrary(vb.lib());

    // Three pictures at 25 a second between key pictures: 120 ms.
    var params = small;
    params.flags = vcodec.VENCF_FRAME_TIMES;
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    const config = try h264sets.nal.AvcConfig.parse(info.config.?[0..info.config_size]);
    var sets: h264sets.nal.AvcConfig.Units = .{ .data = config.data };
    const sps_unit = (try sets.next()).?;
    var rbsp: [256]u8 = undefined;
    var bits = h264sets.bits.Bits.init(rbsp[0..h264sets.nal.unescape(sps_unit[1..], &rbsp)]);
    var sps: vp.h264.H264Sps = .{};
    _ = try h264sets.params.parseSps(&bits, &sps, .{});
    try testing.expect(sps.timing);
    try testing.expect(!sps.fixed_frame_rate);

    var paired = try Picture.make(64, 48, rtg.RTGYUV_NV12, 50, 60, 70);
    defer paired.free();
    // 200 ms is past the interval's time, though the second picture: a
    // key picture; 99 ms after it, within half a frame of 120, is not; the
    // third after it is, by the count.
    const times = [_]i64{ 0, 40_000, 200_000, 240_000, 299_000, 330_000 };
    const keys = [_]bool{ true, false, true, false, false, true };
    for (times, keys) |time, key| {
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &paired.frame(time)));
        try testing.expectEqual(key, try takeKey(vb, encoder));
    }
}

test "the writer hands its pictures of RGB as they are to a chip that converts them - one smaller than the film made the film's size first - and converts them for one that does not" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    var chip: Chip = .{ .own_headers = false };
    const fake = try addFake(&chip);
    defer removeResource(fake);
    const vcb = rig.vcb;

    var pixels: [64 * 48 * 4]u8 = undefined;
    for (&pixels, 0..) |*byte, index| byte.* = @truncate(index * 7 + 0x33);
    const surface: rtg.Surface = .{ .pixels = &pixels, .width = 64, .height = 48, .pitch = 64 * 4, .size_bytes = pixels.len, .format = .bgra32 };
    // The chip that takes BGRA, then one that does not.
    for ([_]u32{ 1 << video.VEFMT_BGRA32, 0 }) |formats| {
        chip.rgb_formats = formats;
        const direct = formats != 0;
        var err: i32 = 0;
        const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
            .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:screen.mp4") },
            .{ .tag = vc.VCA_Width, .data = 64 },
            .{ .tag = vc.VCA_Height, .data = 48 },
            .{ .tag = vc.VCA_Matrix, .data = rtg.RTGYUV_BT709 },
            .{ .tag = vc.VCA_FrameTimes, .data = 1 },
            .{ .tag = vc.VCA_PictureFormat, .data = @intFromEnum(rtg.PixelFormat.bgra32) },
            .{},
        }, &err) orelse return error.NoWriter;
        try testing.expectEqual(@as(u32, if (direct) video.VEFMT_BGRA32 else video.VEFMT_NV12), chip.params.format);
        const first = chip.fed_count;
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoPicture(film, &surface, 1_000_000));
        // A window of an odd size: the film's top left.
        var smaller = surface;
        smaller.width = 63;
        smaller.height = 47;
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoPicture(film, &smaller, 1_500_000));
        if (direct) {
            // The surface itself, then the copy of the film's size: both
            // start with the picture's first pixel.
            try testing.expectEqual(@as(u8, 0x33), chip.fed[first].luma);
            try testing.expectEqual(@as(u8, 0x33), chip.fed[first + 1].luma);
        }
        // Another format: refused where the chip takes BGRA as it is,
        // converted where it does not; a picture larger than the film
        // refused both ways.
        var other = surface;
        other.format = .rgba32;
        try testing.expectEqual(if (direct) vc.VCERR_UNSUPPORTED else vc.VCERR_OK, vcb.WriteVideoPicture(film, &other, 2_000_000));
        var larger = surface;
        larger.height = 50;
        try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.WriteVideoPicture(film, &larger, 2_500_000));
        var info: vc.VideoWriterInfo = .{};
        vcb.GetVideoWriterInfo(film, &info);
        try testing.expectEqual(@as(u32, if (direct) 2 else 3), info.frames);
        try testing.expectEqual(@as(u32, if (direct) 2 else 0), info.unconverted);
        try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));
    }
}
