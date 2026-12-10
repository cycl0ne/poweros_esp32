// SPDX-License-Identifier: MIT
//! MultiplyPoint: a point of a P-curve times a number.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const weierstrass = @import("../math/weierstrass.zig");
const _curve = @import("_curve.zig");

/// Multiplies a point of a P-curve, or the curve's generator, by a
/// number: the scalar multiplication every protocol on the curve is
/// built from.
///
/// SYNOPSIS:
/// ```zig
/// fn MultiplyPoint(cb: *CryptoBase, curve: u32, scalar: *const anyopaque, point: ?*const anyopaque, result: *anyopaque) i32
/// ```
///
/// SINCE: 2.14. LVO -144.
///
/// INPUTS:
/// - `curve`: CURVE_P256 or CURVE_P384.
/// - `scalar`: the number, `privateLength(curve)` bytes, most
///   significant first. Any value: one of the order or more counts as
///   itself modulo the order.
/// - `point`: the point, uncompressed (`publicLength(curve)` bytes); null
///   for the curve's generator.
/// - `result`: room for `publicLength(curve)` bytes; it may be the same
///   memory as `point`.
///
/// RESULT:
/// CRYPTOERR_OK, with the product written uncompressed;
/// CRYPTOERR_ALGORITHM for a curve that is not a P-curve; CRYPTOERR_KEY
/// for a point not on the curve, or a product that is the point at
/// infinity (a scalar that is a multiple of the order) - nothing is
/// written then.
///
/// BEHAVIOR:
/// A Montgomery ladder over every bit of the scalar, with complete
/// formulas for adding and doubling: one addition and one doubling a
/// bit, the same steps whatever the scalar's bits. The point is checked
/// to lie on the curve first.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated, and nothing of the scalar is kept.
///
/// NOTES:
/// SAE (802.11's dragonfly) is built on this: the commit's element is
/// the password element times a random mask, negated (NegatePoint), and
/// the shared secret a sum of points (AddPoints) times one's own random
/// number. On a Ryzen 7 7840HS a P-256 multiplication takes about
/// 150 us.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddPoints`, `NegatePoint`, `DecodePoint`, `ReduceScalar`,
/// `SharedSecret`
///
/// EXAMPLES:
/// ```zig
/// var element: [65]u8 = undefined;
/// if (cb.MultiplyPoint(crypto.CURVE_P256, &mask, &password_element, &element) != crypto.CRYPTOERR_OK) return error.Commit;
/// _ = cb.NegatePoint(crypto.CURVE_P256, &element, &element);
/// ```
pub fn MultiplyPoint(_: *CryptoBase, curve: u32, scalar: *const anyopaque, point: ?*const anyopaque, result: *anyopaque) i32 {
    const number: [*]const u8 = @ptrCast(scalar);
    const given: ?[*]const u8 = @ptrCast(point);
    const out: [*]u8 = @ptrCast(result);
    return switch (curve) {
        crypto.CURVE_P256 => multiply(weierstrass.P256, number, given, out),
        crypto.CURVE_P384 => multiply(weierstrass.P384, number, given, out),
        else => crypto.CRYPTOERR_ALGORITHM,
    };
}

fn multiply(comptime C: type, number: [*]const u8, given: ?[*]const u8, out: [*]u8) i32 {
    const base = if (given) |bytes| _curve.readPoint(C, bytes) orelse return crypto.CRYPTOERR_KEY else C.generator;
    const product = C.multiply(&base, number[0..C.bytes]);
    return _curve.writePoint(C, &product, out);
}
