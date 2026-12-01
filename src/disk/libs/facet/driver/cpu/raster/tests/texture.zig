// SPDX-License-Identifier: MPL-2.0
//! Host tests of textures: their sizes and blocks, and samples read from
//! them.

const std = @import("std");
const texture = @import("sdk").facet.texture;
const testing = std.testing;

const Texture = texture.Texture;

/// A texel of its own for every (x, y), in 8888.
fn texelAt(x: u32, y: u32) u32 {
    return 0xFF00_0000 | x << 16 | y << 8 | (x ^ y);
}

/// The same in 565: x in red, y in green, the low bits of both in blue.
fn texelAt565(x: u32, y: u32) u32 {
    return x << 11 | y << 5 | ((x + y) & 0x1F);
}

fn sampleAt(comptime sampling: texture.Sampling, made: *const Texture, lod: u32, u: f32, v: f32) u32 {
    return texture.sample(sampling, made, &made.layout[lod], u, v);
}

test "a texture's size and levels are checked, each level laid out in blocks of 4 x 4" {
    // 8 x 4 is two blocks, 4 x 2 and 2 x 1 a whole one each.
    try testing.expectEqual(@as(usize, (32 + 16 + 16) * 8), try Texture.bytes(.rgba8888, 8, 4, 3));
    try testing.expectEqual(@as(usize, (32 + 16 + 16 + 16) * 2), try Texture.bytes(.rgb565, 8, 4, 4));
    try testing.expectError(error.BadSize, Texture.bytes(.rgba8888, 8, 0, 1));
    try testing.expectError(error.BadSize, Texture.bytes(.rgba8888, 8, 4, 0));
    try testing.expectError(error.BadSize, Texture.bytes(.rgba8888, 8, 4, 5));
    try testing.expectError(error.BadSize, Texture.bytes(.rgba8888, 1 << 16, 4, 1));

    // Any size, since 1.42: the blocks of a level are laid out by the next
    // power of two across - 6 as 8, so two blocks - and by the level's own
    // height down. 6 x 5 is 2 by 2 blocks, and its second level, 3 x 2, one.
    try testing.expectEqual(@as(usize, (2 * 1 * 16) * 8), try Texture.bytes(.rgba8888, 6, 4, 1));
    try testing.expectEqual(@as(usize, (2 * 2 * 16 + 16) * 8), try Texture.bytes(.rgba8888, 6, 5, 2));
    // As many levels as halving the longer side gives: 100 gives seven.
    try testing.expectError(error.BadSize, Texture.bytes(.rgba8888, 100, 60, 8));
    _ = try Texture.bytes(.rgba8888, 100, 60, 7);

    var memory: [64]u64 = undefined;
    const made = try Texture.init(.rgba8888, 8, 4, 3, @ptrCast(&memory));
    for ([_]u32{ 0, 32 * 8, 48 * 8 }, made.layout[0..3]) |start, level| try testing.expectEqual(start, level.start);
    try testing.expectEqual(@as(u32, 8), made.width(0));
    try testing.expectEqual(@as(u32, 1), made.height(2));
    // (5, 2) is in the second block, its third row, its second column.
    try testing.expectEqual(@as(u32, 16 + 2 * 4 + 1), made.index(0, 5, 2));
    try testing.expectEqual(@as(u32, 48 + 1), made.index(2, 1, 0));
}

test "a texture of any size: its levels halved, its texels where its width's padding says" {
    var memory: [16 * 16]u64 = undefined;
    const made = try Texture.init(.rgba8888, 6, 5, 2, @ptrCast(&memory));
    try testing.expectEqual(@as(u32, 6), made.width(0));
    try testing.expectEqual(@as(u32, 5), made.height(0));
    try testing.expectEqual(@as(u32, 3), made.width(1));
    try testing.expectEqual(@as(u32, 2), made.height(1));
    // A level past the last reads as the last.
    try testing.expectEqual(@as(u32, 3), made.width(7));
    // Level 1 starts where level 0's two by two blocks end.
    try testing.expectEqual(@as(u32, 0), made.layout[0].start);
    try testing.expectEqual(@as(u32, 2 * 2 * 16 * 8), made.layout[1].start);
    // (5, 2) is in the second block across, its third row, its second
    // column: the blocks are laid out by 8 across, the width padded.
    try testing.expectEqual(@as(u32, 16 + 2 * 4 + 1), made.index(0, 5, 2));
    // Neither level tiles by masking; a texture of two powers of two does.
    try testing.expect(!made.layout[0].tiles and !made.layout[1].tiles);
    const square = try Texture.init(.rgba8888, 8, 4, 2, @ptrCast(&memory));
    try testing.expect(square.layout[0].tiles and square.layout[1].tiles);

    // Every texel of every level is its own, and none of level 1 is where
    // one of level 0 lies.
    var full = try Texture.init(.rgba8888, 6, 5, 2, @ptrCast(&memory));
    @memset(std.mem.asBytes(&memory), 0);
    for (0..2) |lod| for (0..full.height(@intCast(lod))) |y| for (0..full.width(@intCast(lod))) |x| {
        full.put(@intCast(lod), @intCast(x), @intCast(y), texelAt(@intCast(x + 16 * lod), @intCast(y)));
    };
    for (0..2) |lod| for (0..full.height(@intCast(lod))) |y| for (0..full.width(@intCast(lod))) |x| {
        try testing.expectEqual(texelAt(@intCast(x + 16 * lod), @intCast(y)), full.peek(@intCast(lod), @intCast(x), @intCast(y)));
    };
}

test "a texture whose sides are not powers of two: sampled, clamped and wrapped" {
    const across = 6;
    const down = 5;
    var picture: [across * down]u32 = undefined;
    for (0..down) |y| for (0..across) |x| {
        picture[y * across + x] = texelAt(@intCast(x), @intCast(y));
    };
    var memory: [16 * 16]u64 = undefined;
    var made = try Texture.init(.rgba8888, across, down, 1, @ptrCast(&memory));
    made.load(0, @ptrCast(&picture), across * 4);
    for (0..down) |y| for (0..across) |x| {
        try testing.expectEqual(picture[y * across + x], made.peek(0, @intCast(x), @intCast(y)));
    };

    // The nearest texel of each, by both ways round the edges: a
    // coordinate is 0 to 1 across the texture, whatever its size.
    const nearest_wrap = texture.Sampling{ .filter = .nearest, .address = .wrap };
    const nearest_clamp = texture.Sampling{ .filter = .nearest, .address = .clamp };
    for (0..down) |y| for (0..across) |x| {
        const u = (@as(f32, @floatFromInt(x)) + 0.5) / across;
        const v = (@as(f32, @floatFromInt(y)) + 0.5) / down;
        const want = picture[y * across + x];
        try testing.expectEqual(want, sampleAt(nearest_clamp, &made, 0, u, v));
        try testing.expectEqual(want, sampleAt(nearest_wrap, &made, 0, u, v));
        // The texture again, forwards and backwards: a division, not a
        // mask, so it comes round at the texture's own size.
        try testing.expectEqual(want, sampleAt(nearest_wrap, &made, 0, u + 3, v + 1));
        try testing.expectEqual(want, sampleAt(nearest_wrap, &made, 0, u - 2, v - 4));
    };
    // Clamped, a coordinate past the edge reads the edge's texel.
    try testing.expectEqual(picture[0], sampleAt(nearest_clamp, &made, 0, -3, -1));
    try testing.expectEqual(picture[down * across - 1], sampleAt(nearest_clamp, &made, 0, 4, 2));

    // Filtered: the four texels round the point, which for a point in the
    // last column and row are the first ones again when it wraps, and the
    // same ones twice when it clamps.
    const smooth_wrap = texture.Sampling{ .filter = .bilinear, .address = .wrap };
    const smooth_clamp = texture.Sampling{ .filter = .bilinear, .address = .clamp };
    const last_u: f32 = (across - 0.5) / @as(f32, across);
    const last_v: f32 = (down - 0.5) / @as(f32, down);
    try testing.expectEqual(picture[(down - 1) * across + across - 1], sampleAt(smooth_clamp, &made, 0, last_u, last_v));
    const corner = mixedFour(.{
        picture[(down - 1) * across + across - 1],
        picture[(down - 1) * across],
        picture[across - 1],
        picture[0],
    }, 128, 128);
    try testing.expectEqual(corner, sampleAt(smooth_wrap, &made, 0, last_u + 0.5 / @as(f32, across), last_v + 0.5 / @as(f32, down)));
}

/// The four texels round a point - top left, top right, bottom left,
/// bottom right - mixed as `sampleAt` mixes them: by weights of 256 from
/// how far the point is across the texel and down it, each channel on its
/// own, and nothing rounded.
fn mixedFour(corners: [4]u32, across: u32, down: u32) u32 {
    const both = across * down >> 8;
    const weights = [4]u32{ 256 + both - across - down, across - both, down - both, both };
    var out: u32 = 0;
    inline for (0..4) |channel| {
        const shift: u5 = @as(u5, channel) * 8;
        var sum: u32 = 0;
        for (corners, weights) |texel, weight| sum += (texel >> shift & 0xFF) * weight;
        out |= (sum >> 8 & 0xFF) << shift;
    }
    return out;
}

