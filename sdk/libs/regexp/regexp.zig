// SPDX-License-Identifier: MIT
//! regexp.library's types: regular expressions in ECMAScript's syntax,
//! compiled once and matched against UTF-8 text by any task.
//!
//! **A pattern** is compiled by `CompileRegExp` into a `RegExp`: a block
//! that holds the program the matcher runs and the groups' names, read
//! only from then on, so that any number of tasks match with it at once.
//! The syntax is ECMAScript's: alternatives, groups with and without
//! names (one name in two alternatives too), lookahead and lookbehind,
//! back references, greedy and lazy quantifiers, classes with `\d \s \w`,
//! `\p{...}` for Unicode's properties, and with `REGEXPF_UNICODESETS`
//! classes of strings and their intersection and difference; `(?i:...)`
//! and its kind change the flags for part of a pattern.
//!
//! **Text** is UTF-8. A byte that starts no whole UTF-8 sequence is read
//! as one character, U+DC00 plus its value - U+DC80 to U+DCFF, which no
//! valid text holds and `\uDCxx` names;
//! `REGEXPMF_LATIN1` reads every byte as the character of its value
//! instead. A character above U+FFFF is one character whatever the
//! flags. A group's place is a pair of byte offsets into the text.
//!
//! **The flags** are ECMAScript's: `REGEXPF_UNICODE` and
//! `REGEXPF_UNICODESETS` choose the strict syntax, `\u{...}` and `\p{...}`,
//! and Unicode's simple case folding for `REGEXPF_IGNORECASE`, which
//! without them compares by upper case.

pub const REGEXPNAME = "regexp.library";

// --- how a pattern is compiled ---------------------------------------------

/// `i`: letters match without care for case.
pub const REGEXPF_IGNORECASE: u32 = 1 << 0;
/// `m`: `^` and `$` match at the start and end of every line.
pub const REGEXPF_MULTILINE: u32 = 1 << 1;
/// `s`: `.` matches the line terminators too.
pub const REGEXPF_DOTALL: u32 = 1 << 2;
/// `u`: the strict syntax, `\u{...}`, `\p{...}`, and folding for `i`.
pub const REGEXPF_UNICODE: u32 = 1 << 3;
/// `v`: `u`, and classes of strings, nested, intersected (`&&`) and
/// subtracted (`--`).
pub const REGEXPF_UNICODESETS: u32 = 1 << 4;
/// `y`: a match starts at the place it is asked for, and nowhere after.
pub const REGEXPF_STICKY: u32 = 1 << 5;

// --- how text is matched ---------------------------------------------------

/// Every byte of the text is the character of its value, not UTF-8.
pub const REGEXPMF_LATIN1: u32 = 1 << 0;

// --- how text is replaced --------------------------------------------------

/// `ReplaceRegExp`: every match replaced, not the first alone.
pub const REGEXPRF_ALL: u32 = 1 << 16;

/// A group's place when it took no part in the match.
pub const REGEXP_UNSET: usize = ~@as(usize, 0);

/// Where a group matched: bytes `start` up to `end`, not with it.
/// `REGEXP_UNSET` in both when it took no part.
pub const Capture = extern struct {
    start: usize = REGEXP_UNSET,
    end: usize = REGEXP_UNSET,
};

// --- why a pattern could not be compiled, or a match failed ----------------

/// Compiled, or matched.
pub const REGEXPERR_OK: i32 = 0;
/// No memory.
pub const REGEXPERR_NOMEM: i32 = 1;
/// Ctrl-C ended the match.
pub const REGEXPERR_BREAK: i32 = 2;
/// The pattern ends inside an escape, a class or a group.
pub const REGEXPERR_END: i32 = 3;
/// An escape that stands for nothing, where the strict syntax holds.
pub const REGEXPERR_ESCAPE: i32 = 4;
/// A character a class of `v` may not hold as it is, or an operation it
/// does not have.
pub const REGEXPERR_CLASS: i32 = 5;
/// A class range that ends before it starts, or has a class at an end.
pub const REGEXPERR_RANGE: i32 = 6;
/// Strings in a class or property that is inverted.
pub const REGEXPERR_STRINGS: i32 = 7;
/// `\p{...}` names no property or value, or unicode.library has no sets.
pub const REGEXPERR_PROPERTY: i32 = 8;
/// A quantifier with nothing before it to repeat.
pub const REGEXPERR_REPEAT: i32 = 9;
/// A count `{n,m}` whose `m` is below `n`, or one not written whole.
pub const REGEXPERR_COUNT: i32 = 10;
/// A `{`, `}` or `]` standing alone, where the strict syntax holds.
pub const REGEXPERR_SYNTAX: i32 = 11;
/// `(?` followed by nothing a group starts with.
pub const REGEXPERR_GROUP: i32 = 12;
/// `(?ims-ims:` with a flag twice, none, or one both added and taken.
pub const REGEXPERR_MODIFIER: i32 = 13;
/// A group name that is no identifier, one used twice where both can
/// match, or `\k` without a name or naming no group.
pub const REGEXPERR_NAME: i32 = 14;
/// A back reference past the groups, or `\0` followed by a digit.
pub const REGEXPERR_BACKREF: i32 = 15;
/// More than 255 groups.
pub const REGEXPERR_GROUPS: i32 = 16;
/// Groups or classes inside each other deeper than the stack holds.
pub const REGEXPERR_NESTING: i32 = 17;
/// A `(` without its `)`, or a `)` without its `(`.
pub const REGEXPERR_PAREN: i32 = 18;
/// Quantifiers inside each other deeper than 255.
pub const REGEXPERR_QUANTIFIERS: i32 = 19;
/// `\p` or `\q` without its `{`, or without its `}`.
pub const REGEXPERR_BRACE: i32 = 20;
/// A class of more than 65534 ranges, or a program past 1 GiB.
pub const REGEXPERR_SIZE: i32 = 21;

/// Where and why compiling stopped, filled in by `CompileRegExp`.
pub const Error = extern struct {
    /// `REGEXPERR_*`; `REGEXPERR_OK` when the pattern compiled.
    code: i32 = REGEXPERR_OK,
    /// The byte of the pattern it stopped at, from 0.
    offset: u32 = 0,
};

/// A compiled pattern: the library's own, read only. `FreeRegExp` gives
/// it back.
pub const RegExp = opaque {};
