// SPDX-License-Identifier: MIT
//! crypto.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const crypto = sdk.crypto;
const vec = exec.vec;
const CryptoBase = @import("crypto_base.zig").CryptoBase;
const crypto_init = @import("crypto_init.zig");

const RandomBytes = @import("random/randombytes.zig").RandomBytes;
const InitHash = @import("hash/inithash.zig").InitHash;
const UpdateHash = @import("hash/updatehash.zig").UpdateHash;
const FinishHash = @import("hash/finishhash.zig").FinishHash;
const InitHmac = @import("hmac/inithmac.zig").InitHmac;
const UpdateHmac = @import("hmac/updatehmac.zig").UpdateHmac;
const FinishHmac = @import("hmac/finishhmac.zig").FinishHmac;
const InitCipher = @import("cipher/initcipher.zig").InitCipher;
const UpdateCipher = @import("cipher/updatecipher.zig").UpdateCipher;
const SealGcm = @import("gcm/sealgcm.zig").SealGcm;
const OpenGcm = @import("gcm/opengcm.zig").OpenGcm;
const ModExp = @import("bignum/modexp.zig").ModExp;
const HkdfExtract = @import("kdf/hkdfextract.zig").HkdfExtract;
const HkdfExpand = @import("kdf/hkdfexpand.zig").HkdfExpand;
const MakeKeyPair = @import("curve/makekeypair.zig").MakeKeyPair;
const SharedSecret = @import("curve/sharedsecret.zig").SharedSecret;
const VerifySignature = @import("signature/verifysignature.zig").VerifySignature;
const Sign = @import("signature/sign.zig").Sign;
const KemKeyPair = @import("kem/kemkeypair.zig").KemKeyPair;
const Encapsulate = @import("kem/encapsulate.zig").Encapsulate;
const Decapsulate = @import("kem/decapsulate.zig").Decapsulate;
const HashPieces = @import("hash/hashpieces.zig").HashPieces;
const HmacPieces = @import("hmac/hmacpieces.zig").HmacPieces;
const InitGmac = @import("gcm/initgmac.zig").InitGmac;
const UpdateGmac = @import("gcm/updategmac.zig").UpdateGmac;
const FinishGmac = @import("gcm/finishgmac.zig").FinishGmac;
const SealChaChaPoly = @import("chacha/sealchachapoly.zig").SealChaChaPoly;
const OpenChaChaPoly = @import("chacha/openchachapoly.zig").OpenChaChaPoly;
const Poly1305Pieces = @import("chacha/poly1305pieces.zig").Poly1305Pieces;
const CryptoEngines = @import("engine/cryptoengines.zig").CryptoEngines;
const DecodePoint = @import("curve/decodepoint.zig").DecodePoint;
const MultiplyPoint = @import("curve/multiplypoint.zig").MultiplyPoint;
const AddPoints = @import("curve/addpoints.zig").AddPoints;
const NegatePoint = @import("curve/negatepoint.zig").NegatePoint;
const MapToCurve = @import("curve/maptocurve.zig").MapToCurve;
const ReduceScalar = @import("curve/reducescalar.zig").ReduceScalar;
const AddScalars = @import("curve/addscalars.zig").AddScalars;
const CmacPieces = @import("cmac/cmacpieces.zig").CmacPieces;

