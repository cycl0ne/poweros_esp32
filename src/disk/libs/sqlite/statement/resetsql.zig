// SPDX-License-Identifier: MIT
//! ResetSQL: makes a statement ready to run again from its start.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Makes a statement ready to run again from its start.
///
/// SYNOPSIS:
/// ```zig
/// fn ResetSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
/// ```
///
/// SINCE: 1.0. LVO -52.
///
/// INPUTS:
/// - `statement`: the statement.
///
/// RESULT:
/// `SQLITE_OK`; the failure of the statement's last step, if it
/// failed; `SQLITE_MISUSE` for a null statement.
///
/// BEHAVIOR:
/// `sqlite3_reset`. The values bound to the parameters are kept;
/// `ClearSQLBindings` makes them NULL. A statement left in the middle of
/// its rows holds the database's file locked for reading until it is
/// reset, run to its end, or disposed of.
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
/// `StepSQL`, `ClearSQLBindings`
pub fn ResetSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_MISUSE;
    return _database.runStatement(stmt, c.sqlite3_reset, .{stmt});
}
