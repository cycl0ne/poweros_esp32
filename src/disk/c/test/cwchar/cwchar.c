/* SPDX-License-Identifier: MIT */
/*
 * cwchar: wchar.h, wctype.h and stdlib.h's multibyte calls as a C
 * program sees them - the compiler's wchar_t and its L"..." against the
 * library's UTF-8, wide strings, numbers, wide characters on a stream,
 * what unicode.library says a character is, and printf's %lc and %ls.
 * Its file is T:cwchar.tmp, gone again when it ends. One line for each
 * check that fails, a summary, and the number of failed checks as the
 * return code.
 */
#include <errno.h>
#include <inttypes.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <wctype.h>

#include "../ccheck/check.h"

static const char *const name = "T:cwchar.tmp";

/* "aé€😀z" both ways. */
static const char utf8[] = "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z";
static const wchar_t wide[] = L"aé€\U0001F600z";

static void the_types(void)
{
    /* One code point in a wchar_t, on every machine. */
    CHECK(sizeof(wchar_t) == 4);
    CHECK(sizeof(wint_t) == 4);
    CHECK(sizeof(L"ab") == 12);
    CHECK(wide[3] == 0x1F600);
    CHECK(WCHAR_MAX >= 0x10FFFF);
    CHECK((wchar_t)WEOF != (wchar_t)0x10FFFF);
    CHECK(WEOF == (wint_t)-1);
    CHECK(MB_CUR_MAX == 4);
    CHECK(MB_LEN_MAX == 4);
    {
        mbstate_t state = { 0 };

        CHECK(mbsinit(&state));
        CHECK(mbsinit(NULL));
    }
}

static void one_character(void)
{
    wchar_t c = 0;
    char out[MB_LEN_MAX + 1];
    mbstate_t state = { 0 };

    CHECK(mblen(NULL, 0) == 0);
    CHECK(mbtowc(NULL, NULL, 0) == 0);
    CHECK(wctomb(NULL, L'x') == 0);
    CHECK(mblen("a", 1) == 1);
    CHECK(mblen("\xc3\xa9", 2) == 2);
    CHECK(mblen("\xe2\x82\xac", 3) == 3);
    CHECK(mblen("\xf0\x9f\x98\x80", 4) == 4);
    CHECK(mblen("", 1) == 0);
    CHECK(mbtowc(&c, "\xe2\x82\xac", 3) == 3);
    CHECK(c == L'€');
    CHECK(mbtowc(&c, "\xf4\x8f\xbf\xbf", 4) == 4);
    CHECK(c == 0x10FFFF);
    /* What is no character: too short, too long a form, half a pair,
     * past the last. */
    errno = 0;
    CHECK(mbtowc(&c, "\xe2\x82\xac", 2) == -1);
    CHECK(errno == EILSEQ);
    errno = 0;
    CHECK(mblen("\xc0\x80", 2) == -1);
    CHECK(mblen("\xe0\x80\x80", 3) == -1);
    CHECK(mblen("\xed\xa0\x80", 3) == -1);
    CHECK(mblen("\xf4\x90\x80\x80", 4) == -1);
    CHECK(mblen("\xff", 1) == -1);
    CHECK(errno == EILSEQ);
    errno = 0;

    memset(out, '#', sizeof out);
    CHECK(wctomb(out, L'é') == 2);
    CHECK(memcmp(out, "\xc3\xa9#", 3) == 0);
    CHECK(wctomb(out, 0x1F600) == 4);
    CHECK(memcmp(out, "\xf0\x9f\x98\x80#", 5) == 0);
    CHECK(wctomb(out, (wchar_t)0xD800) == -1);
    CHECK(wctomb(out, (wchar_t)0x110000) == -1);
    CHECK(errno == EILSEQ);
    errno = 0;

    /* A character that comes in pieces. */
    CHECK(mbrtowc(&c, "\xe2", 1, &state) == (size_t)-2);
    CHECK(!mbsinit(&state));
    CHECK(mbrtowc(&c, "\x82", 1, &state) == (size_t)-2);
    CHECK(mbrtowc(&c, "\xac!", 2, &state) == 1);
    CHECK(c == 0x20AC);
    CHECK(mbsinit(&state));
    CHECK(mbrlen("\xf0\x9f", 2, &state) == (size_t)-2);
    CHECK(mbrlen("\x98\x80", 2, &state) == 2);
    CHECK(mbrtowc(&c, "", 1, &state) == 0);
    CHECK(c == 0);
    CHECK(mbrtowc(&c, "\xe2\x28", 2, &state) == (size_t)-1);
    CHECK(errno == EILSEQ);
    errno = 0;
    CHECK(mbsinit(&state));
    CHECK(wcrtomb(out, 0x20AC, &state) == 3);
    CHECK(memcmp(out, "\xe2\x82\xac", 3) == 0);
    CHECK(wcrtomb(NULL, L'x', &state) == 1);
    CHECK(btowc('a') == L'a');
    CHECK(btowc(0xE9) == WEOF);
    CHECK(btowc(EOF) == WEOF);
    CHECK(wctob(L'a') == 'a');
    CHECK(wctob(0xE9) == EOF);
}

