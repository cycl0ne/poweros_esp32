// SPDX-License-Identifier: MIT
//! The writing of headers: what the write calls of this folder share.
//!
//! **The bit writer** (`Writer`) works on the caller's `VideoBits`: it
//! puts bits after `bit_pos`, clearing each byte as it starts on it, and
//! remembers what went wrong rather than stopping - a value the syntax
//! cannot hold (`bad`), a choice the writer leaves out (`unsupported`),
//! bits past the buffer's end (`full`). A call writes its whole header,
//! then `finish` says how it went: on any of the three the bits are put
//! back as they were - `bit_pos` and the byte it falls in - so that a
//! call either writes its header or leaves the buffer as it found it.
//!
//! **The syntax shared** by two calls each: H.264's scaling lists (the
//! sequence's and a picture's parameter set), HEVC's profile_tier_level( )
//! (the video's and the sequence's), its scaling_list_data( ) (the
//! sequence's and a picture's) and its st_ref_pic_set( ) (the sequence's
//! and a slice's). Each writes what the parser of the same syntax
//! (`h264/params.zig`, `hevc/params.zig`) reads back into the same
//! values, choosing the shortest of the codings that say them where the
//! syntax has more than one.

const sdk = @import("sdk");
const vp = sdk.videoparse;

// --- the bit writer ------------------------------------------------------------

pub const Writer = struct {
    bits: *vp.VideoBits,
    /// Where the call began, and the byte that held it as it was.
    start: u32,
    start_byte: u8,
    /// A value the syntax cannot hold was given.
    bad: bool = false,
    /// What the writer leaves out was asked for.
    unsupported: bool = false,
    /// A bit went past the buffer's end.
    full: bool = false,

    pub fn begin(bits: *vp.VideoBits) Writer {
        var w: Writer = .{ .bits = bits, .start = bits.bit_pos, .start_byte = 0 };
        if (bits.buffer) |buffer| {
            const at = bits.bit_pos >> 3;
            if (at < bits.size) w.start_byte = buffer[at];
        }
        return w;
    }

    /// The bits written so far, as `VideoBits.bit_pos` counts them.
    pub fn pos(w: *const Writer) u32 {
        return w.bits.bit_pos;
    }

    /// The field that began at `from` and ends here.
    pub fn markFrom(w: *const Writer, from: u32) vp.VideoMark {
        return .{ .bit = from, .bits = w.bits.bit_pos - from };
    }

    /// u(n) / f(n): `value` in `n` bits (at most 32), the most significant
    /// first. A value that needs more is `bad`.
    pub fn put(w: *Writer, n: u6, value: u32) void {
        if (n < 32 and value >> @intCast(n) != 0) w.bad = true;
        var left: u32 = n;
        const bits = w.bits;
        while (left > 0) {
            const at = bits.bit_pos;
            const room: u32 = 8 - (at & 7);
            const take: u32 = @min(room, left);
            const chunk: u32 = @intCast((@as(u64, value) >> @intCast(left - take)) & ((@as(u64, 1) << @intCast(take)) - 1));
            const byte = at >> 3;
            if (bits.buffer != null and byte < bits.size) {
                const buffer = bits.buffer.?;
                if (at & 7 == 0) buffer[byte] = 0;
                buffer[byte] |= @intCast(chunk << @intCast(room - take));
            } else w.full = true;
            bits.bit_pos += take;
            left -= take;
        }
    }

    pub fn flag(w: *Writer, value: bool) void {
        w.put(1, @intFromBool(value));
    }

    /// ue(v): an unsigned Exp-Golomb code, up to 2^32 - 2.
    pub fn ue(w: *Writer, value: u32) void {
        if (value == 0xFFFF_FFFF) {
            w.bad = true;
            return;
        }
        const code: u32 = value + 1;
        const len: u6 = @intCast(32 - @clz(code));
        w.put(len - 1, 0);
        w.put(len, code);
    }

    /// se(v): a signed Exp-Golomb code.
    pub fn se(w: *Writer, value: i32) void {
        const magnitude: u32 = @abs(value);
        if (magnitude > 0x7FFF_FFFF) {
            w.bad = true;
            return;
        }
        w.ue(if (value > 0) 2 * magnitude - 1 else 2 * magnitude);
    }

    /// rbsp_trailing_bits( ) and AV1's trailing_bits( ): a one, then
    /// zeros to the next byte.
    pub fn trailing(w: *Writer) void {
        w.put(1, 1);
        w.zeros();
    }

    /// Zeros to the next byte (AV1's byte_alignment( )).
    pub fn zeros(w: *Writer) void {
        const rest: u32 = (8 - (w.bits.bit_pos & 7)) & 7;
        w.put(@intCast(rest), 0);
    }

    /// VPERR_OK, or what went wrong - and then the bits put back as they
    /// were.
    pub fn finish(w: *Writer) i32 {
        if (!w.bad and !w.unsupported and !w.full) return vp.VPERR_OK;
        const bits = w.bits;
        bits.bit_pos = w.start;
        if (bits.buffer) |buffer| {
            const at = w.start >> 3;
            if (at < bits.size) buffer[at] = w.start_byte;
        }
        if (w.unsupported) return vp.VPERR_UNSUPPORTED;
        if (w.bad) return vp.VPERR_CORRUPT;
        bits.overflow = true;
        return vp.VPERR_OVERFLOW;
    }
};

