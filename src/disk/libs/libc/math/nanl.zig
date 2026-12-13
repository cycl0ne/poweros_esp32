// SPDX-License-Identifier: MIT
//! nanl: a NaN, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a quiet NaN, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn nanl(base: *LibCBase, tag: [*:0]const u8) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1072.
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
/// For arguments a double holds the answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// The NaN is a double's, widened.
///
/// SEE ALSO:
/// `nan`, `isnan`, `strtod`
pub fn nanl(base: *LibCBase, tag: [*:0]const u8) callconv(.c) c_longdouble {
    return _math.nan(base, tag);
}
