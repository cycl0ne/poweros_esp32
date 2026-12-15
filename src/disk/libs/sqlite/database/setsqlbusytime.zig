// SPDX-License-Identifier: MIT
//! SetSQLBusyTime: sets how long a database waits for a file another one has locked.

const sdk = @import("sdk");
const std = @import("std");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Sets how long a database waits for a file another one has locked.
///
/// SYNOPSIS:
/// ```zig
/// fn SetSQLBusyTime(base: *SQLiteBase, database: ?*sqlite.Database, milliseconds: u32) i32
/// ```
///
/// SINCE: 1.0. LVO -40.
///
/// INPUTS:
/// - `database`: the database.
/// - `milliseconds`: how long; 0 not at all.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_MISUSE` for a null database.
///
/// BEHAVIOR:
/// `sqlite3_busy_timeout`. A statement that finds the file locked by
/// another database - in another program, or in this one - tries again,
/// sleeping between the tries, until the time has run out, and only
/// then answers `SQLITE_BUSY`. 0, the default, answers it at once.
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
/// `StepSQL`, `ExecuteSQL`
pub fn SetSQLBusyTime(base: *SQLiteBase, database: ?*sqlite.Database, milliseconds: u32) i32 {
    _ = base;
    const db = _database.dbOf(database) orelse return sqlite.SQLITE_MISUSE;
    const capped: c_int = @intCast(@min(milliseconds, std.math.maxInt(c_int)));
    return _database.run(db, busyOnStack, .{ db, capped });
}

fn busyOnStack(db: *_database.Db, milliseconds: c_int) i32 {
    return c.sqlite3_busy_timeout(db.handle, milliseconds);
}
