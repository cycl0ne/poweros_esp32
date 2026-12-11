// SPDX-License-Identifier: MIT
//! The H.265 encoder's host tests on whole pictures: gradients, noise,
//! edges and pictures of the H.264 test clip coded as IDR pictures at QP
//! 22, 28 and 34 into an Annex B stream - its parameter sets, slice
//! segment headers and NAL units written by videoparse.library - which
//! videoparse.library reads and the module's decoder decodes. Each
//! picture decoded is the encoder's reconstruction byte for byte; at QP
//! 22 a smooth picture's PSNR is 40 dB or more. What the other tests of
//! the encoder share is here too: a stream coded and decoded, a store
//! made a picture.
//!
//! With `-Dhevc-dump=<dir>` each stream is written there as
//! `<picture>-qp<NN>.hevc`, its reconstruction, cut to the picture's
//! size, as `<picture>-qp<NN>.yuv` (I420), and a table of the slices'
//! bits and the PSNR of each as `table.txt` - what a decoder of its own
//! can be held against.

const std = @import("std");
const sdk = @import("sdk");
const vp = sdk.videoparse;
const utility = sdk.utility;
const hevc = @import("hevccore");
const clip = @import("clip.zig");
const pictures = @import("../../h264/tests/encode.zig");
const test_options = @import("test_options");
const videoencode = @import("videoencode");
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;
const allocator = testing.allocator;

pub const Frame = pictures.Frame;
pub const madeUp = pictures.madeUp;
pub const psnr = pictures.psnr;
pub const rowsPictures = pictures.rowsPictures;

/// The part of a store's planes the picture shows, copied.
pub fn ofStore(store: *const hevc.Store, width: u32, height: u32) !Frame {
    const frame = try Frame.make(width, height);
    for (0..3) |plane| {
        const plane_width = frame.widthOf(plane);
        for (0..frame.heightOf(plane)) |row| {
            @memcpy(frame.planes[plane][row * plane_width ..][0..plane_width], store.planes[plane][row * store.stride[plane] ..][0..plane_width]);
        }
    }
    return frame;
}

/// A sequence of pictures coded into one stream.
pub const Coded = struct {
    stream: std.ArrayList(u8) = .empty,
    /// Each picture's reconstruction, cut to its size.
    reconstructions: []Frame = &.{},
    /// What the encoder said of each picture.
    pictures: []hevc.EncoderCoded = &.{},
    /// The slice segments' RBSPs' bits, all together.
    slice_bits: usize = 0,
    /// The least PSNR of a picture, of luma and of either chroma plane;
    /// and luma's mean over the pictures.
    psnr_luma: f64 = 99,
    psnr_chroma: f64 = 99,
    mean_psnr_luma: f64 = 0,
    /// The rate control buffer's range (`Encoder.bufferRange`).
    buffer_range: [2]f64 = .{ 0, 0 },

    pub fn free(coded: *Coded) void {
        for (coded.reconstructions) |*frame| frame.free();
        allocator.free(coded.reconstructions);
        allocator.free(coded.pictures);
        coded.stream.deinit(allocator);
    }
};

