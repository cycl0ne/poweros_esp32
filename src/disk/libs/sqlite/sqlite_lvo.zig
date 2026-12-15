// SPDX-License-Identifier: MIT
//! sqlite.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const vec = exec.vec;
const SQLiteBase = @import("sqlite_base.zig").SQLiteBase;
const sqlite_init = @import("sqlite_init.zig");

const OpenSQLDatabase = @import("database/opensqldatabase.zig").OpenSQLDatabase;
const CloseSQLDatabase = @import("database/closesqldatabase.zig").CloseSQLDatabase;
const SQLError = @import("database/sqlerror.zig").SQLError;
const LastSQLRowID = @import("database/lastsqlrowid.zig").LastSQLRowID;
const CountSQLChanges = @import("database/countsqlchanges.zig").CountSQLChanges;
const SetSQLBusyTime = @import("database/setsqlbusytime.zig").SetSQLBusyTime;
const PrepareSQL = @import("statement/preparesql.zig").PrepareSQL;
const StepSQL = @import("statement/stepsql.zig").StepSQL;
const ResetSQL = @import("statement/resetsql.zig").ResetSQL;
const ClearSQLBindings = @import("statement/clearsqlbindings.zig").ClearSQLBindings;
const DisposeSQLStatement = @import("statement/disposesqlstatement.zig").DisposeSQLStatement;
const BindSQLInteger = @import("parameter/bindsqlinteger.zig").BindSQLInteger;
const BindSQLNumber = @import("parameter/bindsqlnumber.zig").BindSQLNumber;
const BindSQLText = @import("parameter/bindsqltext.zig").BindSQLText;
const BindSQLBlob = @import("parameter/bindsqlblob.zig").BindSQLBlob;
const BindSQLNull = @import("parameter/bindsqlnull.zig").BindSQLNull;
const FindSQLParameter = @import("parameter/findsqlparameter.zig").FindSQLParameter;
const CountSQLParameters = @import("parameter/countsqlparameters.zig").CountSQLParameters;
const CountSQLColumns = @import("column/countsqlcolumns.zig").CountSQLColumns;
const GetSQLColumnName = @import("column/getsqlcolumnname.zig").GetSQLColumnName;
const GetSQLColumnType = @import("column/getsqlcolumntype.zig").GetSQLColumnType;
const GetSQLInteger = @import("column/getsqlinteger.zig").GetSQLInteger;
const GetSQLNumber = @import("column/getsqlnumber.zig").GetSQLNumber;
const GetSQLText = @import("column/getsqltext.zig").GetSQLText;
const GetSQLBlob = @import("column/getsqlblob.zig").GetSQLBlob;
const ExecuteSQL = @import("statement/executesql.zig").ExecuteSQL;
const GetSQLiteVersion = @import("database/getsqliteversion.zig").GetSQLiteVersion;

/// sqlite.library's interface, as the SDK generates it from
/// sdk/fd/sqlite_lib.fd.
const interface = sdk.interface.sqlite;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("sqlite.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "sqlite.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("database/opensqldatabase.zig"),
    @embedFile("database/closesqldatabase.zig"),
    @embedFile("database/sqlerror.zig"),
    @embedFile("database/lastsqlrowid.zig"),
    @embedFile("database/countsqlchanges.zig"),
    @embedFile("database/setsqlbusytime.zig"),
    @embedFile("statement/preparesql.zig"),
    @embedFile("statement/stepsql.zig"),
    @embedFile("statement/resetsql.zig"),
    @embedFile("statement/clearsqlbindings.zig"),
    @embedFile("statement/disposesqlstatement.zig"),
    @embedFile("parameter/bindsqlinteger.zig"),
    @embedFile("parameter/bindsqlnumber.zig"),
    @embedFile("parameter/bindsqltext.zig"),
    @embedFile("parameter/bindsqlblob.zig"),
    @embedFile("parameter/bindsqlnull.zig"),
    @embedFile("parameter/findsqlparameter.zig"),
    @embedFile("parameter/countsqlparameters.zig"),
    @embedFile("column/countsqlcolumns.zig"),
    @embedFile("column/getsqlcolumnname.zig"),
    @embedFile("column/getsqlcolumntype.zig"),
    @embedFile("column/getsqlinteger.zig"),
    @embedFile("column/getsqlnumber.zig"),
    @embedFile("column/getsqltext.zig"),
    @embedFile("column/getsqlblob.zig"),
    @embedFile("statement/executesql.zig"),
    @embedFile("database/getsqliteversion.zig"),
};

