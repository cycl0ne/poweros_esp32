// SPDX-License-Identifier: MIT
//! Host tests of `wchar/` and `wctype/`, through the jump table:
//! UTF-8 read and written - what is refused, and a character that comes
//! in pieces -, wide strings, numbers read from them, wide characters
//! on streams, and what unicode.library says a character is.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const host = @import("host_rom");
const rig_zig = @import("rig.zig");
const Rig = rig_zig.Rig;
const LibCBase = rig_zig.LibCBase;

const testing = std.testing;
const W = libc.wchar_t;
const minus1: usize = std.math.maxInt(usize);
const minus2: usize = std.math.maxInt(usize) - 1;

fn hostSys() *sdk.interface.exec.ExecBase {
    return host.exec.SysBase.iface();
}

/// A wide string of a literal.
fn L(comptime text: []const u8) *const [std.unicode.utf8CountCodepoints(text) catch unreachable:0]W {
    const made = comptime made: {
        const count = std.unicode.utf8CountCodepoints(text) catch unreachable;
        var out: [count:0]W = undefined;
        var it = std.unicode.Utf8View.initComptime(text).iterator();
        var at: usize = 0;
        while (it.nextCodepoint()) |character| : (at += 1) out[at] = character;
        out[count] = 0;
        break :made out;
    };
    return &made;
}

fn wide(text: [*:0]const W) []const W {
    return std.mem.span(text);
}

fn takeErrno(lb: *LibCBase) c_int {
    const code = lb.libc_errno().*;
    lb.libc_errno().* = 0;
    return code;
}

fn putFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
    const written = rig.dl.Write(file, bytes.ptr, @intCast(bytes.len));
    try testing.expect(rig.dl.Close(file));
    try testing.expectEqual(@as(isize, @intCast(bytes.len)), written);
}

fn expectFile(rig: *Rig, name: [*:0]const u8, want: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    var buffer: [1024]u8 = undefined;
    const count = rig.dl.Read(file, &buffer, buffer.len);
    try testing.expect(rig.dl.Close(file));
    try testing.expect(count >= 0);
    try testing.expectEqualSlices(u8, want, buffer[0..@intCast(count)]);
}

/// What UTF-8 has no character for, each with the bytes in front that
/// are still good.
const bad = [_]struct { bytes: []const u8, good: usize }{
    .{ .bytes = "\x80", .good = 0 }, // a byte that goes on, with nothing begun
    .{ .bytes = "\xbf", .good = 0 },
    .{ .bytes = "\xc0\x80", .good = 0 }, // U+0000 in two bytes
    .{ .bytes = "\xc1\xbf", .good = 0 }, // U+007F in two
    .{ .bytes = "\xe0\x80\x80", .good = 1 }, // U+0000 in three
    .{ .bytes = "\xe0\x9f\xbf", .good = 1 }, // U+07FF in three
    .{ .bytes = "\xf0\x80\x80\x80", .good = 1 }, // U+0000 in four
    .{ .bytes = "\xf0\x8f\xbf\xbf", .good = 1 }, // U+FFFF in four
    .{ .bytes = "\xed\xa0\x80", .good = 1 }, // U+D800, the first half of a pair
    .{ .bytes = "\xed\xbf\xbf", .good = 1 }, // U+DFFF, the last
    .{ .bytes = "\xf4\x90\x80\x80", .good = 1 }, // U+110000
    .{ .bytes = "\xf5\x80\x80\x80", .good = 0 }, // past everything
    .{ .bytes = "\xf8\x88\x80\x80\x80", .good = 0 }, // five bytes
    .{ .bytes = "\xfc\x84\x80\x80\x80\x80", .good = 0 }, // six
    .{ .bytes = "\xfe", .good = 0 },
    .{ .bytes = "\xff", .good = 0 },
    .{ .bytes = "\xc3\x28", .good = 1 }, // cut short by a bracket
    .{ .bytes = "\xe2\x82\x28", .good = 2 },
    .{ .bytes = "\xf0\x9f\x98\x28", .good = 3 },
    .{ .bytes = "\xc3\xc3\xa9", .good = 1 }, // and by another beginning
};

test "libc: mblen, mbtowc and wctomb read and write one character of UTF-8, and refuse what is none" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // UTF-8 has no shift states.
    try testing.expectEqual(@as(c_int, 0), lb.mblen(null, 0));
    try testing.expectEqual(@as(c_int, 0), lb.mbtowc(null, null, 0));
    try testing.expectEqual(@as(c_int, 0), lb.wctomb(null, 'x'));

    const good = [_]struct { bytes: []const u8, character: W }{
        .{ .bytes = "A", .character = 'A' },
        .{ .bytes = "\x7f", .character = 0x7F },
        .{ .bytes = "\xc2\x80", .character = 0x80 },
        .{ .bytes = "\xc3\xa9", .character = 0xE9 },
        .{ .bytes = "\xdf\xbf", .character = 0x7FF },
        .{ .bytes = "\xe0\xa0\x80", .character = 0x800 },
        .{ .bytes = "\xe2\x82\xac", .character = 0x20AC },
        .{ .bytes = "\xed\x9f\xbf", .character = 0xD7FF },
        .{ .bytes = "\xee\x80\x80", .character = 0xE000 },
        .{ .bytes = "\xef\xbf\xbf", .character = 0xFFFF },
        .{ .bytes = "\xf0\x90\x80\x80", .character = 0x10000 },
        .{ .bytes = "\xf0\x9f\x98\x80", .character = 0x1F600 },
        .{ .bytes = "\xf4\x8f\xbf\xbf", .character = 0x10FFFF },
    };
    for (good) |one| {
        const length: c_int = @intCast(one.bytes.len);
        var character: W = 0xFFFF_FFFF;
        // More bytes may follow; exactly its own are enough.
        var padded: [8]u8 = @splat('z');
        @memcpy(padded[0..one.bytes.len], one.bytes);
        try testing.expectEqual(length, lb.mbtowc(&character, &padded, padded.len));
        try testing.expectEqual(one.character, character);
        try testing.expectEqual(length, lb.mbtowc(null, &padded, one.bytes.len));
        try testing.expectEqual(length, lb.mblen(&padded, libc.MB_LEN_MAX));
        // One byte fewer is no character.
        _ = takeErrno(lb);
        character = 7;
        try testing.expectEqual(@as(c_int, -1), lb.mbtowc(&character, &padded, one.bytes.len - 1));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqual(@as(W, 7), character);
        try testing.expectEqual(@as(c_int, -1), lb.mblen(&padded, one.bytes.len - 1));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        // And written, it is those bytes again.
        var out: [8]u8 = @splat('#');
        try testing.expectEqual(length, lb.wctomb(&out, one.character));
        try testing.expectEqualSlices(u8, one.bytes, out[0..one.bytes.len]);
        try testing.expectEqual(@as(u8, '#'), out[one.bytes.len]);
    }
    // The NUL character is one, of no length for the reading calls.
    var character: W = 9;
    try testing.expectEqual(@as(c_int, 0), lb.mbtowc(&character, "", 1));
    try testing.expectEqual(@as(W, 0), character);
    try testing.expectEqual(@as(c_int, 0), lb.mblen("\x00abc", 4));
    var out: [4]u8 = @splat('#');
    try testing.expectEqual(@as(c_int, 1), lb.wctomb(&out, 0));
    try testing.expectEqualSlices(u8, "\x00#", out[0..2]);

    for (bad) |one| {
        var padded: [8]u8 = @splat(0x80);
        @memcpy(padded[0..one.bytes.len], one.bytes);
        character = 7;
        _ = takeErrno(lb);
        try testing.expectEqual(@as(c_int, -1), lb.mbtowc(&character, &padded, padded.len));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqual(@as(W, 7), character);
        try testing.expectEqual(@as(c_int, -1), lb.mblen(&padded, padded.len));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    }
    // A failed call leaves nothing behind: the next begins a character.
    try testing.expectEqual(@as(c_int, -1), lb.mblen("\xe2\x82", 2));
    try testing.expectEqual(@as(c_int, -1), lb.mblen("\xac", 1));
    try testing.expectEqual(@as(c_int, 1), lb.mblen("a", 1));
    _ = takeErrno(lb);

    for ([_]W{ 0xD800, 0xDBFF, 0xDC00, 0xDFFF, 0x110000, 0x7FFF_FFFF, 0xFFFF_FFFF }) |number| {
        out = @splat('#');
        try testing.expectEqual(@as(c_int, -1), lb.wctomb(&out, number));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqualSlices(u8, "####", &out);
        try testing.expectEqual(minus1, lb.wcrtomb(&out, number, null));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqualSlices(u8, "####", &out);
    }
    try rig.deinit();
}

