// SPDX-License-Identifier: MIT
//! sqlite3_transfer_bindings: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Deprecated Functions.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_transfer_bindings(base: *SQLiteBase, statement: ?*sqlite.Statement, statement2: ?*sqlite.Statement) c_int
/// ```
///
/// SINCE: 1.1. LVO -668.
///
/// INPUTS:
/// - `statement`: as SQLite's `sqlite3_transfer_bindings` has it.
/// - `statement2`: as SQLite's `sqlite3_transfer_bindings` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/aggregate_count.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_transfer_bindings`, unchanged: what
/// https://sqlite.org/c3ref/aggregate_count.html
/// says of it holds here. It runs on the stack of the statement's database,
/// the database held for the caller meanwhile: a callback it calls runs
/// there too, and may call the library again with the same database.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the statement's database,
///   and where SQLite does - for the file's handler, a lock another
///   database holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_aggregate_count`, `sqlite3_expired`, `sqlite3_global_recover`,
/// `sqlite3_thread_cleanup`, `sqlite3_memory_alarm`
pub fn sqlite3_transfer_bindings(base: *SQLiteBase, statement: ?*sqlite.Statement, statement2: ?*sqlite.Statement) c_int {
    _ = base;
    return _database.runStatement(_database.rawStatement(statement), api.sqlite3_transfer_bindings, .{ statement, statement2 });
}
