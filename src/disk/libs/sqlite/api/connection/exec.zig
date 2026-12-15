// SPDX-License-Identifier: MIT
//! sqlite3_exec: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// One-Step Query Execution Interface.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_exec(base: *SQLiteBase, db: ?*sqlite.Database, sql: [*c]const u8, callback: ?*const fn (?*anyopaque, c_int, [*c][*c]u8, [*c][*c]u8) callconv(.c) c_int, data: ?*anyopaque, errmsg: [*c][*c]u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -244.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_exec` has it.
/// - `sql`: as SQLite's `sqlite3_exec` has it.
/// - `callback`: as SQLite's `sqlite3_exec` has it.
/// - `data`: as SQLite's `sqlite3_exec` has it.
/// - `errmsg`: as SQLite's `sqlite3_exec` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/exec.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_exec`, unchanged: what
/// https://sqlite.org/c3ref/exec.html
/// says of it holds here. It runs on the database's own stack, the database
/// held for the caller meanwhile: a callback it calls runs there too, and
/// may call the library again with the same database.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database, and
///   where SQLite does - for the file's handler, a lock another database
///   holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do; a Process for a name relative to its
///   current directory.
///
/// SEE ALSO:
/// https://sqlite.org/c3ref/funclist.html
pub fn sqlite3_exec(base: *SQLiteBase, db: ?*sqlite.Database, sql: [*c]const u8, callback: ?*const fn (?*anyopaque, c_int, [*c][*c]u8, [*c][*c]u8) callconv(.c) c_int, data: ?*anyopaque, errmsg: [*c][*c]u8) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_exec, .{ db, sql, callback, data, errmsg });
}
