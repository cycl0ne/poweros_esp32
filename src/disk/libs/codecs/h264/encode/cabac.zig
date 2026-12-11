// SPDX-License-Identifier: MIT
//! CABAC's arithmetic coding engine, the encoder's side (9.3.4): bins in,
//! bytes out - and what a bin costs in bits, from the state of its
//! context, for the encoder's choices.
//!
//! **The engine** keeps codILow and codIRange as 9.3.4.2 does, but writes
//! whole bytes rather than bits: the bits a renormalisation shifts out of
//! the ten bits of `low` stay above them until eight have gathered, which
//! then go out as a byte. Where the standard keeps bitsOutstanding - bits
//! whose value a later carry may still change - a carry out of `low` here
//! is added to the bytes already written, through any 0xFF bytes before
//! it: they are in memory still. The first bit the engine gives is not
//! written (9.3.4.1's firstBitFlag), and the code's value never leaves
//! the first interval, so no carry reaches past the engine's first byte.
//!
//! The end (`finish`, and `flush` for I_PCM): the flush of 9.3.4.5, whose
//! last bit is the stop bit, then zero bits to the byte. An I_PCM
//! macroblock's samples follow on the byte, and the engine starts again
//! after them (`restart`).
//!
//! A decision takes the interval of its bin without a branch on which
//! one it is - a significance map's bins go either way too often for a
//! branch to be foretold -, the context's next byte from one table
//! (`transitions`), and renormalises by the range's leading zeros below
//! nine bits. It runs without a safe build's checks (common.checked):
//! its tables are indexed by a context's byte, below 128 as every byte
//! the contexts are made and moved to is, and the range's top bits; the
//! contexts by the standard's ctxIdx, below 1024.
//!
//! **The costs** are videoencode.library's (CabacBinCosts, by
//! `VECABAC_RANGE`): a bin's bits are -log2 of its symbol's probability,
//! the probability of the least probable symbol of a state taken as the
//! mean of codIRangeLPS over the four quarters of the range, each against
//! the range's middle. In 1/256 of a bit, by the context's byte with the
//! bin's value folded into its low bit: `costs[ctx ^ bin]`. `Estimate`
//! adds a macroblock's bins up so, with the contexts held still, and
//! `Coder` codes them, the contexts moving on.

const tables = @import("../tables.zig");
const decoding = @import("../cabac.zig");
const common = @import("../common.zig");

const checked = common.checked;

/// The contexts initialised for a slice (9.3.1.1): the decoder's own.
pub const initContexts = decoding.initContexts;

/// A bit in the units of the costs.
pub const unit = 256;

/// A context's next byte (pStateIdx and valMPS, 9.3.4.2's state
/// transition) by its byte and the bin coded with it: after the more
/// probable symbol the next state, up to 62; after the less probable
/// transIdxLPS's, valMPS turned over at state 0.
const transitions: [128][2]u8 = blk: {
    var table: [128][2]u8 = undefined;
    for (0..128) |byte| {
        const state: usize = byte >> 1;
        const most: usize = byte & 1;
        for (0..2) |bin| {
            if (bin == most) {
                table[byte][bin] = @intCast((@as(usize, @min(state + 1, 62)) << 1) | most);
            } else {
                const next_most: usize = if (state == 0) 1 - most else most;
                table[byte][bin] = @intCast((@as(usize, tables.trans_lps[state]) << 1) | next_most);
            }
        }
    }
    break :blk table;
};

