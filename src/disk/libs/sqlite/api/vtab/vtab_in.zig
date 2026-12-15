// SPDX-License-Identifier: MIT
//! sqlite3_vtab_in: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Identify and handle IN constraints in xBestIndex.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_vtab_in(base: *SQLiteBase, arg1: ?*anyopaque, iCons: c_int, bHandle: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1172.
///
/// INPUTS:
/// - `arg1`: as SQLite's `sqlite3_vtab_in` has it.
/// - `iCons`: as SQLite's `sqlite3_vtab_in` has it.
/// - `bHandle`: as SQLite's `sqlite3_vtab_in` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/vtab_in.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_vtab_in`, unchanged: what
/// https://sqlite.org/c3ref/vtab_in.html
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
pub fn sqlite3_vtab_in(base: *SQLiteBase, arg1: ?*anyopaque, iCons: c_int, bHandle: c_int) c_int {
    _ = base;
    return api.sqlite3_vtab_in(arg1, iCons, bHandle);
}
