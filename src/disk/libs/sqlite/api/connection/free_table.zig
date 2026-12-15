// SPDX-License-Identifier: MIT
//! sqlite3_free_table: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Convenience Routines For Running Queries.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_free_table(base: *SQLiteBase, result: [*c][*c]u8) void
/// ```
///
/// SINCE: 1.1. LVO -312.
///
/// INPUTS:
/// - `result`: as SQLite's `sqlite3_free_table` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_free_table`, unchanged: what
/// https://sqlite.org/c3ref/get_table.html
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
/// `sqlite3_get_table`
pub fn sqlite3_free_table(base: *SQLiteBase, result: [*c][*c]u8) void {
    _ = base;
    return api.sqlite3_free_table(result);
}
