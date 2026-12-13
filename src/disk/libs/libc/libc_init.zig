// SPDX-License-Identifier: MIT
//! libc.library's ROM tag, its init, and the Open, Close and Expunge that
//! give each opener a base of its own.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const libc = sdk.libc;
const ExecBase = sdk.interface.exec.ExecBase;
const _base = @import("libc_base.zig");
const RootBase = _base.RootBase;
const LibCBase = _base.LibCBase;
const libc_lvo = @import("libc_lvo.zig");
const _heap = @import("memory/_heap.zig");
const _stream = @import("stdio/_stream.zig");
const _time = @import("time/_time.zig");
const _fd = @import("posix/_fd.zig");

pub const LIBRARY_NAME = libc.LIBCNAME;
pub const LIBRARY_VERSION = 1;
pub const LIBRARY_REVISION = libc.REVISION;
const BUILD_DATE = "13.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The dos.library 1.x the library needs at least.
const dos_revision = 31;

/// The library's own base filled in, and dos.library opened for every
/// opener to come. Null, and the library is not made, when dos.library
/// is older than 1.31.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const root = _base.rootBase(lib);
    const header = lib.*;
    root.* = .{ .lib = header, .sys_base = sys_base, .seg_list = seg_list };
    lib.revision = LIBRARY_REVISION;
    const dos_lib = sys_base.OpenLibrary(sdk.dos.DOSNAME, 1) orelse return null;
    // DropArgStr, which `libc_arguments` calls, is dos.library 1.31's.
    if (dos_lib.version == 1 and dos_lib.revision < dos_revision) {
        sys_base.CloseLibrary(dos_lib);
        return null;
    }
    root.dos = @ptrCast(dos_lib);
    return lib;
}

/// A base of the opener's own: the same jump table, and behind it the
/// opener's errno, heap and streams. It runs on the opener's task, so
/// the standard streams are that process's Input() and Output(). Null
/// when there is no memory. The base is on no list, which is how
/// CloseLibrary knows to leave it to `close`.
fn open(lib: *exec.Library, version: u32) callconv(.c) ?*exec.Library {
    _ = version;
    const root = _base.rootBase(lib);
    const sys = root.sys_base;
    const task = sys.FindTask(null) orelse return null;
    const copy = sys.MakeLibrary(&libc_lvo.vectors, libc_lvo.vectors.len, @sizeOf(LibCBase), null, null) orelse return null;
    const base = _base.libcBase(copy);
    var header = copy.*;
    header.node.name = lib.node.name;
    header.version = lib.version;
    header.revision = lib.revision;
    header.id_string = lib.id_string;
    header.open_cnt = 1;
    base.* = .{ .lib = header, .root = root, .sys_base = sys, .dos = root.dos.?, .task = task };
    if (!_heap.create(base)) return freeCopy(base);
    _stream.openStandard(base);
    _time.open(base);
    _fd.openStandard(base);
    lib.open_cnt += 1;
    lib.flags &= ~exec.LIBF_DELEXP;
    return copy;
}

fn freeCopy(base: *LibCBase) ?*exec.Library {
    const lib = &base.lib;
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    base.sys_base.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return null;
}

/// An opener's base taken down: its streams written out and closed, its
/// heap given back whole, and the base freed. CloseLibrary holds nothing
/// for it - the base is on no list - so the library's count is changed
/// under the library's own lock here, and the last close of a library
/// marked for expunging expunges it through RemLibrary.
fn close(lib: *exec.Library) callconv(.c) ?*anyopaque {
    // The library itself rather than an opener's base: nobody holds it,
    // and a count that was never raised is not lowered.
    if (lib.node.pred != null) return null;
    const base = _base.libcBase(lib);
    const root = base.root;
    const sys = base.sys_base;
    _fd.closeAll(base);
    _stream.closeAll(base);
    _time.close(base);
    @import("signal/_signal.zig").close(base);
    @import("context/_more.zig").close(base);
    _heap.destroy(base);
    _ = freeCopy(base);
    sys.ObtainSemaphore(&root.lib.lock);
    root.lib.open_cnt -= 1;
    const marked = root.lib.open_cnt == 0 and root.lib.flags & exec.LIBF_DELEXP != 0;
    sys.ReleaseSemaphore(&root.lib.lock);
    if (marked) return sys.RemLibrary(&root.lib);
    return null;
}

/// The library goes when nobody has it open: dos.library closed, the
/// base freed, and the file it was loaded from handed back.
fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const root = _base.rootBase(lib);
    const sys = root.sys_base;
    const seg_list = root.seg_list;
    if (root.dos) |dos| sys.CloseLibrary(dos.lib());
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const openVector = open;
pub const closeVector = close;
pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(RootBase),
    .vectors = &libc_lvo.vectors,
    .vector_count = libc_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const libc_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &libc_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
