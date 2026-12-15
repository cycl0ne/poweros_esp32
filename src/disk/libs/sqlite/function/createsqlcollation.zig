// SPDX-License-Identifier: MIT
//! CreateSQLCollation: makes a collation of the caller's for one database.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");
const _database = @import("../_database.zig");

/// Makes a collation of the caller's for one database.
///
/// SYNOPSIS:
/// ```zig
/// fn CreateSQLCollation(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, hook: ?*utility.Hook) i32
/// ```
///
/// SINCE: 1.1. LVO -180.
///
/// INPUTS:
/// - `database`: the database it is made for.
/// - `name`: its name in SQL (`ORDER BY title COLLATE name`); case is not
///   told apart.
/// - `hook`: called with no object and a `CollationMessage` as its
///   message, to order two texts: it answers below 0, 0 or above 0 - an
///   `isize` in the `usize` - as the first sorts before, with or after the
///   second. Null takes the collation of the name away.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_BUSY` while a statement of the database runs,
/// `SQLITE_MISUSE` for a null database, the text in `SQLError`.
///
/// BEHAVIOR:
/// `sqlite3_create_collation_v2`, UTF-8, the hook its argument. SQLite
/// counts on the order being one: the same two texts always ordered
/// alike, a before b and b before c putting a before c. An index made
/// with a collation reads wrong if the order changes. The hook runs on
/// the database's stack, inside the statement's step.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The hook stays the caller's, and is used until the collation is
/// replaced, taken away or its database closed.
///
/// SEE ALSO:
/// `CreateSQLFunction`
pub fn CreateSQLCollation(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, hook: ?*utility.Hook) i32 {
    _ = base;
    if (database == null) return sqlite.SQLITE_MISUSE;
    const one = hook orelse
        return _database.run(_database.raw(database), api.sqlite3_create_collation_v2, .{ database, name, utf8, null, null, null });
    return _database.run(_database.raw(database), api.sqlite3_create_collation_v2, .{ database, name, utf8, one, &compare, null });
}

/// SQLITE_UTF8.
const utf8: c_int = 1;

fn compare(argument: ?*anyopaque, first_length: c_int, first: ?*const anyopaque, second_length: c_int, second: ?*const anyopaque) callconv(.c) c_int {
    const hook: *utility.Hook = @ptrCast(@alignCast(argument orelse return 0));
    const entry = hook.entry orelse return 0;
    const empty: [*]const u8 = "";
    var message: sqlite.CollationMessage = .{
        .first = if (first) |text| @ptrCast(text) else empty,
        .first_length = first_length,
        .second = if (second) |text| @ptrCast(text) else empty,
        .second_length = second_length,
    };
    const order: isize = @bitCast(entry(hook, null, &message));
    return if (order < 0) -1 else if (order > 0) 1 else 0;
}
