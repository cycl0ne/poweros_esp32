// SPDX-License-Identifier: MIT
//! videoparse.library's writing, tested on the host: each header written
//! and read back by the library's own readers - every field the same -,
//! the NAL units' emulation prevention on bytes made to need it, the
//! OBUs, the delimiters and the configuration records.
//!
//! Real streams are read, written again and compared bit for bit: the
//! decoders' clips (`rows.h264`, `rows.h265`, `wide.h265`, `t1.ivf` to
//! `t5.ivf`) and, in `headers/`, streams of ffmpeg's encoders cut down
//! to their parameter sets and the first bytes of each slice or frame -
//! x264 Baseline, Main, High and High 10 (`base`, `main`, `high`,
//! `hi10.h264`), x265 Main and Main 10 with HDR's colours (`main.h265`,
//! `main10.h265`), libaom, SVT-AV1 and rav1e (`aom`, `svt`, `rav1e.ivf`)
//! - with the records ffmpeg made for its MP4s of the same encoders
//! (`high.avcC`, `main.hvcC`, `aom.av1C`).

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vp = sdk.videoparse;
const h264 = vp.h264;
const hevc = vp.hevc;
const av1 = vp.av1;
const host = @import("host_rom");
const kexec = host.exec;
const videoparse_init = @import("../videoparse_init.zig");
const h264sets = @import("h264sets");
const hevcsets = @import("hevcsets");
const av1header = @import("av1header");
const h264slice = @import("../h264/slice.zig");
const hevcslice = @import("../hevc/slice.zig");
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;

test {
    _ = @import("../writer/_writer.zig");
}

const rows_h264 = @embedFile("../../codecs/h264/tests/rows.h264");
const rows_h265 = @embedFile("../../codecs/hevc/tests/rows.h265");
const wide_h265 = @embedFile("../../codecs/hevc/tests/wide.h265");
const t1_ivf = @embedFile("../../codecs/av1/tests/t1.ivf");
const t2_ivf = @embedFile("../../codecs/av1/tests/t2.ivf");
const t3_ivf = @embedFile("../../codecs/av1/tests/t3.ivf");
const t4_ivf = @embedFile("../../codecs/av1/tests/t4.ivf");
const t5_ivf = @embedFile("../../codecs/av1/tests/t5.ivf");

/// Memory lent to exec: what WriteVideoConfig allocates for an hvcC, and
/// the parsers its records are opened with.
var lent: [1024 * 1024]u8 align(16) = undefined;

/// exec and utility up with memory lent, the library made and opened.
const Rig = struct {
    ub: *host.utility.UtilityBase = undefined,
    region: *exec.MemHeader = undefined,
    library: *exec.Library = undefined,
    vpb: *VideoParseBase = undefined,

    fn up(rig: *Rig) !void {
        rig.ub = try host.utility.setUp();
        const sys = kexec.SysBase.iface();
        rig.region = sys.AddMemList(lent.len, exec.MEMF_ANY, 0, &lent, "lent").?;
        const lib = kexec.InitResident(kexec.SysBase, &videoparse_init.videoparse_library_tag, null) orelse return error.NoLibrary;
        rig.library = @ptrCast(@alignCast(lib));
        rig.vpb = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoBase);
    }

    fn down(rig: *Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.vpb.lib());
        _ = sys.RemLibrary(rig.library);
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        sys.Remove(&rig.region.node);
        try host.utility.tearDown(rig.ub);
        kexec.deinit();
    }
};

// --- helpers -------------------------------------------------------------------

/// A buffer to write into, and what was written.
const Out = struct {
    buffer: [4096]u8 = undefined,
    bits: vp.VideoBits = .{},

    fn begin(o: *Out) *vp.VideoBits {
        o.bits = .{ .buffer = &o.buffer, .size = o.buffer.len };
        return &o.bits;
    }
    /// The bytes up to the last one begun.
    fn bytes(o: *const Out) []const u8 {
        return o.buffer[0 .. (o.bits.bit_pos + 7) / 8];
    }
};

/// The payload of a NAL unit after its `header` bytes, unescaped: as
/// much of it as `out` holds.
fn rbspOf(unit: []const u8, header: usize, out: []u8) []u8 {
    const payload = unit[header..];
    return out[0..h264sets.nal.unescape(payload[0..@min(payload.len, out.len)], out)];
}

/// Whether a payload makes a unit: whether, escaped, it does not end in
/// a single zero byte.
fn framable(payload: []const u8) bool {
    var zeros: u32 = 0;
    for (payload) |byte| {
        if (zeros >= 2 and byte <= 3) zeros = 0;
        zeros = if (byte == 0) zeros + 1 else 0;
    }
    return zeros != 1;
}

/// Whether the first `n` bits of `a` and `b` are the same.
fn sameBits(a: []const u8, b: []const u8, n: usize) bool {
    if (a.len * 8 < n or b.len * 8 < n) return false;
    const whole = n / 8;
    if (!std.mem.eql(u8, a[0..whole], b[0..whole])) return false;
    const rest: u3 = @intCast(n % 8);
    if (rest == 0) return true;
    const mask: u8 = @as(u8, 0xFF) << @intCast(8 - @as(u4, rest));
    return a[whole] & mask == b[whole] & mask;
}

/// An RBSP made a NAL unit without a start code.
fn unitOf(vpb: *VideoParseBase, codec: u32, nal_type: u32, level: u32, rbsp: []const u8, out: *Out) ![]const u8 {
    const bits = out.begin();
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteNalUnit(bits, codec, nal_type, level, rbsp.ptr, @intCast(rbsp.len), 0));
    return out.bytes();
}

/// The IVF file's temporal units.
const Ivf = struct {
    data: []const u8,
    at: usize = 32,

    fn next(it: *Ivf) ?[]const u8 {
        if (it.at + 12 > it.data.len) return null;
        const size = std.mem.readInt(u32, it.data[it.at..][0..4], .little);
        const unit = it.data[it.at + 12 .. it.at + 12 + size];
        it.at += 12 + size;
        return unit;
    }
};

// --- NAL units and OBUs --------------------------------------------------------

/// A payload written as a unit each way, read back: the same payload,
/// and no start code emulated in it.
fn nalBack(vpb: *VideoParseBase, payload: []const u8) !void {
    var out: Out = .{};
    var back: [600]u8 = undefined;
    for ([_]u32{ 0, vp.VPNAL_START_CODE, vp.VPNAL_SHORT_START_CODE, vp.VPNAL_LENGTH }) |flags| {
        for ([_]u32{ vp.VPCODEC_H264, vp.VPCODEC_HEVC }) |codec| {
            const bits = out.begin();
            bits.bit_pos = 16;
            const result = vpb.WriteNalUnit(bits, codec, if (codec == vp.VPCODEC_H264) 6 else 39, 1, payload.ptr, @intCast(payload.len), flags);
            if (!framable(payload)) {
                try testing.expectEqual(vp.VPERR_CORRUPT, result);
                try testing.expectEqual(@as(u32, 16), bits.bit_pos);
                continue;
            }
            try testing.expectEqual(vp.VPERR_OK, result);
            var unit = out.bytes()[2..];
            try testing.expect(unit.len <= payload.len * 3 / 2 + 7);
            switch (flags) {
                vp.VPNAL_START_CODE => {
                    try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 1 }, unit[0..4]);
                    unit = unit[4..];
                },
                vp.VPNAL_SHORT_START_CODE => {
                    try testing.expectEqualSlices(u8, &.{ 0, 0, 1 }, unit[0..3]);
                    unit = unit[3..];
                },
                vp.VPNAL_LENGTH => {
                    try testing.expectEqual(unit.len - 4, std.mem.readInt(u32, unit[0..4], .big));
                    unit = unit[4..];
                },
                else => {},
            }
            const header: usize = if (codec == vp.VPCODEC_H264) 1 else 2;
            if (codec == vp.VPCODEC_H264) {
                try testing.expectEqual(@as(u8, 0x26), unit[0]);
            } else {
                try testing.expectEqualSlices(u8, &.{ 39 << 1, 2 }, unit[0..2]);
            }
            // Within the unit no 00 00 followed by 00, 01 or 02, and 00 00
            // 03 only before 00 to 03; and it does not end in 00.
            for (0..unit.len -| 2) |i| {
                if (unit[i] != 0 or unit[i + 1] != 0) continue;
                try testing.expect(unit[i + 2] >= 3);
                if (unit[i + 2] == 3 and i + 3 < unit.len) try testing.expect(unit[i + 3] <= 3);
            }
            if (unit.len > header) try testing.expect(unit[unit.len - 1] != 0);
            try testing.expectEqualSlices(u8, payload, rbspOf(unit, header, &back));
        }
    }
}

test "emulation prevention: payloads of zeros, start codes, escapes and noise made units and read back" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    try nalBack(vpb, &.{});
    try nalBack(vpb, &.{0});
    try nalBack(vpb, &.{ 0, 0 });
    try nalBack(vpb, &.{ 0, 0, 0 });
    try nalBack(vpb, &.{ 0, 0, 1 });
    try nalBack(vpb, &.{ 0, 0, 2 });
    try nalBack(vpb, &.{ 0, 0, 3 });
    try nalBack(vpb, &.{ 0, 0, 4 });
    try nalBack(vpb, &.{ 0, 0, 3, 0, 0, 3 });
    try nalBack(vpb, &.{ 0x80, 0, 0, 0, 0, 0, 0, 1, 0, 0, 2, 0, 0, 3, 0 });
    var zeros: [400]u8 = @splat(0);
    try nalBack(vpb, &zeros);
    // Noise with runs of zeros in it, the last byte 0 or not.
    var prng = std.Random.DefaultPrng.init(0x5EED);
    const random = prng.random();
    for (0..200) |_| {
        var noise: [64]u8 = undefined;
        const len = random.uintAtMost(usize, noise.len);
        for (noise[0..len]) |*byte| byte.* = switch (random.uintLessThan(u8, 4)) {
            0, 1 => 0,
            2 => random.uintAtMost(u8, 3),
            else => random.int(u8),
        };
        try nalBack(vpb, noise[0..len]);
    }
    _ = &zeros;
}

