// SPDX-License-Identifier: MIT
//! sqlite3_column_text16: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Result Values From A Query.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_column_text16(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) ?*const anyopaque
/// ```
///
/// SINCE: 1.1. LVO -616.
///
/// INPUTS:
/// - `statement`: as SQLite's `sqlite3_column_text16` has it.
/// - `iCol`: as SQLite's `sqlite3_column_text16` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/column_blob.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_column_text16`, unchanged: what
/// https://sqlite.org/c3ref/column_blob.html
/// says of it holds here. It runs on the stack of the statement's database,
/// the database held for the caller meanwhile: a callback it calls runs
/// there too, and may call the library again with the same database.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the statement's database,
///   and where SQLite does - for the file's handler, a lock another
///   database holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_column_blob`, `sqlite3_column_double`, `sqlite3_column_int`,
/// `sqlite3_column_int64`, `sqlite3_column_text`, `sqlite3_column_value`
pub fn sqlite3_column_text16(base: *SQLiteBase, statement: ?*sqlite.Statement, iCol: c_int) ?*const anyopaque {
    _ = base;
    return _database.runStatement(_database.rawStatement(statement), api.sqlite3_column_text16, .{ statement, iCol });
}
