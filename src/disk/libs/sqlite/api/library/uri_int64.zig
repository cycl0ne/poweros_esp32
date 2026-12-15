// SPDX-License-Identifier: MIT
//! sqlite3_uri_int64: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Obtain Values For URI Parameters.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_uri_int64(base: *SQLiteBase, filename: [*c]const u8, text: [*c]const u8, number: i64) i64
/// ```
///
/// SINCE: 1.1. LVO -392.
///
/// INPUTS:
/// - `filename`: as SQLite's `sqlite3_uri_int64` has it.
/// - `text`: as SQLite's `sqlite3_uri_int64` has it.
/// - `number`: as SQLite's `sqlite3_uri_int64` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/uri_parameter.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_uri_int64`, unchanged: what
/// https://sqlite.org/c3ref/uri_parameter.html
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
/// `sqlite3_uri_parameter`, `sqlite3_uri_boolean`, `sqlite3_uri_key`
pub fn sqlite3_uri_int64(base: *SQLiteBase, filename: [*c]const u8, text: [*c]const u8, number: i64) i64 {
    _ = base;
    return api.sqlite3_uri_int64(filename, text, number);
}
