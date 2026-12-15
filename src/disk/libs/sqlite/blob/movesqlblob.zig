// SPDX-License-Identifier: MIT
//! MoveSQLBlob: moves a blob to another row.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Moves a blob to another row.
///
/// SYNOPSIS:
/// ```zig
/// fn MoveSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, row: i64) i32
/// ```
///
/// SINCE: 1.1. LVO -204.
///
/// INPUTS:
/// - `blob`: the blob.
/// - `row`: the other row's row ID.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_ERROR` when there is no such row or its column
/// holds no blob or text - the blob then expired -, `SQLITE_MISUSE` for a
/// null blob.
///
/// BEHAVIOR:
/// `sqlite3_blob_reopen`: the same table and column, another row;
/// quicker than closing and opening.
///
/// CONTEXT:
/// - Waits: yes: for SQLite's lock of the database, held while another
///   task is in a call on it, and for the file's handler.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's; SQLite's mutex of the database, taken
///   and given back.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `OpenSQLBlob`, `CloseSQLBlob`
pub fn MoveSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, row: i64) i32 {
    _ = base;
    return api.sqlite3_blob_reopen(blob orelse return sqlite.SQLITE_MISUSE, row);
}
