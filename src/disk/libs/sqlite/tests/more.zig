// SPDX-License-Identifier: MIT
//! sqlite.library 1.1's calls through the jump table: the caller's SQL
//! functions, aggregates and collations through hooks, a database copied
//! whole, blobs in place, and SQLite's own names on the same handles as
//! the library's - the block of a database kept and given back as
//! SQLite opens and closes it.

const std = @import("std");
const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const rig_file = @import("rig.zig");
const Rig = rig_file.Rig;

const testing = std.testing;

const Calls = struct { sl: *rig_file.SQLiteBase, count: u32 = 0 };

fn twice(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const calls: *Calls = @ptrCast(@alignCast(hook.data.?));
    const call: *sqlite.FunctionMessage = @ptrCast(@alignCast(message.?));
    const sl = calls.sl;
    const context: *sqlite.Context = @ptrCast(object.?);
    calls.count += 1;
    switch (sl.GetSQLValueType(call.values[0])) {
        sqlite.SQLITE_NULL => sl.SetSQLResultNull(context),
        sqlite.SQLITE_INTEGER => sl.SetSQLResultInteger(context, 2 * sl.GetSQLValueInteger(call.values[0])),
        sqlite.SQLITE_FLOAT => sl.SetSQLResultNumber(context, 2 * sl.GetSQLValueNumber(call.values[0])),
        sqlite.SQLITE_TEXT => {
            var length: i32 = 0;
            const text = sl.GetSQLValueText(call.values[0], &length).?;
            var doubled: [64]u8 = undefined;
            const n: usize = @intCast(length);
            @memcpy(doubled[0..n], text[0..n]);
            @memcpy(doubled[n .. 2 * n], text[0..n]);
            sl.SetSQLResultText(context, &doubled, @intCast(2 * n));
        },
        else => {
            var length: i32 = 0;
            _ = sl.GetSQLValueBlob(call.values[0], &length);
            sl.SetSQLResultBlob(context, null, 2 * length);
        },
    }
    return 0;
}

fn fail(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = message;
    const calls: *Calls = @ptrCast(@alignCast(hook.data.?));
    calls.sl.SetSQLResultError(@ptrCast(object.?), "not today", sqlite.SQLITE_CONSTRAINT);
    return 0;
}

/// An aggregate: the sum of the squares, NULL for no rows.
fn squares(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const calls: *Calls = @ptrCast(@alignCast(hook.data.?));
    const call: *sqlite.FunctionMessage = @ptrCast(@alignCast(message.?));
    const sl = calls.sl;
    const context: *sqlite.Context = @ptrCast(object.?);
    if (call.phase == sqlite.SQL_STEP) {
        const sum: *i64 = @ptrCast(@alignCast(sl.GetSQLAggregate(context, 8) orelse return 0));
        const n = sl.GetSQLValueInteger(call.values[0]);
        sum.* += n * n;
        return 0;
    }
    std.debug.assert(call.phase == sqlite.SQL_FINAL);
    const sum: *i64 = @ptrCast(@alignCast(sl.GetSQLAggregate(context, 0) orelse {
        sl.SetSQLResultNull(context);
        return 0;
    }));
    sl.SetSQLResultInteger(context, sum.*);
    return 0;
}

/// A collation: the text's length first, then its bytes.
fn byLength(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = hook;
    _ = object;
    const texts: *sqlite.CollationMessage = @ptrCast(@alignCast(message.?));
    const a = texts.first[0..@intCast(texts.first_length)];
    const b = texts.second[0..@intCast(texts.second_length)];
    const order: isize = if (a.len != b.len) @as(isize, @intCast(a.len)) - @as(isize, @intCast(b.len)) else switch (std.mem.order(u8, a, b)) {
        .lt => -1,
        .eq => 0,
        .gt => 1,
    };
    return @bitCast(order);
}

