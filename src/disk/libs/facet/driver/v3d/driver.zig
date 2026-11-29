// SPDX-License-Identifier: MIT
//! The second driver: the BCM2712's V3D 7.1, the 3D core of its VideoCore
//! VII, a module of its own in LIBS:facet/ (v3d_fdriver.zig). What knows the
//! hardware is the Zig module `v3d` (v3d.zig); this is its table, and
//! `_play.zig` a command buffer made into its control lists.
//!
//! The board part is what finds it: where the machine has no such part the
//! instance lists no device of it. It is switched on when a device first
//! wants it, and what that makes - the MMU's table, the interrupts, the
//! programs - stays while any queue, block of memory or pipeline's program
//! is left, in the one `Hardware` all the instances of the library share.
//! It goes back to nothing but stays powered: a second power-up after a
//! power-down halted the machine.
//!
//! Vertex functions stay the program's, and run on the cores; pixels are the
//! V3D's, and it has a program for each fixed form of fragment function
//! (shader.Fixed), so a pipeline with another fragment function is refused.
//!
//! **Its memory is one heap**, what DMA reaches, each block mapped for the
//! V3D as it is allocated. Only what the V3D reads has to reach it: vertices
//! and uniforms go out as a frame is sent (`_play.zig`), texels as they are
//! copied in, and an image drawn into is written back before and dropped
//! from the caches after, so that for a program the type is coherent.
//! Textures lie in the V3D's own layout (`tiling.zig`).

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const facet = sdk.facet;
const v3d = @import("v3d");
const ExecBase = sdk.interface.exec.ExecBase;
const facet_version = @import("../../facet_version.zig");
const FacetBase = @import("../../facet_base.zig").FacetBase;
const _objects = @import("../../_objects.zig");
const _render = @import("../../render/_render.zig");
const _instance = @import("../../instance/_instance.zig");
const PhysicalDevice = _instance.PhysicalDevice;
const Device = @import("../../device/_device.zig").Device;
const _memory = @import("../../memory/_memory.zig");
const DeviceMemory = _memory.DeviceMemory;
const Pipeline = @import("../../pipeline/_pipeline.zig").Pipeline;
const Queue = @import("../../queue/_queue.zig").Queue;
const CommandBuffer = @import("../../command/_command.zig").CommandBuffer;
const _driver = @import("../_driver.zig");
const _image = @import("../../image/_image.zig");
const _format = @import("../_format.zig");
const _play = @import("_play.zig");
const _vertices = @import("../_vertices.zig");
const qpu = v3d.qpu;
const compile = v3d.compile;
const tiling = v3d.tiling;
const Block = v3d.Block;

pub const ops = _driver.Ops{
    .describe = &describe,
    .format_properties = &_format.properties,
    .allocate_memory = &allocateMemory,
    .free_memory = &freeMemory,
    .make_pipeline = &makePipeline,
    .unmake_pipeline = &unmakePipeline,
    .open_queue = &_play.open,
    .close_queue = &_play.close,
    .execute = &execute,
    .texture_offset = &textureOffset,
    .texture_memory = &textureMemory,
    .texture_level = &textureLevel,
    .picture_memory = exec.MEMF_DMA,
};

/// Where the programs are on the V3D.
pub const Programs = struct {
    coordinate: u32,
    vertex: [qpu.most_varyings + 1]u32,
    color: u32,
    texture: u32,
    texture_color: u32,
    array: u32,
    cube: u32,
    /// `qpu.cube_array_fragment` (since 1.234).
    cube_array: u32,
    volume: u32,
    shadow: u32,
    /// `qpu.no_color_fragment` (since 1.150).
    no_color: u32,
    /// The fixed forms' programs for a render target of 32-bit floats
    /// (`qpu.wide`, since 1.228): each reads one uniform more, the TLB
    /// write's specifier, after its own.
    wide: Colors,
    /// `qpu.words_fragment`: a clear's four words into a render target
    /// taken a word a channel, of 32-bit floats or whole numbers, as v3dv
    /// clears one (since 1.229).
    words: u32,
    /// `qpu.targeted_color_fragment`: the colour of the vertices into a
    /// render target of half-floats but 0, named by its one uniform
    /// (since 1.233).
    targeted_color: u32,
};

/// The programs of the fixed forms that write a colour.
pub const Colors = struct {
    color: u32,
    texture: u32,
    texture_color: u32,
    array: u32,
    cube: u32,
    cube_array: u32,
    volume: u32,
    shadow: u32,
};

/// What the V3D has while anything uses it. Its job, and its table, are
/// one at a time: both are taken under `FacetBase.v3d_lock`.
pub const Hardware = struct {
    gpu: v3d.Gpu,
    space: v3d.Space,
    engine: v3d.Engine,
    /// The queues, the blocks of memory and the pipelines' programs that
    /// hold it.
    users: u32,
    programs_block: Block,
    programs: Programs,
    /// The program of no colour as a draw takes a pipeline's own: what
    /// draws in a subpass of no colour where the pipeline's program was
    /// not compiled for one, and for a pipeline of no fragment stage
    /// (`_play.zig`'s `draw` and `clearRectangle`, since 1.150). Its block
    /// is `programs_block`, given back with the rest.
    no_color: Shader,
    /// `texture_cutout`'s programs, the same way, so that the shader record
    /// says what Mesa's back end says of them: Z written and early Z off,
    /// as for any program that drops pixels. Into a render target of
    /// half-floats, of 32-bit floats, and where the frame has no render
    /// target 0 (`qpu.cutout_fragment`, `qpu.wide_cutout_fragment`,
    /// `qpu.colorless_cutout_fragment`; since 1.236). Their uniforms are
    /// the draw's (`_play.zig`'s `textureUniforms`), not these.
    cutout: Shader,
    wide_cutout: Shader,
    colorless_cutout: Shader,
    /// The texture form's programs over a texture of whole numbers, the
    /// same way: unsigned and signed, into half-floats and into 32-bit
    /// floats (`qpu.whole_texture_fragment` and the others, since 1.242),
    /// their streams Mesa's (`compile.whole_texture_stream`), which the
    /// draw writes as a compiled program's (`_play.zig`'s `wholeProgram`).
    whole_texture: Shader,
    wide_whole_texture: Shader,
    signed_texture: Shader,
    wide_signed_texture: Shader,
    /// The table has changed since the MMU last read it.
    stale: bool = false,
    /// A job faulted or never ended. Nothing more is sent: what comes after
    /// it would be drawn over what it left.
    broken: bool = false,
    /// Its QPUs, the slices times the QPUs of each: devinfo's qpu_count
    /// (v3d_device_info.c:74), which a pipeline's spill buffer is made for
    /// (since 1.177).
    qpus: u32 = 0,
    /// Its version, devinfo's ver (v3d_device_info.c:65-68), and
    /// HUB_IDENT3's IP revision, devinfo's rev (:106), which a dispatch's
    /// count of batches is written by (`csd.configuration`; since 1.195).
    version: u32 = 0,
    revision: u32 = 0,
};

