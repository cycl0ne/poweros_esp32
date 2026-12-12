// SPDX-License-Identifier: MIT
//! The H.264 encoder's host tests of P pictures, in Baseline (CAVLC),
//! Main (CABAC) and High (CABAC, 8x8 transforms), each stream read by
//! videoparse.library and decoded by the module's decoder as the encoder
//! reconstructed it: a smooth picture moved by whole, half and quarter
//! samples, whose macroblocks' vectors must be the motion; a still
//! picture, whose P pictures come down to P_Skip alone; a cut to another
//! picture, coded as an IDR picture, half a picture new, coded intra in
//! a P slice, and noise at QP 0, coded I_PCM in one; broad stripes
//! panned fast at 1920 samples across, no cut, and another picture after
//! them, one; `rows.h264`'s
//! pictures as P pictures against IDR pictures alone;
//! a GOP's IDR pictures and frame_num; and the same stream from one lane
//! and from several, at every speed.

const std = @import("std");
const sdk = @import("sdk");
const h264 = @import("h264core");
const headers = @import("headers.zig");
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
    enc: *h264.Encoder,
    library: *HostLibrary,
    coded: encode.Coded = .{},
    made: usize = 0,

    fn start(options: h264.EncoderOptions, count: usize, env: h264.Env) !Run {
        const library = try allocator.create(HostLibrary);
        errdefer allocator.destroy(library);
        var with_library = options;
        with_library.veb = videoencode.makeOnHost(&library.bytes);
        const enc = try h264.Encoder.create(env, with_library);
        errdefer enc.destroy();
        var run: Run = .{ .enc = enc, .library = library };
        run.coded.reconstructions = try allocator.alloc(Frame, count);
        errdefer allocator.free(run.coded.reconstructions);
        run.coded.pictures = try allocator.alloc(h264.EncoderCoded, count);
        return run;
    }

    /// `source` coded as the next picture: what the encoder made of it.
    fn add(run: *Run, source: *const Frame) !h264.EncoderCoded {
        const picture = source.yuv();
        const made = try headers.codedPicture(&run.coded.stream, allocator, run.enc, &picture);
        run.coded.pictures[run.made] = made;
        run.coded.slice_bits += 8 * made.bytes;
        run.coded.reconstructions[run.made] = try Frame.ofStore(run.enc.reconstruction(), source.width, source.height);
        run.made += 1;
        return made;
    }

    fn stop(run: *Run) void {
        for (run.coded.reconstructions[0..run.made]) |*frame| frame.free();
        allocator.free(run.coded.reconstructions);
        allocator.free(run.coded.pictures);
        run.coded.stream.deinit(allocator);
        run.enc.destroy();
        allocator.destroy(run.library);
    }

    /// The stream decoded: each picture as it was reconstructed.
    fn check(run: *Run, vpb: *VideoParseBase, width: u32, height: u32) !void {
        var coded = run.coded;
        coded.reconstructions = run.coded.reconstructions[0..run.made];
        try encode.decodeAll(vpb, &coded, width, height);
    }
};

fn testEnv(ctx: *u8) h264.Env {
    return .{ .ctx = ctx, .alloc = clip.TestMemory.alloc, .free = clip.TestMemory.free };
}

test "a picture moved by whole, half and quarter samples: its macroblocks' vectors are the motion" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    const width = 128;
    const height = 96;
    // In quarter samples: whole (8, -12), half (6, 2), quarter (-5, 7)
    // and (1, -3), and further, (36, -20) and (-30, -22). At QP 10 the
    // reference is near enough its source for the motion to predict best:
    // at a coarser QP a vector a quarter sample off can predict the
    // reference's errors better, and be chosen.
    const shifts = [_][2]i32{ .{ 8, -12 }, .{ 6, 2 }, .{ -5, 7 }, .{ 1, -3 }, .{ 36, -20 }, .{ -30, -22 } };
    for ([_]h264.EncoderProfile{ .baseline, .main, .high }) |profile| for (shifts) |shift| {
        const still = try waves(width, height, .{ 0, 0 });
        defer still.free();
        const moved = try waves(width, height, shift);
        defer moved.free();
        var run = try Run.start(.{ .width = width, .height = height, .qp = 10, .profile = profile }, 2, testEnv(&ctx));
        defer run.stop();
        const first = try run.add(&still);
        const second = try run.add(&moved);
        try testing.expectEqual(h264.EncoderKind.idr, first.kind);
        try testing.expectEqual(h264.EncoderKind.p, second.kind);
        try testing.expect(second.bytes * 3 < first.bytes);
        // The picture's content moved by `shift`: each macroblock is
        // found where it was, `shift` back. Those along the edges, where
        // the content came in from outside, are left out.
        const width_mbs = width / 16;
        const height_mbs = height / 16;
        for (1..height_mbs - 1) |mb_y| {
            for (1..width_mbs - 1) |mb_x| {
                const info = &run.enc.infos[mb_y * width_mbs + mb_x];
                try testing.expect(info.flags & h264.F_INTRA == 0);
                for (info.mv[0]) |mv| try testing.expectEqual([2]i16{ @intCast(-shift[0]), @intCast(-shift[1]) }, mv);
            }
        }
        try run.check(rig.vpb, width, height);
    };
}

