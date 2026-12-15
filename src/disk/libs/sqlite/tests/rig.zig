// SPDX-License-Identifier: MIT
//! What every host test of sqlite.library stands on: the ROM's exec,
//! utility and dos, a process with a RAM disk behind WORK:, libc.library
//! made from its ROM tag - SQLite's C calls go to it - and sqlite.library
//! made from its own and opened by that process.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const sqlite = sdk.sqlite;
const host = @import("host_rom");
const kexec = host.exec;
const libc_library = @import("libc_library");
const sqlite_init = @import("../sqlite_init.zig");

const testing = std.testing;
pub const SQLiteBase = sdk.interface.sqlite.SQLiteBase;
pub const DosBase = sdk.interface.dos.DosBase;

/// The RAM disk behind WORK:, answering the test process's packets.
const Disk = struct {
    var port: exec.MsgPort = undefined;
    var disk: host.ram.RamDisk = undefined;
    var dl: *DosBase = undefined;

    fn wait(proc: *dos.Process, sys: *sdk.interface.exec.ExecBase) callconv(.c) *exec.Message {
        const pkt = dos.DosPacket.fromMessage(sys.GetMsg(&port).?);
        const reply = disk.answer(pkt);
        dl.ReplyPkt(pkt, reply.res1, reply.res2);
        return sys.GetMsg(&proc.msg_port).?;
    }
};

/// Memory lent to exec for the test: each database has a stack of a
/// megabyte, and SQLite's page cache besides.
var lent: [8 * 1024 * 1024]u8 align(16) = undefined;

pub const Rig = struct {
    db: *host.dos.DosBase,
    region: *exec.MemHeader = undefined,
    proc: dos.Process = .{},
    saved: ?*kexec.Task = null,
    libc: *exec.Library = undefined,
    library: *exec.Library = undefined,
    sl: *SQLiteBase = undefined,
    dl: *DosBase = undefined,

    pub fn init(rig: *Rig) !void {
        rig.* = .{ .db = try host.dos.testSetUp() };
        rig.region = kexec.SysBase.iface().AddMemList(lent.len, exec.MEMF_ANY, 0, &lent, "lent").?;
        rig.proc.task.node.name = "test process";
        host.dos_process.initMsgPort(&rig.proc);
        rig.saved = kexec.SysBase.cpu().this_task;
        kexec.SysBase.cpu().this_task = &rig.proc.task;
        const dl = host.dos.testBase(rig.db);
        rig.dl = dl;
        Disk.dl = dl;
        Disk.port = .{ .flags = exec.PA_IGNORE };
        Disk.port.msg_list.init(.message);
        Disk.disk = try host.ram.RamDisk.init(rig.db.sys_base, dl, rig.db.utility_base, &Disk.port);
        const node = dl.MakeDosEntry("WORK", dos.DLT_DEVICE).?;
        node.task = &Disk.port;
        try testing.expect(dl.AddDosEntry(node));
        rig.proc.pkt_wait = &Disk.wait;
        const libc_made = kexec.InitResident(kexec.SysBase, &libc_library.libc_library_tag, null) orelse return error.NoLibC;
        rig.libc = @ptrCast(@alignCast(libc_made));
        const made = kexec.InitResident(kexec.SysBase, &sqlite_init.sqlite_library_tag, null) orelse return error.NoLibrary;
        rig.library = @ptrCast(@alignCast(made));
        rig.sl = @ptrCast(kexec.SysBase.iface().OpenLibrary(sqlite.SQLITENAME, 1) orelse return error.NoBase);
    }

    /// The library closed and expunged, libc.library after it, and
    /// everything given back.
    pub fn deinit(rig: *Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.sl.lib());
        _ = sys.RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, sqlite.SQLITENAME) == null);
        _ = sys.RemLibrary(rig.libc);
        Disk.disk.deinit();
        kexec.SysBase.cpu().this_task = rig.saved.?;
        try host.dos.testTearDown(rig.db);
        // Nothing of the lent memory is still held.
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        kexec.SysBase.iface().Remove(&rig.region.node);
        kexec.deinit();
    }

    /// A database on WORK:, opened to be read and written and made when it
    /// is not there.
    pub fn open(rig: *Rig, name: [*:0]const u8) !*sqlite.Database {
        var code: i32 = -1;
        const db = rig.sl.OpenSQLDatabase(name, 0, &code) orelse return error.NoDatabase;
        try testing.expectEqual(sqlite.SQLITE_OK, code);
        return db;
    }

    /// Every statement of `text` run, none of them failing.
    pub fn run(rig: *Rig, db: *sqlite.Database, text: [*:0]const u8) !void {
        const answer = rig.sl.ExecuteSQL(db, text, null);
        if (answer != sqlite.SQLITE_OK) {
            var message: ?[*:0]const u8 = null;
            _ = rig.sl.SQLError(db, &message);
            std.debug.print("{s}: {d} {s}\n", .{ text, answer, message orelse "" });
        }
        try testing.expectEqual(sqlite.SQLITE_OK, answer);
    }

    /// The whole number in the first column of `text`'s first row.
    pub fn integer(rig: *Rig, db: *sqlite.Database, text: [*:0]const u8) !i64 {
        const sl = rig.sl;
        var statement: ?*sqlite.Statement = null;
        try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, text, sqlite.SQL_TERMINATED, &statement, null));
        defer sl.DisposeSQLStatement(statement);
        try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
        return sl.GetSQLInteger(statement, 0);
    }

    /// The text in the first column of `text`'s first row is `wanted`.
    pub fn expectText(rig: *Rig, db: *sqlite.Database, text: [*:0]const u8, wanted: []const u8) !void {
        const sl = rig.sl;
        var statement: ?*sqlite.Statement = null;
        try testing.expectEqual(sqlite.SQLITE_OK, sl.PrepareSQL(db, text, sqlite.SQL_TERMINATED, &statement, null));
        defer sl.DisposeSQLStatement(statement);
        try testing.expectEqual(sqlite.SQLITE_ROW, sl.StepSQL(statement));
        try testing.expectEqualStrings(wanted, std.mem.span(sl.GetSQLText(statement, 0, null).?));
    }
};