test "libc: mbrtowc and mbrlen go on with a character that comes in pieces" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var state: libc.mbstate_t = .{};
    var character: W = 7;
    try testing.expect(lb.mbsinit(null) != 0);
    try testing.expect(lb.mbsinit(&state) != 0);

    // The euro sign, a byte at a time.
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\xe2", 1, &state));
    try testing.expectEqual(@as(c_int, 0), lb.mbsinit(&state));
    try testing.expectEqual(@as(W, 7), character);
    // No bytes are a character's beginning too.
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\x82", 0, &state));
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\x82", 1, &state));
    try testing.expectEqual(@as(c_int, 0), lb.mbsinit(&state));
    try testing.expectEqual(@as(usize, 1), lb.mbrtowc(&character, "\xacxyz", 4, &state));
    try testing.expectEqual(@as(W, 0x20AC), character);
    try testing.expect(lb.mbsinit(&state) != 0);

    // The largest character, two bytes and two: the answer counts the
    // bytes of this call alone.
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\xf4\x8f", 2, &state));
    try testing.expectEqual(@as(usize, 2), lb.mbrtowc(&character, "\xbf\xbf", 2, &state));
    try testing.expectEqual(@as(W, 0x10FFFF), character);
    // Three and one.
    try testing.expectEqual(minus2, lb.mbrlen("\xf0\x9f\x98", 3, &state));
    try testing.expectEqual(@as(usize, 1), lb.mbrlen("\x80", 1, &state));
    // Whole in one call.
    try testing.expectEqual(@as(usize, 4), lb.mbrtowc(&character, "\xf0\x9f\x98\x80!", 5, &state));
    try testing.expectEqual(@as(W, 0x1F600), character);
    try testing.expectEqual(@as(usize, 1), lb.mbrtowc(&character, "!", 5, &state));
    try testing.expectEqual(@as(W, '!'), character);
    // The NUL character: 0, and stored.
    try testing.expectEqual(@as(usize, 0), lb.mbrtowc(&character, "", 1, &state));
    try testing.expectEqual(@as(W, 0), character);
    try testing.expectEqual(@as(usize, 0), lb.mbrlen("", 1, &state));

    // A byte that cannot go on: the error is that byte's, the state is
    // the one between two characters, and nothing is stored.
    character = 7;
    _ = takeErrno(lb);
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\xe2\x82", 2, &state));
    try testing.expectEqual(minus1, lb.mbrtowc(&character, "A", 1, &state));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expect(lb.mbsinit(&state) != 0);
    try testing.expectEqual(@as(W, 7), character);
    try testing.expectEqual(@as(usize, 1), lb.mbrtowc(&character, "A", 1, &state));
    // A NUL inside a character is such a byte; so is the empty string a
    // null text stands for.
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\xc3", 1, &state));
    try testing.expectEqual(minus1, lb.mbrtowc(&character, null, 0, &state));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    // Between two characters a null text is the NUL character.
    character = 7;
    try testing.expectEqual(@as(usize, 0), lb.mbrtowc(&character, null, 0, &state));
    try testing.expectEqual(@as(W, 7), character);

    for (bad) |one| {
        state = .{};
        var padded: [8]u8 = @splat(0x80);
        @memcpy(padded[0..one.bytes.len], one.bytes);
        try testing.expectEqual(minus1, lb.mbrtowc(&character, &padded, padded.len, &state));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqual(minus1, lb.mbrlen(&padded, padded.len, &state));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        // Up to the byte that breaks it, it is a beginning.
        if (one.good != 0) try testing.expectEqual(minus2, lb.mbrtowc(&character, &padded, one.good, &state));
    }

    // Without a state each of the two calls has one of its own, in the
    // opener's base.
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\xe2", 1, null));
    try testing.expectEqual(minus2, lb.mbrlen("\xf0\x9f", 2, null));
    try testing.expectEqual(@as(usize, 2), lb.mbrtowc(&character, "\x82\xac", 2, null));
    try testing.expectEqual(@as(W, 0x20AC), character);
    try testing.expectEqual(@as(usize, 2), lb.mbrlen("\x98\x80", 2, null));
    // Another opener's are its own.
    const other = try rig.open();
    try testing.expectEqual(minus2, lb.mbrtowc(&character, "\xe2", 1, null));
    try testing.expectEqual(@as(usize, 1), other.mbrtowc(&character, "a", 1, null));
    try testing.expectEqual(@as(usize, 2), lb.mbrtowc(&character, "\x82\xac", 2, null));
    hostSys().CloseLibrary(other.lib());

    // wcrtomb: the bytes, a state put back, and 1 for no buffer.
    var out: [4]u8 = @splat('#');
    state = .{ .state = 0x302, .value = 5 };
    try testing.expectEqual(@as(usize, 3), lb.wcrtomb(&out, 0x20AC, &state));
    try testing.expectEqualSlices(u8, "\xe2\x82\xac#", &out);
    try testing.expect(lb.mbsinit(&state) != 0);
    try testing.expectEqual(@as(usize, 1), lb.wcrtomb(null, 0x1F600, &state));
    try testing.expectEqual(@as(usize, 1), lb.wcrtomb(&out, 0, null));
    try testing.expectEqual(@as(u8, 0), out[0]);
    try testing.expectEqual(@as(usize, 4), lb.wcrtomb(&out, 0x10FFFF, null));
    try testing.expectEqualSlices(u8, "\xf4\x8f\xbf\xbf", &out);

    // A single byte is a character only in ASCII.
    try testing.expectEqual(@as(libc.wint_t, 'a'), lb.btowc('a'));
    try testing.expectEqual(@as(libc.wint_t, 0), lb.btowc(0));
    try testing.expectEqual(@as(libc.wint_t, 0x7F), lb.btowc(0x7F));
    try testing.expectEqual(libc.WEOF, lb.btowc(0x80));
    try testing.expectEqual(libc.WEOF, lb.btowc(0xE9));
    try testing.expectEqual(libc.WEOF, lb.btowc(0xFF));
    try testing.expectEqual(libc.WEOF, lb.btowc(libc.EOF));
    try testing.expectEqual(@as(c_int, 'a'), lb.wctob('a'));
    try testing.expectEqual(@as(c_int, 0x7F), lb.wctob(0x7F));
    try testing.expectEqual(libc.EOF, lb.wctob(0x80));
    try testing.expectEqual(libc.EOF, lb.wctob(0xE9));
    try testing.expectEqual(libc.EOF, lb.wctob(0x20AC));
    try testing.expectEqual(libc.EOF, lb.wctob(libc.WEOF));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try rig.deinit();
}

