// SPDX-License-Identifier: MIT
//! The AV1 encoder's host tests: pictures made up and pictures of the
//! H.264 tests' `rows.h264`, coded into temporal units - a temporal
//! delimiter, the sequence header before a key frame, a frame OBU whose
//! header videoparse.library's writer wrote - which the library reads
//! back and the module's decoder decodes. Each frame decoded is the
//! encoder's reconstruction byte for byte; and the quality and the sizes
//! are what the cases say: key frames alone, `rows.h264`'s pictures as
//! inter frames against key frames alone, a cut coded as a key frame,
//! broad stripes panned fast at 1920 samples across coded as inter
//! frames and another picture after them as a key frame,
//! ten seconds of them at an average bit rate, and a still scene, then a
//! busy one, whose first inter frame is coded again (RateAgain).
//!
//! qindexes 56, 107 and 150 have the quantiser steps of H.264's QPs 22,
//! 28 and 34 (the AC step over 8 against 0.625 times 2 to the QP over
//! 6): what the two encoders are held against each other at.
//!
//! With `-Dav1-dump=<dir>` each stream is written there as
//! `<case>-q<NNN>.ivf`, its reconstruction, cut to the picture's size, as
//! `<case>-q<NNN>.yuv` (I420), and a table of the frames' bits and PSNR
//! as `table.txt` - what another decoder can be held against.

const std = @import("std");
const sdk = @import("sdk");
const vp = sdk.videoparse;
const obu = vp.av1;
const av1 = @import("av1core");
/// The H.264 tests' rig lends exec room for both parsers.
const clip = @import("../../h264/tests/clip.zig");
const pictures = @import("../../h264/tests/encode.zig");
const test_options = @import("test_options");
const videoencode = @import("videoencode");
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;
const allocator = testing.allocator;
const Picture = pictures.Frame;

/// A stream coded.
pub const Coded = struct {
    /// An IVF file of the stream: a temporal unit a frame.
    ivf: std.ArrayList(u8) = .empty,
    /// Each frame's reconstruction, cut to its size, and what the
    /// encoder said of it.
    reconstructions: []Picture = &.{},
    frames: []av1.EncoderCoded = &.{},
    /// The qindex each frame was planned at, before it was coded.
    planned: []u8 = &.{},
    /// The temporal units' bytes, all together, in bits.
    bits: usize = 0,
    /// The least PSNR of a frame, of luma and of either chroma plane;
    /// luma's mean over the frames.
    psnr_luma: f64 = 99,
    psnr_chroma: f64 = 99,
    mean_psnr_luma: f64 = 0,
    buffer_range: [2]f64 = .{ 0, 0 },

    pub fn free(coded: *Coded) void {
        for (coded.reconstructions) |*frame| frame.free();
        allocator.free(coded.reconstructions);
        allocator.free(coded.frames);
        allocator.free(coded.planned);
        coded.ivf.deinit(allocator);
    }
};

/// The IVF file's header: 32 bytes, the frames' count filled in at the
/// end.
fn ivfHeader(ivf: *std.ArrayList(u8), width: u32, height: u32, rate: u32) !void {
    var head: [32]u8 = @splat(0);
    @memcpy(head[0..4], "DKIF");
    std.mem.writeInt(u16, head[6..8], 32, .little);
    @memcpy(head[8..12], "AV01");
    std.mem.writeInt(u16, head[12..14], @intCast(width), .little);
    std.mem.writeInt(u16, head[14..16], @intCast(height), .little);
    std.mem.writeInt(u32, head[16..20], rate, .little);
    std.mem.writeInt(u32, head[20..24], 1, .little);
    try ivf.appendSlice(allocator, &head);
}

