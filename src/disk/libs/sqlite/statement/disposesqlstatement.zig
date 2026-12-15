// SPDX-License-Identifier: MIT
//! DisposeSQLStatement: gives a statement back.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Gives a statement back.
///
/// SYNOPSIS:
/// ```zig
/// fn DisposeSQLStatement(base: *SQLiteBase, statement: ?*sqlite.Statement) void
/// ```
///
/// SINCE: 1.0. LVO -60.
///
/// INPUTS:
/// - `statement`: the statement; null does nothing.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `sqlite3_finalize`: the statement is stopped where it is - a change
/// it was making is rolled back, unless it ran to its end - and freed.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The statement is gone when the call answers, and so is every text and
/// blob its columns answered. The statement `ExecuteSQL` hands its hook is
/// the library's, and is not given back by this call.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PrepareSQL`, `CloseSQLDatabase`
pub fn DisposeSQLStatement(base: *SQLiteBase, statement: ?*sqlite.Statement) void {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return;
    _ = _database.runStatement(stmt, c.sqlite3_finalize, .{stmt});
}
