// SPDX-License-Identifier: MIT
//! Memory (exec/memory.h): the MEMF_* attributes and requirements, memory
//! headers and memory handlers. A memory region carries its own MemHeader
//! at its start; every block AllocMem has handed out from it starts with a
//! MemBlock: who owns the block, its size, whether it is private; and its
//! free space is in chunks, each starting with a MemChunk.
//!
//!   base ────► ┌──────────────────────┐
//!              │ MemHeader            │  mh_Node (NT_MEMORY), mh_Attributes
//!              ├──────────────────────┤
//!              │ exec's index         │  a region on exec's list (1.51)
//!              ├──────────────────────┤  mh_Lower
//!              │ MemBlock: owner, size│  a block: what AllocMem answered
//!              │ the block ...        │  is the address past its MemBlock
//!              ├──────────────────────┤
//!              │ MemChunk: next, bytes│  free space
//!              │ free ...             │
//!              └──────────────────────┘  mh_Upper
//!
//! Block and free chunk follow one another without a gap, so a region can
//! be walked from mh_Lower to mh_Upper (`RegionWalk`). A MemBlock's size
//! and a MemChunk's are the same word, the machine word right below the
//! block: a block says MEMBF_INUSE there, free space does not.
//!
//! **A region on exec's memory list** (since exec 1.51) has its free space
//! kept by size, in an index exec puts behind its MemHeader: a free chunk
//! of each size is found at once, and one given back is joined with the
//! free space beside it without a walk, which the block after it tells by
//! MEMBF_PREVFREE. Its mh_First is null: what is free is found by walking
//! it. A region of a caller's own - `CreateMemHeader`, a pool's puddle -
//! keeps its free chunks chained through mh_First in address order, as
//! `Allocate` and `Deallocate` keep them.

const std = @import("std");
const Node = @import("nodes.zig").Node;
const ExecBase = @import("../../interface/exec.zig").ExecBase;

/// Memory attributes and AllocMem requirements (MEMF_*).
///
/// Bits 0-15 describe memory. Bits 1, 2 and 9 say what a region is and are
/// matched against MemHeader.attributes, which is 16 bits wide; bit 0 says
/// what a block is for (MEMF_PRIVATE) and is kept in the block's MemBlock.
/// Bits 16 and up are options for the one call.
///
/// Bits 8 and 10 are left unassigned: they held attributes that said
/// nothing about this machine, and a program built before they went keeps
/// allocating because a bit no region carries is simply not matched.
pub const MEMF_ANY: u32 = 0;
/// The block is its owner's alone: nothing in it is put in a message or an
/// IORequest, or handed to a library or another task. Without it a block is
/// shared, which suits anything. AllocMem keeps it in the block's MemBlock,
/// where the system's tools show it; no access is checked against it. A
/// private block its owner has not freed is freed when the owner ends
/// (`RemTask`) - which is why nothing else may hold on to it.
pub const MEMF_PRIVATE: u32 = 1 << 0;
/// Internal SRAM: no cache in the path, so it can be read and written while
/// the caches are suspended.
pub const MEMF_INTERNAL: u32 = 1 << 1;
/// PSRAM behind the data cache: the bulk of the memory, slower than internal
/// SRAM, and unusable while the caches are off.
pub const MEMF_EXTERNAL: u32 = 1 << 2;
/// A DMA engine addresses this memory directly: a descriptor chain may live
/// here, and a buffer in it needs no cache maintenance.
pub const MEMF_DMA: u32 = 1 << 9;
pub const MEMF_CLEAR: u32 = 1 << 16;
pub const MEMF_LARGEST: u32 = 1 << 17;
pub const MEMF_REVERSE: u32 = 1 << 18;
pub const MEMF_TOTAL: u32 = 1 << 19;
/// The block is the system's rather than the calling task's: what a
/// library, device or handler allocates for itself, which outlives the call
/// it was made in - its base, a cache, a node it keeps. Without it a block
/// belongs to the task that allocated it, which is the caller even inside
/// library code. (`BeginSystemMemory` makes every allocation of a stretch
/// of code the system's.)
pub const MEMF_SYSTEM: u32 = 1 << 20;
pub const MEMF_NO_EXPUNGE: u32 = 1 << 31;