/// The temporal unit of the frame `enc` just coded, its tile `tile`:
/// appended to `ivf` as the IVF frame of time `time`. Its bytes.
pub fn temporalUnit(vpb: *VideoParseBase, enc: *const av1.Encoder, tile: []const u8, key: bool, ivf: *std.ArrayList(u8), time: u64) !usize {
    const room = tile.len + 1024;
    const unit = try allocator.alloc(u8, room);
    defer allocator.free(unit);
    const payload = try allocator.alloc(u8, room);
    defer allocator.free(payload);
    var out: vp.VideoBits = .{ .buffer = unit.ptr, .size = @intCast(room) };
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoDelimiter(&out, vp.VPCODEC_AV1, 0, 0));
    if (key) {
        @memset(payload, 0);
        var bits: vp.VideoBits = .{ .buffer = payload.ptr, .size = @intCast(room) };
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Sequence(&bits, &enc.sequence));
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteObu(&out, obu.OBU_SEQUENCE_HEADER, 0, 0, payload.ptr, (bits.bit_pos + 7) / 8, 0));
    }
    @memset(payload, 0);
    var bits: vp.VideoBits = .{ .buffer = payload.ptr, .size = @intCast(room) };
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Frame(&bits, &enc.frame, &enc.sequence, enc.primary(), null));
    // byte_alignment, then the tile group: one tile, all of it.
    const header_bytes = (bits.bit_pos + 7) / 8;
    @memcpy(payload[header_bytes..][0..tile.len], tile);
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteObu(&out, obu.OBU_FRAME, 0, 0, payload.ptr, @intCast(header_bytes + tile.len), 0));
    const bytes = out.bit_pos / 8;
    var head: [12]u8 = undefined;
    std.mem.writeInt(u32, head[0..4], bytes, .little);
    std.mem.writeInt(u64, head[4..12], time, .little);
    try ivf.appendSlice(allocator, &head);
    try ivf.appendSlice(allocator, unit[0..bytes]);
    return bytes;
}

/// The part of a frame's planes the picture shows, copied.
pub fn ofFrame(frame: *const av1.Frame, width: u32, height: u32) !Picture {
    const picture = try Picture.make(width, height);
    for (0..3) |plane| {
        const plane_width = picture.widthOf(plane);
        for (0..picture.heightOf(plane)) |row| {
            @memcpy(picture.planes[plane][row * plane_width ..][0..plane_width], frame.planes[plane][row * frame.stride[plane] ..][0..plane_width]);
        }
    }
    return picture;
}

