// SPDX-License-Identifier: MIT
//! FindSQLParameter: answers the number of a parameter by its name.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers the number of a parameter by its name.
///
/// SYNOPSIS:
/// ```zig
/// fn FindSQLParameter(base: *SQLiteBase, statement: ?*sqlite.Statement, name: [*:0]const u8) i32
/// ```
///
/// SINCE: 1.0. LVO -84.
///
/// INPUTS:
/// - `statement`: the statement.
/// - `name`: the name as the text has it, its first character with it:
///   `":title"`, `"@title"`, `"$title"`, `"?7"`.
///
/// RESULT:
/// The parameter's number, from 1; 0 when the statement has no
/// parameter of that name, and for a null statement.
///
/// BEHAVIOR:
/// `sqlite3_bind_parameter_index`. The name is compared byte for
/// byte.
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
/// `CountSQLParameters`, `BindSQLText`
pub fn FindSQLParameter(base: *SQLiteBase, statement: ?*sqlite.Statement, name: [*:0]const u8) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return 0;
    return _database.runStatement(stmt, c.sqlite3_bind_parameter_index, .{ stmt, name });
}
