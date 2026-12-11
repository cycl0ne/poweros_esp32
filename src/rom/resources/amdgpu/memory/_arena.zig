// SPDX-License-Identifier: MPL-2.0
//! The part of the device's own memory the resource hands out, and what
//! of it is handed out: a list of pieces in the order of their places,
//! each found first fit.
//!
//! **Which part.** The device's memory is a part of the machine's that
//! its firmware set aside, and the firmware keeps two pieces of it: the
//! screen it lit, at the bottom - 14 MiB on a 2560 x 1440 screen, 32 MiB
//! on one of 3840 x 2160 - and a region of its own at the top, whose size
//! is in the video firmware's tables and whose last 64 KiB hold the table
//! of blocks. Those tables are not read, so the bottom and the top 64 MiB
//! are both left alone and what is handed out is between them; a device
//! with too little memory for that has nothing handed out.
//!
//! **The list** holds at most `max_pieces`, so a driver keeps few and
//! large: a ring, the buffers of the work under way.
//!
//! **What is free** is the gaps between the pieces, in whole pages:
//! all of them (`free`), the largest (`largest`) - nothing once the list
//! is full - and the part handed out of (`total`).

/// The bottom and the top of the device's memory that are left alone.
pub const kept_bottom: u64 = 64 * 1024 * 1024;
pub const kept_top: u64 = 64 * 1024 * 1024;

/// The most pieces handed out at a time.
pub const max_pieces = 64;

/// The smallest step a piece starts on: a page, which no block asks less
/// than.
pub const least_alignment: u32 = 4096;

/// A piece handed out: where it starts in the device's memory, and how
/// long it is.
pub const Piece = extern struct {
    offset: u64 align(4) = 0,
    bytes: u64 align(4) = 0,
};

/// What is handed out of `start` .. `end`, offsets into the device's
/// memory; `end` 0 where there is nothing to hand out.
pub const Arena = extern struct {
    start: u64 align(4) = 0,
    end: u64 align(4) = 0,
    count: u32 = 0,
    pieces: [max_pieces]Piece = @splat(.{}),
};

/// The arena for a device with `memory_bytes` of memory: what lies
/// between the kept bottom and top, or nothing.
pub fn of(memory_bytes: u64) Arena {
    if (memory_bytes <= kept_bottom + kept_top) return .{};
    return .{ .start = kept_bottom, .end = memory_bytes - kept_top };
}

fn alignUp(at: u64, alignment: u64) u64 {
    return (at + alignment - 1) & ~(alignment - 1);
}

/// `bytes` placed on a multiple of `alignment` (a power of two, raised to
/// a page) in the first gap that holds them: its offset, or null where
/// none does, the list is full, or the alignment is no power of two.
pub fn place(arena: *Arena, bytes: u64, alignment: u32) ?u64 {
    if (bytes == 0 or arena.end == 0 or arena.count >= max_pieces) return null;
    if (alignment == 0 or alignment & (alignment - 1) != 0) return null;
    const step: u64 = @max(alignment, least_alignment);
    const length = alignUp(bytes, least_alignment);

    var index: u32 = 0;
    var from = arena.start;
    while (true) : (index += 1) {
        const until = if (index < arena.count) arena.pieces[index].offset else arena.end;
        const at = alignUp(from, step);
        if (at + length <= until) {
            // Into the list at `index`, the later ones moved up one.
            var later = arena.count;
            while (later > index) : (later -= 1) arena.pieces[later] = arena.pieces[later - 1];
            arena.pieces[index] = .{ .offset = at, .bytes = length };
            arena.count += 1;
            return at;
        }
        if (index >= arena.count) return null;
        from = arena.pieces[index].offset + arena.pieces[index].bytes;
    }
}

/// The gap before the `index`th piece - after the last, for `count` -
/// in whole pages.
fn gapAt(arena: *const Arena, index: u32) u64 {
    const from = if (index == 0) arena.start else arena.pieces[index - 1].offset + arena.pieces[index - 1].bytes;
    const until = if (index < arena.count) arena.pieces[index].offset else arena.end;
    const first = alignUp(from, least_alignment);
    const last = until & ~@as(u64, least_alignment - 1);
    return if (last > first) last - first else 0;
}

/// The bytes free between the pieces, in all: 0 where nothing can be
/// handed out.
pub fn free(arena: *const Arena) u64 {
    if (arena.end == 0 or arena.count >= max_pieces) return 0;
    var bytes: u64 = 0;
    var index: u32 = 0;
    while (index <= arena.count) : (index += 1) bytes += gapAt(arena, index);
    return bytes;
}

/// The largest gap between the pieces: what one piece, or several one
/// after the other, can have; 0 where nothing can be handed out.
pub fn largest(arena: *const Arena) u64 {
    if (arena.end == 0 or arena.count >= max_pieces) return 0;
    var bytes: u64 = 0;
    var index: u32 = 0;
    while (index <= arena.count) : (index += 1) bytes = @max(bytes, gapAt(arena, index));
    return bytes;
}

