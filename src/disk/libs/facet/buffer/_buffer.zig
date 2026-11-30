// SPDX-License-Identifier: MIT
//! A buffer: bytes of a block of device memory, once bound into one.

const std = @import("std");
const sdk = @import("sdk");
const facet = sdk.facet;
const Device = @import("../device/_device.zig").Device;
const _memory = @import("../memory/_memory.zig");
const DeviceMemory = _memory.DeviceMemory;

pub const Buffer = struct {
    device: *Device,
    size: u64,
    usage: u32,
    /// Where it is bound, and its first byte there.
    memory: ?*DeviceMemory = null,
    offset: u64 = 0,
    data: ?[*]u8 = null,
};

/// How a buffer's offset in its memory is aligned: enough for any value
/// a shader reads from it.
pub const alignment = 16;

/// What a buffer needs of its memory: any type with something behind it.
/// One of texel usage is aligned to the device's
/// `min_texel_buffer_offset_alignment` as well, so that a view at an
/// offset of that limit's starts on it in memory: 64 bytes on the V3D,
/// as v3dv aligns every buffer to 256 (V3D_NON_COHERENT_ATOM_SIZE,
/// v3dv_device.c:3129; since 1.271).
pub fn requirements(buffer: *const Buffer) facet.MemoryRequirements {
    const texel_usage = facet.BUFFER_USAGE_UNIFORM_TEXEL_BUFFER | facet.BUFFER_USAGE_STORAGE_TEXEL_BUFFER;
    const texel_alignment = buffer.device.physical.properties.limits.min_texel_buffer_offset_alignment;
    const aligned: u64 = if (buffer.usage & texel_usage != 0) @max(alignment, texel_alignment) else alignment;
    return .{
        .size = std.mem.alignForward(u64, buffer.size, aligned),
        .alignment = aligned,
        .memory_type_bits = _memory.backedTypes(&buffer.device.physical.memory),
    };
}

/// The bytes of a bound buffer from `offset` on, `size` of them
/// (WHOLE_SIZE: to its end); null for a range past it, or a buffer not
/// bound.
pub fn bytes(buffer: *const Buffer, offset: u64, size: u64) ?[]u8 {
    const data = buffer.data orelse return null;
    if (offset > buffer.size) return null;
    const length = if (size == facet.WHOLE_SIZE) buffer.size - offset else size;
    if (length > buffer.size - offset) return null;
    return data[@intCast(offset)..][0..@intCast(length)];
}