fn describe(sys: *ExecBase, physical: *PhysicalDevice) callconv(.c) bool {
    if (v3d.Gpu.find(sys) == null) return false;
    physical.properties = .{
        .api_version = facet.API_VERSION_1_0,
        .driver_version = facet.makeVersion(facet_version.LIBRARY_VERSION, facet_version.LIBRARY_REVISION, 0),
        .vendor_id = 0x14E4,
        .device_id = 0x2712,
        .device_type = .integrated_gpu,
        .device_name = @splat(0),
        // Filled from the properties themselves once they are all here,
        // just below, so the UUID cannot fall out of step with them.
        .pipeline_cache_uuid = undefined,
        .sparse_properties = .{},
        // The library's own numbers, with what this hardware decides for
        // itself set over them. Everything not named here the V3D answers
        // for exactly as the cores do, because the library's own objects
        // decide it (`_instance.limits`).
        .limits = said: {
            var said = _instance.limits;
            // A program samples through the sampler bound beside its
            // texture, and the TMU is given all of it as v3dv packs it
            // (`tiling.samplerOf`, since 1.140): as many a stage as a
            // module may declare (`compile.most_samplers`), each a unit of
            // its own (since 1.173; one before, and a set's held to the
            // sets). What a set holds is the library's to say: the units
            // are a stage's, not a set's. The bias, the anisotropy and the
            // precision are v3dv's for this GPU (v3dv_device.c:1153, 1158,
            // 1159); the bias is what Vulkan asks at least 2 of, and the
            // field holds -128 to just under 128
            // (`tiling.SamplerState.bias`). A fixed form that wants a
            // sampler reads it the same way (since 1.141; every one since
            // 1.234).
            said.max_per_stage_descriptor_samplers = compile.most_samplers;
            said.max_sampler_lod_bias = 14;
            said.max_sampler_anisotropy = 16;
            said.mipmap_precision_bits = 8;
            // A texture a unit: as many as the samplers (since 1.173).
            said.max_per_stage_descriptor_sampled_images = compile.most_samplers;
            // Storage images since 1.217 (`can.storage_images`): v3dv's
            // MAX_STORAGE_IMAGES a stage (v3dv_limits.h:51;
            // v3dv_device.c:1091), and Vulkan's 24 a set, where v3dv says
            // its four stages' 4 apiece (v3dv_device.c:1105-1106), 16,
            // under the 24 Vulkan 1.0 asks. A set's descriptors are the
            // library's to hold, so the set takes what Vulkan asks. Input
            // attachments as v3dv has them, MAX_INPUT_ATTACHMENTS a stage
            // and a set (v3dv_limits.h:52; v3dv_device.c:1092, :1107;
            // since 1.216): each a unit of the TMU's, as a texture is.
            said.max_per_stage_descriptor_storage_images = 4;
            said.max_descriptor_set_storage_images = 24;
            said.max_per_stage_descriptor_input_attachments = 4;
            // A compiled fragment program writes a colour at each of
            // locations 0 to 3, each into its render target (since 1.233,
            // docs/facet-vulkan10.md item 55; one until then): v3dv's
            // max_rts (v3dv_device.c:1135), facet's most colour
            // attachments. Its outputs with the storage buffers and images
            // a stage has, as v3dv sums the three (:1137-1139).
            said.max_fragment_output_attachments = v3d.cl.most_render_targets;
            said.max_fragment_combined_output_resources = v3d.cl.most_render_targets + said.max_per_stage_descriptor_storage_buffers + said.max_per_stage_descriptor_storage_images;
            said.max_descriptor_set_input_attachments = 4;
            // What this device will sample from, by what the image holds: a
            // colour, and a depth since 1.142 (`can.sampled_depth`), each
            // of one sample or four: one of four it draws into since 1.148,
            // and since 1.209 its TMU fetches a sample where the frame
            // stored it, in the pixel's quad (item 61's V7), as v3dv
            // reports 1 and 4 on this same V3D (`supported_sample_counts`,
            // v3dv_device.c:1024-1027, :1179-1189). A whole-number format of
            // one sample, the library's table (`can.whole_textures`, since
            // 1.242), where v3dv says four as well; and a D24_UNORM_S8_UINT's
            // stencil of one (`can.sampled_word_stencil`, since 1.240),
            // which until 1.242 this said 0 of. A storage image is of one sample,
            // the library's table (since 1.217), as v3dv's is
            // (v3dv_device.c:1188), shaderStorageImageMultisample being
            // false.
            said.sampled_image_color_sample_counts = facet.SAMPLE_COUNT_1 | facet.SAMPLE_COUNT_4;
            said.sampled_image_depth_sample_counts = facet.SAMPLE_COUNT_1 | facet.SAMPLE_COUNT_4;
            said.sampled_image_stencil_sample_counts = facet.SAMPLE_COUNT_1;
            // The rasterizer places an edge in 1/64 of a pixel, not 1/256,
            // and a point's or a line's width is told apart that finely
            // with it.
            said.sub_pixel_precision_bits = 6;
            said.point_size_granularity = 1.0 / 64.0;
            said.line_width_granularity = 1.0 / 64.0;
            // A viewport's position is written as a signed 16-bit whole
            // part and a 6-bit fraction (`cl.zig`), so the furthest a
            // corner may lie is -32768 and 16383.996, the largest the
            // encoding holds.
            said.viewport_bounds_range = .{ -32768, 16383 };
            // A constant texel offset, which the cores apply and this
            // device refuses: `spirv.look` turns the `ConstOffset` image
            // operand away against this driver's own profile and
            // `compile` answers `Error.Operands`, so a pipeline asking
            // for one is refused where it is made. Vulkan asks -8 and 7
            // of every implementation unconditionally, so a zero here is
            // a shortfall of this device and not a choice - the shape
            // `samplers` is in, and item 28's remaining half.
            //
            // **Read off the profile rather than written down.** Without
            // something here this device would inherit the cores' range
            // from `_instance.limits` and advertise an offset it refuses
            // every use of, which is worse than advertising none; and a
            // number written here by hand would have to be remembered on
            // the day the QPUs learn the operand. The limit follows the
            // capability instead, and cannot fall out of step with it.
            const offsets = compile.profile.takesImageOperand(.const_offset);
            said.min_texel_offset = if (offsets) _instance.limits.min_texel_offset else 0;
            said.max_texel_offset = if (offsets) _instance.limits.max_texel_offset else 0;
            // The varyings a vertex hands on: eight, which is the limit of
            // this library's own QPU code and not of the V3D. The hardware
            // takes 64 - Mesa's v3dv reports `16 * 4` for both rows on this
            // same V3D 7.1 (src/broadcom/vulkan/v3dv_device.c, from
            // `V3D_MAX_FS_INPUTS` in src/broadcom/common/v3d_limits.h), its
            // compiler writing each output into the VPM as it is made
            // (`vir_STVPMV`, src/broadcom/compiler/nir_to_vir.c). This
            // compiler instead keeps every varying in one of ten usable
            // registers beside the four floats a program needs of its own
            // (compile.zig), and the vertex programs are pregenerated, one
            // for each count, `programs.vertex` being
            // `qpu.most_varyings + 1` long. So the number is read off the
            // compiler's own cap, for the reason the texel offsets are read
            // off its profile: the cores report `shader.MAX_VARYINGS` since
            // 1.90, and without these two lines this device would inherit
            // 64 and refuse every pipeline above 8 while advertising it
            // takes them. It rises when the compiler's vertex outputs are
            // ported from Mesa's, not by writing a larger number here.
            // Item 17 of docs/facet-vulkan10.md. (1.90 called this a real
            // ceiling of the hardware, which Mesa shows it is not.)
            said.max_vertex_output_components = compile.most_varyings;
            said.max_fragment_input_components = compile.most_varyings;
            // One layer a framebuffer. A frame here is one pass of the
            // binner and one render control list over one layer; v3dv
            // takes 256 by emitting `NUMBER_OF_LAYERS` before the binning
            // mode, sizing the tile lists and the tile state for every
            // layer, and walking the render list once a layer at that
            // layer's tile lists and addresses (`job_emit_binning_prolog`
            // and `cmd_buffer_emit_render_pass_layer_rcl`,
            // src/broadcom/vulkan/v3dvx_cmd_buffer.c), which is the port
            // this number waits on. What it already does is begin at the
            // layer a view names, as v3dv's `v3dv_layer_offset` does
            // (`_play.zig`, since 1.91). Item 22.
            said.max_framebuffer_layers = 1;
            break :said said;
        },
    };
    physical.properties.pipeline_cache_uuid = _driver.cacheUuid(&physical.properties);
    // The library's own two numbers, which left the limits at 1.82.
    physical.tile_size = v3d.frame.tile_pixels;
    physical.cores = 1;
    const name = "VideoCore VII V3D 7.1";
    @memcpy(physical.properties.device_name[0..name.len], name);
    physical.can = .{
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
        // whole (beside makePipeline), the shadow one since 1.142, and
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
        // device's own layout is in it, so every device takes one. What
        // reads it is a function of the program's, which on a device
        // without them is its compute functions, run on the cores.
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
    physical.queue_family = .{
        .queue_flags = facet.QUEUE_GRAPHICS | facet.QUEUE_COMPUTE | facet.QUEUE_TRANSFER,
        .queue_count = 1,
        .timestamp_valid_bits = 64,
        .min_image_transfer_granularity = .{ .width = 1, .height = 1, .depth = 1 },
    };
    describeMemory(sys, &physical.memory);
    return true;
}

/// The one heap and its type, and the type with nothing behind it.
fn describeMemory(sys: *ExecBase, into: *facet.PhysicalDeviceMemoryProperties) void {
    into.* = std.mem.zeroes(facet.PhysicalDeviceMemoryProperties);
    var size: u64 = 0;
    if (sys.LockExecList(exec.EXECLIST_MEMORY)) |list| {
        var it = list.iterator();
        while (it.next()) |node| {
            const region: *const exec.MemHeader = @fieldParentPtr("node", node);
            if (region.attributes & exec.MEMF_DMA != 0) size += @intFromPtr(region.upper) - @intFromPtr(region.lower);
        }
        sys.UnlockExecList(exec.EXECLIST_MEMORY);
    }
    into.memory_heaps[0] = .{ .size = size, .flags = facet.MEMORY_HEAP_DEVICE_LOCAL, .attributes = exec.MEMF_DMA };
    into.memory_types[0] = .{
        .property_flags = facet.MEMORY_PROPERTY_DEVICE_LOCAL | facet.MEMORY_PROPERTY_HOST_VISIBLE | facet.MEMORY_PROPERTY_HOST_COHERENT | facet.MEMORY_PROPERTY_HOST_CACHED | facet.MEMORY_PROPERTY_DMA,
        .heap_index = 0,
    };
    into.memory_types[1] = .{ .property_flags = facet.MEMORY_PROPERTY_DEVICE_LOCAL | facet.MEMORY_PROPERTY_LAZILY_ALLOCATED, .heap_index = 0 };
    into.memory_heap_count = 1;
    into.memory_type_count = 2;
}

/// The V3D held once more, switched on if this is the first; null when it
/// cannot be had.
pub fn hold(base: *FacetBase) ?*Hardware {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&base.v3d_lock);
    defer sys.ReleaseSemaphore(&base.v3d_lock);
    if (base.v3d) |made| {
        const hardware: *Hardware = @ptrCast(@alignCast(made));
        hardware.users += 1;
        return hardware;
    }
    const hardware = _objects.create(sys, Hardware) orelse return null;
    if (!bringUp(sys, hardware)) {
        _objects.destroy(sys, hardware);
        return null;
    }
    base.v3d = hardware;
    return hardware;
}

