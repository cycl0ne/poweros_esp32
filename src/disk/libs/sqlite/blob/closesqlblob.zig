// SPDX-License-Identifier: MIT
//! CloseSQLBlob: closes a blob.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Closes a blob.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob) i32
/// ```
///
/// SINCE: 1.1. LVO -208.
///
/// INPUTS:
/// - `blob`: the blob; null does nothing.
///
/// RESULT:
/// `SQLITE_OK`; the code of the last read or write that failed, or of
/// committing what was written when the blob wrote outside a transaction
/// of the caller's.
///
/// BEHAVIOR:
/// `sqlite3_blob_close`. The blob is gone whatever it answers.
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
/// `OpenSQLBlob`
pub fn CloseSQLBlob(base: *SQLiteBase, blob: ?*sqlite.Blob) i32 {
    _ = base;
    return api.sqlite3_blob_close(blob orelse return sqlite.SQLITE_OK);
}
