// SPDX-License-Identifier: MIT
//! sqlite3_value_encoding: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Report the internal text encoding state of an sqlite3_value object.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_value_encoding(base: *SQLiteBase, value: ?*sqlite.Value) c_int
/// ```
///
/// SINCE: 1.1. LVO -744.
///
/// INPUTS:
/// - `value`: as SQLite's `sqlite3_value_encoding` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/value_encoding.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_value_encoding`, unchanged: what
/// https://sqlite.org/c3ref/value_encoding.html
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
pub fn sqlite3_value_encoding(base: *SQLiteBase, value: ?*sqlite.Value) c_int {
    _ = base;
    return api.sqlite3_value_encoding(value);
}