/// `sources`, of `options`' size, coded with `options` as one stream.
pub fn codeWith(vpb: *VideoParseBase, sources: []const Picture, options: av1.EncoderOptions) !Coded {
    var ctx: u8 = 0;
    const env: av1.Env = .{ .ctx = &ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
    var library: [videoencode.host_size]u8 align(8) = undefined;
    var with_library = options;
    with_library.veb = videoencode.makeOnHost(&library);
    const enc = try av1.Encoder.create(env, with_library);
    defer enc.destroy();
    var coded: Coded = .{};
    errdefer coded.free();
    try ivfHeader(&coded.ivf, options.width, options.height, options.rate_num);
    coded.reconstructions = try allocator.alloc(Picture, sources.len);
    var made: usize = 0;
    errdefer {
        for (coded.reconstructions[0..made]) |*frame| frame.free();
        allocator.free(coded.reconstructions);
        coded.reconstructions = &.{};
    }
    coded.frames = try allocator.alloc(av1.EncoderCoded, sources.len);
    coded.planned = try allocator.alloc(u8, sources.len);
    const tile = try allocator.alloc(u8, enc.mostBytes());
    defer allocator.free(tile);
    var luma_total: f64 = 0;
    for (sources, 0..) |*source, index| {
        const picture = source.yuv();
        const plan = try enc.begin(&picture);
        coded.planned[index] = plan.qindex;
        const frame = try enc.encode(tile);
        try testing.expectEqual(@as(u32, 0), frame.mismatches);
        coded.frames[index] = frame;
        const bytes = try temporalUnit(vpb, enc, tile[0..frame.bytes], plan.kind == .key, &coded.ivf, index);
        enc.wrapped(bytes);
        coded.bits += 8 * bytes;
        coded.reconstructions[index] = try ofFrame(enc.reconstruction(), options.width, options.height);
        made += 1;
        const luma = pictures.psnr(source, &coded.reconstructions[index], 0);
        luma_total += luma;
        coded.psnr_luma = @min(coded.psnr_luma, luma);
        coded.psnr_chroma = @min(coded.psnr_chroma, pictures.psnr(source, &coded.reconstructions[index], 1), pictures.psnr(source, &coded.reconstructions[index], 2));
    }
    std.mem.writeInt(u32, coded.ivf.items[24..28], @intCast(sources.len), .little);
    coded.mean_psnr_luma = luma_total / @as(f64, @floatFromInt(sources.len));
    coded.buffer_range = enc.bufferRange();
    return coded;
}

/// `coded`'s stream read by videoparse.library a temporal unit a packet
/// and decoded: each frame as the encoder reconstructed it, and all of
/// them.
pub fn decodeAll(vpb: *VideoParseBase, coded: *const Coded, width: u32, height: u32) !void {
    var ctx: u8 = 0;
    const env: av1.Env = .{ .ctx = &ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
    const dec = av1.Decoder.create(env) orelse return error.OutOfMemory;
    defer dec.destroy();
    var failure: i32 = 0;
    const parser = vpb.OpenVideoParser(vp.VPCODEC_AV1, null, 0, null, &failure) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);
    const ivf = coded.ivf.items;
    var at: usize = 32;
    var shown: usize = 0;
    var time: i64 = 0;
    while (true) {
        var packet: vp.VideoPacket = .{ .time = time };
        time += 1;
        if (at < ivf.len) {
            const size = std.mem.readInt(u32, ivf[at..][0..4], .little);
            packet.data = ivf[at + 12 ..].ptr;
            packet.bytes = size;
            packet.flags = vp.VPPKT_ACCESS_UNIT;
            at += 12 + size;
        } else packet.flags = vp.VPPKT_END;
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &packet));
        var event: vp.VideoEvent = .{};
        const ended = while (true) {
            while (dec.giveBack()) |slot| vpb.ReleaseVideoSlot(parser, slot);
            switch (vpb.NextVideoEvent(parser, &event)) {
                vp.VPERR_OK => try dec.event(&event, false),
                vp.VPERR_NEED_DATA => break false,
                vp.VPERR_END => break true,
                else => return error.Unexpected,
            }
        };
        if (ended) dec.flush();
        while (dec.next()) |s| {
            defer dec.release();
            if (shown >= coded.reconstructions.len) return error.TooManyFrames;
            const decoded = try ofFrame(s.frame, width, height);
            defer decoded.free();
            for (0..3) |plane| try testing.expectEqualSlices(u8, coded.reconstructions[shown].planes[plane], decoded.planes[plane]);
            shown += 1;
        }
        if (ended) break;
    }
    while (dec.giveBack()) |slot| vpb.ReleaseVideoSlot(parser, slot);
    try testing.expectEqual(coded.reconstructions.len, shown);
}

/// For `-Dav1-dump`: the stream as `<name>.ivf`, the reconstruction as
/// `<name>.yuv`, and a line of the table.
pub fn dump(name: []const u8, coded: *const Coded, table: *std.ArrayList(u8)) !void {
    const io = testing.io;
    const directory = std.Io.Dir.cwd();
    const stream_path = try std.fmt.allocPrint(allocator, "{s}/{s}.ivf", .{ test_options.av1_dump, name });
    defer allocator.free(stream_path);
    try directory.writeFile(io, .{ .sub_path = stream_path, .data = coded.ivf.items });
    var frames: std.ArrayList(u8) = .empty;
    defer frames.deinit(allocator);
    for (coded.reconstructions) |*frame| {
        for (frame.planes) |plane| try frames.appendSlice(allocator, plane);
    }
    const picture_path = try std.fmt.allocPrint(allocator, "{s}/{s}.yuv", .{ test_options.av1_dump, name });
    defer allocator.free(picture_path);
    try directory.writeFile(io, .{ .sub_path = picture_path, .data = frames.items });
    const first = &coded.reconstructions[0];
    const count = coded.reconstructions.len;
    var inter: usize = 0;
    for (coded.frames) |frame| inter += @intFromBool(frame.kind == .inter);
    const line = try std.fmt.allocPrint(allocator, "{s} {d}x{d} frames {d} (inter {d}): {d} bits a frame, PSNR luma {d:.2} (mean) {d:.2} chroma {d:.2} (least)\n", .{
        name,               first.width,          first.height,    count,             inter,
        coded.bits / count, coded.mean_psnr_luma, coded.psnr_luma, coded.psnr_chroma,
    });
    defer allocator.free(line);
    try table.appendSlice(allocator, line);
}

