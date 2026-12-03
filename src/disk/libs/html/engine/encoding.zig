// SPDX-License-Identifier: MIT
//! A page's bytes made text: the encoding found as the HTML standard's
//! encoding sniffing algorithm finds it (§13.2.3.2) - a byte order mark,
//! the caller's (HTTP's `charset`), the prescan of the first 1024 bytes
//! for a `<meta>` or an XML declaration, then UTF-8 where the bytes are
//! that, else windows-1252 - and the bytes decoded as the Encoding
//! Standard decodes them, into UTF-8 with every line end made LF (the
//! input stream's preprocessing, §13.2.3.5).
//!
//! Decoded: UTF-8, UTF-16BE and LE, the single-byte encodings from
//! their index files (`encodings_table.zig`, which tools/htmlgen
//! writes), x-user-defined and replacement. The Chinese, Japanese and
//! Korean multi-byte encodings are recognised but not decoded: their
//! bytes are read as windows-1252.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;
pub const table = @import("encodings_table.zig");
pub const Encoding = table.Encoding;

/// How sure the parser is of the encoding: a tentative one gives way to
/// a `<meta>` the tree builder finds.
pub const Confidence = enum { tentative, certain };

/// `Document.charset_source`'s numbers.
pub const Source = enum(u32) { bom = 1, given = 2, meta = 3, utf8 = 4, default = 5 };

pub const Sniffed = struct {
    encoding: Encoding,
    confidence: Confidence,
    source: Source,
};

pub fn nameOf(encoding: Encoding) [:0]const u8 {
    return table.names[@intFromEnum(encoding)];
}

inline fn isSpace(c: u8) bool {
    return c == '\t' or c == '\n' or c == 0x0C or c == '\r' or c == ' ';
}

/// The encoding a label names, as the Encoding Standard gets one: its
/// blanks around it trimmed and its letters in lower case; null for
/// none.
pub fn getEncoding(label: []const u8) ?Encoding {
    const trimmed = mem.trim(u8, label, "\t\n\x0C\r ");
    if (trimmed.len == 0 or trimmed.len > 32) return null;
    var buffer: [32]u8 = undefined;
    const lowered = std.ascii.lowerString(&buffer, trimmed);
    var lo: usize = 0;
    var hi: usize = table.labels.len;
    while (lo < hi) {
        const m = (lo + hi) / 2;
        switch (mem.order(u8, table.labels[m].label, lowered)) {
            .lt => lo = m + 1,
            .gt => hi = m,
            .eq => return table.labels[m].encoding,
        }
    }
    return null;
}

/// Whether the library decodes an encoding's bytes.
pub fn canDecode(encoding: Encoding) bool {
    return switch (encoding) {
        .gbk, .gb18030, .big5, .euc_jp, .iso_2022_jp, .shift_jis, .euc_kr => false,
        else => true,
    };
}

/// The encoding a byte order mark names, and its length.
pub fn bomOf(bytes: []const u8) ?struct { Encoding, usize } {
    if (mem.startsWith(u8, bytes, "\xEF\xBB\xBF")) return .{ .utf_8, 3 };
    if (mem.startsWith(u8, bytes, "\xFE\xFF")) return .{ .utf_16be, 2 };
    if (mem.startsWith(u8, bytes, "\xFF\xFE")) return .{ .utf_16le, 2 };
    return null;
}

/// The encoding sniffing algorithm: what the bytes are read in first.
pub fn sniff(bytes: []const u8, given: ?Encoding) Sniffed {
    if (bomOf(bytes)) |bom| return .{ .encoding = bom[0], .confidence = .certain, .source = .bom };
    if (given) |g| return .{ .encoding = g, .confidence = .certain, .source = .given };
    if (prescan(bytes[0..@min(bytes.len, 1024)])) |found| return .{ .encoding = found, .confidence = .tentative, .source = .meta };
    if (isUtf8(bytes)) return .{ .encoding = .utf_8, .confidence = .tentative, .source = .utf8 };
    return .{ .encoding = .windows_1252, .confidence = .tentative, .source = .default };
}