/// The V3D held once more for a block of memory or a program a device
/// makes. The device's queue holds it from CreateDevice to DestroyDevice
/// (`_play.open`), so it is there and this cannot fail, as v3dv's device
/// works on the hardware its physical device opened (v3dv_device.c:1514
/// `create_physical_device`). Since 1.134: AllocateMemory and the fragment
/// program held it with `hold`, and answered `error_initialization_failed`
/// where it would not come up, which neither call lists and no program
/// reached.
fn holdAgain(base: *FacetBase) *Hardware {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&base.v3d_lock);
    defer sys.ReleaseSemaphore(&base.v3d_lock);
    const hardware: *Hardware = @ptrCast(@alignCast(base.v3d.?));
    hardware.users += 1;
    return hardware;
}

fn bringUp(sys: *ExecBase, hardware: *Hardware) bool {
    hardware.users = 1;
    hardware.stale = false;
    hardware.broken = false;
    hardware.gpu = v3d.Gpu.find(sys) orelse return false;
    hardware.gpu.powerUp() catch return false;
    const ident = hardware.gpu.identify();
    hardware.qpus = ident.slices * ident.qpus_per_slice;
    hardware.version = ident.version * 10 + ident.revision;
    hardware.revision = ident.ip_revision;
    hardware.space = v3d.Space.open(&hardware.gpu) orelse return false;
    if (!hardware.engine.start(&hardware.gpu, &hardware.space, ident.virtual_bits)) {
        hardware.space.close();
        return false;
    }
    if (!loadPrograms(hardware)) {
        hardware.engine.stop();
        hardware.space.close();
        return false;
    }
    return true;
}

/// The fixed forms' programs for 32-bit floats, in `Colors`' order.
const wide_fragments = [_]*const qpu.Fragment{ &qpu.wide_color_fragment, &qpu.wide_texture_fragment, &qpu.wide_texture_color_fragment, &qpu.wide_array_fragment, &qpu.wide_cube_fragment, &qpu.wide_cube_array_fragment, &qpu.wide_volume_fragment, &qpu.wide_shadow_fragment };

