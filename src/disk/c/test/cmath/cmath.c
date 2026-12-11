/* SPDX-License-Identifier: MIT */
/*
 * cmath: math.h as a C program sees it - the three forms of every
 * function through the library's jump table (a float, a double and a
 * long double each travel their own way to a call), the macros and
 * constants the compiler answers, the second names, and errno. How
 * exact each function is, is the host tests' to say
 * (src/disk/libs/libc/tests/math.zig); here a few known values each,
 * held to the bound the call states. One line for each check that
 * fails, a summary, and the number of failed checks as the return code.
 */
#include <errno.h>
#include <float.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

#include "../ccheck/check.h"

/* A number the compiler cannot know: what is computed with it is
 * computed by the library, at run time. */
static double d(double x)
{
    volatile double hidden = x;

    return hidden;
}

static float f(float x)
{
    volatile float hidden = x;

    return hidden;
}

static long double l(long double x)
{
    volatile long double hidden = x;

    return hidden;
}

/* Within so many units in the last place of a double. */
static int near(double got, double wanted, int units)
{
    double unit = wanted == 0 ? DBL_MIN : fabs(wanted) * DBL_EPSILON;

    return fabs(got - wanted) <= units * unit;
}

static int nearf(float got, float wanted)
{
    return fabsf(got - wanted) <= fabsf(wanted) * FLT_EPSILON;
}

/* A long double form answers a double's digits. */
static int nearl(long double got, long double wanted, int units)
{
    return fabsl(got - wanted) <= units * fabsl(wanted) * DBL_EPSILON;
}

/* The same number to the bit: +0 is not -0. */
static int same(double got, double wanted)
{
    return memcmp(&got, &wanted, sizeof got) == 0;
}

static void what_the_compiler_answers(void)
{
    double zero = d(0.0), one = d(1.0);
    float one_f = f(1.0f);
    long double one_l = l(1.0L);

    CHECK(fpclassify(one) == FP_NORMAL);
    CHECK(fpclassify(zero) == FP_ZERO);
    CHECK(fpclassify(-zero) == FP_ZERO);
    CHECK(fpclassify(one / zero) == FP_INFINITE);
    CHECK(fpclassify(zero / zero) == FP_NAN);
    CHECK(fpclassify(d(DBL_MIN) / 2) == FP_SUBNORMAL);
    CHECK(fpclassify(f(FLT_MIN) / 2) == FP_SUBNORMAL);
    CHECK(fpclassify(one_f) == FP_NORMAL);
    CHECK(fpclassify(one_l) == FP_NORMAL);
    CHECK(fpclassify(one_l / l(0.0L)) == FP_INFINITE);

    CHECK(isfinite(one) && !isfinite(one / zero) && !isfinite(zero / zero));
    CHECK(isinf(one / zero) && isinf(-one / zero) && !isinf(one) && !isinf(zero / zero));
    CHECK(isnan(zero / zero) && !isnan(one) && !isnan(one / zero));
    CHECK(isnormal(one) && !isnormal(zero) && !isnormal(d(DBL_MIN) / 2) && !isnormal(one / zero));
    CHECK(signbit(-one) && !signbit(one) && signbit(-zero) && !signbit(zero));
    CHECK(isnan(one_f - one_f / f(0.0f) + one_f / f(0.0f)));
    CHECK(isfinite(one_f) && isfinite(one_l) && signbit(-one_f) && signbit(-one_l));

    CHECK(isgreater(d(2.0), one) && !isgreater(one, one) && !isgreater(zero / zero, one));
    CHECK(isgreaterequal(one, one) && !isgreaterequal(one, zero / zero));
    CHECK(isless(one, d(2.0)) && !isless(zero / zero, one));
    CHECK(islessequal(one, one) && !islessequal(zero / zero, zero / zero));
    CHECK(islessgreater(one, d(2.0)) && !islessgreater(one, one) && !islessgreater(one, zero / zero));
    CHECK(isunordered(one, zero / zero) && isunordered(zero / zero, zero / zero) && !isunordered(one, zero));

    CHECK(HUGE_VAL == one / zero && sizeof HUGE_VAL == sizeof(double));
    CHECK(HUGE_VALF == one_f / f(0.0f) && sizeof HUGE_VALF == sizeof(float));
    CHECK(HUGE_VALL == one_l / l(0.0L) && sizeof HUGE_VALL == sizeof(long double));
    CHECK(isinf(INFINITY) && INFINITY > 0 && sizeof INFINITY == sizeof(float));
    CHECK(isnan(NAN) && sizeof NAN == sizeof(float));
    CHECK(math_errhandling == MATH_ERRNO);
    CHECK(sizeof(float_t) == sizeof(float) && sizeof(double_t) == sizeof(double));
    CHECK(FP_ILOGB0 == INT_MIN && FP_ILOGBNAN == INT_MAX);

    CHECK(M_PI == 4 * atan(one));
    CHECK(M_PI_2 == M_PI / 2 && M_PI_4 == M_PI / 4);
    CHECK(near(M_E, exp(one), 1) && near(M_LN2, log(d(2.0)), 1) && near(M_LN10, log(d(10.0)), 1));
    CHECK(near(M_LOG2E, 1 / M_LN2, 1) && near(M_LOG10E, 1 / M_LN10, 1));
    CHECK(M_SQRT2 == sqrt(d(2.0)) && near(M_SQRT1_2, 1 / M_SQRT2, 1));
    CHECK(near(M_1_PI, 1 / M_PI, 1) && near(M_2_PI, 2 / M_PI, 1) && near(M_2_SQRTPI, 2 / sqrt(M_PI), 1));
}