test "SQL functions, an aggregate and a collation of the caller's" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const db = try rig.open(sqlite.SQLITE_MEMORY_NAME);
    defer sl.CloseSQLDatabase(db);
    var calls: Calls = .{ .sl = sl };
    var hook: utility.Hook = .{ .entry = &twice, .data = &calls };
    var failing: utility.Hook = .{ .entry = &fail, .data = &calls };
    var aggregate: utility.Hook = .{ .entry = &squares, .data = &calls };
    var collation: utility.Hook = .{ .entry = &byLength, .data = &calls };
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CreateSQLFunction(db, "twice", 1, sqlite.SQLITE_DETERMINISTIC, &hook));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CreateSQLFunction(db, "fail", 0, 0, &failing));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CreateSQLFunction(db, "squares", 1, sqlite.SQL_AGGREGATE, &aggregate));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CreateSQLCollation(db, "bylength", &collation));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.CreateSQLFunction(null, "x", 0, 0, &hook));

    try testing.expectEqual(@as(i64, 42), try rig.integer(db, "SELECT twice(21)"));
    try rig.expectText(db, "SELECT twice(1.25)", "2.5");
    try rig.expectText(db, "SELECT twice('ab')", "abab");
    try rig.expectText(db, "SELECT quote(twice(x'0102'))", "X'00000000'");
    try rig.expectText(db, "SELECT quote(twice(NULL))", "NULL");
    try testing.expectEqual(@as(u32, 5), calls.count);

    try rig.run(db, "CREATE TABLE n(v); INSERT INTO n VALUES (1), (2), (3), (4)");
    try testing.expectEqual(@as(i64, 30), try rig.integer(db, "SELECT squares(v) FROM n"));
    try rig.expectText(db, "SELECT quote(squares(v)) FROM n WHERE v > 10", "NULL");

    try rig.run(db, "CREATE TABLE w(t); INSERT INTO w VALUES ('ccc'), ('a'), ('bb'), ('aa')");
    try rig.expectText(db, "SELECT group_concat(t, ',') FROM (SELECT t FROM w ORDER BY t COLLATE bylength)", "a,aa,bb,ccc");

    try testing.expectEqual(sqlite.SQLITE_CONSTRAINT, sl.ExecuteSQL(db, "SELECT fail()", null));
    var message: ?[*:0]const u8 = null;
    _ = sl.SQLError(db, &message);
    try testing.expectEqualStrings("not today", std.mem.span(message.?));

    // Taken away: the function is no longer known.
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CreateSQLFunction(db, "twice", 1, 0, null));
    try testing.expectEqual(sqlite.SQLITE_ERROR, sl.ExecuteSQL(db, "SELECT twice(1)", null));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CreateSQLCollation(db, "bylength", null));
    try testing.expectEqual(sqlite.SQLITE_ERROR, sl.ExecuteSQL(db, "SELECT t FROM w ORDER BY t COLLATE bylength", null));
}

test "a database copied whole, and blobs read and written in place" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    const memory = try rig.open(sqlite.SQLITE_MEMORY_NAME);
    defer sl.CloseSQLDatabase(memory);
    try rig.run(memory,
        \\CREATE TABLE p(id INTEGER PRIMARY KEY, data BLOB);
        \\WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM c WHERE i<200) INSERT INTO p SELECT i, zeroblob(300) FROM c
    );
    const file = try rig.open("WORK:copy.db");
    defer sl.CloseSQLDatabase(file);
    try rig.run(file, "CREATE TABLE gone(x)");
    try testing.expectEqual(sqlite.SQLITE_OK, sl.BackupSQLDatabase(file, null, memory, null));
    try testing.expectEqual(@as(i64, 200), try rig.integer(file, "SELECT count(*) FROM p"));
    try testing.expectEqual(sqlite.SQLITE_ERROR, sl.ExecuteSQL(file, "SELECT * FROM gone", null));
    try rig.expectText(file, "PRAGMA integrity_check", "ok");
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.BackupSQLDatabase(null, null, memory, null));

    var blob: ?*sqlite.Blob = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.OpenSQLBlob(file, null, "p", "data", 7, sqlite.SQL_BLOB_WRITE, &blob));
    try testing.expectEqual(@as(i32, 300), sl.GetSQLBlobSize(blob));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.WriteSQLBlob(blob, "seven", 5, 100));
    try testing.expectEqual(sqlite.SQLITE_ERROR, sl.WriteSQLBlob(blob, "x", 1, 300));
    var read: [5]u8 = undefined;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.ReadSQLBlob(blob, &read, 5, 100));
    try testing.expectEqualStrings("seven", &read);
    try testing.expectEqual(sqlite.SQLITE_OK, sl.MoveSQLBlob(blob, 8));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.ReadSQLBlob(blob, &read, 5, 100));
    try testing.expectEqualSlices(u8, &[_]u8{ 0, 0, 0, 0, 0 }, &read);
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CloseSQLBlob(blob));
    try testing.expectEqual(@as(i64, 101), try rig.integer(file, "SELECT instr(data, CAST('seven' AS BLOB)) FROM p WHERE id = 7"));
    try testing.expectEqual(sqlite.SQLITE_ERROR, sl.OpenSQLBlob(file, null, "p", "data", 999, 0, &blob));
    try testing.expect(blob == null);
    var readonly: ?*sqlite.Blob = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.OpenSQLBlob(file, "main", "p", "data", 1, 0, &readonly));
    try testing.expectEqual(sqlite.SQLITE_READONLY, sl.WriteSQLBlob(readonly, "x", 1, 0));
    // Closing says the write it refused, as SQLite's blob_close does.
    try testing.expectEqual(sqlite.SQLITE_READONLY, sl.CloseSQLBlob(readonly));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.CloseSQLBlob(null));
}

