// SPDX-License-Identifier: MIT
//! The tokenizer of CSS Syntax 3 ("tokenization"): the text `input.zig`
//! made, read into tokens one at a time.
//!
//! The text is UTF-8, whole, without CR, FF or NUL, so a byte is enough
//! to decide on: everything CSS gives a meaning is ASCII, and a byte from
//! 0x80 up belongs to a character past ASCII, which counts as a letter
//! of a name, as css-parsing-tests expects. A name, a string or a URL is
//! the part of the text it is written in, unless an escape in it makes
//! it other than it is written: then it is decoded into the pool, after
//! the text (`Text`).
//!
//! The tokens are the standard's. A `unicode-range` comes only on
//! request, for the descriptor of that name. The match tokens of the
//! first drafts (`~=`, `|=`, `||` ...) are no tokens any more: a selector
//! reads them as two delims written right one after the other.

const std = @import("std");
const numeral = @import("numeral");
const utf8 = @import("sdk").utility.utf8;
const memory_zig = @import("memory.zig");
const Memory = memory_zig.Memory;
const List = memory_zig.List;

pub const Kind = enum(u8) {
    ident,
    function,
    at_keyword,
    hash,
    string,
    bad_string,
    url,
    bad_url,
    delim,
    number,
    percentage,
    dimension,
    unicode_range,
    whitespace,
    cdo,
    cdc,
    colon,
    semicolon,
    comma,
    open_square,
    close_square,
    open_paren,
    close_paren,
    open_curly,
    close_curly,
    eof,
};

pub const Flags = packed struct(u8) {
    /// A hash whose value would start a name, of the type "id", which an
    /// ID selector needs.
    id: bool = false,
    /// A number written without a point or an exponent, of the type
    /// "integer".
    integer: bool = false,
    /// A string or a URL the text ended in before its end; a block or a
    /// function the text ended in before its closing.
    unclosed: bool = false,
    /// A dimension of Blink's `__qem` in a user agent's sheet, read as
    /// `em` (its unit's name made `em`): a quirky margin's (1.44,
    /// `css.MarginQuirk`); its `-internal-quirk-inherit`, read as
    /// `currentcolor`: a colour as the body's (r36).
    quirky: bool = false,
    _: u4 = 0,
};

/// Text a token's value is: a part of the text, or - when escapes were
/// decoded - of the pool after it. An offset from the text's length up
/// is in the pool.
pub const Text = struct {
    start: u32 = 0,
    len: u32 = 0,

    pub fn slice(t: Text, text: []const u8, pool: []const u8) []const u8 {
        if (t.start >= text.len) return pool[t.start - text.len ..][0..t.len];
        return text[t.start..][0..t.len];
    }
};

/// A token; and in a list of component values (`syntax.zig`), a value:
/// a token, or a function or block with the values in it after it.
pub const Token = struct {
    /// A number's value; a unicode-range's first code point.
    number: f64 = 0,
    /// An ident's, function's or at-keyword's name, a hash's, string's or
    /// URL's value, a dimension's unit, a delim's character.
    value: Text = .{},
    /// Where it starts and ends in the text. A function's or block's
    /// spans it all, its closing too.
    from: u32,
    to: u32,
    /// A number's, percentage's or dimension's numeric part as written:
    /// the first `repr` bytes of it. A unicode-range's last code point.
    repr: u32 = 0,
    /// In a list of component values, the index past the values in a
    /// function or block; a token's own index plus one.
    end: u32 = 0,
    kind: Kind,
    flags: Flags = .{},
};

pub const Error = error{OutOfMemory};