test "NAL units: refused where the header cannot hold the value, too small a buffer put back" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    var out: Out = .{};
    const payload = [_]u8{ 0, 0, 1, 0x80 };
    var bits = out.begin();
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 32, 0, &payload, payload.len, 0));
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 4, &payload, payload.len, 0));
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_HEVC, 64, 0, &payload, payload.len, 0));
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_HEVC, 1, 7, &payload, payload.len, 0));
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 3, &payload, payload.len, vp.VPNAL_LENGTH | vp.VPNAL_START_CODE));
    try testing.expectEqual(vp.VPERR_UNSUPPORTED, vpb.WriteNalUnit(bits, vp.VPCODEC_VP9, 5, 3, &payload, payload.len, 0));
    // The payload in the buffer it goes to.
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 3, out.buffer[100..].ptr, 4, 0));
    bits.bit_pos = 3;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 3, &payload, payload.len, 0));
    // A single zero at the end, or after an escape: no unit.
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 3, &[_]u8{ 0x80, 0 }, 2, 0));
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteNalUnit(bits, vp.VPCODEC_HEVC, 1, 0, &[_]u8{ 0, 0, 0 }, 3, 0));
    // 4 + 1 + 5 bytes: nine are too few.
    var small: [10]u8 = @splat(0xEE);
    bits.* = .{ .buffer = &small, .size = 9 };
    try testing.expectEqual(vp.VPERR_OVERFLOW, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 3, &payload, payload.len, vp.VPNAL_LENGTH));
    try testing.expectEqual(@as(u32, 0), bits.bit_pos);
    try testing.expect(bits.overflow);
    try testing.expectEqual(@as(u8, 0xEE), small[0]);
    bits.* = .{ .buffer = &small, .size = small.len };
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 3, &payload, payload.len, vp.VPNAL_START_CODE));
    try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 1, 0x65, 0, 0, 3, 1, 0x80 }, &small);
    // Cabac zero words: 03 after the last pair.
    bits.* = .{ .buffer = &small, .size = small.len };
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteNalUnit(bits, vp.VPCODEC_H264, 5, 3, &[_]u8{ 0x80, 0, 0, 0, 0 }, 5, 0));
    try testing.expectEqualSlices(u8, &.{ 0x65, 0x80, 0, 0, 3, 0, 0, 3 }, small[0..8]);
    try testing.expectEqual(@as(u32, 64), bits.bit_pos);
    _ = &bits;
}

test "OBUs: the size in leb128, the extension, the temporal delimiter" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    var out: Out = .{};
    var payload: [300]u8 = undefined;
    for (&payload, 0..) |*byte, i| byte.* = @truncate(i);
    for ([_]u32{ 0, 1, 127, 128, 300 }) |len| {
        for ([_]u32{ 0, vp.VPOBU_EXTENSION }) |flags| {
            const bits = out.begin();
            try testing.expectEqual(vp.VPERR_OK, vpb.WriteObu(bits, av1.OBU_FRAME, 5, 2, &payload, len, flags));
            const obu = try av1header.obu(out.bytes());
            try testing.expectEqual(@as(u8, av1.OBU_FRAME), obu.kind);
            try testing.expectEqual(flags != 0, obu.extension);
            if (flags != 0) {
                try testing.expectEqual(@as(u8, 5), obu.temporal_id);
                try testing.expectEqual(@as(u8, 2), obu.spatial_id);
            }
            try testing.expectEqualSlices(u8, payload[0..len], obu.payload);
            try testing.expectEqual(out.bytes().len, obu.len);
            try testing.expect(obu.len <= len + 7);
        }
    }
    var bits = out.begin();
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteObu(bits, 16, 0, 0, null, 0, 0));
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteObu(bits, 1, 8, 0, null, 0, vp.VPOBU_EXTENSION));
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoDelimiter(bits, vp.VPCODEC_AV1, 0, 0));
    try testing.expectEqualSlices(u8, &.{ 0x12, 0 }, out.bytes());
    bits = out.begin();
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoDelimiter(bits, vp.VPCODEC_H264, 2, vp.VPNAL_START_CODE));
    try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 1, 0x09, 0x50 }, out.bytes());
    bits = out.begin();
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoDelimiter(bits, vp.VPCODEC_HEVC, 1, vp.VPNAL_SHORT_START_CODE));
    try testing.expectEqualSlices(u8, &.{ 0, 0, 1, 0x46, 0x01, 0x30 }, out.bytes());
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteVideoDelimiter(bits, vp.VPCODEC_HEVC, 3, 0));
    try testing.expectEqual(vp.VPERR_UNSUPPORTED, vpb.WriteVideoDelimiter(bits, vp.VPCODEC_VP9, 0, 0));
}

// --- H.264 ---------------------------------------------------------------------

/// How a stream's headers came back.
const Back = struct {
    /// Parameter sets, and those written again byte for byte.
    sets: u32 = 0,
    sets_same: u32 = 0,
    /// Slice or frame headers, and those written again bit for bit.
    headers: u32 = 0,
    headers_same: u32 = 0,
};

/// An H.264 stream's SPSs, PPSs and slice headers read, written and read
/// back.
fn h264Back(vpb: *VideoParseBase, stream: []const u8) !Back {
    var back: Back = .{};
    var sps: h264.H264Sps = .{};
    var pps: h264.H264Pps = .{};
    var again: h264.H264Sps = .{};
    var again_pps: h264.H264Pps = .{};
    var rbsp: [1024]u8 = undefined;
    var out: Out = .{};
    var unit_out: Out = .{};
    var group_ids: [4096]u8 = undefined;
    var units = h264sets.nal.AnnexB{ .data = stream };
    while (units.next()) |unit| {
        const header = try h264sets.nal.header(unit[0]);
        const payload = rbspOf(unit, 1, &rbsp);
        switch (header.kind) {
            h264sets.nal.Type.sps => {
                var b = h264sets.bits.Bits.init(payload);
                _ = try h264sets.params.parseSps(&b, &sps, .{});
                try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Sps(out.begin(), &sps));
                var b2 = h264sets.bits.Bits.init(out.bytes());
                _ = try h264sets.params.parseSps(&b2, &again, .{});
                try testing.expectEqualDeep(sps, again);
                back.sets += 1;
                if (std.mem.eql(u8, unit, try unitOf(vpb, vp.VPCODEC_H264, header.kind, header.ref_idc, out.bytes(), &unit_out))) back.sets_same += 1;
            },
            h264sets.nal.Type.pps => {
                var b = h264sets.bits.Bits.init(payload);
                try h264sets.params.parsePps(&b, &pps, &sps, &group_ids);
                try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Pps(out.begin(), &pps, &sps));
                var b2 = h264sets.bits.Bits.init(out.bytes());
                try h264sets.params.parsePps(&b2, &again_pps, &sps, &group_ids);
                try testing.expectEqualDeep(pps, again_pps);
                back.sets += 1;
                if (std.mem.eql(u8, unit, try unitOf(vpb, vp.VPCODEC_H264, header.kind, header.ref_idc, out.bytes(), &unit_out))) back.sets_same += 1;
            },
            h264sets.nal.Type.slice, h264sets.nal.Type.idr => {
                var b = h264sets.bits.Bits.init(payload);
                var slice: h264.H264SliceHeader = .{};
                try h264slice.parse(&b, &slice, header, &sps, &pps);
                var marks: h264.H264SliceMarks = .{};
                try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Slice(out.begin(), &slice, &sps, &pps, &marks));
                var b2 = h264sets.bits.Bits.init(out.bytes());
                var slice_again: h264.H264SliceHeader = .{};
                try h264slice.parse(&b2, &slice_again, header, &sps, &pps);
                try testing.expectEqualDeep(slice, slice_again);
                try testing.expectEqual(out.bits.bit_pos, b2.pos);
                try h264Marks(out.bytes(), &marks, &slice, &pps);
                back.headers += 1;
                if (b.pos == out.bits.bit_pos and sameBits(payload, out.bytes(), b.pos)) back.headers_same += 1;
            },
            else => {},
        }
    }
    return back;
}

/// The marks of a slice header: each its field, of its code's length.
fn h264Marks(written: []const u8, marks: *const h264.H264SliceMarks, slice: *const h264.H264SliceHeader, pps: *const h264.H264Pps) !void {
    var b = h264sets.bits.Bits.init(written);
    b.pos = marks.first_mb_in_slice.bit;
    try testing.expectEqual(slice.first_mb, try b.ue());
    try testing.expectEqual(marks.first_mb_in_slice.bit + marks.first_mb_in_slice.bits, b.pos);
    b.pos = marks.slice_qp_delta.bit;
    try testing.expectEqual(slice.qp - pps.init_qp, try b.se());
    try testing.expectEqual(marks.slice_qp_delta.bit + marks.slice_qp_delta.bits, b.pos);
}

test "H.264 streams: parameter sets written byte for byte, slice headers bit for bit, all read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const streams = [_][]const u8{
        rows_h264,
        @embedFile("headers/base.h264"),
        @embedFile("headers/main.h264"),
        @embedFile("headers/high.h264"),
        @embedFile("headers/hi10.h264"),
    };
    for (streams) |stream| {
        const back = try h264Back(vpb, stream);
        try testing.expect(back.sets >= 2 and back.headers >= 6);
        try testing.expectEqual(back.sets, back.sets_same);
        try testing.expectEqual(back.headers, back.headers_same);
    }
}

// --- HEVC ----------------------------------------------------------------------

/// A sequence parameter set with what it does not use cleared: what two
/// of the same say is compared whole.
fn plainSps(s: *const hevc.HevcSps) hevc.HevcSps {
    var plain = s.*;
    for (plain.num_st_rps..plain.st_rps.len) |i| plain.st_rps[i] = .{};
    for (plain.num_lt_sps..plain.lt_poc_lsb_sps.len) |i| plain.lt_poc_lsb_sps[i] = 0;
    if (!plain.scaling_enabled) plain.scaling = hevc.HevcScaling.default();
    return plain;
}

fn plainPps(p: *const hevc.HevcPps) hevc.HevcPps {
    var plain = p.*;
    const columns = if (plain.tiles and !plain.uniform_spacing) plain.num_tile_columns - 1 else 0;
    const rows = if (plain.tiles and !plain.uniform_spacing) plain.num_tile_rows - 1 else 0;
    for (columns..plain.column_width.len) |i| plain.column_width[i] = 0;
    for (rows..plain.row_height.len) |i| plain.row_height[i] = 0;
    if (!plain.scaling_present) plain.scaling = hevc.HevcScaling.default();
    return plain;
}

/// A slice segment header with what it does not use cleared, and its
/// entry points' sizes in `points`.
fn plainSlice(h: *const hevc.HevcSliceHeader, points: []u32) hevc.HevcSliceHeader {
    var plain = h.*;
    for (plain.num_lt..32) |i| {
        plain.lt_poc_lsb[i] = 0;
        plain.lt_msb_cycle[i] = 0;
    }
    if (plain.entry_points) |sizes| @memcpy(points[0..plain.num_entry_points], sizes[0..plain.num_entry_points]);
    plain.entry_points = null;
    plain.st_rps_bits = 0;
    return plain;
}

