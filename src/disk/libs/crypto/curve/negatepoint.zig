// SPDX-License-Identifier: MIT
//! NegatePoint: the inverse of a point of a P-curve.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const weierstrass = @import("../math/weierstrass.zig");
const _curve = @import("_curve.zig");

/// Negates a point of a P-curve: the point that added to it gives the
/// point at infinity.
///
/// SYNOPSIS:
/// ```zig
/// fn NegatePoint(cb: *CryptoBase, curve: u32, point: *const anyopaque, result: *anyopaque) i32
/// ```
///
/// SINCE: 2.14. LVO -152.
///
/// INPUTS:
/// - `curve`: CURVE_P256 or CURVE_P384.
/// - `point`: the point, uncompressed (`publicLength(curve)` bytes).
/// - `result`: room for `publicLength(curve)` bytes; it may be the same
///   memory as `point`.
///
/// RESULT:
/// CRYPTOERR_OK, with the negated point written uncompressed;
/// CRYPTOERR_ALGORITHM for a curve that is not a P-curve; CRYPTOERR_KEY
/// for a point not on the curve - nothing is written then.
///
/// BEHAVIOR:
/// The same X, and Y taken from the field's prime: (X, p - Y). The point
/// is checked to lie on the curve first.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; the point is the caller's.
///
/// NOTES:
/// SAE's commit sends the inverse of the password element times a
/// random mask, so that the mask drops out of the shared secret.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MultiplyPoint`, `AddPoints`
///
/// EXAMPLES:
/// ```zig
/// _ = cb.NegatePoint(crypto.CURVE_P256, &element, &element);
/// ```
pub fn NegatePoint(_: *CryptoBase, curve: u32, point: *const anyopaque, result: *anyopaque) i32 {
    const given: [*]const u8 = @ptrCast(point);
    const out: [*]u8 = @ptrCast(result);
    return switch (curve) {
        crypto.CURVE_P256 => negate(weierstrass.P256, given, out),
        crypto.CURVE_P384 => negate(weierstrass.P384, given, out),
        else => crypto.CRYPTOERR_ALGORITHM,
    };
}

fn negate(comptime C: type, given: [*]const u8, out: [*]u8) i32 {
    const p = _curve.readPoint(C, given) orelse return crypto.CRYPTOERR_KEY;
    const negated = C.negate(&p);
    return _curve.writePoint(C, &negated, out);
}
