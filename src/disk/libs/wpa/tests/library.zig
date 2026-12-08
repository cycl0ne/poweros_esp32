// SPDX-License-Identifier: MIT
//! Host tests of wpa.library through its jump table, made from its ROM
//! tag on the host's exec, with utility.library and crypto.library beside
//! it: the key from a passphrase (IEEE 802.11's example) and from hex
//! digits, the elements read and made - SAE's among them - a handshake
//! made, fed message 1, asking its hook to send message 2, and freed, and
//! a WPA3 join through SAE's exchange against an access point's machine
//! up to a message 2 under the PMK it made, and an OWE join - the
//! station's key in the association, the access point's taken, message 2
//! under the PMK both sides made - with nothing left behind. The
//! handshake itself, every message of it, is tests/eapol.zig, SAE's
//! exchange tests/sae.zig, OWE's tests/owe.zig.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const wpa = sdk.wpa;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const WPABase = sdk.interface.wpa.WPABase;
const crypto_init = @import("../../crypto/crypto_init.zig");
const wpa_init = @import("../wpa_init.zig");
const sae = @import("../handshake/sae.zig");
const keys = @import("../key/keys.zig");
const crypto = sdk.crypto;
const CryptoBase = sdk.interface.crypto.CryptoBase;
const kexec = @import("host_rom").exec;
const utility_library = @import("host_rom").utility;

const testing = std.testing;

const Rig = struct {
    kub: *utility_library.UtilityBase,
    sys: *ExecBase,
    crypto_lib: *exec.Library,
    wpa_lib: *exec.Library,
    wb: *WPABase,

    fn init() !Rig {
        const kub = try utility_library.setUp();
        const sys = kexec.SysBase.iface();
        const crypto_made = kexec.InitResident(kexec.SysBase, &crypto_init.crypto_library_tag, null) orelse return error.NoCrypto;
        const wpa_made = kexec.InitResident(kexec.SysBase, &wpa_init.wpa_library_tag, null) orelse return error.NoWpa;
        const opened = sys.OpenLibrary(wpa.WPANAME, 1) orelse return error.NoBase;
        return .{
            .kub = kub,
            .sys = sys,
            .crypto_lib = @ptrCast(@alignCast(crypto_made)),
            .wpa_lib = @ptrCast(@alignCast(wpa_made)),
            .wb = @ptrCast(opened),
        };
    }

    fn deinit(rig: *Rig) !void {
        rig.sys.CloseLibrary(rig.wb.lib());
        // Its expunge closes what it opened, crypto.library among them.
        _ = rig.sys.RemLibrary(rig.wpa_lib);
        _ = rig.sys.RemLibrary(rig.crypto_lib);
        try utility_library.tearDown(rig.kub);
        try kexec.expectNoLeaks();
        kexec.deinit();
    }
};

fn hex(comptime text: []const u8) [text.len / 2]u8 {
    var out: [text.len / 2]u8 = undefined;
    _ = std.fmt.hexToBytes(&out, text) catch unreachable;
    return out;
}

/// The length of an RSN element of one cipher and one key management.
const rsn_length = 22;

/// An access point's RSN element: CCMP for both, PSK.
const network_rsn = [_]u8{
    0x30, 0x14, 0x01, 0x00, 0x00, 0x0F, 0xAC, 0x04,
    0x01, 0x00, 0x00, 0x0F, 0xAC, 0x04, 0x01, 0x00,
    0x00, 0x0F, 0xAC, 0x02, 0x0C, 0x00,
};