/// Whether the bytes hold something past ASCII and are UTF-8 throughout:
/// a file is then very likely UTF-8, as the standard notes.
fn isUtf8(bytes: []const u8) bool {
    var ascii = true;
    for (bytes) |b| {
        if (b >= 0x80) {
            ascii = false;
            break;
        }
    }
    return !ascii and std.unicode.utf8ValidateSlice(bytes);
}

/// A position in the bytes the prescan reads; running out of them stops
/// it, as the standard's prescan aborts.
const Scan = struct {
    bytes: []const u8,
    pos: usize = 0,

    fn at(s: *const Scan) error{End}!u8 {
        if (s.pos >= s.bytes.len) return error.End;
        return s.bytes[s.pos];
    }

    fn startsWith(s: *const Scan, word: []const u8) bool {
        return mem.startsWith(u8, s.bytes[@min(s.pos, s.bytes.len)..], word);
    }
};

const Attribute = struct {
    name: []const u8,
    value: []const u8,
};

/// An attribute's name and value as the prescan gets one, into `room`
/// (the bytes past its end dropped); null at a `>`.
fn getAttribute(s: *Scan, room: *[2][256]u8) error{End}!?Attribute {
    var name_len: usize = 0;
    var value_len: usize = 0;
    while (true) {
        const c = try s.at();
        if (isSpace(c) or c == '/') s.pos += 1 else break;
    }
    if (try s.at() == '>') return null;
    name: while (true) {
        const c = try s.at();
        if (c == '=' and name_len > 0) {
            s.pos += 1;
            break :name;
        } else if (isSpace(c)) {
            while (isSpace(try s.at())) s.pos += 1;
            if (try s.at() != '=') return .{ .name = room[0][0..name_len], .value = "" };
            s.pos += 1;
            break :name;
        } else if (c == '/' or c == '>') {
            return .{ .name = room[0][0..name_len], .value = "" };
        } else {
            if (name_len < room[0].len) {
                room[0][name_len] = std.ascii.toLower(c);
                name_len += 1;
            }
        }
        s.pos += 1;
    }
    while (isSpace(try s.at())) s.pos += 1;
    const first = try s.at();
    if (first == '"' or first == '\'') {
        while (true) {
            s.pos += 1;
            const c = try s.at();
            if (c == first) {
                s.pos += 1;
                return .{ .name = room[0][0..name_len], .value = room[1][0..value_len] };
            }
            if (value_len < room[1].len) {
                room[1][value_len] = std.ascii.toLower(c);
                value_len += 1;
            }
        }
    }
    if (first == '>') return .{ .name = room[0][0..name_len], .value = "" };
    while (true) {
        const c = try s.at();
        if (isSpace(c) or c == '>') return .{ .name = room[0][0..name_len], .value = room[1][0..value_len] };
        if (value_len < room[1].len) {
            room[1][value_len] = std.ascii.toLower(c);
            value_len += 1;
        }
        s.pos += 1;
    }
}

/// The prescan of a byte stream (§13.2.3.2): the encoding a `<meta>` in
/// the bytes names, or an XML declaration at their start; null for
/// none.
pub fn prescan(bytes: []const u8) ?Encoding {
    return prescanMeta(bytes) catch xmlEncoding(bytes);
}

