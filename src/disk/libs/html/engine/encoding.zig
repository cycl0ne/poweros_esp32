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
//! writes), x-user-defined and replacement. Since 1.24 the Chinese,
//! Japanese and Korean multi-byte encodings too - Shift_JIS, EUC-JP and
//! ISO-2022-JP, gb18030 and GBK, Big5, EUC-KR -, each as the standard's
//! decoder reads it, from its indexes (`encodings_cjk_table.zig`, the
//! same tool's); before, their bytes were read as windows-1252. Each
//! error is one U+FFFD, and a byte the standard restores to its queue -
//! an ASCII byte where a trail byte was wanted - is read again on its
//! own.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;
pub const table = @import("encodings_table.zig");
pub const Encoding = table.Encoding;
const cjk = @import("encodings_cjk_table.zig");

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
/// encoding and is dropped, as the Encoding Standard's decode does.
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
    try out.reserve(memory, input.len + input.len / 8 + 4);
    switch (enc) {
        .utf_8 => try decodeUtf8(&o, input),
        .gbk, .gb18030 => try decodeGb18030(&o, input),
        .big5 => try decodeBig5(&o, input),
        .euc_jp => try decodeEucJp(&o, input),
        .iso_2022_jp => try decodeIso2022Jp(&o, input),
        .shift_jis => try decodeShiftJis(&o, input),
        .euc_kr => try decodeEucKr(&o, input),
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

// --- the Chinese, Japanese and Korean encodings -------------------------------

/// The place in `index.points` of `pointer`'s code point, or null where the
/// index has none.
fn indexSlot(index: *const cjk.Index, pointer: u32) ?usize {
    // The last piece that starts at or before the pointer.
    var low: usize = 0;
    var high: usize = index.pieces.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (index.pieces[middle].first <= pointer) low = middle + 1 else high = middle;
    }
    if (low == 0) return null;
    const piece = index.pieces[low - 1];
    if (pointer - piece.first >= piece.count) return null;
    const at = @as(usize, piece.at) + (pointer - piece.first);
    return if (index.points[at] == 0) null else at;
}

/// The index code point for `pointer` in `index`: null where it has none.
fn indexPoint(index: *const cjk.Index, pointer: u32) ?u21 {
    return index.points[indexSlot(index, pointer) orelse return null];
}

/// The index code point for `pointer` in index Big5, whose code points
/// past the BMP are in plane 2.
fn big5Point(pointer: u32) ?u21 {
    const at = indexSlot(&cjk.big5, pointer) orelse return null;
    const low: u21 = cjk.big5.points[at];
    return if (cjk.big5_plane2[at / 8] >> @intCast(at % 8) & 1 != 0) 0x20000 | low else low;
}

/// The index gb18030 ranges code point for `pointer`.
fn rangesPoint(pointer: u32) ?u21 {
    if ((pointer > 39419 and pointer < 189000) or pointer > 1237575) return null;
    if (pointer == 7457) return 0xE7C7;
    // The last range that starts at or before the pointer; the first
    // starts at 0.
    const ranges = &cjk.gb18030_ranges;
    var low: usize = 0;
    var high: usize = ranges.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (ranges[middle][0] <= pointer) low = middle + 1 else high = middle;
    }
    const range = ranges[low - 1];
    return @intCast(range[1] + pointer - range[0]);
}

/// Where the run of ASCII bytes from `at` ends.
fn asciiEnd(input: []const u8, at: usize) usize {
    var end = at;
    while (end < input.len and input[end] < 0x80) end += 1;
    return end;
}

