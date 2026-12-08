// SPDX-License-Identifier: MIT
//! crypto.library's structures and constants: the hash, HMAC and cipher
//! contexts a caller keeps, the AES-GCM message, the numbers ModExp
//! takes, the curves, their keys and scalars, the signature algorithms,
//! and the error codes. The calls are in `sdk.interface.crypto`.
//!
//! A context is the caller's: it lives wherever the caller puts it (on
//! the stack, in its own structure), holds the whole state of one
//! computation, and needs no freeing. Any number of them may be in use
//! at once, by any number of tasks; the library takes the chip's engine
//! for the length of one call and leaves nothing of a context in it. Its
//! fields are the library's to read and write - a caller only hands it
//! over.
//!
//! Each context starts with its size, which `.{}` fills in, and ends in
//! reserved bytes. The Init call refuses a context whose size is less
//! than the library's own idea of it, before writing anything, and a
//! later version that needs more of a context takes it from the
//! reserved bytes or from a size a new program declares - the calls stay
//! the same.
//!
//! Every byte string is in the order it has on the wire: a digest, a key,
//! an IV, and a number for ModExp, most significant byte first; a key on
//! a curve in the form its standard gives it (below).

/// The library's name, for OpenLibrary.
pub const CRYPTONAME = "crypto.library";

// --- errors -------------------------------------------------------------------

/// What a call that can fail answers: 0, or one of these.
pub const CRYPTOERR_OK: i32 = 0;
/// An algorithm or a cipher mode the library does not have.
pub const CRYPTOERR_ALGORITHM: i32 = -1;
/// A key whose length the cipher does not take (AES: 16 or 32 bytes;
/// ChaCha20: 32).
pub const CRYPTOERR_KEY: i32 = -2;
/// A length the call cannot take: not a whole number of blocks where it
/// has to be, a nonce of none, a number longer than the engine's.
pub const CRYPTOERR_LENGTH: i32 = -3;
/// OpenGcm, OpenChaChaPoly: the tag does not match; nothing was written
/// to the output.
pub const CRYPTOERR_TAG: i32 = -4;
/// ModExp: a modulus that is even, or less than 3.
pub const CRYPTOERR_NUMBER: i32 = -5;
/// An Init call: a context whose `size` is less than this version of
/// the library's; nothing was written to it.
pub const CRYPTOERR_CONTEXT: i32 = -6;
/// VerifySignature: the signature is not the key's over that digest.
pub const CRYPTOERR_SIGNATURE: i32 = -7;

// --- hashes -------------------------------------------------------------------

/// The hash algorithms, for InitHash and InitHmac.
pub const HASH_SHA1: u32 = 1;
pub const HASH_SHA224: u32 = 2;
pub const HASH_SHA256: u32 = 3;
pub const HASH_SHA384: u32 = 4;
pub const HASH_SHA512: u32 = 5;
/// MD5 and MD4 (since 1.4), for the protocols that are built on them -
/// NTLM's logon, PPP's CHAP. Neither keeps a secret any more: nothing new
/// should rest on them.
pub const HASH_MD5: u32 = 6;
pub const HASH_MD4: u32 = 7;

/// The longest digest there is, SHA-512's: a buffer this long takes any.
pub const DIGEST_MAX: u32 = 64;
/// The longest block there is, SHA-384's and SHA-512's.
pub const HASH_BLOCK_MAX: u32 = 128;

/// The bytes of an algorithm's digest, or 0 for one there is not.
pub inline fn digestLength(algorithm: u32) u32 {
    return switch (algorithm) {
        HASH_SHA1 => 20,
        HASH_SHA224 => 28,
        HASH_SHA256 => 32,
        HASH_SHA384 => 48,
        HASH_SHA512 => 64,
        HASH_MD5, HASH_MD4 => 16,
        else => 0,
    };
}

/// The bytes of an algorithm's block, or 0 for one there is not.
pub inline fn blockLength(algorithm: u32) u32 {
    return switch (algorithm) {
        HASH_SHA1, HASH_SHA224, HASH_SHA256, HASH_MD5, HASH_MD4 => 64,
        HASH_SHA384, HASH_SHA512 => 128,
        else => 0,
    };
}

