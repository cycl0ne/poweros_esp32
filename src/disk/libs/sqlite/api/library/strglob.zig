// SPDX-License-Identifier: MIT
//! sqlite3_strglob: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// String Globbing.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_strglob(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -1132.
///
/// INPUTS:
/// - `zGlob`: as SQLite's `sqlite3_strglob` has it.
/// - `zStr`: as SQLite's `sqlite3_strglob` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/strglob.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_strglob`, unchanged: what
/// https://sqlite.org/c3ref/strglob.html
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
pub fn sqlite3_strglob(base: *SQLiteBase, zGlob: [*c]const u8, zStr: [*c]const u8) c_int {
    _ = base;
    return api.sqlite3_strglob(zGlob, zStr);
}
