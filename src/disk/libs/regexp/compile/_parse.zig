// SPDX-License-Identifier: MIT
//! The compiler: a parser that goes down the pattern once and writes the
//! program as it goes. A disjunction is its alternatives, each a split
//! to the next and a jump past the rest; an alternative is its terms in
//! order - in reverse inside a lookbehind, which reads the text
//! backwards -; a term is an assertion, an atom, or an atom and its
//! quantifier, which is put round the atom's code once the atom is
//! written: code is moved up to make room for the instruction in front.
//! A quantified atom that may match nothing gets a check that the place
//! moved, and one with groups in it has them unset on each round. The
//! classes are built as sets (classes/) and written as ranges, their
//! strings as alternatives, the longest first.
//!
//! The parser recurses once a level of groups and once a level of
//! nested classes; each level first makes sure the stack has room
//! (`roomCheck`). A failure records its code and the byte it was found
//! at and unwinds with `error.Failed`; every set and buffer is given
//! back on the way.

const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const ExecBase = sdk.interface.exec.ExecBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _buffer = @import("_buffer.zig");
const Buffer = _buffer.Buffer;
const _escape = @import("_escape.zig");
const _program = @import("../program/_program.zig");
const Op = _program.Op;
const _ranges = @import("../classes/_ranges.zig");
const Ranges = _ranges.Ranges;
const _class = @import("../classes/_class.zig");
const Class = _class.Class;
const _case = @import("../classes/_case.zig");
const _escapes = @import("../classes/_escapes.zig");
const _properties = @import("../classes/_properties.zig");

/// The parse failed; the parser holds why and where.
pub const Failed = error{Failed};

/// The longest group name, in bytes, its NUL counted.
const name_size = 128;
/// The longest property name and value, in bytes, its NUL counted.
const property_size = 64;
/// A count with no upper bound.
const infinity: u32 = 0x7FFF_FFFF;

/// What a class atom is.
const Atom = union(enum) {
    /// A character.
    char: u32,
    /// A set, built into the class handed in; `\s` and `\S` have
    /// instructions of their own outside a class.
    class: enum { space, not_space, other },
};

