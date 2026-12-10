// SPDX-License-Identifier: MIT
//! Where a line may break in a text: Unicode's line breaking algorithm,
//! UAX #14 (revision 57, for Unicode 18), its rules LB1 to LB31 as they
//! stand, and the ways CSS's `line-break`, `word-break` and `hyphens`
//! tailor it.
//!
//! **What a character is** (`properties`): its class, by the short names
//! the rules write - `al` a letter, `nu` a digit, `sp` the space, `op`
//! an opening bracket ... (`linebreak_table.zig`, written by
//! tools/foldgen; the classes are `sdk.unicode.LineClass`) -, whether it is wide, full width or half width, an
//! East Asian character as LB19a and LB30 ask, and whether it is
//! a place kept for a pictograph (LB30b). The classes the rules leave to
//! the caller are resolved as LB1 does with nothing more to go on: a
//! character of an ambiguous width, an unassigned one and a surrogate
//! are letters, and so is a letter of a South East Asian script (its
//! marks are combining marks in the table already); a small kana keeps
//! off the start of a line when breaking strictly, and is an ideograph
//! otherwise.
//!
//! **The breaks** (`lineBreaks`): a text is read a character at a time,
//! and before each the rules decide in their order - the first that
//! speaks decides - whether a line may break there, must, or may not.
//! A mark, and the zero width joiner, goes with the character before it
//! and is read as that one (LB9), and one with nothing to go with is a
//! letter (LB10). The rules that reach back over spaces (LB8, LB14 to
//! LB17) remember the last thing before them; those that count a
//! number's parts (LB25) and the regional indicators (LB30a) what they
//! have read; those that look ahead (LB15b, LB15c, LB19a, LB25, LB28a)
//! read the next one or two. A break is answered as the byte the next
//! line would start at; the end of a text that has any is a break that
//! must be made (LB3).
//!
//! **Tailored** (`sdk.unicode.LineTailoring`), as CSS asks: `line-break` - a small kana
//! may start a line unless breaking strictly, an iteration mark too and
//! the leaders and the ellipsis may part when breaking loosely, and with
//! `anywhere` a line may break between any two clusters; `word-break` -
//! letters and digits break as ideographs do (`break_all`), or
//! ideographs, Hangul, letters and digits do not break between one
//! another (`keep_all`); `hyphens: none` - a soft hyphen goes with the
//! letters round it; and `cjk`, Chinese and Japanese text as ICU's rules
//! for the two break it (CSS Text 3's breaks "if the writing system is
//! Chinese or Japanese"), breaking normally or loosely - the wave dash
//! and the double hyphen of kana may start a line, and the double
//! quotation marks `“ ”` open and close; breaking loosely the hyphens
//! after an ideograph, the marks in the middle of a cell, and before a
//! wide suffix and after a wide prefix too (`classless`, `wideSign`,
//! `idHyphen`). Where a line must break it must, however tailored; the
//! browsers tailor a little otherwise (below).
//!
//! **As the browsers break** (`next`, the library's `NextLineBreak`): the
//! rules a browser lays a page out by, Chrome's (158, measured), which
//! are not UAX #14's alone (`Rules`). Blink answers most places itself
//! and asks ICU only for the rest (`browser`):
//! - after spaces - a space, a tab, a line feed - a line may always
//!   break, whatever comes next (`)`, `!`, `»`, `。` too: LB13 to LB17
//!   do not hold after spaces), and never before one;
//! - between two ASCII characters by a table of its own, older than
//!   UAX #14 and kept for what pages expect (`asciiBreaks`): before an
//!   opening bracket after most punctuation, after a hyphen and after a
//!   question mark before most characters, nowhere else - not before `!`
//!   or `/`; after a hyphen before a digit only where a letter or digit
//!   stands before the hyphen (`ABCD-1234`, not `-3`);
//! - between two characters up to U+00FF otherwise by the rules for the
//!   two alone, nothing round them looked at (`pairBreaks`) - but after a
//!   hyphen before such a letter by the rules in full;
//! - everywhere else by the rules in full, as ICU 78 has them
//!   (Unicode 17's; `Rules.icu`);
//! - `line-break: loose` as ICU's loose rules have it: the leaders and
//!   the ellipsis part from one another only, and an iteration mark keeps
//!   no currency sign or percent with it;
//! - `cjk` as ICU's rules for Chinese and Japanese have it (78's
//!   `line_normal_cj` and `line_loose_cj`): a character they take out of
//!   its class - the wave dash, the marks in the middle of a cell - is an
//!   ideograph no prefix keeps and that keeps no suffix; a hyphen a
//!   line may break before keeps the letter after it, as at a text's
//!   start (ICU's LB20a after any break, not only a space's); the
//!   pairs of characters up to U+00FF break as in any other language,
//!   by Blink's table;
//! - `word-break: break-all` adds the places of a table of Blink's
//!   (`breakAllBreaks`) to those above: between letters, digits and
//!   most punctuation by their classes, never after a hyphen but before
//!   a digit; `keep-all` takes away the places between two letters or
//!   numbers by their general category (`keepAllKeeps`) - not between a
//!   letter and the punctuation or symbols after it, as the tailoring by
//!   classes does -, but not those Blink's own answer gives;
//! - `hyphens: none`: no break right after a soft hyphen, which the rules
//!   still read as a BA.
//! What stays as it is: the breaks that must be made and `anywhere`.
//! Which rules a language gets is the caller's to say (`cjk`): Chrome
//! asks ICU for Chinese's with `line-break: auto`, `normal` and
//! `loose`, for Japanese's and Korean's with `normal` and `loose`.
//! Chrome restarts the rules at the start of each line (a hyphen at the
//! start of one keeps with the letter after it); here they read the
//! text from its start. Blink asked at a place just after a mark does
//! not look past it for `break-all` - as here -, but scanning on from
//! an earlier place does; and where the writing direction changes
//! before a character beyond U+FFFF, it does not break there for
//! `break-all`.

