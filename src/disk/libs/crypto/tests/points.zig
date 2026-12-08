// SPDX-License-Identifier: MIT
//! Host tests of crypto.library 2.14's calls, through its jump table: the
//! P-curves' points against std, the SWU map against RFC 9380's vectors,
//! the scalars against big integers, AES-CMAC against RFC 4493 and std,
//! and all of them together against 802.11's SAE vectors (Annex J.10):
//! the hash-to-element password element, and a hunting-and-pecking
//! commit with the keys it leads to.

const std = @import("std");
const sdk = @import("sdk");
const crypto = sdk.crypto;
const Bytes = crypto.Bytes;
const ExecBase = sdk.interface.exec.ExecBase;
const CryptoBase = sdk.interface.crypto.CryptoBase;
const crypto_init = @import("../crypto_init.zig");
const kexec = @import("host_rom").exec;

const testing = std.testing;
const OK = crypto.CRYPTOERR_OK;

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

/// A curve under test: its CURVE_*, std's curve, and its order.
fn Under(comptime curve: u32) type {
    return struct {
        const id = curve;
        const Std = if (curve == crypto.CURVE_P256) std.crypto.ecc.P256 else std.crypto.ecc.P384;
        const bytes = crypto.privateLength(curve);
        const point = crypto.publicLength(curve);
        const order: u1024 = if (curve == crypto.CURVE_P256)
            0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551
        else
            0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC7634D81F4372DDF581A0DB248B0A77AECEC196ACCC52973;
    };
}

fn numberOf(bytes: []const u8) u1024 {
    var value: u1024 = 0;
    for (bytes) |byte| value = value << 8 | byte;
    return value;
}

fn bytesOf(comptime length: usize, value: u1024) [length]u8 {
    var out: [length]u8 = undefined;
    var left = value;
    var index: usize = length;
    while (index > 0) {
        index -= 1;
        out[index] = @truncate(left);
        left >>= 8;
    }
    return out;
}

// --- points -------------------------------------------------------------------

