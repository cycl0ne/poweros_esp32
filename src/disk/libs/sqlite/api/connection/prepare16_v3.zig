// SPDX-License-Identifier: MIT
//! sqlite3_prepare16_v3: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Compiling An SQL Statement.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_prepare16_v3(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, prepFlags: c_uint, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) c_int
/// ```
///
/// SINCE: 1.1. LVO -472.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_prepare16_v3` has it.
/// - `zSql`: as SQLite's `sqlite3_prepare16_v3` has it.
/// - `nByte`: as SQLite's `sqlite3_prepare16_v3` has it.
/// - `prepFlags`: as SQLite's `sqlite3_prepare16_v3` has it.
/// - `ppStmt`: as SQLite's `sqlite3_prepare16_v3` has it.
/// - `pzTail`: as SQLite's `sqlite3_prepare16_v3` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/prepare.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_prepare16_v3`, unchanged: what
/// https://sqlite.org/c3ref/prepare.html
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
/// `sqlite3_prepare`, `sqlite3_prepare_v2`, `sqlite3_prepare_v3`,
/// `sqlite3_prepare16`, `sqlite3_prepare16_v2`
pub fn sqlite3_prepare16_v3(base: *SQLiteBase, db: ?*sqlite.Database, zSql: ?*const anyopaque, nByte: c_int, prepFlags: c_uint, ppStmt: [*c]?*sqlite.Statement, pzTail: [*c]?*const anyopaque) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_prepare16_v3, .{ db, zSql, nByte, prepFlags, ppStmt, pzTail });
}
