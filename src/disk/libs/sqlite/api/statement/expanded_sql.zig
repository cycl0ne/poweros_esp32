// SPDX-License-Identifier: MIT
//! sqlite3_expanded_sql: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Retrieving Statement SQL.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_expanded_sql(base: *SQLiteBase, pStmt: ?*sqlite.Statement) [*c]u8
/// ```
///
/// SINCE: 1.1. LVO -480.
///
/// INPUTS:
/// - `pStmt`: as SQLite's `sqlite3_expanded_sql` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/sql.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_expanded_sql`, unchanged: what
/// https://sqlite.org/c3ref/sql.html
/// says of it holds here. It runs on the stack of the statement's database,
/// the database held for the caller meanwhile: a callback it calls runs
/// there too, and may call the library again with the same database.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the statement's database,
///   and where SQLite does - for the file's handler, a lock another
///   database holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_sql`
pub fn sqlite3_expanded_sql(base: *SQLiteBase, pStmt: ?*sqlite.Statement) [*c]u8 {
    _ = base;
    return _database.runStatement(_database.rawStatement(pStmt), api.sqlite3_expanded_sql, .{pStmt});
}