fn points(cb: *CryptoBase, comptime C: type, seed: u64) !void {
    var random = std.Random.DefaultPrng.init(seed);
    for (0..8) |_| {
        var k: [C.bytes]u8 = undefined;
        var j: [C.bytes]u8 = undefined;
        random.random().bytes(&k);
        random.random().bytes(&j);
        k[0] &= 0x7F;
        j[0] &= 0x7F;
        const p = try C.Std.basePoint.mul(k, .big);
        const q = try C.Std.basePoint.mul(j, .big);
        const p_bytes = p.toUncompressedSec1();
        const q_bytes = q.toUncompressedSec1();
        var out: [C.point]u8 = undefined;

        // The generator, and a point given, times a scalar.
        try testing.expectEqual(OK, cb.MultiplyPoint(C.id, &k, null, &out));
        try testing.expectEqualSlices(u8, &p_bytes, &out);
        try testing.expectEqual(OK, cb.MultiplyPoint(C.id, &j, &p_bytes, &out));
        try testing.expectEqualSlices(u8, &(try p.mul(j, .big)).toUncompressedSec1(), &out);
        // In place.
        out = p_bytes;
        try testing.expectEqual(OK, cb.MultiplyPoint(C.id, &j, &out, &out));
        try testing.expectEqualSlices(u8, &(try p.mul(j, .big)).toUncompressedSec1(), &out);

        // Sums, a point with itself, and the inverse.
        try testing.expectEqual(OK, cb.AddPoints(C.id, &p_bytes, &q_bytes, &out));
        try testing.expectEqualSlices(u8, &p.add(q).toUncompressedSec1(), &out);
        try testing.expectEqual(OK, cb.AddPoints(C.id, &p_bytes, &p_bytes, &out));
        try testing.expectEqualSlices(u8, &p.dbl().toUncompressedSec1(), &out);
        var negated: [C.point]u8 = undefined;
        try testing.expectEqual(OK, cb.NegatePoint(C.id, &p_bytes, &negated));
        try testing.expectEqualSlices(u8, &p.neg().toUncompressedSec1(), &negated);
        try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.AddPoints(C.id, &p_bytes, &negated, &out));

        // Every form DecodePoint takes gives the same point.
        const compressed = p.toCompressedSec1();
        try testing.expectEqual(OK, cb.DecodePoint(C.id, &Bytes.of(&compressed), &out));
        try testing.expectEqualSlices(u8, &p_bytes, &out);
        try testing.expectEqual(OK, cb.DecodePoint(C.id, &Bytes.of(p_bytes[1..]), &out));
        try testing.expectEqualSlices(u8, &p_bytes, &out);
        try testing.expectEqual(OK, cb.DecodePoint(C.id, &Bytes.of(&p_bytes), &out));
        try testing.expectEqualSlices(u8, &p_bytes, &out);
        // The other parity is the negation.
        var other = compressed;
        other[0] ^= 1;
        try testing.expectEqual(OK, cb.DecodePoint(C.id, &Bytes.of(&other), &out));
        try testing.expectEqualSlices(u8, &negated, &out);

        // A point off the curve is refused by every call, and nothing
        // is written.
        var broken = p_bytes;
        broken[C.point - 1] ^= 1;
        out = @splat(0xAA);
        try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(&broken), &out));
        try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(broken[1..]), &out));
        try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.MultiplyPoint(C.id, &k, &broken, &out));
        try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.AddPoints(C.id, &p_bytes, &broken, &out));
        try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.NegatePoint(C.id, &broken, &out));
        const untouched: [C.point]u8 = @splat(0xAA);
        try testing.expectEqualSlices(u8, &untouched, &out);
    }

    var out: [C.point]u8 = undefined;
    // The order times the generator is infinity.
    try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.MultiplyPoint(C.id, &bytesOf(C.bytes, C.order), null, &out));
    // An X no point has, as std finds it, and an X of the prime or more.
    var x: u32 = 1;
    while (true) : (x += 1) {
        var compressed: [1 + C.bytes]u8 = [_]u8{2} ++ bytesOf(C.bytes, x);
        if (C.Std.fromSec1(&compressed)) |_| {
            try testing.expectEqual(OK, cb.DecodePoint(C.id, &Bytes.of(&compressed), &out));
        } else |_| {
            try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(&compressed), &out));
            compressed[0] = 3;
            try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(&compressed), &out));
            break;
        }
    }
    const too_big = [_]u8{2} ++ [_]u8{0xFF} ** C.bytes;
    try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(&too_big), &out));
    // Lengths and first bytes that are no form.
    const g = C.Std.basePoint.toUncompressedSec1();
    try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(g[0 .. C.point - 1]), &out));
    var wrong_tag = g;
    wrong_tag[0] = 5;
    try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(&wrong_tag), &out));
    try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.DecodePoint(C.id, &Bytes.of(""), &out));
}

test "DecodePoint, MultiplyPoint, AddPoints, NegatePoint on P-256 and P-384: std's points, and what is refused" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    try points(rig.cb, Under(crypto.CURVE_P256), 256);
    try points(rig.cb, Under(crypto.CURVE_P384), 384);
    var out: [crypto.CURVE_PUBLIC_MAX]u8 = undefined;
    const g = std.crypto.ecc.P256.basePoint.toUncompressedSec1();
    try testing.expectEqual(crypto.CRYPTOERR_ALGORITHM, rig.cb.DecodePoint(crypto.CURVE_X25519, &Bytes.of(&g), &out));
    try testing.expectEqual(crypto.CRYPTOERR_ALGORITHM, rig.cb.NegatePoint(crypto.CURVE_ED25519, &g, &out));
}

// --- the SWU map ---------------------------------------------------------------

