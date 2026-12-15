// SPDX-License-Identifier: MIT
//! sqlite3_create_window_function: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Create Or Redefine SQL Functions.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_create_window_function(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void, xValue: ?*const fn (?*sqlite.Context) callconv(.c) void, xInverse: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int
/// ```
///
/// SINCE: 1.1. LVO -656.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_create_window_function` has it.
/// - `zFunctionName`: as SQLite's `sqlite3_create_window_function` has it.
/// - `nArg`: as SQLite's `sqlite3_create_window_function` has it.
/// - `eTextRep`: as SQLite's `sqlite3_create_window_function` has it.
/// - `pApp`: as SQLite's `sqlite3_create_window_function` has it.
/// - `xStep`: as SQLite's `sqlite3_create_window_function` has it.
/// - `xFinal`: as SQLite's `sqlite3_create_window_function` has it.
/// - `xValue`: as SQLite's `sqlite3_create_window_function` has it.
/// - `xInverse`: as SQLite's `sqlite3_create_window_function` has it.
/// - `xDestroy`: as SQLite's `sqlite3_create_window_function` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/create_function.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_create_window_function`, unchanged: what
/// https://sqlite.org/c3ref/create_function.html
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
/// `sqlite3_create_function`, `sqlite3_create_function16`,
/// `sqlite3_create_function_v2`
pub fn sqlite3_create_window_function(base: *SQLiteBase, db: ?*sqlite.Database, zFunctionName: [*c]const u8, nArg: c_int, eTextRep: c_int, pApp: ?*anyopaque, xStep: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xFinal: ?*const fn (?*sqlite.Context) callconv(.c) void, xValue: ?*const fn (?*sqlite.Context) callconv(.c) void, xInverse: ?*const fn (?*sqlite.Context, c_int, [*c]?*sqlite.Value) callconv(.c) void, xDestroy: ?*const fn (?*anyopaque) callconv(.c) void) c_int {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_create_window_function, .{ db, zFunctionName, nArg, eTextRep, pApp, xStep, xFinal, xValue, xInverse, xDestroy });
}
