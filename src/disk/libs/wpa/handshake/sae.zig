// SPDX-License-Identifier: MIT
//! The station's side of SAE (IEEE 802.11-2020, 12.4): the authentication
//! of WPA3-Personal, a password-authenticated key exchange on P-256
//! (group 19) whose result is the pairwise master key the 4-way handshake
//! then works from.
//!
//! **The password element** (PWE) is a point both sides make from the
//! password and their two addresses, without sending anything about it:
//!
//! - *Hash to element* (H2E, 12.4.4.2.3), the only way 6 GHz takes: a
//!   point PT from the network's name and the password alone - two
//!   numbers from HKDF, each taken to the curve by the simplified SWU map
//!   and the two points added - and the PWE as PT times a number from the
//!   two addresses, modulo the order less one, plus one.
//! - *Hunting and pecking* (12.4.4.2.2): forty seeds from the password, the
//!   addresses and a counter, each stretched by 802.11's KDF into a
//!   candidate X; the first X the curve has a point for, with the Y of the
//!   seed's parity. All forty rounds run, and the first found is kept by a
//!   mask, so the time does not tell which round it was.
//!
//! **The exchange.** Each side sends a commit - a scalar, its random
//! number plus a random mask, and an element, the PWE times the mask,
//! negated - then a confirm, an HMAC under the key confirmation key over
//! both commits. The shared secret K is the peer's scalar times the PWE
//! plus the peer's element, times one's own random number: the masks drop
//! out. From K's X and the two scalars' sum come the KCK and the PMK, and
//! the PMKID is the sum's first 16 bytes.
//!
//! An access point under load answers a commit with a token to repeat
//! (status 76); the commit goes again with it - in place for hunting and
//! pecking, in a container element for H2E. A peer's commit is held to a
//! scalar from 2 to the order less one and an element on the curve, and
//! refused when it is the station's own sent back. A confirm that does
//! not verify is dropped, as the standard says; the access point repeats
//! it or gives up.
//!
//! The machine builds the frames' bodies - from the authentication
//! algorithm number on - into its own buffer; whoever drives it sends
//! them. Every curve operation is crypto.library's.

const sdk = @import("sdk");
const crypto = sdk.crypto;
const Bytes = crypto.Bytes;
const CryptoBase = sdk.interface.crypto.CryptoBase;
const keys = @import("../key/keys.zig");

/// The authentication algorithm, and the group: P-256.
pub const algorithm = 3;
pub const group = 19;
const curve = crypto.CURVE_P256;
/// A scalar or coordinate, a point uncompressed, a point's X and Y.
const scalar_bytes = 32;
const point_bytes = 65;
const element_bytes = 64;
const hash_bytes = 32;
pub const pmk_bytes = 32;
pub const pmkid_bytes = 16;

/// Status codes: success, the token an access point asks to be repeated,
/// a group it does not take, and the commit of H2E.
pub const status_success = 0;
pub const status_unspecified = 1;
pub const status_anti_clogging = 76;
pub const status_unsupported_group = 77;
pub const status_hash_to_element = 126;

/// Element ids: the extension element and the extensions SAE uses.
const eid_extension = 255;
const ext_password_identifier = 33;
const ext_rejected_groups = 92;
const ext_token_container = 93;

/// The rounds of hunting and pecking.
const rounds = 40;
/// The longest token, password identifier and peer's rejected groups
/// kept.
pub const token_max = 64;
pub const identifier_max = 32;
const rejected_max = 16;
/// The longest body the station sends: the fixed fields, a token in
/// place or in its container, scalar, element and identifier.
pub const frame_max = 8 + 3 + token_max + scalar_bytes + element_bytes + 3 + identifier_max;

const prime = [_]u8{
    0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
};

/// What a frame from the access point leads to.
pub const Outcome = union(enum) {
    /// Nothing to do: the frame was dropped, or needs no answer.
    none,
    /// The body in `frame` is to be sent.
    send,
    /// The exchange is through: the PMK is made.
    accepted,
    /// The exchange failed, with the status to give as the reason.
    failed: u16,
};

