// SPDX-License-Identifier: MIT
//! CountSQLColumns: answers how many columns a statement's rows have.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers how many columns a statement's rows have.
///
/// SYNOPSIS:
/// ```zig
/// fn CountSQLColumns(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
/// ```
///
/// SINCE: 1.0. LVO -92.
///
/// INPUTS:
/// - `statement`: the statement.
///
/// RESULT:
/// The number of columns; 0 for a statement that answers no rows -
/// an `INSERT`, a `CREATE` - and for a null statement.
///
/// BEHAVIOR:
/// `sqlite3_column_count`: known once the statement is compiled, before
/// it runs.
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
/// `GetSQLColumnName`, `GetSQLColumnType`
pub fn CountSQLColumns(base: *SQLiteBase, statement: ?*sqlite.Statement) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return 0;
    return _database.runStatement(stmt, c.sqlite3_column_count, .{stmt});
}
