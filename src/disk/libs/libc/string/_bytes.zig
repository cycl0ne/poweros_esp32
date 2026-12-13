// SPDX-License-Identifier: MIT
//! What several of the string calls share: a string's length, a byte as
//! C hands one over, and a set of bytes.
//!
//! Every call here goes through its bytes one after the other and stops
//! at the NUL or the count it was given: nothing is read past them, so a
//! string that ends at the last byte of its memory is as good as any.

/// How many bytes a string has before its NUL.
pub fn lengthOf(text: [*:0]const u8) usize {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return length;
}

/// The byte C means by an `int` handed to `memchr` or `strchr`: the
/// value made an `unsigned char`, its higher bits dropped.
pub fn byteOf(value: c_int) u8 {
    return @truncate(@as(c_uint, @bitCast(value)));
}

/// A set of bytes: one bit for each of the 256, so that asking whether a
/// byte is in it costs the same whatever the set holds.
pub const Set = struct {
    bits: [32]u8 = @splat(0),

    /// The bytes of a string, its NUL not among them.
    pub fn of(members: [*:0]const u8) Set {
        var set: Set = .{};
        var at: usize = 0;
        while (members[at] != 0) : (at += 1) {
            set.bits[members[at] >> 3] |= @as(u8, 1) << @intCast(members[at] & 7);
        }
        return set;
    }

    pub fn has(set: *const Set, byte: u8) bool {
        return set.bits[byte >> 3] & (@as(u8, 1) << @intCast(byte & 7)) != 0;
    }
};

/// A byte with ASCII's capitals made small letters, as `tolower` in the
/// "C" locale makes them; any other byte as it is.
pub fn lowerOf(byte: u8) u8 {
    return if (byte >= 'A' and byte <= 'Z') byte + ('a' - 'A') else byte;
}