/// gb18030's decoder, which is GBK's too: one byte, two, or four (two
/// digits each after a lead), the four standing for a pointer into the
/// ranges. A byte a sequence cannot go on with is read again on its own,
/// as the standard restores it.
fn decodeGb18030(o: *Out, input: []const u8) Error!void {
    var i: usize = 0;
    while (i < input.len) {
        const first = input[i];
        if (first < 0x80) {
            const end = asciiEnd(input, i);
            try o.bytes(input[i..end]);
            i = end;
            continue;
        }
        i += 1;
        if (first == 0x80) {
            try o.codePoint(0x20AC);
            continue;
        }
        if (first == 0xFF) {
            try o.replace();
            continue;
        }
        if (i >= input.len) return o.replace();
        const second = input[i];
        i += 1;
        if (second >= 0x30 and second <= 0x39) {
            if (i >= input.len) return o.replace();
            const third = input[i];
            i += 1;
            if (third < 0x81 or third > 0xFE) {
                // The second and the third read again.
                i -= 2;
                try o.replace();
                continue;
            }
            if (i >= input.len) return o.replace();
            const fourth = input[i];
            i += 1;
            if (fourth < 0x30 or fourth > 0x39) {
                // The second, the third and the fourth read again.
                i -= 3;
                try o.replace();
                continue;
            }
            const pointer = (@as(u32, first) - 0x81) * (10 * 126 * 10) + (@as(u32, second) - 0x30) * (10 * 126) +
                (@as(u32, third) - 0x81) * 10 + fourth - 0x30;
            if (rangesPoint(pointer)) |cp| try o.codePoint(cp) else try o.replace();
            continue;
        }
        if ((second >= 0x40 and second <= 0x7E) or (second >= 0x80 and second <= 0xFE)) {
            const offset: u32 = if (second < 0x7F) 0x40 else 0x41;
            if (indexPoint(&cjk.gb18030, (@as(u32, first) - 0x81) * 190 + second - offset)) |cp| {
                try o.codePoint(cp);
                continue;
            }
        }
        if (second < 0x80) i -= 1;
        try o.replace();
    }
}

/// Big5's decoder: a lead and a trail byte, four pointers standing for a
/// letter and its mark.
fn decodeBig5(o: *Out, input: []const u8) Error!void {
    var i: usize = 0;
    while (i < input.len) {
        const lead = input[i];
        if (lead < 0x80) {
            const end = asciiEnd(input, i);
            try o.bytes(input[i..end]);
            i = end;
            continue;
        }
        i += 1;
        if (lead == 0x80 or lead == 0xFF) {
            try o.replace();
            continue;
        }
        if (i >= input.len) return o.replace();
        const trail = input[i];
        i += 1;
        if ((trail >= 0x40 and trail <= 0x7E) or (trail >= 0xA1 and trail <= 0xFE)) {
            const offset: u32 = if (trail < 0x7F) 0x40 else 0x62;
            const pointer = (@as(u32, lead) - 0x81) * 157 + trail - offset;
            const pair: ?[2]u21 = switch (pointer) {
                1133 => .{ 0x00CA, 0x0304 },
                1135 => .{ 0x00CA, 0x030C },
                1164 => .{ 0x00EA, 0x0304 },
                1166 => .{ 0x00EA, 0x030C },
                else => null,
            };
            if (pair) |two| {
                try o.codePoint(two[0]);
                try o.codePoint(two[1]);
                continue;
            }
            if (big5Point(pointer)) |cp| {
                try o.codePoint(cp);
                continue;
            }
        }
        if (trail < 0x80) i -= 1;
        try o.replace();
    }
}

/// EUC-JP's decoder: JIS X 0208 in two bytes, the half-width katakana
/// after 0x8E, JIS X 0212 in three after 0x8F.
fn decodeEucJp(o: *Out, input: []const u8) Error!void {
    var i: usize = 0;
    while (i < input.len) {
        const b = input[i];
        if (b < 0x80) {
            const end = asciiEnd(input, i);
            try o.bytes(input[i..end]);
            i = end;
            continue;
        }
        i += 1;
        if (b != 0x8E and b != 0x8F and (b < 0xA1 or b == 0xFF)) {
            try o.replace();
            continue;
        }
        if (i >= input.len) return o.replace();
        var lead = b;
        var trail = input[i];
        i += 1;
        if (lead == 0x8E and trail >= 0xA1 and trail <= 0xDF) {
            try o.codePoint(0xFF61 - 0xA1 + @as(u21, trail));
            continue;
        }
        var jis0212 = false;
        if (lead == 0x8F and trail >= 0xA1 and trail <= 0xFE) {
            jis0212 = true;
            lead = trail;
            if (i >= input.len) return o.replace();
            trail = input[i];
            i += 1;
        }
        if (lead >= 0xA1 and lead <= 0xFE and trail >= 0xA1 and trail <= 0xFE) {
            const pointer = (@as(u32, lead) - 0xA1) * 94 + trail - 0xA1;
            if (indexPoint(if (jis0212) &cjk.jis0212 else &cjk.jis0208, pointer)) |cp| {
                try o.codePoint(cp);
                continue;
            }
        }
        if (trail < 0x80) i -= 1;
        try o.replace();
    }
}