test "MapToCurve: RFC 9380's u0 and u1 to Q0 and Q1, and Q0 + Q1 the hash's P, on P-256 and P-384" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const Case = struct { curve: u32, u0: []const u8, u1: []const u8, q0: []const u8, q1: []const u8, p: []const u8 };
    const cases = [_]Case{
        .{
            // P256_XMD:SHA-256_SSWU_RO_, msg ""
            .curve = crypto.CURVE_P256,
            .u0 = &hex("ad5342c66a6dd0ff080df1da0ea1c04b96e0330dd89406465eeba11582515009"),
            .u1 = &hex("8c0f1d43204bd6f6ea70ae8013070a1518b43873bcd850aafa0a9e220e2eea5a"),
            .q0 = &hex("04" ++ "ab640a12220d3ff283510ff3f4b1953d09fad35795140b1c5d64f313967934d5" ++ "dccb558863804a881d4fff3455716c836cef230e5209594ddd33d85c565b19b1"),
            .q1 = &hex("04" ++ "51cce63c50d972a6e51c61334f0f4875c9ac1cd2d3238412f84e31da7d980ef5" ++ "b45d1a36d00ad90e5ec7840a60a4de411917fbe7c82c3949a6e699e5a1b66aac"),
            .p = &hex("04" ++ "2c15230b26dbc6fc9a37051158c95b79656e17a1a920b11394ca91c44247d3e4" ++ "8a7a74985cc5c776cdfe4b1f19884970453912e9d31528c060be9ab5c43e8415"),
        },
        .{
            // P256_XMD:SHA-256_SSWU_RO_, msg "abc"
            .curve = crypto.CURVE_P256,
            .u0 = &hex("afe47f2ea2b10465cc26ac403194dfb68b7f5ee865cda61e9f3e07a537220af1"),
            .u1 = &hex("379a27833b0bfe6f7bdca08e1e83c760bf9a338ab335542704edcd69ce9e46e0"),
            .q0 = &hex("04" ++ "5219ad0ddef3cc49b714145e91b2f7de6ce0a7a7dc7406c7726c7e373c58cb48" ++ "7950144e52d30acbec7b624c203b1996c99617d0b61c2442354301b191d93ecf"),
            .q1 = &hex("04" ++ "019b7cb4efcfeaf39f738fe638e31d375ad6837f58a852d032ff60c69ee3875f" ++ "589a62d2b22357fed5449bc38065b760095ebe6aeac84b01156ee4252715446e"),
            .p = &hex("04" ++ "0bb8b87485551aa43ed54f009230450b492fead5f1cc91658775dac4a3388a0f" ++ "5c41b3d0731a27a7b14bc0bf0ccded2d8751f83493404c84a88e71ffd424212e"),
        },
        .{
            // P384_XMD:SHA-384_SSWU_RO_, msg ""
            .curve = crypto.CURVE_P384,
            .u0 = &hex("25c8d7dc1acd4ee617766693f7f8829396065d1b447eedb155871feffd9c6653279ac7e5c46edb7010a0e4ff64c9f3b4"),
            .u1 = &hex("59428be4ed69131df59a0c6a8e188d2d4ece3f1b2a3a02602962b47efa4d7905945b1e2cc80b36aa35c99451073521ac"),
            .q0 = &hex("04" ++ "e4717e29eef38d862bee4902a7d21b44efb58c464e3e1f0d03894d94de310f8ffc6de86786dd3e15a1541b18d4eb2846" ++ "6b95a6e639822312298a47526bb77d9cd7bcf76244c991c8cd70075e2ee6e8b9a135c4a37e3c0768c7ca871c0ceb53d4"),
            .q1 = &hex("04" ++ "509527cfc0750eedc53147e6d5f78596c8a3b7360e0608e2fab0563a1670d58d8ae107c9f04bcf90e89489ace5650efd" ++ "33337b13cb35e173fdea4cb9e8cce915d836ff57803dbbeb7998aa49d17df2ff09b67031773039d09fbd9305a1566bc4"),
            .p = &hex("04" ++ "eb9fe1b4f4e14e7140803c1d99d0a93cd823d2b024040f9c067a8eca1f5a2eeac9ad604973527a356f3fa3aeff0e4d83" ++ "0c21708cff382b7f4643c07b105c2eaec2cead93a917d825601e63c8f21f6abd9abc22c93c2bed6f235954b25048bb1a"),
        },
        .{
            // P384_XMD:SHA-384_SSWU_RO_, msg "abc"
            .curve = crypto.CURVE_P384,
            .u0 = &hex("53350214cb6bef0b51abb791b1c4209a2b4c16a0c67e1ab1401017fad774cd3b3f9a8bcdf7f6229dd8dd5a075cb149a0"),
            .u1 = &hex("c0473083898f63e03f26f14877a2407bd60c75ad491e7d26cbc6cc5ce815654075ec6b6898c7a41d74ceaf720a10c02e"),
            .q0 = &hex("04" ++ "fc853b69437aee9a19d5acf96a4ee4c5e04cf7b53406dfaa2afbdd7ad2351b7f554e4bbc6f5db4177d4d44f933a8f6ee" ++ "7e042547e01834c9043b10f3a8221c4a879cb156f04f72bfccab0c047a304e30f2aa8b2e260d34c4592c0c33dd0c6482"),
            .q1 = &hex("04" ++ "57912293709b3556b43a2dfb137a315d256d573b82ded120ef8c782d607c05d930d958e50cb6dc1cc480b9afc38c45f1" ++ "de9387dab0eef0bda219c6f168a92645a84665c4f2137c14270fb424b7532ff84843c3da383ceea24c47fa343c227bb8"),
            .p = &hex("04" ++ "e02fc1a5f44a7519419dd314e29863f30df55a514da2d655775a81d413003c4d4e7fd59af0826dfaad4200ac6f60abe1" ++ "01f638d04d98677d65bef99aef1a12a70a4cbb9270ec55248c04530d8bc1f8f90f8a6a859a7c1f1ddccedf8f96d675f6"),
        },
    };
    for (cases) |case| {
        const length = crypto.publicLength(case.curve);
        var q0: [crypto.CURVE_PUBLIC_MAX]u8 = undefined;
        var q1: [crypto.CURVE_PUBLIC_MAX]u8 = undefined;
        var sum: [crypto.CURVE_PUBLIC_MAX]u8 = undefined;
        try testing.expectEqual(OK, cb.MapToCurve(case.curve, &Bytes.of(case.u0), &q0));
        try testing.expectEqualSlices(u8, case.q0, q0[0..length]);
        try testing.expectEqual(OK, cb.MapToCurve(case.curve, &Bytes.of(case.u1), &q1));
        try testing.expectEqualSlices(u8, case.q1, q1[0..length]);
        try testing.expectEqual(OK, cb.AddPoints(case.curve, &q0, &q1, &sum));
        try testing.expectEqualSlices(u8, case.p, sum[0..length]);
        // u plus the prime, given wide, is the same u.
        const prime: u1024 = if (case.curve == crypto.CURVE_P256)
            (1 << 256) - (1 << 224) + (1 << 192) + (1 << 96) - 1
        else
            (1 << 384) - (1 << 128) - (1 << 96) + (1 << 32) - 1;
        var wide: [97]u8 = bytesOf(97, numberOf(case.u0) + 5 * prime);
        const start = 97 - 2 * crypto.privateLength(case.curve);
        try testing.expectEqual(OK, cb.MapToCurve(case.curve, &Bytes.of(wide[start..]), &sum));
        try testing.expectEqualSlices(u8, case.q0, sum[0..length]);
        // Too long, and empty.
        wide = @splat(1);
        try testing.expectEqual(crypto.CRYPTOERR_LENGTH, cb.MapToCurve(case.curve, &Bytes.of(wide[start - 1 ..]), &sum));
        try testing.expectEqual(crypto.CRYPTOERR_LENGTH, cb.MapToCurve(case.curve, &Bytes.of(""), &sum));
    }
}

