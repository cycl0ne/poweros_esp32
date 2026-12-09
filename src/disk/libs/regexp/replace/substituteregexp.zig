// SPDX-License-Identifier: MIT
//! SubstituteRegExp: one match's replacement, its `$` forms written out.
//!
//! The template is read a byte at a time - every form begins with `$`
//! and ASCII - and everything else copied as it is; a named group is
//! found through the library's own FindRegExpGroup.

const sdk = @import("sdk");
const regexp = sdk.regexp;
const _base = @import("../regexp_base.zig");
const RegExpBase = _base.RegExpBase;
const _program = @import("../program/_program.zig");
const _buffer = @import("../compile/_buffer.zig");
const _groups = @import("../groups/_groups.zig");
const _replace = @import("_replace.zig");
const Output = _replace.Output;

/// The longest group name a template can name, its NUL counted.
const name_size = 128;

/// Writes out the replacement of one match.
///
/// SYNOPSIS:
/// ```zig
/// fn SubstituteRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, captures: [*]const regexp.Capture, replacement: [*:0]const u8, into: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.2. LVO -48.
///
/// INPUTS:
/// - `re`: the pattern that matched.
/// - `text`, `length`: the text it matched in.
/// - `captures`: the groups `MatchRegExp` answered for the match.
/// - `replacement`: the template, UTF-8.
/// - `into`: where the replacement goes; null to ask only its length.
/// - `size`: the room at `into` in bytes, the NUL included.
///
/// RESULT:
/// The length in bytes the whole replacement takes, the NUL not counted.
/// It fitted where that is below `size`.
///
/// BEHAVIOR:
/// The template is copied, its `$` forms replaced as ECMAScript's
/// `String.prototype.replace` replaces them:
///
/// - `$$`: a `$`.
/// - `$&`: the match.
/// - `` $` ``: the text before the match; `$'` the text after it.
/// - `$1` to `$99`: the group, empty where it took no part. Two digits
///   are read where they name a group, else one and the second digit is
///   copied; `$0`, `$00` and a group past the last are copied as they
///   are.
/// - `$<name>`: the group so called - of several, the one that took
///   part - empty where none took part or no group has the name. Where
///   the pattern names no group, or no `>` follows, `$<` is copied.
/// - A `$` before anything else is copied.
///
/// As much as fits in `size - 1` bytes is written into `into`, cut
/// before a character rather than inside it, and a NUL after it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Everything is the caller's; nothing is kept.
///
/// NOTES:
/// `ReplaceRegExp` replaces the matches of a whole text with this call.
/// A text made into a template that copies it as it is wants each `$`
/// doubled.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReplaceRegExp`, `MatchRegExp`, `FindRegExpGroup`
///
/// EXAMPLES:
/// ```zig
/// // "2026-12-09" by (?<y>\d{4})-(?<m>\d\d)-(?<d>\d\d): "09.12.2026"
/// var line: [64]u8 = undefined;
/// const len = rb.SubstituteRegExp(re, text.ptr, text.len, &groups, "$<d>.$<m>.$<y>", &line, line.len);
/// if (len < line.len) _ = dos.PutStr(dl, @ptrCast(&line));
/// ```
pub fn SubstituteRegExp(base: *RegExpBase, re: *const regexp.RegExp, text: [*]const u8, length: usize, captures: [*]const regexp.Capture, replacement: [*:0]const u8, into: ?[*]u8, size: usize) usize {
    var out: Output = .{ .into = into, .size = size };
    const bytes: [*]const u8 = @ptrCast(re);
    const groups = _groups.countOf(re) - 1;
    const named = _buffer.getU16(bytes + _program.header_flags) & _program.flag_named_groups != 0;
    const match_start = _replace.placeIn(captures[0].start, length);
    const match_end = @max(match_start, _replace.placeIn(captures[0].end, length));

    var at: usize = 0;
    while (replacement[at] != 0) {
        if (replacement[at] != '$') {
            out.putByte(replacement[at]);
            at += 1;
            continue;
        }
        const next = replacement[at + 1];
        switch (next) {
            '$' => {
                out.putByte('$');
                at += 2;
            },
            '&' => {
                out.put(text[match_start..match_end]);
                at += 2;
            },
            '`' => {
                out.put(text[0..match_start]);
                at += 2;
            },
            '\'' => {
                out.put(text[match_end..length]);
                at += 2;
            },
            '0'...'9' => {
                var digits: usize = 1;
                var index: usize = next - '0';
                const second = replacement[at + 2];
                if (second >= '0' and second <= '9') {
                    const both = index * 10 + (second - '0');
                    if (both <= groups) {
                        digits = 2;
                        index = both;
                    }
                }
                if (index >= 1 and index <= groups) {
                    putGroup(&out, text, length, captures[index]);
                } else out.put(replacement[at .. at + 1 + digits]);
                at += 1 + digits;
            },
            '<' => {
                const close = closeOf(replacement, at + 2);
                if (!named or close == null) {
                    out.put("$<");
                    at += 2;
                    continue;
                }
                const name = replacement[at + 2 .. close.?];
                if (name.len < name_size) {
                    var kept: [name_size]u8 = undefined;
                    @memcpy(kept[0..name.len], name);
                    kept[name.len] = 0;
                    const group = _base.iface(base).FindRegExpGroup(re, @ptrCast(&kept), captures);
                    if (group > 0) putGroup(&out, text, length, captures[@intCast(group)]);
                }
                at = close.? + 1;
            },
            else => {
                out.putByte('$');
                at += 1;
            },
        }
    }
    return out.finish();
}

/// A group's text; nothing where it took no part.
fn putGroup(out: *Output, text: [*]const u8, length: usize, capture: regexp.Capture) void {
    if (capture.start == regexp.REGEXP_UNSET or capture.end == regexp.REGEXP_UNSET) return;
    const start = _replace.placeIn(capture.start, length);
    out.put(text[start..@max(start, _replace.placeIn(capture.end, length))]);
}

/// The place of the first `>` from `at` on; null for none.
fn closeOf(replacement: [*:0]const u8, at: usize) ?usize {
    var place = at;
    while (replacement[place] != 0) : (place += 1) {
        if (replacement[place] == '>') return place;
    }
    return null;
}
