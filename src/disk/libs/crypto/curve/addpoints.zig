// SPDX-License-Identifier: MIT
//! AddPoints: the sum of two points of a P-curve.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const weierstrass = @import("../math/weierstrass.zig");
const _curve = @import("_curve.zig");

/// Adds two points of a P-curve: the curve's group operation.
///
/// SYNOPSIS:
/// ```zig
/// fn AddPoints(cb: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, result: *anyopaque) i32
/// ```
///
/// SINCE: 2.14. LVO -148.
///
/// INPUTS:
/// - `curve`: CURVE_P256 or CURVE_P384.
/// - `first`, `second`: the points, uncompressed (`publicLength(curve)`
///   bytes each); they may be the same point.
/// - `result`: room for `publicLength(curve)` bytes; it may be the same
///   memory as either point.
///
/// RESULT:
/// CRYPTOERR_OK, with the sum written uncompressed; CRYPTOERR_ALGORITHM
/// for a curve that is not a P-curve; CRYPTOERR_KEY for a point not on
/// the curve, or a sum that is the point at infinity (a point and its
/// negation) - nothing is written then.
///
/// BEHAVIOR:
/// The complete addition formulas for a = -3: one sequence of field
/// operations for any two points, equal ones included, so the work does
/// not show which they were. Both points are checked to lie on the
/// curve first.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; the sum is the caller's.
///
/// NOTES:
/// 802.11's hash to element adds the two points MapToCurve gives (PT =
/// P1 + P2), and SAE's shared secret is the peer's scalar times the
/// password element plus the peer's element, times one's own random
/// number.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MultiplyPoint`, `NegatePoint`, `MapToCurve`
///
/// EXAMPLES:
/// ```zig
/// var sum: [65]u8 = undefined;
/// if (cb.AddPoints(crypto.CURVE_P256, &first, &second, &sum) != crypto.CRYPTOERR_OK) return error.Infinity;
/// ```
pub fn AddPoints(_: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, result: *anyopaque) i32 {
    const one: [*]const u8 = @ptrCast(first);
    const other: [*]const u8 = @ptrCast(second);
    const out: [*]u8 = @ptrCast(result);
    return switch (curve) {
        crypto.CURVE_P256 => add(weierstrass.P256, one, other, out),
        crypto.CURVE_P384 => add(weierstrass.P384, one, other, out),
        else => crypto.CRYPTOERR_ALGORITHM,
    };
}

fn add(comptime C: type, one: [*]const u8, other: [*]const u8, out: [*]u8) i32 {
    const p = _curve.readPoint(C, one) orelse return crypto.CRYPTOERR_KEY;
    const q = _curve.readPoint(C, other) orelse return crypto.CRYPTOERR_KEY;
    const sum = C.add(&p, &q);
    return _curve.writePoint(C, &sum, out);
}