test "libc: whole strings between bytes and wide characters, counted, cut and gone on with" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const text = "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z"; // a é € U+1F600 z
    const characters = L("a\u{e9}\u{20ac}\u{1F600}z");
    var out: [8]W = @splat(0xAAAA);

    try testing.expectEqual(@as(usize, 5), lb.mbstowcs(null, text, 0));
    try testing.expectEqual(@as(usize, 5), lb.mbstowcs(&out, text, out.len));
    try testing.expectEqualSlices(W, characters[0..6], out[0..6]);
    try testing.expectEqual(@as(W, 0xAAAA), out[6]);
    // Just room for the characters: no NUL. Fewer: cut.
    out = @splat(0xAAAA);
    try testing.expectEqual(@as(usize, 5), lb.mbstowcs(&out, text, 5));
    try testing.expectEqual(@as(W, 0xAAAA), out[5]);
    out = @splat(0xAAAA);
    try testing.expectEqual(@as(usize, 2), lb.mbstowcs(&out, text, 2));
    try testing.expectEqualSlices(W, &.{ 'a', 0xE9, 0xAAAA }, out[0..3]);
    try testing.expectEqual(@as(usize, 0), lb.mbstowcs(&out, text, 0));
    try testing.expectEqual(@as(usize, 0), lb.mbstowcs(&out, "", 4));
    try testing.expectEqual(@as(W, 0), out[0]);
    // Bytes that are no character.
    _ = takeErrno(lb);
    out = @splat(0xAAAA);
    try testing.expectEqual(minus1, lb.mbstowcs(&out, "ab\xc0\x80c", out.len));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expectEqualSlices(W, &.{ 'a', 'b', 0xAAAA }, out[0..3]);
    try testing.expectEqual(minus1, lb.mbstowcs(null, "ab\xed\xa0\x80", 0));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    // A string that ends inside a character.
    try testing.expectEqual(minus1, lb.mbstowcs(null, "ab\xe2\x82", 0));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));

    var bytes: [16]u8 = @splat('#');
    try testing.expectEqual(@as(usize, 11), lb.wcstombs(null, characters, 0));
    try testing.expectEqual(@as(usize, 11), lb.wcstombs(&bytes, characters, bytes.len));
    try testing.expectEqualSlices(u8, text ++ "\x00#", bytes[0..13]);
    // No character is written in part: the euro sign wants three bytes.
    for ([_]struct { count: usize, stored: usize }{
        .{ .count = 0, .stored = 0 },   .{ .count = 1, .stored = 1 },   .{ .count = 2, .stored = 1 },
        .{ .count = 3, .stored = 3 },   .{ .count = 4, .stored = 3 },   .{ .count = 5, .stored = 3 },
        .{ .count = 6, .stored = 6 },   .{ .count = 9, .stored = 6 },   .{ .count = 10, .stored = 10 },
        .{ .count = 11, .stored = 11 }, .{ .count = 12, .stored = 11 },
    }) |one| {
        bytes = @splat('#');
        try testing.expectEqual(one.stored, lb.wcstombs(&bytes, characters, one.count));
        try testing.expectEqualSlices(u8, text[0..one.stored], bytes[0..one.stored]);
        // The NUL only where there is room for it.
        try testing.expectEqual(@as(u8, if (one.count == 12) 0 else '#'), bytes[one.stored]);
    }
    const broken = [_:0]W{ 'o', 'k', 0xD800, 'x' };
    bytes = @splat('#');
    try testing.expectEqual(minus1, lb.wcstombs(&bytes, &broken, bytes.len));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expectEqualSlices(u8, "ok#", bytes[0..3]);
    try testing.expectEqual(minus1, lb.wcstombs(null, &broken, 0));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));

    // mbsrtowcs: a buffer at a time, `from` saying where to go on.
    var from: ?[*:0]const u8 = text;
    var state: libc.mbstate_t = .{};
    out = @splat(0xAAAA);
    try testing.expectEqual(@as(usize, 5), lb.mbsrtowcs(null, &from, 0, &state));
    try testing.expectEqual(@as(?[*:0]const u8, text), from);
    try testing.expectEqual(@as(usize, 2), lb.mbsrtowcs(&out, &from, 2, &state));
    try testing.expectEqual(@intFromPtr(text) + 3, @intFromPtr(from.?));
    try testing.expectEqual(@as(usize, 2), lb.mbsrtowcs(out[2..].ptr, &from, 2, &state));
    try testing.expectEqual(@intFromPtr(text) + 10, @intFromPtr(from.?));
    try testing.expectEqual(@as(usize, 1), lb.mbsrtowcs(out[4..].ptr, &from, 4, &state));
    try testing.expect(from == null);
    try testing.expectEqualSlices(W, characters[0..6], out[0..6]);
    try testing.expect(lb.mbsinit(&state) != 0);
    // At bytes that are no character `from` points at them.
    const faulty: [*:0]const u8 = "ab\xf4\x90\x80\x80";
    from = faulty;
    out = @splat(0xAAAA);
    try testing.expectEqual(minus1, lb.mbsrtowcs(&out, &from, out.len, &state));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expectEqual(@intFromPtr(faulty) + 2, @intFromPtr(from.?));
    try testing.expectEqualSlices(W, &.{ 'a', 'b', 0xAAAA }, out[0..3]);
    // A state that holds a character's beginning is gone on from.
    state = .{};
    var one_character: W = 0;
    try testing.expectEqual(minus2, lb.mbrtowc(&one_character, "\xe2\x82", 2, &state));
    from = "\xac!";
    try testing.expectEqual(@as(usize, 2), lb.mbsrtowcs(&out, &from, out.len, &state));
    try testing.expectEqualSlices(W, &.{ 0x20AC, '!', 0 }, out[0..3]);
    // Without a state the call has its own.
    from = "plain";
    try testing.expectEqual(@as(usize, 5), lb.mbsrtowcs(&out, &from, out.len, null));
    try testing.expect(from == null);

    // wcsrtombs likewise.
    var wide_from: ?[*:0]const W = characters;
    bytes = @splat('#');
    try testing.expectEqual(@as(usize, 11), lb.wcsrtombs(null, &wide_from, 0, null));
    try testing.expectEqual(@as(?[*:0]const W, @as([*:0]const W, characters)), wide_from);
    try testing.expectEqual(@as(usize, 3), lb.wcsrtombs(&bytes, &wide_from, 5, &state));
    try testing.expectEqual(@intFromPtr(@as([*:0]const W, characters)) + 2 * @sizeOf(W), @intFromPtr(wide_from.?));
    try testing.expectEqual(@as(usize, 8), lb.wcsrtombs(bytes[3..].ptr, &wide_from, 13, &state));
    try testing.expect(wide_from == null);
    try testing.expectEqualSlices(u8, text ++ "\x00#", bytes[0..13]);
    wide_from = &broken;
    bytes = @splat('#');
    try testing.expectEqual(minus1, lb.wcsrtombs(&bytes, &wide_from, bytes.len, null));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expectEqual(@intFromPtr(&broken) + 2 * @sizeOf(W), @intFromPtr(wide_from.?));
    try rig.deinit();
}