pub const Parser = struct {
    sys: *ExecBase,
    ub: *UnicodeBase,
    /// The pattern, a NUL past its end.
    text: [*:0]const u8,
    end: usize,
    /// Where the parse is.
    at: usize = 0,
    code: Buffer = .{},
    /// For each group after the whole match: its name and a NUL, and the
    /// alternative it was named in, 32 bits.
    names: Buffer = .{},
    /// `u` or `v`; `v`.
    unicode: bool,
    sets: bool,
    /// The flags as they hold where the parse is - a modifier group
    /// changes them for its inside.
    ignore_case: bool,
    multi_line: bool,
    dot_all: bool,
    /// Groups opened so far, the whole match counted.
    capture_count: u32 = 1,
    /// The groups in the whole pattern, and whether one has a name; null
    /// before they are counted.
    total_captures: ?u32 = null,
    has_named: ?bool = null,
    /// The alternative being parsed, counted across the pattern.
    name_scope: u32 = 0,
    /// The lowest address the parser's frames may reach.
    stack_floor: usize,
    /// Why and where the parse failed.
    error_code: i32 = regexp.REGEXPERR_OK,
    error_offset: u32 = 0,
    /// A group name being read.
    name: [name_size]u8 = undefined,

    /// The parse failed with `code` at byte `at`.
    pub fn fail(parser: *Parser, code: i32, at: usize) Failed {
        parser.error_code = code;
        parser.error_offset = @intCast(@min(at, parser.end));
        return error.Failed;
    }

    fn noMemory(parser: *Parser) Failed {
        return parser.fail(regexp.REGEXPERR_NOMEM, parser.at);
    }

    /// The byte at `at`: the NUL past the end there.
    fn byte(parser: *const Parser, at: usize) u8 {
        return parser.text[at];
    }

    /// No room on the stack for another level of nesting fails the
    /// parse.
    fn roomCheck(parser: *Parser) Failed!void {
        if (@frameAddress() < parser.stack_floor) return parser.fail(regexp.REGEXPERR_NESTING, parser.at);
    }

    // --- writing -----------------------------------------------------------

    fn emitOp(parser: *Parser, op: Op) void {
        parser.code.putByte(parser.sys, @intFromEnum(op));
    }

    fn emitOpU8(parser: *Parser, op: Op, value: u32) void {
        parser.emitOp(op);
        parser.code.putByte(parser.sys, @truncate(value));
    }

    fn emitOpU16(parser: *Parser, op: Op, value: u32) void {
        parser.emitOp(op);
        parser.code.putU16(parser.sys, @truncate(value));
    }

    /// The instruction and its 32-bit operand; where the operand is.
    fn emitOpU32(parser: *Parser, op: Op, value: u32) usize {
        parser.emitOp(op);
        const at = parser.code.size;
        parser.code.putU32(parser.sys, value);
        return at;
    }

    /// A jump to `target`, a place in the code.
    fn emitGoto(parser: *Parser, op: Op, target: usize) void {
        parser.emitOp(op);
        parser.code.putU32(parser.sys, offsetTo(parser.code.size, target));
    }

    fn emitGotoU8(parser: *Parser, op: Op, arg: u32, target: usize) void {
        parser.emitOpU8(op, arg);
        parser.code.putU32(parser.sys, offsetTo(parser.code.size, target));
    }

    fn emitGotoU8U32(parser: *Parser, op: Op, arg: u32, value: u32, target: usize) void {
        parser.emitOpU8(op, arg);
        parser.code.putU32(parser.sys, value);
        parser.code.putU32(parser.sys, offsetTo(parser.code.size, target));
    }

    /// Code made at `at` and the rest moved up; the parse failed
    /// without the memory.
    fn insert(parser: *Parser, at: usize, len: usize) Failed!void {
        if (!parser.code.insert(parser.sys, at, len)) return parser.noMemory();
    }

    fn emitChar(parser: *Parser, char: u32) void {
        if (char <= 0xFFFF) {
            parser.emitOpU16(if (parser.ignore_case) .char_i else .char, char);
        } else {
            parser.emitOp(if (parser.ignore_case) .char32_i else .char32);
            parser.code.putU32(parser.sys, char);
        }
    }

    /// A class's characters as an instruction: ranges of 16 bits where
    /// every run starts below U+10000 and the last ends there or runs to
    /// the end, else of 32 bits. An empty class matches nothing.
    fn emitRanges(parser: *Parser, ranges: *const Ranges) Failed!void {
        const points = ranges.slice();
        const count = points.len / 2;
        if (count >= 65535) return parser.fail(regexp.REGEXPERR_SIZE, parser.at);
        if (count == 0) {
            parser.emitOp(.char32);
            parser.code.putU32(parser.sys, 0xFFFF_FFFF);
            return;
        }
        var high = points[points.len - 1];
        if (high == _ranges.past_last) high = points[points.len - 2];
        if (high <= 0xFFFF) {
            parser.emitOpU16(if (parser.ignore_case) .range_i else .range, @intCast(count));
            var index: usize = 0;
            while (index < points.len) : (index += 2) {
                parser.code.putU16(parser.sys, @intCast(points[index]));
                const last = points[index + 1] -% 1;
                parser.code.putU16(parser.sys, if (last == _ranges.past_last - 1) 0xFFFF else @intCast(last));
            }
        } else {
            parser.emitOpU16(if (parser.ignore_case) .range32_i else .range32, @intCast(count));
            var index: usize = 0;
            while (index < points.len) : (index += 2) {
                parser.code.putU32(parser.sys, points[index]);
                parser.code.putU32(parser.sys, points[index + 1] -% 1);
            }
        }
    }

    /// A class with strings: each string an alternative, the longest
    /// first, then the characters; the empty string last of all.
    fn emitClass(parser: *Parser, class: *const Class) Failed!void {
        if (class.strings == 0) return parser.emitRanges(&class.ranges);
        const sys = parser.sys;
        const list: [*]*_class.Entry = @ptrCast(@alignCast(sys.AllocVec(@as(usize, class.strings) * @sizeOf(*_class.Entry), exec.MEMF_ANY) orelse return parser.noMemory()));
        defer sys.FreeVec(@ptrCast(list));
        var count: usize = 0;
        var has_empty = false;
        var entry = class.nextString(null);
        while (entry) |one| : (entry = class.nextString(one)) {
            if (one.len == 0) {
                has_empty = true;
            } else {
                list[count] = one;
                count += 1;
            }
        }
        sortLongestFirst(list[0..count]);

        var last_match: ?usize = null;
        for (list[0..count], 0..) |one, index| {
            const is_last = !has_empty and class.ranges.len == 0 and index == count - 1;
            var split: usize = 0;
            if (!is_last) split = parser.emitOpU32(.split_next_first, 0);
            for (one.chars()) |char| parser.emitChar(char);
            if (!is_last) {
                // The jumps to the end are chained through their operands
                // until it is known.
                last_match = parser.emitOpU32(.goto, if (last_match) |at| @intCast(at) else 0xFFFF_FFFF);
                if (parser.code.failed) return parser.noMemory();
                parser.code.putU32At(split, @intCast(parser.code.size - (split + 4)));
            }
        }
        if (class.ranges.len != 0) {
            const is_last = !has_empty;
            var split: usize = 0;
            if (!is_last) split = parser.emitOpU32(.split_next_first, 0);
            try parser.emitRanges(&class.ranges);
            if (parser.code.failed) return parser.noMemory();
            if (!is_last) parser.code.putU32At(split, @intCast(parser.code.size - (split + 4)));
        }
        if (parser.code.failed) return parser.noMemory();
        while (last_match) |at| {
            const next = _buffer.getU32(parser.code.bytes.? + at);
            parser.code.putU32At(at, @intCast(parser.code.size - (at + 4)));
            last_match = if (next == 0xFFFF_FFFF) null else next;
        }
    }

    // --- classes -----------------------------------------------------------

    /// One atom of a class, or of the pattern outside one: a character,
    /// or with `class` given a set built into it. `in_class` inside
    /// brackets.
    fn classAtom(parser: *Parser, class: ?*Class, at: *usize, in_class: bool) Failed!Atom {
        var place = at.*;
        const start = place;
        var char: u32 = parser.byte(place);
        switch (char) {
            '\\' => {
                place += 1;
                if (place >= parser.end) return parser.fail(regexp.REGEXPERR_END, place);
                char = parser.byte(place);
                place += 1;
                switch (char) {
                    'd', 'D', 's', 'S', 'w', 'W' => if (class) |into| {
                        const escape: _escapes.Escape = switch (char) {
                            'd', 'D' => .digit,
                            's', 'S' => .space,
                            else => .word,
                        };
                        _escapes.escapeClass(into, parser.sys, escape, char < 'a') catch return parser.noMemory();
                        at.* = place;
                        return .{ .class = if (char == 's') .space else if (char == 'S') .not_space else .other };
                    } else return parser.otherEscape(at, start, place),
                    'c' => {
                        const letter = parser.byte(place);
                        if ((letter >= 'a' and letter <= 'z') or (letter >= 'A' and letter <= 'Z') or
                            (((letter >= '0' and letter <= '9') or letter == '_') and in_class and !parser.unicode))
                        {
                            char = letter & 0x1F;
                            place += 1;
                        } else if (parser.unicode) {
                            return parser.fail(regexp.REGEXPERR_ESCAPE, start);
                        } else {
                            // A backslash, the `c` read after it.
                            place -= 1;
                            char = '\\';
                        }
                    },
                    '-' => if (!in_class and parser.unicode) return parser.fail(regexp.REGEXPERR_ESCAPE, start),
                    '&', '!', '#', '%', ',', ':', ';', '<', '=', '>', '@', '`', '~' => {
                        if (parser.unicode and (!in_class or !parser.sets)) return parser.fail(regexp.REGEXPERR_ESCAPE, start);
                    },
                    '^', '$', '\\', '.', '*', '+', '?', '(', ')', '[', ']', '{', '}', '|', '/' => {},
                    'p', 'P' => if (parser.unicode and class != null) {
                        try parser.parseProperty(class.?, &place, char == 'P');
                        at.* = place;
                        return .{ .class = .other };
                    } else return parser.otherEscape(at, start, place),
                    'q' => if (parser.sets and class != null and in_class) {
                        try parser.parseStrings(class.?, &place);
                        at.* = place;
                        return .{ .class = .other };
                    } else return parser.otherEscape(at, start, place),
                    else => return parser.otherEscape(at, start, place),
                }
                at.* = place;
                return .{ .char = char };
            },
            0 => if (place >= parser.end) return parser.fail(regexp.REGEXPERR_END, place),
            '&', '!', '#', '$', '%', '*', '+', ',', '.', ':', ';', '<', '=', '>', '?', '@', '^', '`', '~' => {
                // Doubled, these are the operators `v` keeps for later.
                if (in_class and parser.sets and parser.byte(place + 1) == char) return parser.fail(regexp.REGEXPERR_CLASS, place);
            },
            '(', ')', '[', ']', '{', '}', '/', '-', '|' => {
                if (in_class and parser.sets) return parser.fail(regexp.REGEXPERR_CLASS, place);
            },
            else => {},
        }
        return .{ .char = parser.plainChar(at) };
    }

    /// The character at `at`, as it is written.
    fn plainChar(parser: *Parser, at: *usize) u32 {
        return _escape.readUtf8(parser.text, at, parser.end);
    }

    /// An escape of one character after the backslash at `start`; the
    /// letter after it at `letter_end - 1`. Without `u`, one that is
    /// none is the letter itself.
    fn otherEscape(parser: *Parser, at: *usize, start: usize, letter_end: usize) Failed!Atom {
        var place = letter_end - 1;
        switch (_escape.readEscape(parser.text, &place, if (parser.unicode) .pairs else .none)) {
            .char => |char| {
                at.* = place;
                return .{ .char = char };
            },
            .malformed, .other => {
                if (parser.unicode) return parser.fail(regexp.REGEXPERR_ESCAPE, start);
                // The backslash is dropped.
                var letter = letter_end - 1;
                const char = parser.plainChar(&letter);
                at.* = letter;
                return .{ .char = char };
            },
        }
    }

    /// `\p{...}` after its letter, at `at`, into `class`.
    fn parseProperty(parser: *Parser, class: *Class, at: *usize, inverted: bool) Failed!void {
        var place = at.*;
        if (parser.byte(place) != '{') return parser.fail(regexp.REGEXPERR_BRACE, place);
        place += 1;
        var name: [property_size]u8 = undefined;
        var value: [property_size]u8 = undefined;
        var name_len: usize = 0;
        var value_len: usize = 0;
        var has_value = false;
        while (isPropertyChar(parser.byte(place))) : (place += 1) {
            if (name_len == name.len - 1) return parser.fail(regexp.REGEXPERR_PROPERTY, place);
            name[name_len] = parser.byte(place);
            name_len += 1;
        }
        name[name_len] = 0;
        if (parser.byte(place) == '=') {
            has_value = true;
            place += 1;
            while (isPropertyChar(parser.byte(place))) : (place += 1) {
                if (value_len == value.len - 1) return parser.fail(regexp.REGEXPERR_PROPERTY, place);
                value[value_len] = parser.byte(place);
                value_len += 1;
            }
        }
        value[value_len] = 0;
        if (parser.byte(place) != '}') return parser.fail(regexp.REGEXPERR_BRACE, place);
        const start = at.*;
        place += 1;
        _properties.property(class, parser.sys, parser.ub, name[0..name_len :0], if (has_value) value[0..value_len :0] else null, .{
            .inverted = inverted,
            .sets = parser.sets,
            .ignore_case = parser.ignore_case,
        }) catch |failure| return switch (failure) {
            error.NoMemory => parser.noMemory(),
            error.InvertedStrings => parser.fail(regexp.REGEXPERR_STRINGS, start),
            error.UnknownName, error.UnknownValue, error.NoSets => parser.fail(regexp.REGEXPERR_PROPERTY, start),
        };
        at.* = place;
    }

    /// `\q{...}` after its letter, at `at`: strings between bars, into
    /// `class`.
    fn parseStrings(parser: *Parser, class: *Class, at: *usize) Failed!void {
        const sys = parser.sys;
        var place = at.*;
        if (parser.byte(place) != '{') return parser.fail(regexp.REGEXPERR_BRACE, place);
        place += 1;
        // A string's characters, one point each.
        var chars: Ranges = .{};
        defer chars.free(sys);
        while (true) {
            chars.len = 0;
            while (parser.byte(place) != '}' and parser.byte(place) != '|') {
                const atom = try parser.classAtom(null, &place, true);
                chars.addPoint(sys, atom.char) catch return parser.noMemory();
            }
            class.add(sys, chars.slice()) catch return parser.noMemory();
            if (parser.byte(place) == '}') break;
            place += 1;
        }
        if (parser.ignore_case) class.mapCase(sys, parser.ub, true) catch return parser.noMemory();
        place += 1;
        at.* = place;
    }

    /// An operand of `&&` or `--`: a nested class, or an atom.
    fn parseSetOperand(parser: *Parser, class: *Class, at: *usize) Failed!void {
        if (parser.byte(at.*) == '[') return parser.parseNestedClass(class, at);
        switch (try parser.classAtom(class, at, true)) {
            .char => |char| {
                const image = if (parser.ignore_case) _case.canonical(parser.ub, char, parser.unicode) else char;
                class.ranges.joinRun(parser.sys, image, image) catch return parser.noMemory();
            },
            .class => {},
        }
    }

    /// A class in brackets at `at` into `class`, which is empty; with `v`
    /// the classes in it too.
    fn parseNestedClass(parser: *Parser, class: *Class, at: *usize) Failed!void {
        try parser.roomCheck();
        const sys = parser.sys;
        var place = at.* + 1;
        var invert = false;
        if (parser.byte(place) == '^') {
            place += 1;
            invert = true;
        }
        var is_first = true;
        while (parser.byte(place) != ']') {
            var operand: Class = .{};
            defer operand.free(sys);
            if (parser.byte(place) == '[' and parser.sets) {
                try parser.parseNestedClass(&operand, &place);
                class.apply(sys, &operand, .join) catch return parser.noMemory();
            } else {
                const range_start = place;
                const first = try parser.classAtom(&operand, &place, true);
                var as_atom = true;
                if (parser.byte(place) == '-' and parser.byte(place + 1) != ']') {
                    var after = place + 1;
                    if (parser.byte(place + 1) == '-' and parser.sets and is_first) {
                        // The first operand of `--`.
                    } else if (first == .class) {
                        if (parser.unicode) return parser.fail(regexp.REGEXPERR_RANGE, range_start);
                        // A class before `-` is a class and a `-`.
                    } else {
                        const second = try parser.classAtom(&operand, &after, true);
                        if (second == .class) {
                            if (parser.unicode) return parser.fail(regexp.REGEXPERR_RANGE, range_start);
                            // A `-` before a class is a `-`: the class
                            // is read again after it.
                            operand.free(sys);
                        } else {
                            as_atom = false;
                            place = after;
                            const low = first.char;
                            const high = second.char;
                            if (high < low) return parser.fail(regexp.REGEXPERR_RANGE, range_start);
                            if (parser.ignore_case) {
                                var run: Ranges = .{};
                                defer run.free(sys);
                                run.addRun(sys, low, high + 1) catch return parser.noMemory();
                                _case.mapRanges(&run, sys, parser.ub, parser.unicode) catch return parser.noMemory();
                                class.ranges.apply(sys, run.slice(), .join) catch return parser.noMemory();
                            } else {
                                class.ranges.joinRun(sys, low, high) catch return parser.noMemory();
                            }
                            is_first = false;
                        }
                    }
                }
                if (as_atom) switch (first) {
                    .class => class.apply(sys, &operand, .join) catch return parser.noMemory(),
                    .char => |char| {
                        const image = if (parser.ignore_case) _case.canonical(parser.ub, char, parser.unicode) else char;
                        class.ranges.joinRun(sys, image, image) catch return parser.noMemory();
                    },
                };
            }
            if (parser.sets and is_first) {
                if (parser.byte(place) == '&' and parser.byte(place + 1) == '&' and parser.byte(place + 2) != '&') {
                    try parser.parseOperation(class, &place, .intersect);
                } else if (parser.byte(place) == '-' and parser.byte(place + 1) == '-') {
                    try parser.parseOperation(class, &place, .subtract);
                }
            }
            is_first = false;
        }
        place += 1;
        if (invert) {
            if (class.strings != 0) return parser.fail(regexp.REGEXPERR_STRINGS, at.*);
            class.ranges.invert(sys) catch return parser.noMemory();
        }
        at.* = place;
    }

    /// `&&` or `--` and their operands up to the class's end, at `at`.
    fn parseOperation(parser: *Parser, class: *Class, at: *usize, op: _class.Op) Failed!void {
        const sys = parser.sys;
        var place = at.*;
        const sign: u8 = if (op == .intersect) '&' else '-';
        while (parser.byte(place) != ']') {
            const is_sign = parser.byte(place) == sign and parser.byte(place + 1) == sign and
                (op != .intersect or parser.byte(place + 2) != '&');
            if (!is_sign) return parser.fail(regexp.REGEXPERR_CLASS, place);
            place += 2;
            var operand: Class = .{};
            defer operand.free(sys);
            try parser.parseSetOperand(&operand, &place);
            class.apply(sys, &operand, op) catch return parser.noMemory();
        }
        at.* = place;
    }

    // --- groups ------------------------------------------------------------

    /// A group's name at `at`, the byte after `<`, into `name`, `at`
    /// past its `>`; false when it is no name.
    fn parseGroupName(parser: *Parser, at: *usize) bool {
        var place = at.*;
        var len: usize = 0;
        while (true) {
            var char: u32 = parser.byte(place);
            if (char == '\\') {
                place += 1;
                if (parser.byte(place) != 'u') return false;
                char = switch (_escape.readEscape(parser.text, &place, .pairs)) {
                    .char => |value| value,
                    else => return false,
                };
            } else if (char == '>') {
                break;
            } else if (char >= 0x80) {
                char = _escape.readUtf8(parser.text, &place, parser.end);
            } else {
                place += 1;
            }
            if (char > 0x10FFFF) return false;
            const fits = if (len == 0)
                char == '$' or char == '_' or parser.ub.IsIdStart(char)
            else
                char == '$' or char == 0x200C or char == 0x200D or parser.ub.IsIdContinue(char);
            if (!fits) return false;
            if (len + 4 + 1 > parser.name.len) return false;
            len += _escape.writeUtf8(parser.name[len..].ptr, char);
        }
        if (len == 0) return false;
        parser.name[len] = 0;
        at.* = place + 1;
        return true;
    }

    /// The name just read.
    fn nameRead(parser: *const Parser) []const u8 {
        var len: usize = 0;
        while (parser.name[len] != 0) len += 1;
        return parser.name[0..len];
    }

    /// The groups of the whole pattern counted, the whole match among
    /// them; with `wanted`, instead, how many of them are so named, each
    /// one's number written into the code when `emit`.
    fn scanGroups(parser: *Parser, wanted: ?[]const u8, emit: bool) u32 {
        var index: u32 = 1;
        var found: u32 = 0;
        var has_named = false;
        var place: usize = 0;
        while (place < parser.end) : (place += 1) {
            switch (parser.byte(place)) {
                '(' => {
                    if (parser.byte(place + 1) == '?') {
                        if (parser.byte(place + 2) == '<' and parser.byte(place + 3) != '=' and parser.byte(place + 3) != '!') {
                            has_named = true;
                            if (wanted) |name| {
                                var after = place + 3;
                                if (parser.parseGroupName(&after)) {
                                    if (eql(parser.nameRead(), name)) {
                                        if (emit) parser.code.putByte(parser.sys, @intCast(index));
                                        found += 1;
                                    }
                                    // The loop steps past the last byte read.
                                    place = after - 1;
                                }
                            }
                            index += 1;
                            if (index >= _program.max_groups) break;
                        }
                    } else {
                        index += 1;
                        if (index >= _program.max_groups) break;
                    }
                },
                '\\' => place += 1,
                '[' => {
                    place += 1;
                    while (place < parser.end and parser.byte(place) != ']') : (place += 1) {
                        if (parser.byte(place) == '\\') place += 1;
                    }
                },
                else => {},
            }
        }
        if (wanted != null) return found;
        parser.has_named = has_named;
        return index;
    }

    /// The groups in the whole pattern, the whole match counted.
    fn totalCaptures(parser: *Parser) u32 {
        if (parser.total_captures == null) parser.total_captures = parser.scanGroups(null, false);
        return parser.total_captures.?;
    }

    fn hasNamedCaptures(parser: *Parser) bool {
        if (parser.has_named == null) _ = parser.totalCaptures();
        return parser.has_named.?;
    }

    /// How many groups before the parse are called `name`, each one's
    /// number written into the code when `emit`.
    fn findGroupName(parser: *Parser, name: []const u8, emit: bool) u32 {
        const names = parser.names.slice();
        var index: u32 = 1;
        var found: u32 = 0;
        var place: usize = 0;
        while (place < names.len) : (index += 1) {
            const len = lengthAt(names, place);
            if (eql(names[place..][0..len], name)) {
                if (emit) parser.code.putByte(parser.sys, @intCast(index));
                found += 1;
            }
            place += len + 1 + 4;
        }
        return found;
    }

    /// Whether a group in the same alternative already has the name.
    fn isDuplicateName(parser: *Parser, name: []const u8) bool {
        const names = parser.names.slice();
        var place: usize = 0;
        while (place < names.len) {
            const len = lengthAt(names, place);
            const scope = _buffer.getU32(names[place + len + 1 ..].ptr);
            if (scope == parser.name_scope and eql(names[place..][0..len], name)) return true;
            place += len + 1 + 4;
        }
        return false;
    }

    /// A group's entry in the names: its name, empty for none, and the
    /// alternative.
    fn addName(parser: *Parser, name: []const u8) void {
        parser.names.putBytes(parser.sys, name);
        parser.names.putByte(parser.sys, 0);
        parser.names.putU32(parser.sys, parser.name_scope);
    }

    /// The flags of a modifier group, at `at`: a mask of i, m and s.
    fn parseModifiers(parser: *Parser, at: *usize) Failed!u32 {
        var mask: u32 = 0;
        while (true) : (at.* += 1) {
            const flag: u32 = switch (parser.byte(at.*)) {
                'i' => regexp.REGEXPF_IGNORECASE,
                'm' => regexp.REGEXPF_MULTILINE,
                's' => regexp.REGEXPF_DOTALL,
                else => return mask,
            };
            if (mask & flag != 0) return parser.fail(regexp.REGEXPERR_MODIFIER, at.*);
            mask |= flag;
        }
    }

    fn expect(parser: *Parser, at: *usize, char: u8, code: i32) Failed!void {
        if (parser.byte(at.*) != char) return parser.fail(code, at.*);
        at.* += 1;
    }

    // --- terms ---------------------------------------------------------------

    /// Alternatives up to a `)` or the end.
    pub fn parseDisjunction(parser: *Parser, backward: bool) Failed!void {
        try parser.roomCheck();
        const start = parser.code.size;
        try parser.parseAlternative(backward);
        while (parser.byte(parser.at) == '|') {
            parser.at += 1;
            const len = parser.code.size - start;
            // A split in front of what came before, to what comes after.
            try parser.insert(start, 5);
            parser.code.bytes.?[start] = @intFromEnum(Op.split_next_first);
            parser.code.putU32At(start + 1, @intCast(len + 5));
            const jump = parser.emitOpU32(.goto, 0);
            parser.name_scope += 1;
            try parser.parseAlternative(backward);
            if (parser.code.failed) return parser.noMemory();
            parser.code.putU32At(jump, @intCast(parser.code.size - (jump + 4)));
        }
    }

    /// Terms up to a `|`, a `)` or the end; inside a lookbehind each is
    /// put in front of those before it.
    fn parseAlternative(parser: *Parser, backward: bool) Failed!void {
        const start = parser.code.size;
        while (parser.at < parser.end) {
            const here = parser.byte(parser.at);
            if (here == '|' or here == ')') break;
            const term_start = parser.code.size;
            try parser.parseTerm(backward);
            if (backward and !parser.code.failed) {
                const end = parser.code.size;
                const term_size = end - term_start;
                if (!parser.code.claim(parser.sys, term_size)) return parser.noMemory();
                const bytes = parser.code.bytes.?;
                // Everything from the alternative's start moved up by the
                // term's size - the term lands past the end - and the term
                // put in front.
                var index = end;
                while (index > start) : (index -= 1) bytes[index - 1 + term_size] = bytes[index - 1];
                @memcpy(bytes[start..][0..term_size], bytes[end..][0..term_size]);
            }
        }
    }

    /// One term at the parse's place: an assertion, or an atom with the
    /// quantifier after it.
    fn parseTerm(parser: *Parser, backward: bool) Failed!void {
        const sys = parser.sys;
        var place = parser.at;
        // Where the atom a quantifier repeats starts, and the groups
        // before it.
        var atom_start: ?usize = null;
        var atom_captures: u32 = 0;
        const char = parser.byte(place);
        parse: {
            switch (char) {
                '^' => {
                    place += 1;
                    parser.emitOp(if (parser.multi_line) .line_start_m else .line_start);
                    break :parse;
                },
                '$' => {
                    place += 1;
                    parser.emitOp(if (parser.multi_line) .line_end_m else .line_end);
                    break :parse;
                },
                '.' => {
                    place += 1;
                    atom_start = parser.code.size;
                    atom_captures = parser.capture_count;
                    if (backward) parser.emitOp(.prev);
                    parser.emitOp(if (parser.dot_all) .any else .dot);
                    if (backward) parser.emitOp(.prev);
                    break :parse;
                },
                '{' => {
                    if (parser.unicode) return parser.fail(regexp.REGEXPERR_SYNTAX, place);
                    if (!_escape.isDigit(parser.byte(place + 1))) break :parse try parser.parseAtom(&place, backward, &atom_start, &atom_captures);
                    // A count with nothing before it, or a `{` as itself.
                    var after = place + 1;
                    _ = _escape.readDigits(parser.text, &after, true);
                    if (parser.byte(after) == ',') {
                        after += 1;
                        if (_escape.isDigit(parser.byte(after))) _ = _escape.readDigits(parser.text, &after, true);
                    }
                    if (parser.byte(after) != '}') break :parse try parser.parseAtom(&place, backward, &atom_start, &atom_captures);
                    return parser.fail(regexp.REGEXPERR_REPEAT, place);
                },
                '*', '+', '?' => return parser.fail(regexp.REGEXPERR_REPEAT, place),
                '(' => {
                    try parser.parseGroup(&place, backward, &atom_start, &atom_captures);
                    break :parse;
                },
                '\\' => switch (parser.byte(place + 1)) {
                    'b', 'B' => {
                        const word_i = parser.ignore_case and parser.unicode;
                        parser.emitOp(if (parser.byte(place + 1) == 'b')
                            (if (word_i) Op.word_boundary_i else Op.word_boundary)
                        else
                            (if (word_i) Op.not_word_boundary_i else Op.not_word_boundary));
                        place += 2;
                        break :parse;
                    },
                    'k' => {
                        try parser.parseNamedReference(&place, backward, &atom_start, &atom_captures);
                        break :parse;
                    },
                    '0' => {
                        place += 2;
                        var value: u32 = 0;
                        if (parser.unicode) {
                            if (_escape.isDigit(parser.byte(place))) return parser.fail(regexp.REGEXPERR_BACKREF, place - 2);
                        } else if (parser.byte(place) >= '0' and parser.byte(place) <= '7') {
                            // The old octal escapes.
                            value = parser.byte(place) - '0';
                            place += 1;
                            if (parser.byte(place) >= '0' and parser.byte(place) <= '7') {
                                value = (value << 3) + (parser.byte(place) - '0');
                                place += 1;
                            }
                        }
                        parser.emitAtomChar(value, backward, &atom_start, &atom_captures);
                        break :parse;
                    },
                    '1'...'9' => {
                        try parser.parseBackReference(&place, backward, &atom_start, &atom_captures);
                        break :parse;
                    },
                    else => break :parse try parser.parseAtom(&place, backward, &atom_start, &atom_captures),
                },
                '[' => {
                    atom_start = parser.code.size;
                    atom_captures = parser.capture_count;
                    if (backward) parser.emitOp(.prev);
                    var class: Class = .{};
                    defer class.free(sys);
                    try parser.parseNestedClass(&class, &place);
                    try parser.emitClass(&class);
                    if (backward) parser.emitOp(.prev);
                    break :parse;
                },
                ']', '}' => {
                    if (parser.unicode) return parser.fail(regexp.REGEXPERR_SYNTAX, place);
                    break :parse try parser.parseAtom(&place, backward, &atom_start, &atom_captures);
                },
                else => break :parse try parser.parseAtom(&place, backward, &atom_start, &atom_captures),
            }
        }
        try parser.parseQuantifier(&place, atom_start, atom_captures);
        parser.at = place;
    }

    /// The atom at `at`: a character or a class escape.
    fn parseAtom(parser: *Parser, at: *usize, backward: bool, atom_start: *?usize, atom_captures: *u32) Failed!void {
        var class: Class = .{};
        defer class.free(parser.sys);
        switch (try parser.classAtom(&class, at, false)) {
            .char => |char| parser.emitAtomChar(char, backward, atom_start, atom_captures),
            .class => |kind| {
                atom_start.* = parser.code.size;
                atom_captures.* = parser.capture_count;
                if (backward) parser.emitOp(.prev);
                switch (kind) {
                    .space => parser.emitOp(.space),
                    .not_space => parser.emitOp(.not_space),
                    .other => try parser.emitClass(&class),
                }
                if (backward) parser.emitOp(.prev);
            },
        }
    }

    /// A character as an atom, as the case wants it.
    fn emitAtomChar(parser: *Parser, char: u32, backward: bool, atom_start: *?usize, atom_captures: *u32) void {
        atom_start.* = parser.code.size;
        atom_captures.* = parser.capture_count;
        if (backward) parser.emitOp(.prev);
        parser.emitChar(if (parser.ignore_case) _case.canonical(parser.ub, char, parser.unicode) else char);
        if (backward) parser.emitOp(.prev);
    }

    /// A group at `at`, its `(`: plain, named, a modifier group, a
    /// lookahead or a lookbehind.
    fn parseGroup(parser: *Parser, at: *usize, backward: bool, atom_start: *?usize, atom_captures: *u32) Failed!void {
        var place = at.*;
        const start = place;
        if (parser.byte(place + 1) == '?') {
            const kind = parser.byte(place + 2);
            if (kind == ':') {
                place += 3;
                atom_start.* = parser.code.size;
                atom_captures.* = parser.capture_count;
                parser.at = place;
                try parser.parseDisjunction(backward);
                place = parser.at;
                try parser.expect(&place, ')', regexp.REGEXPERR_PAREN);
            } else if (kind == 'i' or kind == 'm' or kind == 's' or kind == '-') {
                place += 2;
                const add = try parser.parseModifiers(&place);
                var remove: u32 = 0;
                if (parser.byte(place) == '-') {
                    place += 1;
                    remove = try parser.parseModifiers(&place);
                }
                if ((add == 0 and remove == 0) or add & remove != 0) return parser.fail(regexp.REGEXPERR_MODIFIER, start);
                try parser.expect(&place, ':', regexp.REGEXPERR_MODIFIER);
                const saved_ignore_case = parser.ignore_case;
                const saved_multi_line = parser.multi_line;
                const saved_dot_all = parser.dot_all;
                parser.ignore_case = modified(parser.ignore_case, add, remove, regexp.REGEXPF_IGNORECASE);
                parser.multi_line = modified(parser.multi_line, add, remove, regexp.REGEXPF_MULTILINE);
                parser.dot_all = modified(parser.dot_all, add, remove, regexp.REGEXPF_DOTALL);
                atom_start.* = parser.code.size;
                atom_captures.* = parser.capture_count;
                parser.at = place;
                try parser.parseDisjunction(backward);
                place = parser.at;
                try parser.expect(&place, ')', regexp.REGEXPERR_PAREN);
                parser.ignore_case = saved_ignore_case;
                parser.multi_line = saved_multi_line;
                parser.dot_all = saved_dot_all;
            } else if (kind == '=' or kind == '!' or (kind == '<' and (parser.byte(place + 3) == '=' or parser.byte(place + 3) == '!'))) {
                const behind = kind == '<';
                const negative = (if (behind) parser.byte(place + 3) else kind) == '!';
                place += if (behind) 4 else 3;
                // Without `u`, a lookahead may be repeated.
                if (!parser.unicode and !behind) {
                    atom_start.* = parser.code.size;
                    atom_captures.* = parser.capture_count;
                }
                const jump = parser.emitOpU32(if (negative) .negative_lookahead else .lookahead, 0);
                parser.at = place;
                try parser.parseDisjunction(behind);
                place = parser.at;
                try parser.expect(&place, ')', regexp.REGEXPERR_PAREN);
                parser.emitOp(if (negative) .negative_lookahead_match else .lookahead_match);
                if (parser.code.failed) return parser.noMemory();
                parser.code.putU32At(jump, @intCast(parser.code.size - (jump + 4)));
            } else if (kind == '<') {
                place += 3;
                if (!parser.parseGroupName(&place)) return parser.fail(regexp.REGEXPERR_NAME, start + 3);
                const name = parser.nameRead();
                if (parser.isDuplicateName(name)) return parser.fail(regexp.REGEXPERR_NAME, start + 3);
                parser.addName(name);
                parser.has_named = true;
                try parser.parseCapture(&place, backward, atom_start, atom_captures);
            } else {
                return parser.fail(regexp.REGEXPERR_GROUP, start);
            }
        } else {
            place += 1;
            parser.addName("");
            try parser.parseCapture(&place, backward, atom_start, atom_captures);
        }
        at.* = place;
    }

    /// A group's inside and its `)`, its place saved on both sides.
    fn parseCapture(parser: *Parser, at: *usize, backward: bool, atom_start: *?usize, atom_captures: *u32) Failed!void {
        if (parser.capture_count >= _program.max_groups) return parser.fail(regexp.REGEXPERR_GROUPS, at.*);
        atom_start.* = parser.code.size;
        atom_captures.* = parser.capture_count;
        const index = parser.capture_count;
        parser.capture_count += 1;
        parser.emitOpU8(if (backward) .save_end else .save_start, index);
        parser.at = at.*;
        try parser.parseDisjunction(backward);
        var place = parser.at;
        parser.emitOpU8(if (backward) .save_start else .save_end, index);
        try parser.expect(&place, ')', regexp.REGEXPERR_PAREN);
        at.* = place;
    }

    /// `\k<name>` at `at`: a reference to every group so named.
    fn parseNamedReference(parser: *Parser, at: *usize, backward: bool, atom_start: *?usize, atom_captures: *u32) Failed!void {
        const start = at.*;
        // Without `u` and named groups, `\k` is a `k`.
        const strict = parser.unicode or parser.hasNamedCaptures();
        if (parser.byte(start + 2) != '<') {
            if (strict) return parser.fail(regexp.REGEXPERR_NAME, start);
            return parser.parseAtom(at, backward, atom_start, atom_captures);
        }
        var after = start + 3;
        if (!parser.parseGroupName(&after)) {
            if (strict) return parser.fail(regexp.REGEXPERR_NAME, start);
            return parser.parseAtom(at, backward, atom_start, atom_captures);
        }
        // Kept apart: scanning the pattern reads names into `name`.
        var kept: [name_size]u8 = undefined;
        const name = kept[0..parser.nameRead().len];
        @memcpy(name, parser.nameRead());
        var forward = false;
        var count = parser.findGroupName(name, false);
        if (count == 0) {
            // A group after the reference.
            count = parser.scanGroups(name, false);
            if (count == 0) {
                if (strict) return parser.fail(regexp.REGEXPERR_NAME, start);
                return parser.parseAtom(at, backward, atom_start, atom_captures);
            }
            forward = true;
        }
        atom_start.* = parser.code.size;
        atom_captures.* = parser.capture_count;
        parser.emitOpU8(referenceOp(backward, parser.ignore_case), count);
        if (forward) {
            _ = parser.scanGroups(name, true);
        } else {
            _ = parser.findGroupName(name, true);
        }
        at.* = after;
    }

    /// `\1` and on at `at`: a back reference, or without `u` past the
    /// groups an octal escape or a digit.
    fn parseBackReference(parser: *Parser, at: *usize, backward: bool, atom_start: *?usize, atom_captures: *u32) Failed!void {
        const start = at.*;
        var place = start + 1;
        const digits_start = place;
        const number = _escape.readDigits(parser.text, &place, false);
        if (number == null or (number.? >= parser.capture_count and number.? >= parser.totalCaptures())) {
            if (parser.unicode) return parser.fail(regexp.REGEXPERR_BACKREF, start);
            // The old octal escapes, or the digit itself.
            place = digits_start;
            var value: u32 = 0;
            if (parser.byte(place) <= '7') {
                if (parser.byte(place) <= '3') {
                    value = parser.byte(place) - '0';
                    place += 1;
                }
                if (parser.byte(place) >= '0' and parser.byte(place) <= '7') {
                    value = (value << 3) + (parser.byte(place) - '0');
                    place += 1;
                    if (parser.byte(place) >= '0' and parser.byte(place) <= '7') {
                        value = (value << 3) + (parser.byte(place) - '0');
                        place += 1;
                    }
                }
            } else {
                value = parser.byte(place);
                place += 1;
            }
            parser.emitAtomChar(value, backward, atom_start, atom_captures);
            at.* = place;
            return;
        }
        atom_start.* = parser.code.size;
        atom_captures.* = parser.capture_count;
        parser.emitOpU8(referenceOp(backward, parser.ignore_case), 1);
        parser.code.putByte(parser.sys, @intCast(number.?));
        at.* = place;
    }

    /// A quantifier at `at`, if one is there, put round the atom that
    /// starts at `atom_start`, `atom_captures` groups before it; with no
    /// atom, there is nothing to repeat.
    fn parseQuantifier(parser: *Parser, at: *usize, atom_start_in: ?usize, atom_captures: u32) Failed!void {
        var place = at.*;
        const start = place;
        var min: u32 = undefined;
        var max: u32 = undefined;
        switch (parser.byte(place)) {
            '*' => {
                place += 1;
                min = 0;
                max = infinity;
            },
            '+' => {
                place += 1;
                min = 1;
                max = infinity;
            },
            '?' => {
                place += 1;
                min = 0;
                max = 1;
            },
            '{' => {
                if (!_escape.isDigit(parser.byte(place + 1))) {
                    if (parser.unicode) return parser.fail(regexp.REGEXPERR_COUNT, place);
                    return;
                }
                place += 1;
                min = _escape.readDigits(parser.text, &place, true).?;
                max = min;
                if (parser.byte(place) == ',') {
                    place += 1;
                    if (_escape.isDigit(parser.byte(place))) {
                        max = _escape.readDigits(parser.text, &place, true).?;
                        if (max < min) return parser.fail(regexp.REGEXPERR_COUNT, start);
                    } else {
                        max = infinity;
                    }
                }
                if (parser.byte(place) != '}') {
                    // Without `u`, a `{` that starts no count is itself.
                    if (!parser.unicode) return;
                    return parser.fail(regexp.REGEXPERR_COUNT, start);
                }
                place += 1;
            },
            else => return,
        }
        var greedy = true;
        if (parser.byte(place) == '?') {
            place += 1;
            greedy = false;
        }
        at.* = place;
        var atom_start = atom_start_in orelse return parser.fail(regexp.REGEXPERR_REPEAT, start);
        if (parser.code.failed) return parser.noMemory();

        var need_capture_init = false;
        var check_advance = needCheckAdvance(parser.code.slice()[atom_start..], &need_capture_init);
        const has_captures = atom_captures != parser.capture_count;
        if (need_capture_init and has_captures) {
            try parser.insert(atom_start, 3);
            const bytes = parser.code.bytes.?;
            bytes[atom_start] = @intFromEnum(Op.save_reset);
            bytes[atom_start + 1] = @intCast(atom_captures);
            bytes[atom_start + 2] = @intCast(parser.capture_count - 1);
        }
        const len = parser.code.size - atom_start;
        const advance_len: usize = if (check_advance) 2 else 0;
        if (min == 0) {
            // The groups unset for when the atom is not matched at all.
            if (!need_capture_init and has_captures) {
                try parser.insert(atom_start, 3);
                const bytes = parser.code.bytes.?;
                bytes[atom_start] = @intFromEnum(Op.save_reset);
                bytes[atom_start + 1] = @intCast(atom_captures);
                bytes[atom_start + 2] = @intCast(parser.capture_count - 1);
                atom_start += 3;
            }
            if (max == 0) {
                parser.code.size = atom_start;
            } else if (max == 1 or max == infinity) {
                const has_goto = max == infinity;
                try parser.insert(atom_start, 5 + advance_len);
                const bytes = parser.code.bytes.?;
                bytes[atom_start] = @intFromEnum(if (greedy) Op.split_next_first else Op.split_goto_first);
                parser.code.putU32At(atom_start + 1, @intCast(len + (if (has_goto) @as(usize, 5) else 0) + advance_len * 2));
                if (check_advance) {
                    bytes[atom_start + 5] = @intFromEnum(Op.set_char_pos);
                    bytes[atom_start + 6] = 0;
                    parser.emitOpU8(.check_advance, 0);
                }
                if (has_goto) parser.emitGoto(.goto, atom_start);
            } else {
                try parser.insert(atom_start, 11 + advance_len);
                const bytes = parser.code.bytes.?;
                var pos = atom_start;
                bytes[pos] = @intFromEnum(if (greedy) Op.split_next_first else Op.split_goto_first);
                parser.code.putU32At(pos + 1, @intCast(6 + advance_len + len + 10));
                pos += 5;
                bytes[pos] = @intFromEnum(Op.set_i32);
                bytes[pos + 1] = 0;
                parser.code.putU32At(pos + 2, max);
                pos += 6;
                const loop_start = pos;
                if (check_advance) {
                    bytes[pos] = @intFromEnum(Op.set_char_pos);
                    bytes[pos + 1] = 0;
                }
                parser.emitGotoU8U32(loopOp(check_advance, greedy), 0, max, loop_start);
            }
        } else if (min == 1 and max == infinity and !check_advance) {
            parser.emitGoto(if (greedy) .split_goto_first else .split_next_first, atom_start);
        } else {
            if (min == max) check_advance = false;
            const advance: usize = if (check_advance) 2 else 0;
            try parser.insert(atom_start, 6 + advance);
            const bytes = parser.code.bytes.?;
            var pos = atom_start;
            bytes[pos] = @intFromEnum(Op.set_i32);
            bytes[pos + 1] = 0;
            parser.code.putU32At(pos + 2, max);
            pos += 6;
            const loop_start = pos;
            if (check_advance) {
                bytes[pos] = @intFromEnum(Op.set_char_pos);
                bytes[pos + 1] = 0;
            }
            if (min == max) {
                parser.emitGotoU8(.loop, 0, loop_start);
            } else {
                parser.emitGotoU8U32(loopOp(check_advance, greedy), 0, max - min, loop_start);
            }
        }
    }
};

