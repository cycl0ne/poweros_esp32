// SPDX-License-Identifier: MPL-2.0
/*
 * libc-math-vectors.c: makes src/disk/libs/libc/tests/math_vectors.zig, the
 * arguments and true answers libc.library's host tests hold its math.h
 * calls to.
 *
 *     gcc -O2 scripts/libc-math-vectors.c -lquadmath -o /tmp/vectors
 *     /tmp/vectors > src/disk/libs/libc/tests/math_vectors.zig
 *     ./zig fmt src/disk/libs/libc/tests/math_vectors.zig
 *
 * Every answer is computed by GCC's libquadmath at 113 bits and rounded
 * once to the type the call answers in - a double, or a float for the
 * `...f` forms - so it is the nearest number of that type to the true
 * result, but where the 113-bit answer itself lies within its own error
 * of a tie. The arguments are drawn by a generator of this file's own
 * from a fixed seed, so the file comes out the same every time.
 *
 * It runs on the host that builds PowerOS, and nothing of it is part of
 * the system.
 */
#include <quadmath.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static uint64_t state = 0x9E3779B97F4A7C15ull;

/* The next of a fixed sequence: splitmix64. */
static uint64_t next(void)
{
    uint64_t z = (state += 0x9E3779B97F4A7C15ull);

    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
    return z ^ (z >> 31);
}

/* A double from 0 up to 1. */
static double unit(void)
{
    return (double)(next() >> 11) * 0x1p-53;
}

/* A double between two bounds: evenly, or evenly in its logarithm. */
static double between(double low, double high, int logarithmic)
{
    if (logarithmic) return (double)expq(logq(low) + unit() * (logq(high) - logq(low)));
    return low + unit() * (high - low);
}

static uint64_t bits(double x)
{
    uint64_t u;

    memcpy(&u, &x, sizeof u);
    return u;
}

static uint32_t bitsf(float x)
{
    uint32_t u;

    memcpy(&u, &x, sizeof u);
    return u;
}

struct range {
    double low, high;
    int logarithmic;
    int count;
};

typedef __float128 (*one)(__float128);
typedef __float128 (*two)(__float128, __float128);

/* The vectors of a function of one argument, in its double and its
 * float form. `ranges` ends with a count of 0. */
static void unary(const char *name, one function, const struct range *ranges)
{
    const struct range *r;
    int i;

    printf("pub const %s = [_]One{\n", name);
    for (r = ranges; r->count != 0; r++) {
        for (i = 0; i < r->count; i++) {
            double x = between(r->low, r->high, r->logarithmic);

            printf("    .{ .x = 0x%016llx, .r = 0x%016llx },\n", (unsigned long long)bits(x),
                   (unsigned long long)bits((double)function(x)));
        }
    }
    printf("};\n");
    printf("pub const %sf = [_]OneF{\n", name);
    for (r = ranges; r->count != 0; r++) {
        for (i = 0; i < (r->count + 1) / 2; i++) {
            float x = (float)between(r->low, r->high, r->logarithmic);
            float answer = (float)function(x);

            /* Where a double has a value and a float has none - the
             * argument or the answer is beyond a float -, there is
             * nothing to hold the float form to. */
            if (isinfq(x) || x == 0 || isinfq(answer) || (answer == 0 && function(x) != 0)) continue;
            printf("    .{ .x = 0x%08x, .r = 0x%08x },\n", bitsf(x), bitsf(answer));
        }
    }
    printf("};\n");
}

struct range2 {
    double x_low, x_high;
    int x_logarithmic;
    double y_low, y_high;
    int count;
};

static void binary(const char *name, two function, const struct range2 *ranges)
{
    const struct range2 *r;
    int i;

    printf("pub const %s = [_]Two{\n", name);
    for (r = ranges; r->count != 0; r++) {
        for (i = 0; i < r->count; i++) {
            double x = between(r->x_low, r->x_high, r->x_logarithmic);
            double y = between(r->y_low, r->y_high, 0);

            printf("    .{ .x = 0x%016llx, .y = 0x%016llx, .r = 0x%016llx },\n", (unsigned long long)bits(x),
                   (unsigned long long)bits(y), (unsigned long long)bits((double)function(x, y)));
        }
    }
    printf("};\n");
    printf("pub const %sf = [_]TwoF{\n", name);
    for (r = ranges; r->count != 0; r++) {
        for (i = 0; i < (r->count + 1) / 2; i++) {
            float x = (float)between(r->x_low, r->x_high, r->x_logarithmic);
            float y = (float)between(r->y_low, r->y_high, 0);
            float answer = (float)function(x, y);

            if (isinfq(x) || x == 0 || isinfq(answer) || (answer == 0 && function(x, y) != 0)) continue;
            printf("    .{ .x = 0x%08x, .y = 0x%08x, .r = 0x%08x },\n", bitsf(x), bitsf(y), bitsf(answer));
        }
    }
    printf("};\n");
}

#define END { 0, 0, 0, 0 }

