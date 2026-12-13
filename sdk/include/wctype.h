/* SPDX-License-Identifier: MIT */
/*
 * wctype.h: what a wide character is - a letter, a space, a digit - and
 * its other case.
 *
 * Every call is libc.library's. ASCII is answered as ctype.h answers
 * it; a character above ASCII is asked of unicode.library, which the
 * library opens for the program when the first such character comes:
 * - iswalpha: Unicode's letters, and the decimal digits of other
 *   scripts; iswdigit and iswxdigit are ASCII's alone, as C has it;
 * - iswupper and iswlower: capitals (and title-case letters) and small
 *   letters;
 * - iswspace: Unicode's white space but the spaces that do not break a
 *   line (U+00A0, U+2007, U+202F); iswblank: the spaces within a line;
 * - iswcntrl: the control characters and the two separators of lines
 *   and paragraphs; iswprint: every character there is but those;
 *   iswgraph: what is printed and no space; iswpunct: what is iswgraph
 *   and not iswalnum.
 * towlower and towupper are Unicode's simple case, one character for
 * one: the sharp s has no capital. A number that is no character - WEOF
 * among them - is in no class and is its own other case.
 */
#ifndef _WCTYPE_H
#define _WCTYPE_H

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

/* What wctype and wctrans answer: 0 for a name that is none. */
typedef unsigned long wctype_t;
typedef unsigned long wctrans_t;

int iswalnum(wint_t character);
int iswalpha(wint_t character);
int iswblank(wint_t character);
int iswcntrl(wint_t character);
int iswdigit(wint_t character);
int iswgraph(wint_t character);
int iswlower(wint_t character);
int iswprint(wint_t character);
int iswpunct(wint_t character);
int iswspace(wint_t character);
int iswupper(wint_t character);
int iswxdigit(wint_t character);

wint_t towlower(wint_t character);
wint_t towupper(wint_t character);

/* "alnum", "alpha", "blank", "cntrl", "digit", "graph", "lower",
 * "print", "punct", "space", "upper", "xdigit". */
wctype_t wctype(const char *name);
int iswctype(wint_t character, wctype_t class_);
/* "tolower", "toupper". */
wctrans_t wctrans(const char *name);
wint_t towctrans(wint_t character, wctrans_t mapping);

#ifdef __cplusplus
}
#endif

#endif /* _WCTYPE_H */
