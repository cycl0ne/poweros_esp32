/* SPDX-License-Identifier: MIT */
/*
 * cscanf: the scanf family as a C program calls it - every kind of
 * pointer through `...` and through a va_list, from a string, from a
 * file and from stdin. (What a format may be, vector by vector, is the
 * host tests' - src/disk/libs/libc/tests/scan.zig; this is the way from
 * C's arguments to the library and back.) Its file is T:cscanf.tmp, gone
 * again when it ends. One line for each check that fails, a summary, and
 * the number of failed checks as the return code.
 *
 *     cscanf                 checks everything but stdin
 *     cscanf typed           and reads "12 abc 3.5" and a line from stdin:
 *
 *     Echo "12 abc 3.5" >T:cscanf.in
 *     Echo "the last line" >>T:cscanf.in
 *     cscanf <T:cscanf.in typed
 */
#include <errno.h>
#include <inttypes.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include "../ccheck/check.h"

static const char *const name = "T:cscanf.tmp";

static void whole_numbers(void)
{
    int i = 0, j = 0, k = 0;
    unsigned int u = 0, uo = 0, ux = 0;
    signed char sc = 0;
    unsigned char uc = 0;
    short s = 0;
    unsigned short us = 0;
    long l = 0;
    unsigned long ul = 0;
    long long ll = 0;
    unsigned long long ull = 0;
    intmax_t im = 0;
    uintmax_t um = 0;
    size_t z = 0;
    ptrdiff_t t = 0;
    void *p = &i;

    CHECK(sscanf("42", "%d", &i) == 1);
    CHECK(i == 42);
    CHECK(sscanf("  -17 0x1F 017", "%d %i %i", &i, &j, &k) == 3);
    CHECK(i == -17 && j == 31 && k == 15);
    CHECK(sscanf("4294967295 777 ff", "%u %o %x", &u, &uo, &ux) == 3);
    CHECK(u == 4294967295u && uo == 0777 && ux == 255);
    CHECK(sscanf("-100 200 -30000 60000", "%hhd %hhu %hd %hu", &sc, &uc, &s, &us) == 4);
    CHECK(sc == -100 && uc == 200 && s == -30000 && us == 60000);
    CHECK(sscanf("-9223372036854775807 18446744073709551615", "%ld %lu", &l, &ul) == 2);
    CHECK(l == -9223372036854775807L && ul == 18446744073709551615UL);
    CHECK(sscanf("9223372036854775807 ffffffffffffffff", "%lld %llx", &ll, &ull) == 2);
    CHECK(ll == 9223372036854775807LL && ull == 0xffffffffffffffffULL);
    CHECK(sscanf("-5 6 7 -8", "%jd %ju %zu %td", &im, &um, &z, &t) == 4);
    CHECK(im == -5 && um == 6 && z == 7 && t == -8);
    CHECK(sscanf("0x1234abcd", "%p", &p) == 1);
    CHECK(p == (void *)0x1234abcd);
    CHECK(sscanf("(nil)", "%p", &p) == 1);
    CHECK(p == NULL);
    /* What printf writes of a pointer, scanf reads. */
    {
        char text[32];
        void *back = NULL;

        snprintf(text, sizeof text, "%p", (void *)&i);
        CHECK(sscanf(text, "%p", &back) == 1);
        CHECK(back == (void *)&i);
    }
    /* A width, a directive that stores nothing, and where the walk is. */
    CHECK(sscanf("123456789", "%3d%*2d%2d%n", &i, &j, &k) == 2);
    CHECK(i == 123 && j == 67 && k == 7);
    /* The ends: no number, no input. */
    i = 5;
    CHECK(sscanf("abc", "%d", &i) == 0);
    CHECK(sscanf("", "%d", &i) == EOF);
    CHECK(sscanf("   ", "%d", &i) == EOF);
    CHECK(sscanf("0x", "%x", &u) == 0);
    CHECK(i == 5);
    CHECK(sscanf("7 x", "%d %d", &i, &j) == 1);
    CHECK(i == 7);
}

/* inttypes.h's letters for the types of stdint.h. */
static void fixed_widths(void)
{
    int8_t a = 0;
    uint8_t b = 0;
    int16_t c = 0;
    uint16_t d = 0;
    int32_t e = 0;
    uint32_t f = 0;
    int64_t g = 0;
    uint64_t h = 0;
    intptr_t ip = 0;
    uintptr_t up = 0;
    int_least16_t least = 0;
    int_fast32_t fast = 0;

    CHECK(sscanf("-8 ff", "%" SCNd8 " %" SCNx8, &a, &b) == 2);
    CHECK(a == -8 && b == 0xff);
    CHECK(sscanf("-16 65535", "%" SCNi16 " %" SCNu16, &c, &d) == 2);
    CHECK(c == -16 && d == 65535);
    CHECK(sscanf("-32 37777777777", "%" SCNd32 " %" SCNo32, &e, &f) == 2);
    CHECK(e == -32 && f == 0xffffffffu);
    CHECK(sscanf("-64 fedcba9876543210", "%" SCNd64 " %" SCNx64, &g, &h) == 2);
    CHECK(g == -64 && h == 0xfedcba9876543210u);
    CHECK(sscanf("-1 2 -3 4", "%" SCNdPTR " %" SCNuPTR " %" SCNdLEAST16 " %" SCNdFAST32, &ip, &up, &least, &fast) == 4);
    CHECK(ip == -1 && up == 2 && least == -3 && fast == 4);
    /* And back through printf. */
    {
        char text[64];
        int64_t back = 0;

        snprintf(text, sizeof text, "%" PRId64, INT64_MIN);
        CHECK(sscanf(text, "%" SCNd64, &back) == 1);
        CHECK(back == INT64_MIN);
    }
}

