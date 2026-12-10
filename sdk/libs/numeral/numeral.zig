// SPDX-License-Identifier: MIT
//! numeral.library's types: numbers written as text and read back from
//! it - a double to its digits in any radix from 2 to 36, and digits to
//! the double nearest them.
//!
//! **Written** (`FormatDouble`) a number is by default as few digits as
//! read back as the same double, the way ECMAScript writes a number:
//! plainly from 10^-6 up to 10^21, with an exponent outside that
//! (`1e+21`, `1.5e-7`), `NaN`, `Infinity` and `-Infinity` as words.
//! `NUMERALF_PRECISION` asks for a number of significant digits instead,
//! `NUMERALF_FRACTION` for a number of digits after the point; both
//! round a tie away from zero, or with `NUMERALF_TIEEVEN` to the even
//! digit as C's `printf` does (since 1.3). With `NUMERALF_SINGLE` the
//! number is a float (f32) widened, and the fewest digits are those
//! that read back as the same float (since 1.3). A radix other than 10
//! writes its digits with the letters `a` to `z`, and its exponent
//! after `p` (radix 2, 4, 8 and 16, an exponent of two) or `@`.
//!
//! **Read** (`ParseDouble`) a text gives the double nearest it, a tie
//! to the even one - with `NUMERALPF_SINGLE` the float nearest it,
//! widened (since 1.3): an optional sign, digits with or without a
//! point, and an exponent; `Infinity`; and with a radix of 0, `0x`
//! before hex digits. The text needs no NUL; where the number ends is
//! handed back.
//!
//! **A whole number** of 64 bits (`FormatInteger`) is written as its
//! digits in any radix, with a `-` before it where `NUMERALIF_SIGNED`
//! reads it as signed and it is below zero.

pub const NUMERALNAME = "numeral.library";

// --- how a number is written -----------------------------------------------

/// As few digits as read back as the same double; the default.
pub const NUMERALF_SHORTEST: u32 = 0 << 0;
/// `digits` significant digits, 1 to `NUMERAL_MAXDIGITS`.
pub const NUMERALF_PRECISION: u32 = 1 << 0;
/// `digits` digits after the point, 0 to `NUMERAL_MAXDIGITS`, and never
/// an exponent.
pub const NUMERALF_FRACTION: u32 = 2 << 0;
/// The bits that choose one of the three.
pub const NUMERALF_FORMAT: u32 = 3 << 0;

/// An exponent where the number is below 10^-6, or past 10^21 or its
/// precision; the default.
pub const NUMERALF_AUTOEXPONENT: u32 = 0 << 2;
/// Always an exponent, one digit before the point.
pub const NUMERALF_EXPONENT: u32 = 1 << 2;
/// Never an exponent: every zero written out.
pub const NUMERALF_NOEXPONENT: u32 = 2 << 2;
/// The bits that choose one of the three.
pub const NUMERALF_EXPONENTS: u32 = 3 << 2;

/// Minus zero written `-0`, not `0`.
pub const NUMERALF_MINUSZERO: u32 = 1 << 4;

/// The value is a float (f32) widened to a double: `NUMERALF_SHORTEST`
/// writes as few digits as read back as the same float. Since 1.3.
pub const NUMERALF_SINGLE: u32 = 1 << 5;

/// With `NUMERALF_PRECISION` and `NUMERALF_FRACTION`, a tie - the value
/// exactly halfway between two numbers of the digits asked for - rounds
/// to the one whose last digit is even, as C's `printf` rounds it, not
/// away from zero. Since 1.3.
pub const NUMERALF_TIEEVEN: u32 = 1 << 6;

/// The most digits `NUMERALF_PRECISION` and `NUMERALF_FRACTION` write.
pub const NUMERAL_MAXDIGITS: u32 = 101;

// --- how a text is read ----------------------------------------------------

/// A whole number alone: no point, no exponent, no `Infinity`.
pub const NUMERALPF_INTEGER: u32 = 1 << 0;
/// With a radix of 0, `0o` before octal and `0b` before binary digits,
/// as well as `0x` before hex.
pub const NUMERALPF_PREFIXES: u32 = 1 << 1;
/// With a radix of 0, a 0 before octal digits makes them octal: `017`
/// is 15, `019` still 19.
pub const NUMERALPF_LEGACYOCTAL: u32 = 1 << 2;
/// `_` between two digits is passed over: `1_000_000`.
pub const NUMERALPF_UNDERSCORES: u32 = 1 << 3;
/// The float (f32) nearest the text, rounded once from its digits -
/// not the double nearest it rounded again -, handed back widened to a
/// double. Since 1.3.
pub const NUMERALPF_SINGLE: u32 = 1 << 4;

// --- how a whole number is written ------------------------------------------

/// The value is a signed 64-bit number, written with a `-` where it is
/// below zero; without it the value is unsigned.
pub const NUMERALIF_SIGNED: u32 = 1 << 0;