// --- scalars -------------------------------------------------------------------

fn scalars(cb: *CryptoBase, comptime C: type, seed: u64) !void {
    var random = std.Random.DefaultPrng.init(seed);
    var out: [C.bytes]u8 = undefined;
    for (0..50) |round| {
        // Every length up to twice a scalar's, reduced.
        var wide: [2 * C.bytes]u8 = undefined;
        random.random().bytes(&wide);
        const length = 1 + round % (2 * C.bytes);
        if (round % 7 == 0) @memset(wide[0..length], 0xFF);
        try testing.expectEqual(OK, cb.ReduceScalar(C.id, crypto.SCALAR_REDUCE, &Bytes.of(wide[0..length]), &out));
        try testing.expectEqual(numberOf(wide[0..length]) % C.order, numberOf(&out));
        // Up to a scalar's, modulo the order less one, plus one.
        const short = 1 + round % C.bytes;
        try testing.expectEqual(OK, cb.ReduceScalar(C.id, crypto.SCALAR_NONZERO, &Bytes.of(wide[0..short]), &out));
        try testing.expectEqual(numberOf(wide[0..short]) % (C.order - 1) + 1, numberOf(&out));
        // Sums of any two.
        var a: [C.bytes]u8 = undefined;
        var b: [C.bytes]u8 = undefined;
        random.random().bytes(&a);
        random.random().bytes(&b);
        if (round % 5 == 0) a = @splat(0xFF);
        try testing.expectEqual(OK, cb.AddScalars(C.id, &a, &b, &out));
        try testing.expectEqual((numberOf(&a) + numberOf(&b)) % C.order, numberOf(&out));
    }
    // The edges: the order less one, and the order itself.
    const order_bytes = bytesOf(C.bytes, C.order);
    const less_one = bytesOf(C.bytes, C.order - 1);
    try testing.expectEqual(OK, cb.ReduceScalar(C.id, crypto.SCALAR_REDUCE, &Bytes.of(&order_bytes), &out));
    try testing.expectEqual(@as(u1024, 0), numberOf(&out));
    try testing.expectEqual(OK, cb.ReduceScalar(C.id, crypto.SCALAR_REDUCE, &Bytes.of(&less_one), &out));
    try testing.expectEqualSlices(u8, &less_one, &out);
    try testing.expectEqual(OK, cb.ReduceScalar(C.id, crypto.SCALAR_NONZERO, &Bytes.of(&less_one), &out));
    try testing.expectEqual(@as(u1024, 1), numberOf(&out));
    try testing.expectEqual(OK, cb.AddScalars(C.id, &less_one, &bytesOf(C.bytes, 1), &out));
    try testing.expectEqual(@as(u1024, 0), numberOf(&out));
    // In place.
    out = less_one;
    try testing.expectEqual(OK, cb.AddScalars(C.id, &out, &out, &out));
    try testing.expectEqual(C.order - 2, numberOf(&out));
    // What is refused leaves `out` alone.
    const long: [2 * C.bytes + 1]u8 = @splat(3);
    out = @splat(0xAA);
    try testing.expectEqual(crypto.CRYPTOERR_LENGTH, cb.ReduceScalar(C.id, crypto.SCALAR_REDUCE, &Bytes.of(&long), &out));
    try testing.expectEqual(crypto.CRYPTOERR_LENGTH, cb.ReduceScalar(C.id, crypto.SCALAR_NONZERO, &Bytes.of(long[0 .. C.bytes + 1]), &out));
    try testing.expectEqual(crypto.CRYPTOERR_LENGTH, cb.ReduceScalar(C.id, crypto.SCALAR_REDUCE, &Bytes.of(""), &out));
    try testing.expectEqual(crypto.CRYPTOERR_ALGORITHM, cb.ReduceScalar(C.id, 0, &Bytes.of(long[0..4]), &out));
    const untouched: [C.bytes]u8 = @splat(0xAA);
    try testing.expectEqualSlices(u8, &untouched, &out);
}

