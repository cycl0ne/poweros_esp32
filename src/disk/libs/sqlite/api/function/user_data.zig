// SPDX-License-Identifier: MIT
//! sqlite3_user_data: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// User Data For Functions.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_user_data(base: *SQLiteBase, context: ?*sqlite.Context) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -764.
///
/// INPUTS:
/// - `context`: as SQLite's `sqlite3_user_data` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/user_data.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_user_data`, unchanged: what
/// https://sqlite.org/c3ref/user_data.html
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
pub fn sqlite3_user_data(base: *SQLiteBase, context: ?*sqlite.Context) ?*anyopaque {
    _ = base;
    return api.sqlite3_user_data(context);
}
