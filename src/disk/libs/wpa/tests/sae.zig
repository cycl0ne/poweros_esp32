// SPDX-License-Identifier: MIT
//! Host tests of SAE's machine (handshake/sae.zig) on crypto.library made
//! from its ROM tag: 802.11's Annex J.10 vectors - hash to element's
//! password element and commit, hunting and pecking's commit and the
//! keys it leads to - then two machines meeting by either method, with
//! and without a password identifier, a wrong password, a token asked
//! for, a confirm lost, and what a commit or confirm is refused for.

const std = @import("std");
const sdk = @import("sdk");
const crypto = sdk.crypto;
const ExecBase = sdk.interface.exec.ExecBase;
const CryptoBase = sdk.interface.crypto.CryptoBase;
const crypto_init = @import("../../crypto/crypto_init.zig");
const sae = @import("../handshake/sae.zig");
const kexec = @import("host_rom").exec;

const testing = std.testing;
const Sae = sae.Sae;
const HmacSha256 = std.crypto.auth.hmac.sha2.HmacSha256;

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

fn hex(comptime text: []const u8) [text.len / 2]u8 {
    @setEvalBranchQuota(100_000);
    var out: [text.len / 2]u8 = undefined;
    _ = std.fmt.hexToBytes(&out, text) catch unreachable;
    return out;
}

const password = "mekmitasdigoat";
const station_a = hex("4d3f2fffe387");
const station_b = hex("a5d8aa958e3c");

/// The start of a commit's body: algorithm 3, sequence 1, `status`,
/// group 19.
fn commitHead(status: u16) [8]u8 {
    return .{ 3, 0, 1, 0, @truncate(status), @truncate(status >> 8), 19, 0 };
}

/// A confirm's body as a peer makes it: algorithm 3, sequence 2, success,
/// the counter, and HMAC-SHA-256 under the KCK over the counter, the
/// sender's commit and the receiver's.
fn confirmBody(kck: *const [32]u8, counter: u16, sender: []const u8, receiver: []const u8) [6 + 2 + 32]u8 {
    var body: [40]u8 = undefined;
    body[0..6].* = .{ 3, 0, 2, 0, 0, 0 };
    body[6..8].* = .{ @truncate(counter), @truncate(counter >> 8) };
    var mac = HmacSha256.init(kck);
    mac.update(body[6..8]);
    mac.update(sender);
    mac.update(receiver);
    mac.final(body[8..40]);
    return body;
}

test "802.11 Annex J.10: hunting and pecking's commit, its keys, and its confirm, by the machine" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const rand = hex("992465fd3daa3c60aa6565b7f62a2a7f2e12dd12f198faf4fbed89d7ff1ace94");
    const mask = hex("9507a90f777a044d6a0830b91ea3d5dd70bece44e1acffb86983b5e1bf9fb322");
    const commit = hex("2e2c0f0db52440ad146d967114ce005ce1eab0aa2c2e5c2871b774f6c2575c65" ++
        "d5ad9e00829707aa36ba8b859738fc961d08243505f47c035376d7ac4bc8d7b9" ++
        "5083bf43827d0fc31ed778dd3671fd21a46d1091d64b6f9a1e1272621325dbe1");
    const peer = hex("591b96f3397fb945100848e7b550543b6720d88337ee93fc49fd6df7e08b5223" ++
        "e71b9bb048d3873f20556953a96c91536fd8ee6ca9b4a68a148b056a909be03e" ++
        "83ae208f60f8ef5537858074db06687032399862999b511e0a1552a5fea317c2");
    const kck = hex("1e733f6d9bd53256287304338831b09a39406d121017073a5c30db36f36cb81a");

    var station: Sae = .{};
    try testing.expect(station.prepareWith(cb, password, "", "", &station_a, &station_b, false, &rand, &mask));
    try testing.expectEqual(sae.State.committed, station.state);
    try testing.expectEqualSlices(u8, &(commitHead(0) ++ commit), station.frame[0..station.frame_len]);

    // The access point's commit: the confirm goes out, and the keys are
    // 802.11's.
    const answer = commitHead(0) ++ peer;
    try testing.expectEqual(sae.Outcome.send, station.received(cb, &answer));
    try testing.expectEqual(sae.State.confirmed, station.state);
    try testing.expectEqualSlices(u8, &kck, &station.kck);
    try testing.expectEqualSlices(u8, &hex("4e4dfab1a2dd8ac1a91790f953faaa452ae5c6873ab75b63605ba663f8a7fe59"), &station.pmk);
    try testing.expectEqualSlices(u8, &hex("8747a600eea3f9f22475df58ca1e5498"), &station.pmkid);
    try testing.expectEqualSlices(u8, &confirmBody(&kck, 1, &commit, &peer), station.frame[0..station.frame_len]);

    // The access point's confirm, made over its commit then the
    // station's: accepted. One under another counter checks too; one
    // with a bit wrong is dropped.
    var wrong = confirmBody(&kck, 1, &peer, &commit);
    wrong[39] ^= 1;
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &wrong));
    try testing.expectEqual(sae.State.confirmed, station.state);
    try testing.expectEqual(sae.Outcome.accepted, station.received(cb, &confirmBody(&kck, 7, &peer, &commit)));
    try testing.expectEqual(sae.State.accepted, station.state);
    // Through: nothing more is taken.
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &answer));
    station.clear();
    try testing.expectEqualSlices(u8, &@as([32]u8, @splat(0)), &station.pmk);
}

