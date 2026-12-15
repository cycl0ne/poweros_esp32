// SPDX-License-Identifier: MIT
//! GetSQLText: answers a column of the row as text.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers a column of the row as text.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?[*:0]const u8
/// ```
///
/// SINCE: 1.0. LVO -112.
///
/// INPUTS:
/// - `statement`: the statement, its last step answered `SQLITE_ROW`.
/// - `column`: the column, from 0.
/// - `length`: set to the text's bytes, without its NUL; null when that
///   is not wanted.
///
/// RESULT:
/// The text, UTF-8, with a NUL after it: a number written as SQL writes
/// it, a blob's bytes as they are. Null for NULL, without memory, and for
/// a null statement, `length` then 0.
///
/// BEHAVIOR:
/// `sqlite3_column_text`, then `sqlite3_column_bytes`. A number read
/// as text is text from then on in this row: `GetSQLColumnType` answers
/// `SQLITE_TEXT` for it. Text may hold a NUL of its own; the length
/// counts past it.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The statement's: good until its next step, reset or disposal, or the
/// next `GetSQLBlob` of the same column.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetSQLBlob`, `GetSQLColumnType`, `BindSQLText`
pub fn GetSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?[*:0]const u8 {
    _ = base;
    if (length) |out| out.* = 0;
    const stmt = _database.stmtOf(statement) orelse return null;
    return _database.run(stmt.db, textOnStack, .{ stmt, column, length });
}

fn textOnStack(stmt: *_database.Stmt, column: i32, length: ?*i32) ?[*:0]const u8 {
    const text = c.sqlite3_column_text(stmt.handle, column);
    if (length) |out| out.* = c.sqlite3_column_bytes(stmt.handle, column);
    return text;
}
