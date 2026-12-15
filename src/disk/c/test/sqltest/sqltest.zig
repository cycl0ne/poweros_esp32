// SPDX-License-Identifier: MIT
//! SQLTest: sqlite.library's calls tried on databases in one directory,
//! a line for each check that fails and the count at the end. Built
//! against the SDK only.
//!
//!   SQLTest DIR
//!
//! DIR is where the databases are made, RAM: without it; give a
//! directory of each file system to try them all (`SYS:T`, `Work:`). The
//! areas, each on a database of its own, deleted at the end:
//! - every call once: values of each kind bound and read back, row IDs
//!   and counts, parameters by name, statements compiled from a text in
//!   turn, `ExecuteSQL` with its hook and a hook that stops it, the
//!   failures and what `SQLError` says of them;
//! - an expression nested 990 deep, which the database's own stack has
//!   room for whatever the caller's holds, and one too deep;
//! - two databases on one file: a writer keeps the other's writing out
//!   (SQLITE_BUSY), the busy time waits for it, a reader keeps a writer
//!   from committing;
//! - a transaction cut off: the file and its journal copied as they
//!   stand in the middle of it, as a power cut leaves them, and the copy
//!   opened - the journal rolls the change back;
//! - two processes on one database, each inserting its rows, every row
//!   there at the end.
//!
//! RETURN_OK when every check passed, RETURN_ERROR when one failed,
//! RETURN_FAIL when it could not start.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const SQLiteBase = sdk.interface.sqlite.SQLiteBase;
const TagItem = utility.TagItem;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "SQLTest";
const VERSION_STRING = "\x00$VER: SQLTest 1.0 (15.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "DIR";

var dl: *DosBase = undefined;
var sl: *SQLiteBase = undefined;
var sys_base: *ExecBase = undefined;
var checks: u32 = 0;
var failed: u32 = 0;
var dir_name: [*:0]const u8 = "RAM:";

fn check(ok: bool, comptime what: [:0]const u8) void {
    checks += 1;
    if (ok) return;
    failed += 1;
    _ = Printf(dl, "FAILED %s\n", .{what.ptr});
    _ = dl.Flush(dl.Output());
}

/// `dir_name` and `file` joined, into `buffer`.
fn path(buffer: *[256]u8, file: [*:0]const u8) [*:0]const u8 {
    const dir = std.mem.span(dir_name);
    @memcpy(buffer[0..dir.len], dir);
    buffer[dir.len] = 0;
    _ = dl.AddPart(@ptrCast(buffer), file, buffer.len);
    return @ptrCast(buffer);
}

fn remove(name: [*:0]const u8) void {
    _ = dl.DeleteFile(name);
    var journal: [260]u8 = undefined;
    const text = std.mem.span(name);
    @memcpy(journal[0..text.len], text);
    @memcpy(journal[text.len .. text.len + 9], "-journal\x00");
    _ = dl.DeleteFile(@ptrCast(&journal));
}

fn open(name: [*:0]const u8) ?*sqlite.Database {
    var code: i32 = 0;
    const db = sl.OpenSQLDatabase(name, 0, &code);
    if (db == null) _ = Printf(dl, "cannot open %s: %ld\n", .{ name, @as(i64, code) });
    return db;
}

fn exec_ok(db: *sqlite.Database, text: [*:0]const u8) bool {
    const answer = sl.ExecuteSQL(db, text, null);
    if (answer != sqlite.SQLITE_OK) {
        var message: ?[*:0]const u8 = null;
        _ = sl.SQLError(db, &message);
        _ = Printf(dl, "  %s: %ld %s\n", .{ text, @as(i64, answer), message orelse "" });
    }
    return answer == sqlite.SQLITE_OK;
}

/// The whole number the first column of `text`'s first row holds; -1
/// when there is none.
fn integer(db: *sqlite.Database, text: [*:0]const u8) i64 {
    var statement: ?*sqlite.Statement = null;
    if (sl.PrepareSQL(db, text, sqlite.SQL_TERMINATED, &statement, null) != sqlite.SQLITE_OK) return -1;
    defer sl.DisposeSQLStatement(statement);
    if (sl.StepSQL(statement) != sqlite.SQLITE_ROW) return -1;
    return sl.GetSQLInteger(statement, 0);
}

