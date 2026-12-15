// SPDX-License-Identifier: MIT
//! sqlite3_release_memory: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Attempt To Free Heap Memory.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_release_memory(base: *SQLiteBase, n: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -944.
///
/// INPUTS:
/// - `n`: as SQLite's `sqlite3_release_memory` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/release_memory.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_release_memory`, unchanged: what
/// https://sqlite.org/c3ref/release_memory.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// Memory of every database of every program may be given back.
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
pub fn sqlite3_release_memory(base: *SQLiteBase, n: c_int) c_int {
    _ = base;
    return api.sqlite3_release_memory(n);
}
