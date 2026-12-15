// SPDX-License-Identifier: MIT
//! sqlite3_complete16: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Determine If An SQL Statement Is Complete.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_complete16(base: *SQLiteBase, sql: ?*const anyopaque) c_int
/// ```
///
/// SINCE: 1.1. LVO -296.
///
/// INPUTS:
/// - `sql`: as SQLite's `sqlite3_complete16` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/complete.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_complete16`, unchanged: what
/// https://sqlite.org/c3ref/complete.html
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
/// `sqlite3_complete`
pub fn sqlite3_complete16(base: *SQLiteBase, sql: ?*const anyopaque) c_int {
    _ = base;
    return api.sqlite3_complete16(sql);
}