test "the key from a passphrase, and from 64 hex digits" {
    var rig = try Rig.init();
    var key: [wpa.WPA_KEY_BYTES]u8 = undefined;
    try testing.expect(rig.wb.PassphraseKey("password", "IEEE", 4, &key));
    try testing.expectEqualSlices(u8, &hex("f42c6fc52df0ebef9ebb4b90b38a5f902e83fe1b135a70e23aed762e9710a12e"), &key);
    var from_hex: [wpa.WPA_KEY_BYTES]u8 = undefined;
    try testing.expect(rig.wb.PassphraseKey("f42c6fc52df0ebef9ebb4b90b38a5f902e83fe1b135a70e23aed762e9710A12E", "IEEE", 4, &from_hex));
    try testing.expectEqualSlices(u8, &key, &from_hex);
    // Too short, not hex, no name.
    try testing.expect(!rig.wb.PassphraseKey("seven77", "IEEE", 4, &key));
    try testing.expect(!rig.wb.PassphraseKey("g42c6fc52df0ebef9ebb4b90b38a5f902e83fe1b135a70e23aed762e9710a12e", "IEEE", 4, &key));
    try testing.expect(!rig.wb.PassphraseKey("password", "IEEE", 0, &key));
    try rig.deinit();
}

test "an element read, and the station's made from it" {
    var rig = try Rig.init();
    var security: wpa.Security = .{};
    try testing.expect(rig.wb.ParseSecurity(&network_rsn, &security));
    try testing.expectEqual(wpa.WPA_PROTO_RSN, security.protocol);
    try testing.expectEqual(wpa.WPA_CIPHER_CCMP, security.pairwise);
    try testing.expectEqual(wpa.WPA_AKM_PSK, security.managements);
    try testing.expectEqual(@as(u32, 0x000C), security.capabilities);
    try testing.expectEqual(wpa.WPA_CIPHER_AES_128_CMAC, security.group_management);

    var own: [wpa.WPA_ELEMENT_MAX]u8 = undefined;
    const psk = wpa.WPA_AKM_PSK;
    const length = rig.wb.StationElement(&network_rsn, null, psk, &own, own.len);
    try testing.expectEqual(@as(u32, rsn_length), length);
    // The access point's, but with the station's own capabilities: none.
    try testing.expectEqualSlices(u8, network_rsn[0..20], own[0..20]);
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, own[20..22]);
    // A driver that can do SAE too joins a network of the pre-shared key
    // alone the same way.
    try testing.expectEqual(@as(u32, rsn_length), rig.wb.StationElement(&network_rsn, null, psk | wpa.WPA_AKM_SAE, &own, own.len));
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, own[20..22]);

    // SAE alone, and protected management frames required, are refused
    // a driver of the pre-shared key alone.
    var sae_only = network_rsn;
    sae_only[19] = 8;
    try testing.expectEqual(@as(u32, 0), rig.wb.StationElement(&sae_only, null, psk, &own, own.len));
    var mfp = network_rsn;
    mfp[20] = 0xC0;
    try testing.expectEqual(@as(u32, 0), rig.wb.StationElement(&mfp, null, psk, &own, own.len));
    try testing.expectEqual(@as(u32, 0), rig.wb.StationElement(&network_rsn, null, psk, &own, 21));
    try rig.deinit();
}

/// An access point in transition: CCMP, the pre-shared key and SAE, and
/// protected management frames offered.
const transition_rsn = [_]u8{
    0x30, 0x18, 0x01, 0x00, 0x00, 0x0F, 0xAC, 0x04,
    0x01, 0x00, 0x00, 0x0F, 0xAC, 0x04, 0x02, 0x00,
    0x00, 0x0F, 0xAC, 0x02, 0x00, 0x0F, 0xAC, 0x08,
    0x80, 0x00,
};
/// Its RSN extension element: hash to element.
const network_rsnxe = [_]u8{ 244, 1, 0x20 };

