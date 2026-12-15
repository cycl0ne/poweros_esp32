// SPDX-License-Identifier: MIT
//! SetSQLResultError: makes a function fail.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Makes a function fail.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSQLResultError(base: *SQLiteBase, context: ?*sqlite.Context, message: [*:0]const u8, code: i32) void
/// ```
///
/// SINCE: 1.1. LVO -176.
///
/// INPUTS:
/// - `context`: the object the function's hook was handed.
/// - `message`: what failed, copied; `SQLError` answers it.
/// - `code`: the code the statement fails with; 0 for `SQLITE_ERROR`.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `sqlite3_result_error`, and `sqlite3_result_error_code` with a code.
/// The statement that called the function stops at the row with the
/// failure: `StepSQL` answers the code. The last of these calls in a hook is the answer; nothing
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
pub fn SetSQLResultError(base: *SQLiteBase, context: ?*sqlite.Context, message: [*:0]const u8, code: i32) void {
    _ = base;
    const one = context orelse return;
    api.sqlite3_result_error(one, message, -1);
    if (code != 0) api.sqlite3_result_error_code(one, code);
}
