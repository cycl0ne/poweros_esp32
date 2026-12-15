// SPDX-License-Identifier: MIT
//! sqlite3_strlike: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// String LIKE Matching.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_strlike(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8, cEsc: c_uint) c_int
/// ```
///
/// SINCE: 1.1. LVO -1136.
///
/// INPUTS:
/// - `zGlob`: as SQLite's `sqlite3_strlike` has it.
/// - `zStr`: as SQLite's `sqlite3_strlike` has it.
/// - `cEsc`: as SQLite's `sqlite3_strlike` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/strlike.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_strlike`, unchanged: what
/// https://sqlite.org/c3ref/strlike.html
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
pub fn sqlite3_strlike(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8, cEsc: c_uint) c_int {
    _ = base;
    return api.sqlite3_strlike(zGlob, zStr, cEsc);
}
