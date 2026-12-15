// SPDX-License-Identifier: MIT
//! BindSQLBlob: gives a parameter bytes, as a blob.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Gives a parameter bytes, as a blob.
///
/// SYNOPSIS:
/// ```zig
/// fn BindSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, data: ?*const anyopaque, length: i32) i32
/// ```
///
/// SINCE: 1.0. LVO -76.
///
/// INPUTS:
/// - `statement`: the statement.
/// - `index`: the parameter's number, from 1: a `?` the next number,
///   `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
/// - `data`: the bytes; null for `length` zero bytes.
/// - `length`: how many.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
/// parameter of; `SQLITE_MISUSE` for a null statement, or one in the
/// middle of its rows - reset it first.
/// `SQLITE_NOMEM` without memory for the copy; `SQLITE_TOOBIG` for a blob
/// larger than SQLite takes.
///
/// BEHAVIOR:
/// `sqlite3_bind_blob` with `SQLITE_TRANSIENT`, the bytes copied before
/// the call answers; `sqlite3_bind_zeroblob` for null `data`. A length
/// below 0 is 0.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The bytes stay the caller's, and may go once the call answers.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BindSQLText`, `GetSQLBlob`
pub fn BindSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, data: ?*const anyopaque, length: i32) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_MISUSE;
    const count = @max(length, 0);
    if (data) |bytes| return _database.runStatement(stmt, c.sqlite3_bind_blob, .{ stmt, index, bytes, count, c.SQLITE_TRANSIENT });
    return _database.runStatement(stmt, c.sqlite3_bind_zeroblob, .{ stmt, index, count });
}