/// `text` compiled into `statement`; what failed written out when it
/// cannot be.
fn prepared(db: *sqlite.Database, text: [*:0]const u8, statement: *?*sqlite.Statement) bool {
    if (sl.PrepareSQL(db, text, sqlite.SQL_TERMINATED, statement, null) == sqlite.SQLITE_OK and statement.* != null) return true;
    var message: ?[*:0]const u8 = null;
    _ = sl.SQLError(db, &message);
    _ = Printf(dl, "  %s: %s\n", .{ text, message orelse "" });
    return false;
}

fn textIs(got: ?[*:0]const u8, wanted: []const u8) bool {
    const text = got orelse return false;
    return std.mem.eql(u8, std.mem.span(text), wanted);
}

// --- every call once ------------------------------------------------------------

fn calls() void {
    var buffer: [256]u8 = undefined;
    const name = path(&buffer, "sqltest-calls.db");
    remove(name);
    defer remove(name);
    const db = open(name) orelse return check(false, "OpenSQLDatabase");
    defer sl.CloseSQLDatabase(db);
    check(textIs(sl.GetSQLiteVersion(), "3.49.1"), "GetSQLiteVersion is 3.49.1");
    check(exec_ok(db, "CREATE TABLE kinds(id INTEGER PRIMARY KEY, i, r, t, b, n)"), "CREATE TABLE");

    var statement: ?*sqlite.Statement = null;
    check(sl.PrepareSQL(db, "INSERT INTO kinds(i, r, t, b, n) VALUES (?, ?, :text, @blob, $none)", sqlite.SQL_TERMINATED, &statement, null) == sqlite.SQLITE_OK and statement != null, "PrepareSQL an INSERT");
    check(sl.CountSQLParameters(statement) == 5, "CountSQLParameters is 5");
    check(sl.FindSQLParameter(statement, ":text") == 3, "FindSQLParameter :text is 3");
    check(sl.FindSQLParameter(statement, "@blob") == 4, "FindSQLParameter @blob is 4");
    check(sl.FindSQLParameter(statement, ":nothing") == 0, "FindSQLParameter of no name is 0");
    check(sl.CountSQLColumns(statement) == 0, "an INSERT has no columns");
    check(sl.BindSQLInteger(statement, 1, -9_000_000_000_000_000_000) == sqlite.SQLITE_OK, "BindSQLInteger");
    check(sl.BindSQLNumber(statement, 2, 2.5) == sqlite.SQLITE_OK, "BindSQLNumber");
    check(sl.BindSQLText(statement, 3, "a\x00b and more", 3) == sqlite.SQLITE_OK, "BindSQLText with a NUL inside");
    const bytes = [_]u8{ 0, 1, 2, 0xFF };
    check(sl.BindSQLBlob(statement, 4, &bytes, bytes.len) == sqlite.SQLITE_OK, "BindSQLBlob");
    check(sl.BindSQLNull(statement, 5) == sqlite.SQLITE_OK, "BindSQLNull");
    check(sl.BindSQLNull(statement, 6) == sqlite.SQLITE_RANGE, "a parameter past the last is SQLITE_RANGE");
    check(sl.StepSQL(statement) == sqlite.SQLITE_DONE, "StepSQL an INSERT is SQLITE_DONE");
    check(sl.LastSQLRowID(db) == 1, "LastSQLRowID is 1");
    check(sl.CountSQLChanges(db) == 1, "CountSQLChanges is 1");
    // Again, with the text up to its NUL, a blob of zeros, and the
    // parameters cleared.
    check(sl.ResetSQL(statement) == sqlite.SQLITE_OK, "ResetSQL");
    check(sl.ClearSQLBindings(statement) == sqlite.SQLITE_OK, "ClearSQLBindings");
    check(sl.BindSQLText(statement, 3, "second", sqlite.SQL_TERMINATED) == sqlite.SQLITE_OK, "BindSQLText up to its NUL");
    check(sl.BindSQLBlob(statement, 4, null, 3) == sqlite.SQLITE_OK, "BindSQLBlob of zeros");
    check(sl.StepSQL(statement) == sqlite.SQLITE_DONE, "StepSQL the second INSERT");
    check(sl.LastSQLRowID(db) == 2, "LastSQLRowID is 2");
    sl.DisposeSQLStatement(statement);

    statement = null;
    check(prepared(db, "SELECT i, r, t, b, n AS absent FROM kinds ORDER BY id", &statement), "PrepareSQL a SELECT");
    check(sl.CountSQLColumns(statement) == 5, "CountSQLColumns is 5");
    check(textIs(sl.GetSQLColumnName(statement, 4), "absent"), "GetSQLColumnName by AS");
    check(sl.GetSQLColumnName(statement, 5) == null, "GetSQLColumnName past the last is null");
    check(sl.StepSQL(statement) == sqlite.SQLITE_ROW, "StepSQL a row");
    check(sl.GetSQLColumnType(statement, 0) == sqlite.SQLITE_INTEGER, "the integer's type");
    check(sl.GetSQLInteger(statement, 0) == -9_000_000_000_000_000_000, "GetSQLInteger, 64 bits");
    check(sl.GetSQLColumnType(statement, 1) == sqlite.SQLITE_FLOAT, "the number's type");
    check(sl.GetSQLNumber(statement, 1) == 2.5, "GetSQLNumber");
    check(sl.GetSQLColumnType(statement, 2) == sqlite.SQLITE_TEXT, "the text's type");
    var length: i32 = 0;
    const text = sl.GetSQLText(statement, 2, &length);
    check(length == 3 and text != null and text.?[0] == 'a' and text.?[1] == 0 and text.?[2] == 'b', "GetSQLText keeps the NUL inside");
    check(sl.GetSQLColumnType(statement, 3) == sqlite.SQLITE_BLOB, "the blob's type");
    const blob: ?[*]const u8 = @ptrCast(sl.GetSQLBlob(statement, 3, &length));
    check(length == 4 and blob != null and std.mem.eql(u8, blob.?[0..4], &bytes), "GetSQLBlob");
    check(sl.GetSQLColumnType(statement, 4) == sqlite.SQLITE_NULL, "the NULL's type");
    check(sl.GetSQLText(statement, 4, &length) == null and length == 0, "GetSQLText of NULL is null");
    check(textIs(sl.GetSQLText(statement, 1, null), "2.5"), "a number read as text");
    check(sl.StepSQL(statement) == sqlite.SQLITE_ROW, "StepSQL the second row");
    check(sl.GetSQLColumnType(statement, 0) == sqlite.SQLITE_NULL, "a cleared parameter is NULL");
    check(textIs(sl.GetSQLText(statement, 2, null), "second"), "the second text");
    _ = sl.GetSQLBlob(statement, 3, &length);
    check(length == 3, "a blob of 3 zeros");
    check(sl.StepSQL(statement) == sqlite.SQLITE_DONE, "StepSQL to the end");
    sl.DisposeSQLStatement(statement);

    // Statements from one text in turn.
    const two = "SELECT 1; SELECT 2;";
    var rest: ?[*]const u8 = null;
    statement = null;
    check(sl.PrepareSQL(db, two, sqlite.SQL_TERMINATED, &statement, &rest) == sqlite.SQLITE_OK, "PrepareSQL the first of two");
    check(rest != null and @intFromPtr(rest.?) == @intFromPtr(two) + 9, "rest is past the first");
    sl.DisposeSQLStatement(statement);
    statement = null;
    check(sl.PrepareSQL(db, " -- nothing\n", sqlite.SQL_TERMINATED, &statement, null) == sqlite.SQLITE_OK and statement == null, "a text of a comment is no statement");

    // Failures.
    var message: ?[*:0]const u8 = null;
    check(sl.PrepareSQL(db, "SELEKT 1", sqlite.SQL_TERMINATED, &statement, null) == sqlite.SQLITE_ERROR and statement == null, "wrong SQL is SQLITE_ERROR");
    check(sl.SQLError(db, &message) == sqlite.SQLITE_ERROR and message != null and std.mem.indexOf(u8, std.mem.span(message.?), "syntax error") != null, "SQLError says syntax error");
    check(sl.ExecuteSQL(db, "INSERT INTO kinds(id) VALUES (1)", null) == sqlite.SQLITE_CONSTRAINT, "a second row ID 1 is SQLITE_CONSTRAINT");
    check(sl.SQLError(null, null) == sqlite.SQLITE_MISUSE, "SQLError of null is SQLITE_MISUSE");
    check(sl.StepSQL(null) == sqlite.SQLITE_MISUSE, "StepSQL of null is SQLITE_MISUSE");
    check(sl.ExecuteSQL(null, "SELECT 1", null) == sqlite.SQLITE_MISUSE, "ExecuteSQL of null is SQLITE_MISUSE");
    check(sl.SetSQLBusyTime(db, 100) == sqlite.SQLITE_OK, "SetSQLBusyTime");
    var code: i32 = 0;
    check(sl.OpenSQLDatabase("NoSuchVolume:x.db", sqlite.SQLITE_OPEN_READWRITE, &code) == null and code == sqlite.SQLITE_CANTOPEN, "a database on no volume is SQLITE_CANTOPEN");

    // ExecuteSQL's hook.
    var tally = Tally{};
    var hook: utility.Hook = .{ .entry = &countRow, .data = &tally };
    check(exec_ok(db, "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<100) INSERT INTO kinds(i) SELECT i FROM n"), "100 rows inserted");
    check(sl.CountSQLChanges(db) == 100, "CountSQLChanges is 100");
    check(sl.ExecuteSQL(db, "CREATE TABLE more(x); INSERT INTO more VALUES (7); SELECT i FROM kinds WHERE i > 0 ORDER BY i; SELECT x FROM more", &hook) == sqlite.SQLITE_OK, "ExecuteSQL of four statements");
    check(tally.rows == 101 and tally.sum == 5050 + 7, "the hook saw every row");
    tally = .{ .stop_at = 10 };
    check(sl.ExecuteSQL(db, "SELECT i FROM kinds WHERE i > 0", &hook) == sqlite.SQLITE_ABORT and tally.rows == 10, "a hook that stops is SQLITE_ABORT");
    // A statement left undisposed goes with its database.
    statement = null;
    _ = sl.PrepareSQL(db, "SELECT * FROM kinds", sqlite.SQL_TERMINATED, &statement, null);
    check(sl.StepSQL(statement) == sqlite.SQLITE_ROW, "a statement left in its rows");
}

