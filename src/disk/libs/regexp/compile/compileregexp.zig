// SPDX-License-Identifier: MIT
//! CompileRegExp: a pattern made into the program the matcher runs.
//!
//! The parser (`_parse.zig`) and a copy of the pattern with a NUL after
//! it are one block, taken for the call; the program is written into a
//! buffer that grows, and copied at the end into a block of its own
//! size, the groups' names after it when one has a name.

const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const ExecBase = sdk.interface.exec.ExecBase;
const RegExpBase = @import("../regexp_base.zig").RegExpBase;
const _parse = @import("_parse.zig");
const _buffer = @import("_buffer.zig");
const _program = @import("../program/_program.zig");
const Parser = _parse.Parser;

/// The stack the parser leaves free below the frame of the level it
/// checks, for what it calls under it: the most that takes, measured
/// with `C:test/RegExp STACK`, is a property compiled caseless, folded
/// by unicode.library - 2.7 KiB on RISC-V 64, 2.2 KiB on x86-64; a
/// class folded on the ESP32-P4, 0.9 KiB -, and half of that again.
const stack_margin: usize = 4 * 1024;
/// The stack the parser may take where the caller's is not a task's -
/// a test on the host.
const host_stack: usize = 256 * 1024;

/// Compiles a regular expression.
///
/// SYNOPSIS:
/// ```zig
/// fn CompileRegExp(base: *RegExpBase, pattern: [*]const u8, length: usize, flags: u32, report: ?*regexp.Error) ?*regexp.RegExp
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `pattern`: the pattern, UTF-8, in ECMAScript's syntax, without the
///   slashes around it; it needs no NUL at its end.
/// - `length`: its length in bytes.
/// - `flags`: `REGEXPF_IGNORECASE`, `REGEXPF_MULTILINE`,
///   `REGEXPF_DOTALL`, `REGEXPF_UNICODE`, `REGEXPF_UNICODESETS`,
///   `REGEXPF_STICKY`, or none.
/// - `report`: filled in with why and where compiling stopped, or with
///   `REGEXPERR_OK`; null when that is not wanted.
///
/// RESULT:
/// The compiled pattern; null when it is not one or there was no memory,
/// `report` saying which (`REGEXPERR_*`) and the byte of the pattern
/// where.
///
/// BEHAVIOR:
/// The syntax is ECMAScript's, with its annex B where neither
/// `REGEXPF_UNICODE` nor `REGEXPF_UNICODESETS` is given: a `{` or `]` that
/// starts nothing is itself, `\8` is `8`, `\1` past the groups an octal
/// escape, and an escape of a letter that has no meaning the letter. With
/// either, those are errors, `\u{...}` and `\p{...}` are read, and an
/// escaped surrogate pair is one character. `REGEXPF_UNICODESETS` adds
/// classes inside classes, `&&` and `--` between them, `\q{...}` and the
/// properties of strings. A character above U+FFFF is one character with
/// or without them.
///
/// `(?i:...)`, `(?-i:...)` and the like set `i`, `m` and `s` for their
/// inside. A group may be named once in each alternative. A pattern has
/// at most 255 groups, the whole match counted.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no - it allocates.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The pattern stays the caller's and may go once the call answers. The
/// compiled pattern is the caller's, given back with `FreeRegExp`; it is
/// only read after this, so any number of tasks may match with it at
/// once.
///
/// NOTES:
/// The parser goes down a level of the stack for each group or class
/// inside another, and stops with `REGEXPERR_NESTING` before it would
/// take the last 4 KiB of the task's stack.
///
/// `\p{...}` needs the sets of unicode.library, which only the 64-bit
/// machines' ROMs have: elsewhere it is `REGEXPERR_PROPERTY`.
///
/// BUGS:
/// A group name used in two alternatives is taken as used twice where
/// both can match only when the second follows the first in the same
/// alternative: `(?:(?<a>x)|y)(?<a>z)` compiles.
///
/// SEE ALSO:
/// `FreeRegExp`, `CountRegExpGroups`, `GetRegExpGroupName`, `Fault`
///
/// EXAMPLES:
/// ```zig
/// const pattern = "(?<year>\\d{4})-(?<month>\\d{2})";
/// var report = regexp.Error{};
/// const re = rb.CompileRegExp(pattern.ptr, pattern.len, regexp.REGEXPF_UNICODE, &report) orelse {
///     // report.code and report.offset say why and where
///     return;
/// };
/// defer rb.FreeRegExp(re);
/// ```
pub fn CompileRegExp(base: *RegExpBase, pattern: [*]const u8, length: usize, flags: u32, report: ?*regexp.Error) ?*regexp.RegExp {
    const sys = base.sys_base;
    if (report) |into| into.* = .{};
    if (length > _buffer.max_size) return failed(report, regexp.REGEXPERR_SIZE, 0);
    // The parser, then the pattern and its NUL.
    const parser_size = (@sizeOf(Parser) + 7) & ~@as(usize, 7);
    const block: [*]u8 = @ptrCast(sys.AllocVec(parser_size + length + 1, exec.MEMF_ANY) orelse return failed(report, regexp.REGEXPERR_NOMEM, 0));
    defer sys.FreeVec(block);
    const text = block + parser_size;
    @memcpy(text[0..length], pattern[0..length]);
    text[length] = 0;

    const parser: *Parser = @ptrCast(@alignCast(block));
    parser.* = .{
        .sys = sys,
        .ub = base.unicode_base,
        .text = @ptrCast(text),
        .end = length,
        .unicode = flags & (regexp.REGEXPF_UNICODE | regexp.REGEXPF_UNICODESETS) != 0,
        .sets = flags & regexp.REGEXPF_UNICODESETS != 0,
        .ignore_case = flags & regexp.REGEXPF_IGNORECASE != 0,
        .multi_line = flags & regexp.REGEXPF_MULTILINE != 0,
        .dot_all = flags & regexp.REGEXPF_DOTALL != 0,
        .stack_floor = stackFloor(sys),
    };
    defer parser.code.free(sys);
    defer parser.names.free(sys);

    const program = compile(parser, flags) catch return failed(report, parser.error_code, parser.error_offset);
    return @ptrCast(program);
}