fn prescanMeta(bytes: []const u8) error{End}!?Encoding {
    var s: Scan = .{ .bytes = bytes };
    if (s.startsWith("<\x00?\x00x\x00")) return .utf_16le;
    if (s.startsWith("\x00<\x00?\x00x")) return .utf_16be;
    var room: [2][256]u8 = undefined;
    while (true) : (s.pos += 1) {
        if (s.pos >= bytes.len) return error.End;
        if (s.startsWith("<!--")) {
            // At the `>` of the first `-->` after the `<`, whose dashes
            // may be the `<!--`'s.
            var at = s.pos + 2;
            while (true) : (at += 1) {
                if (at + 2 >= bytes.len) return error.End;
                if (bytes[at] == '-' and bytes[at + 1] == '-' and bytes[at + 2] == '>') break;
            }
            s.pos = at + 2;
        } else if (bytes.len - s.pos >= 6 and std.ascii.eqlIgnoreCase(bytes[s.pos..][0..5], "<meta") and (isSpace(bytes[s.pos + 5]) or bytes[s.pos + 5] == '/')) {
            s.pos += 5;
            // Only the three names that count are remembered: a second
            // attribute of another name changes nothing either way.
            var seen_http_equiv = false;
            var seen_content = false;
            var seen_charset = false;
            var got_pragma = false;
            var need_pragma: ?bool = null;
            var charset: ?Encoding = null;
            var has_charset = false;
            while (try getAttribute(&s, &room)) |attr| {
                if (mem.eql(u8, attr.name, "http-equiv")) {
                    if (seen_http_equiv) continue;
                    seen_http_equiv = true;
                    if (mem.eql(u8, attr.value, "content-type")) got_pragma = true;
                } else if (mem.eql(u8, attr.name, "content")) {
                    if (seen_content) continue;
                    seen_content = true;
                    if (extractFromMeta(attr.value)) |found| {
                        if (!has_charset) {
                            charset = found;
                            has_charset = true;
                            need_pragma = true;
                        }
                    }
                } else if (mem.eql(u8, attr.name, "charset")) {
                    if (seen_charset) continue;
                    seen_charset = true;
                    charset = getEncoding(attr.value);
                    has_charset = true;
                    need_pragma = false;
                }
            }
            const need = need_pragma orelse continue;
            if (need and !got_pragma) continue;
            var found = charset orelse continue;
            if (found == .utf_16be or found == .utf_16le) found = .utf_8;
            if (found == .x_user_defined) found = .windows_1252;
            return found;
        } else if (bytes.len - s.pos >= 2 and bytes[s.pos] == '<' and (std.ascii.isAlphabetic(bytes[s.pos + 1]) or
            (bytes[s.pos + 1] == '/' and bytes.len - s.pos >= 3 and std.ascii.isAlphabetic(bytes[s.pos + 2]))))
        {
            while (true) {
                const c = try s.at();
                if (isSpace(c) or c == '>') break;
                s.pos += 1;
            }
            while (try getAttribute(&s, &room)) |_| {}
        } else if (s.startsWith("<!") or s.startsWith("</") or s.startsWith("<?")) {
            const gt = mem.indexOfScalarPos(u8, bytes, s.pos + 1, '>') orelse return error.End;
            s.pos = gt;
        }
    }
}

/// Get an XML encoding (§13.2.3.2): the `encoding` of an XML declaration
/// the bytes begin with; null for none.
pub fn xmlEncoding(bytes: []const u8) ?Encoding {
    if (!mem.startsWith(u8, bytes, "<?xml")) return null;
    const end = mem.indexOfScalar(u8, bytes, '>') orelse return null;
    var at = (mem.indexOf(u8, bytes[0..end], "encoding") orelse return null) + 8;
    while (at < bytes.len and bytes[at] <= 0x20) at += 1;
    if (at >= bytes.len or bytes[at] != '=') return null;
    at += 1;
    while (at < bytes.len and bytes[at] <= 0x20) at += 1;
    if (at >= bytes.len) return null;
    const quote = bytes[at];
    if (quote != '"' and quote != '\'') return null;
    at += 1;
    const close = mem.indexOfScalarPos(u8, bytes, at, quote) orelse return null;
    const potential = bytes[at..close];
    for (potential) |b| if (b <= 0x20) return null;
    const found = getEncoding(potential) orelse return null;
    return if (found == .utf_16be or found == .utf_16le) .utf_8 else found;
}

/// The algorithm for extracting a character encoding from a meta
/// element: the `charset=` in a `content` attribute's value.
pub fn extractFromMeta(text: []const u8) ?Encoding {
    var pos: usize = 0;
    while (true) {
        const rest = text[pos..];
        var found: ?usize = null;
        var i: usize = 0;
        while (i + 7 <= rest.len) : (i += 1) {
            if (std.ascii.eqlIgnoreCase(rest[i..][0..7], "charset")) {
                found = i;
                break;
            }
        }
        var at = pos + (found orelse return null) + 7;
        while (at < text.len and isSpace(text[at])) at += 1;
        if (at >= text.len or text[at] != '=') {
            pos = at;
            continue;
        }
        at += 1;
        while (at < text.len and isSpace(text[at])) at += 1;
        if (at >= text.len) return null;
        const c = text[at];
        if (c == '"' or c == '\'') {
            const close = mem.indexOfScalarPos(u8, text, at + 1, c) orelse return null;
            return getEncoding(text[at + 1 .. close]);
        }
        var end = at;
        while (end < text.len and !isSpace(text[end]) and text[end] != ';') end += 1;
        return getEncoding(text[at..end]);
    }
}