/// Every program in one block of the V3D's.
fn loadPrograms(hardware: *Hardware) bool {
    const fragments = [_]*const qpu.Fragment{ &qpu.color_fragment, &qpu.texture_fragment, &qpu.texture_color_fragment, &qpu.array_fragment, &qpu.cube_fragment, &qpu.cube_array_fragment, &qpu.volume_fragment, &qpu.shadow_fragment, &qpu.no_color_fragment, &qpu.words_fragment, &qpu.targeted_color_fragment, &qpu.cutout_fragment, &qpu.wide_cutout_fragment, &qpu.colorless_cutout_fragment, &qpu.whole_texture_fragment, &qpu.wide_whole_texture_fragment, &qpu.signed_texture_fragment, &qpu.wide_signed_texture_fragment } ++ wide_fragments;
    var words: usize = qpu.coordinate_program.len;
    for (0..qpu.most_varyings + 1) |varyings| words += qpu.vertexProgram(@intCast(varyings)).len;
    for (fragments) |fragment| words += fragment.code.len;
    const block = hardware.space.alloc(@intCast(words * 8)) orelse return false;
    if (!hardware.space.flush()) {
        var given_back = block;
        hardware.space.free(&given_back);
        return false;
    }
    var used: u32 = 0;
    const put = struct {
        fn program(at: Block, offset: *u32, code: []const u64) u32 {
            const into: [*]u64 = @ptrCast(@alignCast(at.cpu + offset.*));
            @memcpy(into[0..code.len], code);
            const address = at.address + offset.*;
            offset.* += @intCast(code.len * 8);
            return address;
        }
    }.program;
    hardware.programs.coordinate = put(block, &used, &qpu.coordinate_program);
    for (&hardware.programs.vertex, 0..) |*address, varyings| address.* = put(block, &used, qpu.vertexProgram(@intCast(varyings)));
    hardware.programs.color = put(block, &used, qpu.color_fragment.code);
    hardware.programs.texture = put(block, &used, qpu.texture_fragment.code);
    hardware.programs.texture_color = put(block, &used, qpu.texture_color_fragment.code);
    hardware.programs.array = put(block, &used, qpu.array_fragment.code);
    hardware.programs.cube = put(block, &used, qpu.cube_fragment.code);
    hardware.programs.cube_array = put(block, &used, qpu.cube_array_fragment.code);
    hardware.programs.volume = put(block, &used, qpu.volume_fragment.code);
    hardware.programs.shadow = put(block, &used, qpu.shadow_fragment.code);
    hardware.programs.no_color = put(block, &used, qpu.no_color_fragment.code);
    hardware.programs.words = put(block, &used, qpu.words_fragment.code);
    hardware.programs.targeted_color = put(block, &used, qpu.targeted_color_fragment.code);
    var wide: [wide_fragments.len]u32 = undefined;
    for (&wide, wide_fragments) |*address, fragment| address.* = put(block, &used, fragment.code);
    hardware.programs.wide = .{ .color = wide[0], .texture = wide[1], .texture_color = wide[2], .array = wide[3], .cube = wide[4], .cube_array = wide[5], .volume = wide[6], .shadow = wide[7] };
    hardware.no_color = noColorShader(block, hardware.programs.no_color);
    hardware.cutout = fixedShader(block, put(block, &used, qpu.cutout_fragment.code), &qpu.cutout_fragment);
    hardware.wide_cutout = fixedShader(block, put(block, &used, qpu.wide_cutout_fragment.code), &qpu.wide_cutout_fragment);
    hardware.colorless_cutout = fixedShader(block, put(block, &used, qpu.colorless_cutout_fragment.code), &qpu.colorless_cutout_fragment);
    hardware.whole_texture = fixedShader(block, put(block, &used, qpu.whole_texture_fragment.code), &qpu.whole_texture_fragment);
    hardware.wide_whole_texture = fixedShader(block, put(block, &used, qpu.wide_whole_texture_fragment.code), &qpu.wide_whole_texture_fragment);
    hardware.signed_texture = fixedShader(block, put(block, &used, qpu.signed_texture_fragment.code), &qpu.signed_texture_fragment);
    hardware.wide_signed_texture = fixedShader(block, put(block, &used, qpu.wide_signed_texture_fragment.code), &qpu.wide_signed_texture_fragment);
    for ([_]*Shader{ &hardware.whole_texture, &hardware.wide_whole_texture, &hardware.signed_texture, &hardware.wide_signed_texture }) |made| wholeStream(made);
    hardware.space.toGpu(&block);
    hardware.programs_block = block;
    return true;
}

/// `qpu.no_color_fragment` at `address` in `block`, as a compiled
/// program is kept: its one uniform the depth's write specifier, and what
/// the shader record says of it.
fn noColorShader(block: Block, address: u32) Shader {
    var made = fixedShader(block, address, &qpu.no_color_fragment);
    made.uniforms[0] = .{ .float = @bitCast(qpu.no_color_specifier) };
    return made;
}

/// A program written here at `address` in `block`, as a compiled program
/// is kept: what the shader record says of it, and no uniform stream of
/// its own, which the draw writes (since 1.236; `noColorShader`'s before).
/// A program of the texture form over whole numbers given its stream,
/// Mesa's: P0 and P1, and into 32-bit floats the TLB write's specifier
/// (since 1.242). Written where the Hardware keeps it: a Shader is
/// 16 KiB, and one made and handed back by value four times over put
/// 80 KiB on the stack of the task that opens the device, past the end
/// of a shell's (`dos.CLI_DEFAULT_STACK`, 32 KiB) on the board.
fn wholeStream(made: *Shader) void {
    const stream: []const compile.Word = if (made.uniform_count == compile.whole_wide_stream.len) &compile.whole_wide_stream else &compile.whole_texture_stream;
    std.debug.assert(stream.len == made.uniform_count);
    @memcpy(made.uniforms[0..stream.len], stream);
}

fn fixedShader(block: Block, address: u32, fragment: *const qpu.Fragment) Shader {
    return .{
        .block = block,
        .address = address,
        .varyings = fragment.varyings,
        .uniforms = undefined,
        .uniform_count = fragment.uniforms,
        .threads = fragment.threads,
        .center_w = fragment.center_w,
        .lock_scoreboard_on_first_thrsw = fragment.lock_scoreboard_on_first_thrsw,
        .writes_z = fragment.writes_z,
        .disable_ez = fragment.disable_ez,
    };
}

/// The V3D let go of once, what it holds given back with the last. The core
/// stays powered and its clock running.
pub fn letGo(base: *FacetBase, hardware: *Hardware) void {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&base.v3d_lock);
    defer sys.ReleaseSemaphore(&base.v3d_lock);
    hardware.users -= 1;
    if (hardware.users != 0) return;
    hardware.space.free(&hardware.programs_block);
    hardware.engine.stop();
    hardware.space.close();
    base.v3d = null;
    _objects.destroy(sys, hardware);
}

fn allocateMemory(device: *Device, memory: *DeviceMemory) callconv(.c) facet.Result {
    const bytes = std.math.cast(u32, memory.size) orelse return .error_out_of_device_memory;
    if (bytes == 0) return .error_out_of_device_memory;
    const base = device.base;
    const sys = device.sys;
    const kept = _objects.create(sys, Block) orelse return .error_out_of_host_memory;
    const hardware = holdAgain(base);
    sys.ObtainSemaphore(&base.v3d_lock);
    const block = hardware.space.alloc(bytes);
    if (block != null) hardware.stale = true;
    sys.ReleaseSemaphore(&base.v3d_lock);
    kept.* = block orelse {
        letGo(base, hardware);
        _objects.destroy(sys, kept);
        return .error_out_of_device_memory;
    };
    memory.block = @ptrCast(kept);
    memory.block_bytes = 0;
    memory.data = kept.cpu;
    return .success;
}

fn freeMemory(device: *Device, memory: *DeviceMemory) callconv(.c) void {
    const base = device.base;
    const sys = device.sys;
    const kept: *Block = @ptrCast(@alignCast(memory.block.?));
    const hardware: *Hardware = @ptrCast(@alignCast(base.v3d.?));
    sys.ObtainSemaphore(&base.v3d_lock);
    hardware.space.free(kept);
    hardware.stale = true;
    sys.ReleaseSemaphore(&base.v3d_lock);
    _objects.destroy(sys, kept);
    letGo(base, hardware);
}