pub const Tokenizer = struct {
    /// UTF-8, whole, without CR, FF or NUL (`input.zig`).
    text: []const u8,
    at: usize = 0,
    memory: Memory,
    /// Where values with escapes are decoded into.
    pool: *List(u8),
    /// Whether `U+` starts a unicode-range: in the value of a
    /// `unicode-range` descriptor only.
    unicode_ranges: bool = false,

    /// The next token; `.eof` at the end, and again after it.
    pub fn next(t: *Tokenizer) Error!Token {
        t.skipComments();
        const from = t.at;
        if (t.at >= t.text.len) return t.make(.eof, from);
        const c = t.text[t.at];
        switch (c) {
            '\n', '\t', ' ' => {
                while (t.at < t.text.len and isWhitespace(t.text[t.at])) t.at += 1;
                return t.make(.whitespace, from);
            },
            '"', '\'' => return t.string(c),
            '#' => {
                if (isNameChar(t.peek(1)) or validEscape(t.peek(1), t.peek(2))) {
                    t.at += 1;
                    var token = t.make(.hash, from);
                    token.flags.id = startsName(t.peek(0), t.peek(1), t.peek(2));
                    token.value = try t.name();
                    token.to = @intCast(t.at);
                    return token;
                }
                return t.one(.delim);
            },
            '(' => return t.one(.open_paren),
            ')' => return t.one(.close_paren),
            '+', '.' => {
                if (startsNumber(c, t.peek(1), t.peek(2))) return t.numeric();
                return t.one(.delim);
            },
            ',' => return t.one(.comma),
            '-' => {
                if (startsNumber(c, t.peek(1), t.peek(2))) return t.numeric();
                if (t.peek(1) == '-' and t.peek(2) == '>') {
                    t.at += 3;
                    return t.make(.cdc, from);
                }
                if (startsName(c, t.peek(1), t.peek(2))) return t.identLike();
                return t.one(.delim);
            },
            ':' => return t.one(.colon),
            ';' => return t.one(.semicolon),
            '<' => {
                if (t.peek(1) == '!' and t.peek(2) == '-' and t.peek(3) == '-') {
                    t.at += 4;
                    return t.make(.cdo, from);
                }
                return t.one(.delim);
            },
            '@' => {
                if (startsName(t.peek(1), t.peek(2), t.peek(3))) {
                    t.at += 1;
                    var token = t.make(.at_keyword, from);
                    token.value = try t.name();
                    token.to = @intCast(t.at);
                    return token;
                }
                return t.one(.delim);
            },
            '[' => return t.one(.open_square),
            '\\' => {
                if (validEscape(c, t.peek(1))) return t.identLike();
                return t.one(.delim);
            },
            ']' => return t.one(.close_square),
            '{' => return t.one(.open_curly),
            '}' => return t.one(.close_curly),
            '0'...'9' => return t.numeric(),
            'U', 'u' => {
                if (t.unicode_ranges and t.peek(1) == '+' and (t.peek(2) == '?' or isHex(t.peek(2)))) return t.unicodeRange();
                return t.identLike();
            },
            else => {
                if (isNameStart(c)) return t.identLike();
                return t.one(.delim);
            },
        }
    }

    /// The byte `ahead` past the one the tokenizer is at; 0 past the end,
    /// which the text holds nowhere else.
    fn peek(t: *const Tokenizer, ahead: usize) u8 {
        return if (t.at + ahead < t.text.len) t.text[t.at + ahead] else 0;
    }

    fn make(t: *const Tokenizer, kind: Kind, from: usize) Token {
        return .{ .kind = kind, .from = @intCast(from), .to = @intCast(t.at) };
    }

    /// A token of the one byte the tokenizer is at, its value that byte.
    fn one(t: *Tokenizer, kind: Kind) Token {
        const from = t.at;
        t.at += 1;
        var token = t.make(kind, from);
        token.value = .{ .start = @intCast(from), .len = 1 };
        return token;
    }

    fn skipComments(t: *Tokenizer) void {
        while (t.peek(0) == '/' and t.peek(1) == '*') {
            const close = std.mem.indexOfPos(u8, t.text, t.at + 2, "*/") orelse {
                t.at = t.text.len;
                return;
            };
            t.at = close + 2;
        }
    }

    fn span(start: usize, end: usize) Text {
        return .{ .start = @intCast(start), .len = @intCast(end - start) };
    }

    /// What was decoded into the pool from `start` on, as a value.
    fn pooled(t: *const Tokenizer, start: usize) Text {
        return .{ .start = @intCast(t.text.len + start), .len = @intCast(t.pool.len - start) };
    }

    fn poolBytes(t: *Tokenizer, bytes: []const u8) Error!void {
        if (!t.pool.appendSlice(t.memory, bytes)) return error.OutOfMemory;
    }

    fn poolChar(t: *Tokenizer, char: u32) Error!void {
        var bytes: [4]u8 = undefined;
        try t.poolBytes(bytes[0..utf8.encode(char, &bytes)]);
    }

    /// The escape after the backslash the tokenizer has passed, decoded
    /// into the pool ("consume an escaped code point"): up to six hex digits and one white space
    /// after them, or the character itself. Zero, a surrogate and what
    /// is past U+10FFFF become U+FFFD, and so does a backslash at the
    /// end.
    fn escape(t: *Tokenizer) Error!void {
        if (t.at >= t.text.len) return t.poolChar(utf8.replacement);
        const c = t.text[t.at];
        if (isHex(c)) {
            var char: u32 = 0;
            var digits: usize = 0;
            while (digits < 6 and isHex(t.peek(0))) : (digits += 1) {
                char = char * 16 + hexValue(t.peek(0));
                t.at += 1;
            }
            if (isWhitespace(t.peek(0))) t.at += 1;
            if (char == 0 or (char >= 0xD800 and char <= 0xDFFF) or char > utf8.last) char = utf8.replacement;
            return t.poolChar(char);
        }
        const length = charLength(c);
        try t.poolBytes(t.text[t.at..][0..length]);
        t.at += length;
    }

    /// An escape passed over, as `escape` reads it.
    fn skipEscape(t: *Tokenizer) void {
        if (t.at >= t.text.len) return;
        if (isHex(t.text[t.at])) {
            var digits: usize = 0;
            while (digits < 6 and isHex(t.peek(0))) : (digits += 1) t.at += 1;
            if (isWhitespace(t.peek(0))) t.at += 1;
            return;
        }
        t.at += charLength(t.text[t.at]);
    }

    /// A name: name characters and escapes, as many as follow ("consume an ident sequence").
    fn name(t: *Tokenizer) Error!Text {
        const start = t.at;
        while (t.at < t.text.len and isNameChar(t.text[t.at])) t.at += 1;
        if (!validEscape(t.peek(0), t.peek(1))) return span(start, t.at);
        const pool_start = t.pool.len;
        try t.poolBytes(t.text[start..t.at]);
        while (t.at < t.text.len) {
            const c = t.text[t.at];
            if (isNameChar(c)) {
                const run = t.at;
                while (t.at < t.text.len and isNameChar(t.text[t.at])) t.at += 1;
                try t.poolBytes(t.text[run..t.at]);
            } else if (validEscape(c, t.peek(1))) {
                t.at += 1;
                try t.escape();
            } else break;
        }
        return t.pooled(pool_start);
    }

    /// An ident, a function, or a url ("consume an ident-like token").
    fn identLike(t: *Tokenizer) Error!Token {
        const from = t.at;
        const value = try t.name();
        var token = t.make(.ident, from);
        token.value = value;
        if (t.peek(0) == '(') {
            t.at += 1;
            token.kind = .function;
            if (std.ascii.eqlIgnoreCase(value.slice(t.text, t.pool.items()), "url")) {
                while (isWhitespace(t.peek(0)) and isWhitespace(t.peek(1))) t.at += 1;
                const first = t.peek(0);
                const quoted = first == '"' or first == '\'' or
                    (isWhitespace(first) and (t.peek(1) == '"' or t.peek(1) == '\''));
                if (!quoted) return t.url(from);
            }
        }
        token.to = @intCast(t.at);
        return token;
    }

    /// A string to its closing quote ("consume a string token"); a bad string where a
    /// line ends inside it, the line end left for the next token.
    fn string(t: *Tokenizer, ending: u8) Error!Token {
        const from = t.at;
        t.at += 1;
        const start = t.at;
        var token = t.make(.string, from);
        while (t.at < t.text.len) {
            const c = t.text[t.at];
            if (c == ending) {
                token.value = span(start, t.at);
                t.at += 1;
                token.to = @intCast(t.at);
                return token;
            }
            if (c == '\n') {
                token.kind = .bad_string;
                token.to = @intCast(t.at);
                return token;
            }
            if (c == '\\') break;
            t.at += 1;
        }
        if (t.at >= t.text.len) {
            token.value = span(start, t.at);
            token.flags.unclosed = true;
            token.to = @intCast(t.at);
            return token;
        }
        const pool_start = t.pool.len;
        try t.poolBytes(t.text[start..t.at]);
        while (t.at < t.text.len) {
            const c = t.text[t.at];
            if (c == ending) {
                t.at += 1;
                token.value = t.pooled(pool_start);
                token.to = @intCast(t.at);
                return token;
            }
            if (c == '\n') {
                t.pool.len = pool_start;
                token.kind = .bad_string;
                token.to = @intCast(t.at);
                return token;
            }
            if (c == '\\') {
                t.at += 1;
                if (t.at >= t.text.len) break;
                if (t.text[t.at] == '\n') {
                    t.at += 1;
                    continue;
                }
                try t.escape();
                continue;
            }
            const run = t.at;
            while (t.at < t.text.len and t.text[t.at] != ending and t.text[t.at] != '\n' and t.text[t.at] != '\\') t.at += 1;
            try t.poolBytes(t.text[run..t.at]);
        }
        token.value = t.pooled(pool_start);
        token.flags.unclosed = true;
        token.to = @intCast(t.at);
        return token;
    }

    /// A URL written without quotes, after `url(` and what white space
    /// followed it ("consume a url token"); a bad URL where a quote, a parenthesis, a
    /// control or white space inside it breaks it.
    fn url(t: *Tokenizer, from: usize) Error!Token {
        while (isWhitespace(t.peek(0))) t.at += 1;
        const start = t.at;
        var pool_start: ?usize = null;
        var token = t.make(.url, from);
        while (true) {
            if (t.at >= t.text.len) {
                token.value = if (pool_start) |pooled_at| t.pooled(pooled_at) else span(start, t.at);
                token.flags.unclosed = true;
                break;
            }
            const c = t.text[t.at];
            switch (c) {
                ')' => {
                    token.value = if (pool_start) |pooled_at| t.pooled(pooled_at) else span(start, t.at);
                    t.at += 1;
                    break;
                },
                '\n', '\t', ' ' => {
                    const value_end = t.at;
                    while (isWhitespace(t.peek(0))) t.at += 1;
                    if (t.at < t.text.len and t.text[t.at] != ')') return t.badUrl(from, pool_start);
                    token.value = if (pool_start) |pooled_at| t.pooled(pooled_at) else span(start, value_end);
                    if (t.at < t.text.len) t.at += 1 else token.flags.unclosed = true;
                    break;
                },
                '"', '\'', '(' => return t.badUrl(from, pool_start),
                '\\' => {
                    if (!validEscape(c, t.peek(1))) return t.badUrl(from, pool_start);
                    if (pool_start == null) {
                        pool_start = t.pool.len;
                        try t.poolBytes(t.text[start..t.at]);
                    }
                    t.at += 1;
                    try t.escape();
                },
                else => {
                    if (isNonPrintable(c)) return t.badUrl(from, pool_start);
                    if (pool_start != null) try t.poolBytes(t.text[t.at..][0..1]);
                    t.at += 1;
                },
            }
        }
        token.to = @intCast(t.at);
        return token;
    }

    /// What is left of a bad URL passed over, to its `)` or the end
    /// ("consume the remnants of a bad url"); what was decoded of it given back.
    fn badUrl(t: *Tokenizer, from: usize, pool_start: ?usize) Token {
        if (pool_start) |start| t.pool.len = start;
        while (t.at < t.text.len) {
            const c = t.text[t.at];
            if (c == ')') {
                t.at += 1;
                break;
            }
            if (validEscape(c, t.peek(1))) {
                t.at += 1;
                t.skipEscape();
            } else t.at += 1;
        }
        return t.make(.bad_url, from);
    }

    /// A number, percentage or dimension ("consume a numeric token").
    fn numeric(t: *Tokenizer) Error!Token {
        const from = t.at;
        var integer = true;
        if (t.peek(0) == '+' or t.peek(0) == '-') t.at += 1;
        while (isDigit(t.peek(0))) t.at += 1;
        if (t.peek(0) == '.' and isDigit(t.peek(1))) {
            integer = false;
            t.at += 1;
            while (isDigit(t.peek(0))) t.at += 1;
        }
        if (t.peek(0) == 'e' or t.peek(0) == 'E') {
            const signed = t.peek(1) == '+' or t.peek(1) == '-';
            if (isDigit(t.peek(1)) or (signed and isDigit(t.peek(2)))) {
                integer = false;
                t.at += if (signed) 2 else 1;
                while (isDigit(t.peek(0))) t.at += 1;
            }
        }
        var token = t.make(.number, from);
        token.repr = @intCast(t.at - from);
        token.number = toNumber(t.text[from..t.at]);
        token.flags.integer = integer;
        if (startsName(t.peek(0), t.peek(1), t.peek(2))) {
            token.kind = .dimension;
            token.value = try t.name();
        } else if (t.peek(0) == '%') {
            token.kind = .percentage;
            t.at += 1;
        }
        token.to = @intCast(t.at);
        return token;
    }

    /// `U+` and up to six hex digits or question marks, and a second
    /// number after a hyphen (CSS Syntax 3, 2021: "consume a
    /// unicode-range token").
    fn unicodeRange(t: *Tokenizer) Token {
        const from = t.at;
        t.at += 2;
        var first: u32 = 0;
        var digits: u5 = 0;
        while (digits < 6 and isHex(t.peek(0))) : (digits += 1) {
            first = first * 16 + hexValue(t.peek(0));
            t.at += 1;
        }
        var questions: u5 = 0;
        while (digits + questions < 6 and t.peek(0) == '?') : (questions += 1) t.at += 1;
        var token = t.make(.unicode_range, from);
        if (questions > 0) {
            const shift: u5 = questions * 4;
            token.number = @floatFromInt(first << shift);
            token.repr = (first << shift) | ((@as(u32, 1) << shift) - 1);
            return token;
        }
        var last = first;
        if (t.peek(0) == '-' and isHex(t.peek(1))) {
            t.at += 1;
            last = 0;
            digits = 0;
            while (digits < 6 and isHex(t.peek(0))) : (digits += 1) {
                last = last * 16 + hexValue(t.peek(0));
                t.at += 1;
            }
        }
        token.number = @floatFromInt(first);
        token.repr = last;
        token.to = @intCast(t.at);
        return token;
    }
};

