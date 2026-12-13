// SPDX-License-Identifier: MIT
//! What every host test of libc.library stands on: the ROM's exec,
//! utility and dos, a process with a RAM disk behind WORK:, and the
//! library made from its ROM tag and opened by that process - so the
//! test is an opener, with a base of its own.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const libc = sdk.libc;
const host = @import("host_rom");
const kexec = host.exec;
const libc_init = @import("../libc_init.zig");

const testing = std.testing;
pub const LibCBase = sdk.interface.libc.LibCBase;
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

/// Memory lent to exec for the test, beside the 128 KiB every host test
/// has: the library's table, an opener's heap and the network stack do
/// not all fit in those.
var lent: [256 * 1024]u8 align(16) = undefined;

/// exec, utility and dos, a process with WORK: behind it, and
/// libc.library made and opened.
pub const Rig = struct {
    db: *host.dos.DosBase,
    /// `lent`, as exec has it.
    region: *exec.MemHeader = undefined,
    proc: dos.Process = .{},
    saved: ?*kexec.Task = null,
    library: *exec.Library = undefined,
    /// The test's own base.
    lb: *LibCBase = undefined,
    /// dos.library, for what a test sets up and looks at beside the
    /// library.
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
        const made = kexec.InitResident(kexec.SysBase, &libc_init.libc_library_tag, null) orelse return error.NoLibrary;
        rig.library = @ptrCast(@alignCast(made));
        rig.lb = try rig.open();
    }

    /// Another opener's base: the library opened once more.
    pub fn open(rig: *Rig) !*LibCBase {
        _ = rig;
        return @ptrCast(kexec.SysBase.iface().OpenLibrary(libc.LIBCNAME, 1) orelse return error.NoBase);
    }

    /// The library closed and expunged, and everything given back.
    pub fn deinit(rig: *Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.lb.lib());
        _ = sys.RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, libc.LIBCNAME) == null);
        Disk.disk.deinit();
        kexec.SysBase.cpu().this_task = rig.saved.?;
        try host.dos.testTearDown(rig.db);
        // Nothing of the lent memory is still held.
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        kexec.SysBase.iface().Remove(&rig.region.node);
        kexec.deinit();
    }
};
