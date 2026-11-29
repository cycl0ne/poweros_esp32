# facet.library against Vulkan 1.0: what it does not have

facet.library draws in three dimensions the way Vulkan does - an instance,
physical devices, their memory, buffers and images, render passes,
pipelines, descriptor sets, command buffers played on a queue, and
swapchains that show what is drawn on a screen or in a window. It is not
Vulkan, and does not try to be: it is a library of the same shape, small
enough to be read, with the parts a machine of this size cannot pay for
left out.

This document is the list of what is left out, as of **facet.library
1.74**, so that a program need not find out by failing. It covers the API.

> **Stale as of 1.79, and four of its numbers are wrong.** The jump table
> holds 126 entries and not 124; core coverage is 113 of ~137, so 24 core
> commands are absent and not 2 (the "137 against 124" below double-counts
> thirteen non-core names); twenty feature fields differ between the cores
> and the V3D, not sixteen; and the headline immediately after this - that
> there is no shader compiler - has been false since 1.76. See
> **`facet-vulkan10.md`**, which is written against 1.79 and carries the
> corrections and the work that follows from them. Re-basing this document
> is item 1 of that list.
What a program *can* do is in the function documentation, one file a call,
and in the generated reference (`sdk/docs/autodocs/facet.md`).

The one absence that shapes all the others: **there is no shader
compiler.** A shader is a Zig function of the program, found in a module
stamped `FCTZ` (`sdk/libs/facet/shader.zig`), and called through a function
pointer. There is no SPIR-V, no GLSL, and no compiler for the QPUs of the
BCM2712's V3D, which runs only a fixed handful of fragment forms
(`shader.fixedFragment`) and hands anything else back to the cores.

| Where | What |
|---|---|
| `sdk/fd/facet_lib.fd` | The whole jump table, one line a function: 124 entries |
| `sdk/libs/facet/facet.zig` | The structures and enumerations a program passes |
| `sdk/libs/facet/shader.zig` | Shaders as functions: the stages, their inputs, the fixed forms |
| `sdk/libs/facet/texture.zig` | How a texture is kept and sampled, by a fixed form and through a sampler |
| `src/disk/libs/facet/` | The library: one file a call, its limits in its own documentation |
| `src/disk/libs/facet/driver/cpu/` | The cores' driver: the tiled rasterizer |
| `src/disk/libs/facet/driver/v3d/` | The V3D's driver, a module in `LIBS:facet/` |

Of Vulkan 1.0's roughly 137 core entry points, facet has 124. Two of the
absent ones, `GetInstanceProcAddr` and `GetDeviceProcAddr`, do not apply to
a library called through an LVO table.

What a device will and will not do is answered by
`GetPhysicalDeviceFeatures` (since 1.24), which is Vulkan's call with a
structure of facet's own: a field wherever a create call can refuse
something, and no field for what the library has no call for at all.
Sixteen of its fields differ between the cores and the V3D, which is the
reason a program that wants the GPU should ask rather than take the first
device listed.

Nothing below is a defect: every refusal is checked and answered, and the
limits are stated in the documentation of the call that enforces them.
The answer is `error_validation_failed` where Vulkan does not let a
program ask that of a device whose features, limits or surface say what
this one's do, and `error_feature_not_present` where Vulkan does and
facet does not do it (since 1.133; `error_feature_not_present` for both
before - and since 1.134 for what answered `error_initialization_failed`,
or a memory code where no memory had run out).

## Samplers, and what a sampler still cannot ask for

Since 1.28 there are samplers: `CreateSampler`, `DestroySampler`, the
`sampler` and `combined_image_sampler` descriptors, and the fixed forms
that read the sampler bound beside the texture rather than what the program
was compiled with - `shader.FixedKind.texture_sampled` and
`texture_shadow`, and since 1.49 `texture_array_sampled`,
`texture_cube_sampled` and `texture_3d_sampled`. Through one a sample has
what a fixed form's has not: the two levels round a point mixed, a bias on
the level and a clamp, mirrored and bordered edges, up to
`max_sampler_anisotropy` samples along the longer axis, and a comparison
with a reference in place of a colour. A generated shader compares too
since 1.143 (`ir.Build.sampleCompared`, SPIR-V's
OpImageSampleDrefImplicitLod), on the cores and on the V3D. All five of Vulkan's address modes
are taken, and a sampler the set layout holds of its own
(`immutable_samplers`).

A fixed form's own sampling is still a choice made at compile time
(`texture.Sampling`: the format, `nearest` or `bilinear`, `wrap` or
`clamp`), and the forms that have one are untouched - that path is fixed
point and a quad at a time, where a sampler's is floats and a pixel at a
time. What is left out:

- **Only the cores sample through a sampler.** The V3D's fragment programs
  are fixed, and none of them reads one, so a pipeline whose form wants a
  sampler is refused there and drawn on the cores
  (`PhysicalDeviceFeatures.samplers`), as a dropping form is. On the V3D
  the TMU is still set from the form's `sampling`.
- A cube read through a sampler reads **over its seams** since 1.60
  (`texture.Texture.sampleCubeBy`), as the fixed form `texture_cube` has
  since 1.46: a tap past a face's edge comes from the face beside it, at
  the texel the direction falls on, so a bilinear sample on a seam mixes
  the texels either side of it and a comparison counts what passed either
  side. The sampler's address modes say nothing of a cube, which has no
  edge of its own; everything else it says - the levels, the bias and
  clamp, the mipmap mode, anisotropy, the comparison - says it here too.
  A quad whose four pixels fall on different faces reads the first level,
  as the fixed forms have it. Until 1.60 such a sample was taken inside
  the one face.
- An array of cubes reads a sampler since 1.53
  (`shader.FixedKind.texture_cube_array_sampled`), at the four
  coordinates `texture_cube_array` takes: the direction, and which cube,
  the nearest there is. Over that cube's seams since 1.60, as a single
  cube's sampled form reads over its own.
- There is no border colour but transparent black, opaque black and opaque
  white, which are all of Vulkan 1.0's six: an int border and a float
  border are the same here, a texel being read as 0 to 1 whatever its
  format. A border of the program's own choosing is an extension
  (VK_EXT_custom_border_color) and is not here.
- `SamplerCreateInfo.unnormalized_coordinates` places the sample in the
  texture's own texels rather than 0 to 1 across it (since 1.67), where
  the device says it reads them
  (`PhysicalDeviceFeatures.unnormalized_coordinates`: the cores do, the
  V3D reads no sampler at all). Vulkan allows little beside it, and each
  of those is `error_validation_failed` on any device (since 1.134;
  `error_initialization_failed` before): one filter for both,
  `nearest` mipmapping with `min_lod` and `max_lod` 0, no anisotropy, no
  comparison, and `address_mode_u` and `address_mode_v` either
  `clamp_to_edge` or `clamp_to_border`. A 3D texture's `r` is then counted
  in slices, which Vulkan does not have at all.
- **An image view's channels may be swizzled** since 1.120, on either
  device (`ImageViewCreateInfo.components`): every read of the view's
  texels takes each channel from where the swizzle says, or 0 or 1, the
  border and a comparison's result included. A fixed form compiled for
  the view's format draws one that swizzles through the run-time
  sampler, a pixel at a time, rather than by its fast path. A framebuffer
  takes no view that swizzles. On the V3D the TMU swizzles, unchecked on
  the board so far.
- **A depth or a stencil reads (D, 0, 0, 1)** since 1.121, as Vulkan
  converts one, through every view, where it read a grey (D, D, D, 1)
  before (docs/facet-vulkan10.md item 89): its top 8 bits through the
  colour path, as every format's channels are, and all 16 through
  `texture.Texture.partsAt` and a comparison.
- **A view may be of another format than its image's** since 1.131, on
  the cores (IMAGE_CREATE_MUTABLE_FORMAT): one Vulkan has compatible
  with the image's, of the same bytes a texel or the other of a pair of
  block formats, reading and writing the same bytes its own way - an
  R8G8B8A8 image's four bytes as one R32_UINT, or with red and blue the
  other way round as B8G8R8A8. Such an image keeps its texels as they
  lie, B8G8R8A8's and R8G8B8A8's as the 32 bits of their word rather
  than spread over 64. Not where a compatible format the image's usage
  could be viewed through is kept unpacked (B4G4R4A4 beside an R5G6B5 to
  sample), and not on the V3D, which refuses the flag until v3dv's view
  format is ported (docs/facet-vulkan10.md item 42).

The cores and the V3D's texture units still choose a level and its sample
point differently, which is why `C:test/FacetCube CHECK V3D` allows 5 % of
pixels to differ where the rest of the checks allow 0.1 %.

## Query pools, and what a query cannot count

