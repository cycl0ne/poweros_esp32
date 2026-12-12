// SPDX-License-Identifier: MIT
//! A double as its two 32-bit words, for the arithmetic ported from
//! fdlibm (`_pow.zig`, `_erf.zig`, `_gamma.zig`), which reads and writes
//! the half with the sign and the exponent and the half without.

/// The half of a double that holds its sign, its exponent and the top 20
/// bits of its mantissa.
pub fn highWord(x: f64) u32 {
    return @truncate(@as(u64, @bitCast(x)) >> 32);
}

/// The low 32 bits of a double's mantissa.
pub fn lowWord(x: f64) u32 {
    return @truncate(@as(u64, @bitCast(x)));
}

/// `x` with its high word replaced.
pub fn withHigh(x: f64, high: u32) f64 {
    return @bitCast(@as(u64, high) << 32 | lowWord(x));
}

/// `x` with its low word replaced.
pub fn withLow(x: f64, low: u32) f64 {
    return @bitCast(@as(u64, highWord(x)) << 32 | low);
}
