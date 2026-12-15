// SPDX-License-Identifier: MIT
//! GetSQLAggregate: answers memory kept for one run of an aggregate.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Answers memory kept for one run of an aggregate.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLAggregate(base: *SQLiteBase, context: ?*sqlite.Context, bytes: i32) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -132.
///
/// INPUTS:
/// - `context`: the object an aggregate's hook was handed.
/// - `bytes`: how many it wants; at its first call, the memory's size.
///
/// RESULT:
/// The memory, zeroed at the first call of a run, the same memory at each
/// call after it; null without memory, for a null context, and at
/// `SQL_FINAL` of a run that had no row when `bytes` is 0.
///
/// BEHAVIOR:
/// `sqlite3_aggregate_context`. One run is one group of rows: the memory
/// is new for each and given back after its `SQL_FINAL`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: not from an interrupt.
/// - Locks: none; it is called from the function's hook, while the
///   statement that called the function runs.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// SQLite's, for the run.
///
/// EXAMPLES:
/// ```zig
/// // SQL_STEP: add up; SQL_FINAL: answer the sum.
/// const sum: *i64 = @ptrCast(@alignCast(sl.GetSQLAggregate(context, 8) orelse return 0));
/// ```
///
/// SEE ALSO:
/// `CreateSQLFunction`
pub fn GetSQLAggregate(base: *SQLiteBase, context: ?*sqlite.Context, bytes: i32) ?*anyopaque {
    _ = base;
    return api.sqlite3_aggregate_context(context orelse return null, bytes);
}
