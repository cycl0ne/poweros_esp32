// SPDX-License-Identifier: MIT
//! GetSQLBlobSize: answers how many bytes a blob has.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Answers how many bytes a blob has.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLBlobSize(base: *SQLiteBase, blob: ?*sqlite.Blob) i32
/// ```
///
/// SINCE: 1.1. LVO -200.
///
/// INPUTS:
/// - `blob`: the blob.
///
/// RESULT:
/// Its bytes; 0 for a blob that expired and for a null blob.
///
/// BEHAVIOR:
/// `sqlite3_blob_bytes`.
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
/// `OpenSQLBlob`, `ReadSQLBlob`
pub fn GetSQLBlobSize(base: *SQLiteBase, blob: ?*sqlite.Blob) i32 {
    _ = base;
    return api.sqlite3_blob_bytes(blob orelse return 0);
}