/// crypto.library's interface, as the SDK generates it from
/// sdk/fd/crypto_lib.fd.
const interface = sdk.interface.crypto;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("crypto.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "crypto.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("random/randombytes.zig"),
    @embedFile("hash/inithash.zig"),
    @embedFile("hash/updatehash.zig"),
    @embedFile("hash/finishhash.zig"),
    @embedFile("hmac/inithmac.zig"),
    @embedFile("hmac/updatehmac.zig"),
    @embedFile("hmac/finishhmac.zig"),
    @embedFile("cipher/initcipher.zig"),
    @embedFile("cipher/updatecipher.zig"),
    @embedFile("gcm/sealgcm.zig"),
    @embedFile("gcm/opengcm.zig"),
    @embedFile("bignum/modexp.zig"),
    @embedFile("kdf/hkdfextract.zig"),
    @embedFile("kdf/hkdfexpand.zig"),
    @embedFile("curve/makekeypair.zig"),
    @embedFile("curve/sharedsecret.zig"),
    @embedFile("signature/verifysignature.zig"),
    @embedFile("signature/sign.zig"),
    @embedFile("kem/kemkeypair.zig"),
    @embedFile("kem/encapsulate.zig"),
    @embedFile("kem/decapsulate.zig"),
    @embedFile("hash/hashpieces.zig"),
    @embedFile("hmac/hmacpieces.zig"),
    @embedFile("gcm/initgmac.zig"),
    @embedFile("gcm/updategmac.zig"),
    @embedFile("gcm/finishgmac.zig"),
    @embedFile("chacha/sealchachapoly.zig"),
    @embedFile("chacha/openchachapoly.zig"),
    @embedFile("chacha/poly1305pieces.zig"),
    @embedFile("engine/cryptoengines.zig"),
    @embedFile("curve/decodepoint.zig"),
    @embedFile("curve/multiplypoint.zig"),
    @embedFile("curve/addpoints.zig"),
    @embedFile("curve/negatepoint.zig"),
    @embedFile("curve/maptocurve.zig"),
    @embedFile("curve/reducescalar.zig"),
    @embedFile("curve/addscalars.zig"),
    @embedFile("cmac/cmacpieces.zig"),
};