const Tally = struct { rows: u32 = 0, sum: i64 = 0, stop_at: u32 = 0 };

fn countRow(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = message;
    const tally: *Tally = @ptrCast(@alignCast(hook.data.?));
    tally.rows += 1;
    tally.sum += sl.GetSQLInteger(@ptrCast(object), 0);
    return @intFromBool(tally.stop_at != 0 and tally.rows >= tally.stop_at);
}

// --- nesting ----------------------------------------------------------------------

fn nesting() void {
    const db = open(sqlite.SQLITE_MEMORY_NAME) orelse return check(false, "a database in memory");
    defer sl.CloseSQLDatabase(db);
    const block: [*]u8 = @ptrCast(sys_base.AllocVec(8192, exec.MEMF_ANY) orelse return check(false, "memory for the text"));
    defer sys_base.FreeVec(block);
    for ([_]u32{ 990, 1010 }) |depth| {
        var n: usize = 0;
        for ("SELECT ") |byte| {
            block[n] = byte;
            n += 1;
        }
        // `1+(` a level: parentheses alone are no level of the tree.
        for (0..depth) |_| {
            for ("1+(") |byte| {
                block[n] = byte;
                n += 1;
            }
        }
        block[n] = '1';
        n += 1;
        for (0..depth) |_| {
            block[n] = ')';
            n += 1;
        }
        block[n] = 0;
        const answer = integer(db, @ptrCast(block));
        if (depth < 1000) check(answer == 991, "an expression 990 deep") else check(answer == -1, "an expression 1010 deep is too deep");
    }
    var message: ?[*:0]const u8 = null;
    _ = sl.SQLError(db, &message);
    check(message != null and std.mem.indexOf(u8, std.mem.span(message.?), "too large") != null, "SQLError says the tree is too large");
}

