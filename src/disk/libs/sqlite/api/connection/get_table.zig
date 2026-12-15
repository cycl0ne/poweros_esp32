// SPDX-License-Identifier: MIT
//! sqlite3_get_table: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Convenience Routines For Running Queries.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_get_table(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, pazResult: [*c][*c][*c]u8, pnRow: [*c]c_int, pnColumn: [*c]c_int, pzErrmsg: [*c][*c]u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -308.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_get_table` has it.
/// - `zSql`: as SQLite's `sqlite3_get_table` has it.
/// - `pazResult`: as SQLite's `sqlite3_get_table` has it.
/// - `pnRow`: as SQLite's `sqlite3_get_table` has it.
/// - `pnColumn`: as SQLite's `sqlite3_get_table` has it.
/// - `pzErrmsg`: as SQLite's `sqlite3_get_table` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/get_table.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_get_table`, unchanged: what
/// https://sqlite.org/c3ref/get_table.html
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
/// `sqlite3_free_table`
pub fn sqlite3_get_table(base: *SQLiteBase, db: ?*sqlite.Database, zSql: [*c]const u8, pazResult: [*c][*c][*c]u8, pnRow: [*c]c_int, pnColumn: [*c]c_int, pzErrmsg: [*c][*c]u8) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_get_table, .{ db, zSql, pazResult, pnRow, pnColumn, pzErrmsg });
}