// --- decoding ------------------------------------------------------------------

/// Text written as UTF-8 with its line ends made LF: a CR becomes an LF,
/// and an LF just after a CR is dropped.
const Out = struct {
    list: *List(u8),
    memory: Memory,
    after_cr: bool = false,
    /// Where in the text the first bytes not of the encoding went.
    malformed: ?usize = null,

    /// Bytes not of the encoding: U+FFFD in their place.
    fn replace(o: *Out) Error!void {
        if (o.malformed == null) o.malformed = o.list.len;
        try o.codePoint(replacement_char);
    }

    fn codePoint(o: *Out, cp: u21) Error!void {
        if (cp < 0x80) return o.byte(@intCast(cp));
        o.after_cr = false;
        var buffer: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(cp, &buffer) catch unreachable;
        try o.list.appendSlice(o.memory, buffer[0..n]);
    }

    fn byte(o: *Out, c: u8) Error!void {
        if (c == '\n' and o.after_cr) {
            o.after_cr = false;
            return;
        }
        o.after_cr = c == '\r';
        try o.list.append(o.memory, if (c == '\r') '\n' else c);
    }

    /// Bytes that are UTF-8 already, their CRs made LFs.
    fn bytes(o: *Out, run: []const u8) Error!void {
        var rest = run;
        while (rest.len > 0) {
            if (o.after_cr and rest[0] == '\n') rest = rest[1..];
            o.after_cr = false;
            const cr = mem.indexOfScalar(u8, rest, '\r') orelse {
                try o.list.appendSlice(o.memory, rest);
                return;
            };
            try o.list.appendSlice(o.memory, rest[0..cr]);
            try o.list.append(o.memory, '\n');
            o.after_cr = true;
            rest = rest[cr + 1 ..];
        }
    }
};

const replacement_char: u21 = 0xFFFD;

/// `bytes` decoded in `encoding` and appended to `out` as UTF-8, its
/// line ends made LF. A byte order mark at their start decides the
/// encoding and is dropped, as the Encoding Standard's decode does; an
/// encoding the library does not decode is read as windows-1252.
pub fn decode(memory: Memory, bytes: []const u8, encoding: Encoding, out: *List(u8)) Error!void {
    _ = try decodeChecked(memory, bytes, encoding, out);
}

/// `decode`, which also answers where in `out` the first bytes that are
/// not of the encoding went - a U+FFFD there -, or null where all are:
/// XML's reader stops there, where HTML's reads on.
pub fn decodeChecked(memory: Memory, bytes: []const u8, encoding: Encoding, out: *List(u8)) Error!?usize {
    var o: Out = .{ .list = out, .memory = memory };
    var input = bytes;
    var enc = encoding;
    if (bomOf(input)) |bom| {
        enc = bom[0];
        input = input[bom[1]..];
    }
    if (!canDecode(enc)) enc = .windows_1252;
    try out.reserve(memory, input.len + input.len / 8 + 4);
    switch (enc) {
        .utf_8 => try decodeUtf8(&o, input),
        .utf_16be, .utf_16le => {
            const big = enc == .utf_16be;
            var i: usize = 0;
            while (i + 1 < input.len) {
                const unit: u21 = if (big) (@as(u21, input[i]) << 8) | input[i + 1] else (@as(u21, input[i + 1]) << 8) | input[i];
                i += 2;
                if (unit >= 0xD800 and unit <= 0xDBFF) {
                    if (i + 1 < input.len) {
                        const low: u21 = if (big) (@as(u21, input[i]) << 8) | input[i + 1] else (@as(u21, input[i + 1]) << 8) | input[i];
                        if (low >= 0xDC00 and low <= 0xDFFF) {
                            i += 2;
                            try o.codePoint(0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00));
                            continue;
                        }
                    }
                    try o.replace();
                } else if (unit >= 0xDC00 and unit <= 0xDFFF) {
                    try o.replace();
                } else {
                    try o.codePoint(unit);
                }
            }
            if (i < input.len) try o.replace();
        },
        .x_user_defined => for (input) |b| {
            if (b < 0x80) try o.byte(b) else try o.codePoint(0xF780 + @as(u21, b) - 0x80);
        },
        .replacement => if (input.len > 0) try o.replace(),
        else => {
            const points = table.single_byte[@intFromEnum(enc)].?;
            var i: usize = 0;
            while (i < input.len) {
                const run_end = for (input[i..], i..) |b, j| {
                    if (b >= 0x80) break j;
                } else input.len;
                if (run_end > i) {
                    try o.bytes(input[i..run_end]);
                    i = run_end;
                    continue;
                }
                const cp = points[input[i] - 0x80];
                if (cp == 0) try o.replace() else try o.codePoint(cp);
                i += 1;
            }
        },
    }
    return o.malformed;
}