/// ISO-2022-JP's decoder: escapes switch between ASCII, JIS X 0201's
/// Roman and katakana and JIS X 0208's two bytes; two escapes with
/// nothing between them are an error, as the standard has them.
fn decodeIso2022Jp(o: *Out, input: []const u8) Error!void {
    const State = enum { ascii, roman, katakana, lead, trail, escape_start, escape };
    var state: State = .ascii;
    var output_state: State = .ascii;
    var lead: u8 = 0;
    var output = false;
    var i: usize = 0;
    while (true) {
        // `end` is the end of the queue: no byte is read.
        const end = i >= input.len;
        const b: u8 = if (end) 0 else input[i];
        if (!end) i += 1;
        switch (state) {
            .ascii, .roman, .katakana, .lead => {
                if (end) return;
                if (b == 0x1B) {
                    state = .escape_start;
                    continue;
                }
                output = false;
                switch (state) {
                    .ascii => if (b <= 0x7F and b != 0x0E and b != 0x0F) try o.byte(b) else try o.replace(),
                    .roman => if (b == 0x5C)
                        try o.codePoint(0x00A5)
                    else if (b == 0x7E)
                        try o.codePoint(0x203E)
                    else if (b <= 0x7F and b != 0x0E and b != 0x0F)
                        try o.byte(b)
                    else
                        try o.replace(),
                    .katakana => if (b >= 0x21 and b <= 0x5F) try o.codePoint(0xFF61 - 0x21 + @as(u21, b)) else try o.replace(),
                    else => if (b >= 0x21 and b <= 0x7E) {
                        lead = b;
                        state = .trail;
                    } else try o.replace(),
                }
            },
            .trail => {
                if (end) {
                    state = .lead;
                    try o.replace();
                    continue;
                }
                if (b == 0x1B) {
                    state = .escape_start;
                    try o.replace();
                    continue;
                }
                state = .lead;
                if (b >= 0x21 and b <= 0x7E) {
                    if (indexPoint(&cjk.jis0208, (@as(u32, lead) - 0x21) * 94 + b - 0x21)) |cp| {
                        try o.codePoint(cp);
                        continue;
                    }
                }
                try o.replace();
            },
            .escape_start => {
                if (!end and (b == 0x24 or b == 0x28)) {
                    lead = b;
                    state = .escape;
                    continue;
                }
                // The byte read again in the state before the escape.
                if (!end) i -= 1;
                output = false;
                state = output_state;
                try o.replace();
            },
            .escape => {
                const first = lead;
                lead = 0;
                const next: ?State = if (end) null else if (first == 0x28 and b == 0x42)
                    .ascii
                else if (first == 0x28 and b == 0x4A)
                    .roman
                else if (first == 0x28 and b == 0x49)
                    .katakana
                else if (first == 0x24 and (b == 0x40 or b == 0x42))
                    .lead
                else
                    null;
                if (next) |s| {
                    state = s;
                    output_state = s;
                    const was = output;
                    output = true;
                    if (was) try o.replace();
                    continue;
                }
                // The escape's second byte, and the third, read again.
                i -= if (end) 1 else 2;
                output = false;
                state = output_state;
                try o.replace();
            },
        }
    }
}

