// SPDX-License-Identifier: MIT
//! BackupSQLDatabase: copies one database whole into another.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");
const _database = @import("../_database.zig");

/// Copies one database whole into another.
///
/// SYNOPSIS:
/// ```zig
/// fn BackupSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database, name: ?[*:0]const u8, source: ?*sqlite.Database, source_name: ?[*:0]const u8) i32
/// ```
///
/// SINCE: 1.1. LVO -184.
///
/// INPUTS:
/// - `database`: the database copied into.
/// - `name`: which of its schemas: "main", "temp" or one attached; null
///   for "main".
/// - `source`: the database copied from; not `database`.
/// - `source_name`: which of its schemas; null for "main".
///
/// RESULT:
/// `SQLITE_OK` when the copy is whole. `SQLITE_BUSY` or `SQLITE_LOCKED`
/// when a lock kept it out - `database`'s busy time, or `source`'s, ran
/// out -, `SQLITE_READONLY` when the destination cannot be written,
/// another failure as SQLite says it, the text in `SQLError` of
/// `database`; `SQLITE_MISUSE` for a null database.
///
/// BEHAVIOR:
/// `sqlite3_backup_init`, `sqlite3_backup_step` of every page, and
/// `sqlite3_backup_finish`: the destination is what the source was, page
/// for page, its own content gone, in one transaction of the
/// destination's. A copy that fails leaves the destination as it was. A
/// database in memory saved to a file, and one read from a file into
/// memory, are this call.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `OpenSQLDatabase`; `sqlite3_backup_step` for a copy in steps
pub fn BackupSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database, name: ?[*:0]const u8, source: ?*sqlite.Database, source_name: ?[*:0]const u8) i32 {
    _ = base;
    const into = database orelse return sqlite.SQLITE_MISUSE;
    const from = source orelse return sqlite.SQLITE_MISUSE;
    return _database.run(_database.raw(into), copyOnStack, .{ into, name orelse "main", from, source_name orelse "main" });
}

fn copyOnStack(into: *sqlite.Database, name: [*:0]const u8, from: *sqlite.Database, source_name: [*:0]const u8) i32 {
    const backup = api.sqlite3_backup_init(into, name, from, source_name) orelse return api.sqlite3_errcode(into);
    const stepped = api.sqlite3_backup_step(backup, -1);
    const finished = api.sqlite3_backup_finish(backup);
    return if (stepped == sqlite.SQLITE_DONE) finished else stepped;
}