/// A jump's offset from the end of its operand, at `operand_end`, to
/// `target`.
fn offsetTo(operand_end: usize, target: usize) u32 {
    return @truncate(@as(u64, @bitCast(@as(i64, @intCast(target)) - @as(i64, @intCast(operand_end + 4)))));
}

fn modified(value: bool, add: u32, remove: u32, flag: u32) bool {
    if (remove & flag != 0) return false;
    if (add & flag != 0) return true;
    return value;
}

fn referenceOp(backward: bool, ignore_case: bool) Op {
    if (backward) return if (ignore_case) .backward_back_reference_i else .backward_back_reference;
    return if (ignore_case) .back_reference_i else .back_reference;
}

/// The loop's split: the jump back first when greedy.
fn loopOp(check_advance: bool, greedy: bool) Op {
    if (check_advance) return if (greedy) .loop_check_adv_split_goto_first else .loop_check_adv_split_next_first;
    return if (greedy) .loop_split_goto_first else .loop_split_next_first;
}

fn isPropertyChar(char: u8) bool {
    return (char >= '0' and char <= '9') or (char >= 'A' and char <= 'Z') or (char >= 'a' and char <= 'z') or char == '_';
}

fn eql(one: []const u8, other: []const u8) bool {
    if (one.len != other.len) return false;
    for (one, other) |a_byte, b_byte| {
        if (a_byte != b_byte) return false;
    }
    return true;
}

