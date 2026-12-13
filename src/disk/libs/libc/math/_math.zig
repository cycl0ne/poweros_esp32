// SPDX-License-Identifier: MIT
//! math.h's arithmetic, and what it says about errors: every call of
//! `math/` is a line or two around a function here.
//!
//! **Where the arithmetic comes from.** Zig's float builtins (`@sin`,
//! `@exp`, `@sqrt`, `@mulAdd` ...) and `std.math` where they have the
//! function and it is good enough; where they are not - `pow`, `tgamma`
//! and `lgamma` are tens to thousands of units in the last place off
//! there - or have none (`erf`, `erfc`, `remainder`, `remquo`), the
//! arithmetic is ported from musl and FreeBSD (`_pow.zig`, `_gamma.zig`,
//! `_erf.zig`, `_rem.zig`), each file naming its origin.
//!
//! **One precision.** Everything is computed in double precision. A
//! `float` form (`sinf`) computes in double and rounds the answer to a
//! float once (`narrow`), which is nearer the true result than float
//! arithmetic would get; the few functions that have to be exact in a
//! float's own arithmetic (`fmaf`, `fdimf`, `nextafterf`) are generic
//! here. A `long double` form (`sinl`) rounds its argument to a double
//! first (`fromLong`) and widens the answer: `long double` is 80 bits on
//! x86-64 and 128 on AArch64 and RISC-V 64, and the library computes at
//! neither.
//!
//! **Errors are errno's** (`math_errhandling` is `MATH_ERRNO`):
//! - a domain error - the function has no value there, `sqrt(-1)` -
//!   answers a NaN and sets errno to EDOM;
//! - a pole - `log(0)` - answers an infinity of the right sign and sets
//!   ERANGE;
//! - an answer too large for the type is an infinity, with ERANGE;
//! - an answer that is not 0 and too small to be anything but 0 is 0,
//!   with ERANGE; one that is only subnormal sets nothing;
//! - a NaN handed in is handed back, and is no error.
//! errno is left alone by a call that has no error, as everywhere in the
//! library. No floating-point exception flag is promised, and there is
//! no `fenv.h`: the rounding is always to nearest, ties to even.

const std = @import("std");
const math = std.math;
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _pow = @import("_pow.zig");
const _erf = @import("_erf.zig");
const _gamma = @import("_gamma.zig");
const _rem = @import("_rem.zig");

const isNan = math.isNan;
const isInf = math.isInf;
const isFinite = math.isFinite;
const inf = math.inf(f64);

fn domain(base: *LibCBase) void {
    _errno.set(base, libc.EDOM);
}

fn range(base: *LibCBase) void {
    _errno.set(base, libc.ERANGE);
}

/// What a function of one argument answered, looked at for errno: a NaN
/// from an argument that is none is a domain error, an infinity from a
/// finite argument a pole or an overflow.
fn checked(base: *LibCBase, x: f64, r: f64) f64 {
    if (isNan(r)) {
        if (!isNan(x)) domain(base);
    } else if (isInf(r) and isFinite(x)) {
        range(base);
    }
    return r;
}

/// `checked` for a function of two arguments.
fn checked2(base: *LibCBase, x: f64, y: f64, r: f64) f64 {
    if (isNan(r)) {
        if (!isNan(x) and !isNan(y)) domain(base);
    } else if (isInf(r) and isFinite(x) and isFinite(y)) {
        range(base);
    }
    return r;
}

/// A double answer as a float: rounded once, with ERANGE when it is too
/// large for a float, or too small to be anything but 0.
pub fn narrow(base: *LibCBase, r: f64) f32 {
    const f: f32 = @floatCast(r);
    if (isInf(f)) {
        if (!isInf(r)) range(base);
    } else if (f == 0 and r != 0) {
        range(base);
    }
    return f;
}

/// A long double argument as the double nearest it: one beyond a
/// double's range becomes an infinity.
pub fn fromLong(x: c_longdouble) f64 {
    return @floatCast(x);
}

// --- trigonometry ---------------------------------------------------------

pub fn sin(base: *LibCBase, x: f64) f64 {
    return checked(base, x, @sin(x));
}

