// SPDX-License-Identifier: MIT
//! MathML's length attributes (MathML Core's 2.1.5, since 1.53): a CSS
//! `<length-percentage>` written alone - a number and a unit of CSS's,
//! a percentage, or a zero -, as Chrome reads one (`ParseMathLength`):
//! no `calc()`, no number without a unit but 0, no named space, white
//! space around it passed over as CSS's tokens pass it. What decides
//! whether an attribute is a presentational hint (`hints.mathOf`), and
//! how the layout reads it (`operators.lengthOf`, which resolves the
//! unit): one reading of a MathML length for both.

const std = @import("std");
const ascii = std.ascii;
const numeral = @import("numeral");

/// A length's unit: one of CSS's - its name in `units` -, or a
/// percentage.
pub const Unit = enum { length, percent };

pub const Length = struct {
    value: f32,
    unit: Unit,
};

/// CSS Values 4's absolute, font-relative, viewport and container units.
const units = [_][]const u8{
    "px",    "cm",    "mm",    "q",    "in",  "pt",    "pc",
    "em",    "rem",   "ex",    "rex",  "cap", "rcap",  "ch",
    "rch",   "ic",    "ric",   "lh",   "rlh", "vw",    "vh",
    "vi",    "vb",    "vmin",  "vmax", "svw", "svh",   "svi",
    "svb",   "svmin", "svmax", "lvw",  "lvh", "lvi",   "lvb",
    "lvmin", "lvmax", "dvw",   "dvh",  "dvi", "dvb",   "dvmin",
    "dvmax", "cqw",   "cqh",   "cqi",  "cqb", "cqmin", "cqmax",
};

/// CSS's white space.
pub const space = " \t\n\r\x0c";

/// `text` as a length or a percentage; null where it is none.
pub fn parse(whole: []const u8) ?Length {
    const text = std.mem.trim(u8, whole, space);
    var at: usize = 0;
    if (at < text.len and (text[at] == '+' or text[at] == '-')) at += 1;
    const digits_from = at;
    while (at < text.len and ascii.isDigit(text[at])) at += 1;
    var digits = at - digits_from;
    if (at < text.len and text[at] == '.') {
        at += 1;
        const from = at;
        while (at < text.len and ascii.isDigit(text[at])) at += 1;
        if (at == from) return null;
        digits += at - from;
    }
    if (digits == 0) return null;
    // An exponent, where a digit follows it.
    if (at + 1 < text.len and (text[at] == 'e' or text[at] == 'E')) {
        var e = at + 1;
        if (e < text.len and (text[e] == '+' or text[e] == '-')) e += 1;
        if (e < text.len and ascii.isDigit(text[e])) {
            while (e < text.len and ascii.isDigit(text[e])) e += 1;
            at = e;
        }
    }
    const value = numeral.readSingle(text[0..at]) orelse return null;
    const rest = text[at..];
    if (rest.len == 0) {
        // A number alone is a length where it is zero.
        if (value != 0) return null;
        return .{ .value = 0, .unit = .length };
    }
    if (rest.len == 1 and rest[0] == '%') return .{ .value = value, .unit = .percent };
    for (units) |u| {
        if (ascii.eqlIgnoreCase(rest, u)) return .{ .value = value, .unit = .length };
    }
    return null;
}

test "MathML lengths read as Chrome reads them" {
    const t = std.testing;
    try t.expectEqual(Length{ .value = 2, .unit = .length }, parse("2em").?);
    try t.expectEqual(Length{ .value = 0.5, .unit = .length }, parse(".5EX").?);
    try t.expectEqual(Length{ .value = -3, .unit = .length }, parse("-3px").?);
    try t.expectEqual(Length{ .value = 11, .unit = .length }, parse("11rlh").?);
    try t.expectEqual(Length{ .value = 150, .unit = .percent }, parse("150%").?);
    try t.expectEqual(Length{ .value = 0, .unit = .length }, parse("0").?);
    try t.expect(parse("3") == null);
    try t.expectEqual(Length{ .value = 2, .unit = .length }, parse(" 2em\n").?);
    try t.expect(parse("2foo") == null);
    try t.expect(parse("2 em") == null);
    try t.expect(parse("thin") == null);
    try t.expect(parse("calc(1px)") == null);
    try t.expect(parse("1.px") == null);
}
