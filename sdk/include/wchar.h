/* SPDX-License-Identifier: MIT */
/*
 * wchar.h: wide characters - text as an array of code points - and the
 * way between them and text as bytes.
 *
 * A wide character is a Unicode code point, and a multibyte character is
 * its UTF-8, in every locale: PowerOS has one encoding. wchar_t is the
 * compiler's (32 bits wide on every machine; unsigned on AArch64, signed
 * on RISC-V and x86-64), and so is wint_t. Only well-formed UTF-8 is
 * read: the shortest form of each character, no half of a UTF-16 pair
 * (U+D800 to U+DFFF), nothing above U+10FFFF. What is not is refused
 * with errno EILSEQ. MB_CUR_MAX (stdlib.h) and MB_LEN_MAX (limits.h) are
 * 4.
 *
 * Every call is libc.library's. wcscoll is its wcscmp under a second
 * name - the only locale is "C", whose order is the code points' -, and
 * so are getwc (fgetwc), putwc (fputwc), wcstoll (wcstol) and wcstoull
 * (wcstoul). wcstold reads at the precision of a double.
 *
 * Wide characters on a stream are UTF-8 on the same stream the calls of
 * stdio.h read and write: fputwc writes the bytes fputc would be handed,
 * and the two kinds of call may be mixed. fwide answers what a stream
 * was made by the wide calls or by fwide itself; the calls of bytes set
 * nothing.
 *
 * printf writes a wide character and a wide string by %lc and %ls, and
 * scanf reads them by %lc, %ls and %l[ (stdio.h).
 *
 * Not here: the wide printf and scanf families (wprintf, swprintf,
 * wscanf ...) and wcsftime.
 */
#ifndef _WCHAR_H
#define _WCHAR_H

#define __need_size_t
#define __need_wchar_t
#define __need_NULL
#include <stddef.h>
/* WCHAR_MIN and WCHAR_MAX, which are the compiler's. */
#include <stdint.h>
/* FILE. */
#include <stdio.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef _WINT_T
#define _WINT_T
typedef __WINT_TYPE__ wint_t;
#endif

#ifndef WEOF
#define WEOF            ((wint_t)-1)
#endif

/* What is kept of a character whose bytes come in pieces. All zeros
 * between two characters: `mbstate_t state = {0};`. */
typedef struct {
    unsigned int __state;
    unsigned int __value;
} mbstate_t;

wint_t btowc(int byte);
int wctob(wint_t character);
int mbsinit(const mbstate_t *state);
size_t mbrlen(const char *__restrict text, size_t most, mbstate_t *__restrict state);
size_t mbrtowc(wchar_t *__restrict to, const char *__restrict text, size_t most, mbstate_t *__restrict state);
size_t wcrtomb(char *__restrict to, wchar_t character, mbstate_t *__restrict state);
size_t mbsrtowcs(wchar_t *__restrict to, const char **__restrict from, size_t count, mbstate_t *__restrict state);
size_t wcsrtombs(char *__restrict to, const wchar_t **__restrict from, size_t count, mbstate_t *__restrict state);

size_t wcslen(const wchar_t *text);
wchar_t *wcscpy(wchar_t *__restrict to, const wchar_t *__restrict from);
wchar_t *wcsncpy(wchar_t *__restrict to, const wchar_t *__restrict from, size_t count);
wchar_t *wcscat(wchar_t *__restrict to, const wchar_t *__restrict from);
wchar_t *wcsncat(wchar_t *__restrict to, const wchar_t *__restrict from, size_t count);
int wcscmp(const wchar_t *a, const wchar_t *b);
int wcsncmp(const wchar_t *a, const wchar_t *b, size_t count);
int wcscoll(const wchar_t *a, const wchar_t *b);
size_t wcsxfrm(wchar_t *__restrict to, const wchar_t *__restrict from, size_t count);
wchar_t *wcschr(const wchar_t *text, wchar_t character);
wchar_t *wcsrchr(const wchar_t *text, wchar_t character);
wchar_t *wcsstr(const wchar_t *__restrict text, const wchar_t *__restrict part);
size_t wcsspn(const wchar_t *text, const wchar_t *set);
size_t wcscspn(const wchar_t *text, const wchar_t *set);
wchar_t *wcspbrk(const wchar_t *text, const wchar_t *set);
wchar_t *wcstok(wchar_t *__restrict text, const wchar_t *__restrict separators, wchar_t **__restrict state);

wchar_t *wmemchr(const wchar_t *block, wchar_t character, size_t count);
int wmemcmp(const wchar_t *a, const wchar_t *b, size_t count);
wchar_t *wmemcpy(wchar_t *__restrict to, const wchar_t *__restrict from, size_t count);
wchar_t *wmemmove(wchar_t *to, const wchar_t *from, size_t count);
wchar_t *wmemset(wchar_t *block, wchar_t character, size_t count);

long wcstol(const wchar_t *__restrict text, wchar_t **__restrict end, int radix);
unsigned long wcstoul(const wchar_t *__restrict text, wchar_t **__restrict end, int radix);
long long wcstoll(const wchar_t *__restrict text, wchar_t **__restrict end, int radix);
unsigned long long wcstoull(const wchar_t *__restrict text, wchar_t **__restrict end, int radix);
double wcstod(const wchar_t *__restrict text, wchar_t **__restrict end);
float wcstof(const wchar_t *__restrict text, wchar_t **__restrict end);
long double wcstold(const wchar_t *__restrict text, wchar_t **__restrict end);

wint_t fgetwc(FILE *stream);
wint_t getwc(FILE *stream);
wint_t getwchar(void);
wint_t fputwc(wchar_t character, FILE *stream);
wint_t putwc(wchar_t character, FILE *stream);
wint_t putwchar(wchar_t character);
wchar_t *fgetws(wchar_t *__restrict buffer, int size, FILE *__restrict stream);
int fputws(const wchar_t *__restrict text, FILE *__restrict stream);
wint_t ungetwc(wint_t character, FILE *stream);
int fwide(FILE *stream, int mode);

#ifdef __cplusplus
}
#endif

#endif /* _WCHAR_H */
