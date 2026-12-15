// SPDX-License-Identifier: MIT
//! sqlite3_open_v2: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Opening A New Database Connection.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_open_v2(base: *SQLiteBase, filename: [*c]const u8, ppDb: [*c]?*sqlite.Database, flags: c_int, zVfs: [*c]const u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -380.
///
/// INPUTS:
/// - `filename`: as SQLite's `sqlite3_open_v2` has it.
/// - `ppDb`: as SQLite's `sqlite3_open_v2` has it.
/// - `flags`: as SQLite's `sqlite3_open_v2` has it.
/// - `zVfs`: as SQLite's `sqlite3_open_v2` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/open.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_open_v2`, unchanged: what
/// https://sqlite.org/c3ref/open.html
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
/// `sqlite3_open`, `sqlite3_open16`
pub fn sqlite3_open_v2(base: *SQLiteBase, filename: [*c]const u8, ppDb: [*c]?*sqlite.Database, flags: c_int, zVfs: [*c]const u8) c_int {
    _ = base;
    if (ppDb == null) return sqlite.SQLITE_MISUSE;
    return _database.open(@ptrCast(ppDb), api.sqlite3_open_v2, .{ filename, ppDb, flags, zVfs });
}
