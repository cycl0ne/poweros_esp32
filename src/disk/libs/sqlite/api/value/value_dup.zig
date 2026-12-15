// SPDX-License-Identifier: MIT
//! sqlite3_value_dup: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Copy And Free SQL Values.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_value_dup(base: *SQLiteBase, value: ?*const sqlite.Value) ?*sqlite.Value
/// ```
///
/// SINCE: 1.1. LVO -752.
///
/// INPUTS:
/// - `value`: as SQLite's `sqlite3_value_dup` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/value_dup.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_value_dup`, unchanged: what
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
/// `sqlite3_value_free`
pub fn sqlite3_value_dup(base: *SQLiteBase, value: ?*const sqlite.Value) ?*sqlite.Value {
    _ = base;
    return api.sqlite3_value_dup(value);
}
