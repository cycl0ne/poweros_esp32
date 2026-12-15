// SPDX-License-Identifier: MIT
//! sqlite3_randomness: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Pseudo-Random Number Generator.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_randomness(base: *SQLiteBase, N: c_int, P: ?*anyopaque) void
/// ```
///
/// SINCE: 1.1. LVO -348.
///
/// INPUTS:
/// - `N`: as SQLite's `sqlite3_randomness` has it.
/// - `P`: as SQLite's `sqlite3_randomness` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_randomness`, unchanged: what
/// https://sqlite.org/c3ref/randomness.html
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
pub fn sqlite3_randomness(base: *SQLiteBase, N: c_int, P: ?*anyopaque) void {
    _ = base;
    return api.sqlite3_randomness(N, P);
}
