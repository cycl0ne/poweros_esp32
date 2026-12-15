// SPDX-License-Identifier: MIT
//! sqlite3_set_clientdata: SQLite's own, under its name (1.1).

const std = @import("std");
const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Database Connection Client Data.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_set_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int
/// ```
///
/// SINCE: 1.1. LVO -784.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_set_clientdata` has it.
/// - `text`: as SQLite's `sqlite3_set_clientdata` has it.
/// - `data`: as SQLite's `sqlite3_set_clientdata` has it.
/// - `destructor`: as SQLite's `sqlite3_set_clientdata` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/get_clientdata.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_set_clientdata`, unchanged: what
/// https://sqlite.org/c3ref/get_clientdata.html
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
/// `sqlite3_get_clientdata`
pub fn sqlite3_set_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8, data: ?*anyopaque, destructor: ?*const fn (?*anyopaque) callconv(.c) void) c_int {
    _ = base;
    // The library's own name is the library's: a caller may not take it.
    if (text != null and std.mem.orderZ(u8, @ptrCast(text), _database.key) == .eq) return sqlite.SQLITE_MISUSE;
    return api.sqlite3_set_clientdata(db, text, data, destructor);
}
