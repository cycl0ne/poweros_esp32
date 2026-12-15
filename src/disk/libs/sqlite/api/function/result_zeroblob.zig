// SPDX-License-Identifier: MIT
//! sqlite3_result_zeroblob: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Setting The Result Of An SQL Function.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_result_zeroblob(base: *SQLiteBase, context: ?*sqlite.Context, n: c_int) void
/// ```
///
/// SINCE: 1.1. LVO -860.
///
/// INPUTS:
/// - `context`: as SQLite's `sqlite3_result_zeroblob` has it.
/// - `n`: as SQLite's `sqlite3_result_zeroblob` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_result_zeroblob`, unchanged: what
/// https://sqlite.org/c3ref/result_blob.html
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
/// `sqlite3_result_blob`, `sqlite3_result_blob64`, `sqlite3_result_double`,
/// `sqlite3_result_error`, `sqlite3_result_error16`,
/// `sqlite3_result_error_toobig`
pub fn sqlite3_result_zeroblob(base: *SQLiteBase, context: ?*sqlite.Context, n: c_int) void {
    _ = base;
    return api.sqlite3_result_zeroblob(context, n);
}
