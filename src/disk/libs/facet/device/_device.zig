// SPDX-License-Identifier: MIT
//! A device. It is the program's own, made on the instance's physical
//! device, with its queue (queue/_queue.zig), where its command buffers
//! are played.

const sdk = @import("sdk");
const facet = sdk.facet;
const ExecBase = sdk.interface.exec.ExecBase;
const FacetBase = @import("../facet_base.zig").FacetBase;
const _instance = @import("../instance/_instance.zig");
const Instance = _instance.Instance;
const PhysicalDevice = _instance.PhysicalDevice;
const Queue = @import("../queue/_queue.zig").Queue;

pub const Device = struct {
    base: *FacetBase,
    sys: *ExecBase,
    instance: *Instance,
    physical: *PhysicalDevice,
    /// The one queue, when the device was made with it.
    queue: Queue,
    has_queue: bool = false,
    /// The blocks of memory allocated and not yet freed.
    allocations: u32 = 0,
    /// It was made with robustBufferAccess: what Mesa's vk_device keeps
    /// of its enabled features as its pipelines' robustness, uniform and
    /// storage buffers held to their ranges (vk_device.c:135-145,
    /// :299-302), which a compiled program reads (`compile.Robust`). The
    /// cores' functions are held to them whatever it says
    /// (getphysicaldevicefeatures.zig). Since 1.255.
    robust_buffer_access: bool = false,
    /// Its driver cannot carry on: nothing more is played or shown, and
    /// what is asked of it answers `error_device_lost`.
    lost: bool = false,

    pub fn isLost(device: *const Device) bool {
        return @atomicLoad(bool, &device.lost, .acquire);
    }

    pub fn lose(device: *Device) void {
        @atomicStore(bool, &device.lost, true, .release);
    }
};

/// The priority a queue's task runs at for a priority of 0.0 to 1.0 (null:
/// 0.5): -10 to 10 round `maker`'s.
pub fn taskPriority(maker: i8, priority: ?f32) i8 {
    const given = priority orelse 0.5;
    const clamped = if (given >= 0 and given <= 1) given else 0.5; // a NaN as well
    const step: i32 = @intFromFloat(@round((clamped - 0.5) * 20));
    return @intCast(@max(-128, @min(127, @as(i32, maker) + step)));
}
