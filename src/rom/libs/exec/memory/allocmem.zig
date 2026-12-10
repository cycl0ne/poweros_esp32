// SPDX-License-Identifier: MPL-2.0
//! AllocMem: a block from the system's memory list. It takes the first
//! region by priority that has every attribute asked for and room; when
//! none has, it asks the low-memory handlers to free something and tries
//! again after each one that did.
//!
//! The regions are tried under exec's memory lock, and the block's
//! MemBlock - its owner, size and MEMF_PRIVATE - is written under it too;
//! the handlers run outside it, under their own semaphore. Since 1.51 a
//! region finds a chunk by its size (`_index.zig`), and a small block is
//! first looked for among the core's spares (`_spares.zig`), without the
//! lock.

const sdk = @import("sdk");
const _memory = @import("_memory.zig");
const _index = @import("_index.zig");
const _spares = @import("_spares.zig");

const ExecBase = @import("../exec.zig").ExecBase;
const Interrupt = sdk.exec.Interrupt;
const MemHeader = sdk.exec.MemHeader;
const MEM_BLOCKSIZE = sdk.exec.MEM_BLOCKSIZE;

/// Allocates memory from the system, from the first region that suits.
///
/// SYNOPSIS:
/// ```zig
/// fn AllocMem(base: *ExecBase, byte_size: usize,
///     requirements: u32) ?*anyopaque
/// ```
///
/// SINCE: 1.0. LVO -108.
///
/// INPUTS:
/// - `byte_size` - bytes wanted. Rounded up to `MEM_BLOCKSIZE`.
/// - `requirements` - what the memory must be, and how to take it:
///   - `MEMF_ANY` - anywhere. On this machine that is external memory
///     first, since internal memory is at the higher priority and kept for
///     what needs it.
///   - `MEMF_INTERNAL` - internal SRAM. What an interrupt reads, and what
///     survives the caches being suspended.
///   - `MEMF_EXTERNAL` - PSRAM. Where the big buffers go.
///   - `MEMF_DMA` - reachable by a DMA descriptor's twenty address bits,
///     and needing no cache maintenance.
///   - `MEMF_PRIVATE` - the block is the owner's alone; without it, shared.
///     A private block its owner has not freed is freed when the owner
///     ends.
///   - `MEMF_CLEAR` - zero the block before answering.
///   - `MEMF_REVERSE` - take it from the top of the highest free chunk
///     that is large enough. It looks through every chunk that is: for
///     a block kept long, out of the way, not for many.
///   - `MEMF_SYSTEM` - the block is the system's, not the calling task's.
///   - `MEMF_NO_EXPUNGE` - fail rather than ask the low-memory handlers.
///
/// RESULT:
/// The block, `MEM_BLOCKSIZE`-aligned, or null: 0 bytes, or nothing fits
/// even after the handlers have run.
///
/// BEHAVIOR:
/// Regions are tried in priority order and the first that has every
/// attribute bit asked for and room for the block wins.
///
/// **The block carries a MemBlock in front** (`sdk.exec.MemBlock`), one
/// `MEM_BLOCKSIZE` taken from the region with it: the owner, the size and
/// MEMF_PRIVATE. The owner is the system for `MEMF_SYSTEM`, for exec's own
/// tasks and for a task inside `BeginSystemMemory`; otherwise the calling
/// task's number (`Task.id`) - also when the call is made from library
/// code, which runs on its caller. FreeMem checks the size against it.
///
/// **When nothing fits**, and `MEMF_NO_EXPUNGE` was not asked for, the
/// low-memory handlers are called highest priority first, and the
/// allocation is retried after each one that says it did something. One
/// handler is exec's own, which expunges libraries and devices nobody has
/// open - one per call, so only as much goes as the allocation needed.
///
/// **A region finds a free chunk by its size** (since 1.51): a list for
/// each size class and a bitmap of the lists that have one, so a block
/// takes as long however many a region holds; exec's memory lock is held
/// for that. The handlers run outside it, under the memory handlers'
/// semaphore, so that what they free goes straight back.
///
/// **A small block comes from the core's spares** (since 1.51): blocks of
/// that size given back on the core, kept to hand out again without the
/// memory lock - up to 4 KiB asked for on a 64-bit chip (1 KiB in 1.51),
/// 248 bytes on a 32-bit one, of the first region on the list, when no
/// attribute, MEMF_PRIVATE or MEMF_REVERSE is asked for and neither
/// memory debugging nor the trace is on. The spares are given back to the region before
/// the low-memory handlers are asked.
///
/// CONTEXT:
/// - Waits: only when memory runs short, for the memory handlers'
///   semaphore while another task runs them. A handler waits for nothing:
///   exec's own only tries the locks it needs.
/// - Interrupts: no. It takes exec's memory lock, and an interrupt must
///   not allocate.
/// - Locks: takes exec's memory lock, and the memory handlers' semaphore when
///   memory runs short; no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The caller's until `FreeMem` with the same size, and marked as its
/// task's, or the system's, until then. Nothing frees it when the task
/// ends: a block left over shows under the task's number in
/// `Avail OWNERS` and `s3> memowners`.
///
/// **While memory debugging is on** (`MemDebug`), the block also gets a
/// wall of `MEM_WALLSIZE` behind it, which records the size asked for and
/// which `FreeMem` checks; it holds `MEM_PATTERN_NEW` unless `MEMF_CLEAR`
/// asked for zeros; and the free memory it is cut from is checked for
/// `MEM_PATTERN_FREED`, a write to it after its free going to the system
/// log.
///
/// NOTES:
/// The size a region actually gives up is the request rounded up, the
/// MemBlock and any wall, which is why `memtrace`'s outstanding figure and
/// the fall in what `AvailMem` reports are the same number. MEMF_PRIVATE is
/// recorded, not enforced: nothing checks who reads or writes the block.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FreeMem`, `AllocVec`, `AvailMem`, `AddMemHandler`, `FlushMemory`,
/// `BeginSystemMemory`
///
/// EXAMPLES:
/// ```zig
/// const buf = sys.AllocMem(1024, exec.MEMF_INTERNAL | exec.MEMF_CLEAR)
///     orelse return;
/// defer sys.FreeMem(buf, 1024);
/// ```
pub fn AllocMem(base: *ExecBase, byte_size: usize, requirements: u32) ?*anyopaque {
    if (byte_size == 0) return null;
    const caller = @returnAddress();
    // A size past the address space fits no region, but is still worth the
    // handlers' run: asking for more than there is expunges everything idle.
    const walled = base.mem_debug.on;
    const whole = _memory.wholeSize(byte_size, walled) orelse ~@as(usize, 0);
    const owner = _memory.ownerFor(base, requirements);
    // A small block from the core's spares, without the lock.
    if (!walled and _spares.usable(base, requirements)) {
        if (_spares.take(base, whole)) |header| {
            const block: *anyopaque = @ptrFromInt(@intFromPtr(header) + MEM_BLOCKSIZE);
            _memory.setOwner(block, owner);
            if (requirements & sdk.exec.MEMF_CLEAR != 0) {
                const bytes: [*]u8 = @ptrCast(block);
                @memset(bytes[0.._memory.alignUp(byte_size, MEM_BLOCKSIZE)], 0);
            }
            return block;
        }
    }
    const block = allocFromList(base, whole, requirements, owner, walled, caller) orelse
        lowMemory(base, byte_size, whole, requirements, owner, walled, caller) orelse
        return null;
    // A task with private memory has it looked for when it ends.
    if (requirements & sdk.exec.MEMF_PRIVATE != 0 and owner != sdk.exec.MEMOWNER_SYSTEM) {
        base.iface().FindTask(null).?.private_memory = true;
    }
    // The block is the caller's already: walled or cleared without the
    // lock.
    if (walled) {
        _memory.debugNew(base, block, byte_size, requirements);
    } else if (requirements & sdk.exec.MEMF_CLEAR != 0) {
        const bytes: [*]u8 = @ptrCast(block);
        @memset(bytes[0.._memory.alignUp(byte_size, MEM_BLOCKSIZE)], 0);
    }
    return block;
}

