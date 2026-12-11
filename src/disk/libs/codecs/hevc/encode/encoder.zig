// SPDX-License-Identifier: MIT
//! The H.265 encoder: pictures in, each coded as an IDR picture of one
//! slice segment of CABAC, its RBSP out; and the picture a decoder makes
//! of it kept, filtered.
//!
//! **What the stream says** is in `vps`, `sps`, `pps` and `slice`, the
//! structures videoparse.library reads and writes: Main profile, 4:2:0
//! at 8 bits, frames, CTUs of 32x32 with coding units down to 8x8 and
//! transform blocks from 32x32 to 4x4 one split below their unit, SAO
//! and the deblocking filter on, flat scaling, one slice a picture. The
//! coded size is the picture's rounded up to 8, the rest cut off by the
//! conformance window. `begin` takes a picture and says how it is coded
//! in `slice`; whoever writes the stream (stream.zig) writes the slice
//! segment header (and, before an IDR picture, the parameter sets) from
//! it; `encode` takes the buffer with the header's bits in it - the
//! header ends on a byte - and writes the slice data after them, its
//! trailing bits last.
//!
//! **32x32 CTUs**: a 64x64 CTU saves a few per cent at high resolutions,
//! where large flat areas are common, but every quadtree decision then
//! has a level more to try, and the decoder's records and the encoder's
//! work buffers are made for 32x32 units.
//!
//! **A picture** is coded in three passes over its CTUs. The first
//! decides each CTU and reconstructs it (analyse.zig), keeping its coding
//! units and their levels. Then the decoder's deblocking filter runs over
//! every row, the SAO of each CTB is chosen against the source (sao.zig)
//! and the decoder's SAO applied. Last the slice data is written: each
//! CTU's SAO and coding units by the syntax writer (syntax.zig) into the
//! arithmetic coder (cabac.zig). The contexts the first pass weighed bits
//! with are the ones the third writes them with, for the SAO's contexts
//! are its own.
//!
//! **The QP** is constant: every CTU is coded at the QP asked for.
//!
//! Memory is the caller's (`Env`), all of it made with the encoder: two
//! pictures - the one being coded and the last one, which swap - the
//! source, the decoder's records of a picture, and the coding units and
//! levels of a picture.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const hevc = sdk.videoparse.hevc;
const common = @import("../common.zig");
const Env = common.Env;
const Store = common.Store;
const picture = @import("../picture.zig");
const ctu = @import("../ctu.zig");
const filter = @import("../filter.zig");
const cabac = @import("../cabac.zig");
const transform = @import("../transform.zig");
const syntax = @import("syntax.zig");
const encabac = @import("cabac.zig");
const analyse = @import("analyse.zig");
const sao = @import("sao.zig");
const cost = @import("cost.zig");

pub const Error = error{
    /// Memory ran out.
    NoMemory,
    /// The buffer is too small for the picture's slice segment.
    NoRoom,
    /// A size, a picture format or a setting the encoder does not take.
    Unsupported,
    /// `encode` without a picture `begin` took.
    NoPicture,
};

pub const Preset = analyse.Preset;

/// What an encoder is made for.
pub const Options = struct {
    /// The picture's size as shown, each even (4:2:0), at most 8192.
    width: u32,
    height: u32,
    /// The QP, 0 to 51.
    qp: u8 = 26,
    /// Pictures a second, `rate_num / rate_den`.
    rate_num: u32 = 25,
    rate_den: u32 = 1,
    /// How hard the decisions look (analyse.zig).
    preset: Preset = .medium,
};

pub const Kind = enum {
    /// An IDR picture: an I slice, the decoder starts anew.
    idr,
};

/// What `begin` decided for a picture, as `slice` says it too.
pub const Plan = struct {
    kind: Kind,
    /// The slice's QP.
    qp: i32,
    /// PicOrderCntVal: 0, an IDR picture's.
    poc: u32,
};

/// What `encode` made of a picture.
pub const Coded = struct {
    kind: Kind,
    /// The slice segment's RBSP in bytes, its header's included.
    bytes: usize,
    /// The bits of its slice data, without the header's.
    data_bits: usize,
    /// The slice's QP.
    qp: i32,
    /// Its coding units.
    intra: u32 = 0,
};

