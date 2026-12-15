// SPDX-License-Identifier: MIT
//! sqlite3_database_file_object: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Database File Corresponding To A Journal.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_database_file_object(base: *SQLiteBase, text: [*c]const u8) ?*sqlite.File
/// ```
///
/// SINCE: 1.1. LVO -412.
///
/// INPUTS:
/// - `text`: as SQLite's `sqlite3_database_file_object` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/database_file_object.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_database_file_object`, unchanged: what
/// https://sqlite.org/c3ref/database_file_object.html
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
/// https://sqlite.org/c3ref/funclist.html
pub fn sqlite3_database_file_object(base: *SQLiteBase, text: [*c]const u8) ?*sqlite.File {
    _ = base;
    return api.sqlite3_database_file_object(text);
}
