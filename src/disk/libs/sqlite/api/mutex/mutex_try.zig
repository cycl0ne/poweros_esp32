// SPDX-License-Identifier: MIT
//! sqlite3_mutex_try: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Mutexes.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_mutex_try(base: *SQLiteBase, mutex: ?*sqlite.Mutex) c_int
/// ```
///
/// SINCE: 1.1. LVO -1024.
///
/// INPUTS:
/// - `mutex`: as SQLite's `sqlite3_mutex_try` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/mutex_alloc.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_mutex_try`, unchanged: what
/// https://sqlite.org/c3ref/mutex_alloc.html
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
/// `sqlite3_mutex_alloc`, `sqlite3_mutex_free`, `sqlite3_mutex_enter`,
/// `sqlite3_mutex_leave`
pub fn sqlite3_mutex_try(base: *SQLiteBase, mutex: ?*sqlite.Mutex) c_int {
    _ = base;
    return api.sqlite3_mutex_try(mutex);
}