/// Shift_JIS's decoder: JIS X 0208 in two bytes, the half-width katakana
/// in one, and the pointers of the user-defined area as the private use
/// area's code points.
fn decodeShiftJis(o: *Out, input: []const u8) Error!void {
    var i: usize = 0;
    while (i < input.len) {
        const lead = input[i];
        if (lead < 0x80) {
            const end = asciiEnd(input, i);
            try o.bytes(input[i..end]);
            i = end;
            continue;
        }
        i += 1;
        if (lead == 0x80) {
            try o.codePoint(0x80);
            continue;
        }
        if (lead >= 0xA1 and lead <= 0xDF) {
            try o.codePoint(0xFF61 - 0xA1 + @as(u21, lead));
            continue;
        }
        if (lead == 0xA0 or lead > 0xFC) {
            try o.replace();
            continue;
        }
        if (i >= input.len) return o.replace();
        const trail = input[i];
        i += 1;
        if ((trail >= 0x40 and trail <= 0x7E) or (trail >= 0x80 and trail <= 0xFC)) {
            const offset: u32 = if (trail < 0x7F) 0x40 else 0x41;
            const lead_offset: u32 = if (lead < 0xA0) 0x81 else 0xC1;
            const pointer = (@as(u32, lead) - lead_offset) * 188 + trail - offset;
            if (pointer >= 8836 and pointer <= 10715) {
                try o.codePoint(@intCast(0xE000 - 8836 + pointer));
                continue;
            }
            if (indexPoint(&cjk.jis0208, pointer)) |cp| {
                try o.codePoint(cp);
                continue;
            }
        }
        if (trail < 0x80) i -= 1;
        try o.replace();
    }
}

