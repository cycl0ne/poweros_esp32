// SPDX-License-Identifier: MIT
//! sqlite3_hard_heap_limit64: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Impose A Limit On Heap Size.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_hard_heap_limit64(base: *SQLiteBase, N: i64) i64
/// ```
///
/// SINCE: 1.1. LVO -956.
///
/// INPUTS:
/// - `N`: as SQLite's `sqlite3_hard_heap_limit64` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/soft_heap_limit64.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_hard_heap_limit64`, unchanged: what
/// https://sqlite.org/c3ref/soft_heap_limit64.html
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
/// `sqlite3_soft_heap_limit64`
pub fn sqlite3_hard_heap_limit64(base: *SQLiteBase, N: i64) i64 {
    _ = base;
    return api.sqlite3_hard_heap_limit64(N);
}
