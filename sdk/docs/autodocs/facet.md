# facet.library

facet.library's functions: three-dimensional drawing as Vulkan has
it - an instance, the devices, their memory, buffers and images,
render passes, pipelines whose shaders are the program's own
functions, and command buffers played on a queue - on the machine's
cores - and the swapchains that show what is drawn on a screen. Open
it with OpenLibrary("facet.library", 1); the structures are in
sdk.facet.

Generated from the source by `./zig build autodoc`.

## Index

- [AcquireNextImage](#acquirenextimage) - An image of the swapchain to draw into, its number written to `index`.
- [AllocateCommandBuffers](#allocatecommandbuffers) - Command buffers allocated from a pool.
- [AllocateDescriptorSets](#allocatedescriptorsets) - A descriptor set for each layout `info` names, into `sets`.
- [AllocateMemory](#allocatememory) - A block of the device's memory, of one of its memory types.
- [BeginCommandBuffer](#begincommandbuffer) - The command buffer's recording begun.
- [BindBufferMemory](#bindbuffermemory) - The buffer bound into a block of memory, at an offset.
- [BindImageMemory](#bindimagememory) - The image bound into a block of memory, at an offset.
- [CmdBeginQuery](#cmdbeginquery) - Recorded: query `query` of `pool` begun - what the draws and the dispatches until `CmdEndQuery` come to is counted into it.
- [CmdBeginRenderPass](#cmdbeginrenderpass) - Recorded: a render pass begun, drawing into a framebuffer.
- [CmdBindDescriptorSets](#cmdbinddescriptorsets) - Recorded: descriptor sets bound, from set `first_set` on.
- [CmdBindIndexBuffer](#cmdbindindexbuffer) - Recorded: the index buffer CmdDrawIndexed reads.
- [CmdBindPipeline](#cmdbindpipeline) - Recorded: the pipeline the draws after it draw with.
- [CmdBindVertexBuffers](#cmdbindvertexbuffers) - Recorded: vertex buffers bound, from binding `first_binding` on.
- [CmdBlitImage](#cmdblitimage) - Recorded: a rectangle of an image drawn over one of another, scaled.
- [CmdClearAttachments](#cmdclearattachments) - Recorded: parts of a render pass's attachments cleared, in the middle of it.
- [CmdClearColorImage](#cmdclearcolorimage) - Recorded: an image's levels and layers set to a colour.
- [CmdClearDepthStencilImage](#cmdcleardepthstencilimage) - Recorded: a depth image's pixels set to a depth.
- [CmdCopyBuffer](#cmdcopybuffer) - Recorded: bytes copied from one buffer to another.
- [CmdCopyBufferToImage](#cmdcopybuffertoimage) - Recorded: rectangles of texels copied from a buffer into an image.
- [CmdCopyImage](#cmdcopyimage) - Recorded: a rectangle of texels copied from one image to another, as they are.
- [CmdCopyImageToBuffer](#cmdcopyimagetobuffer) - Recorded: a rectangle of texels copied from an image to a buffer.
- [CmdCopyQueryPoolResults](#cmdcopyquerypoolresults) - Recorded: what `count` queries from `first` counted, written into a buffer as `GetQueryPoolResults` writes it into memory.
- [CmdDispatch](#cmddispatch) - Recorded: the compute function bound run, for each of the groups.
- [CmdDispatchIndirect](#cmddispatchindirect) - Recorded: as CmdDispatch, its numbers in a buffer.
- [CmdDraw](#cmddraw) - Recorded: vertices drawn, in the order they are in the vertex buffers.
- [CmdDrawIndexed](#cmddrawindexed) - Recorded: vertices drawn in the order the index buffer gives them.
- [CmdDrawIndexedIndirect](#cmddrawindexedindirect) - Recorded: draws whose numbers, as CmdDrawIndexed takes them, are in a buffer.
- [CmdDrawIndirect](#cmddrawindirect) - Recorded: draws whose numbers, as CmdDraw takes them, are in a buffer.
- [CmdEndQuery](#cmdendquery) - Recorded: the query ended - nothing after it is counted into it - and what it counted made available.
- [CmdEndRenderPass](#cmdendrenderpass) - Recorded: the render pass ended, and what it drew stored.
- [CmdExecuteCommands](#cmdexecutecommands) - Recorded: secondary command buffers played, in the order given.
- [CmdFillBuffer](#cmdfillbuffer) - Recorded: a run of a buffer set to one value, four bytes at a time.
- [CmdNextSubpass](#cmdnextsubpass) - Recorded: what the subpass drew stored, and the next subpass begun.
- [CmdPipelineBarrier](#cmdpipelinebarrier) - Recorded: a barrier between the work before it and the work after.
- [CmdPushConstants](#cmdpushconstants) - Recorded: bytes of push constants set.
- [CmdResetEvent](#cmdresetevent) - Recorded: the event reset once the work before it is done.
- [CmdResetQueryPool](#cmdresetquerypool) - Recorded: `count` queries from `first` set back to nothing counted and not available.
- [CmdResolveImage](#cmdresolveimage) - Recorded: the samples of a multisampled image averaged into an image of one sample, rectangle by rectangle.
- [CmdSetBlendConstants](#cmdsetblendconstants) - Recorded: the blend constants, for a pipeline that leaves them to commands.
- [CmdSetBlendConstantsAt](#cmdsetblendconstantsat) - Recorded: one colour attachment's own blend constants, for a pipeline that leaves them to commands.
- [CmdSetDepthBias](#cmdsetdepthbias) - Recorded: the depth bias, for a pipeline that leaves it to commands.
- [CmdSetDepthBounds](#cmdsetdepthbounds) - Recorded: the depth bounds, for a pipeline that leaves them to commands.
- [CmdSetEvent](#cmdsetevent) - Recorded: the event set once the work before it is done.
- [CmdSetLineWidth](#cmdsetlinewidth) - Recorded: the width of lines, for a pipeline that leaves it to commands.
- [CmdSetScissor](#cmdsetscissor) - Recorded: the scissor, for a pipeline that leaves it to commands.
- [CmdSetStencilCompareMask](#cmdsetstencilcomparemask) - Recorded: the stencil test's compare mask, for a pipeline that leaves it to commands.
- [CmdSetStencilReference](#cmdsetstencilreference) - Recorded: the stencil test's reference, for a pipeline that leaves it to commands.
- [CmdSetStencilWriteMask](#cmdsetstencilwritemask) - Recorded: the stencil test's write mask, for a pipeline that leaves it to commands.
- [CmdSetViewport](#cmdsetviewport) - Recorded: the viewport, for a pipeline that leaves it to commands.
- [CmdUpdateBuffer](#cmdupdatebuffer) - Recorded: bytes written into a buffer, kept with the command.
- [CmdWaitEvents](#cmdwaitevents) - Recorded: the work after it waits until each of the events is set.
- [CmdWriteTimestamp](#cmdwritetimestamp) - Recorded: the clock written into query `query` of `pool` when the command is played.
- [CreateBuffer](#createbuffer) - A buffer of so many bytes, for what its usage says.
- [CreateBufferView](#createbufferview) - A range of a buffer read as texels of a format, for a texel buffer descriptor.
- [CreateCommandPool](#createcommandpool) - A pool the device's command buffers are allocated from.
- [CreateComputePipelines](#createcomputepipelines) - `count` compute pipelines, one for each of `infos`, into `pipelines`.
- [CreateDescriptorPool](#createdescriptorpool) - A descriptor pool: the most sets it gives out at once.
- [CreateDescriptorSetLayout](#createdescriptorsetlayout) - A descriptor set layout: a set's bindings, each of a kind, with its descriptors.
- [CreateDevice](#createdevice) - A device of the program's own, with its queue.
- [CreateEvent](#createevent) - An event, reset: set by the host or by a queue's work, and waited for by a queue's work.
- [CreateFence](#createfence) - A fence: signalled by a queue when the submission it came with is done.
- [CreateFramebuffer](#createframebuffer) - A framebuffer: an image view for each of a render pass's attachments.
- [CreateGraphicsPipelines](#creategraphicspipelines) - `count` graphics pipelines, one for each of `infos`, into `pipelines`.
- [CreateImage](#createimage) - An image: a texture, an attachment, or what a copy moves.
- [CreateImageView](#createimageview) - A view of an image: the levels of it a texture descriptor samples, or what a framebuffer draws into.
- [CreateInstance](#createinstance) - A program's hold on the library, through which it finds the devices.
- [CreatePipelineCache](#createpipelinecache) - A pipeline cache: what pipelines are made faster with the next time, and what GetPipelineCacheData hands out to keep for another run.
- [CreatePipelineLayout](#createpipelinelayout) - A pipeline layout: the descriptor sets and the push constants a pipeline's shaders read.
- [CreateQueryPool](#createquerypool) - A query pool: `query_count` queries of one kind, nothing counted yet.
- [CreateRenderPass](#createrenderpass) - A render pass: the attachments it draws into, what each starts with and what is kept of it.
- [CreateSampler](#createsampler) - A sampler: the filter, the levels, the edges and the comparison a texture bound beside it is sampled with.
- [CreateScreenSurface](#createscreensurface) - A surface over a screen the program has opened, written to `surface`.
- [CreateSemaphore](#createsemaphore) - A semaphore: signalled by one submission, waited for by another.
- [CreateShaderModule](#createshadermodule) - A shader module: the vertex and fragment functions a `shader.Code` names.
- [CreateSwapchain](#createswapchain) - A swapchain on a surface, written to `swapchain`.
- [CreateWindowSurface](#createwindowsurface) - A surface over the inside of a window the program has opened, written to `surface`.
- [DestroyBuffer](#destroybuffer) - The buffer given back.
- [DestroyBufferView](#destroybufferview) - A buffer view given back.
- [DestroyCommandPool](#destroycommandpool) - The pool given back, and every command buffer allocated from it.
- [DestroyDescriptorPool](#destroydescriptorpool) - The descriptor pool given back, and every set allocated from it.
- [DestroyDescriptorSetLayout](#destroydescriptorsetlayout) - The descriptor set layout given back; the sets allocated with it stay.
- [DestroyDevice](#destroydevice) - The device given back, and its queue's task ended.
- [DestroyEvent](#destroyevent) - The event given back.
- [DestroyFence](#destroyfence) - The fence given back.
- [DestroyFramebuffer](#destroyframebuffer) - The framebuffer given back.
- [DestroyImage](#destroyimage) - The image given back.
- [DestroyImageView](#destroyimageview) - The view given back.
- [DestroyInstance](#destroyinstance) - The instance given back.
- [DestroyPipeline](#destroypipeline) - The pipeline given back: no submission still drawing with it.
- [DestroyPipelineCache](#destroypipelinecache) - The pipeline cache given back.
- [DestroyPipelineLayout](#destroypipelinelayout) - The pipeline layout given back.
- [DestroyQueryPool](#destroyquerypool) - The pool given back.
- [DestroyRenderPass](#destroyrenderpass) - The render pass given back.
- [DestroySampler](#destroysampler) - The sampler given back.
- [DestroySemaphore](#destroysemaphore) - The semaphore given back.
- [DestroyShaderModule](#destroyshadermodule) - The shader module given back; the pipelines made from it stay.
- [DestroySurface](#destroysurface) - The surface given back: every swapchain made on it destroyed first.
- [DestroySwapchain](#destroyswapchain) - The swapchain given back, and its images.
- [DeviceWaitIdle](#devicewaitidle) - Wait until every queue of the device has done all it was given.
- [EndCommandBuffer](#endcommandbuffer) - The command buffer's recording ended: it can be submitted.
- [EnumeratePhysicalDevices](#enumeratephysicaldevices) - The instance's physical devices.
- [FlushMappedMemoryRanges](#flushmappedmemoryranges) - What the host wrote through a mapping, in `ranges`, made the device's to read: nothing to do, every memory type being coherent.
- [FreeCommandBuffers](#freecommandbuffers) - Command buffers given back to the pool they came from.
- [FreeDescriptorSets](#freedescriptorsets) - `count` descriptor sets given back to the pool they came from.
- [FreeMemory](#freememory) - The block given back.
- [GetBufferMemoryRequirements](#getbuffermemoryrequirements) - What the buffer needs of the memory it is bound into.
- [GetDeviceMemoryCommitment](#getdevicememorycommitment) - How many bytes of a block the device has really put behind it.
- [GetDeviceQueue](#getdevicequeue) - A queue the device was made with.
- [GetEventStatus](#geteventstatus) - Whether an event is set, without waiting: `event_set` or `event_reset`.
- [GetFenceStatus](#getfencestatus) - Whether a fence is signalled, without waiting.
- [GetImageMemoryRequirements](#getimagememoryrequirements) - What the image needs of the memory it is bound into.
- [GetImageSparseMemoryRequirements](#getimagesparsememoryrequirements) - What binding an image sparsely asks of memory: nothing, no image being sparse.
- [GetImageSubresourceLayout](#getimagesubresourcelayout) - Where a level of an image lies in its memory, and how its rows do.
- [GetPhysicalDeviceFeatures](#getphysicaldevicefeatures) - What a physical device does, so that a program may ask before it is refused.
- [GetPhysicalDeviceFormatProperties](#getphysicaldeviceformatproperties) - What the device does with a format, in each tiling and in a buffer.
- [GetPhysicalDeviceImageFormatProperties](#getphysicaldeviceimageformatproperties) - The largest image of a format, type, tiling and usage, or `error_format_not_supported` where there is no such image at all.
- [GetPhysicalDeviceMemoryProperties](#getphysicaldevicememoryproperties) - The physical device's memory types and heaps.
- [GetPhysicalDeviceProperties](#getphysicaldeviceproperties) - What a physical device is, and the most it does.
- [GetPhysicalDeviceQueueFamilyProperties](#getphysicaldevicequeuefamilyproperties) - The physical device's queue families.
- [GetPhysicalDeviceSparseImageFormatProperties](#getphysicaldevicesparseimageformatproperties) - The blocks a sparse image of a format, type, sample count, usage and tiling would be bound in: none, no device having a sparse image.
- [GetPhysicalDeviceSurfaceCapabilities](#getphysicaldevicesurfacecapabilities) - What a swapchain on the surface can be, into `capabilities`.
- [GetPhysicalDeviceSurfaceFormats](#getphysicaldevicesurfaceformats) - The formats a swapchain on the surface can have into `formats`, at most `count.*` of them, and how many there are into `count`; null for `formats` counts alone.
- [GetPhysicalDeviceSurfacePresentModes](#getphysicaldevicesurfacepresentmodes) - The present modes of the surface into `modes`, at most `count.*` of them, and how many there are into `count`; null for `modes` counts alone.
- [GetPhysicalDeviceSurfaceSupport](#getphysicaldevicesurfacesupport) - Whether queue family `family` can present to the surface, into `supported`.
- [GetPipelineCacheData](#getpipelinecachedata) - What a pipeline cache holds, as bytes to keep and give to another CreatePipelineCache: Vulkan's header of 32 bytes, and nothing after it.
- [GetQueryPoolResults](#getquerypoolresults) - What `count` queries from `first` counted, written into `data`.
- [GetRenderAreaGranularity](#getrenderareagranularity) - The granularity of a render area on this device: the tile it draws in.
- [GetSwapchainImages](#getswapchainimages) - The swapchain's images into `images`, at most `count.*` of them, and how many there are into `count`; null for `images` counts alone.
- [InvalidateMappedMemoryRanges](#invalidatemappedmemoryranges) - What the device wrote, in `ranges`, made the host's to read through its mapping: nothing to do, every memory type being coherent.
- [MapMemory](#mapmemory) - The address of a block's memory, from an offset on.
- [MergePipelineCaches](#mergepipelinecaches) - What `sources` hold put into `destination`: nothing, none holding any.
- [QueueBindSparse](#queuebindsparse) - Memory bound to sparse buffers and images, in batches, by the queue: refused, no queue family binding sparse memory.
- [QueuePresent](#queuepresent) - Images handed to the queue to be shown, once the semaphores are signalled.
- [QueueSubmit](#queuesubmit) - Batches of work for the queue, played in order by its task.
- [QueueWaitIdle](#queuewaitidle) - Wait until the queue has done all it was given.
- [ResetCommandBuffer](#resetcommandbuffer) - The command buffer back to where it started.
- [ResetCommandPool](#resetcommandpool) - Every command buffer of the pool back to where it started.
- [ResetDescriptorPool](#resetdescriptorpool) - Every set allocated from the pool freed at once.
- [ResetEvent](#resetevent) - The event reset by the host.
- [ResetFences](#resetfences) - Fences back to unsignalled.
- [SetEvent](#setevent) - The event set by the host.
- [UnmapMemory](#unmapmemory) - The block's mapping ended.
- [UpdateDescriptorSets](#updatedescriptorsets) - Descriptors written into sets, and copied from one set to another.
- [WaitForFences](#waitforfences) - Wait until fences are signalled: all of them, or any.

## AcquireNextImage

An image of the swapchain to draw into, its number written to `index`.

**SYNOPSIS**

```zig
fn AcquireNextImage(base: *FacetBase, device: *facet.Device, swapchain: *facet.Swapchain, timeout: u64, semaphore: ?*facet.Semaphore, fence: ?*facet.Fence, index: *u32) facet.Result
```

**SINCE**

1.0. LVO -356.

**INPUTS**

- `device` - the device it was made with.
- `swapchain` - the swapchain.
- `timeout` - the nanoseconds to wait for one at most; WAIT_FOREVER_NS
  waits as long as it takes, 0 not at all.
- `semaphore`, `fence` - signalled when the image can be drawn into, or
  null.
- `index` - the image's number, as GetSwapchainImages lists them.

**RESULT**

`success`; `timeout`, or `not_ready` with a timeout of 0, when none
came free in time, or none will - each held by the program, or shown
with nothing presented after it; `error_out_of_date` when the surface's
size or format has changed, or the swapchain has been handed on;
`error_surface_lost` when the window the surface is over has closed;
`error_device_lost` once the device is lost.

**BEHAVIOR**

An image is handed out when the display no longer reads it: the one
shown comes free when the display has taken up the next presented. So
the semaphore and the fence are signalled as the call returns. A
swapchain of one image hands out the image shown, drawn while it is seen.

**CONTEXT**

- Waits: for an image to come free, at most `timeout`.
- Interrupts: no.
- Locks: no spinlock may be held; on a window's surface, no layer's
  lock either - its window is found under the screens' semaphore.
- Process: a Task will do.

**OWNERSHIP**

The image is the program's until it is presented.

**NOTES**

With two images, a frame is drawn into one while the other is shown,
and the next acquire waits for the display to take up the frame
presented: this is what holds a program to the display's rate.

**BUGS**

None known.

**SEE ALSO**

`QueuePresent`, `GetSwapchainImages`

**EXAMPLES**

```zig
var index: u32 = 0;
switch (fb.AcquireNextImage(device, swapchain.?, facet.WAIT_FOREVER_NS, acquired.?, null, &index)) {
    .success => {},
    .error_out_of_date => return remake(),
    .error_surface_lost => return error.WindowClosed,
    else => return error.NoImage,
}
```

## AllocateCommandBuffers

Command buffers allocated from a pool.

**SYNOPSIS**

```zig
fn AllocateCommandBuffers(base: *FacetBase, device: *facet.Device, info: *const facet.CommandBufferAllocateInfo, buffers: [*]?*facet.CommandBuffer) facet.Result
```

**SINCE**

1.0. LVO -132.

**INPUTS**

- `device` - the device.
- `info` - the pool, how many, and whether they are primary or secondary.
- `buffers` - where they are written, `info.command_buffer_count` of
  them; all null when it fails.

**RESULT**

`success`; `error_validation_failed` for a level that is none of
Vulkan's (VUID-VkCommandBufferAllocateInfo-level-parameter;
`error_feature_not_present` until 1.133); `error_out_of_host_memory`,
none allocated.

**BEHAVIOR**

Each buffer starts with nothing recorded, ready for
BeginCommandBuffer. A secondary one is played by CmdExecuteCommands; given
to QueueSubmit, it plays nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffers are the pool's, given back by FreeCommandBuffers or with it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`FreeCommandBuffers`, `BeginCommandBuffer`

**EXAMPLES**

```zig
var commands: [1]?*facet.CommandBuffer = undefined;
if (fb.AllocateCommandBuffers(device, &.{ .command_pool = pool.? }, &commands) != .success) return error.NoCommands;
```

## AllocateDescriptorSets

A descriptor set for each layout `info` names, into `sets`.

**SYNOPSIS**

```zig
fn AllocateDescriptorSets(base: *FacetBase, device: *facet.Device, info: *const facet.DescriptorSetAllocateInfo, sets: [*]?*facet.DescriptorSet) facet.Result
```

**SINCE**

1.0. LVO -256.

**INPUTS**

- `device` - the device.
- `info` - the pool, and a layout for each set.
- `sets` - where the sets are written, one for each layout; all null
  when it fails.

**RESULT**

`success`; `error_out_of_pool_memory` when the pool has given out its
most; `error_out_of_host_memory`. Either way none is allocated.

**BEHAVIOR**

A set's descriptors start empty: a shader reads null for each until it
is written (UpdateDescriptorSets).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The sets are the pool's: they go with it, with ResetDescriptorPool or
with FreeDescriptorSets.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`UpdateDescriptorSets`, `CmdBindDescriptorSets`, `FreeDescriptorSets`

**EXAMPLES**

```zig
var set: ?*facet.DescriptorSet = null;
_ = fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&set_layout) }, @ptrCast(&set));
```

## AllocateMemory

A block of the device's memory, of one of its memory types.

**SYNOPSIS**

```zig
fn AllocateMemory(base: *FacetBase, device: *facet.Device, info: *const facet.MemoryAllocateInfo, memory: *?*facet.DeviceMemory) facet.Result
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `device` - the device.
- `info` - how many bytes, and of which memory type.
- `memory` - where the block is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for no bytes, for a type the
device has not got, and for more than the type's heap holds
(VUID-VkMemoryAllocateInfo-allocationSize-07897,
VUID-vkAllocateMemory-pAllocateInfo-01714, -01713;
`error_out_of_device_memory` until 1.134, except that a block of the
lazily allocated type, which takes nothing, was made however far past
its heap, and the V3D panicked at a size in the last 12 KiB below
4 GiB); `error_out_of_device_memory` when no region with the type's
attributes has room; `error_out_of_host_memory`.

**BEHAVIOR**

The memory is exec's (AllocMem, with the attributes of the type's
heap): on the cores aligned to a cache line and not cleared, on the
V3D whole pages, cleared. Memory of the lazily allocated type takes
nothing: it is for an attachment whose pixels stay in the tiles, and
cannot be mapped.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: exec's memory list.
- Process: a Task will do.

**OWNERSHIP**

The block is the caller's, until FreeMemory. It is the calling task's
memory as exec's tools show it, and not private: the queue's task
reads and writes it.

**NOTES**

A few large blocks with many buffers and images bound into each cost
less than a block for each.

**BUGS**

None known.

**SEE ALSO**

`FreeMemory`, `MapMemory`, `GetPhysicalDeviceMemoryProperties`

**EXAMPLES**

```zig
var memory: ?*facet.DeviceMemory = null;
const info = facet.MemoryAllocateInfo{ .allocation_size = 1 << 20, .memory_type_index = 0 };
if (fb.AllocateMemory(device, &info, &memory) != .success) return error.NoMemory;
defer fb.FreeMemory(device, memory);
```

## BeginCommandBuffer

The command buffer's recording begun.

**SYNOPSIS**

```zig
fn BeginCommandBuffer(base: *FacetBase, buffer: *facet.CommandBuffer, info: *const facet.CommandBufferBeginInfo) facet.Result
```

**SINCE**

1.0. LVO -140.

**INPUTS**

- `buffer` - a command buffer that is not pending.
- `info` - how it is used: COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT for a
  buffer submitted once.

**RESULT**

`success`.

**BEHAVIOR**

What it recorded before is gone, its memory kept for this recording.
The Cmd calls that follow record into it until EndCommandBuffer.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffer stays its pool's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`EndCommandBuffer`, `ResetCommandBuffer`

**EXAMPLES**

```zig
_ = fb.BeginCommandBuffer(commands, &.{ .flags = facet.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT });
```

## BindBufferMemory

The buffer bound into a block of memory, at an offset.

**SYNOPSIS**

```zig
fn BindBufferMemory(base: *FacetBase, device: *facet.Device, buffer: *facet.Buffer, memory: *facet.DeviceMemory, offset: u64) facet.Result
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `device` - the device both are of.
- `buffer` - a buffer not yet bound.
- `memory` - the block.
- `offset` - where in it the buffer starts.

**RESULT**

`success`; `error_validation_failed` when the buffer does not fit
there - past the block's end, the offset not aligned as
GetBufferMemoryRequirements says, or a type the buffer may not be in -
or it is bound already (VUID-vkBindBufferMemory-memoryOffset-01031,
-None-10741, -None-10739, -memory-01035, -buffer-07459;
`error_out_of_device_memory` until 1.134).

**BEHAVIOR**

The buffer's bytes are the block's from `offset` on, for as long as
both last; what the program writes there through MapMemory is what the
queue reads.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The block stays the caller's to free, after the buffer is no longer in
use.

**NOTES**

Several buffers may be bound into one block side by side.

**BUGS**

None known.

**SEE ALSO**

`GetBufferMemoryRequirements`, `AllocateMemory`

**EXAMPLES**

```zig
if (fb.BindBufferMemory(device, vertices, memory, 0) != .success) return error.NoBind;
```

## BindImageMemory

The image bound into a block of memory, at an offset.

**SYNOPSIS**

```zig
fn BindImageMemory(base: *FacetBase, device: *facet.Device, image: *facet.Image, memory: *facet.DeviceMemory, offset: u64) facet.Result
```

**SINCE**

1.0. LVO -104.

**INPUTS**

- `device` - the device both are of.
- `image` - an image not yet bound.
- `memory` - the block.
- `offset` - where in it the image starts.

**RESULT**

`success`; `error_validation_failed` when the image does not fit
there - past the block's end, the offset not aligned as
GetImageMemoryRequirements says, or a type the image may not be in -
or it is bound already, as a swapchain's image always is: Vulkan has
those bound as they are handed out
(VUID-vkBindImageMemory-memoryOffset-01046, -None-10737, -None-10735,
-memory-01047, -image-07460; `error_out_of_device_memory` until 1.134).

**BEHAVIOR**

The image's texels are the block's from `offset` on, for as long as
both last, undefined until something is copied or drawn into them.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The block stays the caller's to free, after the image is no longer in
use.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetImageMemoryRequirements`, `AllocateMemory`, `CreateImageView`

**EXAMPLES**

```zig
if (fb.BindImageMemory(device, picture, memory, 0) != .success) return error.NoBind;
```

## CmdBeginQuery

Recorded: query `query` of `pool` begun - what the draws and the dispatches until `CmdEndQuery` come to is counted into it.

**SYNOPSIS**

```zig
fn CmdBeginQuery(base: *FacetBase, buffer: *facet.CommandBuffer, pool: *facet.QueryPool, query: u32, flags: u32) void
```

**SINCE**

1.29. LVO -468.

**INPUTS**

- `buffer` - a command buffer recording.
- `pool` - an occlusion or a statistics pool; a timestamp pool has
  nothing to begin and the command is left out of the frame, said in
  the log.
- `query` - which query of it; one past its last is left out the same
  way.
- `flags` - `QUERY_CONTROL_PRECISE`, which changes nothing: every
  sample is counted either way.

**RESULT**

None.

**BEHAVIOR**

An occlusion query counts the samples that passed the depth and the
stencil test and were not dropped by the fragment function; a statistics
query counts what each stage was given and handed on, one value for each
statistic the pool was made with.

What is counted is added to what the query holds, so a query begun and
ended twice over without a reset in between holds the sum. One begun
while another of the same pool is being counted into takes its place:
commands are played one after another, and the library counts into one
query at a time.

The pixels of a render pass are shaded when its tiles are drawn, at the
end of the pass: a query begun and ended inside a pass counts the draws
between them, and the count lands when the pass does.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool has to last until the work is done.

**NOTES**

Vulkan's rule that a query is reset before it is used holds here too:
a pool is made counting nothing, and `CmdResetQueryPool` puts it back.

**BUGS**

None known.

**SEE ALSO**

`CmdEndQuery`, `CmdResetQueryPool`, `CreateQueryPool`

**EXAMPLES**

```zig
fb.CmdBeginQuery(commands, counted, 0, 0);
fb.CmdDrawIndexed(commands, indices.len, 1, 0, 0, 0);
fb.CmdEndQuery(commands, counted, 0);
```

## CmdBeginRenderPass

Recorded: a render pass begun, drawing into a framebuffer.

**SYNOPSIS**

```zig
fn CmdBeginRenderPass(base: *FacetBase, buffer: *facet.CommandBuffer, info: *const facet.RenderPassBeginInfo, contents: facet.SubpassContents) void
```

**SINCE**

1.0. LVO -276.

**INPUTS**

- `buffer` - a command buffer recording.
- `info` - the render pass, the framebuffer, the rectangle drawn in, and
  the clear values: one for each attachment, in their order, up to the
  last that is cleared.
- `contents` - `inline`: the draws are recorded in this buffer.

**RESULT**

None.

**BEHAVIOR**

Played, the rasterizer's frame begins over the render area of the
framebuffer's colour attachment, cut to the framebuffer: cleared to the
colour attachment's clear value where its load op is CLEAR, else kept,
and with the stencil cleared to the depth attachment's, 0 where it has
none, and with the depth cleared to the depth attachment's - 1.0 where it has
none - as each tile starts. The draws until CmdEndRenderPass are
gathered; the tiles are drawn and stored when it ends. A pass begun in
another ends it first.

The tiles keep 8 bits a channel whatever the colour attachment's
format, and are drawn and blended so. Stored into R5G6B5 they are
dithered, 4 x 4 ordered over the image's pixels; kept from one, a pixel
is read as the least colour that packs to it again, so that what no
draw covers is stored as it was.

A pass whose framebuffer's colour image is not bound draws nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The clear values are copied as the command is recorded. The render
pass, the framebuffer and its views have to last until the work is
done.

**NOTES**

Draws are recorded between CmdBeginRenderPass and CmdEndRenderPass; a
draw recorded outside a pass draws nothing. The pass begins with its first
subpass: CmdNextSubpass goes on to the next.

**BUGS**

None known.

**SEE ALSO**

`CmdEndRenderPass`, `CreateRenderPass`, `CreateFramebuffer`

**EXAMPLES**

```zig
const clear = facet.ClearValue{ .color = .{ .float32 = .{ 0, 0, 0, 1 } } };
fb.CmdBeginRenderPass(commands, &.{ .render_pass = pass.?, .framebuffer = frame.?, .render_area = .{ .extent = .{ .width = 800, .height = 600 } }, .clear_value_count = 1, .clear_values = @ptrCast(&clear) }, .@"inline");
```

## CmdBindDescriptorSets

Recorded: descriptor sets bound, from set `first_set` on.

**SYNOPSIS**

```zig
fn CmdBindDescriptorSets(base: *FacetBase, buffer: *facet.CommandBuffer, bind_point: facet.PipelineBindPoint, layout: *facet.PipelineLayout, first_set: u32, count: u32, sets: [*]const *facet.DescriptorSet, dynamic_offset_count: u32, dynamic_offsets: ?[*]const u32) void
```

**SINCE**

1.0. LVO -296.

**INPUTS**

- `buffer` - a command buffer recording.
- `bind_point` - `graphics`; nothing is recorded for another.
- `layout` - the pipeline layout the sets are bound for.
- `first_set`, `count`, `sets` - the sets, from set `first_set` on.
- `dynamic_offset_count`, `dynamic_offsets` - one offset in bytes for
  each dynamic buffer descriptor of the sets bound, in the order the
  sets, their bindings and the elements of each run; null and 0 where
  there is none. Offsets past what the sets want are left alone, and a
  descriptor whose offset is missing is read from where it was written
  (since 1.35, `Capabilities.dynamic_descriptors`).

**RESULT**

None.

**BEHAVIOR**

The draws after it read the sets as `Resources.sets`, as they hold them
when the draws run. Sets past the fourth are not bound.

A `uniform_buffer_dynamic` or a `storage_buffer_dynamic` reads its
buffer from the offset given here, past the one its write gave, and
the range its write gave moves with it: that whole range is what a
function may read (`shader.Resources.buffer`, and `bufferAt` for an
element past the first). An offset that would take the range past the
buffer's end, which Vulkan forbids, leaves the descriptor reading as
not written. Until 1.160 the offset ate into the range instead, so a
descriptor shifted by its range's length or more read as not written
however large its buffer. The offsets are the binding's, not the set's: binding the same
set again with others is how one set serves draw after draw, each with
a range of its own.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The sets have to last until the work is done.

**NOTES**

Every pipeline layout reads set `n` the same way, so a set stays bound
across pipelines. A set holds at most
`PhysicalDeviceLimits.max_descriptor_set_dynamic_buffers` dynamic
buffer descriptors, which CreateDescriptorSetLayout holds it to.

**BUGS**

None known.

**SEE ALSO**

`AllocateDescriptorSets`, `UpdateDescriptorSets`, `CmdDraw`

**EXAMPLES**

```zig
fb.CmdBindDescriptorSets(commands, .graphics, layout.?, 0, 1, @ptrCast(&set), 0, null);
// The same set again, its one dynamic buffer read from 256 bytes in:
const offsets = [1]u32{256};
fb.CmdBindDescriptorSets(commands, .graphics, layout.?, 0, 1, @ptrCast(&set), 1, &offsets);
```

## CmdBindIndexBuffer

Recorded: the index buffer CmdDrawIndexed reads.

**SYNOPSIS**

```zig
fn CmdBindIndexBuffer(base: *FacetBase, buffer: *facet.CommandBuffer, index_buffer: *facet.Buffer, offset: u64, index_type: facet.IndexType) void
```

**SINCE**

1.0. LVO -292.

**INPUTS**

- `buffer` - a command buffer recording.
- `index_buffer` - the buffer.
- `offset` - where the indices start in it.
- `index_type` - `uint16` or `uint32`.

**RESULT**

None.

**BEHAVIOR**

An indexed draw reads its indices from here; one past the buffer's end
names no vertex, and leaves its triangle out.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffer has to last until the work is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdDrawIndexed`, `CmdBindVertexBuffers`

**EXAMPLES**

```zig
fb.CmdBindIndexBuffer(commands, indices.?, 0, .uint16);
```

## CmdBindPipeline

Recorded: the pipeline the draws after it draw with.

**SYNOPSIS**

```zig
fn CmdBindPipeline(base: *FacetBase, buffer: *facet.CommandBuffer, bind_point: facet.PipelineBindPoint, pipeline: *facet.Pipeline) void
```

**SINCE**

1.0. LVO -284.

**INPUTS**

- `buffer` - a command buffer recording.
- `bind_point` - `graphics`; nothing is recorded for another.
- `pipeline` - a graphics pipeline.

**RESULT**

None.

**BEHAVIOR**

The pipeline stays bound until another is, or the command buffer ends.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pipeline has to last until the work is done.

**NOTES**

A pipeline and the command buffer it is recorded into have to come
from one device, as Vulkan requires. Nothing is recorded for a
pipeline from another: each device's driver reads `Pipeline.driver` as
its own kind of object, so drawing with another device's pipeline
would hand the hardware whatever lay at that field. (Since 1.79.)

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`, `CmdDraw`

**EXAMPLES**

```zig
fb.CmdBindPipeline(commands, .graphics, pipeline.?);
```

## CmdBindVertexBuffers

Recorded: vertex buffers bound, from binding `first_binding` on.

**SYNOPSIS**

```zig
fn CmdBindVertexBuffers(base: *FacetBase, buffer: *facet.CommandBuffer, first_binding: u32, count: u32, buffers: [*]const *facet.Buffer, offsets: [*]const u64) void
```

**SINCE**

1.0. LVO -288.

**INPUTS**

- `buffer` - a command buffer recording.
- `first_binding` - the first binding bound.
- `count`, `buffers`, `offsets` - a buffer for each binding from it, and
  where its vertices start in it.

**RESULT**

None.

**BEHAVIOR**

A draw reads each attribute from its binding's buffer: a vertex's from
its offset, plus the binding's stride times the vertex, plus the
attribute's own offset. A value past the buffer's end is (0, 0, 0, 1).
Bindings past the fourth are not bound.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The arrays are copied as the command is recorded. The buffers have to
last until the work is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdDraw`, `CmdBindIndexBuffer`

**EXAMPLES**

```zig
const offset: u64 = 0;
fb.CmdBindVertexBuffers(commands, 0, 1, @ptrCast(&vertices), @ptrCast(&offset));
```

## CmdBlitImage

Recorded: a rectangle of an image drawn over one of another, scaled.

**SYNOPSIS**

```zig
fn CmdBlitImage(base: *FacetBase, buffer: *facet.CommandBuffer, source: *facet.Image, source_layout: facet.ImageLayout, destination: *facet.Image, destination_layout: facet.ImageLayout, region_count: u32, regions: [*]const facet.ImageBlit, filter: facet.Filter) void
```

**SINCE**

1.16. LVO -392.

**INPUTS**

- `buffer` - a command buffer recording.
- `source`, `destination` - images of formats whose features say
  BLIT_SRC and BLIT_DST (GetPhysicalDeviceFormatProperties, since
  1.126): of colour, or both of D16_UNORM.
- `source_layout`, `destination_layout` - not looked at.
- `region_count`, `regions` - the rectangles: corners the other way round
  turn it round.
- `filter` - NEAREST or LINEAR.

**RESULT**

None.

**BEHAVIOR**

Outside a render pass. Colours go by way of 8 bits a channel, and are
rounded into the destination's format, not dithered. What falls outside
the destination is left out, and the source's edge is read beyond it.

A source kept in its blocks is read out of them, texel by texel (since
1.44), and one kept as floats, or as channels of 16 bits, is read as a
sample reads it, each channel held to 0 to 1 and rounded to 8 bits:
since 1.126, where before a float one read as nothing and one of 8
bytes a texel as what lay past its first 4. Nothing here compresses or
makes floats, so a destination that keeps what it was given takes
nothing, as Vulkan does not allow a compressed one either.

A depth goes into an image of its own format, D16_UNORM, without a
filter, as Vulkan has it (VUID-vkCmdBlitImage-srcImage-00231, -00232):
each pixel takes the nearest one's depth as it lies (since 1.126). An
image with a stencil takes nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

What is given is copied as the command is recorded; the images and buffers
have to last until it has been played.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdCopyImage`

**EXAMPLES**

```zig
fb.CmdBlitImage(commands, from.?, .general, to.?, .general, 1, @ptrCast(&region), .linear);
```

## CmdClearAttachments

Recorded: parts of a render pass's attachments cleared, in the middle of it.

**SYNOPSIS**

```zig
fn CmdClearAttachments(base: *FacetBase, buffer: *facet.CommandBuffer, attachment_count: u32, attachments: [*]const facet.ClearAttachment, rect_count: u32, rects: [*]const facet.ClearRect) void
```

**SINCE**

1.16. LVO -400.

**INPUTS**

- `buffer` - a command buffer recording.
- `attachment_count`, `attachments` - what to clear: IMAGE_ASPECT_COLOR for
  the colour attachment, and IMAGE_ASPECT_DEPTH and IMAGE_ASPECT_STENCIL.
- `rect_count`, `rects` - where: inside the render area, and the layers,
  counted from the one each view begins at.

**RESULT**

None.

**BEHAVIOR**

Inside a render pass, whatever draws there before or after it. The scissor
and the pipeline bound have no part in it, and nothing bound changes.

A rectangle's layers are cleared, each of them, since 1.91, when a
framebuffer came to have layers: until then its `base_array_layer` and
`layer_count` were dropped, a framebuffer having the one. Layers past the
framebuffer's last are left alone - naming them is the program's error in
Vulkan - and so is a rectangle that begins past it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

What is given is copied as the command is recorded; the images and buffers
have to last until it has been played.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdBeginRenderPass`

**EXAMPLES**

```zig
fb.CmdClearAttachments(commands, 1, @ptrCast(&attachment), 1, @ptrCast(&rect));
```

## CmdClearColorImage

Recorded: an image's levels and layers set to a colour.

**SYNOPSIS**

```zig
fn CmdClearColorImage(base: *FacetBase, buffer: *facet.CommandBuffer, image: *facet.Image, layout: facet.ImageLayout, color: *const facet.ClearColorValue, range_count: u32, ranges: [*]const facet.ImageSubresourceRange) void
```

**SINCE**

1.27. LVO -444.

**INPUTS**

- `buffer` - a command buffer recording.
- `image` - the image cleared, which is not an attachment of the pass
  being recorded: this is a transfer, not a draw.
- `layout` - what the image is in, which this library does not act on.
- `color` - the colour, as `float32`: 0 to 1 a channel for a format of
  bytes, and since 1.61 whatever it says for a float one. An image of
  whole numbers reads `uint32` instead, or `int32` where its format is
  signed, as Vulkan has it (since 1.70).
- `range_count`, `ranges` - which levels and layers, by
  `base_mip_level`, `level_count`, `base_array_layer` and `layer_count`;
  `facet.REMAINING`, which both counts default to, reaches to the end.

**RESULT**

None.

**BEHAVIOR**

Every texel of each level and layer named is set to the colour. A level
or a layer the image does not have is left out. An image whose format
this cannot write a single texel of is left out and said to be in the
log: a compressed one, whose texels are written as whole blocks and
which nothing here compresses, and a depth one, which
`CmdClearDepthStencilImage` writes instead.

**A float image takes the channels as they were given** since 1.61
(`Capabilities.kept_floats`): the four floats are put into
the format's own texel the way a copy of one would be, so a channel
above 1 or below 0 goes in as far as the format reaches instead of
being rounded to a byte. Before 1.61 such an image was the one this
could not write and was left alone.

Whole levels are written, so the clear does not care how a level's
texels are laid out in memory: every one of them takes the same value.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The ranges are copied as the command is recorded. The image has to last
until the work is done.

**NOTES**

This is how a texture is cleared without a render pass over it, which
before wanted an attachment, a framebuffer and a pass of its own.

**BUGS**

None known.

**SEE ALSO**

`CmdClearAttachments` for an attachment of the pass being drawn,
`CmdFillBuffer`

**EXAMPLES**

```zig
const color = facet.ClearColorValue{ .float32 = .{ 0, 0, 0, 1 } };
const range = facet.ImageSubresourceRange{};
fb.CmdClearColorImage(commands, texture.?, .transfer_dst_optimal, &color, 1, @ptrCast(&range));
```

## CmdClearDepthStencilImage

Recorded: a depth image's pixels set to a depth.

**SYNOPSIS**

```zig
fn CmdClearDepthStencilImage(base: *FacetBase, buffer: *facet.CommandBuffer, image: *facet.Image, layout: u32, value: *const facet.ClearDepthStencilValue, range_count: u32, ranges: [*]const facet.ImageSubresourceRange) void
```

**SINCE**

1.30. LVO -488.

**INPUTS**

- `buffer` - a command buffer recording.
- `image` - the image cleared, a depth attachment's of `d16_unorm`,
  `s8_uint` or `d16_unorm_s8_uint`, which is not an attachment of the
  pass being recorded: this is a transfer, not a draw.
- `layout` - what the image is in, which this library does not act on.
  A `facet.ImageLayout`, as its five sibling commands take (since
  1.80; a bare `u32` before, so the layout had to be spelled as a
  number here and as a name there).
- `value` - the depth, 0 to 1, as the tiles hold one: 0 nearest, and
  the stencil, a byte, for a format that holds one (since 1.38).
- `range_count`, `ranges` - which levels and layers, by
  `base_mip_level`, `level_count`, `base_array_layer` and `layer_count`,
  and which of the two the range's `aspect_mask` asks for: a format
  that holds both has each cleared on its own. A range past the levels
  or the layers the image has is left out; such an image has had
  layers since 1.58 and levels since 1.63, each level's own rows
  cleared over the level's own size.

**RESULT**

None.

**BEHAVIOR**

Every pixel of the image is set to the depth, to the stencil, or to
both, as the range's aspects say and as the format holds. What the
aspects leave out is left as it is: the depth of a `d16_unorm_s8_uint`
image whose stencil alone was cleared still says what the pass stored.
An image this cannot write - one that is not a depth attachment's - is
left out of the frame and said to be in the log.

A transient depth image is left alone: its pixels live in the tiles and
there is nothing in memory to clear, which the render pass does as each
tile starts. It is not an error.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The ranges are copied as the command is recorded. The image has to last
until the work is done.

**NOTES**

This is for a depth or stencil image a render pass stores into
(`Capabilities.stored_depth`, `stored_stencil`): it is how
one is put back to the furthest depth, or to a stencil of its own,
without a pass over it. Where the pass clears its attachment itself
there is nothing for this to do.

**BUGS**

None known.

**SEE ALSO**

`CmdClearColorImage`, `CmdClearAttachments`, `CreateRenderPass`

**EXAMPLES**

```zig
const value = facet.ClearDepthStencilValue{ .depth = 1 };
const range = facet.ImageSubresourceRange{ .aspect_mask = facet.IMAGE_ASPECT_DEPTH };
fb.CmdClearDepthStencilImage(commands, depth.?, .undefined, &value, 1, @ptrCast(&range));
```

## CmdCopyBuffer

Recorded: bytes copied from one buffer to another.

**SYNOPSIS**

```zig
fn CmdCopyBuffer(base: *FacetBase, buffer: *facet.CommandBuffer, source: *facet.Buffer, destination: *facet.Buffer, region_count: u32, regions: [*]const facet.BufferCopy) void
```

**SINCE**

1.0. LVO -160.

**INPUTS**

- `buffer` - a command buffer recording.
- `source` - the buffer copied from.
- `destination` - the buffer copied into.
- `region_count`, `regions` - where in each, and how many bytes.

**RESULT**

None.

**BEHAVIOR**

Played, a region that lies past the end of either buffer is left out.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The regions are copied as the command is recorded. The buffers have to
last until the work is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdCopyBufferToImage`

**EXAMPLES**

```zig
const region = facet.BufferCopy{ .size = bytes };
fb.CmdCopyBuffer(commands, staging.?, vertices.?, 1, @ptrCast(&region));
```

## CmdCopyBufferToImage

Recorded: rectangles of texels copied from a buffer into an image.

**SYNOPSIS**

```zig
fn CmdCopyBufferToImage(base: *FacetBase, buffer: *facet.CommandBuffer, source: *facet.Buffer, image: *facet.Image, layout: facet.ImageLayout, region_count: u32, regions: [*]const facet.BufferImageCopy) void
```

**SINCE**

1.0. LVO -156.

**INPUTS**

- `buffer` - a command buffer recording.
- `source` - the buffer the texels are in, in rows, in the image's
  format.
- `image` - the image they go into: a texture, or rows.
- `layout` - the image's layout: TRANSFER_DST_OPTIMAL or GENERAL.
- `region_count`, `regions` - the rectangles: where each is in the
  buffer, and which level of the image and where in it.

**RESULT**

None.

**BEHAVIOR**

Played, each texel goes where the image keeps it: in a texture,
converted to its layout - into blocks, an 8888 texel spread, an R8G8B8A8
one put in the order the rasterizer keeps colours in - and in rows,
copied as it is. What lies outside the level, or past the end of the
buffer, is left out. A depth attachment takes nothing.

An image of a compressed format kept in its blocks
(`Capabilities.kept_compressed`, since 1.44) takes them as
they lie, nothing decoded: the buffer holds a row of blocks every
`buffer_row_length` texels, as Vulkan counts them, and the offsets are
on a multiple of 4 or the region is left out. One that is unpacked
instead takes the texels decoded. A float image kept as its floats
(`kept_floats`, since 1.45) takes them as they lie too, a texel at a
time; one that is unpacked takes them rounded to 8 bits a channel. One
of B4G4R4A4 or A1R5G5B5 (since 1.127) takes each word widened to 8 bits
a channel.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The regions are copied as the command is recorded. The buffer and the
image have to last until the work is done.

**NOTES**

Each level of a texture is a copy of its own: the library makes no levels.

**BUGS**

None known.

**SEE ALSO**

`CmdPipelineBarrier`, `CreateImage`

**EXAMPLES**

```zig
const region = facet.BufferImageCopy{ .image_extent = .{ .width = 256, .height = 256 } };
fb.CmdCopyBufferToImage(commands, staging.?, picture.?, .transfer_dst_optimal, 1, @ptrCast(&region));
```

## CmdCopyImage

Recorded: a rectangle of texels copied from one image to another, as they are.

**SYNOPSIS**

```zig
fn CmdCopyImage(base: *FacetBase, buffer: *facet.CommandBuffer, source: *facet.Image, source_layout: facet.ImageLayout, destination: *facet.Image, destination_layout: facet.ImageLayout, region_count: u32, regions: [*]const facet.ImageCopy) void
```

**SINCE**

1.16. LVO -388.

**INPUTS**

- `buffer` - a command buffer recording.
- `source`, `destination` - images of the same size of texel, whatever their
  formats: the bytes go as they are.
- `source_layout`, `destination_layout` - not looked at.
- `region_count`, `regions` - the rectangles.

**RESULT**

None.

**BEHAVIOR**

Outside a render pass. The part of a rectangle outside either image is
left out, and so are images of depth or stencil, which live in the tiles.

Two images that keep their blocks, of the one format, are copied block by
block (`Capabilities.kept_compressed`, since 1.44), their
offsets on a multiple of 4; a compressed image and an uncompressed one,
either way round, take nothing. Two that keep their floats, of the one
format, are copied texel by texel as they lie (`kept_floats`, since
1.45), and a float image beside one of another kind takes nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

What is given is copied as the command is recorded; the images and buffers
have to last until it has been played.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdBlitImage`, `CmdCopyImageToBuffer`, `CmdCopyBufferToImage`

**EXAMPLES**

```zig
fb.CmdCopyImage(commands, from.?, .general, to.?, .general, 1, @ptrCast(&facet.ImageCopy{ .extent = .{ .width = 64, .height = 64 } }));
```

## CmdCopyImageToBuffer

Recorded: a rectangle of texels copied from an image to a buffer.

**SYNOPSIS**

```zig
fn CmdCopyImageToBuffer(base: *FacetBase, buffer: *facet.CommandBuffer, image: *facet.Image, image_layout: facet.ImageLayout, destination: *facet.Buffer, region_count: u32, regions: [*]const facet.BufferImageCopy) void
```

**SINCE**

1.16. LVO -396.

**INPUTS**

- `buffer` - a command buffer recording.
- `image` - an image of colour.
- `image_layout` - not looked at.
- `destination` - the buffer.
- `region_count`, `regions` - the rectangles.

**RESULT**

None.

**BEHAVIOR**

Outside a render pass. In the buffer the texels are in rows, in the image's
format. The part of a rectangle outside the image, or past the buffer's
end, is left out.

An image kept in its blocks gives them back as they lie, a row of them
every `buffer_row_length` texels, its offsets on a multiple of 4
(`Capabilities.kept_compressed`, since 1.44). A float image
kept as its floats gives its texels back the same way (`kept_floats`,
since 1.45). One that was unpacked as it was copied in, either kind,
has nothing of its format to give and takes nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

What is given is copied as the command is recorded; the images and buffers
have to last until it has been played.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdCopyBufferToImage`, `CmdCopyImage`

**EXAMPLES**

```zig
fb.CmdCopyImageToBuffer(commands, picture.?, .general, readback.?, 1, @ptrCast(&region));
```

## CmdCopyQueryPoolResults

Recorded: what `count` queries from `first` counted, written into a buffer as `GetQueryPoolResults` writes it into memory.

**SYNOPSIS**

```zig
fn CmdCopyQueryPoolResults(base: *FacetBase, buffer: *facet.CommandBuffer, pool: *facet.QueryPool, first: u32, count: u32, destination: *facet.Buffer, offset: u64, stride: u64, flags: u32) void
```

**SINCE**

1.29. LVO -484.

**INPUTS**

- `buffer` - a command buffer recording.
- `pool`, `first`, `count` - the queries read.
- `destination`, `offset` - the buffer written and where in it.
- `stride` - the bytes from one query's values to the next.
- `flags` - as `GetQueryPoolResults` takes them, `QUERY_RESULT_WAIT`
  apart: the commands are played in order, so a query ended before this
  one is already written.

**RESULT**

None.

**BEHAVIOR**

Played, a copy whose values would lie past the end of the buffer is left
out and said to be in the log, as every command that will not fit is.
A query that is not available writes nothing unless `QUERY_RESULT_PARTIAL`
says to write what it has counted so far, and
`QUERY_RESULT_WITH_AVAILABILITY` puts a value after each query's saying
which it was.

`QUERY_RESULT_WAIT` is passed over: a value this command reads was
written by a command before it, which is finished by the time this one
is played.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool and the buffer have to last until the work is done.

**NOTES**

This is how a program keeps what a frame counted without waiting for it:
the values go into a buffer it reads when it pleases.

**BUGS**

None known.

**SEE ALSO**

`GetQueryPoolResults`, `CmdEndQuery`

**EXAMPLES**

```zig
fb.CmdCopyQueryPoolResults(commands, counted, 0, 1, readings, 0, 8, facet.QUERY_RESULT_64);
```

## CmdDispatch

Recorded: the compute function bound run, for each of the groups.

**SYNOPSIS**

```zig
fn CmdDispatch(base: *FacetBase, buffer: *facet.CommandBuffer, x: u32, y: u32, z: u32) void
```

**SINCE**

1.18. LVO -420.

**INPUTS**

- `buffer` - a command buffer recording, outside a render pass.
- `x`, `y`, `z` - how many groups along each axis: 65535 at most on
  each, `PhysicalDeviceLimits.max_compute_work_group_count` (since
  1.128).

**RESULT**

None.

**BEHAVIOR**

The function of the pipeline bound with `PipelineBindPoint.compute` is
called once for each group, given the descriptor sets bound for compute and
the push constants. What it writes is there for the commands after it. It
runs on the cores, the groups in no order and shared between them; the
dispatch ends when all are done. In a render pass it does nothing.

A group holds as many invocations as the function's entry declared
(`shader.computeGroup`), which the call is given in
`shader.Groups.local`: the function makes them itself, so one call runs
them all, one after the other, in whatever order it chooses. What they
share is `shader.Groups.shared`, as many bytes as the entry asked for,
found once for each worker of the dispatch and given back as it ends: a
group has it to itself while it runs, cleared for the first group a worker
takes and holding what the group before it left after that. Memory the
library could not find leaves `shared` null.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

Barriers are taken and need do nothing: the cores run a command at a time.

**BUGS**

None known.

**SEE ALSO**

`CreateComputePipelines`, `CmdDispatchIndirect`, `CmdBindDescriptorSets`,
`shader.computeGroup`

**EXAMPLES**

```zig
fb.CmdDispatch(commands, 16, 1, 1);
```

## CmdDispatchIndirect

Recorded: as CmdDispatch, its numbers in a buffer.

**SYNOPSIS**

```zig
fn CmdDispatchIndirect(base: *FacetBase, buffer: *facet.CommandBuffer, numbers: *facet.Buffer, offset: u64) void
```

**SINCE**

1.18. LVO -424.

**INPUTS**

- `buffer` - a command buffer recording, outside a render pass.
- `numbers` - the buffer they are in, a `facet.DispatchIndirectCommand`.
- `offset` - where.

**RESULT**

None.

**BEHAVIOR**

As `CmdDispatch`, with the numbers read as the command is played. If the
buffer ends before them, it does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`numbers` has to last until the work recorded is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdDispatch`, `CmdDrawIndirect`

**EXAMPLES**

```zig
fb.CmdDispatchIndirect(commands, numbers, 0);
```

## CmdDraw

Recorded: vertices drawn, in the order they are in the vertex buffers.

**SYNOPSIS**

```zig
fn CmdDraw(base: *FacetBase, buffer: *facet.CommandBuffer, vertex_count: u32, instance_count: u32, first_vertex: u32, first_instance: u32) void
```

**SINCE**

1.0. LVO -312.

**INPUTS**

- `buffer` - a command buffer recording, inside a render pass.
- `vertex_count` - how many vertices.
- `instance_count` - how many times they are drawn.
- `first_vertex` - the first: the vertices are it and those after it.
- `first_instance` - the first instance's number.

**RESULT**

None, but a `vertex_count` of more vertices than a draw works is not
recorded, and `EndCommandBuffer` then answers `error_feature_not_present`.

**BEHAVIOR**

Played inside a render pass, the vertices the draw names - from the
lowest to the highest - are read from the vertex buffers and given to
the pipeline's vertex function, in one batch for each instance; the
triangles are put together from them as the pipeline's topology says,
clipped, culled and set up, and gathered on the tiles they touch. The
fragment function colours them as the pass ends. A draw outside a render
pass, or without a pipeline bound, draws nothing.

A `vertex_count` of more than 1 048 576 is more than either device works,
and is refused as it is recorded. CmdDrawIndexed cannot be refused the
same way: what its indices reach is not known until it is played, so a
draw whose lowest index to highest spans more than that is left out of
the frame, with a line in the log and nothing said to the program.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

The vertex function is given each vertex's number and the instance's,
as Vulkan's vertex and instance indices.

**BUGS**

None known.

**SEE ALSO**

`CmdDrawIndexed`, `CmdBindPipeline`, `CmdBindVertexBuffers`

**EXAMPLES**

```zig
fb.CmdDraw(commands, 36, 1, 0, 0);
```

## CmdDrawIndexed

Recorded: vertices drawn in the order the index buffer gives them.

**SYNOPSIS**

```zig
fn CmdDrawIndexed(base: *FacetBase, buffer: *facet.CommandBuffer, index_count: u32, instance_count: u32, first_index: u32, vertex_offset: i32, first_instance: u32) void
```

**SINCE**

1.0. LVO -316.

**INPUTS**

- `buffer` - a command buffer recording, inside a render pass.
- `index_count` - how many indices.
- `instance_count` - how many times they are drawn.
- `first_index` - the first index read from the index buffer.
- `vertex_offset` - added to each index for its vertex.
- `first_instance` - the first instance's number.

**RESULT**

None.

**BEHAVIOR**

Played inside a render pass, the vertices the draw names - from the
lowest to the highest - are read from the vertex buffers and given to
the pipeline's vertex function, in one batch for each instance; the
triangles are put together from them as the pipeline's topology says,
clipped, culled and set up, and gathered on the tiles they touch. The
fragment function colours them as the pass ends. A draw outside a render
pass, or without a pipeline bound, draws nothing.

An index past the index buffer's end, or naming a vertex below 0, leaves
its triangle out.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

A shared vertex is worked once for each instance however many triangles
name it.

**BUGS**

None known.

**SEE ALSO**

`CmdDraw`, `CmdBindIndexBuffer`, `CmdBindPipeline`

**EXAMPLES**

```zig
fb.CmdDrawIndexed(commands, 36, 1, 0, 0, 0);
```

## CmdDrawIndexedIndirect

Recorded: draws whose numbers, as CmdDrawIndexed takes them, are in a buffer.

**SYNOPSIS**

```zig
fn CmdDrawIndexedIndirect(base: *FacetBase, buffer: *facet.CommandBuffer, numbers: *facet.Buffer, offset: u64, draw_count: u32, stride: u32) void
```

**SINCE**

1.17. LVO -408.

**INPUTS**

- `buffer` - a command buffer recording, in a render pass.
- `numbers` - the buffer they are in.
- `offset` - where the first draw's are.
- `draw_count` - how many draws.
- `stride` - the bytes from one draw's to the next: `facet.DrawIndexedIndirectCommand`'s at
  least, unless there is one draw at most.

**RESULT**

None.

**BEHAVIOR**

The numbers are read as the command is played, not as it is recorded, so
a program may write them after recording, up to the submission, and a
compute function played before it may too. Each draw is as `CmdDrawIndexed` with
those numbers. The draws past the end of the buffer are left out, and with
a `stride` too small nothing is recorded.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`numbers` has to last until the work recorded is done.

**NOTES**

The cores read the numbers, whichever device draws.

**BUGS**

None known.

**SEE ALSO**

`CmdDrawIndexed`, `CmdDispatchIndirect`

**EXAMPLES**

```zig
fb.CmdDrawIndexedIndirect(commands, numbers, 0, 2, @sizeOf(facet.DrawIndexedIndirectCommand));
```

## CmdDrawIndirect

Recorded: draws whose numbers, as CmdDraw takes them, are in a buffer.

**SYNOPSIS**

```zig
fn CmdDrawIndirect(base: *FacetBase, buffer: *facet.CommandBuffer, numbers: *facet.Buffer, offset: u64, draw_count: u32, stride: u32) void
```

**SINCE**

1.17. LVO -404.

**INPUTS**

- `buffer` - a command buffer recording, in a render pass.
- `numbers` - the buffer they are in.
- `offset` - where the first draw's are.
- `draw_count` - how many draws.
- `stride` - the bytes from one draw's to the next: `facet.DrawIndirectCommand`'s at
  least, unless there is one draw at most.

**RESULT**

None.

**BEHAVIOR**

The numbers are read as the command is played, not as it is recorded, so
a program may write them after recording, up to the submission, and a
compute function played before it may too. Each draw is as `CmdDraw` with
those numbers. The draws past the end of the buffer are left out, and with
a `stride` too small nothing is recorded.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`numbers` has to last until the work recorded is done.

**NOTES**

The cores read the numbers, whichever device draws.

**BUGS**

None known.

**SEE ALSO**

`CmdDraw`, `CmdDispatchIndirect`

**EXAMPLES**

```zig
fb.CmdDrawIndirect(commands, numbers, 0, 2, @sizeOf(facet.DrawIndirectCommand));
```

## CmdEndQuery

Recorded: the query ended - nothing after it is counted into it - and what it counted made available.

**SYNOPSIS**

```zig
fn CmdEndQuery(base: *FacetBase, buffer: *facet.CommandBuffer, pool: *facet.QueryPool, query: u32) void
```

**SINCE**

1.29. LVO -472.

**INPUTS**

- `buffer` - a command buffer recording.
- `pool`, `query` - the query `CmdBeginQuery` begun.

**RESULT**

None.

**BEHAVIOR**

The query is available from then on, which is what
`GetQueryPoolResults` answers `success` for. Its value is whole once the
submission is done: the pixels a pass shaded are counted while its tiles
are drawn, which is after the command that ended the query if the query
was ended inside the pass.

An end without a begin, or of another query than the one being counted
into, makes the query available with what it holds.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool has to last until the work is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdBeginQuery`, `GetQueryPoolResults`

**EXAMPLES**

```zig
fb.CmdEndQuery(commands, counted, 0);
```

## CmdEndRenderPass

Recorded: the render pass ended, and what it drew stored.

**SYNOPSIS**

```zig
fn CmdEndRenderPass(base: *FacetBase, buffer: *facet.CommandBuffer) void
```

**SINCE**

1.0. LVO -280.

**INPUTS**

- `buffer` - a command buffer recording, inside a render pass.

**RESULT**

None.

**BEHAVIOR**

Played, the tiles the draws touched are drawn - shared out between the
cores - and stored into the colour attachment; with a CLEAR load op the
whole render area is.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

This is where the work of a frame is done: the draws only gather it.

**BUGS**

None known.

**SEE ALSO**

`CmdBeginRenderPass`

**EXAMPLES**

```zig
fb.CmdEndRenderPass(commands);
```

## CmdExecuteCommands

Recorded: secondary command buffers played, in the order given.

**SYNOPSIS**

```zig
fn CmdExecuteCommands(base: *FacetBase, buffer: *facet.CommandBuffer, count: u32, secondaries: [*]const *facet.CommandBuffer) void
```

**SINCE**

1.17. LVO -412.

**INPUTS**

- `buffer` - a primary command buffer recording.
- `count`, `secondaries` - command buffers allocated with
  `CommandBufferLevel.secondary`, recorded and ended.

**RESULT**

None.

**BEHAVIOR**

Their commands are played where this command stands, inside or outside
a render pass, into the pass that is begun there. In a secondary command
buffer it does nothing, nor does a buffer given that is primary or not
ended count: it is left out.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The secondaries have to last, and stay as they are, until the work recorded is done.

**NOTES**

Vulkan leaves what a secondary finds bound undefined, and what the primary finds after it: here each goes on from what the last left. A program written for Vulkan binds what it uses, and that works.

**BUGS**

None known.

**SEE ALSO**

`AllocateCommandBuffers`, `BeginCommandBuffer`, `QueueSubmit`

**EXAMPLES**

```zig
fb.CmdExecuteCommands(primary, 1, @ptrCast(&secondary));
```

## CmdFillBuffer

Recorded: a run of a buffer set to one value, four bytes at a time.

**SYNOPSIS**

```zig
fn CmdFillBuffer(base: *FacetBase, buffer: *facet.CommandBuffer, destination: *facet.Buffer, offset: u64, size: u64, data: u32) void
```

**SINCE**

1.27. LVO -436.

**INPUTS**

- `buffer` - a command buffer recording.
- `destination` - the buffer written.
- `offset` - where the run starts, a multiple of four.
- `size` - how many bytes, a multiple of four, or `facet.WHOLE_SIZE`
  for the rest of the buffer from `offset`.
- `data` - the four bytes written over and over, as they lie in memory:
  the low byte first.

**RESULT**

None.

**BEHAVIOR**

Played, a run that lies past the end of the buffer is left out and said
to be in the log. An `offset` or a `size` that is not a multiple of four
is rounded down to one, as Vulkan asks of the program instead.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffer has to last until the work is done.

**NOTES**

What `CmdUpdateBuffer` is for one run of bytes, this is for one value
repeated: neither wants a staging buffer, a map or a submit of its own.

**BUGS**

None known.

**SEE ALSO**

`CmdUpdateBuffer`, `CmdCopyBuffer`, `CmdClearColorImage`

**EXAMPLES**

```zig
// Every index zeroed before the real ones are written.
fb.CmdFillBuffer(commands, indices.?, 0, facet.WHOLE_SIZE, 0);
```

## CmdNextSubpass

Recorded: what the subpass drew stored, and the next subpass begun.

**SYNOPSIS**

```zig
fn CmdNextSubpass(base: *FacetBase, buffer: *facet.CommandBuffer, contents: facet.SubpassContents) void
```

**SINCE**

1.21. LVO -428.

**INPUTS**

- `buffer` - a command buffer recording, inside a render pass of a further
  subpass.
- `contents` - whether the subpass's draws are in secondary command
  buffers. Not looked at: either may be played.

**RESULT**

None.

**BEHAVIOR**

A subpass with other attachments than the one before it is a pass of its
own: it stores what was drawn, and begins with the clear values
CmdBeginRenderPass was given. One with the same attachments goes on in the
same tiles, the depth with them, and only the pipelines it can bind differ.

Past the last subpass, or outside a pass, nothing is recorded. A pipeline
bound stays bound, though Vulkan would have one made for the subpass.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

A subpass of several colour attachments is played over for each of them from where it began, with what was bound then.

**BUGS**

None known.

**SEE ALSO**

`CmdBeginRenderPass`, `CmdEndRenderPass`, `CreateRenderPass`

**EXAMPLES**

```zig
fb.CmdNextSubpass(commands, .@"inline");
```

## CmdPipelineBarrier

Recorded: a barrier between the work before it and the work after.

**SYNOPSIS**

```zig
fn CmdPipelineBarrier(base: *FacetBase, buffer: *facet.CommandBuffer, src_stage_mask: u32, dst_stage_mask: u32, dependency_flags: u32, memory_barrier_count: u32, memory_barriers: ?[*]const facet.MemoryBarrier, buffer_barrier_count: u32, buffer_barriers: ?[*]const facet.BufferMemoryBarrier, image_barrier_count: u32, image_barriers: ?[*]const facet.ImageMemoryBarrier) void
```

**SINCE**

1.0. LVO -152.

**INPUTS**

- `buffer` - a command buffer recording.
- `src_stage_mask`, `dst_stage_mask` - the stages before and after
  (PIPELINE_STAGE_*).
- `dependency_flags` - 0.
- `memory_barrier_count`, `memory_barriers` - what memory is written
  before and read after.
- `buffer_barrier_count`, `buffer_barriers` - the same for buffers.
- `image_barrier_count`, `image_barriers` - the same for images, and
  the layouts they go from and to.

**RESULT**

None.

**BEHAVIOR**

A queue plays its commands one after the other, each finished before
the next starts, and a layout changes nothing in memory: the barrier
is kept in its place in the recording, and has nothing to wait for
when it is played. A program written for any device records it all
the same.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The arrays are the caller's, read during the call.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdCopyBufferToImage`, `QueueSubmit`

**EXAMPLES**

```zig
const barrier = facet.ImageMemoryBarrier{
    .dst_access_mask = facet.ACCESS_TRANSFER_WRITE,
    .old_layout = .undefined,
    .new_layout = .transfer_dst_optimal,
    .image = picture.?,
};
fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_TOP_OF_PIPE, facet.PIPELINE_STAGE_TRANSFER, 0, 0, null, 0, null, 1, @ptrCast(&barrier));
```

## CmdPushConstants

Recorded: bytes of push constants set.

**SYNOPSIS**

```zig
fn CmdPushConstants(base: *FacetBase, buffer: *facet.CommandBuffer, layout: *facet.PipelineLayout, stage_flags: u32, offset: u32, size: u32, values: *const anyopaque) void
```

**SINCE**

1.0. LVO -300.

**INPUTS**

- `buffer` - a command buffer recording.
- `layout` - the pipeline layout they are set for.
- `stage_flags` - the stages that read them.
- `offset`, `size` - which bytes, inside the first 128.
- `values` - `size` bytes.

**RESULT**

None.

**BEHAVIOR**

The draws after it read the push constants as `Resources.push`, every
stage the same bytes. Bytes not set are 0 as each command buffer
starts. A range past byte 128 is not recorded.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The bytes are copied as the command is recorded.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreatePipelineLayout`, `CmdDraw`

**EXAMPLES**

```zig
fb.CmdPushConstants(commands, layout.?, facet.SHADER_STAGE_VERTEX, 0, @sizeOf(Matrix), &transform);
```

## CmdResetEvent

Recorded: the event reset once the work before it is done.

**SYNOPSIS**

```zig
fn CmdResetEvent(base: *FacetBase, buffer: *facet.CommandBuffer, event: *facet.Event, stage_mask: u32) void
```

**SINCE**

1.129. LVO -572.

**INPUTS**

- `buffer` - a command buffer recording, outside a render pass.
- `event` - the event.
- `stage_mask` - the stages whose work before it is done first
  (PIPELINE_STAGE_*), PIPELINE_STAGE_HOST not among them.

**RESULT**

None.

**BEHAVIOR**

Played, it resets the event, as lavapipe's queue does
(`handle_event_reset2`, lvp_execute.c:3414-3422), the queue having
done every command before it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The event is the caller's, and has to last until the work is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdSetEvent`, `ResetEvent`

**EXAMPLES**

```zig
fb.CmdResetEvent(commands, uploaded.?, facet.PIPELINE_STAGE_TRANSFER);
```

## CmdResetQueryPool

Recorded: `count` queries from `first` set back to nothing counted and not available.

**SYNOPSIS**

```zig
fn CmdResetQueryPool(base: *FacetBase, buffer: *facet.CommandBuffer, pool: *facet.QueryPool, first: u32, count: u32) void
```

**SINCE**

1.29. LVO -476.

**INPUTS**

- `buffer` - a command buffer recording.
- `pool` - the pool.
- `first`, `count` - the queries reset; those past its last are left
  alone.

**RESULT**

None.

**BEHAVIOR**

Played in its turn, as every command is: a reset recorded before the
draws of a frame leaves the queries counting that frame alone, which is
how a frame loop reads one pool over and over.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool has to last until the work is done.

**NOTES**

A pool is made counting nothing, so the first frame needs no reset; the
ones after it do, and Vulkan asks for one before every use.

**BUGS**

None known.

**SEE ALSO**

`CmdBeginQuery`, `CreateQueryPool`

**EXAMPLES**

```zig
fb.CmdResetQueryPool(commands, counted, 0, 1);
```

## CmdResolveImage

Recorded: the samples of a multisampled image averaged into an image of one sample, rectangle by rectangle.

**SYNOPSIS**

```zig
fn CmdResolveImage(base: *FacetBase, buffer: *facet.CommandBuffer, source: *facet.Image, source_layout: facet.ImageLayout, destination: *facet.Image, destination_layout: facet.ImageLayout, region_count: u32, regions: [*]const facet.ImageResolve) void
```

**SINCE**

1.101. LVO -524.

**INPUTS**

- `buffer` - a command buffer recording.
- `source` - an image of four samples a pixel.
- `destination` - an image of one sample, of the source's format.
- `source_layout`, `destination_layout` - not looked at.
- `region_count`, `regions` - the rectangles, and the layers of each.

**RESULT**

None.

**BEHAVIOR**

Outside a render pass. Each pixel of a rectangle of the destination is
the average of the source's samples at the same place in its rectangle:
for each channel, the samples' sum over their count, rounded to the
nearest, as Mesa's resolve averages them. What falls outside either
image is left out. A source not of four samples, a destination of more
than one, or two formats, none of which Vulkan has a program give,
resolve nothing.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

What is given is copied as the command is recorded; the images have to
last until it has been played.

**NOTES**

Only a device that draws four samples makes an image of them
(`Capabilities.multisampling`): the cores since 1.112, and the V3D
not yet (docs/facet-vulkan10.md item 61, V5).

**BUGS**

None known.

**SEE ALSO**

`CmdCopyImage`, `CmdBlitImage`, `CreateRenderPass`

**EXAMPLES**

```zig
const region = facet.ImageResolve{ .extent = .{ .width = 800, .height = 600, .depth = 1 } };
fb.CmdResolveImage(commands, drawn.?, .transfer_src_optimal, shown.?, .transfer_dst_optimal, 1, @ptrCast(&region));
```

## CmdSetBlendConstants

Recorded: the blend constants, for a pipeline that leaves them to commands.

**SYNOPSIS**

```zig
fn CmdSetBlendConstants(base: *FacetBase, buffer: *facet.CommandBuffer, constants: *const [4]f32) void
```

**SINCE**

1.12. LVO -368.

**INPUTS**

- `buffer` - a command buffer recording.
- `constants` - red, green, blue and alpha, 0 to 1.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline whose blend constants are dynamic mix
by these, every colour attachment of the subpass by the one set, as in
Vulkan. It also forgets what CmdSetBlendConstantsAt set for any
attachment of its own (since 1.51).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The constants are copied as the command is recorded.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdSetBlendConstantsAt`, `CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.CmdSetBlendConstants(commands, &.{ 1, 0.5, 0.25, 1 });
```

## CmdSetBlendConstantsAt

Recorded: one colour attachment's own blend constants, for a pipeline that leaves them to commands.

**SYNOPSIS**

```zig
fn CmdSetBlendConstantsAt(base: *FacetBase, buffer: *facet.CommandBuffer, attachment: u32, constants: *const [4]f32) void
```

**SINCE**

1.51. LVO -520.

**INPUTS**

- `buffer` - a command buffer recording.
- `attachment` - which colour attachment of the subpass, 0 to 3.
- `constants` - red, green, blue and alpha, 0 to 1.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline whose blend constants are dynamic mix
that one colour attachment by these, and the others by whatever they had:
what CmdSetBlendConstants set over all of them, or their own set before.
facet.library's own, where Vulkan has the one set a pipeline shares
between its attachments - which matters where a subpass draws several
together and one fragment call writes them all (every subpass of
several on the cores since 1.230; one carrying facet's own
SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER from 1.51), there being no replay
left to set them between.

A later CmdSetBlendConstants sets the one set again over every
attachment, and forgets what this set for any of them. An `attachment`
past the subpass's does nothing.

The pipeline's own constants win where it has them
(`PipelineColorBlendStateCreateInfo.attachment_constants`,
`blend_constants`): a command sets only what a pipeline left to one.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The constants are copied as the command is recorded.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdSetBlendConstants`, `CreateGraphicsPipelines`, `CreateRenderPass`

**EXAMPLES**

```zig
// The second attachment of a G-buffer mixed by a constant of its own.
fb.CmdSetBlendConstantsAt(commands, 1, &.{ 0.25, 0.25, 0.25, 1 });
```

## CmdSetDepthBias

Recorded: the depth bias, for a pipeline that leaves it to commands.

**SYNOPSIS**

```zig
fn CmdSetDepthBias(base: *FacetBase, buffer: *facet.CommandBuffer, constant: f32, clamp: f32, slope: f32) void
```

**SINCE**

1.34. LVO -500.

**INPUTS**

- `buffer` - a command buffer recording.
- `constant` - how many of the smallest difference the depth
  attachment holds are added; 65535ths of the range for `d16_unorm`.
- `clamp` - the most of the depth range a triangle may be moved by,
  or the least where it is negative; 0 for no limit.
- `slope` - how much of the triangle's steepest slope is added, in
  depth over a pixel.

**RESULT**

None.

**BEHAVIOR**

The draws after it, with a pipeline whose depth bias is dynamic
(`DynamicState.depth_bias`) and whose `depth_bias_enable` is true, move
their triangles' depth by these before it is tested and written. A
pipeline that gave the numbers itself is not touched by this, and one
without `depth_bias_enable` adds nothing whatever is set here.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The three numbers are copied as the command is recorded.

**NOTES**

Only triangles are moved, as in Vulkan: points and lines, and triangles
drawn as their edges or corners, are drawn where they are. The bias is
worked out once a triangle, from the depth plane the rasterizer set up,
so it costs nothing a pixel.

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`, `GetPhysicalDeviceFeatures`, `CmdSetBlendConstants`

**EXAMPLES**

```zig
// The decal lifted off the wall it is on: a unit of depth, and a
// little more where the wall is seen at an angle.
fb.CmdSetDepthBias(commands, 1, 0, 1.5);
```

## CmdSetDepthBounds

Recorded: the depth bounds, for a pipeline that leaves them to commands.

**SYNOPSIS**

```zig
fn CmdSetDepthBounds(base: *FacetBase, buffer: *facet.CommandBuffer, min: f32, max: f32) void
```

**SINCE**

1.40. LVO -516.

**INPUTS**

- `buffer` - a command buffer recording.
- `min`, `max` - the depths, 0 to 1, a pixel's **stored** depth has to
  lie between to be drawn; outside 0 to 1 they are held to it.

**RESULT**

None.

**BEHAVIOR**

The draws after it, with a pipeline whose depth bounds are dynamic
(`DynamicState.depth_bounds`) and whose `depth_bounds_test_enable` is
true, drop a pixel whose depth attachment holds a depth outside these.
It is the depth already there that is looked at, not the one being
drawn, and the test comes before the stencil's: a pixel the bounds drop
leaves the stencil as it is.

A pipeline that gave the numbers itself is not touched by this, and one
without `depth_bounds_test_enable` drops nothing whatever is set here.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The two numbers are copied as the command is recorded.

**NOTES**

`min` above `max` keeps nothing, as in Vulkan, and a pass whose depth
attachment is only in the tiles still has a depth to look at: the
clear's, where nothing was drawn. A draw whose bounds are tested is
drawn a pixel at a time, as one with a stencil test is, so it costs
more than the quads the fast paths walk.

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`, `GetPhysicalDeviceFeatures`, `CmdSetDepthBias`

**EXAMPLES**

```zig
// The nearer half of the depth alone: a light's volume, drawn only
// where what is there is near enough to be lit.
fb.CmdSetDepthBounds(commands, 0, 0.5);
```

## CmdSetEvent

Recorded: the event set once the work before it is done.

**SYNOPSIS**

```zig
fn CmdSetEvent(base: *FacetBase, buffer: *facet.CommandBuffer, event: *facet.Event, stage_mask: u32) void
```

**SINCE**

1.129. LVO -568.

**INPUTS**

- `buffer` - a command buffer recording, outside a render pass.
- `event` - the event.
- `stage_mask` - the stages whose work before it is done first
  (PIPELINE_STAGE_*).

**RESULT**

None.

**BEHAVIOR**

Played, it sets the event, as lavapipe's queue does
(`handle_event_set2`, lvp_execute.c:3401-3412): the queue has done
every command before it, in whatever stage, when it gets there. A
CmdWaitEvents after it in the queue's order finds the event set, and
GetEventStatus says so from then on.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The event is the caller's, and has to last until the work is done.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdResetEvent`, `CmdWaitEvents`, `GetEventStatus`

**EXAMPLES**

```zig
fb.CmdCopyBuffer(commands, staging, vertices, 1, @ptrCast(&region));
fb.CmdSetEvent(commands, uploaded.?, facet.PIPELINE_STAGE_TRANSFER);
```

## CmdSetLineWidth

Recorded: the width of lines, for a pipeline that leaves it to commands.

**SYNOPSIS**

```zig
fn CmdSetLineWidth(base: *FacetBase, buffer: *facet.CommandBuffer, width: f32) void
```

**SINCE**

1.14. LVO -372.

**INPUTS**

- `buffer` - a command buffer recording.
- `width` - in pixels.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline whose line width is dynamic draw their
lines this wide.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.CmdSetLineWidth(commands, 2);
```

## CmdSetScissor

Recorded: the scissor, for a pipeline that leaves it to commands.

**SYNOPSIS**

```zig
fn CmdSetScissor(base: *FacetBase, buffer: *facet.CommandBuffer, first_scissor: u32, count: u32, scissors: [*]const facet.Rect2D) void
```

**SINCE**

1.0. LVO -308.

**INPUTS**

- `buffer` - a command buffer recording.
- `first_scissor`, `count`, `scissors` - scissor 0, the one there is,
  and any after it, which are not looked at.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline whose scissor is dynamic draw only
inside it, and inside the render area.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The scissor is copied as the command is recorded.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdSetViewport`, `CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.CmdSetScissor(commands, 0, 1, @ptrCast(&facet.Rect2D{ .extent = .{ .width = 800, .height = 600 } }));
```

## CmdSetStencilCompareMask

Recorded: the stencil test's compare mask, for a pipeline that leaves it to commands.

**SYNOPSIS**

```zig
fn CmdSetStencilCompareMask(base: *FacetBase, buffer: *facet.CommandBuffer, face_mask: u32, value: u32) void
```

**SINCE**

1.15. LVO -376.

**INPUTS**

- `buffer` - a command buffer recording.
- `face_mask` - the faces it is for: STENCIL_FACE_FRONT, STENCIL_FACE_BACK
  or STENCIL_FACE_FRONT_AND_BACK.
- `value` - its low 8 bits.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline that leaves this to commands test
their stencil by it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.CmdSetStencilCompareMask(commands, facet.STENCIL_FACE_FRONT_AND_BACK, 1);
```

## CmdSetStencilReference

Recorded: the stencil test's reference, for a pipeline that leaves it to commands.

**SYNOPSIS**

```zig
fn CmdSetStencilReference(base: *FacetBase, buffer: *facet.CommandBuffer, face_mask: u32, value: u32) void
```

**SINCE**

1.15. LVO -384.

**INPUTS**

- `buffer` - a command buffer recording.
- `face_mask` - the faces it is for: STENCIL_FACE_FRONT, STENCIL_FACE_BACK
  or STENCIL_FACE_FRONT_AND_BACK.
- `value` - its low 8 bits.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline that leaves this to commands test
their stencil by it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.CmdSetStencilReference(commands, facet.STENCIL_FACE_FRONT_AND_BACK, 1);
```

## CmdSetStencilWriteMask

Recorded: the stencil test's write mask, for a pipeline that leaves it to commands.

**SYNOPSIS**

```zig
fn CmdSetStencilWriteMask(base: *FacetBase, buffer: *facet.CommandBuffer, face_mask: u32, value: u32) void
```

**SINCE**

1.15. LVO -380.

**INPUTS**

- `buffer` - a command buffer recording.
- `face_mask` - the faces it is for: STENCIL_FACE_FRONT, STENCIL_FACE_BACK
  or STENCIL_FACE_FRONT_AND_BACK.
- `value` - its low 8 bits.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline that leaves this to commands test
their stencil by it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.CmdSetStencilWriteMask(commands, facet.STENCIL_FACE_FRONT_AND_BACK, 1);
```

## CmdSetViewport

Recorded: the viewport, for a pipeline that leaves it to commands.

**SYNOPSIS**

```zig
fn CmdSetViewport(base: *FacetBase, buffer: *facet.CommandBuffer, first_viewport: u32, count: u32, viewports: [*]const facet.Viewport) void
```

**SINCE**

1.0. LVO -304.

**INPUTS**

- `buffer` - a command buffer recording.
- `first_viewport`, `count`, `viewports` - viewport 0, the one there is,
  and any after it, which are not looked at.

**RESULT**

None.

**BEHAVIOR**

The draws after it with a pipeline whose viewport is dynamic draw
through it; a pipeline with a viewport of its own draws through that.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The viewport is copied as the command is recorded.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdSetScissor`, `CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.CmdSetViewport(commands, 0, 1, @ptrCast(&facet.Viewport{ .width = 800, .height = 600 }));
```

## CmdUpdateBuffer

Recorded: bytes written into a buffer, kept with the command.

**SYNOPSIS**

```zig
fn CmdUpdateBuffer(base: *FacetBase, buffer: *facet.CommandBuffer, destination: *facet.Buffer, offset: u64, size: u64, data: *const anyopaque) void
```

**SINCE**

1.27. LVO -440.

**INPUTS**

- `buffer` - a command buffer recording.
- `destination` - the buffer written.
- `offset` - where the bytes go, a multiple of four.
- `size` - how many, a multiple of four and at most 65536
  (`most_update_bytes`).
- `data` - the bytes, read as the command is recorded.

**RESULT**

None.

**BEHAVIOR**

The bytes are copied into the command buffer as this is recorded, so
what `data` points at may go as soon as it returns. A `size` over
`most_update_bytes` records nothing. Played, a run that lies past the
end of the buffer is left out and said to be in the log.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The bytes become the command buffer's own. The destination has to last
until the work is done.

**NOTES**

For a small write this takes a staging buffer, a map and a submit out of
the way; the bytes travel in the command buffer instead, which is why
there is a limit on them.

**BUGS**

None known.

**SEE ALSO**

`CmdFillBuffer`, `CmdCopyBuffer`

**EXAMPLES**

```zig
const matrix: [16]f32 = transform;
fb.CmdUpdateBuffer(commands, uniforms.?, 0, @sizeOf(@TypeOf(matrix)), &matrix);
```

## CmdWaitEvents

Recorded: the work after it waits until each of the events is set.

**SYNOPSIS**

```zig
fn CmdWaitEvents(base: *FacetBase, buffer: *facet.CommandBuffer, event_count: u32, events: [*]const *facet.Event, src_stage_mask: u32, dst_stage_mask: u32, memory_barrier_count: u32, memory_barriers: ?[*]const facet.MemoryBarrier, buffer_barrier_count: u32, buffer_barriers: ?[*]const facet.BufferMemoryBarrier, image_barrier_count: u32, image_barriers: ?[*]const facet.ImageMemoryBarrier) void
```

**SINCE**

1.129. LVO -576.

**INPUTS**

- `buffer` - a command buffer recording.
- `event_count`, `events` - the events, one at least.
- `src_stage_mask` - the stages of the CmdSetEvents that set them,
  and PIPELINE_STAGE_HOST for those the host sets (PIPELINE_STAGE_*).
- `dst_stage_mask` - the stages of the work after it that waits.
- `memory_barrier_count`, `memory_barriers`,
  `buffer_barrier_count`, `buffer_barriers`, `image_barrier_count`,
  `image_barriers` - what memory is written before and read after, as
  for CmdPipelineBarrier.

**RESULT**

None.

**BEHAVIOR**

Played, it has the queue's task wait until every one of the events is
set, as lavapipe's queue does (`handle_wait_events2`,
lvp_execute.c:3424-3433), leaving each set; then the commands after it
go on. Where lavapipe spins, the task sleeps until a SetEvent wakes it.
An event set by a CmdSetEvent earlier in the queue's order, or by the
host before the work was submitted, as Vulkan has it, is set already:
nothing is waited for. The barriers are what CmdPipelineBarrier's are
and change nothing, the queue doing each command before the next, so
the command is the wait alone; Mesa's runtime makes it the wait and
that barrier (`vk_common_CmdWaitEvents`, vk_synchronization.c:307-370).
No event at all records nothing, as there.

**CONTEXT**

- Waits: no; the queue's task waits when it is played.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The arrays are the caller's, read during the call. The events are the
caller's, and have to last until the work is done.

**NOTES**

An event the host sets after the work is submitted still lets the
queue go on when it is set: Vulkan 1.0 had a program wait so, and has
it set first since (its queue forward progress section). Until it is
set nothing after it on the queue is done, and an event nothing sets
holds the queue for ever.

**BUGS**

None known.

**SEE ALSO**

`CmdSetEvent`, `SetEvent`, `CmdPipelineBarrier`

**EXAMPLES**

```zig
fb.CmdWaitEvents(commands, 1, @ptrCast(&uploaded), facet.PIPELINE_STAGE_TRANSFER, facet.PIPELINE_STAGE_VERTEX_INPUT, 0, null, 0, null, 0, null);
```

## CmdWriteTimestamp

Recorded: the clock written into query `query` of `pool` when the command is played.

**SYNOPSIS**

```zig
fn CmdWriteTimestamp(base: *FacetBase, buffer: *facet.CommandBuffer, stage: u32, pool: *facet.QueryPool, query: u32) void
```

**SINCE**

1.29. LVO -480.

**INPUTS**

- `buffer` - a command buffer recording.
- `stage` - the `PIPELINE_STAGE_` the time is asked for at; every stage
  is the same moment here, see below.
- `pool` - a timestamp pool; one of another kind is left out of the
  frame and said to be in the log.
- `query` - which query of it.

**RESULT**

None.

**BEHAVIOR**

The value is the E-clock in microseconds, which is what
`PhysicalDeviceLimits.timestamp_period` of 1000 says; the query is
available from then on.

The commands of a buffer are played one after another, each finished
before the next starts - on the cores by the queue's task itself, on the
V3D by waiting for the frame's interrupts - so a timestamp is the moment
everything recorded before it was done, whatever `stage` asks for. Two
of them round a render pass measure that pass.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool has to last until the work is done.

**NOTES**

Without timer.device there is no clock to read, and the queue family
says so with `timestamp_valid_bits` 0: Vulkan asks every
`vkCmdWriteTimestamp` for a queue family whose bits are not 0. One
written all the same is 0, which is all a value with no meaningful bits
can be, and is available like any other, so that a read that waits for
it is not left waiting for ever. Until 1.93 its pool could not be made,
and this was never reached.

**BUGS**

None known.

**SEE ALSO**

`CreateQueryPool`, `GetQueryPoolResults`

**EXAMPLES**

```zig
fb.CmdWriteTimestamp(commands, facet.PIPELINE_STAGE_TOP_OF_PIPE, times, 0);
fb.CmdBeginRenderPass(commands, &begin, .@"inline");
// ... the frame ...
fb.CmdEndRenderPass(commands);
fb.CmdWriteTimestamp(commands, facet.PIPELINE_STAGE_BOTTOM_OF_PIPE, times, 1);
```

## CreateBuffer

A buffer of so many bytes, for what its usage says.

**SYNOPSIS**

```zig
fn CreateBuffer(base: *FacetBase, device: *facet.Device, info: *const facet.BufferCreateInfo, buffer: *?*facet.Buffer) facet.Result
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `device` - the device.
- `info` - its size, and what it is for (BUFFER_USAGE_*).
- `buffer` - where the buffer is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for a size of nothing
(VUID-VkBufferCreateInfo-size-00912; `error_out_of_device_memory` until
1.134); `error_out_of_host_memory`.

**BEHAVIOR**

The buffer has no memory until BindBufferMemory binds it into some;
GetBufferMemoryRequirements says what it needs. The usage is what the
program says it does with it, and is not checked.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the caller's, until DestroyBuffer; the memory it is
bound into stays the caller's to free.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`DestroyBuffer`, `GetBufferMemoryRequirements`, `BindBufferMemory`

**EXAMPLES**

```zig
var vertices: ?*facet.Buffer = null;
const info = facet.BufferCreateInfo{ .size = @sizeOf(@TypeOf(cube)), .usage = facet.BUFFER_USAGE_VERTEX_BUFFER };
if (fb.CreateBuffer(device, &info, &vertices) != .success) return error.NoBuffer;
```

## CreateBufferView

A range of a buffer read as texels of a format, for a texel buffer descriptor.

**SYNOPSIS**

```zig
fn CreateBufferView(base: *FacetBase, device: *facet.Device, info: *const facet.BufferViewCreateInfo, view: *?*facet.BufferView) facet.Result
```

**SINCE**

1.32. LVO -492.

**INPUTS**

- `device` - the device whose buffer it is.
- `info.buffer` - a buffer made with `BUFFER_USAGE_UNIFORM_TEXEL_BUFFER`,
  or `BUFFER_USAGE_STORAGE_TEXEL_BUFFER` for one a function writes
  through, and bound to memory.
- `info.format` - how the bytes are read: `r8g8b8a8_unorm`,
  `b8g8r8a8_unorm`, `r5g6b5_unorm_pack16`, `r32_sfloat`,
  `r32g32_sfloat`, `r32g32b32_sfloat`, `r32g32b32a32_sfloat`; since
  1.54 one channel, two or four of 8, 16 or 32 bits - a `_unorm` read
  as 0 to 1, a `_uint` or a `_sint` as the whole number itself, and
  `r16_sfloat`, `r16g16_sfloat` and `r16g16b16a16_sfloat` as
  half-floats; and since 1.68 the `_snorm` of the 8- and 16-bit ones,
  read as -1 to 1, `r8_srgb`, `r8g8_srgb`, `r8g8b8a8_srgb` and
  `b8g8r8a8_srgb`, read through sRGB's transfer function, the A8B8G8R8
  words (`_unorm` and `_srgb`, and since 1.127 `_snorm`, `_uint` and
  `_sint`), the four 2-10-10-10 words, `b10g11r11_ufloat_pack32` and
  `e5b9g9r9_ufloat_pack32`, and `r32g32b32_uint` and `_sint`. Those
  are the formats whose `buffer_features` say `UNIFORM_TEXEL_BUFFER`,
  which `GetPhysicalDeviceFormatProperties` tells: the same on every
  device but the three of three channels of 32 bits, which the V3D,
  whose TMU reads its texel buffers, takes none of (since 1.271).
- `info.offset` - the first byte of the texels, a multiple of
  `PhysicalDeviceLimits.min_texel_buffer_offset_alignment`, whatever
  the format's size (since 1.125; a multiple of the format's size
  before): 16 on the cores, and 64 on the V3D (since 1.271; 16
  before), where a buffer of texel usage is aligned to it in its
  memory (`GetBufferMemoryRequirements`).
- `info.range` - how many bytes of them, a multiple of the format's
  size; `facet.WHOLE_SIZE` reaches the end of the buffer.
- `view` - where the view goes.

**RESULT**

`success`; `error_feature_not_present` where the device has no texel
buffers; `error_validation_failed` for a format no view takes, whose
features have neither texel buffer bit, or one whose features have not
got the bit of each texel usage the buffer was made with (since 1.260)
(VUID-VkBufferViewCreateInfo-format-08778, -format-08779;
`error_format_not_supported` until 1.135), for a buffer not made for
them (-buffer-00932; `error_feature_not_present` until 1.133), and for
an offset that is not on the limit or is past
the buffer's end, a range that is not a multiple of the format's size,
is 0, or reaches past the buffer's end, or a buffer with no memory
(-buffer-02750, -buffer-02751, -offset-00925, -range-00929,
-range-00928, -offset-00931, -buffer-00935;
`error_initialization_failed` until 1.134, and a range past the end
was cut to it where a texel was left there);
`error_out_of_host_memory`.

**BEHAVIOR**

The view holds the buffer, the format and the range, and nothing of the
bytes: they are read where they lie, as the buffer's memory holds them.
So a program writing the buffer through its mapped memory is seen by
the next function that reads the view, with no copy anywhere.

A range given is held to the buffer as Vulkan has it: one reaching
past its end is refused (VUID-VkBufferViewCreateInfo-offset-00931).
Until 1.134 it was cut to the end, and refused only where less than a
texel was left there. `WHOLE_SIZE` is the bytes from the offset to the
end, as many whole texels as they hold, which Vulkan has be "the
nearest smaller multiple" of a texel and does not ask to be one: where
less than a texel is left the view has none, and a function reads 0
from it, as it does past the last texel of any view
(`shader.Texels.at`). Until 1.134 such a view was refused.

The offset is held to the limit alone, as Vulkan has it
(VUID-VkBufferViewCreateInfo-buffer-02750, -buffer-02751, which were
-offset-00926 when 1.125 said so): a texel is read a byte at a
time, so nothing asks it to start on a multiple of its own size, and
three channels of 32 bits, 12 bytes, may start at 16, which no power
of two that is a limit could have said otherwise. lavapipe and v3dv
look at the offset no further (`lvp_CreateBufferView`,
lvp_image.c:785-817; `v3dv_CreateBufferView`, v3dv_image.c:885-940), their
limits llvmpipe's 16 (lp_screen.c:288) and the V3D's texture unit's 64
(`V3D_TMU_TEXEL_ALIGN`, v3d_limits.h:60), which this library's V3D will
want the day its texture unit reads a texel buffer; until then its
texel buffers are read by the cores'.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The view is the caller's, given back by `DestroyBufferView`. The buffer
has to outlive it, and the view has to outlive every set it is written
into and every submission reading one.

**NOTES**

This is how a function reads bytes as a format rather than as a Zig
type: a storage buffer wants the program and the data to agree on a
struct, where a texel buffer reads what a file or another machine
handed over. `shader.Resources.texels` gives the function a
`shader.Texels`, whose `at` reads a texel as four floats and `colorAt`
as 0xAARRGGBB, whatever the format. Since 1.54 `intAt` reads it as four
whole numbers as well, and `setInt` writes it from them, which is what
a 32-bit integer format wants: a value past 2^24 is more than `at`'s
float carries exactly.

No vertex attribute is read in the formats 1.54 added, and on the V3D
no image is kept in one either: there they say `UNIFORM_TEXEL_BUFFER`
and `STORAGE_TEXEL_BUFFER` in `buffer_features` and nothing else. On
the cores the 16-bit `_unorm` ones and `r8g8_unorm` are images as well
since 1.69 (`Capabilities.wide_channels`), and the whole numbers since
1.70 (`Capabilities.whole_textures`). The two that were already image
formats, `r8_unorm` and `r16g16b16a16_sfloat`, keep what they had and
gain these.

**BUGS**

None known.

**SEE ALSO**

`DestroyBufferView`, `UpdateDescriptorSets`, `CreateDescriptorSetLayout`

**EXAMPLES**

```zig
var view: ?*facet.BufferView = null;
_ = fb.CreateBufferView(device, &.{ .buffer = buffer.?, .format = .r32g32b32a32_sfloat }, &view);
```

## CreateCommandPool

A pool the device's command buffers are allocated from.

**SYNOPSIS**

```zig
fn CreateCommandPool(base: *FacetBase, device: *facet.Device, info: *const facet.CommandPoolCreateInfo, pool: *?*facet.CommandPool) facet.Result
```

**SINCE**

1.0. LVO -120.

**INPUTS**

- `device` - the device.
- `info` - its queue family, 0, and its flags
  (COMMAND_POOL_CREATE_*).
- `pool` - where the pool is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for a queue family the device
has not got (VUID-vkCreateCommandPool-queueFamilyIndex-01937;
`error_initialization_failed` until 1.134); `error_out_of_host_memory`.

**BEHAVIOR**

The pool keeps its command buffers: DestroyCommandPool frees all of
them, ResetCommandPool resets all of them. Each buffer may be reset on
its own whatever the flags say.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool is the caller's, until DestroyCommandPool.

**NOTES**

A pool and its buffers are used by one task at a time: recording into
two buffers of one pool from two tasks at once is the program's to
keep apart.

**BUGS**

None known.

**SEE ALSO**

`DestroyCommandPool`, `AllocateCommandBuffers`

**EXAMPLES**

```zig
var pool: ?*facet.CommandPool = null;
if (fb.CreateCommandPool(device, &.{ .flags = facet.COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER }, &pool) != .success) return error.NoPool;
```

## CreateComputePipelines

`count` compute pipelines, one for each of `infos`, into `pipelines`.

**SYNOPSIS**

```zig
fn CreateComputePipelines(base: *FacetBase, device: *facet.Device, cache: ?*facet.PipelineCache, count: u32, infos: [*]const facet.ComputePipelineCreateInfo, pipelines: [*]?*facet.Pipeline) facet.Result
```

**SINCE**

1.18. LVO -416.

**INPUTS**

- `device` - the device.
- `cache` - a pipeline cache, or null; it holds no pipeline, and
  nothing is looked up in it or put into it (since 1.130).
- `count`, `infos` - each pipeline's function, of stage
  SHADER_STAGE_COMPUTE, and layout. The function's own entry says what a
  group of it holds: its invocations and the bytes they share
  (`shader.computeGroup`).
- `pipelines` - where each is written; null for one that could not be
  made.

**RESULT**

`success`; else what the first that could not be made came to:
`error_invalid_shader_nv` for a stage that is not of a compute function
the module has; `error_validation_failed` for a workgroup over the
device's limits (VUID-RuntimeSpirv-x-06429, -y-06430, -z-06431,
-x-06432, -Workgroup-06530; `error_feature_not_present` until 1.133);
`error_feature_not_present` for a stage whose `specialization_info`
names a constant on a device that does not compile the stage's SPIR-V
(since 1.80, on every device until 1.274); `error_validation_failed`
for a `specialization_info` whose entries are not inside its data, or
name one constant twice (since 1.274); `error_out_of_host_memory`, and
`error_out_of_device_memory` where the device found no memory for its
program (since 1.195). Those made are made either way.

**BEHAVIOR**

A compute function runs on the cores, whichever device it was made on,
unless the device compiles the SPIR-V the module shipped beside it: a
CM5's V3D runs a compute shader it makes code of on its QPUs, through
its compute shader dispatcher, and the function of one it does not -
past 256 invocations a group, of Workgroup memory, of a barrier - on
the cores (since 1.195).

A group of more than one invocation is still one call of the function:
what the pipeline carries from the entry is the group's size and the bytes
its invocations share, which CmdDispatch hands the function
(`shader.Groups.local`, `shader.Groups.shared`) for it to make the
invocations itself. A group over `PhysicalDeviceLimits`'
`max_compute_work_group_size` along an axis, or holding more invocations
than `max_compute_work_group_invocations`, or sharing more than
`max_compute_shared_memory_size` bytes, is refused here rather than cut
to what fits.

Specialization constants are honoured by a device that compiles the
stage's SPIR-V: a CM5's V3D compiles a compute shader with the values
`specialization_info` gives its constants, as spirv_to_nir specializes
the module it reads (vk_nir.c:279-284, vtn_constants.c:80-101), a
workgroup size among them, and refuses the pipeline with
`error_feature_not_present` where it cannot, rather than run the
function, which knows nothing of them (since 1.274). The cores refuse
every stage whose `specialization_info` names any (`map_entry_count`
above 0), as every device did from 1.80 to 1.273, rather than run it
with the constants dropped; before 1.80 the pointer was read by nothing
and no one was told. A `SpecializationInfo` of no entries specializes
nothing, as in Vulkan, and is made: a program that fills the struct for
every stage and leaves it empty where it has no constants is not
turned away.

**CONTEXT**

- Waits: yes, for memory.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pipeline is the caller's, given back by DestroyPipeline. The module
may go once it is made, not the function it names.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CmdDispatch`, `CmdBindPipeline`, `shader.compute`, `shader.computeGroup`

**EXAMPLES**

```zig
const info = facet.ComputePipelineCreateInfo{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = module.? }, .layout = layout.? };
var pipeline: [1]?*facet.Pipeline = undefined;
if (fb.CreateComputePipelines(device, null, 1, @ptrCast(&info), &pipeline) != .success) return error.NoPipeline;
```

## CreateDescriptorPool

A descriptor pool: the most sets it gives out at once.

**SYNOPSIS**

```zig
fn CreateDescriptorPool(base: *FacetBase, device: *facet.Device, info: *const facet.DescriptorPoolCreateInfo, pool: *?*facet.DescriptorPool) facet.Result
```

**SINCE**

1.0. LVO -244.

**INPUTS**

- `device` - the device.
- `info` - the most sets, the descriptors of each kind, and whether its
  sets may be freed one by one.
- `pool` - where the pool is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for a pool of no sets
(VUID-VkDescriptorPoolCreateInfo-descriptorPoolOverallocation-09227;
`error_initialization_failed` until 1.134); `error_out_of_host_memory`.

**BEHAVIOR**

The pool counts the sets it has given out against `max_sets`. The
descriptors of each kind are not counted: a set takes what its layout
needs, from the caller's memory, as it is allocated.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool is the caller's, until DestroyDescriptorPool, and the sets it
gives out are the pool's.

**NOTES**

Sets may be freed one by one whether or not the pool was made with
DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET.

**BUGS**

None known.

**SEE ALSO**

`AllocateDescriptorSets`, `ResetDescriptorPool`, `DestroyDescriptorPool`

**EXAMPLES**

```zig
const size = facet.DescriptorPoolSize{ .type = .sampled_image, .descriptor_count = 4 };
var pool: ?*facet.DescriptorPool = null;
_ = fb.CreateDescriptorPool(device, &.{ .max_sets = 4, .pool_size_count = 1, .pool_sizes = @ptrCast(&size) }, &pool);
```

## CreateDescriptorSetLayout

A descriptor set layout: a set's bindings, each of a kind, with its descriptors.

**SYNOPSIS**

```zig
fn CreateDescriptorSetLayout(base: *FacetBase, device: *facet.Device, info: *const facet.DescriptorSetLayoutCreateInfo, layout: *?*facet.DescriptorSetLayout) facet.Result
```

**SINCE**

1.0. LVO -228.

**INPUTS**

- `device` - the device.
- `info` - the bindings, in any order.
- `layout` - where the layout is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for a kind of descriptor that is
none of Vulkan's (VUID-VkDescriptorSetLayoutBinding-descriptorType-parameter;
`error_feature_not_present` until 1.133); `error_feature_not_present`
for a kind the device has not got (below), for samplers of the layout's
own on a device without `Capabilities.immutable_samplers`, a binding
numbered past 255, or more than 65535 descriptors;
`error_validation_failed` for a binding given twice
(VUID-VkDescriptorSetLayoutCreateInfo-binding-00279;
`error_initialization_failed` until 1.134);
`error_out_of_host_memory`.

**BEHAVIOR**

The kinds are sampler, combined_image_sampler, sampled_image,
storage_image, uniform_buffer, storage_buffer, uniform_texel_buffer,
storage_texel_buffer, uniform_buffer_dynamic, storage_buffer_dynamic
and, since 1.37, input_attachment: all eleven of Vulkan's. A binding
not given has no descriptors, and neither has one given with a count
of 0. A binding's descriptors are an array, read by a shader as
element 0 on (shader.Resources).

Some kinds want a device that has them, others answering
`error_feature_not_present`: a storage image `storage_images` (every
device since 1.217, the V3D's functions on the cores writing it where
its TMU reads it), a texel
buffer `texel_buffers`, a dynamic buffer `dynamic_descriptors` (and no
more of them in one set than
`PhysicalDeviceLimits.max_descriptor_set_dynamic_buffers`), and an
input attachment `input_attachments` - the cores, and since 1.216 the
V3D, whose fragment programs read one through the TMU.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The layout is the caller's, until DestroyDescriptorSetLayout. The
bindings are read during the call alone.

**NOTES**

A fragment function of a fixed form samples either as it was compiled
to (sdk.facet.shader.textured) or through the sampler bound beside the
texture (shader.FixedKind.texture_sampled), which is what a combined
image sampler is for. Stage flags are not looked at: every stage reads
every binding.

**A sampler of the layout's own** is taken since 1.49
(`immutable_samplers`, `Capabilities.immutable_samplers`): on
a `sampler` or `combined_image_sampler` binding the layout holds one
sampler for each of the binding's descriptors, and every set made of
the layout starts with them in its slots. A write of a combined image
sampler into such a binding brings the texture and leaves the sampler;
a write of a sampler alone changes nothing. The samplers have to last
as long as the sets do, as a written one does. On a binding of another
kind the pointer is passed over, as Vulkan passes it over.

**BUGS**

None known.

**SEE ALSO**

`CreatePipelineLayout`, `AllocateDescriptorSets`, `UpdateDescriptorSets`

**EXAMPLES**

```zig
const binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .sampled_image, .stage_flags = facet.SHADER_STAGE_FRAGMENT };
var set_layout: ?*facet.DescriptorSetLayout = null;
_ = fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&binding) }, &set_layout);
```

## CreateDevice

A device of the program's own, with its queue.

**SYNOPSIS**

```zig
fn CreateDevice(base: *FacetBase, physical: *facet.PhysicalDevice, info: *const facet.DeviceCreateInfo, device: *?*facet.Device) facet.Result
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `physical` - the physical device it is made on.
- `info` - its queues: none, or one of family 0.
- `device` - where the device is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for queues the device has not
got - of a family other than its one, more than one, or the family
asked for twice (VUID-VkDeviceQueueCreateInfo-queueFamilyIndex-00381,
-queueCount-00382, VUID-VkDeviceCreateInfo-queueFamilyIndex-02802,
-pQueueCreateInfos-06755; `error_initialization_failed` until 1.134);
`error_feature_not_present` for a feature asked for that the device
has not got; `error_initialization_failed` when the device's queue
cannot be started - the V3D's hardware not coming up, or the memory
the queue's player or its task's stack wants not being had;
`error_out_of_host_memory`.

**BEHAVIOR**

The device's queue plays its command buffers on a task of its own,
at the priority the queue was given: 0.5 the caller's own, 0.0 ten
below it, 1.0 ten above.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The device is the caller's, until DestroyDevice; it has to go before
the instance it was made from.

**NOTES**

A device has no features to switch on: what it does, it does.

**BUGS**

None known.

**SEE ALSO**

`DestroyDevice`, `GetDeviceQueue`, `GetPhysicalDeviceQueueFamilyProperties`

**EXAMPLES**

```zig
const queue_info = facet.DeviceQueueCreateInfo{ .queue_family_index = 0 };
var device: ?*facet.Device = null;
if (fb.CreateDevice(physical, &.{ .queue_create_info_count = 1, .queue_create_infos = @ptrCast(&queue_info) }, &device) != .success) return error.NoDevice;
defer fb.DestroyDevice(device);
```

## CreateEvent

An event, reset: set by the host or by a queue's work, and waited for by a queue's work.

**SYNOPSIS**

```zig
fn CreateEvent(base: *FacetBase, device: *facet.Device, info: *const facet.EventCreateInfo, event: *?*facet.Event) facet.Result
```

**SINCE**

1.129. LVO -548.

**INPUTS**

- `device` - the device.
- `info` - 0 for its flags.
- `event` - where the event is written; null when it fails.

**RESULT**

`success`; `error_out_of_host_memory`.

**BEHAVIOR**

An event is an exec waitable, unsignalled at first, as lavapipe's
starts at 0 (`lvp_CreateEvent`, lvp_device.c:2708-2727). It stays set
until it is reset: a wait does not take it, as one for a semaphore
does.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The event is the caller's, until DestroyEvent.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`DestroyEvent`, `SetEvent`, `CmdSetEvent`, `CmdWaitEvents`

**EXAMPLES**

```zig
var uploaded: ?*facet.Event = null;
if (fb.CreateEvent(device, &.{}, &uploaded) != .success) return error.NoEvent;
```

## CreateFence

A fence: signalled by a queue when the submission it came with is done.

**SYNOPSIS**

```zig
fn CreateFence(base: *FacetBase, device: *facet.Device, info: *const facet.FenceCreateInfo, fence: *?*facet.Fence) facet.Result
```

**SINCE**

1.0. LVO -176.

**INPUTS**

- `device` - the device.
- `info` - FENCE_CREATE_SIGNALED for one that starts signalled.
- `fence` - where the fence is written; null when it fails.

**RESULT**

`success`; `error_out_of_host_memory`.

**BEHAVIOR**

A fence is an exec waitable (exec.Waitable): signalled, it stays so
until ResetFences.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The fence is the caller's, until DestroyFence.

**NOTES**

A fence made signalled lets a frame loop wait for the frame before
from its very first frame on.

**BUGS**

None known.

**SEE ALSO**

`WaitForFences`, `ResetFences`, `QueueSubmit`

**EXAMPLES**

```zig
var frame_done: ?*facet.Fence = null;
if (fb.CreateFence(device, &.{ .flags = facet.FENCE_CREATE_SIGNALED }, &frame_done) != .success) return error.NoFence;
```

## CreateFramebuffer

A framebuffer: an image view for each of a render pass's attachments.

**SYNOPSIS**

```zig
fn CreateFramebuffer(base: *FacetBase, device: *facet.Device, info: *const facet.FramebufferCreateInfo, framebuffer: *?*facet.Framebuffer) facet.Result
```

**SINCE**

1.0. LVO -212.

**INPUTS**

- `device` - the device.
- `info` - the render pass, a view for each of its attachments in their
  order, the size drawn in, and its layers.
- `framebuffer` - where the framebuffer is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for views that do not fit the
pass - another number of them, or none given where it has some; a
colour or resolve view of an image not made for a colour attachment,
or in another format than its attachment's - the view's own, which
since 1.131 may differ from its image's (CreateImageView,
IMAGE_CREATE_MUTABLE_FORMAT); a depth view of an image not made for
depth; a view of other samples than its attachment's, or one that
swizzles its channels (since 1.120); an image smaller than the size,
or a view of fewer layers than the framebuffer has - and for a size or
layers of none, or of more than the device takes
(`PhysicalDeviceLimits.max_framebuffer_width`, `max_framebuffer_height`
and `max_framebuffer_layers`)
(VUID-VkFramebufferCreateInfo-attachmentCount-00876, -flags-02778,
-pAttachments-00877, -00880, -02633, -00881, -00884, -flags-04533,
-04534, -04535, -width-00885, -00886, -height-00887, -00888,
-layers-00889, -00890; `error_initialization_failed` until 1.134);
`error_feature_not_present` for a view of a level smaller than the
size, of an image that is not, which Vulkan allows and this library
does not draw into (docs/facet-vulkan10.md item 92;
`error_initialization_failed` until 1.134), and for a depth the pass
keeps in an image with no memory behind it - both answered once every
view has been held to Vulkan's rules, so that a framebuffer breaking
one of them as well is `error_validation_failed` (since 1.134);
`error_out_of_host_memory`.

**BEHAVIOR**

Each colour attachment's view is of any of its image's levels since
1.119, and of its first before, and of any of its layers since 1.91:
the pass draws into the level and the layer the view begins at, and it
is that level's rows that have to hold the size, as a depth view's do.
Vulkan holds only the image's first level to the size
(VUID-VkFramebufferCreateInfo-flags-04533, -04534), so a level smaller
than it is `error_feature_not_present` here, a pass having no rows past
the level's to draw into (docs/facet-vulkan10.md item 92), and an image
smaller than it `error_validation_failed`.
The size may be smaller than the images: the framebuffer is their top
left. So each level of one image, drawn into in turn, is its own mip
level, and a later pass samples the image they make (CreateImage).

A pass with no attachments has a framebuffer of no views, `attachments`
null (since 1.113): its size is all there is of it, which the pass
draws over, so that is held to the device's most, as Vulkan asks of
every framebuffer (VUID-VkFramebufferCreateInfo-width-00886 and
-height-00888).

A framebuffer has layers since 1.91, as many as the device's
`max_framebuffer_layers` - 256 on the cores, which is what Vulkan asks,
and 1 on the V3D. Each view holds that many from the layer it begins
at, and a pass clears every one of them where an attachment's load op
clears, as CmdClearAttachments clears the ones a rectangle names. What
it draws goes into the first: Vulkan 1.0 has nothing but a geometry
shader's `Layer` to pick another, and no device here has one. That is
how Mesa's lavapipe plays a pass too (`render_clear` and
`handle_clear_attachments`, src/gallium/frontends/lavapipe/lvp_execute.c).

A depth view names the level and the layer the pass draws into - levels
since 1.63, layers since 1.58 - and it is that level's rows that have
to hold the size, not the image's first, as for a colour view. So the
levels of one depth image are a shadow map and the smaller copies a
pass draws for themselves, each through a framebuffer of that level's
size.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The framebuffer is the caller's, until DestroyFramebuffer. The views
have to last as long as it does, and their images.

**NOTES**

The images have to be bound into memory before a pass draws into them.

**BUGS**

None known.

**SEE ALSO**

`CreateRenderPass`, `CmdBeginRenderPass`, `DestroyFramebuffer`

**EXAMPLES**

```zig
var frame: ?*facet.Framebuffer = null;
_ = fb.CreateFramebuffer(device, &.{ .render_pass = pass.?, .attachment_count = 1, .attachments = @ptrCast(&view), .width = 800, .height = 600 }, &frame);
```

## CreateGraphicsPipelines

`count` graphics pipelines, one for each of `infos`, into `pipelines`.

**SYNOPSIS**

```zig
fn CreateGraphicsPipelines(base: *FacetBase, device: *facet.Device, cache: ?*facet.PipelineCache, count: u32, infos: [*]const facet.GraphicsPipelineCreateInfo, pipelines: [*]?*facet.Pipeline) facet.Result
```

**SINCE**

1.0. LVO -268.

**INPUTS**

- `device` - the device.
- `cache` - a pipeline cache, or null; it holds no pipeline, and
  nothing is looked up in it or put into it (since 1.130).
- `count`, `infos` - each pipeline's stages and state.
- `pipelines` - where each is written; null for one that could not be
  made.

**RESULT**

`success`; else what the first that could not be made came to:
`error_invalid_shader_nv` for stages that are not one vertex function
and one fragment function of the same varyings or none (since 1.115),
with or without a tessellation control and evaluation function, whose
varyings then the fragment function's have to be, or for a fragment
entry whose `varyings` word names no fixed form (since 1.75; and from
1.51 to 1.229 for a fragment function that wrote other than the
subpass's part's colour attachments); `error_feature_not_present`
for state Vulkan allows and facet.library does not draw (see BEHAVIOR),
among it a stage whose `specialization_info` names a constant on a
device that does not compile that stage's SPIR-V (since 1.80, on every
device until 1.274); `error_validation_failed` for state Vulkan does
not allow (a `specialization_info` whose entries are not inside its
data, or name one constant twice, since 1.274), or does not allow on the
device (since 1.133, `error_feature_not_present` before): a feature it
reports false - `depth_clamp`, `depth_bounds`, `independent_blend`,
`logic_op`, `multi_viewport`, `dual_src_blend`, `sample_rate_shading`
(and `alpha_to_one` until 1.265), and `geometry_shader` for the
topologies of adjacency -
a sample count it does not draw, a vertex binding, stride, attribute or
location past its limits, or a topology, polygon mode, blend factor or
blend operation that is none of Vulkan 1.0's;
`error_validation_failed` as well for an attribute in a format it
does not read, whose features have no VERTEX_BUFFER
(VUID-VkVertexInputAttributeDescription-format-00623;
`error_format_not_supported` until 1.135), and for state that does not
hold together - a subpass the pass has not got, an attribute of a binding
not given, tessellation functions without a patch list and its state
or a patch list without them, a sample count that is not the
subpass's, a compare or stencil operation that is none of Vulkan's,
other than a blend state for each colour attachment, no viewport or
scissor where commands do not set them (`error_initialization_failed`
until 1.134); `error_out_of_host_memory`. Those made are made either
way. A state Vulkan does not have the pipeline read is not looked at
(BEHAVIOR).

**BEHAVIOR**

A pipeline takes its vertex and fragment functions from the modules by
stage and name, and settles its state as it is made: the rasterizer's
code for its depth test and blend is chosen then, not as it draws. On a
device with a processor of its own the fragment function has to be of a
fixed form (`shader.fixedFragment`), or the pipeline is refused with
`error_feature_not_present`.

A pipeline of no fragment stage, as Vulkan 1.0 allows - a shadow map's -
is drawn with a fragment function of the library's own that does
nothing, as lavapipe binds `noop_fs` where a pipeline has none
(lvp_device.c:2048-2052, lvp_execute.c:552-554; since 1.115). Vulkan
leaves what it writes into a colour attachment undefined, and here every
colour attachment keeps what it held; alpha to coverage, which takes
the alpha of a colour that is not written, changes no sample, as in
llvmpipe (lp_state_fs.c:1181-1185). A device with a processor of its
own has no code for it and refuses it with `error_feature_not_present`
where it draws: the V3D, until v3dv's no-op fragment shader is ported
(v3dv_pipeline.c:2616-2642, docs/facet-vulkan10.md item 85). One that
draws nothing - its rasterizer discarding, or every face culled - wants
no program, and the V3D makes it (since 1.134).

With tessellation functions, the topology is `patch_list` and the
`tessellation_state` says the vertices of a patch, 1 to 32: the cores make
each patch into triangles or lines (`shader.Tessellation`), for a device
with a processor of its own too, and those are drawn; without them,
`patch_list` is `error_validation_failed` (`error_initialization_failed`
until 1.134). The evaluation entry says
the domain, which way round its triangles go, and how the fraction of a
level is spent (`shader.Spacing`, since 1.50): a domain or a spacing of a
value this library has not is `error_invalid_shader_nv`. The control entry
says the floats the patch carries from the one function to the other
(`shader.control`, `Patch.ownValues`, since 1.50), more of them than
`PhysicalDeviceLimits.max_tessellation_patch_components` being
`error_validation_failed` (`error_feature_not_present` until 1.133).

What it draws: points, lines and line strips, and triangle lists, strips
and fans, a restart index ending a strip or a fan; triangles filled, or as
their edges or corners (POLYGON_MODE_LINE, POINT); one sample a pixel,
or four in a subpass of four on a device that draws them (since 1.100);
triangles culled by facing as asked; lines `line_width` pixels wide, set
here or by CmdSetLineWidth, and points one pixel; a
depth test of any compare, written or not, with a bias on the triangles'
depth where the device takes one, held inside the viewport's range
where it clamps (`depth_clamp_enable`) and kept only between two
bounds where it tests them (`depth_bounds_test_enable`, since 1.40);
a stencil test of any compare and operations, a face's own, the masks and
the reference given here or set by commands; the channels of the write mask written, replacing what is
there or mixed with it by any blend factors and operation, the alpha by
its own and each colour attachment of the subpass by its own
(`color_blend_state.attachments`, one for each), and no logic op; one viewport and one scissor, given here or set
by CmdSetViewport and CmdSetScissor (DynamicState viewport and scissor;
blend_constants with CmdSetBlendConstants, line_width with CmdSetLineWidth,
depth_bias with CmdSetDepthBias, depth_bounds with CmdSetDepthBounds,
the stencil's with CmdSetStencilCompareMask, CmdSetStencilWriteMask and
CmdSetStencilReference;
the others are taken and do nothing). A pipeline with the rasterizer
discarding, or culling front and back, draws nothing.

A pipeline whose rasterizer discards has no multisample, depth or
colour blend state: they are fragment shader and fragment output
interface state, which Vulkan has a complete pipeline include only
where the rasterizer does not discard ("If ... rasterizerDiscardEnable
... is VK_FALSE ... fragment shader state and fragment output interface
state is included in a complete graphics pipeline"). Its viewport
state Vulkan does not ask for there either
(VUID-VkGraphicsPipelineCreateInfo-rasterizerDiscardEnable-09024). So
those four are not read, and may be null. Nor is the depth state of a
pipeline whose subpass has no depth attachment, nor the colour blend
state of one whose subpass has no colour attachment but those named
ATTACHMENT_UNUSED. Mesa's runtime reads them the same way
(`may_have_rasterization`, vk_graphics_state.c:1482-1493, and
`vk_graphics_pipeline_state_fill`, :1600, :1662-1663, :1701-1702,
:1841-1861). Until 1.134 each was read wherever it was given, and a
pipeline could be refused for what one held.

`PIPELINE_CREATE_DEPTH_PREPASS` in `flags`, facet.library's own, has the
pipeline's triangles' depth drawn first in each tile and each pixel then
shaded once, by the nearest: a scene drawn back to front costs little
more than one drawn front to back, which costs a little more than
without it. For a depth test of LESS or LESS_OR_EQUAL, written, and no
blending; ignored otherwise. Other flags are taken and do nothing.

On a device with a processor of its own, the fragment function has to be
one of the fixed forms (`shader.fixedFragment`), or the shader has to
come with its SPIR-V (a `shader.Module` and
`SHADER_MODULE_CREATE_SPIRV`, since 1.75), or the pipeline is refused
with `error_feature_not_present`; the cores, always the first device
listed, take any. Where the words are there they are handed to the
driver with the pipeline, and a driver that cannot make code of them
answers `error_feature_not_present` all the same: a shader may be well
formed SPIR-V and still ask for more than the device has.

Specialization constants are honoured by a device that compiles the
stage's SPIR-V: a CM5's V3D compiles a vertex or fragment shader with
the values each `specialization_info` gives its constants, as
spirv_to_nir specializes the module it reads (vk_nir.c:279-284,
vtn_constants.c:80-101), and refuses the pipeline with
`error_feature_not_present` where it cannot, rather than run the
stage's function, which knows nothing of them (since 1.274). The
cores, which run the functions, refuse every stage whose
`specialization_info` names any (`map_entry_count` above 0), as every
device did from 1.80 to 1.273, rather than draw with the constants
dropped; so does a tessellation stage on any device. Before 1.80 the
pointer was read by nothing and no one was told. A `SpecializationInfo`
of no entries specializes nothing, as in Vulkan, and is made: a
program that fills the struct for every stage and leaves it empty where
it has no constants is not turned away.

Attributes are read as floats - r32_sfloat to r32g32b32a32_sfloat - or
as bytes 0 to 1, r8g8b8a8_unorm and b8g8r8a8_unorm, into four floats
each, up to sixteen bindings and sixteen locations, which is the floor
Vulkan puts under `maxVertexInputBindings` and
`maxVertexInputAttributes`. It was four and eight until 1.84.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Each pipeline is the caller's, until DestroyPipeline. The modules, the
layout and the render pass may go before it; the functions it took have
to last as long as it does, as the program's code does.

**NOTES**

A depth test on a render pass without depth is no test, as Vulkan has
it, nor a stencil test on one without stencil. Lines and points use the
front's stencil test, and take no depth bias: only triangles are moved,
as in Vulkan, and `depth_bias_enable` wants a device whose
`Capabilities.depth_bias` is true (since 1.34).

`depth_clamp_enable` draws what lies past the near plane instead of
cutting it away, each pixel's depth held inside the viewport's
`min_depth` and `max_depth` - which is what a shadow volume wants - and
`depth_bounds_test_enable` draws a pixel only where the depth
**already** in the attachment lies between `min_depth_bounds` and
`max_depth_bounds`, whatever the depth being drawn; `DynamicState`'s
`depth_bounds` leaves the two to CmdSetDepthBounds. Both want a device
whose `Capabilities.depth_clamp` or `depth_bounds` is true -
every device since 1.47, the V3D's own configuration having both - and
on the cores both have a draw's pixels walked one at a time, as a
stencil test does, so they cost more there than the quads the fast
paths walk.

On an attachment without alpha, R5G6B5, what is there reads as wholly
opaque. `color_blend_state.attachments` holds one state for each colour
attachment of the subpass, or none for the default over all of them; a
subpass of several has each blended its own way (since 1.33,
`Capabilities.independent_blend`). The blend constants are
the pipeline's and shared, as in Vulkan, unless
`attachment_constants` gives one set for each attachment instead -
facet.library's own, since 1.51 - and with `blend_constants` among the
dynamic states CmdSetBlendConstants sets the one set over all of them
and CmdSetBlendConstantsAt one attachment's own. On the cores,
SRC_ALPHA and ONE_MINUS_SRC_ALPHA or ONE, with
the alpha's factors the same or ZERO and ONE and the mask whole, cost
less than any other mixing.

The fragment entry says how many colours its function writes in the
one call, at locations 0 upwards (`shader.fragmentOutputs`, since
1.51): any count since 1.230, an attachment past them left as it is
and an output past the attachments going nowhere; until then exactly
what the subpass's part had, one where it was played over for each
attachment. A function of several wants a device whose
`several_outputs` is true.

**BUGS**

None known.

**SEE ALSO**

`CreateShaderModule`, `CreatePipelineLayout`, `CreateRenderPass`, `CmdBindPipeline`, `DestroyPipeline`

**EXAMPLES**

```zig
const stages = [2]facet.PipelineShaderStageCreateInfo{
    .{ .stage = facet.SHADER_STAGE_VERTEX, .module = module.? },
    .{ .stage = facet.SHADER_STAGE_FRAGMENT, .module = module.? },
};
const raster_state = facet.PipelineRasterizationStateCreateInfo{ .cull_mode = facet.CULL_MODE_BACK, .front_face = .clockwise };
const depth = facet.PipelineDepthStencilStateCreateInfo{ .depth_test_enable = true, .depth_write_enable = true };
const viewport_state = facet.PipelineViewportStateCreateInfo{ .viewports = @ptrCast(&viewport), .scissors = @ptrCast(&scissor) };
var pipeline: ?*facet.Pipeline = null;
_ = fb.CreateGraphicsPipelines(device, null, 1, @ptrCast(&facet.GraphicsPipelineCreateInfo{
    .stage_count = 2,
    .stages = &stages,
    .viewport_state = &viewport_state,
    .rasterization_state = &raster_state,
    .depth_stencil_state = &depth,
    .layout = layout.?,
    .render_pass = pass.?,
}), @ptrCast(&pipeline));
```

## CreateImage

An image: a texture, an attachment, or what a copy moves.

**SYNOPSIS**

```zig
fn CreateImage(base: *FacetBase, device: *facet.Device, info: *const facet.ImageCreateInfo, image: *?*facet.Image) facet.Result
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `device` - the device.
- `info` - its format, size, levels, tiling and usage.
- `image` - where the image is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for an image that breaks one of
VkImageCreateInfo's rules (since 1.135; `error_format_not_supported`
until then): one GetPhysicalDeviceImageFormatProperties declines, or
one past the extent, the levels, the layers or the samples it answers
(VUID-VkImageCreateInfo-imageCreateMaxMipLevels-02251, -extent-02252,
-extent-02253, -extent-02254, -mipLevels-02255, -arrayLayers-02256,
-samples-02258), that query asking the rules this call keeps - but a
3D image one slice deep, neither SAMPLED nor STORAGE or a colour or
input attachment written through as a storage image, which the query
declines for the 256 slices it asks and this call makes (-02251
allowing that, creating it being invalid usage; docs/facet-vulkan10.md
item 94); and
whatever it answers, a side, levels or layers of 0 (-extent-00944 to
-extent-00946, -mipLevels-00947, -arrayLayers-00948), a cube that is
not square or has fewer than six layers (-flags-08865, -flags-08866),
more levels than its own extent's chain has (-mipLevels-00958), more
than one sample with more than one level (-samples-02257), or
TRANSIENT_ATTACHMENT beside a usage other than the attachments', or
with none of those (-usage-00963, -usage-00966; made until 1.135).
`error_feature_not_present` for the one kind of image refused that
Vulkan allows: of type `3d`, deeper than it is wide and high, with more
levels than its width and height halve to and no more than its depth
does, which -mipLevels-00958 allows (docs/facet-vulkan10.md item 93;
`error_format_not_supported` until 1.135). `error_out_of_host_memory`.

**BEHAVIOR**

What it is for decides how it lies in its memory:
- SAMPLED, in optimal tiling, of B8G8R8A8, R8G8B8A8, R5G6B5 or R8_UNORM, of any
  sides, with up to as many levels as halving the longer gives -
  floor(log2(side)) + 1, each level the one before halved and no less
  than one: a texture, in blocks of 4 x 4 texels, an 8888 texel kept in
  64 bits (sdk.facet.texture). Its texels come in by
  CmdCopyBufferToImage. A width that is not a power of two is laid out
  by the next one up, so such a texture takes up to 2 x the memory of
  one as wide as a power of two (since 1.42); past the width nothing is
  ever read.
- COLOR_ATTACHMENT, of B8G8R8A8, R8G8B8A8 or R5G6B5: rows, each on a
  cache line, in either tiling. What is drawn into one of R5G6B5 is
  dithered into it (CmdBeginRenderPass). In optimal tiling it may have
  levels since 1.119, as a depth attachment does: a layer holds the
  whole pyramid, a level's rows after the level before, and a pass
  draws into the level its framebuffer's view names.
  With SAMPLED as well (since 1.119), optimal and not of type `3d`,
  those rows are the texture a sampler reads, at every level and layer
  a view names: an image drawn into and then sampled with nothing
  copied, as llvmpipe does it. Not with STORAGE or
  TRANSIENT_ATTACHMENT then.
- D16_UNORM, S8_UINT or D16_UNORM_S8_UINT with
  DEPTH_STENCIL_ATTACHMENT, optimal, one level: a depth that lives in
  the tiles alone, never stored, whose memory may be of the lazily
  allocated type where it is made TRANSIENT_ATTACHMENT as well (since
  1.134; transient or not before). With a load or a store op it is
  kept in rows instead
  (CreateRenderPass), and with SAMPLED as well those rows are the
  texture a sampler reads: a shadow map drawn into and sampled out of
  with nothing copied (`Capabilities.sampled_depth`, since
  1.39). One sampled wants memory something is behind and is not
  written through as a storage image.
  Any of the three formats is sampled since 1.58, and such an image
  may have layers: a view of it takes one plane - the depth, or the
  stencil - of the layers it names, and a pass draws into the layer
  its framebuffer's view begins at (CreateImageView). A layer's rows
  come after the one before, each on a cache line.
  Levels of its own since 1.63, as many as halving the longer side
  gives: a layer holds the whole pyramid, a level's rows after the
  level before it and each level on a cache line, its pitch as wide
  as that level is. A pass draws into the level its framebuffer's
  view names, and a sample reads any of them, so a shadow map and its
  smaller copies are the levels of one image. It is never of type
  `3d`: a slice is nothing a pass draws into.
  With INPUT_ATTACHMENT it is read pixel by pixel by a later subpass
  instead, or as well (since 1.62): the same rows, the same feature,
  and the same memory behind them, so TRANSIENT_ATTACHMENT is refused
  with it too.
- INPUT_ATTACHMENT, of B8G8R8A8, R8G8B8A8 or R5G6B5, in either
  tiling: rows, which a later subpass reads pixel by pixel
  (CreateRenderPass). It goes with COLOR_ATTACHMENT, the transfers and,
  since 1.119, SAMPLED, the rows then being the texture a sampler reads
  as above; not with TRANSIENT_ATTACHMENT, which lies nowhere. On a
  depth format it is the bullet above.
- Anything else of a colour format: rows, with levels in optimal tiling
  as a colour attachment has them (since 1.119).

Images are up to 8192 wide and high. One both SAMPLED and
COLOR_ATTACHMENT, or SAMPLED and INPUT_ATTACHMENT, is made in rows on a
device that keeps its images in this library's layout. On one whose
images lie in a layout of its own (`Ops.texture_memory`, the V3D) the
first is made since 1.210, as are a colour attachment's levels, in
that device's layout, each layer a texture of its own that the pass
stores into where the TMU reads it, as v3dv keeps every optimal image
(src/broadcom/vulkan/v3dv_image.c:481-483). So since 1.216 is any
image there read as an input attachment, a depth one too, which that
device's fragment programs read through the TMU where the pass stored
it: in optimal tiling, and of a format the TMU reads. One of four
samples is made as well, kept as a sampled one is, and read through
SubpassDataMS since 1.238.

**An image may have four samples a pixel** on a device that draws them
(`Capabilities.multisampling`, since 1.98): 2D, optimal, one level and
not cube compatible, of a format that is a colour or a depth
attachment, as Vulkan has it. Each sample's plane is the whole image at
one sample, every layer of it, the next sample's plane after it. Such an
image is drawn into, read as an input attachment, copied and resolved,
and since 1.110 sampled: one of a colour format is then kept in rows, as
one drawn into is, and those rows are the texture a fragment function
fetches each sample of (`texture.Texture.sampleOf`), as it fetches a
depth attachment's planes. A colour one may be a colour attachment or an
input attachment as well since 1.119, as a sampled colour image of one
sample may; no image of four samples is STORAGE.

**A colour attachment may be written through as a storage image** since
1.56: COLOR_ATTACHMENT, or INPUT_ATTACHMENT, with STORAGE and without
SAMPLED, of B8G8R8A8 or R5G6B5, one level and one layer. The image stays
in rows, as an attachment is, and those rows are the texture a function
writes (`shader.Resources.written`): a write reaches them at once, where
what a subpass draws reaches them when it stores, at the end of its part.
So a function may seed the rows before a pass draws into them, or write
over them after it, and writing them while the pass that draws into them
is open has no order against that store - as it has none in Vulkan
without a barrier. R8G8B8A8 is refused for this: a
texture of 8888 is 0xAARRGGBB, as B8G8R8A8's rows are, and the texture
that reads a word with red in its low byte (`texture.Format.rgba8`,
since 1.110) is fetched from, not written through.
FORMAT_FEATURE_STORAGE_IMAGE in a format's **linear** features says its
rows may be written through.

A SAMPLED image may have up to 256 layers, or be 3D, of type `3d`, of any
depth up to 256 and with levels of its own (since 1.46): a level is half
as deep as the one before it, and no less than one slice deep, each slice
carrying the whole of its own pyramid: as many levels as halving its
width and height gives, so one deeper than it is wide and high is
refused the levels past those that its depth gives (docs/facet-vulkan10.md
item 93). IMAGE_CREATE_CUBE_COMPATIBLE says a view of type cube, or of
cube_array, will be made: of a square image of 6 layers or more, six of
them for a cube and a multiple of six for an array of cubes, from any
layer.

A STORAGE image may have layers and levels the same way, and since
1.55 needs no SAMPLED beside it to have them: a function writing one
names the level and the layer of the view it writes
(`shader.Resources.written`, `texture.Texture.setColor`). Before that
an image of layers was refused unless it was sampled as well.

A SAMPLED image may be of BC1, BC2, BC3, R16G16B16A16_SFLOAT,
R32G32B32A32_SFLOAT, B10G11R11_UFLOAT or E5B9G9R9_UFLOAT, in optimal tiling.
A float one is kept as the floats it was copied in as on a device that
samples them (`Capabilities.kept_floats`, since 1.45): the two
packed formats then take 4 bytes a texel rather than the 8 an unpacked
texel is kept spread in, and a copy out gives back what went in. A sample
holds each channel inside 0 to 1 and rounds it to 8 bits, the tiles having
no more. A device without the feature keeps it as R8G8B8A8, unpacked as it
is copied in: it takes that one's memory, and there is no copying it out,
nor another image into it, by CmdCopyImage.

It may also be of ETC2 or EAC - ETC2_R8G8B8, ETC2_R8G8B8A1, ETC2_R8G8B8A8,
EAC_R11 or EAC_R11G11 - which no sampler of this library reads: such an
image is always kept as R8G8B8A8, its blocks unpacked as they are copied
in (`Capabilities.etc2_textures`, since 1.46). So is one of
B4G4R4A4_UNORM_PACK16 or A1R5G5B5_UNORM_PACK16 (since 1.127), four
channels in 16 bits that no sampler here reads either: each word is
widened to 8 bits a channel as it is copied in, as R5G6B5's are where a
texture keeps them.

One of A8B8G8R8_UINT_PACK32 or _SINT_PACK32 is an image of R8G8B8A8's
whole numbers, the same bytes, wherever that one is made (since 1.127).

R32_SFLOAT is an image since 1.57, in optimal tiling: one float a texel,
sampled as (red, 0, 0, 1) the way R8_UNORM is read, with the float held
between 0 and 1 and rounded to 8 bits for the sample, and written through
by a function as the float it is (`texture.Texture.setParts`). A height
field, a mask or an accumulation buffer is kept in it. It is not a colour
attachment and not a vertex's value.

A compressed one - BC1, BC2, BC3 - is kept in its blocks on a device that
samples them (`Capabilities.kept_compressed`, since 1.44): an
eighth to a quarter of that memory, and the blocks are copied in and out
as they lie, by CmdCopyBufferToImage, CmdCopyImageToBuffer and CmdCopyImage
between two images of the one format, their offsets and extents on a
multiple of 4 as Vulkan asks. GetImageMemoryRequirements says which was
done. Such an image is a texture whatever it is for, one made for the
transfers alone as well (since 1.126): that one lay in rows until then,
with no texture over them, and a copy into it wrote through a texture
that was never laid. A device without the feature unpacks it as a
float image is unpacked.
A STORAGE image is written texel by texel, so a compressed one is unpacked
there whatever the device: nothing writes one texel of a block, and such
an image wants SAMPLED beside it, being unpacked to be sampled. A float
one keeps its floats since 1.57, a function writing one texel of them by
`texture.Texture.setParts`, so a float storage image needs no SAMPLED
either.

**A texel may be kept smaller than the colour it reads as** on a device
that says so (`Capabilities.small_texels`, since 1.48), which
is where a texture is large enough that the memory it fills is what it
costs:
- R8_UNORM is one byte a texel, read as (red, 0, 0, 1) the way Vulkan
  reads a one-channel format - an eighth of what the same texels kept
  as 8888 take. For SAMPLED or STORAGE, in optimal tiling; a copy moves
  the bytes both ways. It is not a colour attachment and not a vertex's
  value.
- IMAGE_CREATE_PACKED_TEXELS on a SAMPLED or STORAGE image of B8G8R8A8
  or R8G8B8A8 keeps each texel in the 32 bits of its word rather than
  spread over 64: half the memory, for the spread a sample then does
  itself. Nothing else of the image changes - the same colours in, the
  same out, the same copies - and a fixed form compiled for
  `texture.Format.argb8888` reads it at full speed, while one compiled
  for `rgba8888` draws it through the run-time sampler as it does any
  other format it was not built for.

Both are refused where the device has not got
them, and so is the flag on an image that is neither sampled nor a
storage image, or whose format has no 8888 word to keep.

**IMAGE_CREATE_MUTABLE_FORMAT** (since 1.131) makes an image that a
view of another format may be made of, one Vulkan has compatible with
the image's own: of the same bytes a texel for a colour format, the
other of its pair for a block format, and none for depth or stencil
(CreateImageView). Its texels are kept as they lie - B8G8R8A8's as the
word PACKED_TEXELS keeps, R8G8B8A8's as its four bytes - so that each
such view reads and writes the same bytes its own way, and copies move
them as they are. It is refused where a compatible
format whose features take the image's usage could not be read where
the texels lie: an R5G6B5 image to sample, B4G4R4A4 being sampled and
kept unpacked, while one only drawn into is made. So it is on a format
kept unpacked itself, and on a device whose images lie in a layout of
its own (`Ops.texture_memory`, the V3D), whose half of
docs/facet-vulkan10.md item 42 is to come.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The image is the caller's, until DestroyImage.

**NOTES**

Layouts change nothing in facet.library's memory: `initial_layout` is
taken as it is.

**BUGS**

None known.

**SEE ALSO**

`DestroyImage`, `GetImageMemoryRequirements`, `BindImageMemory`, `GetPhysicalDeviceFormatProperties`

**EXAMPLES**

```zig
var picture: ?*facet.Image = null;
const info = facet.ImageCreateInfo{
    .format = .b8g8r8a8_unorm,
    .extent = .{ .width = 256, .height = 256 },
    .mip_levels = 9,
    .usage = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_TRANSFER_DST,
};
if (fb.CreateImage(device, &info, &picture) != .success) return error.NoImage;
```

## CreateImageView

A view of an image: the levels of it a texture descriptor samples, or what a framebuffer draws into.

**SYNOPSIS**

```zig
fn CreateImageView(base: *FacetBase, device: *facet.Device, info: *const facet.ImageViewCreateInfo, view: *?*facet.ImageView) facet.Result
```

**SINCE**

1.0. LVO -112.

**INPUTS**

- `device` - the device the image was made on.
- `info` - the image, bound already, its own format - or another Vulkan
  has compatible with it, where the image was made
  IMAGE_CREATE_MUTABLE_FORMAT (since 1.131) - and the levels the view
  takes.
- `view` - where the view is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for a view Vulkan's rules forbid
(since 1.135; `error_format_not_supported` until then): of another
format than the image's where the image was not made
IMAGE_CREATE_MUTABLE_FORMAT (VUID-VkImageViewCreateInfo-image-12397),
of one not compatible with it (-image-01761), or of one whose features
do not do what the image is for (-None-02273, -usage-02274,
-usage-02275, -usage-08931, -usage-02277, -usage-08932), CreateImage
making no image of the flag that a view Vulkan allows would be refused
of; of an image made for no view, which Vulkan has take none
(-image-04441), of another format its texels are not read in where
they lie, its other views being made (`_image.takesView`); with a
swizzle that is none of Vulkan's seven values
(VUID-VkComponentMapping-r-parameter and the other three); of a type
that is none of Vulkan's or that the image does not take, or of layers
that type does not take (-viewType-parameter, -subResourceRange-01021,
-image-01003, -image-06723, -image-06728, -viewType-01004,
-imageViewType-04973, -imageViewType-04974, -viewType-02960 to
-viewType-02963); of levels or layers the image has not got, or of none
(-subresourceRange-01478, -subresourceRange-01718, -image-06724,
-subresourceRange-06725, VUID-VkImageSubresourceRange-levelCount-01720,
-layerCount-01721); of an aspect its format has not got - a plane of a
depth format it has not, or a depth or a stencil of a colour format
(-subresourceRange-09594); or of an image not yet bound into memory
(-image-01020); `error_out_of_host_memory`.

**BEHAVIOR**

A view of a texture samples its levels from `base_mip_level` on, as a
texture of its own whose first level is that one. So, since 1.119, does
a view of an attachment drawn into and sampled at once, which is kept
in rows: it reads the rows a pass drew into, at the levels and the
layers it names. A framebuffer given a view of any image kept in rows
draws into the level the view begins at, an image kept in rows having
levels since 1.119.

**It may be of another format than the image's** since 1.131, where
the image was made IMAGE_CREATE_MUTABLE_FORMAT: one Vulkan has
compatible with the image's own - the same bytes a texel, or a
compressed format's block - which reads the same texels at the same
places its own way, as Vulkan has it ("the same mapping between texel
coordinates and memory locations irrespective of the format, with only
the interpretation of the bit pattern changing"). Such an image keeps
its texels as they lie, so a view of R32_UINT of an R8G8B8A8_UNORM
image reads each texel's four bytes as one whole number, and one of
B8G8R8A8_UNORM reads them with red and blue the other way round. A
texture's view reads them in the texture's layout, a view of an image
sampled where its rows lie reads the rows, and a framebuffer given
such a view draws into the rows in the view's format, which is the
one its render pass names. That is lavapipe's view: the view's format
handed to the sampler view, the image view and the surface of the one
resource (`lvp_CreateImageView`, src/gallium/frontends/lavapipe/
lvp_image.c:483; `add_img_view_surface`, lvp_execute.c:1520-1525).

**Its channels may be swizzled** since 1.120, as Vulkan's
`VkComponentMapping` has them: each of `components` names the channel of
the texel it reads, its own (`identity`), or 0 or 1. Every read of the
view's texels is swizzled - a sample through a sampler or by a fixed
form, `colorAt`, `partsAt` and `wholesAt` - and so are the border and
what a comparison gave, Vulkan replacing a texel and comparing a depth
before it swizzles (`texture.Swizzle`). A channel the format has not got
reads 0, or 1 for an alpha, before the swizzle: an R8 view may read its
alpha as its red, and reads 1. A depth or a stencil reads (D, 0, 0, 1),
as Vulkan converts such a texel, before the swizzle: a swizzle takes 0
from its green and its blue and 1 from its alpha (since 1.121 whatever
the view's swizzle, since 1.120 where it swizzles). A fixed form
compiled for the view's format draws one that swizzles through the
run-time sampler, a pixel at a time. A framebuffer takes no view that
swizzles, and neither a storage image nor an input attachment may be
one, as Vulkan has it (VUID-VkWriteDescriptorSet-descriptorType-00336).
On the V3D the TMU swizzles, the view's over the format's own.

Of type `2d` it is one layer, of a texture with any number of them. Of type
`2d_array` it is the layers asked for, for `shader.FixedKind.texture_array`;
`cube` is 6 layers of an image made IMAGE_CREATE_CUBE_COMPATIBLE, for
`texture_cube`, and `3d` the whole of a 3D image, for `texture_3d`: the
one layer Vulkan has such an image have, `layer_count` 1 or REMAINING,
which holds every slice. From `base_mip_level` on it reads the slices
of the levels it begins at, each level half as deep as the one before
(`texture.Texture.slicesAt`). Both since 1.135: a `layer_count` of 1
was refused before and one of the whole depth taken, and a view from a
level past the first read the whole depth's slices at it, which that
level has not got.

Of type `cube_array` it is as many cubes as its layers divided by six, of
such an image, for `texture_cube_array` and, since 1.53,
`texture_cube_array_sampled`: its layers are a multiple of six, and its
first is the first face of its first cube whatever layer of the image
that is, as Vulkan counts a cube array's faces from `baseArrayLayer`
(since 1.135; a multiple of six before) (`Capabilities.cube_arrays`,
since 1.46).

**A view of a sampled depth image takes one of its planes** since 1.58
(`Capabilities.sampled_depth`): IMAGE_ASPECT_DEPTH is the
depth, read at all 16 bits by a sampler that compares and as a grey of
its top 8 by one that does not, and IMAGE_ASPECT_STENCIL is the
stencil, read as (red, 0, 0, 1) the way a texel of one byte is. A
plane the format has not got is `error_validation_failed` (since 1.135,
`error_format_not_supported` before); an
aspect naming neither - IMAGE_ASPECT_COLOR, the default, and what every
such view asked for before 1.58 - is the format's own plane, its depth
where it has one and its stencil where it has not. The plane is a
texture over the image's own rows, so a format holding both is two
textures inside the same rows, read four bytes apart. Since 1.63 it is
the levels the view names as well, each in rows of its own: a sample
of such a view reads the level it chooses, as it does of any texture.

**Both aspects at once**, of a format holding both, is a view since
1.94 and was refused before. It is what a framebuffer is given for a
pass's depth/stencil attachment, which draws into both planes whatever
the view names, as Vulkan has it. No descriptor may hold such a view,
Vulkan having a descriptor's view of a depth/stencil image name one
aspect, so its texture is only what a sample would read regardless:
the depth, as lavapipe's is (`lvp_create_samplerview` takes the stencil
for the stencil alone).

Since 1.62 the same plane is what a later subpass reads as an **input
attachment** (`shader.Attachment`), where the image was made one
(IMAGE_USAGE_INPUT_ATTACHMENT): the view's first layer, the depth as
`r16`, 0 to 1 and nearest first, and the stencil as `r8u`, the whole
number it is. A format holding both is read four bytes from one pixel
to the next, the view's aspect saying which plane this is.

Such a view is of the layers it names as well, of type `2d` or
`2d_array`: the image's own rows for that layer, which is what a pass
drawing into the view writes and what a sample of it reads. So the
layers of one image are the shadow maps of several lights, each drawn
into through a framebuffer with a view of that layer.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The view is the caller's, until DestroyImageView, which comes before
the image's DestroyImage.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`DestroyImageView`, `CreateImage`, `CreateFramebuffer`

**EXAMPLES**

```zig
var view: ?*facet.ImageView = null;
const info = facet.ImageViewCreateInfo{ .image = picture.?, .format = .b8g8r8a8_unorm };
if (fb.CreateImageView(device, &info, &view) != .success) return error.NoView;
```

## CreateInstance

A program's hold on the library, through which it finds the devices.

**SYNOPSIS**

```zig
fn CreateInstance(base: *FacetBase, info: *const facet.InstanceCreateInfo, instance: *?*facet.Instance) facet.Result
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `info` - what the program is, and the interface it was written for
  (`api_version`).
- `instance` - where the instance is written; null when it fails.

**RESULT**

`success`; `error_incompatible_driver` for an interface newer than the
library's, which is what Vulkan answers where nothing present can
provide the version asked for (`error_initialization_failed` before
1.80); `error_out_of_host_memory`.

An interface is newer when its major version, or its minor version
within the same major, is above the `API_VERSION_1_0` this library has.
The patch is not compared, Vulkan asking that any patch of a version an
implementation has be taken, and a variant other than Vulkan's own 0 is
refused (since 1.82; before it the comparison was against the library's
own revision in an encoding of facet's own, which refused Vulkan's
`VK_API_VERSION_1_0` itself).

**BEHAVIOR**

The instance's physical devices are described as it is made. The first is
the cores: those it draws on are counted, and its memory types made from
the regions exec has (GetPhysicalDeviceMemoryProperties). A region added
later is in the memory types of an instance made after it.

After them comes a device for each driver module that finds its hardware.
The first instance made on a process looks for them in LIBS:facet/, opening
each file there as a library; an instance made on a task before that lists
only the cores. One built from other source than this library is refused,
with a line in the log. They stay open until the library goes.

While an instance lasts the library stays loaded, even after the
program has closed it: its queues' tasks run the library's code.

**CONTEXT**

- Waits: the first time on a process, on the disk.
- Interrupts: no.
- Locks: exec's memory list, for a moment.
- Process: a Task will do.

**OWNERSHIP**

The instance is the caller's, until DestroyInstance.

**NOTES**

A program has one instance, as a rule; it may have more, each with
devices of its own.

**BUGS**

None known.

**SEE ALSO**

`DestroyInstance`, `EnumeratePhysicalDevices`

**EXAMPLES**

```zig
var instance: ?*facet.Instance = null;
if (fb.CreateInstance(&.{ .application_name = "Cube" }, &instance) != .success) return error.NoInstance;
defer fb.DestroyInstance(instance);
```

## CreatePipelineCache

A pipeline cache: what pipelines are made faster with the next time, and what GetPipelineCacheData hands out to keep for another run.

**SYNOPSIS**

```zig
fn CreatePipelineCache(base: *FacetBase, device: *facet.Device, info: *const facet.PipelineCacheCreateInfo, cache: *?*facet.PipelineCache) facet.Result
```

**SINCE**

1.130. LVO -580.

**INPUTS**

- `device` - the device.
- `info` - 0 for its flags, and what an earlier GetPipelineCacheData
  gave, or none.
- `cache` - where the cache is written; null when it fails.

**RESULT**

`success`; `error_out_of_host_memory`.

**BEHAVIOR**

The cache holds nothing, as lavapipe's holds nothing
(`lvp_CreatePipelineCache`, lvp_pipeline_cache.c:26-53), and the initial
data is not read: what GetPipelineCacheData gives is a header and no
pipeline, and data from anywhere else leaves a cache empty in Vulkan as
well.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The cache is the caller's, until DestroyPipelineCache. The initial
data stays the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`DestroyPipelineCache`, `GetPipelineCacheData`, `CreateGraphicsPipelines`

**EXAMPLES**

```zig
var cache: ?*facet.PipelineCache = null;
if (fb.CreatePipelineCache(device, &.{}, &cache) != .success) return error.NoCache;
```

## CreatePipelineLayout

A pipeline layout: the descriptor sets and the push constants a pipeline's shaders read.

**SYNOPSIS**

```zig
fn CreatePipelineLayout(base: *FacetBase, device: *facet.Device, info: *const facet.PipelineLayoutCreateInfo, layout: *?*facet.PipelineLayout) facet.Result
```

**SINCE**

1.0. LVO -236.

**INPUTS**

- `device` - the device.
- `info` - a set layout for each set from 0, and the ranges of push
  constants.
- `layout` - where the layout is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for more than four sets, or push
constants past 128 bytes: the device's `max_bound_descriptor_sets` and
`max_push_constants_size`, which Vulkan holds a layout to
(VUID-VkPipelineLayoutCreateInfo-setLayoutCount-00286,
VUID-VkPushConstantRange-offset-00294, -size-00298), and
`error_feature_not_present` until 1.133; `error_validation_failed` as
well for a range not on 4 bytes or of none
(VUID-VkPushConstantRange-offset-00295, -size-00296, -size-00297;
`error_initialization_failed` until 1.134); `error_out_of_host_memory`.

**BEHAVIOR**

A shader reads set `n` as `Resources.sets[n]` and the push constants
as `Resources.push`, from byte 0, whatever the stages.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The layout is the caller's, until DestroyPipelineLayout. The set
layouts may go before it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateDescriptorSetLayout`, `CreateGraphicsPipelines`, `CmdBindDescriptorSets`, `CmdPushConstants`

**EXAMPLES**

```zig
const push = facet.PushConstantRange{ .stage_flags = facet.SHADER_STAGE_VERTEX, .size = 64 };
var layout: ?*facet.PipelineLayout = null;
_ = fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&set_layout), .push_constant_range_count = 1, .push_constant_ranges = @ptrCast(&push) }, &layout);
```

## CreateQueryPool

A query pool: `query_count` queries of one kind, nothing counted yet.

**SYNOPSIS**

```zig
fn CreateQueryPool(base: *FacetBase, device: *facet.Device, info: *const facet.QueryPoolCreateInfo, pool: *?*facet.QueryPool) facet.Result
```

**SINCE**

1.29. LVO -456.

**INPUTS**

- `device` - the device whose work is counted.
- `info` - the kind, how many queries, and for `pipeline_statistics`
  which statistics each one counts.
- `pool` - where the pool is written; null when it fails.

**RESULT**

`success`; `error_feature_not_present` for occlusion queries on a
device without them (`Capabilities.occlusion_queries`), which Vulkan
has every device count; `error_validation_failed` for pipeline
statistics on a device without the feature
(`Capabilities.pipeline_statistics_queries`), a bit that is none of
Vulkan's or a kind that is none of them
(VUID-VkQueryPoolCreateInfo-queryType-00791, -queryType-00792,
-queryType-parameter; `error_feature_not_present` until 1.133), and
for no queries at all, or a statistics pool that counts nothing
(-queryCount-02763, -queryType-09534; `error_initialization_failed`
until 1.134); `error_out_of_host_memory`. A geometry shader's two statistics may be
asked for since 1.43, there being no such stage to count: they read 0,
which is what Vulkan has a statistic of a stage that never ran hold. A
timestamp pool is made on every device since 1.93, with a clock or
without one: see below.

**BEHAVIOR**

A query holds one value, or for `pipeline_statistics` one for each
statistic asked for, in the order of their bits, and a value is 64 bits
wide since 1.122. A counter is kept in a lane for each part the cores
draw a frame's tiles in and added up when it is read, which is how
llvmpipe keeps one for each of its threads (lp_query.h:45-46): it takes
32 bytes of the pool, a timestamp 8. Every query starts not available
and counting nothing, as `CmdResetQueryPool` leaves it; Vulkan asks for
a reset before a query is used all the same, and a program that means
to be read elsewhere should do it.

Which kinds a device has is what it counts with: an occlusion query is
counted by the rasterizer on the cores and by the hardware's own counter
on the V3D, which every device has since 1.47; the statistics are the
calls round the rasterizer, so they are the cores' alone; and a
timestamp is the E-clock read as the command is played, which every
device does where the machine has timer.device.

Without timer.device there is no clock to read, and the device says so
as Vulkan has a device say it: `QueueFamilyProperties.timestamp_valid_bits`
and `PhysicalDeviceLimits.timestamp_period` are 0, and
`timestamp_compute_and_graphics` is false. The pool is made all the
same. Vulkan gives `vkCreateQueryPool` no way to refuse a kind, and a
program learns what its queue can time from the queue family; until
1.93 the pool was refused here. What a timestamp written into it reads
is `CmdWriteTimestamp`'s.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool is the caller's, until DestroyQueryPool. Its values are written
by the queue's task and by the cores that draw the tiles, so it has to
last until the work that names it is done.

**NOTES**

There is one pool for each kind, as in Vulkan: a pool of statistics does
not also count samples.

**BUGS**

None known.

**SEE ALSO**

`CmdBeginQuery`, `CmdWriteTimestamp`, `GetQueryPoolResults`,
`DestroyQueryPool`

**EXAMPLES**

```zig
var counted: ?*facet.QueryPool = null;
_ = fb.CreateQueryPool(device, &.{ .query_type = .occlusion, .query_count = 1 }, &counted);
```

## CreateRenderPass

A render pass: the attachments it draws into, what each starts with and what is kept of it.

**SYNOPSIS**

```zig
fn CreateRenderPass(base: *FacetBase, device: *facet.Device, info: *const facet.RenderPassCreateInfo, render_pass: *?*facet.RenderPass) facet.Result
```

**SINCE**

1.0. LVO -204.

**INPUTS**

- `device` - the device.
- `info` - the attachments and the subpasses that draw into them.
- `render_pass` - where the render pass is written; null when it fails.

**RESULT**

`success`; `error_feature_not_present` for a pass facet.library does
not draw (BEHAVIOR); `error_validation_failed` for no subpass at all, or
a subpass of another bind point than graphics, of more colour
attachments than `PhysicalDeviceLimits.max_color_attachments`, or of a
flag that is none of Vulkan's or facet.library's own
(VUID-VkRenderPassCreateInfo-subpassCount-arraylength,
VUID-VkSubpassDescription-pipelineBindPoint-04952,
-colorAttachmentCount-00845, -flags-parameter;
`error_feature_not_present` until 1.133);
`error_validation_failed` as well for an attachment whose format's
features have not got what its use asks: COLOR_ATTACHMENT for a
colour, DEPTH_STENCIL_ATTACHMENT for a depth, and one of the two for an
input attachment (VUID-VkSubpassDescription-pColorAttachments-02648,
-pDepthStencilAttachment-02650, -pInputAttachments-02647;
`error_format_not_supported` until 1.135, and `error_feature_not_present`
for a d16_unorm_s8_uint one that keeps a plane on a device without
`stored_both`) - though a d16_unorm_s8_uint depth attachment that keeps
neither plane is drawn on such a device, the V3D, whose format query
gives it no DEPTH_STENCIL_ATTACHMENT (BEHAVIOR; docs/facet-vulkan10.md
item 94), as an s8_uint one that keeps nothing would be on a device
without `stored_stencil`, which no device is, one that keeps its
stencil being `error_feature_not_present` there -
for an attachment of a count of
samples that is none of Vulkan's (VUID-VkAttachmentDescription-samples-parameter;
`error_feature_not_present` until 1.134), and for a subpass that names
an attachment there is not, or none where it counts some; attachments
of one subpass of different counts of samples; a resolve attachment
for an unused colour or one of one sample, or of more than one sample
or another format than its colour's; a colour attachment that is the
depth attachment as well, or one named twice; a colour attachment of
a depth format that it reads as an input attachment as well, or a
depth attachment of a colour format that it reads so
(VUID-VkRenderPassCreateInfo-attachment-00834,
VUID-VkSubpassDescription-pInputAttachments-parameter,
-pColorAttachments-parameter, -pColorAttachments-09430,
-pDepthStencilAttachment-01418, -pResolveAttachments-00847 to -00850,
-pDepthStencilAttachment-04438, -pColorAttachments-02648,
-pDepthStencilAttachment-02650, and for the one named twice the render
pass chapter under VkAttachmentDescription: "A given attachment index
must not be used multiple times in a single subpass";
`error_initialization_failed` until 1.134);
`error_feature_not_present` for a subpass that reads its own depth
attachment, which Vulkan allows and this library does not draw
(docs/facet-vulkan10.md item 92; `error_initialization_failed` until
1.134); `error_out_of_host_memory`.

**BEHAVIOR**

The pass has up to 4 subpasses and up to 8 attachments. A subpass draws
into 0 to 4 colour attachments - b8g8r8a8_unorm, r8g8b8a8_unorm or
r5g6b5_unorm_pack16 - 8 in all
the subpasses, and may test against a depth attachment, d16_unorm, s8_uint
or d16_unorm_s8_uint.

A subpass of no colour attachment - a depth attachment alone, the
shadow map's pass and the depth pre-pass, or no attachment at all - is
taken on a device that draws one (`Capabilities.colorless_subpasses`,
the cores' since 1.113), and is `error_feature_not_present` on one
that does not. What its fragment function colours goes nowhere: Mesa's
lavapipe hands llvmpipe a framebuffer of no colour buffers for it
(lvp_execute.c:1974-1980), whose tiles have none to load or store
(lp_rast.c:126-131) and whose blending is a loop over none
(lp_state_fs.c:3618-3622). A subpass with no attachment at all draws
over its render area at the count of samples its pipelines say, as
Vulkan has it: one, or four on a device that draws them
(`framebuffer_no_attachments_sample_counts`, since 1.114; one alone in
1.113).

An attachment holds one sample a pixel, or four on a device that draws
them (`Capabilities.multisampling`, since 1.100), and every attachment of
a subpass holds the same count. A colour attachment of four samples may
name a resolve attachment, of one sample and of its format, which its
samples are averaged into as the subpass ends: over the render area, in
every layer of the framebuffer, each pixel the average of its four
samples as the attachment holds them, as CmdResolveImage averages them
(since 1.109). An attachment of four samples may be an input attachment
as well, read a sample at a time (`shader.Attachment.sampleOf`, since
1.111): from the image's memory where an earlier subpass drew it, and
from the tile where the subpass reads what it draws. An attachment on a
device without the capability holds one sample: one of more is
`error_feature_not_present`. A resolve attachment for a colour of one
sample, or of another format or count, and attachments of one subpass
whose counts differ, are `error_validation_failed`, as Vulkan has none
of them (`error_initialization_failed` until 1.134).

A colour attachment of a subpass may be ATTACHMENT_UNUSED: what the
fragment function writes at that location is discarded, and the
locations after it keep their attachments, as Vulkan has it (since
1.118). Mesa's render pass gives such a reference no image view
(vk_render_pass.c:1924-1930), and lavapipe gives it no colour buffer
(lvp_execute.c:1984-1999). A subpass drawn a part for each colour
attachment has no part for it, and one whose every colour is unused is
drawn as a subpass of none. Drawn together it has no plane in the
tiles (since 1.230; `error_feature_not_present` until then). A resolve
attachment for an unused colour is `error_validation_failed`
(VUID-VkSubpassDescription-pResolveAttachments-00847;
`error_initialization_failed` until 1.134).

The subpasses are drawn one after another. A colour attachment's load op
CLEAR clears the render area the first time a subpass names it; LOAD,
DONT_CARE and later subpasses keep what the image holds. What is drawn is
stored, whatever its store op.

The depth attachment lives in the rasterizer's tiles, and its load op
CLEAR or DONT_CARE - both clear it - and its store op DONT_CARE leave it
there, costing no memory at all. Since 1.30 it may outlive the pass
instead: with the store op STORE each tile's depth is written into the
image's memory as the tile is drawn, and with the load op LOAD each
tile starts from what is there. Both want a device whose
`stored_depth` is true - every device since 1.47 - and an image bound
to memory something is behind, which CreateFramebuffer holds to;
otherwise that is `error_feature_not_present`. A depth the V3D stored
may be one of the 65535ths away from the one the cores would have
stored: the hardware keeps a deeper number and writes its top 16 bits,
which is the same where the depth falls on a 65535th and one more where
it does not.

Since 1.38 the stencil keeps its own the same way, by its own two ops:
with `stencil_store_op` STORE each tile's stencil, a byte a pixel, is
written into its own plane of the image's rows, and with
`stencil_load_op` LOAD each tile starts from what is there. That wants
a format that holds a stencil - `s8_uint` or `d16_unorm_s8_uint` - and
a device whose `stored_stencil` is true, every device again. A format
that holds both keeps each pixel's depth and its stencil beside each
other, so the four ops are taken on their own: a pass may store the
stencil and leave the depth in the tiles, or the other way round.

Each pair of ops is for its own plane, as in Vulkan: `load_op` and
`store_op` for the depth, `stencil_load_op` and `stencil_store_op` for
the stencil (VkAttachmentDescription). A pair whose plane the format
has not loads and stores nothing, whatever it says - the stencil's of a
`d16_unorm`, the depth's of an `s8_uint` - as Mesa's render passes read
each pair only for a plane the format has (vk_render_pass.c:1561-1567,
:1833-1839; `v3dv_cmd_buffer_check_needs_load`,
v3dv_cmd_buffer.c:1533-1544). Until 1.106 such an op was
`error_feature_not_present`.

Keeping either plane of a format that holds **both** - `d16_unorm_s8_uint` -
wants `stored_both` as well (since 1.47): the cores write a pixel's
planes where they lie in its four bytes, while a device that stores the
whole of a tile buffer, the V3D, writes one plane's pixels one after
another and so keeps only a format of that plane alone. There such an
op is `error_validation_failed`, GetPhysicalDeviceFormatProperties
giving the format no DEPTH_STENCIL_ATTACHMENT on such a device
(VUID-VkSubpassDescription-pDepthStencilAttachment-02650;
`error_feature_not_present` until 1.135), and a `d16_unorm` or an
`s8_uint` attachment keeps what it holds. A `d16_unorm_s8_uint`
attachment that keeps neither plane is drawn there all the same, in
the tiles alone, though it breaks the same rule
(docs/facet-vulkan10.md item 94).

Two subpasses share a depth attachment either way. One right after the
other and with the same colour attachments too goes on in the tiles of
the first, which costs nothing at all. Otherwise - another subpass in
between, or other colour attachments, so that the tiles are gone - the
pass keeps it for them (since 1.52): the part that drew it last writes
it into the image's rows and the next one to name it reads it in, both
whatever the attachment's own ops say, those being for the whole pass.
So the depth of a pass over a scene is still there for a pass over it
again, with the colour of something else drawn between them.

That wants what keeping it always wants: a device whose `stored_depth`
is true for the depth and `stored_stencil` for the stencil - and
`stored_both` where the format holds both - and an image with memory
something is behind, which CreateFramebuffer holds to
(`error_feature_not_present` for a transient one, which has none).

Since 1.37 a subpass may read attachments as well as draw into them:
up to 8 `input_attachments`, each read pixel by pixel at the
fragment's own place (`shader.Resources.input`, `shader.Attachment`).
Such an attachment is read out of the image's memory, so its format is
one whose pixels are kept in rows - b8g8r8a8_unorm, r8g8b8a8_unorm or
r5g6b5_unorm_pack16, anything else being `error_validation_failed`
(since 1.135; `error_format_not_supported` before), as no other colour
format has COLOR_ATTACHMENT - and what it holds is what an earlier
subpass drew, or what its load op left there.

**A depth attachment is read that way too** since 1.62
(`Capabilities.sampled_depth`): one plane of it, the one the
view's aspect names, the depth as 0 to 1 and the stencil as the whole
number it is (`CreateImageView`, `shader.Attachment`). Where an
earlier subpass drew that depth, the part which drew it last writes it
into the image's rows for this subpass to read, the way a depth two
subpasses share is kept (1.52): so it wants `stored_depth`, a stencil
`stored_stencil`, and a format holding both `stored_both`. The image
is one made IMAGE_USAGE_INPUT_ATTACHMENT, which for a depth means
memory behind it and not the tiles alone - a transient one is refused
(CreateImage).

**A subpass may read the colour attachment it is drawing into** since
1.64: the subpass names one of its own colour attachments as an input
attachment, which Vulkan allows - "the same view can be used
simultaneously as an input and color or depth/stencil attachment".
Until 1.134 the pass also had to carry Vulkan's self-dependency by
region, a `SubpassDependency` of that subpass on itself with
DEPENDENCY_BY_REGION; it is not read now. It is read as any input attachment is - the
`input_attachment` descriptor written with a view of it, and
`shader.Fragments.input` then `colorAt` at the fragment's own place -
and what it answers there is the tile, which already holds that pixel
(since 1.65). So programmable blending costs no copy here: the pixel
is where the tiles are.

Only the fragment's own pixel is read: the rest of the attachment is
in other tiles, drawn on other cores or not yet drawn, and reads as
transparent black - which is all Vulkan's by-region dependency
promises either. A subpass of several colour attachments drawn
together reads one of them this way, whichever it is (the first alone
until 1.230, docs/facet-vulkan10.md item 80), and one that reads two
is drawn once for each of them. Reading the depth attachment it draws
into is not among this, and is `error_feature_not_present` (item 92;
`error_initialization_failed` until 1.134).

Without that dependency the subpass is drawn the same way since 1.134.
Vulkan allows such a pass - a feedback loop, whose reads it leaves
undefined where nothing orders the write before them - and the tile's
pixel is an answer it allows; until then the pass was refused, with
`error_initialization_failed`. Only a device whose `input_attachments`
is true reads any - the cores, and since 1.216 the V3D - others
answering `error_feature_not_present`; and only one whose
`tile_inputs` is true reads an attachment the subpass draws into, the
cores and not the V3D. The pass does not say
which descriptor a subpass reads one through: the set written with the
`input_attachment` descriptor does (UpdateDescriptorSets), and the
image wants IMAGE_USAGE_INPUT_ATTACHMENT (CreateImage).

A subpass of several colour attachments is drawn **together**, in one
pass over the tiles, on a device whose fragment functions write
several (`several_outputs`, the cores), as lavapipe draws a subpass's
colour buffers at once: the vertices are worked once, the triangles
binned once and a quad's fragment function called once for all of
them, and each attachment is blended its own way, into a plane of each
tile's own. A function writes the colours of the locations it has
outputs for (`shader.fragmentOutputs`, `shader.Fragments.colorsOf`),
and an attachment at a location past them is left as it is, as
llvmpipe blends only the colour buffers a shader has an output for
(lp_state_fs.c:3618-3623): a `fragment` entry's one colour is the
first's. A subpass that reads two of its own colour attachments, and
every subpass of several on the V3D, whose programs write one colour,
is drawn once for each instead, its commands played over: each time
the function's output at that attachment's location is drawn, and an
attachment past its outputs is left as it is there too (since 1.230;
until then that was every subpass unless it carried facet.library's
own SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER, from 1.51, and every
attachment got a fixed function's one colour, `shader.Resources.output`
telling it which was drawn). A flag in `flags` is none of Vulkan
1.0's (VUID-VkSubpassDescription-flags-parameter):
`error_validation_failed` since 1.133, `error_feature_not_present`
before.

Attachments a subpass does not name are left as they are. The
dependencies say nothing of what waits for what - a queue's commands
are done one after the other - and are not read. From 1.64 to 1.133
one thing was read of them: a subpass's dependency on itself by
region, without which it could not read the attachment it draws into.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The render pass is the caller's, until DestroyRenderPass. The arrays
in `info` are read during the call alone.

**NOTES**

LOAD and DONT_CARE are the same: a tile nothing is drawn into is
neither read nor written, so keeping costs nothing there, where clearing
writes every tile.

**BUGS**

None known.

**SEE ALSO**

`CreateFramebuffer`, `CmdBeginRenderPass`, `DestroyRenderPass`

**EXAMPLES**

```zig
const color = facet.AttachmentDescription{ .format = .b8g8r8a8_unorm, .load_op = .clear, .store_op = .store, .final_layout = .present_src };
const color_ref = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color_ref) };
var pass: ?*facet.RenderPass = null;
_ = fb.CreateRenderPass(device, &.{ .attachment_count = 1, .attachments = @ptrCast(&color), .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &pass);
```

## CreateSampler

A sampler: the filter, the levels, the edges and the comparison a texture bound beside it is sampled with.

**SYNOPSIS**

```zig
fn CreateSampler(base: *FacetBase, device: *facet.Device, info: *const facet.SamplerCreateInfo, sampler: *?*facet.Sampler) facet.Result
```

**SINCE**

1.28. LVO -448.

**INPUTS**

- `device` - the device.
- `info` - the filters, the mipmap mode, the three address modes, the
  bias and clamp on the level, the anisotropy, the comparison and the
  border colour.
- `sampler` - where the sampler is written; null when it fails.

**RESULT**

`success`; `error_validation_failed` for an address mode that is none
of the five (Vulkan 1.0's four and `mirror_clamp_to_edge`), or for a
filter, mipmap mode or compare operation that is none of Vulkan 1.0's,
or, where an address mode clamps to the border, for a border colour
that is none of its six
(VUID-VkSamplerCreateInfo-addressModeU-parameter and the other members'
own, -compareEnable-01080, -addressModeU-01078;
`error_feature_not_present` until 1.133); `error_validation_failed` for `unnormalized_coordinates` asked for
beside something Vulkan does not allow with it, on any device
(VUID-VkSamplerCreateInfo-unnormalizedCoordinates-01072 to -01077;
`error_initialization_failed` until 1.134); `error_feature_not_present`
for `unnormalized_coordinates` that keeps to them on a device that
reads none (`Capabilities.unnormalized_coordinates`);
`error_out_of_host_memory`.

**BEHAVIOR**

The sampler holds what it was given, in the terms the sampling is
written in (`texture.Sampler`): nothing is worked out again for each
sample.

`max_anisotropy` is held to the device's own
`PhysicalDeviceLimits.max_sampler_anisotropy` (since 1.80; the
library's cap of 16 before, whatever the device said)
rather than refused above it, and is taken only where
`Capabilities.sampler_anisotropy` says so; without
`anisotropy_enable` it is 1, one sample. `max_lod` below `min_lod`
leaves the sample on `min_lod`. `compare_enable` makes every sample
through it a shadow sample: what is read is compared with the reference
the fragment function carries, and what comes out is how much of the
sample passed, not a colour.

`unnormalized_coordinates` places the sample in texels of the texture
rather than 0 to 1 across it, for a program that reads a texture as a
table of values (since 1.67). Vulkan asks five things of such a
sampler, and all five are held to here, an `error_validation_failed`
for each (`error_initialization_failed` until 1.134):
- one filter for both: `mag_filter` and `min_filter` the same. Which of
  the two a sample would take is worked out from how fast the
  coordinates change, which says nothing in texels - so Vulkan has
  them equal and the question does not arise.
- `mipmap_mode` `nearest`, and `min_lod` and `max_lod` both 0: the
  first level and no other, the coordinates being that level's texels.
- no `anisotropy_enable`: one sample.
- no `compare_enable`: a colour and not a comparison.
- `address_mode_u` and `address_mode_v` either `clamp_to_edge` or
  `clamp_to_border`. `address_mode_w` is taken as it is given: Vulkan
  has no 3D texture read this way at all, and a 3D texture's `r` is
  counted in slices here, which is the library's own answer.

All five of Vulkan's address modes are taken, `mirror_clamp_to_edge`
among them since 1.49: the texture turned round once below 0 and held
at its edge past the far side. The three border colours are Vulkan's
six: an int border and a float border are the same here, a texel being
read as 0 to 1 whatever its format, and Vulkan 1.0 has no border but
transparent black, opaque black and opaque white.

A sampler is made on either device and read by either: the cores'
sampling takes it whole, and the V3D's TMU is told it whole as v3dv
packs it (since 1.140), but for a comparison. A pipeline whose fragment
form samples through one (`shader.FixedKind.texture_sampled`,
`texture_shadow`, since 1.49 `texture_array_sampled`,
`texture_cube_sampled` and `texture_3d_sampled`, and since 1.53
`texture_cube_array_sampled`) is refused on a device whose
`Capabilities.samplers` is false, or some of them are: the V3D drew
the 2D, array, cube and 3D ones since 1.141, and every one since
1.234.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The sampler is the caller's, until DestroySampler. It has to last as
long as the sets written with it are drawn with: a set holds the
address of what it keeps.

**NOTES**

The sampler is read by every core that samples through it at once, and
written by nothing after it is made.

**BUGS**

None known.

**SEE ALSO**

`DestroySampler`, `UpdateDescriptorSets`, `CreateDescriptorSetLayout`

**EXAMPLES**

```zig
var sampler: ?*facet.Sampler = null;
_ = fb.CreateSampler(device, &.{
    .mipmap_mode = .linear,
    .address_mode_u = .clamp_to_edge,
    .address_mode_v = .clamp_to_edge,
    .max_lod = facet.texture.lod_unclamped,
    .anisotropy_enable = true,
    .max_anisotropy = 4,
}, &sampler);

// A table of values, read at the texel the coordinates name.
var table: ?*facet.Sampler = null;
_ = fb.CreateSampler(device, &.{
    .mag_filter = .nearest,
    .min_filter = .nearest,
    .address_mode_u = .clamp_to_edge,
    .address_mode_v = .clamp_to_edge,
    .unnormalized_coordinates = true,
}, &table);
```

## CreateScreenSurface

A surface over a screen the program has opened, written to `surface`.

**SYNOPSIS**

```zig
fn CreateScreenSurface(base: *FacetBase, instance: *facet.Instance, info: *const facet.ScreenSurfaceCreateInfo, surface: *?*facet.Surface) facet.Result
```

**SINCE**

1.0. LVO -320.

**INPUTS**

- `instance` - the instance.
- `info` - the screen, the whole of which the surface is.
- `surface` - where the surface goes; null when none was made.

**RESULT**

`success`; `error_initialization_failed` without intuition.library, or
without rtg.library 1.5 or newer; `error_out_of_host_memory`.

**BEHAVIOR**

A swapchain made on the surface has the screen's buffers as its
images: the first is the screen's own buffer, the one its bar and windows
are drawn in, and the rest are made in the display's memory as
AllocScreenBuffer makes them. Presenting an image is ChangeScreenBuffer:
the display takes it up at the start of its next frame. The screen can be
pulled down, put behind another and brought forward as before.

intuition.library and rtg.library are opened for as long as the surface
lasts.

**CONTEXT**

- Waits: for the screen list's semaphore.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The surface is the caller's, to give back with `DestroySurface` before
the screen closes and before the instance goes. The screen stays the
caller's.

**NOTES**

A screen whose pixels are neither 32 bits nor 565 has no format
facet.library draws in: GetPhysicalDeviceSurfaceFormats lists none for
it.

**BUGS**

None known.

**SEE ALSO**

`DestroySurface`, `GetPhysicalDeviceSurfaceCapabilities`, `CreateSwapchain`

**EXAMPLES**

```zig
var surface: ?*facet.Surface = null;
if (fb.CreateScreenSurface(instance, &.{ .screen = screen }, &surface) != .success) return error.NoSurface;
defer fb.DestroySurface(instance, surface);
```

## CreateSemaphore

A semaphore: signalled by one submission, waited for by another.

**SYNOPSIS**

```zig
fn CreateSemaphore(base: *FacetBase, device: *facet.Device, info: *const facet.SemaphoreCreateInfo, semaphore: *?*facet.Semaphore) facet.Result
```

**SINCE**

1.0. LVO -196.

**INPUTS**

- `device` - the device.
- `info` - 0 for its flags.
- `semaphore` - where the semaphore is written; null when it fails.

**RESULT**

`success`; `error_out_of_host_memory`.

**BEHAVIOR**

A semaphore is an exec waitable, unsignalled at first. A submission
that waits for it takes the signal: each signal lets one go.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The semaphore is the caller's, until DestroySemaphore.

**NOTES**

What a swapchain's image becoming free signals, and a frame's drawing
waits for before it starts.

**BUGS**

None known.

**SEE ALSO**

`DestroySemaphore`, `QueueSubmit`

**EXAMPLES**

```zig
var drawn: ?*facet.Semaphore = null;
if (fb.CreateSemaphore(device, &.{}, &drawn) != .success) return error.NoSemaphore;
```

## CreateShaderModule

A shader module: the vertex and fragment functions a `shader.Code` names.

**SYNOPSIS**

```zig
fn CreateShaderModule(base: *FacetBase, device: *facet.Device, info: *const facet.ShaderModuleCreateInfo, module: *?*facet.ShaderModule) facet.Result
```

**SINCE**

1.0. LVO -220.

**INPUTS**

- `device` - the device.
- `info` - `code`, a shader.Code, and its size; `flags`, which with
  `SHADER_MODULE_CREATE_SPIRV` says the code is a `shader.Module`
  instead and carries SPIR-V beside the entries (since 1.75).
- `module` - where the module is written; null when it fails.

**RESULT**

`success`; `error_invalid_shader_nv` for code that is not a
shader.Code, or an entry of a stage that is neither vertex nor
fragment, or with more varyings than a vertex carries, or - with
`SHADER_MODULE_CREATE_SPIRV` - for a `code_size` narrower than a
`shader.Module`, a `spirv_count` that is not the entry count, or words
that are not SPIR-V at all; `error_out_of_host_memory`. Two stages
carry something else in that word: a compute entry its workgroup
(`shader.computeGroup`), and a tessellation control entry the floats
its patch carries to its evaluation function (`shader.control`, since
1.50). What those may hold is CreateComputePipelines' and
CreateGraphicsPipelines' to say.

**BEHAVIOR**

The entries are copied. The functions they name are the program's
own, compiled into it: CreateGraphicsPipelines takes a pipeline's from
them by stage and name.

With `SHADER_MODULE_CREATE_SPIRV` the code is a `shader.Module`: a
`shader.Code` with a second array behind it, one `shader.Spirv` for
each entry, holding the SPIR-V of that entry's shader or nothing
(since 1.75). The table is copied like the entries; the words
themselves stay the program's.

Those words are looked over here only for what no device could ever
run - a header that is not SPIR-V's, a word count that walks off the
end, an instruction that is none - and such a module is refused. A
module that is merely richer than this device's own format is kept:
CreateGraphicsPipelines hands it to the driver, and a driver that
cannot make code of it is the one to say so
(`error_feature_not_present`). A device without a processor of its own
ignores the words and calls the function.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The module is the caller's, until DestroyShaderModule. The code is
read during the call alone; the functions, and the names, have to last
as long as the module and the pipelines made from it - as the program's
code does.

**NOTES**

A shader runs on every core at once and on the queue's task: see
sdk.facet.shader for what it may do.

`error_invalid_shader_nv` is the one result this call answers that
core Vulkan 1.0 does not list for `vkCreateShaderModule`: there the
whole list is success and the two out-of-memory codes, because code
that is not valid SPIR-V breaks that call's valid usage and so is
undefined behaviour rather than a reportable error. Core Vulkan 1.0
therefore has no code at all that means "these words are malformed",
and facet keeps the refusal on purpose rather than take the undefined
behaviour: a program's own bug in its words is told to it here, at the
call that read them, which is the first of the two tiers above. The
number is Khronos's own for that meaning (-1000012000,
`VK_ERROR_INVALID_SHADER_NV`, contributed by VK_NV_glsl_shader), not
one invented here, and the layer that has to translate it is a Vulkan
shim running without that extension enabled - not this call. (Said in
1.80; the behaviour is 1.75's.)

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`, `DestroyShaderModule`, `sdk.facet.spirv`

**EXAMPLES**

```zig
const entries = [_]facet.shader.Entry{
    facet.shader.vertex("main", &boxVertex, 2),
    facet.shader.fragment("main", &boxFragment, 2),
};
const code = facet.shader.Code{ .entry_count = entries.len, .entries = &entries };
var module: ?*facet.ShaderModule = null;
_ = fb.CreateShaderModule(device, &.{ .code = &code }, &module);
```

## CreateSwapchain

A swapchain on a surface, written to `swapchain`.

**SYNOPSIS**

```zig
fn CreateSwapchain(base: *FacetBase, device: *facet.Device, info: *const facet.SwapchainCreateInfo, swapchain: *?*facet.Swapchain) facet.Result
```

**SINCE**

1.0. LVO -344.

**INPUTS**

- `device` - the device whose queue presents its images.
- `info` - the surface, how many images at least, their format and size
  - the surface's own, as GetPhysicalDeviceSurfaceFormats and
  GetPhysicalDeviceSurfaceCapabilities give them - what they are used
  for, the present mode, and the swapchain before it, if any.
- `swapchain` - where the swapchain goes; null when none was made.

**RESULT**

`success`; `error_out_of_device_memory` when the display's memory has
no room for that many pictures; `error_native_window_in_use` when the
surface has a swapchain that is not `old_swapchain`;
`error_validation_failed` for a format other than the one
GetPhysicalDeviceSurfaceFormats gives, or on a surface it gives none
for, which GetPhysicalDeviceSurfaceSupport says no queue presents to
(VUID-VkSwapchainCreateInfoKHR-imageFormat-01273, -surface-01270;
`error_format_not_supported` until 1.135), for a use, a present mode or layers the
surface does not have, as GetPhysicalDeviceSurfaceCapabilities and
GetPhysicalDeviceSurfacePresentModes give them
(VUID-VkSwapchainCreateInfoKHR-presentMode-01427, -imageArrayLayers-01275,
-presentMode-01281; `error_feature_not_present` until 1.133), and for
a size that is not the surface's, its least and its most extent being
the one it has (-pNext-07781; `error_initialization_failed` until
1.134);
`error_surface_lost` when the window the surface is over has closed;
`error_out_of_host_memory`.

**BEHAVIOR**

`min_image_count` images are made, at least one and at most four. On a
screen the first is the screen's own buffer, shown as the swapchain
starts; the rest are new buffers, black, made as AllocScreenBuffer makes
them. Each is an image of `rows`, bound already, its pixels the
buffer's: what is drawn into it is handed on to the display tile by tile
as the render pass ends.

`image_usage` may be COLOR_ATTACHMENT, TRANSFER_SRC and TRANSFER_DST,
in any mix (since 1.43): an image is drawn into through a render pass,
copied out of - a picture of the frame, taken with CmdCopyImageToBuffer -
and copied into. SAMPLED is not among them: a texture is kept in
blocks of texels, which a display's buffer is not. `present_mode` has
to be `fifo`: a buffer is shown from the display's next frame on, and
there is no way to ask a display for anything else.

`old_swapchain` is handed on: it hands out no more images
(AcquireNextImage answers `error_out_of_date`), and what it was given to
present is still shown. It is destroyed with DestroySwapchain as before.

**CONTEXT**

- Waits: for the screen list's semaphore.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The swapchain is the caller's, to give back with `DestroySwapchain`
before the surface goes. Its images are the swapchain's: they are not
bound, and not destroyed, by the program.

**NOTES**

A display's memory holds a few pictures, and every screen open takes
one: on a display with room for three - Workbench's, the program's screen
and one more - two images is all there is. A swapchain made while an
older one is there, even handed on from it, has none of its pictures:
make the new swapchain after destroying the old one where both would not
fit.

**BUGS**

None known.

**SEE ALSO**

`DestroySwapchain`, `GetSwapchainImages`, `AcquireNextImage`, `QueuePresent`

**EXAMPLES**

```zig
var swapchain: ?*facet.Swapchain = null;
const result = fb.CreateSwapchain(device, &.{
    .surface = surface.?,
    .min_image_count = 2,
    .image_format = format.format,
    .image_extent = capabilities.current_extent,
}, &swapchain);
```

## CreateWindowSurface

A surface over the inside of a window the program has opened, written to `surface`.

**SYNOPSIS**

```zig
fn CreateWindowSurface(base: *FacetBase, instance: *facet.Instance, info: *const facet.WindowSurfaceCreateInfo, surface: *?*facet.Surface) facet.Result
```

**SINCE**

1.0. LVO -364.

**INPUTS**

- `instance` - the instance.
- `info` - the window, whose inside - within its border - the surface is.
- `surface` - where the surface goes; null when none was made.

**RESULT**

`success`; `error_initialization_failed` without intuition.library,
graphics.library, layers.library or rtg.library, or with an
intuition.library that does not number its windows (before 0.47);
`error_out_of_host_memory`.

**BEHAVIOR**

A swapchain made on the surface has pictures in memory as its images,
the size of the window inside its border when the swapchain is made.
Presenting one waits for the display's next frame and copies the picture
into the window, through the window's layer, which is held meanwhile:
what covers the window is left alone, and the board's engine does the
copying. Copied as the frame starts, the picture is in place before the
display reads that part of the screen, so the window never shows half of
one picture and half of the next; a present is shown a frame at most
after the one before. An image is free again as soon as it is copied, so
a swapchain of one image is drawn, copied and drawn again, and one of two
is drawn while the other waits for its frame.

The window can be moved, put behind others and brought forward while
the swapchain is in use: each picture lands where the window is then.
Once it is made bigger or smaller, the swapchain is out of date:
AcquireNextImage and QueuePresent answer `error_out_of_date`, and a new
swapchain of the new size is made, the old one handed to it as
`old_swapchain`. A picture presented after the window was made smaller
and before that is cut to the window's inside.

The window is found by its number (`WA_Number`) each time it is read or
drawn into, so a window that closes under the surface is never drawn
into once it has gone. That is what happens to a program that ends -
returns, or is stopped by a fault - with its window open while facet's
queue still has a frame of it to show: intuition closes the window, the
frame is not copied, and AcquireNextImage, QueuePresent, CreateSwapchain
and the surface queries answer `error_surface_lost` from then on. The
swapchain and the surface are still destroyed as before.

intuition.library, graphics.library, layers.library and rtg.library are
opened for as long as the surface lasts.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed; while the surface lasts, the calls that read or
  show on it take the screens' semaphore (`LockIBase`), so they are
  never made holding a layer's lock.
- Process: a Task will do.

**OWNERSHIP**

The surface is the caller's, to give back with `DestroySurface` before
the window closes and before the instance goes. The window stays the
caller's: its IDCMP messages, its gadgets and its border too. What the
program draws into the window's inside itself is drawn over by the next
picture.

**NOTES**

A window on a screen whose pixels are neither 32 bits nor 565 has no
format facet.library draws in: GetPhysicalDeviceSurfaceFormats lists
none for it. A simple-refresh window with `WA_NoCareRefresh` keeps no copy of its
covered parts, which the next picture draws anyway.

**BUGS**

None known.

**SEE ALSO**

`DestroySurface`, `CreateScreenSurface`, `CreateSwapchain`

**EXAMPLES**

```zig
var surface: ?*facet.Surface = null;
if (fb.CreateWindowSurface(instance, &.{ .window = window }, &surface) != .success) return error.NoSurface;
defer fb.DestroySurface(instance, surface);
```

## DestroyBuffer

The buffer given back.

**SYNOPSIS**

```zig
fn DestroyBuffer(base: *FacetBase, device: *facet.Device, buffer: ?*facet.Buffer) void
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `device` - the device it was made on.
- `buffer` - the buffer, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No work the queue has not finished may use it: wait for its fence
first. The memory it was bound into stays as it is.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffer is gone; its memory is still the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateBuffer`

**EXAMPLES**

```zig
fb.DestroyBuffer(device, vertices);
```

## DestroyBufferView

A buffer view given back.

**SYNOPSIS**

```zig
fn DestroyBufferView(base: *FacetBase, device: *facet.Device, view: ?*facet.BufferView) void
```

**SINCE**

1.32. LVO -496.

**INPUTS**

- `device` - the device it was made on.
- `view` - the view, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

The view's memory is given back. The buffer it was made of is untouched:
a view holds none of its bytes.

A set a destroyed view was written into reads bytes that are no longer
a view's, as Vulkan has it: the program writes the set again, or does
not submit work that reads it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The view is gone; nothing of the buffer is.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateBufferView`

**EXAMPLES**

```zig
fb.DestroyBufferView(device, view);
```

## DestroyCommandPool

The pool given back, and every command buffer allocated from it.

**SYNOPSIS**

```zig
fn DestroyCommandPool(base: *FacetBase, device: *facet.Device, pool: ?*facet.CommandPool) void
```

**SINCE**

1.0. LVO -124.

**INPUTS**

- `device` - the device it was made on.
- `pool` - the pool, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No buffer of it may be pending: wait for the fences of the work it was
submitted with first.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool and its command buffers are gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateCommandPool`, `FreeCommandBuffers`

**EXAMPLES**

```zig
fb.DestroyCommandPool(device, pool);
```

## DestroyDescriptorPool

The descriptor pool given back, and every set allocated from it.

**SYNOPSIS**

```zig
fn DestroyDescriptorPool(base: *FacetBase, device: *facet.Device, pool: ?*facet.DescriptorPool) void
```

**SINCE**

1.0. LVO -248.

**INPUTS**

- `device` - the device.
- `pool` - a pool CreateDescriptorPool made, or null, which does
  nothing.

**RESULT**

None.

**BEHAVIOR**

No command buffer still pending may have bound one of its sets.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool is gone, and its sets.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateDescriptorPool`, `ResetDescriptorPool`

**EXAMPLES**

```zig
fb.DestroyDescriptorPool(device, pool);
```

## DestroyDescriptorSetLayout

The descriptor set layout given back; the sets allocated with it stay.

**SYNOPSIS**

```zig
fn DestroyDescriptorSetLayout(base: *FacetBase, device: *facet.Device, layout: ?*facet.DescriptorSetLayout) void
```

**SINCE**

1.0. LVO -232.

**INPUTS**

- `device` - the device.
- `layout` - a layout CreateDescriptorSetLayout made, or null, which
  does nothing.

**RESULT**

None.

**BEHAVIOR**

A set keeps what it needs of its layout; so does a pipeline layout.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The layout is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateDescriptorSetLayout`

**EXAMPLES**

```zig
fb.DestroyDescriptorSetLayout(device, set_layout);
```

## DestroyDevice

The device given back, and its queue's task ended.

**SYNOPSIS**

```zig
fn DestroyDevice(base: *FacetBase, device: ?*facet.Device) void
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `device` - a device CreateDevice made, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

Everything made from the device has to be destroyed or freed first,
and its queue idle (DeviceWaitIdle). Memory not freed is left as it
is, and said so on the debug output.

**CONTEXT**

- Waits: for the queue's task to end.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The device is gone, and its queue with it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateDevice`, `DestroyInstance`

**EXAMPLES**

```zig
fb.DestroyDevice(device);
```

## DestroyEvent

The event given back.

**SYNOPSIS**

```zig
fn DestroyEvent(base: *FacetBase, device: *facet.Device, event: ?*facet.Event) void
```

**SINCE**

1.129. LVO -552.

**INPUTS**

- `device` - the device it was made on.
- `event` - the event, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No work still to be done may set it, reset it or wait for it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The event is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateEvent`

**EXAMPLES**

```zig
fb.DestroyEvent(device, uploaded);
```

## DestroyFence

The fence given back.

**SYNOPSIS**

```zig
fn DestroyFence(base: *FacetBase, device: *facet.Device, fence: ?*facet.Fence) void
```

**SINCE**

1.0. LVO -180.

**INPUTS**

- `device` - the device it was made on.
- `fence` - the fence, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No submission still to be done may signal it, and no task may be
waiting on it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The fence is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateFence`

**EXAMPLES**

```zig
fb.DestroyFence(device, frame_done);
```

## DestroyFramebuffer

The framebuffer given back.

**SYNOPSIS**

```zig
fn DestroyFramebuffer(base: *FacetBase, device: *facet.Device, framebuffer: ?*facet.Framebuffer) void
```

**SINCE**

1.0. LVO -216.

**INPUTS**

- `device` - the device.
- `framebuffer` - a framebuffer CreateFramebuffer made, or null, which
  does nothing.

**RESULT**

None.

**BEHAVIOR**

No command buffer still pending may draw into it. Its views stay.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The framebuffer is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateFramebuffer`

**EXAMPLES**

```zig
fb.DestroyFramebuffer(device, frame);
```

## DestroyImage

The image given back.

**SYNOPSIS**

```zig
fn DestroyImage(base: *FacetBase, device: *facet.Device, image: ?*facet.Image) void
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `device` - the device it was made on.
- `image` - the image, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No work the queue has not finished may use it, and its views go
first. The memory it was bound into stays as it is. A swapchain's
image is left alone: it goes with the swapchain.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The image is gone; its memory is still the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateImage`, `DestroyImageView`

**EXAMPLES**

```zig
fb.DestroyImage(device, picture);
```

## DestroyImageView

The view given back.

**SYNOPSIS**

```zig
fn DestroyImageView(base: *FacetBase, device: *facet.Device, view: ?*facet.ImageView) void
```

**SINCE**

1.0. LVO -116.

**INPUTS**

- `device` - the device its image was made on.
- `view` - the view, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No work the queue has not finished may use it, nor a framebuffer or a
descriptor set still in use. The image stays as it is.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The view is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateImageView`

**EXAMPLES**

```zig
fb.DestroyImageView(device, view);
```

## DestroyInstance

The instance given back.

**SYNOPSIS**

```zig
fn DestroyInstance(base: *FacetBase, instance: ?*facet.Instance) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `instance` - an instance CreateInstance made, or null, which does
  nothing.

**RESULT**

None.

**BEHAVIOR**

Every device and surface made from the instance has to be destroyed
first. One that is not is left as it is, with the instance under it,
and said so on the debug output: a device's queue's task may still be
running.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The instance is gone; so are its physical devices.

**NOTES**

The library may go once its last instance has: an Expunge it refused
while instances lasted is tried again when memory runs short.

**BUGS**

None known.

**SEE ALSO**

`CreateInstance`, `DestroyDevice`

**EXAMPLES**

```zig
fb.DestroyInstance(instance);
```

## DestroyPipeline

The pipeline given back: no submission still drawing with it.

**SYNOPSIS**

```zig
fn DestroyPipeline(base: *FacetBase, device: *facet.Device, pipeline: ?*facet.Pipeline) void
```

**SINCE**

1.0. LVO -272.

**INPUTS**

- `device` - the device.
- `pipeline` - a pipeline CreateGraphicsPipelines made, or null, which
  does nothing.

**RESULT**

None.

**BEHAVIOR**

No command buffer still pending may have bound it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pipeline is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateGraphicsPipelines`

**EXAMPLES**

```zig
fb.DestroyPipeline(device, pipeline);
```

## DestroyPipelineCache

The pipeline cache given back.

**SYNOPSIS**

```zig
fn DestroyPipelineCache(base: *FacetBase, device: *facet.Device, cache: ?*facet.PipelineCache) void
```

**SINCE**

1.130. LVO -584.

**INPUTS**

- `device` - the device it was made on.
- `cache` - the cache, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

As lavapipe gives its back (`lvp_DestroyPipelineCache`,
lvp_pipeline_cache.c:55-68). The pipelines made with it are not its,
and stay.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The cache is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreatePipelineCache`

**EXAMPLES**

```zig
fb.DestroyPipelineCache(device, cache);
```

## DestroyPipelineLayout

The pipeline layout given back.

**SYNOPSIS**

```zig
fn DestroyPipelineLayout(base: *FacetBase, device: *facet.Device, layout: ?*facet.PipelineLayout) void
```

**SINCE**

1.0. LVO -240.

**INPUTS**

- `device` - the device.
- `layout` - a layout CreatePipelineLayout made, or null, which does
  nothing.

**RESULT**

None.

**BEHAVIOR**

The pipelines made with it stay.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The layout is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreatePipelineLayout`

**EXAMPLES**

```zig
fb.DestroyPipelineLayout(device, layout);
```

## DestroyQueryPool

The pool given back.

**SYNOPSIS**

```zig
fn DestroyQueryPool(base: *FacetBase, device: *facet.Device, pool: ?*facet.QueryPool) void
```

**SINCE**

1.29. LVO -460.

**INPUTS**

- `device` - the device it was made on.
- `pool` - the pool, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No command buffer that names it may be pending: the queue's task and the
cores that draw the tiles write its values as the work is done.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The pool is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateQueryPool`

**EXAMPLES**

```zig
fb.DestroyQueryPool(device, counted);
```

## DestroyRenderPass

The render pass given back.

**SYNOPSIS**

```zig
fn DestroyRenderPass(base: *FacetBase, device: *facet.Device, render_pass: ?*facet.RenderPass) void
```

**SINCE**

1.0. LVO -208.

**INPUTS**

- `device` - the device.
- `render_pass` - a render pass CreateRenderPass made, or null, which does
  nothing.

**RESULT**

None.

**BEHAVIOR**

No command buffer still pending may have recorded it. The framebuffers
and pipelines made for it stay.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The render pass is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateRenderPass`

**EXAMPLES**

```zig
fb.DestroyRenderPass(device, pass);
```

## DestroySampler

The sampler given back.

**SYNOPSIS**

```zig
fn DestroySampler(base: *FacetBase, device: *facet.Device, sampler: ?*facet.Sampler) void
```

**SINCE**

1.28. LVO -452.

**INPUTS**

- `device` - the device it was made on.
- `sampler` - the sampler, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No set written with it may be drawn with any more, and no command
buffer that bound such a set may be pending: a set holds the address of
what the sampler keeps, and the draws read it as they run.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The sampler is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateSampler`

**EXAMPLES**

```zig
fb.DestroySampler(device, sampler);
```

## DestroySemaphore

The semaphore given back.

**SYNOPSIS**

```zig
fn DestroySemaphore(base: *FacetBase, device: *facet.Device, semaphore: ?*facet.Semaphore) void
```

**SINCE**

1.0. LVO -200.

**INPUTS**

- `device` - the device it was made on.
- `semaphore` - the semaphore, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

No submission still to be done may wait for it or signal it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The semaphore is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateSemaphore`

**EXAMPLES**

```zig
fb.DestroySemaphore(device, drawn);
```

## DestroyShaderModule

The shader module given back; the pipelines made from it stay.

**SYNOPSIS**

```zig
fn DestroyShaderModule(base: *FacetBase, device: *facet.Device, module: ?*facet.ShaderModule) void
```

**SINCE**

1.0. LVO -224.

**INPUTS**

- `device` - the device.
- `module` - a module CreateShaderModule made, or null, which does
  nothing.

**RESULT**

None.

**BEHAVIOR**

A pipeline keeps the functions it took from the module.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The module is gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateShaderModule`

**EXAMPLES**

```zig
fb.DestroyShaderModule(device, module);
```

## DestroySurface

The surface given back: every swapchain made on it destroyed first.

**SYNOPSIS**

```zig
fn DestroySurface(base: *FacetBase, instance: *facet.Instance, surface: ?*facet.Surface) void
```

**SINCE**

1.0. LVO -324.

**INPUTS**

- `instance` - the instance it was made from.
- `surface` - the surface; null does nothing.

**RESULT**

None.

**BEHAVIOR**

The libraries it opened are closed. A surface with a swapchain left is
kept as it is, and said so on the debug output.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The screen or window it was over stays open: it is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateScreenSurface`, `CreateWindowSurface`, `DestroySwapchain`

**EXAMPLES**

```zig
fb.DestroySurface(instance, surface);
```

## DestroySwapchain

The swapchain given back, and its images.

**SYNOPSIS**

```zig
fn DestroySwapchain(base: *FacetBase, device: *facet.Device, swapchain: ?*facet.Swapchain) void
```

**SINCE**

1.0. LVO -348.

**INPUTS**

- `device` - the device it was made with.
- `swapchain` - the swapchain; null does nothing.

**RESULT**

None.

**BEHAVIOR**

What the device's queue still has to do is done first, the images it
was given to present shown. On a screen the screen's own buffer is shown
again, and the buffers made for the swapchain are freed.

**CONTEXT**

- Waits: for the queue's work, and for the display's next frame where
  the screen's own buffer is shown again.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The framebuffers and views made of its images go first: the images go
with it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateSwapchain`

**EXAMPLES**

```zig
fb.DestroySwapchain(device, swapchain);
```

## DeviceWaitIdle

Wait until every queue of the device has done all it was given.

**SYNOPSIS**

```zig
fn DeviceWaitIdle(base: *FacetBase, device: *facet.Device) facet.Result
```

**SINCE**

1.0. LVO -172.

**INPUTS**

- `device` - the device.

**RESULT**

`success`; `error_device_lost` once the device is lost. The queue is idle
either way.

**BEHAVIOR**

QueueWaitIdle on its queue; at once for a device without one.

**CONTEXT**

- Waits: yes, on the queue's idle waitable.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

What a program does before it destroys what its work uses, and the device.

**BUGS**

None known.

**SEE ALSO**

`QueueWaitIdle`, `DestroyDevice`

**EXAMPLES**

```zig
_ = fb.DeviceWaitIdle(device);
fb.DestroyDevice(device);
```

## EndCommandBuffer

The command buffer's recording ended: it can be submitted.

**SYNOPSIS**

```zig
fn EndCommandBuffer(base: *FacetBase, buffer: *facet.CommandBuffer) facet.Result
```

**SINCE**

1.0. LVO -144.

**INPUTS**

- `buffer` - a command buffer recording.

**RESULT**

`success`; `error_out_of_host_memory` when memory ran out for a command
while it recorded; `error_feature_not_present` when a command asked for
more than the library draws, as CmdDraw does of more vertices than a draw
works. Either way the buffer cannot be submitted, and is recorded again
after a reset; `error_validation_failed` for a buffer not recording
(VUID-vkEndCommandBuffer-commandBuffer-00059;
`error_initialization_failed` until 1.134).

**BEHAVIOR**

The buffer is executable: QueueSubmit plays it, as often as it is submitted.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffer stays its pool's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`BeginCommandBuffer`, `QueueSubmit`

**EXAMPLES**

```zig
if (fb.EndCommandBuffer(commands) != .success) return error.NoRecording;
```

## EnumeratePhysicalDevices

The instance's physical devices.

**SYNOPSIS**

```zig
fn EnumeratePhysicalDevices(base: *FacetBase, instance: *facet.Instance, count: *u32, devices: ?[*]*facet.PhysicalDevice) facet.Result
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `instance` - the instance.
- `count` - with `devices`, how many it has room for; written with
  how many there are, or with how many it was given.
- `devices` - where they go; null to count them alone.

**RESULT**

`success`, or `incomplete` when `devices` was too short for them all.

**BEHAVIOR**

The machine's cores come first, drawing through the rasterizer. On a
machine with a GPU facet.library drives - the V3D of a Raspberry Pi 5 or
a Compute Module 5 - that follows, which draws with fixed forms of
fragment function alone (`shader.fixedFragment`). A program whose
fragment functions are all of those takes the last device listed, and
has the GPU where there is one and the cores where not.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

A physical device is the instance's, and goes with it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetPhysicalDeviceProperties`, `CreateDevice`

**EXAMPLES**

```zig
var count: u32 = 1;
var physical: [1]*facet.PhysicalDevice = undefined;
_ = fb.EnumeratePhysicalDevices(instance, &count, &physical);
if (count == 0) return error.NoDevice;
```

## FlushMappedMemoryRanges

What the host wrote through a mapping, in `ranges`, made the device's to read: nothing to do, every memory type being coherent.

**SYNOPSIS**

```zig
fn FlushMappedMemoryRanges(base: *FacetBase, device: *facet.Device, range_count: u32, ranges: [*]const facet.MappedMemoryRange) facet.Result
```

**SINCE**

1.123. LVO -528.

**INPUTS**

- `device` - the device the blocks were allocated from.
- `range_count`, `ranges` - the ranges, each of a block mapped now:
  `size` bytes from `offset`, which counts from the block's start, or
  to the end of the mapping for `WHOLE_SIZE`.

**RESULT**

`success`.

**BEHAVIOR**

Every memory type that can be mapped is `MEMORY_PROPERTY_HOST_COHERENT`
on either device, so a write through a mapping is the device's to read
once the submission that reads it is made, with nothing in between.
Vulkan has the call all the same, for a type that is not coherent, and
a program written for one calls it; it is lavapipe's and v3dv's, which
answer `success` and look at nothing (`lvp_FlushMappedMemoryRanges`,
lvp_device.c:2390-2396; `v3dv_FlushMappedMemoryRanges`,
v3dv_device.c:2724-2730). A range outside its block's mapping, or not
rounded to `PhysicalDeviceLimits.non_coherent_atom_size`, is the
program's mistake (VUID-VkMappedMemoryRange-size-00685,
VUID-VkMappedMemoryRange-offset-00687) and is not looked for either.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The ranges stay the caller's, and are not read.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`InvalidateMappedMemoryRanges`, `MapMemory`

**EXAMPLES**

```zig
const range = facet.MappedMemoryRange{ .memory = memory };
_ = fb.FlushMappedMemoryRanges(device, 1, @ptrCast(&range));
```

## FreeCommandBuffers

Command buffers given back to the pool they came from.

**SYNOPSIS**

```zig
fn FreeCommandBuffers(base: *FacetBase, device: *facet.Device, pool: *facet.CommandPool, count: u32, buffers: [*]const ?*facet.CommandBuffer) void
```

**SINCE**

1.0. LVO -136.

**INPUTS**

- `device` - the device.
- `pool` - the pool they were allocated from.
- `count` - how many.
- `buffers` - the buffers; a null among them is passed over.

**RESULT**

None.

**BEHAVIOR**

None of them may be pending. What they recorded goes with them.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffers are gone.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AllocateCommandBuffers`, `DestroyCommandPool`

**EXAMPLES**

```zig
fb.FreeCommandBuffers(device, pool.?, 1, &commands);
```

## FreeDescriptorSets

`count` descriptor sets given back to the pool they came from.

**SYNOPSIS**

```zig
fn FreeDescriptorSets(base: *FacetBase, device: *facet.Device, pool: *facet.DescriptorPool, count: u32, sets: [*]const ?*facet.DescriptorSet) facet.Result
```

**SINCE**

1.0. LVO -260.

**INPUTS**

- `device` - the device.
- `pool` - the pool they were allocated from.
- `count`, `sets` - the sets; a null among them is passed over.

**RESULT**

`success`.

**BEHAVIOR**

No command buffer still pending may have bound one of them.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The sets are gone, and the pool may give out as many again.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AllocateDescriptorSets`, `ResetDescriptorPool`

**EXAMPLES**

```zig
_ = fb.FreeDescriptorSets(device, pool.?, 1, @ptrCast(&set));
```

## FreeMemory

The block given back.

**SYNOPSIS**

```zig
fn FreeMemory(base: *FacetBase, device: *facet.Device, memory: ?*facet.DeviceMemory) void
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `device` - the device it was allocated from.
- `memory` - the block, or null, which does nothing.

**RESULT**

None.

**BEHAVIOR**

A mapping of it ends with it. Nothing bound into it may be in use by
work the queue has not finished: wait for its fence first.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: exec's memory list.
- Process: a Task will do.

**OWNERSHIP**

The block is gone. The buffers and images bound into it stay, and may
only be destroyed.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AllocateMemory`

**EXAMPLES**

```zig
fb.FreeMemory(device, memory);
```

## GetBufferMemoryRequirements

What the buffer needs of the memory it is bound into.

**SYNOPSIS**

```zig
fn GetBufferMemoryRequirements(base: *FacetBase, device: *facet.Device, buffer: *facet.Buffer, requirements: *facet.MemoryRequirements) void
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `device` - the device it was made on.
- `buffer` - the buffer.
- `requirements` - where they are written.

**RESULT**

None.

**BEHAVIOR**

Its size rounded up to 16 bytes, an offset aligned to 16, and any
memory type with memory behind it: not the lazily allocated one.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`requirements` is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`BindBufferMemory`, `AllocateMemory`

**EXAMPLES**

```zig
var needs: facet.MemoryRequirements = undefined;
fb.GetBufferMemoryRequirements(device, vertices, &needs);
```

## GetDeviceMemoryCommitment

How many bytes of a block the device has really put behind it.

**SYNOPSIS**

```zig
fn GetDeviceMemoryCommitment(base: *FacetBase, device: *facet.Device, memory: *facet.DeviceMemory, bytes: *u64) void
```

**SINCE**

1.36. LVO -512.

**INPUTS**

- `device` - the device the block was allocated on.
- `memory` - a block AllocateMemory gave.
- `bytes` - where the answer is written.

**BEHAVIOR**

A block of the lazily allocated type has nothing behind it at all, so
0 is its answer however much was asked for: the transient attachments
bound into it live in the device's tiles and never in memory. Every
other block is whole from the moment it is allocated, so its answer is
its `allocation_size`, as AllocateMemory was given it.

**RESULT**

None.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`bytes` is the caller's.

**NOTES**

Vulkan asks this of lazily allocated memory alone, and leaves the rest
undefined; here every block answers.

**BUGS**

None known.

**SEE ALSO**

`AllocateMemory`, `GetPhysicalDeviceMemoryProperties`, `CreateImage`

**EXAMPLES**

```zig
var bytes: u64 = 0;
fb.GetDeviceMemoryCommitment(device, block.?, &bytes);
// 0 for the lazily allocated type: nothing is behind it.
```

## GetDeviceQueue

A queue the device was made with.

**SYNOPSIS**

```zig
fn GetDeviceQueue(base: *FacetBase, device: *facet.Device, family: u32, index: u32, queue: *?*facet.Queue) void
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `device` - the device.
- `family` - the queue's family: 0.
- `index` - which of the family's queues: 0.
- `queue` - where the queue is written; null for one the device was
  not made with.

**RESULT**

None.

**BEHAVIOR**

The same queue each time it is asked for.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The queue is the device's, and goes with it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateDevice`, `QueueSubmit`

**EXAMPLES**

```zig
var queue: ?*facet.Queue = null;
fb.GetDeviceQueue(device, 0, 0, &queue);
```

## GetEventStatus

Whether an event is set, without waiting: `event_set` or `event_reset`.

**SYNOPSIS**

```zig
fn GetEventStatus(base: *FacetBase, device: *facet.Device, event: *facet.Event) facet.Result
```

**SINCE**

1.129. LVO -556.

**INPUTS**

- `device` - the device it was made on.
- `event` - the event.

**RESULT**

`event_set` for a set event, `event_reset` for one that is not;
`error_device_lost` once the device is lost, as v3dv answers
(`v3dv_GetEventStatus`, v3dv_event.c:451-459).

**BEHAVIOR**

Nothing changes: the event stays as it is. What a command buffer still
being played sets or resets may change it as soon as this returns.

**CONTEXT**

- Waits: no.
- Interrupts: yes: it only reads.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

Vulkan has no call that waits on the host for an event: a program
that has to asks this until it is set, or waits for a fence.

**BUGS**

None known.

**SEE ALSO**

`SetEvent`, `ResetEvent`, `CmdSetEvent`

**EXAMPLES**

```zig
const done = fb.GetEventStatus(device, uploaded.?) == .event_set;
```

## GetFenceStatus

Whether a fence is signalled, without waiting.

**SYNOPSIS**

```zig
fn GetFenceStatus(base: *FacetBase, device: *facet.Device, fence: *facet.Fence) facet.Result
```

**SINCE**

1.0. LVO -188.

**INPUTS**

- `device` - the device it was made on.
- `fence` - the fence.

**RESULT**

`success` for a signalled fence, `not_ready` for one not yet;
`error_device_lost` once the device is lost.

**BEHAVIOR**

Nothing changes: the fence stays as it is.

**CONTEXT**

- Waits: no.
- Interrupts: yes: it only reads.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`WaitForFences`

**EXAMPLES**

```zig
const ready = fb.GetFenceStatus(device, frame_done.?) == .success;
```

## GetImageMemoryRequirements

What the image needs of the memory it is bound into.

**SYNOPSIS**

```zig
fn GetImageMemoryRequirements(base: *FacetBase, device: *facet.Device, image: *facet.Image, requirements: *facet.MemoryRequirements) void
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `device` - the device it was made on.
- `image` - the image.
- `requirements` - where they are written.

**RESULT**

None.

**BEHAVIOR**

An offset aligned to a cache line, 64 bytes. A texture's size is its
levels in blocks, an 8888 texel at 8 bytes; rows' are their pitch, the
width rounded up to a cache line, times the height. A depth attachment
made IMAGE_USAGE_TRANSIENT_ATTACHMENT may be in any memory type, the
lazily allocated one too: a pass that neither loads nor stores it, nor
hands it on to a later part, touches nothing of its memory, and
CreateFramebuffer answers `error_feature_not_present` for one in the
lazily allocated type that a pass keeps. Every other image needs a type
with memory behind it, Vulkan letting the lazily allocated type be
offered to a transient image alone (since 1.134; before, facet offered
it to every depth attachment neither sampled nor read as an input
attachment).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`requirements` is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`BindImageMemory`, `AllocateMemory`

**EXAMPLES**

```zig
var needs: facet.MemoryRequirements = undefined;
fb.GetImageMemoryRequirements(device, picture, &needs);
```

## GetImageSparseMemoryRequirements

What binding an image sparsely asks of memory: nothing, no image being sparse.

**SYNOPSIS**

```zig
fn GetImageSparseMemoryRequirements(base: *FacetBase, device: *facet.Device, image: *facet.Image, count: *u32, requirements: ?[*]facet.SparseImageMemoryRequirements) void
```

**SINCE**

1.124. LVO -540.

**INPUTS**

- `device` - the device the image was made on.
- `image` - the image.
- `count` - set to 0.
- `requirements` - not written; may be null.

**RESULT**

None.

**BEHAVIOR**

An image is sparse only where it was made with
`IMAGE_CREATE_SPARSE_RESIDENCY`, which no device of this library takes,
its `sparse_residency_*` features being false: "If the image was not
created with VK_IMAGE_CREATE_SPARSE_RESIDENCY_BIT then
pSparseMemoryRequirementCount will be zero and pSparseMemoryRequirements
will not be written to" (the sparse resources chapter). That is v3dv's
answer (`v3dv_GetImageSparseMemoryRequirements`,
v3dv_device.c:3430-3438). Vulkan has the call carried all the same.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The image and `count` stay the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetImageMemoryRequirements`, `GetPhysicalDeviceSparseImageFormatProperties`

**EXAMPLES**

```zig
var count: u32 = 0;
fb.GetImageSparseMemoryRequirements(device, image, &count, null);
```

## GetImageSubresourceLayout

Where a level of an image lies in its memory, and how its rows do.

**SYNOPSIS**

```zig
fn GetImageSubresourceLayout(base: *FacetBase, device: *facet.Device, image: *facet.Image, subresource: *const facet.ImageSubresource, layout: *facet.SubresourceLayout) void
```

**SINCE**

1.0. LVO -108.

**INPUTS**

- `device` - the device it was made on.
- `image` - the image.
- `subresource` - which level and which layer: level 0 for an image in
  rows.
- `layout` - where its layout is written.

**RESULT**

None.

**BEHAVIOR**

For an image in rows - a linear image, and an attachment - the offset
is where the layer begins, 0 for the first, `row_pitch` the bytes from
one row to the next, `size` and `array_pitch` the pitch times the
height: with its memory mapped, the program reads and writes the
pixels there. Such an image has layers since 1.91, one after another;
a level or a layer it has not got answers all 0. For a texture it is
where the level starts and how
many bytes it takes, its rows not the program's to know (`row_pitch`
0). A depth attachment answers since 1.63, its rows being real and
its levels its own: the offset is where the level of the layer begins,
`row_pitch` that level's own pitch, `size` what the level takes and
`array_pitch` the whole pyramid one layer holds. One with nothing
behind it - a transient one, which lives in the tiles - answers all 0,
as does a level or a layer it has not got. On a device that lays out
what it samples itself, the V3D, a texture and a sampled depth answer
where its driver puts the level of the layer, and how many bytes that
takes, with `row_pitch` 0 (since 1.142): the rows are the TMU's, laid
out as Mesa's v3dv lays them (`v3d_setup_slices`, v3dv_image.c:112-282).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`layout` is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateImage`, `MapMemory`

**EXAMPLES**

```zig
var layout: facet.SubresourceLayout = undefined;
fb.GetImageSubresourceLayout(device, picture, &.{}, &layout);
const row = pixels + y * layout.row_pitch;
```

## GetPhysicalDeviceFeatures

What a physical device does, so that a program may ask before it is refused.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceFeatures(base: *FacetBase, physical: *facet.PhysicalDevice, features: *facet.PhysicalDeviceFeatures) void
```

**SINCE**

1.24. LVO -432.

**INPUTS**

- `physical` - a physical device EnumeratePhysicalDevices listed.
- `features` - where they are written.

**RESULT**

None.

**BEHAVIOR**

Vulkan's 55 members, in Vulkan's order and four bytes each, made from
what the device's driver said of itself as the instance was made. They
hold while the instance lasts.

Until 1.82 this handed out a structure of facet's own: 49 Zig `bool`
fields, one byte each, chosen so there was one wherever a create call
could refuse something. A program reading a `VkPhysicalDeviceFeatures`
out of that read 49 bytes of something else. Those 49 are the library's
own record now (`_instance.Capabilities`) and still decide what every
create call refuses; this call answers Vulkan's question instead, which
is a different question.

**Vulkan 1.0 requires exactly one of these 55**, `robust_buffer_access`,
of an implementation that does not advertise
`VK_KHR_portability_subset`; its "Feature Requirements" section ends
"All other features defined in the Specification are optional". So a
`FALSE` here is usually a real choice a program may work around, which
is the opposite of facet's old 49, where most of the fields gated
something Vulkan requires unconditionally and a false was a defect.

**But a `FALSE` is not free.** Vulkan's required-limits table gives most
limits two values, one for the feature being off and one for it on, and
the off value is *mandatory*: say `sampler_anisotropy` is false and
`max_sampler_anisotropy` must read 1, say `multi_viewport` is false and
`max_viewports` must read 1, say `shader_clip_distance` is false and
`max_clip_distances` must read 0. Each `of(...)` below therefore ties a
limit as well, and `_instance.limits` says which.

What a program may usefully branch on per device is in the features
that differ between the two - the cores have `image_cube_array`, and
so does a CM5's V3D since 1.234, as v3dv has it (v3dv_device.c:331) -
with the limits saying the rest of what differs, such as how many
sampled images a stage takes (`GetPhysicalDeviceProperties`).

**What is no longer asked here.** Six of facet's 49 were facet's own
idea with no Vulkan meaning - `own_fragment_functions`,
`sampling_format`, `compute_on_device`, `tessellation_on_device`,
`depth_prepass` and `discarding_fragment_forms` - and they described the
fixed forms, which are facet's own surface rather than Vulkan's. There
is no member for them, so a program that wants a fixed form asks for the
pipeline and is answered `error_feature_not_present` if the device has
not got it, which it was answered before as well. Where those belong is
the open question of docs/facet-vulkan10.md item 51.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`features` is the caller's.

**NOTES**

The devices are listed with the cores first, so a program that wants the
GPU looks for one whose features suit it rather than taking the first.

**BUGS**

None known.

**SEE ALSO**

`EnumeratePhysicalDevices`, `GetPhysicalDeviceProperties`, `CreateGraphicsPipelines`

**EXAMPLES**

```zig
var features: facet.PhysicalDeviceFeatures = undefined;
fb.GetPhysicalDeviceFeatures(physical, &features);
if (features.sampler_anisotropy == facet.TRUE) {
    // This device samples along the longer axis: maxSamplerAnisotropy.
}
```

## GetPhysicalDeviceFormatProperties

What the device does with a format, in each tiling and in a buffer.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceFormatProperties(base: *FacetBase, physical: *facet.PhysicalDevice, format: facet.Format, properties: *facet.FormatProperties) void
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `physical` - a physical device EnumeratePhysicalDevices listed.
- `format` - the format.
- `properties` - where its features are written: none for a format
  facet.library does not know.

**RESULT**

None.

**BEHAVIOR**

- B8G8R8A8_UNORM and R8G8B8A8_UNORM: colour attachments, blended, in
  either tiling; sampled, filtered, in optimal tiling; copied to and
  from; a vertex's value.
- R5G6B5_UNORM_PACK16: colour attachments, blended, in either tiling;
  sampled, filtered, in optimal tiling; copied.
- D16_UNORM: a depth attachment, in optimal tiling, and copied both
  ways; sampled and filtered as well on a device that samples a depth
  where its rows lie (`Capabilities.sampled_depth`), and not
  on one that does not, which refuses such an image at CreateImage
  (since 1.80).
- R32_SFLOAT to R32G32B32A32_SFLOAT: a vertex's value.
- R8_UNORM: sampled, filtered, written through as a storage image, in
  optimal tiling, and copied both ways. One byte a texel, read as
  (red, 0, 0, 1) (`Capabilities.small_texels`, since 1.48);
  never an attachment and never a buffer's.
- BC1, BC2, BC3, R16G16B16A16_SFLOAT, R32G32B32A32_SFLOAT,
  B10G11R11_UFLOAT and E5B9G9R9_UFLOAT: sampled, filtered, in optimal
  tiling, and copied into. A device that samples such a texel where it
  lies keeps it as it was copied in and is copied out of as well
  (`kept_compressed` since 1.44, `kept_floats` since 1.45, and
  TRANSFER_SRC here says which); one that does not keeps it as 8 bits a
  channel, floats cut to 0 to 1, taking B8G8R8A8's memory and holding
  no more than it.
- ETC2 and EAC - ETC2_R8G8B8, ETC2_R8G8B8A1, ETC2_R8G8B8A8, EAC_R11 and
  EAC_R11G11: sampled, filtered, in optimal tiling, and copied into.
  No sampler of this library reads such a block, so they are always
  unpacked to 8 bits a channel and never copied out of (since 1.46).
- B4G4R4A4_UNORM_PACK16 and A1R5G5B5_UNORM_PACK16: sampled, filtered,
  in optimal tiling, and copied into. No sampler of this library reads
  four channels in 16 bits either, so they are always unpacked to 8
  bits a channel as ETC2 is, and never copied out of (since 1.127).
- A8B8G8R8_SNORM_PACK32, _UINT_PACK32 and _SINT_PACK32: what
  R8G8B8A8_SNORM, _UINT and _SINT say, on either device, being the same
  bytes (since 1.127).
- Blits (since 1.126): BLIT_SRC, in optimal tiling, beside every colour
  format sampled there but those of whole numbers, a blit reading the
  texel as a sample does; BLIT_DST beside the three colour attachments
  in either tiling, and beside R8_UNORM. D16_UNORM says both, a depth
  going into an image of its own format. No blit carries a whole number
  or a stencil, and none reads an image in linear tiling.

Every answer that differs between two devices of one machine is read
off that device's `PhysicalDeviceFeatures` (since 1.80): what it keeps
as it was given it - a compressed image's blocks, a float one's floats,
a texture's own channels, its whole numbers - and whether it samples a
depth where its rows lie. A format the device keeps none of says nothing
of an image here, only of a buffer where it has one, which is the same
answer CreateImage gives. Before that the reply depended on the format
alone but for one bool, and said a sampled D16_UNORM on every device.

An image to be sampled may have sides of any size (since 1.42). One of
B8G8R8A8 or R8G8B8A8 may keep its texel in the 32 bits of its word
rather than spread over 64 (IMAGE_CREATE_PACKED_TEXELS, since 1.48);
the format's features are the same either way.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`properties` is the caller's.

**NOTES**

A colour attachment is not sampled as well: the two lie differently in
memory (CreateImage).

**BUGS**

None known.

**SEE ALSO**

`CreateImage`, `GetPhysicalDeviceFeatures`

**EXAMPLES**

```zig
var properties: facet.FormatProperties = undefined;
fb.GetPhysicalDeviceFormatProperties(physical, .r5g6b5_unorm_pack16, &properties);
const can_sample = properties.optimal_tiling_features & facet.FORMAT_FEATURE_SAMPLED_IMAGE != 0;
```

## GetPhysicalDeviceImageFormatProperties

The largest image of a format, type, tiling and usage, or `error_format_not_supported` where there is no such image at all.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceImageFormatProperties(base: *FacetBase, physical: *facet.PhysicalDevice, format: facet.Format, image_type: facet.ImageType, tiling: facet.ImageTiling, usage: u32, flags: u32, properties: *facet.ImageFormatProperties) facet.Result
```

**SINCE**

1.36. LVO -504.

**INPUTS**

- `physical` - a physical device EnumeratePhysicalDevices listed.
- `format` - the format the image would be made with.
- `image_type` - `1d`, `2d` or `3d`; a `1d` image is a texture of
  one row, and asks for height and depth 1 (since 1.86).
- `tiling` - `optimal` or `linear`.
- `usage` - the IMAGE_USAGE_* bits it would be made with.
- `flags` - the IMAGE_CREATE_* flags, CUBE_COMPATIBLE among them, and
  since 1.131 MUTABLE_FORMAT, refused where CreateImage refuses it.
- `properties` - where the answer is written; zeroed where there is
  no such image.

**RESULT**

`success`, or `error_format_not_supported` where CreateImage would
refuse every image of that shape, whatever its extent - but for two
kinds of shape. TRANSIENT_ATTACHMENT alone, with no other usage, is
answered as the transfers alone are: no more strictly than
TRANSIENT beside a colour attachment, as Vulkan has a usage within
another be answered ("Additional Image Capabilities"), and the same
where that one is `success`, while on the cores a float or a BC
format, which is no colour attachment, is `success` too. CreateImage
refuses every such image (VUID-VkImageCreateInfo-usage-00966; since
1.135). And a 3D image neither sampled nor written through, or a
colour or input attachment written through as a storage image, is
declined, the question being asked at 256 slices, while CreateImage
makes many such images a slice deep (docs/facet-vulkan10.md item 94).

**BEHAVIOR**

The question is asked of the same rules CreateImage keeps: the image
of the largest extent is laid out by the very code CreateImage lays
an image out with, so an extent inside what is answered here is made
and one outside it is refused, the shapes RESULT names apart.

What is answered, from the device's own limits
(GetPhysicalDeviceProperties) and from what CreateImage takes of
them:
- `max_extent`: `max_image_dimension_2d` square for a 2D image -
  8192 on this machine's devices - `max_image_dimension_3d` cubed for
  a 3D one, 256, and 1 deep for every other.
- `max_mip_levels`: the levels of `max_extent`, as many as halving
  its longest side gives, where the shape takes levels - a sampled
  image, one written through, a depth attachment since 1.63, a 3D
  image whose slices have levels of their own, and since 1.119 a
  colour attachment and any other optimal image kept in rows, which is
  Vulkan's rule for an optimal image ("the number of levels in the
  complete mipmap chain") - and 1 where it does not: a linear image, as
  Vulkan lets it. On the V3D an image kept in rows answered 1 until
  1.210, when an optimal one of more than one level came to lie in the
  V3D's own layout (`Ops.texture_memory`).
- `max_array_layers`: `max_image_array_layers`, 256, where the shape
  takes layers - an image a function reads or writes, a sampled or
  read-back depth attachment among them - and 1 for every other
  shape, a 3D image's layers being its depth.
- `sample_counts`: 1, and 4 as well where CreateImage takes an image
  of four samples a pixel of the extent and the layers above at one
  level (since 1.98): a 2D image in optimal tiling, not cube
  compatible, of a format that is an attachment, drawn into, read as
  an input attachment, copied or, since 1.110, sampled - and since
  1.119 sampled and drawn into at once, as one sample is - on a device
  that draws four samples (`_image.shapeFor`). Where 4 is said, every
  such image inside these bounds is made.
- `max_resource_size`: the bytes an image of all of the above takes,
  every level of every layer of it (since 1.66), which is what
  GetImageMemoryRequirements answers for such an image. It may be
  more memory than any heap holds: AllocateMemory is what finds that
  out.

An image to be sampled may have sides of any size (since 1.42); its
levels are as many as halving the longer side gives, which
`max_mip_levels` says.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`properties` is the caller's.

**NOTES**

Until 1.119 a format could be sampled and drawn into without one image
being both, so a program asked about the usages one at a time. Since
then the cores keep such an image in rows and sample it where they
lie, as llvmpipe and v3dv both make one, and since 1.210 the V3D keeps
it in its own layout, its frames storing into the level its TMU reads
(docs/facet-vulkan10.md item 48's V3D half). Sampled and read as an
input attachment at once it still answers `error_format_not_supported`
there, reading no input attachment (item 56).

Until 1.66 `max_resource_size` was the largest heap's bytes, which is
a fact about the memory and not about the image, and the levels and
the layers were worked out from the kind of image rather than asked
of CreateImage - so a depth attachment answered one level where 1.63
had given it as many as a colour one has, a sampled depth attachment
answered one layer where 1.58 had given it 256, and a 3D image
answered one level where its slices have their own.

**BUGS**

None known.

**SEE ALSO**

`CreateImage`, `GetPhysicalDeviceFormatProperties`, `GetPhysicalDeviceProperties`

**EXAMPLES**

```zig
var properties: facet.ImageFormatProperties = undefined;
const answer = fb.GetPhysicalDeviceImageFormatProperties(physical, .b8g8r8a8_unorm, .@"2d", .optimal, facet.IMAGE_USAGE_SAMPLED, 0, &properties);
if (answer == .success) {
    // 8192 x 8192, 14 levels, 256 layers.
    const side = properties.max_extent.width;
    _ = side;
}
```

## GetPhysicalDeviceMemoryProperties

The physical device's memory types and heaps.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceMemoryProperties(base: *FacetBase, physical: *facet.PhysicalDevice, properties: *facet.PhysicalDeviceMemoryProperties) void
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `physical` - a physical device EnumeratePhysicalDevices listed.
- `properties` - where they are written.

**RESULT**

None.

**BEHAVIOR**

The heaps are made from exec's memory regions as the instance was
made, in the order exec prefers them: each set of MEMF_INTERNAL,
MEMF_EXTERNAL and MEMF_DMA that a region has is a heap, as large as
its regions together, its attributes in `MemoryHeap.attributes`, with
a memory type of its own in the same place. Every one of those types
is DEVICE_LOCAL, HOST_VISIBLE and HOST_COHERENT - the device is the
processor - and HOST_CACHED where its regions are behind the data
cache (MEMF_EXTERNAL), MEMORY_PROPERTY_DMA where a DMA engine reaches
them (MEMF_DMA). The last type is DEVICE_LOCAL and LAZILY_ALLOCATED:
memory with nothing behind it, for an attachment that lives only in
the tiles, such as a depth a render pass clears and does not store.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`properties` is the caller's.

**NOTES**

On a RISC-V 64 machine the RAM below 4 GiB is MEMF_DMA and the RAM
above it not, so RAM past 4 GiB is a heap of its own. An ESP32's
internal SRAM and its PSRAM are two heaps.

**BUGS**

None known.

**SEE ALSO**

`AllocateMemory`, `GetPhysicalDeviceProperties`

**EXAMPLES**

```zig
fn typeFor(memory: *const facet.PhysicalDeviceMemoryProperties, bits: u32, wanted: u32) ?u32 {
    for (memory.memory_types[0..memory.memory_type_count], 0..) |kind, index| {
        if (bits >> @intCast(index) & 1 != 0 and kind.property_flags & wanted == wanted) return @intCast(index);
    }
    return null;
}
```

## GetPhysicalDeviceProperties

What a physical device is, and the most it does.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceProperties(base: *FacetBase, physical: *facet.PhysicalDevice, properties: *facet.PhysicalDeviceProperties) void
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `physical` - a physical device EnumeratePhysicalDevices listed.
- `properties` - where they are written.

**RESULT**

None.

**BEHAVIOR**

The device is of type `cpu`, with no vendor or device ID; its name
says how many cores it shares a frame's tiles between, and so do its
limits (`cores`, with `tile_size`). `api_version` is the interface it
has, `driver_version` the library's own version and revision.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`properties` is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`EnumeratePhysicalDevices`, `GetPhysicalDeviceMemoryProperties`

**EXAMPLES**

```zig
var properties: facet.PhysicalDeviceProperties = undefined;
fb.GetPhysicalDeviceProperties(physical, &properties);
```

## GetPhysicalDeviceQueueFamilyProperties

The physical device's queue families.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceQueueFamilyProperties(base: *FacetBase, physical: *facet.PhysicalDevice, count: *u32, properties: ?[*]facet.QueueFamilyProperties) void
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `physical` - a physical device EnumeratePhysicalDevices listed.
- `count` - with `properties`, how many it has room for; written with
  how many there are, or with how many it was given.
- `properties` - where they go; null to count them alone.

**RESULT**

None.

**BEHAVIOR**

There is one family, 0: QUEUE_GRAPHICS, QUEUE_COMPUTE and QUEUE_TRANSFER, with one
queue. Its queue plays command buffers on a task of its own and
shares each frame's tiles between the cores.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`properties` is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateDevice`, `GetDeviceQueue`

**EXAMPLES**

```zig
var count: u32 = 1;
var family: [1]facet.QueueFamilyProperties = undefined;
fb.GetPhysicalDeviceQueueFamilyProperties(physical, &count, &family);
```

## GetPhysicalDeviceSparseImageFormatProperties

The blocks a sparse image of a format, type, sample count, usage and tiling would be bound in: none, no device having a sparse image.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceSparseImageFormatProperties(base: *FacetBase, physical: *facet.PhysicalDevice, format: facet.Format, image_type: facet.ImageType, samples: u32, usage: u32, tiling: facet.ImageTiling, count: *u32, properties: ?[*]facet.SparseImageFormatProperties) void
```

**SINCE**

1.124. LVO -536.

**INPUTS**

- `physical` - the device.
- `format`, `image_type`, `samples`, `usage`, `tiling` - the image, as
  CreateImage would be given it with `IMAGE_CREATE_SPARSE_RESIDENCY`.
- `count` - set to 0.
- `properties` - not written; may be null.

**RESULT**

None.

**BEHAVIOR**

No device of this library binds memory sparsely: `sparse_binding` and
the eight `sparse_residency_*` features are false. So no format has a
sparse image, and the count is 0 whatever is asked about: "If
VK_IMAGE_CREATE_SPARSE_RESIDENCY_BIT is not supported for the given
arguments, pPropertyCount will be zero upon return, and no data will be
written to pProperties" (the sparse resources chapter). That is v3dv's
answer (`v3dv_GetPhysicalDeviceSparseImageFormatProperties`,
v3dv_formats.c:818-829). Vulkan has the call carried all the same.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`count` stays the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetImageSparseMemoryRequirements`, `GetPhysicalDeviceFeatures`

**EXAMPLES**

```zig
var count: u32 = 0;
fb.GetPhysicalDeviceSparseImageFormatProperties(physical, .r8g8b8a8_unorm, .@"2d", 1, facet.IMAGE_USAGE_SAMPLED, .optimal, &count, null);
```

## GetPhysicalDeviceSurfaceCapabilities

What a swapchain on the surface can be, into `capabilities`.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceSurfaceCapabilities(base: *FacetBase, physical: *facet.PhysicalDevice, surface: *facet.Surface, capabilities: *facet.SurfaceCapabilities) facet.Result
```

**SINCE**

1.0. LVO -332.

**INPUTS**

- `physical` - the physical device.
- `surface` - the surface.
- `capabilities` - filled in.

**RESULT**

`success`; `error_surface_lost`, and nothing written, when the window
the surface is over has closed.

**BEHAVIOR**

A swapchain on a screen is the screen's size, which is its display's,
and has from one image to as many pictures as the display's memory
holds, four at most. One on a window is the size inside the window's
border now, and has from one image to four. Its images are drawn into,
copied out of and copied into (`supported_usage_flags`, since 1.43),
and shown as they are drawn: no transform, no alpha.

**CONTEXT**

- Waits: on a window's surface, for the screens' semaphore.
- Interrupts: no.
- Locks: on a window's surface, no layer's lock may be held.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

The display's memory is shared with every other screen open, each of
which takes a picture of it: max_image_count is the most there could be,
and CreateSwapchain says whether there is room now.

**BUGS**

None known.

**SEE ALSO**

`CreateSwapchain`

**EXAMPLES**

```zig
var capabilities: facet.SurfaceCapabilities = undefined;
_ = fb.GetPhysicalDeviceSurfaceCapabilities(physical, surface.?, &capabilities);
const extent = capabilities.current_extent;
```

## GetPhysicalDeviceSurfaceFormats

The formats a swapchain on the surface can have into `formats`, at most `count.*` of them, and how many there are into `count`; null for `formats` counts alone.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceSurfaceFormats(base: *FacetBase, physical: *facet.PhysicalDevice, surface: *facet.Surface, count: *u32, formats: ?[*]facet.SurfaceFormat) facet.Result
```

**SINCE**

1.0. LVO -336.

**INPUTS**

- `physical` - the physical device.
- `surface` - the surface.
- `count` - how many `formats` has room for; how many were written.
- `formats` - where they go, or null.

**RESULT**

`success`, or `incomplete` when `formats` was too short for them all;
`error_surface_lost`, and none, when the window the surface is over has
closed.

**BEHAVIOR**

A surface has one format, its display's: `b8g8r8a8_unorm`,
`r8g8b8a8_unorm` or `r5g6b5_unorm_pack16`, in sRGB. A display of
another - 24 bits, 1555, a palette's - has none. In 565 what is drawn
is drawn and blended in 8 bits a channel, as in the 32-bit formats,
and dithered into the display's pixels as it is stored
(CmdBeginRenderPass).

**CONTEXT**

- Waits: on a window's surface, for the screens' semaphore.
- Interrupts: no.
- Locks: on a window's surface, no layer's lock may be held.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreateSwapchain`

**EXAMPLES**

```zig
var count: u32 = 1;
var format: facet.SurfaceFormat = undefined;
_ = fb.GetPhysicalDeviceSurfaceFormats(physical, surface.?, &count, @ptrCast(&format));
if (count == 0) return error.NotThirtyTwoBits;
```

## GetPhysicalDeviceSurfacePresentModes

The present modes of the surface into `modes`, at most `count.*` of them, and how many there are into `count`; null for `modes` counts alone.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceSurfacePresentModes(base: *FacetBase, physical: *facet.PhysicalDevice, surface: *facet.Surface, count: *u32, modes: ?[*]facet.PresentMode) facet.Result
```

**SINCE**

1.0. LVO -340.

**INPUTS**

- `physical` - the physical device.
- `surface` - the surface.
- `count` - how many `modes` has room for; how many were written.
- `modes` - where they go, or null.

**RESULT**

`success`, or `incomplete` when `modes` was too short.

**BEHAVIOR**

Every surface has `fifo`, and only that: each image presented is shown
from the display's next frame on, in the order they were presented, and
none is left out. A program drawing faster than the display shows is
held to its rate.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`QueuePresent`

**EXAMPLES**

```zig
var count: u32 = 1;
var mode: facet.PresentMode = undefined;
_ = fb.GetPhysicalDeviceSurfacePresentModes(physical, surface.?, &count, @ptrCast(&mode));
```

## GetPhysicalDeviceSurfaceSupport

Whether queue family `family` can present to the surface, into `supported`.

**SYNOPSIS**

```zig
fn GetPhysicalDeviceSurfaceSupport(base: *FacetBase, physical: *facet.PhysicalDevice, family: u32, surface: *facet.Surface, supported: *bool) facet.Result
```

**SINCE**

1.0. LVO -328.

**INPUTS**

- `physical` - the physical device.
- `family` - a queue family of it.
- `surface` - the surface.
- `supported` - true where the family's queues can present to it.

**RESULT**

`success`; `error_surface_lost`, and not supported, when the window the
surface is over has closed.

**BEHAVIOR**

The one queue family can present to a surface whose pixels
facet.library draws in: 32 bits, in either order of red and blue, or
565.

**CONTEXT**

- Waits: on a window's surface, for the screens' semaphore.
- Interrupts: no.
- Locks: on a window's surface, no layer's lock may be held.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetPhysicalDeviceSurfaceFormats`, `QueuePresent`

**EXAMPLES**

```zig
var supported = false;
_ = fb.GetPhysicalDeviceSurfaceSupport(physical, 0, surface.?, &supported);
if (!supported) return error.CannotShow;
```

## GetPipelineCacheData

What a pipeline cache holds, as bytes to keep and give to another CreatePipelineCache: Vulkan's header of 32 bytes, and nothing after it.

**SYNOPSIS**

```zig
fn GetPipelineCacheData(base: *FacetBase, device: *facet.Device, cache: *facet.PipelineCache, size: *usize, data: ?*anyopaque) facet.Result
```

**SINCE**

1.130. LVO -588.

**INPUTS**

- `device` - the device it was made on.
- `cache` - the cache.
- `size` - the bytes there is room for at `data`; set to the bytes
  written, or with `data` null to the bytes there are.
- `data` - where they are written, or null.

**RESULT**

`success`; `incomplete` where there is no room for the header, and
then nothing is written and `size` is 0.

**BEHAVIOR**

The header is `PipelineCacheHeaderVersionOne`, its numbers least
significant byte first as Vulkan has them whatever the machine: its
size, version one, and the device's `vendor_id`, `device_id` and
`pipeline_cache_uuid` (PhysicalDeviceProperties), as lavapipe writes
its own (`lvp_GetPipelineCacheData`, lvp_pipeline_cache.c:70-94). No
pipeline follows it, the cache holding none.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The bytes are the caller's.

**NOTES**

The UUID moves with the library's revision (`_driver.cacheUuid`), so
data kept from another build of it is told apart.

**BUGS**

None known.

**SEE ALSO**

`CreatePipelineCache`, `GetPhysicalDeviceProperties`

**EXAMPLES**

```zig
var size: usize = 0;
_ = fb.GetPipelineCacheData(device, cache.?, &size, null);
```

## GetQueryPoolResults

What `count` queries from `first` counted, written into `data`.

**SYNOPSIS**

```zig
fn GetQueryPoolResults(base: *FacetBase, device: *facet.Device, pool: *facet.QueryPool, first: u32, count: u32, size: usize, data: *anyopaque, stride: u64, flags: u32) facet.Result
```

**SINCE**

1.29. LVO -464.

**INPUTS**

- `device` - the device the pool was made on.
- `pool` - the pool.
- `first`, `count` - the queries read; those past the pool's last are
  left out.
- `size`, `data` - the bytes written into, and how many there are.
- `stride` - the bytes from one query's values to the next.
- `flags` - `QUERY_RESULT_64` for values of 8 bytes rather than 4,
  `QUERY_RESULT_WAIT` to wait for the work rather than answer
  `not_ready`, `QUERY_RESULT_WITH_AVAILABILITY` for a value after each
  query's saying whether it is available, `QUERY_RESULT_PARTIAL` to
  write what a query not available has counted so far.

**RESULT**

`success` where every query read was available; `not_ready` where one
was not, the others written all the same; `error_device_lost`;
`error_validation_failed` where `size` is too small for what was asked
for, nothing written past what fitted
(VUID-vkGetQueryPoolResults-dataSize-00817; `error_out_of_host_memory`
until 1.134).

**BEHAVIOR**

A statistics query writes one value for each statistic it counts, in the
order of their bits; the other kinds write one. Without
`QUERY_RESULT_64` a value is 4 bytes and one that will not fit is held
at 0xFFFFFFFF, which Vulkan allows, "the value may either wrap or
saturate" (17.2). With it a value is 8 bytes and whole: a query counts
in 64 bits, as llvmpipe's do (since 1.122; a count was held at
0xFFFFFFFF in 8 bytes as well before).

`QUERY_RESULT_WAIT` waits for the device's queue to go idle, which is
when everything recorded before has been played and every value is
written. Without it the answer is what is there: a query is available
once the command that ended it was played, and the pixels a pass shaded
are counted as its tiles are drawn, at the end of the pass - so a
program that reads values without waiting for the fence of the
submission that counted them may read a sum still being added to.

**CONTEXT**

- Waits: with `QUERY_RESULT_WAIT`, for the queue.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`data` is the caller's.

**NOTES**

`CmdCopyQueryPoolResults` writes the same values into a buffer as part
of a command buffer, which wants no wait at all.

**BUGS**

None known.

**SEE ALSO**

`CreateQueryPool`, `CmdEndQuery`, `CmdCopyQueryPoolResults`

**EXAMPLES**

```zig
var samples: u64 = 0;
_ = fb.GetQueryPoolResults(device, counted, 0, 1, @sizeOf(u64), &samples, @sizeOf(u64), facet.QUERY_RESULT_64 | facet.QUERY_RESULT_WAIT);
```

## GetRenderAreaGranularity

The granularity of a render area on this device: the tile it draws in.

**SYNOPSIS**

```zig
fn GetRenderAreaGranularity(base: *FacetBase, device: *facet.Device, pass: *facet.RenderPass, granularity: *facet.Extent2D) void
```

**SINCE**

1.36. LVO -508.

**INPUTS**

- `device` - the device the pass is drawn on.
- `pass` - a render pass. Every pass of a device has the same answer.
- `granularity` - where the width and the height are written.

**RESULT**

None.

**BEHAVIOR**

A render area whose offset is a multiple of this and whose extent is
too - or which reaches the framebuffer's edge - costs nothing that a
whole-framebuffer area would not: the device draws in tiles of this
size, and a tile the area touches at all is drawn. An area inside one
tile is as dear as that whole tile.

It is the device's tile, `PhysicalDeviceLimits.tile_size` square: the
cores' rasterizer and the V3D both draw a frame tile by tile. The
render pass makes no difference to it, and is asked for because
Vulkan asks for it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

`granularity` is the caller's.

**NOTES**

What a render area narrower than the framebuffer does save is the
pixels drawn, and the tiles it does not touch at all.

**BUGS**

None known.

**SEE ALSO**

`CmdBeginRenderPass`, `GetPhysicalDeviceProperties`

**EXAMPLES**

```zig
var granularity: facet.Extent2D = undefined;
fb.GetRenderAreaGranularity(device, pass.?, &granularity);
// The area rounded out to whole tiles.
const left = x / granularity.width * granularity.width;
_ = left;
```

## GetSwapchainImages

The swapchain's images into `images`, at most `count.*` of them, and how many there are into `count`; null for `images` counts alone.

**SYNOPSIS**

```zig
fn GetSwapchainImages(base: *FacetBase, device: *facet.Device, swapchain: *facet.Swapchain, count: *u32, images: ?[*]*facet.Image) facet.Result
```

**SINCE**

1.0. LVO -352.

**INPUTS**

- `device` - the device it was made with.
- `swapchain` - the swapchain.
- `count` - how many `images` has room for; how many were written.
- `images` - where they go, or null.

**RESULT**

`success`, or `incomplete` when `images` was too short for them all.

**BEHAVIOR**

The images in the order AcquireNextImage and QueuePresent number them.
Views and framebuffers are made of them as of any colour attachment.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The images are the swapchain's, and go with it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AcquireNextImage`, `CreateImageView`

**EXAMPLES**

```zig
var count: u32 = 4;
var images: [4]*facet.Image = undefined;
_ = fb.GetSwapchainImages(device, swapchain.?, &count, &images);
```

## InvalidateMappedMemoryRanges

What the device wrote, in `ranges`, made the host's to read through its mapping: nothing to do, every memory type being coherent.

**SYNOPSIS**

```zig
fn InvalidateMappedMemoryRanges(base: *FacetBase, device: *facet.Device, range_count: u32, ranges: [*]const facet.MappedMemoryRange) facet.Result
```

**SINCE**

1.123. LVO -532.

**INPUTS**

- `device` - the device the blocks were allocated from.
- `range_count`, `ranges` - the ranges, each of a block mapped now:
  `size` bytes from `offset`, which counts from the block's start, or
  to the end of the mapping for `WHOLE_SIZE`.

**RESULT**

`success`.

**BEHAVIOR**

Every memory type that can be mapped is `MEMORY_PROPERTY_HOST_COHERENT`
on either device, so what the device wrote is the host's to read
through a mapping once the submission that wrote it is done - its fence
signalled, or `QueueWaitIdle` back - with nothing in between. Vulkan has
the call all the same, for a type that is not coherent, and a program
written for one calls it; it is lavapipe's and v3dv's, which answer
`success` and look at nothing (`lvp_InvalidateMappedMemoryRanges`,
lvp_device.c:2398-2404; `v3dv_InvalidateMappedMemoryRanges`,
v3dv_device.c:2732-2738). A range outside its block's mapping, or not
rounded to `PhysicalDeviceLimits.non_coherent_atom_size`, is the
program's mistake (VUID-VkMappedMemoryRange-size-00685,
VUID-VkMappedMemoryRange-offset-00687) and is not looked for either.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The ranges stay the caller's, and are not read.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`FlushMappedMemoryRanges`, `MapMemory`

**EXAMPLES**

```zig
const range = facet.MappedMemoryRange{ .memory = memory };
_ = fb.InvalidateMappedMemoryRanges(device, 1, @ptrCast(&range));
```

## MapMemory

The address of a block's memory, from an offset on.

**SYNOPSIS**

```zig
fn MapMemory(base: *FacetBase, device: *facet.Device, memory: *facet.DeviceMemory, offset: u64, size: u64, flags: u32, data: *?*anyopaque) facet.Result
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `device` - the device it was allocated from.
- `memory` - the block.
- `offset` - where in it the mapping starts.
- `size` - how many bytes, or WHOLE_SIZE for all of it from `offset`.
- `flags` - 0.
- `data` - where the address of the byte at `offset` is written;
  null when it fails.

**RESULT**

`success`; `error_validation_failed` for lazily allocated memory, the
one type that is not MEMORY_PROPERTY_HOST_VISIBLE, for a block mapped
already, and for a range of nothing or past the block's end
(VUID-vkMapMemory-memory-00682, -memory-00678, -offset-00679,
-size-00680, -size-00681; `error_memory_map_failed` until 1.134). A
mapping is never refused for want of addresses, which is what Vulkan's
`error_memory_map_failed` is: the address handed out is the block's own.

**BEHAVIOR**

Mapping is handing out the address: the memory is the machine's RAM,
and what the program writes there the queue sees, and the other way
round, with nothing flushed (MEMORY_PROPERTY_HOST_COHERENT). The
address is aligned as the block is, to a cache line, plus `offset`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The address is good until UnmapMemory or FreeMemory.

**NOTES**

What the queue is reading or writing still has to be waited for, with
a fence: the mapping is coherent, not synchronized.

**BUGS**

None known.

**SEE ALSO**

`UnmapMemory`, `AllocateMemory`

**EXAMPLES**

```zig
var data: ?*anyopaque = null;
if (fb.MapMemory(device, memory, 0, facet.WHOLE_SIZE, 0, &data) != .success) return error.NoMap;
const vertices: [*]Vertex = @ptrCast(@alignCast(data.?));
```

## MergePipelineCaches

What `sources` hold put into `destination`: nothing, none holding any.

**SYNOPSIS**

```zig
fn MergePipelineCaches(base: *FacetBase, device: *facet.Device, destination: *facet.PipelineCache, count: u32, sources: [*]const *facet.PipelineCache) facet.Result
```

**SINCE**

1.130. LVO -592.

**INPUTS**

- `device` - the device they were made on.
- `destination` - the cache put into, not among the sources.
- `count`, `sources` - the caches put into it.

**RESULT**

`success`.

**BEHAVIOR**

A cache holds nothing, so nothing is put anywhere, as lavapipe has it
(`lvp_MergePipelineCaches`, lvp_pipeline_cache.c:96-103).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The caches stay the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`CreatePipelineCache`, `GetPipelineCacheData`

**EXAMPLES**

```zig
_ = fb.MergePipelineCaches(device, kept.?, 1, @ptrCast(&worker));
```

## QueueBindSparse

Memory bound to sparse buffers and images, in batches, by the queue: refused, no queue family binding sparse memory.

**SYNOPSIS**

```zig
fn QueueBindSparse(base: *FacetBase, queue: *facet.Queue, count: u32, binds: ?[*]const facet.BindSparseInfo, fence: ?*facet.Fence) facet.Result
```

**SINCE**

1.124. LVO -544.

**INPUTS**

- `queue` - the queue.
- `count`, `binds` - the batches: for each, the semaphores it waits
  for, the ranges and blocks it binds and the semaphores it signals.
- `fence` - would be signalled when they are bound; may be null.

**RESULT**

`error_validation_failed`, and nothing bound, waited for or signalled.
It was `error_feature_not_present` until 1.133.

**BEHAVIOR**

Vulkan has the queue be of a family with `QUEUE_SPARSE_BINDING`
(VUID-vkQueueBindSparse-queuetype), and no family of either device has
it, `sparse_binding` being false; so no call a program may make reaches
here, and one that does breaks that rule, which is what
`error_validation_failed` says. v3dv answers `VK_ERROR_FEATURE_NOT_PRESENT`
(`v3dv_QueueBindSparse`, v3dv_queue.c:1172-1178), a code Vulkan does
not list for the call; the call's own, a lost device and no memory, are
for calls a program may make. Vulkan has the call carried all the same.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The batches and the fence stay the caller's, and are not read.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`QueueSubmit`, `GetPhysicalDeviceQueueFamilyProperties`

**EXAMPLES**

```zig
const refused = fb.QueueBindSparse(queue, 0, null, null);
```

## QueuePresent

Images handed to the queue to be shown, once the semaphores are signalled.

**SYNOPSIS**

```zig
fn QueuePresent(base: *FacetBase, queue: *facet.Queue, info: *const facet.PresentInfo) facet.Result
```

**SINCE**

1.0. LVO -360.

**INPUTS**

- `queue` - the queue that shows them: the device's.
- `info` - the semaphores waited for, and an image of each swapchain,
  acquired, with a place for what came of each where `results` is not
  null.

**RESULT**

`success`; `error_out_of_date` when a swapchain's surface has changed,
or an image was not one the program held - that image is not shown;
`error_surface_lost` when the window a surface is over has closed;
`error_device_lost` once the device is lost, the image given back unshown;
`error_out_of_host_memory`. The worst of them, and each in `results`.

**BEHAVIOR**

The images go on the queue after the work submitted before: when the
queue's task comes to them it waits for the semaphores, then shows each,
returning when the display has taken it up at the start of a frame. The
image shown before it then comes free for AcquireNextImage. The call
itself returns at once. A window closed by then - its program ended, and
its windows closed with it - is not drawn into: the image comes free
unshown, and the next AcquireNextImage answers `error_surface_lost`. So
does an image on the queue when the device is lost: what it holds may not
be finished, and the display keeps what it shows.

**CONTEXT**

- Waits: on a window's surface, for the screens' semaphore.
- Interrupts: no.
- Locks: on a window's surface, no layer's lock may be held.
- Process: a Task will do.

**OWNERSHIP**

The images are the swapchain's again: the program has them no more.

**NOTES**

The queue's task waits for the display while it shows an image: work
submitted after the present waits behind it.

**BUGS**

None known.

**SEE ALSO**

`AcquireNextImage`, `QueueSubmit`

**EXAMPLES**

```zig
const shown = fb.QueuePresent(queue.?, &.{
    .wait_semaphore_count = 1,
    .wait_semaphores = @ptrCast(&rendered),
    .swapchains = @ptrCast(&swapchain),
    .image_indices = @ptrCast(&index),
});
```

## QueueSubmit

Batches of work for the queue, played in order by its task.

**SYNOPSIS**

```zig
fn QueueSubmit(base: *FacetBase, queue: *facet.Queue, count: u32, submits: ?[*]const facet.SubmitInfo, fence: ?*facet.Fence) facet.Result
```

**SINCE**

1.0. LVO -164.

**INPUTS**

- `queue` - the queue.
- `count`, `submits` - the batches: for each, the semaphores it waits
  for, the command buffers it plays and the semaphores it signals.
- `fence` - signalled when all of them are done; may be null. With no
  batches, signalled when all submitted before is done.

**RESULT**

`success`; `error_out_of_host_memory`, and nothing submitted;
`error_device_lost`, and nothing submitted, once the device is lost.

**BEHAVIOR**

The queue's task takes the batches in the order they were submitted,
after everything submitted before: for each it waits until each of its
semaphores is signalled, and takes the signal; plays its command
buffers, one after the other, each command finished before the next
starts; then signals its semaphores, and with the last batch the fence.
A command buffer not executable - not ended, or spent by a one-time
submission - is passed over.

The call returns at once: the work is the task's. If the device is lost
while a batch is on the queue, nothing more of it is played, and its
semaphores and fence are signalled all the same.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the queue's list, for a moment.
- Process: a Task will do.

**OWNERSHIP**

The arrays are copied as the call is made. The command buffers, and
everything their commands name, have to last until the work is done:
until the fence is signalled.

**NOTES**

A command buffer recorded with ONE_TIME_SUBMIT is spent once played;
any other may be submitted again once its work is done, or while it is
pending if it was recorded with SIMULTANEOUS_USE.

**BUGS**

None known.

**SEE ALSO**

`WaitForFences`, `QueueWaitIdle`, `CreateSemaphore`

**EXAMPLES**

```zig
const submit = facet.SubmitInfo{ .command_buffer_count = 1, .command_buffers = @ptrCast(&commands[0]) };
if (fb.QueueSubmit(queue.?, 1, @ptrCast(&submit), frame_done) != .success) return error.NoSubmit;
```

## QueueWaitIdle

Wait until the queue has done all it was given.

**SYNOPSIS**

```zig
fn QueueWaitIdle(base: *FacetBase, queue: *facet.Queue) facet.Result
```

**SINCE**

1.0. LVO -168.

**INPUTS**

- `queue` - the queue.

**RESULT**

`success`; `error_device_lost` once the device is lost.

**BEHAVIOR**

Returns once every batch submitted before the call has been played and
its fence and semaphores signalled.

**CONTEXT**

- Waits: yes, on the queue's idle waitable.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

A fence waits for one submission; this for all.

**BUGS**

None known.

**SEE ALSO**

`DeviceWaitIdle`, `WaitForFences`

**EXAMPLES**

```zig
_ = fb.QueueWaitIdle(queue.?);
```

## ResetCommandBuffer

The command buffer back to where it started.

**SYNOPSIS**

```zig
fn ResetCommandBuffer(base: *FacetBase, buffer: *facet.CommandBuffer, flags: u32) facet.Result
```

**SINCE**

1.0. LVO -148.

**INPUTS**

- `buffer` - a command buffer that is not pending.
- `flags` - COMMAND_BUFFER_RESET_RELEASE_RESOURCES to give back the
  memory its recording took, or 0 to keep it for the next.

**RESULT**

`success`.

**BEHAVIOR**

Nothing is recorded in it, as when it was allocated.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffer stays its pool's.

**NOTES**

BeginCommandBuffer resets a buffer itself.

**BUGS**

None known.

**SEE ALSO**

`BeginCommandBuffer`, `ResetCommandPool`

**EXAMPLES**

```zig
_ = fb.ResetCommandBuffer(commands, 0);
```

## ResetCommandPool

Every command buffer of the pool back to where it started.

**SYNOPSIS**

```zig
fn ResetCommandPool(base: *FacetBase, device: *facet.Device, pool: *facet.CommandPool, flags: u32) facet.Result
```

**SINCE**

1.0. LVO -128.

**INPUTS**

- `device` - the device it was made on.
- `pool` - the pool.
- `flags` - COMMAND_BUFFER_RESET_RELEASE_RESOURCES to give back the
  memory the recordings took, or 0 to keep it for the next.

**RESULT**

`success`.

**BEHAVIOR**

Each buffer is as it was allocated, nothing recorded in it. None may
be pending.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The buffers stay the pool's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ResetCommandBuffer`, `CreateCommandPool`

**EXAMPLES**

```zig
_ = fb.ResetCommandPool(device, pool, 0);
```

## ResetDescriptorPool

Every set allocated from the pool freed at once.

**SYNOPSIS**

```zig
fn ResetDescriptorPool(base: *FacetBase, device: *facet.Device, pool: *facet.DescriptorPool, flags: u32) facet.Result
```

**SINCE**

1.0. LVO -252.

**INPUTS**

- `device` - the device.
- `pool` - the pool.
- `flags` - 0.

**RESULT**

`success`.

**BEHAVIOR**

No command buffer still pending may have bound one of its sets.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The sets are gone; the pool is the caller's still.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AllocateDescriptorSets`, `FreeDescriptorSets`

**EXAMPLES**

```zig
_ = fb.ResetDescriptorPool(device, pool.?, 0);
```

## ResetEvent

The event reset by the host.

**SYNOPSIS**

```zig
fn ResetEvent(base: *FacetBase, device: *facet.Device, event: *facet.Event) facet.Result
```

**SINCE**

1.129. LVO -564.

**INPUTS**

- `device` - the device it was made on.
- `event` - the event.

**RESULT**

`success`.

**BEHAVIOR**

The event is reset at once, as lavapipe stores 0 (`lvp_ResetEvent`,
lvp_device.c:2764-2772); one not set stays as it is.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

No CmdWaitEvents of the event may still be waiting: Vulkan has the
program know that work is done first (VUID-vkResetEvent-event-03821).

**BUGS**

None known.

**SEE ALSO**

`SetEvent`, `GetEventStatus`, `CmdResetEvent`

**EXAMPLES**

```zig
_ = fb.ResetEvent(device, uploaded.?);
```

## ResetFences

Fences back to unsignalled.

**SYNOPSIS**

```zig
fn ResetFences(base: *FacetBase, device: *facet.Device, count: u32, fences: [*]const *facet.Fence) facet.Result
```

**SINCE**

1.0. LVO -184.

**INPUTS**

- `device` - the device they were made on.
- `count`, `fences` - the fences.

**RESULT**

`success`.

**BEHAVIOR**

None of them may be waiting for a submission still to be done.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The array is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`WaitForFences`, `CreateFence`

**EXAMPLES**

```zig
_ = fb.WaitForFences(device, 1, @ptrCast(&frame_done), true, facet.WAIT_FOREVER_NS);
_ = fb.ResetFences(device, 1, @ptrCast(&frame_done));
```

## SetEvent

The event set by the host.

**SYNOPSIS**

```zig
fn SetEvent(base: *FacetBase, device: *facet.Device, event: *facet.Event) facet.Result
```

**SINCE**

1.129. LVO -560.

**INPUTS**

- `device` - the device it was made on.
- `event` - the event.

**RESULT**

`success`.

**BEHAVIOR**

The event is set at once, as lavapipe stores 1 (`lvp_SetEvent`,
lvp_device.c:2754-2762), and stays set until it is reset; one set
already stays as it is. A queue's task waiting for it in a
CmdWaitEvents is woken.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

Vulkan has an event the host sets be set before the work that waits for
it is submitted (VUID-vkSetEvent-event-09543), and a CmdWaitEvents of
such an event have PIPELINE_STAGE_HOST in its source stages.

**BUGS**

None known.

**SEE ALSO**

`ResetEvent`, `GetEventStatus`, `CmdWaitEvents`

**EXAMPLES**

```zig
_ = fb.SetEvent(device, uploaded.?);
```

## UnmapMemory

The block's mapping ended.

**SYNOPSIS**

```zig
fn UnmapMemory(base: *FacetBase, device: *facet.Device, memory: *facet.DeviceMemory) void
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `device` - the device it was allocated from.
- `memory` - a block MapMemory mapped.

**RESULT**

None.

**BEHAVIOR**

The address MapMemory gave is no longer the program's to use; the
block may be mapped again. Nothing is flushed: nothing needs to be.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The block stays the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`MapMemory`

**EXAMPLES**

```zig
fb.UnmapMemory(device, memory);
```

## UpdateDescriptorSets

Descriptors written into sets, and copied from one set to another.

**SYNOPSIS**

```zig
fn UpdateDescriptorSets(base: *FacetBase, device: *facet.Device, write_count: u32, writes: ?[*]const facet.WriteDescriptorSet, copy_count: u32, copies: ?[*]const facet.CopyDescriptorSet) void
```

**SINCE**

1.0. LVO -264.

**INPUTS**

- `device` - the device.
- `write_count`, `writes` - descriptors written: a sampled image's view
  and a sampler's sampler from `image_info` - a combined image sampler
  takes both from it - a buffer's range from `buffer_info`, one for each
  descriptor.
- `copy_count`, `copies` - descriptors copied, after the writes.

**RESULT**

None.

**BEHAVIOR**

A write or a copy of more descriptors than are left in its binding runs
on into the bindings after it. A descriptor of another kind than the
binding's, or past the set's last, is passed over.

A sampled image's view has to be of an image made to be sampled; a
buffer's range is what lies inside the buffer, which has to be bound. A
combined image sampler whose `sampler` is null is written with the
texture and no sampler, which the fixed forms that sample through one
paint `shader.missing` for rather than sampling some other way.

An input attachment is written from `image_info` too, and its view has
to be of an image made with IMAGE_USAGE_INPUT_ATTACHMENT, of a format
whose pixels are kept in rows - or, since 1.62, of a depth attachment
that is kept, whose plane the view names is read the same way
(CreateImageView); anything else leaves the descriptor empty, and a fragment function then finds nothing
(`shader.Resources.input` answers null). What the set holds is the
view's rows, so the attachment is read wherever the image's memory
stands when the draw runs - which is what the subpass before it drew
(CreateRenderPass).

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The arrays are read during the call alone. What a set holds is the
address of each buffer's range, of each view's texture and of what each
sampler keeps: the buffers, the views and the samplers have to last as
long as the set is used.

**NOTES**

A set is read as the draws that bound it run: written before the
command buffer is submitted, it is drawn with as written then. It may
not be written while a command buffer that bound it is pending.

**BUGS**

None known.

**SEE ALSO**

`AllocateDescriptorSets`, `CmdBindDescriptorSets`

**EXAMPLES**

```zig
const image = facet.DescriptorImageInfo{ .image_view = view };
const write = facet.WriteDescriptorSet{ .dst_set = set.?, .dst_binding = 0, .descriptor_type = .sampled_image, .image_info = @ptrCast(&image) };
fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
```

## WaitForFences

Wait until fences are signalled: all of them, or any.

**SYNOPSIS**

```zig
fn WaitForFences(base: *FacetBase, device: *facet.Device, count: u32, fences: [*]const *facet.Fence, wait_all: bool, timeout: u64) facet.Result
```

**SINCE**

1.0. LVO -192.

**INPUTS**

- `device` - the device they were made on.
- `count`, `fences` - the fences: with `wait_all` false, at most
  WAIT_MAX (32).
- `wait_all` - true to wait for all, false for any one.
- `timeout` - nanoseconds at most, rounded up to microseconds and kept
  to its own time, as exec's WaitForAny keeps it; 0 only looks;
  WAIT_FOREVER_NS has no limit.

**RESULT**

`success` once they are; `timeout` when the time ran out first;
`error_device_lost` once the device is lost, at once if it already is.

**BEHAVIOR**

WaitForAny on the fences' waitables: the task sleeps until a queue
signals one.

**CONTEXT**

- Waits: yes.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The array is the caller's.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ResetFences`, `GetFenceStatus`, `QueueSubmit`

**EXAMPLES**

```zig
if (fb.WaitForFences(device, 1, @ptrCast(&frame_done), true, facet.WAIT_FOREVER_NS) != .success) return error.Hung;
```
