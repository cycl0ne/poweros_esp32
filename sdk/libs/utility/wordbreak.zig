// SPDX-License-Identifier: MIT
//! Where the words of a text begin and end: Unicode's word boundaries,
//! UAX #29 (revision 49, for Unicode 18), its rules WB1 to WB999 as they
//! stand. What `text-transform: capitalize` takes for a word, and what a
//! double click selects.
//!
//! **What a character is** (`property`): its Word_Break - a letter
//! (`aletter`, `hebrew_letter`), a digit, katakana, the punctuation that
//! may stand inside a word or a number, a mark that goes with the one
//! before ... (`unicode_word.zig`, written by tools/foldgen) -, and
//! whether it is a pictograph.
//!
//! **The boundaries** (`wordBreaks`): a text is read a character at a
//! time, and before each the rules decide in their order - the first
//! that speaks decides - whether a word ends there. A mark, a format
//! character and the zero width joiner go with the character before
//! them and are read as that one (WB4), but not behind a line's end. The
//! rules that reach back over one character (WB7, WB7c, WB11) remember
//! the last two read; those that look ahead (WB6, WB7b, WB12) read the
//! next one past its marks; the regional indicators (WB15, WB16) are
//! counted. A boundary is answered as the byte the next word, or what
//! stands between two, starts at; the end of a text that has any is
//! one too (WB2). Spaces, punctuation and an emoji are pieces of their
//! own: a caller that wants the words asks what a piece holds.

const utf8 = @import("utf8.zig");
const table = @import("unicode_word.zig");

/// A character's Word_Break.
pub const Property = table.Property;

/// What a character is to the words of a text.
pub const Properties = struct {
    property: Property,
    /// An Extended_Pictographic: a zero width joiner before it keeps it
    /// with what stands before (WB3c).
    pictographic: bool = false,
};

/// What `char` is to the words of a text; `other` past U+10FFFF.
pub fn properties(char: u32) Properties {
    if (char > utf8.last) return .{ .property = .other };
    const starts = &table.starts;
    // The last entry that starts at or before the character; the first
    // starts at 0.
    var low: usize = 0;
    var high: usize = starts.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (starts[middle] >> 8 <= char) low = middle + 1 else high = middle;
    }
    const value: u8 = @truncate(starts[low - 1]);
    return .{
        .property = @enumFromInt(value & ~table.pictographic),
        .pictographic = value & table.pictographic != 0,
    };
}

/// The places the words of `text`, UTF-8, begin and end at, one after
/// another by `next` - a byte that is no UTF-8 read as U+FFFD.
///
/// EXAMPLE:
/// ```zig
/// var bounds = unicode.wordBreaks("Don't stop.");
/// while (bounds.next()) |at| { ... } // 5, 6, 10, 11
/// ```
pub fn wordBreaks(text: []const u8) WordBreaks {
    return .{ .text = text };
}

