// SPDX-License-Identifier: MIT
//! Opus's range coder (RFC 6716 4.1, 5.1): the symbols of a frame read
//! from the front of its bytes, each by the range its probability takes,
//! and raw bits read from the back - and written the same way.
//!
//! **The state** is the range `rng` and the value `val` - the distance
//! from the top of the range to where the coded number lies - both 32
//! bits; when the range falls to 2^23 or less a byte comes in and both
//! move up by 8 bits. The bytes come in shifted by one bit, as the
//! encoder carries them; past the end they are zeros.
//!
//! **Raw bits** - a CELT frame's fine energy, its PVQ indices' low bits,
//! its signs - come from the end of the bytes backwards, least significant
//! first, and are counted with the rest: `tell` is the bits used so far,
//! `tellFrac` the same in eighths.
//!
//! **The final range** - `rng` once the frame is decoded - is what an
//! encoder ended with too: the test vectors give it for each packet, which
//! checks that every symbol was read as it was written.
//!
//! **The encoder** (`RangeEncoder`) keeps the low end of the range, `val`,
//! and writes its top byte whenever the range falls to 2^23; a byte of all
//! ones is held back (`ext`) until a carry from below is known, and the
//! last byte written (`rem`) waits for one too. Raw bits gather in a
//! window written from the end of the buffer. At the end (`done`) the
//! fewest bits that pin the value inside the range go out, the window's
//! last bits are ORed into the byte before it, and the bytes between are
//! zero - which is what the decoder reads past the end, so a frame's
//! length is the buffer's and nothing marks where the symbols stop.

pub const Range = struct {
    bytes: []const u8,
    /// The bytes of the frame, of which `storage` count: the back ones a
    /// redundant frame takes are not this one's.
    storage: u32,
    offs: u32,
    end_offs: u32,
    end_window: u32,
    nend_bits: u32,
    /// The bits counted: those read and the 9 the state starts holding.
    nbits_total: i32,
    rng: u32,
    val: u32,
    ext: u32,
    rem: u32,
    /// A uint was out of its range: the frame is damaged.
    failed: bool,

    pub fn init(bytes: []const u8) Range {
        var r: Range = .{
            .bytes = bytes,
            .storage = @intCast(bytes.len),
            .offs = 0,
            .end_offs = 0,
            .end_window = 0,
            .nend_bits = 0,
            .nbits_total = 32 + 1 - ((32 - 7) / 8) * 8,
            .rng = 1 << 7,
            .val = 0,
            .ext = 0,
            .rem = 0,
            .failed = false,
        };
        r.rem = r.readByte();
        r.val = r.rng - 1 - (r.rem >> 1);
        r.normalize();
        return r;
    }

    fn readByte(r: *Range) u32 {
        if (r.offs >= r.storage) return 0;
        const byte = r.bytes[r.offs];
        r.offs += 1;
        return byte;
    }

    fn readByteFromEnd(r: *Range) u32 {
        if (r.end_offs >= r.storage) return 0;
        r.end_offs += 1;
        return r.bytes[r.storage - r.end_offs];
    }

    fn normalize(r: *Range) void {
        while (r.rng <= 1 << 23) {
            r.nbits_total += 8;
            r.rng <<= 8;
            const sym = r.rem;
            r.rem = r.readByte();
            const both = ((sym << 8) | r.rem) >> 1;
            r.val = ((r.val << 8) +% (255 & ~both)) & 0x7FFF_FFFF;
        }
    }

    /// Where the next symbol lies among `ft` equally likely steps; then
    /// `update` with its range.
    pub fn decode(r: *Range, ft: u32) u32 {
        r.ext = r.rng / ft;
        const s = r.val / r.ext;
        return ft - @min(s + 1, ft);
    }

    /// `decode` for a total of 2^bits.
    pub fn decodeBin(r: *Range, ftb: u5) u32 {
        r.ext = r.rng >> ftb;
        const s = r.val / r.ext;
        const ft = @as(u32, 1) << ftb;
        return ft - @min(s + 1, ft);
    }

    /// The symbol `decode` found takes [fl, fh) of `ft`.
    pub fn update(r: *Range, fl: u32, fh: u32, ft: u32) void {
        const s = r.ext *% (ft - fh);
        r.val -%= s;
        r.rng = if (fl > 0) r.ext *% (fh - fl) else r.rng -% s;
        r.normalize();
    }

    /// A bit that is 1 with the probability 1/2^logp.
    pub fn bitLogp(r: *Range, logp: u5) bool {
        const s = r.rng >> logp;
        const one = r.val < s;
        if (!one) r.val -= s;
        r.rng = if (one) s else r.rng - s;
        r.normalize();
        return one;
    }

    /// A symbol by an inverse cumulative table over 2^ftb.
    pub fn icdf(r: *Range, table: []const u8, ftb: u5) u32 {
        var s = r.rng;
        const d = r.val;
        const step = s >> ftb;
        var ret: u32 = 0;
        var t: u32 = s;
        while (true) {
            t = s;
            s = step *% table[ret];
            if (d >= s) break;
            ret += 1;
        }
        r.val = d - s;
        r.rng = t - s;
        r.normalize();
        return ret;
    }

    /// A number below `ft` (more than 1), equally likely: its top 8 bits
    /// by range, the rest raw.
    pub fn uint(r: *Range, total: u32) u32 {
        const top = total - 1;
        var ftb: u32 = ilog(top);
        if (ftb > 8) {
            ftb -= 8;
            const ft = (top >> @intCast(ftb)) + 1;
            const s = r.decode(ft);
            r.update(s, s + 1, ft);
            const t = (s << @intCast(ftb)) | r.bits(@intCast(ftb));
            if (t <= top) return t;
            r.failed = true;
            return top;
        }
        const s = r.decode(total);
        r.update(s, s + 1, total);
        return s;
    }

    /// `count` raw bits (up to 25) from the back.
    pub fn bits(r: *Range, count: u5) u32 {
        var window = r.end_window;
        var available = r.nend_bits;
        if (available < count) {
            while (true) {
                window |= r.readByteFromEnd() << @intCast(available);
                available += 8;
                if (available > 32 - 8) break;
            }
        }
        const ret = window & ((@as(u32, 1) << count) - 1);
        window >>= count;
        available -= count;
        r.end_window = window;
        r.nend_bits = available;
        r.nbits_total += count;
        return ret;
    }

    /// The bits used so far, rounded up.
    pub fn tell(r: *const Range) i32 {
        return r.nbits_total - @as(i32, @intCast(ilog(r.rng)));
    }

    /// The bits used so far in eighths.
    pub fn tellFrac(r: *const Range) u32 {
        return eighthsUsed(r.nbits_total, r.rng);
    }
};

