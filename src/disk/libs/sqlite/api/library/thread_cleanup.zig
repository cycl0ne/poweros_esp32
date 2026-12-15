// SPDX-License-Identifier: MIT
//! sqlite3_thread_cleanup: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Deprecated Functions.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_thread_cleanup(base: *SQLiteBase) void
/// ```
///
/// SINCE: 1.1. LVO -676.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_thread_cleanup`, unchanged: what
/// https://sqlite.org/c3ref/aggregate_count.html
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
/// `sqlite3_aggregate_count`, `sqlite3_expired`,
/// `sqlite3_transfer_bindings`, `sqlite3_global_recover`,
/// `sqlite3_memory_alarm`
pub fn sqlite3_thread_cleanup(base: *SQLiteBase) void {
    _ = base;
    return api.sqlite3_thread_cleanup();
}
