// SPDX-License-Identifier: MIT
//! sqlite3_keyword_name: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// SQL Keyword Checking.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_keyword_name(base: *SQLiteBase, n: c_int, arg2: [*c][*c]const u8, arg3: [*c]c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1044.
///
/// INPUTS:
/// - `n`: as SQLite's `sqlite3_keyword_name` has it.
/// - `arg2`: as SQLite's `sqlite3_keyword_name` has it.
/// - `arg3`: as SQLite's `sqlite3_keyword_name` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/keyword_count.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_keyword_name`, unchanged: what
/// https://sqlite.org/c3ref/keyword_count.html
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
/// `sqlite3_keyword_count`, `sqlite3_keyword_check`
pub fn sqlite3_keyword_name(base: *SQLiteBase, n: c_int, arg2: [*c][*c]const u8, arg3: [*c]c_int) c_int {
    _ = base;
    return api.sqlite3_keyword_name(n, arg2, arg3);
}
