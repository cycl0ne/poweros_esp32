// SPDX-License-Identifier: MIT
//! The station's side of OWE (opportunistic wireless encryption, RFC
//! 8110): an open network's join that still ends in keys of its own - a
//! Diffie-Hellman exchange on P-256 (group 19) inside the association,
//! whose result is the pairwise master key the 4-way handshake then works
//! from.
//!
//! **The exchange.** The station makes a key pair when the handshake is
//! made and sends its public key in the association request, in a
//! Diffie-Hellman parameter element (an extension element, 255 with
//! extension id 32: the group, least significant byte first, then the
//! key). The access point answers with its own in the association
//! response. A key on a P-curve goes as its X alone: the shared secret is
//! an X too, and the same for either Y the point could have, so the
//! station takes the access point's X with the even Y.
//!
//! **The key.** From the shared secret z, with C the station's X and A
//! the access point's (RFC 8110, 4.4):
//!
//!   prk = HKDF-Extract(C | A | group, z)
//!   PMK = HKDF-Expand(prk, "OWE Key Generation", 32)
//!
//! on SHA-256, the hash group 19 goes with. Every curve operation and
//! HKDF are crypto.library's.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const CryptoBase = sdk.interface.crypto.CryptoBase;

/// The group the station offers, and the only one it takes.
pub const group: u16 = 19;
/// An X on P-256, and a point written whole (0x04, X, Y).
pub const coordinate_bytes = 32;
const point_bytes = 1 + 2 * coordinate_bytes;
/// The extension element, and the Diffie-Hellman parameter element's id
/// within it.
pub const eid_extension = 255;
pub const ext_dh_parameter = 32;
/// The station's element whole: id, length, extension id, group, X.
pub const element_bytes = 2 + 1 + 2 + coordinate_bytes;

const pmk_bytes = 32;
const info = "OWE Key Generation";

comptime {
    if (element_bytes != sdk.wpa.WPA_ASSOCIATION_MAX) @compileError("WPA_ASSOCIATION_MAX is not OWE's element");
}

pub const Owe = struct {
    private: [coordinate_bytes]u8 = @splat(0),
    public: [point_bytes]u8 = @splat(0),
    /// The access point's element has made the key.
    through: bool = false,

    /// A fresh key pair: false when crypto.library makes none.
    pub fn prepare(owe: *Owe, cb: *CryptoBase) bool {
        var length: u32 = 0;
        if (cb.MakeKeyPair(crypto.CURVE_P256, &owe.private, &owe.public, &length) != crypto.CRYPTOERR_OK) return false;
        return length == point_bytes and owe.public[0] == 4;
    }

    /// The station's X.
    pub fn own(owe: *const Owe) *const [coordinate_bytes]u8 {
        return owe.public[1..][0..coordinate_bytes];
    }

    /// The station's Diffie-Hellman parameter element into `out`: its
    /// length, or 0 when `out` is too short.
    pub fn element(owe: *const Owe, out: []u8) usize {
        if (out.len < element_bytes) return 0;
        out[0] = eid_extension;
        out[1] = element_bytes - 2;
        out[2] = ext_dh_parameter;
        out[3] = @truncate(group);
        out[4] = @truncate(group >> 8);
        @memcpy(out[5..element_bytes], owe.own());
        return element_bytes;
    }

    /// The access point's Diffie-Hellman parameter element found among
    /// `elements` (an association response's, from the first element's id
    /// on), and the PMK made with it into `pmk`: false when there is none,
    /// it is of another group or its key is not on the curve.
    pub fn received(owe: *Owe, cb: *CryptoBase, elements: []const u8, pmk: *[pmk_bytes]u8) bool {
        const peer = peerKey(elements) orelse return false;
        var encoded: [1 + coordinate_bytes]u8 = undefined;
        encoded[0] = 2; // the even Y
        @memcpy(encoded[1..], peer);
        var point: [point_bytes]u8 = undefined;
        if (cb.DecodePoint(crypto.CURVE_P256, &crypto.Bytes.of(&encoded), &point) != crypto.CRYPTOERR_OK) return false;
        var secret: [coordinate_bytes]u8 = undefined;
        defer wipe(&secret);
        if (cb.SharedSecret(crypto.CURVE_P256, &owe.private, &crypto.Bytes.of(&point), &secret) != crypto.CRYPTOERR_OK) return false;
        if (!pairwiseMaster(cb, owe.own(), peer, &secret, pmk)) return false;
        owe.clear();
        owe.through = true;
        return true;
    }

    /// The private key forgotten.
    pub fn clear(owe: *Owe) void {
        wipe(&owe.private);
    }
};

/// The access point's X, from the first Diffie-Hellman parameter element
/// among `elements`: null when there is none, or it is of another group
/// or another length.
pub fn peerKey(elements: []const u8) ?*const [coordinate_bytes]u8 {
    var at: usize = 0;
    while (at + 2 <= elements.len) {
        const id = elements[at];
        const end = at + 2 + @as(usize, elements[at + 1]);
        if (end > elements.len) return null;
        const body = elements[at + 2 .. end];
        at = end;
        if (id != eid_extension or body.len == 0 or body[0] != ext_dh_parameter) continue;
        const size = body.len;
        if (size != element_bytes - 2) return null;
        if (@as(u16, body[1]) | @as(u16, body[2]) << 8 != group) return null;
        return body[3..][0..coordinate_bytes];
    }
    return null;
}

/// The PMK from the shared secret `secret` and both sides' X: HKDF on
/// SHA-256, the salt the station's X, the access point's and the group.
pub fn pairwiseMaster(cb: *CryptoBase, own: *const [coordinate_bytes]u8, peer: *const [coordinate_bytes]u8, secret: *const [coordinate_bytes]u8, out: *[pmk_bytes]u8) bool {
    var salt: [2 * coordinate_bytes + 2]u8 = undefined;
    @memcpy(salt[0..coordinate_bytes], own);
    @memcpy(salt[coordinate_bytes..][0..coordinate_bytes], peer);
    salt[2 * coordinate_bytes] = @truncate(group);
    salt[2 * coordinate_bytes + 1] = @truncate(group >> 8);
    var prk: [32]u8 = undefined;
    defer wipe(&prk);
    if (cb.HkdfExtract(crypto.HASH_SHA256, &crypto.Bytes.of(&salt), &crypto.Bytes.of(secret), &prk) != crypto.CRYPTOERR_OK) return false;
    return cb.HkdfExpand(crypto.HASH_SHA256, &crypto.Bytes.of(&prk), &crypto.Bytes.of(info), out, pmk_bytes) == crypto.CRYPTOERR_OK;
}

fn wipe(bytes: []u8) void {
    for (bytes) |*byte| @as(*volatile u8, byte).* = 0;
}
