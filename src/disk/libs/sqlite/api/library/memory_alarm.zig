// SPDX-License-Identifier: MIT
//! sqlite3_memory_alarm: SQLite's own, under its name (1.1).

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../../sqlite_base.zig").SQLiteBase;
const api = @import("../../_api.zig");

/// Deprecated Functions.
///
/// SYNOPSIS:
/// ```zig
/// fn sqlite3_memory_alarm(base: *SQLiteBase, callback: ?*const fn (?*anyopaque, i64, c_int) callconv(.c) void, data: ?*anyopaque, number: i64) c_int
/// ```
///
/// SINCE: 1.1. LVO -680.
///
/// INPUTS:
/// - `callback`: as SQLite's `sqlite3_memory_alarm` has it.
/// - `data`: as SQLite's `sqlite3_memory_alarm` has it.
/// - `number`: as SQLite's `sqlite3_memory_alarm` has it.
///
/// RESULT:
/// SQLite's, as https://sqlite.org/c3ref/aggregate_count.html says.
///
/// BEHAVIOR:
/// SQLite's `sqlite3_memory_alarm`, unchanged: what
/// https://sqlite.org/c3ref/aggregate_count.html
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
/// `sqlite3_aggregate_count`, `sqlite3_expired`,
/// `sqlite3_transfer_bindings`, `sqlite3_global_recover`,
/// `sqlite3_thread_cleanup`
pub fn sqlite3_memory_alarm(base: *SQLiteBase, callback: ?*const fn (?*anyopaque, i64, c_int) callconv(.c) void, data: ?*anyopaque, number: i64) c_int {
    _ = base;
    return api.sqlite3_memory_alarm(callback, data, number);
}