static void floating_point(void)
{
    float f = 0;
    double d = 0;
    long double ld = 0;
    float f2 = 0;
    double d2 = 0;

    CHECK(sscanf("3.25 -1.5e3 2.5", "%f %lf %Lf", &f, &d, &ld) == 3);
    CHECK(f == 3.25f && d == -1500.0 && ld == 2.5L);
    CHECK(sscanf("0x1.8p1 inf", "%a %lg", &f, &d) == 2);
    CHECK(f == 3.0f && d > 1e308);
    CHECK(sscanf("nan", "%le", &d) == 1);
    CHECK(d != d);
    /* The nearest float and the nearest double, each from the digits. */
    CHECK(sscanf("0.1 0.1", "%f %lf", &f, &d) == 2);
    CHECK(f == 0.1f && d == 0.1);
    CHECK(sscanf("16777217 9007199254740993", "%f %lf", &f, &d) == 2);
    CHECK(f == 16777216.0f && d == 9007199254740992.0);
    /* What printf writes of a double with 17 digits, scanf reads back. */
    {
        char text[64];
        double back = 0;

        snprintf(text, sizeof text, "%.17g", 0.1 + 0.2);
        CHECK(sscanf(text, "%lf", &back) == 1);
        CHECK(back == 0.1 + 0.2);
    }
    /* The beginning of a number that never comes. */
    f2 = 7;
    d2 = 7;
    CHECK(sscanf("1e+x", "%f", &f2) == 0);
    CHECK(sscanf(".", "%lf", &d2) == 0);
    CHECK(sscanf("", "%lf", &d2) == EOF);
    CHECK(f2 == 7 && d2 == 7);
    CHECK(sscanf("3.14159", "%4lf", &d) == 1);
    CHECK(d == 3.14);
}

static void bytes_and_strings(void)
{
    char a[16], b[16], c = 0;
    wchar_t wide[16];
    wchar_t one = 0;
    int n = -1;
    long ln = -1;
    short hn = -1;

    CHECK(sscanf("hello  world", "%s %s%n", a, b, &n) == 2);
    CHECK_TEXT(a, "hello");
    CHECK_TEXT(b, "world");
    CHECK(n == 12);
    CHECK(sscanf("abcdefgh", "%5s%s", a, b) == 2);
    CHECK_TEXT(a, "abcde");
    CHECK_TEXT(b, "fgh");
    CHECK(sscanf(" x", "%c", &c) == 1);
    CHECK(c == ' ');
    CHECK(sscanf(" x", " %c", &c) == 1);
    CHECK(c == 'x');
    memset(a, '#', sizeof a);
    CHECK(sscanf("abcdef", "%3c", a) == 1);
    CHECK(memcmp(a, "abc#", 4) == 0);
    CHECK(sscanf("key = some value\n", "%[^ =] = %[^\n]", a, b) == 2);
    CHECK_TEXT(a, "key");
    CHECK_TEXT(b, "some value");
    CHECK(sscanf("DeadBeef!", "%[0-9a-fA-F]%c", a, &c) == 2);
    CHECK_TEXT(a, "DeadBeef");
    CHECK(c == '!');
    CHECK(sscanf("]]x", "%[]]", a) == 1);
    CHECK_TEXT(a, "]]");
    CHECK(sscanf("abc", "%[xyz]", a) == 0);
    CHECK(sscanf("12:34", "%d:%d%ln%hn", &n, &n, &ln, &hn) == 2);
    CHECK(ln == 5 && hn == 5);
    CHECK(sscanf("50% off", "%d%% %s", &n, a) == 2);
    CHECK(n == 50);
    CHECK_TEXT(a, "off");

    /* Wide characters, read from UTF-8. */
    CHECK(sscanf("h\xc3\xa9llo w\xc3\xb6rld", "%ls", wide) == 1);
    CHECK(wcscmp(wide, L"héllo") == 0);
    CHECK(sscanf("\xe2\x82\xac", "%3lc", &one) == 1);
    CHECK(one == 0x20AC);
    CHECK(sscanf("\xe4\xb8\xad\xe6\x96\x87, x", "%l[^,]", wide) == 1);
    CHECK(wcscmp(wide, L"中文") == 0);
    errno = 0;
    CHECK(sscanf("\xff", "%ls", wide) == EOF);
    CHECK(errno == EILSEQ);
    errno = 0;
}