// --- two databases on one file --------------------------------------------------

fn locks() void {
    var buffer: [256]u8 = undefined;
    const name = path(&buffer, "sqltest-locks.db");
    remove(name);
    defer remove(name);
    const a = open(name) orelse return check(false, "the first database");
    defer sl.CloseSQLDatabase(a);
    const b = open(name) orelse return check(false, "the second database");
    defer sl.CloseSQLDatabase(b);
    check(exec_ok(a, "CREATE TABLE t(x); INSERT INTO t VALUES (1)"), "the table made by the first");
    check(integer(b, "SELECT count(*) FROM t") == 1, "the second reads it");
    check(exec_ok(a, "BEGIN IMMEDIATE; INSERT INTO t VALUES (2)"), "the first begins writing");
    check(sl.ExecuteSQL(b, "INSERT INTO t VALUES (3)", null) == sqlite.SQLITE_BUSY, "the second's writing is SQLITE_BUSY");
    check(integer(b, "SELECT count(*) FROM t") == 1, "the second reads what was committed");
    _ = sl.SetSQLBusyTime(b, 300);
    const before = ticks();
    check(sl.ExecuteSQL(b, "INSERT INTO t VALUES (3)", null) == sqlite.SQLITE_BUSY, "with a busy time, still SQLITE_BUSY");
    check(ticks() - before >= 14, "the busy time was waited for");
    check(exec_ok(a, "COMMIT"), "the first commits");
    check(exec_ok(b, "INSERT INTO t VALUES (3)"), "now the second writes");
    check(integer(a, "SELECT count(*) FROM t") == 3, "the first reads all three");
    // A reader in the middle of its rows keeps a writer from committing.
    var statement: ?*sqlite.Statement = null;
    _ = sl.PrepareSQL(a, "SELECT x FROM t", sqlite.SQL_TERMINATED, &statement, null);
    check(sl.StepSQL(statement) == sqlite.SQLITE_ROW, "the first reads a row");
    _ = sl.SetSQLBusyTime(b, 0);
    check(sl.ExecuteSQL(b, "INSERT INTO t VALUES (4)", null) == sqlite.SQLITE_BUSY, "a writer waits for the reader");
    check(sl.ResetSQL(statement) == sqlite.SQLITE_OK, "the reader stops");
    check(exec_ok(b, "INSERT INTO t VALUES (4)"), "and the writer commits");
    sl.DisposeSQLStatement(statement);
    check(integrity(a), "the file is whole");
}

