// SPDX-License-Identifier: MIT
//! sqlite3_serialize: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Serialize a database.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_serialize(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8, piSize: [*c]i64, mFlags: c_uint) [*c]u8
/// ```
///
/// SINCE: 1.1. LVO -1196.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_serialize` has it.
/// - `zSchema`: as SQLite's `sqlite3_serialize` has it.
/// - `piSize`: as SQLite's `sqlite3_serialize` has it.
/// - `mFlags`: as SQLite's `sqlite3_serialize` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/serialize.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_serialize`, unchanged: what
/// https://sqlite.org/c3ref/serialize.html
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
pub fn sqlite3_serialize(base: *SQLiteBase, db: ?*sqlite.Database, zSchema: [*c]const u8, piSize: [*c]i64, mFlags: c_uint) [*c]u8 {
    _ = base;
    return _database.run(_database.raw(db), api.sqlite3_serialize, .{ db, zSchema, piSize, mFlags });
}
