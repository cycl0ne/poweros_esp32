// SPDX-License-Identifier: MIT
//! A sheet's bytes made the text the tokenizer reads (CSS Syntax 3 §3).
//!
//! The encoding is found as the standard finds it: a byte order mark
//! first, then the label the protocol gave (HTTP's `charset`), then an
//! `@charset "..."` written exactly so at the very start, then the
//! encoding of the document that refers to the sheet, then UTF-8. The
//! bytes are decoded as the Encoding Standard decodes them - a byte that
//! is no UTF-8 one U+FFFD, a sequence broken off one U+FFFD and the byte
//! that broke it read again - and the text is preprocessed: CR LF, CR
//! and FF made LF, NUL made U+FFFD.
//!
//! What comes out is UTF-8 that is whole from first to last, without CR,
//! FF or NUL. The tokenizer then decodes nothing: everything CSS gives a
//! meaning is ASCII, and a byte from 0x80 up belongs to a character past
//! it, which CSS counts as a letter of a name.
//!
//! The encodings read are UTF-8, UTF-16 in either order and windows-1252
//! (which the labels Latin-1 and ASCII name too). The Encoding Standard's
//! other single-byte encodings come with its tables (the plan's row 3);
//! until then their labels are not known, and a sheet that names one is
//! read as the next step finds.

const std = @import("std");
const utf8 = @import("sdk").utility.utf8;
const memory_zig = @import("memory.zig");
const Memory = memory_zig.Memory;
const List = memory_zig.List;

pub const Encoding = enum {
    utf8,
    utf16le,
    utf16be,
    windows1252,

    /// The name the Encoding Standard gives it.
    pub fn name(encoding: Encoding) []const u8 {
        return switch (encoding) {
            .utf8 => "utf-8",
            .utf16le => "utf-16le",
            .utf16be => "utf-16be",
            .windows1252 => "windows-1252",
        };
    }
};

const Label = struct { label: []const u8, encoding: Encoding };

/// The Encoding Standard's labels of the encodings read here.
const labels = [_]Label{
    .{ .label = "unicode-1-1-utf-8", .encoding = .utf8 },
    .{ .label = "unicode11utf8", .encoding = .utf8 },
    .{ .label = "unicode20utf8", .encoding = .utf8 },
    .{ .label = "utf-8", .encoding = .utf8 },
    .{ .label = "utf8", .encoding = .utf8 },
    .{ .label = "x-unicode20utf8", .encoding = .utf8 },
    .{ .label = "unicodefffe", .encoding = .utf16be },
    .{ .label = "utf-16be", .encoding = .utf16be },
    .{ .label = "csunicode", .encoding = .utf16le },
    .{ .label = "iso-10646-ucs-2", .encoding = .utf16le },
    .{ .label = "ucs-2", .encoding = .utf16le },
    .{ .label = "unicode", .encoding = .utf16le },
    .{ .label = "unicodefeff", .encoding = .utf16le },
    .{ .label = "utf-16", .encoding = .utf16le },
    .{ .label = "utf-16le", .encoding = .utf16le },
    .{ .label = "ansi_x3.4-1968", .encoding = .windows1252 },
    .{ .label = "ascii", .encoding = .windows1252 },
    .{ .label = "cp1252", .encoding = .windows1252 },
    .{ .label = "cp819", .encoding = .windows1252 },
    .{ .label = "csisolatin1", .encoding = .windows1252 },
    .{ .label = "ibm819", .encoding = .windows1252 },
    .{ .label = "iso-8859-1", .encoding = .windows1252 },
    .{ .label = "iso-ir-100", .encoding = .windows1252 },
    .{ .label = "iso8859-1", .encoding = .windows1252 },
    .{ .label = "iso88591", .encoding = .windows1252 },
    .{ .label = "iso_8859-1", .encoding = .windows1252 },
    .{ .label = "iso_8859-1:1987", .encoding = .windows1252 },
    .{ .label = "l1", .encoding = .windows1252 },
    .{ .label = "latin1", .encoding = .windows1252 },
    .{ .label = "us-ascii", .encoding = .windows1252 },
    .{ .label = "windows-1252", .encoding = .windows1252 },
    .{ .label = "x-cp1252", .encoding = .windows1252 },
};

