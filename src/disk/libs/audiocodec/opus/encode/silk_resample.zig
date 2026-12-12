// SPDX-License-Identifier: MIT
//! The sound taken down to SILK's rates: 48 kHz to 8, 12 or 16 kHz for
//! the encoder, by 6, 4 or 3 - a second-order AR filter, then a
//! symmetric FIR of 36 taps at each output sample; and the pitch
//! search's own, by 2 (two all-pass sections) and by 3/2 (an AR filter
//! and two phases of a FIR of 4 taps).
//!
//! The encoder's resampler holds back the first samples of each call for
//! the next (the delay that lines its output up with the decoder's
//! resampler), and filters in batches of 10 ms.

const fix = @import("../silk_fix.zig");
const tables = @import("../silk_tables.zig");

const fir_order = 36;
const batch = 480;
const down2_3_order = 4;

/// 48 kHz to an internal rate.
pub const DownResampler = struct {
    iir: [2]i32 = @splat(0),
    fir: [fir_order]i32 = @splat(0),
    delay_buf: [48]i16 = @splat(0),
    coefs: *const [20]i16 = &tables.resampler_1_3_coefs,
    input_delay: u32 = 0,
    fs_out_khz: u32 = 16,
    inv_ratio_q16: i32 = 0,
    buf: [batch + fir_order]i32 = undefined,

    /// Cleared, for 48 kHz in and `fs_out_khz` out.
    pub fn init(r: *DownResampler, fs_out_khz: u32) void {
        r.* = .{};
        r.fs_out_khz = fs_out_khz;
        const fs_out: i32 = @intCast(fs_out_khz * 1000);
        switch (fs_out_khz) {
            8 => {
                r.coefs = &tables.resampler_1_6_coefs;
                r.input_delay = 18;
            },
            12 => {
                r.coefs = &tables.resampler_1_4_coefs;
                r.input_delay = 10;
            },
            else => {
                r.coefs = &tables.resampler_1_3_coefs;
                r.input_delay = 12;
            },
        }
        r.inv_ratio_q16 = fix.lshift(@divTrunc(@as(i32, 48000) << 14, fs_out), 2);
        while (fix.smulww(r.inv_ratio_q16, fs_out) < 48000) r.inv_ratio_q16 += 1;
    }

    /// `in` (a whole number of milliseconds) at the internal rate into
    /// `out`.
    pub fn process(r: *DownResampler, out: []i16, in: []const i16) void {
        const n = 48 - r.input_delay;
        @memcpy(r.delay_buf[r.input_delay..48], in[0..n]);
        r.downFir(out[0..r.fs_out_khz], &r.delay_buf);
        r.downFir(out[r.fs_out_khz..], in[n .. in.len - r.input_delay]);
        @memcpy(r.delay_buf[0..r.input_delay], in[in.len - r.input_delay ..]);
    }

    fn downFir(r: *DownResampler, out_all: []i16, in_all: []const i16) void {
        var buf = &r.buf;
        @memcpy(buf[0..fir_order], &r.fir);
        const taps = r.coefs[2..20];
        var in = in_all;
        var out = out_all;
        var n: usize = 0;
        while (true) {
            n = @min(in.len, batch);
            ar2(&r.iir, buf[fir_order..][0..n], in[0..n], r.coefs[0..2]);
            const max_index: i32 = @intCast(n << 16);
            var index: i32 = 0;
            var at: usize = 0;
            while (index < max_index) : (index += r.inv_ratio_q16) {
                const p = buf[@intCast(index >> 16)..][0..fir_order];
                var res_q6: i32 = fix.smulwb(p[0] +% p[35], taps[0]);
                inline for (1..18) |j| res_q6 = fix.smlawb(res_q6, p[j] +% p[35 - j], taps[j]);
                out[at] = fix.sat16(fix.rshiftRound(res_q6, 6));
                at += 1;
            }
            out = out[at..];
            in = in[n..];
            if (in.len > 1) {
                @memcpy(buf[0..fir_order], buf[n..][0..fir_order]);
            } else break;
        }
        @memcpy(&r.fir, buf[n..][0..fir_order]);
    }
};

/// A second-order AR filter, its output in Q8.
fn ar2(state: *[2]i32, out_q8: []i32, in: []const i16, a_q14: *const [2]i16) void {
    for (in, out_q8) |x, *o| {
        var out32 = state[0] +% (@as(i32, x) << 8);
        o.* = out32;
        out32 = fix.lshift(out32, 2);
        state[0] = fix.smlawb(state[1], out32, a_q14[0]);
        state[1] = fix.smulwb(out32, a_q14[1]);
    }
}

/// Half the rate: `out` gets in.len / 2 samples.
pub fn down2(state: *[2]i32, out: []i16, in: []const i16) void {
    for (out[0 .. in.len / 2], 0..) |*o, k| {
        var in32 = @as(i32, in[2 * k]) << 10;
        var y = in32 -% state[0];
        var x = fix.smlawb(y, y, tables.resampler_down2_1);
        var out32 = state[0] +% x;
        state[0] = in32 +% x;
        in32 = @as(i32, in[2 * k + 1]) << 10;
        y = in32 -% state[1];
        x = fix.smulwb(y, tables.resampler_down2_0);
        out32 = out32 +% state[1];
        out32 = out32 +% x;
        state[1] = in32 +% x;
        o.* = fix.sat16(fix.rshiftRound(out32, 11));
    }
}

/// Two thirds of the rate: `out` gets 2 * in.len / 3 samples; `buf` is
/// room for a batch.
pub fn down2_3(state: *[6]i32, out_all: []i16, in_all: []const i16, buf: *[batch + down2_3_order]i32) void {
    const c = &tables.resampler_2_3_coefs_lq;
    @memcpy(buf[0..down2_3_order], state[0..down2_3_order]);
    var in = in_all;
    var out = out_all;
    var n: usize = 0;
    while (true) {
        n = @min(in.len, batch);
        ar2(state[down2_3_order..][0..2], buf[down2_3_order..][0..n], in[0..n], c[0..2]);
        var at: usize = 0;
        var counter: isize = @intCast(n);
        var o: usize = 0;
        while (counter > 2) : ({
            at += 3;
            counter -= 3;
        }) {
            const p = buf[at..][0..5];
            var res_q6 = fix.smulwb(p[0], c[2]);
            res_q6 = fix.smlawb(res_q6, p[1], c[3]);
            res_q6 = fix.smlawb(res_q6, p[2], c[5]);
            res_q6 = fix.smlawb(res_q6, p[3], c[4]);
            out[o] = fix.sat16(fix.rshiftRound(res_q6, 6));
            res_q6 = fix.smulwb(p[1], c[4]);
            res_q6 = fix.smlawb(res_q6, p[2], c[5]);
            res_q6 = fix.smlawb(res_q6, p[3], c[3]);
            res_q6 = fix.smlawb(res_q6, p[4], c[2]);
            out[o + 1] = fix.sat16(fix.rshiftRound(res_q6, 6));
            o += 2;
        }
        out = out[o..];
        in = in[n..];
        if (in.len > 0) {
            @memcpy(buf[0..down2_3_order], buf[n..][0..down2_3_order]);
        } else break;
    }
    @memcpy(state[0..down2_3_order], buf[n..][0..down2_3_order]);
}

pub const down2_3_buf_len = batch + down2_3_order;