fn lvoOpenSQLDatabase(base: *SQLiteBase, name: [*:0]const u8, flags: u32, code: ?*i32) callconv(.c) ?*sqlite.Database {
    return OpenSQLDatabase(base, name, flags, code);
}
fn lvoCloseSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database) callconv(.c) void {
    return CloseSQLDatabase(base, database);
}
fn lvoSQLError(base: *SQLiteBase, database: ?*sqlite.Database, message: ?*?[*:0]const u8) callconv(.c) i32 {
    return SQLError(base, database, message);
}
fn lvoLastSQLRowID(base: *SQLiteBase, database: ?*sqlite.Database) callconv(.c) i64 {
    return LastSQLRowID(base, database);
}
fn lvoCountSQLChanges(base: *SQLiteBase, database: ?*sqlite.Database) callconv(.c) i64 {
    return CountSQLChanges(base, database);
}
fn lvoSetSQLBusyTime(base: *SQLiteBase, database: ?*sqlite.Database, milliseconds: u32) callconv(.c) i32 {
    return SetSQLBusyTime(base, database, milliseconds);
}
fn lvoPrepareSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*]const u8, length: i32, statement: *?*sqlite.Statement, rest: ?*?[*]const u8) callconv(.c) i32 {
    return PrepareSQL(base, database, text, length, statement, rest);
}
fn lvoStepSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return StepSQL(base, statement);
}
fn lvoResetSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return ResetSQL(base, statement);
}
fn lvoClearSQLBindings(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return ClearSQLBindings(base, statement);
}
fn lvoDisposeSQLStatement(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) void {
    return DisposeSQLStatement(base, statement);
}
fn lvoBindSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: i64) callconv(.c) i32 {
    return BindSQLInteger(base, statement, index, value);
}
fn lvoBindSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: f64) callconv(.c) i32 {
    return BindSQLNumber(base, statement, index, value);
}
fn lvoBindSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, text: [*]const u8, length: i32) callconv(.c) i32 {
    return BindSQLText(base, statement, index, text, length);
}
fn lvoBindSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, data: ?*const anyopaque, length: i32) callconv(.c) i32 {
    return BindSQLBlob(base, statement, index, data, length);
}
fn lvoBindSQLNull(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32) callconv(.c) i32 {
    return BindSQLNull(base, statement, index);
}
fn lvoFindSQLParameter(base: *SQLiteBase, statement: ?*sqlite.Statement, name: [*:0]const u8) callconv(.c) i32 {
    return FindSQLParameter(base, statement, name);
}
fn lvoCountSQLParameters(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return CountSQLParameters(base, statement);
}
fn lvoCountSQLColumns(base: *SQLiteBase, statement: ?*sqlite.Statement) callconv(.c) i32 {
    return CountSQLColumns(base, statement);
}
fn lvoGetSQLColumnName(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) ?[*:0]const u8 {
    return GetSQLColumnName(base, statement, column);
}
fn lvoGetSQLColumnType(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) i32 {
    return GetSQLColumnType(base, statement, column);
}
fn lvoGetSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) i64 {
    return GetSQLInteger(base, statement, column);
}
fn lvoGetSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) callconv(.c) f64 {
    return GetSQLNumber(base, statement, column);
}
fn lvoGetSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) callconv(.c) ?[*:0]const u8 {
    return GetSQLText(base, statement, column, length);
}
fn lvoGetSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) callconv(.c) ?*const anyopaque {
    return GetSQLBlob(base, statement, column, length);
}
fn lvoExecuteSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*:0]const u8, hook: ?*utility.Hook) callconv(.c) i32 {
    return ExecuteSQL(base, database, text, hook);
}
fn lvoGetSQLiteVersion(base: *SQLiteBase) callconv(.c) [*:0]const u8 {
    return GetSQLiteVersion(base);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(sqlite_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoOpenSQLDatabase),
    vec(lvoCloseSQLDatabase),
    vec(lvoSQLError),
    vec(lvoLastSQLRowID),
    vec(lvoCountSQLChanges),
    vec(lvoSetSQLBusyTime),
    vec(lvoPrepareSQL),
    vec(lvoStepSQL),
    vec(lvoResetSQL),
    vec(lvoClearSQLBindings),
    vec(lvoDisposeSQLStatement),
    vec(lvoBindSQLInteger),
    vec(lvoBindSQLNumber),
    vec(lvoBindSQLText),
    vec(lvoBindSQLBlob),
    vec(lvoBindSQLNull),
    vec(lvoFindSQLParameter),
    vec(lvoCountSQLParameters),
    vec(lvoCountSQLColumns),
    vec(lvoGetSQLColumnName),
    vec(lvoGetSQLColumnType),
    vec(lvoGetSQLInteger),
    vec(lvoGetSQLNumber),
    vec(lvoGetSQLText),
    vec(lvoGetSQLBlob),
    vec(lvoExecuteSQL),
    vec(lvoGetSQLiteVersion),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
}
