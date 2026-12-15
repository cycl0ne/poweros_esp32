// SPDX-License-Identifier: MIT
//! SetSQLResultNull: makes a function's answer NULL.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Makes a function's answer NULL.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSQLResultNull(base: *SQLiteBase, context: ?*sqlite.Context) void
/// ```
///
/// SINCE: 1.1. LVO -172.
///
/// INPUTS:
/// - `context`: the object the function's hook was handed.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `sqlite3_result_null`. An answer never set is NULL too. The last of these calls in a hook is the answer; nothing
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
pub fn SetSQLResultNull(base: *SQLiteBase, context: ?*sqlite.Context) void {
    _ = base;
    api.sqlite3_result_null(context orelse return);
}