fn countRows(data: ?*anyopaque, columns: c_int, values: [*c][*c]u8, names: [*c][*c]u8) callconv(.c) c_int {
    _ = columns;
    _ = values;
    _ = names;
    const count: *u32 = @ptrCast(@alignCast(data.?));
    count.* += 1;
    return 0;
}

test "SQLite's own names on the library's handles; a connection closed late" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |err| std.debug.panic("deinit: {}", .{err});
    const sl = rig.sl;
    try testing.expectEqualStrings("3.49.1", std.mem.span(sl.sqlite3_libversion()));
    try testing.expectEqual(@as(c_int, 1), sl.sqlite3_threadsafe());
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_shutdown());

    var db: ?*sqlite.Database = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_open_v2("WORK:names.db", &db, @bitCast(sqlite.SQLITE_OPEN_READWRITE | sqlite.SQLITE_OPEN_CREATE), null));
    // The library's calls and SQLite's take the same handle.
    try rig.run(db.?, "CREATE TABLE t(x); INSERT INTO t VALUES (1), (2), (3)");
    var count: u32 = 0;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_exec(db, "SELECT x FROM t", &countRows, &count, null));
    try testing.expectEqual(@as(u32, 3), count);
    try testing.expectEqual(@as(i64, 3), sl.sqlite3_last_insert_rowid(db));
    try testing.expectEqual(@as(i64, 3), sl.LastSQLRowID(db));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.sqlite3_set_clientdata(db, "sqlite.library", null, null));

    var statement: ?*sqlite.Statement = null;
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_prepare_v2(db, "SELECT sum(x) FROM t", -1, &statement, null));
    try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
    try testing.expectEqual(@as(i64, 6), sl.sqlite3_column_int64(statement, 0));
    try testing.expect(sl.sqlite3_db_handle(statement) == db);
    // Closed with a statement left: the connection waits for it, and the
    // library's block goes with it - the rig counts the memory at its end.
    try testing.expectEqual(sqlite.SQLITE_BUSY, sl.sqlite3_close(db));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_close_v2(db));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_reset(statement));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_finalize(statement));

    // Opening that fails gives a handle to ask and close.
    var failed: ?*sqlite.Database = null;
    try testing.expectEqual(sqlite.SQLITE_CANTOPEN, sl.sqlite3_open_v2("WORK:nothing.db", &failed, @bitCast(sqlite.SQLITE_OPEN_READONLY), null));
    try testing.expect(failed != null);
    try testing.expectEqual(sqlite.SQLITE_CANTOPEN, sl.sqlite3_errcode(failed));
    try testing.expectEqual(sqlite.SQLITE_OK, sl.sqlite3_close(failed));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.sqlite3_open(":memory:", null));
    try testing.expectEqual(sqlite.SQLITE_MISUSE, sl.sqlite_config(1));
}
