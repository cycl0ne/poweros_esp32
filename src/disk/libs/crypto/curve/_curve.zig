// SPDX-License-Identifier: MIT
//! What the point and scalar calls share: the P-curve a CURVE_* names,
//! and points and scalars read from the caller's bytes and written back.
//!
//! A point the calls take and give is uncompressed (SEC 1, 2.3.3: 04, X,
//! Y), `publicLength(curve)` bytes - the form MakeKeyPair gives a public
//! key in. A scalar is a number as long as a coordinate,
//! `privateLength(curve)` bytes, most significant first. The point at
//! infinity has no uncompressed form: a call whose result would be it
//! says so instead of writing anything.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const _cipher = @import("../cipher/_cipher.zig");

/// The point at `bytes`, uncompressed and on the curve; null for anything
/// else.
pub fn readPoint(comptime C: type, bytes: [*]const u8) ?C.Point {
    return C.decode(bytes[0..C.point_bytes]);
}

/// `point` into `out`, uncompressed: CRYPTOERR_OK, or CRYPTOERR_KEY with
/// nothing written for the point at infinity.
pub fn writePoint(comptime C: type, point: *const C.Point, out: [*]u8) i32 {
    if (C.isInfinity(point)) return crypto.CRYPTOERR_KEY;
    C.encode(point, out[0..C.point_bytes]);
    return crypto.CRYPTOERR_OK;
}

/// A scalar (in Montgomery form) into `out`, most significant byte first,
/// and the number it was wiped.
pub fn writeScalar(comptime C: type, scalar: *C.Scalar.Number, out: [*]u8) void {
    C.Scalar.toBytesBig(scalar, out[0..C.bytes]);
    wipeNumber(C, scalar);
}

/// A scalar's number overwritten with zeroes in a way the compiler keeps.
pub fn wipeNumber(comptime C: type, number: *C.Scalar.Number) void {
    _cipher.wipe(@as([*]u8, @ptrCast(number))[0..@sizeOf(C.Scalar.Number)]);
}