const sdk = @import("sdk");
const utf8 = sdk.utility.utf8;
const unicode = @import("tables.zig");
const table = @import("linebreak_table.zig");
const LineBreaker = sdk.unicode.LineBreaker;
const Tailoring = sdk.unicode.LineTailoring;
const Break = sdk.unicode.LineBreak;
const Unit = sdk.unicode.LineUnit;

/// A character's class for breaking lines.
pub const Class = sdk.unicode.LineClass;

/// What a character is to the breaking of lines.
pub const Properties = struct {
    class: Class,
    /// Wide, full width or half width (East_Asian_Width F, W or H).
    east_asian: bool = false,
    /// A place kept for a pictograph, with no character there yet.
    reserved_pictograph: bool = false,
};

/// What `char` is to the breaking of lines, as the table has it: the
/// classes LB1 resolves are not resolved yet. `xx` past U+10FFFF.
pub fn properties(char: u32) Properties {
    if (char > utf8.last) return .{ .class = .xx };
    const starts = &table.starts;
    // The last entry that starts at or before the character; the first
    // starts at 0.
    var low: usize = 0;
    var high: usize = starts.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (starts[middle] >> 8 <= char) low = middle + 1 else high = middle;
    }
    const start = starts[low - 1];
    const value: u8 = @truncate(start);
    const number = value & 0x3F;
    const class: Class = if (number == table.syllables)
        (if ((char - (start >> 8)) % 28 == 0) .h2 else .h3)
    else
        @enumFromInt(number);
    return .{
        .class = class,
        .east_asian = value & table.east_asian != 0,
        .reserved_pictograph = value & table.reserved_pictograph != 0,
    };
}

/// The places a line may break at in `text`, UTF-8, one after another
/// by `next` - a byte that is no UTF-8 read as U+FFFD.
///
/// EXAMPLE:
/// ```zig
/// var breaks = linebreak.lineBreaks("A dog's day.", .{});
/// while (linebreak.next(&breaks)) |place| { ... } // 2, 8, 12 (the last must be made)
/// ```
pub fn lineBreaks(text: []const u8, tailoring: Tailoring) LineBreaker {
    return .{ .text = text, .tailoring = tailoring };
}

/// What the rules decided before a character.
const Decision = enum { none, allowed, mandatory };

/// Which rules decide where a line may break.
pub const Rules = enum {
    /// UAX #14 as it stands, revision 57 - what Unicode's
    /// LineBreakTest.txt checks.
    unicode,
    /// UAX #14 as ICU 78 has it, Unicode 17's - the rules the browsers
    /// ask ICU for: a line may break between a BA and a GL (LB12a), and
    /// some characters have the classes Unicode 17 gave them
    /// (`unicode17`); breaking loosely as its loose rules do (`soft`).
    icu,
    /// As the browsers break lines (Chrome's Blink): the spaces, ASCII,
    /// Latin-1 and `word-break` its own way, the rest as `icu`
    /// (`browser`).
    browser,
};

