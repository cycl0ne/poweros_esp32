// SPDX-License-Identifier: MIT
//! MapToCurve: a number taken to a point of a P-curve by the simplified
//! SWU map.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const Bytes = crypto.Bytes;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const weierstrass = @import("../math/weierstrass.zig");
const _signature = @import("../signature/_signature.zig");
const _curve = @import("_curve.zig");

/// Takes a number to a point of a P-curve by the simplified
/// Shallue-van de Woestijne-Ulas map: the step of a hash to the curve
/// that turns a hash's output into a point, with no point's discrete
/// logarithm known.
///
/// SYNOPSIS:
/// ```zig
/// fn MapToCurve(cb: *CryptoBase, curve: u32, value: *const Bytes, point: *anyopaque) i32
/// ```
///
/// SINCE: 2.14. LVO -156.
///
/// INPUTS:
/// - `curve`: CURVE_P256 or CURVE_P384.
/// - `value`: a number, most significant byte first, 1 to twice a
///   coordinate's bytes long (64 for P-256, 96 for P-384); it is taken
///   modulo the field's prime.
/// - `point`: room for `publicLength(curve)` bytes.
///
/// RESULT:
/// CRYPTOERR_OK, with the point written uncompressed;
/// CRYPTOERR_ALGORITHM for a curve that is not a P-curve;
/// CRYPTOERR_LENGTH for a value that is empty or too long - nothing is
/// written then.
///
/// BEHAVIOR:
/// The value modulo the prime is u, and the point is RFC 9380's
/// map_to_curve_simple_swu(u) (6.6.2) with the RFC's Z: -10 for P-256,
/// -12 for P-384. Of the two candidate Xs the first whose X^3 - 3X + B
/// is a square is taken, with the root whose parity is u's. Every choice
/// is made by a mask: the steps are the same for every value of a given
/// length, which a map of a password needs.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated, and nothing of the value is kept.
///
/// NOTES:
/// 802.11's SAE with hash to element (H2E, the only SAE 6 GHz takes)
/// makes the password's point PT from two of these: each value is
/// HKDF-Expand of the password's seed, olen(p) + olen(p)/2 bytes (48 for
/// P-256), and PT is the sum of the two points (AddPoints). RFC 9380's
/// hash_to_curve is the same with its own expand_message and a sum of
/// two maps too; on these curves clearing the cofactor is nothing.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddPoints`, `HkdfExpand`, `DecodePoint`
///
/// EXAMPLES:
/// ```zig
/// var value: [48]u8 = undefined;
/// _ = cb.HkdfExpand(crypto.HASH_SHA256, &crypto.Bytes.of(&seed), &crypto.Bytes.of("SAE Hash to Element u1 P1"), &value, value.len);
/// var p1: [65]u8 = undefined;
/// _ = cb.MapToCurve(crypto.CURVE_P256, &crypto.Bytes.of(&value), &p1);
/// ```
pub fn MapToCurve(_: *CryptoBase, curve: u32, value: *const Bytes, point: *anyopaque) i32 {
    const given = _signature.slice(value);
    const out: [*]u8 = @ptrCast(point);
    return switch (curve) {
        crypto.CURVE_P256 => map(weierstrass.P256, given, out),
        crypto.CURVE_P384 => map(weierstrass.P384, given, out),
        else => crypto.CRYPTOERR_ALGORITHM,
    };
}

fn map(comptime C: type, given: []const u8, out: [*]u8) i32 {
    if (given.len == 0 or given.len > 2 * C.bytes) return crypto.CRYPTOERR_LENGTH;
    const u = C.Field.fromBytesWide(given);
    const found = C.mapToCurve(&u);
    return _curve.writePoint(C, &found, out);
}
