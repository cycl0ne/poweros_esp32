// SPDX-License-Identifier: MIT
//! setlocale: the program's locale, which is the "C" locale.

const std = @import("std");
const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// The one locale's name.
const c_name: [*:0]const u8 = "C";

/// Asks for a locale, or asks which one holds: "C" is the one there is.
///
/// SYNOPSIS:
/// ```zig
/// fn setlocale(base: *LibCBase, category: c_int, name: ?[*:0]const u8) ?[*:0]const u8
/// ```
///
/// SINCE: 1.1. LVO -1228.
///
/// INPUTS:
/// - `category`: which part of the locale: LC_CTYPE (0), LC_NUMERIC
///   (1), LC_TIME (2), LC_COLLATE (3), LC_MONETARY (4), LC_MESSAGES (5)
///   or LC_ALL (6).
/// - `name`: the locale wanted: "C", "POSIX", or "" for the one the
///   user set, which is "C" here too. Null asks which one holds and
///   changes nothing.
///
/// RESULT:
/// "C". Null for any other name and for a category that is none of the
/// seven: the locale stays as it is, which is "C".
///
/// BEHAVIOR:
/// The library has the "C" locale and no other: the decimal point is a
/// point, letters are ASCII's, strings are compared byte by byte, and
/// days and months have their English names. So nothing changes with
/// this call, and what it answers is the same at every call.
///
/// The user's language and country, which locale.library keeps, are not
/// looked at: a C program writes and reads numbers the same on every
/// machine.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The name is the library's: read it, and neither write into it nor
/// free it. It is a string until the library is closed.
///
/// SEE ALSO:
/// `localeconv`, `strcoll`, `strftime`
pub fn setlocale(base: *LibCBase, category: c_int, name: ?[*:0]const u8) callconv(.c) ?[*:0]const u8 {
    _ = base;
    if (category < libc.LC_CTYPE or category > libc.LC_ALL) return null;
    const wanted = std.mem.span(name orelse return c_name);
    if (wanted.len == 0 or std.mem.eql(u8, wanted, "C") or std.mem.eql(u8, wanted, "POSIX")) return c_name;
    return null;
}
