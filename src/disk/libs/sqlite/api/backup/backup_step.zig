// SPDX-License-Identifier: MIT
//! sqlite3_backup_step: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Online Backup API.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_backup_step(base: *SQLiteBase, p: ?*sqlite.Backup, nPage: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1108.
///
/// INPUTS:
/// - `p`: as SQLite's `sqlite3_backup_step` has it.
/// - `nPage`: as SQLite's `sqlite3_backup_step` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/backup_init.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_backup_step`, unchanged: what
/// https://sqlite.org/c3ref/backup_init.html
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
/// `sqlite3_backup_init`, `sqlite3_backup_finish`,
/// `sqlite3_backup_remaining`, `sqlite3_backup_pagecount`
pub fn sqlite3_backup_step(base: *SQLiteBase, p: ?*sqlite.Backup, nPage: c_int) c_int {
    _ = base;
    return api.sqlite3_backup_step(p, nPage);
}