/// What a pipeline whose fragment shader the V3D compiles itself keeps.
pub const Shader = struct {
    /// The code, in a block of its own. The per-frame chunks cannot hold
    /// it: `beginRenderPass` resets them, and this lives as long as the
    /// pipeline.
    block: Block,
    /// Where the V3D has its first instruction. The shader record ORs its
    /// flag bits into the low bits of a program address, which a block of
    /// the space's leaves clear (`space.alloc` aligns to a page).
    address: u32,
    /// The varyings it reads, which is the vertex function's count: it was
    /// held to that as the pipeline was made.
    varyings: u32,
    /// The head of its uniform stream, by value, because a draw copies it
    /// into the stream it carves and the compiler's own memory is one
    /// block every pipeline is compiled through. Two of its words may be
    /// the TMU's configuration, which only a draw can fill in.
    uniforms: [compile.most_uniforms]compile.Word,
    uniform_count: u32,
    /// The combined image samplers it reads, by unit: where the draw is
    /// to look for the texture and the sampler whose states a unit's two
    /// words are (`compile.Code.samplers`; several since 1.173).
    samplers: [compile.most_samplers]compile.Sampler = undefined,
    sampler_count: u32 = 0,
    /// What the shader record says of the program, which Mesa's back end
    /// decided as it compiled (`cl.Programs`): its threads, whether it
    /// reads W at the pixel's centre, and where it waits on the
    /// scoreboard (since 1.137).
    threads: u8,
    center_w: bool,
    lock_scoreboard_on_first_thrsw: bool,
    /// Whether it writes Z and has early Z off: a program that drops
    /// pixels (since 1.139).
    writes_z: bool,
    disable_ez: bool,
    /// It writes through the TMU, so the job's caches are cleaned after
    /// (`compile.Code.tmu_dirty_rcl`; since 1.168).
    tmu_dirty_rcl: bool = false,
    /// Its varyings that are flat and those without perspective, a bit
    /// each, which every draw of it writes (`compile.Code.flat_shade_flags`,
    /// `frame.DrawState`; since 1.190).
    flat_shade_flags: u32 = 0,
    noperspective_flags: u32 = 0,
    /// The pipeline's vertex shader compiled for the QPU, where it shipped
    /// one that Mesa's back end compiles and the draw can run it: the
    /// vertex function is not called then (since 1.163).
    vertex: ?VertexStage = null,
    /// The spill buffer of its programs, where one spills or keeps an
    /// array in scratch, and the bytes of it each thread has
    /// (pipeline->spill, pipeline_check_spill_size, v3dv_pipeline.c:
    /// 1669-1708; since 1.177).
    spill: ?Block = null,
    spill_size_per_thread: u32 = 0,

    pub fn stream(made: *const Shader) []const compile.Word {
        return made.uniforms[0..made.uniform_count];
    }

    /// What the stream's spill words are written as (`_play.streamOf`).
    pub fn spillWords(made: *const Shader) Spill {
        const block = made.spill orelse return .{};
        return .{ .address = block.address, .size_per_thread = made.spill_size_per_thread };
    }

    pub fn sampled(made: *const Shader) []const compile.Sampler {
        return made.samplers[0..made.sampler_count];
    }
};

/// The address of a pipeline's spill buffer and the bytes of it each
/// thread has, as v3dv writes QUNIFORM_SPILL_OFFSET and
/// QUNIFORM_SPILL_SIZE_PER_THREAD (v3dv_uniforms.c:663-672); none where
/// no program of it spills (since 1.177).
pub const Spill = struct { address: u32 = 0, size_per_thread: u32 = 0 };

/// A vertex shader as v3dv compiles it, twice: the program the renderer
/// runs, and the coordinate program the binner runs, of the position
/// alone (pipeline_compile_vertex_shader, v3dv_pipeline.c:1990-2020).
pub const VertexStage = struct {
    vertex: VertexShader,
    coordinate: VertexShader,
};

/// One of the two, its code in a block of its own as a `Shader`'s is.
pub const VertexShader = struct {
    block: Block,
    address: u32,
    uniforms: [compile.most_uniforms]compile.Word,
    uniform_count: u32,
    threads: u8,
    /// What the shader record and the attribute records say of it.
    program: compile.VertexProgram,
    /// It writes through the TMU, as a spill does (since 1.168).
    tmu_dirty_rcl: bool = false,
    /// The bytes of the pipeline's spill buffer each thread of it needs
    /// (`compile.Code.spill_size`; since 1.177).
    spill_size: u32 = 0,
    /// The texture or storage image of each of its units, by where the
    /// draw binds it, which the draw configures as it does the fragment
    /// program's (`_play.vertexUnits`): each program its own, the
    /// coordinate program sampling only what its position is made of
    /// (since 1.244; a vertex program's unit was given no texture until
    /// then).
    samplers: [compile.most_samplers]compile.Sampler = undefined,
    sampler_count: u32 = 0,

    pub fn stream(made: *const VertexShader) []const compile.Word {
        return made.uniforms[0..made.uniform_count];
    }

    pub fn sampled(made: *const VertexShader) []const compile.Sampler {
        return made.samplers[0..made.sampler_count];
    }
};

/// A compute pipeline's program, where the V3D compiled the SPIR-V shipped
/// beside its function: v3dv's compute variant and what its prog_data says
/// (pipeline_compile_compute, v3dv_pipeline.c:3320; v3d_compute_prog_data,
/// v3d_compiler.h:1069-1076), its code in a block of its own as a
/// `Shader`'s is. Its dispatches run on the compute shader dispatcher
/// (`_play.zig`'s `dispatchHere`; since 1.195).
pub const ComputeShader = struct {
    block: Block,
    address: u32,
    uniforms: [compile.most_uniforms]compile.Word,
    uniform_count: u32,
    threads: u8,
    program: compile.ComputeProgram,
    spill: ?Block = null,
    spill_size_per_thread: u32 = 0,
    /// The storage image of each unit, by where the dispatch binds it
    /// (since 1.218).
    samplers: [compile.most_samplers]compile.Sampler = undefined,
    sampler_count: u32 = 0,

    pub fn stream(made: *const ComputeShader) []const compile.Word {
        return made.uniforms[0..made.uniform_count];
    }

    pub fn sampled(made: *const ComputeShader) []const compile.Sampler {
        return made.samplers[0..made.sampler_count];
    }

    /// What the stream's spill words are written as (`_play.streamOf`).
    pub fn spillWords(made: *const ComputeShader) Spill {
        const block = made.spill orelse return .{};
        return .{ .address = block.address, .size_per_thread = made.spill_size_per_thread };
    }
};

/// The stack a pipeline is made on. The back end's passes hold about
/// 24 KiB of frames at once on the aarch64 build - to_vir's compileSteps
/// alone 10.6 KiB - which with the application's own frames came to the
/// end of the stack FacetBoth ran on as a shell command (at least
/// `dos.CLI_DEFAULT_STACK`, 32 KiB) at 1.181. Mesa compiles on the application's thread
/// (v3dv_CreateGraphicsPipelines, v3dv_pipeline.c:3229), on whatever
/// stack the platform gave it; a task here has the one its creator asked
/// for, so the driver takes its own through exec's NewStackRun, as
/// smbclient does for its logon (since 1.181).
const pipeline_stack_bytes: u32 = 128 * 1024;

fn makePipeline(pipeline: *Pipeline) callconv(.c) facet.Result {
    // NewStackRun's -1, no memory for the stack, is
    // VK_ERROR_OUT_OF_HOST_MEMORY's.
    return @enumFromInt(pipeline.device.sys.NewStackRun(&makePipelineHere, pipeline, pipeline_stack_bytes));
}

fn makePipelineHere(arg: ?*anyopaque) callconv(.c) i32 {
    const pipeline: *Pipeline = @ptrCast(@alignCast(arg.?));
    return @intFromEnum(madePipeline(pipeline));
}

