// SPDX-License-Identifier: MIT
//! EscapeRegExp: a text made into a pattern that matches it alone.

const RegExpBase = @import("../regexp_base.zig").RegExpBase;
const _escape = @import("../compile/_escape.zig");
const _escapes = @import("../classes/_escapes.zig");
const _replace = @import("_replace.zig");
const Output = _replace.Output;

/// Makes a text into a pattern that matches that text alone.
///
/// SYNOPSIS:
/// ```zig
/// fn EscapeRegExp(base: *RegExpBase, text: [*]const u8, length: usize, into: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.2. LVO -56.
///
/// INPUTS:
/// - `text`, `length`: the text, UTF-8; it needs no NUL at its end.
/// - `into`: where the pattern goes; null to ask only its length.
/// - `size`: the room at `into` in bytes, the NUL included.
///
/// RESULT:
/// The length in bytes the whole pattern takes, the NUL not counted. It
/// fitted where that is below `size`.
///
/// BEHAVIOR:
/// The text is escaped as ECMAScript's `RegExp.escape` escapes it, so
/// that the pattern matches it with any flags, and also put inside a
/// larger pattern - after `\1`, in a class of `REGEXPF_UNICODESETS`:
///
/// - `^ $ \ . * + ? ( ) [ ] { } |` and `/` get a `\` before them.
/// - Tab, line feed, line tabulation, form feed and carriage return are
///   written `\t \n \v \f \r`.
/// - `, - = < > # & ! % : ; @ ~ ' "` and the backtick, the other white
///   space and line terminators, and a byte that starts no whole UTF-8
///   sequence are written by their number: `\x2c` up to U+00FF,
///   `　` above it, `\udcff` for the byte 0xFF.
/// - A digit or a letter of ASCII first in the text is written by its
///   number too: `\x31` for `1`.
/// - Everything else is copied as it is.
///
/// As much as fits in `size - 1` bytes is written into `into`, cut
/// before a character rather than inside it, and a NUL after it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it allocates nothing.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Everything is the caller's; nothing is kept.
///
/// NOTES:
/// A text a user typed to be found as it is - a search that is not for a
/// pattern - goes through this call before `CompileRegExp`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CompileRegExp`, `ReplaceRegExp`
///
/// EXAMPLES:
/// ```zig
/// // "1+1=2" becomes "\x31\+1\x3d2"
/// var pattern: [256]u8 = undefined;
/// const len = rb.EscapeRegExp(word.ptr, word.len, &pattern, pattern.len);
/// if (len >= pattern.len) return; // too long for the room
/// const re = rb.CompileRegExp(&pattern, len, regexp.REGEXPF_IGNORECASE, null);
/// ```
pub fn EscapeRegExp(_: *RegExpBase, text: [*]const u8, length: usize, into: ?[*]u8, size: usize) usize {
    var out: Output = .{ .into = into, .size = size };
    var at: usize = 0;
    while (at < length) {
        const first = at;
        const char = _escape.readUtf8(text, &at, length);
        if (first == 0 and isAlphanumeric(char)) {
            putNumber(&out, char);
            continue;
        }
        switch (char) {
            '^', '$', '\\', '.', '*', '+', '?', '(', ')', '[', ']', '{', '}', '|', '/' => {
                out.putByte('\\');
                out.putByte(@intCast(char));
            },
            '\t' => out.put("\\t"),
            '\n' => out.put("\\n"),
            0x0B => out.put("\\v"),
            0x0C => out.put("\\f"),
            '\r' => out.put("\\r"),
            ',', '-', '=', '<', '>', '#', '&', '!', '%', ':', ';', '@', '~', '\'', '`', '"' => putNumber(&out, char),
            else => {
                if (_escapes.isSpace(char) or (char >= 0xD800 and char <= 0xDFFF)) {
                    putNumber(&out, char);
                } else out.put(text[first..at]);
            },
        }
    }
    return out.finish();
}

fn isAlphanumeric(char: u32) bool {
    return switch (char) {
        '0'...'9', 'A'...'Z', 'a'...'z' => true,
        else => false,
    };
}

/// `\xhh` up to U+00FF, `\uhhhh` above it, in lower-case digits; every
/// character written so is below U+10000.
fn putNumber(out: *Output, char: u32) void {
    const digits = "0123456789abcdef";
    if (char <= 0xFF) {
        out.put("\\x");
    } else {
        out.put("\\u");
        out.putByte(digits[char >> 12 & 15]);
        out.putByte(digits[char >> 8 & 15]);
    }
    out.putByte(digits[char >> 4 & 15]);
    out.putByte(digits[char & 15]);
}