Since 1.29 there are query pools: `CreateQueryPool`, `DestroyQueryPool`,
`GetQueryPoolResults`, `CmdBeginQuery`, `CmdEndQuery`, `CmdResetQueryPool`,
`CmdWriteTimestamp` and `CmdCopyQueryPoolResults`. An occlusion query counts
the samples that passed the tests and the fragment function did not drop; a
statistics query counts what each stage was given; and a timestamp is the
E-clock as the command is played, in microseconds, so
`timestamp_valid_bits` is 64 and `timestamp_period` 1000. What is
counted is added where the work is done, so a frame's cost no longer
reaches the log alone. What is left out:

- **Only the cores count the stages.** The V3D's occlusion counter is read
  since 1.47 - a draw points it at a word of a group of sixteen on a
  boundary of 1024 bytes, as the hardware wants them, and what it counted
  is added to the query as the frame is drawn - so an occlusion pool is
  taken on every device (`PhysicalDeviceFeatures.occlusion_queries`). What
  the QPUs were given is still counted by nothing, so a statistics pool is
  refused there (`pipeline_statistics_queries`). Timestamps are kept on
  every device, because the clock is the library's and not a driver's.
- **Neither geometry statistic counts anything.** There is no geometry
  shader, so `QUERY_PIPELINE_STATISTIC_GEOMETRY_SHADER_INVOCATIONS` and
  `..._GEOMETRY_SHADER_PRIMITIVES` read 0 - which is what Vulkan has a
  statistic of a stage that never ran hold. Until 1.43 a pool that asked
  for either was refused.
- **A counter is 64 bits wide** since 1.122, kept in a lane for each part
  a frame's tiles are drawn in and added up when it is read, as llvmpipe
  keeps one for each thread, so that no machine needs a 64-bit atomic. A
  4-byte result of one that will not fit is held at 0xFFFFFFFF. Until
  1.122 a counter was 32 bits, held at its highest, so an 8-byte result
  read that as well. A timestamp is 64 bits: one task writes it whole.
- **Without timer.device there are no timestamps**: `timestamp_valid_bits`
  and `timestamp_period` are 0 and `timestamp_compute_and_graphics` is
  false, which is how Vulkan has a device say it. A pool of them is made
  all the same since 1.93, Vulkan giving no way to refuse one, and a
  timestamp written into it regardless reads 0 and is available. The host
  tests run that way.
- `QUERY_CONTROL_PRECISE` changes nothing: an occlusion query counts the
  samples either way, there being no cheaper answer to give.
- A subpass of several colour attachments drawn a part for each is
  counted once, in its first part, on both devices since 1.116. Until
  then each draw was counted once for each colour attachment.
- An occlusion query and a statistics query count at once, each from
  its own begin to its own end, on the cores since 1.117. Until then a
  query begun stopped the one being counted into.
- A query's samples are counted as the tiles are drawn, which is where the
  render pass ends - after the command that ended the query, though before
  the submission is done. A program reads the values once its fence is
  signalled, which is what `QUERY_RESULT_WAIT` waits for.

## A depth that outlives its pass, and what it still is not

Since 1.30 a depth attachment of `d16_unorm` may keep what was drawn into
it: with the store op STORE each tile's depth is written into the image's
memory as the tile is drawn, and with the load op LOAD each tile starts
from what is there. So depth can be read back - `CmdCopyImageToBuffer`,
`CmdCopyImage` - written from a buffer, cleared without a pass by
`CmdClearDepthStencilImage`, and a second pass can test against the first
pass's depth. What is left out:

- **Every device keeps it since 1.47** (`PhysicalDeviceFeatures.stored_depth`):
  the V3D stores the tiles' depth to the image's rows and loads it back as
  it does the render target. A depth it stored may be one of the 65535ths
  away from the one the cores would have stored - the hardware keeps a
  deeper number and writes its top 16 bits, which is the same where the
  depth falls on a 65535th and one more where it does not.
- **The stencil keeps its own since 1.38** (`stored_stencil`), by its own
  two ops: a byte a pixel, in its own plane of the same rows. `s8_uint`
  holds it at each pixel's only byte and `d16_unorm_s8_uint` after that
  pixel's depth, and the four ops are taken on their own - a pass may keep
  the stencil and leave the depth in the tiles. An op for a plane the
  format has not keeps nothing (since 1.106; refused before). Keeping
  either plane of `d16_unorm_s8_uint`, which holds **both**, wants
  `stored_both` as well (1.47): the cores write a pixel's planes where
  they lie in its four bytes, while the V3D writes a plane of 16 bits or
  of 8 one pixel after another and so keeps only `d16_unorm` or
  `s8_uint` of those. There `d16_unorm_s8_uint` says no
  DEPTH_STENCIL_ATTACHMENT, and since 1.225 is no attachment at all,
  CreateImage and CreateRenderPass refusing one whether it keeps a plane
  or not (`error_validation_failed`; drawn in the tiles alone where it
  kept neither before). The V3D's format of both planes is
  `d24_unorm_s8_uint` since 1.224, a word a pixel, either plane or both
  kept.
