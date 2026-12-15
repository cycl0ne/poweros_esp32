// SPDX-License-Identifier: MIT
//! sqlite3_create_filename: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Create and Destroy VFS Filenames.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_create_filename(base: *SQLiteBase, zDatabase: [*c]const u8, zJournal: [*c]const u8, zWal: [*c]const u8, nParam: c_int, azParam: [*c][*c]const u8) [*c]const u8
/// ```
///
/// SINCE: 1.1. LVO -416.
///
/// INPUTS:
/// - `zDatabase`: as SQLite's `sqlite3_create_filename` has it.
/// - `zJournal`: as SQLite's `sqlite3_create_filename` has it.
/// - `zWal`: as SQLite's `sqlite3_create_filename` has it.
/// - `nParam`: as SQLite's `sqlite3_create_filename` has it.
/// - `azParam`: as SQLite's `sqlite3_create_filename` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/create_filename.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_create_filename`, unchanged: what
/// https://sqlite.org/c3ref/create_filename.html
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
/// `sqlite3_free_filename`
pub fn sqlite3_create_filename(base: *SQLiteBase, zDatabase: [*c]const u8, zJournal: [*c]const u8, zWal: [*c]const u8, nParam: c_int, azParam: [*c][*c]const u8) [*c]const u8 {
    _ = base;
    return api.sqlite3_create_filename(zDatabase, zJournal, zWal, nParam, azParam);
}
