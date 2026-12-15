// SPDX-License-Identifier: MIT
//! GetSQLValueInteger: answers a value as a whole number.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Answers a value as a whole number.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLValueInteger(base: *SQLiteBase, value: ?*sqlite.Value) i64
/// ```
///
/// SINCE: 1.1. LVO -140.
///
/// INPUTS:
/// - `value`: one of the values a function's hook was handed.
///
/// RESULT:
/// The number: text read as SQL reads a number, a floating-point number
/// cut toward 0 within the range of an `i64`, NULL as 0; 0 for a null
/// value.
///
/// BEHAVIOR:
/// `sqlite3_value_int64`.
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
pub fn GetSQLValueInteger(base: *SQLiteBase, value: ?*sqlite.Value) i64 {
    _ = base;
    return api.sqlite3_value_int64(value orelse return 0);
}