/// For `-Dav1-dump`: the table written.
pub fn dumpTable(table: *const std.ArrayList(u8)) !void {
    if (test_options.av1_dump.len == 0) return;
    const path = try std.fmt.allocPrint(allocator, "{s}/table.txt", .{test_options.av1_dump});
    defer allocator.free(path);
    var all: std.ArrayList(u8) = .empty;
    defer all.deinit(allocator);
    const io = testing.io;
    const directory = std.Io.Dir.cwd();
    if (directory.readFileAlloc(io, path, allocator, .limited(1 << 20))) |before| {
        defer allocator.free(before);
        try all.appendSlice(allocator, before);
    } else |_| {}
    try all.appendSlice(allocator, table.items);
    try directory.writeFile(io, .{ .sub_path = path, .data = all.items });
}

/// The pictures a test codes, all of one size.
const Case = struct {
    name: []const u8,
    frames: []const Picture,
    /// The least PSNR at qindex 56 of luma and chroma.
    least: f64,
};

/// `case` coded as key frames at qindex 56, 107 and 150, each stream
/// decoded as it was reconstructed; the PSNR at 56 at least
/// `case.least`, and fewer bits the coarser the qindex.
fn check(vpb: *VideoParseBase, case: *const Case, table: *std.ArrayList(u8)) !void {
    var last_bits: usize = std.math.maxInt(usize);
    for ([_]u8{ 56, 107, 150 }) |qindex| {
        const width = case.frames[0].width;
        const height = case.frames[0].height;
        var coded = try codeWith(vpb, case.frames, .{ .width = width, .height = height, .qindex = qindex, .gop = 1 });
        defer coded.free();
        try decodeAll(vpb, &coded, width, height);
        if (qindex == 56) {
            try testing.expect(coded.psnr_luma >= case.least);
            try testing.expect(coded.psnr_chroma >= case.least);
        }
        try testing.expect(coded.bits < last_bits);
        last_bits = coded.bits;
        if (test_options.av1_dump.len > 0) {
            const name = try std.fmt.allocPrint(allocator, "{s}-q{d:0>3}", .{ case.name, qindex });
            defer allocator.free(name);
            try dump(name, &coded, table);
        }
    }
}

test "key frames: made-up pictures and rows.h264's, decoded as reconstructed, 40 dB at the step of H.264's QP 22" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});
    const vpb = rig.vpb;
    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);

    var rows: [4]Picture = undefined;
    try pictures.rowsPictures(vpb, &rows);
    defer for (&rows) |*frame| frame.free();
    try check(vpb, &.{ .name = "rows", .frames = &rows, .least = 40 }, &table);

    // Sizes that end inside a superblock, and inside an 8x8.
    for ([_]pictures.Kind{ .gradient, .grain, .edges, .noise }) |kind| {
        var made: [2]Picture = undefined;
        made[0] = try pictures.madeUp(kind, 100, 70, 1);
        defer made[0].free();
        made[1] = try pictures.madeUp(kind, 100, 70, 2);
        defer made[1].free();
        // Noise over the whole range: what no prediction foresees, its
        // levels coded one by one.
        const least: f64 = if (kind == .noise) 38 else 40;
        try check(vpb, &.{ .name = @tagName(kind), .frames = &made, .least = least }, &table);
    }
    try dumpTable(&table);
}

