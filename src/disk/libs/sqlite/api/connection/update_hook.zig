// SPDX-License-Identifier: MIT
//! sqlite3_update_hook: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Data Change Notification Callbacks.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_update_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, c_int, [*c]const u8, [*c]const u8, i64) callconv(.c) void, data: ?*anyopaque) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -936.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_update_hook` has it.
/// - `callback`: as SQLite's `sqlite3_update_hook` has it.
/// - `data`: as SQLite's `sqlite3_update_hook` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/update_hook.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_update_hook`, unchanged: what
/// https://sqlite.org/c3ref/update_hook.html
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
pub fn sqlite3_update_hook(base: *SQLiteBase, db: ?*sqlite.Database, callback: ?*const fn (?*anyopaque, c_int, [*c]const u8, [*c]const u8, i64) callconv(.c) void, data: ?*anyopaque) ?*anyopaque {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_update_hook, .{ db, callback, data });
}
