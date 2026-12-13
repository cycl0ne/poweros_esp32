// SPDX-License-Identifier: MIT
//! The H.264 encoder's host tests on whole pictures: gradients, noise,
//! edges and pictures of `rows.h264` coded as IDR pictures at QP 22, 28
//! and 34, in Baseline (CAVLC), Main (CABAC) and High (CABAC, Intra_8x8
//! and 8x8 transforms), into an Annex B stream - its headers by the
//! stand-in writer (headers.zig) - which videoparse.library reads and
//! the module's decoder decodes. Each picture decoded is the encoder's
//! reconstruction byte for byte; at QP 22 its PSNR is 40 dB or more, but
//! for two kinds of picture whose bound is set by the standard's own
//! tools (the cases say which). What the other tests of the encoder
//! share is here too: pictures made up, a stream coded and decoded, the
//! PSNR.
//!
//! With `-Dh264-dump=<dir>` each stream is written there as
//! `<picture>-qp<NN>.h264`, its reconstruction, cut to the picture's
//! size, as `<picture>-qp<NN>.yuv` (I420), and a table of the slices'
//! bits and the PSNR of each as `table.txt` - what a decoder of its own
//! can be held against.

const std = @import("std");
const sdk = @import("sdk");
const rtg = sdk.rtg;
const vp = sdk.videoparse;
const utility = sdk.utility;
const h264 = @import("h264core");
const headers = @import("headers.zig");
const clip = @import("clip.zig");
const test_options = @import("test_options");
const videoencode = @import("videoencode");
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;
const allocator = testing.allocator;

const rows = @embedFile("rows.h264");

/// A picture in I420, its planes the picture's size.
pub const Frame = struct {
    width: u32,
    height: u32,
    planes: [3][]u8,

    pub fn make(width: u32, height: u32) !Frame {
        const luma = try allocator.alloc(u8, width * height);
        errdefer allocator.free(luma);
        const blue = try allocator.alloc(u8, width * height / 4);
        errdefer allocator.free(blue);
        const red = try allocator.alloc(u8, width * height / 4);
        return .{ .width = width, .height = height, .planes = .{ luma, blue, red } };
    }

    pub fn free(frame: *const Frame) void {
        for (frame.planes) |plane| allocator.free(plane);
    }

    pub fn yuv(frame: *const Frame) rtg.RtgYuv {
        return .{
            .y = frame.planes[0].ptr,
            .cb = frame.planes[1].ptr,
            .cr = frame.planes[2].ptr,
            .y_pitch = frame.width,
            .c_pitch = frame.width / 2,
            .layout = rtg.RTGYUV_I420,
        };
    }

    pub fn widthOf(frame: *const Frame, plane: usize) u32 {
        return if (plane == 0) frame.width else frame.width / 2;
    }

    pub fn heightOf(frame: *const Frame, plane: usize) u32 {
        return if (plane == 0) frame.height else frame.height / 2;
    }

    /// The part of a decoded store's planes the picture shows, copied.
    pub fn ofStore(store: *const h264.Store, width: u32, height: u32) !Frame {
        const frame = try make(width, height);
        for (0..3) |plane| {
            const plane_width = frame.widthOf(plane);
            for (0..frame.heightOf(plane)) |row| {
                @memcpy(frame.planes[plane][row * plane_width ..][0..plane_width], store.planes[plane][row * store.stride[plane] ..][0..plane_width]);
            }
        }
        return frame;
    }
};

pub const Kind = enum { gradient, noise, grain, edges };

/// A picture made up: a gradient across and down, noise over the whole
/// range, noise of three levels either way over a gradient (as a film's
/// grain), or blocks of black and white not aligned to the macroblocks.
pub fn madeUp(kind: Kind, width: u32, height: u32, seed: u64) !Frame {
    const frame = try Frame.make(width, height);
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    for (0..3) |plane| {
        const plane_width = frame.widthOf(plane);
        for (0..frame.heightOf(plane)) |row| {
            for (0..plane_width) |column| {
                const across: u32 = @intCast(column * 200 / plane_width);
                const down: u32 = @intCast(row * 40 / frame.heightOf(plane));
                const ramp: i32 = @intCast(16 + across + down - @as(u32, @intCast(plane)) * 8);
                const sample: i32 = switch (kind) {
                    .gradient => ramp,
                    .noise => random.int(u8),
                    .grain => ramp + random.intRangeAtMost(i32, -3, 3),
                    .edges => if (plane == 0)
                        (if ((column / 11 + row / 7) & 1 == 0) 16 else 235)
                    else if (column * 3 < plane_width) 90 else 170,
                };
                frame.planes[plane][row * plane_width + column] = @intCast(std.math.clamp(sample, 0, 255));
            }
        }
    }
    return frame;
}