pub const State = enum(u8) { nothing, committed, confirmed, accepted };

pub const Sae = struct {
    h2e: bool = false,
    state: State = .nothing,
    pwe: [point_bytes]u8 = @splat(0),
    rand: [scalar_bytes]u8 = @splat(0),
    scalar: [scalar_bytes]u8 = @splat(0),
    element: [point_bytes]u8 = @splat(0),
    peer_scalar: [scalar_bytes]u8 = @splat(0),
    peer_element: [point_bytes]u8 = @splat(0),
    peer_rejected: [rejected_max]u8 = @splat(0),
    peer_rejected_len: usize = 0,
    identifier: [identifier_max]u8 = @splat(0),
    identifier_len: usize = 0,
    kck: [hash_bytes]u8 = @splat(0),
    pmk: [pmk_bytes]u8 = @splat(0),
    pmkid: [pmkid_bytes]u8 = @splat(0),
    send_confirm: u16 = 0,
    token: [token_max]u8 = @splat(0),
    token_len: usize = 0,
    /// The body to send, and its length.
    frame: [frame_max]u8 = @splat(0),
    frame_len: usize = 0,

    /// The exchange made ready: the password element from the password
    /// (and its identifier), the network's name and both addresses, and
    /// the commit built from a fresh random number and mask. False when
    /// the identifier is too long or a step of the arithmetic fails.
    pub fn prepare(sae: *Sae, cb: *CryptoBase, password: []const u8, identifier: []const u8, ssid: []const u8, own: *const [6]u8, peer: *const [6]u8, h2e: bool) bool {
        var rand: [scalar_bytes]u8 = undefined;
        var mask: [scalar_bytes]u8 = undefined;
        defer wipe(&mask);
        defer wipe(&rand);
        if (!randomScalar(cb, &rand) or !randomScalar(cb, &mask)) return false;
        return sae.prepareWith(cb, password, identifier, ssid, own, peer, h2e, &rand, &mask);
    }

    /// The same with the random number and the mask given: what the
    /// tests hold to 802.11's vectors.
    pub fn prepareWith(sae: *Sae, cb: *CryptoBase, password: []const u8, identifier: []const u8, ssid: []const u8, own: *const [6]u8, peer: *const [6]u8, h2e: bool, rand: *const [scalar_bytes]u8, mask: *const [scalar_bytes]u8) bool {
        if (identifier.len > identifier_max) return false;
        sae.* = .{ .h2e = h2e };
        @memcpy(sae.identifier[0..identifier.len], identifier);
        sae.identifier_len = identifier.len;
        const made = if (h2e)
            hashToElement(cb, password, identifier, ssid, own, peer, &sae.pwe)
        else
            huntAndPeck(cb, password, identifier, own, peer, &sae.pwe);
        if (!made) return false;
        sae.rand = rand.*;
        if (cb.AddScalars(curve, rand, mask, &sae.scalar) != crypto.CRYPTOERR_OK) return false;
        if (cb.MultiplyPoint(curve, mask, &sae.pwe, &sae.element) != crypto.CRYPTOERR_OK) return false;
        if (cb.NegatePoint(curve, &sae.element, &sae.element) != crypto.CRYPTOERR_OK) return false;
        sae.buildCommit();
        sae.state = .committed;
        return true;
    }

    /// The frame to send again when no answer came: the commit as it
    /// was, or the confirm with its counter one up.
    pub fn again(sae: *Sae, cb: *CryptoBase) void {
        if (sae.state != .confirmed) return;
        sae.send_confirm +%= 1;
        sae.buildConfirm(cb);
    }

    /// A frame from the access point, its body from the algorithm
    /// number on.
    pub fn received(sae: *Sae, cb: *CryptoBase, body: []const u8) Outcome {
        if (body.len < 6 or get16(body, 0) != algorithm) return .none;
        const sequence = get16(body, 2);
        const status = get16(body, 4);
        const rest = body[6..];
        return switch (sequence) {
            1 => sae.commitIn(cb, status, rest),
            2 => sae.confirmIn(cb, status, rest),
            else => .none,
        };
    }

    /// Everything secret overwritten.
    pub fn clear(sae: *Sae) void {
        wipe(&sae.rand);
        wipe(&sae.pwe);
        wipe(&sae.kck);
        wipe(&sae.pmk);
        sae.state = .nothing;
    }

    fn commitIn(sae: *Sae, cb: *CryptoBase, status: u16, fields: []const u8) Outcome {
        if (status == status_anti_clogging) {
            if (sae.state != .committed) return .none;
            return sae.tokenIn(fields);
        }
        const expected: u16 = if (sae.h2e) status_hash_to_element else status_success;
        if (status != expected) return if (status == status_success or status == status_hash_to_element) .{ .failed = status_unspecified } else .{ .failed = status };
        if (fields.len < 2 + scalar_bytes + element_bytes) return .none;
        if (get16(fields, 0) != group) return .{ .failed = status_unsupported_group };
        const scalar = fields[2..][0..scalar_bytes];
        const element = fields[2 + scalar_bytes ..][0..element_bytes];
        switch (sae.state) {
            .committed => {},
            // The access point's commit again: the confirm it missed,
            // with the counter one up.
            .confirmed => {
                if (!same(scalar, &sae.peer_scalar) or !same(element, sae.peer_element[1..])) return .none;
                sae.again(cb);
                return .send;
            },
            else => return .none,
        }
        // A scalar from 2 to the order less one, and an element on the
        // curve; neither the station's own sent back.
        var reduced: [scalar_bytes]u8 = undefined;
        if (cb.ReduceScalar(curve, crypto.SCALAR_REDUCE, &Bytes.of(scalar), &reduced) != crypto.CRYPTOERR_OK) return .none;
        if (!same(&reduced, scalar) or below2(scalar)) return .{ .failed = status_unspecified };
        var peer_element: [point_bytes]u8 = undefined;
        if (cb.DecodePoint(curve, &Bytes.of(element), &peer_element) != crypto.CRYPTOERR_OK) return .{ .failed = status_unspecified };
        if (same(scalar, &sae.scalar) and same(&peer_element, &sae.element)) return .{ .failed = status_unspecified };
        sae.peer_scalar = scalar.*;
        sae.peer_element = peer_element;
        sae.peer_rejected_len = 0;
        if (findExtension(fields[2 + scalar_bytes + element_bytes ..], ext_rejected_groups)) |groups| {
            if (groups.len > rejected_max) return .{ .failed = status_unspecified };
            @memcpy(sae.peer_rejected[0..groups.len], groups);
            sae.peer_rejected_len = groups.len;
        }
        if (!sae.deriveKeys(cb)) return .{ .failed = status_unspecified };
        sae.send_confirm = 1;
        sae.buildConfirm(cb);
        sae.state = .confirmed;
        return .send;
    }

    /// An access point's request for a token: the commit built again
    /// with it.
    fn tokenIn(sae: *Sae, fields: []const u8) Outcome {
        if (fields.len < 2 or get16(fields, 0) != group) return .none;
        var token = fields[2..];
        if (sae.h2e) {
            // In a container element: 255, length, 93, the token.
            if (token.len < 3 or token[0] != eid_extension or token[2] != ext_token_container) return .none;
            const length = @as(usize, token[1]);
            if (length < 1 or 2 + length > token.len) return .none;
            token = token[3 .. 2 + length];
        }
        if (token.len == 0 or token.len > token_max) return .none;
        @memcpy(sae.token[0..token.len], token);
        sae.token_len = token.len;
        sae.buildCommit();
        return .send;
    }

    fn confirmIn(sae: *Sae, cb: *CryptoBase, status: u16, fields: []const u8) Outcome {
        if (sae.state != .confirmed) return .none;
        if (status != status_success) return .{ .failed = status };
        if (fields.len < 2 + hash_bytes) return .none;
        var expected: [hash_bytes]u8 = undefined;
        confirmOf(cb, &sae.kck, fields[0..2], &sae.peer_scalar, &sae.peer_element, &sae.scalar, &sae.element, &expected);
        var differ: u8 = 0;
        for (fields[2..][0..hash_bytes], &expected) |given, made| differ |= given ^ made;
        if (differ != 0) return .none;
        sae.state = .accepted;
        return .accepted;
    }

    /// K, and from it the KCK, the PMK and the PMKID.
    fn deriveKeys(sae: *Sae, cb: *CryptoBase) bool {
        var k: [point_bytes]u8 = undefined;
        defer wipe(&k);
        if (cb.MultiplyPoint(curve, &sae.peer_scalar, &sae.pwe, &k) != crypto.CRYPTOERR_OK) return false;
        if (cb.AddPoints(curve, &k, &sae.peer_element, &k) != crypto.CRYPTOERR_OK) return false;
        if (cb.MultiplyPoint(curve, &sae.rand, &k, &k) != crypto.CRYPTOERR_OK) return false;
        // keyseed = H(salt, k): zeroes, or H2E's rejected groups.
        const zeroes: [hash_bytes]u8 = @splat(0);
        const salt: []const u8 = if (sae.h2e and sae.peer_rejected_len != 0) sae.peer_rejected[0..sae.peer_rejected_len] else &zeroes;
        var keyseed: [hash_bytes]u8 = undefined;
        defer wipe(&keyseed);
        if (cb.HkdfExtract(crypto.HASH_SHA256, &Bytes.of(salt), &Bytes.of(k[1..33]), &keyseed) != crypto.CRYPTOERR_OK) return false;
        var context: [scalar_bytes]u8 = undefined;
        if (cb.AddScalars(curve, &sae.scalar, &sae.peer_scalar, &context) != crypto.CRYPTOERR_OK) return false;
        var both: [hash_bytes + pmk_bytes]u8 = undefined;
        defer wipe(&both);
        if (!keys.kdf(cb, &keyseed, "SAE KCK and PMK", &context, &both)) return false;
        sae.kck = both[0..hash_bytes].*;
        sae.pmk = both[hash_bytes..].*;
        sae.pmkid = context[0..pmkid_bytes].*;
        return true;
    }

    /// The commit: algorithm, sequence 1, the status of its method, the
    /// group, the token where hunting and pecking puts it, the scalar,
    /// the element's X and Y, the password identifier, and H2E's token
    /// container.
    fn buildCommit(sae: *Sae) void {
        var at: usize = 0;
        at = put16(&sae.frame, at, algorithm);
        at = put16(&sae.frame, at, 1);
        at = put16(&sae.frame, at, if (sae.h2e) status_hash_to_element else status_success);
        at = put16(&sae.frame, at, group);
        if (!sae.h2e) at = append(&sae.frame, at, sae.token[0..sae.token_len]);
        at = append(&sae.frame, at, &sae.scalar);
        at = append(&sae.frame, at, sae.element[1..]);
        if (sae.identifier_len != 0) at = extension(&sae.frame, at, ext_password_identifier, sae.identifier[0..sae.identifier_len]);
        if (sae.h2e and sae.token_len != 0) at = extension(&sae.frame, at, ext_token_container, sae.token[0..sae.token_len]);
        sae.frame_len = at;
    }

    /// The confirm: algorithm, sequence 2, success, the counter and the
    /// HMAC over the station's commit, then the access point's.
    fn buildConfirm(sae: *Sae, cb: *CryptoBase) void {
        var at: usize = 0;
        at = put16(&sae.frame, at, algorithm);
        at = put16(&sae.frame, at, 2);
        at = put16(&sae.frame, at, status_success);
        const counter = [2]u8{ @truncate(sae.send_confirm), @truncate(sae.send_confirm >> 8) };
        at = append(&sae.frame, at, &counter);
        confirmOf(cb, &sae.kck, &counter, &sae.scalar, &sae.element, &sae.peer_scalar, &sae.peer_element, sae.frame[at..][0..hash_bytes]);
        sae.frame_len = at + hash_bytes;
    }
};

