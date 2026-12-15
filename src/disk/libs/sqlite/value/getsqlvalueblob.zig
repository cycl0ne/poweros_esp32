// SPDX-License-Identifier: MIT
//! GetSQLValueBlob: answers a value as bytes.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Answers a value as bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLValueBlob(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) ?*const anyopaque
/// ```
///
/// SINCE: 1.1. LVO -152.
///
/// INPUTS:
/// - `value`: one of the values a function's hook was handed.
/// - `length`: set to how many bytes; null when that is not wanted.
///
/// RESULT:
/// The bytes: a blob's, text's UTF-8, a number's as it is written. Null
/// for NULL, for a blob of no bytes, without memory, and for a null
/// value, `length` then 0.
///
/// BEHAVIOR:
/// `sqlite3_value_blob`, then `sqlite3_value_bytes`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: not from an interrupt.
/// - Locks: none; it is called from the function's hook, while the
///   statement that called the function runs.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The value's: good until the hook returns, or the value is read
/// another way.
///
/// SEE ALSO:
/// `GetSQLValueText`, `GetSQLValueType`
pub fn GetSQLValueBlob(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) ?*const anyopaque {
    _ = base;
    if (length) |out| out.* = 0;
    const one = value orelse return null;
    const bytes = api.sqlite3_value_blob(one);
    if (length) |out| out.* = api.sqlite3_value_bytes(one);
    return bytes;
}
