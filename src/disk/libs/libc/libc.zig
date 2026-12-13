// SPDX-License-Identifier: MIT
//! libc.library: the C library's calls on what PowerOS has, for programs
//! and libraries written in C. It lives in LIBS:, on the 64-bit machines.
//!
//! **Every opener has a base of its own** (`libc_init.zig`): Open makes a
//! copy of the base with the same jump table, as bsdsocket.library does,
//! and in it the opener's errno, its heap - an exec pool (`memory/`) -,
//! its streams (`stdio/`) and its random sequence. Close writes every
//! stream out, closes the files the opener left open and gives the pool
//! back whole: a C program that ends without clearing up leaves nothing.
//!
//! **What the calls rest on.** `malloc` is the pool with a header in
//! front of each block. A stream is a dos file handle, and dos does the
//! buffering (`FRead`, `FWrite`, `SetVBuf`, `Flush`). dos's error codes
//! become errno's (`context/_errno.zig`). Text is bytes; where a call has
//! to know what a character is, it is UTF-8.
//!
//! **A C program never sees the base.** The SDK's start
//! (`sdk/libc/start.zig`) opens the library, and its stubs
//! (`sdk/libc/stubs.zig`) are the C names - `strlen`, `fopen` - each a
//! call through the jump table with the base in front. What takes a
//! `va_list` is in the program, in C (`sdk/libc/variadic.c`), and hands
//! the library a function that fetches the arguments one by one
//! (`sdk.libc.Arguments`): the shape of a `va_list` is the compiler's
//! business on each architecture, not the library's.
//!
//! **Every call of the C library is here**, the smallest too (`isdigit`,
//! `abs`): nothing of it is linked into a program. What a program does
//! carry is what a library cannot do for it - its entry, the jump out
//! of it that `exit` is, `setjmp` and `longjmp`, and those few lines
//! around a `va_list`.
//!
//! The jump table is libc_lvo.zig, the ROM tag, init, Open, Close and
//! Expunge libc_init.zig, the two bases libc_base.zig. Each call is a
//! file under its area: `context/` (the opener's errno, standard streams
//! and argv, what `atexit` keeps, the lines a program's end says),
//! `memory/` (the heap), `string/` (strings and blocks of bytes),
//! `ctype/` (what a character is), `stdlib/` (numbers read, whole
//! numbers, sorting, searching, random numbers, the environment) and
//! `stdio/` (streams and formatting). A file whose
//! name begins with `_` is an area's own code, shared by its calls.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const libc_init = @import("libc_init.zig");

comptime {
    _ = &libc_init.libc_library_tag;
}

/// The ROM tag, for the host tests that make the library from it.
pub const libc_library_tag = libc_init.libc_library_tag;

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{libc_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [libc_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = libc_init.LIBRARY_VERSION_STRING.*;
