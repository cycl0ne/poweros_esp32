/* SPDX-License-Identifier: MIT */
/*
 * cstdlib: stdlib.h and inttypes.h as a C program sees them - numbers
 * read from text, sorting and searching, random numbers, the environment
 * and the small arithmetic kept in the program. (malloc and the
 * program's end are cstart's.) One line for each check that fails, a
 * summary, and the number of failed checks as the return code.
 */
#include <errno.h>
#include <float.h>
#include <inttypes.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

#include "../ccheck/check.h"

static void whole_numbers(void)
{
    const char *text;
    char *end;

    CHECK(strtol("0", NULL, 10) == 0);
    CHECK(strtol("12345", NULL, 10) == 12345);
    CHECK(strtol("-12345", NULL, 10) == -12345);
    CHECK(strtol("+77", NULL, 10) == 77);
    CHECK(strtol(" \t\n 42", NULL, 10) == 42);

    text = "123abc";
    CHECK(strtol(text, &end, 10) == 123 && end == text + 3);
    text = "abc";
    CHECK(strtol(text, &end, 10) == 0 && end == text);
    text = "";
    CHECK(strtol(text, &end, 10) == 0 && end == text);
    text = "  -";
    CHECK(strtol(text, &end, 10) == 0 && end == text);

    /* Bases, named and found by the prefix. */
    CHECK(strtol("ff", NULL, 16) == 255);
    CHECK(strtol("0xFF", NULL, 16) == 255);
    CHECK(strtol("0x1f", NULL, 0) == 31);
    CHECK(strtol("017", NULL, 0) == 15);
    CHECK(strtol("17", NULL, 0) == 17);
    CHECK(strtol("-0x10", NULL, 0) == -16);
    CHECK(strtol("101", NULL, 2) == 5);
    CHECK(strtol("zz", NULL, 36) == 35 * 36 + 35);
    CHECK(strtol("777", NULL, 8) == 511);
    text = "129";
    CHECK(strtol(text, &end, 8) == 10 && end == text + 2);
    /* A prefix with no digit after it is a 0 and an x. */
    text = "0xg";
    CHECK(strtol(text, &end, 16) == 0 && end == text + 1);

    /* The limits, and what lies past them. */
    errno = 0;
    CHECK(strtol("9223372036854775807", NULL, 10) == LONG_MAX && errno == 0);
    CHECK(strtol("-9223372036854775808", NULL, 10) == LONG_MIN && errno == 0);
    text = "9223372036854775808";
    CHECK(strtol(text, &end, 10) == LONG_MAX && errno == ERANGE && end == text + 19);
    errno = 0;
    CHECK(strtol("-9223372036854775809", NULL, 10) == LONG_MIN && errno == ERANGE);
    errno = 0;
    CHECK(strtol("99999999999999999999999999", NULL, 10) == LONG_MAX && errno == ERANGE);

    errno = 0;
    CHECK(strtoul("18446744073709551615", NULL, 10) == ULONG_MAX && errno == 0);
    CHECK(strtoul("18446744073709551616", NULL, 10) == ULONG_MAX && errno == ERANGE);
    errno = 0;
    CHECK(strtoul("0xFFFFFFFFFFFFFFFF", NULL, 0) == ULONG_MAX && errno == 0);
    /* A minus negates in the unsigned type, as C has it. */
    CHECK(strtoul("-1", NULL, 10) == ULONG_MAX && errno == 0);
    text = "42 rest";
    CHECK(strtoul(text, &end, 10) == 42 && end == text + 2);

    /* long long and intmax_t are long here. */
    errno = 0;
    CHECK(strtoll("-9223372036854775808", NULL, 10) == LLONG_MIN && errno == 0);
    CHECK(strtoll("9223372036854775808", NULL, 10) == LLONG_MAX && errno == ERANGE);
    errno = 0;
    CHECK(strtoull("18446744073709551615", NULL, 10) == ULLONG_MAX && errno == 0);
    CHECK(strtoimax("-123456789012", NULL, 10) == INTMAX_C(-123456789012));
    CHECK(strtoumax("ffffffffffffffff", NULL, 16) == UINTMAX_MAX);
    text = "0x7fz";
    CHECK(strtoll(text, &end, 0) == 127 && end == text + 4);

    CHECK(atoi("42") == 42);
    CHECK(atoi("  -42xyz") == -42);
    CHECK(atoi("none") == 0);
    CHECK(atol("123456789012") == 123456789012L);
    CHECK(atoll("-123456789012345") == -123456789012345LL);
}