test "ReduceScalar and AddScalars on P-256 and P-384, against big integers" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    try scalars(rig.cb, Under(crypto.CURVE_P256), 2561);
    try scalars(rig.cb, Under(crypto.CURVE_P384), 3841);
    var out: [32]u8 = undefined;
    try testing.expectEqual(crypto.CRYPTOERR_ALGORITHM, rig.cb.AddScalars(crypto.CURVE_X25519, &out, &out, &out));
}

// --- AES-CMAC ------------------------------------------------------------------

test "CmacPieces: RFC 4493's four examples however they are cut, std's AES-256-CMAC, and what it refuses" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const key = hex("2b7e151628aed2a6abf7158809cf4f3c");
    const message = hex("6bc1bee22e409f96e93d7e117393172a" ++ "ae2d8a571e03ac9c9eb76fac45af8e51" ++
        "30c81c46a35ce411e5fbc1191a0a52ef" ++ "f69f2445df4f9b17ad2b417be66c3710");
    const examples = [_]struct { length: usize, mac: [16]u8 }{
        .{ .length = 0, .mac = hex("bb1d6929e95937287fa37d129b756746") },
        .{ .length = 16, .mac = hex("070a16b46b4d4144f79bdd9dd04a287c") },
        .{ .length = 40, .mac = hex("dfa66747de9ae63030ca32611497c827") },
        .{ .length = 64, .mac = hex("51f0bebf7e3b9d92fc49741779363cfe") },
    };
    var mac: [crypto.CMAC_TAG]u8 = undefined;
    for (examples) |example| {
        try testing.expectEqual(OK, cb.CmacPieces(&key, 16, &[_]Bytes{.of(message[0..example.length])}, 1, &mac));
        try testing.expectEqualSlices(u8, &example.mac, &mac);
        // Cut in three anywhere, an empty piece among them.
        for (0..example.length + 1) |first| {
            const second = (first + example.length) / 2;
            const pieces = [_]Bytes{ .of(message[0..first]), .{}, .of(message[first..second]), .of(message[second..example.length]) };
            try testing.expectEqual(OK, cb.CmacPieces(&key, 16, &pieces, pieces.len, &mac));
            try testing.expectEqualSlices(u8, &example.mac, &mac);
        }
    }
    try testing.expectEqual(OK, cb.CmacPieces(&key, 16, null, 0, &mac));
    try testing.expectEqualSlices(u8, &examples[0].mac, &mac);

    // AES-256-CMAC, every length up to five blocks, as std has it.
    const Std = std.crypto.auth.cmac.Cmac(std.crypto.core.aes.Aes256);
    var random = std.Random.DefaultPrng.init(4493);
    var long_key: [32]u8 = undefined;
    random.random().bytes(&long_key);
    var data: [80]u8 = undefined;
    random.random().bytes(&data);
    for (0..data.len + 1) |length| {
        var theirs: [16]u8 = undefined;
        Std.create(&theirs, data[0..length], &long_key);
        try testing.expectEqual(OK, cb.CmacPieces(&long_key, 32, &[_]Bytes{.of(data[0..length])}, 1, &mac));
        try testing.expectEqualSlices(u8, &theirs, &mac);
    }

    // A key AES does not take, pieces it cannot read: nothing written.
    mac = @splat(0xAA);
    try testing.expectEqual(crypto.CRYPTOERR_KEY, cb.CmacPieces(&long_key, 24, null, 0, &mac));
    try testing.expectEqual(crypto.CRYPTOERR_LENGTH, cb.CmacPieces(&key, 16, null, 1, &mac));
    try testing.expectEqual(crypto.CRYPTOERR_LENGTH, cb.CmacPieces(&key, 16, &[_]Bytes{.{ .length = 3 }}, 1, &mac));
    const untouched: [16]u8 = @splat(0xAA);
    try testing.expectEqualSlices(u8, &untouched, &mac);
}

