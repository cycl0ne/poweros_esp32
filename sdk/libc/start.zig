// SPDX-License-Identifier: MIT
//! The start of a C program: what dos runs when it runs one, and what
//! runs `main`. `addCProgram` makes this file the root of every program
//! in C; the C sources are linked to it.
//!
//! It holds what a library cannot do for a program - being its entry,
//! and leaving it - and nothing else: every call of the C library, the
//! arguments and the handlers of `atexit` among them, is libc.library's.
//!
//! **Before `main`.** `_program_entry` opens libc.library (version 1) -
//! the program's own base, with its errno, heap and streams - and hands
//! it to the stubs (`crt.stubs.use`). The library makes the argument
//! line into `argv` (`libc_arguments`). Then `main` runs on a stack of
//! its own, made by exec's `NewStackRun`: C code counts on more stack
//! than a command gets from the shell. 256 KiB
//! (`sdk.libc.stack_default`) unless the program defines
//! `unsigned long __stack_size` with another size.
//!
//! **Leaving.** `main` returning is `exit` with what it returned.
//! `exit` has the library call what `atexit` was handed and jumps back
//! (`longjmp`) to the place kept just above `main` on that same stack -
//! so `NewStackRun` itself returns as any call does and frees its stack.
//! The jump is why these four are here: it goes back into a frame of
//! the program's. The `setjmp` and the `longjmp` are in C (`start.c`'s
//! `__libc_catch` and `__libc_leave`). `_Exit` jumps without the
//! handlers. `abort` and a failed `assert` have the library say a line
//! on the standard error stream and leave as `_Exit(EXIT_FAILURE)` does:
//! with dos's RETURN_FAIL, 20.
//!
//! **After it**, `CloseLibrary`: libc.library writes every stream out,
//! closes what the program left open and gives its whole heap back -
//! `argv` with it. The code handed to `exit`, or returned by `main`, goes
//! to the shell as it is.
//!
//! If libc.library cannot be opened there is no stream to say so on: the
//! line goes to the debug output (`kprintf`), and the code is 20.

const sdk = @import("sdk");
const crt = @import("crt");
const libc = sdk.libc;
const stubs = crt.stubs;
const JmpBuf = crt.setjmp.JmpBuf;
const ExecBase = sdk.interface.exec.ExecBase;

/// The program.
extern fn main(argc: c_int, argv: [*]?[*:0]u8) callconv(.c) c_int;

/// `start.c`: runs `code`; 0 when it returned, 1 when it was left
/// through `__libc_leave` with the same `leave`.
extern fn __libc_catch(leave: *JmpBuf, code: *const fn () callconv(.c) void) callconv(.c) c_int;
extern fn __libc_leave(leave: *JmpBuf) callconv(.c) noreturn;

/// What the start keeps for the program while it runs.
const Run = struct {
    argc: c_int = 0,
    argv: [*]?[*:0]u8 = undefined,
    /// Where `exit` jumps to.
    leave: JmpBuf = @splat(0),
    /// What goes to the shell.
    code: c_int = 0,
    /// Whether `main` was reached: a stack that could not be made leaves
    /// this false.
    entered: bool = false,
};