static void whole_strings(void)
{
    wchar_t out[16];
    char bytes[32];
    const char *from = utf8;
    const wchar_t *wide_from = wide;
    mbstate_t state = { 0 };

    CHECK(mbstowcs(NULL, utf8, 0) == 5);
    CHECK(mbstowcs(out, utf8, 16) == 5);
    CHECK(wmemcmp(out, wide, 6) == 0);
    CHECK(wcstombs(NULL, wide, 0) == 11);
    CHECK(wcstombs(bytes, wide, sizeof bytes) == 11);
    CHECK_TEXT(bytes, utf8);
    /* No character in part: the euro sign wants three bytes. */
    memset(bytes, '#', sizeof bytes);
    CHECK(wcstombs(bytes, wide, 5) == 3);
    CHECK(memcmp(bytes, "a\xc3\xa9#", 4) == 0);
    errno = 0;
    CHECK(mbstowcs(out, "ab\xff", 16) == (size_t)-1);
    CHECK(errno == EILSEQ);
    errno = 0;

    CHECK(mbsrtowcs(out, &from, 2, &state) == 2);
    CHECK(from == utf8 + 3);
    CHECK(mbsrtowcs(out + 2, &from, 14, &state) == 3);
    CHECK(from == NULL);
    CHECK(wcscmp(out, wide) == 0);
    CHECK(wcsrtombs(bytes, &wide_from, 4, &state) == 3);
    CHECK(wide_from == wide + 2);
    CHECK(wcsrtombs(bytes + 3, &wide_from, 29, &state) == 8);
    CHECK(wide_from == NULL);
    CHECK_TEXT(bytes, utf8);
}

static void wide_strings(void)
{
    wchar_t buffer[32];
    wchar_t *place = NULL;
    static const wchar_t hello[] = L"héllo, wörld";

    CHECK(wcslen(hello) == 12);
    CHECK(wcslen(L"") == 0);
    CHECK(wcscpy(buffer, hello) == buffer);
    CHECK(wcscmp(buffer, hello) == 0);
    CHECK(wcscat(buffer, L"!") == buffer);
    CHECK(wcslen(buffer) == 13);
    CHECK(wcsncat(buffer, L"12345", 2) == buffer);
    CHECK(wcscmp(buffer, L"héllo, wörld!12") == 0);
    wmemset(buffer, L'#', 8);
    CHECK(wcsncpy(buffer, L"ab", 6) == buffer);
    CHECK(buffer[1] == L'b' && buffer[2] == 0 && buffer[5] == 0 && buffer[6] == L'#');
    CHECK(wcscmp(L"abc", L"abd") < 0);
    CHECK(wcscmp(L"z", L"é") < 0);
    CHECK(wcscmp(L"￿", L"\U00010000") < 0);
    CHECK(wcscoll(L"same", L"same") == 0);
    CHECK(wcsncmp(L"abcX", L"abcY", 3) == 0);
    CHECK(wcsxfrm(buffer, hello, 32) == 12);
    CHECK(wcscmp(buffer, hello) == 0);
    CHECK(wcschr(hello, L'l') == hello + 2);
    CHECK(wcsrchr(hello, L'l') == hello + 10);
    CHECK(wcschr(hello, L'ö') == hello + 8);
    CHECK(wcschr(hello, L'x') == NULL);
    CHECK(wcschr(hello, 0) == hello + 12);
    CHECK(wcsstr(hello, L"wör") == hello + 7);
    CHECK(wcsstr(hello, L"world") == NULL);
    CHECK(wcsspn(hello, L"éh") == 2);
    CHECK(wcscspn(hello, L" ,") == 5);
    CHECK(wcspbrk(hello, L" ,") == hello + 5);
    CHECK(wmemchr(hello, L'w', 12) == hello + 7);
    CHECK(wmemchr(hello, L'w', 7) == NULL);
    CHECK(wmemcmp(hello, L"héLLO", 2) == 0);
    CHECK(wmemcmp(hello, L"héLLO", 3) > 0);
    CHECK(wmemcpy(buffer, L"12345678", 9) == buffer);
    CHECK(wmemmove(buffer + 2, buffer, 5) == buffer + 2);
    CHECK(wcscmp(buffer, L"12123458") == 0);

    wcscpy(buffer, L"  one,two , thrée");
    CHECK(wcscmp(wcstok(buffer, L" ,", &place), L"one") == 0);
    CHECK(wcscmp(wcstok(NULL, L" ,", &place), L"two") == 0);
    CHECK(wcscmp(wcstok(NULL, L" ,", &place), L"thrée") == 0);
    CHECK(wcstok(NULL, L" ,", &place) == NULL);
}

