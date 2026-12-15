// SPDX-License-Identifier: MIT
//! SetSQLResultNumber: makes a function's answer a floating-point number.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Makes a function's answer a floating-point number.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSQLResultNumber(base: *SQLiteBase, context: ?*sqlite.Context, value: f64) void
/// ```
///
/// SINCE: 1.1. LVO -160.
///
/// INPUTS:
/// - `context`: the object the function's hook was handed.
/// - `value`: the number; a NaN is NULL, as SQLite has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `sqlite3_result_double`. The last of these calls in a hook is the answer; nothing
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
pub fn SetSQLResultNumber(base: *SQLiteBase, context: ?*sqlite.Context, value: f64) void {
    _ = base;
    api.sqlite3_result_double(context orelse return, value);
}
