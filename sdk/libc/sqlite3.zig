// SPDX-License-Identifier: MIT
//! The C names of sqlite.library's calls (1.1): `sqlite3_open_v2`,
//! `sqlite3_prepare_v2` and every other function of SQLite's C API the
//! library has, each a function of C's own shape that makes the call
//! through the library's jump table with the base in front - what
//! `sqlite3.h` declares, for a C program. The calls the library keeps for
//! C's `...` and va_list (`sqlite_vmprintf` and its kin) are exported as
//! `__sqlite_...`, for `sqlite3.c` beside this file, which has the calls
//! that take `...`.
//!
//! **Made from the interface**, as the C library's stubs are
//! (`stubs.zig`): every call of `sdk/fd/sqlite_lib.fd` named `sqlite3_...`
//! or `sqlite_...` has its stub here with the next build. The library's
//! calls under PowerOS's names (`OpenSQLDatabase`) have none: a C
//! program calls SQLite's.
//!
//! **The library is opened at the first call**, version 1 and at least
//! the revision this SDK's table is of (`sdk.sqlite.REVISION`), and
//! closed when the program ends (`release`, from the start): a C program
//! that never calls SQLite never opens it. One that calls it where the
//! library cannot be opened ends there, with a line on its error stream
//! and RETURN_FAIL, as a program of AmigaOS's auto-opening libraries
//! does.
//!
//! **Weak**: a program that compiles SQLite into itself - the
//! amalgamation among its sources - keeps its own functions, and these
//! give way.
//!
//! Only what the program calls stays in it: each stub is a function in a
//! section of its own, and the linker drops the ones nothing reaches.

const std = @import("std");
const sdk = @import("sdk");
const interface = sdk.interface.sqlite;
const stubs = @import("stubs.zig");

pub const SQLiteBase = interface.SQLiteBase;
const ExecBase = sdk.interface.exec.ExecBase;

/// The program's exec, from the start.
var sys: ?*ExecBase = null;
/// sqlite.library, once a stub has opened it.
var opened: std.atomic.Value(?*SQLiteBase) = .init(null);

/// `_Exit` of the start: the way out when the library cannot be opened.
extern fn _Exit(code: c_int) callconv(.c) noreturn;

/// What the start hands over before `main`: the exec to open the
/// library with when a stub is first called.
pub fn prepare(exec: *ExecBase) void {
    sys = exec;
    opened.store(null, .monotonic);
}

/// The library closed, if a stub opened it: when the program ends.
pub fn release() void {
    const library = opened.swap(null, .acq_rel) orelse return;
    sys.?.CloseLibrary(library.lib());
}

/// The base every stub calls through, the library opened by the first.
fn base() *SQLiteBase {
    if (opened.load(.acquire)) |known| return known;
    const exec = sys orelse fail("sqlite.library: called before the program started");
    const lib = exec.OpenLibrary(sdk.sqlite.SQLITENAME, 1) orelse fail("sqlite.library version 1 cannot be opened");
    // The stubs jump through the table this SDK has: an older library has
    // fewer calls.
    if (lib.version == 1 and lib.revision < sdk.sqlite.REVISION) {
        exec.CloseLibrary(lib);
        fail("sqlite.library is older than this program was built for");
    }
    const made: *SQLiteBase = @ptrCast(lib);
    // Two tasks of the program at once: the first one's base stays.
    if (opened.cmpxchgStrong(null, made, .acq_rel, .acquire)) |first| {
        exec.CloseLibrary(lib);
        return first.?;
    }
    return made;
}

fn fail(text: [*:0]const u8) noreturn {
    stubs.base.libc_complain(text);
    _Exit(20);
}

/// The C function for the call `name`: the interface's signature without
/// the base, which it puts in front.
fn Stub(comptime name: []const u8) type {
    const signature = @typeInfo(@typeInfo(@field(interface.Fn, name)).pointer.child).@"fn";
    const R = signature.return_type.?;
    const P = signature.params;
    const method = @field(SQLiteBase, name);
    return switch (P.len - 1) {
        0 => struct {
            fn call() callconv(.c) R {
                return method(base());
            }
        },
        1 => struct {
            fn call(a: P[1].type.?) callconv(.c) R {
                return method(base(), a);
            }
        },
        2 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?) callconv(.c) R {
                return method(base(), a, b);
            }
        },
        3 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?) callconv(.c) R {
                return method(base(), a, b, c);
            }
        },
        4 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?) callconv(.c) R {
                return method(base(), a, b, c, d);
            }
        },
        5 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?) callconv(.c) R {
                return method(base(), a, b, c, d, e);
            }
        },
        6 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?, f: P[6].type.?) callconv(.c) R {
                return method(base(), a, b, c, d, e, f);
            }
        },
        7 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?, f: P[6].type.?, g: P[7].type.?) callconv(.c) R {
                return method(base(), a, b, c, d, e, f, g);
            }
        },
        8 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?, f: P[6].type.?, g: P[7].type.?, h: P[8].type.?) callconv(.c) R {
                return method(base(), a, b, c, d, e, f, g, h);
            }
        },
        9 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?, f: P[6].type.?, g: P[7].type.?, h: P[8].type.?, i: P[9].type.?) callconv(.c) R {
                return method(base(), a, b, c, d, e, f, g, h, i);
            }
        },
        10 => struct {
            fn call(a: P[1].type.?, b: P[2].type.?, c: P[3].type.?, d: P[4].type.?, e: P[5].type.?, f: P[6].type.?, g: P[7].type.?, h: P[8].type.?, i: P[9].type.?, j: P[10].type.?) callconv(.c) R {
                return method(base(), a, b, c, d, e, f, g, h, i, j);
            }
        },
        else => @compileError("sqlite3 stubs: " ++ name ++ " takes more arguments than a stub is written for; add a case"),
    };
}

comptime {
    @setEvalBranchQuota(1_000_000);
    for (@typeInfo(interface.LVO).@"struct".decls) |call| {
        if (std.mem.startsWith(u8, call.name, "sqlite3_")) {
            @export(&Stub(call.name).call, .{ .name = call.name, .linkage = .weak });
        } else if (std.mem.startsWith(u8, call.name, "sqlite_")) {
            @export(&Stub(call.name).call, .{ .name = "__" ++ call.name, .linkage = .weak });
        }
    }
}