test "802.11 Annex J.10: hash to element's password element, and its commit with the password identifier" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const rand = hex("992465fd3daa3c60aa6565b7f62a2a7f2e12dd12f198faf4fbed89d7ff1ace94");
    const mask = hex("9507a90f777a044d6a0830b91ea3d5dd70bece44e1acffb86983b5e1bf9fb322");
    var station: Sae = .{};
    try testing.expect(station.prepareWith(cb, password, "psk4internet", "byteme", &hex("00095b66ec1e"), &hex("000b6bd90246"), true, &rand, &mask));
    try testing.expectEqualSlices(u8, &hex("04" ++
        "c93049b9e64000f848201649e999f2b5c22dea69b5632c9df4d633b8aa1f6c1e" ++
        "73634e94b53d82e7383a8d258199d9dc1a5ee8269d060382ccbf33e614ff59a0"), &station.pwe);
    // Status 126, the scalar and element, then the identifier in its
    // extension element (255, length, 33).
    const frame = station.frame[0..station.frame_len];
    try testing.expectEqualSlices(u8, &commitHead(126), frame[0..8]);
    try testing.expectEqual(@as(usize, 8 + 32 + 64 + 3 + 12), frame.len);
    try testing.expectEqualSlices(u8, &([_]u8{ 255, 13, 33 } ++ "psk4internet".*), frame[104..]);
    // The station's PWE is the same whichever address is its own.
    var other: Sae = .{};
    try testing.expect(other.prepareWith(cb, password, "psk4internet", "byteme", &hex("000b6bd90246"), &hex("00095b66ec1e"), true, &rand, &mask));
    try testing.expectEqualSlices(u8, &station.pwe, &other.pwe);
    // An identifier past 32 bytes is refused.
    try testing.expect(!other.prepare(cb, password, "x" ** 33, "byteme", &station_a, &station_b, true));
}

/// Two machines through a whole exchange: their commits crossed, then
/// their confirms. Answers whether both took the other's confirm.
fn meet(cb: *CryptoBase, a: *Sae, b: *Sae) !bool {
    var a_commit: [sae.frame_max]u8 = undefined;
    var b_commit: [sae.frame_max]u8 = undefined;
    const a_length = a.frame_len;
    const b_length = b.frame_len;
    @memcpy(a_commit[0..a_length], a.frame[0..a_length]);
    @memcpy(b_commit[0..b_length], b.frame[0..b_length]);
    try testing.expectEqual(sae.Outcome.send, a.received(cb, b_commit[0..b_length]));
    try testing.expectEqual(sae.Outcome.send, b.received(cb, a_commit[0..a_length]));
    var a_confirm: [sae.frame_max]u8 = undefined;
    const a_confirm_length = a.frame_len;
    @memcpy(a_confirm[0..a_confirm_length], a.frame[0..a_confirm_length]);
    const a_took = a.received(cb, b.frame[0..b.frame_len]) == .accepted;
    const b_took = b.received(cb, a_confirm[0..a_confirm_length]) == .accepted;
    return a_took and b_took;
}