pub fn cos(base: *LibCBase, x: f64) f64 {
    return checked(base, x, @cos(x));
}

pub fn tan(base: *LibCBase, x: f64) f64 {
    return checked(base, x, @tan(x));
}

pub fn asin(base: *LibCBase, x: f64) f64 {
    return checked(base, x, math.asin(x));
}

pub fn acos(base: *LibCBase, x: f64) f64 {
    return checked(base, x, math.acos(x));
}

pub fn atan(_: *LibCBase, x: f64) f64 {
    return math.atan(x);
}

pub fn atan2(_: *LibCBase, y: f64, x: f64) f64 {
    return math.atan2(y, x);
}

// --- hyperbolic functions ---------------------------------------------------

pub fn sinh(base: *LibCBase, x: f64) f64 {
    return checked(base, x, math.sinh(x));
}

pub fn cosh(base: *LibCBase, x: f64) f64 {
    return checked(base, x, math.cosh(x));
}

pub fn tanh(_: *LibCBase, x: f64) f64 {
    return math.tanh(x);
}

pub fn asinh(_: *LibCBase, x: f64) f64 {
    return math.asinh(x);
}

pub fn acosh(base: *LibCBase, x: f64) f64 {
    // `std.math.acosh` answers a number for some arguments below 1,
    // where there is none.
    if (x < 1) {
        domain(base);
        return math.nan(f64);
    }
    return math.acosh(x);
}

pub fn atanh(base: *LibCBase, x: f64) f64 {
    return checked(base, x, math.atanh(x));
}

// --- exponentials and logarithms ----------------------------------------------

/// `r` as the answer of an exponential of the finite or infinite `x`:
/// an overflow, or an answer of 0 that is none, is a range error.
fn exponential(base: *LibCBase, x: f64, r: f64) f64 {
    if (r == 0 and !isInf(x)) range(base);
    return checked(base, x, r);
}

pub fn exp(base: *LibCBase, x: f64) f64 {
    return exponential(base, x, @exp(x));
}

pub fn exp2(base: *LibCBase, x: f64) f64 {
    return exponential(base, x, @exp2(x));
}

pub fn expm1(base: *LibCBase, x: f64) f64 {
    return checked(base, x, math.expm1(x));
}

pub fn log(base: *LibCBase, x: f64) f64 {
    return checked(base, x, @log(x));
}

/// The smallest normal double: a number above 0 and below it is
/// subnormal.
const normal_from: f64 = 0x1p-1022;

// Zig 0.16's `log10` and `log2` are wrong for a subnormal number, by
// millions of units in the last place: having scaled the number up by
// 2^54 they go on with the low half of the bits it had before (`log`
// does not). So a subnormal number is scaled here, where it is handed
// on as a normal one, and the logarithm of 2^54 taken off again. For
// `log10` that is 54 * log10(2) in two parts: 16.25, which the
// logarithm holds to its last bit, so that taking it off is exact, and
// the rest.

pub fn log10(base: *LibCBase, x: f64) f64 {
    if (x > 0 and x < normal_from) return (@log10(x * 0x1p54) - 16.25) - 0.005619765854984541541900315122623445;
    return checked(base, x, @log10(x));
}

pub fn log2(base: *LibCBase, x: f64) f64 {
    if (x > 0 and x < normal_from) return @log2(x * 0x1p54) - 54;
    return checked(base, x, @log2(x));
}

pub fn log1p(base: *LibCBase, x: f64) f64 {
    return checked(base, x, math.log1p(x));
}

// --- a number's exponent and mantissa -------------------------------------------

/// What `ilogb` answers for 0, and for a NaN: `math.h`'s FP_ILOGB0 and
/// FP_ILOGBNAN.
pub const ilogb_zero = libc.FP_ILOGB0;
pub const ilogb_nan = libc.FP_ILOGBNAN;

pub fn frexp(_: *LibCBase, x: f64, exponent: *c_int) f64 {
    if (x == 0 or !isFinite(x)) {
        exponent.* = 0;
        return x;
    }
    const parts = math.frexp(x);
    exponent.* = parts.exponent;
    return parts.significand;
}

