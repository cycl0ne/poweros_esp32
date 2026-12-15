// SPDX-License-Identifier: MIT
//! sqlite3_str_reset: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Add Content To A Dynamic String.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_str_reset(base: *SQLiteBase, str: ?*sqlite.Str) void
/// ```
///
/// SINCE: 1.1. LVO -1072.
///
/// INPUTS:
/// - `str`: as SQLite's `sqlite3_str_reset` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_str_reset`, unchanged: what
/// https://sqlite.org/c3ref/str_appendf.html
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
/// `sqlite3_str_append`, `sqlite3_str_appendall`, `sqlite3_str_appendchar`
pub fn sqlite3_str_reset(base: *SQLiteBase, str: ?*sqlite.Str) void {
    _ = base;
    return api.sqlite3_str_reset(str);
}
