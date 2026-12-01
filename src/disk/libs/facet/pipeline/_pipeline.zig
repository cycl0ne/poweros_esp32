// SPDX-License-Identifier: MIT
//! A pipeline layout, and a graphics pipeline: its functions and its
//! state, settled as it is made.
//!
//! What facet.library's pipelines draw:
//! - points, lines and triangles - lists, strips and fans - the triangles
//!   filled or as their edges or corners, one sample a pixel or four where
//!   the device draws them;
//! - patches tessellated on the cores, into triangles or lines;
//! - the vertex function's inputs read from up to sixteen vertex buffers,
//!   an attribute a location, of floats or of bytes 0 to 1;
//! - culled by their facing, front or back or both;
//! - a depth test of any compare, the depth written or not, the triangles'
//!   depth moved by a bias as asked, and a stencil test of any compare and
//!   operations, a face's own;
//! - the colour written, the channels asked for, replacing what is there or
//!   mixed with it by any blend factors and operation, each colour
//!   attachment its own way, and no logic op;
//! - one viewport and one scissor, given here or set by commands.
//!
//! Anything else is refused as the pipeline is made, rather than drawn
//! otherwise than asked: `error_validation_failed` where Vulkan does not
//! allow it on the device, `error_feature_not_present` where it does
//! (since 1.133; CreateGraphicsPipelines' RESULT says which).

const std = @import("std");
const sdk = @import("sdk");
const facet = sdk.facet;
const shader = facet.shader;
const Device = @import("../device/_device.zig").Device;
const _instance = @import("../instance/_instance.zig");
const _render = @import("../render/_render.zig");

pub const PipelineLayout = struct {
    device: *Device,
    set_count: u32,
    push_size: u32,
};

/// A pipeline cache (since 1.130), which holds no pipeline, as lavapipe's
/// holds none (lvp_pipeline_cache.c): what it hands out is Vulkan's header
/// alone.
pub const Cache = struct {
    device: *Device,
};

/// Where a vertex buffer binding's data goes.
pub const Binding = struct {
    stride: u32 = 0,
    per_instance: bool = false,
};

/// Where a location's input is read from.
pub const Attribute = struct {
    location: u32,
    binding: u32,
    format: facet.Format,
    offset: u32,
};

/// Which triangles are not drawn.
pub const Cull = enum { none, back, front };

/// What a pixel drawn does to what is there. Off, it replaces it, the
/// channels of `mask` only.
pub const Mixing = struct {
    enabled: bool = false,
    src_color: facet.BlendFactor = .one,
    dst_color: facet.BlendFactor = .zero,
    color_op: facet.BlendOp = .add,
    src_alpha: facet.BlendFactor = .one,
    dst_alpha: facet.BlendFactor = .zero,
    alpha_op: facet.BlendOp = .add,
    mask: u32 = facet.COLOR_COMPONENT_ALL,
    /// Null where a command sets them (CmdSetBlendConstants).
    constants: ?[4]f32 = .{ 0, 0, 0, 0 },

    /// The same over a target that has no alpha: what is there reads as
    /// wholly opaque.
    pub fn overOpaque(mixing: Mixing) Mixing {
        var made = mixing;
        made.src_color = opaqueFactor(mixing.src_color);
        made.dst_color = opaqueFactor(mixing.dst_color);
        made.src_alpha = opaqueFactor(mixing.src_alpha);
        made.dst_alpha = opaqueFactor(mixing.dst_alpha);
        return made;
    }

    fn opaqueFactor(factor: facet.BlendFactor) facet.BlendFactor {
        return switch (factor) {
            .dst_alpha => .one,
            .one_minus_dst_alpha, .src_alpha_saturate => .zero,
            else => factor,
        };
    }
};

/// What a triangle adds to its depth before it is tested and written, in
/// the depth attachment's own terms: `constant` smallest differences, and
/// `slope` of its steepest slope, held inside `clamp` of the depth range
/// where that is not 0 (a positive one the most, a negative one the least).
pub const Bias = struct {
    constant: f32 = 0,
    clamp: f32 = 0,
    slope: f32 = 0,
};

