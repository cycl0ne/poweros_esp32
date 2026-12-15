// SPDX-License-Identifier: MIT
//! GetSQLValueText: answers a value as text.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");

/// Answers a value as text.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLValueText(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) ?[*:0]const u8
/// ```
///
/// SINCE: 1.1. LVO -148.
///
/// INPUTS:
/// - `value`: one of the values a function's hook was handed.
/// - `length`: set to the text's bytes, without its NUL; null when that
///   is not wanted.
///
/// RESULT:
/// The text, UTF-8, with a NUL after it: a number written as SQL writes
/// it, a blob's bytes as they are. Null for NULL, without memory, and for
/// a null value, `length` then 0.
///
/// BEHAVIOR:
/// `sqlite3_value_text`, then `sqlite3_value_bytes`. Text may hold a NUL
/// of its own; the length counts past it.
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
/// `GetSQLValueBlob`, `GetSQLValueType`
pub fn GetSQLValueText(base: *SQLiteBase, value: ?*sqlite.Value, length: ?*i32) ?[*:0]const u8 {
    _ = base;
    if (length) |out| out.* = 0;
    const one = value orelse return null;
    const text: ?[*:0]const u8 = @ptrCast(api.sqlite3_value_text(one));
    if (length) |out| out.* = api.sqlite3_value_bytes(one);
    return text;
}