static void angles(void)
{
    CHECK(same(sin(d(0.0)), 0.0) && same(sin(d(-0.0)), -0.0));
    CHECK(near(sin(d(1.0)), 0.8414709848078965, 1));
    CHECK(near(sin(d(M_PI_2)), 1.0, 1));
    CHECK(near(sin(d(1e22)), -0.8522008497671888, 1));
    CHECK(cos(d(0.0)) == 1.0);
    CHECK(near(cos(d(1.0)), 0.5403023058681398, 1));
    CHECK(near(cos(d(M_PI)), -1.0, 1));
    CHECK(near(tan(d(1.0)), 1.5574077246549023, 1));
    CHECK(near(tan(d(M_PI_4)), 1.0, 1));
    CHECK(near(asin(d(1.0)), M_PI_2, 1) && near(asin(d(0.5)), 0.5235987755982989, 1));
    CHECK(near(acos(d(-1.0)), M_PI, 1) && near(acos(d(0.5)), 1.0471975511965979, 1));
    CHECK(acos(d(1.0)) == 0.0);
    CHECK(near(atan(d(1.0)), M_PI_4, 1) && near(atan(d(HUGE_VAL)), M_PI_2, 1));
    CHECK(near(atan2(d(1.0), d(1.0)), M_PI_4, 2));
    CHECK(near(atan2(d(1.0), d(-1.0)), 3 * M_PI_4, 2));
    CHECK(near(atan2(d(-1.0), d(-1.0)), -3 * M_PI_4, 2));
    CHECK(atan2(d(0.0), d(-1.0)) == M_PI && atan2(d(-0.0), d(-1.0)) == -M_PI);
    CHECK(same(atan2(d(0.0), d(1.0)), 0.0) && same(atan2(d(-0.0), d(1.0)), -0.0));
    CHECK(atan2(d(1.0), d(0.0)) == M_PI_2);

    CHECK(near(sinh(d(1.0)), 1.1752011936438014, 2));
    CHECK(near(cosh(d(1.0)), 1.5430806348152437, 2));
    CHECK(near(tanh(d(1.0)), 0.7615941559557649, 3));
    CHECK(tanh(d(HUGE_VAL)) == 1.0 && tanh(d(-HUGE_VAL)) == -1.0);
    CHECK(near(asinh(d(1.0)), 0.881373587019543, 2));
    CHECK(near(acosh(d(2.0)), 1.3169578969248166, 2) && acosh(d(1.0)) == 0.0);
    CHECK(near(atanh(d(0.5)), 0.5493061443340549, 2));

    CHECK(nearf(sinf(f(1.0f)), 0.84147098f) && nearf(cosf(f(1.0f)), 0.54030231f));
    CHECK(nearf(tanf(f(1.0f)), 1.5574077f) && nearf(atanf(f(1.0f)), 0.78539816f));
    CHECK(nearf(asinf(f(0.5f)), 0.52359878f) && nearf(acosf(f(0.5f)), 1.0471976f));
    CHECK(nearf(atan2f(f(1.0f), f(-1.0f)), 2.3561945f));
    CHECK(nearf(sinhf(f(1.0f)), 1.1752012f) && nearf(coshf(f(1.0f)), 1.5430806f));
    CHECK(nearf(tanhf(f(1.0f)), 0.76159416f) && nearf(asinhf(f(1.0f)), 0.88137359f));
    CHECK(nearf(acoshf(f(2.0f)), 1.3169579f) && nearf(atanhf(f(0.5f)), 0.54930614f));

    CHECK(nearl(sinl(l(1.0L)), 0.8414709848078965066525L, 2) && nearl(cosl(l(1.0L)), 0.5403023058681397174009L, 2));
    CHECK(nearl(tanl(l(1.0L)), 1.5574077246549022305070L, 2) && nearl(atanl(l(1.0L)), 0.7853981633974483096157L, 2));
    CHECK(nearl(asinl(l(0.5L)), 0.5235987755982988730771L, 2) && nearl(acosl(l(0.5L)), 1.0471975511965977461542L, 2));
    CHECK(nearl(atan2l(l(1.0L), l(-1.0L)), 2.3561944901923449288470L, 3));
    CHECK(nearl(sinhl(l(1.0L)), 1.1752011936438014568824L, 3) && nearl(coshl(l(1.0L)), 1.5430806348152437784779L, 3));
    CHECK(nearl(tanhl(l(1.0L)), 0.7615941559557648881195L, 4) && nearl(asinhl(l(1.0L)), 0.8813735870195430252326L, 3));
    CHECK(nearl(acoshl(l(2.0L)), 1.3169578969248167086250L, 3) && nearl(atanhl(l(0.5L)), 0.5493061443340548456976L, 3));
}

