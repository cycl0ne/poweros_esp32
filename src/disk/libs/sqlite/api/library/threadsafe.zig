// SPDX-License-Identifier: MIT
//! sqlite3_threadsafe: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Test To See If The Library Is Threadsafe.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_threadsafe(base: *SQLiteBase) c_int
/// ```
///
/// SINCE: 1.1. LVO -232.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/threadsafe.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_threadsafe`, unchanged: what
/// https://sqlite.org/c3ref/threadsafe.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// 1: serialized. Any task may use any database.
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
pub fn sqlite3_threadsafe(base: *SQLiteBase) c_int {
    _ = base;
    return api.sqlite3_threadsafe();
}
