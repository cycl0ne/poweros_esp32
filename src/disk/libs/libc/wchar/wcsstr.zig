// SPDX-License-Identifier: MIT
//! wcsstr: the first place `part` stands in a wide string; null for none,
//! the string itself for an empty part.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Finds the first place `part` stands in a wide string.
///
/// SYNOPSIS:
/// ```zig
/// fn wcsstr(base: *LibCBase, text: [*:0]const libc.wchar_t, part: [*:0]const libc.wchar_t) ?[*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1340.
///
/// INPUTS:
/// - `text`: the wide string searched.
/// - `part`: the wide string looked for.
///
/// RESULT:
/// The address in `text` where the first run equal to `part` begins;
/// `text` for an empty part; null when there is none.
///
/// BEHAVIOR:
/// `strstr` for wide strings.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The part is tried at each place in turn: a part of many equal
/// characters in a text of many more costs the product of the two
/// lengths, which `strstr`'s search does not.
///
/// SEE ALSO:
/// `wcschr`, `strstr`
pub fn wcsstr(_: *LibCBase, text: [*:0]const libc.wchar_t, part: [*:0]const libc.wchar_t) callconv(.c) ?[*:0]libc.wchar_t {
    if (part[0] == 0) return @constCast(text);
    var from = text;
    while (from[0] != 0) : (from += 1) {
        if (from[0] != part[0]) continue;
        var at: usize = 1;
        while (part[at] != 0 and from[at] == part[at]) at += 1;
        if (part[at] == 0) return @constCast(from);
        // The text ended inside the part: no later place is long enough.
        if (from[at] == 0) return null;
    }
    return null;
}