static void powers_and_logarithms(void)
{
    int exponent = 99;
    double whole = 99;
    float whole_f = 99;
    long double whole_l = 99;

    CHECK(exp(d(0.0)) == 1.0 && near(exp(d(1.0)), M_E, 1) && near(exp(d(-1.0)), 0.36787944117144233, 1));
    CHECK(exp(d(-HUGE_VAL)) == 0.0 && exp(d(HUGE_VAL)) == HUGE_VAL);
    CHECK(exp2(d(10.0)) == 1024.0 && exp2(d(-1.0)) == 0.5 && near(exp2(d(0.5)), M_SQRT2, 1));
    CHECK(same(expm1(d(0.0)), 0.0) && near(expm1(d(1e-10)), 1.00000000005e-10, 1) && near(expm1(d(1.0)), 1.718281828459045, 1));
    CHECK(log(d(1.0)) == 0.0 && near(log(d(M_E)), 1.0, 1) && near(log(d(10.0)), M_LN10, 1));
    CHECK(log10(d(1000.0)) == 3.0 && near(log10(d(2.0)), 0.3010299956639812, 1) && log10(d(1e15)) == 15.0);
    CHECK(log2(d(8.0)) == 3.0 && log2(d(0.25)) == -2.0 && near(log2(d(10.0)), 3.321928094887362, 1));
    CHECK(near(log1p(d(1e-10)), 9.9999999995e-11, 1) && near(log1p(d(1.0)), M_LN2, 1));
    CHECK(logb(d(8.0)) == 3.0 && logb(d(0.75)) == -1.0);
    CHECK(ilogb(d(8.0)) == 3 && ilogb(d(0.75)) == -1 && ilogb(d(DBL_MAX)) == 1023);

    CHECK(sqrt(d(4.0)) == 2.0 && sqrt(d(2.0)) == M_SQRT2 && same(sqrt(d(-0.0)), -0.0));
    CHECK(cbrt(d(27.0)) == 3.0 && cbrt(d(-8.0)) == -2.0);
    CHECK(hypot(d(3.0), d(4.0)) == 5.0 && near(hypot(d(1e200), d(1e200)), 1.4142135623730951e200, 3));
    CHECK(pow(d(2.0), d(10.0)) == 1024.0 && pow(d(10.0), d(15.0)) == 1e15 && pow(d(-2.0), d(3.0)) == -8.0);
    CHECK(pow(d(2.0), d(0.5)) == M_SQRT2 && pow(d(2.0), d(-2.0)) == 0.25);
    CHECK(pow(d(0.0), d(0.0)) == 1.0 && pow(d(NAN), d(0.0)) == 1.0 && pow(d(1.0), d(NAN)) == 1.0);
    CHECK(near(pow(d(M_E), d(M_PI)), 23.140692632779267, 1));
    CHECK(fabs(d(-1.5)) == 1.5 && same(fabs(d(-0.0)), 0.0));

    CHECK(frexp(d(8.0), &exponent) == 0.5 && exponent == 4);
    CHECK(frexp(d(-3.0), &exponent) == -0.75 && exponent == 2);
    CHECK(frexp(d(0.0), &exponent) == 0.0 && exponent == 0);
    CHECK(ldexp(d(0.75), 2) == 3.0 && ldexp(d(1.0), -1074) == 4.9406564584124654e-324);
    CHECK(scalbn(d(1.0), 10) == 1024.0 && scalbln(d(1.0), -2L) == 0.25);
    CHECK(modf(d(3.25), &whole) == 0.25 && whole == 3.0);
    CHECK(modf(d(-3.25), &whole) == -0.25 && whole == -3.0);

    CHECK(nearf(expf(f(1.0f)), 2.7182818f) && exp2f(f(10.0f)) == 1024.0f && nearf(expm1f(f(1.0f)), 1.7182818f));
    CHECK(nearf(logf(f(10.0f)), 2.3025851f) && log10f(f(1000.0f)) == 3.0f && log2f(f(8.0f)) == 3.0f);
    CHECK(nearf(log1pf(f(1.0f)), 0.69314718f) && logbf(f(8.0f)) == 3.0f && ilogbf(f(8.0f)) == 3);
    CHECK(sqrtf(f(4.0f)) == 2.0f && cbrtf(f(27.0f)) == 3.0f && hypotf(f(3.0f), f(4.0f)) == 5.0f);
    CHECK(powf(f(2.0f), f(10.0f)) == 1024.0f && fabsf(f(-1.5f)) == 1.5f);
    CHECK(frexpf(f(8.0f), &exponent) == 0.5f && exponent == 4);
    CHECK(ldexpf(f(0.75f), 2) == 3.0f && scalbnf(f(1.0f), 10) == 1024.0f && scalblnf(f(1.0f), -2L) == 0.25f);
    CHECK(modff(f(3.25f), &whole_f) == 0.25f && whole_f == 3.0f);

    CHECK(nearl(expl(l(1.0L)), 2.7182818284590452353603L, 2) && exp2l(l(10.0L)) == 1024.0L);
    CHECK(nearl(expm1l(l(1.0L)), 1.7182818284590452353603L, 2));
    CHECK(nearl(logl(l(10.0L)), 2.3025850929940456840180L, 2) && log10l(l(1000.0L)) == 3.0L && log2l(l(8.0L)) == 3.0L);
    CHECK(nearl(log1pl(l(1.0L)), 0.6931471805599453094172L, 2) && logbl(l(8.0L)) == 3.0L && ilogbl(l(8.0L)) == 3);
    CHECK(sqrtl(l(4.0L)) == 2.0L && cbrtl(l(27.0L)) == 3.0L && hypotl(l(3.0L), l(4.0L)) == 5.0L);
    CHECK(powl(l(2.0L), l(10.0L)) == 1024.0L && fabsl(l(-1.5L)) == 1.5L);
    CHECK(frexpl(l(8.0L), &exponent) == 0.5L && exponent == 4);
    CHECK(ldexpl(l(0.75L), 2) == 3.0L && scalbnl(l(1.0L), 10) == 1024.0L && scalblnl(l(1.0L), -2L) == 0.25L);
    CHECK(modfl(l(3.25L), &whole_l) == 0.25L && whole_l == 3.0L);

    CHECK(erf(d(0.0)) == 0.0 && near(erf(d(1.0)), 0.8427007929497149, 1) && erf(d(HUGE_VAL)) == 1.0);
    CHECK(erfc(d(0.0)) == 1.0 && near(erfc(d(1.0)), 0.15729920705028513, 4) && erfc(d(-HUGE_VAL)) == 2.0);
    CHECK(tgamma(d(5.0)) == 24.0 && near(tgamma(d(0.5)), 1.772453850905516, 10) && tgamma(d(1.0)) == 1.0);
    CHECK(lgamma(d(1.0)) == 0.0 && near(lgamma(d(10.0)), 12.801827480081469, 3));
    CHECK(near(lgamma(d(0.5)), 0.5723649429247001, 3));
    CHECK(nearf(erff(f(1.0f)), 0.84270079f) && nearf(erfcf(f(1.0f)), 0.15729921f));
    CHECK(tgammaf(f(5.0f)) == 24.0f && nearf(lgammaf(f(10.0f)), 12.801827f));
    CHECK(nearl(erfl(l(1.0L)), 0.8427007929497148693412L, 2) && nearl(erfcl(l(1.0L)), 0.1572992070502851306588L, 5));
    CHECK(tgammal(l(5.0L)) == 24.0L && nearl(lgammal(l(10.0L)), 12.8018274800814696112078L, 4));
}

