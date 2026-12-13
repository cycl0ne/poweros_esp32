// SPDX-License-Identifier: MIT
//! What the wide-character calls share: UTF-8 read and written, the
//! places a conversion stops at, unicode.library opened when a call
//! first asks what a character is, and what an opener's base keeps for
//! them.
//!
//! **A wide character is a Unicode code point, and a multibyte one is
//! its UTF-8**, in every locale: there is one encoding. Only what
//! Unicode calls well-formed is read - the shortest form of each
//! character, none of the halves of a UTF-16 pair (U+D800 to U+DFFF) and
//! nothing above U+10FFFF - and nothing else is written. A byte that
//! cannot go on is an error at that byte: the bytes before it are not
//! made into anything.
//!
//! **A character may come in pieces.** `feed` takes one byte and keeps
//! what it has of a character in an `mbstate_t` - how many bytes are
//! still to come, how many the character has, and the bits read so far.
//! All zeros is the state between two characters. UTF-8 has no shift
//! states: writing needs no state at all.
//!
//! **What a character is** - a letter, a space, its capital - is
//! unicode.library's to say, for every character above ASCII. The
//! library is in the ROM of every machine; an opener's base opens it
//! when a call first needs it and closes it with the base. ASCII is
//! answered here, so a program of ASCII alone never opens it.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const UnicodeBase = sdk.interface.unicode.UnicodeBase;

/// What a base holds for the wide-character calls.
pub const State = extern struct {
    /// unicode.library, once a call has asked what a character above
    /// ASCII is.
    unicode: ?*UnicodeBase = null,
    /// It was asked for and could not be opened: it is not asked for
    /// again, and such a character is then in no class and has no case.
    unicode_missing: bool = false,
    /// The states of the calls that are handed none: `mbrlen`'s,
    /// `mbrtowc`'s and `mbsrtowcs`'s, each its own as C has it.
    mbrlen: libc.mbstate_t = .{},
    mbrtowc: libc.mbstate_t = .{},
    mbsrtowcs: libc.mbstate_t = .{},
};

/// The highest code point there is.
pub const last_character: u32 = 0x10FFFF;

/// What a conversion answers for bytes that are no character:
/// `(size_t)-1`.
pub const invalid: usize = std.math.maxInt(usize);
/// What `mbrtowc` answers for bytes that are a character's beginning
/// and no more: `(size_t)-2`.
pub const incomplete: usize = std.math.maxInt(usize) - 1;

/// Whether a number is a character UTF-8 has a form for.
pub fn isCharacter(character: u32) bool {
    return character <= last_character and (character < 0xD800 or character > 0xDFFF);
}

/// A character's UTF-8 written into `out`: how many bytes, one to four;
/// 0 for a number that is no character.
pub fn encode(character: u32, out: *[4]u8) usize {
    if (character < 0x80) {
        out[0] = @intCast(character);
        return 1;
    }
    if (character < 0x800) {
        out[0] = @intCast(0xC0 | character >> 6);
        out[1] = @intCast(0x80 | (character & 0x3F));
        return 2;
    }
    if (!isCharacter(character)) return 0;
    if (character < 0x10000) {
        out[0] = @intCast(0xE0 | character >> 12);
        out[1] = @intCast(0x80 | (character >> 6 & 0x3F));
        out[2] = @intCast(0x80 | (character & 0x3F));
        return 3;
    }
    out[0] = @intCast(0xF0 | character >> 18);
    out[1] = @intCast(0x80 | (character >> 12 & 0x3F));
    out[2] = @intCast(0x80 | (character >> 6 & 0x3F));
    out[3] = @intCast(0x80 | (character & 0x3F));
    return 4;
}

/// What a byte made of the character being read.
pub const Step = union(enum) {
    /// The byte ended a character: this one.
    character: u32,
    /// The character wants more bytes.
    more,
    /// The byte cannot stand there. The state is the one between two
    /// characters again.
    invalid,
};

