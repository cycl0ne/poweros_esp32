// SPDX-License-Identifier: MIT
//! wctype: the number of a class of wide characters by its name ("alpha",
//! "space" ...), for iswctype; 0 for a name that is none.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Answers the number of a class of wide characters, by the class's name.
///
/// SYNOPSIS:
/// ```zig
/// fn wctype(base: *LibCBase, name: [*:0]const u8) libc.wctype_t
/// ```
///
/// SINCE: 1.1. LVO -1488.
///
/// INPUTS:
/// - `name`: the name: "alnum", "alpha", "blank", "cntrl", "digit",
///   "graph", "lower", "print", "punct", "space", "upper" or "xdigit".
///
/// RESULT:
/// A number for `iswctype`, not 0; 0 for any other name.
///
/// BEHAVIOR:
/// The twelve classes are the ones of the `isw...` calls, and there are
/// no others.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `iswctype`, `wctrans`
pub fn wctype(_: *LibCBase, name: [*:0]const u8) callconv(.c) libc.wctype_t {
    const wanted = std.mem.span(name);
    for (_class.names[1..], 1..) |known, number| {
        if (std.mem.eql(u8, known, wanted)) return @intCast(number);
    }
    return 0;
}
