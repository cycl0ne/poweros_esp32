// SPDX-License-Identifier: MIT
//! sqlite3_sleep: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Suspend Execution For A Short Time.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_sleep(base: *SQLiteBase, n: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -892.
///
/// INPUTS:
/// - `n`: as SQLite's `sqlite3_sleep` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/sleep.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_sleep`, unchanged: what
/// https://sqlite.org/c3ref/sleep.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// dos's `Delay`: in ticks of 20 milliseconds, rounded up.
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
pub fn sqlite3_sleep(base: *SQLiteBase, n: c_int) c_int {
    _ = base;
    return api.sqlite3_sleep(n);
}
