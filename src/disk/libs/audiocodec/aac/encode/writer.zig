// SPDX-License-Identifier: MIT
//! The bits of an AAC packet written, most significant first, into the
//! bytes the caller gives - the reader's order (`../bits.zig`). Writing
//! past the end writes nothing and is noticed (`overrun`), so a packet
//! that would not fit is found once, after the syntax that wrote it.

pub const Writer = struct {
    bytes: [*]u8,
    /// The bytes there are room for.
    room: usize,
    /// Bits written from the start.
    at: usize = 0,

    /// The low `count` bits of `value` (0 to 31), most significant first.
    pub fn put(w: *Writer, value: u32, count: u32) void {
        var left = count;
        while (left > 0) {
            const byte = w.at >> 3;
            const used: u32 = @intCast(w.at & 7);
            const space = 8 - used;
            const take = @min(space, left);
            left -= take;
            const chunk: u32 = (value >> @intCast(left)) & ((@as(u32, 1) << @intCast(take)) - 1);
            if (byte < w.room) {
                if (used == 0) w.bytes[byte] = 0;
                w.bytes[byte] |= @intCast(chunk << @intCast(space - take));
            }
            w.at += take;
        }
    }

    pub fn bit(w: *Writer, set: bool) void {
        w.put(@intFromBool(set), 1);
    }

    /// Zeros up to the next whole byte.
    pub fn alignByte(w: *Writer) void {
        const rest = (8 - (w.at & 7)) & 7;
        w.put(0, @intCast(rest));
    }

    /// The whole bytes written, the last one filled up.
    pub fn length(w: *const Writer) usize {
        return (w.at + 7) >> 3;
    }

    /// Whether more was written than there is room for.
    pub fn overrun(w: *const Writer) bool {
        return w.at > w.room * 8;
    }
};

test "bits written as the reader reads them" {
    const std = @import("std");
    const Bits = @import("../bits.zig").Bits;
    var buffer: [8]u8 = undefined;
    var w: Writer = .{ .bytes = &buffer, .room = buffer.len };
    w.put(0b101, 3);
    w.put(0x1_3F, 9);
    w.bit(false);
    w.put(0x7FFFF, 19);
    w.alignByte();
    try std.testing.expectEqual(@as(usize, 32), w.at);
    try std.testing.expect(!w.overrun());
    var bits: Bits = .{ .bytes = buffer[0..w.length()] };
    try std.testing.expectEqual(@as(u32, 0b101), bits.read(3));
    try std.testing.expectEqual(@as(u32, 0x13F), bits.read(9));
    try std.testing.expect(!bits.bit());
    try std.testing.expectEqual(@as(u32, 0x7FFFF), bits.read(19));
    // Past the room nothing is written, and that is seen.
    var small: [1]u8 = undefined;
    var cut: Writer = .{ .bytes = &small, .room = 1 };
    cut.put(0xABC, 12);
    try std.testing.expect(cut.overrun());
    try std.testing.expectEqual(@as(u8, 0xAB), small[0]);
}