/// The value of a number as written ("convert a string to a number"), as near as a double
/// comes (numeral.library reads it); past the doubles' range, the largest.
pub fn toNumber(repr: []const u8) f64 {
    const number = numeral.read(repr) orelse return 0;
    if (std.math.isInf(number)) return std.math.copysign(std.math.floatMax(f64), number);
    return number;
}

pub fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

pub fn isHex(c: u8) bool {
    return isDigit(c) or (c >= 'a' and c <= 'f') or (c >= 'A' and c <= 'F');
}

pub fn hexValue(c: u8) u32 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        else => c - 'A' + 10,
    };
}

pub fn isWhitespace(c: u8) bool {
    return c == '\n' or c == '\t' or c == ' ';
}

/// A letter, `_`, or a byte of a character past ASCII.
pub fn isNameStart(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or c == '_' or c >= 0x80;
}

pub fn isNameChar(c: u8) bool {
    return isNameStart(c) or isDigit(c) or c == '-';
}

fn isNonPrintable(c: u8) bool {
    return c <= 0x08 or c == 0x0B or (c >= 0x0E and c <= 0x1F) or c == 0x7F;
}

/// Whether a backslash and the character after it are an escape
/// ("check if two code points are a valid escape"): a backslash at the very end is one too.
pub fn validEscape(first: u8, second: u8) bool {
    return first == '\\' and second != '\n';
}