/// The bits a coder in state (`nbits_total`, `rng`) has used, in eighths:
/// the bits counted less the log2 of the range, to 1/8 bit.
fn eighthsUsed(nbits_total: i32, rng: u32) u32 {
    const correction = [8]u32{ 35733, 38967, 42495, 46340, 50535, 55109, 60097, 65535 };
    const nbits: u32 = @as(u32, @bitCast(nbits_total)) << 3;
    const l = ilog(rng);
    const x = rng >> @intCast(l - 16);
    var b = (x >> 12) - 8;
    if (x > correction[b]) b += 1;
    return nbits - ((l << 3) + b);
}

/// The range encoder over `storage` bytes of `buf`: symbols from the
/// front, raw bits from the back. A copy of the struct and of the bytes
/// from `offs` to `storage` is all a caller needs to try a choice and go
/// back.
pub const RangeEncoder = struct {
    buf: [*]u8,
    storage: u32,
    offs: u32,
    end_offs: u32,
    end_window: u32,
    nend_bits: u32,
    /// The bits counted: those written and the 33 the state starts with.
    nbits_total: i32,
    rng: u32,
    /// The low end of the range.
    val: u32,
    /// Bytes of all ones held back until a carry is known.
    ext: u32,
    /// The last byte, held back for a carry: -1 before the first.
    rem: i32,
    /// More was written than the buffer holds: the frame is unusable.
    failed: bool,

    pub fn init(buf: [*]u8, size: u32) RangeEncoder {
        return .{
            .buf = buf,
            .storage = size,
            .offs = 0,
            .end_offs = 0,
            .end_window = 0,
            .nend_bits = 0,
            .nbits_total = 32 + 1,
            .rng = 1 << 31,
            .val = 0,
            .ext = 0,
            .rem = -1,
            .failed = false,
        };
    }

    fn writeByte(e: *RangeEncoder, value: u32) void {
        if (e.offs + e.end_offs >= e.storage) {
            e.failed = true;
            return;
        }
        e.buf[e.offs] = @truncate(value);
        e.offs += 1;
    }

    fn writeByteAtEnd(e: *RangeEncoder, value: u32) void {
        if (e.offs + e.end_offs >= e.storage) {
            e.failed = true;
            return;
        }
        e.end_offs += 1;
        e.buf[e.storage - e.end_offs] = @truncate(value);
    }

    /// A byte out, with the carry from below; a byte of all ones held
    /// back until the carry past it is known.
    fn carryOut(e: *RangeEncoder, c: u32) void {
        if (c == 255) {
            e.ext += 1;
            return;
        }
        const carry = c >> 8;
        if (e.rem >= 0) e.writeByte(@as(u32, @intCast(e.rem)) + carry);
        if (e.ext > 0) {
            const sym = (255 + carry) & 255;
            while (e.ext > 0) : (e.ext -= 1) e.writeByte(sym);
        }
        e.rem = @intCast(c & 255);
    }

    fn normalize(e: *RangeEncoder) void {
        while (e.rng <= 1 << 23) {
            e.carryOut(e.val >> 23);
            e.val = (e.val << 8) & 0x7FFF_FFFF;
            e.rng <<= 8;
            e.nbits_total += 8;
        }
    }

    /// The symbol that takes [fl, fh) of `ft`.
    pub fn encode(e: *RangeEncoder, fl: u32, fh: u32, ft: u32) void {
        const r = e.rng / ft;
        if (fl > 0) {
            e.val +%= e.rng -% r *% (ft - fl);
            e.rng = r *% (fh - fl);
        } else {
            e.rng -%= r *% (ft - fh);
        }
        e.normalize();
    }

    /// `encode` for a total of 2^ftb.
    pub fn encodeBin(e: *RangeEncoder, fl: u32, fh: u32, ftb: u5) void {
        const r = e.rng >> ftb;
        const ft = @as(u32, 1) << ftb;
        if (fl > 0) {
            e.val +%= e.rng -% r *% (ft - fl);
            e.rng = r *% (fh - fl);
        } else {
            e.rng -%= r *% (ft - fh);
        }
        e.normalize();
    }

    /// A bit that is 1 with the probability 1/2^logp.
    pub fn bitLogp(e: *RangeEncoder, one: bool, logp: u5) void {
        const s = e.rng >> logp;
        const r = e.rng - s;
        if (one) e.val +%= r;
        e.rng = if (one) s else r;
        e.normalize();
    }

    /// Symbol `s` of an inverse cumulative table over 2^ftb.
    pub fn icdf(e: *RangeEncoder, s: u32, table: []const u8, ftb: u5) void {
        const r = e.rng >> ftb;
        if (s > 0) {
            e.val +%= e.rng -% r *% table[s - 1];
            e.rng = r *% (table[s - 1] - table[s]);
        } else {
            e.rng -%= r *% table[s];
        }
        e.normalize();
    }

    /// `value` below `total` (more than 1), equally likely: its top 8
    /// bits by range, the rest raw.
    pub fn uint(e: *RangeEncoder, value: u32, total: u32) void {
        const top = total - 1;
        var ftb: u32 = ilog(top);
        if (ftb > 8) {
            ftb -= 8;
            const ft = (top >> @intCast(ftb)) + 1;
            const fl = value >> @intCast(ftb);
            e.encode(fl, fl + 1, ft);
            e.bits(value & ((@as(u32, 1) << @intCast(ftb)) - 1), @intCast(ftb));
        } else {
            e.encode(value, value + 1, total);
        }
    }

    /// `count` raw bits (1 to 25) of `value`, least significant first,
    /// from the back.
    pub fn bits(e: *RangeEncoder, value: u32, count: u5) void {
        var window = e.end_window;
        var used = e.nend_bits;
        if (used + count > 32) {
            while (true) {
                e.writeByteAtEnd(window & 255);
                window >>= 8;
                used -= 8;
                if (used < 8) break;
            }
        }
        window |= value << @intCast(used);
        used += count;
        e.end_window = window;
        e.nend_bits = used;
        e.nbits_total += count;
    }

    /// The first `nbits` bits of the frame replaced by `value`, once they
    /// are written - or while they still sit in the state.
    pub fn patchInitialBits(e: *RangeEncoder, value: u32, nbits: u4) void {
        const shift: u5 = @intCast(8 - @as(u32, nbits));
        const mask: u32 = ((@as(u32, 1) << nbits) - 1) << shift;
        if (e.offs > 0) {
            e.buf[0] = @truncate((e.buf[0] & ~mask) | value << shift);
        } else if (e.rem >= 0) {
            e.rem = @intCast((@as(u32, @intCast(e.rem)) & ~mask) | value << shift);
        } else if (e.rng <= (@as(u32, 1) << 31) >> nbits) {
            e.val = (e.val & ~(mask << 23)) | value << (23 + shift);
        } else {
            e.failed = true;
        }
    }

    /// The buffer cut to `size` bytes, the raw bits at its end moved down.
    pub fn shrink(e: *RangeEncoder, size: u32) void {
        const from = e.storage - e.end_offs;
        const to = size - e.end_offs;
        for (0..e.end_offs) |k| e.buf[to + k] = e.buf[from + k];
        e.storage = size;
    }

    /// The frame finished: the fewest bits that leave the value inside the
    /// range, the raw bits' last byte, zeros between.
    pub fn done(e: *RangeEncoder) void {
        var l: i32 = 32 - @as(i32, @intCast(ilog(e.rng)));
        var msk: u32 = @as(u32, 0x7FFF_FFFF) >> @intCast(l);
        var end = (e.val +% msk) & ~msk;
        if ((end | msk) >= e.val +% e.rng) {
            l += 1;
            msk >>= 1;
            end = (e.val +% msk) & ~msk;
        }
        while (l > 0) : (l -= 8) {
            e.carryOut(end >> 23);
            end = (end << 8) & 0x7FFF_FFFF;
        }
        if (e.rem >= 0 or e.ext > 0) e.carryOut(0);
        var window = e.end_window;
        var used = e.nend_bits;
        while (used >= 8) {
            e.writeByteAtEnd(window & 255);
            window >>= 8;
            used -= 8;
        }
        if (e.failed) return;
        @memset(e.buf[e.offs .. e.storage - e.end_offs], 0);
        if (used > 0) {
            if (e.end_offs >= e.storage) {
                e.failed = true;
                return;
            }
            const room: u32 = @intCast(-l);
            if (e.offs + e.end_offs >= e.storage and room < used) {
                window &= (@as(u32, 1) << @intCast(room)) - 1;
                e.failed = true;
            }
            e.buf[e.storage - e.end_offs - 1] |= @truncate(window);
        }
    }

    /// The bits used so far, rounded up.
    pub fn tell(e: *const RangeEncoder) i32 {
        return e.nbits_total - @as(i32, @intCast(ilog(e.rng)));
    }

    /// The bits used so far in eighths.
    pub fn tellFrac(e: *const RangeEncoder) u32 {
        return eighthsUsed(e.nbits_total, e.rng);
    }
};

