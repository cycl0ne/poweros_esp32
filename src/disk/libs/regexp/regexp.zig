// SPDX-License-Identifier: MIT
//! regexp.library: regular expressions in ECMAScript's syntax, compiled
//! once into a small program and matched against UTF-8 text by any task.
//! It lives in LIBS:.
//!
//! A pattern is compiled by a parser that goes down it once and writes
//! the program as it goes (`compile/_parse.zig`); the program's form -
//! a header, the instructions, the groups' names - is
//! `program/_program.zig`. The classes are sets of characters held as
//! runs, joined, intersected, subtracted and inverted (`classes/`), with
//! every character fact - properties, case, identifiers - asked of
//! unicode.library, which the library opens at its init.
//!
//! The jump table is regexp_lvo.zig, the ROM tag, init and expunge
//! regexp_init.zig, the base regexp_base.zig. Each call is a file under
//! its area: `compile/` (a pattern compiled and given back), `groups/`
//! (a pattern's groups and their names) and `fault/` (an error in
//! words).

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const regexp_init = @import("regexp_init.zig");

comptime {
    _ = &regexp_init.regexp_library_tag;
}

/// The ROM tag, for the host tests that make the library from it.
pub const regexp_library_tag = regexp_init.regexp_library_tag;

/// A library is not a command. Whoever runs this file gets nothing done
/// and a return code that says so.
export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    sdk.exec.kprintf(sys, "%s is a library, not a command\n", .{regexp_init.LIBRARY_NAME});
    return 20; // RETURN_FAIL, without opening dos.library to say it
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [regexp_init.LIBRARY_VERSION_STRING.len:0]u8 linksection(".version") = regexp_init.LIBRARY_VERSION_STRING.*;
