// SPDX-License-Identifier: MIT
//! sqlite.library's ROM tag, its init and its Expunge. Open and Close are
//! exec's standard ones: every opener shares the one base, as every
//! connection shares the one SQLite.
//!
//! The init opens what SQLite runs on - dos.library for its files,
//! utility.library for the clock's zone, libc.library for the C calls it
//! makes beyond those (the stubs are given the library's base: one for
//! all callers) - gives SQLite exec's memory and semaphores, and starts it
//! (`sqlite3_initialize`, which registers the VFS of `vfs/`). What the
//! init allocates is the system's: it outlives the task that happened to
//! open the library first. The Expunge stops SQLite and closes the three.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const c = @import("_c.zig");
const _base = @import("sqlite_base.zig");
const SQLiteBase = _base.SQLiteBase;
const sqlite_lvo = @import("sqlite_lvo.zig");
const _memory = @import("_memory.zig");
const _mutex = @import("_mutex.zig");
const crt = @import("crt");

comptime {
    // What sqlite3_initialize calls of a system it does not know: the
    // VFS's `sqlite3_os_init` and `sqlite3_os_end`.
    _ = @import("vfs/_vfs.zig");
}

pub const LIBRARY_NAME = sdk.sqlite.SQLITENAME;
pub const LIBRARY_VERSION = 1;
// 0: SQLite 3.49.1 in a library: its databases on dos's files, locked by
//    dos's record locks, its memory exec's, its mutexes exec's
//    semaphores, each database's calls on a stack of its own.
// 1: SQLite's C API under its own names, for C programs through
//    sqlite3.h; the caller's SQL functions and collations through hooks,
//    a database copied whole, blobs read and written in place. The
//    handles are SQLite's own.
pub const LIBRARY_REVISION = 1;
const BUILD_DATE = "15.12.2026";
pub const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// utility.library's DateToUtc, which the clock is read through, is 1.3's.
const utility_revision = 3;

/// The base filled in and SQLite started; null when a library it needs
/// is not there or SQLite cannot start.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    const base = _base.sqliteBase(lib);
    sys_base.BeginSystemMemory();
    defer sys_base.EndSystemMemory();
    const dos_lib = sys_base.OpenLibrary(sdk.dos.DOSNAME, 1) orelse return null;
    const utility_lib = sys_base.OpenLibrary(sdk.utility.UTILITYNAME, 1) orelse {
        sys_base.CloseLibrary(dos_lib);
        return null;
    };
    const libc_lib = sys_base.OpenLibrary(sdk.libc.LIBCNAME, 1) orelse {
        sys_base.CloseLibrary(utility_lib);
        sys_base.CloseLibrary(dos_lib);
        return null;
    };
    // The stubs jump through the table this SDK has; utility's clock
    // call came with 1.3.
    if ((libc_lib.version == 1 and libc_lib.revision < sdk.libc.REVISION) or
        (utility_lib.version == 1 and utility_lib.revision < utility_revision))
    {
        closeAll(sys_base, dos_lib, utility_lib, libc_lib);
        return null;
    }
    const header = lib.*;
    base.* = .{
        .lib = header,
        .sys_base = sys_base,
        .seg_list = seg_list,
        .dos = @ptrCast(dos_lib),
        .utility = @ptrCast(utility_lib),
        .libc = @ptrCast(libc_lib),
    };
    lib.revision = LIBRARY_REVISION;
    _base.the = base;
    crt.stubs.use(base.libc);
    if (c.sqlite3_config(c.SQLITE_CONFIG_MALLOC, &_memory.methods) != c.SQLITE_OK or
        c.sqlite3_config(c.SQLITE_CONFIG_MUTEX, &_mutex.methods) != c.SQLITE_OK or
        c.sqlite3_initialize() != c.SQLITE_OK)
    {
        closeAll(sys_base, dos_lib, utility_lib, libc_lib);
        return null;
    }
    return lib;
}

fn closeAll(sys: *ExecBase, dos_lib: *exec.Library, utility_lib: *exec.Library, libc_lib: *exec.Library) void {
    sys.CloseLibrary(libc_lib);
    sys.CloseLibrary(utility_lib);
    sys.CloseLibrary(dos_lib);
}

/// The library goes when nobody has it open: SQLite stopped, the three
/// libraries closed, the base freed, and the file it was loaded from
/// handed back.
fn expunge(lib: *exec.Library) callconv(.c) ?*anyopaque {
    if (lib.open_cnt != 0) {
        lib.flags |= exec.LIBF_DELEXP;
        return null;
    }
    const base = _base.sqliteBase(lib);
    const sys = base.sys_base;
    const seg_list = base.seg_list;
    _ = c.sqlite3_shutdown();
    closeAll(sys, base.dos.lib(), base.utility.lib(), base.libc.lib());
    sys.DetachLibrary(lib);
    const start: *anyopaque = @ptrFromInt(@intFromPtr(lib) - lib.neg_size);
    sys.FreeMem(start, @as(usize, lib.neg_size) + lib.pos_size);
    return seg_list;
}

pub const expungeVector = expunge;

const init_table = exec.InitTable{
    .data_size = @sizeOf(SQLiteBase),
    .vectors = &sqlite_lvo.vectors,
    .vector_count = sqlite_lvo.vectors.len,
    .init = &init,
};

/// AUTOINIT: the library is in LIBS:, and is made when it is first
/// opened - ramlib loads the file and hands this tag to InitResident. In
/// `.resident`, which program.ld KEEPs.
pub export const sqlite_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &sqlite_library_tag,
    .flags = exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 0,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