/// An HEVC stream's VPSs, SPSs, PPSs and slice segment headers read,
/// written and read back.
fn hevcBack(vpb: *VideoParseBase, stream: []const u8) !Back {
    const State = struct {
        vps: hevc.HevcVps = .{},
        sps: hevc.HevcSps = .{},
        pps: hevc.HevcPps = .{},
        again_vps: hevc.HevcVps = .{},
        again_sps: hevc.HevcSps = .{},
        again_pps: hevc.HevcPps = .{},
        slice: hevc.HevcSliceHeader = .{},
        prev: hevc.HevcSliceHeader = .{},
        slice_again: hevc.HevcSliceHeader = .{},
        points: [hevc.max_entry_points]u32 = undefined,
        points_again: [hevc.max_entry_points]u32 = undefined,
        sizes: [2][hevc.max_entry_points]u32 = undefined,
        rbsp: [4096]u8 = undefined,
        out: Out = .{},
        unit_out: Out = .{},
    };
    const st = try testing.allocator.create(State);
    defer testing.allocator.destroy(st);
    st.* = .{};
    var back: Back = .{};
    const params = hevcsets.params;
    var units = hevcsets.nal.AnnexB{ .data = stream };
    while (units.next()) |unit| {
        const header = try hevcsets.nal.header(unit);
        const payload = rbspOf(unit, 2, &st.rbsp);
        const out = &st.out;
        var b = hevcsets.bits.Bits.init(payload);
        switch (header.kind) {
            hevcsets.nal.Type.vps => {
                try params.parseVps(&b, &st.vps);
                try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcVps(out.begin(), &st.vps));
                var b2 = hevcsets.bits.Bits.init(out.bytes());
                try params.parseVps(&b2, &st.again_vps);
                try testing.expectEqualDeep(st.vps, st.again_vps);
            },
            hevcsets.nal.Type.sps => {
                _ = try params.parseSps(&b, &st.sps, .{});
                try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcSps(out.begin(), &st.sps));
                var b2 = hevcsets.bits.Bits.init(out.bytes());
                _ = try params.parseSps(&b2, &st.again_sps, .{});
                try testing.expectEqualDeep(plainSps(&st.sps), plainSps(&st.again_sps));
            },
            hevcsets.nal.Type.pps => {
                _ = try params.parsePps(&b, &st.pps, &st.sps);
                try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcPps(out.begin(), &st.pps));
                var b2 = hevcsets.bits.Bits.init(out.bytes());
                _ = try params.parsePps(&b2, &st.again_pps, &st.sps);
                try testing.expectEqualDeep(plainPps(&st.pps), plainPps(&st.again_pps));
            },
            else => {
                if (!header.isSlice()) continue;
                try hevcslice.parse(&b, &st.slice, &st.points, header, &st.sps, &st.pps, &st.prev);
                var marks: hevc.HevcSliceMarks = .{};
                try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcSlice(out.begin(), &st.slice, &st.sps, &st.pps, &marks));
                var b2 = hevcsets.bits.Bits.init(out.bytes());
                try hevcslice.parse(&b2, &st.slice_again, &st.points_again, header, &st.sps, &st.pps, &st.prev);
                try testing.expectEqualDeep(plainSlice(&st.slice, &st.sizes[0]), plainSlice(&st.slice_again, &st.sizes[1]));
                try testing.expectEqualSlices(u32, st.sizes[0][0..st.slice.num_entry_points], st.sizes[1][0..st.slice.num_entry_points]);
                try hevcMarks(out.bytes(), &marks, &st.slice, &st.pps);
                if (!st.slice.dependent) st.prev = st.slice;
                back.headers += 1;
                const end = st.slice.data_offset;
                if (out.bits.bit_pos == end * 8 and std.mem.eql(u8, payload[0..end], out.bytes())) back.headers_same += 1;
                continue;
            },
        }
        back.sets += 1;
        if (std.mem.eql(u8, unit, try unitOf(vpb, vp.VPCODEC_HEVC, header.kind, header.tid, out.bytes(), &st.unit_out))) back.sets_same += 1;
    }
    return back;
}

/// The marks of a slice segment header: each its field.
fn hevcMarks(written: []const u8, marks: *const hevc.HevcSliceMarks, slice: *const hevc.HevcSliceHeader, pps: *const hevc.HevcPps) !void {
    var b = hevcsets.bits.Bits.init(written);
    b.pos = marks.first_slice_segment_in_pic_flag.bit;
    try testing.expectEqual(@as(u32, 1), marks.first_slice_segment_in_pic_flag.bits);
    try testing.expectEqual(slice.first_slice_in_pic, b.flag());
    if (marks.dependent_slice_segment_flag.bits != 0) {
        b.pos = marks.dependent_slice_segment_flag.bit;
        try testing.expectEqual(slice.dependent, b.flag());
    }
    b.pos = marks.slice_segment_address.bit;
    try testing.expectEqual(slice.segment_address, b.u(@intCast(marks.slice_segment_address.bits)));
    if (slice.dependent) return;
    if (marks.slice_sao_luma_flag.bits != 0) {
        b.pos = marks.slice_sao_luma_flag.bit;
        try testing.expectEqual(slice.sao_luma, b.flag());
    }
    if (marks.slice_sao_chroma_flag.bits != 0) {
        b.pos = marks.slice_sao_chroma_flag.bit;
        try testing.expectEqual(slice.sao_chroma, b.flag());
    }
    b.pos = marks.slice_qp_delta.bit;
    try testing.expectEqual(slice.qp - pps.init_qp, try b.se());
    try testing.expectEqual(marks.slice_qp_delta.bit + marks.slice_qp_delta.bits, b.pos);
    if (marks.slice_loop_filter_across_slices_enabled_flag.bits != 0) {
        b.pos = marks.slice_loop_filter_across_slices_enabled_flag.bit;
        try testing.expectEqual(slice.loop_filter_across_slices, b.flag());
    }
}

test "HEVC streams: parameter sets written byte for byte, slice segment headers bit for bit, all read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const streams = [_][]const u8{
        rows_h265,
        wide_h265,
        @embedFile("headers/main.h265"),
        @embedFile("headers/main10.h265"),
    };
    for (streams) |stream| {
        const back = try hevcBack(vpb, stream);
        try testing.expect(back.sets >= 3 and back.headers >= 6);
        try testing.expectEqual(back.sets, back.sets_same);
        try testing.expectEqual(back.headers, back.headers_same);
    }
}

// --- AV1 -----------------------------------------------------------------------

/// What a reference slot holds for the headers after it: the state the
/// reader keeps, and the header of the frame that went into it.
const Av1Slots = struct {
    states: [8]av1header.RefState = @splat(.{}),
    headers: [8]av1.Av1FrameHeader = @splat(.{}),
    carry: av1header.Carry = .{},

    /// The slots a frame refreshes, as the decoder takes it.
    fn keep(slots: *Av1Slots, seq: *const av1.Av1Sequence, h: *const av1.Av1FrameHeader) void {
        if (h.show_existing_frame) {
            if (h.frame_type != av1.KEY_FRAME) return;
            const idx = h.frame_to_show_map_idx;
            for (0..8) |i| {
                slots.states[i] = slots.states[idx];
                slots.headers[i] = slots.headers[idx];
            }
            return;
        }
        for (0..8) |i| {
            if (h.refresh_frame_flags >> @intCast(i) & 1 == 0) continue;
            slots.states[i] = .{
                .valid = true,
                .frame_id = h.current_frame_id,
                .frame_type = h.frame_type,
                .order_hint = h.order_hint,
                .upscaled_width = h.upscaled_width,
                .frame_width = h.frame_width,
                .frame_height = h.frame_height,
                .render_width = h.render_width,
                .render_height = h.render_height,
                .mi_cols = h.mi_cols,
                .mi_rows = h.mi_rows,
                .bit_depth = seq.bit_depth,
                .ss_x = seq.subsampling_x,
                .ss_y = seq.subsampling_y,
                .showable = h.showable_frame,
                .saved_order_hints = h.order_hints,
                .gm_params = h.gm_params,
                .lf_ref_deltas = h.loop_filter_ref_deltas,
                .lf_mode_deltas = h.loop_filter_mode_deltas,
                .feature_enabled = h.feature_enabled,
                .feature_data = h.feature_data,
                .grain = h.film_grain,
            };
            slots.headers[i] = h.*;
        }
    }

    /// The header of the frame `h` names its primary reference.
    fn primary(slots: *const Av1Slots, h: *const av1.Av1FrameHeader) ?*const av1.Av1FrameHeader {
        if (h.primary_ref_frame == av1.PRIMARY_REF_NONE) return null;
        return &slots.headers[h.ref_frame_idx[h.primary_ref_frame]];
    }
};

/// A frame header read from `payload`, written, compared bit for bit, and
/// read back the same; the slots kept.
fn av1FrameBack(vpb: *VideoParseBase, payload: []const u8, seq: *const av1.Av1Sequence, slots: *Av1Slots, tid: u8, sid: u8, out: *Out, back: *Back) !void {
    const carry = slots.carry;
    var b: av1header.Bits = .{ .data = payload };
    const h = try av1header.frame(&b, seq, &slots.states, &slots.carry, tid, sid);
    var marks: av1.Av1FrameMarks = .{};
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Frame(out.begin(), &h, seq, slots.primary(&h), &marks));
    var carry_again = carry;
    var b2: av1header.Bits = .{ .data = out.bytes() };
    const again = try av1header.frame(&b2, seq, &slots.states, &carry_again, tid, sid);
    try testing.expectEqualDeep(h, again);
    try testing.expectEqual(@as(usize, out.bits.bit_pos), b2.pos);
    try av1Marks(out.bytes(), &marks, &h);
    back.headers += 1;
    if (b.pos == out.bits.bit_pos and sameBits(payload, out.bytes(), b.pos)) back.headers_same += 1;
    slots.keep(seq, &h);
}

/// The marks of a frame header: the base quantiser where its part starts,
/// the tx mode's flag, each of a length that fits its part.
fn av1Marks(written: []const u8, marks: *const av1.Av1FrameMarks, h: *const av1.Av1FrameHeader) !void {
    if (h.show_existing_frame) return;
    var b: av1header.Bits = .{ .data = written };
    b.pos = marks.quantization_params.bit;
    try testing.expectEqual(@as(u32, h.base_q_idx), b.f(8));
    try testing.expect(marks.tile_info.bit + marks.tile_info.bits == marks.quantization_params.bit);
    try testing.expect(marks.delta_q_params.bit + marks.delta_q_params.bits == marks.delta_lf_params.bit);
    try testing.expect(marks.loop_filter_params.bit + marks.loop_filter_params.bits == marks.cdef_params.bit);
    if (marks.tx_mode.bits != 0) {
        b.pos = marks.tx_mode.bit;
        try testing.expectEqual(h.tx_mode == av1.TX_MODE_SELECT, b.flag());
    }
    if (marks.allow_high_precision_mv.bits != 0) {
        b.pos = marks.allow_high_precision_mv.bit;
        try testing.expectEqual(h.allow_high_precision_mv, b.flag());
    }
}

