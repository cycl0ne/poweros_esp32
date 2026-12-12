// SPDX-License-Identifier: MIT
//! strcasestr: the first place `part` stands in a string, ASCII's
//! capitals taken as small letters; null for none, the string itself for
//! an empty part.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Finds the first place `part` stands in a string, whatever the case of
/// ASCII's letters.
///
/// SYNOPSIS:
/// ```zig
/// fn strcasestr(base: *LibCBase, text: [*:0]const u8, part: [*:0]const u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -192.
///
/// INPUTS:
/// - `text`: the string searched.
/// - `part`: the string looked for.
///
/// RESULT:
/// The address in `text` where the first run begins that equals `part`
/// but for the case of ASCII's letters. `text` for an empty part. Null
/// when there is none.
///
/// BEHAVIOR:
/// `strstr` with the bytes compared as `strcasecmp` compares them: `A` to
/// `Z` as `a` to `z`, every other byte as it is.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The part is tried at each place in turn: a part of many equal letters
/// in a text of many more costs the product of the two lengths, which
/// `strstr`'s search does not.
///
/// SEE ALSO:
/// `strstr`, `strcasecmp`
pub fn strcasestr(_: *LibCBase, text: [*:0]const u8, part: [*:0]const u8) callconv(.c) ?[*:0]u8 {
    if (part[0] == 0) return @constCast(text);
    const first = _bytes.lowerOf(part[0]);
    var from = text;
    while (from[0] != 0) : (from += 1) {
        if (_bytes.lowerOf(from[0]) != first) continue;
        var at: usize = 1;
        while (part[at] != 0 and _bytes.lowerOf(from[at]) == _bytes.lowerOf(part[at])) at += 1;
        if (part[at] == 0) return @constCast(from);
        // The text ended inside the part: no later place is long enough.
        if (from[at] == 0) return null;
    }
    return null;
}