/// The next place a line may or must break at, as the browsers break
/// lines (`Rules.browser`); null after the end.
pub fn next(lb: *LineBreaker) ?Break {
    return nextBy(lb, .browser);
}

/// The next place a line may or must break at by `rules`; null after
/// the end.
pub fn nextBy(lb: *LineBreaker, rules: Rules) ?Break {
    if (lb.tailoring.strictness == .anywhere) return nextCluster(lb);
    while (lb.at < lb.text.len) {
        const start = lb.at;
        const read = utf8.read(lb.text[start..]);
        lb.at += read.length;
        var decision = take(lb, resolved(read.char, lb.tailoring, rules), rules);
        if (rules == .browser and decision != .mandatory and start > 0) decision = browser(lb, start, read.char, decision);
        switch (decision) {
            .none => {},
            .allowed => return .{ .at = start, .mandatory = false },
            .mandatory => return .{ .at = start, .mandatory = true },
        }
    }
    return end(lb);
}

/// What Blink decides before the character `char` at `start`, where the
/// rules in full - `word-break` aside - decided `full` and it need not
/// break, in Blink's order: after spaces it may, before them not; after
/// a soft hyphen that does not break not; its own answer for two
/// characters up to U+00FF (`fast`) where that allows it; the places
/// `break-all` adds; the ones `keep-all` takes away; its own answer
/// where that forbids it; the rules in full.
fn browser(lb: *const LineBreaker, start: usize, char: u32, full: Decision) Decision {
    const text = lb.text;
    const last = utf8.readLast(text[0..start]);
    if (breakableSpace(char)) return .none;
    if (breakableSpace(last.char)) return .allowed;
    // `hyphens: none`: never right after a soft hyphen, `break-all` or
    // not; it stays a BA to the rules.
    if (last.char == 0xAD and !lb.tailoring.soft_hyphens) return .none;
    const quick = fast(lb, start, last, char);
    if (quick == .allowed) return .allowed;
    switch (lb.tailoring.word_break) {
        .normal => {},
        .break_all => if (breakAllBreaks(text, start, char, lb.tailoring.strictness)) return .allowed,
        .keep_all => if (keepAllKeeps(text, start, last, char)) return .none,
    }
    return quick orelse full;
}

/// Blink's own answer between two characters (`ShouldBreakFast`): none
/// next to a control; after a hyphen before a digit as below, before a
/// character beyond ASCII null (the rules in full decide); between two
/// up to U+00FF by `asciiBreaks` or `pairBreaks`; null for any other
/// two.
fn fast(lb: *const LineBreaker, start: usize, last: utf8.Read, char: u32) ?Decision {
    const char_before = last.char;
    if (char_before < '!' or char < '!') return .none;
    if (char_before == '-') {
        if (char > 0x7F) return null;
        // Before a digit only behind a letter or digit: not a sign.
        if (char >= '0' and char <= '9') {
            const at = start - last.length;
            if (at == 0) return .none;
            return if (asciiAlphanumeric(utf8.readLast(lb.text[0..at]).char)) .allowed else .none;
        }
    }
    if (char_before > 0xFF or char > 0xFF) return null;
    const breaks = if (char_before <= 0x7F and char <= 0x7F)
        asciiBreaks(@intCast(char_before), @intCast(char))
    else
        pairBreaks(lb, start - last.length, start);
    return if (breaks) .allowed else .none;
}

/// A space a line breaks after, as Blink has them: a space, a tab, a
/// line feed.
fn breakableSpace(char: u32) bool {
    return char == ' ' or char == '\t' or char == '\n';
}

fn asciiAlphanumeric(char: u32) bool {
    return (char >= '0' and char <= '9') or (char >= 'A' and char <= 'Z') or (char >= 'a' and char <= 'z');
}