test "a still picture: its P pictures come down to P_Skip alone" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    const width = 96;
    const height = 64;
    const still = try waves(width, height, .{ 0, 0 });
    defer still.free();
    const mbs = (width / 16) * (height / 16);
    for ([_]h264.EncoderProfile{ .baseline, .main, .high }) |profile| {
        try stillPictures(rig.vpb, &still, profile, mbs, testEnv(&ctx));
    }
}

fn stillPictures(vpb: *VideoParseBase, still: *const Frame, profile: h264.EncoderProfile, mbs: u32, env: h264.Env) !void {
    const width = still.width;
    const height = still.height;
    var run = try Run.start(.{ .width = width, .height = height, .qp = 26, .profile = profile }, 5, env);
    defer run.stop();
    const first = try run.add(still);
    // The first P picture mends a little of what the IDR picture's
    // quantiser and deblocking filter did - most of it is P_Skip, and it
    // takes a few bytes - and within three more the reference stays:
    // P_Skip alone.
    const mending = try run.add(still);
    try testing.expectEqual(h264.EncoderKind.p, mending.kind);
    try testing.expect(mending.skipped * 2 > mbs);
    try testing.expect(mending.bytes * 20 < first.bytes);
    var all_skipped = false;
    for (0..3) |_| {
        const made = try run.add(still);
        try testing.expectEqual(h264.EncoderKind.p, made.kind);
        if (made.skipped == mbs) {
            all_skipped = true;
            if (profile == .baseline) {
                // One mb_skip_run of 24, nine bits, and the trailing bits:
                // the stop bit and up to seven to the byte.
                try testing.expect(made.data_bits <= 9 + 8);
            } else {
                // The alignment's ones before the code; 24 skip flags
                // growing likelier and 24 end_of_slice_flags, sure ones
                // but the last, whose flush ends the code.
                try testing.expect(made.data_bits <= 7 + 24 + 10 + 8);
            }
        }
    }
    try testing.expect(all_skipped);
    try run.check(vpb, width, height);
}

test "a cut codes an IDR picture, half a picture new intra macroblocks in a P slice; noise at QP 0 codes I_PCM in one" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    {
        const width = 96;
        const height = 64;
        const before = try encode.madeUp(.edges, width, height, 2);
        defer before.free();
        const after = try encode.madeUp(.gradient, width, height, 1);
        defer after.free();
        // `before`'s upper half over `after`'s lower half.
        const half = try encode.Frame.make(width, height);
        defer half.free();
        for (0..3) |plane| {
            const split = half.widthOf(plane) * (half.heightOf(plane) / 2);
            @memcpy(half.planes[plane][0..split], before.planes[plane][0..split]);
            @memcpy(half.planes[plane][split..], after.planes[plane][split..]);
        }
        for ([_]h264.EncoderProfile{ .baseline, .main, .high }) |profile| {
            const options: h264.EncoderOptions = .{ .width = width, .height = height, .qp = 28, .profile = profile };
            var cut = try Run.start(options, 2, testEnv(&ctx));
            defer cut.stop();
            _ = try cut.add(&before);
            try testing.expectEqual(h264.EncoderKind.idr, (try cut.add(&after)).kind);
            try cut.check(rig.vpb, width, height);
            var part = try Run.start(options, 2, testEnv(&ctx));
            defer part.stop();
            _ = try part.add(&before);
            const made = try part.add(&half);
            try testing.expectEqual(h264.EncoderKind.p, made.kind);
            try testing.expect(made.intra * 3 >= (width / 16) * (height / 16));
            try part.check(rig.vpb, width, height);
        }
    }
    {
        const width = 48;
        const height = 32;
        const first = try encode.madeUp(.noise, width, height, 3);
        defer first.free();
        const second = try encode.madeUp(.noise, width, height, 4);
        defer second.free();
        for ([_]h264.EncoderProfile{ .baseline, .main, .high }) |profile| {
            var run = try Run.start(.{ .width = width, .height = height, .qp = 0, .profile = profile }, 2, testEnv(&ctx));
            defer run.stop();
            _ = try run.add(&first);
            const made = try run.add(&second);
            try testing.expectEqual(h264.EncoderKind.p, made.kind);
            var pcm: u32 = 0;
            for (run.enc.infos) |info| pcm += @intFromBool(info.flags & h264.F_PCM != 0);
            try testing.expect(pcm > 0);
            try run.check(rig.vpb, width, height);
        }
    }
}

