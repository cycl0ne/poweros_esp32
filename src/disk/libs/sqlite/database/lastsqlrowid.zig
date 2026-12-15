// SPDX-License-Identifier: MIT
//! LastSQLRowID: answers the row ID of the row a database last inserted.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers the row ID of the row a database last inserted.
///
/// SYNOPSIS:
/// ```zig
/// fn LastSQLRowID(base: *SQLiteBase, database: ?*sqlite.Database) i64
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `database`: the database.
///
/// RESULT:
/// The `rowid` of the row the database's most recent `INSERT` into a
/// table with row IDs made, by any task; 0 before any, and for a null
/// database.
///
/// BEHAVIOR:
/// `sqlite3_last_insert_rowid`. An `INSERT` that failed leaves it as it
/// was; so does one made by a trigger, once the statement that ran the
/// trigger is done.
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
/// `CountSQLChanges`, `StepSQL`
pub fn LastSQLRowID(base: *SQLiteBase, database: ?*sqlite.Database) i64 {
    _ = base;
    const db = _database.dbOf(database) orelse return 0;
    return _database.run(db, rowIdOnStack, .{db});
}

fn rowIdOnStack(db: *_database.Db) i64 {
    return c.sqlite3_last_insert_rowid(db.handle);
}