static void numbers(void)
{
    wchar_t *end = NULL;
    static const wchar_t plain[] = L"  -123abc";
    static const wchar_t pi[] = L"3.14159xyz";

    CHECK(wcstol(plain, &end, 10) == -123);
    CHECK(end == plain + 6);
    CHECK(wcstol(L"0x1F", NULL, 0) == 31);
    CHECK(wcstoul(L"ffffffffffffffff", NULL, 16) == ULONG_MAX);
    CHECK(wcstoll(L"-9223372036854775808", NULL, 10) == LLONG_MIN);
    CHECK(wcstoull(L"18446744073709551615", NULL, 10) == ULLONG_MAX);
    CHECK(wcstoimax(L"-42", NULL, 10) == -42);
    CHECK(wcstoumax(L"42", NULL, 10) == 42);
    errno = 0;
    CHECK(wcstol(L"99999999999999999999", &end, 10) == LONG_MAX);
    CHECK(errno == ERANGE);
    CHECK(*end == 0);
    errno = 0;
    /* A digit of another script is no digit. */
    CHECK(wcstol(L"٣٤", &end, 10) == 0);
    CHECK(wcstod(pi, &end) == 3.14159);
    CHECK(end == pi + 7);
    CHECK(wcstod(L"0x1p-2", NULL) == 0.25);
    CHECK(wcstof(L"0.1", NULL) == 0.1f);
    CHECK(wcstold(L"2.5", NULL) == 2.5L);
    CHECK(wcstod(L"1e", &end) == 1.0);
    CHECK(*end == L'e');
    CHECK(errno == 0);
}

static void on_a_stream(void)
{
    FILE *file = fopen(name, "w");
    wchar_t line[16];
    char bytes[32];
    size_t length;

    CHECK(file != NULL);
    if (file == NULL) return;
    CHECK(fwide(file, 0) == 0);
    CHECK(fputwc(L'a', file) == L'a');
    CHECK(fwide(file, 0) > 0);
    CHECK(putwc(L'é', file) == L'é');
    CHECK(fputws(L"€\U0001F600z\nsecond\n", file) >= 0);
    errno = 0;
    CHECK(fputwc((wchar_t)0xD800, file) == WEOF);
    CHECK(errno == EILSEQ);
    errno = 0;
    CHECK(fclose(file) == 0);

    /* The bytes in the file are the UTF-8. */
    file = fopen(name, "r");
    CHECK(file != NULL);
    if (file == NULL) return;
    length = fread(bytes, 1, sizeof bytes - 1, file);
    bytes[length] = 0;
    CHECK_TEXT(bytes, "a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80z\nsecond\n");
    rewind(file);
    CHECK(fgetwc(file) == L'a');
    CHECK(getwc(file) == L'é');
    CHECK(ungetwc(L'é', file) == L'é');
    CHECK(fgetc(file) == 0xC3);
    CHECK(fgetc(file) == 0xA9);
    CHECK(fgetws(line, 16, file) == line);
    CHECK(wcscmp(line, L"€\U0001F600z\n") == 0);
    CHECK(fgetws(line, 4, file) == line);
    CHECK(wcscmp(line, L"sec") == 0);
    CHECK(fgetws(line, 16, file) == line);
    CHECK(wcscmp(line, L"ond\n") == 0);
    CHECK(fgetwc(file) == WEOF);
    CHECK(feof(file) && !ferror(file));
    CHECK(fgetws(line, 16, file) == NULL);
    CHECK(fclose(file) == 0);

    /* Bytes that are no character. */
    file = fopen(name, "w");
    if (file == NULL) return;
    CHECK(fputs("ok\xe2\x82Z", file) >= 0);
    CHECK(fclose(file) == 0);
    file = fopen(name, "r");
    if (file == NULL) return;
    CHECK(fgetwc(file) == L'o');
    CHECK(fgetwc(file) == L'k');
    errno = 0;
    CHECK(fgetwc(file) == WEOF);
    CHECK(errno == EILSEQ);
    CHECK(ferror(file) && !feof(file));
    errno = 0;
    clearerr(file);
    CHECK(fgetwc(file) == L'Z');
    CHECK(fclose(file) == 0);
    CHECK(remove(name) == 0);
}

/* unicode.library, through the library: this is the test that it is
 * opened for a program, and closed with it. */