/// A face's stencil test.
pub const StencilFace = struct {
    fail: facet.StencilOp = .keep,
    pass: facet.StencilOp = .keep,
    depth_fail: facet.StencilOp = .keep,
    compare: facet.CompareOp = .never,
    compare_mask: u8 = 0,
    write_mask: u8 = 0,
    reference: u8 = 0,
};

/// What a pipeline does between the vertex function and the rasterizer.
pub const Tessellated = struct {
    control: shader.ControlFn,
    evaluation: shader.EvaluationFn,
    way: shader.Tessellation,
    /// The vertices of a patch.
    points: u32,
    /// What the vertex function writes past the position.
    vertex_varyings: u32,
    /// The floats the control function writes for the whole patch, which
    /// the evaluation function reads back (`shader.Patch.ownValues`,
    /// since 1.50); 0 where its entry declared none.
    own: u32 = 0,
};

pub const Pipeline = struct {
    device: *Device,
    /// What its driver made of it (make_pipeline).
    driver: ?*anyopaque = null,
    /// A compute pipeline: nothing else here but `device`, `driver`,
    /// `local`, `shared` and `compute_words` is set. A driver that
    /// compiles makes a program of the words in `make_pipeline`, and one
    /// that does not, or finds none, leaves `driver` null and the function
    /// runs on the cores (since 1.195; before it no driver made anything
    /// of one).
    compute: ?shader.ComputeFn = null,
    tessellated: ?Tessellated = null,
    vertex: shader.VertexFn,
    fragment: shader.FragmentFn,
    /// The fragment function's fixed form, if it has one.
    fixed: shader.Fixed,
    /// Its fragment shader as a device with a processor of its own wants
    /// it: the SPIR-V the program shipped beside the function (a
    /// `shader.Module`), or nothing where it shipped none. A driver that
    /// compiles reads it in `make_pipeline` and refuses what it cannot
    /// make code of (`error_feature_not_present`); one that does not, and
    /// one that finds nothing here, calls `fragment` as it always has.
    /// The words are the program's own memory and live as long as it
    /// keeps them there (since 1.75).
    fragment_words: []const u32 = &.{},
    /// Its vertex shader's SPIR-V, the same way: what a device with a
    /// processor of its own may run there instead of calling `vertex`,
    /// and calls `vertex` where it does not (since 1.163).
    vertex_words: []const u32 = &.{},
    /// The specialization constants each stage is made with, where its
    /// `specialization_info` names any; null where it names none. The
    /// program's memory, read in `make_pipeline` alone and null after it:
    /// a driver compiles the stage's SPIR-V with them or refuses the
    /// pipeline (`error_feature_not_present`), and one that would run the
    /// stage's function instead refuses it, as the function knows nothing
    /// of them (since 1.274).
    fragment_specialization: ?*const facet.SpecializationInfo = null,
    vertex_specialization: ?*const facet.SpecializationInfo = null,
    /// Whether the fragment shader may drop a pixel, which makes the depth
    /// wait for it: its fixed form says so, or the SPIR-V shipped beside
    /// it holds an `OpKill`, as llvmpipe goes by the shader's
    /// `info.fs.uses_discard` (since 1.139). A function shipped with no
    /// words and no form that drops is taken at its word that it does not.
    discards: bool = false,
    /// Whether the SPIR-V shipped beside the fragment function writes
    /// FragDepth, which the function then writes into
    /// `shader.Fragments.depths`, and the depth is tested at that once it
    /// has run: llvmpipe's LATE_DEPTH_TEST | LATE_DEPTH_WRITE for a shader
    /// whose outputs_written has FRAG_RESULT_DEPTH (lp_state_fs.c:767-791).
    /// Since 1.281.
    writes_depth: bool = false,
    /// Whether those words declare EarlyFragmentTests: the tests made
    /// before the function, and the depth written there, whatever it drops
    /// or writes (lp_state_fs.c:767-768; since 1.281).
    early_tests: bool = false,
    /// Whether those words write SampleMask, which the function then
    /// writes into `shader.Fragments.sample_masks`: the samples it clears
    /// dropped after it, its depth waiting for it as for a discard
    /// (lp_state_fs.c:772-776; since 1.282).
    writes_sample_mask: bool = false,
    varyings: u32,
    /// The locations the vertex function's inputs take: the highest an
    /// attribute reads into, and one.
    locations: u32,
    bindings: [_instance.max_vertex_input_bindings]Binding,
    attributes: [_instance.max_vertex_input_attributes]Attribute,
    attribute_count: u32,
    topology: facet.PrimitiveTopology,
    /// What comes to be drawn: `topology`, or what patches are made into.
    drawn_topology: facet.PrimitiveTopology,
    /// Triangles drawn filled, or as their edges or their corners.
    polygon_mode: facet.PolygonMode,
    /// In pixels; null where a command sets it (CmdSetLineWidth).
    line_width: ?f32,
    /// An index of all ones ends a strip or a fan, and the next starts.
    restart: bool,
    /// Its draws draw nothing: the rasterizer is switched off, or every
    /// triangle is culled - a polygon's face, which a line or a point has
    /// none of (since 1.92). Both of those discard the primitive *before*
    /// rasterisation, so a draw of this pipeline still owes the counters
    /// of input assembly and the vertex stage - which is what separates it
    /// from `sample_mask` below. See driver/cpu/_draw.zig.
    draws_nothing: bool,
    /// Of those, the ones whose every face is culled
    /// (`CULL_MODE_FRONT_AND_BACK`) and whose rasterizer is on: their
    /// primitives reach clipping, are counted going in, and stop at setup.
    /// That is llvmpipe's `triangle_noop`, which `lp_setup_choose_triangle`
    /// picks for that cull after gallium's draw module has counted the
    /// primitives into its clip stage. (Since 1.92.)
    culls_everything: bool,
    /// `PipelineMultisampleStateCreateInfo.sample_mask`'s first word, or
    /// all ones where the program passed none - which Vulkan says to read
    /// as every sample covered. With one sample a pixel only bit 0 is
    /// read: Vulkan reads ceil(rasterization_samples / 32) words and
    /// ignores the bits above the sample count. Clearing it covers no
    /// sample, so nothing is shaded - but the mask is applied *after*
    /// rasterisation, so such a draw owes the clipping counters as well,
    /// and this is therefore not `draws_nothing`. (Since 1.89.)
    sample_mask: u32,
    /// `PipelineMultisampleStateCreateInfo.rasterization_samples`, which
    /// Vulkan has be its subpass's count: 1, or 4 on a device that draws
    /// them (since 1.100).
    samples: u32 = 1,
    /// `alpha_to_coverage_enable`: colour 0's alpha cuts the samples a
    /// pixel covers, which every implementation of Vulkan 1.0 does - it
    /// has no feature to ask for. The cores dither it as lavapipe does
    /// (driver/cpu/raster/batched.zig). The V3D takes it at four samples
    /// through a compiled program's FTOC since 1.149, and draws a pipeline
    /// of one without it, as v3dv does; a fixed form of four that asks
    /// for it it refuses (docs/facet-vulkan10.md item 61, V6). (Since
    /// 1.108.)
    alpha_to_coverage: bool = false,
    /// `alpha_to_one_enable`: each colour the fragment stage writes has
    /// an alpha of one, after `alpha_to_coverage` has read its own. The
    /// cores store it into the function's colours, as llvmpipe does
    /// (lp_state_fs.c:1216-1230); the V3D's compiled program writes the
    /// constant into the TLB, as v3dv's does (nir_to_vir.c:2004-2005),
    /// and a fixed form of it, which has no key, it refuses, as it
    /// refuses one of four samples that covers by alpha. Never where
    /// there is no fragment stage. (Since 1.265.)
    alpha_to_one: bool = false,
    /// Its subpass draws no colour: the one part of a subpass of no colour
    /// attachment, or of none but unused ones. A driver that compiles
    /// keys its program on it, as v3dv keys cbufs on the subpass's colour
    /// formats (v3dv_pipeline.c:2137-2142); the V3D's draws in such a
    /// subpass with no colour (since 1.150, docs/facet-vulkan10.md item
    /// 43).
    colorless: bool = false,
    /// The format of each colour attachment of its subpass by its
    /// location, undefined for an unused one and past the last: what a
    /// driver that compiles keys its colour writes on, as v3dv keys cbufs
    /// and f32_color_rb on the subpass's colour formats
    /// (v3dv_pipeline.c:2137-2146, 1240-1257). Since 1.233; until then
    /// `part_formats`, the format each part of the subpass drew first
    /// (since 1.228).
    color_formats: [_render.most_colors]facet.Format = @splat(.undefined),
    /// Its subpass's `tile_inputs`: the colour location each input
    /// attachment is, by its index, where the subpass draws into it as
    /// well, which v3dv keys a pipeline on (v3dv_pipeline.c:2125-2135;
    /// since 1.237).
    tile_inputs: [_render.most_tile_inputs]u8 = @splat(_render.no_tile_input),
    /// Its subpass is drawn in more than one part, a part for each colour
    /// attachment, its commands played again from its begin for each
    /// (docs/facet-vulkan10.md items 80 and 87). A driver whose program
    /// writes memory refuses it: each part would write again, and an
    /// atomic count twice what the subpass did (since 1.170).
    replayed: bool = false,
    /// The stages name a fragment one. Where they do not, `fragment` is
    /// the function of no instructions (since 1.115), and a driver that
    /// compiles draws with a program of no colour of its own, as v3dv
    /// draws with its noop fragment shader (v3dv_pipeline.c:2616-2645;
    /// the V3D since 1.150, docs/facet-vulkan10.md item 85).
    fragment_stage: bool = true,
    cull: Cull,
    front: facet.FrontFace,
    depth_test: ?facet.CompareOp,
    depth_write: bool,
    /// Whether its triangles move their depth before it is tested and
    /// written (`depth_bias_enable`), and by how much: null where a
    /// command says (CmdSetDepthBias).
    biased: bool,
    bias: ?Bias,
    /// Whether what lies past the near plane is drawn all the same, its
    /// depth held inside the viewport's range a pixel at a time
    /// (`depth_clamp_enable`, `Capabilities.depth_clamp`).
    clamped: bool = false,
    /// Whether a pixel is drawn only where the depth already there lies
    /// between two bounds (`depth_bounds_test_enable`), and which: null
    /// where a command says (CmdSetDepthBounds).
    bounded: bool = false,
    bounds: ?[2]f32 = .{ 0, 1 },
    /// The front's and the back's test, or null for none.
    stencil: ?[2]StencilFace,
    /// What of them commands set (CmdSetStencilCompareMask and the like).
    dynamic_stencil_compare: bool,
    dynamic_stencil_write: bool,
    dynamic_stencil_reference: bool,
    /// PIPELINE_CREATE_DEPTH_PREPASS.
    prepass: bool,
    /// What each colour attachment of the subpass is mixed with what is
    /// there by: one for each, `mixingAt` giving the one being drawn
    /// (`Capabilities.independent_blend`, since 1.33). All hold
    /// the default where the create info gave no attachment state.
    mixings: [_render.most_colors]Mixing,
    /// The colours the fragment function writes in the one call, at
    /// locations 0 upwards (`shader.fragmentOutputs`, since 1.51): 1 for
    /// a function that writes the one colour, and for a pipeline of no
    /// fragment stage. Whatever the subpass has since 1.230; until then
    /// its colour attachment count where they went together, with facet's
    /// own SUBPASS_DESCRIPTION_OUTPUTS_TOGETHER.
    outputs: u32 = 1,
    /// What the fragment function writes for each of them
    /// (`shader.Written`, since 1.226): 0xAARRGGBB, or four words a pixel.
    written: facet.shader.Written = .colors,
    /// The viewport and the scissor, or null where commands set them.
    viewport: ?facet.Viewport,
    scissor: ?facet.Rect2D,
    /// A compute pipeline's workgroup, as its entry declared it: the
    /// invocations a group holds and the bytes they share
    /// (`shader.computeGroup`). At the end, where it is out of the way of
    /// what a draw reads.
    local: [3]u32 = .{ 1, 1, 1 },
    shared: u32 = 0,
    /// Its compute shader's SPIR-V, shipped beside the function, as
    /// `fragment_words` is (since 1.195).
    compute_words: []const u32 = &.{},
    /// Its specialization constants, as `fragment_specialization` (since
    /// 1.274).
    compute_specialization: ?*const facet.SpecializationInfo = null,
};