static void whole_numbers_and_remainders(void)
{
    int quotient = 99;

    CHECK(ceil(d(2.5)) == 3.0 && ceil(d(-2.5)) == -2.0 && same(ceil(d(-0.5)), -0.0));
    CHECK(floor(d(2.5)) == 2.0 && floor(d(-2.5)) == -3.0);
    CHECK(trunc(d(2.7)) == 2.0 && trunc(d(-2.7)) == -2.0);
    CHECK(round(d(2.5)) == 3.0 && round(d(-2.5)) == -3.0 && round(d(0.49999999999999994)) == 0.0);
    CHECK(rint(d(2.5)) == 2.0 && rint(d(3.5)) == 4.0 && rint(d(-2.5)) == -2.0);
    CHECK(nearbyint(d(2.5)) == 2.0 && nearbyint(d(3.5)) == 4.0);
    CHECK(lrint(d(2.5)) == 2 && lrint(d(3.5)) == 4 && lrint(d(-2.5)) == -2);
    CHECK(lround(d(2.5)) == 3 && lround(d(-2.5)) == -3);
    CHECK(llrint(d(2.5)) == 2LL && llround(d(2.5)) == 3LL);
    CHECK(llrint(d(9007199254740993.0)) == 9007199254740992LL && llround(d(-4611686018427387904.0)) == -4611686018427387904LL);

    CHECK(ceilf(f(2.5f)) == 3.0f && floorf(f(-2.5f)) == -3.0f && truncf(f(-2.7f)) == -2.0f);
    CHECK(roundf(f(2.5f)) == 3.0f && rintf(f(2.5f)) == 2.0f && nearbyintf(f(3.5f)) == 4.0f);
    CHECK(lrintf(f(2.5f)) == 2 && lroundf(f(2.5f)) == 3 && llrintf(f(3.5f)) == 4LL && llroundf(f(-2.5f)) == -3LL);
    CHECK(ceill(l(2.5L)) == 3.0L && floorl(l(-2.5L)) == -3.0L && truncl(l(-2.7L)) == -2.0L);
    CHECK(roundl(l(2.5L)) == 3.0L && rintl(l(2.5L)) == 2.0L && nearbyintl(l(3.5L)) == 4.0L);
    CHECK(lrintl(l(2.5L)) == 2 && lroundl(l(2.5L)) == 3 && llrintl(l(3.5L)) == 4LL && llroundl(l(-2.5L)) == -3LL);

    CHECK(fmod(d(5.5), d(2.0)) == 1.5 && fmod(d(-5.5), d(2.0)) == -1.5 && fmod(d(1.0), d(HUGE_VAL)) == 1.0);
    /* 1e300 as a double is a multiple of 3: no digit of it is lost. */
    CHECK(same(fmod(d(1e300), d(3.0)), 0.0));
    CHECK(remainder(d(5.5), d(2.0)) == -0.5 && remainder(d(5.0), d(2.0)) == 1.0 && remainder(d(7.0), d(2.0)) == -1.0);
    CHECK(remquo(d(5.5), d(2.0), &quotient) == -0.5 && quotient == 3);
    CHECK(remquo(d(-5.5), d(2.0), &quotient) == 0.5 && quotient == -3);
    CHECK(fmodf(f(5.5f), f(2.0f)) == 1.5f && remainderf(f(5.5f), f(2.0f)) == -0.5f);
    CHECK(remquof(f(7.0f), f(2.0f), &quotient) == -1.0f && quotient == 4);
    CHECK(fmodl(l(5.5L), l(2.0L)) == 1.5L && remainderl(l(5.5L), l(2.0L)) == -0.5L);
    CHECK(remquol(l(7.0L), l(2.0L), &quotient) == -1.0L && quotient == 4);
}