/// The first region on the memory list with every attribute bit asked for
/// and room for the block, or null if there is none - under exec's memory
/// lock, which the block's MemBlock is written and the trace's counts are
/// kept under too.
///
/// INPUTS:
/// - `base` - exec: its memory list and lock.
/// - `whole` - what the region gives up (`wholeSize`).
/// - `requirements` - the MEMF_* word; `MEMF_REVERSE` takes the block
///   from the top of the highest chunk that fits.
/// - `owner` - who the block is marked as.
/// - `walled` - whether `whole` has room for a wall.
/// - `caller` - AllocMem's caller, for the trace.
///
/// RESULT:
/// The block, past its MemBlock.
fn allocFromList(base: *ExecBase, whole: usize, requirements: u32, owner: u32, walled: bool, caller: usize) ?*anyopaque {
    const sys = base.iface();
    sys.AcquireLock(&base.lock_memory);
    defer sys.ReleaseLock(&base.lock_memory);
    const wanted = requirements & _memory.attribute_mask;
    var it = base.mem_list.iterator();
    while (it.next()) |node| {
        const mh: *MemHeader = @fieldParentPtr("node", node);
        if (@as(u32, mh.attributes) & wanted != wanted) continue;
        var prev_free = false;
        const at = if (requirements & sdk.exec.MEMF_REVERSE != 0) top: {
            const top = _index.takeTop(mh, whole, walled) orelse continue;
            prev_free = top.prev_free;
            break :top top.at;
        } else _index.take(mh, whole, walled) orelse continue;
        const block = _memory.markBlock(@ptrFromInt(at), whole, owner, requirements, walled, prev_free);
        if (base.mem_trace.on) _memory.traceEvent(base, 'A', whole, block, caller);
        return block;
    }
    return null;
}

