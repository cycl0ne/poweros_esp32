// SPDX-License-Identifier: MIT
//! sqlite3_str_appendall: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Add Content To A Dynamic String.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_str_appendall(base: *SQLiteBase, str: ?*sqlite.Str, zIn: [*c]const u8) void
/// ```
///
/// SINCE: 1.1. LVO -1064.
///
/// INPUTS:
/// - `str`: as SQLite's `sqlite3_str_appendall` has it.
/// - `zIn`: as SQLite's `sqlite3_str_appendall` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_str_appendall`, unchanged: what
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
/// `sqlite3_str_append`, `sqlite3_str_appendchar`, `sqlite3_str_reset`
pub fn sqlite3_str_appendall(base: *SQLiteBase, str: ?*sqlite.Str, zIn: [*c]const u8) void {
    _ = base;
    return api.sqlite3_str_appendall(str, zIn);
}
