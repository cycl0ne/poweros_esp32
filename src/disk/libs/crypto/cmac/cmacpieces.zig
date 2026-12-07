// SPDX-License-Identifier: MIT
//! CmacPieces: AES-CMAC over a message given whole, in pieces.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const Bytes = crypto.Bytes;
const AES_BLOCK = crypto.AES_BLOCK;
const CryptoBase = @import("../crypto_base.zig").CryptoBase;
const _cipher = @import("../cipher/_cipher.zig");
const _hash = @import("../hash/_hash.zig");
const aes = @import("../engine/aes.zig");

/// AES-CMAC (RFC 4493, NIST SP 800-38B) with a key over a message given
/// in any number of pieces.
///
/// SYNOPSIS:
/// ```zig
/// fn CmacPieces(cb: *CryptoBase, key: *const anyopaque, key_length: u32, pieces: ?[*]const Bytes, count: u32, mac: *[16]u8) i32
/// ```
///
/// SINCE: 2.14. LVO -168.
///
/// INPUTS:
/// - `key`: the AES key.
/// - `key_length`: 16 (AES-128-CMAC) or 32 (AES-256-CMAC).
/// - `pieces`: `count` pieces of the message, in order; null when
///   `count` is 0. A piece may be empty, its `bytes` then null.
/// - `count`: how many pieces; 0 for the empty message.
/// - `mac`: where the CMAC_TAG (16) bytes of the MAC go.
///
/// RESULT:
/// CRYPTOERR_OK, with the MAC written; CRYPTOERR_KEY for a key length
/// AES does not take; CRYPTOERR_LENGTH for `pieces` null with `count`
/// above 0, or a piece with bytes to read and `bytes` null - nothing is
/// written then.
///
/// BEHAVIOR:
/// The two subkeys come from the key's encryption of the zero block,
/// doubled once and twice in GF(2^128). The message runs through AES in
/// CBC from a zero block, the last block exclusive-ored with the first
/// subkey when it is whole, and padded with 80 00 ... and exclusive-ored
/// with the second when it is not (the empty message included). The
/// last block is held back until the pieces end, so how the message is
/// cut makes no difference.
///
/// CONTEXT:
/// - Waits: for the AES engine, while another task has it.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; the subkeys and the chaining block are wiped
/// before the call returns.
///
/// NOTES:
/// 802.11 uses it twice: the MIC of the EAPOL-Key frames of a
/// handshake whose key management is SAE (AES-128-CMAC under the KCK),
/// and BIP-CMAC-128, the MIC that protects broadcast management frames
/// (the first 8 bytes of AES-128-CMAC under the IGTK). The MAC is
/// compared by the caller, every byte of it, whatever the first
/// difference.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `HmacPieces`, `InitGmac`, `Poly1305Pieces`
///
/// EXAMPLES:
/// ```zig
/// var mic: [crypto.CMAC_TAG]u8 = undefined;
/// const pieces = [_]crypto.Bytes{ .of(&aad), .of(body) };
/// if (cb.CmacPieces(&igtk, 16, &pieces, pieces.len, &mic) != crypto.CRYPTOERR_OK) return error.Mic;
/// ```
pub fn CmacPieces(cb: *CryptoBase, key: *const anyopaque, key_length: u32, pieces: ?[*]const Bytes, count: u32, mac: *[16]u8) i32 {
    if (!_cipher.keyLength(key_length)) return crypto.CRYPTOERR_KEY;
    const list: []const Bytes = if (count == 0) &.{} else (pieces orelse return crypto.CRYPTOERR_LENGTH)[0..count];
    if (!_hash.readable(list)) return crypto.CRYPTOERR_LENGTH;

    var session = aes.begin(cb, @ptrCast(key), key_length, false);
    defer session.end();
    var subkey: [AES_BLOCK]u8 = @splat(0);
    var state: [AES_BLOCK]u8 = @splat(0);
    var pending: [AES_BLOCK]u8 = @splat(0);
    defer {
        _cipher.wipe(&subkey);
        _cipher.wipe(&state);
        _cipher.wipe(&pending);
    }
    session.block(&subkey, &subkey);
    double(&subkey);

    // A full block is only sent through once more bytes follow it: the
    // last one is the subkeys'.
    var filled: usize = 0;
    for (list) |piece| {
        if (piece.length == 0) continue;
        var rest = piece.bytes.?[0..piece.length];
        while (rest.len > 0) {
            if (filled == AES_BLOCK) {
                _cipher.xorBlock(&state, &pending);
                session.block(&state, &state);
                filled = 0;
            }
            const take = @min(AES_BLOCK - filled, rest.len);
            @memcpy(pending[filled..][0..take], rest[0..take]);
            filled += take;
            rest = rest[take..];
        }
    }
    if (filled < AES_BLOCK) {
        pending[filled] = 0x80;
        @memset(pending[filled + 1 ..], 0);
        double(&subkey);
    }
    _cipher.xorBlock(&pending, &subkey);
    _cipher.xorBlock(&state, &pending);
    session.block(&state, mac);
    return crypto.CRYPTOERR_OK;
}

/// `block` doubled in GF(2^128) as CMAC has it: shifted left one bit,
/// and 0x87 exclusive-ored into the last byte where a bit fell off the
/// top - by a mask, not a branch, since the block is the key's.
fn double(block: *[AES_BLOCK]u8) void {
    const carry: u8 = block[0] >> 7;
    for (0..AES_BLOCK - 1) |index| block[index] = (block[index] << 1) | (block[index + 1] >> 7);
    block[AES_BLOCK - 1] = (block[AES_BLOCK - 1] << 1) ^ (0x87 & (0 -% carry));
}