test "a picture loaded is read back, texel for texel, by the nearest sample" {
    const side = 16;
    var picture: [side * side]u32 = undefined;
    var picture565: [side * side]u16 = undefined;
    for (0..side) |y| for (0..side) |x| {
        picture[y * side + x] = texelAt(@intCast(x), @intCast(y));
        picture565[y * side + x] = @intCast(texelAt565(@intCast(x), @intCast(y)));
    };
    var memory: [side * side]u64 = undefined;
    var memory565: [side * side]u16 = undefined;
    var made = try Texture.init(.rgba8888, side, side, 1, @ptrCast(&memory));
    var made565 = try Texture.init(.rgb565, side, side, 1, @ptrCast(&memory565));
    made.load(0, @ptrCast(&picture), side * 4);
    made565.load(0, @ptrCast(&picture565), side * 2);
    // Kept in blocks, not in rows, and 8888 spread.
    try testing.expect(memory[4] != texture.spread(picture[4]));
    try testing.expectEqual(texture.spread(picture[side]), memory[4]);
    try testing.expectEqual(@as(u64, 0x0080_0020_0040_0010), texture.spread(0x8040_2010));
    try testing.expectEqual(@as(u32, 0x8040_2010), texture.gather(0x0080_0020_0040_0010));
    for (0..side) |y| for (0..side) |x| {
        const u = (@as(f32, @floatFromInt(x)) + 0.5) / side;
        const v = (@as(f32, @floatFromInt(y)) + 0.5) / side;
        try testing.expectEqual(picture[y * side + x], sampleAt(.{ .filter = .nearest }, &made, 0, u, v));
        const wide = texture.widen(picture565[y * side + x]);
        try testing.expectEqual(wide, sampleAt(.{ .format = .rgb565, .filter = .nearest }, &made565, 0, u, v));
    };
    // 565 widened: each channel's top bits again below.
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), texture.widen(0xFFFF));
    try testing.expectEqual(@as(u32, 0xFF08_0C10), texture.widen(1 << 11 | 3 << 5 | 2));
}

test "past the edges a texture wraps round or holds its edge" {
    const side = 8;
    var memory: [side * side]u64 = undefined;
    var made = try Texture.init(.rgba8888, side, side, 1, @ptrCast(&memory));
    for (0..side) |y| for (0..side) |x| made.put(0, @intCast(x), @intCast(y), texelAt(@intCast(x), @intCast(y)));
    const wrap = texture.Sampling{ .filter = .nearest, .address = .wrap };
    const clamp = texture.Sampling{ .filter = .nearest, .address = .clamp };
    // A quarter before the left edge is texel 6 round the other side.
    try testing.expectEqual(texelAt(6, 1), sampleAt(wrap, &made, 0, -0.25, 1.5 / @as(f32, side)));
    try testing.expectEqual(texelAt(0, 1), sampleAt(clamp, &made, 0, -0.25, 1.5 / @as(f32, side)));
    try testing.expectEqual(texelAt(0, 7), sampleAt(wrap, &made, 0, 1.01, 2.99));
    try testing.expectEqual(texelAt(7, 7), sampleAt(clamp, &made, 0, 1.01, 2.99));
    // Far past any edge, and a NaN, still read a texel.
    try testing.expectEqual(texelAt(7, 0), sampleAt(clamp, &made, 0, 1e30, -1e30));
    _ = sampleAt(wrap, &made, 0, std.math.nan(f32), std.math.inf(f32));
}

test "bilinear mixes the four texels round a point, by how near it is to each" {
    var memory: [16]u64 = undefined;
    var made = try Texture.init(.rgba8888, 2, 2, 1, @ptrCast(&memory));
    made.put(0, 0, 0, 0xFF00_0000);
    made.put(0, 1, 0, 0xFFFF_0000);
    made.put(0, 0, 1, 0x0000_FF00);
    made.put(0, 1, 1, 0x0000_00FF);
    const clamp = texture.Sampling{ .filter = .bilinear, .address = .clamp };
    const wrap = texture.Sampling{ .filter = .bilinear, .address = .wrap };
    // On a texel's centre, that texel.
    try testing.expectEqual(@as(u32, 0xFFFF_0000), sampleAt(clamp, &made, 0, 0.75, 0.25));
    // Between all four, a quarter of each.
    try testing.expectEqual(@as(u32, 0x7F3F_3F3F), sampleAt(clamp, &made, 0, 0.5, 0.5));
    // Halfway between the top two.
    try testing.expectEqual(@as(u32, 0xFF7F_0000), sampleAt(clamp, &made, 0, 0.5, 0.25));
    // The top left's centre less half a texel: clamped, the texel alone;
    // wrapped, halfway to the top right round the edge.
    try testing.expectEqual(@as(u32, 0xFF00_0000), sampleAt(clamp, &made, 0, 0.0, 0.25));
    try testing.expectEqual(@as(u32, 0xFF7F_0000), sampleAt(wrap, &made, 0, 0.0, 0.25));
}

test "the level is the one whose texels are as large as a pixel's step" {
    var memory: [(64 * 64 + 32 * 32 + 16 * 16 + 8 * 8)]u64 = undefined;
    const made = try Texture.init(.rgba8888, 64, 64, 4, @ptrCast(&memory));
    const Case = struct { step: f32, level: u32 };
    // A level changes where the step is a power of two times the root of
    // two; the last one the texture has holds anything larger.
    for ([_]Case{
        .{ .step = 0, .level = 0 },
        .{ .step = 0.5, .level = 0 },
        .{ .step = 1, .level = 0 },
        .{ .step = 1.3, .level = 0 },
        .{ .step = 1.5, .level = 1 },
        .{ .step = 2, .level = 1 },
        .{ .step = 2.7, .level = 1 },
        .{ .step = 3, .level = 2 },
        .{ .step = 4, .level = 2 },
        .{ .step = 6, .level = 3 },
        .{ .step = 1000, .level = 3 },
    }) |case| {
        try testing.expectEqual(case.level, texture.levelFor(&made, case.step, 0, 0, 0.1));
        try testing.expectEqual(case.level, texture.levelFor(&made, 0.1, 0, 0, case.step));
        // A step aslant, the same length.
        try testing.expectEqual(case.level, texture.levelFor(&made, case.step * 0.6, case.step * 0.8, 0, 0));
    }
    try testing.expectEqual(@as(u32, 3), texture.levelFor(&made, std.math.nan(f32), 0, 0, 0));
    try testing.expectEqual(@as(u32, 3), texture.levelFor(&made, std.math.inf(f32), 0, 0, 0));
}

// --- sampling through a sampler ---------------------------------------------

const Sampler = texture.Sampler;
const Point = texture.Point;

/// A texture of `levels` levels, every texel of each one colour: what the
/// level a sample falls on can be read off from.
fn levelled(memory: []u64, side: u32, levels: u32, colors: []const u32) !Texture {
    var made = try Texture.init(.rgba8888, side, side, levels, @ptrCast(memory.ptr));
    for (colors, 0..) |color, lod| {
        for (0..made.height(@intCast(lod))) |y| for (0..made.width(@intCast(lod))) |x| {
            made.put(@intCast(lod), @intCast(x), @intCast(y), color);
        };
    }
    return made;
}

test "a sampler reads past the edges as each of its wraps says" {
    const side = 4;
    var memory: [side * side]u64 = undefined;
    var made = try Texture.init(.rgba8888, side, side, 1, @ptrCast(&memory));
    for (0..side) |y| for (0..side) |x| {
        made.put(0, @intCast(x), @intCast(y), texelAt(@intCast(x), @intCast(y)));
    };
    // Half a texel to the left of the first column, and in the first row:
    // whatever the wrap puts there.
    const point = Point{ .u = -0.1, .v = 0.1 };
    const Case = struct { wrap: texture.Wrap, texel: u32 };
    for ([_]Case{
        .{ .wrap = .repeat, .texel = texelAt(side - 1, 0) },
        .{ .wrap = .mirrored_repeat, .texel = texelAt(0, 0) },
        .{ .wrap = .clamp_to_edge, .texel = texelAt(0, 0) },
        .{ .wrap = .clamp_to_border, .texel = 0xFF00_FF00 },
    }) |case| {
        const sampler = Sampler{ .mag_filter = .nearest, .min_filter = .nearest, .wrap = @splat(case.wrap), .border = 0xFF00_FF00 };
        try testing.expectEqual(case.texel, texture.sampleBy(&made, &sampler, 0, point));
    }
    // Mirrored: the texture again turned round, so the column two to the
    // left of the first is the second.
    const mirror = Sampler{ .mag_filter = .nearest, .min_filter = .nearest, .wrap = @splat(.mirrored_repeat) };
    try testing.expectEqual(texelAt(1, 0), texture.sampleBy(&made, &mirror, 0, .{ .u = -0.4, .v = 0.1 }));
    // And at the far side, the last column again.
    try testing.expectEqual(texelAt(side - 1, 0), texture.sampleBy(&made, &mirror, 0, .{ .u = 1.1, .v = 0.1 }));
}

