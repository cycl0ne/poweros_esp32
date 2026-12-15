// SPDX-License-Identifier: MIT
//! CountSQLChanges: answers how many rows a database's last change changed.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers how many rows a database's last change changed.
///
/// SYNOPSIS:
/// ```zig
/// fn CountSQLChanges(base: *SQLiteBase, database: ?*sqlite.Database) i64
/// ```
///
/// SINCE: 1.0. LVO -36.
///
/// INPUTS:
/// - `database`: the database.
///
/// RESULT:
/// How many rows the most recent `INSERT`, `UPDATE` or `DELETE` that
/// ran to its end changed, inserted or deleted; 0 for a null
/// database.
///
/// BEHAVIOR:
/// `sqlite3_changes64`: the rows of the statement itself, not those its
/// triggers or foreign keys changed beside them.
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
/// `LastSQLRowID`, `StepSQL`
pub fn CountSQLChanges(base: *SQLiteBase, database: ?*sqlite.Database) i64 {
    _ = base;
    const db = _database.dbOf(database) orelse return 0;
    return _database.run(db, changesOnStack, .{db});
}

fn changesOnStack(db: *_database.Db) i64 {
    return c.sqlite3_changes64(db.handle);
}
