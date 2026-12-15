// SPDX-License-Identifier: MIT
//! GetSQLColumnType: answers what a column of the row holds.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers what a column of the row holds.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLColumnType(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i32
/// ```
///
/// SINCE: 1.0. LVO -100.
///
/// INPUTS:
/// - `statement`: the statement, its last step answered `SQLITE_ROW`.
/// - `column`: the column, from 0.
///
/// RESULT:
/// `SQLITE_INTEGER`, `SQLITE_FLOAT`, `SQLITE_TEXT`, `SQLITE_BLOB` or
/// `SQLITE_NULL`; `SQLITE_NULL` past the last column and for a null
/// statement.
///
/// BEHAVIOR:
/// `sqlite3_column_type`: what the value is, not the column's declared
/// type - one column holds values of any kind, row by row. Ask before
/// another `GetSQL...` call on the column: reading a number as text
/// makes it text.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetSQLInteger`, `GetSQLText`
pub fn GetSQLColumnType(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_NULL;
    return _database.runStatement(stmt, c.sqlite3_column_type, .{ stmt, column });
}
