// SPDX-License-Identifier: MIT
//! AddScalars: the sum of two scalars of a P-curve, modulo its order.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const weierstrass = @import("../math/weierstrass.zig");
const _curve = @import("_curve.zig");

/// Adds two scalars of a P-curve modulo the order of its generator.
///
/// SYNOPSIS:
/// ```zig
/// fn AddScalars(cb: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, sum: *anyopaque) i32
/// ```
///
/// SINCE: 2.14. LVO -164.
///
/// INPUTS:
/// - `curve`: CURVE_P256 or CURVE_P384.
/// - `first`, `second`: the scalars, `privateLength(curve)` bytes each,
///   most significant first. Any values: each is taken modulo the order.
/// - `sum`: room for `privateLength(curve)` bytes; it may be the same
///   memory as either scalar.
///
/// RESULT:
/// CRYPTOERR_OK, with the sum written, most significant byte first, 0 to
/// the order less one; CRYPTOERR_ALGORITHM for a curve that is not a
/// P-curve - nothing is written then.
///
/// BEHAVIOR:
/// Each scalar is reduced modulo the order, and the sum is reduced once
/// more by a subtraction a mask keeps or drops: the same steps for
/// every pair.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated, and what the scalars left in the library is
/// wiped before the call returns.
///
/// NOTES:
/// SAE's commit scalar is its random number plus its mask, and the
/// handshake's keys are drawn from the two sides' commit scalars added
/// together.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReduceScalar`, `MultiplyPoint`
///
/// EXAMPLES:
/// ```zig
/// var commit_scalar: [32]u8 = undefined;
/// _ = cb.AddScalars(crypto.CURVE_P256, &random, &mask, &commit_scalar);
/// ```
pub fn AddScalars(_: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, sum: *anyopaque) i32 {
    const one: [*]const u8 = @ptrCast(first);
    const other: [*]const u8 = @ptrCast(second);
    const out: [*]u8 = @ptrCast(sum);
    return switch (curve) {
        crypto.CURVE_P256 => add(weierstrass.P256, one, other, out),
        crypto.CURVE_P384 => add(weierstrass.P384, one, other, out),
        else => crypto.CRYPTOERR_ALGORITHM,
    };
}

fn add(comptime C: type, one: [*]const u8, other: [*]const u8, out: [*]u8) i32 {
    var a = C.Scalar.fromBytesWide(one[0..C.bytes]);
    var b = C.Scalar.fromBytesWide(other[0..C.bytes]);
    var total = C.Scalar.add(&a, &b);
    _curve.wipeNumber(C, &a);
    _curve.wipeNumber(C, &b);
    _curve.writeScalar(C, &total, out);
    return crypto.CRYPTOERR_OK;
}
