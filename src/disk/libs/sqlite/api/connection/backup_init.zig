// SPDX-License-Identifier: MIT
//! sqlite3_backup_init: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");
const _database = @import("../../_database.zig");

/// Online Backup API.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_backup_init(base: *SQLiteBase, pDest: ?*sqlite.Database, zDestName: [*c]const u8, pSource: ?*sqlite.Database, zSourceName: [*c]const u8) ?*sqlite.Backup
/// ```
///
/// SINCE: 1.1. LVO -1104.
///
/// INPUTS:
/// - `pDest`: as SQLite's `sqlite3_backup_init` has it.
/// - `zDestName`: as SQLite's `sqlite3_backup_init` has it.
/// - `pSource`: as SQLite's `sqlite3_backup_init` has it.
/// - `zSourceName`: as SQLite's `sqlite3_backup_init` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/backup_init.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_backup_init`, unchanged: what
/// https://sqlite.org/c3ref/backup_init.html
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
/// `sqlite3_backup_step`, `sqlite3_backup_finish`,
/// `sqlite3_backup_remaining`, `sqlite3_backup_pagecount`
pub fn sqlite3_backup_init(base: *SQLiteBase, pDest: ?*sqlite.Database, zDestName: [*c]const u8, pSource: ?*sqlite.Database, zSourceName: [*c]const u8) ?*sqlite.Backup {
    _ = base;
    return _database.run(_database.raw(pDest), api.sqlite3_backup_init, .{ pDest, zDestName, pSource, zSourceName });
}