/// One byte taken into the character `state` holds.
pub fn feed(state: *libc.mbstate_t, byte: u8) Step {
    const remaining = state.state & 0xFF;
    if (remaining == 0) {
        if (byte < 0x80) return .{ .character = byte };
        // 0xC0 and 0xC1 would begin a longer form of an ASCII
        // character; 0xF5 and above a number past U+10FFFF.
        const total: u32 = switch (byte) {
            0xC2...0xDF => 2,
            0xE0...0xEF => 3,
            0xF0...0xF4 => 4,
            else => return .invalid,
        };
        state.value = byte & (@as(u32, 0xFF) >> @intCast(total + 1));
        state.state = (total - 1) | total << 8;
        return .more;
    }
    const total = state.state >> 8 & 0xFF;
    var fits = byte & 0xC0 == 0x80 and remaining < total and total <= 4;
    if (fits and remaining == total - 1) {
        // The second byte decides whether the form is the shortest and
        // the character one there is.
        fits = switch (total) {
            3 => !(state.value == 0 and byte < 0xA0) and !(state.value == 0xD and byte > 0x9F),
            4 => !(state.value == 0 and byte < 0x90) and !(state.value == 4 and byte > 0x8F),
            else => true,
        };
    }
    if (!fits) {
        state.* = .{};
        return .invalid;
    }
    const value = state.value << 6 | (byte & 0x3F);
    if (remaining == 1) {
        state.* = .{};
        return .{ .character = value };
    }
    state.value = value;
    state.state = (remaining - 1) | total << 8;
    return .more;
}

/// `mbrtowc`: the next character of at most `most` bytes, gone on from
/// `state`. The bytes it took - 0 for the NUL character -, `incomplete`
/// when they ended inside a character, which `state` then holds, or
/// `invalid` with errno EILSEQ. A null `text` is the empty string.
pub fn next(base: *LibCBase, to: ?*libc.wchar_t, text: ?[*]const u8, most: usize, state: *libc.mbstate_t) usize {
    const bytes = text orelse return next(base, null, "", 1, state);
    var at: usize = 0;
    while (at < most) : (at += 1) {
        switch (feed(state, bytes[at])) {
            .character => |character| {
                if (to) |place| place.* = character;
                return if (character == 0) 0 else at + 1;
            },
            .more => {},
            .invalid => {
                _errno.set(base, libc.EILSEQ);
                return invalid;
            },
        }
    }
    return incomplete;
}

/// `mbsrtowcs`: a string's characters into `to`, `count` at most, gone
/// on from `state`; with a null `to` they are only counted, as many as
/// there are. How many, the NUL not among them, or `invalid` with errno
/// EILSEQ. `from` is told where the conversion stopped when `to` is not
/// null: null after the NUL, which was stored; else behind the last
/// character stored, or at the one that is none.
pub fn toWide(base: *LibCBase, to: ?[*]libc.wchar_t, from: *?[*:0]const u8, count: usize, state: *libc.mbstate_t) usize {
    var source: [*:0]const u8 = from.* orelse return 0;
    var stored: usize = 0;
    while (to == null or stored < count) {
        var at = source;
        const character = while (true) : (at += 1) {
            switch (feed(state, at[0])) {
                .character => |one| break one,
                .more => {},
                .invalid => {
                    _errno.set(base, libc.EILSEQ);
                    if (to != null) from.* = source;
                    return invalid;
                },
            }
        };
        if (to) |out| out[stored] = character;
        if (character == 0) {
            if (to != null) from.* = null;
            return stored;
        }
        stored += 1;
        source = at + 1;
    }
    from.* = source;
    return stored;
}

/// `wcsrtombs`: a wide string's characters into `to` as UTF-8, `count`
/// bytes at most and no character in part; with a null `to` the bytes
/// are only counted. How many, the NUL not among them, or `invalid` with
/// errno EILSEQ for a number that is no character. `from` is told where
/// the conversion stopped when `to` is not null: null after the NUL,
/// which was stored; else at the first character not stored.
pub fn toBytes(base: *LibCBase, to: ?[*]u8, from: *?[*:0]const libc.wchar_t, count: usize) usize {
    var source: [*:0]const libc.wchar_t = from.* orelse return 0;
    var stored: usize = 0;
    while (true) : (source += 1) {
        var bytes: [4]u8 = undefined;
        const length = encode(source[0], &bytes);
        if (length == 0) {
            _errno.set(base, libc.EILSEQ);
            if (to != null) from.* = source;
            return invalid;
        }
        const out = to orelse {
            if (source[0] == 0) return stored;
            stored += length;
            continue;
        };
        if (length > count - stored) break;
        if (source[0] == 0) {
            out[stored] = 0;
            from.* = null;
            return stored;
        }
        @memcpy(out[stored..][0..length], bytes[0..length]);
        stored += length;
    }
    from.* = source;
    return stored;
}

/// How many wide characters a wide string has before its NUL.
pub fn lengthOf(text: [*:0]const libc.wchar_t) usize {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return length;
}

/// unicode.library, opened for the opener when it is first asked for;
/// null when it cannot be opened.
pub fn unicode(base: *LibCBase) ?*UnicodeBase {
    const state = &base.more.wide;
    if (state.unicode) |opened| return opened;
    if (state.unicode_missing) return null;
    const library = base.sys_base.OpenLibrary(sdk.unicode.UNICODENAME, 1) orelse {
        state.unicode_missing = true;
        return null;
    };
    state.unicode = @ptrCast(library);
    return state.unicode;
}

