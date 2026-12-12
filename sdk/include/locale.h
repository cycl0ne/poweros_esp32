/* SPDX-License-Identifier: MIT */
/*
 * locale.h: the program's locale, which is the "C" locale.
 *
 * Both calls are libc.library's (since 1.1). The library has one
 * locale: the decimal point is a point, letters are ASCII's, strings
 * compare byte by byte, days and months have their English names.
 * setlocale answers "C" for the names "C", "POSIX" and "" and for a
 * null, which asks; for any other name it answers a null and nothing
 * changes. localeconv answers a struct lconv with "." for the decimal
 * point, empty texts and CHAR_MAX for the rest.
 *
 * The user's language and country are locale.library's and are not
 * looked at: a C program reads and writes numbers the same on every
 * machine. The numbers and the layout are sdk/libs/libc/libc.zig's.
 *
 * Not here: newlocale, uselocale and the other calls of POSIX's
 * locale_t.
 */
#ifndef _LOCALE_H
#define _LOCALE_H

#define __need_NULL
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* The parts of a locale setlocale is asked about. */
#define LC_CTYPE        0
#define LC_NUMERIC      1
#define LC_TIME         2
#define LC_COLLATE      3
#define LC_MONETARY     4
#define LC_MESSAGES     5
#define LC_ALL          6

/* How numbers and money are written. An empty text and a CHAR_MAX say
 * that the locale says nothing. */
struct lconv {
    char *decimal_point;
    char *thousands_sep;
    char *grouping;
    char *int_curr_symbol;
    char *currency_symbol;
    char *mon_decimal_point;
    char *mon_thousands_sep;
    char *mon_grouping;
    char *positive_sign;
    char *negative_sign;
    char int_frac_digits;
    char frac_digits;
    char p_cs_precedes;
    char p_sep_by_space;
    char n_cs_precedes;
    char n_sep_by_space;
    char p_sign_posn;
    char n_sign_posn;
    char int_p_cs_precedes;
    char int_p_sep_by_space;
    char int_n_cs_precedes;
    char int_n_sep_by_space;
    char int_p_sign_posn;
    char int_n_sign_posn;
};

/* Both answers are the library's own: read, never written or freed. */
char *setlocale(int category, const char *name);
struct lconv *localeconv(void);

#ifdef __cplusplus
}
#endif

#endif /* _LOCALE_H */
