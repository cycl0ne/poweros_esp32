// SPDX-License-Identifier: MIT
//! The H.264 encoder: pictures in, each coded as one I slice with CAVLC
//! at a fixed QP, its RBSP out; and the picture a decoder makes of it
//! kept, deblocked, for the pictures that will refer to it.
//!
//! **What the stream says** is in `sps`, `pps` and `slice`, the
//! parameter sets and the slice header as videoparse.library reads them:
//! 4:2:0 at 8 bits, frames, CAVLC, no 8x8 transform, flat scaling lists,
//! the deblocking filter on, one slice a picture at the encoder's QP.
//! Writing them is the header writer's: `encode` takes the buffer with
//! the slice header's bits already in it and writes the slice data after
//! them, then the trailing bits. The NAL unit around the RBSP - its
//! header byte and the emulation prevention bytes - is the header
//! writer's as well.
//!
//! **A picture** is copied first, into planes whole macroblocks wide and
//! high, its last column and row repeated into the rest; it may come in
//! NV12 or I420. Its macroblocks are coded in raster order, each by
//! intra.zig - chosen, quantised and reconstructed into `recon` - and
//! written by layer.zig. The encoder works through the decoder's own
//! records: an `mbm.Dec` placed on each macroblock finds its neighbours,
//! the `mbm.Mb` holds what the macroblock is as the decoder would read
//! it, and each macroblock's `MbInfo` is kept as the decoder keeps it.
//! Once all are coded the decoder's deblocking filter runs over the
//! reconstruction, which is then the decoded picture.
//!
//! Memory is the caller's (`Env`), all of it made when the encoder is.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const common = @import("../common.zig");
const Env = common.Env;
const Store = common.Store;
const MbInfo = common.MbInfo;
const params = @import("../params.zig");
const slice_mod = @import("../slice.zig");
const mbm = @import("../mb.zig");
const transform = @import("../transform.zig");
const deblock = @import("../deblock.zig");
const Writer = @import("writer.zig").Writer;
const intra = @import("intra.zig");
const layer = @import("layer.zig");

pub const Error = error{
    /// Memory ran out.
    NoMemory,
    /// The buffer is too small for the picture's slice.
    NoRoom,
    /// A size or a picture format the encoder does not take.
    Unsupported,
};

/// What an encoder is made for.
pub const Options = struct {
    /// The picture's size as shown, each even (4:2:0), at most 8192.
    width: u32,
    height: u32,
    /// The QP every macroblock is coded at, 0 to 51.
    qp: u8 = 26,
};

/// The bytes a macroblock takes at most: one that would take more than
/// I_PCM's 386 is sent as I_PCM.
const most_mb_bytes = 388;
/// Room behind the last macroblock for one being tried before it is
/// found to need I_PCM: CAVLC's worst case at 4:2:0 with levels no larger
/// than `cavlc.most_level` stays below it.
const trial_room = 2048;
/// Room for the slice header in front of the slice data.
const header_room = 64;

