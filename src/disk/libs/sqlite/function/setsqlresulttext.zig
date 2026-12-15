// SPDX-License-Identifier: MIT
//! SetSQLResultText: makes a function's answer text.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");
const c = @import("../_c.zig");

/// Makes a function's answer text.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSQLResultText(base: *SQLiteBase, context: ?*sqlite.Context, text: [*]const u8, length: i32) void
/// ```
///
/// SINCE: 1.1. LVO -164.
///
/// INPUTS:
/// - `context`: the object the function's hook was handed.
/// - `text`: UTF-8.
/// - `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
///   text that ends at its NUL.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `sqlite3_result_text`, the text copied before it returns. The last of these calls in a hook is the answer; nothing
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
pub fn SetSQLResultText(base: *SQLiteBase, context: ?*sqlite.Context, text: [*]const u8, length: i32) void {
    _ = base;
    c.sqlite3_result_text(context orelse return, text, length, c.SQLITE_TRANSIENT);
}
