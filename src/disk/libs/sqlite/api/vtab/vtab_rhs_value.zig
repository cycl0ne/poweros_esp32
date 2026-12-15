// SPDX-License-Identifier: MIT
//! sqlite3_vtab_rhs_value: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Constraint values in xBestIndex().
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_vtab_rhs_value(base: *SQLiteBase, arg1: ?*anyopaque, n: c_int, ppVal: [*c]?*sqlite.Value) c_int
/// ```
///
/// SINCE: 1.1. LVO -1184.
///
/// INPUTS:
/// - `arg1`: as SQLite's `sqlite3_vtab_rhs_value` has it.
/// - `n`: as SQLite's `sqlite3_vtab_rhs_value` has it.
/// - `ppVal`: as SQLite's `sqlite3_vtab_rhs_value` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/vtab_rhs_value.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_vtab_rhs_value`, unchanged: what
/// https://sqlite.org/c3ref/vtab_rhs_value.html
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
pub fn sqlite3_vtab_rhs_value(base: *SQLiteBase, arg1: ?*anyopaque, n: c_int, ppVal: [*c]?*sqlite.Value) c_int {
    _ = base;
    return api.sqlite3_vtab_rhs_value(arg1, n, ppVal);
}
