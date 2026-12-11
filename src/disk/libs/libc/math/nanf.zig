// SPDX-License-Identifier: MIT
//! nanf: a NaN, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a quiet NaN, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn nanf(base: *LibCBase, tag: [*:0]const u8) f32
/// ```
///
/// SINCE: 1.1. LVO -1068.
///
/// INPUTS:
/// - `tag`: a string C lets an implementation put into the NaN; not read
///   here.
///
/// RESULT:
/// A quiet NaN, positive, with no bits of a tag.
///
/// BEHAVIOR:
/// Every tag answers the same NaN. There is no error.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `nan`, `isnan`, `strtod`
pub fn nanf(base: *LibCBase, tag: [*:0]const u8) callconv(.c) f32 {
    return @floatCast(_math.nan(base, tag));
}