test "SAE's elements: chosen where the driver can, protected management frames, H2E's extension" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const both = wpa.WPA_AKM_PSK | wpa.WPA_AKM_SAE;
    var own: [wpa.WPA_ELEMENT_MAX]u8 = undefined;

    // In transition: SAE for a driver that can, frames offered to be
    // protected; the pre-shared key, unprotected, for one that can't.
    try testing.expectEqual(@as(u32, rsn_length), rig.wb.StationElement(&transition_rsn, null, both, &own, own.len));
    var security: wpa.Security = .{};
    try testing.expect(rig.wb.ParseSecurity(&own, &security));
    try testing.expectEqual(wpa.WPA_AKM_SAE, security.managements);
    try testing.expectEqual(@as(u32, 0x0080), security.capabilities);
    try testing.expectEqual(@as(u32, rsn_length), rig.wb.StationElement(&transition_rsn, null, wpa.WPA_AKM_PSK, &own, own.len));
    try testing.expect(rig.wb.ParseSecurity(&own, &security));
    try testing.expectEqual(wpa.WPA_AKM_PSK, security.managements);
    try testing.expectEqual(@as(u32, 0), security.capabilities);

    // With H2E's extension element: the station's follows its RSN element.
    try testing.expectEqual(@as(u32, rsn_length + 3), rig.wb.StationElement(&transition_rsn, &network_rsnxe, both, &own, own.len));
    try testing.expectEqualSlices(u8, &network_rsnxe, own[rsn_length..][0..3]);
    try testing.expectEqual(@as(u32, 0), rig.wb.StationElement(&transition_rsn, &network_rsnxe, both, &own, rsn_length + 2));
    // An extension element without H2E's bit: hunting and pecking.
    const other_rsnxe = [_]u8{ 244, 1, 0x10 };
    try testing.expectEqual(@as(u32, rsn_length), rig.wb.StationElement(&transition_rsn, &other_rsnxe, both, &own, own.len));

    // Required protection is required back; a management cipher other
    // than BIP-CMAC-128 is refused.
    var required = transition_rsn;
    required[24] = 0xC0;
    try testing.expectEqual(@as(u32, rsn_length), rig.wb.StationElement(&required, null, both, &own, own.len));
    try testing.expect(rig.wb.ParseSecurity(&own, &security));
    try testing.expectEqual(@as(u32, 0x00C0), security.capabilities);
    const gmac_rsn = transition_rsn[0..2].* ++ transition_rsn[2..].* ++ [_]u8{ 0x00, 0x00, 0x00, 0x0F, 0xAC, 0x0B };
    var gmac = gmac_rsn;
    gmac[1] += 6;
    try testing.expectEqual(@as(u32, 0), rig.wb.StationElement(&gmac, null, both, &own, own.len));
}

/// What the hook was asked, the last time.
const Heard = struct {
    kind: u32 = 0,
    number: u32 = 0,
    frame: [256]u8 = @splat(0),
    length: usize = 0,
    reason: u32 = 0,
    calls: u32 = 0,
};

fn hookEntry(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = object;
    const heard: *Heard = @ptrCast(@alignCast(hook.data.?));
    const asked: *const wpa.HandshakeMessage = @ptrCast(@alignCast(message.?));
    heard.kind = asked.kind;
    heard.number = asked.number;
    heard.length = asked.length;
    heard.reason = asked.reason;
    if (asked.data) |data| @memcpy(heard.frame[0..asked.length], data[0..asked.length]);
    heard.calls += 1;
    return 0;
}

