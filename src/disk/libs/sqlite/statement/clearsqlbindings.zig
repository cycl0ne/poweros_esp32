// SPDX-License-Identifier: MIT
//! ClearSQLBindings: makes every parameter of a statement NULL.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Makes every parameter of a statement NULL.
///
/// SYNOPSIS:
/// ```zig
/// fn ClearSQLBindings(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
/// ```
///
/// SINCE: 1.0. LVO -56.
///
/// INPUTS:
/// - `statement`: the statement.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_MISUSE` for a null statement.
///
/// BEHAVIOR:
/// `sqlite3_clear_bindings`. What a parameter was given goes; a statement
/// in the middle of its rows is not reset by it.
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
/// `ResetSQL`, `BindSQLNull`
pub fn ClearSQLBindings(base: *SQLiteBase, statement: ?*sqlite.Statement) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_MISUSE;
    return _database.runStatement(stmt, c.sqlite3_clear_bindings, .{stmt});
}