/// Ceil( Log2( n ) ): the bits of a field that counts to n - 1.
pub fn ceilLog2(n: u32) u6 {
    if (n <= 1) return 0;
    return @intCast(32 - @clz(n - 1));
}

// --- H.264's scaling lists -------------------------------------------------------

const h264 = vp.h264;

/// Default_4x4_Intra and _Inter (Table 7-3), and the 8x8 ones (Table
/// 7-4), in raster order.
pub const h264_default4: [2][16]u8 = .{
    .{ 6, 13, 20, 28, 13, 20, 28, 32, 20, 28, 32, 37, 28, 32, 37, 42 },
    .{ 10, 14, 20, 24, 14, 20, 24, 27, 20, 24, 27, 30, 24, 27, 30, 34 },
};
pub const h264_default8: [2][64]u8 = .{
    .{ 6, 10, 13, 16, 18, 23, 25, 27, 10, 11, 16, 18, 23, 25, 27, 29, 13, 16, 18, 23, 25, 27, 29, 31, 16, 18, 23, 25, 27, 29, 31, 33, 18, 23, 25, 27, 29, 31, 33, 36, 23, 25, 27, 29, 31, 33, 36, 38, 25, 27, 29, 31, 33, 36, 38, 40, 27, 29, 31, 33, 36, 38, 40, 42 },
    .{ 9, 13, 15, 17, 19, 21, 22, 24, 13, 13, 17, 19, 21, 22, 24, 25, 15, 17, 19, 21, 22, 24, 25, 27, 17, 19, 21, 22, 24, 25, 27, 28, 19, 21, 22, 24, 25, 27, 28, 30, 21, 22, 24, 25, 27, 28, 30, 32, 22, 24, 25, 27, 28, 30, 32, 33, 24, 25, 27, 28, 30, 32, 33, 35 },
};

fn same(a: []const u8, b: []const u8) bool {
    for (a, b) |x, y| if (x != y) return false;
    return true;
}

/// A difference of scale values as delta_scale codes it: modulo 256,
/// from -128 to 127.
fn wrapDelta(delta: i32) i32 {
    return ((delta + 128) & 255) - 128;
}

/// The bits se(v) takes for `value`.
fn seBits(value: i32) u32 {
    const magnitude: u32 = @abs(value);
    const code: u64 = if (value > 0) 2 * @as(u64, magnitude) else 2 * @as(u64, magnitude) + 1;
    return 2 * (64 - @clz(code)) - 1;
}

/// scaling_list( ) (7.3.2.1.1.1) of `list` (raster order) in `scan`'s
/// order: its deltas, the last values that repeat the one before them
/// left to a delta that ends the list where that is shorter.
fn h264ScalingList(w: *Writer, list: []const u8, scan: []const u8) void {
    const n = list.len;
    var run = n;
    while (run > 1 and list[scan[run - 1]] == list[scan[run - 2]]) run -= 1;
    // Ending at `run` costs the delta that makes the next scale 0; the
    // values after it as zero deltas cost a bit each.
    if (run < n and seBits(wrapDelta(-@as(i32, list[scan[run - 1]]))) >= n - run) run = n;
    var last: i32 = 8;
    for (0..run) |j| {
        const value: i32 = list[scan[j]];
        if (value == 0) w.bad = true;
        w.se(wrapDelta(value - last));
        last = value;
    }
    if (run < n) w.se(wrapDelta(-last));
}