fn lvoRandomBytes(cb: *CryptoBase, buffer: *anyopaque, length: u32) callconv(.c) void {
    return RandomBytes(cb, buffer, length);
}
fn lvoInitHash(cb: *CryptoBase, context: *crypto.HashContext, algorithm: u32) callconv(.c) i32 {
    return InitHash(cb, context, algorithm);
}
fn lvoUpdateHash(cb: *CryptoBase, context: *crypto.HashContext, data: ?*const anyopaque, length: u32) callconv(.c) void {
    return UpdateHash(cb, context, data, length);
}
fn lvoFinishHash(cb: *CryptoBase, context: *crypto.HashContext, digest: *anyopaque) callconv(.c) u32 {
    return FinishHash(cb, context, digest);
}
fn lvoInitHmac(cb: *CryptoBase, context: *crypto.HmacContext, algorithm: u32, key: ?*const anyopaque, key_length: u32) callconv(.c) i32 {
    return InitHmac(cb, context, algorithm, key, key_length);
}
fn lvoUpdateHmac(cb: *CryptoBase, context: *crypto.HmacContext, data: ?*const anyopaque, length: u32) callconv(.c) void {
    return UpdateHmac(cb, context, data, length);
}
fn lvoFinishHmac(cb: *CryptoBase, context: *crypto.HmacContext, mac: *anyopaque) callconv(.c) u32 {
    return FinishHmac(cb, context, mac);
}
fn lvoInitCipher(cb: *CryptoBase, context: *crypto.CipherContext, mode: u32, key: *const anyopaque, key_length: u32, iv: ?*const anyopaque) callconv(.c) i32 {
    return InitCipher(cb, context, mode, key, key_length, iv);
}
fn lvoUpdateCipher(cb: *CryptoBase, context: *crypto.CipherContext, input: ?*const anyopaque, output: ?*anyopaque, length: u32) callconv(.c) i32 {
    return UpdateCipher(cb, context, input, output, length);
}
fn lvoSealGcm(cb: *CryptoBase, message: *const crypto.GcmMessage) callconv(.c) i32 {
    return SealGcm(cb, message);
}
fn lvoOpenGcm(cb: *CryptoBase, message: *const crypto.GcmMessage) callconv(.c) i32 {
    return OpenGcm(cb, message);
}
fn lvoModExp(cb: *CryptoBase, result: *anyopaque, base_value: *const crypto.Number, exponent: *const crypto.Number, modulus: *const crypto.Number) callconv(.c) i32 {
    return ModExp(cb, result, base_value, exponent, modulus);
}
fn lvoHkdfExtract(cb: *CryptoBase, algorithm: u32, salt: *const crypto.Bytes, material: *const crypto.Bytes, prk: *anyopaque) callconv(.c) i32 {
    return HkdfExtract(cb, algorithm, salt, material, prk);
}
fn lvoHkdfExpand(cb: *CryptoBase, algorithm: u32, prk: *const crypto.Bytes, info: *const crypto.Bytes, output: *anyopaque, length: u32) callconv(.c) i32 {
    return HkdfExpand(cb, algorithm, prk, info, output, length);
}
fn lvoMakeKeyPair(cb: *CryptoBase, curve: u32, private_key: *anyopaque, public_key: *anyopaque, public_length: *u32) callconv(.c) i32 {
    return MakeKeyPair(cb, curve, private_key, public_key, public_length);
}
fn lvoSharedSecret(cb: *CryptoBase, curve: u32, private_key: *const anyopaque, peer: *const crypto.Bytes, secret: *anyopaque) callconv(.c) i32 {
    return SharedSecret(cb, curve, private_key, peer, secret);
}
fn lvoVerifySignature(cb: *CryptoBase, algorithm: u32, key: *const crypto.PublicKey, digest: *const crypto.Bytes, signature: *const crypto.Bytes) callconv(.c) i32 {
    return VerifySignature(cb, algorithm, key, digest, signature);
}
fn lvoSign(cb: *CryptoBase, algorithm: u32, private_key: *const anyopaque, message: *const crypto.Bytes, signature: *anyopaque) callconv(.c) i32 {
    return Sign(cb, algorithm, private_key, message, signature);
}
fn lvoKemKeyPair(cb: *CryptoBase, kem: u32, public_key: *anyopaque, private_key: *anyopaque) callconv(.c) i32 {
    return KemKeyPair(cb, kem, public_key, private_key);
}
fn lvoEncapsulate(cb: *CryptoBase, kem: u32, public_key: *const crypto.Bytes, ciphertext: *anyopaque, secret: *anyopaque) callconv(.c) i32 {
    return Encapsulate(cb, kem, public_key, ciphertext, secret);
}
fn lvoDecapsulate(cb: *CryptoBase, kem: u32, private_key: *const anyopaque, ciphertext: *const crypto.Bytes, secret: *anyopaque) callconv(.c) i32 {
    return Decapsulate(cb, kem, private_key, ciphertext, secret);
}
fn lvoHashPieces(cb: *CryptoBase, algorithm: u32, pieces: ?[*]const crypto.Bytes, count: u32, digest: *anyopaque) callconv(.c) u32 {
    return HashPieces(cb, algorithm, pieces, count, digest);
}
fn lvoHmacPieces(cb: *CryptoBase, algorithm: u32, key: ?*const anyopaque, key_length: u32, pieces: ?[*]const crypto.Bytes, count: u32, mac: *anyopaque) callconv(.c) u32 {
    return HmacPieces(cb, algorithm, key, key_length, pieces, count, mac);
}
fn lvoInitGmac(cb: *CryptoBase, context: *crypto.GmacContext, key: *const anyopaque, key_length: u32, nonce: *const anyopaque, nonce_length: u32) callconv(.c) i32 {
    return InitGmac(cb, context, key, key_length, nonce, nonce_length);
}
fn lvoUpdateGmac(cb: *CryptoBase, context: *crypto.GmacContext, data: ?*const anyopaque, length: u32) callconv(.c) void {
    return UpdateGmac(cb, context, data, length);
}
fn lvoFinishGmac(cb: *CryptoBase, context: *crypto.GmacContext, tag: *anyopaque) callconv(.c) i32 {
    return FinishGmac(cb, context, tag);
}
fn lvoSealChaChaPoly(cb: *CryptoBase, message: *const crypto.AeadMessage) callconv(.c) i32 {
    return SealChaChaPoly(cb, message);
}
fn lvoOpenChaChaPoly(cb: *CryptoBase, message: *const crypto.AeadMessage) callconv(.c) i32 {
    return OpenChaChaPoly(cb, message);
}
fn lvoPoly1305Pieces(cb: *CryptoBase, key: *const [32]u8, pieces: ?[*]const crypto.Bytes, count: u32, tag: *[16]u8) callconv(.c) i32 {
    return Poly1305Pieces(cb, key, pieces, count, tag);
}
fn lvoCryptoEngines(cb: *CryptoBase) callconv(.c) u32 {
    return CryptoEngines(cb);
}

