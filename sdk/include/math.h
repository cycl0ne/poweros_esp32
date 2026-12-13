/* SPDX-License-Identifier: MIT */
/*
 * math.h: C99's mathematics, in double, float (...f) and long double
 * (...l).
 *
 * Where each call is: every function is a call of libc.library (since
 * 1.1); the classifying and comparing macros (fpclassify, isnan,
 * isgreater ...) and the constants are the compiler's own and cost no
 * call.
 *
 * How exact: the answers are computed in double. sqrt, fma and what only
 * moves bits or digits - the roundings, fmod, remainder, remquo, frexp,
 * modf, scalbn, ldexp, logb, ilogb, copysign, nextafter, fdim, fmax,
 * fmin, fabs - are exact or rounded right. The others stay within a few
 * units in the last place of the true answer; each call's contract in
 * the library states its bound (1 for most; 2 for atan2, hypot and the
 * hyperbolic functions but tanh, 3 for tanh and lgamma, 4 for erfc, 10
 * for tgamma). The float forms compute in double and round once. The
 * long double forms round their argument to a double and answer a
 * double, widened: a long double of 80 bits (x86-64) or 128 bits
 * (AArch64, RISC-V) gets a double's 53 bits of it and a double's range.
 *
 * Errors: math_errhandling is MATH_ERRNO. Outside a function's domain
 * the answer is a NaN and errno EDOM (sqrt(-1), log(-1), acos(2)); at a
 * pole, an infinity and ERANGE (log(0), atanh(1), tgamma(0)); beyond the
 * type, an infinity or a 0 and ERANGE (exp(710), exp(-746)). A subnormal
 * answer sets nothing, a NaN handed in comes back and sets nothing.
 * lrint and lround of a number no long holds answer the nearest limit
 * and EDOM. No call raises a floating-point exception flag, and there is
 * no fenv.h: rounding is to nearest, ties to even, throughout. So
 * nearbyint is rint under a second name.
 *
 * long and long long are both 64 bits wide: llrint and llround are the
 * library's lrint and lround under a second name. ldexp is scalbn.
 *
 * Not here: signgam and lgamma_r (the sign of gamma is tgamma's to
 * tell), the Bessel functions (j0, y0 ...) and <tgmath.h>, which the
 * compiler carries. FP_ILOGB0 and FP_ILOGBNAN are sdk/libs/libc/libc.zig's.
 */
#ifndef _MATH_H
#define _MATH_H

