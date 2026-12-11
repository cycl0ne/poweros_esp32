/* SPDX-License-Identifier: MIT */
/*
 * stdio.h: streams, and text formatted into them.
 *
 * A stream is a file of dos behind a FILE of libc.library, and dos does
 * the buffering. stdin, stdout and stderr are the program's Input(),
 * Output() and ErrorOutput() as they were when it started - stderr is
 * Output() when there is no ErrorOutput(), and is not buffered; the
 * program's start (sdk/libc/start.zig) fetches them from the library
 * once. stdin begins with the program's input: the line of arguments,
 * which dos hands a command through that stream, is argv and is taken
 * out of it before main. A program started without a console has all
 * three streams, and a call on them fails as any call can. Whatever is
 * still open when the program ends is written out and closed for it.
 *
 * Where each call is:
 * - Every call but the printf family is libc.library's. getc and putc
 *   are its fgetc and fputc under a second name.
 * - The printf family is in the program (sdk/libc/variadic.c), a few
 *   lines each: only the function that was handed `...` can take the
 *   arguments off it, so it hands the library a function that fetches
 *   them one at a time. The formatting is the library's. A long double
 *   (%Lf) is printed at the precision of a double.
 *
 * File names are PowerOS's own ("Work:dir/file"), handed to dos as they
 * are.
 *
 * Not here yet: the scanf family, freopen, tmpfile, tmpnam, setbuf,
 * fgetpos and fsetpos. The numbers below are sdk/libs/libc/libc.zig's.
 */
#ifndef _STDIO_H
#define _STDIO_H

#define __need_size_t
#define __need_NULL
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* A stream. What is in it is the library's. */
typedef struct __libc_file FILE;

#define EOF             (-1)

#define SEEK_SET        0
#define SEEK_CUR        1
#define SEEK_END        2

#define _IOFBF          0   /* a whole buffer at a time */
#define _IOLBF          1   /* a line at a time */
#define _IONBF          2   /* nothing held back */

#define BUFSIZ          4096
#define FILENAME_MAX    1024

extern FILE *stdin;
extern FILE *stdout;
extern FILE *stderr;

/* C has them macros. */
#define stdin           stdin
#define stdout          stdout
#define stderr          stderr

FILE *fopen(const char *__restrict name, const char *__restrict mode);
int fclose(FILE *stream);
int fflush(FILE *stream);
int setvbuf(FILE *__restrict stream, char *__restrict buffer, int mode, size_t size);

size_t fread(void *__restrict items, size_t size, size_t count, FILE *__restrict stream);
size_t fwrite(const void *__restrict items, size_t size, size_t count, FILE *__restrict stream);

int fgetc(FILE *stream);
int getc(FILE *stream);
int getchar(void);
char *fgets(char *__restrict buffer, int size, FILE *__restrict stream);
int ungetc(int byte, FILE *stream);

int fputc(int byte, FILE *stream);
int putc(int byte, FILE *stream);
int putchar(int byte);
int fputs(const char *__restrict text, FILE *__restrict stream);
int puts(const char *text);

int fseek(FILE *stream, long offset, int whence);
long ftell(FILE *stream);
void rewind(FILE *stream);

int feof(FILE *stream);
int ferror(FILE *stream);
void clearerr(FILE *stream);
void perror(const char *text);

int remove(const char *name);
int rename(const char *from, const char *to);

__attribute__((__format__(__printf__, 1, 2)))
int printf(const char *__restrict format, ...);
__attribute__((__format__(__printf__, 2, 3)))
int fprintf(FILE *__restrict stream, const char *__restrict format, ...);
__attribute__((__format__(__printf__, 2, 3)))
int sprintf(char *__restrict buffer, const char *__restrict format, ...);
__attribute__((__format__(__printf__, 3, 4)))
int snprintf(char *__restrict buffer, size_t size, const char *__restrict format, ...);

/* The va_list is the compiler's own type, as stdarg.h names it. */
__attribute__((__format__(__printf__, 1, 0)))
int vprintf(const char *__restrict format, __builtin_va_list arguments);
__attribute__((__format__(__printf__, 2, 0)))
int vfprintf(FILE *__restrict stream, const char *__restrict format, __builtin_va_list arguments);
__attribute__((__format__(__printf__, 2, 0)))
int vsprintf(char *__restrict buffer, const char *__restrict format, __builtin_va_list arguments);
__attribute__((__format__(__printf__, 3, 0)))
int vsnprintf(char *__restrict buffer, size_t size, const char *__restrict format, __builtin_va_list arguments);

#ifdef __cplusplus
}
#endif

#endif /* _STDIO_H */
