// SPDX-License-Identifier: MIT
//! MatchRegExp: a compiled pattern's first match in a text.
//!
//! The slots and the backtracking stack start in this call's frame and
//! go to blocks of exec's past 32 words each (`_match.zig` runs the
//! program); the groups are copied out once the program matched.

const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const RegExpBase = @import("../regexp_base.zig").RegExpBase;
const _program = @import("../program/_program.zig");
const _buffer = @import("../compile/_buffer.zig");
const _match = @import("_match.zig");

/// Finds a pattern's first match in a text.
///
/// SYNOPSIS:
/// ```zig
/// fn MatchRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, start: usize, captures: ?[*]regexp.Capture, flags: u32) i32
/// ```
///
/// SINCE: 1.1. LVO -40.
///
/// INPUTS:
/// - `re`: a pattern `CompileRegExp` made.
/// - `text`: the text, UTF-8; it needs no NUL at its end.
/// - `length`: its length in bytes.
/// - `start`: the byte the match may begin at, from 0 to `length`.
/// - `captures`: one `Capture` for each of the pattern's groups
///   (`CountRegExpGroups`), the whole match first; null when only
///   whether it matches is wanted.
/// - `flags`: `REGEXPMF_LATIN1`, or 0.
///
/// RESULT:
/// 1 when the pattern matched, `captures` holding where each group did:
/// its first byte and the byte after its last, both `REGEXP_UNSET` for a
/// group that took no part. 0 when it did not; `-REGEXPERR_NOMEM` when
/// the backtracking ran out of memory, `-REGEXPERR_BREAK` when the task
/// was sent a Ctrl-C. `captures` is changed only for a 1.
///
/// BEHAVIOR:
/// The match is the first from `start` on, found as ECMAScript finds it:
/// at each place from `start` the pattern's ways are tried in their
/// order, and the first way that matches is the match. A pattern
/// compiled with `REGEXPF_STICKY` matches at `start` alone. A `start`
/// past `length` matches nothing.
///
/// The text is read a character at a time: a UTF-8 sequence is one
/// character, U+10000 and above too; a byte that starts no whole
/// sequence is a character of its own, U+DC00 plus its value, which `.`
/// and a class without it take and `\uDCxx` names. With
/// `REGEXPMF_LATIN1` each byte is the character of its value instead. A
/// `start` inside a UTF-8 sequence goes on to the next character, so
/// that a loop that steps a byte past an empty match never cuts one.
///
/// The text before `start` is seen: `^` with `REGEXPF_MULTILINE` after a
/// line's end, `\b` at a word's start, and a lookbehind read back into
/// it; `^` without it matches at byte 0 alone.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no - it allocates where the stack outgrows its frame.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// `re` and `text` stay the caller's and are only read: any number of
/// tasks may match with one pattern at once. `captures` is the caller's.
///
/// NOTES:
/// Backtracking can take time that grows exponentially with the text for
/// a pattern such as `(a*)*b`. Every 10000 steps the call looks at the
/// task's signals: a Ctrl-C ends it with `-REGEXPERR_BREAK` and is left
/// set, so that the caller's own loop sees it too.
///
/// A match may be empty: to find every match, go on from its end, or a
/// byte after it where it was empty.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CompileRegExp`, `CountRegExpGroups`, `FindRegExpGroup`
///
/// EXAMPLES:
/// ```zig
/// var groups: [3]regexp.Capture = undefined; // CountRegExpGroups(re) of them
/// var start: usize = 0;
/// while (rb.MatchRegExp(re, text.ptr, text.len, start, &groups, 0) == 1) {
///     const found = text[groups[0].start..groups[0].end];
///     _ = found;
///     start = if (groups[0].end > groups[0].start) groups[0].end else groups[0].end + 1;
///     if (start > text.len) break;
/// }
/// ```
pub fn MatchRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, start: usize, captures: ?[*]regexp.Capture, flags: u32) i32 {
    const sys = base.sys_base;
    if (start > length) return 0;
    const bytes: [*]const u8 = @ptrCast(re);
    const groups: usize = bytes[_program.header_groups];
    const count = 2 * groups + bytes[_program.header_registers];
    const pattern_flags = _buffer.getU16(bytes + _program.header_flags);
    const latin1 = flags & regexp.REGEXPMF_LATIN1 != 0;

    var slot_words: [_match.frame_words]usize = undefined;
    var stack_words: [_match.frame_words]usize = undefined;
    const slots: [*]usize = if (count <= slot_words.len) &slot_words else @ptrCast(@alignCast(sys.AllocVec(count * @sizeOf(usize), exec.MEMF_ANY) orelse return -regexp.REGEXPERR_NOMEM));
    defer if (count > slot_words.len) sys.FreeVec(slots);
    @memset(slots[0 .. 2 * groups], _match.unset);

    var machine: _match.Machine = .{
        .sys = sys,
        .ub = base.unicode_base,
        .program = bytes + _program.header_size,
        .text = text,
        .end = length,
        .latin1 = latin1,
        .unicode = pattern_flags & (regexp.REGEXPF_UNICODE | regexp.REGEXPF_UNICODESETS) != 0,
        .groups = groups,
        .slots = slots,
        .stack = &stack_words,
        .stack_size = stack_words.len,
    };
    defer machine.free();

    const first = if (latin1) start else _match.characterStart(text, length, start);
    const matched = machine.run(first) catch |failure| return switch (failure) {
        error.NoMemory => -regexp.REGEXPERR_NOMEM,
        error.Break => -regexp.REGEXPERR_BREAK,
    };
    if (!matched) return 0;
    if (captures) |into| {
        for (0..groups) |group| into[group] = .{ .start = slots[2 * group], .end = slots[2 * group + 1] };
    }
    return 1;
}
