// SPDX-License-Identifier: MIT
//! GetSQLiteVersion: answers the version of SQLite in the library.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Answers the version of SQLite in the library.
///
/// SYNOPSIS:
/// ```zig
/// fn GetSQLiteVersion(base: *SQLiteBase) [*:0]const u8
/// ```
///
/// SINCE: 1.0. LVO -124.
///
/// INPUTS:
/// None.
///
/// RESULT:
/// SQLite's version, "3.49.1" for instance.
///
/// BEHAVIOR:
/// `sqlite3_libversion`. The library's own version is its `Version`;
/// this is the version of SQLite inside it, which says what SQL and
/// which file formats it knows.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: not from an interrupt.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The library's text, for as long as the library is open.
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenSQLDatabase`
pub fn GetSQLiteVersion(base: *SQLiteBase) [*:0]const u8 {
    _ = base;
    return c.sqlite3_libversion();
}
