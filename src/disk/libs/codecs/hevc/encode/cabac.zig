// SPDX-License-Identifier: MIT
//! CABAC written (9.3.4.3 run the other way, the informative encoder of
//! 9.3.5): the arithmetic coder that turns the bins of a slice segment's
//! data into its bits, and the estimate of what bins cost, which the
//! encoder's decisions weigh.
//!
//! **The coder** keeps ivlLow (ten bits) and ivlCurrRange as the
//! standard's encoder does, and the bits it cannot settle yet - a run of
//! bits that a carry may still turn - as a count (`outstanding`). Each
//! settled bit goes into the caller's buffer, the highest of a byte
//! first, behind the slice segment header's bits; the first bit the
//! process makes is not written, as 9.3.5.4 says. A context is the
//! decoder's byte - its probability state times two, plus its most
//! probable symbol - moved by the decoder's own tables (../cabac.zig),
//! so that the two can only agree.
//!
//! **The estimate** (`Estimate`) counts the bits a bin would take in
//! 2^-15 of a bit: -log2 of the probability its context's state gives it,
//! one bit for a bypass bin, and the context moved as the coder would
//! move it. Its states' probabilities are those the standard's state
//! machine was made from (9.3.4.3.2's design: p = 0.5 * a^state with a =
//! (0.01875 / 0.5)^(1/63)).
//!
//! The syntax writer (syntax.zig) takes either as its `sink`: the
//! decisions run the same code with the estimate that the slice's data
//! is written with.

const cabac = @import("../cabac.zig");

/// One bit in the estimate's units.
pub const one_bit: u32 = 1 << 15;

/// What a bin costs by the context byte it is coded with and its value:
/// [byte][bin], in 2^-15 of a bit.
const bin_cost: [128][2]u32 = blk: {
    @setEvalBranchQuota(100_000);
    var table: [128][2]u32 = undefined;
    const alpha: f64 = @exp2(@log2(0.01875 / 0.5) / 63.0);
    for (0..128) |byte| {
        const state = byte >> 1;
        const mps = byte & 1;
        var p_lps: f64 = 0.5;
        for (0..state) |_| p_lps *= alpha;
        const lps_bits = -@log2(p_lps);
        const mps_bits = -@log2(1.0 - p_lps);
        table[byte][mps] = @intFromFloat(@round(mps_bits * @as(f64, one_bit)));
        table[byte][mps ^ 1] = @intFromFloat(@round(lps_bits * @as(f64, one_bit)));
    }
    break :blk table;
};

/// The cost of a bin `bin` coded with the context byte `context`, without
/// moving it.
pub inline fn cost(context: u8, bin: u1) u32 {
    return bin_cost[context][bin];
}

/// The context byte after a bin `bin`.
pub inline fn next(context: u8, bin: u1) u8 {
    return if (bin == context & 1) cabac.after_mps[context] else cabac.after_lps[context];
}

