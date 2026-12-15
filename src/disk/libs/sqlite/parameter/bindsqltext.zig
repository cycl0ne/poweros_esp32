// SPDX-License-Identifier: MIT
//! BindSQLText: gives a parameter text.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Gives a parameter text.
///
/// SYNOPSIS:
/// ```zig
/// fn BindSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, text: [*]const u8, length: i32) i32
/// ```
///
/// SINCE: 1.0. LVO -72.
///
/// INPUTS:
/// - `statement`: the statement.
/// - `index`: the parameter's number, from 1: a `?` the next number,
///   `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
/// - `text`: UTF-8.
/// - `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
///   text that ends at its NUL.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
/// parameter of; `SQLITE_MISUSE` for a null statement, or one in the
/// middle of its rows - reset it first.
/// `SQLITE_NOMEM` without memory for the copy; `SQLITE_TOOBIG` for text
/// longer than SQLite takes (1 000 000 000 bytes).
///
/// BEHAVIOR:
/// `sqlite3_bind_text` with `SQLITE_TRANSIENT`: the text is copied
/// before the call answers. A NUL inside the first `length` bytes is
/// kept, and is part of the value.
///
/// CONTEXT:
/// - Waits: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The text stays the caller's, and may go once the call answers.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BindSQLBlob`, `GetSQLText`
pub fn BindSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, text: [*]const u8, length: i32) i32 {
    _ = base;
    const stmt = _database.rawStatement(statement) orelse return sqlite.SQLITE_MISUSE;
    return _database.runStatement(stmt, c.sqlite3_bind_text, .{ stmt, index, text, length, c.SQLITE_TRANSIENT });
}