/// Whether a line may break between the ASCII characters `before` and
/// `after`, by Blink's own table (`kAsciiLineBreakTable`, kept from
/// WebKit to break as IE and Firefox did): before an opening bracket
/// after most punctuation, after a hyphen or a question mark before
/// anything but a closing bracket and the punctuation that ends a
/// phrase - and the dollar after the hyphen, the apostrophe and the
/// quotation mark after the question mark -, nowhere else.
fn asciiBreaks(before: u8, after: u8) bool {
    return switch (before) {
        '!', '"', '#', '%', '&', ')', '*', '+', ',', '.', ':', ';', '=', '>', '\\', ']', '|', '}', '~' => switch (after) {
            '(', '<', '[', '{' => true,
            else => false,
        },
        '-' => switch (after) {
            '!', '$', ')', ',', '.', '/', ':', ';', '?', ']', '}' => false,
            else => after >= '!' and after <= '~',
        },
        '?' => switch (after) {
            '!', '"', '\'', ')', ',', '.', '/', ':', ';', '?', ']', '}' => false,
            else => after >= '!' and after <= '~',
        },
        else => false,
    };
}

/// Whether a line may break between the character at `from` and the
/// one at `at`, both up to U+00FF, by the rules (as ICU has them) for
/// the two alone, as Blink's table has them.
fn pairBreaks(lb: *const LineBreaker, from: usize, at: usize) bool {
    const length = utf8.read(lb.text[at..]).length;
    var pair: LineBreaker = .{ .text = lb.text[from .. at + length], .tailoring = lb.tailoring };
    pair.tailoring.word_break = .normal;
    // Blink's table is the same in every language.
    pair.tailoring.cjk = false;
    const found = nextBy(&pair, .icu) orelse return false;
    return found.at == at - from;
}

/// Whether `word-break: break-all` lets a line break before `char` at
/// `start`, as Blink adds the places (`kBreakAllLineBreakClassTable`):
/// by the classes, as ICU has them, of the character and of the one
/// just before it - none after a mark, as Blink asks at a place -, `+`
/// a letter; before a BA only before `|` or breaking loosely; and
/// breaking loosely before the hyphen and the en dash after a letter, a
/// digit or an ideograph.
fn breakAllBreaks(text: []const u8, start: usize, char: u32, strictness: sdk.unicode.LineStrictness) bool {
    const before = breakAllClass(utf8.readLast(text[0..start]).char);
    if (strictness == .loose and (char == 0x2010 or char == 0x2013)) {
        switch (before) {
            .nu, .al, .sa, .id => return true,
            else => {},
        }
    }
    const after = breakAllClass(char);
    if (after == .ba and char != '|' and strictness != .loose) return false;
    const letters = switch (after) {
        .ai, .al, .ba, .hy, .nu, .hl => true,
        else => false,
    };
    return switch (before) {
        .ai, .al, .ba, .nu, .sa, .sy, .hl => letters or after == .op or after == .pr or after == .sa,
        .cl => letters or after == .pr,
        .cp => letters or after == .pr or after == .sa,
        .ex, .po => letters or after == .po or after == .pr,
        .is => letters,
        .hy => after == .nu,
        .pr => after == .po,
        else => false,
    };
}

/// A character's class to `break-all`: as ICU 78 has it, unresolved,
/// `+` a letter.
fn breakAllClass(char: u32) Class {
    if (char == '+') return .al;
    return unicode17(char, properties(char)).class;
}

/// Whether `word-break: keep-all` keeps `char` at `start` with what is
/// before it, as Blink does (`ShouldKeepAfterKeepAll`): both letters or
/// numbers by their general category - the one before a mark for a mark
/// -, neither of a South East Asian script nor beyond U+FFFF (Blink
/// reads UTF-16, and half a pair is neither).
fn keepAllKeeps(text: []const u8, start: usize, last: utf8.Read, char: u32) bool {
    var before = last.char;
    if (before <= 0xFFFF and unicode.class(before) == .mark) {
        const at = start - last.length;
        before = if (at > 0) utf8.readLast(text[0..at]).char else 0;
    }
    return keptAll(before) and keptAll(char);
}

fn keptAll(char: u32) bool {
    if (char > 0xFFFF or properties(char).class == .sa) return false;
    return switch (unicode.class(char)) {
        .upper, .lower, .title, .letter, .digit, .number => true,
        else => false,
    };
}

/// LB3: the end of a text that has any.
fn end(lb: *LineBreaker) ?Break {
    if (lb.ended or lb.text.len == 0) return null;
    lb.ended = true;
    return .{ .at = lb.text.len, .mandatory = true };
}