/// One hash under way: InitHash, UpdateHash as often as there is data,
/// FinishHash. 256 bytes.
///
/// It holds no pointer, so a copy of it is a second hash that goes on
/// from the same point: finish the copy for the digest of everything so
/// far and keep feeding the original - how a protocol takes the hash of
/// its messages part of the way through.
pub const HashContext = extern struct {
    /// The context's size in bytes, as the program was built with it.
    size: u32 = @sizeOf(HashContext),
    /// HASH_*; 0 until InitHash.
    algorithm: u32 = 0,
    /// Whether a block has gone through the engine yet: before the
    /// first, the engine starts from the algorithm's own initial state.
    started: u32 = 0,
    /// The bytes waiting in `buffer` for a whole block.
    buffered: u32 = 0,
    /// The bytes hashed so far, those in the buffer included.
    total: u64 align(4) = 0,
    /// The state between blocks, as the digest's bytes are laid out.
    state: [16]u32 = @splat(0),
    buffer: [HASH_BLOCK_MAX]u8 = @splat(0),
    reserved: [40]u8 = @splat(0),
};

/// One HMAC under way: InitHmac, UpdateHmac, FinishHmac. The inner hash,
/// and the outer one with the key's block already through it. 528 bytes.
pub const HmacContext = extern struct {
    /// The context's size in bytes, as the program was built with it.
    size: u32 = @sizeOf(HmacContext),
    reserved: [12]u8 = @splat(0),
    inner: HashContext = .{},
    outer: HashContext = .{},
};

// --- ciphers ------------------------------------------------------------------

/// AES's block, and what CBC's IV and CTR's counter block are.
pub const AES_BLOCK: u32 = 16;

/// The cipher modes, for InitCipher. ECB and CBC take whole blocks; CTR
/// takes any length and carries the rest of a block to the next call.
pub const CIPHER_AES_ECB: u32 = 1;
pub const CIPHER_AES_CBC: u32 = 2;
pub const CIPHER_AES_CTR: u32 = 3;
/// ChaCha20 (RFC 8439), since 2.13: a key of 32 bytes, and an IV of 16
/// - the state's last four words, as the RFC lays them out: the 32-bit
/// block counter, little-endian, then the 12-byte nonce. Any length, the
/// rest of a 64-byte block carried to the next call, as CTR does. SSH's
/// form of it, a 64-bit counter and a 64-bit nonce, is the same 16 bytes:
/// the counter counts in its first four bytes only, which no message of
/// less than 256 GiB tells apart.
pub const CIPHER_CHACHA20: u32 = 4;
/// Or-ed into the mode: decrypt. CTR and ChaCha20 are the same both ways
/// and ignore it.
pub const CIPHERF_DECRYPT: u32 = 1 << 16;

/// One cipher under way: InitCipher, then UpdateCipher over the data.
/// 128 bytes.
pub const CipherContext = extern struct {
    /// The context's size in bytes, as the program was built with it.
    size: u32 = @sizeOf(CipherContext),
    /// CIPHER_*, CIPHERF_DECRYPT or-ed in.
    mode: u32 = 0,
    /// 16 or 32; ChaCha20: 32.
    key_length: u32 = 0,
    key: [32]u8 = @splat(0),
    /// CBC: the last ciphertext block. CTR: the next counter block.
    /// ChaCha20: the block counter and the nonce of the block under way.
    chain: [AES_BLOCK]u8 = @splat(0),
    /// CTR: the key stream of the counter block last used, and how much
    /// of it is used up. ChaCha20: `stream` unused, `stream_used` the
    /// bytes of the block under way already used (0 to 63).
    stream: [AES_BLOCK]u8 = @splat(0),
    stream_used: u32 = AES_BLOCK,
    reserved: [48]u8 = @splat(0),
};

/// AES-GCM's tag: 16 bytes, always.
pub const GCM_TAG: u32 = 16;

/// AES-CMAC's MAC, from CmacPieces (since 2.14): 16 bytes, always.
pub const CMAC_TAG: u32 = 16;

/// One GMAC under way: InitGmac, UpdateGmac over the data, FinishGmac -
/// GCM's tag over data it only authenticates, the tag SealGcm gives a
/// message of header alone. 160 bytes.
pub const GmacContext = extern struct {
    /// The context's size in bytes, as the program was built with it.
    size: u32 = @sizeOf(GmacContext),
    /// 16 or 32; 0 until InitGmac.
    key_length: u32 = 0,
    /// The bytes waiting in `partial` for a whole block.
    buffered: u32 = 0,
    reserved0: u32 = 0,
    /// The bytes taken so far, those in `partial` included.
    total: u64 align(4) = 0,
    key: [32]u8 = @splat(0),
    /// The hash key H = E(K, 0), and the tag's mask E(K, J0).
    hash_key: [AES_BLOCK]u8 = @splat(0),
    mask: [AES_BLOCK]u8 = @splat(0),
    /// GHASH's running value over the whole blocks so far.
    state: [AES_BLOCK]u8 = @splat(0),
    partial: [AES_BLOCK]u8 = @splat(0),
    reserved: [40]u8 = @splat(0),
};

