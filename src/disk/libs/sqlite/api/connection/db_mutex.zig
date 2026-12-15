// SPDX-License-Identifier: MIT
//! sqlite3_db_mutex: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Retrieve the mutex for a database connection.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_db_mutex(base: *SQLiteBase, db: ?*sqlite.Database) ?*sqlite.Mutex
/// ```
///
/// SINCE: 1.1. LVO -1032.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_db_mutex` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/db_mutex.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_db_mutex`, unchanged: what
/// https://sqlite.org/c3ref/db_mutex.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
///
/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// https://sqlite.org/c3ref/funclist.html
pub fn sqlite3_db_mutex(base: *SQLiteBase, db: ?*sqlite.Database) ?*sqlite.Mutex {
    _ = base;
    return api.sqlite3_db_mutex(db);
}
