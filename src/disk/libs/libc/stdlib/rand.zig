// SPDX-License-Identifier: MIT
//! rand: the next number of the opener's sequence, from 0 to RAND_MAX.
//!
//! The generator is SplitMix64 (Steele, Lea and Flood, "Fast splittable
//! pseudorandom number generators", 2014): the state is a counter that
//! goes on by an odd constant, and each number is that counter's bits
//! mixed by two multiplications and three shifts. Every state is as good
//! as any other to begin from, so a seed is the state as it is, and
//! seeds next to each other give numbers that look nothing alike. The
//! counter comes round after 2^64 numbers.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// What the counter goes on by: 2^64 divided by the golden ratio, odd.
const step = 0x9E37_79B9_7F4A_7C15;

comptime {
    // The top 31 bits of a number are what is handed out.
    if (libc.RAND_MAX != 0x7FFF_FFFF) @compileError("rand: RAND_MAX is not 31 bits");
}

/// Answers the next number of the opener's sequence, from 0 to RAND_MAX.
///
/// SYNOPSIS:
/// ```zig
/// fn rand(base: *LibCBase) c_int
/// ```
///
/// SINCE: 1.0. LVO -144.
///
/// RESULT:
/// A number from 0 to `RAND_MAX`, 2147483647, each as likely as any
/// other.
///
/// BEHAVIOR:
/// The numbers follow from the seed alone: the same seed gives the same
/// numbers, on every machine. A base that was never seeded gives the
/// sequence of `srand(1)`. The sequence is the base's: another opener's
/// calls do not touch it. All 31 bits are equally good, the low ones as
/// the high ones, so `rand() % n` may be used; it favours the low
/// remainders by `n` in 2^31 at most. The sequence comes round after
/// 2^64 numbers.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe in itself; nothing is allocated.
/// - Locks: none. Two tasks that share a base and call at once may be
///   handed the same number; the sequence stays a valid one.
/// - Process: a Task will do.
///
/// NOTES:
/// Not for secrets: the numbers follow from a seed of 32 bits, and
/// whoever has seen a few of them can work out the rest. A key or a
/// token needs another source.
///
/// SEE ALSO:
/// `srand`
pub fn rand(base: *LibCBase) callconv(.c) c_int {
    base.random +%= step;
    var mixed = base.random;
    mixed = (mixed ^ (mixed >> 30)) *% 0xBF58_476D_1CE4_E5B9;
    mixed = (mixed ^ (mixed >> 27)) *% 0x94D0_49BB_1331_11EB;
    mixed ^= mixed >> 31;
    return @intCast(mixed >> 33);
}
