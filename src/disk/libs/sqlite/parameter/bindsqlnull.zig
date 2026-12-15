// SPDX-License-Identifier: MIT
//! BindSQLNull: makes a parameter NULL.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Makes a parameter NULL.
///
/// SYNOPSIS:
/// ```zig
/// fn BindSQLNull(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32) i32
/// ```
///
/// SINCE: 1.0. LVO -80.
///
/// INPUTS:
/// - `statement`: the statement.
/// - `index`: the parameter's number, from 1: a `?` the next number,
///   `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
/// parameter of; `SQLITE_MISUSE` for a null statement, or one in the
/// middle of its rows - reset it first.
///
/// BEHAVIOR:
/// `sqlite3_bind_null`. A parameter nothing was bound to is NULL
/// already.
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
/// `ClearSQLBindings`
pub fn BindSQLNull(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_MISUSE;
    return _database.runStatement(stmt, c.sqlite3_bind_null, .{ stmt, index });
}