comptime {
    if (@sizeOf(HashContext) != 256 or @sizeOf(HmacContext) != 528 or @sizeOf(CipherContext) != 128 or @sizeOf(GmacContext) != 160) {
        @compileError("crypto.library: a context's size moved; it is part of the ABI");
    }
}

/// One message for SealGcm or OpenGcm. SealGcm encrypts `input` into
/// `output` and writes the tag; OpenGcm checks the tag, and only then
/// decrypts `input` into `output`. `input` and `output` may be the same.
pub const GcmMessage = extern struct {
    key: [*]const u8,
    /// 16 or 32.
    key_length: u32,
    nonce: [*]const u8,
    /// 12 is what GCM is made for; any length but 0 is taken.
    nonce_length: u32,
    /// Authenticated and not encrypted: a header. Null when `aad_length`
    /// is 0.
    aad: ?[*]const u8 = null,
    aad_length: u32 = 0,
    input: ?[*]const u8 = null,
    output: ?[*]u8 = null,
    length: u32 = 0,
    /// SealGcm writes it, OpenGcm reads it.
    tag: *[GCM_TAG]u8,
};

/// ChaCha20-Poly1305's key, nonce and tag (RFC 8439), since 2.13.
pub const CHACHA_KEY: u32 = 32;
pub const CHACHA_NONCE: u32 = 12;
pub const POLY1305_TAG: u32 = 16;
/// Poly1305's one-time key, for Poly1305Pieces: r, then s.
pub const POLY1305_KEY: u32 = 32;

/// One message for SealChaChaPoly or OpenChaChaPoly: the same fields as
/// GCM's, with a key of 32 bytes and a nonce of 12.
pub const AeadMessage = GcmMessage;

// --- engines ------------------------------------------------------------------

/// CryptoEngines' bits, since 2.13: which work runs on hardware - an
/// engine of the chip's, or the core's own instructions - and not in
/// software. AES's rounds; GHASH's multiplications, so all of AES-GCM
/// with CRYPTOENG_AES; SHA-256 (and SHA-224, SHA-1); SHA-512 (and
/// SHA-384). A protocol that can choose prefers ChaCha20-Poly1305 where
/// CRYPTOENG_AES is clear: there it is the faster of the two, and takes
/// the same time whatever the key, which AES in software does not
/// everywhere.
pub const CRYPTOENG_AES: u32 = 1 << 0;
pub const CRYPTOENG_GHASH: u32 = 1 << 1;
pub const CRYPTOENG_SHA256: u32 = 1 << 2;
pub const CRYPTOENG_SHA512: u32 = 1 << 3;

// --- numbers ------------------------------------------------------------------

/// The longest number ModExp takes: 4096 bits.
pub const NUMBER_MAX: u32 = 512;

/// A non-negative number for ModExp: `length` bytes, most significant
/// first. Leading zero bytes are allowed.
pub const Number = extern struct {
    bytes: [*]const u8,
    length: u32,
};

// --- byte strings -------------------------------------------------------------

/// Bytes a call reads: `length` of them at `bytes`, which may be null when
/// `length` is 0.
pub const Bytes = extern struct {
    bytes: ?[*]const u8 = null,
    length: u32 = 0,

    pub fn of(slice: []const u8) Bytes {
        return .{ .bytes = slice.ptr, .length = @intCast(slice.len) };
    }
};

// --- curves -------------------------------------------------------------------

/// The curves, for MakeKeyPair and SharedSecret.
/// Curve25519 for key agreement (RFC 7748): keys of 32 bytes each, as the
/// RFC writes them.
pub const CURVE_X25519: u32 = 1;
/// NIST P-256 (secp256r1): a private key of 32 bytes, most significant
/// first; a public key as an uncompressed point of 65 (`04 || X || Y`,
/// SEC 1); a shared secret of 32, the point's X.
pub const CURVE_P256: u32 = 2;
/// NIST P-384 (secp384r1): the same with 48 bytes, a public key of 97.
pub const CURVE_P384: u32 = 3;
/// Edwards25519 for signatures (Ed25519, RFC 8032): a private key of 32
/// bytes (the seed), a public key of 32. No shared secret.
pub const CURVE_ED25519: u32 = 4;

