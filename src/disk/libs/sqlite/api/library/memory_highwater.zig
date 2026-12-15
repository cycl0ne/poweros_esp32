// SPDX-License-Identifier: MIT
//! sqlite3_memory_highwater: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Memory Allocator Statistics.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_memory_highwater(base: *SQLiteBase, resetFlag: c_int) i64
/// ```
///
/// SINCE: 1.1. LVO -344.
///
/// INPUTS:
/// - `resetFlag`: as SQLite's `sqlite3_memory_highwater` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/memory_used.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_memory_highwater`, unchanged: what
/// https://sqlite.org/c3ref/memory_used.html
/// says of it holds here. It runs where the caller is, on the caller's
/// stack, and takes no database's semaphore.
/// The memory of every database of every program.
///
/// CONTEXT:
/// - Waits: only where SQLite does: for one of its mutexes, held as
///   briefly as SQLite holds them.
/// - Interrupts: not from an interrupt.
/// - Locks: none of the library's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqlite3_memory_used`
pub fn sqlite3_memory_highwater(base: *SQLiteBase, resetFlag: c_int) i64 {
    _ = base;
    return api.sqlite3_memory_highwater(resetFlag);
}