/// `asked` where it names a specialization constant; null where it is
/// null or names none, which specializes nothing, as
/// vk_spec_info_to_nir_spirv makes nothing of it (vk_util.c:89-90).
/// `error_validation_failed` where it breaks Vulkan's valid usage: an
/// entry that starts at `data_size` or past it, or ends past it
/// (VUID-VkSpecializationInfo-offset-00773, -pMapEntries-00774), which
/// vk_spec_info_to_nir_spirv asserts against (vk_util.c:101-102); two
/// entries of one constant (VUID-VkSpecializationInfo-constantID-04911);
/// or entries or data missing where it counts them
/// (VUID-VkSpecializationInfo-pMapEntries-parameter, -pData-parameter).
/// Since 1.274.
pub fn specializationOf(asked: ?*const facet.SpecializationInfo) error{Invalid}!?*const facet.SpecializationInfo {
    const info = asked orelse return null;
    if (info.map_entry_count == 0) return null;
    const entries = info.map_entries orelse return error.Invalid;
    if (info.data_size != 0 and info.data == null) return error.Invalid;
    for (entries[0..info.map_entry_count], 0..) |entry, k| {
        if (entry.offset >= info.data_size or entry.size > info.data_size - entry.offset) return error.Invalid;
        for (entries[0..k]) |before| if (before.constant_id == entry.constant_id) return error.Invalid;
    }
    return info;
}