test "two stations meet by either method: the same PMK, and none with another password" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    for ([_]bool{ false, true }) |h2e| {
        for ([_][]const u8{ "", "kitchen" }) |identifier| {
            var a: Sae = .{};
            var b: Sae = .{};
            try testing.expect(a.prepare(cb, "correct horse", identifier, "Hortensienweg", &station_a, &station_b, h2e));
            try testing.expect(b.prepare(cb, "correct horse", identifier, "Hortensienweg", &station_b, &station_a, h2e));
            try testing.expectEqualSlices(u8, &a.pwe, &b.pwe);
            try testing.expect(try meet(cb, &a, &b));
            try testing.expectEqualSlices(u8, &a.pmk, &b.pmk);
            try testing.expectEqualSlices(u8, &a.pmkid, &b.pmkid);
            try testing.expect(!std.mem.allEqual(u8, &a.pmk, 0));
        }
        // Another password: the confirms do not check, and the exchange
        // stays where it was.
        var a: Sae = .{};
        var b: Sae = .{};
        try testing.expect(a.prepare(cb, "correct horse", "", "Hortensienweg", &station_a, &station_b, h2e));
        try testing.expect(b.prepare(cb, "battery staple", "", "Hortensienweg", &station_b, &station_a, h2e));
        try testing.expect(!try meet(cb, &a, &b));
        try testing.expectEqual(sae.State.confirmed, a.state);
        try testing.expectEqual(sae.State.confirmed, b.state);
    }
}

test "a token asked for: the commit again with it, in place or in its container" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const token = hex("00112233445566778899aabbccddeeff");

    // Hunting and pecking: the token straight after the group.
    var station: Sae = .{};
    try testing.expect(station.prepare(cb, password, "", "", &station_a, &station_b, false));
    var before: [sae.frame_max]u8 = undefined;
    const before_length = station.frame_len;
    @memcpy(before[0..before_length], station.frame[0..before_length]);
    try testing.expectEqual(sae.Outcome.send, station.received(cb, &(commitHead(76) ++ token)));
    try testing.expectEqual(before_length + token.len, station.frame_len);
    try testing.expectEqualSlices(u8, before[0..8], station.frame[0..8]);
    try testing.expectEqualSlices(u8, &token, station.frame[8..24]);
    try testing.expectEqualSlices(u8, before[8..before_length], station.frame[24..station.frame_len]);
    try testing.expectEqual(sae.State.committed, station.state);

    // Hash to element: the token in its container element at the end,
    // and a bare token refused.
    try testing.expect(station.prepare(cb, password, "", "byteme", &station_a, &station_b, true));
    const plain_length = station.frame_len;
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &(commitHead(76) ++ token)));
    try testing.expectEqual(sae.Outcome.send, station.received(cb, &(commitHead(76) ++ [_]u8{ 255, 17, 93 } ++ token)));
    try testing.expectEqual(plain_length + 3 + token.len, station.frame_len);
    try testing.expectEqualSlices(u8, &([_]u8{ 255, 17, 93 } ++ token), station.frame[plain_length..station.frame_len]);
    // A token too long to keep is dropped.
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &(commitHead(76) ++ [_]u8{ 255, 66, 93 } ++ [_]u8{0xAB} ** 65)));
}

