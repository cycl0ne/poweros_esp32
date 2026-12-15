// SPDX-License-Identifier: MIT
//! sqlite3_get_clientdata: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Database Connection Client Data.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_get_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -780.
///
/// INPUTS:
/// - `db`: as SQLite's `sqlite3_get_clientdata` has it.
/// - `text`: as SQLite's `sqlite3_get_clientdata` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/get_clientdata.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_get_clientdata`, unchanged: what
/// https://sqlite.org/c3ref/get_clientdata.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
///
/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_set_clientdata`
pub fn sqlite3_get_clientdata(base: *SQLiteBase, db: ?*sqlite.Database, text: [*c]const u8) ?*anyopaque {
    _ = base;
    return api.sqlite3_get_clientdata(db, text);
}
