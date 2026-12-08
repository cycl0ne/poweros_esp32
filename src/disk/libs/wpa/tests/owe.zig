// SPDX-License-Identifier: MIT
//! Host tests of OWE's exchange (`handshake/owe.zig`) on crypto.library
//! made on the host, the access point's side worked with std's P-256 and
//! HKDF: the PMK from a secret and both keys as RFC 8110 makes it, the
//! station's Diffie-Hellman parameter element, the access point's key
//! taken among other elements and both sides at the same PMK, and the
//! responses that give no key.

const std = @import("std");
const sdk = @import("sdk");
const crypto = sdk.crypto;
const ExecBase = sdk.interface.exec.ExecBase;
const CryptoBase = sdk.interface.crypto.CryptoBase;
const crypto_init = @import("../../crypto/crypto_init.zig");
const owe = @import("../handshake/owe.zig");
const kexec = @import("host_rom").exec;

const testing = std.testing;
const P256 = std.crypto.ecc.P256;
const HkdfSha256 = std.crypto.kdf.hkdf.HkdfSha256;

const Rig = struct {
    sys: *ExecBase,
    library: *sdk.exec.Library,
    cb: *CryptoBase,

    fn init() !Rig {
        try kexec.setUp();
        const sys = kexec.SysBase.iface();
        const made = kexec.InitResident(kexec.SysBase, &crypto_init.crypto_library_tag, null) orelse return error.NoLibrary;
        const library: *sdk.exec.Library = @ptrCast(@alignCast(made));
        const opened = sys.OpenLibrary(crypto.CRYPTONAME, 1) orelse return error.NoBase;
        return .{ .sys = sys, .library = library, .cb = @ptrCast(opened) };
    }

    fn deinit(rig: *Rig) !void {
        rig.sys.CloseLibrary(rig.cb.lib());
        _ = rig.sys.RemLibrary(rig.library);
        try kexec.expectNoLeaks();
        kexec.deinit();
    }
};

/// The PMK as the access point makes it, with std: HKDF-Extract over the
/// secret, the salt the station's X, the access point's and the group,
/// then HKDF-Expand over "OWE Key Generation".
fn referencePmk(own: *const [32]u8, peer: *const [32]u8, secret: *const [32]u8) [32]u8 {
    const salt = own.* ++ peer.* ++ [2]u8{ 19, 0 };
    const prk = HkdfSha256.extract(&salt, secret);
    var pmk: [32]u8 = undefined;
    HkdfSha256.expand(&pmk, "OWE Key Generation", prk);
    return pmk;
}

/// An access point's key pair on P-256, from a fixed secret, with std.
const Ap = struct {
    secret: [32]u8,
    x: [32]u8,

    fn init(fill: u8) !Ap {
        var secret: [32]u8 = @splat(fill);
        secret[0] = 0x3C; // below the order
        const point = try P256.basePoint.mul(secret, .big);
        return .{ .secret = secret, .x = point.affineCoordinates().x.toBytes(.big) };
    }

    /// The secret it shares with the station whose point is `public`
    /// (0x04, X, Y).
    fn shared(ap: *const Ap, public: *const [65]u8) ![32]u8 {
        const station = try P256.fromSec1(public);
        const point = try station.mul(ap.secret, .big);
        return point.affineCoordinates().x.toBytes(.big);
    }

    /// Its Diffie-Hellman parameter element.
    fn element(ap: *const Ap) [37]u8 {
        return [_]u8{ 255, 35, 32, 19, 0 } ++ ap.x;
    }
};

/// Supported rates, and an HE capabilities element's start: what comes
/// before the Diffie-Hellman parameter element in a response.
const other_elements = [_]u8{ 1, 2, 0x82, 0x84, 255, 2, 35, 0 };

test "OWE's PMK: HKDF on SHA-256 over the secret, the salt both X and the group" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const own: [32]u8 = @splat(0x11);
    const peer: [32]u8 = @splat(0x22);
    const secret: [32]u8 = @splat(0x33);
    var pmk: [32]u8 = undefined;
    try testing.expect(owe.pairwiseMaster(rig.cb, &own, &peer, &secret, &pmk));
    try testing.expectEqualSlices(u8, &referencePmk(&own, &peer, &secret), &pmk);
}

test "OWE's exchange: the station's element, the access point's key taken, both sides at one PMK" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    var station: owe.Owe = .{};
    try testing.expect(station.prepare(rig.cb));
    var element: [owe.element_bytes]u8 = undefined;
    try testing.expectEqual(@as(usize, 37), station.element(&element));
    try testing.expectEqualSlices(u8, &.{ 255, 35, 32, 19, 0 }, element[0..5]);
    try testing.expectEqualSlices(u8, station.public[1..33], element[5..]);
    try testing.expectEqual(@as(usize, 0), station.element(element[0..36]));

    const ap = try Ap.init(0x5A);
    const response = other_elements ++ ap.element();
    var pmk: [32]u8 = undefined;
    try testing.expect(station.received(rig.cb, &response, &pmk));
    try testing.expect(station.through);
    const secret = try ap.shared(&station.public);
    try testing.expectEqualSlices(u8, &referencePmk(station.own(), &ap.x, &secret), &pmk);
    // The private key is forgotten; the element stays the same.
    try testing.expectEqualSlices(u8, &([_]u8{0} ** 32), &station.private);
    var again: [owe.element_bytes]u8 = undefined;
    _ = station.element(&again);
    try testing.expectEqualSlices(u8, &element, &again);
}

test "OWE's exchange refused: no element, another group, a cut one, an X with no point" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    var station: owe.Owe = .{};
    try testing.expect(station.prepare(rig.cb));
    const ap = try Ap.init(0x5A);
    var pmk: [32]u8 = undefined;
    try testing.expect(!station.received(rig.cb, &other_elements, &pmk));
    var other_group = ap.element();
    other_group[3] = 20;
    try testing.expect(!station.received(rig.cb, &other_group, &pmk));
    const whole = ap.element();
    try testing.expect(!station.received(rig.cb, whole[0..36], &pmk));
    var short = ap.element();
    short[1] = 34;
    try testing.expect(!station.received(rig.cb, short[0..36], &pmk));
    // The first X from 1 up that no point on P-256 has.
    var x: [32]u8 = @splat(0);
    while (true) : (x[31] += 1) {
        if (P256.fromSec1(&([_]u8{2} ++ x))) |_| {} else |_| break;
    }
    const off_curve = [_]u8{ 255, 35, 32, 19, 0 } ++ x;
    try testing.expect(!station.received(rig.cb, &off_curve, &pmk));
    try testing.expect(!station.through);
}