fn integrity(db: *sqlite.Database) bool {
    var statement: ?*sqlite.Statement = null;
    if (sl.PrepareSQL(db, "PRAGMA integrity_check", sqlite.SQL_TERMINATED, &statement, null) != sqlite.SQLITE_OK) return false;
    defer sl.DisposeSQLStatement(statement);
    if (sl.StepSQL(statement) != sqlite.SQLITE_ROW) return false;
    return textIs(sl.GetSQLText(statement, 0, null), "ok");
}

fn ticks() u64 {
    var stamp: dos.DateStamp = .{};
    _ = dl.DateStamp(&stamp);
    return (@as(u64, @intCast(stamp.days)) * 1440 + @as(u64, @intCast(stamp.minute))) * 3000 + @as(u64, @intCast(stamp.tick));
}

// --- a transaction cut off ------------------------------------------------------

fn copyFile(from: [*:0]const u8, to: [*:0]const u8) bool {
    const in = dl.Open(from, dos.MODE_OLDFILE) orelse return false;
    defer _ = dl.Close(in);
    const out = dl.Open(to, dos.MODE_NEWFILE) orelse return false;
    defer _ = dl.Close(out);
    var chunk: [4096]u8 = undefined;
    while (true) {
        const got = dl.Read(in, &chunk, chunk.len);
        if (got < 0) return false;
        if (got == 0) return true;
        if (dl.Write(out, &chunk, got) != got) return false;
    }
}

fn cutOff() void {
    var buffer: [256]u8 = undefined;
    var copy_buffer: [256]u8 = undefined;
    var journal_buffer: [256]u8 = undefined;
    var copy_journal_buffer: [256]u8 = undefined;
    const name = path(&buffer, "sqltest-cut.db");
    const copy = path(&copy_buffer, "sqltest-copy.db");
    const journal = path(&journal_buffer, "sqltest-cut.db-journal");
    const copy_journal = path(&copy_journal_buffer, "sqltest-copy.db-journal");
    remove(name);
    remove(copy);
    defer remove(name);
    defer remove(copy);
    const db = open(name) orelse return check(false, "the database to cut off");
    defer sl.CloseSQLDatabase(db);
    check(exec_ok(db, "PRAGMA cache_size=8; CREATE TABLE t(x, pad); WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<2000) INSERT INTO t SELECT i, randomblob(100) FROM n"), "2000 rows committed");
    // A change too large for the cache: pages go to the file before the
    // commit, the journal holding what they were.
    check(exec_ok(db, "BEGIN; UPDATE t SET x = -x, pad = randomblob(120)"), "a change begun");
    check(copyFile(name, copy) and copyFile(journal, copy_journal), "the file and its journal copied in the middle of it");
    check(exec_ok(db, "ROLLBACK"), "the change rolled back");
    const again = open(copy) orelse return check(false, "the copy opened");
    defer sl.CloseSQLDatabase(again);
    check(integer(again, "SELECT sum(x) FROM t") == 2001000, "the copy has the rows as they were committed");
    check(integrity(again), "the copy is whole");
    var lock = dl.Lock(copy_journal, dos.SHARED_LOCK);
    var empty = true;
    if (lock) |there| {
        var fib: dos.FileInfoBlock = .{};
        if (dl.Examine(there, &fib)) empty = fib.size == 0;
        dl.UnLock(there);
        lock = null;
    }
    check(empty, "the copy's journal is gone");
}