test "a sampler's level: the nearest, or the two round it mixed, with the bias and the clamp it was given" {
    const side = 4;
    const red: u32 = 0xFFFF_0000;
    const blue: u32 = 0xFF00_00FF;
    const green: u32 = 0xFF00_FF00;
    // A level smaller than a block of 4 x 4 takes a whole one all the same.
    var memory: [3 * 4 * 4]u64 = undefined;
    const made = try levelled(&memory, side, 3, &.{ red, blue, green });
    // A step of the root of two texels is level 0.5, halfway between the
    // first level and the second.
    const half = Point{ .u = 0.5, .v = 0.5, .du_dx = @sqrt(2.0) / @as(f32, side), .dv_dy = 0 };
    try testing.expectApproxEqAbs(@as(f32, 0.5), texture.levelOf(&made, half), 1e-5);

    const nearest = Sampler{ .mag_filter = .nearest, .min_filter = .nearest };
    try testing.expectEqual(blue, texture.sampleBy(&made, &nearest, 0, half));
    var linear = nearest;
    linear.mipmap = .linear;
    // Red and blue, half of each.
    try testing.expectEqual(@as(u32, 0xFF80_0080), texture.sampleBy(&made, &linear, 0, half));

    // The bias moves the level; the clamp holds it.
    var biased = nearest;
    biased.lod_bias = 1;
    try testing.expectEqual(green, texture.sampleBy(&made, &biased, 0, half));
    var held = biased;
    held.max_lod = 0;
    try testing.expectEqual(red, texture.sampleBy(&made, &held, 0, half));
    var least = nearest;
    least.min_lod = 2;
    try testing.expectEqual(green, texture.sampleBy(&made, &least, 0, .{ .u = 0.5, .v = 0.5 }));
    // Without a step there is no level: the first, and the magnifying
    // filter.
    try testing.expectEqual(red, texture.sampleBy(&made, &linear, 0, .{ .u = 0.5, .v = 0.5 }));
}

test "anisotropy spreads its samples along the longer axis, at the shorter one's level" {
    const side = 8;
    var memory: [side * side]u64 = undefined;
    var made = try Texture.init(.rgba8888, side, side, 1, @ptrCast(&memory));
    const black: u32 = 0xFF00_0000;
    const white: u32 = 0xFFFF_FFFF;
    for (0..side) |y| for (0..side) |x| {
        made.put(0, @intCast(x), @intCast(y), if (x < side / 2) black else white);
    };
    // A pixel that covers the whole texture across and one texel down.
    const point = Point{ .u = 0.5, .v = 0.5, .du_dx = 1, .dv_dy = 1.0 / @as(f32, side) };
    const one = Sampler{ .mag_filter = .nearest, .min_filter = .nearest };
    // One sample at the middle, in the white half, whatever the level.
    try testing.expectEqual(white, texture.sampleBy(&made, &one, 0, point));
    var wide = one;
    wide.anisotropy = 8;
    // Eight samples across the row: four black, four white.
    try testing.expectEqual(@as(u32, 0xFF80_8080), texture.sampleBy(&made, &wide, 0, point));
    // More than the texture asks for is held to what the axes say.
    wide.anisotropy = texture.most_taps;
    try testing.expectEqual(@as(u32, 0xFF80_8080), texture.sampleBy(&made, &wide, 0, point));
}

test "anisotropy reads the level of the shorter axis, which one sample would not (since facet 1.269)" {
    const side = 8;
    var memory: [side * side * 2]u64 = undefined;
    try testing.expect(try Texture.bytes(.rgba8888, side, side, 4) <= @sizeOf(@TypeOf(memory)));
    var made = try Texture.init(.rgba8888, side, side, 4, @ptrCast(&memory));
    const black: u32 = 0xFF00_0000;
    const white: u32 = 0xFFFF_FFFF;
    // The first level white, the others black.
    for (0..4) |level| {
        const across = @as(u32, side) >> @intCast(level);
        for (0..across) |y| for (0..across) |x| {
            made.put(@intCast(level), @intCast(x), @intCast(y), if (level == 0) white else black);
        };
    }
    // Eight texels across and one down: one sample reads level 3, and
    // eight along the row read level 0, 8 / 8 texels each.
    const point = Point{ .u = 0.5, .v = 0.5, .du_dx = 1, .dv_dy = 1.0 / @as(f32, side) };
    var sampler = Sampler{ .mag_filter = .nearest, .min_filter = .nearest };
    try testing.expectEqual(black, texture.sampleBy(&made, &sampler, 0, point));
    sampler.anisotropy = 8;
    try testing.expectEqual(white, texture.sampleBy(&made, &sampler, 0, point));
}

test "a shadow sample compares what it read with its reference, and mixes what passed" {
    const side = 4;
    var memory: [side * side]u64 = undefined;
    var made = try Texture.init(.rgba8888, side, side, 1, @ptrCast(&memory));
    // The red channel is what is compared: 0 on the left, 1 on the right.
    for (0..side) |y| for (0..side) |x| {
        made.put(0, @intCast(x), @intCast(y), if (x < side / 2) 0xFF00_0000 else 0xFFFF_0000);
    };
    const white: u32 = 0xFFFF_FFFF;
    const black: u32 = 0xFF00_0000;
    var sampler = Sampler{ .mag_filter = .nearest, .min_filter = .nearest, .compare = .less };
    // 0.5 is nearer than 1 and farther than 0.
    try testing.expectEqual(white, texture.sampleBy(&made, &sampler, 0, .{ .u = 0.8, .v = 0.5, .reference = 0.5 }));
    try testing.expectEqual(black, texture.sampleBy(&made, &sampler, 0, .{ .u = 0.2, .v = 0.5, .reference = 0.5 }));
    sampler.compare = .greater;
    try testing.expectEqual(black, texture.sampleBy(&made, &sampler, 0, .{ .u = 0.8, .v = 0.5, .reference = 0.5 }));
    // Filtered, what is mixed is what passed, not what was read: two of
    // the four texels round the point are nearer than the reference.
    sampler.compare = .less;
    sampler.mag_filter = .bilinear;
    sampler.wrap = @splat(.clamp_to_edge);
    try testing.expectEqual(@as(u32, 0xFF80_8080), texture.sampleBy(&made, &sampler, 0, .{ .u = 0.5, .v = 0.125, .reference = 0.5 }));
}

/// A BC1 block: two endpoint colours of 565 and two bits for each of the
/// sixteen texels, the first texel's lowest.
fn bc1Block(low: u16, high: u16, picks: u32) [8]u8 {
    var made: [8]u8 = undefined;
    std.mem.writeInt(u16, made[0..2], low, .little);
    std.mem.writeInt(u16, made[2..4], high, .little);
    std.mem.writeInt(u32, made[4..8], picks, .little);
    return made;
}

test "a compressed texture is kept in its blocks and decoded as it is sampled" {
    // A block is 8 bytes of BC1 and 16 of the rest, whatever a texel of
    // 8888 would take: 8 x 8 is four blocks.
    try testing.expectEqual(@as(usize, 4 * 8), try Texture.bytes(.bc1, 8, 8, 1));
    try testing.expectEqual(@as(usize, 4 * 16), try Texture.bytes(.bc3, 8, 8, 1));
    try testing.expect(texture.Format.bc2.compressed());
    try testing.expect(!texture.Format.rgba8888.compressed());

    var memory: [16]u64 = undefined;
    var made = try Texture.init(.bc1, 8, 8, 1, @ptrCast(&memory));
    const red: u16 = 0xF800;
    const blue: u16 = 0x001F;
    // The top left block: red and blue its endpoints, its first texel the
    // one and its second the other, the rest red.
    made.putBlock(0, 0, 0, 0, &bc1Block(red, blue, 1 << 2));
    // Blue all over, and white all over, from endpoints of one colour.
    made.putBlock(0, 0, 4, 0, &bc1Block(blue, blue, 0));
    made.putBlock(0, 0, 0, 4, &bc1Block(0xFFFF, 0xFFFF, 0));
    // Black and white in that order punch through: the third colour is
    // halfway and the fourth clear, which every texel here picks.
    made.putBlock(0, 0, 4, 4, &bc1Block(0x0000, 0xFFFF, 0xFFFF_FFFF));

    // A texel at a time, out of the block it lies in.
    try testing.expectEqual(@as(u32, 0xFFFF_0000), made.colorAt(0, 0, 0, 0));
    try testing.expectEqual(@as(u32, 0xFF00_00FF), made.colorAt(0, 0, 1, 0));
    try testing.expectEqual(@as(u32, 0xFFFF_0000), made.colorAt(0, 0, 3, 3));
    try testing.expectEqual(@as(u32, 0xFF00_00FF), made.colorAt(0, 0, 4, 0));
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), made.colorAt(0, 0, 0, 4));
    // Clear, and black with it: what a GPU reads of a punched-through texel.
    try testing.expectEqual(@as(u32, 0), made.colorAt(0, 0, 5, 5));

    const nearest = texture.Sampling{ .format = .bc1, .filter = .nearest };
    const clamp = texture.Sampling{ .format = .bc1, .filter = .bilinear, .address = .clamp };
    try testing.expectEqual(@as(u32, 0xFFFF_0000), sampleAt(nearest, &made, 0, 1.0 / 16.0, 1.0 / 16.0));
    try testing.expectEqual(@as(u32, 0xFF00_00FF), sampleAt(nearest, &made, 0, 3.0 / 16.0, 1.0 / 16.0));
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), sampleAt(nearest, &made, 0, 1.0 / 16.0, 9.0 / 16.0));
    // Two texels of one block mixed: the block is decoded once.
    try testing.expectEqual(@as(u32, 0xFF7F_007F), sampleAt(clamp, &made, 0, 1.0 / 8.0, 1.0 / 16.0));
    // Two texels in blocks beside each other, which takes both blocks:
    // the red of the first and the blue of the second.
    try testing.expectEqual(@as(u32, 0xFF7F_007F), sampleAt(clamp, &made, 0, 0.5, 1.0 / 16.0));
}

