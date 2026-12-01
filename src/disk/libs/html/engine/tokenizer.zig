// SPDX-License-Identifier: MIT
//! The HTML standard's tokenizer (§13.2.5): its 84 states, each as the
//! standard writes it, over the page's text once it is UTF-8 with its
//! line ends made LF (`encoding.zig`).
//!
//! It reads byte by byte: every character a state looks at is ASCII,
//! and the bytes of any other are copied as they come, so UTF-8 passes
//! through whole. Characters are gathered into runs, handed on as one
//! token before any other token; a U+0000 the data and CDATA states
//! emit is a run of its own, which the tree builder treats as the
//! standard has it. Parse errors are not reported: the library is no
//! conformance checker.
//!
//! The tokens go to a sink - the tree builder, or a test - which may set
//! `state` while it takes a start tag, as the tree builder does.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;
const entities = @import("entities.zig");

pub const State = enum {
    data,
    rcdata,
    rawtext,
    script_data,
    plaintext,
    tag_open,
    end_tag_open,
    tag_name,
    rcdata_less_than,
    rcdata_end_tag_open,
    rcdata_end_tag_name,
    rawtext_less_than,
    rawtext_end_tag_open,
    rawtext_end_tag_name,
    script_data_less_than,
    script_data_end_tag_open,
    script_data_end_tag_name,
    script_data_escape_start,
    script_data_escape_start_dash,
    script_data_escaped,
    script_data_escaped_dash,
    script_data_escaped_dash_dash,
    script_data_escaped_less_than,
    script_data_escaped_end_tag_open,
    script_data_escaped_end_tag_name,
    script_data_double_escape_start,
    script_data_double_escaped,
    script_data_double_escaped_dash,
    script_data_double_escaped_dash_dash,
    script_data_double_escaped_less_than,
    script_data_double_escape_end,
    before_attribute_name,
    attribute_name,
    after_attribute_name,
    before_attribute_value,
    attribute_value_double,
    attribute_value_single,
    attribute_value_unquoted,
    after_attribute_value_quoted,
    self_closing_start_tag,
    bogus_comment,
    markup_declaration_open,
    comment_start,
    comment_start_dash,
    comment,
    comment_less_than,
    comment_less_than_bang,
    comment_less_than_bang_dash,
    comment_less_than_bang_dash_dash,
    comment_end_dash,
    comment_end,
    comment_end_bang,
    doctype,
    before_doctype_name,
    doctype_name,
    after_doctype_name,
    after_doctype_public_keyword,
    before_doctype_public_identifier,
    doctype_public_identifier_double,
    doctype_public_identifier_single,
    after_doctype_public_identifier,
    between_doctype_public_and_system_identifiers,
    after_doctype_system_keyword,
    before_doctype_system_identifier,
    doctype_system_identifier_double,
    doctype_system_identifier_single,
    after_doctype_system_identifier,
    bogus_doctype,
    cdata_section,
    cdata_section_bracket,
    cdata_section_end,
    processing_instruction_open,
    processing_instruction_target,
    after_processing_instruction_target,
    processing_instruction_data,
    processing_instruction_questionable,
    character_reference,
    named_character_reference,
    ambiguous_ampersand,
    numeric_character_reference,
    hexadecimal_character_reference_start,
    decimal_character_reference_start,
    hexadecimal_character_reference,
    decimal_character_reference,
    numeric_character_reference_end,
};

pub const Attr = struct { name: []const u8, value: []const u8 };

pub const TagToken = struct {
    /// In lower case.
    name: []const u8,
    /// Each name once: a later attribute of a name already given is
    /// dropped, as the standard drops it.
    attrs: []const Attr = &.{},
    self_closing: bool = false,
};

/// A doctype: null for an identifier missing, which is not the same as
/// one given empty.
pub const Doctype = struct {
    name: ?[]const u8 = null,
    public_id: ?[]const u8 = null,
    system_id: ?[]const u8 = null,
    force_quirks: bool = false,
};

pub const Pi = struct { target: []const u8, data: []const u8 };

/// A token. Its strings are the tokenizer's, good until the sink
/// returns.
pub const Token = union(enum) {
    chars: []const u8,
    start: TagToken,
    end: TagToken,
    comment: []const u8,
    doctype: Doctype,
    pi: Pi,
    eof,
};

/// Where an attribute's name and value are in `attr_bytes`.
const AttrSpan = struct { name: u32, value: u32, end: u32, dropped: bool };

const replacement = "\u{FFFD}";

inline fn isAlpha(c: u8) bool {
    return (c | 0x20) >= 'a' and (c | 0x20) <= 'z';
}

inline fn isUpper(c: u8) bool {
    return c >= 'A' and c <= 'Z';
}

inline fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

inline fn isAlnum(c: u8) bool {
    return isAlpha(c) or isDigit(c);
}

inline fn isHex(c: u8) bool {
    return isDigit(c) or ((c | 0x20) >= 'a' and (c | 0x20) <= 'f');
}

inline fn isSpace(c: u8) bool {
    return c == '\t' or c == '\n' or c == 0x0C or c == ' ';
}

inline fn lower(c: u8) u8 {
    return if (isUpper(c)) c | 0x20 else c;
}

/// What a numeric reference to 0x80 to 0x9F stands for, as browsers have
/// it: windows-1252's characters; 0 for those it keeps.
const c1_replacements = [32]u16{
    0x20AC, 0,      0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0,      0x017D, 0,
    0,      0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0,      0x017E, 0x0178,
};

