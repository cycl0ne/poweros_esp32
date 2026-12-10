// SPDX-License-Identifier: MIT
//! DecodePoint: a point of a P-curve from the form it came in, checked to
//! lie on the curve.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const Bytes = crypto.Bytes;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const weierstrass = @import("../math/weierstrass.zig");
const _signature = @import("../signature/_signature.zig");
const _curve = @import("_curve.zig");

/// Reads a point of a P-curve in any of the forms it is sent in, checks
/// that it lies on the curve, and writes it uncompressed - the form the
/// other point calls take.
///
/// SYNOPSIS:
/// ```zig
/// fn DecodePoint(cb: *CryptoBase, curve: u32, encoded: *const Bytes, point: *anyopaque) i32
/// ```
///
/// SINCE: 2.14. LVO -140.
///
/// INPUTS:
/// - `curve`: CURVE_P256 or CURVE_P384.
/// - `encoded`: the point, as one of
///   - uncompressed (SEC 1, 2.3.3): 04, X, Y - `publicLength(curve)`
///     bytes;
///   - compressed: 02 for an even Y or 03 for an odd one, then X - one
///     byte and a coordinate's (`privateLength(curve)`);
///   - X and Y alone, without the 04 - two coordinates' bytes, as
///     802.11's SAE carries an element.
/// - `point`: room for `publicLength(curve)` bytes; it may be the same
///   memory as `encoded`'s bytes.
///
/// RESULT:
/// CRYPTOERR_OK, with the point written uncompressed; CRYPTOERR_ALGORITHM
/// for a curve that is not a P-curve; CRYPTOERR_KEY for a length or a
/// first byte that is none of the forms, a coordinate not below the
/// field's prime, an X and Y that do not satisfy the curve's equation,
/// or a compressed X that no point of the curve has - nothing is written
/// then.
///
/// BEHAVIOR:
/// A compressed point's Y is the square root of X^3 - 3X + B whose
/// parity the first byte names: one power (the primes are 3 modulo 4)
/// and a square to check it, in the same steps for every X. Whether the
/// call succeeds is the one thing that depends on X: so the call also
/// answers whether X^3 - 3X + B is a square, which is what SAE's
/// hunting and pecking asks of each candidate.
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
/// A peer's point goes through this call before any secret is multiplied
/// by it: one not on the curve is how a key is drawn out of the replies
/// to it. MultiplyPoint, AddPoints and NegatePoint check their points
/// the same way, in the uncompressed form alone.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MultiplyPoint`, `AddPoints`, `MapToCurve`, `SharedSecret`
///
/// EXAMPLES:
/// ```zig
/// // An SAE commit's element: X and Y of 32 bytes each.
/// var element: [65]u8 = undefined;
/// if (cb.DecodePoint(crypto.CURVE_P256, &crypto.Bytes.of(frame[34..98]), &element) != crypto.CRYPTOERR_OK) return error.BadElement;
/// ```
pub fn DecodePoint(_: *CryptoBase, curve: u32, encoded: *const Bytes, point: *anyopaque) i32 {
    const given = _signature.slice(encoded);
    const out: [*]u8 = @ptrCast(point);
    return switch (curve) {
        crypto.CURVE_P256 => decode(weierstrass.P256, given, out),
        crypto.CURVE_P384 => decode(weierstrass.P384, given, out),
        else => crypto.CRYPTOERR_ALGORITHM,
    };
}

fn decode(comptime C: type, given: []const u8, out: [*]u8) i32 {
    const found = if (given.len == 1 + C.bytes and (given[0] == 2 or given[0] == 3))
        C.decompress(given[1..][0..C.bytes], given[0] & 1)
    else if (given.len == 2 * C.bytes)
        bare(C, given[0 .. 2 * C.bytes])
    else
        C.decode(given);
    const point = found orelse return crypto.CRYPTOERR_KEY;
    return _curve.writePoint(C, &point, out);
}

/// X and Y without the 04 in front: the uncompressed form's check.
fn bare(comptime C: type, coordinates: *const [2 * C.bytes]u8) ?C.Point {
    var whole: [C.point_bytes]u8 = undefined;
    whole[0] = 4;
    @memcpy(whole[1..], coordinates);
    return C.decode(&whole);
}