- **24 bits of depth since 1.222, as images alone**: X8_D24_UNORM_PACK32
  and D24_UNORM_S8_UINT, one word a pixel with the depth in its top 24
  bits and the stencil or nothing in its low byte, as the V3D keeps a
  D24S8. Each aspect is copied as Vulkan has it lie in a buffer, the depth
  in the low 24 bits of 4 bytes and a stencil in 1 (and so since 1.222
  for D16_UNORM_S8_UINT: 2 bytes of depth, 1 of stencil, where a copy
  moved the pixel's four bytes whichever aspect it named). They are
  cleared, sampled at all 24 bits (the V3D reading DEPTH24_X8, the
  stencil sampled where `sampled_stencil` is), and the one without a
  stencil is blitted. The cores draw both since 1.223
  (`Capabilities.depth24`): tested, stored and loaded at all 24 bits, the
  tile keeping such a depth in 32 bits a pixel and a D16 one in 16 as
  before, the bias, the clamp and the bounds in 24-bit steps, a stored
  depth beside its stencil in one word, and an input attachment of one
  read at all 24 (`shader.TexelFormat.d24`). The V3D draws both since
  1.224, its tiles' depth of 24 bits stored and loaded as D24S8, a
  D24_UNORM_S8_UINT's two planes in one store (ZSTENCIL) or either
  alone; it samples no D24_UNORM_S8_UINT, having no stencil sampled
  (docs/facet-vulkan10.md item 35). A depth image need not be an
  attachment at all since 1.222: one only sampled or copied into is
  made.
- **A depth image is a texture since 1.39** (`sampled_depth`): a depth
  attachment with `SAMPLED` is sampled out of the very rows the pass
  stored it into, through a sampler, and a shadow sample compares it at
  all 16 bits. Since 1.58 it is any of the three depth formats, and it may
  have **layers**: a view takes the plane its aspect names - the depth,
  read at all 16 bits by a sampler that compares and as (D, 0, 0, 1) of
  its top 8 bits by one that does not (a grey before 1.121), or the
  stencil, read as (red, 0, 0, 1) the way one byte of red is - of the
  layers it names, and a pass draws into
  the layer its framebuffer's view begins at. So the layers of one image
  are the shadow maps of several lights, and the rows of a format holding
  both planes are two textures over the same bytes, four apart
  (`texture.Texture.linearBy`). Since 1.63 it may have **levels** as well,
  as many as halving its longer side gives: a layer holds the whole
  pyramid, a level's rows after the level before it and each as wide as
  that level is, a pass draws into the level its framebuffer's view names -
  that level's size being what the framebuffer has to fit - and a sample
  reads the level it falls on or the one its sampler holds it to. So a
  shadow map and its smaller copies are the levels of one image.
  What is left out: it is never of type `3d`, a slice being nothing a pass
  draws into. Both planes at once are a view since 1.94 - the one a
  framebuffer is given, drawing into both - and what a sample of it would
  read is the depth, as lavapipe's; no descriptor may hold one.
- **A transient depth image keeps nothing**, having no memory: a pass that
  stores into one is refused its framebuffer. That is still the cheap way,
  and what every pass that does not ask for this goes on doing.
- Two subpasses share one since 1.52 whether they are next to each other
  or not. Next to each other and with the same colour attachments, the
  second goes on in the first's tiles and it costs nothing; otherwise the
  part that drew it last writes it into the image's rows and the next one
  to name it reads it in, whatever the attachment's own ops say. So that
  wants `stored_depth` (and `stored_stencil`, `stored_both`) and an image
  with memory behind it: a transient one is still refused the framebuffer.
- A subpass of several colour attachments drawn a part for each reads
  in, in each part, the depth and the stencil it began with, and the last
  part alone writes them back (since 1.116). Until then every part wrote
  back what it left, and the parts after the first tested against that:
  under a LESS test every colour attachment past the first kept its
  clear.
- **A subpass may have no colour attachment** since 1.113, on the cores:
  the depth alone - a shadow map's pass, or a depth pre-pass that a
  subpass of colour then tests against, sharing the depth as above - or
  no attachment at all, drawn over the render area at its pipelines'
  count of samples, one or four (since 1.114; one alone in 1.113). Its
  fragment function runs, and what it colours goes nowhere. The V3D
  refuses such a subpass (`colorless_subpasses`).
- **A colour attachment may be `ATTACHMENT_UNUSED`** since 1.118: what
  the fragment function writes at its location goes nowhere, the
  locations after it keep their attachments, and a clear of it does
  nothing. A subpass whose every colour is unused is drawn as one of
  none. A subpass whose colours go together refuses one.
- **A pipeline may have no fragment stage** since 1.115, on the cores:
  the shadow map's pipeline, of a vertex stage alone, drawn with a
  function of the library's own that does nothing. Each colour
  attachment keeps what it held, and alpha to coverage changes no
  sample. The V3D refuses it where it draws; one that draws nothing - its
  rasterizer discarding, or every face culled - it makes since 1.134.

## Images written through, and what they still are not

Since 1.31 a shader function may write an image: an image made with
`IMAGE_USAGE_STORAGE`, written into a set as a `storage_image`, and reached
by `shader.Resources.written`, which gives back the texture to set texels
in (`putLayer`, `setColor`) and read them from (`colorAt`). A compute
function and a fragment function of the program's can both write one. What
is left out:

- **Only the cores write one**, on either device. Since 1.217 the V3D takes
  the kind (`Capabilities.storage_images`): its TMU keeps a texture in a
  layout of its own, and a view's texture there finds each texel where the
  device keeps it (`texture.Texture.place`, `_image.deviceTexels`), so a
  function run on the cores beside the V3D writes it where the TMU reads
  it. Since 1.218 a compute program of the V3D's reads and writes an
  R8G8B8A8 one through its TMU, and since 1.219 a fragment program does
  too, and either asks its size; a shader of any other format runs its
  function on the cores, or the cores draw. A vertex program that uses
  one is refused there, as no device takes vertexPipelineStoresAndAtomics
  (docs/facet-vulkan10.md item 57).
- **Nothing orders two writes.** A frame's work is shared between the
  cores, and groups run in no order, so two functions writing the same texel
  is for the program to avoid - as it is in Vulkan, there being no barrier
  and no atomic here either.
- **The formats are a texture's**: `rgba8888`, `rgb565`, the two smaller
  ones of 1.48 - an 8888 texel kept in its word, and one byte of red, which
  takes the colour's red alone - and since 1.57 the float ones, kept as
  their floats where the device keeps them (`kept_floats`; storage formats
  only there since 1.220, so not on the V3D, which unpacks them: item 57)
  and written one texel at a time by `texture.Texture.setParts` from four
  floats, with
  `partsAt` reading them back. `r32_sfloat` is one of them, one float a
  texel, sampled as (red, 0, 0, 1). Since 1.69 the channels a texture
  keeps as its own are among them as well (`wide_channels`): a function
  writes 16 bits of a channel through `setParts` and reads its own 16
  bits back, and since 1.70 the whole numbers (`whole_textures`), written
  by `setWholes` and read by `wholesAt`. **A compressed image asked for
  as a storage image is refused** since 1.221, its format's features
  holding no STORAGE_IMAGE: nothing writes one texel of a BC block, which
  is the format and not the library. Until then one with SAMPLED beside it
  was made, unpacked to 8888 (docs/facet-vulkan10.md item 94).
- A function names the level and the layer it writes since 1.55
  (`texture.Texture.setColor` and `colorAt` take both, level 0 of layer 0
  being the view's first of each), and a level, a layer or a place the
  view has not got writes nothing and reads transparent black
  (`texture.Texture.holds`). What the view has is `levels`,
  `layer_count`, `width` and `height`. `putLayer` and `peekLayer` are the
  raw pair in the texture's own format and hold to nothing: they are what
  the library's own copies and the samplers use.
- A colour attachment may be written through as a storage image since 1.56
  (CreateImage: COLOR_ATTACHMENT, or INPUT_ATTACHMENT, with STORAGE and
  without SAMPLED, of B8G8R8A8 or R5G6B5, one level and one layer). The
  image stays in rows and those rows are the texture a function writes.
  **The two are not ordered against each other**: a write reaches the rows
  at once, while what a subpass draws reaches them when it stores, so
  writing such an image through while the pass that draws into it is open
  leaves the store to win. Seeding the rows before the pass, or writing
  over them after it, is what this is for. R8G8B8A8 is refused: a texture
  of 8888 is 0xAARRGGBB, as B8G8R8A8's rows are, and the one that reads a
  word with red in its low byte (since 1.110) is fetched from, not written
  through. Sampled and drawn into at once is still refused, a sample
  wanting the blocked layout.

## Texel buffers, and the formats they read

Since 1.32 a buffer's bytes may be read as texels of a format:
`CreateBufferView` makes a view of a range, a `uniform_texel_buffer` or
`storage_texel_buffer` descriptor carries it, and
`shader.Resources.texels` gives the function a `shader.Texels` whose `at`
reads a texel as four floats and `colorAt` as 0xAARRGGBB, whatever the
format. A storage one is written through as well. Every device has them.

Since 1.54 the formats are a regular grid: one channel, two or four of 8,
16 or 32 bits - a `_unorm` read as 0 to 1, a `_uint` or a `_sint` as the
whole number itself, and `r16_sfloat`, `r16g16_sfloat` and
`r16g16b16a16_sfloat` as half-floats - beside the seven that were there
before (8888 either way round, `r5g6b5_unorm_pack16`, and `r32_sfloat` to
`r32g32b32a32_sfloat`). `shader.Texels.intAt` reads a texel as four whole
numbers and `setInt` writes it from them, which the 32-bit integer formats
want: `at`'s float carries 24 bits exactly, so a larger whole number
copied through it comes out changed.

Since 1.68 the rest of Vulkan 1.0's texel-buffer kinds are there too:

- `_snorm`, of 8 and of 16 bits, one channel, two or four: a whole number
  read as -1 to 1 over the largest the channel holds, and the value below
  that - -128, -32768 - reading as -1 as well, as Vulkan has it.
- `_srgb` of 8 bits (`r8_srgb`, `r8g8_srgb`, `r8g8b8a8_srgb`,
  `b8g8r8a8_srgb` and `a8b8g8r8_srgb_pack32`): the three colour channels
  through sRGB's transfer function on the way out and back on the way in,
  the alpha straight. `intAt` and `setInt` are the bytes as they lie, the
  function not among them.
- The words whose channels are packed into them:
  `a2b10g10r10_unorm_pack32` and `a2r10g10b10_unorm_pack32` with their
  `_uint` pair, `a8b8g8r8_unorm_pack32` (the same bytes as
  `r8g8b8a8_unorm` on a little-endian machine, which is every machine
  this library runs on), and the two whose channels are small floats,
  `b10g11r11_ufloat_pack32` and `e5b9g9r9_ufloat_pack32`, read by the
  same code a texture of the format is read with.
- `r32g32b32_uint` and `r32g32b32_sint`, beside the `r32g32b32_sfloat`
  that was there already.

`shader.TexelFormat.packing` says where a packed format's channels lie,
and `TexelKind` has `snorm` and `srgb` beside the kinds it had.

What is left out:

- **No three-channel format of 8 or of 16 bits**: nothing of `r8g8b8` or
  `r16g16b16`, 3 or 6 bytes a texel being what almost no hardware carries
  either. `r5g6b5_unorm_pack16`, `r32g32b32_sfloat`, `r32g32b32_uint` and
  `r32g32b32_sint` are the three-channel formats there are.
- **No compressed format**, and none of the `_uscaled` or `_sscaled`
  kinds, which no device of this library has a use for.
- **A `_uint` or a `_sint` texel read by `colorAt` saturates**: that call
  holds its parts to 0 and 1 before it makes bytes of them, so any whole
  number above 1 is white. `at` and `intAt` are what such a format is read
  by.
- **A view holds no bytes of its own**: it reads the buffer where it lies,
  so a destroyed view leaves a set pointing at bytes that are no longer a
  view's, as it does in Vulkan.
- Nothing orders two writes through a storage one, there being no barrier
  and no atomic.
- The offset and the range are a whole number of texels, and a range of no
  texels is refused.

## Colour attachments blended each its own way

Since 1.33 `PipelineColorBlendStateCreateInfo.attachments` is one state for
each colour attachment of the subpass, taken on its own: one attachment can
be blended while the next is replaced, each with its own factors, operation
and write mask. Every device has it
(`PhysicalDeviceFeatures.independent_blend`), an attachment being drawn as
a pass of its own either way.

Since 1.230 the cores draw a subpass's colour attachments **together**,
as lavapipe does, every subpass of several (docs/facet-vulkan10.md item
80): a fragment entry made by `shader.fragmentOutputs` writes its colours
at locations 0 upwards in the one call (`shader.Fragments.colorsOf`), and
each attachment takes the one at its location. The vertices are worked
once, the triangles binned once and a quad's fragment function called once
for every attachment, each still blended its own way into a plane of each
tile's own - a G-buffer's three or four planes for the price of one pass.
An attachment at a location past the function's colours is left as it
is, as llvmpipe blends only a colour buffer the shader has an output for
(lp_state_fs.c:3618-3623): a `fragment` entry's one colour is the first
attachment's. From 1.51 to 1.229 that took facet's own
SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER in `SubpassDescription.flags` and a
function of exactly the subpass's count; without it a subpass of several
was drawn once for each, `shader.Resources.output` saying which, and every
attachment took the one colour. The V3D, whose programs write one colour,
still draws a subpass of several once for each, and an attachment past
location 0 is left as it is there too (item 55).

Blend constants are the pipeline's one set shared by all its attachments,
as in Vulkan, or one set each where
`PipelineColorBlendStateCreateInfo.attachment_constants` gives them -
facet's own since 1.51, because a subpass drawn together has no replay left
to set them between. `CmdSetBlendConstants` sets the one set over all of
them and `CmdSetBlendConstantsAt` one attachment's own. What is left out:

- **The V3D draws them one at a time**: its fragment programs are the
  fixed forms and each writes the one colour, so there a subpass of
  several costs its commands played over again for each.
- Logic operations are still refused, for every attachment
  (`logic_op_enable`), and there is no dual-source blending: the `SRC1`
  factors do not exist.
- `attachment_count` is either none - the default over all of them - or
  exactly the subpass's colour attachments; anything between is
  `error_validation_failed` (VUID-VkGraphicsPipelineCreateInfo-renderPass-07609;
  `error_initialization_failed` until 1.134). Where the subpass has no
  colour attachment, or the rasterizer discards, the blend state is not
  read at all since 1.134, as Vulkan has it.

## Input attachments, and what they still are not

Since 1.37 a subpass reads attachments as well as draws into them:
`SubpassDescription.input_attachments` names them, an `input_attachment`
descriptor says which one a fragment function reads, and the function
reads it pixel by pixel at its own place
(`shader.Resources.input`, `shader.Attachment.colorAt`, `.at`). An image
made with `IMAGE_USAGE_INPUT_ATTACHMENT` keeps its pixels in rows, as a
colour attachment does, and a view of it holds those rows for the set to
point at, so deferred shading, a pass over what was drawn, and reading
one's own G-buffer are all there. All eleven of Vulkan's descriptor kinds
exist now. What is left out:

- **The V3D reads them since 1.216** (`input_attachments`;
  docs/facet-vulkan10.md item 56), as v3dv does: through its TMU, a
  fragment program's subpassLoad a fetch at FragCoord's place and the
  layer. Its image does not keep rows: one made IMAGE_USAGE_INPUT_ATTACHMENT
  lies as a sampled one does, so it is optimal and of a format the TMU
  reads, and the descriptor holds the view's texture. What it does not
  read: an attachment the subpass draws into (`tile_inputs`, the cores'
  alone; v3dv reads it out of the tile buffer), one of four samples
  through SubpassDataMS, which is made but no pipeline reads, and a
  stencil (`sampled_stencil`).
- **An attachment another subpass drew is read out of the image's
  memory**, so it is read where the image stands: what that subpass drew
  and stored.
- **A subpass reads the attachment it draws into since 1.64**: the
  subpass names its own colour attachment as an input attachment, and
  until 1.134 the pass had to carry Vulkan's self-dependency by region as
  well, a `SubpassDependency` of that subpass on itself with
  DEPENDENCY_BY_REGION. It is read as any input attachment is - the
  descriptor written with a view of it, then
  `shader.Fragments.input(set, binding, element)` and `colorAt(x, y)` at
  the fragment's own place - and what that answers for the attachment
  being drawn is the **tile**, which already holds the pixel, rather than
  the image's memory, which the pass has not written yet (since 1.65;
  1.64 handed it over beside the quads instead). A fragment function
  reads every input attachment through `Fragments.input` for that reason:
  `Resources.input` is the descriptor as written, and for this one that
  is the wrong memory. Without the dependency it is drawn the same way
  since 1.134: Vulkan calls that a feedback loop and leaves its reads
  undefined where nothing orders the write before them, and the tile's
  pixel is an answer it allows; until then it was
  `error_initialization_failed`. What is left out: reading **another**
  pixel of it, which is `VK_EXT_shader_framebuffer_fetch`'s and no part
  of Vulkan 1.0 - the rest of the attachment is in other tiles, on other
  cores or not yet drawn, and reads as transparent black; reading the
  depth attachment the subpass draws into (docs/facet-vulkan10.md item
  92); and, of several colour attachments drawn together, any but the
  first (item 80).
- **A depth attachment is readable since 1.62**
  (`PhysicalDeviceFeatures.sampled_depth` beside `input_attachments`):
  the image is made IMAGE_USAGE_INPUT_ATTACHMENT of one of the three
  depth formats, which gives it memory of its own rather than the tiles
  alone - a transient one is refused - and the view's aspect says which
  plane the descriptor reads, the depth as `r16`, 0 to 1 and nearest
  first, or the stencil as `r8u`, the whole number it holds. A format
  that holds both is the two planes inside the same rows, four bytes from
  one pixel to the next (`shader.Attachment.stride`). The part that drew
  the depth writes it into those rows for the later subpass, the way a
  depth two subpasses share is kept, so such a pass wants `stored_depth`,
  a stencil `stored_stencil` and a format of both `stored_both`. A
  colour input attachment is of a format whose features say
  COLOR_ATTACHMENT: b8g8r8a8_unorm, r8g8b8a8_unorm or r5g6b5_unorm_pack16,
  and on the cores since 1.226 the fourteen of 0 to 1 and of floats of
  docs/facet-vulkan10.md item 36, read as the format's texels, and since
  1.227 its twenty-one of whole numbers, read as their numbers
  (`shader.Attachment.intAt`). On the V3D since 1.228 the fourteen say
  COLOR_ATTACHMENT too, and since 1.229 the twenty-one, but an image of
  one read as an input attachment is refused
  (`Capabilities.target_reads`): its TMU reads none of them where its
  tiles stored them. Every other is `error_validation_failed`
  (VUID-VkSubpassDescription-pInputAttachments-02647; since 1.135,
  `error_format_not_supported` before).
- **Nothing is checked against the layout**: `AttachmentReference.layout`
  is taken as it is, as every other layout is, and a program that reads
  an attachment an earlier subpass did not draw gets whatever the load op
  left there.
- `input_attachment_index` does not exist: which attachment a function
  reads is the descriptor it reads it through, not a number in the
  subpass.

## Dynamic buffer descriptors, and what they still are not

Since 1.35 `uniform_buffer_dynamic` and `storage_buffer_dynamic` are
kinds a set layout takes: the descriptor's bytes start where
`CmdBindDescriptorSets`' `dynamic_offsets` says, past where the write put
them, so one set serves draw after draw with a range of its own for each
instead of a set for each. Every device has them
(`PhysicalDeviceFeatures.dynamic_descriptors`). What is left out:

- **A set holds `max_descriptor_set_dynamic_buffers` of them**, two -
  eight across the four sets, which is Vulkan's guarantee for the uniform
  ones of a pipeline layout - and a layout that asks for more is refused.
  The number is low on purpose, and was measured again for 1.43: the
  offsets are part of what a draw was bound with, which is copied for every
  draw that changed it, and with four a set FacetMany drew a frame in
  11.61 ms against 11.18 to 11.58 with two - above every reading two gave,
  by about 2 per cent of the mean.
- A function reaches every element of such a binding since 1.43
  (`shader.Resources.bufferAt`, `storageAt`), as it always could for a
  sampled image or a texel buffer; `buffer` and `storage` still read the
  first.
- The offsets are not checked against the buffer: one past the range
  leaves nothing to read, and a function finds no `T` there rather than
  reading another buffer's bytes.
- An offset is in bytes and is not rounded: it is for the program to keep
  it aligned for what it reads there.

## A pipeline cache and sparse memory, and what they still are not

### Pipeline cache

`CreatePipelineCache`, `DestroyPipelineCache`, `GetPipelineCacheData` and
`MergePipelineCaches` are there since 1.130, as lavapipe has them: a cache
holds no pipeline, and what it hands out is Vulkan's header alone, of the
device's own numbers. `CreateGraphicsPipelines` and
`CreateComputePipelines` take one, or null, and look nothing up in it. On
the cores there is no more to it, as on lavapipe. The V3D compiles a
pipeline's programs since 1.76, and keeping them is v3dv's cache
(docs/facet-vulkan10.md item 10).

### Sparse resources

Memory is bound whole. The three calls are there since 1.124, as v3dv has
them: `GetPhysicalDeviceSparseImageFormatProperties` and
`GetImageSparseMemoryRequirements` answer none, and `QueueBindSparse`
refuses with `error_validation_failed` (since 1.133; with
`error_feature_not_present` before, as v3dv does). No queue family has
`QUEUE_SPARSE_BINDING`, which makes every call to it one no program may
make, and `sparse_binding` and the eight `sparse_residency_*` features
are false.

## The depth clamp and the depth bounds test

Since 1.40 the last two pieces of depth state Vulkan has are there
(`PhysicalDeviceFeatures.depth_clamp`, `depth_bounds`):
`depth_clamp_enable` draws what lies past the near plane instead of
cutting it away, each pixel's depth held inside the viewport's
`min_depth` and `max_depth`, and `depth_bounds_test_enable` with
`min_depth_bounds`, `max_depth_bounds` and `CmdSetDepthBounds`
(`DynamicState.depth_bounds`) draws a pixel only where the depth already
in the attachment lies between the two. What is left out:

- **Every device has them since 1.47.** The V3D's configuration carries
  the clamp - which turns its clip to the z planes off with it, as Vulkan
  has a depth clamp - and the bounds are a packet of its own.
- **On the cores a draw with either is walked a pixel at a time**, the way
  a draw with a stencil test is, so it costs more than the quads the fast
  paths walk. Nothing a draw without them costs changes, and on the V3D
  neither costs anything: they are bits of the state it was going to
  write.
- A clamped draw is still cut just in front of the eye, where the
  projection stops holding, so geometry that reaches behind the eye is
  cut there rather than drawn from behind - which is what every
  rasterizer with a guard band does.
- The bounds are the pipeline's or a command's, never a range for each
  viewport: there is one viewport.

## The depth bias, and what it still is not

Since 1.34 a pipeline may move its triangles' depth before it is tested
and written: `depth_bias_enable` with its constant, slope and clamp, or
`DynamicState.depth_bias` and `CmdSetDepthBias` to leave the three numbers
to commands. The constant is in the smallest differences the depth
attachment holds - 65535ths of the range for `d16_unorm` - and the slope
is of the triangle's steepest, in depth over a pixel. What is left out:

- **Every device moves it since 1.47** (`PhysicalDeviceFeatures.depth_bias`):
  the V3D's own depth offset packet takes Vulkan's three numbers unscaled -
  the units in the depth buffer's smallest differences, the factor of
  the triangle's slope, the clamp as its limit.
- **Only triangles are moved**, as in Vulkan: points and lines, and
  triangles drawn as their edges or corners, are drawn where they are.
- The bias is worked out once a triangle, from the depth plane its set-up
  already had, so it is exact in the depth's own units and costs nothing a
  pixel - but it is the plane that moves, not each pixel, which is what
  Vulkan's wording allows.
- The depth clamp and the depth bounds test are there since 1.40, with
  CmdSetDepthBounds and `DynamicState.depth_bounds`, and on every device
  since 1.47 - the V3D's configuration has the clamp, which turns the clip
  to the z planes off with it, and its own packet the bounds:
  see their own section above.

## Commands that are absent

None since 1.101: `CmdResolveImage` is there, with its body
(docs/facet-vulkan10.md item 13). The cores make images of four samples
for it to resolve since 1.112; the V3D makes none until item 61's V5.
Every command of Vulkan 1.0's core that this library has a stage for is
in the table.

## Device queries that are absent

Since 1.36 the three that were missing are there:
`GetPhysicalDeviceImageFormatProperties` answers the largest image of a
format, type, tiling and usage - and `error_format_not_supported` for a
shape there is no image of at all - by asking the rules `CreateImage`
keeps, so the two cannot drift apart; `GetRenderAreaGranularity` is the
device's tile; and `GetDeviceMemoryCommitment` is a block's whole size, or
0 for the lazily allocated type. `FlushMappedMemoryRanges` and
`InvalidateMappedMemoryRanges` are there since 1.123, as the nothing they
are where every memory type that maps is coherent: Vulkan has a program
call them all the same, and lavapipe and v3dv answer them the same way.
What is left:

- `EnumerateInstanceExtensionProperties` and the other three: there is no
  extension and no layer mechanism. Surfaces and swapchains are simply part
  of the table, not behind an extension, and `CreateScreenSurface` and
  `CreateWindowSurface` take the place of a platform's own.

`max_resource_size` is the bytes of the image the rest of that answer
describes - its largest extent, its most levels and its most layers at
once - which is what `GetImageMemoryRequirements` answers for such an
image (since 1.66; before it, the largest heap's size). It is a size, not
a promise of memory: the largest extent and the most layers together come
to more than any heap of this machine holds, and `AllocateMemory` is what
finds that out.

## In the structures, refused by the implementation

These can be asked for and are answered with `error_feature_not_present`:
Vulkan allows them, and facet does not do them.

| What | Where it is refused |
|---|---|
| An attachment of 2, 8, 16, 32 or 64 samples, or of four on a device that does not draw them: the V3D, until item 61's V5. A count that is none of Vulkan's is `error_validation_failed` since 1.134 | `render/createrenderpass.zig` |
| A subpass with no colour attachment, on a device that draws none: the V3D, until docs/facet-vulkan10.md item 43's V3D half (`colorless_subpasses`, the cores' since 1.113) | `render/createrenderpass.zig` |
| A pipeline of no fragment stage that draws, on a device with a processor of its own: the V3D, until docs/facet-vulkan10.md item 85's V3D half (the cores' since 1.115; one that draws nothing, the V3D's since 1.134) | `driver/v3d/driver.zig` |
| A depth bias on a device that takes none: every device takes one since 1.47 (`depth_bias`) | `pipeline/creategraphicspipelines.zig` |
| An input attachment on a device that reads none (`input_attachments`): none since 1.216, the V3D until then. One the subpass draws into, on a device that reads none out of the tile: the V3D (`tile_inputs`) | `render/createrenderpass.zig` |
| A subpass that reads its own depth attachment as an input attachment, until docs/facet-vulkan10.md item 92 (`error_initialization_failed` until 1.134) | `render/createrenderpass.zig` |
| A 3D image deeper than it is wide and high, of more levels than its width and height halve to, until docs/facet-vulkan10.md item 93 (`error_format_not_supported` until 1.135) | `image/createimage.zig` |
| A depth or stencil op on a device that keeps neither (`stored_depth`, `stored_stencil`): every device keeps both since 1.47. On a device without `stored_stencil` an `s8_uint` attachment has no DEPTH_STENCIL_ATTACHMENT (`_format.describe`), so one whose stencil is kept breaks VUID-VkSubpassDescription-pDepthStencilAttachment-02650 as well and may be answered either way (`Result.error_validation_failed`), and one left in the tiles is drawn all the same. One for a plane the format has not keeps nothing since 1.106 | `render/createrenderpass.zig` |
| An `input_attachment` layout on a device that reads none (`input_attachments`): none since 1.216, the V3D until then | `descriptor/createdescriptorsetlayout.zig` |
| More dynamic buffer descriptors in one set than `max_descriptor_set_dynamic_buffers` | `descriptor/createdescriptorsetlayout.zig` |
| A `storage_image` layout on a device that writes none (`storage_images`): none since 1.217, the V3D until then (docs/facet-vulkan10.md item 57) | `descriptor/createdescriptorsetlayout.zig` |
| A fixed fragment form that drops pixels, on the V3D: the QPUs have no program that discards | `driver/v3d/driver.zig` |
| A fixed fragment form that samples through a sampler, on the V3D: nor one that reads a sampler | `driver/v3d/driver.zig` |
| A blend into R32_SFLOAT, R32G32_SFLOAT or R32G32B32A32_SFLOAT on the V3D, whose tiles mix bytes and half-floats alone: the formats say no COLOR_ATTACHMENT_BLEND there, as v3dv's do (`float32_blend`, the cores' since 1.226; since 1.228) | `pipeline/creategraphicspipelines.zig` |
| A program compiled through Mesa's back end for a subpass drawn a part for each colour attachment whose parts are of 32-bit floats beside another width, on the V3D: one program draws every part, its TLB write keyed one way (since 1.228); since 1.229 a part of whole numbers is written a word a channel as one of 32-bit floats is, and refused beside one of half-floats or bytes | `driver/v3d/driver.zig` |
| A depth attachment kept, whose image has no memory behind it | `render/createframebuffer.zig` |
| A view of a level smaller than the framebuffer, of an image that is not, until docs/facet-vulkan10.md item 92 (`error_initialization_failed` until 1.134). Both this and the row above are answered once every view has been held to Vulkan's rules | `render/createframebuffer.zig` |

