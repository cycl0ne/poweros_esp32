// SPDX-License-Identifier: MIT
//! GetSQLNumber: answers a column of the row as a floating-point number.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers a column of the row as a floating-point number.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) f64
/// ```
///
/// SINCE: 1.0. LVO -108.
///
/// INPUTS:
/// - `statement`: the statement, its last step answered `SQLITE_ROW`.
/// - `column`: the column, from 0.
///
/// RESULT:
/// The value as a double: a whole number converted, text read as SQL
/// reads a number at its start, 0 for NULL, a blob or text without one;
/// 0 for a null statement.
///
/// BEHAVIOR:
/// `sqlite3_column_double`.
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
/// `GetSQLInteger`, `GetSQLColumnType`
pub fn GetSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) f64 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return 0;
    return _database.runStatement(stmt, c.sqlite3_column_double, .{ stmt, column });
}