int main(void)
{
    static const struct range angles[] = { { -10, 10, 0, 16 }, { 1e3, 1e300, 1, 6 }, { 1e-300, 1e-3, 1, 4 }, END };
    static const struct range unit_both[] = { { -1, 1, 0, 16 }, { 1e-300, 1e-3, 1, 4 }, END };
    static const struct range tangents[] = { { -50, 50, 0, 16 }, { 1e3, 1e300, 1, 4 }, { 1e-300, 1e-3, 1, 4 }, END };
    static const struct range sinh_r[] = { { -30, 30, 0, 14 }, { 1e-10, 1, 1, 6 }, { 700, 710.4, 0, 4 }, END };
    static const struct range tanh_r[] = { { -5, 5, 0, 16 }, { 1e-10, 1, 1, 6 }, { 5, 40, 0, 2 }, END };
    static const struct range asinh_r[] = { { -100, 100, 0, 14 }, { 1e-10, 1, 1, 6 }, { 1e3, 1e300, 1, 4 }, END };
    static const struct range acosh_r[] = { { 1, 100, 0, 14 }, { 1, 1.001, 0, 4 }, { 1e3, 1e300, 1, 4 }, END };
    static const struct range atanh_r[] = { { -1, 1, 0, 16 }, { 1e-10, 1, 1, 6 }, END };
    static const struct range exp_r[] = { { -700, 700, 0, 14 }, { -80, 80, 0, 8 }, { -2, 2, 0, 8 }, { -745, -708, 0, 2 }, END };
    static const struct range exp2_r[] = { { -1000, 1000, 0, 14 }, { -120, 120, 0, 8 }, { -2, 2, 0, 8 }, { -1074, -1022, 0, 2 }, END };
    static const struct range expm1_r[] = { { -5, 5, 0, 12 }, { 1e-12, 1, 1, 8 }, { 5, 700, 0, 4 }, END };
    static const struct range log_r[] = { { 1e-300, 1e300, 1, 14 }, { 1e-30, 1e30, 1, 8 }, { 0.5, 2, 0, 8 }, { 1e-323, 1e-308, 1, 2 }, END };
    static const struct range log1p_r[] = { { -0.99, 10, 0, 12 }, { 1e-12, 1, 1, 8 }, { 10, 1e300, 1, 4 }, END };
    static const struct range wide[] = { { 1e-300, 1e300, 1, 16 }, { 1e-30, 1e30, 1, 8 }, { -1000, -0.001, 0, 4 }, END };
    static const struct range positive[] = { { 1e-300, 1e300, 1, 16 }, { 1e-30, 1e30, 1, 8 }, { 0.5, 2, 0, 4 }, END };
    static const struct range erf_r[] = { { -6.5, 6.5, 0, 16 }, { 1e-300, 1, 1, 6 }, END };
    static const struct range erfc_r[] = { { -6.5, 6.5, 0, 14 }, { 6, 26.5, 0, 8 }, { 1e-300, 1, 1, 2 }, END };
    static const struct range tgamma_r[] = { { 0.01, 171.6, 0, 12 }, { 0.01, 34, 0, 8 }, { -170, -0.01, 0, 8 }, { -30, -0.01, 0, 6 }, { 1e-300, 1, 1, 4 }, END };
    static const struct range lgamma_r[] = { { 0.01, 1000, 0, 12 }, { 0.5, 3, 0, 8 }, { 1e3, 1e300, 1, 4 }, { 1e-300, 0.5, 1, 4 }, END };
    static const struct range2 pow_r[] = {
        { 1e-9, 1e9, 1, -30, 30, 20 }, { 0.99, 1.01, 0, -2000, 2000, 8 }, { 1e-300, 1e300, 1, -1, 1, 8 },
        { 1e-300, 1e300, 1, -0.01, 0.01, 4 }, { 0, 0, 0, 0, 0, 0 },
    };
    static const struct range2 atan2_r[] = { { -100, 100, 0, -100, 100, 24 }, { 1e-300, 1e300, 1, -1, 1, 8 }, { 0, 0, 0, 0, 0, 0 } };
    static const struct range2 hypot_r[] = { { -100, 100, 0, -100, 100, 16 }, { 1e-300, 1e300, 1, -1e10, 1e10, 8 }, { 1e150, 1e300, 1, 1e150, 1e300, 4 }, { 0, 0, 0, 0, 0, 0 } };

    printf("// SPDX-License-Identifier: MIT\n");
    printf("//! Arguments and true answers for libc.library's math.h calls, which\n");
    printf("//! `math.zig` holds them to. Made by `scripts/libc-math-vectors.c`, not\n");
    printf("//! written: each answer is GCC's libquadmath's at 113 bits, rounded once\n");
    printf("//! to the type the call answers in, and stands here as its bits. The\n");
    printf("//! arguments are drawn from a fixed seed.\n\n");
    printf("pub const One = struct { x: u64, r: u64 };\n");
    printf("pub const OneF = struct { x: u32, r: u32 };\n");
    printf("pub const Two = struct { x: u64, y: u64, r: u64 };\n");
    printf("pub const TwoF = struct { x: u32, y: u32, r: u32 };\n\n");

    unary("sin", sinq, angles);
    unary("cos", cosq, angles);
    unary("tan", tanq, angles);
    unary("asin", asinq, unit_both);
    unary("acos", acosq, unit_both);
    unary("atan", atanq, tangents);
    unary("sinh", sinhq, sinh_r);
    unary("cosh", coshq, sinh_r);
    unary("tanh", tanhq, tanh_r);
    unary("asinh", asinhq, asinh_r);
    unary("acosh", acoshq, acosh_r);
    unary("atanh", atanhq, atanh_r);
    unary("exp", expq, exp_r);
    unary("exp2", exp2q, exp2_r);
    unary("expm1", expm1q, expm1_r);
    unary("log", logq, log_r);
    unary("log10", log10q, log_r);
    unary("log2", log2q, log_r);
    unary("log1p", log1pq, log1p_r);
    unary("sqrt", sqrtq, positive);
    unary("cbrt", cbrtq, wide);
    unary("erf", erfq, erf_r);
    unary("erfc", erfcq, erfc_r);
    unary("tgamma", tgammaq, tgamma_r);
    unary("lgamma", lgammaq, lgamma_r);
    binary("pow", powq, pow_r);
    binary("atan2", atan2q, atan2_r);
    binary("hypot", hypotq, hypot_r);
    return 0;
}
