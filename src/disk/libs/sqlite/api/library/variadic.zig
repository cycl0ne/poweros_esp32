// SPDX-License-Identifier: MIT
//! The calls C's `...` and va_list go through (1.1): `sqlite3_mprintf`,
//! `sqlite3_log`, `sqlite3_db_config` and their kin take arguments a
//! jump table cannot hand on. The SDK's sqlite3.c, linked into a C
//! program, makes the `...` a va_list and calls these with its address;
//! `_va.c`, compiled into the library beside SQLite, hands the list on.
//! A C program calls them by SQLite's names, never by these.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const _database = @import("../../_database.zig");

extern fn __poweros_sqlite_vmprintf(format: [*c]const u8, arguments: *anyopaque) [*c]u8;
extern fn __poweros_sqlite_vsnprintf(size: c_int, buffer: [*c]u8, format: [*c]const u8, arguments: *anyopaque) [*c]u8;
extern fn __poweros_sqlite_str_vappendf(str: ?*sqlite.Str, format: [*c]const u8, arguments: *anyopaque) void;
extern fn __poweros_sqlite_vlog(code: c_int, format: [*c]const u8, arguments: *anyopaque) void;
extern fn __poweros_sqlite_db_vconfig(db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int;
extern fn __poweros_sqlite_vtab_vconfig(db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int;

/// Writes text by a format and a va_list, into memory of SQLite's.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite_vmprintf(base: *SQLiteBase, format: [*c]const u8, arguments: *anyopaque) [*c]u8
/// ```
///
/// SINCE: 1.1. LVO -1204.
///
/// INPUTS:
/// - `format`: SQLite's format, `printf`'s with `%q`, `%Q`, `%w` and the
///   rest SQLite adds.
/// - `arguments`: the address of a `va_list` of the arguments.
///
/// RESULT:
/// The text, from `sqlite3_malloc`, given back with `sqlite3_free`; null
/// without memory.
///
/// BEHAVIOR:
/// `sqlite3_vmprintf`. What `sqlite3_mprintf` and `sqlite3_vmprintf` are
/// to a C program. The list is read from where it is and left used.
///
/// CONTEXT:
/// - Waits: only for SQLite's memory mutex.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite_vsnprintf`, `sqlite3_free`
pub fn sqlite_vmprintf(base: *SQLiteBase, format: [*c]const u8, arguments: *anyopaque) [*c]u8 {
    _ = base;
    return __poweros_sqlite_vmprintf(format, arguments);
}

/// Writes text by a format and a va_list into the caller's buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite_vsnprintf(base: *SQLiteBase, size: c_int, buffer: [*c]u8, format: [*c]const u8, arguments: *anyopaque) [*c]u8
/// ```
///
/// SINCE: 1.1. LVO -1208.
///
/// INPUTS:
/// - `size`: the buffer's bytes, its NUL among them.
/// - `buffer`: where the text goes.
/// - `format`: SQLite's format.
/// - `arguments`: the address of a `va_list` of the arguments.
///
/// RESULT:
/// `buffer`.
///
/// BEHAVIOR:
/// `sqlite3_vsnprintf`: text longer than the buffer is cut, a NUL always
/// after it when `size` is above 0. What `sqlite3_snprintf` and
/// `sqlite3_vsnprintf` are to a C program.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: not from an interrupt.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite_vmprintf`
pub fn sqlite_vsnprintf(base: *SQLiteBase, size: c_int, buffer: [*c]u8, format: [*c]const u8, arguments: *anyopaque) [*c]u8 {
    _ = base;
    return __poweros_sqlite_vsnprintf(size, buffer, format, arguments);
}

/// Writes text by a format and a va_list onto the end of a string.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite_str_vappendf(base: *SQLiteBase, str: ?*sqlite.Str, format: [*c]const u8, arguments: *anyopaque) void
/// ```
///
/// SINCE: 1.1. LVO -1212.
///
/// INPUTS:
/// - `str`: the string, from `sqlite3_str_new`.
/// - `format`: SQLite's format.
/// - `arguments`: the address of a `va_list` of the arguments.
///
/// RESULT:
/// None; a failure is the string's, `sqlite3_str_errcode` answers it.
///
/// BEHAVIOR:
/// `sqlite3_str_vappendf`. What `sqlite3_str_appendf` and
/// `sqlite3_str_vappendf` are to a C program.
///
/// CONTEXT:
/// - Waits: only for SQLite's memory mutex.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_str_new`, `sqlite3_str_finish`
pub fn sqlite_str_vappendf(base: *SQLiteBase, str: ?*sqlite.Str, format: [*c]const u8, arguments: *anyopaque) void {
    _ = base;
    __poweros_sqlite_str_vappendf(str, format, arguments);
}

/// Writes a line by a format and a va_list to SQLite's log.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite_vlog(base: *SQLiteBase, code: c_int, format: [*c]const u8, arguments: *anyopaque) void
/// ```
///
/// SINCE: 1.1. LVO -1216.
///
/// INPUTS:
/// - `code`: the line's code, as `sqlite3_log` takes it.
/// - `format`: SQLite's format.
/// - `arguments`: the address of a `va_list` of the arguments.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The line made by `sqlite3_vmprintf`, then handed to `sqlite3_log`.
/// SQLite's log goes nowhere here: the library sets no logger, and a
/// program cannot (`sqlite3_config`), so the line is made and dropped.
/// What `sqlite3_log` is to a C program.
///
/// CONTEXT:
/// - Waits: only for SQLite's memory mutex.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite_config`
pub fn sqlite_vlog(base: *SQLiteBase, code: c_int, format: [*c]const u8, arguments: *anyopaque) void {
    _ = base;
    __poweros_sqlite_vlog(code, format, arguments);
}

/// Sets, or asks, a setting of a database, its values in a va_list.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite_db_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int
/// ```
///
/// SINCE: 1.1. LVO -1220.
///
/// INPUTS:
/// - `db`: the database.
/// - `op`: the setting, `SQLITE_DBCONFIG_...`.
/// - `arguments`: the address of a `va_list` of what `op` takes: a name
///   for `SQLITE_DBCONFIG_MAINDBNAME`; a buffer, a size and a count for
///   `SQLITE_DBCONFIG_LOOKASIDE`; for every other, a setting and where to
///   put the one in force.
///
/// RESULT:
/// SQLite's: `SQLITE_OK`, `SQLITE_ERROR` for an `op` it does not know.
///
/// BEHAVIOR:
/// `sqlite3_db_config`, the arguments read from the list by `op`. On the
/// database's stack, the database held for the caller meanwhile. What
/// `sqlite3_db_config` is to a C program.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_limit`
pub fn sqlite_db_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int {
    _ = base;
    return _database.run(_database.raw(db), __poweros_sqlite_db_vconfig, .{ db, op, arguments });
}

/// Sets a setting of the virtual table being made, its value in a va_list.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite_vtab_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int
/// ```
///
/// SINCE: 1.1. LVO -1224.
///
/// INPUTS:
/// - `db`: the database whose `xCreate` or `xConnect` is running.
/// - `op`: `SQLITE_VTAB_...`.
/// - `arguments`: the address of a `va_list`: a value for
///   `SQLITE_VTAB_CONSTRAINT_SUPPORT`, nothing for the others.
///
/// RESULT:
/// SQLite's: `SQLITE_OK`, `SQLITE_MISUSE` outside `xCreate` or `xConnect`.
///
/// BEHAVIOR:
/// `sqlite3_vtab_config`. Called from a virtual table's `xCreate` or
/// `xConnect`, which run on the database's stack already. What
/// `sqlite3_vtab_config` is to a C program.
///
/// CONTEXT:
/// - Waits: no; the database is held by the call that runs the module.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, which the caller holds already.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_create_module_v2`, `sqlite3_declare_vtab`
pub fn sqlite_vtab_vconfig(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, arguments: *anyopaque) c_int {
    _ = base;
    return _database.run(_database.raw(db), __poweros_sqlite_vtab_vconfig, .{ db, op, arguments });
}

/// Answers SQLITE_MISUSE: SQLite is configured by the library alone.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite_config(base: *SQLiteBase, op: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1228.
///
/// INPUTS:
/// - `op`: the setting a C program asked for.
///
/// RESULT:
/// `SQLITE_MISUSE`, as SQLite answers once it is started.
///
/// BEHAVIOR:
/// SQLite is one for every program, configured by the library before it
/// started it - its memory, its mutexes, its files - and a setting of one
/// program's would be every program's. What `sqlite3_config` is to a C
/// program.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite_db_vconfig`
pub fn sqlite_config(base: *SQLiteBase, op: c_int) c_int {
    _ = base;
    _ = op;
    return sqlite.SQLITE_MISUSE;
}
