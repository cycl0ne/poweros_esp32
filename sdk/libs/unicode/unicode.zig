// SPDX-License-Identifier: MIT
//! unicode.library's types: what the library says a character is, how a
//! case is asked for, and the states the line and word breaks are walked
//! with. Open the library with `OpenLibrary(UNICODENAME, 1)`; its calls
//! are `sdk.interface.unicode`.

const utility_unicode = @import("../utility/unicode.zig");

/// The name the library is opened by.
pub const UNICODENAME = "unicode.library";

/// What a character is, by its general category (`CharClass`).
pub const Class = utility_unicode.Class;

/// How a character stands to the emoji (`CharEmoji`).
pub const Emoji = utility_unicode.Emoji;

/// What `FullCase` writes: the full upper, lower or title case, or the
/// full case folding (`ss` for `ß`). A capital sigma lowered with
/// `UNICODE_LOWER_FINAL` is the one that ends a word.
pub const UNICODE_UPPER: u32 = 0;
pub const UNICODE_LOWER: u32 = 1;
pub const UNICODE_LOWER_FINAL: u32 = 2;
pub const UNICODE_TITLE: u32 = 3;
pub const UNICODE_FOLD: u32 = 4;

/// What `GetCharSet`, `GetCharStrings` and `FoldCharSet` answer instead
/// of a count: no property or value of that name (or a `how` that is
/// none), no sets in this machine's ROM (the ESP32s), no memory to work
/// in.
pub const CHARSET_UNKNOWN: u32 = 0xFFFF_FFFF;
pub const CHARSET_ABSENT: u32 = 0xFFFF_FFFE;
pub const CHARSET_NOMEMORY: u32 = 0xFFFF_FFFD;

/// `GetCharSet`'s and `GetCharStrings`' flag: names compared as
/// Unicode's loose matching does - case, spaces, `_` and `-` passed
/// over, and an `is` in front of the name.
pub const CHARSET_LOOSE: u32 = 1 << 0;

/// What `FoldCharSet` takes a set's image under: the simple case
/// folding; the simple upper case where the full one is that one
/// character too, never from above ASCII into it.
pub const CHARSET_FOLD: u32 = 0;
pub const CHARSET_UPPER: u32 = 1;

/// The normal forms `NormalizeText` brings a text to: composed, taken
/// apart, and the same with the compatibility decompositions.
pub const UNICODE_NFC: u32 = 0;
pub const UNICODE_NFD: u32 = 1;
pub const UNICODE_NFKC: u32 = 2;
pub const UNICODE_NFKD: u32 = 3;

/// What `NormalizeText` answers instead of a size: a form that is none
/// of the four, no normal forms in this machine's ROM (the ESP32s), no
/// memory for a long run of marks.
pub const NORMAL_UNKNOWN: usize = ~@as(usize, 0);
pub const NORMAL_ABSENT: usize = ~@as(usize, 0) - 1;
pub const NORMAL_NOMEMORY: usize = ~@as(usize, 0) - 2;

/// How `CharScript` answers for a code point Unicode gives no script -
/// the private use areas, what is not assigned yet: `Zzzz`; or, with
/// `UNICODE_SCRIPT_NEIGHBOURS`, the script of the characters on both
/// sides of its stretch where that is one script, and `Zyyy` where it
/// is not - a character a later version adds to a block is read as its
/// neighbours are.
pub const UNICODE_SCRIPT: u32 = 0;
pub const UNICODE_SCRIPT_NEIGHBOURS: u32 = 1;

/// The three scripts `CharScript` answers that are no writing system's,
/// by their four letters: what every script uses (digits, punctuation,
/// spaces), the marks that take the script of the letter they sit on,
/// and a code point of no script known.
pub const SCRIPT_COMMON: u32 = 0x5A79_7979; // "Zyyy"
pub const SCRIPT_INHERITED: u32 = 0x5A69_6E68; // "Zinh"
pub const SCRIPT_UNKNOWN: u32 = 0x5A7A_7A7A; // "Zzzz"