/// Whether three characters start a name ("check if three code points
/// would start an ident sequence").
pub fn startsName(first: u8, second: u8, third: u8) bool {
    if (first == '-') return isNameStart(second) or second == '-' or validEscape(second, third);
    if (isNameStart(first)) return true;
    return validEscape(first, second);
}

/// Whether three characters start a number ("check if three code points
/// would start a number").
pub fn startsNumber(first: u8, second: u8, third: u8) bool {
    if (first == '+' or first == '-') return isDigit(second) or (second == '.' and isDigit(third));
    if (first == '.') return isDigit(second);
    return isDigit(first);
}

/// The bytes of the UTF-8 character `lead` starts.
fn charLength(lead: u8) usize {
    if (lead < 0xC0) return 1;
    if (lead < 0xE0) return 2;
    if (lead < 0xF0) return 3;
    return 4;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_zig.test_memory;

fn expectKinds(text: []const u8, kinds: []const Kind) !void {
    var pool: List(u8) = .{};
    defer pool.deinit(test_memory);
    var tokenizer = Tokenizer{ .text = text, .memory = test_memory, .pool = &pool };
    for (kinds) |kind| try testing.expectEqual(kind, (try tokenizer.next()).kind);
    try testing.expectEqual(Kind.eof, (try tokenizer.next()).kind);
}

test "the kinds of tokens" {
    try expectKinds("a{b:1px}", &.{ .ident, .open_curly, .ident, .colon, .dimension, .close_curly });
    try expectKinds("url( x ) url('x')", &.{ .url, .whitespace, .function, .string, .close_paren });
    try expectKinds("<!-- --> #a #1 @b -c --d 5% .5 +.5", &.{ .cdo, .whitespace, .cdc, .whitespace, .hash, .whitespace, .hash, .whitespace, .at_keyword, .whitespace, .ident, .whitespace, .ident, .whitespace, .percentage, .whitespace, .number, .whitespace, .number });
    // A line end breaks a string; the quote at the end opens one more.
    try expectKinds("'a\nb'", &.{ .bad_string, .whitespace, .ident, .string });
    try expectKinds("url(a\"b) x", &.{ .bad_url, .whitespace, .ident });
    try expectKinds("/* a */ /* b", &.{.whitespace});
}

test "an escape is decoded into the pool, a plain name is not" {
    var pool: List(u8) = .{};
    defer pool.deinit(test_memory);
    const text = "plain \\66 oo\\\"";
    var tokenizer = Tokenizer{ .text = text, .memory = test_memory, .pool = &pool };
    const plain = try tokenizer.next();
    try testing.expect(plain.value.start < text.len);
    try testing.expectEqualStrings("plain", plain.value.slice(text, pool.items()));
    _ = try tokenizer.next();
    const escaped = try tokenizer.next();
    try testing.expect(escaped.value.start >= text.len);
    try testing.expectEqualStrings("foo\"", escaped.value.slice(text, pool.items()));
}

test "numbers keep how they were written" {
    var pool: List(u8) = .{};
    defer pool.deinit(test_memory);
    const text = "+.5e1px 1e999";
    var tokenizer = Tokenizer{ .text = text, .memory = test_memory, .pool = &pool };
    const dimension = try tokenizer.next();
    try testing.expectEqual(Kind.dimension, dimension.kind);
    try testing.expectEqual(@as(f64, 5), dimension.number);
    try testing.expectEqualStrings("+.5e1", text[dimension.from..][0..dimension.repr]);
    try testing.expectEqualStrings("px", dimension.value.slice(text, pool.items()));
    try testing.expect(!dimension.flags.integer);
    _ = try tokenizer.next();
    try testing.expectEqual(std.math.floatMax(f64), (try tokenizer.next()).number);
}