test "rows.h264's pictures as inter frames: under half key frames' bits at the same qindex, fewer bits and a better PSNR than key frames a step coarser" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});
    const vpb = rig.vpb;
    var real: [12]Picture = undefined;
    try pictures.rowsPictures(vpb, &real);
    defer for (&real) |*frame| frame.free();
    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);
    // Each qindex, and the one at H.264's QP six coarser.
    const steps = [_][2]u8{ .{ 56, 107 }, .{ 107, 150 } };
    for (steps) |step| {
        var with_inter = try codeWith(vpb, &real, .{ .width = 128, .height = 128, .qindex = step[0] });
        defer with_inter.free();
        try decodeAll(vpb, &with_inter, 128, 128);
        var inter: usize = 0;
        for (with_inter.frames) |frame| inter += @intFromBool(frame.kind == .inter);
        try testing.expectEqual(real.len - 1, inter);
        var all_key = try codeWith(vpb, &real, .{ .width = 128, .height = 128, .qindex = step[0], .gop = 1 });
        defer all_key.free();
        try testing.expect(with_inter.bits * 2 < all_key.bits);
        var coarser = try codeWith(vpb, &real, .{ .width = 128, .height = 128, .qindex = step[1], .gop = 1 });
        defer coarser.free();
        try testing.expect(with_inter.bits < coarser.bits);
        try testing.expect(with_inter.mean_psnr_luma > coarser.mean_psnr_luma);
        if (test_options.av1_dump.len > 0) {
            const name = try std.fmt.allocPrint(allocator, "rows-inter-q{d:0>3}", .{step[0]});
            defer allocator.free(name);
            try dump(name, &with_inter, &table);
        }
    }
    try dumpTable(&table);
}

/// `count` pictures of `real`, forward and back: a sequence that moves
/// on without a cut.
fn sequence(real: []const Picture, count: usize) ![]Picture {
    const frames = try allocator.alloc(Picture, count);
    var at: usize = 0;
    var forward = true;
    for (frames) |*frame| {
        frame.* = real[at];
        if (forward and at + 1 == real.len) forward = false;
        if (!forward and at == 0) forward = true;
        at = if (forward) at + 1 else at - 1;
    }
    return frames;
}

test "a cut is coded as a key frame, the same picture after it and half a picture new as inter frames; decoded as reconstructed" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});
    const vpb = rig.vpb;
    var made: [4]Picture = undefined;
    made[0] = try pictures.madeUp(.edges, 96, 64, 2);
    defer made[0].free();
    made[1] = try pictures.madeUp(.gradient, 96, 64, 1);
    defer made[1].free();
    made[2] = try pictures.madeUp(.gradient, 96, 64, 1);
    defer made[2].free();
    // The gradient's upper half over a grey lower half.
    made[3] = try Picture.make(96, 64);
    defer made[3].free();
    for (0..3) |plane| {
        const split = made[3].widthOf(plane) * (made[3].heightOf(plane) / 2);
        @memcpy(made[3].planes[plane][0..split], made[1].planes[plane][0..split]);
        @memset(made[3].planes[plane][split..], 128);
    }
    var coded = try codeWith(vpb, &made, .{ .width = 96, .height = 64, .qindex = 107 });
    defer coded.free();
    try decodeAll(vpb, &coded, 96, 64);
    const kinds = [_]av1.EncoderKind{ .key, .key, .inter, .inter };
    for (coded.frames, kinds) |frame, kind| try testing.expectEqual(kind, frame.kind);
}

/// `frame`'s brightness broad stripes across, 64 samples apart, moved
/// `pan` samples left, over waves down; `scene` 1 another picture: slow
/// waves, without the stripes. Its colour grey.
fn striped(frame: *Picture, pan: f64, scene: u32) void {
    const width = frame.widthOf(0);
    for (0..frame.heightOf(0)) |y| {
        for (0..width) |x| {
            const across = @as(f64, @floatFromInt(x)) + pan;
            const down: f64 = @floatFromInt(y);
            const wave = if (scene == 0)
                60 * @sin(across * 2 * std.math.pi / 64) + 20 * @sin(down / 9)
            else
                70 * @sin(down / 37 + across / 151) + 25 * @cos(across / 53);
            frame.planes[0][y * width + x] = @intFromFloat(@round(128 + wave));
        }
    }
    @memset(frame.planes[1], 128);
    @memset(frame.planes[2], 128);
}

