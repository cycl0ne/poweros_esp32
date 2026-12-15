// SPDX-License-Identifier: MIT
//! sqlite.library's base, shared by every opener: exec's Library header,
//! what it was loaded from, and the libraries SQLite runs on - opened by
//! the init, closed at the expunge.
//!
//! SQLite's callbacks - its memory, its mutexes, its files - are given no
//! base, so the one base is also kept where they find it (`the`): the
//! library is loaded once, and so is SQLite in it.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const LibCBase = sdk.interface.libc.LibCBase;

pub const SQLiteBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// What LoadSeg made, handed back at the expunge.
    seg_list: ?*anyopaque = null,
    /// The files and the clock.
    dos: *DosBase,
    /// The clock's zone taken off: dos keeps local time, SQLite asks for
    /// UTC.
    utility: *UtilityBase,
    /// The C library's calls SQLite makes beyond what the library gives
    /// it (`mem*`, `str*`, `localtime`): one base, the library's.
    libc: *LibCBase,
};

pub fn sqliteBase(lib: *exec.Library) *SQLiteBase {
    return @fieldParentPtr("lib", lib);
}

/// The base, for SQLite's callbacks. Set by the init, before SQLite is
/// started.
pub var the: *SQLiteBase = undefined;
