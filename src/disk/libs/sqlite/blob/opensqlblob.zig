// SPDX-License-Identifier: MIT
//! OpenSQLBlob: opens a blob of a row to be read and written in place.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");
const _database = @import("../_database.zig");

/// Opens a blob of a row to be read and written in place.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenSQLBlob(base: *SQLiteBase, database: ?*sqlite.Database, schema: ?[*:0]const u8, table: [*:0]const u8, column: [*:0]const u8, row: i64, flags: u32, blob: *?*sqlite.Blob) i32
/// ```
///
/// SINCE: 1.1. LVO -188.
///
/// INPUTS:
/// - `database`: the database.
/// - `schema`: "main", "temp" or one attached; null for "main".
/// - `table`: the table.
/// - `column`: the column, of the blob or text.
/// - `row`: the row's row ID.
/// - `flags`: `SQL_BLOB_WRITE` to write it too; 0 to read it.
/// - `blob`: set to the blob, or to null.
///
/// RESULT:
/// `SQLITE_OK`, the blob in `blob`. `SQLITE_ERROR` when there is no such
/// table, column or row, or the column is part of an index, a key or is
/// generated; `SQLITE_READONLY` to write a database opened to be read;
/// `SQLITE_MISUSE` for a null database. The text in `SQLError`.
///
/// BEHAVIOR:
/// `sqlite3_blob_open`: the value's bytes read and written where they are
/// in the file, a part at a time, without the whole of it in memory. Its
/// size is the value's and stays: `WriteSQLBlob` changes bytes, not how
/// many. A change of the row by other means makes the blob expire: its
/// reads and writes then fail with `SQLITE_ABORT`.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The blob is the caller's, given back with `CloseSQLBlob`; the database
/// stays open until it is.
///
/// SEE ALSO:
/// `ReadSQLBlob`, `WriteSQLBlob`, `GetSQLBlobSize`, `MoveSQLBlob`,
/// `CloseSQLBlob`
pub fn OpenSQLBlob(base: *SQLiteBase, database: ?*sqlite.Database, schema: ?[*:0]const u8, table: [*:0]const u8, column: [*:0]const u8, row: i64, flags: u32, blob: *?*sqlite.Blob) i32 {
    _ = base;
    blob.* = null;
    if (database == null) return sqlite.SQLITE_MISUSE;
    const write: c_int = @intFromBool(flags & sqlite.SQL_BLOB_WRITE != 0);
    return _database.run(_database.raw(database), api.sqlite3_blob_open, .{ database, schema orelse "main", table, column, row, write, @ptrCast(blob) });
}
