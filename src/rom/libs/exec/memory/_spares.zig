// SPDX-License-Identifier: MPL-2.0
//! Each core's spares (since exec 1.51): small blocks given back that the
//! core keeps, to hand out again without exec's memory lock.
//!
//! Every AllocMem and FreeMem took exec's memory lock, a spinlock all
//! cores share: with eight cores taking and giving back at once in q35,
//! each call took four and a half times as long as on one core alone
//! (MemBench 1.1's `cores`). Most of what is taken is small and given
//! back soon, at a size that is asked for again.
//!
//! So a core keeps what is given back on it: for each size up to
//! `classes` MEM_BLOCKSIZEs, up to `depth` blocks, as they are - in use to
//! the region, MEMOWNER_SPARE their owner -, and hands the next block of
//! that size out from there. The core's spares have a lock of their own
//! that only the core takes, but for `flush`, with the core's interrupts
//! masked for the few steps it is held: no task is switched away or moved
//! to another core in between, and the core's interrupts cannot come in.
//! A core that has none of a size takes `batch` from the region in one
//! hold of the memory lock; one whose spares of a size are full gives
//! half of them back in one.
//!
//! Only what the region would hand out alike: a block of the first region
//! on the list (`ExecBase.spare_region`), where an AllocMem that asks for
//! no attribute goes first; not private, not walled, not MEMF_REVERSE; and
//! not while memory debugging or the trace is on, which see every block
//! come and go. A block is never changed in its size word here - that is
//! the region's, under its lock, for MEMBF_PREVFREE - only in its owner.
//!
//! The spares are free memory: AvailMem counts them, and AllocMem gives
//! them all back (`flush`) before it asks the memory handlers.

const std = @import("std");
const sdk = @import("sdk");
const exec = @import("../exec.zig");
const _memory = @import("_memory.zig");
const _index = @import("_index.zig");
const _locks = @import("../locks/_locks.zig");
const _interrupt = @import("../interrupt/_interrupt.zig");

const ExecBase = exec.ExecBase;
const MemHeader = sdk.exec.MemHeader;
const MemBlock = sdk.exec.MemBlock;
const MEM_BLOCKSIZE = sdk.exec.MEM_BLOCKSIZE;
const MEMOWNER_SPARE = sdk.exec.MEMOWNER_SPARE;

const wide = @sizeOf(usize) == 8;
/// The sizes kept: a block of 2 to `classes + 1` MEM_BLOCKSIZEs, its
/// MemBlock included - up to 4 KiB asked for on a 64-bit chip (since
/// 1.52; 1 KiB before), 248 bytes on a 32-bit one.
pub const classes = if (wide) 256 else 32;
/// The most of one size a core keeps.
pub const depth = if (wide) 16 else 8;
/// The most a core keeps in all: on a 64-bit chip 1 MiB (since 1.52;
/// 256 KiB before) - a core that hands out every size up to 4 KiB finds
/// one of the size asked for only with that many kept.
pub const cap: usize = if (wide) 1024 * 1024 else 16 * 1024;
/// Taken from the region at once, and given back at once.
pub const batch = depth / 2;

/// One core's spares.
pub const Spares = extern struct {
    /// What they take, MemBlocks included.
    bytes: usize = 0,
    counts: [classes]u8 = @splat(0),
    blocks: [classes][depth]*MemBlock = undefined,
};

/// The size class of a block taking `whole` bytes, or null for one not
/// kept.
pub fn classOf(whole: usize) ?usize {
    const blocks = whole / MEM_BLOCKSIZE;
    if (blocks < 2 or blocks - 2 >= classes) return null;
    return blocks - 2;
}

/// Spares made for every core and switched on: the kernel's, as
/// multitasking starts (`startMultitasking`). A core without memory for
/// them keeps none.
pub fn start(base: *ExecBase) void {
    const sys = base.iface();
    for (base.cpus()) |*cpu| {
        if (cpu.spares != null) continue;
        const memory = sys.AllocMem(@sizeOf(Spares), sdk.exec.MEMF_SYSTEM) orelse continue;
        const spares: *Spares = @ptrCast(@alignCast(memory));
        spares.* = .{};
        cpu.spares = spares;
    }
    sys.AcquireLock(&base.lock_memory);
    noteRegion(base);
    sys.ReleaseLock(&base.lock_memory);
    @atomicStore(u32, &base.spares_on, 1, .release);
}