/// unicode.library closed, when the opener had it opened: the base is
/// being closed.
pub fn close(base: *LibCBase) void {
    const state = &base.more.wide;
    if (state.unicode) |opened| base.sys_base.CloseLibrary(opened.lib());
    state.unicode = null;
}

// --- tests (host: ./zig build test-libc) --------------------------------------

const testing = std.testing;

test "UTF-8 written: one to four bytes, and nothing for what is no character" {
    var out: [4]u8 = undefined;
    try testing.expectEqual(@as(usize, 1), encode(0, &out));
    try testing.expectEqual(@as(usize, 1), encode(0x7F, &out));
    try testing.expectEqual(@as(usize, 2), encode(0x80, &out));
    try testing.expectEqualSlices(u8, "\xc2\x80", out[0..2]);
    try testing.expectEqual(@as(usize, 2), encode(0x7FF, &out));
    try testing.expectEqualSlices(u8, "\xdf\xbf", out[0..2]);
    try testing.expectEqual(@as(usize, 3), encode(0x800, &out));
    try testing.expectEqualSlices(u8, "\xe0\xa0\x80", out[0..3]);
    try testing.expectEqual(@as(usize, 3), encode(0xD7FF, &out));
    try testing.expectEqual(@as(usize, 0), encode(0xD800, &out));
    try testing.expectEqual(@as(usize, 0), encode(0xDFFF, &out));
    try testing.expectEqual(@as(usize, 3), encode(0xE000, &out));
    try testing.expectEqual(@as(usize, 3), encode(0xFFFF, &out));
    try testing.expectEqualSlices(u8, "\xef\xbf\xbf", out[0..3]);
    try testing.expectEqual(@as(usize, 4), encode(0x10000, &out));
    try testing.expectEqualSlices(u8, "\xf0\x90\x80\x80", out[0..4]);
    try testing.expectEqual(@as(usize, 4), encode(0x10FFFF, &out));
    try testing.expectEqualSlices(u8, "\xf4\x8f\xbf\xbf", out[0..4]);
    try testing.expectEqual(@as(usize, 0), encode(0x110000, &out));
    try testing.expectEqual(@as(usize, 0), encode(0xFFFF_FFFF, &out));
}

test "UTF-8 read byte by byte: every character comes back, and only the shortest form of it" {
    // Every character there is, written and read again.
    var character: u32 = 0;
    while (character <= last_character) : (character += if (character < 0x3000) 1 else 0x3D) {
        var bytes: [4]u8 = undefined;
        const length = encode(character, &bytes);
        if (!isCharacter(character)) {
            try testing.expectEqual(@as(usize, 0), length);
            continue;
        }
        var state: libc.mbstate_t = .{};
        for (bytes[0..length], 0..) |byte, index| {
            const step = feed(&state, byte);
            if (index + 1 < length) {
                try testing.expect(step == .more);
                try testing.expect(state.state != 0);
            } else {
                try testing.expectEqual(character, step.character);
                try testing.expectEqual(@as(u32, 0), state.state);
                try testing.expectEqual(@as(u32, 0), state.value);
            }
        }
    }
    const bad = [_][]const u8{
        "\x80", "\xbf", // a byte that goes on, with nothing begun
        "\xc0\x80", "\xc1\xbf", // ASCII in two bytes
        "\xe0\x80\x80", "\xe0\x9f\xbf", // below U+0800 in three
        "\xed\xa0\x80", "\xed\xbf\xbf", // the halves of a pair
        "\xf0\x80\x80\x80", "\xf0\x8f\xbf\xbf", // below U+10000 in four
        "\xf4\x90\x80\x80", // U+110000
        "\xf5\x80\x80\x80", "\xf8\x88\x80\x80\x80", "\xfe", "\xff", // bytes UTF-8 has none of
        "\xc2\x41", "\xe2\x82\x41", "\xf0\x9f\x98\x41", // cut short by a letter
        "\xc2\xc2", "\xe2\x82\xe2", // and by another beginning
    };
    for (bad) |bytes| {
        var state: libc.mbstate_t = .{};
        var refused = false;
        for (bytes) |byte| {
            const step = feed(&state, byte);
            if (step == .invalid) {
                refused = true;
                try testing.expectEqual(@as(u32, 0), state.state);
                break;
            }
            try testing.expect(step == .more);
        }
        try testing.expect(refused);
    }
}
