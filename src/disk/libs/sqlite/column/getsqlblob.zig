// SPDX-License-Identifier: MIT
//! GetSQLBlob: answers a column of the row as bytes.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers a column of the row as bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?*const anyopaque
/// ```
///
/// SINCE: 1.0. LVO -116.
///
/// INPUTS:
/// - `statement`: the statement, its last step answered `SQLITE_ROW`.
/// - `column`: the column, from 0.
/// - `length`: set to the count of bytes; null when that is not
///   wanted.
///
/// RESULT:
/// The bytes: a blob's, text's without a NUL, a number's as SQL writes
/// it. Null for NULL, for a blob of no bytes, without memory, and for a
/// null statement, `length` then 0.
///
/// BEHAVIOR:
/// `sqlite3_column_blob`, then `sqlite3_column_bytes`.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The statement's: good until its next step, reset or disposal, or the
/// next `GetSQLText` of the same column.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetSQLText`, `BindSQLBlob`
pub fn GetSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?*const anyopaque {
    _ = base;
    if (length) |out| out.* = 0;
    const stmt = _database.stmtOf(statement) orelse return null;
    return _database.run(stmt.db, blobOnStack, .{ stmt, column, length });
}

fn blobOnStack(stmt: *_database.Stmt, column: i32, length: ?*i32) ?*const anyopaque {
    const bytes = c.sqlite3_column_blob(stmt.handle, column);
    if (length) |out| out.* = c.sqlite3_column_bytes(stmt.handle, column);
    return bytes;
}
