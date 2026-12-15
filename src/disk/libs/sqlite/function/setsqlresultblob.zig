// SPDX-License-Identifier: MIT
//! SetSQLResultBlob: makes a function's answer bytes, a blob.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");
const c = @import("../_c.zig");

/// Makes a function's answer bytes, a blob.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSQLResultBlob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: i32) void
/// ```
///
/// SINCE: 1.1. LVO -168.
///
/// INPUTS:
/// - `context`: the object the function's hook was handed.
/// - `data`: the bytes; null for `length` zero bytes.
/// - `length`: how many; below 0 is 0.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `sqlite3_result_blob`, the bytes copied before it returns;
/// `sqlite3_result_zeroblob` for null `data`. The last of these calls in a hook is the answer; nothing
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
pub fn SetSQLResultBlob(base: *SQLiteBase, context: ?*sqlite.Context, data: ?*const anyopaque, length: i32) void {
    _ = base;
    const one = context orelse return;
    const count = @max(length, 0);
    if (data) |bytes| c.sqlite3_result_blob(one, bytes, count, c.SQLITE_TRANSIENT) else api.sqlite3_result_zeroblob(one, count);
}