/// The places the words of a text begin and end at: `wordBreaks`.
pub const WordBreaks = struct {
    text: []const u8,
    /// The byte the next character starts at.
    at: usize = 0,
    /// The character last read, as it is; null at the start.
    last: ?Properties = null,
    /// What the rules read before the next character - the last
    /// character not taken into the one before it (WB4) - and what
    /// they read before that one; null at the start.
    before: ?Property = null,
    before_that: ?Property = null,
    /// The regional indicators in a row up to `before`.
    regionals: u32 = 0,
    /// The end has been answered.
    ended: bool = false,

    /// The next place a word begins or ends at; null after the end.
    pub fn next(wb: *WordBreaks) ?usize {
        while (wb.at < wb.text.len) {
            const start = wb.at;
            const read = utf8.read(wb.text[start..]);
            wb.at += read.length;
            const char = properties(read.char);
            const boundary = if (wb.last != null) wb.bounded(char) else false;
            wb.take(char);
            if (boundary) return start;
        }
        if (wb.ended or wb.text.len == 0) return null;
        wb.ended = true;
        return wb.text.len;
    }

    /// Whether a word begins or ends before `char`, after the first.
    fn bounded(wb: *const WordBreaks, char: Properties) bool {
        const last = wb.last.?.property;
        const c = char.property;
        // WB3 to WB3b: a line's end is a piece of its own, a carriage
        // return and its line feed one.
        if (last == .cr and c == .lf) return false;
        if (isNewline(last) or isNewline(c)) return true;
        // WB3c: a pictograph a joiner stands before.
        if (last == .zwj and char.pictographic) return false;
        // WB3d: spaces together.
        if (last == .space and c == .space) return false;
        // WB4: what goes with the character before.
        if (isIgnored(c)) return false;
        const b = wb.before.?;
        const bb = wb.before_that;
        // WB5 to WB7: letters, with what may stand inside a word.
        if (isLetter(b) and isLetter(c)) return false;
        if (isLetter(b) and isMidLetter(c) and isLetter(wb.ahead())) return false;
        if (bb != null and isLetter(bb.?) and isMidLetter(b) and isLetter(c)) return false;
        // WB7a to WB7c: a Hebrew letter's quotation marks.
        if (b == .hebrew_letter and c == .single_quote) return false;
        if (b == .hebrew_letter and c == .double_quote and wb.ahead() == .hebrew_letter) return false;
        if (bb == .hebrew_letter and b == .double_quote and c == .hebrew_letter) return false;
        // WB8 to WB12: digits, with letters, with what may stand inside
        // a number.
        if (b == .numeric and c == .numeric) return false;
        if (isLetter(b) and c == .numeric) return false;
        if (b == .numeric and isLetter(c)) return false;
        if (bb == .numeric and isMidNum(b) and c == .numeric) return false;
        if (b == .numeric and isMidNum(c) and wb.ahead() == .numeric) return false;
        // WB13 to WB13b: katakana, and what joins words.
        if (b == .katakana and c == .katakana) return false;
        if ((isLetter(b) or b == .numeric or b == .katakana or b == .extend_num_letter) and c == .extend_num_letter) return false;
        if (b == .extend_num_letter and (isLetter(c) or c == .numeric or c == .katakana)) return false;
        // WB15, WB16: two regional indicators are a flag.
        if (b == .regional_indicator and c == .regional_indicator and wb.regionals % 2 == 1) return false;
        // WB999.
        return true;
    }

    /// Takes `char` in: as itself, or into the character before (WB4).
    fn take(wb: *WordBreaks, char: Properties) void {
        defer wb.last = char;
        const c = char.property;
        if (isIgnored(c)) {
            if (wb.before) |b| {
                if (!isNewline(b)) return;
            }
        }
        wb.before_that = wb.before;
        wb.before = c;
        wb.regionals = if (c == .regional_indicator) wb.regionals + 1 else 0;
    }

    /// What the rules read after the character just read: the next
    /// that is not a mark, a format character or a joiner; `other` at
    /// the end.
    fn ahead(wb: *const WordBreaks) Property {
        var at = wb.at;
        while (at < wb.text.len) {
            const c = properties(utf8.next(wb.text, &at)).property;
            if (!isIgnored(c)) return c;
        }
        return .other;
    }
};

fn isNewline(p: Property) bool {
    return p == .cr or p == .lf or p == .newline;
}

/// What WB4 takes into the character before.
fn isIgnored(p: Property) bool {
    return p == .extend or p == .format or p == .zwj;
}

/// AHLetter.
fn isLetter(p: Property) bool {
    return p == .aletter or p == .hebrew_letter;
}

/// MidLetter or MidNumLetQ.
fn isMidLetter(p: Property) bool {
    return p == .mid_letter or p == .mid_num_letter or p == .single_quote;
}

/// MidNum or MidNumLetQ.
fn isMidNum(p: Property) bool {
    return p == .mid_num or p == .mid_num_letter or p == .single_quote;
}
