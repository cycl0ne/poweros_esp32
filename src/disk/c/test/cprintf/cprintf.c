/* SPDX-License-Identifier: MIT */
/*
 * cprintf: the printf family as a C program sees it. The formatting is
 * libc.library's; how the arguments get there is the program's own
 * (sdk/libc/variadic.c), and differs on every architecture - which
 * registers carry the first ones, where the rest lie on the stack, how
 * a long double is handed over. So every kind of argument is sent
 * through `...` here, alone and in long mixed lists that run out of
 * registers, and through a va_list as well. One line for each check that
 * fails, a summary, and the number of failed checks as the return code.
 */
#include <inttypes.h>
#include <limits.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "../ccheck/check.h"

static char text[512];

/* snprintf into `text`, and what it should have made. */
#define FORMATS(wanted, ...) \
    do { \
        int formats_length = snprintf(text, sizeof text, __VA_ARGS__); \
        CHECK_TEXT(text, wanted); \
        CHECK(formats_length == (int)strlen(wanted)); \
    } while (0)

/* The same through a va_list: vsnprintf. */
__attribute__((format(printf, 3, 4)))
static int by_list(char *buffer, size_t size, const char *format, ...)
{
    va_list list;
    int length;

    va_start(list, format);
    length = vsnprintf(buffer, size, format, list);
    va_end(list);
    return length;
}

/* A va_list handed on twice: each callee reads it from its start. */
__attribute__((format(printf, 3, 4)))
static int by_list_twice(char *first, char *second, const char *format, ...)
{
    va_list list, again;
    int length;

    va_start(list, format);
    va_copy(again, list);
    length = vsprintf(first, format, list);
    length += vsnprintf(second, 64, format, again);
    va_end(again);
    va_end(list);
    return length;
}

__attribute__((format(printf, 2, 3)))
static int to_stream(FILE *stream, const char *format, ...)
{
    va_list list;
    int length;

    va_start(list, format);
    length = stream == stdout ? vprintf(format, list) : vfprintf(stream, format, list);
    va_end(list);
    return length;
}

static void integers(void)
{
    signed char tiny = -5;
    short small = -1234;
    unsigned char byte = 250;
    unsigned short word = 65535;

    FORMATS("0", "%d", 0);
    FORMATS("42", "%d", 42);
    FORMATS("-42", "%i", -42);
    FORMATS("2147483647 -2147483648", "%d %d", INT_MAX, INT_MIN);
    FORMATS("4294967295", "%u", UINT_MAX);
    FORMATS("ff FF 377", "%x %X %o", 255, 255, 255);
    FORMATS("deadbeef", "%x", 0xDEADBEEFu);
    /* What is narrower than an int arrives as one, and is cut again. */
    FORMATS("-5 -1234 250 65535", "%hhd %hd %hhu %hu", tiny, small, byte, word);
    FORMATS("-1 255", "%hhd %hhu", 255, 255);
    FORMATS("A-z", "%c-%c", 'A', 'z');

    FORMATS("9223372036854775807", "%ld", LONG_MAX);
    FORMATS("-9223372036854775808", "%ld", LONG_MIN);
    FORMATS("18446744073709551615", "%lu", ULONG_MAX);
    FORMATS("-9223372036854775808", "%lld", LLONG_MIN);
    FORMATS("18446744073709551615", "%llu", ULLONG_MAX);
    FORMATS("ffffffffffffffff", "%lx", ULONG_MAX);
    FORMATS("123456789abcdef0", "%llx", 0x123456789ABCDEF0ULL);
    FORMATS("18446744073709551615 -1", "%zu %zd", SIZE_MAX, (ptrdiff_t)-1);
    FORMATS("-9223372036854775808 18446744073709551615", "%jd %ju", INTMAX_MIN, UINTMAX_MAX);
    FORMATS("-7", "%td", (ptrdiff_t)-7);
    FORMATS("5000000000", "%ld", 5000000000L);
    /* An int after a long, a long after an int: each its own width. */
    FORMATS("1 5000000000 -2 6000000000 3", "%d %ld %d %lu %d", 1, 5000000000L, -2, 6000000000UL, 3);

    FORMATS("-1 65535 4294967295 -9000000000", "%" PRId8 " %" PRIu16 " %" PRIu32 " %" PRId64, (int8_t)-1, (uint16_t)65535, (uint32_t)4294967295u, (int64_t)-9000000000LL);
    FORMATS("ffffffffffffffff 7", "%" PRIx64 " %" PRIdMAX, UINT64_MAX, (intmax_t)7);
    FORMATS("ff", "%" PRIxPTR, (uintptr_t)255);
}

