// SPDX-License-Identifier: MIT
//! sqlite3_interrupt: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Interrupt A Long-Running Query.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_interrupt(base: *SQLiteBase, db: ?*sqlite.Database) void
/// ```
///
/// SINCE: 1.1. LVO -284.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_interrupt` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_interrupt`, unchanged: what
/// https://sqlite.org/c3ref/interrupt.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// Called from any task, while another is in a call on the database: that
/// call stops, with SQLITE_INTERRUPT, at its next chance.
///
/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_is_interrupted`
pub fn sqlite3_interrupt(base: *SQLiteBase, db: ?*sqlite.Database) void {
    _ = base;
    return api.sqlite3_interrupt(db);
}
