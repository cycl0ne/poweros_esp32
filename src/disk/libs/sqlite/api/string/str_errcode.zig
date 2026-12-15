// SPDX-License-Identifier: MIT
//! sqlite3_str_errcode: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Status Of A Dynamic String.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_str_errcode(base: *SQLiteBase, str: ?*sqlite.Str) c_int
/// ```
///
/// SINCE: 1.1. LVO -1076.
///
/// INPUTS:
/// - `str`: as SQLite's `sqlite3_str_errcode` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/str_errcode.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_str_errcode`, unchanged: what
/// https://sqlite.org/c3ref/str_errcode.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
///
/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_str_length`, `sqlite3_str_value`
pub fn sqlite3_str_errcode(base: *SQLiteBase, str: ?*sqlite.Str) c_int {
    _ = base;
    return api.sqlite3_str_errcode(str);
}