/// A code point appended as UTF-8.
pub fn appendCodePoint(list: *List(u8), memory: Memory, cp: u21) Error!void {
    var buffer: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(cp, &buffer) catch blk: {
        // A surrogate, which only a test's input holds: written as
        // UTF-8 would write it, as WTF-8 does.
        buffer[0] = @intCast(0xE0 | (cp >> 12));
        buffer[1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        buffer[2] = @intCast(0x80 | (cp & 0x3F));
        break :blk 3;
    };
    try list.appendSlice(memory, buffer[0..n]);
}

pub fn Tokenizer(comptime Sink: type) type {
    return struct {
        const Self = @This();
        /// What running fails with: no memory, or what the sink's
        /// `token` stops the run with.
        pub const Fail = Error || @typeInfo(@typeInfo(@TypeOf(Sink.token)).@"fn".return_type.?).error_union.error_set;

        memory: Memory,
        sink: *Sink,
        input: []const u8,
        pos: usize = 0,
        state: State = .data,
        return_state: State = .data,

        /// Characters not yet handed on.
        text: List(u8) = .{},
        /// The tag being read.
        tag_name: List(u8) = .{},
        is_end: bool = false,
        self_closing: bool = false,
        attr_bytes: List(u8) = .{},
        attr_spans: List(AttrSpan) = .{},
        attrs: List(Attr) = .{},
        /// The comment's data, or a processing instruction's.
        comment: List(u8) = .{},
        /// The temporary buffer.
        temp: List(u8) = .{},
        /// The name of the last start tag handed on, for the end tag that
        /// closes text.
        last_start: List(u8) = .{},
        doctype_name: List(u8) = .{},
        doctype_public: List(u8) = .{},
        doctype_system: List(u8) = .{},
        has_name: bool = false,
        has_public: bool = false,
        has_system: bool = false,
        force_quirks: bool = false,
        /// A processing instruction's target, while its data is read.
        pi_target: List(u8) = .{},
        char_ref_code: u32 = 0,

        pub fn init(memory: Memory, sink: *Sink, input: []const u8) Self {
            return .{ .memory = memory, .sink = sink, .input = input };
        }

        pub fn deinit(t: *Self) void {
            const m = t.memory;
            t.text.deinit(m);
            t.tag_name.deinit(m);
            t.attr_bytes.deinit(m);
            t.attr_spans.deinit(m);
            t.attrs.deinit(m);
            t.comment.deinit(m);
            t.temp.deinit(m);
            t.last_start.deinit(m);
            t.doctype_name.deinit(m);
            t.doctype_public.deinit(m);
            t.doctype_system.deinit(m);
            t.pi_target.deinit(m);
        }

        /// The tokenizer's last start tag set, as a fragment's context
        /// does for the tests that ask for it.
        pub fn setLastStartTag(t: *Self, name: []const u8) Fail!void {
            t.last_start.clear();
            try t.last_start.appendSlice(t.memory, name);
        }

        // --- reading ------------------------------------------------------------

        /// The next character consumed; null at the end, past which `pos`
        /// still moves, so that `back` is right after either.
        inline fn next(t: *Self) ?u8 {
            const at = t.pos;
            t.pos += 1;
            return if (at < t.input.len) t.input[at] else null;
        }

        /// The character consumed last read again in `state`.
        inline fn reconsume(t: *Self, state: State) void {
            t.pos -= 1;
            t.state = state;
        }

        fn startsWith(t: *Self, word: []const u8, ignore_case: bool) bool {
            if (t.input.len - @min(t.pos, t.input.len) < word.len) return false;
            const there = t.input[t.pos..][0..word.len];
            return if (ignore_case) std.ascii.eqlIgnoreCase(there, word) else mem.eql(u8, there, word);
        }

        // --- handing tokens on ---------------------------------------------------

        inline fn emitChar(t: *Self, c: u8) Fail!void {
            try t.text.append(t.memory, c);
        }

        inline fn emitChars(t: *Self, s: []const u8) Fail!void {
            try t.text.appendSlice(t.memory, s);
        }

        fn flushText(t: *Self) Fail!void {
            if (t.text.len == 0) return;
            try t.sink.token(.{ .chars = t.text.items() });
            t.text.clear();
        }

        fn emit(t: *Self, token: Token) Fail!void {
            try t.flushText();
            try t.sink.token(token);
        }

        /// A U+0000 handed on as a run of its own.
        fn emitNul(t: *Self) Fail!void {
            try t.flushText();
            try t.sink.token(.{ .chars = "\x00" });
        }

        fn newTag(t: *Self, end: bool) void {
            t.tag_name.clear();
            t.attr_bytes.clear();
            t.attr_spans.clear();
            t.is_end = end;
            t.self_closing = false;
        }

        fn startAttribute(t: *Self) Fail!void {
            const at: u32 = @intCast(t.attr_bytes.len);
            try t.attr_spans.append(t.memory, .{ .name = at, .value = at, .end = at, .dropped = false });
        }

        inline fn currentAttr(t: *Self) *AttrSpan {
            return &t.attr_spans.room[t.attr_spans.len - 1];
        }

        inline fn appendAttrName(t: *Self, c: u8) Fail!void {
            try t.attr_bytes.append(t.memory, c);
        }

        /// The attribute's name complete, as the attribute name state is
        /// left: dropped when the tag has one of that name already.
        fn endAttributeName(t: *Self) void {
            const span = t.currentAttr();
            const end: u32 = @intCast(t.attr_bytes.len);
            span.value = end;
            span.end = end;
            const name = t.attr_bytes.room[span.name..end];
            for (t.attr_spans.items()[0 .. t.attr_spans.len - 1]) |other| {
                if (other.dropped) continue;
                if (mem.eql(u8, t.attr_bytes.room[other.name..other.value], name)) {
                    span.dropped = true;
                    return;
                }
            }
        }

        inline fn appendAttrValue(t: *Self, s: []const u8) Fail!void {
            try t.attr_bytes.appendSlice(t.memory, s);
            t.currentAttr().end = @intCast(t.attr_bytes.len);
        }

        fn emitTag(t: *Self) Fail!void {
            t.attrs.clear();
            const bytes = t.attr_bytes.items();
            for (t.attr_spans.items()) |span| {
                if (span.dropped) continue;
                try t.attrs.append(t.memory, .{ .name = bytes[span.name..span.value], .value = bytes[span.value..span.end] });
            }
            const tag: TagToken = .{ .name = t.tag_name.items(), .attrs = t.attrs.items(), .self_closing = t.self_closing };
            if (t.is_end) {
                try t.emit(.{ .end = tag });
            } else {
                try t.setLastStartTag(t.tag_name.items());
                try t.emit(.{ .start = .{ .name = t.last_start.items(), .attrs = tag.attrs, .self_closing = tag.self_closing } });
            }
        }

        fn isAppropriateEndTag(t: *Self) bool {
            return t.last_start.len > 0 and mem.eql(u8, t.tag_name.items(), t.last_start.items());
        }

        fn emitComment(t: *Self) Fail!void {
            try t.emit(.{ .comment = t.comment.items() });
        }

        fn newDoctype(t: *Self) void {
            t.doctype_name.clear();
            t.doctype_public.clear();
            t.doctype_system.clear();
            t.has_name = false;
            t.has_public = false;
            t.has_system = false;
            t.force_quirks = false;
        }

        fn emitDoctype(t: *Self) Fail!void {
            try t.emit(.{ .doctype = .{
                .name = if (t.has_name) t.doctype_name.items() else null,
                .public_id = if (t.has_public) t.doctype_public.items() else null,
                .system_id = if (t.has_system) t.doctype_system.items() else null,
                .force_quirks = t.force_quirks,
            } });
        }

        fn emitEof(t: *Self) Fail!void {
            try t.emit(.eof);
        }

        fn charRefInAttribute(t: *Self) bool {
            return switch (t.return_state) {
                .attribute_value_double, .attribute_value_single, .attribute_value_unquoted => true,
                else => false,
            };
        }

        /// The temporary buffer handed on where the reference was read:
        /// into the attribute's value, or as characters.
        fn flushCharRef(t: *Self) Fail!void {
            if (t.charRefInAttribute()) {
                try t.appendAttrValue(t.temp.items());
            } else {
                try t.emitChars(t.temp.items());
            }
        }

        // --- the states -----------------------------------------------------------

        /// Every token of the input handed on, the end's last.
        pub fn run(t: *Self) Fail!void {
            const m = t.memory;
            while (true) switch (t.state) {
                .data => {
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    const stop = mem.indexOfAny(u8, rest, "<&\x00") orelse rest.len;
                    if (stop > 0) {
                        try t.emitChars(rest[0..stop]);
                        t.pos += stop;
                    }
                    const c = t.next() orelse return t.emitEof();
                    switch (c) {
                        '&' => {
                            t.return_state = .data;
                            t.state = .character_reference;
                        },
                        '<' => t.state = .tag_open,
                        else => try t.emitNul(),
                    }
                },
                .rcdata, .rawtext, .script_data, .plaintext => {
                    const stops: []const u8 = switch (t.state) {
                        .rcdata => "<&\x00",
                        .plaintext => "\x00",
                        else => "<\x00",
                    };
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    const stop = mem.indexOfAny(u8, rest, stops) orelse rest.len;
                    if (stop > 0) {
                        try t.emitChars(rest[0..stop]);
                        t.pos += stop;
                    }
                    const c = t.next() orelse return t.emitEof();
                    switch (c) {
                        '&' => {
                            t.return_state = .rcdata;
                            t.state = .character_reference;
                        },
                        '<' => t.state = switch (t.state) {
                            .rcdata => .rcdata_less_than,
                            .rawtext => .rawtext_less_than,
                            else => .script_data_less_than,
                        },
                        else => try t.emitChars(replacement),
                    }
                },
                .tag_open => {
                    const c = t.next() orelse {
                        try t.emitChar('<');
                        return t.emitEof();
                    };
                    if (c == '!') {
                        t.state = .markup_declaration_open;
                    } else if (c == '/') {
                        t.state = .end_tag_open;
                    } else if (isAlpha(c)) {
                        t.newTag(false);
                        t.reconsume(.tag_name);
                    } else if (c == '?') {
                        t.temp.clear();
                        t.state = .processing_instruction_open;
                    } else {
                        try t.emitChar('<');
                        t.reconsume(.data);
                    }
                },
                .end_tag_open => {
                    const c = t.next() orelse {
                        try t.emitChars("</");
                        return t.emitEof();
                    };
                    if (isAlpha(c)) {
                        t.newTag(true);
                        t.reconsume(.tag_name);
                    } else if (c == '>') {
                        t.state = .data;
                    } else {
                        t.comment.clear();
                        t.reconsume(.bogus_comment);
                    }
                },
                .tag_name => {
                    const c = t.next() orelse return t.emitEof();
                    if (isSpace(c)) {
                        t.state = .before_attribute_name;
                    } else if (c == '/') {
                        t.state = .self_closing_start_tag;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitTag();
                    } else if (c == 0) {
                        try t.tag_name.appendSlice(m, replacement);
                    } else {
                        try t.tag_name.append(m, lower(c));
                    }
                },
                .rcdata_less_than, .rawtext_less_than => {
                    const in_rcdata = t.state == .rcdata_less_than;
                    const c = t.next();
                    if (c == '/') {
                        t.temp.clear();
                        t.state = if (in_rcdata) .rcdata_end_tag_open else .rawtext_end_tag_open;
                    } else {
                        try t.emitChar('<');
                        t.reconsume(if (in_rcdata) .rcdata else .rawtext);
                    }
                },
                .rcdata_end_tag_open, .rawtext_end_tag_open, .script_data_end_tag_open, .script_data_escaped_end_tag_open => {
                    const s = t.state;
                    const c = t.next();
                    const text_state: State, const name_state: State = switch (s) {
                        .rcdata_end_tag_open => .{ .rcdata, .rcdata_end_tag_name },
                        .rawtext_end_tag_open => .{ .rawtext, .rawtext_end_tag_name },
                        .script_data_end_tag_open => .{ .script_data, .script_data_end_tag_name },
                        else => .{ .script_data_escaped, .script_data_escaped_end_tag_name },
                    };
                    if (c != null and isAlpha(c.?)) {
                        t.newTag(true);
                        t.reconsume(name_state);
                    } else {
                        try t.emitChars("</");
                        t.reconsume(text_state);
                    }
                },
                .rcdata_end_tag_name, .rawtext_end_tag_name, .script_data_end_tag_name, .script_data_escaped_end_tag_name => {
                    const text_state: State = switch (t.state) {
                        .rcdata_end_tag_name => .rcdata,
                        .rawtext_end_tag_name => .rawtext,
                        .script_data_end_tag_name => .script_data,
                        else => .script_data_escaped,
                    };
                    const c = t.next();
                    if (c != null and isSpace(c.?) and t.isAppropriateEndTag()) {
                        t.state = .before_attribute_name;
                    } else if (c == '/' and t.isAppropriateEndTag()) {
                        t.state = .self_closing_start_tag;
                    } else if (c == '>' and t.isAppropriateEndTag()) {
                        t.state = .data;
                        try t.emitTag();
                    } else if (c != null and isAlpha(c.?)) {
                        try t.tag_name.append(m, lower(c.?));
                        try t.temp.append(m, c.?);
                    } else {
                        try t.emitChars("</");
                        try t.emitChars(t.temp.items());
                        t.reconsume(text_state);
                    }
                },
                .script_data_less_than => {
                    const c = t.next();
                    if (c == '/') {
                        t.temp.clear();
                        t.state = .script_data_end_tag_open;
                    } else if (c == '!') {
                        t.state = .script_data_escape_start;
                        try t.emitChars("<!");
                    } else {
                        try t.emitChar('<');
                        t.reconsume(.script_data);
                    }
                },
                .script_data_escape_start, .script_data_escape_start_dash => {
                    const c = t.next();
                    if (c == '-') {
                        t.state = if (t.state == .script_data_escape_start) .script_data_escape_start_dash else .script_data_escaped_dash_dash;
                        try t.emitChar('-');
                    } else {
                        t.reconsume(.script_data);
                    }
                },
                .script_data_escaped, .script_data_escaped_dash, .script_data_escaped_dash_dash => {
                    const s = t.state;
                    const c = t.next() orelse return t.emitEof();
                    switch (c) {
                        '-' => {
                            t.state = switch (s) {
                                .script_data_escaped => .script_data_escaped_dash,
                                else => .script_data_escaped_dash_dash,
                            };
                            try t.emitChar('-');
                        },
                        '<' => t.state = .script_data_escaped_less_than,
                        '>' => {
                            if (s == .script_data_escaped_dash_dash) t.state = .script_data;
                            if (s == .script_data_escaped_dash) t.state = .script_data_escaped;
                            try t.emitChar('>');
                        },
                        0 => {
                            t.state = .script_data_escaped;
                            try t.emitChars(replacement);
                        },
                        else => {
                            t.state = .script_data_escaped;
                            try t.emitChar(c);
                        },
                    }
                },
                .script_data_escaped_less_than => {
                    const c = t.next();
                    if (c == '/') {
                        t.temp.clear();
                        t.state = .script_data_escaped_end_tag_open;
                    } else if (c != null and isAlpha(c.?)) {
                        t.temp.clear();
                        try t.emitChar('<');
                        t.reconsume(.script_data_double_escape_start);
                    } else {
                        try t.emitChar('<');
                        t.reconsume(.script_data_escaped);
                    }
                },
                .script_data_double_escape_start, .script_data_double_escape_end => {
                    const starting = t.state == .script_data_double_escape_start;
                    const c = t.next();
                    if (c != null and (isSpace(c.?) or c.? == '/' or c.? == '>')) {
                        const is_script = mem.eql(u8, t.temp.items(), "script");
                        t.state = if (starting == is_script) .script_data_double_escaped else .script_data_escaped;
                        try t.emitChar(c.?);
                    } else if (c != null and isAlpha(c.?)) {
                        try t.temp.append(m, lower(c.?));
                        try t.emitChar(c.?);
                    } else {
                        t.reconsume(if (starting) .script_data_escaped else .script_data_double_escaped);
                    }
                },
                .script_data_double_escaped, .script_data_double_escaped_dash, .script_data_double_escaped_dash_dash => {
                    const s = t.state;
                    const c = t.next() orelse return t.emitEof();
                    switch (c) {
                        '-' => {
                            t.state = switch (s) {
                                .script_data_double_escaped => .script_data_double_escaped_dash,
                                else => .script_data_double_escaped_dash_dash,
                            };
                            try t.emitChar('-');
                        },
                        '<' => {
                            t.state = .script_data_double_escaped_less_than;
                            try t.emitChar('<');
                        },
                        '>' => {
                            if (s == .script_data_double_escaped_dash_dash) t.state = .script_data;
                            if (s == .script_data_double_escaped_dash) t.state = .script_data_double_escaped;
                            try t.emitChar('>');
                        },
                        0 => {
                            t.state = .script_data_double_escaped;
                            try t.emitChars(replacement);
                        },
                        else => {
                            t.state = .script_data_double_escaped;
                            try t.emitChar(c);
                        },
                    }
                },
                .script_data_double_escaped_less_than => {
                    const c = t.next();
                    if (c == '/') {
                        t.temp.clear();
                        t.state = .script_data_double_escape_end;
                        try t.emitChar('/');
                    } else {
                        t.reconsume(.script_data_double_escaped);
                    }
                },
                .before_attribute_name => {
                    const c = t.next();
                    if (c != null and isSpace(c.?)) {
                        // Passed over.
                    } else if (c == null or c.? == '/' or c.? == '>') {
                        t.reconsume(.after_attribute_name);
                    } else if (c.? == '=') {
                        try t.startAttribute();
                        try t.appendAttrName('=');
                        t.state = .attribute_name;
                    } else {
                        try t.startAttribute();
                        t.reconsume(.attribute_name);
                    }
                },
                .attribute_name => {
                    const c = t.next();
                    if (c == null or isSpace(c.?) or c.? == '/' or c.? == '>') {
                        t.endAttributeName();
                        t.reconsume(.after_attribute_name);
                    } else if (c.? == '=') {
                        t.endAttributeName();
                        t.state = .before_attribute_value;
                    } else if (c.? == 0) {
                        try t.attr_bytes.appendSlice(m, replacement);
                    } else {
                        try t.appendAttrName(lower(c.?));
                    }
                },
                .after_attribute_name => {
                    const c = t.next() orelse return t.emitEof();
                    if (isSpace(c)) {
                        // Passed over.
                    } else if (c == '/') {
                        t.state = .self_closing_start_tag;
                    } else if (c == '=') {
                        t.state = .before_attribute_value;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitTag();
                    } else {
                        try t.startAttribute();
                        t.reconsume(.attribute_name);
                    }
                },
                .before_attribute_value => {
                    const c = t.next();
                    if (c != null and isSpace(c.?)) {
                        // Passed over.
                    } else if (c == '"') {
                        t.state = .attribute_value_double;
                    } else if (c == '\'') {
                        t.state = .attribute_value_single;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitTag();
                    } else {
                        t.reconsume(.attribute_value_unquoted);
                    }
                },
                .attribute_value_double, .attribute_value_single => {
                    const quote: u8 = if (t.state == .attribute_value_double) '"' else '\'';
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    const stops: []const u8 = if (quote == '"') "\"&\x00" else "'&\x00";
                    const stop = mem.indexOfAny(u8, rest, stops) orelse rest.len;
                    if (stop > 0) {
                        try t.appendAttrValue(rest[0..stop]);
                        t.pos += stop;
                    }
                    const c = t.next() orelse return t.emitEof();
                    if (c == quote) {
                        t.state = .after_attribute_value_quoted;
                    } else if (c == '&') {
                        t.return_state = t.state;
                        t.state = .character_reference;
                    } else {
                        try t.appendAttrValue(replacement);
                    }
                },
                .attribute_value_unquoted => {
                    const c = t.next() orelse return t.emitEof();
                    if (isSpace(c)) {
                        t.state = .before_attribute_name;
                    } else if (c == '&') {
                        t.return_state = .attribute_value_unquoted;
                        t.state = .character_reference;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitTag();
                    } else if (c == 0) {
                        try t.appendAttrValue(replacement);
                    } else {
                        try t.appendAttrValue(&.{c});
                    }
                },
                .after_attribute_value_quoted => {
                    const c = t.next() orelse return t.emitEof();
                    if (isSpace(c)) {
                        t.state = .before_attribute_name;
                    } else if (c == '/') {
                        t.state = .self_closing_start_tag;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitTag();
                    } else {
                        t.reconsume(.before_attribute_name);
                    }
                },
                .self_closing_start_tag => {
                    const c = t.next() orelse return t.emitEof();
                    if (c == '>') {
                        t.self_closing = true;
                        t.state = .data;
                        try t.emitTag();
                    } else {
                        t.reconsume(.before_attribute_name);
                    }
                },
                .bogus_comment => {
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    const stop = mem.indexOfAny(u8, rest, ">\x00") orelse rest.len;
                    try t.comment.appendSlice(m, rest[0..stop]);
                    t.pos += stop;
                    const c = t.next() orelse {
                        try t.emitComment();
                        return t.emitEof();
                    };
                    if (c == '>') {
                        t.state = .data;
                        try t.emitComment();
                    } else {
                        try t.comment.appendSlice(m, replacement);
                    }
                },
                .markup_declaration_open => {
                    if (t.startsWith("--", false)) {
                        t.pos += 2;
                        t.comment.clear();
                        t.state = .comment_start;
                    } else if (t.startsWith("DOCTYPE", true)) {
                        t.pos += 7;
                        t.state = .doctype;
                    } else if (t.startsWith("[CDATA[", false)) {
                        t.pos += 7;
                        if (t.sink.inForeignContent()) {
                            t.state = .cdata_section;
                        } else {
                            t.comment.clear();
                            try t.comment.appendSlice(m, "[CDATA[");
                            t.state = .bogus_comment;
                        }
                    } else {
                        t.comment.clear();
                        t.state = .bogus_comment;
                    }
                },
                .comment_start => {
                    const c = t.next();
                    if (c == '-') {
                        t.state = .comment_start_dash;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitComment();
                    } else {
                        t.reconsume(.comment);
                    }
                },
                .comment_start_dash => {
                    const c = t.next() orelse {
                        try t.emitComment();
                        return t.emitEof();
                    };
                    if (c == '-') {
                        t.state = .comment_end;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitComment();
                    } else {
                        try t.comment.append(m, '-');
                        t.reconsume(.comment);
                    }
                },
                .comment => {
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    const stop = mem.indexOfAny(u8, rest, "<-\x00") orelse rest.len;
                    try t.comment.appendSlice(m, rest[0..stop]);
                    t.pos += stop;
                    const c = t.next() orelse {
                        try t.emitComment();
                        return t.emitEof();
                    };
                    switch (c) {
                        '<' => {
                            try t.comment.append(m, '<');
                            t.state = .comment_less_than;
                        },
                        '-' => t.state = .comment_end_dash,
                        else => try t.comment.appendSlice(m, replacement),
                    }
                },
                .comment_less_than => {
                    const c = t.next();
                    if (c == '!') {
                        try t.comment.append(m, '!');
                        t.state = .comment_less_than_bang;
                    } else if (c == '<') {
                        try t.comment.append(m, '<');
                    } else {
                        t.reconsume(.comment);
                    }
                },
                .comment_less_than_bang => {
                    const c = t.next();
                    if (c == '-') t.state = .comment_less_than_bang_dash else t.reconsume(.comment);
                },
                .comment_less_than_bang_dash => {
                    const c = t.next();
                    if (c == '-') t.state = .comment_less_than_bang_dash_dash else t.reconsume(.comment_end_dash);
                },
                .comment_less_than_bang_dash_dash => {
                    _ = t.next();
                    t.reconsume(.comment_end);
                },
                .comment_end_dash => {
                    const c = t.next() orelse {
                        try t.emitComment();
                        return t.emitEof();
                    };
                    if (c == '-') {
                        t.state = .comment_end;
                    } else {
                        try t.comment.append(m, '-');
                        t.reconsume(.comment);
                    }
                },
                .comment_end => {
                    const c = t.next() orelse {
                        try t.emitComment();
                        return t.emitEof();
                    };
                    if (c == '>') {
                        t.state = .data;
                        try t.emitComment();
                    } else if (c == '!') {
                        t.state = .comment_end_bang;
                    } else if (c == '-') {
                        try t.comment.append(m, '-');
                    } else {
                        try t.comment.appendSlice(m, "--");
                        t.reconsume(.comment);
                    }
                },
                .comment_end_bang => {
                    const c = t.next() orelse {
                        try t.emitComment();
                        return t.emitEof();
                    };
                    if (c == '-') {
                        try t.comment.appendSlice(m, "--!");
                        t.state = .comment_end_dash;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitComment();
                    } else {
                        try t.comment.appendSlice(m, "--!");
                        t.reconsume(.comment);
                    }
                },
                .doctype => {
                    const c = t.next() orelse {
                        t.newDoctype();
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (isSpace(c)) {
                        t.state = .before_doctype_name;
                    } else {
                        t.reconsume(.before_doctype_name);
                    }
                },
                .before_doctype_name => {
                    const c = t.next() orelse {
                        t.newDoctype();
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (isSpace(c)) {
                        // Passed over.
                    } else if (c == '>') {
                        t.newDoctype();
                        t.force_quirks = true;
                        t.state = .data;
                        try t.emitDoctype();
                    } else {
                        t.newDoctype();
                        t.has_name = true;
                        if (c == 0) try t.doctype_name.appendSlice(m, replacement) else try t.doctype_name.append(m, lower(c));
                        t.state = .doctype_name;
                    }
                },
                .doctype_name => {
                    const c = t.next() orelse {
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (isSpace(c)) {
                        t.state = .after_doctype_name;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitDoctype();
                    } else if (c == 0) {
                        try t.doctype_name.appendSlice(m, replacement);
                    } else {
                        try t.doctype_name.append(m, lower(c));
                    }
                },
                .after_doctype_name => {
                    const c = t.next() orelse {
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (isSpace(c)) {
                        // Passed over.
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitDoctype();
                    } else {
                        t.pos -= 1;
                        if (t.startsWith("PUBLIC", true)) {
                            t.pos += 6;
                            t.state = .after_doctype_public_keyword;
                        } else if (t.startsWith("SYSTEM", true)) {
                            t.pos += 6;
                            t.state = .after_doctype_system_keyword;
                        } else {
                            t.force_quirks = true;
                            t.state = .bogus_doctype;
                        }
                    }
                },
                .after_doctype_public_keyword, .before_doctype_public_identifier, .after_doctype_system_keyword, .before_doctype_system_identifier => {
                    const s = t.state;
                    const public = s == .after_doctype_public_keyword or s == .before_doctype_public_identifier;
                    const c = t.next() orelse {
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (isSpace(c)) {
                        if (s == .after_doctype_public_keyword) t.state = .before_doctype_public_identifier;
                        if (s == .after_doctype_system_keyword) t.state = .before_doctype_system_identifier;
                    } else if (c == '"' or c == '\'') {
                        if (public) {
                            t.has_public = true;
                            t.doctype_public.clear();
                            t.state = if (c == '"') .doctype_public_identifier_double else .doctype_public_identifier_single;
                        } else {
                            t.has_system = true;
                            t.doctype_system.clear();
                            t.state = if (c == '"') .doctype_system_identifier_double else .doctype_system_identifier_single;
                        }
                    } else if (c == '>') {
                        t.force_quirks = true;
                        t.state = .data;
                        try t.emitDoctype();
                    } else {
                        t.force_quirks = true;
                        t.reconsume(.bogus_doctype);
                    }
                },
                .doctype_public_identifier_double, .doctype_public_identifier_single, .doctype_system_identifier_double, .doctype_system_identifier_single => {
                    const s = t.state;
                    const public = s == .doctype_public_identifier_double or s == .doctype_public_identifier_single;
                    const quote: u8 = if (s == .doctype_public_identifier_double or s == .doctype_system_identifier_double) '"' else '\'';
                    const list = if (public) &t.doctype_public else &t.doctype_system;
                    const c = t.next() orelse {
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (c == quote) {
                        t.state = if (public) .after_doctype_public_identifier else .after_doctype_system_identifier;
                    } else if (c == 0) {
                        try list.appendSlice(m, replacement);
                    } else if (c == '>') {
                        t.force_quirks = true;
                        t.state = .data;
                        try t.emitDoctype();
                    } else {
                        try list.append(m, c);
                    }
                },
                .after_doctype_public_identifier, .between_doctype_public_and_system_identifiers => {
                    const s = t.state;
                    const c = t.next() orelse {
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (isSpace(c)) {
                        t.state = .between_doctype_public_and_system_identifiers;
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitDoctype();
                    } else if (c == '"' or c == '\'') {
                        _ = s;
                        t.has_system = true;
                        t.doctype_system.clear();
                        t.state = if (c == '"') .doctype_system_identifier_double else .doctype_system_identifier_single;
                    } else {
                        t.force_quirks = true;
                        t.reconsume(.bogus_doctype);
                    }
                },
                .after_doctype_system_identifier => {
                    const c = t.next() orelse {
                        t.force_quirks = true;
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (isSpace(c)) {
                        // Passed over.
                    } else if (c == '>') {
                        t.state = .data;
                        try t.emitDoctype();
                    } else {
                        t.reconsume(.bogus_doctype);
                    }
                },
                .bogus_doctype => {
                    const c = t.next() orelse {
                        try t.emitDoctype();
                        return t.emitEof();
                    };
                    if (c == '>') {
                        t.state = .data;
                        try t.emitDoctype();
                    }
                },
                .cdata_section => {
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    const stop = mem.indexOfAny(u8, rest, "]\x00") orelse rest.len;
                    try t.emitChars(rest[0..stop]);
                    t.pos += stop;
                    const c = t.next() orelse return t.emitEof();
                    if (c == ']') t.state = .cdata_section_bracket else try t.emitNul();
                },
                .cdata_section_bracket => {
                    const c = t.next();
                    if (c == ']') {
                        t.state = .cdata_section_end;
                    } else {
                        try t.emitChar(']');
                        t.reconsume(.cdata_section);
                    }
                },
                .cdata_section_end => {
                    const c = t.next();
                    if (c == ']') {
                        try t.emitChar(']');
                    } else if (c == '>') {
                        t.state = .data;
                    } else {
                        try t.emitChars("]]");
                        t.reconsume(.cdata_section);
                    }
                },
                .processing_instruction_open => {
                    const c = t.next() orelse return t.emitEof();
                    if (isAlpha(c) or c == '_') {
                        t.reconsume(.processing_instruction_target);
                    } else {
                        try t.tempToComment();
                        t.reconsume(.bogus_comment);
                    }
                },
                .processing_instruction_target => {
                    const c = t.next() orelse return t.emitEof();
                    if (isSpace(c) or c == '?' or c == '>') {
                        const target = t.temp.items();
                        if (std.ascii.eqlIgnoreCase(target, "xml") or std.ascii.eqlIgnoreCase(target, "xml-stylesheet")) {
                            try t.tempToComment();
                            t.reconsume(.bogus_comment);
                        } else {
                            t.pi_target.clear();
                            try t.pi_target.appendSlice(m, target);
                            t.comment.clear();
                            t.reconsume(.after_processing_instruction_target);
                        }
                    } else if (isAlnum(c) or c == '-' or c == '_') {
                        try t.temp.append(m, c);
                    } else {
                        try t.tempToComment();
                        t.reconsume(.bogus_comment);
                    }
                },
                .after_processing_instruction_target => {
                    const c = t.next();
                    if (c != null and isSpace(c.?)) {
                        // Passed over.
                    } else {
                        t.reconsume(.processing_instruction_data);
                    }
                },
                .processing_instruction_data => {
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    const stop = mem.indexOfAny(u8, rest, "?>") orelse rest.len;
                    try t.comment.appendSlice(m, rest[0..stop]);
                    t.pos += stop;
                    const c = t.next() orelse return t.emitEof();
                    if (c == '?') {
                        t.state = .processing_instruction_questionable;
                    } else {
                        t.state = .data;
                        try t.emit(.{ .pi = .{ .target = t.pi_target.items(), .data = t.comment.items() } });
                    }
                },
                .processing_instruction_questionable => {
                    const c = t.next() orelse return t.emitEof();
                    if (c == '>') {
                        t.state = .data;
                        try t.emit(.{ .pi = .{ .target = t.pi_target.items(), .data = t.comment.items() } });
                    } else {
                        try t.comment.append(m, '?');
                        t.reconsume(.processing_instruction_data);
                    }
                },
                .character_reference => {
                    t.temp.clear();
                    try t.temp.append(m, '&');
                    const c = t.next();
                    if (c != null and isAlnum(c.?)) {
                        t.reconsume(.named_character_reference);
                    } else if (c == '#') {
                        try t.temp.append(m, '#');
                        t.state = .numeric_character_reference;
                    } else {
                        try t.flushCharRef();
                        t.reconsume(t.return_state);
                    }
                },
                .named_character_reference => {
                    const rest = t.input[@min(t.pos, t.input.len)..];
                    if (entities.longest(rest)) |match| {
                        const name = rest[0..match.len];
                        t.pos += match.len;
                        try t.temp.appendSlice(m, name);
                        const after: ?u8 = if (t.pos < t.input.len) t.input[t.pos] else null;
                        if (t.charRefInAttribute() and name[name.len - 1] != ';' and after != null and (after.? == '=' or isAlnum(after.?))) {
                            try t.flushCharRef();
                        } else {
                            t.temp.clear();
                            try appendCodePoint(&t.temp, m, match.first);
                            if (match.second != 0) try appendCodePoint(&t.temp, m, match.second);
                            try t.flushCharRef();
                        }
                        t.state = t.return_state;
                    } else {
                        try t.flushCharRef();
                        t.state = .ambiguous_ampersand;
                    }
                },
                .ambiguous_ampersand => {
                    const c = t.next();
                    if (c != null and isAlnum(c.?)) {
                        if (t.charRefInAttribute()) try t.appendAttrValue(&.{c.?}) else try t.emitChar(c.?);
                    } else {
                        t.reconsume(t.return_state);
                    }
                },
                .numeric_character_reference => {
                    t.char_ref_code = 0;
                    const c = t.next();
                    if (c == 'x' or c == 'X') {
                        try t.temp.append(m, c.?);
                        t.state = .hexadecimal_character_reference_start;
                    } else {
                        t.reconsume(.decimal_character_reference_start);
                    }
                },
                .hexadecimal_character_reference_start, .decimal_character_reference_start => {
                    const hex = t.state == .hexadecimal_character_reference_start;
                    const c = t.next();
                    if (c != null and (if (hex) isHex(c.?) else isDigit(c.?))) {
                        t.reconsume(if (hex) .hexadecimal_character_reference else .decimal_character_reference);
                    } else {
                        try t.flushCharRef();
                        t.reconsume(t.return_state);
                    }
                },
                .hexadecimal_character_reference, .decimal_character_reference => {
                    const hex = t.state == .hexadecimal_character_reference;
                    const c = t.next();
                    const digit: ?u32 = if (c) |d| blk: {
                        if (isDigit(d)) break :blk d - '0';
                        if (hex and isHex(d)) break :blk (d | 0x20) - 'a' + 10;
                        break :blk null;
                    } else null;
                    if (digit) |v| {
                        // Held past the last code point, so that it cannot
                        // wrap.
                        t.char_ref_code = @min(t.char_ref_code * (if (hex) @as(u32, 16) else 10) + v, 0x110000);
                    } else if (c == ';') {
                        t.state = .numeric_character_reference_end;
                    } else {
                        t.reconsume(.numeric_character_reference_end);
                    }
                },
                .numeric_character_reference_end => {
                    var code = t.char_ref_code;
                    if (code == 0 or code > 0x10FFFF or (code >= 0xD800 and code <= 0xDFFF)) {
                        code = 0xFFFD;
                    } else if (code >= 0x80 and code <= 0x9F and c1_replacements[code - 0x80] != 0) {
                        code = c1_replacements[code - 0x80];
                    }
                    t.temp.clear();
                    try appendCodePoint(&t.temp, m, @intCast(code));
                    try t.flushCharRef();
                    t.state = t.return_state;
                },
            };
        }

        /// The temporary buffer made a comment, a `?` before it: a
        /// processing instruction that is none.
        fn tempToComment(t: *Self) Fail!void {
            t.comment.clear();
            try t.comment.append(t.memory, '?');
            try t.comment.appendSlice(t.memory, t.temp.items());
        }
    };
}