test "a BC2 block's four bits of alpha and a BC3 block's ramp of it" {
    var memory: [16]u64 = undefined;
    var two = try Texture.init(.bc2, 4, 4, 1, @ptrCast(&memory));
    var block: [16]u8 = undefined;
    // Four bits a texel, the first texel's lowest: 0, 1, ... up the block.
    var alphas: u64 = 0;
    for (0..16) |k| alphas |= @as(u64, @intCast(k)) << @intCast(k * 4);
    std.mem.writeInt(u64, block[0..8], alphas, .little);
    block[8..16].* = bc1Block(0xF800, 0xF800, 0);
    two.putBlock(0, 0, 0, 0, &block);
    // 0 to 15 of 15, each repeated into its low bits: 0x00, 0x11, ... 0xFF.
    for (0..4) |y| for (0..4) |x| {
        const k = y * 4 + x;
        const alpha: u32 = @intCast(k * 0x11);
        try testing.expectEqual(alpha << 24 | 0x00FF_0000, two.colorAt(0, 0, @intCast(x), @intCast(y)));
    };

    var three = try Texture.init(.bc3, 4, 4, 1, @ptrCast(&memory));
    // Endpoints 240 and 60 in that order: six values between them, three
    // bits picking one. Texel 0 takes the first, texel 1 the second, texel
    // 2 the first value between.
    block[0] = 240;
    block[1] = 60;
    var picks: u64 = 1 << 3 | @as(u64, 2) << 6;
    for (0..6) |k| block[2 + k] = @intCast(picks >> @intCast(k * 8) & 0xFF);
    picks = 0;
    three.putBlock(0, 0, 0, 0, &block);
    try testing.expectEqual(@as(u32, 0xF0FF_0000), three.colorAt(0, 0, 0, 0));
    try testing.expectEqual(@as(u32, 0x3CFF_0000), three.colorAt(0, 0, 1, 0));
    // (6 x 240 + 1 x 60 + 3) / 7 = 214.
    try testing.expectEqual(@as(u32, 0xD6FF_0000), three.colorAt(0, 0, 2, 0));
}

/// Four half floats, red first, as a texel of `rgba16f` holds them.
fn halves(values: [4]f32) [8]u8 {
    var made: [8]u8 = undefined;
    for (values, 0..) |value, k| {
        const half: u16 = @bitCast(@as(f16, @floatCast(value)));
        std.mem.writeInt(u16, made[k * 2 ..][0..2], half, .little);
    }
    return made;
}

test "a float texture is kept as its floats and rounded to 8 bits as it is sampled" {
    // A texel's own size, not an unpacked one's: 8 bytes for four halves,
    // 4 for the two packed formats, 16 for four floats.
    try testing.expectEqual(@as(usize, 16 * 8), try Texture.bytes(.rgba16f, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 4), try Texture.bytes(.rg11b10f, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 4), try Texture.bytes(.rgb9e5, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 16), try Texture.bytes(.rgba32f, 4, 4, 1));
    try testing.expect(texture.Format.rgba16f.floats());
    try testing.expect(!texture.Format.rgba16f.compressed());
    try testing.expect(texture.Format.bc2.kept() and texture.Format.rgb9e5.kept());
    try testing.expect(!texture.Format.rgba8888.kept());

    var memory: [16]u64 = undefined;
    var made = try Texture.init(.rgba16f, 4, 4, 1, @ptrCast(&memory));
    // What is above 1 reads as 255 and what is below 0 as 0; nothing
    // writes a texel of one, so the bytes go in as they lie.
    made.putTexels(0, 0, 0, 0, &halves(.{ 1, 0.5, 0, 1 }));
    made.putTexels(0, 0, 1, 0, &halves(.{ 2, -1, 0.25, 0.5 }));
    made.putLayer(0, 0, 2, 0, 0xFFFF_FFFF);
    try testing.expectEqual(@as(u32, 0xFFFF_8000), made.colorAt(0, 0, 0, 0));
    try testing.expectEqual(@as(u32, 0x80FF_0040), made.colorAt(0, 0, 1, 0));
    // Nothing was written there: the texel is still the zero it started
    // as, which is four halves of 0 - clear black.
    try testing.expectEqual(@as(u32, 0), made.colorAt(0, 0, 2, 0));
    // And read back as they went in.
    var back: [8]u8 = undefined;
    made.texelsAt(0, 0, 1, 0, &back);
    try testing.expectEqualSlices(u8, &halves(.{ 2, -1, 0.25, 0.5 }), &back);

    const nearest = texture.Sampling{ .format = .rgba16f, .filter = .nearest, .address = .clamp };
    const clamp = texture.Sampling{ .format = .rgba16f, .filter = .bilinear, .address = .clamp };
    try testing.expectEqual(@as(u32, 0xFFFF_8000), sampleAt(nearest, &made, 0, 1.0 / 8.0, 1.0 / 8.0));
    try testing.expectEqual(@as(u32, 0x80FF_0040), sampleAt(nearest, &made, 0, 3.0 / 8.0, 1.0 / 8.0));
    // The two texels mixed evenly, each channel rounded as the fixed path
    // rounds it: alpha 255 and 128, red 255 and 255, green 128 and 0,
    // blue 0 and 64.
    try testing.expectEqual(@as(u32, 0xBFFF_4020), sampleAt(clamp, &made, 0, 0.25, 1.0 / 8.0));

    // The packed formats, their channels each a power of two apart.
    var packed_memory: [16]u64 = undefined;
    var word = try Texture.init(.rg11b10f, 2, 2, 1, @ptrCast(&packed_memory));
    var bits: u32 = 15 << 6 | 14 << 17 | 13 << 27;
    word.putTexels(0, 0, 0, 0, std.mem.asBytes(&bits));
    try testing.expectEqual(@as(u32, 0xFFFF_8040), word.colorAt(0, 0, 0, 0));
    var shared = try Texture.init(.rgb9e5, 2, 2, 1, @ptrCast(&packed_memory));
    bits = 256 | 128 << 9 | 511 << 18 | 15 << 27;
    shared.putTexels(0, 0, 0, 0, std.mem.asBytes(&bits));
    try testing.expectEqual(@as(u32, 0xFF80_40FF), shared.colorAt(0, 0, 0, 0));
}

test "the floats of one channel and two are kept as they lie, read as (red, 0, 0, 1) and (red, green, 0, 1), rounded to 8 bits as they are sampled, and written and read back whole by a function (since 1.252)" {
    // R16_SFLOAT's half, R16G16_SFLOAT's two and R32G32_SFLOAT's two
    // floats: 2, 4 and 8 bytes a texel.
    try testing.expectEqual(@as(usize, 16 * 2), try Texture.bytes(.r16f, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 4), try Texture.bytes(.rg16f, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 8), try Texture.bytes(.rg32f, 4, 4, 1));
    var memory: [16]u64 = undefined;
    inline for ([_]texture.Format{ .r16f, .rg16f, .rg32f }) |format| {
        try testing.expect(format.floats() and format.kept() and !format.compressed() and !format.small());
        @memset(&memory, 0);
        var made = try Texture.init(format, 4, 4, 1, @ptrCast(&memory));
        const two = format != .r16f;
        // Above 1, below 0 and between; the blue and the alpha given are
        // dropped, and the green too where there is none.
        made.setParts(0, 0, 0, 0, .{ 2, 0.5, 9, 9 });
        made.setParts(0, 0, 1, 0, .{ -1, 0.25, 9, 9 });
        try testing.expectEqual([4]f32{ 2, if (two) 0.5 else 0, 0, 1 }, made.partsAt(0, 0, 0, 0));
        try testing.expectEqual([4]f32{ -1, if (two) 0.25 else 0, 0, 1 }, made.partsAt(0, 0, 1, 0));
        // Its bytes as Vulkan lays them, red first: the half of 2 and of
        // 0.5, or the floats.
        const bytes: []const u8 = switch (format) {
            .r16f => &.{ 0x00, 0x40 },
            .rg16f => &.{ 0x00, 0x40, 0x00, 0x38 },
            else => &.{ 0, 0, 0, 0x40, 0, 0, 0, 0x3F },
        };
        var back: [8]u8 = undefined;
        made.texelsAt(0, 0, 0, 0, back[0..bytes.len]);
        try testing.expectEqualSlices(u8, bytes, back[0..bytes.len]);
        // A sample's colour: each held to 0 to 1 and rounded to 8 bits,
        // what the format has not got 0 and its alpha whole.
        const green: [2]u32 = if (two) .{ 0x80, 0x40 } else .{ 0, 0 };
        try testing.expectEqual(0xFFFF_0000 | green[0] << 8, made.colorAt(0, 0, 0, 0));
        try testing.expectEqual(0xFF00_0000 | green[1] << 8, made.colorAt(0, 0, 1, 0));
        const nearest = texture.Sampling{ .format = format, .filter = .nearest, .address = .clamp };
        const mixed = texture.Sampling{ .format = format, .filter = .bilinear, .address = .clamp };
        try testing.expectEqual(0xFFFF_0000 | green[0] << 8, sampleAt(nearest, &made, 0, 1.0 / 8.0, 1.0 / 8.0));
        try testing.expectEqual(0xFF00_0000 | green[1] << 8, sampleAt(nearest, &made, 0, 3.0 / 8.0, 1.0 / 8.0));
        // The two mixed evenly, each channel rounded as the fixed path
        // rounds it: red 255 and 0, green 128 and 64.
        try testing.expectEqual(0xFF7F_0000 | (green[0] + green[1]) / 2 << 8, sampleAt(mixed, &made, 0, 0.25, 1.0 / 8.0));
    }
}