/// An AV1 stream's sequence headers and frame headers read, written and
/// read back.
fn av1Back(vpb: *VideoParseBase, ivf: []const u8) !Back {
    const State = struct {
        seq: av1.Av1Sequence = .{},
        slots: Av1Slots = .{},
        out: Out = .{},
        obu_out: Out = .{},
    };
    const st = try testing.allocator.create(State);
    defer testing.allocator.destroy(st);
    st.* = .{};
    var back: Back = .{};
    var frames = Ivf{ .data = ivf };
    while (frames.next()) |tu| {
        var at: usize = 0;
        while (at < tu.len) {
            const obu = try av1header.obu(tu[at..]);
            const whole = tu[at .. at + obu.len];
            at += obu.len;
            switch (obu.kind) {
                av1header.OBU_SEQUENCE_HEADER => {
                    st.seq = try av1header.sequence(obu.payload);
                    const bits = st.out.begin();
                    try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Sequence(bits, &st.seq));
                    try testing.expectEqualDeep(st.seq, try av1header.sequence(st.out.bytes()));
                    const obu_bits = st.obu_out.begin();
                    const flags: u32 = if (obu.extension) vp.VPOBU_EXTENSION else 0;
                    try testing.expectEqual(vp.VPERR_OK, vpb.WriteObu(obu_bits, av1.OBU_SEQUENCE_HEADER, obu.temporal_id, obu.spatial_id, st.out.bytes().ptr, @intCast(st.out.bytes().len), flags));
                    back.sets += 1;
                    if (std.mem.eql(u8, whole, st.obu_out.bytes())) back.sets_same += 1;
                },
                av1header.OBU_FRAME_HEADER, av1header.OBU_FRAME => try av1FrameBack(vpb, obu.payload, &st.seq, &st.slots, obu.temporal_id, obu.spatial_id, &st.out, &back),
                else => {},
            }
        }
    }
    return back;
}

test "AV1 streams: sequence headers written byte for byte, frame headers bit for bit, all read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const streams = [_][]const u8{
        t1_ivf,
        t2_ivf,
        t3_ivf,
        t4_ivf,
        t5_ivf,
        @embedFile("headers/aom.ivf"),
        @embedFile("headers/svt.ivf"),
        @embedFile("headers/rav1e.ivf"),
    };
    for (streams) |stream| {
        const back = try av1Back(vpb, stream);
        try testing.expect(back.sets >= 1 and back.headers >= 6);
        try testing.expectEqual(back.sets, back.sets_same);
        try testing.expectEqual(back.headers, back.headers_same);
    }
}

// --- headers made by hand ------------------------------------------------------

const _writer = @import("../writer/_writer.zig");

/// A list of `n` values counting up from `first` by `step`, in raster
/// order.
fn ramp(comptime n: usize, first: u8, step: u8) [n]u8 {
    var list: [n]u8 = undefined;
    for (&list, 0..) |*value, i| value.* = first +% @as(u8, @intCast(i)) *% step;
    return list;
}

/// A list ending in a run of the same value, in scan order.
fn tailed(comptime n: usize, scan: *const [n]u8, first: u8, run_from: usize) [n]u8 {
    var list: [n]u8 = undefined;
    for (0..n) |j| list[scan[j]] = if (j < run_from) first + @as(u8, @intCast(j)) else first + @as(u8, @intCast(run_from));
    return list;
}

fn testSps() h264.H264Sps {
    var sps: h264.H264Sps = .{
        .valid = true,
        .sps_id = 3,
        .profile_idc = 122,
        .constraint_flags = 0x10,
        .level_idc = 41,
        .chroma_format_idc = 2,
        .bit_depth_luma = 10,
        .bit_depth_chroma = 9,
        .scaling_present = true,
        .log2_max_frame_num = 9,
        .poc_type = 1,
        .offset_for_non_ref_pic = -3,
        .offset_for_top_to_bottom_field = 2,
        .num_ref_frames_in_poc_cycle = 3,
        .max_num_ref_frames = 4,
        .gaps_allowed = true,
        .frame_mbs_only = false,
        .mbaff = true,
        .direct_8x8_inference = true,
        .width_mbs = 120,
        .height_map_units = 34,
        .crop_left = 1,
        .crop_right = 2,
        .crop_bottom = 4,
        .timing = true,
        .full_range = true,
        .matrix = 1,
        .colour_primaries = 1,
        .transfer = 1,
        .restriction = true,
        .num_units_in_tick = 1001,
        .time_scale = 60000,
        .num_reorder_frames = 2,
        .max_dec_frame_buffering = 4,
        .vui_present = true,
        .aspect_ratio_present = true,
        .aspect_ratio_idc = 255,
        .sar_width = 4,
        .sar_height = 3,
        .overscan_present = true,
        .overscan_appropriate = true,
        .video_signal_present = true,
        .video_format = 2,
        .colour_description_present = true,
        .chroma_loc_present = true,
        .chroma_loc_top = 1,
        .chroma_loc_bottom = 2,
        .fixed_frame_rate = true,
        .pic_struct_present = true,
        .mv_over_pic_boundaries = false,
        .max_bytes_per_pic_denom = 0,
        .max_bits_per_mb_denom = 0,
        .log2_max_mv_length_horizontal = 11,
        .log2_max_mv_length_vertical = 10,
    };
    sps.offset_for_ref_frame[0] = 5;
    sps.offset_for_ref_frame[1] = -7;
    sps.offset_for_ref_frame[2] = 100000;
    // The 4x4 lists: one of its own, one the same as the one before it,
    // the default, one that ends in a run, the same again, and its own.
    const lists = &sps.scaling;
    lists.m4[0] = ramp(16, 6, 3);
    lists.m4[1] = lists.m4[0];
    lists.m4[2] = _writer.h264_default4[0];
    lists.m4[3] = tailed(16, &h264.zigzag4, 9, 2);
    lists.m4[4] = lists.m4[3];
    lists.m4[5] = ramp(16, 200, 251);
    // The 8x8 lists: one of its own, the default; the others copies.
    lists.m8[0] = tailed(64, &h264.zigzag8, 4, 40);
    lists.m8[1] = _writer.h264_default8[1];
    for (2..6) |i| lists.m8[i] = lists.m8[i - 2];
    return sps;
}

test "H.264: a sequence parameter set of every part written and read back the same, at any bit" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const sps = testSps();
    var out: Out = .{};
    var again: h264.H264Sps = .{};
    for ([_]u32{ 0, 5 }) |start| {
        const bits = out.begin();
        out.buffer[0] = 0xA8;
        bits.bit_pos = start;
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Sps(bits, &sps));
        try testing.expectEqual(@as(u32, 0), bits.bit_pos % 8);
        if (start != 0) try testing.expectEqual(@as(u8, 0xA8), out.buffer[0] & 0xF8);
        var b = h264sets.bits.Bits.init(out.bytes());
        b.pos = start;
        _ = try h264sets.params.parseSps(&b, &again, .{});
        try testing.expectEqualDeep(sps, again);
        try testing.expect(!b.moreRbspData());
    }
    // A buffer too small, a value too large: put back, the byte begun too.
    var small: [12]u8 = @splat(0x55);
    var bits: vp.VideoBits = .{ .buffer = &small, .size = small.len, .bit_pos = 3 };
    try testing.expectEqual(vp.VPERR_OVERFLOW, vpb.WriteH264Sps(&bits, &sps));
    try testing.expectEqual(@as(u32, 3), bits.bit_pos);
    try testing.expectEqual(@as(u8, 0x55), small[0]);
    try testing.expect(bits.overflow);
    var wrong = sps;
    wrong.sps_id = 32;
    const plenty = out.begin();
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteH264Sps(plenty, &wrong));
    try testing.expectEqual(@as(u32, 0), plenty.bit_pos);
    try testing.expect(!plenty.overflow);
}

test "H.264: picture parameter sets of each slice group map and their own lists written and read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const sps = testSps();
    var ids: [120 * 34]u8 = undefined;
    for (&ids, 0..) |*id, i| id.* = @intCast(i * 7 % 3);
    var base_pps: h264.H264Pps = .{
        .valid = true,
        .pps_id = 200,
        .sps_id = 3,
        .cabac = true,
        .bottom_field_poc_present = true,
        .num_slice_groups = 3,
        .num_ref_idx_default = .{ 3, 2 },
        .weighted_pred = true,
        .weighted_bipred_idc = 2,
        .init_qp = 20,
        .init_qs = 30,
        .chroma_qp_offset = .{ -2, 3 },
        .deblocking_control = true,
        .constrained_intra_pred = true,
        .redundant_pic_cnt_present = true,
        .transform_8x8 = true,
        .scaling_present = true,
        .scaling = sps.scaling,
    };
    // The picture's own lists, falling back on the sequence's.
    const lists = &base_pps.scaling;
    lists.m4[1] = ramp(16, 30, 2);
    lists.m4[2] = lists.m4[1];
    lists.m4[4] = _writer.h264_default4[1];
    lists.m4[5] = lists.m4[4];
    lists.m8[1] = ramp(64, 8, 1);
    for (2..6) |i| lists.m8[i] = lists.m8[i - 2];
    var out: Out = .{};
    var group_ids: [120 * 34]u8 = undefined;
    var again: h264.H264Pps = .{};
    for ([_]u8{ 0, 2, 3, 4, 5, 6 }) |map_type| {
        var pps = base_pps;
        pps.slice_group_map_type = map_type;
        switch (map_type) {
            0 => pps.run_length[0..3].* = .{ 5, 1, 4000 },
            2 => {
                pps.top_left[0..2].* = .{ 0, 130 };
                pps.bottom_right[0..2].* = .{ 125, 250 };
            },
            3, 4, 5 => {
                pps.change_direction = map_type != 4;
                pps.change_rate = 17;
            },
            else => pps.group_ids = &ids,
        }
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Pps(out.begin(), &pps, &sps));
        var b = h264sets.bits.Bits.init(out.bytes());
        try h264sets.params.parsePps(&b, &again, &sps, &group_ids);
        if (map_type == 6) {
            try testing.expectEqualSlices(u8, &ids, group_ids[0..ids.len]);
            again.group_ids = pps.group_ids;
        }
        try testing.expectEqualDeep(pps, again);
    }
    // Without the last three fields where they say nothing.
    var plain: h264.H264Pps = .{ .valid = true, .scaling = sps.scaling };
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Pps(out.begin(), &plain, &sps));
    try testing.expectEqualSlices(u8, &.{ 0b1100_1110, 0b0011_1000, 0b1000_0000 }, out.bytes());
    _ = &plain;
}

/// Weights of a list: each index with its own where `own` has its bit.
fn h264Weights(count: usize, own: u32, luma_denom: u8, chroma_denom: u8) h264.H264Weights {
    var weights: h264.H264Weights = .{ .luma_denom = luma_denom, .chroma_denom = chroma_denom };
    for (0..count) |i| {
        weights.luma[i] = .{ @as(i16, 1) << @intCast(luma_denom), 0 };
        weights.chroma[i] = @splat(.{ @as(i16, 1) << @intCast(chroma_denom), 0 });
        if (own >> @intCast(i) & 1 != 0) {
            weights.luma_flag[i] = true;
            weights.luma[i] = .{ @intCast(@as(i32, @intCast(i)) * 9 - 20), @intCast(@as(i32, @intCast(i)) - 3) };
        }
        if (own >> @intCast(i + 16) & 1 != 0) {
            weights.chroma_flag[i] = true;
            weights.chroma[i] = .{ .{ -128, 127 }, .{ @intCast(i), -@as(i16, @intCast(i)) } };
        }
    }
    return weights;
}