/// The encoding a label names, as the Encoding Standard's "get an
/// encoding" finds it: ASCII white space around it passed over, letters
/// of either case. Null for a label not known here.
pub fn encodingOf(label: []const u8) ?Encoding {
    const trimmed = std.mem.trim(u8, label, "\t\n\x0C\r ");
    for (labels) |known| {
        if (std.ascii.eqlIgnoreCase(trimmed, known.label)) return known.encoding;
    }
    return null;
}

/// What the sheet's bytes came with, besides themselves.
pub const Source = struct {
    /// The label the protocol gave for the sheet: HTTP's `charset`.
    protocol: ?[]const u8 = null,
    /// The label of the encoding of the document that refers to the
    /// sheet.
    environment: ?[]const u8 = null,
};

/// The encoding the bytes are read in when they start with no byte
/// order mark (CSS Syntax 3 §3.2, "determine the fallback encoding").
pub fn fallback(bytes: []const u8, source: Source) Encoding {
    if (source.protocol) |label| {
        if (encodingOf(label)) |encoding| return encoding;
    }
    if (charsetLabel(bytes)) |label| {
        if (encodingOf(label)) |encoding| return switch (encoding) {
            // An @charset is read in an encoding that ASCII is ASCII in,
            // so one that says UTF-16 says what it is not.
            .utf16le, .utf16be => .utf8,
            else => encoding,
        };
    }
    if (source.environment) |label| {
        if (encodingOf(label)) |encoding| return encoding;
    }
    return .utf8;
}

/// The label of the `@charset "...";` the bytes start with, written
/// exactly so and ended within their first 1024 bytes; null without one.
fn charsetLabel(bytes: []const u8) ?[]const u8 {
    const opening = "@charset \"";
    if (!std.mem.startsWith(u8, bytes, opening)) return null;
    const limit = @min(bytes.len, 1024);
    var at = opening.len;
    while (at < limit) : (at += 1) {
        switch (bytes[at]) {
            '"' => {
                if (at + 1 < limit and bytes[at + 1] == ';') return bytes[opening.len..at];
                return null;
            },
            ';' => return null,
            else => {},
        }
    }
    return null;
}

/// A sheet's text, decoded and preprocessed.
pub const Text = struct {
    /// UTF-8, whole; no CR, FF or NUL. The caller's, in the memory given.
    text: []u8,
    /// What the bytes were read as.
    encoding: Encoding,
};

/// A sheet's bytes decoded and preprocessed into memory of their own.
pub fn decode(memory: Memory, bytes: []const u8, source: Source) error{OutOfMemory}!Text {
    var out = Out{ .memory = memory };
    errdefer out.list.deinit(memory);
    var encoding = fallback(bytes, source);
    var rest = bytes;
    if (std.mem.startsWith(u8, bytes, utf8.byte_order_mark)) {
        encoding = .utf8;
        rest = bytes[3..];
    } else if (std.mem.startsWith(u8, bytes, "\xFE\xFF")) {
        encoding = .utf16be;
        rest = bytes[2..];
    } else if (std.mem.startsWith(u8, bytes, "\xFF\xFE")) {
        encoding = .utf16le;
        rest = bytes[2..];
    }
    switch (encoding) {
        .utf8 => try out.fromUtf8(rest),
        .utf16le => try out.fromUtf16(rest, false),
        .utf16be => try out.fromUtf16(rest, true),
        .windows1252 => for (rest) |byte| try out.put(utf8.cp1252(byte)),
    }
    return .{ .text = try out.finish(), .encoding = encoding };
}