/// `sources`, of `options`' size, coded with `options` as one Annex B
/// stream.
pub fn codeWith(vpb: *VideoParseBase, sources: []const Frame, options: hevc.EncoderOptions) !Coded {
    var ctx: u8 = 0;
    const env: hevc.Env = .{ .ctx = &ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
    const width = options.width;
    const height = options.height;
    var library: [videoencode.host_size]u8 align(8) = undefined;
    var with_library = options;
    with_library.veb = videoencode.makeOnHost(&library);
    const enc = try hevc.Encoder.create(env, with_library);
    defer enc.destroy();
    const rbsp = try allocator.alloc(u8, enc.mostBytes());
    defer allocator.free(rbsp);
    const unit = try allocator.alloc(u8, enc.mostBytes() + 4096);
    defer allocator.free(unit);
    var coded: Coded = .{};
    errdefer coded.free();
    coded.reconstructions = try allocator.alloc(Frame, sources.len);
    var made: usize = 0;
    errdefer {
        for (coded.reconstructions[0..made]) |*frame| frame.free();
        allocator.free(coded.reconstructions);
        coded.reconstructions = &.{};
    }
    coded.pictures = try allocator.alloc(hevc.EncoderCoded, sources.len);
    var luma_total: f64 = 0;
    for (sources, 0..) |*source, index| {
        const picture = source.yuv();
        _ = try enc.begin(&picture);
        var out: vp.VideoBits = .{ .buffer = unit.ptr, .size = @intCast(unit.len) };
        coded.pictures[index] = try hevc.stream.picture(vpb, enc, rbsp, &out, vp.VPNAL_START_CODE, true);
        try coded.stream.appendSlice(allocator, unit[0 .. out.bit_pos / 8]);
        coded.slice_bits += 8 * coded.pictures[index].bytes;
        coded.reconstructions[index] = try ofStore(enc.reconstruction(), width, height);
        made += 1;
        const luma = psnr(source, &coded.reconstructions[index], 0);
        luma_total += luma;
        coded.psnr_luma = @min(coded.psnr_luma, luma);
        coded.psnr_chroma = @min(coded.psnr_chroma, psnr(source, &coded.reconstructions[index], 1), psnr(source, &coded.reconstructions[index], 2));
    }
    coded.mean_psnr_luma = luma_total / @as(f64, @floatFromInt(sources.len));
    coded.buffer_range = enc.bufferRange();
    return coded;
}

/// `coded`'s stream read by videoparse.library in one packet and
/// decoded: each picture as the encoder reconstructed it, and all of
/// them.
pub fn decodeAll(vpb: *VideoParseBase, coded: *const Coded, width: u32, height: u32) !void {
    var ctx: u8 = 0;
    const env: hevc.Env = .{ .ctx = &ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
    const dec = hevc.Decoder.create(env) orelse return error.OutOfMemory;
    defer dec.destroy();
    var failure: i32 = 0;
    const tags = [_]utility.TagItem{ .{ .tag = vp.VPA_Slots, .data = hevc.own_slots }, .{} };
    const parser = vpb.OpenVideoParser(vp.VPCODEC_HEVC, null, 0, &tags, &failure) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);
    const stream = coded.stream.items;
    const packet: vp.VideoPacket = .{ .data = stream.ptr, .bytes = @intCast(stream.len), .flags = vp.VPPKT_END };
    try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &packet));
    var shown: usize = 0;
    var event: vp.VideoEvent = .{};
    while (true) {
        while (dec.giveBack()) |slot| vpb.ReleaseVideoSlot(parser, slot);
        switch (vpb.NextVideoEvent(parser, &event)) {
            vp.VPERR_OK => try dec.event(&event),
            vp.VPERR_END => {
                dec.endOfStream();
                break;
            },
            vp.VPERR_FULL => if (!dec.makeRoom() and !try take(dec, coded, &shown, width, height)) return error.Stuck,
            else => return error.Unexpected,
        }
        while (try take(dec, coded, &shown, width, height)) {}
    }
    while (try take(dec, coded, &shown, width, height)) {}
    while (dec.giveBack()) |slot| vpb.ReleaseVideoSlot(parser, slot);
    try testing.expectEqual(@as(u32, 0), dec.slice_errors);
    try testing.expectEqual(coded.reconstructions.len, shown);
}

/// The next picture the decoder shows held against its reconstruction.
fn take(dec: *hevc.Decoder, coded: *const Coded, shown: *usize, width: u32, height: u32) !bool {
    const store = dec.next() orelse return false;
    defer dec.release();
    if (shown.* >= coded.reconstructions.len) return error.TooManyPictures;
    const decoded = try ofStore(store, width, height);
    defer decoded.free();
    for (0..3) |plane| try testing.expectEqualSlices(u8, coded.reconstructions[shown.*].planes[plane], decoded.planes[plane]);
    shown.* += 1;
    return true;
}

/// The pictures a test codes, all of one size.
const Case = struct {
    name: []const u8,
    frames: []const Frame,
    /// The least PSNR at QP 22 of luma and chroma.
    least: f64,
};

/// `case` coded at QP 22, 28 and 34 as IDR pictures, each stream decoded
/// as it was reconstructed; the PSNR at QP 22 at least `case.least`, and
/// fewer bits the coarser the QP. A line of the table for each QP in
/// `table`.
fn check(vpb: *VideoParseBase, case: *const Case, table: *std.ArrayList(u8)) !void {
    var last_bits: usize = std.math.maxInt(usize);
    for ([_]u8{ 22, 28, 34 }) |qp| {
        var coded = try codeWith(vpb, case.frames, .{ .width = case.frames[0].width, .height = case.frames[0].height, .qp = qp, .gop = 1 });
        defer coded.free();
        try decodeAll(vpb, &coded, case.frames[0].width, case.frames[0].height);
        if (qp == 22) {
            try testing.expect(coded.psnr_luma >= case.least);
            try testing.expect(coded.psnr_chroma >= case.least);
        }
        try testing.expect(coded.slice_bits < last_bits);
        last_bits = coded.slice_bits;
        if (test_options.hevc_dump.len > 0) {
            const name = try std.fmt.allocPrint(allocator, "{s}-qp{d}", .{ case.name, qp });
            defer allocator.free(name);
            try dump(name, &coded, table);
        }
    }
}