// --- 802.11's SAE, Annex J.10 -----------------------------------------------------

const station_a = hex("4d3f2fffe387");
const station_b = hex("a5d8aa958e3c");
const password = "mekmitasdigoat";

/// 802.11's KDF-SHA-256 (12.7.1.6.2): HMAC under `key` of a 16-bit
/// counter, the label, the context and the length in bits, both numbers
/// least significant byte first, as often as `out` needs.
fn kdf(cb: *CryptoBase, key: []const u8, label: []const u8, context: []const u8, out: []u8) !void {
    const bits: u16 = @intCast(out.len * 8);
    var counter: u16 = 1;
    var done: usize = 0;
    while (done < out.len) : (counter += 1) {
        const pieces = [_]Bytes{ .of(std.mem.asBytes(&std.mem.nativeToLittle(u16, counter))), .of(label), .of(context), .of(std.mem.asBytes(&std.mem.nativeToLittle(u16, bits))) };
        var block: [32]u8 = undefined;
        try testing.expectEqual(@as(u32, 32), cb.HmacPieces(crypto.HASH_SHA256, key.ptr, @intCast(key.len), &pieces, pieces.len, &block));
        const take = @min(32, out.len - done);
        @memcpy(out[done..][0..take], block[0..take]);
        done += take;
    }
}