/// EUC-KR's decoder: a lead and a trail byte.
fn decodeEucKr(o: *Out, input: []const u8) Error!void {
    var i: usize = 0;
    while (i < input.len) {
        const lead = input[i];
        if (lead < 0x80) {
            const end = asciiEnd(input, i);
            try o.bytes(input[i..end]);
            i = end;
            continue;
        }
        i += 1;
        if (lead == 0x80 or lead == 0xFF) {
            try o.replace();
            continue;
        }
        if (i >= input.len) return o.replace();
        const trail = input[i];
        i += 1;
        if (trail >= 0x41 and trail <= 0xFE) {
            if (indexPoint(&cjk.euc_kr, (@as(u32, lead) - 0x81) * 190 + trail - 0x41)) |cp| {
                try o.codePoint(cp);
                continue;
            }
        }
        if (trail < 0x80) i -= 1;
        try o.replace();
    }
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

/// `bytes` decoded in `encoding` held against `text`.
fn expectDecoded(text: []const u8, bytes: []const u8, encoding: Encoding) !void {
    const got = try decoded(bytes, encoding);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(text, got);
}

test "Shift_JIS: two bytes, the half-width katakana, the user-defined area, and its errors" {
    try expectDecoded("\u{65E5}\u{672C}\u{8A9E}a\n\u{FF71}\\\u{80}", "\x93\xFA\x96\x7B\x8C\xEAa\r\n\xB1\x5C\x80", .shift_jis);
    // Pointer 8836, the user-defined area's first: U+E000.
    try expectDecoded("\u{E000}", "\xF0\x40", .shift_jis);
    // A trail that is ASCII and no trail is read again; one that is not
    // goes with the error. A lead at the end is one.
    try expectDecoded("\u{FFFD} \u{FFFD}\u{FFFD}", "\x81\x20\x81\xFF\x81", .shift_jis);
    try expectDecoded("\u{FFFD}\u{FFFD}", "\xA0\xFD", .shift_jis);
    // A pointer the index has no code point for (0x85 0x40, 752).
    try expectDecoded("\u{FFFD}@", "\x85\x40", .shift_jis);
}

test "EUC-JP: JIS X 0208, the half-width katakana, JIS X 0212, and its errors" {
    try expectDecoded("\u{65E5}\u{672C}\u{FF71}\u{2D8}", "\xC6\xFC\xCB\xDC\x8E\xB1\x8F\xA2\xAF", .euc_jp);
    try expectDecoded("\u{FFFD}A\u{FFFD}", "\x8E\x41\x8F\xA2", .euc_jp);
    try expectDecoded("\u{FFFD}\u{FFFD}", "\x80\xA1", .euc_jp);
}

test "ISO-2022-JP: escapes to JIS X 0208, Roman and katakana, and its errors" {
    try expectDecoded("a\u{65E5}\u{672C}\u{A5}\u{203E}\u{FF71}b", "a\x1B$BF|K\\\x1B(J\\~\x1B(I1\x1B(Bb", .iso_2022_jp);
    // Two escapes with nothing between: the second an error.
    try expectDecoded("\u{FFFD}a", "\x1B(B\x1B(Ba", .iso_2022_jp);
    // An escape that is none: its bytes read again.
    try expectDecoded("\u{FFFD}x\u{FFFD}(x\u{FFFD}$", "\x1Bx\x1B(x\x1B$", .iso_2022_jp);
    // A lead at the end, a byte that is no lead, a byte past ASCII.
    try expectDecoded("\u{FFFD}", "\x1B$BF", .iso_2022_jp);
    try expectDecoded("\u{FFFD}", "\x1B$B\x0A", .iso_2022_jp);
    try expectDecoded("\u{FFFD}\u{FFFD}", "\x0E\x80", .iso_2022_jp);
}

test "gb18030 and GBK: one, two and four bytes, and their errors" {
    try expectDecoded("\u{4E2D}\u{6587}\u{20AC}", "\xD6\xD0\xCE\xC4\x80", .gb18030);
    try expectDecoded("\u{4E2D}\u{6587}\u{20AC}", "\xD6\xD0\xCE\xC4\x80", .gbk);
    // Four bytes: the first range's start, the BMP's last, the planes'
    // first and last, and pointer 7457.
    try expectDecoded("\u{80}\u{FFFF}\u{10000}\u{10FFFF}\u{E7C7}", "\x81\x30\x81\x30\x84\x31\xA4\x39\x90\x30\x81\x30\xE3\x32\x9A\x35\x81\x35\xF4\x37", .gbk);
    // Past the BMP's and short of the planes', past U+10FFFF.
    try expectDecoded("\u{FFFD}\u{FFFD}", "\x84\x31\xA5\x30\xE3\x32\x9A\x36", .gb18030);
    // A third or a fourth byte that does not go on: the bytes after the
    // first read again.
    try expectDecoded("\u{FFFD}0 ", "\x81\x30\x20", .gb18030);
    try expectDecoded("\u{FFFD}0\u{FFFD} ", "\x81\x30\x81\x20", .gb18030);
    // 0xFF, which is no lead; three bytes of four, then the end: one
    // error; a lead at the end.
    try expectDecoded("\u{FFFD}\u{FFFD}", "\xFF\x81\x30\x81", .gb18030);
    try expectDecoded("a\u{FFFD}", "a\x81", .gb18030);
}

test "Big5: two bytes, a plane 2 ideograph, the four pairs, and its errors" {
    try expectDecoded("\u{4E2D}\u{6587}\u{27267}\u{CA}\u{304}\u{EA}\u{30C}", "\xA4\xA4\xA4\xE5\x87\x45\x88\x62\x88\xA5", .big5);
    try expectDecoded("\u{FFFD} \u{FFFD}\u{FFFD}", "\x81\x20\x80\xFF", .big5);
    try expectDecoded("\u{FFFD}", "\xA4", .big5);
}

test "EUC-KR: two bytes and its errors" {
    try expectDecoded("\u{D55C}\u{AD6D}", "\xC7\xD1\xB1\xB9", .euc_kr);
    try expectDecoded("\u{FFFD} \u{FFFD}\u{FFFD}", "\x81\x20\x80\xC7", .euc_kr);
    // A pointer the index has no code point for (13680, in the row of
    // the user-defined characters), its ASCII trail read again.
    try expectDecoded("\u{FFFD}A", "\xC9\x41", .euc_kr);
}