/// Text that is already characters - a `style` attribute, a string a
/// program gives - as UTF-8 preprocessed into memory of its own. No
/// byte order mark is looked for: U+FEFF here is a character.
pub fn fromText(memory: Memory, text: []const u8) error{OutOfMemory}![]u8 {
    var out = Out{ .memory = memory };
    errdefer out.list.deinit(memory);
    try out.fromUtf8(text);
    return out.finish();
}

/// Where the text is written, preprocessed as it goes.
const Out = struct {
    memory: Memory,
    list: List(u8) = .{},
    /// The last character was a CR, made LF: an LF after it is dropped.
    cr: bool = false,

    fn put(out: *Out, char: u32) error{OutOfMemory}!void {
        var c = char;
        if (out.cr) {
            out.cr = false;
            if (c == '\n') return;
        }
        switch (c) {
            '\r' => {
                out.cr = true;
                c = '\n';
            },
            0x0C => c = '\n',
            0 => c = utf8.replacement,
            else => {},
        }
        if (c < 0x80) {
            if (!out.list.append(out.memory, @intCast(c))) return error.OutOfMemory;
            return;
        }
        var bytes: [4]u8 = undefined;
        const length = utf8.encode(c, &bytes);
        if (!out.list.appendSlice(out.memory, bytes[0..length])) return error.OutOfMemory;
    }

    /// UTF-8 as the Encoding Standard decodes it: a byte that starts no
    /// character one U+FFFD; a sequence broken off one U+FFFD for what
    /// there was of it, and the byte that broke it read again.
    fn fromUtf8(out: *Out, bytes: []const u8) error{OutOfMemory}!void {
        if (!out.list.reserve(out.memory, bytes.len)) return error.OutOfMemory;
        var at: usize = 0;
        while (at < bytes.len) {
            const lead = bytes[at];
            if (lead < 0x80) {
                try out.put(lead);
                at += 1;
                continue;
            }
            var follow: usize = 0;
            var low: u8 = 0x80;
            var high: u8 = 0xBF;
            switch (lead) {
                0xC2...0xDF => follow = 1,
                0xE0 => {
                    follow = 2;
                    low = 0xA0;
                },
                0xE1...0xEC, 0xEE, 0xEF => follow = 2,
                0xED => {
                    follow = 2;
                    high = 0x9F;
                },
                0xF0 => {
                    follow = 3;
                    low = 0x90;
                },
                0xF1...0xF3 => follow = 3,
                0xF4 => {
                    follow = 3;
                    high = 0x8F;
                },
                else => {
                    try out.put(utf8.replacement);
                    at += 1;
                    continue;
                },
            }
            var char: u32 = lead & (@as(u8, 0x3F) >> @intCast(follow));
            var taken: usize = 1;
            while (taken <= follow) : (taken += 1) {
                if (at + taken == bytes.len) break;
                const byte = bytes[at + taken];
                if (byte < low or byte > high) break;
                low = 0x80;
                high = 0xBF;
                char = char << 6 | (byte & 0x3F);
            }
            at += taken;
            try out.put(if (taken <= follow) utf8.replacement else char);
        }
    }

    /// UTF-16 as the Encoding Standard decodes it: a surrogate without
    /// its other half one U+FFFD, and so is an odd byte at the end.
    fn fromUtf16(out: *Out, bytes: []const u8, big: bool) error{OutOfMemory}!void {
        var at: usize = 0;
        var lead: ?u16 = null;
        while (at + 1 < bytes.len) : (at += 2) {
            const unit: u16 = if (big)
                @as(u16, bytes[at]) << 8 | bytes[at + 1]
            else
                @as(u16, bytes[at + 1]) << 8 | bytes[at];
            if (lead) |high| {
                lead = null;
                if (unit >= 0xDC00 and unit <= 0xDFFF) {
                    try out.put(0x10000 + ((@as(u32, high) - 0xD800) << 10) + (unit - 0xDC00));
                    continue;
                }
                try out.put(utf8.replacement);
            }
            switch (unit) {
                0xD800...0xDBFF => lead = unit,
                0xDC00...0xDFFF => try out.put(utf8.replacement),
                else => try out.put(unit),
            }
        }
        if (lead != null or at < bytes.len) try out.put(utf8.replacement);
    }

    /// The text, in a block of its own length.
    fn finish(out: *Out) error{OutOfMemory}![]u8 {
        const text = out.memory.alloc(u8, out.list.len) orelse return error.OutOfMemory;
        @memcpy(text, out.list.items());
        out.list.deinit(out.memory);
        return text;
    }
};

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_zig.test_memory;