/// The scaling lists of an SPS or a PPS (7.3.2.1, 7.3.2.2): each one's
/// present flag, and the list where it is not what the fall-back gives
/// (Table 7-2: rule A from the defaults, rule B from `fallback`, the
/// sequence's lists). `lists8` of the six 8x8 lists are coded.
pub fn h264ScalingLists(w: *Writer, lists: *const h264.H264Scaling, lists8: u32, fallback: ?*const h264.H264Scaling) void {
    for (0..6) |i| {
        const default = &h264_default4[if (i < 3) 0 else 1];
        const inferred: *const [16]u8 = if (i == 0 or i == 3) (if (fallback) |f| &f.m4[i] else default) else &lists.m4[i - 1];
        if (same(&lists.m4[i], inferred)) {
            w.flag(false);
        } else {
            w.flag(true);
            if (same(&lists.m4[i], default)) w.se(-8) else h264ScalingList(w, &lists.m4[i], &h264.zigzag4);
        }
    }
    for (0..lists8) |i| {
        const default = &h264_default8[i & 1];
        const inferred: *const [64]u8 = if (i < 2) (if (fallback) |f| &f.m8[i] else default) else &lists.m8[i - 2];
        if (same(&lists.m8[i], inferred)) {
            w.flag(false);
        } else {
            w.flag(true);
            if (same(&lists.m8[i], default)) w.se(-8) else h264ScalingList(w, &lists.m8[i], &h264.zigzag8);
        }
    }
}

// --- HEVC's shared syntax --------------------------------------------------------

const hevc = vp.hevc;

/// profile_tier_level( 1, maxNumSubLayersMinus1 ) (7.3.3) from `s`, an
/// `HevcSps` or an `HevcVps`: the general profile, tier and level; no
/// sub-layer says its own.
pub fn hevcProfileTierLevel(w: *Writer, s: anytype, max_sub_layers_minus1: u32) void {
    w.put(2, s.profile_space);
    w.flag(s.tier);
    w.put(5, s.profile_idc);
    w.put(32, @bitReverse(s.profile_compat));
    for (s.constraint_flags) |byte| w.put(8, byte);
    w.put(8, s.level_idc);
    for (0..max_sub_layers_minus1) |_| {
        w.flag(false); // sub_layer_profile_present_flag
        w.flag(false); // sub_layer_level_present_flag
    }
    if (max_sub_layers_minus1 > 0) {
        for (max_sub_layers_minus1..8) |_| w.put(2, 0);
    }
}

/// scaling_list_data( ) (7.3.4) of `lists`: each list a copy of the
/// default or of an earlier one where it is one, its coefficients
/// otherwise.
pub fn hevcScalingListData(w: *Writer, lists: *const hevc.HevcScaling) void {
    const defaults = hevc.HevcScaling.default();
    for (0..4) |size| {
        const coefs: usize = if (size == 0) 16 else 64;
        const step: usize = if (size == 3) 3 else 1;
        var m: usize = 0;
        while (m < 6) : (m += step) {
            const list = lists.coef[size][m][0..coefs];
            const dc: u8 = if (size > 1) lists.dc[size - 2][m] else 16;
            // scaling_list_pred_matrix_id_delta: 0 the default, k the list
            // k steps before.
            var predicted: ?usize = null;
            if (same(list, defaults.coef[size][m][0..coefs]) and dc == 16) predicted = 0;
            if (predicted == null) {
                var delta: usize = 1;
                while (delta * step <= m) : (delta += 1) {
                    const ref = m - delta * step;
                    const ref_dc: u8 = if (size > 1) lists.dc[size - 2][ref] else 16;
                    if (same(list, lists.coef[size][ref][0..coefs]) and dc == ref_dc) {
                        predicted = delta;
                        break;
                    }
                }
            }
            if (predicted) |delta| {
                w.flag(false);
                w.ue(@intCast(delta));
                continue;
            }
            w.flag(true);
            var next: i32 = 8;
            if (size > 1) {
                if (dc == 0) w.bad = true;
                w.se(@as(i32, dc) - 8);
                next = dc;
            }
            for (list) |coef| {
                if (coef == 0) w.bad = true;
                w.se(wrapDelta(@as(i32, coef) - next));
                next = coef;
            }
        }
    }
}