pub fn ilogb(base: *LibCBase, x: f64) c_int {
    if (x == 0 or !isFinite(x)) {
        domain(base);
        if (x == 0) return ilogb_zero;
        return if (isNan(x)) ilogb_nan else math.maxInt(c_int);
    }
    return math.ilogb(x);
}

pub fn logb(base: *LibCBase, x: f64) f64 {
    if (x == 0) {
        range(base);
        return -inf;
    }
    if (isNan(x)) return x;
    if (isInf(x)) return inf;
    return @floatFromInt(math.ilogb(x));
}

pub fn modf(_: *LibCBase, x: f64, whole: *f64) f64 {
    if (isInf(x)) {
        whole.* = x;
        return math.copysign(@as(f64, 0), x);
    }
    const cut = @trunc(x);
    whole.* = cut;
    // The fraction of a whole number has the number's sign: -0 for -3.
    return math.copysign(x - cut, x);
}

pub fn scalbn(base: *LibCBase, x: f64, n: c_int) f64 {
    // A zero is a zero whatever it is multiplied by: `std.math.scalbn`
    // makes an infinity of it for a large power.
    if (x == 0 or !isFinite(x)) return x;
    const r = math.scalbn(x, n);
    if (isInf(r) or r == 0) range(base);
    return r;
}

pub fn scalbln(base: *LibCBase, x: f64, n: c_long) f64 {
    // An exponent beyond an int's range is beyond any double's.
    return scalbn(base, x, @intCast(math.clamp(n, math.minInt(c_int), math.maxInt(c_int))));
}

// --- powers and roots ---------------------------------------------------------

pub fn sqrt(base: *LibCBase, x: f64) f64 {
    return checked(base, x, @sqrt(x));
}

pub fn cbrt(_: *LibCBase, x: f64) f64 {
    return math.cbrt(x);
}

pub fn fabs(_: *LibCBase, x: f64) f64 {
    return @abs(x);
}

pub fn hypot(base: *LibCBase, x: f64, y: f64) f64 {
    // An infinity wins over a NaN: the length is infinite whatever the
    // other side is.
    if (isInf(x) or isInf(y)) return inf;
    return checked2(base, x, y, math.hypot(x, y));
}

pub fn pow(base: *LibCBase, x: f64, y: f64) f64 {
    const r = _pow.pow(x, y);
    // An answer of 0 from a base that is not 0: too small for the type.
    if (r == 0 and x != 0 and isFinite(x) and isFinite(y)) range(base);
    return checked2(base, x, y, r);
}

// --- the error and gamma functions -----------------------------------------------

pub fn erf(_: *LibCBase, x: f64) f64 {
    return _erf.erf(x);
}

pub fn erfc(base: *LibCBase, x: f64) f64 {
    const r = _erf.erfc(x);
    if (r == 0 and isFinite(x)) range(base);
    return r;
}

pub fn lgamma(base: *LibCBase, x: f64) f64 {
    var sign: c_int = 0;
    return checked(base, x, _gamma.lgamma(x, &sign));
}

pub fn tgamma(base: *LibCBase, x: f64) f64 {
    const r = _gamma.tgamma(x);
    if (r == 0 and isFinite(x)) range(base);
    return checked(base, x, r);
}

// --- to a whole number -----------------------------------------------------------

pub fn ceil(_: *LibCBase, x: f64) f64 {
    return @ceil(x);
}

pub fn floor(_: *LibCBase, x: f64) f64 {
    return @floor(x);
}

pub fn trunc(_: *LibCBase, x: f64) f64 {
    return @trunc(x);
}

pub fn round(_: *LibCBase, x: f64) f64 {
    return @round(x);
}

/// 2^52: from here on every double is a whole number.
const whole_from: f64 = 0x1p52;

/// x rounded to a whole number, a tie to the even one: the sum with 2^52
/// has no bits for a fraction, and the processor rounds it as it rounds
/// everything.
fn toEven(x: f64) f64 {
    const magnitude = @abs(x);
    // Whole already, an infinity, or a NaN.
    if (!(magnitude < whole_from)) return x;
    const rounded = (magnitude + whole_from) - whole_from;
    // The sign put back, so that -0.3 is -0.
    return math.copysign(rounded, x);
}

pub fn rint(_: *LibCBase, x: f64) f64 {
    return toEven(x);
}