test "the signed channels are kept as they lie, 1 to 8 bytes a texel, read as -1 to 1 with -128 and -32768 as -1, written as the nearest number of the float held to -1 to 1, sampled as the colour of what is above 0, and written and read back whole by a function as the numbers they are (since 1.253)" {
    // R8_SNORM, R8G8_SNORM, R8G8B8A8_SNORM, R16_SNORM, R16G16_SNORM and
    // R16G16B16A16_SNORM (A8B8G8R8_SNORM_PACK32 is R8G8B8A8_SNORM's bytes).
    try testing.expectEqual(@as(usize, 16 * 1), try Texture.bytes(.r8sn, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 2), try Texture.bytes(.rg8sn, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 4), try Texture.bytes(.rgba8sn, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 2), try Texture.bytes(.r16sn, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 4), try Texture.bytes(.rg16sn, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 8), try Texture.bytes(.rgba16sn, 4, 4, 1));
    var memory: [16]u64 = undefined;
    inline for ([_]texture.Format{ .r8sn, .rg8sn, .rgba8sn, .r16sn, .rg16sn, .rgba16sn }) |format| {
        try testing.expect(format.channels() and format.kept() and !format.floats() and !format.wholes() and !format.compressed());
        try testing.expectEqual(format != .rgba16sn, format.small());
        const one = format.channelsOf().?;
        try testing.expect(one.signed);
        const wide = one.bits == 16;
        const most: f32 = if (wide) 32767 else 127;
        @memset(&memory, 0);
        var made = try Texture.init(format, 4, 4, 1, @ptrCast(&memory));
        // Above 1, below 0 on a tie, between, and below -1: 127, -64, 32
        // and -127, or 32767, -16384, 8192 and -32767, what the format has
        // not got dropped.
        made.setParts(0, 0, 0, 0, .{ 2, -0.5, 0.25, -2 });
        const numbers = if (wide) [4]i32{ 32767, -16384, 8192, -32767 } else [4]i32{ 127, -64, 32, -127 };
        var want_parts = [4]f32{ 0, 0, 0, 1 };
        var want_wholes = [4]i64{ 0, 0, 0, 1 };
        for (0..one.parts) |k| {
            want_parts[k] = @as(f32, @floatFromInt(numbers[k])) / most;
            want_wholes[k] = numbers[k];
        }
        try testing.expectEqual(want_parts, made.partsAt(0, 0, 0, 0));
        try testing.expectEqual(want_wholes, made.wholesAt(0, 0, 0, 0));
        // Its bytes as Vulkan lays them, red first, each a two's complement.
        var bytes: [8]u8 = undefined;
        for (0..one.parts) |k| {
            if (wide) std.mem.writeInt(i16, bytes[k * 2 ..][0..2], @intCast(numbers[k]), .little) else bytes[k] = @bitCast(@as(i8, @intCast(numbers[k])));
        }
        const size = one.parts * one.bits / 8;
        var back: [8]u8 = undefined;
        made.texelsAt(0, 0, 0, 0, back[0..size]);
        try testing.expectEqualSlices(u8, bytes[0..size], back[0..size]);
        // The smallest number, -128 or -32768, is -1 as -127 or -32767 is,
        // and read whole as it is.
        var least: [8]u8 = undefined;
        for (0..one.parts) |k| {
            if (wide) std.mem.writeInt(i16, least[k * 2 ..][0..2], -32768, .little) else least[k] = 0x80;
        }
        made.putTexels(0, 0, 1, 0, least[0..size]);
        var ones = [4]f32{ 0, 0, 0, 1 };
        var lowest = [4]i64{ 0, 0, 0, 1 };
        for (0..one.parts) |k| {
            ones[k] = -1;
            lowest[k] = if (wide) -32768 else -128;
        }
        try testing.expectEqual(ones, made.partsAt(0, 0, 1, 0));
        try testing.expectEqual(lowest, made.wholesAt(0, 0, 1, 0));
        // And written whole as it is, where a float of it would be held to
        // -1: the numbers past the channel's held to it.
        @memset(&back, 0);
        made.setWholes(0, 0, 2, 0, .{ -40000, 40000, -5, 7 });
        made.texelsAt(0, 0, 2, 0, back[0..size]);
        made.setWholes(0, 0, 3, 0, lowest);
        var again: [8]u8 = undefined;
        made.texelsAt(0, 0, 3, 0, again[0..size]);
        try testing.expectEqualSlices(u8, least[0..size], again[0..size]);
        const held = if (wide) [4]i64{ -32768, 32767, -5, 7 } else [4]i64{ -128, 127, -5, 7 };
        var want_held = [4]i64{ 0, 0, 0, 1 };
        for (0..one.parts) |k| want_held[k] = held[k];
        try testing.expectEqual(want_held, made.wholesAt(0, 0, 2, 0));
        // A NaN is 0.
        made.setParts(0, 0, 0, 1, .{ std.math.nan(f32), std.math.nan(f32), std.math.nan(f32), std.math.nan(f32) });
        try testing.expectEqual([4]i64{ 0, 0, 0, if (one.parts == 4) 0 else 1 }, made.wholesAt(0, 0, 0, 1));
        // A sample's colour: below 0 is 0, the rest the nearest of 255
        // times its number over 127 or 32767 (32 of 127 and 8192 of 32767
        // are 64.25 of 255), what the format has not got 0 and its alpha
        // whole. -128 is 0 as -127 is.
        const colors = [_]u32{ 0xFFFF_0000, 0xFFFF_0000, 0x00FF_0040 };
        const first = colors[if (one.parts == 1) 0 else if (one.parts == 2) 1 else 2];
        const nothing: u32 = if (one.parts == 4) 0 else 0xFF00_0000;
        try testing.expectEqual(first, made.colorAt(0, 0, 0, 0));
        try testing.expectEqual(nothing, made.colorAt(0, 0, 1, 0));
        const nearest = texture.Sampling{ .format = format, .filter = .nearest, .address = .clamp };
        try testing.expectEqual(first, sampleAt(nearest, &made, 0, 1.0 / 8.0, 1.0 / 8.0));
        try testing.expectEqual(nothing, sampleAt(nearest, &made, 0, 3.0 / 8.0, 1.0 / 8.0));
    }
}

test "the 2-10-10-10 words are kept as they lie, a word a texel, red in its low 10 bits and the alpha in its top 2: of 0 to 1 read as each over 1023 and the alpha over 3, written as the nearest of the float held to 0 to 1, and sampled as the nearest of 255 times it; of whole numbers read and written as they are, held to 1023 and to 3 (since 1.254)" {
    // A2B10G10R10_UNORM_PACK32 and A2B10G10R10_UINT_PACK32.
    try testing.expectEqual(@as(usize, 16 * 4), try Texture.bytes(.rgb10a2, 4, 4, 1));
    try testing.expectEqual(@as(usize, 16 * 4), try Texture.bytes(.rgb10a2u, 4, 4, 1));
    try testing.expect(texture.Format.rgb10a2.channels() and texture.Format.rgb10a2.kept() and !texture.Format.rgb10a2.wholes() and texture.Format.rgb10a2.small());
    try testing.expect(texture.Format.rgb10a2u.wholes() and texture.Format.rgb10a2u.kept() and !texture.Format.rgb10a2u.channels() and texture.Format.rgb10a2u.small());
    try testing.expect(!texture.Format.rgb10a2.channelsOf().?.signed);
    try testing.expect(!texture.Format.rgb10a2u.wholesOf().?.signed);
    var memory: [8]u64 = undefined;
    @memset(&memory, 0);
    var made = try Texture.init(.rgb10a2, 4, 4, 1, @ptrCast(&memory));
    // Above 1, below 0, 255.75 of 1023 up to 256 rather than down, and 1.5
    // of 3 up to 2.
    made.setParts(0, 0, 0, 0, .{ 2, -0.5, 0.25, 0.5 });
    try testing.expectEqual([4]f32{ 1, 0, 256.0 / 1023.0, 2.0 / 3.0 }, made.partsAt(0, 0, 0, 0));
    try testing.expectEqual([4]i64{ 1023, 0, 256, 2 }, made.wholesAt(0, 0, 0, 0));
    var back: [4]u8 = undefined;
    made.texelsAt(0, 0, 0, 0, &back);
    try testing.expectEqual(@as(u32, 1023 | 256 << 20 | 2 << 30), std.mem.readInt(u32, &back, .little));
    // Every bit set is each at the full.
    made.putTexels(0, 0, 1, 0, &.{ 0xFF, 0xFF, 0xFF, 0xFF });
    try testing.expectEqual([4]f32{ 1, 1, 1, 1 }, made.partsAt(0, 0, 1, 0));
    try testing.expectEqual([4]i64{ 1023, 1023, 1023, 3 }, made.wholesAt(0, 0, 1, 0));
    // Written whole, each held to its channel's bits; a channel written
    // leaves the other three as they were.
    made.setWholes(0, 0, 2, 0, .{ 2000, -5, 7, 9 });
    try testing.expectEqual([4]i64{ 1023, 0, 7, 3 }, made.wholesAt(0, 0, 2, 0));
    made.setWholes(0, 0, 3, 0, .{ 1, 2, 3, 1 });
    made.texelsAt(0, 0, 3, 0, &back);
    try testing.expectEqual(@as(u32, 1 | 2 << 10 | 3 << 20 | 1 << 30), std.mem.readInt(u32, &back, .little));
    // A NaN is 0.
    made.setParts(0, 0, 0, 1, .{ std.math.nan(f32), std.math.nan(f32), std.math.nan(f32), std.math.nan(f32) });
    try testing.expectEqual([4]i64{ 0, 0, 0, 0 }, made.wholesAt(0, 0, 0, 1));
    // A sample's colour, the nearest of 255 times each over 1023 and the
    // alpha over 3: 256 is 63.81 to 64, and 2 of 3 is 170.
    try testing.expectEqual(@as(u32, 0xAAFF_0040), made.colorAt(0, 0, 0, 0));
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), made.colorAt(0, 0, 1, 0));
    const nearest = texture.Sampling{ .format = .rgb10a2, .filter = .nearest, .address = .clamp };
    try testing.expectEqual(@as(u32, 0xAAFF_0040), sampleAt(nearest, &made, 0, 1.0 / 8.0, 1.0 / 8.0));
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), sampleAt(nearest, &made, 0, 3.0 / 8.0, 1.0 / 8.0));

    @memset(&memory, 0);
    var whole = try Texture.init(.rgb10a2u, 4, 4, 1, @ptrCast(&memory));
    whole.setWholes(0, 0, 0, 0, .{ 2000, -5, 7, 9 });
    try testing.expectEqual([4]i64{ 1023, 0, 7, 3 }, whole.wholesAt(0, 0, 0, 0));
    try testing.expectEqual([4]f32{ 1023, 0, 7, 3 }, whole.partsAt(0, 0, 0, 0));
    whole.texelsAt(0, 0, 0, 0, &back);
    try testing.expectEqual(@as(u32, 1023 | 7 << 20 | 3 << 30), std.mem.readInt(u32, &back, .little));
    // A float written as the nearest whole number.
    whole.setParts(0, 0, 1, 0, .{ 511.6, 2, 1023, 1 });
    try testing.expectEqual([4]i64{ 512, 2, 1023, 1 }, whole.wholesAt(0, 0, 1, 0));
    // Sampled as what each number stands for: nothing, or at the full.
    try testing.expectEqual(@as(u32, 0xFFFF_00FF), whole.colorAt(0, 0, 0, 0));
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), whole.colorAt(0, 0, 1, 0));
}