/// The lowest address the parser's frames may reach: the task's stack's
/// bottom and the margin, or where the caller's stack is not the task's,
/// so much below the frame.
fn stackFloor(sys: *ExecBase) usize {
    const here = @frameAddress();
    if (sys.FindTask(null)) |task| {
        if (task.sp_lower != 0 and here > task.sp_lower and here <= task.sp_upper) return task.sp_lower + stack_margin;
    }
    return here -| host_stack;
}

/// The whole pattern compiled into a block of its own.
fn compile(parser: *Parser, flags: u32) _parse.Failed![*]u8 {
    const sys = parser.sys;
    const code = &parser.code;
    code.putU16(sys, @truncate(flags));
    code.putByte(sys, 0);
    code.putByte(sys, 0);
    code.putU32(sys, 0);
    if (flags & regexp.REGEXPF_STICKY == 0) {
        // A match may start at any place: the first way tries here, the
        // second moves on a character and comes back.
        _ = parserEmit(parser, .split_goto_first, 1 + 5);
        parser.code.putByte(sys, @intFromEnum(_program.Op.any));
        _ = parserEmit(parser, .goto, @bitCast(@as(i32, -(5 + 1 + 5))));
    }
    code.putByte(sys, @intFromEnum(_program.Op.save_start));
    code.putByte(sys, 0);

    try parser.parseDisjunction(false);

    code.putByte(sys, @intFromEnum(_program.Op.save_end));
    code.putByte(sys, 0);
    code.putByte(sys, @intFromEnum(_program.Op.match));
    if (parser.at < parser.end) return parser.fail(regexp.REGEXPERR_PAREN, parser.at);
    if (code.failed or parser.names.failed) return parser.fail(regexp.REGEXPERR_NOMEM, parser.at);

    const bytes = code.slice();
    const registers = _parse.countRegisters(bytes[_program.header_size..]) orelse
        return parser.fail(regexp.REGEXPERR_QUANTIFIERS, 0);
    bytes[_program.header_groups] = @intCast(parser.capture_count);
    bytes[_program.header_registers] = @intCast(registers);
    _buffer.putU32Into(bytes.ptr + _program.header_length, @intCast(bytes.len - _program.header_size));

    // The names, when a group has one: each with its NUL, the alternative
    // it was named in left out.
    const names = parser.names.slice();
    var names_size: usize = 0;
    var named = false;
    var at: usize = 0;
    while (at < names.len) {
        var len: usize = 0;
        while (names[at + len] != 0) len += 1;
        if (len != 0) named = true;
        names_size += len + 1;
        at += len + 1 + 4;
    }
    if (!named) names_size = 0;

    const program: [*]u8 = @ptrCast(sys.AllocVec(bytes.len + names_size, exec.MEMF_ANY) orelse
        return parser.fail(regexp.REGEXPERR_NOMEM, 0));
    @memcpy(program[0..bytes.len], bytes);
    if (named) {
        _buffer.putU16Into(program + _program.header_flags, @as(u16, @truncate(flags)) | _program.flag_named_groups);
        var into = bytes.len;
        at = 0;
        while (at < names.len) {
            var len: usize = 0;
            while (names[at + len] != 0) len += 1;
            @memcpy(program[into..][0 .. len + 1], names[at..][0 .. len + 1]);
            into += len + 1;
            at += len + 1 + 4;
        }
    }
    return program;
}

fn parserEmit(parser: *Parser, op: _program.Op, value: u32) void {
    parser.code.putByte(parser.sys, @intFromEnum(op));
    parser.code.putU32(parser.sys, value);
}

fn failed(report: ?*regexp.Error, code: i32, offset: u32) ?*regexp.RegExp {
    if (report) |into| into.* = .{ .code = code, .offset = offset };
    return null;
}