test "H.264: slice headers of each kind - IDR, P with list changes, weights and marking, B, SP, SI - written and read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const sps = testSps();
    const pps: h264.H264Pps = .{
        .valid = true,
        .pps_id = 9,
        .sps_id = 3,
        .cabac = true,
        .bottom_field_poc_present = true,
        .num_ref_idx_default = .{ 3, 2 },
        .weighted_pred = true,
        .weighted_bipred_idc = 1,
        .init_qp = 20,
        .init_qs = 30,
        .deblocking_control = true,
        .redundant_pic_cnt_present = true,
        .num_slice_groups = 2,
        .slice_group_map_type = 4,
        .change_rate = 7,
    };
    var slices: [5]h264.H264SliceHeader = @splat(.{});
    slices[0] = .{ .nal_kind = 5, .nal_ref_idc = 3, .idr = true, .kind = .i, .all_same = true, .pps_id = 9, .first_mb = 10, .idr_pic_id = 7, .delta_poc = .{ 5, -1 }, .redundant_pic_cnt = 2, .no_output_of_prior_pics = true, .long_term_reference = true, .qp = 24, .alpha_offset = -4, .beta_offset = 6, .slice_group_change_cycle = 300 };
    slices[1] = .{ .nal_kind = 1, .nal_ref_idc = 2, .kind = .p, .pps_id = 9, .first_mb = 100, .frame_num = 5, .field_pic = true, .bottom_field = true, .delta_poc = .{ -9, 0 }, .num_ref_idx = .{ 7, 0 }, .list_op_count = .{ 3, 0 }, .weighted = true, .adaptive_marking = true, .mmco_count = 6, .cabac_init_idc = 2, .qp = 30, .disable_deblocking = 1, .slice_group_change_cycle = 1 };
    slices[1].list_ops[0][0..3].* = .{ .{ .idc = 0, .value = 3 }, .{ .idc = 1, .value = 0 }, .{ .idc = 2, .value = 1 } };
    slices[1].weights[0] = h264Weights(7, 0x0045_0013, 5, 3);
    slices[1].mmco[0..6].* = .{ .{ .op = 1, .a = 2 }, .{ .op = 2, .a = 3 }, .{ .op = 3, .a = 1, .b = 2 }, .{ .op = 6, .b = 1 }, .{ .op = 4, .a = 3 }, .{ .op = 5 } };
    slices[2] = .{ .nal_kind = 1, .kind = .b, .pps_id = 9, .first_mb = 2000, .frame_num = 6, .delta_poc = .{ 4, 1 }, .direct_spatial = true, .num_ref_idx = .{ 3, 3 }, .list_op_count = .{ 1, 2 }, .weighted = true, .qp = 51, .slice_group_change_cycle = 600 };
    slices[2].list_ops[0][0] = .{ .idc = 1, .value = 7 };
    slices[2].list_ops[1][0..2].* = .{ .{ .idc = 0, .value = 1 }, .{ .idc = 2, .value = 4 } };
    slices[2].weights[0] = h264Weights(3, 0x0001_0002, 7, 0);
    slices[2].weights[1] = h264Weights(3, 0x0004_0001, 7, 0);
    slices[3] = .{ .nal_kind = 1, .nal_ref_idc = 1, .kind = .sp, .all_same = true, .pps_id = 9, .frame_num = 7, .num_ref_idx = .{ 3, 0 }, .weighted = true, .sp_for_switch = true, .qp = -12, .qs = 28, .cabac_init_idc = 1 };
    slices[3].weights[0] = h264Weights(3, 0, 0, 0);
    slices[4] = .{ .nal_kind = 1, .kind = .si, .pps_id = 9, .frame_num = 8, .qp = 0, .qs = 51, .disable_deblocking = 2, .alpha_offset = 12, .beta_offset = -12 };
    var out: Out = .{};
    var again: h264.H264SliceHeader = .{};
    for (&slices) |*slice| {
        var marks: h264.H264SliceMarks = .{};
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteH264Slice(out.begin(), slice, &sps, &pps, &marks));
        var b = h264sets.bits.Bits.init(out.bytes());
        try h264slice.parse(&b, &again, .{ .ref_idc = @intCast(slice.nal_ref_idc), .kind = @intCast(slice.nal_kind) }, &sps, &pps);
        try testing.expectEqualDeep(slice.*, again);
        try testing.expectEqual(@as(usize, out.bits.bit_pos), b.pos);
        try h264Marks(out.bytes(), &marks, slice, &pps);
    }
    // Refused: P with no reference, a quantiser past 51, an odd offset, a
    // change of the multiview extension; the marks left alone.
    var wrong = slices[1];
    wrong.num_ref_idx[0] = 0;
    var marks: h264.H264SliceMarks = .{ .slice_qp_delta = .{ .bit = 77 } };
    const bits = out.begin();
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteH264Slice(bits, &wrong, &sps, &pps, &marks));
    wrong = slices[0];
    wrong.qp = 52;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteH264Slice(bits, &wrong, &sps, &pps, &marks));
    wrong.qp = 30;
    wrong.alpha_offset = 3;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteH264Slice(bits, &wrong, &sps, &pps, &marks));
    wrong = slices[1];
    wrong.list_ops[0][1].idc = 4;
    try testing.expectEqual(vp.VPERR_UNSUPPORTED, vpb.WriteH264Slice(bits, &wrong, &sps, &pps, &marks));
    try testing.expectEqual(@as(u32, 0), bits.bit_pos);
    try testing.expectEqual(@as(u32, 77), marks.slice_qp_delta.bit);
    // Too small a buffer.
    var small: [3]u8 = undefined;
    var tight: vp.VideoBits = .{ .buffer = &small, .size = small.len };
    try testing.expectEqual(vp.VPERR_OVERFLOW, vpb.WriteH264Slice(&tight, &slices[1], &sps, &pps, null));
    try testing.expectEqual(@as(u32, 0), tight.bit_pos);
}

// --- HEVC made by hand ---------------------------------------------------------

fn hevcTestSps() hevc.HevcSps {
    var sps: hevc.HevcSps = .{
        .valid = true,
        .sps_id = 7,
        .profile_idc = 4,
        .level_idc = 120,
        .profile_compat = 1 << 4,
        .max_sub_layers = 3,
        .chroma_format_idc = 3,
        .bit_depth_luma = 12,
        .bit_depth_chroma = 12,
        .log2_max_poc_lsb = 10,
        .width = 416,
        .height = 240,
        .conf_left = 2,
        .conf_bottom = 6,
        .max_dec_pic_buffering = 6,
        .max_num_reorder = 2,
        .max_latency = 5,
        .log2_min_cb = 3,
        .log2_ctb = 5,
        .log2_min_tb = 2,
        .log2_max_tb = 5,
        .max_th_depth_inter = 2,
        .max_th_depth_intra = 1,
        .scaling_enabled = true,
        .amp = true,
        .sao = true,
        .pcm = true,
        .pcm_depth_luma = 8,
        .pcm_depth_chroma = 7,
        .log2_min_pcm = 3,
        .log2_max_pcm = 4,
        .pcm_loop_filter_disabled = true,
        .num_st_rps = 3,
        .long_term_present = true,
        .num_lt_sps = 2,
        .temporal_mvp = true,
        .strong_intra_smoothing = true,
        .implicit_rdpcm = true,
        .high_precision_offsets = true,
        .persistent_rice = true,
        .timing = true,
        .full_range = true,
        .matrix = 9,
        .colour_primaries = 9,
        .transfer = 16,
        .num_units_in_tick = 1,
        .time_scale = 50,
        .lt_used_sps = 1,
        .vps_id = 5,
        .temporal_id_nesting = false,
        .sub_layer_ordering_present = true,
        .tier = true,
        .constraint_flags = .{ 0x90, 0, 0, 0, 0, 0 },
        .scaling_data_present = true,
        .vui_present = true,
        .aspect_ratio_present = true,
        .aspect_ratio_idc = 14,
        .overscan_present = true,
        .video_signal_present = true,
        .video_format = 1,
        .colour_description_present = true,
        .chroma_loc_present = true,
        .chroma_loc_top = 2,
        .chroma_loc_bottom = 3,
        .neutral_chroma = true,
        .field_seq = true,
        .frame_field_info_present = true,
        .default_display_window = true,
        .def_disp_left = 8,
        .def_disp_right = 4,
        .def_disp_top = 2,
        .def_disp_bottom = 1,
        .poc_proportional_to_timing = true,
        .num_ticks_poc_diff_one = 2,
        .restriction = true,
        .tiles_fixed_structure = true,
        .mv_over_pic_boundaries = false,
        .restricted_ref_pic_lists = true,
        .min_spatial_segmentation = 4,
        .max_bytes_per_pic_denom = 3,
        .max_bits_per_min_cu_denom = 0,
        .log2_max_mv_length_horizontal = 13,
        .log2_max_mv_length_vertical = 12,
    };
    sps.lt_poc_lsb_sps[0] = 100;
    sps.lt_poc_lsb_sps[1] = 37;
    for (sps.lt_poc_lsb_sps[2..]) |*lsb| lsb.* = 0;
    for (&sps.st_rps) |*set| set.* = .{};
    sps.st_rps[0] = .{ .num_negative = 2, .num_positive = 1, .used_s0 = 0b01, .used_s1 = 0b1 };
    sps.st_rps[0].delta_s0[0..2].* = .{ -1, -3 };
    sps.st_rps[0].delta_s1[0] = 2;
    sps.st_rps[1] = .{ .num_negative = 1, .used_s0 = 1 };
    sps.st_rps[1].delta_s0[0] = -2;
    sps.st_rps[2] = .{ .num_negative = 1, .used_s0 = 1 };
    sps.st_rps[2].delta_s0[0] = -1;
    // Lists of their own, copies of earlier ones and of the default.
    var lists = hevc.HevcScaling.default();
    for (0..16) |i| lists.coef[0][1][i] = @intCast(8 + i);
    lists.coef[1][3] = lists.coef[1][0];
    for (0..64) |i| lists.coef[2][0][i] = @intCast(250 - i);
    lists.dc[0][0] = 20;
    lists.coef[2][4] = lists.coef[2][0];
    lists.dc[0][4] = 20;
    for (0..64) |i| lists.coef[3][3][i] = @intCast(1 + i);
    lists.dc[1][3] = 255;
    for ([_]usize{ 1, 2, 4, 5 }) |m| {
        lists.coef[3][m] = lists.coef[2][m];
        lists.dc[1][m] = lists.dc[0][m];
    }
    sps.scaling = lists;
    return sps;
}