test "broad stripes panned a quarter of their spacing a frame at 1920 samples across are inter frames, another picture after them a key frame; decoded as reconstructed" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});
    const vpb = rig.vpb;
    var made: [4]Picture = undefined;
    for (&made, 0..) |*picture, index| {
        picture.* = try Picture.make(1920, 64);
        striped(picture, @floatFromInt(16 * index), if (index == 3) 1 else 0);
    }
    defer for (&made) |*picture| picture.free();
    var coded = try codeWith(vpb, &made, .{ .width = 1920, .height = 64, .qindex = 107 });
    defer coded.free();
    try decodeAll(vpb, &coded, 1920, 64);
    const kinds = [_]av1.EncoderKind{ .key, .inter, .inter, .key };
    for (coded.frames, kinds) |frame, kind| try testing.expectEqual(kind, frame.kind);
}

test "a still scene, then a busy one: the busy scene's first inter frame, far dearer than the still scene taught the model, is the one coded again, coarser; decoded as reconstructed" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});
    const vpb = rig.vpb;
    var real: [24]Picture = undefined;
    try pictures.rowsPictures(vpb, &real);
    defer for (&real) |*frame| frame.free();
    const still = try pictures.madeUp(.gradient, 128, 128, 1);
    defer still.free();
    // A second of the gradient, then a second of the clip.
    const moving = try sequence(&real, 25);
    defer allocator.free(moving);
    var frames: [50]Picture = undefined;
    @memset(frames[0..25], still);
    @memcpy(frames[25..], moving);
    // A rate at which the busy scene's frames need a far coarser qindex
    // than the still scene's.
    const bit_rate = 40_000;
    // Ten seconds' buffer: no frame is coded again to fit it.
    var coded = try codeWith(vpb, &frames, .{ .width = 128, .height = 128, .gop = 250, .rate_control = .average, .bit_rate = bit_rate, .buffer_bits = 10 * bit_rate });
    defer coded.free();
    try decodeAll(vpb, &coded, 128, 128);
    try testing.expectEqual(av1.EncoderKind.key, coded.frames[25].kind);
    for (coded.frames, coded.planned, 0..) |frame, planned, index| {
        try testing.expectEqual(index == 26, frame.qindex != planned);
    }
    try testing.expect(coded.frames[26].qindex >= coded.planned[26] + 24);
}

test "an average bit rate over ten seconds lands within 3%, the buffer neither dry nor full; decoded as reconstructed" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});
    const vpb = rig.vpb;
    var real: [24]Picture = undefined;
    try pictures.rowsPictures(vpb, &real);
    defer for (&real) |*frame| frame.free();
    const frames = try sequence(&real, 250);
    defer allocator.free(frames);
    const bit_rate = 120_000;
    var coded = try codeWith(vpb, frames, .{ .width = 128, .height = 128, .gop = 50, .rate_control = .average, .bit_rate = bit_rate });
    defer coded.free();
    try decodeAll(vpb, &coded, 128, 128);
    const rate = @as(f64, @floatFromInt(coded.bits)) / 10;
    try testing.expect(@abs(rate - bit_rate) < 0.03 * bit_rate);
    // A second's buffer, the bit rate's.
    try testing.expect(coded.buffer_range[0] >= 0);
    try testing.expect(coded.buffer_range[1] <= bit_rate);
    var kinds: [2]u32 = .{ 0, 0 };
    for (coded.frames) |frame| kinds[@intFromEnum(frame.kind)] += 1;
    try testing.expectEqual([2]u32{ 5, 245 }, kinds);
    if (test_options.av1_dump.len > 0) {
        var table: std.ArrayList(u8) = .empty;
        defer table.deinit(allocator);
        try dump("rows-120k", &coded, &table);
        try dumpTable(&table);
    }
}
