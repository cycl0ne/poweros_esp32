/* SPDX-License-Identifier: MIT */
/*
 * check.h: what the C test programs of libc.library count their checks
 * with (cstart, cstring, cstdlib, cstdio, cprintf). Each program includes
 * it once, in its one source file.
 *
 *     CHECK(strlen("abc") == 3);
 *     CHECK_TEXT(buffer, "abc");
 *     return check_summary("cstring");
 *
 * A check that fails prints one line - "FAILED file:line: expression" -
 * and a program's last line is its summary: "cstring: 120 checks, 0
 * failed". Its return code is the number of failed checks, so a script
 * sees a failure without reading anything.
 *
 * The lines are written with fputs and fputc alone, and the numbers made
 * into text here: a test of printf must not need printf to say that
 * printf is wrong.
 */
#ifndef CHECK_H
#define CHECK_H

#include <stdio.h>

static int check_count;
static int check_failed;

/* A number in decimal on stdout. */
static inline void check_put_number(unsigned long number)
{
    char digits[24];
    int at = sizeof digits;

    digits[--at] = 0;
    do {
        digits[--at] = (char)('0' + number % 10);
        number /= 10;
    } while (number != 0);
    fputs(&digits[at], stdout);
}

/* One check counted; a line when it failed, the file named without the
 * folders the build found it in. */
static inline void check_at(int passed, const char *what, const char *file, int line)
{
    const char *name = file;

    check_count++;
    if (passed) return;
    check_failed++;
    for (; *file != 0; file++) {
        if (*file == '/') name = file + 1;
    }
    fputs("FAILED ", stdout);
    fputs(name, stdout);
    fputc(':', stdout);
    check_put_number((unsigned long)line);
    fputs(": ", stdout);
    fputs(what, stdout);
    fputc('\n', stdout);
}

/* Two strings that should be equal, byte for byte; a line with both when
 * they are not. Null is equal to null alone. */
static inline void check_text_at(const char *got, const char *wanted, const char *what, const char *file, int line)
{
    int equal;

    if (got == NULL || wanted == NULL) {
        equal = got == wanted;
    } else {
        const char *a = got, *b = wanted;

        while (*a != 0 && *a == *b) a++, b++;
        equal = *a == *b;
    }
    check_at(equal, what, file, line);
    if (equal) return;
    fputs("    got    \"", stdout);
    fputs(got != NULL ? got : "(null)", stdout);
    fputs("\"\n    wanted \"", stdout);
    fputs(wanted != NULL ? wanted : "(null)", stdout);
    fputs("\"\n", stdout);
}

#define CHECK(expression) check_at((expression) ? 1 : 0, #expression, __FILE__, __LINE__)
#define CHECK_TEXT(got, wanted) check_text_at((got), (wanted), #got " is " #wanted, __FILE__, __LINE__)

/* The program's last line; the number of failed checks, for its return
 * code. */
static inline int check_summary(const char *program)
{
    fputs(program, stdout);
    fputs(": ", stdout);
    check_put_number((unsigned long)check_count);
    fputs(" checks, ", stdout);
    check_put_number((unsigned long)check_failed);
    fputs(" failed\n", stdout);
    return check_failed;
}

#endif /* CHECK_H */
