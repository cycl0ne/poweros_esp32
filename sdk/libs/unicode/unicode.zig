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