/// The arithmetic coder, writing into a buffer.
pub const Coder = struct {
    out: []u8,
    /// The next bit's place in `out`.
    bit_pos: usize,
    /// The bits not yet in `out`, the highest first, and how many.
    pending: u64 = 0,
    pending_bits: u6 = 0,
    low: u32 = 0,
    range: u32 = 510,
    outstanding: u32 = 0,
    first: bool = true,
    /// A bit did not fit in `out`.
    overflow: bool = false,
    /// The bins coded: what cabac_zero_words are counted against.
    bins: u64 = 0,

    /// A coder that writes into `out` from its bit `bit_pos` on; the bits
    /// before it in that byte are kept.
    pub fn init(out: []u8, bit_pos: usize) Coder {
        return .{ .out = out, .bit_pos = bit_pos };
    }

    inline fn emit(coder: *Coder, bit: u1) void {
        coder.pending = (coder.pending << 1) | bit;
        coder.pending_bits += 1;
        if (coder.pending_bits == 56) coder.drain();
    }

    /// The pending bits into `out`.
    fn drain(coder: *Coder) void {
        while (coder.pending_bits > 0) {
            const at = coder.bit_pos >> 3;
            const used: u6 = @intCast(coder.bit_pos & 7);
            const room: u6 = 8 - used;
            const take: u6 = @min(room, coder.pending_bits);
            const shift: u6 = coder.pending_bits - take;
            const chunk: u8 = @intCast((coder.pending >> shift) & ((@as(u64, 1) << take) - 1));
            if (at >= coder.out.len) {
                coder.overflow = true;
            } else {
                const byte: u8 = if (used == 0) 0 else coder.out[at] & ~(@as(u8, 0xFF) >> @intCast(used));
                coder.out[at] = byte | (chunk << @intCast(room - take));
            }
            coder.bit_pos += take;
            coder.pending_bits = shift;
            coder.pending &= (@as(u64, 1) << shift) - 1;
        }
    }

    /// PutBit (9.3.5.5).
    inline fn put(coder: *Coder, bit: u1) void {
        if (coder.first) {
            coder.first = false;
        } else coder.emit(bit);
        while (coder.outstanding > 0) : (coder.outstanding -= 1) coder.emit(bit ^ 1);
    }

    /// RenormE (9.3.5.3).
    inline fn renormalise(coder: *Coder) void {
        while (coder.range < 256) {
            if (coder.low < 256) {
                coder.put(0);
            } else if (coder.low >= 512) {
                coder.low -= 512;
                coder.put(1);
            } else {
                coder.low -= 256;
                coder.outstanding += 1;
            }
            coder.range <<= 1;
            coder.low <<= 1;
        }
    }

    /// EncodeDecision (9.3.5.2) with the context `context`.
    pub fn decision(coder: *Coder, context: *u8, bin: u1) void {
        coder.bins += 1;
        const byte = context.*;
        const lps: u32 = cabac.range_lps[byte >> 1][(coder.range >> 6) & 3];
        coder.range -= lps;
        if (bin != byte & 1) {
            coder.low += coder.range;
            coder.range = lps;
            context.* = cabac.after_lps[byte];
        } else context.* = cabac.after_mps[byte];
        coder.renormalise();
    }

    /// EncodeBypass (9.3.5.4).
    pub fn bypass(coder: *Coder, bin: u1) void {
        coder.bins += 1;
        coder.low <<= 1;
        if (bin != 0) coder.low += coder.range;
        if (coder.low >= 1024) {
            coder.put(1);
            coder.low -= 1024;
        } else if (coder.low < 512) {
            coder.put(0);
        } else {
            coder.low -= 512;
            coder.outstanding += 1;
        }
    }

    /// `count` bypass bins of `value`, its highest first.
    pub fn bypassBits(coder: *Coder, value: u32, count: u5) void {
        var left = count;
        while (left > 0) {
            left -= 1;
            coder.bypass(@intCast((value >> left) & 1));
        }
    }

    /// EncodeTerminate (9.3.5.5): a bin of 1 ends the arithmetic code
    /// (EncodeFlush), its last bit the RBSP's stop bit.
    pub fn terminate(coder: *Coder, bin: u1) void {
        coder.bins += 1;
        coder.range -= 2;
        if (bin == 0) {
            coder.renormalise();
            return;
        }
        coder.low += coder.range;
        coder.range = 2;
        coder.renormalise();
        coder.put(@intCast((coder.low >> 9) & 1));
        coder.emit(@intCast((coder.low >> 8) & 1));
        coder.emit(1);
    }

    /// After a terminating bin of 1: the bits up to the next byte written
    /// as zeros (rbsp_alignment_zero_bits); the bytes written, from the
    /// buffer's start.
    pub fn finish(coder: *Coder) usize {
        coder.drain();
        while (coder.bit_pos & 7 != 0) {
            coder.emit(0);
            coder.drain();
        }
        return coder.bit_pos >> 3;
    }
};

