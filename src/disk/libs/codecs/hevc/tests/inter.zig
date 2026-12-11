// SPDX-License-Identifier: MIT
//! The H.265 encoder's host tests of P pictures, each stream read by
//! videoparse.library and decoded by the module's decoder as the encoder
//! reconstructed it: a smooth picture moved by whole, half and quarter
//! samples, whose prediction blocks' vectors must be the motion; a still
//! picture, whose P pictures come down to skipped units alone; a cut to
//! another picture, coded as an IDR picture, and half a picture new,
//! coded intra in a P slice; broad stripes panned fast at 1920 samples
//! across, no cut, and another picture after them, one; the H.264 test
//! clip's
//! pictures as P pictures against IDR pictures alone; and a GOP's IDR
//! pictures. With `-Dhevc-dump` the clip's two streams are written too
//! (encode.zig's `dump`).

const std = @import("std");
const sdk = @import("sdk");
const hevc = @import("hevccore");
const clip = @import("clip.zig");
const encode = @import("encode.zig");
const test_options = @import("test_options");
const videoencode = @import("videoencode");
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;
const Frame = encode.Frame;

const testing = std.testing;
const allocator = testing.allocator;

/// A smooth picture - waves of some 20 to 40 samples across, in luma and
/// either chroma plane - moved by `shift` quarter samples: what was at
/// (x, y) is at (x + shift[0] / 4, y + shift[1] / 4).
fn waves(width: u32, height: u32, shift: [2]i32) !Frame {
    const frame = try Frame.make(width, height);
    for (0..3) |plane| {
        // A chroma sample is two luma samples across.
        const scale: f64 = if (plane == 0) 1 else 2;
        const phase: f64 = @floatFromInt(plane);
        const plane_width = frame.widthOf(plane);
        for (0..frame.heightOf(plane)) |row| {
            for (0..plane_width) |column| {
                const x = @as(f64, @floatFromInt(column)) * scale - @as(f64, @floatFromInt(shift[0])) / 4;
                const y = @as(f64, @floatFromInt(row)) * scale - @as(f64, @floatFromInt(shift[1])) / 4;
                const value = 128 + 50 * @sin(x * 0.21 + y * 0.05 + phase) + 40 * @cos(y * 0.17 - x * 0.09) + 20 * @sin((x + y) * 0.13 + phase);
                frame.planes[plane][row * plane_width + column] = @intFromFloat(@round(std.math.clamp(value, 0, 255)));
            }
        }
    }
    return frame;
}

/// videoencode.library laid out on the host, for as long as an encoder
/// is.
const HostLibrary = struct { bytes: [videoencode.host_size]u8 align(8) = undefined };

/// An encoder for pictures of `options`, and the stream it makes.
const Run = struct {
    enc: *hevc.Encoder,
    library: *HostLibrary,
    vpb: *VideoParseBase,
    rbsp: []u8,
    unit: []u8,
    coded: encode.Coded = .{},
    made: usize = 0,

    fn start(vpb: *VideoParseBase, options: hevc.EncoderOptions, count: usize, env: hevc.Env) !Run {
        const library = try allocator.create(HostLibrary);
        errdefer allocator.destroy(library);
        var with_library = options;
        with_library.veb = videoencode.makeOnHost(&library.bytes);
        const enc = try hevc.Encoder.create(env, with_library);
        errdefer enc.destroy();
        const rbsp = try allocator.alloc(u8, enc.mostBytes());
        errdefer allocator.free(rbsp);
        const unit = try allocator.alloc(u8, enc.mostBytes() + 4096);
        errdefer allocator.free(unit);
        var run: Run = .{ .enc = enc, .library = library, .vpb = vpb, .rbsp = rbsp, .unit = unit };
        run.coded.reconstructions = try allocator.alloc(Frame, count);
        errdefer allocator.free(run.coded.reconstructions);
        run.coded.pictures = try allocator.alloc(hevc.EncoderCoded, count);
        return run;
    }

    /// `source` coded as the next picture: what the encoder made of it.
    fn add(run: *Run, source: *const Frame) !hevc.EncoderCoded {
        const picture = source.yuv();
        _ = try run.enc.begin(&picture);
        var out: sdk.videoparse.VideoBits = .{ .buffer = run.unit.ptr, .size = @intCast(run.unit.len) };
        const made = try hevc.stream.picture(run.vpb, run.enc, run.rbsp, &out, sdk.videoparse.VPNAL_START_CODE, true);
        try run.coded.stream.appendSlice(allocator, run.unit[0 .. out.bit_pos / 8]);
        run.coded.pictures[run.made] = made;
        run.coded.slice_bits += 8 * made.bytes;
        run.coded.reconstructions[run.made] = try encode.ofStore(run.enc.reconstruction(), source.width, source.height);
        run.made += 1;
        return made;
    }

    fn stop(run: *Run) void {
        for (run.coded.reconstructions[0..run.made]) |*frame| frame.free();
        allocator.free(run.coded.reconstructions);
        allocator.free(run.coded.pictures);
        run.coded.stream.deinit(allocator);
        allocator.free(run.rbsp);
        allocator.free(run.unit);
        run.enc.destroy();
        allocator.destroy(run.library);
    }

    /// The stream decoded: each picture as it was reconstructed.
    fn check(run: *Run, width: u32, height: u32) !void {
        var coded = run.coded;
        coded.reconstructions = run.coded.reconstructions[0..run.made];
        coded.pictures = run.coded.pictures[0..run.made];
        try encode.decodeAll(run.vpb, &coded, width, height);
    }
};