/// The larger of two addresses, then the smaller.
fn ordered(first: [6]u8, second: [6]u8) [12]u8 {
    return if (std.mem.order(u8, &first, &second) == .gt) first ++ second else second ++ first;
}

test "802.11 Annex J.10: hash to element's PT and password element, through the jump table" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const curve = crypto.CURVE_P256;
    // PT from the SSID, the password and its identifier.
    var seed: [32]u8 = undefined;
    try testing.expectEqual(OK, cb.HkdfExtract(crypto.HASH_SHA256, &Bytes.of("byteme"), &Bytes.of(password ++ "psk4internet"), &seed));
    var halves: [2][65]u8 = undefined;
    for (&halves, [_][]const u8{ "SAE Hash to Element u1 P1", "SAE Hash to Element u2 P2" }) |*half, info| {
        var value: [48]u8 = undefined;
        try testing.expectEqual(OK, cb.HkdfExpand(crypto.HASH_SHA256, &Bytes.of(&seed), &Bytes.of(info), &value, value.len));
        try testing.expectEqual(OK, cb.MapToCurve(curve, &Bytes.of(&value), half));
    }
    var pt: [65]u8 = undefined;
    try testing.expectEqual(OK, cb.AddPoints(curve, &halves[0], &halves[1], &pt));
    // The password element for two stations: val modulo q - 1, plus 1,
    // times PT.
    const zeros: [32]u8 = @splat(0);
    const addresses = ordered(hex("00095b66ec1e"), hex("000b6bd90246"));
    var val: [32]u8 = undefined;
    try testing.expectEqual(OK, cb.HkdfExtract(crypto.HASH_SHA256, &Bytes.of(&zeros), &Bytes.of(&addresses), &val));
    try testing.expectEqual(OK, cb.ReduceScalar(curve, crypto.SCALAR_NONZERO, &Bytes.of(&val), &val));
    var pwe: [65]u8 = undefined;
    try testing.expectEqual(OK, cb.MultiplyPoint(curve, &val, &pt, &pwe));
    try testing.expectEqualSlices(u8, &hex("04" ++
        "c93049b9e64000f848201649e999f2b5c22dea69b5632c9df4d633b8aa1f6c1e" ++
        "73634e94b53d82e7383a8d258199d9dc1a5ee8269d060382ccbf33e614ff59a0"), &pwe);
}