#ifdef __cplusplus
extern "C" {
#endif

/* The types an expression of float or double is evaluated in: their own. */
typedef float float_t;
typedef double double_t;

#define HUGE_VAL        (__builtin_huge_val())
#define HUGE_VALF       (__builtin_huge_valf())
#define HUGE_VALL       (__builtin_huge_vall())
#define INFINITY        (__builtin_inff())
#define NAN             (__builtin_nanf(""))

/* What fpclassify answers. */
#define FP_NAN          0
#define FP_INFINITE     1
#define FP_ZERO         2
#define FP_SUBNORMAL    3
#define FP_NORMAL       4

/* What ilogb answers for 0 and for a NaN: INT_MIN and INT_MAX. */
#define FP_ILOGB0       (-2147483647 - 1)
#define FP_ILOGBNAN     2147483647

#define MATH_ERRNO      1
#define MATH_ERREXCEPT  2
#define math_errhandling MATH_ERRNO

/* What kind of number: for a float, a double or a long double alike. */
#define fpclassify(x)   __builtin_fpclassify(FP_NAN, FP_INFINITE, FP_NORMAL, FP_SUBNORMAL, FP_ZERO, (x))
#define isfinite(x)     __builtin_isfinite(x)
#define isinf(x)        __builtin_isinf(x)
#define isnan(x)        __builtin_isnan(x)
#define isnormal(x)     __builtin_isnormal(x)
#define signbit(x)      __builtin_signbit(x)

/* Comparisons that a NaN does not disturb: false with one, and quiet. */
#define isgreater(x, y)         __builtin_isgreater((x), (y))
#define isgreaterequal(x, y)    __builtin_isgreaterequal((x), (y))
#define isless(x, y)            __builtin_isless((x), (y))
#define islessequal(x, y)       __builtin_islessequal((x), (y))
#define islessgreater(x, y)     __builtin_islessgreater((x), (y))
#define isunordered(x, y)       __builtin_isunordered((x), (y))

/* POSIX's constants, to a double's last digit and beyond. */
#define M_E             2.7182818284590452354   /* e */
#define M_LOG2E         1.4426950408889634074   /* log2(e) */
#define M_LOG10E        0.43429448190325182765  /* log10(e) */
#define M_LN2           0.69314718055994530942  /* ln(2) */
#define M_LN10          2.30258509299404568402  /* ln(10) */
#define M_PI            3.14159265358979323846  /* pi */
#define M_PI_2          1.57079632679489661923  /* pi / 2 */
#define M_PI_4          0.78539816339744830962  /* pi / 4 */
#define M_1_PI          0.31830988618379067154  /* 1 / pi */
#define M_2_PI          0.63661977236758134308  /* 2 / pi */
#define M_2_SQRTPI      1.12837916709551257390  /* 2 / sqrt(pi) */
#define M_SQRT2         1.41421356237309504880  /* sqrt(2) */
#define M_SQRT1_2       0.70710678118654752440  /* 1 / sqrt(2) */

double acos(double x);
float acosf(float x);
long double acosl(long double x);
double asin(double x);
float asinf(float x);
long double asinl(long double x);
double atan(double x);
float atanf(float x);
long double atanl(long double x);
double atan2(double y, double x);
float atan2f(float y, float x);
long double atan2l(long double y, long double x);
double cos(double x);
float cosf(float x);
long double cosl(long double x);
double sin(double x);
float sinf(float x);
long double sinl(long double x);
double tan(double x);
float tanf(float x);
long double tanl(long double x);
double acosh(double x);
float acoshf(float x);
long double acoshl(long double x);
double asinh(double x);
float asinhf(float x);
long double asinhl(long double x);
double atanh(double x);
float atanhf(float x);
long double atanhl(long double x);
double cosh(double x);
float coshf(float x);
long double coshl(long double x);
double sinh(double x);
float sinhf(float x);
long double sinhl(long double x);
double tanh(double x);
float tanhf(float x);
long double tanhl(long double x);
double exp(double x);
float expf(float x);
long double expl(long double x);
double exp2(double x);
float exp2f(float x);
long double exp2l(long double x);
double expm1(double x);
float expm1f(float x);
long double expm1l(long double x);
double frexp(double x, int *exponent);
float frexpf(float x, int *exponent);
long double frexpl(long double x, int *exponent);
int ilogb(double x);
int ilogbf(float x);
int ilogbl(long double x);
double log(double x);
float logf(float x);
long double logl(long double x);
double log10(double x);
float log10f(float x);
long double log10l(long double x);
double log2(double x);
float log2f(float x);
long double log2l(long double x);
double log1p(double x);
float log1pf(float x);
long double log1pl(long double x);
double logb(double x);
float logbf(float x);
long double logbl(long double x);
double modf(double x, double *whole);
float modff(float x, float *whole);
long double modfl(long double x, long double *whole);
double scalbn(double x, int n);
float scalbnf(float x, int n);
long double scalbnl(long double x, int n);
double ldexp(double x, int n);
float ldexpf(float x, int n);
long double ldexpl(long double x, int n);
double scalbln(double x, long n);
float scalblnf(float x, long n);
long double scalblnl(long double x, long n);
double sqrt(double x);
float sqrtf(float x);
long double sqrtl(long double x);
double cbrt(double x);
float cbrtf(float x);
long double cbrtl(long double x);
double fabs(double x);
float fabsf(float x);
long double fabsl(long double x);
double hypot(double x, double y);
float hypotf(float x, float y);
long double hypotl(long double x, long double y);
double pow(double x, double y);
float powf(float x, float y);
long double powl(long double x, long double y);
double erf(double x);
float erff(float x);
long double erfl(long double x);
double erfc(double x);
float erfcf(float x);
long double erfcl(long double x);
double lgamma(double x);
float lgammaf(float x);
long double lgammal(long double x);
double tgamma(double x);
float tgammaf(float x);
long double tgammal(long double x);
double ceil(double x);
float ceilf(float x);
long double ceill(long double x);
double floor(double x);
float floorf(float x);
long double floorl(long double x);
double trunc(double x);
float truncf(float x);
long double truncl(long double x);
double round(double x);
float roundf(float x);
long double roundl(long double x);
double rint(double x);
float rintf(float x);
long double rintl(long double x);
double nearbyint(double x);
float nearbyintf(float x);
long double nearbyintl(long double x);
long lrint(double x);
long lrintf(float x);
long lrintl(long double x);
long long llrint(double x);
long long llrintf(float x);
long long llrintl(long double x);
long lround(double x);
long lroundf(float x);
long lroundl(long double x);
long long llround(double x);
long long llroundf(float x);
long long llroundl(long double x);
double fmod(double x, double y);
float fmodf(float x, float y);
long double fmodl(long double x, long double y);
double remainder(double x, double y);
float remainderf(float x, float y);
long double remainderl(long double x, long double y);
double remquo(double x, double y, int *quotient);
float remquof(float x, float y, int *quotient);
long double remquol(long double x, long double y, int *quotient);
double copysign(double x, double y);
float copysignf(float x, float y);
long double copysignl(long double x, long double y);
double nan(const char *tag);
float nanf(const char *tag);
long double nanl(const char *tag);
double nextafter(double x, double y);
float nextafterf(float x, float y);
long double nextafterl(long double x, long double y);
double nexttoward(double x, long double y);
float nexttowardf(float x, long double y);
long double nexttowardl(long double x, long double y);
double fdim(double x, double y);
float fdimf(float x, float y);
long double fdiml(long double x, long double y);
double fmax(double x, double y);
float fmaxf(float x, float y);
long double fmaxl(long double x, long double y);
double fmin(double x, double y);
float fminf(float x, float y);
long double fminl(long double x, long double y);
double fma(double x, double y, double z);
float fmaf(float x, float y, float z);
long double fmal(long double x, long double y, long double z);

#ifdef __cplusplus
}
#endif

#endif /* _MATH_H */