static void signs_and_neighbours(void)
{
    CHECK(copysign(d(3.0), d(-0.0)) == -3.0 && copysign(d(-3.0), d(1.0)) == 3.0);
    CHECK(copysignf(f(3.0f), f(-1.0f)) == -3.0f && copysignl(l(3.0L), l(-1.0L)) == -3.0L);
    CHECK(isnan(nan("")) && isnan(nanf("1")) && isnan(nanl("")));

    CHECK(nextafter(d(1.0), d(2.0)) == 1.0 + DBL_EPSILON && nextafter(d(1.0), d(0.0)) == 1.0 - DBL_EPSILON / 2);
    CHECK(nextafter(d(0.0), d(1.0)) == 4.9406564584124654e-324 && nextafter(d(1.0), d(1.0)) == 1.0);
    CHECK(nextafterf(f(1.0f), f(2.0f)) == 1.0f + FLT_EPSILON);
    /* A long double's neighbour is a double's: the form computes in double. */
    CHECK(nextafterl(l(1.0L), l(2.0L)) == 1.0L + DBL_EPSILON);
    CHECK(nexttowardl(l(1.0L), l(2.0L)) == 1.0L + DBL_EPSILON);
    /* The side is a long double's to name, where a double cannot. */
    CHECK(nexttoward(d(1.0), l(1.0L) + LDBL_EPSILON) == 1.0 + DBL_EPSILON);
    CHECK(nexttoward(d(1.0), l(1.0L)) == 1.0);
    CHECK(nexttowardf(f(1.0f), l(0.0L)) == 1.0f - FLT_EPSILON / 2);

    CHECK(fdim(d(5.0), d(3.0)) == 2.0 && fdim(d(3.0), d(5.0)) == 0.0);
    CHECK(fmax(d(1.0), d(2.0)) == 2.0 && fmin(d(1.0), d(2.0)) == 1.0);
    CHECK(fmax(d(NAN), d(2.0)) == 2.0 && fmin(d(2.0), d(NAN)) == 2.0);
    CHECK(fdimf(f(5.0f), f(3.0f)) == 2.0f && fmaxf(f(1.0f), f(2.0f)) == 2.0f && fminf(f(1.0f), f(2.0f)) == 1.0f);
    CHECK(fdiml(l(5.0L), l(3.0L)) == 2.0L && fmaxl(l(1.0L), l(2.0L)) == 2.0L && fminl(l(1.0L), l(2.0L)) == 1.0L);

    CHECK(fma(d(2.0), d(3.0), d(4.0)) == 10.0);
    /* (1 + 2^-30)^2 - (1 + 2^-29) is 2^-60, which a product rounded
     * before the sum loses. */
    CHECK(fma(d(1.0 + 0x1p-30), d(1.0 + 0x1p-30), d(-(1.0 + 0x1p-29))) == 0x1p-60);
    CHECK(fmaf(f(1.0f + 0x1p-12f), f(1.0f + 0x1p-12f), f(-(1.0f + 0x1p-11f))) == 0x1p-24f);
    CHECK(fmal(l(2.0L), l(3.0L), l(4.0L)) == 10.0L);
}