/// A texture of `layers` layers, 4 x 4 with `levels` levels each: every
/// texel of a level of a layer the colour `stackedColor` gives it.
fn stacked(memory: []u64, layers: u32, levels: u32) !Texture {
    var made = try Texture.init(.rgba8888, 4, 4, levels, @ptrCast(memory.ptr));
    made.layer_count = layers;
    made.layer_bytes = @intCast(try Texture.bytes(.rgba8888, 4, 4, levels));
    for (0..layers) |layer| for (0..levels) |lod| {
        for (0..made.height(@intCast(lod))) |y| for (0..made.width(@intCast(lod))) |x| {
            made.putLayer(@intCast(layer), @intCast(lod), @intCast(x), @intCast(y), stackedColor(@intCast(layer), @intCast(lod)));
        };
    };
    return made;
}

/// Sixteen apart in red for the layer and sixty-four in green for the
/// level, so that a mix of two of them is told from either.
fn stackedColor(layer: u32, lod: u32) u32 {
    return 0xFF00_0000 | (layer * 16) << 16 | (lod * 64) << 8;
}

test "a 3D texture's levels are each slice's own, half the slices at each" {
    // Six slices of 4 x 4 with two levels: a level of a slice lies where
    // that layer's own level lies, so the layout is the layered one.
    var memory: [6 * 32]u64 = undefined;
    var made = try stacked(&memory, 6, 2);
    try testing.expectEqual(@as(u32, 6), made.slicesAt(0));
    try testing.expectEqual(@as(u32, 3), made.slicesAt(1));
    // Never below one, as Vulkan has a 3D image's depth.
    try testing.expectEqual(@as(u32, 1), made.slicesAt(4));

    const nearest = texture.Sampling{ .filter = .nearest, .address = .clamp };
    // r runs 0 to 1 across the slices the level has: a sixth each at the
    // first level, and a third each at the second.
    try testing.expectEqual(stackedColor(0, 0), made.sampleVolume(nearest, 0, 0.5, 0.5, 0.05));
    try testing.expectEqual(stackedColor(3, 0), made.sampleVolume(nearest, 0, 0.5, 0.5, 0.6));
    try testing.expectEqual(stackedColor(5, 0), made.sampleVolume(nearest, 0, 0.5, 0.5, 0.95));
    try testing.expectEqual(stackedColor(0, 1), made.sampleVolume(nearest, 1, 0.5, 0.5, 0.2));
    try testing.expectEqual(stackedColor(2, 1), made.sampleVolume(nearest, 1, 0.5, 0.5, 0.95));
    // Past either end, held at the edge slice.
    try testing.expectEqual(stackedColor(0, 0), made.sampleVolume(nearest, 0, 0.5, 0.5, -1));
    try testing.expectEqual(stackedColor(5, 0), made.sampleVolume(nearest, 0, 0.5, 0.5, 2));

    // A depth that is not a power of two, since 1.46: three slices, whose
    // second level has one.
    var odd_memory: [3 * 32]u64 = undefined;
    var odd = try stacked(&odd_memory, 3, 2);
    try testing.expectEqual(@as(u32, 3), odd.slicesAt(0));
    try testing.expectEqual(@as(u32, 1), odd.slicesAt(1));
    try testing.expectEqual(stackedColor(2, 0), odd.sampleVolume(nearest, 0, 0.5, 0.5, 0.9));
    try testing.expectEqual(stackedColor(0, 1), odd.sampleVolume(nearest, 1, 0.5, 0.5, 0.9));
    // Bilinear mixes the two slices round the point, each slice of one
    // colour: a third of the way through three slices is the middle of the
    // first two, half of each - a red of 8 between 0 and 16.
    const smooth = texture.Sampling{ .filter = .bilinear, .address = .clamp };
    try testing.expectEqual(@as(u32, 0xFF08_0000), odd.sampleVolume(smooth, 0, 0.5, 0.5, 1.0 / 3.0));
}

test "an array of cubes: a cube of it by its number, and a face of that cube" {
    // Twelve faces - two cubes - told apart by the colour of each.
    var memory: [12 * 16]u64 = undefined;
    var made = try stacked(&memory, 12, 1);
    // Which cube: rounded to the nearest, held inside the array, and told
    // as that cube's first face.
    try testing.expectEqual(@as(u32, 0), made.cubeNear(0));
    try testing.expectEqual(@as(u32, 0), made.cubeNear(0.4));
    try testing.expectEqual(@as(u32, 6), made.cubeNear(1.2));
    try testing.expectEqual(@as(u32, 6), made.cubeNear(7));
    try testing.expectEqual(@as(u32, 0), made.cubeNear(-3));

    const nearest = texture.Sampling{ .filter = .nearest, .address = .clamp };
    // Face 0 is +x and face 3 is -y: of the second cube they are the
    // seventh and the tenth layer.
    try testing.expectEqual(stackedColor(0, 0), made.sampleCubeIn(nearest, 0, 0, 1, 0, 0));
    try testing.expectEqual(stackedColor(3, 0), made.sampleCubeIn(nearest, 0, 0, 0, -1, 0));
    try testing.expectEqual(stackedColor(6, 0), made.sampleCubeIn(nearest, 6, 0, 1, 0, 0));
    try testing.expectEqual(stackedColor(9, 0), made.sampleCubeIn(nearest, 6, 0, 0, -1, 0));
    // One cube on its own is the first of them.
    try testing.expectEqual(stackedColor(0, 0), made.sampleCube(nearest, 0, 1, 0, 0));
}

test "a texel kept smaller than its colour: one word of 8888, and one byte of red" {
    // The same picture in all three: 8888 spread over 64 bits, 8888 in the
    // 32 of its word, and the red alone in one byte.
    const across = 8;
    const down = 4;
    var picture: [across * down]u32 = undefined;
    for (0..down) |y| for (0..across) |x| {
        picture[y * across + x] = texelAt(@intCast(x), @intCast(y));
    };

    // A level takes what its texels take: half of the spread one for a
    // word a texel, an eighth for a byte.
    try testing.expectEqual(@as(usize, 32 * 8), try Texture.bytes(.rgba8888, 8, 4, 1));
    try testing.expectEqual(@as(usize, 32 * 4), try Texture.bytes(.argb8888, 8, 4, 1));
    try testing.expectEqual(@as(usize, 32), try Texture.bytes(.r8, 8, 4, 1));

    var spread_memory: [32]u64 = undefined;
    var packed_memory: [32]u32 = undefined;
    var red_memory: [32]u8 = undefined;
    var spread_out = try Texture.init(.rgba8888, across, down, 1, @ptrCast(&spread_memory));
    var in_words = try Texture.init(.argb8888, across, down, 1, @ptrCast(&packed_memory));
    var in_bytes = try Texture.init(.r8, across, down, 1, @ptrCast(&red_memory));
    spread_out.load(0, @ptrCast(&picture), across * 4);
    in_words.load(0, @ptrCast(&picture), across * 4);
    for (0..down) |y| for (0..across) |x| {
        in_bytes.put(0, @intCast(x), @intCast(y), picture[y * across + x] >> 16 & 0xFF);
    };

    // The texels lie in the same places, counted in their own sizes, and
    // read as the same colours - the one-byte one as red alone, with a
    // green and a blue of 0 and the whole alpha, the way Vulkan reads
    // R8_UNORM.
    for (0..down) |y| for (0..across) |x| {
        const want = picture[y * across + x];
        try testing.expectEqual(spread_out.index(0, @intCast(x), @intCast(y)), in_words.index(0, @intCast(x), @intCast(y)));
        try testing.expectEqual(spread_out.index(0, @intCast(x), @intCast(y)), in_bytes.index(0, @intCast(x), @intCast(y)));
        try testing.expectEqual(want, in_words.colorAt(0, 0, @intCast(x), @intCast(y)));
        try testing.expectEqual(0xFF00_0000 | (want & 0x00FF_0000), in_bytes.colorAt(0, 0, @intCast(x), @intCast(y)));
    };

    // Sampled by the fast path, each format's own: the same colours as the
    // spread one reads, red alone where red alone is kept.
    const nearest = texture.Sampling{ .filter = .nearest, .address = .clamp };
    const packed_nearest = texture.Sampling{ .filter = .nearest, .address = .clamp, .format = .argb8888 };
    const red_nearest = texture.Sampling{ .filter = .nearest, .address = .clamp, .format = .r8 };
    for (0..down) |y| for (0..across) |x| {
        const u = (@as(f32, @floatFromInt(x)) + 0.5) / across;
        const v = (@as(f32, @floatFromInt(y)) + 0.5) / down;
        const want = picture[y * across + x];
        try testing.expectEqual(want, sampleAt(nearest, &spread_out, 0, u, v));
        try testing.expectEqual(want, sampleAt(packed_nearest, &in_words, 0, u, v));
        try testing.expectEqual(0xFF00_0000 | (want & 0x00FF_0000), sampleAt(red_nearest, &in_bytes, 0, u, v));
    };

    // And filtered, which is where the spread is done rather than read:
    // the word a texel reads what the spread one reads, everywhere.
    const smooth = texture.Sampling{ .filter = .bilinear, .address = .wrap };
    const packed_smooth = texture.Sampling{ .filter = .bilinear, .address = .wrap, .format = .argb8888 };
    const red_smooth = texture.Sampling{ .filter = .bilinear, .address = .wrap, .format = .r8 };
    var at: u32 = 0;
    while (at < 64) : (at += 1) {
        const u = @as(f32, @floatFromInt(at)) / 64 + 0.013;
        const v = @as(f32, @floatFromInt(at % 17)) / 17 - 0.21;
        const mixed = sampleAt(smooth, &spread_out, 0, u, v);
        try testing.expectEqual(mixed, sampleAt(packed_smooth, &in_words, 0, u, v));
        // Red alone mixes to the same red: the other channels are 0.
        try testing.expectEqual(0xFF00_0000 | (mixed & 0x00FF_0000), sampleAt(red_smooth, &in_bytes, 0, u, v));
    }

    // A colour written through either, as a storage image is written: the
    // word takes all of it, the byte its red.
    in_words.setColor(0, 0, 1, 1, 0x8012_3456);
    in_bytes.setColor(0, 0, 1, 1, 0x8012_3456);
    try testing.expectEqual(@as(u32, 0x8012_3456), in_words.colorAt(0, 0, 1, 1));
    try testing.expectEqual(@as(u32, 0xFF12_0000), in_bytes.colorAt(0, 0, 1, 1));
}