fn madePipeline(pipeline: *Pipeline) facet.Result {
    if (pipeline.compute != null) return computePipeline(pipeline);
    // A pipeline that draws nothing - its rasterizer discarding, or every
    // face culled - is made whole, as v3dv makes every pipeline: its
    // vertex stage may store (`nothingDrawn`, since 1.245). Until then it
    // had no program, and a draw with it ended before one was read. A
    // pipeline of no fragment stage, the one Vulkan allows beside a
    // discarding rasterizer (VUID-VkGraphicsPipelineCreateInfo-pStages-
    // 06894), is made so as well (since 1.134, refused before as item
    // 85's V3D half refuses the others).
    if (pipeline.draws_nothing) return nothingDrawn(pipeline);
    const fixed = pipeline.fixed;
    // Alpha to coverage, in a pipeline of four samples alone, as v3dv
    // keys it (v3dv_pipeline.c:1321-1324): one of one sample draws
    // without it here, a fixed form as well. A compiled program covers by
    // its colour's alpha through the QPU's FTOC (`coverageOf`, since
    // 1.149, docs/facet-vulkan10.md item 61, V6); a fixed form's
    // hand-written program does not, so one of four that asks for it is
    // refused and drawn on the cores, as every pipeline that did was
    // before (since 1.108).
    if (coverageOf(pipeline) and fixed.kind != .none) return .error_feature_not_present;
    // No fixed form: the program's own fragment shader, which this device
    // draws with where the program shipped the SPIR-V beside the function
    // and the back end can make code of it (since 1.76). Where it cannot,
    // the pipeline is refused and the cores draw it, as before. A pipeline
    // of no fragment stage ships none, and draws with the program of no
    // colour, v3dv's noop fragment shader (v3dv_pipeline.c:2616-2645),
    // which with no colour of its own writes the depth alone in a subpass
    // of colour as well (`Hardware.no_color`; since 1.150,
    // docs/facet-vulkan10.md item 85).
    if (fixed.kind == .none) {
        if (!pipeline.fragment_stage) return .success;
        if (pipeline.fragment_words.len == 0) return .error_feature_not_present;
        return compiled(pipeline);
    }
    // The form that drops pixels, texture_cutout, is drawn here since
    // 1.236: its programs are Mesa's back end's of facet's own cut-out
    // shader (`qpu.cutout_fragment`), refused and drawn on the cores
    // until then.
    //
    // Every form that samples through the sampler bound beside its
    // texture is drawn here: it runs the program of the form it is
    // otherwise, with the TMU told the sampler whole as v3dv packs it
    // (`_play.zig`'s `textureUniforms`). The 2D texture, the layer of an
    // array, the cube and the 3D texture since 1.141; the shadow one
    // since 1.142, whose program writes the reference to TMUDREF, where
    // the TMU compares (v3d_tex.c:155-157; `qpu.shadow_code`); and a
    // cube of an array since 1.234, whose program writes which cube to
    // TMUI (`qpu.cube_array_fragment`). A cube is read over its seams with
    // the sampler's wraps saying nothing of it, as Vulkan has it (the
    // spec's "Wrapping Operation") and as the cores read it since 1.60
    // (`texture.sampleCubeBy`); v3dv packs the wraps as they are whatever
    // the view (v3dvx_device.c:255-257), and so does this.
    if (pipeline.varyings != fixed.varyings()) return .error_feature_not_present;
    return .success;
}

/// Whether the pipeline's program covers by its colour's alpha: alpha to
/// coverage, at four samples (`makePipeline`).
/// A pipeline that draws nothing, made whole as v3dv makes every pipeline
/// (since 1.245). Its fragment program is the program of no colour,
/// copied into a block of its own as v3dv adds a no-op fragment shader to
/// a pipeline of none (v3dv_pipeline.c:2616-2645), and its vertex stage
/// is compiled for the QPU where it can be, reading no varying. A draw
/// with it bins with neither face (`_play.draw`), so that the binner's
/// coordinate program runs, and stores where the vertex shader stores,
/// and nothing is rasterised: v3dv builds such a pipeline as if it
/// rasterised and switches both faces off in CFG_BITS
/// (v3dv_pipeline.c:3118-3123, v3dvx_cmd_buffer.c:2127-2141). The
/// pipeline's own fragment program, where it has one, is not compiled:
/// it never runs, and one the back end refused would refuse a pipeline
/// whose draws draw nothing, which was made until now.
fn nothingDrawn(pipeline: *Pipeline) facet.Result {
    const device = pipeline.device;
    const base = device.base;
    const sys = device.sys;
    const work = _objects.create(sys, compile.Work) orelse return .error_out_of_host_memory;
    defer _objects.destroy(sys, work);
    const kept = _objects.create(sys, Shader) orelse return .error_out_of_host_memory;
    const hardware = holdAgain(base);
    const code = qpu.no_color_fragment.code;
    sys.ObtainSemaphore(&base.v3d_lock);
    const block = hardware.space.alloc(@intCast(code.len * 8));
    if (block) |each| {
        const into: [*]u64 = @ptrCast(@alignCast(each.cpu));
        @memcpy(into[0..code.len], code);
        hardware.space.toGpu(&each);
        hardware.stale = true;
    }
    sys.ReleaseSemaphore(&base.v3d_lock);
    const made = block orelse {
        letGo(base, hardware);
        _objects.destroy(sys, kept);
        return .error_out_of_device_memory;
    };
    kept.* = noColorShader(made, made.address);
    kept.vertex = @as(VertexStage, undefined);
    if (!vertexStage(pipeline, work, hardware, .{}, &kept.vertex.?)) kept.vertex = null;
    if (!checkSpillSize(base, hardware, kept, 0)) {
        freeShader(base, hardware, kept);
        letGo(base, hardware);
        _objects.destroy(sys, kept);
        return .error_out_of_device_memory;
    }
    pipeline.driver = kept;
    return .success;
}

fn coverageOf(pipeline: *const Pipeline) bool {
    return pipeline.alpha_to_coverage and pipeline.samples > 1;
}

