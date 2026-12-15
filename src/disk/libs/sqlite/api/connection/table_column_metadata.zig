// SPDX-License-Identifier: MIT
//! sqlite3_table_column_metadata: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Extract Metadata About A Column Of A Table.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_table_column_metadata(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8, zTableName: [*c]const u8, zColumnName: [*c]const u8, pzDataType: [*c][*c]const u8, pzCollSeq: [*c][*c]const u8, pNotNull: [*c]c_int, pPrimaryKey: [*c]c_int, pAutoinc: [*c]c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -964.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `zDbName`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `zTableName`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `zColumnName`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `pzDataType`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `pzCollSeq`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `pNotNull`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `pPrimaryKey`: as SQLite's `sqlite3_table_column_metadata` has it.
/// - `pAutoinc`: as SQLite's `sqlite3_table_column_metadata` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/table_column_metadata.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_table_column_metadata`, unchanged: what
/// https://sqlite.org/c3ref/table_column_metadata.html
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
pub fn sqlite3_table_column_metadata(base: *SQLiteBase, db: ?*sqlite.Database, zDbName: [*c]const u8, zTableName: [*c]const u8, zColumnName: [*c]const u8, pzDataType: [*c][*c]const u8, pzCollSeq: [*c][*c]const u8, pNotNull: [*c]c_int, pPrimaryKey: [*c]c_int, pAutoinc: [*c]c_int) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_table_column_metadata, .{ db, zDbName, zTableName, zColumnName, pzDataType, pzCollSeq, pNotNull, pPrimaryKey, pAutoinc });
}