An image facet does not make is another matter. Vulkan has a device
decline it through GetPhysicalDeviceImageFormatProperties, which answers
`error_format_not_supported` for it, and CreateImage answers
`error_validation_failed` for one made all the same (since 1.135,
`error_format_not_supported` before). The query asks the rules
CreateImage keeps. It declines each usage, type and format below
(VUID-VkImageCreateInfo-imageCreateMaxMipLevels-02251), and answers one
level and one layer for an attachment written through, so more of either
is past its answer (-mipLevels-02255, -arrayLayers-02256).

| What | Where it is refused |
|---|---|
| An image both INPUT_ATTACHMENT and TRANSIENT_ATTACHMENT; one both INPUT_ATTACHMENT and STORAGE but as a colour attachment written through is (above); on a device whose images lie in a layout of its own, the V3D, one sampled as well as drawn into until 1.210 (docs/facet-vulkan10.md item 48's V3D half) and one read as an input attachment until 1.216 (item 56), the cores' since 1.119. On the V3D an input attachment that is linear or 3D, or of a format its TMU does not read; and since 1.228 an image of the fourteen of docs/facet-vulkan10.md item 36 both drawn and read back, sampled or as an input attachment (`Capabilities.target_reads`), and since 1.229 one of its twenty-one | `image/createimage.zig` |
| A sampled depth image on a device that samples none (`sampled_depth`; the V3D until 1.142), or of a format that holds a stencil on one that samples no stencil, the V3D (`sampled_stencil`, since 1.142); a transient one, or one written through as a storage image; one of more levels than halving its longer side gives, which VkImageCreateInfo forbids whatever the query says (-mipLevels-00958); or of type `3d`. Any of the three depth formats is taken since 1.58, and the two of 24 bits of depth since 1.222, an attachment of those refused on a device that draws none (`depth24`: the cores since 1.223, the V3D since 1.224; docs/facet-vulkan10.md item 35); levels of its own since 1.63, and a view of it names one plane, or both at once since 1.94 for a framebuffer, sampling the depth (`image/createimageview.zig`) | `image/createimage.zig` |
| Shapes Vulkan has the query take, until docs/facet-vulkan10.md item 94: an image of the transfers alone in a format that is kept for a function; a depth or stencil format without DEPTH_STENCIL_ATTACHMENT - sampled, or for the transfers or TRANSIENT_ATTACHMENT alone; a 3D image deeper than a slice for the transfers alone or as a colour or input attachment, CreateImage making such an image a slice deep, which the query declines; and an optimal colour attachment written through of more than one level or layer, past the one of each the query answers | `image/createimage.zig` |

And these are answered with `error_validation_failed` (since 1.133;
`error_feature_not_present` before): Vulkan does not let a program ask
them of a device that says what this one says of itself
(docs/facet-vulkan10.md item 81).

| What | Where it is refused |
|---|---|
| Sample rate shading and alpha to one, both optional and false (`sample_rate_shading`, `alpha_to_one`); `rasterization_samples` but 1 and 4, and 4 on a device that does not draw four samples a pixel: the V3D, until docs/facet-vulkan10.md item 61's V5 (`multisampling`, the cores' since 1.112) | `pipeline/creategraphicspipelines.zig` |
| Logic operations: `LogicOp` is fully enumerated, `logic_op_enable` is not taken (`logic_op`) | `pipeline/creategraphicspipelines.zig` |
| Depth clamp or the depth bounds test on a device that has neither: every device has both since 1.47 (`depth_clamp`, `depth_bounds`) | `pipeline/creategraphicspipelines.zig` |
| More than one viewport or one scissor (`multi_viewport`), or none | `pipeline/creategraphicspipelines.zig` |
| Colour attachments that differ, on a device that blends them all alike: no device of this library is one (`independent_blend`) | `pipeline/creategraphicspipelines.zig` |
| The second source's blend factors (`dual_src_blend`), the topologies of adjacency (`geometry_shader`), and a topology, polygon mode, blend factor or operation that is none of Vulkan 1.0's | `pipeline/creategraphicspipelines.zig` |
| A vertex binding, stride, attribute or location past `max_vertex_input_bindings`, `max_vertex_input_binding_stride` or `max_vertex_input_attributes` | `pipeline/creategraphicspipelines.zig` |
| Present modes but `fifo`, though `immediate`, `mailbox` and `fifo_relaxed` are enumerated: a display shows a buffer from its next frame on, and there is no way to ask it for anything else; more layers than one | `swapchain/createswapchain.zig` |
| A swapchain whose images would be SAMPLED: they are drawn into, copied out of and copied into (since 1.43), their pixels being rows and not blocks of texels | `swapchain/createswapchain.zig` |
| A statistics query pool on the V3D: what its QPUs were given is counted by nothing (`pipeline_statistics_query`). An occlusion pool is taken on every device since 1.47 | `query/createquerypool.zig` |
| A bit that is no statistic at all, or a kind of query that is none of Vulkan's. Both of a geometry shader's statistics may be asked for since 1.43 and read 0, there being no such stage to count | `query/createquerypool.zig` |
| A sampler's filter, mipmap mode, address mode or compare operation that is none of Vulkan 1.0's, or such a border colour where an address mode clamps to it; elsewhere the border colour is not read, and is taken since 1.133 | `sampler/createsampler.zig` |
| A pipeline layout of more than `max_bound_descriptor_sets` sets, or push constants past `max_push_constants_size` | `pipeline/createpipelinelayout.zig` |
| A render pass of no subpass, a subpass bound to compute, of more than `max_color_attachments` colour attachments, or of a flag that is none of Vulkan's or facet's | `render/createrenderpass.zig` |
| A depth or stencil attachment of a format whose query gives it no DEPTH_STENCIL_ATTACHMENT (VUID-VkSubpassDescription-pDepthStencilAttachment-02650): `d16_unorm_s8_uint` on a device that stores a tile buffer whole, the V3D (`stored_both`, 1.47; refused where it loaded, stored or was kept for another subpass since 1.135, `error_feature_not_present` before, and since 1.225 where it keeps neither plane too, drawn in the tiles before, docs/facet-vulkan10.md item 94), `s8_uint` where no stencil is kept (since 1.225), and the two of 24 bits of depth where none is drawn (since 1.222). Either plane of a format that holds it alone is kept on every device. Read as an input attachment after the subpass that drew it, such an attachment breaks -pInputAttachments-02647 too, and is refused for it on a device without `stored_both` that reads a depth as an input attachment; no device is one, the V3D reading no input attachment at all (above) | `render/createrenderpass.zig` |

