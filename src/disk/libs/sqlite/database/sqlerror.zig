// SPDX-License-Identifier: MIT
//! SQLError: says what a database's last call failed with.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Says what a database's last call failed with.
///
/// SYNOPSIS:
/// ```zig
/// fn SQLError(base: *SQLiteBase, database: ?*sqlite.Database, message: ?*?[*:0]const u8) i32
/// ```
///
/// SINCE: 1.0. LVO -28.
///
/// INPUTS:
/// - `database`: the database.
/// - `message`: set to SQLite's text of the failure, in English; null
///   when that is not wanted.
///
/// RESULT:
/// The code of the database's last call - of `OpenSQLDatabase`'s
/// statements and of the calls with a statement of it - that failed:
/// `SQLITE_OK` after one that did not, `SQLITE_MISUSE` for a null
/// database. The extended code when the database was opened with
/// `SQLITE_OPEN_EXRESCODE`.
///
/// BEHAVIOR:
/// `sqlite3_errcode` and `sqlite3_errmsg`. The text is the database's
/// and stays until its next call; "not an error" with `SQLITE_OK`. A
/// stop asked for by `ExecuteSQL`'s hook is no failure of SQLite's, and
/// is not what this answers.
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
/// `OpenSQLDatabase`, `StepSQL`, `ExecuteSQL`
pub fn SQLError(base: *SQLiteBase, database: ?*sqlite.Database, message: ?*?[*:0]const u8) i32 {
    _ = base;
    const db = _database.dbOf(database) orelse {
        if (message) |out| out.* = c.sqlite3_errstr(c.SQLITE_MISUSE);
        return sqlite.SQLITE_MISUSE;
    };
    return _database.run(db, errorOnStack, .{ db, message });
}

fn errorOnStack(db: *_database.Db, message: ?*?[*:0]const u8) i32 {
    if (message) |out| out.* = c.sqlite3_errmsg(db.handle);
    return c.sqlite3_errcode(db.handle);
}