/// The bytes the arena hands out of, free or not.
pub fn total(arena: *const Arena) u64 {
    return arena.end - arena.start;
}

/// The piece at `offset` taken off the list: false where none starts
/// there.
pub fn remove(arena: *Arena, offset: u64) bool {
    var index: u32 = 0;
    while (index < arena.count) : (index += 1) {
        if (arena.pieces[index].offset != offset) continue;
        var later = index;
        while (later + 1 < arena.count) : (later += 1) arena.pieces[later] = arena.pieces[later + 1];
        arena.count -= 1;
        arena.pieces[arena.count] = .{};
        return true;
    }
    return false;
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "pieces go first fit between the kept bottom and top, on their alignment" {
    const mib = 1024 * 1024;
    var arena = of(512 * mib);
    try testing.expectEqual(@as(u64, 64 * mib), arena.start);
    try testing.expectEqual(@as(u64, 448 * mib), arena.end);

    const ring = place(&arena, 16 * 1024, 4096).?;
    try testing.expectEqual(@as(u64, 64 * mib), ring);
    // A small piece is a page, and the next starts past it on its own
    // alignment.
    const small = place(&arena, 100, 256).?;
    try testing.expectEqual(@as(u64, 64 * mib + 16 * 1024), small);
    const big = place(&arena, 3 * mib, 2 * mib).?;
    try testing.expectEqual(@as(u64, 66 * mib), big);

    // A gap given back is found again by a piece that fits it.
    try testing.expect(remove(&arena, ring));
    try testing.expect(!remove(&arena, ring));
    try testing.expectEqual(ring, place(&arena, 8 * 1024, 4096).?);
    try testing.expectEqual(@as(u32, 3), arena.count);

    // What does not fit is refused, and so is an alignment that is no
    // power of two.
    try testing.expect(place(&arena, 400 * mib, 4096) == null);
    try testing.expect(place(&arena, 4096, 3000) == null);
    try testing.expect(place(&arena, 0, 4096) == null);
}

test "a device with too little memory has nothing handed out" {
    var arena = of(128 * 1024 * 1024);
    try testing.expectEqual(@as(u64, 0), arena.end);
    try testing.expect(place(&arena, 4096, 4096) == null);
    try testing.expectEqual(@as(u64, 0), free(&arena));
    try testing.expectEqual(@as(u64, 0), largest(&arena));
    try testing.expectEqual(@as(u64, 0), total(&arena));
}

test "the list holds so many pieces and no more" {
    var arena = of(512 * 1024 * 1024);
    var made: u32 = 0;
    while (place(&arena, 4096, 4096) != null) made += 1;
    try testing.expectEqual(@as(u32, max_pieces), made);
    // Nothing more is handed out, free as the rest is.
    try testing.expectEqual(@as(u64, 0), free(&arena));
    try testing.expectEqual(@as(u64, 0), largest(&arena));
    try testing.expectEqual(@as(u64, 384 * 1024 * 1024), total(&arena));
}

test "what is free: the gaps in all, the largest, and all the arena holds" {
    const mib = 1024 * 1024;
    var arena = of(512 * mib);
    try testing.expectEqual(@as(u64, 384 * mib), free(&arena));
    try testing.expectEqual(@as(u64, 384 * mib), largest(&arena));
    try testing.expectEqual(@as(u64, 384 * mib), total(&arena));

    // A page at the bottom, three MiB on two MiB's step: the gap the step
    // left, and the rest above.
    _ = place(&arena, 100, 4096).?;
    _ = place(&arena, 3 * mib, 2 * mib).?;
    try testing.expectEqual(@as(u64, 2 * mib - 4096 + 379 * mib), free(&arena));
    try testing.expectEqual(@as(u64, 379 * mib), largest(&arena));
    try testing.expectEqual(@as(u64, 384 * mib), total(&arena));

    // Pieces whose pages add up to the largest gap all fit in it, one
    // after the other: nothing is left.
    arena = of(512 * mib);
    var handed: u64 = 0;
    for ([_]u64{ 300 * mib, 8192, 51 * mib, 128 * 1024 }) |bytes| {
        _ = place(&arena, bytes, 4096).?;
        handed += bytes;
    }
    const last = place(&arena, 384 * mib - handed, 4096).?;
    try testing.expectEqual(@as(u64, 0), largest(&arena));
    try testing.expectEqual(@as(u64, 0), free(&arena));
    try testing.expect(place(&arena, 4096, 4096) == null);
    // A piece given back is free again.
    try testing.expect(remove(&arena, last));
    try testing.expectEqual(384 * mib - handed, largest(&arena));
}