/// The first pictures `rows.h264` shows, as many as `frames` holds.
pub fn rowsPictures(vpb: *VideoParseBase, frames: []Frame) !void {
    var ctx: u8 = 0;
    const env: h264.Env = .{ .ctx = &ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
    const dec = h264.Decoder.create(env) orelse return error.OutOfMemory;
    defer dec.destroy();
    var shown: usize = 0;
    errdefer for (frames[0..@min(shown, frames.len)]) |*frame| frame.free();
    var taken = Taker{ .dec = dec, .frames = frames, .shown = &shown, .width = 128, .height = 128 };
    try parseAll(vpb, dec, rows, &taken);
    if (shown < frames.len) return error.TooFewPictures;
}

/// What becomes of each picture a decoder shows.
pub const Taker = struct {
    dec: *h264.Decoder,
    /// Kept, as long as there is room.
    frames: []Frame = &.{},
    shown: *usize,
    width: u32,
    height: u32,
    /// Compared, and counted.
    expected: []const Frame = &.{},

    fn take(taker: *Taker) !bool {
        const store = taker.dec.next() orelse return false;
        defer taker.dec.release();
        const at = taker.shown.*;
        if (at < taker.frames.len) taker.frames[at] = try Frame.ofStore(store, taker.width, taker.height);
        if (taker.expected.len > 0) {
            if (at >= taker.expected.len) return error.TooManyPictures;
            const decoded = try Frame.ofStore(store, taker.width, taker.height);
            defer decoded.free();
            for (0..3) |plane| try testing.expectEqualSlices(u8, taker.expected[at].planes[plane], decoded.planes[plane]);
        }
        taker.shown.* = at + 1;
        return true;
    }
};

/// An Annex B stream read by videoparse.library in one packet and
/// decoded by `dec`; every picture shown handed to `taker`.
pub fn parseAll(vpb: *VideoParseBase, dec: *h264.Decoder, stream: []const u8, taker: *Taker) !void {
    var failure: i32 = 0;
    const tags = [_]utility.TagItem{ .{ .tag = vp.VPA_Slots, .data = h264.own_slots }, .{} };
    const parser = vpb.OpenVideoParser(vp.VPCODEC_H264, null, 0, &tags, &failure) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);
    const packet: vp.VideoPacket = .{ .data = stream.ptr, .bytes = @intCast(stream.len), .flags = vp.VPPKT_END };
    try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &packet));
    var event: vp.VideoEvent = .{};
    while (true) {
        while (dec.giveBack()) |slot| vpb.ReleaseVideoSlot(parser, slot);
        switch (vpb.NextVideoEvent(parser, &event)) {
            vp.VPERR_OK => try dec.event(&event),
            vp.VPERR_END => {
                dec.endOfStream();
                break;
            },
            vp.VPERR_FULL => if (!dec.makeRoom() and !try taker.take()) return error.Stuck,
            else => return error.Unexpected,
        }
        while (try taker.take()) {}
    }
    while (try taker.take()) {}
    while (dec.giveBack()) |slot| vpb.ReleaseVideoSlot(parser, slot);
    try testing.expectEqual(@as(u32, 0), dec.slice_errors);
}

/// The PSNR of `decoded`'s plane against `source`'s, in dB; 99 where
/// they are the same.
pub fn psnr(source: *const Frame, decoded: *const Frame, plane: usize) f64 {
    var squares: u64 = 0;
    for (source.planes[plane], decoded.planes[plane]) |was, now| {
        const difference: i64 = @as(i64, was) - now;
        squares += @intCast(difference * difference);
    }
    if (squares == 0) return 99;
    const mean = @as(f64, @floatFromInt(squares)) / @as(f64, @floatFromInt(source.planes[plane].len));
    return 10 * @log10(255.0 * 255.0 / mean);
}