/// UTF-8 as the Encoding Standard decodes it: each sequence that cannot
/// go on - its longest start that could - one U+FFFD.
fn decodeUtf8(o: *Out, input: []const u8) Error!void {
    var i: usize = 0;
    while (i < input.len) {
        // A run of ASCII and whole sequences, copied as it is.
        var j = i;
        while (j < input.len) {
            const b = input[j];
            if (b < 0x80) {
                j += 1;
                continue;
            }
            const n = sequenceLength(input[j..]);
            if (n == 0) break;
            j += n;
        }
        if (j > i) {
            try o.bytes(input[i..j]);
            i = j;
            if (i >= input.len) break;
        }
        // A sequence that breaks off: the bytes that could begin one
        // passed over, one U+FFFD for them.
        i += brokenLength(input[i..]);
        try o.replace();
    }
}

/// The bounds of a sequence's second byte, by its first.
fn secondBounds(first: u8) [2]u8 {
    return switch (first) {
        0xE0 => .{ 0xA0, 0xBF },
        0xED => .{ 0x80, 0x9F },
        0xF0 => .{ 0x90, 0xBF },
        0xF4 => .{ 0x80, 0x8F },
        else => .{ 0x80, 0xBF },
    };
}

fn needed(first: u8) usize {
    return switch (first) {
        0xC2...0xDF => 1,
        0xE0...0xEF => 2,
        0xF0...0xF4 => 3,
        else => 0,
    };
}

/// The length of a whole sequence beginning `s`; 0 where it is none.
fn sequenceLength(s: []const u8) usize {
    const more = needed(s[0]);
    if (more == 0 or s.len < more + 1) return 0;
    const bounds = secondBounds(s[0]);
    if (s[1] < bounds[0] or s[1] > bounds[1]) return 0;
    for (s[2 .. more + 1]) |b| if (b < 0x80 or b > 0xBF) return 0;
    return more + 1;
}

