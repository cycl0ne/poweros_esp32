// SPDX-License-Identifier: MIT
//! What is linked into everything that carries C code, beside the C
//! itself: the module `crt` (`addProgram` makes it whenever a program has
//! C sources). It holds no call of the C library - those are all in
//! libc.library - but the two things a library cannot hold for a
//! program:
//!
//! - `stubs`: the C names. C code calls `strlen`; the library's call
//!   wants its base in front. Each name is a jump through the library's
//!   table, made from the interface at compile time, and `stubs.use`
//!   says which base they go through.
//! - `setjmp`: `setjmp` and `longjmp`, which work on their caller's own
//!   frame and so can be behind no jump table.
//!
//! Beside this module, in C: `variadic.c`, the `printf` family, since
//! only the function that was handed `...` can take a `va_list` of it.
//! It hands the library's formatter a function that fetches the
//! arguments one by one.
//!
//! **Who uses it.** A C program's root is the SDK's start (`start.zig`),
//! which opens libc.library, hands its base to `stubs.use` and calls
//! `main`. A library of Zig's that carries C code imports this module
//! itself, opens libc.library in its init - one base for all of its
//! callers - and calls `stubs.use` with it; what ends a program (`exit`,
//! `abort`, `_Exit`, `assert`'s failure) is the start's and not here, so
//! such a library says itself what those mean in it.
//!
//! Everything here is exported under its C name and kept by the linker
//! only where something calls it.

pub const stubs = @import("stubs.zig");
pub const setjmp = @import("setjmp.zig");
/// The C names of sqlite.library's calls: a C program's, not a
/// library's - sqlite.library has SQLite itself under those names - so
/// nothing here refers to it, and only the start of a C program does.
pub const sqlite3 = @import("sqlite3.zig");

comptime {
    _ = stubs;
    _ = setjmp;
}
