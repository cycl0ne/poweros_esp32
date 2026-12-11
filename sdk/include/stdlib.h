/* SPDX-License-Identifier: MIT */
/*
 * stdlib.h: memory, numbers read from text, sorting, and the program's
 * end.
 *
 * Where each call is:
 * - Every call but exit, _Exit and abort is libc.library's. The heap is
 *   the program's own, a pool of exec's, and what the program has not
 *   freed when it ends is given back for it. long and long long are both
 *   64 bits wide here: llabs, lldiv, atoll, strtoll and strtoull are the
 *   library's labs, ldiv, atol, strtol and strtoul under a second name.
 *   strtold reads at the precision of a double: its answer is strtod's,
 *   widened.
 * - exit, _Exit and abort are the program's start (sdk/libc/start.zig),
 *   since they leave the program from wherever it is. atexit takes 32
 *   functions; exit has them called last first and ends the program,
 *   and the code goes to the shell as it is. abort says so on stderr and
 *   ends the program with EXIT_FAILURE.
 *
 * EXIT_FAILURE is 20: dos's RETURN_FAIL, which a script's FAILAT sees.
 *
 * A program that wants more stack than 256 KiB for main defines
 * `unsigned long __stack_size` with the size in bytes.
 *
 * Not here yet: system, the multibyte calls (mblen, mbstowcs ...),
 * quick_exit and aligned_alloc. The numbers are sdk/libs/libc/libc.zig's.
 */
#ifndef _STDLIB_H
#define _STDLIB_H

#define __need_size_t
#define __need_NULL
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define EXIT_SUCCESS    0
#define EXIT_FAILURE    20

#define RAND_MAX        0x7FFFFFFF

typedef struct { int quot; int rem; } div_t;
typedef struct { long quot; long rem; } ldiv_t;
typedef struct { long long quot; long long rem; } lldiv_t;

void *malloc(size_t size);
void *calloc(size_t count, size_t size);
void *realloc(void *block, size_t size);
void free(void *block);

int atoi(const char *text);
long atol(const char *text);
long long atoll(const char *text);
double atof(const char *text);
long strtol(const char *__restrict text, char **__restrict end, int radix);
unsigned long strtoul(const char *__restrict text, char **__restrict end, int radix);
long long strtoll(const char *__restrict text, char **__restrict end, int radix);
unsigned long long strtoull(const char *__restrict text, char **__restrict end, int radix);
double strtod(const char *__restrict text, char **__restrict end);
float strtof(const char *__restrict text, char **__restrict end);
long double strtold(const char *__restrict text, char **__restrict end);

void qsort(void *items, size_t count, size_t size, int (*compare)(const void *, const void *));
void *bsearch(const void *key, const void *items, size_t count, size_t size, int (*compare)(const void *, const void *));

int rand(void);
void srand(unsigned int seed);

int abs(int n);
long labs(long n);
long long llabs(long long n);
div_t div(int numerator, int denominator);
ldiv_t ldiv(long numerator, long denominator);
lldiv_t lldiv(long long numerator, long long denominator);

char *getenv(const char *name);

int atexit(void (*handler)(void));
__attribute__((__noreturn__)) void exit(int code);
__attribute__((__noreturn__)) void _Exit(int code);
__attribute__((__noreturn__)) void abort(void);

#ifdef __cplusplus
}
#endif

#endif /* _STDLIB_H */
