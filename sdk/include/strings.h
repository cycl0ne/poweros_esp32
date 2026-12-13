/* SPDX-License-Identifier: MIT */
/*
 * strings.h: BSD's and POSIX's string calls that C's string.h has not -
 * comparing without regard to case, and the old names for blocks of
 * bytes.
 *
 * Every call is libc.library's. Case is ASCII's: `A` to `Z` are equal
 * to `a` to `z`, and no other byte is equal to another. index and
 * rindex are the library's strchr and strrchr under a second name.
 * string.h includes this file, as BSD's does.
 */
#ifndef _STRINGS_H
#define _STRINGS_H

#define __need_size_t
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

int strcasecmp(const char *a, const char *b);
int strncasecmp(const char *a, const char *b, size_t count);

void bzero(void *block, size_t length);
void bcopy(const void *from, void *to, size_t length);
int bcmp(const void *a, const void *b, size_t length);

/* The lowest bit set, counted from 1; 0 for 0. */
int ffs(int bits);

char *index(const char *text, int byte);
char *rindex(const char *text, int byte);

#ifdef __cplusplus
}
#endif

#endif /* _STRINGS_H */
