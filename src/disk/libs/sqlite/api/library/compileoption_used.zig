// SPDX-License-Identifier: MIT
//! sqlite3_compileoption_used: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Run-Time Library Compilation Options Diagnostics.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_compileoption_used(base: *SQLiteBase, zOptName: [*c]const u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -224.
///
/// INPUTS:
/// - `zOptName`: as SQLite's `sqlite3_compileoption_used` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/compileoption_used.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_compileoption_used`, unchanged: what
/// https://sqlite.org/c3ref/compileoption_used.html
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
/// `sqlite3_compileoption_get`
pub fn sqlite3_compileoption_used(base: *SQLiteBase, zOptName: [*c]const u8) c_int {
    _ = base;
    return api.sqlite3_compileoption_used(zOptName);
}
