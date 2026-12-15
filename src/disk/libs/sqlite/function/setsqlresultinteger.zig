// SPDX-License-Identifier: MIT
//! SetSQLResultInteger: makes a function's answer a whole number.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Makes a function's answer a whole number.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSQLResultInteger(base: *SQLiteBase, context: ?*sqlite.Context, value: i64) void
/// ```
///
/// SINCE: 1.1. LVO -156.
///
/// INPUTS:
/// - `context`: the object the function's hook was handed.
/// - `value`: the number.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `sqlite3_result_int64`. The last of these calls in a hook is the answer; nothing
/// for a null context.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: not from an interrupt.
/// - Locks: none; it is called from the function's hook, while the
///   statement that called the function runs.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `CreateSQLFunction`, `SetSQLResultError`
pub fn SetSQLResultInteger(base: *SQLiteBase, context: ?*sqlite.Context, value: i64) void {
    _ = base;
    api.sqlite3_result_int64(context orelse return, value);
}
