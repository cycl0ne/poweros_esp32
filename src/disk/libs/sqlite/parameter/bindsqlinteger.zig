// SPDX-License-Identifier: MIT
//! BindSQLInteger: gives a parameter a whole number.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Gives a parameter a whole number.
///
/// SYNOPSIS:
/// ```zig
/// fn BindSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: i64) i32
/// ```
///
/// SINCE: 1.0. LVO -64.
///
/// INPUTS:
/// - `statement`: the statement.
/// - `index`: the parameter's number, from 1: a `?` the next number,
///   `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
/// - `value`: the number.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
/// parameter of; `SQLITE_MISUSE` for a null statement, or one in the
/// middle of its rows - reset it first.
///
/// BEHAVIOR:
/// `sqlite3_bind_int64`. The value is the parameter's until it is given
/// another, or `ClearSQLBindings` makes it NULL.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BindSQLNumber`, `BindSQLText`, `FindSQLParameter`
pub fn BindSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: i64) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_MISUSE;
    return _database.runStatement(stmt, c.sqlite3_bind_int64, .{ stmt, index, value });
}