/// `anywhere`: after each cluster, and after a line break of any
/// kind as it must.
fn nextCluster(lb: *LineBreaker) ?Break {
    if (lb.at < lb.text.len) {
        const start = lb.at;
        lb.at = unicode.clusterEnd(lb.text, start);
        if (lb.at < lb.text.len) {
            const last = utf8.readLast(lb.text[start..lb.at]).char;
            const mandatory = switch (properties(last).class) {
                .bk, .cr, .lf, .nl => true,
                else => false,
            };
            return .{ .at = lb.at, .mandatory = mandatory };
        }
    }
    return end(lb);
}

/// Decides before the character `char` by `rules`, then takes it.
fn take(lb: *LineBreaker, char: Unit, rules: Rules) Decision {
    const before = lb.before orelse {
        // LB2: never at the start of the text.
        push(lb, alone(char));
        lb.last_char = char.class;
        return .none;
    };
    const goes_with = (char.class == .cm or char.class == .zwj) and isBase(lb.last_char);
    var decision: Decision = undefined;
    if (hard(lb, char)) |decided| {
        decision = decided;
    } else if (goes_with) {
        // LB9.
        decision = .none;
    } else {
        decision = soft(lb, before, alone(char), rules);
    }
    if (rules != .browser and decision == .allowed and lb.tailoring.word_break == .keep_all and keepsTogether(before.class) and keepsTogether(alone(char).class)) decision = .none;
    if (!goes_with) push(lb, alone(char));
    lb.last_char = char.class;
    return decision;
}

/// LB4 to LB8a; null where none of them speaks.
fn hard(lb: *const LineBreaker, char: Unit) ?Decision {
    switch (lb.last_char) {
        .bk => return .mandatory,
        .cr => return if (char.class == .lf) .none else .mandatory,
        .lf, .nl => return .mandatory,
        else => {},
    }
    switch (char.class) {
        .bk, .cr, .lf, .nl, .sp, .zw => return .none,
        else => {},
    }
    if (lb.unspaced) |u| {
        if (u.class == .zw) return .allowed;
    }
    if (lb.last_char == .zwj) return .none;
    return null;
}