fn hevcTestPps() hevc.HevcPps {
    var pps: hevc.HevcPps = .{
        .valid = true,
        .pps_id = 40,
        .sps_id = 7,
        .dependent_slice_segments = true,
        .output_flag_present = true,
        .num_extra_slice_header_bits = 2,
        .sign_data_hiding = true,
        .cabac_init_present = true,
        .num_ref_idx_default = .{ 4, 3 },
        .constrained_intra_pred = true,
        .transform_skip = true,
        .cu_qp_delta_enabled = true,
        .diff_cu_qp_delta_depth = 1,
        .cb_qp_offset = -3,
        .cr_qp_offset = 4,
        .slice_chroma_qp_offsets_present = true,
        .weighted_pred = true,
        .weighted_bipred = true,
        .tiles = true,
        .entropy_coding_sync = true,
        .uniform_spacing = false,
        .loop_filter_across_tiles = false,
        .loop_filter_across_slices = true,
        .deblocking_override_enabled = true,
        .beta_offset = 4,
        .tc_offset = -2,
        .scaling_present = true,
        .lists_modification_present = true,
        .log2_parallel_merge_level = 3,
        .slice_header_extension_present = true,
        .log2_max_transform_skip_size = 4,
        .cross_component_prediction = true,
        .chroma_qp_offset_list_enabled = true,
        .diff_cu_chroma_qp_offset_depth = 1,
        .chroma_qp_offset_list_len = 2,
        .cb_qp_offset_list = .{ 1, 2, 0, 0, 0, 0 },
        .cr_qp_offset_list = .{ -1, -2, 0, 0, 0, 0 },
        .log2_sao_offset_scale_luma = 2,
        .log2_sao_offset_scale_chroma = 1,
        .init_qp = -4,
        .num_tile_columns = 3,
        .num_tile_rows = 2,
        .scaling = hevc.HevcScaling.default(),
    };
    pps.column_width = @splat(0);
    pps.row_height = @splat(0);
    pps.column_width[0..2].* = .{ 3, 4 };
    pps.row_height[0] = 3;
    return pps;
}

test "HEVC: a video, a sequence and a picture parameter set of every part written and read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const Sets = struct { sps: hevc.HevcSps, again: hevc.HevcSps, pps: hevc.HevcPps, pps_again: hevc.HevcPps };
    const sets = try testing.allocator.create(Sets);
    defer testing.allocator.destroy(sets);
    sets.sps = hevcTestSps();
    sets.pps = hevcTestPps();
    const vps: hevc.HevcVps = .{
        .valid = true,
        .vps_id = 5,
        .max_sub_layers = 3,
        .temporal_id_nesting = false,
        .tier = true,
        .profile_idc = 4,
        .profile_compat = 1 << 4,
        .constraint_flags = .{ 0x90, 0, 0, 0, 0, 0 },
        .level_idc = 120,
        .sub_layer_ordering_present = true,
        .max_dec_pic_buffering = 6,
        .max_num_reorder = 2,
        .max_latency_increase_plus1 = 4,
        .timing = true,
        .num_units_in_tick = 1,
        .time_scale = 50,
        .poc_proportional_to_timing = true,
        .num_ticks_poc_diff_one = 2,
    };
    var out: Out = .{};
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcVps(out.begin(), &vps));
    var vps_again: hevc.HevcVps = .{};
    var b = hevcsets.bits.Bits.init(out.bytes());
    try hevcsets.params.parseVps(&b, &vps_again);
    try testing.expectEqualDeep(vps, vps_again);

    try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcSps(out.begin(), &sets.sps));
    b = hevcsets.bits.Bits.init(out.bytes());
    _ = try hevcsets.params.parseSps(&b, &sets.again, .{});
    try testing.expectEqualDeep(plainSps(&sets.sps), plainSps(&sets.again));

    try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcPps(out.begin(), &sets.pps));
    b = hevcsets.bits.Bits.init(out.bytes());
    _ = try hevcsets.params.parsePps(&b, &sets.pps_again, &sets.sps);
    try testing.expectEqualDeep(plainPps(&sets.pps), plainPps(&sets.pps_again));

    var wrong = sets.pps;
    wrong.beta_offset = 5;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteHevcPps(out.begin(), &wrong));
}

/// HEVC weights as they are used: the default where `own` has no bit.
fn hevcWeights(count: usize, own: u32, list: usize, weights: *hevc.HevcWeights) void {
    for (0..count) |i| {
        weights.luma_weight[list][i] = @as(i16, 1) << @intCast(weights.luma_log2_denom);
        weights.chroma_weight[list][i] = @splat(@as(i16, 1) << @intCast(weights.chroma_log2_denom));
        if (own >> @intCast(i) & 1 != 0) {
            weights.luma_weight[list][i] += @intCast(i * 5);
            weights.luma_offset[list][i] = @intCast(@as(i32, @intCast(i)) * 300 - 600);
        }
        if (own >> @intCast(i + 16) & 1 != 0) {
            weights.chroma_weight[list][i] = .{ 20, 3 };
            weights.chroma_offset[list][i] = .{ 100, -2000 };
        }
    }
}

test "HEVC: slice segment headers - IDR, B with its own set, long-term pictures, list changes and weights, a dependent one, P - written and read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const State = struct {
        sps: hevc.HevcSps,
        pps: hevc.HevcPps,
        slices: [4]hevc.HevcSliceHeader,
        again: hevc.HevcSliceHeader,
        points: [hevc.max_entry_points]u32,
        sizes: [2][hevc.max_entry_points]u32,
    };
    const st = try testing.allocator.create(State);
    defer testing.allocator.destroy(st);
    st.sps = hevcTestSps();
    st.pps = hevcTestPps();
    const entry_sizes = [_]u32{ 10, 300, 7, 4096, 1 };
    const slices = &st.slices;
    slices[0] = .{ .nal_type = hevc.HEVC_NAL_IDR_W_RADL, .first_slice_in_pic = true, .no_output_of_prior_pics = true, .pps_id = 40, .slice_type = .i, .pic_output = false, .sao_luma = true, .qp = 22, .cb_qp_offset = 1, .cr_qp_offset = -2, .cu_chroma_qp_offset = true, .deblocking_disabled = true, .beta_offset = 4, .tc_offset = -2, .loop_filter_across_slices = false, .num_entry_points = entry_sizes.len, .entry_points = &entry_sizes };
    slices[1] = .{ .nal_type = hevc.HEVC_NAL_TRAIL_R, .pps_id = 40, .segment_address = 7, .slice_addr = 7, .slice_type = .b, .poc_lsb = 300, .num_lt = 2, .temporal_mvp = true, .sao_chroma = true, .num_ref_idx = .{ 5, 2 }, .list_modified = .{ true, false }, .mvd_l1_zero = true, .cabac_init = true, .collocated_from_l0 = false, .collocated_ref_idx = 1, .weighted = true, .max_num_merge_cand = 3, .qp = 35, .cb_qp_offset = -9, .beta_offset = 4, .tc_offset = -2, .loop_filter_across_slices = true, .lt_used = 0b01, .lt_msb_present = 0b10 };
    slices[1].list_entry[0][0..5].* = .{ 3, 2, 1, 0, 3 };
    slices[1].st_rps = .{ .num_negative = 2, .num_positive = 1, .used_s0 = 0b11, .used_s1 = 0b1 };
    slices[1].st_rps.delta_s0[0..2].* = .{ -1, -4 };
    slices[1].st_rps.delta_s1[0] = 3;
    slices[1].lt_poc_lsb = @splat(0);
    slices[1].lt_msb_cycle = @splat(0);
    slices[1].lt_poc_lsb[0..2].* = .{ 100, 37 };
    slices[1].lt_msb_cycle[0..2].* = .{ 0, 2 };
    slices[1].weights = .{ .luma_log2_denom = 6, .chroma_log2_denom = 4 };
    hevcWeights(5, 0x0003_0005, 0, &slices[1].weights);
    hevcWeights(2, 0x0001_0002, 1, &slices[1].weights);
    slices[2] = slices[1];
    slices[2].dependent = true;
    slices[2].segment_address = 20;
    slices[2].num_entry_points = 2;
    slices[2].entry_points = entry_sizes[1..].ptr;
    slices[3] = .{ .nal_type = hevc.HEVC_NAL_TRAIL_N, .pps_id = 40, .segment_address = 103, .slice_addr = 103, .slice_type = .p, .poc_lsb = 1023, .st_rps_sps = true, .st_rps_idx = 2, .num_ref_idx = .{ 4, 0 }, .max_num_merge_cand = 5, .qp = -24, .beta_offset = 4, .tc_offset = -2, .weighted = true, .loop_filter_across_slices = true };
    hevcWeights(4, 0, 0, &slices[3].weights);
    var out: Out = .{};
    var prev: hevc.HevcSliceHeader = .{};
    for (slices) |*slice| {
        var marks: hevc.HevcSliceMarks = .{};
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteHevcSlice(out.begin(), slice, &st.sps, &st.pps, &marks));
        try testing.expectEqual(@as(u32, 0), out.bits.bit_pos % 8);
        var b = hevcsets.bits.Bits.init(out.bytes());
        const unit: hevcsets.nal.Header = .{ .kind = @intCast(slice.nal_type), .layer = 0, .tid = 0 };
        try hevcslice.parse(&b, &st.again, &st.points, unit, &st.sps, &st.pps, &prev);
        var expected = slice.*;
        expected.data_offset = st.again.data_offset;
        expected.st_rps_bits = st.again.st_rps_bits;
        try testing.expectEqual(out.bits.bit_pos / 8, st.again.data_offset);
        try testing.expectEqualDeep(plainSlice(&expected, &st.sizes[0]), plainSlice(&st.again, &st.sizes[1]));
        try testing.expectEqualSlices(u32, st.sizes[0][0..slice.num_entry_points], st.sizes[1][0..slice.num_entry_points]);
        try hevcMarks(out.bytes(), &marks, slice, &st.pps);
        if (!slice.dependent) prev = st.again;
    }
    // Refused: a dependent first segment, an override the picture does not
    // allow, entry points without their sizes.
    var wrong = slices[0];
    wrong.dependent = true;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteHevcSlice(out.begin(), &wrong, &st.sps, &st.pps, null));
    wrong = slices[0];
    wrong.entry_points = null;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteHevcSlice(out.begin(), &wrong, &st.sps, &st.pps, null));
    var strict = st.pps;
    strict.deblocking_override_enabled = false;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteHevcSlice(out.begin(), &slices[0], &st.sps, &strict, null));
}

// --- AV1 made by hand ----------------------------------------------------------

