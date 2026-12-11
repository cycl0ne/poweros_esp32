// SPDX-License-Identifier: MIT
//! The symbol encoder: the range coder whose output the symbol decoder
//! (../symbol.zig, 8.2) reads back - symbols by their CDFs, each CDF
//! adapted after it as the decoder adapts it, and bits at even odds.
//!
//! The decoder holds its window of the data inverted and takes symbol s
//! where the window lies from cur[s] up to cur[s - 1] - cur[-1] the
//! range, cur[N - 1] 0. In the data's own values that is the stretch
//! from `rng - cur[s - 1]` to `rng - cur[s]` of the range: the encoder
//! keeps the start of the stretch coded so far (`low`) and its size
//! (`rng`), and doubles both until the size is 2^15 or more, as the
//! decoder renormalises. The bits of `low` above the range's top are the
//! data's, written a byte at a time; a carry out of `low` is added into
//! the bytes already written.
//!
//! `finish` ends the data as exit_symbol (8.2.4) wants it: the value
//! moved up within the range to the first one whose bits after those
//! coded so far are a one and zeros - the one where the decoder's
//! fifteenth bit of padding falls - and written up to that one.

const decoder_symbol = @import("../symbol.zig");

pub const Writer = struct {
    out: []u8,
    pos: usize = 0,
    /// The start of the interval: its bits below 2^(15 + pending) are not
    /// written yet, those above are in `out`.
    low: u64 = 0,
    rng: u32 = 0x8000,
    /// Bits shifted out of the range not written yet, 0 to 7 between
    /// symbols.
    pending: u6 = 0,
    /// Whether CDFs adapt (disable_cdf_update clear).
    update: bool = true,
    /// More bytes than `out` holds: what it holds is not the tile.
    overflow: bool = false,

    pub fn init(out: []u8, update: bool) Writer {
        return .{ .out = out, .update = update };
    }

    /// Symbol `s` by `cdf`, a pointer to an array of the cumulative
    /// probabilities and the counter, which adapts to it.
    pub inline fn symbol(w: *Writer, cdf: anytype, s: u32) void {
        const N = @typeInfo(@TypeOf(cdf.*)).array.len - 1;
        const rr = w.rng >> 8;
        const upper: u32 = if (s == 0) w.rng else ((rr * ((32768 - @as(u32, cdf[s - 1])) >> 6)) >> 1) + 4 * (N - s);
        const lower: u32 = if (s == N - 1) 0 else ((rr * ((32768 - @as(u32, cdf[s])) >> 6)) >> 1) + 4 * (N - 1 - s);
        w.code(upper, lower);
        if (w.update) decoder_symbol.adapt(cdf, s);
    }

    /// A bit at even odds, as read_bool reads it.
    pub fn boolean(w: *Writer, bit: u32) void {
        const cur = ((w.rng >> 8) << 7) + 4;
        if (bit == 0) w.code(w.rng, cur) else w.code(cur, 0);
    }

    /// L(n): the `n` low bits of `value` at even odds, the most
    /// significant first.
    pub fn literal(w: *Writer, n: u32, value: u32) void {
        var i = n;
        while (i > 0) {
            i -= 1;
            w.boolean((value >> @intCast(i)) & 1);
        }
    }

    /// The interval narrowed to the stretch from `rng - upper` to
    /// `rng - lower`, and renormalised.
    inline fn code(w: *Writer, upper: u32, lower: u32) void {
        w.low += w.rng - upper;
        w.rng = upper - lower;
        w.carry();
        const d: u5 = @intCast(@clz(w.rng) - 16);
        w.low <<= d;
        w.rng <<= d;
        w.pending += d;
        while (w.pending >= 8) {
            const shift: u6 = 15 + w.pending - 8;
            w.put(@truncate(w.low >> shift));
            w.pending -= 8;
            w.low &= (@as(u64, 1) << (15 + w.pending)) - 1;
        }
    }

    /// What `low` carried past the bits not written yet, added into the
    /// bytes written.
    fn carry(w: *Writer) void {
        const top: u6 = 15 + w.pending;
        var c = w.low >> top;
        if (c == 0) return;
        w.low &= (@as(u64, 1) << top) - 1;
        var at = @min(w.pos, w.out.len);
        while (c != 0 and at > 0) {
            at -= 1;
            const sum = @as(u64, w.out[at]) + c;
            w.out[at] = @truncate(sum);
            c = sum >> 8;
        }
    }

    fn put(w: *Writer, byte: u8) void {
        if (w.pos < w.out.len) w.out[w.pos] = byte else w.overflow = true;
        w.pos += 1;
    }

    /// The data ended (exit_symbol's padding); its length in bytes.
    pub fn finish(w: *Writer) usize {
        // The least value in the range whose bits from the coded ones on
        // are a one and zeros.
        w.low = ((w.low + 0x3FFF) & ~@as(u64, 0x3FFF)) | 0x4000;
        w.carry();
        // The bits down to the one, padded with zeros to a byte.
        const bits: u32 = @as(u32, w.pending) + 1;
        const bytes = (bits + 7) / 8;
        const value: u64 = (w.low >> 14) << @intCast(8 * bytes - bits);
        var i = bytes;
        while (i > 0) {
            i -= 1;
            w.put(@truncate(value >> @intCast(8 * i)));
        }
        return w.pos;
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;
const sdk_cdfs = @import("sdk").videoparse.av1.cdfs;

/// A generator of numbers the test can repeat.
const Random = struct {
    state: u64,
    fn next(r: *Random) u32 {
        r.state = r.state *% 6364136223846793005 +% 1442695040888963407;
        return @truncate(r.state >> 33);
    }
    fn below(r: *Random, n: u32) u32 {
        return r.next() % n;
    }
};

/// Symbols of several CDFs - two symbols to sixteen, skewed and even -
/// bits and literals in a random order, written and read back, the CDFs
/// adapting on both sides; the data ends as the reader wants it.
fn roundTrip(seed: u64, count: u32, update: bool) !void {
    var buffer: [64 * 1024]u8 = undefined;
    var kinds: [4096]u8 = undefined;
    var values: [4096]u32 = undefined;
    var rand: Random = .{ .state = seed };
    var w_skip = sdk_cdfs.default_skip_cdf[0];
    var w_mode = sdk_cdfs.default_y_mode_cdf[1];
    var w_br = sdk_cdfs.default_coeff_br_cdf[2][0][0][5];
    var w_eob = sdk_cdfs.default_eob_pt_1024_cdf[1][0];
    var writer = Writer.init(&buffer, update);
    for (0..count) |i| {
        const kind: u8 = @intCast(rand.below(6));
        // Skewed choices, so that the symbols come at their CDFs' odds
        // as often as not.
        const value: u32 = switch (kind) {
            0 => if (rand.below(10) < 8) 0 else 1,
            1 => if (rand.below(3) == 0) rand.below(13) else 0,
            2 => rand.below(4),
            3 => rand.below(11),
            4 => rand.below(2),
            else => rand.below(1 << 12),
        };
        kinds[i] = kind;
        values[i] = value;
        switch (kind) {
            0 => writer.symbol(&w_skip, value),
            1 => writer.symbol(&w_mode, value),
            2 => writer.symbol(&w_br, value),
            3 => writer.symbol(&w_eob, value),
            4 => writer.boolean(value),
            else => writer.literal(12, value),
        }
    }
    const len = writer.finish();
    try testing.expect(!writer.overflow);
    var r_skip = sdk_cdfs.default_skip_cdf[0];
    var r_mode = sdk_cdfs.default_y_mode_cdf[1];
    var r_br = sdk_cdfs.default_coeff_br_cdf[2][0][0][5];
    var r_eob = sdk_cdfs.default_eob_pt_1024_cdf[1][0];
    var reader = decoder_symbol.Reader.init(buffer[0..len], update);
    for (kinds[0..count], values[0..count]) |kind, value| {
        const got = switch (kind) {
            0 => reader.symbol(&r_skip),
            1 => reader.symbol(&r_mode),
            2 => reader.symbol(&r_br),
            3 => reader.symbol(&r_eob),
            4 => reader.boolean(),
            else => reader.literal(12),
        };
        try testing.expectEqual(value, got);
    }
    try testing.expect(reader.finished());
    // The CDFs adapted alike.
    try testing.expectEqual(w_mode, r_mode);
    try testing.expectEqual(w_eob, r_eob);
}

test "symbols, bits and literals written and read back by the decoder's reader, the CDFs adapting alike; the data ends as exit_symbol wants" {
    for (0..200) |seed| try roundTrip(seed + 1, @intCast(1 + seed * 19 % 4096), true);
    for (0..20) |seed| try roundTrip(seed + 1000, 3000, false);
    // Nothing coded at all: a one and zeros.
    var buffer: [4]u8 = undefined;
    var writer = Writer.init(&buffer, true);
    const len = writer.finish();
    var reader = decoder_symbol.Reader.init(buffer[0..len], true);
    try testing.expect(reader.finished());
    try testing.expectEqual(@as(usize, 1), len);
    try testing.expectEqual(@as(u8, 0x80), buffer[0]);
}

test "a buffer too small is said, nothing written past it" {
    var buffer: [8]u8 = @splat(0xAA);
    var writer = Writer.init(buffer[0..4], true);
    for (0..400) |i| writer.literal(8, @intCast(i & 0xFF));
    _ = writer.finish();
    try testing.expect(writer.overflow);
    try testing.expectEqual(@as(u8, 0xAA), buffer[4]);
}