test "libc: wide strings are compared, searched, copied and cut as strings of bytes are" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const hello = L("h\u{e9}llo, w\u{f6}rld");
    try testing.expectEqual(@as(usize, 12), lb.wcslen(hello));
    try testing.expectEqual(@as(usize, 0), lb.wcslen(L("")));

    var buffer: [24]W = @splat(0xAAAA);
    try testing.expectEqual(@as([*:0]W, @ptrCast(&buffer)), lb.wcscpy(&buffer, hello));
    try testing.expectEqualSlices(W, hello[0..13], buffer[0..13]);
    try testing.expectEqual(@as(W, 0xAAAA), buffer[13]);
    try testing.expectEqual(@as([*:0]W, @ptrCast(&buffer)), lb.wcscat(@ptrCast(&buffer), L("!?")));
    try testing.expectEqualSlices(W, L("h\u{e9}llo, w\u{f6}rld!?")[0..15], buffer[0..15]);
    try testing.expectEqual(@as([*:0]W, @ptrCast(&buffer)), lb.wcsncat(@ptrCast(&buffer), L("12345"), 2));
    try testing.expectEqualSlices(W, L("!?12")[0..5], buffer[12..17]);
    _ = lb.wcsncat(@ptrCast(&buffer), L("ab"), 9);
    try testing.expectEqualSlices(W, L("12ab")[0..5], buffer[14..19]);
    try testing.expectEqual(@as(W, 0xAAAA), buffer[19]);
    // wcsncpy: cut without a NUL, or filled up with them.
    buffer = @splat(0xAAAA);
    try testing.expectEqual(@as([*]W, &buffer), lb.wcsncpy(&buffer, hello, 5));
    try testing.expectEqualSlices(W, L("h\u{e9}llo")[0..5], buffer[0..5]);
    try testing.expectEqual(@as(W, 0xAAAA), buffer[5]);
    _ = lb.wcsncpy(&buffer, L("ab"), 6);
    try testing.expectEqualSlices(W, &.{ 'a', 'b', 0, 0, 0, 0, 0xAAAA }, buffer[0..7]);

    // The order is the code points', all 32 bits of them unsigned.
    try testing.expectEqual(@as(c_int, 0), lb.wcscmp(L("same"), L("same")));
    try testing.expect(lb.wcscmp(L("abc"), L("abd")) < 0);
    try testing.expect(lb.wcscmp(L("abd"), L("abc")) > 0);
    try testing.expect(lb.wcscmp(L("ab"), L("abc")) < 0);
    try testing.expect(lb.wcscmp(L("z"), L("\u{e9}")) < 0);
    try testing.expect(lb.wcscmp(L("\u{ffff}"), L("\u{10000}")) < 0);
    const high = [_:0]W{0x8000_0000};
    try testing.expect(lb.wcscmp(&high, L("a")) > 0);
    try testing.expect(lb.wmemcmp(&high, L("a"), 1) > 0);
    try testing.expectEqual(@as(c_int, 0), lb.wcsncmp(L("abcX"), L("abcY"), 3));
    try testing.expect(lb.wcsncmp(L("abcX"), L("abcY"), 4) < 0);
    try testing.expectEqual(@as(c_int, 0), lb.wcsncmp(L("ab"), L("ab"), 9));
    try testing.expectEqual(@as(c_int, 0), lb.wcsncmp(L("a"), L("b"), 0));
    try testing.expect(lb.wcsncmp(L("ab"), L("a"), 9) > 0);
    // wcsxfrm: the string itself, and its length whatever the room.
    buffer = @splat(0xAAAA);
    try testing.expectEqual(@as(usize, 12), lb.wcsxfrm(&buffer, hello, buffer.len));
    try testing.expectEqualSlices(W, hello[0..13], buffer[0..13]);
    try testing.expectEqual(@as(usize, 12), lb.wcsxfrm(null, hello, 0));
    buffer = @splat(0xAAAA);
    try testing.expectEqual(@as(usize, 12), lb.wcsxfrm(&buffer, hello, 4));
    try testing.expectEqualSlices(W, &.{ 'h', 0xE9, 'l', 0, 0xAAAA }, buffer[0..5]);

    // Searching.
    const base: [*:0]const W = hello;
    try testing.expectEqual(@as(?[*:0]W, @constCast(base + 2)), lb.wcschr(hello, 'l'));
    try testing.expectEqual(@as(?[*:0]W, @constCast(base + 10)), lb.wcsrchr(hello, 'l'));
    try testing.expectEqual(@as(?[*:0]W, @constCast(base + 8)), lb.wcschr(hello, 0xF6));
    try testing.expect(lb.wcschr(hello, 'x') == null);
    try testing.expect(lb.wcsrchr(hello, 'x') == null);
    try testing.expectEqual(@as(?[*:0]W, @constCast(base + 12)), lb.wcschr(hello, 0));
    try testing.expectEqual(@as(?[*:0]W, @constCast(base + 12)), lb.wcsrchr(hello, 0));
    try testing.expectEqual(@as(?[*:0]W, @constCast(base + 7)), lb.wcsstr(hello, L("w\u{f6}r")));
    try testing.expectEqual(@as(?[*:0]W, @constCast(base)), lb.wcsstr(hello, L("")));
    try testing.expect(lb.wcsstr(hello, L("world")) == null);
    try testing.expect(lb.wcsstr(hello, L("rldx")) == null);
    try testing.expect(lb.wcsstr(L("ab"), L("abc")) == null);
    const repeats = L("aaaaab");
    try testing.expectEqual(@as(?[*:0]W, @constCast(@as([*:0]const W, repeats) + 3)), lb.wcsstr(repeats, L("aab")));
    try testing.expectEqual(@as(usize, 2), lb.wcsspn(hello, L("\u{e9}h")));
    try testing.expectEqual(@as(usize, 0), lb.wcsspn(hello, L("")));
    try testing.expectEqual(@as(usize, 12), lb.wcsspn(hello, hello));
    try testing.expectEqual(@as(usize, 5), lb.wcscspn(hello, L(" ,")));
    try testing.expectEqual(@as(usize, 12), lb.wcscspn(hello, L("xyz")));
    try testing.expectEqual(@as(usize, 12), lb.wcscspn(hello, L("")));
    try testing.expectEqual(@as(?[*:0]W, @constCast(base + 5)), lb.wcspbrk(hello, L(" ,")));
    try testing.expect(lb.wcspbrk(hello, L("xyz")) == null);

    // Blocks: a NUL ends nothing.
    const block = [_]W{ 1, 0, 0x10FFFF, 0, 5 };
    try testing.expectEqual(@as(?[*]W, @constCast(block[2..].ptr)), lb.wmemchr(&block, 0x10FFFF, block.len));
    try testing.expectEqual(@as(?[*]W, @constCast(block[4..].ptr)), lb.wmemchr(&block, 5, block.len));
    try testing.expect(lb.wmemchr(&block, 5, 4) == null);
    try testing.expect(lb.wmemchr(null, 5, 0) == null);
    const other = [_]W{ 1, 0, 0x10FFFF, 0, 6 };
    try testing.expectEqual(@as(c_int, 0), lb.wmemcmp(&block, &other, 4));
    try testing.expect(lb.wmemcmp(&block, &other, 5) < 0);
    try testing.expect(lb.wmemcmp(&other, &block, 5) > 0);
    try testing.expectEqual(@as(c_int, 0), lb.wmemcmp(null, null, 0));
    var copy: [8]W = @splat(0xAAAA);
    try testing.expectEqual(@as(?[*]W, &copy), lb.wmemcpy(&copy, &block, block.len));
    try testing.expectEqualSlices(W, &block, copy[0..5]);
    try testing.expectEqual(@as(W, 0xAAAA), copy[5]);
    try testing.expect(lb.wmemcpy(null, null, 0) == null);
    // Overlapping, to either side.
    copy = .{ 1, 2, 3, 4, 5, 6, 7, 8 };
    try testing.expectEqual(@as(?[*]W, copy[2..].ptr), lb.wmemmove(copy[2..].ptr, &copy, 5));
    try testing.expectEqualSlices(W, &.{ 1, 2, 1, 2, 3, 4, 5, 8 }, &copy);
    copy = .{ 1, 2, 3, 4, 5, 6, 7, 8 };
    _ = lb.wmemmove(&copy, copy[2..].ptr, 5);
    try testing.expectEqualSlices(W, &.{ 3, 4, 5, 6, 7, 6, 7, 8 }, &copy);
    try testing.expectEqual(@as(?[*]W, copy[1..].ptr), lb.wmemset(copy[1..].ptr, 0x1F600, 3));
    try testing.expectEqualSlices(W, &.{ 3, 0x1F600, 0x1F600, 0x1F600, 7 }, copy[0..5]);
    try testing.expect(lb.wmemset(null, 1, 0) == null);

    // wcstok: the tokens of a string that is written into.
    var line: [32]W = undefined;
    _ = lb.wcscpy(&line, L("  one,two ,, thr\u{e9}e  "));
    var place: ?[*:0]W = null;
    try testing.expectEqualSlices(W, L("one"), wide(lb.wcstok(@ptrCast(&line), L(" ,"), &place).?));
    try testing.expectEqualSlices(W, L("two"), wide(lb.wcstok(null, L(" ,"), &place).?));
    // Other separators for the next.
    try testing.expectEqualSlices(W, L(",, thr"), wide(lb.wcstok(null, L("\u{e9}"), &place).?));
    try testing.expectEqualSlices(W, L("e"), wide(lb.wcstok(null, L(" "), &place).?));
    try testing.expect(lb.wcstok(null, L(" "), &place) == null);
    try testing.expect(lb.wcstok(null, L(" "), &place) == null);
    _ = lb.wcscpy(&line, L(",,,"));
    try testing.expect(lb.wcstok(@ptrCast(&line), L(","), &place) == null);
    try rig.deinit();
}