test "a handshake made, message 1 answered through the hook, freed" {
    var rig = try Rig.init();
    var heard: Heard = .{};
    var hook: utility.Hook = .{ .entry = &hookEntry, .data = &heard };
    var key: [wpa.WPA_KEY_BYTES]u8 = undefined;
    try testing.expect(rig.wb.PassphraseKey("password", "IEEE", 4, &key));
    const authenticator = [6]u8{ 0x00, 0x11, 0x22, 0x33, 0x44, 0x55 };
    const supplicant = [6]u8{ 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB };
    var own: [wpa.WPA_ELEMENT_MAX]u8 = undefined;
    _ = rig.wb.StationElement(&network_rsn, null, wpa.WPA_AKM_PSK, &own, own.len);

    // A tag missing: no handshake.
    var tags = [_]utility.TagItem{
        .{ .tag = wpa.WPAH_Key, .data = @intFromPtr(&key) },
        .{ .tag = wpa.WPAH_Authenticator, .data = @intFromPtr(&authenticator) },
        .{ .tag = wpa.WPAH_Supplicant, .data = @intFromPtr(&supplicant) },
        .{ .tag = wpa.WPAH_StationElement, .data = @intFromPtr(&own) },
        .{ .tag = wpa.WPAH_NetworkElement, .data = @intFromPtr(&network_rsn) },
        .{},
        .{},
    };
    try testing.expect(rig.wb.CreateHandshake(&tags) == null);
    tags[5] = .{ .tag = wpa.WPAH_Hook, .data = @intFromPtr(&hook) };
    const handshake = rig.wb.CreateHandshake(&tags) orelse return error.NoHandshake;
    try testing.expectEqual(wpa.WPAHS_WAITING, rig.wb.HandshakeStatus(handshake));
    // The pre-shared key adds nothing to the association, and needs
    // nothing from its response.
    var more: [wpa.WPA_ASSOCIATION_MAX]u8 = undefined;
    try testing.expectEqual(@as(u32, 0), rig.wb.AssociationElements(handshake, &more, more.len));
    try testing.expect(rig.wb.AssociationResponse(handshake, &network_rsn, network_rsn.len));

    // Message 1: the 802.1X header, an RSN key descriptor, pairwise and
    // ack, version 2, replay counter 1, the access point's nonce.
    var message1: [99]u8 = @splat(0);
    message1[0] = 2;
    message1[1] = 3;
    message1[3] = 95;
    message1[4] = 2;
    message1[5] = 0x00;
    message1[6] = 0x8A;
    message1[16] = 1;
    @memset(message1[17..49], 0xA1);
    rig.wb.HandshakeFrame(handshake, &message1, message1.len);

    // Message 2 to send: to the access point, from the station, EAPOL,
    // with the station's element as its key data.
    try testing.expectEqual(wpa.WPAHM_SEND, heard.kind);
    try testing.expectEqual(@as(u32, 1), heard.number);
    try testing.expectEqual(@as(usize, 14 + 99 + rsn_length), heard.length);
    try testing.expectEqualSlices(u8, &authenticator, heard.frame[0..6]);
    try testing.expectEqualSlices(u8, &supplicant, heard.frame[6..12]);
    try testing.expectEqualSlices(u8, &.{ 0x88, 0x8E }, heard.frame[12..14]);
    try testing.expectEqualSlices(u8, own[0..rsn_length], heard.frame[14 + 99 ..][0..rsn_length]);
    try testing.expectEqual(wpa.WPAHS_RUNNING, rig.wb.HandshakeStatus(handshake));

    // Message 2 gone, and a number never sent: no keys, nothing asked.
    const calls = heard.calls;
    rig.wb.HandshakeSent(handshake, 1);
    rig.wb.HandshakeSent(handshake, 7);
    try testing.expectEqual(calls, heard.calls);

    rig.wb.DeleteHandshake(handshake);
    rig.wb.DeleteHandshake(null);
    try rig.deinit();
}

