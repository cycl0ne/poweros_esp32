/* SPDX-License-Identifier: MIT */
/*
 * ctype.h: what a character is, and its other case.
 *
 * For the "C" locale, which is the only one: ASCII. Each takes a byte's
 * value (0 to 255, an unsigned char) or EOF; nothing above 127 is of any
 * class, and EOF or any other number is none either and comes back from
 * tolower and toupper unchanged.
 *
 * They are calls of libc.library, as everything is.
 */
#ifndef _CTYPE_H
#define _CTYPE_H

#ifdef __cplusplus
extern "C" {
#endif

int isalnum(int c);
int isalpha(int c);
int isblank(int c);
int iscntrl(int c);
int isdigit(int c);
int isgraph(int c);
int islower(int c);
int isprint(int c);
int ispunct(int c);
int isspace(int c);
int isupper(int c);
int isxdigit(int c);
int tolower(int c);
int toupper(int c);

#ifdef __cplusplus
}
#endif

#endif /* _CTYPE_H */
