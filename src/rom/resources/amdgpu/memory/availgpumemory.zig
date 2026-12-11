// SPDX-License-Identifier: MPL-2.0
//! AvailGPUMemory: how much of the device's own memory is free to hand
//! out, all of it or the largest piece, or how much is handed out of at
//! all.

const sdk = @import("sdk");
const amdgpu = sdk.resources.amdgpu;
const AMDGPUBase = @import("../amdgpu.zig").AMDGPUBase;
const _arena = @import("_arena.zig");

/// How much of the device's own memory AllocGPUMemory has to hand out.
///
/// SYNOPSIS:
/// ```zig
/// fn AvailGPUMemory(ab: *AMDGPUBase, flags: u32) u64
/// ```
///
/// SINCE: 1.28. LVO -116.
///
/// INPUTS:
/// - `flags` - 0 for the bytes free in all, `GPUAVAIL_LARGEST` for the
///   largest piece free, `GPUAVAIL_TOTAL` for the part of the device's
///   memory the resource hands out, free or not.
///
/// RESULT:
/// The bytes, in whole pages; 0 on a machine without the device, or
/// where the device's memory is too small to hand any out - and, but
/// for `GPUAVAIL_TOTAL`, where the resource holds as many pieces as it
/// keeps, so that nothing more is handed out.
///
/// BEHAVIOR:
/// The free bytes are the gaps between the pieces handed out - of the
/// part between the kept bottom and top 64 MiB, as AllocGPUMemory hands
/// them out. A piece of `GPUAVAIL_LARGEST` bytes or less, or several
/// whose pages add up to it, are handed out by the AllocGPUMemory calls
/// that follow while nothing else is, each on a page: they all fit in
/// the largest gap, one after the other. With both flags,
/// `GPUAVAIL_TOTAL` is answered.
///
/// CONTEXT:
/// - Waits: for another task handing out or giving back.
/// - Interrupts: no.
/// - Locks: takes the resource's memory lock.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing.
///
/// NOTES:
/// What is free may be handed out to another task the moment after:
/// the answer is a guide, AllocGPUMemory's the word. The resource holds
/// 64 pieces at most.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AllocGPUMemory`, `FreeGPUMemory`, `GetGPUInfo`
///
/// EXAMPLES:
/// ```zig
/// if (ab.AvailGPUMemory(amdgpu.GPUAVAIL_LARGEST) < needed) return error.NoRoom;
/// ```
pub fn AvailGPUMemory(ab: *AMDGPUBase, flags: u32) u64 {
    if (ab.device == null or ab.memory_bytes == 0) return 0;
    const sys = ab.sys_base;
    sys.ObtainSemaphore(&ab.arena_lock);
    defer sys.ReleaseSemaphore(&ab.arena_lock);
    if (flags & amdgpu.GPUAVAIL_TOTAL != 0) return _arena.total(&ab.arena);
    if (flags & amdgpu.GPUAVAIL_LARGEST != 0) return _arena.largest(&ab.arena);
    return _arena.free(&ab.arena);
}
