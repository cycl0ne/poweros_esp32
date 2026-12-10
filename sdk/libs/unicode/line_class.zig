// SPDX-License-Identifier: MIT
//! What a character is to the breaking of lines, from Unicode 18.0.0:
//! its Line_Break (LineBreak.txt, UAX #14) by the short names the rules
//! write, a quotation mark split by its general category - what a
//! `LineBreaker` keeps of the characters it has read. Written by
//! tools/foldgen (`foldgen linebreak`) from the files
//! scripts/fetch-unicode.sh fetches; never edited by hand.

/// A character's class for breaking lines: Line_Break's values by
/// their short names, a quotation mark split by its general category.
pub const LineClass = enum(u6) {
    /// A break after it whatever follows: the form feed, the vertical tab,
    /// the line and paragraph separators.
    bk = 0,
    /// The carriage return.
    cr = 1,
    /// The line feed.
    lf = 2,
    /// The next line, U+0085.
    nl = 3,
    /// A mark, or a control, that goes with the character before it.
    cm = 4,
    /// The zero width joiner.
    zwj = 5,
    /// The space.
    sp = 6,
    /// The zero width space: a line may break after it.
    zw = 7,
    /// The word joiner and the zero width no-break space: no break on
    /// either side.
    wj = 8,
    /// Glue - the no-break spaces, the non-breaking hyphen: no break on
    /// either side.
    gl = 9,
    /// Of a width that depends on the text: alphabetic unless it is East
    /// Asian.
    ai = 10,
    /// A letter of a Brahmic script that is broken between syllables.
    ak = 11,
    /// A letter, or a symbol of no other class.
    al = 12,
    /// A sign written before the letter of a syllable.
    ap = 13,
    /// A letter that starts a syllable on its own.
    as = 14,
    /// The em dash: no break between two.
    b2 = 15,
    /// A line may break after it: a space of a set width, a dash, a mark
    /// between words.
    ba = 16,
    /// A line may break before it: an accent written apart, a dictionary's
    /// mark.
    bb = 17,
    /// Breaks by what stands round it: the object replacement character.
    cb = 18,
    /// A small kana, the prolonged sound mark: kept off the start of a line
    /// when breaking strictly, an ideograph otherwise.
    cj = 19,
    /// A closing punctuation: `}`, `」`.
    cl = 20,
    /// A closing parenthesis: `)`, `]`.
    cp = 21,
    /// An emoji that takes a skin tone.
    eb = 22,
    /// A skin tone.
    em = 23,
    /// An exclamation or a question mark.
    ex = 24,
    /// A Hangul syllable of a lead and a vowel.
    h2 = 25,
    /// A Hangul syllable of a lead, a vowel and a trail.
    h3 = 26,
    /// A hyphen that is never a minus: a line may break after it, and a
    /// word that starts with it keeps it - the hyphen, the soft hyphen, the
    /// maqaf, a script's own hyphen.
    hh = 27,
    /// A Hebrew letter.
    hl = 28,
    /// The hyphen-minus.
    hy = 29,
    /// An ideograph, a kana, an emoji: a line may break before and after
    /// each.
    id = 30,
    /// The leaders and the ellipsis: no break between them.
    in = 31,
    /// A separator between digits: `.`, `,`, `:`.
    is = 32,
    /// A Hangul lead.
    jl = 33,
    /// A Hangul trail.
    jt = 34,
    /// A Hangul vowel.
    jv = 35,
    /// Kept off the start of a line: iteration marks, the small kana of
    /// some scripts.
    ns = 36,
    /// A digit.
    nu = 37,
    /// An opening punctuation: `(`, `[`, `{`.
    op = 38,
    /// Written after a number: `%`, `°`, `¢`.
    po = 39,
    /// Written before a number: `$`, `£`, `+`.
    pr = 40,
    /// A quotation mark neither initial nor final: `"`, `'`.
    qu = 41,
    /// A regional indicator: two of them are a flag.
    ri = 42,
    /// A letter of a South East Asian script - Thai, Lao, Khmer, Myanmar -,
    /// broken between the words a dictionary finds.
    sa = 43,
    /// A surrogate.
    sg = 44,
    /// The solidus: a line may break after it, not before.
    sy = 45,
    /// A virama that ends a syllable.
    vf = 46,
    /// A virama that joins two letters.
    vi = 47,
    /// No character, or one for private use.
    xx = 48,
    /// An initial quotation mark: `“`, `‘`, `«`.
    qu_pi = 49,
    /// A final quotation mark: `”`, `’`, `»`.
    qu_pf = 50,
};