/// The region spares come from: the first on the list. Under the memory
/// lock, whenever the list changes.
pub fn noteRegion(base: *ExecBase) void {
    const first = base.mem_list.first() orelse return;
    @atomicStore(?*MemHeader, &base.spare_region, @fieldParentPtr("node", first), .release);
}

/// Whether an AllocMem with `requirements` may be answered from the
/// spares, and a FreeMem given to them: they are on, and neither memory
/// debugging nor the trace sees each block.
pub fn usable(base: *const ExecBase, requirements: u32) bool {
    if (@atomicLoad(u32, &base.spares_on, .acquire) == 0) return false;
    if (base.mem_debug.on or base.mem_trace.on) return false;
    return requirements & (_memory.attribute_mask | sdk.exec.MEMF_REVERSE | sdk.exec.MEMF_PRIVATE) == 0;
}

/// Whether a block given back may be kept: one of the spares' region,
/// not private, not walled, of a size kept.
pub fn keeps(base: *const ExecBase, header: *const MemBlock) ?usize {
    const region = @atomicLoad(?*MemHeader, &base.spare_region, .acquire) orelse return null;
    const at = @intFromPtr(header);
    if (at < @intFromPtr(region.lower) or at >= @intFromPtr(region.upper)) return null;
    if (header.private() or header.walled()) return null;
    return classOf(header.bytes() + MEM_BLOCKSIZE);
}

/// A block of `whole` bytes from this core's spares, or a batch from the
/// region: the first for the caller, the rest kept - no more than the
/// core has room for (`cap`), which it would give back at once. Its MemBlock says
/// MEMOWNER_SPARE still: the caller gives it its owner. Null when there
/// is none and the region has no room - AllocMem goes the long way then.
pub fn take(base: *ExecBase, whole: usize) ?*MemBlock {
    const class = classOf(whole) orelse return null;
    const state = _interrupt.mask();
    const cpu = base.cpu();
    var got: ?*MemBlock = null;
    var wanted: usize = 1;
    if (cpu.spares) |spares| {
        if (_locks.compareAndSet(base, &cpu.spares_lock, 0, 1)) {
            if (spares.counts[class] > 0) {
                spares.counts[class] -= 1;
                got = spares.blocks[class][spares.counts[class]];
                spares.bytes -= whole;
            }
            const room = if (spares.bytes >= cap) 0 else (cap - spares.bytes) / whole;
            wanted = @min(batch, room + 1);
            @atomicStore(u32, &cpu.spares_lock, 0, .release);
        }
    }
    _interrupt.unmask(state);
    if (got) |header| return header;

    // None here: a batch from the region in one hold of the lock.
    var taken: [batch]*MemBlock = undefined;
    var count: usize = 0;
    {
        const sys = base.iface();
        sys.AcquireLock(&base.lock_memory);
        defer sys.ReleaseLock(&base.lock_memory);
        const region = base.spare_region orelse return null;
        while (count < wanted) : (count += 1) {
            const at = _index.take(region, whole, false) orelse break;
            const block = _memory.markBlock(@ptrFromInt(at), whole, MEMOWNER_SPARE, 0, false, false);
            taken[count] = MemBlock.of(block);
        }
    }
    if (count == 0) return null;
    if (count > 1) keep(base, taken[1..count], whole);
    return taken[0];
}

/// A block given back to this core's spares - or, where they are full,
/// half of that size's given back to the region with it. The caller has
/// checked it (`keeps`).
pub fn put(base: *ExecBase, header: *MemBlock) void {
    const whole = header.bytes() + MEM_BLOCKSIZE;
    _memory.setOwner(@ptrFromInt(@intFromPtr(header) + MEM_BLOCKSIZE), MEMOWNER_SPARE);
    keep(base, (&header)[0..1], whole);
}

