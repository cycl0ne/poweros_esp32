// SPDX-License-Identifier: MIT
//! CreateSQLFunction: makes an SQL function of the caller's for one database.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const api = @import("../_api.zig");
const _database = @import("../_database.zig");

/// Makes an SQL function of the caller's for one database.
///
/// SYNOPSIS:
/// ```zig
/// fn CreateSQLFunction(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, arguments: i32, flags: u32, hook: ?*utility.Hook) i32
/// ```
///
/// SINCE: 1.1. LVO -128.
///
/// INPUTS:
/// - `database`: the database it is made for.
/// - `name`: its name in SQL, at most 255 bytes of UTF-8; case is not
///   told apart.
/// - `arguments`: how many it takes, up to 127; -1 for any number.
/// - `flags`: `SQL_AGGREGATE` for an aggregate, which `sum` and `count`
///   are, and any of `SQLITE_DETERMINISTIC`, `SQLITE_DIRECTONLY`,
///   `SQLITE_INNOCUOUS`; other bits are passed over.
/// - `hook`: called with a `Context` as its object and a
///   `FunctionMessage` as its message: `SQL_CALL` once for each call of a
///   function, `SQL_STEP` for each row of an aggregate's group and
///   `SQL_FINAL` at its end. It sets the answer with the `SetSQLResult...`
///   calls and reads the arguments with the `GetSQLValue...` calls; what it
///   answers is not read. Null takes a function of the name and number of
///   arguments away.
///
/// RESULT:
/// `SQLITE_OK`; `SQLITE_BUSY` while a statement of the database runs,
/// `SQLITE_MISUSE` for a null database, a name too long or a number of
/// arguments out of range, the text in `SQLError`.
///
/// BEHAVIOR:
/// `sqlite3_create_function_v2`, UTF-8, the hook its user data. One
/// name may have a function for each number of arguments; one made again
/// with the same name and number replaces the one there. The hook runs on
/// the database's stack, inside the statement's step, and may call the
/// library again with the same database.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The hook stays the caller's, and is used until the function is
/// replaced, taken away or its database closed.
///
/// EXAMPLES:
/// ```zig
/// fn half(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
///     const sl: *SQLiteBase = @ptrCast(@alignCast(hook.data.?));
///     const call: *sqlite.FunctionMessage = @ptrCast(@alignCast(message.?));
///     sl.SetSQLResultNumber(@ptrCast(object), sl.GetSQLValueNumber(call.values[0]) / 2);
///     return 0;
/// }
/// var hook: utility.Hook = .{ .entry = &half, .data = sl };
/// _ = sl.CreateSQLFunction(db, "half", 1, sqlite.SQLITE_DETERMINISTIC, &hook);
/// ```
///
/// SEE ALSO:
/// `GetSQLValueInteger`, `SetSQLResultInteger`, `GetSQLAggregate`,
/// `CreateSQLCollation`
pub fn CreateSQLFunction(base: *SQLiteBase, database: ?*sqlite.Database, name: [*:0]const u8, arguments: i32, flags: u32, hook: ?*utility.Hook) i32 {
    _ = base;
    if (database == null) return sqlite.SQLITE_MISUSE;
    const kept = flags & (sqlite.SQLITE_DETERMINISTIC | sqlite.SQLITE_DIRECTONLY | sqlite.SQLITE_INNOCUOUS);
    const representation: c_int = @intCast(utf8 | kept);
    const one = hook orelse
        return _database.run(_database.raw(database), api.sqlite3_create_function_v2, .{ database, name, arguments, representation, null, null, null, null, null });
    if (flags & sqlite.SQL_AGGREGATE != 0)
        return _database.run(_database.raw(database), api.sqlite3_create_function_v2, .{ database, name, arguments, representation, one, null, &step, &final, null });
    return _database.run(_database.raw(database), api.sqlite3_create_function_v2, .{ database, name, arguments, representation, one, &call, null, null, null });
}

/// SQLITE_UTF8.
const utf8: u32 = 1;

fn call(context: ?*sqlite.Context, count: c_int, values: [*c]?*sqlite.Value) callconv(.c) void {
    deliver(context, sqlite.SQL_CALL, count, values);
}

fn step(context: ?*sqlite.Context, count: c_int, values: [*c]?*sqlite.Value) callconv(.c) void {
    deliver(context, sqlite.SQL_STEP, count, values);
}

fn final(context: ?*sqlite.Context) callconv(.c) void {
    deliver(context, sqlite.SQL_FINAL, 0, @ptrCast(@constCast(&none)));
}

const none = [1]?*sqlite.Value{null};

/// The hook that is the function's user data, called with the phase and
/// the arguments.
fn deliver(context: ?*sqlite.Context, phase: u32, count: c_int, values: [*c]?*sqlite.Value) void {
    const hook: *utility.Hook = @ptrCast(@alignCast(api.sqlite3_user_data(context) orelse return));
    var message: sqlite.FunctionMessage = .{ .phase = phase, .count = count, .values = @ptrCast(values) };
    const entry = hook.entry orelse return;
    _ = entry(hook, context, &message);
}