/// The length of the NUL-ended name at `at`.
fn lengthAt(names: []const u8, at: usize) usize {
    var len: usize = 0;
    while (names[at + len] != 0) len += 1;
    return len;
}

/// Whether a repeated atom needs the check that it moved - false when
/// each round surely reads a character -, and whether its groups must
/// be unset on each round.
fn needCheckAdvance(code: []const u8, need_capture_init: *bool) bool {
    var check = true;
    var captures = false;
    var at: usize = 0;
    scan: while (at < code.len) {
        const op = _program.opAt(code.ptr, at);
        var len: usize = _program.sizeOf(op);
        switch (op) {
            .range, .range_i => {
                len += @as(usize, _buffer.getU16(code.ptr + at + 1)) * 4;
                check = false;
            },
            .range32, .range32_i => {
                len += @as(usize, _buffer.getU16(code.ptr + at + 1)) * 8;
                check = false;
            },
            .char, .char_i, .char32, .char32_i, .dot, .any, .space, .not_space => check = false,
            .line_start, .line_start_m, .line_end, .line_end_m, .set_i32, .set_char_pos => {},
            .word_boundary, .word_boundary_i, .not_word_boundary, .not_word_boundary_i, .prev => {},
            .save_start, .save_end, .save_reset => {},
            .back_reference, .back_reference_i, .backward_back_reference, .backward_back_reference_i => {
                len += code[at + 1];
                captures = true;
            },
            else => {
                captures = true;
                break :scan;
            },
        }
        at += len;
    }
    need_capture_init.* = captures;
    return check;
}

