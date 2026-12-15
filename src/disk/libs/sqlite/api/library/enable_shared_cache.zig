// SPDX-License-Identifier: MIT
//! sqlite3_enable_shared_cache: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Enable Or Disable Shared Pager Cache.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_enable_shared_cache(base: *SQLiteBase, n: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -940.
///
/// INPUTS:
/// - `n`: as SQLite's `sqlite3_enable_shared_cache` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/enable_shared_cache.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_enable_shared_cache`, unchanged: what
/// https://sqlite.org/c3ref/enable_shared_cache.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// The setting is the library's: it holds for every database opened after
/// it, of every program.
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
pub fn sqlite3_enable_shared_cache(base: *SQLiteBase, n: c_int) c_int {
    _ = base;
    return api.sqlite3_enable_shared_cache(n);
}
