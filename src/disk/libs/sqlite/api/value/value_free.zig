// SPDX-License-Identifier: MIT
//! sqlite3_value_free: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Copy And Free SQL Values.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_value_free(base: *SQLiteBase, value: ?*sqlite.Value) void
/// ```
///
/// SINCE: 1.1. LVO -756.
///
/// INPUTS:
/// - `value`: as SQLite's `sqlite3_value_free` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_value_free`, unchanged: what
/// https://sqlite.org/c3ref/value_dup.html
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
/// `sqlite3_value_dup`
pub fn sqlite3_value_free(base: *SQLiteBase, value: ?*sqlite.Value) void {
    _ = base;
    return api.sqlite3_value_free(value);
}
