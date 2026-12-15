// SPDX-License-Identifier: MIT
//! sqlite3_context_db_handle: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Database Connection For Functions.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_context_db_handle(base: *SQLiteBase, context: ?*sqlite.Context) ?*sqlite.Database
/// ```
///
/// SINCE: 1.1. LVO -768.
///
/// INPUTS:
/// - `context`: as SQLite's `sqlite3_context_db_handle` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/context_db_handle.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_context_db_handle`, unchanged: what
/// https://sqlite.org/c3ref/context_db_handle.html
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
pub fn sqlite3_context_db_handle(base: *SQLiteBase, context: ?*sqlite.Context) ?*sqlite.Database {
    _ = base;
    return api.sqlite3_context_db_handle(context);
}
