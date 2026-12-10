// SPDX-License-Identifier: MIT
//! AssociationResponse: the access point's association response, for
//! what the key management takes from it.

const sdk = @import("sdk");
const wpa = sdk.wpa;
const WPABase = @import("../wpa_base.zig").WPABase;
const _handshake = @import("_handshake.zig");

/// Hands the handshake the elements of the access point's association
/// response.
///
/// SYNOPSIS:
/// ```zig
/// fn AssociationResponse(base: *WPABase, handshake: *wpa.Handshake, elements: [*]const u8, length: u32) bool
/// ```
///
/// SINCE: 1.3. LVO -64.
///
/// INPUTS:
/// - `handshake`: from CreateHandshake.
/// - `elements`: the response's elements, from the first element's id
///   on - past its capabilities, status and association id - `length`
///   bytes, of a response that accepted the station (status 0).
///
/// RESULT:
/// True when the handshake has what it needs to go on to message 1;
/// false when the key management needs something the response does not
/// give - the station has no key then, and leaves.
///
/// BEHAVIOR:
/// For OWE the access point's Diffie-Hellman parameter element is looked
/// for: of group 19, its X on the curve. The shared secret with the
/// station's private key makes the network's key (RFC 8110: HKDF on
/// SHA-256 over the secret, the salt both X and the group), the private
/// key is forgotten, and the 4-way handshake takes EAPOL frames from
/// here on - HandshakeFrame drops them before. A response that has
/// already made the key, given again, changes nothing and answers true.
///
/// For SAE and the pre-shared key nothing is needed: true.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The elements stay the caller's.
///
/// NOTES:
/// The secret takes a point's square root and one multiplication on
/// P-256, two HMACs after it: on a Ryzen 7 7840HS well under a
/// millisecond.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AssociationElements`, `CreateHandshake`, `HandshakeFrame`
///
/// EXAMPLES:
/// ```zig
/// if (!wb.AssociationResponse(handshake, body[6..].ptr, @intCast(body.len - 6))) return leave(work);
/// ```
pub fn AssociationResponse(_: *WPABase, handshake: *wpa.Handshake, elements: [*]const u8, length: u32) bool {
    const session = _handshake.sessionOf(handshake);
    if (session.key_management != wpa.WPA_AKM_OWE) return true;
    if (session.diffie_hellman.through) return true;
    return session.diffie_hellman.received(session.crypto_base, elements[0..length], &session.key);
}
