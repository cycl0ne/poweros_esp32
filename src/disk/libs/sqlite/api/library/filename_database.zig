// SPDX-License-Identifier: MIT
//! sqlite3_filename_database: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Translate filenames.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_filename_database(base: *SQLiteBase, filename: [*c]const u8) [*c]const u8
/// ```
///
/// SINCE: 1.1. LVO -400.
///
/// INPUTS:
/// - `filename`: as SQLite's `sqlite3_filename_database` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/filename_database.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_filename_database`, unchanged: what
/// https://sqlite.org/c3ref/filename_database.html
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
/// `sqlite3_filename_journal`, `sqlite3_filename_wal`
pub fn sqlite3_filename_database(base: *SQLiteBase, filename: [*c]const u8) [*c]const u8 {
    _ = base;
    return api.sqlite3_filename_database(filename);
}
