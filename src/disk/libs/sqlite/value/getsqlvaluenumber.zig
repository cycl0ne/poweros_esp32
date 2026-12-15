// SPDX-License-Identifier: MIT
//! GetSQLValueNumber: answers a value as a floating-point number.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Answers a value as a floating-point number.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLValueNumber(base: *SQLiteBase, value: ?*sqlite.Value) f64
/// ```
///
/// SINCE: 1.1. LVO -144.
///
/// INPUTS:
/// - `value`: one of the values a function's hook was handed.
///
/// RESULT:
/// The number, NULL as 0; 0 for a null value.
///
/// BEHAVIOR:
/// `sqlite3_value_double`.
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
pub fn GetSQLValueNumber(base: *SQLiteBase, value: ?*sqlite.Value) f64 {
    _ = base;
    return api.sqlite3_value_double(value orelse return 0);
}