static void widths_and_flags(void)
{
    FORMATS("[   42]", "[%5d]", 42);
    FORMATS("[42   ]", "[%-5d]", 42);
    FORMATS("[00042]", "[%05d]", 42);
    FORMATS("[-0042]", "[%05d]", -42);
    FORMATS("[+42]", "[%+d]", 42);
    FORMATS("[ 42]", "[% d]", 42);
    FORMATS("[-42]", "[% d]", -42);
    FORMATS("[042]", "[%.3d]", 42);
    FORMATS("[  042]", "[%5.3d]", 42);
    FORMATS("[]", "[%.0d]", 0);
    FORMATS("[0x2a]", "[%#x]", 42);
    FORMATS("[0X2A]", "[%#X]", 42);
    FORMATS("[052]", "[%#o]", 42);
    FORMATS("[0]", "[%#x]", 0);
    FORMATS("[1234567]", "[%3d]", 1234567);
    /* A width and a precision that are arguments themselves. */
    FORMATS("[   42]", "[%*d]", 5, 42);
    FORMATS("[42   ]", "[%*d]", -5, 42);
    FORMATS("[  042]", "[%*.*d]", 5, 3, 42);

    FORMATS("[text]", "[%s]", "text");
    FORMATS("[]", "[%s]", "");
    FORMATS("[  text]", "[%6s]", "text");
    FORMATS("[text  ]", "[%-6s]", "text");
    FORMATS("[te]", "[%.2s]", "text");
    FORMATS("[    te]", "[%6.2s]", "text");
    FORMATS("[tex]", "[%.*s]", 3, "text");
    FORMATS("[  x]", "[%3c]", 'x');
    FORMATS("[x  ]", "[%-3c]", 'x');
    FORMATS("100%", "%d%%", 100);
    FORMATS("plain", "plain");
    FORMATS("", "%s", "");
}

static void fractions(void)
{
    float single = 0.5f;
    double zero = 0.0;

    FORMATS("3.250000", "%f", 3.25);
    FORMATS("-3.250000", "%f", -3.25);
    FORMATS("0.000000", "%f", 0.0);
    FORMATS("0.500000", "%f", single);
    FORMATS("3.25", "%.2f", 3.25);
    FORMATS("3", "%.0f", 3.25);
    FORMATS("3.", "%#.0f", 3.25);
    FORMATS("0.1", "%.1f", 0.1);
    FORMATS("0.3", "%.1f", 0.25 + 0.05);
    FORMATS("1.000", "%.3f", 0.9996);
    FORMATS("123456789.123457", "%f", 123456789.123456789);
    FORMATS("0.1000000000000000055511151231257827", "%.34f", 0.1);
    FORMATS("[     3.250]", "[%10.3f]", 3.25);
    FORMATS("[3.2       ]", "[%-10.1f]", 3.25);
    FORMATS("[+3.2]", "[%+.1f]", 3.25);
    FORMATS("[0003.250]", "[%08.3f]", 3.25);
    FORMATS("[-003.250]", "[%08.3f]", -3.25);
    FORMATS("[ 3.250]", "[% .3f]", 3.25);
    FORMATS("[  3.25]", "[%*.*f]", 6, 2, 3.25);
    FORMATS("100000000000000000000.000000", "%f", 1e20);

    FORMATS("1.500000e+10", "%e", 1.5e10);
    FORMATS("1.500000E-10", "%E", 1.5e-10);
    FORMATS("0.000000e+00", "%e", 0.0);
    FORMATS("1.2e+100", "%.1e", 1.23e100);
    FORMATS("-9.99e+02", "%.2e", -999.0);
    FORMATS("1e+03", "%.0e", 999.9);

    FORMATS("0.0001", "%g", 0.0001);
    FORMATS("1e-05", "%g", 0.00001);
    FORMATS("100000", "%g", 100000.0);
    FORMATS("1e+06", "%g", 1000000.0);
    FORMATS("3.25", "%g", 3.25);
    FORMATS("0", "%g", 0.0);
    FORMATS("1.23457e+08", "%g", 123456789.0);
    FORMATS("3.3", "%.2g", 3.25 + 0.05);
    FORMATS("1E+20", "%G", 1e20);
    FORMATS("3.25000", "%#g", 3.25);

    FORMATS("inf -inf", "%f %f", 1.0 / zero, -1.0 / zero);
    FORMATS("INF", "%F", 1.0 / zero);
    FORMATS("nan", "%f", zero / zero > 0.0 ? 1.0 : __builtin_nan(""));
    FORMATS("[  inf]", "[%5g]", 1.0 / zero);
    FORMATS("-0.000000", "%f", -zero);

    /* A long double arrives another way than a double does, on every
     * architecture; it is printed at a double's precision. */
    FORMATS("2.500000", "%Lf", 2.5L);
    FORMATS("-1.250000e+03", "%Le", -1250.0L);
    FORMATS("0.125", "%Lg", 0.125L);
    FORMATS("7 2.500000 8", "%d %Lf %d", 7, 2.5L, 8);
    FORMATS("1.5 2.500000 3.5", "%g %Lf %g", 1.5, 2.5L, 3.5);
}