/// How a character joins its neighbours (`CharJoining`): not at all;
/// to the character before it (on the right, in a script read from right
/// to left); to the one after it; on both sides; making the ones round
/// it join, without forms of its own; passed over, as a mark on a letter
/// is. And Syriac's letters that join on the right and take forms of
/// their own by what comes before them: Alaph, and Dalath and Rish.
pub const UNICODE_JOIN_NONE: u32 = 0;
pub const UNICODE_JOIN_RIGHT: u32 = 1;
pub const UNICODE_JOIN_LEFT: u32 = 2;
pub const UNICODE_JOIN_DUAL: u32 = 3;
pub const UNICODE_JOIN_CAUSING: u32 = 4;
pub const UNICODE_JOIN_TRANSPARENT: u32 = 5;
pub const UNICODE_JOIN_ALAPH: u32 = 6;
pub const UNICODE_JOIN_DALATH_RISH: u32 = 7;

/// A character's class in the bidirectional algorithm (`CharBidi`), by
/// the short names Unicode gives them: strong left to right, right to
/// left and Arabic; European numbers, their separators and terminators;
/// Arabic numbers; the separators numbers share; marks; what the
/// algorithm passes over; paragraph and segment separators; white space;
/// other neutrals; the embeddings, overrides and isolates and their end.
pub const UNICODE_BIDI_L: u32 = 0;
pub const UNICODE_BIDI_R: u32 = 1;
pub const UNICODE_BIDI_AL: u32 = 2;
pub const UNICODE_BIDI_EN: u32 = 3;
pub const UNICODE_BIDI_ES: u32 = 4;
pub const UNICODE_BIDI_ET: u32 = 5;
pub const UNICODE_BIDI_AN: u32 = 6;
pub const UNICODE_BIDI_CS: u32 = 7;
pub const UNICODE_BIDI_NSM: u32 = 8;
pub const UNICODE_BIDI_BN: u32 = 9;
pub const UNICODE_BIDI_B: u32 = 10;
pub const UNICODE_BIDI_S: u32 = 11;
pub const UNICODE_BIDI_WS: u32 = 12;
pub const UNICODE_BIDI_ON: u32 = 13;
pub const UNICODE_BIDI_LRE: u32 = 14;
pub const UNICODE_BIDI_LRO: u32 = 15;
pub const UNICODE_BIDI_RLE: u32 = 16;
pub const UNICODE_BIDI_RLO: u32 = 17;
pub const UNICODE_BIDI_PDF: u32 = 18;
pub const UNICODE_BIDI_LRI: u32 = 19;
pub const UNICODE_BIDI_RLI: u32 = 20;
pub const UNICODE_BIDI_FSI: u32 = 21;
pub const UNICODE_BIDI_PDI: u32 = 22;

/// What `BracketPair` says of a character: no bracket of a pair, one
/// that opens a pair, one that closes it.
pub const UNICODE_BRACKET_NONE: u32 = 0;
pub const UNICODE_BRACKET_OPEN: u32 = 1;
pub const UNICODE_BRACKET_CLOSE: u32 = 2;

/// The variation selectors behind an emoji: its text form, its picture.
pub const TEXT_SELECTOR: u32 = 0xFE0E;
pub const PICTURE_SELECTOR: u32 = 0xFE0F;

/// How the rules of line breaking are tailored: CSS's `line-break`,
/// `word-break` and `hyphens`.
pub const LineTailoring = utility_unicode.LineTailoring;
pub const LineStrictness = utility_unicode.LineStrictness;
pub const WordBreak = utility_unicode.WordBreak;

/// A place a line may or must break at (`NextLineBreak`).
pub const LineBreak = utility_unicode.LineBreak;

/// Where `NextLineBreak` is in a text. Set `text` and `tailoring`; every
/// other field starts as it is and is the library's.
pub const LineBreaker = utility_unicode.LineBreaks;

/// Where `NextWordBreak` is in a text. Set `text`; every other field
/// starts as it is and is the library's.
pub const WordBreaker = utility_unicode.WordBreaks;