/// A sequence of pictures coded into one stream.
pub const Coded = struct {
    stream: std.ArrayList(u8) = .empty,
    /// Each picture's reconstruction, cut to its size.
    reconstructions: []Frame = &.{},
    /// What the encoder said of each picture.
    pictures: []h264.EncoderCoded = &.{},
    /// The slices' RBSPs' bits, all together.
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

/// `sources`, of one size, coded at `qp` as one stream of IDR pictures
/// of `profile`.
fn codeAll(sources: []const Frame, qp: u8, profile: h264.EncoderProfile) !Coded {
    return codeWith(sources, .{ .width = sources[0].width, .height = sources[0].height, .qp = qp, .gop = 1, .profile = profile });
}

/// `sources`, of `options`' size, coded with `options` as one stream.
pub fn codeWith(sources: []const Frame, options: h264.EncoderOptions) !Coded {
    return codeOn(sources, options, null);
}

/// `codeWith`, the macroblocks analysed on `cores` too when given.
pub fn codeOn(sources: []const Frame, options: h264.EncoderOptions, cores: ?*const h264.Cores) !Coded {
    return codeEach(sources, null, options, cores);
}

/// `codeWith`, each picture shown at its time in `times`, in
/// microseconds (`frame_times`).
pub fn codeTimed(sources: []const Frame, times: []const i64, options: h264.EncoderOptions) !Coded {
    return codeEach(sources, times, options, null);
}

fn codeEach(sources: []const Frame, times: ?[]const i64, options: h264.EncoderOptions, cores: ?*const h264.Cores) !Coded {
    var ctx: u8 = 0;
    const env: h264.Env = .{ .ctx = &ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
    const width = options.width;
    const height = options.height;
    var library: [videoencode.host_size]u8 align(8) = undefined;
    var with_library = options;
    with_library.veb = videoencode.makeOnHost(&library);
    const enc = try h264.Encoder.create(env, with_library);
    defer enc.destroy();
    if (cores) |given| try enc.useCores(given);
    var coded: Coded = .{};
    errdefer coded.free();
    coded.reconstructions = try allocator.alloc(Frame, sources.len);
    var made: usize = 0;
    errdefer {
        for (coded.reconstructions[0..made]) |*frame| frame.free();
        allocator.free(coded.reconstructions);
        coded.reconstructions = &.{};
    }
    coded.pictures = try allocator.alloc(h264.EncoderCoded, sources.len);
    var luma_total: f64 = 0;
    for (sources, 0..) |*source, index| {
        const picture = source.yuv();
        if (times) |shown| enc.showAt(shown[index]);
        coded.pictures[index] = try headers.codedPicture(&coded.stream, allocator, enc, &picture);
        coded.slice_bits += 8 * coded.pictures[index].bytes;
        coded.reconstructions[index] = try Frame.ofStore(enc.reconstruction(), width, height);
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

/// `coded`'s stream read by videoparse.library and decoded: each picture
/// as the encoder reconstructed it, and all of them.
pub fn decodeAll(vpb: *VideoParseBase, coded: *const Coded, width: u32, height: u32) !void {
    var ctx: u8 = 0;
    const env: h264.Env = .{ .ctx = &ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
    const dec = h264.Decoder.create(env) orelse return error.OutOfMemory;
    defer dec.destroy();
    var shown: usize = 0;
    var taker = Taker{ .dec = dec, .shown = &shown, .width = width, .height = height, .expected = coded.reconstructions };
    try parseAll(vpb, dec, coded.stream.items, &taker);
    try testing.expectEqual(coded.reconstructions.len, shown);
}

/// The pictures a test codes, all of one size.
const Case = struct {
    name: []const u8,
    frames: []const Frame,
    /// The least PSNR at QP 22 of luma and chroma.
    least: f64,
};

/// `case` coded at QP 22, 28 and 34 in `profile`, each stream decoded as
/// it was reconstructed; the PSNR at QP 22 at least `case.least`, and
/// fewer bits the coarser the QP. A line of the table for each QP in
/// `table`.
fn check(vpb: *VideoParseBase, case: *const Case, profile: h264.EncoderProfile, table: *std.ArrayList(u8)) !void {
    var last_bits: usize = std.math.maxInt(usize);
    for ([_]u8{ 22, 28, 34 }) |qp| {
        var coded = try codeAll(case.frames, qp, profile);
        defer coded.free();
        try decodeAll(vpb, &coded, case.frames[0].width, case.frames[0].height);
        if (qp == 22) {
            try testing.expect(coded.psnr_luma >= case.least);
            try testing.expect(coded.psnr_chroma >= case.least);
        }
        try testing.expect(coded.slice_bits < last_bits);
        last_bits = coded.slice_bits;
        if (test_options.h264_dump.len > 0) {
            const name = try std.fmt.allocPrint(allocator, "{s}-{s}-qp{d}", .{ case.name, @tagName(profile), qp });
            defer allocator.free(name);
            try dump(name, &coded, table);
        }
    }
}

/// For `-Dh264-dump`: the stream as `<name>.h264`, the reconstruction
/// as `<name>.yuv`, and a line of the table.
pub fn dump(name: []const u8, coded: *const Coded, table: *std.ArrayList(u8)) !void {
    const io = testing.io;
    const directory = std.Io.Dir.cwd();
    const stream_path = try std.fmt.allocPrint(allocator, "{s}/{s}.h264", .{ test_options.h264_dump, name });
    defer allocator.free(stream_path);
    try directory.writeFile(io, .{ .sub_path = stream_path, .data = coded.stream.items });
    var pictures: std.ArrayList(u8) = .empty;
    defer pictures.deinit(allocator);
    for (coded.reconstructions) |*frame| {
        for (frame.planes) |plane| try pictures.appendSlice(allocator, plane);
    }
    const picture_path = try std.fmt.allocPrint(allocator, "{s}/{s}.yuv", .{ test_options.h264_dump, name });
    defer allocator.free(picture_path);
    try directory.writeFile(io, .{ .sub_path = picture_path, .data = pictures.items });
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

/// For `-Dh264-dump`: `table` written as `<name>`.
pub fn dumpTable(name: []const u8, table: []const u8) !void {
    const path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ test_options.h264_dump, name });
    defer allocator.free(path);
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = path, .data = table });
}

test "I pictures coded, read by videoparse.library and decoded as the encoder reconstructed them; 40 dB at QP 22" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    const vpb = rig.vpb;

    var real: [3]Frame = undefined;
    try rowsPictures(vpb, &real);
    defer for (&real) |*frame| frame.free();

    var made: [6]Frame = undefined;
    var count: usize = 0;
    defer for (made[0..count]) |*frame| frame.free();
    const shapes = [_]struct { kind: Kind, width: u32, height: u32 }{
        .{ .kind = .gradient, .width = 176, .height = 144 },
        .{ .kind = .edges, .width = 176, .height = 144 },
        .{ .kind = .grain, .width = 176, .height = 144 },
        .{ .kind = .noise, .width = 64, .height = 48 },
        // Not whole macroblocks: the stream's cropping.
        .{ .kind = .gradient, .width = 90, .height = 50 },
        .{ .kind = .edges, .width = 90, .height = 50 },
    };
    for (shapes, 0..) |shape, index| {
        made[index] = try madeUp(shape.kind, shape.width, shape.height, 0x4832_3634 + index);
        count += 1;
    }
    // Full-range noise leaves every coefficient large against the
    // quantiser's step, and dead-zone rounding then leaves a mean squared
    // error of step² / 9 - 39.6 dB at QP 22, whose step is 8. The edges
    // are 45 dB as reconstructed; the deblocking filter, which the
    // stream asks for, then takes them down to some 32 dB: where black
    // meets white three samples from a macroblock edge, the strong filter
    // (bS 4) of a side flat up to it reaches that third sample (p3, q3)
    // and blends it into the second.
    const cases = [_]Case{
        .{ .name = "gradient", .frames = made[0..1], .least = 40 },
        .{ .name = "edges", .frames = made[1..2], .least = 31 },
        .{ .name = "grain", .frames = made[2..3], .least = 40 },
        .{ .name = "noise", .frames = made[3..4], .least = 39 },
        .{ .name = "gradient-cropped", .frames = made[4..5], .least = 40 },
        .{ .name = "edges-cropped", .frames = made[5..6], .least = 31 },
        .{ .name = "rows", .frames = &real, .least = 40 },
    };
    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);
    for ([_]h264.EncoderProfile{ .baseline, .main, .high }) |profile| {
        for (&cases) |*case| try check(vpb, case, profile, &table);
    }
    if (test_options.h264_dump.len > 0) try dumpTable("table.txt", table.items);
}
