// SPDX-License-Identifier: MIT
//! CountSQLParameters: answers the largest number of a statement's parameters.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers the largest number of a statement's parameters.
///
/// SYNOPSIS:
/// ```zig
/// fn CountSQLParameters(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
/// ```
///
/// SINCE: 1.0. LVO -88.
///
/// INPUTS:
/// - `statement`: the statement.
///
/// RESULT:
/// The highest parameter number; 0 for a statement without parameters
/// and for a null statement.
///
/// BEHAVIOR:
/// `sqlite3_bind_parameter_count`. With `?NNN` in the text numbers may
/// be left out: `?3` alone makes 3.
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
/// `FindSQLParameter`
pub fn CountSQLParameters(base: *SQLiteBase, statement: ?*sqlite.Statement) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return 0;
    return _database.runStatement(stmt, c.sqlite3_bind_parameter_count, .{stmt});
}