/// For `-Dhevc-dump`: the stream as `<name>.hevc`, the reconstruction
/// as `<name>.yuv`, and a line of the table.
pub fn dump(name: []const u8, coded: *const Coded, table: *std.ArrayList(u8)) !void {
    const io = testing.io;
    const directory = std.Io.Dir.cwd();
    const stream_path = try std.fmt.allocPrint(allocator, "{s}/{s}.hevc", .{ test_options.hevc_dump, name });
    defer allocator.free(stream_path);
    try directory.writeFile(io, .{ .sub_path = stream_path, .data = coded.stream.items });
    var samples: std.ArrayList(u8) = .empty;
    defer samples.deinit(allocator);
    for (coded.reconstructions) |*frame| {
        for (frame.planes) |plane| try samples.appendSlice(allocator, plane);
    }
    const picture_path = try std.fmt.allocPrint(allocator, "{s}/{s}.yuv", .{ test_options.hevc_dump, name });
    defer allocator.free(picture_path);
    try directory.writeFile(io, .{ .sub_path = picture_path, .data = samples.items });
    const first = &coded.reconstructions[0];
    const count = coded.reconstructions.len;
    var p_count: usize = 0;
    for (coded.pictures) |picture| p_count += @intFromBool(picture.kind == .p);
    const line = try std.fmt.allocPrint(allocator, "{s} {d}x{d} pictures {d} (P {d}): {d} bits a picture, PSNR luma {d:.2} (mean) {d:.2} chroma {d:.2} (least)\n", .{
        name,                     first.width,          first.height,    count,             p_count,
        coded.slice_bits / count, coded.mean_psnr_luma, coded.psnr_luma, coded.psnr_chroma,
    });
    defer allocator.free(line);
    try table.appendSlice(allocator, line);
}

/// For `-Dhevc-dump`: `table` written as `<name>`.
pub fn dumpTable(name: []const u8, table: []const u8) !void {
    const path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ test_options.hevc_dump, name });
    defer allocator.free(path);
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = path, .data = table });
}

test "I pictures coded, their headers by videoparse.library, read and decoded as the encoder reconstructed them; 40 dB at QP 22" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    const vpb = rig.vpb;

    var real: [2]Frame = undefined;
    try rowsPictures(vpb, &real);
    defer for (&real) |*frame| frame.free();

    var made: [6]Frame = undefined;
    var count: usize = 0;
    defer for (made[0..count]) |*frame| frame.free();
    const shapes = [_]struct { kind: pictures.Kind, width: u32, height: u32 }{
        .{ .kind = .gradient, .width = 96, .height = 64 },
        .{ .kind = .edges, .width = 96, .height = 64 },
        .{ .kind = .grain, .width = 96, .height = 64 },
        .{ .kind = .noise, .width = 48, .height = 32 },
        // Not whole coding units: the conformance window.
        .{ .kind = .gradient, .width = 90, .height = 50 },
        .{ .kind = .edges, .width = 90, .height = 50 },
    };
    for (shapes, 0..) |shape, index| {
        made[index] = try madeUp(shape.kind, shape.width, shape.height, 0x4832_3635 + index);
        count += 1;
    }
    // Full-range noise leaves every coefficient large against the step,
    // and dead-zone rounding a mean squared error near step² / 9 - some
    // 39 dB at QP 22. Hard black and white edges across the blocks keep
    // ringing the deblocking filter and SAO only partly take back.
    const cases = [_]Case{
        .{ .name = "gradient", .frames = made[0..1], .least = 40 },
        .{ .name = "edges", .frames = made[1..2], .least = 33 },
        .{ .name = "grain", .frames = made[2..3], .least = 40 },
        .{ .name = "noise", .frames = made[3..4], .least = 38 },
        .{ .name = "gradient-cropped", .frames = made[4..5], .least = 40 },
        .{ .name = "edges-cropped", .frames = made[5..6], .least = 33 },
        .{ .name = "rows", .frames = &real, .least = 40 },
    };
    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);
    for (&cases) |*case| try check(vpb, case, &table);
    if (test_options.hevc_dump.len > 0) try dumpTable("table.txt", table.items);
}