pub const Engine = struct {
    out: []u8,
    /// The engine's first byte, and the next byte to write.
    start: usize,
    at: usize,
    low: u32 = 0,
    range: u32 = 510,
    /// The bits shifted out of `low`'s ten and not yet written, less
    /// eight: a byte is there to write at 0 or more. It starts one lower,
    /// for the first bit, which is not written.
    queue: i32 = -9,
    /// A byte did not fit.
    overflow: bool = false,
    /// The bins coded: the bound 7.4.2.10 sets on a slice's bins.
    bins: u64 = 0,

    /// An engine writing into `out` from its byte `at` (9.3.4.1).
    pub fn init(out: []u8, at: usize) Engine {
        return .{ .out = out, .start = at, .at = at };
    }

    /// The engine started again at byte `at`, after an I_PCM
    /// macroblock's samples (9.3.1.2's initialisation after pcm_sample).
    pub fn restart(engine: *Engine, at: usize) void {
        engine.at = at;
        engine.low = 0;
        engine.range = 510;
        engine.queue = -9;
    }

    /// The top byte of the bits gathered written, with the carry above
    /// it added to the bytes before.
    fn putByte(engine: *Engine) void {
        const shift: u5 = @intCast(10 + engine.queue);
        const value = engine.low >> shift;
        engine.low &= (@as(u32, 1) << shift) - 1;
        engine.queue -= 8;
        engine.emit(value);
    }

    /// A byte written, `value`'s bit 8 a carry into the bytes before it.
    fn emit(engine: *Engine, value: u32) void {
        if (value & 0x100 != 0) {
            var back = engine.at;
            while (back > engine.start) {
                back -= 1;
                engine.out[back] +%= 1;
                if (engine.out[back] != 0) break;
            }
        }
        if (engine.at >= engine.out.len) {
            engine.overflow = true;
            return;
        }
        engine.out[engine.at] = @truncate(value);
        engine.at += 1;
    }

    /// EncodeDecision (9.3.4.2) with the context `ctx`. After the more
    /// probable symbol the range is 128 or more, so one place at most.
    pub inline fn decision(engine: *Engine, ctx: *u8, bin: u1) void {
        @setRuntimeSafety(checked);
        engine.bins += 1;
        const byte = ctx.*;
        const lps: u32 = tables.range_lps[byte >> 1][(engine.range >> 6) & 3];
        const rest = engine.range - lps;
        const least = bin != @as(u1, @truncate(byte));
        engine.low += if (least) rest else 0;
        const range = if (least) lps else rest;
        ctx.* = transitions[byte][bin];
        const shift: u5 = @intCast(@clz(range) - 23);
        engine.range = range << shift;
        engine.low <<= shift;
        engine.queue += shift;
        if (engine.queue >= 0) engine.putByte();
    }

    /// EncodeBypass (9.3.4.4).
    pub inline fn bypass(engine: *Engine, bin: u1) void {
        engine.bins += 1;
        engine.low <<= 1;
        if (bin != 0) engine.low += engine.range;
        engine.queue += 1;
        if (engine.queue >= 0) engine.putByte();
    }

    /// EncodeTerminate (9.3.4.5): a 1 ends the arithmetic code (`flush`).
    pub fn terminate(engine: *Engine, bin: u1) void {
        engine.bins += 1;
        engine.range -= 2;
        if (bin != 0) {
            engine.low += engine.range;
            engine.flush();
            return;
        }
        if (engine.range >= 256) return;
        engine.range <<= 1;
        engine.low <<= 1;
        engine.queue += 1;
        if (engine.queue >= 0) engine.putByte();
    }

    /// EncodeFlush (9.3.4.5): the code ended at a value inside the last
    /// interval, its last bit a 1 - the stop bit at a slice's end - and
    /// zero bits to the byte: the alignment before I_PCM's samples, or
    /// the RBSP's.
    fn flush(engine: *Engine) void {
        engine.range = 2;
        engine.low <<= 7;
        engine.queue += 7;
        while (engine.queue >= 0) engine.putByte();
        // The ten bits' top two go out as they are, the third as the 1;
        // what is below is dropped.
        engine.low = (engine.low >> 7) | 1;
        var bits: u5 = @intCast(engine.queue + 11);
        while (bits >= 8) {
            const shift: u5 = bits - 8;
            const value = engine.low >> shift;
            engine.low &= (@as(u32, 1) << shift) - 1;
            bits -= 8;
            engine.emit(value);
        }
        if (bits > 0) engine.emit(engine.low << (8 - bits));
        engine.low = 0;
        engine.queue = -9;
    }

    /// The bits written so far and those that will follow them for what
    /// was coded: about where the code stands.
    pub fn position(engine: *const Engine) usize {
        return engine.at * 8 + @as(usize, @intCast(@max(0, engine.queue + 8))) + 9;
    }
};

/// A slice's arithmetic coder: the engine and the contexts.
pub const Coder = struct {
    engine: Engine,
    ctx: [1024]u8 = undefined,

    pub inline fn decision(coder: *Coder, index: usize, bin: u1) void {
        @setRuntimeSafety(checked);
        coder.engine.decision(&coder.ctx[index], bin);
    }
    pub inline fn bypass(coder: *Coder, bin: u1) void {
        coder.engine.bypass(bin);
    }
    pub inline fn terminate(coder: *Coder, bin: u1) void {
        coder.engine.terminate(bin);
    }
};

