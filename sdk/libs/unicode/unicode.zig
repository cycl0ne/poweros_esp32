// SPDX-License-Identifier: MIT
//! unicode.library's types: what the library says a character is, how a
//! case is asked for, and the states the line and word breaks are walked
//! with. Open the library with `OpenLibrary(UNICODENAME, 1)`; its calls
//! are `sdk.interface.unicode`. The four lists of a character's kinds -
//! its class, how it stands to the emoji, and what the line and word
//! breaks keep of it - are written by tools/foldgen with the library's
//! tables (`class.zig`, `emoji.zig`, `line_class.zig`,
//! `word_property.zig`).

/// The name the library is opened by.
pub const UNICODENAME = "unicode.library";

/// What a character is, by its general category (`CharClass`).
pub const Class = @import("class.zig").Class;

/// How a character stands to the emoji (`CharEmoji`).
pub const Emoji = @import("emoji.zig").Emoji;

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

/// How a character stands in a column of vertical text
/// (`CharOrientation`): its Vertical_Orientation (UAX #50).
pub const VerticalOrientation = enum(u8) {
    /// R: turned a quarter with the line, as Latin letters.
    rotated,
    /// U: upright, as ideographs, kana, Hangul.
    upright,
    /// Tr: the font's form for columns (`vert`) where it has one, else
    /// turned.
    transformed_rotated,
    /// Tu: the font's form for columns where it has one, else upright.
    transformed_upright,
};

/// The variation selectors behind an emoji: its text form, its picture.
pub const TEXT_SELECTOR: u32 = 0xFE0E;
pub const PICTURE_SELECTOR: u32 = 0xFE0F;

/// How strictly a line is broken: CSS's `line-break`.
pub const LineStrictness = enum(u8) {
    /// As UAX #14 has it: a small kana and the prolonged sound mark keep
    /// off the start of a line. CSS's `strict`.
    strict,
    /// They may start one. CSS's `normal`, and its `auto`.
    normal,
    /// The iteration marks may start one too, and the leaders and the
    /// ellipsis may part. CSS's `loose`.
    loose,
    /// A line may break between any two clusters, whatever the rules
    /// say. CSS's `anywhere`.
    anywhere,
};

/// How words break: CSS's `word-break`.
pub const WordBreak = enum(u8) {
    normal,
    /// Letters and digits break as ideographs do: between any two.
    break_all,
    /// Ideographs, Hangul, letters and digits do not break between one
    /// another: a line breaks at spaces and punctuation only.
    keep_all,
};

/// How the rules of line breaking are tailored: CSS's `line-break`,
/// `word-break` and `hyphens`, and the text's language.
pub const LineTailoring = struct {
    strictness: LineStrictness = .strict,
    word_break: WordBreak = .normal,
    /// A soft hyphen (U+00AD) is a place a line may break at; false makes
    /// it go with the letters round it - CSS's `hyphens: none`.
    soft_hyphens: bool = true,
    /// Broken as ICU's rules for Chinese and Japanese break it (CSS Text
    /// 3's breaks "if the writing system is Chinese or Japanese"), which
    /// Chrome asks for by the text's language. Breaking normally or
    /// loosely the wave dash U+301C and the double hyphen of kana U+30A0
    /// may start a line, and the double quotation marks U+201C and
    /// U+201D open and close as brackets do. Breaking loosely, besides:
    /// a hyphen (U+2010, U+2012) or an en dash may start a line after
    /// an ideograph, and keeps with a letter after it then; so may the
    /// marks set in the middle of a cell, `‼ ⁇ ⁈ ⁉ ・ ： ； ･ ！ ？`;
    /// a line may break before a suffix and after a prefix of East Asian
    /// width A, F or W (`° ‰ ′ ″ ‵ ℃ ℉ ﹪ ％ ￠`, `¤ ± € № ﹩ ＄ ￡ ￥ ￦`),
    /// such a suffix keeping with a number after it, not before it, and
    /// such a prefix with one before it, not after it. Breaking strictly
    /// or anywhere it changes nothing. Chrome asks for them in
    /// Chinese (primary subtag `zh`) with `line-break: auto`, `normal`
    /// and `loose`, and in Japanese and Korean (`ja`, `ko`) with
    /// `normal` and `loose` only. Since 1.10.
    cjk: bool = false,
};

/// A place a line may or must break at (`NextLineBreak`).
pub const LineBreak = struct {
    /// The byte the next line would start at.
    at: usize,
    /// The line must break there: after a line feed, a carriage return,
    /// a next line, a line or paragraph separator, a form feed or a
    /// vertical tab - and at the end of the text.
    mandatory: bool,
};

/// A character's class for breaking lines, as a `LineBreaker` keeps it.
pub const LineClass = @import("line_class.zig").LineClass;

/// What the rules of line breaking see of a character, or of one with
/// the marks that go with it: its class resolved, and the character,
/// for the two rules that name one (LB20a's U+2010, LB28a's U+25CC).
pub const LineUnit = struct {
    class: LineClass,
    east_asian: bool = false,
    reserved_pictograph: bool = false,
    char: u32 = 0,
};

/// Where `NextLineBreak` is in a text. Set `text` and `tailoring`; every
/// other field starts as it is and is the library's.
pub const LineBreaker = struct {
    text: []const u8,
    tailoring: LineTailoring,
    /// The byte the next character starts at.
    at: usize = 0,
    /// The unit before the next character, and the one before that; null
    /// at the start of the text.
    before: ?LineUnit = null,
    before_that: ?LineUnit = null,
    /// The class of the character last read, a mark that went with the
    /// one before it too.
    last_char: LineClass = .bk,
    /// The last unit that is no space, at or before `before`.
    unspaced: ?LineUnit = null,
    /// `unspaced` is an initial quotation mark that opens: at the start,
    /// after a break, an opening bracket, a quotation mark, glue, a space
    /// or a zero width space (LB15a).
    opening_quote: bool = false,
    /// How far into a number the units up to `before` go: a digit, then
    /// separators (`digits`), or a closing bracket behind those
    /// (`closed`).
    number: enum { none, digits, closed } = .none,
    /// The regional indicators in a row up to `before`.
    regionals: u32 = 0,
    /// The end has been answered.
    ended: bool = false,
};

/// A character's Word_Break, as a `WordBreaker` keeps it.
pub const WordProperty = @import("word_property.zig").WordProperty;

/// What a character is to the words of a text.
pub const WordProperties = struct {
    property: WordProperty,
    /// An Extended_Pictographic: a zero width joiner before it keeps it
    /// with what stands before (WB3c).
    pictographic: bool = false,
};

/// Where `NextWordBreak` is in a text. Set `text`; every other field
/// starts as it is and is the library's.
pub const WordBreaker = struct {
    text: []const u8,
    /// The byte the next character starts at.
    at: usize = 0,
    /// The character last read, as it is; null at the start.
    last: ?WordProperties = null,
    /// What the rules read before the next character - the last
    /// character not taken into the one before it (WB4) - and what
    /// they read before that one; null at the start.
    before: ?WordProperty = null,
    before_that: ?WordProperty = null,
    /// The regional indicators in a row up to `before`.
    regionals: u32 = 0,
    /// The end has been answered.
    ended: bool = false,
};