test "libc: numbers are read from wide strings as from strings of bytes" {
    // (dos's own tests stand on unicode.library, so the rig's exec has it.)
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var end: ?[*:0]W = null;

    const plain = L("  \t-123abc");
    try testing.expectEqual(@as(c_long, -123), lb.wcstol(plain, &end, 10));
    try testing.expectEqual(@intFromPtr(@as([*:0]const W, plain)) + 7 * @sizeOf(W), @intFromPtr(end.?));
    try testing.expectEqual(@as(c_long, -123), lb.wcstol(plain, null, 10));
    try testing.expectEqual(@as(c_long, 0x1F), lb.wcstol(L("0x1F"), &end, 0));
    try testing.expectEqual(@as(W, 0), end.?[0]);
    try testing.expectEqual(@as(c_long, 8), lb.wcstol(L("010"), null, 0));
    try testing.expectEqual(@as(c_long, 35), lb.wcstol(L("z!"), &end, 36));
    try testing.expectEqual(@as(W, '!'), end.?[0]);
    // "0x" without a digit is the 0.
    const hollow = L("0xg");
    try testing.expectEqual(@as(c_long, 0), lb.wcstol(hollow, &end, 16));
    try testing.expectEqual(@intFromPtr(@as([*:0]const W, hollow)) + @sizeOf(W), @intFromPtr(end.?));
    // White space of Unicode's in front is passed over; a digit of
    // another script is no digit, and nothing is read.
    try testing.expectEqual(@as(c_long, 42), lb.wcstol(L("\u{2003}\u{3000} 42\u{663}"), &end, 10));
    try testing.expectEqual(@as(W, 0x663), end.?[0]);
    const arabic = L(" \u{663}\u{664}");
    try testing.expectEqual(@as(c_long, 0), lb.wcstol(arabic, &end, 10));
    try testing.expectEqual(@as(?[*:0]W, @constCast(@as([*:0]const W, arabic))), end);
    const full_width = L("\u{ff11}\u{ff12}");
    try testing.expectEqual(@as(c_ulong, 0), lb.wcstoul(full_width, &end, 10));
    try testing.expectEqual(@as(?[*:0]W, @constCast(@as([*:0]const W, full_width))), end);
    const nothing = L("   ");
    try testing.expectEqual(@as(c_long, 0), lb.wcstol(nothing, &end, 10));
    try testing.expectEqual(@as(?[*:0]W, @constCast(@as([*:0]const W, nothing))), end);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));

    // The limits, and what lies past them.
    try testing.expectEqual(@as(c_long, std.math.maxInt(c_long)), lb.wcstol(L("9223372036854775807"), null, 10));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expectEqual(@as(c_long, std.math.minInt(c_long)), lb.wcstol(L("-9223372036854775808"), null, 10));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expectEqual(@as(c_long, std.math.maxInt(c_long)), lb.wcstol(L("9223372036854775808"), &end, 10));
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    try testing.expectEqual(@as(W, 0), end.?[0]);
    try testing.expectEqual(@as(c_ulong, std.math.maxInt(c_ulong)), lb.wcstoul(L("18446744073709551615"), null, 10));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expectEqual(@as(c_ulong, std.math.maxInt(c_ulong)), lb.wcstoul(L("18446744073709551616"), null, 10));
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    try testing.expectEqual(@as(c_ulong, std.math.maxInt(c_ulong)), lb.wcstoul(L("-1"), null, 10));
    try testing.expectEqual(@as(c_long, 0), lb.wcstol(plain, &end, 1));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(?[*:0]W, @constCast(@as([*:0]const W, plain))), end);

    // A number longer than the copy's own room: 150 zeros and a 7, and
    // 150 nines.
    var long: [160:0]W = undefined;
    @memset(long[0..150], '0');
    long[150] = '7';
    long[151] = ';';
    long[152] = 0;
    try testing.expectEqual(@as(c_long, 7), lb.wcstol(&long, &end, 10));
    try testing.expectEqual(@intFromPtr(&long) + 151 * @sizeOf(W), @intFromPtr(end.?));
    @memset(long[0..150], '9');
    try testing.expectEqual(@as(c_long, std.math.maxInt(c_long)), lb.wcstol(&long, &end, 10));
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    try testing.expectEqual(@intFromPtr(&long) + 151 * @sizeOf(W), @intFromPtr(end.?));
    // The same digits are a double well within range.
    try testing.expectEqual(@as(f64, 1e151), lb.wcstod(&long, &end));
    try testing.expectEqual(@as(W, ';'), end.?[0]);

    const pi = L(" 3.14159xyz");
    try testing.expectEqual(@as(f64, 3.14159), lb.wcstod(pi, &end));
    try testing.expectEqual(@intFromPtr(@as([*:0]const W, pi)) + 8 * @sizeOf(W), @intFromPtr(end.?));
    try testing.expectEqual(@as(f64, 0.25), lb.wcstod(L("0x1p-2"), null));
    try testing.expectEqual(@as(f64, -1.5e10), lb.wcstod(L("-1.5E+10"), null));
    try testing.expectEqual(@as(f64, 1), lb.wcstod(L("1e"), &end));
    try testing.expectEqual(@as(W, 'e'), end.?[0]);
    try testing.expect(std.math.isPositiveInf(lb.wcstod(L("infinity!"), &end)));
    try testing.expectEqual(@as(W, '!'), end.?[0]);
    try testing.expect(std.math.isNegativeInf(lb.wcstod(L("-INF"), null)));
    try testing.expect(std.math.isNan(lb.wcstod(L("nan(a_1)x"), &end)));
    try testing.expectEqual(@as(W, 'x'), end.?[0]);
    // The correctly rounded double: the one nearest 0.1, and a tie.
    try testing.expectEqual(@as(u64, 0x3FB999999999999A), @as(u64, @bitCast(lb.wcstod(L("0.1"), null))));
    try testing.expectEqual(@as(f64, 9007199254740992.0), lb.wcstod(L("9007199254740993"), null));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expect(std.math.isPositiveInf(lb.wcstod(L("1e999"), null)));
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    const none = L("  .e5");
    try testing.expectEqual(@as(f64, 0), lb.wcstod(none, &end));
    try testing.expectEqual(@as(?[*:0]W, @constCast(@as([*:0]const W, none))), end);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));

    try testing.expectEqual(@as(f32, 0.1), lb.wcstof(L("0.1f"), &end));
    try testing.expectEqual(@as(W, 'f'), end.?[0]);
    try testing.expect(std.math.isPositiveInf(lb.wcstof(L("1e39"), null)));
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    try testing.expectEqual(@as(c_longdouble, 2.5), lb.wcstold(L("2.5L"), &end));
    try testing.expectEqual(@as(W, 'L'), end.?[0]);
    try rig.deinit();
}