/// The strings longest first: an insertion sort, the classes' strings
/// being few.
fn sortLongestFirst(list: []*_class.Entry) void {
    var index: usize = 1;
    while (index < list.len) : (index += 1) {
        const entry = list[index];
        var place = index;
        while (place > 0 and list[place - 1].len < entry.len) : (place -= 1) list[place] = list[place - 1];
        list[place] = entry;
    }
}

/// The registers the loops use: each `set_i32` and `set_char_pos` takes
/// the next, the instruction that ends its loop gives it back, and each
/// is given its number. Null past 255.
pub fn countRegisters(code: []u8) ?u32 {
    var depth: u32 = 0;
    var deepest: u32 = 0;
    var at: usize = 0;
    while (at < code.len) {
        const op = _program.opAt(code.ptr, at);
        var len: usize = _program.sizeOf(op);
        switch (op) {
            .set_i32, .set_char_pos => {
                code[at + 1] = @intCast(depth & 0xFF);
                depth += 1;
                if (depth > deepest) {
                    if (depth > _program.max_registers) return null;
                    deepest = depth;
                }
            },
            .check_advance, .loop, .loop_split_goto_first, .loop_split_next_first => {
                depth -= 1;
                code[at + 1] = @intCast(depth);
            },
            .loop_check_adv_split_goto_first, .loop_check_adv_split_next_first => {
                depth -= 2;
                code[at + 1] = @intCast(depth);
            },
            .range, .range_i => len += @as(usize, _buffer.getU16(code.ptr + at + 1)) * 4,
            .range32, .range32_i => len += @as(usize, _buffer.getU16(code.ptr + at + 1)) * 8,
            .back_reference, .back_reference_i, .backward_back_reference, .backward_back_reference_i => len += code[at + 1],
            else => {},
        }
        at += len;
    }
    return deepest;
}