Since 1.134 `error_validation_failed` is also the answer to what does not
hold together, which answered `error_initialization_failed` until then -
a reference to an attachment there is not, a count of none where Vulkan
asks for some, a binding or an attachment named twice, an image smaller
than the framebuffer it is drawn through, a push constant range off 4 bytes, a
command buffer ended that is not recording - and to the memory calls'
invalid usage, which answered `error_out_of_device_memory`,
`error_memory_map_failed` or `error_out_of_host_memory`: a buffer of size
0, a memory type the device has not got or more bytes than its heap holds,
memory bound off its alignment, past its end or twice, a mapping of lazily
allocated memory or of a block mapped already, a query's results into
fewer bytes than they take. Each
call's RESULT lists its own, with the VUIDs (docs/facet-vulkan10.md item
91). Where a call is asked for both kinds at once, which of the two it
answers is not promised (`Result.error_validation_failed`).

One consequence does not appear in that table:

- **A form that drops pixels cannot also have the depth pre-pass.** The
  pre-pass settles depth before any fragment function has run, which is the
  opposite of what a dropping form needs, so `PIPELINE_CREATE_DEPTH_PREPASS`
  is simply not taken for one rather than refused
  (`pipeline/creategraphicspipelines.zig`). On the cores such a pipeline has
  its depth written after its fragment function instead; the V3D orders its
  own, and refuses the form for want of a program, not for want of ordering.

