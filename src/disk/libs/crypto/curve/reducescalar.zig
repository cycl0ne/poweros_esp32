// SPDX-License-Identifier: MIT
//! ReduceScalar: a number made a scalar of a P-curve, modulo its order.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const Bytes = crypto.Bytes;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const weierstrass = @import("../math/weierstrass.zig");
const _signature = @import("../signature/_signature.zig");
const _curve = @import("_curve.zig");

/// Makes a number a scalar of a P-curve: a number below the order of
/// the curve's generator, as long as a coordinate.
///
/// SYNOPSIS:
/// ```zig
/// fn ReduceScalar(cb: *CryptoBase, curve: u32, how: u32, value: *const Bytes, scalar: *anyopaque) i32
/// ```
///
/// SINCE: 2.14. LVO -160.
///
/// INPUTS:
/// - `curve`: CURVE_P256 or CURVE_P384.
/// - `how`: SCALAR_REDUCE - the value modulo the order, 0 to the order
///   less one; SCALAR_NONZERO - the value modulo the order less one,
///   plus one: 1 to the order less one.
/// - `value`: the number, most significant byte first: 1 to twice a
///   coordinate's bytes for SCALAR_REDUCE, 1 to a coordinate's bytes
///   for SCALAR_NONZERO.
/// - `scalar`: room for `privateLength(curve)` bytes; it may be the same
///   memory as `value`'s bytes.
///
/// RESULT:
/// CRYPTOERR_OK, with the scalar written, most significant byte first;
/// CRYPTOERR_ALGORITHM for a curve that is not a P-curve or a `how`
/// there is not; CRYPTOERR_LENGTH for a value that is empty or too long
/// - nothing is written then.
///
/// BEHAVIOR:
/// The arithmetic takes the same steps for every value of a given
/// length: a reduction by Montgomery multiplications, the subtraction
/// SCALAR_NONZERO needs kept or dropped by a mask.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated, and what the value left in the library is
/// wiped before the call returns.
///
/// NOTES:
/// A random scalar is twice a coordinate's random bytes (RandomBytes)
/// reduced with SCALAR_REDUCE: the extra bytes leave no bias worth the
/// name, where drawing again until a number is below the order would
/// take a varying time. 802.11's hash to element takes val modulo the
/// order less one, plus one (SCALAR_NONZERO), as the multiple of PT
/// that is the password element. Whether a scalar a peer sent is below
/// the order is whether SCALAR_REDUCE gives it back unchanged.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddScalars`, `MultiplyPoint`, `RandomBytes`
///
/// EXAMPLES:
/// ```zig
/// var random: [64]u8 = undefined;
/// cb.RandomBytes(&random, random.len);
/// var mask: [32]u8 = undefined;
/// _ = cb.ReduceScalar(crypto.CURVE_P256, crypto.SCALAR_REDUCE, &crypto.Bytes.of(&random), &mask);
/// ```
pub fn ReduceScalar(_: *CryptoBase, curve: u32, how: u32, value: *const Bytes, scalar: *anyopaque) i32 {
    const given = _signature.slice(value);
    const out: [*]u8 = @ptrCast(scalar);
    return switch (curve) {
        crypto.CURVE_P256 => reduce(weierstrass.P256, how, given, out),
        crypto.CURVE_P384 => reduce(weierstrass.P384, how, given, out),
        else => crypto.CRYPTOERR_ALGORITHM,
    };
}

fn reduce(comptime C: type, how: u32, given: []const u8, out: [*]u8) i32 {
    var number: C.Scalar.Number = switch (how) {
        crypto.SCALAR_REDUCE => blk: {
            if (given.len == 0 or given.len > 2 * C.bytes) return crypto.CRYPTOERR_LENGTH;
            break :blk C.Scalar.fromBytesWide(given);
        },
        crypto.SCALAR_NONZERO => blk: {
            if (given.len == 0 or given.len > C.bytes) return crypto.CRYPTOERR_LENGTH;
            break :blk C.Scalar.nonzeroFromBytes(given);
        },
        else => return crypto.CRYPTOERR_ALGORITHM,
    };
    _curve.writeScalar(C, &number, out);
    return crypto.CRYPTOERR_OK;
}
