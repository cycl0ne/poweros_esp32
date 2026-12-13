// SPDX-License-Identifier: MIT
//! srand: the opener's sequence begun anew from `seed`.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Begins the opener's sequence of random numbers anew from `seed`.
///
/// SYNOPSIS:
/// ```zig
/// fn srand(base: *LibCBase, seed: c_uint) void
/// ```
///
/// SINCE: 1.0. LVO -308.
///
/// INPUTS:
/// - `seed`: where the sequence begins; any number, 0 too.
///
/// BEHAVIOR:
/// The numbers `rand` answers from here on follow from `seed` alone:
/// the same seed, the same numbers. A base begins as if seeded with 1.
/// The seed is the generator's state as it is (`rand`), and no seed is
/// worse than another.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none; the sequence is the base's, written without one.
/// - Process: a Task will do.
///
/// NOTES:
/// A program that wants other numbers on every run seeds with something
/// that differs between runs, the time for one. A seed has 32 bits: of
/// the generator's 2^64 states it reaches 2^32.
///
/// SEE ALSO:
/// `rand`
pub fn srand(base: *LibCBase, seed: c_uint) callconv(.c) void {
    base.random = seed;
}