Three more things cannot be asked for at all, having nothing to ask with:

- No geometry shader stage: there is no such bit among `SHADER_STAGE_*`.
  Its two statistics can be counted - as 0 - since 1.43; the stage itself
  cannot be written.
- One queue family with one queue, on both devices, which makes
  `SharingMode` nominal. There is nothing to share between: one task plays
  what is submitted, in the order it was.
- A swapchain's images have one array layer, and a swapchain one to four
  images. Since 1.43 an image may be copied out of and into as well as
  drawn into, so a picture of the frame is taken with
  CmdCopyImageToBuffer; it still cannot be sampled.

## The limits

| | |
|---|---|
| Vertex input bindings | 4 |
| Vertex input attributes | 8 |
| Vertex input binding stride | 2048 bytes |
| Vertex output components (varyings) | 8 |
| Push constants | 128 bytes |
| Bound descriptor sets | 4 |
| Image side, 2D | 8192 |
| 3D depth, and array layers | 256 |
| Attachments, subpasses, colour attachments | 8, 4, 4 |
| Patch control points | 32 |
| Floats a patch carries to its evaluation function | 16 |
| Swapchain images | 1 to 4 |
| Samples along a sampler's longer axis | 16 |
| A query's counter | 64 bits since 1.122; a 4-byte result held at 0xFFFFFFFF |
| A timestamp's unit | 1000 ns, 64 bits of it |
| A line's width | `line_width` pixels, and `CmdSetLineWidth` |
| A point's size | what the vertex function says in pixels since 1.71 (`shader.Vertices.setPointSize`, Vulkan's `PointSize`), held inside `PhysicalDeviceLimits.point_size_range` - 1 to 256 on either device - and one pixel where it says nothing. A pipeline that tessellates makes its points of vertices that function never saw, so those are one pixel |