/// How the colour attachment a part draws is mixed with what is there:
/// `output` is which of the subpass's colour attachments that is
/// (`shader.Resources.output`), and a pipeline holds one mixing for each.
pub fn mixingAt(pipeline: *const Pipeline, output: u32) *const Mixing {
    return &pipeline.mixings[@min(output, _render.most_colors - 1)];
}

/// The formats an attribute is read in.
pub fn attributeFormat(format: facet.Format) bool {
    return switch (format) {
        .r32_sfloat, .r32g32_sfloat, .r32g32b32_sfloat, .r32g32b32a32_sfloat, .r8g8b8a8_unorm, .b8g8r8a8_unorm => true,
        else => false,
    };
}

/// The value an attribute of `format` holds at `at`, as four floats, the
/// parts the format does not fill (0, 0, 0, 1).
pub fn decode(format: facet.Format, at: [*]const u8) [4]f32 {
    var value = [4]f32{ 0, 0, 0, 1 };
    switch (format) {
        .r32_sfloat, .r32g32_sfloat, .r32g32b32_sfloat, .r32g32b32a32_sfloat => {
            const count: usize = switch (format) {
                .r32_sfloat => 1,
                .r32g32_sfloat => 2,
                .r32g32b32_sfloat => 3,
                else => 4,
            };
            // An offset need not be aligned.
            for (value[0..count], 0..) |*part, k| part.* = @bitCast(std.mem.readInt(u32, at[k * 4 ..][0..4], .little));
        },
        .r8g8b8a8_unorm => for (&value, 0..) |*part, k| {
            part.* = @as(f32, @floatFromInt(at[k])) / 255;
        },
        .b8g8r8a8_unorm => for (&value, [4]usize{ 2, 1, 0, 3 }) |*part, k| {
            part.* = @as(f32, @floatFromInt(at[k])) / 255;
        },
        else => {},
    }
    return value;
}
