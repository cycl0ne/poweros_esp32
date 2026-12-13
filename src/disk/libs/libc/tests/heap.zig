// SPDX-License-Identifier: MIT
//! Host tests of libc.library's heap as a whole (`memory/_heap.zig`):
//! many blocks taken, grown, cut and given back in no order, the heap
//! looked through after each round; and what goes back to the system
//! while the library is still open.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const Rig = @import("rig.zig").Rig;
const _heap = @import("../memory/_heap.zig");
const Base = @import("../libc_base.zig").LibCBase;

const testing = std.testing;

fn host_sys() *sdk.interface.exec.ExecBase {
    return @import("host_rom").exec.SysBase.iface();
}

/// The library's own view of the test's base.
fn inner(rig: *Rig) *Base {
    return @ptrCast(@alignCast(rig.lb));
}

/// What a block is filled with: its slot's number and the byte's place.
fn mark(slot: usize, at: usize) u8 {
    return @truncate(slot *% 31 +% at *% 7 +% 1);
}

test "libc: the heap keeps every block's bytes and its own order through blocks taken, resized and freed at random" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const Slot = struct { block: ?[*]u8 = null, size: usize = 0 };
    var slots: [96]Slot = @splat(.{});
    var random = std.Random.DefaultPrng.init(0x1234_5678);
    const r = random.random();
    var live: usize = 0;
    for (0..6000) |round| {
        const slot = r.uintLessThan(usize, slots.len);
        const s = &slots[slot];
        // Mostly small blocks, some of a few KiB, now and then a large
        // one; never more than the rig's exec has.
        const size: usize = switch (r.uintLessThan(u32, 100)) {
            0...69 => r.uintLessThan(usize, 200),
            70...94 => r.uintLessThan(usize, 3000),
            95...98 => 3000 + r.uintLessThan(usize, 9000),
            else => 33_000 + r.uintLessThan(usize, 8000),
        };
        if (s.block) |block| {
            for (block[0..s.size], 0..) |byte, at| try testing.expectEqual(mark(slot, at), byte);
            if (r.boolean() or live + size > 150_000) {
                lb.free(block);
                live -= s.size;
                s.* = .{};
            } else {
                const moved: [*]u8 = @ptrCast(lb.realloc(block, @max(size, 1)) orelse return error.NoMemory);
                const kept = @min(s.size, @max(size, 1));
                for (moved[0..kept], 0..) |byte, at| try testing.expectEqual(mark(slot, at), byte);
                live = live - s.size + @max(size, 1);
                s.* = .{ .block = moved, .size = @max(size, 1) };
                for (moved[0..s.size], 0..) |*byte, at| byte.* = mark(slot, at);
            }
        } else if (live + size <= 150_000) {
            const block: [*]u8 = @ptrCast(if (r.uintLessThan(u32, 10) == 0)
                lb.aligned_alloc(@as(usize, 32) << r.uintLessThan(u3, 6), size)
            else
                lb.malloc(size) orelse return error.NoMemory);
            try testing.expectEqual(@as(usize, 0), @intFromPtr(block) % 16);
            for (block[0..size], 0..) |*byte, at| byte.* = mark(slot, at);
            live += size;
            s.* = .{ .block = block, .size = size };
        }
        if (round % 97 == 0) try testing.expect(_heap.check(inner(&rig), null));
    }
    for (&slots, 0..) |*s, slot| {
        const block = s.block orelse continue;
        for (block[0..s.size], 0..) |byte, at| try testing.expectEqual(mark(slot, at), byte);
        lb.free(block);
    }
    // Nothing is in use, and one empty region at most is kept.
    var in_use: usize = 1;
    try testing.expect(_heap.check(inner(&rig), &in_use));
    try testing.expectEqual(@as(usize, 0), in_use);
    try testing.expect(inner(&rig).heap.held <= 64 * 1024);
    try rig.deinit();
}

