// SPDX-License-Identifier: MIT
//! What a character is to the words of a text, from Unicode 18.0.0: its
//! Word_Break (WordBreakProperty.txt, UAX #29) - what a `WordBreaker`
//! keeps of the characters it has read. Written by tools/foldgen
//! (`foldgen word`) from the files scripts/fetch-unicode.sh fetches;
//! never edited by hand.

/// A character's Word_Break.
pub const WordProperty = enum(u5) {
    /// Any other character: a word of its own.
    other = 0,
    /// The carriage return.
    cr = 1,
    /// The line feed.
    lf = 2,
    /// Another end of a line: the vertical tab, the form feed, U+0085 and
    /// the separators of lines and paragraphs.
    newline = 3,
    /// A mark, or another character that goes with the one before.
    extend = 4,
    /// The zero width joiner.
    zwj = 5,
    /// A regional indicator: two of them are a flag.
    regional_indicator = 6,
    /// A format character: the soft hyphen, the marks of direction.
    format = 7,
    /// Katakana, and the marks that lengthen and repeat it.
    katakana = 8,
    /// A Hebrew letter.
    hebrew_letter = 9,
    /// A letter of a script that writes its words apart - Latin, Greek,
    /// Arabic, Hangul -, but a Hebrew one.
    aletter = 10,
    /// The apostrophe `'`.
    single_quote = 11,
    /// The quotation mark `"`.
    double_quote = 12,
    /// Inside a word or a number: the full stop, `’`.
    mid_num_letter = 13,
    /// Inside a word: the colon, the middle dot.
    mid_letter = 14,
    /// Inside a number: the comma, the semicolon.
    mid_num = 15,
    /// A digit.
    numeric = 16,
    /// Joins the words and numbers on its sides: the low line `_`.
    extend_num_letter = 17,
    /// A space between words: the space, U+3000 and their like.
    space = 18,
};