/// CN: HMAC-SHA-256 under the KCK over the counter, then the first
/// scalar and element, then the second.
fn confirmOf(cb: *CryptoBase, kck: *const [hash_bytes]u8, counter: *const [2]u8, scalar1: *const [scalar_bytes]u8, element1: *const [point_bytes]u8, scalar2: *const [scalar_bytes]u8, element2: *const [point_bytes]u8, out: *[hash_bytes]u8) void {
    const pieces = [_]Bytes{ .of(counter), .of(scalar1), .of(element1[1..]), .of(scalar2), .of(element2[1..]) };
    _ = cb.HmacPieces(crypto.HASH_SHA256, kck, hash_bytes, &pieces, pieces.len, out);
}

/// H2E: PT from the name, the password and its identifier, then the PWE
/// as PT times val, val being the two addresses' HKDF-Extract modulo the
/// order less one, plus one.
fn hashToElement(cb: *CryptoBase, password: []const u8, identifier: []const u8, ssid: []const u8, own: *const [6]u8, peer: *const [6]u8, pwe: *[point_bytes]u8) bool {
    var seed: [hash_bytes]u8 = undefined;
    defer wipe(&seed);
    // HKDF-Extract with the name as the salt, over password || identifier.
    const material = [_]Bytes{ .of(password), .of(identifier) };
    if (cb.HmacPieces(crypto.HASH_SHA256, ssid.ptr, @intCast(ssid.len), &material, material.len, &seed) != hash_bytes) return false;
    var halves: [2][point_bytes]u8 = undefined;
    defer for (&halves) |*half| wipe(half);
    for (&halves, [_][]const u8{ "SAE Hash to Element u1 P1", "SAE Hash to Element u2 P2" }) |*half, info| {
        var value: [scalar_bytes + scalar_bytes / 2]u8 = undefined;
        defer wipe(&value);
        if (cb.HkdfExpand(crypto.HASH_SHA256, &Bytes.of(&seed), &Bytes.of(info), &value, value.len) != crypto.CRYPTOERR_OK) return false;
        if (cb.MapToCurve(curve, &Bytes.of(&value), half) != crypto.CRYPTOERR_OK) return false;
    }
    var pt: [point_bytes]u8 = undefined;
    defer wipe(&pt);
    if (cb.AddPoints(curve, &halves[0], &halves[1], &pt) != crypto.CRYPTOERR_OK) return false;
    const zeroes: [hash_bytes]u8 = @splat(0);
    const addresses = ordered(own, peer);
    var val: [scalar_bytes]u8 = undefined;
    defer wipe(&val);
    if (cb.HkdfExtract(crypto.HASH_SHA256, &Bytes.of(&zeroes), &Bytes.of(&addresses), &val) != crypto.CRYPTOERR_OK) return false;
    if (cb.ReduceScalar(curve, crypto.SCALAR_NONZERO, &Bytes.of(&val), &val) != crypto.CRYPTOERR_OK) return false;
    return cb.MultiplyPoint(curve, &val, &pt, pwe) == crypto.CRYPTOERR_OK;
}

