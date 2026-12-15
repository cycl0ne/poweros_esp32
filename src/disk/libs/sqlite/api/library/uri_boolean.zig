// SPDX-License-Identifier: MIT
//! sqlite3_uri_boolean: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Obtain Values For URI Parameters.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_uri_boolean(base: *SQLiteBase, z: [*c]const u8, zParam: [*c]const u8, bDefault: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -388.
///
/// INPUTS:
/// - `z`: as SQLite's `sqlite3_uri_boolean` has it.
/// - `zParam`: as SQLite's `sqlite3_uri_boolean` has it.
/// - `bDefault`: as SQLite's `sqlite3_uri_boolean` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/uri_parameter.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_uri_boolean`, unchanged: what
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
/// `sqlite3_uri_parameter`, `sqlite3_uri_int64`, `sqlite3_uri_key`
pub fn sqlite3_uri_boolean(base: *SQLiteBase, z: [*c]const u8, zParam: [*c]const u8, bDefault: c_int) c_int {
    _ = base;
    return api.sqlite3_uri_boolean(z, zParam, bDefault);
}
