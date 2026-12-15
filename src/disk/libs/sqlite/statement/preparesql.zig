// SPDX-License-Identifier: MIT
//! PrepareSQL: compiles the first SQL statement of a text.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Compiles the first SQL statement of a text.
///
/// SYNOPSIS:
/// ```zig
/// fn PrepareSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*]const u8, length: i32, statement: *?*sqlite.Statement, rest: ?*?[*]const u8) i32
/// ```
///
/// SINCE: 1.0. LVO -44.
///
/// INPUTS:
/// - `database`: the database it is compiled for.
/// - `text`: SQL, UTF-8.
/// - `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
///   text that ends at its NUL. A NUL ends the text in any case.
/// - `statement`: set to the statement, or to null.
/// - `rest`: set past the end of the statement compiled, where the next
///   one in the text begins; null when that is not wanted.
///
/// RESULT:
/// `SQLITE_OK`, the statement in `statement` - null there when the
/// text holds none, only blanks or comments. Otherwise SQLite's code,
/// `statement` null: `SQLITE_ERROR` for SQL that is wrong, with its text
/// in `SQLError`; `SQLITE_MISUSE` for a null database.
///
/// BEHAVIOR:
/// `sqlite3_prepare_v2`. The tables and columns are looked up in the
/// database's schema, which is read for the first time here if it has not
/// been. The statement is compiled again of itself when the schema
/// changes before it runs. Nesting is as deep as SQLite allows it - an
/// expression 1000 deep -, on the database's own stack, whatever is left
/// of the caller's.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database, and
///   for the file's handler.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do; a Process for a name relative to its
///   current directory.
///
/// OWNERSHIP:
/// The statement is the caller's, given back with `DisposeSQLStatement`,
/// or with its database by `CloseSQLDatabase`. The text stays the
/// caller's: the statement keeps a copy.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StepSQL`, `DisposeSQLStatement`, `ExecuteSQL`
pub fn PrepareSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*]const u8, length: i32, statement: *?*sqlite.Statement, rest: ?*?[*]const u8) i32 {
    _ = base;
    statement.* = null;
    const db = _database.dbOf(database) orelse return sqlite.SQLITE_MISUSE;
    return _database.run(db, prepareOnStack, .{ db, text, length, statement, rest });
}

fn prepareOnStack(db: *_database.Db, text: [*]const u8, length: i32, statement: *?*sqlite.Statement, rest: ?*?[*]const u8) i32 {
    var handle: ?*c.sqlite3_stmt = null;
    const answer = c.sqlite3_prepare_v2(db.handle, text, length, &handle, rest);
    if (answer != c.SQLITE_OK) return answer;
    const made = handle orelse return c.SQLITE_OK;
    const stmt = _database.adopt(db, made) orelse return c.SQLITE_NOMEM;
    statement.* = _database.statementOf(stmt);
    return c.SQLITE_OK;
}
