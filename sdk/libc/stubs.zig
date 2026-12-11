// SPDX-License-Identifier: MIT
//! The C names of libc.library's calls: `strlen`, `fopen`, `malloc` and
//! the rest, each a function of C's own shape that makes the call through
//! the library's jump table with the base in front. C code knows no
//! base; it calls a name, and the name is here.
//!
//! **Made from the interface, not written.** Every call
//! `sdk/fd/libc_lib.fd` names has a declaration in the generated
//! `sdk.interface.libc` (`LVO`, `Fn`, and `LibCBase`'s methods), and the
//! exports below are made from those at compile time: a call added to
//! the `.fd` has its C name here with the next build. A call the library
//! keeps for the SDK's own use is named `libc_...` there and exported as
//! `__libc_...`, in the names C leaves to the implementation.
//!
//! **Whose base.** `base` is the one base the C code in this program or
//! library calls through, and whoever opened libc.library hands it over
//! with `use`: the start of a C program (`start.zig`) before `main`, a
//! library of Zig's that carries C code in its init. `use` also fetches
//! what the headers reach as data - `stdin`, `stdout`, `stderr` and where
//! `errno` is. Until then no stub may be called; `errno` alone is safe,
//! at a number of this file's own.
//!
//! Only what the program calls stays in it: each stub is a function in a
//! section of its own, and the linker drops the ones nothing reaches.

const std = @import("std");
const sdk = @import("sdk");
const interface = sdk.interface.libc;

pub const LibCBase = interface.LibCBase;
pub const FILE = sdk.libc.FILE;

/// The base every stub calls through. Set by `use`.
pub var base: *LibCBase = undefined;

/// errno until a base is in use: a number nobody reads, so that C code
/// touching `errno` early touches memory that is there.
var errno_before: c_int = 0;

/// Where `errno` is: `errno.h`'s macro is what this points at.
pub export var __libc_errno_pointer: *c_int = &errno_before;
/// `stdio.h`'s three streams, null until a base is in use.
pub export var stdin: ?*FILE = null;
pub export var stdout: ?*FILE = null;
pub export var stderr: ?*FILE = null;

/// Makes `opened` - what `OpenLibrary("libc.library", 1)` answered - the
/// base of all the C code linked here, and fetches its standard streams
/// and errno's address for the headers.
pub fn use(opened: *LibCBase) void {
    base = opened;
    __libc_errno_pointer = opened.libc_errno();
    stdin = opened.libc_stream(0);
    stdout = opened.libc_stream(1);
    stderr = opened.libc_stream(2);
}

/// The C function for the call `name`: the interface's signature without
/// the base, which it puts in front.
fn Stub(comptime name: []const u8) type {
    const signature = @typeInfo(@typeInfo(@field(interface.Fn, name)).pointer.child).@"fn";
    const R = signature.return_type.?;
    const P = signature.params;
    const method = @field(LibCBase, name);
    return switch (P.len - 1) {
        0 => struct {
            fn call() callconv(.c) R {
                return method(base);
            }
        },
        1 => struct {
            fn call(a: P[1].type.?) callconv(.c) R {
                return method(base, a);
            }
        },
        2 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?) callconv(.c) R {
                return method(base, a, b);
            }
        },
        3 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?) callconv(.c) R {
                return method(base, a, b, c);
            }
        },
        4 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?) callconv(.c) R {
                return method(base, a, b, c, d);
            }
        },
        5 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?) callconv(.c) R {
                return method(base, a, b, c, d, e);
            }
        },
        6 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?, f: P[6].type.?) callconv(.c) R {
                return method(base, a, b, c, d, e, f);
            }
        },
        7 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?, f: P[6].type.?, g: P[7].type.?) callconv(.c) R {
                return method(base, a, b, c, d, e, f, g);
            }
        },
        else => @compileError("libc stubs: " ++ name ++ " takes more arguments than a stub is written for; add a case"),
    };
}