/// `blocks`, all of `whole` bytes, kept on this core; what does not fit
/// given back to the region.
fn keep(base: *ExecBase, blocks: []const *MemBlock, whole: usize) void {
    const class = classOf(whole).?;
    var out: [depth + batch]*MemBlock = undefined;
    var count: usize = 0;
    const state = _interrupt.mask();
    const cpu = base.cpu();
    const kept = if (cpu.spares) |spares| kept: {
        if (!_locks.compareAndSet(base, &cpu.spares_lock, 0, 1)) break :kept false;
        defer @atomicStore(u32, &cpu.spares_lock, 0, .release);
        for (blocks) |header| {
            if (spares.counts[class] == depth) {
                // Full: half of them go back to the region.
                for (0..batch) |_| {
                    spares.counts[class] -= 1;
                    out[count] = spares.blocks[class][spares.counts[class]];
                    count += 1;
                }
                spares.bytes -= batch * whole;
            }
            if (spares.bytes + whole > cap) {
                out[count] = header;
                count += 1;
                continue;
            }
            spares.blocks[class][spares.counts[class]] = header;
            spares.counts[class] += 1;
            spares.bytes += whole;
        }
        break :kept true;
    } else false;
    _interrupt.unmask(state);
    if (!kept) {
        for (blocks) |header| {
            out[count] = header;
            count += 1;
        }
    }
    if (count > 0) giveBack(base, out[0..count], whole);
}

/// Spare blocks of `whole` bytes given back to their region, in one hold
/// of the memory lock.
fn giveBack(base: *ExecBase, blocks: []const *MemBlock, whole: usize) void {
    const sys = base.iface();
    sys.AcquireLock(&base.lock_memory);
    defer sys.ReleaseLock(&base.lock_memory);
    for (blocks) |header| {
        const region = _memory.regionOf(base, @intFromPtr(header)) orelse continue;
        header.size &= sdk.exec.MEMBF_PREVFREE;
        _index.give(region, @intFromPtr(header), whole, base.mem_debug.on);
    }
}

/// Every core's spares given back to the region: memory runs short, or
/// memory debugging is switched on. Each size of each core in turn, its
/// lock taken from here - the core holds it only for a few steps.
pub fn flush(base: *ExecBase) void {
    for (base.cpus()) |*cpu| {
        const spares = cpu.spares orelse continue;
        for (0..classes) |class| {
            var out: [depth]*MemBlock = undefined;
            const state = _interrupt.mask();
            while (!_locks.compareAndSet(base, &cpu.spares_lock, 0, 1)) std.atomic.spinLoopHint();
            const count = spares.counts[class];
            for (0..count) |k| out[k] = spares.blocks[class][k];
            spares.counts[class] = 0;
            const whole = (class + 2) * MEM_BLOCKSIZE;
            spares.bytes -= count * whole;
            @atomicStore(u32, &cpu.spares_lock, 0, .release);
            _interrupt.unmask(state);
            if (count > 0) giveBack(base, out[0..count], whole);
        }
    }
}

/// The spares switched off and given back, each core's memory for them
/// with them: for the host tests, which end where they began.
pub fn stop(base: *ExecBase) void {
    @atomicStore(u32, &base.spares_on, 0, .release);
    flush(base);
    const sys = base.iface();
    for (base.cpus()) |*cpu| {
        const spares = cpu.spares orelse continue;
        cpu.spares = null;
        sys.FreeMem(spares, @sizeOf(Spares));
    }
}

/// What every core keeps, MemBlocks included: free memory to AvailMem.
/// Read without the cores' locks: a figure of the moment.
pub fn held(base: *const ExecBase) usize {
    var total: usize = 0;
    for (base.cpus_at[0..base.cores_state]) |*cpu| {
        const spares = cpu.spares orelse continue;
        total += @atomicLoad(usize, &spares.bytes, .monotonic);
    }
    return total;
}