// --- two processes ---------------------------------------------------------------

const Writer = struct {
    name: [*:0]const u8,
    first: i64,
    count: i64,
    ok: bool = false,
};

fn writerEntry(sys: *ExecBase) callconv(.c) void {
    const me = sys.FindTask(null).?;
    const job: *Writer = @ptrCast(@alignCast(me.user_data.?));
    const db = sl.OpenSQLDatabase(job.name, 0, null) orelse return;
    defer sl.CloseSQLDatabase(db);
    _ = sl.SetSQLBusyTime(db, 20_000);
    job.ok = insertRows(db, job.first, job.count);
}

fn insertRows(db: *sqlite.Database, first: i64, count: i64) bool {
    var statement: ?*sqlite.Statement = null;
    if (sl.PrepareSQL(db, "INSERT INTO t VALUES (?)", sqlite.SQL_TERMINATED, &statement, null) != sqlite.SQLITE_OK) return false;
    defer sl.DisposeSQLStatement(statement);
    var i: i64 = first;
    while (i < first + count) : (i += 1) {
        _ = sl.BindSQLInteger(statement, 1, i);
        if (sl.StepSQL(statement) != sqlite.SQLITE_DONE) return false;
        _ = sl.ResetSQL(statement);
    }
    return true;
}

fn processes() void {
    var buffer: [256]u8 = undefined;
    const name = path(&buffer, "sqltest-tasks.db");
    remove(name);
    defer remove(name);
    const db = open(name) orelse return check(false, "the shared database");
    defer sl.CloseSQLDatabase(db);
    _ = sl.SetSQLBusyTime(db, 20_000);
    check(exec_ok(db, "CREATE TABLE t(x)"), "the table for two processes");
    const port = sys_base.CreateMsgPort() orelse return check(false, "a port");
    defer sys_base.DeleteMsgPort(port);
    var job: Writer = .{ .name = name, .first = 1000, .count = 200 };
    var ended: exec.Message = .{ .reply_port = port };
    const tags = [_]TagItem{
        .{ .tag = dos.NP_Entry, .data = @intFromPtr(&writerEntry) },
        .{ .tag = dos.NP_Name, .data = @intFromPtr("SQLTest writer") },
        .{ .tag = dos.NP_UserData, .data = @intFromPtr(&job) },
        .{ .tag = dos.NP_StackSize, .data = 8192 * @sizeOf(usize) },
        .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&ended) },
        .{},
    };
    check(dl.CreateNewProc(&tags) != null, "the writer process started");
    check(insertRows(db, 0, 200), "this process's rows");
    _ = sys_base.WaitPort(port);
    _ = sys_base.GetMsg(port);
    check(job.ok, "the writer's rows");
    check(integer(db, "SELECT count(*) FROM t") == 400, "400 rows in all");
    check(integer(db, "SELECT count(DISTINCT x) FROM t") == 400, "each once");
    check(integrity(db), "the shared file is whole");
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sys_base = sys;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    dl = @ptrCast(dos_lib);
    var argv: [1]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    if (argv[0] != 0) dir_name = @ptrFromInt(argv[0]);
    const lib = sys.OpenLibrary(sqlite.SQLITENAME, 1) orelse {
        _ = Printf(dl, "%s: cannot open %s\n", .{ COMMAND_NAME, sqlite.SQLITENAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(lib);
    sl = @ptrCast(lib);
    calls();
    nesting();
    locks();
    cutOff();
    processes();
    _ = Printf(dl, "sqltest: %lu checks, %lu failed\n", .{ @as(u64, checks), @as(u64, failed) });
    return if (failed == 0) dos.RETURN_OK else dos.RETURN_ERROR;
}
