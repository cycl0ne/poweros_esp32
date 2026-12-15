// SPDX-License-Identifier: MIT
//! sqlite3_status: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// SQLite Runtime Status.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_status(base: *SQLiteBase, op: c_int, pCurrent: [*c]c_int, pHighwater: [*c]c_int, resetFlag: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1088.
///
/// INPUTS:
/// - `op`: as SQLite's `sqlite3_status` has it.
/// - `pCurrent`: as SQLite's `sqlite3_status` has it.
/// - `pHighwater`: as SQLite's `sqlite3_status` has it.
/// - `resetFlag`: as SQLite's `sqlite3_status` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/status.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_status`, unchanged: what
/// https://sqlite.org/c3ref/status.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// The counts are the library's: every database of every program.
///
/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_status64`
pub fn sqlite3_status(base: *SQLiteBase, op: c_int, pCurrent: [*c]c_int, pHighwater: [*c]c_int, resetFlag: c_int) c_int {
    _ = base;
    return api.sqlite3_status(op, pCurrent, pHighwater, resetFlag);
}