/* vsscanf and vfscanf, as a program's own reading function hands them a
 * va_list. */
static int read_text(const char *text, const char *format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = vsscanf(text, format, list);
    va_end(list);
    return count;
}

static int read_stream(FILE *stream, const char *format, ...)
{
    va_list list;
    int count;

    va_start(list, format);
    count = vfscanf(stream, format, list);
    va_end(list);
    return count;
}

/* Nine pointers: past what the registers of any of the machines hold. */
static void through_a_list(void)
{
    int a = 0, b = 0, c = 0;
    long d = 0;
    double e = 0;
    float f = 0;
    char g[8], h = 0;
    short i = 0;
    int n = 0;

    CHECK(read_text("1 2 3 4 5.5 6.5 seven 8 9", "%d %d %d %ld %lf %f %7s %c %hd%n", &a, &b, &c, &d, &e, &f, g, &h, &i, &n) == 9);
    CHECK(a == 1 && b == 2 && c == 3 && d == 4);
    CHECK(e == 5.5 && f == 6.5f);
    CHECK_TEXT(g, "seven");
    CHECK(h == '8' && i == 9 && n == 25);
    /* The same through `...` itself. */
    a = b = c = n = 0;
    CHECK(sscanf("1 2 3 4 5.5 6.5 seven 8 9", "%d %d %d %ld %lf %f %7s %c %hd%n", &a, &b, &c, &d, &e, &f, g, &h, &i, &n) == 9);
    CHECK(a == 1 && b == 2 && c == 3 && n == 25);
}

static void from_a_file(void)
{
    FILE *file = fopen(name, "w");
    int x = 0, y = 0;
    char word[16];
    float number = 0;

    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fputs("42 abc\n0xg 1e+x 3.5\nlast 7", file) >= 0);
    CHECK(fclose(file) == 0);
    file = fopen(name, "r");
    CHECK(file != NULL);
    if (file == NULL) return;

    CHECK(fscanf(file, "%d", &x) == 1);
    CHECK(x == 42);
    /* The byte behind the number is still to come. */
    CHECK(ftell(file) == 2);
    CHECK(fgetc(file) == ' ');
    CHECK(fscanf(file, "%15s", word) == 1);
    CHECK_TEXT(word, "abc");
    CHECK(fgetc(file) == '\n');
    /* "0x" and "1e+" are taken before what follows shows that no number
     * comes. */
    CHECK(fscanf(file, "%x", (unsigned int *)&x) == 0);
    CHECK(fgetc(file) == 'g');
    CHECK(fscanf(file, "%f", &number) == 0);
    CHECK(fgetc(file) == 'x');
    CHECK(read_stream(file, "%f %15s %d", &number, word, &y) == 3);
    CHECK(number == 3.5f);
    CHECK_TEXT(word, "last");
    CHECK(y == 7);
    CHECK(feof(file));
    CHECK(fscanf(file, "%d", &x) == EOF);
    CHECK(!ferror(file));
    /* A byte pushed back is the first one read. */
    rewind(file);
    CHECK(ungetc('1', file) == '1');
    CHECK(fscanf(file, "%d", &x) == 1);
    CHECK(x == 142);
    CHECK(fclose(file) == 0);
    CHECK(remove(name) == 0);

    /* A stream that may not be read. */
    file = fopen(name, "w");
    CHECK(file != NULL);
    if (file == NULL) return;
    errno = 0;
    CHECK(fscanf(file, "%d", &x) == EOF);
    CHECK(errno == EBADF);
    errno = 0;
    CHECK(fclose(file) == 0);
    CHECK(remove(name) == 0);
}

/* stdin holds "12 abc 3.5", a newline, "the last line" and a newline. */
static void from_stdin(void)
{
    int x = 0;
    char word[16], line[32];
    double number = 0;

    CHECK(scanf("%d %15s", &x, word) == 2);
    CHECK(x == 12);
    CHECK_TEXT(word, "abc");
    CHECK(scanf("%lf", &number) == 1);
    CHECK(number == 3.5);
    /* The newline is still there; white space in the format takes it. */
    CHECK(getchar() == '\n');
    CHECK(ungetc('\n', stdin) == '\n');
    CHECK(scanf(" %31[^\n]", line) == 1);
    CHECK_TEXT(line, "the last line");
    CHECK(scanf("%d", &x) == EOF);
    CHECK(feof(stdin));
}

int main(int argc, char **argv)
{
    whole_numbers();
    fixed_widths();
    floating_point();
    bytes_and_strings();
    through_a_list();
    from_a_file();
    if (argc > 1 && strcmp(argv[1], "typed") == 0) from_stdin();
    CHECK(errno == 0);
    return check_summary("cscanf");
}
