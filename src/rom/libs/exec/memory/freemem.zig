// SPDX-License-Identifier: MPL-2.0
//! FreeMem: gives a block back to the system's memory. The region it came
//! from is found by its address, so the caller names only the block and
//! its size - which the block's MemBlock is checked against before
//! anything is given back. Since 1.51 the region joins it with the free
//! space beside it at once (`_index.zig`), and a small block is kept by
//! the core first (`_spares.zig`), without exec's memory lock.

const sdk = @import("sdk");
const exec = @import("../exec.zig");
const _memory = @import("_memory.zig");
const _index = @import("_index.zig");
const _spares = @import("_spares.zig");

const ExecBase = exec.ExecBase;
const MemBlock = sdk.exec.MemBlock;
const MEM_BLOCKSIZE = sdk.exec.MEM_BLOCKSIZE;

/// Gives memory back to the system.
///
/// SYNOPSIS:
/// ```zig
/// fn FreeMem(base: *ExecBase, memory_block: ?*anyopaque,
///     byte_size: usize) void
/// ```
///
/// SINCE: 1.0. LVO -112.
///
/// INPUTS:
/// - `memory_block` - what `AllocMem` answered, or null, which does
///   nothing so that a cleanup path need not test it.
/// - `byte_size` - **the size that was allocated**, not the size that was
///   used. 0 does nothing.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The region holding that address is found on the memory list, the
/// block's MemBlock is checked, and the block goes back to the region with
/// its MemBlock, joined with the free space on either side at once (since
/// 1.51). A block in no region at all is fatal: it is either an address
/// that was never allocated or one already freed and handed to someone
/// else, and both are worth stopping for.
///
/// **A small block is kept by the core** it is given back on (since 1.51):
/// up to 4 KiB on a 64-bit chip (1 KiB in 1.51), 248 bytes on a 32-bit
/// one, of the first region on the list, not private and not walled,
/// while neither memory debugging nor the trace is on. It stays in use
/// to the region, its owner `MEMOWNER_SPARE`, until AllocMem hands it
/// out again - free memory to `AvailMem` meanwhile. Freed once more, it is refused as not in use.
///
/// **A block with a wall** - allocated while memory debugging was on - has
/// it checked first: one written past its end is freed all the same, and
/// told with a line on the system log and a recoverable alert,
/// `AN_MemWall`. While memory debugging is on, the freed memory is filled
/// with `MEM_PATTERN_FREED`.
///
/// **A block that is not in use, or a size that is not the block's, is
/// refused**: the block is left as it is, a line naming it goes to the
/// system log - for a size, with both sizes and the owner - and a
/// recoverable alert is raised: `AN_FreeTwice` for a block freed already
/// (or whose MemBlock was written over), `AN_BadFreeSize` for the size. Freeing either size could
/// give away memory still in use; leaving the block costs only its bytes.
///
/// CONTEXT:
/// - Waits: no, unless the block is refused: the alert is shown on the
///   display, and waits there for an answer or a few seconds.
/// - Interrupts: no. It takes exec's memory lock, around the search and
///   the free.
/// - Locks: takes exec's memory lock, and lets go of it before an alert.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The memory is the system's again and must not be touched.
///
/// NOTES:
/// The size is the one asked of AllocMem, or anything that rounds up to
/// the same multiple of `MEM_BLOCKSIZE`. Part of a block cannot be given
/// back.
///
/// A block in no region stops the machine: it is a caller freeing memory
/// the system never gave out.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AllocMem`, `FreeVec`, `Deallocate`
///
/// EXAMPLES:
/// ```zig
/// defer sys.FreeMem(buf, 1024);
/// ```
pub fn FreeMem(base: *ExecBase, memory_block: ?*anyopaque, byte_size: usize) void {
    const block = memory_block orelse return;
    if (byte_size == 0) return;
    const caller = @returnAddress();
    const sys = base.iface();
    const header = MemBlock.of(block);
    // A small block kept by the core, without the lock: one whose MemBlock
    // says what it should. Anything else goes the long way, which tells.
    if (_spares.usable(base, 0) and header.inUse() and header.owner != sdk.exec.MEMOWNER_SPARE and
        header.bytes() == _memory.alignUp(byte_size, MEM_BLOCKSIZE))
    {
        if (_spares.keeps(base, header) != null) return _spares.put(base, header);
    }
    // What the MemBlock said, for the report, read while the lock still
    // keeps the block where it is.
    var held: usize = 0;
    var owner: u32 = 0;
    var asked: usize = 0;
    var wall_damage: ?usize = null;
    const refused: u32 = refuse: {
        sys.AcquireLock(&base.lock_memory);
        defer sys.ReleaseLock(&base.lock_memory);
        const region = _memory.regionOf(base, @intFromPtr(block) - MEM_BLOCKSIZE) orelse
            @panic("FreeMem: block is not in any memory region");
        held = header.bytes();
        owner = header.owner;
        if (!header.inUse() or owner == sdk.exec.MEMOWNER_SPARE) break :refuse sdk.exec.AN_FreeTwice;
        if (held != _memory.alignUp(byte_size, MEM_BLOCKSIZE)) break :refuse sdk.exec.AN_BadFreeSize;
        // A wall is checked before the memory goes: what wrote past the
        // block's end is told, and the block freed all the same.
        wall_damage = header.wallDamage();
        asked = header.askedSize();
        const whole = header.extent() + MEM_BLOCKSIZE;
        if (base.mem_trace.on) _memory.traceEvent(base, 'F', whole, block, caller);
        // Not in use from here: a second FreeMem of it is refused, even
        // where the MemBlock is left inside a free chunk.
        header.size &= sdk.exec.MEMBF_PREVFREE;
        _index.give(region, @intFromPtr(header), whole, base.mem_debug.on);
        break :refuse 0;
    };
    if (wall_damage) |offset| {
        base.mem_debug.walls +%= 1;
        exec.kprintf("FreeMem: %08zx written past its end at +%zd (%zd bytes asked), owner %u\n", .{
            @intFromPtr(block),
            offset,
            asked,
            owner,
        });
        sys.AlertAt(sdk.exec.AN_MemWall, caller, "FreeMem: the block was written past its end");
        return;
    }
    if (refused == 0) return;
    // Told outside the lock: the alert draws, and drawing allocates. A
    // block not in use has no owner or size to tell: what is there is free
    // space's, or whatever overwrote it.
    if (refused == sdk.exec.AN_FreeTwice) {
        exec.kprintf("FreeMem: %08zx refused - not in use: freed already, or its MemBlock written over\n", .{
            @intFromPtr(block),
        });
        sys.AlertAt(refused, caller, "FreeMem: a block that is not in use");
        return;
    }
    exec.kprintf("FreeMem: %08zx refused - %ld bytes freed, %ld held, owner %u\n", .{
        @intFromPtr(block),
        @as(u64, byte_size),
        @as(u64, held),
        owner,
    });
    sys.AlertAt(refused, caller, "FreeMem: the size is not the block's");
}