static void fractions(void)
{
    const char *text;
    char *end;

    CHECK(strtod("0", NULL) == 0.0);
    CHECK(strtod("3.25", NULL) == 3.25);
    CHECK(strtod("-3.25", NULL) == -3.25);
    CHECK(strtod("+.5", NULL) == 0.5);
    CHECK(strtod("5.", NULL) == 5.0);
    CHECK(strtod("1e3", NULL) == 1000.0);
    CHECK(strtod("1E-2", NULL) == 0.01);
    CHECK(strtod("-2.5e+2", NULL) == -250.0);
    CHECK(strtod("  \t12.5", NULL) == 12.5);
    /* Numbers that need the nearest double found, not just a product. */
    CHECK(strtod("0.1", NULL) == 0.1);
    CHECK(strtod("123456789.123456789", NULL) == 123456789.123456789);
    CHECK(strtod("1.7976931348623157e308", NULL) == DBL_MAX);
    CHECK(strtod("2.2250738585072014e-308", NULL) == DBL_MIN);
    CHECK(strtod("9007199254740993", NULL) == 9007199254740992.0);
    /* Hexadecimal, as C99 has it. */
    CHECK(strtod("0x1.8p1", NULL) == 3.0);
    CHECK(strtod("0x10", NULL) == 16.0);

    text = "1.5abc";
    CHECK(strtod(text, &end) == 1.5 && end == text + 3);
    text = "1e";
    CHECK(strtod(text, &end) == 1.0 && end == text + 1);
    text = "abc";
    CHECK(strtod(text, &end) == 0.0 && end == text);
    text = ".";
    CHECK(strtod(text, &end) == 0.0 && end == text);

    text = "inf";
    CHECK(strtod(text, &end) > DBL_MAX && end == text + 3);
    CHECK(strtod("-INFINITY", NULL) < -DBL_MAX);
    text = "nan";
    {
        double not_a_number = strtod(text, &end);

        CHECK(not_a_number != not_a_number && end == text + 3);
    }

    errno = 0;
    CHECK(strtod("1e999", NULL) > DBL_MAX && errno == ERANGE);
    errno = 0;
    CHECK(strtod("-1e999", NULL) < -DBL_MAX && errno == ERANGE);
    /* Too small to be anything: 0. (Whether that is an error C leaves
     * open.) */
    CHECK(strtod("1e-999", NULL) == 0.0);
    errno = 0;
    CHECK(strtod("1.5", NULL) == 1.5 && errno == 0);

    CHECK(atof("2.75") == 2.75);
    CHECK(atof("-1e2x") == -100.0);

    /* A float and a long double, on strtod. */
    CHECK(strtof("0.5", NULL) == 0.5f);
    CHECK(strtof("3.4028235e38", NULL) == FLT_MAX);
    text = "-1.25e2 ";
    CHECK(strtof(text, &end) == -125.0f && end == text + 7);
    errno = 0;
    CHECK(strtof("1e39", NULL) > FLT_MAX && errno == ERANGE);
    errno = 0;
    CHECK(strtof("1e-60", NULL) == 0.0f && errno == ERANGE);
    errno = 0;
    CHECK(strtof("1.5", NULL) == 1.5f && errno == 0);
    CHECK(strtold("2.5", NULL) == 2.5L);
    CHECK(strtold("-1e3", NULL) == -1000.0L);
    text = "0.75!";
    CHECK(strtold(text, &end) == 0.75L && end == text + 4);
}

static int by_int(const void *a, const void *b)
{
    int x = *(const int *)a, y = *(const int *)b;

    return (x > y) - (x < y);
}

static int by_text(const void *a, const void *b)
{
    return strcmp(*(const char *const *)a, *(const char *const *)b);
}

struct record { char name[12]; int key; double weight; };

static int by_key(const void *a, const void *b)
{
    const struct record *x = a, *y = b;

    return (x->key > y->key) - (x->key < y->key);
}