fn testEnv(ctx: *u8) hevc.Env {
    return .{ .ctx = ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
}

test "a picture moved by whole, half and quarter samples: its blocks' vectors are the motion" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    const width = 128;
    const height = 96;
    // In quarter samples: whole (8, -12), half (6, 2), quarter (-5, 7)
    // and (1, -3), and further, (36, -20). At QP 10 the reference is near
    // enough its source for the motion to predict best.
    const shifts = [_][2]i32{ .{ 8, -12 }, .{ 6, 2 }, .{ -5, 7 }, .{ 1, -3 }, .{ 36, -20 } };
    for (shifts) |shift| {
        const still = try waves(width, height, .{ 0, 0 });
        defer still.free();
        const moved = try waves(width, height, shift);
        defer moved.free();
        var run = try Run.start(rig.vpb, .{ .width = width, .height = height, .qp = 10 }, 2, testEnv(&ctx));
        defer run.stop();
        const first = try run.add(&still);
        const second = try run.add(&moved);
        try testing.expectEqual(hevc.EncoderKind.idr, first.kind);
        try testing.expectEqual(hevc.EncoderKind.p, second.kind);
        try testing.expect(second.bytes * 3 < first.bytes);
        // The content moved by `shift`: each block is found where it was,
        // `shift` back. The CTUs along the edges, where the content came
        // in from outside, are left out.
        const info = &run.enc.info;
        var y: u32 = 32;
        while (y < height - 32) : (y += 4) {
            var x: u32 = 32;
            while (x < width - 32) : (x += 4) {
                const field = info.mvf[info.at4(x, y)];
                try testing.expectEqual(@as(i8, 0), field.ref_idx[0]);
                try testing.expectEqual([2]i16{ @intCast(-shift[0]), @intCast(-shift[1]) }, field.mv[0]);
            }
        }
        try run.check(width, height);
    }
}

test "a still picture: its P pictures come down to skipped units alone" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    const width = 96;
    const height = 64;
    const still = try waves(width, height, .{ 0, 0 });
    defer still.free();
    var run = try Run.start(rig.vpb, .{ .width = width, .height = height, .qp = 26 }, 4, testEnv(&ctx));
    defer run.stop();
    const first = try run.add(&still);
    // The first P picture mends a little of what the IDR picture's
    // quantiser and filters did, and the reference then stays: skipped
    // units alone.
    const mending = try run.add(&still);
    try testing.expectEqual(hevc.EncoderKind.p, mending.kind);
    try testing.expect(mending.bytes * 10 < first.bytes);
    var all_skipped = false;
    for (0..2) |_| {
        const made = try run.add(&still);
        try testing.expectEqual(hevc.EncoderKind.p, made.kind);
        if (made.intra == 0 and made.inter == 0) {
            all_skipped = true;
            // Six CTUs of a skipped 32x32 unit each, their SAO off or
            // merged: a few bits each.
            try testing.expect(made.data_bits <= 6 * 8 + 8);
        }
    }
    try testing.expect(all_skipped);
    try run.check(width, height);
}