fn av1TestSequence() av1.Av1Sequence {
    var seq: av1.Av1Sequence = .{
        .timing_info_present_flag = true,
        .num_units_in_display_tick = 1001,
        .time_scale = 60000,
        .equal_picture_interval = true,
        .num_ticks_per_picture = 2,
        .decoder_model_info_present_flag = true,
        .buffer_removal_time_length = 12,
        .frame_presentation_time_length = 8,
        .initial_display_delay_present_flag = true,
        .operating_points = 2,
        .frame_width_bits = 10,
        .frame_height_bits = 9,
        .max_frame_width = 640,
        .max_frame_height = 360,
        .enable_filter_intra = true,
        .enable_intra_edge_filter = true,
        .enable_interintra_compound = true,
        .enable_masked_compound = true,
        .enable_warped_motion = true,
        .enable_dual_filter = true,
        .enable_order_hint = true,
        .enable_jnt_comp = true,
        .enable_ref_frame_mvs = true,
        .order_hint_bits = 7,
        .enable_superres = true,
        .enable_cdef = true,
        .enable_restoration = true,
        .bit_depth = 10,
        .color_primaries = 9,
        .transfer_characteristics = 16,
        .matrix_coefficients = 9,
        .color_range = true,
        .chroma_sample_position = 1,
        .separate_uv_delta_q = true,
        .film_grain_params_present = true,
        .buffer_delay_length = 10,
        .num_units_in_decoding_tick = 1000,
        .color_description_present_flag = true,
    };
    seq.operating_point_idc[0..2].* = .{ 0x103, 0x101 };
    seq.seq_level_idx[0..2].* = .{ 12, 4 };
    seq.seq_tier[0] = true;
    seq.decoder_model_present_for_this_op[0] = true;
    seq.decoder_buffer_delay[0] = 100;
    seq.encoder_buffer_delay[0] = 200;
    seq.low_delay_mode_flag[0] = true;
    seq.initial_display_delay_present_for_this_op[0] = true;
    seq.initial_display_delay[0] = 5;
    seq.chosen_operating_point_idc = 0x103;
    return seq;
}

test "AV1: sequence headers - of every part, a reduced still picture's, sRGB's - written and read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    var still: av1.Av1Sequence = .{
        .seq_profile = 2,
        .still_picture = true,
        .reduced_still_picture_header = true,
        .frame_width_bits = 16,
        .frame_height_bits = 12,
        .max_frame_width = 65536,
        .max_frame_height = 3000,
        .use_128x128_superblock = true,
        .enable_cdef = true,
        .bit_depth = 12,
        .subsampling_y = 0,
        .seq_force_screen_content_tools = 2,
    };
    still.seq_level_idx[0] = 9;
    var srgb: av1.Av1Sequence = .{
        .seq_profile = 1,
        .frame_width_bits = 8,
        .frame_height_bits = 8,
        .max_frame_width = 256,
        .max_frame_height = 1,
        .seq_force_screen_content_tools = 1,
        .seq_force_integer_mv = 0,
        .color_primaries = av1.CP_BT_709,
        .transfer_characteristics = av1.TC_SRGB,
        .matrix_coefficients = av1.MC_IDENTITY,
        .color_range = true,
        .subsampling_x = 0,
        .subsampling_y = 0,
        .color_description_present_flag = true,
    };
    srgb.seq_level_idx[0] = 31;
    var out: Out = .{};
    for ([_]av1.Av1Sequence{ av1TestSequence(), still, srgb }) |seq| {
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Sequence(out.begin(), &seq));
        try testing.expectEqual(@as(u32, 0), out.bits.bit_pos % 8);
        try testing.expectEqualDeep(seq, try av1header.sequence(out.bytes()));
    }
    var wrong = srgb;
    wrong.subsampling_x = 1;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteAv1Sequence(out.begin(), &wrong));
    wrong = still;
    wrong.bit_depth = 9;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteAv1Sequence(out.begin(), &wrong));
}

/// The fields of a frame header the syntax codes: what a header written
/// from them is read back with.
const av1_coded = .{
    "show_existing_frame",       "frame_to_show_map_idx",        "frame_type",                   "show_frame",
    "showable_frame",            "disable_cdf_update",           "allow_screen_content_tools",   "frame_size_override_flag",
    "order_hint",                "primary_ref_frame",            "refresh_frame_flags",          "allow_intrabc",
    "ref_frame_idx",             "allow_high_precision_mv",      "interpolation_filter",         "is_motion_mode_switchable",
    "use_ref_frame_mvs",         "disable_frame_end_update_cdf", "frame_width",                  "frame_height",
    "upscaled_width",            "render_width",                 "render_height",                "use_superres",
    "superres_denom",            "tile_cols",                    "tile_rows",                    "tile_cols_log2",
    "tile_rows_log2",            "mi_col_starts",                "mi_row_starts",                "context_update_tile_id",
    "tile_size_bytes",           "base_q_idx",                   "delta_q_y_dc",                 "delta_q_u_dc",
    "delta_q_u_ac",              "delta_q_v_dc",                 "delta_q_v_ac",                 "using_qmatrix",
    "qm_y",                      "qm_u",                         "qm_v",                         "delta_q_present",
    "delta_q_res",               "delta_lf_present",             "delta_lf_res",                 "delta_lf_multi",
    "segmentation_enabled",      "segmentation_update_map",      "segmentation_temporal_update", "segmentation_update_data",
    "feature_enabled",           "feature_data",                 "loop_filter_level",            "loop_filter_sharpness",
    "loop_filter_delta_enabled", "loop_filter_ref_deltas",       "loop_filter_mode_deltas",      "cdef_damping",
    "cdef_bits",                 "cdef_y_pri_strength",          "cdef_y_sec_strength",          "cdef_uv_pri_strength",
    "cdef_uv_sec_strength",      "frame_restoration_type",       "loop_restoration_size",        "tx_mode",
    "reference_select",          "skip_mode_present",            "allow_warped_motion",          "reduced_tx_set",
    "gm_type",                   "gm_params",                    "film_grain",
};

/// The frames of `av1TestSequence`: a key frame with tiles of their own
/// sizes, segments, superres, every filter and film grain; an inter
/// frame against it with global motion; an intra-only frame kept for
/// later; that frame shown.
fn av1TestFrames(frames: *[4]av1.Av1FrameHeader) void {
    const key = &frames[0];
    key.* = .{
        .frame_type = av1.KEY_FRAME,
        .frame_is_intra = true,
        .show_frame = true,
        .error_resilient_mode = true,
        .allow_screen_content_tools = true,
        .force_integer_mv = true,
        .frame_size_override_flag = true,
        .refresh_frame_flags = 0xFF,
        .upscaled_width = 600,
        .frame_width = 400,
        .frame_height = 352,
        .render_width = 640,
        .render_height = 360,
        .use_superres = true,
        .superres_denom = 12,
        .mi_cols = 100,
        .mi_rows = 88,
        .disable_frame_end_update_cdf = false,
        .tile_cols = 2,
        .tile_rows = 2,
        .tile_cols_log2 = 1,
        .tile_rows_log2 = 1,
        .context_update_tile_id = 3,
        .tile_size_bytes = 2,
        .base_q_idx = 100,
        .delta_q_y_dc = -5,
        .delta_q_u_dc = 3,
        .delta_q_u_ac = -2,
        .delta_q_v_dc = 4,
        .delta_q_v_ac = 1,
        .using_qmatrix = true,
        .qm_y = 3,
        .qm_u = 5,
        .qm_v = 7,
        .delta_q_present = true,
        .delta_q_res = 2,
        .delta_lf_present = true,
        .delta_lf_res = 1,
        .delta_lf_multi = true,
        .segmentation_enabled = true,
        .segmentation_update_map = true,
        .segmentation_update_data = true,
        .loop_filter_level = .{ 10, 12, 5, 6 },
        .loop_filter_sharpness = 3,
        .loop_filter_delta_enabled = true,
        .loop_filter_delta_update = true,
        .loop_filter_ref_deltas = .{ 2, 0, 0, 0, -1, 0, -1, -2 },
        .loop_filter_mode_deltas = .{ 1, 0 },
        .cdef_damping = 5,
        .cdef_bits = 2,
        .cdef_y_pri_strength = .{ 1, 2, 15, 0, 0, 0, 0, 0 },
        .cdef_y_sec_strength = .{ 0, 4, 2, 1, 0, 0, 0, 0 },
        .cdef_uv_pri_strength = .{ 3, 0, 7, 9, 0, 0, 0, 0 },
        .cdef_uv_sec_strength = .{ 4, 4, 0, 2, 0, 0, 0, 0 },
        .enable_cdef = true,
        .frame_restoration_type = .{ av1.RESTORE_WIENER, av1.RESTORE_SGRPROJ, av1.RESTORE_NONE },
        .loop_restoration_size = .{ 128, 64, 64 },
        .uses_lr = true,
        .tx_mode = av1.TX_MODE_SELECT,
        .reduced_tx_set = true,
    };
    key.mi_col_starts[0..3].* = .{ 0, 48, 100 };
    key.mi_row_starts[0..3].* = .{ 0, 32, 88 };
    key.feature_enabled[1][av1.SEG_LVL_ALT_Q] = true;
    key.feature_data[1][av1.SEG_LVL_ALT_Q] = -20;
    key.feature_enabled[2][av1.SEG_LVL_ALT_LF_Y_V] = true;
    key.feature_data[2][av1.SEG_LVL_ALT_LF_Y_V] = 10;
    key.feature_enabled[4][av1.SEG_LVL_REF_FRAME] = true;
    key.feature_data[4][av1.SEG_LVL_REF_FRAME] = 3;
    key.feature_enabled[7][av1.SEG_LVL_GLOBALMV] = true;
    key.film_grain = .{
        .apply_grain = true,
        .grain_seed = 0xBEEF,
        .num_y_points = 2,
        .num_cb_points = 1,
        .grain_scaling_minus_8 = 1,
        .ar_coeff_lag = 1,
        .ar_coeff_shift_minus_6 = 2,
        .grain_scale_shift = 1,
        .cb_mult = 128,
        .cb_luma_mult = 192,
        .cb_offset = 256,
        .overlap_flag = true,
    };
    key.film_grain.point_y_value[0..2].* = .{ 0, 255 };
    key.film_grain.point_y_scaling[0..2].* = .{ 20, 40 };
    key.film_grain.point_cb_value[0] = 128;
    key.film_grain.point_cb_scaling[0] = 30;
    key.film_grain.ar_coeffs_y_plus_128[0..4].* = .{ 100, 128, 140, 0 };
    key.film_grain.ar_coeffs_cb_plus_128[0..5].* = .{ 1, 2, 3, 4, 255 };

    const inter = &frames[1];
    inter.* = .{
        .frame_type = av1.INTER_FRAME,
        .show_frame = true,
        .showable_frame = true,
        .allow_screen_content_tools = true,
        .order_hint = 2,
        .primary_ref_frame = 0,
        .refresh_frame_flags = 0x02,
        .allow_high_precision_mv = true,
        .interpolation_filter = av1.SWITCHABLE,
        .is_motion_mode_switchable = true,
        .use_ref_frame_mvs = true,
        .disable_frame_end_update_cdf = true,
        .upscaled_width = 640,
        .frame_width = 640,
        .frame_height = 360,
        .render_width = 640,
        .render_height = 360,
        .mi_cols = 160,
        .mi_rows = 90,
        .tile_cols = 2,
        .tile_rows = 2,
        .tile_cols_log2 = 1,
        .tile_rows_log2 = 1,
        .context_update_tile_id = 1,
        .tile_size_bytes = 4,
        .base_q_idx = 80,
        .segmentation_enabled = true,
        .segmentation_update_map = true,
        .segmentation_temporal_update = true,
        .feature_enabled = key.feature_enabled,
        .feature_data = key.feature_data,
        .loop_filter_level = .{ 0, 0, 0, 0 },
        .loop_filter_delta_enabled = true,
        .loop_filter_delta_update = true,
        .loop_filter_ref_deltas = key.loop_filter_ref_deltas,
        .loop_filter_mode_deltas = .{ -3, 0 },
        .enable_cdef = true,
        .cdef_damping = 3,
        .tx_mode = av1.TX_MODE_LARGEST,
        .reference_select = true,
        .allow_warped_motion = true,
    };
    inter.mi_col_starts[0..3].* = .{ 0, 80, 160 };
    inter.mi_row_starts[0..3].* = .{ 0, 48, 90 };
    // ROTZOOM, AFFINE and TRANSLATION, each on its precision.
    const unit: i32 = 1 << av1.WARPEDMODEL_PREC_BITS;
    inter.gm_type[1] = av1.ROTZOOM;
    inter.gm_params[1] = .{ 7 * 1024, -3 * 1024, unit + 200, -100, 100, unit + 200 };
    inter.gm_type[2] = av1.AFFINE;
    inter.gm_params[2] = .{ -40 * 1024, 2 * 1024, unit - 64, 2, -6, unit + 4000 };
    inter.gm_type[3] = av1.TRANSLATION;
    inter.gm_params[3] = .{ 3 << 13, -(5 << 13), unit, 0, 0, unit };

    frames[2] = .{
        .frame_type = av1.INTRA_ONLY_FRAME,
        .frame_is_intra = true,
        .showable_frame = true,
        .error_resilient_mode = true,
        .allow_screen_content_tools = true,
        .force_integer_mv = true,
        .order_hint = 3,
        .refresh_frame_flags = 0x04,
        .allow_intrabc = true,
        .upscaled_width = 640,
        .frame_width = 640,
        .frame_height = 360,
        .render_width = 640,
        .render_height = 360,
        .mi_cols = 160,
        .mi_rows = 90,
        .base_q_idx = 0,
        .loop_filter_delta_enabled = true,
        .tx_mode = av1.ONLY_4X4,
    };
    frames[2].mi_col_starts[0..2].* = .{ 0, 160 };
    frames[2].mi_row_starts[0..2].* = .{ 0, 90 };
    frames[2].ref_order_hint = .{ 0, 0, 0, 0, 0, 0, 0, 2 };

    frames[3] = .{ .show_existing_frame = true, .frame_to_show_map_idx = 2 };
}

