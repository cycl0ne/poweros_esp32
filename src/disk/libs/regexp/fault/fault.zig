// SPDX-License-Identifier: MIT
//! Fault: what a REGEXPERR_* means, in words.
//!
//! The words are `regexp.cd`'s, read through `sdk.locale.Strings` from
//! the catalog `sys/regexp.catalog` in the language the user prefers,
//! opened for the call and closed after it.

const sdk = @import("sdk");
const regexp = sdk.regexp;
const RegExpBase = @import("../regexp_base.zig").RegExpBase;
const strings = @import("regexp_strings");
const Text = sdk.locale.Strings(strings);
const Id = strings.Id;

/// Puts what a regexp.library error means into a buffer, in the user's
/// language.
///
/// SYNOPSIS:
/// ```zig
/// fn Fault(base: *RegExpBase, code: i32, header: ?[*:0]const u8, buffer: [*]u8, length: u32) i32
/// ```
///
/// SINCE: 1.0. LVO -36.
///
/// INPUTS:
/// - `code`: a REGEXPERR_*, as `CompileRegExp` put it into its report;
///   negative as a match answers it is taken the same.
/// - `header`: put before the words with ": " after it, such as the
///   program's name; null for none.
/// - `buffer`: where the words go.
/// - `length`: the buffer's size in bytes, the NUL included.
///
/// RESULT:
/// The length of what was put into the buffer, the NUL not counted. 0
/// for REGEXPERR_OK or a `length` of 0.
///
/// BEHAVIOR:
/// The words are a clause without its full stop, in lower case:
/// `a quantifier with nothing to repeat`, or `Search: a quantifier with
/// nothing to repeat` with a header. A code that is no REGEXPERR_* gives
/// `the pattern failed (<code>)`. The whole is cut to `length - 1` bytes,
/// before a character rather than inside it, and ended with a NUL.
///
/// The words are those of `sys/regexp.catalog` in the language the
/// locale prefers, where locale.library and a catalog are there, and
/// English otherwise.
///
/// CONTEXT:
/// - Waits: yes, while locale.library and the catalog are opened.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: yes - the catalog is a file.
///
/// OWNERSHIP:
/// The buffer is the caller's. Nothing is kept.
///
/// NOTES:
/// Where in the pattern compiling stopped is the report's `offset`; the
/// words do not say it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CompileRegExp`, dos.library `Fault`
///
/// EXAMPLES:
/// ```zig
/// var report = regexp.Error{};
/// const re = rb.CompileRegExp(pattern, len, 0, &report) orelse {
///     var why: [128]u8 = undefined;
///     _ = rb.Fault(report.code, "Search", &why, why.len);
///     _ = dos.Printf(dl, "%s at byte %lu\n", .{ @as([*:0]const u8, @ptrCast(&why)), @as(u64, report.offset) });
///     return dos.RETURN_ERROR;
/// };
/// ```
pub fn Fault(base: *RegExpBase, code: i32, header: ?[*:0]const u8, buffer: [*]u8, length: u32) i32 {
    if (length == 0) return 0;
    const into = buffer[0..length];
    into[0] = 0;
    if (code == regexp.REGEXPERR_OK) return 0;

    // The header and its ": ", as much of them as leaves room for the NUL.
    var at: usize = 0;
    if (header) |name| {
        at = copy(into, name);
        for (": ") |char| {
            if (at + 1 == into.len) break;
            into[at] = char;
            at += 1;
        }
        into[at] = 0;
    }

    var text = Text.open(base.sys_base);
    defer text.close();
    const magnitude = if (code < 0) -%code else code;
    const rest = into[at..];
    if (idOf(magnitude)) |id| return @intCast(at + copy(rest, text.get(id)));
    return @intCast(at + text.format(rest, .MSG_UNKNOWN, .{code}).len);
}

/// `words` into `into`, as many whole characters as leave room for the
/// NUL; the length written.
fn copy(into: []u8, words: [*:0]const u8) usize {
    var len: usize = 0;
    while (words[len] != 0 and len + 1 < into.len) : (len += 1) into[len] = words[len];
    // Cut before a character's first byte, not inside it.
    if (words[len] != 0) {
        while (len > 0 and words[len] & 0xC0 == 0x80) len -= 1;
    }
    into[len] = 0;
    return len;
}

/// The words of a REGEXPERR_*; null for none.
fn idOf(code: i32) ?Id {
    return switch (code) {
        regexp.REGEXPERR_NOMEM => .MSG_NOMEM,
        regexp.REGEXPERR_BREAK => .MSG_BREAK,
        regexp.REGEXPERR_END => .MSG_END,
        regexp.REGEXPERR_ESCAPE => .MSG_ESCAPE,
        regexp.REGEXPERR_CLASS => .MSG_CLASS,
        regexp.REGEXPERR_RANGE => .MSG_RANGE,
        regexp.REGEXPERR_STRINGS => .MSG_STRINGS,
        regexp.REGEXPERR_PROPERTY => .MSG_PROPERTY,
        regexp.REGEXPERR_REPEAT => .MSG_REPEAT,
        regexp.REGEXPERR_COUNT => .MSG_COUNT,
        regexp.REGEXPERR_SYNTAX => .MSG_SYNTAX,
        regexp.REGEXPERR_GROUP => .MSG_GROUP,
        regexp.REGEXPERR_MODIFIER => .MSG_MODIFIER,
        regexp.REGEXPERR_NAME => .MSG_NAME,
        regexp.REGEXPERR_BACKREF => .MSG_BACKREF,
        regexp.REGEXPERR_GROUPS => .MSG_GROUPS,
        regexp.REGEXPERR_NESTING => .MSG_NESTING,
        regexp.REGEXPERR_PAREN => .MSG_PAREN,
        regexp.REGEXPERR_QUANTIFIERS => .MSG_QUANTIFIERS,
        regexp.REGEXPERR_BRACE => .MSG_BRACE,
        regexp.REGEXPERR_SIZE => .MSG_SIZE,
        else => null,
    };
}
