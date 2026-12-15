// SPDX-License-Identifier: MIT
//! GetSQLValueType: answers what a value holds.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Answers what a value holds.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLValueType(base: *SQLiteBase, value: ?*sqlite.Value) i32
/// ```
///
/// SINCE: 1.1. LVO -136.
///
/// INPUTS:
/// - `value`: one of the values a function's hook was handed.
///
/// RESULT:
/// `SQLITE_INTEGER`, `SQLITE_FLOAT`, `SQLITE_TEXT`, `SQLITE_BLOB` or
/// `SQLITE_NULL`; `SQLITE_NULL` for a null value.
///
/// BEHAVIOR:
/// `sqlite3_value_type`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: not from an interrupt.
/// - Locks: none; it is called from the function's hook, while the
///   statement that called the function runs.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `CreateSQLFunction`, `GetSQLValueText`, `GetSQLValueBlob`
pub fn GetSQLValueType(base: *SQLiteBase, value: ?*sqlite.Value) i32 {
    _ = base;
    return api.sqlite3_value_type(value orelse return sqlite.SQLITE_NULL);
}