Of textures:

- The sides may be any size since 1.42, with the levels Vulkan has - the
  one before halved, never below one, as many as floor(log2(longer side))
  + 1 - but a width that is not a power of two is **laid out by the next
  one up**: up to 2 x the memory for the widest levels, and nothing for a
  height. Past the width nothing is read. `wrap` round a side that is not
  a power of two costs a division a sample instead of a mask; `clamp`
  costs the same whatever the size.
- **An image drawn into and sampled** since 1.119, on the cores: one
  made SAMPLED beside COLOR_ATTACHMENT or INPUT_ATTACHMENT, of
  B8G8R8A8, R8G8B8A8 or R5G6B5 - since 1.226 R8_UNORM, R8G8_UNORM and
  the floats of one channel and of four as well, since 1.227 the whole
  numbers, since 1.252 the floats of one channel and two, and since 1.254
  the 2-10-10-10 words - and one sample or four, is
  kept in rows,
  with its levels and its layers, and a sampler reads it where a pass
  drew it: no copy into a texture between. A pass draws into the level
  and the layer its framebuffer's view names, so a program makes the
  levels by a blit or by a pass each. Such a texture is read a texel at
  a time - a fixed form compiled for its format draws it through the
  run-time sampler - and its width is its own, not the next power of
  two. Not with STORAGE as well, not transient, not 3D and not linear.
  The V3D refuses it until docs/facet-vulkan10.md item 48's V3D half,
  its images lying in a layout of its own. Any image kept in rows in
  optimal tiling has levels since then, the whole chain, as Vulkan asks
  of the format query.
- A texel is kept as `rgba8888`, `rgb565`, the blocks of BC1, BC2 or BC3
  (1.44), the floats of the four float formats (1.45), or - since 1.48 -
  one of the two smaller ones. An 8888 texel takes 64 bits by default,
  each channel in 16 of them, so that the four texels of a bilinear
  sample come out of memory ready to mix.
- **A texel smaller than its colour** since 1.48
  (`PhysicalDeviceFeatures.small_texels`, every device): an image of
  `r8_unorm` keeps one byte of red a texel and reads as (red, 0, 0, 1),
  an eighth of what the same texels kept as 8888 take; and
  IMAGE_CREATE_PACKED_TEXELS on a sampled image of 8888 keeps each texel
  in the 32 bits of its word rather than spread over 64, half the memory
  for the spread a sample then does itself. Both are written through as
  storage images and copied both ways. A fixed form reads either at full
  speed where it was compiled for it (`texture.Format.r8`, `argb8888`);
  one compiled for `rgba8888` draws it through the run-time sampler. On
  the V3D an 8888 texel was never spread, so the flag costs nothing and
  changes nothing there, and R8 is a texture type of the TMU's own.
  `r8g8` and the 16-bit channels joined them in 1.69, below; there is
  still no signed or integer channel.
- A compressed image is kept in its blocks on a device that samples them
  (`PhysicalDeviceFeatures.kept_compressed`, the cores since 1.44): an
  eighth to a quarter of the memory - 16 x 16 of BC1 is 128 bytes against
  1024 - and the block a sample reads is decoded as it is read, once for
  the four texels where they share one. The blocks are copied in and out
  as they lie, their offsets on a multiple of 4. The V3D has not got it:
  its TMU is fed unpacked texels, so there such an image is unpacked into
  8888 as before, cannot be copied out of, and takes the memory.
- A float image is kept as its floats on a device that samples them
  (`PhysicalDeviceFeatures.kept_floats`, the cores since 1.45): the two
  packed formats take 4 bytes a texel against the 8 an unpacked 8888 texel
  is kept spread in, and what was copied in comes out again. A sample
  still holds each channel inside 0 to 1 and rounds it to 8 bits - the
  tiles and the formats the library draws into have no more - so what is
  above 1 is lost on the way into the tiles rather than in memory. Where
  the device unpacks instead (the V3D), it is as it was: 8888 in memory,
  no copying out.
- A texture keeps channels of its own since 1.69
  (`PhysicalDeviceFeatures.wide_channels`, the cores): `r8g8_unorm`, two
  bytes a texel read as (red, green, 0, 1), and `r16_unorm`,
  `r16g16_unorm` and `r16g16b16a16_unorm`, 16 bits a channel. They go the
  way a float texture's texels go - kept as they lie, copied in and out
  to the bit, and moved whole between two images of the one format - and
  a sample reads the colour of each channel's top 8 bits, which is all a
  tile's colour holds, while `texture.Texture.partsAt` and `setParts`
  give and take the whole of every channel. So a height field, a shadow
  map of a program's own or a table of values at more than 8 bits a
  channel need no longer be a float texture of twice the memory. Like a
  small texel, such an image is for a function to read or to write: one
  that is only copied into and out of is refused, as is a colour
  attachment of the format, and the V3D refuses them all, its TMU being
  fed what the library unpacked. A texel buffer has read all four since
  1.54, on either device. The V3D keeps them since 1.251, and the
  signed channels (`_snorm`, of 8 bits and 16, -1 to 1) are kept on both
  devices since 1.253, a sample reading what is above 0 of each on the
  cores, and the 2-10-10-10 word (A2B10G10R10_UNORM_PACK32, and its
  whole numbers among the whole numbers) since 1.254. What is still out:
  the three-channel formats.
- A texture keeps whole numbers since 1.70
  (`PhysicalDeviceFeatures.whole_textures`, the cores): Vulkan's `_uint`
  and `_sint` formats, one channel, two or four, of 8, 16 or 32 bits, for
  a counter, an index into a table, an object id or a bitfield a function
  reads or writes a texel at a time. `texture.Texture.wholesAt` gives the
  four numbers a texel keeps and `setWholes` writes them, each held to
  what its channel holds, where `partsAt` and `setParts` give and take
  the same numbers as floats - which carry 24 bits of one exactly, so
  2^24 + 1 wants `wholesAt`. The texels lie as they were copied in, so a
  copy out reads them back to the bit. A sample holds each number to 0 to
  1 and over 255, the way a texel buffer of the format reads one, so a
  number above 0 is its channel at the full: a whole number is no colour,
  which is what these formats are for. **No such format is filtered
  linearly or drawn into**, on any device - there is nothing to mix
  between two whole numbers and nothing blends one - and
  `CmdClearColorImage` reads `uint32` of the colour for such an image, or
  `int32` where the format is signed. Like a small texel, such an image
  is for a function to read or to write: one that is only copied into and
  out of is refused, and the V3D refuses them all. A texel buffer has
  read all eighteen since 1.54, on either device.
- A fixed form says the format it samples (`texture.Sampling.format`), and
  that is the one its fast path reads. Since 1.44 a texture of another
  format is drawn all the same, through the run-time sampler, a pixel at a
  time: correct, and slower than the form that matches - so a program that
  wants the fast path asks the device what it keeps and compiles the form
  for it. Before 1.44 such a draw was painted `shader.missing`.
