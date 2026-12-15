/* SPDX-License-Identifier: MIT */
/*
 * The calls of sqlite3.h that take `...` or a va_list, for a C program
 * on sqlite.library: only the function that was handed `...` can make a
 * va_list of it. Each takes its list and hands the library its address
 * (the library's `sqlite_v...` calls, under the names `__sqlite_...` the
 * stubs of sqlite3.zig give them); the library, compiled with the same
 * compiler, reads the list where it is.
 *
 * A function that is handed a va_list copies it first, as variadic.c's
 * do: as a parameter it may be a pointer to the caller's list and no
 * list of its own (x86-64, AArch64), so its address would not be a
 * `va_list *`; the copy is one.
 *
 * Weak, as the stubs are: a program that compiles SQLite into itself
 * keeps its own.
 */
#include <stdarg.h>
#include <sqlite3.h>

char *__sqlite_vmprintf(const char *, va_list *);
char *__sqlite_vsnprintf(int, char *, const char *, va_list *);
void __sqlite_str_vappendf(sqlite3_str *, const char *, va_list *);
void __sqlite_vlog(int, const char *, va_list *);
int __sqlite_db_vconfig(sqlite3 *, int, va_list *);
int __sqlite_vtab_vconfig(sqlite3 *, int, va_list *);
int __sqlite_config(int);

#define WEAK __attribute__((weak))

WEAK char *sqlite3_mprintf(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    char *text = __sqlite_vmprintf(format, &arguments);
    va_end(arguments);
    return text;
}

WEAK char *sqlite3_vmprintf(const char *format, va_list arguments)
{
    va_list copy;
    va_copy(copy, arguments);
    char *text = __sqlite_vmprintf(format, &copy);
    va_end(copy);
    return text;
}

WEAK char *sqlite3_snprintf(int size, char *buffer, const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    char *text = __sqlite_vsnprintf(size, buffer, format, &arguments);
    va_end(arguments);
    return text;
}

WEAK char *sqlite3_vsnprintf(int size, char *buffer, const char *format, va_list arguments)
{
    va_list copy;
    va_copy(copy, arguments);
    char *text = __sqlite_vsnprintf(size, buffer, format, &copy);
    va_end(copy);
    return text;
}

WEAK void sqlite3_str_appendf(sqlite3_str *str, const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    __sqlite_str_vappendf(str, format, &arguments);
    va_end(arguments);
}

WEAK void sqlite3_str_vappendf(sqlite3_str *str, const char *format, va_list arguments)
{
    va_list copy;
    va_copy(copy, arguments);
    __sqlite_str_vappendf(str, format, &copy);
    va_end(copy);
}

WEAK void sqlite3_log(int code, const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    __sqlite_vlog(code, format, &arguments);
    va_end(arguments);
}

WEAK int sqlite3_db_config(sqlite3 *db, int op, ...)
{
    va_list arguments;
    va_start(arguments, op);
    int answer = __sqlite_db_vconfig(db, op, &arguments);
    va_end(arguments);
    return answer;
}

WEAK int sqlite3_vtab_config(sqlite3 *db, int op, ...)
{
    va_list arguments;
    va_start(arguments, op);
    int answer = __sqlite_vtab_vconfig(db, op, &arguments);
    va_end(arguments);
    return answer;
}

WEAK int sqlite3_config(int op, ...)
{
    return __sqlite_config(op);
}