/// Out of memory: gives the cores' spares back to their region and tries
/// again, then asks the handlers, highest priority first, and retries
/// after each one that says it did something.
///
/// `MEM_TRY_AGAIN` asks the same handler again with `MEMHF_RECYCLE`, so a
/// handler that frees one thing at a time is driven until the allocation
/// succeeds.
///
/// The handlers run under their own semaphore, which keeps their list still
/// and one task at a time in them, and not under the memory lock: what
/// they free goes back through FreeMem. A handler that allocates comes
/// back here and runs them again, as the semaphore's owner.
///
/// INPUTS:
/// - `base` - exec: its handler list and memory list.
/// - `byte_size`, `requirements` - the failed allocation's, handed to each
///   handler in a `MemHandlerData` so it knows how much to look for.
/// - `whole`, `owner`, `walled` - what `allocFromList` is asked again
///   with.
/// - `caller` - AllocMem's caller, for the trace.
///
/// RESULT:
/// The block, or null when every handler is spent - and at once under
/// `MEMF_NO_EXPUNGE`.
fn lowMemory(base: *ExecBase, byte_size: usize, whole: usize, requirements: u32, owner: u32, walled: bool, caller: usize) ?*anyopaque {
    if (_spares.held(base) != 0) {
        _spares.flush(base);
        if (allocFromList(base, whole, requirements, owner, walled, caller)) |block| return block;
    }
    // The caller asked to fail rather than have anything expunged.
    if (requirements & sdk.exec.MEMF_NO_EXPUNGE != 0) return null;
    const sys = base.iface();
    sys.ObtainSemaphore(&base.sem_memhandlers);
    defer sys.ReleaseSemaphore(&base.sem_memhandlers);
    var data: sdk.exec.MemHandlerData = .{
        .request_size = byte_size,
        .request_flags = requirements,
        .flags = 0,
    };
    var node = base.mem_handlers.first();
    while (node) |current| {
        const handler: *Interrupt = @fieldParentPtr("node", current);
        const code: sdk.exec.MemHandlerFn = @ptrCast(@alignCast(handler.code.?));
        const result = code(&data, handler.data);
        if (result != sdk.exec.MEM_DID_NOTHING) {
            if (allocFromList(base, whole, requirements, owner, walled, caller)) |block| return block;
        }
        if (result == sdk.exec.MEM_TRY_AGAIN) {
            data.flags = sdk.exec.MEMHF_RECYCLE;
            continue;
        }
        data.flags = 0;
        node = if (current.succ.?.succ != null) current.succ else null;
    }
    return null;
}