/// struct MemChunk: a free block inside a MemHeader's region.
pub const MemChunk = extern struct {
    /// mc_Next: the next free chunk, in address order in a region of a
    /// caller's own; in a region on exec's list, exec's link.
    next: ?*MemChunk = null,
    /// mc_Bytes: size of this free chunk - a machine word, so a chunk is
    /// as large as the region it is in.
    bytes: usize = 0,
};

/// Allocation granularity: every chunk is a multiple of this and aligned to
/// it, so a free chunk always has room for its own MemChunk.
pub const MEM_BLOCKSIZE = @sizeOf(MemChunk);
pub const MEM_BLOCKMASK = MEM_BLOCKSIZE - 1;

/// The owner of a block that is no task's: the system's (MEMF_SYSTEM), and
/// what exec's own tasks allocate. A task's own number is never this.
pub const MEMOWNER_SYSTEM: u32 = 0;
/// The owner of a block exec keeps on a core to hand out again (since exec
/// 1.51): one given back that the core keeps rather than give to its
/// region, so the next of its size is had without exec's memory lock.
/// Free memory to `AvailMem`; a block in use to `RegionWalk`. A task's own
/// number is never this.
pub const MEMOWNER_SPARE: u32 = 0xFFFF_FFFF;

/// In MemBlock.size, below the size: the block is private (MEMF_PRIVATE).
pub const MEMBF_PRIVATE: u32 = MEMF_PRIVATE;
/// In MemBlock.size, below the size: the block is handed out. FreeMem
/// takes it away as the block goes, so a block freed twice is told from one
/// in use.
pub const MEMBF_INUSE: u32 = 1 << 1;
/// In MemBlock.size, below the size: a wall of MEM_WALLSIZE bytes follows
/// the block - it was allocated while memory debugging was on (`s3>
/// memdebug`), and FreeMem checks that nothing ran past its end.
pub const MEMBF_WALLED: u32 = 1 << 2;
/// In MemBlock.size, its top bit (since exec 1.51): the stretch right
/// before the block is free space, whose size is the last machine word
/// before the MemBlock. Kept by exec in the regions on its list, so a
/// block given back is joined with the free space below it at once.
pub const MEMBF_PREVFREE: usize = @as(usize, 1) << (@bitSizeOf(usize) - 1);

/// The wall behind a block allocated while memory debugging is on. Its
/// first machine word holds the size that was asked for, as `size ^
/// MEM_PATTERN_WALL_WORD`; the rest of it, and the block's bytes between
/// that size and the rounded one, hold MEM_PATTERN_WALL.
pub const MEM_WALLSIZE = 2 * MEM_BLOCKSIZE;
/// What a wall holds, word by word (its bytes are all 0xFD).
pub const MEM_PATTERN_WALL: u32 = 0xFDFD_FDFD;
/// MEM_PATTERN_WALL a machine word wide: what a wall's size is kept
/// against.
pub const MEM_PATTERN_WALL_WORD: usize = std.math.maxInt(usize) / 0xFF * 0xFD;
/// What a block allocated while memory debugging is on holds before it is
/// written, unless MEMF_CLEAR asked for zeros: read as a pointer or a
/// count, it is plainly wrong.
pub const MEM_PATTERN_NEW: u32 = 0xABAD_CAFE;
/// What freed memory holds while memory debugging is on, behind each free
/// chunk's MemChunk: what reads it after the free gets this, and what
/// writes it is found when the memory is handed out again.
pub const MEM_PATTERN_FREED: u32 = 0xDEAD_BEEF;

