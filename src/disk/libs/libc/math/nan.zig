// SPDX-License-Identifier: MIT
//! nan: a NaN.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a quiet NaN.
///
/// SYNOPSIS:
/// ```zig
/// fn nan(base: *LibCBase, tag: [*:0]const u8) f64
/// ```
///
/// SINCE: 1.1. LVO -1064.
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
/// `isnan`, `strtod`
pub fn nan(base: *LibCBase, tag: [*:0]const u8) callconv(.c) f64 {
    return _math.nan(base, tag);
}