pub const Encoder = struct {
    env: Env,
    /// What the stream says: the parameter sets and the slice header,
    /// for the header writer, and what the decoder's records are read
    /// with.
    sps: params.Sps = .{},
    pps: params.Pps = .{},
    slice: slice_mod.Header = .{},
    width: u32,
    height: u32,
    width_mbs: u32,
    height_mbs: u32,
    qp: i32,
    scales: transform.Scales = undefined,
    /// The reconstruction: the picture as a decoder of the stream has it.
    recon: Store = .{},
    /// The picture being coded, padded to whole macroblocks.
    source_memory: [*]u8 = undefined,
    source_len: usize = 0,
    source: intra.Source = undefined,
    /// Each macroblock as the decoder keeps it, for the neighbours and
    /// the deblocking filter.
    infos: []MbInfo = &.{},
    /// The number of the slice being coded, never given twice: a
    /// macroblock of an earlier picture is no neighbour.
    slice_id: u32 = 0,
    dec: mbm.Dec = undefined,
    mb: mbm.Mb = .{},
    levels: intra.Levels = .{},
    work: intra.Work = .{},

    /// An encoder for pictures of `options`' size, in memory `env`
    /// gives.
    pub fn create(env: Env, options: Options) Error!*Encoder {
        if (options.width == 0 or options.height == 0 or options.width & 1 != 0 or options.height & 1 != 0 or
            options.width > 8192 or options.height > 8192 or options.qp > 51) return error.Unsupported;
        const bytes = env.alloc(env.ctx, @sizeOf(Encoder), false) orelse return error.NoMemory;
        const enc: *Encoder = @ptrCast(@alignCast(bytes));
        const width_mbs = (options.width + 15) / 16;
        const height_mbs = (options.height + 15) / 16;
        enc.* = .{
            .env = env,
            .width = options.width,
            .height = options.height,
            .width_mbs = width_mbs,
            .height_mbs = height_mbs,
            .qp = options.qp,
        };
        enc.describe();
        enc.scales.init(&enc.pps.scaling.m4, &enc.pps.scaling.m8);
        enc.allocate() catch |failure| {
            enc.destroy();
            return failure;
        };
        return enc;
    }

    /// What the stream says, as the header writer is to write it.
    fn describe(enc: *Encoder) void {
        const sps = &enc.sps;
        sps.valid = true;
        // Constrained Baseline: what every decoder takes.
        sps.profile_idc = 66;
        sps.constraint_flags = 0xC0;
        sps.level_idc = levelOf(enc.width_mbs * enc.height_mbs);
        sps.chroma_format_idc = 1;
        sps.log2_max_frame_num = 4;
        sps.poc_type = 2;
        sps.max_num_ref_frames = 1;
        sps.frame_mbs_only = true;
        sps.direct_8x8_inference = true;
        sps.width_mbs = enc.width_mbs;
        sps.height_map_units = enc.height_mbs;
        sps.crop_right = (enc.width_mbs * 16 - enc.width) / 2;
        sps.crop_bottom = (enc.height_mbs * 16 - enc.height) / 2;
        const pps = &enc.pps;
        pps.valid = true;
        pps.num_ref_idx_default = .{ 1, 1 };
        enc.slice = .{
            .nal_kind = 5,
            .nal_ref_idc = 3,
            .idr = true,
            .kind = .i,
            .all_same = true,
            .num_ref_idx = .{ 1, 1 },
            .qp = enc.qp,
            .qs = 26,
        };
    }

    /// The level of a picture of `mbs` macroblocks at up to 30 frames a
    /// second (table A-1) - without 1b to 1.3, whose bit rates are less
    /// than I pictures of their sizes take - and 5.2 for a picture larger
    /// than any level's. The bit rate is not weighed: a stream at a low
    /// QP may take more than its level says.
    fn levelOf(mbs: u32) u8 {
        const levels = [_]struct { frame_mbs: u32, mbs_per_second: u32, level: u8 }{
            .{ .frame_mbs = 99, .mbs_per_second = 1485, .level = 10 },
            .{ .frame_mbs = 396, .mbs_per_second = 11880, .level = 20 },
            .{ .frame_mbs = 792, .mbs_per_second = 19800, .level = 21 },
            .{ .frame_mbs = 1620, .mbs_per_second = 20250, .level = 22 },
            .{ .frame_mbs = 1620, .mbs_per_second = 40500, .level = 30 },
            .{ .frame_mbs = 3600, .mbs_per_second = 108000, .level = 31 },
            .{ .frame_mbs = 5120, .mbs_per_second = 216000, .level = 32 },
            .{ .frame_mbs = 8192, .mbs_per_second = 245760, .level = 40 },
            .{ .frame_mbs = 22080, .mbs_per_second = 589824, .level = 50 },
            .{ .frame_mbs = 36864, .mbs_per_second = 983040, .level = 51 },
        };
        for (levels) |entry| {
            if (mbs <= entry.frame_mbs and mbs * 30 <= entry.mbs_per_second) return entry.level;
        }
        return 52;
    }

    fn allocate(enc: *Encoder) Error!void {
        const env = enc.env;
        const width = enc.width_mbs * 16;
        const height = enc.height_mbs * 16;
        const luma = @as(usize, width) * height;
        const chroma = luma / 4;
        const len = luma + 2 * chroma;
        const memory = env.alloc(env.ctx, len, false) orelse return error.NoMemory;
        const store = &enc.recon;
        store.memory = memory;
        store.memory_len = len;
        store.planes = .{ memory, memory + luma, memory + luma + chroma };
        store.stride = .{ width, width / 2, width / 2 };
        store.width = .{ width, width / 2, width / 2 };
        store.height = .{ height, height / 2, height / 2 };
        store.fields = 3;
        store.frame_coded = true;
        store.uid = 1;
        enc.source_memory = env.alloc(env.ctx, len, false) orelse return error.NoMemory;
        enc.source_len = len;
        const source = enc.source_memory;
        enc.source = .{
            .planes = .{ source, source + luma, source + luma + chroma },
            .stride = .{ width, width / 2, width / 2 },
        };
        enc.infos = env.slice(MbInfo, enc.width_mbs * enc.height_mbs) orelse return error.NoMemory;
        for (enc.infos) |*info| info.* = .{};
    }

    pub fn destroy(enc: *Encoder) void {
        const env = enc.env;
        if (enc.recon.memory) |memory| env.free(env.ctx, memory, enc.recon.memory_len);
        if (enc.source_len != 0) env.free(env.ctx, enc.source_memory, enc.source_len);
        env.freeSlice(MbInfo, enc.infos);
        env.free(env.ctx, @ptrCast(enc), @sizeOf(Encoder));
    }

    /// The bytes `encode` needs in `out` at most, the slice header's
    /// included when it is no longer than 64 bytes.
    pub fn mostBytes(enc: *const Encoder) usize {
        return header_room + @as(usize, enc.width_mbs) * enc.height_mbs * most_mb_bytes + trial_room;
    }

    /// The picture as the decoder of the stream has it, deblocked: valid
    /// until the next `encode`.
    pub fn reconstruction(enc: *const Encoder) *const Store {
        return &enc.recon;
    }

    /// `picture` coded as one I slice: `out` holds the slice header's
    /// first `header_bits` bits already, and the slice data follows them,
    /// then the trailing bits; the slice's RBSP's length in bytes.
    /// `picture` is the encoder's size, 8 bits deep, NV12 or I420.
    pub fn encode(enc: *Encoder, picture: *const rtg.RtgYuv, out: []u8, header_bits: usize) Error!usize {
        if (picture.depth != 8) return error.Unsupported;
        if (picture.layout != rtg.RTGYUV_NV12 and picture.layout != rtg.RTGYUV_I420) return error.Unsupported;
        enc.copySource(picture);
        enc.slice_id += 1;
        enc.dec = .{
            .sps = &enc.sps,
            .pps = &enc.pps,
            .hdr = &enc.slice,
            .infos = enc.infos,
            .width = enc.width_mbs,
            .mbaff = false,
            .field_pic = false,
            .cat = 1,
            .mbh_c = 8,
            .slice_id = enc.slice_id,
            .scales = &enc.scales,
        };
        const d = &enc.dec;
        d.qp = enc.slice.qp;
        var writer = Writer.after(out, header_bits);
        for (0..enc.height_mbs) |mb_y| {
            for (0..enc.width_mbs) |mb_x| {
                d.mb_x = @intCast(mb_x);
                d.mb_y = @intCast(mb_y);
                d.xy = d.mb_y * enc.width_mbs + d.mb_x;
                d.field = false;
                d.neighbours();
                const coding: intra.Coding = .{
                    .dec = d,
                    .mb = &enc.mb,
                    .store = &enc.recon,
                    .source = &enc.source,
                    .scales = &enc.scales,
                    .levels = &enc.levels,
                    .work = &enc.work,
                    .qp = enc.qp,
                };
                const mark = writer;
                intra.code(&coding);
                layer.write(&writer, d, &enc.mb, &enc.levels);
                if (writer.position() - mark.position() >= layer.pcmBits(mark.position())) {
                    writer = mark;
                    intra.pcm(&coding);
                    layer.writePcm(&writer, d, &enc.source);
                }
                enc.keep(d.xy);
                d.qp = enc.mb.qp;
            }
            if (writer.overflow) return error.NoRoom;
        }
        const len = writer.finish();
        if (writer.overflow) return error.NoRoom;
        enc.filter();
        return len;
    }

    /// What later macroblocks and the deblocking filter need of the
    /// macroblock just coded, as the decoder keeps it.
    fn keep(enc: *Encoder, xy: u32) void {
        const m = &enc.mb;
        const info = &enc.infos[xy];
        const pcm = m.kind == .ipcm;
        // The deblocking filter takes I_PCM's QP as 0.
        const qp: i32 = if (pcm) 0 else m.qp;
        info.* = .{
            .slice = enc.slice_id,
            .kind = m.kind,
            .flags = common.F_INTRA | common.F_DONE | (if (pcm) common.F_PCM else 0),
            .qp = @intCast(qp),
            .qpc = .{
                @intCast(mbm.chromaQp(qp, enc.pps.chroma_qp_offset[0], 0)),
                @intCast(mbm.chromaQp(qp, enc.pps.chroma_qp_offset[1], 0)),
            },
            .cbp = m.cbp,
            .chroma_mode = m.chroma_mode,
            .cbf_dc = m.cbf_dc,
            .i_modes = m.i_modes,
            .nnz = m.nnz,
            .filter = enc.slice.disable_deblocking,
            .alpha_off = enc.slice.alpha_offset,
            .beta_off = enc.slice.beta_offset,
        };
    }

    /// The decoder's deblocking filter over the reconstruction.
    fn filter(enc: *Encoder) void {
        const db: deblock.Db = .{
            .store = &enc.recon,
            .infos = enc.infos,
            .width = enc.width_mbs,
            .rows = enc.height_mbs,
            .mbaff = false,
            .field_pic = false,
            .bottom = false,
            .first_slice = enc.slice_id,
            .cat = 1,
            .mbh_c = 8,
            .depth_y = 8,
            .depth_c = 8,
        };
        deblock.Deblock(u8).picture(&db);
        enc.recon.progress = enc.height_mbs;
    }

    /// The picture copied into `source`, its last column and row repeated
    /// out to whole macroblocks.
    fn copySource(enc: *Encoder, picture: *const rtg.RtgYuv) void {
        const width = enc.width;
        const height = enc.height;
        const stride = enc.source.stride[0];
        const luma = enc.source_memory;
        for (0..enc.height_mbs * 16) |row| {
            const from = picture.y + @as(usize, @min(row, height - 1)) * picture.y_pitch;
            const to = luma + row * stride;
            @memcpy(to[0..width], from[0..width]);
            @memset(to[width..stride], from[width - 1]);
        }
        const half_width = width / 2;
        const half_height = height / 2;
        const chroma_stride = enc.source.stride[1];
        const cb = luma + stride * enc.height_mbs * 16;
        const cr = cb + chroma_stride * enc.height_mbs * 8;
        for (0..enc.height_mbs * 8) |row| {
            const line: usize = @min(row, half_height - 1);
            const to_cb = cb + row * chroma_stride;
            const to_cr = cr + row * chroma_stride;
            if (picture.layout == rtg.RTGYUV_NV12) {
                const from = picture.cb + line * picture.c_pitch;
                for (0..half_width) |x| {
                    to_cb[x] = from[2 * x];
                    to_cr[x] = from[2 * x + 1];
                }
            } else {
                @memcpy(to_cb[0..half_width], (picture.cb + line * picture.c_pitch)[0..half_width]);
                @memcpy(to_cr[0..half_width], (picture.cr.? + line * picture.c_pitch)[0..half_width]);
            }
            @memset(to_cb[half_width..chroma_stride], to_cb[half_width - 1]);
            @memset(to_cr[half_width..chroma_stride], to_cr[half_width - 1]);
        }
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const vp = sdk.videoparse;
const Decoder = @import("../decoder.zig").Decoder;

const TestMemory = struct {
    fn alloc(_: *anyopaque, len: usize, clear: bool) ?[*]u8 {
        const memory = testing.allocator.alignedAlloc(u8, .@"16", len) catch return null;
        if (clear) @memset(memory, 0);
        return memory.ptr;
    }
    fn free(_: *anyopaque, memory: [*]u8, len: usize) void {
        const block: []align(16) u8 = @alignCast(memory[0..len]);
        testing.allocator.free(block);
    }
};

/// `slice_data`, without a header, handed to the decoder as the events
/// videoparse.library would give for the encoder's parameter sets and
/// slice header; the decoded picture's planes compared with the
/// encoder's reconstruction.
fn decodeAndCompare(enc: *Encoder, dec: *Decoder, slice_data: []const u8, uid: u32) !void {
    const sequence: vp.VideoSequence = .{ .h264_sps = &enc.sps };
    try dec.event(&.{ .kind = vp.VPEV_SEQUENCE, .sequence = &sequence });
    const picture: vp.VideoPicture = .{ .slot = 0, .structure = 3, .idr = true, .reference = true, .uid = uid, .h264_sps = &enc.sps, .h264_pps = &enc.pps };
    try dec.event(&.{ .kind = vp.VPEV_PICTURE, .slot = 0, .picture = &picture });
    const slice: vp.VideoSlice = .{ .rbsp = slice_data.ptr, .rbsp_bytes = @intCast(slice_data.len), .h264 = &enc.slice };
    try dec.event(&.{ .kind = vp.VPEV_SLICE, .slice = &slice });
    try dec.event(&.{ .kind = vp.VPEV_DECODE });
    try dec.event(&.{ .kind = vp.VPEV_SHOW, .slot = 0 });
    const decoded = dec.next() orelse return error.NoPicture;
    try testing.expectEqual(@as(u32, 0), dec.slice_errors);
    const mine = enc.reconstruction();
    for (0..3) |plane| {
        const len = mine.stride[plane] * mine.height[plane];
        try testing.expectEqualSlices(u8, mine.planes[plane][0..len], decoded.planes[plane][0..len]);
    }
    dec.release();
    try dec.event(&.{ .kind = vp.VPEV_FREE, .slot = 0 });
    while (dec.giveBack()) |_| {}
}

test "slices of gradients, noise and edges decoded by the decoder as they were reconstructed, NV12 and I420, I_PCM among them" {
    var ctx: u8 = 0;
    const env: Env = .{ .ctx = &ctx, .alloc = TestMemory.alloc, .free = TestMemory.free };
    const width = 72;
    const height = 40;
    var luma: [width * height]u8 = undefined;
    var nv12: [width * height / 2]u8 = undefined;
    var cb: [width * height / 4]u8 = undefined;
    var cr: [width * height / 4]u8 = undefined;
    var prng = std.Random.DefaultPrng.init(264);
    const random = prng.random();
    const dec = Decoder.create(env) orelse return error.OutOfMemory;
    defer dec.destroy();
    var uid: u32 = 1;
    for ([_]u8{ 0, 10, 22, 34, 51 }) |qp| {
        const enc = try Encoder.create(env, .{ .width = width, .height = height, .qp = qp });
        defer enc.destroy();
        const out = try testing.allocator.alloc(u8, enc.mostBytes());
        defer testing.allocator.free(out);
        for (0..3) |kind| {
            for (0..height) |y| {
                for (0..width) |x| {
                    luma[y * width + x] = switch (kind) {
                        0 => @intCast((x * 3 + y * 2) & 255),
                        1 => random.int(u8),
                        else => if ((x / 9 + y / 7) & 1 == 0) 16 else 235,
                    };
                }
            }
            for (0..height / 2) |y| {
                for (0..width / 2) |x| {
                    const blue: u8 = switch (kind) {
                        0 => @intCast(64 + x * 2),
                        1 => random.int(u8),
                        else => if (x < width / 4) 90 else 200,
                    };
                    const red: u8 = @intCast((y * 11 + x) & 255);
                    cb[y * width / 2 + x] = blue;
                    cr[y * width / 2 + x] = red;
                    nv12[y * width + 2 * x] = blue;
                    nv12[y * width + 2 * x + 1] = red;
                }
            }
            const as_nv12: rtg.RtgYuv = .{ .y = &luma, .cb = &nv12, .y_pitch = width, .c_pitch = width, .layout = rtg.RTGYUV_NV12 };
            const as_i420: rtg.RtgYuv = .{ .y = &luma, .cb = &cb, .cr = &cr, .y_pitch = width, .c_pitch = width / 2, .layout = rtg.RTGYUV_I420 };
            for ([_]*const rtg.RtgYuv{ &as_nv12, &as_i420 }) |picture| {
                const len = try enc.encode(picture, out, 0);
                try decodeAndCompare(enc, dec, out[0..len], uid);
                uid += 1;
                var pcm: u32 = 0;
                for (enc.infos) |info| pcm += @intFromBool(info.kind == .ipcm);
                // Noise at QP 0 is worth more bits than its samples, a
                // gradient at any QP far fewer.
                if (kind == 1 and qp == 0) try testing.expect(pcm > 0);
                if (kind == 0) try testing.expectEqual(@as(u32, 0), pcm);
            }
        }
    }
}
