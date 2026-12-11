// SPDX-License-Identifier: MIT
//! wctrans: the number of a mapping of wide characters by its name
//! ("tolower", "toupper"), for towctrans; 0 for a name that is none.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Answers the number of a mapping of wide characters, by the mapping's
/// name.
///
/// SYNOPSIS:
/// ```zig
/// fn wctrans(base: *LibCBase, name: [*:0]const u8) libc.wctrans_t
/// ```
///
/// SINCE: 1.1. LVO -1496.
///
/// INPUTS:
/// - `name`: the name: "tolower" or "toupper".
///
/// RESULT:
/// A number for `towctrans`, not 0; 0 for any other name.
///
/// BEHAVIOR:
/// The two mappings are `towlower`'s and `towupper`'s, and there are no
/// others.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `towctrans`, `wctype`
pub fn wctrans(_: *LibCBase, name: [*:0]const u8) callconv(.c) libc.wctrans_t {
    const wanted = std.mem.span(name);
    if (std.mem.eql(u8, wanted, "tolower")) return _class.lower_mapping;
    if (std.mem.eql(u8, wanted, "toupper")) return _class.upper_mapping;
    return 0;
}
