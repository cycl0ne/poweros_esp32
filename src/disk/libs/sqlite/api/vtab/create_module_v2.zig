// SPDX-License-Identifier: MIT
//! sqlite3_create_module_v2: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Register A Virtual Table Implementation.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_create_module_v2(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, p: ?*const anyopaque, pClientData: ?*anyopaque, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int
/// ```
///
/// SINCE: 1.1. LVO -972.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_create_module_v2` has it.
/// - `zName`: as SQLite's `sqlite3_create_module_v2` has it.
/// - `p`: as SQLite's `sqlite3_create_module_v2` has it.
/// - `pClientData`: as SQLite's `sqlite3_create_module_v2` has it.
/// - `xDestroy`: as SQLite's `sqlite3_create_module_v2` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/create_module.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_create_module_v2`, unchanged: what
/// https://sqlite.org/c3ref/create_module.html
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
/// `sqlite3_create_module`
pub fn sqlite3_create_module_v2(base: *SQLiteBase, db: ?*sqlite.Database, zName: [*c]const u8, p: ?*const anyopaque, pClientData: ?*anyopaque, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_create_module_v2, .{ db, zName, p, pClientData, xDestroy });
}