/// MemDebug's actions: only tell the state, switch memory debugging on or
/// off, or check every wall and all free memory now.
pub const MEMDEBUG_ASK: u32 = 0;
pub const MEMDEBUG_ON: u32 = 1;
pub const MEMDEBUG_OFF: u32 = 2;
pub const MEMDEBUG_CHECK: u32 = 3;

/// Where memory debugging stands, as MemDebug tells it - and as exec keeps
/// it. The counts start over each time the mode is switched on.
pub const MemDebugInfo = extern struct {
    /// Whether it is on: new blocks walled, freed memory filled.
    on: bool = false,
    /// Walls FreeMem found written over.
    walls: u32 = 0,
    /// Free memory AllocMem found written after it was freed.
    freed_writes: u32 = 0,
};

/// MemDamage.kind: a walled block written past its end.
pub const MEMDAMAGE_WALL: u8 = 0;
/// MemDamage.kind: free memory written after its free.
pub const MEMDAMAGE_FREED: u8 = 1;
/// MemDamage.kind: a region whose blocks no longer chain - a MemBlock or a
/// MemChunk written over; the walk of that region stopped here.
pub const MEMDAMAGE_CHAIN: u8 = 2;

/// One thing MemDebug's MEMDEBUG_CHECK found wrong.
pub const MemDamage = extern struct {
    /// The first byte found wrong.
    at: usize = 0,
    /// The block's owner for MEMDAMAGE_WALL; MEMOWNER_SYSTEM otherwise.
    owner: u32 = MEMOWNER_SYSTEM,
    /// MEMDAMAGE_*: what is wrong there.
    kind: u8 = MEMDAMAGE_WALL,
};

/// What is in front of every block AllocMem answers, one MEM_BLOCKSIZE
/// long: the block's owner, its size and its MEMBF_* flags. The size is
/// the machine word right below the block on every chip; on a 64-bit one
/// the MemBlock starts with four bytes of padding.
pub const MemBlock = extern struct {
    pad: [MEM_BLOCKSIZE - 4 - @sizeOf(usize)]u8 = @splat(0),
    /// A task's number (`Task.id`), or MEMOWNER_SYSTEM.
    owner: u32 = MEMOWNER_SYSTEM,
    /// The block's bytes, rounded up to MEM_BLOCKSIZE and without the
    /// MemBlock, with MEMBF_* in the bits below MEM_BLOCKSIZE.
    size: usize = 0,

    /// The MemBlock of a block AllocMem answered.
    pub fn of(block: *anyopaque) *MemBlock {
        return @ptrFromInt(@intFromPtr(block) - MEM_BLOCKSIZE);
    }

    /// The block's bytes, without the MemBlock.
    pub fn bytes(header: *const MemBlock) usize {
        return header.size & ~(@as(usize, MEM_BLOCKMASK) | MEMBF_PREVFREE);
    }

    /// The stretch right before the block is free space (MEMBF_PREVFREE).
    pub fn prevFree(header: *const MemBlock) bool {
        return header.size & MEMBF_PREVFREE != 0;
    }

    pub fn private(header: *const MemBlock) bool {
        return header.size & MEMBF_PRIVATE != 0;
    }

    pub fn inUse(header: *const MemBlock) bool {
        return header.size & MEMBF_INUSE != 0;
    }

    pub fn walled(header: *const MemBlock) bool {
        return header.size & MEMBF_WALLED != 0;
    }

    /// What follows the MemBlock in the region: the block, and its wall
    /// when it has one.
    pub fn extent(header: *const MemBlock) usize {
        return header.bytes() + if (header.walled()) @as(usize, MEM_WALLSIZE) else 0;
    }

    /// Where a walled block was written past its end: the offset, from the
    /// block's start, of the first byte past the size asked for that does
    /// not hold the wall's pattern - or null when the wall is whole, and
    /// for a block without one. A wall whose first word no longer gives a
    /// size that rounds up to the block's is damaged at that word.
    pub fn wallDamage(header: *const MemBlock) ?usize {
        if (!header.walled()) return null;
        const block: [*]const u8 = @ptrFromInt(@intFromPtr(header) + MEM_BLOCKSIZE);
        const rounded = header.bytes();
        const wall: [*]align(@alignOf(usize)) const u8 = @alignCast(block + rounded);
        const first: *const usize = @ptrCast(wall);
        const wanted = first.* ^ MEM_PATTERN_WALL_WORD;
        if (wanted > rounded or wanted + MEM_BLOCKSIZE <= rounded) return rounded;
        for (wanted..rounded) |at| {
            if (block[at] != @as(u8, @truncate(MEM_PATTERN_WALL))) return at;
        }
        for (@sizeOf(usize)..MEM_WALLSIZE) |at| {
            if (wall[at] != @as(u8, @truncate(MEM_PATTERN_WALL))) return rounded + at;
        }
        return null;
    }

    /// The size a walled block was asked for, from its wall; the rounded
    /// size for one without a wall.
    pub fn askedSize(header: *const MemBlock) usize {
        if (!header.walled()) return header.bytes();
        const first: *const usize = @ptrFromInt(@intFromPtr(header) + MEM_BLOCKSIZE + header.bytes());
        return first.* ^ MEM_PATTERN_WALL_WORD;
    }
};

