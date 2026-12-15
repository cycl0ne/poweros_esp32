// SPDX-License-Identifier: MIT
//! sqlite3_result_subtype: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Setting The Subtype Of An SQL Function.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_result_subtype(base: *SQLiteBase, context: ?*sqlite.Context, number: c_uint) void
/// ```
///
/// SINCE: 1.1. LVO -868.
///
/// INPUTS:
/// - `context`: as SQLite's `sqlite3_result_subtype` has it.
/// - `number`: as SQLite's `sqlite3_result_subtype` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_result_subtype`, unchanged: what
/// https://sqlite.org/c3ref/result_subtype.html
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
pub fn sqlite3_result_subtype(base: *SQLiteBase, context: ?*sqlite.Context, number: c_uint) void {
    _ = base;
    return api.sqlite3_result_subtype(context, number);
}