/// Hunting and pecking: forty rounds, every one run, the first point
/// found kept by a mask.
fn huntAndPeck(cb: *CryptoBase, password: []const u8, identifier: []const u8, own: *const [6]u8, peer: *const [6]u8, pwe: *[point_bytes]u8) bool {
    const addresses = ordered(own, peer);
    var found: u8 = 0;
    var point: [point_bytes]u8 = @splat(0);
    defer wipe(&point);
    for (1..rounds + 1) |counter| {
        const count = [_]u8{@intCast(counter)};
        var seed: [hash_bytes]u8 = undefined;
        defer wipe(&seed);
        const material = [_]Bytes{ .of(password), .of(identifier), .of(&count) };
        if (cb.HmacPieces(crypto.HASH_SHA256, &addresses, addresses.len, &material, material.len, &seed) != hash_bytes) return false;
        var candidate: [1 + scalar_bytes]u8 = undefined;
        defer wipe(&candidate);
        if (!keys.kdf(cb, &seed, "SAE Hunting and Pecking", &prime, candidate[1..])) return false;
        candidate[0] = 2 | (seed[hash_bytes - 1] & 1);
        const is_point: u8 = @intFromBool(cb.DecodePoint(curve, &Bytes.of(&candidate), &point) == crypto.CRYPTOERR_OK);
        // Taken where this round found one and none was found before.
        const take: u8 = 0 -% (is_point & ~found & 1);
        for (pwe, point) |*kept, byte| kept.* = (byte & take) | (kept.* & ~take);
        found |= is_point;
    }
    return found != 0;
}

