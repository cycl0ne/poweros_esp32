// SPDX-License-Identifier: MIT
//! ReplaceRegExp: a new text with a pattern's matches replaced.
//!
//! The matches are found and written out through the library's own
//! MatchRegExp and SubstituteRegExp; the result grows in one block
//! (`compile/_buffer.zig`), which is handed to the caller as it is.

const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const _base = @import("../regexp_base.zig");
const RegExpBase = _base.RegExpBase;
const _buffer = @import("../compile/_buffer.zig");
const Buffer = _buffer.Buffer;
const _groups = @import("../groups/_groups.zig");

/// Makes a new text with a pattern's first match, or every match,
/// replaced.
///
/// SYNOPSIS:
/// ```zig
/// fn ReplaceRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, replacement: [*:0]const u8, flags: u32, result_length: ?*usize) ?[*:0]u8
/// ```
///
/// SINCE: 1.2. LVO -52.
///
/// INPUTS:
/// - `re`: a compiled pattern.
/// - `text`, `length`: the text, UTF-8; it needs no NUL at its end.
/// - `replacement`: the template each match is replaced by, its `$`
///   forms written out as `SubstituteRegExp` writes them.
/// - `flags`: `REGEXPRF_ALL` for every match rather than the first;
///   `REGEXPMF_LATIN1` for a text of Latin-1.
/// - `result_length`: where the new text's length goes, the NUL not
///   counted; null when it is not wanted.
///
/// RESULT:
/// The new text, with a NUL after it; the same as the text where
/// nothing matched. Null where there was no memory, or the task was
/// sent a Ctrl-C.
///
/// BEHAVIOR:
/// The matches are found as `MatchRegExp` finds them, the first from
/// byte 0, each next from the end of the one before - a character on
/// where that one was empty, so an empty match is not found twice. A
/// pattern compiled with `REGEXPF_STICKY` matches only where the one
/// before it ended: its matches stop at the first gap. The text between
/// the matches is copied as it is.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no - it allocates.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The new text is the caller's, given back with exec's `FreeVec`. The
/// pattern, the text and the template stay the caller's.
///
/// NOTES:
/// A Ctrl-C stays set, as `MatchRegExp` leaves it: after a null, a
/// caller tells it from a lack of memory by its signals.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SubstituteRegExp`, `MatchRegExp`, `EscapeRegExp`
///
/// EXAMPLES:
/// ```zig
/// // every run of white space made one space
/// const re = rb.CompileRegExp("\\s+", 3, 0, null) orelse return;
/// defer rb.FreeRegExp(re);
/// const tidy = rb.ReplaceRegExp(re, line.ptr, line.len, " ", regexp.REGEXPRF_ALL, null) orelse return;
/// defer sys.FreeVec(tidy);
/// ```
pub fn ReplaceRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, replacement: [*:0]const u8, flags: u32, result_length: ?*usize) ?[*:0]u8 {
    const sys = base.sys_base;
    const rb = _base.iface(base);
    const groups: usize = _groups.countOf(re);
    const captures: [*]regexp.Capture = @ptrCast(@alignCast(sys.AllocVec(groups * @sizeOf(regexp.Capture), exec.MEMF_ANY) orelse return null));
    defer sys.FreeVec(captures);
    const match_flags = flags & regexp.REGEXPMF_LATIN1;

    var result: Buffer = .{};
    var copied: usize = 0;
    var start: usize = 0;
    while (start <= length) {
        const found = rb.MatchRegExp(re, text, length, start, captures, match_flags);
        if (found < 0) {
            result.free(sys);
            return null;
        }
        if (found == 0) break;
        const match = captures[0];
        result.putBytes(sys, text[copied..match.start]);
        const need = rb.SubstituteRegExp(re, text, length, captures, replacement, null, 0);
        if (result.claim(sys, need + 1)) {
            _ = rb.SubstituteRegExp(re, text, length, captures, replacement, result.bytes.? + result.size, need + 1);
            result.size += need;
        }
        copied = match.end;
        if (flags & regexp.REGEXPRF_ALL == 0) break;
        start = if (match.end > match.start) match.end else match.end + 1;
    }
    result.putBytes(sys, text[copied..length]);
    result.putByte(sys, 0);
    if (result.failed) {
        result.free(sys);
        return null;
    }
    if (result_length) |into| into.* = result.size - 1;
    return @ptrCast(result.bytes.?);
}