/// The bits a number needs: 0 for 0.
pub fn ilog(x: u32) u32 {
    return 32 - @as(u32, @clz(x));
}

test "symbols, uints and raw bits written read back alike, the same bits counted and the same final range" {
    const std = @import("std");
    var buf: [400]u8 = undefined;
    const table = [_]u8{ 200, 120, 40, 0 };
    var seed: u32 = 12345;
    const count = 600;
    var kinds: [count]u8 = undefined;
    var values: [count]u32 = undefined;
    var tells: [count]u32 = undefined;
    var enc = RangeEncoder.init(&buf, buf.len);
    for (0..count) |k| {
        seed = 1664525 *% seed +% 1013904223;
        const kind: u8 = @intCast((seed >> 24) % 6);
        const r = seed >> 8;
        kinds[k] = kind;
        switch (kind) {
            0 => {
                values[k] = r % 7;
                enc.encode(values[k], values[k] + 1, 7);
            },
            1 => {
                values[k] = r % 32;
                enc.encodeBin(values[k], values[k] + 1, 5);
            },
            2 => {
                values[k] = @intFromBool(r % 9 == 0);
                enc.bitLogp(values[k] != 0, 3);
            },
            3 => {
                values[k] = r % 4;
                enc.icdf(values[k], &table, 8);
            },
            4 => {
                values[k] = r % 1000;
                enc.uint(values[k], 1000);
            },
            else => {
                values[k] = r & 0x1FF;
                enc.bits(values[k], 9);
            },
        }
        tells[k] = enc.tellFrac();
    }
    const final = enc.rng;
    enc.done();
    try std.testing.expect(!enc.failed);
    var dec = Range.init(&buf);
    for (0..count) |k| {
        const got: u32 = switch (kinds[k]) {
            0 => blk: {
                const s = dec.decode(7);
                dec.update(s, s + 1, 7);
                break :blk s;
            },
            1 => blk: {
                const s = dec.decodeBin(5);
                dec.update(s, s + 1, 32);
                break :blk s;
            },
            2 => @intFromBool(dec.bitLogp(3)),
            3 => dec.icdf(&table, 8),
            4 => dec.uint(1000),
            else => dec.bits(9),
        };
        try std.testing.expectEqual(values[k], got);
        try std.testing.expectEqual(tells[k], dec.tellFrac());
    }
    try std.testing.expectEqual(final, dec.rng);
}

test "the first bit patched after the frame is written" {
    const std = @import("std");
    var buf: [16]u8 = undefined;
    var enc = RangeEncoder.init(&buf, buf.len);
    enc.bitLogp(false, 1);
    for (0..20) |k| enc.uint(@intCast(k * 7 % 100), 100);
    enc.patchInitialBits(1, 1);
    enc.done();
    var dec = Range.init(&buf);
    try std.testing.expect(dec.bitLogp(1));
}