/// A random scalar from 2 to the order less one: 64 random bytes reduced,
/// drawn again in the rare case of 0 or 1.
fn randomScalar(cb: *CryptoBase, out: *[scalar_bytes]u8) bool {
    while (true) {
        var random: [2 * scalar_bytes]u8 = undefined;
        defer wipe(&random);
        cb.RandomBytes(&random, random.len);
        if (cb.ReduceScalar(curve, crypto.SCALAR_REDUCE, &Bytes.of(&random), out) != crypto.CRYPTOERR_OK) return false;
        if (!below2(out)) return true;
    }
}

/// Whether a scalar is 0 or 1.
fn below2(scalar: *const [scalar_bytes]u8) bool {
    var high: u8 = 0;
    for (scalar[0 .. scalar_bytes - 1]) |byte| high |= byte;
    return high == 0 and scalar[scalar_bytes - 1] < 2;
}

/// The larger of two addresses, then the smaller.
fn ordered(first: *const [6]u8, second: *const [6]u8) [12]u8 {
    for (first, second) |a, b| {
        if (a != b) return if (a > b) first.* ++ second.* else second.* ++ first.*;
    }
    return first.* ++ second.*;
}

/// The body of extension element `id` among `elements`, or null.
fn findExtension(elements: []const u8, id: u8) ?[]const u8 {
    var at: usize = 0;
    while (at + 2 <= elements.len) {
        const length = @as(usize, elements[at + 1]);
        if (at + 2 + length > elements.len) return null;
        if (elements[at] == eid_extension and length >= 1 and elements[at + 2] == id) return elements[at + 3 .. at + 2 + length];
        at += 2 + length;
    }
    return null;
}

fn same(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var differ: u8 = 0;
    for (a, b) |x, y| differ |= x ^ y;
    return differ == 0;
}

fn get16(bytes: []const u8, at: usize) u16 {
    return @as(u16, bytes[at]) | @as(u16, bytes[at + 1]) << 8;
}

fn put16(frame: []u8, at: usize, value: u16) usize {
    frame[at] = @truncate(value);
    frame[at + 1] = @truncate(value >> 8);
    return at + 2;
}

fn append(frame: []u8, at: usize, bytes: []const u8) usize {
    @memcpy(frame[at..][0..bytes.len], bytes);
    return at + bytes.len;
}

/// An extension element: 255, its length, `id`, `body`.
fn extension(frame: []u8, at: usize, id: u8, body: []const u8) usize {
    frame[at] = eid_extension;
    frame[at + 1] = @intCast(1 + body.len);
    frame[at + 2] = id;
    return append(frame, at + 3, body);
}

fn wipe(bytes: []u8) void {
    for (bytes) |*byte| @as(*volatile u8, byte).* = 0;
}