static void pointers_and_counts(void)
{
    static int object;
    char first[64], second[64];
    int count = -1;
    long wide_count = -1;
    int length;

    /* How a pointer looks is the library's choice - a null one is
     * "(nil)" -; that two of them differ, and that what follows one is
     * still found, is not. */
    length = snprintf(first, sizeof first, "%p", (void *)&object);
    CHECK(length > 0 && length == (int)strlen(first));
    snprintf(second, sizeof second, "%p", (void *)text);
    CHECK(strcmp(first, second) != 0);
    snprintf(second, sizeof second, "%p", (void *)&object);
    CHECK_TEXT(second, first);
    FORMATS("(nil)|after|5", "%p|%s|%d", (void *)NULL, "after", 5);

    FORMATS("12345678", "1234%n5678%ln", &count, &wide_count);
    CHECK(count == 4 && wide_count == 8);
    FORMATS("(null)", "%s", (char *)NULL);
}

static void long_lists(void)
{
    /* More whole numbers than any architecture has registers for. */
    FORMATS("1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16",
        "%d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d",
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16);
    FORMATS("-1 2 -3 4 -5 6 -7 8 -9 10 -11 12",
        "%ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld",
        -1L, 2L, -3L, 4L, -5L, 6L, -7L, 8L, -9L, 10L, -11L, 12L);
    /* More fractions than there are floating point registers. */
    FORMATS("1.5 2.5 3.5 4.5 5.5 6.5 7.5 8.5 9.5 10.5 11.5 12.5",
        "%g %g %g %g %g %g %g %g %g %g %g %g",
        1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5, 8.5, 9.5, 10.5, 11.5, 12.5);
    /* Both at once, turn about: twelve of each. */
    FORMATS("1 1.5 2 2.5 3 3.5 4 4.5 5 5.5 6 6.5 7 7.5 8 8.5 9 9.5 10 10.5 11 11.5 12 12.5",
        "%d %g %d %g %d %g %d %g %d %g %d %g %d %g %d %g %d %g %d %g %d %g %d %g",
        1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10, 10.5, 11, 11.5, 12, 12.5);
    /* Every kind in one list, the wide ones on both sides of where the
     * registers end. */
    FORMATS("a -1 2 -3000000000 4000000000 x 1.5 str 5 2.25 6000000000 -7 0.5 8 word 9.75 -10 11 12.5 z 13",
        "%c %d %u %ld %lu %c %g %s %zu %Lg %llu %lld %g %hd %s %Lg %jd %d %g %c %d",
        'a', -1, 2u, -3000000000L, 4000000000UL, 'x', 1.5, "str", (size_t)5, 2.25L, 6000000000ULL, -7LL,
        0.5, (short)8, "word", 9.75L, (intmax_t)-10, 11, 12.5, 'z', 13);
    /* Long doubles alone, at even and odd places. */
    FORMATS("1 0.5 2 1.5 3 2.5 3.5 4 4.5 5.5 6.5 7.5 8.5 9.5",
        "%d %Lg %d %Lg %d %Lg %Lg %d %Lg %Lg %Lg %Lg %Lg %Lg",
        1, 0.5L, 2, 1.5L, 3, 2.5L, 3.5L, 4, 4.5L, 5.5L, 6.5L, 7.5L, 8.5L, 9.5L);
    /* Strings and pointers past the registers. */
    FORMATS("a b c d e f g h i j k l",
        "%s %s %s %s %s %s %s %s %s %s %s %s",
        "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l");
}