/// LB11 to LB31, between the unit `p` and the unit `c` that starts
/// with the character just read.
fn soft(lb: *const LineBreaker, p: Unit, c: Unit, rules: Rules) Decision {
    const pc = p.class;
    const cc = c.class;
    const unspaced: Class = if (lb.unspaced) |u| u.class else .sp;
    // LB11, LB12, LB12a - Unicode 17's lets a BA before a GL part.
    if (cc == .wj or pc == .wj or pc == .gl) return .none;
    if (cc == .gl and pc != .sp and pc != .hy and pc != .hh and (rules == .unicode or pc != .ba)) return .none;
    // LB13.
    switch (cc) {
        .cl, .cp, .ex, .sy => return .none,
        else => {},
    }
    // LB14, LB15a.
    if (unspaced == .op) return .none;
    if (unspaced == .qu_pi and lb.opening_quote) return .none;
    // LB15b.
    if (cc == .qu_pf) {
        const after = peek(lb, lb.at, cc, rules) orelse return .none;
        switch (after.unit.class) {
            .sp, .gl, .wj, .cl, .qu, .qu_pi, .qu_pf, .cp, .ex, .is, .sy, .bk, .cr, .lf, .nl, .zw => return .none,
            else => {},
        }
    }
    // LB15c, LB15d.
    if (pc == .sp and cc == .is) {
        if (peek(lb, lb.at, cc, rules)) |after| {
            if (after.unit.class == .nu) return .allowed;
        }
    }
    if (cc == .is) return .none;
    // LB16, LB17.
    if (cc == .ns and (unspaced == .cl or unspaced == .cp)) return .none;
    if (cc == .b2 and unspaced == .b2) return .none;
    // LB18.
    if (pc == .sp) return .allowed;
    // LB19.
    if (cc == .qu or cc == .qu_pf or pc == .qu or pc == .qu_pi) return .none;
    // LB19a.
    if (isQuote(cc)) {
        if (!p.east_asian) return .none;
        const after = peek(lb, lb.at, cc, rules) orelse return .none;
        if (!after.unit.east_asian) return .none;
    }
    if (isQuote(pc)) {
        if (!c.east_asian) return .none;
        const pp = lb.before_that orelse return .none;
        if (!pp.east_asian) return .none;
    }
    // LB20.
    if (cc == .cb or pc == .cb) return .allowed;
    // LB20a - and ICU's after a hyphen a line may break before
    // (`idHyphen`), as after a space.
    if ((cc == .al or cc == .hl) and lb.before_that != null and idHyphen(lb, lb.before_that.?, p, rules)) return .none;
    if ((cc == .al or cc == .hl) and (pc == .hy or pc == .hh)) {
        const pp = lb.before_that orelse return .none;
        switch (pp.class) {
            .bk, .cr, .lf, .nl, .sp, .zw, .cb, .gl => return .none,
            else => {},
        }
    }
    // LB21 - breaking loosely, Chinese and Japanese let a hyphen or an en
    // dash start a line after an ideograph.
    if (idHyphen(lb, p, c, rules)) return .allowed;
    switch (cc) {
        .ba, .hy, .hh, .ns => return .none,
        else => {},
    }
    if (pc == .bb) return .none;
    // LB21a, LB21b, LB22.
    if (cc != .hl and (pc == .hy or pc == .hh)) {
        if (lb.before_that) |pp| {
            if (pp.class == .hl) return .none;
        }
    }
    if (pc == .sy and cc == .hl) return .none;
    // ICU's loose parts two of them.
    if (cc == .in and !(pc == .in and icuLoose(lb, rules))) return .none;
    // LB23, LB23a, LB24 - ICU's loose keeps no iteration mark with a
    // currency sign or a percent.
    if (isLetter(pc) and cc == .nu) return .none;
    if (pc == .nu and isLetter(cc)) return .none;
    const prefix = pc == .pr and !wideSign(lb, p);
    const suffix = cc == .po and !wideSign(lb, c);
    if (prefix and (cc == .id or cc == .eb or cc == .em) and !classless(lb, c, rules)) return .none;
    if ((pc == .id or pc == .eb or pc == .em) and suffix and !classless(lb, p, rules)) return .none;
    if ((prefix or pc == .po) and isLetter(cc)) return .none;
    if (isLetter(pc) and ((cc == .pr and !wideSign(lb, c)) or cc == .po)) return .none;
    // LB25.
    if ((suffix or cc == .pr) and lb.number != .none) return .none;
    if (pc == .po or prefix) {
        if (cc == .nu) return .none;
        if (cc == .op) {
            if (peek(lb, lb.at, cc, rules)) |after| {
                if (after.unit.class == .nu) return .none;
                if (after.unit.class == .is) {
                    if (peek(lb, after.end, .is, rules)) |then| {
                        if (then.unit.class == .nu) return .none;
                    }
                }
            }
        }
    }
    if ((pc == .hy or pc == .is) and cc == .nu) return .none;
    if (cc == .nu and lb.number == .digits) return .none;
    // LB26, LB27.
    if (pc == .jl and (cc == .jl or cc == .jv or cc == .h2 or cc == .h3)) return .none;
    if ((pc == .jv or pc == .h2) and (cc == .jv or cc == .jt)) return .none;
    if ((pc == .jt or pc == .h3) and cc == .jt) return .none;
    if (isKorean(pc) and suffix) return .none;
    if (prefix and isKorean(cc)) return .none;
    // LB28.
    if (isLetter(pc) and isLetter(cc)) return .none;
    // LB28a.
    if (pc == .ap and isAksara(c)) return .none;
    if (isAksara(p) and (cc == .vf or cc == .vi)) return .none;
    if (pc == .vi and (cc == .ak or c.char == 0x25CC)) {
        if (lb.before_that) |pp| {
            if (isAksara(pp)) return .none;
        }
    }
    if (isAksara(p) and isAksara(c)) {
        if (peek(lb, lb.at, cc, rules)) |after| {
            if (after.unit.class == .vf) return .none;
        }
    }
    // LB29, LB30.
    if (pc == .is and isLetter(cc)) return .none;
    if ((isLetter(pc) or pc == .nu) and cc == .op and !c.east_asian) return .none;
    if (pc == .cp and !p.east_asian and (isLetter(cc) or cc == .nu)) return .none;
    // LB30a, LB30b.
    if (pc == .ri and cc == .ri and lb.regionals % 2 == 1) return .none;
    if (cc == .em and (pc == .eb or p.reserved_pictograph)) return .none;
    // LB31.
    return .allowed;
}