test "a WPA3 join: SAE's exchange through the hook, then message 2 under the PMK it made" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb: *CryptoBase = @ptrCast(rig.sys.OpenLibrary(crypto.CRYPTONAME, 1) orelse return error.NoCrypto);
    defer rig.sys.CloseLibrary(cb.lib());
    var heard: Heard = .{};
    var hook: utility.Hook = .{ .entry = &hookEntry, .data = &heard };
    const authenticator = [6]u8{ 0x00, 0x11, 0x22, 0x33, 0x44, 0x55 };
    const supplicant = [6]u8{ 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB };
    const ssid = "Hortensienweg";
    var own: [wpa.WPA_ELEMENT_MAX]u8 = undefined;
    const own_length = rig.wb.StationElement(&transition_rsn, &network_rsnxe, wpa.WPA_AKM_PSK | wpa.WPA_AKM_SAE, &own, own.len);
    try testing.expectEqual(@as(u32, rsn_length + 3), own_length);

    // SAE takes the passphrase and the name, not a key: without them, no
    // handshake.
    var tags = [_]utility.TagItem{
        .{ .tag = wpa.WPAH_Authenticator, .data = @intFromPtr(&authenticator) },
        .{ .tag = wpa.WPAH_Supplicant, .data = @intFromPtr(&supplicant) },
        .{ .tag = wpa.WPAH_StationElement, .data = @intFromPtr(&own) },
        .{ .tag = wpa.WPAH_NetworkElement, .data = @intFromPtr(&transition_rsn) },
        .{ .tag = wpa.WPAH_NetworkExtension, .data = @intFromPtr(&network_rsnxe) },
        .{ .tag = wpa.WPAH_Hook, .data = @intFromPtr(&hook) },
        .{ .tag = wpa.WPAH_SsidLength, .data = ssid.len },
        .{},
        .{},
        .{},
    };
    try testing.expect(rig.wb.CreateHandshake(&tags) == null);
    tags[7] = .{ .tag = wpa.WPAH_Password, .data = @intFromPtr("correct horse") };
    try testing.expect(rig.wb.CreateHandshake(&tags) == null);
    tags[8] = .{ .tag = wpa.WPAH_Ssid, .data = @intFromPtr(ssid.ptr) };
    const handshake = rig.wb.CreateHandshake(&tags) orelse return error.NoHandshake;
    defer rig.wb.DeleteHandshake(handshake);

    // The access point's machine, the same password, hash to element.
    var ap: sae.Sae = .{};
    try testing.expect(ap.prepare(cb, "correct horse", "", ssid, &authenticator, &supplicant, true));
    var ap_commit: [sae.frame_max]u8 = undefined;
    const ap_commit_length = ap.frame_len;
    @memcpy(ap_commit[0..ap_commit_length], ap.frame[0..ap_commit_length]);

    // The station's commit, H2E's status, and the same again when asked.
    try testing.expect(rig.wb.StartAuthentication(handshake));
    try testing.expectEqual(wpa.WPAHM_AUTHENTICATE, heard.kind);
    try testing.expectEqualSlices(u8, &.{ 3, 0, 1, 0, 126, 0, 19, 0 }, heard.frame[0..8]);
    var commit: [sae.frame_max]u8 = undefined;
    const commit_length = heard.length;
    @memcpy(commit[0..commit_length], heard.frame[0..commit_length]);
    try testing.expect(rig.wb.StartAuthentication(handshake));
    try testing.expectEqualSlices(u8, commit[0..commit_length], heard.frame[0..heard.length]);

    // The access point takes the commit; the station takes the access
    // point's and sends its confirm.
    try testing.expectEqual(sae.Outcome.send, ap.received(cb, commit[0..commit_length]));
    rig.wb.AuthenticationFrame(handshake, &ap_commit, @intCast(ap_commit_length));
    try testing.expectEqual(wpa.WPAHM_AUTHENTICATE, heard.kind);
    try testing.expectEqualSlices(u8, &.{ 3, 0, 2, 0, 0, 0, 1, 0 }, heard.frame[0..8]);
    try testing.expectEqual(sae.Outcome.accepted, ap.received(cb, heard.frame[0..heard.length]));
    // The access point's confirm: through.
    rig.wb.AuthenticationFrame(handshake, &ap.frame, @intCast(ap.frame_len));
    try testing.expectEqual(wpa.WPAHM_AUTHENTICATED, heard.kind);
    try testing.expect(!rig.wb.StartAuthentication(handshake));
    try testing.expectEqual(wpa.WPAHS_WAITING, rig.wb.HandshakeStatus(handshake));

    // Message 1, key descriptor version 0: message 2 carries the
    // station's elements, the extension element too, under AES-CMAC with
    // the KCK of a PTK from the access point's PMK.
    var message1: [99]u8 = @splat(0);
    message1[0] = 2;
    message1[1] = 3;
    message1[3] = 95;
    message1[4] = 2;
    message1[6] = 0x88;
    message1[16] = 1;
    @memset(message1[17..49], 0xA1);
    rig.wb.HandshakeFrame(handshake, &message1, message1.len);
    try testing.expectEqual(wpa.WPAHM_SEND, heard.kind);
    try testing.expectEqual(@as(usize, 14 + 99 + own_length), heard.length);
    const message2 = heard.frame[14..heard.length];
    try testing.expectEqualSlices(u8, &.{ 0x01, 0x08 }, message2[5..7]);
    try testing.expectEqualSlices(u8, own[0..own_length], message2[99..]);
    var ptk: keys.Ptk = undefined;
    try testing.expect(keys.pairwiseTransientSha256(cb, &ap.pmk, &authenticator, &supplicant, message1[17..49], message2[17..49], &ptk));
    var copy: [256]u8 = @splat(0);
    @memcpy(copy[0..message2.len], message2);
    @memset(copy[81..97], 0);
    var mic: [16]u8 = undefined;
    std.crypto.auth.cmac.CmacAes128.create(&mic, copy[0..message2.len], &ptk.kck);
    try testing.expectEqualSlices(u8, &mic, message2[81..97]);
}

