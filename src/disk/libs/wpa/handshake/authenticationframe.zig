// SPDX-License-Identifier: MIT
//! AuthenticationFrame: an authentication frame from the access point
//! into SAE's exchange.

const sdk = @import("sdk");
const wpa = sdk.wpa;
const WPABase = @import("../wpa_base.zig").WPABase;
const _handshake = @import("_handshake.zig");

/// Hands SAE's exchange an authentication frame from the access point.
///
/// SYNOPSIS:
/// ```zig
/// fn AuthenticationFrame(base: *WPABase, handshake: *wpa.Handshake, body: [*]const u8, length: u32) void
/// ```
///
/// SINCE: 1.2. LVO -56.
///
/// INPUTS:
/// - `handshake`: from CreateHandshake.
/// - `body`: the frame's body from the authentication algorithm number
///   on, without the management header - `length` bytes.
///
/// RESULT:
/// None: what the frame leads to comes through the hook.
///
/// BEHAVIOR:
/// **The access point's commit** is checked - the group (19), a scalar
/// from 2 to the order less one, an element on the curve, neither the
/// station's own sent back - and the shared secret, the KCK, the PMK and
/// the PMKID made from it; the station's confirm goes out
/// (WPAHM_AUTHENTICATE). The same commit again means the confirm was
/// lost: it goes again, its counter one up.
///
/// **A request for a token** (status 76) makes the commit again with the
/// token, and sends it.
///
/// **The access point's confirm** is checked under the KCK; when it
/// holds, the PMK becomes the network's key for the 4-way handshake and
/// the hook is told to associate (WPAHM_AUTHENTICATED). One that does not
/// hold is dropped: the access point sends it again or gives up.
///
/// **A refusal** - a status the exchange cannot go on from, such as 77
/// for a group the access point does not take, or a commit that does not
/// check - gives the join up (WPAHM_LEAVE, `reason` the status).
///
/// Any other frame - another algorithm, an exchange through or not begun
/// - is dropped.
///
/// CONTEXT:
/// - Waits: no, but the hook runs inside, and may.
/// - Interrupts: no.
/// - Locks: none taken; the hook is called with whatever the caller
///   holds.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The frame stays the caller's; the exchange keeps what it needs of it.
///
/// NOTES:
/// The access point's commit takes the station three multiplications on
/// P-256 and an addition: on a Ryzen 7 7840HS well under a millisecond.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StartAuthentication`, `CreateHandshake`, `HandshakeFrame`
///
/// EXAMPLES:
/// ```zig
/// if (algorithm == 3) wb.AuthenticationFrame(handshake, frame[24..].ptr, @intCast(frame.len - 24));
/// ```
pub fn AuthenticationFrame(_: *WPABase, handshake: *wpa.Handshake, body: [*]const u8, length: u32) void {
    const session = _handshake.sessionOf(handshake);
    if (session.key_management != wpa.WPA_AKM_SAE) return;
    const outcome = session.exchange.received(session.crypto_base, body[0..length]);
    session.authenticationOutcome(outcome);
}