/// Room for the slice segment header in front of the data.
const header_room = 64;
/// log2 of the CTU, and of the least coding unit.
const log2_ctb: u3 = 5;
const log2_min_cb: u3 = 3;

pub const Encoder = struct {
    env: Env,
    vps: hevc.HevcVps = .{},
    sps: hevc.HevcSps = .{},
    pps: hevc.HevcPps = .{},
    slice: hevc.HevcSliceHeader = .{},
    width: u32,
    height: u32,
    qp: i32,
    preset: Preset,
    stores: [2]Store = .{ .{}, .{} },
    current: u1 = 0,
    uid: u32 = 0,
    source_memory: [*]u8 = undefined,
    source_len: usize = 0,
    source: analyse.Source = undefined,
    info: picture.Info = .{},
    filter: filter.Filter = .{},
    st: ctu.State = .{},
    scales: transform.Scales = undefined,
    lists: picture.Lists = .{},
    /// The coding units and levels of the picture, and its CTUs' SAO.
    units: []syntax.Cu = &.{},
    levels: []i16 = &.{},
    saos: []syntax.Sao = &.{},
    work: ?*analyse.Work = null,
    plan: ?Plan = null,

    /// An encoder for pictures of `options`' size, in memory `env`
    /// gives.
    pub fn create(env: Env, options: Options) Error!*Encoder {
        if (options.width == 0 or options.height == 0 or options.width & 1 != 0 or options.height & 1 != 0 or
            options.width > 8192 or options.height > 8192 or options.qp > 51 or
            options.rate_num == 0 or options.rate_den == 0) return error.Unsupported;
        const bytes = env.alloc(env.ctx, @sizeOf(Encoder), false) orelse return error.NoMemory;
        const enc: *Encoder = @ptrCast(@alignCast(bytes));
        enc.* = .{
            .env = env,
            .width = options.width,
            .height = options.height,
            .qp = options.qp,
            .preset = options.preset,
        };
        enc.describe(options);
        enc.scales.init(null);
        enc.allocate() catch |failure| {
            enc.destroy();
            return failure;
        };
        return enc;
    }

    /// The parameter sets, as the stream is to say them.
    fn describe(enc: *Encoder, options: Options) void {
        const coded_width = (enc.width + 7) & ~@as(u32, 7);
        const coded_height = (enc.height + 7) & ~@as(u32, 7);
        const samples_per_second = @as(u64, coded_width) * coded_height * options.rate_num / options.rate_den;
        const level = levelOf(@as(u64, coded_width) * coded_height, coded_width, coded_height, samples_per_second, 0, 0);
        const sps = &enc.sps;
        sps.* = .{
            .valid = true,
            .profile_idc = 1,
            .profile_compat = 0x6,
            .constraint_flags = .{ 0x90, 0, 0, 0, 0, 0 },
            .level_idc = level,
            .chroma_format_idc = 1,
            .width = coded_width,
            .height = coded_height,
            .conf_right = (coded_width - enc.width) / 2,
            .conf_bottom = (coded_height - enc.height) / 2,
            .log2_max_poc_lsb = 8,
            .max_dec_pic_buffering = 1,
            .log2_min_cb = log2_min_cb,
            .log2_ctb = log2_ctb,
            .log2_min_tb = 2,
            .log2_max_tb = 5,
            .max_th_depth_inter = 1,
            .max_th_depth_intra = 1,
            .sao = true,
            .strong_intra_smoothing = true,
            .timing = true,
            .num_units_in_tick = options.rate_den,
            .time_scale = options.rate_num,
        };
        enc.vps = .{
            .valid = true,
            .profile_idc = 1,
            .profile_compat = 0x6,
            .constraint_flags = .{ 0x90, 0, 0, 0, 0, 0 },
            .level_idc = level,
            .max_dec_pic_buffering = 1,
            .timing = true,
            .num_units_in_tick = options.rate_den,
            .time_scale = options.rate_num,
        };
        enc.pps = .{
            .valid = true,
            .num_ref_idx_default = .{ 1, 1 },
            .init_qp = 26,
        };
        enc.pps.column_width = @splat(0);
        enc.pps.row_height = @splat(0);
    }

    /// general_level_idc (Table A.8, Main tier): the least level whose
    /// picture size, width and height, sample rate, bit rate and buffer
    /// take the stream; 6.2 past all of them. Without a bit rate the
    /// bit rate is not weighed.
    fn levelOf(samples: u64, width: u32, height: u32, per_second: u64, bit_rate: u64, buffer: u64) u8 {
        const levels = [_]struct { idc: u8, size: u64, per_second: u64, kbits: u64, buffer_kbits: u64 }{
            .{ .idc = 30, .size = 36_864, .per_second = 552_960, .kbits = 128, .buffer_kbits = 350 },
            .{ .idc = 60, .size = 122_880, .per_second = 3_686_400, .kbits = 1_500, .buffer_kbits = 1_500 },
            .{ .idc = 63, .size = 245_760, .per_second = 7_372_800, .kbits = 3_000, .buffer_kbits = 3_000 },
            .{ .idc = 90, .size = 552_960, .per_second = 16_588_800, .kbits = 6_000, .buffer_kbits = 6_000 },
            .{ .idc = 93, .size = 983_040, .per_second = 33_177_600, .kbits = 10_000, .buffer_kbits = 10_000 },
            .{ .idc = 120, .size = 2_228_224, .per_second = 66_846_720, .kbits = 12_000, .buffer_kbits = 12_000 },
            .{ .idc = 123, .size = 2_228_224, .per_second = 133_693_440, .kbits = 20_000, .buffer_kbits = 20_000 },
            .{ .idc = 150, .size = 8_912_896, .per_second = 267_386_880, .kbits = 25_000, .buffer_kbits = 25_000 },
            .{ .idc = 153, .size = 8_912_896, .per_second = 534_773_760, .kbits = 40_000, .buffer_kbits = 40_000 },
            .{ .idc = 156, .size = 8_912_896, .per_second = 1_069_547_520, .kbits = 60_000, .buffer_kbits = 60_000 },
            .{ .idc = 180, .size = 35_651_584, .per_second = 1_069_547_520, .kbits = 60_000, .buffer_kbits = 60_000 },
            .{ .idc = 183, .size = 35_651_584, .per_second = 2_139_095_040, .kbits = 120_000, .buffer_kbits = 120_000 },
        };
        for (levels) |entry| {
            // A side may be no longer than sqrt(8 * MaxLumaPs).
            const side = @sqrt(8.0 * @as(f64, @floatFromInt(entry.size)));
            if (samples > entry.size or @as(f64, @floatFromInt(width)) > side or @as(f64, @floatFromInt(height)) > side) continue;
            if (per_second > entry.per_second) continue;
            if (bit_rate > entry.kbits * 1000 or buffer > entry.buffer_kbits * 1000) continue;
            return entry.idc;
        }
        return 186;
    }

    fn allocate(enc: *Encoder) Error!void {
        const env = enc.env;
        const width = enc.sps.width;
        const height = enc.sps.height;
        const luma = @as(usize, width) * height;
        const chroma = luma / 4;
        const len = luma + 2 * chroma;
        for (&enc.stores) |*store| {
            const memory = env.alloc(env.ctx, len, true) orelse return error.NoMemory;
            store.memory = memory;
            store.memory_len = len;
            store.planes = .{ memory, memory + luma, memory + luma + chroma };
            store.stride = .{ width, width / 2, width / 2 };
            store.width = .{ width, width / 2, width / 2 };
            store.height = .{ height, height / 2, height / 2 };
            store.format = .{
                .width = enc.width,
                .height = enc.height,
                .chroma_format = 1,
                .depth_y = 8,
                .depth_c = 8,
            };
        }
        enc.source_memory = env.alloc(env.ctx, len, false) orelse return error.NoMemory;
        enc.source_len = len;
        const source = enc.source_memory;
        enc.source = .{
            .planes = .{ source, source + luma, source + luma + chroma },
            .stride = .{ width, width / 2, width / 2 },
        };
        if (!enc.info.alloc(env, &enc.sps) or !enc.filter.alloc(env, &enc.sps)) return error.NoMemory;
        const ctbs = enc.sps.widthCtbs() * enc.sps.heightCtbs();
        enc.units = env.slice(syntax.Cu, (luma >> 6) + 1) orelse return error.NoMemory;
        enc.levels = env.slice(i16, len + 4096) orelse return error.NoMemory;
        enc.saos = env.slice(syntax.Sao, ctbs) orelse return error.NoMemory;
        const work_bytes = env.alloc(env.ctx, @sizeOf(analyse.Work), false) orelse return error.NoMemory;
        const work: *analyse.Work = @ptrCast(@alignCast(work_bytes));
        work.* = .{};
        enc.work = work;
    }

    pub fn destroy(enc: *Encoder) void {
        const env = enc.env;
        for (&enc.stores) |*store| {
            if (store.memory) |memory| env.free(env.ctx, memory, store.memory_len);
        }
        if (enc.source_len != 0) env.free(env.ctx, enc.source_memory, enc.source_len);
        enc.info.free(env);
        enc.filter.free(env);
        env.freeSlice(syntax.Cu, enc.units);
        env.freeSlice(i16, enc.levels);
        env.freeSlice(syntax.Sao, enc.saos);
        if (enc.work) |work| env.free(env.ctx, @ptrCast(work), @sizeOf(analyse.Work));
        env.free(env.ctx, @ptrCast(enc), @sizeOf(Encoder));
    }

    /// The bytes `encode` needs in `out` at most, the slice segment
    /// header's included when it is no longer than 64 bytes: a picture's
    /// samples at 8 bits a sample, twice over - what no coding comes near.
    pub fn mostBytes(enc: *const Encoder) usize {
        return header_room + 2 * @as(usize, enc.sps.width) * enc.sps.height * 3 / 2 + 1024;
    }

    /// The picture as the decoder of the stream has it, filtered: the
    /// last one `encode` coded, valid until the next `encode`.
    pub fn reconstruction(enc: *const Encoder) *const Store {
        return &enc.stores[enc.current ^ 1];
    }

    /// `picture` taken to be coded next, as an IDR picture at the QP: said
    /// in `slice`. `picture` is the encoder's size, 8 bits deep, NV12 or
    /// I420; it is copied.
    pub fn begin(enc: *Encoder, frame: *const rtg.RtgYuv) Error!Plan {
        if (frame.depth != 8) return error.Unsupported;
        if (frame.layout != rtg.RTGYUV_NV12 and frame.layout != rtg.RTGYUV_I420) return error.Unsupported;
        enc.copySource(frame);
        enc.slice = .{
            .nal_type = @intCast(hevc.HEVC_NAL_IDR_N_LP),
            .first_slice_in_pic = true,
            .slice_type = .i,
            .sao_luma = true,
            .sao_chroma = true,
            .num_ref_idx = .{ 0, 0 },
            .max_num_merge_cand = 5,
            .qp = enc.qp,
        };
        const plan: Plan = .{ .kind = .idr, .qp = enc.qp, .poc = 0 };
        enc.plan = plan;
        return plan;
    }

    /// The picture `begin` took coded as `slice` says: `out` holds the
    /// slice segment header's first `header_bits` bits, a whole number of
    /// bytes, and the slice data follows them.
    pub fn encode(enc: *Encoder, out: []u8, header_bits: usize) Error!Coded {
        const plan = enc.plan orelse return error.NoPicture;
        enc.plan = null;
        if (header_bits % 8 != 0) return error.Unsupported;
        enc.uid += 1;
        enc.stores[enc.current].uid = enc.uid;
        enc.stores[enc.current].poc = @intCast(plan.poc);
        const made = try enc.codePicture(plan, out, header_bits);
        enc.current ^= 1;
        return made;
    }

    /// The picture coded into `out` after `header_bits`.
    fn codePicture(enc: *Encoder, plan: Plan, out: []u8, header_bits: usize) Error!Coded {
        const store = &enc.stores[enc.current];
        const sps = &enc.sps;
        const info = &enc.info;
        enc.lists = .{};
        info.begin(&enc.pps);
        info.slices[0] = .{ .addr = 0, .deblock = true, .sao_luma = enc.slice.sao_luma, .sao_chroma = enc.slice.sao_chroma };
        info.num_slices = 1;
        enc.filter.begin(sps, &enc.pps, info, store);
        const st = &enc.st;
        st.sps = sps;
        st.pps = &enc.pps;
        st.info = info;
        st.store = store;
        st.scales = &enc.scales;
        st.sync = null;
        st.hdr = &enc.slice;
        st.lists = &enc.lists;
        st.slice_idx = 0;
        st.cu_off_cb = 0;
        st.cu_off_cr = 0;
        @memset(&st.coeff, 0);

        var analysis: analyse.Analysis = .{
            .st = st,
            .source = enc.source,
            .units = enc.units,
            .levels = enc.levels,
            .qp = plan.qp,
            .lambda = cost.lambda(plan.qp, false),
            .rough = cost.lambdaRough(plan.qp, false),
            .preset = enc.preset,
            .work = enc.work.?,
        };
        cabac.initContexts(&analysis.ctx, enc.slice.initType(), enc.slice.qp);
        const ctbs = sps.widthCtbs() * sps.heightCtbs();
        const wctb = sps.widthCtbs();
        for (0..ctbs) |index| analysis.codeCtu(@intCast(index));
        enc.filterPicture();

        // The slice data.
        var coder = encabac.Coder.init(out, header_bits);
        var ctx: cabac.Contexts = undefined;
        cabac.initContexts(&ctx, enc.slice.initType(), enc.slice.qp);
        var writer = syntax.Writer(encabac.Coder){ .sink = &coder, .ctx = &ctx, .st = st, .levels = enc.levels };
        var unit_index: usize = 0;
        for (0..ctbs) |index| {
            const rs: u32 = @intCast(index);
            if (enc.slice.sao_luma or enc.slice.sao_chroma) writer.sao(rs, &enc.saos[rs]);
            writer.quadtree((rs % wctb) << log2_ctb, (rs / wctb) << log2_ctb, log2_ctb, 0, enc.units[0..analysis.unit_count], &unit_index);
            coder.terminate(@intFromBool(index + 1 == ctbs));
        }
        const len = coder.finish();
        if (coder.overflow) return error.NoRoom;
        var made: Coded = .{
            .kind = plan.kind,
            .bytes = len,
            .data_bits = len * 8 - header_bits,
            .qp = plan.qp,
        };
        made.intra = @intCast(analysis.unit_count);
        return made;
    }

    /// The picture's loop filters: every CTB row deblocked, the SAO
    /// chosen and applied.
    fn filterPicture(enc: *Encoder) void {
        const Loop = filter.Loop(u8);
        const rows = enc.info.hctb;
        for (0..rows) |row| Loop.deblockRow(&enc.filter, @intCast(row));
        const store = &enc.stores[enc.current];
        const planes: sao.Planes = .{
            .picture = .{ store.planes[0], store.planes[1], store.planes[2] },
            .picture_stride = store.stride,
            .source = enc.source.planes,
            .source_stride = enc.source.stride,
        };
        sao.decide(&planes, enc.sps.width, enc.sps.height, &enc.info, enc.saos, cost.lambda(enc.slice.qp, false), enc.slice.sao_luma, enc.slice.sao_chroma);
        for (0..rows) |row| Loop.saoBand(&enc.filter, @intCast(row));
        store.progress = enc.sps.height;
    }

    /// The picture copied into the source, its last column and row
    /// repeated to the coded size.
    fn copySource(enc: *Encoder, frame: *const rtg.RtgYuv) void {
        const width = enc.width;
        const height = enc.height;
        const coded_width = enc.sps.width;
        const coded_height = enc.sps.height;
        const luma = enc.source_memory;
        for (0..coded_height) |row| {
            const from = frame.y + @as(usize, @min(row, height - 1)) * frame.y_pitch;
            const to = luma + row * coded_width;
            @memcpy(to[0..width], from[0..width]);
            @memset(to[width..coded_width], from[width - 1]);
        }
        const half_width = width / 2;
        const half_height = height / 2;
        const chroma_width = coded_width / 2;
        const cb = enc.source_memory + @as(usize, coded_width) * coded_height;
        const cr = cb + @as(usize, chroma_width) * (coded_height / 2);
        for (0..coded_height / 2) |row| {
            const line: usize = @min(row, half_height - 1);
            const to_cb = cb + row * chroma_width;
            const to_cr = cr + row * chroma_width;
            if (frame.layout == rtg.RTGYUV_NV12) {
                const from = frame.cb + line * frame.c_pitch;
                for (0..half_width) |x| {
                    to_cb[x] = from[2 * x];
                    to_cr[x] = from[2 * x + 1];
                }
            } else {
                @memcpy(to_cb[0..half_width], (frame.cb + line * frame.c_pitch)[0..half_width]);
                @memcpy(to_cr[0..half_width], (frame.cr.? + line * frame.c_pitch)[0..half_width]);
            }
            @memset(to_cb[half_width..chroma_width], to_cb[half_width - 1]);
            @memset(to_cr[half_width..chroma_width], to_cr[half_width - 1]);
        }
    }
};