test "libc: wide characters are written to a stream and read from it as UTF-8" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const f = lb.fopen("WORK:wide", "a+") orelse return error.NoStream;
    // A stream begins without an orientation; a wide call gives it one.
    try testing.expectEqual(@as(c_int, 0), lb.fwide(f, 0));
    try testing.expectEqual(@as(libc.wint_t, 'a'), lb.fputwc('a', f));
    try testing.expect(lb.fwide(f, 0) > 0);
    try testing.expect(lb.fwide(f, -1) > 0);
    try testing.expectEqual(@as(libc.wint_t, 0xE9), lb.fputwc(0xE9, f));
    try testing.expectEqual(@as(libc.wint_t, 0x20AC), lb.fputwc(0x20AC, f));
    try testing.expectEqual(@as(libc.wint_t, 0x1F600), lb.fputwc(0x1F600, f));
    try testing.expectEqual(@as(c_int, 0), lb.fputws(L("\n\u{4e2d}\u{6587} line\nlast"), f));
    // What is no character is not written, and marks the stream.
    _ = takeErrno(lb);
    try testing.expectEqual(libc.WEOF, lb.fputwc(0xD800, f));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expect(lb.ferror(f) != 0);
    lb.clearerr(f);
    const broken = [_:0]W{ '.', 0x110000, 'x' };
    try testing.expectEqual(@as(c_int, -1), lb.fputws(&broken, f));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expect(lb.ferror(f) != 0);
    lb.clearerr(f);
    try testing.expectEqual(@as(c_int, 0), lb.fflush(f));
    const bytes = "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80\n\xe4\xb8\xad\xe6\x96\x87 line\nlast.";
    try expectFile(&rig, "WORK:wide", bytes);

    lb.rewind(f);
    try testing.expectEqual(@as(libc.wint_t, 'a'), lb.fgetwc(f));
    try testing.expectEqual(@as(libc.wint_t, 0xE9), lb.fgetwc(f));
    // Pushed back, a character is read again - by bytes too.
    try testing.expectEqual(@as(libc.wint_t, 0xE9), lb.ungetwc(0xE9, f));
    try testing.expectEqual(@as(c_long, 1), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 0xC3), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0xA9), lb.fgetc(f));
    // Another than was read, and two of them.
    try testing.expectEqual(@as(libc.wint_t, 0x1F600), lb.ungetwc(0x1F600, f));
    try testing.expectEqual(@as(libc.wint_t, 0x10FFFF), lb.ungetwc(0x10FFFF, f));
    try testing.expectEqual(libc.WEOF, lb.ungetwc('x', f));
    try testing.expectEqual(libc.WEOF, lb.ungetwc(libc.WEOF, f));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expectEqual(libc.WEOF, lb.ungetwc(0xDC00, f));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expectEqual(@as(libc.wint_t, 0x10FFFF), lb.fgetwc(f));
    try testing.expectEqual(@as(libc.wint_t, 0x1F600), lb.fgetwc(f));
    try testing.expectEqual(@as(libc.wint_t, 0x20AC), lb.fgetwc(f));
    try testing.expectEqual(@as(libc.wint_t, 0x1F600), lb.fgetwc(f));

    var line: [16]W = @splat(0xAAAA);
    try testing.expectEqualSlices(W, L("\n"), wide(lb.fgetws(&line, line.len, f).?));
    // A buffer too short for the line takes what fits.
    try testing.expectEqualSlices(W, L("\u{4e2d}\u{6587} "), wide(lb.fgetws(&line, 4, f).?));
    try testing.expectEqualSlices(W, L("line\n"), wide(lb.fgetws(&line, line.len, f).?));
    try testing.expect(lb.fgetws(&line, 0, f) == null);
    try testing.expectEqualSlices(W, L(""), wide(lb.fgetws(&line, 1, f).?));
    // The last line has no newline; after it there is nothing.
    try testing.expectEqualSlices(W, L("last."), wide(lb.fgetws(&line, line.len, f).?));
    try testing.expect(lb.feof(f) != 0);
    try testing.expect(lb.fgetws(&line, line.len, f) == null);
    try testing.expectEqualSlices(W, L("last."), line[0..5]);
    try testing.expectEqual(libc.WEOF, lb.fgetwc(f));
    try testing.expectEqual(@as(c_int, 0), lb.ferror(f));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    // A character pushed back clears the end mark.
    try testing.expectEqual(@as(libc.wint_t, 0x4E2D), lb.ungetwc(0x4E2D, f));
    try testing.expectEqual(@as(c_int, 0), lb.feof(f));
    try testing.expectEqual(@as(libc.wint_t, 0x4E2D), lb.fgetwc(f));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));

    // Bytes that are no character: WEOF with EILSEQ and the error mark;
    // the byte that broke a character begun is read again.
    try putFile(&rig, "WORK:bad", "ok\xe2\x82Z\xff!\xc3");
    const g = lb.fopen("WORK:bad", "r") orelse return error.NoStream;
    try testing.expect(lb.fwide(g, -1) < 0);
    try testing.expect(lb.fwide(g, 1) < 0);
    try testing.expectEqual(@as(libc.wint_t, 'o'), lb.fgetwc(g));
    try testing.expect(lb.fwide(g, 0) < 0);
    try testing.expectEqual(@as(libc.wint_t, 'k'), lb.fgetwc(g));
    try testing.expectEqual(libc.WEOF, lb.fgetwc(g));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expect(lb.ferror(g) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.feof(g));
    lb.clearerr(g);
    try testing.expectEqual(@as(libc.wint_t, 'Z'), lb.fgetwc(g));
    try testing.expectEqual(libc.WEOF, lb.fgetwc(g));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    lb.clearerr(g);
    try testing.expectEqual(@as(libc.wint_t, '!'), lb.fgetwc(g));
    // The file ends inside a character.
    try testing.expectEqual(libc.WEOF, lb.fgetwc(g));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expect(lb.ferror(g) != 0);
    try testing.expect(lb.feof(g) != 0);
    // fgetws keeps what it read before such bytes, and answers null.
    lb.clearerr(g);
    lb.rewind(g);
    line = @splat(0xAAAA);
    try testing.expect(lb.fgetws(&line, line.len, g) == null);
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try testing.expectEqualSlices(W, &.{ 'o', 'k', 0, 0xAAAA }, line[0..4]);
    // freopen begins a stream without an orientation.
    try testing.expectEqual(g, lb.freopen("WORK:wide", "r", g).?);
    try testing.expectEqual(@as(c_int, 0), lb.fwide(g, 0));
    try testing.expect(lb.fwide(g, 5) > 0);
    // A stream that may not be read or written.
    try testing.expectEqual(libc.WEOF, lb.fputwc('x', g));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(g));
    const w = lb.fopen("WORK:out", "w") orelse return error.NoStream;
    try testing.expectEqual(libc.WEOF, lb.fgetwc(w));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(libc.WEOF, lb.ungetwc('x', w));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    // A long string goes out in pieces, whole.
    var long: [700:0]W = undefined;
    for (long[0..700], 0..) |*character, index| character.* = if (index % 3 == 0) 0x20AC else 'a' + @as(W, @intCast(index % 26));
    long[700] = 0;
    try testing.expectEqual(@as(c_int, 0), lb.fputws(&long, w));
    try testing.expectEqual(@as(c_long, 700 + 2 * 234), lb.ftell(w));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(w));
    try rig.deinit();
}

test "libc: getwchar and putwchar are the standard streams'" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    try putFile(&rig, "WORK:in", "\xc3\xa4b\n");
    const in = dl.Open("WORK:in", dos.MODE_OLDFILE) orelse return error.NoFile;
    const out = dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
    rig.proc.cis = in;
    rig.proc.cos = out;
    const lb = try rig.open();
    try testing.expectEqual(@as(libc.wint_t, 0xE4), lb.getwchar());
    try testing.expectEqual(@as(libc.wint_t, 'b'), lb.getwchar());
    try testing.expectEqual(@as(libc.wint_t, '\n'), lb.getwchar());
    try testing.expectEqual(libc.WEOF, lb.getwchar());
    try testing.expect(lb.feof(lb.libc_stream(0).?) != 0);
    try testing.expect(lb.fwide(lb.libc_stream(0).?, 0) > 0);
    try testing.expectEqual(@as(libc.wint_t, 0x3A9), lb.putwchar(0x3A9));
    try testing.expectEqual(@as(libc.wint_t, '\n'), lb.putwchar('\n'));
    try testing.expectEqual(libc.WEOF, lb.putwchar(0xDFFF));
    hostSys().CloseLibrary(lb.lib());
    try expectFile(&rig, "WORK:out", "\xce\xa9\n");
    rig.proc.cis = null;
    rig.proc.cos = null;
    try testing.expect(dl.Close(in));
    try testing.expect(dl.Close(out));
    try rig.deinit();
}

