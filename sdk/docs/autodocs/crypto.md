# crypto.library

crypto.library's functions: random bytes, hashes, HMAC, HKDF, AES,
AES-CMAC and modular exponentiation on the chip's own engines; ChaCha20
and Poly1305; key agreement and signatures on X25519, Ed25519, P-256
and P-384, the P-curves' points and scalars, and RSA signatures.
A hash, an HMAC or a cipher under way is a context the caller keeps
(sdk.crypto); a call that can fail answers 0 or a CRYPTOERR_* code.

Generated from the source by `./zig build autodoc`.

## Index

- [AddPoints](#addpoints) - Adds two points of a P-curve: the curve's group operation.
- [AddScalars](#addscalars) - Adds two scalars of a P-curve modulo the order of its generator.
- [CmacPieces](#cmacpieces) - AES-CMAC (RFC 4493, NIST SP 800-38B) with a key over a message given in any number of pieces.
- [CryptoEngines](#cryptoengines) - Says which work runs on hardware here - an engine of the chip's, or the core's own instructions - and so which algorithms are the fast ones.
- [Decapsulate](#decapsulate) - Takes the secret out of a ciphertext Encapsulate made for one's own public key.
- [DecodePoint](#decodepoint) - Reads a point of a P-curve in any of the forms it is sent in, checks that it lies on the curve, and writes it uncompressed - the form the other point calls take.
- [Encapsulate](#encapsulate) - Makes a secret for the owner of a public key, and the ciphertext that gives it to them: they take it out with Decapsulate, and nobody else can.
- [FinishGmac](#finishgmac) - Ends a GMAC: its tag, and the context wiped.
- [FinishHash](#finishhash) - Ends a hash and writes its digest.
- [FinishHmac](#finishhmac) - Ends an HMAC and writes the MAC.
- [HashPieces](#hashpieces) - Hashes a message given whole, in any number of pieces, in one call.
- [HkdfExpand](#hkdfexpand) - Expands a pseudorandom key into keying material of a given length (HKDF-Expand, RFC 5869).
- [HkdfExtract](#hkdfextract) - Extracts a pseudorandom key from input keying material and a salt (HKDF-Extract, RFC 5869).
- [HmacPieces](#hmacpieces) - Makes the HMAC of a message given whole, in any number of pieces, in one call.
- [InitCipher](#initcipher) - Sets up a context for AES in one mode, or for ChaCha20, with a key and an IV.
- [InitGmac](#initgmac) - Sets up a context for a GMAC - GCM's tag over data it only authenticates - whose data comes in pieces.
- [InitHash](#inithash) - Sets up a context for a new hash of one algorithm.
- [InitHmac](#inithmac) - Sets up a context for a new HMAC with one hash algorithm and a key.
- [KemKeyPair](#kemkeypair) - Makes a key pair for a key encapsulation mechanism: a public key that others encapsulate secrets to, and the private key that takes them out again.
- [MakeKeyPair](#makekeypair) - Makes a key pair on a curve: a private key from the chip's random number generator, and the public key that goes with it.
- [MapToCurve](#maptocurve) - Takes a number to a point of a P-curve by the simplified Shallue-van de Woestijne-Ulas map: the step of a hash to the curve that turns a hash's output into a point, with no point's discrete logarithm known.
- [ModExp](#modexp) - Raises a number to a power modulo another.
- [MultiplyPoint](#multiplypoint) - Multiplies a point of a P-curve, or the curve's generator, by a number: the scalar multiplication every protocol on the curve is built from.
- [NegatePoint](#negatepoint) - Negates a point of a P-curve: the point that added to it gives the point at infinity.
- [OpenChaChaPoly](#openchachapoly) - Checks a message's ChaCha20-Poly1305 tag and, if it is right, decrypts it.
- [OpenGcm](#opengcm) - Checks a message's AES-GCM tag and, if it is right, decrypts it.
- [Poly1305Pieces](#poly1305pieces) - Poly1305 (RFC 8439, 2.5) with a one-time key over a message given in any number of pieces.
- [RandomBytes](#randombytes) - Fills a buffer with random bytes.
- [ReduceScalar](#reducescalar) - Makes a number a scalar of a P-curve: a number below the order of the curve's generator, as long as a coordinate.
- [SealChaChaPoly](#sealchachapoly) - Encrypts a message with ChaCha20-Poly1305 (RFC 8439) and writes its tag.
- [SealGcm](#sealgcm) - Encrypts a message with AES-GCM and writes its tag.
- [SharedSecret](#sharedsecret) - Works out the secret one's own private key shares with the owner of a public key: Diffie-Hellman on a curve.
- [Sign](#sign) - Signs a message with a private key: Ed25519.
- [UpdateCipher](#updatecipher) - Encrypts or decrypts data with the context's cipher.
- [UpdateGmac](#updategmac) - Adds data to a GMAC under way.
- [UpdateHash](#updatehash) - Adds bytes to a hash under way.
- [UpdateHmac](#updatehmac) - Adds bytes to an HMAC under way.
- [VerifySignature](#verifysignature) - Checks a signature with a public key: RSA in both its encodings, ECDSA on P-256 and P-384, and Ed25519.

## AddPoints

Adds two points of a P-curve: the curve's group operation.

**SYNOPSIS**

```zig
fn AddPoints(cb: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, result: *anyopaque) i32
```

**SINCE**

2.14. LVO -148.

**INPUTS**

- `curve`: CURVE_P256 or CURVE_P384.
- `first`, `second`: the points, uncompressed (`publicLength(curve)`
  bytes each); they may be the same point.
- `result`: room for `publicLength(curve)` bytes; it may be the same
  memory as either point.

**RESULT**

CRYPTOERR_OK, with the sum written uncompressed; CRYPTOERR_ALGORITHM
for a curve that is not a P-curve; CRYPTOERR_KEY for a point not on
the curve, or a sum that is the point at infinity (a point and its
negation) - nothing is written then.

**BEHAVIOR**

The complete addition formulas for a = -3: one sequence of field
operations for any two points, equal ones included, so the work does
not show which they were. Both points are checked to lie on the
curve first.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the sum is the caller's.

**NOTES**

802.11's hash to element adds the two points MapToCurve gives (PT =
P1 + P2), and SAE's shared secret is the peer's scalar times the
password element plus the peer's element, times one's own random
number.

**BUGS**

None known.

**SEE ALSO**

`MultiplyPoint`, `NegatePoint`, `MapToCurve`

**EXAMPLES**

```zig
var sum: [65]u8 = undefined;
if (cb.AddPoints(crypto.CURVE_P256, &first, &second, &sum) != crypto.CRYPTOERR_OK) return error.Infinity;
```

## AddScalars

Adds two scalars of a P-curve modulo the order of its generator.

**SYNOPSIS**

```zig
fn AddScalars(cb: *CryptoBase, curve: u32, first: *const anyopaque, second: *const anyopaque, sum: *anyopaque) i32
```

**SINCE**

2.14. LVO -164.

**INPUTS**

- `curve`: CURVE_P256 or CURVE_P384.
- `first`, `second`: the scalars, `privateLength(curve)` bytes each,
  most significant first. Any values: each is taken modulo the order.
- `sum`: room for `privateLength(curve)` bytes; it may be the same
  memory as either scalar.

**RESULT**

CRYPTOERR_OK, with the sum written, most significant byte first, 0 to
the order less one; CRYPTOERR_ALGORITHM for a curve that is not a
P-curve - nothing is written then.

**BEHAVIOR**

Each scalar is reduced modulo the order, and the sum is reduced once
more by a subtraction a mask keeps or drops: the same steps for
every pair.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and what the scalars left in the library is
wiped before the call returns.

**NOTES**

SAE's commit scalar is its random number plus its mask, and the
handshake's keys are drawn from the two sides' commit scalars added
together.

**BUGS**

None known.

**SEE ALSO**

`ReduceScalar`, `MultiplyPoint`

**EXAMPLES**

```zig
var commit_scalar: [32]u8 = undefined;
_ = cb.AddScalars(crypto.CURVE_P256, &random, &mask, &commit_scalar);
```

## CmacPieces

AES-CMAC (RFC 4493, NIST SP 800-38B) with a key over a message given in any number of pieces.

**SYNOPSIS**

```zig
fn CmacPieces(cb: *CryptoBase, key: *const anyopaque, key_length: u32, pieces: ?[*]const Bytes, count: u32, mac: *[16]u8) i32
```

**SINCE**

2.14. LVO -168.

**INPUTS**

- `key`: the AES key.
- `key_length`: 16 (AES-128-CMAC) or 32 (AES-256-CMAC).
- `pieces`: `count` pieces of the message, in order; null when
  `count` is 0. A piece may be empty, its `bytes` then null.
- `count`: how many pieces; 0 for the empty message.
- `mac`: where the CMAC_TAG (16) bytes of the MAC go.

**RESULT**

CRYPTOERR_OK, with the MAC written; CRYPTOERR_KEY for a key length
AES does not take; CRYPTOERR_LENGTH for `pieces` null with `count`
above 0, or a piece with bytes to read and `bytes` null - nothing is
written then.

**BEHAVIOR**

The two subkeys come from the key's encryption of the zero block,
doubled once and twice in GF(2^128). The message runs through AES in
CBC from a zero block, the last block exclusive-ored with the first
subkey when it is whole, and padded with 80 00 ... and exclusive-ored
with the second when it is not (the empty message included). The
last block is held back until the pieces end, so how the message is
cut makes no difference.

**CONTEXT**

- Waits: for the AES engine, while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the subkeys and the chaining block are wiped
before the call returns.

**NOTES**

802.11 uses it twice: the MIC of the EAPOL-Key frames of a
handshake whose key management is SAE (AES-128-CMAC under the KCK),
and BIP-CMAC-128, the MIC that protects broadcast management frames
(the first 8 bytes of AES-128-CMAC under the IGTK). The MAC is
compared by the caller, every byte of it, whatever the first
difference.

**BUGS**

None known.

**SEE ALSO**

`HmacPieces`, `InitGmac`, `Poly1305Pieces`

**EXAMPLES**

```zig
var mic: [crypto.CMAC_TAG]u8 = undefined;
const pieces = [_]crypto.Bytes{ .of(&aad), .of(body) };
if (cb.CmacPieces(&igtk, 16, &pieces, pieces.len, &mic) != crypto.CRYPTOERR_OK) return error.Mic;
```

## CryptoEngines

Says which work runs on hardware here - an engine of the chip's, or the core's own instructions - and so which algorithms are the fast ones.

**SYNOPSIS**

```zig
fn CryptoEngines(cb: *CryptoBase) u32
```

**SINCE**

2.13. LVO -136.

**INPUTS**

None.

**RESULT**

CRYPTOENG_* bits: CRYPTOENG_AES for AES's rounds, CRYPTOENG_GHASH for
GCM's multiplications, CRYPTOENG_SHA256 for SHA-1, SHA-224 and
SHA-256, CRYPTOENG_SHA512 for SHA-384 and SHA-512. A bit that is clear
is software, or the core's vector registers.

**BEHAVIOR**

The answer is the machine's and the same for every call: the S3's
engines do AES and SHA; the JH7110's (VisionFive 2) AES, all of GCM
and SHA-2; an x86-64 core AES with AES-NI, GHASH with PCLMULQDQ and
SHA-256 with the SHA extensions; an AArch64 core with the crypto
extension (the CM5's Cortex-A76) AES with AESE and AESD, GHASH with
PMULL and SHA-256 with its SHA-1 and SHA-256 instructions. An AArch64
core without it (the CM4's Cortex-A72) has none of the bits: its AES
runs on the vector registers, constant-time but not fast, and its
GHASH and SHA in software. ChaCha20 and Poly1305 are software
everywhere - on the vector registers where there are some - and have
no bit.

**CONTEXT**

- Waits: on the VisionFive 2 the first call that asks sets up the
  JH7110's engine, as the first that uses it would, and may wait for
  it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

TLS and SSH ask it to put their ciphers in order: ChaCha20-Poly1305
first where CRYPTOENG_AES is clear, AES-GCM first where it is set.

**BUGS**

None known.

**SEE ALSO**

`SealChaChaPoly`, `SealGcm`

**EXAMPLES**

```zig
const fast_aes = cb.CryptoEngines() & crypto.CRYPTOENG_AES != 0;
```

## Decapsulate

Takes the secret out of a ciphertext Encapsulate made for one's own public key.

**SYNOPSIS**

```zig
fn Decapsulate(cb: *CryptoBase, kem: u32, private_key: *const anyopaque, ciphertext: *const Bytes, secret: *anyopaque) i32
```

**SINCE**

1.2. LVO -100.

**INPUTS**

- `kem`: KEM_MLKEM768.
- `private_key`: one's own, MLKEM768_PRIVATE bytes, from KemKeyPair.
- `ciphertext`: as it came: MLKEM768_CIPHERTEXT bytes.
- `secret`: room for KEM_SECRET bytes (32).

**RESULT**

CRYPTOERR_OK, with the secret written; CRYPTOERR_ALGORITHM for another
`kem`; CRYPTOERR_LENGTH for a ciphertext of the wrong length;
CRYPTOERR_KEY for a private key whose stored hash is not that of its
public key - nothing written for these.

**BEHAVIOR**

ML-KEM-768 (FIPS 203), ML-KEM.Decaps_internal: the message decrypted,
encrypted again, and the secret it gives answered when the ciphertext
is the same; when it is not - a ciphertext that was tampered with - a
secret from z and the ciphertext instead, which the other side does
not have (implicit rejection). Which of the two it was takes the same
time either way, and is not told: a wrong ciphertext shows only in
what the secret then fails to open.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do; it takes about 5 KiB of the caller's stack.

**OWNERSHIP**

The secret is the caller's: use it, then overwrite it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`KemKeyPair`, `Encapsulate`

**EXAMPLES**

```zig
var secret: [crypto.KEM_SECRET]u8 = undefined;
_ = cb.Decapsulate(crypto.KEM_MLKEM768, &private_key, &crypto.Bytes.of(ciphertext), &secret);
```

## DecodePoint

Reads a point of a P-curve in any of the forms it is sent in, checks that it lies on the curve, and writes it uncompressed - the form the other point calls take.

**SYNOPSIS**

```zig
fn DecodePoint(cb: *CryptoBase, curve: u32, encoded: *const Bytes, point: *anyopaque) i32
```

**SINCE**

2.14. LVO -140.

**INPUTS**

- `curve`: CURVE_P256 or CURVE_P384.
- `encoded`: the point, as one of
  - uncompressed (SEC 1, 2.3.3): 04, X, Y - `publicLength(curve)`
    bytes;
  - compressed: 02 for an even Y or 03 for an odd one, then X - one
    byte and a coordinate's (`privateLength(curve)`);
  - X and Y alone, without the 04 - two coordinates' bytes, as
    802.11's SAE carries an element.
- `point`: room for `publicLength(curve)` bytes; it may be the same
  memory as `encoded`'s bytes.

**RESULT**

CRYPTOERR_OK, with the point written uncompressed; CRYPTOERR_ALGORITHM
for a curve that is not a P-curve; CRYPTOERR_KEY for a length or a
first byte that is none of the forms, a coordinate not below the
field's prime, an X and Y that do not satisfy the curve's equation,
or a compressed X that no point of the curve has - nothing is written
then.

**BEHAVIOR**

A compressed point's Y is the square root of X^3 - 3X + B whose
parity the first byte names: one power (the primes are 3 modulo 4)
and a square to check it, in the same steps for every X. Whether the
call succeeds is the one thing that depends on X: so the call also
answers whether X^3 - 3X + B is a square, which is what SAE's
hunting and pecking asks of each candidate.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the point is the caller's.

**NOTES**

A peer's point goes through this call before any secret is multiplied
by it: one not on the curve is how a key is drawn out of the replies
to it. MultiplyPoint, AddPoints and NegatePoint check their points
the same way, in the uncompressed form alone.

**BUGS**

None known.

**SEE ALSO**

`MultiplyPoint`, `AddPoints`, `MapToCurve`, `SharedSecret`

**EXAMPLES**

```zig
// An SAE commit's element: X and Y of 32 bytes each.
var element: [65]u8 = undefined;
if (cb.DecodePoint(crypto.CURVE_P256, &crypto.Bytes.of(frame[34..98]), &element) != crypto.CRYPTOERR_OK) return error.BadElement;
```

## Encapsulate

Makes a secret for the owner of a public key, and the ciphertext that gives it to them: they take it out with Decapsulate, and nobody else can.

**SYNOPSIS**

```zig
fn Encapsulate(cb: *CryptoBase, kem: u32, public_key: *const Bytes, ciphertext: *anyopaque, secret: *anyopaque) i32
```

**SINCE**

1.2. LVO -96.

**INPUTS**

- `kem`: KEM_MLKEM768.
- `public_key`: the owner's, as it came: MLKEM768_PUBLIC bytes.
- `ciphertext`: room for MLKEM768_CIPHERTEXT bytes (1088).
- `secret`: room for KEM_SECRET bytes (32).

**RESULT**

CRYPTOERR_OK, with both written; CRYPTOERR_ALGORITHM for another
`kem`; CRYPTOERR_KEY for a public key of the wrong length or one that
is no key - a coefficient of its encoding not below q - with nothing
written.

**BEHAVIOR**

ML-KEM-768 (FIPS 203): the key is checked (7.2), the message m comes
from RandomBytes, and the secret and the ciphertext from it as
ML-KEM.Encaps_internal makes them.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do; it takes about 4 KiB of the caller's stack.

**OWNERSHIP**

The secret is the caller's: use it, then overwrite it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`KemKeyPair`, `Decapsulate`

**EXAMPLES**

```zig
var ciphertext: [crypto.MLKEM768_CIPHERTEXT]u8 = undefined;
var secret: [crypto.KEM_SECRET]u8 = undefined;
if (cb.Encapsulate(crypto.KEM_MLKEM768, &crypto.Bytes.of(their_key), &ciphertext, &secret) != crypto.CRYPTOERR_OK) return error.BadKey;
```

## FinishGmac

Ends a GMAC: its tag, and the context wiped.

**SYNOPSIS**

```zig
fn FinishGmac(cb: *CryptoBase, context: *GmacContext, tag: *anyopaque) i32
```

**SINCE**

2.2. LVO -120.

**INPUTS**

- `context`: set up by InitGmac, and given its data by UpdateGmac.
- `tag`: room for GCM_TAG (16) bytes.

**RESULT**

CRYPTOERR_OK, with the tag in `tag`; CRYPTOERR_CONTEXT for a context
InitGmac did not set up, and nothing is written.

**BEHAVIOR**

The bytes short of a block are padded with zeroes, the lengths block -
the data's length as a header's, and no ciphertext - goes through
GHASH, and the result is masked with E(K, J0). The context is wiped,
the key with it, its `size` kept: InitGmac starts it again.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

The caller compares the tag with the one it was sent, every byte
whatever the first that differs, so that how long the comparison
takes says nothing about where they part.

**BUGS**

None known.

**SEE ALSO**

`InitGmac`, `UpdateGmac`, `OpenGcm`

**EXAMPLES**

```zig
var tag: [crypto.GCM_TAG]u8 = undefined;
_ = cb.FinishGmac(&context, &tag);
var differ: u8 = 0;
for (tag, sent) |a, b| differ |= a ^ b;
if (differ != 0) return error.Forged;
```

## FinishHash

Ends a hash and writes its digest.

**SYNOPSIS**

```zig
fn FinishHash(cb: *CryptoBase, context: *HashContext, digest: *anyopaque) u32
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `context`: set up by InitHash, with the bytes given by UpdateHash.
- `digest`: room for the algorithm's digest - `digestLength`, or
  DIGEST_MAX for any.

**RESULT**

The digest's length in bytes: 20 for SHA-1, 28, 32, 48 or 64 for the
other SHAs, 16 for MD5 and MD4. 0 for a context InitHash did not set
up, and nothing written.

**BEHAVIOR**

The hash is padded as FIPS 180-4 says (RFC 1320 and 1321 for MD4 and
MD5, whose length goes low byte first) and its last blocks run; the
digest is written in the order it is printed and sent. The context is
wiped: to hash again it needs InitHash.

**CONTEXT**

- Waits: yes, for the SHA engine while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`InitHash`, `UpdateHash`, `FinishHmac`

**EXAMPLES**

```zig
var digest: [crypto.DIGEST_MAX]u8 = undefined;
const length = cb.FinishHash(&context, &digest);
for (digest[0..length]) |byte| _ = Printf(dl, "%02x", .{byte});
```

## FinishHmac

Ends an HMAC and writes the MAC.

**SYNOPSIS**

```zig
fn FinishHmac(cb: *CryptoBase, context: *HmacContext, mac: *anyopaque) u32
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `context`: set up by InitHmac, with the bytes given by UpdateHmac.
- `mac`: room for the hash's digest - `digestLength`, or DIGEST_MAX
  for any.

**RESULT**

The MAC's length in bytes, the hash's digest length. 0 for a context
InitHmac did not set up, and nothing written.

**BEHAVIOR**

The inner hash is finished, its digest goes through the outer hash,
and the outer digest is the MAC. The context is wiped: another MAC
with the same key needs InitHmac again.

**CONTEXT**

- Waits: yes, for the SHA engine while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A MAC received is compared with the one computed in constant time -
every byte, not up to the first that differs - or the time taken
tells an attacker how much of a forgery was right.

**BUGS**

None known.

**SEE ALSO**

`InitHmac`, `UpdateHmac`, `FinishHash`

**EXAMPLES**

```zig
var mac: [crypto.DIGEST_MAX]u8 = undefined;
const length = cb.FinishHmac(&context, &mac);
var differ: u8 = 0;
for (mac[0..length], received[0..length]) |a, b| differ |= a ^ b;
if (differ != 0) return error.Forged;
```

## HashPieces

Hashes a message given whole, in any number of pieces, in one call.

**SYNOPSIS**

```zig
fn HashPieces(cb: *CryptoBase, algorithm: u32, pieces: ?[*]const Bytes, count: u32, digest: *anyopaque) u32
```

**SINCE**

2.0. LVO -104.

**INPUTS**

- `algorithm`: HASH_SHA1, HASH_SHA224, HASH_SHA256, HASH_SHA384,
  HASH_SHA512, HASH_MD5 or HASH_MD4.
- `pieces`: `count` pieces of the message, in order; null when
  `count` is 0. A piece may be empty, its `bytes` then null.
- `count`: how many pieces; 0 for the empty message.
- `digest`: room for the digest's length (`digestLength(algorithm)`,
  at most DIGEST_MAX).

**RESULT**

The digest's length, with the digest in `digest`; 0 for a hash there
is not, for `pieces` null with `count` above 0, or for a piece with
bytes to read and `bytes` null - nothing is written then.

**BEHAVIOR**

The digest is the one InitHash, an UpdateHash per piece and
FinishHash give: how the message is cut makes no difference. Only the
pieces' bytes are read, once each, and nothing is kept between
calls.

**CONTEXT**

- Waits: yes, for the SHA engine, or the JH7110's, while another task
  has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands; the pieces are only read. What the message
left in the library is wiped before the call returns.

**NOTES**

On the JH7110 (the VisionFive 2) this is the call that can hash on
the crypto engine: SHA-224, SHA-256, SHA-384 and SHA-512 of a message
of 512 bytes or more go through it - SHA-256 at 40 MB/s against 28 in
software for 512 bytes, at 66 against 33 from 8 KiB. The engine has
no way to give back a hash half done, so the incremental calls, which
leave one between calls, hash in software. A message that is all at
hand - a file read whole, a packet in its headers and body - is
hashed with this call.

On an x86-64 core with the SHA extensions SHA-1, SHA-224 and SHA-256
run on the core's own rounds, here as in `UpdateHash`.

**BUGS**

None known.

**SEE ALSO**

`HmacPieces`, `InitHash`, `UpdateHash`, `FinishHash`

**EXAMPLES**

```zig
var digest: [crypto.DIGEST_MAX]u8 = undefined;
const pieces = [_]crypto.Bytes{ .of(header), .of(body) };
const length = cb.HashPieces(crypto.HASH_SHA256, &pieces, pieces.len, &digest);
if (length == 0) return error.Hash;
```

## HkdfExpand

Expands a pseudorandom key into keying material of a given length (HKDF-Expand, RFC 5869).

**SYNOPSIS**

```zig
fn HkdfExpand(cb: *CryptoBase, algorithm: u32, prk: *const Bytes, info: *const Bytes, output: *anyopaque, length: u32) i32
```

**SINCE**

1.1. LVO -72.

**INPUTS**

- `algorithm`: the hash, HASH_SHA1 to HASH_SHA512.
- `prk`: the pseudorandom key, from HkdfExtract or a protocol's own
  secret; at least the digest's length, as the RFC asks.
- `info`: what the material is for; any length, none included.
- `output`: room for `length` bytes; it may not overlap `prk` or
  `info`.
- `length`: at most 255 times the digest's length.

**RESULT**

CRYPTOERR_OK, with the material in `output`; CRYPTOERR_ALGORITHM for
a hash there is not; CRYPTOERR_LENGTH for a `length` past 255 digests
or a `prk` shorter than one. Nothing is written on a failure.

**BEHAVIOR**

T(1) = HMAC(prk, info | 1), T(n) = HMAC(prk, T(n-1) | info | n), and
the output is T(1) | T(2) | ... cut to `length`.

**CONTEXT**

- Waits: for the SHA engine, while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is kept: the last block's copy on the stack is wiped.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`HkdfExtract`, `InitHmac`

**EXAMPLES**

```zig
var key: [16]u8 = undefined;
_ = cb.HkdfExpand(crypto.HASH_SHA256, &crypto.Bytes.of(&prk), &crypto.Bytes.of(label), &key, key.len);
```

## HkdfExtract

Extracts a pseudorandom key from input keying material and a salt (HKDF-Extract, RFC 5869).

**SYNOPSIS**

```zig
fn HkdfExtract(cb: *CryptoBase, algorithm: u32, salt: *const Bytes, material: *const Bytes, prk: *anyopaque) i32
```

**SINCE**

1.1. LVO -68.

**INPUTS**

- `algorithm`: the hash, HASH_SHA1 to HASH_SHA512.
- `salt`: any length, none at all included.
- `material`: the input keying material - a shared secret, say.
- `prk`: room for the digest's length (`digestLength(algorithm)`).

**RESULT**

CRYPTOERR_OK, with the key in `prk`; CRYPTOERR_ALGORITHM for a hash
there is not, with nothing written.

**BEHAVIOR**

The key is HMAC(salt, material). A salt of no bytes is a salt of the
digest's length in zeroes, as the RFC has it - for HMAC the two are
the same key.

**CONTEXT**

- Waits: for the SHA engine, while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is kept; the HMAC context used is wiped by FinishHmac.

**NOTES**

TLS 1.3's key schedule is this and HkdfExpand, the latter with the
protocol's own labels in `info`.

**BUGS**

None known.

**SEE ALSO**

`HkdfExpand`, `InitHmac`

**EXAMPLES**

```zig
var prk: [32]u8 = undefined;
_ = cb.HkdfExtract(crypto.HASH_SHA256, &crypto.Bytes.of(&salt), &crypto.Bytes.of(&secret), &prk);
```

## HmacPieces

Makes the HMAC of a message given whole, in any number of pieces, in one call.

**SYNOPSIS**

```zig
fn HmacPieces(cb: *CryptoBase, algorithm: u32, key: ?*const anyopaque, key_length: u32, pieces: ?[*]const Bytes, count: u32, mac: *anyopaque) u32
```

**SINCE**

2.0. LVO -108.

**INPUTS**

- `algorithm`: HASH_SHA1, HASH_SHA224, HASH_SHA256, HASH_SHA384,
  HASH_SHA512, HASH_MD5 or HASH_MD4.
- `key`: the key's bytes; may be null when `key_length` is 0.
- `key_length`: any length. A key longer than the hash's block is
  hashed first, as RFC 2104 says.
- `pieces`: `count` pieces of the message, in order; null when
  `count` is 0. A piece may be empty, its `bytes` then null.
- `count`: how many pieces; 0 for the empty message.
- `mac`: room for the digest's length (`digestLength(algorithm)`, at
  most DIGEST_MAX).

**RESULT**

The MAC's length, with the MAC in `mac`; 0 for a hash there is not,
for `key` null with `key_length` above 0, for `pieces` null with
`count` above 0, or for a piece with bytes to read and `bytes` null -
nothing is written then.

**BEHAVIOR**

The MAC is the one InitHmac, an UpdateHmac per piece and FinishHmac
give: how the message is cut makes no difference. Only the key's and
the pieces' bytes are read, and nothing is kept between calls.

**CONTEXT**

- Waits: yes, for the SHA engine, or the JH7110's, while another task
  has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands; the key and the pieces are only read. What
the key and the message left in the library is wiped before the call
returns.

**NOTES**

On the JH7110 (the VisionFive 2) this is the call that can make an
HMAC on the crypto engine, key and all: SHA-224, SHA-256, SHA-384 and
SHA-512 over a message of 512 bytes or more go through it. An empty
key is left to software. The incremental calls, which leave an HMAC
half done between calls, run in software, as the engine cannot give
one back. SMB's signing, an HMAC-SHA-256 over each message, is what
this call is for.

**BUGS**

None known.

**SEE ALSO**

`HashPieces`, `InitHmac`, `UpdateHmac`, `FinishHmac`

**EXAMPLES**

```zig
var mac: [crypto.DIGEST_MAX]u8 = undefined;
const pieces = [_]crypto.Bytes{ .of(header), .of(body) };
const length = cb.HmacPieces(crypto.HASH_SHA256, &key, key.len, &pieces, pieces.len, &mac);
if (length == 0) return error.Mac;
```

## InitCipher

Sets up a context for AES in one mode, or for ChaCha20, with a key and an IV.

**SYNOPSIS**

```zig
fn InitCipher(cb: *CryptoBase, context: *CipherContext, mode: u32, key: *const anyopaque, key_length: u32, iv: ?*const anyopaque) i32
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `context`: the caller's, made with `.{}` so that its `size` is
  right; whatever it held before is dropped.
- `mode`: CIPHER_AES_ECB, CIPHER_AES_CBC or CIPHER_AES_CTR, with
  CIPHERF_DECRYPT or-ed in to decrypt; or CIPHER_CHACHA20 (since
  2.13).
- `key`: `key_length` bytes.
- `key_length`: 16 (AES-128) or 32 (AES-256); 32 for ChaCha20.
- `iv`: 16 bytes - CBC's IV, CTR's first counter block, ChaCha20's
  block counter (4 bytes, little-endian) and nonce (12 bytes). Not
  read for ECB, which may pass null.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_ALGORITHM for a mode or a flag there is not;
CRYPTOERR_KEY for another key length; CRYPTOERR_LENGTH for CBC or CTR
without an IV. On an error the context is left empty and UpdateCipher
refuses it. CRYPTOERR_CONTEXT for a context whose `size` is less than
`@sizeOf(CipherContext)`, which is not written to at all.

**BEHAVIOR**

The key and the IV are copied into the context, which from here on
is all the cipher is: UpdateCipher takes the data in any number of
calls. A CBC context goes one way only - it encrypts, or with
CIPHERF_DECRYPT it decrypts. CTR and ChaCha20 do both alike and ignore
the flag.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The context holds a copy of the key: the caller
clears it when it is done, as it would the key.

**NOTES**

A CTR counter block, or a ChaCha20 nonce, must never be used twice
with the same key, and
ECB shows equal plaintext blocks as equal ciphertext blocks; ECB is
here to build other modes on, not to encrypt data with.

**BUGS**

AES-192 is not there: the engine takes 128- and 256-bit keys. ChaCha20
takes no 128-bit key, which RFC 8439 does not have either.

**SEE ALSO**

`UpdateCipher`, `SealGcm`

**EXAMPLES**

```zig
var context: crypto.CipherContext = .{};
if (cb.InitCipher(&context, crypto.CIPHER_AES_CBC | crypto.CIPHERF_DECRYPT, &key, 32, &iv) != crypto.CRYPTOERR_OK) return;
defer context = .{};
_ = cb.UpdateCipher(&context, data.ptr, data.ptr, data.len);
```

## InitGmac

Sets up a context for a GMAC - GCM's tag over data it only authenticates - whose data comes in pieces.

**SYNOPSIS**

```zig
fn InitGmac(cb: *CryptoBase, context: *GmacContext, key: *const anyopaque, key_length: u32, nonce: *const anyopaque, nonce_length: u32) i32
```

**SINCE**

2.2. LVO -112.

**INPUTS**

- `context`: the caller's, made with `.{}` so that its `size` is
  right; whatever it held before is dropped.
- `key`: the AES key, `key_length` bytes: 16 or 32.
- `nonce`: `nonce_length` bytes; 12 is what GCM is made for, and any
  length but 0 is taken.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_KEY for another key length; CRYPTOERR_LENGTH
for a nonce of no bytes. The context is left empty on an error, and
UpdateGmac and FinishGmac do nothing with it. CRYPTOERR_CONTEXT for a
context whose `size` is less than `@sizeOf(GmacContext)`, which is
not written to at all.

**BEHAVIOR**

The hash key H = E(K, 0) and the tag's mask E(K, J0) are worked out
here, two AES blocks, and kept in the context with the key. The tag
FinishGmac gives is the one SealGcm gives a message whose header is
all the data UpdateGmac was given, and which has no plaintext. Any
number of GMACs may be under way at once, each in its own context.

**CONTEXT**

- Waits: yes, for the AES engine while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the context stays the caller's. It holds the
key until FinishGmac wipes it: a context given up before then is the
caller's to clear.

**NOTES**

What this is for: a message whose MAC is to be checked as it arrives -
SMB's signature over a READ's answer of up to 1 MiB, hashed as the
network delivers it, so that receiving and hashing go on together. A
message that is all at hand takes one SealGcm, with it as the header.

**BUGS**

GHASH runs in software on every chip, about 72 MB/s on the
VisionFive 2.

**SEE ALSO**

`UpdateGmac`, `FinishGmac`, `SealGcm`

**EXAMPLES**

```zig
var context: crypto.GmacContext = .{};
var tag: [crypto.GCM_TAG]u8 = undefined;
if (cb.InitGmac(&context, &key, 16, &nonce, 12) != crypto.CRYPTOERR_OK) return;
cb.UpdateGmac(&context, header.ptr, header.len);
cb.UpdateGmac(&context, body.ptr, body.len);
_ = cb.FinishGmac(&context, &tag);
```

## InitHash

Sets up a context for a new hash of one algorithm.

**SYNOPSIS**

```zig
fn InitHash(cb: *CryptoBase, context: *HashContext, algorithm: u32) i32
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `context`: the caller's, made with `.{}` so that its `size` is
  right; whatever it held before is dropped.
- `algorithm`: HASH_SHA1, HASH_SHA224, HASH_SHA256, HASH_SHA384,
  HASH_SHA512, and since 1.4 HASH_MD5 and HASH_MD4.

**RESULT**

CRYPTOERR_OK, or CRYPTOERR_ALGORITHM for an algorithm there is not;
the context is then left empty, and UpdateHash and FinishHash do
nothing with it. CRYPTOERR_CONTEXT for a context whose `size` is
less than `@sizeOf(HashContext)`, which is not written to at all.

**BEHAVIOR**

The context holds the whole hash from here to FinishHash: the bytes
that do not yet make a block, the state between blocks and the length
so far. Nothing is taken from the library, so any number of hashes
may be under way at once, by any number of tasks, each in its own
context.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the context stays the caller's.

**NOTES**

SHA-1, MD5 and MD4 are here for the formats and protocols that still
name them - MD4 and MD5 for NTLM's logon and PPP's CHAP; nothing new
should rest on them. MD4 and MD5 run on the CPU on every chip.

**BUGS**

None known.

**SEE ALSO**

`UpdateHash`, `FinishHash`, `InitHmac`

**EXAMPLES**

```zig
var context: crypto.HashContext = .{};
var digest: [crypto.DIGEST_MAX]u8 = undefined;
if (cb.InitHash(&context, crypto.HASH_SHA256) != crypto.CRYPTOERR_OK) return;
cb.UpdateHash(&context, text.ptr, text.len);
const length = cb.FinishHash(&context, &digest);
```

## InitHmac

Sets up a context for a new HMAC with one hash algorithm and a key.

**SYNOPSIS**

```zig
fn InitHmac(cb: *CryptoBase, context: *HmacContext, algorithm: u32, key: ?*const anyopaque, key_length: u32) i32
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `context`: the caller's, made with `.{}` so that its `size` is
  right; whatever it held before is dropped.
- `algorithm`: HASH_SHA1, HASH_SHA224, HASH_SHA256, HASH_SHA384,
  HASH_SHA512, and since 1.4 HASH_MD5 and HASH_MD4 (HMAC-MD5 is what
  NTLMv2 signs with).
- `key`: the key's bytes; may be null when `key_length` is 0.
- `key_length`: any length. A key longer than the hash's block is
  hashed first, as RFC 2104 says.

**RESULT**

CRYPTOERR_OK, or CRYPTOERR_ALGORITHM for an algorithm there is not;
the context is then left empty, and UpdateHmac and FinishHmac do
nothing with it. CRYPTOERR_CONTEXT for a context whose `size` is
less than `@sizeOf(HmacContext)`, which is not written to at all.

**BEHAVIOR**

RFC 2104's HMAC: the key, padded to a block, is exclusive-ored with
0x36 and hashed ahead of the message in the inner hash, and with 0x5C
ahead of the inner digest in the outer. Both key blocks go through
the engine here, so the context holds no key, only the two hashes'
states; the copies made on the way are wiped.

**CONTEXT**

- Waits: yes, for the SHA engine while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the key is only read.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`UpdateHmac`, `FinishHmac`, `InitHash`

**EXAMPLES**

```zig
var context: crypto.HmacContext = .{};
var mac: [crypto.DIGEST_MAX]u8 = undefined;
_ = cb.InitHmac(&context, crypto.HASH_SHA256, key.ptr, key.len);
cb.UpdateHmac(&context, message.ptr, message.len);
const length = cb.FinishHmac(&context, &mac);
```

## KemKeyPair

Makes a key pair for a key encapsulation mechanism: a public key that others encapsulate secrets to, and the private key that takes them out again.

**SYNOPSIS**

```zig
fn KemKeyPair(cb: *CryptoBase, kem: u32, public_key: *anyopaque, private_key: *anyopaque) i32
```

**SINCE**

1.2. LVO -92.

**INPUTS**

- `kem`: KEM_MLKEM768.
- `public_key`: room for MLKEM768_PUBLIC bytes (1184).
- `private_key`: room for MLKEM768_PRIVATE bytes (2400).

**RESULT**

CRYPTOERR_OK, with both keys written; CRYPTOERR_ALGORITHM for another
`kem`, with nothing written.

**BEHAVIOR**

ML-KEM-768 (FIPS 203): the seeds d and z come from RandomBytes, and
the keys from them as ML-KEM.KeyGen_internal makes them - the public
key the encoded t̂ and ρ, the private key K-PKE's own, the public key,
its SHA3-256 and z.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do; it takes about 4 KiB of the caller's stack.

**OWNERSHIP**

Both keys are the caller's; the private key is to be overwritten once
it is done with.

**NOTES**

The keys are as good as `RandomBytes`.

**BUGS**

None known.

**SEE ALSO**

`Encapsulate`, `Decapsulate`, `RandomBytes`

**EXAMPLES**

```zig
var public_key: [crypto.MLKEM768_PUBLIC]u8 = undefined;
var private_key: [crypto.MLKEM768_PRIVATE]u8 = undefined;
_ = cb.KemKeyPair(crypto.KEM_MLKEM768, &public_key, &private_key);
```

## MakeKeyPair

Makes a key pair on a curve: a private key from the chip's random number generator, and the public key that goes with it.

**SYNOPSIS**

```zig
fn MakeKeyPair(cb: *CryptoBase, curve: u32, private_key: *anyopaque, public_key: *anyopaque, public_length: *u32) i32
```

**SINCE**

1.1. LVO -76.

**INPUTS**

- `curve`: CURVE_X25519, CURVE_P256, CURVE_P384 or CURVE_ED25519.
- `private_key`: room for `privateLength(curve)` bytes.
- `public_key`: room for `publicLength(curve)` bytes
  (CURVE_PUBLIC_MAX takes any).
- `public_length`: where the public key's length goes.

**RESULT**

CRYPTOERR_OK, with both keys written; CRYPTOERR_ALGORITHM for a curve
there is not, with nothing written.

**BEHAVIOR**

Each key is in the form its standard gives it (`sdk.crypto`'s
CURVE_*). X25519's private key is 32 random bytes, clamped when it is
used; a P-curve's is a random number from 1 to the order less one,
drawn again until it is one; Ed25519's is a random seed, from which
the signing key is derived by SHA-512 as RFC 8032 has it. The public
key is the private key times the curve's base point, worked out in the
same steps for every private key.

**CONTEXT**

- Waits: for the SHA engine (Ed25519 only), while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The private key is the caller's, to use and then to overwrite; the
library keeps no copy.

**NOTES**

A key for one handshake is made, used once with SharedSecret and
wiped: what TLS 1.3 calls an ephemeral key. A P-256 key pair takes
one scalar multiplication, X25519 one, Ed25519 one and a hash.

**BUGS**

The keys are as good as `RandomBytes`, which is only random while the
chip's generator has a noise source running.

**SEE ALSO**

`SharedSecret`, `Sign`, `RandomBytes`

**EXAMPLES**

```zig
var private_key: [32]u8 = undefined;
var public_key: [crypto.CURVE_PUBLIC_MAX]u8 = undefined;
var length: u32 = 0;
_ = cb.MakeKeyPair(crypto.CURVE_X25519, &private_key, &public_key, &length);
```

## MapToCurve

Takes a number to a point of a P-curve by the simplified Shallue-van de Woestijne-Ulas map: the step of a hash to the curve that turns a hash's output into a point, with no point's discrete logarithm known.

**SYNOPSIS**

```zig
fn MapToCurve(cb: *CryptoBase, curve: u32, value: *const Bytes, point: *anyopaque) i32
```

**SINCE**

2.14. LVO -156.

**INPUTS**

- `curve`: CURVE_P256 or CURVE_P384.
- `value`: a number, most significant byte first, 1 to twice a
  coordinate's bytes long (64 for P-256, 96 for P-384); it is taken
  modulo the field's prime.
- `point`: room for `publicLength(curve)` bytes.

**RESULT**

CRYPTOERR_OK, with the point written uncompressed;
CRYPTOERR_ALGORITHM for a curve that is not a P-curve;
CRYPTOERR_LENGTH for a value that is empty or too long - nothing is
written then.

**BEHAVIOR**

The value modulo the prime is u, and the point is RFC 9380's
map_to_curve_simple_swu(u) (6.6.2) with the RFC's Z: -10 for P-256,
-12 for P-384. Of the two candidate Xs the first whose X^3 - 3X + B
is a square is taken, with the root whose parity is u's. Every choice
is made by a mask: the steps are the same for every value of a given
length, which a map of a password needs.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and nothing of the value is kept.

**NOTES**

802.11's SAE with hash to element (H2E, the only SAE 6 GHz takes)
makes the password's point PT from two of these: each value is
HKDF-Expand of the password's seed, olen(p) + olen(p)/2 bytes (48 for
P-256), and PT is the sum of the two points (AddPoints). RFC 9380's
hash_to_curve is the same with its own expand_message and a sum of
two maps too; on these curves clearing the cofactor is nothing.

**BUGS**

None known.

**SEE ALSO**

`AddPoints`, `HkdfExpand`, `DecodePoint`

**EXAMPLES**

```zig
var value: [48]u8 = undefined;
_ = cb.HkdfExpand(crypto.HASH_SHA256, &crypto.Bytes.of(&seed), &crypto.Bytes.of("SAE Hash to Element u1 P1"), &value, value.len);
var p1: [65]u8 = undefined;
_ = cb.MapToCurve(crypto.CURVE_P256, &crypto.Bytes.of(&value), &p1);
```

## ModExp

Raises a number to a power modulo another.

**SYNOPSIS**

```zig
fn ModExp(cb: *CryptoBase, result: *anyopaque, base_value: *const Number, exponent: *const Number, modulus: *const Number) i32
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `result`: room for as many bytes as `modulus.length`.
- `base_value`: any number of up to NUMBER_MAX significant bytes; it
  need not be less than the modulus.
- `exponent`: no longer than the modulus, counted in 32-bit words:
  the engine's operands are all as long as the modulus.
- `modulus`: odd, at least 3, of up to NUMBER_MAX (512) significant
  bytes - 4096 bits.

**RESULT**

CRYPTOERR_OK, with `base_value ^ exponent mod modulus` in `result`,
most significant byte first and as long as the modulus as given,
leading zeroes included. CRYPTOERR_NUMBER for an even modulus or one
less than 3; CRYPTOERR_LENGTH for a number longer than it may be.
Nothing is written on an error.

**BEHAVIOR**

The numbers are big-endian byte strings, as RSA and Diffie-Hellman
send them (PKCS #1's I2OSP), and are only read. The work is done
in the engine on operands as long as the modulus, in 32-bit words;
the library works out the engine's two constants for the modulus and
first reduces a base that is not less than it. An exponent of 0
answers 1.

The S3's engine runs in its constant-time mode: each exponent bit
costs the same, 0 or 1. It starts from the exponent's highest 1 bit,
which gives away only how long the exponent is - a public exponent of
17 bits takes 17 steps, a private one is as long as its modulus in any
case. On the JH7110 a modulus of 512 to 2048 bits whose top bit is
set - an RSA key's - goes to its PKA, which multiplies while the CPU
goes through the exponent a window at a time, every window - 1, 2 or
4 bits, whichever takes fewest steps for the exponent's length -
costing the same. Any other modulus there, and any on a chip without
an engine, is done in software the same way: there too only the
exponent's length shows in the time it takes. A 64-bit chip's
software takes the words two at a time where the modulus has an even
count of them, as an RSA key's has: a 2048-bit exponent on a 2048-bit
modulus takes about 3.9 ms on a Ryzen 7 7840HS.

**CONTEXT**

- Waits: yes, for the RSA engine while another task has it; the
  engine is held for the whole call.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The numbers' copies in the library and the
exponent in the engine are cleared before the call returns.

**NOTES**

The engine's constants are worked out in software on every call: R^2
mod M a word at a time (a 2048-bit modulus, 128 steps of 64 words
each), and a base not below the modulus reduced bit by bit; the
JH7110's PKA works out its own. A base below the modulus - a
signature, a ciphertext - is taken as it is.

**BUGS**

A private-key operation is not blinded: the engine's constant time is
what stands against timing, and nothing stands against power analysis.

**SEE ALSO**

`RandomBytes`

**EXAMPLES**

```zig
// An RSA signature checked: signature ^ e mod n.
var decoded: [256]u8 = undefined;
const s: crypto.Number = .{ .bytes = &signature, .length = 256 };
const e: crypto.Number = .{ .bytes = &.{ 1, 0, 1 }, .length = 3 };
const n: crypto.Number = .{ .bytes = &modulus, .length = 256 };
if (cb.ModExp(&decoded, &s, &e, &n) != crypto.CRYPTOERR_OK) return error.Key;
```

## MultiplyPoint

Multiplies a point of a P-curve, or the curve's generator, by a number: the scalar multiplication every protocol on the curve is built from.

**SYNOPSIS**

```zig
fn MultiplyPoint(cb: *CryptoBase, curve: u32, scalar: *const anyopaque, point: ?*const anyopaque, result: *anyopaque) i32
```

**SINCE**

2.14. LVO -144.

**INPUTS**

- `curve`: CURVE_P256 or CURVE_P384.
- `scalar`: the number, `privateLength(curve)` bytes, most
  significant first. Any value: one of the order or more counts as
  itself modulo the order.
- `point`: the point, uncompressed (`publicLength(curve)` bytes); null
  for the curve's generator.
- `result`: room for `publicLength(curve)` bytes; it may be the same
  memory as `point`.

**RESULT**

CRYPTOERR_OK, with the product written uncompressed;
CRYPTOERR_ALGORITHM for a curve that is not a P-curve; CRYPTOERR_KEY
for a point not on the curve, or a product that is the point at
infinity (a scalar that is a multiple of the order) - nothing is
written then.

**BEHAVIOR**

A Montgomery ladder over every bit of the scalar, with complete
formulas for adding and doubling: one addition and one doubling a
bit, the same steps whatever the scalar's bits. The point is checked
to lie on the curve first.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and nothing of the scalar is kept.

**NOTES**

SAE (802.11's dragonfly) is built on this: the commit's element is
the password element times a random mask, negated (NegatePoint), and
the shared secret a sum of points (AddPoints) times one's own random
number. On a Ryzen 7 7840HS a P-256 multiplication takes about
150 us.

**BUGS**

None known.

**SEE ALSO**

`AddPoints`, `NegatePoint`, `DecodePoint`, `ReduceScalar`,
`SharedSecret`

**EXAMPLES**

```zig
var element: [65]u8 = undefined;
if (cb.MultiplyPoint(crypto.CURVE_P256, &mask, &password_element, &element) != crypto.CRYPTOERR_OK) return error.Commit;
_ = cb.NegatePoint(crypto.CURVE_P256, &element, &element);
```

## NegatePoint

Negates a point of a P-curve: the point that added to it gives the point at infinity.

**SYNOPSIS**

```zig
fn NegatePoint(cb: *CryptoBase, curve: u32, point: *const anyopaque, result: *anyopaque) i32
```

**SINCE**

2.14. LVO -152.

**INPUTS**

- `curve`: CURVE_P256 or CURVE_P384.
- `point`: the point, uncompressed (`publicLength(curve)` bytes).
- `result`: room for `publicLength(curve)` bytes; it may be the same
  memory as `point`.

**RESULT**

CRYPTOERR_OK, with the negated point written uncompressed;
CRYPTOERR_ALGORITHM for a curve that is not a P-curve; CRYPTOERR_KEY
for a point not on the curve - nothing is written then.

**BEHAVIOR**

The same X, and Y taken from the field's prime: (X, p - Y). The point
is checked to lie on the curve first.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the point is the caller's.

**NOTES**

SAE's commit sends the inverse of the password element times a
random mask, so that the mask drops out of the shared secret.

**BUGS**

None known.

**SEE ALSO**

`MultiplyPoint`, `AddPoints`

**EXAMPLES**

```zig
_ = cb.NegatePoint(crypto.CURVE_P256, &element, &element);
```

## OpenChaChaPoly

Checks a message's ChaCha20-Poly1305 tag and, if it is right, decrypts it.

**SYNOPSIS**

```zig
fn OpenChaChaPoly(cb: *CryptoBase, message: *const AeadMessage) i32
```

**SINCE**

2.13. LVO -128.

**INPUTS**

- `message`: the key (32 bytes) and the nonce (12 bytes) it was
  sealed with, the header (`aad`, may be none), the ciphertext
  (`input`, `length` bytes, may be none), where the plaintext goes
  (`output`, `length` bytes; may be `input` itself) and the 16-byte
  tag that came with it.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_TAG when the tag does not match the key,
nonce, header and ciphertext; CRYPTOERR_KEY for a key of another
length; CRYPTOERR_LENGTH for a nonce of another length, or a null
buffer with a length that is not 0.

**BEHAVIOR**

The tag is worked out over the header and the ciphertext and compared
with the one given, every byte of it whatever the first difference.
Only a message whose tag matches is decrypted: on CRYPTOERR_TAG the
output has not been written, so nothing forged is ever there to be
used by mistake.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the message stays the caller's.

**NOTES**

As in SealChaChaPoly: software on every chip, four blocks at a time
where the core has 128-bit vectors.

**BUGS**

None known.

**SEE ALSO**

`SealChaChaPoly`, `OpenGcm`

**EXAMPLES**

```zig
switch (cb.OpenChaChaPoly(&message)) {
    crypto.CRYPTOERR_OK => {},
    crypto.CRYPTOERR_TAG => return error.Forged,
    else => return error.Open,
}
```

## OpenGcm

Checks a message's AES-GCM tag and, if it is right, decrypts it.

**SYNOPSIS**

```zig
fn OpenGcm(cb: *CryptoBase, message: *const GcmMessage) i32
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `message`: the key and the nonce it was sealed with, the header
  (`aad`, may be none), the ciphertext (`input`, `length` bytes, may
  be none), where the plaintext goes (`output`, `length` bytes; may be
  `input` itself) and the 16-byte tag that came with it.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_TAG when the tag does not match the key,
nonce, header and ciphertext; CRYPTOERR_KEY for another key length;
CRYPTOERR_LENGTH for a nonce of no bytes, or a null buffer with a
length that is not 0.

**BEHAVIOR**

The tag is worked out over the header and the ciphertext and compared
with the one given, every byte of it whatever the first difference.
Only a message whose tag matches is decrypted: on CRYPTOERR_TAG the
output has not been written, so nothing forged is ever there to be
used by mistake.

**CONTEXT**

- Waits: yes, for the AES engine while another task has it; the
  engine is held for the whole message.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the message stays the caller's.

**NOTES**

As in SealGcm: an x86-64 core with AES-NI and PCLMULQDQ, or an AArch64
core with the crypto extension, does the work on its own
instructions.

**BUGS**

As in SealGcm: on the S3 GHASH runs in software.

**SEE ALSO**

`SealGcm`

**EXAMPLES**

```zig
switch (cb.OpenGcm(&message)) {
    crypto.CRYPTOERR_OK => {},
    crypto.CRYPTOERR_TAG => return error.Forged,
    else => return error.Open,
}
```

## Poly1305Pieces

Poly1305 (RFC 8439, 2.5) with a one-time key over a message given in any number of pieces.

**SYNOPSIS**

```zig
fn Poly1305Pieces(cb: *CryptoBase, key: *const [32]u8, pieces: ?[*]const Bytes, count: u32, tag: *[16]u8) i32
```

**SINCE**

2.13. LVO -132.

**INPUTS**

- `key`: the one-time key (POLY1305_KEY bytes): r, which the call
  clamps as the RFC says, then s.
- `pieces`: `count` pieces of the message, in order; null when
  `count` is 0. A piece may be empty, its `bytes` then null.
- `count`: how many pieces; 0 for the empty message.
- `tag`: where the 16-byte tag goes.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_LENGTH for `pieces` null with `count` above 0,
or a piece with bytes to read and `bytes` null - nothing is written
then.

**BEHAVIOR**

The tag is the RFC's over the pieces one after another: how the
message is cut makes no difference. Nothing is padded between them;
a protocol that pads (the RFC's AEAD does) gives the zeroes as pieces
of their own. The key is used once: a second message under the same
key lets its tags be forged.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and nothing of the key is kept.

**NOTES**

For a protocol that builds its own AEAD from ChaCha20 and Poly1305:
SSH's chacha20-poly1305@openssh.com takes the one-time key from
ChaCha20's block 0 (InitCipher with CIPHER_CHACHA20, UpdateCipher
over 64 zero bytes, the first 32 of them), and the tag over the
encrypted length and the encrypted packet - two pieces. The tag is
compared by the caller, every byte of it, whatever the first
difference.

**BUGS**

None known.

**SEE ALSO**

`InitCipher`, `SealChaChaPoly`, `HmacPieces`

**EXAMPLES**

```zig
const pieces = [_]crypto.Bytes{ .of(packet[0..4]), .of(packet[4..]) };
var tag: [crypto.POLY1305_TAG]u8 = undefined;
_ = cb.Poly1305Pieces(poly_key[0..32], &pieces, pieces.len, &tag);
```

## RandomBytes

Fills a buffer with random bytes.

**SYNOPSIS**

```zig
fn RandomBytes(cb: *CryptoBase, buffer: *anyopaque, length: u32) void
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `buffer`: room for `length` bytes.
- `length`: any.

**RESULT**

None.

**BEHAVIOR**

The bytes come straight from the machine's generator, with no
generator of the library's own in between (sdk.hardware.rng):
- on the ESP32s, the chip's, which draws on the noise of the SAR ADCs
  the kernel keeps sampling from boot to the end, whether or not the
  radio runs (and on the radio's as well when it does);
- on the JH7110 (the VisionFive 2), its TRNG;
- on the BCM2711 and the BCM2712 (the Raspberry Pi CM4 and CM5), their
  RNG200 (SINCE 2.13);
- on an x86-64 machine, the core's `rdrand`.
From any of these they are fit for keys, nonces and IVs as they are.
A machine without one - QEMU's virt - gets them from timing jitter,
which is not fit for keys: its kernel says so as it starts ("random
numbers from timing jitter").

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

On the ESP32s the generator refills between reads in a few cycles;
the reads are spaced so that no word is read twice. The RNG200 hands
out each word of its FIFO once, to whichever core reads it. `C:test/Crypto RANDOM` puts
20000 of its bits through FIPS 140-2's monobit, poker and long-run
tests.

**BUGS**

A driver that takes the SAR ADCs over for readings must leave them
sampling, or the generator is left with timing noise alone.

**SEE ALSO**

`SealGcm`, `InitCipher`

**EXAMPLES**

```zig
var key: [32]u8 = undefined;
cb.RandomBytes(&key, key.len);
```

## ReduceScalar

Makes a number a scalar of a P-curve: a number below the order of the curve's generator, as long as a coordinate.

**SYNOPSIS**

```zig
fn ReduceScalar(cb: *CryptoBase, curve: u32, how: u32, value: *const Bytes, scalar: *anyopaque) i32
```

**SINCE**

2.14. LVO -160.

**INPUTS**

- `curve`: CURVE_P256 or CURVE_P384.
- `how`: SCALAR_REDUCE - the value modulo the order, 0 to the order
  less one; SCALAR_NONZERO - the value modulo the order less one,
  plus one: 1 to the order less one.
- `value`: the number, most significant byte first: 1 to twice a
  coordinate's bytes for SCALAR_REDUCE, 1 to a coordinate's bytes
  for SCALAR_NONZERO.
- `scalar`: room for `privateLength(curve)` bytes; it may be the same
  memory as `value`'s bytes.

**RESULT**

CRYPTOERR_OK, with the scalar written, most significant byte first;
CRYPTOERR_ALGORITHM for a curve that is not a P-curve or a `how`
there is not; CRYPTOERR_LENGTH for a value that is empty or too long
- nothing is written then.

**BEHAVIOR**

The arithmetic takes the same steps for every value of a given
length: a reduction by Montgomery multiplications, the subtraction
SCALAR_NONZERO needs kept or dropped by a mask.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated, and what the value left in the library is
wiped before the call returns.

**NOTES**

A random scalar is twice a coordinate's random bytes (RandomBytes)
reduced with SCALAR_REDUCE: the extra bytes leave no bias worth the
name, where drawing again until a number is below the order would
take a varying time. 802.11's hash to element takes val modulo the
order less one, plus one (SCALAR_NONZERO), as the multiple of PT
that is the password element. Whether a scalar a peer sent is below
the order is whether SCALAR_REDUCE gives it back unchanged.

**BUGS**

None known.

**SEE ALSO**

`AddScalars`, `MultiplyPoint`, `RandomBytes`

**EXAMPLES**

```zig
var random: [64]u8 = undefined;
cb.RandomBytes(&random, random.len);
var mask: [32]u8 = undefined;
_ = cb.ReduceScalar(crypto.CURVE_P256, crypto.SCALAR_REDUCE, &crypto.Bytes.of(&random), &mask);
```

## SealChaChaPoly

Encrypts a message with ChaCha20-Poly1305 (RFC 8439) and writes its tag.

**SYNOPSIS**

```zig
fn SealChaChaPoly(cb: *CryptoBase, message: *const AeadMessage) i32
```

**SINCE**

2.13. LVO -124.

**INPUTS**

- `message`: the key (CHACHA_KEY, 32 bytes), the nonce (CHACHA_NONCE,
  12 bytes), the header to authenticate (`aad`, may be none), the
  plaintext (`input`, `length` bytes, may be none), where the
  ciphertext goes (`output`, `length` bytes; may be `input` itself)
  and where the 16-byte tag goes. The same message as SealGcm's.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_KEY for a key of another length;
CRYPTOERR_LENGTH for a nonce of another length, or a null buffer with
a length that is not 0. Nothing is written on an error.

**BEHAVIOR**

RFC 8439's AEAD: Poly1305's one-time key is the first 32 bytes of
ChaCha20's block 0 under the key and nonce, the plaintext is
encrypted from block 1 on, and the tag is Poly1305 over the header and
the ciphertext, each padded with zeroes to 16 bytes, and their lengths.
So neither the header nor the ciphertext can be changed, cut or moved
without OpenChaChaPoly noticing. The whole message is one call. It is
the AEAD of TLS's TLS_CHACHA20_POLY1305_SHA256 and of the TLS 1.2
suites ending in _WITH_CHACHA20_POLY1305_SHA256.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the message stays the caller's. What the call
made of the key on its stack is cleared before it returns.

**NOTES**

A nonce is never used twice with the same key: two messages under one
nonce give away the exclusive-or of their plaintexts and the
one-time key, with which tags can be forged. A counter kept for the
key, as TLS's sequence number is, is how a nonce is made.

Software on every chip, taking the same steps whatever the key and
the data. Four blocks at a time where the core has 128-bit vectors -
NEON on the AArch64 machines, SSE on x86-64 - and one at a time on
the others. Where CryptoEngines has CRYPTOENG_AES clear it is faster
than AES-GCM.

**BUGS**

None known.

**SEE ALSO**

`OpenChaChaPoly`, `SealGcm`, `CryptoEngines`, `Poly1305Pieces`

**EXAMPLES**

```zig
var tag: [crypto.POLY1305_TAG]u8 = undefined;
const message: crypto.AeadMessage = .{
    .key = &key, .key_length = crypto.CHACHA_KEY,
    .nonce = &nonce, .nonce_length = crypto.CHACHA_NONCE,
    .aad = &header, .aad_length = header.len,
    .input = record.ptr, .output = record.ptr, .length = record.len,
    .tag = &tag,
};
if (cb.SealChaChaPoly(&message) != crypto.CRYPTOERR_OK) return error.Seal;
```

## SealGcm

Encrypts a message with AES-GCM and writes its tag.

**SYNOPSIS**

```zig
fn SealGcm(cb: *CryptoBase, message: *const GcmMessage) i32
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `message`: the key (16 or 32 bytes), the nonce (12 bytes is what
  GCM is made for; any length but 0 is taken), the header to
  authenticate (`aad`, may be none), the plaintext (`input`,
  `length` bytes, may be none), where the ciphertext goes (`output`,
  `length` bytes; may be `input` itself) and where the 16-byte tag
  goes.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_KEY for another key length; CRYPTOERR_LENGTH
for a nonce of no bytes, or a null buffer with a length that is not
0. Nothing is written on an error.

**BEHAVIOR**

The ciphertext is as long as the plaintext; the tag authenticates
the header and the ciphertext together, so neither can be changed, cut
or moved without OpenGcm noticing. The whole message is one call:
GCM's tag is over all of it.

**CONTEXT**

- Waits: yes, for the AES engine while another task has it; the
  engine is held for the whole message.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated; the message stays the caller's.

**NOTES**

A nonce is never used twice with the same key: two messages under one
nonce give away the exclusive-or of their plaintexts and let the tags
be forged. A counter kept for the key, or 12 bytes from RandomBytes,
is how a nonce is made.

On an x86-64 core with AES-NI and PCLMULQDQ the counter blocks are
encrypted eight at a time and GHASH sums four blocks' products before
one reduction: about 3.5 GB/s for AES-128 on a Ryzen 7 7840HS. An
AArch64 core with the crypto extension (the CM5) does the same with
AESE and PMULL, four counter blocks at a time; one without it (the
CM4) encrypts them on its vector registers, in the same time whatever
the key and the data, and multiplies in software.

**BUGS**

On the S3 GHASH runs in software, bit by bit, and is slower than the
engine: it, not AES, sets the pace of a long message. The JH7110's
engine does all of GCM, for a message with a 12-byte nonce whose data
is at most 1 MiB and 4 KiB. A message of header alone (GMAC) is hashed
in software there, at about 72 MB/s, which is faster than the engine.

**SEE ALSO**

`OpenGcm`, `InitCipher`, `RandomBytes`

**EXAMPLES**

```zig
var tag: [crypto.GCM_TAG]u8 = undefined;
const message: crypto.GcmMessage = .{
    .key = &key, .key_length = 16, .nonce = &nonce, .nonce_length = 12,
    .aad = &header, .aad_length = header.len,
    .input = record.ptr, .output = record.ptr, .length = record.len,
    .tag = &tag,
};
if (cb.SealGcm(&message) != crypto.CRYPTOERR_OK) return error.Seal;
```

## SharedSecret

Works out the secret one's own private key shares with the owner of a public key: Diffie-Hellman on a curve.

**SYNOPSIS**

```zig
fn SharedSecret(cb: *CryptoBase, curve: u32, private_key: *const anyopaque, peer: *const Bytes, secret: *anyopaque) i32
```

**SINCE**

1.1. LVO -80.

**INPUTS**

- `curve`: CURVE_X25519, CURVE_P256 or CURVE_P384.
- `private_key`: one's own, `privateLength(curve)` bytes, from
  MakeKeyPair.
- `peer`: the other side's public key, as it came - 32 bytes for
  X25519, an uncompressed point for a P-curve.
- `secret`: room for `secretLength(curve)` bytes.

**RESULT**

CRYPTOERR_OK, with the secret written; CRYPTOERR_ALGORITHM for a
curve with no key agreement (CURVE_ED25519) or none at all;
CRYPTOERR_KEY for a public key of the wrong length, a point not on
the curve, a private key out of range, or a result that is no secret
(X25519's all zeroes, a P-curve's point at infinity) - `secret` is
then zeroes.

**BEHAVIOR**

The secret is the private key times the peer's point: for X25519 its
u-coordinate (RFC 7748), for a P-curve its x-coordinate (SEC 1), each
as its standard writes it. A peer's point is checked to be on the
curve before anything is multiplied by it, which is what stops a key
from being drawn out of a reply to a point that is not.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The secret is the caller's: feed it to HkdfExtract, then overwrite it.

**NOTES**

The work takes the same steps whatever the private key. A 64-bit chip
works the field's numbers in 64-bit limbs: on a Ryzen 7 7840HS an
X25519 secret takes about 62 us, P-256 154 us, P-384 533 us.

**BUGS**

None known.

**SEE ALSO**

`MakeKeyPair`, `HkdfExtract`

**EXAMPLES**

```zig
var secret: [32]u8 = undefined;
if (cb.SharedSecret(crypto.CURVE_X25519, &private_key, &crypto.Bytes.of(server_share), &secret) != crypto.CRYPTOERR_OK) return error.Handshake;
```

## Sign

Signs a message with a private key: Ed25519.

**SYNOPSIS**

```zig
fn Sign(cb: *CryptoBase, algorithm: u32, private_key: *const anyopaque, message: *const Bytes, signature: *anyopaque) i32
```

**SINCE**

1.1. LVO -88.

**INPUTS**

- `algorithm`: SIG_ED25519.
- `private_key`: the 32-byte seed, from MakeKeyPair(CURVE_ED25519).
- `message`: the whole message, any length.
- `signature`: room for SIGNATURE_ED25519 (64) bytes.

**RESULT**

CRYPTOERR_OK, with the signature written; CRYPTOERR_ALGORITHM for any
other algorithm, with nothing written.

**BEHAVIOR**

RFC 8032, 5.1.6: the seed hashed with SHA-512 into the secret scalar
and a prefix, the nonce r from the prefix and the message - so the
same message signed twice gives the same signature, and no random
number can give the key away - and S = r + k a modulo the group
order. The multiplications take the same steps whatever the key.

**CONTEXT**

- Waits: for the SHA engine, while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The key stays the caller's; what was derived from it is wiped before
the call returns.

**NOTES**

The message is hashed twice, so it must be in memory whole.

**BUGS**

None known.

**SEE ALSO**

`VerifySignature`, `MakeKeyPair`

**EXAMPLES**

```zig
var signature: [crypto.SIGNATURE_ED25519]u8 = undefined;
_ = cb.Sign(crypto.SIG_ED25519, &seed, &crypto.Bytes.of(message), &signature);
```

## UpdateCipher

Encrypts or decrypts data with the context's cipher.

**SYNOPSIS**

```zig
fn UpdateCipher(cb: *CryptoBase, context: *CipherContext, input: ?*const anyopaque, output: ?*anyopaque, length: u32) i32
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `context`: set up by InitCipher.
- `input`: `length` bytes; may be null when `length` is 0.
- `output`: room for `length` bytes. It may be `input` itself, for
  the data in place; it may not overlap it any other way.
- `length`: ECB and CBC: a multiple of 16. CTR and ChaCha20: any.

**RESULT**

CRYPTOERR_OK; CRYPTOERR_ALGORITHM for a context InitCipher did not set
up; CRYPTOERR_LENGTH for ECB or CBC data that is not whole blocks, or
a null buffer. Nothing is written on an error.

**BEHAVIOR**

The data continues from where the last call left off: a CBC chain
runs on from the last block, a CTR counter from the last counter
block, and a CTR or ChaCha20 call that ended inside a block starts the
next with the rest of that block's key stream. So a message may be
given in any number of pieces, and comes out as one call with all of
it would.

**CONTEXT**

- Waits: yes, for the AES engine while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

CBC does not pad: a message that is not whole blocks is padded by the
caller, as its format says (PKCS #7, TLS).

On an x86-64 core with AES-NI the blocks go through the core's own
instructions, eight at a time where the mode lets them (all but CBC's
encryption), and nothing waits. An AArch64 core does the same four at
a time, with its crypto extension or, where it has none (the CM4), on
its vector registers, the S-box looked up from registers so that the
time taken does not depend on the key or the data.

ChaCha20 is software on every chip and never waits: four blocks at a
time where the core has 128-bit vectors. A call that starts inside a
block makes that block again, so pieces of 64 bytes and more are the
cheaper way to give a long message.

**BUGS**

None known.

**SEE ALSO**

`InitCipher`, `SealGcm`, `OpenGcm`

**EXAMPLES**

```zig
if (cb.UpdateCipher(&context, packet.ptr, packet.ptr, packet.len) != crypto.CRYPTOERR_OK) return error.Cipher;
```

## UpdateGmac

Adds data to a GMAC under way.

**SYNOPSIS**

```zig
fn UpdateGmac(cb: *CryptoBase, context: *GmacContext, data: ?*const anyopaque, length: u32) void
```

**SINCE**

2.2. LVO -116.

**INPUTS**

- `context`: set up by InitGmac.
- `data`: the bytes; may be null when `length` is 0.
- `length`: how many.

**RESULT**

None.

**BEHAVIOR**

How the data is divided between calls makes no difference to the
tag. Bytes short of a 16-byte block wait in the context for the next
call; whole blocks are hashed where they lie, nothing copied. A
context InitGmac did not set up takes nothing.

On the 64-bit chips, 64 KiB of whole blocks or more in one call are
cut into up to four parts, at least 16 KiB each, which exec's workers
hash at once on the other cores while the caller does the first
(`ShareWork`); the parts are then put together with powers of the hash
key. Where they are cut follows the length alone, and the data is
only read. When the workers are busy with another job, or the caller
may not wait for them, the caller hashes everything itself, as with
less data.

**CONTEXT**

- Waits: for exec's workers, when it shares (see above); never where
  the caller may not wait.
- Interrupts: no.
- Locks: none needed; the parts take none.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands; `data` is only read, by the workers too, until
the call returns.

**NOTES**

Shared between the cores since 2.7: on the VisionFive 2, 1 MiB in one
call at 415 MB/s against 106 on one core. The workers take the
caller's priority, so while they work, tasks of that priority wait
for a core; a caller whose own work of that priority must go on - a
network stack sending - calls it one below (smb-handler signs a WRITE
so while the one before it is sent).

On an x86-64 core with PCLMULQDQ each block is multiplied by the
core's carry-less product, four blocks summed before one reduction:
about 4.9 GB/s on one core of a Ryzen 7 7840HS, 8.7 GB/s shared. An
AArch64 core with PMULL (the CM5) does the same.

**BUGS**

None known.

**SEE ALSO**

`InitGmac`, `FinishGmac`

**EXAMPLES**

```zig
while (received < length) {
    const got = receive(buffer[received..]);
    cb.UpdateGmac(&context, buffer[received..].ptr, got);
    received += got;
}
```

## UpdateHash

Adds bytes to a hash under way.

**SYNOPSIS**

```zig
fn UpdateHash(cb: *CryptoBase, context: *HashContext, data: ?*const anyopaque, length: u32) void
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `context`: set up by InitHash.
- `data`: the bytes; may be null when `length` is 0.
- `length`: how many.

**RESULT**

None.

**BEHAVIOR**

The digest depends only on the bytes, not on how they were divided
between calls: one call with all of them and a thousand with one byte
each come to the same. Whole blocks go to the chip's SHA engine as
they are made up; the rest waits in the context for the next call.
A context InitHash did not set up, or one FinishHash has ended, takes
nothing.

**CONTEXT**

- Waits: yes, for the SHA engine while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands; `data` is only read.

**NOTES**

On an x86-64 core with the SHA extensions SHA-1, SHA-224 and SHA-256
run on the core's own rounds: SHA-256 at about 2.4 GB/s on a Ryzen 7
7840HS. SHA-384 and SHA-512 are hashed in software there.

**BUGS**

None known.

**SEE ALSO**

`InitHash`, `FinishHash`

**EXAMPLES**

```zig
while (true) {
    const got = dl.Read(file, &chunk, chunk.len);
    if (got <= 0) break;
    cb.UpdateHash(&context, &chunk, @intCast(got));
}
```

## UpdateHmac

Adds bytes to an HMAC under way.

**SYNOPSIS**

```zig
fn UpdateHmac(cb: *CryptoBase, context: *HmacContext, data: ?*const anyopaque, length: u32) void
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `context`: set up by InitHmac.
- `data`: the bytes; may be null when `length` is 0.
- `length`: how many.

**RESULT**

None.

**BEHAVIOR**

The bytes go into the inner hash, as UpdateHash would take them: how
they are divided between calls makes no difference to the MAC. A
context InitHmac did not set up takes nothing.

**CONTEXT**

- Waits: yes, for the SHA engine while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands; `data` is only read.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`InitHmac`, `FinishHmac`, `UpdateHash`

**EXAMPLES**

```zig
cb.UpdateHmac(&context, header.ptr, header.len);
cb.UpdateHmac(&context, body.ptr, body.len);
```

## VerifySignature

Checks a signature with a public key: RSA in both its encodings, ECDSA on P-256 and P-384, and Ed25519.

**SYNOPSIS**

```zig
fn VerifySignature(cb: *CryptoBase, algorithm: u32, key: *const PublicKey, digest: *const Bytes, signature: *const Bytes) i32
```

**SINCE**

1.1. LVO -84.

**INPUTS**

- `algorithm`: a SIG_* - SIG_RSA_PKCS1_SHA256/384/512,
  SIG_RSA_PSS_SHA256/384/512, SIG_ECDSA_P256, SIG_ECDSA_P384,
  SIG_ED25519.
- `key`: for RSA its `modulus` and `exponent`, for the curves its
  `point` (an uncompressed point, or Ed25519's 32 bytes).
- `digest`: the hash of what was signed, made by the caller - of the
  algorithm's hash for RSA, of any hash for ECDSA. For SIG_ED25519 it
  is the whole message, which Ed25519 hashes itself.
- `signature`: as it came - RSA's as long as its modulus, ECDSA's
  DER-encoded, Ed25519's 64 bytes.

**RESULT**

CRYPTOERR_OK when the signature is good. CRYPTOERR_SIGNATURE when it
is not, or is not a signature at all (the wrong length, broken DER, a
number out of range). CRYPTOERR_KEY for a key that is none - an even
or empty modulus, a point not on the curve. CRYPTOERR_LENGTH for an
RSA digest whose length is not its hash's. CRYPTOERR_ALGORITHM for an
algorithm there is not.

**BEHAVIOR**

RSA raises the signature to the exponent with ModExp, through the
jump table, and checks the encoding: PKCS #1 v1.5's by building the
one the digest must have and comparing every byte; PSS's by undoing
the mask with MGF1 and checking the hash over its salt, of any
length. ECDSA takes the DER strictly (positive, minimal, nothing
after it), holds r and s to 1 to n - 1, cuts a digest longer than the
curve to the curve's size, and compares the x of u1 G + u2 Q with r
modulo n. Ed25519 refuses an S not below the group order, and checks
S B = R + k A with k = SHA-512(R, A, message).

SHA-1 is offered by none of them: it no longer stands for anything
signed.

**CONTEXT**

- Waits: for the RSA or SHA engine, while another task has it.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

Everything here is public, so it is not made to take the same time
for every input: a bad signature fails as soon as it is seen to be
bad. An RSA-2048 check is one short exponentiation on the engine; an
ECDSA check two scalar multiplications in software. On a Ryzen 7
7840HS, whose software works in 64-bit limbs, an RSA-2048 check takes
about 53 us, ECDSA on P-256 143 us, Ed25519 94 us.

**BUGS**

None known.

**SEE ALSO**

`Sign`, `ModExp`, `InitHash`

**EXAMPLES**

```zig
const key: crypto.PublicKey = .{ .point = crypto.Bytes.of(&server_point) };
const good = cb.VerifySignature(crypto.SIG_ECDSA_P256, &key, &crypto.Bytes.of(&digest), &crypto.Bytes.of(der)) == crypto.CRYPTOERR_OK;
```
