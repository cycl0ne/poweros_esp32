// SPDX-License-Identifier: MIT
//! Every call of sqlite.library through its jump table: a database
//! opened, values of each kind bound and read back, statements compiled
//! from one text in turn, `ExecuteSQL` and its hook, the failures.

const std = @import("std");
const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const Rig = @import("rig.zig").Rig;

const testing = std.testing;

test "a database opened, its values bound and read back, its counts" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    try testing.expectEqualStrings("3.49.1", std.mem.span(sl.GetSQLiteVersion()));
    const db = try rig.open("WORK:calls.db");
    defer sl.CloseSQLDatabase(db);
    try rig.run(db, "CREATE TABLE kinds(id INTEGER PRIMARY KEY, i, r, t, b, n)");

    var statement: ?*sqlite.Statement = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, "INSERT INTO kinds(i, r, t, b, n) VALUES (?, ?, :text, @blob, $none)", sqlite.SQL_TERMINATED, &statement, null));
    try testing.expectEqual(@as(i32, 5), sl.CountSQLParameters(statement));
    try testing.expectEqual(@as(i32, 3), sl.FindSQLParameter(statement, ":text"));
    try testing.expectEqual(@as(i32, 0), sl.FindSQLParameter(statement, ":nothing"));
    try testing.expectEqual(@as(i32, 0), sl.CountSQLColumns(statement));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BindSQLInteger(statement, 1, std.math.minInt(i64)));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BindSQLNumber(statement, 2, -0.25));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BindSQLText(statement, 3, "a\x00bcd", 3));
    const bytes = [_]u8{ 0, 0x80, 0xFF };
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BindSQLBlob(statement, 4, &bytes, bytes.len));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BindSQLNull(statement, 5));
    try testing.expectEqual(sqlite.SQLITE_RANGE, sl.BindSQLInteger(statement, 6, 1));
    try testing.expectEqual(sqlite.SQLITE_DONE, sl.StepSQL(statement));
    try testing.expectEqual(@as(i64, 1), sl.LastSQLRowID(db));
    try testing.expectEqual(@as(i64, 1), sl.CountSQLChanges(db));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.ResetSQL(statement));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.ClearSQLBindings(statement));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BindSQLText(statement, 3, "second", sqlite.SQL_TERMINATED));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BindSQLBlob(statement, 4, null, 5));
    try testing.expectEqual(sqlite.SQLITE_DONE, sl.StepSQL(statement));
    sl.DisposeSQLStatement(statement);

    statement = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, "SELECT i, r, t, b, n AS absent FROM kinds ORDER BY id", sqlite.SQL_TERMINATED, &statement, null));
    defer sl.DisposeSQLStatement(statement);
    try testing.expectEqual(@as(i32, 5), sl.CountSQLColumns(statement));
    try testing.expectEqualStrings("absent", std.mem.span(sl.GetSQLColumnName(statement, 4).?));
    try testing.expect(sl.GetSQLColumnName(statement, 5) == null);
    try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
    try testing.expectEqual(sqlite.SQLITE_INTEGER, sl.GetSQLColumnType(statement, 0));
    try testing.expectEqual(std.math.minInt(i64), sl.GetSQLInteger(statement, 0));
    try testing.expectEqual(sqlite.SQLITE_FLOAT, sl.GetSQLColumnType(statement, 1));
    try testing.expectEqual(@as(f64, -0.25), sl.GetSQLNumber(statement, 1));
    var length: i32 = 0;
    const text = sl.GetSQLText(statement, 2, &length).?;
    try testing.expectEqual(@as(i32, 3), length);
    try testing.expectEqualSlices(u8, "a\x00b", text[0..3]);
    try testing.expectEqual(sqlite.SQLITE_BLOB, sl.GetSQLColumnType(statement, 3));
    const blob: [*]const u8 = @ptrCast(sl.GetSQLBlob(statement, 3, &length).?);
    try testing.expectEqualSlices(u8, &bytes, blob[0..@intCast(length)]);
    try testing.expectEqual(sqlite.SQLITE_NULL, sl.GetSQLColumnType(statement, 4));
    try testing.expect(sl.GetSQLText(statement, 4, &length) == null);
    try testing.expectEqual(@as(i32, 0), length);
    try testing.expectEqualStrings("-0.25", std.mem.span(sl.GetSQLText(statement, 1, null).?));
    try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
    try testing.expectEqual(sqlite.SQLITE_NULL, sl.GetSQLColumnType(statement, 0));
    _ = sl.GetSQLBlob(statement, 3, &length);
    try testing.expectEqual(@as(i32, 5), length);
    try testing.expectEqual(sqlite.SQLITE_DONE, sl.StepSQL(statement));
}

