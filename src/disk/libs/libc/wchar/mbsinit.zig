// SPDX-License-Identifier: MIT
//! mbsinit: whether a conversion state stands between two characters; not
//! 0 for null too.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Says whether a conversion state stands between two characters.
///
/// SYNOPSIS:
/// ```zig
/// fn mbsinit(base: *LibCBase, state: ?*const libc.mbstate_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1276.
///
/// INPUTS:
/// - `state`: the state, or null.
///
/// RESULT:
/// Not 0 when the state holds no part of a character - one that is all
/// zeros, as `memset` or `= {0}` makes it - and for null. 0 when a
/// character was begun and not ended.
///
/// BEHAVIOR:
/// A state holds what `mbrtowc` has read of a character whose bytes came
/// in pieces. UTF-8 has no shift states, so there is nothing else in it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `mbrtowc`, `mbrlen`
pub fn mbsinit(_: *LibCBase, state: ?*const libc.mbstate_t) callconv(.c) c_int {
    const one = state orelse return 1;
    return @intFromBool(one.state & 0xFF == 0);
}