test "a cut codes an IDR picture, half a picture new intra units in a P slice" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    const width = 96;
    const height = 64;
    const before = try encode.madeUp(.edges, width, height, 2);
    defer before.free();
    const after = try encode.madeUp(.gradient, width, height, 1);
    defer after.free();
    // `before`'s upper half over `after`'s lower half.
    const half = try Frame.make(width, height);
    defer half.free();
    for (0..3) |plane| {
        const split = half.widthOf(plane) * (half.heightOf(plane) / 2);
        @memcpy(half.planes[plane][0..split], before.planes[plane][0..split]);
        @memcpy(half.planes[plane][split..], after.planes[plane][split..]);
    }
    var cut = try Run.start(rig.vpb, .{ .width = width, .height = height, .qp = 28 }, 2, testEnv(&ctx));
    defer cut.stop();
    _ = try cut.add(&before);
    try testing.expectEqual(hevc.EncoderKind.idr, (try cut.add(&after)).kind);
    try cut.check(width, height);
    var part = try Run.start(rig.vpb, .{ .width = width, .height = height, .qp = 28 }, 2, testEnv(&ctx));
    defer part.stop();
    _ = try part.add(&before);
    const made = try part.add(&half);
    try testing.expectEqual(hevc.EncoderKind.p, made.kind);
    try testing.expect(made.intra > 0);
    try part.check(width, height);
}

/// `frame`'s brightness broad stripes across, 64 samples apart, moved
/// `pan` samples left, over waves down; `scene` 1 another picture: slow
/// waves, without the stripes. Its colour grey.
fn striped(frame: *Frame, pan: f64, scene: u32) void {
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

test "broad stripes panned a quarter of their spacing a picture at 1920 samples across are P pictures, another picture after them an IDR picture" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    const width = 1920;
    const height = 64;
    var frames: [4]Frame = undefined;
    for (&frames, 0..) |*frame, index| {
        frame.* = try Frame.make(width, height);
        striped(frame, @floatFromInt(16 * index), if (index == 3) 1 else 0);
    }
    defer for (&frames) |*frame| frame.free();
    var run = try Run.start(rig.vpb, .{ .width = width, .height = height, .qp = 30 }, frames.len, testEnv(&ctx));
    defer run.stop();
    const kinds = [_]hevc.EncoderKind{ .idr, .p, .p, .idr };
    for (&frames, kinds) |*frame, kind| try testing.expectEqual(kind, (try run.add(frame)).kind);
    try run.check(width, height);
}

test "the clip's pictures as P pictures take fewer bits than as IDR pictures, at much the same PSNR; a GOP's IDR pictures" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var real: [6]Frame = undefined;
    try encode.rowsPictures(rig.vpb, &real);
    defer for (&real) |*frame| frame.free();
    var intra = try encode.codeWith(rig.vpb, &real, .{ .width = 128, .height = 128, .qp = 30, .gop = 1 });
    defer intra.free();
    var predicted = try encode.codeWith(rig.vpb, &real, .{ .width = 128, .height = 128, .qp = 30, .gop = 3 });
    defer predicted.free();
    try encode.decodeAll(rig.vpb, &predicted, 128, 128);
    try testing.expect(predicted.slice_bits * 3 < intra.slice_bits * 2);
    try testing.expect(predicted.mean_psnr_luma > intra.mean_psnr_luma - 1.5);
    const kinds = [_]hevc.EncoderKind{ .idr, .p, .p, .idr, .p, .p };
    for (predicted.pictures, kinds) |picture, kind| try testing.expectEqual(kind, picture.kind);
    if (test_options.hevc_dump.len > 0) {
        var table: std.ArrayList(u8) = .empty;
        defer table.deinit(allocator);
        try encode.dump("rows-p-qp30", &predicted, &table);
        try encode.dump("rows-i-qp30", &intra, &table);
        try encode.dumpTable("table-p.txt", table.items);
    }
}

test "the smallest pictures and ones not whole coding units, moving fast as P pictures, at every preset: decoded as reconstructed" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    // A coding unit cut to 2 x 2, one CTU cut to 18 x 10, and a picture
    // of two CTUs by two cut on both sides.
    for ([_][2]u32{ .{ 2, 2 }, .{ 18, 10 }, .{ 46, 58 } }) |size| {
        const width = size[0];
        const height = size[1];
        var frames: [4]Frame = undefined;
        var made: usize = 0;
        defer for (frames[0..made]) |*frame| frame.free();
        // Some 13 and 9 samples a picture: further than the smaller
        // pictures are wide, so that the vectors point past their edges.
        for (&frames, 0..) |*frame, index| {
            const step: i32 = @intCast(index);
            frame.* = try waves(width, height, .{ 53 * step, -37 * step });
            made += 1;
        }
        for ([_]hevc.EncoderPreset{ .fast, .medium, .slow }) |preset| {
            var run = try Run.start(rig.vpb, .{ .width = width, .height = height, .qp = 24, .preset = preset }, frames.len, testEnv(&ctx));
            defer run.stop();
            for (&frames) |*frame| _ = try run.add(frame);
            try run.check(width, height);
        }
    }
}
