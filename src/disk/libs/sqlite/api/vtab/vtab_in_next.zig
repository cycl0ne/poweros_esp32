// SPDX-License-Identifier: MIT
//! sqlite3_vtab_in_next: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Find all elements on the right-hand side of an IN constraint.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_vtab_in_next(base: *SQLiteBase, pVal: ?*sqlite.Value, ppOut: [*c]?*sqlite.Value) c_int
/// ```
///
/// SINCE: 1.1. LVO -1180.
///
/// INPUTS:
/// - `pVal`: as SQLite's `sqlite3_vtab_in_next` has it.
/// - `ppOut`: as SQLite's `sqlite3_vtab_in_next` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/vtab_in_first.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_vtab_in_next`, unchanged: what
/// https://sqlite.org/c3ref/vtab_in_first.html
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
/// `sqlite3_vtab_in_first`
pub fn sqlite3_vtab_in_next(base: *SQLiteBase, pVal: ?*sqlite.Value, ppOut: [*c]?*sqlite.Value) c_int {
    _ = base;
    return api.sqlite3_vtab_in_next(pVal, ppOut);
}