/// The unit `c` taken: what the rules that remember read of it.
fn push(lb: *LineBreaker, c: Unit) void {
    if (c.class != .sp) {
        if (c.class == .qu_pi) {
            lb.opening_quote = if (lb.before) |b| switch (b.class) {
                .bk, .cr, .lf, .nl, .op, .qu, .qu_pi, .qu_pf, .gl, .sp, .zw => true,
                else => false,
            } else true;
        }
        lb.unspaced = c;
    }
    lb.number = switch (c.class) {
        .nu => .digits,
        .sy, .is => if (lb.number == .digits) .digits else .none,
        .cl, .cp => if (lb.number == .digits) .closed else .none,
        else => .none,
    };
    lb.regionals = if (c.class == .ri) lb.regionals + 1 else 0;
    lb.before_that = lb.before;
    lb.before = c;
}

const Peeked = struct { unit: Unit, end: usize };

/// The unit at `from`, past the marks that go with a unit of class
/// `base` before it; null at the end of the text.
fn peek(lb: *const LineBreaker, from: usize, base: Class, rules: Rules) ?Peeked {
    var at = from;
    while (at < lb.text.len) {
        const read = utf8.read(lb.text[at..]);
        const unit = resolved(read.char, lb.tailoring, rules);
        if ((unit.class == .cm or unit.class == .zwj) and isBase(base)) {
            at += read.length;
            continue;
        }
        return .{ .unit = alone(unit), .end = at + read.length };
    }
    return null;
}

/// What the rules see of `char` by itself: its class resolved (LB1) and
/// tailored - by `rules` other than `unicode` as Unicode 17 had it.
fn resolved(char: u32, tailoring: Tailoring, rules: Rules) Unit {
    var p = properties(char);
    if (rules != .unicode) p = unicode17(char, p);
    var unit: Unit = .{ .class = p.class, .east_asian = p.east_asian, .reserved_pictograph = p.reserved_pictograph, .char = char };
    unit.class = switch (p.class) {
        .ai, .sg, .xx, .sa => .al,
        .cj => if (tailoring.strictness == .strict) .ns else .id,
        else => p.class,
    };
    // `hyphens: none` - the browsers keep it a BA (`browser`).
    if (char == 0xAD and !tailoring.soft_hyphens and rules != .browser) unit.class = .cm;
    if (cjkTailored(tailoring)) {
        switch (char) {
            // Out of their classes (`classless`): the wave dash and the
            // double hyphen of kana, and breaking loosely the marks set
            // in the middle of a cell.
            0x301C, 0x30A0 => unit.class = .id,
            0x203C, 0x2047, 0x2048, 0x2049, 0x30FB, 0xFF1A, 0xFF1B, 0xFF65, 0xFF01, 0xFF1F => if (tailoring.strictness == .loose) {
                unit.class = .id;
            },
            // The double quotation marks open and close.
            0x201C => unit.class = .op,
            0x201D => unit.class = .cl,
            else => {},
        }
    }
    if (tailoring.strictness == .loose) {
        if (iterationMark(char)) unit.class = .id;
        // ICU's loose keeps the leaders and the ellipsis INs (`soft`).
        if (unit.class == .in and rules == .unicode) unit.class = .id;
    }
    if (tailoring.word_break == .break_all and rules != .browser) {
        switch (unit.class) {
            .al, .hl, .nu => unit.class = .id,
            else => {},
        }
    }
    return unit;
}

/// The iteration marks, which breaking loosely lets start a line.
fn iterationMark(char: u32) bool {
    return switch (char) {
        0x3005, 0x303B, 0x309D, 0x309E, 0x30FD, 0x30FE => true,
        else => false,
    };
}

/// Chinese and Japanese tailored for (`LineTailoring.cjk`): breaking
/// normally or loosely; breaking strictly or anywhere is the same in
/// every language.
fn cjkTailored(t: Tailoring) bool {
    return t.cjk and (t.strictness == .normal or t.strictness == .loose);
}

/// Chinese and Japanese broken loosely.
fn cjkLoose(t: Tailoring) bool {
    return t.cjk and t.strictness == .loose;
}