static void sorting(void)
{
    enum { many = 1000 };
    static int numbers[many];
    int few[] = { 5, -1, 3, 3, 0, 9, -7 };
    const char *words[] = { "pear", "apple", "fig", "banana", "cherry" };
    struct record records[5] = {
        { "e", 50, 5.5 }, { "a", 10, 1.5 }, { "d", 40, 4.5 }, { "b", 20, 2.5 }, { "c", 30, 3.5 },
    };
    unsigned state = 12345;
    long before = 0, after = 0;
    int i, ordered = 1, key;
    int *found;

    qsort(few, 7, sizeof few[0], by_int);
    CHECK(few[0] == -7 && few[1] == -1 && few[2] == 0 && few[3] == 3 && few[4] == 3 && few[5] == 5 && few[6] == 9);
    qsort(few, 0, sizeof few[0], by_int);
    qsort(few, 1, sizeof few[0], by_int);
    CHECK(few[0] == -7);

    qsort(words, 5, sizeof words[0], by_text);
    CHECK_TEXT(words[0], "apple");
    CHECK_TEXT(words[1], "banana");
    CHECK_TEXT(words[2], "cherry");
    CHECK_TEXT(words[3], "fig");
    CHECK_TEXT(words[4], "pear");

    /* Items wider than a word move whole. */
    qsort(records, 5, sizeof records[0], by_key);
    for (i = 0; i < 5; i++) {
        ordered &= records[i].key == (i + 1) * 10 && records[i].name[0] == 'a' + i && records[i].weight == i + 1.5;
    }
    CHECK(ordered);

    /* A thousand numbers: in order afterwards, and the same numbers. */
    for (i = 0; i < many; i++) {
        state = state * 1103515245u + 12345u;
        numbers[i] = (int)(state >> 8) % 5000 - 2500;
        before += numbers[i];
    }
    qsort(numbers, many, sizeof numbers[0], by_int);
    ordered = 1;
    for (i = 0; i < many; i++) {
        after += numbers[i];
        if (i > 0) ordered &= numbers[i - 1] <= numbers[i];
    }
    CHECK(ordered);
    CHECK(before == after);
    /* Sorted already, and sorted backwards. */
    qsort(numbers, many, sizeof numbers[0], by_int);
    for (i = 0; i < many / 2; i++) {
        int swap = numbers[i];

        numbers[i] = numbers[many - 1 - i];
        numbers[many - 1 - i] = swap;
    }
    qsort(numbers, many, sizeof numbers[0], by_int);
    ordered = 1;
    for (i = 1; i < many; i++) ordered &= numbers[i - 1] <= numbers[i];
    CHECK(ordered);

    /* Every number in the table is found, and one that is not there is
     * not. */
    ordered = 1;
    for (i = 0; i < many; i++) {
        found = bsearch(&numbers[i], numbers, many, sizeof numbers[0], by_int);
        ordered &= found != NULL && *found == numbers[i];
    }
    CHECK(ordered);
    key = 5000;
    CHECK(bsearch(&key, numbers, many, sizeof numbers[0], by_int) == NULL);
    key = -5000;
    CHECK(bsearch(&key, numbers, many, sizeof numbers[0], by_int) == NULL);
    key = 3;
    CHECK(bsearch(&key, few, 7, sizeof few[0], by_int) != NULL);
    CHECK(bsearch(&key, few, 0, sizeof few[0], by_int) == NULL);
    key = 4;
    CHECK(bsearch(&key, few, 7, sizeof few[0], by_int) == NULL);
}

static void random_numbers(void)
{
    int first[8], i, same = 1, in_range = 1, differ = 0;

    /* Before any srand the sequence is srand(1)'s. */
    for (i = 0; i < 8; i++) first[i] = rand();
    srand(1);
    for (i = 0; i < 8; i++) same &= rand() == first[i];
    CHECK(same);

    srand(2024);
    for (i = 0; i < 8; i++) first[i] = rand();
    srand(2024);
    for (i = 0; i < 8; i++) same &= rand() == first[i];
    CHECK(same);
    srand(2025);
    for (i = 0; i < 8; i++) differ |= rand() != first[i];
    CHECK(differ);

    for (i = 0; i < 1000; i++) {
        int number = rand();

        in_range &= number >= 0 && number <= RAND_MAX;
    }
    CHECK(in_range);
    CHECK(RAND_MAX >= 32767);
}

static void arithmetic(void)
{
    div_t small;
    ldiv_t wide;
    lldiv_t wider;
    imaxdiv_t widest;

    CHECK(abs(-5) == 5 && abs(5) == 5 && abs(0) == 0);
    CHECK(labs(-5000000000L) == 5000000000L);
    CHECK(llabs(-5000000000LL) == 5000000000LL);
    CHECK(imaxabs(INTMAX_C(-7)) == 7);

    /* The quotient is rounded toward zero, and the rest has the
     * numerator's sign. */
    small = div(7, 2);
    CHECK(small.quot == 3 && small.rem == 1);
    small = div(-7, 2);
    CHECK(small.quot == -3 && small.rem == -1);
    small = div(7, -2);
    CHECK(small.quot == -3 && small.rem == 1);
    wide = ldiv(-10000000000L, 3);
    CHECK(wide.quot == -3333333333L && wide.rem == -1);
    wider = lldiv(10000000000LL, -3);
    CHECK(wider.quot == -3333333333LL && wider.rem == 1);
    widest = imaxdiv(INTMAX_C(100), INTMAX_C(7));
    CHECK(widest.quot == 14 && widest.rem == 2);
}

static void environment(void)
{
    CHECK(getenv("cstdlib_no_such_variable") == NULL);
    CHECK(getenv("") == NULL);
}

int main(void)
{
    whole_numbers();
    fractions();
    sorting();
    random_numbers();
    arithmetic();
    environment();
    CHECK(EXIT_SUCCESS == 0 && EXIT_FAILURE == 20);
    return check_summary("cstdlib");
}
