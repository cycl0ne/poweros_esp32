// SPDX-License-Identifier: MIT
//! What a character is, for `ctype/`'s calls: the classes of the "C"
//! locale, which are ASCII's. Nothing above 127 is in any of them.
//!
//! C hands these calls an `int` that is a byte's value (0 to 255) or
//! `EOF`. Anything else - `EOF`, a negative `char` passed without a
//! cast, a number above 255 - is in no class either: a wrong input gets
//! an answer, not a read outside a table.

/// Whether `c` is one of the bytes `low` to `high`.
pub fn in(c: c_int, low: u8, high: u8) bool {
    return c >= low and c <= high;
}

pub fn upper(c: c_int) bool {
    return in(c, 'A', 'Z');
}

pub fn lower(c: c_int) bool {
    return in(c, 'a', 'z');
}

pub fn digit(c: c_int) bool {
    return in(c, '0', '9');
}

/// A character that is printed and is not the space.
pub fn graphic(c: c_int) bool {
    return in(c, 0x21, 0x7E);
}