var run: Run = .{};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    // A program kept in memory and run again starts as it did the first
    // time.
    run = .{};
    const lib = sys.OpenLibrary(libc.LIBCNAME, 1) orelse {
        sdk.exec.kprintf(sys, "a C program cannot open %s version 1\n", .{libc.LIBCNAME});
        return libc.EXIT_FAILURE;
    };
    defer sys.CloseLibrary(lib);
    // The stubs jump through the table this SDK has: an older library
    // has fewer calls, and others behind the same places.
    if (lib.version == 1 and lib.revision < libc.REVISION) {
        sdk.exec.kprintf(sys, "a C program built for %s 1.%ld cannot run on 1.%ld\n", .{ libc.LIBCNAME, @as(usize, libc.REVISION), @as(usize, lib.revision) });
        return libc.EXIT_FAILURE;
    }
    const base: *stubs.LibCBase = @ptrCast(lib);
    stubs.use(base);
    // sqlite.library, opened by the first call of a C name of SQLite's
    // (sqlite3.h) and closed after `main`.
    crt.sqlite3.prepare(sys);
    defer crt.sqlite3.release();
    // The way out, for a signal's default action (libc.library 1.1).
    base.libc_way_out(&_Exit);
    // POSIX's paths, for a program that defines `__posix_paths` (1.2).
    if (posixPaths()) _ = base.libc_posix_paths(1);

    run.argv = base.libc_arguments(args, len, &run.argc) orelse {
        base.libc_complain("no memory for the arguments");
        return libc.EXIT_FAILURE;
    };
    _ = sys.NewStackRun(&onStack, null, stackSize());
    if (!run.entered) {
        base.libc_complain("no memory for the stack");
        return libc.EXIT_FAILURE;
    }
    return run.code;
}

/// The stack `main` gets, in bytes: the program's `__stack_size`, or the
/// default for the 0 that `start.c` has when the program names none.
fn stackSize() u32 {
    const named = @extern(*const c_ulong, .{ .name = "__stack_size", .visibility = .hidden, .relocation = .pcrel }).*;
    if (named == 0) return libc.stack_default;
    return @intCast(@min(named, 0xFFFF_FFFF));
}

/// Whether the program defines `int __posix_paths` as not 0: `start.c`
/// has the 0 of a program that says nothing.
fn posixPaths() bool {
    return @extern(*const c_int, .{ .name = "__posix_paths", .visibility = .hidden, .relocation = .pcrel }).* != 0;
}

/// What `NewStackRun` runs: on the new stack, and returning from it
/// however the program ends.
fn onStack(_: ?*anyopaque) callconv(.c) i32 {
    run.entered = true;
    _ = __libc_catch(&run.leave, &enter);
    return 0;
}

/// `main`, and `exit` with its answer. Never returns to `__libc_catch`:
/// it is left through `run.leave`.
fn enter() callconv(.c) void {
    exit(main(run.argc, run.argv));
}

/// `stdlib.h`: ends the program with `code` for the shell, the `atexit`
/// handlers called first, last registered first
/// (`libc_exit_handlers`). A handler that calls `exit` itself ends the
/// program with its code, after the handlers still left.
export fn exit(code: c_int) callconv(.c) noreturn {
    stubs.base.libc_exit_handlers();
    _Exit(code);
}

/// `stdlib.h`: ends the program with `code` for the shell and calls no
/// handler. The streams are written out all the same: closing the library
/// does that.
export fn _Exit(code: c_int) callconv(.c) noreturn {
    run.code = code;
    __libc_leave(&run.leave);
}

/// `stdlib.h`: ends the program at once as one that failed, with a line
/// on the standard error stream.
export fn abort() callconv(.c) noreturn {
    // SIGABRT first: its default action is this very end, and does not
    // come back. A handler that does come back changes nothing.
    _ = stubs.base.raise(libc.SIGABRT);
    stubs.base.libc_complain("aborted");
    _Exit(libc.EXIT_FAILURE);
}

/// What `assert.h`'s `assert` calls when its expression is false: the
/// library says which, and where, on the standard error stream
/// (`libc_assertion`), and the program ends as `abort` ends it.
export fn __assert_fail(expression: [*:0]const u8, file: [*:0]const u8, line: c_uint, function: ?[*:0]const u8) callconv(.c) noreturn {
    stubs.base.libc_assertion(expression, file, line, function);
    _Exit(libc.EXIT_FAILURE);
}

/// `stdlib.h`: ends the program with `code` for the shell, the handlers
/// of `at_quick_exit` called first, last registered first
/// (`libc_quick_exit_handlers`), and none of `atexit`'s. The streams are
/// written out all the same, as `_Exit` has it.
export fn quick_exit(code: c_int) callconv(.c) noreturn {
    stubs.base.libc_quick_exit_handlers();
    _Exit(code);
}