test "a depth of 24 bits: kept in the top of its word, the byte below left alone, compared at all 24 bits and read as a grey of the top 8 (since 1.222)" {
    const side = 4;
    var words: [side * side]u32 = undefined;
    // A stencil in each low byte, and depths one 24-bit step apart on
    // either side: no 16-bit depth tells 0x200000 from 0x200001.
    for (0..side) |y| for (0..side) |x| {
        const depth: u32 = if (x < side / 2) 0x20_0000 else 0x20_0001;
        words[y * side + x] = depth << 8 | @as(u32, @intCast(y * side + x));
    };
    var made = Texture.linear(.d24, side, side, side * 4, @ptrCast(&words));
    try testing.expect(texture.Format.d24.depth());
    try testing.expectEqual(@as(u32, 4), texture.Format.d24.bytes());
    try testing.expectEqual(@as(u32, 0x20_0001), made.peekLayer(0, 0, 3, 1));
    // A texel put is the 24 bits, and the stencil beside it stays.
    made.putLayer(0, 0, 1, 2, 0xAB_CDEF);
    try testing.expectEqual(@as(u32, 0xABCD_EF00 | 9), words[2 * side + 1]);
    made.putLayer(0, 0, 1, 2, 0x20_0000);

    const white: u32 = 0xFFFF_FFFF;
    const black: u32 = 0xFF00_0000;
    var sampler = texture.Sampler{ .mag_filter = .nearest, .min_filter = .nearest, .compare = .less };
    // Half a step above the nearer of the two: nearer than the right
    // half's, and farther than the left's.
    const between: f32 = @floatCast((0x20_0000 + 0.5) / @as(f64, 0xFF_FFFF));
    try testing.expectEqual(white, texture.sampleBy(&made, &sampler, 0, .{ .u = 0.8, .v = 0.5, .reference = between }));
    try testing.expectEqual(black, texture.sampleBy(&made, &sampler, 0, .{ .u = 0.2, .v = 0.5, .reference = between }));
    sampler.compare = .greater;
    try testing.expectEqual(white, texture.sampleBy(&made, &sampler, 0, .{ .u = 0.2, .v = 0.5, .reference = between }));

    // Read as a colour, a grey of its top 8 bits; the furthest is white.
    try testing.expectEqual(@as(u32, 0xFF20_2020), made.colorAt(0, 0, 0, 0));
    made.putLayer(0, 0, 0, 0, 0xFF_FFFF);
    try testing.expectEqual(white, made.colorAt(0, 0, 0, 0));
}

test "a gather reads the four texels a bilinear sample would mix, red (i0, j1), green (i1, j1), blue (i1, j0) and alpha (i0, j0), one channel of each, at the offset and wrapped, or each compared (since facet 1.268)" {
    // Red 0x10 x + y, green 0x10 y + x, blue 0x80 | x, alpha 0xF0 | y:
    // each texel its own red and green.
    var texels: [64 * 8]u8 align(8) = @splat(0);
    var made = try Texture.init(.argb8888, 8, 8, 1, &texels);
    for (0..8) |y| for (0..8) |x| {
        const u: u32 = @intCast(x);
        const v: u32 = @intCast(y);
        made.setColor(0, 0, u, v, (0xF0 | v) << 24 | (0x10 * u + v) << 16 | (0x10 * v + u) << 8 | (0x80 | u));
    };
    const sampler = Sampler{};
    // At (2.8, 5.1) in texels: i0 2, i1 3, j0 4, j1 5.
    const point = Point{ .u = 2.8 / 8.0, .v = 5.1 / 8.0 };
    try testing.expectEqual(@as(u32, 0x2425_3534), texture.gatherBy(&made, &sampler, 0, point, 0));
    try testing.expectEqual(@as(u32, 0x4252_5343), texture.gatherBy(&made, &sampler, 0, point, 1));
    try testing.expectEqual(@as(u32, 0x8282_8383), texture.gatherBy(&made, &sampler, 0, point, 2));
    try testing.expectEqual(@as(u32, 0xF4F5_F5F4), texture.gatherBy(&made, &sampler, 0, point, 3));
    // (1, -2) texels away: i0 3, j0 2.
    var moved = point;
    moved.offset = .{ 1, -2 };
    try testing.expectEqual(@as(u32, 0x3233_4342), texture.gatherBy(&made, &sampler, 0, moved, 0));
    // Past the left edge, repeated: i0 7, i1 0.
    try testing.expectEqual(@as(u32, 0x7475_0504), texture.gatherBy(&made, &sampler, 0, .{ .u = 0.2 / 8.0, .v = 5.1 / 8.0 }, 0));
    // Compared, less: the reference below a texel's red passes.
    const compared = Sampler{ .compare = .less };
    var referred = point;
    referred.reference = @as(f32, 0x30) / 255.0;
    try testing.expectEqual(@as(u32, 0x0000_FFFF), texture.gatherBy(&made, &compared, 0, referred, 0));
}

test "a level of detail query gives the level a sample would read and the level of detail, the sampler's bias in both, the level held to its clamp and the texture's levels, the nearest of two the even one (since facet 1.269)" {
    var texels: [32768]u8 align(8) = undefined;
    try testing.expect(try Texture.bytes(.argb8888, 64, 64, 7) <= texels.len);
    const made = try Texture.init(.argb8888, 64, 64, 7, &texels);
    const mixed = Sampler{ .mipmap = .linear };
    // Four texels a pixel along u: level 2; a quarter of one: -2, which
    // reads the first level.
    try testing.expectEqual([2]f32{ 2, 2 }, texture.lodBy(&made, &mixed, .{ .u = 0.5, .v = 0.5, .du_dx = 4.0 / 64.0 }));
    try testing.expectEqual([2]f32{ 0, -2 }, texture.lodBy(&made, &mixed, .{ .u = 0.5, .v = 0.5, .dv_dy = 0.25 / 64.0 }));
    // The longer of the two axes; past the last level, the last.
    try testing.expectEqual([2]f32{ 3, 3 }, texture.lodBy(&made, &mixed, .{ .u = 0.5, .v = 0.5, .du_dx = 2.0 / 64.0, .du_dy = 8.0 / 64.0 }));
    try testing.expectEqual([2]f32{ 6, 10 }, texture.lodBy(&made, &mixed, .{ .u = 0.5, .v = 0.5, .du_dx = 1024.0 / 64.0 }));
    // A point that does not move: -inf.
    const still = texture.lodBy(&made, &mixed, .{ .u = 0.5, .v = 0.5 });
    try testing.expectEqual(@as(f32, 0), still[0]);
    try testing.expect(std.math.isNegativeInf(still[1]));
    // The bias in both, the level held to 1 and 2.5.
    const shifted = Sampler{ .mipmap = .linear, .lod_bias = 1.5, .min_lod = 1, .max_lod = 2.5 };
    try testing.expectEqual([2]f32{ 2.5, 3.5 }, texture.lodBy(&made, &shifted, .{ .u = 0.5, .v = 0.5, .du_dx = 4.0 / 64.0 }));
    try testing.expectEqual([2]f32{ 1, -1.5 }, texture.lodBy(&made, &shifted, .{ .u = 0.5, .v = 0.5, .du_dx = 0.125 / 64.0 }));
    // The nearest level: 1.5 is 2 and 2.5 is 2 as well.
    const nearest = Sampler{ .lod_bias = 0.5 };
    try testing.expectEqual([2]f32{ 2, 1.5 }, texture.lodBy(&made, &nearest, .{ .u = 0.5, .v = 0.5, .du_dx = 2.0 / 64.0 }));
    try testing.expectEqual([2]f32{ 2, 2.5 }, texture.lodBy(&made, &nearest, .{ .u = 0.5, .v = 0.5, .du_dx = 4.0 / 64.0 }));
    try testing.expectEqual([2]f32{ 3, 3.25 }, texture.lodBy(&made, &Sampler{ .lod_bias = -0.75 }, .{ .u = 0.5, .v = 0.5, .du_dx = 16.0 / 64.0 }));
    // Anisotropic: four samples along 8 texels, at the level of 2.
    const spreading = Sampler{ .mipmap = .linear, .anisotropy = 4 };
    try testing.expectEqual([2]f32{ 1, 1 }, texture.lodBy(&made, &spreading, .{ .u = 0.5, .v = 0.5, .du_dx = 8.0 / 64.0, .dv_dy = 2.0 / 64.0 }));
}

