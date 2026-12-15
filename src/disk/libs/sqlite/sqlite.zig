// SPDX-License-Identifier: MIT
//! sqlite.library: SQLite's databases, opened by any task and read and
//! written by SQL. It lives in LIBS:, on the 64-bit machines.
//!
//! SQLite itself is compiled in - its amalgamation, `sqlite3.c` 3.49.1,
//! unchanged, fetched by scripts/fetch-sqlite.sh - built for a system it
//! does not know (SQLITE_OS_OTHER), and given in Zig what its Unix layer
//! would give it: its files on dos.library (`vfs/_vfs.zig`), its memory
//! from exec (`_memory.zig`), its mutexes as exec's semaphores
//! (`_mutex.zig`). The C calls it makes beyond those - `memcmp`,
//! `strlen` and their kin, `localtime` - go to libc.library through the
//! SDK's stubs (the module `crt`), with the library's one base.
//!
//! Each call is the function of SQLite's C API its contract names,
//! made under the database's semaphore and on the database's own stack
//! (`_database.zig`). The jump table is sqlite_lvo.zig, the ROM tag,
//! init and expunge sqlite_init.zig, the base sqlite_base.zig. Each call
//! is a file under its area: `database/` (opened, closed, asked about),
//! `statement/` (compiled, run, given back, and `ExecuteSQL`),
//! `parameter/` (bound) and `column/` (read).

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const sqlite_init = @import("sqlite_init.zig");

comptime {
    _ = &sqlite_init.sqlite_library_tag;
    _ = @import("crt");
}

/// The ROM tag, for the host tests that make the library from it.
pub const sqlite_library_tag = sqlite_init.sqlite_library_tag;

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{sqlite_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [sqlite_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = sqlite_init.LIBRARY_VERSION_STRING.*;
