// SPDX-License-Identifier: MIT
//! What a wide character is, for `wctype/`'s calls: ASCII by the classes
//! `ctype.h` has, and every character above it by unicode.library - its
//! general category, its White_Space property and its simple case.
//!
//! **The classes**, for a character above ASCII:
//! - a letter (`alpha`) is one of Unicode's letters (Lu, Ll, Lt, Lm, Lo)
//!   or a decimal digit of another script (Nd): C wants `iswdigit` to
//!   be `0` to `9` alone, and a digit of Devanagari is still part of a
//!   word;
//! - a capital (`upper`) is Lu or Lt, a small letter (`lower`) Ll;
//! - white space (`space`) is White_Space without the three spaces that
//!   do not break (U+00A0, U+2007, U+202F): a line is not cut at those;
//!   `blank` is a space of that kind within a line (Zs);
//! - a control (`cntrl`) is Cc, or one of the two separators of lines
//!   and paragraphs (Zl, Zp);
//! - printed (`print`) is every character there is but those; `graph`
//!   leaves the spaces out, and punctuation (`punct`) is what is `graph`
//!   and no letter.
//! A number that is no character - `WEOF`, half of a UTF-16 pair, one
//! above U+10FFFF, one Unicode has not given out - is in no class.
//!
//! **Case** is Unicode's simple one, a character for a character: `ß`
//! has no capital here, and `İ` becomes `i`.
//!
//! Without unicode.library - it is in every ROM, so this is a system
//! that is broken already - a character above ASCII is in no class and
//! has no case.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _ascii = @import("../ctype/_class.zig");
const _wide = @import("../wchar/_wide.zig");
const Class = sdk.unicode.Class;

/// A class, by the number `wctype` hands out for it. 0 is none.
pub const Kind = enum(libc.wctype_t) { none = 0, alnum, alpha, blank, cntrl, digit, graph, lower, print, punct, space, upper, xdigit };

/// The names `wctype` knows, each at the place of its `Kind`.
pub const names = [_][]const u8{ "", "alnum", "alpha", "blank", "cntrl", "digit", "graph", "lower", "print", "punct", "space", "upper", "xdigit" };

/// The mappings, by the numbers `wctrans` hands out for them. 0 is none.
pub const lower_mapping: libc.wctrans_t = 1;
pub const upper_mapping: libc.wctrans_t = 2;

/// Whether `character` is in the class `kind`.
pub fn is(base: *LibCBase, character: libc.wint_t, kind: Kind) bool {
    if (character < 0x80) return ascii(@intCast(character), kind);
    if (character > _wide.last_character) return false;
    switch (kind) {
        .none, .digit, .xdigit => return false,
        else => {},
    }
    const ub = _wide.unicode(base) orelse return false;
    const class = ub.CharClass(character);
    return switch (kind) {
        .none, .digit, .xdigit => false,
        .alpha, .alnum => letter(class),
        .upper => class == .upper or class == .title,
        .lower => class == .lower,
        .space => ub.IsSpace(character) and !unbroken(character),
        .blank => class == .space and !unbroken(character),
        .cntrl => class == .control or class == .separator,
        .print => printed(class),
        .graph => printed(class) and class != .space,
        .punct => printed(class) and class != .space and !letter(class),
    };
}

/// A character's small letter (`upper` false) or capital; the character
/// itself where it has none.
pub fn cased(base: *LibCBase, character: libc.wint_t, upper: bool) libc.wint_t {
    if (character < 0x80) {
        const one: c_int = @intCast(character);
        if (upper and _ascii.lower(one)) return character - ('a' - 'A');
        if (!upper and _ascii.upper(one)) return character + ('a' - 'A');
        return character;
    }
    if (character > _wide.last_character) return character;
    const ub = _wide.unicode(base) orelse return character;
    return if (upper) ub.UpperChar(character) else ub.LowerChar(character);
}

fn ascii(c: c_int, kind: Kind) bool {
    return switch (kind) {
        .none => false,
        .alnum => _ascii.upper(c) or _ascii.lower(c) or _ascii.digit(c),
        .alpha => _ascii.upper(c) or _ascii.lower(c),
        .blank => c == ' ' or c == '\t',
        .cntrl => c < 0x20 or c == 0x7F,
        .digit => _ascii.digit(c),
        .graph => _ascii.graphic(c),
        .lower => _ascii.lower(c),
        .print => c == ' ' or _ascii.graphic(c),
        .punct => _ascii.graphic(c) and !(_ascii.upper(c) or _ascii.lower(c) or _ascii.digit(c)),
        .space => c == ' ' or (c >= '\t' and c <= '\r'),
        .upper => _ascii.upper(c),
        .xdigit => _ascii.digit(c) or _ascii.in(c, 'a', 'f') or _ascii.in(c, 'A', 'F'),
    };
}

fn letter(class: Class) bool {
    return switch (class) {
        .upper, .lower, .title, .letter, .digit => true,
        else => false,
    };
}

fn printed(class: Class) bool {
    return switch (class) {
        .unassigned, .control, .separator => false,
        else => true,
    };
}

/// The spaces a line does not break at.
fn unbroken(character: u32) bool {
    return character == 0xA0 or character == 0x2007 or character == 0x202F;
}
