// SPDX-License-Identifier: MIT
//! StepSQL: runs a statement to its next row.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Runs a statement to its next row.
///
/// SYNOPSIS:
/// ```zig
/// fn StepSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
/// ```
///
/// SINCE: 1.0. LVO -48.
///
/// INPUTS:
/// - `statement`: the statement.
///
/// RESULT:
/// `SQLITE_ROW` when a row is ready, its columns to be read with the
/// `GetSQL...` calls; `SQLITE_DONE` when the statement has run to its
/// end. Otherwise why it stopped - `SQLITE_BUSY` when the file is locked
/// by another database and `SetSQLBusyTime`'s time has run out,
/// `SQLITE_CONSTRAINT`, `SQLITE_ERROR` and the rest, the text in
/// `SQLError` - and `SQLITE_MISUSE` for a null statement.
///
/// BEHAVIOR:
/// `sqlite3_step`. A statement that changes the database does all its
/// work at its first step, which answers `SQLITE_DONE`. A statement that
/// answered `SQLITE_DONE` or a failure is run again from its start by the
/// next step; `ResetSQL` does that sooner. Outside a transaction of its
/// own, a statement that writes is its own transaction, written to the
/// file and its journal by the time it is done.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database, and
///   for the file's handler.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do; a Process for a name relative to its
///   current directory.
///
/// EXAMPLES:
/// ```zig
/// while (sl.StepSQL(stmt) == sqlite.SQLITE_ROW) {
///     const title = sl.GetSQLText(stmt, 0, null) orelse "";
///     ...
/// }
/// ```
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PrepareSQL`, `ResetSQL`, `GetSQLText`, `SetSQLBusyTime`
pub fn StepSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_MISUSE;
    return _database.runStatement(stmt, c.sqlite3_step, .{stmt});
}
