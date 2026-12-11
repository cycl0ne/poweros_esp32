// SPDX-License-Identifier: MIT
//! labs: a long number without its sign.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Answers a long number without its sign.
///
/// SYNOPSIS:
/// ```zig
/// fn labs(base: *LibCBase, number: c_long) c_long
/// ```
///
/// SINCE: 1.0. LVO -296.
///
/// INPUTS:
/// - `number`: the number.
///
/// RESULT:
/// `number` when it is 0 or above, and its negative when it is below.
///
/// BEHAVIOR:
/// The lowest number of the type has no counterpart above 0. C leaves
/// its answer undefined; here it comes back as it went in, and nothing
/// traps.
///
/// `long long` and `intmax_t` are as wide as `long` on the 64-bit
/// machines: `llabs` and `imaxabs` are this call under their names.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its arguments alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `abs`, `ldiv`
pub fn labs(_: *LibCBase, number: c_long) callconv(.c) c_long {
    return if (number < 0) -%number else number;
}