static void classes(void)
{
    int c;

    for (c = 0; c < 128; c++) {
        wint_t w = (wint_t)c;

        if (!!iswalpha(w) != !!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))) break;
        if (!!iswdigit(w) != !!(c >= '0' && c <= '9')) break;
        if (!!iswspace(w) != !!(c == ' ' || (c >= '\t' && c <= '\r'))) break;
        if (towupper(w) != (wint_t)((c >= 'a' && c <= 'z') ? c - 32 : c)) break;
    }
    CHECK(c == 128);

    CHECK(iswalpha(L'é') && iswlower(L'é') && !iswupper(L'é'));
    CHECK(iswalpha(L'É') && iswupper(L'É') && !iswlower(L'É'));
    CHECK(iswalpha(L'中') && iswalnum(L'中') && !iswupper(L'中'));
    CHECK(iswalpha(L'ж') && iswprint(L'ж') && iswgraph(L'ж'));
    CHECK(!iswalpha(L'€') && iswpunct(L'€') && iswgraph(L'€'));
    CHECK(!iswdigit(L'٣') && iswalnum(L'٣') && !iswxdigit(L'٣'));
    CHECK(iswspace(L' ') && iswblank(L' ') && !iswgraph(L' ') && iswprint(L' '));
    CHECK(!iswspace(L' ') && iswprint(L' '));
    CHECK(iswcntrl(0x85) && iswspace(0x85) && !iswprint(0x85));
    CHECK(iswcntrl(L' ') && !iswprint(L' '));
    CHECK(iswpunct(L'¿') && !iswalnum(L'¿'));
    CHECK(!iswalpha(WEOF) && !iswprint(WEOF) && !iswspace(WEOF) && !iswcntrl(WEOF));
    CHECK(!iswprint(0x110000) && !iswprint(0xD800));

    CHECK(towupper(L'é') == L'É');
    CHECK(towlower(L'É') == L'é');
    CHECK(towupper(L'σ') == L'Σ');
    CHECK(towlower(L'Ж') == L'ж');
    CHECK(towupper(L'ß') == L'ß');
    CHECK(towupper(L'中') == L'中');
    CHECK(towlower(0x10400) == 0x10428);
    CHECK(towupper(WEOF) == WEOF);

    CHECK(wctype("alpha") != 0 && wctype("xdigit") != 0);
    CHECK(wctype("letters") == 0);
    CHECK(iswctype(L'é', wctype("alpha")));
    CHECK(iswctype(L'é', wctype("lower")));
    CHECK(!iswctype(L'é', wctype("upper")));
    CHECK(!iswctype(L'é', 0));
    CHECK(wctrans("toupper") != 0 && wctrans("tolower") != 0);
    CHECK(wctrans("totitle") == 0);
    CHECK(towctrans(L'é', wctrans("toupper")) == L'É');
    CHECK(towctrans(L'É', wctrans("tolower")) == L'é');
    CHECK(towctrans(L'é', 0) == L'é');
}

static void printed(void)
{
    char text[64];
    static const wchar_t broken[] = { L'o', L'k', (wchar_t)0xD800, 0 };

    CHECK(snprintf(text, sizeof text, "%ls", wide) == 11);
    CHECK_TEXT(text, utf8);
    CHECK(snprintf(text, sizeof text, "%lc%lc", (wint_t)L'é', (wint_t)L'€') == 5);
    CHECK_TEXT(text, "\xc3\xa9\xe2\x82\xac");
    /* Width and precision count bytes; no character is cut. */
    CHECK(snprintf(text, sizeof text, "[%5lc]", (wint_t)L'€') == 7);
    CHECK_TEXT(text, "[  \xe2\x82\xac]");
    CHECK(snprintf(text, sizeof text, "[%.5ls]", wide) == 5);
    CHECK_TEXT(text, "[a\xc3\xa9]");
    CHECK(snprintf(text, sizeof text, "[%-8.6ls]", wide) == 10);
    CHECK_TEXT(text, "[a\xc3\xa9\xe2\x82\xac  ]");
    CHECK(snprintf(text, sizeof text, "%s and %ls", "bytes", L"wide") == 14);
    CHECK_TEXT(text, "bytes and wide");
    errno = 0;
    CHECK(snprintf(text, sizeof text, "x%ls", broken) == -1);
    CHECK(errno == EILSEQ);
    errno = 0;
    /* And back through scanf. */
    {
        wchar_t back[8];

        snprintf(text, sizeof text, "%ls", L"中文");
        CHECK(sscanf(text, "%7ls", back) == 1);
        CHECK(wcscmp(back, L"中文") == 0);
    }
}

int main(void)
{
    the_types();
    one_character();
    whole_strings();
    wide_strings();
    numbers();
    on_a_stream();
    classes();
    printed();
    CHECK(errno == 0);
    return check_summary("cwchar");
}
