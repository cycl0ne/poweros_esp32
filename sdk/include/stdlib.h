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
 * From libc.library 1.1:
 * - system runs a command line by dos's shell and answers its return
 *   code; system(NULL) is 1.
 * - setenv, unsetenv and putenv change the program's own variables -
 *   the ones the shell's `Set` makes, which a command started by system
 *   is handed -, and getenv follows them. What a program changed is put
 *   back when it ends: it runs on its shell's process, and is not to
 *   leave its variables there. Names know no case, as dos has it.
 *   putenv copies its string.
 * - The multibyte calls read and write UTF-8, the one encoding there
 *   is: MB_CUR_MAX is 4 (wchar.h has the rest of them).
 * - aligned_alloc's and posix_memalign's blocks are free's and
 *   realloc's like any other.
 * - quick_exit is the program's start, as exit is: at_quick_exit takes
 *   32 functions, which it has called last first, and none of atexit's;
 *   the streams are written out all the same, as _Exit has it.
 *
 * The numbers are sdk/libs/libc/libc.zig's.
 */
#ifndef _STDLIB_H
#define _STDLIB_H

#define __need_size_t
#define __need_wchar_t
#define __need_NULL
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define EXIT_SUCCESS    0
#define EXIT_FAILURE    20

/* The most bytes a multibyte character takes: UTF-8's 4. */
#define MB_CUR_MAX      ((size_t)4)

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

/* libc.library 1.1. */
int system(const char *command);
int setenv(const char *name, const char *value, int overwrite);
int unsetenv(const char *name);
int putenv(char *text);

void *aligned_alloc(size_t alignment, size_t size);
int posix_memalign(void **block, size_t alignment, size_t size);

int at_quick_exit(void (*handler)(void));
__attribute__((__noreturn__)) void quick_exit(int code);

int mblen(const char *text, size_t most);
int mbtowc(wchar_t *__restrict to, const char *__restrict text, size_t most);
int wctomb(char *to, wchar_t character);
size_t mbstowcs(wchar_t *__restrict to, const char *__restrict from, size_t count);
size_t wcstombs(char *__restrict to, const wchar_t *__restrict from, size_t count);

/* POSIX (libc.library 1.2): a file made and opened under a name made
 * from a template that ends in "XXXXXX", and the whole name of a file
 * that is there - in `resolved`, PATH_MAX bytes, or in a block of
 * malloc's for null. */
int mkstemp(char *name_template);
char *realpath(const char *__restrict path, char *__restrict resolved);

#ifdef __cplusplus
}
#endif

#endif /* _STDLIB_H */
