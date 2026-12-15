// SPDX-License-Identifier: MIT
//! sqlite3_stricmp: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// String Comparison.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_stricmp(base: *SQLiteBase, text: [*c]const u8, text2: [*c]const u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -1124.
///
/// INPUTS:
/// - `text`: as SQLite's `sqlite3_stricmp` has it.
/// - `text2`: as SQLite's `sqlite3_stricmp` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/stricmp.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_stricmp`, unchanged: what
/// https://sqlite.org/c3ref/stricmp.html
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
/// `sqlite3_strnicmp`
pub fn sqlite3_stricmp(base: *SQLiteBase, text: [*c]const u8, text2: [*c]const u8) c_int {
    _ = base;
    return api.sqlite3_stricmp(text, text2);
}
