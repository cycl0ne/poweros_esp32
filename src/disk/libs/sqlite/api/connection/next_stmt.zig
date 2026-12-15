// SPDX-License-Identifier: MIT
//! sqlite3_next_stmt: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Find the next prepared statement.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_next_stmt(base: *SQLiteBase, pDb: ?*sqlite.Database, pStmt: ?*sqlite.Statement) ?*sqlite.Statement
/// ```
///
/// SINCE: 1.1. LVO -920.
///
/// INPUTS:
/// - `pDb`: as SQLite's `sqlite3_next_stmt` has it.
/// - `pStmt`: as SQLite's `sqlite3_next_stmt` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/next_stmt.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_next_stmt`, unchanged: what
/// https://sqlite.org/c3ref/next_stmt.html
/// says of it holds here. It runs on the database's own stack, the database
/// held for the caller meanwhile: a callback it calls runs there too, and
/// may call the library again with the same database.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database, and
///   where SQLite does - for the file's handler, a lock another database
///   holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do; a Process for a name relative to its
///   current directory.
///
/// SEE ALSO:
/// https://sqlite.org/c3ref/funclist.html
pub fn sqlite3_next_stmt(base: *SQLiteBase, pDb: ?*sqlite.Database, pStmt: ?*sqlite.Statement) ?*sqlite.Statement {
    _ = base;
    return _database.run(_database.raw(pDb), api.sqlite3_next_stmt, .{ pDb, pStmt });
}
