/* SPDX-License-Identifier: MIT */
/*
 * string.h: strings, and blocks of bytes.
 *
 * Where each call is:
 * - Every call but memcpy, memmove and memset is libc.library's.
 *   strdup's copy is on the program's heap, for free. strerror's text is
 *   the library's own, in English. strtok keeps its place in the
 *   program's base of the library. The only locale is "C", whose order
 *   is the bytes': strcoll is strcmp under a second name, and strxfrm a
 *   copy.
 * - memcpy, memmove and memset are exec's loops (CopyMem, SetMem), which
 *   every program is linked with (sdk/program.zig).
 *
 * Text is bytes. Where a call would have to know what a character is, it
 * is UTF-8.
 */
#ifndef _STRING_H
#define _STRING_H

#define __need_size_t
#define __need_NULL
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

void *memcpy(void *__restrict to, const void *__restrict from, size_t length);
void *memmove(void *to, const void *from, size_t length);
void *memset(void *block, int byte, size_t length);
void *memchr(const void *block, int byte, size_t length);
int memcmp(const void *a, const void *b, size_t length);

size_t strlen(const char *text);
size_t strnlen(const char *text, size_t most);

char *strcpy(char *__restrict to, const char *__restrict from);
char *strncpy(char *__restrict to, const char *__restrict from, size_t count);
char *strcat(char *__restrict to, const char *__restrict from);
char *strncat(char *__restrict to, const char *__restrict from, size_t count);
char *strdup(const char *text);

int strcmp(const char *a, const char *b);
int strncmp(const char *a, const char *b, size_t count);
int strcoll(const char *a, const char *b);
size_t strxfrm(char *__restrict to, const char *__restrict from, size_t count);

char *strchr(const char *text, int byte);
char *strrchr(const char *text, int byte);
char *strstr(const char *text, const char *part);
size_t strspn(const char *text, const char *set);
size_t strcspn(const char *text, const char *set);
char *strpbrk(const char *text, const char *set);
char *strtok(char *__restrict text, const char *__restrict separators);
char *strtok_r(char *__restrict text, const char *__restrict separators, char **__restrict state);

char *strerror(int code);

#ifdef __cplusplus
}
#endif

#endif /* _STRING_H */