/// The name C knows a call by: its own, or `__libc_...` for one the
/// library keeps for the SDK.
fn cName(comptime name: []const u8) []const u8 {
    return if (std.mem.startsWith(u8, name, "libc_")) "__" ++ name else name;
}

/// The calls C has a second name for, and the library one function:
/// the same bytes compared (`strcoll` in the "C" locale), the same
/// stream written (`putc`), and the `long long` and `intmax_t` calls,
/// whose numbers are as wide as a `long` on the 64-bit machines. Each is
/// the first name's stub under the second.
const second_names = [_][2][]const u8{
    .{ "strcmp", "strcoll" },
    .{ "fputc", "putc" },
    .{ "fgetc", "getc" },
    .{ "labs", "llabs" },
    .{ "labs", "imaxabs" },
    .{ "ldiv", "lldiv" },
    .{ "ldiv", "imaxdiv" },
    .{ "atol", "atoll" },
    .{ "strtol", "strtoll" },
    .{ "strtol", "strtoimax" },
    .{ "strtoul", "strtoull" },
    .{ "strtoul", "strtoumax" },
    // 1.1, math.h: `ldexp` is `scalbn` where a number's base is 2, the
    // `long long` roundings are the `long` ones, `nearbyint` is `rint`
    // where no call raises a floating-point exception, and
    // `nexttowardl`'s two arguments are of one type, as `nextafterl`'s.
    .{ "scalbn", "ldexp" },
    .{ "scalbnf", "ldexpf" },
    .{ "scalbnl", "ldexpl" },
    .{ "lrint", "llrint" },
    .{ "lrintf", "llrintf" },
    .{ "lrintl", "llrintl" },
    .{ "lround", "llround" },
    .{ "lroundf", "llroundf" },
    .{ "lroundl", "llroundl" },
    .{ "rint", "nearbyint" },
    .{ "rintf", "nearbyintf" },
    .{ "rintl", "nearbyintl" },
    .{ "nextafterl", "nexttowardl" },
    // POSIX's files (1.2): one user, one date, links followed.
    .{ "getuid", "geteuid" },
    .{ "getuid", "getgid" },
    .{ "getuid", "getegid" },
    .{ "fsync", "fdatasync" },
    .{ "stat", "lstat" },
    .{ "chown", "lchown" },
    // Sockets (1.3): the same turn of the bytes both ways.
    .{ "htonl", "ntohl" },
    .{ "htons", "ntohs" },
    // 1.1: a stream has no lock to leave out, off_t is a long, and BSD's
    // names for two of C's.
    .{ "fgetc", "getc_unlocked" },
    .{ "fputc", "putc_unlocked" },
    .{ "getchar", "getchar_unlocked" },
    .{ "putchar", "putchar_unlocked" },
    .{ "fseek", "fseeko" },
    .{ "ftell", "ftello" },
    .{ "strchr", "index" },
    .{ "strrchr", "rindex" },
    // 1.1, the wide ones: one locale, and long long as wide as long.
    .{ "wcscmp", "wcscoll" },
    .{ "fgetwc", "getwc" },
    .{ "fputwc", "putwc" },
    .{ "wcstol", "wcstoll" },
    .{ "wcstol", "wcstoimax" },
    .{ "wcstoul", "wcstoull" },
    .{ "wcstoul", "wcstoumax" },
};

comptime {
    // A stub for every call: more loops than the compiler grants unasked.
    @setEvalBranchQuota(1_000_000);
    for (@typeInfo(interface.LVO).@"struct".decls) |call| {
        @export(&Stub(call.name).call, .{ .name = cName(call.name) });
    }
    for (second_names) |names| {
        @export(&Stub(names[0]).call, .{ .name = names[1] });
    }
    // What makes a second name right: C's types are of one width.
    if (@sizeOf(c_longlong) != @sizeOf(c_long)) @compileError("libc stubs: long long is not as wide as long here");
}
