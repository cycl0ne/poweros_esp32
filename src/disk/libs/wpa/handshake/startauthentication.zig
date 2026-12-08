// SPDX-License-Identifier: MIT
//! StartAuthentication: SAE's exchange begun, or its frame sent again.

const sdk = @import("sdk");
const wpa = sdk.wpa;
const WPABase = @import("../wpa_base.zig").WPABase;
const _handshake = @import("_handshake.zig");

/// Begins SAE's authentication with the access point, or sends the frame
/// it is at once more.
///
/// SYNOPSIS:
/// ```zig
/// fn StartAuthentication(base: *WPABase, handshake: *wpa.Handshake) bool
/// ```
///
/// SINCE: 1.2. LVO -52.
///
/// INPUTS:
/// - `handshake`: from CreateHandshake, for a join whose station element
///   has SAE.
///
/// RESULT:
/// True, with a frame handed to the hook (WPAHM_AUTHENTICATE); false for
/// a handshake whose key management is not SAE, or whose exchange is
/// through or given up - nothing is sent then.
///
/// BEHAVIOR:
/// The commit was made by CreateHandshake: the password element, a
/// random number and mask, the scalar and element they give. The first
/// call sends it. A later one sends the frame the exchange is at again -
/// the commit as it was (with the token the access point asked for, if
/// it did), or the confirm with its counter one up - which is what a
/// driver does when no answer has come for a while.
///
/// CONTEXT:
/// - Waits: no, but the hook runs inside, and may.
/// - Interrupts: no.
/// - Locks: none taken; the hook is called with whatever the caller
///   holds.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The frame handed to the hook is the handshake's, valid during the
/// call: the driver copies it into the frame it sends.
///
/// NOTES:
/// The frame's body starts at the authentication algorithm number (3);
/// the driver puts the management header in front, addressed to the
/// access point. Every authentication frame that comes back goes to
/// AuthenticationFrame.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AuthenticationFrame`, `CreateHandshake`, `StationElement`
///
/// EXAMPLES:
/// ```zig
/// for (0..3) |_| {
///     if (!wb.StartAuthentication(handshake)) break;
///     if (waitFor(&authenticated, 300)) break;
/// }
/// ```
pub fn StartAuthentication(_: *WPABase, handshake: *wpa.Handshake) bool {
    const session = _handshake.sessionOf(handshake);
    if (session.key_management != wpa.WPA_AKM_SAE) return false;
    switch (session.exchange.state) {
        .committed => {},
        .confirmed => session.exchange.again(session.crypto_base),
        else => return false,
    }
    session.sendAuthentication();
    return true;
}