/// The longest private key, public key and shared secret there is: a
/// buffer this long takes any curve's.
pub const CURVE_PRIVATE_MAX: u32 = 48;
pub const CURVE_PUBLIC_MAX: u32 = 97;
pub const CURVE_SECRET_MAX: u32 = 48;

/// How ReduceScalar makes a number a scalar of a P-curve (since 2.14).
/// The scalars are as long as the curve's coordinates, most significant
/// byte first; a point the point calls take and give is uncompressed.
/// The value modulo the order: 0 to the order less one, from a value of
/// up to twice a scalar's bytes.
pub const SCALAR_REDUCE: u32 = 1;
/// The value modulo the order less one, plus one: 1 to the order less
/// one, from a value of up to a scalar's bytes.
pub const SCALAR_NONZERO: u32 = 2;

/// The bytes of a curve's private key, or 0 for one there is not.
pub inline fn privateLength(curve: u32) u32 {
    return switch (curve) {
        CURVE_X25519, CURVE_P256, CURVE_ED25519 => 32,
        CURVE_P384 => 48,
        else => 0,
    };
}

/// The bytes of a curve's public key, or 0 for one there is not.
pub inline fn publicLength(curve: u32) u32 {
    return switch (curve) {
        CURVE_X25519, CURVE_ED25519 => 32,
        CURVE_P256 => 65,
        CURVE_P384 => 97,
        else => 0,
    };
}

/// The bytes of the secret SharedSecret makes on a curve, or 0 for one it
/// makes none on.
pub inline fn secretLength(curve: u32) u32 {
    return switch (curve) {
        CURVE_X25519, CURVE_P256 => 32,
        CURVE_P384 => 48,
        else => 0,
    };
}

// --- signatures ---------------------------------------------------------------

/// The signature algorithms, for VerifySignature and Sign.
/// RSA, PKCS #1 v1.5 (RFC 8017, 8.2), over a digest of SHA-256, -384 or
/// -512.
pub const SIG_RSA_PKCS1_SHA256: u32 = 1;
pub const SIG_RSA_PKCS1_SHA384: u32 = 2;
pub const SIG_RSA_PKCS1_SHA512: u32 = 3;
/// RSA-PSS (RFC 8017, 8.1), the mask made with MGF1 over the same hash;
/// any salt length.
pub const SIG_RSA_PSS_SHA256: u32 = 4;
pub const SIG_RSA_PSS_SHA384: u32 = 5;
pub const SIG_RSA_PSS_SHA512: u32 = 6;
/// ECDSA on P-256 or P-384, over a digest of any length (one longer
/// than the curve is cut to its size); the signature DER-encoded, as
/// certificates and TLS carry it.
pub const SIG_ECDSA_P256: u32 = 7;
pub const SIG_ECDSA_P384: u32 = 8;
/// Ed25519 (RFC 8032): over the whole message, not a digest; a signature
/// of 64 bytes.
pub const SIG_ED25519: u32 = 9;

/// The bytes of an Ed25519 signature.
pub const SIGNATURE_ED25519: u32 = 64;

/// A public key, for VerifySignature: an RSA key's modulus and exponent
/// as numbers (most significant byte first), or a point on a curve in
/// its curve's form (above). What the algorithm does not use is left
/// empty.
pub const PublicKey = extern struct {
    modulus: Bytes = .{},
    exponent: Bytes = .{},
    point: Bytes = .{},
};

// --- key encapsulation --------------------------------------------------------

/// The key encapsulation mechanisms, for KemKeyPair, Encapsulate and
/// Decapsulate. ML-KEM-768 (FIPS 203): a public key - the encapsulation
/// key - of 1184 bytes, a private key - the decapsulation key, in FIPS
/// 203's form - of 2400, a ciphertext of 1088, a shared secret of 32.
pub const KEM_MLKEM768: u32 = 1;

pub const MLKEM768_PUBLIC: u32 = 1184;
pub const MLKEM768_PRIVATE: u32 = 2400;
pub const MLKEM768_CIPHERTEXT: u32 = 1088;
/// Every KEM's shared secret.
pub const KEM_SECRET: u32 = 32;