/// A whole number in a double as a long: a domain error, and the
/// nearest limit, for one beyond a long; 0 for a NaN.
fn toLong(base: *LibCBase, r: f64) c_long {
    // 2^63 is the first double beyond a long, -2^63 the last within.
    if (r >= -0x1p63 and r < 0x1p63) return @intFromFloat(r);
    domain(base);
    if (isNan(r)) return 0;
    return if (r < 0) math.minInt(c_long) else math.maxInt(c_long);
}

pub fn lrint(base: *LibCBase, x: f64) c_long {
    return toLong(base, toEven(x));
}

pub fn lround(base: *LibCBase, x: f64) c_long {
    return toLong(base, @round(x));
}

// --- remainders -------------------------------------------------------------------

pub fn fmod(base: *LibCBase, x: f64, y: f64) f64 {
    return checked2(base, x, y, _rem.fmod(x, y));
}

pub fn remquo(base: *LibCBase, x: f64, y: f64, quotient: *c_int) f64 {
    return checked2(base, x, y, _rem.remquo(x, y, quotient));
}

pub fn remainder(base: *LibCBase, x: f64, y: f64) f64 {
    var quotient: c_int = 0;
    return remquo(base, x, y, &quotient);
}

// --- signs, neighbours, the larger and the smaller ---------------------------------------

pub fn copysign(_: *LibCBase, x: f64, y: f64) f64 {
    return math.copysign(x, y);
}

pub fn nan(_: *LibCBase, _: [*:0]const u8) f64 {
    return math.nan(f64);
}

/// The number of type `T` next to `x`, the greater one for `up`. From 0
/// it is the smallest number there is, of either sign. From the largest
/// number it is an infinity, and a range error.
fn neighbour(comptime T: type, base: *LibCBase, x: T, up: bool) T {
    const Bits = std.meta.Int(.unsigned, @bitSizeOf(T));
    const sign_bit: Bits = 1 << (@bitSizeOf(T) - 1);
    var bits: Bits = @bitCast(x);
    if (bits << 1 == 0) {
        bits = if (up) 1 else sign_bit | 1;
    } else if ((bits & sign_bit == 0) == up) {
        bits += 1;
    } else {
        bits -= 1;
    }
    const r: T = @bitCast(bits);
    if (isInf(r)) range(base);
    return r;
}

pub fn nextafter(comptime T: type, base: *LibCBase, x: T, y: T) T {
    if (isNan(x) or isNan(y)) return math.nan(T);
    if (x == y) return y;
    return neighbour(T, base, x, y > x);
}

pub fn nexttoward(comptime T: type, base: *LibCBase, x: T, y: c_longdouble) T {
    if (isNan(x) or isNan(y)) return math.nan(T);
    const wide: c_longdouble = x;
    if (wide == y) return @floatCast(y);
    return neighbour(T, base, x, y > wide);
}

pub fn fdim(comptime T: type, base: *LibCBase, x: T, y: T) T {
    if (isNan(x)) return x;
    if (isNan(y)) return y;
    if (x <= y) return 0;
    const r = x - y;
    if (isInf(r) and isFinite(x) and isFinite(y)) range(base);
    return r;
}

pub fn fmax(_: *LibCBase, x: f64, y: f64) f64 {
    if (isNan(x)) return y;
    if (isNan(y)) return x;
    // Of the two zeros the positive one is the larger.
    if (math.signbit(x) != math.signbit(y)) return if (math.signbit(x)) y else x;
    return if (x < y) y else x;
}

pub fn fmin(_: *LibCBase, x: f64, y: f64) f64 {
    if (isNan(x)) return y;
    if (isNan(y)) return x;
    if (math.signbit(x) != math.signbit(y)) return if (math.signbit(x)) x else y;
    return if (x < y) x else y;
}

pub fn fma(comptime T: type, base: *LibCBase, x: T, y: T, z: T) T {
    const r = @mulAdd(T, x, y, z);
    if (isNan(r)) {
        if (!isNan(x) and !isNan(y) and !isNan(z)) domain(base);
    } else if (isInf(r) and isFinite(x) and isFinite(y) and isFinite(z)) {
        range(base);
    }
    return r;
}