/// The pipeline's own fragment shader compiled and put where the V3D
/// reads it. The compiler's working memory is a block of its own and some
/// kilobytes wide, so it is taken for the call and given back: a pipeline
/// is made once and drawn with many times.
///
/// The compiler is the one ported from Mesa (compile.compileThroughMesa,
/// driver/v3d/compiler/), since 1.137: the plan's (compile.compile) is
/// what V3DTest's GENERATED still draws with, and reads the same words.
/// Its lists and graphs are in an arena of the calling task's for the one
/// compile. What it refuses the cores draw, as before.
fn compiled(pipeline: *Pipeline) facet.Result {
    const device = pipeline.device;
    const base = device.base;
    const sys = device.sys;
    const work = _objects.create(sys, compile.Work) orelse return .error_out_of_host_memory;
    defer _objects.destroy(sys, work);
    // Keyed as v3dv keys it: alpha to coverage, and a render target for
    // each colour attachment of the subpass by its location, an unused
    // one left out (cbufs, v3dv_pipeline.c:2137-2142; since 1.233, render
    // target 0 alone since 1.150), each written a float at a time where it
    // is of 32-bit floats (f32_color_rb, v3dv_pipeline.c:1240-1243; since
    // 1.228) and a word at a time where it is of whole numbers
    // (:1253-1256; since 1.229). And the render target each input
    // attachment is, where the subpass draws into it as well, which the
    // program reads out of the tile buffer (tlb_input_attachment_location,
    // v3dv_pipeline.c:2125-2135; since 1.237), a sample at a time where
    // the pipeline draws four (msaa, :2115; since 1.238).
    const colors = v3d.target.colorKey(&pipeline.color_formats);
    const key = compile.Key{ .sample_alpha_to_coverage = coverageOf(pipeline), .cbufs = if (pipeline.colorless) 0 else colors.cbufs, .f32_color_rb = colors.f32_color_rb, .tile_inputs = pipeline.tile_inputs, .msaa = pipeline.samples > 1 };
    const code = compile.compileThroughMesa(work, pipeline.fragment_words, v3d.heap.of(sys), key) catch |err| return switch (err) {
        error.OutOfMemory => .error_out_of_host_memory,
        else => .error_feature_not_present,
    };
    // The vertex function writes the varyings the fragment program reads.
    // CreateGraphicsPipelines already holds the two entries to the one
    // count, so this is the words disagreeing with the entry that shipped
    // them rather than a pipeline that was put together wrongly. The
    // layer a subpassLoad reads is one more, which the vertex program
    // writes and no entry counts (`compile.Code.reads_layer`; since
    // 1.215).
    if (code.varyings - @intFromBool(code.reads_layer) != pipeline.varyings) return .error_feature_not_present;
    // A program that writes memory in a subpass drawn a part for each
    // colour attachment would write once for each part: its stores again,
    // its atomics counted again (docs/facet-vulkan10.md item 87), and the
    // pipeline is refused (since 1.170). Since 1.233 the V3D draws a
    // subpass of several once, its program writing every render target,
    // as v3dv does (item 55), and none of its pipelines is replayed: a
    // subpass that reads two of its own attachments, the one drawn in
    // parts on the cores, it draws together, each read out of its render
    // target (`can.every_tile_input`, since 1.237).
    if (code.tmu_dirty_rcl and pipeline.replayed) return .error_feature_not_present;
    // The floats of each location the fragment program reads, which the
    // vertex program is keyed by (used_outputs, from the fragment
    // program's input_slots: pipeline_populate_v3d_vs_key,
    // v3dv_pipeline.c:1461-1473), before `work` is compiled through
    // again.
    var reads = compile.VertexKey{ .layer = code.reads_layer };
    for (work.inputs[0..work.input_count]) |each| reads.reads[each.location] = @intCast(each.kind.parts());
    const kept = _objects.create(sys, Shader) orelse return .error_out_of_host_memory;
    const hardware = holdAgain(base);
    sys.ObtainSemaphore(&base.v3d_lock);
    const block = hardware.space.alloc(@intCast(code.words.len * 8));
    if (block) |each| {
        const into: [*]u64 = @ptrCast(@alignCast(each.cpu));
        @memcpy(into[0..code.words.len], code.words);
        hardware.space.toGpu(&each);
        hardware.stale = true;
    }
    sys.ReleaseSemaphore(&base.v3d_lock);
    const made = block orelse {
        letGo(base, hardware);
        _objects.destroy(sys, kept);
        return .error_out_of_device_memory;
    };
    kept.* = .{
        .block = made,
        .address = made.address,
        .varyings = code.varyings,
        .uniforms = undefined,
        .uniform_count = code.uniform_count,
        .samplers = code.samplers,
        .sampler_count = code.sampler_count,
        .threads = code.threads,
        .center_w = code.center_w,
        .lock_scoreboard_on_first_thrsw = code.lock_scoreboard_on_first_thrsw,
        .writes_z = code.writes_z,
        .disable_ez = code.disable_ez,
        .tmu_dirty_rcl = code.tmu_dirty_rcl,
        .flat_shade_flags = code.flat_shade_flags,
        .noperspective_flags = code.noperspective_flags,
    };
    // The stream out of `work` before it is compiled through again
    // (`compile.Code.uniforms`; since 1.191).
    @memcpy(kept.uniforms[0..code.uniform_count], code.uniforms);
    kept.vertex = @as(VertexStage, undefined);
    if (!vertexStage(pipeline, work, hardware, reads, &kept.vertex.?)) kept.vertex = null;
    // A vertex function run on the CPU lays down the entry's varyings
    // alone (`_play.zig`'s `writeRecord`), not the layer before them: the
    // cores draw such a pipeline (since 1.215).
    if (code.reads_layer and kept.vertex == null) {
        freeShader(base, hardware, kept);
        letGo(base, hardware);
        _objects.destroy(sys, kept);
        return .error_feature_not_present;
    }
    if (!checkSpillSize(base, hardware, kept, code.spill_size)) {
        freeShader(base, hardware, kept);
        letGo(base, hardware);
        _objects.destroy(sys, kept);
        return .error_out_of_device_memory;
    }
    pipeline.driver = kept;
    return .success;
}

/// pipeline_check_spill_size (v3dv_pipeline.c:1669-1708): a spill buffer
/// for the most any of the pipeline's programs needs, the fragment
/// program's `fragment` bytes or a vertex program's. The thread index a
/// program reads to find its share is (core << 6) | (qpu << 2) | thread,
/// so even at fewer threads there are four shares for each QPU. False
/// where there is no memory for it (since 1.177).
fn checkSpillSize(base: *FacetBase, hardware: *Hardware, kept: *Shader, fragment: u32) bool {
    var most = fragment;
    if (kept.vertex) |stage| most = @max(most, @max(stage.vertex.spill_size, stage.coordinate.spill_size));
    if (most == 0) return true;
    const total = std.math.mul(u32, 4 * hardware.qpus, most) catch return false;
    const sys = base.sys_base;
    sys.ObtainSemaphore(&base.v3d_lock);
    defer sys.ReleaseSemaphore(&base.v3d_lock);
    kept.spill = hardware.space.alloc(total) orelse return false;
    kept.spill_size_per_thread = most;
    hardware.stale = true;
    return true;
}

/// The blocks of `kept`'s programs and of its spill buffer given back.
fn freeShader(base: *FacetBase, hardware: *Hardware, kept: *Shader) void {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&base.v3d_lock);
    defer sys.ReleaseSemaphore(&base.v3d_lock);
    hardware.space.free(&kept.block);
    if (kept.vertex) |*stage| {
        hardware.space.free(&stage.vertex.block);
        hardware.space.free(&stage.coordinate.block);
    }
    if (kept.spill) |*block| hardware.space.free(block);
    hardware.stale = true;
}

/// The pipeline's vertex shader compiled for the QPU and put where the V3D
/// reads it, both programs, or null where the vertex function is to run
/// on the CPU as before: the pipeline shipped no words for it, or it
/// tessellates, or it draws lines or points, which are made triangles of
/// on the CPU (`_vertices.widens`), or the back end refuses the words, or
/// the program reads an attribute the pipeline does not describe, or
/// there is no memory for it. None of that refuses the pipeline: its
/// vertex function is the vertex shader too (since 1.163).
/// Into `stage`, the shader's own, and not by value: each of the two holds
/// its stream of `compile.most_uniforms` words (since 1.191). False where
/// the vertex function is to run instead.
fn vertexStage(pipeline: *const Pipeline, work: *compile.Work, hardware: *Hardware, reads: compile.VertexKey, stage: *VertexStage) bool {
    if (pipeline.vertex_words.len == 0 or pipeline.tessellated != null or _vertices.widens(pipeline)) return false;
    const sys = pipeline.device.sys;
    const base = pipeline.device.base;
    const made = [2]*VertexShader{ &stage.vertex, &stage.coordinate };
    for (0..2) |k| {
        var key = reads;
        key.coordinate = k == 1;
        // The vertex program's VPM values, which the coordinate program
        // reads rows for (`compile.VertexKey.system_values`; since 1.192).
        if (k == 1) key.system_values = made[0].program.system_values;
        const code = compile.compileVertexThroughMesa(work, pipeline.vertex_words, v3d.heap.of(sys), key) catch null;
        const usable = if (code) |each| readsDescribed(pipeline, &each.vertex) else false;
        const block: ?Block = if (usable) block: {
            const words = code.?.words;
            sys.ObtainSemaphore(&base.v3d_lock);
            defer sys.ReleaseSemaphore(&base.v3d_lock);
            const each = hardware.space.alloc(@intCast(words.len * 8)) orelse break :block null;
            const into: [*]u64 = @ptrCast(@alignCast(each.cpu));
            @memcpy(into[0..words.len], words);
            hardware.space.toGpu(&each);
            hardware.stale = true;
            break :block each;
        } else null;
        const kept = block orelse {
            if (k == 1) freeVertexShader(base, hardware, made[0]);
            return false;
        };
        made[k].* = .{
            .block = kept,
            .address = kept.address,
            .uniforms = undefined,
            .uniform_count = code.?.uniform_count,
            .threads = code.?.threads,
            .program = code.?.vertex,
            .tmu_dirty_rcl = code.?.tmu_dirty_rcl,
            .spill_size = code.?.spill_size,
            .samplers = code.?.samplers,
            .sampler_count = code.?.sampler_count,
        };
        @memcpy(made[k].uniforms[0..code.?.uniform_count], code.?.uniforms);
    }
    return true;
}

