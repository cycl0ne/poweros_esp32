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

/// What `FullCase` writes: the full upper, lower or title case. A capital
/// sigma lowered with `UNICODE_LOWER_FINAL` is the one that ends a word.
pub const UNICODE_UPPER: u32 = 0;
pub const UNICODE_LOWER: u32 = 1;
pub const UNICODE_LOWER_FINAL: u32 = 2;
pub const UNICODE_TITLE: u32 = 3;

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
