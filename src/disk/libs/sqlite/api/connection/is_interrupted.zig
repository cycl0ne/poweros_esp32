// SPDX-License-Identifier: MIT
//! sqlite3_is_interrupted: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Interrupt A Long-Running Query.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_is_interrupted(base: *SQLiteBase, db: ?*sqlite.Database) c_int
/// ```
///
/// SINCE: 1.1. LVO -288.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_is_interrupted` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/interrupt.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_is_interrupted`, unchanged: what
/// https://sqlite.org/c3ref/interrupt.html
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
/// `sqlite3_interrupt`
pub fn sqlite3_is_interrupted(base: *SQLiteBase, db: ?*sqlite.Database) c_int {
    _ = base;
    return api.sqlite3_is_interrupted(db);
}