/// `frame`'s brightness broad stripes across, 64 samples apart, moved
/// `pan` samples left, over waves down; `scene` 1 another picture: slow
/// waves, without the stripes. Its colour grey.
fn striped(frame: *const Frame, pan: f64, scene: u32) void {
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
    var run = try Run.start(.{ .width = width, .height = height, .qp = 30, .profile = .high }, frames.len, testEnv(&ctx));
    defer run.stop();
    const kinds = [_]h264.EncoderKind{ .idr, .p, .p, .idr };
    for (&frames, kinds) |*frame, kind| try testing.expectEqual(kind, (try run.add(frame)).kind);
    try run.check(rig.vpb, width, height);
}

test "rows.h264's pictures as P pictures: a fraction of IDR pictures' bits at the same QP, fewer bits and a better PSNR than six QPs coarser; fewer still with CABAC" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var real: [24]Frame = undefined;
    try encode.rowsPictures(rig.vpb, &real);
    defer for (&real) |*frame| frame.free();
    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);
    for ([_]u8{ 22, 28, 34 }) |qp| {
        var with_p = try encode.codeWith(&real, .{ .width = 128, .height = 128, .qp = qp });
        defer with_p.free();
        try encode.decodeAll(rig.vpb, &with_p, 128, 128);
        var all_i = try encode.codeWith(&real, .{ .width = 128, .height = 128, .qp = qp, .gop = 1 });
        defer all_i.free();
        try testing.expect(with_p.slice_bits * 2 < all_i.slice_bits);
        var coarser = try encode.codeWith(&real, .{ .width = 128, .height = 128, .qp = qp + 6, .gop = 1 });
        defer coarser.free();
        try testing.expect(with_p.slice_bits < coarser.slice_bits);
        try testing.expect(with_p.mean_psnr_luma > coarser.mean_psnr_luma);
        var with_cabac = try encode.codeWith(&real, .{ .width = 128, .height = 128, .qp = qp, .profile = .main });
        defer with_cabac.free();
        try encode.decodeAll(rig.vpb, &with_cabac, 128, 128);
        try testing.expect(with_cabac.slice_bits < with_p.slice_bits);
        if (test_options.h264_dump.len > 0) {
            for ([_]struct { name: []const u8, coded: *const encode.Coded }{ .{ .name = "p", .coded = &with_p }, .{ .name = "i", .coded = &all_i } }) |kind| {
                const name = try std.fmt.allocPrint(allocator, "rows-{s}-qp{d}", .{ kind.name, qp });
                defer allocator.free(name);
                try encode.dump(name, kind.coded, &table);
            }
        }
    }
    if (test_options.h264_dump.len > 0) try encode.dumpTable("table-p.txt", table.items);
}

/// Threads for the encoder's lanes: three workers, of which `workers`
/// are offered. A wait yields.
const Lanes = struct {
    cores: h264.Cores = undefined,
    jobs: [3]usize = @splat(0),
    args: [3]usize = @splat(0),
    threads: [3]std.Thread = undefined,
    quit: bool = false,

    fn of(ctx: *anyopaque) *Lanes {
        return @ptrCast(@alignCast(ctx));
    }
    fn run(ctx: *anyopaque, worker: u32, job: *const fn (*anyopaque) void, arg: *anyopaque) void {
        const lanes = of(ctx);
        lanes.args[worker] = @intFromPtr(arg);
        @atomicStore(usize, &lanes.jobs[worker], @intFromPtr(job), .seq_cst);
    }
    fn arm(_: *anyopaque, _: u32) void {}
    fn sleep(_: *anyopaque, _: u32) void {
        std.Thread.yield() catch {};
    }
    fn wake(_: *anyopaque) void {}
    fn work(lanes: *Lanes, index: usize) void {
        while (!@atomicLoad(bool, &lanes.quit, .acquire)) {
            const job = @atomicRmw(usize, &lanes.jobs[index], .Xchg, 0, .acq_rel);
            if (job == 0) {
                std.Thread.yield() catch {};
                continue;
            }
            const code: *const fn (*anyopaque) void = @ptrFromInt(job);
            code(@ptrFromInt(lanes.args[index]));
        }
    }
    fn start(lanes: *Lanes) !void {
        for (&lanes.threads, 0..) |*thread, index| thread.* = try std.Thread.spawn(.{}, work, .{ lanes, index });
    }
    fn stop(lanes: *Lanes) void {
        @atomicStore(bool, &lanes.quit, true, .seq_cst);
        for (lanes.threads) |thread| thread.join();
    }
    fn offer(lanes: *Lanes, workers: u32) *const h264.Cores {
        lanes.cores = .{ .ctx = lanes, .workers = workers, .run = run, .arm = arm, .sleep = sleep, .wake = wake };
        return &lanes.cores;
    }
};