/// st_ref_pic_set( idx ) (7.3.7) of `set`, coded on its own - not
/// predicted from another; `idx` decides whether the prediction flag is
/// there to say so.
pub fn hevcStRefPicSet(w: *Writer, set: *const hevc.HevcStRps, idx: u32) void {
    if (idx != 0) w.flag(false); // inter_ref_pic_set_prediction_flag
    if (set.num_negative > hevc.max_rps or set.num_positive > hevc.max_rps) {
        w.bad = true;
        return;
    }
    w.ue(set.num_negative);
    w.ue(set.num_positive);
    var poc: i32 = 0;
    for (0..set.num_negative) |i| {
        const step = poc - set.delta_s0[i];
        if (step < 1) w.bad = true;
        w.ue(@intCast(@max(step, 1) - 1));
        w.flag(set.used_s0 >> @intCast(i) & 1 != 0);
        poc = set.delta_s0[i];
    }
    poc = 0;
    for (0..set.num_positive) |i| {
        const step = set.delta_s1[i] - poc;
        if (step < 1) w.bad = true;
        w.ue(@intCast(@max(step, 1) - 1));
        w.flag(set.used_s1 >> @intCast(i) & 1 != 0);
        poc = set.delta_s1[i];
    }
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "fixed fields and Exp-Golomb codes, a byte cleared as it is started, and the bits put back" {
    var buffer: [4]u8 = .{ 0xFF, 0xFF, 0xFF, 0xFF };
    var bits: vp.VideoBits = .{ .buffer = &buffer, .size = buffer.len };
    var w = Writer.begin(&bits);
    w.put(1, 1);
    w.ue(0);
    w.ue(1);
    w.ue(2);
    w.ue(3);
    w.se(-2);
    // 1 | 1 | 010 | 011 | 00100 | 00101 -> 1101 0011 0010 0001 01
    try testing.expectEqual(vp.VPERR_OK, w.finish());
    try testing.expectEqual(@as(u32, 18), bits.bit_pos);
    try testing.expectEqualSlices(u8, &.{ 0b1101_0011, 0b0010_0001, 0b0100_0000 }, buffer[0..3]);
    // Past the end: put back, and the buffer's flag set.
    var again = Writer.begin(&bits);
    again.put(32, 0x12345678);
    try testing.expectEqual(vp.VPERR_OVERFLOW, again.finish());
    try testing.expectEqual(@as(u32, 18), bits.bit_pos);
    try testing.expect(bits.overflow);
    try testing.expectEqual(@as(u8, 0b0100_0000), buffer[2]);
    // A value wider than its field.
    var wide = Writer.begin(&bits);
    wide.put(3, 8);
    try testing.expectEqual(vp.VPERR_CORRUPT, wide.finish());
    try testing.expectEqual(@as(u32, 18), bits.bit_pos);
}

test "Exp-Golomb codes at their ends, read back" {
    const Bits = @import("h264sets").bits.Bits;
    var buffer: [64]u8 = undefined;
    var bits: vp.VideoBits = .{ .buffer = &buffer, .size = buffer.len };
    var w = Writer.begin(&bits);
    // The longest code first: the reader takes 64 bits from the byte the
    // code starts in.
    const unsigned = [_]u32{ 0xFFFF_FFFE, 0, 1, 2, 254, 255, 65535, 0x0FFF_FFFF };
    const signed = [_]i32{ 0, 1, -1, 127, -128, 0x07FF_FFFF, -0x07FF_FFFF };
    for (unsigned) |value| w.ue(value);
    for (signed) |value| w.se(value);
    w.trailing();
    try testing.expectEqual(vp.VPERR_OK, w.finish());
    var b = Bits.init(buffer[0 .. bits.bit_pos / 8]);
    for (unsigned) |value| try testing.expectEqual(value, try b.ue());
    for (signed) |value| try testing.expectEqual(value, try b.se());
    try testing.expect(!b.moreRbspData());
}