fn lvoDecodePoint(cb: *CryptoBase, curve: u32, encoded: *const crypto.Bytes, point: *anyopaque) callconv(.c) i32 {
    return DecodePoint(cb, curve, encoded, point);
}

fn lvoMultiplyPoint(cb: *CryptoBase, curve: u32, scalar: *const anyopaque, point: ?*const anyopaque, result: *anyopaque) callconv(.c) i32 {
    return MultiplyPoint(cb, curve, scalar, point, result);
}

fn lvoAddPoints(cb: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, result: *anyopaque) callconv(.c) i32 {
    return AddPoints(cb, curve, first, second, result);
}

fn lvoNegatePoint(cb: *CryptoBase, curve: u32, point: *const anyopaque, result: *anyopaque) callconv(.c) i32 {
    return NegatePoint(cb, curve, point, result);
}

fn lvoMapToCurve(cb: *CryptoBase, curve: u32, value: *const crypto.Bytes, point: *anyopaque) callconv(.c) i32 {
    return MapToCurve(cb, curve, value, point);
}

fn lvoReduceScalar(cb: *CryptoBase, curve: u32, how: u32, value: *const crypto.Bytes, scalar: *anyopaque) callconv(.c) i32 {
    return ReduceScalar(cb, curve, how, value, scalar);
}

fn lvoAddScalars(cb: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, sum: *anyopaque) callconv(.c) i32 {
    return AddScalars(cb, curve, first, second, sum);
}

fn lvoCmacPieces(cb: *CryptoBase, key: *const anyopaque, key_length: u32, pieces: ?[*]const crypto.Bytes, count: u32, mac: *[16]u8) callconv(.c) i32 {
    return CmacPieces(cb, key, key_length, pieces, count, mac);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(crypto_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoRandomBytes),
    vec(lvoInitHash),
    vec(lvoUpdateHash),
    vec(lvoFinishHash),
    vec(lvoInitHmac),
    vec(lvoUpdateHmac),
    vec(lvoFinishHmac),
    vec(lvoInitCipher),
    vec(lvoUpdateCipher),
    vec(lvoSealGcm),
    vec(lvoOpenGcm),
    vec(lvoModExp),
    vec(lvoHkdfExtract),
    vec(lvoHkdfExpand),
    vec(lvoMakeKeyPair),
    vec(lvoSharedSecret),
    vec(lvoVerifySignature),
    vec(lvoSign),
    vec(lvoKemKeyPair),
    vec(lvoEncapsulate),
    vec(lvoDecapsulate),
    vec(lvoHashPieces),
    vec(lvoHmacPieces),
    vec(lvoInitGmac),
    vec(lvoUpdateGmac),
    vec(lvoFinishGmac),
    vec(lvoSealChaChaPoly),
    vec(lvoOpenChaChaPoly),
    vec(lvoPoly1305Pieces),
    vec(lvoCryptoEngines),
    vec(lvoDecodePoint),
    vec(lvoMultiplyPoint),
    vec(lvoAddPoints),
    vec(lvoNegatePoint),
    vec(lvoMapToCurve),
    vec(lvoReduceScalar),
    vec(lvoAddScalars),
    vec(lvoCmacPieces),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
    inline for (@typeInfo(LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(@This(), "lvo" ++ d.name)), vectors[index]);
    }
}

test "every wrapper hands its parameters on, in order, to the call it is named after" {
    try exec.libraries.checkForwarding(@embedFile("crypto_lvo.zig"), LVO, &.{});
}
