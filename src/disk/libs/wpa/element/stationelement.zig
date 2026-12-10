// SPDX-License-Identifier: MIT
//! StationElement: the elements a station joins a network with.

const sdk = @import("sdk");
const wpa = sdk.wpa;
const WPABase = @import("../wpa_base.zig").WPABase;
const _element = @import("_element.zig");

/// Makes the elements a station associates with, from the access
/// point's: the RSN element, and for SAE with hash to element the RSN
/// extension element after it.
///
/// SYNOPSIS:
/// ```zig
/// fn StationElement(base: *WPABase, element: [*]const u8, extension: ?[*]const u8, managements: u32, into: [*]u8, size: u32) u32
/// ```
///
/// SINCE: 1.0 (`extension` and `managements` since 1.2). LVO -28.
///
/// INPUTS:
/// - `element`: the access point's RSN element from its id on, as its
///   beacon or probe response carries it.
/// - `extension`: the access point's RSN extension element (244) from its
///   id on, or null for none.
/// - `managements`: the key managements the driver can join with:
///   WPA_AKM_PSK, WPA_AKM_SAE for a driver that carries SAE's
///   authentication frames (WPAHM_AUTHENTICATE) and installs the
///   integrity group key of protected management frames, and
///   WPA_AKM_OWE for one that puts AssociationElements into its
///   association request and hands the response to AssociationResponse
///   (since 1.3).
/// - `into`: where the elements go, `size` bytes; `WPA_ELEMENT_MAX` is
///   always enough.
///
/// RESULT:
/// The length of what was written, ids and length bytes included; 0
/// when the network asks for what the library or the driver does not
/// do, or `size` is too small.
///
/// BEHAVIOR:
/// The station takes CCMP for its own traffic and the access point's
/// cipher for the group's. Of the key managements, SAE (WPA3-Personal)
/// where the network offers it and `managements` has it, then OWE (an
/// open network that makes keys in its association), else the pre-shared
/// key (WPA2-Personal); a network in transition, offering both SAE and
/// the pre-shared key, is joined with SAE by a driver that can.
///
/// With SAE the station offers protected management frames, and requires
/// them where the access point does; the access point's management group
/// cipher must then be BIP-CMAC-128. Where the access point's extension
/// element says hash to element (H2E), the station's says so too and
/// follows the RSN element: the exchange is then H2E's, else hunting and
/// pecking's.
///
/// With OWE the station offers protected management frames where the
/// access point does, and requires them where it does; its management
/// group cipher must then be BIP-CMAC-128.
///
/// With the pre-shared key the station asks for no protected management
/// frames, and a network that requires them is refused. So is one that
/// offers only TKIP, 802.1X or a WPA element - a driver knows before it
/// associates.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// What is written goes into the association request the radio sends,
/// and to CreateHandshake (WPAH_StationElement), whose message 2 repeats
/// it and which reads from it which key management, and whether H2E, the
/// join is made with.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseSecurity`, `CreateHandshake`
///
/// EXAMPLES:
/// ```zig
/// var own: [sdk.wpa.WPA_ELEMENT_MAX]u8 = undefined;
/// const own_length = wb.StationElement(network_rsn.ptr, null, sdk.wpa.WPA_AKM_PSK, &own, own.len);
/// if (own_length == 0) return error.CannotJoin;
/// ```
pub fn StationElement(_: *WPABase, element: [*]const u8, extension: ?[*]const u8, managements: u32, into: [*]u8, size: u32) u32 {
    const bytes = _element.elementAt(element, 2 + 255) orelse return 0;
    if (bytes[0] != _element.eid_rsn) return 0;
    const offered = _element.fields(bytes) orelse return 0;
    if (offered.pairwise & wpa.WPA_CIPHER_CCMP == 0) return 0;
    const out = into[0..size];
    if (offered.key_mgmt & managements & wpa.WPA_AKM_SAE != 0) {
        if (offered.mgmt_group != wpa.WPA_CIPHER_AES_128_CMAC) return 0;
        var capabilities = _element.capability_mfp_capable;
        if (offered.capabilities & _element.capability_mfp_required != 0) capabilities |= _element.capability_mfp_required;
        const length = _element.buildRsn(out, wpa.WPA_CIPHER_CCMP, offered.group, wpa.WPA_AKM_SAE, capabilities);
        if (length == 0) return 0;
        const network_extension = if (extension) |start| _element.elementAt(start, 2 + 255) orelse return 0 else &[_]u8{};
        if (!_element.offersH2e(network_extension)) return @intCast(length);
        const more = _element.buildExtension(out[length..]);
        return if (more == 0) 0 else @intCast(length + more);
    }
    if (offered.key_mgmt & managements & wpa.WPA_AKM_OWE != 0) {
        var capabilities: u16 = 0;
        if (offered.capabilities & _element.capability_mfp_capable != 0) {
            if (offered.mgmt_group != wpa.WPA_CIPHER_AES_128_CMAC) return 0;
            capabilities = _element.capability_mfp_capable;
            if (offered.capabilities & _element.capability_mfp_required != 0) capabilities |= _element.capability_mfp_required;
        }
        return @intCast(_element.buildRsn(out, wpa.WPA_CIPHER_CCMP, offered.group, wpa.WPA_AKM_OWE, capabilities));
    }
    if (offered.key_mgmt & managements & wpa.WPA_AKM_PSK == 0) return 0;
    // A network that requires protected management frames turns a
    // station without them away.
    if (offered.capabilities & _element.capability_mfp_required != 0) return 0;
    return @intCast(_element.buildRsn(out, wpa.WPA_CIPHER_CCMP, offered.group, wpa.WPA_AKM_PSK, 0));
}
