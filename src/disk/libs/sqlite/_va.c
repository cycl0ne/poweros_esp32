/* SPDX-License-Identifier: MIT */
/*
 * What C's `...` and va_list go through in sqlite.library: the SDK's
 * sqlite3.c, linked into a C program, takes the `...` of sqlite3_mprintf
 * and its kin into a va_list and hands the library its address; these
 * hand the list itself to SQLite, which is compiled beside them with the
 * same compiler, so the list's shape is the one SQLite reads. Called
 * from the library's `sqlite_v...` calls (api/library/variadic.zig).
 *
 * sqlite3_db_config and sqlite3_vtab_config take what follows `op` in
 * as many arguments and of the types `op` wants: they are read here, by
 * op, as SQLite's documentation of each gives them, and handed on.
 */
#include <stdarg.h>
#include <stddef.h>

typedef struct sqlite3 sqlite3;
typedef struct sqlite3_str sqlite3_str;

char *sqlite3_vmprintf(const char *, va_list);
char *sqlite3_vsnprintf(int, char *, const char *, va_list);
void sqlite3_str_vappendf(sqlite3_str *, const char *, va_list);
void sqlite3_log(int, const char *, ...);
void sqlite3_free(void *);
int sqlite3_db_config(sqlite3 *, int, ...);
int sqlite3_vtab_config(sqlite3 *, int, ...);

#define SQLITE_DBCONFIG_MAINDBNAME 1000
#define SQLITE_DBCONFIG_LOOKASIDE 1001
#define SQLITE_VTAB_CONSTRAINT_SUPPORT 1

char *__poweros_sqlite_vmprintf(const char *format, va_list *arguments)
{
    return sqlite3_vmprintf(format, *arguments);
}

char *__poweros_sqlite_vsnprintf(int size, char *buffer, const char *format, va_list *arguments)
{
    return sqlite3_vsnprintf(size, buffer, format, *arguments);
}

void __poweros_sqlite_str_vappendf(sqlite3_str *str, const char *format, va_list *arguments)
{
    sqlite3_str_vappendf(str, format, *arguments);
}

void __poweros_sqlite_vlog(int code, const char *format, va_list *arguments)
{
    char *line = sqlite3_vmprintf(format, *arguments);
    sqlite3_log(code, "%s", line ? line : format);
    sqlite3_free(line);
}

int __poweros_sqlite_db_vconfig(sqlite3 *db, int op, va_list *arguments)
{
    switch (op) {
    case SQLITE_DBCONFIG_MAINDBNAME: {
        const char *name = va_arg(*arguments, const char *);
        return sqlite3_db_config(db, op, name);
    }
    case SQLITE_DBCONFIG_LOOKASIDE: {
        void *buffer = va_arg(*arguments, void *);
        int size = va_arg(*arguments, int);
        int count = va_arg(*arguments, int);
        return sqlite3_db_config(db, op, buffer, size, count);
    }
    default: {
        /* The switches, SQLITE_DBCONFIG_ENABLE_FKEY and those after it: a
         * setting and where to put the one in force. */
        int value = va_arg(*arguments, int);
        int *now = va_arg(*arguments, int *);
        return sqlite3_db_config(db, op, value, now);
    }
    }
}

int __poweros_sqlite_vtab_vconfig(sqlite3 *db, int op, va_list *arguments)
{
    if (op == SQLITE_VTAB_CONSTRAINT_SUPPORT) {
        int value = va_arg(*arguments, int);
        return sqlite3_vtab_config(db, op, value);
    }
    return sqlite3_vtab_config(db, op);
}