/// The bits bins would take with contexts held still, in 1/256 of a bit.
pub const Estimate = struct {
    ctx: *const [1024]u8,
    /// A bin's bits by `context ^ bin`: an even index for the most
    /// probable symbol, an odd one for the least.
    costs: *const [128]u32,
    bits: u32 = 0,

    pub inline fn decision(estimate: *Estimate, index: usize, bin: u1) void {
        estimate.bits += estimate.costs[estimate.ctx[index] ^ bin];
    }
    pub inline fn bypass(estimate: *Estimate, _: u1) void {
        estimate.bits += unit;
    }
    /// The terminating bin: nothing for a 0, which is all but certain;
    /// the flush's bits for a 1.
    pub inline fn terminate(estimate: *Estimate, bin: u1) void {
        if (bin != 0) estimate.bits += 9 * unit;
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const videoencode = @import("videoencode");

test "random bins of random contexts, bypass bins and I_PCM's restarts read back by the decoder's engine" {
    var prng = std.Random.DefaultPrng.init(0x4341_4241);
    const random = prng.random();
    var out: [64 * 1024]u8 = undefined;
    for (0..12) |round| {
        const qp: i32 = @intCast(round * 4 + 3);
        const intra = round & 1 == 0;
        const idc: u8 = @intCast(round % 3);
        var coder: Coder = .{ .engine = Engine.init(&out, 3) };
        initContexts(&coder.ctx, intra, idc, qp);
        // What was coded, to compare: kind (0 decision, 1 bypass, 2
        // terminate 0, 3 I_PCM: terminate 1 and four bytes), context and
        // bin.
        var kinds: [4000]u8 = undefined;
        var indices: [4000]u16 = undefined;
        var values: [4000]u1 = undefined;
        const count = 1000 + random.uintLessThan(usize, 3000);
        // Contexts used most: a few, so that their states move far.
        for (0..count) |at| {
            const roll = random.uintLessThan(u32, 100);
            kinds[at] = if (roll < 70) 0 else if (roll < 90) 1 else if (roll < 99) 2 else 3;
            indices[at] = if (random.boolean()) random.uintLessThan(u16, 8) else random.uintLessThan(u16, 1024);
            // Most bins their context's likelier value.
            const likely: u1 = @intCast(coder.ctx[indices[at]] & 1);
            values[at] = if (random.uintLessThan(u32, 10) < 8) likely else random.int(u1);
            switch (kinds[at]) {
                0 => coder.decision(indices[at], values[at]),
                1 => coder.bypass(values[at]),
                2 => coder.terminate(0),
                else => {
                    coder.terminate(1);
                    const at_byte = coder.engine.at;
                    @memcpy(out[at_byte..][0..4], &[4]u8{ 0xDE, 0xAD, 0xBE, @intCast(at & 0xFF) });
                    coder.engine.restart(at_byte + 4);
                },
            }
        }
        coder.terminate(1);
        try testing.expect(!coder.engine.overflow);
        const end = coder.engine.at;

        var ctx: [1024]u8 = undefined;
        initContexts(&ctx, intra, idc, qp);
        var engine: decoding.Engine = undefined;
        try testing.expect(engine.init(out[0..end], 3));
        for (0..count) |at| {
            switch (kinds[at]) {
                0 => try testing.expectEqual(values[at], engine.decision(&ctx[indices[at]])),
                1 => try testing.expectEqual(values[at], engine.bypass()),
                2 => try testing.expectEqual(@as(u1, 0), engine.terminate()),
                else => {
                    try testing.expectEqual(@as(u1, 1), engine.terminate());
                    const at_byte = engine.bytePosition();
                    try testing.expectEqualSlices(u8, &[4]u8{ 0xDE, 0xAD, 0xBE, @intCast(at & 0xFF) }, out[at_byte..][0..4]);
                    try testing.expect(engine.init(out[0..end], at_byte + 4));
                },
            }
        }
        try testing.expectEqual(@as(u1, 1), engine.terminate());
        // The last bit written is the stop bit: the last byte is not 0,
        // and the decoder stopped on it.
        try testing.expect(out[end - 1] != 0);
        try testing.expectEqual(end, engine.bytePosition());
    }
}

test "an estimate adds up its bins' costs by the context's byte with the bin folded in, the contexts held still" {
    var library: [videoencode.host_size]u8 align(8) = undefined;
    var costs: [128]u32 = undefined;
    videoencode.makeOnHost(&library).CabacBinCosts(sdk.videoencode.VECABAC_RANGE, unit, &costs);
    // State 0 is a probability of a half; at state 62 the likelier value
    // is near certain.
    try testing.expect(costs[0] > 200 and costs[0] < 300);
    try testing.expect(costs[62 << 1] < 10);
    try testing.expect(costs[(62 << 1) | 1] > 5 * unit);
    // MPS 1: a bin of 1 is the even index.
    var ctx: [1024]u8 = @splat((40 << 1) | 1);
    var estimate: Estimate = .{ .ctx = &ctx, .costs = &costs };
    estimate.decision(7, 1);
    estimate.decision(7, 1);
    estimate.decision(7, 0);
    estimate.bypass(1);
    estimate.terminate(0);
    try testing.expectEqual(2 * costs[40 << 1] + costs[(40 << 1) | 1] + unit, estimate.bits);
    try testing.expectEqual(@as(u8, (40 << 1) | 1), ctx[7]);
}