test "libc: a wide character's class and case, by ASCII and by unicode.library" {
    // (dos's own tests stand on unicode.library, so the rig's exec has it.)
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // ASCII: each call answers as its counterpart of ctype.h.
    var c: c_int = 0;
    while (c < 0x80) : (c += 1) {
        const w: libc.wint_t = @intCast(c);
        try testing.expectEqual(lb.isalnum(c) != 0, lb.iswalnum(w) != 0);
        try testing.expectEqual(lb.isalpha(c) != 0, lb.iswalpha(w) != 0);
        try testing.expectEqual(lb.isblank(c) != 0, lb.iswblank(w) != 0);
        try testing.expectEqual(lb.iscntrl(c) != 0, lb.iswcntrl(w) != 0);
        try testing.expectEqual(lb.isdigit(c) != 0, lb.iswdigit(w) != 0);
        try testing.expectEqual(lb.isgraph(c) != 0, lb.iswgraph(w) != 0);
        try testing.expectEqual(lb.islower(c) != 0, lb.iswlower(w) != 0);
        try testing.expectEqual(lb.isprint(c) != 0, lb.iswprint(w) != 0);
        try testing.expectEqual(lb.ispunct(c) != 0, lb.iswpunct(w) != 0);
        try testing.expectEqual(lb.isspace(c) != 0, lb.iswspace(w) != 0);
        try testing.expectEqual(lb.isupper(c) != 0, lb.iswupper(w) != 0);
        try testing.expectEqual(lb.isxdigit(c) != 0, lb.iswxdigit(w) != 0);
        try testing.expectEqual(@as(libc.wint_t, @intCast(lb.tolower(c))), lb.towlower(w));
        try testing.expectEqual(@as(libc.wint_t, @intCast(lb.toupper(c))), lb.towupper(w));
    }

    // Above ASCII. Each row: the character, then alpha, upper, lower,
    // digit, space, blank, cntrl, print, graph, punct.
    const rows = [_]struct { w: libc.wint_t, is: [10]u1 }{
        .{ .w = 0xE9, .is = .{ 1, 0, 1, 0, 0, 0, 0, 1, 1, 0 } }, // é
        .{ .w = 0xC9, .is = .{ 1, 1, 0, 0, 0, 0, 0, 1, 1, 0 } }, // É
        .{ .w = 0x3A3, .is = .{ 1, 1, 0, 0, 0, 0, 0, 1, 1, 0 } }, // Σ
        .{ .w = 0x436, .is = .{ 1, 0, 1, 0, 0, 0, 0, 1, 1, 0 } }, // ж
        .{ .w = 0x1C5, .is = .{ 1, 1, 0, 0, 0, 0, 0, 1, 1, 0 } }, // ǅ, title case
        .{ .w = 0x4E2D, .is = .{ 1, 0, 0, 0, 0, 0, 0, 1, 1, 0 } }, // 中
        .{ .w = 0x5D0, .is = .{ 1, 0, 0, 0, 0, 0, 0, 1, 1, 0 } }, // א
        .{ .w = 0x663, .is = .{ 1, 0, 0, 0, 0, 0, 0, 1, 1, 0 } }, // ٣, a digit of Arabic
        .{ .w = 0xFF11, .is = .{ 1, 0, 0, 0, 0, 0, 0, 1, 1, 0 } }, // １, full width
        .{ .w = 0xBD, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1 } }, // ½
        .{ .w = 0xBF, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1 } }, // ¿
        .{ .w = 0x20AC, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1 } }, // €
        .{ .w = 0x2014, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1 } }, // —
        .{ .w = 0x1F600, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1 } }, // an emoji
        .{ .w = 0x301, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 1, 1 } }, // a combining accent
        .{ .w = 0x2003, .is = .{ 0, 0, 0, 0, 1, 1, 0, 1, 0, 0 } }, // an em space
        .{ .w = 0x3000, .is = .{ 0, 0, 0, 0, 1, 1, 0, 1, 0, 0 } }, // the ideographic space
        .{ .w = 0xA0, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 0, 0 } }, // the space that does not break
        .{ .w = 0x202F, .is = .{ 0, 0, 0, 0, 0, 0, 0, 1, 0, 0 } }, // the narrow one
        .{ .w = 0x2028, .is = .{ 0, 0, 0, 0, 1, 0, 1, 0, 0, 0 } }, // the line separator
        .{ .w = 0x85, .is = .{ 0, 0, 0, 0, 1, 0, 1, 0, 0, 0 } }, // NEL
        .{ .w = 0x9B, .is = .{ 0, 0, 0, 0, 0, 0, 1, 0, 0, 0 } }, // CSI
        .{ .w = 0x378, .is = .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } }, // not given out
        .{ .w = 0xD800, .is = .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } }, // half of a pair
        .{ .w = 0x110000, .is = .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } }, // past the last
        .{ .w = libc.WEOF, .is = .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } },
    };
    for (rows) |row| {
        const got = [10]u1{
            @intFromBool(lb.iswalpha(row.w) != 0), @intFromBool(lb.iswupper(row.w) != 0),
            @intFromBool(lb.iswlower(row.w) != 0), @intFromBool(lb.iswdigit(row.w) != 0),
            @intFromBool(lb.iswspace(row.w) != 0), @intFromBool(lb.iswblank(row.w) != 0),
            @intFromBool(lb.iswcntrl(row.w) != 0), @intFromBool(lb.iswprint(row.w) != 0),
            @intFromBool(lb.iswgraph(row.w) != 0), @intFromBool(lb.iswpunct(row.w) != 0),
        };
        testing.expectEqualSlices(u1, &row.is, &got) catch |err| {
            std.debug.print("U+{X}\n", .{row.w});
            return err;
        };
        // alnum is alpha above ASCII, and no such character is a
        // hexadecimal digit.
        try testing.expectEqual(lb.iswalpha(row.w) != 0, lb.iswalnum(row.w) != 0);
        try testing.expectEqual(@as(c_int, 0), lb.iswxdigit(row.w));
    }

    const pairs = [_][2]libc.wint_t{ .{ 0xE9, 0xC9 }, .{ 0x3C3, 0x3A3 }, .{ 0x436, 0x416 }, .{ 0x101, 0x100 }, .{ 0x10428, 0x10400 }, .{ 0xFF, 0x178 } };
    for (pairs) |pair| {
        try testing.expectEqual(pair[1], lb.towupper(pair[0]));
        try testing.expectEqual(pair[0], lb.towlower(pair[1]));
        try testing.expectEqual(pair[1], lb.towupper(pair[1]));
        try testing.expectEqual(pair[0], lb.towlower(pair[0]));
    }
    // What has no other case stays: a sharp s, a digit, a Han letter,
    // and what is no character.
    for ([_]libc.wint_t{ 0xDF, 0x663, 0x4E2D, 0x20AC, 0xD800, 0x110000, libc.WEOF }) |same| {
        try testing.expectEqual(same, lb.towupper(same));
        try testing.expectEqual(same, lb.towlower(same));
    }

    // The classes and mappings by name.
    const names = [_][*:0]const u8{ "alnum", "alpha", "blank", "cntrl", "digit", "graph", "lower", "print", "punct", "space", "upper", "xdigit" };
    for ([_]libc.wint_t{ 'a', 'Z', '5', ' ', '\t', '!', 0x7F, 0xE9, 0x3A3, 0x2003, 0x20AC, 0x85, libc.WEOF }) |w| {
        const direct = [_]c_int{
            lb.iswalnum(w), lb.iswalpha(w), lb.iswblank(w), lb.iswcntrl(w), lb.iswdigit(w), lb.iswgraph(w),
            lb.iswlower(w), lb.iswprint(w), lb.iswpunct(w), lb.iswspace(w), lb.iswupper(w), lb.iswxdigit(w),
        };
        for (names, direct) |name, answer| {
            const class = lb.wctype(name);
            try testing.expect(class != 0);
            try testing.expectEqual(answer != 0, lb.iswctype(w, class) != 0);
        }
        try testing.expectEqual(lb.towlower(w), lb.towctrans(w, lb.wctrans("tolower")));
        try testing.expectEqual(lb.towupper(w), lb.towctrans(w, lb.wctrans("toupper")));
        try testing.expectEqual(w, lb.towctrans(w, 0));
        try testing.expectEqual(w, lb.towctrans(w, 77));
        try testing.expectEqual(@as(c_int, 0), lb.iswctype(w, 0));
        try testing.expectEqual(@as(c_int, 0), lb.iswctype(w, 13));
        try testing.expectEqual(@as(c_int, 0), lb.iswctype(w, 0xFFFF_FFFF_FFFF));
    }
    try testing.expect(lb.wctrans("tolower") != 0 and lb.wctrans("toupper") != 0);
    try testing.expect(lb.wctrans("tolower") != lb.wctrans("toupper"));
    for ([_][*:0]const u8{ "", "Alpha", "alphabet", "alph", "letter", "tolower" }) |name| try testing.expectEqual(@as(libc.wctype_t, 0), lb.wctype(name));
    for ([_][*:0]const u8{ "", "totitle", "tolowe", "tolowercase", "alpha" }) |name| try testing.expectEqual(@as(libc.wctrans_t, 0), lb.wctrans(name));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try rig.deinit();
}