test "a confirm lost: the access point's commit again brings the confirm again, its counter one up" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    var a: Sae = .{};
    var b: Sae = .{};
    try testing.expect(a.prepare(cb, password, "", "", &station_a, &station_b, false));
    try testing.expect(b.prepare(cb, password, "", "", &station_b, &station_a, false));
    var b_commit: [sae.frame_max]u8 = undefined;
    const b_length = b.frame_len;
    @memcpy(b_commit[0..b_length], b.frame[0..b_length]);
    try testing.expectEqual(sae.Outcome.send, a.received(cb, b_commit[0..b_length]));
    try testing.expectEqualSlices(u8, &.{ 1, 0 }, a.frame[6..8]);
    try testing.expectEqual(sae.Outcome.send, a.received(cb, b_commit[0..b_length]));
    try testing.expectEqualSlices(u8, &.{ 2, 0 }, a.frame[6..8]);
    // StartAuthentication's resend does the same.
    a.again(cb);
    try testing.expectEqualSlices(u8, &.{ 3, 0 }, a.frame[6..8]);
    // The confirm still checks for the access point.
    try testing.expectEqual(sae.Outcome.send, b.received(cb, &(commitHead(0) ++ a.scalar ++ a.element[1..].*)));
    try testing.expectEqual(sae.Outcome.accepted, b.received(cb, a.frame[0..a.frame_len]));
}

test "what a commit or a confirm is refused for" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const order = hex("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551");
    var b: Sae = .{};
    try testing.expect(b.prepare(cb, password, "", "", &station_b, &station_a, false));
    const scalar = b.scalar;
    const element = b.element[1..].*;

    var station: Sae = .{};
    try testing.expect(station.prepare(cb, password, "", "", &station_a, &station_b, false));
    // A group the access point does not take, as its status or its
    // commit's group.
    try testing.expectEqual(sae.Outcome{ .failed = 77 }, station.received(cb, &(commitHead(77) ++ [_]u8{ 19, 0 })));
    var other_group = commitHead(0) ++ scalar ++ element;
    other_group[6] = 20;
    try testing.expectEqual(sae.Outcome{ .failed = 77 }, station.received(cb, &other_group));
    // Hash to element's status for a hunting-and-pecking exchange.
    try testing.expectEqual(sae.Outcome{ .failed = 1 }, station.received(cb, &(commitHead(126) ++ scalar ++ element)));
    // Scalars 0, 1 and the order; an element off the curve; the
    // station's own commit sent back.
    var small: [32]u8 = @splat(0);
    try testing.expectEqual(sae.Outcome{ .failed = 1 }, station.received(cb, &(commitHead(0) ++ small ++ element)));
    small[31] = 1;
    try testing.expectEqual(sae.Outcome{ .failed = 1 }, station.received(cb, &(commitHead(0) ++ small ++ element)));
    try testing.expectEqual(sae.Outcome{ .failed = 1 }, station.received(cb, &(commitHead(0) ++ order ++ element)));
    var off_curve = element;
    off_curve[63] ^= 1;
    try testing.expectEqual(sae.Outcome{ .failed = 1 }, station.received(cb, &(commitHead(0) ++ scalar ++ off_curve)));
    try testing.expectEqual(sae.Outcome{ .failed = 1 }, station.received(cb, station.frame[0..station.frame_len]));
    // Too short, another algorithm, another sequence: dropped.
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &(commitHead(0) ++ scalar)));
    var open_system = commitHead(0) ++ scalar ++ element;
    open_system[0] = 0;
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &open_system));
    var third = commitHead(0) ++ scalar ++ element;
    third[2] = 3;
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &third));
    // A confirm before the commit is dropped; nothing above moved the
    // exchange on.
    try testing.expectEqual(sae.Outcome.none, station.received(cb, &confirmBody(&station.kck, 1, &scalar, &element)));
    try testing.expectEqual(sae.State.committed, station.state);
    try testing.expectEqual(sae.Outcome.send, station.received(cb, &(commitHead(0) ++ scalar ++ element)));
    // A confirm with a status other than success gives up with it.
    try testing.expectEqual(sae.Outcome{ .failed = 15 }, station.received(cb, &[_]u8{ 3, 0, 2, 0, 15, 0 }));
}
