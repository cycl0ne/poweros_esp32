// SPDX-License-Identifier: MIT
//! sqlite3_bind_text64: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Binding Values To Prepared Statements.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_bind_text64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: [*c]const u8, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void, encoding: u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -532.
///
/// INPUTS:
/// - `statement`: as SQLite's `sqlite3_bind_text64` has it.
/// - `index`: as SQLite's `sqlite3_bind_text64` has it.
/// - `data`: as SQLite's `sqlite3_bind_text64` has it.
/// - `length`: as SQLite's `sqlite3_bind_text64` has it.
/// - `destructor`: as SQLite's `sqlite3_bind_text64` has it.
/// - `encoding`: as SQLite's `sqlite3_bind_text64` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/bind_blob.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_bind_text64`, unchanged: what
/// https://sqlite.org/c3ref/bind_blob.html
/// says of it holds here. It runs on the stack of the statement's database,
/// the database held for the caller meanwhile: a callback it calls runs
/// there too, and may call the library again with the same database.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the statement's database,
///   and where SQLite does - for the file's handler, a lock another
///   database holds on the file while the busy time lasts.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_bind_blob`, `sqlite3_bind_blob64`, `sqlite3_bind_double`,
/// `sqlite3_bind_int`, `sqlite3_bind_int64`, `sqlite3_bind_null`
pub fn sqlite3_bind_text64(base: *SQLiteBase, statement: ?*sqlite.Statement, index: c_int, data: [*c]const u8, length: u64, destructor: ?*const fn (?*anyopaque) callconv(.c) void, encoding: u8) c_int {
    _ = base;
    return _database.runStatement(_database.rawStatement(statement), api.sqlite3_bind_text64, .{ statement, index, data, length, destructor, encoding });
}