/// One argument of a format, and the kind the format is to ask it as.
const Arg = struct { kind: c_int, value: libc.Value };

fn int(value: i64) Arg {
    return .{ .kind = libc.ARG_INT, .value = .{ .integer = value } };
}
fn wstr(text: ?[*:0]const W) Arg {
    return .{ .kind = libc.ARG_POINTER, .value = .{ .pointer = @ptrCast(@constCast(text)) } };
}

/// A format's arguments from an array.
const List = struct {
    arguments: libc.Arguments = .{ .next = next },
    args: []const Arg,
    asked: usize = 0,
    wrong: bool = false,

    fn next(arguments: *libc.Arguments, kind: c_int, value: *libc.Value) callconv(.c) void {
        const list: *List = @fieldParentPtr("arguments", arguments);
        value.* = .{ .unsigned = 0 };
        if (list.asked < list.args.len) {
            value.* = list.args[list.asked].value;
            if (list.args[list.asked].kind != kind) list.wrong = true;
        } else {
            list.wrong = true;
        }
        list.asked += 1;
    }
};

fn expectText(lb: *LibCBase, want: []const u8, format: [*:0]const u8, args: []const Arg) !void {
    errdefer std.debug.print("the format was \"{s}\"\n", .{format});
    var list = List{ .args = args };
    var buffer: [256]u8 = undefined;
    const length = lb.libc_print_buffer(&buffer, buffer.len, format, &list.arguments);
    try testing.expect(length >= 0 and length < buffer.len);
    try testing.expectEqualStrings(want, buffer[0..@intCast(length)]);
    try testing.expect(!list.wrong);
    try testing.expectEqual(args.len, list.asked);
}

test "libc: printf's %lc and %ls write wide characters as UTF-8, width and precision in bytes" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const text = L("a\u{e9}\u{20ac}\u{1F600}z");
    try expectText(lb, "\xc3\xa9|\xe2\x82\xac|\xf0\x9f\x98\x80|A", "%lc|%lc|%lc|%lc", &.{ int(0xE9), int(0x20AC), int(0x1F600), int('A') });
    try expectText(lb, "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z", "%ls", &.{wstr(text)});
    try expectText(lb, "", "%ls", &.{wstr(L(""))});
    try expectText(lb, "(null)", "%ls", &.{wstr(null)});
    try expectText(lb, "(nu", "%.3ls", &.{wstr(null)});
    // The width counts bytes: the euro sign is three of them.
    try expectText(lb, "[  \xe2\x82\xac]", "[%5lc]", &.{int(0x20AC)});
    try expectText(lb, "[\xe2\x82\xac  ]", "[%-5lc]", &.{int(0x20AC)});
    try expectText(lb, "[\xe2\x82\xac]", "[%2lc]", &.{int(0x20AC)});
    try expectText(lb, "[   a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z]", "[%14ls]", &.{wstr(text)});
    try expectText(lb, "[a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z   ]", "[%-14ls]", &.{wstr(text)});
    // The precision is the most bytes, and no character is cut.
    const cuts = [_][]const u8{ "", "a", "a", "a\xc3\xa9", "a\xc3\xa9", "a\xc3\xa9", "a\xc3\xa9\xe2\x82\xac", "a\xc3\xa9\xe2\x82\xac", "a\xc3\xa9\xe2\x82\xac", "a\xc3\xa9\xe2\x82\xac", "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80", "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z", "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z" };
    for (cuts, 0..) |want, precision| {
        try expectText(lb, want, "%.*ls", &.{ int(@intCast(precision)), wstr(text) });
    }
    // What is cut is not looked at: a number that is no character
    // behind the precision does no harm, and the pad is for what went out.
    const broken = [_:0]W{ 'o', 'k', 0xD800, 'x' };
    try expectText(lb, "[  ok]", "[%4.2ls]", &.{wstr(&broken)});
    try expectText(lb, "[\xc3\xa9   ]|", "[%-*.*ls]|", &.{ int(5), int(4), wstr(L("\u{e9}\u{4e2d}\u{4e2d}")) });
    // A NUL is a character of one byte.
    {
        var list = List{ .args = &.{int(0)} };
        var buffer: [8]u8 = @splat('#');
        try testing.expectEqual(@as(c_int, 3), lb.libc_print_buffer(&buffer, buffer.len, "a%lcb", &list.arguments));
        try testing.expectEqualSlices(u8, "a\x00b\x00#", buffer[0..5]);
    }
    // A number that is no character: -1 with EILSEQ, and what stood
    // before the directive.
    for ([_]Arg{ int(0xD800), int(0x110000), int(-1) }) |bad_character| {
        var list = List{ .args = &.{ bad_character, int(5) } };
        var buffer: [16]u8 = @splat('#');
        _ = takeErrno(lb);
        try testing.expectEqual(@as(c_int, -1), lb.libc_print_buffer(&buffer, buffer.len, "one %lc two %d", &list.arguments));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqualSlices(u8, "one \x00#", buffer[0..6]);
    }
    {
        var list = List{ .args = &.{wstr(&broken)} };
        var buffer: [16]u8 = @splat('#');
        try testing.expectEqual(@as(c_int, -1), lb.libc_print_buffer(&buffer, buffer.len, "[%ls]", &list.arguments));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqualSlices(u8, "[\x00#", buffer[0..3]);
    }
    // To a stream: the same text, and the same refusal, which is not
    // the stream's error.
    const f = lb.fopen("WORK:printed", "a") orelse return error.NoStream;
    {
        var list = List{ .args = &.{ wstr(text), int(0x3A9) } };
        try testing.expectEqual(@as(c_int, 15), lb.libc_print_stream(f, "%ls-%lc\n", &list.arguments));
        var bad_list = List{ .args = &.{int(0xDFFF)} };
        try testing.expectEqual(@as(c_int, -1), lb.libc_print_stream(f, "kept %lc dropped", &bad_list.arguments));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
        try testing.expectEqual(@as(c_int, 0), lb.ferror(f));
    }
    try testing.expectEqual(@as(c_int, 0), lb.fflush(f));
    try expectFile(&rig, "WORK:printed", "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z-\xce\xa9\nkept ");
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    try rig.deinit();
}
