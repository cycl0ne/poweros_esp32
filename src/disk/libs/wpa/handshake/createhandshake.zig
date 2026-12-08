// SPDX-License-Identifier: MIT
//! CreateHandshake: a key handshake for one join.

const sdk = @import("sdk");
const exec = sdk.exec;
const wpa = sdk.wpa;
const utility = sdk.utility;
const Hook = utility.Hook;
const _base = @import("../wpa_base.zig");
const WPABase = _base.WPABase;
const _element = @import("../element/_element.zig");
const eapol = @import("eapol.zig");
const _handshake = @import("_handshake.zig");
const Session = _handshake.Session;

/// Makes the station's key handshake for a join.
///
/// SYNOPSIS:
/// ```zig
/// fn CreateHandshake(base: *WPABase, tags: ?[*]const utility.TagItem) ?*wpa.Handshake
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `tags`:
///   - `WPAH_Authenticator`: the access point's address;
///   - `WPAH_Supplicant`: the station's own address;
///   - `WPAH_StationElement`: the elements the station associates with
///     (StationElement), from the RSN element's id on;
///   - `WPAH_NetworkElement`: the access point's RSN element, from its
///     beacon or probe response;
///   - `WPAH_Hook`: the hook the handshake asks its driver through;
///   - with the pre-shared key, `WPAH_Key`: the network's key
///     (PassphraseKey);
///   - with SAE, `WPAH_Password`, `WPAH_Ssid` and `WPAH_SsidLength`: the
///     passphrase and the network's name, and `WPAH_PasswordId` for a
///     passphrase that goes by an identifier;
///   - with OWE, nothing more: its key comes from the association;
///   - `WPAH_NetworkExtension`: the access point's RSN extension
///     element, where its beacon has one - the one StationElement was
///     given.
///
/// RESULT:
/// The handshake: for SAE, its commit made and waiting for
/// StartAuthentication; for OWE, its key pair made and waiting for
/// AssociationResponse; else waiting for message 1. Null when a tag the
/// key management needs is missing, an element is too long to keep (the
/// station's past `WPA_ELEMENT_MAX` bytes and a little more, the access
/// point's past 96, its extension past 16), an identifier is past
/// `WPA_IDENTIFIER_MAX`, there is no memory, or crypto.library can't be
/// opened.
///
/// BEHAVIOR:
/// The key management is the station element's: SAE, OWE or the
/// pre-shared key. For SAE the password element is made here - by hash to
/// element where the access point's extension element offers it, as
/// StationElement then did, by hunting and pecking where not - and the
/// commit with it, so StartAuthentication only sends. For OWE the
/// station's key pair is made here, for AssociationElements to send.
/// Protected management frames are on
/// where both sides' RSN elements offer them: message 3 must then bring
/// the integrity group key.
///
/// Everything the tags point at is copied: the caller's buffers may go
/// once this returns. The hook is the one pointer kept, and is called
/// from StartAuthentication, AuthenticationFrame, HandshakeFrame and
/// HandshakeSent with the handshake as the object and a
/// `wpa.HandshakeMessage`:
///
/// **WPAHM_AUTHENTICATE**: SAE's commit or confirm, an authentication
/// frame's body to send to the access point; **WPAHM_AUTHENTICATED**:
/// SAE's exchange is through, associate.
///
/// **WPAHM_SEND**: an Ethernet frame to the access point, to send now -
/// unencrypted, since no key is in before the last one - followed by
/// HandshakeSent once it has gone over the air.
///
/// **WPAHM_PAIRWISEKEY** and **WPAHM_GROUPKEY**: the keys, after message
/// 4 has gone (pairwise first, then the group's, then the integrity group
/// key), and the group keys again at every rekey.
///
/// **WPAHM_AUTHORIZED**: both keys are in; the port may open.
///
/// **WPAHM_LEAVE**: the handshake gives up - SAE's exchange failed, the
/// access point's elements in message 3 are not its beacon's, or a key
/// could not be made.
///
/// A frame the handshake can't believe - a replay counter not newer than
/// the last, a MIC that doesn't match - is dropped without a word; the
/// access point sends it again or gives up, and the radio then says the
/// station is off the network.
///
/// CONTEXT:
/// - Waits: yes - for memory, for the SHA and AES engines, and, the
///   first time, for crypto.library.
/// - Interrupts: no.
/// - Locks: the base's, while the first call opens the libraries; the
///   caller holds no spinlock.
/// - Process: the first call opens crypto.library from LIBS:, which needs
///   a process unless crypto.library is already loaded.
///
/// OWNERSHIP:
/// The handshake is the caller's, freed with DeleteHandshake. The hook
/// stays the caller's, and must stay until then.
///
/// NOTES:
/// The handshake holds the network's key, and SAE's or OWE's secrets;
/// DeleteHandshake wipes them. SAE's password element takes hunting and
/// pecking forty rounds of two HMACs and a square root, hash to element
/// two maps to the curve and a multiplication - each well under a
/// millisecond on a Ryzen 7 7840HS.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DeleteHandshake`, `HandshakeFrame`, `HandshakeSent`, `StationElement`,
/// `PassphraseKey`
///
/// EXAMPLES:
/// ```zig
/// const tags = [_]sdk.utility.TagItem{
///     .{ .tag = sdk.wpa.WPAH_Key, .data = @intFromPtr(&key) },
///     .{ .tag = sdk.wpa.WPAH_Authenticator, .data = @intFromPtr(&bssid) },
///     .{ .tag = sdk.wpa.WPAH_Supplicant, .data = @intFromPtr(&own_address) },
///     .{ .tag = sdk.wpa.WPAH_StationElement, .data = @intFromPtr(&own_element) },
///     .{ .tag = sdk.wpa.WPAH_NetworkElement, .data = @intFromPtr(&network_rsn) },
///     .{ .tag = sdk.wpa.WPAH_Hook, .data = @intFromPtr(&hook) },
///     .{},
/// };
/// const handshake = wb.CreateHandshake(&tags) orelse return error.NoHandshake;
/// ```
pub fn CreateHandshake(base: *WPABase, tags: ?[*]const utility.TagItem) ?*wpa.Handshake {
    const list = tags orelse return null;
    if (!_base.opened(base)) return null;
    const sys = base.sys_base;
    const ub = base.utility_base.?;
    const cb = base.crypto_base.?;
    const authenticator: ?*const [6]u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_Authenticator, 0, list));
    const supplicant: ?*const [6]u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_Supplicant, 0, list));
    const own: ?[*]const u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_StationElement, 0, list));
    const network: ?[*]const u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_NetworkElement, 0, list));
    const extension: ?[*]const u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_NetworkExtension, 0, list));
    const hook: ?*Hook = @ptrFromInt(ub.GetTagData(wpa.WPAH_Hook, 0, list));
    if (authenticator == null or supplicant == null or own == null or network == null or hook == null) return null;
    const own_rsn = _element.elementAt(own.?, eapol.own_ie_max - 3) orelse return null;
    const own_fields = _element.fields(own_rsn) orelse return null;
    const network_element = _element.elementAt(network.?, _handshake.network_max) orelse return null;
    const network_fields = _element.fields(network_element) orelse return null;
    const network_extension: []const u8 = if (extension) |start| _element.elementAt(start, _handshake.extension_max) orelse return null else &.{};
    const management = own_fields.key_mgmt;
    if (management != wpa.WPA_AKM_PSK and management != wpa.WPA_AKM_SAE and management != wpa.WPA_AKM_OWE) return null;
    const uses_sae = management == wpa.WPA_AKM_SAE;
    // SAE by hash to element where the access point offers it: the
    // station's elements then end in the extension element StationElement
    // put after the RSN element, made the same way here.
    const h2e = uses_sae and _element.offersH2e(network_extension);

    // What the key management needs.
    const key: ?*const [32]u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_Key, 0, list));
    const password: ?[*:0]const u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_Password, 0, list));
    const ssid: ?[*]const u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_Ssid, 0, list));
    const ssid_length = ub.GetTagData(wpa.WPAH_SsidLength, 0, list);
    const identifier: ?[*:0]const u8 = @ptrFromInt(ub.GetTagData(wpa.WPAH_PasswordId, 0, list));
    switch (management) {
        wpa.WPA_AKM_SAE => if (password == null or ssid == null or ssid_length == 0 or ssid_length > 32) return null,
        wpa.WPA_AKM_OWE => {},
        else => if (key == null) return null,
    }

    const memory = sys.AllocVec(@sizeOf(Session), exec.MEMF_CLEAR) orelse return null;
    const session: *Session = @ptrCast(@alignCast(memory));
    session.* = .{
        .crypto_base = cb,
        .utility_base = ub,
        .hook = hook.?,
        .key = if (key) |given| given.* else @splat(0),
        .authenticator_address = authenticator.?.*,
        .supplicant_address = supplicant.?.*,
        .key_management = management,
        .protected = own_fields.capabilities & _element.capability_mfp_capable != 0 and
            network_fields.capabilities & _element.capability_mfp_capable != 0,
    };
    @memcpy(session.own[0..own_rsn.len], own_rsn);
    session.own_len = own_rsn.len;
    if (h2e) session.own_len += _element.buildExtension(session.own[own_rsn.len..]);
    @memcpy(session.network[0..network_element.len], network_element);
    session.network_len = network_element.len;
    @memcpy(session.extension[0..network_extension.len], network_extension);
    session.extension_len = network_extension.len;
    const prepared = switch (management) {
        wpa.WPA_AKM_SAE => prepared: {
            const given = password.?[0..lengthOf(password.?)];
            const named: []const u8 = if (identifier) |id| id[0..lengthOf(id)] else &.{};
            break :prepared session.exchange.prepare(cb, given, named, ssid.?[0..ssid_length], &session.supplicant_address, &session.authenticator_address, h2e);
        },
        wpa.WPA_AKM_OWE => session.diffie_hellman.prepare(cb),
        else => true,
    };
    if (!prepared) {
        const bytes: [*]volatile u8 = @ptrCast(session);
        @memset(bytes[0..@sizeOf(Session)], 0);
        sys.FreeVec(session);
        return null;
    }
    session.machine = _handshake.Machine.init(session);
    return @ptrCast(session);
}

/// The length of a string, up to its zero.
fn lengthOf(text: [*:0]const u8) usize {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return length;
}