test "libc: freed blocks are one with the free ones beside them and are taken again before the system is asked" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // Blocks of 24 bytes, one behind the other, into a second region.
    var blocks: [1500]?*anyopaque = undefined;
    for (&blocks) |*block| block.* = lb.malloc(24) orelse return error.NoMemory;
    const held = inner(&rig).heap.held;
    // A block freed between two free ones is one with them: a request
    // as long as the three together fits where they were.
    lb.free(blocks[700]);
    lb.free(blocks[702]);
    lb.free(blocks[701]);
    blocks[701] = lb.malloc(3 * 24 + 2 * 16) orelse return error.NoMemory;
    try testing.expectEqual(blocks[700].?, blocks[701].?);
    blocks[700] = null;
    blocks[702] = null;
    // Every second one freed leaves holes that fit nothing longer.
    for (blocks, 0..) |block, at| if (at % 2 == 0) lb.free(block);
    try testing.expect(_heap.check(inner(&rig), null));
    // The holes are taken again, and the heap asks the system for
    // nothing.
    for (&blocks, 0..) |*block, at| {
        if (at % 2 != 0 or at == 700 or at == 702) continue;
        block.* = lb.malloc(24) orelse return error.NoMemory;
    }
    try testing.expectEqual(held, inner(&rig).heap.held);
    try testing.expect(_heap.check(inner(&rig), null));
    try rig.deinit();
}

test "libc: realloc grows a block into free bytes behind it, and what a block gives up goes back to the system" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const sys = host_sys();
    // Into the free bytes behind it: the block stays where it is.
    const first: [*]u8 = @ptrCast(lb.malloc(100) orelse return error.NoMemory);
    @memset(first[0..100], 0x5A);
    const grown: [*]u8 = @ptrCast(lb.realloc(first, 5000) orelse return error.NoMemory);
    try testing.expectEqual(first, grown);
    for (grown[0..100]) |byte| try testing.expectEqual(@as(u8, 0x5A), byte);
    // Cut, it leaves room for another block right behind it.
    const cut = lb.realloc(grown, 64) orelse return error.NoMemory;
    try testing.expectEqual(@as(*anyopaque, @ptrCast(grown)), cut);
    const second = lb.malloc(4000) orelse return error.NoMemory;
    try testing.expectEqual(@intFromPtr(cut) + 64 + 16, @intFromPtr(second));

    // A large block is the system's again when it is freed ...
    const before = sys.AvailMem(exec.MEMF_ANY);
    const large: [*]u8 = @ptrCast(lb.malloc(100_000) orelse return error.NoMemory);
    @memset(large[0..100_000], 0x33);
    try testing.expect(sys.AvailMem(exec.MEMF_ANY) <= before - 100_000);
    // ... and already when realloc makes it a small one.
    const small: [*]u8 = @ptrCast(lb.realloc(large, 200) orelse return error.NoMemory);
    for (small[0..200]) |byte| try testing.expectEqual(@as(u8, 0x33), byte);
    try testing.expectEqual(before, sys.AvailMem(exec.MEMF_ANY));
    lb.free(small);
    lb.free(cut);
    lb.free(second);

    // Regions: enough small blocks for a second one; all freed, the
    // second region goes back and the first is kept.
    const one_region = inner(&rig).heap.held;
    var blocks: [80]?*anyopaque = undefined;
    for (&blocks) |*block| block.* = lb.malloc(1000) orelse return error.NoMemory;
    try testing.expect(inner(&rig).heap.held > one_region);
    for (blocks) |block| lb.free(block);
    try testing.expectEqual(one_region, inner(&rig).heap.held);
    try testing.expect(_heap.check(inner(&rig), null));
    try rig.deinit();
}

test "libc: when the system has no 64 KiB in one piece, the heap takes a region just long enough" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // Large blocks until the system has no 40 KiB in one piece left;
    // one between two others given back leaves a hole of that length
    // and nothing longer.
    var eaten: [16]?*anyopaque = @splat(null);
    var count: usize = 0;
    while (count < eaten.len) : (count += 1) {
        eaten[count] = lb.malloc(40_000) orelse break;
    }
    try testing.expect(count >= 3 and count < eaten.len);
    lb.free(eaten[1]);
    eaten[1] = null;
    try testing.expectEqual(@as(usize, 0), inner(&rig).heap.held);
    // A block of the heap's longest class: its region is cut to it.
    const block: [*]u8 = @ptrCast(lb.malloc(30_000) orelse return error.NoMemory);
    @memset(block[0..30_000], 0x77);
    try testing.expect(inner(&rig).heap.held < 40_000);
    try testing.expect(_heap.check(inner(&rig), null));
    lb.free(block);
    for (eaten[0..count]) |large| lb.free(large);
    try rig.deinit();
}
