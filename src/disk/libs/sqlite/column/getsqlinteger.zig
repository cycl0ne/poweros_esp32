// SPDX-License-Identifier: MIT
//! GetSQLInteger: answers a column of the row as a whole number.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers a column of the row as a whole number.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i64
/// ```
///
/// SINCE: 1.0. LVO -104.
///
/// INPUTS:
/// - `statement`: the statement, its last step answered `SQLITE_ROW`.
/// - `column`: the column, from 0.
///
/// RESULT:
/// The value as a whole number: a float cut toward zero (to the
/// nearest end for one too large), text read as SQL reads a number at
/// its start, 0 for NULL, a blob or text without one; 0 for a null
/// statement.
///
/// BEHAVIOR:
/// `sqlite3_column_int64`.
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
/// `GetSQLNumber`, `GetSQLColumnType`
pub fn GetSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i64 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return 0;
    return _database.runStatement(stmt, c.sqlite3_column_int64, .{ stmt, column });
}
