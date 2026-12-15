// SPDX-License-Identifier: MIT
//! sqlite3_blob_open: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Open A BLOB For Incremental I/O.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_blob_open(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8, zTable: [*c]const u8, zColumn: [*c]const u8, iRow: i64, flags: c_int, ppBlob: [*c]?*sqlite.Blob) c_int
/// ```
///
/// SINCE: 1.1. LVO -988.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_blob_open` has it.
/// - `zDb`: as SQLite's `sqlite3_blob_open` has it.
/// - `zTable`: as SQLite's `sqlite3_blob_open` has it.
/// - `zColumn`: as SQLite's `sqlite3_blob_open` has it.
/// - `iRow`: as SQLite's `sqlite3_blob_open` has it.
/// - `flags`: as SQLite's `sqlite3_blob_open` has it.
/// - `ppBlob`: as SQLite's `sqlite3_blob_open` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/blob_open.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_blob_open`, unchanged: what
/// https://sqlite.org/c3ref/blob_open.html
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
pub fn sqlite3_blob_open(base: *SQLiteBase, db: ?*sqlite.Database, zDb: [*c]const u8, zTable: [*c]const u8, zColumn: [*c]const u8, iRow: i64, flags: c_int, ppBlob: [*c]?*sqlite.Blob) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_blob_open, .{ db, zDb, zTable, zColumn, iRow, flags, ppBlob });
}
