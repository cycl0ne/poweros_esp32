// SPDX-License-Identifier: MIT
//! sqlite3_value_pointer: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Obtaining SQL Values.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_value_pointer(base: *SQLiteBase, value: ?*sqlite.Value, text: [*c]const u8) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -700.
///
/// INPUTS:
/// - `value`: as SQLite's `sqlite3_value_pointer` has it.
/// - `text`: as SQLite's `sqlite3_value_pointer` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/value_blob.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_value_pointer`, unchanged: what
/// https://sqlite.org/c3ref/value_blob.html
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
/// `sqlite3_value_blob`, `sqlite3_value_double`, `sqlite3_value_int`,
/// `sqlite3_value_int64`, `sqlite3_value_text`, `sqlite3_value_text16`
pub fn sqlite3_value_pointer(base: *SQLiteBase, value: ?*sqlite.Value, text: [*c]const u8) ?*anyopaque {
    _ = base;
    return api.sqlite3_value_pointer(value, text);
}