/// Whether `unit`, read as an ideograph, is in no class of ICU's rules,
/// which name the classes of the rules leaving it out: then no prefix
/// keeps it, and it keeps no suffix (LB23a). The iteration marks breaking
/// loosely; the wave dash, the double hyphen of kana and loosely the
/// marks in the middle of a cell in Chinese and Japanese.
fn classless(lb: *const LineBreaker, unit: Unit, rules: Rules) bool {
    if (iterationMark(unit.char) and icuLoose(lb, rules)) return true;
    if (!cjkTailored(lb.tailoring)) return false;
    return switch (unit.char) {
        0x301C, 0x30A0 => true,
        0x203C, 0x2047, 0x2048, 0x2049, 0x30FB, 0xFF1A, 0xFF1B, 0xFF65, 0xFF01, 0xFF1F => lb.tailoring.strictness == .loose,
        else => false,
    };
}

/// A prefix or a suffix of East Asian width A, F or W - ICU's list of
/// them - which Chinese and Japanese broken loosely let a line break
/// after (a prefix) or before (a suffix), and which keep with a number
/// only on its other side.
fn wideSign(lb: *const LineBreaker, unit: Unit) bool {
    if (!cjkLoose(lb.tailoring)) return false;
    return switch (unit.char) {
        // Prefixes.
        0xA4, 0xB1, 0x20AC, 0x2116, 0xFE69, 0xFF04, 0xFFE1, 0xFFE5, 0xFFE6 => unit.class == .pr,
        // Suffixes.
        0xB0, 0x2030, 0x2032, 0x2033, 0x2035, 0x2103, 0x2109, 0xFE6A, 0xFF05, 0xFFE0 => unit.class == .po,
        else => false,
    };
}

/// Whether Chinese and Japanese broken loosely break between the
/// ideograph `p` and the hyphen (HH) or en dash `c`.
fn idHyphen(lb: *const LineBreaker, p: Unit, c: Unit, rules: Rules) bool {
    if (!cjkLoose(lb.tailoring)) return false;
    if (c.class != .hh and c.char != 0x2013) return false;
    return p.class == .id and !classless(lb, p, rules);
}

/// Breaking loosely as ICU does (`line_loose`), by its rules or the
/// browsers'.
fn icuLoose(lb: *const LineBreaker, rules: Rules) bool {
    return rules != .unicode and lb.tailoring.strictness == .loose;
}

/// The properties ICU 78 (Unicode 17) gives the characters whose class
/// Unicode 18 changed: the soft hyphen a BA, not an HH; the middle dots
/// U+00B7 (AI) and U+0387 (AL), not ISs; the figure dash and the en dash
/// HHs, not BAs; U+FE51 an ideograph, not a CL; U+1F7DB, U+1F7F1 to
/// U+1F7FF, U+1FAF9 and U+1FAFA - places kept for pictographs then -
/// ideographs, none of them East Asian.
fn unicode17(char: u32, p: Properties) Properties {
    return switch (char) {
        0xAD => .{ .class = .ba },
        0xB7 => .{ .class = .ai },
        0x387 => .{ .class = .al },
        0x2012, 0x2013 => .{ .class = .hh },
        0xFE51 => .{ .class = .id, .east_asian = true },
        0x1F7DB, 0x1F7F1...0x1F7FF, 0x1FAF9, 0x1FAFA => .{ .class = .id },
        else => p,
    };
}

/// LB10: a mark, or a zero width joiner, with nothing to go with is a
/// letter - U+0041's properties, none East Asian.
fn alone(unit: Unit) Unit {
    return switch (unit.class) {
        .cm, .zwj => .{ .class = .al, .char = unit.char },
        else => unit,
    };
}

/// Whether a mark after a character of this class goes with it (LB9).
fn isBase(class: Class) bool {
    return switch (class) {
        .bk, .cr, .lf, .nl, .sp, .zw => false,
        else => true,
    };
}

fn isLetter(class: Class) bool {
    return class == .al or class == .hl;
}

fn isQuote(class: Class) bool {
    return class == .qu or class == .qu_pi or class == .qu_pf;
}

fn isKorean(class: Class) bool {
    return switch (class) {
        .jl, .jv, .jt, .h2, .h3 => true,
        else => false,
    };
}

/// LB28a's `(AK | [◌] | AS)`.
fn isAksara(unit: Unit) bool {
    return unit.class == .ak or unit.class == .as or unit.char == 0x25CC;
}

/// What `keep_all` keeps together: letters, digits, ideographs, Hangul.
fn keepsTogether(class: Class) bool {
    return switch (class) {
        .al, .hl, .nu, .id, .h2, .h3, .jl, .jv, .jt => true,
        else => false,
    };
}