comptime {
    if (@sizeOf(MemBlock) != MEM_BLOCKSIZE) @compileError("a MemBlock is one MEM_BLOCKSIZE");
}

/// One stretch of a region as `RegionWalk` finds it: a block someone holds,
/// or free space.
pub const Stretch = struct {
    /// Where it starts: a block's MemBlock, or a free chunk.
    start: usize,
    /// How long it is, a block's MemBlock included.
    bytes: usize,
    /// Free space rather than a block.
    free: bool,
    /// A block's owner (MemBlock.owner).
    owner: u32 = MEMOWNER_SYSTEM,
    /// A block's MEMF_PRIVATE.
    private: bool = false,
    /// A block with a wall behind it (`MemBlock.walled`).
    walled: bool = false,
};

/// The blocks and the free space of one region on exec's memory list, in
/// address order, read from their MemBlocks and MemChunks: the word right
/// below a block says MEMBF_INUSE and how far it goes, the same word of a
/// free chunk says only how far (since exec 1.51; the free chain before).
///
/// Only with the region held still: exec's memory list locked
/// (`LockExecList(EXECLIST_MEMORY)`), which a spinlock does - so the walk
/// waits for nothing and allocates nothing, and copies out what it wants
/// to print after `UnlockExecList`. It reads no more than it walks, so a
/// walk that stops early is as short as that.
///
/// A place that is neither free space nor the start of a block in use -
/// a MemBlock overwritten, by a block below running past its end; free
/// space right after free space; a block whose MEMBF_PREVFREE does not
/// say what came before it - ends the walk there, with `damaged` set to
/// it.
pub const RegionWalk = struct {
    region: *const MemHeader,
    at: usize,
    /// The stretch before `at` was free space.
    after_free: bool = false,
    /// Where the walk met something that is neither, or null.
    damaged: ?usize = null,

    pub fn init(region: *const MemHeader) RegionWalk {
        return .{ .region = region, .at = @intFromPtr(region.lower) };
    }

    /// The next stretch, or null at the region's end and where it is
    /// damaged.
    pub fn next(walk: *RegionWalk) ?Stretch {
        const upper = @intFromPtr(walk.region.upper);
        if (walk.damaged != null or walk.at >= upper) return null;
        if (upper - walk.at < MEM_BLOCKSIZE) return walk.fail();
        const header: *const MemBlock = @ptrFromInt(walk.at);
        const start = walk.at;
        if (!header.inUse()) {
            // Free space: its MemChunk's size, a whole number of blocks,
            // never right after other free space.
            const bytes = header.size;
            if (walk.after_free or bytes == 0 or bytes & MEM_BLOCKMASK != 0 or bytes > upper - walk.at) return walk.fail();
            walk.at += bytes;
            walk.after_free = true;
            return .{ .start = start, .bytes = bytes, .free = true };
        }
        const whole = header.extent() + MEM_BLOCKSIZE;
        if (header.bytes() == 0 or whole > upper - walk.at or header.prevFree() != walk.after_free) return walk.fail();
        walk.at += whole;
        walk.after_free = false;
        return .{ .start = start, .bytes = whole, .free = false, .owner = header.owner, .private = header.private(), .walled = header.walled() };
    }

    fn fail(walk: *RegionWalk) ?Stretch {
        walk.damaged = walk.at;
        return null;
    }
};