test "SAE given up: the access point's refusal leaves with its status; a handshake of the pre-shared key has no exchange" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    var heard: Heard = .{};
    var hook: utility.Hook = .{ .entry = &hookEntry, .data = &heard };
    const authenticator = [6]u8{ 0x00, 0x11, 0x22, 0x33, 0x44, 0x55 };
    const supplicant = [6]u8{ 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB };
    var own: [wpa.WPA_ELEMENT_MAX]u8 = undefined;
    _ = rig.wb.StationElement(&transition_rsn, null, wpa.WPA_AKM_SAE, &own, own.len);
    const ssid = "Hortensienweg";
    const tags = [_]utility.TagItem{
        .{ .tag = wpa.WPAH_Authenticator, .data = @intFromPtr(&authenticator) },
        .{ .tag = wpa.WPAH_Supplicant, .data = @intFromPtr(&supplicant) },
        .{ .tag = wpa.WPAH_StationElement, .data = @intFromPtr(&own) },
        .{ .tag = wpa.WPAH_NetworkElement, .data = @intFromPtr(&transition_rsn) },
        .{ .tag = wpa.WPAH_Hook, .data = @intFromPtr(&hook) },
        .{ .tag = wpa.WPAH_Password, .data = @intFromPtr("correct horse") },
        .{ .tag = wpa.WPAH_Ssid, .data = @intFromPtr(ssid.ptr) },
        .{ .tag = wpa.WPAH_SsidLength, .data = ssid.len },
        .{},
    };
    const handshake = rig.wb.CreateHandshake(&tags) orelse return error.NoHandshake;
    try testing.expect(rig.wb.StartAuthentication(handshake));
    // Hunting and pecking's commit: status 0.
    try testing.expectEqualSlices(u8, &.{ 3, 0, 1, 0, 0, 0, 19, 0 }, heard.frame[0..8]);
    const refusal = [_]u8{ 3, 0, 1, 0, 77, 0, 19, 0 };
    rig.wb.AuthenticationFrame(handshake, &refusal, refusal.len);
    try testing.expectEqual(wpa.WPAHM_LEAVE, heard.kind);
    try testing.expectEqual(@as(u32, 77), heard.reason);
    try testing.expect(!rig.wb.StartAuthentication(handshake));
    rig.wb.DeleteHandshake(handshake);

    // The pre-shared key: nothing to start, frames ignored.
    var key: [wpa.WPA_KEY_BYTES]u8 = @splat(0x42);
    _ = rig.wb.StationElement(&network_rsn, null, wpa.WPA_AKM_PSK, &own, own.len);
    const psk_tags = [_]utility.TagItem{
        .{ .tag = wpa.WPAH_Key, .data = @intFromPtr(&key) },
        .{ .tag = wpa.WPAH_Authenticator, .data = @intFromPtr(&authenticator) },
        .{ .tag = wpa.WPAH_Supplicant, .data = @intFromPtr(&supplicant) },
        .{ .tag = wpa.WPAH_StationElement, .data = @intFromPtr(&own) },
        .{ .tag = wpa.WPAH_NetworkElement, .data = @intFromPtr(&network_rsn) },
        .{ .tag = wpa.WPAH_Hook, .data = @intFromPtr(&hook) },
        .{},
    };
    const psk = rig.wb.CreateHandshake(&psk_tags) orelse return error.NoHandshake;
    const calls = heard.calls;
    try testing.expect(!rig.wb.StartAuthentication(psk));
    rig.wb.AuthenticationFrame(psk, &refusal, refusal.len);
    try testing.expectEqual(calls, heard.calls);
    rig.wb.DeleteHandshake(psk);
}