- A 3D texture has levels of its own and any depth since 1.46: a level is
  half as deep as the one before it, never below one slice, and each slice
  carries the whole of its own pyramid - so a level past the first leaves
  the slices past its depth unread, about a sixth of the memory wasted at
  the deepest level. A sampler reads such a texture since 1.49
  (`texture_3d_sampled`), and since 1.59 it reads the slices the level it
  chose has, each level over its own - before that the slice came from the
  whole depth whatever the level, so a level past the first read the wrong
  slice, or memory no copy had written. Which of the two filters decides
  whether the slices either side of the point are mixed is the one the
  level asked for, as it is across the slice. A view of type `3d` names
  the image's one layer, as Vulkan has a 3D image have one, and holds
  every slice; from a level past the first it reads the slices of the
  level it begins at. Both since 1.135: a view of one layer was refused
  before, and one from a later level read the whole depth's slices at it.
  A 3D image has no more levels than its width and height halve to, which
  is fewer than its depth gives where it is deeper than them, and its
  level comes from `s` and `t` alone, `r` not counted
  (docs/facet-vulkan10.md item 93).
- An array of cubes since 1.46: a view of type `cube_array` over a
  multiple of six layers, from any layer of the image since 1.135, read by a form of
  `shader.FixedKind.texture_cube_array` at four coordinates - the
  direction and which cube, the nearest there is
  (`PhysicalDeviceFeatures.cube_arrays`, the cores), and since 1.53 by
  `texture_cube_array_sampled`, the same four through the sampler bound
  beside it. The V3D has no QPU
  program that reads a fourth coordinate, so it refuses the view and the
  pipeline, and such a draw goes to the cores.
- ETC2 and EAC since 1.46, unpacked into 8888 as they are copied in on
  every device (`etc2_textures`), every mode of the format decoded:
  individual, differential, T, H, planar, punchthrough alpha, and EAC's
  alpha and 11-bit channels. No sampler reads such a block where it lies,
  so the image takes the memory of its texels and cannot be copied out of.
  There is no ETC1 and no ASTC.
- B4G4R4A4 and A1R5G5B5 since 1.127, unpacked into 8888 as they are
  copied in on every device, as ETC2 is: twice the memory of the words, no
  copy out, and no attachment of A1R5G5B5 yet.
- The compressed formats are all of BC1 to BC7: BC1 to BC3; since 1.72
  BC4 and BC5 - one channel and two, each the block BC3 keeps its alpha
  in, read as (red, 0, 0, 1) and (red, green, 0, 1); since 1.73 BC7, four
  channels in the same sixteen bytes a block, with subsets, modes, a
  rotation and up to two sets of indices, which is the one of them to
  hold a smooth alpha beside a sharp colour; and since 1.74 BC6H, three
  channels of half float and no alpha, in both the `_ufloat` and the
  `_sfloat` form - a sample reads such a texel held between 0 and 1 and
  rounded to 8 bits, as a float texture's is read, and
  `texture.Texture.partsAt` gives a shader function the halves
  themselves. There is no `_snorm` pair of BC4 and BC5 and no `_srgb`
  form of BC7: a texture holds 0 to 1 and is read as it lies. No BC1 with 1-bit alpha told apart from the opaque one past the
  punch-through rule, and nothing compresses: a blit into a compressed
  image takes nothing. A copy into one from an uncompressed image whose
  texel is as large as a block takes each texel's bytes as a block since
  1.132, Vulkan copying bits (docs/facet-vulkan10.md item 90).
- The float formats are the five Vulkan ones the library takes:
  `r16g16b16a16_sfloat`, `r32g32b32a32_sfloat`, `b10g11r11_ufloat_pack32`,
  `e5b9g9r9_ufloat_pack32` and `r32_sfloat`. There is no `r16_sfloat` or
  `r16g16`, and no signed or unsigned integer format of any width.
  `CmdClearColorImage` writes such an image since 1.61, with the channels
  of `ClearColorValue.float32` as they stand rather than rounded to a byte
  each, so a red of 2 is a red of 2 afterwards as far as the format
  reaches. What still makes no floats is a blit into a float image, which
  takes nothing. A copy into one from an image of another format of its
  size moves the bits since 1.132, as every copy between two formats of
  one size does (docs/facet-vulkan10.md item 90). A blit out
  of one reads it as a sample does, each channel held to 0 to 1 and
  rounded to 8 bits (since 1.126; before that it read as nothing).

## Compute, as it stands

A compute function is called once for each **workgroup**, not once for each
invocation (`shader.Groups`). Since 1.41 a group holds as many invocations
as the function's entry declares - `shader.computeGroup(name, function,
local, shared)` - and the call is given them to make itself: `Groups.local`
is the group's size, with `localIndex`, `globalInvocation` and
`invocations` to number them by, and `Groups.shared` the bytes they share,
read as values by `sharedAs`. So a reduction over a group, or a tile held
in shared memory, is written the way it is in GLSL, as a loop.

What that does not bring:

- **No barrier.** The invocations of a group run in whatever order the
  function loops over them, one after the other in the one call, so a
  barrier is the point *between two loops* inside that call. There is no
  `CmdPipelineBarrier` equivalent for them, and none is needed.
- **No subgroups**: no ballot, no shuffle, no subgroup size. A group is a
  loop on one core, not a warp.
- **Nothing shared between groups.** The shared block is a worker's own:
  cleared for the first group a worker takes and holding what the group
  before it left after that, so a group that reads what it has not written
  reads leavings. Groups still run in no order, on any core, and no two may
  write the same memory.
- **The limits are small by Vulkan's standards**: 1024 by 1024 by 64
  invocations along the axes, 1024 in a group, and 16 KiB shared
  (`PhysicalDeviceLimits.max_compute_work_group_size`,
  `max_compute_work_group_invocations`,
  `max_compute_shared_memory_size`). A group of more is refused as the
  pipeline is made (`error_validation_failed` since 1.133,
  `error_feature_not_present` before). A dispatch has 65535
  groups at most along each axis since 1.128, Vulkan's floor and both
  Mesa drivers' number; until then 2^32 - 1 was said, and a dispatch that
  large overflowed the count of its groups.

A group runs on a worker's stack, so keep what it puts there small. It
writes storage buffers and, since 1.31, storage images (below). Compute and
tessellation run on the cores whichever device the pipeline was made on.

Tessellation has Vulkan's three spacing modes since 1.50
(`shader.Spacing`), and its control function carries floats of its own to
the evaluation function (`shader.control`, `Patch.ownValues`), up to
`PhysicalDeviceLimits.max_tessellation_patch_components` of them. What it
has not got is **point mode** - the tessellator emits triangles, or the
lines of `isolines`, and nothing emits the patch's points on their own -
and a control function cannot move the patch's vertices or
change how many there are: it says the levels and writes the patch's own
floats, and the evaluation function works from the vertices as the vertex
function left them. Where Vulkan rounds an edge's two short fractional
pieces is undefined; here they go one at each end, so that two patches
sharing an edge cut it the same way from either side.

## Left out for this hardware

Logic operations, dual-source blending, geometry shaders, several
viewports and sparse memory are not missing by accident. They cost more
than they would give on *this* hardware, and both the tiled rasterizer on
the cores and the V3D's fixed fragment forms are built the way they are
because of it: a logic operation cannot use the blend fast path and would
have to live in a fragment program the QPUs cannot run, and a geometry
stage wants an allocation between the vertex work and the binning.

Multisampling, which Vulkan 1.0 gives no way to refuse, was on that list
until 1.112. The cores draw four samples a pixel since then, the three
planes past a pixel's first kept in each part's own block rather than in
the tile, so that a frame of one sample is drawn as it was
(docs/facet-vulkan10.md item 61).

Events were on it until 1.129, for the reason that a wait on one has
nothing to wait for behind one in-order queue. That is so, and is why
they cost nothing: lavapipe's queue plays its work in order too, and has
them. An event is an exec waitable, as a fence is, and a `CmdWaitEvents`
finds it set by the work before it or by the host, which Vulkan has set
it before the work is submitted (docs/facet-vulkan10.md item 9). A
pipeline cache was on it as well, for having nothing to cache where nothing
is compiled; the V3D compiles a pipeline's programs since 1.76, so it is
work (item 10), and its four calls are there since 1.130.

None of that is a judgement on the features, and none of it is for ever.
Every one of them is answered by the **device**: a driver for a chip that
has the thing in hardware says yes to it, while the cores and the V3D go
on saying no, and a program that asks `GetPhysicalDeviceFeatures` first
needs no change at all. `docs/facet-todo.md` keeps them as work to do when
such a chip comes in, with what each would cost then.