/// struct MemHeader.
pub const MemHeader = extern struct {
    /// mh_Node: ln_Type NT_MEMORY, ln_Pri, ln_Name.
    node: Node = .{ .type = .memory },
    /// mh_Attributes: MEMF_* flags describing this region.
    attributes: u16 = 0,
    /// mh_First: the first free chunk, in a region of a caller's own;
    /// null in one on exec's list, whose free space exec keeps by size
    /// (since exec 1.51).
    first: ?*MemChunk = null,
    /// mh_Lower: lowest address the chunks can cover.
    lower: ?*anyopaque = null,
    /// mh_Upper: one past the highest address the chunks can cover.
    upper: ?*anyopaque = null,
    /// mh_Free: total free bytes.
    free: usize = 0,

    pub fn name(mh: *const MemHeader) [:0]const u8 {
        return std.mem.span(mh.node.name orelse return "");
    }
};

/// struct MemHandlerData: what a memory handler is told about the failed
/// allocation - or that FlushMemory asks for everything there is.
pub const MemHandlerData = extern struct {
    /// memh_RequestSize
    request_size: usize,
    /// memh_RequestFlags: the AllocMem requirements.
    request_flags: u32,
    /// memh_Flags: MEMHF_RECYCLE when the same handler is called again,
    /// MEMHF_FLUSH from FlushMemory.
    flags: u32,
    /// FlushMemory's hook, which exec's own handler tells of each library
    /// and device it expunges; null from AllocMem.
    hook: ?*FlushHook = null,
};

pub const MEMHF_RECYCLE: u32 = 1 << 0;
/// Asked by FlushMemory: no allocation waits, so a handler frees all it
/// can in one call rather than one thing at a time.
pub const MEMHF_FLUSH: u32 = 1 << 1;

/// What FlushMemory's hook is told of a library or device nobody has
/// open: its Expunge is about to run, with its name; then it went, or it
/// refused and stays.
pub const FLUSH_EXPUNGING: u32 = 0;
pub const FLUSH_GONE: u32 = 1;
pub const FLUSH_KEPT: u32 = 2;

/// FlushMemory's hook: told before each library and device it expunges,
/// and after. Lives in the caller's memory.
pub const FlushHook = extern struct {
    code: FlushFn,
    /// The caller's, handed back through `hook`.
    data: ?*anyopaque = null,
};

/// A FlushHook's code: `stage` is FLUSH_EXPUNGING, FLUSH_GONE or
/// FLUSH_KEPT; `name` is the module's with FLUSH_EXPUNGING, null after.
pub const FlushFn = *const fn (sys_base: *ExecBase, hook: *FlushHook, stage: u32, name: ?[*:0]const u8) callconv(.c) void;

/// Memory handler results.
pub const MEM_DID_NOTHING: i32 = 0;
/// Freed memory and can't free more: retry, then go on to the next handler.
pub const MEM_ALL_DONE: i32 = -1;
/// Freed memory and could free more: retry, and if that fails, call this
/// handler again with MEMHF_RECYCLE.
pub const MEM_TRY_AGAIN: i32 = 1;

/// is_Code of a memory handler; `is_data` is the Interrupt's is_Data.
pub const MemHandlerFn = *const fn (data: *const MemHandlerData, is_data: ?*anyopaque) callconv(.c) i32;
