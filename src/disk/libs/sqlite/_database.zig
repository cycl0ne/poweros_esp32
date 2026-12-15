// SPDX-License-Identifier: MIT
//! What a database and a statement are behind their handles, and how a
//! call goes into SQLite with them.
//!
//! **A database** (`Db`) is SQLite's connection, a semaphore and a stack
//! of its own. Every call that goes into SQLite with a database, or with
//! one of its statements, holds the semaphore - a second task waits for
//! the first, and the task that holds it may call again, from a hook - and
//! runs on the stack (exec's `StackRun`): a library's call runs on its
//! caller's task, whose stack may be small, and SQLite's parser and the
//! walkers of its trees recurse as deep as a statement nests. A call made
//! on the stack already, from a hook, runs where it is.
//!
//! **A statement** (`Stmt`) is SQLite's, the database it is of, and its
//! place on the database's list, from which `CloseSQLDatabase` disposes
//! of the statements left.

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

pub const Db = struct {
    handle: ?*c.sqlite3 = null,
    lock: exec.SignalSemaphore = .{},
    stack: [*]u8,
    /// The statements not yet disposed of, the newest first.
    statements: ?*Stmt = null,
};

pub const Stmt = struct {
    handle: ?*c.sqlite3_stmt,
    db: *Db,
    next: ?*Stmt = null,
    prev: ?*Stmt = null,
};

pub fn dbOf(database: ?*sqlite.Database) ?*Db {
    return @ptrCast(@alignCast(database));
}

pub fn stmtOf(statement: ?*sqlite.Statement) ?*Stmt {
    return @ptrCast(@alignCast(statement));
}

pub fn handleOf(db: *Db) *sqlite.Database {
    return @ptrCast(db);
}

pub fn statementOf(stmt: *Stmt) *sqlite.Statement {
    return @ptrCast(stmt);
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

/// A database's block and its stack given back; its connection is closed
/// already.
pub fn unmake(db: *Db) void {
    const sys = _base.the.sys_base;
    sys.FreeVec(db.stack);
    sys.FreeVec(db);
}

/// A statement of the database's put on its list; null without the
/// memory, the statement then finalized.
pub fn adopt(db: *Db, handle: *c.sqlite3_stmt) ?*Stmt {
    const sys = _base.the.sys_base;
    const stmt: *Stmt = @ptrCast(@alignCast(sys.AllocVec(@sizeOf(Stmt), exec.MEMF_ANY) orelse {
        _ = c.sqlite3_finalize(handle);
        return null;
    }));
    stmt.* = .{ .handle = handle, .db = db, .next = db.statements };
    if (db.statements) |first| first.prev = stmt;
    db.statements = stmt;
    return stmt;
}

/// A statement finalized, taken off its database's list and freed.
pub fn dispose(stmt: *Stmt) void {
    const db = stmt.db;
    _ = c.sqlite3_finalize(stmt.handle);
    if (stmt.prev) |prev| prev.next = stmt.next else db.statements = stmt.next;
    if (stmt.next) |next| next.prev = stmt.prev;
    _base.the.sys_base.FreeVec(stmt);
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
/// calling task meanwhile.
pub fn run(db: *Db, comptime function: anytype, args: std.meta.ArgsTuple(@TypeOf(function))) Answer(function) {
    const sys = _base.the.sys_base;
    sys.ObtainSemaphore(&db.lock);
    defer sys.ReleaseSemaphore(&db.lock);
    var call = Call(function){ .args = args };
    // -1 only for a block too small to be a stack, which this one is not.
    if (sys.StackRun(&Call(function).run, &call, db.stack, stack_size) < 0) return @call(.auto, function, args);
    return call.answer;
}
