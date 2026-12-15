// SPDX-License-Identifier: MIT
//! GetSQLColumnName: answers the name of a statement's column.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers the name of a statement's column.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLColumnName(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) ?[*:0]const u8
/// ```
///
/// SINCE: 1.0. LVO -96.
///
/// INPUTS:
/// - `statement`: the statement.
/// - `column`: the column, from 0.
///
/// RESULT:
/// The name, UTF-8; null past the last column, without memory, and for
/// a null statement.
///
/// BEHAVIOR:
/// `sqlite3_column_name`: the `AS` name a column was given, or else
/// SQLite's own for it - the column's name for a column of a table, the
/// expression's text for an expression.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The statement's, until it is compiled again or disposed of.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CountSQLColumns`
pub fn GetSQLColumnName(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) ?[*:0]const u8 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return null;
    return _database.runStatement(stmt, c.sqlite3_column_name, .{ stmt, column });
}