fn expectDecoded(bytes: []const u8, source: Source, text: []const u8, encoding: Encoding) !void {
    const decoded = try decode(test_memory, bytes, source);
    defer test_memory.free(u8, decoded.text);
    try testing.expectEqualStrings(text, decoded.text);
    try testing.expectEqual(encoding, decoded.encoding);
}

test "line ends become LF, NUL becomes U+FFFD" {
    try expectDecoded("a\r\nb\rc\x0Cd\n\x00", .{}, "a\nb\nc\nd\n\u{FFFD}", .utf8);
    try expectDecoded("\r\r\n", .{}, "\n\n", .utf8);
}

test "UTF-8 that breaks off is replaced as the Encoding Standard replaces it" {
    // A lead whose first follower is out of range: one U+FFFD each.
    try expectDecoded("\xE0\x80\x80", .{}, "\u{FFFD}\u{FFFD}\u{FFFD}", .utf8);
    // A sequence right so far, then a letter: one U+FFFD, then the letter.
    try expectDecoded("\xE1\x80A", .{}, "\u{FFFD}A", .utf8);
    try expectDecoded("\xF0\x9F\x98", .{}, "\u{FFFD}", .utf8);
    // Surrogates and what is past U+10FFFF are no UTF-8.
    try expectDecoded("\xED\xA0\x80", .{}, "\u{FFFD}\u{FFFD}\u{FFFD}", .utf8);
    try expectDecoded("\xF4\x90\x80\x80", .{}, "\u{FFFD}\u{FFFD}\u{FFFD}\u{FFFD}", .utf8);
    try expectDecoded("\xF0\x9F\x98\x80", .{}, "\u{1F600}", .utf8);
}

test "a byte order mark wins over every label" {
    try expectDecoded("\xEF\xBB\xBFa", .{ .protocol = "latin1" }, "a", .utf8);
    try expectDecoded("\xFF\xFEa\x00\x3D\xD8\x00\xDE", .{}, "a\u{1F600}", .utf16le);
    try expectDecoded("\xFE\xFF\x00a\xD8\x3D", .{}, "a\u{FFFD}", .utf16be);
    try expectDecoded("\xFF\xFEa", .{}, "\u{FFFD}", .utf16le);
}

test "the protocol, then @charset, then the document" {
    try expectDecoded("@charset \"latin1\"; \xE9", .{}, "@charset \"latin1\"; \u{E9}", .windows1252);
    try expectDecoded("@charset \"latin1\"; \xC3\xA9", .{ .protocol = " UTF-8 " }, "@charset \"latin1\"; \u{E9}", .utf8);
    // Only the exact bytes count; one that says UTF-16 means UTF-8.
    try expectDecoded("@charset 'latin1'; \xC3\xA9", .{}, "@charset 'latin1'; \u{E9}", .utf8);
    try expectDecoded("@charset \"utf-16\"; \xC3\xA9", .{ .environment = "latin1" }, "@charset \"utf-16\"; \u{E9}", .utf8);
    try expectDecoded("\x80", .{ .environment = "windows-1252" }, "\u{20AC}", .windows1252);
    try expectDecoded("\x80", .{ .protocol = "kamoulox" }, "\u{FFFD}", .utf8);
}

test "text that is already characters keeps a U+FEFF" {
    const text = try fromText(test_memory, "\u{FEFF}a\r\n");
    defer test_memory.free(u8, text);
    try testing.expectEqualStrings("\u{FEFF}a\n", text);
}