test "one text's statements in turn, a text of nothing, and the failures" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const db = try rig.open(sqlite.SQLITE_MEMORY_NAME);
    defer sl.CloseSQLDatabase(db);
    const two = "SELECT 1; SELECT 2;";
    var rest: ?[*]const u8 = null;
    var statement: ?*sqlite.Statement = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, two, sqlite.SQL_TERMINATED, &statement, &rest));
    try testing.expectEqual(@intFromPtr(two) + 9, @intFromPtr(rest.?));
    sl.DisposeSQLStatement(statement);
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, rest.?, sqlite.SQL_TERMINATED, &statement, null));
    try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
    try testing.expectEqual(@as(i64, 2), sl.GetSQLInteger(statement, 0));
    sl.DisposeSQLStatement(statement);
    // Only the first 8 bytes.
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, "SELECT 3 garbage", 8, &statement, null));
    try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
    sl.DisposeSQLStatement(statement);
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, "  -- a comment\n", sqlite.SQL_TERMINATED, &statement, null));
    try testing.expect(statement == null);

    var message: ?[*:0]const u8 = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.SQLError(db, &message));
    try testing.expectEqual(sqlite.SQLITE_ERROR, sl.PrepareSQL(db, "SELEKT 1", sqlite.SQL_TERMINATED, &statement, null));
    try testing.expect(statement == null);
    try testing.expectEqual(sqlite.SQLITE_ERROR, sl.SQLError(db, &message));
    try testing.expect(std.mem.indexOf(u8, std.mem.span(message.?), "syntax error") != null);
    try rig.run(db, "CREATE TABLE t(id INTEGER PRIMARY KEY)");
    try testing.expectEqual(sqlite.SQLITE_CONSTRAINT, sl.ExecuteSQL(db, "INSERT INTO t VALUES (1); INSERT INTO t VALUES (1)", null));
    try testing.expectEqual(@as(i64, 1), try rig.integer(db, "SELECT count(*) FROM t"));

    // Null handles.
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.SQLError(null, &message));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.StepSQL(null));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.ExecuteSQL(null, "SELECT 1", null));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.PrepareSQL(null, "SELECT 1", -1, &statement, null));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.SetSQLBusyTime(null, 1));
    try testing.expectEqual(@as(i64, 0), sl.LastSQLRowID(null));
    try testing.expectEqual(@as(i32, 0), sl.CountSQLColumns(null));
    try testing.expect(sl.GetSQLText(null, 0, null) == null);
    sl.DisposeSQLStatement(null);
    sl.CloseSQLDatabase(null);
    var code: i32 = 0;
    try testing.expect(sl.OpenSQLDatabase("NoSuchVolume:x.db", sqlite.SQLITE_OPEN_READWRITE, &code) == null);
    try testing.expectEqual(sqlite.SQLITE_CANTOPEN, code);
    try testing.expect(sl.OpenSQLDatabase("WORK:not-there.db", sqlite.SQLITE_OPEN_READONLY, &code) == null);
    try testing.expectEqual(sqlite.SQLITE_CANTOPEN, code);
}

const Tally = struct { rows: u32 = 0, sum: i64 = 0, stop_at: u32 = 0, sl: *@import("rig.zig").SQLiteBase };

fn countRow(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = message;
    const tally: *Tally = @ptrCast(@alignCast(hook.data.?));
    tally.rows += 1;
    tally.sum += tally.sl.GetSQLInteger(@ptrCast(object), 0);
    return @intFromBool(tally.stop_at != 0 and tally.rows >= tally.stop_at);
}

test "ExecuteSQL: every statement in turn, the hook given each row, a hook that stops" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const db = try rig.open(sqlite.SQLITE_MEMORY_NAME);
    defer sl.CloseSQLDatabase(db);
    var tally: Tally = .{ .sl = sl };
    var hook: utility.Hook = .{ .entry = &countRow, .data = &tally };
    try testing.expectEqual(sqlite.SQLITE_OK, sl.ExecuteSQL(db,
        \\CREATE TABLE t(x);
        \\WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<100) INSERT INTO t SELECT i FROM n;
        \\SELECT x FROM t; SELECT 7
    , &hook));
    try testing.expectEqual(@as(u32, 101), tally.rows);
    try testing.expectEqual(@as(i64, 5057), tally.sum);
    try testing.expectEqual(@as(i64, 100), sl.CountSQLChanges(db));
    tally = .{ .sl = sl, .stop_at = 10 };
    try testing.expectEqual(sqlite.SQLITE_ABORT, sl.ExecuteSQL(db, "SELECT x FROM t; SELECT 99", &hook));
    try testing.expectEqual(@as(u32, 10), tally.rows);
    // A statement left in its rows goes with its database.
    var statement: ?*sqlite.Statement = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, "SELECT x FROM t", -1, &statement, null));
    try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
}

test "an expression 990 deep on the database's stack, one past 1000 refused" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const db = try rig.open(sqlite.SQLITE_MEMORY_NAME);
    defer sl.CloseSQLDatabase(db);
    var text: [8192]u8 = undefined;
    for ([_]usize{ 990, 1010 }) |depth| {
        var n: usize = 0;
        for ("SELECT ") |byte| {
            text[n] = byte;
            n += 1;
        }
        for (0..depth) |_| {
            @memcpy(text[n .. n + 3], "1+(");
            n += 3;
        }
        text[n] = '1';
        n += 1;
        @memset(text[n .. n + depth], ')');
        n += depth;
        text[n] = 0;
        var statement: ?*sqlite.Statement = null;
        const answer = sl.PrepareSQL(db, @ptrCast(&text), sqlite.SQL_TERMINATED, &statement, null);
        if (depth < 1000) {
            try testing.expectEqual(sqlite.SQLITE_OK, answer);
            try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
            try testing.expectEqual(@as(i64, @intCast(depth + 1)), sl.GetSQLInteger(statement, 0));
            sl.DisposeSQLStatement(statement);
        } else {
            try testing.expectEqual(sqlite.SQLITE_ERROR, answer);
            var message: ?[*:0]const u8 = null;
            _ = sl.SQLError(db, &message);
            try testing.expect(std.mem.indexOf(u8, std.mem.span(message.?), "too large") != null);
        }
    }
}