/// An OWE access point's RSN element: CCMP for both, OWE, protected
/// management frames required.
const owe_rsn = [_]u8{
    0x30, 0x14, 0x01, 0x00, 0x00, 0x0F, 0xAC, 0x04,
    0x01, 0x00, 0x00, 0x0F, 0xAC, 0x04, 0x01, 0x00,
    0x00, 0x0F, 0xAC, 0x12, 0xC0, 0x00,
};

test "an OWE join: the station's key in the association, the access point's taken, message 2 under the PMK both made" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb: *CryptoBase = @ptrCast(rig.sys.OpenLibrary(crypto.CRYPTONAME, 1) orelse return error.NoCrypto);
    defer rig.sys.CloseLibrary(cb.lib());
    var heard: Heard = .{};
    var hook: utility.Hook = .{ .entry = &hookEntry, .data = &heard };
    const authenticator = [6]u8{ 0x00, 0x11, 0x22, 0x33, 0x44, 0x55 };
    const supplicant = [6]u8{ 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB };

    // A driver without OWE is refused; one with it gets OWE's suite,
    // protection required back.
    var own: [wpa.WPA_ELEMENT_MAX]u8 = undefined;
    const psk_sae = wpa.WPA_AKM_PSK | wpa.WPA_AKM_SAE;
    try testing.expectEqual(@as(u32, 0), rig.wb.StationElement(&owe_rsn, null, psk_sae, &own, own.len));
    const own_length = rig.wb.StationElement(&owe_rsn, null, psk_sae | wpa.WPA_AKM_OWE, &own, own.len);
    try testing.expectEqual(@as(u32, rsn_length), own_length);
    var security: wpa.Security = .{};
    try testing.expect(rig.wb.ParseSecurity(&own, &security));
    try testing.expectEqual(wpa.WPA_AKM_OWE, security.managements);
    try testing.expectEqual(@as(u32, 0x00C0), security.capabilities);

    // No key, no passphrase: OWE makes its own.
    const tags = [_]utility.TagItem{
        .{ .tag = wpa.WPAH_Authenticator, .data = @intFromPtr(&authenticator) },
        .{ .tag = wpa.WPAH_Supplicant, .data = @intFromPtr(&supplicant) },
        .{ .tag = wpa.WPAH_StationElement, .data = @intFromPtr(&own) },
        .{ .tag = wpa.WPAH_NetworkElement, .data = @intFromPtr(&owe_rsn) },
        .{ .tag = wpa.WPAH_Hook, .data = @intFromPtr(&hook) },
        .{},
    };
    const handshake = rig.wb.CreateHandshake(&tags) orelse return error.NoHandshake;
    defer rig.wb.DeleteHandshake(handshake);
    try testing.expect(!rig.wb.StartAuthentication(handshake));

    // The station's Diffie-Hellman parameter element, the same when asked
    // again; none into a buffer too short.
    var element: [wpa.WPA_ASSOCIATION_MAX]u8 = undefined;
    try testing.expectEqual(@as(u32, 37), rig.wb.AssociationElements(handshake, &element, element.len));
    try testing.expectEqualSlices(u8, &.{ 255, 35, 32, 19, 0 }, element[0..5]);
    var again: [wpa.WPA_ASSOCIATION_MAX]u8 = undefined;
    _ = rig.wb.AssociationElements(handshake, &again, again.len);
    try testing.expectEqualSlices(u8, &element, &again);
    try testing.expectEqual(@as(u32, 0), rig.wb.AssociationElements(handshake, &again, 36));

    // Message 1, key descriptor version 0, before the response: dropped.
    var message1: [99]u8 = @splat(0);
    message1[0] = 2;
    message1[1] = 3;
    message1[3] = 95;
    message1[4] = 2;
    message1[6] = 0x88;
    message1[16] = 1;
    @memset(message1[17..49], 0xA1);
    rig.wb.HandshakeFrame(handshake, &message1, message1.len);
    try testing.expectEqual(@as(u32, 0), heard.calls);

    // A response without the access point's key gives none; one with it,
    // made with std, does.
    const rates = [_]u8{ 1, 2, 0x82, 0x84 };
    try testing.expect(!rig.wb.AssociationResponse(handshake, &rates, rates.len));
    var ap_secret: [32]u8 = @splat(0x5A);
    ap_secret[0] = 0x3C;
    const P256 = std.crypto.ecc.P256;
    const ap_x = (try P256.basePoint.mul(ap_secret, .big)).affineCoordinates().x.toBytes(.big);
    const response = rates ++ [_]u8{ 255, 35, 32, 19, 0 } ++ ap_x;
    try testing.expect(rig.wb.AssociationResponse(handshake, &response, response.len));
    try testing.expect(rig.wb.AssociationResponse(handshake, &response, response.len));

    // The PMK as the access point makes it: the station's X with either
    // Y gives the same secret.
    const station_x = element[5..37].*;
    const station_point = try P256.fromSec1(&([_]u8{2} ++ station_x));
    const secret = (try station_point.mul(ap_secret, .big)).affineCoordinates().x.toBytes(.big);
    const HkdfSha256 = std.crypto.kdf.hkdf.HkdfSha256;
    var pmk: [32]u8 = undefined;
    HkdfSha256.expand(&pmk, "OWE Key Generation", HkdfSha256.extract(&(station_x ++ ap_x ++ [2]u8{ 19, 0 }), &secret));

    // Message 1 now: message 2 carries the station's element under
    // HMAC-SHA-256's first 16 bytes, with the KCK of a PTK from that PMK.
    rig.wb.HandshakeFrame(handshake, &message1, message1.len);
    try testing.expectEqual(wpa.WPAHM_SEND, heard.kind);
    try testing.expectEqual(@as(usize, 14 + 99 + own_length), heard.length);
    const message2 = heard.frame[14..heard.length];
    try testing.expectEqualSlices(u8, &.{ 0x01, 0x08 }, message2[5..7]);
    try testing.expectEqualSlices(u8, own[0..own_length], message2[99..]);
    var ptk: keys.Ptk = undefined;
    try testing.expect(keys.pairwiseTransientSha256(cb, &pmk, &authenticator, &supplicant, message1[17..49], message2[17..49], &ptk));
    var copy: [256]u8 = @splat(0);
    @memcpy(copy[0..message2.len], message2);
    @memset(copy[81..97], 0);
    var mic: [32]u8 = undefined;
    std.crypto.auth.hmac.sha2.HmacSha256.create(&mic, copy[0..message2.len], &ptk.kck);
    try testing.expectEqualSlices(u8, mic[0..16], message2[81..97]);
}
