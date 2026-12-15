// SPDX-License-Identifier: MIT
//! ReadSQLBlob: reads bytes of a blob.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Reads bytes of a blob.
///
/// SYNOPSIS:
/// ```zig
/// fn ReadSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, buffer: *anyopaque, length: i32, offset: i32) i32
/// ```
///
/// SINCE: 1.1. LVO -192.
///
/// INPUTS:
/// - `blob`: the blob.
/// - `buffer`: where they go.
/// - `length`: how many.
/// - `offset`: from which byte, counted from 0.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_ERROR` for bytes past the blob's end, `SQLITE_ABORT`
/// for a blob that expired, `SQLITE_MISUSE` for a null blob.
///
/// BEHAVIOR:
/// `sqlite3_blob_read`.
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
pub fn ReadSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob, buffer: *anyopaque, length: i32, offset: i32) i32 {
    _ = base;
    return api.sqlite3_blob_read(blob orelse return sqlite.SQLITE_MISUSE, buffer, length, offset);
}
