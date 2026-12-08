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
//! letters round it. Where a line must break it must, however tailored.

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

/// The next place a line may or must break at; null after the end.
pub fn next(lb: *LineBreaker) ?Break {
    if (lb.tailoring.strictness == .anywhere) return nextCluster(lb);
    while (lb.at < lb.text.len) {
        const start = lb.at;
        const read = utf8.read(lb.text[start..]);
        lb.at += read.length;
        switch (take(lb, resolved(read.char, lb.tailoring))) {
            .none => {},
            .allowed => return .{ .at = start, .mandatory = false },
            .mandatory => return .{ .at = start, .mandatory = true },
        }
    }
    return end(lb);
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

/// Decides before the character `char`, then takes it.
fn take(lb: *LineBreaker, char: Unit) Decision {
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
        decision = soft(lb, before, alone(char));
    }
    if (decision == .allowed and lb.tailoring.word_break == .keep_all and keepsTogether(before.class) and keepsTogether(alone(char).class)) decision = .none;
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
fn soft(lb: *const LineBreaker, p: Unit, c: Unit) Decision {
    const pc = p.class;
    const cc = c.class;
    const unspaced: Class = if (lb.unspaced) |u| u.class else .sp;
    // LB11, LB12, LB12a.
    if (cc == .wj or pc == .wj or pc == .gl) return .none;
    if (cc == .gl and pc != .sp and pc != .hy and pc != .hh) return .none;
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
        const after = peek(lb, lb.at, cc) orelse return .none;
        switch (after.unit.class) {
            .sp, .gl, .wj, .cl, .qu, .qu_pi, .qu_pf, .cp, .ex, .is, .sy, .bk, .cr, .lf, .nl, .zw => return .none,
            else => {},
        }
    }
    // LB15c, LB15d.
    if (pc == .sp and cc == .is) {
        if (peek(lb, lb.at, cc)) |after| {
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
        const after = peek(lb, lb.at, cc) orelse return .none;
        if (!after.unit.east_asian) return .none;
    }
    if (isQuote(pc)) {
        if (!c.east_asian) return .none;
        const pp = lb.before_that orelse return .none;
        if (!pp.east_asian) return .none;
    }
    // LB20.
    if (cc == .cb or pc == .cb) return .allowed;
    // LB20a.
    if ((cc == .al or cc == .hl) and (pc == .hy or pc == .hh)) {
        const pp = lb.before_that orelse return .none;
        switch (pp.class) {
            .bk, .cr, .lf, .nl, .sp, .zw, .cb, .gl => return .none,
            else => {},
        }
    }
    // LB21.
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
    if (cc == .in) return .none;
    // LB23, LB23a, LB24.
    if (isLetter(pc) and cc == .nu) return .none;
    if (pc == .nu and isLetter(cc)) return .none;
    if (pc == .pr and (cc == .id or cc == .eb or cc == .em)) return .none;
    if ((pc == .id or pc == .eb or pc == .em) and cc == .po) return .none;
    if ((pc == .pr or pc == .po) and isLetter(cc)) return .none;
    if (isLetter(pc) and (cc == .pr or cc == .po)) return .none;
    // LB25.
    if ((cc == .po or cc == .pr) and lb.number != .none) return .none;
    if (pc == .po or pc == .pr) {
        if (cc == .nu) return .none;
        if (cc == .op) {
            if (peek(lb, lb.at, cc)) |after| {
                if (after.unit.class == .nu) return .none;
                if (after.unit.class == .is) {
                    if (peek(lb, after.end, .is)) |then| {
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
    if (isKorean(pc) and cc == .po) return .none;
    if (pc == .pr and isKorean(cc)) return .none;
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
        if (peek(lb, lb.at, cc)) |after| {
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
fn peek(lb: *const LineBreaker, from: usize, base: Class) ?Peeked {
    var at = from;
    while (at < lb.text.len) {
        const read = utf8.read(lb.text[at..]);
        const unit = resolved(read.char, lb.tailoring);
        if ((unit.class == .cm or unit.class == .zwj) and isBase(base)) {
            at += read.length;
            continue;
        }
        return .{ .unit = alone(unit), .end = at + read.length };
    }
    return null;
}

/// What the rules see of `char` by itself: its class resolved (LB1) and
/// tailored.
fn resolved(char: u32, tailoring: Tailoring) Unit {
    const p = properties(char);
    var unit: Unit = .{ .class = p.class, .east_asian = p.east_asian, .reserved_pictograph = p.reserved_pictograph, .char = char };
    unit.class = switch (p.class) {
        .ai, .sg, .xx, .sa => .al,
        .cj => if (tailoring.strictness == .strict) .ns else .id,
        else => p.class,
    };
    if (char == 0xAD and !tailoring.soft_hyphens) unit.class = .cm;
    if (tailoring.strictness != .strict) {
        // The wave dash and the double hyphen of kana.
        if (char == 0x301C or char == 0x30A0) unit.class = .id;
    }
    if (tailoring.strictness == .loose) {
        switch (char) {
            // The iteration marks.
            0x3005, 0x303B, 0x309D, 0x309E, 0x30FD, 0x30FE => unit.class = .id,
            else => {},
        }
        if (unit.class == .in) unit.class = .id;
    }
    if (tailoring.word_break == .break_all) {
        switch (unit.class) {
            .al, .hl, .nu => unit.class = .id,
            else => {},
        }
    }
    return unit;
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
