// SPDX-License-Identifier: MIT
//! What the library keeps beside a database, and how a call goes into
//! SQLite with one.
//!
//! **The handles are SQLite's own.** A `sqlite.Database` is SQLite's
//! `sqlite3`, a `sqlite.Statement` its `sqlite3_stmt`: the calls named
//! after SQLite's (`sqlite3_prepare_v2`) and the library's own
//! (`PrepareSQL`) take the same handles, and a handle SQLite gives a
//! callback - `sqlite3_context_db_handle`, `sqlite3_db_handle` - is one
//! the library knows.
//!
//! **Beside each database** (`Db`) is a semaphore and a stack of its own,
//! found from the handle by SQLite's client data under the name `key`.
//! Every call that goes into SQLite with a database, or with one of its
//! statements, holds the semaphore - a second task waits for the first,
//! and the task that holds it may call again, from a callback - and runs
//! on the stack (exec's `StackRun`): a library's call runs on its
//! caller's task, whose stack may be small, and SQLite's parser and the
//! walkers of its trees recurse as deep as a statement nests. A call made
//! on the stack already, from a callback, runs where it is.
//!
//! **When SQLite closes the connection** - at `sqlite3_close`, or later
//! for `sqlite3_close_v2`'s, when its last statement is finalized - it
//! calls `forget`, on the database's own stack. The block cannot go
//! then; it is marked, and the outermost call on it gives it back once
//! it is off the stack.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const sqlite = sdk.sqlite;
const c = @import("_c.zig");
const _base = @import("sqlite_base.zig");

/// The stack each database's calls run on. SQLite allows an expression
/// nested 1000 deep (SQLITE_MAX_EXPR_DEPTH), each level a few hundred
/// bytes of its parser's frames: one 990 deep took 415 KB on each of the
/// three machines, an ordinary statement some 10 KB.
pub const stack_size = 1024 * 1024;

/// The name of the library's client data on each connection; a caller's
/// `sqlite3_set_clientdata` may not use it.
pub const key: [*:0]const u8 = "sqlite.library";

pub const Db = struct {
    lock: exec.SignalSemaphore = .{},
    stack: [*]u8,
    /// How many calls are on the stack: the outermost gives the block back
    /// when the connection is gone.
    depth: u32 = 0,
    /// The connection is closed; the block goes when `depth` is 0.
    gone: bool = false,
};

/// SQLite's connection behind a handle.
pub fn raw(database: ?*sqlite.Database) ?*c.sqlite3 {
    return @ptrCast(database);
}

/// SQLite's statement behind a handle.
pub fn rawStatement(statement: ?*sqlite.Statement) ?*c.sqlite3_stmt {
    return @ptrCast(statement);
}

/// The library's block of a connection; null for null, and for one the
/// library did not open.
pub fn find(handle: ?*c.sqlite3) ?*Db {
    return @ptrCast(@alignCast(c.sqlite3_get_clientdata(handle orelse return null, key)));
}

/// The library's block of the connection a statement is of.
pub fn findOfStatement(statement: ?*c.sqlite3_stmt) ?*Db {
    return find(c.sqlite3_db_handle(statement orelse return null));
}

/// A database's block and its stack, without a connection yet; null
/// without the memory.
pub fn make() ?*Db {
    const sys = _base.the.sys_base;
    const block: *Db = @ptrCast(@alignCast(sys.AllocVec(@sizeOf(Db), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null));
    const stack: [*]u8 = @ptrCast(sys.AllocVec(stack_size, exec.MEMF_ANY) orelse {
        sys.FreeVec(block);
        return null;
    });
    block.* = .{ .stack = stack };
    sys.InitSemaphore(&block.lock);
    return block;
}

/// A database's block and its stack given back.
pub fn unmake(db: *Db) void {
    const sys = _base.the.sys_base;
    sys.FreeVec(db.stack);
    sys.FreeVec(db);
}

/// `db` made the client data of the connection `handle`, `forget` called
/// when SQLite closes it. False without the memory, the block then still
/// the caller's.
pub fn attach(db: *Db, handle: *c.sqlite3) bool {
    return c.sqlite3_set_clientdata(handle, key, db, &forget) == c.SQLITE_OK;
}

/// SQLite's destructor of the client data: the connection is closed.
fn forget(data: ?*anyopaque) callconv(.c) void {
    const db: *Db = @ptrCast(@alignCast(data orelse return));
    if (db.depth == 0) {
        // Closed outside any call of the library's - not by SQLite, which
        // closes only when asked - and so off the stack: it may go now.
        unmake(db);
        return;
    }
    db.gone = true;
}

/// A connection opened, on the stack of a new block that is made its
/// client data: `open(args)`, which answers SQLite's code and sets
/// `handle`. The code, and in `handle` what SQLite gave - which may be a
/// connection when the code is not SQLITE_OK, to be asked why and closed,
/// as SQLite has it. SQLITE_NOMEM when there is no memory for the block,
/// and then no connection.
pub fn open(handle: *?*c.sqlite3, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function))) c_int {
    handle.* = null;
    const db = make() orelse return c.SQLITE_NOMEM;
    const answer = runOn(db, function, args);
    const made = handle.* orelse {
        unmake(db);
        return answer;
    };
    // Without the memory to note it the connection is still SQLite's to
    // use, its calls then on the caller's stack.
    if (!attach(db, made)) unmake(db);
    return answer;
}

fn Answer(comptime function: anytype) type {
    return @typeInfo(@TypeOf(function)).@"fn".return_type.?;
}

/// A call as exec runs code on another stack: its arguments, and its
/// answer once it has run.
fn Call(comptime function: anytype) type {
    return struct {
        args: std.meta.ArgsTuple(@TypeOf(function)),
        answer: Answer(function) = undefined,

        fn run(arg: ?*anyopaque) callconv(.c) i32 {
            const call: *@This() = @ptrCast(@alignCast(arg.?));
            call.answer = @call(.auto, function, call.args);
            return 0;
        }
    };
}

/// `function(args)` on the database's stack, the database held for the
/// calling task meanwhile; the block given back after it if the
/// connection was closed in it.
pub fn runOn(db: *Db, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function))) Answer(function) {
    const sys = _base.the.sys_base;
    sys.ObtainSemaphore(&db.lock);
    db.depth += 1;
    var call = Call(function){ .args = args };
    // -1 only for a block too small to be a stack, which this one is not.
    if (sys.StackRun(&Call(function).run, &call, db.stack, stack_size) < 0) call.answer = @call(.auto, function, args);
    db.depth -= 1;
    const gone = db.gone and db.depth == 0;
    sys.ReleaseSemaphore(&db.lock);
    if (gone) unmake(db);
    return call.answer;
}

/// `function(args)` for the connection `handle`: on its stack when the
/// library opened it, else - null, or a connection without its block -
/// where the caller is, SQLite answering for it.
pub fn run(handle: ?*c.sqlite3, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function))) Answer(function) {
    const db = find(handle) orelse return @call(.auto, function, args);
    return runOn(db, function, args);
}

/// `run` for the connection of `statement`.
pub fn runStatement(statement: ?*c.sqlite3_stmt, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function))) Answer(function) {
    const db = findOfStatement(statement) orelse return @call(.auto, function, args);
    return runOn(db, function, args);
}
