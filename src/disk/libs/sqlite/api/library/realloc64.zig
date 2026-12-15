// SPDX-License-Identifier: MIT
//! sqlite3_realloc64: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Memory Allocation Subsystem.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_realloc64(base: *SQLiteBase, data: ?*anyopaque, number: u64) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -328.
///
/// INPUTS:
/// - `data`: as SQLite's `sqlite3_realloc64` has it.
/// - `number`: as SQLite's `sqlite3_realloc64` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/malloc.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_realloc64`, unchanged: what
/// https://sqlite.org/c3ref/malloc.html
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
/// `sqlite3_malloc`, `sqlite3_malloc64`, `sqlite3_realloc`, `sqlite3_free`,
/// `sqlite3_msize`
pub fn sqlite3_realloc64(base: *SQLiteBase, data: ?*anyopaque, number: u64) ?*anyopaque {
    _ = base;
    return api.sqlite3_realloc64(data, number);
}