static void sizes_and_lists(void)
{
    char small[8];
    char first[64], second[64];
    int length;

    /* A buffer too small holds what fits and a NUL, and the answer is
     * what the whole text would have been. */
    memset(small, 'x', sizeof small);
    CHECK(snprintf(small, 5, "%d", 1234567) == 7);
    CHECK(memcmp(small, "1234\0xxx", 8) == 0);
    memset(small, 'x', sizeof small);
    CHECK(snprintf(small, 1, "%s", "text") == 4);
    CHECK(small[0] == 0 && small[1] == 'x');
    CHECK(snprintf(small, 0, "%s", "text") == 4);
    CHECK(small[0] == 0);
    CHECK(snprintf(NULL, 0, "%d and %s", 5, "more") == 10);
    CHECK(snprintf(small, sizeof small, "%s", "1234567") == 7);
    CHECK_TEXT(small, "1234567");

    CHECK(sprintf(first, "%s-%d-%g", "sprintf", 3, 0.5) == 13);
    CHECK_TEXT(first, "sprintf-3-0.5");

    /* Through a va_list. */
    CHECK(by_list(first, sizeof first, "%d %s %g %ld", -5, "list", 2.5, 5000000000L) == 22);
    CHECK_TEXT(first, "-5 list 2.5 5000000000");
    CHECK(by_list(first, sizeof first, "%d %g %d %g %d %g %d %g %d %g %d %g %d %g %d %g %d %g %Lg %s",
        1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10.5L, "end") == 62);
    CHECK_TEXT(first, "1 1.5 2 2.5 3 3.5 4 4.5 5 5.5 6 6.5 7 7.5 8 8.5 9 9.5 10.5 end");
    CHECK(by_list(small, 4, "%s", "truncated") == 9);
    CHECK_TEXT(small, "tru");
    length = by_list_twice(first, second, "%s %d %g %s %d %g %s %d %g %s", "a", 1, 1.5, "b", 2, 2.5, "c", 3, 3.5, "d");
    CHECK(length == 2 * 25);
    CHECK_TEXT(first, "a 1 1.5 b 2 2.5 c 3 3.5 d");
    CHECK_TEXT(second, "a 1 1.5 b 2 2.5 c 3 3.5 d");
}

static void streams(void)
{
    /* What is written is counted: these lines are to be seen, too. */
    CHECK(printf("cprintf: %s, %d and %g by printf\n", "a string", 42, 2.5) == 40);
    CHECK(printf("%s", "") == 0);
    CHECK(fprintf(stdout, "cprintf: %ld by fprintf\n", 5000000000L) == 31);
    CHECK(fprintf(stderr, "cprintf: %c line on stderr\n", 'a') == 26);
    CHECK(to_stream(stdout, "cprintf: %s by vprintf, %d %g %d %g %d %g %d %g %d %g\n", "a list", 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5) == 58);
    CHECK(to_stream(stderr, "cprintf: %s by vfprintf on stderr\n", "a list") == 38);
    CHECK(fflush(stdout) == 0);
}

int main(void)
{
    integers();
    widths_and_flags();
    fractions();
    pointers_and_counts();
    long_lists();
    sizes_and_lists();
    streams();
    return check_summary("cprintf");
}