static void errors(void)
{
    /* Outside the domain: a NaN and EDOM. */
    errno = 0;
    CHECK(isnan(sqrt(d(-1.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(log(d(-1.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(acos(d(2.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(asin(d(-2.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(acosh(d(0.5))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(atanh(d(2.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(sin(d(HUGE_VAL))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(fmod(d(1.0), d(0.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(pow(d(-8.0), d(1.0 / 3.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(tgamma(d(-1.0))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(sqrtf(f(-1.0f))) && errno == EDOM);
    errno = 0;
    CHECK(isnan(sqrtl(l(-1.0L))) && errno == EDOM);

    /* At a pole: an infinity and ERANGE. */
    errno = 0;
    CHECK(log(d(0.0)) == -HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(log10(d(0.0)) == -HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(atanh(d(1.0)) == HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(pow(d(0.0), d(-1.0)) == HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(tgamma(d(0.0)) == HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(lgamma(d(-1.0)) == HUGE_VAL && errno == ERANGE);

    /* Beyond the type: an infinity or a 0, and ERANGE. */
    errno = 0;
    CHECK(exp(d(710.0)) == HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(exp(d(-746.0)) == 0.0 && errno == ERANGE);
    errno = 0;
    CHECK(pow(d(10.0), d(400.0)) == HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(ldexp(d(1.0), 1024) == HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(cosh(d(711.0)) == HUGE_VAL && errno == ERANGE);
    errno = 0;
    CHECK(expf(f(89.0f)) == HUGE_VALF && errno == ERANGE);
    errno = 0;
    CHECK(expl(l(710.0L)) == HUGE_VALL && errno == ERANGE);

    /* A whole number no long holds: the nearest one and EDOM. */
    errno = 0;
    CHECK(lrint(d(1e19)) == LONG_MAX && errno == EDOM);
    errno = 0;
    CHECK(llround(d(-1e19)) == LLONG_MIN && errno == EDOM);
    errno = 0;
    CHECK(ilogb(d(0.0)) == FP_ILOGB0 && errno == EDOM);

    /* No error: errno is left as it was, a NaN goes through, a
     * subnormal answer is an answer. */
    errno = 0;
    CHECK(isnan(sin(d(NAN))) && isnan(pow(d(NAN), d(2.0))) && isnan(fmod(d(NAN), d(1.0))));
    CHECK(exp(d(-740.0)) > 0.0 && exp(d(709.0)) < HUGE_VAL);
    CHECK(atan2(d(0.0), d(0.0)) == 0.0 && log(d(HUGE_VAL)) == HUGE_VAL);
    CHECK(errno == 0);
    errno = EIO;
    (void)sqrt(d(2.0));
    (void)pow(d(2.0), d(3.0));
    CHECK(errno == EIO);
    errno = 0;
}

/* The answers as text: what a program prints is what was computed. */
static void printed(void)
{
    char text[64];

    snprintf(text, sizeof text, "%.15g", 4 * atan(d(1.0)));
    CHECK_TEXT(text, "3.14159265358979");
    snprintf(text, sizeof text, "%.10f", sqrt(d(2.0)));
    CHECK_TEXT(text, "1.4142135624");
    snprintf(text, sizeof text, "%g %g", pow(d(2.0), d(0.5)), floor(d(-0.5)));
    CHECK_TEXT(text, "1.41421 -1");
    snprintf(text, sizeof text, "%.6f", (double)sinf(f(1.0f)));
    CHECK_TEXT(text, "0.841471");
    snprintf(text, sizeof text, "%.6Lf", cosl(l(1.0L)));
    CHECK_TEXT(text, "0.540302");
}

int main(void)
{
    what_the_compiler_answers();
    angles();
    powers_and_logarithms();
    whole_numbers_and_remainders();
    signs_and_neighbours();
    errors();
    printed();
    return check_summary("cmath");
}