test "802.11 Annex J.10: hunting and pecking's commit, and the KCK, PMK and PMKID it leads to" {
    var rig = try Rig.init();
    defer rig.deinit() catch unreachable;
    const cb = rig.cb;
    const curve = crypto.CURVE_P256;
    const prime = hex("ffffffff00000001000000000000000000000000ffffffffffffffffffffffff");
    // The password element: the first of 40 seeds whose value is an X
    // with a point, its Y the one of the seed's parity. Every round runs.
    const addresses = ordered(station_a, station_b);
    var pwe: [65]u8 = undefined;
    var found = false;
    for (1..41) |counter| {
        const count = [_]u8{@intCast(counter)};
        var seed: [32]u8 = undefined;
        _ = cb.HmacPieces(crypto.HASH_SHA256, &addresses, addresses.len, &[_]Bytes{ .of(password), .of(&count) }, 2, &seed);
        var candidate: [33]u8 = undefined;
        try kdf(cb, &seed, "SAE Hunting and Pecking", &prime, candidate[1..]);
        candidate[0] = 2 | (seed[31] & 1);
        var point: [65]u8 = undefined;
        if (cb.DecodePoint(curve, &Bytes.of(&candidate), &point) == OK and !found) {
            pwe = point;
            found = true;
        }
    }
    try testing.expect(found);

    // The commit: (rand + mask) mod r, and -(mask PWE).
    const rand = hex("992465fd3daa3c60aa6565b7f62a2a7f2e12dd12f198faf4fbed89d7ff1ace94");
    const mask = hex("9507a90f777a044d6a0830b91ea3d5dd70bece44e1acffb86983b5e1bf9fb322");
    const commit = hex("2e2c0f0db52440ad146d967114ce005ce1eab0aa2c2e5c2871b774f6c2575c65" ++
        "d5ad9e00829707aa36ba8b859738fc961d08243505f47c035376d7ac4bc8d7b9" ++
        "5083bf43827d0fc31ed778dd3671fd21a46d1091d64b6f9a1e1272621325dbe1");
    var scalar: [32]u8 = undefined;
    try testing.expectEqual(OK, cb.AddScalars(curve, &rand, &mask, &scalar));
    try testing.expectEqualSlices(u8, commit[0..32], &scalar);
    var element: [65]u8 = undefined;
    try testing.expectEqual(OK, cb.MultiplyPoint(curve, &mask, &pwe, &element));
    try testing.expectEqual(OK, cb.NegatePoint(curve, &element, &element));
    try testing.expectEqualSlices(u8, commit[32..], element[1..]);

    // The peer's commit, K = rand (peer scalar PWE + peer element), and
    // the keys from K's X and the two scalars' sum.
    const peer = hex("591b96f3397fb945100848e7b550543b6720d88337ee93fc49fd6df7e08b5223" ++
        "e71b9bb048d3873f20556953a96c91536fd8ee6ca9b4a68a148b056a909be03e" ++
        "83ae208f60f8ef5537858074db06687032399862999b511e0a1552a5fea317c2");
    var peer_element: [65]u8 = undefined;
    try testing.expectEqual(OK, cb.DecodePoint(curve, &Bytes.of(peer[32..]), &peer_element));
    var k: [65]u8 = undefined;
    try testing.expectEqual(OK, cb.MultiplyPoint(curve, peer[0..32], &pwe, &k));
    try testing.expectEqual(OK, cb.AddPoints(curve, &k, &peer_element, &k));
    try testing.expectEqual(OK, cb.MultiplyPoint(curve, &rand, &k, &k));
    const zeros: [32]u8 = @splat(0);
    var keyseed: [32]u8 = undefined;
    try testing.expectEqual(OK, cb.HkdfExtract(crypto.HASH_SHA256, &Bytes.of(&zeros), &Bytes.of(k[1..33]), &keyseed));
    var sum: [32]u8 = undefined;
    try testing.expectEqual(OK, cb.AddScalars(curve, &scalar, peer[0..32], &sum));
    var keys: [64]u8 = undefined;
    try kdf(cb, &keyseed, "SAE KCK and PMK", &sum, &keys);
    try testing.expectEqualSlices(u8, &hex("1e733f6d9bd53256287304338831b09a39406d121017073a5c30db36f36cb81a"), keys[0..32]);
    try testing.expectEqualSlices(u8, &hex("4e4dfab1a2dd8ac1a91790f953faaa452ae5c6873ab75b63605ba663f8a7fe59"), keys[32..]);
    try testing.expectEqualSlices(u8, &hex("8747a600eea3f9f22475df58ca1e5498"), sum[0..16]);
}
