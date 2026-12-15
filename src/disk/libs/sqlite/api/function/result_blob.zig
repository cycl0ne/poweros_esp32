// SPDX-License-Identifier: MIT
//! sqlite3_result_blob: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Setting The Result Of An SQL Function.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_result_blob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void
/// ```
///
/// SINCE: 1.1. LVO -788.
///
/// INPUTS:
/// - `context`: as SQLite's `sqlite3_result_blob` has it.
/// - `data`: as SQLite's `sqlite3_result_blob` has it.
/// - `length`: as SQLite's `sqlite3_result_blob` has it.
/// - `destructor`: as SQLite's `sqlite3_result_blob` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_result_blob`, unchanged: what
/// https://sqlite.org/c3ref/result_blob.html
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
/// `sqlite3_result_blob64`, `sqlite3_result_double`,
/// `sqlite3_result_error`, `sqlite3_result_error16`,
/// `sqlite3_result_error_toobig`, `sqlite3_result_error_nomem`
pub fn sqlite3_result_blob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: c_int, destructor: ?*const fn (?*anyopaque) callconv(.c) void) void {
    _ = base;
    return api.sqlite3_result_blob(context, data, length, destructor);
}
