// SPDX-License-Identifier: MIT
//! CloseSQLDatabase: closes a database and disposes of its statements.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Closes a database and disposes of its statements.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database) void
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `database`: as `OpenSQLDatabase` answered it; null does nothing.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// Every statement of the database not yet disposed of is (`sqlite3_finalize`),
/// a transaction left open is rolled back, and the connection is closed
/// (`sqlite3_close`): the file and its locks are given back, and so is
/// every byte of memory the database had.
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
/// OWNERSHIP:
/// The database and its statements are gone when the call answers: no
/// other task may be in a call on them, or start one.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenSQLDatabase`, `DisposeSQLStatement`
pub fn CloseSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database) void {
    _ = base;
    const db = _database.raw(database) orelse return;
    _database.run(db, closeOnStack, .{db});
}

fn closeOnStack(db: *c.sqlite3) void {
    while (c.sqlite3_next_stmt(db, null)) |statement| _ = c.sqlite3_finalize(statement);
    // A blob or a backup still open keeps the connection until it is
    // closed or finished; then it goes.
    _ = c.sqlite3_close_v2(db);
}
