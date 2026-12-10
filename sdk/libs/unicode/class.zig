// SPDX-License-Identifier: MIT
//! What a character is to unicode.library's `CharClass`, from Unicode
//! 18.0.0: its general category in UnicodeData.txt, as one of the
//! classes below. Written by tools/foldgen (`foldgen class`) from the
//! files scripts/fetch-unicode.sh fetches; never edited by hand.

/// What a character is, by its general category.
pub const Class = enum(u8) {
    /// No character (Cn), or half of a UTF-16 pair (Cs).
    unassigned = 0,
    /// A control (Cc): 0 to 31, 127 and 128 to 159.
    control = 1,
    /// A format character (Cf): the soft hyphen, the joiners, the marks
    /// of writing direction.
    format = 2,
    /// For private use (Co).
    private = 3,
    /// A capital letter (Lu).
    upper = 4,
    /// A small letter (Ll).
    lower = 5,
    /// A capital followed by a small letter in one character (Lt): `ǅ`.
    title = 6,
    /// A letter of neither case (Lm, Lo): `ª`, the kana, the CJK
    /// ideographs.
    letter = 7,
    /// A mark written on the character before (Mn, Mc, Me).
    mark = 8,
    /// A decimal digit of any script (Nd).
    digit = 9,
    /// Any other number (Nl, No): `²`, `½`, `Ⅻ`.
    number = 10,
    /// Punctuation but the opening ones and the dashes (Pc, Pe, Pi,
    /// Pf, Po): `.`, `)`, `»`.
    punctuation = 11,
    /// A symbol (Sm, Sc, Sk, So): `+`, `€`, `©`, the emoji.
    symbol = 12,
    /// A space (Zs), the one that does not break among them.
    space = 13,
    /// A line or paragraph separator (Zl, Zp).
    separator = 14,
    /// A dash (Pd): `-`, `–`, `〜`.
    dash = 16,
    /// An opening punctuation (Ps): `(`, `[`, `„`, `「`.
    open = 17,
};
