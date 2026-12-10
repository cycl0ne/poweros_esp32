// SPDX-License-Identifier: MPL-2.0
//! ramlib.library's ROM tag, and the init routine it names: dos opened,
//! the loading process started, and the module put in front of exec's
//! three open calls.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const ExecBase = sdk.interface.exec.ExecBase;
const ramlib = @import("ramlib.zig");
const ramlib_lvo = @import("ramlib_lvo.zig");
const RamLibBase = @import("ramlib_base.zig").RamLibBase;
const server = ramlib.server;
const openLibrary = ramlib.openLibrary;
const openDevice = ramlib.openDevice;
const openResource = ramlib.openResource;

pub const LIBRARY_NAME = "ramlib.library";
pub const LIBRARY_VERSION = 1;
pub const LIBRARY_REVISION = 7;
const BUILD_DATE = "10.12.2026";
const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// What the process is called, and its stack: LoadSeg reads a file through
/// a handler, which is the deepest this goes; as every task's, 16 KiB on
/// the 32-bit chips, 32 KiB on the 64-bit ones.
const PROCESS_NAME = "ramlib";
const PROCESS_STACK = 4096 * @sizeOf(usize);

fn ramLibBase(lib: *exec.Library) *RamLibBase {
    return @fieldParentPtr("lib", lib);
}

/// LibInit: dos is on the list by now - its own init is what starts the
/// after-DOS residents - so this can open it, start its process and step
/// in front of exec.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    _ = seg_list;
    const rlb = ramLibBase(lib);
    lib.revision = LIBRARY_REVISION;
    rlb.sys_base = sys_base;
    rlb.dos_base = @ptrCast(sys_base.OpenLibrary(dos.DOSNAME, 0) orelse return null);
    sys_base.NewList(&rlb.loaded);
    sys_base.NewList(&rlb.loading);
    sys_base.InitSemaphore(&rlb.lock);
    sys_base.InitLock(&rlb.notes_lock, "ramlib notes", exec.LOCKORDER_DRIVER, 0);

    // The process is handed the base as its tc_UserData, there before it
    // first runs.
    const tag_list = [_]sdk.utility.TagItem{
        .{ .tag = dos.NP_Entry, .data = @intFromPtr(&server) },
        .{ .tag = dos.NP_Name, .data = @intFromPtr(PROCESS_NAME) },
        .{ .tag = dos.NP_StackSize, .data = PROCESS_STACK },
        .{ .tag = dos.NP_Priority, .data = 0 },
        .{ .tag = dos.NP_UserData, .data = @intFromPtr(rlb) },
        .{},
    };
    // The process makes its port before this returns: a resident that
    // starts after this one, on a task, asks the process for a module at
    // once.
    const signal = sys_base.AllocSignal(-1);
    if (signal >= 0) {
        rlb.starter = sys_base.FindTask(null);
        rlb.start_signal = @as(u32, 1) << @intCast(signal);
    }
    rlb.process = rlb.dos_base.CreateNewProc(&tag_list);
    if (rlb.process == null) {
        if (signal >= 0) sys_base.FreeSignal(signal);
        sys_base.CloseLibrary(&rlb.dos_base.lib().*);
        return null;
    }
    if (signal >= 0) {
        _ = sys_base.Wait(rlb.start_signal);
        sys_base.FreeSignal(signal);
    }

    patch(rlb);
    sdk.exec.kprintf(sys_base, "ramlib.library: in front of OpenLibrary, OpenDevice and OpenResource\n", .{});
    return lib;
}

/// In front of exec's three open calls, once the process is there to do
/// the loading. Nothing else is touched: closing is exec's own business, and
/// exec hands the segments of a module that went to UnLoadModule, through
/// the same base. A replaced vector is called with exec's arguments on
/// whatever task is opening something, so the base it needs is kept where
/// exec is: `SetRamLib`, set with the patch.
fn patch(rlb: *RamLibBase) void {
    const sys = rlb.sys_base;
    const base: *exec.Library = @ptrCast(@alignCast(sys));
    sys.SetRamLib(@ptrCast(rlb));
    // Each old vector kept before the new one goes in: an opener on the
    // other core may call the new one the moment it is there.
    rlb.old_open_library = base.vector(*const anyopaque, sdk.interface.exec.LVO.OpenLibrary);
    _ = sys.SetFunction(base, sdk.interface.exec.LVO.OpenLibrary, @ptrCast(&openLibrary));
    rlb.old_open_device = base.vector(*const anyopaque, sdk.interface.exec.LVO.OpenDevice);
    _ = sys.SetFunction(base, sdk.interface.exec.LVO.OpenDevice, @ptrCast(&openDevice));
    rlb.old_open_resource = base.vector(*const anyopaque, sdk.interface.exec.LVO.OpenResource);
    _ = sys.SetFunction(base, sdk.interface.exec.LVO.OpenResource, @ptrCast(&openResource));
}

const init_table = exec.InitTable{
    .data_size = @sizeOf(RamLibBase),
    .vectors = &ramlib_lvo.vectors,
    .vector_count = ramlib_lvo.vectors.len,
    .init = &init,
};

/// After dos, which it opens and cannot live without, and last among the
/// after-DOS residents: anything else there may want a library of its own,
/// and by then this is in place to find it.
pub export const ramlib_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &ramlib_library_tag,
    .flags = exec.RTF_AFTERDOS | exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = -100,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
