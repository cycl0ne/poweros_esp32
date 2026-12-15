// SPDX-License-Identifier: MIT
//! sqlite3_uri_key: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Obtain Values For URI Parameters.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_uri_key(base: *SQLiteBase, z: [*c]const u8, N: c_int) [*c]const u8
/// ```
///
/// SINCE: 1.1. LVO -396.
///
/// INPUTS:
/// - `z`: as SQLite's `sqlite3_uri_key` has it.
/// - `N`: as SQLite's `sqlite3_uri_key` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/uri_parameter.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_uri_key`, unchanged: what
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
/// `sqlite3_uri_parameter`, `sqlite3_uri_boolean`, `sqlite3_uri_int64`
pub fn sqlite3_uri_key(base: *SQLiteBase, z: [*c]const u8, N: c_int) [*c]const u8 {
    _ = base;
    return api.sqlite3_uri_key(z, N);
}