test "AV1: frame headers - key, inter with global motion, intra-only, one shown again, frame ids - written and read back the same" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    const State = struct {
        seq: av1.Av1Sequence,
        frames: [4]av1.Av1FrameHeader,
        slots: Av1Slots,
        out: Out,
        again: Out,
    };
    const st = try testing.allocator.create(State);
    defer testing.allocator.destroy(st);
    st.* = .{ .seq = av1TestSequence(), .frames = undefined, .slots = .{}, .out = .{}, .again = .{} };
    av1TestFrames(&st.frames);
    for (&st.frames) |*frame| {
        var marks: av1.Av1FrameMarks = .{};
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Frame(st.out.begin(), frame, &st.seq, st.slots.primary(frame), &marks));
        var carry = st.slots.carry;
        var b: av1header.Bits = .{ .data = st.out.bytes() };
        const read = try av1header.frame(&b, &st.seq, &st.slots.states, &carry, 0, 0);
        try testing.expectEqual(@as(usize, st.out.bits.bit_pos), b.pos);
        if (!frame.show_existing_frame) {
            inline for (av1_coded) |name| testing.expectEqualDeep(@field(frame.*, name), @field(read, name)) catch |err| {
                std.debug.print("frame header field {s}\n", .{name});
                return err;
            };
            try av1Marks(st.out.bytes(), &marks, frame);
        }
        // Written again from what was read: the same bits.
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Frame(st.again.begin(), &read, &st.seq, st.slots.primary(&read), null));
        try testing.expectEqualSlices(u8, st.out.bytes(), st.again.bytes());
        st.slots.carry = carry;
        st.slots.keep(&st.seq, &read);
    }
    // Frame ids: the inter frame's own and its references' distances to
    // it, the id of the frame shown again.
    var ids = st.seq;
    ids.frame_id_numbers_present_flag = true;
    ids.delta_frame_id_length = 8;
    ids.frame_id_length = 10;
    var with_ids = st.frames[1];
    with_ids.current_frame_id = 700;
    with_ids.delta_frame_id = .{ 1, 2, 3, 4, 5, 6, 256 };
    var shown = st.frames[3];
    shown.display_frame_id = 1023;
    for ([_]*const av1.Av1FrameHeader{ &with_ids, &shown }) |frame| {
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteAv1Frame(st.out.begin(), frame, &ids, st.slots.primary(frame), null));
        var carry = st.slots.carry;
        var b: av1header.Bits = .{ .data = st.out.bytes() };
        const read = try av1header.frame(&b, &ids, &st.slots.states, &carry, 0, 0);
        try testing.expectEqual(@as(usize, st.out.bits.bit_pos), b.pos);
        try testing.expectEqual(frame.current_frame_id, read.current_frame_id);
        try testing.expectEqual(frame.display_frame_id, read.display_frame_id);
        if (!frame.show_existing_frame) try testing.expectEqual(frame.delta_frame_id, read.delta_frame_id);
    }
    // Refused: a reference at a distance of 0 or past the field's bits.
    with_ids.delta_frame_id[2] = 0;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteAv1Frame(st.out.begin(), &with_ids, &ids, st.slots.primary(&with_ids), null));
    with_ids.delta_frame_id[2] = 257;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteAv1Frame(st.out.begin(), &with_ids, &ids, st.slots.primary(&with_ids), null));
    // What is left out: a decoder model's times; refused: a size of a
    // frame that does not say its own, uneven chroma deltas without
    // separate_uv_delta_q.
    var timed = st.seq;
    timed.equal_picture_interval = false;
    try testing.expectEqual(vp.VPERR_UNSUPPORTED, vpb.WriteAv1Frame(st.out.begin(), &st.frames[0], &timed, null, null));
    var wrong = st.frames[0];
    wrong.frame_size_override_flag = false;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteAv1Frame(st.out.begin(), &wrong, &st.seq, null, null));
    var shared = st.seq;
    shared.separate_uv_delta_q = false;
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteAv1Frame(st.out.begin(), &st.frames[0], &shared, null, null));
    try testing.expectEqual(@as(u32, 0), st.out.bits.bit_pos);
}

// --- configuration records -----------------------------------------------------

/// The parameter sets of a record, in Annex B, into `out`.
fn annexB(units: anytype, out: []u8) ![]const u8 {
    var len: usize = 0;
    var it = units;
    while (try it.next()) |unit| {
        @memcpy(out[len..][0..4], &[4]u8{ 0, 0, 0, 1 });
        @memcpy(out[len + 4 ..][0..unit.len], unit);
        len += 4 + unit.len;
    }
    return out[0..len];
}

test "configuration records: ffmpeg's avcC, hvcC and av1C made again byte for byte from their own headers, and read by the parser" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch {};
    const vpb = rig.vpb;
    var headers: [4096]u8 = undefined;
    var out: Out = .{};

    const avcc = @embedFile("headers/high.avcC");
    const h264_units = try annexB((try h264sets.nal.AvcConfig.parse(avcc)).units(), &headers);
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoConfig(out.begin(), vp.VPCODEC_H264, h264_units.ptr, @intCast(h264_units.len)));
    try testing.expectEqualSlices(u8, avcc, out.bytes());

    const hvcc = @embedFile("headers/main.hvcC");
    const hevc_units = try annexB((try hevcsets.nal.HevcConfig.parse(hvcc)).units(), &headers);
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoConfig(out.begin(), vp.VPCODEC_HEVC, hevc_units.ptr, @intCast(hevc_units.len)));
    try testing.expectEqualSlices(u8, hvcc, out.bytes());

    const av1c = @embedFile("headers/aom.av1C");
    try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoConfig(out.begin(), vp.VPCODEC_AV1, av1c[4..].ptr, av1c.len - 4));
    try testing.expectEqualSlices(u8, av1c, out.bytes());

    // From the streams' own headers: records the parser opens with.
    for ([_]struct { codec: u32, stream: []const u8 }{
        .{ .codec = vp.VPCODEC_H264, .stream = rows_h264 },
        .{ .codec = vp.VPCODEC_HEVC, .stream = rows_h265 },
        .{ .codec = vp.VPCODEC_AV1, .stream = t1_ivf },
    }) |track| {
        var data = track.stream;
        if (track.codec == vp.VPCODEC_AV1) {
            var frames = Ivf{ .data = track.stream };
            data = frames.next().?;
        }
        // Everything up to the first slice, or the first temporal unit.
        const len = @min(data.len, 3000);
        try testing.expectEqual(vp.VPERR_OK, vpb.WriteVideoConfig(out.begin(), track.codec, data.ptr, @intCast(len)));
        var err: i32 = 0;
        const parser = vpb.OpenVideoParser(track.codec, out.bytes().ptr, @intCast(out.bytes().len), null, &err);
        try testing.expectEqual(vp.VPERR_OK, err);
        vpb.CloseVideoParser(parser orelse return error.NoParser);
    }
    // Without a sequence's header: refused.
    const pps_only = [_]u8{ 0, 0, 0, 1, 0x68, 0xEB, 0xE3, 0xCB };
    try testing.expectEqual(vp.VPERR_CORRUPT, vpb.WriteVideoConfig(out.begin(), vp.VPCODEC_H264, &pps_only, pps_only.len));
    try testing.expectEqual(@as(u32, 0), out.bits.bit_pos);
    var tiny: [8]u8 = undefined;
    var tight: vp.VideoBits = .{ .buffer = &tiny, .size = tiny.len };
    try testing.expectEqual(vp.VPERR_OVERFLOW, vpb.WriteVideoConfig(&tight, vp.VPCODEC_AV1, av1c[4..].ptr, av1c.len - 4));
    try testing.expect(tight.overflow);
}
