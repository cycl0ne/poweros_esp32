//! What the V3D says it can do beyond its limits and its formats: the
//! capabilities `describe` gives its physical device (driver.zig). They
//! are a file of their own so that a host test reads the V3D's own, where
//! `describe` needs the GPU (since 1.254). Every line's comment says why
//! it reads as it does.
const _instance = @import("../../instance/_instance.zig");

pub const can: _instance.Capabilities = .{
    // Only the fixed forms have QPU programs; a pipeline with a function
    // of its own is refused here and runs on the cores instead.
    .own_fragment_functions = false,
    // The TMU reads a texture's format from the image it is given.
    .sampling_format = false,
    // A compute function runs on the cores, whichever device made the
    // pipeline. A compute shader whose SPIR-V the module ships runs on
    // the QPUs where the V3D makes a program of it (since 1.195), as
    // a fragment shader's does; this says where the functions run.
    // Tessellation runs on the cores.
    .compute_on_device = false,
    .tessellation_on_device = false,
    // texture_cutout, whose programs drop a pixel by SETMSF where the
    // texel's alpha is under a half, as Mesa's back end drops one
    // (`qpu.cutout_fragment`, since 1.236); refused until then.
    .discarding_fragment_forms = true,
    // Every fixed form that wants a sampler, since 1.234: the 2D,
    // array, cube and 3D ones since 1.141, their programs the ones of
    // the forms without a sampler and the TMU told the bound sampler
    // whole (beside driver.zig's makePipeline), the shadow one since 1.142, and
    // the cube of an array since 1.234; until then it was refused and
    // drawn on the cores, and this false. A generated program's
    // sampler is the TMU's whole since 1.140 (`tiling.samplerOf`).
    .samplers = true,
    // The TMU's own, 2 to 16 samples, as v3dv has it
    // (v3dv_device.c:349; `tiling.anisotropyOf`). Until 1.140 this was
    // false and the limit 1, as Vulkan asks of a device without it.
    .sampler_anisotropy = true,
    // Bit 1 of the TMU's configuration parameter 1, which v3dv sets
    // from the sampler (v3dv_uniforms.c:213-218; `tiling.parameter1`).
    // Refused until 1.140, with the rest of what a sampler says.
    .unnormalized_coordinates = true,
    // The hardware's own counter, pointed at a word of the frame's by
    // the packet beside a draw and added to the query as the frame is
    // drawn (`cl.occlusionQuery`, since 1.47). What the QPUs were
    // given is still counted by nothing, so a statistics pool is
    // refused here. A timestamp is the library's clock, which every
    // device has (CmdWriteTimestamp).
    .occlusion_queries = true,
    .pipeline_statistics_queries = false,
    .timestamp_queries = true,
    // The tiles' depth and stencil are stored to an image's rows and
    // loaded back from them, as the render target is (`cl.STORE_Z`,
    // `STORE_STENCIL`, since 1.47). The hardware writes a plane of 16
    // bits or of 8 as its own pixels one after another, so the image's
    // format holds that plane alone: D16_UNORM_S8_UINT keeps neither
    // here.
    .stored_depth = true,
    .stored_stencil = true,
    .stored_both = false,
    // The tiles keep a depth of 24 bits where the attachment's format
    // has one (`cl.renderingCommon`'s depth_24), and store it in a
    // word with its stencil, D24S8, either plane alone or both
    // (`cl.STORE_ZSTENCIL`), as v3dv draws X8_D24_UNORM_PACK32 and
    // D24_UNORM_S8_UINT (v3dvx_formats.c:206, 209, 555-570;
    // v3dvx_cmd_buffer.c:213-223, 997). Since 1.224.
    .depth24 = true,
    // A sampled D16_UNORM lies as a texture does here, the pass
    // storing its depth in the level's tiling, and the TMU reads it as
    // DEPTH_COMP16, as v3dv does (v3dvx_formats.c:204,
    // v3dvx_cmd_buffer.c:396-406; `_image.deviceLaid`). Refused until
    // 1.142, the format query leaving the sampled bits out since 1.80.
    // Unfiltered, as v3dv has D16_UNORM here (v3dvx_formats.c:204, its
    // filtering false, so v3dv_formats.c:273-276 gives no
    // FILTER_LINEAR), and of the stencils D24_UNORM_S8_UINT's alone,
    // v3dv's one format of both (v3dvx_formats.c:209; since 1.240).
    .sampled_depth = true,
    .sampled_stencil = false,
    // But D24_UNORM_S8_UINT's stencil, the word read as
    // R8G8B8A8_UINT under SWIZ_X001, as v3dv reads a view of that
    // aspect (v3dv_image.c:781-800; `tiling.Texels.stencil`; since
    // 1.240).
    .sampled_word_stencil = true,
    .filtered_depth = false,
    // Its TMU is fed texels the library unpacked, so a compressed
    // image is unpacked on the copy here as before.
    .kept_compressed = false,
    // But a float one is kept as it lies, the TMU sampling each of the
    // five in its own type, and a program reading and writing RGBA16F,
    // RGBA32F and R32F (v3dvx_formats.c:136, :142, :181, :200-201;
    // `tiling.Texels`, `compile.StorageFormat`; since 1.241). Neither
    // of 32-bit floats is filtered (`filtered_float32` stays false).
    .kept_floats = true,
    // A texture of its own channels is kept as it lies, each format
    // its TMU's type of them, RG8, R16, RG16 and RGBA16, as v3dv
    // samples them (v3dvx_formats.c:137, :152, :158, :175;
    // `tiling.Texels`; since 1.251), and a program reads and writes
    // one as a storage image (`compile.StorageFormat`). Until 1.251 it
    // was refused here, the TMU fed what the library unpacked.
    .wide_channels = true,
    // A texture of whole numbers is kept as it lies, each format its
    // TMU's type of them, R8I to RGBA32UI, as v3dv samples them
    // (v3dvx_formats.c:127-183; `tiling.Texels`; since 1.242). The
    // compiler reads them at 16 bits or 32 (since 1.239), and until
    // 1.242 the format was refused here.
    .whole_textures = true,
    // Storage buffer stores and atomics in a fragment program,
    // through the TMU (since 1.170), and a vertex program's, in its
    // coordinate program as well (v3dv_device.c:359; since 1.244).
    .fragment_stores = true,
    .vertex_stores = true,
    // Every format of StorageImageExtendedFormats a storage image's,
    // each kept as it lies and read and written by the compiled
    // programs, as v3dv has shaderStorageImageExtendedFormats
    // (v3dv_device.c:363; `compile.StorageFormat`): the 2-10-10-10
    // words the last of them (since 1.254).
    .storage_extended_formats = true,
    // A cube of an array, as v3dv has imageCubeArray
    // (v3dv_device.c:331; since 1.234): the view, told the TMU as
    // many cubes deep (`_play.zig`'s `tmuConfiguration`;
    // v3dvx_image.c:89-93), and the fixed forms that read it, whose
    // program writes which cube to TMUI (`qpu.cube_array_fragment`).
    // Refused, view and pipeline, until 1.234.
    .cube_arrays = true,
    // ETC2 and EAC are unpacked by the library as they are copied in,
    // which is the same work on either device.
    .etc2_textures = true,
    // The TMU reads an R8 texture with a swizzle of its own, and has
    // never spread an 8888 texel: one byte a texel there, and the
    // packed flag costs nothing and changes nothing (tiling.zig).
    .small_texels = true,
    // A subpass of several colour attachments is drawn together, in
    // one frame of a render target for each, a compiled program
    // writing each at its location (`compile.most_colors`), as v3dv
    // draws one (since 1.233, docs/facet-vulkan10.md item 55; once for
    // each until then). A fixed form writes location 0's.
    .several_outputs = true,
    // A set layout's own sampler is the library's doing, not a
    // driver's: it is kept here as well, though no program of the QPUs
    // reads a sampler.
    .immutable_samplers = true,
    // Version 7.1 has both of these: the clamp is a bit of the
    // configuration, which turns the clip to the z planes off with it
    // as Vulkan has a depth clamp, and the bounds are a packet of
    // their own (`cl.depthBounds`, since 1.47).
    .depth_clamp = true,
    .depth_bounds = true,
    // A V3D texture lies the way its TMU reads it, and since 1.217 a
    // function of the program's run on the cores reads and writes a
    // view's texels there (`_image.deviceTexels`, through
    // `texture_offset`): a storage image is written through as it is
    // on the cores. No QPU program reads or writes one yet
    // (docs/facet-vulkan10.md item 57): a compute shader that does
    // runs its function on the cores.
    .storage_images = true,
    // A texel buffer is a buffer's bytes and a format: nothing of a
    // device's own layout is in it, so every device takes one. A
    // function of the program's reads it on the cores, and since 1.271
    // the TMU a compiled program's, as v3dv reads one
    // (`compile.Sampler.buffer`, `_play.texelsBy`): of every format but
    // the three of three channels of 32 bits, which it has no type of
    // (`three_channel_texels` false).
    .texel_buffers = true,
    // A fragment program reads an input attachment through the TMU,
    // where the pass stored it (`compile.readSubpass`; since 1.216,
    // docs/facet-vulkan10.md item 56). One the same subpass draws
    // into it reads out of the tile buffer, its render target's
    // colour, as v3dv does (lower_tlb_input_attachment_instr,
    // v3dv_pipeline.c:301-356; vir_emit_tlb_color_read, nir_to_vir.c:
    // 2731-2815), the pipeline keyed by the subpass's `tile_inputs`
    // (since 1.237). Each its own render target, so a subpass that
    // reads several of its own is drawn together all the same.
    .input_attachments = true,
    .tile_inputs = true,
    .every_tile_input = true,
    // The fourteen colour attachments of 0 to 1 and of floats of
    // docs/facet-vulkan10.md item 36, each in its own output format
    // and internal type (`v3d.target`, since 1.228), and since 1.229
    // its twenty-one of whole numbers, written a word a channel and
    // held to the channel by the tiles (`cl.typeClamp`). Floats of 32
    // bits not blended, the tiles mixing bytes and half-floats alone;
    // and none of them read back by the TMU but the whole numbers,
    // which `whole_textures` reads where the tiles stored them, and a
    // subpass out of the tile buffer a word a channel (f32_color_rb,
    // v3dv_pipeline.c:1253-1256; since 1.243).
    .texel_targets = true,
    .whole_targets = true,
    .float32_blend = false,
    .target_reads = false,
    // A dynamic buffer descriptor is a pointer and a range, shifted
    // by what the bind gave: the function that reads it is the
    // program's, so every device takes one.
    .dynamic_descriptors = true,
    // A colour attachment is drawn as a pass of its own, so each
    // takes the mixing asked for it as it is drawn.
    .independent_blend = true,
    // The hardware's own depth offset, a packet beside the
    // configuration that enables it (`cl.depthOffset`): the units are
    // the depth buffer's smallest differences and the factor the
    // triangle's slope, as Vulkan asks (since 1.47).
    .depth_bias = true,
    // The depth pre-pass is the rasterizer's (driver/cpu/raster/prepass.zig).
    .depth_prepass = false,
    .points_and_lines = true,
    .depth_test = true,
    .stencil_test = true,
    .blending = true,
    .indirect_draws = true,
    .secondary_command_buffers = true,
    .several_subpasses = true,
    .several_color_attachments = true,
    .texture_arrays = true,
    .cube_maps = true,
    .textures_3d = true,
    .compressed_textures = true,
    .float_textures = true,
    // Four samples a pixel, in tiles of four (since 1.148,
    // docs/facet-vulkan10.md item 61): the frame takes its coverage at
    // four places, stores its colour and its depth all four together
    // where their images keep them (`_image.Image.quads`), and averages
    // the colour into a resolve attachment as each tile ends, or on the
    // CPU where the render area is not of whole supertiles
    // (`frame.tilesInArea`). A program fetches a sample of such an
    // image in the pixel's quad (since 1.209, step V7;
    // `compile.Lookup.fetch_sample`).
    .multisampling = true,
    // A subpass of no colour attachment, or of unused ones alone: the
    // frame's one render target the unused one v3dv configures
    // (`cl.unusedRenderTarget`), its tiles moving no colour, its draws
    // the program of no colour or one compiled for none (since 1.150,
    // docs/facet-vulkan10.md item 43). A subpass of no attachment at
    // all draws at its pipelines' count, four as well, the frame
    // started again at four where its first draw asks for them, as
    // v3dv's job is (`_play.zig`'s `restartAtFour`, item 61's V8).
    .colorless_subpasses = true,
};
