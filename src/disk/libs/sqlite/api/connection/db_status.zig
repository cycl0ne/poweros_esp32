// SPDX-License-Identifier: MIT
//! sqlite3_db_status: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Database Connection Status.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_db_status(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, pCur: [*c]c_int, pHiwtr: [*c]c_int, resetFlg: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1096.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_db_status` has it.
/// - `op`: as SQLite's `sqlite3_db_status` has it.
/// - `pCur`: as SQLite's `sqlite3_db_status` has it.
/// - `pHiwtr`: as SQLite's `sqlite3_db_status` has it.
/// - `resetFlg`: as SQLite's `sqlite3_db_status` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/db_status.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_db_status`, unchanged: what
/// https://sqlite.org/c3ref/db_status.html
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
pub fn sqlite3_db_status(base: *SQLiteBase, db: ?*sqlite.Database, op: c_int, pCur: [*c]c_int, pHiwtr: [*c]c_int, resetFlg: c_int) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_db_status, .{ db, op, pCur, pHiwtr, resetFlg });
}
