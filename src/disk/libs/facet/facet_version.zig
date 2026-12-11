// SPDX-License-Identifier: MIT
//! facet.library's version: what its driver modules are stamped with too,
//! here so that they need nothing of its ROM tag.

pub const LIBRARY_VERSION = 1;
/// 1: a window closed under its surface is found gone, never drawn into,
/// and the surface answers `error_surface_lost` (intuition 0.47's
/// window numbers); the depth pre-pass, a pipeline's own
/// (`PIPELINE_CREATE_DEPTH_PREPASS`).
/// 2: displays of 565 and colour attachments of R5G6B5: the tiles stay
/// 8 bits a channel, dithered 4 x 4 into 16 bits as they are stored;
/// command buffers recorded on the 32-bit chips too, whose chunks put
/// the commands 4 bytes off the 8 they are aligned to.
/// 3: a window's pixels read from intuition 0.49 (`WA_PixelFormat`).
/// 4: a triangle's edges sorted the way its rows are walked once, as it
/// is set up, not again in every tile it touches.
/// 5: a window on a composed screen shows a swapchain's picture as it is
/// (layers 0.7's `ShowLayerPicture`), not copied into the window first.
/// 6: what draws is a driver behind each physical device's table
/// (driver/), the cores the first; nothing a program sees changes.
/// 7: the BCM2712's V3D a second physical device, listed after the cores;
/// fragment functions of fixed forms (`shader.fixedFragment`), the only ones
/// it runs, and the cores run too.
/// 8: a device whose driver cannot carry on is lost: `error_device_lost`,
/// nothing more played, and no image shown that may not be finished.
/// 9: a window's picture that is late for the display's frame is shown at once,
/// not a whole frame later.
/// 10: a colour can be added to what is there, as much as its alpha says:
/// SRC_ALPHA and ONE.
/// 11: a limit on waiting for all of several fences is the whole wait's, not
/// each fence's.
/// 12: any blend factors and operation, the alpha's its own; blend constants,
/// and CmdSetBlendConstants; the colour write mask.
/// 13: on a screen, a swapchain and the one it was handed on from have no
/// image in common.
/// 14: points and lines, and triangles drawn as their edges or corners;
/// CmdSetLineWidth.
/// 15: the stencil test, on an attachment of s8_uint or d16_unorm_s8_uint;
/// CmdSetStencilCompareMask, CmdSetStencilWriteMask, CmdSetStencilReference.
/// 16: CmdCopyImage, CmdBlitImage, CmdCopyImageToBuffer, CmdClearAttachments.
/// 17: CmdDrawIndirect, CmdDrawIndexedIndirect, secondary command buffers and
/// CmdExecuteCommands.
/// 18: compute functions, on the cores: CreateComputePipelines, CmdDispatch,
/// CmdDispatchIndirect.
/// 19: tessellation, on the cores.
/// 20: textures of layers, cube maps and 3D textures, with their fixed forms
/// of fragment function; BC1, BC2, BC3 and float textures, unpacked as they
/// are copied in.
/// 21: several subpasses and CmdNextSubpass; several colour attachments, drawn
/// one after another.
/// 22: drivers but the cores' are modules in LIBS:facet/, looked for by the
/// first instance; the V3D's is v3d.fdriver, no longer in the library.
/// 23: a draw of more vertices than the library works is refused as it is
/// recorded, by `EndCommandBuffer`; whatever is left out of a frame while it
/// is played says so in the log, on the cores as well as on the V3D, naming
/// what it was instead of nothing or a line without a cause; memory above
/// the V3D's 32-bit reach is given back rather than truncated.
/// 24: GetPhysicalDeviceFeatures: what a device does, a field for each thing
/// a create call can refuse, so that a program asks rather than being told
/// `error_feature_not_present`. The cores and the V3D differ in five of them:
/// the two that say which device the cores are, the two the V3D's fixed forms
/// and TMU cost it, and the depth pre-pass, which is the rasterizer's alone.
/// 25: a fragment function of a form that drops pixels clears their bit in
/// `shader.Quad.kept`, and such a pipeline has its depth written after the
/// function instead of before it, so that a dropped pixel hides nothing
/// behind it. The first such form is `texture_cutout`, on the cores; the V3D
/// refuses it until it has a program for it. The branch this leaves in the
/// walk costs a draw that never drops a pixel about 1 %: 281.8 ms against
/// 278.9 for a million triangles on the CM5's cores, measured against the
/// same kernel with 24's walk in it.
/// 26: a render pass over part of an image no longer reads the image for the
/// tiles that part covers whole. They are cleared by the renderer like any
/// other and drawn over, so what was read for them was thrown away; only the
/// tiles at the part's edge, which must keep the pixels outside it, are read.
/// On the V3D a frame of 1920x1080 inside 2560x1440 falls from 5.812 ms to
/// 4.034, with the whole 2560x1440 unchanged at 4.017. A window is the
/// normal case on a desktop, and this is what one cost.
/// 27: CmdFillBuffer, CmdUpdateBuffer and CmdClearColorImage, which take a
/// staging buffer, a map and a submit out of a small write, and let an image
/// be cleared without a render pass over it. The bytes CmdUpdateBuffer
/// writes become the command buffer's own as it is recorded, so at most
/// 65536 of them; the clear writes whole levels, which is right whatever
/// order a level's texels are kept in - though not how wide one is, an 8888
/// texel being kept spread over 64 bits in a texture.
/// 28: samplers - CreateSampler and DestroySampler, the `sampler` and
/// `combined_image_sampler` descriptors, and two fixed forms that sample
/// through the one bound beside the texture rather than as the program was
/// compiled: `texture_sampled` and `texture_shadow`. A sampler is what the
/// fixed path has no room for: the two levels round a point mixed, a bias
/// on the level and a clamp, mirrored and bordered edges, up to 16 samples
/// along the longer axis, and a comparison with a reference in place of a
/// colour. It is read for every sample, by floats and a pixel at a time
/// (`texture.sampleBy`), where a fixed form's sampling is fixed point and a
/// quad at a time - which is why both are here and the fixed forms are
/// untouched. No QPU program reads a sampler, so such a pipeline is refused
/// on the V3D and drawn on the cores, as a dropping form is
/// (`Capabilities.samplers`). A layout's `immutable_samplers` and
/// a sampler's `unnormalized_coordinates` are refused rather than passed
/// over, so that no program is left thinking they took.
/// 29: query pools - CreateQueryPool, DestroyQueryPool,
/// GetQueryPoolResults, CmdBeginQuery, CmdEndQuery, CmdResetQueryPool,
/// CmdWriteTimestamp and CmdCopyQueryPoolResults. An occlusion query counts
/// the samples that passed the tests, added by the tiles as they are drawn;
/// a statistics query counts what each stage was given, added where the
/// work is done - the draw's own numbers as it is played, the triangles
/// clipping kept from the rasterizer's own count, the pixels the fragment
/// function was called for from the tiles; and a timestamp is the E-clock as
/// the command is played, so `timestamp_valid_bits` is 64 and
/// `timestamp_period_ns` 1000 where the library has timer.device, and all
/// three are 0 where it has not. A counter is 32 bits wide, because the
/// library runs on machines with no 64-bit atomic, and is held at its
/// highest rather than wrapping round. There is no geometry shader, so
/// neither geometry statistic is counted and a pool that asks for one is
/// refused. The V3D counts neither samples nor stages - its occlusion
/// counter is not read and what its QPUs were given is not counted - so
/// pools of both kinds are refused on it and only timestamps are kept.
/// 30: a depth attachment that outlives its render pass. With the store op
/// STORE each tile's depth is written into the image's memory as the tile
/// is drawn, and with the load op LOAD each tile starts from what is there,
/// so depth can be read back - CmdCopyImageToBuffer, CmdCopyImage - and a
/// shadow map made from it. A depth image is rows like a colour
/// attachment's, takes TRANSFER_SRC and TRANSFER_DST, and is cleared
/// without a pass by CmdClearDepthStencilImage. Both want `d16_unorm` and a
/// device whose `stored_depth` is true: the cores hold the depth in their
/// tiles and can write it out, the V3D has no such path yet and refuses
/// such a pass. The stencil still has no plane of its own, and a transient
/// depth image still costs no memory traffic at all - which is what every
/// pass that does not ask for this goes on doing.
/// 31: `storage_image` descriptors - an image a shader function writes
/// through. A set layout takes the kind, a write takes an image made with
/// IMAGE_USAGE_STORAGE, and the function reaches it by
/// `shader.Resources.written`, which gives the texture to write with
/// `putLayer` or `setColor` and read with `colorAt`; the slot says whether
/// a write is allowed (`shader.Slot.writable`, in the padding a slot
/// already had, so a slot is as wide as it was). A compute function and a
/// fragment function of the program's can both write one, and nothing
/// orders their writes against each other: a frame is shared between the
/// cores, as it is in Vulkan. It wants a device whose `storage_images` is
/// true - the cores, where the texels lie the way the library keeps them -
/// and not the V3D, whose TMU has a layout of its own. An image written
/// through may be sampled too, and is read back by a transfer.
/// 32: buffer views - CreateBufferView and DestroyBufferView, and the
/// `uniform_texel_buffer` and `storage_texel_buffer` descriptors. A view is
/// a range of a buffer read as texels of a format, which a function reaches
/// by `shader.Resources.texels`: `shader.Texels.at` reads a texel as four
/// floats and `colorAt` as 0xAARRGGBB whatever the format, and a storage
/// one is set by `set` or `setColor`. It is the library's one way of giving
/// a function bytes read as a format rather than as a Zig type, which is
/// what a file or another machine hands over; the formats are the colour
/// ones and the floats, those whose `buffer_features` now say
/// UNIFORM_TEXEL_BUFFER. Every device has them: a view is bytes and a
/// format, with nothing of a device's own layout in it.
/// 33: a subpass's colour attachments blended each its own way:
/// `PipelineColorBlendStateCreateInfo.attachments` is one state for each of
/// them, taken on its own rather than all having to say the same thing. A
/// pipeline keeps one mixing for each attachment and the draw takes the one
/// for the attachment it is drawing, which is what an attachment being a
/// pass of its own already gave both drivers; the blend constants stay the
/// pipeline's, shared, as Vulkan has them. Every device has it
/// (`Capabilities.independent_blend`), and a device without it
/// goes on refusing attachments that differ.
/// 34: the depth bias: `depth_bias_enable` and its three numbers taken as
/// a pipeline is made, `DynamicState.depth_bias` and CmdSetDepthBias
/// leaving them to commands. A triangle's depth is moved before it is
/// tested and written - by so many of the smallest difference the depth
/// holds, and by so much of its steepest slope, held inside a clamp - so
/// the shadow map need not shade itself and the decal need not fight the
/// wall it lies on. The rasterizer works it out once a triangle, as an
/// offset on the depth plane its set-up already had, and nothing is spent
/// a pixel; only triangles are moved, as in Vulkan. It wants a device
/// whose `depth_bias` is true: the cores have it, and the V3D's own depth
/// offset is a packet nothing writes yet, so a pipeline that asks for a
/// bias is refused there.
/// 35: dynamic buffer descriptors: `uniform_buffer_dynamic` and
/// `storage_buffer_dynamic`, whose bytes start where
/// CmdBindDescriptorSets' `dynamic_offsets` says rather than where the
/// write did. One set then serves draw after draw - or dispatch after
/// dispatch - each with a range of its own, instead of a set for each.
/// The set says which of its offsets shifts a slot as it is made
/// (`shader.Slot.dynamic`, in the padding a slot already had), the bind
/// hands the offsets to what the draws read (`shader.Resources.offsets`),
/// and `buffer` and `storage` add it, holding what is left of the range
/// from there. A set holds
/// `PhysicalDeviceLimits.max_descriptor_set_dynamic_buffers` of them -
/// two, the offsets being copied with what a draw was bound with - and
/// CreateDescriptorSetLayout refuses more. Every device has them: a
/// dynamic descriptor is a pointer and a range, and what reads it is a
/// function of the program's.
/// 36: the three device queries Vulkan has and this library had not:
/// GetPhysicalDeviceImageFormatProperties, which answers the largest
/// image of a format, type, tiling and usage - and refuses a shape there
/// is no image of at all - by asking CreateImage's own rules
/// (`_image.shapeFor`), so the two cannot drift apart;
/// GetRenderAreaGranularity, which is the device's tile, the frame being
/// drawn tile by tile either way; and GetDeviceMemoryCommitment, which is
/// a block's whole size, or 0 for the lazily allocated type, whose
/// transient attachments live in the tiles and never in memory. Nothing
/// of what the library does changes: these only say what it already did.
/// 37: input attachments: a subpass reads what an earlier one drew,
/// pixel by pixel at the fragment's own place
/// (`SubpassDescription.input_attachments`, the `input_attachment`
/// descriptor, `shader.Resources.input`, `shader.Attachment`). An image
/// made with IMAGE_USAGE_INPUT_ATTACHMENT keeps its pixels in rows, as a
/// colour attachment does, and a view of it holds those rows for a set to
/// point at (`ImageView.rows`), so the one texel decoder reads them a row
/// at a time and nothing is copied or kept twice. CreateRenderPass holds
/// the pass to what can be read: a format whose pixels are in rows, one
/// sample, and not an attachment the same subpass draws into, which would
/// be a loop. All eleven of Vulkan's descriptor kinds are there now. The
/// cores read them; on the V3D no fragment program of its own runs, so
/// its `input_attachments` is false.
/// 38: a stencil that outlives its pass: `stencil_load_op` LOAD and
/// `stencil_store_op` STORE, a byte a pixel read into each tile before it
/// is drawn and written back after, as 1.30's depth is
/// (`Capabilities.stored_stencil`). `s8_uint` keeps it at each
/// pixel's only byte and `d16_unorm_s8_uint` after that pixel's depth,
/// which is what the planes' stride is for, so the four ops are taken on
/// their own: a pass may keep the stencil and leave the depth in the
/// tiles, or the other way round. Both formats are transferred now, so a
/// stencil is read back and written by CmdCopyImageToBuffer and
/// CmdCopyBufferToImage, and CmdClearDepthStencilImage clears either
/// plane by the range's aspects. The cores keep it; the V3D stores
/// neither.
/// 39: a depth image sampled where it lies
/// (`Capabilities.sampled_depth`): `d16_unorm` with
/// IMAGE_USAGE_SAMPLED, its rows both what a pass stores its depth into
/// and the texture a sampler reads (`texture.Format.d16`, a texture of
/// one level kept in rows rather than blocks, `texture.Texture.linear`).
/// So a shadow map is drawn into an image and sampled out of it with
/// nothing copied and nothing kept twice. A shadow sample compares the
/// depth at all 16 bits of it, where a colour texture's red channel gives
/// 8; a sample of the colour reads a depth as a grey of its top 8 bits,
/// and the fixed forms' fast path, which is built for blocks, paints
/// `shader.missing` unless the form was compiled for `.d16`. The cores
/// have it; the V3D's texture unit knows no depth format.
/// `texture.Texture` grew a field for it, so every program that samples
/// a texture has to be replaced along with the library, as a driver has:
/// the struct is laid out by the compiler, and an old binary reads a new
/// one through the old offsets without a word.
/// 40: the depth clamp and the depth bounds test, the last two of
/// `PipelineRasterizationStateCreateInfo` and
/// `PipelineDepthStencilStateCreateInfo` that were refused
/// (`Capabilities.depth_clamp`, `depth_bounds`), with
/// CmdSetDepthBounds and `DynamicState.depth_bounds` for the two numbers.
/// A draw that clamps is cut just in front of the eye rather than at the
/// near plane (`setup.ClipPlane.ahead`), keeps the triangle's own depth
/// plane - the vertices' depth is no longer bent to 0 to 1
/// (`setup.project`'s `free`) - and holds each pixel's own inside the
/// viewport's range as it reads it, so a shadow volume reaching behind the
/// eye is drawn whole. A draw that tests bounds drops a pixel whose
/// attachment already holds a depth outside them, before the stencil test
/// as in Vulkan, and wants only a pass with a depth attachment, not a
/// depth test of its own. Both go by the way a stencil test goes by, a
/// pixel at a time, so the fast quad paths are untouched and nothing a
/// draw without them costs changes. On the way: a draw with a stencil test
/// whose fragment form may drop a pixel no longer writes the depths it
/// never gathered.
/// 41: a compute group of many invocations, which share memory. A compute
/// entry declares its workgroup (`shader.computeGroup`): the invocations
/// along each axis and the bytes they share, in the word a vertex entry
/// keeps its varyings in, so no struct moved. The call gets them as
/// `shader.Groups.local` and `shader.Groups.shared`, with
/// `localIndex`, `globalInvocation`, `invocations` and `sharedAs` to read
/// them by. A group is still one call of the function, which makes the
/// invocations itself: a barrier is the point between two loops over them
/// inside that call, and there are no subgroups. The shared memory is a
/// block for each worker of the dispatch, found as it starts and given
/// back as it ends, cleared for the first group a worker takes; a group
/// has it to itself while it runs. The limits say what a group may hold -
/// 1024 by 1024 by 64, 1024 invocations in all, 16 KiB shared
/// (`PhysicalDeviceLimits.max_compute_work_group_size`,
/// `max_compute_work_group_invocations`,
/// `max_compute_shared_memory_size`) - and a pipeline of a group over them
/// is refused rather than cut to fit. A statistics query now counts the
/// invocations rather than the groups, which for a `shader.compute` entry
/// is the same number. Both devices have it: a compute function has always
/// run on the cores.
/// 42: a texture of any size. A sampled image's sides need not be powers
/// of two: its levels are Vulkan's - the one before halved, never below
/// one, as many as floor(log2(longer side)) + 1 - and a width that is not
/// a power of two is laid out in blocks by the next one up
/// (`texture.Level.blocks_shift`), so that a texel's place stays a shift
/// and nothing a draw does costs more. That is up to 2 x the memory for
/// the widest levels and nothing for a height, which is kept in as many
/// rows of blocks as it has. Past the width nothing is read: a sample is
/// held inside the level's own width, which the level carries.
/// `clamp` costs the same whatever the size. `wrap` tiles by masking bits
/// where both sides are powers of two (`texture.Level.tiles`) and by a
/// division where they are not, which is correct and some cycles a sample;
/// a sampler's `repeat` and `mirrored_repeat` were already a division.
/// A view of levels from `base` on is laid out as the image laid them out
/// (`texture.Texture.from`), not as a texture of that level's own size
/// would be - 9 across is kept by 16, and its second level by 8, not by 4.
/// The V3D needed nothing: its own tiling always worked from the size it
/// was given. `texture.Level` grew a field for all this, so every program
/// that samples a texture has to be replaced along with the library, as a
/// driver has.
/// 43: the smaller edges, four of them. A swapchain's images may be
/// copied out of and into as well as drawn into - TRANSFER_SRC and
/// TRANSFER_DST in `SwapchainCreateInfo.image_usage`, which
/// `supported_usage_flags` now says - so a picture of the frame is taken
/// with CmdCopyImageToBuffer and nothing has to be drawn twice; sampling
/// one is still refused, a display's buffer being rows and not blocks of
/// texels. A statistics query pool may ask for a geometry shader's two
/// statistics, which read 0, as Vulkan has a statistic of a stage that
/// never ran, rather than being refused. A shader function reaches every
/// element of a binding that is an array of buffers
/// (`shader.Resources.bufferAt`, `storageAt`), not its first alone, as it
/// always could for images and texel buffers. A set still holds two
/// dynamic buffer descriptors (`shader.MAX_DYNAMIC_OFFSETS`): four were
/// built and measured, and FacetMany drew a frame in 11.61 ms with them
/// against 11.18 to 11.58 over seven runs with two - above every reading
/// two gave, the offsets being copied with what a draw was bound with - so
/// the limit stays where it is, with the numbers now written down beside
/// it.
/// 44: compressed textures kept compressed. A sampled image of BC1, BC2 or
/// BC3 lies in its blocks as it was copied in on a device that samples them
/// (`Capabilities.kept_compressed`, the cores; the V3D is fed
/// unpacked texels and unpacks as before): an eighth to a quarter of the
/// memory the texels take - 16 x 16 of BC1 is 128 bytes against 1024 - and
/// a sample decodes the block it reads, the four texels it mixes coming out
/// of one block where they share it. The blocks are copied in and out as
/// they lie, by CmdCopyBufferToImage, CmdCopyImageToBuffer and CmdCopyImage
/// between two images of the one format, their offsets on a multiple of 4;
/// BC now says TRANSFER_SRC in GetPhysicalDeviceFormatProperties there.
/// `texture.Format` grew the four formats and `Sampling.format` takes them,
/// so a program samples a kept image through a form that says so
/// (`shader.fixedFragment`). A form built for another format than the
/// texture holds no longer paints `shader.missing`: it is drawn through the
/// run-time sampler, a pixel at a time, which reads whatever a texture
/// holds - correct, and slower than the form that matches. The one decoder
/// is the SDK's (`texture.blockOf`), which the unpacking copy uses as well,
/// so both paths read the same colours.
/// 45: float textures kept as their floats. A sampled image of
/// `r16g16b16a16_sfloat`, `r32g32b32a32_sfloat`, `b10g11r11_ufloat_pack32`
/// or `e5b9g9r9_ufloat_pack32` lies as it was copied in on a device that
/// samples it (`Capabilities.kept_floats`, the cores): the two
/// packed formats take 4 bytes a texel against the 8 an unpacked 8888 one
/// is kept spread in, and what went in comes out again - the floats are
/// copied in and out as they lie, by CmdCopyBufferToImage,
/// CmdCopyImageToBuffer and CmdCopyImage between two images of the one
/// format, so these formats now say TRANSFER_SRC there. A sample holds
/// each channel inside 0 to 1 and rounds it to 8 bits, the tiles having no
/// more, so what is drawn is what the unpacking copy drew: the one decoder
/// is the SDK's (`texture.floatTexel`), which that copy goes through as
/// well. `texture.Format` grew `rgba16f`, `rgba32f`, `rg11b10f` and
/// `rgb9e5`, and `Texture.putTexels`/`texelsAt` move a kept texel's bytes;
/// nothing writes one a texel at a time, so a blit into such an image, a
/// clear of it, and a storage image of a float format are refused or
/// unpacked as before. The V3D's TMU is fed unpacked texels, so there an
/// image is unpacked into 8888 as it always was.
/// 46: the other texture shapes. A 3D image may have levels of its own and
/// a depth that is not a power of two: a level is half as deep as the one
/// before it and never less than one slice (`texture.Texture.slicesAt`),
/// each slice carrying the whole of its own pyramid, so the layout is the
/// layered one and a level past the first leaves the slices past its depth
/// unread - about a sixth of the memory wasted at the deepest level, for no
/// new layout. A copy into a level of such an image addresses that level's
/// slices, and a sample picks the level from the quad's step as a 2D one
/// does. A view may be of cubes one after another, of type `cube_array`
/// over a multiple of six layers of an image made CUBE_COMPATIBLE, its
/// first layer beginning a cube: a form of `shader.FixedKind`
/// `texture_cube_array` reads it at four coordinates - the direction and
/// then which cube, the nearest there is, held inside the array
/// (`Capabilities.cube_arrays`, the cores;
/// `texture.Texture.sampleCubeIn`, `cubeNear`). No QPU program reads a
/// fourth coordinate, so the V3D refuses the view and the pipeline, and
/// such a draw goes to the cores. ETC2 and EAC are taken as well -
/// `etc2_r8g8b8_unorm_block`, `etc2_r8g8b8a1_unorm_block`,
/// `etc2_r8g8b8a8_unorm_block`, `eac_r11_unorm_block` and
/// `eac_r11g11_unorm_block`, Vulkan's `textureCompressionETC2` - unpacked
/// into 8888 as they are copied in on every device, every mode of the
/// format decoded from the specification: individual, differential, T, H,
/// planar, the punchthrough alpha, and EAC's alpha and 11-bit channels. No
/// sampler of this library reads such a block where it lies, so an ETC2
/// image is never kept in its blocks and never copied out of, which
/// GetPhysicalDeviceFormatProperties says.
/// 47: the V3D catching up on the depth and the counting. Its own depth
/// offset packet is written where a pipeline asks for a bias
/// (`Capabilities.depth_bias`): the units are the depth buffer's
/// smallest differences and the factor the triangle's slope, each the top
/// 16 bits of a float as the hardware takes them, with the clamp as its
/// limit - Vulkan's three numbers, unscaled. Its configuration has a depth
/// clamp (`depth_clamp`, which turns the clip to the z planes off with it)
/// and a depth bounds test of its own packet (`depth_bounds`). The tiles'
/// depth and stencil are stored to an image's rows and loaded back from
/// them as the render target is (`stored_depth`, `stored_stencil`): the
/// hardware writes one plane's pixels one after another, so the image's
/// format holds that plane alone - `d16_unorm` or `s8_uint` - and keeping
/// either plane of `d16_unorm_s8_uint` wants the new `stored_both`, which
/// the cores have and the V3D has not. A depth the V3D stored may be one
/// of the 65535ths away from the cores': it keeps a deeper number and
/// writes its top 16 bits. And the hardware's occlusion counter is read
/// (`occlusion_queries`): a draw points it at a word of a group of sixteen
/// on a boundary of 1024 bytes, as the hardware wants them, and what it
/// counted is added to the query as the frame is drawn. The CPU's caches
/// are dropped for the depth image and those words after the job, as they
/// always were for the colour. What the QPUs were given is still counted
/// by nothing, so a statistics pool is refused there.
/// What is left of that list wants a shader compiler for the QPUs, which
/// there is none of: an input attachment is read by a fragment function
/// (`shader.Resources.input`) and a storage image written by one, and the
/// V3D runs none of the program's functions, only the fixed forms. Neither
/// is a packet this driver could write.
/// 48: a texel kept smaller than the colour it reads as
/// (`Capabilities.small_texels`, on every device). An image of
/// `r8_unorm` keeps one byte of red a texel and reads as (red, 0, 0, 1),
/// the way Vulkan reads a one-channel format - an eighth of what the same
/// texels kept as 8888 take, which is what a mask, a height field or a
/// lightmap costs now (`texture.Format.r8`). And
/// IMAGE_CREATE_PACKED_TEXELS on a sampled image of 8888 keeps each texel
/// in the 32 bits of its word rather than spread over 64
/// (`texture.Format.argb8888`): half the memory and half the cache it
/// fills, for the spread a sample then does itself, which is the trade the
/// other way round from the one the spread texel was made for. A fixed
/// form compiled for either format reads it at full speed; one compiled
/// for `rgba8888` draws it through the run-time sampler, as it does any
/// other format it was not built for, so a program asks the device what it
/// keeps and compiles for that. Both are written through as storage images
/// as well - the word takes the whole colour, the byte its red - and both
/// are copied in and out as they lie. On the V3D a texel was never spread,
/// so the flag costs nothing and changes nothing there, and R8 is a
/// texture type of the TMU's own, read with the swizzles of the channels
/// it has not: its microtile is 8 x 8 rather than 4 x 4, one byte a texel
/// being 64 bytes all the same (`driver/v3d/tiling.zig`).
/// 49: the shapes past 2D read through a sampler, and a sampler a set
/// layout holds. Three fixed forms join the two that read the sampler
/// bound beside the texture: `shader.FixedKind.texture_array_sampled`,
/// `texture_cube_sampled` and `texture_3d_sampled`, each at the three
/// coordinates its own form has (`shader.layeredBy`) - so an array, a
/// cube or a 3D texture has the two levels round a point mixed, a bias and
/// a clamp on them, mirrored and bordered edges and anisotropy, which the
/// forms compiled for a sampling have not. A cube's sample is taken inside
/// the face the direction falls on, its u and v and their steps the
/// face's, so a bilinear sample on a seam mixes that face's edge rather
/// than reading over into the next, which `texture_cube` does. The V3D
/// refuses them as it refuses the other two, no QPU program reading a
/// sampler.
/// `mirror_clamp_to_edge` is the fifth of Vulkan's address modes and the
/// last of them this library had not got: a coordinate below 0 reads the
/// texture turned round once, and one past the far side the far edge's
/// texels. The three border colours are all of Vulkan's six - an int
/// border and a float border are the same here, a texel being read as 0
/// to 1 whatever its format.
/// And `DescriptorSetLayoutBinding.immutable_samplers` is taken on every
/// device (`Capabilities.immutable_samplers`): the layout holds
/// one sampler for each descriptor of a `sampler` or
/// `combined_image_sampler` binding, every set made of it starts with them
/// in its slots (`shader.Slot.fixed_sampler`), a write of a combined image
/// sampler brings the texture and leaves the sampler, and a write of a
/// sampler alone changes nothing. A set keeps the addresses, so the layout
/// may go while the sets live on.
/// 50: tessellation spends the fraction of a level, and a patch carries
/// what its control function worked out. `shader.Spacing` is Vulkan's
/// three spacing modes, said by the evaluation entry: `equal`, which is
/// what there was before, rounds the level up and cuts the edge into
/// pieces all of one length; `fractional_even` and `fractional_odd` round
/// it up to an even or an odd number of pieces and give the fraction to
/// two short ones, so a level that follows the camera moves the vertices
/// rather than jumping them. The two short pieces go one at each end of
/// the edge, where Vulkan leaves their place undefined: two patches
/// sharing an edge walk it opposite ways round, and only a pattern that
/// is its own mirror leaves no crack between them. An inner ring takes
/// the same pattern, windowed in by one piece a ring, which under equal
/// spacing is the even cut it always was.
/// `shader.control` now says how many floats the patch carries from the
/// control function to the evaluation function
/// (`shader.Patch.ownValues`): the control function writes them, the
/// evaluation function reads them back, and nothing between the two calls
/// touches them - a normal of the whole patch, a displacement, a colour
/// worked out once rather than at every vertex. They live in the draw's
/// own memory, one run of them for each patch, and
/// `PhysicalDeviceLimits.max_tessellation_patch_components` says how many
/// a patch may have.
/// Fixed on the way: what is drawn with tessellation carries the
/// evaluation function's varyings, where the pipeline took the vertex
/// function's. An evaluation function that handed on more than the vertex
/// function did wrote past the room there was for it, and the fragment
/// function read what was never written - a colour of nothing, where the
/// patch's own floats are what the evaluation function makes it from.
/// 51: a subpass's colour attachments drawn together, one fragment call
/// writing all of them. SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER in a
/// `SubpassDescription.flags` - facet.library's own, Vulkan having no bit
/// for it - says so, and every pipeline of that subpass has a fragment
/// entry from `shader.fragmentOutputs` declaring exactly its colour
/// attachments. The function then finds `Fragments.output_count` above 1
/// and each attachment's colours after the one before
/// (`Fragments.colorsOf`), and writes them all in the one call. Before
/// this the subpass was drawn once for each attachment, its commands
/// played over again with `Resources.output` saying which: the vertices
/// worked again, the triangles binned again and every quad's fragment
/// function called again. A G-buffer of three or four planes now costs
/// one pass over all of it.
/// The tiles hold a colour plane for each attachment, and the room for a
/// batch's colours for all of them, out of memory of the part's own:
/// a frame of the one colour keeps the 24 KiB buffer and the stack it had,
/// and pays nothing for this. Each attachment is still blended its own
/// way, by its own mixing, into its own plane. Only the cores do it
/// (`Capabilities.several_outputs`); on the V3D the flag is
/// `error_feature_not_present`, its fragment programs being the fixed
/// forms and each writing the one colour.
/// Blend constants may be one set for each attachment as well - facet's
/// own again, where Vulkan has the one set a pipeline shares - by
/// `PipelineColorBlendStateCreateInfo.attachment_constants` or by the new
/// CmdSetBlendConstantsAt (LVO -520). A subpass drawn together has no
/// replay left to set them between, so without this its attachments could
/// not be blended by constants of their own at all.
/// 52: two subpasses share a depth attachment with another in between.
/// Before this they shared one only when the second went on in the tiles
/// of the first - right after it and into the same colour attachments -
/// and anything else was `error_feature_not_present`. Now the pass keeps
/// it for them: the part that drew it last writes its depth, and its
/// stencil, into the image's rows, and the next part to name that
/// attachment reads them in as it starts. Neither the attachment's load
/// op nor its store op says so; they are for the whole pass, and what
/// goes on inside it is the pass's own doing. So a pass over a scene can
/// draw something else into another picture and then come back and test
/// against the depth it left.
/// It is the machinery a depth that outlives its pass has had since 1.30
/// put to another use, so it wants the same of the device
/// (`stored_depth`, `stored_stencil`, `stored_both` for a format of both)
/// and the same of the image: memory something is behind, a transient one
/// having none, which CreateFramebuffer says. Where the tiles can be
/// shared they still are, and that pass pays nothing.
/// 53: an array of cubes read through the sampler bound beside it
/// (`shader.FixedKind.texture_cube_array_sampled`), at the four
/// coordinates `texture_cube_array` takes: the direction, and which cube,
/// the nearest there is. It was the one shape with no sampler form left
/// after 1.49, which gave the other three theirs, because it takes a
/// fourth coordinate where `shader.layeredBy` carried three; now that
/// function reads a fifth plane for the forms that want it.
/// The sample is taken inside the face of that cube the direction falls
/// on, its own u and v and their steps the face's, as a single cube's
/// sampled form has it - so the sampler's edges are that face's and a
/// bilinear sample on a seam mixes the edge's texels, where
/// `texture_cube_array` reads over the seam into the next face of the same
/// cube. The cube is picked a pixel at a time, so a quad may read four
/// cubes, and the level is the quad's.
/// Only the cores (`Capabilities.samplers` and `cube_arrays`):
/// the V3D has no QPU program that reads a sampler, nor one that reads a
/// fourth coordinate, so it refuses such a pipeline twice over.
/// 54: the formats a texel buffer reads, a regular grid of them. Before
/// this there were seven - 8888 either way round, 565 and one float to
/// four - so a buffer of whole numbers, or of 16 bits a channel, had no
/// view that read it and the program had to read the bytes itself through
/// a storage buffer, which wants it and the data to agree on a struct.
/// Now one channel, two or four of 8, 16 or 32 bits: `_unorm` read as 0
/// to 1, `_uint` and `_sint` as the whole number itself, and
/// `r16_sfloat`, `r16g16_sfloat` and `r16g16b16a16_sfloat` as
/// half-floats. Twenty-five formats more, every one of them a texel
/// buffer and nothing else - no image is kept in them and no vertex
/// attribute is read in one - but for `r8_unorm` and
/// `r16g16b16a16_sfloat`, which were already image formats and keep what
/// they had.
/// `shader.Texels` reads the lot as before, by `at` into four floats or
/// by `colorAt` into 0xAARRGGBB. For the integer formats it also reads
/// `intAt` into four whole numbers and writes `setInt` from them, because
/// a float carries 24 bits exactly and a 32-bit whole number is more than
/// that: a value past 2^24 copied through `at` comes out changed, and
/// through `intAt` it does not. A number past what a channel holds is cut
/// to the largest or the smallest it does, not wrapped.
/// Every device, the formats being read by the library and not by any
/// hardware: `TexelFormat.channelBits` and `kind` say how, and a view
/// reads the buffer where it lies as it always did.
/// 55: a storage image's level and layer named from inside the function.
/// `shader.Resources.written` gave back the view's texture before this
/// too, and `texture.Texture.setColor` and `colorAt` took a level and a
/// layer, but nothing held them to what was there: a function naming a
/// level the view has not got read `layout[lod]` where nothing had been
/// laid out and wrote wherever that pointed. So the level and the layer a
/// function could rely on were the view's first, and an image of layers
/// written through was refused unless it was sampled as well.
/// Now both calls hold to what the texture has (`texture.Texture.holds`):
/// a level, a layer or a place it has not got writes nothing and reads
/// transparent black, as a texel buffer past its last texel reads as 0
/// and an input attachment outside its rows as transparent black. So a
/// function may name any of the view's levels and any of its layers, and
/// `levels`, `layer_count`, `width` and `height` say what those are.
/// `putLayer` and `peekLayer` stay the raw pair in the texture's own
/// format, holding to nothing: they are what the library's own copies and
/// the samplers use, and holding there would cost a frame something. The
/// samplers hold every place to the level before they read it anyway.
/// A storage image may have layers without being sampled as well, which
/// `CreateImage` refused before: an image written through and never read
/// by a sample is as good a reason for layers as sampling is.
/// 56: a colour attachment written through as a storage image. Before
/// this an image was one or the other - CreateImage refused SAMPLED or
/// STORAGE together with COLOR_ATTACHMENT, a texture and an attachment
/// lying differently - so a function could not write the picture a pass
/// draws into, and a program seeding one had to draw it or copy it in.
/// Now COLOR_ATTACHMENT, or INPUT_ATTACHMENT, with STORAGE and without
/// SAMPLED: the image stays in rows, as an attachment is, and those rows
/// are the texture a function writes (`texture.Texture.linear`, which is
/// how a sampled depth has been read since 1.39). One level and one
/// layer, and of `b8g8r8a8_unorm` or `r5g6b5_unorm_pack16`:
/// `r8g8b8a8_unorm` is refused, a texture of 8888 being 0xAARRGGBB as
/// B8G8R8A8's rows are, and nothing reading a word with red in its low
/// byte. FORMAT_FEATURE_STORAGE_IMAGE in a format's linear features says
/// which, linear tiling being rows either way.
/// What it does not do is order the two against each other. A write
/// through the storage image reaches the rows at once; what a subpass
/// draws reaches them when it stores, at the end of its part. So a
/// function may seed the rows before a pass draws into them, or write
/// over them after it has ended, and writing them while that pass is open
/// leaves the store to win - which is what Vulkan says of the same thing
/// without a barrier. Nothing is refused for it, there being no barrier
/// here to ask for.
/// Only the cores, as every storage image is
/// (`Capabilities.storage_images`).
/// 57: the formats a storage image is written through in. Before this a
/// float image asked for as one was unpacked into 8888, whatever the
/// device kept for a sampled one, because `putLayer`'s one word of a
/// texel had nothing to say about four floats; and there was no `r32` of
/// any kind.
/// Now a float image keeps its floats where the device keeps them
/// (`kept_floats`) whether a function writes it or not, and
/// `texture.Texture.setParts` writes one texel of them while `partsAt`
/// reads it - four floats either way, a colour format's channels as 0 to
/// 1 and a float format's as they lie. `setColor` on a float texture
/// writes the colour's channels as 0 to 1 rather than nothing, which is
/// all a colour ever said. A whole number above 1, which no colour could
/// carry, now survives a write and a read: that is what keeping floats is
/// for.
/// `r32_sfloat` is an image format as well, `texture.Format.r32f`: one
/// float a texel, sampled as (red, 0, 0, 1) the way one byte of red is,
/// written through as the float it is. A height field, a mask or an
/// accumulation buffer is kept in it, in a quarter of what 8888 spread
/// over 64 bits takes and with the whole of a float's range.
/// The encoders are the decoders of 1.45 run backwards - `halfOf` beside
/// `ofHalf`, `partsOf` beside `ofParts`, and a shared exponent worked out
/// from the largest of the three - so what goes in comes out again as far
/// as the format holds it.
/// A compressed image asked for as a storage image is still unpacked into
/// 8888: nothing writes one texel of a BC block, and that is the format,
/// not the library.
/// 58: a sampled depth image's shape. Before this it was of `d16_unorm`
/// alone, of one layer, and a format with a stencil in it was refused as
/// sampled outright: there was nowhere to say which plane a view read,
/// and a depth image's memory was one layer's rows however many layers
/// were asked for - so a second layer shared the first one's pixels.
/// Now any of the three depth formats is sampled, and such an image has
/// layers: `layer_bytes` of rows each, on a cache line, which
/// `GetImageMemoryRequirements` asks for and a pass writes the one its
/// framebuffer's view begins at. A view takes the plane its aspect names
/// - IMAGE_ASPECT_DEPTH read at all 16 bits by a sampler that compares
/// and as a grey of its top 8 by one that does not, IMAGE_ASPECT_STENCIL
/// read as (red, 0, 0, 1) the way one byte of red is - so the rows of a
/// format holding both are two textures over the same bytes, four apart.
/// `texture.Texture.linearBy` is what carries that: a `stride` from one
/// texel to the next other than the format's own size, 0 meaning its own.
/// Both planes at once is refused, there being no texel of the two
/// together; an aspect naming neither plane, IMAGE_ASPECT_COLOR being the
/// default, is the format's own plane, which is what every view of such
/// an image asked for before this.
/// `texture.Texture.setParts` and `partsAt` read and write a `d16` texel
/// as well, as the whole 16 bits in 0 to 1: a function given a depth
/// plane reads a depth as a number rather than as a grey.
/// CmdClearDepthStencilImage clears the layers its range names rather
/// than the first alone.
/// What stays a gap: levels of its own, so no mipmapped shadow map, and
/// no depth image of type `3d`. A pass draws into rows, and a level or a
/// slice is nothing it draws into.
/// Only the cores: the V3D's texture unit knows no depth format
/// (`Capabilities.sampled_depth`).
/// 59: a 3D texture of levels read through a sampler. Before this the
/// coordinate through the texture was taken over the whole depth whatever
/// level the sample read, while a level has half the slices of the one
/// before it (`texture.Texture.slicesAt`): a level past the first read the
/// wrong slice, and past the slices that level has it read memory no copy
/// had written. The fixed form `texture_3d` was right all along; it is the
/// sampler's path, `texture_3d_sampled` since 1.49, that was not.
/// Now the level comes first and the slice after it: `r` is taken over the
/// slices that level has, and where `mipmap` is `linear` each of the two
/// levels is read over its own and the two mixed. Which of the sampler's
/// filters decides whether the slices either side of the point are mixed
/// is the one the level asked for, as it already was across a slice -
/// before, it was mixed only where both filters were `bilinear`.
/// `sampleBy` and `sampleVolumeBy` now share what they settle first:
/// `chosenLevel` gives the level, the samples along the longer axis and
/// the filter, and `levelsOf` the levels to read and how much of the
/// second.
/// 60: a cube read through a sampler reads over its seams. Before this
/// the sample was taken inside the face the direction fell on, as a plain
/// 2D sample of that layer: a bilinear tap past the face's edge was held
/// there by the sampler's own `wrap`, so a seam mixed the edge's texels
/// twice and the sampler's edges stood in for a cube's, which has none.
/// The fixed form `texture_cube` has read over them since 1.46.
/// Now `texture.Texture.sampleCubeBy` is what `texture_cube_sampled` and
/// `texture_cube_array_sampled` call, and a tap past a face's edge comes
/// from the face beside it, at the texel the direction falls on
/// (`cubePlace`, the place `cubeTexel` has read since 1.46). A comparison
/// counts what passed either side of a seam the same way, so a shadow map
/// of all six ways is sampled as one picture. The sampler's `wrap` says
/// nothing of a cube; its levels, bias, clamp, mipmap mode, anisotropy
/// and comparison say what they say everywhere.
/// A quad whose four pixels fall on different faces takes the first
/// level, as the fixed forms do: the steps across a seam are two faces'
/// and measure nothing.
/// `sampledAt` and `tapped` now read through a `Reads` - one layer as it
/// lies, or a cube's face - so the filtering, the comparison, the
/// anisotropy and the levels are the one path for both.
/// 61: `CmdClearColorImage` writes a float image, with the channels it
/// was given. Before this the clear found no texel it could make of the
/// colour for a format that keeps what it was told - R16G16B16A16_SFLOAT,
/// R32G32B32A32_SFLOAT, B10G11R11_UFLOAT_PACK32, E5B9G9R9_UFLOAT_PACK32,
/// R32_SFLOAT - and wrote nothing at all, saying so in the log, although
/// every one of them claims FORMAT_FEATURE_TRANSFER_DST and a copy into
/// one has moved floats since 1.57.
/// Now the four floats of `ClearColorValue.float32` are put into the
/// format's own texel by `texture.putFloatTexel`, the encoder a copy into
/// such an image uses, and that texel is written over every texel of the
/// levels and layers named. The channels go in as they stand, not rounded
/// to a byte each: a red of 2 and a blue of 0.5 are what the image holds
/// afterwards, as far as the format reaches, and what a format cannot
/// hold - a green below 0 where it has no sign - it holds at its own
/// limit, the same way a copy of that texel would. A clear of 16 bytes a
/// texel fills by 16 (`Texel.sixteen`).
/// A compressed image is still the one this cannot write: its texels go
/// in as whole blocks, nothing here compresses, and that is the format
/// and not the library. A depth image is `CmdClearDepthStencilImage`'s,
/// as it was.
/// 62: a depth attachment is read as an input attachment. Before this
/// `CreateRenderPass` answered `error_format_not_supported` for an input
/// reference of a depth format, the reason being that a depth lives in
/// the tiles and has no rows to read - which has not been so since 1.39,
/// when a sampled depth gained memory of its own, nor since 1.58, when
/// each of the three formats gained planes and layers.
/// Now an image made IMAGE_USAGE_INPUT_ATTACHMENT of a depth format is
/// the same rows a sampler reads (`Capabilities.sampled_depth`,
/// and no transient one), a view of it carries the plane its aspect
/// names as `shader.Attachment` (`_image.depthRows`), and
/// `UpdateDescriptorSets` writes that into an `input_attachment`
/// descriptor. The depth reads as `r16`, 0 to 1 and nearest first, and
/// the stencil as `r8u`, the whole number it holds.
/// A format that holds both is two planes inside the same rows, four
/// bytes from one pixel to the next: `shader.Attachment` and
/// `shader.Texels` gained a `stride` for that, 0 being the format's own
/// size, which is every other attachment. The part of the pass that drew
/// the depth last writes it into the image's rows for the later subpass
/// to read, the way 1.52 does for a depth two subpasses share, so such a
/// pass wants `stored_depth`, a stencil `stored_stencil`, and a format
/// of both `stored_both`.
/// 63: a depth attachment has levels of its own. Before this
/// `CreateImage` refused `mip_levels` past one for a depth format, the
/// reason being that what a pass draws into is rows and a level is not;
/// but a level is rows as well, and 1.58 had already given such an image
/// layers of them.
/// Now a depth image takes as many levels as halving its longer side
/// gives. A layer holds the whole pyramid: a level's rows after the level
/// before it, each level's pitch as wide as that level is and each level
/// on a cache line (`_image.depthPitch`, `depthLevelAt`, `rowsAt`), and
/// the pyramid again for each layer. A pass draws into the level its
/// framebuffer's view names, that level's size being what the framebuffer
/// has to fit; a sample reads the levels the view names, each in its own
/// rows; `CmdClearDepthStencilImage` clears the levels its range names;
/// and the transfers read and write the level they are given.
/// `GetImageSubresourceLayout` answers for such an image now, where it
/// answered 0: the level's offset in its layer, its own pitch, what it
/// takes and what a layer takes.
/// A texture kept in rows carries a level's own pitch and start for that
/// (`texture.Level.pitch`, `texture.Texture.linearLevel`), so a sample of
/// one reads the level it chose out of that level's rows rather than the
/// first level's. So a shadow map and its smaller copies are the levels
/// of one image, drawn into one by one and sampled as one texture.
/// 64: a subpass reads the colour attachment it is drawing into. Before
/// this `CreateRenderPass` answered `error_initialization_failed` for an
/// input reference naming an attachment the subpass draws - a loop, the
/// pixels being read the ones being written - so programmable blending
/// meant a pass of its own and a copy.
/// Now it is Vulkan's self-dependency by region: the subpass names its
/// own colour attachment as an input attachment and the pass carries a
/// `SubpassDependency` of that subpass on itself with
/// DEPENDENCY_BY_REGION (which the dependencies are read for, and for
/// nothing else). The fragment function is then given the fragment's own
/// pixel as the tile already holds it, so the read costs nothing but the
/// load: the pixel is where the tiles are, which is cheaper here than the
/// copy it replaces. It was handed over beside the quads at first
/// (`shader.Fragments.keptAt`); 1.65 made it the descriptor's own read,
/// which is what it should have been from the start.
/// A subpass that reads what it draws is a part of its own, never joined
/// to the part before it, since what it reads is the tile as that part
/// starts. One of several colour attachments drawn together reads the
/// first of them and no other; the depth attachment it draws into it
/// does not read, and neither does it read another pixel.
/// 65: a subpass reads what it draws through the descriptor of it, as
/// every other input attachment is read. 1.64 handed the tile to the
/// fragment function beside its quads (`shader.Fragments.keptAt`),
/// because the tiles are drawn on every core at once and one descriptor
/// cannot say where each core's tile is: so a program declared the
/// attachment the Vulkan way and then read it another way, which is two
/// ways of saying one thing.
/// Now `shader.Fragments.input(set, binding, element)` is what a fragment
/// function reads an input attachment with. It answers the descriptor as
/// written for an attachment an earlier subpass drew - the image's rows,
/// as before - and, where the descriptor names the attachment this very
/// part is drawing into, the tile instead. What it compares is the
/// attachment's own first pixel, which every view of that image points
/// at, so any view of it is known for what it is.
/// A `shader.Attachment` carries the pixel its first column and its first
/// row stand for (`left` and `top`, the tile's corner for the tile), so
/// `colorAt(x, y)` and `at(x, y)` read a pixel at its own place on the
/// attachment whichever of the two it is, and what the tile does not
/// cover reads as transparent black - the fragment's own pixel being all
/// a dependency by region promises.
/// `keptAt` and the `target_pitch` beside it are gone; `Resources.input`
/// is unchanged and still answers the descriptor as written, which for
/// the attachment being drawn is memory the pass has not written yet.
/// `Fragments` points at that tile's attachment rather than holding one,
/// and the rasterizer keeps it with the batch: a batch begins once for
/// each triangle in each tile, so the two words it begins with are the
/// two 1.64 had - 99856 triangles over 60 frames of 1920x1080 measured
/// 11.2 to 11.6 ms with the pointer against 11.7 to 11.9 ms with the
/// attachment itself.
/// 66: `GetPhysicalDeviceImageFormatProperties` answers the largest
/// image, not the largest heap. `max_resource_size` was the bytes of the
/// biggest memory heap - a fact about the memory and nothing about the
/// image asked about - where Vulkan has it as what an image of that shape
/// may take, every level of every layer of it. Now the call writes the
/// create info of the largest image of the shape and lays it out with the
/// very code `CreateImage` lays an image out with (`_image.shapeFor`),
/// and answers the bytes of that - what `GetImageMemoryRequirements` then
/// answers for such an image, to the byte.
/// Its levels and its layers are asked of those same rules rather than
/// worked out from the kind of image, which is what had left them behind:
/// a depth attachment answered one level where 1.63 gives it as many as a
/// colour one has, a sampled depth attachment answered one layer where
/// 1.58 gives it 256, and a 3D image answered one level where each of its
/// slices has its own. Every answer is a maximum, so each of them only
/// grew; an extent, a level count or a layer count inside what is
/// answered is made, and one outside it refused, as before.
/// 67: a sampler places its sample in texels where it is asked to, rather
/// than 0 to 1 across the texture: Vulkan's `unnormalizedCoordinates`, for
/// a program that reads a texture as a table of values and knows which
/// texel it wants. `CreateSampler` refused the bit outright since 1.28, so
/// such a program scaled by the texture's size itself and sampled 0 to 1 -
/// which is the size in two places, and loses the texel at the far edge to
/// the rounding.
/// `texture.Sampler` carries it (`unnormalized`), and the one place a
/// sample turns a coordinate into texels reads it (`sampledAt`): a texture
/// of any shape read through such a sampler takes the point as texels of
/// the level, and a 3D one's `r` as slices, which keeps every axis in the
/// same units. The fixed forms and a fragment function of the program's
/// are untouched: what changes is the sampler the texture is bound beside.
/// Vulkan asks five things of such a sampler and all five are held to,
/// each an `error_initialization_failed`: one filter for both (which is
/// why the filter a sample would choose from how fast the coordinates
/// change need not be worked out at all), `nearest` mipmapping with
/// `min_lod` and `max_lod` 0, no anisotropy, no comparison, and an edge
/// held or bordered across and down. `address_mode_w` is taken as it is
/// given, Vulkan having no 3D texture read this way.
/// The cores say yes to it (`Capabilities.unnormalized_coordinates`);
/// the V3D reads no sampler at all, so it says no, as it does to the rest
/// of what a sampler says.
/// 68: the rest of the formats a texel buffer reads. 1.54 laid out a
/// regular grid - one channel, two or four, of 8, 16 or 32 bits, as 0 to
/// 1, as a whole number or as a float - and left four kinds outside it,
/// which a program reading a file or another machine's bytes is as likely
/// to meet as any: `_snorm`, `_srgb`, the words whose channels are packed
/// into them, and three channels of 32 bits.
/// `_snorm` is the signed number over the largest the channel holds, -1
/// to 1, with the value below that reading as -1 as well, as Vulkan has
/// it. `_srgb` reads its three colour channels through sRGB's transfer
/// function and its alpha straight - a table of the 256 values worked out
/// as the program is compiled - so a picture written down the way a file
/// keeps it is read as light; `intAt` and `setInt` are still the bytes as
/// they lie. `a2b10g10r10` and `a2r10g10b10`, unorm and uint, are a shift
/// and a mask, and `shader.TexelFormat.packing` is where every packed
/// format's channels lie - `rgb565` became one of those rather than a
/// case of its own. `a8b8g8r8_unorm_pack32` and `a8b8g8r8_srgb_pack32`
/// are the same bytes as `r8g8b8a8_unorm` and `r8g8b8a8_srgb` on a
/// little-endian machine, so they are those texels read under another
/// name. `b10g11r11_ufloat_pack32` and `e5b9g9r9_ufloat_pack32` are read
/// and written by the very code a texture of the format uses
/// (`texture.floatParts`, `putFloatTexel`), so a buffer and an image of
/// one of them agree to the bit.
/// `TexelKind` has `snorm` and `srgb` beside its kinds, and
/// `channelMost` answers 127 and 32767 for a signed channel, the sign
/// having its bit.
/// What is still out: the three-channel formats of 8 and of 16 bits, 3 or
/// 6 bytes a texel being what almost no hardware carries either, and the
/// `_uscaled` and `_sscaled` kinds, which nothing here has a use for.
/// 69: a texture keeps channels of its own where the device says so
/// (`Capabilities.wide_channels`): `r8g8_unorm`, two bytes a
/// texel, and `r16_unorm`, `r16g16_unorm` and `r16g16b16a16_unorm`, 16
/// bits a channel. A texel buffer has read all four since 1.54, but an
/// image of one of them was refused: a texture held an 8888 colour and
/// nothing else, so a height field, a shadow map of a program's own or a
/// table of values at more than 8 bits a channel had to be a float
/// texture, four or eight bytes where two would do, or be scaled into
/// 8888 and lose what it was for.
/// They go the way a float texture's texels have gone since 1.45: kept as
/// they lie. A copy in writes the bytes as they are given and a copy out
/// reads them back unchanged, to the bit, and a copy between two images of
/// the one format moves them whole (`_image.keptTexels`, which is what the
/// transfers now ask rather than whether the texels are floats). A sample
/// reads the colour of each channel's top 8 bits, which is all a tile's
/// colour holds (`texture.channelColor`), while
/// `texture.Texture.partsAt` and `setParts` give and take the whole of
/// every channel - so a function writing through such a storage image
/// writes 16 bits of it, and reads its own 16 bits back.
/// `texture.Format` has `rg8`, `r16`, `rg16` and `rgba16`, and
/// `channelParts`, `putChannelParts` and `channelColor` are where a
/// channel's bits are turned into 0 to 1 and back; a fixed fragment form
/// built for one of them samples it directly
/// (`shader.Sampling.format`), and one built for 8888 draws it through
/// the run-time sampler as before. A clear writes each channel at the
/// width that channel has.
/// Like a small texel, such an image is for a function to read or to
/// write: one that is only copied into and out of is refused, as is a
/// colour attachment of the format, and the V3D refuses them all, its
/// texture unit being fed what the library unpacked -
/// `GetPhysicalDeviceFormatProperties` says the format is sampled by
/// nothing there, while the texel buffer stands on either device.
/// 70: a texture keeps whole numbers where the device says so
/// (`Capabilities.whole_textures`): Vulkan's `_uint` and
/// `_sint` formats, one channel, two or four, of 8, 16 or 32 bits. That
/// clears the other half of 1.69's work - a texel buffer has read all
/// eighteen since 1.54, while an image of one was refused, because a
/// texture answered a colour or four floats and a whole number is
/// neither: 300 is no colour, and 2^24 + 1 is no float.
/// So the read is the new part. `texture.Texture.wholesAt` gives the four
/// numbers a texel keeps, as `shader.Texels.intAt` gives a texel
/// buffer's, and `setWholes` writes them, each held to what its channel
/// holds - 300 into a byte is 255, -5 into an unsigned channel is 0, and
/// 70000 into 16 bits signed is 32767. Both answer every format, not only
/// the new ones: a texture of 8888 gives its colour's four channels as 0
/// to 255, and one whose channels are its own gives the numbers those
/// channels hold. `partsAt` and `setParts` give and take the same numbers
/// as floats, which carry 24 bits of one exactly, and a sample holds each
/// to 0 to 1 and over 255, the way a texel buffer of the format reads one
/// (`texture.wholeColor`): a number above 0 is its channel at the full.
/// The texels lie as they were copied in, as a float one's and a
/// channel one's do (`_image.keptTexels`), so a copy in and a copy out
/// agree to the bit and a copy between two images of the one format moves
/// them whole. `CmdClearColorImage` reads `uint32` of the colour for such
/// an image, or `int32` where the format is signed, as Vulkan has it:
/// `float32` could not say 70000 at all.
/// `texture.Format` has the eighteen appended - `r8u` to `rgba32i` -
/// beside `wholes` and `wholesOf`, which say how many numbers a format
/// holds, how wide each is and whether it is signed, and
/// `wholeParts`/`putWholeParts` are where those bits become numbers and
/// back. A fixed fragment form built for one of them samples it directly
/// (`shader.Sampling.format`), and one built for 8888 draws it through
/// the run-time sampler as before.
/// `GetPhysicalDeviceFormatProperties` says such a format is sampled and
/// written through where the device keeps it, and never filtered linearly
/// or drawn into on any device: there is nothing to mix between two whole
/// numbers, and nothing blends one. Like a small texel, such an image is
/// for a function to read or to write - one that is only copied into and
/// out of is refused - and the V3D refuses them all, its texture unit
/// being fed what the library unpacked.
/// 71: a point is as wide as its vertex says. Vulkan's `PointSize` was
/// written by no function here: a point was one pixel, whatever
/// `line_width` said, because `shader.Vertices` had the position and the
/// varyings and nowhere to put a size - so a program that wanted a wide
/// point drew a quad of its own, with the vertices, the indices and the
/// matrix that costs.
/// `shader.Vertices.setPointSize(k, size)` is that place: a float a
/// vertex, in pixels across and down, written into `sizes` - an array of
/// its own beside the outputs rather than a slot in them, so that no
/// varying moves and a fragment function reads what it always read. The
/// library fills it with 1 before the call, so a function that writes
/// none draws the one-pixel point it always drew, and `pointSize(k)`
/// reads back what was written.
/// The widening is where it lands (`_vertices.Widening.point`): the
/// rectangle a point becomes is the size across and down about the
/// vertex, where it was half a pixel either way. The size is held inside
/// `PhysicalDeviceLimits.point_size_range`, which is new beside
/// `point_size_granularity` - Vulkan's `pointSizeRange` and
/// `pointSizeGranularity` - so 0 and a NaN draw one pixel and 1000 draws
/// 256, the widest the library makes. The granularity is 0: every size
/// between the ends is drawn as it is.
/// Both devices do it, and neither has a feature bit for it: a point is
/// widened into a rectangle on the cores whichever device draws the
/// frame, so the V3D's own point size (`cl.pointSize`, written as 1)
/// never comes into it, and a range whose end is above 1 is what Vulkan's
/// `largePoints` says. A draw of `point_list` has them, and so does one
/// of triangles drawn as their corners (`POLYGON_MODE_POINT`); a pipeline
/// that tessellates makes its points of vertices the vertex function
/// never saw, so `sizes` is null there and such a point is one pixel.
/// 72: BC4 and BC5, one channel and two. The block is the very block BC3
/// keeps its alpha in - two endpoints of 8 bits and three bits for each
/// of the sixteen texels, six values between the ends or four and the two
/// past them, as the endpoints' order says - over red alone and over red
/// and green. So the decoder was already here: `texture.blockOf` reads
/// `blockAlphas` once for BC4 and twice for BC5, and the texels read as
/// (red, 0, 0, 1) and (red, green, 0, 1), as Vulkan reads a format of
/// fewer channels.
/// `bc4_unorm_block` and `bc5_unorm_block` are the facet formats, 8 bytes
/// a block and 16 against the 64 and 128 their texels take unpacked, and
/// `texture.Format` has `bc4` and `bc5` appended. They go the way BC1 to
/// BC3 go: kept in their blocks on a device that samples them
/// (`Capabilities.kept_compressed`, the cores), copied in and
/// out as they lie with their offsets on a multiple of 4, unpacked into
/// 8888 on a device whose texture unit is fed texels (the V3D), and
/// sampled by a form built for the format or through the run-time sampler
/// by one built for 8888. Neither is a colour attachment and nothing
/// compresses into one.
/// The `_snorm` pair is not here: a texture holds 0 to 1, and -1 to 1
/// wants the read a whole number got in 1.70. BC6H and BC7 are still out,
/// and they are decoders of their own rather than a block this library
/// already had.
/// 73: BC7, four channels in the same sixteen bytes. Where BC1 to BC5
/// hold two endpoints and one index a texel, a BC7 block is cut into one,
/// two or three subsets by one of 64 patterns, each subset with two
/// endpoints of its own and each texel an index saying how far between
/// them it stands. One of eight modes says how many bits every one of
/// those takes, whether a p-bit stands under each endpoint or one is
/// shared by a subset's pair, and whether a second set of indices moves
/// the alpha apart from the colour - with a rotation that then swaps that
/// alpha into the red, the green or the blue. It is the one block of
/// these to hold a smooth alpha beside a sharp colour, which is what BC3
/// cannot: a quarter of the memory the texels take, against BC1's eighth.
/// `texture.bc7Block` reads one: the mode is the zeros of the low byte
/// before its first 1, the fields follow it lowest bit first, a channel
/// is scaled to a byte by putting the p-bit under it and repeating the
/// top bits into what is left, and the one index each subset is anchored
/// at has a bit fewer - the endpoints being ordered so its top bit would
/// be 0. A low byte of nothing is reserved by the format, and reads as
/// transparent black rather than refusing the block. The tables are the
/// specification's: `bc7_two` and `bc7_three` for the patterns,
/// `bc7_anchor_two`, `bc7_anchor_three_second` and
/// `bc7_anchor_three_third` for the anchors, and the weights of 2, 3 and
/// 4 bits out of 64.
/// `bc7_unorm_block` is the facet format and `texture.Format` has `bc7`
/// appended, 16 bytes a block against the 128 its texels take unpacked.
/// It goes the way the others go: kept in its blocks on a device that
/// samples them (`Capabilities.kept_compressed`, the cores),
/// copied in and out as it lies, unpacked into 8888 on a device whose
/// texture unit is fed texels (the V3D), and sampled by a form built for
/// the format or through the run-time sampler by one built for 8888. It
/// is no colour attachment and nothing compresses into one. The `_srgb`
/// form is not here: a texture of this library is read as it lies. BC6H
/// is still out: its endpoints are half-floats, and its texels run past
/// 1, which is a float texture's ground rather than a colour's.
/// 74: BC6H, three channels of half float in sixteen bytes a block, and
/// the last of the BC formats. It is the one of them that holds a texture
/// whose channels run past 1 - a light probe, a sky, an exposure a frame
/// is drawn from - and it has no alpha at all. The block is cut into one
/// subset or two the way BC7's is, with the same partition table over its
/// first 32 rows and the same anchors, but the endpoints are whole
/// numbers that stand for half floats: one of fourteen modes says how
/// many bits the first endpoint's channels take, how many the others take
/// as offsets on it, and where in the block every one of those sits - a
/// field at a time, a channel's bits in several places, and the
/// high-precision modes holding the top bits of the first endpoint in
/// reverse.
/// `texture.bc6hHalves` reads one: the mode is the low two bits of the
/// block where they are under 2 and the low five otherwise, the fields
/// are the specification's Table.F (`bc6_fields`, `bc6_modes`), an
/// offset endpoint is sign-extended from its own width and added to the
/// first wrapped at the first's width, and the endpoints are then
/// unquantized over the 16 bits of a half float, interpolated as whole
/// numbers, and scaled by 31/64 unsigned or 31/32 signed into the half
/// float the format means - the scaling first and the sign after it, so
/// that a small negative value whose magnitude scales to nothing is 0 and
/// not -0, which is what the hardware references do. So the interpolation is linear in what a half
/// float's bits stand for rather than in its value, which is the format's
/// own doing. A mode the format reserves - 19, 23, 27 and 31 - reads as
/// opaque black.
/// `bc6h_ufloat_block` and `bc6h_sfloat_block` are the facet formats,
/// `_ufloat` holding nothing under 0 and `_sfloat` running either way,
/// and `texture.Format` has `bc6hu` and `bc6hs` appended. A sample reads
/// such a texel held between 0 and 1 and rounded to 8 bits, the way a
/// float texel is read (`floatTexel`), and `Texture.partsAt` gives a
/// function the halves themselves - which is where the channels past 1
/// are to be had, a colour of 8 bits a channel having nothing to say
/// about them. Otherwise it goes the way the other blocks go: kept as it
/// lies on a device that samples blocks (`kept_compressed`, the cores),
/// copied in and out as it lies, unpacked into 8888 where the texture
/// unit is fed texels (the V3D, which loses what is above 1 as the copy
/// is made), and no colour attachment.
/// That is BC1 to BC7 whole. What stays out of the compressed formats is
/// the `_snorm` pair of BC4 and BC5 and the `_srgb` forms, a texture
/// holding 0 to 1 and being read as it lies; ASTC, which is a feature of
/// its own and a far larger decoder; and ETC1, which is no Vulkan format.
/// Nothing compresses into any of them.
/// What stays: `fifo` is the one present mode, there being no way to ask a
/// display to show a buffer before its next frame; one queue family of one
/// queue; a counter of 32 bits, for want of a 64-bit atomic on every
/// machine the library runs on; and no point mode in tessellation, the
/// tessellator emitting triangles or the lines of `isolines` and nothing
/// emitting a patch's points on their own.
/// 75: a fragment entry's fixed form is read and not trusted. The kind is
/// a byte of the program's own `varyings` word, and `Fixed.fromBits` read
/// it as a `FixedKind` whatever it held: `@enumFromInt` of a value the
/// enumeration has not got, which is a panic where there are checks and
/// nothing at all where there are none, reached by any program that passes
/// a word of its own making to `shader.fragment`. It answers with a null
/// now, `Entry.fixed` with it, and `CreateGraphicsPipelines` refuses such
/// a pipeline with `error_invalid_shader_nv`. Nothing a program wrote with
/// `shader.fixedFragment` reads differently - those bits always named a
/// form - but `Entry.fixed` answers an optional, so a program that reads it
/// itself says `orelse`.
/// 75: a shader can ship as SPIR-V beside its function. A program that
/// wants a device with a processor of its own to compile its fragment
/// shader passes a `shader.Module` where it passed a `shader.Code` and
/// sets `SHADER_MODULE_CREATE_SPIRV` in `ShaderModuleCreateInfo.flags`,
/// which no library read before. `Module` begins in the three fields of
/// `Code`, asserted at compile time to lie at the same offsets, so an
/// older library reads the entries out of it and calls the functions,
/// knowing nothing of the words; and a program that ships no words is
/// unchanged. `CreateShaderModule` looks the words over and refuses only
/// what no device could ever run - a bad header, a word count that walks
/// off the end, an instruction that is not one - with
/// `error_invalid_shader_nv`; what is well formed but beyond this device
/// it keeps, and `CreateGraphicsPipelines` carries it to the driver in
/// `Pipeline.fragment_words`, where `make_pipeline` answers
/// `error_feature_not_present` for a shader it cannot make code of. A
/// device without a processor of its own, and one handed a module with no
/// words, calls the Zig function as it always has.
/// 76: the V3D compiles a fragment shader of the program's own. A
/// pipeline with no fixed form (`FixedKind.none`) was refused by the V3D's
/// driver and drawn on the cores; where the program shipped the shader's
/// SPIR-V beside the function (`shader.Module`, 1.75) the driver now reads
/// it, makes QPU instructions of it
/// (`driver/v3d/compile.zig`), puts them in a block of the V3D's own that
/// lives as long as the pipeline, and draws with them. What the back end
/// cannot compile is refused as it always was, with
/// `error_feature_not_present`, and the cores draw it: a program loses
/// nothing by shipping words the device will not take.
///
/// The varyings of such a pipeline go to the hardware as the vertex
/// function wrote them. A fixed form's are `shader.channel`-scaled - 0 to
/// 255.5, for the cores - and the driver divides that back out as it
/// writes the vertex records; a generated shader's are 0 to 1, as Vulkan
/// has them and as the tile buffer takes them, and the graph's own
/// function does the scaling where it writes a pixel. So a program with a
/// generated fragment entry does not call `shader.channel` in its vertex
/// function.
/// 77: the V3D's compiler reads a texture. A fragment module that
/// declares a combined image sampler and samples it with
/// `OpImageSampleImplicitLod` now makes QPU instructions like the ones
/// written by hand: a texture drawn as it comes is `qpu.texture_code`'s
/// shape, and that texel times the colour the vertices carry is
/// `qpu.texture_color_code` word for word. The texel is not four
/// registers - the TMU hands back two words of two half-floats, which is
/// the form the tile buffer takes - so a program that does arithmetic
/// over it reads each float out with `fmulLow`/`fmulHigh` against a 1 it
/// holds as a uniform, which is the one instruction on this hardware
/// that reads half of a pair.
///
/// Two words of such a program's uniform stream are the TMU's
/// configuration, and only a draw can fill them in: the texture and the
/// sampler are bound to the set and the binding the module names, not to
/// the pipeline. So the draw looks them up where the module said and
/// writes them where the program reads them. A sampler asking for
/// something the TMU's state cannot say - a different filter each way,
/// a wrap that is none of its two, mipmapping, a level held or shifted,
/// anisotropy, a comparison, a border - is not drawn wrongly: the draw
/// paints `shader.missing`'s colour, as it does for a texture that is
/// not bound at all.
/// 78: what the V3D's compiler takes and what it draws, corrected. Eight
/// adversarial reviews of 77 found six defects, three of them a wrong
/// picture and all three reachable from a module a compiler writes.
///
/// A texel drawn as it comes went to the tile buffer in the form it
/// arrived in, which is right only while all four of its floats are
/// still in their pairs; a program that drew the texel *and* read a
/// float out of it moved a single f32, or a register handed out again,
/// out as two half-floats. The two floats sharing a word now also die
/// together when the colour names one of them and not the other. And a
/// product no longer takes the register of an operand that a later part
/// of the same step still reads, which `vec4(l) * colour` - the
/// commonest line of GLSL there is - did.
///
/// Three things are now taken that were refused: a constant as a
/// constituent of `OpCompositeConstruct`, so `vec4(uv, 0.25, 1.0)`
/// compiles; more combined image samplers declared than are sampled,
/// since this device's limit is one *sample*; and `OpDecorate` with a
/// literal of 65535, which used to land on an in-band sentinel. Two
/// refusals are newly named - `Declared` for the table's own bound and
/// `Numbered` for a literal past it - and a shader that always drops its
/// pixel is refused as a discard rather than as a word nobody knows.
///
/// A module read without being trusted no longer panics: `look` added
/// one to a `Location` literal unguarded, so `Location 4294967295`
/// overflowed inside `CreateShaderModule` in a ReleaseSafe build.
///
/// Where a program samples, every float of its own is now read before
/// the thread switch rather than where it is first wanted. No
/// hand-written program reads the uniform stream in the last thread
/// section, and 77 emitted up to four such reads while refusing to emit
/// one. It costs registers held across the sample, so a program with a
/// vec4 varying, a vec4 of its own and a texel is refused for want of
/// registers and the cores draw it.
///
/// And the cores can draw a generated shader that samples at all: the
/// function such a graph generates did not compile, which no test had
/// found because every sampling graph had been asked only for its words.
/// 79: a generated shader samples as the **bound sampler** says, on
/// whichever device draws it. Vulkan puts filtering in the sampler
/// object and SPIR-V has nowhere to carry what a shader asked for, so
/// the V3D has always read the sampler the draw bound; the cores read
/// the comptime `Sampling` the graph recorded instead, and the two drew
/// one pipeline two ways - a plain `b.sample` came out bilinear on the
/// cores whatever was bound, and whatever was bound on the V3D. Both now
/// go through `texture.samplingOf`, which is in neither device for that
/// reason, and a sampler it cannot answer for - a filter each way, one
/// of the three wraps the TMU has no word for, mipmapping, a level held
/// or shifted, anisotropy, a comparison - is drawn by neither: the pixel
/// is `shader.missing`, a wrong colour on purpose rather than two
/// devices quietly drawing different right ones.
///
/// That `missing` is now the right wrong colour. The cores' sampling
/// read each of its channels one byte over - alpha where red belonged -
/// and put a half-step on top that the texel's own conversion does not
/// have, so a texture that was not bound came out white rather than
/// magenta. Both conversions are one function now.
///
/// `CmdBindPipeline` records nothing for a pipeline from another device.
/// `Pipeline.driver` is the compiling driver's own object and every
/// driver reads that field as its own kind, so drawing with another
/// device's pipeline handed the hardware whatever lay there. Vulkan
/// requires the two to come from one device; both drivers are covered by
/// the one check.
/// 80: five of `docs/facet-vulkan10.md`'s items, which are all about
/// being the Vulkan 1.0 a program was written against rather than
/// something near it.
///
/// **What a format does is the device's answer, not the format's.**
/// `Ops.format_properties` is given the physical device being asked, and
/// both drivers point at the one `_format.properties`, which reads every
/// answer that differs between two devices off the features that device
/// described itself with: whether it keeps a compressed image's blocks, a
/// float one's floats, a texture's own channels or its whole numbers as it
/// was given them, and whether it samples a depth image where its rows
/// lie. One bool used to stand in for those four and nothing at all for
/// `sampled_depth`, so GetPhysicalDeviceFormatProperties said D16_UNORM
/// was sampled and filtered on every device while CreateImage refused
/// such an image on the V3D; `s8_uint` and `d16_unorm_s8_uint` likewise
/// said they were attachments where CreateRenderPass turns them down
/// without `stored_stencil` and `stored_both`. The query and the refusal
/// now agree. Vulkan 1.0 does require SAMPLED_IMAGE of D16_UNORM, so the
/// V3D is short of conformance here either way: it is short of it visibly
/// now, and the way to close it is for the TMU to learn a depth format.
///
/// Because that driver call gained a parameter and a pointer is the same
/// size whatever it points at, the shape sum behind `_driver.stamp` now
/// reads each call a field points at - how many parameters it takes and
/// the measure of each and of its answer - so a module built against the
/// old call is turned away rather than loaded and called wrongly.
///
/// **A device without anisotropy says 1.** The V3D's
/// `max_sampler_anisotropy` was the library's 16 while
/// `sampler_anisotropy` was false, which promised a program samples it
/// would then not get; Vulkan's required value for a device without the
/// feature is 1, and that is what it says. CreateSampler holds a sampler
/// to the device's own limit instead of the library's cap, so the two
/// cannot disagree again.
///
/// **The core result codes that were missing**, so that a program
/// switching on Vulkan's names finds them: `event_set`, `event_reset`,
/// `error_layer_not_present`, `error_extension_not_present`,
/// `error_incompatible_driver` and `error_unknown`. CreateInstance
/// answers `error_incompatible_driver` for an interface newer than the
/// library's, which is Vulkan's code for it, rather than
/// `error_initialization_failed`.
///
/// **Specialization constants are refused, not dropped.** A pipeline
/// stage carrying them was made with them ignored, which drew or ran
/// something the program had not asked for; it is now
/// `error_feature_not_present`. Only where there are any: a
/// `SpecializationInfo` of no entries specializes nothing in Vulkan, and
/// a program that fills the struct for every stage is not turned away.
///
/// **The core enum values and bit names that were missing**:
/// `ImageLayout.depth_stencil_read_only_optimal`, the rest of
/// VkPipelineStageFlagBits' and VkAccessFlagBits' core bits, and
/// `SHADER_STAGE_GEOMETRY`, whose bit `SHADER_STAGE_ALL_GRAPHICS` had
/// always included without a name for it. CmdClearDepthStencilImage takes
/// a `facet.ImageLayout` like its five sibling commands rather than a bare
/// `u32`; the enum is `enum(u32)`, so no call changes.
/// 81: **a module a real toolchain made is no longer refused at its
/// sixth word.** `OpExtInstImport`, `OpSource`, `OpSourceExtension`,
/// `OpName` and `OpMemberName` say nothing a device runs - an extended
/// instruction set declared, and the names and source strings glslang
/// puts around the instructions - and not one of them was in either
/// opcode list, the library's `facet_profile` or the V3D's. The simplest
/// fragment shader glslc can be given, `ocolor = vcolor;`, imports
/// GLSL.std.450 at its sixth word, so *every* module any real toolchain
/// produces was turned away there, and nothing behind that wall had ever
/// been reached. The five are taken now. `ext_inst`, which is the use of
/// an imported set rather than its declaration, is still absent: a module
/// that calls one of GLSL.std.450's functions is refused for the call,
/// which is the honest answer, and no longer for the import.
///
/// What that buys immediately is evidence rather than a capability.
/// glslc's own 111-word module for the interpolated colour - against the
/// 72 of the hand-written minimal form - now compiles to
/// `qpu.color_fragment`, the program written by hand and drawn on the
/// board, **word for word**, with the same plan: the extra words are read
/// and dropped rather than planned around. It is kept as
/// `driver/v3d/glslc_reference.zig` and `scripts/spirv-check.sh` hands it
/// to Khronos' validator with the other seven reference modules, so this
/// back end is now held against a real compiler's output and not only
/// against facet's own emitter's.
/// 82: **the version encoding is Vulkan's, and so are the four
/// physical-device structures.**
///
/// `makeVersion` was `major << 16 | minor`, carrying the library's own
/// version and revision rather than an interface version. Vulkan packs a
/// version as `variant << 29 | major << 22 | minor << 12 | patch`, so
/// Vulkan's own `VK_API_VERSION_1_0` is 4194304 where facet's
/// `API_VERSION_1_0` was 65536 - and CreateInstance refused anything above
/// `makeVersion(LIBRARY_VERSION, LIBRARY_REVISION)`, 65617 at 1.81. A
/// program that filled `InstanceCreateInfo.api_version` with the constant
/// Vulkan told it to use was therefore turned away at the first call it
/// made, with `error_incompatible_driver`. facet's own default hid it: the
/// field defaults to facet's value, so only a program saying what Vulkan
/// says was hurt.
///
/// `makeApiVersion(variant, major, minor, patch)` and
/// `makeVersion(major, minor, patch)` pack one now, and
/// `apiVersionVariant`, `apiVersionMajor`, `apiVersionMinor` and
/// `apiVersionPatch` take one apart - Vulkan's four macros, with Vulkan's
/// field widths, held to the header's own numbers by a test.
///
/// The comparison in CreateInstance changed with them, and that was the
/// larger of the two faults. It compared the whole word against the
/// library's revision; it now compares the interface's major and minor
/// version against the `API_VERSION_1_0` this library has, leaves the
/// patch out of it - Vulkan asks that an implementation take any patch of
/// a version it supports - and refuses a variant that is not Vulkan's 0.
/// What the old comparison answered was a function of the library's
/// revision and not of the interface asked for: every Vulkan-shaped
/// version number, 1.0 among them, sat above a ceiling of 65617, so all
/// of them were refused together and raising the revision moved the
/// ceiling without ever reaching one of them.
///
/// **The structures.** `PhysicalDeviceLimits` carried 26 fields of this
/// library's own choosing where Vulkan has 106. `PhysicalDeviceFeatures`
/// carried 49 Zig `bool`s where Vulkan has 55 `VkBool32`, which is 49
/// bytes against 220. `PhysicalDeviceProperties` carried five members
/// where Vulkan has nine, with no `pipelineCacheUUID` and no
/// `sparseProperties`, and `VkPhysicalDeviceSparseProperties` had no
/// counterpart at all. A program written against Vulkan's own headers and
/// bound to this library's jump table therefore read a different field
/// from the one it named, in three structures out of four, and nothing
/// said so: the shapes agreed on their first member and diverged after it.
///
/// All four are Vulkan's now - member for member, in Vulkan's order, with
/// Vulkan's types. `Bool32 = u32` with `TRUE` and `FALSE` rather than
/// Zig's `bool`, `UUID_SIZE`, `MAX_PHYSICAL_DEVICE_NAME_SIZE` 256 rather
/// than 64, and the `SAMPLE_COUNT_*` bits this library had none of at all.
/// `_driver.cacheUuid` fills `pipelineCacheUUID` from the driver stamp, so
/// a cache one build wrote is not taken up by another.
/// `scripts/vulkan-struct-check.sh` holds the four against the installed
/// `vulkan_core.h`, which is the registry's own output, and the build's
/// own gate is the test block in sdk/libs/facet/facet.zig, which pins the
/// member counts and the sizes without needing a header to be installed.
///
/// They are not *byte* for byte, and cannot be. sdk/sdk.zig forbids an
/// 8-byte-aligned extern struct anywhere in this SDK, because the Xtensa
/// compiler moves the stack pointer by exactly the bytes of a call's stack
/// arguments and an odd count would leave the callee 4 bytes off an
/// 8-byte boundary. So the nine 64-bit limits are `u64 align(4)`, this
/// SDK's house style, and the structure is 492 bytes against Vulkan's
/// 504. Features, at 220, and SparseProperties, at 20, are identical.
///
/// The 49 capability bits the features structure used to carry were never
/// Vulkan's and are not lost: they are `_instance.Capabilities` now, which
/// is what the library's own code asks, and
/// `instance/getphysicaldevicefeatures.zig` maps them onto Vulkan's 55
/// with a reason written against each. Filling them honestly turned up two
/// things worth knowing. Vulkan 1.0 requires exactly one of the 55 -
/// `robustBufferAccess`, unless an implementation advertises
/// `VK_KHR_portability_subset`, which this one does not - and a feature
/// reported false *mandates* the matching Unsupported limit value rather
/// than merely permitting it. That is why `tessellationShader` false puts
/// all eight tessellation limits at 0 and `samplerAnisotropy` false puts
/// `maxSamplerAnisotropy` at 1. The ninety-odd numbers both devices agree
/// on sit in `_instance.limits`, with the V3D overriding about eighteen of
/// them downward, so the two cannot drift apart unnoticed.
///
/// What the reshape was for was to make the shortfalls countable, and
/// src/disk/libs/facet/tests/vulkan_limits.zig counts them: Vulkan 1.0's
/// required value for every one of the 106, the feature each one hangs
/// on, and the number the cores do not meet - eighteen, pinned, and
/// accounted for item by item against docs/facet-vulkan10.md.
///
/// 83: **a generated shader on the cores draws every sampler, instead of
/// painting magenta for the ones a `Sampling` cannot say.**
///
/// 1.79 put the filtering of a generated shader in the bound sampler,
/// because that is where Vulkan puts it and SPIR-V has nowhere to carry
/// what a shader asked for. `texture.samplingOf` collapses a sampler into
/// the three fields a `Sampling` has - a format, one filter, one of two
/// wraps - and answers null for a different filter each way, a different
/// wrap each way, linear mipmapping, a lod bias, a lod clamp, anisotropy
/// above 1, a comparison, unnormalized coordinates, and three of the five
/// wraps. On null **both** devices dropped the texture and painted
/// `shader.missing`, 0xFFFF00FF, which is magenta: a wrong colour on
/// purpose, so that one pipeline could not be drawn two plausible ways
/// depending on which device took it.
///
/// It cost more than it was worth on the cores, because the cores can
/// already sample through the whole of a sampler: `texture.sampleBy` is
/// what the fixed form `shader.texturedBy` calls, and it does the levels
/// mixed, a bias and a clamp on them, mirrored and bordered edges,
/// anisotropy and unnormalized coordinates. So a program reaching a
/// generated pipeline through any sampler of depth drew magenta on a
/// device that would have drawn it correctly through a fixed form.
///
/// `ir.zig` carries the sampler now. Where `samplingOf` answers, the fast
/// path is unchanged and still samples a whole quad at a time; where it
/// does not, `sampleThrough` takes the sampler a pixel at a time through
/// `sampleBy`, with the quad's own steps for how fast the coordinates
/// change, as a GPU takes them. A test holds the generated function
/// against `texturedBy` bit for bit over eleven such samplers, which is
/// the agreement that matters: one sampler draws one thing on this device
/// whichever path takes it.
///
/// The sampler is carried **untouched**, comparison included. A graph's
/// `sample` is an ordinary sample with no reference operand - this IR has
/// no Dref operation - so a sampler with `compare` set compares against
/// 0. Vulkan leaves that undefined, since it forbids a `compareEnable`
/// sampler to anything but an `OpImage*Dref*`, and it is already what
/// `texturedBy` does with such a sampler beside a form that is not a
/// shadow form. Clearing the comparison would have drawn a tidier colour
/// and made the two paths of one device disagree, which is the one thing
/// worth avoiding here.
///
/// **The V3D still paints magenta for those samplers**, its TMU state
/// having no word for them, so one pipeline is now drawn right on the
/// cores and wrong there. That is deliberate and it is loud: magenta is
/// not a plausible picture, so it cannot be taken for the other device's
/// answer, which is what two plausible pictures would have been. Item 54
/// of docs/facet-vulkan10.md is that half - a QPU program that reads the
/// bound sampler - and closing it ends the difference.
///
/// 84: **sixteen vertex bindings and sixteen attributes, which is the
/// floor Vulkan puts under both.**
///
/// `maxVertexInputBindings` and `maxVertexInputAttributes` were 4 and 8
/// against a required 16 apiece, and only an implementation advertising
/// `VK_KHR_portability_subset` may report fewer, which this is not. A
/// pipeline asking for a fifth binding or a ninth attribute was turned
/// away with `error_feature_not_present`. Item 18 of
/// docs/facet-vulkan10.md.
///
/// The two constants in `instance/_instance.zig` are the change. Every
/// array they size grew with them - `Pipeline.bindings` and
/// `Pipeline.attributes` in the plan, `_vertices.Bound.vertex_buffers` in
/// the record of what a draw was bound with, the same field in each
/// driver's player, and the array `CmdBindVertexBuffers` copies through -
/// and every refusal already read the constants rather than a literal.
/// About 224 bytes a pipeline and 192 a bound state.
///
/// Nothing else needed touching, for two reasons worth writing down. The
/// cores' fetch, `_vertices.readInputs`, was already general: it loops
/// `attribute_count` and indexes the two arrays, and the per-vertex input
/// block is sized `vertices * locations` out of a scratch allocation that
/// grows on demand, so the array was the only cap. And the V3D fetches no
/// Vulkan attribute at all - the vertex stage runs on the cores for both
/// devices and the hardware takes a stream already transformed, so the
/// "attributes" in its shader record are the position and the varyings.
///
/// The test draws with all sixteen: location 0 the position from binding
/// 0, locations 1 to 15 each from a binding of its own and each carrying
/// its own location's number, and a vertex function that sends the
/// triangle past the far plane unless every one arrived. Then the last
/// value is made wrong and the triangle has to vanish, because a test
/// that only checks the triangle is there would pass on a library that
/// read eight attributes and left the rest at (0, 0, 0, 1).
///
/// `tests/vulkan_limits.zig` counts sixteen shortfalls now where it
/// counted eighteen, which is how this revision is held: the number is
/// pinned and the file says which item each remaining one belongs to.
///
/// 85: **one set layout holds twelve dynamic buffer descriptors, and the
/// two limits report Vulkan's own eight and four.**
///
/// `shader.MAX_DYNAMIC_OFFSETS` was 2 and CreateDescriptorSetLayout
/// refused the third dynamic buffer descriptor of a set, whatever the
/// other three sets held. The reasoning written beside the constant was
/// that four sets of two is the eight a pipeline layout may hold - which
/// is true of a layout and false of a set. Vulkan's two limits,
/// `maxDescriptorSetUniformBuffersDynamic` (at least 8) and
/// `maxDescriptorSetStorageBuffersDynamic` (at least 4), are per layout
/// and put no limit on one set, so a program is entitled to spend all
/// twelve on a single set layout and facet turned that layout away. Item
/// 19 of docs/facet-vulkan10.md.
///
/// Twelve now, which is those two added together: a layout within
/// Vulkan's floor fits in one set however it spreads them. The two limits
/// report 8 and 4 rather than the constant. The library in fact takes
/// twelve in *each* of its four sets, 48 over a layout, but 48 would be a
/// promise it cannot keep - a layout may put all 48 in one set, and a set
/// holds twelve - so what is reported is the pair that is true of every
/// arrangement, which is Vulkan's own.
///
/// `Resources.offsets` is `[MAX_SETS][12]u32`, 192 bytes where two a set
/// was 32, so `Resources` goes from about 200 bytes to about 360. The
/// cores copy it into the frame's arena once for each draw whose bindings
/// changed, which is the cost the constant was held at 2 for. The 1.43
/// measurement of four a set - FacetMany at 11.61 and 11.62 ms against
/// 11.18 to 11.58 ms with two, about 2 per cent of the mean and less than
/// that test's drift between batches - never separated the copy from the
/// noise, and a conformance floor is not a thing to trade against it
/// either way.
///
/// Two tests moved with it. The array-binding test asked for
/// `MAX_DYNAMIC_OFFSETS` elements where what it tests is an array of four
/// - its shader reads four and checks the fifth is absent - so it says
/// four now and no longer moves when the cap does. And the dynamic-offset
/// test makes the layout Vulkan entitles a program to, 8 uniform and 4
/// storage in one set, allocates a set from it and reads back that all
/// twelve slots were numbered 1 to 12: with the old cap the last ten said
/// "not shifted" instead.
///
/// 86: **1D images, which are textures of one row.**
///
/// `shapeFor` refused any `image_type` but `2d` and `3d` in one line, so
/// facet had no 1D images at all, `maxImageDimension1D` read 0 against a
/// required 4096, and no feature of Vulkan 1.0 makes them optional. The
/// mandatory format tables are scoped "for every VkImageType unless
/// otherwise noted", and only the depth/stencil and compressed tables are
/// noted, so every mandatory colour format failed its table for 1D. Item
/// 21 of docs/facet-vulkan10.md.
///
/// A 1D image is a texture one row high. That is not a shortcut: the
/// layout this library keeps halves the longer side alone and allows as
/// many levels as halving it gives (`texture.Sizes.of`), which comes to
/// floor(log2(width)) + 1 for a texture of height 1 - Vulkan's own rule
/// for a 1D image. So the levels, the layers, the copies, the memory
/// requirements and the sampling are the ones every texture already has,
/// and `max_image_dimension_1d` is the 2D width, 8192.
///
/// What had to be said is which image is which. `Image.line` tells a 1D
/// image from a 2D image one row high, because Vulkan makes them
/// different images however alike their texels lie: the 1D view types are
/// the one's and the 2D view types are the other's, and each refuses the
/// other's. `ImageViewType` gained `1d_array` at 4, which Vulkan has and
/// this enum was missing. A 1D image is held to a height and a depth of
/// 1, and `IMAGE_CREATE_CUBE_COMPATIBLE` is refused for one.
///
/// GetPhysicalDeviceImageFormatProperties shaped its probe image with
/// height = width, so it would have gone on refusing 1D images after they
/// existed and the limit would have been a number with nothing behind it.
/// It shapes one row now and answers from `max_image_dimension_1d`.
///
/// The test writes eight texels in through CmdCopyBufferToImage and reads
/// them back out through CmdCopyImageToBuffer, then reads the view's own
/// texture texel by texel and samples across the middle of each; it holds
/// the four view types a 1D image refuses and the two a 2D image refuses,
/// the levels of a 1D image with several, a 1D array and its view type,
/// and the four shapes that are not 1D images. facetprobe, which asserted
/// "a 1D image refused", asserts the shape and the view rules instead.
///
/// 87: **Sampling at a constant texel offset, on the cores.**
///
/// Vulkan requires `minTexelOffset` at most -8 and `maxTexelOffset` at
/// least 7 of every implementation, with no feature to gate them, because
/// SPIR-V's `ConstOffset` image operand needs no capability. facet
/// reported 0 at both ends and had neither the operand nor the offset.
/// Item 28 of docs/facet-vulkan10.md.
///
/// `spirv.look` had never read an operand word out of
/// `OpImageSampleImplicitLod`: it took the four-operand form and refused
/// anything longer as `truncated_instruction`, so a module carrying
/// ConstOffset was turned away for its length rather than for the
/// operand. It decodes the image-operands mask now, bit by bit, counting
/// the ids each bit brings - two for Grad - holding every one against the
/// id bound, and refusing a bit the profile does not list with a fault of
/// its own, `image_operand_refused`. That fault sits after `too_many_ids`
/// so `malformed()` keeps it in the *unsupported* tier: an operand this
/// device will not take is not a broken module.
///
/// The offset is an instruction operand and not sampler state, which is
/// what SPIR-V makes it. `texture.Point.offset` sits beside `reference`,
/// two axes because the IR samples 2D only, and `sampledAt` adds it to
/// the floored texel coordinates before the wrap: in the bilinear branch
/// the offset moves `left` and `top` while the fractions are still taken
/// from the untouched coordinate, so a half-texel sample one texel over
/// is still a half-texel sample. `ir.sampleOffset`/`sampleOffsetBy` carry
/// it, and `@compileError` outside -8 to 7 naming the two limits.
///
/// The V3D refuses it rather than getting it wrong. The QPUs take no
/// offset, so `compile.profile` does not list the bit and
/// `vkCreateGraphicsPipelines` answers `error_feature_not_present` - at
/// pipeline creation, where a program can still do something about it,
/// not at draw time. The device's two limits are *derived* from
/// `profile.takesImageOperand(.const_offset)` rather than written down, so
/// they cannot drift from what the compiler accepts, and facetprobe holds
/// a device that offsets to -8 and 7 and one that does not to 0 at both
/// ends.
///
/// The words are held against Khronos' own tools:
/// tests/spirv_reference.zig gained `min_offset`, hand-written assembly
/// through `spirv-as` and clean under `spirv-val --target-env vulkan1.0`,
/// and the IR's emitted module is compared to it word for word. Ten
/// offsets are sampled through both paths - a sampler
/// `texture.samplingOf` collapses and a `mirrored_repeat` one it cannot -
/// and four patched operand masks each come back refused and not
/// malformed.
///
/// One defect fell out of it, item 82. `CreateShaderModule` did
/// `@ptrCast(@alignCast(info.code))` before reading `magic`, and
/// `@alignCast` *panics* in a safe build when the pointer is not already
/// aligned - so the call that exists to refuse memory that is not a
/// `shader.Code` aborted inside the library for the one kind of garbage
/// that is 4-aligned, which a word array often is. It checks
/// `@intFromPtr(info.code) % @alignOf(shader.Code)` and answers
/// `error_invalid_shader_nv` now. Eight is what this API asks of that
/// pointer: it points at a struct holding a pointer, not at Vulkan's
/// `pCode`, which is only ever read as `[]const u32` behind
/// `Spirv.words`.
///
/// 88: **Two pipeline-statistics counters that did not count.**
///
/// Found while scoping item 61, and silent because the only tests of
/// these counters were of the plumbing - which counter lands in which
/// slot of a packed result, and that a counter saturates - never of a
/// value a real draw produces. Item 83 of docs/facet-vulkan10.md.
///
/// `driver/cpu/_draw.zig` returned at its first line on
/// `pipeline.draws_nothing`, which is set for `rasterizer_discard_enable`
/// and for a `cull_mode` of `CULL_MODE_FRONT_AND_BACK`, and every
/// `_query.add` in the function is below that line. So
/// `INPUT_ASSEMBLY_VERTICES`, `INPUT_ASSEMBLY_PRIMITIVES` and
/// `VERTEX_SHADER_INVOCATIONS` all read 0 for such a draw. Vulkan's one
/// licence to leave a counter alone here covers the clipping pair alone:
/// "if rasterizerDiscardEnable is enabled, the clipping input and output
/// primitives counters may not be incremented". Input assembly and the
/// vertex stage are before rasterisation and did their work. The bail is
/// below the three counters now, which leaves the clipping pair at zero,
/// as that sentence allows.
///
/// The vertex function is still not run for such a draw, and that is
/// honest only because `vertex_pipeline_stores_and_atomics` is false on
/// both devices: a vertex function writes its outputs and nothing else,
/// and the outputs of a draw that rasterises nothing cannot be read. The
/// day a device claims that feature this has to run the stage, which is
/// said beside the bail and not only in the item.
///
/// `INPUT_ASSEMBLY_PRIMITIVES` was `corner_count / 3` whatever the
/// topology, but `_vertices.assemble` writes one corner for a point, two
/// for a line and three for a triangle: a point list of twelve counted
/// four primitives and a line list of six lines counted four. Only the
/// triangle topologies were right, and the one test that checked a value
/// drew a triangle list. `_vertices.cornersPerPrimitive` is the divisor
/// now - one, two, three, or a patch's control points - and it is held
/// against `mostCorners`, the same rule counted the other way round.
///
/// A new test draws the same twelve vertices under five topologies and
/// under both draws-nothing pipelines and reads all six counters. Putting
/// either defect back makes it fail: `expected 12, found 4` for the
/// divisor, `expected 24, found 0` for the bail.
///
/// One thing beside them is left unsettled and written down rather than
/// guessed: `CLIPPING_PRIMITIVES` is wired to a count taken after face
/// culling, where Vulkan counts what the *clipping* stage output, and
/// whether a culled triangle must be counted turns on a clause the
/// queries chapter does not disambiguate. Item 83 has the text and what
/// would settle it.
///
/// 89: **The sample mask, which at one sample a pixel is one bit.**
///
/// `PhysicalDeviceLimits.max_sample_mask_words` was 0 against Vulkan's
/// required 1, and `PipelineMultisampleStateCreateInfo.sample_mask` was a
/// field nothing read. The first of item 61's eight rows, and the only one
/// of them needing no new sample: Vulkan reads
/// ceil(rasterization_samples / 32) words of the mask and ignores the bits
/// above the sample count, so with one sample a pixel the mask is bit 0
/// alone. Honouring it is complete and not a stepping stone - a pipeline
/// whose mask clears bit 0 covers no sample and draws nothing, one that
/// sets it draws as before, and a null pointer is every sample covered,
/// which Vulkan says in as many words.
///
/// Where the suppression goes is the whole of the care this needed. The
/// mask is applied *after* rasterisation, so such a draw is **not**
/// `draws_nothing`: the primitive was assembled, the vertex stage ran, and
/// it reached primitive clipping and came out of it, so
/// `INPUT_ASSEMBLY_VERTICES`, `INPUT_ASSEMBLY_PRIMITIVES`,
/// `VERTEX_SHADER_INVOCATIONS`, `CLIPPING_INVOCATIONS` and
/// `CLIPPING_PRIMITIVES` are all owed and only
/// `FRAGMENT_SHADER_INVOCATIONS` goes to zero - which is 1.88's lesson
/// applied before it could be repeated. On the cores the triangle is
/// projected, culled and counted and then dropped, in
/// `raster/batched.zig`'s `SetUp.one`: one test a triangle, nothing a
/// pixel, nothing allocated. `State.sample_mask` keeps the whole word
/// rather than a bool, because those are the per-sample bits a 4x walk
/// will read. On the V3D the draw returns, and that is exact rather than a
/// shortcut because that device reports `pipeline_statistics_queries =
/// false` - there is no counter there for a masked-off draw to owe.
///
/// The test asks for one triangle under six mask words and reads all six
/// counters each time. `0x00000002` and `0xFFFFFFFE` draw nothing, which
/// proves the bits above bit 0 are ignored rather than ORed in; `null`,
/// `0x1` and `0xFFFFFFFF` draw. Three ways of getting it wrong each make
/// it fail: not reading the mask gives `expected 0, found 2016`; setting
/// `draws_nothing` instead trips the assertion that it is not set; and
/// doing that with the assertion removed gives `expected 1, found 0` on
/// the clipping counter.
///
/// One count was already wrong beside it. `_instance.zig` said "Vulkan
/// requires the 4 bit on six of them, so this is six shortfalls", where
/// *seven* of the sample-count masks fall short:
/// `framebufferNoAttachmentsSampleCounts` wants 1|4 like the other three
/// framebuffer masks, not the 1 bit alone. The two that are met are the
/// integer sampled-image mask and the storage-image mask, the latter only
/// while `shader_storage_image_multisample` is false. The pin in
/// tests/vulkan_limits.zig is 10 now - item 17's two, item 22's one, and
/// seven of this item.
///
/// 90: **Sixty-four varyings on the cores, which is both ends of Vulkan's
/// pair.**
///
/// `maxVertexOutputComponents` and `maxFragmentInputComponents` were both
/// 8 against a required 64 - the largest single entry in the pinned
/// shortfall and two of its rows. Item 17 of docs/facet-vulkan10.md, the
/// cores' half of two.
///
/// The number was written in five uncoupled places: this library's limits
/// table, the cores' rasterizer, the vertex widening path, `ir.zig`'s
/// comptime bound and the V3D's QPU ceiling, with nothing tying them
/// together. Four of them read `shader.MAX_VARYINGS` now, in the SDK
/// beside `MAX_SETS`; the fifth is the V3D's and stays its own, because
/// it is that device's compiler's cap. (This said "a real ceiling" until
/// 1.91, which Mesa shows it is not: see 91.)
///
/// `most_stride` in `driver/_vertices.zig` was the one way this could
/// have shipped looking done, and it was worse than it looked: a bare 64
/// is 4 + 60, four short of the 64 reported, and `widen` answers an
/// over-wide stride with an all-zero `Wide` - a draw of points or lines
/// that draws *nothing* and says nothing, on both devices, since that
/// file is shared. It is `4 + shader.MAX_VARYINGS` now.
///
/// The clip path is bucketed, because it is the one place a vertex's
/// varyings are a comptime array: cutting a triangle costs what the array
/// is wide whatever the draw carries, so widening it to 64 outright would
/// have charged a two-varying draw about 11 KB of copying a cut triangle
/// against about 1.9 KB. `Clip` is an enum of 8, 16, 32 and 64, chosen
/// once a draw and dispatched by an `inline` switch into `cutUp`, so
/// every draw written before this fits the narrowest bucket and pays what
/// it paid then. Nothing else in the rasterizer needed bucketing: the
/// per-triangle planes and the per-vertex outputs are sized at run time
/// from the pipeline's own count, and the tiles hold no varyings at all.
///
/// The test is the point. A vertex function writes varying *i* as *i + 1*
/// at every corner, so each interpolates to exactly *i + 1* over the
/// triangle whatever the perspective and whatever the clipper does; the
/// fragment function reads all 64 back through `shader.Rows(65)` and
/// paints green only where every one is right. The picture is the
/// assertion. Three draws reach three paths with all 64 live: whole,
/// crossing the near plane - the only way into the clipper and the only
/// draw picking the widest bucket - and a line list, the only way into
/// `widen` and so to the `most_stride` guard. The clipped case also
/// asserts more primitives came out of clipping than went in, so the test
/// knows it went through the clipper rather than past it.
///
/// The V3D reports 8, read off `compile.most_varyings` the way item 28
/// reads the texel offsets off its profile twelve lines above. Ten usable
/// registers hold eight varyings and the four floats a program needs of
/// its own, and the vertex programs are pregenerated, one a count. Without
/// those two lines this device would have inherited 64 and refused every
/// pipeline above 8 at creation while advertising it took them.
/// `_play.zig`'s index into that table is bounded too, since the cores'
/// number now exceeds its length.
///
/// Raising the IR's bound made the V3D's own refusal testable for the
/// first time: `Error.Varyings` had no test among `compile.zig`'s twenty,
/// because a nine-varying graph could not be built while `ir.zig` refused
/// one at comptime. There is a twelve-varying graph now, refused as
/// `Error.Varyings`, whose words `spirv.look` accepts - the device
/// refusing a module, not the words being wrong.
///
/// One thing was found and left: `spirv.look` writes the same number to
/// `Seen.input_locations` and `Seen.output_locations`, which are
/// documented as two. Nothing reads either, and tests/ir.zig asserts they
/// are equal with the reason beside it rather than asserting what they
/// ought to be. Item 84.
///
/// The pin in tests/vulkan_limits.zig is 8: item 22's one row and item
/// 61's seven.
///
/// 91: **Framebuffers of 256 layers on the cores, played as Mesa's lavapipe
/// plays them.**
///
/// `maxFramebufferLayers` was 1 against a required 256, and
/// CreateFramebuffer refused any other number. Item 22 of
/// docs/facet-vulkan10.md, the cores' half of two, and the first item done
/// as a port: the design is lavapipe's
/// (src/gallium/frontends/lavapipe/lvp_execute.c, Mesa cbf692da) and the
/// numbers are v3dv's.
///
/// Nothing in Vulkan 1.0 picks a layer but a geometry shader's `Layer`, and
/// no device here has a geometry stage, so a pass draws into the first
/// layer and clears all of them. lavapipe makes each attachment's surface
/// over the framebuffer's layers from the view's base
/// (`handle_begin_rendering`), clears every one for a CLEAR load op
/// (`render_clear`), and clears a `VkClearRect`'s `[baseArrayLayer,
/// baseArrayLayer + layerCount)` from that base (`handle_clear_attachments`
/// over `clear_attachment_layers`). facet does the same: the first layer in
/// the tiles as before, and the layers past it straight into the image's
/// rows (`clearLayers` and `clearRectangle`, driver/cpu/_play.zig), through
/// the packing a tile is stored with (`raster.fillSurface`, `fillDepth`,
/// `fillStencil`), so a 565 layer is dithered exactly as the first and a
/// test holds the two to the same bytes.
///
/// To have layers at all, an image kept in rows - a colour attachment, an
/// input attachment, an image a transfer alone touches - and a depth
/// attachment never sampled may have them in optimal tiling, a layer's rows
/// after the one before. Every path that read a layer already went through
/// `rowsAt` and took them unchanged; a swapchain image says its one layer's
/// size too. A 3D image is still a function's alone, a slice being drawn
/// into through a 2D view of it, which is Vulkan 1.1's. CreateFramebuffer
/// takes 1 to the device's own limit and refuses a view of fewer layers than
/// the framebuffer has, which would have cleared past the image's last.
///
/// Two things were already wrong. `surfaceOf` ignored the colour view's
/// `base_layer`, so what drew into a view of the second layer would have
/// gone into the first: unreachable while no colour image had a second
/// layer, and invisible to every test this item invites except a draw read
/// back from both layers, which is the one written. And CmdClearAttachments
/// dropped `ClearRect`'s layer fields, so a rectangle of the second layer
/// alone would have cleared the first.
///
/// The V3D reports 1. Its render list is played once a frame, and v3dv's
/// once a layer (`cmd_buffer_emit_render_pass_layer_rcl`,
/// src/broadcom/vulkan/v3dvx_cmd_buffer.c) is the port that number waits
/// on, sized in item 22. What it does since 1.91 is begin at the layer and
/// the level a view names, as v3dv adds `v3dv_layer_offset` to every load
/// and store: until now it drew a colour frame, and stored a kept depth or
/// stencil, at the image's first byte with the first level's pitch,
/// whatever the view said - although depth views have named a layer since
/// 1.58 and a level since 1.63. The cache ranges either side of the job
/// follow the same offset. Compiled for the board, not yet run on it.
///
/// Mesa corrects 1.90 as well: v3dv carries 64 varyings on this same V3D
/// 7.1 (`v3dv_device.c`), so the V3D's 8 are this library's QPU code -
/// every varying held in a register, the programs pregenerated - and not
/// the hardware's ceiling 1.90 called them. The comments say so now, and
/// item 17 names the port: Mesa's compiler stores each vertex output into
/// the VPM as it is made (`vir_STVPMV`, src/broadcom/compiler).
///
/// The pin in tests/vulkan_limits.zig is 7, all of them item 61's.
///
/// 92: **The clipping counters counted as llvmpipe counts them, and a cull
/// of every face that culls no line and no point.**
///
/// Item 83 of docs/facet-vulkan10.md left one question open: whether a
/// back-face-culled triangle owes `CLIPPING_PRIMITIVES`, which the
/// specification's one sentence on it leaves to a reading. Mesa had already
/// answered it. llvmpipe counts `c_primitives` at the top of
/// lp_setup_tri.c's `triangle_cw`, `triangle_ccw` and `triangle_both`,
/// before the face is culled or the area worked out, and once at the top of
/// `try_setup_line` and of a point's setup; gallium's draw module counts
/// `c_invocations` as the primitives handed to its clip stage, decomposed
/// by kind (`draw_stats_clipper_primitives`, draw_context.c), after the
/// vertex, tessellation and geometry stages and before anything is culled.
/// facet now does both: `stats.pieces` counts each triangle the clipper
/// lets through to setup, whole or a piece of one it cut, before setup can
/// drop it, and `stats.clipped` is those pieces with the rectangle a line
/// or a point is widened into counted once; the draw counts what goes into
/// clipping from its primitives - input assembly's, or the evaluation's
/// under tessellation.
///
/// Four counts were wrong, and the open question was only the first. A
/// culled triangle, one with no area and one covering no pixel's centre
/// counted nothing out of clipping. A line or a point counted twice going
/// in and twice coming out, being two triangles to the rasterizer, and a
/// triangle drawn as its edges six times going in. A cull of every face
/// counted nothing into clipping, and 1.88 called that the specification's
/// licence, which is for `rasterizer_discard_enable` alone; the draw module
/// counts those primitives in, and setup's `triangle_noop` lets none out,
/// as here (`Pipeline.culls_everything`). And a tessellated draw that drew
/// nothing ran neither tessellation function, so counted neither stage.
///
/// One was not a counter at all: `CULL_MODE_FRONT_AND_BACK` drew no line
/// and no point. A line or a point has no face, Vulkan culls polygons, and
/// llvmpipe's `triangle_noop` stands in for its triangle function and for
/// nothing else; such a pipeline is no longer `draws_nothing` unless what
/// it draws is triangles.
///
/// Where facet and llvmpipe still differ, both are inside the
/// specification's "zero or more" for a primitive with no sample inside: a
/// triangle wholly outside the view is rejected at the view's side here and
/// at llvmpipe's guard band there (lp_context.c turns the draw module's
/// guard band on), and llvmpipe itself counts a culled triangle when its
/// setup culls it and not when the draw module's cull stage does, which it
/// runs for a draw that needs clipping. facet counts it in both cases.
///
/// A test draws each case and reads both counters: a culled triangle, one
/// of no area, one between four pixels' centres and one wholly outside; a
/// polygon drawn as its edges and as its corners, one face culled; a line
/// cut at the near plane and a point behind it; lines and points under a
/// cull of every face; and a tessellated patch drawn, culled whole and
/// discarded. Putting any of the eight changes back fails it, among them
/// `expected 12, found 24` for a line counted twice, `expected 8, found 0`
/// for the cull counted as a discard, and `expected 1, found 0` for a
/// culled triangle.
///
/// 93: **A timestamp pool made on a machine without timer.device.**
///
/// Item 45 of docs/facet-vulkan10.md. CreateQueryPool refused a timestamp
/// pool wherever the library had no clock, and Vulkan has no refusal of a
/// kind of pool: vk.xml gives `vkCreateQueryPool` no error but memory's
/// (and, later, `VK_ERROR_UNKNOWN` and `VK_ERROR_VALIDATION_FAILED`). A
/// device says it cannot time things through its queue family's
/// `timestampValidBits` of 0, which facet already said, and the pool is
/// made now.
///
/// A timestamp written into it all the same, which is invalid usage on
/// such a queue (VUID-vkCmdWriteTimestamp-timestampValidBits-00829), is 0
/// and available, as `_queries.stamped` already had it: the specification
/// says the bits outside the valid range are zeros, and with none valid
/// that is every bit. The item asked for the query left unavailable
/// instead, which would leave a `QUERY_RESULT_WAIT` read waiting for ever,
/// and said `stamped` already did that, which it never did.
///
/// `timestamp_compute_and_graphics` stayed true without a clock, beside
/// timestamp bits of 0, and Vulkan's true promises at least 36 of them on
/// every graphics and compute queue: it is cleared with them.
///
/// The host has no timer.device, so the test runs there: the pool is
/// made, a timestamp written into it reads 0 without waiting, and the
/// limit reads false. Each of four changes put back fails it alone:
/// `expected .success, found .error_feature_not_present` for the refusal,
/// `expected 0, found 1` for the limit left true and for a value other
/// than 0, and `expected .success, found .not_ready` for the query left
/// unavailable.
///
/// 94: **A view of both planes of a sampled depth+stencil image.**
///
/// Item 44 of docs/facet-vulkan10.md. CreateImageView refused a view
/// naming both aspects of a `d16_unorm_s8_uint` image made SAMPLED or
/// INPUT_ATTACHMENT, so an image that was both a pass's depth/stencil
/// attachment and a shadow map had no view of both its planes to give a
/// framebuffer. Vulkan allows one ("can include both", resources.adoc),
/// keeps it out of descriptors (VUID-VkDescriptorImageInfo-imageView-01976),
/// and has an attachment draw into both planes whatever its view names.
/// The view is made now, and its texture is the depth: what lavapipe's
/// sampler view of both reads, `lvp_create_samplerview` taking the stencil
/// for the stencil alone. The cores drew into both planes already, from the
/// image rather than the view (`_play.planeAt`), so nothing changed there.
///
/// Both aspects of a format holding one plane alone are still refused:
/// they name a plane it has not got.
///
/// A test makes the view, finds its texture the depth plane, and clears
/// both planes through it as a pass's attachment, reading each back in two
/// tiles. The test of the refusals that stay had never reached the aspect:
/// a `2d` view of all three layers of its image is refused for its layers
/// first, `layer_count` being `REMAINING` unless it is given, so it names
/// one layer now. Each of three changes put back fails it alone:
/// `expected .success, found .error_format_not_supported` for the
/// refusal, `expected .d16, found .r8` for the stencil taken for both, and
/// `expected .error_format_not_supported, found .success` for both taken
/// of a format with one plane.
///
/// 95: **`spirv.Seen` no longer claims to count a module's locations.**
///
/// Item 84 of docs/facet-vulkan10.md. `Seen.input_locations` and
/// `output_locations` were documented as the largest `Location` on an
/// input and on an output, and `look` wrote the largest of any to both,
/// not telling one side from the other; nothing read either. Counting them
/// as documented means matching a decoration's target to its variable's
/// storage class. The V3D's back end already does that, with its own table
/// of locations by id read beside each variable (driver/v3d/compile.zig),
/// and Mesa does it in the translation: `var_decoration_cb` applies a
/// `Location` with the variable's mode beside it (vtn_variables.c:1705),
/// and `nir_shader_gather_info` sets `inputs_read` and `outputs_written`
/// from what was translated (nir_gather_info.c `set_io_mask`). So the two
/// fields are gone rather than mended, and
/// all `look` reads of a `Location` is that its literal is there: a
/// decoration cut short before it is `truncated_instruction`, as it was,
/// and a test says so now. Taking that check out fails it, `expected
/// .truncated_instruction, found .bad_word_count`: the literal's place is
/// read as the next instruction.
///
/// tests/ir.zig asserted the two were equal, with the reason beside it;
/// it asserts the widest graph's sixteen inputs and one output instead.
///
/// 96: **The seven sample-count masks say one sample and four, held to
/// what a device draws, and the three optional multisample features no
/// longer follow the capability.**
///
/// Step S1 of item 61 of docs/facet-vulkan10.md. `_instance.limits` says
/// 1|4 in the seven masks Vulkan asks the 4 bit of, as v3dv does on this
/// GPU (`supported_sample_counts`, v3dv_device.c) and lavapipe on the
/// cores with 8 beside it. `narrowSampleCounts`, run after each driver's
/// describe, holds the seven to the 1 bit on a device without
/// `can.multisampling`, which is every device still. It holds the
/// no-attachments mask to it on every device until such a subpass may be
/// made (item 43), and a bit a driver cleared stays clear. What any device
/// reports is unchanged.
///
/// `sample_rate_shading`, `alpha_to_one` and `variable_multisample_rate`
/// were `of(can.multisampling)`, so all three would have been claimed the
/// day a device drew four samples. They are optional, and Vulkan's three
/// interpolation-offset limits come with the first. They are false now
/// whatever the device draws: both Mesa drivers have the first two, and
/// they are a port of their own after item 61.
///
/// A test reads the masks through the API, describes the cores again as a
/// device with the capability, and runs the narrowing over the V3D's
/// zeros, which only the board can describe. Each of six changes put back
/// fails it:
/// - describing without the narrowing, which also gives `expected 7,
///   found 0` in the limits pin;
/// - leaving the no-attachments mask or the sampled stencil mask
///   unnarrowed, which also gives `expected 7, found 6` there;
/// - setting a mask rather than ANDing it, which fails on the V3D's zeros
///   alone;
/// - tying either feature to the capability again, `expected 0, found 1`.
///
/// 97: **A BC1 or BC4 image with a full chain of levels no longer
/// overflows its layout, and no compressed image is 1D.**
///
/// `texture.Level.of` worked out `row_gap` - the bits between a row's low
/// two and its others, for the wrapping walk over texels of `shift`
/// bytes - for every format. A block of 8 bytes is narrower than the 16
/// texels the gap counts in, so for a level 4 texels across or narrower
/// it underflowed. CreateImage of such an image, and the format query,
/// whose largest image has every level, panicked with `integer overflow`.
/// Nothing reads the gap of a compressed level, which is read a block at a
/// time (`blockAt`), so it is 0 there now.
///
/// A 1D image of a compressed format, made since 1.86, is refused now, as
/// lavapipe and v3dv refuse it (`lvp_get_image_format_properties`,
/// `v3dv_get_image_format_properties`). Its blocks are four rows high, and
/// Vulkan scopes the compressed format tables away from 1D. ETC2 and EAC,
/// unpacked as they are copied in, are refused as 1D the same way.
///
/// Found by the sweep step S2 of docs/facet-vulkan10.md item 61 makes of
/// the format query, over every format, type, tiling, usage and flag. A
/// test makes BC1, BC1 with alpha, BC4 and BC3 images of five levels and
/// asks the query for the largest, and finds the 1D one refused by both
/// calls. Each change put back fails it: the gap as it was panics with
/// `integer overflow` at texture.zig's line again, and the 1D image made
/// gives `expected .error_format_not_supported, found .success`.
///
/// 98: **CreateImage makes an image of four samples a pixel, and the
/// format query says 4 exactly where it does.**
///
/// Step S2 of item 61 of docs/facet-vulkan10.md. On a device with
/// `can.multisampling`, which none has yet, `samples = 4` is taken for a
/// 2D image in optimal tiling with one level, not cube compatible, whose
/// usage is attachment, input-attachment and transfer bits only, of a
/// format with a colour or depth/stencil attachment feature. Each sample
/// is a plane of the one-sample image's bytes, every layer of it, one
/// after another, as llvmpipe lays a texture out
/// (`llvmpipe_texture_layout`, `sample_stride`): `Image.sample_bytes` is
/// a plane's size and `bytes` four of them. A device whose images are laid
/// out by its driver (`ops.texture_memory`, the V3D's) is refused until
/// its layout of four samples (step V3).
///
/// GetPhysicalDeviceImageFormatProperties asks `shapeFor` for the asked
/// image with one level and four samples, and says 4 beside 1 where it is
/// made, with `max_resource_size` the larger of the two. Vulkan holds the
/// answer to the seven masks for every usage it does not exclude, so the
/// plan's refusal of layers and of input attachments was dropped: such an
/// image is made, and a render pass reading an attachment of four samples
/// stays refused (createrenderpass.zig).
///
/// A test makes the image of every shape, format and count the rule names
/// and of none it does not, and sweeps the query over every format, type,
/// tiling, flag and usage with and without the capability, comparing its
/// answer with what CreateImage makes. Each of eleven changes put back
/// fails it: the planes not multiplied, any format taken, the query
/// never saying 4 (`expected 5, found 1`), the query probing every level,
/// the capability not asked (which fails the older image test too),
/// SAMPLED taken, input attachments refused, any count up to 4, levels,
/// cube images, or linear and 3D images taken.
///
/// 99: **An image of four samples is copied and cleared plane by plane,
/// and a blit or a buffer copy leaves it alone.**
///
/// Step S3 of item 61 of docs/facet-vulkan10.md. CmdCopyImage copies each
/// sample's plane into the same sample's plane of the other image, as
/// llvmpipe does (`lp_resource_copy_ms`, lp_surface.c), through
/// `_image.sampleOf`: a plane as an image of one sample, so what reads and
/// writes texels is unchanged. Images of two counts are not copied, which
/// Vulkan has them never be (VUID-vkCmdCopyImage-srcImage-00136).
/// CmdClearColorImage and CmdClearDepthStencilImage clear every plane, as
/// `llvmpipe_clear_texture` clears each sample. CmdBlitImage,
/// CmdCopyImageToBuffer and CmdCopyBufferToImage do nothing with an image
/// of four samples, which Vulkan has none of them take
/// (VUID-vkCmdBlitImage-srcImage-00233, -dstImage-00234,
/// VUID-vkCmdCopyImageToBuffer-srcImage-07973,
/// VUID-vkCmdCopyBufferToImage-dstImage-07973). `Image.sample_bytes` has
/// no default now, so every place an image is made says it, a swapchain's
/// as well.
///
/// No device has the capability yet, so what any program sees is
/// unchanged. A test makes a 4x image of two layers with the capability
/// turned on, marks each texel of it with its sample, layer and place,
/// clears another, copies a rectangle from one layer to the other, and
/// then tries a blit, a copy into a 1x image and a copy to and from a
/// buffer, none of which may write. It clears a 4x depth image too. Each
/// of nine changes put back fails it: a copy of the first plane alone,
/// from the source's first plane into each, between two counts, a plane
/// not offset, either clear of the first plane alone, and each of the
/// three refusals taken away.
///
/// 100: **A render pass, a framebuffer and a pipeline may have four
/// samples a pixel, and a colour attachment of four a resolve
/// attachment.**
///
/// Step S4 of item 61 of docs/facet-vulkan10.md. On a device with
/// `can.multisampling`, which none has yet, CreateRenderPass takes
/// attachments of four samples where each subpass's colour and depth
/// attachments hold one count (VUID-VkSubpassDescription-pColorAttachments-09430,
/// -pDepthStencilAttachment-01418), and keeps it in `Part.samples`. A
/// colour attachment of four may name a resolve attachment of one sample
/// and its own format (-pResolveAttachments-00848, -00849, -00850), kept
/// in `Part.resolves`. The resolve is the attachment's first use, so a
/// later subpass drawing into it keeps what it holds, and a subpass that
/// resolves never goes on in the tiles of the one before. An input
/// attachment of four samples stays refused, as do counts the device does
/// not draw.
///
/// CreateFramebuffer holds each view's image to its attachment's count
/// (VUID-VkFramebufferCreateInfo-pAttachments-00881) and a resolve's view
/// to rows of the colour's format that hold the render area, kept in
/// `Target.resolves`. The targets are set a field at a time out of an
/// undefined array, so a part without a resolve has its own set to none
/// as well: the proof found it left as whatever was there.
///
/// CreateGraphicsPipelines takes `rasterization_samples` of 4 where the
/// subpass has four
/// (VUID-VkGraphicsPipelineCreateInfo-multisampledRenderToSingleSampled-06853),
/// kept in `Pipeline.samples`. Sample shading, alpha to one and alpha to
/// coverage stay refused. v3dv asserts that a pipeline's count is 1 or 4
/// (v3dv_pipeline.c:1319-1320) and leaves the rest to Vulkan's valid
/// usage. These calls refuse what Vulkan has no program do, as this
/// library does elsewhere. Nothing is drawn with four samples yet: steps
/// K1 to K7 do that on the cores, V1 to V5 on the V3D, and each turns the
/// capability on at its end.
///
/// The SDK's `ImageCreateInfo.samples`, `AttachmentDescription.samples`,
/// `SubpassDescription.resolve_attachments` and
/// `PipelineMultisampleStateCreateInfo.rasterization_samples` say so. The
/// first had gone on saying one sample after 1.98 made four.
///
/// A test turns the capability on and makes such a pass, framebuffer and
/// pipeline, and is refused every mismatch Vulkan has none of. Each of
/// nineteen changes put back fails it:
/// - an attachment of two samples, or of four without the capability,
///   taken;
/// - a subpass's counts not compared;
/// - a part's count, a resolve or a resolve view not kept;
/// - a resolve of a one-sample colour, of four samples or of another
///   format taken;
/// - a resolve not counted as the attachment's first use;
/// - resolving subpasses joined;
/// - an input attachment of four taken;
/// - a view's count not compared, or a resolve view of another format
///   taken;
/// - a target without a resolve left undefined;
/// - a pipeline of two samples, of a count other than its subpass's, or
///   with alpha to coverage, taken, or its count not kept.
///
/// 101: **CmdResolveImage, LVO -524: each pixel the average of its four
/// samples.**
///
/// Step S5 of item 61 of docs/facet-vulkan10.md, and item 13. The command
/// and `facet.ImageResolve` are Vulkan's, and the body is the cores' for
/// both devices. lavapipe resolves a region by a NEAREST blit
/// (`handle_resolve_image`, lvp_execute.c:3871-3916), and Mesa's resolve
/// adds the samples and multiplies by one over their count
/// (`build_tex_resolve`, vk_meta_blit_resolve.c:134-196). Vulkan has the
/// write take one of the two values nearest to that, and it should take
/// the nearer (Fixed-Point Data Conversions). `_transfer.resolveImage`
/// does the same in whole numbers, (s0 + s1 + s2 + s3 + 2) >> 2 for each
/// channel, the nearest value with a tie taken upward: `average8888`
/// takes two 8-bit channels a word at a time, in lanes of 16 bits that
/// never carry, and `average565` the three of R5G6B5. The destination is
/// written through its own layout, rows or a texture.
///
/// A source not of four samples, a destination of more than one or two
/// formats resolve nothing, Vulkan having no program give them
/// (VUID-vkCmdResolveImage-srcImage-00257, -dstImage-00259,
/// -srcImage-12546). No device makes an image of four samples yet, so a
/// program's call still has nothing to do; the V3D's player hands the
/// command to the same body until step V5 resolves in its tile buffer.
///
/// A test holds the average to the plan's ties - 255, 255, 255 and 0 give
/// 191; 0, 0, 1 and 1 give 1; 0, 0, 0 and 1 give 0 - and to the formula
/// a channel at a time over ten thousand random words, and `ImageResolve`
/// to VkImageResolve's 68 bytes. A second one, with the capability turned
/// on, resolves three rectangles of a 4x image of two layers, one cut at
/// the destination's edge, into rows and into a texture, and a 565 one,
/// and is refused the three Vulkan has none of. Each of twelve changes
/// put back fails one of them:
/// - the even channels or the odd ones not rounded, or the lanes not
///   masked;
/// - the green of 565 not rounded;
/// - one plane read for every sample;
/// - a destination of four samples, or of another format, taken;
/// - the source's layer or offset, or the destination's offset, not the
///   region's;
/// - the destination's edge not cut;
/// - the cores playing the command as nothing.
///
/// The compiler refuses a player of the cores that leaves the command
/// out altogether: its switch must name every command, the `_` prong
/// being only for numbers that have no name.
///
/// 102: **The cores tell which of a pixel's four samples a triangle
/// holds: in its box, in the tiles it is binned into and in the runs the
/// walk hands on.**
///
/// Step K1 of item 61 of docs/facet-vulkan10.md. Nothing draws four
/// samples yet: every caller asks for one, until K2 puts the samples in
/// the tile.
///
/// `setup.sampleOffsets` has Vulkan's standard positions of four samples,
/// llvmpipe's `lp_sample_pos_4x` (lp_rast.c:63-66) in the fixed point it
/// makes of them (lp_setup.c:127-128), taken from the pixel's centre,
/// where this library's edges are; at four llvmpipe moves its edges to the
/// pixel's corner instead (lp_setup.c:632). An edge's value at a sample is
/// the centre's and what the offset adds (`Edge.offsetBy`), a whole
/// number, so the top-left rule holds for each sample as it does for the
/// centre, and two triangles on an edge share its samples out between
/// them.
///
/// `setup.onSurface` takes the count. At four its box holds the pixels
/// whose samples' columns and rows, from 32 to 224 of a pixel from its
/// corner, overlap the triangle's, as at one it holds those whose centres
/// it covers; llvmpipe's box of whole pixels (lp_setup_tri.c:314-324)
/// holds more. Each edge keeps what the most inside of a pixel's samples
/// adds (`Edge.inmost`), and binning adds it to a tile's most inside
/// corner (`touches`).
///
/// `walk.quads` takes it too. At four each sample crosses each edge on
/// its own, as llvmpipe tests each sample against each plane
/// (`do_block_4`, lp_rast_tri_tmp.h:63-72), and a pair of rows hands on
/// four runs a row. `walk.sampleMask` makes them a quad's samples, bit
/// 4s + i sample s of pixel i, and `walk.pixelsOf` its pixels with any of
/// them. An edge along the rows holds some of a row's samples and not the
/// others: it takes off the rows its most inside sample is outside, and
/// each row asks it of the others. At one sample a pixel the walk does
/// what it did: 2400 triangles, each drawn on five pipelines, came out
/// the same bytes before and after.
///
/// A test sets up, bins and walks random triangles of seven shapes -
/// anywhere, small, slivers, on the samples' grid and with an edge along
/// the rows or the columns - at four samples a pixel and at one, and holds
/// every sample to its own test against the vertices, at the positions as
/// Vulkan's table has them: each inside handed on once and no other, and
/// every tile with one binned. A second lays the edge two triangles share
/// through samples, down a column of them, along a row and across them at
/// four slopes, and finds each sample on it in one of the two and none in
/// both. A third bins a sliver whose one sample in a tile is in the
/// tile's corner pixel, which that pixel's centre alone leaves out. Each
/// of fifteen changes put back fails one of them:
/// - a tile binned by its corner's centre alone, or `inmost` never set;
/// - the centre's box at four samples;
/// - samples 1 and 2 swapped, or sample 0 a 256th of a pixel to the left
///   or the right;
/// - a sample's y offset taken the wrong way, or its x offset for its y;
/// - every sample crossing an edge where the centre does;
/// - an edge along the rows asked of no sample, or its rows taken off at
///   the centre;
/// - the top-left rule dropped at four samples;
/// - a mask's samples a bit apart rather than four, or sample 3 left out
///   of a quad's pixels;
/// - a row's runs taken as empty when its first sample's is.
///
/// 103: **The cores draw four samples a pixel in colour: a plane for each
/// sample in the tile, a pixel shaded once, and each sample written and
/// counted as its own coverage says.**
///
/// Step K2 of item 61 of docs/facet-vulkan10.md. No device draws four
/// samples yet: the capability stays off until K7, and the tests turn it
/// on.
///
/// A frame of four samples (`Attachments.samples`, the render pass's)
/// keeps samples 1 to 3 of each colour attachment in planes of their own.
/// They sit after the extra attachments' planes, in the block each part has
/// beside its buffer (`Tile.samplePlane`). The buffer, and a frame of one
/// sample, are as they were. Every plane is cleared, loaded and stored
/// on its own, from and into its own plane of the image
/// (`Surface.sample_bytes`).
///
/// The walk hands on each sample's runs (1.102). A quad's samples are cut
/// to the pipeline's sample mask, each of its four bits spread over its
/// sample's four (`Shading.sample_bits`), as llvmpipe ANDs each sample's
/// coverage with that sample's bit (lp_state_fs.c:3505-3513). A pixel with
/// any sample left is shaded once, its fragment function given those
/// pixels as `covered`. llvmpipe likewise runs its shader once, under the
/// samples' masks ORed together (lp_state_fs.c:860-870), unless it shades
/// by sample (:1076). The colour goes into the plane of each sample
/// covered, blended with that sample's own (`Batch.put`): llvmpipe blends
/// its one colour into each sample's plane under that sample's mask
/// (lp_state_fs.c:3651-3672). An occlusion query counts the samples
/// (lp_state_fs.c:1017-1021, :1443-1448). A triangle whose mask holds
/// none of the frame's samples stops after setup, as at one sample
/// (lp_setup_context.h:311-316).
///
/// The depth and the stencil are still one a pixel, tested and written at
/// its centre, until K3. A frame of four draws without the depth
/// pre-pass, whose walk is of pixels. At one sample a pixel nothing
/// changes: 200 triangles through five pipelines, and an occlusion query
/// over them, came out the same bytes before and after. The pipelines test
/// depth, ask for the pre-pass, add, mix, and mask every sample away.
///
/// Three tests turn the capability on and draw into images of four
/// samples. Every plane is written by hand first, and each plane is then
/// held, pixel by pixel, to each sample tested against the triangle's
/// corners.
/// - One draws a triangle across four tiles, cut by the render area,
///   through a pipeline that asks for the depth pre-pass. It counts the
///   fragment function's pixels and the query's samples. A second pass
///   then loads, draws another triangle, and drops its odd columns.
/// - One blends three draws over the whole attachment, each under a sample
///   mask of its own: added, mixed one and one, and stored. A pass of one
///   sample on the same queue comes before them, and a rectangle of the
///   attachment is cleared after them.
/// - One draws three attachments together.
///
/// Each of thirty changes put back fails one of them:
/// - every plane but the first left uncleared, unloaded or unstored, or
///   every plane of the image taken for its first;
/// - the samples' planes laid over the extra planes, the batch's colours
///   over the samples' planes, or every attachment's samples in the
///   first's;
/// - no room for the samples' planes, the room not kept, or a target laid
///   out for one sample drawing four;
/// - the image's planes or the frame's samples not given;
/// - a frame of four walked or set up as one;
/// - the sample mask's bit 0 alone tested, the mask spread over a pixel's
///   samples, or not applied;
/// - the depth pre-pass at four samples;
/// - the quads looked for in sample 0's runs alone, or to the nearest
///   run's end, or the upper rows' runs taken for the lower;
/// - a quad's pixels those of its sample 0, or its mask not kept;
/// - a full batch put as one sample, or the first sample's plane alone
///   written;
/// - a dropped pixel's samples written, a kept pixel's written into every
///   plane, or each plane by the mirrored sample's bits;
/// - the query given pixels, or a dropped pixel's samples.
///
/// 104: **A framebuffer's layers past its first are cleared in every
/// sample of an image of four samples, not in the first alone.**
///
/// A fix to step S4 of item 61 of docs/facet-vulkan10.md, which let a
/// framebuffer of four samples a pixel have layers. The tiles draw only
/// into a framebuffer's first layer; the others are cleared straight into
/// the image's rows (1.91), by a load op and by CmdClearAttachments. Of an
/// image of four samples that cleared sample 0's plane alone. 1.103 said in
/// `raster.fillSurface`'s comment that such an image had the one layer,
/// which is wrong: 1.98 takes layers for it. Each sample's plane of each of
/// those layers is cleared now, of the colour, the depth and the stencil,
/// as llvmpipe clears a surface of more than one sample a sample at a time
/// (`llvmpipe_clear_render_target`, lp_surface.c:356-368;
/// `llvmpipe_clear_depth_stencil`, :429-442). `surfaceAt` and `planeAt`
/// take the sample whose plane they give. `Surface.sample_bytes`'s comment
/// said it was 0 at one sample a pixel; an image of one sample gives its
/// whole size there, which a frame of one sample never reads.
///
/// No device draws four samples yet, and an image of one sample is
/// cleared as before. A test turns the capability on and marks every byte
/// of a colour image and of a depth-and-stencil image, both of four samples
/// and two layers. It clears both in a render area short of them on every
/// side, then clears a corner of the second layer in colour and another in
/// depth and stencil. Every sample's plane of the second layer is held to
/// the clears inside the area and to the marks outside it, and the byte
/// after each pixel's depth and stencil stays marked. Each of twelve
/// changes put back fails it:
/// - for each of the two ways of clearing, its colour, its depth or its
///   stencil written into sample 0's plane four times;
/// - for each of the two, its colour, or its depth and stencil, cleared in
///   one sample;
/// - a sample's plane not reached by `surfaceAt`, or by `planeAt`.
///
/// 105: **The cores test four samples a pixel in depth and in stencil,
/// each sample in planes of its own and at its own place in the pixel.**
///
/// Step K3 of item 61 of docs/facet-vulkan10.md. No device draws four
/// samples yet: the capability stays off until K7, and the tests turn it
/// on.
///
/// A frame of four samples keeps samples 1 to 3 of the depth and of the
/// stencil in planes of their own (`Tile.depthPlane`,
/// `Tile.stencilPlane`). They sit after the colour samples' planes, in the
/// block each part has beside its buffer. Each is cleared, loaded and
/// stored on its own, from and into its own plane of the image
/// (`Attachments.Plane.sample_bytes`), as each colour sample's has been
/// since 1.103. A frame of one sample is laid out as before.
///
/// A sample's depth is the triangle's plane at the sample's own place,
/// stepped along the row from where that sample's own run starts
/// (`Depth.atSample`, `sampleDepths`). llvmpipe likewise interpolates the
/// depth at each sample's position (lp_state_fs.c:946-956), and holds it
/// in the range as a pixel's is held (:970, :350-400). Each sample is then
/// tested in its own planes, the stencil and then the depth, by the
/// pipeline's ops, as a pixel is at one sample: llvmpipe runs its early
/// depth and stencil test once for each sample (lp_state_fs.c:907). Only
/// the samples that pass have their colour written and are counted. A
/// pixel is shaded where any is left, under their masks ORed together
/// (:1047-1050), and a quad with none left is not shaded at all.
///
/// A form that drops pixels holds its depths back for after its fragment
/// function, sixteen a quad at four samples (`Tile.batch_depths`), and
/// then writes each sample's depth for the pixels the function left.
/// llvmpipe writes each sample's depth after its shader, under that
/// sample's mask ANDed with the shader's (lp_state_fs.c:1321-1334,
/// :1426-1440).
///
/// At one sample a pixel nothing changes. 360 triangles went through nine
/// pipelines into a depth beside a stencil, under an occlusion query, and
/// came out the same bytes before and after. The pipelines test less and
/// less-or-equal, ask for the pre-pass, add, replace the stencil and then
/// test it, clamp the depth inside a narrow viewport range, test depth
/// bounds, drop pixels, and mask every sample away.
///
/// Three tests turn the capability on and draw into images of four
/// samples. Each works out every sample's value from the triangles'
/// corners and depths at that sample's own place, and holds the sample to
/// it:
/// - Two triangles cross, along a line that runs through pixels. Some
///   pixels' samples go to both. Some samples go to the triangle a test at
///   the centre would not have picked. The first triangle is a cut-out
///   that drops every other four columns, so its depths wait for its
///   fragment function. The second's quads are counted as they are shaded,
///   and those wholly behind the first are not. A second pass loads both
///   attachments and draws a flat triangle against each sample's loaded
///   depth. All of this runs for a depth alone and for one beside a
///   stencil, whose planes keep their clear.
/// - The stencil: the first triangle replaces it, and the second tests it
///   and inverts, zeroes or increments it, each sample by its own depth
///   test. All five outcomes are found. A second pass loads, and draws
///   where the stencil it loaded says.
/// - Under the depth clamp, a triangle's depths run past both ends of a
///   narrow viewport range. Some samples are held at either end, and some
///   lie between them.
///
/// 1.103's test of colour attachments drawn together now has a depth of
/// four samples beside them. 1.104's test of layers now holds the first
/// layer's depth and stencil in every sample. A test of `target.zig` lays
/// out a part's block at one sample and at four, for one to four colour
/// attachments. It holds everything a tile is handed past its buffer
/// inside the block, and apart from everything else. On the board the
/// parts draw at once, so a block too small runs into the next part's. The
/// host tests draw one part after another and would not see it: two of
/// the changes below passed every draw test before this one was written.
///
/// Each of twenty-seven changes put back fails one of them:
/// - each sample's depth or stencil cleared, loaded or stored as sample
///   0's; an image's pixel taken without its sample's plane, or `planeAt`
///   giving none;
/// - the depth planes laid over the colour samples', the stencil's over
///   the depth's, a batch's depths over the stencil's, or the colours past
///   the first over a batch's depths;
/// - a part's block without room for the samples' depths and stencils, or
///   for a batch's depths;
/// - each sample's depth taken at the pixel's centre, with the clamp or
///   without it, or from sample 0's run;
/// - each sample tested at sample 0's depth, against sample 0's stored
///   depth, or in sample 0's stencil;
/// - the samples, or the pixels shaded, not cut by the tests;
/// - a held depth held as sample 0's, written into sample 0's plane,
///   written for every pixel, or read as sample 0's;
/// - a clamped depth not held inside the viewport's range.
///
/// 106: **A depth attachment's pair of ops for a plane its format has not
/// does nothing, as in Vulkan, and no longer refuses the render pass.**
///
/// Vulkan's `loadOp` and `storeOp` are the depth's, and `stencilLoadOp`
/// and `stencilStoreOp` the stencil's (VkAttachmentDescription). Since
/// 1.38 CreateRenderPass answered `error_feature_not_present` for a
/// stencil kept of a `d16_unorm` and for a depth kept of an `s8_uint`: a
/// pass Vulkan takes, which a program may well make with LOAD and STORE
/// in all four. Each pair is now read only for a plane the format has, as
/// Mesa's render passes read them (vk_render_pass.c:1561-1567,
/// :1833-1839; `v3dv_cmd_buffer_check_needs_load`,
/// v3dv_cmd_buffer.c:1533-1544), and a pair for a plane it has not keeps
/// nothing. A device that keeps no stencil takes a depth alone whose
/// stencil's ops say to keep it, as there is none to keep.
///
/// K3's test of depths at four samples (1.105) found it: its `d16_unorm`
/// attachment needed the stencil's two ops as DONT_CARE to be made at
/// all. It now gives both of its formats the same four. The render pass
/// test's two cases of such ops move from those refused to those taken,
/// each part said to load and store neither plane. Each of four changes
/// put back fails it: the stencil's load op or store op read for a format
/// without a stencil, or the depth's for one without a depth.
///
/// 107: **A form that drops pixels, drawn a pixel at a time, leaves the
/// depth and the stencil of a pixel it drops as they were.**
///
/// A draw with a stencil test, the depth clamp or a depth bounds test goes
/// a pixel at a time (batched.zig), and it wrote each pixel's depth and
/// stencil as it tested them, before the fragment function had run: the
/// cut-out form's dropped pixels left both behind. That way now takes
/// llvmpipe's depth modes for a shader that may kill
/// (lp_state_fs.c:772-799). Where the stencil test writes the stencil -
/// either face's write mask not 0 - the stencil and depth tests wait for
/// the fragment function and test the pixels it left, at the depths taken
/// in the walk (`Shading.late`; lp_state_fs.c:1366-1424), so every quad
/// covered is shaded, as llvmpipe shades before a late test. Otherwise the
/// tests are made in the walk and the depth alone waits, written for the
/// pixels left as the other ways of drawing already wrote it
/// (lp_state_fs.c:1426-1440). At four samples a pixel the same, a sample
/// at a time. A draw that drops nothing is drawn as before.
///
/// Found while porting K4 of item 61, whose alpha to coverage drops
/// samples the same way. The new test draws the cut-out over a slanted
/// triangle at one sample and at four: a stencil replaced, one inverted
/// where its test fails, one failed and never written, one written only
/// by the face not seen, and the depth clamp alone; and a form that drops
/// nothing under the inverting test, which is still tested in the walk.
/// It reads back every sample's colour, depth and stencil, and the
/// fragment invocations, which tell a test made late from one made in
/// the walk. The front's test would zero the stencil, which tells the
/// faces apart. K3's test of four samples' depths takes its cut-out
/// texture from a helper the two now share. Against 1.106 the new test
/// fails: a dropped pixel's stencil was 0x10, not the clear's 0x03. Each
/// of 19 changes put back fails it.
///
/// 108: **Alpha to coverage on the cores, dithered as lavapipe dithers
/// it.** Step K4 of item 61 of docs/facet-vulkan10.md.
///
/// `alpha_to_coverage_enable` has no feature in Vulkan 1.0, which has
/// every implementation do it, and CreateGraphicsPipelines refused it on
/// every device until now. The cores take it, at one sample a pixel and
/// at four. After the fragment function, colour 0's alpha less a
/// threshold of a 2 x 2 ordered dither by the pixel's place on the
/// surface - 1/8, 5/8, 7/8 or 3/8 of one sample's share
/// (lp_state_fs.c:408-444) - keeps sample s of n where it is above s / n
/// (:447-474, :1207-1211), and at one sample the pixel where it is above 0
/// (lp_bld_blend.c:342-365, lp_state_fs.c:1193-1197). lavapipe always
/// dithers (lvp_execute.c:1139-1142). The function writes an 8-bit alpha,
/// so the test is made in integers: 8na > 255k + 2040s, k the threshold
/// in eighths, which no alpha ties. lavapipe compares the shader's alpha
/// as a float, so one within half an 8-bit step of a threshold may fall
/// the other way here; Vulkan specifies no algorithm for it. A draw with
/// it holds its depths back, and tests late beside a stencil test that
/// writes, as a form that drops pixels does since 1.107
/// (lp_state_fs.c:772-776), and goes without the depth pre-pass. The V3D
/// refuses it until V6.
///
/// Tests: bands of eight alphas over a frame of four samples a pixel and
/// six over one of one, the render area a row down so that the quads'
/// rows start odd on the surface. Each sample's colour, depth and stencil
/// is held to the samples kept, worked out by hand for each alpha and
/// place, under a depth alone that asks for the depth pre-pass and under
/// a stencil test that writes, and an occlusion query to their count.
/// The multisample test takes alpha to coverage and keeps it with the
/// pipeline, where it refused it. Each of fifteen changes put back fails
/// one of them.
///
/// 109: **The cores resolve a colour of four samples into its resolve
/// attachment as the subpass ends.** Step K5 of item 61 of
/// docs/facet-vulkan10.md. No device draws four samples yet: the
/// capability stays off until K7, and the tests turn it on.
///
/// lavapipe blits the multisampled image into the resolve attachment over
/// the render area, in every layer of the framebuffer, as the rendering
/// ends (`resolve_color`, lvp_execute.c:1782-1827, from
/// `handle_end_rendering`, :2053), and v3dv resolves a tile at a time in
/// its tile buffer, before the multisampled store
/// (v3dvx_cmd_buffer.c:640-686). Here each tile, once its samples are
/// stored, has them averaged into the resolve over its part of the render
/// area, as the surface now holds them (`raster.resolveSurface`), while
/// their rows are still in the part's cache: a pass's resolve is
/// CmdResolveImage's average to the byte, a 565 sample's dither and all.
/// The two averages of 1.101 move into the raster module for it, which
/// v3d.fdriver now imports, its CmdResolveImage being the cores' until V5.
/// Where a colour is resolved, every tile of the area is drawn: one the
/// pass loads and draws nothing into is resolved all the same, from what
/// it loaded. The framebuffer's layers past the first, which no tile
/// reaches, are resolved from the image's rows as the part ends. The tiles
/// of a colour resolved into a swapchain's image are handed on to its
/// display (`_play.displayOf`).
///
/// Tests: a pass of four samples in 8888 and in 565, over two layers of
/// four tiles, its render area short of the framebuffer on every side and
/// its resolve's image larger than the framebuffer, at another pitch.
/// Cleared and drawn, then loaded from samples marked by hand and drawn
/// into the first tile alone: in both layers each pixel of the area is
/// the average of its four samples as the pass stored them, the three
/// tiles nothing drew into resolved from what they loaded, and nothing
/// past the area written. Three colours drawn together, the first without
/// a resolve and the others with one each, against each sample's
/// coverage. A surface resolved alone: cut to both surfaces, and nothing
/// given to one of another format. And the display the tiles are handed
/// on to. Each of nineteen changes put back fails one of them.
///
/// 110: **A fragment function fetches each sample of an image of four
/// samples a pixel, where the image lies.** Step K6 of item 61 of
/// docs/facet-vulkan10.md. No device draws four samples yet: the
/// capability stays off until K7, and the tests turn it on.
///
/// llvmpipe samples a texture of several samples where it lies, its
/// sample count kept where its fetch holds a sample number to it and its
/// stride beside the levels' offsets (`lp_jit_texture`, lp_jit.c:399-404).
/// The fetch adds the stride times the sample to a texel's offset, and
/// reads zero for a sample past the count (`lp_build_sample_ms_offset`,
/// lp_bld_sample_soa.c:2170-2187, :2985, :3166-3181), as a map of one
/// sample adds it (lp_texture.c:1087); lavapipe's sampler view of a
/// multisampled image is that same resource (lvp_image.c:87-89, :104).
/// Here a texture has `samples` and `sample_bytes` (sdk.facet.texture),
/// and `Texture.sampleOf` gives one sample as a texture of one: a sample
/// past the last is a texture of no layers, every texel of which reads
/// transparent black and takes nothing written. A colour image of four
/// samples that is sampled is kept in rows, as one drawn into is, and its
/// rows are the texture (`_image.sampledRows`): R8G8B8A8's four bytes read
/// as they lie by a texture format of their own, `texture.Format.rgba8`,
/// B8G8R8A8's word as `argb8888` and R5G6B5 as `rgb565`. A depth
/// attachment's planes, sampled where they lie since 1.39, carry their
/// samples the same way. Not a colour attachment as well, against the
/// first plan: one sample of that is not made (item 48), so the format
/// query refuses the usage, and Vulkan has its sample counts hold the 1
/// wherever they hold the 4. With the capability the query says 1 and 4
/// for a sampled image of each format an attachment is drawn in, as
/// `sampledImageColorSampleCounts` and `sampledImageDepthSampleCounts`
/// ask.
///
/// Tests: a texture of four samples over planes of two layers, each
/// sample's texel a plane further on, a sample past the last reading
/// transparent black by every read and taking nothing written, and
/// R8G8B8A8's bytes read and written in their order. An image of four
/// samples in each colour format an attachment is drawn in, its samples
/// marked by hand in an image a pass draws into and copied into the one
/// sampled, and a depth and stencil image's two planes marked by hand:
/// each fetched at every pixel by a fragment function, four samples into
/// four attachments drawn together, through a view of one layer and one
/// of two, from the first sample and from the second, the last attachment
/// then given the sample past the last. CreateImage takes a sampled image
/// of four samples in rows, four times an attachment's bytes, and refuses
/// it as a colour attachment, an input attachment or a storage image as
/// well; the format query says 4 for it. Each of 24 changes put back
/// fails one of them.
///
/// 111: **An input attachment of four samples a pixel is read a sample at
/// a time.** Step K6b of item 61 of docs/facet-vulkan10.md, which the
/// plan did not have: it kept such an input attachment refused, and
/// CreateRenderPass refused one with `error_feature_not_present`. Vulkan
/// 1.0 reads one through `subpassInputMS` with no feature to refuse it
/// under - SPIR-V's InputAttachment capability, StorageImageMultisample
/// exempting SubpassData - and vkCreateRenderPass has no such error to
/// give, so a device reporting four samples has to read them. No device
/// draws four samples yet: the capability stays off until K7, and the
/// tests turn it on.
///
/// lavapipe makes every subpass load, of one sample or of several, an
/// image load at the fragment's place, the sample number passed on
/// (`try_lower_input_load`, lvp_nir_lower_input_attachments.c:49-86, the
/// sample at :75), and llvmpipe's image load adds the sample times its
/// stride to the texel's offset, reading nothing for a sample past the
/// count (`lp_build_img_op_soa`, lp_bld_sample_soa.c:4839, :4941-4956;
/// `lp_build_sample_ms_offset`, :2170-2187). Here an attachment has
/// `samples`, `sample_bytes` and `others`, where its second sample begins
/// (sdk.facet.shader.Attachment), and `Attachment.sampleOf` gives one
/// sample as an attachment of one, a sample past the last reading
/// transparent black. A view of a colour image of four samples kept in
/// rows hands on each sample's rows a plane after the one before, and a
/// depth attachment's planes do the same (`_image.depthRows`); a subpass
/// that reads what it draws is given the tile, whose samples past the
/// first lie in planes of their own (`Tile.samplePlane`). No sample count
/// ties an input attachment to its subpass, as Vulkan has none: a subpass
/// of one sample reads one of four, which is how Vulkan's conformance
/// tests read an attachment of several samples back.
///
/// Tests: an attachment of four samples, sample 0 where it begins and the
/// others where it says, one past the last reading transparent black,
/// and one of one sample itself. A colour image of four samples in each
/// format an attachment is drawn in, marked by hand, loaded and painted
/// in two samples under a sample mask by one subpass, and a depth and
/// stencil one whose depth and stencil two samples are written in: read
/// by the next subpass, of one sample, a sample into each of four
/// attachments drawn together, from the first sample and from the
/// second, the last attachment then given the sample past the last; the
/// descriptor's attachment holds every sample's rows. A subpass of four
/// samples over four tiles reading what it draws, each sample of the
/// fragment's own pixel as the tile loaded it put into all four.
/// CreateRenderPass takes an input attachment of four samples. Each of
/// 15 changes put back fails one of them.
///
/// 112: **The cores draw four samples a pixel.** Step K7 of item 61 of
/// docs/facet-vulkan10.md: `Capabilities.multisampling` is the cores',
/// which K1 to K6b drew four samples with in the tests alone, the tests
/// turning it on. So the three framebuffer sample-count masks and the
/// colour, depth and stencil sampled-image masks say one sample and four,
/// as lavapipe's do on the same cores (`LVP_SAMPLE_COUNTS`,
/// lvp_device.c:81-82, :1072-1081, with eight beside them, which this
/// library does not draw), and the format query, CreateImage,
/// CreateRenderPass and CreateGraphicsPipelines take four where those
/// masks say it. Six of the seven rows Vulkan 1.0's limits still had
/// against the cores are met; the seventh, the no-attachments mask, waits
/// on a subpass with no attachments (item 43, then K8). The integer and
/// the storage sampled-image masks keep one sample, all Vulkan asks of
/// them while `shader_storage_image_multisample` is false.
/// `standardSampleLocations` stays true: the cores' four places are
/// Vulkan's (raster/setup.zig `sampleOffsets`), as lavapipe says of its
/// own (lvp_device.c:1094). The V3D does not draw four until V5.
///
/// Tests: the cores say they draw four, and their masks hold one sample
/// and four in the six rows and one in the other three, at the standard
/// places; described again without the capability, one in every row.
/// Their format query says one and four for a sampled image and a colour
/// attachment, and where it says four, the bytes of its largest image
/// are the larger of the largest image of one sample and of four, each
/// made: a sampled colour image of four is kept in rows, a word a pixel
/// in each sample's plane, and one of one in a texture of two words a
/// texel. CreateImage refuses two samples and eight, and CreateRenderPass
/// takes an attachment of four, refuses two and eight, and refuses four
/// beside a depth attachment of one. Without the capability the cores
/// make no image of four and
/// refuse a render pass and a pipeline of four. Every test that drew four
/// asks the cores for the capability instead of turning it on. The limits
/// test's pin is 1. The capability taken back fails 23 of them, and
/// each of six other changes fails one of them.
///
/// 113: **A subpass with no colour attachment.** The cores' half of item
/// 43 of docs/facet-vulkan10.md: CreateRenderPass took a subpass of one to
/// four colour attachments, so the shadow map's pass - a depth attachment
/// alone - and the depth pre-pass as Vulkan writes it could not be
/// described, though Vulkan 1.0 has no feature to refuse them under. It
/// takes none now on a device that draws such a subpass
/// (`Capabilities.colorless_subpasses`, the cores'): the one part, of no
/// colour, with a depth or with no attachment at all. The port is
/// lavapipe's and llvmpipe's: lavapipe hands llvmpipe a framebuffer of no
/// colour buffers (lvp_execute.c:1974-1980), whose tiles map none
/// (lp_rast.c:126-131) and whose blending loops over none
/// (lp_state_fs.c:3618-3622). So the cores' tiles load and store no
/// colour plane, a batch blends into none, and the fragment function
/// still has its one colour's room, which goes nowhere; an entry of
/// several colours is refused there, as in a subpass of one. Where the
/// code took a first colour for granted it no longer does: the grid's
/// alignment to a surface's lines, the display a part hands its tiles
/// on to, two loops from 1 to the colour count, and the viewport of
/// CmdClearAttachments' quad. A subpass of no attachment at all is drawn
/// over its render area at one sample a pixel, so the no-attachments
/// mask keeps the 1 bit alone until item 61's K8.
/// `FramebufferCreateInfo.attachments` is optional, as Vulkan's is, for a
/// framebuffer of no views, and a framebuffer's size is held to the
/// device's `max_framebuffer_width` and `max_framebuffer_height`
/// (VUID-VkFramebufferCreateInfo-width-00886, -height-00888), which no
/// image bounds where there are none. The V3D refuses the subpass until
/// v3dv's unused render target is ported (v3dvx_cmd_buffer.c:1189-1197).
///
/// Tests: the cores say they draw it; CreateRenderPass makes a subpass of
/// the depth alone the one part, of no colour, makes two of them in a row
/// the second going on in the first's tiles, and refuses one without the
/// capability; a subpass of no attachment is the eighth part after seven
/// of colour, and refused as a ninth. A shadow map's pass: its depth drawn, a corner of it
/// cleared in the middle of the pass, stored and read back; its function
/// called and told of the one colour it writes, and an entry of three
/// colours refused. The same at four samples a pixel, each sample's depth
/// where the triangle covers it. A depth pre-pass as Vulkan writes it: a
/// subpass of colour tested against what the one of the depth alone
/// left, the green that one drew in nowhere. A subpass of no attachment
/// at all: its framebuffer of no views made, one past either of the
/// device's sizes refused, as is a null for a pass of one view, and an
/// occlusion query counting the pixels of a render area away from the
/// framebuffer's corner and none outside it. Each of 17 changes put back
/// fails at least one of them. The blend skipped where there is no
/// colour is not among them: it saves work and changes nothing a test
/// can see.
///
/// 114: **A subpass of no attachment at four samples a pixel.** Item 61's
/// K8 of docs/facet-vulkan10.md, its last row on the cores: such a
/// subpass has no count of its own and draws at its pipelines', one of
/// `framebuffer_no_attachments_sample_counts` (Vulkan's "rules for a
/// zero-attachment subpass", VUID-VkGraphicsPipelineCreateInfo-subpass-00758),
/// and that mask held the 1 bit alone in 1.113. CreateGraphicsPipelines
/// takes a pipeline of four for a subpass of no attachment, and of no
/// other count than its attachments' for any other subpass. The port is
/// v3dv's: it starts a subpass's frame at one sample where no attachment
/// says otherwise and, before the first draw of a pipeline of four,
/// starts it again with MSAA (`cmd_buffer_restart_job_for_msaa_if_needed`,
/// v3dv_cmd_buffer.c:2655-2730, guarded by the job's `draw_count`, which
/// is counted at 2912). So the cores' first draw in such a subpass lays
/// its tiles again at four and begins the frame again, and the frame
/// counts its draws (`Stats.draws`). A pipeline of another count after
/// the first draw, which Vulkan does not allow while
/// `variable_multisample_rate` is off (VUID-vkCmdBindPipeline-pipeline-00781),
/// draws at the first's, as v3dv's does. The tiles are laid again over
/// no surface, so a pipeline of four bound in a subpass of an attachment
/// of one, which Vulkan does not allow either
/// (VUID-vkCmdDraw-renderPass-02684), draws at the attachment's count.
/// The no-attachments mask holds the 4 bit on a device with
/// `can.colorless_subpasses` that draws four, so the cores meet all of
/// Vulkan's 106 limits and the limits test's pin is 0. The V3D keeps the
/// 1 bit until item 43's V3D half and item 61's V8.
///
/// Tests: the cores say the 4 bit, and say the 1 bit alone described
/// without `colorless_subpasses`, as the V3D is; the limits test's pin is
/// 0. A subpass of no attachment at all takes a pipeline of four and one
/// of one; an occlusion query counts every sample a triangle in eighths
/// of a pixel covers at four, every pixel whose centre it covers at one,
/// and at four again after a pass of one. Two pipelines of different
/// counts in one subpass count at the first's, in either order. Over a
/// colour, a depth and a stencil attachment of one sample, a pipeline of
/// four is refused, and bound all the same draws at one: the colour
/// drawn at the triangle's centres, and each counting them. Each of
/// 14 changes put back fails at least one of them.
///
/// 115: **A pipeline of no fragment stage.** The cores' half of item 85
/// of docs/facet-vulkan10.md: CreateGraphicsPipelines refused a pipeline
/// without a fragment stage, though Vulkan 1.0 asks for a vertex stage
/// alone (VUID-VkGraphicsPipelineCreateInfo-stage-02096), and the shadow
/// map's pipeline - a depth drawn, no colour - is the program that leaves
/// it out. The port is lavapipe's: it binds `noop_fs`, a fragment shader
/// of no instructions built once for the device (lvp_device.c:2048-2052),
/// where a pipeline has none (lvp_execute.c:552-554). Here that is
/// `noFragment`, a function that writes nothing and drops no pixel, and
/// no varyings are checked against it. Vulkan leaves what lands in a
/// colour attachment undefined; llvmpipe blends a colour store it never
/// writes (lp_state_fs.c:826-832), and here each colour attachment's write
/// mask is 0, so it keeps what it held. The function has the room of as
/// many colours as the subpass draws together. Alpha to coverage changes
/// no sample, as llvmpipe applies it only where the shader writes colour 0
/// (lp_state_fs.c:1181-1185). The V3D refuses such a pipeline, there
/// being no SPIR-V for its back end to compile, until v3dv's no-op
/// fragment shader is ported (v3dv_pipeline.c:2616-2642).
///
/// Tests: the shadow map's pass drawn by a pipeline of the vertex stage
/// alone writes the same depths as one with a fragment function, and its
/// vertex function's three varyings are taken, where a fragment function
/// of none beside them is refused. Over two colour attachments drawn
/// together, each keeps its clear while an occlusion query counts every
/// pixel drawn. With alpha to coverage at four samples, a function's alpha
/// of 0 covers no sample and no function leaves every sample the triangle
/// covers. Each of 5 changes put back fails at least one of them.
///
/// 116: **A subpass drawn a part for each colour attachment, played the
/// same way in each.** Item 87 of docs/facet-vulkan10.md, found by a
/// test while scoping item 86. Without `SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER`
/// a subpass of several colour attachments is a part for each, its
/// commands played again from its begin for each part (item 80), and two
/// things the replay did were not what the subpass does once. Every part
/// wrote back a depth or a stencil the subpass loads and stores, so the
/// parts after the first read in what the first had left and tested
/// against that: a quad under a LESS test over a depth cleared to the
/// furthest left every colour attachment past the first as it was
/// cleared, and a stencil test of what the subpass began with did the
/// same. Only the last part writes them back now, so each reads in what
/// the subpass began with and they all leave the same, which a later
/// subpass reading the depth from the last part (1.52) already assumed.
/// The plan is both devices', so the V3D's parts follow it. And a query
/// counted each draw once for each part: an occlusion query read twice
/// the samples that passed, a statistics query twice the vertices. A
/// draw counts in the first part alone now, and on the V3D the frames of
/// the parts after it leave the hardware's counter stopped, as a frame
/// with no query does (`tallyFor`; unchecked on the board). Mesa has no
/// such replay to port: llvmpipe maps a tile of every colour buffer as
/// the tile begins and shades it once for all of them
/// (`lp_rast_tile_begin`, lp_rast.c:107-137), so a draw is tested and
/// counted once (`vis_counter`, lp_rast.c:123 and 635-675). The replay is
/// facet's until item 80 on the cores and item 55 on the V3D.
///
/// Tests: over a depth of `d16_unorm` and a stencil of `s8_uint`, each
/// loaded and stored, a subpass of two colour attachments apart is two
/// parts that both read the plane in and of which the last alone writes
/// it back; a quad drawn nearer than the depth, or where the stencil is
/// 0 and counting it up, colours both attachments everywhere, and leaves
/// its depth, or the stencil counted up once. Over the same two
/// attachments, an occlusion query over the pass and one inside its
/// subpass each count every pixel once, and a statistics query six
/// vertices given, six shaded and two triangles clipped. Each of 5
/// changes put back fails at least one of them.
///
/// 117: **An occlusion query and a statistics query, counted at once.**
/// Item 88 of docs/facet-vulkan10.md, found with item 87. Vulkan lets a
/// query of each type be active together and no two of one type
/// (VUID-vkCmdBeginQuery-queryPool-01922), so an occlusion query and a
/// pipeline-statistics query may be begun one after the other. The cores'
/// player kept one query, and CmdBeginQuery replaced it: an occlusion
/// query begun before a statistics query counted nothing after that.
/// The port is llvmpipe's list of every query begun, each binned into
/// every tile (`active_queries`, lp_setup.c:1475-1483, taken out at
/// 1564-1577), here a place for each type that counts
/// (`_queries.Active`), with a draw and a dispatch adding to the counters
/// of both. CmdEndQuery takes out the one it ends and leaves the other
/// counting. The V3D has occlusion pools alone, its statistics pools
/// being refused, so one is all it can have.
///
/// Tests: an occlusion query and a statistics query begun one after the
/// other, and ended one after the other, around two passes of a triangle
/// with one of them ended between: the one begun second and ended first
/// counts the one pass, the other both, either way round. Each of 6
/// changes put back fails it.
///
/// 118: **A colour reference of ATTACHMENT_UNUSED.** Item 86 of
/// docs/facet-vulkan10.md, found while doing item 43. Vulkan 1.0 lets a
/// subpass's colour attachment be ATTACHMENT_UNUSED: what the fragment
/// shader writes at that location is discarded, and the locations after
/// it keep their attachments. CreateRenderPass refused it as an
/// attachment past the last. Mesa's render pass gives such a reference
/// no image view (vk_render_pass.c:1924-1930), and lavapipe gives it no
/// colour buffer (lvp_execute.c:1984-1999). Here, a subpass drawn a part
/// for each colour attachment, the way every Vulkan program's is, has no
/// part for it. Each part carries the location of its colour
/// (`Part.output`), which the fragment function writes, which picks its
/// blend state and the clear CmdClearAttachments names, and at which its
/// target says it has no alpha. The last was set at the first place and
/// read at the part's number, so a part past the first over an
/// `r5g6b5_unorm_pack16` attachment blended by an alpha it has not got;
/// it is set at the location now. A query counts the first part by its
/// number (`player.part`). The blend state is held to the subpass's
/// colours as Vulkan counts them, the unused ones too (`Subpass.color_count`,
/// VUID-VkGraphicsPipelineCreateInfo-renderPass-07609). A subpass whose
/// every colour is unused is drawn as a subpass of none. One whose colours
/// go together refuses an unused one, a plane of the tiles with no image
/// behind it being nothing the target has yet (item 80), and a resolve
/// attachment for an unused colour is refused
/// (VUID-VkSubpassDescription-pResolveAttachments-00847). The V3D reads a
/// part's location the same way; unchecked on the board.
///
/// Tests: three colour references, the second unused, are two parts at
/// locations 0 and 2, taking three blend states and refusing two. A
/// left-half quad colours the first attachment at location 0 and the
/// second by the third blend state. Each keeps its own clear over the
/// right half. A clear of location 1 changes nothing, and one of location
/// 2 clears the second attachment alone. An occlusion query counts the
/// draw once. Two unused references over a depth are one part of no
/// colour that keeps the quad's depth, its pipeline taking two blend
/// states. An unused reference drawn together, a resolve for one, and a
/// reference past the attachments are refused. Past an unused reference,
/// the one part over a 565 attachment blends a destination alpha of 1,
/// and its query counts both draws. Each of 12 changes put back
/// fails at least one of them.
///
/// 119: **An image drawn into and sampled, on the cores.** The cores' half
/// of item 48 of docs/facet-vulkan10.md. Vulkan requires B8G8R8A8 and
/// R8G8B8A8 to be drawn into and sampled in optimal tiling, and has no way
/// to refuse the two together; CreateImage refused an image of both, so a
/// program drew into rows and copied them into a texture, a copy no Vulkan
/// program makes. Mesa renders into a texture's own memory: llvmpipe lays a
/// texture out one way whatever it is bound as (`llvmpipe_texture_layout`,
/// lp_texture.c:154-223), its rasteriser writes the level and the layer a
/// surface names (`init_scene_texture`, lp_scene.c:159-185), and its
/// sampler reads the same bytes. Here an image made SAMPLED beside
/// COLOR_ATTACHMENT or INPUT_ATTACHMENT, of one sample or four, is kept in
/// rows and sampled where it lies (`_image.sampledRows`), as a sampled
/// depth and a sampled image of four samples already were. Every rows image
/// in optimal tiling may have levels now, the whole chain, laid out as
/// depth's levels have been since 1.63, and the format query says so:
/// Vulkan's `maxMipLevels` is the whole chain for every optimal image
/// whatever its usage, and the query answered 1 for a colour attachment.
/// `_image.depthPitch`, `depthLevelBytes` and `depthLevelAt` are
/// `levelPitch`, `levelBytes` and `levelAt` for that reason, and
/// `rowLayers` is `rowLevels`. A pass draws into its view's level and layer
/// (`_play.zig` `surfaceAt`, which a resolve attachment's goes through as
/// well), a copy, a blit and a clear reach the level they name
/// (`_transfer.zig` `spanOf`), a framebuffer is held to its attachments'
/// levels, and an input attachment's view holds its level's rows. A texture
/// kept in rows is not read in blocks by a fixed form compiled for its
/// format: it is drawn through the run-time sampler (`shader.textured`).
/// The V3D refuses such an image, its images lying in a layout of its own
/// (`Ops.texture_memory`), and the format query there says so; its half is
/// v3dv's store and load of the UIF layout and its TLB clear.
///
/// Tests: on a 32 x 32 image of three levels and two layers, of each of the
/// three formats, a clear of every level and layer, a pass drawing into
/// level 1 of layer 1 through a view of it, and a blit of that level into
/// level 2 leave each in its own rows, a sampler reads each level back at
/// its lod, and the fixed form reads the level its view names. Four samples
/// resolved into level 1 of the other layer fill that level's rows alone,
/// and the view of it holds them, at their own pitch, for an input
/// attachment. A framebuffer wider than the level, its colour attachment's
/// or its resolve attachment's, is refused. The format query answers the
/// whole chain of levels for a colour attachment, sampled or not, and
/// CreateImage takes them and refuses one level more; on a device of a
/// layout of its own both refuse. Each of 14 changes put back fails at
/// least one of them.
///
/// 120: **An image view's component swizzle.** Item 41 of
/// docs/facet-vulkan10.md. Vulkan 1.0 lets every view take any of its
/// seven sources in each of the four channels, with no feature or limit
/// gating it; CreateImageView refused all but the identity. lavapipe hands
/// the view's four to the sampler view (`lvp_create_samplerview`,
/// lvp_image.c:379-382) and llvmpipe swizzles each sample once it is made
/// (`apply_sampler_swizzle`, lp_bld_sample_soa.c:3954-3956). Here a
/// texture carries the view's swizzle (`texture.Swizzle`,
/// `Texture.swizzle`), and every read of a texel applies it: a sample by a
/// sampler or by a fixed form's sampling, `colorAt`, `partsAt` and
/// `wholesAt`. It is applied to each texel as it is read rather than once
/// a sample is made, which comes to the same, a channel taken or a
/// constant being mixed alike before a filter or after it. The border and
/// what a comparison gave are swizzled as well, Vulkan replacing a texel
/// and comparing a depth before it swizzles, and a comparison reads the
/// texel as it lies (`readColor`). The fixed form's fast path reads
/// texels as they lie, so a view that swizzles goes through the run-time
/// sampler, as llvmpipe's linear path takes no swizzle
/// (`lp_linear_check_sampler`, lp_linear_sampler.c:918-924). A swizzle of
/// a depth takes 0 from the green and the blue and 1 from the alpha,
/// lavapipe's `conv_depth_swiz` (lvp_image.c:337-347, 389-396); a view of
/// one that swizzles nothing keeps the grey a depth reads as, where Vulkan
/// reads (D, 0, 0, 1), which is item 89, found here. The V3D's TMU takes
/// the view's four over the format's own, v3dv's
/// `util_format_compose_swizzles` (v3dv_image.c:828-831) packed into the
/// texture shader state (`pack_texture_shader_state_helper`,
/// v3dvx_image.c:72-75), in `tiling.writeTextureState`; unchecked on the
/// board. A framebuffer refuses a view that swizzles
/// (VUID-VkFramebufferCreateInfo-pAttachments-00884). A storage image and
/// an input attachment may not be one
/// (VUID-VkWriteDescriptorSet-descriptorType-00336), which is left to the
/// program, UpdateDescriptorSets having no result to refuse with. A value
/// that is none of the seven is refused as before.
///
/// Tests: each of the seven sources in each channel is taken, and a value
/// past them refused. A view that takes red from the blue, green from
/// zero, blue from one and alpha from the red reads its texels so through
/// `colorAt`, `partsAt` and `wholesAt`, a texel it does not hold reads the
/// swizzled zero, a sampler reads it nearest and mixed, its border and a
/// 3D texture's past its last slice swizzled too, and a comparison reads
/// its red as it lies. A fixed form of the texture's own format draws it
/// swizzled, through the run-time sampler, where the plain view takes the
/// fast path. A depth's view of one, red, green and alpha resolves to one,
/// red, zero and one, and its comparisons - always, never, and greater and
/// less than a depth of a quarter, nearest and mixed - compare the depth
/// as it lies and read swizzled. A
/// framebuffer refuses a view that swaps red and blue and takes one whose
/// swizzle is given as the identity's own sources. The V3D's texture state
/// packs the composed four, for a format of its own swizzle and for one
/// without, and the board probe draws a swizzled view. Each of 20
/// changes put back fails at least one of them.
///
/// 121: **A depth and a stencil read as Vulkan reads them.** Item 89 of
/// docs/facet-vulkan10.md, found while doing item 41. A sample of a depth
/// that does not compare read it as an opaque grey, (D, D, D, 1), and so
/// did a fixed form's and a generated shader's; Vulkan converts the texel
/// by "(0,0,0,1) for missing (R,G,B,A) components" (13.2.2), so it reads
/// (D, 0, 0, 1). llvmpipe reads a depth or a stencil as the grey this
/// library does, "Correct swizzling will be handled by
/// apply_sampler_swizzle() later" (`lp_build_format_swizzle_soa`,
/// lp_bld_format_soa.c:82-101), and lavapipe turns the swizzle of every
/// view of one, the identity's too, so that the green and the blue read 0
/// and the alpha 1 (`conv_depth_swiz`, lvp_image.c:337-347, 389-396).
/// Here the texels of every view of a depth or a stencil take that rule
/// (`createimageview.zig` `depthRead`), where 1.120 gave it only to a view
/// that swizzles. So such a view reads (D, 0, 0, 1) through a sampler, a
/// fixed form, `colorAt` and `partsAt`, what a comparison gave stands in
/// the D, (1, 0, 0, 1) for a pass and (0, 0, 0, 1) for a fail, and a texel
/// it does not hold reads (0, 0, 0, 1). The view itself keeps the swizzle
/// the program gave it, which a framebuffer asks to be the identity and
/// which the V3D's TMU will take over the format's own, v3dv's depth
/// formats being `SWIZ_X001` (v3dvx_formats.c:204-206); the V3D samples no
/// depth yet (item 58). The 8 bits through the colour path are every
/// format's; `partsAt` and a comparison read all 16.
///
/// Tests: of an image of a depth of a quarter and a stencil of 0x30, the
/// view of each plane that swizzles nothing reads (D, 0, 0, 1) and
/// (S, 0, 0, 1) through `colorAt` and a sampler, nearest and mixed, its
/// floats the depth at all 16 bits, a texel it does not hold (0, 0, 0, 1),
/// and a comparison (1, 0, 0, 1) where greater and (0, 0, 0, 1) where
/// less, nearest and mixed; a view that takes its alpha from the red and
/// its green from the alpha reads (D, 1, 0, D), composed over the rule; and
/// each view is still the identity. The tests that drew a sampled depth's
/// layers, levels and planes read its red alone, a shadow sample passes
/// as red rather than white, and a stencil fetched past its last sample
/// reads (0, 0, 0, 1). The board probe's shadow checks say the same. Each
/// of 6 changes put back fails at least one of them.
///
/// 122: **A query counts in 64 bits.** Item 15 of docs/facet-vulkan10.md.
/// A query's counter was 32 bits, added to atomically by every part that
/// drew tiles and held at its highest, so a result asked for in 8 bytes
/// read 0xFFFFFFFF once more samples than that had passed; Vulkan's
/// values are 64 bits, and only a 4-byte result of one too big for it may
/// "either wrap or saturate" (17.2). llvmpipe keeps a 64-bit count for
/// each of its rasterizer threads (`llvmpipe_query.start` and `end`,
/// lp_query.h:45-46), each thread adding to its own (`lp_rast_end_query`,
/// lp_rast.c:665-688), and sums them when the query is read
/// (`llvmpipe_get_query_result`, lp_query.c:122-129, 196-206). A counter
/// here is kept so: `_query.lanes` lanes of 64 bits, one for each part a
/// frame's tiles are drawn in. A batch adds what it counted to the lane of
/// the part drawing its tile (`batched.zig` `countUp`, the part from
/// `Tile.part`), the queue's task what it counts - a draw's numbers, a
/// dispatch's, the V3D's frame - to the first lane, part 0 being its own,
/// and a value is the sum of the lanes (`_query.valueAt`). No lane has two
/// writers, so none needs an atomic add, which a 32-bit machine has not
/// got for 64 bits: a lane is loaded and stored whole where the machine's
/// words are 64 bits, and a partial result read on a 32-bit one may catch
/// a lane between its two words. A 4-byte result is still held at
/// 0xFFFFFFFF. A counter takes 32 bytes of its pool, where it took 4.
///
/// batched.zig's tests had never run: the raster's tests did not name the
/// file, and a file no test names keeps its tests to itself. They run now,
/// the one already there passing as it stood.
///
/// Tests: a counter's lanes add up, one past 2^32 is read whole, and a
/// reset clears every lane; an occlusion count past 32 bits, of what each
/// part and the queue's task added, reads whole in 8 bytes and held at
/// 0xFFFFFFFF in 4; a batch's pixels and samples are counted in the lane of
/// its tile's part and in no other, at one sample a pixel and at four; and
/// a tile says which part draws it. Each of 8 changes put back fails at
/// least one of them.
///
/// 123: **FlushMappedMemoryRanges and InvalidateMappedMemoryRanges.** Item
/// 11 of docs/facet-vulkan10.md. Vulkan 1.0 has every implementation carry
/// the two, and a program written for memory that is not coherent calls
/// them; this library had neither. They are lavapipe's and v3dv's, which
/// answer `success` and look at nothing (`lvp_FlushMappedMemoryRanges` and
/// `lvp_InvalidateMappedMemoryRanges`, lvp_device.c:2390-2404;
/// `v3dv_FlushMappedMemoryRanges` and `v3dv_InvalidateMappedMemoryRanges`,
/// v3dv_device.c:2724-2738): every memory type that maps is host-coherent
/// on either device, so there is nothing to flush or invalidate, and a
/// range outside its mapping or off the atom is the program's mistake
/// (VUID-VkMappedMemoryRange-size-00685, -offset-00687), which no call has
/// to find. `FlushMappedMemoryRanges` is LVO -528,
/// `InvalidateMappedMemoryRanges` LVO -532, and `MappedMemoryRange`
/// Vulkan's VkMappedMemoryRange without sType and pNext, as every
/// structure here is until item 51, its offset 0 and its size `WHOLE_SIZE`
/// where it says nothing.
///
/// Tests: every memory type that maps is coherent and the atom is 64
/// bytes; both calls, through the library's table, answer `success` for a
/// range of two atoms and one to the end of the mapping, and leave the
/// mapped bytes as they were written. Each of 5 changes put back fails at
/// least one of them.
///
/// 124: **The three sparse calls.** Item 12 of docs/facet-vulkan10.md.
/// Vulkan 1.0 has every implementation carry
/// GetPhysicalDeviceSparseImageFormatProperties,
/// GetImageSparseMemoryRequirements and QueueBindSparse, whether or not it
/// binds memory sparsely; this library had none of them, though its
/// features and `sparse_properties` already said it binds none (1.82).
/// They are v3dv's, which binds none either: the two queries set their
/// count to 0 and write nothing
/// (`v3dv_GetPhysicalDeviceSparseImageFormatProperties`,
/// v3dv_formats.c:818-829; `v3dv_GetImageSparseMemoryRequirements`,
/// v3dv_device.c:3430-3438), which is what Vulkan has a device answer for
/// arguments without `IMAGE_CREATE_SPARSE_RESIDENCY` and for an image not
/// made with it, and the bind is refused with `error_feature_not_present`
/// (`v3dv_QueueBindSparse`, v3dv_queue.c:1170-1178), which no call a
/// program may make reaches: Vulkan has the queue be of a family with
/// `QUEUE_SPARSE_BINDING` (VUID-vkQueueBindSparse-queuetype), and none is.
/// They are LVO -536, -540 and -544. Beside them are Vulkan's sparse
/// structures - `SparseImageFormatProperties`,
/// `SparseImageMemoryRequirements`, `SparseMemoryBind`,
/// `SparseImageMemoryBind`, the three bind infos and `BindSparseInfo` -
/// with their flags and `QUEUE_SPARSE_BINDING`, the bind info without
/// sType and pNext, as every structure here is until item 51.
///
/// Tests: no family binds sparse memory and no feature says any is bound;
/// for two formats at one sample and four, and a 3D linear one, the
/// count comes back 0 and nothing is written; an image asks nothing of
/// sparse memory; a bind is refused and its fence is not signalled; and
/// the structures that carry no sType are Vulkan's sizes. Each of 6
/// changes put back fails at least one of them.
///
/// 125: **A texel buffer's offset is the limit's.** Item 79 of
/// docs/facet-vulkan10.md, found while filling the limits for item 16.
/// CreateBufferView asked a texel buffer's offset to be a multiple of the
/// format's texel size, which for the 12 bytes of three channels of 32
/// bits no power of two can say, so a program that aligned its offset to
/// the published `min_texel_buffer_offset_alignment`, 16, was refused for
/// those formats. Vulkan asks the limit alone
/// (VUID-VkBufferViewCreateInfo-offset-00926), and nothing here asks more,
/// a texel being read a byte at a time; so the offset is held to the
/// device's limit now. lavapipe and v3dv look no further at it
/// (`lvp_CreateBufferView`, lvp_image.c:785-817; `v3dv_CreateBufferView`,
/// v3dv_image.c:885-940); llvmpipe's limit is 16 too (lp_screen.c:288),
/// v3dv's the texture unit's 64 (`V3D_TMU_TEXEL_ALIGN`, v3d_limits.h:60),
/// which the V3D here will want once its texture unit reads a texel
/// buffer. A whole texel that is not a multiple of the limit, which was
/// taken, is refused, as Vulkan forbids it.
///
/// Tests: the limit is 16; for every format of the texel buffer grid a
/// view from byte 16 is made and is the whole texels past it, and for the
/// two of 12 bytes reads the words that lie there; and a whole texel short
/// of 16 is refused. Each of 4 changes put back fails at least one of them.
///
/// 126: **A blit says which formats it takes.** Item 32 of
/// docs/facet-vulkan10.md. FORMAT_FEATURE_BLIT_SRC and BLIT_DST did not
/// exist, so no format said either on either device, though CmdBlitImage
/// has been in the table since 1.16. They are set as v3dv sets them:
/// BLIT_SRC beside SAMPLED_IMAGE in optimal tiling, BLIT_DST beside
/// COLOR_ATTACHMENT in either tiling (`image_format_plane_features`,
/// src/broadcom/vulkan/v3dv_formats.c:169-182). R8_UNORM is a blit's
/// destination as well, as both of Mesa's drivers have it, and D16_UNORM
/// is blitted both ways, into an image of its own format and without a
/// filter (VUID-vkCmdBlitImage-srcImage-00231, -00232), as lavapipe has a
/// depth format (lvp_formats.c:93-104). The processor blits for both
/// devices, so the V3D's D16_UNORM says so although its texture unit
/// samples no depth. The whole numbers say neither: a blit carries a
/// colour of 8 bits a channel. That is 11 of the 47 formats Vulkan asks
/// BLIT_SRC of on the cores and 10 on the V3D, and 4 of the 38 it asks
/// BLIT_DST of on either; the rest wait on items 31, 34, 35, 36 and 37.
///
/// Setting them found three faults in what a blit reads and writes. The
/// colour of a source texel was read into 4 bytes: a texel of
/// R16G16B16A16_UNORM, 8 bytes, was not read at all and its colour made of
/// what lay in and past those 4; a texel of floats kept in rows, 8 or 16
/// bytes, was copied into them; and a float texel read as nothing even
/// where it fit, `_image.colorOfBytes` knowing no float format. It is read
/// into 16 now, and a float as a sample reads it. A blit into a depth
/// image wrote 2 bytes it never set; it moves the nearest pixel's depth
/// now, as lavapipe's blit of the depth aspect does (`handle_blit_image`,
/// src/gallium/frontends/lavapipe/lvp_execute.c:3040-3047). And a
/// compressed image kept in its blocks but made for the transfers alone
/// lay in rows with no texture laid over them, which a copy into it wrote
/// through: it is a texture whatever it is for.
///
/// Tests: of every format, each that says BLIT_SRC is made for the
/// transfers alone where CreateImage makes such an image, and sampled,
/// copied into, and blitted into 8888 as the colour a sample reads, worked
/// out by the decoders an image is unpacked through; each that says
/// BLIT_DST is blitted into in each tiling that says so and read back in
/// its own bytes; D16_UNORM is blitted into itself turned round; and no
/// whole number, stencil or linear source says a blit. Each of 10 changes
/// put back fails it.
///
/// 127: **The five formats Vulkan asks for that had no value.** Item 31 of
/// docs/facet-vulkan10.md. B4G4R4A4_UNORM_PACK16, A1R5G5B5_UNORM_PACK16
/// and A8B8G8R8_SNORM, _UINT and _SINT_PACK32 carry features Vulkan 1.0
/// asks of every device, and `facet.Format` named none of them, so a
/// program could not even ask. The three A8B8G8R8 words are the bytes of
/// the R8G8B8A8 format of the same name on a little-endian machine, as
/// the `_unorm` and `_srgb` pair already were, and each is now what its
/// R8G8B8A8 form is: the same texel buffer, the whole numbers the same
/// texture where the device keeps them, and the same features on either
/// device, as v3dv gives each pair the one texture type
/// (src/broadcom/vulkan/v3dvx_formats.c:131-134, :191-195). The two words
/// of 16 bits are unpacked into 8 bits a channel as they are copied in, on
/// every device, as ETC2 is (`_decode.texel`), each channel widened by
/// repeating its bits as R5G6B5's are: sampled, filtered, a blit's source
/// and copied into, in optimal tiling. v3dv samples both where they lie
/// (v3dvx_formats.c:187, :190), which no sampler here does. That meets
/// all B4G4R4A4 is asked and the sampled half of A1R5G5B5, whose
/// attachment half waits on item 36 with the other colour attachments,
/// and BLIT_SRC for 13 of the 47 formats on the cores and 12 on the V3D.
/// D32_SFLOAT, the sixth format the item named, is item 35's.
///
/// Tests: each A8B8G8R8 word says what its R8G8B8A8 form says on either
/// device, and the two of 16 bits say SAMPLED_IMAGE, the filter, BLIT_SRC
/// and TRANSFER_DST on either; a function sees the same of a texel-buffer
/// view of each A8B8G8R8 word as of its R8G8B8A8 form over the same
/// bytes, and something different for each of the five kinds; images of
/// the whole numbers keep R8G8B8A8's texels, copy back byte for byte,
/// clear to the numbers given, and are refused where the device keeps no
/// whole numbers; images of the two words of 16 bits are refused in
/// linear tiling and for the transfers alone, and hold the colour each
/// word is sampled as; and the blit test blits both. Each of 15 changes
/// put back fails at least one of them.
///
/// 128: **A dispatch has no more groups than it can count.** Item 29 of
/// docs/facet-vulkan10.md, the part of it that was left. maxComputeWorkGroupCount
/// said 2^32 - 1 on each axis, and a dispatch counts its groups in 64
/// bits and multiplies that count again to cut the groups into parts
/// (`_compute.dispatch`), so the largest dispatch it admitted, 2^96 groups,
/// overflowed the count: a safe build stops there, and a fast one runs
/// the wrong groups. It is 65535 on each axis now, as llvmpipe's grid has
/// it (`llvmpipe_init_compute_caps`, src/gallium/drivers/llvmpipe/
/// lp_screen.c:167-169) and the V3D's dispatcher (`V3D_MAX_CSD_WG_COUNT`,
/// src/broadcom/common/v3d_limits.h:81), which is Vulkan's floor. The
/// item's other three numbers have been there since 1.82, where the limits
/// became Vulkan's: maxFragmentInputComponents is the vertex outputs' 64,
/// maxFragmentOutputAttachments the four colours a subpass holds, and
/// maxFragmentCombinedOutputResources 0xFFFF, which is maxPerStageResources
/// and so bounds the same descriptors and colours. The V3D's 1 for each of
/// the two fragment outputs is item 55's: a QPU fragment program writes
/// one colour.
///
/// Tests: the largest dispatch the limits admit, times the parts a
/// dispatch is cut into, fits in 64 bits, beside Vulkan's floor of 65535,
/// which was held already. Putting the old number back fails it.
///
/// 129: **Events.** Item 9 of docs/facet-vulkan10.md. Vulkan 1.0 has every
/// implementation carry CreateEvent, DestroyEvent, GetEventStatus,
/// SetEvent, ResetEvent, CmdSetEvent, CmdResetEvent and CmdWaitEvents, and
/// no feature to say a device has none; the library had none of them. They
/// are LVO -548 to -576, ported from lavapipe, whose queue plays a command
/// buffer as this one does, one command after the other. An event is an
/// exec waitable, as a fence and a semaphore are (sync/_sync.zig), made
/// reset as lavapipe's is (`lvp_CreateEvent`, src/gallium/frontends/
/// lavapipe/lvp_device.c:2708-2727), set by SetEvent and reset by
/// ResetEvent at once (:2754-2772), and read by GetEventStatus, which
/// answers `event_set` or `event_reset` - the codes 1.80 added for it - and
/// `error_device_lost` once the device is lost, as v3dv's does
/// (`v3dv_GetEventStatus`, src/broadcom/vulkan/v3dv_event.c:451-459).
/// CmdSetEvent, CmdResetEvent and CmdWaitEvents are three commands of the
/// stream, which both drivers play through one function, beside the
/// barrier: the set and the reset as lavapipe's `handle_event_set2` and
/// `handle_event_reset2` (lvp_execute.c:3401-3422), and the wait as
/// `handle_wait_events2` (:3424-3433), which holds the queue until each
/// event is set and leaves it set - sleeping in WaitForAny where lavapipe
/// spins, so that a SetEvent wakes it. The work before a set is done when
/// it is played, on either device, and so is all the work before a wait.
/// CmdWaitEvents records the wait alone: the barrier Mesa's runtime
/// records after it (`vk_common_CmdWaitEvents`,
/// src/vulkan/runtime/vk_synchronization.c:307-370) is CmdPipelineBarrier's,
/// which changes nothing here, and no event at all records nothing, as
/// there.
///
/// Tests: events are made reset, and set and reset by the host and by a
/// queue's work, a secondary command buffer's too; a wait for one the
/// queue set before and one the host set before the submission lets the
/// work after it go on and leaves both set; a wait for no event records
/// nothing; and a lost device answers `error_device_lost`. Each of 15
/// changes put back fails them. C:test/FacetProbe has a queue's task wait
/// for an event the host sets only once the work is submitted, which the
/// host tests cannot: there the task that submits plays the work.
///
/// 130: **A pipeline cache's four calls.** The first half of item 10 of
/// docs/facet-vulkan10.md. Vulkan 1.0 has every implementation carry
/// CreatePipelineCache, DestroyPipelineCache, GetPipelineCacheData and
/// MergePipelineCaches; the library declared the handle, took it in both
/// pipeline calls and made none. They are LVO -580 to -592, as lavapipe has
/// them (src/gallium/frontends/lavapipe/lvp_pipeline_cache.c:26-103): a
/// cache holds no pipeline, is made from initial data it does not read and
/// merged to no effect, and GetPipelineCacheData hands out Vulkan's header
/// of 32 bytes alone, its numbers least significant byte first - its size,
/// version one, and the device's `vendor_id`, `device_id` and
/// `pipeline_cache_uuid` - with `incomplete` and nothing written where
/// there is no room for it. What it gives is a header and no pipeline, and
/// data from anywhere else leaves a cache empty in Vulkan as well, so the
/// initial data has nothing in it to take. The SDK has Vulkan's
/// PipelineCacheCreateInfo, without sType and pNext as every structure is
/// until item 51, PipelineCacheHeaderVersion and
/// PipelineCacheHeaderVersionOne. That is the cores' cache whole, as it is
/// lavapipe's. The V3D compiles a pipeline's programs since 1.76, and
/// keeping them is the item's other half, v3dv's cache.
///
/// Tests: the header is 32 bytes of the device's own numbers - set for the
/// test to the V3D's, the cores' being 0 - with nothing after it; with no
/// room for it nothing is written and the size is 0; a cache made from
/// what one gave gives the same; caches merge; and a pipeline is made with
/// one. Each of 13 changes put back fails them. C:test/FacetProbe holds
/// each device's header against its properties.
///
/// 131: **Views of another format.** The cores' half of item 42 of
/// docs/facet-vulkan10.md. Vulkan 1.0 has an image made
/// IMAGE_CREATE_MUTABLE_FORMAT take views of a format compatible with its
/// own - of the same bytes a texel for a colour format, the other of its
/// pair for a block format, none for depth or stencil - each of which
/// reads and writes the same texels its own way. The library had no such
/// flag, and CreateImageView took the image's own format alone. The SDK
/// has IMAGE_CREATE_MUTABLE_FORMAT, `1 << 3` as Vulkan has it, and a
/// view's format may be another compatible one where the image was made
/// with it. That is lavapipe's view, which hands the view's format to the
/// sampler view, the image view and the surface over the one resource
/// (`lvp_CreateImageView`, src/gallium/frontends/lavapipe/lvp_image.c:483;
/// `add_img_view_surface`, lvp_execute.c:1520-1525), llvmpipe keeping
/// every format's texels as they lie (`llvmpipe_texture_layout`,
/// src/gallium/drivers/llvmpipe/lp_texture.c:154-223).
///
/// The cores kept an 8888 texel spread over 64 bits, which no view of
/// R32_UINT can read, so an image made with the flag keeps its texels as
/// they lie: B8G8R8A8's as the word PACKED_TEXELS keeps (since 1.48),
/// R8G8B8A8's as the four bytes the rows of a sampled image of four
/// samples keep (`texture.Format.rgba8`, since 1.110), and every other
/// format as the cores keep it already. A view of another format takes
/// the same texels with a texture format of its own (`_image.readAs`), a
/// framebuffer and the cores' surfaces take the view's format, and a copy
/// moves such an image's bytes as they lie, as it does a float image's.
/// CreateImage and the format query refuse the flag where a compatible
/// format whose features take the image's usage could not be read where
/// the texels lie (`_image.shapeFor`): an R5G6B5 image to sample,
/// B4G4R4A4 being sampled and kept unpacked, and a B8G8R8A8 image both
/// drawn into and written through, whose rows have no texture to write
/// R8G8B8A8 through. A format kept unpacked refuses it too, and so does
/// the V3D, whose half is v3dv's: the texture state and the render
/// target type of the view's format (`create_image_view`,
/// src/broadcom/vulkan/v3dv_image.c:742-845, the texture type at
/// v3dvx_image.c:77), v3dv making every image MUTABLE
/// (v3dv_image.c:518-522).
///
/// Tests: an R8G8B8A8 image made with the flag keeps its bytes as they
/// lie, and views of R32_UINT, R8G8B8A8_UINT, B8G8R8A8_UNORM and
/// R16G16_UNORM read them each its own way, two of them sampled as well;
/// views of another size, of depth and stencil, and of a format whose
/// features do not take the image's usage are refused; what a view
/// writes the copies find again where it lies, a copy to an image without
/// the flag moves the colours, and a clear is the bytes of its colour; a
/// pass draws through a view of R8G8B8A8 of a B8G8R8A8 image, whose
/// framebuffer takes the view's format and not the image's, and a later
/// subpass reads the pixels as an input attachment each view's own way; a
/// block image takes a view of the other of its pair and not of another
/// pair; the format query and CreateImage agree for each format and usage
/// tried; and a device of a layout of its own refuses the flag. Each of 22
/// changes put back fails them. C:test/FacetProbe has the cores read and
/// write such an image through a storage view of R32_UINT, and a device
/// whose format query refuses the flag refuse the image as well.
///
/// 132: **CmdCopyImage between two formats of one size.** Item 90 of
/// docs/facet-vulkan10.md, found while doing item 42. Vulkan copies an
/// image into another of any format of its size - "Color formats with the
/// same texel block size are considered size-compatible", and copies are
/// made between such formats (58.1.8, which
/// VUID-vkCmdCopyImage-srcImage-01548 asks of the two) - and what it
/// copies is the bits. The cores copied some of those pairs only: none
/// where one image kept its texels as it was given them and the other not,
/// or both did in formats of their own - R8G8B8A8_UNORM into R32_UINT,
/// R16G16_UNORM into R32_SFLOAT - none between block images of two
/// formats, BC1 into BC4 among them, and none at all between a block image
/// and a texel one. Now a texel goes as the bytes a buffer holds it in,
/// which `_image.readTexel` and `writeTexel` already moved whatever the
/// format, between any two uncompressed images of one size; two block
/// images copy their blocks where the blocks are of one size; and a block
/// image and an uncompressed one whose texel is as large as its block copy
/// each block as a texel (`copyAcross`), the region's offsets each in its
/// own image's texels and its extent in the source's, as Vulkan
/// size-adjusts it (26.3). That is lavapipe's copy, which hands each one
/// to `resource_copy_region` (`handle_copy_image`,
/// src/gallium/frontends/lavapipe/lvp_execute.c:2784-2867), and llvmpipe
/// copies the bytes as they lie (`lp_resource_copy`,
/// src/gallium/drivers/llvmpipe/lp_surface.c:86-116). The V3D plays the
/// copy through the same function, and of the formats it keeps only
/// B8G8R8A8 and R8G8B8A8 are of one size, which it copied already.
///
/// Tests: R8G8B8A8_UNORM into R32_UINT and back, B8G8R8A8_UNORM into
/// R16G16_UINT, R16G16_UNORM into R32_SFLOAT and R32_UINT into R32_SFLOAT
/// each give back the bytes copied in; BC6H_UFLOAT into BC6H_SFLOAT and
/// BC1 into BC4 the blocks; BC1's four blocks become an R32G32_UINT
/// image's four texels and those another BC1 image's blocks; a column of
/// blocks, one block and one texel go where the offsets say and nothing
/// else moves; and a block into a texel of another size takes nothing.
/// Each of 12 changes put back fails them.
///
/// 133: **What breaks Vulkan's rules is `error_validation_failed`.** Item
/// 81 of docs/facet-vulkan10.md. Vulkan lists `VK_ERROR_FEATURE_NOT_PRESENT`
/// for vkCreateDevice alone, and facet answered it from a dozen other
/// calls. vk.xml has `VK_ERROR_VALIDATION_FAILED` in version 1.0's own
/// block ("Retroactively promoted from VK_EXT_debug_report for
/// compatibility with VulkanSC"), with the extension's number,
/// -1000011001, and the specification says: "Any command returning a
/// VkResult may return VK_ERROR_VALIDATION_FAILED if a violation of valid
/// usage is detected." `facet.Result` has it now, and each refusal was read
/// against the valid usage of its call. Where a VUID forbids what was asked
/// of a device that reports what this one does, the answer is
/// `error_validation_failed`; where none does, facet refuses what Vulkan
/// allows, and that keeps `error_feature_not_present` until the item that
/// takes the refusal away. Mesa's drivers look for neither and answer
/// neither, but for v3dv's QueueBindSparse, which answers
/// `VK_ERROR_FEATURE_NOT_PRESENT` (src/broadcom/vulkan/v3dv_queue.c:1172-1178),
/// a code Vulkan does not list for the call.
///
/// Moved, 35 places: a command buffer level, a buffer view of a buffer not
/// made for one, a pipeline layout past `max_bound_descriptor_sets` or
/// `max_push_constants_size`, a swapchain's usage, layers or present mode
/// that the surface has not got, QueueBindSparse on a queue that binds
/// nothing, a workgroup past the compute limits, a kind of descriptor, a
/// sampler's filter, mipmap mode, address mode, compare operation or border
/// colour, a query kind or statistic none of Vulkan's, statistics without
/// the feature; and of a pipeline, the vertex bindings, strides, attributes
/// and locations past the limits, the topologies of adjacency, a polygon
/// mode, blend factor or blend operation none of Vulkan 1.0's, a sample
/// count no subpass can have, a feature the device reports false
/// (`depth_clamp`, `depth_bounds`, `independent_blend`, `logic_op`,
/// `multi_viewport`, `dual_src_blend`, `sample_rate_shading`,
/// `alpha_to_one`), and more floats for a patch than the library carries;
/// and of a render pass, no subpass, a subpass bound to compute, more colour
/// attachments than `max_color_attachments`, a flag none of Vulkan's or
/// facet's. Kept, 39: a draw's vertex count (item 23), what the V3D has not
/// got that Vulkan requires, specialization constants, occlusion queries
/// where none are counted, a depth bias where none is taken, the render
/// pass's bounds of four subpasses and eight attachments, sample counts no
/// device draws in a render pass, depth and stencil the device does not
/// keep, a binding numbered past 255, the descriptors past what a set
/// holds, and the V3D's refusals of a pipeline.
///
/// Found while reading the VUIDs: CreateSampler refused a border colour
/// that is none of Vulkan's wherever it was given, and Vulkan asks for one
/// of its own only where an address mode clamps to the border
/// (VUID-VkSamplerCreateInfo-addressModeU-01078); elsewhere it is not
/// read, and it is taken now. And `error_initialization_failed` is
/// answered for invalid usage too, from calls Vulkan does not list it for:
/// item 91.
///
/// Tests: the 22 that expected `error_feature_not_present` of these expect
/// `error_validation_failed`; a pipeline layout of a set more than the
/// device binds, or push constants past its limit or starting past it, is
/// refused, and as many made; a query pool of a kind none of Vulkan's, and
/// of statistics on a device whose features say it counts none, is
/// refused, and occlusion queries where none are counted stay
/// `error_feature_not_present`; a render pass of five colour attachments,
/// of no subpass, or of a subpass of compute is refused, and of four made;
/// a sampler of a filter, mipmap mode or address mode none of Vulkan's, or
/// of such a border colour where an address mode clamps to it, is refused,
/// and that colour taken where none does; a pipeline of a binding or a
/// location past sixteen, of seventeen attributes, of lines with adjacency,
/// a logic op, or two viewports or none is refused; so is a swapchain of
/// two layers or of mailbox; a binding numbered 256 stays
/// `error_feature_not_present`; and the code is Vulkan's number. Each of
/// 38 changes put back fails them. C:test/FacetProbe expects the new code
/// for a workgroup over the limits.
///
/// 134: **What breaks Vulkan's rules and answered
/// `error_initialization_failed`, or a memory code, is
/// `error_validation_failed`.** The first half of item 91 of
/// docs/facet-vulkan10.md. Vulkan has `VK_ERROR_INITIALIZATION_FAILED` mean
/// "Initialization of an object could not be completed for
/// implementation-specific reasons", and of Vulkan 1.0's calls and the
/// surfaces' lists it for vkCreateInstance, vkEnumeratePhysicalDevices,
/// vkCreateDevice and vkCreateSwapchainKHR; facet answered it at 66 places,
/// most of them for what was asked wrongly. Each was read against its
/// call's valid usage, as 1.133's were.
///
/// Moved, 52 places: a command buffer ended that is not recording; a
/// command pool or a queue of a family there is not, more than one queue,
/// or two infos for one family; a descriptor pool of no sets; a binding
/// named twice; a push constant range off 4 bytes or of none; a query pool
/// of no queries, or of statistics that count none; a swapchain not of
/// the surface's size; a sampler of unnormalized coordinates beside what
/// Vulkan does not allow with them; a buffer view of a buffer without
/// memory, off its alignment, or of a range not of whole texels; of a
/// pipeline, a subpass the pass has not got, an
/// attribute of a binding not given, a tessellation state missing where
/// there are tessellation stages, or a topology or control points it does
/// not take, a patch list without them, samples other than the subpass's,
/// a stencil or depth compare operation or a stencil op none of Vulkan's, a
/// blend count other than the subpass's colours, a viewport state, or its
/// viewports or scissors, missing, and blend constants for each attachment
/// counted past the 4 colours a subpass may have, which nothing reaches;
/// of a render pass, a reference to an attachment there is not, inputs
/// that are null where they are
/// counted, attachments of one subpass of different samples, a resolve for
/// an unused colour, of one sample or into more than one or another format,
/// a colour that is the depth attachment as well or is named twice, and an
/// attachment one subpass draws as a colour and another as a depth, which
/// nothing reaches either; of a
/// framebuffer, views that do not fit its pass - another number of them,
/// none where it has some, other samples, a swizzle, an image not made for
/// the attachment or of another format, fewer layers than the
/// framebuffer - and a size or layers of none or past the device's limits.
///
/// Split, 6: three of CreateFramebuffer's, a view smaller than the size,
/// which is `error_validation_failed` for an image smaller than it and
/// `error_feature_not_present` for a level smaller than it of an image
/// that is not (item 92); a subpass reading its own depth attachment,
/// `error_validation_failed` for an attachment of a colour format and
/// `error_feature_not_present` for one of a depth format (item 92); and two
/// whose other half refused what Vulkan allows, and takes it now - a
/// colour of its own a subpass reads, `error_validation_failed` where the
/// attachment is of a depth format and drawn without a dependency on
/// itself by region where it is not, a feedback loop Vulkan leaves
/// undefined where nothing orders the write before the read, drawn as with
/// the dependency, so that subpass dependencies are not read at all
/// (`byRegion` is gone); and CreateBufferView's view of less than a texel,
/// `error_validation_failed` where its range is given, and a view of none,
/// which reads 0, for WHOLE_SIZE. To `error_feature_not_present`, 1: of
/// colours drawn together, one but the first read as an input attachment,
/// which only facet's own SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER asks for
/// (item 80). Kept, 5, causes outside the program: CreateDevice's queue
/// not started, on a call Vulkan lists the code for; and the screen's and
/// the window's libraries not opened or too old, on facet's own surface
/// calls, whose RESULT lists it where Vulkan's surface calls list no such
/// code. The screen's Screen record and its own buffer's record not had
/// are `error_out_of_host_memory` now. Gone, 2: the V3D driver's
/// AllocateMemory and fragment program held the V3D and answered the code
/// where it would not come up, which neither call lists, and no program
/// reached them - the device's queue holds it from CreateDevice to
/// DestroyDevice, and CreateDevice answers the code where it does not come
/// up. They count one more user of what the queue holds now, which cannot
/// fail, as v3dv's device works on the hardware its physical device
/// opened. Not yet run on the board.
///
/// Found while reading the VUIDs:
/// - CreateGraphicsPipelines looked at states Vulkan does not have it read
///   - the viewport, multisample, depth and colour blend states where the
///   rasterizer discards, the depth state where the subpass has no depth
///   attachment, the blend state where it has no colour one - and refused
///   one that was null or held what it did not take. They are not read
///   now, as Mesa's `vk_graphics_pipeline_state_fill` does not
///   (src/vulkan/runtime/vk_graphics_state.c:1482-1493
///   `may_have_rasterization`, :1600, :1662-1663, :1701-1702, :1841-1861);
///   a discarding pipeline has one sample, no depth test and no blend. A
///   discarding draw on the cores no longer counts as a target's first, so
///   a subpass of no attachments is laid out for the samples of the first
///   draw that rasterizes; laying the tiles again, that draw copies the
///   push constants and descriptors again, the arena a discarding draw
///   before it copied them into having started over. The V3D's driver
///   makes no program for a pipeline that draws nothing, which its draw
///   returns from before one is needed. It refused a discarding pipeline,
///   which has no fragment stage
///   (VUID-VkGraphicsPipelineCreateInfo-pStages-06894), as it refused
///   every pipeline of none; one of none that draws it refuses still,
///   until item 85's V3D half. Not yet run on the board.
/// - Arrays a count says are there were read through where null, and
///   panicked: a subpass's colours and a pipeline's blend attachments
///   (VUID-VkSubpassDescription-pColorAttachments-parameter,
///   VUID-VkPipelineColorBlendStateCreateInfo-pAttachments-07353).
/// - An attachment's samples none of Vulkan's were
///   `error_feature_not_present` (VUID-VkAttachmentDescription-samples-parameter),
///   and CreateBufferView cut a range past the buffer's end to it where a
///   texel was left there (VUID-VkBufferViewCreateInfo-offset-00931).
/// - The memory calls answered memory codes where no memory had run out:
///   CreateBuffer of size 0, AllocateMemory of a type the device has not
///   got, of no bytes or of more than the type's heap holds - which the
///   lazily allocated type, taking nothing, was made at -
///   BindBufferMemory and BindImageMemory into a type the object may not
///   be in, off its alignment, past the block's end or bound already,
///   `error_out_of_device_memory`; MapMemory of lazily allocated memory,
///   which is not HOST_VISIBLE, of a block mapped already, or of a range
///   of none or past the end, `error_memory_map_failed`; and
///   GetQueryPoolResults into fewer bytes than its results take,
///   `error_out_of_host_memory`, a stride too large for 64 bits
///   overflowing the sum it was checked with. No call answers
///   `error_memory_map_failed` now. On the V3D, AllocateMemory of a size
///   from 0xFFFF_D001 to 0xFFFF_FFFF, past its heap, overflowed the 32-bit
///   page rounding of its block and panicked; the heap's size is looked at
///   first now.
/// - GetImageMemoryRequirements offered the lazily allocated type to every
///   depth attachment that is not read; Vulkan has it offered to an image
///   made IMAGE_USAGE_TRANSIENT_ATTACHMENT alone (VkMemoryRequirements),
///   and so it is now.
/// - UpdateDescriptorSets took the sampler of a write into a binding that
///   holds samplers of its own for one, before the binding's own took its
///   place: a handle that was not a sampler's stopped the call on its
///   alignment. Vulkan does not have it read there
///   (VUID-VkWriteDescriptorSet-descriptorType-00325), and it is not.
/// - CreateSampler told a device that reads no unnormalized coordinates
///   before the rules such a sampler keeps; the rules come first.
///   Otherwise which of the two codes a call asked for both answers is not
///   promised (`Result.error_validation_failed`), and CreateFramebuffer
///   holds every view to Vulkan's rules before it answers what it cannot
///   draw.
///
/// Tests: the 62 test lines that expected `error_initialization_failed`
/// or a memory code of these expect `error_validation_failed` or
/// `error_feature_not_present`, and what no test asked before is asked
/// now: of a render pass, inputs null or past the attachments, a colour
/// that is the depth attachment or of a depth format read as an input, a
/// resolve past the attachments, 3, 0 or 128 samples, a null colour list,
/// and the second of colours drawn together read; of a pipeline, a patch
/// list without tessellation, tessellation without its state, stencil and
/// depth operations none of Vulkan's, and a viewport state or its arrays
/// missing; of a framebuffer, a resolve or a depth image smaller than it,
/// a resolve of fewer layers, and a level smaller than it answered after a
/// later view's rule; a buffer view of a buffer bound to nothing or of a
/// range of none; a command pool of another family, a descriptor pool of
/// no sets, push constant ranges off 4 bytes or of none, and two queue
/// infos; and a sampler's rules, held before the capability on a device
/// that reads no unnormalized coordinates. A subpass reading what it draws
/// is drawn alike with the dependency and without, and its own depth
/// attachment is refused as a depth and as a colour; a zero-texel
/// WHOLE_SIZE view reads 0 and a range past the end is refused; a
/// discarding pipeline is made with every other state null, and states it
/// does not read are not looked at, while a pipeline that reads them is
/// refused for them; a subpass of no attachments takes its samples from
/// the first draw that rasterizes, and the draw after a discarding one
/// reads its own push constants; memory is refused bound twice, off its
/// alignment, past its end or into a type it may not be in, allocated past
/// its heap, and mapped twice, of none or past the end; a query's results
/// are refused into too few bytes and at a stride past 64 bits; a depth
/// attachment that is not transient is not offered the lazily allocated
/// type; and a sampler a binding does not read is not looked at. Each of
/// 103 changes put back fails them: 79 at the same expectation in two runs
/// of batches, each time beside other changes, and 24 alone. No host test
/// opens a screen or runs the V3D, so the screen's records not had and the
/// V3D's pipeline that draws nothing are not among them. C:test/FacetProbe
/// expects the new code for five refusals.
///
/// 135: **What breaks Vulkan's rules and answered
/// `error_format_not_supported` is `error_validation_failed`.** The second
/// half of item 91 of docs/facet-vulkan10.md. Core Vulkan lists
/// `VK_ERROR_FORMAT_NOT_SUPPORTED` for the format queries alone, and facet
/// answered it at 23 places besides GetPhysicalDeviceImageFormatProperties,
/// which alone answers it now, for a shape there is no image of.
///
/// Moved, 22 places: CreateImageView's 16 - a format the image takes no
/// view of, a swizzle none of Vulkan's, levels or layers the image has not
/// got or none of them, a type that is none of Vulkan's or that the image
/// or the layers asked for do not take, an image not bound, and a plane
/// its format has not got; CreateRenderPass's 3, an attachment whose
/// format's features have not got what its use asks; CreateBufferView's
/// format no view takes; CreateGraphicsPipelines's attribute format; and
/// CreateSwapchain's format that is not the surface's, which is fixed as
/// the surface is made, so that nothing outside the program changes it.
///
/// Split, 1: CreateImage's. GetPhysicalDeviceImageFormatProperties asks
/// the rules CreateImage keeps (`_image.shapeFor`), so an image CreateImage
/// refuses is one that query declines
/// (VUID-VkImageCreateInfo-imageCreateMaxMipLevels-02251), one past the
/// extent, levels, layers or samples it answers (-extent-02252 to
/// -extent-02254, -mipLevels-02255, -arrayLayers-02256, -samples-02258),
/// or one VkImageCreateInfo's own rules forbid whatever it answers: a
/// side, levels or layers of 0 (-extent-00944 to -extent-00946,
/// -mipLevels-00947, -arrayLayers-00948), a cube that is not square or of
/// fewer than six layers (-flags-08865, -flags-08866), more levels than
/// its own extent's chain (-mipLevels-00958), more than one sample with
/// more than one level (-samples-02257), or TRANSIENT_ATTACHMENT beside
/// other usage or with no attachment usage (-usage-00963, -usage-00966).
/// All are `error_validation_failed` but one kind, which Vulkan allows: a
/// 3D image deeper than it is wide and high, of more levels than its width
/// and height halve to and no more than its depth does (-mipLevels-00958
/// counts the depth), which the layout here, halving the width and height
/// alone, has no levels for. It is `error_feature_not_present`, until
/// item 93 (`_image.levelsPastSides`).
///
/// Two of CreateImageView's refused what Vulkan allows, and take it now:
/// - A 3D view of one layer. A 3D image has one layer to Vulkan
///   (VUID-VkImageCreateInfo-imageType-00961), and a view's range was held
///   to the image's depth, which this library keeps as its layers: a
///   `layer_count` of 1 was refused for an image deeper than a slice, and
///   one of the whole depth, which Vulkan forbids (-imageViewType-04973),
///   taken. The range is held to the one layer, as Mesa's is
///   (`vk_image_view_init`, src/vulkan/runtime/vk_image.c:671), and the
///   view holds every slice, as v3dv's texture state is given the depth
///   of the image's first level and the view's first level apart from it
///   (src/broadcom/vulkan/v3dvx_image.c:68, :79-80).
/// - A cube array from any layer. Vulkan counts a cube array's faces from
///   `baseArrayLayer` and asks a multiple of six of the count alone, and
///   the first layer had to be one as well. The view's texture begins at
///   its first layer already, as lavapipe's does
///   (`lvp_create_samplerview`, src/gallium/frontends/lavapipe/lvp_image.c:372-375).
///
/// Found while reading the VUIDs:
/// - A 3D view from a level past the first had the whole depth's slices
///   at it, so a sample spread `r` over slices that level has not got,
///   which no copy wrote. It has the slices of its first level now, as
///   Mesa's view has the extent of its first level and is as deep as that
///   (vk_image.c:648-649, :695).
/// - TRANSIENT_ATTACHMENT was taken beside usage Vulkan does not allow
///   with it - a depth attachment's beside the transfers, a colour image's
///   beside them, SAMPLED or STORAGE - and on an image of no attachment
///   usage (VUID-VkImageCreateInfo-usage-00963, -usage-00966). CreateImage
///   refuses both. The format query declines the first; the second it
///   answers as it answers the transfers alone, which is no more strictly
///   than TRANSIENT beside a colour attachment, as Vulkan has a usage
///   within another be answered ("Additional Image Capabilities"), so
///   CreateImage asks that rule itself, and a
///   mutable image's views are asked by its attachment's feature, TRANSIENT
///   being no view's usage of its own (`_image.viewable`).
/// - CreateImageView looked at a depth image's binding and aspect only
///   where the view reads it, though its RESULT named the binding rule
///   for every image, and at a colour image's aspect not at all: a view
///   of a depth attachment never bound, of a plane its format has not
///   got, or of a depth or a stencil of a colour image was made. Each is
///   `error_validation_failed` (VUID-VkImageViewCreateInfo-image-01020,
///   -subresourceRange-09594).
///   BindImageMemory sets `memory` for the lazily allocated type too, so
///   a transient depth attachment bound there is bound, and its view made.
/// - On a device that keeps no format of both planes (`stored_both`, the
///   V3D), CreateRenderPass answered `error_feature_not_present` for a
///   d16_unorm_s8_uint depth attachment loaded, stored or kept for another
///   subpass. That device's format query gives the format no
///   DEPTH_STENCIL_ATTACHMENT, so each breaks
///   VUID-VkSubpassDescription-pDepthStencilAttachment-02650:
///   `error_validation_failed`. One that keeps neither plane is drawn in
///   the tiles, as before (docs/facet-vulkan10.md item 94). One read as an
///   input attachment after the subpass that drew it breaks
///   -pInputAttachments-02647 there and is `error_validation_failed` too,
///   on such a device that reads a depth as an input attachment; none
///   does, the V3D answering `error_feature_not_present` for any input
///   attachment, as before.
/// - S8_UINT and D16_UNORM_S8_UINT did not say SAMPLED_IMAGE, although
///   CreateImage has made either sampled since 1.58 and Vulkan has a
///   sampled image's format say it (Table 102). On a device that samples
///   a depth they say it now, and the second its depth plane's
///   FILTER_LINEAR, as lavapipe's do
///   (`lvp_physical_device_get_format_properties`,
///   src/gallium/frontends/lavapipe/lvp_formats.c:93-104).
///
/// Tests: the 57 expectations that answered error_format_not_supported here
/// expect error_validation_failed, and so do FacetProbe's five. New ones
/// ask what no test asked before - views of levels, layers, types and cube
/// arrays an image does not take, of an image not bound, of an aspect its
/// format has not got and of a format its kind does not read;
/// TRANSIENT_ATTACHMENT beside the transfers, SAMPLED or STORAGE, at four
/// samples and alone, with the format query's answer for each; a 3D image
/// of more levels than its sides give; a swapchain on a display of no
/// format facet draws in, asked for the display's own; and a kept
/// D16_UNORM_S8_UINT attachment on a device without stored_both - and check
/// the fixes: a 3D view of one layer holding every slice, and one from the
/// second level sampling that level's two slices; a cube array from the
/// third layer; S8_UINT and D16_UNORM_S8_UINT saying SAMPLED_IMAGE where a
/// depth is sampled and nowhere else. Each of 47 changes put back alone
/// fails them but two, the refusals of a sampled depth's plane and of an
/// input attachment's rows, which the binding and aspect checks before them
/// leave nothing to refuse: those are asserted now. No host test runs the
/// V3D, so its kept D16_UNORM_S8_UINT is asked of a host device without
/// stored_both. C:test/FacetProbe has not run on the board yet: the board
/// runs main's kernel, whose Task this branch's programs do not match until
/// main is merged in.
///
/// 136: **A depth or a stencil the V3D keeps through a frame that does not
/// load it is what the V3D stored.** The range of the image a frame keeps
/// its depth or its stencil in went out of the CPU's caches before the
/// frame only where the frame loads it, and was dropped from them after a
/// store. On this machine a line is dropped with a write-back first
/// (exec's CachePostDMA, `dc civac`), so a line the CPU had left dirty
/// there landed over what the V3D stored: a CmdClearDepthStencilImage,
/// which the CPU writes on this device, before a pass that clears the
/// depth and stores it read back as the clear before the pass. The range
/// goes out before every frame that keeps it now, as the colour image's
/// always has. The cores read and write their own memory, and QEMU's
/// machine sees the caches, so neither could show it.
///
/// Tests: no host test runs the V3D. On the board, after main was merged
/// into this branch, C:test/FacetProbe 1.43 failed its two checks of a
/// depth kept through a view of an image's second layer with 1.135's
/// v3d.fdriver - wanted 16384, found 65535, the clear before the pass - and
/// passes them with this one: 332 checks on the V3D and 497 on the cores,
/// none failed. It had not run on the board since 1.79.
///
/// 137: **The V3D compiles a program's own fragment shader with the back
/// end ported from Mesa.** A pipeline of no fixed form whose module ships
/// its SPIR-V was compiled by the plan (`driver/v3d/compile.zig`'s
/// `compile`), whose programs keep to 16 registers and four threads and
/// refuse what does not fit. It is compiled now as Mesa's v3d_compile does
/// it (`compile.compileThroughMesa`, `driver/v3d/compiler/`): VIR made of
/// the steps, optimized, given registers - 32 a thread at four threads,
/// and 64 at two where four do not fit - scheduled, and packed. The
/// shader record says what the compile decided, as v3dv's
/// pack_shader_state_record does: four-way threadable only for a program
/// of four threads, the real pixel centre's W where it reads it, and the
/// wait on the scoreboard at the first thread switch where it moved it
/// there. The programs are shorter - the interpolated colour nine
/// instructions where the plan's was twenty-one - and some the plan
/// refused are drawn by the V3D now. What it refuses the cores draw, as
/// before. The compiler's lists and graphs are in an arena of the calling
/// task's for the one compile, over AllocVec (`driver/v3d/heap.zig`).
///
/// Tests: the host's do not run the V3D. On the board, C:test/FacetBoth
/// 1.9's five cases of a module that ships its fragment shaders' SPIR-V -
/// an interpolated colour, a colour of its own, a colour dimmed by a
/// fifth varying, a texture, a texel times the colour - compared with
/// the cores: with 1.136's v3d.fdriver, the plan's code, and with this
/// one, Mesa's, the same counts, 8 of 230,400 pixels apart at the
/// triangles' edges for the first three and none for the textures. All
/// 160 of its cases stay within one pixel in a thousand, and
/// C:test/FacetProbe passes its 332 checks on the V3D. V3DTest MESA drew
/// the same five from the V3D's own objects first, with no pixel wrong.
///
/// 138: **The V3D compiles a fragment shader that reads the push
/// constants.** Until now the V3D's profile left out their storage class,
/// so such a pipeline was drawn by the cores. The V3D reads them as v3dv
/// does. Its lowering (lower_load_push_constant, v3dv_pipeline.c:571)
/// makes each read a uniform load. ntq_emit_load_uniform
/// (nir_to_vir.c:2880) then asks for each float as a word of the uniform
/// stream, QUNIFORM_UNIFORM at the byte offset over four. The draw writes
/// that word from the push constants the command buffer set before it, as
/// v3dv_write_uniforms does (v3dv_uniforms.c:513). The walk takes the
/// block: one struct decorated `Block`, each member a float or a vector
/// of them, each at an offset that is a multiple of four inside
/// `shader.MAX_PUSH_CONSTANTS_SIZE`. A member is read through an access
/// chain whose indexes are constants: a member, and maybe one float of
/// it. It refuses an index computed in the body, a block it cannot hold
/// and any other struct. The plan has no hand-written program to hold
/// one to and answers `Error.Storage`. `ir.Build.push` writes such a
/// shader, and the cores' function reads the floats from
/// `Resources.push`.
///
/// Tests:
///
/// - V3D tests: 129 (3 new). A colour pushed is four push words, packed
///   for the tile buffer. The tinted module compiles from glslc's words
///   and from facet's emitter to the same 13 instructions and the same
///   stream. Each kind of block the walk refuses is refused.
/// - tests/ir.zig: the emitter's words held to `min_push`, and the cores'
///   function held to the constant it should come to.
/// - spirv-check: 11 modules, `min_push` and `glslc_tinted` among them.
/// - On the board: C:test/FacetBoth 1.10 has two cases more. In one a
///   colour is pushed, drawn, then pushed again in part and drawn again.
///   In the other the vertices' colour is scaled by a pushed float and a
///   pushed colour is added. Against the cores they are 10 and 8 pixels
///   of 230,400 apart. All of those pixels are at the triangles' edges,
///   where the V3D leaves the backdrop, as in the other shipped colour
///   cases. Those five count as they did with 1.137. All 162 cases stay
///   within one pixel in a thousand. C:test/FacetProbe passes its 829
///   checks, 332 of them on the V3D.
///
/// 139: **The V3D compiles a fragment shader that drops pixels.** Until now
/// such a module was refused by the V3D's walk, `Error.Discards`, and
/// drawn by the cores. The walk takes a conditional discard in the one
/// shape it has in SPIR-V: a float compared with another
/// (`OpFOrdLessThan`, `OpFOrdGreaterThan`), then `OpSelectionMerge`, then
/// `OpBranchConditional` to a block of `OpKill` alone and to the merge
/// block the body goes on in. That shape is what nir_opt_peephole_select
/// with `discard_ok` (nir_to_vir.c:2293) makes a terminate_if of, and it
/// is ported as Mesa emits one:
///
/// - The comparison is FCMP into the flags, pushing N
///   (ntq_emit_comparison, nir_to_vir.c:1173). A greater-than is a
///   less-than with its operands swapped, as spirv_to_nir reads it.
/// - SETMSF clears the pixel's mask where the condition holds
///   (nir_to_vir.c:3833).
/// - sched_flags (nir_to_vir.c:4854) moves the flags instruction up.
/// - A program that drops pixels has no early fragment tests, so it
///   writes Z itself: the rasterizer's Z, written through to the tile
///   buffer before the colour (emit_frag_end, nir_to_vir.c:2083-2136).
/// - The shader record says so, as v3dv packs it
///   (v3dvx_pipeline.c:454-459): "Fragment shader does Z writes" and
///   "Turn off early-z test", bits 12 and 13 of the Draw Index record.
///
/// An `OpKill` anywhere else, a branch of any other shape and a bool read
/// as a float are refused. The plan answers `Error.Discards` for every
/// discard, by name.
///
/// **And the cores' depth waits for a generated function that drops
/// pixels.** The cores tested and wrote a pipeline's depth before its
/// fragment function unless its fixed form dropped pixels, and nothing in
/// a generated entry says that it does. So a dropped pixel of one kept its
/// depth and hid what was drawn behind it later. The pipeline now reads
/// that from the SPIR-V shipped beside the function (`Pipeline.discards`:
/// `spirv.look`'s `discards`, or words it could not read to the end), as
/// llvmpipe goes by `info.fs.uses_discard`. FacetBoth found it, the V3D
/// being right where the cores were not.
///
/// Tests:
///
/// - 3032 host tests.
/// - V3D tests: 132. The cutout's 13 instructions are pinned: the
///   alpha's half compared in place, SETMSF where it holds, the Z write
///   from the rasterizer before the colour. glslc's own cutout
///   (`glslc_cutout`, from `glslc -O`) compiles to the same words. The
///   other shapes are refused, and the record's two bits are pinned.
/// - tests/draw.zig's cut-out test runs for the graph that means the
///   fixed form, its words shipped: the far quad shows where the near
///   one dropped its pixels. With the cores' old line put back it fails
///   there, black where blue should be.
/// - On the board: C:test/FacetBoth 1.11 has three cases more: the
///   texture dropped where its red is under a half, where it is over,
///   and the first drawn in front of the far triangle. The first two are
///   0 pixels of 230,400 apart from the cores. The third was 20,395 apart
///   before the cores' fix, all where the V3D showed the far triangle
///   through a dropped pixel and the cores did not. It is 3 apart with
///   the fix, at the triangle's edge. All 165 cases stay within one pixel
///   in a thousand, and C:test/FacetProbe passes its 829 checks.
///
/// 140: **The V3D samples through the whole of a sampler.** Until now its
/// TMU was told a filter and a wrap, and a generated program bound beside
/// any other sampler drew `shader.missing`. That covered mixed or held
/// levels, a bias, a mirrored or bordered edge, wraps apart by axis,
/// anisotropy and texels. Now the state is packed as v3dv's
/// pack_sampler_state packs it (v3dvx_device.c:203-271), field for field,
/// at the places v3d_packet.xml:1712-1737 gives:
///
/// - the mag, min and mip filters;
/// - the S, T and R wraps, from Vulkan's five (:36-42);
/// - the three borders Vulkan 1.0 has;
/// - the fixed bias, s8.8;
/// - the minimum and maximum LOD, u4.8, held to 0-15 (:259-260);
/// - the compare function;
/// - anisotropy, 2 to 16 samples (:231-239).
///
/// Configuration parameter 1 carries the unnormalized bit, as v3dv sets
/// it from the sampler (v3dv_uniforms.c:213-218). `tiling.samplerOf`
/// makes the state from facet's own sampler. A sampler that compares is
/// the one it turns down: the TMU compares only where the program writes
/// TMUDREF (v3d_tex.c:155-157), and the walk has no Dref sample.
///
/// The V3D now reports `sampler_anisotropy` and
/// `unnormalized_coordinates` true, `max_sampler_anisotropy` 16,
/// `max_sampler_lod_bias` 14 and `mipmap_precision_bits` 8, as v3dv
/// does (v3dv_device.c:349, 1153, 1158-1159). It reports one sampler a
/// stage, beside its one sampled image. The fixed forms that read a
/// sampler are still refused there (`samplers`, item 54's other half).
///
/// Tests:
///
/// - 3036 host tests, the V3D's four new among them.
/// - V3D tests: 136 (4 new). A fixed form's state packs to the words it
///   always had. Each field of a sampler of every kind lands where
///   v3d_packet.xml has it. Anisotropy and the borders map as v3dv maps
///   them. A comparing sampler is turned down, and a wild bias or a NaN
///   stays in its field.
/// - On the board, C:test/V3DTest 0.3 FILTER draws nearest and bilinear
///   through each of the TMU's five wraps, the border white, against
///   Vulkan's formulas worked out on the CPU: no pixel wrong in any of
///   the ten.
/// - C:test/FacetBoth 1.12 draws a shipped texture through seven samplers
///   more, against the cores. Levels mixed and shifted: 1 pixel of
///   230,400 apart. Levels held to 3 and 4: none. Mirrored across and
///   held down: 16. A white border: 2. Mirrored once: none. In texels:
///   none. Four samples along an axis: none at five steps, against two
///   for every other case, because Vulkan leaves those samples to the
///   implementation (`Case.slack`).
/// - All 172 cases stay within one pixel in a thousand.
/// - C:test/FacetProbe 1.44 holds every device to a sampler in texels,
///   which Vulkan has no feature to turn off. It reads whether fixed
///   forms read a sampler off the device type, since the V3D's
///   anisotropy no longer says so. It passes its 834 checks, 337 of them
///   on the V3D.
///
/// 141: **The V3D draws the fixed forms that read a sampler.** Until now
/// it refused every form that wanted one (`samplers`), and the cores drew
/// them. Now four of the six run on the V3D: `texture_sampled`,
/// `texture_array_sampled`, `texture_cube_sampled` and
/// `texture_3d_sampled`. No new QPU program was needed. Each runs the
/// program of the form it is without a sampler. The program writes only
/// the coordinates; the sampler reaches the TMU through configuration
/// parameter 1, which v3dv writes as the draw is recorded
/// (v3dv_uniforms.c:187-221, write_tmu_p1). `textureUniforms` does the
/// same: it gives the TMU the bound sampler whole, through
/// `tiling.samplerOf` as in 1.140, in place of the form's own filter and
/// wrap.
///
/// A cube is read over its seams, and the sampler's wraps say nothing of
/// it, as Vulkan has it and as the cores have read it since 1.60. v3dv
/// packs the wraps as they are whatever the view (v3dvx_device.c:255-257),
/// and so does this. Two forms stay refused (`samplesHere`):
///
/// - `texture_shadow` compares, and the TMU compares only where the
///   program writes TMUDREF (v3d_tex.c:155-157). That is item 58's.
/// - `texture_cube_array_sampled` reads a fourth coordinate, as
///   `texture_cube_array` does, and neither has a program.
///
/// `samplers` stays false, since not every form that wants a sampler
/// runs here. Its docs and `needsSampler`'s say which do. The shader.zig
/// docs of the two cube forms said the wraps held a cube's edges. They
/// have not since 1.60, and the docs now say so.
///
/// **What the V3D's sampled forms showed, put right:**
///
/// - **A 3D texture's levels lie as v3dv lays them out.** Each slice was a
///   texture of its own, as a layer is. The TMU finds a level from level
///   0's place, counting every slice of each smaller level, so past level
///   0 it read a slice or more from where the level lay. FacetProbe's
///   level 1 read 0 where its first slice was. `tiling.layoutOf` takes
///   the depth now, as v3d_setup_slices does (v3dv_image.c:112-282): a
///   level is its slices one after another, from level 1 on as many as a
///   power of two gives (:132-134, :174-178). The texture state steps
///   from slice to slice by level 0's (:135, v3dvx_image.c:107).
///   `Ops.texture_memory` takes the depth and `texture_offset` the layer,
///   so the driver places a 3D image's slices; the library placed them
///   as layers before.
/// - **A clear of a V3D texture writes the V3D's texels where it keeps
///   them.** `clearColorImage` found a level, and made its texel, as the
///   cores keep them. The V3D's level 0 lies last, so one level of a
///   texture of levels was cleared over another's place. An 8888 texel
///   went in as the cores' 64 bits, every second word read back as a
///   texel, alpha 0. A new `Ops.texture_level` says where the level lies,
///   and the texel is the image format's, as `_image.readTexel` reads it.
/// - **A clear of a 3D image clears every slice of the level, on every
///   device.** Vulkan's range names a 3D image's one array layer.
///   `clearColorImage` took the slices for layers, so a range of one
///   layer cleared the first slice alone.
///
/// Tests:
///
/// - 3038 host tests, two new, the V3D's below among them. A clear of
///   each level of a 3D image of four slices, its range one layer, reads
///   back every slice of each level its colour.
/// - 137 V3D tests, one new: a 3D texture's levels lie as v3d_setup_slices
///   has them. Level 1's two slices come just before level 0's four, a
///   slice's bytes apart. Six slices are four at level 1, not three. A
///   texture that is not 3D lies as before.
/// - On the board, C:test/FacetBoth 1.13 has 13 cases more. The seven
///   samplers of 1.140's shipped texture are drawn again through the
///   fixed sampled form. They are as far from the cores as the shipped
///   texture is: 1, 0, 16, 2, 0, 0 and 0 pixels of 230,400. Six more go
///   through a sampler to a layer, a cube and a 3D texture:
///   - an array's levels mixed and shifted: 9 apart;
///   - past the last layer: 0;
///   - a cube's +z: 0;
///   - a cube across an edge: 14, as many as the cube without a sampler;
///   - a 3D texture bordered in white: 0;
///   - a slice held to its edges: 0.
/// - All 185 cases stay within one pixel in a thousand.
/// - C:test/FacetProbe 1.45 no longer turns the V3D's sampled forms down
///   before it asks. It expects a pipeline of the cube-array form where a
///   device draws it and a refusal where it does not, and makes a view of
///   cubes as an array only where the device has them. It reads the held
///   and wide cases through a 2D view of the cube's first face. That
///   reached 1.59's 3D texture of levels on the V3D, whose four checks
///   failed until the layout was v3dv's. Four checks are new: a clear of
///   each level of a texture of levels and of a 3D texture, each level
///   read back whole. All four failed on the V3D, alpha 0, until the
///   clear wrote its texels. FacetProbe passes its
///   864 checks, 362 of them on the V3D (337 at 1.140).
///
/// 142: **The V3D samples a depth where the pass stored it, and compares
/// (docs/facet-vulkan10.md item 58, for the fixed forms).** Until now it
/// refused a D16_UNORM image with SAMPLED, and Vulkan requires
/// SAMPLED_IMAGE of that format on every device. It is v3dv's way, ported:
///
/// - **The image lies as a texture does.** A sampled depth takes its
///   memory from `Ops.texture_memory` (`_image.deviceLaid`, now true of
///   one as of a texture), and the pass stores the depth into the level's
///   tiling, as v3dv stores into a slice's (v3dvx_cmd_buffer.c:396-406).
///   `cl.store` and `cl.load` take the memory format at bit 4 and the UIF
///   height in UB-blocks (v3dv_image.c:247-248), and `frame.Kept` carries
///   them. The library's clears, copies in and texel reads of it go
///   through the driver's places, as a texture's have since 1.141, and
///   GetImageSubresourceLayout answers a level there as for a texture:
///   where the driver puts it, its rows the TMU's (`row_pitch` 0).
/// - **The TMU reads it as DEPTH_COMP16.** That is texture type 21 with
///   `SWIZ_X001`, unfiltered (v3dvx_formats.c:204): `tiling.Texels.d16`,
///   which reads (D, 0, 0, 1), as the cores' depth view has since 1.121.
///   A comparison's result stands where the depth would.
/// - **The comparison.** `qpu.shadow_code` writes the reference to
///   TMUDREF, waddr 38, before TMUS (v3d_tex.c:155-157).
///   `tiling.samplerOf` packs the sampler's function as v3dv does, or
///   NEVER where compare is off (v3dvx_device.c:262-264), and refused
///   compare until now. `texture_shadow` runs on the V3D, so five of the
///   six fixed forms that read a sampler do, all but
///   `texture_cube_array_sampled`.
/// - **What stays out, said by two new `Capabilities`.**
///   - `filtered_depth`: no FILTER_LINEAR for a depth on the V3D, since
///     v3dv's D16_UNORM does not filter (v3dv_formats.c:273-276).
///   - `sampled_stencil`: no sampled `d16_unorm_s8_uint` or `s8_uint`
///     there, v3dv's one format of both being D24_UNORM_S8_UINT
///     (v3dvx_formats.c:209). CreateImage refuses one.
///   The cores keep both. `sampled_image_depth_sample_counts` is 1 on the
///   V3D now, where it was 0.
///
/// A generated program that compares, OpImageSampleDref*, is still
/// refused on the V3D: that is the rest of item 58.
///
/// Tests:
///
/// - The host tests, and the V3D's 137: the compare bits of the sampler
///   state, `.d16`'s swizzle, and a Z store in UIF_XOR.
/// - On the board, C:test/FacetProbe 1.46 passes its 888 checks, 386 of
///   them on the V3D (362 at 1.141). Its sampled-depth part drew with a
///   CPU function and ran on the cores alone; it draws with the fixed
///   forms `color` and `texture_shadow` now, and the V3D runs all of it.
///   Every check passed on the board the first time: 16 bits compared,
///   the layer a view names and the level a sampler holds it to.
///   - A sampled depth image that holds a stencil is expected where a
///     device samples one, and refused elsewhere (`Can.sampled_stencil`).
///   - A depth image of levels is held to the cores' pyramid only where
///     the device answers its rows, and elsewhere to its levels lying in
///     its memory.
/// - C:test/FacetBoth 1.14 has three cases more, each a shadow map as
///   big as the picture, drawn and then compared with over the whole of
///   it, a texel a pixel:
///   - the far and the near triangle, reference a half, `less`: 3 of
///     230,400 apart;
///   - the same at 0.6, `greater`: 3 apart;
///   - a fan whose depth slopes across the reference: 5 apart.
///   All are at triangle edges, as its plain depth cases are (4 to 9).
///   The other 185 cases are as they were at 1.141, and all 188 within
///   one pixel in a thousand.
///
/// 143: **A generated shader compares: SPIR-V's
/// OpImageSampleDrefImplicitLod, on both devices (docs/facet-vulkan10.md
/// item 58, the rest of it).** Until now no layer took a Dref sample.
/// `facet_profile` did not list the opcode, the IR had no reference to
/// give, and the V3D's reader refused a depth image's type. A shadow map
/// was sampled only through the fixed form `texture_shadow`. It goes in
/// at each layer:
///
/// - **`spirv.zig`.** The opcodes 89 and 90, the implicit one in
///   `facet_profile`, and `look` reading the Dref sample's fifth
///   operand, the reference, before the optional image operands.
/// - **`ir.zig`.** `Build.sampleCompared(set, binding, coordinate,
///   reference)` is a `sample_compared` op, one float of what passed.
///   Its words declare the image with Depth 1, as glslc declares a
///   `sampler2DShadow`, and `Sampled.compared` says which texture that
///   is. The cores' function takes the bound sampler whole through
///   `texture.sampleBy` with the reference, the call the fixed form
///   makes (`shader.texturedBy`), and reads what passed out of the red.
/// - **`compile.zig` and `to_vir.zig`, the V3D.** The sample is a
///   `sample_compared` step, and its coordinate may be wider than two
///   floats. glslc's `texture(sampler2DShadow, vec3(uv, ref))` is one:
///   the reference is the third float, extracted again as the Dref.
///   `emitTex` writes the comparator to TMUDREF after T and before S, as
///   v3d_tex.c's handle_tex_src does (v3d_tex.c:155-157), three TMU
///   writes (:222). What passed is the first word's low half, the
///   unpacking fmov folded into its reader as Mesa's vir_opt_alu folds it.
///   A depth image's type is taken; whether a sample compares is its
///   opcode's, as SPIR-V has it. The hand-planned path refuses the step
///   (`Error.Samplers`), having no program to hold it to.
/// - **`_play.zig`.** `compile.Sampler.compared` tells the draw, which
///   hands the TMU the sampler's comparison and the depth's state.
///
/// OpImageSampleDrefExplicitLod is named and not taken: the IR has no
/// explicit level of detail for any sample.
///
/// Tests:
///
/// - 3042 host tests, four new, the V3D's two among them:
///   - the IR's shadow module is `min_shadow` word for word, written as
///     assembly, assembled by spirv-as and accepted by spirv-val, and
///     `look` reads it and its opaque twin as the graph has them;
///   - the cores' generated shadow sample is the fixed form's bit for bit
///     over nearest `less`, nearest `greater` and a mixed
///     `less_or_equal`, and the first two answer each pixel the other way
///     round;
///   - on the V3D (139 tests), the program writes TMUT, TMUDREF and TMUS
///     in that order, reads both words back, and uses the first word's
///     low half;
///   - glslc's own shadow module (`glslc_shadow`, spirv-val'd) compiles to
///     facet's program word for word.
/// - On the board, C:test/FacetBoth 1.15 draws 1.14's three shadow maps
///   through a generated shader too. Each is as far from the cores as
///   through the fixed form: 3, 3 and 5 pixels of 230,400, at the same
///   triangle edges. The other 188 cases are as they were. FacetProbe
///   1.46 passes its 888 checks, 386 of them on the V3D.
///
/// 144: **The V3D's packets carry four samples' fields (docs/facet-vulkan10.md
/// item 61, step V1).** Nothing draws at four yet; each field is where
/// v3d_packet.xml has it at 7.1, and a frame of one sample writes the bits
/// it wrote at 1.143:
///
/// - `cl.Tile`: a tile's width and height apart, as `v3d_choose_tile_size`
///   picks them (64 x 32 and 32 x 16 among them), each given to the
///   binner's mode at 8 and 11 and to the rendering mode's common packet
///   at 52 and 55.
/// - `renderingCommon` takes "Multisample Mode (4x)", bit 42, as v3dv
///   sets it from its frame's tiling (v3dvx_cmd_buffer.c:977). Against
///   the first plan, the binner's mode has no such bit at 7.1: only 4.2's
///   had one (v3dvx_cmd_buffer.c:101-112).
/// - `store` and `load` take `cl.Decimate`, the field at 10: the first
///   sample, the four averaged, or all four, as v3dv picks it for an
///   image of more than one sample and for a resolve
///   (v3dvx_cmd_buffer.c:206-209, 408-413). A load is never averaged.
/// - `Cfg.oversample`, "Rasterizer Oversample Mode" at bit 6, which v3dv
///   sets for a pipeline of more than one sample (v3dvx_pipeline.c:193-196).
/// - `sampleState` takes the sample mask, at a coverage of 1.0 as before
///   (v3dvx_cmd_buffer.c:1615-1618); the frame still gives all four bits.
/// - `renderTarget0`'s stride is the tile's width alone, at four samples
///   as at one (`v3d_compute_rt_row_row_stride_128_bits`, v3d_util.c:316).
///
/// Tests: the V3D's 140, one new: each field at its bit, a multisampled
/// packet differing from its one-sample twin in that bit alone, the
/// binner's bit 14, where 4.2 had its multisample bit, staying clear.
///
/// 145: **The V3D chooses its tile as v3dv does, and a frame of four
/// samples writes each draw's sample mask (docs/facet-vulkan10.md item 61,
/// step V2).** Every frame is still of one sample, so each draws as at
/// 1.144:
///
/// - `frame.chooseTile` is `v3d_choose_tile_size`'s 7.1 branch
///   (v3d_util.c:104-182): the largest of 64 x 64 down to 8 x 8 whose
///   colour and depth fit the tile buffer, four times over at four
///   samples, the depth's small buffer lending its main one to the colour
///   where the depth fits it. Double buffering, which facet does not use,
///   is left out. For facet's one 32-bit render target it is 64 x 64 at
///   one sample, `tile_pixels` as before (a comptime check), and 32 x 32
///   at four.
/// - `Frame.tile` and `Frame.four` carry that to the binner's mode, the
///   renderer's common packet and render target, the frame's tiles and
///   supertiles, and the memory of the binner's lists, where 64 was taken
///   for granted.
/// - `writeDrawState` takes the frame. In a frame of four it oversamples
///   and writes SAMPLE_STATE with the draw's mask, as v3dv writes it with
///   each pipeline (v3dv_cmd_buffer.c:3017-3018). That mask is the
///   pipeline's where it has four samples, and all four bits where it has
///   one, as `pipeline_set_sample_mask` keeps it (v3dv_pipeline.c:
///   2903-2913). A frame of one sample keeps `beginBin`'s, and a draw is
///   left out where the mask covers none of its samples, the first alone
///   at one sample as before.
///
/// Tests: the V3D's 142, two new, frame.zig's first:
///
/// - The chooser against eight cases worked through `tile_size_valid` by
///   hand, from one RGBA8 target to eight of 128 bits at four samples,
///   16 x 8.
/// - A frame of four's tiles, its binner's and renderer's log2 sizes, its
///   multisample bit and its render target's stride, and a draw's
///   oversampling and mask, which a frame of one does not write.
///
/// 146: **An image of four samples on a device of a layout of its own
/// keeps them together, as the V3D's tile buffer stores them
/// (docs/facet-vulkan10.md item 61, step V3).** The V3D still makes none:
/// `can.multisampling` is off there until step V5.
///
/// - `tiling.layoutOf` takes `four`. As v3dv lays such an image out, it
///   is one of twice the width and twice the height, and its level 0 is
///   UIF however small: the tile buffer stores all four samples only
///   there (v3dv_image.c:136-140, 180-183, `uif_top`).
///   `tiling.sampleTexel` places sample s of pixel (x, y) at
///   (2x + s % 2, 2y + s / 2) of it, as v3d's compiler fetches one
///   (v3d_nir_lower_txf_ms.c:46-51).
/// - `Ops.texture_memory` takes the samples. `Image.quads` marks such an
///   image, colour (`rows`) or depth, its kind still what it is drawn into
///   as, with no rows and no planes: `sample_bytes` is 0. `sampleOf`
///   gives a sample as the whole memory with `Image.sample` saying which,
///   and `Ops.texture_offset` finds that sample's texel in the quad. Copies
///   and resolves reach each sample so, through `readTexel` and
///   `writeTexel`, which now ask the device's place first for every kind.
///   A clear fills the level once (`planesOf`).
/// - Such an image is not sampled, nor read as an input attachment, until
///   the V3D fetches a sample through its quad (step V7): CreateImage
///   refuses it, so the format query says one sample for it.
///
/// Tests: the V3D's 143, one new, the layout and the quads. On the host
/// 3059, fourteen more: the new transfer test, through a device with the
/// V3D's three ops over its tiling, and that tiling's 13 tests, which now
/// run in facet's own as well. An image of four is the V3D's memory, each
/// sample written through its plane lies in its pixel's quad, and a
/// resolve, a clear and a copy reach every sample. A depth image of four
/// is kept so too, and a sampled one is refused at four.
///
/// 147: **The V3D bins and renders a frame of four samples
/// (docs/facet-vulkan10.md item 61, step V4).** It still makes no image
/// of four, `can.multisampling` being off there until step V5, so every
/// frame it draws is of one sample and writes what it did at 1.146:
///
/// - A pass whose colour has four samples is a frame of four: its tile
///   is `chooseTile`'s at four, 32 x 32, and its renderer's common packet
///   says so (1.144, 1.145).
/// - Its colour, kept together (`Image.quads`, 1.146), is stored where
///   its layer's level lies, in that level's tiling and its height in
///   UIF blocks, as v3dv stores into a slice of its image
///   (v3dvx_cmd_buffer.c:396-406): `Frame.memory`, and `colorPlace`
///   for the frame's place and its bytes, over which the caches are kept
///   in step. A depth or a stencil of four is kept so already, as a
///   sampled depth has been since 1.142.
/// - In a frame of four every load and store moves all four samples, of
///   the colour and of what is kept, as v3dv's do for an image of more
///   than one (v3dvx_cmd_buffer.c:206-209, 408-413).
/// - GFXH-1918, a frame that loads a 16-bit depth at four samples, has
///   v3dv turn the early depth test off (v3dvx_cmd_buffer.c:1854-1882).
///   facet's is off in every frame.
///
/// Tests: the V3D's 144, one new: a frame of four's tile list loads and
/// stores all four samples, the colour in its level's tiling and the
/// depth where it is kept, and a frame of one the first, in rows.
///
/// 148: **The V3D draws four samples a pixel and resolves them in its
/// tiles (docs/facet-vulkan10.md item 61, step V5).** `can.multisampling`
/// is on there, so its framebuffer masks say four with one; it samples no
/// image of four yet (step V7), and its own describe holds the sampled
/// colour and depth masks to one, which `narrowSampleCounts` did for it
/// before.
///
/// - A subpass of four whose colour has a resolve attachment has the tiles
///   store the colour's average into it as each ends, before the colour
///   itself, as v3dv stores a resolve (v3dvx_cmd_buffer.c:640-686): a
///   store at "Decimate" four into the attachment's rows (`Frame.resolve`).
/// - Only where every tile the renderer renders lies inside the render
///   area or over the framebuffer's edge (`frame.resolvesInTiles`). v3dv
///   asks that of its tiles (`v3dv_subpass_area_is_tile_aligned`,
///   v3dv_pass.c:663-683); facet asks it of its supertiles, which the
///   renderer renders whole wherever the area touches them, as v3dv's
///   does (v3dvx_cmd_buffer.c:771-795), so that no tile averages into the
///   attachment outside the area. `frame.supertilesOf` is the sizing the
///   renderer's list had, as v3dv's (v3dv_cmd_buffer.c:421-446).
/// - Elsewhere the CPU resolves the area after the frame, from the four
///   samples it stored, as v3dv falls back to CmdResolveImage's path after
///   the job (`cmd_buffer_subpass_handle_pending_resolves`,
///   v3dv_cmd_buffer.c:957-1005): `_transfer.resolveRectangle`, the body
///   of CmdResolveImage's region, which stays on the CPU here too.
/// - What is shown is the resolve attachment where there is one, as on
///   the cores: a swapchain's image is of one sample.
/// - `standardSampleLocations` stays true on both devices: v3d's compiler
///   places the four at Vulkan's standard places (nir_to_vir.c:3111-3134)
///   though v3dv says false (v3dv_device.c:1202), and FacetBoth 1.16
///   compares the V3D's edges with the cores', which take those places.
///
/// Tests: the V3D's 145, one new: a frame that resolves stores the
/// average into rows at the resolve's stride, after the depth and before
/// the colour, and resolves in its tiles only over whole supertiles, the
/// 4 x 4 tiles of one at 2560 x 1440 among them.
///
/// 149: **Alpha to coverage on the V3D (docs/facet-vulkan10.md item 61,
/// step V6).** A pipeline of four samples whose fragment shader the V3D
/// compiles covers by its colour's alpha, as v3d's compiler does where
/// the TLB blends (nir_to_vir.c:2056-2065): the alpha's FTOC ANDed with
/// MSF into SETMSF, after the body and before the tile buffer is written.
///
/// - The pipeline says so beside the words: `compile.Key`, the part of
///   Mesa's v3d_fs_key the V3D's pipelines vary, which v3dv sets for
///   alpha to coverage only where the pipeline has four samples
///   (v3dv_pipeline.c:1321-1324). So a pipeline of one draws without it,
///   a fixed form as well, where until now every pipeline that asked
///   for it was refused there.
/// - Such a program does not have its early fragment tests promoted
///   (nir_to_vir.c:2073-2081), so it writes Z through and early Z is off
///   in its shader record, as a program that discards has.
/// - A fixed form of four samples that asks for it is still refused and
///   drawn on the cores: its hand-written program does not cover.
///
/// Tests: the V3D's 146, one new: through Mesa's back end with the key,
/// the alpha's FTOC and MSF are ANDed into SETMSF before Z, which is
/// written through before the colour, and the program writes Z with
/// early Z off; without it, none of that.
///
/// 150: **The V3D draws a subpass of no colour attachment, a pipeline of
/// no fragment stage, and a subpass of no attachment at four samples
/// (docs/facet-vulkan10.md items 43 and 85, the V3D's halves, and item
/// 61's V8).** `can.colorless_subpasses` is on there, so its
/// no-attachments mask says four with one.
///
/// - A frame of no colour configures one render target all the same,
///   flagged unused by a stride of 1, as v3dv's at 7.1
///   (v3dvx_cmd_buffer.c:1189-1197; `cl.unusedRenderTarget`), and its
///   tiles load, store, resolve and clear no colour: where nothing is
///   kept either, a tile's one store is of nothing
///   (v3dvx_cmd_buffer.c:680-685). Its tile is v3d_choose_tile_size's
///   for no colour, the depth alone (`Frame.color`).
/// - The key says which render targets the subpass draws, Mesa's cbufs
///   (v3dv_pipeline.c:2137-2142; `compile.Key.cbufs`), and a program of
///   none writes no colour to the TLB and has no early fragment tests
///   promoted, so it writes the rasterizer's Z through as its one TLB
///   write (nir_to_vir.c:2050-2054, 2073-2081, 2098-2126, 1957).
/// - v3dv's noop fragment shader (v3dv_pipeline.c:2616-2645), a body of
///   nothing compiled with no render target, is `qpu.no_color_fragment`,
///   held to what the ported back end makes of it word for word
///   (`compile.compileNoColor`). A pipeline of no fragment stage draws
///   with it, in a subpass of colour too, where it writes none; and in a
///   subpass of no colour so do the fixed forms, whose programs write a
///   colour the frame has not and drop no pixel, and the clears.
/// - A subpass of no attachment draws at its pipelines' count: where the
///   frame's first draw has four and the frame one, the frame starts
///   again at four, as v3dv restarts its job
///   (`cmd_buffer_restart_job_for_msaa_if_needed`,
///   v3dv_cmd_buffer.c:2655-2735; `_play.zig`'s `restartAtFour`).
/// - A subpass whose every colour is ATTACHMENT_UNUSED is a subpass of no
///   colour, refused where `colorless_subpasses` is not: the V3D took one
///   before and read a colour it had not.
/// - Found on the way: the binner was started at the last part of its
///   list, which goes on into another of 64 KiB where it fills one
///   (`roomOnList`), so a frame of that many draws lost the binning mode
///   it begins with. It starts at the first, as v3dv starts at its job's
///   first block (v3dv_queue.c:733-737).
///
/// Tests: the V3D's 149, three new: the program of no colour is the back
/// end's, to the word; a module's colour compiled with no render target
/// is not written and Z is; and a frame of no colour configures the
/// unused render target, and its tiles move and clear no colour, a store
/// of nothing where nothing is kept. The host's: a subpass of unused
/// colours alone refused without the capability and taken with it, and
/// the V3D as described meets the no-attachments mask.
///
/// 151: **The V3D keeps a depth or a stencil whole over a render area
/// that is not tile aligned.** A frame whose kept plane its tiles store
/// but do not load, over an area that some tile the renderer renders
/// sticks out of, had that tile store its clear over what lay outside the
/// area, which Vulkan has the pass leave alone: a shadow map drawn again
/// over part of itself lost the rest of the tiles it touched.
///
/// - Such a plane is loaded first, whatever its load op, as v3dv loads an
///   attachment it stores wherever the area is not tile aligned
///   (`v3dv_cmd_buffer_check_needs_load`, v3dv_cmd_buffer.c:1557-1564).
/// - What the pass begins with inside the area is a rectangle drawn over
///   it, of the clear's depth or stencil, as v3dv clears there with
///   CmdClearAttachments (`cmd_buffer_emit_subpass_clears`,
///   v3dv_cmd_buffer.c:1430-1488), the colour's rectangle the same draw.
///   For DONT_CARE too, which leaves what Vulkan leaves undefined.
/// - `frame.resolvesInTiles` is `frame.tilesInArea`: the same question,
///   asked now of a kept plane's store as of a resolve.
///
/// Tests: the V3D's 149, none new: the question is the one 1.148's test
/// asks, and the frame's first draw is the board's to see. FacetBoth 1.19
/// draws the shadow map again over part of it.
///
/// 152: **The V3D compiles float arithmetic and GLSL.std.450's float
/// functions (docs/facet-vulkan10.md item 59).** A fragment shader that
/// subtracts, negates, divides, takes a dot or calls one of
/// GLSL.std.450's float functions was drawn on the cores, and
/// CreateShaderModule refused any call into an imported set at all.
///
/// - `spirv.facet_opcodes` takes `ext_inst`: a call a device cannot run
///   is that device's to refuse at the pipeline, as every other opcode
///   is. `spirv.Glsl` numbers the set's instructions, read back out of
///   glslc's modules as well.
/// - The V3D's walk lowers each as spirv_to_nir and v3dv's NIR options
///   have Mesa lower it (vtn_glsl450.c:131-180, 245-277;
///   v3dv_pipeline.c:177-207): a division a product by RECIP, Sqrt RSQRT
///   then RECIP, Pow LOG, FMUL, EXP, Exp and Log by M_LOG2E, Fract a
///   FFLOOR taken off, FClamp FMAX then FMIN, Normalize the vector by
///   RSQRT of its dot, Length and Distance RECIP of that, FMix
///   x(1 - t) + yt for a constant weight and x + t(y - x) for another
///   (nir_lower_flrp.c:495-551). A dot is the products summed the last
///   first (nir_lower_alu_width.c:161-173), and a sum of a negation a
///   difference (nir_opt_algebraic.py:3868).
/// - `compiler/to_vir.zig` emits what ntq_emit_alu does
///   (nir_to_vir.c:1412-1463, 1756-1801): FSUB, FMIN, FMAX, the XOR of
///   the sign bit, FMOV's ABS unpack, FFLOOR, FCEIL, FTRUNC, FROUND, and
///   the SFU's RECIP, RSQRT, EXP and LOG.
/// - glslc's `-O` writes a varying's float through an access chain and a
///   vector's through OpVectorShuffle: both are read now, as names.
/// - `ir.Build` writes the same - `neg`, `div`, `dot`, `vector`,
///   `constantOf`, and the calls - for both devices: the words, and the
///   cores' function, which computes each as the set's specification
///   says.
/// - Still refused, by name: the trigonometry, Step, SmoothStep, FSign,
///   Cross, the integers, packing and interpolation.
///
/// Tests: the V3D's 152, three new: glslc's module of the family lowered
/// as Mesa lowers it, each operation where Mesa puts it, the plan
/// refusing it; facet's emitter's module of the same shader compiled to
/// the same words; a call left out, and a set by another name, refused.
/// tests/ir.zig: the modules read back with the set imported once, and
/// the cores' sums against f64, a half rounded to the even.
///
/// 153: **The V3D compiles a float chosen by a comparison, and the rest of
/// GLSL.std.450's float functions (docs/facet-vulkan10.md item 59).** A
/// ternary of plain values, which glslc writes as OpSelect, and Sin, Cos,
/// Tan, FSign, Step and SmoothStep were drawn on the cores.
///
/// - The walk reads every comparison NIR has of SPIR-V's floats
///   (vtn_alu.c:369-381): FOrdEqual feq, FUnordNotEqual fneu, and
///   FOrdLessThanEqual fge with its operands swapped, beside the three
///   it had. `spirv.facet_opcodes` and the profile take them, and
///   OpSelect of one float after one: NIR's b32csel. FOrdNotEqual and
///   the other unordered ones are bools of two comparisons in NIR
///   (:930-1010) and stay out.
/// - Sin and Cos are ntq_fsincos's (nir_to_vir.c:990-1003): the angle in
///   periods of pi, the SFU's SIN of what is left after the nearest whole
///   one, the sign turned for an odd one; Tan their quotient, the
///   division lowered (nir_ftan). FSign is ntq_fsign's three
///   conditional moves (:1005-1016), Step 1.0 less slt (vtn_glsl450.c:
///   222-243, nir_to_vir.c:1710-1723), SmoothStep nir_smoothstep's
///   (nir_builtin_builder.c:139-152), its 3 - 2t a product and a sum as
///   ffma_weak splits for a device of no FMA (nir_opt_algebraic.py:424).
/// - fmin(fmax(x, 0.0), 1.0) is fsat, as the algebraic pass makes it
///   (nir_opt_algebraic.py:1095; `lower_fsat` is false at 7.1): an FMOV
///   with the SAT unpack (nir_to_vir.c:1865-1882). FClamp to 0.0 and 1.0
///   was FMAX then FMIN in 1.152.
/// - An operation of constants alone is folded as nir_opt_constant_folding
///   folds it, in floats as nir_opcodes.py says each one: SmoothStep's
///   constant edges become one product by 1 / (e1 - e0). The SFU's
///   functions are left to the device; NIR folds them with the host's
///   libm.
/// - `compiler/to_vir.zig` emits the comparisons as ntq_emit_comparison
///   does (nir_to_vir.c:1173-1232), slt and b32csel as ntq_emit_alu
///   (:1710-1745), and the rest above.
/// - `ir.Build` has `equal`, `notEqual`, `lessEqual`, `greaterEqual`,
///   `select`, `sin`, `cos`, `tan`, `sign`, `step` and `smoothStep`, for
///   both devices.
///
/// Tests: the V3D's 155, three new: glslc's module of the family
/// (`glslc_chosen`, 318 words) lowered as Mesa lowers it, each operation
/// where Mesa puts it; facet's emitter's module of the same shader
/// compiled to the same words; the folding as nir_opcodes.py has it, and
/// FOrdNotEqual refused. tests/ir.zig: the module read back, and the
/// cores' choices and functions against f64 down each arm. glslc's
/// float arithmetic now has one FMAX and no FMIN, its FClamp an fsat.
///
/// 154: **The V3D compiles a selection, flattened as Mesa flattens it
/// (docs/facet-vulkan10.md item 59).** glslc writes an `if` and `else`,
/// and a ternary whose arms do more than name a value, as a selection:
/// OpSelectionMerge, OpBranchConditional, an arm block or two and OpPhi
/// at the merge. Every such shader was refused as a branch.
///
/// - The walk reads a selection as nir_opt_peephole_select leaves it
///   (nir_opt_peephole_select.c:508-605): the arms' instructions, both,
///   one after the other, and for each phi a `select` of each float on
///   the selection's comparison, as nir_lower_phis_to_scalar makes it one
///   bcsel a float; a float both ways bring alike is that float, as
///   nir_opt_remove_phis leaves it. Either label may be the merge block
///   itself, the way in from there the selection's own block.
/// - A selection stays a branch, and is refused, where the pass leaves
///   it one: an arm that samples or stores, one that is a selection of
///   its own, or arms of more than the limit of 24 v3d gives it
///   (nir_to_vir.c:2274-2279), counted as block_check_for_allowed_instrs
///   counts (:246-310), a move, negation, absolute value and fsat
///   nothing and a product only summed nothing. The count is of the
///   steps after lowering, where Mesa counts before: as many or more, so
///   an arm near the limit may be refused that Mesa flattens, never the
///   other way about.
/// - OpCompositeInsert is a vector with one float replaced
///   (vtn_composite_insert, spirv_to_nir.c:4612-4650).
/// - A conditional discard is the same shape with an arm of OpKill alone,
///   read by the same path.
/// - `spirv.facet_opcodes` and the profile take `phi`, `branch` and
///   `composite_insert`.
/// - `ir.Build` has `ifHolds`, `otherwise`, `endIf` and `merged`: the
///   arms put down between them, a value made in an arm read only there
///   or by a `merged`, each held at comptime. A varying read past the
///   branch is loaded before it, where both arms are dominated. The cores
///   run both arms and choose.
///
/// Tests: the V3D's 158, three new: glslc's `if` and `else`
/// (`glslc_branch`, 360 words) flattened, both arms' work and a select a
/// float, the flags still holding each comparison; facet's emitter's
/// module of the same shader compiled to the same words; the limit at 24
/// and 26, an arm that samples (`glslc_sampled_arm`), an arm that jumps
/// elsewhere and a phi of a block neither arm, refused. tests/ir.zig: the
/// modules read back, both arms on the cores against f64, and the way
/// past a selection of no false arm.
///
/// 155: **The V3D compiles a shader's variables of its own, made values
/// as Mesa makes them (docs/facet-vulkan10.md item 59).** glslc without
/// -O keeps every GLSL local in an OpVariable of the Function class,
/// stores into it and loads from it, through an access chain where it
/// names one float of a vector; so does any toolchain that does not run
/// spirv-opt's mem2reg. Every such shader was refused for its storage.
///
/// - A Function variable of a float or a vector of them is
///   nir_lower_vars_to_ssa's (nir_to_vir.c:2240): the walk keeps, for
///   each of its floats, the float it holds. A store replaces them, all
///   or the one an access chain at a constant index names
///   (rename_variables, nir_lower_vars_to_ssa.c:716-733); a load answers
///   them (:633-689), the stored step itself where it holds that step
///   whole. An initializer is a store at the top.
/// - At a flattened selection the arms each start from what the
///   variables held before the branch, and the merge chooses between what
///   they leave: the phi nir_lower_vars_to_ssa puts there, one a float
///   after nir_lower_phis_to_scalar, a `select` each after
///   nir_opt_peephole_select. A float both ways bring is that float, and
///   where one way brings nothing the other's, as nir_opt_remove_phis
///   takes an undef (nir_opt_remove_phis.c:105-175). A store into a
///   variable in an arm is no store the pass keeps the branch for.
/// - A float read before anything was stored into it is 0, as
///   nir_lower_undef_to_zero makes it (nir_to_vir.c:2353).
/// - A struct, an array or a bool of the function's own is still refused
///   as storage, and so is a store into the colour out in an arm.
///
/// Tests: the V3D's 162, four new: glslc's `if` and `else` without -O
/// (`glslc_branch_unoptimized`, 454 words) and its discard without -O
/// (`glslc_cutout_unoptimized`, 217 words) compiled to the programs of
/// the optimized modules, word for word, the uniforms too; a variable
/// read before a store is 0s, and one stored one way only takes that
/// way's float without a select; a variable of a bool, and the colour
/// stored in an arm, refused. FacetBoth 1.23: the shipped case of
/// variables, the -O0 module on the V3D against the selections' function
/// on the cores, 8 pixels of 230400 apart on the CM5, the edge alone, as
/// the -O module's case is; the other 213 cases unchanged, FacetProbe 888
/// of 888.
///
/// 156: **The V3D compiles a selection nested in another's arm, flattened
/// from the inside out as Mesa flattens it (docs/facet-vulkan10.md item
/// 59).** An `else if` is a selection in the false arm of another, and
/// glslc writes one so at -O and without; every such shader was refused
/// as a branch.
///
/// - The walk keeps a stack of selections, `most_nesting` deep. One in an
///   arm is read as nir_opt_peephole_select's walk over the blocks
///   (nir_opt_peephole_select_impl, nir_opt_peephole_select.c:607-619)
///   meets it: its merge block, with it before, ahead of the outer one's,
///   so it is flattened first and the outer arm is then one block. That
///   arm goes on in the inner merge block, the block it ends in, which
///   is what a phi at the outer merge names. The outer arms are counted
///   with the inner one's work and selects in them, as Mesa counts them.
/// - nir_opt_collapse_if (:412-506) takes a selection of no false arm
///   that is all of the true arm of another of none, before either is
///   flattened, into one selection on the two conditions' iand: a bool
///   computed, which is not here. That shape is refused, also where Mesa
///   would find a phi it cannot drop and flatten the two after all. A
///   discard in a nested arm, terminate_if of the iand (rewrite_instr,
///   :351-410), is `Error.Discards`.
/// - The merge's selects for the function's variables are in the order
///   Mesa's phis are: nir_phi_builder_finish puts each before the
///   block's first (nir_phi_builder.c:272-297), so the variables come in
///   the reverse of the order they were first used in
///   (register_variable_uses, nir_lower_vars_to_ssa.c:501-550), each
///   one's floats in order (nir_lower_phis_to_scalar.c:195-218). 1.155
///   took them in the order declared.
/// - `ir.Build` takes `ifHolds` in an arm: what an arm puts down may read
///   what was made in the arms it is nested in, and a `merged` either
///   arm's value or one from where the selection is. The emitter names
///   each arm's last block in the phi.
///
/// Tests: the V3D's 166, four new: glslc's nested selections
/// (`glslc_nested`, 387 words) flattened, eight selects of four
/// comparisons; the module without -O (`glslc_nested_unoptimized`, 497
/// words) and facet's emitter's of the same shader (309 words,
/// spirv-val clean) compiled to the same words; nir_opt_collapse_if's
/// shape (`glslc_collapse`), a discard nested in an arm
/// (`glslc_nested_discard`) and an outer arm jumping elsewhere, refused.
/// tests/ir.zig: the module read back, and every way through it on the
/// cores against f64. FacetBoth 1.24: the shipped case of nested
/// selections, 8 pixels of 230400 apart on the CM5, the edge alone, as
/// the other selections' cases are; the other 214 cases unchanged,
/// FacetProbe 888 of 888.
///
/// 157: **The V3D computes bools of bools, as Mesa does (docs/facet-vulkan10.md
/// item 59).** glslc writes `a && b` and `a || b` as a selection on `a`
/// whose arm computes `b`, merged by a phi of bools, and `!a` as
/// OpLogicalNot; `!(w < 0.75)` it folds into OpFUnordGreaterThanEqual.
///
/// - OpLogicalAnd, OpLogicalOr and OpLogicalNot are iand, ior and inot
///   (vtn_alu.c:316-320), a step of the new tag `logic`, which to_vir
///   lowers to AND, OR and NOT of the comparisons' bools (ntq_emit_alu,
///   nir_to_vir.c:1683-1694). A select, a branch and a discard take one
///   as they take a comparison (ntq_emit_bool_to_cond, :1262).
/// - The unordered comparisons but == and != are the inot of the
///   opposite ordered one (vtn_alu.c:953-985).
/// - A phi of bools is a select of bools, as nir_opt_peephole_select
///   makes it, and nir_opt_algebraic's rules on bools follow, in a pass
///   over the steps in order until none changes: inot(inot a) is a
///   (nir_opt_algebraic.py:1736), inot of an feq or fneu read once is
///   the other (:747-748), iand(a, a) and ior(a, a) are a (:1724,
///   :1728), a select on inot(a) is on a with its arms swapped (:978),
///   and bcsel(a, a, b) and bcsel(a, b, a) are ior(a, b) and iand(a, b)
///   (:986, :988). The phi of an && comes to the iand of its two
///   comparisons, the phi of an || to their ior.
/// - Not ported: the inot of an flt or fge made the opposite, which
///   wants both floats proven numbers (:745-746); the bcsels made an fmin
///   or fmax (:974-977) and those of bcsels (:979-984); the comparisons
///   sharing a float made one of an fmin or fmax (:1157-1190); De Morgan's
///   (:1796-1797); bool constants, OpLogicalEqual and OpLogicalNotEqual,
///   OpFUnordEqual and OpFOrdNotEqual, refused as before.
///   nir_opt_collapse_if's shape, which needs the iand made before either
///   selection is flattened, is still refused.
/// - `ir.Build` has `both`, `either` and `not`, OpLogicalAnd, OpLogicalOr
///   and OpLogicalNot, which the cores compute as GLSL does: a `not` of an
///   ordered comparison holds for a NaN. A select, a discard and a
///   selection take them as they take a comparison, and none of them
///   takes a selection's own operations any more.
///
/// Tests: the V3D's 170, four new: glslc's && and || (`glslc_logic`, 286
/// words) flattened to one iand, one ior and one inot of four
/// comparisons, two selects, an AND, an OR and a NOT in the program; the
/// module without -O (`glslc_logic_unoptimized`, 335 words) and facet's
/// emitter's of the same shader (196 words, spirv-val clean) compiled to
/// the same words; a shader of each rule on bools compiled to the words
/// of the one written without them. tests/ir.zig: both modules read
/// back, the && and || every way on the cores against f64, a NaN passing
/// a `not` and failing the ordered comparison. FacetBoth 1.25: the
/// shipped case of && and ||, 9 pixels of 230400 apart on the CM5, the
/// edge alone, as the other selections' cases are; the other 215 cases
/// unchanged, FacetProbe 888 of 888.
///
/// 158: **What v3d's optimization loop does to a flattened body, in Mesa's
/// order (docs/facet-vulkan10.md item 59).** 1.157 rewrote the steps
/// first to last; nir_algebraic_impl pops the last instruction first
/// (nir_search.c:880-906), and a select on a `not` is turned before the
/// `not` is looked at, so `x != y ? a : b` written as a select on
/// `not(equal)` is a select on the feq with its arms swapped, not on an
/// fneu. And the loop runs nir_opt_dce and nir_opt_cse before each
/// nir_opt_algebraic (v3d_optimize_nir, nir_to_vir.c:2234-2300), which
/// were not here.
///
/// - The steps are kept in the program's order as a NIR block keeps its
///   instructions: a rule's new steps go where Mesa's builder puts them,
///   before the one rewritten or, for an inot, after its operand
///   (nir_replace_instr, :700-718), and the array is laid out in that
///   order again at the end. A round is nir_opt_dce, nir_opt_cse and one
///   nir_opt_algebraic, last step first, each rewritten by the first rule
///   in nir_opt_algebraic.py's order; what reads a rewritten step is
///   looked at again after the rest (nir_algebraic_update_automaton,
///   :617-638). Rounds go on until one changes nothing.
/// - nir_opt_cse: a step equal to an earlier one, the operands of an
///   add, a mul, an iand, an ior, an feq and an fneu in either order, is
///   that one.
/// - The rules on a bcsel of bcsels: on the same condition in an arm
///   (nir_opt_algebraic.py:979-980), on one condition in both arms
///   sharing a value (:981-984), of one float twice (:1936), and read
///   once in an arm of another, sharing the other arm's value, made one
///   bcsel on an iand or ior of the conditions (:2512-2515). These last
///   are what two nested selections flattened come to: glslc_nested's
///   green and blue are each one select now, on iand(second,
///   inot(first)) and on ior(first, second), six selects left of eight.
/// - Not ported, as before: the rules that want floats proven numbers or
///   not zero (:745-746, :823-838, :974-977, :1910-1913, :2510), the
///   iands and iors of comparisons and of each other (:1157-1190,
///   :1796-1797 and others), the hoisting (:3483-3496), and every rule of
///   a bool constant.
/// - The Crowded test's nine vectors were three of them twice, which
///   nir_opt_cse makes one; they are nine others.
///
/// Tests: the V3D's 171, one new: two shaders of selects of selects
/// compiled to the words of the shaders written as Mesa leaves them, one
/// with two iands, an inot and three selects left; Turned held to Mesa's
/// order; glslc_nested's iand, ior and inot. FacetBoth 1.26: the shipped
/// cases of selects of selects and of selects joined, each 8 pixels of
/// 230400 apart on the CM5, the edge alone, as the other selections' cases
/// are; the other 216 cases unchanged, the nested selections' too,
/// FacetProbe 888 of 888.
///
/// 159: **nir_opt_collapse_if, a discard nested in an arm, and
/// SelectionControl (docs/facet-vulkan10.md item 59).** A selection of no
/// false arm that is all of another's true arm but for the block before
/// it was refused, as was a discard nested in an arm (since 1.156); v3d's
/// loop meets it in nir_opt_peephole_select, which tries
/// nir_opt_collapse_if at the inner merge block first
/// (nir_opt_peephole_select.c:531-533) and makes the two one selection on
/// the iand of their conditions (:412-506).
///
/// - The iand is made where Mesa builds it, after the outer arm's block
///   before the inner selection (:487-490), wherever two selections may
///   collapse, and read only where they do; nir_opt_dce takes it where
///   they do not.
/// - Whether they do is decided at the outer merge block, as the two
///   passes of the loop meet them, limit 0 and then 24
///   (nir_to_vir.c:2264-2279): each tries the collapse first, which wants
///   the inner arm a block NIR keeps (:425-427), the outer arm's block
///   before it under the limit (:464-471), and each outer phi of an inner
///   one bringing from the other way what the inner one brings from its
///   own, unless the outer selection asks to be flattened (:444-462); the
///   inner selection is flattened where it cannot be, and the outer after
///   it, as before. The phis are read ahead of the walk.
/// - A discard in a selection nested in another's arm is terminate_if of
///   the iand: nir_opt_peephole_select flattens a discard only in its
///   last pass (`discard_ok`), after the collapse has made the two one.
///   One the collapse does not take is refused, `Error.Discards`.
/// - OpSelectionMerge's SelectionControl is read (vtn_selection_control,
///   vtn_structured_cfg.c:1328-1340): Flatten is no limit and DontFlatten
///   a limit of 0 (get_options_for_if, nir_opt_peephole_select.c:329-345),
///   so a selection asking not to be flattened is a branch, refused, and
///   one asking to be is flattened whatever its arms cost. Any other bit
///   is refused.
/// - Refused, not ported: a collapse of selections nested deeper than
///   two; a shape whose outcome depends on whether nir_opt_cse takes a
///   stored constant's load_const for an earlier one, which would leave a
///   block empty or not; an outer arm that jumps to the inner merge
///   block.
///
/// Tests: the V3D's 175, five new in place of 1.156's one refusing the
/// two shapes: glslc_collapse (202 words at -O, 245 without) and facet's
/// emitter's of the same shader to one select, on the iand of the two
/// comparisons; glslc_nested_discard (153 words) to terminate_if of the
/// iand; glslc_collapse_kept (226 words), whose outer phi takes a value
/// the inner one does not, to two selects and no iand, and with Flatten
/// asked of the outer selection to the collapse; glslc_collapse_free (178
/// words), a constant alone in the inner arm, flattened in the first pass
/// and joined by :2512 to one select on an iand; DontFlatten a branch,
/// Flatten on glslc_branch the same words; an outer arm to the inner merge
/// refused. FacetBoth 1.27: the shipped cases of collapsed selections and
/// of the nested discard, 8 and 6 pixels of 230400 apart on the CM5, the
/// edge alone, as the other selections' cases are; the other 218 cases
/// unchanged, FacetProbe 888 of 888.
///
/// 160: **Uniform buffers in a fragment shader, through unifa
/// (docs/facet-vulkan10.md item 59).** A block in the Uniform storage
/// class at a set and a binding, its members floats and vectors of them
/// read through access chains of constant indexes, as glslc writes a
/// `uniform` block.
///
/// - The front end reads several blocks now, the push constants' and up
///   to 16 uniform buffers' (v3dv's MAX_UNIFORM_BUFFERS), each found by
///   its struct; a member's load is a load_ubo of the buffer's slot and a
///   constant offset, as vtn and nir_lower_explicit_io make it in v3dv's
///   32bit_index_offset format (v3dv_pipeline.c:415-425). BufferBlock, a
///   storage buffer's, is refused as before, and a buffer of no set or
///   binding is `Error.Location`.
/// - A load_ubo is CSE'd as nir_opt_cse takes it (CAN_REORDER,
///   nir_intrinsics.py:1367), and taken out by nir_opt_dce where nothing
///   reads it. In a selection's arm it keeps the selection a branch: no
///   load_ubo from vtn may be speculated (nir_opt_peephole_select.c:
///   132-141), so the shape is refused.
/// - to_vir emits it as ntq_emit_load_unifa does (nir_to_vir.c:
///   3299-3507): QUNIFORM_UBO_ADDR of the slot shifted up by one and the
///   offset, loaded by the ldunif straight into unifa, then an ldunifa a
///   float; a later load of the same buffer in the block up to 12 bytes
///   past where unifa stands reads on from there, with ldunifas that read
///   nothing for the gap, and any other writes unifa again. The scheduler
///   had the three delay slots between a unifa write and an ldunifa
///   already (qpu_schedule.c:1437-1442).
/// - The stream's word for it says the set, the binding and the offset,
///   the descriptor map's entry looked up as the program was compiled,
///   and the draw writes the buffer's address there, with its
///   descriptor's offset and a dynamic one's (write_ubo_ssbo_uniforms,
///   v3dv_uniforms.c:235-350). The bytes from there go out of the CPU's
///   caches first. A buffer the program reads and the draw has not bound
///   draws the missing colour, as a missing texture does.
/// - `ir.Build.uniform(set, binding, offset, kind)` reads one on both
///   devices: a block of its own for each buffer in the module
///   (`spirv.Emit.typeStructOwn`, since two blocks of one shape are two
///   structs), and on the cores the bound buffer's bytes, zeros where none
///   is bound.
/// - A dynamic offset no longer eats into its descriptor's range. Since
///   1.35 a descriptor shifted by the bind kept what was left of its range
///   from the offset, so a range of 32 shifted by 256 read as not
///   written, however large its buffer: FacetBoth's first run of the case
///   on the CM5 had 31,733 pixels apart, for that. Vulkan moves the window
///   and keeps the range, as v3dv adds the dynamic offset to the address
///   and nothing else. The set now keeps how far each dynamic descriptor
///   may be shifted with its range still inside its buffer
///   (`_descriptor.Set.rooms`, written by a write and carried by a copy),
///   the bind checks each offset against it
///   (VUID-vkCmdBindDescriptorSets-pDynamicOffsets-01971), and one that
///   takes the range past its buffer leaves `shader.SHIFTED_OUT` in
///   `Resources.offsets`, so `buffer`, `storage` and the V3D's address
///   read it as not written.
/// - Not ported: nir_opt_load_store_vectorize's merging of neighbouring
///   loads (nir_to_vir.c:2315-2338) and v3d_nir_sort_constant_ubo_loads
///   (vir.c:1551-1772), which change how often unifa is written and not
///   what is read; arrays, matrices and structs in a block; an index
///   computed in the body, which wants the TMU (ntq_emit_tmu_general);
///   storage buffers.
///
/// Tests: the V3D's 179, four new: glslc_uniform_buffer (274 words) to
/// one unifa write and eight ldunifas, one of them over the gap from 20
/// to 24, the emitter's module of the same shader to the same reads;
/// glslc_uniform_buffers (241 words), two buffers read backwards, to three
/// unifa writes and thirteen ldunifas; a member read twice one load, one
/// read in an arm `Error.Branches`; BufferBlock refused, a buffer of no
/// set `Error.Location`. tests/ir.zig: two buffers at two sets read on
/// the cores at their offsets, zeros where one is unbound, the module
/// word for word `min_uniform` (194 words, spirv-val clean). The
/// dynamic descriptors' test in tests/draw.zig reads the whole range at
/// both shifts, a range shifted past its buffer as not written and one
/// shifted to its very end as read, and the room a write and a copy keep.
/// 3103 tests in all. FacetBoth 1.28: the shipped case of uniform
/// buffers. FacetProbe 1.47: the whole range wherever the bind moved it,
/// and one shifted past its buffer not written.
///
/// On the CM5, FacetBoth 1.28's case of uniform buffers is 10 pixels of
/// 230,400 apart, the triangle's edge; its other 220 cases are as they
/// were at 1.159, and FacetProbe 1.47 passes its 890 checks, 387 of them
/// on the V3D.
/// 161: **Arrays, structs and matrices in a block, and the matrix
/// arithmetic (docs/facet-vulkan10.md item 59).** A uniform buffer's or
/// the push constants' block holds arrays, structs of offsets of their
/// own and column-major matrices now, read through access chains of
/// constant indexes, and a fragment shader multiplies with matrices.
///
/// - OpTypeArray takes its ArrayStride, OpTypeMatrix its columns, and a
///   struct inside a block its member Offsets and MatrixStrides; a member
///   with no layout - a matrix with no MatrixStride, an array with no
///   ArrayStride - is `Error.Storage`, and so is a stride of no whole
///   word. RowMajor is refused, its columns not being a vector's floats
///   side by side.
/// - An access chain is a byte offset: a member adds its Offset, an
///   element its ArrayStride times the index, a column its MatrixStride
///   and a float four bytes, which is the constant nir_lower_explicit_io's
///   arithmetic folds to (vtn_pointer_dereference, vtn_variables.c). A
///   chain may start from another chain. A load of a float or a vector is
///   the load_ubo or push constant of 1.160 at that offset.
/// - A whole matrix is loaded column by column, as
///   _vtn_variable_load_store walks one (vtn_variables.c:763-780), and
///   held as its columns' steps (`compile.Matrix`, vtn's `elems`).
///   OpTranspose, OpMatrixTimesScalar, OpVectorTimesMatrix,
///   OpMatrixTimesVector and OpMatrixTimesMatrix are
///   vtn_handle_matrix_alu's (vtn_alu.c:182-237): a transpose's column
///   `i` the vector of every column's float `i`, remembering what it
///   transposed (vtn_ssa_transpose, spirv_to_nir.c:4486-4510), and a
///   product matrix_multiply's (vtn_alu.c:45-98) - the last column times
///   its float, then an ffma_weak for each column before it, last to
///   first, which nir_opt_algebraic makes fadd(fmul) on a device without
///   ffma (nir_opt_algebraic.py:424). OpOuterProduct is :817-823. A
///   matrix is built of its columns by OpCompositeConstruct, and a column
///   or a float of one taken by OpCompositeExtract.
/// - vtn's matrix FNegate, FAdd and FSub are not ported: SPIR-V gives
///   those opcodes scalars and vectors alone, spirv-val refuses them on a
///   matrix, and spirv-opt makes glslc's matrix sums columns of vector
///   arithmetic. `spirv.facet_opcodes` and the V3D's profile take the
///   array type and the matrix opcodes.
/// - Not ported, as before: an index computed in the body, matrices or
///   arrays as values a store, a phi or a select carries, constant
///   matrices, integers, and storage buffers.
///
/// Tests: the V3D's 184, five new. glslc_uniform_nested (320 words): an
/// array, a struct and a vector at 32, 0, 48, 64, 80 and 28, four unifa
/// writes and 20 ldunifas; glslc_uniform_matrix (235 words): a mat3 times
/// a vector, one unifa write, 15 ldunifas, nine fmuls and nine fadds for
/// the product and the shift; glslc_uniform_matrices (493 words): two
/// unifa writes, 33 ldunifas; a transpose of a transpose and two
/// transposes multiplied; the layouts refused. 3108 tests in all.
/// FacetBoth 1.29: the shipped cases of uniform arrays, a uniform matrix
/// and uniform matrices, glslc's words on the V3D beside functions of the
/// same arithmetic in the same order on the cores, over a block whose
/// values keep every channel between 0.03 and 0.97.
///
/// On the CM5, the three are 8 pixels of 230,400 apart each, the
/// triangle's edge; FacetBoth's other 221 cases are as they were at
/// 1.160, and FacetProbe passes its 890 checks.
///
/// 162: **Constant matrices (docs/facet-vulkan10.md item 59).** A
/// fragment shader's `const mat3` and the like, an OpConstantComposite of
/// matrix type, compiles: vtn_const_ssa_value makes each column a
/// load_const of its own (spirv_to_nir.c:544-552), and so does
/// `compile.zig`. The matrix is held as its columns' constants
/// (`Thing.constant_matrix`) until it is first read, where `matrixOf`
/// makes each column a step as `operand` makes any constant one, and the
/// matrix a value of 1.161's kind; OpCompositeExtract reads one the same
/// way. A column that is no constant vector of the matrix's rows, or a
/// count of columns other than its type's, is refused.
///
/// - nir_opt_algebraic's rules for a float times 1 or 0 and plus 0
///   (nir_opt_algebraic.py:236-237, 282-283, 292), which Mesa applies to
///   each float once v3d has made the vectors scalars, are not ported: a
///   matrix of 0s and 1s, a colour conversion's, compiles to the same
///   values with more instructions than Mesa's. Under Vulkan 1.0's
///   default float controls the two differ only where Vulkan leaves a
///   product with an infinity or a NaN open.
///
/// Tests: the V3D's 186, two new. glslc_constant_matrix (225 words): a
/// constant mat3 times a vector less a constant one, the twelve floats in
/// the stream in the order they are first wanted, three fsubs, nine fmuls
/// and six fadds beside the varyings', 24 words; a float as a column and
/// a column too many refused. 3141 tests in all. FacetBoth 1.30: the
/// shipped case of a constant matrix, glslc's words on the V3D beside a
/// function of the same arithmetic in the same order on the cores, its
/// floats chosen to keep every channel between 0.14 and 0.75.
///
/// On the CM5 the case is 8 pixels of 230,400 apart, the triangle's edge;
/// FacetBoth's other 224 cases are as they were at 1.161, and FacetProbe
/// passes its 890 checks. This is the first revision on main and the
/// shader branch alike: main merged the branch at 1.161.
///
/// 163: **The vertex stage on the QPU (docs/facet-vulkan10.md item 60).**
/// A pipeline whose vertex stage ships SPIR-V (`Pipeline.vertex_words`)
/// and whose fragment program is compiled runs its vertex shader on the
/// QPU where it draws triangles, the vertex function not called: Mesa's
/// back end compiles it as v3dv does, twice (`driver.VertexStage`), the
/// vertex program keyed by the floats the fragment program reads and the
/// coordinate program the binner runs. `compileVertexThroughMesa` reads
/// gl_PerVertex's gl_Position, the varyings at their locations and the
/// attributes; `finishVertex` stores the varyings where the fragment
/// program reads them and adds v3d_nir_emit_ff_vpm_outputs's
/// (v3d_nir_lower_io.c:493-586) - 1/Wc, the coordinate program's
/// position, the place on screen through FTOIN, Zs and 1/Wc, and 0 for
/// what nothing stored - and `attributes` sizes each attribute by the
/// floats an output is made of (`liveFloats`, nir_opt_dce after
/// nir_lower_io_vars_to_scalar). to_vir emits LDVPMV_IN and STVPMV with
/// their rows as uniforms, the viewport's words (`compile.Viewport`) and
/// FTOIN. The draw converts the attributes to floats on the CPU as before,
/// into memory the V3D reads, and gives each driver location a float
/// attribute record (`cl.floatAttribute`, GFXH-930's rule with it); the
/// shader record takes each program's threads, VPM sectors and
/// single_seg (`cl.CompiledVertex`).
///
/// - A pipeline that tessellates, draws lines or points, has a fixed form
///   or no fragment stage, or whose vertex shader is refused, calls its
///   vertex function as before, and is not refused.
/// - Not ported: gl_PointSize, the clip and cull distances,
///   gl_VertexIndex and gl_InstanceIndex, integer attributes, a varying
///   stored twice or a float at a time, and nir_schedule (vir.c:
///   2118-2140) for either stage.
///
/// Tests: the V3D's 190, four new. glslc_vertex_as_it_is (239 words): the
/// vertex program's ten LDVPMV_IN and eight STVPMV, its stream of rows and
/// viewport words, 31 words; the coordinate program's six and six, c not
/// read, 19 words; a fragment program reading two floats of the colour
/// and one of a location nothing writes, c's size 2 and a 0 stored;
/// gl_PointSize written, and the module read as a fragment shader,
/// refused. 3145 tests in all. FacetBoth 1.31: the shipped case of a vertex
/// shader, glslc's words of "as it is" on the QPU beside the function on
/// the cores, through "shipped smooth".
///
/// On the CM5 the case is 5 pixels of 230,400 apart, the triangle's
/// edges, where the same draw with the vertex function is 8: the QPU
/// rounds the place on screen to the nearest 1/64th and the CPU's record
/// truncated it. FacetBoth's other 225 cases are as they were at 1.162,
/// and FacetProbe passes its 890 checks.
///
/// 164: **Storage buffers read (docs/facet-vulkan10.md item 59).** A
/// fragment or vertex shader that reads a storage buffer is compiled by
/// Mesa's back end, where it was refused for its BufferBlock. SPIR-V 1.0
/// declares one in the Uniform class with its block decorated
/// BufferBlock, and its last member may be a runtime array
/// (OpTypeRuntimeArray): `Block.storage` and `Block.runtime`, a runtime
/// array the last member of a storage buffer's block alone, read at any
/// constant index. NonWritable is taken on the variable and its members.
/// Its loads are `.ssbo` steps, load_ssbo as nir_lower_explicit_io makes
/// it (v3dv_pipeline.c:418-420), CSE'd and kept out of a flattened arm as
/// a load_ubo is. Nothing in the profile writes a buffer, so
/// nir_opt_access makes each load ACCESS_NON_WRITEABLE (nir_opt_access.c:
/// 250-293), and v3d reads it through unifa, not the TMU
/// (ntq_emit_load_unifa, nir_to_vir.c:3338-3343): QUNIFORM_SSBO_OFFSET,
/// the slot not shifted, the offset ADDed into unifa or the address MOVed
/// there, and c->current_unifa_is_ubo kept beside the rest
/// (:3398-3446). The stream's word is `compile.StorageAddress`, whose
/// `reach` is one past the last float read; the draw writes the buffer's
/// address and its descriptor's offsets (write_ubo_ssbo_uniforms,
/// v3dv_uniforms.c:235-350) and turns the pipeline's program down, for
/// the colour that says so, where nothing is bound there or the reach
/// passes the range. A vertex program's buffers are held to the same, the
/// vertex function called where one is not bound.
///
/// - Not ported: a computed offset, which takes the TMU's general lookup
///   (ntq_emit_tmu_general, nir_to_vir.c:502-725), stores and atomics
///   (vertexPipelineStoresAndAtomics and fragmentStoresAndAtomics stay
///   false), OpArrayLength, and the StorageBuffer class of SPIR-V 1.3.
///
/// Tests: the V3D's 192, two new and one rewritten. glslc_storage_buffer
/// (206 words): three load_ssbos through unifa, written twice, the
/// second time the address loaded before plus 64, nine ldunifas, the
/// stream the buffer reaching 80 and the 64, 30 words; glslc_uniform_buffer
/// with BufferBlock read as a storage buffer, the MOV into unifa its
/// ldunif is not made to write itself; a runtime array in a uniform
/// buffer and one not last refused. 3147 tests in all. FacetBoth 1.32:
/// the shipped case of a storage buffer, glslc's words on the V3D beside
/// a function of the same arithmetic in the same order on the cores.
///
/// On the CM5 the case is 8 pixels of 230,400 apart, the triangle's edge,
/// as the uniform buffers' cases are; FacetBoth's other 226 cases are as
/// they were at 1.163, and FacetProbe passes its 890 checks.
///
/// 165: **32-bit integers (docs/facet-vulkan10.md item 59).** A shader
/// that computes with integers is compiled by Mesa's back end, where it
/// was refused for the type. OpTypeInt values and vectors of them are
/// words as floats are, and an OpConstant of one is its bits in the pool.
/// `.integer` steps are NIR's integer ALU, `compile.Integer`, each word
/// one VIR operation as ntq_emit_alu emits it (nir_to_vir.c:1421-1806):
/// ADD, SUB, MIN, MAX, UMIN, UMAX, SHL, ASR, SHR, AND, OR, XOR and NOT
/// on the add side, NEG, a 32-bit multiply as MULTOP and UMUL24
/// (vir_UMUL), iabs the MAX of the word and its NEG, and FTOIZ, FTOUZ,
/// ITOF and UTOF; an f2i32 of an fround_even one FTOIN of its source.
/// SPIR-V's ops are vtn's (vtn_alu.c:290-318, :1031-1059, :240-275), and
/// GLSL.std.450's SAbs, SSign, SMin, UMin, SMax, UMax, SClamp and UClamp
/// (vtn_glsl450.c:160-176, :287-292), isign as v3dv has it lowered
/// (nir_opt_algebraic.py:2836) and the clamps a max and a min
/// (nir_builder.h:1418-1429). An integer operation of constants is
/// folded, wrapping. The integer comparisons are `Comparison`'s ieq,
/// ine, ilt, ige, ult and uge, the four NIR has none of read with their
/// operands swapped (vtn_alu.c:388-396), OpLogicalEqual and
/// OpLogicalNotEqual ieq and ine of bools; ntq_emit_comparison makes
/// them an XOR pushing Z, a MIN of the two the other way about pushing
/// C, and a SUB pushing C, inverted for ine, ige and uge
/// (nir_to_vir.c:1173-1232). The inot of one read once is the opposite
/// (nir_opt_algebraic.py:749-754); ineg and iabs cost nothing to
/// nir_opt_peephole_select, as fneg and fabs do. A bool may be a
/// variable of the function's own, which glslc -O0 keeps a comparison
/// in, and a push constant's word read twice is read once, as
/// nir_opt_cse takes a load_uniform (nir_intrinsics.py:1365, :1403).
///
/// - Not ported: the divisions and remainders (nir_lower_idiv), the
///   integer rules of nir_opt_algebraic but the inot's, an integer
///   varying or attribute, which wants flat interpolation, and an integer
///   colour, which wants an integer format of the tile buffer.
///
/// Tests: the V3D's 197, five new and one rewritten. glslc_integers
/// (663 words): three FTOIZs, an FTOUZ, three ITOFs and three UTOFs, two
/// UMULs, the comparisons two MINs, two SUBs and two XORs pushing the
/// flags, 59 words; glslc_integer_compares (338): the twelve comparisons
/// each with its operands as vtn has them; glslc_integer_nots_O0 (428):
/// ilt, ult and ieq made ige, uge and ine where an iand reads their not,
/// the -O0 module's second loads of the push constants one; the folding
/// of each operation; an integer varying, an integer colour and OpSDiv
/// refused. FacetBoth 1.33: the shipped case of integers, glslc's words
/// on the V3D beside a function of the same integers on the cores.
///
/// On the CM5 the case is 8 pixels of 230,400 apart, the triangle's edge,
/// as the other V3D cases are; FacetBoth's other 227 cases are as they
/// were at 1.164, and FacetProbe passes its 890 checks.
///
/// 166: **Block reads at offsets computed (docs/facet-vulkan10.md item
/// 59).** An access chain into a uniform or a storage buffer may index
/// an array, a matrix's columns or a vector's floats with a value the
/// shader computes; until now the index had to be a constant. The offset
/// is nir_lower_explicit_io's: each deref's added to its parent's
/// (nir_lower_explicit_io.c:1288-1302), an element's the index times its
/// stride as _nir_mul_imm makes it without amul, a shift of a power of
/// two and a multiply of any other (nir_builder.h:1160-1182). The
/// sums of constants are folded, and no add of 0 is made.
///
/// v3d's nir_opt_algebraic then reshapes it (`Order.addressRule`): an
/// imul by a power of two, or by minus one, a shift (nir_opt_algebraic.py:
/// 183, :188, :190); an iadd of 0 and an imul by 0 (:239, :287); a shift
/// or a product of an iadd of a constant distributed, the product's iadd
/// read once (:729-731, :736-740); a shift by 0 (:1800); the constants
/// gathered into one (:2423, :2438). nir_opt_cse takes two constants of
/// the same bits as one, as it takes two load_consts.
///
/// `.ubo_indirect` and `.ssbo_indirect` steps read at the offset step.
/// Where it is the same in every lane, as nir_divergence_analysis finds
/// it (`compile.uniformOffsets`), ntq_emit_load_unifa writes unifa with
/// the buffer's address plus the offset, a uniform buffer's address at an
/// offset of 0, and keeps no address for a later load to read on from
/// (nir_to_vir.c:3348, :3398-3400, :3441-3444).
///
/// - Not ported: an offset that differs from lane to lane, which v3d
///   reads through the TMU (:3315-3317), and an index computed into the
///   push constants, which v3dv reads from a buffer of them: both refused
///   (Error.Storage). The other integer rules of nir_opt_algebraic. A
///   storage buffer's reach counts the loads at a constant offset alone:
///   a computed one is the program's to keep in its range.
///
/// Tests: the V3D's 200, three new. glslc_indexed (483 words): eight
/// reads, each offset the shape Mesa's rules leave, among them
/// `iadd(112, imul(p1, 48))`, which :736 makes once :729 has left
/// other + 1 read once; 8 ADDs into unifa, 19 ldunifas, 76 words. The
/// rules one by one on steps of their own, their is_used_once among them.
/// glslc_divergent and glslc_pushed refused. FacetBoth 1.34: the shipped
/// case of block reads at offsets computed, glslc's words on the V3D
/// beside a function of the same reads on the cores.
///
/// On the CM5 the case is 8 pixels of 230,400 apart, the triangle's edge,
/// as the other V3D cases are; FacetBoth's other 228 cases are as they
/// were at 1.165, and FacetProbe passes its 890 checks.
///
/// 167: **Block reads at offsets that differ from lane to lane
/// (docs/facet-vulkan10.md item 59).** Where an offset 1.166 reads
/// through unifa differs from lane to lane, v3d reads the floats through
/// the TMU's general lookup instead (ntq_emit_load_unifa,
/// nir_to_vir.c:3315-3317, then ntq_emit_tmu_general, :502-725):
/// `to_vir.emitTmuGeneral`. The buffer's address is loaded first, a
/// uniform buffer's at an offset of 0; the offset read, which may flush
/// the TMU; the threads and the output FIFO checked; then the offset
/// added to the address into TMUAU, with the lookup's configuration as
/// its uniform (`0xffffff00 | 15 << 3 | per-pixel | type`), or into TMUA
/// with none where the configuration is the default, a pixel's 32-bit
/// word (emit_tmu_general_address_write, :438-492). The LDTMUs are owed,
/// and `flushTmu` makes them the load's floats.
///
/// `compile.lanes` is what decides: nir_divergence_analysis's answer for
/// every step (v3d_attempt_compile, vir.c:2105) - a varying differs, and
/// so does whatever reads one - and, for a fragment program,
/// nir_opt_load_skip_helpers's (vir.c:2107-2115): a sample's coordinate
/// wants the helper pixels, for its level of detail is worked out across
/// the quad (nir_opt_load_skip_helpers.c:151-157), and so does a load's
/// offset where the load is not one to skip, which only one that differs
/// is (no_add_divergence, :98-113). What they read wants them too. A
/// sample or a load that differs and is read into nothing that wants
/// them skips them (:258-275): the load's lookup is a pixel's, else a
/// quad's (:640-648), and the sample's P1 has its per-pixel mask on
/// (v3d_tex.c:311-321), which the stream's `.sampler` word now carries
/// (`compile.per_pixel_mask`): every sample at a varying's coordinate
/// drawn into the colour has it, as Mesa's has.
///
/// The steps nir_opt_dce took out are no longer laid out in the program
/// (`Order.layOut`), a varying's excepted: v3d's own dead code
/// elimination keeps a TMU lookup (vir_opt_dead_code.c:207), so a load
/// nothing reads would have cost one that NIR's never made. The uniforms
/// of glslc_indexed come in another order, the scheduler having fewer
/// instructions to order.
///
/// - Not ported: a load whose offset differs in non-uniform control flow
///   (:456-459, :490-491), there being none in the profile; an index
///   computed into the push constants, still refused (Error.Storage).
///
/// Tests: the V3D's 204, four new and three rewritten. glslc_divergent
/// (178 words) is 19 instructions, one TMUAU write of 0xFFFFFFFC and
/// four LDTMUs; glslc_quad (247 words): the coordinate's lookup a quad's
/// of two words (0xFFFFFF7A), the scale's a pixel's through TMUA and the
/// sample's P1 with the mask; glslc_steady (221 words): a sample at a
/// coordinate the same in every lane keeps its helper pixels, P1 0;
/// glslc_dead (234 words, -O0): the load gone, the interpolated colour's
/// program word for word. HalfRead and AllRead, whose reads nothing
/// reads, take the texel's shortcut. FacetBoth 1.35: the shipped case of
/// block reads at offsets that differ from pixel to pixel, glslc's words
/// on the V3D beside a function of the same reads on the cores.
///
/// On the CM5 the case is 8 pixels of 230,400 apart, the triangle's edge,
/// as the other V3D cases are; FacetBoth's other 229 cases are as they
/// were at 1.166, the textured ones with the mask among them, and
/// FacetProbe passes its 890 checks.
///
/// 168: **Storage buffer writes (docs/facet-vulkan10.md item 59).** A
/// fragment program's OpStore through an access chain into a storage
/// buffer is a `.ssbo_store` step (`compile.blockStore`), the store_ssbo
/// vtn makes of it: the value, the buffer's slot, and its offset, a
/// constant or a step where it is computed. v3d writes it through the
/// TMU's general lookup (ntq_emit_tmu_general, nir_to_vir.c:502-725), now
/// `to_vir.emitTmuGeneral`'s for stores too: each float into TMUD
/// (emit_tmu_general_store_writes, :346-392), counted with the address's
/// write before any is emitted, then the address into TMUA or TMUAU, a
/// pixel's lookup always - a store's is never a quad's, so a helper
/// pixel writes nothing (:650-670) - and a TMUWT owed instead of LDTMUs.
/// The program's tmu_dirty_rcl is set (:532-533).
///
/// A load of a buffer the program may write is not read through unifa,
/// which would not see the writes (ntq_emit_load_unifa, :3338-3343): it
/// is unless ACCESS_NON_WRITEABLE, which nir_opt_access gives a load of a
/// NonWritable variable or member, or of any buffer where the program
/// writes none (nir_opt_access.c; v3dv_pipeline.c:394-397). Such a load
/// goes through the TMU at its constant offset too, a quad's lookup, for
/// a load the same in every lane keeps its helper pixels. Loads of a
/// buffer that may be written are never one (`equalSteps`): only
/// CAN_REORDER ones are, which a readonly one is.
///
/// A program that names a storage buffer no longer has its early
/// fragment tests promoted (info.num_ssbos, nir_to_vir.c:2074): it writes
/// Z, the rasterizer's, through TLBU, and disable_ez is set. Since 1.164
/// every such program had been promoted.
///
/// The job: v3dv gathers the programs' tmu_dirty_rcl into the job's
/// (v3dvx_cmd_buffer.c:2559-2564) and asks for the caches to be cleaned
/// after it (v3dv_queue.c:746-747), which Linux does as a CACHE_CLEAN job
/// (v3d_clean_caches, v3d_gem.c:215-248): `Engine.cleanCaches`, TMUWCF
/// then L2TFLS in clean mode, each waited for. The memory is
/// HOST_COHERENT, where Linux maps v3dv's buffers write-combined, so the
/// storage buffers a job binds are kept (`keepStorage`, 32 of them) and
/// dropped from the CPU's caches after a job that wrote.
///
/// - Refused: a store in a vertex program, which runs twice, as the
///   coordinate shader too; into a uniform buffer, the push constants or
///   a NonWritable member; of a matrix. fragmentStoresAndAtomics and
///   vertexPipelineStoresAndAtomics stay unadvertised until the atomics
///   are ported, the features naming both.
///
/// Tests: the V3D's 207, three new and three changed. glslc_writes (284
/// words) is 34 instructions: five TMUD writes, a TMUA and three TMUAU,
/// two TMUWTs, eight LDTMUs, a store's configuration 0xFFFFFFFC and the
/// last's load at offset 16 a quad's, 0xFFFFFF7C; glslc_reads (231
/// words): the count through unifa, the row through the TMU, nothing
/// dirty; glslc_member (223 words): a readonly member's load through
/// unifa beside the stores; glslc_vertex_store (172 words) refused. The
/// three programs of a storage buffer that wrote no Z now end with its
/// TLBU configuration, 0xFFFFFF84. FacetBoth 1.36: the shipped stores, a
/// pass whose program writes a storage buffer and a second that reads it
/// back, beside functions of the same writes and reads on the cores.
///
/// On the CM5 the case is 8 pixels of 230,400 apart, the triangle's edge,
/// as the other V3D cases are: the second pass read what the first wrote.
/// FacetBoth's other 230 cases are as they were at 1.167, the storage
/// buffers' among them, now with Z written, and FacetProbe passes its 890
/// checks.
///
/// 169: **Storage buffer atomics and barriers (docs/facet-vulkan10.md item
/// 59).** A fragment program's integer atomic on a storage buffer's
/// 32-bit word is an `.ssbo_atomic` step (`compile.blockAtomic`), the
/// ssbo_atomic or ssbo_atomic_swap vtn makes of it (vtn_handle_atomics,
/// spirv_to_nir.c:4288-4480): its operation translate_atomic_op's, its
/// operands as fill_common_atomic_sources gives them (:3678-3722) - an
/// increment an add of 1, a decrement of -1, a subtraction an add of the
/// ineg, a compare-exchange's comparator first and its value second. An
/// OpAtomicLoad is a load and an OpAtomicStore a store (:4372-4396).
/// Each atomic is divergent (nir_divergence_analysis.c:994-1010) and a
/// write of its buffer, as nir_opt_access counts it. Arrays and runtime
/// arrays of integers are taken, for such words.
///
/// The memory semantics: UniformMemory added for a storage buffer
/// (:4447-4477), a release a barrier before the atomic and an acquire one
/// after it (vtn_split_barrier_semantics, :2581-2661), and OpMemoryBarrier
/// a barrier where vtn_emit_memory_barrier makes one (:2847-2862,
/// :4814-4818): a `.barrier` step. MakeAvailable and MakeVisible, which
/// want the Vulkan memory model, are refused.
///
/// to_vir writes an atomic through the TMU's general lookup
/// (`emitTmuGeneral`): its operation v3d_general_tmu_op_for_atomic's
/// (nir_to_vir.c:189-208), an add of a constant 1 the increment and of -1
/// the decrement, which write no TMUD (v3d_get_op_for_atomic_add,
/// :175-187; atomic_add_replaced, :507-519); its operands into TMUD in
/// order (emit_tmu_general_atomic_writes, :400-420); its configuration
/// 0xFFFFFF00 | op << 3, a pixel's lookup, a compare-exchange's a pair of
/// words and the others a 32-bit word (:650-669); and one LDTMU for the
/// word it returns. tmu_dirty_rcl is set. A barrier flushes the TMU
/// (:3857-3861).
///
/// - Refused: an atomic in an if-arm, which nir_opt_peephole_select
///   keeps a branch (block_check_for_allowed_instrs,
///   nir_opt_peephole_select.c:106-236), and facet's programs have none
///   yet; on a uniform buffer, the push constants or a NonWritable
///   member; in a vertex program; on a float. fragmentStoresAndAtomics
///   stays unadvertised: a store of a matrix, an array or a struct is
///   still refused, and a subpass of several colour attachments is
///   replayed per part (item 87), which would repeat the stores.
///
/// Tests: the V3D's 212, five new. glslc_atomics (410 words) is 43
/// instructions: ten atomics, an increment among them, ten TMUD writes,
/// ten TMUAU, ten LDTMUs and no TMUWT, its configurations the ten
/// operations'; glslc_returned (271 words): the increment and the
/// decrement with no operand, the compare-exchange's comparator and value
/// in that order, the barrier a flush; glslc_ordered (180 words): an
/// acquire-release atomic between two barriers, its word read before the
/// next goes out; glslc_counted (530 words) through unifa, nothing dirty;
/// glslc_armed (178 words), glslc_vertex_atomic (176 words) and
/// glslc_atomics made a uniform buffer refused. Eight mutations of the
/// port - an operation, the increment, the operands' order either side,
/// the barrier, its flush, the vertex refusal, the divergence - each fail
/// them. FacetBoth 1.37: the shipped atomics, a pass whose program
/// changes ten words through every atomic GLSL has and a second that
/// packs them into the colour, beside functions of the same on the cores,
/// whose pixels race through real atomics.
///
/// On the CM5 the case is 8 pixels of 230,400 apart, the triangle's edge,
/// as the stores' case is: the V3D's ten atomics end where the cores'
/// end, a helper pixel's changing nothing. FacetBoth's other 231 cases
/// are as they were at 1.168, and FacetProbe passes its 890 checks.
///
/// 170: **fragmentStoresAndAtomics on the V3D (docs/facet-vulkan10.md
/// items 59 and 87).** A whole matrix stored into a storage buffer is
/// its columns, each a store of its own at its MatrixStride, as
/// _vtn_variable_load_store walks a matrix for a store as for a load
/// (vtn_variables.c:763-780): a mat3x2 of std430 three stores of two
/// floats, 8 bytes apart. A whole array or struct stays refused, the walk
/// holding no value of many kinds.
///
/// A subpass of several colour attachments is drawn a part for each, its
/// commands played again from its begin (items 80 and 87), so a program
/// that writes memory would write once for each part, and an atomic count
/// as many times. The pipeline now knows (`Pipeline.replayed`), and the
/// V3D refuses such a pipeline whose program writes (its tmu_dirty_rcl)
/// with error_feature_not_present. v3dv draws such a subpass once, its
/// program writing every render target (item 55), which lifts this.
///
/// With that, `Capabilities.fragment_stores` is true on the V3D and
/// GetPhysicalDeviceFeatures says fragment_stores_and_atomics there: its
/// programs store and do atomics through the TMU, a pixel's lookup that a
/// helper pixel and a discarded one take no part in (each discard flushes
/// the TMU before its SETMSF, nir_to_vir.c:3815-3852, and SETMSF orders
/// the TMU writes after it, qpu_schedule.c:407-410), early Z is off for
/// them (1.168), and the caches are cleaned after a job that wrote. False
/// on the cores, which compile no SPIR-V: their function is the
/// program's. vertex_pipeline_stores_and_atomics stays false on both. No
/// shader writes a storage image, nor does atomics on one (item 39).
///
/// Tests: the V3D's 213, one new. glslc_placed (272 words) is 57
/// instructions: the mat4's four columns at 0 to 48, configuration
/// 0xFFFFFFFC each, the mat3x2's three at 64, 72 and 80, 0xFFFFFFFA,
/// twenty-two TMUD writes and one TMUWT; a constant 16 in place of the
/// stride fails it. The library's: a pipeline in a subpass of one colour,
/// or of two drawn together, is not `replayed`, one of two drawn apart
/// is; and the feature follows the device's capability, asked for or
/// refused with it, the vertex one refused either way. FacetBoth 1.38
/// asks each device, before the cases, for a writing program in a
/// subpass of two colours: refused where the device compiles, made on
/// the cores, and a reading one made on both.
///
/// On the CM5 the V3D refuses the writing program in a subpass of two
/// colours and makes the reading one; the cores make both. FacetBoth's
/// 232 cases are as they were at 1.169, and FacetProbe passes its 890
/// checks.
///
/// 171: **Branches where Mesa keeps them (docs/facet-vulkan10.md item
/// 59).** A selection whose arm samples, loads from a buffer, stores,
/// does an atomic or waits at a barrier, or whose arms cost more than
/// nir_opt_peephole_select's limit or ask DontFlatten, is compiled to a
/// branch, as ntq_emit_if compiles it (nir_to_vir.c:4315-4573), where it
/// was refused with `Error.Branches`.
///
/// compile.zig keeps it: its arms laid out true arm first, the marks
/// begin_if, begin_else and end_if put down around them, and its phis
/// steps of their own, a phi a float (nir_lower_phis_to_scalar), the
/// selects a selection kept for its cost had made phis again. Each arm is
/// a region of its own. nir_opt_cse takes an earlier step only where it
/// is in no arm or in the arm the later one is in, and a constant or a
/// varying read in an arm or past the merge where it was made in another
/// arm is made again there, as a load_const of each block neither
/// dominates stays its own.
///
/// to_vir.zig emits it. Where the condition is the same in every channel
/// (nir_divergence_analysis), ntq_emit_uniform_if: a jump to the false
/// way's block where any channel the shader runs for has it false
/// (ANYNA or ANYA, msfign P), and one past it at the true arm's end.
/// Where not, ntq_emit_nonuniform_if: `execute` 0 where the true arm runs
/// and the false way's block where not, a jump over an arm no channel
/// runs (ALLNA, ALLA) unless the arm is cheap (is_cheap_block), and
/// ntq_activate_execute_for_block at the false way's start. A phi's
/// register is written under the mask (ntq_store_def), with a MOV where
/// the write is a uniform's or a signal's, and so is the TMU's general
/// address (ntq_emit_tmu_general); a unifa load in an arm takes an offset
/// no register gives. Where the last thread switch was in an arm, one
/// more is put at the top level to be the last (vir_emit_last_thrsw). The
/// TMU is flushed at each block's end (ntq_emit_block).
///
/// The phis' registers are nir_convert_from_ssa's (`fromSsa`): a web of
/// each phi, and into it each float of its ways, in the blocks' order,
/// that differs as the phi does and interferes with nothing in it
/// (merge_sets_interfere, nir_from_ssa.c:231-332), each float a def of
/// its own, as after nir_lower_io_to_scalar and nir_lower_alu_to_scalar;
/// a phi of a selection before is merged whole with its web
/// (merge_merge_sets). What is not coalesced is copied where its way
/// ends, the copies of a way as one parallel copy, a cycle broken
/// through a temporary.
///
/// Refused still: a selection in a kept one's arm, or a kept one in
/// another's arm, which Mesa keeps both; more than eight in a program; a
/// phi of bools; a store of the colour, or a discard, in a kept arm; a
/// kept selection in a vertex program. Not ported: nir_opt_gcm and
/// nir_opt_if's rewrites of a kept selection (opt_if_merge,
/// opt_if_simplification, opt_if_evaluate_condition_use), which change
/// the instructions and not what they compute.
///
/// Tests: the V3D's 220, seven new and four that asserted the refusal now
/// asserting the branch. glslc_branched (201 words) is 38 instructions:
/// the sample in the true arm, the constant's four copies in the false
/// way's block past a jump, 0.75 a uniform there; glslc_stored (210
/// words) is 20: a uniform branch around an unmasked store and its TMUWT.
/// Thirteen sines over the limit, a sample, a load, an atomic and
/// DontFlatten each are a branch of the shape Mesa's is. A varying float
/// not read past the merge is the phi's own register and the false way
/// empty; two floats of one varying swapped by a selection are two webs';
/// the same sine in both arms is two; 0.3, first read in an arm, is
/// loaded again past it; eight selections one after another are one web,
/// and a ninth, or a branch in a branch, is refused. Of twenty mutations
/// of the port, seventeen fail the tests; the three that pass change only
/// which register a float is copied from, never what is computed.
/// FacetBoth 1.39: two cases of kept branches.
///
/// On the CM5 each case is 8 pixels of 230,400 apart, the triangle's
/// edge, as the other shipped cases are: the V3D's masked branch and its
/// uniform one draw what the cores draw. FacetBoth's other 232 cases are
/// as they were at 1.170, and FacetProbe passes its 890 checks.
///
/// 172: **Loops, unrolled as Mesa unrolls them (docs/facet-vulkan10.md
/// item 59).** A loop whose trip count nir_loop_analyze works out is
/// read as nir_opt_loop_unroll's simple_unroll makes it
/// (nir_opt_loop_unroll.c:104-209): its body once for each run, one run
/// after another, and no branch, where it was refused with
/// `Error.Branches`. v3d's compile unrolls (nir_to_vir.c:2344-2349), at
/// v3dv's max_unroll_iterations of 16 (v3dv_pipeline.c:215).
///
/// compile.zig's planLoop reads the loop before the walk takes it. The
/// header's phis, and the variables stored into at the loop's top level,
/// which nir_lower_vars_to_ssa makes phis, are the candidates for a basic
/// induction variable: a constant on the way in, and on the way back an
/// iadd, fadd, imul, fmul, ishl, ishr or ushr of itself and a constant
/// (compute_induction_information, nir_loop_analyze.c:248-332), an isub
/// or fsub an iadd or fadd of the negation (nir_opt_algebraic.py:
/// 2401-2402). The loop's one terminator is its test: a comparison, or an
/// inot of one, of a candidate or its update and a constant made before
/// the loop (get_induction_and_limit_vars, :1050-1077). The trip count is
/// calculate_iterations' (:929-1048): will_break_on_first_iteration,
/// get_iteration of the span over the step with nir_opcodes.py's integer
/// division, test_iterations' bias of -1 to 1, get_iteration_empirical
/// for a product or a shift, and none for an fmul. A for loop's test at
/// its top is peeled first (opt_loop_peel_initial_break, nir_opt_loop.c:
/// 412-502), so the loop tests the update def; a do-while loop is tested
/// at its end. Either way the trip count is the times the loop goes back,
/// and it runs once more.
///
/// check_unrolling_restrictions (nir_opt_loop_unroll.c:898-931): a trip
/// count over 16, or a cost over 16 * 26 by instr_cost
/// (nir_loop_analyze.c:78-167), is refused unless the LoopControl asks
/// Unroll, and a loop of DontUnroll is refused. The walk then reads the
/// loop's blocks again for each run, the header's phis taking their way
/// in first and their way back after.
///
/// Refused still: a loop of no trip count it can work out (to a push
/// constant, by an fmul), a break or a continue in an arm, a second
/// terminator, a loop in a loop, a return in one: what complex_unroll,
/// or a loop kept (ntq_emit_loop, nir_to_vir.c:4760), would take.
///
/// Tests: the V3D's 226, six new. glslc_looped is four sums and no
/// branch, and glslc_looped_plain, its variables form, is its program to
/// the word; glslc_until is three runs and glslc_stepped four. A loop
/// never entered is no run, a countdown four runs, a doubling five.
/// glslc_cheap's 17 runs are unrolled, 18 refused unless Unroll asks.
/// DontUnroll, glslc_costly's cost, glslc_bounded, glslc_broken and
/// glslc_loop_in_loop are refused, and calculate_iterations' own
/// x != 0.9 by 0.2 has no count. Of seven mutations of the port, seven
/// fail the tests.
/// FacetBoth 1.40: three cases of loops.
///
/// On the CM5 each case is 8 pixels of 230,400 apart, the triangle's
/// edge, as the other shipped cases are: glslc's for loop, do-while loop
/// and loop of a float, unrolled, draw what the cores draw written out.
/// FacetBoth's other 234 cases are as they were at 1.171, and FacetProbe
/// passes its 890 checks.
///
/// 173: **Several samples a program on the V3D (docs/facet-vulkan10.md
/// item 59).** Mesa's back end takes any number of samples, of one
/// combined image sampler or of several, where a second was refused with
/// `Error.Samplers`: each is a TMU lookup of its own (v3d_vir_emit_tex,
/// v3d_tex.c:230), with its two configuration words of its unit.
///
/// A unit is a set and binding the program samples, given as v3dv's
/// descriptor_map_add gives the texture map's (v3dv_pipeline.c:516-560):
/// in the order the program first reads each, a sampler read again the
/// unit it has. to_vir.zig puts the sampler the module declares in P0's
/// and P1's high bits, as v3d_tex.c:297-303 and 341-348 put the texture's
/// and the sampler's index, and compile.zig makes it the unit:
/// `Word.texture` and `Word.sampler` carry it, and `Code.sampled` says
/// where each is bound. The draw looks up each unit's texture and sampler
/// and writes their states where the stream names that unit, as
/// write_tmu_p0 and write_tmu_p1 do (v3dv_uniforms.c:139-232); a unit not
/// bound draws the missing colour, as one did. The V3D now says 16
/// samplers and 16 sampled images a stage (`compile.most_samplers`,
/// Vulkan's floor; v3dv's are 24 and 16), where it said 1, and a set's
/// are the library's: the units are a stage's.
///
/// Refused still: a second sample where the plan compiles the program,
/// whose hand-written programs write the TMU once; a sampler one sample
/// compares through and another does not, whose one state cannot be
/// both.
///
/// Tests: the V3D's 228, two new and two that asserted the refusal now
/// asserting another. glslc_two_textures (184 words) is three lookups,
/// `base` units 0 and `detail` 1, and `base` read again unit 0; made to
/// read `detail` first, the units swap; one binding of two sets is two
/// units. glslc_sampled_loop (227 words) is four lookups of one unit,
/// unrolled, and eight LDTMUs. A sampler both compared and not is
/// refused. Of five mutations of the port, five fail the tests (the
/// fifth, a unit told by its binding alone, after the two sets' test was
/// added for it).
/// FacetBoth 1.41: two cases of samples.
///
/// On the CM5 both are 0 pixels of 230,400 apart: two textures in two
/// sets, the second the 16-bit one mirrored where the first repeats, and
/// glslc's loop of four samples. FacetBoth's other 237 cases are as they
/// were at 1.172, and FacetProbe passes its 890 checks.
///
/// 174: **nir_opt_algebraic's float identities on the V3D (docs/
/// facet-vulkan10.md item 59).** A Vulkan 1.0 module has no float
/// controls, so vtn leaves every float operation fast math
/// (vtn_handle_fp_fast_math, vtn_alu.c:472-485), and the walk refuses
/// NoContraction: Mesa's `~`, `nsz` and `nnan` rules hold of all of them.
/// compile.zig's algebraic pass now has them, in the list's order
/// (`Order.floatRule`): an fneg of an fneg (:230); an fadd of a zero
/// (:236-237) and of an fneg and what it negates (:266-267); an fadd of a
/// value and itself an fmul by 2.0 (:274); an fmul by a zero (:277-278),
/// by 1.0 (:292) and by -1.0 (:296); an fsub as the fadd of the fneg it
/// is lowered to (:2401); and the late fadd of an fneg, an fsub (:3868).
/// A vector some floats of which a rule rewrites and the rest not is
/// taken a float at a time (`Order.split`), as nir_lower_alu_to_scalar
/// has left it (nir_to_vir.c:2259). The fcanonicalize a rule leaves goes
/// (:161-163): no module asks the V3D to flush denormals.
///
/// Not ported: an fadd of two fmuls sharing a factor (:246), of an fneg
/// and an fadd it cancels into (:271-272), of `a` and an fadd of `a` read
/// once (:275), and the rules of b2f, fsat and fmulz.
///
/// Tests: the V3D's 229, one new and nine whose programs are shorter.
/// glslc_looped's first run, of float(i) 0, is no instruction: 36 words,
/// from 45. glslc_cheap's first fadd, of the sum's 0.0, goes; the
/// uniform buffer's vec3(shift, 0.0) adds two floats, not three; a texel
/// plus (0.1, 0.2, 0.3, 0) three; an alpha times 1.0 is the alpha. `Lit`,
/// the plan's test of four floats of its own, adds 0.4 where it added 0.
/// Of 19 mutations of the port, 19 fail the tests.
///
/// On the CM5 FacetBoth's 239 cases are each as they were at 1.173, and
/// FacetProbe passes its 890 checks.
///
/// 175: **The rest of nir_opt_algebraic's fadd rules up to :296 on the
/// V3D, and nir_opt_cse held to every float (docs/facet-vulkan10.md item
/// 59).** `Order.floatRule` takes three more, in the list's order: an
/// fadd of two fmuls sharing a factor, the fmul of it and the fadd of the
/// others (:246), its three commutative operations flipped in the order
/// nir_search tries them (nir_search.c:655-672; the bits as
/// __index_comm_exprs gives them, nir_algebraic.py:463-480); an fadd of
/// an fneg and an fadd it cancels into, what is left (:271-272); and an
/// fadd of `a` and an fadd of `a` read once, the other plus `a` times 2.0
/// (:275). An fsub is the fadd of the fneg it is lowered to (:2401), the
/// inner one too, so (y + x) - x is y and x + (x - y) is x * 2.0 - y.
///
/// nir_opt_cse took a step for another where each operand's first float
/// was the same (`equalSteps`, since 1.158): y * x.x was taken for x * y
/// and for y * x, and so would a vector operation whose operand agreed
/// in its first float alone. Every float of an operand, and its width,
/// is held to now. None of the suite's programs, and none of FacetBoth's,
/// had met it.
///
/// Tests: the V3D's 231, two new. glslc_looped's second run adds
/// v * 0.0625 to a sum of it read once: five fadds and five fmuls, from
/// six and four. Of 15 mutations of the port and the fix, 15 fail the
/// tests.
///
/// On the CM5 FacetBoth's 239 cases are each as they were at 1.174, and
/// FacetProbe passes its 890 checks.
///
/// 176: **Arrays, structs and matrices of the function's own on the V3D,
/// nir_opt_constant_folding in the loop of passes, and fdot lowered
/// before the rules (docs/facet-vulkan10.md item 59).** A variable of the
/// function's own that is an array, a struct or a matrix is a variable
/// of each float and vector in it, as nir_split_struct_vars splits a
/// struct's members (v3dv_pipeline.c:411) and nir_split_array_vars an
/// array's or a matrix's elements where every index is a constant
/// (nir_to_vir.c:2236; mark_array_deref_used, nir_split_vars.c:502-531;
/// glsl_type_is_array_or_matrix, :999), each then a value
/// (nir_lower_vars_to_ssa, nir_to_vir.c:2240). An unrolled loop's counter
/// is a constant by then. A chain down to a float, a vector or a float of
/// one is that variable; an array of bools is a variable of each. A load
/// or a store of a whole aggregate is one of each element
/// (_vtn_variable_load_store, vtn_variables.c:763-781). A constant
/// composite of an array or a struct (vtn_const_ssa_value,
/// spirv_to_nir.c:526-563), an OpCompositeConstruct of one (:4744-4756),
/// an OpCompositeExtract from one (:4655-4686) and an OpCompositeInsert
/// into one or into a matrix (:4612-4650) are a value of each float and
/// vector. An initializer is stored element by element at the top of the
/// function (nir_lower_variable_initializers, vk_nir.c:301).
///
/// nir_opt_constant_folding runs after each round of rules
/// (nir_to_vir.c:2281; `Order.fold`), through the floats of a vec and a
/// component. An fdot is its products and sums before the rules, as
/// nir_lower_alu_to_scalar lowers it (v3dv_pipeline.c:404; lower_fdot,
/// nir_lower_alu_width.c:161-173), the last float's product first and no
/// fused multiply-add (lower_reduction, :96-127), so a rule sees each
/// product. The `.dot` step is gone, and to_vir's emission of it.
///
/// Refused still: an index the body computes, which Mesa makes an
/// if-else tree for two elements or fewer
/// (nir_lower_indirect_derefs_to_if_else_trees, v3dv_pipeline.c:435) and
/// scratch otherwise (nir_lower_vars_to_scratch, vir.c:2041); a load of
/// a whole aggregate that holds a bool; more than 32 floats and vectors
/// of the function's own (`most_locals`).
///
/// Tests: the V3D's 242, eleven new and two asserting what the folding
/// leaves: glslc_stepped's three fmax, from four, and glslc_arith's dot,
/// no step of its own now. 13 new modules of glslc's, -O and -O0.
/// glslc_local_array, color times weights[i] summed over a loop of
/// three, is 15 words at both; glslc_local_taps, an array stored at its
/// counter and an array of structs read through chains of three indexes,
/// the same words at both; a matrix stored a column through a chain the
/// words of glslc -O's OpCompositeInsert; glslc_local_palette, an element
/// stored in one arm and the whole array in the other, eight selects and
/// an ior. glslc writes no initializer: a module patched to carry two is
/// the words of the stores it had. Of 28 mutations of the port, 25 fail
/// the tests; the three left guard against what glslc's modules never
/// reach, a constant aggregate in a nested selection and a chain made
/// before a loop and stored through in it.
///
/// On the CM5 FacetBoth's 239 cases are each as they were at 1.175, and
/// FacetProbe passes its 890 checks.
///
/// 177: **Scratch on the V3D, the pipeline's spill buffer, and
/// nir_opt_copy_prop_vars, nir_opt_dead_write_vars and
/// nir_remove_dead_variables over what is in it (docs/facet-vulkan10.md
/// item 59).** A variable of the function's own that an access chain
/// reaches at an index the body computes, of more than two elements, is
/// in scratch, as nir_lower_vars_to_scratch moves it (vir.c:2041-2044):
/// placed where its first such index is found (nir_lower_scratch.c:
/// 155-185, :247-258) in the natural layout, every float four bytes
/// (glsl_get_natural_size_align_bytes, glsl_types.c:3809-3880), the walk
/// begun again with it there (`Scratch`). Each float of a load or a store
/// is a load_scratch or a store_scratch of its own (v3d_size_align_cb,
/// v3d_nir_lower_load_store_bitsize.c:135-143) at the chain's byte offset
/// (nir_build_deref_offset, nir_deref.c:346-380) times V3D_CHANNELS
/// (v3d_nir_scratch_offset, v3d_nir_lower_scratch.c:31-43), each a
/// general TMU access from spill_base (ntq_emit_tmu_general,
/// nir_to_vir.c:578-586), which v3d_setup_spill_base works out at the
/// program's start, its scratch bytes for sixteen lanes added to the
/// spill size (:4997-5000). A load_scratch is divergent
/// (nir_divergence_analysis.c:989), skips the helper invocations
/// (vir.c:1937-1951), is no CAN_REORDER for nir_opt_cse
/// (nir_intrinsics.py:1429), and keeps a selection's arm a branch, as a
/// store_scratch does (nir_opt_peephole_select.c:109-129).
///
/// While the variable is still one of derefs, v3d's loop of passes runs
/// nir_opt_copy_prop_vars and nir_opt_dead_write_vars over it
/// (nir_to_vir.c:2249-2250). Each access's deref is its `Path`, compared
/// as nir_compare_deref_paths does (nir_deref.c:513-640), an index the
/// body computes the same where nir_opt_cse would make it one SSA value
/// (`oneValue`). A load of a float the copies have a value for is that
/// value (nir_opt_copy_prop_vars.c:1124-1229); a store of the value there
/// is none (:1268-1276); a store takes the copies it may be of
/// (:1311-1317); each arm starts from the copies where the selection
/// branched, and its merge keeps none an arm may have stored over
/// (:1531-1566, :966-1001). A store written over in its block with no
/// load between that may read it goes (update_unused_writes,
/// clear_unused_for_read, nir_opt_dead_write_vars.c); a kept selection's
/// arms and merge are blocks of their own, a flattened one's in the block
/// it is in. A variable left with no load is dead, its stores with it
/// (nir_remove_dead_variables.c:66-90, :110-170), and what is left is
/// placed without it. These run as the module is read, since the
/// decision to keep an arm is made at its merge.
///
/// The pipeline has a spill buffer for the most any of its programs needs,
/// four shares for each QPU (pipeline_check_spill_size, v3dv_pipeline.c:
/// 1669-1708), and a draw gives its address and each thread's share
/// (QUNIFORM_SPILL_OFFSET, QUNIFORM_SPILL_SIZE_PER_THREAD,
/// v3dv_uniforms.c:663-672). The same two words are what a program the
/// register allocator spills reads, which was refused before for want of
/// a buffer.
///
/// Refused still: two elements or fewer at an index the body computes,
/// which Mesa makes an if-else tree (v3dv_pipeline.c:435-436); a bool in
/// scratch; scratch in a nested arm.
///
/// Tests: the V3D's 255, thirteen new. 16 new modules of glslc's.
/// glslc_scratch_table, four vec4s read at a computed index, is 60 words
/// at -O and -O0, 16 stores and 4 loads; glslc_scratch_reread's acc[0]
/// before the store is the initializer's 0.25; glslc_scratch_copies
/// keeps 5 stores of 7 and 2 loads of 4; glslc_scratch_dead's b is dead
/// and a placed at 0; glslc_scratch_twice, an index computed twice at
/// -O0, leaves nothing in scratch. The disassembly is followed register
/// by register: an address in an arm is spill_base, worked out from the
/// thread's index, plus the index shifted by two and then four. Of 37
/// mutations of the port, 37 fail the tests.
///
/// On the CM5 FacetBoth's 239 cases are each as they were at 1.176, and
/// its new `shipped scratch` is 18 of 230400 pixels apart; FacetProbe
/// passes its 890 checks.
///
/// 178: **If-else trees on the V3D for an index the body computes into
/// two elements or fewer, nir_lower_indirect_derefs_to_if_else_trees for
/// function_temp (docs/facet-vulkan10.md item 59).** An access chain into
/// a variable of the function's own whose indexes the body computes reach
/// two elements or fewer, the product of the lengths of the arrays they
/// index (indirect_array_len, nir_lower_indirect_derefs_to_if_else_trees.c:
/// 138-153), is a tree (v3dv_pipeline.c:432-436): each load and store
/// splits at ilt(index, 1) (emit_indirect_load_store_deref, :35-66), each
/// leaf the element at a constant index (:42-46), a load's value the phi
/// of its arms (:63). nir_lower_vars_to_ssa takes the variable in the
/// loop of passes after the trees; its phis, which nir_phi_builder puts
/// before the block's first instruction (nir_phi_builder.c:272-297), come
/// at a merge before those of the variables made SSA before the trees
/// (`local_late`). nir_opt_peephole_select makes each tree a bcsel of
/// each float; nir_opt_remove_phis takes a phi of an undef and another
/// source as the other (nir_opt_remove_phis.c:105-175) and one of two
/// equal constants as the constant (:31-58), constants equal by their
/// bits since nir_lower_load_const_to_scalar (v3dv_pipeline.c:427) and
/// nir_opt_cse have made each float one value (`oneFloat`). A float of a
/// vector is loaded through the tree of the whole vector and extracted,
/// and stored by loading the vector, inserting the float and storing it
/// back (vtn_local_load, vtn_local_store, vtn_variables.c:616-667).
///
/// A bcsel of 1.0 and 0.0 is the b2f of its bool, of 0.0 and 1.0 the b2f
/// of its inot, and of -1.0 and -0.0 or -0.0 and -1.0 the fneg of those
/// (nir_opt_algebraic.py:2080-2083, the zeros by their sign as
/// match_value has them, nir_search.c:278-290); to_vir emits b2f32 as
/// an AND with the uniform 1.0 (nir_to_vir.c:1521-1523).
///
/// Refused still: a tree in a selection's arm or a loop, whose flattening
/// nir_opt_peephole_select and the unroll would have to see; a tree into
/// a variable that is in scratch; a load of a whole aggregate through a
/// tree that holds a bool. Not ported: the nsz rules beside those
/// (nir_opt_algebraic.py:2084-2087) and the ilt of an imin or imax with a
/// constant (:1519, :1527), so a clamped index keeps its clamp in the
/// tree's condition; the trees of shader_in (v3dv_pipeline.c:432-433),
/// with no input arrays yet.
///
/// Tests: the V3D's 261, six new and one split. 8 new modules of
/// glslc's, -O and -O0. glslc_tree_store, a vec2 stored at a computed
/// index, is three bcsels; glslc_tree_bools, two b2f and two fneg;
/// glslc_tree_late, at -O0, the two arrays' bcsels in the order Mesa puts
/// their phis; glslc_tree_single, one element and an element never
/// stored that is what the other arm's was; glslc_tree_arm and
/// glslc_tree_mixed refused. Of 22 mutations of the port, 22 fail the
/// tests.
///
/// On the CM5 FacetBoth's 240 cases are each as they were at 1.177, and
/// its new `shipped trees` is 11 of 230400 pixels apart, the first the
/// edge pixel the others have; FacetProbe passes its 890 checks.
///
/// 179: **A layer of a 2D array, a 3D texture and a cube sampled on the
/// V3D by a compiled program (docs/facet-vulkan10.md item 59).** The
/// profile takes Dim 3D and Cube beside 2D, and an arrayed 2D image; a
/// sampled image's `SamplerDim` is a nir_tex_instr's sampler_dim and
/// is_array, carried with its unit. A sample's coordinate is the floats
/// its image names, of a vector that may be wider (vtn trims it,
/// spirv_to_nir.c:3280-3296). A cube's direction is normalized before
/// the sample as nir_normalize_cubemap_coords puts it (v3dv_pipeline.c:
/// 406; nir_normalize_cubemap_coords.c:30-55): the fabs of its three
/// floats, the fmax of the first two and then the third
/// (nir_fmax_abs_vec_comp, nir_builtin_builder.h:84-91), its frcp and
/// the direction times it. v3d_tex.c writes T, then R for a 3D texture
/// and a cube (handle_tex_src, :110-120) and I for a layer, as a float
/// (:122-127), the comparator's TMUDREF after them (:155-157), and starts
/// a cube's lookup at TMUSCM rather than TMUS (:380-381); v3d's scheduler
/// may reorder the first of them but not S (can_reorder_tmu_write,
/// qpu_schedule.c:225-235). The draw's texture state is the one the fixed
/// forms of a layer, a cube and a 3D texture read since 1.141. The
/// plan's `compile` refuses a sample of any but a 2D texture, as its
/// programs read s and t alone.
///
/// Refused still: a cube of an array, which needs SampledCubeArray; a
/// sample with a bias, a level or an offset. Not ported: (('fabs',
/// ('fneg', a)), ('fabs', a)) (nir_opt_algebraic.py:232), so a direction
/// with a negated float keeps the fneg under the fabs.
///
/// Tests: the V3D's 265, four new. 6 new modules of glslc's: glslc_cube's
/// three fabs are `.abs` unpacks of its two fmax, then a recip, three
/// fmul, and TMUT, TMUR and TMUSCM, each from an fmul;
/// glslc_volume TMUT, TMUR, TMUS; glslc_layers the blue times 3.0 to
/// TMUI; glslc_cube_shadow's TMUDREF before T, TMUSCM last;
/// glslc_layers_shadow TMUT, TMUI, TMUDREF, TMUS; glslc_cube_array
/// refused. Of 18 mutations of the port, 18 fail the tests, one of them
/// by not compiling.
///
/// On the CM5 FacetBoth's 241 cases are each as they were at 1.178, and
/// its six new, the layered cases through glslc's samples rather than the
/// fixed forms, are each as apart as the fixed form's: 9, 0, 0, 14, 0 and
/// 0 of 230400 pixels, the same first pixels. FacetProbe passes its 890
/// checks.
///
/// 180: **A sample at a level the program gives, with a bias, and a
/// constant texel offset away, on the V3D by a compiled program
/// (docs/facet-vulkan10.md item 59).** The profile takes
/// OpImageSampleExplicitLod and OpImageSampleDrefExplicitLod and the
/// image operands Bias, Lod and ConstOffset; `look` has an explicit
/// level's sample carry its mask. A sample's `Lookup` is a
/// nir_tex_instr's op as vtn makes it (spirv_to_nir.c:3423-3438): tex,
/// txb with the bias, txl with the level, either one float `from[0]`,
/// which the passes read, rename and replace as any other source. A
/// ConstOffset is a constant integer vector of as many as the image's
/// coordinate names but a layer (non_array_components, v3d_tex.c:
/// 212-214), each -8 to 7, past which it is refused rather than cut.
/// v3d_tex.c writes the bias or the level to TMUB after the comparator
/// (handle_tex_src, :129-150), counts it among the TMU writes the
/// threads have room for (:222, :265-266), packs the offsets into P2 and
/// sets its disable_autolod for a cube at a level (:142-170), writes P2
/// after P1 as a constant where it is not the default (:349-352,
/// :372-373; V3D42_TMU_CONFIG_PARAMETER_2, v3d_packet.xml:1578-1593),
/// and starts a lookup at a level at TMUSLOD, a cube's at TMUSCM still
/// (:380-385). A sample at a level wants no helper pixels for its
/// coordinate (nir_tex_instr_has_implicit_derivative,
/// nir_opt_load_skip_helpers.c:151-156), so a read its coordinate comes
/// from may skip them; in a selection's arm it keeps the arm, as any tex
/// does (nir_opt_peephole_select.c:59-326). The plan's `compile` refuses
/// a bias, a level and an offset, which its programs do not write.
///
/// Refused still: a gradient (nir_lower_tex's lower_txd, vir.c:802, not
/// ported), an offset the program computes, ConstOffsets, MinLod.
///
/// Tests: the V3D's 274, nine new. 15 new modules of glslc's: glslc_lod
/// TMUT, TMUB from an fmul, TMUSLOD, no P2; glslc_bias TMUB from an fsub,
/// TMUS; glslc_offset's P2 0x00F0E100, glslc_lod_offset's 0x00F07800,
/// glslc_bias_offset's 0x00F00300, glslc_volume_offset's 0x00FD2100 and
/// glslc_layers_offset's 0x00F0F300, each after P1; glslc_cube_lod's
/// P2 0x00F00002 and TMUSCM; glslc_shadow_lod TMUDREF and TMUB, then
/// TMUSLOD; glslc_cube_shadow_bias five TMU writes and two threads;
/// glslc_dependent's first sample skips its helper pixels;
/// glslc_divided's level and bias renamed by nir_opt_cse; glslc_lod_arm
/// glslc_branched's program with TMUB and TMUSLOD; glslc_grad refused,
/// and glslc_offset's -2 made -9, glslc_lod_offset's 7 made 8, a Lod and
/// a Bias swapped onto the other sample, and an explicit level's sample
/// with no mask. facet's own `Offset` gives glslc_offset's P2. Of 28
/// mutations of the port, 28 fail the tests, two of them first only by
/// not compiling and then by a test as variants.
///
/// On the CM5 FacetBoth's 249 cases are each as they were at 1.179, and
/// its four new: glslc's textureLod over levels 0 to 3 is 0 of 230400
/// pixels apart with the levels mixed, and 270 at the nearest level, one
/// column in the middle of the quad, where the level is within a few
/// thousandths of 1.5 and the two round it to different levels; glslc's
/// bias from -1 to 1 is 3660 apart, at most 5 a channel, apart in how two
/// levels are mixed and not in which are read; the IR's offset of (1, -2)
/// texels is 0 apart. FacetProbe passes its 890 checks. The board's cube
/// has one level, so P2's disable_autolod is the host tests' alone.
///
/// 181: **A texture's size at a level and its levels, on the V3D by a
/// compiled program (docs/facet-vulkan10.md item 59).** The profile takes
/// the capability ImageQuery and OpImage, OpImageQuerySizeLod and
/// OpImageQueryLevels: vtn's txs with its lod and query_levels
/// (spirv_to_nir.c:3089-3096, :3119-3135, :3384-3386), a `texture_size` step of as
/// many integers as nir_tex_instr_dest_size gives the image - two for a
/// 2D image and a cube, three for a 3D one and a 2D array - and a
/// `texture_levels` step of one. The level is a source the passes read,
/// rename and replace. ntq_emit_txs reads the draw's word of each axis,
/// QUNIFORM_TEXTURE_WIDTH, _HEIGHT and _DEPTH, and ntq_minify makes each
/// the MAX of its SHR by the level and 1; an array's last is
/// QUNIFORM_TEXTURE_ARRAY_SIZE, not minified (nir_to_vir.c:895-960);
/// query_levels is QUNIFORM_TEXTURE_LEVELS (:972-975). The words are
/// `compile.Word.texture_size`, a unit and a field, which the draw
/// answers as get_texture_size_from_image_view does
/// (v3dv_uniforms.c:378-414): the view's first level's sides, a 3D
/// image's slices its depth, its layers and its levels. A query reads no
/// sampler state, so it takes the unit a sample of its set and binding
/// has, a comparison in it or not, or one of its own (descriptor_map_add,
/// v3dv_pipeline.c:516-561); in a selection's arm it keeps the arm, as
/// any tex does. The plan's `compile` refuses both.
///
/// A pipeline is made on a stack of its own, 128 KiB from exec's
/// NewStackRun: the back end holds about 24 KiB of frames at once, and
/// with FacetBoth's own that came to the end of the stack it ran on as a
/// shell command.
///
/// Tests: the V3D's 280, six new. 11 new modules of glslc's: glslc_size
/// two uniforms, each SHR by the immediate 0 and MAX 1, and no P0 or P1;
/// glslc_size_lod's SHRs by the FTOIZ of the red times 4.0;
/// glslc_size_layers' layers not shifted; glslc_size_volume's depth
/// shifted by 2; glslc_size_cube two; glslc_levels one word, no SHR;
/// glslc_size_sampled's sizes and the sample's P0 and P1 of one unit;
/// glslc_size_shadow's width of a unit a comparison is in, its height
/// dead; glslc_size_arm a kept arm; glslc_size_merged's level the FTOIZ
/// nir_opt_cse keeps; glslc_size_aliased one unit for two variables at
/// one binding. Of 25 mutations of the port, 25 fail the tests: one only
/// by not compiling, whose variant a test fails, and two only since
/// glslc_size_merged and glslc_size_aliased.
///
/// On the CM5 FacetBoth's 253 cases are each as they were at 1.180, and
/// its three new, glslc's textureSize and textureQueryLevels of the
/// texture of levels at levels 0 to 3, of the array at levels 0 to 2 and
/// of the 3D texture, are each 0 of 230400 pixels apart. FacetProbe
/// passes its 890 checks. Before the pipeline had a stack of its own,
/// FacetBoth 1.46 ran past the end of its 32 KiB in the shipped kept
/// branches, which 1.45 had drawn on the same stack; and its 3D case read
/// no varying, which the V3D's pipeline refuses where the vertex function
/// writes two, so it reads its level of the first float.
///
/// 182: **A texel at a level, on the V3D by a compiled program
/// (docs/facet-vulkan10.md item 59).** The profile takes OpImageFetch,
/// which vtn makes a txf with its lod (spirv_to_nir.c:3069-3076,
/// :3433-3438): a `sample` step of the lookup `fetch`, whose coordinate
/// is integers and whose level is required, as an explicit level's is. A
/// fetch has no implicit derivatives, and a cube is no image one is
/// fetched of (v3d_tex.c:376). handle_tex_src writes the integers to
/// TMUT, TMUR or TMUI as the image has them, S last, and the level to
/// TMUB (v3d_tex.c:85-150); TMUSF starts the lookup (:375-377). A fetch
/// reads no sampler state (nir_tex_instr_need_sampler), so its unit is
/// the unit of its set and binding, a comparison in it or not, and P1 is
/// written only where non_default_p1_config says so: where the fetch does
/// not skip its helper pixels - an implicit sample's coordinate it feeds
/// wants them (nir_opt_load_skip_helpers.c:151-156) - P1 is the constant
/// of its own bits, the per-pixel mask off (v3d_tex.c:312-354); with an
/// offset it is the default constant, the mask on, before P2
/// (:355-371). In a selection's arm a fetch keeps the arm, as any tex
/// does. The plan's `compile` refuses it.
///
/// Tests: the V3D's 286, six new. 9 new modules of glslc's: glslc_fetch's
/// stream P0's word alone, its level to TMUB and TMUSF, two FTOIZ;
/// glslc_fetch_zero's level 0; glslc_fetch_layers' layer to TMUI and
/// glslc_fetch_volume's slice to TMUR; glslc_fetch_offset's default P1
/// and P2 0x00F0E100; glslc_fetch_sampled's fetch and sample of one unit;
/// glslc_fetch_aliased's one unit that compares; glslc_fetch_arm a kept
/// arm; glslc_fetch_dependent's P1 the constant 0. A fetch of no level, a
/// cube's and a MinLod are refused. Of 18 mutations of the port, 18 fail
/// the tests.
///
/// On the CM5 FacetBoth's 254 cases are each as they were at 1.181, and
/// its five new, glslc's texelFetch at level 1, of an array's layer 2, of
/// a 3D texture's slice 3, (1, -2) texels away, and a sample at a place
/// the fetched texel moves by whole texels, are each 0 of 230400 pixels
/// apart. FacetProbe passes its 890 checks. The last case first moved its
/// sample by a 4096th of the texel, and was 136 pixels apart; moved to
/// the centres of texels, where no rounding of the place crosses an edge,
/// it is 0, so the 136 were places near an edge that the V3D and the
/// cores rounded to either side, not the fetch.
///
/// 183: **A sample with a gradient, on the V3D by a compiled program
/// (docs/facet-vulkan10.md item 59).** The profile takes the image
/// operand Grad: vtn's txd, its two derivatives sources of their own
/// (spirv_to_nir.c:3441-3448), of an explicit level's sample with no Bias
/// or Lod. v3d lowers every txd (`lower_txd`, vir.c:802;
/// nir_lower_tex.c:1833-1847), and lower_gradient (:855-912) is ported as
/// it reads: a txs at the integer 0 (build_texture_size, :112-118;
/// nir_get_texture_size, nir_builtin_builder.c:459-466) of
/// nir_tex_instr_dest_size's integers, their i2f32, the first two of an
/// array's (`component_mask`, :868-884); each derivative times it; fmax
/// of the two fsqrt of the fdot of each with itself, frcp of frsq by
/// `lower_fsqrt`; and flog2, the txl's lod (replace_gradient_with_lod,
/// :690-704), which v3d writes to TMUB and starts at TMUSLOD as any
/// explicit level's. A shadow sample's gradient is lowered as any, and an
/// offset kept. Two gradients of one texture read its size once, the two
/// txs one by nir_opt_cse. A cube's gradient, lower_gradient_cube_map's
/// (:707-852), is refused, not ported; and so is a gradient on an
/// implicit level's sample or a fetch.
///
/// Tests: the V3D's 291, five new. 7 new modules of glslc's:
/// glslc_grad_varying's two sizes, SHR and MAX, two ITOF, two RSQRT and
/// RECIP, an FMAX and a LOG to TMUB; glslc_grad_layers' first two sizes
/// of three, glslc_grad_volume's three; glslc_grad_shadow's TMUDREF;
/// glslc_grad_offset's P2; glslc_grad_twice's one size; glslc_grad_cube
/// refused. glslc_grad, refused until now, has its zero products taken
/// out. Of 18 mutations of the port, 18 fail the tests: three first did
/// only since a test checks the width of the txs, every product's kind,
/// and a variant that compiles.
///
/// On the CM5 FacetBoth's 259 cases are each as they were at 1.182, and
/// its four new are glslc's textureGrad of the texture of levels, levels
/// 0 to 3 mixed, 6 of 230400 pixels apart, 3 at worst, and the nearest,
/// 429 apart; of the array's layer 2, mixed, 2 apart, 3 at worst; and
/// textureGradOffset (1, -2) texels away, the nearest, 191 apart. Where
/// the nearest are apart is thin lines, the contours where the level is
/// a half: there the V3D's level - its RSQRT, RECIP and LOG, and the
/// TMU's own rounding of it - and the cores' exact one fall either side
/// in a pixel or two, as textureLod's nearest is apart, of an exact
/// level, where it is within a few thousandths of 1.5. FacetProbe passes
/// its 890 checks.
///
/// 184: **A cube's sample with a gradient, on the V3D by a compiled
/// program (docs/facet-vulkan10.md item 59).** lower_gradient_cube_map
/// (nir_lower_tex.c:707-852) is ported as it reads, of the coordinate
/// nir_normalize_cubemap_coords made, which v3dv's preprocess_nir does
/// before v3d's nir_lower_tex (v3dv_pipeline.c:406), as `normalizedCube`
/// comes before it here. The face: cond_z, z's magnitude at least the
/// larger of x's and y's, and cond_y, y's at least the larger of x's and
/// z's; each float of Q, dQdx and dQdy the bcsel on cond_z of the
/// coordinate's or a derivative's and of the bcsel on cond_y of its xzy
/// and yzx swizzles (:783-813), a bcsel a float. The quotient rule: the
/// reciprocal of Q's z, Q's first two times it, and each derivative's
/// first two less those times its z, times the reciprocal (:815-834).
/// The level: fadd(-1.0, fmul(0.5, flog2(L * (L * M)))), M the fmax of
/// the two fdots and L the cube's width at level 0 (:713-715, :836-848),
/// the txl's lod to TMUB and TMUSCM. The rules then do what they do: two
/// nested bcsels sharing a value are one on the ior of the conditions,
/// and a constant derivative's zero less a product is its fneg, v3d's
/// XOR of the sign.
///
/// Tests: the V3D's 294, three new, one of them working the steps out on
/// the host (`evaluatedOf`) for directions on each face of each sign and
/// on ties, against the lowering's arithmetic. 3 new modules of glslc's:
/// glslc_grad_cube_shadow's TMUDREF, glslc_grad_cube_constant's XOR and
/// glslc_grad_cube_varied's derivatives none along the direction;
/// glslc_grad_cube, refused at 1.183, compiles. Of 20 mutations of the
/// port, 20 fail the tests: four only once the ties, the txs's level and
/// the counts of FMUL and FMAX were tested. Two of those four are the
/// same value either way - the multiply by a reciprocal of 1 or -1, and
/// a cond_y of x and y - and fail only on Mesa's count of instructions.
///
/// On the CM5 FacetBoth's 263 cases are each as they were at 1.183, and
/// its new one, glslc's textureGrad of the cube's +z face, the nearest
/// magnified and linear minified, is 67 of 230400 pixels apart, 52 at
/// worst. The board's cube has one level, so the level says which of the
/// two filters is read: at or below 0 inside the square where the larger
/// of the face's two is at most 0.25, above it outside, and the two
/// regions agree. The first pixel apart, at 265,150, is where the face's
/// two are about -0.253 and -0.249, on that square's edge, some 365
/// pixels long; the run draws no map of the rest. FacetProbe passes its
/// 890 checks.
///
/// 185: **Two samples of one texture at one coordinate are one, on the V3D
/// (docs/facet-vulkan10.md item 59).** nir_opt_cse takes tex instructions
/// (instr_can_rewrite, nir_instr_set.c:47-52), and v3d's loop runs it
/// (nir_to_vir.c:2265); glslc -O leaves the two. A sample is now a value
/// the port's nir_opt_cse merges, where its unit, its sources, its
/// lookup - tex, txb, txl or txf - and its texel offset are another's
/// that dominates it, as nir_instrs_equal's tex compares pack_tex and the
/// sources (:297-327, :695-723). Two variables at one binding are two
/// units until the passes are done, and their samples are not merged,
/// where v3dv lowers the derefs to one index before v3d's nir_opt_cse:
/// not ported. The loop runs nir_opt_cse before nir_opt_peephole_select
/// (:2265, :2269-2279), so a tex an arm repeats of one before the
/// selection is gone from the arm when it is counted: a sample, a size or
/// a count of levels read in an arm keeps the selection a branch only
/// where no earlier one outside a kept selection's arms is the same, and
/// counts nothing in the arm's cost. One in an arm of a kept selection,
/// or in the other arm, is not the same, as it does not dominate.
///
/// Tests: the V3D's 298, four new. 15 new modules of glslc's: one sample
/// of glslc_sample_twice, _twice_lod, _twice_fetch and _twice_shadow, and
/// of _twice_one once the times 1.0 is taken out; two of _swapped and of
/// _bias_lod, three of _twice_apart; _twice_arm's arm flattened to four
/// selects of the one sample, _twice_nested's two arms, and the three
/// arms of glslc_tex_arms_dont_flatten under DontFlatten's limit of 0;
/// glslc_sample_kept_then_arm, _both_arms, _arm_offset and
/// glslc_tex_arms_kept kept. Of 21 mutations of the port, 21 fail the
/// tests: two first did only once a test had a count of levels and a
/// shadow sample alone in an arm, and one only in a variant that
/// compiles.
///
/// On the CM5 FacetBoth's 264 cases are each as they were at 1.184, and
/// its new one, glslc's sample of the texture with the same sample read
/// twice more in an arm, its blue, green, red and alpha times its red, is
/// 0 of 230400 pixels apart. FacetProbe passes its 890 checks.
///
/// 186: **An fabs of an fneg is the fabs of what it negates, on the V3D
/// (docs/facet-vulkan10.md item 59).** (('fabs', ('fneg', a)), ('fabs',
/// a)) (nir_opt_algebraic.py:232) is a rule of the port's
/// nir_opt_algebraic, of the floats nir_lower_alu_to_scalar makes an
/// instruction each of (nir_to_vir.c:2259): an fabs of a vector fneg is
/// the fabs of the vector, and one of a vector with a negated float is an
/// fabs a float, that float's of what it negates. The fneg's XOR and its
/// uniform of -0.0 go where nothing else reads it; the fabs
/// nir_normalize_cubemap_coords takes of a negated direction's floats
/// reads the floats, and only the direction keeps its fnegs.
///
/// Tests: the V3D's 299, one new, working glslc_abs_negated's colour out
/// on the host. 2 new modules of glslc's: glslc_abs_negated, of no XOR
/// and no uniform, and glslc_cube_negated, its fabs each of the input.
/// Of 6 mutations of the port, 5 fail the tests; the sixth, a second
/// operand given the scalar fabs a split makes, is the same program, the
/// fabs reading none.
///
/// On the CM5 FacetBoth's 265 cases are each as they were at 1.185, and
/// its new one, glslc's sample of the cube at the direction with its
/// first and third negated, on the +z instance and so of the -z face,
/// the nearest, is 0 of 230400 pixels apart. FacetProbe passes its 890
/// checks.
///
/// 187: **The 32-bit integers' divisions and remainders, on the V3D
/// (docs/facet-vulkan10.md item 59).** OpUDiv, OpSDiv, OpUMod, OpSRem and
/// OpSMod are vtn's udiv, idiv, umod, irem and imod (vtn_alu.c:304-310),
/// a float each once nir_lower_alu_to_scalar has run
/// (v3dv_pipeline.c:404), and nir_lower_idiv's lowering of them is ported
/// (vir.c:2019-2022; nir_lower_idiv.c:32-94): the SFU's RECIP of the
/// divisor's u2f32 made an integer of 2^32 less 512 times it, one Newton
/// step of it, the quotient the high word of the dividend times it, and
/// two steps that each take the divisor off the remainder where it is
/// still as large. A signed one is of the magnitudes, the quotient of the
/// sign of the operands' XOR, the remainder of the dividend's, and an
/// imod's the divisor added where the signs differ and it is not 0. Each
/// umul_high is nir_lower_alu's (`lower_mul_high`, v3dv_pipeline.c:201;
/// nir_lower_alu.c:119-158), Hacker's Delight's four 16-bit products of
/// the words' halves, each 32-bit product an UMUL24 and a MULTOP. The
/// constants the lowering is of are made once for an instruction's
/// floats, which nir_opt_cse makes of NIR's anyway: the tables of 128
/// steps hold a vector of two divisions, and not one of four. A divisor
/// that is a constant, or of whose floats one is, is nir_opt_idiv_const's
/// first (vir.c:2018), which is not ported: refused.
///
/// Tests: the V3D's 303, four new, with a host evaluation of the integer
/// steps. 8 new modules of glslc's: glslc_udiv, _idiv, _umod and _imod,
/// and an OpSRem of glslc_imod's, each ten 32-bit products and one RECIP,
/// worked out on the host for every pair of -100 to 100, or 0 to 100;
/// glslc_udiv_swapped and glslc_udiv_vector, two divisions each, worked
/// out the same; glslc_idiv_constant and glslc_udiv_part refused. The
/// lowering of two words is worked out for 19 values each way of every
/// sign and size, the most negative by -1 wrapping. Of 58 mutations of
/// the port, 57 fail the tests: the first numerator divided for every
/// float did only once a vector of two divisions fitted the tables, and
/// two only in variants that compile. The 58th, a lone float's result
/// made a construct of one, as the OpSelect reading does not, is the same
/// program for glslc_udiv, _idiv and _imod.
///
/// On the CM5 FacetBoth's 266 cases are each as they were at 1.186, and
/// its two new ones, glslc's unsigned division and its signed modulus of
/// two integers of the colour that span the word, each program checking
/// its result against its own operands, are 8 of 230400 pixels apart:
/// the 8 at the triangles' edge every case of their geometry has.
/// Compared byte for byte, the quotient was 349 pixels apart where the
/// two devices' interpolation makes an integer one apart, each quotient
/// right for its own: at 120,69 the cores' 210 and 41, the V3D's 210 and
/// 40. FacetProbe passes its 890 checks.
///
/// 188: **A division or remainder by a constant, on the V3D
/// (docs/facet-vulkan10.md item 59).** v3dv's preprocess_nir runs
/// nir_opt_algebraic (v3dv_pipeline.c:413, :443) before v3d's
/// nir_opt_idiv_const (vir.c:2018), a float at a time: by 1 the dividend
/// or 0, an imod or irem by -1 0, and by a power of two the rules'
/// shifts and masks (nir_opt_algebraic.py:200-217), v3d leaving
/// `lower_bitops` unset. An idiv's isign is lowered to imin(imax(a, -1),
/// 1) (`lower_isign`, v3dv_pipeline.c:200; nir_opt_algebraic.py:2836).
/// Another divisor is nir_opt_idiv_const's (nir_opt_idiv_const.c:29-152):
/// by 0 a 0, an unsigned one above 2^31 a b2i32 of a comparison (an AND
/// with 1, nir_to_vir.c:1524-1528), the most negative its own cases, and
/// else Hacker's Delight's multiply by util_compute_fast_udiv_info's or
/// _sdiv_info's magic number (util/fast_idiv_by_const.c:46-237), its
/// uadd_sat a bcsel (`lower_uadd_sat`, v3dv_pipeline.c:165;
/// nir_opt_algebraic.py:2539) and its imul_high nir_lower_alu's, the
/// high halves' shifts an ishr (nir_lower_alu.c:119-158). A float whose
/// divisor is not a constant is nir_lower_idiv's, as at 1.187.
///
/// Tests: the V3D's 306, four new, and 1.187's refusal of a constant
/// divisor gone. Two new modules of glslc's: glslc_udiv_constants, by 7,
/// 4 and 16 and a remainder by 7, five 32-bit products and no RECIP, and
/// glslc_idiv_constants, by -5, 8, 6 and -4, ten. 1.187's
/// glslc_idiv_constant is four, and glslc_udiv_part's constant float a
/// multiply beside its other float's RECIP: 14 and one. The magic numbers
/// are pinned for 3, 5, 6, 7 and 641 unsigned and for 3, 5, 7, -5 and -7
/// signed; each of the five operations is worked out on the host for 21
/// dividends by 41 divisors of every sign and size, among them 14, 28, 56
/// and 2^31 + 2, through the reading and through the builders alone; and
/// an unsigned division by 2^31 + 1, 3000000000, 2^32 - 16 and 2^32 - 1
/// is a comparison's b2i32 with no multiply. Of 53 mutations of the port,
/// 50 fail the tests, one only in a variant that compiles. Of the three
/// left, the round-up test made strict (fast_idiv_by_const.c:113) is the
/// same: a remainder half the divisor needs a divisor that is a power of
/// two, which never comes there. The round-down test made strict (:134)
/// changed no divisor of random ones, of 2^n - 1 or of their multiples by
/// 2^k, and the signed test numerator one larger (:199) none up to 300000
/// or of random ones.
///
/// On the CM5 FacetBoth's 268 cases are each as they were at 1.187, and
/// its four new ones, glslc's unsigned divisions and remainders and its
/// signed divisions and moduli by constants of an integer of the colour,
/// each program checking its results against its own dividend, are 8 of
/// 230400 pixels apart: the 8 at the triangles' edge every case of their
/// geometry has. Each is worked out on the host for all 65536 pairs of
/// the colour's integers, and a break of each of the lowering's paths
/// shows in one of them. Two programs of all the checks were 142 and 178
/// steps, past the tables' 128, and right on the host with the tables
/// raised: they are split into four of 88 to 117. FacetProbe passes its
/// 890 checks.
///
/// 189: **Tables of 256 steps (docs/facet-vulkan10.md item 59).** A body
/// may compute 256 values, where it might 128 since 1.152: 1.188's two
/// programs of five divisions by constants and their checks were 142
/// and 178 steps before their dead ones went, and FacetBoth split them in
/// four. NIR has no such bound, its instructions and nir_from_ssa's sets
/// being allocated as they grow; the port's tables are fixed, on the heap.
/// The from-SSA walk's sets of where each float is read are a bit a step,
/// a Mask of `most_steps` bits where they were a u128, and are Emit's on
/// the heap: 32 KiB of them at 256 steps, the whole of the stack a
/// command is given (CLI_DEFAULT_STACK, 4096 words). A web's number is a
/// u16. Work is 70 KiB and Emit 54 KiB; the driver's deepest frames are
/// the algebraic pass's 9.4 KiB, apart from the walk, and the walk's
/// 4.7 KiB and the copies' 8 KiB within it, 12.7 KiB where they were
/// 14.6.
///
/// Tests: the V3D's 308, two new. glslc_udiv_many and glslc_idiv_many,
/// 1.188's two programs, are 18 and 13 32-bit products and no RECIP, each
/// worked out on the host for all 65536 pairs of the colour's integers.
/// glslc_selection_late is glslc_selection_early, a selection kept for
/// its false arm's twelve sines, after six divisions by 7 that put its
/// begin at step 133: the same copies and products under the mask,
/// and one more copy of ~0 for each division's uadd_sat. 1.187's
/// glslc_integers with its first OpIMul made an OpSDiv, a scalar where
/// that test said a vector of four, is more than 128 steps and compiles:
/// one RECIP and 11 products. Of 7 mutations, 4 fail the tests. A walk
/// whose steps after one stop at the 127th fails the late selection.
/// The three left: the steps after the 254th none and not the 255th,
/// which only a program of all 256 steps tells; a web's no-web 0xFF, the
/// same program, a web being a phi's and the steps' 256 holding fewer
/// than 255 phis beside a selection's marks; and the set of the floats
/// the colour reads left uncleared, the same in a Debug build, where it
/// is 0xAA bytes, whose bool reads false. Set where it is not, it fails.
///
/// On the CM5 FacetBoth's 272 cases are each as they were at 1.188, and
/// its two new ones, 1.188's programs whole, are 8 of 230400 pixels
/// apart: the 8 at the triangles' edge every case of their geometry has.
/// FacetProbe passes its 890 checks.
///
/// 190: **Flat and non-perspective varyings, and integer ones
/// (docs/facet-vulkan10.md item 59).** The reading takes `Flat` and
/// `NoPerspective` of a fragment program's inputs and a vertex program's
/// outputs, as vtn sets var->data.interpolation of them
/// (vtn_variables.c:1370-1374), and refuses either of anything else, or
/// with a literal. A fragment program's integer input is read where it is
/// flat, and a vertex program's integer output written; an integer
/// attribute is still not ported. emit_fragment_varying is ported whole
/// (nir_to_vir.c:1049-1121): with perspective the ldvary's value times W
/// plus the C coefficient, without it the value plus C, and flat C alone,
/// the value moved nowhere (emit_flat_varying, :1040-1046), each input's
/// flag set by the number it was given, as v3d_set_fs_prog_data_inputs
/// gives prog_data its flags of the first 24 (vir.c:985-1003). The
/// compiled program carries them, and every draw of it writes
/// FLAT_SHADE_FLAGS and NON_PERSPECTIVE_FLAGS, the higher numbered
/// zeroed, or the ZERO_ALL of either where it has none, as v3dv writes
/// them for a pipeline (cmd_buffer_emit_varyings_state,
/// v3dvx_cmd_buffer.c:1756-1831); the binner's list no longer zeroes them
/// once at its start. CFG_BITS sets "Direct3D Provoking Vertex", so that
/// a triangle's first vertex provokes it, Vulkan's, as v3dv sets it for a
/// pipeline that does not ask for the last (v3dvx_pipeline.c:200-210),
/// where the V3D took the last. A strip's every other triangle is
/// (v_i, v_i+2, v_i+1), Vulkan's, where it was (v_i+1, v_i, v_i+2): the
/// same face, the first vertex the one that provokes it, on the cores'
/// fixed flat form as on the V3D. The plan, which interpolates with
/// perspective alone, refuses a program of either. A draw's state at
/// its most, the occlusion query and the branch out are 125 bytes of the
/// 192 a part of the list keeps.
///
/// Tests: the V3D's 313, five new, and the driver's one of the strip and
/// the fan. glslc_interpolations, a varying of each kind, eight floats, is
/// flags 0x30 and 0xC0, eight ldvarys, six FADDs of C and two moves of
/// it. glslc_flat_integer is flags 0xF, four moves of C, four UTOFs and
/// four products, and every byte of its varying is worked out on the
/// host. The integers made NoPerspective are refused as a type, Flat on
/// the colour written or on a vertex program's attribute refused, and a
/// vertex program's flat colour is glslc_vertex_as_it_is's words. Of 28
/// mutations, 25 fail the tests, the strip's old order the driver's
/// alone, and the three that only failed to compile fail them made to
/// compile.
///
/// On the CM5 FacetBoth's 274 cases are each as they were at 1.189, and
/// its three new ones, glslc's vertex and fragment shaders of a flat
/// colour, of the colour as four flat integers and of the colour without
/// perspective under a W of 1 + 2 * the blue, are 5 of 230400 pixels
/// apart: the 5 at the triangles' edge that "shipped vertex shader", the
/// same geometry through a compiled vertex program, has. The cores carry
/// the first vertex's colour at all three corners, and the colour times
/// W read without dividing; the picture without perspective is the
/// smooth one of a W of 1, as it is to be. FacetProbe passes its 890
/// checks.
///
/// 191: **Tables for longer modules (docs/facet-vulkan10.md item 59).** A
/// module may use 4096 ids, where it might 256, declare 256 constants,
/// where it might 32, and come to 4096 words, where it might 256; a
/// program may read 256 uniforms, where it might 32. None of the four is
/// Mesa's: vtn allocates its values by the module's bound and each
/// nir_constant as it is read (spirv_to_nir.c), and the uniform stream
/// and the packed instructions grow as they are added
/// (vir_get_uniform_index, vir.c:2771; v3d_vir_to_qpu). The ids ran out
/// first, a GLSL operation being several of them, its loads, constants
/// and vectors beside it: at 1.189 a chain of 70 operations was refused
/// at 310. The port's tables are fixed and on the heap: Work is 296 KiB,
/// where it was 70, 40 bytes an id. A Code's uniforms are Work's, as its
/// words are, and the driver copies them into the program it keeps,
/// which holds 256 of 12 bytes. planLoop's reading of each id is Work's,
/// at 40 KiB more than the stack a command is given, where it was 2.5
/// KiB of the call's own. A pipeline is compiled on the driver's own
/// stack of 128 KiB (since 1.181): makePipelineHere's frame is 2.3 KiB,
/// where it was 6.1, and V3DTest's fragments.compiled 0.6 KiB, where it
/// was 3.1. A first draft held a Code's 256 uniforms by value, and came
/// to 32.2 and 13.9 KiB: V3DTest's chain past the 32 KiB its command is
/// given. An id of 4096 an instruction defines,
/// which `spirv.look` does not hold to the bound, is refused as it is
/// read. Facet's own profile keeps its 1024: a module of more is still
/// a module, and the pipeline takes it to discard, as it takes any
/// module `look` cannot read to its end.
///
/// Tests: the V3D's 315, two new. glslc_many_ids, the colour through 28
/// products and sums by constants of their own and a loop of three, is
/// 404 ids, 224 uniforms, 460 floats of constants and 257 words, and
/// worked out on the host for three colours as its f32 products and sums
/// are; and a bound of 4096 is read, of 4097 refused. Of 6 mutations,
/// all fail the tests. One failed none at first: the test of an id
/// against the tables made `>`, where `look` refuses the bound past 4096
/// before it, until an OpLoad was given the id 4096.
///
/// On the CM5, FacetBoth's 277 cases are each as they were at 1.190. Its
/// new one, glslc_many_ids on the V3D beside its products and sums worked
/// out on the cores, is 8 of 230400 pixels apart: the 8 at the triangles'
/// edge every case of its geometry has. FacetProbe passes its 890 checks.
///
/// 192: **gl_VertexIndex and gl_InstanceIndex (docs/facet-vulkan10.md item
/// 60).** A vertex program reads VertexIndex and InstanceIndex, which vtn
/// reads as SYSTEM_VALUE_VERTEX_ID and _INSTANCE_INDEX
/// (vtn_variables.c:908-921): any other built-in of a variable is still
/// refused. Before its attributes it loads a row of the VPM for each of
/// its instance id, base instance and vertex id that it reads, in that
/// order (ntq_setup_vs_inputs, nir_to_vir.c:2416-2438), each attribute's
/// first float after them (ntq_emit_load_input, :2948-2961), and its VPM
/// input is a float more for each (vir.c:894-899). InstanceIndex is the
/// instance id and the base instance summed (nir_lower_system_values.c:
/// 202-208). The coordinate program reads the vertex program's rows: v3dv
/// compiles both of one NIR, whose system values it gathers once
/// (v3dv_pipeline.c:1875), and its loads of what it does not use are dead
/// code. Where it reads one and none of its first driver location, that
/// location takes a row all the same, which the draw has the VPM load a
/// float into: GFXH-1602 (nir_to_vir.c:2963-2973,
/// v3dvx_cmd_buffer.c:2730-2737). The shader record says what each
/// program reads, the Draw Index record's bits 2 to 4 and 7 to 9
/// (v3dvx_pipeline.c:434-439).
///
/// Where it is not v3dv's: the draw numbers its vertices from the lowest
/// it draws, the attributes made floats on the CPU from there, so the
/// VPM's vertex id counts from 0 there, and VertexIndex is it plus a
/// uniform of the first vertex. That is nir_lower_system_values'
/// load_vertex_id where a driver's ids are zero based (:81-83), which
/// v3dv's are not (v3dv_pipeline.c:212). Each instance is a draw of its
/// own, its instance id 0 and its base instance the instance, written
/// with Base Vertex Base Instance (v3dvx_cmd_buffer.c:2821-2829).
///
/// Tests: the V3D's 321, six new. glslc_vertex_index reads all three
/// rows and glslc_index_place the vertex id alone, its coordinate program
/// GFXH-1602's row; a coordinate program that reads none of the rows and
/// not its first driver location takes no row; each program's stream says
/// the rows it reads, and a coordinate program told no rows reads its
/// attributes a place sooner. VertexId, which Vulkan has not, is refused,
/// and VertexIndex twice; the Draw Index record's bits are each tested
/// alone. Of 19 mutations, 17 fail the tests. Of the other two, the check
/// that the built-ins decorate an input variable is behind another: a
/// decoration moved off its variable leaves that an integer attribute,
/// refused first; and the test of a row's value being read is the same
/// as none, since layOut has dropped an unread value's step before the
/// rows are counted. Four failed none at first, or only failed to
/// compile: the instance id's bit and the base instance's swapped, until
/// each was tested alone; GFXH-1602's row taken without a built-in, until
/// vertex_flat with p and c swapped; and the rows not counted, or every
/// one loaded, until made mutations that compile.
///
/// On the CM5, FacetBoth's 278 cases are each as they were at 1.191. Its
/// two new ones, glslc's two vertex shaders through "shipped smooth", are
/// 11 and 0 of 230400 pixels apart, at the triangles' edges. With the
/// cores' models made wrong on purpose they are 53,595 and 74,374 apart,
/// so the V3D draws them with its own programs. FacetProbe passes its 890
/// checks.
///
/// 193: **gl_PointSize (docs/facet-vulkan10.md item 60).** A vertex
/// program may store gl_PerVertex's gl_PointSize beside its gl_Position,
/// once. v3dv sets per_vertex_point_size of any vertex shader that writes
/// it, whatever the pipeline draws (v3dv_pipeline.c:1375-1376, 1418-1419),
/// and so both programs store it: in the VPM's row after the
/// fixed-function outputs, the vertex program's row 4 and the coordinate
/// program's 6, the varyings a row later (v3d_nir_setup_vpm_layout_vs,
/// v3d_nir_lower_io.c:427-428). What is stored is the larger of it and
/// 1.0, nir_lower_point_size's fmax (vir.c:1110-1111), which
/// nir_opt_constant_folding folds where the program writes 1.0. The
/// shader record's bit 0 says the VPM holds it (writes_psiz, vir.c:901-902;
/// v3dvx_pipeline.c:379, :402). A pipeline that draws points is still
/// drawn with the vertex function, its points made triangles on the CPU.
///
/// Tests: the V3D's 324, three new. glslc_point_size stores the alpha's
/// eight times, at least 1.0, at row 4 and its colour at rows 5 to 8, in
/// the order the program stores them, and its coordinate program stores
/// it at row 6; glslc_point_one stores 1.0 with no fmax; glslc_point_last
/// stores its colour first and the point size after it. A second store of
/// it is refused, and so is a store to gl_ClipDistance; the record's bit
/// 0 is tested. Of 12 mutations, all fail the tests. Three failed none at
/// first, or only failed to compile: the point size stored after every
/// varying, until glslc_point_last; the stores made all in one order,
/// whose uniforms and pictures are the same, until the rows of the steps
/// were tested; and the record's bit dropped, until made a mutation that
/// compiles. The draw's handing the bit on is the board's to test.
///
/// On the CM5, FacetBoth's 280 cases are each as they were at 1.192. Its
/// two new ones, glslc_point_size and glslc_point_one through "shipped
/// smooth", are each 5 of 230400 pixels apart: the same 5, first pixel and
/// worst as "shipped vertex shader", the same program without a point
/// size. With the cores' models made wrong on purpose they are 70,815
/// apart and the V3D's pixels as they were, so the V3D draws them with
/// its own programs, and reads their varyings from the rows after the
/// point size's. FacetProbe passes its 890 checks.
///
/// 194: **The V3D compiler's compute stage (docs/facet-vulkan10.md item
/// 60).** A GLCompute module compiles as v3dv compiles a compute
/// pipeline's shader (pipeline_compile_compute, v3dv_pipeline.c:3320):
/// `compileComputeThroughMesa`, whose `Code.compute` says the workgroup's
/// size and that workgroups may share a supergroup (v3d_cs_set_prog_data,
/// vir.c:1024-1034). The device does not run it yet: its dispatches are
/// still the cores' (`_compute.dispatch`).
///
/// The workgroup is LocalSize's, or the WorkgroupSize constant's, which
/// takes its place (spirv_to_nir.c:5294-5299, 7424-7435), and is refused
/// past 256 invocations (V3D_MAX_CSD_WG_SIZE, v3d_limits.h:82): v3dv runs
/// a larger one as a loop of 256 (nir_lower_workgroup_size,
/// v3dv_pipeline.c:3300-3311), which is not ported. The program reads
/// NumWorkgroups, WorkgroupId, LocalInvocationId, GlobalInvocationId and
/// LocalInvocationIndex (vtn_variables.c:1039-1062):
/// - the CS payload's two words are rf3 and rf2 (nir_to_vir.c:4953-4954);
/// - the workgroup id is the first word's two halves and the second's low
///   half (:3885-3898), plus the dispatch's base, a uniform each
///   (:3900-3910; nir_lower_system_values.c:215-218), and the count of
///   workgroups a uniform each (:3877-3883), QUNIFORM_WORK_GROUP_BASE and
///   QUNIFORM_NUM_WORK_GROUPS (v3dv_uniforms.c:645-656);
/// - the local index is the second word's top bits
///   (emit_load_local_invocation_index, :3509-3514): as many as the
///   workgroup's size, or 64 if that is larger, rounded up to a power of
///   two, needs (:4963-4964);
/// - the local id is made of it (lower_cs_local_id_to_index,
///   v3dv_pipeline.c:176): the index alone where the workgroup is a line
///   (try_lower_id_to_index_1d, nir_lower_system_values.c:492-508), else
///   its remainder and quotients by the size (lower_id_to_index,
///   :456-483), masks and shifts of a power of two;
/// - the global id is (workgroup id + base) * size + local id (:701-709).
///
/// A compute program writes its storage buffers and does atomics on
/// them, as a fragment program does. Workgroup memory is refused, and so
/// is OpControlBarrier, which the profile does not take.
///
/// Tests: the V3D's 330, six new. glslc_compute_ids, a 16x1x1 workgroup,
/// reads its global id and local index; glslc_compute_grid, 4x4x2, its
/// local id, workgroup id and count of workgroups; glslc_compute_atomic
/// adds to a word. Their streams, the payload's registers and the masks,
/// shifts and multiplies are tested, and a WorkgroupSize constant of
/// (1, 1, 1), (1, 16, 1) and (16, 16, 1) overrides LocalSize. A workgroup
/// of no invocation, of more than 256 or of no size said is refused, and
/// so are Workgroup memory, a fragment program's built-in or execution
/// mode, a vertex program's built-in and a built-in twice. A compute
/// module is no fragment or vertex program, nor the other way round. Of
/// 35 mutations, 33 fail the tests. The other two are checks behind
/// others: a WorkgroupSize constant of other than three integers, which
/// spirv-val refuses and glslc cannot write, and a built-in on something
/// other than an input variable, which leaves that variable an integer
/// input or a buffer without its binding, refused first. Four failed none
/// at first, or only failed to compile: the local id of (1, 1, N) and of
/// (1, N, 1), until those sizes were tested; and the payload's words
/// swapped and the global id of another local id, until made mutations
/// that compile. Two more found the workgroup id and the local id made
/// once for the global id and for the program's own read no different
/// from made twice: nir_opt_cse's port makes them one, so they are made
/// anew, as NIR makes them.
///
/// On the CM5 nothing draws or dispatches differently: FacetBoth's 282
/// cases are each as they were at 1.193, and FacetProbe passes its 890
/// checks.
///
/// 195: **The V3D runs compute shaders, through its compute shader
/// dispatcher (docs/facet-vulkan10.md item 60).** CreateComputePipelines
/// hands the driver the entry's SPIR-V beside its function
/// (`Pipeline.compute_words`, `make_pipeline`), and DestroyPipeline calls
/// `unmake_pipeline` for a compute pipeline too. The cores' driver leaves
/// the function to run. The V3D's compiles the words
/// (`compileComputeThroughMesa`) into its own memory, with a spill buffer
/// where the program needs one. What it makes no program of runs on the
/// cores as before: words the compiler refuses (past 256 invocations a
/// group, Workgroup memory, a barrier), a sampler, or a workgroup other
/// than the entry's.
///
/// A dispatch outside a render pass is then a CSD job, as v3dv's
/// cmd_buffer_dispatch makes one (v3dv_cmd_buffer.c:4464-4487), run as it
/// is played:
/// - its uniforms are a draw's, of what compute pipelines bound, with
///   NumWorkgroups the dispatch's counts and the base 0
///   (v3dv_uniforms.c:645-656);
/// - its seven words are cmd_buffer_create_csd_job's (:4344-4461) in
///   `csd.configuration`: the counts, the workgroups a supergroup packs
///   (v3d_csd_choose_workgroups_per_supergroup, v3d_util.c:32-99), the
///   batches, less one before V3D 7.1.6, and the program with SINGLE_SEG,
///   THREADING and, before 7.1, PROPAGATE_NANS;
/// - the engine runs it as Linux's v3d_csd_job_run does
///   (v3d_sched.c:329-383), CFG0 last, until INT_CSDDONE
///   (v3d_irq.c:137-140), and cleans the caches after it, as Linux
///   always does after a CSD job (v3d_submit.c:535-562); the storage
///   buffers go out of the CPU's caches before and are dropped after;
/// - an indirect dispatch reads its counts on the CPU as it is played, as
///   v3dv's CPU job and the kernel read them (cmd_buffer_dispatch_indirect,
///   v3dv_cmd_buffer.c:4508-4556; v3d_rewrite_csd_job_wg_counts_from_
///   indirect, v3d_sched.c:393-436). A count past the CSD's 16 bits runs
///   on the cores, as does a dispatch whose program reads a buffer it has
///   not bound.
///
/// `compute_on_device` stays false: it says where compute functions run,
/// and those are still the cores'. The V3D's tests are 335, five new, of
/// the configuration. Of 24 mutations of it, 19 fail them. The other five
/// are no different: Mesa's two shortcuts, a group of a multiple of 16
/// alone and a supergroup of no lane unused, which the loop comes to as
/// well; a tie of unused lanes, which no loop of at most 16 meets before
/// it meets none unused; the workgroup size's mask, whose one size past
/// 8 bits, 256, sets the bit a supergroup of one sets anyway; and Mesa's
/// assert of a count of batches of all ones.
///
/// On the CM5 FacetBoth 1.59 has two new cases, "shipped compute: writes
/// vertices" and "shipped compute: writes a draw's numbers", whose
/// shaders the module ships the SPIR-V of. The first is 0 of 230400
/// pixels apart. The second is 11 apart, the same 11 as "compute: writes
/// a draw's numbers", whose draws it writes the same, from a buffer
/// cleared first. With the cores' functions made wrong on purpose they
/// are 85,628 and 64,296 apart: the V3D runs its own programs. The other
/// 282 cases are each as they were at 1.194, and FacetProbe passes its
/// 890 checks.
/// 196: **GLSL.std.450's inverse and hyperbolic trigonometry, Fma,
/// Cross, FaceForward, Reflect and Refract (docs/facet-vulkan10.md item
/// 59).** The V3D's compiler takes fifteen more of GLSL.std.450's
/// functions, each built as vtn_glsl450.c builds it:
/// - Asin is nir_asin's, build_asin's formula of Abramowitz and Stegun
///   with Taylor's below 0.21502245 (nir_builtin_builder.c:184-237), and
///   Acos pi/2 less build_asin without it (:239-248);
/// - Atan is nir_atan's polynomial (:250-298), Atan2 nir_atan2's quarter
///   turn (:300-393), and their sign nir_copysign's IOR of IANDs
///   (nir_builtin_builder.h:150-168);
/// - Sinh, Cosh, Asinh, Acosh and Atanh are vtn's of fexp, flog and fsqrt
///   (vtn_glsl450.c:352-366, 375-390), and Tanh nir_tanh_emulated's
///   (nir_builtin_builder.c:480-512), the V3D having no has_tanh;
/// - Fma is ffma_weak as an FMUL and an FADD (vtn_glsl450.c:152-155;
///   nir_opt_algebraic.py:424), Cross nir_cross3's
///   (nir_builtin_builder.c:38-48), and FaceForward, Reflect and Refract
///   vtn's (vtn_glsl450.c:304-350);
/// - a comparison or bcsel of vectors is one of each float.
///
/// Still left out are Modf, Frexp, Ldexp, Determinant, MatrixInverse,
/// the bit finds, the packing functions and the interpolation functions.
///
/// glslc_inverse_trig, glslc_hyperbolic and glslc_geometry, of 269, 305
/// and 300 words, are each worked out on the host for eight colours,
/// within 1e-4 of std.math's functions or 1e-5 of the same sums. The
/// V3D's tests are 338, three new. Of 51 mutations, 46 fail them; the
/// other five change nothing they can see: a copysign mask clearing an
/// exponent bit no value below 2 sets, Taylor's part begun at 0.015,
/// Atan's |u| <= 1 made <, Atan2's x <= 0 made <, and Cross's refusal of
/// vectors other than vec3s, which spirv-val refuses too.
///
/// On the CM5 FacetBoth 1.60's three new cases, glslc's modules on the
/// V3D beside the same functions on the cores, are 8, 8 and 12 of 230400
/// pixels apart: the 8 at the triangles' edge, and 4 on the line where
/// Refract's k is 0, which an eta of 0.66 takes away. With the cores'
/// functions made wrong on purpose they are 46,565 apart each. The other
/// 284 cases are each as they were at 1.195, and FacetProbe passes its
/// 890 checks.
/// 197: **GLSL.std.450's bit finds (docs/facet-vulkan10.md item 59).**
/// FindILsb, FindSMsb and FindUMsb are vtn's find_lsb, ifind_msb and
/// ufind_msb (vtn_glsl450.c:178-180), lowered as the V3D's options have
/// them (lower_find_lsb, lower_ifind_msb, lower_ufind_msb, has_uclz;
/// v3dv_pipeline.c:194-211): 31 - uclz of x & -x, of x ^ (x >> 31) and
/// of x (nir_opt_algebraic.py:2717-2738), each -1 for a word with no bit
/// to find. uclz is a new integer step, the V3D's CLZ
/// (nir_to_vir.c:1696-1697), folded where its word is a constant.
///
/// glslc_bit_finds, of 334 words, answers for eight colours exactly what
/// GLSL's definitions of the finds answer, among them words of bit 31,
/// of none, and of none turned, which is -1. The V3D's tests are 339,
/// one new. Of 16 mutations, 14 fail them; the other two change nothing:
/// FindSMsb's shift made 30, which leaves every word's highest bit unlike
/// the sign where it was, and a uclz counted as reading step 0, which is
/// read anyway.
///
/// On the CM5 FacetBoth 1.61's "shipped bit finds" is 56 of 230400
/// pixels apart: the 8 at the triangles' edge, and 48 where, by every
/// sign, the colour times 31 crosses a whole number between the two
/// devices' interpolations; with 15 places they are 30. With the cores'
/// function made wrong on purpose it is 46,565 apart. The other 287
/// cases are each as they were at 1.196, and FacetProbe passes its 890
/// checks.
/// 198: **GLSL.std.450's Modf, Frexp and Ldexp (docs/facet-vulkan10.md
/// item 59).** ModfStruct is vtn's (vtn_glsl450.c:546-562): the
/// fraction and the whole of |x|, each with x's sign bit, the fraction
/// the signed zero where |x| is infinite. FrexpStruct is nir_frexp_sig
/// and nir_frexp_exp (vtn_glsl450.c:575-581) as nir_lower_frexp lowers
/// them (nir_lower_frexp.c:29-159; vir.c:841), its fisfinite feq(x, x)
/// (nir_opt_algebraic.py:4233). Ldexp is nir_ldexp
/// (vtn_glsl450.c:408-418), lowered as the V3D has no has_ldexp
/// (nir_opt_algebraic.py:3255-3327): the exponent held to -254 to 254,
/// and f multiplied by 2 to its half and by 2 to the rest, each power of
/// two made of its bits. Both structs are held as a struct value is, and
/// OpCompositeExtract reads their members.
///
/// glslc_modf_frexp, of 352 words, answers for eight colours within
/// 10^-6 what std.math's trunc, frexp and ldexp answer, among them 0,
/// whole numbers either side of it, -4 and 4; Ldexp of constants folds,
/// up to 2 to 128 and held at both ends. The V3D's tests are 341, two
/// new. Of 26 mutations, 25 fail them; the other takes out the check
/// that a struct's two members are of one width, which no test hands in
/// and spirv-val refuses.
///
/// On the CM5 FacetBoth 1.62's "shipped modf, frexp and ldexp" is 52 of
/// 230400 pixels apart, each listed: the 8 at the triangles' edge, and
/// 44 on a step of the shader that the two devices' interpolations fall
/// either side of, each the size of its step - a whole number of c.x or
/// c.y, a seventh of x or y, a power of two of c.z either side of 0, and
/// the octaves under Frexp's clamp around c.z = 0. With the cores'
/// function made wrong on purpose it is 46,565 apart. The other 288
/// cases are each as they were at 1.197, and FacetProbe passes its 890
/// checks.
/// 199: **GLSL.std.450's packing of snorms and unorms
/// (docs/facet-vulkan10.md item 59).** PackUnorm4x8, PackSnorm4x8,
/// PackUnorm2x16 and PackSnorm2x16 are NIR's pack_unorm_4x8 and the
/// others (vtn_glsl450.c:606-609) as the V3D's lower_pack_* lower them
/// (v3dv_pipeline.c:179-180, 183-184; nir_opt_algebraic.py:2757-2780):
/// held, scaled, rounded to even and made integers, then each float's
/// low byte or half shifted to its place and or'ed
/// (nir_lower_alu_width.c:276-298). The four unpackings
/// (vtn_glsl450.c:612-615) are the places extracted, made floats and
/// divided, the signed held to -1 (nir_opt_algebraic.py:2787-2813), the
/// extracts lower_extract_byte's and lower_extract_word's (:2740-2754).
/// New rules: an ishl of an iand, and an iand of an ishl or a ushr,
/// whose mask is what the shift keeps, is the shift alone (:702-714),
/// and a shift right by 0 its operand (:1803, :1805). A float of a
/// constant, and a vector of constants, are constants, so that the
/// packings of constants fold; and the host's evaluator works out fsat
/// and fround_even.
///
/// glslc_packing_bytes and glslc_packing_halves, of 308 and 285 words,
/// answer for eight colours within 10^-6 what GLSL's definitions
/// answer; one shader of all eight would be past the 256 steps. Their
/// programs' iands, shifts and iors are what Mesa's lowering and rules
/// leave, and FTOIN, FROUND and FTOUZ are nir_to_vir's. The V3D's tests
/// are 344, three new, and the rules' test has 13 cases more. Of 38
/// mutations, all 38 fail them.
///
/// On the CM5 FacetBoth 1.63's "shipped packing in bytes" and "shipped
/// packing in halves" are each 8 of 230400 pixels apart, the 8 at the
/// triangles' edge. With the cores' functions made wrong on purpose they
/// are 46,171 and 46,482 apart. The other 289 cases are each as they
/// were at 1.198, and FacetProbe passes its 890 checks.
/// 200: **GLSL.std.450's PackHalf2x16 and UnpackHalf2x16
/// (docs/facet-vulkan10.md item 59).** PackHalf2x16 is NIR's
/// pack_half_2x16 (vtn_glsl450.c:610), which lower_pack_half_2x16
/// (v3dv_pipeline.c:187) has nir_lower_alu_width lower to
/// pack_half_2x16_split of its two floats (nir_lower_alu_width.c:246-252),
/// the V3D's VFPACK (nir_to_vir.c:1809-1811). UnpackHalf2x16 is the vec2
/// of f2f32 of each half of unpack_32_2x16 (nir_lower_alu_width.c:267-274),
/// the halves u2u16 of the word and of it shifted down by 16
/// (nir_lower_packing.c:61-62; nir_opt_algebraic.py:2271-2272), each an
/// FMOV of a low half (nir_to_vir.c:1575-1578, 1599-1611), the shift then
/// taken out (vir_opt_alu.c:62). The new integer operations pack_half and
/// half_float are worked out on the host with f16, the nearest even.
///
/// glslc_packing_half, of 360 words, answers for eight colours within
/// 10^-6 what GLSL's definitions answer; 1 + k/4096 and its negative,
/// a quarter, a half or three quarters of the way between two halves,
/// say how VFPACK rounds. Packings of constants fold, ties to the even
/// and 65520 to infinity. The V3D's tests are 346, two new. Of 13
/// mutations, 11 fail them; of the other two, one takes half_float out
/// of the unary operations, which changes nothing, as a unary step's
/// second operand is 0 and nothing reads it, and the other swaps
/// VFPACK's operands, which on the CM5 makes the new case 46,565 apart.
///
/// On the CM5 FacetBoth 1.64's "shipped packing of halves" is 32 of
/// 230400 pixels apart, each listed: the 8 at the triangles' edge, 21 on
/// a step of k that the two devices' interpolations fall either side of,
/// and 3 on c.x = 0, where a half's bits go with the logarithm of a small
/// value. So VFPACK rounds to the nearest even: with the cores' halves
/// rounded toward zero on purpose the case is 29,585 apart, and with the
/// cores' function made wrong on purpose 46,565. The other 291 cases are
/// each as they were at 1.199, and FacetProbe passes its 890 checks.
/// 201: **GLSL.std.450's Determinant and MatrixInverse
/// (docs/facet-vulkan10.md item 59).** Determinant is vtn's
/// build_mat_det (vtn_glsl450.c:79-89, 634-637): build_det's column 0
/// times the vector of its minors (:53-77), each build_mat_subdet's
/// determinant of the matrix without that row and column 0, a larger
/// one's columns swizzled to all but the row (:28-51). MatrixInverse is
/// matrix_inverse (:91-121, 639-642): the adjugate of the signed minors
/// times the frcp of the determinant, held as a matrix value. Both are
/// of square matrices alone. The minors vtn builds more than once,
/// which nir_opt_cse shares on the V3D (vir.c:2099), are each steps of
/// their own here, so MatrixInverse of a mat4 is past the 256 steps
/// and refused.
///
/// glslc_matrix_inverse, of 450 words, and glslc_determinant4, of 349,
/// answer for eight colours within 10^-5 what the matrices answer by
/// other means: closed forms, cross products, and elimination in f64.
/// They are 180 and 160 steps. glslc_inverse4 is refused. The V3D's
/// tests are 350, four new. Of 13 mutations, all 13 fail them.
///
/// On the CM5 FacetBoth 1.65's "shipped matrix inverse" and "shipped
/// determinant of a mat4" are each 8 of 230400 pixels apart, the 8 at
/// the triangles' edge. With the cores' function made wrong on purpose
/// each is 46,565 apart. The other 292 cases are each as they were at
/// 1.200, and FacetProbe passes its 890 checks.
/// 202: **SPIR-V's OpBitCount, OpBitReverse, OpBitFieldInsert,
/// OpBitFieldSExtract and OpBitFieldUExtract (docs/facet-vulkan10.md
/// item 59).** NIR's bit_count (vtn_alu.c:1074-1080), bitfield_reverse
/// (:330), bitfield_insert, ibitfield_extract and ubitfield_extract
/// (:327-329), which v3dv has lowered (v3dv_pipeline.c:172-175) for a
/// device of no BFE, BFM or BFI: the count in parallel and the five
/// swaps of nir_lower_alu (nir_lower_alu.c:49-112), and the shifts,
/// masks and guards of nir_opt_algebraic (nir_opt_algebraic.py:
/// 2932-2946, 2963-2970). Offset and Count are one integer, repeated in
/// each float of Base; a constant one's guards are folded, as
/// nir_opt_constant_folding and the bcsel rules (:1933-1934) fold them.
/// The docs' 1.201 section said this compiler has no CSE; it has had
/// nir_opt_cse (`Order.cse`) since 1.157, which shares what is built
/// twice once it is built, the 256 steps counted as steps are made.
///
/// glslc_bits, of 460 words and 182 steps, answers for 35 colours within
/// 10^-6 what GLSL's definitions answer, fields of 0 to 32 bits among
/// them; the bit operations of constants fold, and a constant Count
/// leaves no guard. The V3D's tests are 353, three new. Of 16
/// mutations, all 16 fail them.
///
/// On the CM5 FacetBoth 1.66's "shipped bit operations" is 42 of 230400
/// pixels apart, each listed: the 8 at the triangles' edge, and 34 on a
/// step of q, where each GPU pixel is exactly the shader's answer for a q
/// one step away. With the cores' function made wrong on purpose it is
/// 46,565 apart. The other 294 cases are each as they were at 1.201, and
/// FacetProbe passes its 890 checks.
/// 203: **SPIR-V's Workgroup memory and OpControlBarrier, on the V3D
/// (docs/facet-vulkan10.md item 60).** NIR's load_shared, store_shared
/// and shared_atomic, through the TMU from cs_shared_offset
/// (nir_to_vir.c:587-588, :4967-4992), the variables laid out by v3dv's
/// shared_type_info (v3dv_pipeline.c:3273-3291; glsl_types.c:2795-2885)
/// in the module's order, one nothing names taking no place
/// (nir_remove_dead_variables, nir_to_vir.c:2253-2257); and a control
/// barrier, vtn_emit_scoped_control_barrier's (spirv_to_nir.c:2813-2845),
/// the TMU flushed, BARRIERID into SYNCB and a thread switch
/// (emit_compute_barrier, nir_to_vir.c:3563-3577, :3857-3870). The
/// stream's new `shared_offset` is the dispatch's shared memory, its
/// size times its workgroups (v3dv_cmd_buffer.c:4435-4437), carved from
/// the frame's chunks at 4096; a program with a barrier keeps its
/// supergroup to half the QPUs' threads (v3d_util.c:56-67). A workgroup
/// has facet's 16 KiB.
///
/// glslc_compute_shared, of 420 words, lays out 140 bytes, a vec3[4] at
/// 80 16 apart; glslc_shared_layout, of 468, 244, a struct's members at
/// 0, 16 and 32, a mat3's columns at 192, 208 and 224; and
/// glslc_shared_matrices, of 288, two mat2x3s in 64. The V3D's tests are
/// 359, six new. Of 34 mutations, 33 fail them; the other changes what a
/// kept selection's phi may coalesce with, which no compute program
/// reaches while kept selections are a fragment program's.
///
/// On the CM5 FacetBoth 1.67's "shipped compute: shared memory and
/// barriers", three groups of three invocations handing their corners
/// through shared memory across a barrier and counting them with
/// atomicAdd between two, is 0 of 230400 pixels apart. With the cores'
/// function made wrong on purpose it is 62,940 apart. The other 295
/// cases are each as they were at 1.202, and FacetProbe passes its 890
/// checks.
///
/// 204: **The system values that differ from lane to lane (docs/
/// facet-vulkan10.md item 60).** A fix. No system value counted as
/// differing, so a buffer read at an offset made from one went through
/// unifa, one word for all the lanes, where v3d reads it through the TMU
/// (ntq_emit_load_unifa, nir_to_vir.c:3315-3317). `lanes()` now has
/// nir_divergence_analysis's answers under v3dv's options
/// (v3dv_pipeline.c:217-218): a vertex's id and its instance's differ
/// (nir_divergence_analysis.c:974-975, :572-573), and so do the CS
/// payload's two words, which the local index and id are made of
/// (:977-979) and the workgroup id, of
/// nir_divergence_multiple_workgroup_per_compute_subgroup (:611-615);
/// the first vertex, the base instance and the dispatch's count and base
/// of workgroups do not (:240-250, :342). It was wrong since 1.192 for a
/// vertex program reading a buffer at VertexIndex or InstanceIndex, and
/// since 1.194 for a compute program reading a uniform or readonly
/// buffer at an id.
///
/// glslc_compute_readonly, of 333 words, reads three times through the
/// TMU and once, at the count of workgroups, through unifa;
/// glslc_vertex_tints, of 266, reads twice through the TMU. The V3D's
/// tests are 361, two new. Of 9 mutations, all 9 fail them.
///
/// On the CM5 FacetBoth 1.68's "shipped compute: reads a buffer at each
/// invocation's id", three groups of three invocations each reading its
/// corner from a readonly buffer at its global id, is 63,548 of 230400
/// pixels apart with 1.203 and 0 apart with 1.204. The other 296 cases
/// are each as they were at 1.203, and FacetProbe passes its 890 checks.
///
/// 205: **Kept selections in vertex and compute programs (docs/
/// facet-vulkan10.md item 60).** Since 1.171 only a fragment program kept
/// a selection a branch, and `keepSelection` answered another stage's
/// with Error.Branches, a rule of this port's: ntq_emit_if and the passes
/// before it have nothing of the stage's (nir_to_vir.c:4355-4573), and
/// 1.204 has the ids that tell a branch under the execute mask from a
/// uniform one. A store in an arm, to a storage buffer or to shared
/// memory, a buffer read in one, and arms DontFlatten or the limit keeps
/// are branches in any stage now: ntq_emit_nonuniform_if's execute mask
/// (:4455-4561), or ntq_emit_uniform_if's msfign P jump (:4396-4400).
///
/// What a vertex program needed besides. `flattenEmptied` does in v3d's
/// loop what nir_opt_dead_cf and nir_opt_peephole_select do with an if
/// nir_opt_dce has emptied (nir_to_vir.c:2263-2279): one with no phi is
/// dead (node_is_dead, nir_opt_dead_cf.c:171-271, :293-296), one whose
/// phis are read is under any limit, DontFlatten's 0 among them, and
/// flattened (nir_opt_peephole_select.c:336-341, :548-553, :577-603). It
/// is the coordinate program's arm that only made a varying.
/// `liveFloats` counted only an output or a discard as live, so a vertex
/// id only a condition read was never loaded; a begin_if is live now, and
/// a phi reads only the float it chooses of each way. An attribute's
/// LDVPMV_IN goes through `storeDef`, as ntq_emit_load_input's does
/// (nir_to_vir.c:2980-2982), for a phi's way coalesced into its register.
///
/// Six references, glslc_compute_branch, glslc_compute_uniform_branch,
/// glslc_compute_shared_branch, glslc_vertex_branch, glslc_vertex_kept
/// and glslc_vertex_kept_phi. The V3D's tests are 367, six new. Of 9
/// mutations, all 9 fail them.
///
/// On the CM5 FacetBoth 1.69's "shipped compute: kept branches, under
/// the mask and uniform", three groups of three invocations storing their
/// corners through three kept selections, is 0 of 230400 pixels apart,
/// and "shipped vertex branches", two DontFlatten branches on the
/// vertex's number, is 12 apart, the triangles' edges. With the cores'
/// functions made wrong on purpose they are 53,998 and 71,907 apart. The
/// other 297 cases are each as they were at 1.204, and FacetProbe passes
/// its 890 checks.
///
/// 206: **Outputs as variables of the function's own (docs/
/// facet-vulkan10.md item 60).** Each output was the one value stored into
/// it, once for a vertex program's, and a store into one in an arm refused
/// the program. v3dv runs nir_lower_io_vars_to_temporaries on the outputs
/// (v3dv_pipeline.c:399-400): each is a variable of the function's own,
/// which a copy at its end stores into the output
/// (emit_output_copies_impl, nir_lower_io_vars_to_temporaries.c:133-144).
/// So now: a varying, the colour, and gl_PerVertex's gl_Position and
/// gl_PointSize, which nir_split_per_member_structs makes variables of
/// their own (vk_nir.c:321-325), are variables; stored in an arm, stored
/// twice, stored a float at a time through a chain, and loaded, as
/// glslang writes them without optimization. `copyOutputs` stores what
/// they hold where the walk ends: a float stored nowhere is an undef whose
/// store nir_opt_undef takes out (opt_undef_store, nir_opt_undef.c:
/// 143-179), and an output stored whole is the value stored
/// (nir_lower_vars_to_ssa.c:723-733).
///
/// A fix to 1.193: nir_move_output_stores_to_end stores in the order of
/// the slots (nir_move_output_stores_to_end.c:86-93), so a point size's
/// store is before the varyings', VARYING_SLOT_PSIZ being before
/// VARYING_SLOT_VAR0 (shader_enums.h:350, :381), and the varyings are in
/// the order of their locations; 1.193 kept the OpStores' order. The rows
/// were right either way.
///
/// Eight references: glslc_outputs_arms_frag, glslc_outputs_kept_frag,
/// glslc_outputs_arms_vert, glslc_outputs_part_vert,
/// glslc_outputs_kept_vert, glslc_outputs_unstored_vert,
/// glslc_shipped_outputs and glslc_shipped_vertex_outputs, each without
/// -O. The V3D's tests are 377, ten new and three changed. Of 12
/// mutations, all 12 fail them.
///
/// On the CM5 FacetBoth 1.70's "shipped outputs in arms", a fragment
/// shader's colour stored in both arms and again after the merge, is 8 of
/// 230400 pixels apart, at the selection's edge, and "shipped vertex
/// outputs in arms", a vertex shader's place and colour stored again in a
/// flattened arm and the place's x in a kept one, is 6 apart, the
/// triangles' edges. With the cores' functions made wrong on purpose they
/// are 12,423 and 37,922 apart. The other 299 cases are each as they were
/// at 1.205, and FacetProbe passes its 890 checks.
///
/// 207: **Selections kept in the arms of selections kept (docs/
/// facet-vulkan10.md item 60).** A selection kept a branch had to be at
/// the top level; one in an arm was refused. ntq_emit_cf_list emits a
/// nir_if wherever it is (nir_to_vir.c:4809-4818), ntq_emit_if takes the
/// uniform form only outside non-uniform control flow (:4562-4573), and
/// ntq_emit_nonuniform_if folds an inner condition into the execute it
/// finds with NORNZ or ANDZ (:4482-4492). nir_opt_peephole_select
/// flattens no arm that holds control flow (nir_opt_peephole_select.c:
/// 538-541), so a selection that holds a kept one is kept. A selection's
/// arms are regions in the region it is in (`Work.region_parent`), which
/// `dominates` follows out as nir_opt_cse's dominance (nir_opt_cse.c:76);
/// a selection flattened gives its regions back. The back end keeps a
/// stack of branches, and fromSsa is nir_from_ssa's coalescing whole:
/// each way's end in block order (nir_from_ssa.c:404-443), whole webs
/// merged (:198-223), every pair of nodes tested (:232-304), with
/// nir_def_is_live_at's liveness (nir_liveness.c:272-291).
///
/// Two fixes to wrong code 1.206 shipped. A scalar each float of a vector
/// operation reads is live where its first float is made, as
/// nir_lower_alu_width makes them one at a time (nir_lower_alu_width.c:
/// 407-432; nir_liveness.c:247-256): a float made before an arm and
/// scaled by in it shared the product's first float's register, which
/// the rest then read written over. And a comparison that reads a float
/// in a web is not emitted again for a bcsel or a branch, the bool tested
/// instead (ntq_get_alu_parent, nir_to_vir.c:1248-1255): three bcsels in
/// a kept arm compared a float the first had written under the mask.
///
/// Ten references: glslc_nested_kept, glslc_nested_kept_o0,
/// glslc_nested_else, glslc_nested_uniform, glslc_nested_store,
/// glslc_nested_vertex, glslc_nested_only, glslc_nested_taken,
/// glslc_nested_collapse and glslc_flat_many. The V3D's tests are 390,
/// thirteen new and two changed. Of 32 mutations, 30 fail them; the two
/// left change nothing.
///
/// On the CM5 FacetBoth 1.71's "shipped nested kept branches", a kept
/// selection in a kept arm whose arm scales by a float made before both,
/// and "shipped bcsels in a kept arm", three bcsels on a float the red's
/// phi brings, are each 8 of 230400 pixels apart, the edge pixels where
/// the plain cases differ. With readAgain and readsWeb taken out of the
/// back end each is 19,349 apart, the pixels where both comparisons
/// hold. The other 301 cases are each as they were at 1.206, and
/// FacetProbe passes its 890 checks.
///
/// 208: **nir_opt_collapse_if of a kept selection (docs/
/// facet-vulkan10.md item 60).** An inner selection kept a branch, all of
/// the outer's true arm but for the block before it, neither with a false
/// arm, was refused. peephole_select_block tries nir_opt_collapse_if
/// first (nir_opt_peephole_select.c:531-533), which moves the inner arm
/// whole: it wants the block before it all of instructions that may be
/// flattened (block_check_for_allowed_instrs, :464-469) and the outer
/// merge's phis trivial (:445-462, :474-486), makes the iand of the two
/// conditions (:492-496) and moves the inner selection before the outer
/// one (:498-502). The inner selection's phis and its branch are put on
/// the iand, which the back end tests with a PUSHZ (nir_to_vir.c:
/// 1277-1281); the outer one is kept no more, and is flattened.
/// `Selection.kept_first` keeps both where the outer was kept for the
/// block before the inner one, and the kept arm's regions stay its own,
/// so a float made in it dominates none made past the merge.
///
/// Two references: glslc_collapse_apart, a sample before the inner
/// selection that keeps both, and glslc_collapse_sampled, one branch on
/// the iand and the block's float a bcsel on the outer condition.
/// glslc_nested_collapse and DeepCostly compile, where they were refused.
/// The V3D's tests are 391, one new and two changed. Of 12 mutations, 10
/// fail them; the two left change nothing.
///
/// On the CM5 FacetBoth 1.72's "shipped collapsed kept branch", a kept
/// selection all of another's true arm but for a block that halves the
/// alpha, is 8 of 230400 pixels apart, the edge pixels where the plain
/// cases differ. With the iand made an ior it is 22,767 apart. The other
/// 304 cases are each as they were at 1.207, and FacetProbe passes its
/// 890 checks.
///
/// 209: **A sample of an image of four fetched through the TMU (docs/
/// facet-vulkan10.md item 61's V7).** An image of four samples was not
/// sampled on the V3D, whose sampled colour and depth masks said one.
/// spirv_to_nir makes an OpImageFetch of a multisampled image with its
/// Sample a txf_ms (spirv_to_nir.c:3072-3076, 3475-3481), and v3d lowers
/// it to a txf of the texel at the sample's place in the pixel's quad: x
/// twice and the sample's bit 0, y twice and its bit 1, an array's layer
/// as it is (v3d_nir_lower_txf_ms.c:35-62). That runs after nir_lower_tex
/// (vir.c:1987, :2004), so the txf is given no level (nir_lower_tex.c:
/// 1849-1858), and it is started at TMUSF with no TMUB (v3d_tex.c:
/// 137-153, 375-377). The texture state gives the TMU the image's twice
/// the width and the height (v3dvx_image.c:48, :95-96). A Lod or a
/// ConstOffset on such a fetch, and a sample of such an image, are
/// refused, as vtn asserts against them (spirv_to_nir.c:3433-3434, :3034,
/// :3054).
///
/// The V3D's sampled colour and depth masks hold the 4 bit, as v3dv's
/// do (v3dv_device.c:1026-1027, 1179-1189), which closes two of its
/// eight rows. An image of four that is sampled and a colour attachment
/// stays refused there, as one of one is until item 48, and an input
/// attachment of four until item 56.
///
/// Three references: glslc_fetch_sample, glslc_fetch_samples and
/// glslc_fetch_sample_layers. The V3D's tests are 394, three new. Of 16
/// mutations, all 16 fail them, one since a Lod beside the Sample was
/// added to them.
///
/// On the CM5 FacetBoth 1.73's "shipped fetch of four samples", the far
/// and the near triangle drawn into samples 0 and 2 and the glass into 1
/// and 2, copied into an image of four that is sampled, and a sample
/// fetched a band at a time, is 4 of 230400 pixels apart, 217 at worst.
/// With the ushr taken out of the sample's place, so that samples 1 and
/// 2 are read as 3 and 0, it is 5,018 apart, where the glass is. The
/// other 306 cases are each as they were at 1.208, and FacetProbe passes
/// its 891 checks, one new: the largest sampled image of four made on the
/// V3D, whose format query says four for it now.
///
/// 210: **An image drawn into and sampled on the V3D (docs/
/// facet-vulkan10.md item 48's V3D half).** On the V3D an image both
/// COLOR_ATTACHMENT and SAMPLED was refused, by CreateImage and the
/// format query alike, as was a colour attachment of more than one
/// level. v3dv keeps every optimal image in UIF whatever its usage
/// (v3dv_image.c:481-483), and its frame stores a colour into the slice
/// of the level and the layer its view names, in that slice's own
/// tiling: the Memory Format is the slice's, and Height in UB its padded
/// height in UIF blocks where it is UIF
/// (`cmd_buffer_render_pass_emit_store` and `_load`,
/// v3dvx_cmd_buffer.c:364-406, 168-204). A resolve goes into its image's
/// slice the same way (:398-411). On V3D 7.1 a clear needs no padding
/// for it: the UIF padding goes into CLEAR_COLORS_PART3, which only V3D
/// 4.2 emits (:1110-1148).
///
/// Such an image, and a colour attachment of levels, lies as the V3D's
/// textures do, each layer one of its own (`_image.deviceLaid`), and the
/// frame stores into the level its view names, in the level's tiling,
/// where the TMU reads it (`_play.colorPlace`); a resolve attachment
/// sampled as well is resolved into the same way, in the tiles or on the
/// CPU after the pass. One of four samples, drawn into and sampled, is
/// kept in quads as one drawn into alone is. A clear of such an image
/// fills the level where the device keeps it (`_transfer.spanOf`), which
/// before cleared rows that are not there: the new host test found it.
/// The format query answers the whole chain of levels for a colour
/// attachment there, and both sample counts for one sampled as well,
/// which item 49 named. An image sampled and an input attachment at once
/// stays refused on the V3D, which reads no input attachment (item 56).
///
/// The host tests are 3496, one new and two changed, over the V3D's
/// layout ops: where a copy, a clear, a read back and a resolve put the
/// texels of each level of each layer. Of 9 mutations of the library, all
/// 9 fail them.
///
/// On the CM5 FacetBoth 1.74 has seven new cases, each an image drawn or
/// resolved into and then sampled, with nothing copied between. "drawn
/// into and sampled" and its r8g8b8a8 twin are 6 of 230400 pixels apart,
/// 214 at worst; the r5g6b5 one is 6 apart, within a slack of 9, as the
/// cores dither a 565 write and the V3D does not, and Vulkan lets either
/// round to one of the two nearest values (83,154 apart with none).
/// "drawn into level 1 and sampled" is 18 apart, 186 at worst; "four
/// samples drawn into and fetched" 4 apart, 217 at worst, as the case
/// that fetches from a copy is. The resolve into an image sampled is 31
/// apart, in the tiles, and 24 over a part, on the CPU, 55 at worst, as
/// the resolves into an image not sampled are 54 and 45. With the frame's
/// Height in UB one UIF block short, all seven fail: 27,107 to 51,430
/// apart. The other 307 cases are each as they were at 1.209, and
/// FacetProbe 1.48 passes its 891 checks: the attachment sampled too is
/// made now, as the query says.
///
/// 211: **A window's late picture on a board that streams its buffer.**
/// A picture that follows the last by more than a frame is copied at
/// once (revision 9) on a board that counts its frames. It is whole
/// there only where the board keeps a copy from crossing what its
/// display reads, which the `fb` boards do. A board whose display reads
/// the screen's buffer as it lies (`RTGBF_STREAMING`: the RGB panel's
/// stream, the DSI boards) has no such lock, so there every picture
/// waits for its frame (`surface/window.zig` `streams`), and the window
/// shows whole pictures as CreateWindowSurface says. The DSI boards
/// count their frames from rtg-dsi 1.7, which is what would have taken
/// the late way there. Read from the code: not yet on a board.
///
/// 212: **A window surface's rows by rtg.library's word.** How many bytes
/// a row of the screen's pixels takes is asked of rtg.library
/// (`RtgRowBytes`) when the surface's pictures are made.
///
/// 213: the V3D's driver finds the VideoCore firmware's mailbox as the
/// board's firmware part (CHIP_RPI_FIRMWARE), not as its RTC's address;
/// nothing it draws changes.
///
/// 214: **gl_FragCoord in the V3D's fragment programs (docs/
/// facet-vulkan10.md item 56, step 1).** The V3D's compiler took no
/// built-in in a fragment program, so a Vulkan fragment shader that reads
/// where its pixel is was refused there, and so is every subpassLoad,
/// which Mesa makes a fetch at the pixel's place (item 56's step 2).
/// vtn makes FragCoord SYSTEM_VALUE_FRAG_COORD (vtn_variables.c:997-1000)
/// and v3dv makes that the input of VARYING_SLOT_POS
/// (nir_lower_sysvals_to_varyings's frag_coord, v3dv_pipeline.c:367-373),
/// which nir_lower_io_to_scalar loads a float at a time (vir.c:1339).
/// Being the lowest location it is the first input (lower_fs_io,
/// v3dv_pipeline.c:1036; nir_to_vir.c:2505-2506), and
/// emit_fragcoord_input reads it at the program's start: x and y the add
/// side's FXCD and FYCD, z the payload's rf2, and w the reciprocal of the
/// payload's W (nir_to_vir.c:1017-1023), which reads no varying. What the
/// program does not read is dead code. A program that reads z writes Z,
/// as the V3D 4.2 spec wants of one that reads it (c->reads_z,
/// nir_to_vir.c:2091-2099, :2991-2995): the rasterizer's, as a program
/// that drops pixels writes it, with early Z left on. One that reads w
/// reads W for something other than a varying, which the shader record
/// is told (vir_check_payload_w, :5117-5131). FragCoord differs from lane
/// to lane, as a fragment program's load_input does
/// (nir_divergence_analysis.c:472-480), so a uniform buffer read at an
/// index made of it goes through the TMU. Another built-in on a fragment
/// program's input, FragDepth or VertexIndex, is refused.
///
/// Three references: glslc_frag_coord (x and y through a multiply, and
/// z), glslc_frag_coord_w and glslc_frag_coord_ubo. The V3D's tests are
/// 398, four new. Put back, the Z write for a program that reads z, and
/// FragCoord as divergent, each fail one of them. Read from the code and
/// the host's tests: not yet on a board, the CM5 being off; FacetBoth's
/// case for it comes with item 56's.
///
/// 215: **subpassLoad in the V3D's fragment programs (docs/
/// facet-vulkan10.md item 56, step 2).** The SDK's SPIR-V knows
/// SubpassData, OpImageRead, the InputAttachment capability and the
/// InputAttachmentIndex decoration, and `look` takes Sampled 2 for a
/// SubpassData image and nothing else. The V3D's profile takes them. An
/// input attachment's image is a UniformConstant variable the compiler
/// records as a sampler of its own kind, and its read is what
/// try_lower_input_load makes of it (nir_lower_input_attachments.c:
/// 57-156): a txf of the attachment at a place and a layer, plus the
/// read's own two words, at level 0. v3dv asks for the place as an
/// intrinsic and makes it FragCoord's x and y, f2i32, and the layer the
/// flat int input of VARYING_SLOT_LAYER (try_lower_intrinsic,
/// v3dv_pipeline.c:263-286), which is what is done here. The layer sorts
/// after VARYING_SLOT_POS and before every generic varying, so it is the
/// program's first ldvary, flat (emit_flat_varying), and the shader
/// record counts it. The vertex program is keyed by it as v3dv keys
/// used_outputs from the fragment program's input slots, and writes 0
/// there, writing no gl_Layer (v3d_nir_emit_ff_vpm_outputs): its
/// varyings move one row on. A vertex function run on the CPU lays no
/// layer, so the cores draw such a pipeline. The fetch is the TMU's as a
/// texelFetch's: T, I and B, then S at TMUSF, and P0 alone. As every TMU
/// read here, its texels come back as 16-bit floats where v3dv asks for
/// 32 for a variable not RelaxedPrecision (lower_tex_src,
/// v3dv_pipeline.c:776-787). SubpassDataMS, an arrayed one and an image
/// operand on the read are refused: the txf_ms's level goes to TMUB
/// before its coordinate once v3d_nir_lower_txf_ms has run, an order
/// emitTex does not have. The read's constant (0, 0) is a constant of
/// each word, so (('iadd', a, 0), a) folds it as NIR does.
///
/// Nothing reaches it yet: the V3D still refuses an input attachment's
/// descriptor and a subpass that reads one (step 3). Two references,
/// glslc_subpass and glslc_subpass_varying. The V3D's tests are 402,
/// four new. Put back, the layer's slot in the vertex program fails one
/// of them and its flat flag two. Read from the code and the host's
/// tests: not yet on a board, the CM5 being off.
///
/// 216: **Input attachments on the V3D (docs/facet-vulkan10.md item 56,
/// step 3).** `can.input_attachments` is true there, and the two limits of
/// input attachments are v3dv's 4 (MAX_INPUT_ATTACHMENTS, v3dv_limits.h:52;
/// v3dv_device.c:1092, 1107). On a device of a layout of its own an image
/// made IMAGE_USAGE_INPUT_ATTACHMENT lies as a sampled one does
/// (`_image.deviceLaid`): v3dv reads an input attachment as a texture (its
/// texture map, v3dv_pipeline.c:601-606) and keeps every optimal image in
/// its own tiling (v3dv_image.c:481-483). So it is of a format the TMU
/// reads, and optimal, as v3dv's SAMPLED_IMAGE asks (v3dv_formats.c:
/// 163-172). One of four samples lies in quads, as one sampled does, and
/// the format query answers 1 and 4 for it: a colour attachment's counts
/// have to hold framebufferColorSampleCounts, and Vulkan 1.0 has no
/// feature to refuse an input attachment of four under. A pipeline that
/// reads one through SubpassDataMS stays refused (1.215). An image sampled
/// and read back at once, which the query refused rather than answer the
/// 1 bit alone, is made too, with both counts.
///
/// An input attachment's descriptor holds the view's texture, as a sampled
/// image's does, and the draw gives the TMU a sampler state of its own,
/// the nearest texel, held to the edges, as v3dv binds a default one to a
/// txf, which has none (v3dv_pipeline.c:833-841, 1877-1891). The pass
/// needed nothing: a subpass of attachments of its own was already a frame
/// of its own, which stores its colour where the later subpass reads it.
/// A subpass that reads an attachment it draws into is
/// `error_feature_not_present` on a device without the new
/// `can.tile_inputs`, which the V3D has not and the cores have: v3dv reads
/// such an attachment out of the tile buffer (subpass_setup_tlb_input_
/// attachments, v3dv_pass.c:95-130; lower_tlb_input_attachment_instr,
/// v3dv_pipeline.c:301-356), a read the compiler does not have.
///
/// One host test is new, on a device of the V3D's layout, and two say
/// more: the query's counts for an input attachment, and the image of
/// four made. Taken out, the input attachment in `deviceLaid`, the view's
/// texture in the descriptor, the tile check and the refusal of a linear
/// image each fail the new test; put back, the refusal of an input
/// attachment of four fails the two that say more. FacetBoth 1.75's
/// "shipped input attachment" draws it for the board. Read from the code
/// and the host's tests: not yet on a board, the CM5 being off.
///
/// 217: **Storage images on the V3D, through the cores
/// (docs/facet-vulkan10.md item 57, step 1).** `can.storage_images` is true
/// there, so a set layout with a storage image is made.
/// maxPerStageDescriptorStorageImages is v3dv's MAX_STORAGE_IMAGES, 4
/// (v3dv_limits.h:51; v3dv_device.c:1091). maxDescriptorSetStorageImages
/// is Vulkan's 24, where v3dv says its four stages' 4 apiece
/// (v3dv_device.c:1105-1106), 16, under what Vulkan 1.0 asks.
/// storageImageSampleCounts is 1 (v3dv_device.c:1188), where it said 0.
///
/// What the cores read and write of such a device's texture is where the
/// device keeps it. `texture.Texture` has a `place`, which every read and
/// write of a texel one at a time asks first. A view of an image laid out
/// as the device's textures are points it at the driver's `texture_offset`
/// (`_image.deviceTexels`), the op a copy has reached the V3D's tiles
/// through since 1.141, as Mesa's v3d driver moves a mapped texture
/// through v3d_tiling.c's places. Its format is the image's bytes as they
/// lie (`_image.lyingFormat`). So a compute function or a vertex function
/// run on the cores beside the V3D reads a texture where its TMU reads it,
/// and writes a storage image where its TMU will. Until now such a view's
/// texture was the library's own blocks over the device's tiles: it read
/// the wrong texels, and past the image where those blocks are larger.
/// After a dispatch whose function ran on the cores, the V3D sends what it
/// wrote through a storage image out of the CPU's caches, as after a copy
/// (`_play.onCores`). No QPU program reads or writes a storage image yet
/// (steps 2 and 3): `spirv.look` refuses its type, so a compute shader
/// that uses one runs its function on the cores.
///
/// One host test is new, on a device of the V3D's layout: a compute
/// function reads a level of a layer of a texture and writes it into the
/// same of a storage image, and what a copy put into the one a copy reads
/// back out of the other, byte for byte. One changed, the V3D's sample
/// counts. Taken out, the place in `placeOf`, the view's place, its format
/// as it lies, the view's level and layer, and where its texture starts
/// each fail the new test. The caches are the board's to see: FacetBoth
/// 1.76's "stored by a function" draws such a texture. Read from the code
/// and the host's tests: not yet on a board, the CM5 being off.
///
/// 218: **imageLoad and imageStore in the V3D's compute programs
/// (docs/facet-vulkan10.md item 57, step 2).** A compute shader that reads
/// or writes an R8G8B8A8 storage image runs on the QPUs, whose TMU reads
/// and writes each texel where the texture lies.
///
/// `spirv.look` takes a storage image of a format the profile names
/// (`Profile.storage_formats`), and OpImageRead and OpImageWrite of one.
/// The V3D's profile names Rgba8 alone, which v3dv's table keeps as RGBA8
/// of 16-bit returns (v3dvx_formats.c:131). The walk makes an OpImageRead
/// an `image_load` of two words, each two halves made floats, as
/// v3d_nir_lower_image_load does (v3d_nir_lower_image_load_store.c:
/// 397-420). It makes an OpImageWrite an `image_store` of its texel packed
/// as v3d71_nir_lower_image_store packs an Rgba8 one (:354-394): VFPACK,
/// VFTOUNORM8 and V8PACK. `to_vir.emitImageLoadStore` is
/// v3d_vir_emit_image_load_store (v3d_tex.c:564-655): P0 of the unit and
/// the words back, y at TMUT, the layer at TMUI or the slice at TMUR, the
/// data at TMUD, and x last at TMUSF, under the execute mask where the
/// lanes differ. A store waits at a TMUWT and marks the job
/// tmu_dirty_rcl. A compute pipeline whose units are all storage images
/// keeps them, and a dispatch writes each one's texture state, the one a
/// draw samples the view through, as v3dv writes it
/// (v3dv_descriptor_set.c:1146-1159), with the words back in P0's low
/// bits (`_play.storageBy`). Where one is not bound where the V3D keeps
/// it, the function runs on the cores. A fragment program's image is
/// step 3: it is refused, and the cores draw.
///
/// Four host tests are new: two programs from glslc compile to Mesa's
/// code instruction for instruction (a store of a texel made of the place,
/// and a copy from one image into another, red and blue swapped); the
/// packings fold as nir_opcodes.py has them; and a fragment program's
/// store, an image of four samples, an Rgba32f one and an image operand
/// are refused. Seven mutations each fail one. The dispatch is the
/// board's to see: FacetBoth 1.77's "shipped stored" writes "stored"'s
/// texels by glslc's imageStore and samples them. Read from the code and
/// the host's tests: not yet on a board, the CM5 being off.
/// 219: **imageLoad, imageStore and imageSize in the V3D's fragment
/// programs (docs/facet-vulkan10.md item 57, step 3).** A fragment shader
/// that reads or writes an R8G8B8A8 storage image is drawn by the QPUs,
/// and a compute or fragment shader may ask a storage image's size.
///
/// The walk takes a fragment program's OpImageRead and OpImageWrite as a
/// compute program's (`compile.takesStorage`); a vertex program's stays
/// refused, as vertexPipelineStoresAndAtomics is false on every device. A
/// store is written under the TMU's per-pixel mask, so a helper pixel
/// writes nothing (p1_unpacked_default, v3d_tex.c:64-66). A load leaves
/// the helper pixels out where nothing derived from it wants them, as
/// nir_opt_load_skip_helpers marks an image_load through v3d's
/// intrinsic_try_skip_helpers (vir.c:1937-1951): `lanes` marks it as it
/// marks a sample. One that keeps them writes P1 with the mask off, the
/// constant 0 (v3d_tex.c:576-579, :645-646). OpImageQuerySize is an
/// `image_size` step, ntq_emit_image_size's IMAGE_WIDTH, IMAGE_HEIGHT and
/// IMAGE_DEPTH or IMAGE_ARRAY_SIZE (nir_to_vir.c:2653-2679), which the
/// stream answers as a texture's sizes. A program that loads a storage
/// image or an input attachment has info.num_images not 0, so the early
/// test is not promoted and the program writes the rasterizer's Z
/// (nir_to_vir.c:2073-2137; `Work.uses_images`). That changes 1.215's
/// subpassLoad program too: nir_shader_gather_info counts the input
/// attachment's image variable (nir_gather_info.c:1086-1099) before v3dv
/// lowers it (v3dv_pipeline.c:1875), where 1.215 promoted the test. A
/// constant texel stored folds to one word, each channel a constant of its
/// own. A draw binds its storage images as a dispatch does
/// (`_play.sampledBy`, `storageBy`), kept to be dropped from the CPU's
/// caches after the frame.
///
/// Four host tests are new and two changed. A fragment program's store,
/// a load that keeps the helper pixels and one that skips them, and
/// imageSize of a 2D array and a 3D image compile to Mesa's code
/// instruction for instruction or in their uniforms; a vertex program's
/// store, where the refusal test had the fragment program's, and a size
/// of the wrong width are refused; the subpassLoad program writes Z. The
/// draw's binding has no host test. Eight mutations each fail one, the
/// one that lets a vertex program's store through by an abort in
/// `to_qpu`, the vertex path not being looked at yet. The draw is the
/// board's to see: FacetBoth 1.78's "shipped drawn stored" writes
/// "stored"'s texels from a fragment program, then samples them. Read
/// from the code and the host's tests: not yet on a board, the CM5 being
/// off.
/// 220: **A float format is a storage format only where its floats are
/// kept, and item 57 on the CM5.** R16G16B16A16_SFLOAT,
/// R32G32B32A32_SFLOAT, B10G11R11_UFLOAT_PACK32, E5B9G9R9_UFLOAT_PACK32
/// and R32_SFLOAT say STORAGE_IMAGE where the device keeps floats
/// (`Capabilities.kept_floats`; `_format.describe`'s `float_storage`). The
/// V3D keeps none and unpacks a float texture into 8 bits a channel, so
/// from 1.217, when it took storage images, a storage image of floats
/// there held 1.5 as 1, which FacetProbe found on the board. v3dv keeps
/// each in its own format (v3dvx_formats.c:136, :142, :181, :201) and
/// writes it through (v3dv_formats.c:188-202); keeping them is the V3D's
/// gap now, of the 16 storage formats item 37 counts. CreateImage and the
/// query still make such an image with SAMPLED beside STORAGE, unpacked, as
/// they make a compressed one: item 94.
///
/// On the CM5, with exec 1.46, steps 1 to 3 of item 57 ran for the first
/// time. FacetBoth 1.79's "stored by a function", "shipped stored" and
/// "shipped drawn stored" are each 0 of 230400 pixels apart, and "shipped
/// input attachment" (1.216) is 11 apart, the edge every case of that
/// geometry has. Of its 316 cases three are over one in a thousand, each
/// as it was recorded: textureLod at the nearest level (270), the bias
/// (3660, at most 5 a channel) and textureGrad at the nearest (429).
/// FacetBoth 1.75 to 1.78 had run nowhere: a side's table of 40 memory
/// blocks filled at `upInput`, which said "not enough memory"; 1.79 has 64
/// and says so when they are full. FacetProbe 1.49 is 923 of 923: three of
/// 1.48's checks ran on the V3D for the first time and expected the
/// cores' answers - every float format a storage one, a subpass that
/// reads what it draws made (refused there since 1.216, item 56), and an
/// input attachment in rows made (the V3D keeps one in its texture
/// layout, as v3dv_formats.c:512-516 has it).
///
/// One host test grew: a device that unpacks floats says no
/// STORAGE_IMAGE of the five, and one that keeps them says it of each.
/// 221: **CreateImage and the format query hold an image's usage to its
/// format's features (docs/facet-vulkan10.md item 94).** SAMPLED wants
/// SAMPLED_IMAGE, STORAGE wants STORAGE_IMAGE, COLOR_ATTACHMENT its
/// feature, and INPUT_ATTACHMENT that or DEPTH_STENCIL_ATTACHMENT, in the
/// image's tiling, as both Mesa drivers hold them
/// (`lvp_get_image_format_properties`, lvp_formats.c:394-435;
/// `get_image_format_properties`, v3dv_formats.c:512-551): `_image.shapeFor`
/// asks `viewable` of the image's own format before it lays the image out.
/// A storage image of a BC, ETC2, EAC, B4G4R4A4 or A1R5G5B5 format, which
/// was made unpacked into 8888 where SAMPLED came beside STORAGE, is
/// refused on either device, and of a float format on the V3D, where 1.220
/// took STORAGE_IMAGE off them. An input attachment of a float or BC
/// format, which the cores kept in rows or in its blocks, is refused.
/// DEPTH_STENCIL_ATTACHMENT is not held yet: it would refuse the V3D's
/// D16_UNORM_S8_UINT, its one format of a depth and a stencil, which it
/// draws in the tiles alone, until it has v3dv's D24_UNORM_S8_UINT (item
/// 35). Nor are the transfers, which Vulkan 1.0 has no feature for.
///
/// One host test is turned round: the compressed storage image is refused
/// with SAMPLED beside it, and with it an input attachment of each kind
/// and a float storage image on a device that unpacks floats, the query
/// saying the same. Three mutations each fail it. On the CM5, FacetBoth's
/// 316 cases are each as they were at 1.219 and FacetProbe is 923 of 923.
/// 222: **X8_D24_UNORM_PACK32 and D24_UNORM_S8_UINT, as images
/// (docs/facet-vulkan10.md item 35, step 1 of four).** One word a pixel,
/// the depth in its top 24 bits and the stencil or nothing in its low
/// byte, as the V3D keeps a D24S8 (v3d_packet.xml:357;
/// v3dvx_meta_common.c:436-445). `texture.Format.d24` is a texel of those
/// 24 bits, compared at all of them, and the V3D samples one as DEPTH24_X8
/// (v3dvx_formats.c:206, `tiling.Texels.d24`). Each aspect is copied as
/// Vulkan has it lie in a buffer (`_image.laneOf`), as lavapipe moves one
/// (lvp_execute.c:2442-2449, lvp_image.c:1246-1292): a D24 depth in the
/// low 24 bits of 4 bytes and a stencil in 1, and D16_UNORM_S8_UINT's
/// depth in 2 and stencil in 1, where a copy of it moved the pixel's four
/// bytes whichever aspect it named. A copy between images and a clear of
/// one aspect leave the other's bytes, and the clear keeps a depth at the
/// format's width (`ClearDepthStencilImage.depth` is a u32,
/// `_render.depthOfBits`). X8_D24 is blitted as D16_UNORM is. Both say
/// SAMPLED where a depth is sampled (the one with a stencil where a
/// stencil is too), the transfers, and no DEPTH_STENCIL_ATTACHMENT, no
/// device drawing either yet: `_image.shapeFor` holds that usage to the
/// feature for every format but D16_UNORM_S8_UINT (item 94), and
/// CreateRenderPass refuses an attachment of a format without it but for
/// S8_UINT and D16_UNORM_S8_UINT, drawn in the tiles alone. A depth image
/// need not be an attachment any more: one only sampled or only copied
/// into is made. `texture.Format` grew `d24` at its end, the values before
/// it as they were.
///
/// Three host tests are new: the two formats' aspects copied, cleared,
/// copied between images, blitted and sampled at all 24 bits on the cores;
/// D16_UNORM_S8_UINT's aspects; and `texture.Format.d24` itself. Three
/// changed: a depth only sampled is made, the BLIT test takes X8_D24, and a
/// stored stencil reads back a byte a pixel. FacetProbe 1.50 does the same
/// on the stencil, and samples an X8_D24 copied into and cleared at all 24
/// bits. Six mutations each fail a test. On the CM5 (package f227),
/// FacetProbe is 947 of 947, the V3D comparing an X8_D24 at all 24 bits
/// through DEPTH24_X8, and FacetBoth's 316 cases are each as at 1.221.
/// 223: **The cores draw a depth of 24 bits (docs/facet-vulkan10.md item
/// 35, step 2 of four).** X8_D24_UNORM_PACK32 and D24_UNORM_S8_UINT are
/// depth attachments where the device says `Capabilities.depth24`, the
/// cores: tested, stored and loaded at all 24 bits, as llvmpipe takes a
/// fragment's z to its format's own width before it tests it
/// (`lp_build_depth_stencil_test`, lp_bld_depth.c:1067-1095). The tile
/// keeps a depth at its attachment's width (`Attachments.Depth.bits`):
/// a D16 one in 16 bits as before, a D24 one in 32, the buffer having
/// room for the wider so that a D16 frame touches what it touched.
/// `setup.Depth` carries its buffer's units, 65535 or 16777215, and the
/// bias's unit, the clamp and the bounds are in those, as llvmpipe's
/// unit is 1 / (2^bits - 1) (`util_get_depth_format_mrd`,
/// u_format.c:387-412). The walk is made at compile time for either
/// width (`batched.Rasterize`'s `Kept`, `prepass.DepthOnly`), a draw that
/// tests no depth walking the one way. A store writes the word's top three
/// bytes and leaves the stencil in its low one; a clear value, a frame's
/// later layers and CmdClearAttachments past the first layer keep a depth
/// at its width (`_render.Part.depth_bits`, `fillDepth`). An input
/// attachment reads it as `shader.TexelFormat.d24`, added at the enum's
/// end. `raster.Pipeline`, made at compile time for C:test/Raster and the
/// cube, tests a depth of 16 bits alone, the width its targets keep. The
/// V3D says no attachment of either yet (step 3).
///
/// Three host tests are new: the two drawn - depths less than a 16-bit
/// step apart told apart, cleared, stored beside a stencil, loaded and
/// tested at all 24, a bias, the clamp and the bounds in 24-bit steps;
/// a later layer of D24_UNORM_S8_UINT cleared past the tiles; and the
/// device's format answer by `depth24`. Three grew to the two formats:
/// four samples a pixel with a cut-out holding its depths back, the
/// depths in order with the pre-pass and without, and the depth input
/// attachment; and two of 1.222 that had both refused as attachments
/// take them. FacetProbe 1.51 draws an
/// X8_D24 on the cores, reads it back and samples it at all 24 bits, and
/// checks the V3D says no attachment. Ten mutations each fail a test.
/// facet.library grows from 563688 bytes to 839256 on the CM5: each walk
/// is made again for the wider depth, as large as its 16-bit one (the
/// four-sample stencil walk 83560 bytes), the 16-bit walks as they were.
/// On the CM5 (package f228), FacetProbe is 951 of 951, the cores drawing
/// an X8_D24 at all 24 bits, and FacetBoth's 316 cases are each as at
/// 1.222.
/// 224: **The V3D draws a depth of 24 bits (docs/facet-vulkan10.md item
/// 35, step 3 of four).** Its tiles keep a depth of 24 bits where the
/// attachment's format has one (`cl.renderingCommon`'s "Internal Depth
/// Type", depth_24 1 against depth_16 2; `frames.Frame.depth24`), as v3dv
/// sets it from its view (`get_internal_depth_type`, v3dvx_formats.c:
/// 555-570, at v3dvx_cmd_buffer.c:997). X8_D24_UNORM_PACK32 and
/// D24_UNORM_S8_UINT are stored and loaded as D24S8 (`cl.OUTPUT_D24S8`,
/// 43; v3dvx_formats.c:206, 209), through the buffer of the planes each
/// op keeps: Z, STENCIL, or both at once, ZSTENCIL (`cl.STORE_ZSTENCIL`,
/// 11), the load's planes and the store's picked apart as v3dv picks them
/// (`v3dv_zs_buffer`, v3dvx_cmd_buffer.c:213-223, 331-334, 594-599;
/// `frames.Kept.loaded`, `cl.planes`). Over a render area a tile sticks
/// out of, each plane stored is loaded and those the op did not load are
/// drawn over inside, plane by plane. The bias is as it was: v3dv scales
/// its units for a D16 on V3D 4.2 alone (v3dvx_cmd_buffer.c:1529-1532).
/// The V3D says `Capabilities.depth24`, so both formats are its depth
/// attachments. `stored_both` is D16_UNORM_S8_UINT's alone: the V3D still
/// keeps neither of its planes, and CreateRenderPass holds a D24S8,
/// kept or read as an input attachment, to its feature. The V3D samples
/// no D24_UNORM_S8_UINT, sampling no stencil.
///
/// One host test is new: a frame of D24S8 loading the depth alone and
/// storing both, and its depth type. Three grew: the packet's fields, the
/// format answer of a device with `depth24` and no `stored_both`, and
/// such a device keeping a D24S8 and reading it in a later subpass. Six
/// mutations each fail a test. FacetProbe 1.52 draws an X8_D24 on both
/// devices, stores a D24S8's two planes in one store, loads its depth
/// alone with the stencil cleared and stores both again, and stores and
/// loads its stencil alone. On the CM5 (package f230) FacetProbe is 997
/// of 997 and FacetBoth's 316 cases are each as at 1.223.
/// 225: **DEPTH_STENCIL_ATTACHMENT held for every format
/// (docs/facet-vulkan10.md item 35, step 4 of four; item 94).**
/// `_image.shapeFor` holds that usage to the format's feature for
/// D16_UNORM_S8_UINT too, as lavapipe and v3dv hold every usage
/// (lvp_formats.c:394-435, v3dv_formats.c:512-551), and CreateRenderPass
/// refuses an attachment of any format without it
/// (VUID-VkSubpassDescription-pDepthStencilAttachment-02650,
/// `error_validation_failed`): the V3D's D16_UNORM_S8_UINT, which it drew
/// in its tiles alone where a pass kept neither plane, and S8_UINT on a
/// device that keeps no stencil. The check that refused a
/// D16_UNORM_S8_UINT kept on a device without `stored_both` goes, the
/// feature saying the same. The V3D's format of both planes is
/// D24_UNORM_S8_UINT since 1.224. Item 35 is done: both devices draw
/// X8_D24_UNORM_PACK32 and D24_UNORM_S8_UINT, one of each pair Vulkan
/// has a device hold.
///
/// Two host tests are turned round: the device without `stored_both`
/// refuses a D16S8 that keeps neither plane, and an image of it to be an
/// attachment; and one without `stored_stencil` refuses an S8_UINT pass
/// for its format before its sharing. Three mutations each fail one.
/// FacetBoth 1.80 draws its eighteen stencil cases with a stencil beside a
/// depth on D24_UNORM_S8_UINT, and FacetProbe 1.53 checks the V3D refuses
/// a D16S8 attachment kept nowhere and its image. On the CM5 (package
/// f231) FacetProbe is 998 of 998 and FacetBoth's 316 cases are each as at
/// 1.224, the eighteen on D24_UNORM_S8_UINT.
/// 226: **The cores draw the fourteen colour attachments of 0 to 1 and of
/// floats (docs/facet-vulkan10.md item 36, step 1 of four).** R8_UNORM,
/// R8G8_UNORM, A8B8G8R8_UNORM_PACK32, the three sRGB words,
/// A2B10G10R10_UNORM_PACK32, A1R5G5B5_UNORM_PACK16 and the three of 16-bit
/// and of 32-bit floats are COLOR_ATTACHMENT, its BLEND, BLIT_DST and both
/// copies where the device says `Capabilities.texel_targets`, the cores,
/// as lavapipe has each (lvp_formats.c:176-181). Each is kept in rows of
/// its own bytes (`_image.targetTexels`; `shader.TexelFormat.a1rgb5` is
/// new) and the tile keeps it in a plane of those bytes, cleared, loaded
/// and stored a row at a time. A fragment function may write four floats
/// a pixel into `Fragments.values` (`shader.fragmentWriting`,
/// `shader.Written`), and a pipeline keeps what its function writes. The
/// fragments are put into the plane through `shader.Texels` and blended
/// in floats, as llvmpipe blends against what it reads back of the
/// format (`generate_unswizzled_blend`, lp_state_fs.c;
/// `lp_build_blend_aos`, lp_bld_blend_aos.c): source and constants held to
/// 0 to 1 for a format of 0 to 1, sRGB through its curve
/// (`pipeline.Mixing.mixedFloats`). Floats into an attachment of 8 bits a
/// channel are held and rounded. Clear values are carried at their own
/// width (`BeginRenderPass.clear_values`, `ClearAttachment.words`), four
/// samples resolve as the mean of their floats, in a pass and in
/// CmdResolveImage, an input attachment of
/// the format is read as its texels from the tile or the rows, and
/// CmdClearColorImage and the blit write each where it lies.
/// CreateRenderPass holds colour and input attachments to the format's
/// COLOR_ATTACHMENT (VUID-VkSubpassDescription-pColorAttachments-02648,
/// -pInputAttachments-02647), which the V3D says of none of them yet.
///
/// Four host tests are new and seven were turned to formats still
/// refused. Sixteen of seventeen mutations each fail one; the one left,
/// blending where the pipeline does not, is ONE, ZERO and ADD, which
/// gives back the source. FacetProbe 1.54 checks the fourteen's features and
/// passes on both devices and, on the cores, draws R16G16B16A16_SFLOAT
/// past 1 and below 0, added on, and R8G8B8A8_SRGB through its curve, and
/// has its check of 1.48 that R8_UNORM is no attachment turned round on
/// the cores. On the CM5 (packages f232 and f233) FacetProbe is 1004 of
/// 1004 and FacetBoth's 316 cases are each as at 1.225.
/// 227: **The cores draw the twenty-one colour attachments of whole
/// numbers (docs/facet-vulkan10.md item 36, step 2 of four).** The
/// `_uint` and `_sint` formats Vulkan has an attachment of, and
/// A2B10G10R10_UINT_PACK32, are COLOR_ATTACHMENT, BLIT_DST and both
/// copies and never BLEND where the device says
/// `Capabilities.texel_targets`, as lavapipe leaves BLEND off a pure
/// integer format (lvp_formats.c:176-181), and a blit's source where a
/// texture keeps them (v3dv_formats.c:169-173). Each is kept in rows of
/// its numbers (`_image.targetTexels`, `_image.wholeTarget`). A fragment
/// function writes them as four words a pixel (`shader.Written.uints`,
/// `.sints`), which the tiles take as the numbers they are, signed where
/// the format is, held to what each channel holds (`Batch.putWholes`), as
/// llvmpipe takes a pure integer format's outputs (lp_state_fs.c:
/// 2738-2753); the colour mask keeps what it leaves out.
/// CreateGraphicsPipelines refuses a blend into a format without
/// COLOR_ATTACHMENT_BLEND (VUID-VkGraphicsPipelineCreateInfo-blendEnable-04717),
/// where lavapipe turns it off (lp_state_fs.c:4688-4690). A clear is read
/// as `uint32` or `int32` (`raster.encodeWords`), four samples resolve by
/// keeping the first in a pass and in CmdResolveImage (lvp_execute.c:
/// 1802), an input attachment is read as its numbers
/// (`shader.Attachment.intAt`), and a blit carries the numbers, nearest
/// alone and into whole numbers of the same sign alone
/// (VUID-vkCmdBlitImage-srcImage-00229, -00230, -filter-02001).
///
/// Three host tests are new and four were turned round. Thirteen mutations
/// of the new code, each run against the host tests, were all killed.
/// FacetProbe 1.55 checks the twenty-one's features and passes on both
/// devices and, on the cores, draws R32G32B32A32_UINT with 2^24 + 1 and
/// R8G8_SINT below 0 and held, and is refused a pipeline that blends
/// either. On the CM5 (packages f234 and f235) FacetProbe is 1012 of
/// 1012 and FacetBoth's 316 cases are each as at 1.226.
/// 228: **The V3D draws the fourteen colour attachments of 0 to 1 and of
/// floats (docs/facet-vulkan10.md item 36, step 3 of four).** Each is its
/// own output image format in the tile buffer, at the internal type and
/// the bits a pixel v3dv gives it (`v3d.target`, v3dvx_formats.c:124-196;
/// `cl.internalOf`, `get_internal_type_bpp_for_output_format`,
/// v3dvx_formats.c:338-465): sRGB, A2B10G10R10 and the half-floats in
/// 16-bit floats, 64 bits a pixel for four channels, and four 32-bit
/// floats in 128. Render target 0's config takes the type and clamp
/// (`cl.typeClamp`, v3dvx_cmd_buffer.c:856-884) and the clear packed for
/// the type as v3dv packs it, in one, two or three packets by the bits a
/// pixel (`cl.renderTarget`, `cl.clearColor`; v3dvx_cmd_buffer.c:
/// 1151-1185, `get_hw_clear_color`, v3dvx_device.c:289-334), and the
/// tile is chosen by those bits (v3dv_pass.c:365-371). A colour of 32-bit
/// floats goes to the TLB a float at a time under the F32 specifier: from
/// Mesa's back end by the key's f32_color_rb (`vir_emit_tlb_color_write`,
/// nir_to_vir.c:1955; v3dv_pipeline.c:1240-1243; `compile.Key.f32_color_rb`),
/// and from the fixed forms by programs of their own (`qpu.wide`,
/// `driver.Programs.wide`). The tiles mix normalized bytes and
/// half-floats alone (`format_supports_blending`, v3dvx_formats.c:
/// 486-512), so on the V3D the three of 32-bit floats have no BLEND
/// (`Capabilities.float32_blend`) and resolve on the CPU after the frame,
/// as v3dv resolves what the TLB cannot (`format_supports_tlb_resolve`,
/// :468-483). A format of no alpha reads a destination alpha as 1
/// (`dst_alpha_one`, v3dvx_pipeline.c:121). A pipeline keeps the colour
/// format each part of its subpass draws (`Pipeline.part_formats`).
/// The twenty-one stay the cores' (`Capabilities.whole_targets`, which
/// was `texel_targets` until now). On the V3D an image of the fourteen
/// drawn and read back, sampled or as an input attachment, is refused,
/// its TMU reading none of them where its tiles stored them
/// (`Capabilities.target_reads`).
///
/// One host test is new (a device shaped as the V3D), four of the V3D
/// module's and one of the compile, and four are turned to
/// `whole_targets`. Seventeen mutations of the new code, each run against
/// the host tests, were all killed. FacetProbe 1.56 draws eight of the
/// fourteen on both devices by the fixed colour form and three by a
/// program compiled from SPIR-V, each byte as it should be, and reads
/// `kept_floats` off the halves' STORAGE_IMAGE. On the CM5 (packages f236
/// to f238) FacetProbe is 1038 of 1038 and FacetBoth's 316 cases are each
/// as at 1.227.
/// 229: **The V3D draws the twenty-one colour attachments of whole
/// numbers (docs/facet-vulkan10.md item 36, step 4 of four).** Each is its
/// own output image format, at the internal type v3dv gives it
/// (`v3d.target`, v3dvx_formats.c:133-197; `cl.internalOf`), held to the
/// channel's range by its clamped type (`cl.typeClamp`,
/// `V3D_RENDER_TARGET_TYPE_CLAMP_*_CLAMPED`, v3dvx_cmd_buffer.c:856-884),
/// and cleared to its words as `get_hw_clear_color` packs them
/// (v3dvx_device.c:289-334). A program's colour of whole numbers goes to
/// the TLB a word at a time under the F32 specifier, as v3dv keys a pure
/// integer target with f32_color_rb (v3dv_pipeline.c:1253-1256): the
/// SPIR-V front end takes a fragment output of integers
/// (`compile.zig`, where it refused one until now), and Mesa's back end
/// moves its words as they are (`vir_emit_tlb_color_write`,
/// nir_to_vir.c:1955). A clear drawn as a rectangle, by
/// CmdClearAttachments or over a render area its tiles stick out of, into
/// any target taken a word a channel is a program of its own that moves
/// four uniforms to the TLB untouched (`qpu.words_fragment`,
/// `driver.Programs.words`), as v3dv clears with its push constants
/// (`get_color_clear_rect_fs`, v3dv_meta_clear.c:421-440): the vertices'
/// colour passed each word through the varyings' float arithmetic, which
/// flushes a whole number below 2^23 to 0. They are never blended and
/// resolve on the CPU, keeping sample 0. `Capabilities.whole_targets` is
/// the V3D's as well; an image of them drawn and read back is refused
/// there as one of the fourteen is (`Capabilities.target_reads`).
///
/// One host test is new (a device shaped as the V3D), two of the V3D
/// module's and one of the compile, and one old compile test is turned
/// round (an integer colour out compiles). Fourteen mutations of the new
/// code, each run against the host tests, were all killed. FacetProbe
/// 1.57 draws six of the twenty-one on both devices from SPIR-V beside
/// the cores' functions, each cleared by the pass and by
/// CmdClearAttachments, and reads `whole_textures` off SAMPLED_IMAGE. On
/// the CM5 (packages f239 and f240) FacetProbe is 1070 of 1070 and
/// FacetBoth's 316 cases are each as at 1.227.
///
/// 230: **A Vulkan subpass of several colour attachments is drawn
/// together on the cores, each attachment taking the fragment function's
/// colour at its location (docs/facet-vulkan10.md item 80).** facet's own
/// SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER is gone from the SDK, and with it
/// `shader.Resources.output`: a subpass flag of any kind is
/// `error_validation_failed`. Where the fragment functions write several
/// (`Capabilities.several_outputs`), every subpass of several is the one
/// part, a plane of the tiles for each attachment at its location
/// (`_render.Part.locations`), which its blend state is at. A fragment
/// entry writes any count of colours at locations 0 upwards
/// (`shader.fragmentOutputs`), whatever the subpass has; a plane at a
/// location past them is left as it is, as llvmpipe blends only a colour
/// buffer the shader has an output for (lp_state_fs.c:3618-3623) and v3d
/// writes no render target it has none for (`vir_emit_tlb_color_write`,
/// nir_to_vir.c:1958), so a `fragment` entry's one colour is the first
/// attachment's alone where every attachment took it until now. An
/// ATTACHMENT_UNUSED colour drawn together has no plane, and the one
/// attachment a subpass reads of its own is its first plane; a subpass
/// that reads two is drawn once for each, each part taking its location's
/// colour. The tiles keep a batch's room for four colours a part.
/// CmdClearAttachments in a part that draws several clears the plane it
/// names, in that plane's format and on the framebuffer's other layers
/// (the fault 1.91 found). The V3D still draws a subpass of several once
/// for each (item 55), and a part past location 0 now writes no colour.
///
/// One host test is new (CmdClearAttachments in a subpass drawn
/// together), and 4557 of the 4560 pass, 3 skipped. Of 23 mutants of the
/// new code, 22 failed the host tests; the one that lived found a blend
/// state's format by its plane, not its location, and the together test
/// now blends bytes beside whole numbers each way round, which fails it.
/// FacetProbe 1.58 draws a plain subpass of three together on the cores,
/// by location, and reading two of its own once for each. Its blend
/// check's second attachment, at a location the fixed function writes
/// nothing at, keeps its clear. FacetProbe 1.58 as first built (package
/// f241) still wanted the second of two attachments to take a function's
/// one colour, and two refusals that are gone; mended (f242), it is 1074
/// of 1074 on the CM5. FacetBoth's 316 cases are each as at 1.227 but for
/// the two whose second picture a subpass of two colours draws with a
/// function of one: that picture keeps what was there on both devices,
/// "two attachments, second" 0 of 230400 pixels apart where it was 11,
/// "subpasses, second picture" 5 where it was 8.
///
/// 231: **Several colour outs in the V3D's fragment programs, each
/// written to the render target of its location (docs/facet-vulkan10.md
/// item 55, step 1 of 3).** The compiler takes a colour out of four
/// floats at each location 0 to 3 (`compile.most_colors`), each its
/// render target's output_color_var (ntq_setup_outputs,
/// nir_to_vir.c:2580-2602), and refuses one past them or two at one
/// location (`Error.Location`); `Work.output` and `Work.stored` are one a
/// location. emit_frag_end writes each render target the key's cbufs has
/// and the program has a colour out at, from 0 up (nir_to_vir.c:
/// 2142-2143), each by vir_emit_tlb_color_write's specifier, which names
/// it by 7 - rt (:1965-1985); alpha to coverage reads location 0's alpha
/// alone (:2056-2065), and early fragment tests are promoted where any
/// render target is written (:2050-2054). An output nothing is stored
/// into is not written, where Mesa writes the 0 its temporary holds:
/// undefined in Vulkan either way. The plan's compile still takes one
/// colour, at location 0. Nothing draws with it yet: the V3D keys its
/// pipelines with render target 0 alone, and refuses a fragment shader
/// of several outputs until step 3.
///
/// Four host tests are new, of five modules glslc made
/// (`glslc_reference.zig`): three colour outs stored out of their order,
/// each render target packed from its own location's floats; one at
/// location 1 alone; the refusals; and the optimizations seeing every
/// colour - a sum another colour reads not contracted, two colours CSE
/// makes one both written, a float a colour reads past a kept selection
/// live to the end. 4561 of the 4564 pass, 3 skipped. Of 18 mutants of
/// the new code, 12 failed the host tests and 4 more fail the last of
/// those tests; the other 2 were in code nothing reached, which is gone:
/// a `usesOf` nothing called, and `armCost`'s look at the colours, which
/// it makes before they are read. On the CM5 (package f243) FacetProbe is
/// 1074 of 1074 and FacetBoth's 316 cases are each as at 1.230: a program
/// of one colour compiles as it did.
///
/// 232: **Frames of several render targets on the V3D
/// (docs/facet-vulkan10.md item 55, step 2 of 3).** `frame.Frame` has a
/// render target of each colour attachment a subpass has, the unused among
/// them (`Frame.colors`, `Frame.targets`), each with its own image,
/// format, target, load, clear inside the area and resolve
/// (`frame.Color`); the frame's own fields of render target 0 are gone.
/// The common packet counts them, "Number of Render Targets" at 4 and one
/// less, v3dv's MAX2(color_count, 1) (v3dvx_cmd_buffer.c:975). Each target
/// is configured by its number, in its number's order, one after another
/// in the tile buffer: its packets each name it at 3, and the first has
/// its base address in 512 bits, the next one's past its tile's rows,
/// tile_height * stride / 8 (`cl.renderTarget`; v3dvx_cmd_buffer.c:
/// 1077-1185). An unused one is configured with a stride of 1 and takes no
/// room (`cl.unusedRenderTarget`, :1080-1086). A tile loads each target
/// that loads, from its own buffer, RENDER_TARGET_0 + i, in its number's
/// order before the depth, and stores the depth first and then each
/// target, its resolve before it, then clears them all at once
/// (`cmd_buffer_render_pass_emit_loads` and `_stores`, :236-340 and
/// :480-699). The second list, for the tiles a cleared area covers whole,
/// leaves out only the loads of the targets that clear inside it
/// (`Frame.clearsInside`). The tile is chosen from the bytes of every
/// target (`Frame.colorBytes`), as v3dv sums total_color_bpp
/// (v3dv_pass.c:353-371). The GFXH-1742 tile's store of nothing, and a
/// tile's of a frame of no colour, name RGBA8 whatever the colour is:
/// what a store of nothing names is not read, and v3dv leaves it 0.
/// Nothing draws several yet: the V3D plays a subpass's colour
/// attachments as parts, each a frame of render target 0, until step 3.
///
/// Three host tests are new: a frame of four render targets - RGBA8
/// loaded, an unused one, RGBA16F loaded at the area's edge alone,
/// RGBA32F cleared - each configured by its number at the base address
/// worked by hand, the tile buffer they take 28 bytes of each pixel of
/// the tile, each loaded and stored from its own buffer in v3dv's order
/// and RGBA32F resolved first at four samples; frames of unused
/// attachments alone, of none and of one at 1 behind an unused 0; and the
/// packets of a target of four floats in a tile that is not square. 4564
/// of the 4567 pass, 3 skipped. Each of 20 mutants of the new code fails
/// them (4 written again so that they compile, their first form refused
/// by the compiler). On the CM5 (package f244) FacetProbe is 1074 of 1074
/// and FacetBoth's 316 cases are each as at 1.231: a frame of one render
/// target is configured as it was.
///
/// 233: **A subpass of several colour attachments drawn together on the
/// V3D (docs/facet-vulkan10.md item 55, step 3 of 3: the item is done).**
/// The V3D has `several_outputs`, so such a subpass is one part, and the
/// frame draws each of its planes into the render target its location
/// names, as v3dv's render target i is the subpass's colour attachment i
/// (v3dvx_cmd_buffer.c:1077-1086), an unused one configured unused
/// (`_play.beginRenderPass`); until now each was a frame of its own.
/// maxFragmentOutputAttachments is 4, v3dv's max_rts
/// (v3dv_device.c:1135), and maxFragmentCombinedOutputResources the sum
/// of those, the storage buffers and the storage images a stage has, as
/// v3dv sums them (:1137-1139). A pipeline keeps its subpass's colour
/// formats by location (`Pipeline.color_formats`, which replaces
/// `part_formats`), and the V3D compiles for them: cbufs a bit for each
/// drawn and f32_color_rb one for each the TLB takes a word a channel
/// (`target.colorKey`; v3dv_pipeline.c:2137-2146, 1240-1257). The refusal
/// of a subpass whose parts are of both widths is gone.
///
/// Blending and write masks are each render target's: BLEND_ENABLES has a
/// bit for each blended, each has a BLEND_CFG naming it in its render
/// target mask, and the one BLEND_CONSTANT_COLOR is the first blended
/// one's (`cl.blend`; `cmd_buffer_emit_blend`, v3dvx_cmd_buffer.c:
/// 1621-1668; v3dvx_pipeline.c:85-160). COLOR_WRITE_MASKS has four bits a
/// target, a set bit a channel left alone, and a target without an image
/// 0 (`frame.unwrittenOf`; :1672-1694). The constants facet's own
/// CmdSetBlendConstantsAt sets for one attachment reach only the first
/// blended target where they differ: the hardware has the one colour.
/// CmdClearAttachments, and a clear inside a render area that is not the
/// framebuffer's whole, draw a rectangle of each colour into its render
/// target, every other target's channels left alone, as v3dv's meta clear
/// draws each attachment with a pipeline that writes it alone
/// (v3dv_meta_clear.c:623-628, 1259-1265). Into a target of half-floats
/// but 0 the rectangle is drawn by `qpu.targeted_color_fragment`, the
/// colour of the vertices' program whose first VFPACK goes to TLBU and
/// reads the target's specifier as a uniform (`qpu.f16Specifier`), as
/// Mesa's back end aims a write at a render target but 0
/// (nir_to_vir.c:1966-1985, 2026-2037); into one taken a word a channel
/// by `qpu.words_fragment` with `qpu.f32Specifier` of it. A depth or a
/// stencil cleared alone is drawn by the program of no colour. The fixed
/// forms write location 0 alone, render target 0, and in a frame without
/// it draw with the program of no colour. The player keeps what it drew
/// of each target (`_play.Drawn`): the image's range for the caches, its
/// layer, its target and its resolve, which the tiles or the CPU do for
/// each, and each image drawn is shown.
///
/// Four host tests are new: the targeted colour program, one VFPACK
/// aimed at TLBU and a uniform more, and each target's specifier; a draw
/// blending render targets 0 and 3 by a BLEND_CFG of each, the first's
/// constants, and the write masks of four targets, one without an image;
/// the compile's key of formats at their locations; and a pipeline
/// keeping its subpass's formats by location, an unused one undefined,
/// the subpass one part whose planes name locations 0 and 2. The test of
/// a draw's packets fitting `roomOnList` has four blended targets. 4568
/// of the 4571 pass, 3 skipped. Each of 16 mutants of the new code the
/// host tests reach fails them, one after the draw test gave its target
/// without an image no channels, as `_play.mixingsOf` gives it: with every
/// channel written there it could not tell a look at the image from
/// none. `_play.zig` the host tests do not compile through, and the board
/// holds it. FacetBoth 1.81 draws glslc's two colour outs into the
/// subpass of two attachments, laid over and then added, and asks a
/// program that stores in such a subpass made on both devices; FacetProbe
/// 1.59 has the V3D make a plain subpass of three together, refuse one
/// that reads two of its own, and refuse a function of the program's own
/// of three colours. On the CM5 (package f245) FacetProbe 1.59 is 1075
/// of 1075. FacetBoth 1.81's 316 cases of 1.80 are each as at 1.232,
/// and the program that stores in the subpass of two colours is made on
/// the V3D where it was refused; its two new ones, "shipped two
/// colours, first" and "second", are each 11 of 230400 pixels apart, at
/// the quad's edge, where the two rasterizers' edges differ as in the
/// other cases: inside it, and over the triangle added, both render
/// targets match the cores'.
///
/// 234: **A cube of an array on the V3D, through the fixed forms
/// (docs/facet-vulkan10.md item 54: the fixed forms' half of what was
/// left).** v3dv has imageCubeArray (v3dv_device.c:331), and so does the
/// V3D now: `cube_arrays` is true, so a view of type `cube_array` is made
/// there, and `texture_cube_array` and `texture_cube_array_sampled` are
/// drawn there rather than on the cores. Their program,
/// `qpu.cube_array_fragment`, is the cube's with a fourth varying, which
/// cube, written to TMUI after TMUR, as handle_tex_src writes an array's
/// index after the coordinate's other floats (v3d_tex.c:108-127). The
/// direction is normalized as a cube's and the index left as it is, as
/// nir_normalize_cubemap_coords leaves it
/// (nir_normalize_cubemap_coords.c:59-65), and the lookup starts at
/// TMUSCM (v3d_tex.c:378-379). It has a variant for 32-bit floats,
/// `qpu.wide_cube_array_fragment`. A view says it is of cubes
/// (`ImageView.cubes`). The TMU is told it as many cubes deep where it
/// is sampled and as many layers deep where it is read as a storage
/// image, as v3dv packs a cube array's two states (v3dvx_image.c:89-93,
/// :171-174). Its size answers its cubes either way
/// (v3dv_uniforms.c:402-407). The TMU holds the index to that depth, so
/// a cube past the last reads as the last, as on the cores. With the
/// cube of an array drawn there, every fixed form that reads a sampler
/// is: `samplers` is true on the V3D, and `samplesHere`, which picked
/// those that were, is gone.
///
/// A host test is new: the cube of an array's program is the cube's, with
/// the fourth varying into rf7 written nowhere else, and its TMUI write
/// after TMUR and before the configuration. 4569 of the 4572 pass, 3
/// skipped. FacetProbe 1.60 has no `samplers` field any more, which said
/// "the cores": its checks of both forms, which were left out on the V3D,
/// run there. FacetBoth 1.82 has an image of two cubes, the second's faces
/// the first's backwards. The fixed form of a cube of an array reads a
/// face of either cube from it, past the last and filtered, and the form
/// through a sampler reads the second cube's +z and across an edge of
/// it. Each of 7 mutants of the cube of an array's program fails the
/// host tests; `_play.zig` and `driver.zig` the host tests do not reach,
/// and the board holds them.
///
/// On the CM5 (package f246) FacetProbe 1.60 is 1084 of 1084, 1075 at
/// 1.233: the nine checks of cubes of an array that were left out run
/// on the V3D, among them which cube, the second's faces, a cube past
/// the last read as the last, and a view that begins at the second cube
/// read as cube 0. FacetBoth 1.82's 318 cases of 1.81 are each as at
/// 1.233. Of its 8 new ones, 6 are 0 of 230400 pixels apart. The two
/// across an edge of the second cube are 14 apart, 192 at worst, and,
/// through a sampler, 12 apart, 33 at worst: the seam pixels where the
/// one cube's same cases are 14 apart, their first pixels the same.
/// Once, after the update and a first FacetProbe that passed, the
/// VideoCore firmware stopped answering its mailbox (CpuClock: "The
/// firmware does not answer"), so the V3D could not be started; a
/// reboot cured it, and it did not come back over two runs of each
/// program in the order it came in. The same was seen on 26.11.2026,
/// during an update.
///
/// 235: **A cube of an array in a compiled shader on the V3D, the
/// compiler's half (docs/facet-vulkan10.md item 54, now done).** The
/// back end takes SampledCubeArray and ImageCubeArray, as v3dv has
/// imageCubeArray (v3dv_device.c:331), and the SDK's `spirv.Capability`
/// names them (34 and 45). A sampled cube of an array is a sampler of its
/// own, `SamplerDim.cubes`, four floats. Its direction is normalized as
/// a cube's and its fourth float, which cube, left as it is, as
/// nir_normalize_cubemap_coords leaves an array's index
/// (nir_normalize_cubemap_coords.c:56-65). Its third float goes to TMUR
/// and its fourth to TMUI, as handle_tex_src writes them
/// (v3d_tex.c:108-127), and the lookup starts at TMUSCM, a cube's
/// (:378-379). TMUI counts among the lookup's writes for the threads
/// the input FIFO has room for (v3d_tex.c:222). At a level, P2 disables
/// the automatic level as for a cube (:142-148). A gradient is
/// lower_gradient_cube_map's level of the direction
/// (nir_lower_tex.c:707-852). A size is three integers, the third its
/// cubes, QUNIFORM_TEXTURE_ARRAY_SIZE (nir_to_vir.c:929-930), which the
/// draw answers in cubes since 1.234 (v3dv_uniforms.c:402-407). A
/// storage cube of an array is read and written as its faces' layers,
/// as a storage cube is, its third word to TMUI
/// (v3d_tex.c:449-480): the draw tells the TMU its layers there
/// (v3dvx_image.c:171-174). A fetch of a cube of an array and a texel
/// offset are refused, as for a cube.
///
/// Six glslc -O modules are new: a cube of an array sampled, compared,
/// at a level, with a gradient, its size, and a storage one read and
/// written. Six host tests take them in place of the one that said the
/// cube of an array was refused, and a seventh refuses one sampled at
/// three floats. A lookup's writes before its start are checked in any
/// order, as can_reorder_tmu_write lets the scheduler place them
/// (qpu_schedule.c:226). 4573 of the 4576 pass, 3 skipped. Each of 13
/// mutants of the port fails them.
/// FacetBoth 1.83 draws glslc's sample of a cube of an array,
/// `shipped_cubes`, compiled on the V3D, through the sampler, at the
/// second cube's +z and across an edge of it, as the fixed form's two
/// cases of 1.82 do.
///
/// On the CM5 (package f247) FacetProbe 1.60 is 1084 of 1084, as at
/// 1.234. FacetBoth 1.83's 326 cases of 1.82 are each as at 1.234. Its
/// two new ones draw glslc's sample on the V3D as the fixed form is
/// drawn there: the second cube's +z 0 of 230400 pixels apart, and
/// across an edge of it 12 apart, 33 at worst, the first of them at
/// 320,86 as the fixed form's. The cores alone would be 0 apart there:
/// the 12 are the seam pixels the V3D's TMU reads. The firmware's
/// mailbox answered before and after each run.
///
/// 236: **The fixed cut-out on the V3D (docs/facet-vulkan10.md item 53,
/// now done).** `texture_cutout` was the last fixed form the V3D refused:
/// no program written here dropped a pixel. Its programs are now the ones
/// Mesa's back end makes of facet's own cut-out shader (`compile.zig`'s
/// `Cutout`), held to it word for word by a host test, as the program of
/// no colour is held to the noop shader's. The texel is sampled as
/// `texture_fragment` samples it. Then FCMP of its alpha, the second
/// word's high half, with 0.5 pushes N (ntq_emit_comparison's flt,
/// nir_to_vir.c:1727), and SETMSF of 0 where that holds clears the
/// pixel's mask (terminate_if, nir_to_vir.c:3833-3850). Z is written
/// through before the colour and early Z is off (emit_frag_end,
/// nir_to_vir.c:2073-2134), and the last thread switch lies on that
/// write, the colour in its delay slots. There are three of them, keyed
/// as v3dv keys a subpass: `qpu.cutout_fragment` into half-floats,
/// `qpu.wide_cutout_fragment` into 32-bit floats (f32_color_rb, its four
/// writes scheduled around the last switch, which `qpu.wide` could not
/// do) and `qpu.colorless_cutout_fragment` where the frame has no render
/// target 0 (cbufs 0), where every other fixed form draws with the
/// program of no colour, which would drop nothing. Each is kept as a
/// compiled program is (`Hardware.cutout`, `driver.fixedShader`), so
/// the shader record says it writes Z and early Z is off, as Mesa says.
/// The draw writes P0, P1 with the per-pixel mask Mesa's stream sets
/// (v3d_tex.c:313-321), the depth's specifier, and the colour's for
/// floats. `discarding_fragment_forms` is true on the V3D.
///
/// Two host tests are new: the three programs are Mesa's words, flags
/// and uniform streams for the three keys, and qpu's own check of them,
/// their registers, their one SETMSF and their tile-buffer writes.
/// 4575 of the 4578 pass, 3 skipped. FacetProbe 1.61 draws the fixed
/// cut-out of four texels, red opaque, blue clear, green at an alpha of
/// 128 and white at 127, into 8888 and into R32G32B32A32_SFLOAT, on both
/// devices. FacetBoth 1.84 draws it over the quad, in front of the far
/// triangle, and into a shadow map in a pass of the depth alone. Each of 8
/// mutants of the programs and their flags fails the host tests;
/// `_play.zig` and `driver.zig` the host tests do not reach, and the
/// board holds them.
///
/// On the CM5 (package f248) FacetProbe 1.61 is 1088 of 1088, 1084 at
/// 1.235: the cut-out into 8888 and into R32G32B32A32_SFLOAT on both
/// devices, the texels of 255 and 128 kept and those of 0 and 127
/// dropped. FacetBoth 1.84's 328 cases of 1.83 are each as at 1.235. Its
/// three new ones are each 0 of 230400 pixels apart: the cut-out over
/// the quad, in front of the far triangle, 1 at worst, so that no
/// dropped pixel kept its depth, and the shadow map of it drawn in a
/// pass of the depth alone, by the program of no colour.
///
/// 237: **An input attachment the subpass draws into, read out of the
/// V3D's tile buffer (docs/facet-vulkan10.md item 56, the first entry it
/// left out).** Vulkan 1.0 has no feature for such a loop, and the V3D
/// refused the subpass at CreateRenderPass (`can.tile_inputs`). It is
/// v3dv's way, ported:
/// - **The subpass** says which of its colour locations each input
///   attachment is, by its index, where it draws into it as well:
///   `_render.Subpass.tile_inputs`, v3dv's tlb_input_attachment_location
///   (subpass_setup_tlb_input_attachments, v3dv_pass.c:97-135), of the
///   first four indices. A pipeline carries its subpass's
///   (`Pipeline.tile_inputs`), and the V3D keys its fragment program on
///   them (`compile.Key.tile_inputs`; v3dv_pipeline.c:2125-2135).
/// - **The compiler** reads OpDecorate InputAttachmentIndex
///   (`Sampler.input_index`). A subpassLoad whose index the key gives a
///   render target is a `tile_load` of that render target and no fetch:
///   lower_tlb_input_attachment_instr's load_tile_image
///   (v3dv_pipeline.c:301-356) and lower_tlb_load's load_tlb_color_brcm
///   (v3d_nir_lower_load_output.c:26-98). Its place, its layer and its
///   texture unit go with the fetch, but the variable is still counted
///   in info.num_images (pipeline_lower_nir, v3dv_pipeline.c:1875), so Z
///   is written through as before.
/// - **The back end** reads it as vir_emit_tlb_color_read does
///   (nir_to_vir.c:2731-2815; `to_vir.emitTlbColorRead`). There is a
///   thread switch before the first read, and the scoreboard is locked
///   on the first switch where another follows (tlb_read_config,
///   :2682-2727). The read is configured by a uniform unless its
///   configuration is the default 0xffffffff, which render target 0's
///   four half-floats are. Half-floats come back two to a word, each
///   taken apart by an FMOV of a half; 32-bit floats one to a read. Each
///   render target is read once, however often it is read; its cache,
///   c->color_reads, is not reached from a module, as nir_opt_cse makes
///   two loads one before it.
/// - **The pass.** `can.tile_inputs` is true on the V3D, and so is the
///   new `can.every_tile_input`: a subpass that reads two of its own is
///   drawn together there, each read out of its own render target,
///   where the cores draw it a part for each.
///
/// Five host tests are new. Four are the programs: glslc's subpassLoad
/// read out of render target 0 in twelve instructions, two LDTLB and no
/// uniform; render target 1's read configured by 0xfffffff7 and a 32-bit
/// target's by 0xffffff3f, read a float at a time; beside a varying, the
/// reads after the last switch; and two reads of it, which nir_opt_cse
/// makes one (v3dv_pipeline.c:413), so the tile buffer is read once. The
/// fifth is the subpass's
/// locations, the joined subpass after it reading none, an index past
/// four left out, a subpass of two own reads one part on a device of
/// `every_tile_input`, and the pipeline carrying them. 4580 of the 4583
/// pass, 3 skipped. FacetProbe 1.62 has the V3D make a subpass that reads
/// two of its own. FacetBoth 1.85's "shipped input attachment of its own"
/// draws the rectangle over the quad and the glass through glslc's
/// subpassLoad of the attachment the subpass draws into, after a barrier
/// by region, then reads that into the picture in a second subpass, over
/// a clear of its own. On the board FacetProbe passes 1088 of 1088; the
/// new case is 11 of 230400 apart, at the edge pixels "shipped input
/// attachment" has, and the other 331 are as in 1.236.
///
/// 238: **An input attachment of four samples, read through
/// SubpassDataMS on the V3D (docs/facet-vulkan10.md item 56, the second
/// entry it left out).** The V3D made such an image and stored it, and
/// refused the pipeline that read it. Ported from Mesa, both ways v3dv
/// reads one:
/// - **The read.** OpTypeImage SubpassData of MS 1 is
///   GLSL_SAMPLER_DIM_SUBPASS_MS (spirv_to_nir.c:2428-2435), its
///   OpImageRead's Sample the load's sample (:3905-3911). A read without
///   one is refused, as SPIR-V's validation refuses it.
/// - **Through the TMU**, where the subpass does not draw into it:
///   nir_lower_input_attachments' txf_ms of that sample at the pixel's
///   place and layer, of level 0 (nir_lower_input_attachments.c:
///   133-147), which v3d_nir_lower_txf_ms makes the texel of the pixel's
///   quad (v3d_nir_lower_txf_ms.c:42-57; `sampleTexelOf`, as a
///   sampler2DMS's since 1.209). Its level goes before the coordinate,
///   which that pass puts last, so TMUB is written before T: the new
///   `Lookup.fetch_sample_level`.
/// - **Out of the tile buffer**, where it draws into it: lower_tlb_load
///   (v3d_nir_lower_load_output.c:26-98) reads each of the four samples
///   and keeps the one asked for, a bcsel of each later one on the ieq of
///   the sample and its number (:71-79), and of a constant sample what
///   nir_opt_constant_folding leaves, that sample's load. The pipeline's
///   key says it draws four (`Key.msaa`, v3dv_pipeline.c:2115), so the
///   back end reads a sample at a time, TLB_SAMPLE_MODE_PER_SAMPLE, all
///   four, the first read configured (tlb_read_config, nir_to_vir.c:
///   2705-2706; vir_emit_tlb_color_read, :2757-2805). A tile load's
///   sample is in its `at` beside the render target (`tileAt`), so two
///   of other samples are not one to nir_opt_cse.
///
/// Three host tests are new, of two glslc modules, sample 2 and the
/// sample the pixel's x picks: the TMU's fetch, its level at TMUB, in
/// nineteen instructions, and the picked sample's and and shift; the
/// tile buffer's eight reads configured by 0xfffffffb, sample 2's words
/// the ones halved, a sample past the fourth the first's, and of one
/// sample a pixel two reads; the picked sample's three ieqs and twelve
/// conditional moves, of four loads each its own sample. 4583 of the
/// 4586 pass, 3 skipped. FacetBoth 1.86's "shipped input attachment of
/// four samples" and "... of its own" draw the quad and the glass at four
/// samples and read them through glslc's subpassLoad of a subpassInputMS
/// at the sample the two lowest bits of the pixel's x pick: in a later
/// subpass, and in the subpass that draws into it. On the board
/// FacetProbe passes 1088 of 1088; both cases are 11 of 230400 apart, as
/// many as the cases of one sample, and the other 332 are as in 1.237.
/// Of 12 mutants, 10 fail a test: the level written last makes the same
/// programs, as the scheduler moves TMUB past T (can_reorder_tmu_write,
/// qpu_schedule.c:226-235), and the driver's `msaa` key is no host
/// test's.
/// 239: **A texel read as four 32-bit floats on the V3D where its
/// variable is not RelaxedPrecision (docs/facet-vulkan10.md item 56, the
/// entry it left out facet-wide).** The TMU handed back every texel as
/// half-floats, two words of two, which is a mediump sampler's. Ported
/// from v3dv:
/// - **The decoration.** OpDecorate RelaxedPrecision of a variable is
///   vtn's GLSL_PRECISION_MEDIUM (apply_var_decoration,
///   vtn_variables.c:1367-1369), which a sampler's variable keeps
///   (`Sampler.relaxed`). Of anything else, a struct's member among them
///   (struct_member_decoration_cb, spirv_to_nir.c:1622-1626), it is
///   nothing to the V3D.
/// - **The width.** lower_tex_src's sampler_is_32b is the variable's
///   precision not medium (v3dv_pipeline.c:775-787). A sample takes its
///   sampler's entry in the map, which descriptor_map_add makes 32-bit
///   where any variable of that set and binding is (:516-556), and the
///   key carries (:1086-1093); a fetch, which has no sampler, takes its
///   own variable's (`compile.wideOf`).
/// - **The TMU's words.** P0 asks for the four words of a 32-bit return,
///   0xF, and P1 sets its output type of 32 bits (v3d_tex.c:240-331); a
///   comparison asks for its one word at either width, as Mesa's reads
///   one. A fetch writes P1 as a constant where it is 32-bit, as v3d
///   writes the sampler's parameter for it (:240-243, :313). The four
///   floats are the def as they come, packing_none (nir_lower_tex.c:
///   1179-1180), with no FMOV. The program's stream says the words
///   (`compile.Word.texture`'s bits), which the draw puts in P0 over the
///   texture state's (`_play`).
/// - **The fixed forms** stay 16-bit, as a mediump sampler is
///   (`tiling.parameter0`).
///
/// Mesa asks for the words a program reads (nir_def_components_read,
/// v3d_tex.c:253-255); facet still asks for them all.
///
/// Four host tests are new: of five glslc modules, a sampler
/// RelaxedPrecision compiling to the listing of before 1.239 word for
/// word, and the decoration moved onto the sample's result leaving it
/// four LDTMU, P0 0xF and P1's output bit; two variables of one set and
/// binding, one RelaxedPrecision, sampling as one unit of 32 bits, and a
/// fetch through the RelaxedPrecision one keeping its half-floats; a
/// RelaxedPrecision input attachment the fetch of half-floats it was,
/// and a member's decoration nothing; and P0 as a program's stream has
/// it (`tiling.parameter0Of`). 41 old compile tests are turned round to
/// four LDTMU, glslc's modules having no RelaxedPrecision. 4588 of the
/// 4591 pass, 3 skipped; of 12 mutants, all fail a test. FacetBoth
/// 1.87's "shipped fine texel" and "... mediump" read the texture's
/// texel times 61, its fractions, whole levels of a 32-bit float. On the
/// board FacetProbe passes 1088 of 1088; the first case is 0 of 230400
/// apart, the mediump one 62236, 4 at worst; five cases of filtered
/// samples come closer to the cores, "shipped bias, -1 to 1, levels
/// mixed" 3576 apart where it was 3660; the other 329 are as in 1.238.
/// 240: **A D24_UNORM_S8_UINT's stencil read as an input attachment on
/// the V3D, and sampled (docs/facet-vulkan10.md item 56, its last entry
/// left out, V3D-only).** v3dv's one format of a stencil is D24S8
/// (v3dvx_formats.c:209), its depth aspect read as DEPTH24_X8 and its
/// stencil aspect as the word re-read as R8G8B8A8_UINT under SWIZ_X001,
/// the byte below the depth its red (v3dv_image.c:781-800). Ported:
/// - **The compiler.** OpTypeInt keeps its signedness, and OpTypeImage
///   takes a sampled type of int beside float (`Sampler.whole`). The
///   result is a vector of the image's base type, as vtn asks
///   (spirv_to_nir.c:3566-3578), else `Error.Type`, and so is a
///   comparison of whole numbers; an integer storage image is refused.
/// - **The back end.** At 32 bits the words are the integers as they
///   are. At 16 bits each word holds two halves, unpacked as
///   nir_lower_tex's packing_16 does through nir_format_unpack_uint and
///   _sint (nir_lower_tex.c:1182-1205; nir_format_convert.c:57-96): the
///   low half shifted up 16 and back down, the high half down 16, SHR or
///   ASR by the sign; 16 is a uniform.
/// - **The texture.** `tiling.Texels.stencil`, texture type RGBA8UI, 101
///   (v3d_packet.xml:407), its channels (red, 0, 0, 1).
/// - **The view.** One of IMAGE_ASPECT_STENCIL alone says so
///   (`ImageView.stencil`), and the draw takes D24S8's stencil or its
///   depth by it (`_play.tmuConfiguration`).
/// - **The capability.** `sampled_word_stencil`, true on the V3D: the
///   format says SAMPLED_IMAGE, unfiltered, and CreateImage takes SAMPLED
///   and INPUT_ATTACHMENT on it. S8_UINT and D16_UNORM_S8_UINT, which
///   v3dv has not, stay refused there.
///
/// Still left out, V3D-only: textures of whole numbers other than the
/// stencil (`whole_textures`), and whole numbers out of the tile buffer
/// (`Error.Refused`).
///
/// Six host tests are new and one grows: three of five glslc modules
/// (the usubpassInput of the stencil, whole fetches at 32 and 16 bits
/// unsigned and signed, and the refusals: a result of the other sign, a
/// float image, a comparison of whole numbers, a whole tile input), the
/// stencil's texture, the format's SAMPLED_IMAGE on such a device,
/// CreateImage and the views of each plane and both on it, and the
/// input attachment on a device of a layout of its own, which asks
/// `_image.stencilSampled` where the format query has nothing to say.
/// 4597 of the 4600 pass, 3 skipped; of 14 mutants, all fail a test.
/// FacetProbe 1.63 checks D24S8 says SAMPLED_IMAGE wherever a depth is
/// sampled, and makes the image and a view of each plane. FacetBoth
/// 1.88's "shipped stencil input attachment" marks the stencil in a first
/// subpass and reads it through glslc's usubpassInput in the second, its
/// bits the colour mixed with the rectangle's. On the board FacetProbe
/// passes 1096 of 1096; the new case is 17 of 230400 apart, at the
/// triangles' edges, and the other 336 are as in 1.239.
/// 241: **A float storage image on the V3D, and its float textures
/// sampled as they lie (docs/facet-vulkan10.md item 57, V3D-only).**
/// v3dv keeps R16G16B16A16_SFLOAT, R32G32B32A32_SFLOAT and R32_SFLOAT in
/// their own formats and writes them through, and samples
/// B10G11R11_UFLOAT_PACK32 and E5B9G9R9_UFLOAT_PACK32 as they lie too
/// (v3dvx_formats.c:136, :142, :181, :200-201; v3dv_formats.c:188-202).
/// Ported:
/// - **The texture.** `Capabilities.kept_floats` is true on the V3D.
///   `tiling.Texels` has the five, of texture types 18, 31, 29, 19 and 20
///   under v3dv's swizzles. A texel of 8 bytes lies in a microtile of 4 x
///   2 and one of 16 in one of 2 x 2 (v3d_tiling.c:37-70), where the
///   tiling knew 1, 2 and 4 bytes alone. A clear writes the floats where
///   they lie.
/// - **The filter.** `Capabilities.filtered_float32`, false on the V3D:
///   RGBA32F and R32F are sampled unfiltered, as v3dv has them.
/// - **The compiler.** `spirv.ImageFormat` has Rgba32f, Rgba16f and R32f,
///   which the V3D's profile takes beside Rgba8, and each storage image
///   keeps its format (`compile.StorageFormat`). An Rgba16f load is two
///   words of halves, as an Rgba8 one; an Rgba32f or R32f one four 32-bit
///   words as they are (v3d_nir_lower_image_load_store.c:48-62,
///   :397-420). A store is packed as v3d71_nir_lower_image_store packs it
///   (:354-394): two VFPACK words of halves (nir_opt_algebraic.py:2295,
///   :2304), or the floats, trimmed to R32f's one.
/// - **The TMU.** For the 32-bit formats P0 asks for four words and P1
///   is output_type_32_bit, on a load and a store (v3d_tex.c:576-580,
///   :645-646).
/// - **The draw.** `_play.tmuConfiguration` gives the five formats their
///   texture states, reading the `Texels` of each from `tiling.texelsOf`,
///   where its own switch was.
///
/// Still left out, V3D-only: storage formats of
/// StorageImageExtendedFormats (R8, R11fG11fB10f, ...), and a load's words
/// cut to the channels read.
///
/// Nine host tests are new and two change: three glslc modules (an
/// Rgba16f store, an Rgba16f load into an Rgba32f store, an R32f load
/// and store) and a fragment load patched to Rgba32f through the back
/// end; the tiling of texels of 8 and 16 bytes, each format's `Texels`
/// and its bytes, and the five texture types; the float formats'
/// features where the floats are kept; and a float texture copied,
/// cleared and copied out on a device of the V3D's layout. The
/// profile's refused format is Rg32f, where it was Rgba32f, and the
/// cores' storage test checks they filter the 32-bit floats. 4608 of the
/// 4611 pass, 3 skipped. Of 22 mutants, 21 fail a host test; the one
/// left, `kept_floats` false on the V3D, is the board's.
///
/// FacetBoth 1.89 has "shipped float stored": colours written as floats
/// into an Rgba16f storage image and an R32f one, read back and written
/// again into an Rgba32f one, which the draw samples. FacetProbe 1.64
/// checks the filters, and asks a kept texture for at least its texels'
/// bytes, which the V3D rounds up to its page. On the board (package
/// f259, exec 1.46): FacetProbe 1105 of 1105; FacetBoth's 338 cases,
/// "shipped float stored" 0 of 230400 apart and the other 337 as in
/// 1.240, the four float textures among them now sampled in their own
/// types.
/// 242: **Textures of whole numbers on the V3D (docs/facet-vulkan10.md
/// item 56, V3D-only; item 40's format set).** The TMU reads the twenty
/// formats of them as v3dv has it read each, its own type of whole
/// numbers, R8I (96) to RGBA32UI (113), under SWIZ_X001, SWIZ_XY01 or
/// SWIZ_XYZW (v3dvx_formats.c:127-183, :193-194; v3d_packet.xml:402-421).
/// Ported:
/// - **The texture.** `Capabilities.whole_textures` is true on the V3D.
///   `tiling.Texels` has the eighteen types, an A8B8G8R8 word R8G8B8A8's
///   bytes, and `tiling.texelsOf` each format's. A clear on a device of
///   a layout of its own writes the numbers held to each channel
///   (`_transfer.wholeTexel`, the cores' arms of it made one function).
/// - **The limits.** sampledImageIntegerSampleCounts is the table's one
///   sample, and sampledImageStencilSampleCounts one, where the V3D said
///   0 of both: a D24_UNORM_S8_UINT's stencil is sampled since 1.240.
/// - Nothing in the sampler's state or the compiler changes: a border is
///   one of the TMU's three modes for whole numbers too
///   (v3dvx_device.c:210-228), and the programs took whole numbers at 16
///   or 32 bits since 1.239 and 1.240.
/// - **The fixed texture form over them.** The hand-written programs
///   read the TMU's two words of half-floats, which it does not hand
///   back of numbers: FacetProbe's two draws of a texture of RGBA8UI
///   through the form came back black on the board. Four programs are
///   new, Mesa's back end's of facet's own shader of the form over
///   unsigned and over signed numbers, into half-floats and into 32-bit
///   floats (`qpu.whole_texture_fragment` and the others, the shaders
///   `glslc_whole_texture` and `glslc_signed_texture`): four words of 32
///   bits, each UTOF or ITOF and held to 0 to 1 by fsat, the FMOV with
///   the SAT unpack (nir_to_vir.c:1865-1882), which is how the cores
///   hold one (`texture.wholeColor`). The draw picks one by the bound
///   texture's format (`_play.wholeProgram`, `tiling.Texels.signedWholes`)
///   and writes Mesa's stream for it, P0 of four words and P1 of 32-bit
///   ones (`compile.whole_texture_stream`); the form's own filter is
///   nearest over numbers. Their Shaders are written where the Hardware
///   keeps them (`driver.wholeStream`): made and handed back by value,
///   16 KiB each, they put 81 KiB on the opening task's stack, and the
///   first build halted the board as the V3D opened.
///
/// Still left out: a texture of whole numbers of four samples
/// (facet-wide, one sample on every device where v3dv says four); a
/// stencil of four sampled on the V3D; and the V3D's other fixed forms
/// over whole numbers - a layer of an array, a cube, a 3D texture, the
/// texture coloured, the shadow and the cut-out - which draw
/// `shader.missing` there rather than read numbers as half-floats
/// (V3D-only: the cores draw every form over them).
///
/// Four host tests are new and three grow: a glslc program of three
/// whole-number textures, two sampled and one fetched, through the back
/// end; the four fixed-form programs held to Mesa's, word for word, with
/// their streams; the eighteen texture types and swizzles, and which of
/// them are whole and signed; six formats copied, cleared, copied out and
/// blitted on a device of the V3D's layout; each format's `Texels` and
/// bytes; and the V3D's stencil of one sample in the limits test. 4613
/// of 4616 host tests pass, 3 skipped. Sixteen mutations: fifteen fail a
/// host test, and the one that leaves `whole_textures` false on the V3D
/// is FacetBoth's, its V3D side then refusing the textures. On the CM5,
/// with exec 1.46: FacetProbe 1110 of 1110; FacetBoth 1.90's 339 cases
/// the 338 before as they were, and "shipped whole numbers" 0 of 230400
/// apart, 1 at worst.
///
/// 243: **Whole numbers out of the tile buffer, and an image of them both
/// drawn and read back, on the V3D (docs/facet-vulkan10.md item 56,
/// V3D-only).** A subpass that reads an attachment of whole numbers it
/// draws into reads it as v3dv does, and the next subpass, or a draw
/// that samples it, reads it where the tiles stored it. Ported:
/// - **The program.** v3dv keys every target of whole numbers
///   f32_color_rb (v3dv_pipeline.c:1253-1256), and vir_emit_tlb_color_read
///   reads such a target a word a channel, TLB_TYPE_F32_COLOR and a
///   vector of four, nothing unpacked (nir_to_vir.c:2762-2771), which the
///   back end did for 32-bit floats since 1.237. The walk takes the key's
///   bits (`Tiles.words`), and refuses a read of whole numbers out of the
///   tiles only where the key says halves of that target, where until now
///   it refused every one.
/// - **The image.** CreateImage refused an image of the twenty-one that
///   is drawn and sampled, or read as an input attachment, on a device
///   that reads none of them back (`target_reads`). Of whole numbers, but
///   A2B10G10R10_UINT, it makes one where the device keeps a texture of
///   them (`whole_textures`): the V3D's TMU reads each where the tiles
///   stored it, the texture in its slice's own tiling as the store is
///   (v3dvx_cmd_buffer.c:364-406).
///
/// Still left out: the fourteen that are not whole numbers, drawn and
/// read back on the V3D, the TMU knowing no texture of most of them
/// (V3D-only); and A2B10G10R10_UINT read back (V3D-only).
///
/// Tests: one new and one grown. glslc's subpassLoad of a usubpassInput
/// the subpass draws into, keyed as v3dv keys it, is one configured TLBU
/// read and three TLB reads, nothing unpacked, and refused keyed for
/// halves; the next subpass's read is the TMU's fetch of four words. The
/// twenty are made drawn and read back where the device keeps whole
/// textures, and refused where it does not. 4614 of 4617 host tests
/// pass, 3 skipped. Mutations: seven of seven fail a host test.
///
/// On the CM5 (exec 1.46) FacetProbe passes 1110 of 1110. FacetBoth 1.91
/// runs 340 cases: the 339 before are as at 1.242, and the new "shipped
/// whole own" is 0 of 230400 apart. Its two programs are drawn under a
/// compiled vertex program of no varyings, the second reading the layer
/// (since 1.215).
///
/// 244: **A store and a load in a vertex program, on the V3D
/// (docs/facet-vulkan10.md item 57).** vertexPipelineStoresAndAtomics is
/// the V3D's, as v3dv says it (v3dv_device.c:359; facet-wide: the
/// feature hangs on a capability of its own, `vertex_stores`). Ported:
/// - **The programs.** A vertex program's store into a storage buffer,
///   its atomic and its storage image's load and store are taken, where
///   they were refused: v3dv runs the vertex shader in the binner's
///   coordinate program as well, and nothing in Mesa's back end takes a
///   store out of one, as Vulkan lets a vertex shader run more than once
///   a vertex. The walk's liveness keeps every store, atomic and barrier,
///   as nir_opt_dce's is_live keeps an intrinsic it may not eliminate
///   (nir_opt_dce.c:82-87): a vertex index or an attribute that a store
///   alone reads is read. Until then the VPM's row of it was left out,
///   and the back end stopped in `to_qpu` on a source it never set.
///   V3D-only.
/// - **The units.** Each of a vertex stage's two programs keeps its own
///   samplers (`VertexShader.samplers`), and the draw configures the TMU
///   of each from what is bound, as it does the fragment program's
///   (`_play.vertexUnits`), the vertex function running where one is not
///   bound. Until now a vertex program's units were given no texture: a
///   vertex program that sampled, which the back end took, read the
///   state at 0. V3D-only.
///
/// Still left out: a vertex program's stores where the draw rasterises
/// nothing - its rasterizer discarding, every face culled, or a sample
/// mask of none - which the V3D makes no program for and returns from,
/// where v3dv bins with neither face (v3dvx_cmd_buffer.c:2127-2141) and
/// its coordinate program stores (V3D-only); and a FacetBoth case of a
/// vertex program's texture or storage image (V3D-only).
///
/// 245: **A vertex stage's stores where the draw rasterises nothing
/// (docs/facet-vulkan10.md item 57).** A draw whose rasterizer discards,
/// whose every face is culled, or whose sample mask covers nothing runs
/// its vertex stage, which may store (vertexPipelineStoresAndAtomics on
/// the V3D, since 1.244). Ported:
/// - **The V3D.** Such a pipeline is made whole, as v3dv makes every
///   pipeline (`driver.nothingDrawn`). Its fragment program is the
///   program of no colour, copied into a block of its own as v3dv adds a
///   no-op fragment shader to a pipeline of none (v3dv_pipeline.c:
///   2616-2645), and its vertex stage is compiled where it can be. Its
///   draw bins with neither face, as v3dv's under a discarding
///   rasterizer (v3dv_pipeline.c:3118-3123, v3dvx_cmd_buffer.c:
///   2127-2141), so the binner's coordinate program runs and stores, and
///   nothing is rasterised. A clip window of no size and a pipeline of no
///   viewport do not stop it (v3dv_cmd_buffer.c:2249-2250, :2309-2320).
///   It still returns where the compiled programs write nothing, which is
///   exact: no statistics on this device. A masked draw is binned with
///   neither face too, where v3dv keeps the faces and lets the mask drop
///   each sample; in a frame of one v3dv reads no mask
///   (v3dv_pipeline.c:2903-2913). V3D-only.
/// - **The cores.** The vertex function runs, and nothing it made is
///   set up, as llvmpipe's draw module shades the vertices and its setup
///   drops each primitive (`triangle_noop`, lp_setup_tri.c:1241-1246;
///   lp_setup_line.c:743, lp_setup_point.c:626). Their
///   vertexPipelineStoresAndAtomics stays false. Facet-wide.
///
/// 246: **The size of a storage cube (docs/facet-vulkan10.md item 57).**
/// A storage cube is its faces' layers in the walk, as a cube of an
/// array and a 2D array are, and until now a size of two integers or of
/// three was taken of any of them. The walk keeps a cube's own Dim and
/// Arrayed (`compile.Sampler.storage_cube`), as vtn keeps them on the
/// image_size and sizes it by the result (spirv_to_nir.c:4034-4035,
/// :4172-4177). A cube's size is two integers, its width and height. A
/// cube of an array's and a 2D array's is three, the third the array's
/// size, which the draw answers as the view's cubes or its layers
/// (ntq_emit_image_size, nir_to_vir.c:2653-2679; v3dv_uniforms.c:
/// 402-407). A size of the other count is refused, as a 3D image's of
/// two has been since 1.219. V3D-only.
///
/// 247: **Storage images of whole numbers (docs/facet-vulkan10.md item
/// 57).** Until now a storage image of a format of whole numbers was
/// refused, and SPIR-V's ImageFormat named none. The eight of no
/// capability but Shader are taken now: Rgba8ui, Rgba8i, Rgba16ui,
/// Rgba16i, Rgba32ui, Rgba32i, R32ui and R32i (`spirv.ImageFormat`,
/// `compile.StorageFormat`), which the V3D keeps as they lie
/// (v3dvx_formats.c:133-144, :182-183). The Sampled Type has to be of the
/// format's sign, and a read's result too. Ported from
/// v3d_nir_lower_image_load_store.c:
/// - **A read** of a format of 32 bits a channel returns its words as
///   they are, under P1's 32-bit output (:402-403). One of 8 or 16 bits
///   returns two words of four halves, which nir_format_unpack_uint, or
///   _sint where they are signed, takes out by shifts (:408-411;
///   nir_format_convert.c:57-96).
/// - **A write** packs as pack_xbit packs one of no conversion
///   (:241-274). A byte a channel takes pack_8bit's two VPACKs and a
///   V8PACK (:153-195), and 16 bits signed pack_16bit's VPACKs
///   (:197-239). 16 bits unsigned is a shift and an OR (pack_bits,
///   :69-98). 32 bits a channel stores its words as they are
///   (:375-379).
///
/// The V3D's VPACK is a new step of the walk (`Integer.pack_2x16`,
/// pack_2x32_to_2x16_v3d, nir_opcodes.py:1800-1805; nir_to_vir.c:
/// 1813-1815). V3D-only, but for the ImageFormat values, which are
/// facet-wide.
///
/// Still left out: the formats of StorageImageExtendedFormats
/// (shaderStorageImageExtendedFormats, v3dv_device.c:363), V3D-only; and
/// R8G8B8A8_SNORM, Rgba8Snorm's format, which has no image features at
/// all though Vulkan asks for STORAGE_IMAGE of it, facet-wide.
///
/// 248: **Storage images of StorageImageExtendedFormats on the V3D
/// (docs/facet-vulkan10.md item 57).** The V3D's profile takes that
/// capability, and twelve of its formats: those whose texels the TMU
/// keeps as they lie on this device, R8 (`tiling.Texels.r8`),
/// R11fG11fB10f (`rg11b10f`), and the whole numbers of one channel and
/// two, of 8, 16 and 32 bits (R8ui to Rg32i; `can.whole_textures`).
/// v3dv keeps them as R8, R11F_G11F_B10F and R8I to RG32UI
/// (v3dvx_formats.c:155-156, :161-162, :165-166, :169, :172-173,
/// :178-179, :201). A read is 1.247's: words of halves, or 32-bit words for the
/// Rg32s. A write packs as v3d71_nir_lower_image_store packs, the
/// vector trimmed to the format's channels (:364-365):
/// - **R8**: pack_8bit of one channel of 0 to 1, a VFPACK of the channel
///   twice, VFTOUNORM8, and V8PACK of the pair twice (:153-195).
/// - **The whole numbers**: pack_xbit (:241-274). R8ui's, R16ui's and
///   R16i's channel goes as it is, and R8i's masked to its byte
///   (pack_bits, :69-98; pack_16bit, :197-239). Rg8ui and Rg8i take a
///   VPACK and V8PACK, Rg16ui a shift and an OR, Rg16i a VPACK, and the
///   Rg32s their two words.
/// - **R11fG11fB10f**: pack_11f11f10f (:110-119). The first two are a
///   VFPACK, the third with any half another, and the pair a V11FPACK.
///   The half Mesa leaves undefined is the third again here.
///
/// V11FPACK is a new step (`Integer.pack_11f11f10f`):
/// pack_32_to_r11g11b10_v3d (nir_opcodes.py:1792-1799; nir_to_vir.c:
/// 1817-1819). It folds as nir_constant_expressions folds it, through
/// f32_to_uf11 and f32_to_uf10 (nir_constant_expressions.py:321-337;
/// format_r11g11b10f.h:55-128, :164-237, `smallFloatOf`). V3D-only, but
/// the SDK's spirv.ImageFormat values and Capability, which are
/// facet-wide.
///
/// Still left out: the other eleven of the capability's formats, whose
/// texels the V3D keeps unpacked to 8 bits a channel or not at all: R16,
/// Rg16, Rgba16, Rg8, the five snorms, R16f, Rg16f, Rg32f, Rgb10A2 and
/// Rgb10a2ui. shaderStorageImageExtendedFormats asks for them all, and
/// stays false (v3dv_device.c:363). V3D-only.
///
/// 249: **The words a read of a texel asks for (docs/facet-vulkan10.md
/// item 57).** Until now the TMU handed back every word of a texel,
/// whatever the program read of it: both words of halves, or four of
/// 32 bits. Now P0 asks for those of the floats something live reads, as
/// nir_def_components_read finds them once nir_opt_dce is done
/// (`compile.liveFloats`, which counts a fragment program's colours too):
/// - **A sample** asks for the mask of its words read
///   (v3d_tex.c:253-255): of 32 bits a float each; of halves, red and
///   green in the first word, blue and alpha in the second
///   (lower_tex_packing, nir_lower_tex.c:1157-1196). A sample of its
///   alpha alone asks for the fourth word alone (`to_vir.sampleWords`).
/// - **A load** asks for its words up to the last read
///   (return_channels_required, v3d_tex.c:531-561, :586-590;
///   `to_vir.loadWords`). An Rgba32f load of blue alone asks for three.
///
/// The LDTMUs and the flush are of those words, and `ldtmu_count` is the
/// mask, as Mesa's is (:386, :652). A word not asked for leaves its
/// floats undefined, as an attribute float nir_opt_dce took out is. The
/// stream's check takes any such mask. V3D-only.
///
/// 250: **Loads of an image nothing writes are CAN_REORDER
/// (docs/facet-vulkan10.md item 57).** Until now no image_load was taken
/// for another. nir_opt_access's update_access makes a load
/// ACCESS_CAN_REORDER where the program does not write its memory: the
/// image's variable is decorated NonWritable, or the program writes no
/// image at all, which it counts apart from buffers
/// (nir_opt_access.c:107-109, :247-297; `compile.reorders`). nir_opt_cse
/// then takes such a load for an earlier one of the same image and
/// coordinate (nir_instr_set.c:74), across a store to another image, and
/// the walk's copy propagation finds the two one value (`oneValue`). No
/// load is ACCESS_VOLATILE and no program uses fragment shader
/// interlock: the walk refuses both. nir_opt_gcm, which would move such
/// a load too, is not ported, as before, and v3d does not ask nir_opt_sink
/// or nir_opt_move to move image loads (nir_to_vir.c:2364-2367,
/// vir.c:2147-2149). V3D-only.
///
/// 251: **A texture's own channels on the V3D (docs/facet-vulkan10.md
/// item 57).** R8G8_UNORM, R16_UNORM, R16G16_UNORM and
/// R16G16B16A16_UNORM, which the V3D refused until now
/// (`can.wide_channels` false), are kept as they lie and the TMU reads
/// each as its own type, RG8 (2), R16 (10), RG16 (12) and RGBA16 (14),
/// under SWIZ_XY01, SWIZ_X001 and SWIZ_XYZW, as v3dv has them
/// (v3dvx_formats.c:137, :152, :158, :175; `tiling.Texels`). A clear
/// writes each channel held to 0 to 1 at its width, and a copy, a blit
/// and a function on the cores read the bytes where the tiling put them.
/// The four are storage formats of StorageImageExtendedFormats as well:
/// Rgba16, Rg16 and R16 are return_32 (v3d_nir_lower_image_load_store.c:
/// 48-62), read as 32-bit floats and written as pack_16bit writes them
/// with TO_UNORM, each channel an FTOUNORM16 and each pair a VPACK
/// (:197-239); Rg8 is read as two halves and written as pack_8bit writes
/// it, VFPACK, VFTOUNORM8 and V8PACK (:153-195). FTOUNORM16 is a new step
/// of the walk (`Integer.unorm_16`, f2unorm_16_v3d, nir_to_vir.c:
/// 1845-1848), folded as pack_unorm_1x16 (nir_constant_expressions.py:
/// 239-252). The SDK's `spirv.ImageFormat` names the four. V3D-only.
///
/// 252: **The floats of one channel and two as images (docs/
/// facet-vulkan10.md items 37 and 57).** R16_SFLOAT, R16G16_SFLOAT and
/// R32G32_SFLOAT were a texel buffer and a colour attachment alone. They
/// are textures now on both devices, kept as their floats where the
/// device keeps floats (`can.kept_floats`): `texture.Format.r16f`,
/// `rg16f` and `rg32f`, read as (red, 0, 0, 1) and (red, green, 0, 1), a
/// sample holding each to 0 to 1 and rounding it to 8 bits, and
/// `partsAt` and `setParts` the floats themselves. They say SAMPLED_IMAGE,
/// BLIT_SRC and TRANSFER_DST, FILTER_LINEAR but for the two floats on the
/// V3D (as v3dv's RG32F, v3dvx_formats.c:164), and STORAGE_IMAGE. On the
/// V3D the TMU reads them as R16F (16), RG16F (17) and RG32F (30) under
/// SWIZ_X001 and SWIZ_XY01 (v3dvx_formats.c:177, :160, :164;
/// `tiling.Texels`), and a program stores an R16f's half as a VFPACK with
/// 0 and an Rg16f's two as one (nir_format_float_to_half,
/// nir_format_convert.c:346-353; nir_opt_algebraic.py:2295, :2304), and
/// an Rg32f's two floats as they are, return_32 (v3d_nir_lower_image_load_
/// store.c:48-62, :375-379). The SDK's `spirv.ImageFormat` names the
/// three. Facet-wide.
///
/// 253: **The signed channels as images (docs/facet-vulkan10.md items 37
/// and 57).** R8_SNORM, R8G8_SNORM, R8G8B8A8_SNORM, A8B8G8R8_SNORM_PACK32,
/// R16_SNORM, R16G16_SNORM and R16G16B16A16_SNORM were a texel buffer
/// alone. They are textures now on both devices, kept as they lie where
/// the device keeps its channels (`can.wide_channels`):
/// `texture.Format.r8sn`, `rg8sn`, `rgba8sn`, `r16sn`, `rg16sn` and
/// `rgba16sn`, an A8B8G8R8 word R8G8B8A8's bytes. `partsAt` reads a
/// channel as its number over 127 or 32767, -128 and -32768 as -1;
/// `setParts` writes the nearest number of the float held to -1 to 1, a
/// NaN 0; `wholesAt` and `setWholes` take the numbers as they are; and a
/// sample's colour is 0 below 0. They say SAMPLED_IMAGE, FILTER_LINEAR,
/// BLIT_SRC, TRANSFER_SRC and TRANSFER_DST, and STORAGE_IMAGE: v3dv's
/// seven, each filterable (v3dvx_formats.c:132, :138, :154, :159, :171,
/// :176, :192). On the V3D the TMU reads them as R8_SNORM (1) to
/// RGBA16_SNORM (15) (v3d_packet.xml:334-348; `tiling.Texels`), and a
/// program stores them as v3d71_nir_lower_image_store does with TO_SNORM
/// (v3d_nir_lower_image_load_store.c:242-274): the 8-bit ones a VFPACK,
/// VFTOSNORM8 and V8PACK (:153-195), the 16-bit ones an FTOSNORM16 a
/// channel and a VPACK a pair (:197-239), two new steps of the walk
/// (`Integer.pack_snorm_8` and `snorm_16`; nir_to_vir.c:1833-1835,
/// :1850-1853). A constant's VFTOSNORM8 is folded as
/// pack_2x16_to_snorm_2x8_v3d is (nir_opcodes.py:1829-1830), but each
/// byte kept to its own half, where Mesa's fold lets a negative low one
/// fill the high half with ones. The SDK's `spirv.ImageFormat` names the
/// six. Facet-wide.
///
/// 254: **The 2-10-10-10 words as images, and
/// shaderStorageImageExtendedFormats (docs/facet-vulkan10.md items 34,
/// 37 and 57).** A2B10G10R10_UNORM_PACK32 was a texel buffer and a
/// colour attachment, and A2B10G10R10_UINT_PACK32 a texel buffer and an
/// attachment of whole numbers. They are textures now on both devices:
/// `texture.Format.rgb10a2`, kept where the device keeps its channels
/// (`can.wide_channels`), and `rgb10a2u`, kept where it keeps whole
/// numbers (`can.whole_textures`), a word a texel, red in its low 10
/// bits and the alpha in its top 2. `partsAt` reads the first's channels
/// over 1023 and its alpha over 3, `setParts` writes the nearest of each
/// float held to 0 to 1, and a sample's colour is the nearest of 255
/// times each; the second's numbers are read and written as they are,
/// held to 1023 and to 3. The first says SAMPLED_IMAGE, FILTER_LINEAR,
/// BLIT_SRC, TRANSFER_SRC, TRANSFER_DST and STORAGE_IMAGE beside its
/// attachment's, the second the same unfiltered, as v3dv's RGB10_A2 and
/// RGB10_A2UI (v3dvx_formats.c:196-197). On the V3D the TMU reads them as
/// RGB10_A2 (9) and RGB10_A2UI (114) (v3d_packet.xml:342, :422;
/// `tiling.Texels`). A program reads either as two words of halves,
/// neither being return_32 (v3d_nir_lower_image_load_store.c:48-62,
/// :397-420), and stores them as v3d71_nir_lower_image_store does
/// (:371-374): pack_r10g10b10a2_unorm's VFPACK of each pair, VFTOUNORM10LO
/// of red and green, VFTOUNORM10HI of blue and the alpha and V10PACK of
/// the two (:132-144), and pack_r10g10b10a2_uint's VPACK of each pair and
/// V10PACK (:121-130), three new steps of the walk
/// (`Integer.pack_unorm_10`, `pack_unorm_10_2` and `pack_10_10_10_2`;
/// nir_to_vir.c:1821-1823, :1837-1843). A constant's VFTOUNORM10LO and HI
/// are folded as the 10 and 2 bits the instructions make, where Mesa
/// multiplies halves by the denormal halves 0x03ff and 0x0003
/// (nir_constant_expressions.py:400-413) and makes no such numbers. With
/// these the V3D's profile takes every format of
/// StorageImageExtendedFormats, and that feature is true there
/// (`can.storage_extended_formats`, as v3dv_device.c:363). The SDK's
/// `spirv.ImageFormat` names Rgb10A2 and Rgb10a2ui. On the cores, which
/// read back what they draw, an A2B10G10R10_UNORM_PACK32 or _UINT image
/// is made both drawn into and sampled; the V3D refuses that of each, its
/// TMU not reading what its tiles stored of them. The V3D's capabilities
/// are a file of their own now (driver/v3d/capabilities.zig), which a
/// host test reads. The textures are facet-wide, the storage formats and
/// the feature V3D-only.
///
/// 255: **Robust access in a compiled program (docs/facet-vulkan10.md
/// item 57).** A device made with robustBufferAccess keeps it
/// (`Device.robust_buffer_access`), as vk_device keeps its pipelines'
/// robustness (vk_device.c:135-145, :299-302), and the V3D keys each
/// compiled program by it, its uniform and storage buffers both
/// (`compile.Robust`; pipeline_populate_v3d_key,
/// v3dv_pipeline.c:1123-1126). A keyed program's accesses are held to
/// the ranges bound, as nir_lower_robust_access holds them (vir.c:
/// 2025-2039): a load_ubo's or a load_ssbo's offset 0 where its last
/// byte is at or past the range (rewrite_offset,
/// nir_lower_robust_access.c:44-59), a uniform buffer's at a constant
/// offset too, which (('bcsel', a, b, b), b) leaves at 0 where it is 0;
/// and a store_ssbo or an atomic in a branch of whether its last byte is
/// short of it, an atomic's value the phi of what it gave and 0
/// (predicate_offset and wrap_in_if, :66-111). The range is a new step,
/// `Tag.buffer_size`, which the back end reads as QUNIFORM_GET_UBO_SIZE
/// or QUNIFORM_GET_SSBO_SIZE of the slot (nir_to_vir.c:3685-3695), taken
/// for another of the same slot as nir_opt_cse takes a get_*_size, which
/// are CAN_REORDER (nir_intrinsics.py:488-491), and never speculated
/// (nir_opt_peephole_select.c:235-236); the player writes the
/// descriptor's range there (write_ubo_ssbo_uniforms,
/// v3dv_uniforms.c:299-302). A program keyed so reaches nothing the draw
/// must hold it to (`reachOf`). A program keeps up to 64 selections now
/// (`compile.most_kept`), where it kept 8: each store of a robust one is
/// one. The back end's branches hold one more than a module may nest,
/// for a guard in the deepest, and a body computes up to 512 values
/// (`most_steps`), where it did 256, which FacetBoth's "shipped branches"
/// came to more than on the way, robust. Images are not held: v3dv keys
/// them by robustImageAccess, which is no feature of Vulkan 1.0.
/// FacetBoth 1.105's ROBUST makes both devices with the feature and runs
/// three cases that reach past their ranges: a compute program's read,
/// atomic and stores, a fragment program's reads and a vertex program's.
/// V3D-only: the cores' functions are held to their ranges whatever the
/// device was made with.
///
/// 256: **A vector operation of a vector partly constant, scalarized and
/// folded (docs/facet-vulkan10.md item 57).** A float or integer
/// operation of a vector, one of whose floats has constant operands and
/// another not, is an operation of each float (`compile.channelsOf`), as
/// nir_lower_alu_to_scalar makes it (preprocess_nir,
/// v3dv_pipeline.c:404; v3d_optimize_nir, nir_to_vir.c:2259): each float
/// of constants the constant nir_opt_constant_folding makes of it
/// (:2281), and the vector the vec of them. Where no float folds the
/// operation stays whole, as before, which is not Mesa's, and the SFU's
/// functions are not folded. OpVectorTimesScalar is vtn's
/// fmul (vtn_alu.c:885-888) through `binary` now, and
/// nir_normalize_cubemap_coords' operations are folded likewise.
/// FacetBoth's `vec4(red, green, 128.0, 255.0) / 255.0` is two
/// multiplications, its blue and alpha the constant word the Rgba8 store
/// packs: "shipped stored" is 29 instructions where it was 30, and
/// "shipped drawn stored" 28 where it was 29. A vector made partly
/// constant by a rule in the loop of passes still stays whole
/// (`Order.fold`). V3D-only.
///
/// 257: **A view of an image of four samples kept in quads, read where
/// the device keeps each sample (docs/facet-vulkan10.md item 57).** A
/// view's texture of such an image is placed by the device too
/// (`_image.deviceTexels`), as one of one sample is since 1.217, each
/// sample's texel where the device keeps it in the pixel's quad: the
/// V3D's at (2x + (s & 1), 2y + (s >> 1)), as v3d's compiler fetches one
/// (v3d_nir_lower_txf_ms.c:46-51). `texture.Texture` holds the sample
/// its `place` is asked for (`sample`), which `sampleOf` sets where the
/// device places the texels rather than moving the memory, and
/// `texelPlace` hands it to the device: `Ops.texture_offset` takes the
/// sample as a parameter, so no copy of the image is made a texel (a
/// plane's own `Image.sample` for a copy's). So a function
/// run on the cores beside the V3D fetches each sample where the V3D's
/// pass stored it; until then all four read the library's rows, one
/// place, out of the V3D's tiles. `Texture` is 4 bytes longer, an SDK
/// struct. FacetBoth 1.106's "four samples fetched by a function" reads
/// them so. Facet-wide.
///
/// 258: **The fast samplers read only a texture they can
/// (docs/facet-vulkan10.md item 57).** `Texture.fastFor(sampling)` says
/// whether `texture.sample`, `sampleAt` and the fixed forms' quads read a
/// texture: of the sampling's format, in the library's blocks - not in
/// rows, not placed by its device, not swizzled. Any other is read
/// through `sampleLayer`, as llvmpipe takes its linear path only where
/// `lp_linear_check_sampler` passes (lp_linear_sampler.c:887-927) and
/// `lp_linear_init_sampler` does not turn the texture down
/// (lp_linear_sampler.c:688-692), and shades the rest the general way
/// (lp_rast_linear.c:111-118). `shader.textured` asks it, which adds the
/// place to the format, rows and swizzle it asked: a view of a B8G8R8A8
/// image the V3D lays out is `.argb8888`, a fast format, with no pitch.
/// The raster pipeline asks it too, and refuses such a texture as it
/// refused one of another format. FacetBoth 1.107's "texture sampled by
/// a function" asks it in a compute function the cores run beside the
/// V3D. Facet-wide.
///
/// 259: **CreateImage built where it is kept (docs/facet-vulkan10.md
/// item 57).** `_image.shapeOf`, `shapeFor` and `laidOut` build the
/// `Image` in one the caller gives rather than return a `?Image`, and
/// `texelsIn`, `planeIn` and `levelsIn` its texture, over the new
/// `texture.Texture.initIn` and `linearByIn`. CreateImage makes the image
/// in the object it allocated, and frees it for an image it refuses; the
/// format query makes its four shapes in one image of its own. On the
/// CM5's build CreateImage takes 1152 bytes of the caller's stack, where
/// it took 15760, and GetPhysicalDeviceImageFormatProperties 2368, where
/// it took 18208: a command has 32 KiB. Facet-wide.
///
/// 260: **E5B9G9R9 is not written through.** E5B9G9R9_UFLOAT_PACK32 says
/// neither STORAGE_IMAGE nor STORAGE_TEXEL_BUFFER, on either device, as
/// neither lavapipe nor v3dv writes one (lp_screen.c:579-633,
/// v3dv_formats.c:188-202, :330-333): sampled, filtered, copied and a
/// uniform texel buffer, as lavapipe has it. A storage image of it is
/// refused, and CreateBufferView holds each texel usage of its buffer to
/// the format's own feature (VUID-VkBufferViewCreateInfo-format-08778,
/// -format-08779). Facet-wide.
///
/// 261: **CreateImageView built where it is kept.** The view's texture is
/// built in the view's object, as 1.259 builds an image's:
/// `_image.levelsFromIn` over the new `texture.Texture.fromIn`,
/// `rowLevelsIn`, `depthPlaneIn` and `readAsIn`, where `levelsFrom`,
/// `rowLevels`, `depthPlane` and `readAs` returned a texture by value.
/// On the CM5's build CreateImageView takes 896 bytes of the caller's
/// stack, where it took 9648. Facet-wide.
///
/// 262: **A vector made partly constant in the V3D's loop of passes is
/// split there, and an integer operation of constants folded there**
/// (docs/facet-vulkan10.md item 57). `Order.scalarize` is
/// nir_lower_alu_to_scalar at the start of each round (nir_to_vir.c:2259)
/// for a vector a rule has made partly constant, as
/// (('imul', a, 0), 0) does (nir_opt_algebraic.py:287), and `Order.fold`
/// folds integers as nir_opt_constant_folding does (:2281), where it
/// folded floats alone. glslc_partly_in_loop's first two pairs are an
/// operation of one float each, and its third a constant: 24 instructions
/// where there were 32. V3D-only.
///
/// 263: **textureSize and textureSamples of an image of four**
/// (docs/facet-vulkan10.md item 61). OpImageQuerySize of a sampled image
/// of four is a `texture_size` at level 0, vtn's txs of no level
/// (spirv_to_nir.c:3098-3108), and OpImageQuerySamples a
/// `texture_samples`, QUNIFORM_TEXTURE_SAMPLES (nir_to_vir.c:976-978),
/// which the V3D's draw answers with the image's samples
/// (v3dv_uniforms.c:410-412). The front end refused both until then.
/// Facet-wide.
///
/// 264: **32 KiB of shared memory a workgroup** (docs/facet-vulkan10.md
/// item 60), maxComputeSharedMemorySize as v3dv's
/// (V3D_MAX_COMPUTE_SHARED_MEMORY_SIZE, v3d_limits.h:79) and llvmpipe's
/// (lp_screen.c:177) are; it was 16 KiB, the least Vulkan allows.
/// Facet-wide.
///
/// 265: **alpha to one** (docs/facet-vulkan10.md item 61), the feature
/// on both devices as v3dv (v3dv_device.c:347) and lavapipe
/// (lvp_device.c:461) have it. The cores store 1.0 into each colour's
/// alpha after alpha to coverage, as llvmpipe does
/// (lp_state_fs.c:1216-1230); the V3D's compiled program writes the
/// constant into the TLB, as v3dv keys it (v3dv_pipeline.c:1326,
/// nir_to_vir.c:2004-2005). Facet-wide.
///
/// 266: **textureProj** (docs/facet-vulkan10.md item 59), SPIR-V's four
/// OpImageSampleProj* of Vulkan 1.0's Shader capability, which the
/// V3D's profile refused. vtn takes the coordinate's float past those the
/// image names as the projector (spirv_to_nir.c:3328-3340), of a 2D or a
/// 3D image of no array (:3039-3067); v3d lowers every one
/// (`lower_txp = ~0`, vir.c:807) as project_src does
/// (nir_lower_tex.c:53-109): the frcp of q, and the place and a Dref's
/// reference times it, before the sample. Facet-wide: the profile
/// refused it whatever the device.
///
/// 267: **derivatives** (docs/facet-vulkan10.md item 59), OpDPdx, OpDPdy
/// and OpFwidth, and their Fine and Coarse forms of DerivativeControl,
/// which the V3D's profile refused. vtn makes each a ddx or a ddy of its
/// form, and fwidth the fadd of their fabs (vtn_alu.c:627-655), one of
/// each float (`scalarize_ddx`, v3dv_pipeline.c:220); ntq makes every
/// form FDX or FDY (nir_to_vir.c:4114-4127). The helper lanes are kept
/// for what a derivative reads (nir_opt_load_skip_helpers.c:28-32), one
/// of a constant is 0 (nir_opt_constant_folding.c:336-352), and an arm's
/// is let through uncounted where the limit is not 0
/// (nir_opt_peephole_select.c:63, :197-211). Facet-wide.
///
/// 268: **textureGather** (docs/facet-vulkan10.md item 59),
/// OpImageGather and OpImageDrefGather of Vulkan 1.0's Shader
/// capability, which the V3D's profile refused: vtn's tg4
/// (spirv_to_nir.c:3079-3087), its Component a constant (:3359-3363),
/// of a 2D image, a cube or an array of either, with a ConstOffset. The
/// TMU gathers in P2's gather mode, of the component, the automatic
/// level disabled (v3d_tex.c:261-264), and lower_tg4_broadcom_swizzle
/// puts its four in Vulkan's order (nir_lower_tex.c:1087-1097). The V3D
/// says -8 and 7 for the gather offsets, as v3dv does
/// (v3dv_device.c:1171-1172). The cores' `texture.gatherBy` is
/// llvmpipe's gather (lp_bld_sample_soa.c:1715-1765), for FacetBoth.
/// Facet-wide: the profile refused it whatever the device.
///
/// 269: **textureQueryLod** (docs/facet-vulkan10.md item 59),
/// OpImageQueryLod of Vulkan 1.0's ImageQuery capability, which the V3D's
/// profile refused: vtn's lod (spirv_to_nir.c:3110-3116), at the image's
/// floats but a layer (:3279-3283), of a 2D or a 3D image, a cube or an
/// array of a 2D image or of cubes. The TMU answers it of P2's lod_query
/// (v3d_tex.c:265), and writes TMUI the coordinate's last float of an
/// array (:122-127, :211-213); lower_tex_packing unpacks its two as
/// half-floats where the sampler's are (nir_lower_tex.c:1182-1194). Its
/// coordinate needs the helper lanes (nir.c:3637-3649). The cores'
/// `texture.lodBy` is llvmpipe's LODQ (lp_bld_sample_soa.c:3705-3718), for
/// FacetBoth. Facet-wide: the profile refused it whatever the device.
///
/// 270: **1D images** (docs/facet-vulkan10.md item 59), Dim 1D of the
/// Sampled1D and Image1D capabilities, and a module that declares Matrix,
/// all of which Vulkan 1.0 asks of every device and the V3D's profile
/// refused. A 1D image is sampled and written as the 2D image one row
/// high facet lays it out as (1.86): its coordinate made a 2D image's as
/// nir_lower_tex's lower_1d makes it (nir_lower_tex.c:209-276), a 0.5
/// after its one float, a 0 for a fetch and a storage image's texel,
/// and an array's layer after that, after the projection (:1664,
/// :1690); its offset and derivatives padded with a 0; its size the 2D
/// image's first integer and an array's layers. v3d samples a 1D image
/// as one (v3d_tex.c:107-120, :449-452), of the raster layout v3dv gives
/// it (v3dv_image.c:476-479), which facet's V3D does not keep
/// (*V3D-only*). Facet-wide: the profile refused it whatever the device.
///
/// 271: **texel buffers on the V3D** (docs/facet-vulkan10.md item 59),
/// Dim Buffer of the SampledBuffer and ImageBuffer capabilities, which
/// Vulkan 1.0 asks of every device and the V3D's profile refused. A
/// texel buffer is read by the TMU's 1D lookup, S alone, a fetch's level
/// of 0 to TMUB (nir_lower_tex.c:1849-1858; v3d_tex.c:100-113,
/// :137-141, :211-213), and written at x alone, the arm of
/// GLSL_SAMPLER_DIM_BUF writing no T (:453-454); its size is the view's
/// count. The draw
/// gives the TMU v3dv's state of a buffer view (v3dvx_image.c:178-233):
/// raster, its count a width of 28 bits, sRGB through the transfer
/// function. The V3D's minTexelBufferOffsetAlignment is 64, v3dv's
/// (v3dv_device.c:1166), and a buffer of texel usage is aligned to the
/// device's. The three formats of three channels of 32 bits are no texel
/// buffer's on the V3D, its TMU having no type of them, as v3dv makes
/// none (v3dvx_formats.c:147-149); sRGB, 565 and E5B9G9R9 ones, which
/// v3dv makes none of either, the TMU reads as textures of them are.
///
/// 272: **what computes nothing, and the values of no computation**
/// (docs/facet-vulkan10.md item 59), which a Vulkan 1.0 module may hold
/// and the V3D's profile refused. `spirv.Reader` steps over OpNop, OpLine
/// and OpNoLine wherever they stand, as vtn_foreach_instruction does
/// (spirv_to_nir.c:800-813), each held to its word count. OpString,
/// OpSourceContinued and OpExtension are read and kept by nothing
/// (:5026-5036). A decoration group's decorations are each of its
/// targets', of OpGroupMemberDecorate the member it names, and none the
/// group's own id's (vtn_handle_decoration, :1149-1231). OpConstantNull is the
/// zeros of its float, integer or vector (vtn_null_constant,
/// vtn_constants.c:13-24), and OpUndef the same, as v3d leaves an undef
/// after nir_lower_undef_to_zero (nir_to_vir.c:2353); nir_opt_undef's
/// folds before it are not ported (*V3D-only*). OpCopyObject is the
/// value it copies (vtn_copy_value, spirv_to_nir.c:4774-4776); a copy of
/// a pointer, an image or a sampler is refused, and a null or undefined
/// bool, matrix, array or struct (facet-wide).
///
/// 273: **bool constants** (docs/facet-vulkan10.md item 59),
/// OpConstantTrue and OpConstantFalse, which the V3D's profile refused.
/// Each is a load_const of one bit (vtn_constants.c:514-532), ~0 or 0
/// once nir_lower_bool_to_int32 runs (vir.c:2104), a uniform of its value
/// (ntq_emit_load_const, nir_to_vir.c:2640-2651); a null or undefined
/// bool is false. A selection on a bool Mesa's passes make a constant is
/// nir_opt_dead_cf's (opt_constant_if, nir_opt_dead_cf.c:72-112): the arm
/// not taken is not read, the phis are the arm taken's, and it takes no
/// part in nir_opt_collapse_if; a pixel dropped in the arm taken is
/// dropped always, SETMSF under no condition (nir_to_vir.c:3815-3831).
/// nir_opt_algebraic.py's rules of a bool constant (:985-990,
/// :1725-1730, :1927-1934) and nir_opt_constant_folding's bools of
/// constants and terminate_if of one (:268-289) are `Order`'s. A loop
/// whose test is a bool constant is still refused (facet-wide).
///
/// 274: **specialization constants** (docs/facet-vulkan10.md item 5),
/// honoured where a stage's SPIR-V is compiled, refused since 1.80. The
/// pipeline layer holds each stage's SpecializationInfo to Vulkan's valid
/// usage, `error_validation_failed` on every device: an entry past the
/// data (VUID-VkSpecializationInfo-offset-00773, -pMapEntries-00774), two
/// of one id (-constantID-04911), entries or data missing where counted.
/// The V3D reads them as vk_spec_info_to_nir_spirv hands them to vtn
/// (vk_util.c:86-115): the first entry of a SpecId with any bytes, copied
/// over the constant's own value (spec_constant_decoration_cb,
/// vtn_constants.c:80-101), a bool true where its word is not 0
/// (:514-532). OpSpecConstant, OpSpecConstantTrue, OpSpecConstantFalse
/// and OpSpecConstantComposite are then the constants of those values
/// (:535-639), and an OpSpecConstantOp the constant its operation comes
/// to (vtn_handle_spec_constant_op, :158-504), its opcode itself a SpecId's
/// where one names it (:162-164): the integer arithmetic, NIR's rules of
/// a division by 0 and of the least integer by -1 (nir_opcodes.py:869-870,
/// :911, :921-924), shifts, bitwise and logical operations, comparisons
/// with vtn_alu.c's swaps (:390-397), Select, VectorShuffle with an unused
/// part 0xdeadbeef (vtn_constants.c:215-264), and CompositeExtract and CompositeInsert of
/// vectors. A WorkgroupSize constant specialized is the compute program's
/// size (vtn_constants.c:142-157; spirv_to_nir.c:7424-7435), and the pipeline's. A
/// stage the V3D would run as its function - a fixed fragment form, a
/// compute pipeline whose words the back end refuses - is refused, as is
/// every stage on the cores, which run functions and no SPIR-V
/// (facet-wide, item 71), and a tessellation stage given any. An
/// OpSpecConstantOp of a bool vector or QuantizeToF16 (1.275), or of a
/// matrix, array or struct, is refused (facet-wide).
///
/// 275: **vectors of bools** (docs/facet-vulkan10.md item 59), and OpAny
/// and OpAll, which the V3D's profile refused. v3dv makes each operation
/// of a vector one of each component before anything else reads the body
/// (nir_lower_alu_to_scalar, v3dv_pipeline.c:404; nir_lower_phis_to_scalar,
/// nir_to_vir.c:2260), so the walk holds a vector of bools as the bool of
/// each component (`Truths`) and the back end never sees one. The
/// comparisons of vectors of floats and integers, ordered and unordered,
/// LogicalAnd, LogicalOr, LogicalNot, LogicalEqual and LogicalNotEqual, a
/// Select on one (vtn_alu.c:324), and a phi at a selection's merge are
/// each component's, the comparisons first and then the inots of the
/// unordered ones; a construct, shuffle, extract, insert, copy, constant,
/// null or undefined vector of bools names its bools; a variable of the
/// function's own holds a bool of each, written and read whole or a bool
/// at a time. OpAny and OpAll are vtn's bany_inequal of false and
/// ball_iequal of true (vtn_alu.c:809-815, nir_builder.h:895-928), which
/// lower_reduction makes an ine or an ieq of each component from the last,
/// gathered by an ior or an iand (nir_lower_alu_width.c:95-126, :222-228,
/// :379-384), and nir_opt_algebraic each ine of false and ieq of true its
/// bool (nir_opt_algebraic.py:1927, :1929). OpSpecConstantOps of them are
/// each component's too. Still refused (facet-wide): a phi of them at a
/// kept selection's merge or a loop's header, and an array or struct of
/// them. OpIsNan, OpIsInf, OpFUnordEqual and OpFOrdNotEqual (1.276), whose
/// NIR nir_opt_algebraic_late reshapes (:3718-3724), and FMod, FRem,
/// QuantizeToF16, the dynamic extract and insert and the carry and
/// extended multiplies (1.277), are refused (facet-wide).
///
/// 276: **OpIsNan, OpIsInf, OpFOrdNotEqual and OpFUnordEqual** (docs/
/// facet-vulkan10.md item 59), which the V3D's profile refused. vtn makes
/// them fneu(x, x), feq(|x|, inf), and the iand of fneu(a, b) with the
/// feqs of each and itself, the ior of feq(a, b) with the fneus
/// (vtn_alu.c:890-928, :930-951, :988-1013); of vectors, each component's.
/// After the algebraic loop the walk runs v3d's late one (vir.c:2087-2100):
/// nir_opt_algebraic_late's rules (`Order.lateRule`) then constant
/// folding, dce and cse, until the rules change nothing. Four of them are
/// ported: the ordered not-equal the ior of an flt each way, of 0.0 the
/// flt of 0.0 and the fabs, and the unordered equal the inot of either
/// (nir_opt_algebraic.py:3718, :3719, :3723, :3724). nir_opt_cse takes
/// an OpFOrdGreaterThan for the flt of its two swapped, which the walk's
/// cse did not (`nirComparison`). Not ported (facet-wide): the rules'
/// fneg and fabs variants and :770-771, :802-803, which give the same
/// result here; the other late rules (:3693-3714, :3726-3731), slower,
/// not wrong; nir_analyze_fp_class, so a feq of a float Mesa proves a
/// number is kept (:1721).
///
/// 277: **OpFMod, OpFRem, OpQuantizeToF16, OpVectorExtractDynamic,
/// OpVectorInsertDynamic, OpIAddCarry, OpISubBorrow, OpUMulExtended and
/// OpSMulExtended** (docs/facet-vulkan10.md item 59), which the V3D's
/// profile refused. Each is lowered as v3dv has NIR do it, a float at a
/// time, nir_lower_alu_to_scalar running before nir_opt_algebraic
/// (v3dv_pipeline.c:404, :413):
/// - fmod and frem a - b * ffloor(a / b), of frem ftrunc, the fdiv a times
///   frcp(b) (nir_opt_algebraic.py:2518-2519, :1918);
/// - fquantize2f16 the bcsel of |a| < 2^-14, the iand of a and its sign
///   bit, and f2f32 of f2f16_rtne(a) (:3530-3536), a new integer operation
///   `half` the V3D's FMOV packed to its low half (nir_to_vir.c:1563-1567);
/// - an extract at an index computed at run time the bcsels of
///   nir_select_from_ssa_def_array, an insert the bcsel of each component
///   of the ieq of the index and its place, of a constant index the
///   component or the vec, 0 or the vector past it (nir_builder.h:
///   965-1060), of floats, integers and bools;
/// - IAddCarry and ISubBorrow the iadd or isub and the b2i32 of an ult
///   (vtn_alu.c:831-850), which v3d's nir_opt_uadd_carry (vir.c:2102) makes
///   uadd_with_carry_out and usub_with_borrow_out (`Order.uaddCarry`, new
///   integer operations `add_carry` and `sub_borrow`): ADD or SUB pushing
///   C and the 1 or 0 of the flag (nir_to_vir.c:1393-1404, :1297-1306);
/// - UMulExtended and SMulExtended the imul and the umul_high or imul_high
///   nir_opt_algebraic makes of the 64-bit product's halves (:198-199,
///   :2094-2095), the high word of four 16-bit products (`mulHigh`,
///   nir_lower_alu.c:119-158).
/// Not ported: nir_opt_uadd_carry of an iadd or isub of vectors the walk
/// keeps whole, which Mesa has split and so matches (V3D-only, the pass
/// being v3d's alone).
///
/// 278: **Helper functions** (docs/facet-vulkan10.md item 59):
/// OpFunctionParameter, OpFunctionCall, OpReturnValue, a return before a
/// function's end and OpUnreachable, which the V3D's profile refused.
/// vk_spirv_to_nir lowers the functions' variables' initializers, lowers
/// the returns and inlines every call (vk_nir.c:301-303), and
/// `driver/v3d/functions.zig` does the same on the words before the walk
/// reads them (facet-wide, the Vulkan runtime's):
/// - each called function read into the tree NIR's control flow is, a
///   return vtn's store of the value and jump (vtn_structured_cfg.c:
///   1250-1254, vtn_cfg.c:603-617), an OpUnreachable a return
///   (:974-977), and a merge block no arm reaches not read;
/// - nir_lower_returns on the tree: what follows a selection that returned
///   into the arm that did not, or predicated on the return flag where a
///   selection nested in an arm returned (nir_lower_returns.c:31-271);
/// - nir_inline_functions: each call the function's tree, every id new,
///   its parameters the call's arguments (nir_functions.c:101-205), its
///   variables the entry point's, their initializers stored at the call,
///   the value through a return variable, or the value itself where its
///   one return is the last block's; its ids' decorations copied, through
///   a group too.
/// A kept selection's merge (since 1.171) now has no phi of a variable no
/// instruction after it reads, as the phi builder makes none
/// (nir_phi_builder.c:187-269, nir_lower_vars_to_ssa.c:633-649;
/// `liveAfter`); in a loop the walk unrolls every variable may be read.
/// Refused (facet-wide): a return in a loop, a break
/// (nir_lower_returns.c:216-222); a function ending in a discard, whose
/// OpKill the caller's code cannot follow; an OpPhi in code a call
/// splits; a call in a loop's header to a function with a selection;
/// OpSwitch.
///
/// 279: **OpSwitch, Private variables, OpCopyMemory,
/// OpInBoundsAccessChain and OpArrayLength** (docs/facet-vulkan10.md
/// item 59), which the V3D's profile refused. `driver/v3d/functions.zig`
/// now makes the words anew where the entry point alone holds one of
/// them, as vtn reads them (facet-wide, the Vulkan runtime's):
/// - a switch is an if of each case construct, in the order of vtn's
///   structured walk (vtn_structured_cfg.c:322-357), the default moved
///   after the case it falls into (:338-350), on whether the selector is
///   one of the case's values, the default's on none of the others'
///   (:1427-1455), a case fallen into ORing in a bool variable the switch
///   clears and the fall sets (:1698-1735, :1202-1218);
/// - an OpPhi, where the words are made anew, a load of a variable every
///   block it names stores to at its end (vtn_cfg.c:529-598);
/// - a Private variable the entry point's own, its initializer stored at
///   its top (nir_lower_variable_initializers, vk_nir.c:319;
///   nir_lower_global_vars_to_local, v3dv_pipeline.c:408);
/// - an OpCopyMemory a load and a store of each scalar, vector and matrix,
///   through access chains (_vtn_variable_copy, vtn_variables.c:803-862);
/// - an OpInBoundsAccessChain an OpAccessChain (vtn_variables.c:
///   2873-2883).
/// The walk takes OpArrayLength of a storage buffer's last member as
/// lower_explicit_io_array_length does (nir_lower_explicit_io.c:
/// 1740-1782): the range bound (`buffer_size`, QUNIFORM_GET_SSBO_SIZE,
/// nir_to_vir.c:3685-3689) less the array's offset, held at 0 as
/// lower_usub_sat has nir_opt_algebraic make usub_sat (v3dv_pipeline.c:
/// 166, nir_opt_algebraic.py:2540), and divided by the stride, a shift
/// or nir_opt_idiv_const's multiply.
/// Refused: a break before a case's end, which vtn wraps in a loop
/// (needs_nloop, vtn_structured_cfg.c:868-876), and so the merged returns
/// spirv-opt makes a switch of a default alone; a fall from inside a
/// case's arm; a switch in a loop; a selector of 64 bits; an OpCopyMemory
/// with Aligned or a scope; a Private variable an OpEntryPoint names.
///
/// 280: **FrontFacing, HelperInvocation, PointCoord, and Position and
/// PointSize of variables of their own** (docs/facet-vulkan10.md item 59),
/// which the V3D's profile refused:
/// - FrontFacing, load_front_face (vtn_variables.c:1007-1010), ADD of -1
///   and REVF, the register's 0 on the front made NIR's bool
///   (nir_to_vir.c:3750-3757);
/// - HelperInvocation, load_helper_invocation (vtn_variables.c:
///   1035-1038), MSF pushed as zero and ntq_emit_cond_to_bool's SEL of it
///   (nir_to_vir.c:3744-3748, :1285-1293);
/// - PointCoord, which nir_lower_sysvals_to_varyings makes the input of
///   VARYING_SLOT_PNTC (v3dv_pipeline.c:369): a draw of points
///   (v3dv_pipeline.c:1292) reads the two implicit varyings at the
///   program's start, before its own (nir_to_vir.c:4931-4935, :2529-2546),
///   t 1.0 less the second (v3d_nir_lower_point_coord, v3dv_pipeline.c:
///   1002-1027, :2072-2075), and the shader record does not disable them
///   (v3dvx_pipeline.c:413-414);
/// - a vertex program's Position and PointSize of variables of their own,
///   as HLSL's front ends write them, which vtn reads as gl_PerVertex's
///   members (vtn_variables.c:892-898), a float of Position through a
///   chain too.
/// The cores' fragment functions are told the face (`shader.Fragments.
/// front_facing`) and a point's coordinate (`shader.Fragments.point`),
/// llvmpipe's frontfacing and texcoord_coef (lp_setup_tri.c:463,
/// lp_setup_point.c:107-160), and a point or a line is front facing to its
/// stencil test too (lp_setup_point.c:486-491, lp_setup_line.c:648-653),
/// which the winding of the rectangle it is drawn as decided until now.
/// The V3D draws a point or a line as such a rectangle of two triangles
/// (`driver/_vertices.zig`), not as v3dv's point or line primitive, so:
/// - each rectangle's triangles are counter-clockwise on the picture, a
///   point's as a line's, and a draw that widens calls that the front, as
///   v3dv's hardware has a point and a line forward facing (REVF 0,
///   v3dvx_cmd_buffer.c:2132-2141);
/// - the hardware gives the implicit varyings to a point primitive alone,
///   so each vertex's record carries them before the program's own, 0 at
///   the rectangle's left and lower edge and 1 at its right and upper,
///   the flat and noperspective flags moved up two (V3D-only).
/// On the CM5's first run (f312) a line came out back facing under the
/// clockwise front, and PointCoord read off the colour.
/// Left out: PointCoord of a draw of no points is zeros, Mesa's being
/// registers nothing wrote and Vulkan's undefined, and so of triangles
/// drawn as their corners, v3dv keying is_points by the topology alone
/// (v3dv_pipeline.c:1292) (V3D-only); a pipeline of points whose
/// program reads PointCoord and has more than 6 varyings of its own,
/// which the cores draw, the pass-through vertex programs being made for
/// 8 (V3D-only); a triangle drawn as its edges or corners is front facing
/// whatever its winding, on both devices, llvmpipe's
/// draw_will_inject_frontface not being there (facet-wide).
///
/// 281: **FragDepth, the depth layouts and EarlyFragmentTests**
/// (docs/facet-vulkan10.md item 59), which the V3D's profile refused:
/// - FragDepth, vtn's FRAG_RESULT_DEPTH (vtn_variables.c:1031-1034), a
///   float out copied out where the program ends as a colour is,
///   ntq_emit_color_write's MOV (nir_to_vir.c:3020-3029); emit_frag_end
///   promotes no program that writes it (:2072-2080) and writes it to TLBU
///   as a Z of each pixel's own, TLB_V42_DEPTH_TYPE_PER_PIXEL
///   (:2098-2110), the shader record told it writes Z and early Z off; a
///   program of FragDepth and no colour, a depth-only pass's, its Z the
///   one TLB write;
/// - EarlyFragmentTests (spirv_to_nir.c:5241-5244), which emit_frag_end
///   starts from and its promotion sets either way, late again in a
///   program that discards, v3dv having no can_earlyz_with_discard
///   (nir_to_vir.c:2072-2080);
/// - DepthReplacing, DepthGreater, DepthLess and DepthUnchanged, which vtn
///   reads into info.fs.depth_layout (spirv_to_nir.c:5269-5285) and no
///   broadcom code reads.
/// The cores take both from the words shipped beside the function
/// (`spirv.Seen.writes_depth`, `.early_fragment_tests`), as llvmpipe goes
/// by outputs_written and info.fs.early_fragment_tests (lp_state_fs.c:
/// 767-791): a function whose words write FragDepth writes each pixel's
/// depth into `shader.Fragments.depths`, and the draw goes by the pixel,
/// tested after the function at those depths, held to 0 to 1 (a NaN to
/// 0) and to the viewport's range where it clamps (lp_build_depth_clamp,
/// :350-404, :1361-1380), each sample of a pixel given the pixel's
/// (:1259-1268); under EarlyFragmentTests the tests and the depth write
/// come before the function, whatever it drops or writes (:767-768).
/// Refused (V3D-only): EarlyFragmentTests in a program that writes no
/// colour the subpass takes and no Z, which would leave no TLB write
/// (nir_to_vir.c:2123-2128); the cores draw it.
/// Left out: EarlyFragmentTests in a program that discards is tested late
/// on the V3D, by v3d's promotion, and early on the cores, by llvmpipe's
/// depth modes, so a pixel it drops leaves its depth behind on the cores
/// alone (V3D-only); FragDepth of a NaN, undefined in Vulkan, is 0 on the
/// cores and what the TLB makes of it on the V3D (facet-wide); a function
/// shipped without words writes no depth, no entry word saying it does
/// (facet-wide).
///
/// 282: **SampleMask, in and out** (docs/facet-vulkan10.md item 59), the
/// built-in the V3D's profile refused, an array of one 32-bit integer
/// either way:
/// - out, vtn's FRAG_RESULT_SAMPLE_MASK (vtn_variables.c:1019-1023), the
///   variable of the function's own copied out where the program ends as
///   FragDepth is; emit_frag_end ANDs it with MSF and sets the samples
///   with SETMSF before anything else (nir_to_vir.c:2043-2048), v3dv
///   never setting ignore_sample_mask (:2607-2610), and promotes no
///   program that writes it to early tests (:2076), so Z is written
///   through and early Z is off unless EarlyFragmentTests is declared;
/// - in, SYSTEM_VALUE_SAMPLE_MASK_IN (vtn_variables.c:1024-1029),
///   load_sample_mask_in's MSF where it is loaded (nir_to_vir.c:
///   3740-3742).
/// The cores take the output from the words shipped beside the function
/// (`spirv.Seen.writes_sample_mask`): a function whose words write it
/// writes each pixel's mask into `shader.Fragments.sample_masks`, and
/// the samples it clears are dropped after it, its depth waiting as for a
/// discard, llvmpipe's depth modes for FRAG_RESULT_SAMPLE_MASK
/// (lp_state_fs.c:772-776); at one sample a pixel bit 0 keeps the pixel,
/// lavapipe's no_ms_sample_mask_out (lvp_execute.c:6365,
/// lp_state_fs.c:1242-1246), at four bit s sample s (:1339-1350); under
/// EarlyFragmentTests the depth is written before and only the colours
/// are cut (:1452-1466). A pipeline whose words write it has no depth
/// pre-pass. `shader.Fragments.sampleMaskIn` gives each pixel's
/// SampleMaskIn: the samples its triangle covers under the pipeline's
/// sample mask, before the tests (lp_state_fs.c:861-876), and 1 at one
/// sample a pixel (:877-885).
/// The pipeline reads its fragment words' FragDepth, EarlyFragmentTests
/// and SampleMask against `spirv.reading_profile`, which refuses nothing
/// a well-formed module holds: against the library's own profile, which
/// it read at 1.281, a module of integer arithmetic faulted and was taken
/// to write no depth.
/// Left out: a program that reads SampleMaskIn and writes no mask is
/// still promoted to early tests on the V3D, v3d's promotion not looking
/// at the read (nir_to_vir.c:2072-2080), so its MSF is the coverage after
/// early Z, where Vulkan without PostDepthCoverage and llvmpipe take it
/// before the depth test: a pixel another triangle's edge crosses in
/// front counts the hidden samples on the cores alone (V3D-only: v3d's
/// own rule); a SampleMask declared and never stored into, undefined in
/// Vulkan, sets no SETMSF, where Mesa's temporary may write a 0
/// (facet-wide).
///
/// 283: **A sampler apart from its image** (docs/facet-vulkan10.md item
/// 59): OpTypeSampler and OpSampledImage, which the V3D's profile refused,
/// so a texture2D and a sampler of its own, bound as SAMPLED_IMAGE and
/// SAMPLER, and a texture2D fetched and sized with none
/// (GL_EXT_samplerless_texture_functions).
/// - vtn makes OpSampledImage's image and sampler one tex instruction's
///   texture deref and sampler deref (vtn_handle_texture, spirv_to_nir.c:
///   2979-2995, :3176-3199). lower_tex_src puts each in v3dv's texture map
///   or its sampler map (v3dv_pipeline.c:711-808), and P0 of the one and
///   P1 of the other are the stream's words (v3d_tex.c).
/// - Here a unit is both, so each image and sampler put together is a
///   unit (`compile.Sampler.sampler_from`): the image's set and binding,
///   the sampler's, and the image's precision, which lower_sampler takes
///   of the texture (:811-821). Its program is the combined image
///   sampler's, to the word. One image through two samplers is two units.
/// - An image of no sampler, fetched and sized, is a unit whose sampler
///   state is the default an input attachment is given, as v3dv binds one
///   for a txf (lower_sampler, :833-841, :1877-1891). A fetch of an image
///   a sample also reads takes the sample's unit, a fetch reading no
///   sampler state (v3d_tex.c:345-354).
/// - The draw takes a unit's sampler from the binding the module named
///   (`_play.sampledBy`).
/// The cores need nothing new: a function takes a texture and a sampler
/// from any bindings (`Resources.sampled`, `Resources.samplerOf`).
/// Refused: a sample of an image no OpSampledImage gave a sampler, which
/// vtn fails (spirv_to_nir.c:3183-3196), and an OpSampledImage of
/// anything but a sampled image and a sampler of their own (facet-wide).
///
/// 284: **Image atomics**: OpImageTexelPointer and the Image storage
/// class, which the V3D's profile refused, so the atomics on a texel of an
/// R32ui or R32i storage image or storage texel buffer that Vulkan 1.0's
/// STORAGE_IMAGE_ATOMIC and STORAGE_TEXEL_BUFFER_ATOMIC owe; R32_UINT and
/// R32_SINT now say both, as lavapipe does (lvp_formats.c:192-198).
/// - vtn makes an OpImageTexelPointer the image's deref with the
///   coordinate and the sample beside it (spirv_to_nir.c:3796-3808), and
///   an atomic through it an image_deref_atomic (vtn_handle_image,
///   :3836-3862, :4001-4019, :4118-4136), which nir_lower_image makes an
///   image_atomic of the image's unit (`compile.Tag.image_atomic`). An
///   atomic load is an image_load of one word and an atomic store an
///   image_store, each between the barriers of its semantics with
///   ImageMemory added (:4142-4161, :4219).
/// - v3d gives it to the TMU (v3d_tex.c): one word back (:537-543), P1
///   the per-pixel mask and the 32-bit output (:576-580), P2 the operation
///   (v3d_image_atomic_tmu_op, :390-406), an add of 1 or -1 the TMU's
///   increment or decrement with no data word, a cmpxchg's value after its
///   comparator (:482-498), and the job's caches left to be cleaned
///   (:625-626). x goes to TMUSF under the execute mask where the lanes
///   may part, as a store's.
/// - An atomic is divergent (nir_divergence_analysis.c:1000-1001), and a
///   write of its image, or, of a texel buffer, of the storage buffers'
///   group, as gather_intrinsic groups a buffer image
///   (nir_opt_access.c:100-110).
/// - v3dv runs nir_opt_access with is_vulkan (v3dv_pipeline.c:394-397),
///   which makes a write of a buffer a write of the images too, and the
///   other way about (nir_opt_access.c:380-384). One predicate,
///   `compile.memoryWritten`, now answers for the loads of each. They
///   were apart since 1.168 and 1.250, as without is_vulkan: an image
///   written alone left a buffer's loads to unifa, and a buffer written
///   alone made two loads of an image one.
/// - The cores take one with `texture.Texture.atomicAt` and
///   `shader.Texels.atomicAt`, a word's atomic as lp_build_do_atomic_soa
///   does it (lp_bld_sample_soa.c:4633-4760), nothing done to a texel
///   outside the image, which hands back 0 (:4710-4757).
/// Refused: an OpImageTexelPointer into an image of any other format, or
/// at a sample but 0 (facet-wide).
/// Left out: atomics on R8 and R16 whole numbers, which v3dv gives every
/// whole-number format of one channel (v3dv_formats.c:193-194, :336-341;
/// V3D-only); R32_SFLOAT's and R64's, which lavapipe gives for
/// VK_EXT_shader_atomic_float and VK_EXT_shader_image_atomic_int64
/// (facet-wide: extensions).
///
/// 285: **Centroid and Invariant**, the decorations of where a varying is
/// interpolated and of a position made alike, which the V3D's profile
/// refused.
/// - vtn sets a variable's var->data.centroid and var->data.invariant
///   (vtn_variables.c:1379-1386), and ignores a member's Invariant, which
///   glslang gives gl_PerVertex's Position for `invariant gl_Position`
///   (spirv_to_nir.c:1720-1722).
/// - v3d reads Centroid of a fragment program's smooth input alone: it
///   sets the input's bit of centroid_flags and multiplies it by the
///   centroid's W, rf1's, not the centre's (emit_fragment_varying,
///   nir_to_vir.c:1091-1111), and the shader record's centre-W bit is set
///   only where the centre's W is still read (vir_check_payload_w,
///   :5117-5131). The draw writes CENTROID_FLAGS, or
///   ZERO_ALL_CENTROID_FLAGS, with the flat and the non-perspective flags
///   (v3dvx_cmd_buffer.c:1737-1830; v3d_packet.xml:811-818).
/// - Nothing in Mesa's tree calls nir_propagate_invariant, so nothing on
///   v3dv's or lavapipe's path reads data.invariant. Invariant is taken
///   and changes no program.
/// - The cores: `shader.Fragments.centroidOffsets` places a varying as
///   llvmpipe's calc_centroid_offsets does (lp_bld_interp.c:190-257,
///   :870-920), by the samples left when the function is called
///   (`Fragments.tested`; lp_state_fs.c:1042, :1100-1101) and the
///   pipeline's sample mask, and `shader.Rows.atOffsets` takes the planes
///   there (lp_bld_interp.c:697-706).
/// Refused: Centroid on a member of an interface block, as its Flat is,
/// and Sample, which only sampleRateShading has (facet-wide).
/// Left out: Centroid on a varying without perspective, which v3d
/// interpolates at the centre, setting no centroid flag there
/// (nir_to_vir.c:1103-1106; V3D-only, as v3dv).
/// 286: **Restrict, Aliased, Volatile, Coherent and Uniform, and the
/// memory operands of OpLoad and OpStore**, which the V3D's profile
/// refused.
/// - vtn keeps a variable's Restrict, Volatile and Coherent in
///   var->data.access, Aliased taking Restrict away
///   (vtn_variables.c:1398-1409), and ignores its Uniform (:1456-1460).
///   Of a member it keeps Volatile and Coherent (spirv_to_nir.c:1633-1637),
///   ignores Uniform (:1624-1626) and warns of Aliased and Restrict, which
///   glslang gives a restrict block's members (:1699-1716). A load's or a
///   store's memory operands are Volatile, made ACCESS_VOLATILE, and
///   Nontemporal, after Aligned's literal (vtn_variables.c:2621-2663).
/// - nir_opt_access makes a restrict buffer or image the program writes
///   nothing of ACCESS_NON_WRITEABLE (nir_opt_access.c:224-230), which each
///   load of it then is (:262-265). Its loads CAN_REORDER, so nir_opt_cse
///   makes two of one place one, and v3d reads a buffer's through unifa
///   where the place is every lane's (nir_to_vir.c:3338-3343):
///   `compile.readOnly`.
/// - A volatile load is never CAN_REORDER (nir_opt_access.c:291), so two
///   of one place stay two: `compile.loadsMerge`. Each is still read
///   through unifa where the buffer is NON_WRITEABLE, which is all unifa
///   asks.
/// - An image load takes the access of its image type and its operands
///   alone (vtn_get_image, spirv_to_nir.c:677-684). Two loads of one
///   texel of a readonly volatile image are CAN_REORDER, and nir_opt_cse
///   makes them one (v3dv_pipeline.c:397, :413) before lower_image_deref
///   ORs the variable's Volatile into the one left (:917; nir.c:2914).
///   facet makes them one too.
/// - Nothing of v3d or v3dv reads ACCESS_COHERENT or ACCESS_RESTRICT
///   itself: Coherent changes no program.
/// - Fixed: two loads of two uniform buffers at one offset were one value
///   to the copy propagation of scratch (`compile.oneValue`), which then
///   forwarded a store at one of them to a load at the other. They are
///   two SSA values to nir_opt_copy_prop_vars, so it forwards nothing.
/// Refused: a memory operand of the Vulkan memory model,
/// MakePointerAvailable, MakePointerVisible or NonPrivatePointer, whose
/// capability facet does not have (facet-wide).
/// Left out: Volatile on scratch, whose store facet still forwards to a
/// load of it: no other invocation reaches that memory, so the value is
/// the same. And Restrict telling two buffers' places apart for
/// nir_opt_copy_prop_vars (nir_deref.c:679-684), facet forwarding no store
/// to a buffer (both V3D-only).
/// 287: **NoContraction**, the decoration of an operation computed as it
/// is written, which the V3D's profile refused. glslang gives it to each
/// operation of a `precise` value and of what that value is computed of.
/// - vtn makes the builder nir_fp_exact for an ALU or a GLSL.std.450
///   instruction whose result is decorated (vtn_handle_fp_fast_math,
///   vtn_alu.c:474-487; :772; vtn_glsl450.c:632): each NIR instruction it
///   builds of it is exact. It warns of a member's and ignores it
///   (spirv_to_nir.c:1705-1710), and of a variable's or a type's
///   (vtn_variables.c:1481-1485; spirv_to_nir.c:1920-1924).
///   `compile.Step.exact`, and `exact_negation` of a sub, vtn's
///   fadd(a, fneg(b)), two instructions.
/// - nir_algebraic gives `~` and `(contract)` to every node of a pattern
///   (nir_algebraic.py:396, :414-421, :489-495), and nir_search matches
///   neither of an exact instruction (nir_search.c:332-335): the rules
///   that factor (nir_opt_algebraic.py:246), cancel (:271-272) and
///   contract (:275) leave an exact operation be, whichever of the
///   pattern's it is. What a rule builds is exact where anything it
///   matched was (nir_search.c:423). The `nsz` and `nnan` rules still
///   apply: x + -x is 0 (:267), x * 0.0 is 0 (:277).
/// - nir_opt_cse keeps the first of two equal instructions, exact where
///   either was (nir_instr_set.c:859-864), and makes two fnegs of one float
///   one under two subs of other first operands too
///   (`compile.Order.negationsShared`). nir_lower_alu_to_scalar gives each
///   float the vector's exactness (nir_lower_alu_width.c:113).
/// - An exact fdot is summed from its first float (lower_fdot's
///   reverse_order, :167); an exact flrp is x(1 - t) + yt
///   (replace_with_strict, nir_lower_flrp.c:96-118, :383-390); an exact
///   normalize keeps v times frcp(frcp(frsq(d))) (nir_builtin_builder.h:
///   194-197; nir_opt_algebraic.py:1918, :1921), as :1919 is `contract`.
/// - Fixed: :1919, frcp(frcp(a)) to a, had no port: the walk made an
///   inexact normalize v times frsq(d) itself, and 1.0 / (1.0 / x) kept
///   two frcps. The rule is `compile.Order.floatRule`'s now, and a
///   normalize is built in Mesa's shape.
/// Left out (each V3D-only):
/// - A mix's flrp lowered at the walk, not after v3d_optimize_nir
///   (vir.c:2077-2085), so before nir_opt_cse could give it another's
///   exactness: 1.288.
/// - A selection flattened at the walk, where Mesa's first round of
///   nir_opt_cse sees its arms apart, before nir_opt_peephole_select
///   (nir_to_vir.c:2264-2280): an fneg or an operation exact in one arm
///   makes its twin in the other exact here in that round, which can keep
///   a sum Mesa's first round cancels.
/// - A vector kept whole until a rule makes one of its floats constant,
///   where Mesa's is an instruction a float from the first round: an
///   exact fneg of one of its floats makes no other fneg of that float
///   exact here.
/// - vtn leaves the builder exact after a decorated instruction until the
///   next ALU one, so the bcsel of an OpSelect after it is exact
///   (vtn_handle_select, spirv_to_nir.c:5884-5932). No rule reads a
///   bcsel's; facet gives an OpSelect none.
/// - Exactness of comparisons and conversions, which no rule here reads.
/// Correction to 285: Mesa's tree does call nir_propagate_invariant, in
/// vk_nir.c:347 on v3dv's path: 1.289 ports it.
/// 288: **GLSL's mix kept a flrp through v3d's loop of passes.** vtn makes
/// FMix a flrp (vtn_glsl450.c:177), and v3dv's lower_flrp32
/// (v3dv_pipeline.c:196) has nir_lower_flrp lower it only after
/// v3d_optimize_nir (vir.c:2077-2085), so the loop's rules of a flrp take
/// it and the late ones what it is lowered to. Until 1.287 the walk
/// lowered it, so none of them did and nir_lower_flrp's choices were not
/// made. `compile.Tag.lerp`.
/// - The loop's rules of a flrp, in nir_opt_algebraic's order: by 0.0,
///   -0.0 or 1.0, of one value twice, from 0.0 or -0.0 (:317-322); of a
///   sum of x (:325, :495), by a b2f (:493), of two sums or two products
///   sharing an operand (:496, :519), of a product of x (:497), to 0.0
///   (:521), and of a NaN (:3558-3561) (`compile.Order.lerpRule`). The
///   bcsel of two flrps alike in two of their three, the flrp of the
///   bcsel of the third (:3483-3488, `lerpsHoisted`), exact where either
///   was (nir_search.c:423). Late, 1.0 + c(b - 1.0) is (1.0 - c) + bc
///   (:4168, `lerpLate`).
/// - nir_lower_flrp in full for a device without ffma (have_ffma false,
///   nir_lower_flrp.c:335, nir.h:7774-7779; always_precise false, vir.c:
///   2084-2085): convert_flrp_instruction's
///   choices (:329-551), exact x(1 - t) + yt, x and y constants no more
///   than 11 apart by frexpf's exponents x + t(y - x), x 1.0
///   (1.0 - t) + yt and x -1.0 (-1.0 + t) + yt (replace_with_expanded_ffma_and_add,
///   :146-178), y 1.0 or -1.0 x(1 - t) + yt, another flrp of the same
///   t and x or y (get_similar_flrp_stats, :294-326) x(1 - t) + yt, t
///   constant the same, else x + t(y - x); each built in its order with
///   constants folded (constant_fold_alu, :560), and the dead flrps taken
///   out only once all are lowered (:610-611), so the counts of the last
///   see the first. A vector flrp is lowered whole where each float makes
///   one choice, no operand is partly constant and no two floats would
///   share an instruction, else a float at a time, as
///   nir_lower_alu_to_scalar has Mesa's (v3dv_pipeline.c:404) and
///   nir_opt_cse makes what two share one.
/// - (('fmul(is_used_by_non_fsat)', ('fneg', a), b), ('fneg', ('fmul', a,
///   b))) (:2409), which :521's x + (-x)t needs to be Mesa's x - xt. The
///   cube gradient's fneg and two of the matrix test's are fsubs now.
/// - Fixed: 1.287's left-out, a mix's flrp lowered at the walk before
///   nir_opt_cse could give it another's exactness.
/// Left out (each V3D-only):
/// - The rules of two operations (:325, :495-497, :519) take a vector
///   flrp whole, where Mesa's scalar flrps take each float that matches:
///   a vector some of whose floats match and some not keeps them.
/// - The hoists take flrps of a float; a vector flrp's float in a bcsel is
///   not hoisted.
/// - get_similar_flrp_stats compares SSA values; facet compares floats,
///   so equal constants of two blocks, which nir_opt_cse leaves two, are
///   one here.
/// - :493's b2f is matched whatever its exactness; facet's b2f is never
///   exact (1.287's left-out of an OpSelect).
/// - The late bcsel of two fadds (:4170-4174) is still not ported.
/// 289: **nir_propagate_invariant, ported.** vk_spirv_to_nir runs it
/// (vk_nir.c:347) after inlining and the passes before it (:301-325),
/// before nir_lower_vars_to_ssa, so variables are still variables and
/// phis vtn's own (vtn_cfg.c:539-596). From each invariant output it
/// finds the values it is computed of, back to where they start, and
/// makes each ALU instruction among them exact (nir_propagate_invariant.c:
/// 154-162), which no inexact rule takes. Until 1.288 an Invariant
/// changed nothing. `driver/v3d/invariance.zig` (*facet-wide*) finds them
/// of the words before the walk, which reads them as it reads
/// NoContraction (`compile.Work.invariance`).
/// - The seeds: each Input and Output variable decorated Invariant, and
///   each member of a block so decorated, which
///   nir_split_per_member_structs makes a variable of its own (vk_nir.c:
///   325); through a decoration group too. Invariant is allowed only
///   there (VUID-StandaloneSpirv-Invariant-04677), so no image or buffer
///   is a seed.
/// - add_var (:74-96): a variable an invariant value is loaded from is
///   invariant, and each value stored to it, by a second round where the
///   store comes first (:274-292). A float stored into a vector of a
///   variable that is not a storage buffer is a load, an insert and a
///   store (vtn_local_store, vtn_variables.c:733-748), whose index is
///   invariant too. An image read invariant makes the image stores of
///   its kind invariant by their modes (:127-148, :171-232).
/// - Values a leaf at a time, as vtn's trees hold them: a struct's
///   members, an array's elements and a matrix's columns apart, a vector
///   whole. vtn computes a matrix a column at a time (vtn_alu.c:45-114),
///   so a column that is not invariant is not exact. A product of
///   transposes is the transpose of a product no id names (:69-77,
///   :216-223), whose columns are kept beside it; a transpose of a
///   transpose is the matrix (spirv_to_nir.c:4486-4489).
/// - The walk: an ALU step of an invariant id is exact; a matrix's
///   products, outer products and inverse a column at a time; ModfStruct's
///   fraction's fsub (vtn_glsl450.c:546-562).
/// Corrections:
/// - To 285: a member's Invariant does reach its variable
///   (var_decoration_cb, vtn_variables.c:1749-1752, walked from the
///   block's type at :2352-2354); spirv_to_nir.c:1720-1722 ignores it on
///   the type alone.
/// - To 287: a bcsel is never exact. propagate_invariant_instr and the
///   builder give an instruction only the controls its op takes
///   (nir_op_valid_fp_math_ctrl, nir.h:1743-1746), and bcsel's are none,
///   no type of it being a float (nir_opcodes.py:111-117, :1252-1254). An
///   OpSelect left without is no left-out.
/// - To 288: nor is a b2f, whose op takes preserve_sz alone
///   (nir_opcodes.py:387-388): :493's matching any b2f is Mesa's own.
/// Left out:
/// - Modf and Frexp of a pointer and InterpolateAt*, which the walk
///   refuses; the pass marks only the indexes of a pointer they are given
///   (*V3D-only*).
/// - An array whose length is a specialization constant is one leaf
///   (*facet-wide*).
/// - The phis nir_repair_ssa would add are vtn's variables here, the same
///   values (*facet-wide*).
/// - `compile`, the hand-made path of a module without a pipeline,
///   reads no Invariant (*V3D-only*).
/// 290: **The Component decoration.** vtn reads it as an input's or
/// output's location_frac, the float of its location its first is
/// (vtn_variables.c:1410-1412); until 289 a module with it was refused.
/// What vtn and nir_assign_io_var_locations make of it is *facet-wide*;
/// the slots and the VPM are the V3D's.
/// - Fragment inputs: the variables of a location share its
///   driver_location (nir_linking_helpers.c:1546-1552), read by it and
///   their Component a float at a time (driver_location_compare,
///   nir_to_vir.c:2371-2376; emit_fragment_input, :1123-1131). A float no
///   variable is at is no varying (`order`).
/// - The vertex key holds the floats the fragment program reads, a bit
///   each (`VertexKey.read_floats`, `readFloats`), as used_outputs holds
///   slots and components (v3dv_pipeline.c:1461-1473). The vertex program
///   stores each at its slot among them, none it does not read
///   (v3d_nir_lower_vs_early, vir.c:1093-1130), in the order of location
///   * 4 + Component (nir_move_output_stores_to_end).
/// - Attributes: the variables of a location share it, each read from
///   its first plus its Component (nir_to_vir.c:2948-2961), the VPM given
///   one more than the highest float read (:2398-2410).
/// - Colours: the variables at a location are one vector
///   (nir_opt_vectorize_io_vars, v3dv_pipeline.c:383-384; `colorOf`), a
///   float none stores into 0.
/// - Refused, as spirv-val reports them: a Component above 3
///   (VUID-StandaloneSpirv-Component-04920) or past its location's four
///   floats (-04921); two inputs at one float (VUID-StandaloneSpirv-
///   OpEntryPoint-08721) or two outputs (-08722); floats and words at
///   one colour.
/// Correction to 287: the profile's list of what it has taken since 266
/// did not get NoContraction.
/// Left out:
/// - A member's Component, refused with the user I/O blocks it would be
///   in (*facet-wide*).
/// - A colour of fewer than four floats, as before (*V3D-only*).
/// - `compile`, the hand-made path of a module without a pipeline,
///   refuses Component (*V3D-only*).
/// 291: **Kept loops.** A loop nir_opt_loop_unroll leaves is a loop in
/// the program, ntq_emit_uniform_loop's (nir_to_vir.c:4741-4757): its
/// header's phis, the way back a branch to the header, each break a
/// branch on all lanes of those dispatched (ntq_emit_uniform_if,
/// :4381-4446; ntq_emit_uniform_jump, :4610-4614). Until 290 one was
/// refused. Which loops are kept is *facet-wide*, process_loops'
/// (nir_opt_loop_unroll.c:990): one the shader asks not to unroll
/// (DontUnroll, :1024), one of no limiting terminator, whose count is a
/// push constant's or a uniform buffer's, which nir_range_analysis has no
/// case for (:1112-1114; try_find_limit, nir_loop_analyze.c:558-601),
/// and one over the 16 trips or the cost check_unrolling_restrictions
/// allows (:1116-1117), the walk read again from the start with it kept.
/// - What the loop is: glslc's do-while (vtn's do_while, vtn_structured_
///   cfg.c:1225-1236), a break in an arm, with an else either way round
///   (opt_loop_terminator, nir_opt_loop.c:122-174; opt_if_simplification,
///   nir_opt_if.c:741-782), a continue in an arm, a merge block glslc -O
///   puts before the loop's last blocks, read where vtn's loop ends
///   (structured_post_order_traversal, :275-283), and in a function, the
///   inliner moving those blocks with the loop.
/// - The header's phis a float each, of OpPhis and of the variables the
///   loop stores, coalesced where they do not interfere and copied at the
///   way in and the way back (resolve_parallel_copy, nir_from_ssa.c:
///   718-906); the flags pushed again at the header (flags_temp, :4779);
///   the TMU flushed at each block's end and before each jump (:4677-4689,
///   :4658-4667).
/// - A varying or a system value made once is made again where the walk
///   is in no region of the first (`madeHere`), as ntq_emit_load_input
///   makes a MOV of the varying at each load (:2960-2977): one first read
///   in a loop's body, which a count of 0 passes over, is not read past
///   the loop.
/// Correction to 171: the same of a kept selection's arm. A varying or a
/// system value first read in an arm and read again past the selection or
/// in the other arm read the first arm's, which no lane had made where a
/// branch passed over that arm: a vertex program's place loaded in each
/// arm (glslc_outputs_kept_vert) is 69 instructions, not 67.
/// Correction to 172: glslc_bounded and glslc_costly, refused since, are
/// loops.
/// Left out:
/// - A divergent loop, and a break or a continue under the execute mask
///   (ntq_emit_nonuniform_loop, :4694-4738; ntq_emit_jump) (*V3D-only*).
/// - A loop in a loop or in a selection's arm, a return or a switch in a
///   loop (nir_lower_returns; vtn's needs_nloop) (*facet-wide*).
/// - A loop of a known trip count with a break besides its test, which
///   complex_unroll unrolls (nir_opt_loop_unroll.c:337-463): refused as
///   since 172 (*facet-wide*).
/// - A value the breaks leave different (a phi past the loop), a header
///   phi of bools, arrays and scratch in a kept loop (*facet-wide*).
/// - A continue deeper than one if, a second, or in an else arm; a loop
///   no break leaves or whose test is a constant; an if both of whose arms
///   break, whose merge block glslc -O0 makes OpUnreachable, which the
///   inliner refuses (*facet-wide*).
/// - nir_opt_loop's peel_initial_break, merge_terminators and
///   merge_break_continue, and nir_opt_gcm, on a kept loop
///   (*facet-wide*).
/// - `compile`, the hand-made path of a module without a pipeline, keeps
///   no loop (*V3D-only*).
/// 292: **Divergent loops, and phis past a loop.** A kept loop a lane may
/// leave at another break than the rest is ntq_emit_nonuniform_loop's
/// (nir_to_vir.c:4694-4738; *V3D-only*): its execute set to 0 where it
/// begins, its first block activating the lanes whose execute is that
/// block's index, each break a MOV of the break block's index into the
/// execute of the lanes still running (ntq_emit_jump, :4576-4584), and at
/// its end the lanes a continue left made 0 again and the way back an
/// ANYA of the lanes dispatched (V3D_QPU_MSFIGN_P). A selection in it is
/// nonuniform, and its stores and loads are under the mask. Until 291
/// such a loop was refused.
/// - Which loops differ is *facet-wide*, nir_divergence_analysis's: one
///   with a break in a selection on a condition that differs (visit_jump,
///   :1351-1365). A value made in it, not the same on every trip
///   (instr_is_loop_invariant, :1389-1415; src_invariant, :121-136;
///   visit_if_merge_phi, :1596-1602), differs where it is read past it
///   (nir_src_is_divergent, :65-105): a selection on the counter is
///   nonuniform there, and an index of a uniform buffer read through the
///   TMU, not by ldunifa.
/// - A value the breaks leave different, of any kept loop, is a phi past
///   it, a float each, each break's by the block it leaves from
///   (*facet-wide*), divergent where the loop is and its breaks bring
///   different values (visit_loop_exit_phi, :1548-1580). Its web is
///   coalesced with what a break brings where they do not interfere and
///   are alike in divergence (aggressive_coalesce, nir_from_ssa.c:429),
///   else copied at the break, under the mask (isolate_phi_nodes_block,
///   :334-382; ntq_store_def, nir_to_vir.c:808-847). A uniform loop's
///   break is its if's own jump only where no copy is before it
///   (nir_block_first_instr, :4383-4389).
/// - More loops kept (*facet-wide*): a test of no basic induction
///   variable, whose step is_only_uniform_src does not find uniform
///   (nir_loop_analyze.c:201-246: load_ubo alone, so an input's or a push
///   constant's step is none); a limit try_find_limit finds no value of
///   (:557-601), an operation of no constants alone that is no minimum or
///   maximum, or a load of an input, a push constant or a buffer; a basic
///   induction variable whose start or step is no constant (:1288-1300);
///   and a loop find_loop_terminators makes complex, with a jump in an
///   if besides the break that ends an arm (:335-397).
/// - A header phi nothing live reads has no web (dce_block, dce_cf_list,
///   nir_opt_dce.c:132-212): its floats, and what only they read, are no
///   longer summed on every trip.
/// Correction to 291: its left-out "a value the breaks leave different"
/// is kept. glslc_divergent_break, glslc_divergent_loop, glslc_exit_value
/// and assembled_deferred_exit_value, refused at 291, are loops. And
/// glslc_kept_three_loops's first loop summed the colour's alpha, which
/// nothing read, in a register of its own.
/// Left out:
/// - A loop in a loop or in a selection's arm, where the loop begins in
///   nonuniform control flow; a return or a switch in a loop (1.293;
///   *facet-wide*). The V3D's path for a loop begun under the mask is
///   written and not reached.
/// - A test of a logical and or or of comparisons, which
///   try_find_trip_count_vars_in_logical_op looks into (:1079-1138),
///   refused (*facet-wide*).
/// - An unsigned test of a basic induction variable from a start that is
///   no constant, whose most trips find_trip_count finds without the
///   start (:1262-1286), refused (*facet-wide*).
/// - A phi of bools past a loop, and a phi past a loop of more than four
///   breaks, refused (*facet-wide*).
/// - A continue deeper than one if, a second, or in an else arm, refused
///   as since 291 (*facet-wide*); so a continue under the mask, which
///   ntq_emit_jump makes a MOV of the continue block's index, is never
///   met (*V3D-only*).
/// 293: **Loops in loops and in arms.** Of item 3 (a return in a loop, a
/// switch in a loop, a loop in a loop or in an arm), 293 takes the loops
/// in loops and in arms, which vtn's needs_nloop for a break before a
/// case's end builds on; the returns and switches in loops are 294's.
/// - Which loops Mesa unrolls (*facet-wide*, process_loops,
///   nir_opt_loop_unroll.c:990-1160): the inner loop first (:1008-1013).
///   A loop with a loop left in it, of a count, is kept unless it breaks
///   after its first trip (breaks_after_first_iteration, :1108-1114; its
///   has_nested_loop set at `exit:`, :1159-1160), so a loop of two trips,
///   one once peeled, is unrolled with a kept loop in each copy. A loop
///   whose inner loop was unrolled waits a pass (:1019-1023): the walk is
///   read again with it unrolled where no loop is left in it
///   (`unroll_nested`).
/// - The inner loop judged with the outer's phis not known: a start of
///   the outer's counter has no count (nir_loop_analyze.c:1294-1300), and
///   the inner loop is kept. The outer's test, breaks and stores are its
///   own, not the inner loop's (`InnerLoops`).
/// - Each kept loop's phis past it and its breaks' values kept apart
///   from the loops around it while it is read (`kept_saves`).
/// - A loop in a selection's arm: kept, the arm of more than one block,
///   which nir_opt_peephole_select does not flatten (nir_opt_peephole_
///   select.c:539-542), nor nir_opt_collapse_if through it (:413-428). An
///   unrolled loop in an arm leaves blocks it may flatten. In nonuniform
///   control flow the loop is ntq_emit_nonuniform_loop's (nir_to_vir.c:
///   4787; *V3D-only*), under the selection's execute, which it leaves as
///   it was (:4697-4700, :4733-4736): 292's path, reached now.
/// - Divergence (*facet-wide*): a divergent inner loop in a uniform outer
///   one has an execute of its own, a uniform inner one under a divergent
///   outer one runs under the outer's.
/// - The program laid out with a loop around those that begin at the
///   same step (*V3D-only*).
/// Correction to 172: glslc_loop_in_loop, refused since, is unrolled,
/// both loops, the outer one of one trip once peeled.
/// Left out:
/// - A return or a switch in a loop, and a break before a case's end
///   (nir_lower_returns; vtn's needs_nloop) (*facet-wide*; 294).
/// - An outer loop's counter stepped in a loop in it, where Mesa unrolls
///   that loop and finds the outer's count in its next pass: refused
///   (*facet-wide*). Where the inner loop is kept, both are.
/// - An unsigned loop from a start that is no constant, a loop in it
///   unrolled, which only complex_unroll_single_terminator would take
///   (:1151-1155): refused, as at the top level since 292 (*facet-wide*).
/// - A conditional branch of no selection past a loop in an arm, refused
///   (*facet-wide*).
/// - As since 292: a test of a logical operation, an unsigned test from
///   a start that is no constant, a phi of bools past a loop or one of
///   more than four breaks, a continue deeper than one if, complex_
///   unroll's loops of a known count, arrays and scratch in a kept loop,
///   nir_opt_loop's other passes and nir_opt_gcm (*facet-wide*); the
///   hand-made path keeps no loop (*V3D-only*).
/// 294: **Switches in loops.** Of item 3, 294 takes the switches in
/// loops; a return in a loop and a break before a case's end, which both
/// need vtn's loop around a case and a phi of bools past the loop, are
/// 295's.
/// - A switch in a loop's body or continue construct (*facet-wide*): no
///   NIR node, each case an if in the loop's words on the ior of the
///   selector's ieqs of its literals, the default's on the inot of the
///   ior of the others' (vtn_structured_cfg.c:1697-1736, :1428-1455), as
///   a switch outside a loop is since 279. A case's branch to the loop's
///   continue target or merge block is the innermost loop's continue or
///   break (:840-853), a jump in the case's if. The merge block's code
///   goes on past the last if; where the merge block is a loop's header,
///   the ifs branch to it. In a loop that is unrolled, each copy's ifs on
///   a constant are taken out, and a case falling into the next is vtn's
///   fallthrough variable (:1708-1709, :1218, :1723-1726).
/// - In a uniform loop, a switch on a value that differs makes
///   nonuniform ifs, ntq_emit_nonuniform_if's under the execute mask
///   (nir_to_vir.c:4562-4570; *V3D-only*), as any if.
/// - nir_opt_algebraic's iand of a bool and its inot, false, and ior,
///   true (nir_opt_algebraic.py:1727, :1731; *facet-wide*): a switch's
///   merge phi, once flattened, selects on both.
/// Correction to 292: a selection flattened before a break, on the inot
/// of the break's condition, has its bcsels rebuilt on the condition
/// (bcsel(inot(a), b, c) to bcsel(a, c, b), :978), and nir_search
/// rewrites every use of the value it replaces (nir_search.c:733). The
/// walk left a phi past the loop naming the step it took out, which the
/// layout renamed to none, and the compile stopped on an index out of
/// bounds: a panic, which halts the board. glslc_loop_break_after_select
/// is that loop.
/// Correction to 279: glslc_switch_in_loop, refused since, is unrolled,
/// each case an if on a constant.
/// Left out:
/// - A return in a loop, and a break out of a case before its end, which
///   vtn wraps in a loop of its own (lower_returns_in_loop,
///   nir_lower_returns.c:83; needs_nloop, vtn_structured_cfg.c:868-876):
///   refused (*facet-wide*; 295).
/// - A case falling into the next in a kept loop: vtn's fallthrough
///   variable, a bool stored in a kept loop, refused (*facet-wide*).
/// - A switch in a loop whose merge block no case reaches, OpUnreachable
///   or not, which vtn never reads: refused (*facet-wide*).
/// - A continue in an if in a case: a continue deeper than one if,
///   refused as since 291 (*facet-wide*).
/// - vtn stores a fallthrough variable's false before the switch's
///   header block's code; the walk's inlined words store it before the
///   first case's if. No instruction between reads it: the same program.
/// - As since 293: an outer loop's counter stepped in a loop Mesa
///   unrolls, an unsigned loop from a start that is no constant with a
///   loop in it unrolled, and a conditional branch of no selection past a
///   loop in an arm; as since 292, a test of a logical operation, an
///   unsigned test from a start that is no constant, a phi of bools past
///   a loop or one of more than four breaks, complex_unroll's loops of a
///   known count, arrays and scratch in a kept loop, nir_opt_loop's other
///   passes and nir_opt_gcm (*facet-wide*); the hand-made path keeps no
///   loop (*V3D-only*).
/// 295: **Returns in loops, a break before a case's end, and bools past
/// a loop.** The rest of item 3.
/// - A return in a loop (*facet-wide*): nir_lower_returns' break
///   (lower_returns_in_block, nir_lower_returns.c:216-223), the value
///   stored to the return variable and the flag set, in the inlined
///   words; what follows the loop predicated on the flag
///   (lower_returns_in_loop, :83-102; predicate_following, :48-80). In a
///   loop in a loop, the loop around is broken on the flag in a block of
///   its own, which the inner loop's breaks go to ahead of its merge
///   block, whatever that block heads; past a loop in a case of a switch
///   in a loop, in its merge block. A return in a case of a switch in a
///   loop, or in an if there, breaks the same way, and glslc -O's
///   merge-return comes to the same code.
/// - A break out of a case before its end (*facet-wide*): vtn's loop of
///   the case (needs_nloop, vtn_structured_cfg.c:869-876, :1729-1733) is
///   taken away as v3d's nir_opt_loop and nir_opt_loop_unroll take it
///   (opt_loop_merge_break_continue, opt_loop_last_block,
///   is_block_singular; nir_opt_loop.c:69-98, :208-299, :18-24;
///   wrapper_unroll, nir_opt_loop_unroll.c:547-608): what follows an if
///   with an arm that breaks goes into its other arm, and the breaks left
///   at the arms' ends go. vtn's break at the loop's end is not made:
///   opt_loop_last_block takes it away as trivial, then walks the block
///   as one that ends in no jump (:219-232), which `lastBlock` does at
///   once. An inner if whose then arm is empty, which
///   nir_opt_collapse_if does not take (nir_opt_peephole_select.c:
///   426-428), is flattened.
/// - Bools in kept loops (*facet-wide*): one stored in a kept loop, as
///   vtn's fallthrough variable or a flag is, and a phi of bools past a
///   loop, each break's ~0 or 0 moved into the phi's register under the
///   execute mask (*V3D-only*: the moves).
/// Correction to 294 and 292: glslc_switch_return_in_loop and its _o0,
/// glslc_switch_mid_break_in_loop_o0, glslc_switch_loop_falls_o0 and
/// glslc_divergent_bool_exit, refused, are kept; glslc_switch_mid_break
/// and glslc_switch_merged_returns (279) come to what GLSL says, cell by
/// cell.
/// Left out:
/// - A return or a break in a loop of a count: a second terminator,
///   which only complex_unroll would take, as since 292
///   (glslc_return_in_loop, glslc_broken; *facet-wide*).
/// - A kept loop with a loop in it that a return or a break leaves
///   (`loopScan`): refused, the inlined words made all the same
///   (*facet-wide*).
/// - A case that breaks before its end and returns, or holds a loop's
///   jump: refused (*facet-wide*).
/// - A case whose break is left after nir_opt_loop, as where the block
///   past an if holds a phi, which is_block_singular does not take: Mesa
///   keeps the loop, a complex one; refused (*facet-wide*).
/// - A constant stored in an inner arm of a collapse-shaped if, a phi of
///   bools at a loop's header, and a kept selection's phi of bools:
///   refused as before (*facet-wide*).
/// - The inlined words keep the OpNames of an inlined helper, as since
///   278: names of ids no longer defined, which spirv-val reports;
///   facet's compiler reads no name (*facet-wide*).
/// - As since 294: a switch in a loop whose merge block no case reaches,
///   and a continue in an if in a case; as since 293: an outer loop's
///   counter stepped in a loop Mesa unrolls, an unsigned loop from a
///   start that is no constant with a loop in it unrolled, and a
///   conditional branch of no selection past a loop in an arm; as since
///   292: a test of a logical operation, an unsigned test from a start
///   that is no constant, a phi of more than four breaks, complex_
///   unroll's loops of a known count, arrays and scratch in a kept loop,
///   nir_opt_loop's other passes and nir_opt_gcm (*facet-wide*); the
///   hand-made path keeps no loop (*V3D-only*).
/// 296: **complex_unroll: loops of a count with one more way out.** A
/// for or while loop of a count with a break or a return besides its
/// test, refused since 292, is unrolled as Mesa unrolls it.
/// - The unroll (*facet-wide*): complex_unroll (nir_opt_loop_unroll.c:
///   337-456) on the words, before the walk reads them (`unroll.zig`):
///   each copy of the body in the other arm of the second terminator's
///   if in the copy before (complex_unroll_loop_body, :236-293;
///   move_cf_list_into_loop_term, :211-219), the copies the trip count
///   once peeled and one more (:355-386). The break is the arm's, or the
///   if's own branch to the loop's merge block. Each copy has ids of its
///   own and each decoration of the loop's ids; what the loop leaves is
///   a phi in the merge block of each copy's if. Blocks of one
///   predecessor ending in an OpBranch are joined first, as NIR's are.
/// - Which loops (*facet-wide*): as process_loops chooses (:1108-1157):
///   two terminators, the count's known (:1123-1146); a trip's cost,
///   measured as `checkLoopCost` measures one, times the trip count,
///   within max_unroll_iterations * 26 (check_unrolling_restrictions,
///   :898-931), or the loop kept and the words made again without that
///   unroll; an Unroll loop control past the cost, DontUnroll kept
///   (:901-905); a loop with a loop in it once the loops in it are
///   unrolled (:1112-1114, :1160). A break in an if in an arm is no
///   trivial loop if: kept (nir_loop_analyze.c:361-364).
/// - `most_nesting` is 8 + max_unroll_iterations + 1 = 25, the ifs a loop
///   of 16 trips is nested in; eight such loops a program
///   (`ComplexTrips.most_complex`). Mesa sets neither (*facet-wide*).
/// - 34 references, 7 new host tests (V3D: 675), 28 mutants each failing
///   a test. FacetBoth 1.142: "shipped complex loops", at -O.
/// Left out:
/// - Three terminators, which process_loops keeps (:1125, :1151); a break
///   on the counter, simple_unroll's (nir_loop_analyze.c:1356-1362;
///   :1119-1120); a do-while loop of a count with a break; a break on a
///   bool the loop stores into, a phi, which Mesa keeps a complex loop
///   (nir_loop_analyze.c:369-372): each refused (*facet-wide*).
/// - spirv-opt's phi of an OpUndef at -O is 0, as before: one select
///   more than nir_opt_undef leaves (*facet-wide*).
/// - An Unroll loop control past the walk's 512 steps or 25 nested
///   selections, and a ninth such loop in a program: refused, where Mesa
///   unrolls (*facet-wide*).
/// - As since 295: a kept loop with a loop in it that a return or a
///   break leaves, a case that breaks before its end and returns or
///   holds a loop's jump, a case whose break is left after nir_opt_loop,
///   a constant stored in an inner arm of a collapse-shaped if, a kept
///   selection's phi of bools, and the OpNames of an inlined helper; as
///   since 294, 293 and 292, the rest of 295's list but complex_unroll's
///   loops (*facet-wide*); the hand-made path keeps no loop (*V3D-only*).
/// 297: **Continues taken out, and 296's loops in loops as
/// process_loops takes them.** A continue anywhere in a loop's body is
/// taken out as Mesa takes it out.
/// - The lowering (*facet-wide*): nir_lower_continue_constructs
///   (nir_lower_continue_constructs.c:317-372), which spirv_to_nir runs on
///   each function (spirv_to_nir.c:7522), on the words before the walk
///   reads them (`functions.zig`'s `treeLoop`, `Continues`). A loop's body
///   is read into a tree, and each continue taken out, the loop's flag set
///   in its place: what follows the selection it ends an arm of moves into
///   the other arm, or into an if on the flag where it ended an arm of one
///   nested deeper (nir_simplify_loop, lower_jumps_in_if,
///   lower_jumps_in_cf_list; :107-270). Nothing follows an if both of
///   whose arms jump (cf_list_ends_in_jump, :89-105). The loop is made
///   anew from that tree, its continue construct as it was
///   (`Emit.emitTree`), the flag made only where an if loads it.
/// - From 291 to 296 the walk took a continue at a loop's top level
///   itself; it refuses any continue left now.
/// - Taken out: a continue deeper than one if, in an if in a case
///   (refused since 294), in a kept loop, of a loop in a loop, in a helper
///   called twice, of no merge instruction, in a do-while loop, in a loop
///   whose update is a ternary, in an arm spirv-opt puts past its merge
///   block, and with a block of the body past the continue construct.
/// - Found by review, 296's loops in loops as process_loops takes them
///   (nir_opt_loop_unroll.c:1104-1157, *facet-wide*):
///   - a complex loop whose count or start is the counter of an outer
///     loop the walk unrolls: 296 unrolled it for one trip's count in
///     every trip, wrong values. Refused, where Mesa keeps it until the
///     outer loop is unrolled and then unrolls each copy;
///   - one of one trip with kept loops in it is unrolled
///     (breaks_after_first_iteration, :1104-1114), kept in 296;
///   - a loop around one kept for its cost is kept too (has_nested_loop,
///     :1112-1114): the words are made again from the module's, where 296
///     left it unrolled. Each with the same values.
/// - 51 references, 5 new host tests (V3D: 680), 38 mutants each failing
///   a test. FacetBoth 1.143: "shipped continues" and "shipped kept
///   continues", at -O.
/// Left out:
/// - A continue in a loop with a return in its body: left, and refused.
///   Mesa takes it out before nir_lower_returns runs (vk_nir.c:302); at
///   -O spirv-opt has made a break of it, which is taken (*facet-wide*).
/// - A loop whose continue construct's blocks do not follow one another,
///   or end in a switch, and one whose body is no tree `listOf` reads: its
///   words whole, a continue in it refused (*facet-wide*).
/// - complex_unroll's copies as nir_opt_collapse_if nests them, each
///   copy all of the true arm of the one before: refused by the walk, as
///   since 159 (*facet-wide*).
/// - Not checked against Mesa: opt_loop_merge_terminators (nir_opt_loop.c:
///   649-713) and v3dv's force_indirect_unrolling.
/// - **Correction** to 296: a loop of a count that breaks on a bool it
///   stores into, ahead of the body's work (glslc_break_on_stored, _o0,
///   glslc_break_on_arm_stored_o0), is not kept by Mesa. v3dv's
///   preprocess runs v3d_optimize_nir with no unroll (v3dv_pipeline.c:
///   413, :443; nir_to_vir.c:2287, :2344-2348): nir_opt_loop merges the
///   break's if with the count's test (opt_loop_merge_terminators,
///   nir_opt_loop.c:648-713) and peels the first trip (:370-377), which
///   leaves no phi for find_loop_terminators, and nir_opt_loop_unroll
///   unrolls it by complex_unroll_single_terminator
///   (nir_opt_loop_unroll.c:1151-1153). Read, not run. Still refused:
///   that unroll is not ported (*facet-wide*).
/// - As since 296: three terminators, a break on the counter, a do-while
///   loop of a count with a break, an Unroll loop control past the walk's
///   bounds, and spirv-opt's phi of an OpUndef; as since 295, the rest of 296's list but a continue in an
///   if in a case (*facet-wide*); the hand-made path keeps no loop
///   (*V3D-only*).
/// 298: **Loops tested on && and ||, and loops of one break.** A loop
/// whose test is a logical and or or, refused since 292, and a loop of
/// no test whose one way out is a break at its top level, are kept where
/// Mesa keeps them.
/// - The count (*facet-wide*): find_trip_count (nir_loop_analyze.c:
///   1141-1366) of such a test, as try_find_trip_count_vars_in_logical_op
///   reads it (:1080-1132): a loop leaving where the test is false needs
///   an and, one leaving where it is true an or; each operand a
///   comparison of two values (nir_loop_analyze.h:96-105) with an
///   induction variable on one side, the first before the second, the
///   first of a constant limit taken, else the last found; the count not
///   exact. A limit no constant is judged as try_find_limit judges it
///   (:558-601), by `inductionFree`. No count is no limiting terminator
///   (:1334-1340): the loop is kept.
/// - The short circuit (`logicalOf`, *facet-wide*): an OpLogicalAnd or
///   OpLogicalOr; glslc's selection on the first operand whose merge
///   block has a phi of it and of the second, which the arm computes and
///   nir_opt_peephole_select flattens; that phi made a variable, as the
///   continue lowering leaves it, stored at the top level and in the arm
///   alone (`Shorts`, `ArmStore`). A load in the arm reads what was
///   stored before the selection (`Defined.arm`). The logical nots of the
///   selection's condition swap its arms.
/// - A break of a loop of no test: the then arm's, or the else arm's with
///   an empty then arm, as opt_if_simplification leaves it (nir_opt_if.c:
///   741-782). glslc -O's loop merge block ahead of the loop's last
///   blocks is read past (`merge_passed`). spirv-opt's loop test made the
///   way to the continue target, where the header tests nothing, is no
///   second terminator (`Continues.endsBody`).
/// - Which loops (*facet-wide*): no count, or one over
///   max_unroll_iterations + 1, of no Unroll loop control: kept. A count
///   within it, or an Unroll loop control: refused, where process_loops
///   unrolls the loop (nir_opt_loop_unroll.c:1112-1156):
///   complex_unroll_single_terminator (:466-538) for a logical test,
///   simple_unroll (:105) for an exact count. The one over is nir_opt_
///   loop's peel of the first trip (opt_loop_peel_initial_break,
///   nir_opt_loop.c:413-495).
/// - 37 references, 3 new host tests (V3D: 683), 32 mutants each failing
///   a test. FacetBoth 1.144: "shipped logical loops", at -O.
/// Left out:
/// - The unrolls above: refused, for 299 (*facet-wide*).
/// - A logical test beside a second way out, or with a loop in the loop;
///   an operand that is a logical not, which nir_opt_algebraic folds into
///   a comparison where it is used once (nir_opt_algebraic.py:745-754);
///   an unordered comparison; a short circuit's phi of a constant way,
///   bcsel(a, b, false); a bool stored in the arms of two selections; a
///   continue beside a test that ends the body, which glslc makes none
///   of: each refused (*facet-wide*).
/// - As since 297: a continue in a loop with a return in its body, a
///   continue construct whose blocks do not follow one another, complex_
///   unroll's copies as nir_opt_collapse_if nests them, a complex loop
///   counted by an outer loop the walk unrolls, opt_loop_merge_terminators
///   and v3dv's force_indirect_unrolling not checked; as since 296 and
///   before, the rest of 297's list but a test of a logical operation
///   (*facet-wide*); the hand-made path keeps no loop (*V3D-only*).
/// 299: **Loops of one terminator unrolled.** A loop tested on && or ||,
/// or of no test but one break at its top level, of a count within
/// max_unroll_iterations, refused at 298, is unrolled as Mesa unrolls it,
/// and kept or unrolled as nir_opt_loop's peel of its first trip decides.
/// - The unroll on the words (`unroll.zig`, *facet-wide*):
///   complex_unroll_single_terminator (nir_opt_loop_unroll.c:466-538)
///   with its count + 1 copies of the code ahead of the terminator, and
///   simple_unroll (:105) of a lone break. A test at the header is kept
///   in each copy (`Kind.kept_test`): a selection whose true way, the
///   break, goes to the copy's merge block, an inot of the test where
///   its true way was the body, as opt_if_simplification leaves the
///   terminator (nir_opt_if.c:741-782); the rest of the copy and the
///   copies after it its false way (complex_unroll_loop_body, :222-234,
///   :261-289). A short circuit in the code ahead of the test is copied
///   with it (`laterIn`); a branch from it to the continue target is
///   refused. A lone break's copies end at its selection
///   (`Kind.no_test`), a value of its arm read past the loop refused.
///   glslc -O's merge block ahead of the loop's last blocks is put past
///   them first (`mergeLast`).
/// - The peel (`peelOf`, *facet-wide*): should_peel_initial_break
///   (nir_opt_loop.c:352-410). None of a do-while loop, marked where its
///   break is a way back too (vtn_structured_cfg.c:1226-1236); else a
///   header phi of a constant way back, of any width, a bool's too
///   (:331-350), or the condition folded and work past the if.
///   can_constant_fold (:301-327, `foldable`): constants, header phis
///   that come in with one, a variable the loop does not store into that
///   holds one, and scalar operations of them in any block but an inner
///   loop's, a short circuit's arm flattened; yes, no or not known
///   (`Known`). The if is the first control flow past the header block
///   where every selection ahead of it is its condition's short circuit,
///   flattened (`shortsOf`). Unsure where another selection is ahead of
///   it, the test is of the update def, or the fold or the constant way
///   back is not known.
/// - The short circuit flattened (`armOps`, *facet-wide*): its arm, at
///   v3d's limit of 24 (nir_to_vir.c:2273-2278), of comparisons,
///   logical and arithmetic operations, conversions, selects, selections
///   of them, and loads of inputs, push constants and the function's own
///   variables. A texture is never flattened (nir_opt_peephole_select.c:
///   319): the terminator a phi of no count, which Mesa keeps.
/// - Which loops (`oneTerminator`, *facet-wide*): a count over
///   max_unroll_iterations once peeled, of no Unroll: kept; within it:
///   unrolled, the cost of the trips left judged (:924-928). An unsure
///   peel: refused, kept where either count is over. Unroll: unrolled at
///   any count, peeled or not (check_unrolling_restrictions, :901-902),
///   within the walk's own bounds; one nir_opt_loop peels a trip at a
///   time (nir_opt_loop.c:361-364) of no count here: refused, never kept
///   (`Loop.peels`); of no count and a condition that does not fold:
///   kept, process_loops unrolling no loop without a limiting terminator
///   (nir_opt_loop_unroll.c:1112-1114).
/// - Found by review before the commit, each now with a reference: an
///   Unroll loop over the limit kept or refused, which Mesa unrolls; one
///   peeled away kept; a short circuit's arm nir_opt_peephole_select
///   does not flatten read as an iand; a variable the loop does not store
///   into, an operation `foldable` does not read and a load through a
///   chain taken for values that do not fold; a header phi of a vector
///   whose way back is a constant not seen.
/// - **Correction** to 298: glslc_logical_count17, refused at 298 as a
///   loop Mesa unrolls, is kept: should_peel_initial_break peels it not,
///   can_constant_fold folding no test of a varying, and 17 is over the
///   limit (nir_opt_loop_unroll.c:899-931). glslc_logical_forced stays
///   refused, as a loop process_loops unrolls into 65 copies, past
///   most_nesting.
/// - 51 references, 3 new host tests (V3D: 686), 64 mutants each failing
///   a test; four more change nothing: a copy fewer or more past the
///   count, which the walk folds away, `mergeLast` taking a merge block
///   that is a loop block, which none is, and a do-while loop refused only
///   on a constant way back known, not known only where an arm, ahead of
///   its test, takes it off that path. FacetBoth 1.145:
///   "shipped unrolled loops", at -O.
/// Left out:
/// - A peel that turns on a selection ahead of the terminator being
///   flattened, on the work past a test of the update def, on what
///   `foldable` does not read, or on the constant way back of a variable
///   stored into in an arm: refused, kept where both counts are over
///   (*facet-wide*).
/// - A loop peeled on a test that folds on the first trip but not on
///   later ones: its copies in the taken arm of a selection on a known
///   bool, which the walk refuses where it holds a selection kept (since
///   273): refused (*facet-wide*).
/// - A short circuit in a loop's test whose arm nir_opt_peephole_select
///   may not flatten as far as the walk knows (an extended instruction, a
///   buffer's load, a call, a loop, more than six operations) or does not
///   (a texture, an image): refused, where Mesa keeps those it does not
///   flatten (*facet-wide*).
/// - A do-while loop of a count within the limit, its test at the end of
///   its body: refused (*facet-wide*).
/// - A lone break's arm that is a block of its own, whose value is read
///   past the loop, which glslc makes none of: Mesa clones it into the
///   last copy (:499-528); refused (*facet-wide*).
/// - An Unroll loop whose copies nest past the walk's most_nesting, or
///   whose steps run past most_steps: refused (*facet-wide*).
/// - opt_loop_merge_terminators (nir_opt_loop.c:649-713) and the loops
///   that break on a bool they store into, for 300 (*facet-wide*).
/// - As since 298: a logical test beside a second way out or with a loop
///   in the loop, an operand that is a logical not, an unordered
///   comparison, a short circuit's phi of a constant way, a bool stored
///   in the arms of two selections, a continue beside a test that ends
///   the body; as since 297 and before, the rest of 298's list
///   (*facet-wide*); the hand-made path keeps no loop (*V3D-only*).
/// 300: **nir_opt_loop's merge of terminators, and a known bool's arm
/// that holds a kept selection.** A loop whose test is followed straight
/// away by the if of a break, or whose breaks follow one another, has
/// them merged as nir_opt_loop merges them before any loop is unrolled,
/// and is unrolled, kept or refused as one of the merged terminators.
/// - The merge on the words (`merge.zig`, *facet-wide*):
///   opt_loop_merge_terminators (nir_opt_loop.c:648-713). Two basic
///   terminators (:604-631), the second straight after the first: its
///   condition the ior of the two, their iand where both break on false
///   (merge_terminators, :553-598); the first a branch to its merge
///   block. In Mesa's order: in the first round of v3d_optimize_nir
///   (nir_to_vir.c:2287) the body's terminators that break the same way,
///   left to right, until a merge takes the block between out of the
///   list the walk holds (nir_opt_loop.c:720; nir_control_flow.c:
///   698-757), then the test into the first of them where it is still
///   one and breaks the test's way; in each later one, once
///   opt_if_simplification has made each else arm's break one on the
///   inot (nir_opt_if.c:741-782), the leftmost that can be, an ior: two
///   breaks past a test come to ior(ior(b, a), the test's inverse), a
///   third to ior(c, that). The inverse as nir_opt_algebraic leaves the
///   inot (nir_opt_algebraic.py:745-754, :1736; vtn_alu.c:953-985), an
///   flt's or fge's where its operands are numbers as far as
///   `fpClassOf` knows, else an OpLogicalNot. Not where
///   nir_lower_vars_to_ssa makes a phi past the loop (:654-658): a
///   variable read past it, or in it where a loop around it comes back,
///   or an output, stored where a break may follow, or a return's flag.
///   Between the two only what nir_opt_loop takes (:688-700) and
///   nir_opt_peephole_select then flattens: operations,
///   loads of inputs, FragCoord, PointCoord, Layer and PrimitiveId among
///   them as v3dv makes them (v3dv_pipeline.c:367-373), push constants,
///   samplers, images and variables nir_lower_vars_to_ssa takes out,
///   stores into those; past 24 operations, counted no fewer than Mesa
///   counts (`peepholeCount`), merged with no merge across them later.
///   A test on true, glslc's while (true) at -O0, taken away as
///   nir_opt_dead_cf takes it.
/// - The walk (*facet-wide*): an operand that is the inot of a flt or an
///   fge, or an unordered comparison, passed over in a merged test
///   (`logicalCount`); a variable's header phi only where it is read
///   (`phiLive`, nir_phi_builder.c:219-236); a copy's test of a known
///   count folded in the arm's cost; a loop with a loop in it waits for
///   it (`Loop.complex_waits`); a known bool's arm that holds a kept
///   selection where the if was (opt_constant_if, nir_opt_dead_cf.c:
///   72-112), refused until 300.
/// - Found by review, each fixed with a reference: the code between run
///   without asking whether Mesa flattens it (a storage buffer's load);
///   the test merged first, a grouping whose count differs; only OpPhi
///   taken for the phi past the loop; a derivative, a built-in and an
///   interpolation taken for operations; no inverse of feq, of an
///   equality of bools, of an inot or of an unordered comparison; a break
///   block's OpLine refused. By a second: each pair merged in the first
///   round, where Mesa's walk ends at the first merge whose block between
///   holds an instruction; reads past an inner loop looked for only up to
///   its header, a store merged into the first break's way that the
///   outer loop's next trip read; an atan counted one; gl_FragCoord taken
///   for a system value; an flt of numbers made an OpLogicalNot.
/// - Corrections: to 296, glslc_break_on_stored, _o0,
///   glslc_break_on_arm_stored_o0 and glslc_break_on_counter are merged
///   and unrolled, glslc_break_cheap kept (8 trips, none peeled); to 297,
///   glslc_once_kept_inner is kept, of two trips; to 298,
///   glslc_logical_unordered is kept.
/// - 63 references, 8 new host tests (V3D: 694), 68 mutants, 66 failing
///   a test; four more change nothing on a module the V3D takes and
///   stay: the first if's blocks named by its branch alone, no phi past
///   the second, an OpCopyObject between two breaks, and a float's width
///   (no Float64 or Float16 here). FacetBoth 1.146: "shipped merged
///   loops".
/// Left out:
/// - Code between two terminators that Mesa merges and keeps the first
///   if around (a buffer's or the workgroup's load), or across a
///   selection a short circuit flattens: not merged (*facet-wide*).
/// - A store into a variable nir_lower_vars_to_ssa takes out where a
///   vector is indexed by a value: not merged (*facet-wide*).
/// - A store ahead of every break of a loop of no test, which needs no
///   phi: not merged (*facet-wide*).
/// - At most 16 terminators of a loop merged, from its header on, at its
///   top level (*facet-wide*).
/// - The iand of two that break on false unrolled into copies nested
///   deeper than `collapseOf` takes nir_opt_collapse_if's: refused
///   (*facet-wide*).
/// - A peel that turns on Floor or a conversion, which `foldable` does
///   not read: refused (glslc_merge_equal; *facet-wide*).
/// - An instruction between two terminators nir_opt_cse or
///   nir_opt_copy_prop takes out, taken for one left: the walk of the
///   list ends where Mesa's goes on (*facet-wide*).
/// - What nir_analyze_fp_class knows past constants, converted integers,
///   negations, absolute values and their sums and products: the inot of
///   an flt or fge kept an OpLogicalNot (*facet-wide*).
/// - A push constant's load in the first if, which Mesa flattens only
///   once it is a load_uniform, in the compile's rounds: flattened at
///   once, later merges across it in another order (*facet-wide*).
/// - Two comparisons alike, each used once in the words, that
///   nir_opt_cse makes one used twice: swapped here, where Mesa keeps the
///   inot (*facet-wide*).
/// - As since 299, the rest of its list but the merge (*facet-wide*);
///   the hand-made path keeps no loop (*V3D-only*).
/// 301: **Loops of three ways out or more kept.** A loop of three ways
/// out or more, refused since 296, is kept where two of them are breaks
/// find_trip_count finds no count of.
/// - Why (*facet-wide*): of two of no count the loop's count is not exact
///   (nir_loop_analyze.c:1335-1340, :1362), so no simple_unroll;
///   process_loops deletes the terminators of a known count but the
///   limiting one (nir_opt_loop_unroll.c:1026-1058), which leaves three
///   at least, and unrolls a loop of two or one alone (:1123-1155): it
///   keeps it. `loopScan` keeps such a loop where two of its ways out
///   pass `uncountedTest` or `inductionFree`; not of LoopControl's
///   Unroll, which nir_opt_loop peels while its test folds
///   (nir_opt_loop.c:361-364).
/// - **Correction** to 296 and 300: glslc_three_ways is kept;
///   glslc_merge_nested_read_o0 is refused for its inner loop's breaks on
///   the outer loop's counter and on a variable the outer loop carries,
///   not for its three ways out.
/// - 9 references, 1 new host test (V3D: 695), 6 mutants each failing a
///   test. FacetBoth 1.147: "shipped three ways".
/// Left out:
/// - Three ways out, one or none of no count, which process_loops trims
///   to two or one and unrolls: refused (glslc_three_counted;
///   *facet-wide*).
/// - An Unroll loop of three ways out: refused (glslc_three_unroll;
///   *facet-wide*).
/// - An inner loop's break on the outer loop's counter, which
///   try_find_limit may bound (nir_loop_analyze.c:558-601), or on a
///   variable the outer loop carries: refused (*facet-wide*).
/// - nir_opt_loop's peel of a kept loop's first trip: read as the words
///   have it, as since 291 (*facet-wide*).
/// - As since 300, the rest of its list (*facet-wide*); the hand-made
///   path keeps no loop (*V3D-only*).
/// 302: **Terminators of a known trip count deleted.** process_loops
/// deletes each terminator of a known trip count but the limiting one,
/// where its arm that goes on is empty (nir_opt_loop_unroll.c:1026-1058);
/// the words are read again without it.
/// - Why (*facet-wide*): a loop's break on its counter beside the test,
///   refused since 296 where both had a count, is a loop of one
///   terminator once the other is deleted, simple_unroll's
///   (:1119-1121); of three ways out or more, one of no count, it is one
///   of two, complex_unroll's (:1123-1149).
/// - Which limits: the fewest trips, of as many the first in the list
///   (find_trip_count, nir_loop_analyze.c:1352-1359), a break ahead of
///   the test the peel has made the last. `planLoop` counts each break on
///   a comparison of an induction variable and a constant as the test,
///   and asks for the first beaten by another of a known count to be
///   deleted (`Loop.deletes`); `readUnrolled` takes it out of the words
///   (`merge_terminators.deleted`): the test's branch made one to the
///   body, or an if's OpSelectionMerge, branch and break block taken
///   out, and the pair of the way that went out of each phi past the
///   loop (nir_control_flow.c:453, :477-479).
/// - Mesa goes on to unroll in the same call
///   (nir_opt_loop_unroll.c:1059-1149), with no peel between; the walk reads the words again as a later pass would, to
///   the same program, each -O0 loop with a terminator deleted its
///   twin's code.
/// - A loop of three ways out or more where none is deleted, over the
///   limits, is kept, as any loop over them (since 291); refused before
///   where `loopScan` did not keep it.
/// - **Correction** to 301: glslc_three_counted is unrolled, its break
///   on the counter past the test's count deleted.
/// - 28 references, 2 new host tests (V3D: 697), 17 mutants each failing
///   a test. FacetBoth 1.148: "shipped deleted breaks".
/// Left out:
/// - A count the walk worked out on a trip of a loop around it, which
///   Mesa finds no constant of: no deletion, refused, as complex_unroll's
///   (glslc_deleted_nested; *facet-wide*).
/// - A loop in the loop, which process_loops unrolls first and deletes
///   in a later pass (:1023-1026): refused (glslc_deleted_inner;
///   *facet-wide*).
/// - A loop of no test and three ways out or more, or of a do-while's
///   test, or not peeled: no deletion, kept or refused as before
///   (glslc_no_test_counted_o0; *facet-wide*).
/// - A break whose arm holds code, or whose arm that goes on is no
///   empty one: not deleted (*facet-wide*).
/// - A logical operation of comparisons, whose count is not exact
///   (nir_loop_analyze.c:1172-1186), taken for none: one of a known count
///   it limits is not deleted where Mesa deletes it (*facet-wide*).
/// - A lone break on the counter past its step, which the walk does not
///   peel as Mesa does: refused, a loop whose test such a break limits
///   too (*facet-wide*).
/// - As since 301, the rest of its list (*facet-wide*); the hand-made
///   path keeps no loop (*V3D-only*).
/// 303: **Do-while loops with breaks unrolled.** A do-while loop with a
/// break ahead of its test, refused since 296, is unrolled as
/// process_loops unrolls it.
/// - Why (*facet-wide*): vtn marks it do_while, its test in the continue
///   construct a way back (vtn_structured_cfg.c:1226-1236), so
///   nir_opt_loop peels none but one asked to be unrolled
///   (nir_opt_loop.c:361-368), and its breaks come in the list in the
///   order of the body and its test last, as a for loop's once peeled.
///   `planLoop` counts them as it counts a for loop's (since 302): those
///   of a known count but the limiting one deleted, the test too; then
///   simple_unroll's, or complex_unroll's of two terminators, the test
///   the limiting one and second.
/// - complex_unroll's copies: its count and one more of the whole body
///   (limiting_term_second, nir_opt_loop_unroll.c:355-386), the test's if
///   left empty in each, the last copy's way out what the test would have
///   left with (`unroll.Kind.do_while`).
/// - A do-while loop's test deleted (`merge_terminators.deleted`) is the
///   branch back to the header; refused at 302. `deleted` takes no
///   header any more.
/// - Over max_unroll_iterations or the cost, it is kept, a break each.
/// - **Correction** to 296: glslc_break_do_while is unrolled.
/// - 28 references, 1 new host test (V3D: 698), 14 mutants each failing
///   a test. FacetBoth 1.149: "shipped do-while breaks".
/// Left out:
/// - A do-while loop asked to be unrolled with a break, which
///   should_peel_initial_break may peel on that break (nir_opt_loop.c:
///   361-364): refused (glslc_do_while_unroll; *facet-wide*).
/// - A test of no count with a break of one, complex_unroll's with the
///   limiting one first (nir_opt_loop_unroll.c:387-451): refused, as of a
///   for loop (glslc_do_while_uncounted_test; *facet-wide*).
/// - At -O0, a loop with a break in a loop that stores its counter, whose
///   value the walk does not take for one in the words: refused, as of a
///   for loop (glslc_do_while_nested_o0; *facet-wide*).
/// - `do ... while (false)` with a break, wrapper_unroll's
///   (nir_opt_loop_unroll.c:1061-1078), and a branch on a constant true at
///   -O0: refused as before (glslc_do_while_false; *facet-wide*).
/// - As since 302, the rest of its list (*facet-wide*); the hand-made
///   path keeps no loop (*V3D-only*).
/// 304: **Loops with breaks in loops at -O0.** A loop of a count in a
/// loop the walk unrolls, whose counter glslc -O0 keeps in a variable,
/// is counted from the words as at -O.
/// - Why (*facet-wide*): nir_lower_vars_to_ssa, which v3d_optimize_nir
///   runs ahead of the unroll (nir_to_vir.c:2240, :2347; v3dv_pipeline.c:
///   413), makes the counter a header phi, its value on the way in the
///   constant the block that enters the loop stores last. So its count
///   is of the words, the same in each trip of the loop around, and
///   process_loops unrolls it as at -O. The walk took the start it worked
///   out on a trip for one not in the words, and refused the loop where
///   it unrolled its words (since 297).
/// - `enteringConstants`: of each variable, whether the last store into
///   it in the block the loop is entered from is of an OpConstant. A
///   counter stored farther up, or of the counter of the loop around, is
///   still refused.
/// - **Correction** to 303: glslc_do_while_nested_o0 is unrolled, and so
///   is a for loop's (glslc_nested_break_o0).
/// - 12 references, 1 new host test (V3D: 699), 4 mutants, 3 failing a
///   test; the fourth, the scan of the block not stopped at its end,
///   reads only past it and changes nothing. FacetBoth 1.150: "shipped
///   nested breaks", at -O0.
/// Left out:
/// - The counter stored a constant ahead of an if before the loop, the
///   block that enters it storing nothing, where Mesa's phi is the same
///   constant: refused (glslc_nested_far_init_o0; *facet-wide*).
/// - A start of the counter of the loop around: refused, where Mesa keeps
///   it until the loop around is unrolled (since 297;
///   glslc_nested_var_init, _o0; *facet-wide*).
/// - As since 303, the rest of its list but this (*facet-wide*); the
///   hand-made path keeps no loop (*V3D-only*).
/// 305: **Wrapper loops taken out.** A loop that never comes back,
/// `do { ... } while (false)` or one whose body ends in a break, is
/// taken out as nir_opt_loop_unroll's wrapper_unroll takes it.
/// - Why (*facet-wide*): process_loops unrolls such a loop, of no
///   limiting terminator and none complex, whatever its cost or the loops
///   in it, but not one marked DontUnroll (nir_opt_loop_unroll.c:1024,
///   :1061-1076); of more than three terminators it keeps it (:565-566).
///   The walk refused one of no break or of one, and kept one of two or
///   three as a loop.
/// - `wrapper.unwrapped`, on the words before the walk reads them, past
///   `merge_terminators` as nir_opt_loop runs first: each terminator's
///   if a selection whose merge block is a new one past the loop's
///   blocks, the first the loop's merge block; the break a branch to it,
///   the code past the if in the arm that goes on (:571-590), the end of
///   the body a branch to the innermost. What the loop leaves is a phi in
///   each of those blocks. The if's old merge block and the continue
///   target's code are joined to the block before, as NIR's blocks are
///   one there (nir_cf_reinsert, nir_control_flow.c:815;
///   stitch_blocks, :567-600).
/// - Its terminators as find_loop_terminators finds them (nir_loop_
///   analyze.c:335-392): an if at the top level of the body whose arm
///   ends in a break or which breaks itself, the loop's header test too.
///   A break deeper makes the loop complex: kept. A condition of an && or
///   ||, a phi in the words, is unrolled, a bcsel by then where
///   nir_opt_peephole_select flattens it (nir_to_vir.c:2268-2279).
/// - **Correction** to 273: glslc_do_while_false is taken out, not
///   refused.
/// - 32 references, 5 new host tests (V3D: 704), 16 mutants each failing
///   a test. FacetBoth 1.151: "shipped wrapper loops".
/// Left out:
/// - One of more than three terminators, which Mesa keeps: refused, a
///   loop of five ways out (glslc_wrapper_four; *facet-wide*).
/// - A discard in one, which vtn makes a demote and a break of the loop
///   with v3dv's discard_is_demote (vtn_structured_cfg.c:1262-1273,
///   v3dv_pipeline.c:219), a terminator whose break's arm holds code:
///   refused (glslc_wrapper_discard; *facet-wide*).
/// - One holding a switch or a return: left to the walk (*facet-wide*).
/// - The condition of an && or || past what nir_opt_peephole_select
///   flattens, which Mesa leaves a phi and so keeps the loop: unrolled
///   here, of the same values (*facet-wide*).
/// - As since 304, the rest of its list but this (*facet-wide*); the
///   hand-made path keeps no loop (*V3D-only*).
/// 306: **A selection after a discard.** A program that drops the pixel
/// and then branches again is compiled: the walk never came back from it.
/// - Why (*facet-wide*): past the merge block of a selection whose arm
///   drops the pixel the walk stayed in that arm's region (since 171).
///   Since 207 a selection after it could be given that region back as
///   its own, and with it as the region it is in; since 291 `madeHere`
///   walks the regions at each varying read, and `dominates` in the
///   passes after the read: neither ended. No program FacetBoth ships had
///   a selection after a discard.
/// - The merge block is where the selection was, as on the other way
///   there: nir_opt_peephole_select's terminate_if is in the block the if
///   was in (since 139).
/// - A loop of a few trips that drops the pixel, which v3dv's NIR has as
///   a demote and a break of the loop (vtn_structured_cfg.c:1262-1273),
///   a terminator nir_is_trivial_loop_if takes, as it looks at jumps
///   alone (nir_loop_analyze.h:72-92), is unrolled here with a
///   terminate_if each trip: the pixels written are the same.
/// - 14 references, 1 new host test (V3D: 705): each region opened in
///   one before it, and the first reads on a thread of their own, so a
///   read that never ends fails the test rather than holds the tests up.
///   Of 2 mutants 1 fails it, the fix taken out; 1, the region set to
///   none, is equivalent: the walk takes a discard only in a selection
///   of the top or one that is all of another's arm, where no step comes
///   between its merge block and the other's.
///   FacetBoth 1.152: "shipped discard selections".
/// Left out:
/// - A loop kept as a loop that drops the pixel, a demote and a break
///   in v3dv: refused (glslc_kept_discard; *facet-wide*).
/// - A derivative past an unrolled loop that drops the pixel, of a value
///   the loop makes: in v3dv a demoted helper pixel's break leaves it at
///   its trip, here it runs every trip. Not compared (*facet-wide*).
/// - As since 305: the rest of its list (*facet-wide*); the hand-made
///   path keeps no loop (*V3D-only*).
pub const LIBRARY_REVISION = 306;
