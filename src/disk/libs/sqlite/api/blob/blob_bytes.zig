// SPDX-License-Identifier: MIT
//! sqlite3_blob_bytes: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Return The Size Of An Open BLOB.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_blob_bytes(base: *SQLiteBase, blob: ?*sqlite.Blob) c_int
/// ```
///
/// SINCE: 1.1. LVO -1000.
///
/// INPUTS:
/// - `blob`: as SQLite's `sqlite3_blob_bytes` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/blob_bytes.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_blob_bytes`, unchanged: what
/// https://sqlite.org/c3ref/blob_bytes.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
///
/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// https://sqlite.org/c3ref/funclist.html
pub fn sqlite3_blob_bytes(base: *SQLiteBase, blob: ?*sqlite.Blob) c_int {
    _ = base;
    return api.sqlite3_blob_bytes(blob);
}