test "one lane, two and four code the same stream: at every speed, in Baseline and High, and with the QP moved row by row" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var lanes: Lanes = .{};
    try lanes.start();
    defer lanes.stop();
    // Sixteen rows - rate control's QP follows the bits two rows behind -
    // of waves moving a little faster each picture.
    const width = 96;
    const height = 256;
    var pictures: [6]Frame = undefined;
    var made: usize = 0;
    defer for (pictures[0..made]) |*frame| frame.free();
    for (&pictures, 0..) |*frame, index| {
        const step: i32 = @intCast(index * index);
        frame.* = try waves(width, height, .{ 5 * step, -3 * step });
        made += 1;
    }
    const Way = struct { options: h264.EncoderOptions, decode: bool };
    var ways: [9]Way = undefined;
    var count: usize = 0;
    for (0..4) |speed| {
        for ([_]h264.EncoderProfile{ .baseline, .high }) |profile| {
            ways[count] = .{ .options = .{ .width = width, .height = height, .qp = 30, .gop = 5, .profile = profile, .speed = @intCast(speed) }, .decode = true };
            count += 1;
        }
    }
    ways[count] = .{ .options = .{ .width = width, .height = height, .gop = 5, .profile = .main, .rate_control = .average, .bit_rate = 400_000, .buffer_bits = 60_000, .row_qp = true }, .decode = true };
    count += 1;
    for (ways[0..count]) |way| {
        var alone = try encode.codeOn(&pictures, way.options, null);
        defer alone.free();
        if (way.decode) try encode.decodeAll(rig.vpb, &alone, width, height);
        for ([_]u32{ 1, 3 }) |workers| {
            var shared = try encode.codeOn(&pictures, way.options, lanes.offer(workers));
            defer shared.free();
            try testing.expectEqualSlices(u8, alone.stream.items, shared.stream.items);
        }
    }
}

test "a GOP: an IDR picture every gop pictures, frame_num counting from each and wrapping" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var real: [24]Frame = undefined;
    try encode.rowsPictures(rig.vpb, &real);
    defer for (&real) |*frame| frame.free();
    var ctx: u8 = 0;
    // frame_num has four bits: it wraps after 16 pictures.
    var run = try Run.start(.{ .width = 128, .height = 128, .qp = 30, .gop = 20 }, real.len, testEnv(&ctx));
    defer run.stop();
    for (&real, 0..) |*frame, index| {
        const made = try run.add(frame);
        const since = index % 20;
        try testing.expectEqual(if (since == 0) h264.EncoderKind.idr else h264.EncoderKind.p, made.kind);
        try testing.expectEqual(@as(u32, @intCast(since % 16)), run.enc.slice.frame_num);
        if (since == 0) try testing.expectEqual(@as(u32, @intCast(index / 20)), run.enc.slice.idr_pic_id);
    }
    try run.check(rig.vpb, 128, 128);
    if (test_options.h264_dump.len > 0) {
        var table: std.ArrayList(u8) = .empty;
        defer table.deinit(allocator);
        var coded = run.coded;
        coded.reconstructions = run.coded.reconstructions[0..run.made];
        try encode.dump("rows-gop20-qp30", &coded, &table);
    }
}

test "the smallest pictures and ones not whole macroblocks, moving fast as P pictures, at every speed and in each profile: decoded as reconstructed" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var ctx: u8 = 0;
    // A macroblock cut to 2 x 2, one cut to 18 x 10, and a picture of
    // three by four macroblocks cut on both sides.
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
        for (0..4) |speed| {
            for ([_]h264.EncoderProfile{ .baseline, .high }) |profile| {
                var run = try Run.start(.{ .width = width, .height = height, .qp = 24, .profile = profile, .speed = @intCast(speed) }, frames.len, testEnv(&ctx));
                defer run.stop();
                for (&frames) |*frame| _ = try run.add(frame);
                try run.check(rig.vpb, width, height);
            }
        }
    }
}