/// The bytes a broken sequence takes: its first, and those after it
/// that could go on.
fn brokenLength(s: []const u8) usize {
    const more = needed(s[0]);
    if (more == 0) return 1;
    var n: usize = 1;
    const bounds = secondBounds(s[0]);
    while (n <= more and n < s.len) : (n += 1) {
        const lo: u8 = if (n == 1) bounds[0] else 0x80;
        const hi: u8 = if (n == 1) bounds[1] else 0xBF;
        if (s[n] < lo or s[n] > hi) break;
    }
    return n;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_mod.test_memory;

fn decoded(bytes: []const u8, encoding: Encoding) ![]u8 {
    var out: List(u8) = .{};
    errdefer out.deinit(test_memory);
    try decode(test_memory, bytes, encoding, &out);
    const copy = try testing.allocator.dupe(u8, out.items());
    out.deinit(test_memory);
    return copy;
}

test "labels, as the Encoding Standard gets an encoding" {
    try testing.expectEqual(Encoding.windows_1252, getEncoding(" Latin1\n").?);
    try testing.expectEqual(Encoding.utf_8, getEncoding("UTF8").?);
    try testing.expectEqual(Encoding.iso_8859_2, getEncoding("iso8859-2").?);
    try testing.expectEqual(@as(?Encoding, null), getEncoding("utf-7"));
    try testing.expectEqual(Encoding.utf_8, extractFromMeta("text/html; charset=utf-8").?);
    try testing.expectEqual(Encoding.koi8_r, extractFromMeta("charset = 'koi8-r'").?);
    try testing.expectEqual(@as(?Encoding, null), extractFromMeta("charset=\"utf-8"));
}

test "the prescan: meta, its pragma, comments, and an XML declaration" {
    try testing.expectEqual(Encoding.iso_8859_2, prescan("<!doctype html><meta charset=iso-8859-2>").?);
    try testing.expectEqual(Encoding.koi8_r, prescan("<meta http-equiv=Content-Type content='text/html; charset=koi8-r'>").?);
    // A content without its pragma names nothing.
    try testing.expectEqual(@as(?Encoding, null), prescan("<meta content='text/html; charset=koi8-r'>"));
    try testing.expectEqual(@as(?Encoding, null), prescan("<!-- <meta charset=koi8-r> -->"));
    try testing.expectEqual(Encoding.koi8_r, prescan("<!--><meta charset=koi8-r>").?);
    try testing.expectEqual(Encoding.utf_8, prescan("<meta charset=utf-16le>").?);
    try testing.expectEqual(Encoding.iso_8859_5, prescan("<?xml version='1.0' encoding='iso-8859-5'?><p>").?);
    try testing.expectEqual(Encoding.utf_16le, prescan("<\x00?\x00x\x00m\x00").?);
    // An attribute's value holding a `<meta`.
    try testing.expectEqual(@as(?Encoding, null), prescan("<p title='<meta charset=koi8-r>'>"));
}

test "decoders: UTF-8's broken sequences, UTF-16, a single-byte encoding, line ends" {
    const a = try decoded("a\r\nb\rc\n\xC3\xA9", .utf_8);
    defer testing.allocator.free(a);
    try testing.expectEqualStrings("a\nb\nc\n\u{E9}", a);
    // The Encoding Standard's example: each maximal start one U+FFFD.
    const b = try decoded("\xF0\x90\x80x\xE0\x80\xFFy", .utf_8);
    defer testing.allocator.free(b);
    try testing.expectEqualStrings("\u{FFFD}x\u{FFFD}\u{FFFD}\u{FFFD}y", b);
    const c = try decoded("\xFF\xFEa\x00\x3D\xD8\x00\xDE\x00\xD8", .utf_16be);
    defer testing.allocator.free(c);
    try testing.expectEqualStrings("a\u{1F600}\u{FFFD}", c);
    const d = try decoded("\x80\x81x\r", .windows_1252);
    defer testing.allocator.free(d);
    try testing.expectEqualStrings("\u{20AC}\u{81}x\n", d);
    const e = try decoded("\xE9", .iso_8859_8);
    defer testing.allocator.free(e);
    try testing.expectEqualStrings("\u{5D9}", e);
    const f = try decoded("ab", .replacement);
    defer testing.allocator.free(f);
    try testing.expectEqualStrings("\u{FFFD}", f);
    const g = try decoded("\x80", .x_user_defined);
    defer testing.allocator.free(g);
    try testing.expectEqualStrings("\u{F780}", g);
}

test "sniffing: a byte order mark, the caller, the prescan, UTF-8, the default" {
    try testing.expectEqual(Encoding.utf_16le, sniff("\xFF\xFEx", .koi8_r).encoding);
    try testing.expectEqual(Confidence.certain, sniff("x", .koi8_r).confidence);
    try testing.expectEqual(Source.meta, sniff("<meta charset=koi8-r>", null).source);
    try testing.expectEqual(Encoding.utf_8, sniff("<p>\xC3\xA9", null).encoding);
    try testing.expectEqual(Encoding.windows_1252, sniff("<p>\xE9", null).encoding);
    try testing.expectEqual(Encoding.windows_1252, sniff("<p>", null).encoding);
}
