// SPDX-License-Identifier: MIT
//! WriteSQLBlob: writes bytes into a blob.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Writes bytes into a blob.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, data: *const anyopaque, length: i32, offset: i32) i32
/// ```
///
/// SINCE: 1.1. LVO -196.
///
/// INPUTS:
/// - `blob`: the blob.
/// - `data`: the bytes.
/// - `length`: how many.
/// - `offset`: at which byte, counted from 0.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_ERROR` for bytes past the blob's end,
/// `SQLITE_READONLY` for one opened to be read, `SQLITE_ABORT` for a blob
/// that expired, `SQLITE_MISUSE` for a null blob.
///
/// BEHAVIOR:
/// `sqlite3_blob_write`, in the database's transaction: outside one of
/// the caller's, its own, committed when the blob is closed.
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
pub fn WriteSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, data: *const anyopaque, length: i32, offset: i32) i32 {
    _ = base;
    return api.sqlite3_blob_write(blob orelse return sqlite.SQLITE_MISUSE, data, length, offset);
}