test "an atomic on a texel of R32_UINT or R32_SINT gives the word it held and leaves what each operation makes, a compare-exchange only where the word was the comparator; a texel past the texture, or one of another format, is left alone and reads 0 (since facet 1.284)" {
    var words: [4 * 4]u32 align(8) = @splat(0);
    var made = try Texture.init(.r32u, 4, 4, 1, @ptrCast(&words));
    made.setWholes(0, 0, 1, 2, .{ 0x0000_00F0, 0, 0, 0 });
    const cases = [_]struct { op: texture.Atomic, value: u32, after: u32 }{
        .{ .op = .add, .value = 0x10, .after = 0x100 },
        .{ .op = .add, .value = 0xFFFF_FFFF, .after = 0xFF },
        .{ .op = .umin, .value = 0x80, .after = 0x80 },
        .{ .op = .umax, .value = 0xFFFF_FF00, .after = 0xFFFF_FF00 },
        // Signed, 0xFFFF_FF00 is -256: the smaller and the larger.
        .{ .op = .smin, .value = 5, .after = 0xFFFF_FF00 },
        .{ .op = .smax, .value = 5, .after = 5 },
        .{ .op = .@"or", .value = 0xA0, .after = 0xA5 },
        .{ .op = .@"and", .value = 0x0F, .after = 0x05 },
        .{ .op = .xor, .value = 0xFF, .after = 0xFA },
        .{ .op = .exchange, .value = 0x1234, .after = 0x1234 },
    };
    var before: u32 = 0xF0;
    for (cases) |each| {
        try testing.expectEqual(before, made.atomicAt(0, 0, 1, 2, each.op, each.value, 0));
        try testing.expectEqual(@as(i64, each.after), made.wholesAt(0, 0, 1, 2)[0]);
        before = each.after;
    }
    // Not the comparator: the word stays.
    try testing.expectEqual(@as(u32, 0x1234), made.atomicAt(0, 0, 1, 2, .compare_exchange, 7, 0x99));
    try testing.expectEqual(@as(i64, 0x1234), made.wholesAt(0, 0, 1, 2)[0]);
    try testing.expectEqual(@as(u32, 0x1234), made.atomicAt(0, 0, 1, 2, .compare_exchange, 7, 0x1234));
    try testing.expectEqual(@as(i64, 7), made.wholesAt(0, 0, 1, 2)[0]);
    // No other texel touched, and one past the edge left alone.
    try testing.expectEqual(@as(u32, 0), made.atomicAt(0, 0, 4, 0, .add, 1, 0));
    for (0..4) |y| for (0..4) |x| {
        if (x == 1 and y == 2) continue;
        try testing.expectEqual(@as(i64, 0), made.wholesAt(0, 0, @intCast(x), @intCast(y))[0]);
    };
    // R32_SINT's word the same; Rg32ui's two words none.
    made.format = .r32i;
    try testing.expectEqual(@as(u32, 7), made.atomicAt(0, 0, 1, 2, .smin, @bitCast(@as(i32, -3)), 0));
    try testing.expectEqual(@as(i64, -3), made.wholesAt(0, 0, 1, 2)[0]);
    made.format = .rg32u;
    try testing.expectEqual(@as(u32, 0), made.atomicAt(0, 0, 0, 0, .add, 1, 0));
    try testing.expectEqual(@as(u32, 0), words[0]);
}

test "an atomic on a texel of a storage texel buffer of R32_UINT or R32_SINT gives the word it held and changes it; nothing on another format, a buffer only read, or a texel past the last (since facet 1.284)" {
    const Texels = @import("sdk").facet.shader.Texels;
    var four: [4]u32 = .{ 5, 0xFFFF_FFF0, 7, 9 };
    var held = Texels{ .bytes = @ptrCast(&four), .count = 3, .format = .r32u, .writable = true };
    try testing.expectEqual(@as(u32, 5), held.atomicAt(0, .add, 3, 0));
    try testing.expectEqual(@as(u32, 8), four[0]);
    try testing.expectEqual(@as(u32, 0xFFFF_FFF0), held.atomicAt(1, .umin, 4, 0));
    try testing.expectEqual(@as(u32, 4), four[1]);
    // Signed: -16 is the smaller of the two.
    held.format = .r32i;
    four[1] = @bitCast(@as(i32, -16));
    try testing.expectEqual(@as(u32, @bitCast(@as(i32, -16))), held.atomicAt(1, .smax, 4, 0));
    try testing.expectEqual(@as(u32, 4), four[1]);
    try testing.expectEqual(@as(u32, 7), held.atomicAt(2, .compare_exchange, 1, 7));
    try testing.expectEqual(@as(u32, 1), four[2]);
    // Past the last texel: the fourth word is not the buffer's.
    try testing.expectEqual(@as(u32, 0), held.atomicAt(3, .add, 1, 0));
    try testing.expectEqual(@as(u32, 9), four[3]);
    // Of another format, or only read: left alone.
    held.format = .rgba8888;
    try testing.expectEqual(@as(u32, 0), held.atomicAt(0, .add, 1, 0));
    held.format = .r32u;
    held.writable = false;
    try testing.expectEqual(@as(u32, 0), held.atomicAt(0, .add, 1, 0));
    try testing.expectEqual(@as(u32, 8), four[0]);
}

test "a varying decorated Centroid is placed at the pixel's centre where every sample is left, else at its lowest numbered sample left; with none, at the centre where the pipeline's sample mask has every sample or none, else at its lowest numbered; at one sample a pixel at the centre (since facet 1.285)" {
    // llvmpipe's calc_centroid_offsets and its nonecovered_pos
    // (lp_bld_interp.c:190-257, :870-920).
    const sdk_shader = @import("sdk").facet.shader;
    const at = sdk_shader.sample_offsets;
    // Bit 4s + i sample s of pixel i. Pixel 0 every sample, 1 samples 1
    // and 3, 2 sample 2, 3 none; then pixel 0 sample 3 alone.
    const tested = [2]u16{ 0x1111 | (1 << 5 | 1 << 13) | 1 << 10, 1 << 12 };
    var fragments = sdk_shader.Fragments{ .quads = undefined, .count = 2, .colors = undefined, .planes = undefined, .plane_count = 0, .x = 0, .y = 0, .exact = true, .resources = undefined, .tested = &tested };
    const first = fragments.centroidOffsets(0);
    try testing.expectEqual([2]f32{ 0, 0 }, first[0]);
    try testing.expectEqual(at[1], first[1]);
    try testing.expectEqual(at[2], first[2]);
    try testing.expectEqual([2]f32{ 0, 0 }, first[3]);
    try testing.expectEqual(at[3], fragments.centroidOffsets(1)[0]);
    // A pixel with none: the pipeline's mask of samples 1 and 2 says
    // sample 1; of all four, or of none, the centre.
    fragments.pipeline_sample_mask = 0b0110;
    try testing.expectEqual(at[1], fragments.centroidOffsets(0)[3]);
    try testing.expectEqual(at[1], fragments.centroidOffsets(1)[1]);
    fragments.pipeline_sample_mask = 0;
    try testing.expectEqual([2]f32{ 0, 0 }, fragments.centroidOffsets(0)[3]);
    // At one sample a pixel there is nothing tested.
    fragments.tested = null;
    for (fragments.centroidOffsets(0)) |each| try testing.expectEqual([2]f32{ 0, 0 }, each);

    // A plane taken at each pixel's offset, as llvmpipe adds it to the
    // pixel's place: 1 + 2x + 3y at the quad at (2, 4).
    const planes = [1]sdk_shader.Plane{.{ .origin = 1, .dx = 2, .dy = 3 }};
    fragments.planes = &planes;
    fragments.plane_count = 1;
    var rows = sdk_shader.Rows(1).of(&fragments);
    const offsets = [4][2]f32{ .{ 0, 0 }, at[1], at[2], at[3] };
    const values: [4]f32 = rows.atOffsets(.{ .x = 2, .y = 4, .covered = 0xF, .kept = 0xF }, offsets)[0];
    const places = [4][2]f32{ .{ 2, 4 }, .{ 3, 4 }, .{ 2, 5 }, .{ 3, 5 } };
    for (places, offsets, 0..) |place, offset, i| {
        try testing.expectApproxEqAbs(1 + 2 * (place[0] + offset[0]) + 3 * (place[1] + offset[1]), values[i], 1e-5);
    }
}