// --- tests (host: ./zig build test) -----------------------------------------
// The streams themselves are read and decoded by tests/encode.zig,
// tests/inter.zig and tests/rate.zig, which have videoparse.library.

const testing = @import("std").testing;

const TestMemory = struct {
    fn alloc(_: *anyopaque, len: usize, clear: bool) ?[*]u8 {
        const memory = testing.allocator.alignedAlloc(u8, .@"16", len) catch return null;
        if (clear) @memset(memory, 0);
        return memory.ptr;
    }
    fn free(_: *anyopaque, memory: [*]u8, len: usize) void {
        const bytes: []align(16) u8 = @alignCast(memory[0..len]);
        testing.allocator.free(bytes);
    }
};

test "a picture not of whole units, coded twice, comes back near its source" {
    const width = 46;
    const height = 30;
    var luma: [width * height]u8 = undefined;
    var cb: [width * height / 4]u8 = undefined;
    var cr: [width * height / 4]u8 = undefined;
    for (0..height) |y| {
        for (0..width) |x| luma[y * width + x] = @intCast(40 + x * 3 + y * 2);
    }
    @memset(&cb, 100);
    @memset(&cr, 150);
    const frame: rtg.RtgYuv = .{ .y = &luma, .cb = &cb, .cr = &cr, .y_pitch = width, .c_pitch = width / 2, .layout = rtg.RTGYUV_I420 };
    var ctx: u8 = 0;
    const env: Env = .{ .ctx = &ctx, .alloc = TestMemory.alloc, .free = TestMemory.free };
    const enc = try Encoder.create(env, .{ .width = width, .height = height, .qp = 22 });
    defer enc.destroy();
    try testing.expectEqual(@as(u32, 48), enc.sps.width);
    try testing.expectEqual(@as(u32, 1), enc.sps.conf_right);
    const out = try testing.allocator.alloc(u8, enc.mostBytes());
    defer testing.allocator.free(out);
    for (0..2) |_| {
        const plan = try enc.begin(&frame);
        try testing.expectEqual(Kind.idr, plan.kind);
        // No slice segment header: the data from the first byte.
        const made = try enc.encode(out, 0);
        try testing.expect(made.bytes > 0);
        const store = enc.reconstruction();
        var worst: u32 = 0;
        for (0..height) |y| {
            for (0..width) |x| worst = @max(worst, @abs(@as(i32, store.planes[0][y * store.stride[0] + x]) - luma[y * width + x]));
        }
        try testing.expect(worst <= 4);
    }
    try testing.expectError(error.NoPicture, enc.encode(out, 0));
    try testing.expectError(error.Unsupported, Encoder.create(env, .{ .width = 45, .height = 30 }));
}
