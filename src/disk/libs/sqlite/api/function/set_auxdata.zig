// SPDX-License-Identifier: MIT
//! sqlite3_set_auxdata: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Function Auxiliary Data.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_set_auxdata(base: *SQLiteBase, context: ?*sqlite.Context, N: c_int, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
/// ```
///
/// SINCE: 1.1. LVO -776.
///
/// INPUTS:
/// - `context`: as SQLite's `sqlite3_set_auxdata` has it.
/// - `N`: as SQLite's `sqlite3_set_auxdata` has it.
/// - `data`: as SQLite's `sqlite3_set_auxdata` has it.
/// - `destructor`: as SQLite's `sqlite3_set_auxdata` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_set_auxdata`, unchanged: what
/// https://sqlite.org/c3ref/get_auxdata.html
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
/// `sqlite3_get_auxdata`
pub fn sqlite3_set_auxdata(base: *SQLiteBase, context: ?*sqlite.Context, N: c_int, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void {
    _ = base;
    return api.sqlite3_set_auxdata(context, N, data, destructor);
}
