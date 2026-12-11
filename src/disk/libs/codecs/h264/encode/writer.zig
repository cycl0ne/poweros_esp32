// SPDX-License-Identifier: MIT
//! Writing an H.264 RBSP bit by bit: fixed-length fields, Exp-Golomb
//! codes (9.1) and the trailing bits - the counterpart of the reader in
//! ../bits.zig.
//!
//! The bits gather in a 64-bit word and go out four bytes at a time, so a
//! field costs a shift and an or. What is written is the payload: the
//! emulation prevention bytes and the unit's header are the NAL unit
//! writer's. A write past the end of the buffer is not made and is
//! remembered (`overflow`), so a full buffer is found by its caller rather
//! than by a fault.

pub const Writer = struct {
    out: []u8,
    /// Bytes put out whole.
    at: usize = 0,
    /// The bits not yet put out, `count` of them at the bottom.
    pending: u64 = 0,
    count: u32 = 0,
    /// A byte did not fit.
    overflow: bool = false,

    pub fn init(out: []u8) Writer {
        return .{ .out = out };
    }

    /// Writing on after the first `bits` bits of `out`, which something
    /// else - a slice header's writer - put there.
    pub fn after(out: []u8, bits: usize) Writer {
        var writer: Writer = .{ .out = out, .at = bits >> 3, .count = @intCast(bits & 7) };
        if (writer.at > out.len or (writer.count != 0 and writer.at == out.len)) {
            writer.overflow = true;
            writer.count = 0;
            return writer;
        }
        if (writer.count != 0) writer.pending = out[writer.at] >> @intCast(8 - writer.count);
        return writer;
    }

    /// u(n): the low `n` bits of `value` (at most 32; the rest must be 0).
    pub inline fn put(writer: *Writer, value: u32, bits_count: u6) void {
        writer.pending = (writer.pending << bits_count) | value;
        writer.count += bits_count;
        if (writer.count >= 32) writer.spill();
    }

    pub inline fn flag(writer: *Writer, set: bool) void {
        writer.put(@intFromBool(set), 1);
    }

    /// The four oldest of the pending bytes put out.
    fn spill(writer: *Writer) void {
        writer.count -= 32;
        const word: u32 = @truncate(writer.pending >> @intCast(writer.count));
        if (writer.at + 4 > writer.out.len) {
            writer.overflow = true;
            return;
        }
        writer.out[writer.at + 0] = @truncate(word >> 24);
        writer.out[writer.at + 1] = @truncate(word >> 16);
        writer.out[writer.at + 2] = @truncate(word >> 8);
        writer.out[writer.at + 3] = @truncate(word);
        writer.at += 4;
    }

    /// ue(v): an unsigned Exp-Golomb code, up to 2^32 - 2.
    pub fn ue(writer: *Writer, value: u32) void {
        const code: u64 = @as(u64, value) + 1;
        const len: u6 = @intCast(64 - @clz(code));
        if (len <= 16) return writer.put(@intCast(code), 2 * len - 1);
        writer.put(0, len - 1);
        writer.put(@intCast(code), len);
    }

    /// se(v): a signed Exp-Golomb code.
    pub fn se(writer: *Writer, value: i32) void {
        const magnitude: u32 = @abs(value);
        writer.ue(if (value > 0) 2 * magnitude - 1 else 2 * magnitude);
    }

    /// te(v) with `range` its largest value (9.1.1).
    pub fn te(writer: *Writer, value: u32, range: u32) void {
        if (range > 1) return writer.ue(value);
        writer.flag(value == 0);
    }

    /// Bits written, those `after` began behind included.
    pub fn position(writer: *const Writer) usize {
        return writer.at * 8 + writer.count;
    }

    pub fn byteAligned(writer: *const Writer) bool {
        return writer.count & 7 == 0;
    }

    /// Everything written put into `out`: the whole bytes, and a last
    /// byte begun with its bits at the top and zeros after them - what
    /// `after` takes up. The writer may go on writing.
    pub fn flush(writer: *Writer) void {
        while (writer.count >= 8) {
            writer.count -= 8;
            if (writer.at >= writer.out.len) {
                writer.overflow = true;
                writer.count = 0;
                return;
            }
            writer.out[writer.at] = @truncate(writer.pending >> @intCast(writer.count));
            writer.at += 1;
        }
        if (writer.count == 0) return;
        if (writer.at >= writer.out.len) {
            writer.overflow = true;
            return;
        }
        writer.out[writer.at] = @truncate(writer.pending << @intCast(8 - writer.count));
    }

    /// rbsp_trailing_bits(): the stop bit, zeros to the byte's end, and
    /// everything put out; the payload's length in bytes.
    pub fn finish(writer: *Writer) usize {
        writer.put(1, 1);
        const rest: u6 = @intCast((8 - (writer.count & 7)) & 7);
        writer.put(0, rest);
        writer.flush();
        return writer.at;
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;
const Bits = @import("../bits.zig").Bits;

test "fixed fields and Exp-Golomb codes read back by the decoder's reader" {
    var buffer: [256]u8 = undefined;
    var writer = Writer.init(&buffer);
    const values = [_]u32{ 0, 1, 2, 3, 4, 7, 254, 255, 65534, 65535, 1 << 20, 0xFFFF_FFFE };
    for (values) |value| writer.ue(value);
    const signed = [_]i32{ 0, 1, -1, 2, -2, 26, -26, 100_000, -100_000 };
    for (signed) |value| writer.se(value);
    writer.put(0b101, 3);
    writer.put(0xDEAD_BEEF, 32);
    writer.flag(true);
    writer.te(0, 1);
    writer.te(5, 7);
    const bits_written = writer.position();
    const bytes = writer.finish();
    try testing.expect(!writer.overflow);
    try testing.expectEqual((bits_written + 8) / 8, bytes);
    var bits_reader = Bits.init(buffer[0..bytes]);
    for (values) |value| try testing.expectEqual(value, try bits_reader.ue());
    for (signed) |value| try testing.expectEqual(value, try bits_reader.se());
    try testing.expectEqual(@as(u32, 0b101), bits_reader.u(3));
    try testing.expectEqual(@as(u32, 0xDEAD_BEEF), bits_reader.u(32));
    try testing.expect(bits_reader.flag());
    try testing.expectEqual(@as(u32, 0), try bits_reader.te(1));
    try testing.expectEqual(@as(u32, 5), try bits_reader.te(7));
    try testing.expect(!bits_reader.moreRbspData());
}

test "writing on after another writer's bits, and a full buffer" {
    var buffer: [8]u8 = @splat(0xFF);
    var first = Writer.init(&buffer);
    first.put(0b1011, 4);
    first.ue(5);
    const header_bits = first.position();
    first.flush();
    try testing.expectEqual(header_bits, first.position());
    var writer = Writer.after(&buffer, header_bits);
    writer.put(0b110, 3);
    const bytes = writer.finish();
    var bits_reader = Bits.init(buffer[0..bytes]);
    try testing.expectEqual(@as(u32, 0b1011), bits_reader.u(4));
    try testing.expectEqual(@as(u32, 5), try bits_reader.ue());
    try testing.expectEqual(@as(u32, 0b110), bits_reader.u(3));
    try testing.expect(!bits_reader.moreRbspData());

    var small: [2]u8 = undefined;
    var full = Writer.init(&small);
    full.put(0xFFFF_FFFF, 32);
    full.put(1, 1);
    _ = full.finish();
    try testing.expect(full.overflow);
}