/// The bits bins would take, in 2^-15 of a bit, their contexts moved as
/// the coder moves them.
pub const Estimate = struct {
    bits: u64 = 0,

    pub inline fn decision(estimate: *Estimate, context: *u8, bin: u1) void {
        const byte = context.*;
        estimate.bits += bin_cost[byte][bin];
        context.* = if (bin == byte & 1) cabac.after_mps[byte] else cabac.after_lps[byte];
    }

    pub inline fn bypass(estimate: *Estimate, bin: u1) void {
        _ = bin;
        estimate.bits += one_bit;
    }

    pub inline fn bypassBits(estimate: *Estimate, value: u32, count: u5) void {
        _ = value;
        estimate.bits += @as(u64, count) * one_bit;
    }

    /// A terminating bin of 0 costs next to nothing: its range shrinks by
    /// 2 of some 400.
    pub inline fn terminate(estimate: *Estimate, bin: u1) void {
        if (bin == 1) estimate.bits += 7 * one_bit;
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;

test "bins written by the coder are read back by the decoder's engine: decisions, bypass bins, a terminate of 0 and the last of 1" {
    var prng = std.Random.DefaultPrng.init(0x4845_5643);
    const random = prng.random();
    var out: [40_000]u8 = undefined;
    for (0..20) |round| {
        const count = 1 + random.uintLessThan(usize, 4000);
        const skew = random.uintLessThan(u32, 8);
        var written: cabac.Contexts = undefined;
        cabac.initContexts(&written, @intCast(round % 3), @intCast(random.uintLessThan(u32, 52)));
        var read = written;
        // Behind a header of a few bytes, as a slice's data is.
        const header_bytes = round % 5;
        @memset(out[0..header_bytes], 0xA5);
        var coder = Coder.init(&out, header_bytes * 8);
        var kinds: [4000]u8 = undefined;
        var bins: [4000]u1 = undefined;
        var places: [4000]u8 = undefined;
        for (0..count) |index| {
            kinds[index] = @intCast(random.uintLessThan(u32, 8));
            bins[index] = @intFromBool(random.uintLessThan(u32, 8) < 1 + skew / 2);
            places[index] = @intCast(random.uintLessThan(u32, 12));
            switch (kinds[index]) {
                0...4 => coder.decision(&written[places[index]], bins[index]),
                5, 6 => coder.bypass(bins[index]),
                else => coder.terminate(0),
            }
        }
        coder.terminate(1);
        const bytes = coder.finish();
        try testing.expect(!coder.overflow);
        for (out[0..header_bytes]) |byte| try testing.expectEqual(@as(u8, 0xA5), byte);
        var engine: cabac.Engine = undefined;
        try testing.expect(engine.init(out[0..bytes], header_bytes));
        for (0..count) |index| {
            switch (kinds[index]) {
                0...4 => try testing.expectEqual(bins[index], engine.decision(&read[places[index]])),
                5, 6 => try testing.expectEqual(bins[index], engine.bypass()),
                else => try testing.expectEqual(@as(u1, 0), engine.terminate()),
            }
        }
        try testing.expectEqual(@as(u1, 1), engine.terminate());
        try testing.expectEqual(bytes, engine.bytePosition());
        try testing.expectEqualSlices(u8, &written, &read);
        // The last byte holds the stop bit, the bits after it zero.
        try testing.expect(out[bytes - 1] != 0);
    }
}

test "the estimate: a bin as likely as not is a bit; the most probable symbol of a sure context nearly nothing" {
    // State 0: p = 0.5 either way.
    try testing.expectEqual(one_bit, cost(0, 0));
    try testing.expectEqual(one_bit, cost(0, 1));
    // State 62, most probable symbol 1.
    const sure: u8 = 62 << 1 | 1;
    try testing.expect(cost(sure, 1) < one_bit / 30);
    try testing.expect(cost(sure, 0) > 5 * one_bit);
    var estimate: Estimate = .{};
    var context: u8 = 0;
    estimate.decision(&context, 1);
    try testing.expectEqual(@as(u64, one_bit), estimate.bits);
    try testing.expectEqual(next(0, 1), context);
}
