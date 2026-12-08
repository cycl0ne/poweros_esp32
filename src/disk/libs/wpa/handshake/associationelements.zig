// SPDX-License-Identifier: MIT
//! AssociationElements: what the station's association request carries
//! for the key management, besides StationElement's.

const sdk = @import("sdk");
const wpa = sdk.wpa;
const WPABase = @import("../wpa_base.zig").WPABase;
const _handshake = @import("_handshake.zig");

/// Makes the elements the association request carries for the key
/// management, after the station's RSN element.
///
/// SYNOPSIS:
/// ```zig
/// fn AssociationElements(base: *WPABase, handshake: *wpa.Handshake, into: [*]u8, size: u32) u32
/// ```
///
/// SINCE: 1.3. LVO -60.
///
/// INPUTS:
/// - `handshake`: from CreateHandshake.
/// - `into`: where the elements go, `size` bytes; `WPA_ASSOCIATION_MAX`
///   is always enough.
///
/// RESULT:
/// The length of what was written, ids and length bytes included: 0 for
/// a key management that sends nothing more, or when `size` is too
/// small.
///
/// BEHAVIOR:
/// For OWE, the station's Diffie-Hellman parameter element (an extension
/// element, 255 with extension id 32): group 19, then the X of the
/// public key CreateHandshake made. The same each time it is asked, so a
/// request sent again carries the same key. For SAE and the pre-shared
/// key, nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; the elements are the caller's copy.
///
/// NOTES:
/// A driver asks for them for every join and appends what it gets to the
/// association request, after StationElement's elements: it needs no
/// test of its own for the key management.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AssociationResponse`, `CreateHandshake`, `StationElement`
///
/// EXAMPLES:
/// ```zig
/// var more: [sdk.wpa.WPA_ASSOCIATION_MAX]u8 = undefined;
/// const more_length = wb.AssociationElements(handshake, &more, more.len);
/// ```
pub fn AssociationElements(_: *WPABase, handshake: *wpa.Handshake, into: [*]u8, size: u32) u32 {
    const session = _handshake.sessionOf(handshake);
    if (session.key_management != wpa.WPA_AKM_OWE) return 0;
    return @intCast(session.diffie_hellman.element(into[0..size]));
}