/// A compute pipeline's program, where it shipped SPIR-V beside its
/// function and the back end makes code of it: compiled as v3dv compiles
/// a compute pipeline's shader (pipeline_compile_compute,
/// v3dv_pipeline.c:3320) and put where the V3D reads it, with a spill
/// buffer where it spills (pipeline_check_spill_size, :1669-1708). Where
/// it shipped none, or the back end refuses the words - a workgroup of
/// more than 256 invocations, a texture it samples -
/// the pipeline is made all the same, and its function runs on the cores
/// as every compute function did before (since 1.195). Out of memory is
/// said.
fn computePipeline(pipeline: *Pipeline) facet.Result {
    if (pipeline.compute_words.len == 0) return .success;
    const device = pipeline.device;
    const base = device.base;
    const sys = device.sys;
    const work = _objects.create(sys, compile.Work) orelse return .error_out_of_host_memory;
    defer _objects.destroy(sys, work);
    const code = compile.compileComputeThroughMesa(work, pipeline.compute_words, v3d.heap.of(sys)) catch |err| return switch (err) {
        error.OutOfMemory => .error_out_of_host_memory,
        else => .success,
    };
    // A dispatch points the TMU at its storage images (`_play.zig`'s
    // `storageBy`; since 1.218); a texture it samples is not yet one it
    // configures.
    for (code.sampled()) |each| if (!each.storage) return .success;
    // The library holds a group to what the entry declared; the words
    // say it again, and a program of another size would run other groups.
    const size = code.compute.local_size;
    if (size[0] != pipeline.local[0] or size[1] != pipeline.local[1] or size[2] != pipeline.local[2]) return .success;
    const made = _objects.create(sys, ComputeShader) orelse return .error_out_of_host_memory;
    const hardware = holdAgain(base);
    sys.ObtainSemaphore(&base.v3d_lock);
    const block = hardware.space.alloc(@intCast(code.words.len * 8));
    if (block) |each| {
        const into: [*]u64 = @ptrCast(@alignCast(each.cpu));
        @memcpy(into[0..code.words.len], code.words);
        hardware.space.toGpu(&each);
        hardware.stale = true;
    }
    // The thread index a program reads to find its share is
    // (core << 6) | (qpu << 2) | thread, so four shares for each QPU
    // (`checkSpillSize`).
    var spill: ?Block = null;
    if (block != null and code.spill_size != 0) {
        if (std.math.mul(u32, 4 * hardware.qpus, code.spill_size)) |total| {
            spill = hardware.space.alloc(total);
            if (spill != null) hardware.stale = true;
        } else |_| {}
    }
    sys.ReleaseSemaphore(&base.v3d_lock);
    const kept = block orelse {
        letGo(base, hardware);
        _objects.destroy(sys, made);
        return .error_out_of_device_memory;
    };
    made.* = .{
        .block = kept,
        .address = kept.address,
        .uniforms = undefined,
        .uniform_count = code.uniform_count,
        .threads = code.threads,
        .program = code.compute,
        .spill = spill,
        .spill_size_per_thread = code.spill_size,
        .samplers = code.samplers,
        .sampler_count = code.sampler_count,
    };
    @memcpy(made.uniforms[0..code.uniform_count], code.uniforms);
    if (code.spill_size != 0 and spill == null) {
        freeComputeShader(base, hardware, made);
        letGo(base, hardware);
        _objects.destroy(sys, made);
        return .error_out_of_device_memory;
    }
    pipeline.driver = made;
    return .success;
}

fn freeComputeShader(base: *FacetBase, hardware: *Hardware, made: *ComputeShader) void {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&base.v3d_lock);
    defer sys.ReleaseSemaphore(&base.v3d_lock);
    hardware.space.free(&made.block);
    if (made.spill) |*block| hardware.space.free(block);
    hardware.stale = true;
}

/// Whether every attribute the program reads is at a location the
/// pipeline describes, which `_vertices.readInputs` fills.
fn readsDescribed(pipeline: *const Pipeline, program: *const compile.VertexProgram) bool {
    for (program.attribute_location[0..program.attribute_count], program.vattr_sizes[0..program.attribute_count]) |location, size| {
        if (size != 0 and location >= pipeline.locations) return false;
    }
    return true;
}

fn freeVertexShader(base: *FacetBase, hardware: *Hardware, made: *VertexShader) void {
    const sys = base.sys_base;
    sys.ObtainSemaphore(&base.v3d_lock);
    defer sys.ReleaseSemaphore(&base.v3d_lock);
    hardware.space.free(&made.block);
    hardware.stale = true;
}

fn unmakePipeline(pipeline: *Pipeline) callconv(.c) void {
    const base = pipeline.device.base;
    const sys = pipeline.device.sys;
    if (pipeline.compute != null) {
        const made: *ComputeShader = @ptrCast(@alignCast(pipeline.driver orelse return));
        const hardware: *Hardware = @ptrCast(@alignCast(base.v3d.?));
        freeComputeShader(base, hardware, made);
        pipeline.driver = null;
        _objects.destroy(sys, made);
        letGo(base, hardware);
        return;
    }
    const kept: *Shader = @ptrCast(@alignCast(pipeline.driver orelse return));
    const hardware: *Hardware = @ptrCast(@alignCast(base.v3d.?));
    freeShader(base, hardware, kept);
    pipeline.driver = null;
    _objects.destroy(sys, kept);
    letGo(base, hardware);
}

/// The queue's task blocks in the frame's jobs, on what the V3D's interrupts
/// signal, so the buffer's work is done by the time this signals.
fn execute(queue: *Queue, buffer: *CommandBuffer, done: *exec.Waitable) callconv(.c) void {
    _play.play(queue, buffer);
    if (_play.broken(queue)) queue.device.lose();
    queue.device.sys.SignalWaitable(done);
}

/// A layer's memory, or a 3D image's whole: its levels each its slices one
/// after another, the step from a slice to the next level 0's (since
/// 1.141, `tiling.layoutOf`).
fn textureMemory(format: facet.Format, width: u32, height: u32, depth: u32, levels: u32, samples: u32) callconv(.c) _driver.TextureMemory {
    const layout = _play.layoutOf(format, width, height, depth, levels, samples > 1);
    return .{ .bytes = layout.bytes, .alignment = tiling.alignment, .layer_bytes = if (depth > 1) layout.levels[0].slice_bytes else 0 };
}

/// Where a texel of a layer of a texture is, or of a 3D texture's slice,
/// in bytes from its memory. Of one sample's plane of an image of four,
/// that sample's texel in the pixel's quad (`tiling.sampleTexel`, since
/// 1.146).
fn textureOffset(image: *const _image.Image, level: u32, layer: u32, x: u32, y: u32) callconv(.c) usize {
    const layout = _play.imageLayout(image);
    const at: [2]u32 = if (image.quads) tiling.sampleTexel(x, y, image.sample) else .{ x, y };
    return _play.layerAt(image, &layout, level, layer) + tiling.texelOffset(&layout, level, at[0], at[1]);
}

/// A level of a layer of a texture, or of a 3D texture's slice: all of
/// its texels, the padding of its tiles with them.
fn textureLevel(image: *const _image.Image, level: u32, layer: u32) callconv(.c) _driver.Span {
    const layout = _play.imageLayout(image);
    return .{ .at = _play.layerAt(image, &layout, level, layer) + layout.levels[level].offset, .bytes = layout.levels[level].slice_bytes };
}
