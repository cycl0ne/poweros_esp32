// SPDX-License-Identifier: MIT
//! sqlite3_soft_heap_limit: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Deprecated Soft Heap Limit Interface.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_soft_heap_limit(base: *SQLiteBase, N: c_int) void
/// ```
///
/// SINCE: 1.1. LVO -960.
///
/// INPUTS:
/// - `N`: as SQLite's `sqlite3_soft_heap_limit` has it.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_soft_heap_limit`, unchanged: what
/// https://sqlite.org/c3ref/soft_heap_limit.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// The limit is the library's: it holds for every database of every program.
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
pub fn sqlite3_soft_heap_limit(base: *SQLiteBase, N: c_int) void {
    _ = base;
    return api.sqlite3_soft_heap_limit(N);
}
