// SPDX-License-Identifier: MIT
//! sqlite.library's files on dos: two databases on one file keeping each
//! other out, a busy time waited for, a transaction cut off and rolled
//! back from its journal, a file that may not be written opened to be
//! read, and temporary files in T:.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const sqlite = sdk.sqlite;
const Rig = @import("rig.zig").Rig;

const testing = std.testing;

test "two databases on one file: a writer keeps the other out, a reader keeps a writer from committing" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const a = try rig.open("WORK:locks.db");
    defer sl.CloseSQLDatabase(a);
    const b = try rig.open("WORK:locks.db");
    defer sl.CloseSQLDatabase(b);
    try rig.run(a, "CREATE TABLE t(x); INSERT INTO t VALUES (1)");
    try testing.expectEqual(@as(i64, 1), try rig.integer(b, "SELECT count(*) FROM t"));
    try rig.run(a, "BEGIN IMMEDIATE; INSERT INTO t VALUES (2)");
    try testing.expectEqual(sqlite.SQLITE_BUSY, sl.ExecuteSQL(b, "INSERT INTO t VALUES (3)", null));
    try testing.expectEqual(@as(i64, 1), try rig.integer(b, "SELECT count(*) FROM t"));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.SetSQLBusyTime(b, 50));
    try testing.expectEqual(sqlite.SQLITE_BUSY, sl.ExecuteSQL(b, "INSERT INTO t VALUES (3)", null));
    try rig.run(a, "COMMIT");
    try rig.run(b, "INSERT INTO t VALUES (3)");
    try testing.expectEqual(@as(i64, 3), try rig.integer(a, "SELECT count(*) FROM t"));
    var statement: ?*sqlite.Statement = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(a, "SELECT x FROM t", -1, &statement, null));
    try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
    _ = sl.SetSQLBusyTime(b, 0);
    try testing.expectEqual(sqlite.SQLITE_BUSY, sl.ExecuteSQL(b, "INSERT INTO t VALUES (4)", null));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.ResetSQL(statement));
    // The failed commit left the change waiting in b's transaction.
    try rig.run(b, "INSERT INTO t VALUES (4)");
    sl.DisposeSQLStatement(statement);
    try rig.expectText(a, "PRAGMA integrity_check", "ok");
    try testing.expectEqual(@as(i64, 4), try rig.integer(a, "SELECT count(*) FROM t"));
}

fn copyFile(dl: *@import("rig.zig").DosBase, from: [*:0]const u8, to: [*:0]const u8) !void {
    const in = dl.Open(from, dos.MODE_OLDFILE) orelse return error.NoFile;
    defer _ = dl.Close(in);
    const out = dl.Open(to, dos.MODE_NEWFILE) orelse return error.NoCopy;
    defer _ = dl.Close(out);
    var chunk: [4096]u8 = undefined;
    while (true) {
        const got = dl.Read(in, &chunk, chunk.len);
        if (got < 0) return error.Unread;
        if (got == 0) return;
        if (dl.Write(out, &chunk, got) != got) return error.Unwritten;
    }
}

test "a transaction cut off: the file and its journal as it left them, rolled back when opened" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const dl = rig.dl;
    {
        const db = try rig.open("WORK:cut.db");
        defer sl.CloseSQLDatabase(db);
        try rig.run(db,
            \\PRAGMA cache_size=8; CREATE TABLE t(x, pad);
            \\WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<500) INSERT INTO t SELECT i, zeroblob(100) FROM n
        );
        try rig.run(db, "BEGIN; UPDATE t SET x = -x, pad = randomblob(120)");
        try copyFile(dl, "WORK:cut.db", "WORK:copy.db");
        try copyFile(dl, "WORK:cut.db-journal", "WORK:copy.db-journal");
        try rig.run(db, "ROLLBACK");
    }
    const again = try rig.open("WORK:copy.db");
    defer sl.CloseSQLDatabase(again);
    try testing.expectEqual(@as(i64, 125250), try rig.integer(again, "SELECT sum(x) FROM t"));
    try rig.expectText(again, "PRAGMA integrity_check", "ok");
    // The hot journal was played back and deleted.
    try testing.expect(dl.Lock("WORK:copy.db-journal", dos.SHARED_LOCK) == null);
    try testing.expect(dl.DeleteFile("WORK:cut.db"));
}

test "a file that may not be written is opened to be read, and says so" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    {
        const db = try rig.open("WORK:kept.db");
        defer sl.CloseSQLDatabase(db);
        try rig.run(db, "CREATE TABLE t(x); INSERT INTO t VALUES (42)");
    }
    try testing.expect(rig.dl.SetProtection("WORK:kept.db", dos.FIBF_WRITE));
    const db = try rig.open("WORK:kept.db");
    defer sl.CloseSQLDatabase(db);
    try testing.expectEqual(@as(i64, 42), try rig.integer(db, "SELECT x FROM t"));
    try testing.expectEqual(sqlite.SQLITE_READONLY, sl.ExecuteSQL(db, "INSERT INTO t VALUES (1)", null));
    try testing.expect(rig.dl.SetProtection("WORK:kept.db", 0));
}

test "VACUUM through temporary files in T:, and the file the same rows smaller" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const dl = rig.dl;
    // T: on the RAM disk, as the startup-sequence assigns it.
    const t = dl.CreateDir("WORK:T") orelse return error.NoT;
    dl.UnLock(t);
    try testing.expect(dl.AssignPath("T", "WORK:T"));
    const db = try rig.open("WORK:vacuum.db");
    defer sl.CloseSQLDatabase(db);
    try rig.run(db,
        \\CREATE TABLE t(x, pad);
        \\WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<400) INSERT INTO t SELECT i, zeroblob(200) FROM n;
        \\DELETE FROM t WHERE x % 2 = 0
    );
    const before = try rig.integer(db, "PRAGMA page_count");
    try rig.run(db, "VACUUM");
    try testing.expect(try rig.integer(db, "PRAGMA page_count") < before);
    try testing.expectEqual(@as(i64, 200), try rig.integer(db, "SELECT count(*) FROM t"));
    try rig.expectText(db, "PRAGMA integrity_check", "ok");
    try rig.expectText(db, "PRAGMA temp_store", "0");
}
