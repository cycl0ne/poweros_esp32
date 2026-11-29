// SPDX-License-Identifier: MIT
//! FacetBoth: the same frames through facet.library on the cores and on the
//! device after them, a CM5's V3D, and each pair compared pixel by pixel:
//! the cores are the reference. A case is a command buffer's worth - a kind
//! of draw, a piece of a pipeline's state, a render area, a format - in
//! pictures the program reads back. The cases called "shipped" draw with
//! fragment shaders whose SPIR-V the module ships beside the functions:
//! the cores run the functions, and the V3D compiles the words. The
//! shipped compute cases (since 1.59) write a draw's vertices and its
//! numbers the same way, the V3D through its compute shader dispatcher.
//!
//!   FacetBoth SIZE/K,ONLY/K
//!
//! Pictures are SIZE big, WIDTHxHEIGHT: 640x360 if not given. ONLY runs the
//! cases with that in their name. A job that never ends stops the V3D until
//! the program goes, and with it the cases after it. It prints for
//! each case how many pixels are further apart than two steps of a channel
//! (five for anisotropic filtering, whose samples Vulkan leaves to the
//! implementation), and returns WARN if any case has more than one in a
//! thousand, with a map
//! of where they are. Textures
//! are drawn no smaller than the level their pixels are on either way: the
//! two choose a level by different sums, and pictures of a texture turned
//! in depth are C:test/FacetCube's to look at. The cases of four samples
//! a pixel (since 1.16) draw into an image of four and resolve it into the
//! first picture, in the pass or by CmdResolveImage after it. The cases of
//! an image drawn into and sampled (since 1.74) draw into it, or resolve
//! into it, in one pass and sample it in the next, nothing copied
//! between. The shipped input attachment (since 1.75) is glslc's
//! subpassLoad of an image a first subpass drew into and the pass does
//! not keep, read by a second subpass at each pixel's own place: the V3D
//! fetches it through the TMU where the first subpass's frame stored it.
//! The shipped input attachment of its own (since 1.85) is the same
//! subpassLoad in the subpass that draws into the image, after a barrier
//! by region: the V3D reads it out of the tile buffer since facet 1.237.
//! The shipped input attachments of four samples (since 1.86) are the
//! subpassLoad of a subpassInputMS at the sample the pixel's x picks,
//! once in a later subpass, which the V3D fetches through the TMU, and
//! once in the subpass of four samples that draws into it, which the V3D
//! reads out of the tile buffer a sample at a time (facet 1.238).
//! The shipped fine texels (since 1.87) are the texture's texel times 61,
//! its fractions, whole levels where the texel is read as 32-bit floats:
//! the V3D reads them so where the sampler is not mediump, and as
//! half-floats, up to four levels off, where it is (facet 1.239).
//! The shipped stencil input attachment (since 1.88) is a
//! D24_UNORM_S8_UINT's stencil, marked in a first subpass and read in a
//! second through glslc's usubpassInput, its bits the colour mixed with
//! the rectangle's: the V3D fetches the word through the TMU as
//! R8G8B8A8_UINT, its red the stencil (facet 1.240).
//! The shipped float stored texture (since 1.89) is "stored"'s colours
//! written by glslc's imageStore as floats into an Rgba16f storage image
//! and an R32f one, read back by a second program's imageLoad and written
//! again into an Rgba32f one, which the draw samples: the V3D reads and
//! writes each through its TMU in the format's own bytes, halves or 32-bit
//! floats, and samples the last as RGBA32F (facet 1.241).
//! The shipped whole numbers (since 1.90) are three textures of them,
//! R8G8B8A8_UINT, R16G16B16A16_SINT and R32_UINT, two read by glslc's
//! texture() through the nearest sampler and one by texelFetch, each
//! number made a fraction of a power of two: the V3D's TMU reads each as
//! its own type of whole numbers and returns them at 32 bits (facet
//! 1.242).
//! The shipped whole own (since 1.91) is an R32_UINT that a subpass reads
//! by glslc's subpassLoad where it draws into it, twice over a barrier by
//! region, and the next subpass reads into the picture: the V3D reads the
//! first out of the tile buffer a word a channel and the second through
//! its TMU where the tiles stored it (facet 1.243).
//! The shipped placed (since 1.92) are six vec4s a vertex program stores,
//! each at its vertex index, of the floats of its place, and a second
//! pass paints from them: the V3D stores through its TMU in the binner's
//! coordinate program and the renderer's vertex program, each the same
//! floats (facet 1.244).
//! The shipped placed unseen (since 1.93) are the same stores by a draw
//! that rasterises nothing - its rasterizer discarding, every face
//! culled, or a sample mask of none - into the six vec4s zeroed first:
//! the V3D bins such a draw with neither face, and its coordinate
//! program stores; the cores run the vertex function and set nothing up
//! (facet 1.245).
//! The texture stored by a function (since 1.76) is written by a compute
//! function of the program's, each group a texel, and drawn: on the V3D
//! the function runs on the cores, which write each texel where its TMU
//! reads it, and the draw samples it there. The shipped stored texture
//! (since 1.77) is the same texels, glslc's imageStore into an R8G8B8A8
//! storage image, which the V3D compiles and writes through its TMU; the
//! shipped drawn stored one (since 1.78) the same texels written by a
//! draw, glslc's imageStore in a fragment program at each pixel's place
//! modulo 64, which the V3D's TMU writes under its per-pixel mask.
//! The cases of
//! no colour (since 1.18) draw a depth alone, then look at it in a pass of
//! colour: a shadow map sampled, or a subpass after it tested against it;
//! and the cases of no attachment at all count what they draw with an
//! occlusion query, the two counts compared as well. The shipped cases of
//! float arithmetic (since 1.20) are of GLSL.std.450's calls, which the
//! V3D lowers as Mesa does, through an SFU that is not exact, and whose
//! roundings and Fract jump where a varying crosses a whole number: a
//! line of pixels a step apart there is the two devices' interpolation,
//! not a sum gone wrong. The shipped case of chosen floats (since 1.21)
//! is the same where a comparison turns over and Step jumps: Sin, Cos,
//! Tan, FSign, Step and SmoothStep, and OpSelect after each of the
//! comparisons glslc writes but >. The shipped case of selections (since
//! 1.22) is an `if` and `else` and a ternary of calls, which the V3D
//! flattens as Mesa does: both arms run, the merge chooses. The shipped
//! case of variables (since 1.23) is the same GLSL as glslc writes it
//! without -O, in variables of the function's own, which the V3D makes
//! values as Mesa does; the cores run the selections' function. The
//! shipped case of nested selections (since 1.24) is an `else if` and an
//! `if` and `else` in an arm, which the V3D flattens from the inside out.
//! The shipped case of bools (since 1.25) is an && and an || of
//! comparisons and a ! of one, as `both`, `either` and `not`, which the V3D
//! computes as Mesa does: an AND, an OR and a NOT of the comparisons'
//! flags. The shipped cases of selects of selects (since 1.26) are the
//! shapes nir_opt_algebraic makes one or two selects of, and the ones it
//! makes a select on an iand of: the V3D's program of each is the one of
//! the shader written as Mesa leaves it. The shipped cases of collapsed
//! selections (since 1.27) are an `if` of no `else` all of the true arm of
//! another, and the same with a discard, which the V3D makes one
//! selection, and one terminate, on the iand of the two conditions, as
//! nir_opt_collapse_if does; the discard is glslc's words on the V3D.
//! The case of uniform buffers (since 1.28) reads a tint from one and a
//! colour and a float from a dynamic one, at two dynamic offsets, which
//! the V3D reads through unifa. The cases of uniform arrays and matrices
//! (since 1.29) are glslc's words on the V3D: a block of an array and a
//! struct, a mat3 times a vector, and the rest of SPIR-V's matrix
//! arithmetic, each beside a function of the same arithmetic in the same
//! order for the cores; and, since 1.30, a matrix of the shader's own
//! constants. The shipped case of a vertex shader (since 1.31) is
//! glslc's words of "as it is", which the V3D runs on the QPU, the
//! vertex program and the coordinate program both, where the cores call
//! the function. The shipped case of a storage buffer (since 1.32) is
//! glslc's words of a `readonly` buffer's tint, its scale and the third
//! of its runtime array, which the V3D reads through unifa, as Mesa reads
//! a load_ssbo of a buffer the program does not write. The shipped case
//! of integers (since 1.33) is glslc's words of the colour made integers
//! and of the push constants' integers added, multiplied, shifted, mixed
//! bit by bit, compared and converted, which the V3D computes with the
//! QPU's integer operations, beside a function of the same integers for
//! the cores: each lands in a channel so that one computed wrong moves
//! it by 4 steps or more. The shipped case of block reads at offsets
//! computed (since 1.34) is glslc's words of a uniform buffer's row and
//! of a storage buffer's float, triples' members and scale, each at an
//! index of the push constants', which the V3D reads through unifa at
//! the buffer's address plus the offset the QPU computes, beside a
//! function of the same reads for the cores. The shipped case of block
//! reads at offsets that differ from pixel to pixel (since 1.35) is
//! glslc's words of a uniform buffer's row and a storage buffer's
//! triple's member at an index the colour's red gives, and of its scale
//! at one its alpha gives, which the V3D reads through the TMU's general
//! lookup, a pixel's, the scale's of the default configuration. The
//! shipped case of stores (since 1.36) is glslc's words of a pass that
//! writes a storage buffer's count and the rows its red picks, through
//! the TMU, and of a second pass that reads them back into the colour,
//! beside functions of the same writes and reads for the cores: a write
//! that does not reach memory leaves the colour the buffer started with.
//! The shipped case of atomics (since 1.37) is glslc's words of a pass
//! that changes a storage buffer's ten words through every atomic GLSL
//! has, by each pixel, and of a second pass that packs them into the
//! colour, beside functions of the same for the cores, whose pixels race
//! through real atomics: a lost update, a helper pixel's, or a signed
//! operation done unsigned moves the colour. Before the cases (since
//! 1.38), each device is asked for a program that writes in a subpass of
//! two colours, drawn a part for each: the one that compiles refuses it,
//! as each part would write again - until facet 1.233, since which both
//! draw the subpass together and make it (since 1.81). The shipped kept
//! branches (since
//! 1.39) are selections the V3D compiles to branches as Mesa does, one
//! on a condition that differs from pixel to pixel and one on a pushed
//! float, drawn taken and not. The shipped loops (since 1.40) are
//! glslc's, which the V3D unrolls as Mesa does: a for loop, a do-while
//! loop and a loop of a float. The shipped samples (since 1.41) are two
//! textures in two sets, and a loop of four samples of one. The shipped
//! scratch (since 1.42) is an array of the function's own stored into and
//! read at indexes the colour gives, which the V3D keeps in scratch as
//! Mesa does, in the pipeline's spill buffer. The shipped trees (since
//! 1.43) are an array of two vec2s of the function's own, one float
//! stored and one read at indexes the colour gives, which the V3D turns
//! into if-else trees as Mesa does, and those into bcsels. The shipped
//! layers, cube and 3D texture (since 1.44) are glslc's samples of each
//! at a coordinate of three floats, through the sampler bound beside
//! it, drawn as the fixed forms that read a sampler are; the cores read
//! them as those forms do. The shipped levels (since 1.45) are glslc's
//! sample at a level that runs across the quad and its sample with a
//! bias that runs down it, which the V3D writes to TMUB and starts at
//! TMUSLOD and TMUS; the cores sample at the same level through
//! `texture.sampleBy`. The shipped offset is `ir.Build.sampleOffset`'s,
//! which the V3D puts in P2. The shipped sizes (since 1.46) are glslc's
//! textureSize at a level that runs across the quad, and its
//! textureQueryLevels, of the texture of levels, the array and the 3D
//! texture, which the V3D reads as the draw's words of the view and
//! shifts right by the level; the cores read them of the texture bound.
//! The shipped fetches (since 1.47) are glslc's texelFetch of the texture
//! of levels, an array's layer, a 3D texture's slice and a texel a
//! constant offset away, which the V3D starts at TMUSF with no sampler
//! state; the cores read the same texel (`texture.Texture.colorAt`). The
//! shipped dependent fetch's texel moves a sample, so its helper pixels
//! fetch too. The shipped gradients (since 1.48) are glslc's textureGrad
//! of the texture of levels and the array, and textureGradOffset, which
//! the V3D makes a level as lower_gradient does - the size of level 0,
//! the longer derivative's length, its logarithm - and samples there; the
//! cores sample at the level `texture.levelOf` finds of the same
//! derivatives. The shipped cube gradient (since 1.49) is glslc's
//! textureGrad of the cube, which the V3D makes a level as
//! lower_gradient_cube_map does, and the cores as its arithmetic reads.
//! The shipped two colours (since 1.81) are glslc's colour outs at
//! locations 0 and 1 in the subpass of two attachments, which the V3D
//! writes into two render targets of the one frame (facet 1.233), laid
//! over the clear and then added over themselves where the glass
//! triangle lies, each target blended by its own state. The cubes of an
//! array (since 1.82) are an image of two cubes, the second's faces the
//! first's backwards, read a face of a cube at a time by the fixed form
//! of a cube of an array and by the one through a sampler, which the V3D
//! draws since facet 1.234. The shipped cubes (since 1.83) are glslc's
//! sample of a cube of an array at four floats, which the V3D compiles
//! since facet 1.235, through the sampler; the cores read them as that
//! form does. The fixed cut-out (since 1.84), `texture_cutout`, which
//! the V3D draws since facet 1.236 by the program Mesa's back end makes
//! of a cut-out shader, is drawn over the quad, in front of the far
//! triangle, and into a shadow map in a pass of the depth alone.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const facet = sdk.facet;
const shader = facet.shader;
const ir = facet.ir;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const FacetBase = sdk.interface.facet.FacetBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "FacetBoth";
const VERSION_STRING = "\x00$VER: FacetBoth 1.97 (29.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "SIZE/K,ONLY/K";

/// `Blocks` is a side's own table of memory blocks full, which is not the
/// device's memory running out (since 1.79).
const Failure = error{ NoMemory, Blocks, NoDevice, Refused, DeviceLost };

const Vertex = extern struct {
    p: [4]f32,
    c: [4]f32,
    uv: [2]f32,
};

fn at(x: f32, y: f32, z: f32, c: [4]f32, u: f32, v: f32) Vertex {
    return .{ .p = .{ x, y, z, 1 }, .c = c, .uv = .{ u, v } };
}

const red = [4]f32{ 0.9, 0.1, 0.15, 1 };
const green = [4]f32{ 0.1, 0.8, 0.2, 1 };
const blue = [4]f32{ 0.15, 0.2, 0.9, 1 };
const yellow = [4]f32{ 0.9, 0.85, 0.1, 1 };
const see_through = [4]f32{ 0.9, 0.3, 0.1, 0.4 };

// What the cases draw: where each part of `geometry` starts, and it.
const clockwise_at = 0;
const counter_at = 3;
const strip_at = 6;
const fan_at = 11;
const far_at = 16;
const near_at = 19;
const glass_at = 22;
const quad_at = 25;
const wide_at = 31;
const behind_at = 37;

const geometry = [_]Vertex{
    // Clockwise on the picture, y down.
    at(-0.71, -0.63, 0.5, red, 0, 0),
    at(0.27, -0.52, 0.5, green, 1, 0),
    at(-0.33, 0.47, 0.5, blue, 0, 1),
    // The other way round.
    at(0.83, 0.71, 0.5, yellow, 0, 0),
    at(0.17, -0.11, 0.5, blue, 1, 0),
    at(0.09, 0.67, 0.5, green, 0, 1),
    // A strip.
    at(-0.81, 0.53, 0.5, red, 0, 0),
    at(-0.77, -0.47, 0.5, green, 0, 0),
    at(-0.23, 0.61, 0.5, blue, 0, 0),
    at(0.11, -0.59, 0.5, yellow, 0, 0),
    at(0.73, 0.43, 0.5, red, 0, 0),
    // A fan.
    at(0.03, 0.07, 0.5, yellow, 0, 0),
    at(-0.57, -0.73, 0.5, red, 0, 0),
    at(0.47, -0.67, 0.5, green, 0, 0),
    at(0.79, 0.21, 0.5, blue, 0, 0),
    at(-0.13, 0.77, 0.5, red, 0, 0),
    // Far, near and laid over.
    at(-0.73, -0.71, 0.75, blue, 0, 0),
    at(0.41, -0.57, 0.75, blue, 0, 0),
    at(-0.27, 0.59, 0.75, blue, 0, 0),
    at(-0.37, -0.31, 0.25, red, 0, 0),
    at(0.69, -0.17, 0.25, red, 0, 0),
    at(0.07, 0.83, 0.25, red, 0, 0),
    at(-0.51, -0.41, 0.5, see_through, 0, 0),
    at(0.57, -0.23, 0.5, see_through, 0, 0),
    at(-0.03, 0.69, 0.5, see_through, 0, 0),
    // A rectangle over most of the picture, its texture once.
    at(-0.71, -0.73, 0.5, red, 0, 0),
    at(0.73, -0.73, 0.5, green, 1, 0),
    at(-0.71, 0.77, 0.5, blue, 0, 1),
    at(0.73, -0.73, 0.5, green, 1, 0),
    at(0.73, 0.77, 0.5, yellow, 1, 1),
    at(-0.71, 0.77, 0.5, blue, 0, 1),
    // The same past the texture's edges.
    at(-0.71, -0.73, 0.5, red, -1.25, -1.25),
    at(0.73, -0.73, 0.5, green, 2.25, -1.25),
    at(-0.71, 0.77, 0.5, blue, -1.25, 2.25),
    at(0.73, -0.73, 0.5, green, 2.25, -1.25),
    at(0.73, 0.77, 0.5, yellow, 2.25, 2.25),
    at(-0.71, 0.77, 0.5, blue, -1.25, 2.25),
    // A corner behind the eye.
    .{ .p = .{ -0.61, -0.57, 0.3, 1 }, .c = red, .uv = .{ 0, 0 } },
    .{ .p = .{ 0.67, -0.49, 0.3, 1 }, .c = green, .uv = .{ 0, 0 } },
    .{ .p = .{ 0.1, 0.8, -0.5, -0.5 }, .c = blue, .uv = .{ 0, 0 } },
};

/// Index 0 to 4 of the strip, broken after the third.
const restart_indices = [_]u16{ 0, 1, 2, 0xFFFF, 2, 3, 4 };
const indices_16 = [_]u16{ 2, 1, 0 };
const indices_32 = [_]u32{ 0, 1, 2, 3, 4, 1 };
/// Added to each vertex's place, one for each instance.
const instance_places = [_][2]f32{ .{ 0, 0 }, .{ 0.31, 0.23 }, .{ -0.27, 0.19 } };

fn place(vertices: *const shader.Vertices, k: usize) [4]f32 {
    const p = vertices.input(@intCast(k), 0);
    const moved = vertices.input(@intCast(k), 3);
    return .{ p[0] + moved[0] * p[3], p[1] + moved[1] * p[3], p[2], p[3] };
}

fn colorVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = vertices.input(@intCast(k), 1);
        vertices.output(@intCast(k))[0..8].* = .{ p[0], p[1], p[2], p[3], shader.channel(c[0]), shader.channel(c[1]), shader.channel(c[2]), shader.channel(c[3]) };
    }
}

fn textureVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const uv = vertices.input(@intCast(k), 2);
        vertices.output(@intCast(k))[0..6].* = .{ p[0], p[1], p[2], p[3], uv[0], uv[1] };
    }
}

/// `textureVertex`'s, its coordinate scaled by `across` and `down`: the
/// texture several times over, so that its further levels are read, or
/// in texels.
fn scaledVertex(comptime across: f32, comptime down: f32) shader.VertexFn {
    return &struct {
        fn run(vertices: *const shader.Vertices) callconv(.c) void {
            for (0..vertices.count) |k| {
                const p = place(vertices, k);
                const uv = vertices.input(@intCast(k), 2);
                vertices.output(@intCast(k))[0..6].* = .{ p[0], p[1], p[2], p[3], uv[0] * across, uv[1] * down };
            }
        }
    }.run;
}

fn modulateVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = vertices.input(@intCast(k), 1);
        const uv = vertices.input(@intCast(k), 2);
        vertices.output(@intCast(k))[0..10].* = .{ p[0], p[1], p[2], p[3], uv[0], uv[1], shader.channel(c[0]), shader.channel(c[1]), shader.channel(c[2]), shader.channel(c[3]) };
    }
}

/// The place alone, for a fragment shader that reads no varyings.
fn placeVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| vertices.output(@intCast(k))[0..4].* = place(vertices, k);
}

/// The colour as it is, 0 to 1, as a fragment shader the program ships
/// the SPIR-V of reads it: its function scales it where it writes a pixel
/// on the cores, and the V3D takes it as it is (1.76). Not
/// `shader.channel`, which a fixed form's vertex function calls.
fn asItIsVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = vertices.input(@intCast(k), 1);
        vertices.output(@intCast(k))[0..8].* = .{ p[0], p[1], p[2], p[3], c[0], c[1], c[2], c[3] };
    }
}

/// The colour of the triangle's first vertex, of a list from vertex 0:
/// what the V3D's flat varying is, Vulkan's first vertex provoking it,
/// handed on at all three corners for the cores, which interpolate every
/// varying (since 1.55).
fn provokingColor(vertices: *const shader.Vertices, k: usize) [4]f32 {
    const n = vertices.first_vertex + @as(u32, @intCast(k));
    return geometry[n - n % 3].c;
}

/// What `shipped_vertex_index` computes, for the cores: the place moved by
/// the instance, a quarter and an eighth of it less a quarter and an
/// eighth; the colour's red an eighth of the vertex's number and a
/// sixteenth, its green the colour's, its blue a quarter of the instance.
/// The draw numbers its vertices from its first and hands over its
/// instance, which are gl_VertexIndex and gl_InstanceIndex (since 1.57).
fn vertexIndexVertex(vertices: *const shader.Vertices) callconv(.c) void {
    const i: f32 = @floatFromInt(vertices.instance);
    for (0..vertices.count) |k| {
        const p = vertices.input(@intCast(k), 0);
        const c = vertices.input(@intCast(k), 1);
        const n: f32 = @floatFromInt(vertices.first_vertex + @as(u32, @intCast(k)));
        const quarter = i * 0.25;
        vertices.output(@intCast(k))[0..8].* = .{ p[0] + quarter - 0.25, p[1] + i * 0.125 - 0.125, p[2], p[3], n * 0.125 + 0.0625, c[1], quarter, 1 };
    }
}

/// What `shipped_vertex_branch` computes, for the cores: the even
/// vertices' place moved, and from the fourth vertex on another colour
/// (since 1.69).
fn vertexBranchVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = vertices.input(@intCast(k), 0);
        const c = vertices.input(@intCast(k), 1);
        const n = vertices.first_vertex + @as(u32, @intCast(k));
        var moved = p;
        if (n & 1 == 0) {
            moved[0] = p[0] * 0.75 + 0.0625;
            moved[1] = p[1] * 0.75 - 0.125;
        }
        var tint: [4]f32 = .{ c[0] * 0.5, c[1] * 0.5, c[2] * 0.5, 1 };
        if (n >= 3) tint = .{ c[1], c[2] * 0.75 + 0.125, c[0] * 0.5 + 0.25, 1 };
        vertices.output(@intCast(k))[0..8].* = .{ moved[0], moved[1], moved[2], moved[3], tint[0], tint[1], tint[2], tint[3] };
    }
}

/// What `shipped_vertex_outputs` computes, for the cores: where the place's
/// x is above 0 its y moved and the colour's red and blue swapped, the even
/// vertices' x moved, and the alpha halved and raised a quarter (since
/// 1.70).
fn vertexOutputsVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = vertices.input(@intCast(k), 0);
        const c = vertices.input(@intCast(k), 1);
        const n = vertices.first_vertex + @as(u32, @intCast(k));
        var moved = p;
        var tint = c;
        if (p[0] > 0) {
            moved[1] = p[1] * 0.75 - 0.125;
            tint[0] = c[2];
            tint[2] = c[0];
        }
        if (n & 1 == 0) moved[0] = p[0] * 0.75 + 0.0625;
        tint[3] = tint[3] * 0.5 + 0.25;
        vertices.output(@intCast(k))[0..8].* = .{ moved[0], moved[1], moved[2], moved[3], tint[0], tint[1], tint[2], tint[3] };
    }
}

/// What `shipped_index_place` computes, for the cores: the place the
/// colour's red less its green and a sixteenth of the vertex's number,
/// less a quarter, and its blue less half its green; the colour made of
/// the place (since 1.57).
fn indexPlaceVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = vertices.input(@intCast(k), 0);
        const c = vertices.input(@intCast(k), 1);
        const n: f32 = @floatFromInt(vertices.first_vertex + @as(u32, @intCast(k)));
        vertices.output(@intCast(k))[0..8].* = .{ c[0] - c[1] + n * 0.0625 - 0.25, c[2] - c[1] * 0.5, 0.5, 1, p[0] * 0.5 + 0.5, p[1] * 0.5 + 0.5, 0.25, 1 };
    }
}

/// `asItIsVertex` with the first vertex's colour at each corner, for the
/// shipped vertex shader whose colour is flat (since 1.55).
fn flatVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = provokingColor(vertices, k);
        vertices.output(@intCast(k))[0..8].* = .{ p[0], p[1], p[2], p[3], c[0], c[1], c[2], c[3] };
    }
}

/// The first vertex's colour as four integers of 0 to 255, as the shipped
/// vertex shader makes them with FTOUZ, carried as floats for the cores'
/// interpolation (since 1.55).
fn flatIntegerVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = provokingColor(vertices, k);
        var v: [4]f32 = undefined;
        for (&v, c) |*each, channel| each.* = @floatFromInt(unsignedTowardZero(channel * 255.0 + 0.5));
        vertices.output(@intCast(k))[0..8].* = .{ p[0], p[1], p[2], p[3], v[0], v[1], v[2], v[3] };
    }
}

/// The place times a W of 1 + 2 * the blue, which moves no corner on the
/// picture, and the colour times that W: the cores divide each varying by
/// the W they interpolate, so the colour comes out of the plane
/// interpolated on the picture, without perspective, as the V3D's is
/// (since 1.55).
fn noperspectiveVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = vertices.input(@intCast(k), 1);
        const w = 1.0 + 2.0 * c[2];
        vertices.output(@intCast(k))[0..8].* = .{ p[0] * w, p[1] * w, p[2] * w, p[3] * w, c[0] * w, c[1] * w, c[2] * w, c[3] * w };
    }
}

/// The colour as it is and a fifth float, the light, which falls off
/// along the texture's first coordinate.
fn dimmedVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = vertices.input(@intCast(k), 1);
        const uv = vertices.input(@intCast(k), 2);
        vertices.output(@intCast(k))[0..9].* = .{ p[0], p[1], p[2], p[3], c[0], c[1], c[2], c[3], 1 - 0.5 * uv[0] };
    }
}

/// `modulateVertex`'s coordinate and colour, the colour as it is.
fn modulateAsItIsVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = vertices.input(@intCast(k), 1);
        const uv = vertices.input(@intCast(k), 2);
        vertices.output(@intCast(k))[0..10].* = .{ p[0], p[1], p[2], p[3], uv[0], uv[1], c[0], c[1], c[2], c[3] };
    }
}

/// The quad's corner as a place at the middle of the picture, `scale` of its
/// size, without the instance's move: the instance here is a layer.
fn plain(vertices: *const shader.Vertices, k: usize, scale: f32) [4]f32 {
    const p = vertices.input(@intCast(k), 0);
    return .{ p[0] * scale, p[1] * scale, p[2], p[3] };
}

fn arrayVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = plain(vertices, k, 1);
        const uv = vertices.input(@intCast(k), 2);
        vertices.output(@intCast(k))[0..7].* = .{ p[0], p[1], p[2], p[3], uv[0], uv[1], @floatFromInt(vertices.instance) };
    }
}

/// So small that its texture's further levels are read.
fn smallArrayVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = plain(vertices, k, 0.1);
        const uv = vertices.input(@intCast(k), 2);
        vertices.output(@intCast(k))[0..7].* = .{ p[0], p[1], p[2], p[3], uv[0], uv[1], @floatFromInt(vertices.instance) };
    }
}

/// A cube's face as it would show flat, for instances 0 to 6; instance 6 looks
/// across the edge of two.
fn cubeVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = plain(vertices, k, 1);
        const uv = vertices.input(@intCast(k), 2);
        const a = uv[0] * 2 - 1;
        const b = uv[1] * 2 - 1;
        const towards: [3]f32 = switch (vertices.instance) {
            0 => .{ 1, -b, -a },
            1 => .{ -1, -b, a },
            2 => .{ a, 1, b },
            3 => .{ a, -1, -b },
            4 => .{ a, -b, 1 },
            5 => .{ -a, -b, -1 },
            else => .{ 1 - uv[0], -b * 0.7, uv[0] },
        };
        vertices.output(@intCast(k))[0..7].* = .{ p[0], p[1], p[2], p[3], towards[0], towards[1], towards[2] };
    }
}

/// A face of a cube of an array (since 1.82): instance 7c + f is face f of
/// cube c, as `cubeVertex` has face f, and which cube is the fourth
/// varying. Past the second cube it reads as the last.
fn cubesVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = plain(vertices, k, 1);
        const uv = vertices.input(@intCast(k), 2);
        const a = uv[0] * 2 - 1;
        const b = uv[1] * 2 - 1;
        const towards: [3]f32 = switch (vertices.instance % 7) {
            0 => .{ 1, -b, -a },
            1 => .{ -1, -b, a },
            2 => .{ a, 1, b },
            3 => .{ a, -1, -b },
            4 => .{ a, -b, 1 },
            5 => .{ -a, -b, -1 },
            else => .{ 1 - uv[0], -b * 0.7, uv[0] },
        };
        const which: f32 = @floatFromInt(vertices.instance / 7);
        vertices.output(@intCast(k))[0..8].* = .{ p[0], p[1], p[2], p[3], towards[0], towards[1], towards[2], which };
    }
}

/// A slice of a 3D texture for each instance up to its depth; past that, from
/// the first slice on the left to the last on the right.
fn volumeVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = plain(vertices, k, 1);
        const uv = vertices.input(@intCast(k), 2);
        const r = if (vertices.instance < volume_depth) (@as(f32, @floatFromInt(vertices.instance)) + 0.5) / volume_depth else uv[0];
        vertices.output(@intCast(k))[0..7].* = .{ p[0], p[1], p[2], p[3], uv[0], uv[1], r };
    }
}

/// The vertices' colour, their depth leaning from left to right and a
/// little from top to bottom: a fan drawn with it leaves a depth that
/// slopes, from about 0.3 to about 0.8, in a shadow map (since 1.14).
fn tiltedVertex(vertices: *const shader.Vertices) callconv(.c) void {
    for (0..vertices.count) |k| {
        const p = place(vertices, k);
        const c = vertices.input(@intCast(k), 1);
        const z = 0.5 + 0.35 * p[0] - 0.1 * p[1];
        vertices.output(@intCast(k))[0..8].* = .{ p[0], p[1], z, p[3], shader.channel(c[0]), shader.channel(c[1]), shader.channel(c[2]), shader.channel(c[3]) };
    }
}

/// The whole picture from `quad_at`'s texture coordinates, each pixel's
/// centre on the centre of the shadow map's texel under it, and
/// `reference` the same at every pixel: what is compared at a pixel is
/// the depth drawn there, and no texel is read at an edge (since 1.14).
fn shadowVertex(comptime reference: f32) shader.VertexFn {
    return &struct {
        fn run(vertices: *const shader.Vertices) callconv(.c) void {
            for (0..vertices.count) |k| {
                const uv = vertices.input(@intCast(k), 2);
                vertices.output(@intCast(k))[0..7].* = .{ uv[0] * 2 - 1, uv[1] * 2 - 1, 0.5, 1, uv[0], uv[1], reference };
            }
        }
    }.run;
}

/// A triangle a group makes of the far, near and laid over ones in the
/// geometry, moved along by the push constants.
fn computeVertices(groups: *const shader.Groups) callconv(.c) void {
    const out = groups.resources.storage(Vertex, 0, 0) orelse return;
    const along = groups.resources.constants([2]f32).*;
    const number = groups.group[0];
    for (geometry[far_at + number * 3 ..][0..3], out[number * 3 ..][0..3]) |given, *into| {
        into.* = given;
        into.p[0] += along[0];
        into.p[1] += along[1];
    }
}

/// `shipped_vertices`' function, which the cores run and the V3D does not:
/// three triangles, one a group, their corners and colours multiples of
/// 1/16, moved along by the push constants (since 1.59).
fn shippedVertices(groups: *const shader.Groups) callconv(.c) void {
    const out = groups.resources.storage(Vertex, 0, 0) orelse return;
    const along = groups.resources.constants([2]f32).*;
    const triangle = groups.group[0];
    const t: f32 = @floatFromInt(triangle);
    for (out[triangle * 3 ..][0..3], 0..) |*into, corner| {
        const second: f32 = if (corner == 1) 1 else 0;
        const third: f32 = if (corner == 2) 1 else 0;
        into.* = .{
            .p = .{ -0.75 + 0.25 * t + 0.75 * second + 0.375 * third + along[0], -0.625 + 0.25 * t + 1.25 * third + along[1], 0.75 - 0.25 * t, 1 },
            .c = .{ 0.25 * (t + 1), 0.25 * @as(f32, @floatFromInt(corner + 1)), 0.5, 0.5 },
            .uv = .{ 0, 0 },
        };
    }
}

/// `shipped_shared`'s function, which the cores run and the V3D does not:
/// `shippedVertices`' triangles, each vertex at the place of the corner after
/// its own, which the words hand over through shared memory across a
/// barrier, and its blue the corners' numbers counted, 1 + 2 + 3 sixteenths
/// (since 1.67). A barrier here is the point between two loops over the
/// invocations.
fn shippedShared(groups: *const shader.Groups) callconv(.c) void {
    const out = groups.resources.storage(Vertex, 0, 0) orelse return;
    const along = groups.resources.constants([2]f32).*;
    const corners = groups.sharedAs([2]f32, 3) orelse return;
    const triangle = groups.group[0];
    const t: f32 = @floatFromInt(triangle);
    // Each invocation's corner, up to the first barrier.
    for (corners, 0..) |*into, corner| {
        const second: f32 = if (corner == 1) 1 else 0;
        const third: f32 = if (corner == 2) 1 else 0;
        into.* = .{ -0.75 + 0.25 * t + 0.75 * second + 0.375 * third, -0.625 + 0.25 * t + 1.25 * third };
    }
    // What each adds to the count between the two barriers.
    var count: u32 = 0;
    for (0..3) |corner| count += @intCast(corner + 1);
    for (out[triangle * 3 ..][0..3], 0..) |*into, corner| {
        const next: usize = if (corner == 2) 0 else corner + 1;
        const p = corners[next];
        into.* = .{
            .p = .{ p[0] + along[0], p[1] + along[1], 0.75 - 0.25 * t, 1 },
            .c = .{ 0.25 * (t + 1), 0.25 * @as(f32, @floatFromInt(next + 1)), @as(f32, @floatFromInt(count)) / 16, 0.5 },
            .uv = .{ 0, 0 },
        };
    }
}

/// The corners `shippedReadonly` reads, the case's own, written into the
/// numbers buffer before the dispatch: three triangles' of multiples of 1/16
/// (since 1.68).
fn readonlyPlaces() [9][2]f32 {
    var places: [9][2]f32 = undefined;
    for (0..3) |triangle| for (0..3) |corner| {
        const t: f32 = @floatFromInt(triangle);
        const second: f32 = if (corner == 1) 1 else 0;
        const third: f32 = if (corner == 2) 1 else 0;
        places[triangle * 3 + corner] = .{ -0.625 + 0.25 * t + 0.75 * second + 0.375 * third, -0.75 + 0.25 * t + 1.25 * third };
    };
    return places;
}

/// `shipped_readonly`'s function, which the cores run and the V3D does not:
/// each corner's place read from the numbers buffer at its invocation's
/// global id (since 1.68).
fn shippedReadonly(groups: *const shader.Groups) callconv(.c) void {
    const out = groups.resources.storage(Vertex, 0, 0) orelse return;
    const places = groups.resources.storage([2]f32, 0, 1) orelse return;
    const along = groups.resources.constants([2]f32).*;
    const triangle = groups.group[0];
    const t: f32 = @floatFromInt(triangle);
    for (out[triangle * 3 ..][0..3], 0..) |*into, corner| {
        const p = places[triangle * 3 + corner];
        into.* = .{
            .p = .{ p[0] + along[0], p[1] + along[1], 0.75 - 0.25 * t, 1 },
            .c = .{ 0.25 * (t + 1), 0.25 * @as(f32, @floatFromInt(corner + 1)), 0.5, 0.5 },
            .uv = .{ 0, 0 },
        };
    }
}

/// `shipped_branches`' function, which the cores run and the V3D does not:
/// each corner's place from the numbers buffer, its red from the second
/// nine where the place is above -0.5, its green by the push constants'
/// x and its alpha by their y (since 1.69).
fn shippedBranches(groups: *const shader.Groups) callconv(.c) void {
    const out = groups.resources.storage(Vertex, 0, 0) orelse return;
    const places = groups.resources.storage([2]f32, 0, 1) orelse return;
    const along = groups.resources.constants([2]f32).*;
    const triangle = groups.group[0];
    const t: f32 = @floatFromInt(triangle);
    for (out[triangle * 3 ..][0..3], 0..) |*into, corner| {
        const index = triangle * 3 + corner;
        const p = places[index];
        const r: f32 = if (p[1] > -0.5) places[index + 9][0] else 0.125;
        const g: f32 = if (along[0] > 0) 0.25 * @as(f32, @floatFromInt(corner + 1)) else 0.5;
        const a: f32 = if (along[1] > 0) 0 else 0.5;
        into.* = .{
            .p = .{ p[0] + along[0], p[1] + along[1], 0.75 - 0.25 * t, 1 },
            .c = .{ r, g, 0.25 * (t + 1), a },
            .uv = .{ 0, 0 },
        };
    }
}

/// `shipped_numbers`' function: `computeNumbers`' draws (since 1.59).
fn shippedNumbers(groups: *const shader.Groups) callconv(.c) void {
    const out = groups.resources.storage(facet.DrawIndirectCommand, 0, 1) orelse return;
    out[groups.group[0]] = .{ .vertex_count = 3, .instance_count = 1, .first_vertex = far_at + groups.group[0] * 3, .first_instance = 0 };
}

/// How many triangles draw, and the first left to the draw after it: the
/// numbers of a draw, and of a dispatch.
fn computeNumbers(groups: *const shader.Groups) callconv(.c) void {
    const out = groups.resources.storage(facet.DrawIndirectCommand, 0, 1) orelse return;
    out[groups.group[0]] = .{ .vertex_count = 3, .instance_count = 1, .first_vertex = far_at + groups.group[0] * 3, .first_instance = 0 };
}

/// Mixed from a patch's corners by where a new vertex lies, bent a little so
/// that how finely it is cut shows on the edges.
fn mixedPoint(evaluations: *const shader.Evaluations, k: usize, weights: []const f32) void {
    const out = evaluations.output(@intCast(k));
    const count = evaluations.output_stride;
    for (0..count) |float| {
        var sum: f32 = 0;
        for (weights, 0..) |weight, corner| sum += evaluations.patch.point(@intCast(corner))[float] * weight;
        out[float] = sum;
    }
    const where = evaluations.coordinates[k];
    out[0] += 0.06 * (where[0] * (1 - where[0]) + where[1] * (1 - where[1])) * 4;
    out[1] -= 0.08 * where[0] * (1 - where[1]) * 4;
}

fn triangleEvaluation(evaluations: *const shader.Evaluations) callconv(.c) void {
    for (0..evaluations.count) |k| {
        mixedPoint(evaluations, k, &evaluations.coordinates[k]);
    }
}

fn quadEvaluation(evaluations: *const shader.Evaluations) callconv(.c) void {
    for (0..evaluations.count) |k| {
        const where = evaluations.coordinates[k];
        mixedPoint(evaluations, k, &.{ (1 - where[0]) * (1 - where[1]), where[0] * (1 - where[1]), (1 - where[0]) * where[1], where[0] * where[1] });
    }
}

fn levelsOf(comptime outer: [4]f32, comptime inner: [2]f32) shader.ControlFn {
    return &struct {
        fn control(patch: *const shader.Patch, levels: *shader.Levels) callconv(.c) void {
            _ = patch;
            levels.outer = outer;
            levels.inner = inner;
        }
    }.control;
}

// Fragment shaders the module ships the SPIR-V of: the cores run each
// graph's function, the V3D compiles its words (since 1.76, through Mesa's
// back end since 1.137). V3DTest's GENERATED and MESA draw these five as
// well, from the V3D's own objects; these go through the library.
const Shipped = struct {
    const Smooth = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.input(0, .f32x4));
        }
    });
    const Flat = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.constant(.{ 0.25, 0.5, 0.75, 1 }));
        }
    });
    const Dimmed = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.scale(b.input(0, .f32x4), b.input(1, .f32x1)));
        }
    });
    /// Set 0, binding 0: a combined image sampler (`Side.sampler_set`).
    const Textured = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.sample(0, 0, b.input(0, .f32x2)));
        }
    });
    const Modulated = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.mul(b.sample(0, 0, b.input(0, .f32x2)), b.input(1, .f32x4)));
        }
    });
    /// The texture's texel times 61, its fractions: a texel of 8 bits is
    /// n/255, and the fraction of 61n/255 times 255 is 61n mod 255, a
    /// whole level, which a texel read as a 32-bit float lands on and one
    /// read as a half-float misses by up to four (since 1.87).
    const Fine = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.fract(b.scale(b.sample(0, 0, b.input(0, .f32x2)), b.scalar(61))));
        }
    });
    /// The push constants (`Side.push_layout`): a colour at 0, and a
    /// float at 16 the vertices' colour is scaled by before it is added.
    const Pushed = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.push(0, .f32x4));
        }
    });
    const Tinted = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.add(b.scale(b.input(0, .f32x4), b.push(16, .f32x1)), b.push(0, .f32x4)));
        }
    });
    /// The texture with its pixel dropped where its red is under a half,
    /// and where it is over: the checks of `texelAt`'s first level are
    /// 0xF0 and 0x20 of red, so each drops half of them.
    const Cutout = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const taken = b.sample(0, 0, b.input(0, .f32x2));
            b.discardIf(b.lessThan(b.component(taken, 0), b.scalar(0.5)));
            b.color(taken);
        }
    });
    const CutoutOther = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const taken = b.sample(0, 0, b.input(0, .f32x2));
            b.discardIf(b.greaterThan(b.component(taken, 0), b.scalar(0.5)));
            b.color(taken);
        }
    });
    /// A shadow sample of `Side.shadow_sets`' map, the reference the
    /// vertices' third float: what passed in red and alpha 1, the colour
    /// the fixed form `texture_shadow` draws (since 1.15). The V3D
    /// compiles its OpImageSampleDrefImplicitLod to a TMUDREF write.
    const Shadowed = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const passed = b.sampleCompared(0, 0, b.input(0, .f32x2), b.input(1, .f32x1));
            b.color(b.add(b.scale(b.constant(.{ 1, 0, 0, 0 }), passed), b.constant(.{ 0, 0, 0, 1 })));
        }
    });
    /// Float arithmetic through GLSL.std.450, the shader the V3D's host
    /// tests hold to glslc's word for word: Normalize, a dot, FClamp, FMix
    /// of a constant weight, Fract, FAbs, Sqrt, Pow, a negation, FMax and
    /// Length of the colour (since 1.20).
    const Arithmetic = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const half = b.scalar(0.5);
            const n = b.normalize(b.sub(b.vector(&.{ x, y, z }), b.constantOf(.f32x3, .{ 0.5, 0.5, 0.5, 0 })));
            const lit = b.clamp(b.dot(n, b.constantOf(.f32x3, .{ 0.267, 0.535, 0.802, 0 })), b.scalar(0), b.scalar(1));
            const r = b.mix(x, lit, b.scalar(0.25));
            const g = b.mul(b.fract(b.mul(y, b.scalar(3))), half);
            const bl = b.max(b.mul(b.sqrt(b.abs(b.sub(z, half))), b.pow(w, b.scalar(2.2))), b.neg(x));
            const a = b.mul(b.length(b.vector(&.{ x, y })), half);
            b.color(b.vector(&.{ r, g, bl, a }));
        }
    });
    /// The rest of the calls the V3D lowers: the four roundings, Exp, Log,
    /// Exp2, Log2, Distance, InverseSqrt, FMin, a division, and FMix of a
    /// weight that varies, green's (since 1.20).
    const Called = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const scaled = b.mul(v, b.constant(.{ 2.5, 2.5, 2.5, 2.5 }));
            const rounded = b.add(b.add(b.floor(scaled), b.ceil(scaled)), b.add(b.trunc(scaled), b.roundEven(scaled)));
            const grown = b.add(b.exp(x), b.log(b.add(y, b.scalar(1))));
            const twos = b.add(b.exp2(x), b.log2(b.add(y, b.scalar(1))));
            const away = b.distance(b.vector(&.{ x, y }), b.constantOf(.f32x2, .{ 0.25, 0.75, 0, 0 }));
            const sums = b.vector(&.{ b.inverseSqrt(b.add(x, b.scalar(1))), b.mul(b.min(grown, twos), b.scalar(0.25)), b.div(away, b.scalar(2)), b.scalar(1) });
            const weight = b.vector(&.{ y, y, y, y });
            b.color(b.mix(sums, b.mul(rounded, b.constant(.{ 0.1, 0.1, 0.1, 0.1 })), weight));
        }
    });
    /// The shader the V3D's host tests hold to glslc's glslc_chosen word
    /// for word: Sin, Cos, Tan, FClamp to 0 and 1, Step, SmoothStep and
    /// FSign, and OpSelect after <, >=, !=, == and <= (since 1.21).
    const Chosen = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            const six = b.scalar(6);
            const quarter = b.scalar(0.25);
            const x = b.component(v, 0);
            const sine = b.add(b.mul(b.sin(b.mul(x, six)), half), half);
            const y = b.component(v, 1);
            const cosine = b.add(b.mul(b.cos(b.mul(y, six)), half), half);
            const z = b.component(v, 2);
            const tangent = b.clamp(b.mul(b.tan(z), quarter), b.scalar(0), b.scalar(1));
            const by_less = b.select(b.lessThan(x, y), sine, cosine);
            const stepped = b.step(b.scalar(0.3), x);
            const eased = b.smoothStep(b.scalar(0.2), b.scalar(0.8), y);
            const by_half = b.select(b.greaterEqual(z, half), stepped, eased);
            const signed = b.add(b.mul(b.sign(b.sub(x, half)), quarter), half);
            const unequal = b.select(b.notEqual(x, y), b.scalar(0.75), b.scalar(1));
            const by_equal = b.select(b.equal(y, z), quarter, unequal);
            const by_order = b.select(b.lessEqual(x, z), signed, by_equal);
            b.color(b.vector(&.{ by_less, by_half, tangent, by_order }));
        }
    });
    /// The shader the V3D's host tests hold to glslc's glslc_branch word
    /// for word: two selections, one with an `else` that changes three
    /// floats of the colour, one a ternary of Pow and Exp2 (since 1.22).
    const Branched = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const first = b.ifHolds(b.lessThan(x, half));
            const red_yes = b.add(b.mul(b.sin(b.mul(y, b.scalar(3))), half), half);
            const green_yes = b.mul(z, w);
            b.otherwise(first);
            const red_no = b.mul(y, b.scalar(0.25));
            const blue_no = b.sqrt(z);
            b.endIf(first);
            const r = b.merged(first, red_yes, red_no);
            const g = b.merged(first, green_yes, y);
            const bl = b.merged(first, z, blue_no);
            const second = b.ifHolds(b.greaterThan(w, half));
            const alpha_yes = b.add(b.pow(x, b.scalar(2)), b.scalar(0.1));
            b.otherwise(second);
            const alpha_no = b.mul(b.exp2(y), b.scalar(0.25));
            b.endIf(second);
            const a = b.merged(second, alpha_yes, alpha_no);
            b.color(b.vector(&.{ r, g, bl, a }));
        }
    });
    /// The shader the V3D's host tests hold to glslc's glslc_nested word
    /// for word: an `else if`, and an `if` and `else` in the true arm of
    /// a selection of no false arm (since 1.24).
    const Nested = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            const quarter = b.scalar(0.25);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const first = b.ifHolds(b.lessThan(x, quarter));
            const red_first = b.mul(y, b.scalar(2));
            b.otherwise(first);
            const second = b.ifHolds(b.lessThan(x, half));
            const green_second = b.sin(b.mul(z, b.scalar(3)));
            b.otherwise(second);
            const blue_third = b.add(w, b.scalar(0.125));
            b.endIf(second);
            const red_else = b.merged(second, half, x);
            const green_else = b.merged(second, green_second, y);
            const blue_else = b.merged(second, z, blue_third);
            b.endIf(first);
            const r = b.merged(first, red_first, red_else);
            const g = b.merged(first, y, green_else);
            const bl = b.merged(first, z, blue_else);
            const third = b.ifHolds(b.greaterThan(w, half));
            const fourth = b.ifHolds(b.greaterThan(y, half));
            const product = b.mul(x, y);
            b.otherwise(fourth);
            const power = b.exp2(y);
            b.endIf(fourth);
            const chosen = b.merged(fourth, product, power);
            const scaled = b.add(b.mul(chosen, half), quarter);
            b.endIf(third);
            const a = b.merged(third, scaled, z);
            b.color(b.vector(&.{ r, g, bl, a }));
        }
    });
    /// The shader the V3D's host tests hold to glslc's glslc_logic word for
    /// word: `x < 0.5 && y > 0.25` and `z < 0.25 || !(w < 0.75)`, each the
    /// condition of an `if` (since 1.25).
    const Bools = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            const quarter = b.scalar(0.25);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const first = b.ifHolds(b.both(b.lessThan(x, half), b.greaterThan(y, quarter)));
            const doubled = b.mul(z, b.scalar(2));
            b.endIf(first);
            const r = b.merged(first, doubled, x);
            const second = b.ifHolds(b.either(b.lessThan(z, quarter), b.not(b.lessThan(w, b.scalar(0.75)))));
            b.endIf(second);
            const g = b.merged(second, half, y);
            b.color(b.vector(&.{ r, g, z, w }));
        }
    });
    /// Selects of selects on one condition, and on one condition in both
    /// arms (nir_opt_algebraic.py:979-984), as the V3D's host tests have
    /// them (since 1.26).
    const Nests = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const lt = b.lessThan(x, half);
            const gt = b.greaterThan(y, half);
            const r = b.select(lt, b.select(lt, x, y), z);
            const g = b.select(lt, y, b.select(lt, z, w));
            const bl = b.select(lt, b.select(gt, z, x), b.select(gt, z, w));
            const a = b.select(lt, b.select(gt, w, y), b.select(gt, x, y));
            b.color(b.vector(&.{ r, g, bl, a }));
        }
    });
    /// A select of one float twice, selects in an arm that share the
    /// other arm's float, and two selects alike (nir_opt_algebraic.py:1936,
    /// :2512-2513, nir_opt_cse), as the host tests have them (since 1.26).
    const Joined = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const lt = b.lessThan(x, half);
            const gt = b.greaterThan(y, half);
            const r = b.select(lt, w, w);
            const g = b.select(lt, b.select(gt, y, z), z);
            const bl = b.select(lt, b.select(gt, z, x), z);
            const a = b.select(gt, b.select(lt, w, x), b.select(lt, w, x));
            b.color(b.vector(&.{ r, g, bl, a }));
        }
    });
    /// glslc_collapse's shader, which the V3D makes one selection on the
    /// iand of the two conditions (since 1.27).
    const Collapsed = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const outer = b.ifHolds(b.lessThan(x, half));
            const inner = b.ifHolds(b.lessThan(y, half));
            const sine = b.sin(b.mul(z, b.scalar(3)));
            b.endIf(inner);
            const red_inner = b.merged(inner, sine, x);
            b.endIf(outer);
            const r = b.merged(outer, red_inner, x);
            b.color(b.vector(&.{ r, y, z, w }));
        }
    });
    /// The colour the vertices carry times a tint in a uniform buffer,
    /// plus a colour in a dynamic one scaled by a float beside it
    /// (`Side.uniform_set`; since 1.28).
    const Uniformed = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const tinted = b.mul(b.input(0, .f32x4), b.uniform(0, 0, 16, .f32x4));
            b.color(b.add(tinted, b.scale(b.uniform(0, 1, 0, .f32x4), b.uniform(0, 1, 20, .f32x1))));
        }
    });
    /// What `nested_discard` computes, for the cores: the discard of both
    /// comparisons (since 1.27).
    const NestedDiscard = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const half = b.scalar(0.5);
            b.discardIf(b.both(b.lessThan(b.component(v, 1), half), b.lessThan(b.component(v, 0), half)));
            b.color(v);
        }
    });
    /// What `uniform_nested` computes, for the cores, and in its order:
    /// the mix as the V3D lowers one whose third is no constant, x plus
    /// t times y less x (since 1.29).
    const UniformNested = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const c = b.add(b.mul(v, b.uniform(0, 0, 32, .f32x4)), b.uniform(0, 0, 0, .f32x4));
            const rgb = b.vector(&.{ b.component(c, 0), b.component(c, 1), b.component(c, 2) });
            const tint = b.uniform(0, 0, 48, .f32x4);
            const toward = b.vector(&.{ b.component(tint, 0), b.component(tint, 1), b.component(tint, 2) });
            const amount = b.uniform(0, 0, 64, .f32x1);
            const mixed = b.add(rgb, b.mul(b.vector(&.{ amount, amount, amount }), b.sub(toward, rgb)));
            const last = b.uniform(0, 0, 80, .f32x4);
            const shifted = b.scale(b.vector(&.{ b.component(last, 0), b.component(last, 1), b.component(last, 2) }), b.uniform(0, 0, 28, .f32x1));
            const sum = b.add(mixed, shifted);
            b.color(b.vector(&.{ b.component(sum, 0), b.component(sum, 1), b.component(sum, 2), b.component(c, 3) }));
        }
    });
    /// What `storage_buffer` computes, for the cores, and in its order:
    /// the colour times the tint, times the scale, plus values[2]. A
    /// storage buffer's slot is a uniform buffer's to the cores, so the
    /// function reads it as one (since 1.32).
    const StorageRead = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const tinted = b.mul(v, b.uniform(0, 0, 0, .f32x4));
            b.color(b.add(b.scale(tinted, b.uniform(0, 0, 16, .f32x1)), b.uniform(0, 0, 64, .f32x4)));
        }
    });
    /// What `uniform_matrix` computes, for the cores: each row the last
    /// column times z, then the second times y and the first times x
    /// added on, as matrix_multiply sums them (since 1.29).
    const UniformMatrix = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const first = b.scale(b.uniform(0, 0, 0, .f32x3), x);
            const second = b.scale(b.uniform(0, 0, 16, .f32x3), y);
            const third = b.scale(b.uniform(0, 0, 32, .f32x3), z);
            const turned = b.add(first, b.add(second, third));
            const shift = b.uniform(0, 0, 48, .f32x4);
            const sum = b.add(turned, b.vector(&.{ b.component(shift, 0), b.component(shift, 1), b.component(shift, 2) }));
            b.color(b.vector(&.{ b.component(sum, 0), b.component(sum, 1), b.component(sum, 2), b.component(v, 3) }));
        }
    });
    /// What `uniform_matrices` computes, for the cores, column by column
    /// (since 1.29).
    const UniformMatrices = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const a0 = b.uniform(0, 0, 0, .f32x2);
            const a1 = b.uniform(0, 0, 16, .f32x2);
            const b0 = b.uniform(0, 0, 32, .f32x2);
            const b1 = b.uniform(0, 0, 48, .f32x2);
            const sum0 = b.add(a0, b0);
            const sum1 = b.add(a1, b1);
            const diff0 = b.sub(a0, b0);
            const diff1 = b.sub(a1, b1);
            // sum times the transpose of diff, whose column i is the two
            // columns' float i; then all of it times w.
            const prod0 = b.add(b.scale(sum0, b.component(diff0, 0)), b.scale(sum1, b.component(diff1, 0)));
            const prod1 = b.add(b.scale(sum0, b.component(diff0, 1)), b.scale(sum1, b.component(diff1, 1)));
            const p0 = b.scale(prod0, w);
            const p1 = b.scale(prod1, w);
            const p0x = b.component(p0, 0);
            const p0y = b.component(p0, 1);
            const p1x = b.component(p1, 0);
            // The vector times it: the transpose of it times the vector.
            const left = b.add(b.scale(b.vector(&.{ p0x, p1x }), x), b.scale(b.vector(&.{ p0y, b.component(p1, 1) }), y));
            const right = b.add(b.scale(b.neg(a0), z), b.scale(b.neg(a1), w));
            const both = b.add(left, right);
            const c0 = b.uniform(0, 0, 64, .f32x2);
            const c1 = b.uniform(0, 0, 80, .f32x2);
            const c2 = b.uniform(0, 0, 96, .f32x2);
            const cs = b.add(b.scale(c0, x), b.add(b.scale(c1, y), b.scale(c2, z)));
            // made[1] + prod[0], float by float; and the outer product's
            // column 1, float 0, is x times pad.w.
            const third = b.add(b.component(cs, 0), b.mul(b.add(w, p0y), b.add(z, p0x)));
            const pad = b.uniform(0, 0, 112, .f32x4);
            const fourth = b.add(b.add(p1x, b.component(pad, 0)), b.mul(x, b.component(pad, 3)));
            b.color(b.vector(&.{ b.component(both, 0), b.component(both, 1), third, fourth }));
        }
    });
    /// What `constant_matrix` computes, for the cores: the vector
    /// subtracted, then each row the last column times z, and the second
    /// times y and the first times x added on (since 1.30).
    const ConstantMatrix = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const rgb = b.vector(&.{ b.component(v, 0), b.component(v, 1), b.component(v, 2) });
            const d = b.sub(rgb, b.constantOf(.f32x3, .{ 0.90625, 0.84375, 0.46875, 0 }));
            const first = b.scale(b.constantOf(.f32x3, .{ -0.78125, -0.28125, -0.5625, 0 }), b.component(d, 0));
            const second = b.scale(b.constantOf(.f32x3, .{ -0.4375, -0.53125, -0.3125, 0 }), b.component(d, 1));
            const third = b.scale(b.constantOf(.f32x3, .{ -0.375, -0.71875, -0.8125, 0 }), b.component(d, 2));
            const turned = b.add(first, b.add(second, third));
            b.color(b.vector(&.{ b.component(turned, 0), b.component(turned, 1), b.component(turned, 2), b.component(v, 3) }));
        }
    });
    /// A selection the V3D keeps a branch, as Mesa does (since 1.39): its
    /// true arm thirteen sums and sines of the green, over
    /// nir_opt_peephole_select's limit, on the red's own condition, which
    /// differs from pixel to pixel; its false arm the blue times 0.3, no
    /// small immediate. Green and blue swap where the true arm is, which
    /// is a copy each way into each other's register, and 0.3 is read
    /// again past the merge.
    const Kept = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const half = b.scalar(0.5);
            const odd = b.scalar(0.3);
            const chosen = b.ifHolds(b.lessThan(x, half));
            var made = y;
            inline for (0..13) |_| made = b.sin(b.add(made, half));
            const yes = b.add(b.mul(made, half), half);
            b.otherwise(chosen);
            const no = b.mul(z, odd);
            b.endIf(chosen);
            const reds = b.merged(chosen, yes, no);
            const greens = b.merged(chosen, z, y);
            const blues = b.merged(chosen, y, z);
            b.color(b.vector(&.{ reds, greens, blues, b.add(b.mul(x, odd), b.scalar(0.6)) }));
        }
    });
    /// The same chain of the red on the pushed float at 16 being under a
    /// half, which is the same in every pixel of a draw, so a branch the
    /// V3D jumps whole (ntq_emit_uniform_if); its false arm the green
    /// times 0.3 (since 1.39).
    const KeptPushed = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const half = b.scalar(0.5);
            const chosen = b.ifHolds(b.lessThan(b.push(16, .f32x1), half));
            var made = x;
            inline for (0..13) |_| made = b.sin(b.add(made, half));
            const yes = b.add(b.mul(made, half), half);
            b.otherwise(chosen);
            const no = b.mul(y, b.scalar(0.3));
            b.endIf(chosen);
            const reds = b.merged(chosen, yes, no);
            b.color(b.vector(&.{ reds, y, x, b.scalar(1) }));
        }
    });
    /// Two selections the V3D keeps a branch, one in the other's true arm
    /// (since 1.71): the inner one for thirteen sums and sines of the
    /// alpha, on the green's own condition, under the outer's mask. Its
    /// arm scales a vector by three quarters of the green, made before
    /// both, which the inner false way brings to the red; the vector's
    /// first float is a quarter of the last sine, which comes to nearly 1
    /// whatever the alpha, so a product that read the first in place of
    /// the green's three quarters would be a quarter of what it is. The
    /// outer arm goes on past the inner merge, halving the alpha.
    const NestedKept = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const half = b.scalar(0.5);
            const s = b.mul(y, b.scalar(0.75));
            const before = b.vector(&.{ s, z, w, x });
            const passed = b.vector(&.{ y, z, w, b.scalar(1) });
            const outer = b.ifHolds(b.lessThan(x, half));
            const inner = b.ifHolds(b.lessThan(y, half));
            var made = w;
            inline for (0..13) |_| made = b.sin(b.add(made, half));
            const scaled = b.scale(b.vector(&.{ b.mul(made, b.scalar(0.25)), z, w, x }), s);
            b.endIf(inner);
            const chosen = b.merged(inner, scaled, before);
            const kept = b.vector(&.{ b.component(chosen, 0), b.component(chosen, 1), b.component(chosen, 2), b.mul(b.component(chosen, 3), half) });
            b.endIf(outer);
            b.color(b.merged(outer, kept, passed));
        }
    });
    /// Three bcsels in the arm of a selection the V3D keeps a branch, for
    /// thirteen sums and sines of the blue, each on the green being under
    /// a half: the green is what the red's phi brings the other way, so
    /// the first bcsel writes its register, and the two after it test the
    /// comparison's bool (since 1.71).
    const SelectsKept = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const half = b.scalar(0.5);
            const passed = b.vector(&.{ y, z, w, b.scalar(1) });
            const chosen = b.ifHolds(b.lessThan(x, half));
            var made = z;
            inline for (0..13) |_| made = b.sin(b.add(made, half));
            const t = b.add(b.mul(made, half), half);
            const below = b.lessThan(y, half);
            const picked = b.vector(&.{ b.select(below, t, w), b.select(below, w, z), b.select(below, x, t), b.scalar(1) });
            b.endIf(chosen);
            b.color(b.merged(chosen, picked, passed));
        }
    });
    /// A selection the V3D keeps a branch for thirteen sums and sines of
    /// the blue, all of another's true arm but for the block before it,
    /// which makes half the alpha: nir_opt_collapse_if makes the two one
    /// selection on the iand of the green's being under a half and the
    /// red's (since 1.72), and the alpha's phi is left a bcsel on the
    /// red's. The arm's red is the last sine times the blue, so a lane
    /// the branch took on the green's alone would show.
    const CollapsedKept = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const x = b.component(v, 0);
            const y = b.component(v, 1);
            const z = b.component(v, 2);
            const w = b.component(v, 3);
            const half = b.scalar(0.5);
            const passed = b.vector(&.{ x, y, z, w });
            const outer = b.ifHolds(b.lessThan(x, half));
            const halved = b.mul(w, half);
            const inner = b.ifHolds(b.lessThan(y, half));
            var made = z;
            inline for (0..13) |_| made = b.sin(b.add(made, half));
            const turned = b.vector(&.{ b.mul(made, z), x, y, w });
            b.endIf(inner);
            const chosen = b.merged(inner, turned, passed);
            b.endIf(outer);
            const colour = b.merged(outer, chosen, passed);
            const alpha = b.merged(outer, halved, w);
            b.color(b.vector(&.{ b.component(colour, 0), b.component(colour, 1), b.component(colour, 2), alpha }));
        }
    });
    /// What glslc's `for_loop` computes, its loop of four runs written out
    /// as the V3D unrolls it (nir_opt_loop_unroll's simple_unroll): each
    /// run's v.wzyx times i / 8, plus v / 16, added to the sum in turn
    /// (since 1.40).
    const Looped = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const turned = b.vector(&.{ b.component(v, 3), b.component(v, 2), b.component(v, 1), b.component(v, 0) });
            const sixteenth = b.scale(v, b.scalar(0.0625));
            var sum = b.constant(.{ 0, 0, 0, 0 });
            inline for (0..4) |i| sum = b.add(sum, b.add(b.scale(turned, b.scalar(@as(f32, i) * 0.125)), sixteenth));
            b.color(sum);
        }
    });
    /// What glslc's `do_while` computes: three runs of the sum halved,
    /// held to at least v.wzyx (since 1.40).
    const Until = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            const turned = b.vector(&.{ b.component(v, 3), b.component(v, 2), b.component(v, 1), b.component(v, 0) });
            var sum = v;
            inline for (0..3) |_| sum = b.max(b.scale(sum, b.scalar(0.5)), turned);
            b.color(sum);
        }
    });
    /// What glslc's `float_loop` computes, a float from 0 by a quarter
    /// while under 1: the most of v times each of 0, 0.25, 0.5 and 0.75,
    /// and of nothing (since 1.40).
    const Stepped = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const v = b.input(0, .f32x4);
            var sum = b.constant(.{ 0, 0, 0, 0 });
            inline for (0..4) |i| sum = b.max(sum, b.scale(v, b.scalar(@as(f32, i) * 0.25)));
            b.color(sum);
        }
    });
    /// Two textures, set 0's and set 1's (`Side.two_layout`): half the
    /// first at the coordinate plus half the second at it turned, each a
    /// unit of its own on the V3D (since 1.41).
    const TwoTextures = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const uv = b.input(0, .f32x2);
            const turned = b.vector(&.{ b.component(uv, 1), b.component(uv, 0) });
            const half = b.scalar(0.5);
            b.color(b.add(b.scale(b.sample(0, 0, uv), half), b.scale(b.sample(1, 0, turned), half)));
        }
    });
    /// What glslc's `four_samples` computes: the texture at the
    /// coordinate and at an eighth, a quarter and three eighths across,
    /// summed in turn, and a quarter of the sum (since 1.41).
    const FourSamples = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const uv = b.input(0, .f32x2);
            var sum = b.constant(.{ 0, 0, 0, 0 });
            inline for (0..4) |i| sum = b.add(sum, b.sample(0, 0, b.add(uv, b.constantOf(.f32x2, .{ @as(f32, i) * 0.125, 0, 0, 0 }))));
            b.color(b.scale(sum, b.scalar(0.25)));
        }
    });
    /// What glslc's `shipped_twice` computes: the texture at the
    /// coordinate, and where the coordinate's first is under a half its
    /// blue, green, red and alpha each times its red (since 1.50).
    const Twice = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            const uv = b.input(0, .f32x2);
            const taken = b.sample(0, 0, uv);
            const left = b.lessThan(b.component(uv, 0), b.scalar(0.5));
            const first = b.component(taken, 0);
            const x = b.select(left, b.mul(b.component(taken, 2), first), first);
            const y = b.select(left, b.mul(b.component(taken, 1), first), b.component(taken, 1));
            const z = b.select(left, b.mul(first, first), b.component(taken, 2));
            const w = b.select(left, b.mul(b.component(taken, 3), first), b.component(taken, 3));
            b.color(b.vector(&.{ x, y, z, w }));
        }
    });
    /// The texel one right and two up of where the coordinate falls, a
    /// ConstOffset of (1, -2) the V3D puts in P2's offset fields and the
    /// cores add to the texel (`texture.Point.offset`; since 1.45).
    const Offset = ir.Fragment(struct {
        pub fn body(b: *ir.Build) void {
            b.color(b.sampleOffset(0, 0, b.input(0, .f32x2), .{ 1, -2 }));
        }
    });
};

/// What `integers` computes, for the cores, and in its order: the colour
/// made integers, offset and held to 0 to 100, its green an unsigned
/// integer held to 100, and the integers of the push constants each
/// channel has added. `ir.Build` computes with floats alone, so this is a
/// function of its own; the QPU's FTOIZ and FTOUZ round towards zero, as
/// `@trunc` does, and its integer arithmetic wraps (since 1.33).
fn integersFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const pushed: [8]u32 = @bitCast(fragments.resources.push[0..32].*);
    var s: [4]i32 = undefined;
    for (&s, pushed[0..4]) |*each, word| each.* = @bitCast(word);
    const u = pushed[4..8].*;
    const sum = s[1] *% s[2] +% (s[3] >> @as(u5, @truncate(u[2] -% 2)));
    const r = if (sum < 0) 0 -% sum else sum;
    const g = (((u[0] >> 25) ^ u[1]) | (u[2] << 3)) & ~u[3];
    const b = (@max(s[1], s[2]) -% @min(s[1], s[2])) *% 5 +% @min(0 -% s[1], s[2]);
    var a: i32 = 0;
    if (s[1] < s[2]) a += 40;
    if (u[0] < u[1]) a += 32;
    if (s[2] >= s[1]) a += 20;
    if (u[0] > u[1]) a += 12;
    if (s[1] == s[2]) a += 8;
    if (u[0] != u[1]) a += 4;
    const most = (@max(u[0], u[1]) >> 27) +% (@min(u[0], u[1]) >> 2);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const w = @as(shader.Pixels, @splat(1)) / planes[0];
        inline for (0..4) |p| {
            var c: [4]i32 = undefined;
            inline for (&c, planes[1..]) |*each, over_w| each.* = std.math.clamp(towardZero(over_w[p] * w[p] * 255.0) +% s[0], 0, 100);
            const level = @min(unsignedTowardZero(planes[2][p] * w[p] * 255.0), 100);
            const r_byte = byteOf(c[0] +% r);
            const g_byte = byteOf(@bitCast(level +% g));
            const b_byte = byteOf(c[2] +% b);
            const a_byte = byteOf(c[3] +% a +% @as(i32, @bitCast(most)));
            out[p] = a_byte << 24 | r_byte << 16 | g_byte << 8 | b_byte;
        }
    }
}

/// A float made a signed integer as FTOIZ makes it, and as the cores can
/// without a fault: towards zero, held to the integers, a NaN 0.
fn towardZero(x: f32) i32 {
    if (std.math.isNan(x)) return 0;
    return @intFromFloat(@trunc(@min(@max(x, -2147483648.0), 2147483520.0)));
}

/// The same unsigned, as FTOUZ: a negative float 0.
fn unsignedTowardZero(x: f32) u32 {
    if (std.math.isNan(x)) return 0;
    return @intFromFloat(@trunc(@min(@max(x, 0.0), 4294967040.0)));
}

/// An integer as the channel the tile buffer holds of it, 0 to 255.
fn byteOf(value: i32) u32 {
    return @intCast(std.math.clamp(value, 0, 255));
}

/// What `indexed` computes, for the cores, and in its order: the colour
/// times the uniform buffer's row `which` + 3, times the storage
/// buffer's tint's float `which`, plus its triple `which`'s b times its
/// scale `other` + 1, plus its triple `other` + 1's c, `which` and
/// `other` the push constants'. `ir.Build` reads a block at constant
/// offsets alone, so this is a function of its own; the storage buffer's
/// slot a uniform buffer's to it as to `Shipped.StorageRead` (since
/// 1.34).
fn indexedFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const pushed: [2]i32 = @bitCast(fragments.resources.push[0..8].*);
    const block = fragments.resources.buffer([32]f32, 0, 0) orelse return;
    const storage = fragments.resources.buffer([32]f32, 0, 1) orelse return;
    // An index past the buffers' 128 bytes is the program's fault, on
    // the V3D as on the cores, which read none past them.
    if (pushed[0] < 0 or pushed[0] > 1 or pushed[1] != 0) return;
    const which: usize = @intCast(pushed[0]);
    const other: usize = @intCast(pushed[1]);
    const row = block[4 * (which + 3) ..][0..4].*;
    const w = storage[which];
    const middle = storage[8 + 12 * which + 4 ..][0..4].*;
    const k = storage[4 + other + 1];
    const last = storage[8 + 12 * (other + 1) + 8 ..][0..4].*;
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| {
            const v = planes[1 + c] * over;
            const value = v * @as(shader.Pixels, @splat(row[c])) * @as(shader.Pixels, @splat(w)) + @as(shader.Pixels, @splat(middle[c] * k)) + @as(shader.Pixels, @splat(last[c]));
            channel.* = channelOf(value);
        }
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `lanes` computes, for the cores, and in its order: the colour
/// times the uniform buffer's row i + 3, times the storage buffer's
/// scale j, plus its triple i's b times a quarter, i the red times 1.5
/// and j the alpha plus a half, each made an integer towards zero, pixel
/// by pixel. Over the shipped geometry the red is 0.15 to 0.9 and the
/// alpha 1, so i is 0 or 1 and j 1; an index out of those is held to
/// them, so that the cores read none past the buffers' 128 bytes
/// (since 1.35).
fn lanesFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const block = fragments.resources.buffer([32]f32, 0, 0) orelse return;
    const storage = fragments.resources.buffer([32]f32, 0, 1) orelse return;
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        const by_red = v[0] * @as(shader.Pixels, @splat(1.5));
        const by_alpha = v[3] + @as(shader.Pixels, @splat(0.5));
        var row: [4]shader.Pixels = undefined;
        var middle: [4]shader.Pixels = undefined;
        var k: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const i: usize = @intCast(std.math.clamp(towardZero(by_red[p]), 0, 1));
            const j: usize = @intCast(std.math.clamp(towardZero(by_alpha[p]), 0, 2));
            for (0..4) |c| {
                row[c][p] = block[4 * (i + 3) + c];
                middle[c][p] = storage[8 + 12 * i + 4 + c];
            }
            k[p] = storage[4 + j];
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| {
            const value = v[c] * row[c] * k + middle[c] * @as(shader.Pixels, @splat(0.25));
            channel.* = channelOf(value);
        }
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `scratch_slots` computes, for the cores: of eight floats 0 to
/// 0.875 an eighth apart, the one the red times 7.99 made an integer
/// gives stored the blue, and the colour the floats the green gives, the
/// red's, 7 less the green's and the fourth (since 1.42).
fn scratchFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        const by_red = v[0] * @as(shader.Pixels, @splat(7.99));
        const by_green = v[1] * @as(shader.Pixels, @splat(7.99));
        var picked: [4]shader.Pixels = undefined;
        inline for (0..4) |p| {
            var slots: [8]f32 = undefined;
            for (&slots, 0..) |*slot, k| slot.* = @as(f32, @floatFromInt(k)) * 0.125;
            // An index past the eight is the program's fault, on the V3D
            // as on the cores: the colour's floats are 0 to 1, and it is
            // none.
            const i: usize = @intCast(std.math.clamp(towardZero(by_red[p]), 0, 7));
            const j: usize = @intCast(std.math.clamp(towardZero(by_green[p]), 0, 7));
            slots[i] = v[2][p];
            picked[0][p] = slots[j];
            picked[1][p] = slots[i];
            picked[2][p] = slots[7 - j];
            picked[3][p] = slots[3];
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `tree_pair` computes, for the cores: of two vec2s, the red's and
/// the green's and the blue's and the alpha's, the y of the one the red
/// times 1.99 made an integer gives stored half the alpha, and the colour
/// the x of the one the green gives, both ys, and 1 for the first (since
/// 1.43).
fn treesFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        const by_red = v[0] * @as(shader.Pixels, @splat(1.99));
        const by_green = v[1] * @as(shader.Pixels, @splat(1.99));
        var picked: [4]shader.Pixels = undefined;
        inline for (0..4) |p| {
            var two = [2][2]f32{ .{ v[0][p], v[1][p] }, .{ v[2][p], v[3][p] } };
            // An index past the two is the program's fault: the colour's
            // floats are 0 to 1, and it is none. Below 1 is the first, as
            // the V3D's tree has it.
            const i: usize = if (towardZero(by_red[p]) < 1) 0 else 1;
            const j: usize = if (towardZero(by_green[p]) < 1) 0 else 1;
            two[i][1] = v[3][p] * 0.5;
            picked[0][p] = two[j][0];
            picked[1][p] = two[0][1];
            picked[2][p] = two[1][1];
            picked[3][p] = if (i == 0) 1.0 else 0.0;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_outputs` computes, for the cores: where the colour's red
/// is below 0.5 its green, its blue times its alpha, 0.25 and 1, else
/// half of it but the blue; then the alpha times 0.75 and an eighth more
/// (since 1.70).
fn outputsFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var chosen: [4]shader.Pixels = undefined;
        inline for (0..4) |p| {
            const o: [4]f32 = if (v[0][p] < 0.5)
                .{ v[1][p], v[2][p] * v[3][p], 0.25, 1 }
            else
                .{ v[0][p] * 0.5, v[1][p] * 0.5, v[2][p], v[3][p] * 0.5 };
            chosen[0][p] = o[0];
            chosen[1][p] = o[1];
            chosen[2][p] = o[2];
            chosen[3][p] = o[3] * 0.75 + 0.125;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(chosen[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_layers`, `shipped_cube` and `shipped_volume` compute,
/// for the cores: the texture bound at set 0, binding 0, read through the
/// sampler beside it at the three floats of varying 0, as the fixed forms
/// `texture_array_sampled`, `texture_cube_sampled` and
/// `texture_3d_sampled` read it (since 1.44); and what `shipped_cubes`
/// does, at the four of it, as `texture_cube_array_sampled` (since
/// 1.83).
fn layeredFragment(comptime kind: shader.FixedKind) shader.FragmentFn {
    return &struct {
        fn run(fragments: *const shader.Fragments) callconv(.c) void {
            shader.layeredBy(kind, fragments, fragments.resources.sampled(0, 0, 0), fragments.resources.samplerOf(0, 0, 0));
        }
    }.run;
}

/// What `shipped_lod` and `shipped_bias` compute, for the cores: the
/// texture bound at set 0, binding 0, through the sampler beside it, at
/// the two floats of varying 0 - at the level three times the first, or
/// at the level the quad's steps give biased by the second times a
/// quarter less one. A level is the steps that make it, 2^L texels a
/// pixel along both axes, so that `texture.levelOf` finds L, the
/// sampler's bias and clamp then put over it as over any; a bias scales
/// the quad's own steps by 2^B, which adds B to the level they give
/// (since 1.45).
fn levelledFragment(comptime biased: bool) shader.FragmentFn {
    return &struct {
        fn run(fragments: *const shader.Fragments) callconv(.c) void {
            const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
            const with = fragments.resources.samplerOf(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
            @setRuntimeSafety(false);
            const across: f32 = @floatFromInt(given.width(0));
            const down: f32 = @floatFromInt(given.height(0));
            var rows = shader.Rows(3).of(fragments);
            for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
                const row = rows.at(quad);
                const w = @as(shader.Pixels, @splat(1)) / row[0];
                const us: [4]f32 = row[1] * w;
                const vs: [4]f32 = row[2] * w;
                var colors: [4]u32 = @splat(0);
                for (&colors, 0..) |*color, i| {
                    if (quad.covered >> @intCast(i) & 1 == 0) continue;
                    var point = facet.texture.Point{ .u = us[i], .v = vs[i] };
                    if (biased) {
                        const scale = @exp2(vs[i] * 0.25 - 1.0);
                        point.du_dx = (us[1] - us[0]) * scale;
                        point.dv_dx = (vs[1] - vs[0]) * scale;
                        point.du_dy = (us[2] - us[0]) * scale;
                        point.dv_dy = (vs[2] - vs[0]) * scale;
                    } else {
                        const texels = @exp2(us[i] * 3.0);
                        point.du_dx = texels / across;
                        point.dv_dy = texels / down;
                    }
                    color.* = facet.texture.sampleBy(given, with, 0, point);
                }
                out.* = colors;
            }
        }
    }.run;
}

/// What `shipped_size`, `shipped_size_layers` and `shipped_size_volume`
/// compute, for the cores: the sides of the texture bound at set 0,
/// binding 0 at the level the first float of varying 0 times 4 (times 3
/// for the array, and a half for the 3D texture, which is 0) makes an
/// integer towards zero, each its level 0 side shifted right by the level and at least
/// 1, as textureSize gives it; and its layers, a 3D texture's slices,
/// and its levels (since 1.46).
fn sizedFragment(comptime view: Through.View) shader.FragmentFn {
    return &struct {
        fn run(fragments: *const shader.Fragments) callconv(.c) void {
            const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
            @setRuntimeSafety(false);
            const levels: f32 = @floatFromInt(given.levels);
            const layers: f32 = @floatFromInt(given.layer_count);
            var rows = shader.Rows(3).of(fragments);
            for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
                const row = rows.at(quad);
                const us = row[1] * (@as(shader.Pixels, @splat(1)) / row[0]);
                var made: [4]shader.Pixels = undefined;
                inline for (0..4) |i| {
                    const by: f32 = switch (view) {
                        .texture => 4.0,
                        .array => 3.0,
                        else => 0.5,
                    };
                    const level: u5 = @intCast(std.math.clamp(towardZero(us[i] * by), 0, 31));
                    const across: f32 = @floatFromInt(@max(given.width(0) >> level, 1));
                    const down: f32 = @floatFromInt(@max(given.height(0) >> level, 1));
                    const color: [4]f32 = switch (view) {
                        .texture => .{ across / 64.0, down / 64.0, levels / 8.0, 1.0 },
                        .array => .{ across / 32.0, down / 32.0, layers / 8.0, levels / 4.0 },
                        else => .{ across / 16.0, down / 16.0, layers / 16.0, levels / 4.0 },
                    };
                    inline for (0..4) |c| made[c][i] = color[c];
                }
                var bytes: [4]@Vector(4, u32) = undefined;
                inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
                out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
            }
        }
    }.run;
}

/// What the shipped fetches compute, for the cores: the texel of `layer`
/// of the texture bound at set 0, binding 0 at `level`, at the place the
/// two floats of varying 0 times `across` make integers towards zero,
/// `moved` away - as texelFetch reads it, through no sampler and no
/// filter (since 1.47).
fn fetchedFragment(comptime across: f32, comptime level: u32, comptime layer: u32, comptime moved: [2]i32) shader.FragmentFn {
    return &struct {
        fn run(fragments: *const shader.Fragments) callconv(.c) void {
            const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
            @setRuntimeSafety(false);
            var rows = shader.Rows(3).of(fragments);
            for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
                const row = rows.at(quad);
                const w = @as(shader.Pixels, @splat(1)) / row[0];
                const us: [4]f32 = row[1] * w;
                const vs: [4]f32 = row[2] * w;
                var colors: [4]u32 = undefined;
                for (&colors, us, vs) |*color, u, v| {
                    const x: u32 = @bitCast(towardZero(u * across) + moved[0]);
                    const y: u32 = @bitCast(towardZero(v * across) + moved[1]);
                    color.* = given.colorAt(layer, level, x, y);
                }
                out.* = colors;
            }
        }
    }.run;
}

/// What `shipped_fetch_four` computes, for the cores: the texel of the
/// image of four samples bound at set 0, binding 0 at the place the two
/// floats of varying 0 times the picture's 640 x 360 make integers
/// towards zero, and of that texel the sample the first float times 8
/// made an integer, its two lowest bits, says - a band of the quad for
/// each sample, twice across - as texelFetch reads one of a sampler2DMS,
/// through no sampler (`Texture.sampleOf`; since 1.73).
fn fourFetchedFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(3).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const row = rows.at(quad);
        const w = @as(shader.Pixels, @splat(1)) / row[0];
        const us: [4]f32 = row[1] * w;
        const vs: [4]f32 = row[2] * w;
        var colors: [4]u32 = undefined;
        for (&colors, us, vs) |*color, u, v| {
            const x: u32 = @bitCast(towardZero(u * 640.0));
            const y: u32 = @bitCast(towardZero(v * 360.0));
            const band: u32 = @as(u32, @bitCast(towardZero(u * 8.0))) & 3;
            color.* = given.sampleOf(band).colorAt(0, 0, x, y);
        }
        out.* = colors;
    }
}

/// What `shipped_subpass` computes, for the cores: the pixel of the input
/// attachment bound at set 0, binding 0 at the fragment's own place, its
/// red and blue the other way round, three quarters of it and a quarter of
/// the colour as it is interpolated - a subpassLoad, which reads what an
/// earlier subpass drew there (`shader.Fragments.input`; since 1.75).
fn subpassFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const from = fragments.input(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var made: [4]shader.Pixels = undefined;
        inline for (&made, 0..) |*each, c| each.* = planes[1 + c] * over * @as(shader.Pixels, @splat(0.25));
        inline for (0..4) |i| {
            const x = fragments.x + @as(u32, quad.x) + @as(u32, i & 1);
            const y = fragments.y + @as(u32, quad.y) + @as(u32, i >> 1);
            const texel = from.colorAt(x, y);
            // Its blue, green, red and alpha, 0xAARRGGBB's bytes from the
            // lowest.
            const read = [4]u32{ texel & 0xFF, texel >> 8 & 0xFF, texel >> 16 & 0xFF, texel >> 24 };
            inline for (&made, read) |*each, part| each.*[i] += @as(f32, @floatFromInt(part)) / 255.0 * 0.75;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// The side of "shipped whole numbers"' three textures (since 1.90).
const whole_side = 16;

/// What texel (`x`, `y`) of "shipped whole numbers"' texture `which`
/// holds: R8G8B8A8_UINT's four bytes, R16G16B16A16_SINT's four numbers
/// of 16 bits, R32_UINT's word, little end first. The word's top half is
/// above 16 bits, which a return of 16 bits would lose, and the signed
/// green below 0 (since 1.90).
fn wholeTexel(which: usize, x: u32, y: u32, into: []u8) usize {
    switch (which) {
        0 => {
            into[0..4].* = .{ @truncate(x * 16 + y), @truncate(255 - x), @truncate(y * 3), @truncate(255 - y * 8) };
            return 4;
        },
        1 => {
            const four = [4]i16{ @intCast(@as(i32, @intCast(x)) * 100 - 700), @intCast(1000 - @as(i32, @intCast(x * 2048 + y * 128))), @intCast(y * 7), -1 };
            for (four, 0..) |number, c| std.mem.writeInt(i16, into[c * 2 ..][0..2], number, .little);
            return 8;
        },
        else => {
            std.mem.writeInt(u32, into[0..4], (x * 16 + y) << 24 | y << 20 | 0x5A5A5, .little);
            return 4;
        },
    }
}

/// The formats of "shipped extended stored"'s five images: of
/// StorageImageExtendedFormats, each kept as it lies by the V3D (facet
/// 1.248; since 1.97).
const extended_formats = [5]facet.Format{ .r8_unorm, .b10g11r11_ufloat_pack32, .r8g8_uint, .r16_sint, .r32g32_uint };

/// A float of no sign of five bits of exponent, biased by 15, and `bits`
/// of mantissa, of one whose mantissa it holds exactly and whose
/// exponent is one of its normal ones: B10G11R11's 11 and 10 bits of
/// `extendedTexel` (since 1.97).
fn smallFloatBits(value: f32, comptime bits: u5) u32 {
    const word: u32 = @bitCast(value);
    // The bias of 15 added before the f32's 127 is taken: below 1 the
    // exponent's field is under 127.
    return ((word >> 23) + 15 - 127) << bits | (word >> (23 - bits) & ((@as(u32, 1) << bits) - 1));
}

/// What texel (`x`, `y`) of "shipped extended stored"'s image `which`
/// holds, little end first: R8_UNORM's byte, B10G11R11's floats of 11,
/// 11 and 10 bits, each a fraction its bits hold and its half too,
/// R8G8_UINT's two bytes, R16_SINT's number, below 0 and above, odd and
/// even, and R32G32_UINT's two words (since 1.97).
fn extendedTexel(which: usize, x: u32, y: u32, into: []u8) usize {
    switch (which) {
        0 => {
            into[0] = @truncate(x * 16 + y);
            return 1;
        },
        1 => {
            const first: f32 = @as(f32, @floatFromInt(x + 1)) / 16;
            const second: f32 = @as(f32, @floatFromInt(y + 1)) / 32;
            const third: f32 = @as(f32, @floatFromInt(x + y + 2)) / 64;
            std.mem.writeInt(u32, into[0..4], smallFloatBits(first, 6) | smallFloatBits(second, 6) << 11 | smallFloatBits(third, 5) << 22, .little);
            return 4;
        },
        2 => {
            into[0..2].* = .{ @truncate(x * 16 + y), @truncate(255 - x * 8 - y) };
            return 2;
        },
        3 => {
            const number: i16 = @intCast(@as(i32, @intCast(x * 1001)) - @as(i32, @intCast(y * 301)) - 4001);
            std.mem.writeInt(i16, into[0..2], number, .little);
            return 2;
        },
        else => {
            std.mem.writeInt(u32, into[0..4], (x * 16 + y) << 24 | (0x00AB_CDEF ^ y), .little);
            std.mem.writeInt(u32, into[4..8], 0xFFFF_0000 - x * 0x1_0001, .little);
            return 8;
        },
    }
}

/// What `shipped_extended_stored` computes, for the cores: each texel of
/// the group of 8x8 in the five storage images at set 0, bindings 0 to
/// 4, read and written back changed: the R8_UNORM's red taken from 1,
/// the B10G11R11's red and green swapped and all three halved, the
/// R8G8_UINT's two swapped and each taken from 255, the R16_SINT's number
/// shifted down one by its sign, and the R32G32_UINT's two swapped, each
/// with bits flipped (`Texture.partsAt`, `setParts`, `wholesAt`,
/// `setWholes`; since 1.97).
fn extendedStored(groups: *const shader.Groups) callconv(.c) void {
    var images: [5]*facet.texture.Texture = undefined;
    for (&images, 0..) |*image, k| image.* = groups.resources.written(0, @intCast(k), 0) orelse return;
    for (0..stored_group) |j| for (0..stored_group) |i| {
        const x = groups.group[0] * stored_group + @as(u32, @intCast(i));
        const y = groups.group[1] * stored_group + @as(u32, @intCast(j));
        const reds = images[0].partsAt(0, 0, x, y);
        images[0].setParts(0, 0, x, y, .{ 1 - reds[0], 1 - reds[1], 1 - reds[2], 1 - reds[3] });
        const small = images[1].partsAt(0, 0, x, y);
        images[1].setParts(0, 0, x, y, .{ small[1] * 0.5, small[0] * 0.5, small[2] * 0.5, 0 });
        const pair = images[2].wholesAt(0, 0, x, y);
        images[2].setWholes(0, 0, x, y, .{ 255 - pair[1], 255 - pair[0], 255 - pair[2], 255 - pair[3] });
        const number = images[3].wholesAt(0, 0, x, y);
        images[3].setWholes(0, 0, x, y, .{ number[0] >> 1, number[1] >> 1, number[2] >> 1, number[3] >> 1 });
        const two = images[4].wholesAt(0, 0, x, y);
        images[4].setWholes(0, 0, x, y, .{ two[1] ^ 0x8000_0001, two[0] ^ 0x00FF_00FF, two[2], two[3] });
    };
}

/// What `shipped_extended_numbers` computes, for the cores: the five
/// textures at set 0, bindings 0 to 4, at the texel the two floats of
/// varying 0 times `whole_side` make integers towards zero. Red is the
/// R8_UNORM's red, green half the B10G11R11's red and its green, blue its
/// blue twice, and alpha a byte of every number of the other three, XORed
/// together, of 256 (since 1.97).
fn extendedNumbersFragment(fragments: *const shader.Fragments) callconv(.c) void {
    var textures: [5]*const facet.texture.Texture = undefined;
    for (&textures, 0..) |*each, k| each.* = fragments.resources.sampled(0, @intCast(k), 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(3).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const row = rows.at(quad);
        const w = @as(shader.Pixels, @splat(1)) / row[0];
        const us: [4]f32 = row[1] * w;
        const vs: [4]f32 = row[2] * w;
        var made: [4]shader.Pixels = undefined;
        inline for (0..4) |i| {
            const x: u32 = @intCast(std.math.clamp(towardZero(us[i] * whole_side), 0, whole_side - 1));
            const y: u32 = @intCast(std.math.clamp(towardZero(vs[i] * whole_side), 0, whole_side - 1));
            const small = textures[1].partsAt(0, 0, x, y);
            const pair = textures[2].wholesAt(0, 0, x, y);
            const number: u32 = @bitCast(@as(i32, @truncate(textures[3].wholesAt(0, 0, x, y)[0])));
            const two = textures[4].wholesAt(0, 0, x, y);
            const first: u32 = @truncate(@as(u64, @bitCast(two[0])));
            const second: u32 = @truncate(@as(u64, @bitCast(two[1])));
            const mixed = @as(u32, @intCast(pair[0])) ^ @as(u32, @intCast(pair[1])) << 8 ^ number ^ first ^ second ^ first >> 16 ^ second >> 16;
            made[0][i] = textures[0].partsAt(0, 0, x, y)[0];
            made[1][i] = small[0] * 0.5 + small[1];
            made[2][i] = small[2] * 2.0;
            made[3][i] = @as(f32, @floatFromInt((mixed ^ mixed >> 8) & 0xFF)) / 256.0;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_whole_stored` computes, for the cores: each texel of
/// the group of 8x8 in the three storage images at set 0, bindings 0 to
/// 2, read and written back changed: the R8G8B8A8_UINT's four bytes
/// reversed and each taken from 255, the R16G16B16A16_SINT's four
/// numbers shifted down two by their sign, which a load that did not
/// extend the sign would lose where they are below 0, and the R32_UINT's
/// word with its top half flipped (`Texture.wholesAt`, `setWholes`;
/// since 1.96).
fn wholeStored(groups: *const shader.Groups) callconv(.c) void {
    const bytes = groups.resources.written(0, 0, 0) orelse return;
    const halves = groups.resources.written(0, 1, 0) orelse return;
    const word = groups.resources.written(0, 2, 0) orelse return;
    for (0..stored_group) |j| for (0..stored_group) |i| {
        const x = groups.group[0] * stored_group + @as(u32, @intCast(i));
        const y = groups.group[1] * stored_group + @as(u32, @intCast(j));
        const b = bytes.wholesAt(0, 0, x, y);
        bytes.setWholes(0, 0, x, y, .{ 255 - b[3], 255 - b[2], 255 - b[1], 255 - b[0] });
        const h = halves.wholesAt(0, 0, x, y);
        halves.setWholes(0, 0, x, y, .{ h[0] >> 2, h[1] >> 2, h[2] >> 2, h[3] >> 2 });
        const w = word.wholesAt(0, 0, x, y);
        word.setWholes(0, 0, x, y, .{ w[0] ^ 0xFFFF_0000, w[1], w[2], w[3] });
    };
}

/// What `shipped_whole_numbers` computes, for the cores: the numbers of
/// the three textures bound at set 0, bindings 0 to 2, at the texel the
/// two floats of varying 0 times `whole_side` make integers towards
/// zero, as the nearest sampler and texelFetch both find it there, each
/// made the fraction the program makes of it (`Texture.wholesAt`; since
/// 1.90).
fn wholeNumbersFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const four_bytes = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    const signed_halves = fragments.resources.sampled(0, 1, 0) orelse return shader.fill(fragments, shader.missing);
    const one_word = fragments.resources.sampled(0, 2, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(3).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const row = rows.at(quad);
        const w = @as(shader.Pixels, @splat(1)) / row[0];
        const us: [4]f32 = row[1] * w;
        const vs: [4]f32 = row[2] * w;
        var made: [4]shader.Pixels = undefined;
        inline for (0..4) |i| {
            const x: u32 = @intCast(std.math.clamp(towardZero(us[i] * whole_side), 0, whole_side - 1));
            const y: u32 = @intCast(std.math.clamp(towardZero(vs[i] * whole_side), 0, whole_side - 1));
            const b = four_bytes.wholesAt(0, 0, x, y);
            const h = signed_halves.wholesAt(0, 0, x, y);
            const word = one_word.wholesAt(0, 0, x, y)[0];
            made[0][i] = @as(f32, @floatFromInt(b[0])) / 256.0;
            made[1][i] = @as(f32, @floatFromInt(h[1] + 32768)) / 65536.0;
            made[2][i] = @as(f32, @floatFromInt(word >> 16)) / 65536.0;
            made[3][i] = @as(f32, @floatFromInt(b[3])) / 256.0;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// The number "shipped whole own" clears its attachment to: its top bit
/// and its lowest, so that three times it carries past 32 bits (since
/// 1.91).
const whole_own_clear: u32 = 0x4000_0001;

/// The whole number of the R32_UINT at the pixel, as `subpassLoad` of a
/// `usubpassInput` reads it.
fn wholeOwnAt(from: *const shader.Attachment, x: u32, y: u32) u32 {
    return @truncate(@as(u64, @bitCast(from.intAt(x, y)[0])));
}

/// What `shipped_whole_own` computes, for the cores: the number the
/// subpass's own attachment holds at the pixel three times over, and five
/// times the pixel's x and seven times its y added, each carried past 32
/// bits as GLSL's uint is, written as the four whole numbers of a uvec4
/// (since 1.91).
fn wholeOwnFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const values = fragments.valuesOf(0);
    const from = fragments.input(0, 0, 0);
    for (fragments.quads[0..fragments.count], 0..) |quad, k| {
        inline for (0..4) |i| {
            const x = fragments.x + @as(u32, quad.x) + @as(u32, i & 1);
            const y = fragments.y + @as(u32, quad.y) + @as(u32, i >> 1);
            const v = if (from) |attachment| wholeOwnAt(attachment, x, y) else 0;
            values[k][i] = .{ v *% 3 +% x *% 5 +% y *% 7, 0, 0, 1 };
        }
    }
}

/// What `shipped_whole_shown` computes, for the cores: the number's low
/// byte red, its next green and its top one blue.
fn wholeShownFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const from = fragments.input(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        var made: @Vector(4, u32) = undefined;
        inline for (0..4) |i| {
            const x = fragments.x + @as(u32, quad.x) + @as(u32, i & 1);
            const y = fragments.y + @as(u32, quad.y) + @as(u32, i >> 1);
            const v = wholeOwnAt(from, x, y);
            made[i] = 0xFF00_0000 | (v & 0xFF) << 16 | (v >> 8 & 0xFF) << 8 | v >> 24;
        }
        out.* = made;
    }
}

/// Where "shipped placed" keeps its six vec4s in `Side.uniforms`, and how
/// many bytes (since 1.92).
const placed_offset = 128;
const placed_bytes = 6 * 16;

/// What `shipped_placed_vertex` computes, for the cores: each vertex's
/// place, as `placeVertex` gives it, and at its vertex index in the
/// storage buffer half its x and y plus a half, its z and 1 (since 1.92).
fn placedVertex(vertices: *const shader.Vertices) callconv(.c) void {
    const placed = vertices.resources.storage([4]f32, 0, 0);
    for (0..vertices.count) |k| {
        const p = vertices.input(@intCast(k), 0);
        if (placed) |into| {
            const index = vertices.first_vertex + @as(u32, @intCast(k));
            if (index < into.len) into[index] = .{ p[0] * 0.5 + 0.5, p[1] * 0.5 + 0.5, p[2], 1 };
        }
        vertices.output(@intCast(k))[0..4].* = place(vertices, k);
    }
}

/// What `shipped_plain` computes, for the cores: one colour.
fn plainFragment(fragments: *const shader.Fragments) callconv(.c) void {
    shader.fill(fragments, 0xFF40_80BF);
}

/// What `shipped_placed_shown` computes, for the cores: half of the vec4
/// the pixel's x over 16 picks of the first four, and half of the one
/// its y over 16 picks of the last two.
fn placedShownFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const placed = fragments.resources.storage([4]f32, 0, 0) orelse return shader.fill(fragments, shader.missing);
    if (placed.len < 6) return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        var made: [4]shader.Pixels = undefined;
        inline for (0..4) |i| {
            const x = (fragments.x + @as(u32, quad.x) + @as(u32, i & 1)) >> 4;
            const y = (fragments.y + @as(u32, quad.y) + @as(u32, i >> 1)) >> 4;
            const a = placed[x & 3];
            const b = placed[4 + (y & 1)];
            inline for (0..4) |c| made[c][i] = a[c] * 0.5 + b[c] * 0.5;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// A colour of 0xAARRGGBB, its channels 0 to 1, red first, as a sampled
/// texel of eight bits a channel reads into a program (since 1.95).
fn partsOfColor(color: u32) [4]f32 {
    const shifts = [4]u5{ 16, 8, 0, 24 };
    var made: [4]f32 = undefined;
    for (&made, shifts) |*part, shift| part.* = @as(f32, @floatFromInt((color >> shift) & 0xFF)) / 255;
    return made;
}

/// What `shipped_vertex_texture` computes, for the cores: each vertex's
/// place, as `place` gives it, and the texel the combined image sampler
/// at set 0 binding 0 has at half its x and y plus a half, of the first
/// level, as the words' textureLod reads it (since 1.95).
fn vertexTextureVertex(vertices: *const shader.Vertices) callconv(.c) void {
    const given = vertices.resources.sampled(0, 0, 0);
    const with = vertices.resources.samplerOf(0, 0, 0);
    for (0..vertices.count) |k| {
        const p = vertices.input(@intCast(k), 0);
        var color: [4]f32 = @splat(0);
        if (given != null and with != null) {
            const texel = facet.texture.sampleBy(given.?, with.?, 0, .{ .u = p[0] * 0.5 + 0.5, .v = p[1] * 0.5 + 0.5 });
            color = partsOfColor(texel);
        }
        vertices.output(@intCast(k))[0..8].* = place(vertices, k) ++ color;
    }
}

/// A texel's column or row from a place, cut toward 0 as SPIR-V's
/// OpConvertFToS cuts it; 0 for one before the first.
fn texelOf(coordinate: f32) u32 {
    return if (coordinate > 0) @intFromFloat(coordinate) else 0;
}

/// What `shipped_vertex_image` computes, for the cores: each vertex's
/// place, and the texel the storage image at set 0 binding 0 holds at 64
/// times half its x and y plus a half, which the words' imageLoad reads;
/// and at its vertex index in the first row it stores half its x and y
/// plus a half, its z and 1, which the words' imageStore writes. The
/// quad's vertices load from rows 8 and 56 and store into row 0, so no
/// vertex reads what another writes (since 1.95).
fn vertexImageVertex(vertices: *const shader.Vertices) callconv(.c) void {
    const image = vertices.resources.written(0, 0, 0);
    for (0..vertices.count) |k| {
        const p = vertices.input(@intCast(k), 0);
        const u = p[0] * 0.5 + 0.5;
        const v = p[1] * 0.5 + 0.5;
        var color: [4]f32 = @splat(0);
        if (image) |into| {
            color = into.partsAt(0, 0, texelOf(u * 64), texelOf(v * 64));
            into.setParts(0, 0, vertices.first_vertex + @as(u32, @intCast(k)), 0, .{ u, v, p[2], 1 });
        }
        vertices.output(@intCast(k))[0..8].* = place(vertices, k) ++ color;
    }
}

/// What `shipped_stencil_input` computes, for the cores: the stencil the
/// input attachment holds at the pixel, the whole number of the plane a
/// view of that aspect reads (`shader.Attachment.intAt`), its bit 0 as
/// red, bit 1 as green, the rest a quarter each as blue and 1 as alpha,
/// three to one with the colour as `subpassFragment` mixes (since 1.88).
fn stencilInputFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const from = fragments.input(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var made: [4]shader.Pixels = undefined;
        inline for (&made, 0..) |*each, c| each.* = planes[1 + c] * over * @as(shader.Pixels, @splat(0.25));
        made[3] += @splat(0.75);
        inline for (0..4) |i| {
            const x = fragments.x + @as(u32, quad.x) + @as(u32, i & 1);
            const y = fragments.y + @as(u32, quad.y) + @as(u32, i >> 1);
            const marked: u32 = @intCast(from.intAt(x, y)[0]);
            made[0][i] += @as(f32, @floatFromInt(marked & 1)) * 0.75;
            made[1][i] += @as(f32, @floatFromInt(marked >> 1 & 1)) * 0.75;
            made[2][i] += @as(f32, @floatFromInt(marked >> 2)) * 0.25 * 0.75;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_subpass_four` computes, for the cores: `subpassFragment`
/// of an input attachment of four samples, the sample read the one the
/// two lowest bits of the pixel's x pick (`Attachment.sampleOf`; since
/// 1.86).
fn subpassFourFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const from = fragments.input(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var made: [4]shader.Pixels = undefined;
        inline for (&made, 0..) |*each, c| each.* = planes[1 + c] * over * @as(shader.Pixels, @splat(0.25));
        inline for (0..4) |i| {
            const x = fragments.x + @as(u32, quad.x) + @as(u32, i & 1);
            const y = fragments.y + @as(u32, quad.y) + @as(u32, i >> 1);
            const texel = from.sampleOf(x & 3).colorAt(x, y);
            const read = [4]u32{ texel & 0xFF, texel >> 8 & 0xFF, texel >> 16 & 0xFF, texel >> 24 };
            inline for (&made, read) |*each, part| each.*[i] += @as(f32, @floatFromInt(part)) / 255.0 * 0.75;
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_fetch_dependent` computes, for the cores: the texture
/// bound at set 0, binding 0 sampled through the sampler beside it at the
/// centre of the texel of level 0 the two floats of varying 0 times 64
/// make integers towards zero, moved by whole texels: the red and the
/// green of the texel at level 1 that `fetchedFragment(32, 1, 0, ...)`
/// reads, times 4 made integers downwards. The case's sampler is the
/// nearest at level 0, so the level the quad's steps give is not read
/// (since 1.47).
fn dependentFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    const with = fragments.resources.samplerOf(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(3).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const row = rows.at(quad);
        const w = @as(shader.Pixels, @splat(1)) / row[0];
        const us: [4]f32 = row[1] * w;
        const vs: [4]f32 = row[2] * w;
        var colors: [4]u32 = undefined;
        for (&colors, us, vs) |*color, u, v| {
            const x: u32 = @bitCast(towardZero(u * 32.0));
            const y: u32 = @bitCast(towardZero(v * 32.0));
            const texel = given.partsAt(0, 1, x, y);
            // glslc's order: (the texel's corner + 0.5 + the move) / 64.
            const point = facet.texture.Point{
                .u = (@as(f32, @floatFromInt(towardZero(u * 64.0))) + 0.5 + @floor(texel[0] * 4.0)) * (1.0 / 64.0),
                .v = (@as(f32, @floatFromInt(towardZero(v * 64.0))) + 0.5 + @floor(texel[1] * 4.0)) * (1.0 / 64.0),
            };
            color.* = facet.texture.sampleBy(given, with, 0, point);
        }
        out.* = colors;
    }
}

/// What the shipped gradients compute, for the cores: the texture bound
/// at set 0, binding 0 sampled at `layer` through the sampler beside it,
/// at the two floats of varying 0, `moved` texels away, at the level a
/// gradient of them gives - `texture.levelOf` of the point's derivatives,
/// which is lower_gradient's longer length - `shipped_grad`'s where
/// `skewed` says so and `shipped_grad_layers`' where it does not (since
/// 1.48).
fn gradedFragment(comptime skewed: bool, comptime layer: u32, comptime moved: [2]i32) shader.FragmentFn {
    return &struct {
        fn run(fragments: *const shader.Fragments) callconv(.c) void {
            const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
            const with = fragments.resources.samplerOf(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
            @setRuntimeSafety(false);
            var rows = shader.Rows(3).of(fragments);
            for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
                const row = rows.at(quad);
                const w = @as(shader.Pixels, @splat(1)) / row[0];
                const us: [4]f32 = row[1] * w;
                const vs: [4]f32 = row[2] * w;
                var colors: [4]u32 = undefined;
                for (&colors, us, vs) |*color, u, v| {
                    var point = facet.texture.Point{ .u = u, .v = v, .offset = moved };
                    if (skewed) {
                        point.du_dx = u * 0.125;
                        point.dv_dx = v * 0.0625;
                        point.du_dy = v * -0.03125;
                        point.dv_dy = u * 0.0625;
                    } else {
                        point.du_dx = u * 0.125;
                        point.dv_dy = v * 0.125;
                    }
                    color.* = facet.texture.sampleBy(given, with, layer, point);
                }
                out.* = colors;
            }
        }
    }.run;
}

/// What `shipped_grad_cube` computes, for the cores: the cube bound at
/// set 0, binding 0 sampled through the sampler beside it at the three
/// floats of varying 0, at the level `cubeGradLevel` makes of the
/// gradient (s / 4, 0, 0) and (0, t / 4, 0). The level is handed to
/// `texture.sampleCubeBy` as a step of 2^level texels along u, which
/// `texture.levelOf` reads back; the board's cube has one level, so what
/// it says is whether the level is above 0, the sampler's minifying
/// filter, or not, its magnifying one (since 1.49).
fn cubeGradedFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    const with = fragments.resources.samplerOf(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    const across: f32 = @floatFromInt(given.width(0));
    var rows = shader.Rows(4).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const row = rows.at(quad);
        const w = @as(shader.Pixels, @splat(1)) / row[0];
        const ss: [4]f32 = row[1] * w;
        const ts: [4]f32 = row[2] * w;
        const rs: [4]f32 = row[3] * w;
        var colors: [4]u32 = undefined;
        for (&colors, ss, ts, rs) |*color, s, t, r| {
            const level = cubeGradLevel(.{ s, t, r }, .{ s * 0.25, 0, 0 }, .{ 0, t * 0.25, 0 }, across);
            const hit = facet.texture.cubeHit(s, t, r);
            const point = facet.texture.Point{ .u = hit.u, .v = hit.v, .du_dx = @exp2(level) / across };
            color.* = facet.texture.sampleCubeBy(given, with, 0, hit.face, point);
        }
        out.* = colors;
    }
}

/// What `shipped_cube_negated` computes, for the cores: the cube bound at
/// set 0, binding 0, through the sampler beside it, at the three floats
/// of varying 0 with the first and the third negated. The board's cube
/// has one level, which the nearest of both filters reads, so the level
/// is not worked out (since 1.51).
fn negatedCubeFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const given = fragments.resources.sampled(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    const with = fragments.resources.samplerOf(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(4).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const row = rows.at(quad);
        const w = @as(shader.Pixels, @splat(1)) / row[0];
        const ss: [4]f32 = row[1] * w;
        const ts: [4]f32 = row[2] * w;
        const rs: [4]f32 = row[3] * w;
        var colors: [4]u32 = undefined;
        for (&colors, ss, ts, rs) |*color, s, t, r| {
            const hit = facet.texture.cubeHit(-s, t, -r);
            color.* = facet.texture.sampleCubeBy(given, with, 0, hit.face, .{ .u = hit.u, .v = hit.v });
        }
        out.* = colors;
    }
}

/// What `shipped_division` computes, for the cores: of the colour's red
/// and green made integers 0 to 255, a dividend that spans the word and
/// an odd divisor below 2^31 of every size, the products wrapping and
/// the shift by the red's low five bits; the green whether the quotient
/// leaves a remainder below the divisor, which it does unless it is off,
/// and the red and blue the colour's red and green. The two devices'
/// interpolation can make an integer one apart where a float of the
/// colour crosses one, and the quotient with it: each device checks its
/// own (since 1.52).
fn divisionFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = unsignedTowardZero(v[0][p] * 255.0);
            const y = unsignedTowardZero(v[1][p] * 255.0);
            const n = x *% 16843009 +% y *% 2654435769;
            const d = (((y *% 16777619) >> @as(u5, @truncate(x))) >> 1) | 1;
            const q = n / d;
            exact[p] = if (n -% q *% d < d) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_modulus` computes, for the cores: the same of signed
/// integers, the dividend of both signs, the divisor of the shift's sign
/// and at least 1025 in size, and the green whether NIR's imod of them
/// has the divisor's sign, is smaller, and leaves the dividend within one
/// divisor of the float quotient's floor times it: as it does unless it
/// is off, the float quotient within one of the integers' at that size
/// (since 1.52).
fn modulusFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = towardZero(v[0][p] * 255.0);
            const y = towardZero(v[1][p] * 255.0);
            const n = x *% 16843009 -% y *% 1640531527;
            const s = (y *% 16777619) >> @as(u5, @truncate(@as(u32, @bitCast(x))));
            const sign: i32 = if (s < 0) -1 else 1;
            const d = ((s ^ (s >> 31)) | 1025) *% sign;
            const m = modulusOf(n, d);
            const floored: i32 = @intFromFloat(@floor(@as(f32, @floatFromInt(n)) / @as(f32, @floatFromInt(d))));
            const t = n -% m -% floored *% d;
            const ranged = @as(u32, @bitCast(m *% sign)) < @as(u32, @bitCast(d *% sign));
            const multiple = t == 0 or t == d or t == 0 -% d;
            exact[p] = if (ranged and multiple) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_constant_division` computes, for the cores: of the
/// dividend `shipped_division`'s, the quotients by 7, 14 and 3000000000,
/// and the green whether each leaves a remainder below its divisor
/// (since 1.53).
fn constantDivisionFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = unsignedTowardZero(v[0][p] * 255.0);
            const y = unsignedTowardZero(v[1][p] * 255.0);
            const n = x *% 16843009 +% y *% 2654435769;
            const q7 = n / 7;
            const q14 = n / 14;
            const big = n / 3000000000;
            const holds = n -% q7 *% 7 < 7 and n -% q14 *% 14 < 14 and n -% big *% 3000000000 < 3000000000;
            exact[p] = if (holds) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_constant_remainder` computes, for the cores: of the
/// same dividend, the quotient and the remainder by 1000, the remainder
/// by 16 and the quotient by 4, and the green whether the remainder by
/// 1000 is below it and the dividend less the quotient times it, and
/// the two by powers of two the mask and the shift (since 1.53).
fn constantRemainderFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = unsignedTowardZero(v[0][p] * 255.0);
            const y = unsignedTowardZero(v[1][p] * 255.0);
            const n = x *% 16843009 +% y *% 2654435769;
            const q1000 = n / 1000;
            const m1000 = n % 1000;
            const holds = m1000 < 1000 and n -% q1000 *% 1000 == m1000 and n % 16 == n & 15 and n / 4 == n >> 2;
            exact[p] = if (holds) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_constant_signed` computes, for the cores: of the
/// dividend `shipped_modulus`'s, the quotients by -7, 7 and 8, and the
/// green whether each leaves a remainder smaller than its divisor and of
/// the dividend's sign, the same by -7 as by 7 (since 1.53).
fn constantSignedFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = towardZero(v[0][p] * 255.0);
            const y = towardZero(v[1][p] * 255.0);
            const n = x *% 16843009 -% y *% 1640531527;
            const negative = n < 0;
            const r7 = n -% @divTrunc(n, -7) *% -7;
            const s7 = n -% @divTrunc(n, 7) *% 7;
            const r8 = n -% @divTrunc(n, 8) *% 8;
            const holds = @abs(r7) < 7 and (r7 == 0 or (r7 < 0) == negative) and s7 == r7 and
                @abs(r8) < 8 and (r8 == 0 or (r8 < 0) == negative);
            exact[p] = if (holds) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_constant_modulus` computes, for the cores: of the same
/// dividend, the quotient by 6 and the moduli by 6 and -4, and the green
/// whether the quotient leaves a remainder smaller than 6 and of the
/// dividend's sign, the modulus by 6 is that remainder made positive,
/// and the one by -4 is not positive, above -4 and leaves a multiple of
/// 4 (since 1.53).
fn constantModulusFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = towardZero(v[0][p] * 255.0);
            const y = towardZero(v[1][p] * 255.0);
            const n = x *% 16843009 -% y *% 1640531527;
            const negative = n < 0;
            const r6 = n -% @divTrunc(n, 6) *% 6;
            const m6 = modulusOf(n, 6);
            const m4 = modulusOf(n, -4);
            const holds = @abs(r6) < 6 and (r6 == 0 or (r6 < 0) == negative) and
                m6 == r6 + 6 * @as(i32, @intFromBool(r6 < 0)) and
                m4 <= 0 and m4 > -4 and (n -% m4) & 3 == 0;
            exact[p] = if (holds) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_many_divisions` computes, for the cores: of the dividend
/// `shipped_division`'s, the quotients by 7, 14, 1000 and 3000000000 and
/// the remainder by 1000, and the green whether each leaves a remainder
/// below its divisor and the remainder is the dividend less the quotient
/// times 1000 (since 1.54).
fn manyDivisionsFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = unsignedTowardZero(v[0][p] * 255.0);
            const y = unsignedTowardZero(v[1][p] * 255.0);
            const n = x *% 16843009 +% y *% 2654435769;
            const q7 = n / 7;
            const q14 = n / 14;
            const q1000 = n / 1000;
            const m1000 = n % 1000;
            const big = n / 3000000000;
            const holds = n -% q7 *% 7 < 7 and n -% q14 *% 14 < 14 and m1000 < 1000 and n -% q1000 *% 1000 == m1000 and n -% big *% 3000000000 < 3000000000;
            exact[p] = if (holds) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_flat_integer` computes, for the cores: the four integers,
/// made whole again after the cores' interpolation, times 1/255 as the
/// module's constant is (since 1.55).
fn flatIntegerFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const scale: shader.Pixels = @splat(@as(f32, @bitCast(@as(u32, 0x3B80_8081))));
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(@round(planes[1 + c] * over) * scale);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_many_ids` computes, for the cores: the colour through its
/// 28 products and sums, line k of component c times 1 + (4k + c + 1) /
/// 1024 and less (4k + c + 1) / 2048, then three times halved and a
/// quarter added, each an f32 product and sum as the QPU's are (since
/// 1.56).
fn manyIdsFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var a: [4]shader.Pixels = undefined;
        inline for (&a, 0..) |*each, c| each.* = planes[1 + c] * over;
        for (0..28) |k| {
            inline for (&a, 0..) |*each, c| {
                const j: f32 = @floatFromInt(4 * k + c + 1);
                each.* = each.* * @as(shader.Pixels, @splat(1.0 + j / 1024.0)) + @as(shader.Pixels, @splat(-(j / 2048.0)));
            }
        }
        for (0..3) |_| {
            inline for (&a) |*each| each.* = each.* * @as(shader.Pixels, @splat(0.5)) + @as(shader.Pixels, @splat(0.25));
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(a[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_noperspective` computes, for the cores: each plane as it
/// is, not divided by 1/W, which `noperspectiveVertex`'s colour times W
/// makes the colour interpolated on the picture (since 1.55).
fn noperspectiveFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(planes[1 + c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `shipped_many_moduli` computes, for the cores: of the dividend
/// `shipped_modulus`'s, the quotients by -5, 8 and 6 and the moduli by 6
/// and -4, and the green whether each quotient leaves a remainder smaller
/// than its divisor and of the dividend's sign, the modulus by 6 is that
/// remainder made positive, and the one by -4 is not positive, above -4
/// and leaves a multiple of 4 (since 1.54).
fn manyModuliFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var exact: shader.Pixels = undefined;
        inline for (0..4) |p| {
            const x = towardZero(v[0][p] * 255.0);
            const y = towardZero(v[1][p] * 255.0);
            const n = x *% 16843009 -% y *% 1640531527;
            const negative = n < 0;
            const r5 = n -% @divTrunc(n, -5) *% -5;
            const r8 = n -% @divTrunc(n, 8) *% 8;
            const r6 = n -% @divTrunc(n, 6) *% 6;
            const m6 = modulusOf(n, 6);
            const m4 = modulusOf(n, -4);
            const holds = @abs(r5) < 5 and (r5 == 0 or (r5 < 0) == negative) and
                @abs(r8) < 8 and (r8 == 0 or (r8 < 0) == negative) and
                @abs(r6) < 6 and (r6 == 0 or (r6 < 0) == negative) and
                m6 == r6 + 6 * @as(i32, @intFromBool(r6 < 0)) and
                m4 <= 0 and m4 > -4 and (n -% m4) & 3 == 0;
            exact[p] = if (holds) 1.0 else 0.0;
        }
        const picked = [4]shader.Pixels{ v[0], exact, v[1], @splat(1.0) };
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(picked[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// NIR's imod (nir_opcodes.py:922-924): 0 by 0 and of the most negative
/// by -1, else C's `%`, the magnitudes' remainder with the dividend's
/// sign, and the divisor added where that is not 0 and the signs differ
/// (since 1.52).
fn modulusOf(n: i32, d: i32) i32 {
    if (d == 0 or (n == std.math.minInt(i32) and d == -1)) return 0;
    const magnitude: u32 = @abs(n) % @abs(d);
    const r: i32 = if (n < 0) -@as(i32, @intCast(magnitude)) else @intCast(magnitude);
    return if (r == 0 or (n >= 0) == (d >= 0)) r else r + d;
}

/// lower_gradient_cube_map's level, worked out as it reads (Mesa's
/// nir_lower_tex.c:783-848), of `direction` normalized as
/// nir_normalize_cubemap_coords has it: the face the largest magnitude
/// names, z before y before x; each derivative's two onto it by the
/// quotient rule; and -1 plus half the log of L * (L * M), M the larger
/// of the two's squared lengths and L the cube's width (since 1.49).
fn cubeGradLevel(direction: [3]f32, ddx: [3]f32, ddy: [3]f32, width: f32) f32 {
    const largest = @max(@max(@abs(direction[0]), @abs(direction[1])), @abs(direction[2]));
    var p: [3]f32 = undefined;
    for (&p, direction) |*each, d| each.* = d * (1.0 / largest);
    const ax = @abs(p[0]);
    const ay = @abs(p[1]);
    const az = @abs(p[2]);
    const face: [3]u8 = if (az >= @max(ax, ay)) .{ 0, 1, 2 } else if (ay >= @max(ax, az)) .{ 0, 2, 1 } else .{ 1, 2, 0 };
    const recip = 1.0 / p[face[2]];
    var most: f32 = 0;
    for ([2][3]f32{ ddx, ddy }) |d| {
        var length: f32 = 0;
        for (0..2) |k| {
            const onto = (d[face[k]] - p[face[k]] * recip * d[face[2]]) * recip;
            length += onto * onto;
        }
        most = @max(most, length);
    }
    return -1.0 + 0.5 * @log2(width * (width * most));
}

/// What `store_writes` computes, for the cores, and in its order: by each
/// pixel inside the triangle - a helper pixel writes nothing, as the
/// V3D's lookup is a pixel's - the written buffer's count made 2 and its
/// row i the uniform buffer's row i + 3 halved, i the red times 1.5 made
/// an integer towards zero and held to 0 and 1, as `lanesFragment` holds
/// it; and the colour times the buffer's last. The pixels of a quad
/// write the same row with the same floats, which is all they share
/// (since 1.36).
fn writesFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const block = fragments.resources.buffer([32]f32, 0, 0) orelse return;
    const written: *[32]f32 = @constCast(fragments.resources.buffer([32]f32, 0, 1) orelse return);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        const by_red = v[0] * @as(shader.Pixels, @splat(1.5));
        inline for (0..4) |p| {
            if (quad.covered & @as(u8, 1) << p != 0) {
                const i: usize = @intCast(std.math.clamp(towardZero(by_red[p]), 0, 1));
                @atomicStore(f32, &written[0], 2, .unordered);
                for (0..4) |c| @atomicStore(f32, &written[8 + 4 * i + c], block[4 * (i + 3) + c] * 0.5, .unordered);
            }
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| {
            const last: shader.Pixels = @splat(@atomicLoad(f32, &written[4 + c], .unordered));
            channel.* = channelOf(v[c] * last);
        }
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `store_reads` computes, for the cores, and in its order: the written
/// buffer's row i times its count, plus the colour times a quarter, i as
/// `writesFragment` makes it (since 1.36).
fn readsFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const written = fragments.resources.buffer([32]f32, 0, 1) orelse return;
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        const by_red = v[0] * @as(shader.Pixels, @splat(1.5));
        var row: [4]shader.Pixels = undefined;
        inline for (0..4) |p| {
            const i: usize = @intCast(std.math.clamp(towardZero(by_red[p]), 0, 1));
            for (0..4) |c| row[c][p] = written[8 + 4 * i + c];
        }
        const count: shader.Pixels = @splat(written[0]);
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(row[c] * count + v[c] * @as(shader.Pixels, @splat(0.25)));
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `store_atomics` computes, for the cores, and in its order: by each
/// pixel inside the triangle - a helper pixel changes nothing, as the
/// V3D's lookup is a pixel's - the counters' ten atomics, i the red times
/// 1.5 made an integer towards zero; and the colour as it is. The pixels
/// race, and only the words the exchanges return tell in which order:
/// the program reads none of them (since 1.37).
fn atomicsFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const counters: *[10]u32 = @constCast(fragments.resources.buffer([10]u32, 0, 1) orelse return);
    const high: *i32 = @ptrCast(&counters[3]);
    const low: *i32 = @ptrCast(&counters[4]);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        const by_red = v[0] * @as(shader.Pixels, @splat(1.5));
        inline for (0..4) |p| {
            if (quad.covered & @as(u8, 1) << p != 0) {
                const i = towardZero(by_red[p]);
                const as_word: u32 = @bitCast(i);
                // The QPU's shift takes the low 5 bits of its count.
                const bit = @as(u32, 1) << @intCast(as_word & 31);
                _ = @atomicRmw(u32, &counters[0], .Add, 1, .monotonic);
                _ = @atomicRmw(u32, &counters[1], .Add, 3, .monotonic);
                _ = @atomicRmw(u32, &counters[2], .Or, bit, .monotonic);
                _ = @atomicRmw(i32, high, .Max, i, .monotonic);
                _ = @atomicRmw(i32, low, .Min, i -% 1, .monotonic);
                _ = @atomicRmw(u32, &counters[5], .And, ~bit, .monotonic);
                _ = @atomicRmw(u32, &counters[6], .Xchg, 7, .monotonic);
                _ = @cmpxchgStrong(u32, &counters[7], 0, 5, .monotonic, .monotonic);
                _ = @atomicRmw(u32, &counters[8], .Min, as_word, .monotonic);
                _ = @atomicRmw(u32, &counters[9], .Max, as_word -% 2, .monotonic);
            }
        }
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(v[c]);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// What `store_counted` computes, for the cores, and in its order: the
/// words `atomicsFragment` left - the count over 65536, the sum over
/// 196608, the others packed as integers, wrapping, and over 255, and the
/// last three over 512, 64 and 32, the first two added first - plus a
/// sixteenth of the colour (since 1.37).
fn countedFragment(fragments: *const shader.Fragments) callconv(.c) void {
    @setRuntimeSafety(false);
    const counters = fragments.resources.buffer([10]u32, 0, 1) orelse return;
    const packed_word = counters[2] +% 4 *% counters[3] +% 8 *% counters[4] +% 16 *% counters[8] +% 32 *% (counters[9] +% 2);
    const float = struct {
        fn of(word: u32) f32 {
            return @floatFromInt(word);
        }
        fn bits(word: u32) f32 {
            return @bitCast(word);
        }
    };
    const rest = (float.of(counters[5]) * float.bits(0x3b000000) + float.of(counters[6]) * (1.0 / 64.0)) + float.of(counters[7]) * (1.0 / 32.0);
    const packed_floats = [4]f32{
        float.of(counters[0]) * float.bits(0x37800000),
        float.of(counters[1]) * float.bits(0x36aaaaab),
        float.of(packed_word) * float.bits(0x3b808081),
        rest,
    };
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var v: [4]shader.Pixels = undefined;
        inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(@as(shader.Pixels, @splat(packed_floats[c])) + v[c] * @as(shader.Pixels, @splat(0.0625)));
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}

/// A float channel of four pixels as the tile buffer holds it, 0 to 255,
/// as `ir`'s generated functions make it.
fn channelOf(value: shader.Pixels) @Vector(4, u32) {
    return @intFromFloat(@min(@max(value * @as(shader.Pixels, @splat(255)) + @as(shader.Pixels, @splat(0.5)), @as(shader.Pixels, @splat(0))), @as(shader.Pixels, @splat(255.5))));
}

/// A fragment function of `of`, a pixel at a time, of the colour as it is
/// interpolated: the cores' twins of the shipped cases of GLSL.std.450's
/// curves, of std.math's where the V3D's are Mesa's approximations
/// (since 1.60).
fn curveFragment(comptime of: fn ([4]f32) [4]f32) shader.FragmentFn {
    return &struct {
        fn run(fragments: *const shader.Fragments) callconv(.c) void {
            @setRuntimeSafety(false);
            var rows = shader.Rows(5).of(fragments);
            for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
                const planes = rows.at(quad);
                const over = @as(shader.Pixels, @splat(1)) / planes[0];
                var v: [4]shader.Pixels = undefined;
                inline for (&v, 0..) |*each, c| each.* = planes[1 + c] * over;
                var made: [4]shader.Pixels = undefined;
                inline for (0..4) |p| {
                    const result = of(.{ v[0][p], v[1][p], v[2][p], v[3][p] });
                    inline for (&made, 0..) |*each, c| each.*[p] = result[c];
                }
                var bytes: [4]@Vector(4, u32) = undefined;
                inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(made[c]);
                out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
            }
        }
    }.run;
}

/// The colour made -1 to 1, as the shaders of 1.60 make it.
fn signedColor(color: [4]f32) [4]f32 {
    var c: [4]f32 = undefined;
    for (&c, color) |*each, v| each.* = v * 2.0 - 1.0;
    return c;
}

/// What `shipped_inverse_trig` computes (since 1.60).
fn inverseTrigOf(color: [4]f32) [4]f32 {
    const c = signedColor(color);
    const s = [2]f32{ std.math.asin(c[0]) * 0.3183099 + 0.5, std.math.asin(c[1]) * 0.3183099 + 0.5 };
    const o = [2]f32{ std.math.acos(c[1]) * 0.3183099, std.math.acos(c[2]) * 0.3183099 };
    return .{ s[0] * 0.5 + o[1] * 0.5, s[1] * 0.5 + o[0] * 0.5, std.math.atan(c[2] * 4.0) * 0.3183099 + 0.5, std.math.atan2(c[3], c[0]) * 0.1591549 + 0.5 };
}

/// What `shipped_hyperbolic` computes (since 1.60).
fn hyperbolicOf(color: [4]f32) [4]f32 {
    const c = signedColor(color);
    const s = std.math.sinh(c[0]) * 0.4 + 0.5;
    const h = std.math.cosh(c[1]) * 0.5 - 0.25;
    const t = std.math.tanh(c[2] * 3.0) * 0.5 + 0.5;
    const a = std.math.asinh(c[3] * 2.0) * 0.3 + 0.5;
    const b = std.math.acosh(color[0] + 1.0) * 0.7;
    const d = std.math.atanh(c[1] * 0.9) * 0.3 + 0.5;
    return .{ s * 0.5 + h * 0.5, t, a * 0.5 + b * 0.5, d };
}

/// What `shipped_geometry` computes, GLSL's formulas of each (since
/// 1.60).
fn geometryOf(color: [4]f32) [4]f32 {
    const V3 = @Vector(3, f32);
    const dot = struct {
        fn of(a: V3, b: V3) f32 {
            return @reduce(.Add, a * b);
        }
    }.of;
    const c = signedColor(color);
    const n0 = V3{ c[0], c[1], 1.0 };
    const n = n0 / @as(V3, @splat(@sqrt(dot(n0, n0))));
    const i_0 = V3{ c[3], -0.5, -1.0 };
    const i = i_0 / @as(V3, @splat(@sqrt(dot(i_0, i_0))));
    const x = V3{ n[1] * i[2] - n[2] * i[1], n[2] * i[0] - n[0] * i[2], n[0] * i[1] - n[1] * i[0] };
    const r = i - @as(V3, @splat(2.0 * dot(n, i))) * n;
    const f = if (dot(V3{ c[2], c[3], 0.0 }, i) < 0) n else -n;
    const eta: f32 = 1.5;
    const ndi = dot(n, i);
    const k = 1.0 - eta * eta * (1.0 - ndi * ndi);
    const t: V3 = if (k < 0) @splat(0) else @as(V3, @splat(eta)) * i - @as(V3, @splat(eta * ndi + @sqrt(k))) * n;
    return .{ x[0] * 0.5 + 0.5, r[1] * 0.25 + f[2] * 0.25 + 0.5, t[0] * 0.375 + 0.5, t[2] * 0.25 + x[2] * 0.25 + 0.5 };
}

/// GLSL's findLSB: the lowest bit set, -1 where there is none.
fn lsbOf(x: u32) i32 {
    return if (x == 0) -1 else @ctz(x);
}

/// GLSL's findMSB of a uint: the highest bit set, -1 where there is none.
fn umsbOf(x: u32) i32 {
    return if (x == 0) -1 else 31 - @as(i32, @clz(x));
}

/// GLSL's findMSB of an int: the highest bit unlike the sign, -1 for 0
/// and for -1.
fn smsbOf(x: i32) i32 {
    return umsbOf(@bitCast(if (x < 0) ~x else x));
}

/// What `shipped_bit_finds` computes, by GLSL's definitions of the three
/// finds, its places held to 0 to 31 as FTOUZ holds a float below 0
/// (since 1.61).
fn bitFindsOf(color: [4]f32) [4]f32 {
    var places: [4]u32 = undefined;
    for (&places, color) |*each, v| each.* = @intFromFloat(@min(@max(v * 31.0, 0.0), 31.0));
    var a: [4]i32 = undefined;
    var b: [4]i32 = undefined;
    var c: [4]i32 = undefined;
    var d: [4]i32 = undefined;
    for (0..4) |k| {
        const u = ((@as(u32, 1) << @intCast(places[k])) | (@as(u32, 1) << @intCast(places[(k + 1) % 4]))) * @min(places[(k + 3) % 4], 1);
        const s: i32 = @as(i32, @bitCast(u)) ^ -@as(i32, @intCast(places[(k + 2) % 4] & 1));
        a[k] = lsbOf(u);
        b[k] = umsbOf(u);
        c[k] = smsbOf(s);
        d[k] = lsbOf(@bitCast(s));
    }
    const sums = [4]i32{ a[0] + c[1] + 2, b[1] + d[2] + 2, c[3] + a[2] + 2, d[0] + b[3] + 2 };
    var out: [4]f32 = undefined;
    for (&out, sums) |*each, sum| each.* = @as(f32, @floatFromInt(sum)) * 0.015625;
    return out;
}

/// What `shipped_modf_frexp` computes, by GLSL's definitions: modf's
/// whole the value truncated, frexp and ldexp std.math's (since 1.62).
fn modfFrexpOf(color: [4]f32) [4]f32 {
    var c: [4]f32 = undefined;
    for (&c, color) |*each, v| each.* = v * 8.0 - 4.0;
    var whole: [4]f32 = undefined;
    var part: [4]f32 = undefined;
    var sig: [4]f32 = undefined;
    var e: [4]i32 = undefined;
    var by: [4]i32 = undefined;
    var scaled: [4]f32 = undefined;
    for (0..4) |k| {
        whole[k] = @trunc(c[k]);
        part[k] = c[k] - whole[k];
        const split = std.math.frexp(c[k]);
        sig[k] = split.significand;
        e[k] = split.exponent;
        by[k] = @as(i32, @intFromFloat(@max(color[k] * 7.0, -1.0))) - 3;
        scaled[k] = std.math.ldexp(color[k], by[k]);
    }
    const exponent: f32 = @floatFromInt(std.math.clamp(e[2], -4, 3));
    return .{
        part[0] * 0.25 + 0.5 + whole[1] * 0.0625,
        sig[2] * 0.25 + 0.5 + exponent * 0.0625,
        (scaled[0] + scaled[1]) * 0.0625,
        std.math.ldexp(scaled[2], -by[2]) * 0.5 + whole[0] * 0.0625 + 0.25,
    };
}

/// GLSL's round to the nearest, the even of two as near, which is how
/// a packing rounds (since 1.63).
fn roundToEven(x: f32) f32 {
    if (@abs(x - @trunc(x)) != 0.5) return @round(x);
    return 2.0 * @round(x / 2.0);
}

/// GLSL's packUnorm4x8 and the others: each float held to 0 to 1, or to
/// -1 to 1, times the largest number of `bits` it can be, rounded, and
/// placed from the lowest bits, the first float's lowest (since 1.63).
fn packedWord(v: []const f32, bits: u5, signed: bool) u32 {
    const top: f32 = @floatFromInt((@as(u32, 1) << (bits - @intFromBool(signed))) - 1);
    const mask = (@as(u32, 1) << bits) - 1;
    var word: u32 = 0;
    for (v, 0..) |each, k| {
        const clamped = if (signed) std.math.clamp(each, -1.0, 1.0) else std.math.clamp(each, 0.0, 1.0);
        const whole: i32 = @intFromFloat(roundToEven(clamped * top));
        word |= (@as(u32, @bitCast(whole)) & mask) << @intCast(k * bits);
    }
    return word;
}

/// GLSL's unpackUnorm4x8 and the others: each place of `bits` from the
/// lowest, unsigned or signed, over that largest number, the signed held
/// to -1 (since 1.63).
fn unpackedFloats(comptime n: usize, word: u32, bits: u5, signed: bool) [n]f32 {
    const top: f32 = @floatFromInt((@as(u32, 1) << (bits - @intFromBool(signed))) - 1);
    const mask = (@as(u32, 1) << bits) - 1;
    var out: [n]f32 = undefined;
    for (&out, 0..) |*each, k| {
        const field = (word >> @intCast(k * bits)) & mask;
        const up: u5 = @intCast(32 - @as(u32, bits));
        const value: f32 = if (signed) @floatFromInt(@as(i32, @bitCast(field << up)) >> up) else @floatFromInt(field);
        each.* = if (signed) @max(value / top, -1.0) else value / top;
    }
    return out;
}

/// What `shipped_packing_bytes` computes, by GLSL's definitions of the
/// packings (since 1.63).
fn packingBytesOf(color: [4]f32) [4]f32 {
    var c: [4]f32 = undefined;
    for (&c, color) |*each, v| each.* = v * 3.0 - 1.5;
    const u = unpackedFloats(4, packedWord(&c, 8, false), 8, false);
    const s = unpackedFloats(4, packedWord(&.{ c[3], c[2], c[1], c[0] }, 8, true), 8, true);
    const across = unpackedFloats(4, packedWord(&.{ color[0], color[1] }, 16, false), 8, false);
    return .{
        u[0] * 0.5 + s[3] * 0.25 + 0.25,
        u[1] * 0.5 + s[2] * 0.25 + 0.25,
        u[2] * 0.25 + s[1] * 0.25 + across[1] * 0.25 + 0.25,
        u[3] * 0.25 + s[0] * 0.25 + across[3] * 0.25 + 0.25,
    };
}

/// What `shipped_packing_halves` computes (since 1.63).
fn packingHalvesOf(color: [4]f32) [4]f32 {
    var c: [4]f32 = undefined;
    for (&c, color) |*each, v| each.* = v * 3.0 - 1.5;
    const uh = unpackedFloats(2, packedWord(&.{ c[1], c[2] }, 16, false), 16, false);
    const sh = unpackedFloats(2, packedWord(&.{ c[2], c[0] }, 16, true), 16, true);
    const back = unpackedFloats(2, packedWord(&.{ c[1], c[0], c[3], c[2] }, 8, true), 16, true);
    return .{
        uh[0] * 0.5 + back[0] * 0.25 + 0.25,
        uh[1] * 0.5 + back[1] * 0.25 + 0.25,
        sh[0] * 0.25 + uh[0] * 0.25 + 0.5,
        sh[1] * 0.25 + uh[1] * 0.25 + 0.5,
    };
}

/// GLSL's packHalf2x16 of one float: the half nearest it, the even of
/// two as near (since 1.64).
fn halfBitsOf(x: f32) u32 {
    return @as(u16, @bitCast(@as(f16, @floatCast(x))));
}

/// unpackHalf2x16 of a word's low 16 bits (since 1.64).
fn floatOfHalfBits(bits: u32) f32 {
    return @floatCast(@as(f16, @bitCast(@as(u16, @truncate(bits)))));
}

/// What `shipped_packing_half` computes, by GLSL's definitions of the
/// packings of halves (since 1.64).
fn halfPackingOf(color: [4]f32) [4]f32 {
    var c: [4]f32 = undefined;
    for (&c, color) |*each, v| each.* = v * 6.0 - 3.0;
    const xy = halfBitsOf(c[0]) | halfBitsOf(c[1]) << 16;
    const a = [2]f32{ floatOfHalfBits(xy), floatOfHalfBits(xy >> 16) };
    const x = [2]f32{ 1.0 + @floor(color[2] * 16.0) / 4096.0, -(1.0 + @floor(color[0] * 16.0) / 4096.0) };
    var e: [2]f32 = undefined;
    for (&e, x) |*each, v| each.* = (floatOfHalfBits(halfBitsOf(v)) - v) * 4096.0;
    return .{
        a[0] / 6.0 + 0.5,
        @as(f32, @floatFromInt(xy >> 16)) / 65536.0,
        e[0] * 0.0625 + @as(f32, @floatFromInt(xy & 0xFFFF)) / 131072.0 + 0.25,
        e[1] * 0.0625 + a[1] / 12.0 + 0.5,
    };
}

/// The colour made -1 to 1 as the matrix shaders make it, in f32, then
/// widened (since 1.65).
fn matrixFloatsOf(color: [4]f32) [4]f64 {
    var c: [4]f64 = undefined;
    for (&c, color) |*each, v| each.* = v * 2.0 - 1.0;
    return c;
}

/// The determinant of the square matrix `m` by elimination, the
/// largest float of each column its pivot: not build_det's cofactors
/// (since 1.65).
fn eliminatedDeterminantOf(comptime n: usize, m: [n][n]f64) f64 {
    var a = m;
    var made: f64 = 1.0;
    for (0..n) |k| {
        var pivot = k;
        for (k + 1..n) |i| {
            if (@abs(a[i][k]) > @abs(a[pivot][k])) pivot = i;
        }
        if (pivot != k) {
            std.mem.swap([n]f64, &a[pivot], &a[k]);
            made = -made;
        }
        made *= a[k][k];
        for (k + 1..n) |i| {
            const factor = a[i][k] / a[k][k];
            for (k..n) |j| a[i][j] -= factor * a[k][j];
        }
    }
    return made;
}

/// a x b (since 1.65).
fn crossOf(a: [3]f64, b: [3]f64) [3]f64 {
    return .{ a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] };
}

/// What `shipped_matrix_inverse` makes of `color`, the
/// matrices `[column][row]` as GLSL holds them: the mat2's inverse its
/// own closed form, and the mat3's the rows b x c, c x a and a x b of its
/// columns a, b and c over a . (b x c) - neither cofactors as vtn builds
/// them (since 1.65).
fn matrixInverseOf(color: [4]f32) [4]f32 {
    const c = matrixFloatsOf(color);
    const m2 = [2][2]f64{ .{ c[0] + 3.0, c[1] }, .{ c[2], 3.0 - c[0] } };
    const d2 = m2[0][0] * m2[1][1] - m2[1][0] * m2[0][1];
    const inverse2 = [2][2]f64{ .{ m2[1][1] / d2, -m2[0][1] / d2 }, .{ -m2[1][0] / d2, m2[0][0] / d2 } };
    const m3 = [3][3]f64{ .{ c[0] + 3.5, c[1], c[2] }, .{ c[2], 3.5 - c[1], c[0] }, .{ c[1], c[0], 3.5 + c[2] } };
    const rows = [3][3]f64{ crossOf(m3[1], m3[2]), crossOf(m3[2], m3[0]), crossOf(m3[0], m3[1]) };
    const d3 = m3[0][0] * rows[0][0] + m3[0][1] * rows[0][1] + m3[0][2] * rows[0][2];
    var inverse3: [3][3]f64 = undefined;
    for (0..3) |j| {
        for (0..3) |i| inverse3[j][i] = rows[i][j] / d3;
    }
    const b = (inverse2[0][1] - 2.0 * inverse2[1][0]) * 1.5 + inverse2[0][0] + inverse2[1][1] * 0.5;
    const a = inverse3[0][2] - 2.0 * inverse3[2][0] + inverse3[1][2] * 3.0 - inverse3[2][1] + inverse3[0][0] + inverse3[1][1] * 0.5 + inverse3[2][2] * 0.25;
    return .{ @floatCast((d2 - 6.5) * 0.25), @floatCast(d3 / 128.0), @floatCast(b * 0.75 + 0.125), @floatCast(a * 0.5 + 0.05) };
}

/// What `shipped_determinant4` makes of `color`, each
/// determinant by elimination (since 1.65).
fn determinant4Of(color: [4]f32) [4]f32 {
    const c = matrixFloatsOf(color);
    const xy: f64 = @as(f32, @floatCast(c[0] * c[1]));
    const xz: f64 = @as(f32, @floatCast(c[0] * c[2]));
    const m4 = [4][4]f64{
        .{ c[0] + 4.0, c[1], c[2], xy },
        .{ c[2], 4.0 - c[1], c[0], c[1] },
        .{ c[1], c[0], 4.0 + c[2], c[2] },
        .{ c[0], c[2], c[1], 4.0 - xz },
    };
    const m2 = [2][2]f64{ .{ m4[0][0], m4[0][1] }, .{ m4[1][0], m4[1][1] } };
    const t2 = [2][2]f64{ .{ m4[0][0], m4[1][0] }, .{ m4[0][1], m4[1][1] } };
    // mat2x3(m4) times c.xy: column 0 times x and column 1 times y.
    var n: [3]f64 = undefined;
    for (&n, 0..) |*each, i| each.* = m4[0][i] * c[0] + m4[1][i] * c[1];
    return .{
        @floatCast(eliminatedDeterminantOf(4, m4) / 512.0),
        @floatCast(eliminatedDeterminantOf(2, m2) / 32.0),
        @floatCast(eliminatedDeterminantOf(2, t2) / 32.0 + n[2] * 0.0625),
        @floatCast(n[0] * 0.0625 + 0.5),
    };
}

/// GLSL's bitfieldExtract of a word, by its definition: the `bits` bits
/// from `offset` up, 0 of none, the signed with the field's top bit
/// extended (since 1.66).
fn fieldOf(value: u32, offset: u32, bits: u32, signed: bool) u32 {
    if (bits == 0) return 0;
    const ones = (@as(u64, 1) << @intCast(bits)) - 1;
    const field: u32 = @intCast((@as(u64, value) >> @intCast(offset)) & ones);
    if (signed and field >> @intCast(bits - 1) & 1 == 1) return field | @as(u32, @truncate(~ones));
    return field;
}

/// GLSL's bitfieldInsert of a word, by its definition (since 1.66).
fn insertedOf(base: u32, insert: u32, offset: u32, bits: u32) u32 {
    const mask: u32 = @truncate(((@as(u64, 1) << @intCast(bits)) - 1) << @intCast(offset));
    return (base & ~mask) | (@as(u32, @truncate(@as(u64, insert) << @intCast(offset))) & mask);
}

/// What `shipped_bits` makes of `color`, by GLSL's definitions:
/// @popCount and @bitReverse, and the field's bits worked out in 64
/// (since 1.66).
fn bitsOf(color: [4]f32) [4]f32 {
    var q: [3]u32 = undefined;
    for (&q, color[0..3]) |*each, v| each.* = @intFromFloat(v * 15.0);
    const u = (q[0] *% 0x01010101) ^ (q[1] *% 0x00102041) ^ (q[2] << 27) ^ 0x6A09E667;
    const v = [2]u32{ u, ~u ^ (q[0] << 9) };
    const count = q[1] * 32 / 15;
    const offset: u32 = @intCast((@as(i32, @intCast(q[0])) * (32 - @as(i32, @intCast(count)))) >> 4);
    var e: [2]u32 = undefined;
    var signed: [2]u32 = undefined;
    var inserted: [2]u32 = undefined;
    for (0..2) |k| {
        e[k] = fieldOf(v[k], offset, count, false);
        signed[k] = fieldOf(v[k], offset, count, true);
        inserted[k] = insertedOf(v[k], v[1 - k], offset, count);
    }
    const c = @popCount(v[0]) + @popCount(v[1]);
    const r = @bitReverse(u);
    const hashes = [3]u32{
        (r *% 0x9E3779B1) >> 24,
        ((e[0] ^ signed[1]) *% 0x9E3779B1 +% e[1] *% 0x85EBCA6B) >> 24,
        (((inserted[0] *% 0x85EBCA6B) ^ inserted[1]) *% 0x9E3779B1) >> 24,
    };
    var made: [4]f32 = .{ @as(f32, @floatFromInt(c)) / 64.0, 0, 0, 0 };
    for (hashes, 1..) |hash, k| made[k] = @as(f32, @floatFromInt(hash)) / 255.0;
    return made;
}

/// The entries that ship words, after all the others, and the words of
/// each in the same order: `shader.Module.spirv` is index for index.
const shipped_entries = [_]shader.Entry{
    shader.vertex("place", &placeVertex, 0),
    shader.vertex("as it is", &asItIsVertex, 4),
    shader.vertex("dimmed", &dimmedVertex, 5),
    shader.vertex("modulate as it is", &modulateAsItIsVertex, 6),
    Shipped.Smooth.entry("shipped smooth"),
    Shipped.Flat.entry("shipped flat"),
    Shipped.Dimmed.entry("shipped dimmed"),
    Shipped.Textured.entry("shipped texture"),
    Shipped.Modulated.entry("shipped modulated"),
    Shipped.Pushed.entry("shipped pushed"),
    Shipped.Tinted.entry("shipped tinted"),
    Shipped.Cutout.entry("shipped cutout"),
    Shipped.CutoutOther.entry("shipped cutout other"),
    Shipped.Shadowed.entry("shipped shadow"),
    Shipped.Arithmetic.entry("shipped arithmetic"),
    Shipped.Called.entry("shipped called"),
    Shipped.Chosen.entry("shipped chosen"),
    Shipped.Branched.entry("shipped branched"),
    Shipped.Branched.entry("shipped unoptimized"),
    Shipped.Nested.entry("shipped nested"),
    Shipped.Bools.entry("shipped bools"),
    Shipped.Nests.entry("shipped nests"),
    Shipped.Joined.entry("shipped joined"),
    Shipped.Collapsed.entry("shipped collapsed"),
    Shipped.NestedDiscard.entry("shipped nested discard"),
    Shipped.Uniformed.entry("shipped uniformed"),
    Shipped.UniformNested.entry("shipped uniform nested"),
    Shipped.UniformMatrix.entry("shipped uniform matrix"),
    Shipped.UniformMatrices.entry("shipped uniform matrices"),
    Shipped.ConstantMatrix.entry("shipped constant matrix"),
    shader.vertex("shipped as it is", &asItIsVertex, 4),
    Shipped.StorageRead.entry("shipped storage"),
    shader.fragment("shipped integers", &integersFragment, 4),
    shader.fragment("shipped indexed", &indexedFragment, 4),
    shader.fragment("shipped lanes", &lanesFragment, 4),
    shader.fragment("shipped writes", &writesFragment, 4),
    shader.fragment("shipped reads", &readsFragment, 4),
    shader.fragment("shipped atomics", &atomicsFragment, 4),
    shader.fragment("shipped counted", &countedFragment, 4),
    Shipped.Kept.entry("shipped kept"),
    Shipped.KeptPushed.entry("shipped kept pushed"),
    Shipped.Looped.entry("shipped looped"),
    Shipped.Until.entry("shipped until"),
    Shipped.Stepped.entry("shipped stepped"),
    Shipped.TwoTextures.entry("shipped two textures"),
    Shipped.FourSamples.entry("shipped four samples"),
    shader.fragment("shipped scratch", &scratchFragment, 4),
    shader.fragment("shipped trees", &treesFragment, 4),
    shader.fragment("shipped layers", layeredFragment(.texture_array_sampled), 3),
    shader.fragment("shipped cube", layeredFragment(.texture_cube_sampled), 3),
    shader.fragment("shipped volume", layeredFragment(.texture_3d_sampled), 3),
    shader.fragment("shipped lod", levelledFragment(false), 2),
    shader.fragment("shipped bias", levelledFragment(true), 2),
    Shipped.Offset.entry("shipped offset"),
    shader.fragment("shipped size", sizedFragment(.texture), 2),
    shader.fragment("shipped size layers", sizedFragment(.array), 2),
    shader.fragment("shipped size volume", sizedFragment(.volume), 2),
    shader.fragment("shipped fetch", fetchedFragment(32, 1, 0, .{ 0, 0 }), 2),
    shader.fragment("shipped fetch layers", fetchedFragment(16, 1, 2, .{ 0, 0 }), 2),
    shader.fragment("shipped fetch volume", fetchedFragment(16, 0, 3, .{ 0, 0 }), 2),
    shader.fragment("shipped fetch offset", fetchedFragment(28, 1, 0, .{ 3, 0 }), 2),
    shader.fragment("shipped fetch dependent", &dependentFragment, 2),
    shader.fragment("shipped grad", gradedFragment(true, 0, .{ 0, 0 }), 2),
    shader.fragment("shipped grad layers", gradedFragment(false, 2, .{ 0, 0 }), 2),
    shader.fragment("shipped grad offset", gradedFragment(false, 0, .{ 1, -2 }), 2),
    shader.fragment("shipped grad cube", &cubeGradedFragment, 3),
    Shipped.Twice.entry("shipped twice"),
    shader.fragment("shipped cube negated", &negatedCubeFragment, 3),
    shader.fragment("shipped division", &divisionFragment, 4),
    shader.fragment("shipped modulus", &modulusFragment, 4),
    shader.fragment("shipped constant division", &constantDivisionFragment, 4),
    shader.fragment("shipped constant remainder", &constantRemainderFragment, 4),
    shader.fragment("shipped constant signed", &constantSignedFragment, 4),
    shader.fragment("shipped constant modulus", &constantModulusFragment, 4),
    shader.fragment("shipped many divisions", &manyDivisionsFragment, 4),
    shader.fragment("shipped many moduli", &manyModuliFragment, 4),
    shader.vertex("shipped flat vertex", &flatVertex, 4),
    Shipped.Smooth.entry("shipped flat colour"),
    shader.vertex("shipped flat integer vertex", &flatIntegerVertex, 4),
    shader.fragment("shipped flat integer", &flatIntegerFragment, 4),
    shader.vertex("shipped noperspective vertex", &noperspectiveVertex, 4),
    shader.fragment("shipped noperspective", &noperspectiveFragment, 4),
    shader.fragment("shipped many ids", &manyIdsFragment, 4),
    shader.vertex("shipped vertex index", &vertexIndexVertex, 4),
    shader.vertex("shipped index place", &indexPlaceVertex, 4),
    // A point size changes no triangle: what the cores draw of them is
    // `asItIsVertex`'s (since 1.58).
    shader.vertex("shipped point size", &asItIsVertex, 4),
    shader.vertex("shipped point one", &asItIsVertex, 4),
    // A group of three, as the words' local_size_x is (since 1.59).
    shader.computeGroup("shipped vertices", &shippedVertices, .{ 3, 1, 1 }, 0),
    shader.compute("shipped numbers", &shippedNumbers),
    // A group of three sharing a vec2[3] and a uint, 28 bytes, as the
    // words' shared memory is (since 1.67).
    shader.computeGroup("shipped shared", &shippedShared, .{ 3, 1, 1 }, 28),
    // A group of three, reading the numbers buffer (since 1.68).
    shader.computeGroup("shipped readonly", &shippedReadonly, .{ 3, 1, 1 }, 0),
    // GLSL.std.450's curves (since 1.60).
    shader.fragment("shipped inverse trig", curveFragment(inverseTrigOf), 4),
    shader.fragment("shipped hyperbolic", curveFragment(hyperbolicOf), 4),
    shader.fragment("shipped geometry", curveFragment(geometryOf), 4),
    shader.fragment("shipped bit finds", curveFragment(bitFindsOf), 4),
    shader.fragment("shipped modf and frexp", curveFragment(modfFrexpOf), 4),
    shader.fragment("shipped packing in bytes", curveFragment(packingBytesOf), 4),
    shader.fragment("shipped packing in halves", curveFragment(packingHalvesOf), 4),
    shader.fragment("shipped half packing", curveFragment(halfPackingOf), 4),
    shader.fragment("shipped matrix inverse", curveFragment(matrixInverseOf), 4),
    shader.fragment("shipped determinant of a mat4", curveFragment(determinant4Of), 4),
    shader.fragment("shipped bits", curveFragment(bitsOf), 4),
    // Kept selections in a vertex and a compute program (since 1.69).
    shader.vertex("shipped vertex branch", &vertexBranchVertex, 4),
    shader.computeGroup("shipped branches", &shippedBranches, .{ 3, 1, 1 }, 0),
    // Outputs stored in arms, without -O (since 1.70).
    shader.fragment("shipped outputs", &outputsFragment, 4),
    shader.vertex("shipped vertex outputs", &vertexOutputsVertex, 4),
    // Selections kept in kept arms, and bcsels in a kept arm (since 1.71).
    Shipped.NestedKept.entry("shipped nested kept"),
    Shipped.SelectsKept.entry("shipped selects kept"),
    // A kept selection nir_opt_collapse_if makes one with the one it is in
    // (since 1.72).
    Shipped.CollapsedKept.entry("shipped collapsed kept"),
    // A sample of an image of four, fetched (since 1.73).
    shader.fragment("shipped fetch four", &fourFetchedFragment, 2),
    // An input attachment, read by a later subpass (since 1.75).
    shader.fragment("shipped subpass", &subpassFragment, 4),
    // "stored"'s texels through a storage image, 8x8 a group, as the
    // words' local size is (since 1.77).
    shader.computeGroup("shipped stored", &shippedStored, .{ stored_group, stored_group, 1 }, 0),
    // The same texels by a draw, each pixel its own (since 1.78).
    shader.fragment("shipped drawn stored", &drawnStoredFragment, 4),
    // Two colour outs, one into each attachment of a subpass of two
    // (since 1.81).
    shader.fragmentOutputs("shipped two colours", &twoColoursFragment, 0, 2),
    // A cube of an array, glslc's sample of SampledCubeArray (since
    // 1.83).
    shader.fragment("shipped cubes", layeredFragment(.texture_cube_array_sampled), 4),
    // An input attachment of four samples, read at the sample the pixel's
    // x picks (since 1.86).
    shader.fragment("shipped subpass of four", &subpassFourFragment, 4),
    // A texel's fractions, of a sampler not mediump and of one mediump,
    // the cores' one function for both (since 1.87).
    Shipped.Fine.entry("shipped fine texel"),
    shader.fragment("shipped fine texel mediump", Shipped.Fine.function, Shipped.Fine.varyings),
    // A D24_UNORM_S8_UINT's stencil read as an input attachment, its bits
    // the colour mixed with the vertices' (since 1.88).
    shader.fragment("shipped stencil input", &stencilInputFragment, 4),
    // "stored"'s colours as floats through storage images of halves, of
    // one float and of four, a group 8x8 (since 1.89).
    shader.computeGroup("shipped half stored", &halfStored, .{ stored_group, stored_group, 1 }, 0),
    shader.computeGroup("shipped float halved", &floatHalved, .{ stored_group, stored_group, 1 }, 0),
    // Three textures of whole numbers, two sampled and one fetched (since
    // 1.90).
    shader.fragment("shipped whole numbers", &wholeNumbersFragment, 2),
    // An R32_UINT read where it is drawn into, then by the next subpass,
    // under a vertex program of no varyings that writes the layer the
    // second reads (since 1.91).
    shader.vertex("shipped place", &placeVertex, 0),
    shader.fragmentWriting("shipped whole own", &wholeOwnFragment, 0, 1, .uints),
    shader.fragment("shipped whole shown", &wholeShownFragment, 0),
    // A vertex program that stores at its vertex index, under a plain
    // fragment program, then a pass that paints from what it stored
    // (since 1.92).
    shader.vertex("shipped placed vertex", &placedVertex, 0),
    shader.fragment("shipped plain", &plainFragment, 0),
    shader.fragment("shipped placed shown", &placedShownFragment, 0),
    // A vertex program that samples a texture, and one that loads from a
    // storage image and stores into it (since 1.95).
    shader.vertex("shipped vertex texture", &vertexTextureVertex, 4),
    shader.vertex("shipped vertex image", &vertexImageVertex, 4),
    // Three storage images of whole numbers read and written back by a
    // compute program (since 1.96).
    shader.computeGroup("shipped whole stored", &wholeStored, .{ stored_group, stored_group, 1 }, 0),
    // Five storage images of StorageImageExtendedFormats read and
    // written back by a compute program, and drawn (since 1.97).
    shader.computeGroup("shipped extended stored", &extendedStored, .{ stored_group, stored_group, 1 }, 0),
    shader.fragment("shipped extended numbers", &extendedNumbersFragment, 2),
};
const shipped_words = [_]shader.Spirv{
    .{},                                            .{},                                        .{},                                           .{},
    Shipped.Smooth.spirv,                           Shipped.Flat.spirv,                         Shipped.Dimmed.spirv,                          Shipped.Textured.spirv,
    Shipped.Modulated.spirv,                        Shipped.Pushed.spirv,                       Shipped.Tinted.spirv,                          Shipped.Cutout.spirv,
    Shipped.CutoutOther.spirv,                      Shipped.Shadowed.spirv,                     Shipped.Arithmetic.spirv,                      Shipped.Called.spirv,
    Shipped.Chosen.spirv,                           Shipped.Branched.spirv,                     shader.Spirv.of(&branch_unoptimized),          Shipped.Nested.spirv,
    Shipped.Bools.spirv,                            Shipped.Nests.spirv,                        Shipped.Joined.spirv,                          Shipped.Collapsed.spirv,
    shader.Spirv.of(&nested_discard),               Shipped.Uniformed.spirv,                    shader.Spirv.of(&uniform_nested),              shader.Spirv.of(&uniform_matrix),
    shader.Spirv.of(&uniform_matrices),             shader.Spirv.of(&constant_matrix),          shader.Spirv.of(&vertex_as_it_is),             shader.Spirv.of(&storage_buffer),
    shader.Spirv.of(&integers),                     shader.Spirv.of(&indexed),                  shader.Spirv.of(&lanes),                       shader.Spirv.of(&store_writes),
    shader.Spirv.of(&store_reads),                  shader.Spirv.of(&store_atomics),            shader.Spirv.of(&store_counted),               Shipped.Kept.spirv,
    Shipped.KeptPushed.spirv,                       shader.Spirv.of(&for_loop),                 shader.Spirv.of(&do_while),                    shader.Spirv.of(&float_loop),
    Shipped.TwoTextures.spirv,                      shader.Spirv.of(&four_samples),             shader.Spirv.of(&scratch_slots),               shader.Spirv.of(&tree_pair),
    shader.Spirv.of(&shipped_layers),               shader.Spirv.of(&shipped_cube),             shader.Spirv.of(&shipped_volume),              shader.Spirv.of(&shipped_lod),
    shader.Spirv.of(&shipped_bias),                 Shipped.Offset.spirv,                       shader.Spirv.of(&shipped_size),                shader.Spirv.of(&shipped_size_layers),
    shader.Spirv.of(&shipped_size_volume),          shader.Spirv.of(&shipped_fetch),            shader.Spirv.of(&shipped_fetch_layers),        shader.Spirv.of(&shipped_fetch_volume),
    shader.Spirv.of(&shipped_fetch_offset),         shader.Spirv.of(&shipped_fetch_dependent),  shader.Spirv.of(&shipped_grad),                shader.Spirv.of(&shipped_grad_layers),
    shader.Spirv.of(&shipped_grad_offset),          shader.Spirv.of(&shipped_grad_cube),        shader.Spirv.of(&shipped_twice),               shader.Spirv.of(&shipped_cube_negated),
    shader.Spirv.of(&shipped_division),             shader.Spirv.of(&shipped_modulus),          shader.Spirv.of(&shipped_constant_division),   shader.Spirv.of(&shipped_constant_remainder),
    shader.Spirv.of(&shipped_constant_signed),      shader.Spirv.of(&shipped_constant_modulus), shader.Spirv.of(&shipped_many_divisions),      shader.Spirv.of(&shipped_many_moduli),
    shader.Spirv.of(&shipped_flat_vertex),          shader.Spirv.of(&shipped_flat_colour),      shader.Spirv.of(&shipped_flat_integer_vertex), shader.Spirv.of(&shipped_flat_integer),
    shader.Spirv.of(&shipped_noperspective_vertex), shader.Spirv.of(&shipped_noperspective),    shader.Spirv.of(&shipped_many_ids),            shader.Spirv.of(&shipped_vertex_index),
    shader.Spirv.of(&shipped_index_place),          shader.Spirv.of(&shipped_point_size),       shader.Spirv.of(&shipped_point_one),           shader.Spirv.of(&shipped_vertices),
    shader.Spirv.of(&shipped_numbers),              shader.Spirv.of(&shipped_shared),           shader.Spirv.of(&shipped_readonly),            shader.Spirv.of(&shipped_inverse_trig),
    shader.Spirv.of(&shipped_hyperbolic),           shader.Spirv.of(&shipped_geometry),         shader.Spirv.of(&shipped_bit_finds),           shader.Spirv.of(&shipped_modf_frexp),
    shader.Spirv.of(&shipped_packing_bytes),        shader.Spirv.of(&shipped_packing_halves),   shader.Spirv.of(&shipped_packing_half),        shader.Spirv.of(&shipped_matrix_inverse),
    shader.Spirv.of(&shipped_determinant4),         shader.Spirv.of(&shipped_bits),             shader.Spirv.of(&shipped_vertex_branch),       shader.Spirv.of(&shipped_branches),
    shader.Spirv.of(&shipped_outputs),              shader.Spirv.of(&shipped_vertex_outputs),   Shipped.NestedKept.spirv,                      Shipped.SelectsKept.spirv,
    Shipped.CollapsedKept.spirv,                    shader.Spirv.of(&shipped_fetch_four),       shader.Spirv.of(&shipped_subpass),             shader.Spirv.of(&shipped_stored),
    shader.Spirv.of(&shipped_drawn_stored),         shader.Spirv.of(&shipped_two_colours),      shader.Spirv.of(&shipped_cubes),               shader.Spirv.of(&shipped_subpass_four),
    Shipped.Fine.spirv,                             shader.Spirv.of(&shipped_fine_mediump),     shader.Spirv.of(&shipped_stencil_input),       shader.Spirv.of(&shipped_half_stored),
    shader.Spirv.of(&shipped_float_halved),         shader.Spirv.of(&shipped_whole_numbers),    shader.Spirv.of(&shipped_place),               shader.Spirv.of(&shipped_whole_own),
    shader.Spirv.of(&shipped_whole_shown),          shader.Spirv.of(&shipped_placed_vertex),    shader.Spirv.of(&shipped_plain),               shader.Spirv.of(&shipped_placed_shown),
    shader.Spirv.of(&shipped_vertex_texture),       shader.Spirv.of(&shipped_vertex_image),     shader.Spirv.of(&shipped_whole_stored),        shader.Spirv.of(&shipped_extended_stored),
    shader.Spirv.of(&shipped_extended_numbers),
};

/// glslc's own output, at -O, for three textures of whole numbers at the
/// two floats of varying 0: an R8G8B8A8_UINT's red and alpha and an
/// R32_UINT's top 16 bits through the sampler beside each, and an
/// R16G16B16A16_SINT's green fetched at 16 times the floats, each number
/// made a fraction of a power of two (`whole_side` is 16). The V3D reads
/// each through its TMU as its own type of whole numbers, at 32 bits a
/// channel, the sampler being no mediump one (facet 1.242; since 1.90).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform usampler2D bytes;
/// layout(set = 0, binding = 1) uniform isampler2D halves;
/// layout(set = 0, binding = 2) uniform usampler2D words;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     uvec4 b = texture(bytes, at);
///     ivec4 h = texelFetch(halves, ivec2(at * 16.0), 0);
///     uint w = texture(words, at).r;
///     outColor = vec4(float(b.r) / 256.0, float(h.y + 32768) / 65536.0, float(w >> 16) / 65536.0, float(b.a) / 256.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag wholes.frag -o wholes.spv   # 309 words
/// spirv-val --target-env vulkan1.0 wholes.spv            # no output, and 0
/// ```
const shipped_whole_numbers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000004F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000012, 0x00000030, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x00000021, 0x00000000,
    0x00040047, 0x0000000D, 0x00000022, 0x00000000, 0x00040047, 0x00000012,
    0x0000001E, 0x00000000, 0x00040047, 0x0000001C, 0x00000021, 0x00000001,
    0x00040047, 0x0000001C, 0x00000022, 0x00000000, 0x00040047, 0x00000028,
    0x00000021, 0x00000002, 0x00040047, 0x00000028, 0x00000022, 0x00000000,
    0x00040047, 0x00000030, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00090019,
    0x0000000A, 0x00000006, 0x00000001, 0x00000000, 0x00000000, 0x00000000,
    0x00000001, 0x00000000, 0x0003001B, 0x0000000B, 0x0000000A, 0x00040020,
    0x0000000C, 0x00000000, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D,
    0x00000000, 0x00030016, 0x0000000F, 0x00000020, 0x00040017, 0x00000010,
    0x0000000F, 0x00000002, 0x00040020, 0x00000011, 0x00000001, 0x00000010,
    0x0004003B, 0x00000011, 0x00000012, 0x00000001, 0x00040015, 0x00000015,
    0x00000020, 0x00000001, 0x00040017, 0x00000016, 0x00000015, 0x00000004,
    0x00090019, 0x00000019, 0x00000015, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x0000001A, 0x00000019,
    0x00040020, 0x0000001B, 0x00000000, 0x0000001A, 0x0004003B, 0x0000001B,
    0x0000001C, 0x00000000, 0x0004002B, 0x0000000F, 0x0000001F, 0x41800000,
    0x00040017, 0x00000021, 0x00000015, 0x00000002, 0x0004002B, 0x00000015,
    0x00000023, 0x00000000, 0x0004003B, 0x0000000C, 0x00000028, 0x00000000,
    0x00040017, 0x0000002E, 0x0000000F, 0x00000004, 0x00040020, 0x0000002F,
    0x00000003, 0x0000002E, 0x0004003B, 0x0000002F, 0x00000030, 0x00000003,
    0x0004002B, 0x00000015, 0x0000003A, 0x00008000, 0x0004002B, 0x00000015,
    0x00000040, 0x00000010, 0x0004002B, 0x0000000F, 0x0000004D, 0x3B800000,
    0x0004002B, 0x0000000F, 0x0000004E, 0x37800000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x00000010, 0x00000013,
    0x00000012, 0x00050057, 0x00000007, 0x00000014, 0x0000000E, 0x00000013,
    0x0004003D, 0x0000001A, 0x0000001D, 0x0000001C, 0x0005008E, 0x00000010,
    0x00000020, 0x00000013, 0x0000001F, 0x0004006E, 0x00000021, 0x00000022,
    0x00000020, 0x00040064, 0x00000019, 0x00000024, 0x0000001D, 0x0007005F,
    0x00000016, 0x00000025, 0x00000024, 0x00000022, 0x00000002, 0x00000023,
    0x0004003D, 0x0000000B, 0x00000029, 0x00000028, 0x00050057, 0x00000007,
    0x0000002B, 0x00000029, 0x00000013, 0x00050051, 0x00000006, 0x0000002D,
    0x0000002B, 0x00000000, 0x00050051, 0x00000006, 0x00000032, 0x00000014,
    0x00000000, 0x00040070, 0x0000000F, 0x00000033, 0x00000032, 0x00050085,
    0x0000000F, 0x00000035, 0x00000033, 0x0000004D, 0x00050051, 0x00000015,
    0x00000039, 0x00000025, 0x00000001, 0x00050080, 0x00000015, 0x0000003B,
    0x00000039, 0x0000003A, 0x0004006F, 0x0000000F, 0x0000003C, 0x0000003B,
    0x00050085, 0x0000000F, 0x0000003E, 0x0000003C, 0x0000004E, 0x000500C2,
    0x00000006, 0x00000041, 0x0000002D, 0x00000040, 0x00040070, 0x0000000F,
    0x00000042, 0x00000041, 0x00050085, 0x0000000F, 0x00000043, 0x00000042,
    0x0000004E, 0x00050051, 0x00000006, 0x00000046, 0x00000014, 0x00000003,
    0x00040070, 0x0000000F, 0x00000047, 0x00000046, 0x00050085, 0x0000000F,
    0x00000048, 0x00000047, 0x0000004D, 0x00070050, 0x0000002E, 0x00000049,
    0x00000035, 0x0000003E, 0x00000043, 0x00000048, 0x0003003E, 0x00000030,
    0x00000049, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `placedVertex` as a vertex shader: the
/// place moved by the instance's offset times W, and half its x and y
/// plus a half, its z and 1 stored at its vertex index. The V3D stores
/// them through the TMU in both its programs, the binner's and the
/// renderer's (vertexPipelineStoresAndAtomics; facet 1.244; since 1.92).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) buffer Placed { vec4 placed[]; };
/// layout(location = 0) in vec4 p;
/// layout(location = 3) in vec2 moved;
/// void main() {
///     placed[gl_VertexIndex] = vec4(p.xy * 0.5 + 0.5, p.z, 1.0);
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert placed_vertex.vert -o placed_vertex.spv   # 318 words
/// spirv-val --target-env vulkan1.0 placed_vertex.spv                    # no output, and 0
/// ```
const shipped_placed_vertex = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003E, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0009000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000F, 0x00000012, 0x00000029,
    0x0000002D, 0x00040047, 0x00000008, 0x00000006, 0x00000010, 0x00030047,
    0x00000009, 0x00000003, 0x00050048, 0x00000009, 0x00000000, 0x00000023,
    0x00000000, 0x00040047, 0x0000000B, 0x00000021, 0x00000000, 0x00040047,
    0x0000000B, 0x00000022, 0x00000000, 0x00040047, 0x0000000F, 0x0000000B,
    0x0000002A, 0x00040047, 0x00000012, 0x0000001E, 0x00000000, 0x00030047,
    0x00000027, 0x00000002, 0x00050048, 0x00000027, 0x00000000, 0x0000000B,
    0x00000000, 0x00050048, 0x00000027, 0x00000001, 0x0000000B, 0x00000001,
    0x00050048, 0x00000027, 0x00000002, 0x0000000B, 0x00000003, 0x00050048,
    0x00000027, 0x00000003, 0x0000000B, 0x00000004, 0x00040047, 0x0000002D,
    0x0000001E, 0x00000003, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007,
    0x00000006, 0x00000004, 0x0003001D, 0x00000008, 0x00000007, 0x0003001E,
    0x00000009, 0x00000008, 0x00040020, 0x0000000A, 0x00000002, 0x00000009,
    0x0004003B, 0x0000000A, 0x0000000B, 0x00000002, 0x00040015, 0x0000000C,
    0x00000020, 0x00000001, 0x0004002B, 0x0000000C, 0x0000000D, 0x00000000,
    0x00040020, 0x0000000E, 0x00000001, 0x0000000C, 0x0004003B, 0x0000000E,
    0x0000000F, 0x00000001, 0x00040020, 0x00000011, 0x00000001, 0x00000007,
    0x0004003B, 0x00000011, 0x00000012, 0x00000001, 0x00040017, 0x00000013,
    0x00000006, 0x00000002, 0x0004002B, 0x00000006, 0x00000016, 0x3F000000,
    0x00040015, 0x0000001A, 0x00000020, 0x00000000, 0x0004002B, 0x0000001A,
    0x0000001B, 0x00000002, 0x00040020, 0x0000001C, 0x00000001, 0x00000006,
    0x0004002B, 0x00000006, 0x0000001F, 0x3F800000, 0x00040020, 0x00000023,
    0x00000002, 0x00000007, 0x0004002B, 0x0000001A, 0x00000025, 0x00000001,
    0x0004001C, 0x00000026, 0x00000006, 0x00000025, 0x0006001E, 0x00000027,
    0x00000007, 0x00000006, 0x00000026, 0x00000026, 0x00040020, 0x00000028,
    0x00000003, 0x00000027, 0x0004003B, 0x00000028, 0x00000029, 0x00000003,
    0x00040020, 0x0000002C, 0x00000001, 0x00000013, 0x0004003B, 0x0000002C,
    0x0000002D, 0x00000001, 0x0004002B, 0x0000001A, 0x0000002F, 0x00000003,
    0x00040020, 0x0000003B, 0x00000003, 0x00000007, 0x0005002C, 0x00000013,
    0x0000003D, 0x00000016, 0x00000016, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000C,
    0x00000010, 0x0000000F, 0x0004003D, 0x00000007, 0x00000014, 0x00000012,
    0x0007004F, 0x00000013, 0x00000015, 0x00000014, 0x00000014, 0x00000000,
    0x00000001, 0x0005008E, 0x00000013, 0x00000017, 0x00000015, 0x00000016,
    0x00050081, 0x00000013, 0x00000019, 0x00000017, 0x0000003D, 0x00050041,
    0x0000001C, 0x0000001D, 0x00000012, 0x0000001B, 0x0004003D, 0x00000006,
    0x0000001E, 0x0000001D, 0x00050051, 0x00000006, 0x00000020, 0x00000019,
    0x00000000, 0x00050051, 0x00000006, 0x00000021, 0x00000019, 0x00000001,
    0x00070050, 0x00000007, 0x00000022, 0x00000020, 0x00000021, 0x0000001E,
    0x0000001F, 0x00060041, 0x00000023, 0x00000024, 0x0000000B, 0x0000000D,
    0x00000010, 0x0003003E, 0x00000024, 0x00000022, 0x0004003D, 0x00000013,
    0x0000002E, 0x0000002D, 0x00050041, 0x0000001C, 0x00000030, 0x00000012,
    0x0000002F, 0x0004003D, 0x00000006, 0x00000031, 0x00000030, 0x0005008E,
    0x00000013, 0x00000032, 0x0000002E, 0x00000031, 0x00050081, 0x00000013,
    0x00000033, 0x00000015, 0x00000032, 0x00050051, 0x00000006, 0x00000038,
    0x00000033, 0x00000000, 0x00050051, 0x00000006, 0x00000039, 0x00000033,
    0x00000001, 0x00070050, 0x00000007, 0x0000003A, 0x00000038, 0x00000039,
    0x0000001E, 0x00000031, 0x00050041, 0x0000003B, 0x0000003C, 0x00000029,
    0x0000000D, 0x0003003E, 0x0000003C, 0x0000003A, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of a fragment shader of one colour, under
/// which the V3D compiles the vertex program as well (since 1.92).
///
/// ```glsl
/// #version 450
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = vec4(0.25, 0.5, 0.75, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag plain.frag -o plain.spv   # 84 words
/// spirv-val --target-env vulkan1.0 plain.spv            # no output, and 0
/// ```
const shipped_plain = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000000F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0006000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00030010, 0x00000004,
    0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020,
    0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008, 0x00000009,
    0x00000003, 0x0004002B, 0x00000006, 0x0000000A, 0x3E800000, 0x0004002B,
    0x00000006, 0x0000000B, 0x3F000000, 0x0004002B, 0x00000006, 0x0000000C,
    0x3F400000, 0x0004002B, 0x00000006, 0x0000000D, 0x3F800000, 0x0007002C,
    0x00000007, 0x0000000E, 0x0000000A, 0x0000000B, 0x0000000C, 0x0000000D,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0003003E, 0x00000009, 0x0000000E, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `placedShownFragment` as a fragment
/// shader: the six vec4s read back through the TMU (since 1.92).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) readonly buffer Placed { vec4 placed[]; };
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     uint x = uint(gl_FragCoord.x) >> 4;
///     uint y = uint(gl_FragCoord.y) >> 4;
///     outColor = placed[x & 3u] * 0.5 + placed[4u + (y & 1u)] * 0.5;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag placed_shown.frag -o placed_shown.spv   # 245 words
/// spirv-val --target-env vulkan1.0 placed_shown.spv                   # no output, and 0
/// ```
const shipped_placed_shown = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000032, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000C, 0x0000001C, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000C, 0x0000000B, 0x0000000F,
    0x00040047, 0x0000001C, 0x0000001E, 0x00000000, 0x00040047, 0x0000001D,
    0x00000006, 0x00000010, 0x00030047, 0x0000001E, 0x00000003, 0x00040048,
    0x0000001E, 0x00000000, 0x00000018, 0x00050048, 0x0000001E, 0x00000000,
    0x00000023, 0x00000000, 0x00030047, 0x00000020, 0x00000018, 0x00040047,
    0x00000020, 0x00000021, 0x00000000, 0x00040047, 0x00000020, 0x00000022,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00040015, 0x00000006, 0x00000020, 0x00000000, 0x00030016, 0x00000009,
    0x00000020, 0x00040017, 0x0000000A, 0x00000009, 0x00000004, 0x00040020,
    0x0000000B, 0x00000001, 0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C,
    0x00000001, 0x0004002B, 0x00000006, 0x0000000D, 0x00000000, 0x00040020,
    0x0000000E, 0x00000001, 0x00000009, 0x00040015, 0x00000012, 0x00000020,
    0x00000001, 0x0004002B, 0x00000012, 0x00000013, 0x00000004, 0x0004002B,
    0x00000006, 0x00000016, 0x00000001, 0x00040020, 0x0000001B, 0x00000003,
    0x0000000A, 0x0004003B, 0x0000001B, 0x0000001C, 0x00000003, 0x0003001D,
    0x0000001D, 0x0000000A, 0x0003001E, 0x0000001E, 0x0000001D, 0x00040020,
    0x0000001F, 0x00000002, 0x0000001E, 0x0004003B, 0x0000001F, 0x00000020,
    0x00000002, 0x0004002B, 0x00000012, 0x00000021, 0x00000000, 0x0004002B,
    0x00000006, 0x00000023, 0x00000003, 0x00040020, 0x00000025, 0x00000002,
    0x0000000A, 0x0004002B, 0x00000009, 0x00000028, 0x3F000000, 0x0004002B,
    0x00000006, 0x0000002A, 0x00000004, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x00050041, 0x0000000E,
    0x0000000F, 0x0000000C, 0x0000000D, 0x0004003D, 0x00000009, 0x00000010,
    0x0000000F, 0x0004006D, 0x00000006, 0x00000011, 0x00000010, 0x000500C2,
    0x00000006, 0x00000014, 0x00000011, 0x00000013, 0x00050041, 0x0000000E,
    0x00000017, 0x0000000C, 0x00000016, 0x0004003D, 0x00000009, 0x00000018,
    0x00000017, 0x0004006D, 0x00000006, 0x00000019, 0x00000018, 0x000500C2,
    0x00000006, 0x0000001A, 0x00000019, 0x00000013, 0x000500C7, 0x00000006,
    0x00000024, 0x00000014, 0x00000023, 0x00060041, 0x00000025, 0x00000026,
    0x00000020, 0x00000021, 0x00000024, 0x0004003D, 0x0000000A, 0x00000027,
    0x00000026, 0x0005008E, 0x0000000A, 0x00000029, 0x00000027, 0x00000028,
    0x000500C7, 0x00000006, 0x0000002C, 0x0000001A, 0x00000016, 0x00050080,
    0x00000006, 0x0000002D, 0x0000002A, 0x0000002C, 0x00060041, 0x00000025,
    0x0000002E, 0x00000020, 0x00000021, 0x0000002D, 0x0004003D, 0x0000000A,
    0x0000002F, 0x0000002E, 0x0005008E, 0x0000000A, 0x00000030, 0x0000002F,
    0x00000028, 0x00050081, 0x0000000A, 0x00000031, 0x00000029, 0x00000030,
    0x0003003E, 0x0000001C, 0x00000031, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `vertexTextureVertex` as a vertex
/// shader: a texel sampled through the TMU at each vertex, at the first
/// level (since 1.95).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec4 p;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) out vec4 color;
/// void main() {
///     color = textureLod(tex, p.xy * 0.5 + 0.5, 0.0);
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert vertex_texture.vert -o vertex_texture.spv   # 288 words
/// spirv-val --target-env vulkan1.0 vertex_texture.spv                      # no output, and 0
/// ```
const shipped_vertex_texture = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000037, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0009000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000010, 0x0000001F,
    0x00000025, 0x00040047, 0x00000009, 0x0000001E, 0x00000000, 0x00040047,
    0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D, 0x00000022,
    0x00000000, 0x00040047, 0x00000010, 0x0000001E, 0x00000000, 0x00030047,
    0x0000001D, 0x00000002, 0x00050048, 0x0000001D, 0x00000000, 0x0000000B,
    0x00000000, 0x00050048, 0x0000001D, 0x00000001, 0x0000000B, 0x00000001,
    0x00050048, 0x0000001D, 0x00000002, 0x0000000B, 0x00000003, 0x00050048,
    0x0000001D, 0x00000003, 0x0000000B, 0x00000004, 0x00040047, 0x00000025,
    0x0000001E, 0x00000003, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007,
    0x00000006, 0x00000004, 0x00040020, 0x00000008, 0x00000003, 0x00000007,
    0x0004003B, 0x00000008, 0x00000009, 0x00000003, 0x00090019, 0x0000000A,
    0x00000006, 0x00000001, 0x00000000, 0x00000000, 0x00000000, 0x00000001,
    0x00000000, 0x0003001B, 0x0000000B, 0x0000000A, 0x00040020, 0x0000000C,
    0x00000000, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000000,
    0x00040020, 0x0000000F, 0x00000001, 0x00000007, 0x0004003B, 0x0000000F,
    0x00000010, 0x00000001, 0x00040017, 0x00000011, 0x00000006, 0x00000002,
    0x0004002B, 0x00000006, 0x00000014, 0x3F000000, 0x0004002B, 0x00000006,
    0x00000018, 0x00000000, 0x00040015, 0x0000001A, 0x00000020, 0x00000000,
    0x0004002B, 0x0000001A, 0x0000001B, 0x00000001, 0x0004001C, 0x0000001C,
    0x00000006, 0x0000001B, 0x0006001E, 0x0000001D, 0x00000007, 0x00000006,
    0x0000001C, 0x0000001C, 0x00040020, 0x0000001E, 0x00000003, 0x0000001D,
    0x0004003B, 0x0000001E, 0x0000001F, 0x00000003, 0x00040015, 0x00000020,
    0x00000020, 0x00000001, 0x0004002B, 0x00000020, 0x00000021, 0x00000000,
    0x00040020, 0x00000024, 0x00000001, 0x00000011, 0x0004003B, 0x00000024,
    0x00000025, 0x00000001, 0x0004002B, 0x0000001A, 0x00000027, 0x00000003,
    0x00040020, 0x00000028, 0x00000001, 0x00000006, 0x0004002B, 0x0000001A,
    0x0000002D, 0x00000002, 0x0005002C, 0x00000011, 0x00000036, 0x00000014,
    0x00000014, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D,
    0x0004003D, 0x00000007, 0x00000012, 0x00000010, 0x0007004F, 0x00000011,
    0x00000013, 0x00000012, 0x00000012, 0x00000000, 0x00000001, 0x0005008E,
    0x00000011, 0x00000015, 0x00000013, 0x00000014, 0x00050081, 0x00000011,
    0x00000017, 0x00000015, 0x00000036, 0x00070058, 0x00000007, 0x00000019,
    0x0000000E, 0x00000017, 0x00000002, 0x00000018, 0x0003003E, 0x00000009,
    0x00000019, 0x0004003D, 0x00000011, 0x00000026, 0x00000025, 0x00050041,
    0x00000028, 0x00000029, 0x00000010, 0x00000027, 0x0004003D, 0x00000006,
    0x0000002A, 0x00000029, 0x0005008E, 0x00000011, 0x0000002B, 0x00000026,
    0x0000002A, 0x00050081, 0x00000011, 0x0000002C, 0x00000013, 0x0000002B,
    0x00050041, 0x00000028, 0x0000002E, 0x00000010, 0x0000002D, 0x0004003D,
    0x00000006, 0x0000002F, 0x0000002E, 0x00050051, 0x00000006, 0x00000032,
    0x0000002C, 0x00000000, 0x00050051, 0x00000006, 0x00000033, 0x0000002C,
    0x00000001, 0x00070050, 0x00000007, 0x00000034, 0x00000032, 0x00000033,
    0x0000002F, 0x0000002A, 0x00050041, 0x00000008, 0x00000035, 0x0000001F,
    0x00000021, 0x0003003E, 0x00000035, 0x00000034, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `vertexImageVertex` as a vertex
/// shader: a texel of an R8G8B8A8 storage image loaded at each vertex
/// and one stored, each through the TMU (since 1.95).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0, rgba8) uniform image2D img;
/// layout(location = 0) in vec4 p;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) out vec4 color;
/// void main() {
///     color = imageLoad(img, ivec2((p.xy * 0.5 + 0.5) * 64.0));
///     imageStore(img, ivec2(gl_VertexIndex, 0), vec4(p.xy * 0.5 + 0.5, p.z, 1.0));
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert vertex_image.vert -o vertex_image.spv   # 347 words
/// spirv-val --target-env vulkan1.0 vertex_image.spv                    # no output, and 0
/// ```
const shipped_vertex_image = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000049, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000000F, 0x0000001F,
    0x00000035, 0x00000039, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000C, 0x00000021, 0x00000000, 0x00040047, 0x0000000C,
    0x00000022, 0x00000000, 0x00040047, 0x0000000F, 0x0000001E, 0x00000000,
    0x00040047, 0x0000001F, 0x0000000B, 0x0000002A, 0x00030047, 0x00000033,
    0x00000002, 0x00050048, 0x00000033, 0x00000000, 0x0000000B, 0x00000000,
    0x00050048, 0x00000033, 0x00000001, 0x0000000B, 0x00000001, 0x00050048,
    0x00000033, 0x00000002, 0x0000000B, 0x00000003, 0x00050048, 0x00000033,
    0x00000003, 0x0000000B, 0x00000004, 0x00040047, 0x00000039, 0x0000001E,
    0x00000003, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B,
    0x00000008, 0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006,
    0x00000001, 0x00000000, 0x00000000, 0x00000000, 0x00000002, 0x00000004,
    0x00040020, 0x0000000B, 0x00000000, 0x0000000A, 0x0004003B, 0x0000000B,
    0x0000000C, 0x00000000, 0x00040020, 0x0000000E, 0x00000001, 0x00000007,
    0x0004003B, 0x0000000E, 0x0000000F, 0x00000001, 0x00040017, 0x00000010,
    0x00000006, 0x00000002, 0x0004002B, 0x00000006, 0x00000013, 0x3F000000,
    0x0004002B, 0x00000006, 0x00000017, 0x42800000, 0x00040015, 0x00000019,
    0x00000020, 0x00000001, 0x00040017, 0x0000001A, 0x00000019, 0x00000002,
    0x00040020, 0x0000001E, 0x00000001, 0x00000019, 0x0004003B, 0x0000001E,
    0x0000001F, 0x00000001, 0x0004002B, 0x00000019, 0x00000021, 0x00000000,
    0x00040015, 0x00000028, 0x00000020, 0x00000000, 0x0004002B, 0x00000028,
    0x00000029, 0x00000002, 0x00040020, 0x0000002A, 0x00000001, 0x00000006,
    0x0004002B, 0x00000006, 0x0000002D, 0x3F800000, 0x0004002B, 0x00000028,
    0x00000031, 0x00000001, 0x0004001C, 0x00000032, 0x00000006, 0x00000031,
    0x0006001E, 0x00000033, 0x00000007, 0x00000006, 0x00000032, 0x00000032,
    0x00040020, 0x00000034, 0x00000003, 0x00000033, 0x0004003B, 0x00000034,
    0x00000035, 0x00000003, 0x00040020, 0x00000038, 0x00000001, 0x00000010,
    0x0004003B, 0x00000038, 0x00000039, 0x00000001, 0x0004002B, 0x00000028,
    0x0000003B, 0x00000003, 0x0005002C, 0x00000010, 0x00000048, 0x00000013,
    0x00000013, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x0000000A, 0x0000000D, 0x0000000C,
    0x0004003D, 0x00000007, 0x00000011, 0x0000000F, 0x0007004F, 0x00000010,
    0x00000012, 0x00000011, 0x00000011, 0x00000000, 0x00000001, 0x0005008E,
    0x00000010, 0x00000014, 0x00000012, 0x00000013, 0x00050081, 0x00000010,
    0x00000016, 0x00000014, 0x00000048, 0x0005008E, 0x00000010, 0x00000018,
    0x00000016, 0x00000017, 0x0004006E, 0x0000001A, 0x0000001B, 0x00000018,
    0x00050062, 0x00000007, 0x0000001C, 0x0000000D, 0x0000001B, 0x0003003E,
    0x00000009, 0x0000001C, 0x0004003D, 0x0000000A, 0x0000001D, 0x0000000C,
    0x0004003D, 0x00000019, 0x00000020, 0x0000001F, 0x00050050, 0x0000001A,
    0x00000022, 0x00000020, 0x00000021, 0x00050041, 0x0000002A, 0x0000002B,
    0x0000000F, 0x00000029, 0x0004003D, 0x00000006, 0x0000002C, 0x0000002B,
    0x00050051, 0x00000006, 0x0000002E, 0x00000016, 0x00000000, 0x00050051,
    0x00000006, 0x0000002F, 0x00000016, 0x00000001, 0x00070050, 0x00000007,
    0x00000030, 0x0000002E, 0x0000002F, 0x0000002C, 0x0000002D, 0x00040063,
    0x0000001D, 0x00000022, 0x00000030, 0x0004003D, 0x00000010, 0x0000003A,
    0x00000039, 0x00050041, 0x0000002A, 0x0000003C, 0x0000000F, 0x0000003B,
    0x0004003D, 0x00000006, 0x0000003D, 0x0000003C, 0x0005008E, 0x00000010,
    0x0000003E, 0x0000003A, 0x0000003D, 0x00050081, 0x00000010, 0x0000003F,
    0x00000012, 0x0000003E, 0x00050051, 0x00000006, 0x00000044, 0x0000003F,
    0x00000000, 0x00050051, 0x00000006, 0x00000045, 0x0000003F, 0x00000001,
    0x00070050, 0x00000007, 0x00000046, 0x00000044, 0x00000045, 0x0000002C,
    0x0000003D, 0x00050041, 0x00000008, 0x00000047, 0x00000035, 0x00000021,
    0x0003003E, 0x00000047, 0x00000046, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `wholeStored` as a compute program:
/// three storage images of whole numbers, each texel read and written
/// back through the TMU, two words of halves of the first two and four
/// words of the third (facet 1.247; since 1.96).
///
/// ```glsl
/// #version 450
/// layout(local_size_x = 8, local_size_y = 8) in;
/// layout(set = 0, binding = 0, rgba8ui) uniform uimage2D bytes;
/// layout(set = 0, binding = 1, rgba16i) uniform iimage2D halves;
/// layout(set = 0, binding = 2, r32ui) uniform uimage2D word;
/// void main() {
///     ivec2 at = ivec2(gl_GlobalInvocationID.xy);
///     imageStore(bytes, at, uvec4(255) - imageLoad(bytes, at).wzyx);
///     imageStore(halves, at, imageLoad(halves, at) >> 2);
///     imageStore(word, at, imageLoad(word, at) ^ uvec4(0xFFFF0000u));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp whole_stored.comp -o whole_stored.spv   # 298 words
/// spirv-val --target-env vulkan1.0 whole_stored.spv                    # no output, and 0
/// ```
const shipped_whole_stored = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003A, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0006000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00060010, 0x00000004,
    0x00000011, 0x00000008, 0x00000008, 0x00000001, 0x00040047, 0x0000000D,
    0x0000000B, 0x0000001C, 0x00040047, 0x00000014, 0x00000021, 0x00000000,
    0x00040047, 0x00000014, 0x00000022, 0x00000000, 0x00040047, 0x00000021,
    0x00000021, 0x00000001, 0x00040047, 0x00000021, 0x00000022, 0x00000000,
    0x00040047, 0x0000002D, 0x00000021, 0x00000002, 0x00040047, 0x0000002D,
    0x00000022, 0x00000000, 0x00040047, 0x00000038, 0x0000000B, 0x00000019,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015,
    0x00000006, 0x00000020, 0x00000001, 0x00040017, 0x00000007, 0x00000006,
    0x00000002, 0x00040015, 0x0000000A, 0x00000020, 0x00000000, 0x00040017,
    0x0000000B, 0x0000000A, 0x00000003, 0x00040020, 0x0000000C, 0x00000001,
    0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000001, 0x00040017,
    0x0000000E, 0x0000000A, 0x00000002, 0x00090019, 0x00000012, 0x0000000A,
    0x00000001, 0x00000000, 0x00000000, 0x00000000, 0x00000002, 0x00000020,
    0x00040020, 0x00000013, 0x00000000, 0x00000012, 0x0004003B, 0x00000013,
    0x00000014, 0x00000000, 0x00040017, 0x00000017, 0x0000000A, 0x00000004,
    0x0004002B, 0x0000000A, 0x00000018, 0x000000FF, 0x0007002C, 0x00000017,
    0x00000019, 0x00000018, 0x00000018, 0x00000018, 0x00000018, 0x00090019,
    0x0000001F, 0x00000006, 0x00000001, 0x00000000, 0x00000000, 0x00000000,
    0x00000002, 0x00000016, 0x00040020, 0x00000020, 0x00000000, 0x0000001F,
    0x0004003B, 0x00000020, 0x00000021, 0x00000000, 0x00040017, 0x00000026,
    0x00000006, 0x00000004, 0x0004002B, 0x00000006, 0x00000028, 0x00000002,
    0x00090019, 0x0000002B, 0x0000000A, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000002, 0x00000021, 0x00040020, 0x0000002C, 0x00000000,
    0x0000002B, 0x0004003B, 0x0000002C, 0x0000002D, 0x00000000, 0x0004002B,
    0x0000000A, 0x00000033, 0xFFFF0000, 0x0007002C, 0x00000017, 0x00000034,
    0x00000033, 0x00000033, 0x00000033, 0x00000033, 0x0004002B, 0x0000000A,
    0x00000036, 0x00000008, 0x0004002B, 0x0000000A, 0x00000037, 0x00000001,
    0x0006002C, 0x0000000B, 0x00000038, 0x00000036, 0x00000036, 0x00000037,
    0x0007002C, 0x00000026, 0x00000039, 0x00000028, 0x00000028, 0x00000028,
    0x00000028, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000F, 0x0000000D,
    0x0007004F, 0x0000000E, 0x00000010, 0x0000000F, 0x0000000F, 0x00000000,
    0x00000001, 0x0004007C, 0x00000007, 0x00000011, 0x00000010, 0x0004003D,
    0x00000012, 0x00000015, 0x00000014, 0x0004003D, 0x00000012, 0x0000001A,
    0x00000014, 0x00050062, 0x00000017, 0x0000001C, 0x0000001A, 0x00000011,
    0x0009004F, 0x00000017, 0x0000001D, 0x0000001C, 0x0000001C, 0x00000003,
    0x00000002, 0x00000001, 0x00000000, 0x00050082, 0x00000017, 0x0000001E,
    0x00000019, 0x0000001D, 0x00040063, 0x00000015, 0x00000011, 0x0000001E,
    0x0004003D, 0x0000001F, 0x00000022, 0x00000021, 0x0004003D, 0x0000001F,
    0x00000024, 0x00000021, 0x00050062, 0x00000026, 0x00000027, 0x00000024,
    0x00000011, 0x000500C3, 0x00000026, 0x0000002A, 0x00000027, 0x00000039,
    0x00040063, 0x00000022, 0x00000011, 0x0000002A, 0x0004003D, 0x0000002B,
    0x0000002E, 0x0000002D, 0x0004003D, 0x0000002B, 0x00000030, 0x0000002D,
    0x00050062, 0x00000017, 0x00000032, 0x00000030, 0x00000011, 0x000500C6,
    0x00000017, 0x00000035, 0x00000032, 0x00000034, 0x00040063, 0x0000002E,
    0x00000011, 0x00000035, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `extendedStored` as a compute program:
/// five storage images of StorageImageExtendedFormats, each texel read
/// and written back through the TMU (facet 1.248; since 1.97).
///
/// ```glsl
/// #version 450
/// layout(local_size_x = 8, local_size_y = 8) in;
/// layout(set = 0, binding = 0, r8) uniform image2D red;
/// layout(set = 0, binding = 1, r11f_g11f_b10f) uniform image2D small;
/// layout(set = 0, binding = 2, rg8ui) uniform uimage2D pairs;
/// layout(set = 0, binding = 3, r16i) uniform iimage2D half1;
/// layout(set = 0, binding = 4, rg32ui) uniform uimage2D words;
/// void main() {
///     ivec2 at = ivec2(gl_GlobalInvocationID.xy);
///     imageStore(red, at, vec4(1.0) - imageLoad(red, at));
///     vec4 s = imageLoad(small, at);
///     imageStore(small, at, vec4(s.g, s.r, s.b, 0.0) * 0.5);
///     imageStore(pairs, at, uvec4(255) - imageLoad(pairs, at).yxzw);
///     imageStore(half1, at, imageLoad(half1, at) >> 1);
///     imageStore(words, at, imageLoad(words, at).yxzw ^ uvec4(0x80000001u, 0x00FF00FFu, 0u, 0u));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp extended_stored.comp -o extended_stored.spv   # 459 words
/// spirv-val --target-env vulkan1.0 extended_stored.spv                       # no output, and 0
/// ```
const shipped_extended_stored = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000063, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000031, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0006000F, 0x00000005, 0x00000004, 0x6E69616D, 0x00000000, 0x0000000D,
    0x00060010, 0x00000004, 0x00000011, 0x00000008, 0x00000008, 0x00000001,
    0x00040047, 0x0000000D, 0x0000000B, 0x0000001C, 0x00040047, 0x00000015,
    0x00000021, 0x00000000, 0x00040047, 0x00000015, 0x00000022, 0x00000000,
    0x00040047, 0x00000023, 0x00000021, 0x00000001, 0x00040047, 0x00000023,
    0x00000022, 0x00000000, 0x00040047, 0x00000039, 0x00000021, 0x00000002,
    0x00040047, 0x00000039, 0x00000022, 0x00000000, 0x00040047, 0x00000046,
    0x00000021, 0x00000003, 0x00040047, 0x00000046, 0x00000022, 0x00000000,
    0x00040047, 0x00000052, 0x00000021, 0x00000004, 0x00040047, 0x00000052,
    0x00000022, 0x00000000, 0x00040047, 0x0000005E, 0x0000000B, 0x00000019,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015,
    0x00000006, 0x00000020, 0x00000001, 0x00040017, 0x00000007, 0x00000006,
    0x00000002, 0x00040015, 0x0000000A, 0x00000020, 0x00000000, 0x00040017,
    0x0000000B, 0x0000000A, 0x00000003, 0x00040020, 0x0000000C, 0x00000001,
    0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000001, 0x00040017,
    0x0000000E, 0x0000000A, 0x00000002, 0x00030016, 0x00000012, 0x00000020,
    0x00090019, 0x00000013, 0x00000012, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000002, 0x0000000F, 0x00040020, 0x00000014, 0x00000000,
    0x00000013, 0x0004003B, 0x00000014, 0x00000015, 0x00000000, 0x00040017,
    0x00000018, 0x00000012, 0x00000004, 0x0004002B, 0x00000012, 0x00000019,
    0x3F800000, 0x0007002C, 0x00000018, 0x0000001A, 0x00000019, 0x00000019,
    0x00000019, 0x00000019, 0x00090019, 0x00000021, 0x00000012, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000002, 0x00000008, 0x00040020,
    0x00000022, 0x00000000, 0x00000021, 0x0004003B, 0x00000022, 0x00000023,
    0x00000000, 0x0004002B, 0x0000000A, 0x00000029, 0x00000001, 0x0004002B,
    0x0000000A, 0x0000002D, 0x00000000, 0x0004002B, 0x00000012, 0x00000033,
    0x00000000, 0x0004002B, 0x00000012, 0x00000035, 0x3F000000, 0x00090019,
    0x00000037, 0x0000000A, 0x00000001, 0x00000000, 0x00000000, 0x00000000,
    0x00000002, 0x00000025, 0x00040020, 0x00000038, 0x00000000, 0x00000037,
    0x0004003B, 0x00000038, 0x00000039, 0x00000000, 0x00040017, 0x0000003C,
    0x0000000A, 0x00000004, 0x0004002B, 0x0000000A, 0x0000003D, 0x000000FF,
    0x0007002C, 0x0000003C, 0x0000003E, 0x0000003D, 0x0000003D, 0x0000003D,
    0x0000003D, 0x00090019, 0x00000044, 0x00000006, 0x00000001, 0x00000000,
    0x00000000, 0x00000000, 0x00000002, 0x0000001C, 0x00040020, 0x00000045,
    0x00000000, 0x00000044, 0x0004003B, 0x00000045, 0x00000046, 0x00000000,
    0x00040017, 0x0000004B, 0x00000006, 0x00000004, 0x0004002B, 0x00000006,
    0x0000004D, 0x00000001, 0x00090019, 0x00000050, 0x0000000A, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000002, 0x00000023, 0x00040020,
    0x00000051, 0x00000000, 0x00000050, 0x0004003B, 0x00000051, 0x00000052,
    0x00000000, 0x0004002B, 0x0000000A, 0x00000059, 0x80000001, 0x0004002B,
    0x0000000A, 0x0000005A, 0x00FF00FF, 0x0007002C, 0x0000003C, 0x0000005B,
    0x00000059, 0x0000005A, 0x0000002D, 0x0000002D, 0x0004002B, 0x0000000A,
    0x0000005D, 0x00000008, 0x0006002C, 0x0000000B, 0x0000005E, 0x0000005D,
    0x0000005D, 0x00000029, 0x0007002C, 0x0000004B, 0x00000062, 0x0000004D,
    0x0000004D, 0x0000004D, 0x0000004D, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B,
    0x0000000F, 0x0000000D, 0x0007004F, 0x0000000E, 0x00000010, 0x0000000F,
    0x0000000F, 0x00000000, 0x00000001, 0x0004007C, 0x00000007, 0x00000011,
    0x00000010, 0x0004003D, 0x00000013, 0x00000016, 0x00000015, 0x0004003D,
    0x00000013, 0x0000001B, 0x00000015, 0x00050062, 0x00000018, 0x0000001D,
    0x0000001B, 0x00000011, 0x00050083, 0x00000018, 0x0000001E, 0x0000001A,
    0x0000001D, 0x00040063, 0x00000016, 0x00000011, 0x0000001E, 0x0004003D,
    0x00000021, 0x00000024, 0x00000023, 0x00050062, 0x00000018, 0x00000026,
    0x00000024, 0x00000011, 0x0004003D, 0x00000021, 0x00000027, 0x00000023,
    0x00050051, 0x00000012, 0x0000002C, 0x00000026, 0x00000001, 0x00050051,
    0x00000012, 0x0000002F, 0x00000026, 0x00000000, 0x00050051, 0x00000012,
    0x00000032, 0x00000026, 0x00000002, 0x00070050, 0x00000018, 0x00000034,
    0x0000002C, 0x0000002F, 0x00000032, 0x00000033, 0x0005008E, 0x00000018,
    0x00000036, 0x00000034, 0x00000035, 0x00040063, 0x00000027, 0x00000011,
    0x00000036, 0x0004003D, 0x00000037, 0x0000003A, 0x00000039, 0x0004003D,
    0x00000037, 0x0000003F, 0x00000039, 0x00050062, 0x0000003C, 0x00000041,
    0x0000003F, 0x00000011, 0x0009004F, 0x0000003C, 0x00000042, 0x00000041,
    0x00000041, 0x00000001, 0x00000000, 0x00000002, 0x00000003, 0x00050082,
    0x0000003C, 0x00000043, 0x0000003E, 0x00000042, 0x00040063, 0x0000003A,
    0x00000011, 0x00000043, 0x0004003D, 0x00000044, 0x00000047, 0x00000046,
    0x0004003D, 0x00000044, 0x00000049, 0x00000046, 0x00050062, 0x0000004B,
    0x0000004C, 0x00000049, 0x00000011, 0x000500C3, 0x0000004B, 0x0000004F,
    0x0000004C, 0x00000062, 0x00040063, 0x00000047, 0x00000011, 0x0000004F,
    0x0004003D, 0x00000050, 0x00000053, 0x00000052, 0x0004003D, 0x00000050,
    0x00000055, 0x00000052, 0x00050062, 0x0000003C, 0x00000057, 0x00000055,
    0x00000011, 0x0009004F, 0x0000003C, 0x00000058, 0x00000057, 0x00000057,
    0x00000001, 0x00000000, 0x00000002, 0x00000003, 0x000500C6, 0x0000003C,
    0x0000005C, 0x00000058, 0x0000005B, 0x00040063, 0x00000053, 0x00000011,
    0x0000005C, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `extendedNumbersFragment`: the five
/// textures of "shipped extended stored" fetched at the texel the
/// varying names and mixed into a colour (since 1.97).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D red;
/// layout(set = 0, binding = 1) uniform sampler2D small;
/// layout(set = 0, binding = 2) uniform usampler2D pairs;
/// layout(set = 0, binding = 3) uniform isampler2D half1;
/// layout(set = 0, binding = 4) uniform usampler2D words;
/// layout(location = 0) in vec2 uv;
/// layout(location = 0) out vec4 color;
/// void main() {
///     ivec2 at = ivec2(uv * 16.0);
///     vec3 s = texelFetch(small, at, 0).rgb;
///     uvec2 p = texelFetch(pairs, at, 0).xy;
///     uint h = uint(texelFetch(half1, at, 0).x);
///     uvec2 w = texelFetch(words, at, 0).xy;
///     uint mixed = p.x ^ (p.y << 8) ^ h ^ w.x ^ w.y ^ (w.x >> 16) ^ (w.y >> 16);
///     color = vec4(texelFetch(red, at, 0).r, s.r * 0.5 + s.g, s.b * 2.0, float((mixed ^ (mixed >> 8)) & 0xFFu) / 256.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag extended_numbers.frag -o extended_numbers.spv   # 466 words
/// spirv-val --target-env vulkan1.0 extended_numbers.spv                        # no output, and 0
/// ```
const shipped_extended_numbers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000086, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x0000005E, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x00000018, 0x00000021, 0x00000001, 0x00040047, 0x00000018,
    0x00000022, 0x00000000, 0x00040047, 0x00000027, 0x00000021, 0x00000002,
    0x00040047, 0x00000027, 0x00000022, 0x00000000, 0x00040047, 0x00000033,
    0x00000021, 0x00000003, 0x00040047, 0x00000033, 0x00000022, 0x00000000,
    0x00040047, 0x0000003D, 0x00000021, 0x00000004, 0x00040047, 0x0000003D,
    0x00000022, 0x00000000, 0x00040047, 0x0000005E, 0x0000001E, 0x00000000,
    0x00040047, 0x0000005F, 0x00000021, 0x00000000, 0x00040047, 0x0000005F,
    0x00000022, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000001, 0x00040017,
    0x00000007, 0x00000006, 0x00000002, 0x00030016, 0x0000000A, 0x00000020,
    0x00040017, 0x0000000B, 0x0000000A, 0x00000002, 0x00040020, 0x0000000C,
    0x00000001, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000001,
    0x0004002B, 0x0000000A, 0x0000000F, 0x41800000, 0x00090019, 0x00000015,
    0x0000000A, 0x00000001, 0x00000000, 0x00000000, 0x00000000, 0x00000001,
    0x00000000, 0x0003001B, 0x00000016, 0x00000015, 0x00040020, 0x00000017,
    0x00000000, 0x00000016, 0x0004003B, 0x00000017, 0x00000018, 0x00000000,
    0x0004002B, 0x00000006, 0x0000001B, 0x00000000, 0x00040017, 0x0000001D,
    0x0000000A, 0x00000004, 0x00040015, 0x00000020, 0x00000020, 0x00000000,
    0x00090019, 0x00000024, 0x00000020, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x00000025, 0x00000024,
    0x00040020, 0x00000026, 0x00000000, 0x00000025, 0x0004003B, 0x00000026,
    0x00000027, 0x00000000, 0x00040017, 0x0000002B, 0x00000020, 0x00000004,
    0x00090019, 0x00000030, 0x00000006, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x00000031, 0x00000030,
    0x00040020, 0x00000032, 0x00000000, 0x00000031, 0x0004003B, 0x00000032,
    0x00000033, 0x00000000, 0x00040017, 0x00000037, 0x00000006, 0x00000004,
    0x0004003B, 0x00000026, 0x0000003D, 0x00000000, 0x0004002B, 0x00000006,
    0x00000049, 0x00000008, 0x0004002B, 0x00000006, 0x00000056, 0x00000010,
    0x00040020, 0x0000005D, 0x00000003, 0x0000001D, 0x0004003B, 0x0000005D,
    0x0000005E, 0x00000003, 0x0004003B, 0x00000017, 0x0000005F, 0x00000000,
    0x0004002B, 0x0000000A, 0x00000068, 0x3F000000, 0x0004002B, 0x0000000A,
    0x00000070, 0x40000000, 0x0004002B, 0x00000020, 0x00000076, 0x000000FF,
    0x0004002B, 0x0000000A, 0x00000085, 0x3B800000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0005008E, 0x0000000B, 0x00000010,
    0x0000000E, 0x0000000F, 0x0004006E, 0x00000007, 0x00000011, 0x00000010,
    0x0004003D, 0x00000016, 0x00000019, 0x00000018, 0x00040064, 0x00000015,
    0x0000001C, 0x00000019, 0x0007005F, 0x0000001D, 0x0000001E, 0x0000001C,
    0x00000011, 0x00000002, 0x0000001B, 0x0004003D, 0x00000025, 0x00000028,
    0x00000027, 0x00040064, 0x00000024, 0x0000002A, 0x00000028, 0x0007005F,
    0x0000002B, 0x0000002C, 0x0000002A, 0x00000011, 0x00000002, 0x0000001B,
    0x0004003D, 0x00000031, 0x00000034, 0x00000033, 0x00040064, 0x00000030,
    0x00000036, 0x00000034, 0x0007005F, 0x00000037, 0x00000038, 0x00000036,
    0x00000011, 0x00000002, 0x0000001B, 0x00050051, 0x00000006, 0x0000003A,
    0x00000038, 0x00000000, 0x0004007C, 0x00000020, 0x0000003B, 0x0000003A,
    0x0004003D, 0x00000025, 0x0000003E, 0x0000003D, 0x00040064, 0x00000024,
    0x00000040, 0x0000003E, 0x0007005F, 0x0000002B, 0x00000041, 0x00000040,
    0x00000011, 0x00000002, 0x0000001B, 0x00050051, 0x00000020, 0x00000045,
    0x0000002C, 0x00000000, 0x00050051, 0x00000020, 0x00000048, 0x0000002C,
    0x00000001, 0x000500C4, 0x00000020, 0x0000004A, 0x00000048, 0x00000049,
    0x000500C6, 0x00000020, 0x0000004B, 0x00000045, 0x0000004A, 0x000500C6,
    0x00000020, 0x0000004D, 0x0000004B, 0x0000003B, 0x00050051, 0x00000020,
    0x0000004F, 0x00000041, 0x00000000, 0x000500C6, 0x00000020, 0x00000050,
    0x0000004D, 0x0000004F, 0x00050051, 0x00000020, 0x00000052, 0x00000041,
    0x00000001, 0x000500C6, 0x00000020, 0x00000053, 0x00000050, 0x00000052,
    0x000500C2, 0x00000020, 0x00000057, 0x0000004F, 0x00000056, 0x000500C6,
    0x00000020, 0x00000058, 0x00000053, 0x00000057, 0x000500C2, 0x00000020,
    0x0000005B, 0x00000052, 0x00000056, 0x000500C6, 0x00000020, 0x0000005C,
    0x00000058, 0x0000005B, 0x0004003D, 0x00000016, 0x00000060, 0x0000005F,
    0x00040064, 0x00000015, 0x00000062, 0x00000060, 0x0007005F, 0x0000001D,
    0x00000063, 0x00000062, 0x00000011, 0x00000002, 0x0000001B, 0x00050051,
    0x0000000A, 0x00000064, 0x00000063, 0x00000000, 0x00050051, 0x0000000A,
    0x00000067, 0x0000001E, 0x00000000, 0x00050085, 0x0000000A, 0x00000069,
    0x00000067, 0x00000068, 0x00050051, 0x0000000A, 0x0000006B, 0x0000001E,
    0x00000001, 0x00050081, 0x0000000A, 0x0000006C, 0x00000069, 0x0000006B,
    0x00050051, 0x0000000A, 0x0000006F, 0x0000001E, 0x00000002, 0x00050085,
    0x0000000A, 0x00000071, 0x0000006F, 0x00000070, 0x000500C2, 0x00000020,
    0x00000074, 0x0000005C, 0x00000049, 0x000500C6, 0x00000020, 0x00000075,
    0x0000005C, 0x00000074, 0x000500C7, 0x00000020, 0x00000077, 0x00000075,
    0x00000076, 0x00040070, 0x0000000A, 0x00000078, 0x00000077, 0x00050085,
    0x0000000A, 0x0000007A, 0x00000078, 0x00000085, 0x00070050, 0x0000001D,
    0x0000007B, 0x00000064, 0x0000006C, 0x00000071, 0x0000007A, 0x0003003E,
    0x0000005E, 0x0000007B, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `placeVertex` as a vertex shader: the
/// place moved by the instance's offset times W, and no varying. A
/// program that reads an input attachment through the TMU reads the
/// layer, which a vertex function run on the CPU does not lay down: the
/// V3D draws it under a vertex program it compiled, which writes the
/// layer as its first varying (`driver.compiled`; facet 1.215; since
/// 1.91).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 p;
/// layout(location = 3) in vec2 moved;
/// void main() {
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert place.vert -o place.spv   # 214 words
/// spirv-val --target-env vulkan1.0 place.spv            # no output, and 0
/// ```
const shipped_place = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000028, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0008000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x00000016,
    0x00030047, 0x0000000B, 0x00000002, 0x00050048, 0x0000000B, 0x00000000,
    0x0000000B, 0x00000000, 0x00050048, 0x0000000B, 0x00000001, 0x0000000B,
    0x00000001, 0x00050048, 0x0000000B, 0x00000002, 0x0000000B, 0x00000003,
    0x00050048, 0x0000000B, 0x00000003, 0x0000000B, 0x00000004, 0x00040047,
    0x00000011, 0x0000001E, 0x00000000, 0x00040047, 0x00000016, 0x0000001E,
    0x00000003, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040015, 0x00000008, 0x00000020, 0x00000000, 0x0004002B,
    0x00000008, 0x00000009, 0x00000001, 0x0004001C, 0x0000000A, 0x00000006,
    0x00000009, 0x0006001E, 0x0000000B, 0x00000007, 0x00000006, 0x0000000A,
    0x0000000A, 0x00040020, 0x0000000C, 0x00000003, 0x0000000B, 0x0004003B,
    0x0000000C, 0x0000000D, 0x00000003, 0x00040015, 0x0000000E, 0x00000020,
    0x00000001, 0x0004002B, 0x0000000E, 0x0000000F, 0x00000000, 0x00040020,
    0x00000010, 0x00000001, 0x00000007, 0x0004003B, 0x00000010, 0x00000011,
    0x00000001, 0x00040017, 0x00000012, 0x00000006, 0x00000002, 0x00040020,
    0x00000015, 0x00000001, 0x00000012, 0x0004003B, 0x00000015, 0x00000016,
    0x00000001, 0x0004002B, 0x00000008, 0x00000018, 0x00000003, 0x00040020,
    0x00000019, 0x00000001, 0x00000006, 0x0004002B, 0x00000008, 0x0000001E,
    0x00000002, 0x00040020, 0x00000026, 0x00000003, 0x00000007, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x00000007, 0x00000013, 0x00000011, 0x0007004F, 0x00000012,
    0x00000014, 0x00000013, 0x00000013, 0x00000000, 0x00000001, 0x0004003D,
    0x00000012, 0x00000017, 0x00000016, 0x00050041, 0x00000019, 0x0000001A,
    0x00000011, 0x00000018, 0x0004003D, 0x00000006, 0x0000001B, 0x0000001A,
    0x0005008E, 0x00000012, 0x0000001C, 0x00000017, 0x0000001B, 0x00050081,
    0x00000012, 0x0000001D, 0x00000014, 0x0000001C, 0x00050041, 0x00000019,
    0x0000001F, 0x00000011, 0x0000001E, 0x0004003D, 0x00000006, 0x00000020,
    0x0000001F, 0x00050051, 0x00000006, 0x00000023, 0x0000001D, 0x00000000,
    0x00050051, 0x00000006, 0x00000024, 0x0000001D, 0x00000001, 0x00070050,
    0x00000007, 0x00000025, 0x00000023, 0x00000024, 0x00000020, 0x0000001B,
    0x00050041, 0x00000026, 0x00000027, 0x0000000D, 0x0000000F, 0x0003003E,
    0x00000027, 0x00000025, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a subpass's own R32_UINT read where it
/// draws into it: the number three times over, and five times the pixel's
/// x and seven times its y added. The V3D reads it out of the tile buffer,
/// render target 0, a word a channel, as v3dv keys a target of whole
/// numbers f32_color_rb (facet 1.243; since 1.91).
///
/// ```glsl
/// #version 450
/// layout(input_attachment_index = 0, set = 0, binding = 0) uniform usubpassInput own;
/// layout(location = 0) out uvec4 outValue;
/// void main() {
///     uint v = subpassLoad(own).r;
///     outValue = uvec4(v * 3u + uint(gl_FragCoord.x) * 5u + uint(gl_FragCoord.y) * 7u, 0u, 0u, 1u);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag whole_own.frag -o whole_own.spv   # 226 words
/// spirv-val --target-env vulkan1.0 whole_own.spv                # no output, and 0
/// ```
const shipped_whole_own = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002D, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000028, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0007000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000016,
    0x0000001D, 0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x0000000B,
    0x00000021, 0x00000000, 0x00040047, 0x0000000B, 0x00000022, 0x00000000,
    0x00040047, 0x0000000B, 0x0000002B, 0x00000000, 0x00040047, 0x00000016,
    0x0000001E, 0x00000000, 0x00040047, 0x0000001D, 0x0000000B, 0x0000000F,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015,
    0x00000006, 0x00000020, 0x00000000, 0x00090019, 0x00000009, 0x00000006,
    0x00000006, 0x00000000, 0x00000000, 0x00000000, 0x00000002, 0x00000000,
    0x00040020, 0x0000000A, 0x00000000, 0x00000009, 0x0004003B, 0x0000000A,
    0x0000000B, 0x00000000, 0x00040015, 0x0000000D, 0x00000020, 0x00000001,
    0x0004002B, 0x0000000D, 0x0000000E, 0x00000000, 0x00040017, 0x0000000F,
    0x0000000D, 0x00000002, 0x0005002C, 0x0000000F, 0x00000010, 0x0000000E,
    0x0000000E, 0x00040017, 0x00000011, 0x00000006, 0x00000004, 0x0004002B,
    0x00000006, 0x00000013, 0x00000000, 0x00040020, 0x00000015, 0x00000003,
    0x00000011, 0x0004003B, 0x00000015, 0x00000016, 0x00000003, 0x0004002B,
    0x00000006, 0x00000018, 0x00000003, 0x00030016, 0x0000001A, 0x00000020,
    0x00040017, 0x0000001B, 0x0000001A, 0x00000004, 0x00040020, 0x0000001C,
    0x00000001, 0x0000001B, 0x0004003B, 0x0000001C, 0x0000001D, 0x00000001,
    0x00040020, 0x0000001E, 0x00000001, 0x0000001A, 0x0004002B, 0x00000006,
    0x00000022, 0x00000005, 0x0004002B, 0x00000006, 0x00000025, 0x00000001,
    0x0004002B, 0x00000006, 0x00000029, 0x00000007, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x00000009, 0x0000000C, 0x0000000B, 0x00050062, 0x00000011, 0x00000012,
    0x0000000C, 0x00000010, 0x00050051, 0x00000006, 0x00000014, 0x00000012,
    0x00000000, 0x00050084, 0x00000006, 0x00000019, 0x00000014, 0x00000018,
    0x00050041, 0x0000001E, 0x0000001F, 0x0000001D, 0x00000013, 0x0004003D,
    0x0000001A, 0x00000020, 0x0000001F, 0x0004006D, 0x00000006, 0x00000021,
    0x00000020, 0x00050084, 0x00000006, 0x00000023, 0x00000021, 0x00000022,
    0x00050080, 0x00000006, 0x00000024, 0x00000019, 0x00000023, 0x00050041,
    0x0000001E, 0x00000026, 0x0000001D, 0x00000025, 0x0004003D, 0x0000001A,
    0x00000027, 0x00000026, 0x0004006D, 0x00000006, 0x00000028, 0x00000027,
    0x00050084, 0x00000006, 0x0000002A, 0x00000028, 0x00000029, 0x00050080,
    0x00000006, 0x0000002B, 0x00000024, 0x0000002A, 0x00070050, 0x00000011,
    0x0000002C, 0x0000002B, 0x00000013, 0x00000013, 0x00000025, 0x0003003E,
    0x00000016, 0x0000002C, 0x000100FD, 0x00010038,
};

/// The same R32_UINT read by the next subpass, which the V3D fetches
/// through its TMU where the tiles stored it: the number's low byte red,
/// its next green and its top one blue (facet 1.243; since 1.91).
///
/// ```glsl
/// #version 450
/// layout(input_attachment_index = 0, set = 0, binding = 0) uniform usubpassInput own;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     uint v = subpassLoad(own).r;
///     outColor = vec4(float(v & 255u) / 255.0, float((v >> 8) & 255u) / 255.0, float(v >> 24) / 255.0, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag whole_shown.frag -o whole_shown.spv   # 205 words
/// spirv-val --target-env vulkan1.0 whole_shown.spv                  # no output, and 0
/// ```
const shipped_whole_shown = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002D, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000028, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0006000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000018,
    0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x00000021,
    0x00000000, 0x00040047, 0x0000000B, 0x00000022, 0x00000000, 0x00040047,
    0x0000000B, 0x0000002B, 0x00000000, 0x00040047, 0x00000018, 0x0000001E,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00040015, 0x00000006, 0x00000020, 0x00000000, 0x00090019, 0x00000009,
    0x00000006, 0x00000006, 0x00000000, 0x00000000, 0x00000000, 0x00000002,
    0x00000000, 0x00040020, 0x0000000A, 0x00000000, 0x00000009, 0x0004003B,
    0x0000000A, 0x0000000B, 0x00000000, 0x00040015, 0x0000000D, 0x00000020,
    0x00000001, 0x0004002B, 0x0000000D, 0x0000000E, 0x00000000, 0x00040017,
    0x0000000F, 0x0000000D, 0x00000002, 0x0005002C, 0x0000000F, 0x00000010,
    0x0000000E, 0x0000000E, 0x00040017, 0x00000011, 0x00000006, 0x00000004,
    0x00030016, 0x00000015, 0x00000020, 0x00040017, 0x00000016, 0x00000015,
    0x00000004, 0x00040020, 0x00000017, 0x00000003, 0x00000016, 0x0004003B,
    0x00000017, 0x00000018, 0x00000003, 0x0004002B, 0x00000006, 0x0000001A,
    0x000000FF, 0x0004002B, 0x0000000D, 0x00000020, 0x00000008, 0x0004002B,
    0x0000000D, 0x00000026, 0x00000018, 0x0004002B, 0x00000015, 0x0000002A,
    0x3F800000, 0x0004002B, 0x00000015, 0x0000002C, 0x3B808081, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x00000009, 0x0000000C, 0x0000000B, 0x00050062, 0x00000011,
    0x00000012, 0x0000000C, 0x00000010, 0x00050051, 0x00000006, 0x00000014,
    0x00000012, 0x00000000, 0x000500C7, 0x00000006, 0x0000001B, 0x00000014,
    0x0000001A, 0x00040070, 0x00000015, 0x0000001C, 0x0000001B, 0x00050085,
    0x00000015, 0x0000001E, 0x0000001C, 0x0000002C, 0x000500C2, 0x00000006,
    0x00000021, 0x00000014, 0x00000020, 0x000500C7, 0x00000006, 0x00000022,
    0x00000021, 0x0000001A, 0x00040070, 0x00000015, 0x00000023, 0x00000022,
    0x00050085, 0x00000015, 0x00000024, 0x00000023, 0x0000002C, 0x000500C2,
    0x00000006, 0x00000027, 0x00000014, 0x00000026, 0x00040070, 0x00000015,
    0x00000028, 0x00000027, 0x00050085, 0x00000015, 0x00000029, 0x00000028,
    0x0000002C, 0x00070050, 0x00000016, 0x0000002B, 0x0000001E, 0x00000024,
    0x00000029, 0x0000002A, 0x0003003E, 0x00000018, 0x0000002B, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O, for a sample of an image of four at the
/// place the two floats of varying 0 times the picture's size make
/// integers, which sample the first float times 8 says, its two lowest
/// bits: OpImageFetch with Sample, which spirv_to_nir makes txf_ms
/// (spirv_to_nir.c:3072-3076, 3475-3481) and the V3D the texel of the
/// sample's place in the pixel's quad, x twice and its bit 0 and y twice
/// and its bit 1, fetched at TMUSF at no level
/// (v3d_nir_lower_txf_ms.c:35-62; since 1.73).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2DMS picture;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texelFetch(picture, ivec2(at * vec2(640.0, 360.0)), int(at.x * 8.0) & 3);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag fetch_four.frag -o fetch_four.spv   # 198 words
/// spirv-val --target-env vulkan1.0 fetch_four.spv                  # no output, and 0
/// ```
const shipped_fetch_four = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000026, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000000, 0x00000001, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x0004002B, 0x00000006,
    0x00000013, 0x44200000, 0x0004002B, 0x00000006, 0x00000014, 0x43B40000,
    0x0005002C, 0x0000000F, 0x00000015, 0x00000013, 0x00000014, 0x00040015,
    0x00000017, 0x00000020, 0x00000001, 0x00040017, 0x00000018, 0x00000017,
    0x00000002, 0x00040015, 0x0000001A, 0x00000020, 0x00000000, 0x0004002B,
    0x0000001A, 0x0000001B, 0x00000000, 0x00040020, 0x0000001C, 0x00000001,
    0x00000006, 0x0004002B, 0x00000006, 0x0000001F, 0x41000000, 0x0004002B,
    0x00000017, 0x00000022, 0x00000003, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B,
    0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012, 0x00000011,
    0x00050085, 0x0000000F, 0x00000016, 0x00000012, 0x00000015, 0x0004006E,
    0x00000018, 0x00000019, 0x00000016, 0x00050041, 0x0000001C, 0x0000001D,
    0x00000011, 0x0000001B, 0x0004003D, 0x00000006, 0x0000001E, 0x0000001D,
    0x00050085, 0x00000006, 0x00000020, 0x0000001E, 0x0000001F, 0x0004006E,
    0x00000017, 0x00000021, 0x00000020, 0x000500C7, 0x00000017, 0x00000023,
    0x00000021, 0x00000022, 0x00040064, 0x0000000A, 0x00000024, 0x0000000E,
    0x0007005F, 0x00000007, 0x00000025, 0x00000024, 0x00000019, 0x00000040,
    0x00000023, 0x0003003E, 0x00000009, 0x00000025, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for an input attachment read at the
/// pixel's own place, its red and blue the other way round, mixed with
/// the colour: OpImageRead of a SubpassData image, which spirv_to_nir
/// makes image_deref_load and nir_lower_input_attachments a txf at
/// FragCoord's x and y and the layer (nir_lower_input_attachments.c:
/// 57-156; v3dv_pipeline.c:263-286), and the V3D fetches through the TMU
/// (since 1.75).
///
/// ```glsl
/// #version 450
/// layout(input_attachment_index = 0, set = 0, binding = 0) uniform subpassInput drawn;
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = subpassLoad(drawn).bgra * 0.75 + color * 0.25;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag subpass.frag -o subpass.spv   # 167 words
/// spirv-val --target-env vulkan1.0 subpass.spv                # no output, and 0
/// ```
const shipped_subpass = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000001C, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000028, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0007000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000009,
    0x00000017, 0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x00000009,
    0x0000001E, 0x00000000, 0x00040047, 0x0000000C, 0x00000021, 0x00000000,
    0x00040047, 0x0000000C, 0x00000022, 0x00000000, 0x00040047, 0x0000000C,
    0x0000002B, 0x00000000, 0x00040047, 0x00000017, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000006,
    0x00000000, 0x00000000, 0x00000000, 0x00000002, 0x00000000, 0x00040020,
    0x0000000B, 0x00000000, 0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C,
    0x00000000, 0x00040015, 0x0000000E, 0x00000020, 0x00000001, 0x0004002B,
    0x0000000E, 0x0000000F, 0x00000000, 0x00040017, 0x00000010, 0x0000000E,
    0x00000002, 0x0005002C, 0x00000010, 0x00000011, 0x0000000F, 0x0000000F,
    0x0004002B, 0x00000006, 0x00000014, 0x3F400000, 0x00040020, 0x00000016,
    0x00000001, 0x00000007, 0x0004003B, 0x00000016, 0x00000017, 0x00000001,
    0x0004002B, 0x00000006, 0x00000019, 0x3E800000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000A, 0x0000000D, 0x0000000C, 0x00050062, 0x00000007, 0x00000012,
    0x0000000D, 0x00000011, 0x0009004F, 0x00000007, 0x00000013, 0x00000012,
    0x00000012, 0x00000002, 0x00000001, 0x00000000, 0x00000003, 0x0005008E,
    0x00000007, 0x00000015, 0x00000013, 0x00000014, 0x0004003D, 0x00000007,
    0x00000018, 0x00000017, 0x0005008E, 0x00000007, 0x0000001A, 0x00000018,
    0x00000019, 0x00050081, 0x00000007, 0x0000001B, 0x00000015, 0x0000001A,
    0x0003003E, 0x00000009, 0x0000001B, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for an input attachment of four samples
/// read at the pixel's own place, at the sample the two lowest bits of
/// its x pick, its red and blue the other way round, mixed with the
/// colour: OpImageRead of a SubpassData image of MS 1 with its Sample,
/// which nir_lower_input_attachments makes a txf_ms
/// (nir_lower_input_attachments.c:133-147). The V3D fetches the sample's
/// texel of the
/// pixel's quad through the TMU, or reads the four samples out of the
/// tile buffer and keeps the one picked where the subpass draws into it
/// (since 1.86).
///
/// ```glsl
/// #version 450
/// layout(input_attachment_index = 0, set = 0, binding = 0) uniform subpassInputMS drawn;
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = subpassLoad(drawn, int(gl_FragCoord.x) & 3).bgra * 0.75 + color * 0.25;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag subpass_four.frag -o subpass_four.spv   # 212 words
/// spirv-val --target-env vulkan1.0 subpass_four.spv                     # no output, and 0
/// ```
const shipped_subpass_four = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000025, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000028, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0008000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000009,
    0x0000000F, 0x00000020, 0x00030010, 0x00000004, 0x00000007, 0x00040047,
    0x00000009, 0x0000001E, 0x00000000, 0x00040047, 0x0000000C, 0x00000021,
    0x00000000, 0x00040047, 0x0000000C, 0x00000022, 0x00000000, 0x00040047,
    0x0000000C, 0x0000002B, 0x00000000, 0x00040047, 0x0000000F, 0x0000000B,
    0x0000000F, 0x00040047, 0x00000020, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020,
    0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008, 0x00000009,
    0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000006, 0x00000000,
    0x00000000, 0x00000001, 0x00000002, 0x00000000, 0x00040020, 0x0000000B,
    0x00000000, 0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C, 0x00000000,
    0x00040020, 0x0000000E, 0x00000001, 0x00000007, 0x0004003B, 0x0000000E,
    0x0000000F, 0x00000001, 0x00040015, 0x00000010, 0x00000020, 0x00000000,
    0x0004002B, 0x00000010, 0x00000011, 0x00000000, 0x00040020, 0x00000012,
    0x00000001, 0x00000006, 0x00040015, 0x00000015, 0x00000020, 0x00000001,
    0x0004002B, 0x00000015, 0x00000017, 0x00000003, 0x0004002B, 0x00000015,
    0x00000019, 0x00000000, 0x00040017, 0x0000001A, 0x00000015, 0x00000002,
    0x0005002C, 0x0000001A, 0x0000001B, 0x00000019, 0x00000019, 0x0004002B,
    0x00000006, 0x0000001E, 0x3F400000, 0x0004003B, 0x0000000E, 0x00000020,
    0x00000001, 0x0004002B, 0x00000006, 0x00000022, 0x3E800000, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x0000000A, 0x0000000D, 0x0000000C, 0x00050041, 0x00000012,
    0x00000013, 0x0000000F, 0x00000011, 0x0004003D, 0x00000006, 0x00000014,
    0x00000013, 0x0004006E, 0x00000015, 0x00000016, 0x00000014, 0x000500C7,
    0x00000015, 0x00000018, 0x00000016, 0x00000017, 0x00070062, 0x00000007,
    0x0000001C, 0x0000000D, 0x0000001B, 0x00000040, 0x00000018, 0x0009004F,
    0x00000007, 0x0000001D, 0x0000001C, 0x0000001C, 0x00000002, 0x00000001,
    0x00000000, 0x00000003, 0x0005008E, 0x00000007, 0x0000001F, 0x0000001D,
    0x0000001E, 0x0004003D, 0x00000007, 0x00000021, 0x00000020, 0x0005008E,
    0x00000007, 0x00000023, 0x00000021, 0x00000022, 0x00050081, 0x00000007,
    0x00000024, 0x0000001F, 0x00000023, 0x0003003E, 0x00000009, 0x00000024,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for `Shipped.Fine` with its sampler
/// mediump: decorated RelaxedPrecision, so the V3D's TMU hands its texels
/// back as half-floats (lower_tex_src, v3dv_pipeline.c:771-787), where
/// `Shipped.Fine`'s come back as 32-bit floats (since 1.87).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform mediump sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = fract(texture(tex, at) * 61.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag fine_mediump.frag -o fine_mediump.spv   # 149 words
/// spirv-val --target-env vulkan1.0 fine_mediump.spv                     # no output, and 0
/// ```
const shipped_fine_mediump = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000017, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00030047, 0x0000000D, 0x00000000, 0x00040047, 0x0000000D, 0x00000021,
    0x00000000, 0x00040047, 0x0000000D, 0x00000022, 0x00000000, 0x00030047,
    0x0000000E, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00030047, 0x00000013, 0x00000000, 0x00030047, 0x00000015, 0x00000000,
    0x00030047, 0x00000016, 0x00000000, 0x00020013, 0x00000002, 0x00030021,
    0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017,
    0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x00000008, 0x00000003,
    0x00000007, 0x0004003B, 0x00000008, 0x00000009, 0x00000003, 0x00090019,
    0x0000000A, 0x00000006, 0x00000001, 0x00000000, 0x00000000, 0x00000000,
    0x00000001, 0x00000000, 0x0003001B, 0x0000000B, 0x0000000A, 0x00040020,
    0x0000000C, 0x00000000, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D,
    0x00000000, 0x00040017, 0x0000000F, 0x00000006, 0x00000002, 0x00040020,
    0x00000010, 0x00000001, 0x0000000F, 0x0004003B, 0x00000010, 0x00000011,
    0x00000001, 0x0004002B, 0x00000006, 0x00000014, 0x42740000, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F,
    0x00000012, 0x00000011, 0x00050057, 0x00000007, 0x00000013, 0x0000000E,
    0x00000012, 0x0005008E, 0x00000007, 0x00000015, 0x00000013, 0x00000014,
    0x0006000C, 0x00000007, 0x00000016, 0x00000001, 0x0000000A, 0x00000015,
    0x0003003E, 0x00000009, 0x00000016, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a D24_UNORM_S8_UINT's stencil read as
/// an input attachment by a later subpass, its bits the colour, mixed
/// three to one with the vertices' colour as `shipped_subpass` mixes:
/// subpassLoad of a usubpassInput, its red the stencil, which
/// spirv_to_nir makes a txf of a whole number, at 32 bits where the
/// variable is not RelaxedPrecision (v3dv_pipeline.c:775-787), and the
/// V3D fetches through the TMU as the word's R8G8B8A8_UINT, the byte
/// below the depth its red (v3dv_image.c:781-800; since 1.88, facet
/// 1.240). It reads the colour for the vertex program to write the
/// layer the read is of: a vertex function run on the CPU does not
/// (`driver.zig`, since facet 1.215).
///
/// ```glsl
/// #version 450
/// layout(input_attachment_index = 0, set = 0, binding = 0) uniform usubpassInput marks;
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     uint s = subpassLoad(marks).r;
///     outColor = vec4(float(s & 1u), float((s >> 1) & 1u), float(s >> 2) * 0.25, 1.0) * 0.75 + color * 0.25;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag stencil_input.frag -o stencil_input.spv   # 231 words
/// spirv-val --target-env vulkan1.0 stencil_input.spv                      # no output, and 0
/// ```
const shipped_stencil_input = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000031, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000028, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0007000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000018,
    0x0000002D, 0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x0000000B,
    0x00000021, 0x00000000, 0x00040047, 0x0000000B, 0x00000022, 0x00000000,
    0x00040047, 0x0000000B, 0x0000002B, 0x00000000, 0x00040047, 0x00000018,
    0x0000001E, 0x00000000, 0x00040047, 0x0000002D, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015,
    0x00000006, 0x00000020, 0x00000000, 0x00090019, 0x00000009, 0x00000006,
    0x00000006, 0x00000000, 0x00000000, 0x00000000, 0x00000002, 0x00000000,
    0x00040020, 0x0000000A, 0x00000000, 0x00000009, 0x0004003B, 0x0000000A,
    0x0000000B, 0x00000000, 0x00040015, 0x0000000D, 0x00000020, 0x00000001,
    0x0004002B, 0x0000000D, 0x0000000E, 0x00000000, 0x00040017, 0x0000000F,
    0x0000000D, 0x00000002, 0x0005002C, 0x0000000F, 0x00000010, 0x0000000E,
    0x0000000E, 0x00040017, 0x00000011, 0x00000006, 0x00000004, 0x00030016,
    0x00000015, 0x00000020, 0x00040017, 0x00000016, 0x00000015, 0x00000004,
    0x00040020, 0x00000017, 0x00000003, 0x00000016, 0x0004003B, 0x00000017,
    0x00000018, 0x00000003, 0x0004002B, 0x00000006, 0x0000001A, 0x00000001,
    0x0004002B, 0x0000000D, 0x0000001E, 0x00000001, 0x0004002B, 0x0000000D,
    0x00000023, 0x00000002, 0x0004002B, 0x00000015, 0x00000026, 0x3E800000,
    0x0004002B, 0x00000015, 0x00000028, 0x3F800000, 0x0004002B, 0x00000015,
    0x0000002A, 0x3F400000, 0x00040020, 0x0000002C, 0x00000001, 0x00000016,
    0x0004003B, 0x0000002C, 0x0000002D, 0x00000001, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x00000009, 0x0000000C, 0x0000000B, 0x00050062, 0x00000011, 0x00000012,
    0x0000000C, 0x00000010, 0x00050051, 0x00000006, 0x00000014, 0x00000012,
    0x00000000, 0x000500C7, 0x00000006, 0x0000001B, 0x00000014, 0x0000001A,
    0x00040070, 0x00000015, 0x0000001C, 0x0000001B, 0x000500C2, 0x00000006,
    0x0000001F, 0x00000014, 0x0000001E, 0x000500C7, 0x00000006, 0x00000020,
    0x0000001F, 0x0000001A, 0x00040070, 0x00000015, 0x00000021, 0x00000020,
    0x000500C2, 0x00000006, 0x00000024, 0x00000014, 0x00000023, 0x00040070,
    0x00000015, 0x00000025, 0x00000024, 0x00050085, 0x00000015, 0x00000027,
    0x00000025, 0x00000026, 0x00070050, 0x00000016, 0x00000029, 0x0000001C,
    0x00000021, 0x00000027, 0x00000028, 0x0005008E, 0x00000016, 0x0000002B,
    0x00000029, 0x0000002A, 0x0004003D, 0x00000016, 0x0000002E, 0x0000002D,
    0x0005008E, 0x00000016, 0x0000002F, 0x0000002E, 0x00000026, 0x00050081,
    0x00000016, 0x00000030, 0x0000002B, 0x0000002F, 0x0003003E, 0x00000018,
    0x00000030, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for "stored"'s colours, a workgroup of 8x8
/// of them, written as floats through two storage images at a time:
/// OpImageWrite of an Rgba16f image, its red, green and blue doubled, above
/// 1, and its alpha -1, which the V3D packs into two words of halves
/// (VFPACK), and of an R32f one, the red four times, one 32-bit word, each
/// written through its TMU in the format's own bytes
/// (v3d71_nir_lower_image_store, v3d_nir_lower_image_load_store.c:354-394;
/// since 1.89, facet 1.241).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped float stored" (facet 1.241), its first program:
/// // "stored"'s texels, a workgroup of 8x8 of them, written as floats through
/// // an Rgba16f storage image, red, green and blue doubled and alpha -1, and
/// // the red four times through an R32f one.
/// layout(local_size_x = 8, local_size_y = 8) in;
/// layout(set = 0, binding = 0, rgba16f) uniform writeonly image2D halves;
/// layout(set = 1, binding = 0, r32f) uniform writeonly image2D reds;
/// void main() {
///     uvec2 at = gl_GlobalInvocationID.xy;
///     bool check = (((at.x >> 3) ^ (at.y >> 3)) & 1u) != 0u;
///     float red = check ? 224.0 : float(at.x * 4u);
///     vec4 c = vec4(red, float(at.y * 4u), 128.0, 255.0) / 255.0;
///     imageStore(halves, ivec2(at), vec4(c.rgb * 2.0, -1.0));
///     imageStore(reds, ivec2(at), vec4(c.r * 4.0));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_half_stored.comp -o shipped_half_stored.spv   # 380 words
/// spirv-val --target-env vulkan1.0 shipped_half_stored.spv   # no output, and 0
/// ```
const shipped_half_stored = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000063, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0006000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000C, 0x00060010, 0x00000004,
    0x00000011, 0x00000008, 0x00000008, 0x00000001, 0x00040047, 0x0000000C,
    0x0000000B, 0x0000001C, 0x00030047, 0x0000003E, 0x00000019, 0x00040047,
    0x0000003E, 0x00000021, 0x00000000, 0x00040047, 0x0000003E, 0x00000022,
    0x00000000, 0x00030047, 0x0000004F, 0x00000019, 0x00040047, 0x0000004F,
    0x00000021, 0x00000000, 0x00040047, 0x0000004F, 0x00000022, 0x00000001,
    0x00040047, 0x00000059, 0x0000000B, 0x00000019, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00040017,
    0x0000000A, 0x00000006, 0x00000003, 0x00040020, 0x0000000B, 0x00000001,
    0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C, 0x00000001, 0x00020014,
    0x0000000F, 0x0004002B, 0x00000006, 0x00000012, 0x00000000, 0x00040015,
    0x00000016, 0x00000020, 0x00000001, 0x0004002B, 0x00000016, 0x00000017,
    0x00000003, 0x0004002B, 0x00000006, 0x00000019, 0x00000001, 0x00030016,
    0x00000020, 0x00000020, 0x0004002B, 0x00000020, 0x00000027, 0x43600000,
    0x0004002B, 0x00000006, 0x0000002B, 0x00000004, 0x00040017, 0x0000002F,
    0x00000020, 0x00000004, 0x0004002B, 0x00000020, 0x00000037, 0x43000000,
    0x0004002B, 0x00000020, 0x00000038, 0x437F0000, 0x00090019, 0x0000003C,
    0x00000020, 0x00000001, 0x00000000, 0x00000000, 0x00000000, 0x00000002,
    0x00000002, 0x00040020, 0x0000003D, 0x00000000, 0x0000003C, 0x0004003B,
    0x0000003D, 0x0000003E, 0x00000000, 0x00040017, 0x00000041, 0x00000016,
    0x00000002, 0x00040017, 0x00000043, 0x00000020, 0x00000003, 0x0004002B,
    0x00000020, 0x00000046, 0x40000000, 0x0004002B, 0x00000020, 0x00000048,
    0xBF800000, 0x00090019, 0x0000004D, 0x00000020, 0x00000001, 0x00000000,
    0x00000000, 0x00000000, 0x00000002, 0x00000003, 0x00040020, 0x0000004E,
    0x00000000, 0x0000004D, 0x0004003B, 0x0000004E, 0x0000004F, 0x00000000,
    0x0004002B, 0x00000020, 0x00000055, 0x40800000, 0x0004002B, 0x00000006,
    0x00000058, 0x00000008, 0x0006002C, 0x0000000A, 0x00000059, 0x00000058,
    0x00000058, 0x00000019, 0x0004002B, 0x00000020, 0x00000061, 0x3B808081,
    0x0007002C, 0x0000002F, 0x00000062, 0x00000061, 0x00000061, 0x00000061,
    0x00000061, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x0000000A, 0x0000000D, 0x0000000C,
    0x0007004F, 0x00000007, 0x0000000E, 0x0000000D, 0x0000000D, 0x00000000,
    0x00000001, 0x00050051, 0x00000006, 0x00000015, 0x0000000D, 0x00000000,
    0x000500C2, 0x00000006, 0x00000018, 0x00000015, 0x00000017, 0x00050051,
    0x00000006, 0x0000001B, 0x0000000D, 0x00000001, 0x000500C2, 0x00000006,
    0x0000001C, 0x0000001B, 0x00000017, 0x000500C6, 0x00000006, 0x0000001D,
    0x00000018, 0x0000001C, 0x000500C7, 0x00000006, 0x0000001E, 0x0000001D,
    0x00000019, 0x000500AB, 0x0000000F, 0x0000001F, 0x0000001E, 0x00000012,
    0x000300F7, 0x00000026, 0x00000000, 0x000400FA, 0x0000001F, 0x00000025,
    0x00000028, 0x000200F8, 0x00000025, 0x000200F9, 0x00000026, 0x000200F8,
    0x00000028, 0x00050084, 0x00000006, 0x0000002C, 0x00000015, 0x0000002B,
    0x00040070, 0x00000020, 0x0000002D, 0x0000002C, 0x000200F9, 0x00000026,
    0x000200F8, 0x00000026, 0x000700F5, 0x00000020, 0x0000005F, 0x00000027,
    0x00000025, 0x0000002D, 0x00000028, 0x00050084, 0x00000006, 0x00000035,
    0x0000001B, 0x0000002B, 0x00040070, 0x00000020, 0x00000036, 0x00000035,
    0x00070050, 0x0000002F, 0x00000039, 0x0000005F, 0x00000036, 0x00000037,
    0x00000038, 0x00050085, 0x0000002F, 0x0000003B, 0x00000039, 0x00000062,
    0x0004003D, 0x0000003C, 0x0000003F, 0x0000003E, 0x0004007C, 0x00000041,
    0x00000042, 0x0000000E, 0x0008004F, 0x00000043, 0x00000045, 0x0000003B,
    0x0000003B, 0x00000000, 0x00000001, 0x00000002, 0x0005008E, 0x00000043,
    0x00000047, 0x00000045, 0x00000046, 0x00050051, 0x00000020, 0x00000049,
    0x00000047, 0x00000000, 0x00050051, 0x00000020, 0x0000004A, 0x00000047,
    0x00000001, 0x00050051, 0x00000020, 0x0000004B, 0x00000047, 0x00000002,
    0x00070050, 0x0000002F, 0x0000004C, 0x00000049, 0x0000004A, 0x0000004B,
    0x00000048, 0x00040063, 0x0000003F, 0x00000042, 0x0000004C, 0x0004003D,
    0x0000004D, 0x00000050, 0x0000004F, 0x00050051, 0x00000020, 0x00000054,
    0x0000003B, 0x00000000, 0x00050085, 0x00000020, 0x00000056, 0x00000054,
    0x00000055, 0x00070050, 0x0000002F, 0x00000057, 0x00000056, 0x00000056,
    0x00000056, 0x00000056, 0x00040063, 0x00000050, 0x00000042, 0x00000057,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the second of "shipped float stored"'s
/// programs: the Rgba16f and R32f images the first wrote read back,
/// OpImageRead of two words of halves and of four 32-bit words, and the
/// colours they were made of written again through an Rgba32f storage
/// image, four 32-bit words, the red the R32f one's quarter and the rest
/// the Rgba16f one's halves, its alpha negated: what the draw then samples
/// of 32-bit floats (v3d_vir_emit_image_load_store, v3d_tex.c:564-655;
/// since 1.89, facet 1.241).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped float stored" (facet 1.241), its second program:
/// // the two images the first wrote read back, and "stored"'s texels written
/// // again from them through an Rgba32f storage image, the red the R32f
/// // one's quarter and the rest the Rgba16f one's halves, its alpha negated.
/// layout(local_size_x = 8, local_size_y = 8) in;
/// layout(set = 0, binding = 0, rgba16f) uniform readonly image2D halves;
/// layout(set = 1, binding = 0, r32f) uniform readonly image2D reds;
/// layout(set = 2, binding = 0, rgba32f) uniform writeonly image2D floats;
/// void main() {
///     ivec2 at = ivec2(gl_GlobalInvocationID.xy);
///     vec4 h = imageLoad(halves, at);
///     float r = imageLoad(reds, at).r;
///     imageStore(floats, at, vec4(r * 0.25, h.g * 0.5, h.b * 0.5, -h.a));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_float_halved.comp -o shipped_float_halved.spv   # 278 words
/// spirv-val --target-env vulkan1.0 shipped_float_halved.spv   # no output, and 0
/// ```
const shipped_float_halved = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003E, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0006000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00060010, 0x00000004,
    0x00000011, 0x00000008, 0x00000008, 0x00000001, 0x00040047, 0x0000000D,
    0x0000000B, 0x0000001C, 0x00030047, 0x00000018, 0x00000018, 0x00040047,
    0x00000018, 0x00000021, 0x00000000, 0x00040047, 0x00000018, 0x00000022,
    0x00000000, 0x00030047, 0x00000020, 0x00000018, 0x00040047, 0x00000020,
    0x00000021, 0x00000000, 0x00040047, 0x00000020, 0x00000022, 0x00000001,
    0x00030047, 0x00000028, 0x00000019, 0x00040047, 0x00000028, 0x00000021,
    0x00000000, 0x00040047, 0x00000028, 0x00000022, 0x00000002, 0x00040047,
    0x0000003D, 0x0000000B, 0x00000019, 0x00020013, 0x00000002, 0x00030021,
    0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000001,
    0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00040015, 0x0000000A,
    0x00000020, 0x00000000, 0x00040017, 0x0000000B, 0x0000000A, 0x00000003,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x00030016, 0x00000012, 0x00000020, 0x00040017, 0x00000013, 0x00000012,
    0x00000004, 0x00090019, 0x00000016, 0x00000012, 0x00000001, 0x00000000,
    0x00000000, 0x00000000, 0x00000002, 0x00000002, 0x00040020, 0x00000017,
    0x00000000, 0x00000016, 0x0004003B, 0x00000017, 0x00000018, 0x00000000,
    0x00090019, 0x0000001E, 0x00000012, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000002, 0x00000003, 0x00040020, 0x0000001F, 0x00000000,
    0x0000001E, 0x0004003B, 0x0000001F, 0x00000020, 0x00000000, 0x00090019,
    0x00000026, 0x00000012, 0x00000001, 0x00000000, 0x00000000, 0x00000000,
    0x00000002, 0x00000001, 0x00040020, 0x00000027, 0x00000000, 0x00000026,
    0x0004003B, 0x00000027, 0x00000028, 0x00000000, 0x0004002B, 0x00000012,
    0x0000002C, 0x3E800000, 0x0004002B, 0x0000000A, 0x0000002E, 0x00000001,
    0x0004002B, 0x00000012, 0x00000031, 0x3F000000, 0x0004002B, 0x0000000A,
    0x0000003C, 0x00000008, 0x0006002C, 0x0000000B, 0x0000003D, 0x0000003C,
    0x0000003C, 0x0000002E, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000F,
    0x0000000D, 0x0007004F, 0x0000000E, 0x00000010, 0x0000000F, 0x0000000F,
    0x00000000, 0x00000001, 0x0004007C, 0x00000007, 0x00000011, 0x00000010,
    0x0004003D, 0x00000016, 0x00000019, 0x00000018, 0x00050062, 0x00000013,
    0x0000001B, 0x00000019, 0x00000011, 0x0004003D, 0x0000001E, 0x00000021,
    0x00000020, 0x00050062, 0x00000013, 0x00000023, 0x00000021, 0x00000011,
    0x00050051, 0x00000012, 0x00000025, 0x00000023, 0x00000000, 0x0004003D,
    0x00000026, 0x00000029, 0x00000028, 0x00050085, 0x00000012, 0x0000002D,
    0x00000025, 0x0000002C, 0x00050051, 0x00000012, 0x00000030, 0x0000001B,
    0x00000001, 0x00050085, 0x00000012, 0x00000032, 0x00000030, 0x00000031,
    0x00050051, 0x00000012, 0x00000035, 0x0000001B, 0x00000002, 0x00050085,
    0x00000012, 0x00000036, 0x00000035, 0x00000031, 0x00050051, 0x00000012,
    0x00000039, 0x0000001B, 0x00000003, 0x0004007F, 0x00000012, 0x0000003A,
    0x00000039, 0x00070050, 0x00000013, 0x0000003B, 0x0000002D, 0x00000032,
    0x00000036, 0x0000003A, 0x00040063, 0x00000029, 0x00000011, 0x0000003B,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O: `shippedStored`, "stored"'s texels written
/// through an R8G8B8A8 storage image by imageStore, an 8x8 workgroup at a
/// time: OpImageWrite, which the V3D compiles to an image_store of the
/// texel packed in the image's format and writes through its TMU
/// (v3d71_nir_lower_image_store; v3d_vir_emit_image_load_store,
/// v3d_tex.c:564-655; facet 1.218). The red is a selection of a branch
/// and a phi, which the V3D makes a bcsel (since 1.77).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped stored" (facet 1.218): "stored"'s texels, a
/// // workgroup of 8x8 of them, written through an R8G8B8A8 storage image.
/// layout(local_size_x = 8, local_size_y = 8) in;
/// layout(set = 0, binding = 0, rgba8) uniform writeonly image2D target;
/// void main() {
///     uvec2 at = gl_GlobalInvocationID.xy;
///     bool check = (((at.x >> 3) ^ (at.y >> 3)) & 1u) != 0u;
///     float red = check ? 224.0 : float(at.x * 4u);
///     imageStore(target, ivec2(at), vec4(red, float(at.y * 4u), 128.0, 255.0) / 255.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_stored.comp -o shipped_stored.spv   # 276 words
/// spirv-val --target-env vulkan1.0 shipped_stored.spv   # no output, and 0
/// ```
const shipped_stored = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000004B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0006000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000C, 0x00060010, 0x00000004,
    0x00000011, 0x00000008, 0x00000008, 0x00000001, 0x00040047, 0x0000000C,
    0x0000000B, 0x0000001C, 0x00030047, 0x00000031, 0x00000019, 0x00040047,
    0x00000031, 0x00000021, 0x00000000, 0x00040047, 0x00000031, 0x00000022,
    0x00000000, 0x00040047, 0x00000042, 0x0000000B, 0x00000019, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006,
    0x00000020, 0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000002,
    0x00040017, 0x0000000A, 0x00000006, 0x00000003, 0x00040020, 0x0000000B,
    0x00000001, 0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C, 0x00000001,
    0x00020014, 0x0000000F, 0x0004002B, 0x00000006, 0x00000012, 0x00000000,
    0x00040015, 0x00000016, 0x00000020, 0x00000001, 0x0004002B, 0x00000016,
    0x00000017, 0x00000003, 0x0004002B, 0x00000006, 0x00000019, 0x00000001,
    0x00030016, 0x00000020, 0x00000020, 0x0004002B, 0x00000020, 0x00000027,
    0x43600000, 0x0004002B, 0x00000006, 0x0000002B, 0x00000004, 0x00090019,
    0x0000002F, 0x00000020, 0x00000001, 0x00000000, 0x00000000, 0x00000000,
    0x00000002, 0x00000004, 0x00040020, 0x00000030, 0x00000000, 0x0000002F,
    0x0004003B, 0x00000030, 0x00000031, 0x00000000, 0x00040017, 0x00000034,
    0x00000016, 0x00000002, 0x0004002B, 0x00000020, 0x0000003B, 0x43000000,
    0x0004002B, 0x00000020, 0x0000003C, 0x437F0000, 0x00040017, 0x0000003D,
    0x00000020, 0x00000004, 0x0004002B, 0x00000006, 0x00000041, 0x00000008,
    0x0006002C, 0x0000000A, 0x00000042, 0x00000041, 0x00000041, 0x00000019,
    0x0004002B, 0x00000020, 0x00000049, 0x3B808081, 0x0007002C, 0x0000003D,
    0x0000004A, 0x00000049, 0x00000049, 0x00000049, 0x00000049, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x0000000A, 0x0000000D, 0x0000000C, 0x0007004F, 0x00000007,
    0x0000000E, 0x0000000D, 0x0000000D, 0x00000000, 0x00000001, 0x00050051,
    0x00000006, 0x00000015, 0x0000000D, 0x00000000, 0x000500C2, 0x00000006,
    0x00000018, 0x00000015, 0x00000017, 0x00050051, 0x00000006, 0x0000001B,
    0x0000000D, 0x00000001, 0x000500C2, 0x00000006, 0x0000001C, 0x0000001B,
    0x00000017, 0x000500C6, 0x00000006, 0x0000001D, 0x00000018, 0x0000001C,
    0x000500C7, 0x00000006, 0x0000001E, 0x0000001D, 0x00000019, 0x000500AB,
    0x0000000F, 0x0000001F, 0x0000001E, 0x00000012, 0x000300F7, 0x00000026,
    0x00000000, 0x000400FA, 0x0000001F, 0x00000025, 0x00000028, 0x000200F8,
    0x00000025, 0x000200F9, 0x00000026, 0x000200F8, 0x00000028, 0x00050084,
    0x00000006, 0x0000002C, 0x00000015, 0x0000002B, 0x00040070, 0x00000020,
    0x0000002D, 0x0000002C, 0x000200F9, 0x00000026, 0x000200F8, 0x00000026,
    0x000700F5, 0x00000020, 0x00000047, 0x00000027, 0x00000025, 0x0000002D,
    0x00000028, 0x0004003D, 0x0000002F, 0x00000032, 0x00000031, 0x0004007C,
    0x00000034, 0x00000035, 0x0000000E, 0x00050084, 0x00000006, 0x00000039,
    0x0000001B, 0x0000002B, 0x00040070, 0x00000020, 0x0000003A, 0x00000039,
    0x00070050, 0x0000003D, 0x0000003E, 0x00000047, 0x0000003A, 0x0000003B,
    0x0000003C, 0x00050085, 0x0000003D, 0x00000040, 0x0000003E, 0x0000004A,
    0x00040063, 0x00000032, 0x00000035, 0x00000040, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O: `drawnStoredFragment`, "stored"'s texels
/// written by a draw, each pixel the texel at its place modulo 64, through
/// an R8G8B8A8 storage image by imageStore, and the colour as it comes:
/// OpImageWrite in a fragment program, which the V3D writes through its
/// TMU under the per-pixel mask, so that a helper pixel writes nothing
/// (v3d_vir_emit_image_load_store, v3d_tex.c:564-655). The image is named,
/// so the early Z test is off and the program writes the rasterizer's Z
/// (nir_to_vir.c:2073-2137; facet 1.219).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped drawn stored" (facet 1.219): "stored"'s texels
/// // written by a draw, each pixel the texel at its place modulo 64,
/// // through an R8G8B8A8 storage image, and the colour as it comes.
/// layout(set = 0, binding = 0, rgba8) uniform writeonly image2D target;
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     uvec2 at = uvec2(gl_FragCoord.xy) & 63u;
///     bool check = (((at.x >> 3) ^ (at.y >> 3)) & 1u) != 0u;
///     float red = check ? 224.0 : float(at.x * 4u);
///     imageStore(target, ivec2(at), vec4(red, float(at.y * 4u), 128.0, 255.0) / 255.0);
///     outColor = color;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag shipped_drawn_stored.frag -o shipped_drawn_stored.spv   # 306 words
/// spirv-val --target-env vulkan1.0 shipped_drawn_stored.spv   # no output, and 0
/// ```
const shipped_drawn_stored = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000052, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0008000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000046, 0x00000047,
    0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000000B,
    0x0000000F, 0x00030047, 0x00000036, 0x00000019, 0x00040047, 0x00000036,
    0x00000021, 0x00000000, 0x00040047, 0x00000036, 0x00000022, 0x00000000,
    0x00040047, 0x00000046, 0x0000001E, 0x00000000, 0x00040047, 0x00000047,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000000, 0x00040017,
    0x00000007, 0x00000006, 0x00000002, 0x00030016, 0x0000000A, 0x00000020,
    0x00040017, 0x0000000B, 0x0000000A, 0x00000004, 0x00040020, 0x0000000C,
    0x00000001, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000001,
    0x00040017, 0x0000000E, 0x0000000A, 0x00000002, 0x0004002B, 0x00000006,
    0x00000012, 0x0000003F, 0x00020014, 0x00000015, 0x0004002B, 0x00000006,
    0x00000018, 0x00000000, 0x00040015, 0x0000001C, 0x00000020, 0x00000001,
    0x0004002B, 0x0000001C, 0x0000001D, 0x00000003, 0x0004002B, 0x00000006,
    0x0000001F, 0x00000001, 0x0004002B, 0x0000000A, 0x0000002C, 0x43600000,
    0x0004002B, 0x00000006, 0x00000030, 0x00000004, 0x00090019, 0x00000034,
    0x0000000A, 0x00000001, 0x00000000, 0x00000000, 0x00000000, 0x00000002,
    0x00000004, 0x00040020, 0x00000035, 0x00000000, 0x00000034, 0x0004003B,
    0x00000035, 0x00000036, 0x00000000, 0x00040017, 0x00000039, 0x0000001C,
    0x00000002, 0x0004002B, 0x0000000A, 0x00000040, 0x43000000, 0x0004002B,
    0x0000000A, 0x00000041, 0x437F0000, 0x00040020, 0x00000045, 0x00000003,
    0x0000000B, 0x0004003B, 0x00000045, 0x00000046, 0x00000003, 0x0004003B,
    0x0000000C, 0x00000047, 0x00000001, 0x0005002C, 0x00000007, 0x0000004E,
    0x00000012, 0x00000012, 0x0004002B, 0x0000000A, 0x00000050, 0x3B808081,
    0x0007002C, 0x0000000B, 0x00000051, 0x00000050, 0x00000050, 0x00000050,
    0x00000050, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000F, 0x0000000D,
    0x0007004F, 0x0000000E, 0x00000010, 0x0000000F, 0x0000000F, 0x00000000,
    0x00000001, 0x0004006D, 0x00000007, 0x00000011, 0x00000010, 0x000500C7,
    0x00000007, 0x00000014, 0x00000011, 0x0000004E, 0x00050051, 0x00000006,
    0x0000001B, 0x00000014, 0x00000000, 0x000500C2, 0x00000006, 0x0000001E,
    0x0000001B, 0x0000001D, 0x00050051, 0x00000006, 0x00000021, 0x00000014,
    0x00000001, 0x000500C2, 0x00000006, 0x00000022, 0x00000021, 0x0000001D,
    0x000500C6, 0x00000006, 0x00000023, 0x0000001E, 0x00000022, 0x000500C7,
    0x00000006, 0x00000024, 0x00000023, 0x0000001F, 0x000500AB, 0x00000015,
    0x00000025, 0x00000024, 0x00000018, 0x000300F7, 0x0000002B, 0x00000000,
    0x000400FA, 0x00000025, 0x0000002A, 0x0000002D, 0x000200F8, 0x0000002A,
    0x000200F9, 0x0000002B, 0x000200F8, 0x0000002D, 0x00050084, 0x00000006,
    0x00000031, 0x0000001B, 0x00000030, 0x00040070, 0x0000000A, 0x00000032,
    0x00000031, 0x000200F9, 0x0000002B, 0x000200F8, 0x0000002B, 0x000700F5,
    0x0000000A, 0x0000004D, 0x0000002C, 0x0000002A, 0x00000032, 0x0000002D,
    0x0004003D, 0x00000034, 0x00000037, 0x00000036, 0x0004007C, 0x00000039,
    0x0000003A, 0x00000014, 0x00050084, 0x00000006, 0x0000003E, 0x00000021,
    0x00000030, 0x00040070, 0x0000000A, 0x0000003F, 0x0000003E, 0x00070050,
    0x0000000B, 0x00000042, 0x0000004D, 0x0000003F, 0x00000040, 0x00000041,
    0x00050085, 0x0000000B, 0x00000044, 0x00000042, 0x00000051, 0x00040063,
    0x00000037, 0x0000003A, 0x00000044, 0x0004003D, 0x0000000B, 0x00000048,
    0x00000047, 0x0003003E, 0x00000046, 0x00000048, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O: `twoColoursFragment`, a colour out at each
/// of locations 0 and 1, each a constant of its own, which the V3D writes
/// into render targets 0 and 1 of the one frame, each by its own TLB
/// write (vir_emit_tlb_color_write, nir_to_vir.c:1955-2043; facet 1.233).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped two colours" (facet 1.233): a colour out at each of
/// // locations 0 and 1, each its own colour, which the V3D writes into two
/// // render targets of the one frame.
/// layout(location = 0) out vec4 first;
/// layout(location = 1) out vec4 second;
/// void main() {
///     first = vec4(0.25, 0.5, 0.75, 1.0);
///     second = vec4(1.0, 0.0, 0.5, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag shipped_two_colours.frag -o shipped_two_colours.spv   # 107 words
/// spirv-val --target-env vulkan1.0 shipped_two_colours.spv   # no output, and 0
/// ```
const shipped_two_colours = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000012, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000000F, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000F, 0x0000001E, 0x00000001, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x00000008,
    0x00000003, 0x00000007, 0x0004003B, 0x00000008, 0x00000009, 0x00000003,
    0x0004002B, 0x00000006, 0x0000000A, 0x3E800000, 0x0004002B, 0x00000006,
    0x0000000B, 0x3F000000, 0x0004002B, 0x00000006, 0x0000000C, 0x3F400000,
    0x0004002B, 0x00000006, 0x0000000D, 0x3F800000, 0x0007002C, 0x00000007,
    0x0000000E, 0x0000000A, 0x0000000B, 0x0000000C, 0x0000000D, 0x0004003B,
    0x00000008, 0x0000000F, 0x00000003, 0x0004002B, 0x00000006, 0x00000010,
    0x00000000, 0x0007002C, 0x00000007, 0x00000011, 0x0000000D, 0x00000010,
    0x0000000B, 0x0000000D, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0003003E, 0x00000009, 0x0000000E,
    0x0003003E, 0x0000000F, 0x00000011, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a discard in an `if` of no `else` all
/// of the true arm of another, the V3D's host tests' glslc_nested_discard:
/// the V3D makes it terminate_if of the two conditions' iand, as
/// nir_opt_collapse_if and nir_opt_peephole_select do (since 1.27).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     if (vcolor.x < 0.5) {
///         if (vcolor.y < 0.5) discard;
///     }
///     ocolor = vcolor;
/// }
/// ```
const nested_discard = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000001E, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000001C, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000001C, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x00000008,
    0x00000001, 0x00000007, 0x0004003B, 0x00000008, 0x00000009, 0x00000001,
    0x00040015, 0x0000000A, 0x00000020, 0x00000000, 0x0004002B, 0x0000000A,
    0x0000000B, 0x00000000, 0x00040020, 0x0000000C, 0x00000001, 0x00000006,
    0x0004002B, 0x00000006, 0x0000000F, 0x3F000000, 0x00020014, 0x00000010,
    0x0004002B, 0x0000000A, 0x00000014, 0x00000001, 0x00040020, 0x0000001B,
    0x00000003, 0x00000007, 0x0004003B, 0x0000001B, 0x0000001C, 0x00000003,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x00050041, 0x0000000C, 0x0000000D, 0x00000009, 0x0000000B,
    0x0004003D, 0x00000006, 0x0000000E, 0x0000000D, 0x000500B8, 0x00000010,
    0x00000011, 0x0000000E, 0x0000000F, 0x000300F7, 0x00000013, 0x00000000,
    0x000400FA, 0x00000011, 0x00000012, 0x00000013, 0x000200F8, 0x00000012,
    0x00050041, 0x0000000C, 0x00000015, 0x00000009, 0x00000014, 0x0004003D,
    0x00000006, 0x00000016, 0x00000015, 0x000500B8, 0x00000010, 0x00000017,
    0x00000016, 0x0000000F, 0x000300F7, 0x00000019, 0x00000000, 0x000400FA,
    0x00000017, 0x00000018, 0x00000019, 0x000200F8, 0x00000018, 0x000100FC,
    0x000200F8, 0x00000019, 0x000200F9, 0x00000013, 0x000200F8, 0x00000013,
    0x0004003D, 0x00000007, 0x0000001D, 0x00000009, 0x0003003E, 0x0000001C,
    0x0000001D, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a uniform buffer of an array, a struct
/// and a vector, the V3D's host tests' glslc_uniform_nested: its loads at
/// the offsets the strides and the members give (since 1.29).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// struct Tint {
///     vec4 color;
///     float amount;
/// };
/// layout(set = 0, binding = 0) uniform Scene {
///     vec4 palette[3];
///     Tint tint;
///     vec4 last;
/// } scene;
/// void main() {
///     vec4 c = vcolor * scene.palette[2] + scene.palette[0];
///     vec3 mixed = mix(c.rgb, scene.tint.color.rgb, scene.tint.amount);
///     ocolor = vec4(mixed + scene.last.xyz * scene.palette[1].w, c.a);
/// }
/// ```
const uniform_nested = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003D, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x0000002D, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000F, 0x00000006, 0x00000010, 0x00050048, 0x00000010,
    0x00000000, 0x00000023, 0x00000000, 0x00050048, 0x00000010, 0x00000001,
    0x00000023, 0x00000010, 0x00030047, 0x00000011, 0x00000002, 0x00050048,
    0x00000011, 0x00000000, 0x00000023, 0x00000000, 0x00050048, 0x00000011,
    0x00000001, 0x00000023, 0x00000030, 0x00050048, 0x00000011, 0x00000002,
    0x00000023, 0x00000050, 0x00040047, 0x00000013, 0x00000021, 0x00000000,
    0x00040047, 0x00000013, 0x00000022, 0x00000000, 0x00040047, 0x0000002D,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007,
    0x00000006, 0x00000004, 0x00040020, 0x0000000A, 0x00000001, 0x00000007,
    0x0004003B, 0x0000000A, 0x0000000B, 0x00000001, 0x00040015, 0x0000000D,
    0x00000020, 0x00000000, 0x0004002B, 0x0000000D, 0x0000000E, 0x00000003,
    0x0004001C, 0x0000000F, 0x00000007, 0x0000000E, 0x0004001E, 0x00000010,
    0x00000007, 0x00000006, 0x0005001E, 0x00000011, 0x0000000F, 0x00000010,
    0x00000007, 0x00040020, 0x00000012, 0x00000002, 0x00000011, 0x0004003B,
    0x00000012, 0x00000013, 0x00000002, 0x00040015, 0x00000014, 0x00000020,
    0x00000001, 0x0004002B, 0x00000014, 0x00000015, 0x00000000, 0x0004002B,
    0x00000014, 0x00000016, 0x00000002, 0x00040020, 0x00000017, 0x00000002,
    0x00000007, 0x00040017, 0x0000001E, 0x00000006, 0x00000003, 0x0004002B,
    0x00000014, 0x00000023, 0x00000001, 0x00040020, 0x00000027, 0x00000002,
    0x00000006, 0x00040020, 0x0000002C, 0x00000003, 0x00000007, 0x0004003B,
    0x0000002C, 0x0000002D, 0x00000003, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x0000000C, 0x0000000B, 0x00060041, 0x00000017, 0x00000018, 0x00000013,
    0x00000015, 0x00000016, 0x0004003D, 0x00000007, 0x00000019, 0x00000018,
    0x00050085, 0x00000007, 0x0000001A, 0x0000000C, 0x00000019, 0x00060041,
    0x00000017, 0x0000001B, 0x00000013, 0x00000015, 0x00000015, 0x0004003D,
    0x00000007, 0x0000001C, 0x0000001B, 0x00050081, 0x00000007, 0x0000001D,
    0x0000001A, 0x0000001C, 0x0008004F, 0x0000001E, 0x00000022, 0x0000001D,
    0x0000001D, 0x00000000, 0x00000001, 0x00000002, 0x00060041, 0x00000017,
    0x00000024, 0x00000013, 0x00000023, 0x00000015, 0x0004003D, 0x00000007,
    0x00000025, 0x00000024, 0x0008004F, 0x0000001E, 0x00000026, 0x00000025,
    0x00000025, 0x00000000, 0x00000001, 0x00000002, 0x00060041, 0x00000027,
    0x00000028, 0x00000013, 0x00000023, 0x00000023, 0x0004003D, 0x00000006,
    0x00000029, 0x00000028, 0x00060050, 0x0000001E, 0x0000002A, 0x00000029,
    0x00000029, 0x00000029, 0x0008000C, 0x0000001E, 0x0000002B, 0x00000001,
    0x0000002E, 0x00000022, 0x00000026, 0x0000002A, 0x00050041, 0x00000017,
    0x0000002F, 0x00000013, 0x00000016, 0x0004003D, 0x00000007, 0x00000030,
    0x0000002F, 0x0008004F, 0x0000001E, 0x00000031, 0x00000030, 0x00000030,
    0x00000000, 0x00000001, 0x00000002, 0x00070041, 0x00000027, 0x00000032,
    0x00000013, 0x00000015, 0x00000023, 0x0000000E, 0x0004003D, 0x00000006,
    0x00000033, 0x00000032, 0x0005008E, 0x0000001E, 0x00000034, 0x00000031,
    0x00000033, 0x00050081, 0x0000001E, 0x00000035, 0x0000002B, 0x00000034,
    0x00050051, 0x00000006, 0x00000038, 0x0000001D, 0x00000003, 0x00050051,
    0x00000006, 0x00000039, 0x00000035, 0x00000000, 0x00050051, 0x00000006,
    0x0000003A, 0x00000035, 0x00000001, 0x00050051, 0x00000006, 0x0000003B,
    0x00000035, 0x00000002, 0x00070050, 0x00000007, 0x0000003C, 0x00000039,
    0x0000003A, 0x0000003B, 0x00000038, 0x0003003E, 0x0000002D, 0x0000003C,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a mat3 in a uniform buffer times a
/// vector, glslc_uniform_matrix: the matrix loaded column by column, and
/// matrix_multiply's sum (since 1.29).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(set = 0, binding = 0) uniform Turn {
///     mat3 turn;
///     vec4 shift;
/// } t;
/// void main() {
///     vec3 turned = t.turn * vcolor.rgb;
///     ocolor = vec4(turned + t.shift.xyz, vcolor.a);
/// }
/// ```
const uniform_matrix = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000015, 0x0000001A, 0x00030010,
    0x00000004, 0x00000007, 0x00030047, 0x0000000C, 0x00000002, 0x00040048,
    0x0000000C, 0x00000000, 0x00000005, 0x00050048, 0x0000000C, 0x00000000,
    0x00000007, 0x00000010, 0x00050048, 0x0000000C, 0x00000000, 0x00000023,
    0x00000000, 0x00050048, 0x0000000C, 0x00000001, 0x00000023, 0x00000030,
    0x00040047, 0x0000000E, 0x00000021, 0x00000000, 0x00040047, 0x0000000E,
    0x00000022, 0x00000000, 0x00040047, 0x00000015, 0x0000001E, 0x00000000,
    0x00040047, 0x0000001A, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000003, 0x00040018, 0x0000000A,
    0x00000007, 0x00000003, 0x00040017, 0x0000000B, 0x00000006, 0x00000004,
    0x0004001E, 0x0000000C, 0x0000000A, 0x0000000B, 0x00040020, 0x0000000D,
    0x00000002, 0x0000000C, 0x0004003B, 0x0000000D, 0x0000000E, 0x00000002,
    0x00040015, 0x0000000F, 0x00000020, 0x00000001, 0x0004002B, 0x0000000F,
    0x00000010, 0x00000000, 0x00040020, 0x00000011, 0x00000002, 0x0000000A,
    0x00040020, 0x00000014, 0x00000001, 0x0000000B, 0x0004003B, 0x00000014,
    0x00000015, 0x00000001, 0x00040020, 0x00000019, 0x00000003, 0x0000000B,
    0x0004003B, 0x00000019, 0x0000001A, 0x00000003, 0x0004002B, 0x0000000F,
    0x0000001C, 0x00000001, 0x00040020, 0x0000001D, 0x00000002, 0x0000000B,
    0x00040015, 0x00000022, 0x00000020, 0x00000000, 0x0004002B, 0x00000022,
    0x00000023, 0x00000003, 0x00040020, 0x00000024, 0x00000001, 0x00000006,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x00050041, 0x00000011, 0x00000012, 0x0000000E, 0x00000010,
    0x0004003D, 0x0000000A, 0x00000013, 0x00000012, 0x0004003D, 0x0000000B,
    0x00000016, 0x00000015, 0x0008004F, 0x00000007, 0x00000017, 0x00000016,
    0x00000016, 0x00000000, 0x00000001, 0x00000002, 0x00050091, 0x00000007,
    0x00000018, 0x00000013, 0x00000017, 0x00050041, 0x0000001D, 0x0000001E,
    0x0000000E, 0x0000001C, 0x0004003D, 0x0000000B, 0x0000001F, 0x0000001E,
    0x0008004F, 0x00000007, 0x00000020, 0x0000001F, 0x0000001F, 0x00000000,
    0x00000001, 0x00000002, 0x00050081, 0x00000007, 0x00000021, 0x00000018,
    0x00000020, 0x00050041, 0x00000024, 0x00000025, 0x00000015, 0x00000023,
    0x0004003D, 0x00000006, 0x00000026, 0x00000025, 0x00050051, 0x00000006,
    0x00000027, 0x00000021, 0x00000000, 0x00050051, 0x00000006, 0x00000028,
    0x00000021, 0x00000001, 0x00050051, 0x00000006, 0x00000029, 0x00000021,
    0x00000002, 0x00070050, 0x0000000B, 0x0000002A, 0x00000027, 0x00000028,
    0x00000029, 0x00000026, 0x0003003E, 0x0000001A, 0x0000002A, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O, for the rest of SPIR-V's matrix arithmetic,
/// glslc_uniform_matrices: matrices built of columns, a transpose, the
/// products, a scalar, an outer product, a column and a float of one
/// extracted (since 1.29).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(set = 0, binding = 0) uniform Mats {
///     mat2 a;
///     mat2 b;
///     mat3x2 c;
///     vec4 pad;
/// } m;
/// void main() {
///     mat2 sum = m.a + m.b;
///     mat2 diff = m.a - m.b;
///     mat2 prod = sum * transpose(diff) * vcolor.w;
///     vec2 left = vcolor.xy * prod;
///     vec2 right = (-m.a) * vcolor.zw;
///     vec2 cs = m.c * vcolor.xyz;
///     mat2 made = mat2(vcolor.xy, vcolor.zw);
///     vec2 col = made[1] + prod[0];
///     mat2 outer = outerProduct(vcolor.xy, m.pad.zw);
///     ocolor = vec4(left + right, cs.x + col.y * col.x, prod[1][0] + m.pad.x + outer[1].x);
/// }
/// ```
const uniform_matrices = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000008B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000031, 0x00000070, 0x00030010,
    0x00000004, 0x00000007, 0x00030047, 0x0000000D, 0x00000002, 0x00040048,
    0x0000000D, 0x00000000, 0x00000005, 0x00050048, 0x0000000D, 0x00000000,
    0x00000007, 0x00000010, 0x00050048, 0x0000000D, 0x00000000, 0x00000023,
    0x00000000, 0x00040048, 0x0000000D, 0x00000001, 0x00000005, 0x00050048,
    0x0000000D, 0x00000001, 0x00000007, 0x00000010, 0x00050048, 0x0000000D,
    0x00000001, 0x00000023, 0x00000020, 0x00040048, 0x0000000D, 0x00000002,
    0x00000005, 0x00050048, 0x0000000D, 0x00000002, 0x00000007, 0x00000010,
    0x00050048, 0x0000000D, 0x00000002, 0x00000023, 0x00000040, 0x00050048,
    0x0000000D, 0x00000003, 0x00000023, 0x00000070, 0x00040047, 0x0000000F,
    0x00000021, 0x00000000, 0x00040047, 0x0000000F, 0x00000022, 0x00000000,
    0x00040047, 0x00000031, 0x0000001E, 0x00000000, 0x00040047, 0x00000070,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007,
    0x00000006, 0x00000002, 0x00040018, 0x00000008, 0x00000007, 0x00000002,
    0x00040018, 0x0000000B, 0x00000007, 0x00000003, 0x00040017, 0x0000000C,
    0x00000006, 0x00000004, 0x0006001E, 0x0000000D, 0x00000008, 0x00000008,
    0x0000000B, 0x0000000C, 0x00040020, 0x0000000E, 0x00000002, 0x0000000D,
    0x0004003B, 0x0000000E, 0x0000000F, 0x00000002, 0x00040015, 0x00000010,
    0x00000020, 0x00000001, 0x0004002B, 0x00000010, 0x00000011, 0x00000000,
    0x00040020, 0x00000012, 0x00000002, 0x00000008, 0x0004002B, 0x00000010,
    0x00000015, 0x00000001, 0x00040020, 0x00000030, 0x00000001, 0x0000000C,
    0x0004003B, 0x00000030, 0x00000031, 0x00000001, 0x00040015, 0x00000032,
    0x00000020, 0x00000000, 0x0004002B, 0x00000032, 0x00000033, 0x00000003,
    0x00040020, 0x00000034, 0x00000001, 0x00000006, 0x0004002B, 0x00000010,
    0x0000004A, 0x00000002, 0x00040020, 0x0000004B, 0x00000002, 0x0000000B,
    0x00040017, 0x0000004E, 0x00000006, 0x00000003, 0x0004002B, 0x00000010,
    0x00000069, 0x00000003, 0x00040020, 0x0000006A, 0x00000002, 0x0000000C,
    0x00040020, 0x0000006F, 0x00000003, 0x0000000C, 0x0004003B, 0x0000006F,
    0x00000070, 0x00000003, 0x0004002B, 0x00000032, 0x00000074, 0x00000000,
    0x00040020, 0x00000081, 0x00000002, 0x00000006, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x00050041,
    0x00000012, 0x00000013, 0x0000000F, 0x00000011, 0x0004003D, 0x00000008,
    0x00000014, 0x00000013, 0x00050041, 0x00000012, 0x00000016, 0x0000000F,
    0x00000015, 0x0004003D, 0x00000008, 0x00000017, 0x00000016, 0x00050051,
    0x00000007, 0x00000018, 0x00000014, 0x00000000, 0x00050051, 0x00000007,
    0x00000019, 0x00000017, 0x00000000, 0x00050081, 0x00000007, 0x0000001A,
    0x00000018, 0x00000019, 0x00050051, 0x00000007, 0x0000001B, 0x00000014,
    0x00000001, 0x00050051, 0x00000007, 0x0000001C, 0x00000017, 0x00000001,
    0x00050081, 0x00000007, 0x0000001D, 0x0000001B, 0x0000001C, 0x00050050,
    0x00000008, 0x0000001E, 0x0000001A, 0x0000001D, 0x00050083, 0x00000007,
    0x00000026, 0x00000018, 0x00000019, 0x00050083, 0x00000007, 0x00000029,
    0x0000001B, 0x0000001C, 0x00050050, 0x00000008, 0x0000002A, 0x00000026,
    0x00000029, 0x00040054, 0x00000008, 0x0000002E, 0x0000002A, 0x00050092,
    0x00000008, 0x0000002F, 0x0000001E, 0x0000002E, 0x00050041, 0x00000034,
    0x00000035, 0x00000031, 0x00000033, 0x0004003D, 0x00000006, 0x00000036,
    0x00000035, 0x0005008F, 0x00000008, 0x00000037, 0x0000002F, 0x00000036,
    0x0004003D, 0x0000000C, 0x0000003A, 0x00000031, 0x0007004F, 0x00000007,
    0x0000003B, 0x0000003A, 0x0000003A, 0x00000000, 0x00000001, 0x00050090,
    0x00000007, 0x0000003D, 0x0000003B, 0x00000037, 0x0004007F, 0x00000007,
    0x00000042, 0x00000018, 0x0004007F, 0x00000007, 0x00000044, 0x0000001B,
    0x00050050, 0x00000008, 0x00000045, 0x00000042, 0x00000044, 0x0007004F,
    0x00000007, 0x00000047, 0x0000003A, 0x0000003A, 0x00000002, 0x00000003,
    0x00050091, 0x00000007, 0x00000048, 0x00000045, 0x00000047, 0x00050041,
    0x0000004B, 0x0000004C, 0x0000000F, 0x0000004A, 0x0004003D, 0x0000000B,
    0x0000004D, 0x0000004C, 0x0008004F, 0x0000004E, 0x00000050, 0x0000003A,
    0x0000003A, 0x00000000, 0x00000001, 0x00000002, 0x00050091, 0x00000007,
    0x00000051, 0x0000004D, 0x00000050, 0x00050051, 0x00000006, 0x0000005B,
    0x0000003A, 0x00000002, 0x00050051, 0x00000006, 0x0000005C, 0x0000003A,
    0x00000003, 0x00050050, 0x00000007, 0x0000005E, 0x0000005B, 0x0000005C,
    0x00050051, 0x00000007, 0x00000064, 0x00000037, 0x00000000, 0x00050081,
    0x00000007, 0x00000065, 0x0000005E, 0x00000064, 0x00050041, 0x0000006A,
    0x0000006B, 0x0000000F, 0x00000069, 0x0004003D, 0x0000000C, 0x0000006C,
    0x0000006B, 0x0007004F, 0x00000007, 0x0000006D, 0x0000006C, 0x0000006C,
    0x00000002, 0x00000003, 0x00050093, 0x00000008, 0x0000006E, 0x0000003B,
    0x0000006D, 0x00050081, 0x00000007, 0x00000073, 0x0000003D, 0x00000048,
    0x00050051, 0x00000006, 0x00000077, 0x00000051, 0x00000000, 0x00050051,
    0x00000006, 0x0000007A, 0x00000065, 0x00000001, 0x00050051, 0x00000006,
    0x0000007C, 0x00000065, 0x00000000, 0x00050085, 0x00000006, 0x0000007D,
    0x0000007A, 0x0000007C, 0x00050081, 0x00000006, 0x0000007E, 0x00000077,
    0x0000007D, 0x00060051, 0x00000006, 0x00000080, 0x00000037, 0x00000001,
    0x00000000, 0x00060041, 0x00000081, 0x00000082, 0x0000000F, 0x00000069,
    0x00000074, 0x0004003D, 0x00000006, 0x00000083, 0x00000082, 0x00050081,
    0x00000006, 0x00000084, 0x00000080, 0x00000083, 0x00060051, 0x00000006,
    0x00000086, 0x0000006E, 0x00000001, 0x00000000, 0x00050081, 0x00000006,
    0x00000087, 0x00000084, 0x00000086, 0x00050051, 0x00000006, 0x00000088,
    0x00000073, 0x00000000, 0x00050051, 0x00000006, 0x00000089, 0x00000073,
    0x00000001, 0x00070050, 0x0000000C, 0x0000008A, 0x00000088, 0x00000089,
    0x0000007E, 0x00000087, 0x0003003E, 0x00000070, 0x0000008A, 0x000100FD,
    0x00010038,
};
/// glslc's own output, at -O, of `asItIsVertex` as a vertex shader, the
/// V3D's host tests' glslc_vertex_as_it_is: the place moved by the
/// instance's offset times W, and the colour handed on as it is. The V3D
/// compiles it for the QPU twice, the coordinate program of the position
/// alone (since 1.31).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) out vec4 vcolor;
/// void main() {
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
///     vcolor = c;
/// }
/// ```
const vertex_as_it_is = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x00000016,
    0x00000028, 0x00000029, 0x00030047, 0x0000000B, 0x00000002, 0x00050048,
    0x0000000B, 0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x0000000B,
    0x00000001, 0x0000000B, 0x00000001, 0x00050048, 0x0000000B, 0x00000002,
    0x0000000B, 0x00000003, 0x00050048, 0x0000000B, 0x00000003, 0x0000000B,
    0x00000004, 0x00040047, 0x00000011, 0x0000001E, 0x00000000, 0x00040047,
    0x00000016, 0x0000001E, 0x00000003, 0x00040047, 0x00000028, 0x0000001E,
    0x00000000, 0x00040047, 0x00000029, 0x0000001E, 0x00000001, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040015,
    0x00000008, 0x00000020, 0x00000000, 0x0004002B, 0x00000008, 0x00000009,
    0x00000001, 0x0004001C, 0x0000000A, 0x00000006, 0x00000009, 0x0006001E,
    0x0000000B, 0x00000007, 0x00000006, 0x0000000A, 0x0000000A, 0x00040020,
    0x0000000C, 0x00000003, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D,
    0x00000003, 0x00040015, 0x0000000E, 0x00000020, 0x00000001, 0x0004002B,
    0x0000000E, 0x0000000F, 0x00000000, 0x00040020, 0x00000010, 0x00000001,
    0x00000007, 0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040017,
    0x00000012, 0x00000006, 0x00000002, 0x00040020, 0x00000015, 0x00000001,
    0x00000012, 0x0004003B, 0x00000015, 0x00000016, 0x00000001, 0x0004002B,
    0x00000008, 0x00000018, 0x00000003, 0x00040020, 0x00000019, 0x00000001,
    0x00000006, 0x0004002B, 0x00000008, 0x0000001E, 0x00000002, 0x00040020,
    0x00000026, 0x00000003, 0x00000007, 0x0004003B, 0x00000026, 0x00000028,
    0x00000003, 0x0004003B, 0x00000010, 0x00000029, 0x00000001, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x00000007, 0x00000013, 0x00000011, 0x0007004F, 0x00000012,
    0x00000014, 0x00000013, 0x00000013, 0x00000000, 0x00000001, 0x0004003D,
    0x00000012, 0x00000017, 0x00000016, 0x00050041, 0x00000019, 0x0000001A,
    0x00000011, 0x00000018, 0x0004003D, 0x00000006, 0x0000001B, 0x0000001A,
    0x0005008E, 0x00000012, 0x0000001C, 0x00000017, 0x0000001B, 0x00050081,
    0x00000012, 0x0000001D, 0x00000014, 0x0000001C, 0x00050041, 0x00000019,
    0x0000001F, 0x00000011, 0x0000001E, 0x0004003D, 0x00000006, 0x00000020,
    0x0000001F, 0x00050051, 0x00000006, 0x00000023, 0x0000001D, 0x00000000,
    0x00050051, 0x00000006, 0x00000024, 0x0000001D, 0x00000001, 0x00070050,
    0x00000007, 0x00000025, 0x00000023, 0x00000024, 0x00000020, 0x0000001B,
    0x00050041, 0x00000026, 0x00000027, 0x0000000D, 0x0000000F, 0x0003003E,
    0x00000027, 0x00000025, 0x0004003D, 0x00000007, 0x0000002A, 0x00000029,
    0x0003003E, 0x00000028, 0x0000002A, 0x000100FD, 0x00010038,
};
/// glslc's own output, at -O, for a `readonly` storage buffer, the V3D's
/// host tests' glslc_storage_buffer: a BufferBlock whose last member is a
/// runtime array, read at constant offsets through unifa (since 1.32).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(std430, set = 0, binding = 0) readonly buffer Tints {
///     vec4 tint;
///     float scale;
///     vec4 values[];
/// } tints;
/// void main() {
///     ocolor = vcolor * tints.tint * tints.scale + tints.values[2];
/// }
/// ```
const storage_buffer = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000020, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000000B, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000B, 0x0000001E, 0x00000000, 0x00040047, 0x0000000D,
    0x00000006, 0x00000010, 0x00030047, 0x0000000E, 0x00000003, 0x00040048,
    0x0000000E, 0x00000000, 0x00000018, 0x00050048, 0x0000000E, 0x00000000,
    0x00000023, 0x00000000, 0x00040048, 0x0000000E, 0x00000001, 0x00000018,
    0x00050048, 0x0000000E, 0x00000001, 0x00000023, 0x00000010, 0x00040048,
    0x0000000E, 0x00000002, 0x00000018, 0x00050048, 0x0000000E, 0x00000002,
    0x00000023, 0x00000020, 0x00030047, 0x00000010, 0x00000018, 0x00040047,
    0x00000010, 0x00000021, 0x00000000, 0x00040047, 0x00000010, 0x00000022,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B,
    0x00000008, 0x00000009, 0x00000003, 0x00040020, 0x0000000A, 0x00000001,
    0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001, 0x0003001D,
    0x0000000D, 0x00000007, 0x0005001E, 0x0000000E, 0x00000007, 0x00000006,
    0x0000000D, 0x00040020, 0x0000000F, 0x00000002, 0x0000000E, 0x0004003B,
    0x0000000F, 0x00000010, 0x00000002, 0x00040015, 0x00000011, 0x00000020,
    0x00000001, 0x0004002B, 0x00000011, 0x00000012, 0x00000000, 0x00040020,
    0x00000013, 0x00000002, 0x00000007, 0x0004002B, 0x00000011, 0x00000017,
    0x00000001, 0x00040020, 0x00000018, 0x00000002, 0x00000006, 0x0004002B,
    0x00000011, 0x0000001C, 0x00000002, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x0000000C, 0x0000000B, 0x00050041, 0x00000013, 0x00000014, 0x00000010,
    0x00000012, 0x0004003D, 0x00000007, 0x00000015, 0x00000014, 0x00050085,
    0x00000007, 0x00000016, 0x0000000C, 0x00000015, 0x00050041, 0x00000018,
    0x00000019, 0x00000010, 0x00000017, 0x0004003D, 0x00000006, 0x0000001A,
    0x00000019, 0x0005008E, 0x00000007, 0x0000001B, 0x00000016, 0x0000001A,
    0x00060041, 0x00000013, 0x0000001D, 0x00000010, 0x0000001C, 0x0000001C,
    0x0004003D, 0x00000007, 0x0000001E, 0x0000001D, 0x00050081, 0x00000007,
    0x0000001F, 0x0000001B, 0x0000001E, 0x0003003E, 0x00000009, 0x0000001F,
    0x000100FD, 0x00010038,
};
/// glslc's own output, at -O, for 32-bit integers, the V3D's host tests'
/// glslc_integers: the colour made integers, offset and clamped, and of
/// the push constants' integers a product, shifts, bits, the most and
/// least of two signed and unsigned, comparisons choosing integers, and
/// conversions each way, each landing in a channel (since 1.33).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(push_constant) uniform Push { ivec4 s; uvec4 u; } push;
/// void main() {
///     ivec4 c = clamp(ivec4(vcolor * 255.0) + push.s.x, ivec4(0), ivec4(100));
///     uint green = min(uint(vcolor.y * 255.0), 100u);
///     int r = abs(push.s.y * push.s.z + (push.s.w >> (push.u.z - 2u)));
///     uint g = (((push.u.x >> 25) ^ push.u.y) | (push.u.z << 3)) & ~push.u.w;
///     int b = (max(push.s.y, push.s.z) - min(push.s.y, push.s.z)) * 5 + min(-push.s.y, push.s.z);
///     int a = (push.s.y < push.s.z ? 40 : 0) + (push.u.x < push.u.y ? 32 : 0)
///           + (push.s.z >= push.s.y ? 20 : 0) + (push.u.x > push.u.y ? 12 : 0)
///           + (push.s.y == push.s.z ? 8 : 0) + (push.u.x != push.u.y ? 4 : 0);
///     uint most = (max(push.u.x, push.u.y) >> 27) + (min(push.u.x, push.u.y) >> 2);
///     ocolor = vec4(float(c.x + r), float(green) + float(g), float(c.z + b), float(c.w + a) + float(most)) / 255.0;
/// }
/// ```
const integers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x000000C8, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x000000A7, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00030047, 0x00000014, 0x00000002, 0x00050048, 0x00000014, 0x00000000,
    0x00000023, 0x00000000, 0x00050048, 0x00000014, 0x00000001, 0x00000023,
    0x00000010, 0x00040047, 0x000000A7, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006,
    0x00000020, 0x00000001, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00030016, 0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A,
    0x00000004, 0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B,
    0x0000000C, 0x0000000D, 0x00000001, 0x0004002B, 0x0000000A, 0x0000000F,
    0x437F0000, 0x00040015, 0x00000012, 0x00000020, 0x00000000, 0x00040017,
    0x00000013, 0x00000012, 0x00000004, 0x0004001E, 0x00000014, 0x00000007,
    0x00000013, 0x00040020, 0x00000015, 0x00000009, 0x00000014, 0x0004003B,
    0x00000015, 0x00000016, 0x00000009, 0x0004002B, 0x00000006, 0x00000017,
    0x00000000, 0x0004002B, 0x00000012, 0x00000018, 0x00000000, 0x00040020,
    0x00000019, 0x00000009, 0x00000006, 0x0007002C, 0x00000007, 0x0000001E,
    0x00000017, 0x00000017, 0x00000017, 0x00000017, 0x0004002B, 0x00000006,
    0x0000001F, 0x00000064, 0x0007002C, 0x00000007, 0x00000020, 0x0000001F,
    0x0000001F, 0x0000001F, 0x0000001F, 0x0004002B, 0x00000012, 0x00000024,
    0x00000001, 0x00040020, 0x00000025, 0x00000001, 0x0000000A, 0x0004002B,
    0x00000012, 0x0000002A, 0x00000064, 0x0004002B, 0x00000012, 0x00000030,
    0x00000002, 0x0004002B, 0x00000012, 0x00000034, 0x00000003, 0x0004002B,
    0x00000006, 0x00000037, 0x00000001, 0x00040020, 0x00000038, 0x00000009,
    0x00000012, 0x0004002B, 0x00000006, 0x00000042, 0x00000019, 0x0004002B,
    0x00000006, 0x00000049, 0x00000003, 0x0004002B, 0x00000006, 0x0000005C,
    0x00000005, 0x00020014, 0x0000006A, 0x0004002B, 0x00000006, 0x0000006C,
    0x00000028, 0x0004002B, 0x00000006, 0x00000073, 0x00000020, 0x0004002B,
    0x00000006, 0x0000007B, 0x00000014, 0x0004002B, 0x00000006, 0x00000083,
    0x0000000C, 0x0004002B, 0x00000006, 0x0000008B, 0x00000008, 0x0004002B,
    0x00000006, 0x00000093, 0x00000004, 0x0004002B, 0x00000006, 0x0000009C,
    0x0000001B, 0x0004002B, 0x00000006, 0x000000A3, 0x00000002, 0x00040020,
    0x000000A6, 0x00000003, 0x0000000B, 0x0004003B, 0x000000A6, 0x000000A7,
    0x00000003, 0x0004002B, 0x0000000A, 0x000000C6, 0x3B808081, 0x0007002C,
    0x0000000B, 0x000000C7, 0x000000C6, 0x000000C6, 0x000000C6, 0x000000C6,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D, 0x0005008E,
    0x0000000B, 0x00000010, 0x0000000E, 0x0000000F, 0x0004006E, 0x00000007,
    0x00000011, 0x00000010, 0x00060041, 0x00000019, 0x0000001A, 0x00000016,
    0x00000017, 0x00000018, 0x0004003D, 0x00000006, 0x0000001B, 0x0000001A,
    0x00070050, 0x00000007, 0x0000001C, 0x0000001B, 0x0000001B, 0x0000001B,
    0x0000001B, 0x00050080, 0x00000007, 0x0000001D, 0x00000011, 0x0000001C,
    0x0008000C, 0x00000007, 0x00000021, 0x00000001, 0x0000002D, 0x0000001D,
    0x0000001E, 0x00000020, 0x00050041, 0x00000025, 0x00000026, 0x0000000D,
    0x00000024, 0x0004003D, 0x0000000A, 0x00000027, 0x00000026, 0x00050085,
    0x0000000A, 0x00000028, 0x00000027, 0x0000000F, 0x0004006D, 0x00000012,
    0x00000029, 0x00000028, 0x0007000C, 0x00000012, 0x0000002B, 0x00000001,
    0x00000026, 0x00000029, 0x0000002A, 0x00060041, 0x00000019, 0x0000002E,
    0x00000016, 0x00000017, 0x00000024, 0x0004003D, 0x00000006, 0x0000002F,
    0x0000002E, 0x00060041, 0x00000019, 0x00000031, 0x00000016, 0x00000017,
    0x00000030, 0x0004003D, 0x00000006, 0x00000032, 0x00000031, 0x00050084,
    0x00000006, 0x00000033, 0x0000002F, 0x00000032, 0x00060041, 0x00000019,
    0x00000035, 0x00000016, 0x00000017, 0x00000034, 0x0004003D, 0x00000006,
    0x00000036, 0x00000035, 0x00060041, 0x00000038, 0x00000039, 0x00000016,
    0x00000037, 0x00000030, 0x0004003D, 0x00000012, 0x0000003A, 0x00000039,
    0x00050082, 0x00000012, 0x0000003B, 0x0000003A, 0x00000030, 0x000500C3,
    0x00000006, 0x0000003C, 0x00000036, 0x0000003B, 0x00050080, 0x00000006,
    0x0000003D, 0x00000033, 0x0000003C, 0x0006000C, 0x00000006, 0x0000003E,
    0x00000001, 0x00000005, 0x0000003D, 0x00060041, 0x00000038, 0x00000040,
    0x00000016, 0x00000037, 0x00000018, 0x0004003D, 0x00000012, 0x00000041,
    0x00000040, 0x000500C2, 0x00000012, 0x00000043, 0x00000041, 0x00000042,
    0x00060041, 0x00000038, 0x00000044, 0x00000016, 0x00000037, 0x00000024,
    0x0004003D, 0x00000012, 0x00000045, 0x00000044, 0x000500C6, 0x00000012,
    0x00000046, 0x00000043, 0x00000045, 0x000500C4, 0x00000012, 0x0000004A,
    0x0000003A, 0x00000049, 0x000500C5, 0x00000012, 0x0000004B, 0x00000046,
    0x0000004A, 0x00060041, 0x00000038, 0x0000004C, 0x00000016, 0x00000037,
    0x00000034, 0x0004003D, 0x00000012, 0x0000004D, 0x0000004C, 0x000400C8,
    0x00000012, 0x0000004E, 0x0000004D, 0x000500C7, 0x00000012, 0x0000004F,
    0x0000004B, 0x0000004E, 0x0007000C, 0x00000006, 0x00000055, 0x00000001,
    0x0000002A, 0x0000002F, 0x00000032, 0x0007000C, 0x00000006, 0x0000005A,
    0x00000001, 0x00000027, 0x0000002F, 0x00000032, 0x00050082, 0x00000006,
    0x0000005B, 0x00000055, 0x0000005A, 0x00050084, 0x00000006, 0x0000005D,
    0x0000005B, 0x0000005C, 0x0004007E, 0x00000006, 0x00000060, 0x0000002F,
    0x0007000C, 0x00000006, 0x00000063, 0x00000001, 0x00000027, 0x00000060,
    0x00000032, 0x00050080, 0x00000006, 0x00000064, 0x0000005D, 0x00000063,
    0x000500B1, 0x0000006A, 0x0000006B, 0x0000002F, 0x00000032, 0x000600A9,
    0x00000006, 0x0000006D, 0x0000006B, 0x0000006C, 0x00000017, 0x000500B0,
    0x0000006A, 0x00000072, 0x00000041, 0x00000045, 0x000600A9, 0x00000006,
    0x00000074, 0x00000072, 0x00000073, 0x00000017, 0x00050080, 0x00000006,
    0x00000075, 0x0000006D, 0x00000074, 0x000500AF, 0x0000006A, 0x0000007A,
    0x00000032, 0x0000002F, 0x000600A9, 0x00000006, 0x0000007C, 0x0000007A,
    0x0000007B, 0x00000017, 0x00050080, 0x00000006, 0x0000007D, 0x00000075,
    0x0000007C, 0x000500AC, 0x0000006A, 0x00000082, 0x00000041, 0x00000045,
    0x000600A9, 0x00000006, 0x00000084, 0x00000082, 0x00000083, 0x00000017,
    0x00050080, 0x00000006, 0x00000085, 0x0000007D, 0x00000084, 0x000500AA,
    0x0000006A, 0x0000008A, 0x0000002F, 0x00000032, 0x000600A9, 0x00000006,
    0x0000008C, 0x0000008A, 0x0000008B, 0x00000017, 0x00050080, 0x00000006,
    0x0000008D, 0x00000085, 0x0000008C, 0x000500AB, 0x0000006A, 0x00000092,
    0x00000041, 0x00000045, 0x000600A9, 0x00000006, 0x00000094, 0x00000092,
    0x00000093, 0x00000017, 0x00050080, 0x00000006, 0x00000095, 0x0000008D,
    0x00000094, 0x0007000C, 0x00000012, 0x0000009B, 0x00000001, 0x00000029,
    0x00000041, 0x00000045, 0x000500C2, 0x00000012, 0x0000009D, 0x0000009B,
    0x0000009C, 0x0007000C, 0x00000012, 0x000000A2, 0x00000001, 0x00000026,
    0x00000041, 0x00000045, 0x000500C2, 0x00000012, 0x000000A4, 0x000000A2,
    0x000000A3, 0x00050080, 0x00000012, 0x000000A5, 0x0000009D, 0x000000A4,
    0x00050051, 0x00000006, 0x000000A9, 0x00000021, 0x00000000, 0x00050080,
    0x00000006, 0x000000AB, 0x000000A9, 0x0000003E, 0x0004006F, 0x0000000A,
    0x000000AC, 0x000000AB, 0x00040070, 0x0000000A, 0x000000AE, 0x0000002B,
    0x00040070, 0x0000000A, 0x000000B0, 0x0000004F, 0x00050081, 0x0000000A,
    0x000000B1, 0x000000AE, 0x000000B0, 0x00050051, 0x00000006, 0x000000B3,
    0x00000021, 0x00000002, 0x00050080, 0x00000006, 0x000000B5, 0x000000B3,
    0x00000064, 0x0004006F, 0x0000000A, 0x000000B6, 0x000000B5, 0x00050051,
    0x00000006, 0x000000B8, 0x00000021, 0x00000003, 0x00050080, 0x00000006,
    0x000000BA, 0x000000B8, 0x00000095, 0x0004006F, 0x0000000A, 0x000000BB,
    0x000000BA, 0x00040070, 0x0000000A, 0x000000BD, 0x000000A5, 0x00050081,
    0x0000000A, 0x000000BE, 0x000000BB, 0x000000BD, 0x00070050, 0x0000000B,
    0x000000BF, 0x000000AC, 0x000000B1, 0x000000B6, 0x000000BE, 0x00050085,
    0x0000000B, 0x000000C1, 0x000000BF, 0x000000C7, 0x0003003E, 0x000000A7,
    0x000000C1, 0x000100FD, 0x00010038,
};
/// glslc's own output, at -O, for block reads at offsets computed: a
/// uniform buffer's row, and a storage buffer's float of a vec4, members
/// of its runtime array's triples and a float of its scale, each at an
/// index of the push constants', one + 1 read by two chains (since 1.34).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// struct Triple { vec4 a; vec4 b; vec4 c; };
/// layout(push_constant) uniform Push { int which; int other; } push;
/// layout(set = 0, binding = 0) uniform Block { vec4 rows[8]; } block;
/// layout(set = 0, binding = 1) readonly buffer Storage { vec4 tint; float scale[3]; Triple triples[]; } storage;
/// void main() {
///     vec4 row = block.rows[push.which + 3];
///     float w = storage.tint[push.which];
///     vec4 middle = storage.triples[push.which].b;
///     float k = storage.scale[push.other + 1];
///     vec4 last = storage.triples[push.other + 1].c;
///     ocolor = vcolor * row * w + middle * k + last;
/// }
/// ```
const indexed = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000004D, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000003F, 0x00000041, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000C, 0x00000006, 0x00000010,
    0x00030047, 0x0000000D, 0x00000002, 0x00050048, 0x0000000D, 0x00000000,
    0x00000023, 0x00000000, 0x00040047, 0x0000000F, 0x00000021, 0x00000000,
    0x00040047, 0x0000000F, 0x00000022, 0x00000000, 0x00030047, 0x00000012,
    0x00000002, 0x00050048, 0x00000012, 0x00000000, 0x00000023, 0x00000000,
    0x00050048, 0x00000012, 0x00000001, 0x00000023, 0x00000004, 0x00040047,
    0x00000020, 0x00000006, 0x00000004, 0x00050048, 0x00000021, 0x00000000,
    0x00000023, 0x00000000, 0x00050048, 0x00000021, 0x00000001, 0x00000023,
    0x00000010, 0x00050048, 0x00000021, 0x00000002, 0x00000023, 0x00000020,
    0x00040047, 0x00000022, 0x00000006, 0x00000030, 0x00030047, 0x00000023,
    0x00000003, 0x00040048, 0x00000023, 0x00000000, 0x00000018, 0x00050048,
    0x00000023, 0x00000000, 0x00000023, 0x00000000, 0x00040048, 0x00000023,
    0x00000001, 0x00000018, 0x00050048, 0x00000023, 0x00000001, 0x00000023,
    0x00000010, 0x00040048, 0x00000023, 0x00000002, 0x00000018, 0x00050048,
    0x00000023, 0x00000002, 0x00000023, 0x00000020, 0x00030047, 0x00000025,
    0x00000018, 0x00040047, 0x00000025, 0x00000021, 0x00000001, 0x00040047,
    0x00000025, 0x00000022, 0x00000000, 0x00040047, 0x0000003F, 0x0000001E,
    0x00000000, 0x00040047, 0x00000041, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040015,
    0x0000000A, 0x00000020, 0x00000000, 0x0004002B, 0x0000000A, 0x0000000B,
    0x00000008, 0x0004001C, 0x0000000C, 0x00000007, 0x0000000B, 0x0003001E,
    0x0000000D, 0x0000000C, 0x00040020, 0x0000000E, 0x00000002, 0x0000000D,
    0x0004003B, 0x0000000E, 0x0000000F, 0x00000002, 0x00040015, 0x00000010,
    0x00000020, 0x00000001, 0x0004002B, 0x00000010, 0x00000011, 0x00000000,
    0x0004001E, 0x00000012, 0x00000010, 0x00000010, 0x00040020, 0x00000013,
    0x00000009, 0x00000012, 0x0004003B, 0x00000013, 0x00000014, 0x00000009,
    0x00040020, 0x00000015, 0x00000009, 0x00000010, 0x0004002B, 0x00000010,
    0x00000018, 0x00000003, 0x00040020, 0x0000001A, 0x00000002, 0x00000007,
    0x0004002B, 0x0000000A, 0x0000001F, 0x00000003, 0x0004001C, 0x00000020,
    0x00000006, 0x0000001F, 0x0005001E, 0x00000021, 0x00000007, 0x00000007,
    0x00000007, 0x0003001D, 0x00000022, 0x00000021, 0x0005001E, 0x00000023,
    0x00000007, 0x00000020, 0x00000022, 0x00040020, 0x00000024, 0x00000002,
    0x00000023, 0x0004003B, 0x00000024, 0x00000025, 0x00000002, 0x00040020,
    0x00000028, 0x00000002, 0x00000006, 0x0004002B, 0x00000010, 0x0000002C,
    0x00000002, 0x0004002B, 0x00000010, 0x0000002F, 0x00000001, 0x00040020,
    0x0000003E, 0x00000003, 0x00000007, 0x0004003B, 0x0000003E, 0x0000003F,
    0x00000003, 0x00040020, 0x00000040, 0x00000001, 0x00000007, 0x0004003B,
    0x00000040, 0x00000041, 0x00000001, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x00050041, 0x00000015,
    0x00000016, 0x00000014, 0x00000011, 0x0004003D, 0x00000010, 0x00000017,
    0x00000016, 0x00050080, 0x00000010, 0x00000019, 0x00000017, 0x00000018,
    0x00060041, 0x0000001A, 0x0000001B, 0x0000000F, 0x00000011, 0x00000019,
    0x0004003D, 0x00000007, 0x0000001C, 0x0000001B, 0x00060041, 0x00000028,
    0x00000029, 0x00000025, 0x00000011, 0x00000017, 0x0004003D, 0x00000006,
    0x0000002A, 0x00000029, 0x00070041, 0x0000001A, 0x00000030, 0x00000025,
    0x0000002C, 0x00000017, 0x0000002F, 0x0004003D, 0x00000007, 0x00000031,
    0x00000030, 0x00050041, 0x00000015, 0x00000033, 0x00000014, 0x0000002F,
    0x0004003D, 0x00000010, 0x00000034, 0x00000033, 0x00050080, 0x00000010,
    0x00000035, 0x00000034, 0x0000002F, 0x00060041, 0x00000028, 0x00000036,
    0x00000025, 0x0000002F, 0x00000035, 0x0004003D, 0x00000006, 0x00000037,
    0x00000036, 0x00070041, 0x0000001A, 0x0000003C, 0x00000025, 0x0000002C,
    0x00000035, 0x0000002C, 0x0004003D, 0x00000007, 0x0000003D, 0x0000003C,
    0x0004003D, 0x00000007, 0x00000042, 0x00000041, 0x00050085, 0x00000007,
    0x00000044, 0x00000042, 0x0000001C, 0x0005008E, 0x00000007, 0x00000046,
    0x00000044, 0x0000002A, 0x0005008E, 0x00000007, 0x00000049, 0x00000031,
    0x00000037, 0x00050081, 0x00000007, 0x0000004A, 0x00000046, 0x00000049,
    0x00050081, 0x00000007, 0x0000004C, 0x0000004A, 0x0000003D, 0x0003003E,
    0x0000003F, 0x0000004C, 0x000100FD, 0x00010038,
};
/// glslc's own output, at -O, for block reads at offsets that differ from
/// pixel to pixel: a uniform buffer's row and a storage buffer's triple's
/// b at an index the colour's red gives, and its scale at one the alpha
/// gives, which is 1 everywhere but no constant to the compiler (since
/// 1.35).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// struct Triple { vec4 a; vec4 b; vec4 c; };
/// layout(set = 0, binding = 0) uniform Block { vec4 rows[8]; } block;
/// layout(set = 0, binding = 1) readonly buffer Storage { vec4 tint; float scale[3]; Triple triples[]; } storage;
/// void main() {
///     int i = int(vcolor.x * 1.5);
///     int j = int(vcolor.w + 0.5);
///     ocolor = vcolor * block.rows[i + 3] * storage.scale[j] + storage.triples[i].b * 0.25;
/// }
/// ```
const lanes = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000C, 0x0000001D, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000C, 0x0000001E, 0x00000000,
    0x00040047, 0x0000001D, 0x0000001E, 0x00000000, 0x00040047, 0x00000020,
    0x00000006, 0x00000010, 0x00030047, 0x00000021, 0x00000002, 0x00050048,
    0x00000021, 0x00000000, 0x00000023, 0x00000000, 0x00040047, 0x00000023,
    0x00000021, 0x00000000, 0x00040047, 0x00000023, 0x00000022, 0x00000000,
    0x00040047, 0x0000002C, 0x00000006, 0x00000004, 0x00050048, 0x0000002D,
    0x00000000, 0x00000023, 0x00000000, 0x00050048, 0x0000002D, 0x00000001,
    0x00000023, 0x00000010, 0x00050048, 0x0000002D, 0x00000002, 0x00000023,
    0x00000020, 0x00040047, 0x0000002E, 0x00000006, 0x00000030, 0x00030047,
    0x0000002F, 0x00000003, 0x00040048, 0x0000002F, 0x00000000, 0x00000018,
    0x00050048, 0x0000002F, 0x00000000, 0x00000023, 0x00000000, 0x00040048,
    0x0000002F, 0x00000001, 0x00000018, 0x00050048, 0x0000002F, 0x00000001,
    0x00000023, 0x00000010, 0x00040048, 0x0000002F, 0x00000002, 0x00000018,
    0x00050048, 0x0000002F, 0x00000002, 0x00000023, 0x00000020, 0x00030047,
    0x00000031, 0x00000018, 0x00040047, 0x00000031, 0x00000021, 0x00000001,
    0x00040047, 0x00000031, 0x00000022, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000001, 0x00030016, 0x00000009, 0x00000020, 0x00040017, 0x0000000A,
    0x00000009, 0x00000004, 0x00040020, 0x0000000B, 0x00000001, 0x0000000A,
    0x0004003B, 0x0000000B, 0x0000000C, 0x00000001, 0x00040015, 0x0000000D,
    0x00000020, 0x00000000, 0x0004002B, 0x0000000D, 0x0000000E, 0x00000000,
    0x00040020, 0x0000000F, 0x00000001, 0x00000009, 0x0004002B, 0x00000009,
    0x00000012, 0x3FC00000, 0x0004002B, 0x0000000D, 0x00000016, 0x00000003,
    0x0004002B, 0x00000009, 0x00000019, 0x3F000000, 0x00040020, 0x0000001C,
    0x00000003, 0x0000000A, 0x0004003B, 0x0000001C, 0x0000001D, 0x00000003,
    0x0004002B, 0x0000000D, 0x0000001F, 0x00000008, 0x0004001C, 0x00000020,
    0x0000000A, 0x0000001F, 0x0003001E, 0x00000021, 0x00000020, 0x00040020,
    0x00000022, 0x00000002, 0x00000021, 0x0004003B, 0x00000022, 0x00000023,
    0x00000002, 0x0004002B, 0x00000006, 0x00000024, 0x00000000, 0x0004002B,
    0x00000006, 0x00000026, 0x00000003, 0x00040020, 0x00000028, 0x00000002,
    0x0000000A, 0x0004001C, 0x0000002C, 0x00000009, 0x00000016, 0x0005001E,
    0x0000002D, 0x0000000A, 0x0000000A, 0x0000000A, 0x0003001D, 0x0000002E,
    0x0000002D, 0x0005001E, 0x0000002F, 0x0000000A, 0x0000002C, 0x0000002E,
    0x00040020, 0x00000030, 0x00000002, 0x0000002F, 0x0004003B, 0x00000030,
    0x00000031, 0x00000002, 0x0004002B, 0x00000006, 0x00000032, 0x00000001,
    0x00040020, 0x00000034, 0x00000002, 0x00000009, 0x0004002B, 0x00000006,
    0x00000038, 0x00000002, 0x0004002B, 0x00000009, 0x0000003C, 0x3E800000,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x00050041, 0x0000000F, 0x00000010, 0x0000000C, 0x0000000E,
    0x0004003D, 0x00000009, 0x00000011, 0x00000010, 0x00050085, 0x00000009,
    0x00000013, 0x00000011, 0x00000012, 0x0004006E, 0x00000006, 0x00000014,
    0x00000013, 0x00050041, 0x0000000F, 0x00000017, 0x0000000C, 0x00000016,
    0x0004003D, 0x00000009, 0x00000018, 0x00000017, 0x00050081, 0x00000009,
    0x0000001A, 0x00000018, 0x00000019, 0x0004006E, 0x00000006, 0x0000001B,
    0x0000001A, 0x0004003D, 0x0000000A, 0x0000001E, 0x0000000C, 0x00050080,
    0x00000006, 0x00000027, 0x00000014, 0x00000026, 0x00060041, 0x00000028,
    0x00000029, 0x00000023, 0x00000024, 0x00000027, 0x0004003D, 0x0000000A,
    0x0000002A, 0x00000029, 0x00050085, 0x0000000A, 0x0000002B, 0x0000001E,
    0x0000002A, 0x00060041, 0x00000034, 0x00000035, 0x00000031, 0x00000032,
    0x0000001B, 0x0004003D, 0x00000009, 0x00000036, 0x00000035, 0x0005008E,
    0x0000000A, 0x00000037, 0x0000002B, 0x00000036, 0x00070041, 0x00000028,
    0x0000003A, 0x00000031, 0x00000038, 0x00000014, 0x00000032, 0x0004003D,
    0x0000000A, 0x0000003B, 0x0000003A, 0x0005008E, 0x0000000A, 0x0000003D,
    0x0000003B, 0x0000003C, 0x00050081, 0x0000000A, 0x0000003E, 0x00000037,
    0x0000003D, 0x0003003E, 0x0000001D, 0x0000003E, 0x000100FD, 0x00010038,
};

/// glslc's words of a fragment shader that writes a storage buffer: its
/// count made 2 and its row i the uniform buffer's row i + 3 halved, i
/// the red times 1.5, and the colour times its last, which the V3D reads
/// through the TMU, for the program writes the buffer (since 1.36).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(set = 0, binding = 0) uniform Block { vec4 rows[8]; } block;
/// layout(set = 0, binding = 1) buffer Written { float count; vec4 last; vec4 rows[]; } written;
/// void main() {
///     int i = int(vcolor.x * 1.5);
///     written.count = 2.0;
///     written.rows[i] = block.rows[i + 3] * 0.5;
///     ocolor = vcolor * written.last;
/// }
/// ```
const store_writes = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000034, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000C, 0x0000002E, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000C, 0x0000001E, 0x00000000,
    0x00040047, 0x00000015, 0x00000006, 0x00000010, 0x00030047, 0x00000016,
    0x00000003, 0x00050048, 0x00000016, 0x00000000, 0x00000023, 0x00000000,
    0x00050048, 0x00000016, 0x00000001, 0x00000023, 0x00000010, 0x00050048,
    0x00000016, 0x00000002, 0x00000023, 0x00000020, 0x00040047, 0x00000018,
    0x00000021, 0x00000001, 0x00040047, 0x00000018, 0x00000022, 0x00000000,
    0x00040047, 0x00000020, 0x00000006, 0x00000010, 0x00030047, 0x00000021,
    0x00000002, 0x00050048, 0x00000021, 0x00000000, 0x00000023, 0x00000000,
    0x00040047, 0x00000023, 0x00000021, 0x00000000, 0x00040047, 0x00000023,
    0x00000022, 0x00000000, 0x00040047, 0x0000002E, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015,
    0x00000006, 0x00000020, 0x00000001, 0x00030016, 0x00000009, 0x00000020,
    0x00040017, 0x0000000A, 0x00000009, 0x00000004, 0x00040020, 0x0000000B,
    0x00000001, 0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C, 0x00000001,
    0x00040015, 0x0000000D, 0x00000020, 0x00000000, 0x0004002B, 0x0000000D,
    0x0000000E, 0x00000000, 0x00040020, 0x0000000F, 0x00000001, 0x00000009,
    0x0004002B, 0x00000009, 0x00000012, 0x3FC00000, 0x0003001D, 0x00000015,
    0x0000000A, 0x0005001E, 0x00000016, 0x00000009, 0x0000000A, 0x00000015,
    0x00040020, 0x00000017, 0x00000002, 0x00000016, 0x0004003B, 0x00000017,
    0x00000018, 0x00000002, 0x0004002B, 0x00000006, 0x00000019, 0x00000000,
    0x0004002B, 0x00000009, 0x0000001A, 0x40000000, 0x00040020, 0x0000001B,
    0x00000002, 0x00000009, 0x0004002B, 0x00000006, 0x0000001D, 0x00000002,
    0x0004002B, 0x0000000D, 0x0000001F, 0x00000008, 0x0004001C, 0x00000020,
    0x0000000A, 0x0000001F, 0x0003001E, 0x00000021, 0x00000020, 0x00040020,
    0x00000022, 0x00000002, 0x00000021, 0x0004003B, 0x00000022, 0x00000023,
    0x00000002, 0x0004002B, 0x00000006, 0x00000025, 0x00000003, 0x00040020,
    0x00000027, 0x00000002, 0x0000000A, 0x0004002B, 0x00000009, 0x0000002A,
    0x3F000000, 0x00040020, 0x0000002D, 0x00000003, 0x0000000A, 0x0004003B,
    0x0000002D, 0x0000002E, 0x00000003, 0x0004002B, 0x00000006, 0x00000030,
    0x00000001, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x00050041, 0x0000000F, 0x00000010, 0x0000000C,
    0x0000000E, 0x0004003D, 0x00000009, 0x00000011, 0x00000010, 0x00050085,
    0x00000009, 0x00000013, 0x00000011, 0x00000012, 0x0004006E, 0x00000006,
    0x00000014, 0x00000013, 0x00050041, 0x0000001B, 0x0000001C, 0x00000018,
    0x00000019, 0x0003003E, 0x0000001C, 0x0000001A, 0x00050080, 0x00000006,
    0x00000026, 0x00000014, 0x00000025, 0x00060041, 0x00000027, 0x00000028,
    0x00000023, 0x00000019, 0x00000026, 0x0004003D, 0x0000000A, 0x00000029,
    0x00000028, 0x0005008E, 0x0000000A, 0x0000002B, 0x00000029, 0x0000002A,
    0x00060041, 0x00000027, 0x0000002C, 0x00000018, 0x0000001D, 0x00000014,
    0x0003003E, 0x0000002C, 0x0000002B, 0x0004003D, 0x0000000A, 0x0000002F,
    0x0000000C, 0x00050041, 0x00000027, 0x00000031, 0x00000018, 0x00000030,
    0x0004003D, 0x0000000A, 0x00000032, 0x00000031, 0x00050085, 0x0000000A,
    0x00000033, 0x0000002F, 0x00000032, 0x0003003E, 0x0000002E, 0x00000033,
    0x000100FD, 0x00010038,
};

/// glslc's words of a fragment shader that reads back what
/// `store_writes` wrote, readonly: the row the red picks times the
/// count, plus a quarter of the colour (since 1.36).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(set = 0, binding = 1) readonly buffer Written { float count; vec4 last; vec4 rows[]; } written;
/// void main() {
///     int i = int(vcolor.x * 1.5);
///     ocolor = written.rows[i] * written.count + vcolor * 0.25;
/// }
/// ```
const store_reads = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000029, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000C, 0x00000016, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000C, 0x0000001E, 0x00000000,
    0x00040047, 0x00000016, 0x0000001E, 0x00000000, 0x00040047, 0x00000017,
    0x00000006, 0x00000010, 0x00030047, 0x00000018, 0x00000003, 0x00040048,
    0x00000018, 0x00000000, 0x00000018, 0x00050048, 0x00000018, 0x00000000,
    0x00000023, 0x00000000, 0x00040048, 0x00000018, 0x00000001, 0x00000018,
    0x00050048, 0x00000018, 0x00000001, 0x00000023, 0x00000010, 0x00040048,
    0x00000018, 0x00000002, 0x00000018, 0x00050048, 0x00000018, 0x00000002,
    0x00000023, 0x00000020, 0x00030047, 0x0000001A, 0x00000018, 0x00040047,
    0x0000001A, 0x00000021, 0x00000001, 0x00040047, 0x0000001A, 0x00000022,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00040015, 0x00000006, 0x00000020, 0x00000001, 0x00030016, 0x00000009,
    0x00000020, 0x00040017, 0x0000000A, 0x00000009, 0x00000004, 0x00040020,
    0x0000000B, 0x00000001, 0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C,
    0x00000001, 0x00040015, 0x0000000D, 0x00000020, 0x00000000, 0x0004002B,
    0x0000000D, 0x0000000E, 0x00000000, 0x00040020, 0x0000000F, 0x00000001,
    0x00000009, 0x0004002B, 0x00000009, 0x00000012, 0x3FC00000, 0x00040020,
    0x00000015, 0x00000003, 0x0000000A, 0x0004003B, 0x00000015, 0x00000016,
    0x00000003, 0x0003001D, 0x00000017, 0x0000000A, 0x0005001E, 0x00000018,
    0x00000009, 0x0000000A, 0x00000017, 0x00040020, 0x00000019, 0x00000002,
    0x00000018, 0x0004003B, 0x00000019, 0x0000001A, 0x00000002, 0x0004002B,
    0x00000006, 0x0000001B, 0x00000002, 0x00040020, 0x0000001D, 0x00000002,
    0x0000000A, 0x0004002B, 0x00000006, 0x00000020, 0x00000000, 0x00040020,
    0x00000021, 0x00000002, 0x00000009, 0x0004002B, 0x00000009, 0x00000026,
    0x3E800000, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x00050041, 0x0000000F, 0x00000010, 0x0000000C,
    0x0000000E, 0x0004003D, 0x00000009, 0x00000011, 0x00000010, 0x00050085,
    0x00000009, 0x00000013, 0x00000011, 0x00000012, 0x0004006E, 0x00000006,
    0x00000014, 0x00000013, 0x00060041, 0x0000001D, 0x0000001E, 0x0000001A,
    0x0000001B, 0x00000014, 0x0004003D, 0x0000000A, 0x0000001F, 0x0000001E,
    0x00050041, 0x00000021, 0x00000022, 0x0000001A, 0x00000020, 0x0004003D,
    0x00000009, 0x00000023, 0x00000022, 0x0005008E, 0x0000000A, 0x00000024,
    0x0000001F, 0x00000023, 0x0004003D, 0x0000000A, 0x00000025, 0x0000000C,
    0x0005008E, 0x0000000A, 0x00000027, 0x00000025, 0x00000026, 0x00050081,
    0x0000000A, 0x00000028, 0x00000024, 0x00000027, 0x0003003E, 0x00000016,
    0x00000028, 0x000100FD, 0x00010038,
};

/// glslc's words of a fragment shader that changes a storage buffer's ten
/// words through every atomic GLSL has, by each pixel, the red picking
/// the operands: the V3D's TMU does each in memory, a pixel's lookup that
/// returns the word it found (since 1.37).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(set = 0, binding = 1) buffer Counters { uint count; uint sum; uint bits; int high; int low; uint gone; uint swapped; uint flipped; uint ulow; uint uhigh; } counters;
/// void main() {
///     int i = int(vcolor.x * 1.5);
///     atomicAdd(counters.count, 1u);
///     atomicAdd(counters.sum, 3u);
///     atomicOr(counters.bits, 1u << i);
///     atomicMax(counters.high, i);
///     atomicMin(counters.low, i - 1);
///     atomicAnd(counters.gone, ~(1u << i));
///     atomicExchange(counters.swapped, 7u);
///     atomicCompSwap(counters.flipped, 0u, 5u);
///     atomicMin(counters.ulow, uint(i));
///     atomicMax(counters.uhigh, uint(i) - 2u);
///     ocolor = vcolor;
/// }
/// ```
const store_atomics = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000004D, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000C, 0x0000004B, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000C, 0x0000001E, 0x00000000,
    0x00030047, 0x00000015, 0x00000003, 0x00050048, 0x00000015, 0x00000000,
    0x00000023, 0x00000000, 0x00050048, 0x00000015, 0x00000001, 0x00000023,
    0x00000004, 0x00050048, 0x00000015, 0x00000002, 0x00000023, 0x00000008,
    0x00050048, 0x00000015, 0x00000003, 0x00000023, 0x0000000C, 0x00050048,
    0x00000015, 0x00000004, 0x00000023, 0x00000010, 0x00050048, 0x00000015,
    0x00000005, 0x00000023, 0x00000014, 0x00050048, 0x00000015, 0x00000006,
    0x00000023, 0x00000018, 0x00050048, 0x00000015, 0x00000007, 0x00000023,
    0x0000001C, 0x00050048, 0x00000015, 0x00000008, 0x00000023, 0x00000020,
    0x00050048, 0x00000015, 0x00000009, 0x00000023, 0x00000024, 0x00040047,
    0x00000017, 0x00000021, 0x00000001, 0x00040047, 0x00000017, 0x00000022,
    0x00000000, 0x00040047, 0x0000004B, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006,
    0x00000020, 0x00000001, 0x00030016, 0x00000009, 0x00000020, 0x00040017,
    0x0000000A, 0x00000009, 0x00000004, 0x00040020, 0x0000000B, 0x00000001,
    0x0000000A, 0x0004003B, 0x0000000B, 0x0000000C, 0x00000001, 0x00040015,
    0x0000000D, 0x00000020, 0x00000000, 0x0004002B, 0x0000000D, 0x0000000E,
    0x00000000, 0x00040020, 0x0000000F, 0x00000001, 0x00000009, 0x0004002B,
    0x00000009, 0x00000012, 0x3FC00000, 0x000C001E, 0x00000015, 0x0000000D,
    0x0000000D, 0x0000000D, 0x00000006, 0x00000006, 0x0000000D, 0x0000000D,
    0x0000000D, 0x0000000D, 0x0000000D, 0x00040020, 0x00000016, 0x00000002,
    0x00000015, 0x0004003B, 0x00000016, 0x00000017, 0x00000002, 0x0004002B,
    0x00000006, 0x00000018, 0x00000000, 0x00040020, 0x00000019, 0x00000002,
    0x0000000D, 0x0004002B, 0x0000000D, 0x0000001B, 0x00000001, 0x0004002B,
    0x00000006, 0x0000001D, 0x00000001, 0x0004002B, 0x0000000D, 0x0000001F,
    0x00000003, 0x0004002B, 0x00000006, 0x00000021, 0x00000002, 0x0004002B,
    0x00000006, 0x00000026, 0x00000003, 0x00040020, 0x00000027, 0x00000002,
    0x00000006, 0x0004002B, 0x00000006, 0x0000002B, 0x00000004, 0x0004002B,
    0x00000006, 0x00000030, 0x00000005, 0x0004002B, 0x00000006, 0x00000036,
    0x00000006, 0x0004002B, 0x0000000D, 0x00000038, 0x00000007, 0x0004002B,
    0x00000006, 0x0000003A, 0x00000007, 0x0004002B, 0x0000000D, 0x0000003C,
    0x00000005, 0x0004002B, 0x00000006, 0x0000003E, 0x00000008, 0x0004002B,
    0x00000006, 0x00000043, 0x00000009, 0x0004002B, 0x0000000D, 0x00000047,
    0x00000002, 0x00040020, 0x0000004A, 0x00000003, 0x0000000A, 0x0004003B,
    0x0000004A, 0x0000004B, 0x00000003, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x00050041, 0x0000000F,
    0x00000010, 0x0000000C, 0x0000000E, 0x0004003D, 0x00000009, 0x00000011,
    0x00000010, 0x00050085, 0x00000009, 0x00000013, 0x00000011, 0x00000012,
    0x0004006E, 0x00000006, 0x00000014, 0x00000013, 0x00050041, 0x00000019,
    0x0000001A, 0x00000017, 0x00000018, 0x000700EA, 0x0000000D, 0x0000001C,
    0x0000001A, 0x0000001B, 0x0000000E, 0x0000001B, 0x00050041, 0x00000019,
    0x0000001E, 0x00000017, 0x0000001D, 0x000700EA, 0x0000000D, 0x00000020,
    0x0000001E, 0x0000001B, 0x0000000E, 0x0000001F, 0x00050041, 0x00000019,
    0x00000022, 0x00000017, 0x00000021, 0x000500C4, 0x0000000D, 0x00000024,
    0x0000001B, 0x00000014, 0x000700F1, 0x0000000D, 0x00000025, 0x00000022,
    0x0000001B, 0x0000000E, 0x00000024, 0x00050041, 0x00000027, 0x00000028,
    0x00000017, 0x00000026, 0x000700EE, 0x00000006, 0x0000002A, 0x00000028,
    0x0000001B, 0x0000000E, 0x00000014, 0x00050041, 0x00000027, 0x0000002C,
    0x00000017, 0x0000002B, 0x00050082, 0x00000006, 0x0000002E, 0x00000014,
    0x0000001D, 0x000700EC, 0x00000006, 0x0000002F, 0x0000002C, 0x0000001B,
    0x0000000E, 0x0000002E, 0x00050041, 0x00000019, 0x00000031, 0x00000017,
    0x00000030, 0x000400C8, 0x0000000D, 0x00000034, 0x00000024, 0x000700F0,
    0x0000000D, 0x00000035, 0x00000031, 0x0000001B, 0x0000000E, 0x00000034,
    0x00050041, 0x00000019, 0x00000037, 0x00000017, 0x00000036, 0x000700E5,
    0x0000000D, 0x00000039, 0x00000037, 0x0000001B, 0x0000000E, 0x00000038,
    0x00050041, 0x00000019, 0x0000003B, 0x00000017, 0x0000003A, 0x000900E6,
    0x0000000D, 0x0000003D, 0x0000003B, 0x0000001B, 0x0000000E, 0x0000000E,
    0x0000003C, 0x0000000E, 0x00050041, 0x00000019, 0x0000003F, 0x00000017,
    0x0000003E, 0x0004007C, 0x0000000D, 0x00000041, 0x00000014, 0x000700ED,
    0x0000000D, 0x00000042, 0x0000003F, 0x0000001B, 0x0000000E, 0x00000041,
    0x00050041, 0x00000019, 0x00000044, 0x00000017, 0x00000043, 0x00050082,
    0x0000000D, 0x00000048, 0x00000041, 0x00000047, 0x000700EF, 0x0000000D,
    0x00000049, 0x00000044, 0x0000001B, 0x0000000E, 0x00000048, 0x0004003D,
    0x0000000A, 0x0000004C, 0x0000000C, 0x0003003E, 0x0000004B, 0x0000004C,
    0x000100FD, 0x00010038,
};

/// glslc's words of a fragment shader that reads back what
/// `store_atomics` left, readonly: the count and the sum as fractions,
/// and the other words packed so that one wrong moves the colour, plus a
/// sixteenth of the colour (since 1.37).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// layout(set = 0, binding = 1) readonly buffer Counters { uint count; uint sum; uint bits; int high; int low; uint gone; uint swapped; uint flipped; uint ulow; uint uhigh; } counters;
/// void main() {
///     float code = float(counters.bits + 4u * uint(counters.high) + 8u * uint(counters.low) + 16u * counters.ulow + 32u * (counters.uhigh + 2u));
///     float rest = float(counters.gone) / 512.0 + float(counters.swapped) / 64.0 + float(counters.flipped) / 32.0;
///     ocolor = vec4(float(counters.count) / 65536.0, float(counters.sum) / 196608.0, code / 255.0, rest) + vcolor * 0.0625;
/// }
/// ```
const store_counted = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000065, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000047, 0x0000005A, 0x00030010,
    0x00000004, 0x00000007, 0x00030047, 0x0000000B, 0x00000003, 0x00040048,
    0x0000000B, 0x00000000, 0x00000018, 0x00050048, 0x0000000B, 0x00000000,
    0x00000023, 0x00000000, 0x00040048, 0x0000000B, 0x00000001, 0x00000018,
    0x00050048, 0x0000000B, 0x00000001, 0x00000023, 0x00000004, 0x00040048,
    0x0000000B, 0x00000002, 0x00000018, 0x00050048, 0x0000000B, 0x00000002,
    0x00000023, 0x00000008, 0x00040048, 0x0000000B, 0x00000003, 0x00000018,
    0x00050048, 0x0000000B, 0x00000003, 0x00000023, 0x0000000C, 0x00040048,
    0x0000000B, 0x00000004, 0x00000018, 0x00050048, 0x0000000B, 0x00000004,
    0x00000023, 0x00000010, 0x00040048, 0x0000000B, 0x00000005, 0x00000018,
    0x00050048, 0x0000000B, 0x00000005, 0x00000023, 0x00000014, 0x00040048,
    0x0000000B, 0x00000006, 0x00000018, 0x00050048, 0x0000000B, 0x00000006,
    0x00000023, 0x00000018, 0x00040048, 0x0000000B, 0x00000007, 0x00000018,
    0x00050048, 0x0000000B, 0x00000007, 0x00000023, 0x0000001C, 0x00040048,
    0x0000000B, 0x00000008, 0x00000018, 0x00050048, 0x0000000B, 0x00000008,
    0x00000023, 0x00000020, 0x00040048, 0x0000000B, 0x00000009, 0x00000018,
    0x00050048, 0x0000000B, 0x00000009, 0x00000023, 0x00000024, 0x00030047,
    0x0000000D, 0x00000018, 0x00040047, 0x0000000D, 0x00000021, 0x00000001,
    0x00040047, 0x0000000D, 0x00000022, 0x00000000, 0x00040047, 0x00000047,
    0x0000001E, 0x00000000, 0x00040047, 0x0000005A, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040015, 0x00000009, 0x00000020, 0x00000000,
    0x00040015, 0x0000000A, 0x00000020, 0x00000001, 0x000C001E, 0x0000000B,
    0x00000009, 0x00000009, 0x00000009, 0x0000000A, 0x0000000A, 0x00000009,
    0x00000009, 0x00000009, 0x00000009, 0x00000009, 0x00040020, 0x0000000C,
    0x00000002, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000002,
    0x0004002B, 0x0000000A, 0x0000000E, 0x00000002, 0x00040020, 0x0000000F,
    0x00000002, 0x00000009, 0x0004002B, 0x00000009, 0x00000012, 0x00000004,
    0x0004002B, 0x0000000A, 0x00000013, 0x00000003, 0x00040020, 0x00000014,
    0x00000002, 0x0000000A, 0x0004002B, 0x00000009, 0x0000001A, 0x00000008,
    0x0004002B, 0x0000000A, 0x0000001B, 0x00000004, 0x0004002B, 0x00000009,
    0x00000021, 0x00000010, 0x0004002B, 0x0000000A, 0x00000022, 0x00000008,
    0x0004002B, 0x00000009, 0x00000027, 0x00000020, 0x0004002B, 0x0000000A,
    0x00000028, 0x00000009, 0x0004002B, 0x00000009, 0x0000002B, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000031, 0x00000005, 0x0004002B, 0x0000000A,
    0x00000037, 0x00000006, 0x0004002B, 0x0000000A, 0x0000003E, 0x00000007,
    0x00040017, 0x00000045, 0x00000006, 0x00000004, 0x00040020, 0x00000046,
    0x00000003, 0x00000045, 0x0004003B, 0x00000046, 0x00000047, 0x00000003,
    0x0004002B, 0x0000000A, 0x00000048, 0x00000000, 0x0004002B, 0x0000000A,
    0x0000004E, 0x00000001, 0x00040020, 0x00000059, 0x00000001, 0x00000045,
    0x0004003B, 0x00000059, 0x0000005A, 0x00000001, 0x0004002B, 0x00000006,
    0x0000005C, 0x3D800000, 0x0004002B, 0x00000006, 0x0000005F, 0x3B000000,
    0x0004002B, 0x00000006, 0x00000060, 0x3C800000, 0x0004002B, 0x00000006,
    0x00000061, 0x3D000000, 0x0004002B, 0x00000006, 0x00000062, 0x37800000,
    0x0004002B, 0x00000006, 0x00000063, 0x36AAAAAB, 0x0004002B, 0x00000006,
    0x00000064, 0x3B808081, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x00050041, 0x0000000F, 0x00000010,
    0x0000000D, 0x0000000E, 0x0004003D, 0x00000009, 0x00000011, 0x00000010,
    0x00050041, 0x00000014, 0x00000015, 0x0000000D, 0x00000013, 0x0004003D,
    0x0000000A, 0x00000016, 0x00000015, 0x0004007C, 0x00000009, 0x00000017,
    0x00000016, 0x00050084, 0x00000009, 0x00000018, 0x00000012, 0x00000017,
    0x00050080, 0x00000009, 0x00000019, 0x00000011, 0x00000018, 0x00050041,
    0x00000014, 0x0000001C, 0x0000000D, 0x0000001B, 0x0004003D, 0x0000000A,
    0x0000001D, 0x0000001C, 0x0004007C, 0x00000009, 0x0000001E, 0x0000001D,
    0x00050084, 0x00000009, 0x0000001F, 0x0000001A, 0x0000001E, 0x00050080,
    0x00000009, 0x00000020, 0x00000019, 0x0000001F, 0x00050041, 0x0000000F,
    0x00000023, 0x0000000D, 0x00000022, 0x0004003D, 0x00000009, 0x00000024,
    0x00000023, 0x00050084, 0x00000009, 0x00000025, 0x00000021, 0x00000024,
    0x00050080, 0x00000009, 0x00000026, 0x00000020, 0x00000025, 0x00050041,
    0x0000000F, 0x00000029, 0x0000000D, 0x00000028, 0x0004003D, 0x00000009,
    0x0000002A, 0x00000029, 0x00050080, 0x00000009, 0x0000002C, 0x0000002A,
    0x0000002B, 0x00050084, 0x00000009, 0x0000002D, 0x00000027, 0x0000002C,
    0x00050080, 0x00000009, 0x0000002E, 0x00000026, 0x0000002D, 0x00040070,
    0x00000006, 0x0000002F, 0x0000002E, 0x00050041, 0x0000000F, 0x00000032,
    0x0000000D, 0x00000031, 0x0004003D, 0x00000009, 0x00000033, 0x00000032,
    0x00040070, 0x00000006, 0x00000034, 0x00000033, 0x00050085, 0x00000006,
    0x00000036, 0x00000034, 0x0000005F, 0x00050041, 0x0000000F, 0x00000038,
    0x0000000D, 0x00000037, 0x0004003D, 0x00000009, 0x00000039, 0x00000038,
    0x00040070, 0x00000006, 0x0000003A, 0x00000039, 0x00050085, 0x00000006,
    0x0000003C, 0x0000003A, 0x00000060, 0x00050081, 0x00000006, 0x0000003D,
    0x00000036, 0x0000003C, 0x00050041, 0x0000000F, 0x0000003F, 0x0000000D,
    0x0000003E, 0x0004003D, 0x00000009, 0x00000040, 0x0000003F, 0x00040070,
    0x00000006, 0x00000041, 0x00000040, 0x00050085, 0x00000006, 0x00000043,
    0x00000041, 0x00000061, 0x00050081, 0x00000006, 0x00000044, 0x0000003D,
    0x00000043, 0x00050041, 0x0000000F, 0x00000049, 0x0000000D, 0x00000048,
    0x0004003D, 0x00000009, 0x0000004A, 0x00000049, 0x00040070, 0x00000006,
    0x0000004B, 0x0000004A, 0x00050085, 0x00000006, 0x0000004D, 0x0000004B,
    0x00000062, 0x00050041, 0x0000000F, 0x0000004F, 0x0000000D, 0x0000004E,
    0x0004003D, 0x00000009, 0x00000050, 0x0000004F, 0x00040070, 0x00000006,
    0x00000051, 0x00000050, 0x00050085, 0x00000006, 0x00000053, 0x00000051,
    0x00000063, 0x00050085, 0x00000006, 0x00000056, 0x0000002F, 0x00000064,
    0x00070050, 0x00000045, 0x00000058, 0x0000004D, 0x00000053, 0x00000056,
    0x00000044, 0x0004003D, 0x00000045, 0x0000005B, 0x0000005A, 0x0005008E,
    0x00000045, 0x0000005D, 0x0000005B, 0x0000005C, 0x00050081, 0x00000045,
    0x0000005E, 0x00000058, 0x0000005D, 0x0003003E, 0x00000047, 0x0000005E,
    0x000100FD, 0x00010038,
};
/// glslc's own output, at -O, for a constant mat3 times a vector,
/// glslc_constant_matrix: three constant columns, read where the product
/// first wants them (since 1.30).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// const mat3 turn = mat3(-0.78125, -0.28125, -0.5625,
///                        -0.4375, -0.53125, -0.3125,
///                        -0.375, -0.71875, -0.8125);
/// void main() {
///     ocolor = vec4(turn * (vcolor.rgb - vec3(0.90625, 0.84375, 0.46875)), vcolor.a);
/// }
/// ```
const constant_matrix = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002C, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000001A, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000001A, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x00000008,
    0x00000003, 0x00000007, 0x0004003B, 0x00000008, 0x00000009, 0x00000003,
    0x00040017, 0x0000000A, 0x00000006, 0x00000003, 0x00040018, 0x0000000B,
    0x0000000A, 0x00000003, 0x0004002B, 0x00000006, 0x0000000C, 0xBF480000,
    0x0004002B, 0x00000006, 0x0000000D, 0xBE900000, 0x0004002B, 0x00000006,
    0x0000000E, 0xBF100000, 0x0006002C, 0x0000000A, 0x0000000F, 0x0000000C,
    0x0000000D, 0x0000000E, 0x0004002B, 0x00000006, 0x00000010, 0xBEE00000,
    0x0004002B, 0x00000006, 0x00000011, 0xBF080000, 0x0004002B, 0x00000006,
    0x00000012, 0xBEA00000, 0x0006002C, 0x0000000A, 0x00000013, 0x00000010,
    0x00000011, 0x00000012, 0x0004002B, 0x00000006, 0x00000014, 0xBEC00000,
    0x0004002B, 0x00000006, 0x00000015, 0xBF380000, 0x0004002B, 0x00000006,
    0x00000016, 0xBF500000, 0x0006002C, 0x0000000A, 0x00000017, 0x00000014,
    0x00000015, 0x00000016, 0x0006002C, 0x0000000B, 0x00000018, 0x0000000F,
    0x00000013, 0x00000017, 0x00040020, 0x00000019, 0x00000001, 0x00000007,
    0x0004003B, 0x00000019, 0x0000001A, 0x00000001, 0x0004002B, 0x00000006,
    0x0000001D, 0x3F680000, 0x0004002B, 0x00000006, 0x0000001E, 0x3F580000,
    0x0004002B, 0x00000006, 0x0000001F, 0x3EF00000, 0x0006002C, 0x0000000A,
    0x00000020, 0x0000001D, 0x0000001E, 0x0000001F, 0x00040015, 0x00000023,
    0x00000020, 0x00000000, 0x0004002B, 0x00000023, 0x00000024, 0x00000003,
    0x00040020, 0x00000025, 0x00000001, 0x00000006, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x00000007, 0x0000001B, 0x0000001A, 0x0008004F, 0x0000000A, 0x0000001C,
    0x0000001B, 0x0000001B, 0x00000000, 0x00000001, 0x00000002, 0x00050083,
    0x0000000A, 0x00000021, 0x0000001C, 0x00000020, 0x00050091, 0x0000000A,
    0x00000022, 0x00000018, 0x00000021, 0x00050041, 0x00000025, 0x00000026,
    0x0000001A, 0x00000024, 0x0004003D, 0x00000006, 0x00000027, 0x00000026,
    0x00050051, 0x00000006, 0x00000028, 0x00000022, 0x00000000, 0x00050051,
    0x00000006, 0x00000029, 0x00000022, 0x00000001, 0x00050051, 0x00000006,
    0x0000002A, 0x00000022, 0x00000002, 0x00070050, 0x00000007, 0x0000002B,
    0x00000028, 0x00000029, 0x0000002A, 0x00000027, 0x0003003E, 0x00000009,
    0x0000002B, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a loop of four sums, the V3D's host
/// tests' glslc_looped: the V3D unrolls it as Mesa does, peeling the first
/// run (opt_loop_peel_initial_break) and making the other three of its
/// trip count, and keeps no branch (since 1.40).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 v;
/// layout(location = 0) out vec4 color;
/// void main() {
///     vec4 sum = vec4(0.0);
///     for (int i = 0; i < 4; i++) {
///         sum += v.wzyx * (float(i) * 0.125) + v * 0.0625;
///     }
///     color = sum;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag looped.frag -o looped.spv   # 195 words
/// spirv-val --target-env vulkan1.0 looped.spv            # no output, and 0
/// ```
const for_loop = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000030, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000001A, 0x0000002C, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000001A, 0x0000001E, 0x00000000,
    0x00040047, 0x0000002C, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x0004002B, 0x00000006,
    0x0000000A, 0x00000000, 0x0007002C, 0x00000007, 0x0000000B, 0x0000000A,
    0x0000000A, 0x0000000A, 0x0000000A, 0x00040015, 0x0000000C, 0x00000020,
    0x00000001, 0x0004002B, 0x0000000C, 0x0000000F, 0x00000000, 0x0004002B,
    0x0000000C, 0x00000016, 0x00000004, 0x00020014, 0x00000017, 0x00040020,
    0x00000019, 0x00000001, 0x00000007, 0x0004003B, 0x00000019, 0x0000001A,
    0x00000001, 0x0004002B, 0x00000006, 0x0000001F, 0x3E000000, 0x0004002B,
    0x00000006, 0x00000023, 0x3D800000, 0x0004002B, 0x0000000C, 0x00000029,
    0x00000001, 0x00040020, 0x0000002B, 0x00000003, 0x00000007, 0x0004003B,
    0x0000002B, 0x0000002C, 0x00000003, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x000200F9, 0x00000010,
    0x000200F8, 0x00000010, 0x000700F5, 0x00000007, 0x0000002F, 0x0000000B,
    0x00000005, 0x00000027, 0x00000011, 0x000700F5, 0x0000000C, 0x0000002E,
    0x0000000F, 0x00000005, 0x0000002A, 0x00000011, 0x000500B1, 0x00000017,
    0x00000018, 0x0000002E, 0x00000016, 0x000400F6, 0x00000012, 0x00000011,
    0x00000000, 0x000400FA, 0x00000018, 0x00000011, 0x00000012, 0x000200F8,
    0x00000011, 0x0004003D, 0x00000007, 0x0000001B, 0x0000001A, 0x0009004F,
    0x00000007, 0x0000001C, 0x0000001B, 0x0000001B, 0x00000003, 0x00000002,
    0x00000001, 0x00000000, 0x0004006F, 0x00000006, 0x0000001E, 0x0000002E,
    0x00050085, 0x00000006, 0x00000020, 0x0000001E, 0x0000001F, 0x0005008E,
    0x00000007, 0x00000021, 0x0000001C, 0x00000020, 0x0005008E, 0x00000007,
    0x00000024, 0x0000001B, 0x00000023, 0x00050081, 0x00000007, 0x00000025,
    0x00000021, 0x00000024, 0x00050081, 0x00000007, 0x00000027, 0x0000002F,
    0x00000025, 0x00050080, 0x0000000C, 0x0000002A, 0x0000002E, 0x00000029,
    0x000200F9, 0x00000010, 0x000200F8, 0x00000012, 0x0003003E, 0x0000002C,
    0x0000002F, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a do-while loop, the V3D's host tests'
/// glslc_until: its test at its end, of the counter after its step, two
/// trips and three runs (since 1.40).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 v;
/// layout(location = 0) out vec4 color;
/// void main() {
///     vec4 sum = v;
///     int i = 0;
///     do {
///         sum = max(sum * 0.5, v.wzyx);
///         i++;
///     } while (i < 3);
///     color = sum;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag until.frag -o until.spv   # 159 words
/// spirv-val --target-env vulkan1.0 until.spv           # no output, and 0
/// ```
const do_while = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000027, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000023, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000023, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x00040015, 0x0000000D, 0x00000020, 0x00000001, 0x0004002B, 0x0000000D,
    0x00000010, 0x00000000, 0x0004002B, 0x00000006, 0x00000016, 0x3F000000,
    0x0004002B, 0x0000000D, 0x0000001C, 0x00000001, 0x0004002B, 0x0000000D,
    0x0000001F, 0x00000003, 0x00020014, 0x00000020, 0x00040020, 0x00000022,
    0x00000003, 0x00000007, 0x0004003B, 0x00000022, 0x00000023, 0x00000003,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x00000007, 0x0000000C, 0x0000000B, 0x000200F9,
    0x00000011, 0x000200F8, 0x00000011, 0x000700F5, 0x0000000D, 0x00000026,
    0x00000010, 0x00000005, 0x0000001D, 0x00000011, 0x000700F5, 0x00000007,
    0x00000025, 0x0000000C, 0x00000005, 0x0000001A, 0x00000011, 0x0005008E,
    0x00000007, 0x00000017, 0x00000025, 0x00000016, 0x0009004F, 0x00000007,
    0x00000019, 0x0000000C, 0x0000000C, 0x00000003, 0x00000002, 0x00000001,
    0x00000000, 0x0007000C, 0x00000007, 0x0000001A, 0x00000001, 0x00000028,
    0x00000017, 0x00000019, 0x00050080, 0x0000000D, 0x0000001D, 0x00000026,
    0x0000001C, 0x000500B1, 0x00000020, 0x00000021, 0x0000001D, 0x0000001F,
    0x000400F6, 0x00000013, 0x00000011, 0x00000000, 0x000400FA, 0x00000021,
    0x00000011, 0x00000013, 0x000200F8, 0x00000013, 0x0003003E, 0x00000023,
    0x0000001A, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a loop of a float stepped by a quarter
/// from 0 to under 1, the V3D's host tests' glslc_stepped: a trip count
/// get_iteration works out from the span, four runs (since 1.40).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 v;
/// layout(location = 0) out vec4 color;
/// void main() {
///     vec4 sum = vec4(0.0);
///     for (float x = 0.0; x < 1.0; x += 0.25) {
///         sum = max(sum, v * x);
///     }
///     color = sum;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag stepped.frag -o stepped.spv   # 153 words
/// spirv-val --target-env vulkan1.0 stepped.spv             # no output, and 0
/// ```
const float_loop = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000026, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000019, 0x00000022, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000019, 0x0000001E, 0x00000000,
    0x00040047, 0x00000022, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x0004002B, 0x00000006,
    0x0000000A, 0x00000000, 0x0007002C, 0x00000007, 0x0000000B, 0x0000000A,
    0x0000000A, 0x0000000A, 0x0000000A, 0x0004002B, 0x00000006, 0x00000014,
    0x3F800000, 0x00020014, 0x00000015, 0x00040020, 0x00000018, 0x00000001,
    0x00000007, 0x0004003B, 0x00000018, 0x00000019, 0x00000001, 0x0004002B,
    0x00000006, 0x0000001E, 0x3E800000, 0x00040020, 0x00000021, 0x00000003,
    0x00000007, 0x0004003B, 0x00000021, 0x00000022, 0x00000003, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x000200F9, 0x0000000E, 0x000200F8, 0x0000000E, 0x000700F5, 0x00000007,
    0x00000025, 0x0000000B, 0x00000005, 0x0000001D, 0x0000000F, 0x000700F5,
    0x00000006, 0x00000024, 0x0000000A, 0x00000005, 0x00000020, 0x0000000F,
    0x000500B8, 0x00000015, 0x00000016, 0x00000024, 0x00000014, 0x000400F6,
    0x00000010, 0x0000000F, 0x00000000, 0x000400FA, 0x00000016, 0x0000000F,
    0x00000010, 0x000200F8, 0x0000000F, 0x0004003D, 0x00000007, 0x0000001A,
    0x00000019, 0x0005008E, 0x00000007, 0x0000001C, 0x0000001A, 0x00000024,
    0x0007000C, 0x00000007, 0x0000001D, 0x00000001, 0x00000028, 0x00000025,
    0x0000001C, 0x00050081, 0x00000006, 0x00000020, 0x00000024, 0x0000001E,
    0x000200F9, 0x0000000E, 0x000200F8, 0x00000010, 0x0003003E, 0x00000022,
    0x00000025, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a loop of four samples, the V3D's host
/// tests' glslc_sampled_loop: unrolled, four lookups of the one texture,
/// each at its own coordinate (since 1.41).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec2 uv;
/// layout(location = 0) out vec4 color;
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// void main() {
///     vec4 sum = vec4(0.0);
///     for (int i = 0; i < 4; i++) {
///         sum += texture(tex, uv + vec2(float(i) * 0.125, 0.0));
///     }
///     color = sum * 0.25;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag sampled_loop.frag -o sampled_loop.spv   # 227 words
/// spirv-val --target-env vulkan1.0 sampled_loop.spv                   # no output, and 0
/// ```
const four_samples = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000035, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000020, 0x0000002F, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000001C, 0x00000021, 0x00000000,
    0x00040047, 0x0000001C, 0x00000022, 0x00000000, 0x00040047, 0x00000020,
    0x0000001E, 0x00000000, 0x00040047, 0x0000002F, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x0004002B, 0x00000006, 0x0000000A, 0x00000000, 0x0007002C, 0x00000007,
    0x0000000B, 0x0000000A, 0x0000000A, 0x0000000A, 0x0000000A, 0x00040015,
    0x0000000C, 0x00000020, 0x00000001, 0x0004002B, 0x0000000C, 0x0000000F,
    0x00000000, 0x0004002B, 0x0000000C, 0x00000016, 0x00000004, 0x00020014,
    0x00000017, 0x00090019, 0x00000019, 0x00000006, 0x00000001, 0x00000000,
    0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x0000001A,
    0x00000019, 0x00040020, 0x0000001B, 0x00000000, 0x0000001A, 0x0004003B,
    0x0000001B, 0x0000001C, 0x00000000, 0x00040017, 0x0000001E, 0x00000006,
    0x00000002, 0x00040020, 0x0000001F, 0x00000001, 0x0000001E, 0x0004003B,
    0x0000001F, 0x00000020, 0x00000001, 0x0004002B, 0x00000006, 0x00000024,
    0x3E000000, 0x0004002B, 0x0000000C, 0x0000002C, 0x00000001, 0x00040020,
    0x0000002E, 0x00000003, 0x00000007, 0x0004003B, 0x0000002E, 0x0000002F,
    0x00000003, 0x0004002B, 0x00000006, 0x00000031, 0x3E800000, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x000200F9, 0x00000010, 0x000200F8, 0x00000010, 0x000700F5, 0x00000007,
    0x00000034, 0x0000000B, 0x00000005, 0x0000002A, 0x00000011, 0x000700F5,
    0x0000000C, 0x00000033, 0x0000000F, 0x00000005, 0x0000002D, 0x00000011,
    0x000500B1, 0x00000017, 0x00000018, 0x00000033, 0x00000016, 0x000400F6,
    0x00000012, 0x00000011, 0x00000000, 0x000400FA, 0x00000018, 0x00000011,
    0x00000012, 0x000200F8, 0x00000011, 0x0004003D, 0x0000001A, 0x0000001D,
    0x0000001C, 0x0004003D, 0x0000001E, 0x00000021, 0x00000020, 0x0004006F,
    0x00000006, 0x00000023, 0x00000033, 0x00050085, 0x00000006, 0x00000025,
    0x00000023, 0x00000024, 0x00050050, 0x0000001E, 0x00000026, 0x00000025,
    0x0000000A, 0x00050081, 0x0000001E, 0x00000027, 0x00000021, 0x00000026,
    0x00050057, 0x00000007, 0x00000028, 0x0000001D, 0x00000027, 0x00050081,
    0x00000007, 0x0000002A, 0x00000034, 0x00000028, 0x00050080, 0x0000000C,
    0x0000002D, 0x00000033, 0x0000002C, 0x000200F9, 0x00000010, 0x000200F8,
    0x00000012, 0x0005008E, 0x00000007, 0x00000032, 0x00000034, 0x00000031,
    0x0003003E, 0x0000002F, 0x00000032, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for eight floats of the function's own, one
/// stored at an index the colour's red gives and four read, the V3D's
/// host tests' glslc_scratch_both: the V3D keeps the array in scratch,
/// each lane its own word of each float, from the pipeline's spill
/// buffer, and reads slots[i] back as it stored it (since 1.42).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     float slots[8] = float[](0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875);
///     int i = int(color.x * 7.99);
///     int j = int(color.y * 7.99);
///     slots[i] = color.z;
///     outColor = vec4(slots[j], slots[i], slots[7 - j], slots[3]);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag scratch.frag -o scratch.spv   # 272 words
/// spirv-val --target-env vulkan1.0 scratch.spv              # no output, and 0
/// ```
const scratch_slots = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000001A, 0x0000002F, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000001A, 0x0000001E, 0x00000000,
    0x00040047, 0x0000002F, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040015, 0x00000007, 0x00000020, 0x00000000, 0x0004002B, 0x00000007,
    0x00000008, 0x00000008, 0x0004001C, 0x00000009, 0x00000006, 0x00000008,
    0x00040020, 0x0000000A, 0x00000007, 0x00000009, 0x0004002B, 0x00000006,
    0x0000000C, 0x00000000, 0x0004002B, 0x00000006, 0x0000000D, 0x3E000000,
    0x0004002B, 0x00000006, 0x0000000E, 0x3E800000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3EC00000, 0x0004002B, 0x00000006, 0x00000010, 0x3F000000,
    0x0004002B, 0x00000006, 0x00000011, 0x3F200000, 0x0004002B, 0x00000006,
    0x00000012, 0x3F400000, 0x0004002B, 0x00000006, 0x00000013, 0x3F600000,
    0x000B002C, 0x00000009, 0x00000014, 0x0000000C, 0x0000000D, 0x0000000E,
    0x0000000F, 0x00000010, 0x00000011, 0x00000012, 0x00000013, 0x00040015,
    0x00000015, 0x00000020, 0x00000001, 0x00040017, 0x00000018, 0x00000006,
    0x00000004, 0x00040020, 0x00000019, 0x00000001, 0x00000018, 0x0004003B,
    0x00000019, 0x0000001A, 0x00000001, 0x0004002B, 0x00000007, 0x0000001B,
    0x00000000, 0x00040020, 0x0000001C, 0x00000001, 0x00000006, 0x0004002B,
    0x00000006, 0x0000001F, 0x40FFAE14, 0x0004002B, 0x00000007, 0x00000023,
    0x00000001, 0x0004002B, 0x00000007, 0x00000029, 0x00000002, 0x00040020,
    0x0000002C, 0x00000007, 0x00000006, 0x00040020, 0x0000002E, 0x00000003,
    0x00000018, 0x0004003B, 0x0000002E, 0x0000002F, 0x00000003, 0x0004002B,
    0x00000015, 0x00000036, 0x00000007, 0x0004002B, 0x00000015, 0x0000003B,
    0x00000003, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000007,
    0x0003003E, 0x0000000B, 0x00000014, 0x00050041, 0x0000001C, 0x0000001D,
    0x0000001A, 0x0000001B, 0x0004003D, 0x00000006, 0x0000001E, 0x0000001D,
    0x00050085, 0x00000006, 0x00000020, 0x0000001E, 0x0000001F, 0x0004006E,
    0x00000015, 0x00000021, 0x00000020, 0x00050041, 0x0000001C, 0x00000024,
    0x0000001A, 0x00000023, 0x0004003D, 0x00000006, 0x00000025, 0x00000024,
    0x00050085, 0x00000006, 0x00000026, 0x00000025, 0x0000001F, 0x0004006E,
    0x00000015, 0x00000027, 0x00000026, 0x00050041, 0x0000001C, 0x0000002A,
    0x0000001A, 0x00000029, 0x0004003D, 0x00000006, 0x0000002B, 0x0000002A,
    0x00050041, 0x0000002C, 0x0000002D, 0x0000000B, 0x00000021, 0x0003003E,
    0x0000002D, 0x0000002B, 0x00050041, 0x0000002C, 0x00000031, 0x0000000B,
    0x00000027, 0x0004003D, 0x00000006, 0x00000032, 0x00000031, 0x0004003D,
    0x00000006, 0x00000035, 0x0000002D, 0x00050082, 0x00000015, 0x00000038,
    0x00000036, 0x00000027, 0x00050041, 0x0000002C, 0x00000039, 0x0000000B,
    0x00000038, 0x0004003D, 0x00000006, 0x0000003A, 0x00000039, 0x00050041,
    0x0000002C, 0x0000003C, 0x0000000B, 0x0000003B, 0x0004003D, 0x00000006,
    0x0000003D, 0x0000003C, 0x00070050, 0x00000018, 0x0000003E, 0x00000032,
    0x00000035, 0x0000003A, 0x0000003D, 0x0003003E, 0x0000002F, 0x0000003E,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for an array of two vec2s of the
/// function's own, a float of one stored at an index the colour's red
/// gives and a float of one read at an index the green gives: the V3D
/// turns each access into an if-else tree
/// (nir_lower_indirect_derefs_to_if_else_trees, at v3dv_pipeline.c:432-436)
/// and the trees into bcsels, with no scratch (since 1.43).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec2 two[2] = vec2[](color.xy, color.zw);
///     int i = int(color.x * 1.99);
///     int j = int(color.y * 1.99);
///     two[i].y = color.w * 0.5;
///     float pick = two[j].x;
///     outColor = vec4(pick, two[0].y, two[1].y, i < 1 ? 1.0 : 0.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag trees.frag -o trees.spv   # 281 words
/// spirv-val --target-env vulkan1.0 trees.spv            # no output, and 0
/// ```
const tree_pair = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000041, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000F, 0x00000032, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000F, 0x0000001E, 0x00000000,
    0x00040047, 0x00000032, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00040015, 0x00000008,
    0x00000020, 0x00000000, 0x0004002B, 0x00000008, 0x00000009, 0x00000002,
    0x0004001C, 0x0000000A, 0x00000007, 0x00000009, 0x00040020, 0x0000000B,
    0x00000007, 0x0000000A, 0x00040017, 0x0000000D, 0x00000006, 0x00000004,
    0x00040020, 0x0000000E, 0x00000001, 0x0000000D, 0x0004003B, 0x0000000E,
    0x0000000F, 0x00000001, 0x00040015, 0x00000015, 0x00000020, 0x00000001,
    0x0004002B, 0x00000008, 0x00000018, 0x00000000, 0x00040020, 0x00000019,
    0x00000001, 0x00000006, 0x0004002B, 0x00000006, 0x0000001C, 0x3FFEB852,
    0x0004002B, 0x00000008, 0x00000020, 0x00000001, 0x0004002B, 0x00000008,
    0x00000026, 0x00000003, 0x0004002B, 0x00000006, 0x00000029, 0x3F000000,
    0x00040020, 0x0000002B, 0x00000007, 0x00000006, 0x00040020, 0x00000031,
    0x00000003, 0x0000000D, 0x0004003B, 0x00000031, 0x00000032, 0x00000003,
    0x0004002B, 0x00000015, 0x00000034, 0x00000000, 0x0004002B, 0x00000015,
    0x00000037, 0x00000001, 0x00020014, 0x0000003B, 0x0004002B, 0x00000006,
    0x0000003D, 0x3F800000, 0x0004002B, 0x00000006, 0x0000003E, 0x00000000,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003B, 0x0000000B, 0x0000000C, 0x00000007, 0x0004003D,
    0x0000000D, 0x00000010, 0x0000000F, 0x0007004F, 0x00000007, 0x00000011,
    0x00000010, 0x00000010, 0x00000000, 0x00000001, 0x0007004F, 0x00000007,
    0x00000013, 0x00000010, 0x00000010, 0x00000002, 0x00000003, 0x00050050,
    0x0000000A, 0x00000014, 0x00000011, 0x00000013, 0x0003003E, 0x0000000C,
    0x00000014, 0x00050041, 0x00000019, 0x0000001A, 0x0000000F, 0x00000018,
    0x0004003D, 0x00000006, 0x0000001B, 0x0000001A, 0x00050085, 0x00000006,
    0x0000001D, 0x0000001B, 0x0000001C, 0x0004006E, 0x00000015, 0x0000001E,
    0x0000001D, 0x00050041, 0x00000019, 0x00000021, 0x0000000F, 0x00000020,
    0x0004003D, 0x00000006, 0x00000022, 0x00000021, 0x00050085, 0x00000006,
    0x00000023, 0x00000022, 0x0000001C, 0x0004006E, 0x00000015, 0x00000024,
    0x00000023, 0x00050041, 0x00000019, 0x00000027, 0x0000000F, 0x00000026,
    0x0004003D, 0x00000006, 0x00000028, 0x00000027, 0x00050085, 0x00000006,
    0x0000002A, 0x00000028, 0x00000029, 0x00060041, 0x0000002B, 0x0000002C,
    0x0000000C, 0x0000001E, 0x00000020, 0x0003003E, 0x0000002C, 0x0000002A,
    0x00060041, 0x0000002B, 0x0000002F, 0x0000000C, 0x00000024, 0x00000018,
    0x0004003D, 0x00000006, 0x00000030, 0x0000002F, 0x00060041, 0x0000002B,
    0x00000035, 0x0000000C, 0x00000034, 0x00000020, 0x0004003D, 0x00000006,
    0x00000036, 0x00000035, 0x00060041, 0x0000002B, 0x00000038, 0x0000000C,
    0x00000037, 0x00000020, 0x0004003D, 0x00000006, 0x00000039, 0x00000038,
    0x000500B1, 0x0000003B, 0x0000003C, 0x0000001E, 0x00000037, 0x000600A9,
    0x00000006, 0x0000003F, 0x0000003C, 0x0000003D, 0x0000003E, 0x00070050,
    0x0000000D, 0x00000040, 0x00000030, 0x00000036, 0x00000039, 0x0000003F,
    0x0003003E, 0x00000032, 0x00000040, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a layer of a 2D array, the third float the layer, which the V3D writes to TMUI as a float at the three floats of
/// varying 0, through the sampler bound beside it (since 1.44).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2DArray layers;
/// layout(location = 0) in vec3 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texture(layers, at);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag layers.frag -o layers.spv   # 119 words
/// spirv-val --target-env vulkan1.0 layers.spv         # no output, and 0
/// ```
const shipped_layers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000014, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000001, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000003, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012,
    0x00000011, 0x00050057, 0x00000007, 0x00000013, 0x0000000E, 0x00000012,
    0x0003003E, 0x00000009, 0x00000013, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a cube of an array at the four floats
/// of varying 0, the direction and which cube, through the sampler bound
/// beside it, which the V3D compiles since facet 1.235: the direction
/// normalized as a cube's, the cube left as it is and written to TMUI
/// after R, and the lookup at TMUSCM. The cores read it as the fixed
/// form `texture_cube_array_sampled` does (`layeredFragment`; since
/// 1.83).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform samplerCubeArray skies;
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texture(skies, color);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag cubes.frag -o cubes.spv   # 117 words
/// spirv-val --target-env vulkan1.0 cubes.spv           # no output, and 0
/// ```
const shipped_cubes = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000013, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x0000002D, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0007000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000009,
    0x00000010, 0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x00000009,
    0x0000001E, 0x00000000, 0x00040047, 0x0000000D, 0x00000021, 0x00000000,
    0x00040047, 0x0000000D, 0x00000022, 0x00000000, 0x00040047, 0x00000010,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007,
    0x00000006, 0x00000004, 0x00040020, 0x00000008, 0x00000003, 0x00000007,
    0x0004003B, 0x00000008, 0x00000009, 0x00000003, 0x00090019, 0x0000000A,
    0x00000006, 0x00000003, 0x00000000, 0x00000001, 0x00000000, 0x00000001,
    0x00000000, 0x0003001B, 0x0000000B, 0x0000000A, 0x00040020, 0x0000000C,
    0x00000000, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000000,
    0x00040020, 0x0000000F, 0x00000001, 0x00000007, 0x0004003B, 0x0000000F,
    0x00000010, 0x00000001, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000E,
    0x0000000D, 0x0004003D, 0x00000007, 0x00000011, 0x00000010, 0x00050057,
    0x00000007, 0x00000012, 0x0000000E, 0x00000011, 0x0003003E, 0x00000009,
    0x00000012, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a cube, at a direction, which the V3D normalizes as nir_normalize_cubemap_coords does (v3dv_pipeline.c:406) and starts at TMUSCM at the three floats of
/// varying 0, through the sampler bound beside it (since 1.44).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform samplerCube sky;
/// layout(location = 0) in vec3 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texture(sky, at);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag cube.frag -o cube.spv   # 119 words
/// spirv-val --target-env vulkan1.0 cube.spv         # no output, and 0
/// ```
const shipped_cube = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000014, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000003,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000003, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012,
    0x00000011, 0x00050057, 0x00000007, 0x00000013, 0x0000000E, 0x00000012,
    0x0003003E, 0x00000009, 0x00000013, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a 3D texture, its third float to TMUR at the three floats of
/// varying 0, through the sampler bound beside it (since 1.44).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler3D volume;
/// layout(location = 0) in vec3 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texture(volume, at);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag volume.frag -o volume.spv   # 119 words
/// spirv-val --target-env vulkan1.0 volume.spv         # no output, and 0
/// ```
const shipped_volume = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000014, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000002,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000003, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012,
    0x00000011, 0x00050057, 0x00000007, 0x00000013, 0x0000000E, 0x00000012,
    0x0003003E, 0x00000009, 0x00000013, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a 2D texture at the level three times
/// the first of the two floats of varying 0, OpImageSampleExplicitLod with
/// Lod, which the V3D writes to TMUB and starts at TMUSLOD (since 1.45).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = textureLod(tex, at, at.x * 3.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag lod.frag -o lod.spv   # 151 words
/// spirv-val --target-env vulkan1.0 lod.spv         # no output, and 0
/// ```
const shipped_lod = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000001B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040015, 0x00000013,
    0x00000020, 0x00000000, 0x0004002B, 0x00000013, 0x00000014, 0x00000000,
    0x00040020, 0x00000015, 0x00000001, 0x00000006, 0x0004002B, 0x00000006,
    0x00000018, 0x40400000, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000E,
    0x0000000D, 0x0004003D, 0x0000000F, 0x00000012, 0x00000011, 0x00050041,
    0x00000015, 0x00000016, 0x00000011, 0x00000014, 0x0004003D, 0x00000006,
    0x00000017, 0x00000016, 0x00050085, 0x00000006, 0x00000019, 0x00000017,
    0x00000018, 0x00070058, 0x00000007, 0x0000001A, 0x0000000E, 0x00000012,
    0x00000002, 0x00000019, 0x0003003E, 0x00000009, 0x0000001A, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O, for a 2D texture at the two floats of
/// varying 0, its level biased by the second times a quarter less one:
/// OpImageSampleImplicitLod with Bias, which the V3D writes to TMUB
/// (since 1.45).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texture(tex, at, at.y * 0.25 - 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag bias.frag -o bias.spv   # 160 words
/// spirv-val --target-env vulkan1.0 bias.spv         # no output, and 0
/// ```
const shipped_bias = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000001D, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040015, 0x00000013,
    0x00000020, 0x00000000, 0x0004002B, 0x00000013, 0x00000014, 0x00000001,
    0x00040020, 0x00000015, 0x00000001, 0x00000006, 0x0004002B, 0x00000006,
    0x00000018, 0x3E800000, 0x0004002B, 0x00000006, 0x0000001A, 0x3F800000,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D,
    0x0000000F, 0x00000012, 0x00000011, 0x00050041, 0x00000015, 0x00000016,
    0x00000011, 0x00000014, 0x0004003D, 0x00000006, 0x00000017, 0x00000016,
    0x00050085, 0x00000006, 0x00000019, 0x00000017, 0x00000018, 0x00050083,
    0x00000006, 0x0000001B, 0x00000019, 0x0000001A, 0x00070057, 0x00000007,
    0x0000001C, 0x0000000E, 0x00000012, 0x00000001, 0x0000001B, 0x0003003E,
    0x00000009, 0x0000001C, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the size of a 2D texture at the level
/// the first of the two floats of varying 0 times 4 makes an integer, over
/// 64, and its levels over 8: OpImageQuerySizeLod and OpImageQueryLevels,
/// which the V3D reads as the draw's words of the view's sizes, each
/// shifted right by the level and at least 1, and of its levels (since
/// 1.46).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     ivec2 size = textureSize(tex, int(at.x * 4.0));
///     outColor = vec4(vec2(size) / 64.0, float(textureQueryLevels(tex)) / 8.0, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag size.frag -o size.spv   # 227 words
/// spirv-val --target-env vulkan1.0 size.spv            # no output, and 0
/// ```
const shipped_size = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000033, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000032, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0007000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000012,
    0x0000001F, 0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x0000000E,
    0x00000021, 0x00000000, 0x00040047, 0x0000000E, 0x00000022, 0x00000000,
    0x00040047, 0x00000012, 0x0000001E, 0x00000000, 0x00040047, 0x0000001F,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000001, 0x00040017,
    0x00000007, 0x00000006, 0x00000002, 0x00030016, 0x0000000A, 0x00000020,
    0x00090019, 0x0000000B, 0x0000000A, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x0000000C, 0x0000000B,
    0x00040020, 0x0000000D, 0x00000000, 0x0000000C, 0x0004003B, 0x0000000D,
    0x0000000E, 0x00000000, 0x00040017, 0x00000010, 0x0000000A, 0x00000002,
    0x00040020, 0x00000011, 0x00000001, 0x00000010, 0x0004003B, 0x00000011,
    0x00000012, 0x00000001, 0x00040015, 0x00000013, 0x00000020, 0x00000000,
    0x0004002B, 0x00000013, 0x00000014, 0x00000000, 0x00040020, 0x00000015,
    0x00000001, 0x0000000A, 0x0004002B, 0x0000000A, 0x00000018, 0x40800000,
    0x00040017, 0x0000001D, 0x0000000A, 0x00000004, 0x00040020, 0x0000001E,
    0x00000003, 0x0000001D, 0x0004003B, 0x0000001E, 0x0000001F, 0x00000003,
    0x0004002B, 0x0000000A, 0x0000002B, 0x3F800000, 0x0004002B, 0x0000000A,
    0x00000030, 0x3C800000, 0x0005002C, 0x00000010, 0x00000031, 0x00000030,
    0x00000030, 0x0004002B, 0x0000000A, 0x00000032, 0x3E000000, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x0000000C, 0x0000000F, 0x0000000E, 0x00050041, 0x00000015,
    0x00000016, 0x00000012, 0x00000014, 0x0004003D, 0x0000000A, 0x00000017,
    0x00000016, 0x00050085, 0x0000000A, 0x00000019, 0x00000017, 0x00000018,
    0x0004006E, 0x00000006, 0x0000001A, 0x00000019, 0x00040064, 0x0000000B,
    0x0000001B, 0x0000000F, 0x00050067, 0x00000007, 0x0000001C, 0x0000001B,
    0x0000001A, 0x0004006F, 0x00000010, 0x00000021, 0x0000001C, 0x00050085,
    0x00000010, 0x00000024, 0x00000021, 0x00000031, 0x0004003D, 0x0000000C,
    0x00000025, 0x0000000E, 0x00040064, 0x0000000B, 0x00000026, 0x00000025,
    0x0004006A, 0x00000006, 0x00000027, 0x00000026, 0x0004006F, 0x0000000A,
    0x00000028, 0x00000027, 0x00050085, 0x0000000A, 0x0000002A, 0x00000028,
    0x00000032, 0x00050051, 0x0000000A, 0x0000002C, 0x00000024, 0x00000000,
    0x00050051, 0x0000000A, 0x0000002D, 0x00000024, 0x00000001, 0x00070050,
    0x0000001D, 0x0000002E, 0x0000002C, 0x0000002D, 0x0000002A, 0x0000002B,
    0x0003003E, 0x0000001F, 0x0000002E, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the size of a 2D array at the level the
/// first float times 3 makes an integer, over 32, its layers over 8 and
/// its levels over 4: the layers are the view's, which the V3D does not
/// shift (since 1.46).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2DArray tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     ivec3 size = textureSize(tex, int(at.x * 3.0));
///     outColor = vec4(vec2(size.xy) / 32.0, float(size.z) / 8.0, float(textureQueryLevels(tex)) / 4.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag size_layers.frag -o size_layers.spv   # 252 words
/// spirv-val --target-env vulkan1.0 size_layers.spv                   # no output, and 0
/// ```
const shipped_size_layers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003D, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000032, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0007000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000012,
    0x0000001F, 0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x0000000E,
    0x00000021, 0x00000000, 0x00040047, 0x0000000E, 0x00000022, 0x00000000,
    0x00040047, 0x00000012, 0x0000001E, 0x00000000, 0x00040047, 0x0000001F,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000001, 0x00040017,
    0x00000007, 0x00000006, 0x00000003, 0x00030016, 0x0000000A, 0x00000020,
    0x00090019, 0x0000000B, 0x0000000A, 0x00000001, 0x00000000, 0x00000001,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x0000000C, 0x0000000B,
    0x00040020, 0x0000000D, 0x00000000, 0x0000000C, 0x0004003B, 0x0000000D,
    0x0000000E, 0x00000000, 0x00040017, 0x00000010, 0x0000000A, 0x00000002,
    0x00040020, 0x00000011, 0x00000001, 0x00000010, 0x0004003B, 0x00000011,
    0x00000012, 0x00000001, 0x00040015, 0x00000013, 0x00000020, 0x00000000,
    0x0004002B, 0x00000013, 0x00000014, 0x00000000, 0x00040020, 0x00000015,
    0x00000001, 0x0000000A, 0x0004002B, 0x0000000A, 0x00000018, 0x40400000,
    0x00040017, 0x0000001D, 0x0000000A, 0x00000004, 0x00040020, 0x0000001E,
    0x00000003, 0x0000001D, 0x0004003B, 0x0000001E, 0x0000001F, 0x00000003,
    0x00040017, 0x00000020, 0x00000006, 0x00000002, 0x0004002B, 0x0000000A,
    0x00000039, 0x3D000000, 0x0005002C, 0x00000010, 0x0000003A, 0x00000039,
    0x00000039, 0x0004002B, 0x0000000A, 0x0000003B, 0x3E000000, 0x0004002B,
    0x0000000A, 0x0000003C, 0x3E800000, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000C,
    0x0000000F, 0x0000000E, 0x00050041, 0x00000015, 0x00000016, 0x00000012,
    0x00000014, 0x0004003D, 0x0000000A, 0x00000017, 0x00000016, 0x00050085,
    0x0000000A, 0x00000019, 0x00000017, 0x00000018, 0x0004006E, 0x00000006,
    0x0000001A, 0x00000019, 0x00040064, 0x0000000B, 0x0000001B, 0x0000000F,
    0x00050067, 0x00000007, 0x0000001C, 0x0000001B, 0x0000001A, 0x0007004F,
    0x00000020, 0x00000022, 0x0000001C, 0x0000001C, 0x00000000, 0x00000001,
    0x0004006F, 0x00000010, 0x00000023, 0x00000022, 0x00050085, 0x00000010,
    0x00000026, 0x00000023, 0x0000003A, 0x00050051, 0x00000006, 0x0000002A,
    0x0000001C, 0x00000002, 0x0004006F, 0x0000000A, 0x0000002B, 0x0000002A,
    0x00050085, 0x0000000A, 0x0000002D, 0x0000002B, 0x0000003B, 0x0004003D,
    0x0000000C, 0x0000002E, 0x0000000E, 0x00040064, 0x0000000B, 0x0000002F,
    0x0000002E, 0x0004006A, 0x00000006, 0x00000030, 0x0000002F, 0x0004006F,
    0x0000000A, 0x00000031, 0x00000030, 0x00050085, 0x0000000A, 0x00000033,
    0x00000031, 0x0000003C, 0x00050051, 0x0000000A, 0x00000034, 0x00000026,
    0x00000000, 0x00050051, 0x0000000A, 0x00000035, 0x00000026, 0x00000001,
    0x00070050, 0x0000001D, 0x00000036, 0x00000034, 0x00000035, 0x0000002D,
    0x00000033, 0x0003003E, 0x0000001F, 0x00000036, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the size of a 3D texture at the level
/// half the first float makes an integer, which is 0, over 16, and its
/// levels over 4: the depth is the draw's word of it. The level is read
/// of the varying so that the program reads the two floats the vertex
/// function writes, as the V3D's pipeline asks (since 1.46).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler3D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     ivec3 size = textureSize(tex, int(at.x * 0.5));
///     outColor = vec4(vec3(size) / 16.0, float(textureQueryLevels(tex)) / 4.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag size_volume.frag -o size_volume.spv   # 233 words
/// spirv-val --target-env vulkan1.0 size_volume.spv                   # no output, and 0
/// ```
const shipped_size_volume = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000034, 0x00000000, 0x00020011,
    0x00000001, 0x00020011, 0x00000032, 0x0006000B, 0x00000001, 0x4C534C47,
    0x6474732E, 0x3035342E, 0x00000000, 0x0003000E, 0x00000000, 0x00000001,
    0x0007000F, 0x00000004, 0x00000004, 0x6E69616D, 0x00000000, 0x00000012,
    0x0000001F, 0x00030010, 0x00000004, 0x00000007, 0x00040047, 0x0000000E,
    0x00000021, 0x00000000, 0x00040047, 0x0000000E, 0x00000022, 0x00000000,
    0x00040047, 0x00000012, 0x0000001E, 0x00000000, 0x00040047, 0x0000001F,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000001, 0x00040017,
    0x00000007, 0x00000006, 0x00000003, 0x00030016, 0x0000000A, 0x00000020,
    0x00090019, 0x0000000B, 0x0000000A, 0x00000002, 0x00000000, 0x00000000,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x0000000C, 0x0000000B,
    0x00040020, 0x0000000D, 0x00000000, 0x0000000C, 0x0004003B, 0x0000000D,
    0x0000000E, 0x00000000, 0x00040017, 0x00000010, 0x0000000A, 0x00000002,
    0x00040020, 0x00000011, 0x00000001, 0x00000010, 0x0004003B, 0x00000011,
    0x00000012, 0x00000001, 0x00040015, 0x00000013, 0x00000020, 0x00000000,
    0x0004002B, 0x00000013, 0x00000014, 0x00000000, 0x00040020, 0x00000015,
    0x00000001, 0x0000000A, 0x0004002B, 0x0000000A, 0x00000018, 0x3F000000,
    0x00040017, 0x0000001D, 0x0000000A, 0x00000004, 0x00040020, 0x0000001E,
    0x00000003, 0x0000001D, 0x0004003B, 0x0000001E, 0x0000001F, 0x00000003,
    0x00040017, 0x00000021, 0x0000000A, 0x00000003, 0x0004002B, 0x0000000A,
    0x00000031, 0x3D800000, 0x0006002C, 0x00000021, 0x00000032, 0x00000031,
    0x00000031, 0x00000031, 0x0004002B, 0x0000000A, 0x00000033, 0x3E800000,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000C, 0x0000000F, 0x0000000E, 0x00050041,
    0x00000015, 0x00000016, 0x00000012, 0x00000014, 0x0004003D, 0x0000000A,
    0x00000017, 0x00000016, 0x00050085, 0x0000000A, 0x00000019, 0x00000017,
    0x00000018, 0x0004006E, 0x00000006, 0x0000001A, 0x00000019, 0x00040064,
    0x0000000B, 0x0000001B, 0x0000000F, 0x00050067, 0x00000007, 0x0000001C,
    0x0000001B, 0x0000001A, 0x0004006F, 0x00000021, 0x00000022, 0x0000001C,
    0x00050085, 0x00000021, 0x00000025, 0x00000022, 0x00000032, 0x0004003D,
    0x0000000C, 0x00000026, 0x0000000E, 0x00040064, 0x0000000B, 0x00000027,
    0x00000026, 0x0004006A, 0x00000006, 0x00000028, 0x00000027, 0x0004006F,
    0x0000000A, 0x00000029, 0x00000028, 0x00050085, 0x0000000A, 0x0000002B,
    0x00000029, 0x00000033, 0x00050051, 0x0000000A, 0x0000002C, 0x00000025,
    0x00000000, 0x00050051, 0x0000000A, 0x0000002D, 0x00000025, 0x00000001,
    0x00050051, 0x0000000A, 0x0000002E, 0x00000025, 0x00000002, 0x00070050,
    0x0000001D, 0x0000002F, 0x0000002C, 0x0000002D, 0x0000002E, 0x0000002B,
    0x0003003E, 0x0000001F, 0x0000002F, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the texel of a 2D texture at level 1 at
/// the place the two floats of varying 0 times 32 make integers:
/// OpImageFetch with Lod, which the V3D writes to TMUT and TMUB and starts
/// at TMUSF, with no sampler state (since 1.47).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texelFetch(tex, ivec2(at * 32.0), 1);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag fetch.frag -o fetch.spv   # 150 words
/// spirv-val --target-env vulkan1.0 fetch.spv             # no output, and 0
/// ```
const shipped_fetch = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000001B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x0004002B, 0x00000006,
    0x00000013, 0x42000000, 0x00040015, 0x00000015, 0x00000020, 0x00000001,
    0x00040017, 0x00000016, 0x00000015, 0x00000002, 0x0004002B, 0x00000015,
    0x00000018, 0x00000001, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000E,
    0x0000000D, 0x0004003D, 0x0000000F, 0x00000012, 0x00000011, 0x0005008E,
    0x0000000F, 0x00000014, 0x00000012, 0x00000013, 0x0004006E, 0x00000016,
    0x00000017, 0x00000014, 0x00040064, 0x0000000A, 0x00000019, 0x0000000E,
    0x0007005F, 0x00000007, 0x0000001A, 0x00000019, 0x00000017, 0x00000002,
    0x00000018, 0x0003003E, 0x00000009, 0x0000001A, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the texel of layer 2 of a 2D array at
/// level 1, at the place the two floats times 16 make integers: the layer
/// to TMUI (since 1.47).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2DArray tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texelFetch(tex, ivec3(ivec2(at * 16.0), 2), 1);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag fetch_layers.frag -o fetch_layers.spv   # 174 words
/// spirv-val --target-env vulkan1.0 fetch_layers.spv                    # no output, and 0
/// ```
const shipped_fetch_layers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000020, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000001, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x0004002B, 0x00000006,
    0x00000013, 0x41800000, 0x00040015, 0x00000015, 0x00000020, 0x00000001,
    0x00040017, 0x00000016, 0x00000015, 0x00000002, 0x0004002B, 0x00000015,
    0x00000018, 0x00000002, 0x00040017, 0x00000019, 0x00000015, 0x00000003,
    0x0004002B, 0x00000015, 0x0000001D, 0x00000001, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012,
    0x00000011, 0x0005008E, 0x0000000F, 0x00000014, 0x00000012, 0x00000013,
    0x0004006E, 0x00000016, 0x00000017, 0x00000014, 0x00050051, 0x00000015,
    0x0000001A, 0x00000017, 0x00000000, 0x00050051, 0x00000015, 0x0000001B,
    0x00000017, 0x00000001, 0x00060050, 0x00000019, 0x0000001C, 0x0000001A,
    0x0000001B, 0x00000018, 0x00040064, 0x0000000A, 0x0000001E, 0x0000000E,
    0x0007005F, 0x00000007, 0x0000001F, 0x0000001E, 0x0000001C, 0x00000002,
    0x0000001D, 0x0003003E, 0x00000009, 0x0000001F, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the texel of slice 3 of a 3D texture at
/// level 0, at the place the two floats times 16 make integers: the slice
/// to TMUR (since 1.47).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler3D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texelFetch(tex, ivec3(ivec2(at * 16.0), 3), 0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag fetch_volume.frag -o fetch_volume.spv   # 174 words
/// spirv-val --target-env vulkan1.0 fetch_volume.spv                    # no output, and 0
/// ```
const shipped_fetch_volume = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000020, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000002,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x0004002B, 0x00000006,
    0x00000013, 0x41800000, 0x00040015, 0x00000015, 0x00000020, 0x00000001,
    0x00040017, 0x00000016, 0x00000015, 0x00000002, 0x0004002B, 0x00000015,
    0x00000018, 0x00000003, 0x00040017, 0x00000019, 0x00000015, 0x00000003,
    0x0004002B, 0x00000015, 0x0000001D, 0x00000000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012,
    0x00000011, 0x0005008E, 0x0000000F, 0x00000014, 0x00000012, 0x00000013,
    0x0004006E, 0x00000016, 0x00000017, 0x00000014, 0x00050051, 0x00000015,
    0x0000001A, 0x00000017, 0x00000000, 0x00050051, 0x00000015, 0x0000001B,
    0x00000017, 0x00000001, 0x00060050, 0x00000019, 0x0000001C, 0x0000001A,
    0x0000001B, 0x00000018, 0x00040064, 0x0000000A, 0x0000001E, 0x0000000E,
    0x0007005F, 0x00000007, 0x0000001F, 0x0000001E, 0x0000001C, 0x00000002,
    0x0000001D, 0x0003003E, 0x00000009, 0x0000001F, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the texel of a 2D texture at level 1,
/// (1, -2) texels from the place the two floats times 28 make integers
/// and 2 more: P2's offsets, after a P1 of the default bits. The place is
/// held inside the level, where Vulkan has the texel defined (since
/// 1.47).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texelFetchOffset(tex, ivec2(at * 28.0) + 2, 1, ivec2(1, -2));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag fetch_offset.frag -o fetch_offset.spv   # 174 words
/// spirv-val --target-env vulkan1.0 fetch_offset.spv                    # no output, and 0
/// ```
const shipped_fetch_offset = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000021, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x0004002B, 0x00000006,
    0x00000013, 0x41E00000, 0x00040015, 0x00000015, 0x00000020, 0x00000001,
    0x00040017, 0x00000016, 0x00000015, 0x00000002, 0x0004002B, 0x00000015,
    0x00000018, 0x00000002, 0x0004002B, 0x00000015, 0x0000001B, 0x00000001,
    0x0004002B, 0x00000015, 0x0000001C, 0xFFFFFFFE, 0x0005002C, 0x00000016,
    0x0000001D, 0x0000001B, 0x0000001C, 0x0005002C, 0x00000016, 0x00000020,
    0x00000018, 0x00000018, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000E,
    0x0000000D, 0x0004003D, 0x0000000F, 0x00000012, 0x00000011, 0x0005008E,
    0x0000000F, 0x00000014, 0x00000012, 0x00000013, 0x0004006E, 0x00000016,
    0x00000017, 0x00000014, 0x00050080, 0x00000016, 0x0000001A, 0x00000017,
    0x00000020, 0x00040064, 0x0000000A, 0x0000001E, 0x0000000E, 0x0008005F,
    0x00000007, 0x0000001F, 0x0000001E, 0x0000001A, 0x0000000A, 0x0000001B,
    0x0000001D, 0x0003003E, 0x00000009, 0x0000001F, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a sample of a 2D texture at the centre
/// of the texel of level 0 the two floats of varying 0 fall in, moved by
/// whole texels: the red and the green of the texel at level 1 the fetch
/// reads, times 4 made integers downwards. The sample's coordinate wants
/// the texel in the quad's helper pixels, so the V3D writes the fetch's
/// P1, the per-pixel mask off; and a centre moved by whole texels is no
/// nearer an edge than half a texel, so the V3D's rounding of the place
/// and the cores' agree (since 1.47).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec2 centre = (vec2(ivec2(at * 64.0)) + 0.5) / 64.0;
///     vec2 moved = floor(texelFetch(tex, ivec2(at * 32.0), 1).xy * 4.0);
///     outColor = texture(tex, centre + moved / 64.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag fetch_dependent.frag -o fetch_dependent.spv   # 231 words
/// spirv-val --target-env vulkan1.0 fetch_dependent.spv                       # no output, and 0
/// ```
const shipped_fetch_dependent = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000038, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x0000002B, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x0000001C, 0x00000021, 0x00000000, 0x00040047, 0x0000001C,
    0x00000022, 0x00000000, 0x00040047, 0x0000002B, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000002,
    0x00040020, 0x0000000A, 0x00000001, 0x00000007, 0x0004003B, 0x0000000A,
    0x0000000B, 0x00000001, 0x0004002B, 0x00000006, 0x0000000D, 0x42800000,
    0x00040015, 0x0000000F, 0x00000020, 0x00000001, 0x00040017, 0x00000010,
    0x0000000F, 0x00000002, 0x0004002B, 0x00000006, 0x00000013, 0x3F000000,
    0x00090019, 0x00000019, 0x00000006, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x0000001A, 0x00000019,
    0x00040020, 0x0000001B, 0x00000000, 0x0000001A, 0x0004003B, 0x0000001B,
    0x0000001C, 0x00000000, 0x0004002B, 0x00000006, 0x0000001F, 0x42000000,
    0x0004002B, 0x0000000F, 0x00000022, 0x00000001, 0x00040017, 0x00000024,
    0x00000006, 0x00000004, 0x0004002B, 0x00000006, 0x00000027, 0x40800000,
    0x00040020, 0x0000002A, 0x00000003, 0x00000024, 0x0004003B, 0x0000002A,
    0x0000002B, 0x00000003, 0x0005002C, 0x00000007, 0x00000033, 0x00000013,
    0x00000013, 0x0004002B, 0x00000006, 0x00000035, 0x3C800000, 0x0005002C,
    0x00000007, 0x00000036, 0x00000035, 0x00000035, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x00000007, 0x0000000C, 0x0000000B, 0x0005008E, 0x00000007, 0x0000000E,
    0x0000000C, 0x0000000D, 0x0004006E, 0x00000010, 0x00000011, 0x0000000E,
    0x0004006F, 0x00000007, 0x00000012, 0x00000011, 0x00050081, 0x00000007,
    0x00000015, 0x00000012, 0x00000033, 0x0004003D, 0x0000001A, 0x0000001D,
    0x0000001C, 0x0005008E, 0x00000007, 0x00000020, 0x0000000C, 0x0000001F,
    0x0004006E, 0x00000010, 0x00000021, 0x00000020, 0x00040064, 0x00000019,
    0x00000023, 0x0000001D, 0x0007005F, 0x00000024, 0x00000025, 0x00000023,
    0x00000021, 0x00000002, 0x00000022, 0x0007004F, 0x00000007, 0x00000026,
    0x00000025, 0x00000025, 0x00000000, 0x00000001, 0x0005008E, 0x00000007,
    0x00000028, 0x00000026, 0x00000027, 0x0006000C, 0x00000007, 0x00000029,
    0x00000001, 0x00000008, 0x00000028, 0x0004003D, 0x0000001A, 0x0000002C,
    0x0000001C, 0x00050081, 0x00000007, 0x00000037, 0x00000015, 0x00000029,
    0x00050085, 0x00000007, 0x00000031, 0x00000036, 0x00000037, 0x00050057,
    0x00000024, 0x00000032, 0x0000002C, 0x00000031, 0x0003003E, 0x0000002B,
    0x00000032, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a sample of a 2D texture at the two
/// floats of varying 0 with a gradient of them: along x the first times
/// an eighth and the second times a sixteenth, along y the second times
/// -1/32 and the first times a sixteenth. The V3D makes it a level,
/// lower_gradient's, and samples there (since 1.48).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = textureGrad(tex, at, vec2(at.x * 0.125, at.y * 0.0625), vec2(at.y * -0.03125, at.x * 0.0625));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag grad.frag -o grad.spv   # 198 words
/// spirv-val --target-env vulkan1.0 grad.spv                       # no output, and 0
/// ```
const shipped_grad = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000029, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040015, 0x00000013,
    0x00000020, 0x00000000, 0x0004002B, 0x00000013, 0x00000014, 0x00000000,
    0x00040020, 0x00000015, 0x00000001, 0x00000006, 0x0004002B, 0x00000006,
    0x00000018, 0x3E000000, 0x0004002B, 0x00000013, 0x0000001A, 0x00000001,
    0x0004002B, 0x00000006, 0x0000001D, 0x3D800000, 0x0004002B, 0x00000006,
    0x00000022, 0xBD000000, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000E,
    0x0000000D, 0x0004003D, 0x0000000F, 0x00000012, 0x00000011, 0x00050041,
    0x00000015, 0x00000016, 0x00000011, 0x00000014, 0x0004003D, 0x00000006,
    0x00000017, 0x00000016, 0x00050085, 0x00000006, 0x00000019, 0x00000017,
    0x00000018, 0x00050041, 0x00000015, 0x0000001B, 0x00000011, 0x0000001A,
    0x0004003D, 0x00000006, 0x0000001C, 0x0000001B, 0x00050085, 0x00000006,
    0x0000001E, 0x0000001C, 0x0000001D, 0x00050050, 0x0000000F, 0x0000001F,
    0x00000019, 0x0000001E, 0x00050085, 0x00000006, 0x00000023, 0x0000001C,
    0x00000022, 0x00050085, 0x00000006, 0x00000026, 0x00000017, 0x0000001D,
    0x00050050, 0x0000000F, 0x00000027, 0x00000023, 0x00000026, 0x00080058,
    0x00000007, 0x00000028, 0x0000000E, 0x00000012, 0x00000004, 0x0000001F,
    0x00000027, 0x0003003E, 0x00000009, 0x00000028, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a sample of layer 2 of a 2D array with
/// a gradient: the first float times an eighth along x, the second along
/// y (since 1.48).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2DArray tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = textureGrad(tex, vec3(at, 2.0), vec2(at.x * 0.125, 0.0), vec2(0.0, at.y * 0.125));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag grad_layers.frag -o grad_layers.spv   # 208 words
/// spirv-val --target-env vulkan1.0 grad_layers.spv                       # no output, and 0
/// ```
const shipped_grad_layers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000027, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000001, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x0004002B, 0x00000006,
    0x00000013, 0x40000000, 0x00040017, 0x00000014, 0x00000006, 0x00000003,
    0x00040015, 0x00000018, 0x00000020, 0x00000000, 0x0004002B, 0x00000018,
    0x00000019, 0x00000000, 0x00040020, 0x0000001A, 0x00000001, 0x00000006,
    0x0004002B, 0x00000006, 0x0000001D, 0x3E000000, 0x0004002B, 0x00000006,
    0x0000001F, 0x00000000, 0x0004002B, 0x00000018, 0x00000021, 0x00000001,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D,
    0x0000000F, 0x00000012, 0x00000011, 0x00050051, 0x00000006, 0x00000015,
    0x00000012, 0x00000000, 0x00050051, 0x00000006, 0x00000016, 0x00000012,
    0x00000001, 0x00060050, 0x00000014, 0x00000017, 0x00000015, 0x00000016,
    0x00000013, 0x00050041, 0x0000001A, 0x0000001B, 0x00000011, 0x00000019,
    0x0004003D, 0x00000006, 0x0000001C, 0x0000001B, 0x00050085, 0x00000006,
    0x0000001E, 0x0000001C, 0x0000001D, 0x00050050, 0x0000000F, 0x00000020,
    0x0000001E, 0x0000001F, 0x00050041, 0x0000001A, 0x00000022, 0x00000011,
    0x00000021, 0x0004003D, 0x00000006, 0x00000023, 0x00000022, 0x00050085,
    0x00000006, 0x00000024, 0x00000023, 0x0000001D, 0x00050050, 0x0000000F,
    0x00000025, 0x0000001F, 0x00000024, 0x00080058, 0x00000007, 0x00000026,
    0x0000000E, 0x00000017, 0x00000004, 0x00000020, 0x00000025, 0x0003003E,
    0x00000009, 0x00000026, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for `shipped_grad_layers`' gradient of a 2D
/// texture, (1, -2) texels away: Grad and ConstOffset (since 1.48).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// layout(location = 0) in vec2 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = textureGradOffset(tex, at, vec2(at.x * 0.125, 0.0), vec2(0.0, at.y * 0.125), ivec2(1, -2));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag grad_offset.frag -o grad_offset.spv   # 206 words
/// spirv-val --target-env vulkan1.0 grad_offset.spv                       # no output, and 0
/// ```
const shipped_grad_offset = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000027, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000001,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040015, 0x00000013,
    0x00000020, 0x00000000, 0x0004002B, 0x00000013, 0x00000014, 0x00000000,
    0x00040020, 0x00000015, 0x00000001, 0x00000006, 0x0004002B, 0x00000006,
    0x00000018, 0x3E000000, 0x0004002B, 0x00000006, 0x0000001A, 0x00000000,
    0x0004002B, 0x00000013, 0x0000001C, 0x00000001, 0x00040015, 0x00000021,
    0x00000020, 0x00000001, 0x00040017, 0x00000022, 0x00000021, 0x00000002,
    0x0004002B, 0x00000021, 0x00000023, 0x00000001, 0x0004002B, 0x00000021,
    0x00000024, 0xFFFFFFFE, 0x0005002C, 0x00000022, 0x00000025, 0x00000023,
    0x00000024, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D,
    0x0004003D, 0x0000000F, 0x00000012, 0x00000011, 0x00050041, 0x00000015,
    0x00000016, 0x00000011, 0x00000014, 0x0004003D, 0x00000006, 0x00000017,
    0x00000016, 0x00050085, 0x00000006, 0x00000019, 0x00000017, 0x00000018,
    0x00050050, 0x0000000F, 0x0000001B, 0x00000019, 0x0000001A, 0x00050041,
    0x00000015, 0x0000001D, 0x00000011, 0x0000001C, 0x0004003D, 0x00000006,
    0x0000001E, 0x0000001D, 0x00050085, 0x00000006, 0x0000001F, 0x0000001E,
    0x00000018, 0x00050050, 0x0000000F, 0x00000020, 0x0000001A, 0x0000001F,
    0x00090058, 0x00000007, 0x00000026, 0x0000000E, 0x00000012, 0x0000000C,
    0x0000001B, 0x00000020, 0x00000025, 0x0003003E, 0x00000009, 0x00000026,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a sample of a cube at the three floats
/// of varying 0 with a gradient of them: the first times a quarter along
/// x, the second along y. The V3D makes it a level as
/// lower_gradient_cube_map does, on the face the direction falls on
/// (since 1.49).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform samplerCube sky;
/// layout(location = 0) in vec3 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = textureGrad(sky, at, vec3(at.x * 0.25, 0.0, 0.0), vec3(0.0, at.y * 0.25, 0.0));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag grad_cube.frag -o grad_cube.spv   # 186 words
/// spirv-val --target-env vulkan1.0 grad_cube.spv                       # no output, and 0
/// ```
const shipped_grad_cube = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000022, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000003,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000003, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040015, 0x00000013,
    0x00000020, 0x00000000, 0x0004002B, 0x00000013, 0x00000014, 0x00000000,
    0x00040020, 0x00000015, 0x00000001, 0x00000006, 0x0004002B, 0x00000006,
    0x00000018, 0x3E800000, 0x0004002B, 0x00000006, 0x0000001A, 0x00000000,
    0x0004002B, 0x00000013, 0x0000001C, 0x00000001, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012,
    0x00000011, 0x00050041, 0x00000015, 0x00000016, 0x00000011, 0x00000014,
    0x0004003D, 0x00000006, 0x00000017, 0x00000016, 0x00050085, 0x00000006,
    0x00000019, 0x00000017, 0x00000018, 0x00060050, 0x0000000F, 0x0000001B,
    0x00000019, 0x0000001A, 0x0000001A, 0x00050041, 0x00000015, 0x0000001D,
    0x00000011, 0x0000001C, 0x0004003D, 0x00000006, 0x0000001E, 0x0000001D,
    0x00050085, 0x00000006, 0x0000001F, 0x0000001E, 0x00000018, 0x00060050,
    0x0000000F, 0x00000020, 0x0000001A, 0x0000001F, 0x0000001A, 0x00080058,
    0x00000007, 0x00000021, 0x0000000E, 0x00000012, 0x00000004, 0x0000001B,
    0x00000020, 0x0003003E, 0x00000009, 0x00000021, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a sample of the texture at the two
/// floats of varying 0, and in the true arm of a selection on the first
/// the same sample's blue, green, red and alpha times its red, two more
/// OpImageSampleImplicitLod of the same image and coordinate. The V3D
/// takes the three for one tex, as nir_opt_cse does, and flattens the
/// arm, as nir_opt_peephole_select then does (since 1.50).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec2 uv;
/// layout(location = 0) out vec4 color;
/// layout(set = 0, binding = 0) uniform sampler2D tex;
/// void main() {
///     vec4 c = texture(tex, uv);
///     if (uv.x < 0.5) c = texture(tex, uv).bgra * texture(tex, uv).r;
///     color = c;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag twice.frag -o twice.spv   # 208 words
/// spirv-val --target-env vulkan1.0 twice.spv             # no output, and 0
/// ```
const shipped_twice = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000011, 0x00000028, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x00000021, 0x00000000,
    0x00040047, 0x0000000D, 0x00000022, 0x00000000, 0x00040047, 0x00000011,
    0x0000001E, 0x00000000, 0x00040047, 0x00000028, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00090019, 0x0000000A, 0x00000006, 0x00000001, 0x00000000, 0x00000000,
    0x00000000, 0x00000001, 0x00000000, 0x0003001B, 0x0000000B, 0x0000000A,
    0x00040020, 0x0000000C, 0x00000000, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000000, 0x00040017, 0x0000000F, 0x00000006, 0x00000002,
    0x00040020, 0x00000010, 0x00000001, 0x0000000F, 0x0004003B, 0x00000010,
    0x00000011, 0x00000001, 0x00040015, 0x00000014, 0x00000020, 0x00000000,
    0x0004002B, 0x00000014, 0x00000015, 0x00000000, 0x00040020, 0x00000016,
    0x00000001, 0x00000006, 0x0004002B, 0x00000006, 0x00000019, 0x3F000000,
    0x00020014, 0x0000001A, 0x00040020, 0x00000027, 0x00000003, 0x00000007,
    0x0004003B, 0x00000027, 0x00000028, 0x00000003, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000E, 0x0000000D, 0x0004003D, 0x0000000F, 0x00000012,
    0x00000011, 0x00050057, 0x00000007, 0x00000013, 0x0000000E, 0x00000012,
    0x00050041, 0x00000016, 0x00000017, 0x00000011, 0x00000015, 0x0004003D,
    0x00000006, 0x00000018, 0x00000017, 0x000500B8, 0x0000001A, 0x0000001B,
    0x00000018, 0x00000019, 0x000300F7, 0x0000001D, 0x00000000, 0x000400FA,
    0x0000001B, 0x0000001C, 0x0000001D, 0x000200F8, 0x0000001C, 0x0004003D,
    0x0000000B, 0x0000001E, 0x0000000D, 0x00050057, 0x00000007, 0x00000020,
    0x0000001E, 0x00000012, 0x0009004F, 0x00000007, 0x00000021, 0x00000020,
    0x00000020, 0x00000002, 0x00000001, 0x00000000, 0x00000003, 0x0004003D,
    0x0000000B, 0x00000022, 0x0000000D, 0x00050057, 0x00000007, 0x00000024,
    0x00000022, 0x00000012, 0x00050051, 0x00000006, 0x00000025, 0x00000024,
    0x00000000, 0x0005008E, 0x00000007, 0x00000026, 0x00000021, 0x00000025,
    0x000200F9, 0x0000001D, 0x000200F8, 0x0000001D, 0x000700F5, 0x00000007,
    0x0000002A, 0x00000013, 0x00000005, 0x00000026, 0x0000001C, 0x0003003E,
    0x00000028, 0x0000002A, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for a sample of a cube at the three floats
/// of varying 0, the first and the third negated. The fabs
/// nir_normalize_cubemap_coords takes of each float is of two fnegs,
/// which the V3D takes out of them, as nir_opt_algebraic does (since
/// 1.51).
///
/// ```glsl
/// #version 450
/// layout(set = 0, binding = 0) uniform samplerCube sky;
/// layout(location = 0) in vec3 at;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     outColor = texture(sky, vec3(-at.x, at.y, -at.z));
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag cube_negated.frag -o cube_negated.spv   # 176 words
/// spirv-val --target-env vulkan1.0 cube_negated.spv                     # no output, and 0
/// ```
const shipped_cube_negated = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000021, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000011, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000D, 0x00000021, 0x00000000, 0x00040047, 0x0000000D,
    0x00000022, 0x00000000, 0x00040047, 0x00000011, 0x0000001E, 0x00000000,
    0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016,
    0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004,
    0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B, 0x00000008,
    0x00000009, 0x00000003, 0x00090019, 0x0000000A, 0x00000006, 0x00000003,
    0x00000000, 0x00000000, 0x00000000, 0x00000001, 0x00000000, 0x0003001B,
    0x0000000B, 0x0000000A, 0x00040020, 0x0000000C, 0x00000000, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000000, 0x00040017, 0x0000000F,
    0x00000006, 0x00000003, 0x00040020, 0x00000010, 0x00000001, 0x0000000F,
    0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040015, 0x00000012,
    0x00000020, 0x00000000, 0x0004002B, 0x00000012, 0x00000013, 0x00000000,
    0x00040020, 0x00000014, 0x00000001, 0x00000006, 0x0004002B, 0x00000012,
    0x00000018, 0x00000001, 0x0004002B, 0x00000012, 0x0000001B, 0x00000002,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D, 0x00050041,
    0x00000014, 0x00000015, 0x00000011, 0x00000013, 0x0004003D, 0x00000006,
    0x00000016, 0x00000015, 0x0004007F, 0x00000006, 0x00000017, 0x00000016,
    0x00050041, 0x00000014, 0x00000019, 0x00000011, 0x00000018, 0x0004003D,
    0x00000006, 0x0000001A, 0x00000019, 0x00050041, 0x00000014, 0x0000001C,
    0x00000011, 0x0000001B, 0x0004003D, 0x00000006, 0x0000001D, 0x0000001C,
    0x0004007F, 0x00000006, 0x0000001E, 0x0000001D, 0x00060050, 0x0000000F,
    0x0000001F, 0x00000017, 0x0000001A, 0x0000001E, 0x00050057, 0x00000007,
    0x00000020, 0x0000000E, 0x0000001F, 0x0003003E, 0x00000009, 0x00000020,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for an unsigned division of two integers
/// of the colour that span the word, checked in the program: the V3D
/// lowers it as nir_lower_idiv does, a reciprocal of the SFU's made an
/// integer, a Newton step of it and two of the remainder (since 1.52).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     uvec2 v = uvec2(vcolor.xy * 255.0);
///     uint n = v.x * 16843009u + v.y * 2654435769u;
///     uint d = (((v.y * 16777619u) >> (v.x & 31u)) >> 1) | 1u;
///     uint q = n / d;
///     bool exact = n - q * d < d;
///     ocolor = vec4(vcolor.x, exact ? 1.0 : 0.0, vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag division.frag -o division.spv   # 257 words
/// spirv-val --target-env vulkan1.0 division.spv                 # no output, and 0
/// ```
const shipped_division = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000049, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x0000003E, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x0000003E, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x0004002B, 0x00000006,
    0x00000016, 0x00000000, 0x0004002B, 0x00000006, 0x00000019, 0x01010101,
    0x0004002B, 0x00000006, 0x0000001B, 0x00000001, 0x0004002B, 0x00000006,
    0x0000001E, 0x9E3779B9, 0x0004002B, 0x00000006, 0x00000024, 0x01000193,
    0x0004002B, 0x00000006, 0x00000028, 0x0000001F, 0x00040015, 0x0000002B,
    0x00000020, 0x00000001, 0x0004002B, 0x0000002B, 0x0000002C, 0x00000001,
    0x00020014, 0x00000033, 0x00040020, 0x0000003D, 0x00000003, 0x0000000B,
    0x0004003B, 0x0000003D, 0x0000003E, 0x00000003, 0x00040020, 0x0000003F,
    0x00000001, 0x0000000A, 0x0004002B, 0x0000000A, 0x00000043, 0x3F800000,
    0x0004002B, 0x0000000A, 0x00000044, 0x00000000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000F, 0x0000000D, 0x0007004F, 0x0000000E, 0x00000010,
    0x0000000F, 0x0000000F, 0x00000000, 0x00000001, 0x0005008E, 0x0000000E,
    0x00000012, 0x00000010, 0x00000011, 0x0004006D, 0x00000007, 0x00000013,
    0x00000012, 0x00050051, 0x00000006, 0x00000018, 0x00000013, 0x00000000,
    0x00050084, 0x00000006, 0x0000001A, 0x00000018, 0x00000019, 0x00050051,
    0x00000006, 0x0000001D, 0x00000013, 0x00000001, 0x00050084, 0x00000006,
    0x0000001F, 0x0000001D, 0x0000001E, 0x00050080, 0x00000006, 0x00000020,
    0x0000001A, 0x0000001F, 0x00050084, 0x00000006, 0x00000025, 0x0000001D,
    0x00000024, 0x000500C7, 0x00000006, 0x00000029, 0x00000018, 0x00000028,
    0x000500C2, 0x00000006, 0x0000002A, 0x00000025, 0x00000029, 0x000500C2,
    0x00000006, 0x0000002D, 0x0000002A, 0x0000002C, 0x000500C5, 0x00000006,
    0x0000002E, 0x0000002D, 0x0000001B, 0x00050086, 0x00000006, 0x00000032,
    0x00000020, 0x0000002E, 0x00050084, 0x00000006, 0x00000039, 0x00000032,
    0x0000002E, 0x00050082, 0x00000006, 0x0000003A, 0x00000020, 0x00000039,
    0x000500B0, 0x00000033, 0x0000003C, 0x0000003A, 0x0000002E, 0x00050041,
    0x0000003F, 0x00000040, 0x0000000D, 0x00000016, 0x0004003D, 0x0000000A,
    0x00000041, 0x00000040, 0x000600A9, 0x0000000A, 0x00000045, 0x0000003C,
    0x00000043, 0x00000044, 0x00050041, 0x0000003F, 0x00000046, 0x0000000D,
    0x0000001B, 0x0004003D, 0x0000000A, 0x00000047, 0x00000046, 0x00070050,
    0x0000000B, 0x00000048, 0x00000041, 0x00000045, 0x00000047, 0x00000043,
    0x0003003E, 0x0000003E, 0x00000048, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for GLSL's `%` of two signed integers of
/// the colour, an OpSMod, checked in the program: nir_lower_idiv's
/// emit_idiv of the magnitudes, the dividend's sign and the divisor
/// added where the signs differ (since 1.52).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     ivec2 v = ivec2(vcolor.xy * 255.0);
///     int n = v.x * 16843009 - v.y * 1640531527;
///     int s = (v.y * 16777619) >> (v.x & 31);
///     int sign = s < 0 ? -1 : 1;
///     int d = ((s ^ (s >> 31)) | 1025) * sign;
///     int m = n % d;
///     int t = n - m - int(floor(float(n) / float(d))) * d;
///     uint ranged = uint(uint(m * sign) < uint(d * sign));
///     uint multiple = uint(t == 0) | uint(t == d) | uint(t == -d);
///     ocolor = vec4(vcolor.x, float(ranged & multiple), vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag modulus.frag -o modulus.spv   # 388 words
/// spirv-val --target-env vulkan1.0 modulus.spv                # no output, and 0
/// ```
const shipped_modulus = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000077, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x0000006B, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x0000006B, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000001, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x00040015, 0x00000016,
    0x00000020, 0x00000000, 0x0004002B, 0x00000016, 0x00000017, 0x00000000,
    0x0004002B, 0x00000006, 0x0000001A, 0x01010101, 0x0004002B, 0x00000016,
    0x0000001C, 0x00000001, 0x0004002B, 0x00000006, 0x0000001F, 0x61C88647,
    0x0004002B, 0x00000006, 0x00000025, 0x01000193, 0x0004002B, 0x00000006,
    0x00000029, 0x0000001F, 0x0004002B, 0x00000006, 0x0000002E, 0x00000000,
    0x00020014, 0x0000002F, 0x0004002B, 0x00000006, 0x00000031, 0xFFFFFFFF,
    0x0004002B, 0x00000006, 0x00000032, 0x00000001, 0x0004002B, 0x00000006,
    0x00000039, 0x00000401, 0x00040020, 0x0000006A, 0x00000003, 0x0000000B,
    0x0004003B, 0x0000006A, 0x0000006B, 0x00000003, 0x00040020, 0x0000006C,
    0x00000001, 0x0000000A, 0x0004002B, 0x0000000A, 0x00000075, 0x3F800000,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000B, 0x0000000F, 0x0000000D, 0x0007004F,
    0x0000000E, 0x00000010, 0x0000000F, 0x0000000F, 0x00000000, 0x00000001,
    0x0005008E, 0x0000000E, 0x00000012, 0x00000010, 0x00000011, 0x0004006E,
    0x00000007, 0x00000013, 0x00000012, 0x00050051, 0x00000006, 0x00000019,
    0x00000013, 0x00000000, 0x00050084, 0x00000006, 0x0000001B, 0x00000019,
    0x0000001A, 0x00050051, 0x00000006, 0x0000001E, 0x00000013, 0x00000001,
    0x00050084, 0x00000006, 0x00000020, 0x0000001E, 0x0000001F, 0x00050082,
    0x00000006, 0x00000021, 0x0000001B, 0x00000020, 0x00050084, 0x00000006,
    0x00000026, 0x0000001E, 0x00000025, 0x000500C7, 0x00000006, 0x0000002A,
    0x00000019, 0x00000029, 0x000500C3, 0x00000006, 0x0000002B, 0x00000026,
    0x0000002A, 0x000500B1, 0x0000002F, 0x00000030, 0x0000002B, 0x0000002E,
    0x000600A9, 0x00000006, 0x00000033, 0x00000030, 0x00000031, 0x00000032,
    0x000500C3, 0x00000006, 0x00000037, 0x0000002B, 0x00000029, 0x000500C6,
    0x00000006, 0x00000038, 0x0000002B, 0x00000037, 0x000500C5, 0x00000006,
    0x0000003A, 0x00000038, 0x00000039, 0x00050084, 0x00000006, 0x0000003C,
    0x0000003A, 0x00000033, 0x0005008B, 0x00000006, 0x00000040, 0x00000021,
    0x0000003C, 0x00050082, 0x00000006, 0x00000044, 0x00000021, 0x00000040,
    0x0004006F, 0x0000000A, 0x00000046, 0x00000021, 0x0004006F, 0x0000000A,
    0x00000048, 0x0000003C, 0x00050088, 0x0000000A, 0x00000049, 0x00000046,
    0x00000048, 0x0006000C, 0x0000000A, 0x0000004A, 0x00000001, 0x00000008,
    0x00000049, 0x0004006E, 0x00000006, 0x0000004B, 0x0000004A, 0x00050084,
    0x00000006, 0x0000004D, 0x0000004B, 0x0000003C, 0x00050082, 0x00000006,
    0x0000004E, 0x00000044, 0x0000004D, 0x00050084, 0x00000006, 0x00000053,
    0x00000040, 0x00000033, 0x0004007C, 0x00000016, 0x00000054, 0x00000053,
    0x00050084, 0x00000006, 0x00000057, 0x0000003C, 0x00000033, 0x0004007C,
    0x00000016, 0x00000058, 0x00000057, 0x000500B0, 0x0000002F, 0x00000059,
    0x00000054, 0x00000058, 0x000600A9, 0x00000016, 0x0000005A, 0x00000059,
    0x0000001C, 0x00000017, 0x000500AA, 0x0000002F, 0x0000005D, 0x0000004E,
    0x0000002E, 0x000600A9, 0x00000016, 0x0000005E, 0x0000005D, 0x0000001C,
    0x00000017, 0x000500AA, 0x0000002F, 0x00000061, 0x0000004E, 0x0000003C,
    0x000600A9, 0x00000016, 0x00000062, 0x00000061, 0x0000001C, 0x00000017,
    0x000500C5, 0x00000016, 0x00000063, 0x0000005E, 0x00000062, 0x0004007E,
    0x00000006, 0x00000066, 0x0000003C, 0x000500AA, 0x0000002F, 0x00000067,
    0x0000004E, 0x00000066, 0x000600A9, 0x00000016, 0x00000068, 0x00000067,
    0x0000001C, 0x00000017, 0x000500C5, 0x00000016, 0x00000069, 0x00000063,
    0x00000068, 0x00050041, 0x0000006C, 0x0000006D, 0x0000000D, 0x00000017,
    0x0004003D, 0x0000000A, 0x0000006E, 0x0000006D, 0x000500C7, 0x00000016,
    0x00000071, 0x0000005A, 0x00000069, 0x00040070, 0x0000000A, 0x00000072,
    0x00000071, 0x00050041, 0x0000006C, 0x00000073, 0x0000000D, 0x0000001C,
    0x0004003D, 0x0000000A, 0x00000074, 0x00000073, 0x00070050, 0x0000000B,
    0x00000076, 0x0000006E, 0x00000072, 0x00000074, 0x00000075, 0x0003003E,
    0x0000006B, 0x00000076, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for unsigned divisions by constants of an
/// integer of the colour that spans the word, checked in the program: by
/// 7 Hacker's Delight's round-down multiplier and its increment, by 14
/// the same after a shift, and by 3000000000 a comparison, as
/// nir_opt_idiv_const makes them (since 1.53).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     uvec2 v = uvec2(vcolor.xy * 255.0);
///     uint n = v.x * 16843009u + v.y * 2654435769u;
///     uint q7 = n / 7u;
///     uint q14 = n / 14u;
///     uint big = n / 3000000000u;
///     uint exact = uint(n - q7 * 7u < 7u) & uint(n - q14 * 14u < 14u)
///                & uint(n - big * 3000000000u < 3000000000u);
///     ocolor = vec4(vcolor.x, float(exact), vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag constant_division.frag -o constant_division.spv   # 290 words
/// spirv-val --target-env vulkan1.0 constant_division.spv                         # no output, and 0
/// ```
const shipped_constant_division = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000004E, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000044, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x00000044, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x0004002B, 0x00000006,
    0x00000016, 0x00000000, 0x0004002B, 0x00000006, 0x00000019, 0x01010101,
    0x0004002B, 0x00000006, 0x0000001B, 0x00000001, 0x0004002B, 0x00000006,
    0x0000001E, 0x9E3779B9, 0x0004002B, 0x00000006, 0x00000023, 0x00000007,
    0x0004002B, 0x00000006, 0x00000027, 0x0000000E, 0x0004002B, 0x00000006,
    0x0000002B, 0xB2D05E00, 0x00020014, 0x00000032, 0x00040020, 0x00000043,
    0x00000003, 0x0000000B, 0x0004003B, 0x00000043, 0x00000044, 0x00000003,
    0x00040020, 0x00000045, 0x00000001, 0x0000000A, 0x0004002B, 0x0000000A,
    0x0000004C, 0x3F800000, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000F,
    0x0000000D, 0x0007004F, 0x0000000E, 0x00000010, 0x0000000F, 0x0000000F,
    0x00000000, 0x00000001, 0x0005008E, 0x0000000E, 0x00000012, 0x00000010,
    0x00000011, 0x0004006D, 0x00000007, 0x00000013, 0x00000012, 0x00050051,
    0x00000006, 0x00000018, 0x00000013, 0x00000000, 0x00050084, 0x00000006,
    0x0000001A, 0x00000018, 0x00000019, 0x00050051, 0x00000006, 0x0000001D,
    0x00000013, 0x00000001, 0x00050084, 0x00000006, 0x0000001F, 0x0000001D,
    0x0000001E, 0x00050080, 0x00000006, 0x00000020, 0x0000001A, 0x0000001F,
    0x00050086, 0x00000006, 0x00000024, 0x00000020, 0x00000023, 0x00050086,
    0x00000006, 0x00000028, 0x00000020, 0x00000027, 0x00050086, 0x00000006,
    0x0000002C, 0x00000020, 0x0000002B, 0x00050084, 0x00000006, 0x00000030,
    0x00000024, 0x00000023, 0x00050082, 0x00000006, 0x00000031, 0x00000020,
    0x00000030, 0x000500B0, 0x00000032, 0x00000033, 0x00000031, 0x00000023,
    0x000600A9, 0x00000006, 0x00000034, 0x00000033, 0x0000001B, 0x00000016,
    0x00050084, 0x00000006, 0x00000037, 0x00000028, 0x00000027, 0x00050082,
    0x00000006, 0x00000038, 0x00000020, 0x00000037, 0x000500B0, 0x00000032,
    0x00000039, 0x00000038, 0x00000027, 0x000600A9, 0x00000006, 0x0000003A,
    0x00000039, 0x0000001B, 0x00000016, 0x000500C7, 0x00000006, 0x0000003B,
    0x00000034, 0x0000003A, 0x00050084, 0x00000006, 0x0000003E, 0x0000002C,
    0x0000002B, 0x00050082, 0x00000006, 0x0000003F, 0x00000020, 0x0000003E,
    0x000500B0, 0x00000032, 0x00000040, 0x0000003F, 0x0000002B, 0x000600A9,
    0x00000006, 0x00000041, 0x00000040, 0x0000001B, 0x00000016, 0x000500C7,
    0x00000006, 0x00000042, 0x0000003B, 0x00000041, 0x00050041, 0x00000045,
    0x00000046, 0x0000000D, 0x00000016, 0x0004003D, 0x0000000A, 0x00000047,
    0x00000046, 0x00040070, 0x0000000A, 0x00000049, 0x00000042, 0x00050041,
    0x00000045, 0x0000004A, 0x0000000D, 0x0000001B, 0x0004003D, 0x0000000A,
    0x0000004B, 0x0000004A, 0x00070050, 0x0000000B, 0x0000004D, 0x00000047,
    0x00000049, 0x0000004B, 0x0000004C, 0x0003003E, 0x00000044, 0x0000004D,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for unsigned remainders by constants of the
/// same integer, checked in the program: by 1000 nir_opt_idiv_const's
/// dividend less the quotient times it, by 16 nir_opt_algebraic's mask
/// and over 4 its shift (since 1.53).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     uvec2 v = uvec2(vcolor.xy * 255.0);
///     uint n = v.x * 16843009u + v.y * 2654435769u;
///     uint q1000 = n / 1000u;
///     uint m1000 = n % 1000u;
///     uint m16 = n % 16u;
///     uint q4 = n / 4u;
///     uint exact = uint(m1000 < 1000u) & uint(n - q1000 * 1000u == m1000)
///                & uint(m16 == (n & 15u)) & uint(q4 == n >> 2u);
///     ocolor = vec4(vcolor.x, float(exact), vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag constant_remainder.frag -o constant_remainder.spv   # 309 words
/// spirv-val --target-env vulkan1.0 constant_remainder.spv                          # no output, and 0
/// ```
const shipped_constant_remainder = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000056, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x0000004C, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x0000004C, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x0004002B, 0x00000006,
    0x00000016, 0x00000000, 0x0004002B, 0x00000006, 0x00000019, 0x01010101,
    0x0004002B, 0x00000006, 0x0000001B, 0x00000001, 0x0004002B, 0x00000006,
    0x0000001E, 0x9E3779B9, 0x0004002B, 0x00000006, 0x00000023, 0x000003E8,
    0x0004002B, 0x00000006, 0x0000002A, 0x00000010, 0x0004002B, 0x00000006,
    0x0000002E, 0x00000004, 0x00020014, 0x00000032, 0x0004002B, 0x00000006,
    0x0000003F, 0x0000000F, 0x0004002B, 0x00000006, 0x00000046, 0x00000002,
    0x00040020, 0x0000004B, 0x00000003, 0x0000000B, 0x0004003B, 0x0000004B,
    0x0000004C, 0x00000003, 0x00040020, 0x0000004D, 0x00000001, 0x0000000A,
    0x0004002B, 0x0000000A, 0x00000054, 0x3F800000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000F, 0x0000000D, 0x0007004F, 0x0000000E, 0x00000010,
    0x0000000F, 0x0000000F, 0x00000000, 0x00000001, 0x0005008E, 0x0000000E,
    0x00000012, 0x00000010, 0x00000011, 0x0004006D, 0x00000007, 0x00000013,
    0x00000012, 0x00050051, 0x00000006, 0x00000018, 0x00000013, 0x00000000,
    0x00050084, 0x00000006, 0x0000001A, 0x00000018, 0x00000019, 0x00050051,
    0x00000006, 0x0000001D, 0x00000013, 0x00000001, 0x00050084, 0x00000006,
    0x0000001F, 0x0000001D, 0x0000001E, 0x00050080, 0x00000006, 0x00000020,
    0x0000001A, 0x0000001F, 0x00050086, 0x00000006, 0x00000024, 0x00000020,
    0x00000023, 0x00050089, 0x00000006, 0x00000027, 0x00000020, 0x00000023,
    0x00050089, 0x00000006, 0x0000002B, 0x00000020, 0x0000002A, 0x00050086,
    0x00000006, 0x0000002F, 0x00000020, 0x0000002E, 0x000500B0, 0x00000032,
    0x00000033, 0x00000027, 0x00000023, 0x000600A9, 0x00000006, 0x00000034,
    0x00000033, 0x0000001B, 0x00000016, 0x00050084, 0x00000006, 0x00000037,
    0x00000024, 0x00000023, 0x00050082, 0x00000006, 0x00000038, 0x00000020,
    0x00000037, 0x000500AA, 0x00000032, 0x0000003A, 0x00000038, 0x00000027,
    0x000600A9, 0x00000006, 0x0000003B, 0x0000003A, 0x0000001B, 0x00000016,
    0x000500C7, 0x00000006, 0x0000003C, 0x00000034, 0x0000003B, 0x000500C7,
    0x00000006, 0x00000040, 0x00000020, 0x0000003F, 0x000500AA, 0x00000032,
    0x00000041, 0x0000002B, 0x00000040, 0x000600A9, 0x00000006, 0x00000042,
    0x00000041, 0x0000001B, 0x00000016, 0x000500C7, 0x00000006, 0x00000043,
    0x0000003C, 0x00000042, 0x000500C2, 0x00000006, 0x00000047, 0x00000020,
    0x00000046, 0x000500AA, 0x00000032, 0x00000048, 0x0000002F, 0x00000047,
    0x000600A9, 0x00000006, 0x00000049, 0x00000048, 0x0000001B, 0x00000016,
    0x000500C7, 0x00000006, 0x0000004A, 0x00000043, 0x00000049, 0x00050041,
    0x0000004D, 0x0000004E, 0x0000000D, 0x00000016, 0x0004003D, 0x0000000A,
    0x0000004F, 0x0000004E, 0x00040070, 0x0000000A, 0x00000051, 0x0000004A,
    0x00050041, 0x0000004D, 0x00000052, 0x0000000D, 0x0000001B, 0x0004003D,
    0x0000000A, 0x00000053, 0x00000052, 0x00070050, 0x0000000B, 0x00000055,
    0x0000004F, 0x00000051, 0x00000053, 0x00000054, 0x0003003E, 0x0000004C,
    0x00000055, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for signed divisions by constants of an
/// integer of the colour of both signs, checked in the program: by -7
/// the imul_high of Hacker's Delight's multiplier less the dividend, by
/// 7 plus it, and by 8 nir_opt_algebraic's rule of an isign, a shift and
/// an imul (since 1.53).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     ivec2 v = ivec2(vcolor.xy * 255.0);
///     int n = v.x * 16843009 - v.y * 1640531527;
///     uint negative = uint(n < 0);
///     int q7 = n / -7;
///     int r7 = n - q7 * -7;
///     int p7 = n / 7;
///     int s7 = n - p7 * 7;
///     int q8 = n / 8;
///     int r8 = n - q8 * 8;
///     uint exact = uint(abs(r7) < 7) & (uint(r7 == 0) | uint(uint(r7 < 0) == negative))
///                & uint(s7 == r7)
///                & uint(abs(r8) < 8) & (uint(r8 == 0) | uint(uint(r8 < 0) == negative));
///     ocolor = vec4(vcolor.x, float(exact), vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag constant_signed.frag -o constant_signed.spv   # 407 words
/// spirv-val --target-env vulkan1.0 constant_signed.spv                       # no output, and 0
/// ```
const shipped_constant_signed = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000074, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x0000006A, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x0000006A, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000001, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x00040015, 0x00000016,
    0x00000020, 0x00000000, 0x0004002B, 0x00000016, 0x00000017, 0x00000000,
    0x0004002B, 0x00000006, 0x0000001A, 0x01010101, 0x0004002B, 0x00000016,
    0x0000001C, 0x00000001, 0x0004002B, 0x00000006, 0x0000001F, 0x61C88647,
    0x0004002B, 0x00000006, 0x00000025, 0x00000000, 0x00020014, 0x00000026,
    0x0004002B, 0x00000006, 0x0000002B, 0xFFFFFFF9, 0x0004002B, 0x00000006,
    0x00000034, 0x00000007, 0x0004002B, 0x00000006, 0x0000003D, 0x00000008,
    0x00040020, 0x00000069, 0x00000003, 0x0000000B, 0x0004003B, 0x00000069,
    0x0000006A, 0x00000003, 0x00040020, 0x0000006B, 0x00000001, 0x0000000A,
    0x0004002B, 0x0000000A, 0x00000072, 0x3F800000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000F, 0x0000000D, 0x0007004F, 0x0000000E, 0x00000010,
    0x0000000F, 0x0000000F, 0x00000000, 0x00000001, 0x0005008E, 0x0000000E,
    0x00000012, 0x00000010, 0x00000011, 0x0004006E, 0x00000007, 0x00000013,
    0x00000012, 0x00050051, 0x00000006, 0x00000019, 0x00000013, 0x00000000,
    0x00050084, 0x00000006, 0x0000001B, 0x00000019, 0x0000001A, 0x00050051,
    0x00000006, 0x0000001E, 0x00000013, 0x00000001, 0x00050084, 0x00000006,
    0x00000020, 0x0000001E, 0x0000001F, 0x00050082, 0x00000006, 0x00000021,
    0x0000001B, 0x00000020, 0x000500B1, 0x00000026, 0x00000027, 0x00000021,
    0x00000025, 0x000600A9, 0x00000016, 0x00000028, 0x00000027, 0x0000001C,
    0x00000017, 0x00050087, 0x00000006, 0x0000002C, 0x00000021, 0x0000002B,
    0x00050084, 0x00000006, 0x00000030, 0x0000002C, 0x0000002B, 0x00050082,
    0x00000006, 0x00000031, 0x00000021, 0x00000030, 0x00050087, 0x00000006,
    0x00000035, 0x00000021, 0x00000034, 0x00050084, 0x00000006, 0x00000039,
    0x00000035, 0x00000034, 0x00050082, 0x00000006, 0x0000003A, 0x00000021,
    0x00000039, 0x00050087, 0x00000006, 0x0000003E, 0x00000021, 0x0000003D,
    0x00050084, 0x00000006, 0x00000042, 0x0000003E, 0x0000003D, 0x00050082,
    0x00000006, 0x00000043, 0x00000021, 0x00000042, 0x0006000C, 0x00000006,
    0x00000046, 0x00000001, 0x00000005, 0x00000031, 0x000500B1, 0x00000026,
    0x00000047, 0x00000046, 0x00000034, 0x000600A9, 0x00000016, 0x00000048,
    0x00000047, 0x0000001C, 0x00000017, 0x000500AA, 0x00000026, 0x0000004A,
    0x00000031, 0x00000025, 0x000600A9, 0x00000016, 0x0000004B, 0x0000004A,
    0x0000001C, 0x00000017, 0x000500B1, 0x00000026, 0x0000004D, 0x00000031,
    0x00000025, 0x000600A9, 0x00000016, 0x0000004E, 0x0000004D, 0x0000001C,
    0x00000017, 0x000500AA, 0x00000026, 0x00000050, 0x0000004E, 0x00000028,
    0x000600A9, 0x00000016, 0x00000051, 0x00000050, 0x0000001C, 0x00000017,
    0x000500C5, 0x00000016, 0x00000052, 0x0000004B, 0x00000051, 0x000500C7,
    0x00000016, 0x00000053, 0x00000048, 0x00000052, 0x000500AA, 0x00000026,
    0x00000056, 0x0000003A, 0x00000031, 0x000600A9, 0x00000016, 0x00000057,
    0x00000056, 0x0000001C, 0x00000017, 0x000500C7, 0x00000016, 0x00000058,
    0x00000053, 0x00000057, 0x0006000C, 0x00000006, 0x0000005A, 0x00000001,
    0x00000005, 0x00000043, 0x000500B1, 0x00000026, 0x0000005B, 0x0000005A,
    0x0000003D, 0x000600A9, 0x00000016, 0x0000005C, 0x0000005B, 0x0000001C,
    0x00000017, 0x000500C7, 0x00000016, 0x0000005D, 0x00000058, 0x0000005C,
    0x000500AA, 0x00000026, 0x0000005F, 0x00000043, 0x00000025, 0x000600A9,
    0x00000016, 0x00000060, 0x0000005F, 0x0000001C, 0x00000017, 0x000500B1,
    0x00000026, 0x00000062, 0x00000043, 0x00000025, 0x000600A9, 0x00000016,
    0x00000063, 0x00000062, 0x0000001C, 0x00000017, 0x000500AA, 0x00000026,
    0x00000065, 0x00000063, 0x00000028, 0x000600A9, 0x00000016, 0x00000066,
    0x00000065, 0x0000001C, 0x00000017, 0x000500C5, 0x00000016, 0x00000067,
    0x00000060, 0x00000066, 0x000500C7, 0x00000016, 0x00000068, 0x0000005D,
    0x00000067, 0x00050041, 0x0000006B, 0x0000006C, 0x0000000D, 0x00000017,
    0x0004003D, 0x0000000A, 0x0000006D, 0x0000006C, 0x00040070, 0x0000000A,
    0x0000006F, 0x00000068, 0x00050041, 0x0000006B, 0x00000070, 0x0000000D,
    0x0000001C, 0x0004003D, 0x0000000A, 0x00000071, 0x00000070, 0x00070050,
    0x0000000B, 0x00000073, 0x0000006D, 0x0000006F, 0x00000071, 0x00000072,
    0x0003003E, 0x0000006A, 0x00000073, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for signed moduli by constants of the same
/// integer, checked in the program: by 6 nir_opt_idiv_const's remainder
/// with the divisor added where the signs differ, and by -4
/// nir_opt_algebraic's bcsel of an ior (since 1.53).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     ivec2 v = ivec2(vcolor.xy * 255.0);
///     int n = v.x * 16843009 - v.y * 1640531527;
///     uint negative = uint(n < 0);
///     int q6 = n / 6;
///     int r6 = n - q6 * 6;
///     int m6 = n % 6;
///     int m4 = n % -4;
///     uint exact = uint(abs(r6) < 6) & (uint(r6 == 0) | uint(uint(r6 < 0) == negative))
///                & uint(m6 == r6 + 6 * int(r6 < 0))
///                & uint(m4 <= 0) & uint(m4 > -4) & uint(((n - m4) & 3) == 0);
///     ocolor = vec4(vcolor.x, float(exact), vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag constant_modulus.frag -o constant_modulus.spv   # 391 words
/// spirv-val --target-env vulkan1.0 constant_modulus.spv                        # no output, and 0
/// ```
const shipped_constant_modulus = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000006F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000065, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x00000065, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000001, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x00040015, 0x00000016,
    0x00000020, 0x00000000, 0x0004002B, 0x00000016, 0x00000017, 0x00000000,
    0x0004002B, 0x00000006, 0x0000001A, 0x01010101, 0x0004002B, 0x00000016,
    0x0000001C, 0x00000001, 0x0004002B, 0x00000006, 0x0000001F, 0x61C88647,
    0x0004002B, 0x00000006, 0x00000025, 0x00000000, 0x00020014, 0x00000026,
    0x0004002B, 0x00000006, 0x0000002B, 0x00000006, 0x0004002B, 0x00000006,
    0x00000037, 0xFFFFFFFC, 0x0004002B, 0x00000006, 0x0000005F, 0x00000003,
    0x00040020, 0x00000064, 0x00000003, 0x0000000B, 0x0004003B, 0x00000064,
    0x00000065, 0x00000003, 0x00040020, 0x00000066, 0x00000001, 0x0000000A,
    0x0004002B, 0x0000000A, 0x0000006D, 0x3F800000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000F, 0x0000000D, 0x0007004F, 0x0000000E, 0x00000010,
    0x0000000F, 0x0000000F, 0x00000000, 0x00000001, 0x0005008E, 0x0000000E,
    0x00000012, 0x00000010, 0x00000011, 0x0004006E, 0x00000007, 0x00000013,
    0x00000012, 0x00050051, 0x00000006, 0x00000019, 0x00000013, 0x00000000,
    0x00050084, 0x00000006, 0x0000001B, 0x00000019, 0x0000001A, 0x00050051,
    0x00000006, 0x0000001E, 0x00000013, 0x00000001, 0x00050084, 0x00000006,
    0x00000020, 0x0000001E, 0x0000001F, 0x00050082, 0x00000006, 0x00000021,
    0x0000001B, 0x00000020, 0x000500B1, 0x00000026, 0x00000027, 0x00000021,
    0x00000025, 0x000600A9, 0x00000016, 0x00000028, 0x00000027, 0x0000001C,
    0x00000017, 0x00050087, 0x00000006, 0x0000002C, 0x00000021, 0x0000002B,
    0x00050084, 0x00000006, 0x00000030, 0x0000002C, 0x0000002B, 0x00050082,
    0x00000006, 0x00000031, 0x00000021, 0x00000030, 0x0005008B, 0x00000006,
    0x00000034, 0x00000021, 0x0000002B, 0x0005008B, 0x00000006, 0x00000038,
    0x00000021, 0x00000037, 0x0006000C, 0x00000006, 0x0000003B, 0x00000001,
    0x00000005, 0x00000031, 0x000500B1, 0x00000026, 0x0000003C, 0x0000003B,
    0x0000002B, 0x000600A9, 0x00000016, 0x0000003D, 0x0000003C, 0x0000001C,
    0x00000017, 0x000500AA, 0x00000026, 0x0000003F, 0x00000031, 0x00000025,
    0x000600A9, 0x00000016, 0x00000040, 0x0000003F, 0x0000001C, 0x00000017,
    0x000500B1, 0x00000026, 0x00000042, 0x00000031, 0x00000025, 0x000600A9,
    0x00000016, 0x00000043, 0x00000042, 0x0000001C, 0x00000017, 0x000500AA,
    0x00000026, 0x00000045, 0x00000043, 0x00000028, 0x000600A9, 0x00000016,
    0x00000046, 0x00000045, 0x0000001C, 0x00000017, 0x000500C5, 0x00000016,
    0x00000047, 0x00000040, 0x00000046, 0x000500C7, 0x00000016, 0x00000048,
    0x0000003D, 0x00000047, 0x000600A9, 0x00000006, 0x0000004F, 0x00000042,
    0x0000002B, 0x00000025, 0x00050080, 0x00000006, 0x00000050, 0x00000031,
    0x0000004F, 0x000500AA, 0x00000026, 0x00000051, 0x00000034, 0x00000050,
    0x000600A9, 0x00000016, 0x00000052, 0x00000051, 0x0000001C, 0x00000017,
    0x000500C7, 0x00000016, 0x00000053, 0x00000048, 0x00000052, 0x000500B3,
    0x00000026, 0x00000055, 0x00000038, 0x00000025, 0x000600A9, 0x00000016,
    0x00000056, 0x00000055, 0x0000001C, 0x00000017, 0x000500C7, 0x00000016,
    0x00000057, 0x00000053, 0x00000056, 0x000500AD, 0x00000026, 0x00000059,
    0x00000038, 0x00000037, 0x000600A9, 0x00000016, 0x0000005A, 0x00000059,
    0x0000001C, 0x00000017, 0x000500C7, 0x00000016, 0x0000005B, 0x00000057,
    0x0000005A, 0x00050082, 0x00000006, 0x0000005E, 0x00000021, 0x00000038,
    0x000500C7, 0x00000006, 0x00000060, 0x0000005E, 0x0000005F, 0x000500AA,
    0x00000026, 0x00000061, 0x00000060, 0x00000025, 0x000600A9, 0x00000016,
    0x00000062, 0x00000061, 0x0000001C, 0x00000017, 0x000500C7, 0x00000016,
    0x00000063, 0x0000005B, 0x00000062, 0x00050041, 0x00000066, 0x00000067,
    0x0000000D, 0x00000017, 0x0004003D, 0x0000000A, 0x00000068, 0x00000067,
    0x00040070, 0x0000000A, 0x0000006A, 0x00000063, 0x00050041, 0x00000066,
    0x0000006B, 0x0000000D, 0x0000001C, 0x0004003D, 0x0000000A, 0x0000006C,
    0x0000006B, 0x00070050, 0x0000000B, 0x0000006E, 0x00000068, 0x0000006A,
    0x0000006C, 0x0000006D, 0x0003003E, 0x00000065, 0x0000006E, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O, for the five unsigned divisions and
/// remainders by constants that `shipped_constant_division` and
/// `shipped_constant_remainder` have apart, checked in the program: more
/// steps than the tables of 128 held (since 1.54).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     uvec2 v = uvec2(vcolor.xy * 255.0);
///     uint n = v.x * 16843009u + v.y * 2654435769u;
///     uint q7 = n / 7u;
///     uint q14 = n / 14u;
///     uint q1000 = n / 1000u;
///     uint m1000 = n % 1000u;
///     uint big = n / 3000000000u;
///     uint exact = uint(n - q7 * 7u < 7u) & uint(n - q14 * 14u < 14u)
///                & uint(m1000 < 1000u) & uint(n - q1000 * 1000u == m1000)
///                & uint(n - big * 3000000000u < 3000000000u);
///     ocolor = vec4(vcolor.x, float(exact), vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag udiv_many.frag -o udiv_many.spv   # 346 words
/// spirv-val --target-env vulkan1.0 udiv_many.spv                  # no output, and 0
/// ```
const shipped_many_divisions = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000061, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000057, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x00000057, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x0004002B, 0x00000006,
    0x00000016, 0x00000000, 0x0004002B, 0x00000006, 0x00000019, 0x01010101,
    0x0004002B, 0x00000006, 0x0000001B, 0x00000001, 0x0004002B, 0x00000006,
    0x0000001E, 0x9E3779B9, 0x0004002B, 0x00000006, 0x00000023, 0x00000007,
    0x0004002B, 0x00000006, 0x00000027, 0x0000000E, 0x0004002B, 0x00000006,
    0x0000002B, 0x000003E8, 0x0004002B, 0x00000006, 0x00000032, 0xB2D05E00,
    0x00020014, 0x00000039, 0x00040020, 0x00000056, 0x00000003, 0x0000000B,
    0x0004003B, 0x00000056, 0x00000057, 0x00000003, 0x00040020, 0x00000058,
    0x00000001, 0x0000000A, 0x0004002B, 0x0000000A, 0x0000005F, 0x3F800000,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000B, 0x0000000F, 0x0000000D, 0x0007004F,
    0x0000000E, 0x00000010, 0x0000000F, 0x0000000F, 0x00000000, 0x00000001,
    0x0005008E, 0x0000000E, 0x00000012, 0x00000010, 0x00000011, 0x0004006D,
    0x00000007, 0x00000013, 0x00000012, 0x00050051, 0x00000006, 0x00000018,
    0x00000013, 0x00000000, 0x00050084, 0x00000006, 0x0000001A, 0x00000018,
    0x00000019, 0x00050051, 0x00000006, 0x0000001D, 0x00000013, 0x00000001,
    0x00050084, 0x00000006, 0x0000001F, 0x0000001D, 0x0000001E, 0x00050080,
    0x00000006, 0x00000020, 0x0000001A, 0x0000001F, 0x00050086, 0x00000006,
    0x00000024, 0x00000020, 0x00000023, 0x00050086, 0x00000006, 0x00000028,
    0x00000020, 0x00000027, 0x00050086, 0x00000006, 0x0000002C, 0x00000020,
    0x0000002B, 0x00050089, 0x00000006, 0x0000002F, 0x00000020, 0x0000002B,
    0x00050086, 0x00000006, 0x00000033, 0x00000020, 0x00000032, 0x00050084,
    0x00000006, 0x00000037, 0x00000024, 0x00000023, 0x00050082, 0x00000006,
    0x00000038, 0x00000020, 0x00000037, 0x000500B0, 0x00000039, 0x0000003A,
    0x00000038, 0x00000023, 0x000600A9, 0x00000006, 0x0000003B, 0x0000003A,
    0x0000001B, 0x00000016, 0x00050084, 0x00000006, 0x0000003E, 0x00000028,
    0x00000027, 0x00050082, 0x00000006, 0x0000003F, 0x00000020, 0x0000003E,
    0x000500B0, 0x00000039, 0x00000040, 0x0000003F, 0x00000027, 0x000600A9,
    0x00000006, 0x00000041, 0x00000040, 0x0000001B, 0x00000016, 0x000500C7,
    0x00000006, 0x00000042, 0x0000003B, 0x00000041, 0x000500B0, 0x00000039,
    0x00000044, 0x0000002F, 0x0000002B, 0x000600A9, 0x00000006, 0x00000045,
    0x00000044, 0x0000001B, 0x00000016, 0x000500C7, 0x00000006, 0x00000046,
    0x00000042, 0x00000045, 0x00050084, 0x00000006, 0x00000049, 0x0000002C,
    0x0000002B, 0x00050082, 0x00000006, 0x0000004A, 0x00000020, 0x00000049,
    0x000500AA, 0x00000039, 0x0000004C, 0x0000004A, 0x0000002F, 0x000600A9,
    0x00000006, 0x0000004D, 0x0000004C, 0x0000001B, 0x00000016, 0x000500C7,
    0x00000006, 0x0000004E, 0x00000046, 0x0000004D, 0x00050084, 0x00000006,
    0x00000051, 0x00000033, 0x00000032, 0x00050082, 0x00000006, 0x00000052,
    0x00000020, 0x00000051, 0x000500B0, 0x00000039, 0x00000053, 0x00000052,
    0x00000032, 0x000600A9, 0x00000006, 0x00000054, 0x00000053, 0x0000001B,
    0x00000016, 0x000500C7, 0x00000006, 0x00000055, 0x0000004E, 0x00000054,
    0x00050041, 0x00000058, 0x00000059, 0x0000000D, 0x00000016, 0x0004003D,
    0x0000000A, 0x0000005A, 0x00000059, 0x00040070, 0x0000000A, 0x0000005C,
    0x00000055, 0x00050041, 0x00000058, 0x0000005D, 0x0000000D, 0x0000001B,
    0x0004003D, 0x0000000A, 0x0000005E, 0x0000005D, 0x00070050, 0x0000000B,
    0x00000060, 0x0000005A, 0x0000005C, 0x0000005E, 0x0000005F, 0x0003003E,
    0x00000057, 0x00000060, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, for the five signed divisions and moduli
/// by constants of `shipped_constant_signed` and `shipped_constant_modulus`
/// together, by -5 where they divide by -7 and 7, checked in the program:
/// more steps than the tables of 128 held (since 1.54).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     ivec2 v = ivec2(vcolor.xy * 255.0);
///     int n = v.x * 16843009 - v.y * 1640531527;
///     uint negative = uint(n < 0);
///     int q5 = n / -5;
///     int r5 = n - q5 * -5;
///     int q8 = n / 8;
///     int r8 = n - q8 * 8;
///     int q6 = n / 6;
///     int r6 = n - q6 * 6;
///     int m6 = n % 6;
///     int m4 = n % -4;
///     uint exact = uint(abs(r5) < 5) & (uint(r5 == 0) | uint(uint(r5 < 0) == negative))
///                & uint(abs(r8) < 8) & (uint(r8 == 0) | uint(uint(r8 < 0) == negative))
///                & uint(abs(r6) < 6) & (uint(r6 == 0) | uint(uint(r6 < 0) == negative))
///                & uint(m6 == r6 + 6 * int(r6 < 0))
///                & uint(m4 <= 0) & uint(m4 > -4) & uint(((n - m4) & 3) == 0);
///     ocolor = vec4(vcolor.x, float(exact), vcolor.y, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag idiv_many.frag -o idiv_many.spv   # 563 words
/// spirv-val --target-env vulkan1.0 idiv_many.spv                  # no output, and 0
/// ```
const shipped_many_moduli = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x000000A2, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000098, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x00000098, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000001, 0x00040017, 0x00000007, 0x00000006, 0x00000002, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000002,
    0x0004002B, 0x0000000A, 0x00000011, 0x437F0000, 0x00040015, 0x00000016,
    0x00000020, 0x00000000, 0x0004002B, 0x00000016, 0x00000017, 0x00000000,
    0x0004002B, 0x00000006, 0x0000001A, 0x01010101, 0x0004002B, 0x00000016,
    0x0000001C, 0x00000001, 0x0004002B, 0x00000006, 0x0000001F, 0x61C88647,
    0x0004002B, 0x00000006, 0x00000025, 0x00000000, 0x00020014, 0x00000026,
    0x0004002B, 0x00000006, 0x0000002B, 0xFFFFFFFB, 0x0004002B, 0x00000006,
    0x00000034, 0x00000008, 0x0004002B, 0x00000006, 0x0000003D, 0x00000006,
    0x0004002B, 0x00000006, 0x00000049, 0xFFFFFFFC, 0x0004002B, 0x00000006,
    0x0000004E, 0x00000005, 0x0004002B, 0x00000006, 0x00000092, 0x00000003,
    0x00040020, 0x00000097, 0x00000003, 0x0000000B, 0x0004003B, 0x00000097,
    0x00000098, 0x00000003, 0x00040020, 0x00000099, 0x00000001, 0x0000000A,
    0x0004002B, 0x0000000A, 0x000000A0, 0x3F800000, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x0000000B, 0x0000000F, 0x0000000D, 0x0007004F, 0x0000000E, 0x00000010,
    0x0000000F, 0x0000000F, 0x00000000, 0x00000001, 0x0005008E, 0x0000000E,
    0x00000012, 0x00000010, 0x00000011, 0x0004006E, 0x00000007, 0x00000013,
    0x00000012, 0x00050051, 0x00000006, 0x00000019, 0x00000013, 0x00000000,
    0x00050084, 0x00000006, 0x0000001B, 0x00000019, 0x0000001A, 0x00050051,
    0x00000006, 0x0000001E, 0x00000013, 0x00000001, 0x00050084, 0x00000006,
    0x00000020, 0x0000001E, 0x0000001F, 0x00050082, 0x00000006, 0x00000021,
    0x0000001B, 0x00000020, 0x000500B1, 0x00000026, 0x00000027, 0x00000021,
    0x00000025, 0x000600A9, 0x00000016, 0x00000028, 0x00000027, 0x0000001C,
    0x00000017, 0x00050087, 0x00000006, 0x0000002C, 0x00000021, 0x0000002B,
    0x00050084, 0x00000006, 0x00000030, 0x0000002C, 0x0000002B, 0x00050082,
    0x00000006, 0x00000031, 0x00000021, 0x00000030, 0x00050087, 0x00000006,
    0x00000035, 0x00000021, 0x00000034, 0x00050084, 0x00000006, 0x00000039,
    0x00000035, 0x00000034, 0x00050082, 0x00000006, 0x0000003A, 0x00000021,
    0x00000039, 0x00050087, 0x00000006, 0x0000003E, 0x00000021, 0x0000003D,
    0x00050084, 0x00000006, 0x00000042, 0x0000003E, 0x0000003D, 0x00050082,
    0x00000006, 0x00000043, 0x00000021, 0x00000042, 0x0005008B, 0x00000006,
    0x00000046, 0x00000021, 0x0000003D, 0x0005008B, 0x00000006, 0x0000004A,
    0x00000021, 0x00000049, 0x0006000C, 0x00000006, 0x0000004D, 0x00000001,
    0x00000005, 0x00000031, 0x000500B1, 0x00000026, 0x0000004F, 0x0000004D,
    0x0000004E, 0x000600A9, 0x00000016, 0x00000050, 0x0000004F, 0x0000001C,
    0x00000017, 0x000500AA, 0x00000026, 0x00000052, 0x00000031, 0x00000025,
    0x000600A9, 0x00000016, 0x00000053, 0x00000052, 0x0000001C, 0x00000017,
    0x000500B1, 0x00000026, 0x00000055, 0x00000031, 0x00000025, 0x000600A9,
    0x00000016, 0x00000056, 0x00000055, 0x0000001C, 0x00000017, 0x000500AA,
    0x00000026, 0x00000058, 0x00000056, 0x00000028, 0x000600A9, 0x00000016,
    0x00000059, 0x00000058, 0x0000001C, 0x00000017, 0x000500C5, 0x00000016,
    0x0000005A, 0x00000053, 0x00000059, 0x000500C7, 0x00000016, 0x0000005B,
    0x00000050, 0x0000005A, 0x0006000C, 0x00000006, 0x0000005D, 0x00000001,
    0x00000005, 0x0000003A, 0x000500B1, 0x00000026, 0x0000005E, 0x0000005D,
    0x00000034, 0x000600A9, 0x00000016, 0x0000005F, 0x0000005E, 0x0000001C,
    0x00000017, 0x000500C7, 0x00000016, 0x00000060, 0x0000005B, 0x0000005F,
    0x000500AA, 0x00000026, 0x00000062, 0x0000003A, 0x00000025, 0x000600A9,
    0x00000016, 0x00000063, 0x00000062, 0x0000001C, 0x00000017, 0x000500B1,
    0x00000026, 0x00000065, 0x0000003A, 0x00000025, 0x000600A9, 0x00000016,
    0x00000066, 0x00000065, 0x0000001C, 0x00000017, 0x000500AA, 0x00000026,
    0x00000068, 0x00000066, 0x00000028, 0x000600A9, 0x00000016, 0x00000069,
    0x00000068, 0x0000001C, 0x00000017, 0x000500C5, 0x00000016, 0x0000006A,
    0x00000063, 0x00000069, 0x000500C7, 0x00000016, 0x0000006B, 0x00000060,
    0x0000006A, 0x0006000C, 0x00000006, 0x0000006D, 0x00000001, 0x00000005,
    0x00000043, 0x000500B1, 0x00000026, 0x0000006E, 0x0000006D, 0x0000003D,
    0x000600A9, 0x00000016, 0x0000006F, 0x0000006E, 0x0000001C, 0x00000017,
    0x000500C7, 0x00000016, 0x00000070, 0x0000006B, 0x0000006F, 0x000500AA,
    0x00000026, 0x00000072, 0x00000043, 0x00000025, 0x000600A9, 0x00000016,
    0x00000073, 0x00000072, 0x0000001C, 0x00000017, 0x000500B1, 0x00000026,
    0x00000075, 0x00000043, 0x00000025, 0x000600A9, 0x00000016, 0x00000076,
    0x00000075, 0x0000001C, 0x00000017, 0x000500AA, 0x00000026, 0x00000078,
    0x00000076, 0x00000028, 0x000600A9, 0x00000016, 0x00000079, 0x00000078,
    0x0000001C, 0x00000017, 0x000500C5, 0x00000016, 0x0000007A, 0x00000073,
    0x00000079, 0x000500C7, 0x00000016, 0x0000007B, 0x00000070, 0x0000007A,
    0x000600A9, 0x00000006, 0x00000082, 0x00000075, 0x0000003D, 0x00000025,
    0x00050080, 0x00000006, 0x00000083, 0x00000043, 0x00000082, 0x000500AA,
    0x00000026, 0x00000084, 0x00000046, 0x00000083, 0x000600A9, 0x00000016,
    0x00000085, 0x00000084, 0x0000001C, 0x00000017, 0x000500C7, 0x00000016,
    0x00000086, 0x0000007B, 0x00000085, 0x000500B3, 0x00000026, 0x00000088,
    0x0000004A, 0x00000025, 0x000600A9, 0x00000016, 0x00000089, 0x00000088,
    0x0000001C, 0x00000017, 0x000500C7, 0x00000016, 0x0000008A, 0x00000086,
    0x00000089, 0x000500AD, 0x00000026, 0x0000008C, 0x0000004A, 0x00000049,
    0x000600A9, 0x00000016, 0x0000008D, 0x0000008C, 0x0000001C, 0x00000017,
    0x000500C7, 0x00000016, 0x0000008E, 0x0000008A, 0x0000008D, 0x00050082,
    0x00000006, 0x00000091, 0x00000021, 0x0000004A, 0x000500C7, 0x00000006,
    0x00000093, 0x00000091, 0x00000092, 0x000500AA, 0x00000026, 0x00000094,
    0x00000093, 0x00000025, 0x000600A9, 0x00000016, 0x00000095, 0x00000094,
    0x0000001C, 0x00000017, 0x000500C7, 0x00000016, 0x00000096, 0x0000008E,
    0x00000095, 0x00050041, 0x00000099, 0x0000009A, 0x0000000D, 0x00000017,
    0x0004003D, 0x0000000A, 0x0000009B, 0x0000009A, 0x00040070, 0x0000000A,
    0x0000009D, 0x00000096, 0x00050041, 0x00000099, 0x0000009E, 0x0000000D,
    0x0000001C, 0x0004003D, 0x0000000A, 0x0000009F, 0x0000009E, 0x00070050,
    0x0000000B, 0x000000A1, 0x0000009B, 0x0000009D, 0x0000009F, 0x000000A0,
    0x0003003E, 0x00000098, 0x000000A1, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of `vertex_as_it_is` with the colour handed
/// on flat, the V3D's host tests' glslc_vertex_flat: the V3D compiles it to
/// `vertex_as_it_is`'s words, the varying's interpolation the fragment
/// program's to say (since 1.55).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) flat out vec4 vcolor;
/// void main() {
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
///     vcolor = c;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert vertex_flat.vert -o vertex_flat.spv   # 242 words
/// spirv-val --target-env vulkan1.0 vertex_flat.spv   # no output, and 0
/// ```
const shipped_flat_vertex = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002B, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x00000016,
    0x00000028, 0x00000029, 0x00030047, 0x0000000B, 0x00000002, 0x00050048,
    0x0000000B, 0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x0000000B,
    0x00000001, 0x0000000B, 0x00000001, 0x00050048, 0x0000000B, 0x00000002,
    0x0000000B, 0x00000003, 0x00050048, 0x0000000B, 0x00000003, 0x0000000B,
    0x00000004, 0x00040047, 0x00000011, 0x0000001E, 0x00000000, 0x00040047,
    0x00000016, 0x0000001E, 0x00000003, 0x00030047, 0x00000028, 0x0000000E,
    0x00040047, 0x00000028, 0x0000001E, 0x00000000, 0x00040047, 0x00000029,
    0x0000001E, 0x00000001, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007,
    0x00000006, 0x00000004, 0x00040015, 0x00000008, 0x00000020, 0x00000000,
    0x0004002B, 0x00000008, 0x00000009, 0x00000001, 0x0004001C, 0x0000000A,
    0x00000006, 0x00000009, 0x0006001E, 0x0000000B, 0x00000007, 0x00000006,
    0x0000000A, 0x0000000A, 0x00040020, 0x0000000C, 0x00000003, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000003, 0x00040015, 0x0000000E,
    0x00000020, 0x00000001, 0x0004002B, 0x0000000E, 0x0000000F, 0x00000000,
    0x00040020, 0x00000010, 0x00000001, 0x00000007, 0x0004003B, 0x00000010,
    0x00000011, 0x00000001, 0x00040017, 0x00000012, 0x00000006, 0x00000002,
    0x00040020, 0x00000015, 0x00000001, 0x00000012, 0x0004003B, 0x00000015,
    0x00000016, 0x00000001, 0x0004002B, 0x00000008, 0x00000018, 0x00000003,
    0x00040020, 0x00000019, 0x00000001, 0x00000006, 0x0004002B, 0x00000008,
    0x0000001E, 0x00000002, 0x00040020, 0x00000026, 0x00000003, 0x00000007,
    0x0004003B, 0x00000026, 0x00000028, 0x00000003, 0x0004003B, 0x00000010,
    0x00000029, 0x00000001, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007, 0x00000013,
    0x00000011, 0x0007004F, 0x00000012, 0x00000014, 0x00000013, 0x00000013,
    0x00000000, 0x00000001, 0x0004003D, 0x00000012, 0x00000017, 0x00000016,
    0x00050041, 0x00000019, 0x0000001A, 0x00000011, 0x00000018, 0x0004003D,
    0x00000006, 0x0000001B, 0x0000001A, 0x0005008E, 0x00000012, 0x0000001C,
    0x00000017, 0x0000001B, 0x00050081, 0x00000012, 0x0000001D, 0x00000014,
    0x0000001C, 0x00050041, 0x00000019, 0x0000001F, 0x00000011, 0x0000001E,
    0x0004003D, 0x00000006, 0x00000020, 0x0000001F, 0x00050051, 0x00000006,
    0x00000023, 0x0000001D, 0x00000000, 0x00050051, 0x00000006, 0x00000024,
    0x0000001D, 0x00000001, 0x00070050, 0x00000007, 0x00000025, 0x00000023,
    0x00000024, 0x00000020, 0x0000001B, 0x00050041, 0x00000026, 0x00000027,
    0x0000000D, 0x0000000F, 0x0003003E, 0x00000027, 0x00000025, 0x0004003D,
    0x00000007, 0x0000002A, 0x00000029, 0x0003003E, 0x00000028, 0x0000002A,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of the colour read flat, the V3D's host
/// tests' glslc_flat_color: the C coefficients of the triangle's first
/// vertex, its FLAT_SHADE_FLAGS each float's (since 1.55).
///
/// ```glsl
/// #version 450
/// layout(location = 0) flat in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     ocolor = vcolor;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag flat_color.frag -o flat_color.spv   # 81 words
/// spirv-val --target-env vulkan1.0 flat_color.spv   # no output, and 0
/// ```
const shipped_flat_colour = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000000D, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000000B, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00030047, 0x0000000B, 0x0000000E, 0x00040047, 0x0000000B, 0x0000001E,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B,
    0x00000008, 0x00000009, 0x00000003, 0x00040020, 0x0000000A, 0x00000001,
    0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x00000007, 0x0000000C, 0x0000000B, 0x0003003E, 0x00000009,
    0x0000000C, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of the colour handed on as four integers of
/// 0 to 255, the V3D's host tests' glslc_vertex_flat_integer (since
/// 1.55).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) flat out uvec4 v;
/// void main() {
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
///     v = uvec4(c * 255.0 + 0.5);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert vertex_flat_integer.vert -o vertex_flat_integer.spv   # 279 words
/// spirv-val --target-env vulkan1.0 vertex_flat_integer.spv   # no output, and 0
/// ```
const shipped_flat_integer_vertex = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000034, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x00000016,
    0x0000002A, 0x0000002B, 0x00030047, 0x0000000B, 0x00000002, 0x00050048,
    0x0000000B, 0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x0000000B,
    0x00000001, 0x0000000B, 0x00000001, 0x00050048, 0x0000000B, 0x00000002,
    0x0000000B, 0x00000003, 0x00050048, 0x0000000B, 0x00000003, 0x0000000B,
    0x00000004, 0x00040047, 0x00000011, 0x0000001E, 0x00000000, 0x00040047,
    0x00000016, 0x0000001E, 0x00000003, 0x00030047, 0x0000002A, 0x0000000E,
    0x00040047, 0x0000002A, 0x0000001E, 0x00000000, 0x00040047, 0x0000002B,
    0x0000001E, 0x00000001, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007,
    0x00000006, 0x00000004, 0x00040015, 0x00000008, 0x00000020, 0x00000000,
    0x0004002B, 0x00000008, 0x00000009, 0x00000001, 0x0004001C, 0x0000000A,
    0x00000006, 0x00000009, 0x0006001E, 0x0000000B, 0x00000007, 0x00000006,
    0x0000000A, 0x0000000A, 0x00040020, 0x0000000C, 0x00000003, 0x0000000B,
    0x0004003B, 0x0000000C, 0x0000000D, 0x00000003, 0x00040015, 0x0000000E,
    0x00000020, 0x00000001, 0x0004002B, 0x0000000E, 0x0000000F, 0x00000000,
    0x00040020, 0x00000010, 0x00000001, 0x00000007, 0x0004003B, 0x00000010,
    0x00000011, 0x00000001, 0x00040017, 0x00000012, 0x00000006, 0x00000002,
    0x00040020, 0x00000015, 0x00000001, 0x00000012, 0x0004003B, 0x00000015,
    0x00000016, 0x00000001, 0x0004002B, 0x00000008, 0x00000018, 0x00000003,
    0x00040020, 0x00000019, 0x00000001, 0x00000006, 0x0004002B, 0x00000008,
    0x0000001E, 0x00000002, 0x00040020, 0x00000026, 0x00000003, 0x00000007,
    0x00040017, 0x00000028, 0x00000008, 0x00000004, 0x00040020, 0x00000029,
    0x00000003, 0x00000028, 0x0004003B, 0x00000029, 0x0000002A, 0x00000003,
    0x0004003B, 0x00000010, 0x0000002B, 0x00000001, 0x0004002B, 0x00000006,
    0x0000002D, 0x437F0000, 0x0004002B, 0x00000006, 0x0000002F, 0x3F000000,
    0x0007002C, 0x00000007, 0x00000033, 0x0000002F, 0x0000002F, 0x0000002F,
    0x0000002F, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x00000007, 0x00000013, 0x00000011,
    0x0007004F, 0x00000012, 0x00000014, 0x00000013, 0x00000013, 0x00000000,
    0x00000001, 0x0004003D, 0x00000012, 0x00000017, 0x00000016, 0x00050041,
    0x00000019, 0x0000001A, 0x00000011, 0x00000018, 0x0004003D, 0x00000006,
    0x0000001B, 0x0000001A, 0x0005008E, 0x00000012, 0x0000001C, 0x00000017,
    0x0000001B, 0x00050081, 0x00000012, 0x0000001D, 0x00000014, 0x0000001C,
    0x00050041, 0x00000019, 0x0000001F, 0x00000011, 0x0000001E, 0x0004003D,
    0x00000006, 0x00000020, 0x0000001F, 0x00050051, 0x00000006, 0x00000023,
    0x0000001D, 0x00000000, 0x00050051, 0x00000006, 0x00000024, 0x0000001D,
    0x00000001, 0x00070050, 0x00000007, 0x00000025, 0x00000023, 0x00000024,
    0x00000020, 0x0000001B, 0x00050041, 0x00000026, 0x00000027, 0x0000000D,
    0x0000000F, 0x0003003E, 0x00000027, 0x00000025, 0x0004003D, 0x00000007,
    0x0000002C, 0x0000002B, 0x0005008E, 0x00000007, 0x0000002E, 0x0000002C,
    0x0000002D, 0x00050081, 0x00000007, 0x00000031, 0x0000002E, 0x00000033,
    0x0004006D, 0x00000028, 0x00000032, 0x00000031, 0x0003003E, 0x0000002A,
    0x00000032, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of four integers read flat and made floats
/// over 255, the V3D's host tests' glslc_flat_integer: an integer varying,
/// whose bits are its C coefficients (since 1.55).
///
/// ```glsl
/// #version 450
/// layout(location = 0) flat in uvec4 v;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     ocolor = vec4(v) / 255.0;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag flat_integer.frag -o flat_integer.spv   # 109 words
/// spirv-val --target-env vulkan1.0 flat_integer.spv   # no output, and 0
/// ```
const shipped_flat_integer = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000016, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000000D, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00030047, 0x0000000D, 0x0000000E, 0x00040047, 0x0000000D, 0x0000001E,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B,
    0x00000008, 0x00000009, 0x00000003, 0x00040015, 0x0000000A, 0x00000020,
    0x00000000, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004, 0x00040020,
    0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D,
    0x00000001, 0x0004002B, 0x00000006, 0x00000014, 0x3B808081, 0x0007002C,
    0x00000007, 0x00000015, 0x00000014, 0x00000014, 0x00000014, 0x00000014,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D, 0x00040070,
    0x00000007, 0x0000000F, 0x0000000E, 0x00050085, 0x00000007, 0x00000012,
    0x0000000F, 0x00000015, 0x0003003E, 0x00000009, 0x00000012, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_bit_finds: what
/// `bitFindsOf` on the cores: FindILsb, FindSMsb and FindUMsb (since
/// 1.61).
///
/// ```glsl
/// #version 450
/// // facet 1.197: GLSL.std.450's FindILsb, FindSMsb and FindUMsb, of words
/// // of two bits the colour sets at 31 places, and of them signed and
/// // turned where the colour says, as v3d lowers them to uclz.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     uvec4 at = uvec4(color * 31.0);
///     uvec4 u = ((uvec4(1u) << at) | (uvec4(1u) << at.yzwx)) * min(at.wxyz, uvec4(1u));
///     ivec4 s = ivec4(u) ^ -ivec4(at.zwxy & uvec4(1u));
///     ivec4 a = findLSB(u);
///     ivec4 b = findMSB(u);
///     ivec4 c = findMSB(s);
///     ivec4 d = findLSB(s);
///     outColor = vec4(a.x + c.y + 2, b.y + d.z + 2, c.w + a.z + 2, d.x + b.w + 2) * 0.015625;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag bit_finds.frag -o bit_finds.spv   # 334 words
/// spirv-val --target-env vulkan1.0 bit_finds.spv   # no output, and 0
/// ```
const shipped_bit_finds = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000005D, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000038, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x00000038, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x0004002B, 0x0000000A, 0x0000000F, 0x41F80000,
    0x0004002B, 0x00000006, 0x00000013, 0x00000001, 0x0007002C, 0x00000007,
    0x00000014, 0x00000013, 0x00000013, 0x00000013, 0x00000013, 0x00040015,
    0x0000001F, 0x00000020, 0x00000001, 0x00040017, 0x00000020, 0x0000001F,
    0x00000004, 0x00040020, 0x00000037, 0x00000003, 0x0000000B, 0x0004003B,
    0x00000037, 0x00000038, 0x00000003, 0x0004002B, 0x0000001F, 0x00000040,
    0x00000002, 0x0004002B, 0x0000000A, 0x0000005B, 0x3C800000, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x0000000B, 0x0000000E, 0x0000000D, 0x0005008E, 0x0000000B,
    0x00000010, 0x0000000E, 0x0000000F, 0x0004006D, 0x00000007, 0x00000011,
    0x00000010, 0x000500C4, 0x00000007, 0x00000016, 0x00000014, 0x00000011,
    0x0009004F, 0x00000007, 0x00000018, 0x00000011, 0x00000011, 0x00000001,
    0x00000002, 0x00000003, 0x00000000, 0x000500C4, 0x00000007, 0x00000019,
    0x00000014, 0x00000018, 0x000500C5, 0x00000007, 0x0000001A, 0x00000016,
    0x00000019, 0x0009004F, 0x00000007, 0x0000001C, 0x00000011, 0x00000011,
    0x00000003, 0x00000000, 0x00000001, 0x00000002, 0x0007000C, 0x00000007,
    0x0000001D, 0x00000001, 0x00000026, 0x0000001C, 0x00000014, 0x00050084,
    0x00000007, 0x0000001E, 0x0000001A, 0x0000001D, 0x0004007C, 0x00000020,
    0x00000024, 0x0000001E, 0x0009004F, 0x00000007, 0x00000026, 0x00000011,
    0x00000011, 0x00000002, 0x00000003, 0x00000000, 0x00000001, 0x000500C7,
    0x00000007, 0x00000027, 0x00000026, 0x00000014, 0x0004007C, 0x00000020,
    0x00000028, 0x00000027, 0x0004007E, 0x00000020, 0x00000029, 0x00000028,
    0x000500C6, 0x00000020, 0x0000002A, 0x00000024, 0x00000029, 0x0006000C,
    0x00000020, 0x0000002D, 0x00000001, 0x00000049, 0x0000001E, 0x0006000C,
    0x00000020, 0x00000030, 0x00000001, 0x0000004B, 0x0000001E, 0x0006000C,
    0x00000020, 0x00000033, 0x00000001, 0x0000004A, 0x0000002A, 0x0006000C,
    0x00000020, 0x00000036, 0x00000001, 0x00000049, 0x0000002A, 0x00050051,
    0x0000001F, 0x0000003C, 0x0000002D, 0x00000000, 0x00050051, 0x0000001F,
    0x0000003E, 0x00000033, 0x00000001, 0x00050080, 0x0000001F, 0x0000003F,
    0x0000003C, 0x0000003E, 0x00050080, 0x0000001F, 0x00000041, 0x0000003F,
    0x00000040, 0x0004006F, 0x0000000A, 0x00000042, 0x00000041, 0x00050051,
    0x0000001F, 0x00000044, 0x00000030, 0x00000001, 0x00050051, 0x0000001F,
    0x00000047, 0x00000036, 0x00000002, 0x00050080, 0x0000001F, 0x00000048,
    0x00000044, 0x00000047, 0x00050080, 0x0000001F, 0x00000049, 0x00000048,
    0x00000040, 0x0004006F, 0x0000000A, 0x0000004A, 0x00000049, 0x00050051,
    0x0000001F, 0x0000004D, 0x00000033, 0x00000003, 0x00050051, 0x0000001F,
    0x0000004F, 0x0000002D, 0x00000002, 0x00050080, 0x0000001F, 0x00000050,
    0x0000004D, 0x0000004F, 0x00050080, 0x0000001F, 0x00000051, 0x00000050,
    0x00000040, 0x0004006F, 0x0000000A, 0x00000052, 0x00000051, 0x00050051,
    0x0000001F, 0x00000054, 0x00000036, 0x00000000, 0x00050051, 0x0000001F,
    0x00000056, 0x00000030, 0x00000003, 0x00050080, 0x0000001F, 0x00000057,
    0x00000054, 0x00000056, 0x00050080, 0x0000001F, 0x00000058, 0x00000057,
    0x00000040, 0x0004006F, 0x0000000A, 0x00000059, 0x00000058, 0x00070050,
    0x0000000B, 0x0000005A, 0x00000042, 0x0000004A, 0x00000052, 0x00000059,
    0x0005008E, 0x0000000B, 0x0000005C, 0x0000005A, 0x0000005B, 0x0003003E,
    0x00000038, 0x0000005C, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_modf_frexp:
/// what `modfFrexpOf` on the cores: ModfStruct, FrexpStruct and Ldexp
/// (since 1.62).
///
/// ```glsl
/// #version 450
/// // facet 1.198: GLSL.std.450's ModfStruct and FrexpStruct of the colour
/// // made -4 to 4, and Ldexp of it by powers of two it picks and back, as
/// // vtn_glsl450.c, nir_lower_frexp and nir_opt_algebraic build them. The
/// // exponent is z's and the whole number x's, as a picture's alpha is 1.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 8.0 - 4.0;
///     vec4 whole;
///     vec4 part = modf(c, whole);
///     ivec4 e;
///     vec4 sig = frexp(c, e);
///     ivec4 by = ivec4(color * 7.0) - 3;
///     vec4 scaled = ldexp(color, by);
///     outColor = vec4(part.x * 0.25 + 0.5 + whole.y * 0.0625,
///                     sig.z * 0.25 + 0.5 + clamp(float(e.z), -4.0, 3.0) * 0.0625,
///                     (scaled.x + scaled.y) * 0.0625,
///                     ldexp(scaled.z, -by.z) * 0.5 + whole.x * 0.0625 + 0.25);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag modf_frexp.frag -o modf_frexp.spv   # 352 words
/// spirv-val --target-env vulkan1.0 modf_frexp.spv   # no output, and 0
/// ```
const shipped_modf_frexp = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000006C, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000030, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000030, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x41000000, 0x0004002B, 0x00000006,
    0x0000000F, 0x40800000, 0x0004001E, 0x00000015, 0x00000007, 0x00000007,
    0x00040015, 0x0000001B, 0x00000020, 0x00000001, 0x00040017, 0x0000001C,
    0x0000001B, 0x00000004, 0x0004001E, 0x0000001F, 0x00000007, 0x0000001C,
    0x0004002B, 0x00000006, 0x00000025, 0x40E00000, 0x0004002B, 0x0000001B,
    0x00000028, 0x00000003, 0x00040020, 0x0000002F, 0x00000003, 0x00000007,
    0x0004003B, 0x0000002F, 0x00000030, 0x00000003, 0x0004002B, 0x00000006,
    0x00000036, 0x3E800000, 0x0004002B, 0x00000006, 0x00000038, 0x3F000000,
    0x0004002B, 0x00000006, 0x0000003D, 0x3D800000, 0x0004002B, 0x00000006,
    0x00000049, 0xC0800000, 0x0004002B, 0x00000006, 0x0000004A, 0x40400000,
    0x0007002C, 0x00000007, 0x0000006A, 0x0000000F, 0x0000000F, 0x0000000F,
    0x0000000F, 0x0007002C, 0x0000001C, 0x0000006B, 0x00000028, 0x00000028,
    0x00000028, 0x00000028, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007, 0x0000000C,
    0x0000000B, 0x0005008E, 0x00000007, 0x0000000E, 0x0000000C, 0x0000000D,
    0x00050083, 0x00000007, 0x00000011, 0x0000000E, 0x0000006A, 0x0006000C,
    0x00000015, 0x00000016, 0x00000001, 0x00000024, 0x00000011, 0x00050051,
    0x00000007, 0x00000017, 0x00000016, 0x00000001, 0x00050051, 0x00000007,
    0x00000018, 0x00000016, 0x00000000, 0x0006000C, 0x0000001F, 0x00000020,
    0x00000001, 0x00000034, 0x00000011, 0x00050051, 0x0000001C, 0x00000021,
    0x00000020, 0x00000001, 0x00050051, 0x00000007, 0x00000022, 0x00000020,
    0x00000000, 0x0005008E, 0x00000007, 0x00000026, 0x0000000C, 0x00000025,
    0x0004006E, 0x0000001C, 0x00000027, 0x00000026, 0x00050082, 0x0000001C,
    0x0000002A, 0x00000027, 0x0000006B, 0x0007000C, 0x00000007, 0x0000002E,
    0x00000001, 0x00000035, 0x0000000C, 0x0000002A, 0x00050051, 0x00000006,
    0x00000035, 0x00000018, 0x00000000, 0x00050085, 0x00000006, 0x00000037,
    0x00000035, 0x00000036, 0x00050081, 0x00000006, 0x00000039, 0x00000037,
    0x00000038, 0x00050051, 0x00000006, 0x0000003C, 0x00000017, 0x00000001,
    0x00050085, 0x00000006, 0x0000003E, 0x0000003C, 0x0000003D, 0x00050081,
    0x00000006, 0x0000003F, 0x00000039, 0x0000003E, 0x00050051, 0x00000006,
    0x00000042, 0x00000022, 0x00000002, 0x00050085, 0x00000006, 0x00000043,
    0x00000042, 0x00000036, 0x00050081, 0x00000006, 0x00000044, 0x00000043,
    0x00000038, 0x00050051, 0x0000001B, 0x00000047, 0x00000021, 0x00000002,
    0x0004006F, 0x00000006, 0x00000048, 0x00000047, 0x0008000C, 0x00000006,
    0x0000004B, 0x00000001, 0x0000002B, 0x00000048, 0x00000049, 0x0000004A,
    0x00050085, 0x00000006, 0x0000004C, 0x0000004B, 0x0000003D, 0x00050081,
    0x00000006, 0x0000004D, 0x00000044, 0x0000004C, 0x00050051, 0x00000006,
    0x0000004F, 0x0000002E, 0x00000000, 0x00050051, 0x00000006, 0x00000051,
    0x0000002E, 0x00000001, 0x00050081, 0x00000006, 0x00000052, 0x0000004F,
    0x00000051, 0x00050085, 0x00000006, 0x00000053, 0x00000052, 0x0000003D,
    0x00050051, 0x00000006, 0x00000055, 0x0000002E, 0x00000002, 0x00050051,
    0x0000001B, 0x00000057, 0x0000002A, 0x00000002, 0x0004007E, 0x0000001B,
    0x00000058, 0x00000057, 0x0007000C, 0x00000006, 0x00000059, 0x00000001,
    0x00000035, 0x00000055, 0x00000058, 0x00050085, 0x00000006, 0x0000005A,
    0x00000059, 0x00000038, 0x00050051, 0x00000006, 0x0000005C, 0x00000017,
    0x00000000, 0x00050085, 0x00000006, 0x0000005D, 0x0000005C, 0x0000003D,
    0x00050081, 0x00000006, 0x0000005E, 0x0000005A, 0x0000005D, 0x00050081,
    0x00000006, 0x0000005F, 0x0000005E, 0x00000036, 0x00070050, 0x00000007,
    0x00000060, 0x0000003F, 0x0000004D, 0x00000053, 0x0000005F, 0x0003003E,
    0x00000030, 0x00000060, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_packing_bytes:
/// what `packingBytesOf` on the cores: PackUnorm4x8 and PackSnorm4x8 each unpacked again, and PackUnorm2x16 unpacked in bytes (since 1.63).
///
/// ```glsl
/// #version 450
/// // facet 1.199: GLSL.std.450's packing and unpacking of snorms and
/// // unorms in bytes, as nir_opt_algebraic and nir_lower_alu_width lower
/// // them: the colour made -1.5 to 1.5, packed and unpacked again, and a
/// // packing of halves unpacked in bytes, which tells the places' order.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 3.0 - 1.5;
///     vec4 u = unpackUnorm4x8(packUnorm4x8(c));
///     vec4 s = unpackSnorm4x8(packSnorm4x8(c.wzyx));
///     vec4 across = unpackUnorm4x8(packUnorm2x16(color.xy));
///     outColor = vec4(u.x * 0.5 + s.w * 0.25 + 0.25,
///                     u.y * 0.5 + s.z * 0.25 + 0.25,
///                     u.z * 0.25 + s.y * 0.25 + across.y * 0.25 + 0.25,
///                     u.w * 0.25 + s.x * 0.25 + across.w * 0.25 + 0.25);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag packing_bytes.frag -o packing_bytes.spv   # 308 words
/// spirv-val --target-env vulkan1.0 packing_bytes.spv   # no output, and 0
/// ```
const shipped_packing_bytes = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000063, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000023, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000023, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40400000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3FC00000, 0x00040015, 0x00000014, 0x00000020, 0x00000000,
    0x00040017, 0x0000001D, 0x00000006, 0x00000002, 0x00040020, 0x00000022,
    0x00000003, 0x00000007, 0x0004003B, 0x00000022, 0x00000023, 0x00000003,
    0x0004002B, 0x00000006, 0x00000028, 0x3F000000, 0x0004002B, 0x00000006,
    0x0000002D, 0x3E800000, 0x0007002C, 0x00000007, 0x0000005E, 0x0000000F,
    0x0000000F, 0x0000000F, 0x0000000F, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x0000000C, 0x0000000B, 0x0005008E, 0x00000007, 0x0000000E, 0x0000000C,
    0x0000000D, 0x00050083, 0x00000007, 0x00000011, 0x0000000E, 0x0000005E,
    0x0006000C, 0x00000014, 0x00000015, 0x00000001, 0x00000037, 0x00000011,
    0x0006000C, 0x00000007, 0x00000016, 0x00000001, 0x00000040, 0x00000015,
    0x0009004F, 0x00000007, 0x00000019, 0x00000011, 0x00000011, 0x00000003,
    0x00000002, 0x00000001, 0x00000000, 0x0006000C, 0x00000014, 0x0000001A,
    0x00000001, 0x00000036, 0x00000019, 0x0006000C, 0x00000007, 0x0000001B,
    0x00000001, 0x0000003F, 0x0000001A, 0x0007004F, 0x0000001D, 0x0000001F,
    0x0000000C, 0x0000000C, 0x00000000, 0x00000001, 0x0006000C, 0x00000014,
    0x00000020, 0x00000001, 0x00000039, 0x0000001F, 0x0006000C, 0x00000007,
    0x00000021, 0x00000001, 0x00000040, 0x00000020, 0x00050051, 0x00000006,
    0x00000027, 0x00000016, 0x00000000, 0x00050085, 0x00000006, 0x00000029,
    0x00000027, 0x00000028, 0x00050051, 0x00000006, 0x0000002C, 0x0000001B,
    0x00000003, 0x00050085, 0x00000006, 0x0000002E, 0x0000002C, 0x0000002D,
    0x00050081, 0x00000006, 0x0000002F, 0x00000029, 0x0000002E, 0x00050081,
    0x00000006, 0x00000030, 0x0000002F, 0x0000002D, 0x00050051, 0x00000006,
    0x00000033, 0x00000016, 0x00000001, 0x00050085, 0x00000006, 0x00000034,
    0x00000033, 0x00000028, 0x00050051, 0x00000006, 0x00000037, 0x0000001B,
    0x00000002, 0x00050085, 0x00000006, 0x00000038, 0x00000037, 0x0000002D,
    0x00050081, 0x00000006, 0x00000039, 0x00000034, 0x00000038, 0x00050081,
    0x00000006, 0x0000003A, 0x00000039, 0x0000002D, 0x00050051, 0x00000006,
    0x0000003C, 0x00000016, 0x00000002, 0x00050051, 0x00000006, 0x0000003F,
    0x0000001B, 0x00000001, 0x00050081, 0x00000006, 0x0000005F, 0x0000003C,
    0x0000003F, 0x00050051, 0x00000006, 0x00000043, 0x00000021, 0x00000001,
    0x00050081, 0x00000006, 0x00000060, 0x0000005F, 0x00000043, 0x00050085,
    0x00000006, 0x00000045, 0x0000002D, 0x00000060, 0x00050081, 0x00000006,
    0x00000046, 0x00000045, 0x0000002D, 0x00050051, 0x00000006, 0x00000048,
    0x00000016, 0x00000003, 0x00050051, 0x00000006, 0x0000004B, 0x0000001B,
    0x00000000, 0x00050081, 0x00000006, 0x00000061, 0x00000048, 0x0000004B,
    0x00050051, 0x00000006, 0x0000004F, 0x00000021, 0x00000003, 0x00050081,
    0x00000006, 0x00000062, 0x00000061, 0x0000004F, 0x00050085, 0x00000006,
    0x00000051, 0x0000002D, 0x00000062, 0x00050081, 0x00000006, 0x00000052,
    0x00000051, 0x0000002D, 0x00070050, 0x00000007, 0x00000053, 0x00000030,
    0x0000003A, 0x00000046, 0x00000052, 0x0003003E, 0x00000023, 0x00000053,
    0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_packing_halves:
/// what `packingHalvesOf` on the cores: PackUnorm2x16 and PackSnorm2x16 each unpacked again, and PackSnorm4x8 unpacked in halves (since 1.63).
///
/// ```glsl
/// #version 450
/// // facet 1.199: GLSL.std.450's packing and unpacking of snorms and
/// // unorms in halves, as nir_opt_algebraic and nir_lower_alu_width lower
/// // them: the colour made -1.5 to 1.5, packed and unpacked again, and a
/// // packing of bytes unpacked in halves, which tells the places' order.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 3.0 - 1.5;
///     vec2 uh = unpackUnorm2x16(packUnorm2x16(c.yz));
///     vec2 sh = unpackSnorm2x16(packSnorm2x16(c.zx));
///     vec2 back = unpackSnorm2x16(packSnorm4x8(c.yxwz));
///     outColor = vec4(uh.x * 0.5 + back.x * 0.25 + 0.25,
///                     uh.y * 0.5 + back.y * 0.25 + 0.25,
///                     sh.x * 0.25 + uh.x * 0.25 + 0.5,
///                     sh.y * 0.25 + uh.y * 0.25 + 0.5);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag packing_halves.frag -o packing_halves.spv   # 285 words
/// spirv-val --target-env vulkan1.0 packing_halves.spv   # no output, and 0
/// ```
const shipped_packing_halves = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000057, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000025, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000025, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40400000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3FC00000, 0x00040017, 0x00000012, 0x00000006, 0x00000002,
    0x00040015, 0x00000017, 0x00000020, 0x00000000, 0x00040020, 0x00000024,
    0x00000003, 0x00000007, 0x0004003B, 0x00000024, 0x00000025, 0x00000003,
    0x0004002B, 0x00000006, 0x0000002A, 0x3F000000, 0x0004002B, 0x00000006,
    0x0000002E, 0x3E800000, 0x0007002C, 0x00000007, 0x00000054, 0x0000000F,
    0x0000000F, 0x0000000F, 0x0000000F, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x0000000C, 0x0000000B, 0x0005008E, 0x00000007, 0x0000000E, 0x0000000C,
    0x0000000D, 0x00050083, 0x00000007, 0x00000011, 0x0000000E, 0x00000054,
    0x0007004F, 0x00000012, 0x00000016, 0x00000011, 0x00000011, 0x00000001,
    0x00000002, 0x0006000C, 0x00000017, 0x00000018, 0x00000001, 0x00000039,
    0x00000016, 0x0006000C, 0x00000012, 0x00000019, 0x00000001, 0x0000003D,
    0x00000018, 0x0007004F, 0x00000012, 0x0000001C, 0x00000011, 0x00000011,
    0x00000002, 0x00000000, 0x0006000C, 0x00000017, 0x0000001D, 0x00000001,
    0x00000038, 0x0000001C, 0x0006000C, 0x00000012, 0x0000001E, 0x00000001,
    0x0000003C, 0x0000001D, 0x0009004F, 0x00000007, 0x00000021, 0x00000011,
    0x00000011, 0x00000001, 0x00000000, 0x00000003, 0x00000002, 0x0006000C,
    0x00000017, 0x00000022, 0x00000001, 0x00000036, 0x00000021, 0x0006000C,
    0x00000012, 0x00000023, 0x00000001, 0x0000003C, 0x00000022, 0x00050051,
    0x00000006, 0x00000029, 0x00000019, 0x00000000, 0x00050085, 0x00000006,
    0x0000002B, 0x00000029, 0x0000002A, 0x00050051, 0x00000006, 0x0000002D,
    0x00000023, 0x00000000, 0x00050085, 0x00000006, 0x0000002F, 0x0000002D,
    0x0000002E, 0x00050081, 0x00000006, 0x00000030, 0x0000002B, 0x0000002F,
    0x00050081, 0x00000006, 0x00000031, 0x00000030, 0x0000002E, 0x00050051,
    0x00000006, 0x00000034, 0x00000019, 0x00000001, 0x00050085, 0x00000006,
    0x00000035, 0x00000034, 0x0000002A, 0x00050051, 0x00000006, 0x00000037,
    0x00000023, 0x00000001, 0x00050085, 0x00000006, 0x00000038, 0x00000037,
    0x0000002E, 0x00050081, 0x00000006, 0x00000039, 0x00000035, 0x00000038,
    0x00050081, 0x00000006, 0x0000003A, 0x00000039, 0x0000002E, 0x00050051,
    0x00000006, 0x0000003C, 0x0000001E, 0x00000000, 0x00050081, 0x00000006,
    0x00000055, 0x0000003C, 0x00000029, 0x00050085, 0x00000006, 0x00000041,
    0x0000002E, 0x00000055, 0x00050081, 0x00000006, 0x00000042, 0x00000041,
    0x0000002A, 0x00050051, 0x00000006, 0x00000044, 0x0000001E, 0x00000001,
    0x00050081, 0x00000006, 0x00000056, 0x00000044, 0x00000034, 0x00050085,
    0x00000006, 0x00000049, 0x0000002E, 0x00000056, 0x00050081, 0x00000006,
    0x0000004A, 0x00000049, 0x0000002A, 0x00070050, 0x00000007, 0x0000004B,
    0x00000031, 0x0000003A, 0x00000042, 0x0000004A, 0x0003003E, 0x00000025,
    0x0000004B, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_packing_half:
/// what `halfPackingOf` on the cores: PackHalf2x16 and UnpackHalf2x16
/// (since 1.64).
///
/// ```glsl
/// #version 450
/// // facet 1.200: GLSL.std.450's PackHalf2x16 and UnpackHalf2x16, as
/// // nir_lower_alu_width and nir_lower_pack lower them for the V3D's VFPACK
/// // and its unpacking of a half: the colour made -3 to 3, packed and
/// // unpacked again, and its halves' bits read as integers; and 1 + k/4096,
/// // k whole, a quarter, half or three quarters of the way between two
/// // halves, and its negative, packed and unpacked, how far each moved in
/// // 4096ths saying how VFPACK rounds: to the nearest, a tie to the even.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 6.0 - 3.0;
///     uint xy = packHalf2x16(c.xy);
///     vec2 a = unpackHalf2x16(xy);
///     vec2 x = (1.0 + floor(color.zx * 16.0) / 4096.0) * vec2(1.0, -1.0);
///     vec2 e = (unpackHalf2x16(packHalf2x16(x)) - x) * 4096.0;
///     outColor = vec4(a.x / 6.0 + 0.5,
///                     float(xy >> 16) / 65536.0,
///                     e.x * 0.0625 + float(xy & 0xFFFFu) / 131072.0 + 0.25,
///                     e.y * 0.0625 + a.y / 12.0 + 0.5);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag packing_half.frag -o packing_half.spv   # 360 words
/// spirv-val --target-env vulkan1.0 packing_half.spv   # no output, and 0
/// ```
const shipped_packing_half = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000068, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000034, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000034, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40C00000, 0x0004002B, 0x00000006,
    0x0000000F, 0x40400000, 0x00040015, 0x00000012, 0x00000020, 0x00000000,
    0x00040017, 0x00000015, 0x00000006, 0x00000002, 0x0004002B, 0x00000006,
    0x0000001E, 0x3F800000, 0x0004002B, 0x00000006, 0x00000021, 0x41800000,
    0x0004002B, 0x00000006, 0x00000024, 0x45800000, 0x0004002B, 0x00000006,
    0x00000029, 0xBF800000, 0x0005002C, 0x00000015, 0x0000002A, 0x0000001E,
    0x00000029, 0x00040020, 0x00000033, 0x00000003, 0x00000007, 0x0004003B,
    0x00000033, 0x00000034, 0x00000003, 0x0004002B, 0x00000006, 0x0000003A,
    0x3F000000, 0x00040015, 0x0000003D, 0x00000020, 0x00000001, 0x0004002B,
    0x0000003D, 0x0000003E, 0x00000010, 0x0004002B, 0x00000006, 0x00000045,
    0x3D800000, 0x0004002B, 0x00000012, 0x00000048, 0x0000FFFF, 0x0004002B,
    0x00000006, 0x0000004E, 0x3E800000, 0x0007002C, 0x00000007, 0x0000005F,
    0x0000000F, 0x0000000F, 0x0000000F, 0x0000000F, 0x0005002C, 0x00000015,
    0x00000061, 0x0000001E, 0x0000001E, 0x0004002B, 0x00000006, 0x00000062,
    0x39800000, 0x0005002C, 0x00000015, 0x00000063, 0x00000062, 0x00000062,
    0x0004002B, 0x00000006, 0x00000064, 0x3E2AAAAB, 0x0004002B, 0x00000006,
    0x00000065, 0x37800000, 0x0004002B, 0x00000006, 0x00000066, 0x37000000,
    0x0004002B, 0x00000006, 0x00000067, 0x3DAAAAAB, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x00000007, 0x0000000C, 0x0000000B, 0x0005008E, 0x00000007, 0x0000000E,
    0x0000000C, 0x0000000D, 0x00050083, 0x00000007, 0x00000011, 0x0000000E,
    0x0000005F, 0x0007004F, 0x00000015, 0x00000017, 0x00000011, 0x00000011,
    0x00000000, 0x00000001, 0x0006000C, 0x00000012, 0x00000018, 0x00000001,
    0x0000003A, 0x00000017, 0x0006000C, 0x00000015, 0x0000001C, 0x00000001,
    0x0000003E, 0x00000018, 0x0007004F, 0x00000015, 0x00000020, 0x0000000C,
    0x0000000C, 0x00000002, 0x00000000, 0x0005008E, 0x00000015, 0x00000022,
    0x00000020, 0x00000021, 0x0006000C, 0x00000015, 0x00000023, 0x00000001,
    0x00000008, 0x00000022, 0x00050085, 0x00000015, 0x00000026, 0x00000023,
    0x00000063, 0x00050081, 0x00000015, 0x00000028, 0x00000061, 0x00000026,
    0x00050085, 0x00000015, 0x0000002B, 0x00000028, 0x0000002A, 0x0006000C,
    0x00000012, 0x0000002E, 0x00000001, 0x0000003A, 0x0000002B, 0x0006000C,
    0x00000015, 0x0000002F, 0x00000001, 0x0000003E, 0x0000002E, 0x00050083,
    0x00000015, 0x00000031, 0x0000002F, 0x0000002B, 0x0005008E, 0x00000015,
    0x00000032, 0x00000031, 0x00000024, 0x00050051, 0x00000006, 0x00000038,
    0x0000001C, 0x00000000, 0x00050085, 0x00000006, 0x00000039, 0x00000038,
    0x00000064, 0x00050081, 0x00000006, 0x0000003B, 0x00000039, 0x0000003A,
    0x000500C2, 0x00000012, 0x0000003F, 0x00000018, 0x0000003E, 0x00040070,
    0x00000006, 0x00000040, 0x0000003F, 0x00050085, 0x00000006, 0x00000042,
    0x00000040, 0x00000065, 0x00050051, 0x00000006, 0x00000044, 0x00000032,
    0x00000000, 0x00050085, 0x00000006, 0x00000046, 0x00000044, 0x00000045,
    0x000500C7, 0x00000012, 0x00000049, 0x00000018, 0x00000048, 0x00040070,
    0x00000006, 0x0000004A, 0x00000049, 0x00050085, 0x00000006, 0x0000004C,
    0x0000004A, 0x00000066, 0x00050081, 0x00000006, 0x0000004D, 0x00000046,
    0x0000004C, 0x00050081, 0x00000006, 0x0000004F, 0x0000004D, 0x0000004E,
    0x00050051, 0x00000006, 0x00000052, 0x00000032, 0x00000001, 0x00050085,
    0x00000006, 0x00000053, 0x00000052, 0x00000045, 0x00050051, 0x00000006,
    0x00000055, 0x0000001C, 0x00000001, 0x00050085, 0x00000006, 0x00000057,
    0x00000055, 0x00000067, 0x00050081, 0x00000006, 0x00000058, 0x00000053,
    0x00000057, 0x00050081, 0x00000006, 0x00000059, 0x00000058, 0x0000003A,
    0x00070050, 0x00000007, 0x0000005A, 0x0000003B, 0x00000042, 0x0000004F,
    0x00000059, 0x0003003E, 0x00000034, 0x0000005A, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_matrix_inverse:
/// what `matrixInverseOf` on the cores: Determinant and MatrixInverse of a mat2 and
/// a mat3
/// (since 1.65).
///
/// ```glsl
/// #version 450
/// // facet 1.201: GLSL.std.450's Determinant and MatrixInverse of a mat2 and
/// // a mat3, as vtn's build_mat_det and matrix_inverse expand them in
/// // cofactors: matrices of the colour made -1 to 1, far from singular, their
/// // determinants, and their inverses' floats weighted each its own way, so
/// // that a float of the wrong row or column shows.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 2.0 - 1.0;
///     mat2 m2 = mat2(c.x + 3.0, c.y, c.z, 3.0 - c.x);
///     mat3 m3 = mat3(c.x + 3.5, c.y, c.z, c.z, 3.5 - c.y, c.x, c.y, c.x, 3.5 + c.z);
///     mat2 i2 = inverse(m2);
///     mat3 i3 = inverse(m3);
///     float b = (i2[0][1] - 2.0 * i2[1][0]) * 1.5 + i2[0][0] + i2[1][1] * 0.5;
///     float a = i3[0][2] - 2.0 * i3[2][0] + i3[1][2] * 3.0 - i3[2][1] + i3[0][0] + i3[1][1] * 0.5 + i3[2][2] * 0.25;
///     outColor = vec4((determinant(m2) - 6.5) * 0.25, determinant(m3) / 128.0, b * 0.75 + 0.125, a * 0.5 + 0.05);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag matrix_inverse.frag -o matrix_inverse.spv   # 450 words
/// spirv-val --target-env vulkan1.0 matrix_inverse.spv   # no output, and 0
/// ```
const shipped_matrix_inverse = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x000000AC, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x0000007E, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x0000007E, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40000000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3F800000, 0x00040017, 0x00000012, 0x00000006, 0x00000002,
    0x00040018, 0x00000013, 0x00000012, 0x00000002, 0x0004002B, 0x00000006,
    0x0000001B, 0x40400000, 0x00040017, 0x0000002A, 0x00000006, 0x00000003,
    0x00040018, 0x0000002B, 0x0000002A, 0x00000003, 0x0004002B, 0x00000006,
    0x00000030, 0x40600000, 0x0004002B, 0x00000006, 0x00000058, 0x3FC00000,
    0x0004002B, 0x00000006, 0x0000005F, 0x3F000000, 0x0004002B, 0x00000006,
    0x0000007A, 0x3E800000, 0x00040020, 0x0000007D, 0x00000003, 0x00000007,
    0x0004003B, 0x0000007D, 0x0000007E, 0x00000003, 0x0004002B, 0x00000006,
    0x00000081, 0x40D00000, 0x0004002B, 0x00000006, 0x00000089, 0x3F400000,
    0x0004002B, 0x00000006, 0x0000008B, 0x3E000000, 0x0004002B, 0x00000006,
    0x0000008F, 0x3D4CCCCD, 0x0007002C, 0x00000007, 0x000000AA, 0x0000000F,
    0x0000000F, 0x0000000F, 0x0000000F, 0x0004002B, 0x00000006, 0x000000AB,
    0x3C000000, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x00000007, 0x0000000C, 0x0000000B,
    0x0005008E, 0x00000007, 0x0000000E, 0x0000000C, 0x0000000D, 0x00050083,
    0x00000007, 0x00000011, 0x0000000E, 0x000000AA, 0x00050051, 0x00000006,
    0x0000001A, 0x00000011, 0x00000000, 0x00050081, 0x00000006, 0x0000001C,
    0x0000001A, 0x0000001B, 0x00050051, 0x00000006, 0x0000001F, 0x00000011,
    0x00000001, 0x00050051, 0x00000006, 0x00000022, 0x00000011, 0x00000002,
    0x00050083, 0x00000006, 0x00000025, 0x0000001B, 0x0000001A, 0x00050050,
    0x00000012, 0x00000027, 0x0000001C, 0x0000001F, 0x00050050, 0x00000012,
    0x00000028, 0x00000022, 0x00000025, 0x00050050, 0x00000013, 0x00000029,
    0x00000027, 0x00000028, 0x00050081, 0x00000006, 0x00000031, 0x0000001A,
    0x00000030, 0x00050083, 0x00000006, 0x0000003A, 0x00000030, 0x0000001F,
    0x00050081, 0x00000006, 0x00000043, 0x00000030, 0x00000022, 0x00060050,
    0x0000002A, 0x00000044, 0x00000031, 0x0000001F, 0x00000022, 0x00060050,
    0x0000002A, 0x00000045, 0x00000022, 0x0000003A, 0x0000001A, 0x00060050,
    0x0000002A, 0x00000046, 0x0000001F, 0x0000001A, 0x00000043, 0x00060050,
    0x0000002B, 0x00000047, 0x00000044, 0x00000045, 0x00000046, 0x0006000C,
    0x00000013, 0x0000004A, 0x00000001, 0x00000022, 0x00000029, 0x0006000C,
    0x0000002B, 0x0000004D, 0x00000001, 0x00000022, 0x00000047, 0x00060051,
    0x00000006, 0x00000052, 0x0000004A, 0x00000000, 0x00000001, 0x00060051,
    0x00000006, 0x00000055, 0x0000004A, 0x00000001, 0x00000000, 0x00050085,
    0x00000006, 0x00000056, 0x0000000D, 0x00000055, 0x00050083, 0x00000006,
    0x00000057, 0x00000052, 0x00000056, 0x00050085, 0x00000006, 0x00000059,
    0x00000057, 0x00000058, 0x00060051, 0x00000006, 0x0000005B, 0x0000004A,
    0x00000000, 0x00000000, 0x00050081, 0x00000006, 0x0000005C, 0x00000059,
    0x0000005B, 0x00060051, 0x00000006, 0x0000005E, 0x0000004A, 0x00000001,
    0x00000001, 0x00050085, 0x00000006, 0x00000060, 0x0000005E, 0x0000005F,
    0x00050081, 0x00000006, 0x00000061, 0x0000005C, 0x00000060, 0x00060051,
    0x00000006, 0x00000064, 0x0000004D, 0x00000000, 0x00000002, 0x00060051,
    0x00000006, 0x00000067, 0x0000004D, 0x00000002, 0x00000000, 0x00050085,
    0x00000006, 0x00000068, 0x0000000D, 0x00000067, 0x00050083, 0x00000006,
    0x00000069, 0x00000064, 0x00000068, 0x00060051, 0x00000006, 0x0000006B,
    0x0000004D, 0x00000001, 0x00000002, 0x00050085, 0x00000006, 0x0000006C,
    0x0000006B, 0x0000001B, 0x00050081, 0x00000006, 0x0000006D, 0x00000069,
    0x0000006C, 0x00060051, 0x00000006, 0x0000006F, 0x0000004D, 0x00000002,
    0x00000001, 0x00050083, 0x00000006, 0x00000070, 0x0000006D, 0x0000006F,
    0x00060051, 0x00000006, 0x00000072, 0x0000004D, 0x00000000, 0x00000000,
    0x00050081, 0x00000006, 0x00000073, 0x00000070, 0x00000072, 0x00060051,
    0x00000006, 0x00000075, 0x0000004D, 0x00000001, 0x00000001, 0x00050085,
    0x00000006, 0x00000076, 0x00000075, 0x0000005F, 0x00050081, 0x00000006,
    0x00000077, 0x00000073, 0x00000076, 0x00060051, 0x00000006, 0x00000079,
    0x0000004D, 0x00000002, 0x00000002, 0x00050085, 0x00000006, 0x0000007B,
    0x00000079, 0x0000007A, 0x00050081, 0x00000006, 0x0000007C, 0x00000077,
    0x0000007B, 0x0006000C, 0x00000006, 0x00000080, 0x00000001, 0x00000021,
    0x00000029, 0x00050083, 0x00000006, 0x00000082, 0x00000080, 0x00000081,
    0x00050085, 0x00000006, 0x00000083, 0x00000082, 0x0000007A, 0x0006000C,
    0x00000006, 0x00000085, 0x00000001, 0x00000021, 0x00000047, 0x00050085,
    0x00000006, 0x00000087, 0x00000085, 0x000000AB, 0x00050085, 0x00000006,
    0x0000008A, 0x00000061, 0x00000089, 0x00050081, 0x00000006, 0x0000008C,
    0x0000008A, 0x0000008B, 0x00050085, 0x00000006, 0x0000008E, 0x0000007C,
    0x0000005F, 0x00050081, 0x00000006, 0x00000090, 0x0000008E, 0x0000008F,
    0x00070050, 0x00000007, 0x00000091, 0x00000083, 0x00000087, 0x0000008C,
    0x00000090, 0x0003003E, 0x0000007E, 0x00000091, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_determinant4:
/// what `determinant4Of` on the cores: Determinant of a mat4, of a mat2 and of its
/// transpose
/// (since 1.65).
///
/// ```glsl
/// #version 450
/// // facet 1.201: GLSL.std.450's Determinant of a mat4, build_det's
/// // cofactors of column 0, each a mat3's; of its upper left mat2, and of
/// // the transpose of that, which is the same; and a mat2x3 of it times a
/// // vec2, for a matrix that is not square.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 2.0 - 1.0;
///     mat4 m4 = mat4(c.x + 4.0, c.y, c.z, c.x * c.y,
///                    c.z, 4.0 - c.y, c.x, c.y,
///                    c.y, c.x, 4.0 + c.z, c.z,
///                    c.x, c.z, c.y, 4.0 - c.x * c.z);
///     vec3 n = mat2x3(m4) * c.xy;
///     outColor = vec4(determinant(m4) / 512.0, determinant(mat2(m4)) / 32.0, determinant(transpose(mat2(m4))) / 32.0 + n.z * 0.0625, n.x * 0.0625 + 0.5);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag determinant4.frag -o determinant4.spv   # 349 words
/// spirv-val --target-env vulkan1.0 determinant4.spv   # no output, and 0
/// ```
const shipped_determinant4 = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000094, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x0000005A, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x0000005A, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40000000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3F800000, 0x00040018, 0x00000012, 0x00000007, 0x00000004,
    0x0004002B, 0x00000006, 0x0000001A, 0x40800000, 0x00040017, 0x0000004B,
    0x00000006, 0x00000003, 0x00040018, 0x0000004F, 0x0000004B, 0x00000002,
    0x00040017, 0x00000055, 0x00000006, 0x00000002, 0x00040020, 0x00000059,
    0x00000003, 0x00000007, 0x0004003B, 0x00000059, 0x0000005A, 0x00000003,
    0x00040018, 0x00000060, 0x00000055, 0x00000002, 0x0004002B, 0x00000006,
    0x00000074, 0x3D800000, 0x0004002B, 0x00000006, 0x0000007A, 0x3F000000,
    0x0007002C, 0x00000007, 0x00000091, 0x0000000F, 0x0000000F, 0x0000000F,
    0x0000000F, 0x0004002B, 0x00000006, 0x00000092, 0x3B000000, 0x0004002B,
    0x00000006, 0x00000093, 0x3D000000, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x0000000C, 0x0000000B, 0x0005008E, 0x00000007, 0x0000000E, 0x0000000C,
    0x0000000D, 0x00050083, 0x00000007, 0x00000011, 0x0000000E, 0x00000091,
    0x00050051, 0x00000006, 0x00000019, 0x00000011, 0x00000000, 0x00050081,
    0x00000006, 0x0000001B, 0x00000019, 0x0000001A, 0x00050051, 0x00000006,
    0x0000001E, 0x00000011, 0x00000001, 0x00050051, 0x00000006, 0x00000021,
    0x00000011, 0x00000002, 0x00050085, 0x00000006, 0x00000026, 0x00000019,
    0x0000001E, 0x00050083, 0x00000006, 0x0000002B, 0x0000001A, 0x0000001E,
    0x00050081, 0x00000006, 0x00000036, 0x0000001A, 0x00000021, 0x00050085,
    0x00000006, 0x00000043, 0x00000019, 0x00000021, 0x00050083, 0x00000006,
    0x00000044, 0x0000001A, 0x00000043, 0x00070050, 0x00000007, 0x00000046,
    0x0000001B, 0x0000001E, 0x00000021, 0x00000026, 0x00070050, 0x00000007,
    0x00000047, 0x00000021, 0x0000002B, 0x00000019, 0x0000001E, 0x00070050,
    0x00000007, 0x00000048, 0x0000001E, 0x00000019, 0x00000036, 0x00000021,
    0x00070050, 0x00000007, 0x00000049, 0x00000019, 0x00000021, 0x0000001E,
    0x00000044, 0x00070050, 0x00000012, 0x0000004A, 0x00000046, 0x00000047,
    0x00000048, 0x00000049, 0x0008004F, 0x0000004B, 0x00000051, 0x00000046,
    0x00000046, 0x00000000, 0x00000001, 0x00000002, 0x0008004F, 0x0000004B,
    0x00000053, 0x00000047, 0x00000047, 0x00000000, 0x00000001, 0x00000002,
    0x00050050, 0x0000004F, 0x00000054, 0x00000051, 0x00000053, 0x0007004F,
    0x00000055, 0x00000057, 0x00000011, 0x00000011, 0x00000000, 0x00000001,
    0x00050091, 0x0000004B, 0x00000058, 0x00000054, 0x00000057, 0x0006000C,
    0x00000006, 0x0000005C, 0x00000001, 0x00000021, 0x0000004A, 0x00050085,
    0x00000006, 0x0000005E, 0x0000005C, 0x00000092, 0x0007004F, 0x00000055,
    0x00000062, 0x00000046, 0x00000046, 0x00000000, 0x00000001, 0x0007004F,
    0x00000055, 0x00000064, 0x00000047, 0x00000047, 0x00000000, 0x00000001,
    0x00050050, 0x00000060, 0x00000065, 0x00000062, 0x00000064, 0x0006000C,
    0x00000006, 0x00000066, 0x00000001, 0x00000021, 0x00000065, 0x00050085,
    0x00000006, 0x00000068, 0x00000066, 0x00000093, 0x00040054, 0x00000060,
    0x0000006F, 0x00000065, 0x0006000C, 0x00000006, 0x00000070, 0x00000001,
    0x00000021, 0x0000006F, 0x00050085, 0x00000006, 0x00000071, 0x00000070,
    0x00000093, 0x00050051, 0x00000006, 0x00000073, 0x00000058, 0x00000002,
    0x00050085, 0x00000006, 0x00000075, 0x00000073, 0x00000074, 0x00050081,
    0x00000006, 0x00000076, 0x00000071, 0x00000075, 0x00050051, 0x00000006,
    0x00000078, 0x00000058, 0x00000000, 0x00050085, 0x00000006, 0x00000079,
    0x00000078, 0x00000074, 0x00050081, 0x00000006, 0x0000007B, 0x00000079,
    0x0000007A, 0x00070050, 0x00000007, 0x0000007C, 0x0000005E, 0x00000068,
    0x00000076, 0x0000007B, 0x0003003E, 0x0000005A, 0x0000007C, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_bits:
/// what `bitsOf` on the cores: OpBitCount, OpBitReverse and the bit fields
/// (since 1.66).
///
/// ```glsl
/// #version 450
/// // facet 1.202: SPIR-V's OpBitCount, OpBitReverse, OpBitFieldInsert,
/// // OpBitFieldSExtract and OpBitFieldUExtract, as nir_lower_alu and
/// // nir_opt_algebraic lower them for the V3D, which has no BFE, BFM or BFI:
/// // the colour made 16 steps a channel, its bits spread over two words, a
/// // field of 0 to 32 bits at an offset that keeps it in the word, and each
/// // result's bits hashed into a channel's top 8, so that a wrong bit shows.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     uvec3 q = uvec3(color.xyz * 15.0);
///     uint u = (q.x * 0x01010101u) ^ (q.y * 0x00102041u) ^ (q.z << 27) ^ 0x6A09E667u;
///     uvec2 v = uvec2(u, ~u ^ (q.x << 9));
///     int count = int(q.y * 32u / 15u);
///     int offset = (int(q.x) * (32 - count)) >> 4;
///     uvec2 c = bitCount(v);
///     uint r = bitfieldReverse(u);
///     uvec2 e = bitfieldExtract(v, offset, count);
///     ivec2 s = bitfieldExtract(ivec2(v), offset, count);
///     uvec2 i = bitfieldInsert(v, v.yx, offset, count);
///     outColor = vec4(float(c.x + c.y) / 64.0,
///                     float((r * 0x9E3779B1u) >> 24) / 255.0,
///                     float(((e.x ^ uint(s.y)) * 0x9E3779B1u + e.y * 0x85EBCA6Bu) >> 24) / 255.0,
///                     float(((i.x * 0x85EBCA6Bu) ^ i.y) * 0x9E3779B1u >> 24) / 255.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag bits.frag -o bits.spv   # 460 words
/// spirv-val --target-env vulkan1.0 bits.spv   # no output, and 0
/// ```
const shipped_bits = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000009F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000065, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000D, 0x0000001E, 0x00000000,
    0x00040047, 0x00000065, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006, 0x00000020,
    0x00000000, 0x00040017, 0x00000007, 0x00000006, 0x00000003, 0x00030016,
    0x0000000A, 0x00000020, 0x00040017, 0x0000000B, 0x0000000A, 0x00000004,
    0x00040020, 0x0000000C, 0x00000001, 0x0000000B, 0x0004003B, 0x0000000C,
    0x0000000D, 0x00000001, 0x00040017, 0x0000000E, 0x0000000A, 0x00000003,
    0x0004002B, 0x0000000A, 0x00000011, 0x41700000, 0x0004002B, 0x00000006,
    0x00000019, 0x01010101, 0x0004002B, 0x00000006, 0x0000001E, 0x00102041,
    0x00040015, 0x00000024, 0x00000020, 0x00000001, 0x0004002B, 0x00000024,
    0x00000025, 0x0000001B, 0x0004002B, 0x00000006, 0x00000028, 0x6A09E667,
    0x00040017, 0x0000002A, 0x00000006, 0x00000002, 0x0004002B, 0x00000024,
    0x00000032, 0x00000009, 0x0004002B, 0x00000006, 0x0000003A, 0x00000020,
    0x0004002B, 0x00000006, 0x0000003C, 0x0000000F, 0x0004002B, 0x00000024,
    0x00000043, 0x00000020, 0x0004002B, 0x00000024, 0x00000047, 0x00000004,
    0x00040017, 0x0000004B, 0x00000024, 0x00000002, 0x00040020, 0x00000064,
    0x00000003, 0x0000000B, 0x0004003B, 0x00000064, 0x00000065, 0x00000003,
    0x0004002B, 0x00000006, 0x0000006F, 0x9E3779B1, 0x0004002B, 0x00000024,
    0x00000071, 0x00000018, 0x0004002B, 0x00000006, 0x0000007F, 0x85EBCA6B,
    0x0004002B, 0x0000000A, 0x0000009D, 0x3C800000, 0x0004002B, 0x0000000A,
    0x0000009E, 0x3B808081, 0x00050036, 0x00000002, 0x00000004, 0x00000000,
    0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x0000000B, 0x0000000F,
    0x0000000D, 0x0008004F, 0x0000000E, 0x00000010, 0x0000000F, 0x0000000F,
    0x00000000, 0x00000001, 0x00000002, 0x0005008E, 0x0000000E, 0x00000012,
    0x00000010, 0x00000011, 0x0004006D, 0x00000007, 0x00000013, 0x00000012,
    0x00050051, 0x00000006, 0x00000018, 0x00000013, 0x00000000, 0x00050084,
    0x00000006, 0x0000001A, 0x00000018, 0x00000019, 0x00050051, 0x00000006,
    0x0000001D, 0x00000013, 0x00000001, 0x00050084, 0x00000006, 0x0000001F,
    0x0000001D, 0x0000001E, 0x000500C6, 0x00000006, 0x00000020, 0x0000001A,
    0x0000001F, 0x00050051, 0x00000006, 0x00000023, 0x00000013, 0x00000002,
    0x000500C4, 0x00000006, 0x00000026, 0x00000023, 0x00000025, 0x000500C6,
    0x00000006, 0x00000027, 0x00000020, 0x00000026, 0x000500C6, 0x00000006,
    0x00000029, 0x00000027, 0x00000028, 0x000400C8, 0x00000006, 0x0000002F,
    0x00000029, 0x000500C4, 0x00000006, 0x00000033, 0x00000018, 0x00000032,
    0x000500C6, 0x00000006, 0x00000034, 0x0000002F, 0x00000033, 0x00050050,
    0x0000002A, 0x00000035, 0x00000029, 0x00000034, 0x00050084, 0x00000006,
    0x0000003B, 0x0000001D, 0x0000003A, 0x00050086, 0x00000006, 0x0000003D,
    0x0000003B, 0x0000003C, 0x0004007C, 0x00000024, 0x0000003E, 0x0000003D,
    0x0004007C, 0x00000024, 0x00000042, 0x00000018, 0x00050082, 0x00000024,
    0x00000045, 0x00000043, 0x0000003E, 0x00050084, 0x00000024, 0x00000046,
    0x00000042, 0x00000045, 0x000500C3, 0x00000024, 0x00000048, 0x00000046,
    0x00000047, 0x000400CD, 0x0000004B, 0x0000004C, 0x00000035, 0x0004007C,
    0x0000002A, 0x0000004D, 0x0000004C, 0x000400CC, 0x00000006, 0x00000050,
    0x00000029, 0x000600CB, 0x0000002A, 0x00000055, 0x00000035, 0x00000048,
    0x0000003E, 0x0004007C, 0x0000004B, 0x00000059, 0x00000035, 0x000600CA,
    0x0000004B, 0x0000005C, 0x00000059, 0x00000048, 0x0000003E, 0x0007004F,
    0x0000002A, 0x00000060, 0x00000035, 0x00000035, 0x00000001, 0x00000000,
    0x000700C9, 0x0000002A, 0x00000063, 0x00000035, 0x00000060, 0x00000048,
    0x0000003E, 0x00050051, 0x00000006, 0x00000067, 0x0000004D, 0x00000000,
    0x00050051, 0x00000006, 0x00000069, 0x0000004D, 0x00000001, 0x00050080,
    0x00000006, 0x0000006A, 0x00000067, 0x00000069, 0x00040070, 0x0000000A,
    0x0000006B, 0x0000006A, 0x00050085, 0x0000000A, 0x0000006D, 0x0000006B,
    0x0000009D, 0x00050084, 0x00000006, 0x00000070, 0x00000050, 0x0000006F,
    0x000500C2, 0x00000006, 0x00000072, 0x00000070, 0x00000071, 0x00040070,
    0x0000000A, 0x00000073, 0x00000072, 0x00050085, 0x0000000A, 0x00000075,
    0x00000073, 0x0000009E, 0x00050051, 0x00000006, 0x00000077, 0x00000055,
    0x00000000, 0x00050051, 0x00000024, 0x00000079, 0x0000005C, 0x00000001,
    0x0004007C, 0x00000006, 0x0000007A, 0x00000079, 0x000500C6, 0x00000006,
    0x0000007B, 0x00000077, 0x0000007A, 0x00050084, 0x00000006, 0x0000007C,
    0x0000007B, 0x0000006F, 0x00050051, 0x00000006, 0x0000007E, 0x00000055,
    0x00000001, 0x00050084, 0x00000006, 0x00000080, 0x0000007E, 0x0000007F,
    0x00050080, 0x00000006, 0x00000081, 0x0000007C, 0x00000080, 0x000500C2,
    0x00000006, 0x00000082, 0x00000081, 0x00000071, 0x00040070, 0x0000000A,
    0x00000083, 0x00000082, 0x00050085, 0x0000000A, 0x00000084, 0x00000083,
    0x0000009E, 0x00050051, 0x00000006, 0x00000086, 0x00000063, 0x00000000,
    0x00050084, 0x00000006, 0x00000087, 0x00000086, 0x0000007F, 0x00050051,
    0x00000006, 0x00000089, 0x00000063, 0x00000001, 0x000500C6, 0x00000006,
    0x0000008A, 0x00000087, 0x00000089, 0x00050084, 0x00000006, 0x0000008B,
    0x0000008A, 0x0000006F, 0x000500C2, 0x00000006, 0x0000008C, 0x0000008B,
    0x00000071, 0x00040070, 0x0000000A, 0x0000008D, 0x0000008C, 0x00050085,
    0x0000000A, 0x0000008E, 0x0000008D, 0x0000009E, 0x00070050, 0x0000000B,
    0x0000008F, 0x0000006D, 0x00000075, 0x00000084, 0x0000008E, 0x0003003E,
    0x00000065, 0x0000008F, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of the place times a W of 1 + 2 * the blue
/// and the colour handed on without perspective, the V3D's host tests'
/// glslc_vertex_noperspective (since 1.55).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) noperspective out vec4 vcolor;
/// void main() {
///     float w = 1.0 + 2.0 * c.b;
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w) * w;
///     vcolor = c;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert vertex_noperspective.vert -o vertex_noperspective.spv   # 274 words
/// spirv-val --target-env vulkan1.0 vertex_noperspective.spv   # no output, and 0
/// ```
const shipped_noperspective_vertex = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000035, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000019, 0x0000001C,
    0x00000021, 0x00000033, 0x00040047, 0x0000000D, 0x0000001E, 0x00000001,
    0x00030047, 0x00000017, 0x00000002, 0x00050048, 0x00000017, 0x00000000,
    0x0000000B, 0x00000000, 0x00050048, 0x00000017, 0x00000001, 0x0000000B,
    0x00000001, 0x00050048, 0x00000017, 0x00000002, 0x0000000B, 0x00000003,
    0x00050048, 0x00000017, 0x00000003, 0x0000000B, 0x00000004, 0x00040047,
    0x0000001C, 0x0000001E, 0x00000000, 0x00040047, 0x00000021, 0x0000001E,
    0x00000003, 0x00030047, 0x00000033, 0x0000000D, 0x00040047, 0x00000033,
    0x0000001E, 0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00030016, 0x00000006, 0x00000020, 0x0004002B, 0x00000006,
    0x00000009, 0x3F800000, 0x0004002B, 0x00000006, 0x0000000A, 0x40000000,
    0x00040017, 0x0000000B, 0x00000006, 0x00000004, 0x00040020, 0x0000000C,
    0x00000001, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D, 0x00000001,
    0x00040015, 0x0000000E, 0x00000020, 0x00000000, 0x0004002B, 0x0000000E,
    0x0000000F, 0x00000002, 0x00040020, 0x00000010, 0x00000001, 0x00000006,
    0x0004002B, 0x0000000E, 0x00000015, 0x00000001, 0x0004001C, 0x00000016,
    0x00000006, 0x00000015, 0x0006001E, 0x00000017, 0x0000000B, 0x00000006,
    0x00000016, 0x00000016, 0x00040020, 0x00000018, 0x00000003, 0x00000017,
    0x0004003B, 0x00000018, 0x00000019, 0x00000003, 0x00040015, 0x0000001A,
    0x00000020, 0x00000001, 0x0004002B, 0x0000001A, 0x0000001B, 0x00000000,
    0x0004003B, 0x0000000C, 0x0000001C, 0x00000001, 0x00040017, 0x0000001D,
    0x00000006, 0x00000002, 0x00040020, 0x00000020, 0x00000001, 0x0000001D,
    0x0004003B, 0x00000020, 0x00000021, 0x00000001, 0x0004002B, 0x0000000E,
    0x00000023, 0x00000003, 0x00040020, 0x00000031, 0x00000003, 0x0000000B,
    0x0004003B, 0x00000031, 0x00000033, 0x00000003, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x00050041,
    0x00000010, 0x00000011, 0x0000000D, 0x0000000F, 0x0004003D, 0x00000006,
    0x00000012, 0x00000011, 0x00050085, 0x00000006, 0x00000013, 0x0000000A,
    0x00000012, 0x00050081, 0x00000006, 0x00000014, 0x00000009, 0x00000013,
    0x0004003D, 0x0000000B, 0x0000001E, 0x0000001C, 0x0007004F, 0x0000001D,
    0x0000001F, 0x0000001E, 0x0000001E, 0x00000000, 0x00000001, 0x0004003D,
    0x0000001D, 0x00000022, 0x00000021, 0x00050041, 0x00000010, 0x00000024,
    0x0000001C, 0x00000023, 0x0004003D, 0x00000006, 0x00000025, 0x00000024,
    0x0005008E, 0x0000001D, 0x00000026, 0x00000022, 0x00000025, 0x00050081,
    0x0000001D, 0x00000027, 0x0000001F, 0x00000026, 0x00050041, 0x00000010,
    0x00000028, 0x0000001C, 0x0000000F, 0x0004003D, 0x00000006, 0x00000029,
    0x00000028, 0x00050051, 0x00000006, 0x0000002C, 0x00000027, 0x00000000,
    0x00050051, 0x00000006, 0x0000002D, 0x00000027, 0x00000001, 0x00070050,
    0x0000000B, 0x0000002E, 0x0000002C, 0x0000002D, 0x00000029, 0x00000025,
    0x0005008E, 0x0000000B, 0x00000030, 0x0000002E, 0x00000014, 0x00050041,
    0x00000031, 0x00000032, 0x00000019, 0x0000001B, 0x0003003E, 0x00000032,
    0x00000030, 0x0004003D, 0x0000000B, 0x00000034, 0x0000000D, 0x0003003E,
    0x00000033, 0x00000034, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, of the colour read without perspective, the
/// V3D's host tests' glslc_noperspective_color: each float its ldvary's
/// value and C, not times W, its NON_PERSPECTIVE_FLAGS each float's (since
/// 1.55).
///
/// ```glsl
/// #version 450
/// layout(location = 0) noperspective in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     ocolor = vcolor;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag noperspective_color.frag -o noperspective_color.spv   # 81 words
/// spirv-val --target-env vulkan1.0 noperspective_color.spv   # no output, and 0
/// ```
/// glslc's own output, at -O, the V3D's host tests' glslc_many_ids: the
/// colour through 28 products and sums by constants of their own and a
/// loop of three. 404 ids, 224 uniforms, 460 floats of constants and
/// 257 words, past each table the V3D held before 1.191 (since 1.56).
///
/// ```glsl
/// #version 450
/// layout(location = 0) in vec4 vcolor;
/// layout(location = 0) out vec4 ocolor;
/// void main() {
///     vec4 a = vcolor;
///     a = a * vec4(1.0009765625, 1.001953125, 1.0029296875, 1.00390625) + vec4(-0.00048828125, -0.0009765625, -0.00146484375, -0.001953125);
///     a = a * vec4(1.0048828125, 1.005859375, 1.0068359375, 1.0078125) + vec4(-0.00244140625, -0.0029296875, -0.00341796875, -0.00390625);
///     // ... 28 in all, line k (from 0) of component c the factor
///     // 1 + (4k + c + 1) / 1024 and the term -(4k + c + 1) / 2048
///     for (int i = 0; i < 3; i++) {
///         a = a * 0.5 + vec4(0.25);
///     }
///     ocolor = a;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag many_ids.frag -o many_ids.spv   # 1731 words
/// spirv-val --target-env vulkan1.0 many_ids.spv                # no output, and 0
/// ```
const shipped_many_ids = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000194, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000190, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000190, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000E, 0x3F802000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3F804000, 0x0004002B, 0x00000006, 0x00000010, 0x3F806000,
    0x0004002B, 0x00000006, 0x00000011, 0x3F808000, 0x0007002C, 0x00000007,
    0x00000012, 0x0000000E, 0x0000000F, 0x00000010, 0x00000011, 0x0004002B,
    0x00000006, 0x00000014, 0xBA000000, 0x0004002B, 0x00000006, 0x00000015,
    0xBA800000, 0x0004002B, 0x00000006, 0x00000016, 0xBAC00000, 0x0004002B,
    0x00000006, 0x00000017, 0xBB000000, 0x0007002C, 0x00000007, 0x00000018,
    0x00000014, 0x00000015, 0x00000016, 0x00000017, 0x0004002B, 0x00000006,
    0x0000001B, 0x3F80A000, 0x0004002B, 0x00000006, 0x0000001C, 0x3F80C000,
    0x0004002B, 0x00000006, 0x0000001D, 0x3F80E000, 0x0004002B, 0x00000006,
    0x0000001E, 0x3F810000, 0x0007002C, 0x00000007, 0x0000001F, 0x0000001B,
    0x0000001C, 0x0000001D, 0x0000001E, 0x0004002B, 0x00000006, 0x00000021,
    0xBB200000, 0x0004002B, 0x00000006, 0x00000022, 0xBB400000, 0x0004002B,
    0x00000006, 0x00000023, 0xBB600000, 0x0004002B, 0x00000006, 0x00000024,
    0xBB800000, 0x0007002C, 0x00000007, 0x00000025, 0x00000021, 0x00000022,
    0x00000023, 0x00000024, 0x0004002B, 0x00000006, 0x00000028, 0x3F812000,
    0x0004002B, 0x00000006, 0x00000029, 0x3F814000, 0x0004002B, 0x00000006,
    0x0000002A, 0x3F816000, 0x0004002B, 0x00000006, 0x0000002B, 0x3F818000,
    0x0007002C, 0x00000007, 0x0000002C, 0x00000028, 0x00000029, 0x0000002A,
    0x0000002B, 0x0004002B, 0x00000006, 0x0000002E, 0xBB900000, 0x0004002B,
    0x00000006, 0x0000002F, 0xBBA00000, 0x0004002B, 0x00000006, 0x00000030,
    0xBBB00000, 0x0004002B, 0x00000006, 0x00000031, 0xBBC00000, 0x0007002C,
    0x00000007, 0x00000032, 0x0000002E, 0x0000002F, 0x00000030, 0x00000031,
    0x0004002B, 0x00000006, 0x00000035, 0x3F81A000, 0x0004002B, 0x00000006,
    0x00000036, 0x3F81C000, 0x0004002B, 0x00000006, 0x00000037, 0x3F81E000,
    0x0004002B, 0x00000006, 0x00000038, 0x3F820000, 0x0007002C, 0x00000007,
    0x00000039, 0x00000035, 0x00000036, 0x00000037, 0x00000038, 0x0004002B,
    0x00000006, 0x0000003B, 0xBBD00000, 0x0004002B, 0x00000006, 0x0000003C,
    0xBBE00000, 0x0004002B, 0x00000006, 0x0000003D, 0xBBF00000, 0x0004002B,
    0x00000006, 0x0000003E, 0xBC000000, 0x0007002C, 0x00000007, 0x0000003F,
    0x0000003B, 0x0000003C, 0x0000003D, 0x0000003E, 0x0004002B, 0x00000006,
    0x00000042, 0x3F822000, 0x0004002B, 0x00000006, 0x00000043, 0x3F824000,
    0x0004002B, 0x00000006, 0x00000044, 0x3F826000, 0x0004002B, 0x00000006,
    0x00000045, 0x3F828000, 0x0007002C, 0x00000007, 0x00000046, 0x00000042,
    0x00000043, 0x00000044, 0x00000045, 0x0004002B, 0x00000006, 0x00000048,
    0xBC080000, 0x0004002B, 0x00000006, 0x00000049, 0xBC100000, 0x0004002B,
    0x00000006, 0x0000004A, 0xBC180000, 0x0004002B, 0x00000006, 0x0000004B,
    0xBC200000, 0x0007002C, 0x00000007, 0x0000004C, 0x00000048, 0x00000049,
    0x0000004A, 0x0000004B, 0x0004002B, 0x00000006, 0x0000004F, 0x3F82A000,
    0x0004002B, 0x00000006, 0x00000050, 0x3F82C000, 0x0004002B, 0x00000006,
    0x00000051, 0x3F82E000, 0x0004002B, 0x00000006, 0x00000052, 0x3F830000,
    0x0007002C, 0x00000007, 0x00000053, 0x0000004F, 0x00000050, 0x00000051,
    0x00000052, 0x0004002B, 0x00000006, 0x00000055, 0xBC280000, 0x0004002B,
    0x00000006, 0x00000056, 0xBC300000, 0x0004002B, 0x00000006, 0x00000057,
    0xBC380000, 0x0004002B, 0x00000006, 0x00000058, 0xBC400000, 0x0007002C,
    0x00000007, 0x00000059, 0x00000055, 0x00000056, 0x00000057, 0x00000058,
    0x0004002B, 0x00000006, 0x0000005C, 0x3F832000, 0x0004002B, 0x00000006,
    0x0000005D, 0x3F834000, 0x0004002B, 0x00000006, 0x0000005E, 0x3F836000,
    0x0004002B, 0x00000006, 0x0000005F, 0x3F838000, 0x0007002C, 0x00000007,
    0x00000060, 0x0000005C, 0x0000005D, 0x0000005E, 0x0000005F, 0x0004002B,
    0x00000006, 0x00000062, 0xBC480000, 0x0004002B, 0x00000006, 0x00000063,
    0xBC500000, 0x0004002B, 0x00000006, 0x00000064, 0xBC580000, 0x0004002B,
    0x00000006, 0x00000065, 0xBC600000, 0x0007002C, 0x00000007, 0x00000066,
    0x00000062, 0x00000063, 0x00000064, 0x00000065, 0x0004002B, 0x00000006,
    0x00000069, 0x3F83A000, 0x0004002B, 0x00000006, 0x0000006A, 0x3F83C000,
    0x0004002B, 0x00000006, 0x0000006B, 0x3F83E000, 0x0004002B, 0x00000006,
    0x0000006C, 0x3F840000, 0x0007002C, 0x00000007, 0x0000006D, 0x00000069,
    0x0000006A, 0x0000006B, 0x0000006C, 0x0004002B, 0x00000006, 0x0000006F,
    0xBC680000, 0x0004002B, 0x00000006, 0x00000070, 0xBC700000, 0x0004002B,
    0x00000006, 0x00000071, 0xBC780000, 0x0004002B, 0x00000006, 0x00000072,
    0xBC800000, 0x0007002C, 0x00000007, 0x00000073, 0x0000006F, 0x00000070,
    0x00000071, 0x00000072, 0x0004002B, 0x00000006, 0x00000076, 0x3F842000,
    0x0004002B, 0x00000006, 0x00000077, 0x3F844000, 0x0004002B, 0x00000006,
    0x00000078, 0x3F846000, 0x0004002B, 0x00000006, 0x00000079, 0x3F848000,
    0x0007002C, 0x00000007, 0x0000007A, 0x00000076, 0x00000077, 0x00000078,
    0x00000079, 0x0004002B, 0x00000006, 0x0000007C, 0xBC840000, 0x0004002B,
    0x00000006, 0x0000007D, 0xBC880000, 0x0004002B, 0x00000006, 0x0000007E,
    0xBC8C0000, 0x0004002B, 0x00000006, 0x0000007F, 0xBC900000, 0x0007002C,
    0x00000007, 0x00000080, 0x0000007C, 0x0000007D, 0x0000007E, 0x0000007F,
    0x0004002B, 0x00000006, 0x00000083, 0x3F84A000, 0x0004002B, 0x00000006,
    0x00000084, 0x3F84C000, 0x0004002B, 0x00000006, 0x00000085, 0x3F84E000,
    0x0004002B, 0x00000006, 0x00000086, 0x3F850000, 0x0007002C, 0x00000007,
    0x00000087, 0x00000083, 0x00000084, 0x00000085, 0x00000086, 0x0004002B,
    0x00000006, 0x00000089, 0xBC940000, 0x0004002B, 0x00000006, 0x0000008A,
    0xBC980000, 0x0004002B, 0x00000006, 0x0000008B, 0xBC9C0000, 0x0004002B,
    0x00000006, 0x0000008C, 0xBCA00000, 0x0007002C, 0x00000007, 0x0000008D,
    0x00000089, 0x0000008A, 0x0000008B, 0x0000008C, 0x0004002B, 0x00000006,
    0x00000090, 0x3F852000, 0x0004002B, 0x00000006, 0x00000091, 0x3F854000,
    0x0004002B, 0x00000006, 0x00000092, 0x3F856000, 0x0004002B, 0x00000006,
    0x00000093, 0x3F858000, 0x0007002C, 0x00000007, 0x00000094, 0x00000090,
    0x00000091, 0x00000092, 0x00000093, 0x0004002B, 0x00000006, 0x00000096,
    0xBCA40000, 0x0004002B, 0x00000006, 0x00000097, 0xBCA80000, 0x0004002B,
    0x00000006, 0x00000098, 0xBCAC0000, 0x0004002B, 0x00000006, 0x00000099,
    0xBCB00000, 0x0007002C, 0x00000007, 0x0000009A, 0x00000096, 0x00000097,
    0x00000098, 0x00000099, 0x0004002B, 0x00000006, 0x0000009D, 0x3F85A000,
    0x0004002B, 0x00000006, 0x0000009E, 0x3F85C000, 0x0004002B, 0x00000006,
    0x0000009F, 0x3F85E000, 0x0004002B, 0x00000006, 0x000000A0, 0x3F860000,
    0x0007002C, 0x00000007, 0x000000A1, 0x0000009D, 0x0000009E, 0x0000009F,
    0x000000A0, 0x0004002B, 0x00000006, 0x000000A3, 0xBCB40000, 0x0004002B,
    0x00000006, 0x000000A4, 0xBCB80000, 0x0004002B, 0x00000006, 0x000000A5,
    0xBCBC0000, 0x0004002B, 0x00000006, 0x000000A6, 0xBCC00000, 0x0007002C,
    0x00000007, 0x000000A7, 0x000000A3, 0x000000A4, 0x000000A5, 0x000000A6,
    0x0004002B, 0x00000006, 0x000000AA, 0x3F862000, 0x0004002B, 0x00000006,
    0x000000AB, 0x3F864000, 0x0004002B, 0x00000006, 0x000000AC, 0x3F866000,
    0x0004002B, 0x00000006, 0x000000AD, 0x3F868000, 0x0007002C, 0x00000007,
    0x000000AE, 0x000000AA, 0x000000AB, 0x000000AC, 0x000000AD, 0x0004002B,
    0x00000006, 0x000000B0, 0xBCC40000, 0x0004002B, 0x00000006, 0x000000B1,
    0xBCC80000, 0x0004002B, 0x00000006, 0x000000B2, 0xBCCC0000, 0x0004002B,
    0x00000006, 0x000000B3, 0xBCD00000, 0x0007002C, 0x00000007, 0x000000B4,
    0x000000B0, 0x000000B1, 0x000000B2, 0x000000B3, 0x0004002B, 0x00000006,
    0x000000B7, 0x3F86A000, 0x0004002B, 0x00000006, 0x000000B8, 0x3F86C000,
    0x0004002B, 0x00000006, 0x000000B9, 0x3F86E000, 0x0004002B, 0x00000006,
    0x000000BA, 0x3F870000, 0x0007002C, 0x00000007, 0x000000BB, 0x000000B7,
    0x000000B8, 0x000000B9, 0x000000BA, 0x0004002B, 0x00000006, 0x000000BD,
    0xBCD40000, 0x0004002B, 0x00000006, 0x000000BE, 0xBCD80000, 0x0004002B,
    0x00000006, 0x000000BF, 0xBCDC0000, 0x0004002B, 0x00000006, 0x000000C0,
    0xBCE00000, 0x0007002C, 0x00000007, 0x000000C1, 0x000000BD, 0x000000BE,
    0x000000BF, 0x000000C0, 0x0004002B, 0x00000006, 0x000000C4, 0x3F872000,
    0x0004002B, 0x00000006, 0x000000C5, 0x3F874000, 0x0004002B, 0x00000006,
    0x000000C6, 0x3F876000, 0x0004002B, 0x00000006, 0x000000C7, 0x3F878000,
    0x0007002C, 0x00000007, 0x000000C8, 0x000000C4, 0x000000C5, 0x000000C6,
    0x000000C7, 0x0004002B, 0x00000006, 0x000000CA, 0xBCE40000, 0x0004002B,
    0x00000006, 0x000000CB, 0xBCE80000, 0x0004002B, 0x00000006, 0x000000CC,
    0xBCEC0000, 0x0004002B, 0x00000006, 0x000000CD, 0xBCF00000, 0x0007002C,
    0x00000007, 0x000000CE, 0x000000CA, 0x000000CB, 0x000000CC, 0x000000CD,
    0x0004002B, 0x00000006, 0x000000D1, 0x3F87A000, 0x0004002B, 0x00000006,
    0x000000D2, 0x3F87C000, 0x0004002B, 0x00000006, 0x000000D3, 0x3F87E000,
    0x0004002B, 0x00000006, 0x000000D4, 0x3F880000, 0x0007002C, 0x00000007,
    0x000000D5, 0x000000D1, 0x000000D2, 0x000000D3, 0x000000D4, 0x0004002B,
    0x00000006, 0x000000D7, 0xBCF40000, 0x0004002B, 0x00000006, 0x000000D8,
    0xBCF80000, 0x0004002B, 0x00000006, 0x000000D9, 0xBCFC0000, 0x0004002B,
    0x00000006, 0x000000DA, 0xBD000000, 0x0007002C, 0x00000007, 0x000000DB,
    0x000000D7, 0x000000D8, 0x000000D9, 0x000000DA, 0x0004002B, 0x00000006,
    0x000000DE, 0x3F882000, 0x0004002B, 0x00000006, 0x000000DF, 0x3F884000,
    0x0004002B, 0x00000006, 0x000000E0, 0x3F886000, 0x0004002B, 0x00000006,
    0x000000E1, 0x3F888000, 0x0007002C, 0x00000007, 0x000000E2, 0x000000DE,
    0x000000DF, 0x000000E0, 0x000000E1, 0x0004002B, 0x00000006, 0x000000E4,
    0xBD020000, 0x0004002B, 0x00000006, 0x000000E5, 0xBD040000, 0x0004002B,
    0x00000006, 0x000000E6, 0xBD060000, 0x0004002B, 0x00000006, 0x000000E7,
    0xBD080000, 0x0007002C, 0x00000007, 0x000000E8, 0x000000E4, 0x000000E5,
    0x000000E6, 0x000000E7, 0x0004002B, 0x00000006, 0x000000EB, 0x3F88A000,
    0x0004002B, 0x00000006, 0x000000EC, 0x3F88C000, 0x0004002B, 0x00000006,
    0x000000ED, 0x3F88E000, 0x0004002B, 0x00000006, 0x000000EE, 0x3F890000,
    0x0007002C, 0x00000007, 0x000000EF, 0x000000EB, 0x000000EC, 0x000000ED,
    0x000000EE, 0x0004002B, 0x00000006, 0x000000F1, 0xBD0A0000, 0x0004002B,
    0x00000006, 0x000000F2, 0xBD0C0000, 0x0004002B, 0x00000006, 0x000000F3,
    0xBD0E0000, 0x0004002B, 0x00000006, 0x000000F4, 0xBD100000, 0x0007002C,
    0x00000007, 0x000000F5, 0x000000F1, 0x000000F2, 0x000000F3, 0x000000F4,
    0x0004002B, 0x00000006, 0x000000F8, 0x3F892000, 0x0004002B, 0x00000006,
    0x000000F9, 0x3F894000, 0x0004002B, 0x00000006, 0x000000FA, 0x3F896000,
    0x0004002B, 0x00000006, 0x000000FB, 0x3F898000, 0x0007002C, 0x00000007,
    0x000000FC, 0x000000F8, 0x000000F9, 0x000000FA, 0x000000FB, 0x0004002B,
    0x00000006, 0x000000FE, 0xBD120000, 0x0004002B, 0x00000006, 0x000000FF,
    0xBD140000, 0x0004002B, 0x00000006, 0x00000100, 0xBD160000, 0x0004002B,
    0x00000006, 0x00000101, 0xBD180000, 0x0007002C, 0x00000007, 0x00000102,
    0x000000FE, 0x000000FF, 0x00000100, 0x00000101, 0x0004002B, 0x00000006,
    0x00000105, 0x3F89A000, 0x0004002B, 0x00000006, 0x00000106, 0x3F89C000,
    0x0004002B, 0x00000006, 0x00000107, 0x3F89E000, 0x0004002B, 0x00000006,
    0x00000108, 0x3F8A0000, 0x0007002C, 0x00000007, 0x00000109, 0x00000105,
    0x00000106, 0x00000107, 0x00000108, 0x0004002B, 0x00000006, 0x0000010B,
    0xBD1A0000, 0x0004002B, 0x00000006, 0x0000010C, 0xBD1C0000, 0x0004002B,
    0x00000006, 0x0000010D, 0xBD1E0000, 0x0004002B, 0x00000006, 0x0000010E,
    0xBD200000, 0x0007002C, 0x00000007, 0x0000010F, 0x0000010B, 0x0000010C,
    0x0000010D, 0x0000010E, 0x0004002B, 0x00000006, 0x00000112, 0x3F8A2000,
    0x0004002B, 0x00000006, 0x00000113, 0x3F8A4000, 0x0004002B, 0x00000006,
    0x00000114, 0x3F8A6000, 0x0004002B, 0x00000006, 0x00000115, 0x3F8A8000,
    0x0007002C, 0x00000007, 0x00000116, 0x00000112, 0x00000113, 0x00000114,
    0x00000115, 0x0004002B, 0x00000006, 0x00000118, 0xBD220000, 0x0004002B,
    0x00000006, 0x00000119, 0xBD240000, 0x0004002B, 0x00000006, 0x0000011A,
    0xBD260000, 0x0004002B, 0x00000006, 0x0000011B, 0xBD280000, 0x0007002C,
    0x00000007, 0x0000011C, 0x00000118, 0x00000119, 0x0000011A, 0x0000011B,
    0x0004002B, 0x00000006, 0x0000011F, 0x3F8AA000, 0x0004002B, 0x00000006,
    0x00000120, 0x3F8AC000, 0x0004002B, 0x00000006, 0x00000121, 0x3F8AE000,
    0x0004002B, 0x00000006, 0x00000122, 0x3F8B0000, 0x0007002C, 0x00000007,
    0x00000123, 0x0000011F, 0x00000120, 0x00000121, 0x00000122, 0x0004002B,
    0x00000006, 0x00000125, 0xBD2A0000, 0x0004002B, 0x00000006, 0x00000126,
    0xBD2C0000, 0x0004002B, 0x00000006, 0x00000127, 0xBD2E0000, 0x0004002B,
    0x00000006, 0x00000128, 0xBD300000, 0x0007002C, 0x00000007, 0x00000129,
    0x00000125, 0x00000126, 0x00000127, 0x00000128, 0x0004002B, 0x00000006,
    0x0000012C, 0x3F8B2000, 0x0004002B, 0x00000006, 0x0000012D, 0x3F8B4000,
    0x0004002B, 0x00000006, 0x0000012E, 0x3F8B6000, 0x0004002B, 0x00000006,
    0x0000012F, 0x3F8B8000, 0x0007002C, 0x00000007, 0x00000130, 0x0000012C,
    0x0000012D, 0x0000012E, 0x0000012F, 0x0004002B, 0x00000006, 0x00000132,
    0xBD320000, 0x0004002B, 0x00000006, 0x00000133, 0xBD340000, 0x0004002B,
    0x00000006, 0x00000134, 0xBD360000, 0x0004002B, 0x00000006, 0x00000135,
    0xBD380000, 0x0007002C, 0x00000007, 0x00000136, 0x00000132, 0x00000133,
    0x00000134, 0x00000135, 0x0004002B, 0x00000006, 0x00000139, 0x3F8BA000,
    0x0004002B, 0x00000006, 0x0000013A, 0x3F8BC000, 0x0004002B, 0x00000006,
    0x0000013B, 0x3F8BE000, 0x0004002B, 0x00000006, 0x0000013C, 0x3F8C0000,
    0x0007002C, 0x00000007, 0x0000013D, 0x00000139, 0x0000013A, 0x0000013B,
    0x0000013C, 0x0004002B, 0x00000006, 0x0000013F, 0xBD3A0000, 0x0004002B,
    0x00000006, 0x00000140, 0xBD3C0000, 0x0004002B, 0x00000006, 0x00000141,
    0xBD3E0000, 0x0004002B, 0x00000006, 0x00000142, 0xBD400000, 0x0007002C,
    0x00000007, 0x00000143, 0x0000013F, 0x00000140, 0x00000141, 0x00000142,
    0x0004002B, 0x00000006, 0x00000146, 0x3F8C2000, 0x0004002B, 0x00000006,
    0x00000147, 0x3F8C4000, 0x0004002B, 0x00000006, 0x00000148, 0x3F8C6000,
    0x0004002B, 0x00000006, 0x00000149, 0x3F8C8000, 0x0007002C, 0x00000007,
    0x0000014A, 0x00000146, 0x00000147, 0x00000148, 0x00000149, 0x0004002B,
    0x00000006, 0x0000014C, 0xBD420000, 0x0004002B, 0x00000006, 0x0000014D,
    0xBD440000, 0x0004002B, 0x00000006, 0x0000014E, 0xBD460000, 0x0004002B,
    0x00000006, 0x0000014F, 0xBD480000, 0x0007002C, 0x00000007, 0x00000150,
    0x0000014C, 0x0000014D, 0x0000014E, 0x0000014F, 0x0004002B, 0x00000006,
    0x00000153, 0x3F8CA000, 0x0004002B, 0x00000006, 0x00000154, 0x3F8CC000,
    0x0004002B, 0x00000006, 0x00000155, 0x3F8CE000, 0x0004002B, 0x00000006,
    0x00000156, 0x3F8D0000, 0x0007002C, 0x00000007, 0x00000157, 0x00000153,
    0x00000154, 0x00000155, 0x00000156, 0x0004002B, 0x00000006, 0x00000159,
    0xBD4A0000, 0x0004002B, 0x00000006, 0x0000015A, 0xBD4C0000, 0x0004002B,
    0x00000006, 0x0000015B, 0xBD4E0000, 0x0004002B, 0x00000006, 0x0000015C,
    0xBD500000, 0x0007002C, 0x00000007, 0x0000015D, 0x00000159, 0x0000015A,
    0x0000015B, 0x0000015C, 0x0004002B, 0x00000006, 0x00000160, 0x3F8D2000,
    0x0004002B, 0x00000006, 0x00000161, 0x3F8D4000, 0x0004002B, 0x00000006,
    0x00000162, 0x3F8D6000, 0x0004002B, 0x00000006, 0x00000163, 0x3F8D8000,
    0x0007002C, 0x00000007, 0x00000164, 0x00000160, 0x00000161, 0x00000162,
    0x00000163, 0x0004002B, 0x00000006, 0x00000166, 0xBD520000, 0x0004002B,
    0x00000006, 0x00000167, 0xBD540000, 0x0004002B, 0x00000006, 0x00000168,
    0xBD560000, 0x0004002B, 0x00000006, 0x00000169, 0xBD580000, 0x0007002C,
    0x00000007, 0x0000016A, 0x00000166, 0x00000167, 0x00000168, 0x00000169,
    0x0004002B, 0x00000006, 0x0000016D, 0x3F8DA000, 0x0004002B, 0x00000006,
    0x0000016E, 0x3F8DC000, 0x0004002B, 0x00000006, 0x0000016F, 0x3F8DE000,
    0x0004002B, 0x00000006, 0x00000170, 0x3F8E0000, 0x0007002C, 0x00000007,
    0x00000171, 0x0000016D, 0x0000016E, 0x0000016F, 0x00000170, 0x0004002B,
    0x00000006, 0x00000173, 0xBD5A0000, 0x0004002B, 0x00000006, 0x00000174,
    0xBD5C0000, 0x0004002B, 0x00000006, 0x00000175, 0xBD5E0000, 0x0004002B,
    0x00000006, 0x00000176, 0xBD600000, 0x0007002C, 0x00000007, 0x00000177,
    0x00000173, 0x00000174, 0x00000175, 0x00000176, 0x00040015, 0x00000179,
    0x00000020, 0x00000001, 0x0004002B, 0x00000179, 0x0000017C, 0x00000000,
    0x0004002B, 0x00000179, 0x00000183, 0x00000003, 0x00020014, 0x00000184,
    0x0004002B, 0x00000006, 0x00000187, 0x3F000000, 0x0004002B, 0x00000006,
    0x00000189, 0x3E800000, 0x0007002C, 0x00000007, 0x0000018A, 0x00000189,
    0x00000189, 0x00000189, 0x00000189, 0x0004002B, 0x00000179, 0x0000018D,
    0x00000001, 0x00040020, 0x0000018F, 0x00000003, 0x00000007, 0x0004003B,
    0x0000018F, 0x00000190, 0x00000003, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x0000000C, 0x0000000B, 0x00050085, 0x00000007, 0x00000013, 0x0000000C,
    0x00000012, 0x00050081, 0x00000007, 0x00000019, 0x00000013, 0x00000018,
    0x00050085, 0x00000007, 0x00000020, 0x00000019, 0x0000001F, 0x00050081,
    0x00000007, 0x00000026, 0x00000020, 0x00000025, 0x00050085, 0x00000007,
    0x0000002D, 0x00000026, 0x0000002C, 0x00050081, 0x00000007, 0x00000033,
    0x0000002D, 0x00000032, 0x00050085, 0x00000007, 0x0000003A, 0x00000033,
    0x00000039, 0x00050081, 0x00000007, 0x00000040, 0x0000003A, 0x0000003F,
    0x00050085, 0x00000007, 0x00000047, 0x00000040, 0x00000046, 0x00050081,
    0x00000007, 0x0000004D, 0x00000047, 0x0000004C, 0x00050085, 0x00000007,
    0x00000054, 0x0000004D, 0x00000053, 0x00050081, 0x00000007, 0x0000005A,
    0x00000054, 0x00000059, 0x00050085, 0x00000007, 0x00000061, 0x0000005A,
    0x00000060, 0x00050081, 0x00000007, 0x00000067, 0x00000061, 0x00000066,
    0x00050085, 0x00000007, 0x0000006E, 0x00000067, 0x0000006D, 0x00050081,
    0x00000007, 0x00000074, 0x0000006E, 0x00000073, 0x00050085, 0x00000007,
    0x0000007B, 0x00000074, 0x0000007A, 0x00050081, 0x00000007, 0x00000081,
    0x0000007B, 0x00000080, 0x00050085, 0x00000007, 0x00000088, 0x00000081,
    0x00000087, 0x00050081, 0x00000007, 0x0000008E, 0x00000088, 0x0000008D,
    0x00050085, 0x00000007, 0x00000095, 0x0000008E, 0x00000094, 0x00050081,
    0x00000007, 0x0000009B, 0x00000095, 0x0000009A, 0x00050085, 0x00000007,
    0x000000A2, 0x0000009B, 0x000000A1, 0x00050081, 0x00000007, 0x000000A8,
    0x000000A2, 0x000000A7, 0x00050085, 0x00000007, 0x000000AF, 0x000000A8,
    0x000000AE, 0x00050081, 0x00000007, 0x000000B5, 0x000000AF, 0x000000B4,
    0x00050085, 0x00000007, 0x000000BC, 0x000000B5, 0x000000BB, 0x00050081,
    0x00000007, 0x000000C2, 0x000000BC, 0x000000C1, 0x00050085, 0x00000007,
    0x000000C9, 0x000000C2, 0x000000C8, 0x00050081, 0x00000007, 0x000000CF,
    0x000000C9, 0x000000CE, 0x00050085, 0x00000007, 0x000000D6, 0x000000CF,
    0x000000D5, 0x00050081, 0x00000007, 0x000000DC, 0x000000D6, 0x000000DB,
    0x00050085, 0x00000007, 0x000000E3, 0x000000DC, 0x000000E2, 0x00050081,
    0x00000007, 0x000000E9, 0x000000E3, 0x000000E8, 0x00050085, 0x00000007,
    0x000000F0, 0x000000E9, 0x000000EF, 0x00050081, 0x00000007, 0x000000F6,
    0x000000F0, 0x000000F5, 0x00050085, 0x00000007, 0x000000FD, 0x000000F6,
    0x000000FC, 0x00050081, 0x00000007, 0x00000103, 0x000000FD, 0x00000102,
    0x00050085, 0x00000007, 0x0000010A, 0x00000103, 0x00000109, 0x00050081,
    0x00000007, 0x00000110, 0x0000010A, 0x0000010F, 0x00050085, 0x00000007,
    0x00000117, 0x00000110, 0x00000116, 0x00050081, 0x00000007, 0x0000011D,
    0x00000117, 0x0000011C, 0x00050085, 0x00000007, 0x00000124, 0x0000011D,
    0x00000123, 0x00050081, 0x00000007, 0x0000012A, 0x00000124, 0x00000129,
    0x00050085, 0x00000007, 0x00000131, 0x0000012A, 0x00000130, 0x00050081,
    0x00000007, 0x00000137, 0x00000131, 0x00000136, 0x00050085, 0x00000007,
    0x0000013E, 0x00000137, 0x0000013D, 0x00050081, 0x00000007, 0x00000144,
    0x0000013E, 0x00000143, 0x00050085, 0x00000007, 0x0000014B, 0x00000144,
    0x0000014A, 0x00050081, 0x00000007, 0x00000151, 0x0000014B, 0x00000150,
    0x00050085, 0x00000007, 0x00000158, 0x00000151, 0x00000157, 0x00050081,
    0x00000007, 0x0000015E, 0x00000158, 0x0000015D, 0x00050085, 0x00000007,
    0x00000165, 0x0000015E, 0x00000164, 0x00050081, 0x00000007, 0x0000016B,
    0x00000165, 0x0000016A, 0x00050085, 0x00000007, 0x00000172, 0x0000016B,
    0x00000171, 0x00050081, 0x00000007, 0x00000178, 0x00000172, 0x00000177,
    0x000200F9, 0x0000017D, 0x000200F8, 0x0000017D, 0x000700F5, 0x00000007,
    0x00000193, 0x00000178, 0x00000005, 0x0000018B, 0x0000017E, 0x000700F5,
    0x00000179, 0x00000192, 0x0000017C, 0x00000005, 0x0000018E, 0x0000017E,
    0x000500B1, 0x00000184, 0x00000185, 0x00000192, 0x00000183, 0x000400F6,
    0x0000017F, 0x0000017E, 0x00000000, 0x000400FA, 0x00000185, 0x0000017E,
    0x0000017F, 0x000200F8, 0x0000017E, 0x0005008E, 0x00000007, 0x00000188,
    0x00000193, 0x00000187, 0x00050081, 0x00000007, 0x0000018B, 0x00000188,
    0x0000018A, 0x00050080, 0x00000179, 0x0000018E, 0x00000192, 0x0000018D,
    0x000200F9, 0x0000017D, 0x000200F8, 0x0000017F, 0x0003003E, 0x00000190,
    0x00000193, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_vertex_index:
/// the place moved by gl_InstanceIndex, and the colour's red
/// gl_VertexIndex's (since 1.57).
///
/// ```glsl
/// #version 450
/// // The place moved by the instance, and the colour's red the vertex's
/// // number: gl_InstanceIndex and gl_VertexIndex (facet 1.192).
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 0) out vec4 color;
/// void main() {
///     float i = float(gl_InstanceIndex);
///     gl_Position = vec4(p.x + i * 0.25 - 0.25, p.y + i * 0.125 - 0.125, p.z, p.w);
///     color = vec4(float(gl_VertexIndex) * 0.125 + 0.0625, c.g, i * 0.25, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert vertex_index.vert -o vertex_index.spv   # 315 words
/// spirv-val --target-env vulkan1.0 vertex_index.spv   # no output, and 0
/// ```
const shipped_vertex_index = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000003F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000B000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000014, 0x00000017,
    0x00000031, 0x00000032, 0x00000038, 0x00040047, 0x0000000B, 0x0000000B,
    0x0000002B, 0x00030047, 0x00000012, 0x00000002, 0x00050048, 0x00000012,
    0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x00000012, 0x00000001,
    0x0000000B, 0x00000001, 0x00050048, 0x00000012, 0x00000002, 0x0000000B,
    0x00000003, 0x00050048, 0x00000012, 0x00000003, 0x0000000B, 0x00000004,
    0x00040047, 0x00000017, 0x0000001E, 0x00000000, 0x00040047, 0x00000031,
    0x0000001E, 0x00000000, 0x00040047, 0x00000032, 0x0000000B, 0x0000002A,
    0x00040047, 0x00000038, 0x0000001E, 0x00000001, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040015, 0x00000009, 0x00000020, 0x00000001, 0x00040020, 0x0000000A,
    0x00000001, 0x00000009, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x00040017, 0x0000000E, 0x00000006, 0x00000004, 0x00040015, 0x0000000F,
    0x00000020, 0x00000000, 0x0004002B, 0x0000000F, 0x00000010, 0x00000001,
    0x0004001C, 0x00000011, 0x00000006, 0x00000010, 0x0006001E, 0x00000012,
    0x0000000E, 0x00000006, 0x00000011, 0x00000011, 0x00040020, 0x00000013,
    0x00000003, 0x00000012, 0x0004003B, 0x00000013, 0x00000014, 0x00000003,
    0x0004002B, 0x00000009, 0x00000015, 0x00000000, 0x00040020, 0x00000016,
    0x00000001, 0x0000000E, 0x0004003B, 0x00000016, 0x00000017, 0x00000001,
    0x0004002B, 0x0000000F, 0x00000018, 0x00000000, 0x00040020, 0x00000019,
    0x00000001, 0x00000006, 0x0004002B, 0x00000006, 0x0000001D, 0x3E800000,
    0x0004002B, 0x00000006, 0x00000024, 0x3E000000, 0x0004002B, 0x0000000F,
    0x00000028, 0x00000002, 0x0004002B, 0x0000000F, 0x0000002B, 0x00000003,
    0x00040020, 0x0000002F, 0x00000003, 0x0000000E, 0x0004003B, 0x0000002F,
    0x00000031, 0x00000003, 0x0004003B, 0x0000000A, 0x00000032, 0x00000001,
    0x0004002B, 0x00000006, 0x00000036, 0x3D800000, 0x0004003B, 0x00000016,
    0x00000038, 0x00000001, 0x0004002B, 0x00000006, 0x0000003D, 0x3F800000,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x00000009, 0x0000000C, 0x0000000B, 0x0004006F,
    0x00000006, 0x0000000D, 0x0000000C, 0x00050041, 0x00000019, 0x0000001A,
    0x00000017, 0x00000018, 0x0004003D, 0x00000006, 0x0000001B, 0x0000001A,
    0x00050085, 0x00000006, 0x0000001E, 0x0000000D, 0x0000001D, 0x00050081,
    0x00000006, 0x0000001F, 0x0000001B, 0x0000001E, 0x00050083, 0x00000006,
    0x00000020, 0x0000001F, 0x0000001D, 0x00050041, 0x00000019, 0x00000021,
    0x00000017, 0x00000010, 0x0004003D, 0x00000006, 0x00000022, 0x00000021,
    0x00050085, 0x00000006, 0x00000025, 0x0000000D, 0x00000024, 0x00050081,
    0x00000006, 0x00000026, 0x00000022, 0x00000025, 0x00050083, 0x00000006,
    0x00000027, 0x00000026, 0x00000024, 0x00050041, 0x00000019, 0x00000029,
    0x00000017, 0x00000028, 0x0004003D, 0x00000006, 0x0000002A, 0x00000029,
    0x00050041, 0x00000019, 0x0000002C, 0x00000017, 0x0000002B, 0x0004003D,
    0x00000006, 0x0000002D, 0x0000002C, 0x00070050, 0x0000000E, 0x0000002E,
    0x00000020, 0x00000027, 0x0000002A, 0x0000002D, 0x00050041, 0x0000002F,
    0x00000030, 0x00000014, 0x00000015, 0x0003003E, 0x00000030, 0x0000002E,
    0x0004003D, 0x00000009, 0x00000033, 0x00000032, 0x0004006F, 0x00000006,
    0x00000034, 0x00000033, 0x00050085, 0x00000006, 0x00000035, 0x00000034,
    0x00000024, 0x00050081, 0x00000006, 0x00000037, 0x00000035, 0x00000036,
    0x00050041, 0x00000019, 0x00000039, 0x00000038, 0x00000010, 0x0004003D,
    0x00000006, 0x0000003A, 0x00000039, 0x00070050, 0x0000000E, 0x0000003E,
    0x00000037, 0x0000003A, 0x0000001E, 0x0000003D, 0x0003003E, 0x00000031,
    0x0000003E, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_index_place:
/// the place made of the colour and gl_VertexIndex, and the colour of
/// the place, which the coordinate program does not read: GFXH-1602's
/// row (since 1.57).
///
/// ```glsl
/// #version 450
/// // The colour made of location 0 and the place of location 1 and the
/// // vertex's number: the coordinate program reads gl_VertexIndex and not its
/// // first attribute (GFXH-1602; facet 1.192).
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 0) out vec4 color;
/// void main() {
///     gl_Position = vec4(c.r - c.g + float(gl_VertexIndex) * 0.0625 - 0.25, c.b - c.g * 0.5, 0.5, 1.0);
///     color = vec4(p.x * 0.5 + 0.5, p.y * 0.5 + 0.5, 0.25, 1.0);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert index_place.vert -o index_place.spv   # 304 words
/// spirv-val --target-env vulkan1.0 index_place.spv   # no output, and 0
/// ```
const shipped_index_place = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000039, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x0000001A,
    0x0000002E, 0x0000002F, 0x00030047, 0x0000000B, 0x00000002, 0x00050048,
    0x0000000B, 0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x0000000B,
    0x00000001, 0x0000000B, 0x00000001, 0x00050048, 0x0000000B, 0x00000002,
    0x0000000B, 0x00000003, 0x00050048, 0x0000000B, 0x00000003, 0x0000000B,
    0x00000004, 0x00040047, 0x00000011, 0x0000001E, 0x00000001, 0x00040047,
    0x0000001A, 0x0000000B, 0x0000002A, 0x00040047, 0x0000002E, 0x0000001E,
    0x00000000, 0x00040047, 0x0000002F, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040015,
    0x00000008, 0x00000020, 0x00000000, 0x0004002B, 0x00000008, 0x00000009,
    0x00000001, 0x0004001C, 0x0000000A, 0x00000006, 0x00000009, 0x0006001E,
    0x0000000B, 0x00000007, 0x00000006, 0x0000000A, 0x0000000A, 0x00040020,
    0x0000000C, 0x00000003, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D,
    0x00000003, 0x00040015, 0x0000000E, 0x00000020, 0x00000001, 0x0004002B,
    0x0000000E, 0x0000000F, 0x00000000, 0x00040020, 0x00000010, 0x00000001,
    0x00000007, 0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x0004002B,
    0x00000008, 0x00000012, 0x00000000, 0x00040020, 0x00000013, 0x00000001,
    0x00000006, 0x00040020, 0x00000019, 0x00000001, 0x0000000E, 0x0004003B,
    0x00000019, 0x0000001A, 0x00000001, 0x0004002B, 0x00000006, 0x0000001D,
    0x3D800000, 0x0004002B, 0x00000006, 0x00000020, 0x3E800000, 0x0004002B,
    0x00000008, 0x00000022, 0x00000002, 0x0004002B, 0x00000006, 0x00000027,
    0x3F000000, 0x0004002B, 0x00000006, 0x0000002A, 0x3F800000, 0x00040020,
    0x0000002C, 0x00000003, 0x00000007, 0x0004003B, 0x0000002C, 0x0000002E,
    0x00000003, 0x0004003B, 0x00000010, 0x0000002F, 0x00000001, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x00050041, 0x00000013, 0x00000014, 0x00000011, 0x00000012, 0x0004003D,
    0x00000006, 0x00000015, 0x00000014, 0x00050041, 0x00000013, 0x00000016,
    0x00000011, 0x00000009, 0x0004003D, 0x00000006, 0x00000017, 0x00000016,
    0x00050083, 0x00000006, 0x00000018, 0x00000015, 0x00000017, 0x0004003D,
    0x0000000E, 0x0000001B, 0x0000001A, 0x0004006F, 0x00000006, 0x0000001C,
    0x0000001B, 0x00050085, 0x00000006, 0x0000001E, 0x0000001C, 0x0000001D,
    0x00050081, 0x00000006, 0x0000001F, 0x00000018, 0x0000001E, 0x00050083,
    0x00000006, 0x00000021, 0x0000001F, 0x00000020, 0x00050041, 0x00000013,
    0x00000023, 0x00000011, 0x00000022, 0x0004003D, 0x00000006, 0x00000024,
    0x00000023, 0x00050085, 0x00000006, 0x00000028, 0x00000017, 0x00000027,
    0x00050083, 0x00000006, 0x00000029, 0x00000024, 0x00000028, 0x00070050,
    0x00000007, 0x0000002B, 0x00000021, 0x00000029, 0x00000027, 0x0000002A,
    0x00050041, 0x0000002C, 0x0000002D, 0x0000000D, 0x0000000F, 0x0003003E,
    0x0000002D, 0x0000002B, 0x00050041, 0x00000013, 0x00000030, 0x0000002F,
    0x00000012, 0x0004003D, 0x00000006, 0x00000031, 0x00000030, 0x00050085,
    0x00000006, 0x00000032, 0x00000031, 0x00000027, 0x00050081, 0x00000006,
    0x00000033, 0x00000032, 0x00000027, 0x00050041, 0x00000013, 0x00000034,
    0x0000002F, 0x00000009, 0x0004003D, 0x00000006, 0x00000035, 0x00000034,
    0x00050085, 0x00000006, 0x00000036, 0x00000035, 0x00000027, 0x00050081,
    0x00000006, 0x00000037, 0x00000036, 0x00000027, 0x00070050, 0x00000007,
    0x00000038, 0x00000033, 0x00000037, 0x00000020, 0x0000002A, 0x0003003E,
    0x0000002E, 0x00000038, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_point_size:
/// `vertex_as_it_is` with gl_PointSize the colour's alpha times 8, which
/// the V3D stores in the VPM's row after 1/Wc, the varyings a row later,
/// and a triangle does not read (since 1.58).
///
/// ```glsl
/// #version 450
/// // glslc_vertex_as_it_is with a point size of the colour's alpha: the VPM's
/// // row after 1/Wc and the record's bit 0, as v3dv has them for any vertex
/// // shader that writes gl_PointSize (facet 1.193).
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) out vec4 vcolor;
/// void main() {
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
///     gl_PointSize = c.a * 8.0;
///     vcolor = c;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert point_size.vert -o point_size.spv   # 273 words
/// spirv-val --target-env vulkan1.0 point_size.spv   # no output, and 0
/// ```
const shipped_point_size = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000032, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x00000016,
    0x00000029, 0x00000030, 0x00030047, 0x0000000B, 0x00000002, 0x00050048,
    0x0000000B, 0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x0000000B,
    0x00000001, 0x0000000B, 0x00000001, 0x00050048, 0x0000000B, 0x00000002,
    0x0000000B, 0x00000003, 0x00050048, 0x0000000B, 0x00000003, 0x0000000B,
    0x00000004, 0x00040047, 0x00000011, 0x0000001E, 0x00000000, 0x00040047,
    0x00000016, 0x0000001E, 0x00000003, 0x00040047, 0x00000029, 0x0000001E,
    0x00000001, 0x00040047, 0x00000030, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040015,
    0x00000008, 0x00000020, 0x00000000, 0x0004002B, 0x00000008, 0x00000009,
    0x00000001, 0x0004001C, 0x0000000A, 0x00000006, 0x00000009, 0x0006001E,
    0x0000000B, 0x00000007, 0x00000006, 0x0000000A, 0x0000000A, 0x00040020,
    0x0000000C, 0x00000003, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D,
    0x00000003, 0x00040015, 0x0000000E, 0x00000020, 0x00000001, 0x0004002B,
    0x0000000E, 0x0000000F, 0x00000000, 0x00040020, 0x00000010, 0x00000001,
    0x00000007, 0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040017,
    0x00000012, 0x00000006, 0x00000002, 0x00040020, 0x00000015, 0x00000001,
    0x00000012, 0x0004003B, 0x00000015, 0x00000016, 0x00000001, 0x0004002B,
    0x00000008, 0x00000018, 0x00000003, 0x00040020, 0x00000019, 0x00000001,
    0x00000006, 0x0004002B, 0x00000008, 0x0000001E, 0x00000002, 0x00040020,
    0x00000026, 0x00000003, 0x00000007, 0x0004002B, 0x0000000E, 0x00000028,
    0x00000001, 0x0004003B, 0x00000010, 0x00000029, 0x00000001, 0x0004002B,
    0x00000006, 0x0000002C, 0x41000000, 0x00040020, 0x0000002E, 0x00000003,
    0x00000006, 0x0004003B, 0x00000026, 0x00000030, 0x00000003, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x00000007, 0x00000013, 0x00000011, 0x0007004F, 0x00000012,
    0x00000014, 0x00000013, 0x00000013, 0x00000000, 0x00000001, 0x0004003D,
    0x00000012, 0x00000017, 0x00000016, 0x00050041, 0x00000019, 0x0000001A,
    0x00000011, 0x00000018, 0x0004003D, 0x00000006, 0x0000001B, 0x0000001A,
    0x0005008E, 0x00000012, 0x0000001C, 0x00000017, 0x0000001B, 0x00050081,
    0x00000012, 0x0000001D, 0x00000014, 0x0000001C, 0x00050041, 0x00000019,
    0x0000001F, 0x00000011, 0x0000001E, 0x0004003D, 0x00000006, 0x00000020,
    0x0000001F, 0x00050051, 0x00000006, 0x00000023, 0x0000001D, 0x00000000,
    0x00050051, 0x00000006, 0x00000024, 0x0000001D, 0x00000001, 0x00070050,
    0x00000007, 0x00000025, 0x00000023, 0x00000024, 0x00000020, 0x0000001B,
    0x00050041, 0x00000026, 0x00000027, 0x0000000D, 0x0000000F, 0x0003003E,
    0x00000027, 0x00000025, 0x00050041, 0x00000019, 0x0000002A, 0x00000029,
    0x00000018, 0x0004003D, 0x00000006, 0x0000002B, 0x0000002A, 0x00050085,
    0x00000006, 0x0000002D, 0x0000002B, 0x0000002C, 0x00050041, 0x0000002E,
    0x0000002F, 0x0000000D, 0x00000028, 0x0003003E, 0x0000002F, 0x0000002D,
    0x0004003D, 0x00000007, 0x00000031, 0x00000029, 0x0003003E, 0x00000030,
    0x00000031, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_point_one:
/// `vertex_as_it_is` with gl_PointSize 1.0, as shaders write it whatever
/// they draw (since 1.58).
///
/// ```glsl
/// #version 450
/// // glslc_vertex_as_it_is with a point size of 1.0, as many shaders write it
/// // whatever they draw: nir_lower_point_size's fmax of it folded (facet 1.193).
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 3) in vec2 moved;
/// layout(location = 0) out vec4 vcolor;
/// void main() {
///     gl_Position = vec4(p.xy + moved * p.w, p.z, p.w);
///     gl_PointSize = 1.0;
///     vcolor = c;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert point_one.vert -o point_one.spv   # 259 words
/// spirv-val --target-env vulkan1.0 point_one.spv   # no output, and 0
/// ```
const shipped_point_one = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000002F, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x00000016,
    0x0000002C, 0x0000002D, 0x00030047, 0x0000000B, 0x00000002, 0x00050048,
    0x0000000B, 0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x0000000B,
    0x00000001, 0x0000000B, 0x00000001, 0x00050048, 0x0000000B, 0x00000002,
    0x0000000B, 0x00000003, 0x00050048, 0x0000000B, 0x00000003, 0x0000000B,
    0x00000004, 0x00040047, 0x00000011, 0x0000001E, 0x00000000, 0x00040047,
    0x00000016, 0x0000001E, 0x00000003, 0x00040047, 0x0000002C, 0x0000001E,
    0x00000000, 0x00040047, 0x0000002D, 0x0000001E, 0x00000001, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040015,
    0x00000008, 0x00000020, 0x00000000, 0x0004002B, 0x00000008, 0x00000009,
    0x00000001, 0x0004001C, 0x0000000A, 0x00000006, 0x00000009, 0x0006001E,
    0x0000000B, 0x00000007, 0x00000006, 0x0000000A, 0x0000000A, 0x00040020,
    0x0000000C, 0x00000003, 0x0000000B, 0x0004003B, 0x0000000C, 0x0000000D,
    0x00000003, 0x00040015, 0x0000000E, 0x00000020, 0x00000001, 0x0004002B,
    0x0000000E, 0x0000000F, 0x00000000, 0x00040020, 0x00000010, 0x00000001,
    0x00000007, 0x0004003B, 0x00000010, 0x00000011, 0x00000001, 0x00040017,
    0x00000012, 0x00000006, 0x00000002, 0x00040020, 0x00000015, 0x00000001,
    0x00000012, 0x0004003B, 0x00000015, 0x00000016, 0x00000001, 0x0004002B,
    0x00000008, 0x00000018, 0x00000003, 0x00040020, 0x00000019, 0x00000001,
    0x00000006, 0x0004002B, 0x00000008, 0x0000001E, 0x00000002, 0x00040020,
    0x00000026, 0x00000003, 0x00000007, 0x0004002B, 0x0000000E, 0x00000028,
    0x00000001, 0x0004002B, 0x00000006, 0x00000029, 0x3F800000, 0x00040020,
    0x0000002A, 0x00000003, 0x00000006, 0x0004003B, 0x00000026, 0x0000002C,
    0x00000003, 0x0004003B, 0x00000010, 0x0000002D, 0x00000001, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x00000007, 0x00000013, 0x00000011, 0x0007004F, 0x00000012,
    0x00000014, 0x00000013, 0x00000013, 0x00000000, 0x00000001, 0x0004003D,
    0x00000012, 0x00000017, 0x00000016, 0x00050041, 0x00000019, 0x0000001A,
    0x00000011, 0x00000018, 0x0004003D, 0x00000006, 0x0000001B, 0x0000001A,
    0x0005008E, 0x00000012, 0x0000001C, 0x00000017, 0x0000001B, 0x00050081,
    0x00000012, 0x0000001D, 0x00000014, 0x0000001C, 0x00050041, 0x00000019,
    0x0000001F, 0x00000011, 0x0000001E, 0x0004003D, 0x00000006, 0x00000020,
    0x0000001F, 0x00050051, 0x00000006, 0x00000023, 0x0000001D, 0x00000000,
    0x00050051, 0x00000006, 0x00000024, 0x0000001D, 0x00000001, 0x00070050,
    0x00000007, 0x00000025, 0x00000023, 0x00000024, 0x00000020, 0x0000001B,
    0x00050041, 0x00000026, 0x00000027, 0x0000000D, 0x0000000F, 0x0003003E,
    0x00000027, 0x00000025, 0x00050041, 0x0000002A, 0x0000002B, 0x0000000D,
    0x00000028, 0x0003003E, 0x0000002B, 0x00000029, 0x0004003D, 0x00000007,
    0x0000002E, 0x0000002D, 0x0003003E, 0x0000002C, 0x0000002E, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O: `shippedVertices`, a triangle a group and a
/// corner an invocation, which the V3D runs through its compute shader
/// dispatcher (since 1.59).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped vertices" (facet 1.195): a triangle a group, a
/// // corner an invocation, each vertex FacetBoth's Vertex of ten floats (its
/// // position, its colour, its texture coordinates), moved by the push
/// // constants. Every value but the push constants' is a multiple of 1/16.
/// layout(local_size_x = 3) in;
/// layout(std430, set = 0, binding = 0) buffer Computed { float f[]; } computed;
/// layout(push_constant) uniform Along { vec2 along; } pushed;
/// void main() {
///     uint triangle = gl_WorkGroupID.x;
///     uint corner = gl_LocalInvocationID.x;
///     uint at = gl_GlobalInvocationID.x * 10u;
///     float t = float(triangle);
///     float second = corner == 1u ? 1.0 : 0.0;
///     float third = corner == 2u ? 1.0 : 0.0;
///     computed.f[at + 0u] = -0.75 + 0.25 * t + 0.75 * second + 0.375 * third + pushed.along.x;
///     computed.f[at + 1u] = -0.625 + 0.25 * t + 1.25 * third + pushed.along.y;
///     computed.f[at + 2u] = 0.75 - 0.25 * t;
///     computed.f[at + 3u] = 1.0;
///     computed.f[at + 4u] = 0.25 * (t + 1.0);
///     computed.f[at + 5u] = 0.25 * float(corner + 1u);
///     computed.f[at + 6u] = 0.5;
///     computed.f[at + 7u] = 0.5;
///     computed.f[at + 8u] = 0.0;
///     computed.f[at + 9u] = 0.0;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_vertices.comp -o shipped_vertices.spv   # 540 words
/// spirv-val --target-env vulkan1.0 shipped_vertices.spv   # no output, and 0
/// ```
const shipped_vertices = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000084, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0008000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000011, 0x00000015,
    0x00060010, 0x00000004, 0x00000011, 0x00000003, 0x00000001, 0x00000001,
    0x00040047, 0x0000000B, 0x0000000B, 0x0000001A, 0x00040047, 0x00000011,
    0x0000000B, 0x0000001B, 0x00040047, 0x00000015, 0x0000000B, 0x0000001C,
    0x00040047, 0x0000002C, 0x00000006, 0x00000004, 0x00030047, 0x0000002D,
    0x00000003, 0x00050048, 0x0000002D, 0x00000000, 0x00000023, 0x00000000,
    0x00040047, 0x0000002F, 0x00000021, 0x00000000, 0x00040047, 0x0000002F,
    0x00000022, 0x00000000, 0x00030047, 0x00000042, 0x00000002, 0x00050048,
    0x00000042, 0x00000000, 0x00000023, 0x00000000, 0x00040047, 0x00000083,
    0x0000000B, 0x00000019, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000000, 0x00040017,
    0x00000009, 0x00000006, 0x00000003, 0x00040020, 0x0000000A, 0x00000001,
    0x00000009, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001, 0x0004002B,
    0x00000006, 0x0000000C, 0x00000000, 0x00040020, 0x0000000D, 0x00000001,
    0x00000006, 0x0004003B, 0x0000000A, 0x00000011, 0x00000001, 0x0004003B,
    0x0000000A, 0x00000015, 0x00000001, 0x0004002B, 0x00000006, 0x00000018,
    0x0000000A, 0x00030016, 0x0000001A, 0x00000020, 0x0004002B, 0x00000006,
    0x00000021, 0x00000001, 0x00020014, 0x00000022, 0x0004002B, 0x0000001A,
    0x00000024, 0x3F800000, 0x0004002B, 0x0000001A, 0x00000025, 0x00000000,
    0x0004002B, 0x00000006, 0x00000029, 0x00000002, 0x0003001D, 0x0000002C,
    0x0000001A, 0x0003001E, 0x0000002D, 0x0000002C, 0x00040020, 0x0000002E,
    0x00000002, 0x0000002D, 0x0004003B, 0x0000002E, 0x0000002F, 0x00000002,
    0x00040015, 0x00000030, 0x00000020, 0x00000001, 0x0004002B, 0x00000030,
    0x00000031, 0x00000000, 0x0004002B, 0x0000001A, 0x00000034, 0xBF400000,
    0x0004002B, 0x0000001A, 0x00000035, 0x3E800000, 0x0004002B, 0x0000001A,
    0x00000039, 0x3F400000, 0x0004002B, 0x0000001A, 0x0000003D, 0x3EC00000,
    0x00040017, 0x00000041, 0x0000001A, 0x00000002, 0x0003001E, 0x00000042,
    0x00000041, 0x00040020, 0x00000043, 0x00000009, 0x00000042, 0x0004003B,
    0x00000043, 0x00000044, 0x00000009, 0x00040020, 0x00000045, 0x00000009,
    0x0000001A, 0x00040020, 0x00000049, 0x00000002, 0x0000001A, 0x0004002B,
    0x0000001A, 0x0000004D, 0xBF200000, 0x0004002B, 0x0000001A, 0x00000051,
    0x3FA00000, 0x0004002B, 0x00000006, 0x00000060, 0x00000003, 0x0004002B,
    0x00000006, 0x00000064, 0x00000004, 0x0004002B, 0x00000006, 0x0000006B,
    0x00000005, 0x0004002B, 0x00000006, 0x00000073, 0x00000006, 0x0004002B,
    0x0000001A, 0x00000075, 0x3F000000, 0x0004002B, 0x00000006, 0x00000078,
    0x00000007, 0x0004002B, 0x00000006, 0x0000007C, 0x00000008, 0x0004002B,
    0x00000006, 0x00000080, 0x00000009, 0x0006002C, 0x00000009, 0x00000083,
    0x00000060, 0x00000021, 0x00000021, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x00050041, 0x0000000D,
    0x0000000E, 0x0000000B, 0x0000000C, 0x0004003D, 0x00000006, 0x0000000F,
    0x0000000E, 0x00050041, 0x0000000D, 0x00000012, 0x00000011, 0x0000000C,
    0x0004003D, 0x00000006, 0x00000013, 0x00000012, 0x00050041, 0x0000000D,
    0x00000016, 0x00000015, 0x0000000C, 0x0004003D, 0x00000006, 0x00000017,
    0x00000016, 0x00050084, 0x00000006, 0x00000019, 0x00000017, 0x00000018,
    0x00040070, 0x0000001A, 0x0000001E, 0x0000000F, 0x000500AA, 0x00000022,
    0x00000023, 0x00000013, 0x00000021, 0x000500AA, 0x00000022, 0x0000002A,
    0x00000013, 0x00000029, 0x00050085, 0x0000001A, 0x00000037, 0x00000035,
    0x0000001E, 0x00050081, 0x0000001A, 0x00000038, 0x00000034, 0x00000037,
    0x000600A9, 0x0000001A, 0x0000003B, 0x00000023, 0x00000039, 0x00000025,
    0x00050081, 0x0000001A, 0x0000003C, 0x00000038, 0x0000003B, 0x000600A9,
    0x0000001A, 0x0000003F, 0x0000002A, 0x0000003D, 0x00000025, 0x00050081,
    0x0000001A, 0x00000040, 0x0000003C, 0x0000003F, 0x00060041, 0x00000045,
    0x00000046, 0x00000044, 0x00000031, 0x0000000C, 0x0004003D, 0x0000001A,
    0x00000047, 0x00000046, 0x00050081, 0x0000001A, 0x00000048, 0x00000040,
    0x00000047, 0x00060041, 0x00000049, 0x0000004A, 0x0000002F, 0x00000031,
    0x00000019, 0x0003003E, 0x0000004A, 0x00000048, 0x00050080, 0x00000006,
    0x0000004C, 0x00000019, 0x00000021, 0x00050081, 0x0000001A, 0x00000050,
    0x0000004D, 0x00000037, 0x000600A9, 0x0000001A, 0x00000053, 0x0000002A,
    0x00000051, 0x00000025, 0x00050081, 0x0000001A, 0x00000054, 0x00000050,
    0x00000053, 0x00060041, 0x00000045, 0x00000055, 0x00000044, 0x00000031,
    0x00000021, 0x0004003D, 0x0000001A, 0x00000056, 0x00000055, 0x00050081,
    0x0000001A, 0x00000057, 0x00000054, 0x00000056, 0x00060041, 0x00000049,
    0x00000058, 0x0000002F, 0x00000031, 0x0000004C, 0x0003003E, 0x00000058,
    0x00000057, 0x00050080, 0x00000006, 0x0000005A, 0x00000019, 0x00000029,
    0x00050083, 0x0000001A, 0x0000005D, 0x00000039, 0x00000037, 0x00060041,
    0x00000049, 0x0000005E, 0x0000002F, 0x00000031, 0x0000005A, 0x0003003E,
    0x0000005E, 0x0000005D, 0x00050080, 0x00000006, 0x00000061, 0x00000019,
    0x00000060, 0x00060041, 0x00000049, 0x00000062, 0x0000002F, 0x00000031,
    0x00000061, 0x0003003E, 0x00000062, 0x00000024, 0x00050080, 0x00000006,
    0x00000065, 0x00000019, 0x00000064, 0x00050081, 0x0000001A, 0x00000067,
    0x0000001E, 0x00000024, 0x00050085, 0x0000001A, 0x00000068, 0x00000035,
    0x00000067, 0x00060041, 0x00000049, 0x00000069, 0x0000002F, 0x00000031,
    0x00000065, 0x0003003E, 0x00000069, 0x00000068, 0x00050080, 0x00000006,
    0x0000006C, 0x00000019, 0x0000006B, 0x00050080, 0x00000006, 0x0000006E,
    0x00000013, 0x00000021, 0x00040070, 0x0000001A, 0x0000006F, 0x0000006E,
    0x00050085, 0x0000001A, 0x00000070, 0x00000035, 0x0000006F, 0x00060041,
    0x00000049, 0x00000071, 0x0000002F, 0x00000031, 0x0000006C, 0x0003003E,
    0x00000071, 0x00000070, 0x00050080, 0x00000006, 0x00000074, 0x00000019,
    0x00000073, 0x00060041, 0x00000049, 0x00000076, 0x0000002F, 0x00000031,
    0x00000074, 0x0003003E, 0x00000076, 0x00000075, 0x00050080, 0x00000006,
    0x00000079, 0x00000019, 0x00000078, 0x00060041, 0x00000049, 0x0000007A,
    0x0000002F, 0x00000031, 0x00000079, 0x0003003E, 0x0000007A, 0x00000075,
    0x00050080, 0x00000006, 0x0000007D, 0x00000019, 0x0000007C, 0x00060041,
    0x00000049, 0x0000007E, 0x0000002F, 0x00000031, 0x0000007D, 0x0003003E,
    0x0000007E, 0x00000025, 0x00050080, 0x00000006, 0x00000081, 0x00000019,
    0x00000080, 0x00060041, 0x00000049, 0x00000082, 0x0000002F, 0x00000031,
    0x00000081, 0x0003003E, 0x00000082, 0x00000025, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O: `shippedNumbers`, a draw's numbers a group
/// (since 1.59).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped numbers" (facet 1.195): computeNumbers' draw a
/// // group, three vertices from 16 on, three a group: a DrawIndirectCommand.
/// layout(local_size_x = 1) in;
/// layout(std430, set = 0, binding = 1) buffer Numbers { uvec4 draws[]; } numbers;
/// void main() {
///     uint g = gl_WorkGroupID.x;
///     numbers.draws[g] = uvec4(3u, 1u, 16u + g * 3u, 0u);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_numbers.comp -o shipped_numbers.spv   # 177 words
/// spirv-val --target-env vulkan1.0 shipped_numbers.spv   # no output, and 0
/// ```
const shipped_numbers = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000022, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0006000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00060010, 0x00000004,
    0x00000011, 0x00000001, 0x00000001, 0x00000001, 0x00040047, 0x0000000B,
    0x0000000B, 0x0000001A, 0x00040047, 0x00000011, 0x00000006, 0x00000010,
    0x00030047, 0x00000012, 0x00000003, 0x00050048, 0x00000012, 0x00000000,
    0x00000023, 0x00000000, 0x00040047, 0x00000014, 0x00000021, 0x00000001,
    0x00040047, 0x00000014, 0x00000022, 0x00000000, 0x00040047, 0x00000021,
    0x0000000B, 0x00000019, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000000, 0x00040017,
    0x00000009, 0x00000006, 0x00000003, 0x00040020, 0x0000000A, 0x00000001,
    0x00000009, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001, 0x0004002B,
    0x00000006, 0x0000000C, 0x00000000, 0x00040020, 0x0000000D, 0x00000001,
    0x00000006, 0x00040017, 0x00000010, 0x00000006, 0x00000004, 0x0003001D,
    0x00000011, 0x00000010, 0x0003001E, 0x00000012, 0x00000011, 0x00040020,
    0x00000013, 0x00000002, 0x00000012, 0x0004003B, 0x00000013, 0x00000014,
    0x00000002, 0x00040015, 0x00000015, 0x00000020, 0x00000001, 0x0004002B,
    0x00000015, 0x00000016, 0x00000000, 0x0004002B, 0x00000006, 0x00000018,
    0x00000003, 0x0004002B, 0x00000006, 0x00000019, 0x00000001, 0x0004002B,
    0x00000006, 0x0000001A, 0x00000010, 0x00040020, 0x0000001F, 0x00000002,
    0x00000010, 0x0006002C, 0x00000009, 0x00000021, 0x00000019, 0x00000019,
    0x00000019, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x00050041, 0x0000000D, 0x0000000E, 0x0000000B,
    0x0000000C, 0x0004003D, 0x00000006, 0x0000000F, 0x0000000E, 0x00050084,
    0x00000006, 0x0000001C, 0x0000000F, 0x00000018, 0x00050080, 0x00000006,
    0x0000001D, 0x0000001A, 0x0000001C, 0x00070050, 0x00000010, 0x0000001E,
    0x00000018, 0x00000019, 0x0000001D, 0x0000000C, 0x00060041, 0x0000001F,
    0x00000020, 0x00000014, 0x00000016, 0x0000000F, 0x0003003E, 0x00000020,
    0x0000001E, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O: `shippedShared`, `shippedVertices`' triangles
/// through a workgroup's shared memory and two barriers, which the V3D runs
/// through its compute shader dispatcher (since 1.67).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped shared" (facet 1.203): `shipped vertices`'
/// // triangles, a group each and a corner an invocation, each corner's place
/// // handed through shared memory to the invocation before it across a
/// // barrier, and the corners counted into shared memory by atomicAdd between
/// // two barriers. Every value but the push constants' is a multiple of 1/16.
/// layout(local_size_x = 3) in;
/// layout(std430, set = 0, binding = 0) buffer Computed { float f[]; } computed;
/// layout(push_constant) uniform Along { vec2 along; } pushed;
/// shared vec2 corners[3];
/// shared uint count;
/// void main() {
///     uint triangle = gl_WorkGroupID.x;
///     uint corner = gl_LocalInvocationID.x;
///     float t = float(triangle);
///     float second = corner == 1u ? 1.0 : 0.0;
///     float third = corner == 2u ? 1.0 : 0.0;
///     corners[corner] = vec2(-0.75 + 0.25 * t + 0.75 * second + 0.375 * third, -0.625 + 0.25 * t + 1.25 * third);
///     count = 0u;
///     barrier();
///     atomicAdd(count, corner + 1u);
///     uint next = corner == 2u ? 0u : corner + 1u;
///     vec2 p = corners[next];
///     barrier();
///     uint at = gl_GlobalInvocationID.x * 10u;
///     computed.f[at + 0u] = p.x + pushed.along.x;
///     computed.f[at + 1u] = p.y + pushed.along.y;
///     computed.f[at + 2u] = 0.75 - 0.25 * t;
///     computed.f[at + 3u] = 1.0;
///     computed.f[at + 4u] = 0.25 * (t + 1.0);
///     computed.f[at + 5u] = 0.25 * float(next + 1u);
///     computed.f[at + 6u] = float(count) / 16.0;
///     computed.f[at + 7u] = 0.5;
///     computed.f[at + 8u] = 0.0;
///     computed.f[at + 9u] = 0.0;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_shared.comp -o shipped_shared.spv   # 646 words
/// spirv-val --target-env vulkan1.0 shipped_shared.spv   # no output, and 0
/// ```
const shipped_shared = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x000000B3, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0008000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000011, 0x0000005A,
    0x00060010, 0x00000004, 0x00000011, 0x00000003, 0x00000001, 0x00000001,
    0x00040047, 0x0000000B, 0x0000000B, 0x0000001A, 0x00040047, 0x00000011,
    0x0000000B, 0x0000001B, 0x00040047, 0x0000005A, 0x0000000B, 0x0000001C,
    0x00040047, 0x0000005F, 0x00000006, 0x00000004, 0x00030047, 0x00000060,
    0x00000003, 0x00050048, 0x00000060, 0x00000000, 0x00000023, 0x00000000,
    0x00040047, 0x00000062, 0x00000021, 0x00000000, 0x00040047, 0x00000062,
    0x00000022, 0x00000000, 0x00030047, 0x00000069, 0x00000002, 0x00050048,
    0x00000069, 0x00000000, 0x00000023, 0x00000000, 0x00040047, 0x000000A7,
    0x0000000B, 0x00000019, 0x00020013, 0x00000002, 0x00030021, 0x00000003,
    0x00000002, 0x00040015, 0x00000006, 0x00000020, 0x00000000, 0x00040017,
    0x00000009, 0x00000006, 0x00000003, 0x00040020, 0x0000000A, 0x00000001,
    0x00000009, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001, 0x0004002B,
    0x00000006, 0x0000000C, 0x00000000, 0x00040020, 0x0000000D, 0x00000001,
    0x00000006, 0x0004003B, 0x0000000A, 0x00000011, 0x00000001, 0x00030016,
    0x00000014, 0x00000020, 0x0004002B, 0x00000006, 0x0000001B, 0x00000001,
    0x00020014, 0x0000001C, 0x0004002B, 0x00000014, 0x0000001E, 0x3F800000,
    0x0004002B, 0x00000014, 0x0000001F, 0x00000000, 0x0004002B, 0x00000006,
    0x00000023, 0x00000002, 0x00040017, 0x00000026, 0x00000014, 0x00000002,
    0x0004002B, 0x00000006, 0x00000027, 0x00000003, 0x0004001C, 0x00000028,
    0x00000026, 0x00000027, 0x00040020, 0x00000029, 0x00000004, 0x00000028,
    0x0004003B, 0x00000029, 0x0000002A, 0x00000004, 0x0004002B, 0x00000014,
    0x0000002C, 0xBF400000, 0x0004002B, 0x00000014, 0x0000002D, 0x3E800000,
    0x0004002B, 0x00000014, 0x00000031, 0x3F400000, 0x0004002B, 0x00000014,
    0x00000035, 0x3EC00000, 0x0004002B, 0x00000014, 0x00000039, 0xBF200000,
    0x0004002B, 0x00000014, 0x0000003D, 0x3FA00000, 0x00040020, 0x00000042,
    0x00000004, 0x00000026, 0x00040020, 0x00000044, 0x00000004, 0x00000006,
    0x0004003B, 0x00000044, 0x00000045, 0x00000004, 0x0004002B, 0x00000006,
    0x00000046, 0x00000108, 0x0004003B, 0x0000000A, 0x0000005A, 0x00000001,
    0x0004002B, 0x00000006, 0x0000005D, 0x0000000A, 0x0003001D, 0x0000005F,
    0x00000014, 0x0003001E, 0x00000060, 0x0000005F, 0x00040020, 0x00000061,
    0x00000002, 0x00000060, 0x0004003B, 0x00000061, 0x00000062, 0x00000002,
    0x00040015, 0x00000063, 0x00000020, 0x00000001, 0x0004002B, 0x00000063,
    0x00000064, 0x00000000, 0x0003001E, 0x00000069, 0x00000026, 0x00040020,
    0x0000006A, 0x00000009, 0x00000069, 0x0004003B, 0x0000006A, 0x0000006B,
    0x00000009, 0x00040020, 0x0000006C, 0x00000009, 0x00000014, 0x00040020,
    0x00000070, 0x00000002, 0x00000014, 0x0004002B, 0x00000006, 0x00000084,
    0x00000004, 0x0004002B, 0x00000006, 0x0000008B, 0x00000005, 0x0004002B,
    0x00000006, 0x00000093, 0x00000006, 0x0004002B, 0x00000006, 0x0000009B,
    0x00000007, 0x0004002B, 0x00000014, 0x0000009D, 0x3F000000, 0x0004002B,
    0x00000006, 0x000000A0, 0x00000008, 0x0004002B, 0x00000006, 0x000000A4,
    0x00000009, 0x0006002C, 0x00000009, 0x000000A7, 0x00000027, 0x0000001B,
    0x0000001B, 0x0004002B, 0x00000014, 0x000000B1, 0x3D800000, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x00050041, 0x0000000D, 0x0000000E, 0x0000000B, 0x0000000C, 0x0004003D,
    0x00000006, 0x0000000F, 0x0000000E, 0x00050041, 0x0000000D, 0x00000012,
    0x00000011, 0x0000000C, 0x0004003D, 0x00000006, 0x00000013, 0x00000012,
    0x00040070, 0x00000014, 0x00000018, 0x0000000F, 0x000500AA, 0x0000001C,
    0x0000001D, 0x00000013, 0x0000001B, 0x000500AA, 0x0000001C, 0x00000024,
    0x00000013, 0x00000023, 0x00050085, 0x00000014, 0x0000002F, 0x0000002D,
    0x00000018, 0x00050081, 0x00000014, 0x00000030, 0x0000002C, 0x0000002F,
    0x000600A9, 0x00000014, 0x00000033, 0x0000001D, 0x00000031, 0x0000001F,
    0x00050081, 0x00000014, 0x00000034, 0x00000030, 0x00000033, 0x000600A9,
    0x00000014, 0x00000037, 0x00000024, 0x00000035, 0x0000001F, 0x00050081,
    0x00000014, 0x00000038, 0x00000034, 0x00000037, 0x00050081, 0x00000014,
    0x0000003C, 0x00000039, 0x0000002F, 0x000600A9, 0x00000014, 0x0000003F,
    0x00000024, 0x0000003D, 0x0000001F, 0x00050081, 0x00000014, 0x00000040,
    0x0000003C, 0x0000003F, 0x00050050, 0x00000026, 0x00000041, 0x00000038,
    0x00000040, 0x00050041, 0x00000042, 0x00000043, 0x0000002A, 0x00000013,
    0x0003003E, 0x00000043, 0x00000041, 0x0003003E, 0x00000045, 0x0000000C,
    0x000400E0, 0x00000023, 0x00000023, 0x00000046, 0x00050080, 0x00000006,
    0x00000048, 0x00000013, 0x0000001B, 0x000700EA, 0x00000006, 0x00000049,
    0x00000045, 0x0000001B, 0x0000000C, 0x00000048, 0x000600A9, 0x00000006,
    0x000000B2, 0x00000024, 0x0000000C, 0x00000048, 0x00050041, 0x00000042,
    0x00000057, 0x0000002A, 0x000000B2, 0x0004003D, 0x00000026, 0x00000058,
    0x00000057, 0x000400E0, 0x00000023, 0x00000023, 0x00000046, 0x00050041,
    0x0000000D, 0x0000005B, 0x0000005A, 0x0000000C, 0x0004003D, 0x00000006,
    0x0000005C, 0x0000005B, 0x00050084, 0x00000006, 0x0000005E, 0x0000005C,
    0x0000005D, 0x00050051, 0x00000014, 0x00000068, 0x00000058, 0x00000000,
    0x00060041, 0x0000006C, 0x0000006D, 0x0000006B, 0x00000064, 0x0000000C,
    0x0004003D, 0x00000014, 0x0000006E, 0x0000006D, 0x00050081, 0x00000014,
    0x0000006F, 0x00000068, 0x0000006E, 0x00060041, 0x00000070, 0x00000071,
    0x00000062, 0x00000064, 0x0000005E, 0x0003003E, 0x00000071, 0x0000006F,
    0x00050080, 0x00000006, 0x00000073, 0x0000005E, 0x0000001B, 0x00050051,
    0x00000014, 0x00000075, 0x00000058, 0x00000001, 0x00060041, 0x0000006C,
    0x00000076, 0x0000006B, 0x00000064, 0x0000001B, 0x0004003D, 0x00000014,
    0x00000077, 0x00000076, 0x00050081, 0x00000014, 0x00000078, 0x00000075,
    0x00000077, 0x00060041, 0x00000070, 0x00000079, 0x00000062, 0x00000064,
    0x00000073, 0x0003003E, 0x00000079, 0x00000078, 0x00050080, 0x00000006,
    0x0000007B, 0x0000005E, 0x00000023, 0x00050083, 0x00000014, 0x0000007E,
    0x00000031, 0x0000002F, 0x00060041, 0x00000070, 0x0000007F, 0x00000062,
    0x00000064, 0x0000007B, 0x0003003E, 0x0000007F, 0x0000007E, 0x00050080,
    0x00000006, 0x00000081, 0x0000005E, 0x00000027, 0x00060041, 0x00000070,
    0x00000082, 0x00000062, 0x00000064, 0x00000081, 0x0003003E, 0x00000082,
    0x0000001E, 0x00050080, 0x00000006, 0x00000085, 0x0000005E, 0x00000084,
    0x00050081, 0x00000014, 0x00000087, 0x00000018, 0x0000001E, 0x00050085,
    0x00000014, 0x00000088, 0x0000002D, 0x00000087, 0x00060041, 0x00000070,
    0x00000089, 0x00000062, 0x00000064, 0x00000085, 0x0003003E, 0x00000089,
    0x00000088, 0x00050080, 0x00000006, 0x0000008C, 0x0000005E, 0x0000008B,
    0x00050080, 0x00000006, 0x0000008E, 0x000000B2, 0x0000001B, 0x00040070,
    0x00000014, 0x0000008F, 0x0000008E, 0x00050085, 0x00000014, 0x00000090,
    0x0000002D, 0x0000008F, 0x00060041, 0x00000070, 0x00000091, 0x00000062,
    0x00000064, 0x0000008C, 0x0003003E, 0x00000091, 0x00000090, 0x00050080,
    0x00000006, 0x00000094, 0x0000005E, 0x00000093, 0x0004003D, 0x00000006,
    0x00000095, 0x00000045, 0x00040070, 0x00000014, 0x00000096, 0x00000095,
    0x00050085, 0x00000014, 0x00000098, 0x00000096, 0x000000B1, 0x00060041,
    0x00000070, 0x00000099, 0x00000062, 0x00000064, 0x00000094, 0x0003003E,
    0x00000099, 0x00000098, 0x00050080, 0x00000006, 0x0000009C, 0x0000005E,
    0x0000009B, 0x00060041, 0x00000070, 0x0000009E, 0x00000062, 0x00000064,
    0x0000009C, 0x0003003E, 0x0000009E, 0x0000009D, 0x00050080, 0x00000006,
    0x000000A1, 0x0000005E, 0x000000A0, 0x00060041, 0x00000070, 0x000000A2,
    0x00000062, 0x00000064, 0x000000A1, 0x0003003E, 0x000000A2, 0x0000001F,
    0x00050080, 0x00000006, 0x000000A5, 0x0000005E, 0x000000A4, 0x00060041,
    0x00000070, 0x000000A6, 0x00000062, 0x00000064, 0x000000A5, 0x0003003E,
    0x000000A6, 0x0000001F, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O: `shippedReadonly`, each corner's place read
/// from a readonly buffer at the invocation's global id, which the V3D reads
/// through the TMU because it differs from lane to lane (since 1.68).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped readonly" (facet 1.204): triangles a group each and
/// // a corner an invocation, each corner's place read from a readonly buffer
/// // at the invocation's global id, which differs from lane to lane, and
/// // moved by the push constants. The places, the case's own, and every
/// // other value but the push constants' are multiples of 1/16.
/// layout(local_size_x = 3) in;
/// layout(std430, set = 0, binding = 0) buffer Computed { float f[]; } computed;
/// layout(std430, set = 0, binding = 1) readonly buffer Places { vec2 place[]; } places;
/// layout(push_constant) uniform Along { vec2 along; } pushed;
/// void main() {
///     uint at = gl_GlobalInvocationID.x;
///     float t = float(gl_WorkGroupID.x);
///     vec2 p = places.place[at];
///     uint o = at * 10u;
///     computed.f[o + 0u] = p.x + pushed.along.x;
///     computed.f[o + 1u] = p.y + pushed.along.y;
///     computed.f[o + 2u] = 0.75 - 0.25 * t;
///     computed.f[o + 3u] = 1.0;
///     computed.f[o + 4u] = 0.25 * (t + 1.0);
///     computed.f[o + 5u] = 0.25 * float(gl_LocalInvocationIndex + 1u);
///     computed.f[o + 6u] = 0.5;
///     computed.f[o + 7u] = 0.5;
///     computed.f[o + 8u] = 0.0;
///     computed.f[o + 9u] = 0.0;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_readonly.comp -o shipped_readonly.spv   # 529 words
/// spirv-val --target-env vulkan1.0 shipped_readonly.spv   # no output, and 0
/// ```
const shipped_readonly = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000073, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0008000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000013, 0x0000005A,
    0x00060010, 0x00000004, 0x00000011, 0x00000003, 0x00000001, 0x00000001,
    0x00040047, 0x0000000B, 0x0000000B, 0x0000001C, 0x00040047, 0x00000013,
    0x0000000B, 0x0000001A, 0x00040047, 0x0000001A, 0x00000006, 0x00000008,
    0x00030047, 0x0000001B, 0x00000003, 0x00040048, 0x0000001B, 0x00000000,
    0x00000018, 0x00050048, 0x0000001B, 0x00000000, 0x00000023, 0x00000000,
    0x00030047, 0x0000001D, 0x00000018, 0x00040047, 0x0000001D, 0x00000021,
    0x00000001, 0x00040047, 0x0000001D, 0x00000022, 0x00000000, 0x00040047,
    0x00000028, 0x00000006, 0x00000004, 0x00030047, 0x00000029, 0x00000003,
    0x00050048, 0x00000029, 0x00000000, 0x00000023, 0x00000000, 0x00040047,
    0x0000002B, 0x00000021, 0x00000000, 0x00040047, 0x0000002B, 0x00000022,
    0x00000000, 0x00030047, 0x00000030, 0x00000002, 0x00050048, 0x00000030,
    0x00000000, 0x00000023, 0x00000000, 0x00040047, 0x0000005A, 0x0000000B,
    0x0000001D, 0x00040047, 0x00000072, 0x0000000B, 0x00000019, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006,
    0x00000020, 0x00000000, 0x00040017, 0x00000009, 0x00000006, 0x00000003,
    0x00040020, 0x0000000A, 0x00000001, 0x00000009, 0x0004003B, 0x0000000A,
    0x0000000B, 0x00000001, 0x0004002B, 0x00000006, 0x0000000C, 0x00000000,
    0x00040020, 0x0000000D, 0x00000001, 0x00000006, 0x00030016, 0x00000010,
    0x00000020, 0x0004003B, 0x0000000A, 0x00000013, 0x00000001, 0x00040017,
    0x00000017, 0x00000010, 0x00000002, 0x0003001D, 0x0000001A, 0x00000017,
    0x0003001E, 0x0000001B, 0x0000001A, 0x00040020, 0x0000001C, 0x00000002,
    0x0000001B, 0x0004003B, 0x0000001C, 0x0000001D, 0x00000002, 0x00040015,
    0x0000001E, 0x00000020, 0x00000001, 0x0004002B, 0x0000001E, 0x0000001F,
    0x00000000, 0x00040020, 0x00000021, 0x00000002, 0x00000017, 0x0004002B,
    0x00000006, 0x00000026, 0x0000000A, 0x0003001D, 0x00000028, 0x00000010,
    0x0003001E, 0x00000029, 0x00000028, 0x00040020, 0x0000002A, 0x00000002,
    0x00000029, 0x0004003B, 0x0000002A, 0x0000002B, 0x00000002, 0x0003001E,
    0x00000030, 0x00000017, 0x00040020, 0x00000031, 0x00000009, 0x00000030,
    0x0004003B, 0x00000031, 0x00000032, 0x00000009, 0x00040020, 0x00000033,
    0x00000009, 0x00000010, 0x00040020, 0x00000037, 0x00000002, 0x00000010,
    0x0004002B, 0x00000006, 0x0000003A, 0x00000001, 0x0004002B, 0x00000006,
    0x00000043, 0x00000002, 0x0004002B, 0x00000010, 0x00000045, 0x3F400000,
    0x0004002B, 0x00000010, 0x00000046, 0x3E800000, 0x0004002B, 0x00000006,
    0x0000004C, 0x00000003, 0x0004002B, 0x00000010, 0x0000004E, 0x3F800000,
    0x0004002B, 0x00000006, 0x00000051, 0x00000004, 0x0004002B, 0x00000006,
    0x00000058, 0x00000005, 0x0004003B, 0x0000000D, 0x0000005A, 0x00000001,
    0x0004002B, 0x00000006, 0x00000061, 0x00000006, 0x0004002B, 0x00000010,
    0x00000063, 0x3F000000, 0x0004002B, 0x00000006, 0x00000066, 0x00000007,
    0x0004002B, 0x00000006, 0x0000006A, 0x00000008, 0x0004002B, 0x00000010,
    0x0000006C, 0x00000000, 0x0004002B, 0x00000006, 0x0000006F, 0x00000009,
    0x0006002C, 0x00000009, 0x00000072, 0x0000004C, 0x0000003A, 0x0000003A,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x00050041, 0x0000000D, 0x0000000E, 0x0000000B, 0x0000000C,
    0x0004003D, 0x00000006, 0x0000000F, 0x0000000E, 0x00050041, 0x0000000D,
    0x00000014, 0x00000013, 0x0000000C, 0x0004003D, 0x00000006, 0x00000015,
    0x00000014, 0x00040070, 0x00000010, 0x00000016, 0x00000015, 0x00060041,
    0x00000021, 0x00000022, 0x0000001D, 0x0000001F, 0x0000000F, 0x0004003D,
    0x00000017, 0x00000023, 0x00000022, 0x00050084, 0x00000006, 0x00000027,
    0x0000000F, 0x00000026, 0x00050051, 0x00000010, 0x0000002F, 0x00000023,
    0x00000000, 0x00060041, 0x00000033, 0x00000034, 0x00000032, 0x0000001F,
    0x0000000C, 0x0004003D, 0x00000010, 0x00000035, 0x00000034, 0x00050081,
    0x00000010, 0x00000036, 0x0000002F, 0x00000035, 0x00060041, 0x00000037,
    0x00000038, 0x0000002B, 0x0000001F, 0x00000027, 0x0003003E, 0x00000038,
    0x00000036, 0x00050080, 0x00000006, 0x0000003B, 0x00000027, 0x0000003A,
    0x00050051, 0x00000010, 0x0000003D, 0x00000023, 0x00000001, 0x00060041,
    0x00000033, 0x0000003E, 0x00000032, 0x0000001F, 0x0000003A, 0x0004003D,
    0x00000010, 0x0000003F, 0x0000003E, 0x00050081, 0x00000010, 0x00000040,
    0x0000003D, 0x0000003F, 0x00060041, 0x00000037, 0x00000041, 0x0000002B,
    0x0000001F, 0x0000003B, 0x0003003E, 0x00000041, 0x00000040, 0x00050080,
    0x00000006, 0x00000044, 0x00000027, 0x00000043, 0x00050085, 0x00000010,
    0x00000048, 0x00000046, 0x00000016, 0x00050083, 0x00000010, 0x00000049,
    0x00000045, 0x00000048, 0x00060041, 0x00000037, 0x0000004A, 0x0000002B,
    0x0000001F, 0x00000044, 0x0003003E, 0x0000004A, 0x00000049, 0x00050080,
    0x00000006, 0x0000004D, 0x00000027, 0x0000004C, 0x00060041, 0x00000037,
    0x0000004F, 0x0000002B, 0x0000001F, 0x0000004D, 0x0003003E, 0x0000004F,
    0x0000004E, 0x00050080, 0x00000006, 0x00000052, 0x00000027, 0x00000051,
    0x00050081, 0x00000010, 0x00000054, 0x00000016, 0x0000004E, 0x00050085,
    0x00000010, 0x00000055, 0x00000046, 0x00000054, 0x00060041, 0x00000037,
    0x00000056, 0x0000002B, 0x0000001F, 0x00000052, 0x0003003E, 0x00000056,
    0x00000055, 0x00050080, 0x00000006, 0x00000059, 0x00000027, 0x00000058,
    0x0004003D, 0x00000006, 0x0000005B, 0x0000005A, 0x00050080, 0x00000006,
    0x0000005C, 0x0000005B, 0x0000003A, 0x00040070, 0x00000010, 0x0000005D,
    0x0000005C, 0x00050085, 0x00000010, 0x0000005E, 0x00000046, 0x0000005D,
    0x00060041, 0x00000037, 0x0000005F, 0x0000002B, 0x0000001F, 0x00000059,
    0x0003003E, 0x0000005F, 0x0000005E, 0x00050080, 0x00000006, 0x00000062,
    0x00000027, 0x00000061, 0x00060041, 0x00000037, 0x00000064, 0x0000002B,
    0x0000001F, 0x00000062, 0x0003003E, 0x00000064, 0x00000063, 0x00050080,
    0x00000006, 0x00000067, 0x00000027, 0x00000066, 0x00060041, 0x00000037,
    0x00000068, 0x0000002B, 0x0000001F, 0x00000067, 0x0003003E, 0x00000068,
    0x00000063, 0x00050080, 0x00000006, 0x0000006B, 0x00000027, 0x0000006A,
    0x00060041, 0x00000037, 0x0000006D, 0x0000002B, 0x0000001F, 0x0000006B,
    0x0003003E, 0x0000006D, 0x0000006C, 0x00050080, 0x00000006, 0x00000070,
    0x00000027, 0x0000006F, 0x00060041, 0x00000037, 0x00000071, 0x0000002B,
    0x0000001F, 0x00000070, 0x0003003E, 0x00000071, 0x0000006C, 0x000100FD,
    0x00010038,
};

/// glslc's own output, at -O: `shippedBranches`, three selections kept
/// branches in a compute program, one under the execute mask and two the
/// same in every lane (since 1.69).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped branches" (facet 1.205): three groups of three
/// // invocations, each writing its corner of a triangle, with three kept
/// // selections. Each corner's red is read and stored in an arm where its
/// // own place says so, a branch under the execute mask. Its green is
/// // stored where the push constants' x is above 0, and its alpha 0 where
/// // their y is, which it is not: two branches the same in every lane, one
/// // taken and one not.
/// layout(local_size_x = 3) in;
/// layout(std430, set = 0, binding = 0) buffer Computed { float f[]; } computed;
/// layout(std430, set = 0, binding = 1) readonly buffer Places { vec2 place[]; } places;
/// layout(push_constant) uniform Along { vec2 along; } pushed;
/// void main() {
///     uint at = gl_GlobalInvocationID.x;
///     float t = float(gl_WorkGroupID.x);
///     vec2 p = places.place[at];
///     uint o = at * 10u;
///     computed.f[o + 0u] = p.x + pushed.along.x;
///     computed.f[o + 1u] = p.y + pushed.along.y;
///     computed.f[o + 2u] = 0.75 - 0.25 * t;
///     computed.f[o + 3u] = 1.0;
///     computed.f[o + 4u] = 0.125;
///     if (p.y > -0.5) computed.f[o + 4u] = places.place[at + 9u].x;
///     computed.f[o + 5u] = 0.5;
///     if (pushed.along.x > 0.0) computed.f[o + 5u] = 0.25 * float(gl_LocalInvocationIndex + 1u);
///     computed.f[o + 6u] = 0.25 * (t + 1.0);
///     computed.f[o + 7u] = 0.5;
///     if (pushed.along.y > 0.0) computed.f[o + 7u] = 0.0;
///     computed.f[o + 8u] = 0.0;
///     computed.f[o + 9u] = 0.0;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=comp shipped_branches.comp -o shipped_branches.spv   # 618 words
/// spirv-val --target-env vulkan1.0 shipped_branches.spv   # no output, and 0
/// ```
const shipped_branches = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000092, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0008000F, 0x00000005,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000013, 0x00000071,
    0x00060010, 0x00000004, 0x00000011, 0x00000003, 0x00000001, 0x00000001,
    0x00040047, 0x0000000B, 0x0000000B, 0x0000001C, 0x00040047, 0x00000013,
    0x0000000B, 0x0000001A, 0x00040047, 0x0000001A, 0x00000006, 0x00000008,
    0x00030047, 0x0000001B, 0x00000003, 0x00040048, 0x0000001B, 0x00000000,
    0x00000018, 0x00050048, 0x0000001B, 0x00000000, 0x00000023, 0x00000000,
    0x00030047, 0x0000001D, 0x00000018, 0x00040047, 0x0000001D, 0x00000021,
    0x00000001, 0x00040047, 0x0000001D, 0x00000022, 0x00000000, 0x00040047,
    0x00000028, 0x00000006, 0x00000004, 0x00030047, 0x00000029, 0x00000003,
    0x00050048, 0x00000029, 0x00000000, 0x00000023, 0x00000000, 0x00040047,
    0x0000002B, 0x00000021, 0x00000000, 0x00040047, 0x0000002B, 0x00000022,
    0x00000000, 0x00030047, 0x00000030, 0x00000002, 0x00050048, 0x00000030,
    0x00000000, 0x00000023, 0x00000000, 0x00040047, 0x00000071, 0x0000000B,
    0x0000001D, 0x00040047, 0x00000091, 0x0000000B, 0x00000019, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00040015, 0x00000006,
    0x00000020, 0x00000000, 0x00040017, 0x00000009, 0x00000006, 0x00000003,
    0x00040020, 0x0000000A, 0x00000001, 0x00000009, 0x0004003B, 0x0000000A,
    0x0000000B, 0x00000001, 0x0004002B, 0x00000006, 0x0000000C, 0x00000000,
    0x00040020, 0x0000000D, 0x00000001, 0x00000006, 0x00030016, 0x00000010,
    0x00000020, 0x0004003B, 0x0000000A, 0x00000013, 0x00000001, 0x00040017,
    0x00000017, 0x00000010, 0x00000002, 0x0003001D, 0x0000001A, 0x00000017,
    0x0003001E, 0x0000001B, 0x0000001A, 0x00040020, 0x0000001C, 0x00000002,
    0x0000001B, 0x0004003B, 0x0000001C, 0x0000001D, 0x00000002, 0x00040015,
    0x0000001E, 0x00000020, 0x00000001, 0x0004002B, 0x0000001E, 0x0000001F,
    0x00000000, 0x00040020, 0x00000021, 0x00000002, 0x00000017, 0x0004002B,
    0x00000006, 0x00000026, 0x0000000A, 0x0003001D, 0x00000028, 0x00000010,
    0x0003001E, 0x00000029, 0x00000028, 0x00040020, 0x0000002A, 0x00000002,
    0x00000029, 0x0004003B, 0x0000002A, 0x0000002B, 0x00000002, 0x0003001E,
    0x00000030, 0x00000017, 0x00040020, 0x00000031, 0x00000009, 0x00000030,
    0x0004003B, 0x00000031, 0x00000032, 0x00000009, 0x00040020, 0x00000033,
    0x00000009, 0x00000010, 0x00040020, 0x00000037, 0x00000002, 0x00000010,
    0x0004002B, 0x00000006, 0x0000003A, 0x00000001, 0x0004002B, 0x00000006,
    0x00000043, 0x00000002, 0x0004002B, 0x00000010, 0x00000045, 0x3F400000,
    0x0004002B, 0x00000010, 0x00000046, 0x3E800000, 0x0004002B, 0x00000006,
    0x0000004C, 0x00000003, 0x0004002B, 0x00000010, 0x0000004E, 0x3F800000,
    0x0004002B, 0x00000006, 0x00000051, 0x00000004, 0x0004002B, 0x00000010,
    0x00000053, 0x3E000000, 0x0004002B, 0x00000010, 0x00000057, 0xBF000000,
    0x00020014, 0x00000058, 0x0004002B, 0x00000006, 0x0000005F, 0x00000009,
    0x0004002B, 0x00000006, 0x00000065, 0x00000005, 0x0004002B, 0x00000010,
    0x00000067, 0x3F000000, 0x0004002B, 0x00000010, 0x0000006B, 0x00000000,
    0x0004003B, 0x0000000D, 0x00000071, 0x00000001, 0x0004002B, 0x00000006,
    0x00000078, 0x00000006, 0x0004002B, 0x00000006, 0x0000007F, 0x00000007,
    0x0004002B, 0x00000006, 0x0000008B, 0x00000008, 0x0006002C, 0x00000009,
    0x00000091, 0x0000004C, 0x0000003A, 0x0000003A, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x00050041,
    0x0000000D, 0x0000000E, 0x0000000B, 0x0000000C, 0x0004003D, 0x00000006,
    0x0000000F, 0x0000000E, 0x00050041, 0x0000000D, 0x00000014, 0x00000013,
    0x0000000C, 0x0004003D, 0x00000006, 0x00000015, 0x00000014, 0x00040070,
    0x00000010, 0x00000016, 0x00000015, 0x00060041, 0x00000021, 0x00000022,
    0x0000001D, 0x0000001F, 0x0000000F, 0x0004003D, 0x00000017, 0x00000023,
    0x00000022, 0x00050084, 0x00000006, 0x00000027, 0x0000000F, 0x00000026,
    0x00050051, 0x00000010, 0x0000002F, 0x00000023, 0x00000000, 0x00060041,
    0x00000033, 0x00000034, 0x00000032, 0x0000001F, 0x0000000C, 0x0004003D,
    0x00000010, 0x00000035, 0x00000034, 0x00050081, 0x00000010, 0x00000036,
    0x0000002F, 0x00000035, 0x00060041, 0x00000037, 0x00000038, 0x0000002B,
    0x0000001F, 0x00000027, 0x0003003E, 0x00000038, 0x00000036, 0x00050080,
    0x00000006, 0x0000003B, 0x00000027, 0x0000003A, 0x00050051, 0x00000010,
    0x0000003D, 0x00000023, 0x00000001, 0x00060041, 0x00000033, 0x0000003E,
    0x00000032, 0x0000001F, 0x0000003A, 0x0004003D, 0x00000010, 0x0000003F,
    0x0000003E, 0x00050081, 0x00000010, 0x00000040, 0x0000003D, 0x0000003F,
    0x00060041, 0x00000037, 0x00000041, 0x0000002B, 0x0000001F, 0x0000003B,
    0x0003003E, 0x00000041, 0x00000040, 0x00050080, 0x00000006, 0x00000044,
    0x00000027, 0x00000043, 0x00050085, 0x00000010, 0x00000048, 0x00000046,
    0x00000016, 0x00050083, 0x00000010, 0x00000049, 0x00000045, 0x00000048,
    0x00060041, 0x00000037, 0x0000004A, 0x0000002B, 0x0000001F, 0x00000044,
    0x0003003E, 0x0000004A, 0x00000049, 0x00050080, 0x00000006, 0x0000004D,
    0x00000027, 0x0000004C, 0x00060041, 0x00000037, 0x0000004F, 0x0000002B,
    0x0000001F, 0x0000004D, 0x0003003E, 0x0000004F, 0x0000004E, 0x00050080,
    0x00000006, 0x00000052, 0x00000027, 0x00000051, 0x00060041, 0x00000037,
    0x00000054, 0x0000002B, 0x0000001F, 0x00000052, 0x0003003E, 0x00000054,
    0x00000053, 0x000500BA, 0x00000058, 0x00000059, 0x0000003D, 0x00000057,
    0x000300F7, 0x0000005B, 0x00000000, 0x000400FA, 0x00000059, 0x0000005A,
    0x0000005B, 0x000200F8, 0x0000005A, 0x00050080, 0x00000006, 0x00000060,
    0x0000000F, 0x0000005F, 0x00070041, 0x00000037, 0x00000061, 0x0000001D,
    0x0000001F, 0x00000060, 0x0000000C, 0x0004003D, 0x00000010, 0x00000062,
    0x00000061, 0x0003003E, 0x00000054, 0x00000062, 0x000200F9, 0x0000005B,
    0x000200F8, 0x0000005B, 0x00050080, 0x00000006, 0x00000066, 0x00000027,
    0x00000065, 0x00060041, 0x00000037, 0x00000068, 0x0000002B, 0x0000001F,
    0x00000066, 0x0003003E, 0x00000068, 0x00000067, 0x000500BA, 0x00000058,
    0x0000006C, 0x00000035, 0x0000006B, 0x000300F7, 0x0000006E, 0x00000000,
    0x000400FA, 0x0000006C, 0x0000006D, 0x0000006E, 0x000200F8, 0x0000006D,
    0x0004003D, 0x00000006, 0x00000072, 0x00000071, 0x00050080, 0x00000006,
    0x00000073, 0x00000072, 0x0000003A, 0x00040070, 0x00000010, 0x00000074,
    0x00000073, 0x00050085, 0x00000010, 0x00000075, 0x00000046, 0x00000074,
    0x0003003E, 0x00000068, 0x00000075, 0x000200F9, 0x0000006E, 0x000200F8,
    0x0000006E, 0x00050080, 0x00000006, 0x00000079, 0x00000027, 0x00000078,
    0x00050081, 0x00000010, 0x0000007B, 0x00000016, 0x0000004E, 0x00050085,
    0x00000010, 0x0000007C, 0x00000046, 0x0000007B, 0x00060041, 0x00000037,
    0x0000007D, 0x0000002B, 0x0000001F, 0x00000079, 0x0003003E, 0x0000007D,
    0x0000007C, 0x00050080, 0x00000006, 0x00000080, 0x00000027, 0x0000007F,
    0x00060041, 0x00000037, 0x00000081, 0x0000002B, 0x0000001F, 0x00000080,
    0x0003003E, 0x00000081, 0x00000067, 0x000500BA, 0x00000058, 0x00000084,
    0x0000003F, 0x0000006B, 0x000300F7, 0x00000086, 0x00000000, 0x000400FA,
    0x00000084, 0x00000085, 0x00000086, 0x000200F8, 0x00000085, 0x0003003E,
    0x00000081, 0x0000006B, 0x000200F9, 0x00000086, 0x000200F8, 0x00000086,
    0x00050080, 0x00000006, 0x0000008C, 0x00000027, 0x0000008B, 0x00060041,
    0x00000037, 0x0000008D, 0x0000002B, 0x0000001F, 0x0000008C, 0x0003003E,
    0x0000008D, 0x0000006B, 0x00050080, 0x00000006, 0x0000008F, 0x00000027,
    0x0000005F, 0x00060041, 0x00000037, 0x00000090, 0x0000002B, 0x0000001F,
    0x0000008F, 0x0003003E, 0x00000090, 0x0000006B, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O: `vertexBranchVertex`, two selections kept
/// branches by DontFlatten in a vertex program, the second of which the
/// coordinate program has none of (since 1.69).
///
/// ```glsl
/// #version 450
/// #extension GL_EXT_control_flow_attributes : require
/// // FacetBoth's "shipped vertex branch" (facet 1.205): two selections kept
/// // branches by [[dont_flatten]], each under the execute mask, for the
/// // vertex's number differs from lane to lane. The first moves the even
/// // vertices' place, which the coordinate program has too; the second
/// // gives the vertices from the fourth on another colour, which only the
/// // vertex program has: nir_opt_dead_cf takes it out of the coordinate
/// // program.
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 0) out vec4 color;
/// void main() {
///     vec4 place = p;
///     [[dont_flatten]] if ((gl_VertexIndex & 1) == 0) {
///         place.xy = p.xy * 0.75 + vec2(0.0625, -0.125);
///     }
///     vec4 tint = vec4(c.rgb * 0.5, 1.0);
///     [[dont_flatten]] if (gl_VertexIndex >= 3) {
///         tint = vec4(c.g, c.b * 0.75 + 0.125, c.r * 0.5 + 0.25, 1.0);
///     }
///     gl_Position = place;
///     color = tint;
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=vert shipped_vertex_branch.vert -o shipped_vertex_branch.spv   # 417 words
/// spirv-val --target-env vulkan1.0 shipped_vertex_branch.spv   # no output, and 0
/// ```
const shipped_vertex_branch = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000059, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x0000000F, 0x0000002A,
    0x0000004C, 0x00000050, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x0000000F, 0x0000000B, 0x0000002A, 0x00040047, 0x0000002A,
    0x0000001E, 0x00000001, 0x00030047, 0x0000004A, 0x00000002, 0x00050048,
    0x0000004A, 0x00000000, 0x0000000B, 0x00000000, 0x00050048, 0x0000004A,
    0x00000001, 0x0000000B, 0x00000001, 0x00050048, 0x0000004A, 0x00000002,
    0x0000000B, 0x00000003, 0x00050048, 0x0000004A, 0x00000003, 0x0000000B,
    0x00000004, 0x00040047, 0x00000050, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020,
    0x0000000A, 0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B,
    0x00000001, 0x00040015, 0x0000000D, 0x00000020, 0x00000001, 0x00040020,
    0x0000000E, 0x00000001, 0x0000000D, 0x0004003B, 0x0000000E, 0x0000000F,
    0x00000001, 0x0004002B, 0x0000000D, 0x00000011, 0x00000001, 0x0004002B,
    0x0000000D, 0x00000013, 0x00000000, 0x00020014, 0x00000014, 0x00040017,
    0x00000018, 0x00000006, 0x00000002, 0x0004002B, 0x00000006, 0x0000001B,
    0x3F400000, 0x0004002B, 0x00000006, 0x0000001D, 0x3D800000, 0x0004002B,
    0x00000006, 0x0000001E, 0xBE000000, 0x0005002C, 0x00000018, 0x0000001F,
    0x0000001D, 0x0000001E, 0x00040015, 0x00000021, 0x00000020, 0x00000000,
    0x0004002B, 0x00000021, 0x00000022, 0x00000000, 0x0004002B, 0x00000021,
    0x00000026, 0x00000001, 0x0004003B, 0x0000000A, 0x0000002A, 0x00000001,
    0x00040017, 0x0000002B, 0x00000006, 0x00000003, 0x0004002B, 0x00000006,
    0x0000002E, 0x3F000000, 0x0004002B, 0x00000006, 0x00000030, 0x3F800000,
    0x0004002B, 0x0000000D, 0x00000036, 0x00000003, 0x00040020, 0x0000003A,
    0x00000001, 0x00000006, 0x0004002B, 0x00000021, 0x0000003D, 0x00000002,
    0x0004002B, 0x00000006, 0x00000041, 0x3E000000, 0x0004002B, 0x00000006,
    0x00000046, 0x3E800000, 0x0004001C, 0x00000049, 0x00000006, 0x00000026,
    0x0006001E, 0x0000004A, 0x00000007, 0x00000006, 0x00000049, 0x00000049,
    0x00040020, 0x0000004B, 0x00000003, 0x0000004A, 0x0004003B, 0x0000004B,
    0x0000004C, 0x00000003, 0x00040020, 0x0000004E, 0x00000003, 0x00000007,
    0x0004003B, 0x0000004E, 0x00000050, 0x00000003, 0x00050036, 0x00000002,
    0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D,
    0x00000007, 0x0000000C, 0x0000000B, 0x0004003D, 0x0000000D, 0x00000010,
    0x0000000F, 0x000500C7, 0x0000000D, 0x00000012, 0x00000010, 0x00000011,
    0x000500AA, 0x00000014, 0x00000015, 0x00000012, 0x00000013, 0x000300F7,
    0x00000017, 0x00000002, 0x000400FA, 0x00000015, 0x00000016, 0x00000017,
    0x000200F8, 0x00000016, 0x0007004F, 0x00000018, 0x0000001A, 0x0000000C,
    0x0000000C, 0x00000000, 0x00000001, 0x0005008E, 0x00000018, 0x0000001C,
    0x0000001A, 0x0000001B, 0x00050081, 0x00000018, 0x00000020, 0x0000001C,
    0x0000001F, 0x00050051, 0x00000006, 0x00000025, 0x00000020, 0x00000000,
    0x00060052, 0x00000007, 0x00000053, 0x00000025, 0x0000000C, 0x00000000,
    0x00050051, 0x00000006, 0x00000028, 0x00000020, 0x00000001, 0x00060052,
    0x00000007, 0x00000055, 0x00000028, 0x00000053, 0x00000001, 0x000200F9,
    0x00000017, 0x000200F8, 0x00000017, 0x000700F5, 0x00000007, 0x00000057,
    0x0000000C, 0x00000005, 0x00000055, 0x00000016, 0x0004003D, 0x00000007,
    0x0000002C, 0x0000002A, 0x0008004F, 0x0000002B, 0x0000002D, 0x0000002C,
    0x0000002C, 0x00000000, 0x00000001, 0x00000002, 0x0005008E, 0x0000002B,
    0x0000002F, 0x0000002D, 0x0000002E, 0x00050051, 0x00000006, 0x00000031,
    0x0000002F, 0x00000000, 0x00050051, 0x00000006, 0x00000032, 0x0000002F,
    0x00000001, 0x00050051, 0x00000006, 0x00000033, 0x0000002F, 0x00000002,
    0x00070050, 0x00000007, 0x00000034, 0x00000031, 0x00000032, 0x00000033,
    0x00000030, 0x000500AF, 0x00000014, 0x00000037, 0x00000010, 0x00000036,
    0x000300F7, 0x00000039, 0x00000002, 0x000400FA, 0x00000037, 0x00000038,
    0x00000039, 0x000200F8, 0x00000038, 0x00050041, 0x0000003A, 0x0000003B,
    0x0000002A, 0x00000026, 0x0004003D, 0x00000006, 0x0000003C, 0x0000003B,
    0x00050041, 0x0000003A, 0x0000003E, 0x0000002A, 0x0000003D, 0x0004003D,
    0x00000006, 0x0000003F, 0x0000003E, 0x00050085, 0x00000006, 0x00000040,
    0x0000003F, 0x0000001B, 0x00050081, 0x00000006, 0x00000042, 0x00000040,
    0x00000041, 0x00050041, 0x0000003A, 0x00000043, 0x0000002A, 0x00000022,
    0x0004003D, 0x00000006, 0x00000044, 0x00000043, 0x00050085, 0x00000006,
    0x00000045, 0x00000044, 0x0000002E, 0x00050081, 0x00000006, 0x00000047,
    0x00000045, 0x00000046, 0x00070050, 0x00000007, 0x00000048, 0x0000003C,
    0x00000042, 0x00000047, 0x00000030, 0x000200F9, 0x00000039, 0x000200F8,
    0x00000039, 0x000700F5, 0x00000007, 0x00000058, 0x00000034, 0x00000017,
    0x00000048, 0x00000038, 0x00050041, 0x0000004E, 0x0000004F, 0x0000004C,
    0x00000013, 0x0003003E, 0x0000004F, 0x00000057, 0x0003003E, 0x00000050,
    0x00000058, 0x000100FD, 0x00010038,
};

/// glslc's own output, without -O: `outputsFragment`, the colour stored
/// in both arms of a selection and loaded and stored again after it
/// (since 1.70).
///
/// ```glsl
/// #version 450
/// // FacetBoth's "shipped outputs" (facet 1.206), without -O: the colour
/// // stored in both arms of a selection, a float of it again in one, and its
/// // alpha loaded and stored after the merge.
/// layout(location = 0) in vec4 v;
/// layout(location = 0) out vec4 o;
/// void main() {
///     if (v.x < 0.5) {
///         o = vec4(v.y, v.z * v.w, 0.25, 1.0);
///     } else {
///         o = v * 0.5;
///         o.b = v.z;
///     }
///     o.a = o.a * 0.75 + 0.125;
/// }
/// ```
///
/// ```sh
/// glslc -fshader-stage=frag shipped_outputs.frag -o shipped_outputs.spv   # 281 words
/// spirv-val --target-env vulkan1.0 shipped_outputs.spv   # no output, and 0
/// ```
const shipped_outputs = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000031, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x00000015, 0x00030010,
    0x00000004, 0x00000007, 0x00030003, 0x00000002, 0x000001C2, 0x000A0004,
    0x475F4C47, 0x4C474F4F, 0x70635F45, 0x74735F70, 0x5F656C79, 0x656E696C,
    0x7269645F, 0x69746365, 0x00006576, 0x00080004, 0x475F4C47, 0x4C474F4F,
    0x6E695F45, 0x64756C63, 0x69645F65, 0x74636572, 0x00657669, 0x00040005,
    0x00000004, 0x6E69616D, 0x00000000, 0x00030005, 0x00000009, 0x00000076,
    0x00030005, 0x00000015, 0x0000006F, 0x00040047, 0x00000009, 0x0000001E,
    0x00000000, 0x00040047, 0x00000015, 0x0000001E, 0x00000000, 0x00020013,
    0x00000002, 0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006,
    0x00000020, 0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020,
    0x00000008, 0x00000001, 0x00000007, 0x0004003B, 0x00000008, 0x00000009,
    0x00000001, 0x00040015, 0x0000000A, 0x00000020, 0x00000000, 0x0004002B,
    0x0000000A, 0x0000000B, 0x00000000, 0x00040020, 0x0000000C, 0x00000001,
    0x00000006, 0x0004002B, 0x00000006, 0x0000000F, 0x3F000000, 0x00020014,
    0x00000010, 0x00040020, 0x00000014, 0x00000003, 0x00000007, 0x0004003B,
    0x00000014, 0x00000015, 0x00000003, 0x0004002B, 0x0000000A, 0x00000016,
    0x00000001, 0x0004002B, 0x0000000A, 0x00000019, 0x00000002, 0x0004002B,
    0x0000000A, 0x0000001C, 0x00000003, 0x0004002B, 0x00000006, 0x00000020,
    0x3E800000, 0x0004002B, 0x00000006, 0x00000021, 0x3F800000, 0x00040020,
    0x00000028, 0x00000003, 0x00000006, 0x0004002B, 0x00000006, 0x0000002C,
    0x3F400000, 0x0004002B, 0x00000006, 0x0000002E, 0x3E000000, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x00050041, 0x0000000C, 0x0000000D, 0x00000009, 0x0000000B, 0x0004003D,
    0x00000006, 0x0000000E, 0x0000000D, 0x000500B8, 0x00000010, 0x00000011,
    0x0000000E, 0x0000000F, 0x000300F7, 0x00000013, 0x00000000, 0x000400FA,
    0x00000011, 0x00000012, 0x00000023, 0x000200F8, 0x00000012, 0x00050041,
    0x0000000C, 0x00000017, 0x00000009, 0x00000016, 0x0004003D, 0x00000006,
    0x00000018, 0x00000017, 0x00050041, 0x0000000C, 0x0000001A, 0x00000009,
    0x00000019, 0x0004003D, 0x00000006, 0x0000001B, 0x0000001A, 0x00050041,
    0x0000000C, 0x0000001D, 0x00000009, 0x0000001C, 0x0004003D, 0x00000006,
    0x0000001E, 0x0000001D, 0x00050085, 0x00000006, 0x0000001F, 0x0000001B,
    0x0000001E, 0x00070050, 0x00000007, 0x00000022, 0x00000018, 0x0000001F,
    0x00000020, 0x00000021, 0x0003003E, 0x00000015, 0x00000022, 0x000200F9,
    0x00000013, 0x000200F8, 0x00000023, 0x0004003D, 0x00000007, 0x00000024,
    0x00000009, 0x0005008E, 0x00000007, 0x00000025, 0x00000024, 0x0000000F,
    0x0003003E, 0x00000015, 0x00000025, 0x00050041, 0x0000000C, 0x00000026,
    0x00000009, 0x00000019, 0x0004003D, 0x00000006, 0x00000027, 0x00000026,
    0x00050041, 0x00000028, 0x00000029, 0x00000015, 0x00000019, 0x0003003E,
    0x00000029, 0x00000027, 0x000200F9, 0x00000013, 0x000200F8, 0x00000013,
    0x00050041, 0x00000028, 0x0000002A, 0x00000015, 0x0000001C, 0x0004003D,
    0x00000006, 0x0000002B, 0x0000002A, 0x00050085, 0x00000006, 0x0000002D,
    0x0000002B, 0x0000002C, 0x00050081, 0x00000006, 0x0000002F, 0x0000002D,
    0x0000002E, 0x00050041, 0x00000028, 0x00000030, 0x00000015, 0x0000001C,
    0x0003003E, 0x00000030, 0x0000002F, 0x000100FD, 0x00010038,
};

/// glslc's own output, without -O: `vertexOutputsVertex`, floats of the
/// place and the colour stored again in arms, one of them kept a branch by
/// DontFlatten (since 1.70).
///
/// ```glsl
/// #version 450
/// #extension GL_EXT_control_flow_attributes : require
/// // FacetBoth's "shipped vertex outputs" (facet 1.206), without -O: the
/// // place and the colour stored, then floats of each again in an arm the
/// // back end flattens, the place's x in one [[dont_flatten]] keeps a branch,
/// // and the colour's alpha loaded and stored after the merges.
/// layout(location = 0) in vec4 p;
/// layout(location = 1) in vec4 c;
/// layout(location = 0) out vec4 color;
/// void main() {
///     gl_Position = p;
///     color = c;
///     if (p.x > 0.0) {
///         gl_Position.y = p.y * 0.75 - 0.125;
///         color.rgb = c.bgr;
///     }
///     [[dont_flatten]] if ((gl_VertexIndex & 1) == 0) {
///         gl_Position.x = p.x * 0.75 + 0.0625;
///     }
///     color.a = color.a * 0.5 + 0.25;
/// }
/// ```
///
/// ```sh
/// glslc -fshader-stage=vert shipped_vertex_outputs.vert -o shipped_vertex_outputs.spv   # 495 words
/// spirv-val --target-env vulkan1.0 shipped_vertex_outputs.spv   # no output, and 0
/// ```
const shipped_vertex_outputs = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000049, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x000A000F, 0x00000000,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000D, 0x00000011, 0x00000015,
    0x00000016, 0x00000034, 0x00030003, 0x00000002, 0x000001C2, 0x00090004,
    0x455F4C47, 0x635F5458, 0x72746E6F, 0x665F6C6F, 0x5F776F6C, 0x72747461,
    0x74756269, 0x00007365, 0x000A0004, 0x475F4C47, 0x4C474F4F, 0x70635F45,
    0x74735F70, 0x5F656C79, 0x656E696C, 0x7269645F, 0x69746365, 0x00006576,
    0x00080004, 0x475F4C47, 0x4C474F4F, 0x6E695F45, 0x64756C63, 0x69645F65,
    0x74636572, 0x00657669, 0x00040005, 0x00000004, 0x6E69616D, 0x00000000,
    0x00060005, 0x0000000B, 0x505F6C67, 0x65567265, 0x78657472, 0x00000000,
    0x00060006, 0x0000000B, 0x00000000, 0x505F6C67, 0x7469736F, 0x006E6F69,
    0x00070006, 0x0000000B, 0x00000001, 0x505F6C67, 0x746E696F, 0x657A6953,
    0x00000000, 0x00070006, 0x0000000B, 0x00000002, 0x435F6C67, 0x4470696C,
    0x61747369, 0x0065636E, 0x00070006, 0x0000000B, 0x00000003, 0x435F6C67,
    0x446C6C75, 0x61747369, 0x0065636E, 0x00030005, 0x0000000D, 0x00000000,
    0x00030005, 0x00000011, 0x00000070, 0x00040005, 0x00000015, 0x6F6C6F63,
    0x00000072, 0x00030005, 0x00000016, 0x00000063, 0x00060005, 0x00000034,
    0x565F6C67, 0x65747265, 0x646E4978, 0x00007865, 0x00030047, 0x0000000B,
    0x00000002, 0x00050048, 0x0000000B, 0x00000000, 0x0000000B, 0x00000000,
    0x00050048, 0x0000000B, 0x00000001, 0x0000000B, 0x00000001, 0x00050048,
    0x0000000B, 0x00000002, 0x0000000B, 0x00000003, 0x00050048, 0x0000000B,
    0x00000003, 0x0000000B, 0x00000004, 0x00040047, 0x00000011, 0x0000001E,
    0x00000000, 0x00040047, 0x00000015, 0x0000001E, 0x00000000, 0x00040047,
    0x00000016, 0x0000001E, 0x00000001, 0x00040047, 0x00000034, 0x0000000B,
    0x0000002A, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040015, 0x00000008, 0x00000020, 0x00000000, 0x0004002B,
    0x00000008, 0x00000009, 0x00000001, 0x0004001C, 0x0000000A, 0x00000006,
    0x00000009, 0x0006001E, 0x0000000B, 0x00000007, 0x00000006, 0x0000000A,
    0x0000000A, 0x00040020, 0x0000000C, 0x00000003, 0x0000000B, 0x0004003B,
    0x0000000C, 0x0000000D, 0x00000003, 0x00040015, 0x0000000E, 0x00000020,
    0x00000001, 0x0004002B, 0x0000000E, 0x0000000F, 0x00000000, 0x00040020,
    0x00000010, 0x00000001, 0x00000007, 0x0004003B, 0x00000010, 0x00000011,
    0x00000001, 0x00040020, 0x00000013, 0x00000003, 0x00000007, 0x0004003B,
    0x00000013, 0x00000015, 0x00000003, 0x0004003B, 0x00000010, 0x00000016,
    0x00000001, 0x0004002B, 0x00000008, 0x00000018, 0x00000000, 0x00040020,
    0x00000019, 0x00000001, 0x00000006, 0x0004002B, 0x00000006, 0x0000001C,
    0x00000000, 0x00020014, 0x0000001D, 0x0004002B, 0x00000006, 0x00000023,
    0x3F400000, 0x0004002B, 0x00000006, 0x00000025, 0x3E000000, 0x00040020,
    0x00000027, 0x00000003, 0x00000006, 0x00040017, 0x00000029, 0x00000006,
    0x00000003, 0x0004002B, 0x00000008, 0x00000030, 0x00000002, 0x00040020,
    0x00000033, 0x00000001, 0x0000000E, 0x0004003B, 0x00000033, 0x00000034,
    0x00000001, 0x0004002B, 0x0000000E, 0x00000036, 0x00000001, 0x0004002B,
    0x00000006, 0x0000003E, 0x3D800000, 0x0004002B, 0x00000008, 0x00000041,
    0x00000003, 0x0004002B, 0x00000006, 0x00000044, 0x3F000000, 0x0004002B,
    0x00000006, 0x00000046, 0x3E800000, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x00000012, 0x00000011, 0x00050041, 0x00000013, 0x00000014, 0x0000000D,
    0x0000000F, 0x0003003E, 0x00000014, 0x00000012, 0x0004003D, 0x00000007,
    0x00000017, 0x00000016, 0x0003003E, 0x00000015, 0x00000017, 0x00050041,
    0x00000019, 0x0000001A, 0x00000011, 0x00000018, 0x0004003D, 0x00000006,
    0x0000001B, 0x0000001A, 0x000500BA, 0x0000001D, 0x0000001E, 0x0000001B,
    0x0000001C, 0x000300F7, 0x00000020, 0x00000000, 0x000400FA, 0x0000001E,
    0x0000001F, 0x00000020, 0x000200F8, 0x0000001F, 0x00050041, 0x00000019,
    0x00000021, 0x00000011, 0x00000009, 0x0004003D, 0x00000006, 0x00000022,
    0x00000021, 0x00050085, 0x00000006, 0x00000024, 0x00000022, 0x00000023,
    0x00050083, 0x00000006, 0x00000026, 0x00000024, 0x00000025, 0x00060041,
    0x00000027, 0x00000028, 0x0000000D, 0x0000000F, 0x00000009, 0x0003003E,
    0x00000028, 0x00000026, 0x0004003D, 0x00000007, 0x0000002A, 0x00000016,
    0x0008004F, 0x00000029, 0x0000002B, 0x0000002A, 0x0000002A, 0x00000002,
    0x00000001, 0x00000000, 0x00050041, 0x00000027, 0x0000002C, 0x00000015,
    0x00000018, 0x00050051, 0x00000006, 0x0000002D, 0x0000002B, 0x00000000,
    0x0003003E, 0x0000002C, 0x0000002D, 0x00050041, 0x00000027, 0x0000002E,
    0x00000015, 0x00000009, 0x00050051, 0x00000006, 0x0000002F, 0x0000002B,
    0x00000001, 0x0003003E, 0x0000002E, 0x0000002F, 0x00050041, 0x00000027,
    0x00000031, 0x00000015, 0x00000030, 0x00050051, 0x00000006, 0x00000032,
    0x0000002B, 0x00000002, 0x0003003E, 0x00000031, 0x00000032, 0x000200F9,
    0x00000020, 0x000200F8, 0x00000020, 0x0004003D, 0x0000000E, 0x00000035,
    0x00000034, 0x000500C7, 0x0000000E, 0x00000037, 0x00000035, 0x00000036,
    0x000500AA, 0x0000001D, 0x00000038, 0x00000037, 0x0000000F, 0x000300F7,
    0x0000003A, 0x00000002, 0x000400FA, 0x00000038, 0x00000039, 0x0000003A,
    0x000200F8, 0x00000039, 0x00050041, 0x00000019, 0x0000003B, 0x00000011,
    0x00000018, 0x0004003D, 0x00000006, 0x0000003C, 0x0000003B, 0x00050085,
    0x00000006, 0x0000003D, 0x0000003C, 0x00000023, 0x00050081, 0x00000006,
    0x0000003F, 0x0000003D, 0x0000003E, 0x00060041, 0x00000027, 0x00000040,
    0x0000000D, 0x0000000F, 0x00000018, 0x0003003E, 0x00000040, 0x0000003F,
    0x000200F9, 0x0000003A, 0x000200F8, 0x0000003A, 0x00050041, 0x00000027,
    0x00000042, 0x00000015, 0x00000041, 0x0004003D, 0x00000006, 0x00000043,
    0x00000042, 0x00050085, 0x00000006, 0x00000045, 0x00000043, 0x00000044,
    0x00050081, 0x00000006, 0x00000047, 0x00000045, 0x00000046, 0x00050041,
    0x00000027, 0x00000048, 0x00000015, 0x00000041, 0x0003003E, 0x00000048,
    0x00000047, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_inverse_trig: what
/// `inverseTrigOf` on the cores: Asin and Acos of vec2s, Atan and Atan2,
/// which the V3D lowers as Mesa does, to approximations of its own
/// (since 1.60).
///
/// ```glsl
/// #version 450
/// // facet 1.196: GLSL.std.450's Asin and Acos of a vec2, Atan and Atan2 of
/// // the colour made -1 to 1, as vtn_glsl450.c builds them (nir_asin,
/// // nir_acos, nir_atan, nir_atan2), each mapped back into 0 to 1.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 2.0 - 1.0;
///     vec2 s = asin(c.xy) * 0.3183099 + 0.5;
///     vec2 o = acos(c.yz) * 0.3183099;
///     outColor = vec4(s.x * 0.5 + o.y * 0.5, s.y * 0.5 + o.x * 0.5, atan(c.z * 4.0) * 0.3183099 + 0.5, atan(c.w, c.x) * 0.1591549 + 0.5);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag inverse_trig.frag -o inverse_trig.spv   # 269 words
/// spirv-val --target-env vulkan1.0 inverse_trig.spv   # no output, and 0
/// ```
const shipped_inverse_trig = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000053, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000023, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000023, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40000000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3F800000, 0x00040017, 0x00000012, 0x00000006, 0x00000002,
    0x0004002B, 0x00000006, 0x00000018, 0x3EA2F984, 0x0004002B, 0x00000006,
    0x0000001A, 0x3F000000, 0x00040020, 0x00000022, 0x00000003, 0x00000007,
    0x0004003B, 0x00000022, 0x00000023, 0x00000003, 0x0004002B, 0x00000006,
    0x00000039, 0x40800000, 0x0004002B, 0x00000006, 0x00000044, 0x3E22F981,
    0x0007002C, 0x00000007, 0x0000004F, 0x0000000F, 0x0000000F, 0x0000000F,
    0x0000000F, 0x0005002C, 0x00000012, 0x00000050, 0x0000001A, 0x0000001A,
    0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8,
    0x00000005, 0x0004003D, 0x00000007, 0x0000000C, 0x0000000B, 0x0005008E,
    0x00000007, 0x0000000E, 0x0000000C, 0x0000000D, 0x00050083, 0x00000007,
    0x00000011, 0x0000000E, 0x0000004F, 0x0007004F, 0x00000012, 0x00000016,
    0x00000011, 0x00000011, 0x00000000, 0x00000001, 0x0006000C, 0x00000012,
    0x00000017, 0x00000001, 0x00000010, 0x00000016, 0x0005008E, 0x00000012,
    0x00000019, 0x00000017, 0x00000018, 0x00050081, 0x00000012, 0x0000001C,
    0x00000019, 0x00000050, 0x0007004F, 0x00000012, 0x0000001F, 0x00000011,
    0x00000011, 0x00000001, 0x00000002, 0x0006000C, 0x00000012, 0x00000020,
    0x00000001, 0x00000011, 0x0000001F, 0x0005008E, 0x00000012, 0x00000021,
    0x00000020, 0x00000018, 0x00050051, 0x00000006, 0x00000028, 0x0000001C,
    0x00000000, 0x00050051, 0x00000006, 0x0000002C, 0x00000021, 0x00000001,
    0x00050081, 0x00000006, 0x00000051, 0x00000028, 0x0000002C, 0x00050085,
    0x00000006, 0x0000002E, 0x0000001A, 0x00000051, 0x00050051, 0x00000006,
    0x00000030, 0x0000001C, 0x00000001, 0x00050051, 0x00000006, 0x00000033,
    0x00000021, 0x00000000, 0x00050081, 0x00000006, 0x00000052, 0x00000030,
    0x00000033, 0x00050085, 0x00000006, 0x00000035, 0x0000001A, 0x00000052,
    0x00050051, 0x00000006, 0x00000038, 0x00000011, 0x00000002, 0x00050085,
    0x00000006, 0x0000003A, 0x00000038, 0x00000039, 0x0006000C, 0x00000006,
    0x0000003B, 0x00000001, 0x00000012, 0x0000003A, 0x00050085, 0x00000006,
    0x0000003C, 0x0000003B, 0x00000018, 0x00050081, 0x00000006, 0x0000003D,
    0x0000003C, 0x0000001A, 0x00050051, 0x00000006, 0x00000040, 0x00000011,
    0x00000003, 0x00050051, 0x00000006, 0x00000042, 0x00000011, 0x00000000,
    0x0007000C, 0x00000006, 0x00000043, 0x00000001, 0x00000019, 0x00000040,
    0x00000042, 0x00050085, 0x00000006, 0x00000045, 0x00000043, 0x00000044,
    0x00050081, 0x00000006, 0x00000046, 0x00000045, 0x0000001A, 0x00070050,
    0x00000007, 0x00000047, 0x0000002E, 0x00000035, 0x0000003D, 0x00000046,
    0x0003003E, 0x00000023, 0x00000047, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_hyperbolic: what
/// `hyperbolicOf` on the cores: Sinh, Cosh, Tanh, Asinh, Acosh and Atanh
/// (since 1.60).
///
/// ```glsl
/// #version 450
/// // facet 1.196: GLSL.std.450's Sinh, Cosh, Tanh, Asinh, Acosh and Atanh
/// // of the colour made -1 to 1, as vtn_glsl450.c builds them, each mapped
/// // back into 0 to 1 and two to a channel.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 2.0 - 1.0;
///     float s = sinh(c.x) * 0.4 + 0.5;
///     float h = cosh(c.y) * 0.5 - 0.25;
///     float t = tanh(c.z * 3.0) * 0.5 + 0.5;
///     float a = asinh(c.w * 2.0) * 0.3 + 0.5;
///     float b = acosh(color.x + 1.0) * 0.7;
///     float d = atanh(c.y * 0.9) * 0.3 + 0.5;
///     outColor = vec4(s * 0.5 + h * 0.5, t, a * 0.5 + b * 0.5, d);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag hyperbolic.frag -o hyperbolic.spv   # 305 words
/// spirv-val --target-env vulkan1.0 hyperbolic.spv   # no output, and 0
/// ```
const shipped_hyperbolic = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000060, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000048, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000048, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40000000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3F800000, 0x00040015, 0x00000014, 0x00000020, 0x00000000,
    0x0004002B, 0x00000014, 0x00000015, 0x00000000, 0x0004002B, 0x00000006,
    0x00000019, 0x3ECCCCCD, 0x0004002B, 0x00000006, 0x0000001B, 0x3F000000,
    0x0004002B, 0x00000006, 0x00000023, 0x3E800000, 0x0004002B, 0x00000006,
    0x00000029, 0x40400000, 0x0004002B, 0x00000006, 0x00000034, 0x3E99999A,
    0x00040020, 0x00000038, 0x00000001, 0x00000006, 0x0004002B, 0x00000006,
    0x00000042, 0x3F666666, 0x00040020, 0x00000047, 0x00000003, 0x00000007,
    0x0004003B, 0x00000047, 0x00000048, 0x00000003, 0x0007002C, 0x00000007,
    0x0000005B, 0x0000000F, 0x0000000F, 0x0000000F, 0x0000000F, 0x0004002B,
    0x00000006, 0x0000005D, 0x3EB33333, 0x00050036, 0x00000002, 0x00000004,
    0x00000000, 0x00000003, 0x000200F8, 0x00000005, 0x0004003D, 0x00000007,
    0x0000000C, 0x0000000B, 0x0005008E, 0x00000007, 0x0000000E, 0x0000000C,
    0x0000000D, 0x00050083, 0x00000007, 0x00000011, 0x0000000E, 0x0000005B,
    0x00050051, 0x00000006, 0x00000017, 0x00000011, 0x00000000, 0x0006000C,
    0x00000006, 0x00000018, 0x00000001, 0x00000013, 0x00000017, 0x00050085,
    0x00000006, 0x0000001A, 0x00000018, 0x00000019, 0x00050051, 0x00000006,
    0x00000020, 0x00000011, 0x00000001, 0x0006000C, 0x00000006, 0x00000021,
    0x00000001, 0x00000014, 0x00000020, 0x00050085, 0x00000006, 0x00000022,
    0x00000021, 0x0000001B, 0x00050051, 0x00000006, 0x00000028, 0x00000011,
    0x00000002, 0x00050085, 0x00000006, 0x0000002A, 0x00000028, 0x00000029,
    0x0006000C, 0x00000006, 0x0000002B, 0x00000001, 0x00000015, 0x0000002A,
    0x00050085, 0x00000006, 0x0000002C, 0x0000002B, 0x0000001B, 0x00050081,
    0x00000006, 0x0000002D, 0x0000002C, 0x0000001B, 0x00050051, 0x00000006,
    0x00000031, 0x00000011, 0x00000003, 0x00050085, 0x00000006, 0x00000032,
    0x00000031, 0x0000000D, 0x0006000C, 0x00000006, 0x00000033, 0x00000001,
    0x00000016, 0x00000032, 0x00050085, 0x00000006, 0x00000035, 0x00000033,
    0x00000034, 0x00050081, 0x00000006, 0x00000036, 0x00000035, 0x0000001B,
    0x00050041, 0x00000038, 0x00000039, 0x0000000B, 0x00000015, 0x0004003D,
    0x00000006, 0x0000003A, 0x00000039, 0x00050081, 0x00000006, 0x0000003B,
    0x0000003A, 0x0000000F, 0x0006000C, 0x00000006, 0x0000003C, 0x00000001,
    0x00000017, 0x0000003B, 0x00050085, 0x00000006, 0x00000043, 0x00000020,
    0x00000042, 0x0006000C, 0x00000006, 0x00000044, 0x00000001, 0x00000018,
    0x00000043, 0x00050085, 0x00000006, 0x00000045, 0x00000044, 0x00000034,
    0x00050081, 0x00000006, 0x00000046, 0x00000045, 0x0000001B, 0x00050081,
    0x00000006, 0x0000005F, 0x0000001A, 0x00000022, 0x00050081, 0x00000006,
    0x0000005C, 0x00000023, 0x0000005F, 0x00050085, 0x00000006, 0x0000004D,
    0x0000001B, 0x0000005C, 0x00050085, 0x00000006, 0x00000050, 0x00000036,
    0x0000001B, 0x00050085, 0x00000006, 0x00000052, 0x0000003C, 0x0000005D,
    0x00050081, 0x00000006, 0x00000053, 0x00000050, 0x00000052, 0x00070050,
    0x00000007, 0x00000055, 0x0000004D, 0x0000002D, 0x00000053, 0x00000046,
    0x0003003E, 0x00000048, 0x00000055, 0x000100FD, 0x00010038,
};

/// glslc's own output, at -O, the V3D's host tests' glslc_geometry: what
/// `geometryOf` on the cores: Cross, Reflect, FaceForward, Refract and Fma
/// (since 1.60).
///
/// ```glsl
/// #version 450
/// // facet 1.196: GLSL.std.450's Cross, Reflect, FaceForward, Refract and
/// // Fma, of a normal and a direction the colour turns, as vtn_glsl450.c
/// // builds them; FaceForward's Nref the colour's blue and alpha, so that
/// // some pixels face each way, and Refract's eta 1.5, so that some reflect
/// // whole.
/// layout(location = 0) in vec4 color;
/// layout(location = 0) out vec4 outColor;
/// void main() {
///     vec4 c = color * 2.0 - 1.0;
///     vec3 n = normalize(vec3(c.x, c.y, 1.0));
///     vec3 i = normalize(vec3(c.w, -0.5, -1.0));
///     vec3 x = cross(n, i);
///     vec3 r = reflect(i, n);
///     vec3 f = faceforward(n, i, vec3(c.z, c.w, 0.0));
///     vec3 t = refract(i, n, 1.5);
///     outColor = vec4(x.x * 0.5 + 0.5, r.y * 0.25 + f.z * 0.25 + 0.5, fma(t.x, 0.375, 0.5), t.z * 0.25 + x.z * 0.25 + 0.5);
/// }
/// ```
///
/// ```sh
/// glslc -O -fshader-stage=frag geometry.frag -o geometry.spv   # 300 words
/// spirv-val --target-env vulkan1.0 geometry.spv   # no output, and 0
/// ```
const shipped_geometry = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000006A, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000040, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x0000000B, 0x0000001E, 0x00000000,
    0x00040047, 0x00000040, 0x0000001E, 0x00000000, 0x00020013, 0x00000002,
    0x00030021, 0x00000003, 0x00000002, 0x00030016, 0x00000006, 0x00000020,
    0x00040017, 0x00000007, 0x00000006, 0x00000004, 0x00040020, 0x0000000A,
    0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001,
    0x0004002B, 0x00000006, 0x0000000D, 0x40000000, 0x0004002B, 0x00000006,
    0x0000000F, 0x3F800000, 0x00040017, 0x00000012, 0x00000006, 0x00000003,
    0x0004002B, 0x00000006, 0x00000023, 0xBF000000, 0x0004002B, 0x00000006,
    0x00000024, 0xBF800000, 0x0004002B, 0x00000006, 0x00000037, 0x00000000,
    0x0004002B, 0x00000006, 0x0000003D, 0x3FC00000, 0x00040020, 0x0000003F,
    0x00000003, 0x00000007, 0x0004003B, 0x0000003F, 0x00000040, 0x00000003,
    0x0004002B, 0x00000006, 0x00000043, 0x3F000000, 0x0004002B, 0x00000006,
    0x00000048, 0x3E800000, 0x0004002B, 0x00000006, 0x00000051, 0x3EC00000,
    0x0007002C, 0x00000007, 0x00000067, 0x0000000F, 0x0000000F, 0x0000000F,
    0x0000000F, 0x00050036, 0x00000002, 0x00000004, 0x00000000, 0x00000003,
    0x000200F8, 0x00000005, 0x0004003D, 0x00000007, 0x0000000C, 0x0000000B,
    0x0005008E, 0x00000007, 0x0000000E, 0x0000000C, 0x0000000D, 0x00050083,
    0x00000007, 0x00000011, 0x0000000E, 0x00000067, 0x00050051, 0x00000006,
    0x00000019, 0x00000011, 0x00000000, 0x00050051, 0x00000006, 0x0000001C,
    0x00000011, 0x00000001, 0x00060050, 0x00000012, 0x0000001D, 0x00000019,
    0x0000001C, 0x0000000F, 0x0006000C, 0x00000012, 0x0000001E, 0x00000001,
    0x00000045, 0x0000001D, 0x00050051, 0x00000006, 0x00000022, 0x00000011,
    0x00000003, 0x00060050, 0x00000012, 0x00000025, 0x00000022, 0x00000023,
    0x00000024, 0x0006000C, 0x00000012, 0x00000026, 0x00000001, 0x00000045,
    0x00000025, 0x0007000C, 0x00000012, 0x0000002A, 0x00000001, 0x00000044,
    0x0000001E, 0x00000026, 0x0007000C, 0x00000012, 0x0000002E, 0x00000001,
    0x00000047, 0x00000026, 0x0000001E, 0x00050051, 0x00000006, 0x00000034,
    0x00000011, 0x00000002, 0x00060050, 0x00000012, 0x00000038, 0x00000034,
    0x00000022, 0x00000037, 0x0008000C, 0x00000012, 0x00000039, 0x00000001,
    0x00000046, 0x0000001E, 0x00000026, 0x00000038, 0x0008000C, 0x00000012,
    0x0000003E, 0x00000001, 0x00000048, 0x00000026, 0x0000001E, 0x0000003D,
    0x00050051, 0x00000006, 0x00000042, 0x0000002A, 0x00000000, 0x00050085,
    0x00000006, 0x00000044, 0x00000042, 0x00000043, 0x00050081, 0x00000006,
    0x00000045, 0x00000044, 0x00000043, 0x00050051, 0x00000006, 0x00000047,
    0x0000002E, 0x00000001, 0x00050051, 0x00000006, 0x0000004B, 0x00000039,
    0x00000002, 0x00050081, 0x00000006, 0x00000068, 0x00000047, 0x0000004B,
    0x00050085, 0x00000006, 0x0000004D, 0x00000048, 0x00000068, 0x00050081,
    0x00000006, 0x0000004E, 0x0000004D, 0x00000043, 0x00050051, 0x00000006,
    0x00000050, 0x0000003E, 0x00000000, 0x0008000C, 0x00000006, 0x00000052,
    0x00000001, 0x00000032, 0x00000050, 0x00000051, 0x00000043, 0x00050051,
    0x00000006, 0x00000054, 0x0000003E, 0x00000002, 0x00050051, 0x00000006,
    0x00000057, 0x0000002A, 0x00000002, 0x00050081, 0x00000006, 0x00000069,
    0x00000054, 0x00000057, 0x00050085, 0x00000006, 0x00000059, 0x00000048,
    0x00000069, 0x00050081, 0x00000006, 0x0000005A, 0x00000059, 0x00000043,
    0x00070050, 0x00000007, 0x0000005B, 0x00000045, 0x0000004E, 0x00000052,
    0x0000005A, 0x0003003E, 0x00000040, 0x0000005B, 0x000100FD, 0x00010038,
};

const shipped_noperspective = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x0000000D, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x00000009, 0x0000000B, 0x00030010,
    0x00000004, 0x00000007, 0x00040047, 0x00000009, 0x0000001E, 0x00000000,
    0x00030047, 0x0000000B, 0x0000000D, 0x00040047, 0x0000000B, 0x0000001E,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040020, 0x00000008, 0x00000003, 0x00000007, 0x0004003B,
    0x00000008, 0x00000009, 0x00000003, 0x00040020, 0x0000000A, 0x00000001,
    0x00000007, 0x0004003B, 0x0000000A, 0x0000000B, 0x00000001, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003D, 0x00000007, 0x0000000C, 0x0000000B, 0x0003003E, 0x00000009,
    0x0000000C, 0x000100FD, 0x00010038,
};

/// glslc's own output for `Shipped.Branched`'s GLSL without -O, which the
/// V3D's host tests hold to compile to the program of glslc's optimized
/// module, word for word: `c` and `k` in variables of the function's own,
/// floats of `c` stored through access chains in the arms (since 1.23).
///
/// ```sh
/// glslc -fshader-stage=frag branch.frag -o branch_O0.spv   # 454 words
/// spirv-val --target-env vulkan1.0 branch_O0.spv         # no output, and 0
/// ```
const branch_unoptimized = [_]u32{
    0x07230203, 0x00010000, 0x000D000B, 0x00000050, 0x00000000, 0x00020011,
    0x00000001, 0x0006000B, 0x00000001, 0x4C534C47, 0x6474732E, 0x3035342E,
    0x00000000, 0x0003000E, 0x00000000, 0x00000001, 0x0007000F, 0x00000004,
    0x00000004, 0x6E69616D, 0x00000000, 0x0000000B, 0x00000047, 0x00030010,
    0x00000004, 0x00000007, 0x00030003, 0x00000002, 0x000001C2, 0x000A0004,
    0x475F4C47, 0x4C474F4F, 0x70635F45, 0x74735F70, 0x5F656C79, 0x656E696C,
    0x7269645F, 0x69746365, 0x00006576, 0x00080004, 0x475F4C47, 0x4C474F4F,
    0x6E695F45, 0x64756C63, 0x69645F65, 0x74636572, 0x00657669, 0x00040005,
    0x00000004, 0x6E69616D, 0x00000000, 0x00030005, 0x00000009, 0x00000063,
    0x00040005, 0x0000000B, 0x6C6F6376, 0x0000726F, 0x00030005, 0x00000033,
    0x0000006B, 0x00040005, 0x00000047, 0x6C6F636F, 0x0000726F, 0x00040047,
    0x0000000B, 0x0000001E, 0x00000000, 0x00040047, 0x00000047, 0x0000001E,
    0x00000000, 0x00020013, 0x00000002, 0x00030021, 0x00000003, 0x00000002,
    0x00030016, 0x00000006, 0x00000020, 0x00040017, 0x00000007, 0x00000006,
    0x00000004, 0x00040020, 0x00000008, 0x00000007, 0x00000007, 0x00040020,
    0x0000000A, 0x00000001, 0x00000007, 0x0004003B, 0x0000000A, 0x0000000B,
    0x00000001, 0x00040015, 0x0000000D, 0x00000020, 0x00000000, 0x0004002B,
    0x0000000D, 0x0000000E, 0x00000000, 0x00040020, 0x0000000F, 0x00000001,
    0x00000006, 0x0004002B, 0x00000006, 0x00000012, 0x3F000000, 0x00020014,
    0x00000013, 0x0004002B, 0x0000000D, 0x00000017, 0x00000001, 0x0004002B,
    0x00000006, 0x0000001A, 0x40400000, 0x00040020, 0x0000001F, 0x00000007,
    0x00000006, 0x0004002B, 0x0000000D, 0x00000021, 0x00000002, 0x0004002B,
    0x0000000D, 0x00000024, 0x00000003, 0x0004002B, 0x00000006, 0x0000002C,
    0x3E800000, 0x0004002B, 0x00000006, 0x0000003C, 0x40000000, 0x0004002B,
    0x00000006, 0x0000003E, 0x3DCCCCCD, 0x00040020, 0x00000046, 0x00000003,
    0x00000007, 0x0004003B, 0x00000046, 0x00000047, 0x00000003, 0x00050036,
    0x00000002, 0x00000004, 0x00000000, 0x00000003, 0x000200F8, 0x00000005,
    0x0004003B, 0x00000008, 0x00000009, 0x00000007, 0x0004003B, 0x0000001F,
    0x00000033, 0x00000007, 0x0004003B, 0x0000001F, 0x00000037, 0x00000007,
    0x0004003D, 0x00000007, 0x0000000C, 0x0000000B, 0x0003003E, 0x00000009,
    0x0000000C, 0x00050041, 0x0000000F, 0x00000010, 0x0000000B, 0x0000000E,
    0x0004003D, 0x00000006, 0x00000011, 0x00000010, 0x000500B8, 0x00000013,
    0x00000014, 0x00000011, 0x00000012, 0x000300F7, 0x00000016, 0x00000000,
    0x000400FA, 0x00000014, 0x00000015, 0x00000029, 0x000200F8, 0x00000015,
    0x00050041, 0x0000000F, 0x00000018, 0x0000000B, 0x00000017, 0x0004003D,
    0x00000006, 0x00000019, 0x00000018, 0x00050085, 0x00000006, 0x0000001B,
    0x00000019, 0x0000001A, 0x0006000C, 0x00000006, 0x0000001C, 0x00000001,
    0x0000000D, 0x0000001B, 0x00050085, 0x00000006, 0x0000001D, 0x0000001C,
    0x00000012, 0x00050081, 0x00000006, 0x0000001E, 0x0000001D, 0x00000012,
    0x00050041, 0x0000001F, 0x00000020, 0x00000009, 0x0000000E, 0x0003003E,
    0x00000020, 0x0000001E, 0x00050041, 0x0000000F, 0x00000022, 0x0000000B,
    0x00000021, 0x0004003D, 0x00000006, 0x00000023, 0x00000022, 0x00050041,
    0x0000000F, 0x00000025, 0x0000000B, 0x00000024, 0x0004003D, 0x00000006,
    0x00000026, 0x00000025, 0x00050085, 0x00000006, 0x00000027, 0x00000023,
    0x00000026, 0x00050041, 0x0000001F, 0x00000028, 0x00000009, 0x00000017,
    0x0003003E, 0x00000028, 0x00000027, 0x000200F9, 0x00000016, 0x000200F8,
    0x00000029, 0x00050041, 0x0000000F, 0x0000002A, 0x0000000B, 0x00000017,
    0x0004003D, 0x00000006, 0x0000002B, 0x0000002A, 0x00050085, 0x00000006,
    0x0000002D, 0x0000002B, 0x0000002C, 0x00050041, 0x0000001F, 0x0000002E,
    0x00000009, 0x0000000E, 0x0003003E, 0x0000002E, 0x0000002D, 0x00050041,
    0x0000000F, 0x0000002F, 0x0000000B, 0x00000021, 0x0004003D, 0x00000006,
    0x00000030, 0x0000002F, 0x0006000C, 0x00000006, 0x00000031, 0x00000001,
    0x0000001F, 0x00000030, 0x00050041, 0x0000001F, 0x00000032, 0x00000009,
    0x00000021, 0x0003003E, 0x00000032, 0x00000031, 0x000200F9, 0x00000016,
    0x000200F8, 0x00000016, 0x00050041, 0x0000000F, 0x00000034, 0x0000000B,
    0x00000024, 0x0004003D, 0x00000006, 0x00000035, 0x00000034, 0x000500BA,
    0x00000013, 0x00000036, 0x00000035, 0x00000012, 0x000300F7, 0x00000039,
    0x00000000, 0x000400FA, 0x00000036, 0x00000038, 0x00000040, 0x000200F8,
    0x00000038, 0x00050041, 0x0000000F, 0x0000003A, 0x0000000B, 0x0000000E,
    0x0004003D, 0x00000006, 0x0000003B, 0x0000003A, 0x0007000C, 0x00000006,
    0x0000003D, 0x00000001, 0x0000001A, 0x0000003B, 0x0000003C, 0x00050081,
    0x00000006, 0x0000003F, 0x0000003D, 0x0000003E, 0x0003003E, 0x00000037,
    0x0000003F, 0x000200F9, 0x00000039, 0x000200F8, 0x00000040, 0x00050041,
    0x0000000F, 0x00000041, 0x0000000B, 0x00000017, 0x0004003D, 0x00000006,
    0x00000042, 0x00000041, 0x0006000C, 0x00000006, 0x00000043, 0x00000001,
    0x0000001D, 0x00000042, 0x00050085, 0x00000006, 0x00000044, 0x00000043,
    0x0000002C, 0x0003003E, 0x00000037, 0x00000044, 0x000200F9, 0x00000039,
    0x000200F8, 0x00000039, 0x0004003D, 0x00000006, 0x00000045, 0x00000037,
    0x0003003E, 0x00000033, 0x00000045, 0x00050041, 0x0000001F, 0x00000048,
    0x00000009, 0x0000000E, 0x0004003D, 0x00000006, 0x00000049, 0x00000048,
    0x00050041, 0x0000001F, 0x0000004A, 0x00000009, 0x00000017, 0x0004003D,
    0x00000006, 0x0000004B, 0x0000004A, 0x00050041, 0x0000001F, 0x0000004C,
    0x00000009, 0x00000021, 0x0004003D, 0x00000006, 0x0000004D, 0x0000004C,
    0x0004003D, 0x00000006, 0x0000004E, 0x00000033, 0x00070050, 0x00000007,
    0x0000004F, 0x00000049, 0x0000004B, 0x0000004D, 0x0000004E, 0x0003003E,
    0x00000047, 0x0000004F, 0x000100FD, 0x00010038,
};

const plain_entries = [_]shader.Entry{
    shader.compute("vertices", &computeVertices),
    shader.compute("numbers", &computeNumbers),
    // A storage image's texels, a group each (since 1.76).
    shader.compute("stored", &storedTexels),
    shader.control("even", levelsOf(.{ 4, 4, 4, 4 }, .{ 4, 4 }), 0),
    shader.control("uneven", levelsOf(.{ 2, 3, 5, 7 }, .{ 3, 6 }), 0),
    shader.control("lines", levelsOf(.{ 5, 12, 1, 1 }, .{ 1, 1 }), 0),
    shader.evaluation("triangles", &triangleEvaluation, 4, .{ .domain = .triangles }),
    shader.evaluation("triangles other way", &triangleEvaluation, 4, .{ .domain = .triangles, .clockwise = true }),
    shader.evaluation("quads", &quadEvaluation, 4, .{ .domain = .quads }),
    shader.evaluation("isolines", &quadEvaluation, 4, .{ .domain = .isolines }),
    shader.vertex("color", &colorVertex, 4),
    shader.vertex("texture", &textureVertex, 2),
    shader.vertex("tiled", scaledVertex(8, 8), 2),
    shader.vertex("stretched", scaledVertex(32, 1), 2),
    shader.vertex("in texels", scaledVertex(texture_side, texture_side), 2),
    shader.vertex("modulate", &modulateVertex, 6),
    shader.vertex("array", &arrayVertex, 3),
    shader.vertex("small array", &smallArrayVertex, 3),
    shader.vertex("cube", &cubeVertex, 3),
    shader.vertex("cubes", &cubesVertex, 4),
    shader.vertex("volume", &volumeVertex, 3),
    shader.vertex("tilted", &tiltedVertex, 4),
    shader.vertex("whole at a half", shadowVertex(0.5), 3),
    shader.vertex("whole at 0.6", shadowVertex(0.6), 3),
    shader.fixedFragment("array", .{ .kind = .texture_array, .sampling = .{ .filter = .nearest } }),
    shader.fixedFragment("array bilinear", .{ .kind = .texture_array, .sampling = .{ .filter = .bilinear } }),
    shader.fixedFragment("cube", .{ .kind = .texture_cube, .sampling = .{ .filter = .nearest } }),
    shader.fixedFragment("cube bilinear", .{ .kind = .texture_cube, .sampling = .{ .filter = .bilinear } }),
    shader.fixedFragment("cubes", .{ .kind = .texture_cube_array, .sampling = .{ .filter = .nearest } }),
    shader.fixedFragment("cubes bilinear", .{ .kind = .texture_cube_array, .sampling = .{ .filter = .bilinear } }),
    shader.fixedFragment("volume", .{ .kind = .texture_3d, .sampling = .{ .filter = .nearest } }),
    shader.fixedFragment("volume bilinear", .{ .kind = .texture_3d, .sampling = .{ .filter = .bilinear } }),
    shader.fixedFragment("sampled", .{ .kind = .texture_sampled }),
    shader.fixedFragment("array sampled", .{ .kind = .texture_array_sampled }),
    shader.fixedFragment("cube sampled", .{ .kind = .texture_cube_sampled }),
    shader.fixedFragment("cubes sampled", .{ .kind = .texture_cube_array_sampled }),
    shader.fixedFragment("volume sampled", .{ .kind = .texture_3d_sampled }),
    shader.fixedFragment("shadow", .{ .kind = .texture_shadow }),
    shader.fixedFragment("color", .{ .kind = .color }),
    shader.fixedFragment("texture", .{ .kind = .texture, .sampling = .{ .filter = .bilinear } }),
    shader.fixedFragment("nearest", .{ .kind = .texture, .sampling = .{ .filter = .nearest } }),
    // The texture with a pixel dropped where its alpha is under a half,
    // as "shipped cutout" drops one (since 1.84).
    shader.fixedFragment("cutout", .{ .kind = .texture_cutout, .sampling = .{ .filter = .nearest } }),
    shader.fixedFragment("nearest 565", .{ .kind = .texture, .sampling = .{ .format = .rgb565, .filter = .nearest } }),
    shader.fixedFragment("clamp", .{ .kind = .texture, .sampling = .{ .filter = .bilinear, .address = .clamp } }),
    shader.fixedFragment("modulate", .{ .kind = .texture_color, .sampling = .{ .filter = .nearest } }),
};
const entries = plain_entries ++ shipped_entries;
const words = [_]shader.Spirv{.{}} ** plain_entries.len ++ shipped_words;
const code = shader.Module{ .entry_count = entries.len, .entries = &entries, .spirv = &words, .spirv_count = words.len };

const texture_side: u32 = 64;
/// The sides of the texture "stored by a function" writes (since 1.76).
const stored_side: u32 = 64;
/// The sides of a workgroup of "shipped stored" (since 1.77).
const stored_group: u32 = 8;

/// "stored": a group a texel of the storage image at set 0 binding 0, a
/// pattern of its place that no copy put there, which the case then
/// draws. A check of 8 texels a side, the red the column's where it is
/// not set and the green the row's (since 1.76).
fn storedTexels(groups: *const shader.Groups) callconv(.c) void {
    const image = groups.resources.written(0, 0, 0) orelse return;
    storeTexel(image, groups.group[0], groups.group[1]);
}

/// "stored"'s texel at `x`, `y`: 0xAARRGGBB, whatever the format.
fn storeTexel(image: *facet.texture.Texture, x: u32, y: u32) void {
    const check = ((x >> 3) ^ (y >> 3)) & 1;
    const high: u32 = if (check != 0) 0xE0 else x * 4;
    image.setColor(0, 0, x, y, 0xFF00_0080 | high << 16 | (y * 4) << 8);
}

/// `shipped_stored`'s function, which the cores run: "stored"'s texels,
/// each invocation of a group of 8x8 one, as the words' imageStore writes
/// them (since 1.77).
fn shippedStored(groups: *const shader.Groups) callconv(.c) void {
    const image = groups.resources.written(0, 0, 0) orelse return;
    for (0..stored_group) |j| for (0..stored_group) |i| {
        storeTexel(image, groups.group[0] * stored_group + @as(u32, @intCast(i)), groups.group[1] * stored_group + @as(u32, @intCast(j)));
    };
}

/// "stored"'s colour at `x`, `y` as `shipped_half_stored` makes it: each
/// channel's 0 to 255 over 255, which the V3D's compiler makes a product
/// with 1/255 as a float, and so does this (since 1.89).
fn storedColour(x: u32, y: u32) [4]f32 {
    const check = ((x >> 3) ^ (y >> 3)) & 1;
    const high: f32 = if (check != 0) 224 else @floatFromInt(x * 4);
    const scale: f32 = 1.0 / 255.0;
    return .{ high * scale, @as(f32, @floatFromInt(y * 4)) * scale, 128 * scale, 255 * scale };
}

/// `shipped_half_stored`'s function, which the cores run: of each place
/// of a group of 8x8, "stored"'s colour into the Rgba16f image at set 0,
/// its red, green and blue doubled and its alpha -1, and its red four
/// times into the R32f one at set 1 (since 1.89).
fn halfStored(groups: *const shader.Groups) callconv(.c) void {
    const halves = groups.resources.written(0, 0, 0) orelse return;
    const reds = groups.resources.written(1, 0, 0) orelse return;
    for (0..stored_group) |j| for (0..stored_group) |i| {
        const x = groups.group[0] * stored_group + @as(u32, @intCast(i));
        const y = groups.group[1] * stored_group + @as(u32, @intCast(j));
        const colour = storedColour(x, y);
        halves.setParts(0, 0, x, y, .{ colour[0] * 2, colour[1] * 2, colour[2] * 2, -1 });
        reds.setParts(0, 0, x, y, @splat(colour[0] * 4));
    };
}

/// `shipped_float_halved`'s function, which the cores run: the two images
/// `halfStored` wrote read back at each place of a group of 8x8, and the
/// colour they were made of into the Rgba32f image at set 2, the red the
/// R32f one's quarter, green and blue the Rgba16f one's halves, and its
/// alpha negated (since 1.89).
fn floatHalved(groups: *const shader.Groups) callconv(.c) void {
    const halves = groups.resources.written(0, 0, 0) orelse return;
    const reds = groups.resources.written(1, 0, 0) orelse return;
    const floats = groups.resources.written(2, 0, 0) orelse return;
    for (0..stored_group) |j| for (0..stored_group) |i| {
        const x = groups.group[0] * stored_group + @as(u32, @intCast(i));
        const y = groups.group[1] * stored_group + @as(u32, @intCast(j));
        const half = halves.partsAt(0, 0, x, y);
        const four_reds = reds.partsAt(0, 0, x, y)[0];
        floats.setParts(0, 0, x, y, .{ four_reds * 0.25, half[1] * 0.5, half[2] * 0.5, -half[3] });
    };
}

/// What `shipped_two_colours` computes, for the cores: its first colour,
/// (0.25, 0.5, 0.75, 1), at location 0, and its second, (1, 0, 0.5, 1),
/// at location 1, each a channel's float times 255 to the nearest
/// (since 1.81).
fn twoColoursFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const colours = [2]u32{ 0xFF40_80BF, 0xFFFF_0080 };
    for (colours, 0..) |colour, output| {
        const into = fragments.colorsOf(@intCast(output));
        for (into[0..fragments.count]) |*quad| quad.* = @splat(colour);
    }
}

/// What `shipped_drawn_stored` computes, for the cores: by each pixel
/// inside the triangle - a helper pixel writes nothing, as the V3D's TMU
/// writes under its per-pixel mask - "stored"'s texel at its place modulo
/// 64 into the storage image at set 0, binding 0, the pixels of a place
/// modulo 64 writing the same texel; and the colour as it is interpolated
/// (since 1.78).
fn drawnStoredFragment(fragments: *const shader.Fragments) callconv(.c) void {
    const image = fragments.resources.written(0, 0, 0) orelse return shader.fill(fragments, shader.missing);
    @setRuntimeSafety(false);
    var rows = shader.Rows(5).of(fragments);
    for (fragments.quads[0..fragments.count], fragments.colors[0..fragments.count]) |quad, *out| {
        inline for (0..4) |i| {
            if (quad.covered & @as(u8, 1) << i != 0) {
                const x = fragments.x + @as(u32, quad.x) + @as(u32, i & 1);
                const y = fragments.y + @as(u32, quad.y) + @as(u32, i >> 1);
                storeTexel(image, x & (stored_side - 1), y & (stored_side - 1));
            }
        }
        const planes = rows.at(quad);
        const over = @as(shader.Pixels, @splat(1)) / planes[0];
        var bytes: [4]@Vector(4, u32) = undefined;
        inline for (&bytes, 0..) |*channel, c| channel.* = channelOf(planes[1 + c] * over);
        out.* = bytes[3] << @splat(24) | bytes[0] << @splat(16) | bytes[1] << @splat(8) | bytes[2];
    }
}
const picture_usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_TRANSFER_SRC | facet.IMAGE_USAGE_TRANSFER_DST;
const texture_levels = 7;
const formats = [_]facet.Format{ .b8g8r8a8_unorm, .r8g8b8a8_unorm, .r5g6b5_unorm_pack16 };

/// A sampler a texture is drawn through, as a case of its own: the
/// fragment shader that samples, the vertex function and the part of
/// `geometry` it is drawn with, which say what of the sampler shows, and
/// the texture. Each is in a set of its own beside `Side.sampler_set`. The
/// case is called `label` and then `what`.
const Through = struct {
    label: [:0]const u8 = "shipped texture",
    what: [:0]const u8,
    /// The shipped shader that samples, or a fixed form that reads the
    /// bound sampler.
    fragment: [*:0]const u8 = "shipped texture",
    info: facet.SamplerCreateInfo,
    vertex: [*:0]const u8,
    first: u32 = quad_at,
    instance: u32 = 0,
    view: View = .texture,
    /// `Case.slack`.
    slack: ?u32 = null,

    const View = enum {
        /// The first texture, all its levels.
        texture,
        /// Its first level alone, which a sampler in texels is read
        /// through: Vulkan has such a sampler read a view of one level.
        first_level,
        array,
        cube,
        /// The two cubes of an array (since 1.82).
        cubes,
        volume,
    };
};

/// What a sampler says beyond one filter, one wrap and every level as it
/// is: until 1.140 the V3D painted `shader.missing` for each of these, and
/// they are the TMU's own since (`tiling.samplerOf`). "tiled" reads the
/// texture eight times over the quad, which is about level 1; the wide
/// quad reads it from -1.25 to 2.25, at level 0.
const shipped_throughs = [_]Through{
    .{
        .what = "levels mixed and shifted",
        .info = .{ .mipmap_mode = .linear, .mip_lod_bias = 1.5, .max_lod = facet.texture.lod_unclamped },
        .vertex = "tiled",
    },
    .{
        .what = "levels held to 3 and 4",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .min_lod = 3, .max_lod = 4 },
        .vertex = "tiled",
    },
    .{
        .what = "mirrored across and held down",
        .info = .{ .address_mode_u = .mirrored_repeat, .address_mode_v = .clamp_to_edge, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .first = wide_at,
    },
    .{
        .what = "bordered in white",
        .info = .{ .address_mode_u = .clamp_to_border, .address_mode_v = .clamp_to_border, .border_color = .float_opaque_white, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .first = wide_at,
    },
    .{
        .what = "mirrored once",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .address_mode_u = .mirror_clamp_to_edge, .address_mode_v = .mirror_clamp_to_edge, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .first = wide_at,
    },
    // Vulkan leaves the samples of anisotropic filtering to the
    // implementation, and the two take theirs differently: the cores
    // average up to four bilinear samples along the longer axis, each
    // rounded to 8 bits first (`texture.tapped`), and the TMU its own
    // way. On the board in 1.140 they agree within two steps over most
    // of the quad, and within five on about one pixel in a hundred, all
    // at its left - from x 93 to about 210 - and a few near x 480. The
    // same pixels differ when the coordinate is moved on by 16 repeats,
    // which reads the same texels, so it is where the pixel is on the
    // screen and not where it is in the texture; why is not known. A
    // TMU that took one sample would read about two levels further, each
    // a colour of its own, which is far past five steps.
    .{
        .what = "four samples along",
        .info = .{ .mipmap_mode = .linear, .anisotropy_enable = true, .max_anisotropy = 4, .max_lod = facet.texture.lod_unclamped },
        .vertex = "stretched",
        .slack = 5,
    },
    .{
        .what = "in texels",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .address_mode_u = .clamp_to_edge, .address_mode_v = .clamp_to_edge, .unnormalized_coordinates = true },
        .vertex = "in texels",
        .first = wide_at,
        .view = .first_level,
    },
};

/// The same through the fixed form that reads the bound sampler,
/// `texture_sampled`, which the V3D draws since 1.141 with the program of
/// `texture` and the TMU told the sampler.
const formed_throughs = formed: {
    var made = shipped_throughs;
    for (&made) |*each| {
        each.label = "sampled form";
        each.fragment = "sampled";
    }
    break :formed made;
};

/// A layer of an array, a cube and a 3D texture through a sampler: the
/// fixed forms `texture_array_sampled`, `texture_cube_sampled` and
/// `texture_3d_sampled`, which the V3D draws the same way since 1.141.
/// "small array" reads the array's further levels; "cube" at instance 6
/// looks across the edge of two faces, which a cube is read over whatever
/// the sampler's wraps, here the default `repeat`; "volume" at instance
/// `volume_depth` goes across the slices from left to right, so that a
/// border past them shows at both sides.
const layered_throughs = [_]Through{
    .{
        .label = "array",
        .what = "through a sampler, levels mixed and shifted",
        .fragment = "array sampled",
        .info = .{ .mipmap_mode = .linear, .mip_lod_bias = 1, .max_lod = facet.texture.lod_unclamped },
        .vertex = "small array",
        .instance = 2,
        .view = .array,
    },
    .{
        .label = "array",
        .what = "through a sampler, past the last",
        .fragment = "array sampled",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "array",
        .instance = 7,
        .view = .array,
    },
    .{
        .label = "cube",
        .what = "through a sampler, +z",
        .fragment = "cube sampled",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "cube",
        .instance = 4,
        .view = .cube,
    },
    .{
        .label = "cube",
        .what = "through a sampler, across an edge",
        .fragment = "cube sampled",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "cube",
        .instance = 6,
        .view = .cube,
    },
    .{
        .label = "3D",
        .what = "through a sampler, across, bordered",
        .fragment = "volume sampled",
        .info = .{ .address_mode_w = .clamp_to_border, .border_color = .float_opaque_white, .max_lod = facet.texture.lod_unclamped },
        .vertex = "volume",
        .instance = volume_depth,
        .view = .volume,
    },
    .{
        .label = "3D",
        .what = "through a sampler, a slice held to its edges",
        .fragment = "volume sampled",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .address_mode_u = .clamp_to_edge, .address_mode_v = .mirrored_repeat, .max_lod = facet.texture.lod_unclamped },
        .vertex = "volume",
        .instance = 3,
        .view = .volume,
    },
};

/// The layered throughs again, through glslc's samples of each rather
/// than the fixed forms: the V3D compiles `shipped_layers`,
/// `shipped_cube` and `shipped_volume`, and the cores read them as the
/// forms do (`layeredFragment`, since 1.44).
const shipped_layered_throughs = shipped: {
    var made = layered_throughs;
    for (&made) |*each| {
        const names: [2][:0]const u8 = switch (each.view) {
            .array => .{ "shipped layers", "shipped layers" },
            .cube => .{ "shipped cube", "shipped cube" },
            .volume => .{ "shipped volume", "shipped volume" },
            else => unreachable,
        };
        each.label = names[0];
        each.fragment = names[1];
    }
    break :shipped made;
};

/// A texture of levels at a level the program gives, with a bias it
/// gives and a texel offset away: glslc's `shipped_lod` and
/// `shipped_bias`, the cores' `levelledFragment`, and the IR's
/// `Shipped.Offset`. "texture" puts the texture once over the quad, so
/// the level runs from 0 at its left to 3 at its right; "tiled" reads it
/// at about level 1, and the bias runs from -1 at the top to 1 at the
/// bottom (since 1.45).
const levelled_throughs = [_]Through{
    .{
        .label = "shipped lod",
        .what = "a level from 0 to 3, mixed",
        .fragment = "shipped lod",
        .info = .{ .mipmap_mode = .linear, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped lod",
        .what = "a level from 0 to 3, the nearest",
        .fragment = "shipped lod",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped bias",
        .what = "-1 to 1, levels mixed",
        .fragment = "shipped bias",
        .info = .{ .mipmap_mode = .linear, .max_lod = facet.texture.lod_unclamped },
        .vertex = "tiled",
    },
    .{
        .label = "shipped offset",
        .what = "(1, -2) texels, the nearest",
        .fragment = "shipped offset",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
};

/// A texture's sides at a level the program gives, and its levels:
/// glslc's `shipped_size`, `shipped_size_layers` and
/// `shipped_size_volume`, the cores' `sizedFragment`. "texture" runs the
/// level from 0 at the quad's left to 3 at its right, the array's to 2;
/// the 3D texture's is 0. The sampler is read by no query (since 1.46).
const sized_throughs = [_]Through{
    .{
        .label = "shipped size",
        .what = "levels 0 to 3, of 7",
        .fragment = "shipped size",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped size",
        .what = "an array's, levels 0 to 2",
        .fragment = "shipped size layers",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .view = .array,
    },
    .{
        .label = "shipped size",
        .what = "a 3D texture's",
        .fragment = "shipped size volume",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .view = .volume,
    },
};

/// A texel at a level and a place the program gives: glslc's
/// `shipped_fetch`, `shipped_fetch_layers`, `shipped_fetch_volume` and
/// `shipped_fetch_offset`, the cores' `fetchedFragment`, which the
/// sampler is read by none of; and `shipped_fetch_dependent`, the cores'
/// `dependentFragment`, through the nearest sampler at level 0 (since
/// 1.47).
const fetched_throughs = [_]Through{
    .{
        .label = "shipped fetch",
        .what = "level 1",
        .fragment = "shipped fetch",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped fetch",
        .what = "an array's layer 2, level 1",
        .fragment = "shipped fetch layers",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .view = .array,
    },
    .{
        .label = "shipped fetch",
        .what = "a 3D texture's slice 3",
        .fragment = "shipped fetch volume",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .view = .volume,
    },
    .{
        .label = "shipped fetch",
        .what = "(1, -2) texels away, level 1",
        .fragment = "shipped fetch offset",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped fetch",
        .what = "moving a sample, the nearest",
        .fragment = "shipped fetch dependent",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = 0 },
        .vertex = "texture",
    },
};

/// A gradient's sample: glslc's `shipped_grad` over the texture of
/// levels, levels mixed and the nearest, `shipped_grad_layers` over the
/// array and `shipped_grad_offset`, the cores' `gradedFragment` (since
/// 1.48); and `shipped_grad_cube`, the cores' `cubeGradedFragment`, on
/// the cube's +z face with the two filters apart, so that the level's
/// side of 0 shows (since 1.49).
const graded_throughs = [_]Through{
    .{
        .label = "shipped grad",
        .what = "levels from 0 to 3, mixed",
        .fragment = "shipped grad",
        .info = .{ .mipmap_mode = .linear, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped grad",
        .what = "levels from 0 to 3, the nearest",
        .fragment = "shipped grad",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped grad",
        .what = "an array's layer 2, mixed",
        .fragment = "shipped grad layers",
        .info = .{ .mipmap_mode = .linear, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
        .view = .array,
    },
    .{
        .label = "shipped grad",
        .what = "(1, -2) texels away, the nearest",
        .fragment = "shipped grad offset",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "texture",
    },
    .{
        .label = "shipped grad",
        .what = "a cube's +z, the nearest magnified and linear minified",
        .fragment = "shipped grad cube",
        .info = .{ .mag_filter = .nearest, .min_filter = .linear, .max_lod = facet.texture.lod_unclamped },
        .vertex = "cube",
        .instance = 4,
        .view = .cube,
    },
};

/// A cube at a negated direction: glslc's `shipped_cube_negated` on the
/// +z instance, which reads the -z face, the cores' `negatedCubeFragment`
/// (since 1.51).
const negated_throughs = [_]Through{
    .{
        .label = "shipped cube",
        .what = "at the direction's first and third negated, the nearest",
        .fragment = "shipped cube negated",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "cube",
        .instance = 4,
        .view = .cube,
    },
};

/// The cubes of an array through a sampler, the fixed form
/// `texture_cube_array_sampled`, which the V3D draws since facet 1.234
/// (since 1.82): the second cube's +z, and across an edge of it.
const cubes_throughs = [_]Through{
    .{
        .label = "cubes",
        .what = "through a sampler, the second's +z",
        .fragment = "cubes sampled",
        .info = .{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped },
        .vertex = "cubes",
        .instance = 7 + 4,
        .view = .cubes,
    },
    .{
        .label = "cubes",
        .what = "through a sampler, the second's across an edge",
        .fragment = "cubes sampled",
        .info = .{ .max_lod = facet.texture.lod_unclamped },
        .vertex = "cubes",
        .instance = 7 + 6,
        .view = .cubes,
    },
};

/// The cubes of an array through glslc's sample of them rather than the
/// fixed form: the V3D compiles `shipped_cubes` since facet 1.235, and the
/// cores read it as the form does (since 1.83).
const shipped_cubes_throughs = shipped: {
    var made = cubes_throughs;
    for (&made) |*each| {
        each.label = "shipped cubes";
        each.fragment = "shipped cubes";
    }
    break :shipped made;
};

const throughs = shipped_throughs ++ formed_throughs ++ layered_throughs ++ shipped_layered_throughs ++ levelled_throughs ++ sized_throughs ++ fetched_throughs ++ graded_throughs ++ negated_throughs ++ cubes_throughs ++ shipped_cubes_throughs;

/// What the shadow-map cases compare with (`Cases.shadowed`): the
/// reference less than the depth, and greater (since 1.14).
const shadow_ops = [_]facet.CompareOp{ .less, .greater };

const layer_side: u32 = 32;
const array_layers = 4;
const array_levels = 3;
const volume_side: u32 = 16;
const volume_depth = 8;
const unpacked_side: u32 = 16;

/// The textures of layers, and their views.
const Layered = enum(u8) {
    array,
    cube,
    /// Two cubes, twelve layers, viewed as an array of them (since 1.82).
    cubes,
    volume,
    /// One of the array's layers, as a texture of one.
    array_layer,
    /// Filled by a case, from the array.
    copied,
    bc1,
    bc1_clear,
    bc2,
    bc3,
    half,
    float,
    packed_float,
    shared_exponent,
};
const layered_count = @typeInfo(Layered).@"enum".fields.len;
const compressed_and_float = [_]struct { which: Layered, format: facet.Format }{
    .{ .which = .bc1, .format = .bc1_rgb_unorm_block },
    .{ .which = .bc1_clear, .format = .bc1_rgba_unorm_block },
    .{ .which = .bc2, .format = .bc2_unorm_block },
    .{ .which = .bc3, .format = .bc3_unorm_block },
    .{ .which = .half, .format = .r16g16b16a16_sfloat },
    .{ .which = .float, .format = .r32g32b32a32_sfloat },
    .{ .which = .packed_float, .format = .b10g11r11_ufloat_pack32 },
    .{ .which = .shared_exponent, .format = .e5b9g9r9_ufloat_pack32 },
};
const layer_colors = [8][3]u8{ .{ 0xE0, 0x30, 0x30 }, .{ 0x30, 0xD0, 0x40 }, .{ 0x30, 0x50, 0xE0 }, .{ 0xE0, 0xD0, 0x30 }, .{ 0xD0, 0x30, 0xD0 }, .{ 0x30, 0xD0, 0xD0 }, .{ 0xF0, 0x90, 0x30 }, .{ 0x90, 0x90, 0x90 } };

/// A layer's checks in a colour of its own, a level's bluer, and a white corner
/// that shows which way up it lies.
fn layerTexel(layer: usize, level: u32, x: usize, y: usize) [4]u8 {
    if (x < 4 and y < 4) return .{ 0xFF, 0xFF, 0xFF, 0xFF };
    const color = layer_colors[layer];
    const shift: u3 = @intCast(((x >> 2) ^ (y >> 2)) & 1);
    return .{ color[0] >> shift, color[1] >> shift, @intCast(@min(@as(u32, color[2] >> shift) + level * 0x30, 0xFF)), 0xFF };
}

fn rgb565(r: u32, g: u32, b: u32) u16 {
    return @intCast((r >> 3) << 11 | (g >> 2) << 5 | b >> 3);
}

/// A block's two colours, by where it is, and the order that makes a colour
/// block of four colours, or of three and clear.
fn blockColors(into: []u8, row: u32, column: u32, four: bool) void {
    const a = rgb565(0xF0, 0x40 + column * 0x30, 0x20 + row * 0x30);
    const b = rgb565(0x10, 0x80, 0xF0 - row * 0x20);
    const high = @max(a, b);
    const low = @min(a, b);
    std.mem.writeInt(u16, into[0..2], if (four) high else low, .little);
    std.mem.writeInt(u16, into[2..4], if (four) low else high, .little);
    std.mem.writeInt(u32, into[4..8], 0xE4E4_E4E4, .little);
}

/// A compressed format's 16 x 16 texels, as blocks: 4 x 4 of them.
fn stageBlocks(format: facet.Format, into: []u8) usize {
    var used: usize = 0;
    for (0..4) |row| for (0..4) |column| {
        const r: u32 = @intCast(row);
        const c: u32 = @intCast(column);
        switch (format) {
            .bc1_rgb_unorm_block, .bc1_rgba_unorm_block => {
                blockColors(into[used..], r, c, (r + c) % 2 == 0);
                used += 8;
            },
            .bc2_unorm_block => {
                // Each texel's alpha of its own, rising.
                std.mem.writeInt(u64, into[used..][0..8], 0xFEDC_BA98_7654_3210, .little);
                blockColors(into[used + 8 ..], r, c, true);
                used += 16;
            },
            else => {
                // Two alphas and the six between, in turn.
                into[used] = 0xFF;
                into[used + 1] = 0x20;
                var bits: u64 = 0;
                for (0..16) |k| bits |= @as(u64, k % 8) << @intCast(k * 3);
                for (0..6) |k| into[used + 2 + k] = @truncate(bits >> @intCast(k * 8));
                blockColors(into[used + 8 ..], r, c, true);
                used += 16;
            },
        }
    };
    return used;
}

/// A float's exponent and mantissa, without its sign, zero below a small one.
fn floatParts(value: f32) struct { exponent: u32, mantissa: u32 } {
    const bits: u32 = @bitCast(value);
    const exponent: i32 = @as(i32, @intCast(bits >> 23 & 0xFF)) - 127 + 15;
    if (exponent <= 0) return .{ .exponent = 0, .mantissa = 0 };
    return .{ .exponent = @intCast(exponent), .mantissa = bits & 0x7F_FFFF };
}

/// A texel of a float format at (x, y): red from 0 to 2 across, so that its
/// right half is cut to 1, green from 0 to 1 down, and blue a quarter.
fn stageFloat(format: facet.Format, x: usize, y: usize, into: []u8) usize {
    const across: f32 = @floatFromInt(x);
    const down: f32 = @floatFromInt(y);
    const r = across / 15 * 2;
    const g = down / 15;
    const b: f32 = 0.25;
    switch (format) {
        .r16g16b16a16_sfloat => {
            for ([4]f32{ r, g, b, 1 }, 0..) |value, k| {
                const parts = floatParts(value);
                std.mem.writeInt(u16, into[k * 2 ..][0..2], @intCast(parts.exponent << 10 | parts.mantissa >> 13), .little);
            }
            return 8;
        },
        .r32g32b32a32_sfloat => {
            for ([4]f32{ r, g, b, 1 }, 0..) |value, k| std.mem.writeInt(u32, into[k * 4 ..][0..4], @bitCast(value), .little);
            return 16;
        },
        .b10g11r11_ufloat_pack32 => {
            const of_r = floatParts(r);
            const of_g = floatParts(g);
            const of_b = floatParts(b);
            std.mem.writeInt(u32, into[0..4], (of_r.exponent << 6 | of_r.mantissa >> 17) | (of_g.exponent << 6 | of_g.mantissa >> 17) << 11 | (of_b.exponent << 5 | of_b.mantissa >> 18) << 22, .little);
            return 4;
        },
        else => {
            // An exponent of 16: 256 is 1.
            const word = @as(u32, @intFromFloat(@min(r * 256, 511))) | @as(u32, @intFromFloat(g * 256)) << 9 | @as(u32, @intFromFloat(b * 256)) << 18 | 16 << 27;
            std.mem.writeInt(u32, into[0..4], word, .little);
            return 4;
        },
    }
}
const Target = enum(u32) { bgra, rgba, rgb565 };
/// The attachment a stencil case draws with, on a picture in bgra: of a
/// stencil beside a depth, D24_UNORM_S8_UINT since facet 1.225, the
/// V3D's format of both planes since 1.224, which says no
/// D16_UNORM_S8_UINT attachment and since 1.225 refuses one; or of a
/// stencil alone.
const Stencil = enum(u32) { none, with_depth, alone };
const stencil_formats = [2]facet.Format{ .d24_unorm_s8_uint, .s8_uint };

/// What a pipeline of a case is.
const Options = struct {
    vertex: [*:0]const u8 = "color",
    fragment: [*:0]const u8 = "color",
    topology: facet.PrimitiveTopology = .triangle_list,
    restart: bool = false,
    /// Tessellated, patches of this many: functions of these names.
    patch_points: u32 = 0,
    control: [*:0]const u8 = "even",
    evaluation: [*:0]const u8 = "triangles",
    polygon_mode: facet.PolygonMode = .fill,
    line_width: f32 = 1,
    cull: u32 = facet.CULL_MODE_NONE,
    winding: facet.FrontFace = .clockwise,
    test_depth: bool = false,
    write_depth: bool = false,
    compare: facet.CompareOp = .less,
    blend: bool = false,
    /// Blended: added to what is there, not laid over it.
    add: bool = false,
    /// All of how it mixes, in place of `blend` and `add`.
    mixing: ?facet.PipelineColorBlendAttachmentState = null,
    constants: [4]f32 = .{ 0, 0, 0, 0 },
    /// The constants are left to CmdSetBlendConstants.
    dynamic_constants: bool = false,
    /// In a pass of its own, its subpass and the colour attachments of that.
    pass: ?*facet.RenderPass = null,
    subpass: u32 = 0,
    colors: u32 = 1,
    stencil: Stencil = .none,
    stencil_test: bool = false,
    front: facet.StencilOpState = .{},
    back: facet.StencilOpState = .{},
    /// The reference is left to CmdSetStencilReference.
    dynamic_reference: bool = false,
    target: Target = .bgra,
    depth: bool = true,
    load: bool = false,
    /// In place of `Side.layout`, whose set 0 is a sampled image.
    layout: ?*facet.PipelineLayout = null,
    /// Its samples a pixel, its pass's, and the mask of them it writes:
    /// all where null (since 1.16).
    samples: u32 = 1,
    sample_mask: ?u32 = null,
    /// Colour 0's alpha cuts the samples a pixel covers (since 1.17).
    alpha_to_coverage: bool = false,
    /// No fragment stage at all: the vertex stage alone (since 1.18).
    no_fragment: bool = false,
    /// The rasterizer discards every primitive (since 1.93).
    discard: bool = false,
};

/// What a pass of a case is.
const Pass = struct {
    target: Target = .bgra,
    depth: bool = true,
    load: bool = false,
    /// Parts of 1 of the picture; all of it if null.
    area: ?[4]f32 = null,
    clear: [4]f32 = .{ 0.06, 0.09, 0.2, 1 },
    stencil: Stencil = .none,
    clear_stencil: u32 = 0,
};

/// One device and everything drawn with it.
const Side = struct {
    fb: *FacetBase,
    width: u32,
    height: u32,
    physical: *facet.PhysicalDevice,
    memory: facet.PhysicalDeviceMemoryProperties = undefined,
    device: ?*facet.Device = null,
    queue: *facet.Queue = undefined,
    /// Every block `up` allocates, which were 43 a side by 1.78: 40
    /// stopped it at `upInput` from 1.75 on (since 1.79).
    blocks: [64]?*facet.DeviceMemory = @splat(null),
    block_count: u32 = 0,
    /// The fragment entry of the pipeline CreateGraphicsPipelines last
    /// refused, and what it answered, for the line that says FacetBoth
    /// stopped (since 1.91).
    refused: ?[*:0]const u8 = null,
    refused_with: facet.Result = .success,
    vertices: ?*facet.Buffer = null,
    places: ?*facet.Buffer = null,
    indices: ?*facet.Buffer = null,
    staging: ?*facet.Buffer = null,
    pictures: [formats.len]?*facet.Image = @splat(null),
    picture_views: [formats.len]?*facet.ImageView = @splat(null),
    picture_bytes: [formats.len][*]const u8 = undefined,
    picture_pitch: [formats.len]usize = undefined,
    depth: ?*facet.Image = null,
    depth_view: ?*facet.ImageView = null,
    textures: [formats.len]?*facet.Image = @splat(null),
    texture_views: [formats.len]?*facet.ImageView = @splat(null),
    layered_images: [layered_count]?*facet.Image = @splat(null),
    layered_views: [layered_count]?*facet.ImageView = @splat(null),
    layered_sets: [layered_count]?*facet.DescriptorSet = @splat(null),
    layered_staging: ?*facet.Buffer = null,
    /// A pass of four subpasses over two pictures, and one of two attachments.
    subpassed: ?*facet.RenderPass = null,
    subpassed_frame: ?*facet.Framebuffer = null,
    two_colors: ?*facet.RenderPass = null,
    two_colors_frame: ?*facet.Framebuffer = null,
    /// Render passes by format, depth and load.
    passes: [formats.len][2][2]?*facet.RenderPass = @splat(@splat(@splat(null))),
    framebuffers: [formats.len][2]?*facet.Framebuffer = @splat(@splat(null)),
    stencil_images: [2]?*facet.Image = @splat(null),
    stencil_views: [2]?*facet.ImageView = @splat(null),
    stencil_passes: [2]?*facet.RenderPass = @splat(null),
    stencil_framebuffers: [2]?*facet.Framebuffer = @splat(null),
    set_layout: ?*facet.DescriptorSetLayout = null,
    descriptor_pool: ?*facet.DescriptorPool = null,
    sets: [formats.len]?*facet.DescriptorSet = @splat(null),
    layout: ?*facet.PipelineLayout = null,
    module: ?*facet.ShaderModule = null,
    /// What a shipped shader that samples reads: the first texture
    /// through a sampler of its own, as a combined image sampler at set
    /// 0, binding 0.
    sampler: ?*facet.Sampler = null,
    /// A second texture, the 16-bit one, through a sampler of its own,
    /// in a set of its own, and the layout of the two sets (since 1.41).
    second_sampler: ?*facet.Sampler = null,
    second_set: ?*facet.DescriptorSet = null,
    two_layout: ?*facet.PipelineLayout = null,
    sampler_set_layout: ?*facet.DescriptorSetLayout = null,
    sampler_layout: ?*facet.PipelineLayout = null,
    sampler_set: ?*facet.DescriptorSet = null,
    /// `throughs`, each in a set of its own (`upThroughs`), and the first
    /// texture's first level alone (`Through.View.first_level`).
    through: [throughs.len]?*facet.Sampler = @splat(null),
    through_sets: [throughs.len]?*facet.DescriptorSet = @splat(null),
    first_level: ?*facet.ImageView = null,
    /// A depth as large as the picture that is sampled too, a shadow map,
    /// the pass that draws it and keeps it, and the samplers that compare
    /// with it, `shadow_ops`, each in a set of its own (since 1.14).
    shadow: ?*facet.Image = null,
    shadow_view: ?*facet.ImageView = null,
    shadow_pass: ?*facet.RenderPass = null,
    shadow_frame: ?*facet.Framebuffer = null,
    shadow_samplers: [shadow_ops.len]?*facet.Sampler = @splat(null),
    shadow_sets: [shadow_ops.len]?*facet.DescriptorSet = @splat(null),
    /// The same shadow map drawn in a pass of it alone, no colour (since
    /// 1.18).
    shadow_alone: ?*facet.RenderPass = null,
    shadow_alone_frame: ?*facet.Framebuffer = null,
    /// And one that begins with what the map holds, to draw over a part
    /// of it, its layout the one the first leaves it in (since 1.19).
    shadow_again: ?*facet.RenderPass = null,
    /// A pass of the first picture and the depth whose first subpass draws
    /// the depth alone, and one whose first subpass names its colour
    /// ATTACHMENT_UNUSED; each's second draws the picture tested against
    /// what the first left. And a pass of no attachment, whose draws an
    /// occlusion query counts (since 1.18).
    prepassed: ?*facet.RenderPass = null,
    unused_first: ?*facet.RenderPass = null,
    prepassed_frame: ?*facet.Framebuffer = null,
    /// Their depth, kept from the one subpass to the next, so in memory
    /// that is there, which `depth` is not.
    pre_depth: ?*facet.Image = null,
    pre_depth_view: ?*facet.ImageView = null,
    empty: ?*facet.RenderPass = null,
    empty_frame: ?*facet.Framebuffer = null,
    queries: ?*facet.QueryPool = null,
    /// Four samples a pixel (since 1.16): a colour of them in the first
    /// picture's format and a depth in the tiles alone, a pass that
    /// resolves the colour into the first picture as it ends, and one that
    /// leaves it for CmdResolveImage.
    four: ?*facet.Image = null,
    four_view: ?*facet.ImageView = null,
    four_depth: ?*facet.Image = null,
    four_depth_view: ?*facet.ImageView = null,
    resolving: ?*facet.RenderPass = null,
    resolving_frame: ?*facet.Framebuffer = null,
    four_alone: ?*facet.RenderPass = null,
    four_alone_frame: ?*facet.Framebuffer = null,
    /// An image of four samples that is sampled, what `four_alone` keeps
    /// copied into it, and its set (since 1.73).
    four_sampled: ?*facet.Image = null,
    four_sampled_view: ?*facet.ImageView = null,
    four_sampled_set: ?*facet.DescriptorSet = null,
    /// An image of each format that is drawn into and sampled, of two
    /// levels, the pass that draws into a level of it and leaves it to be
    /// sampled, and for each level a view, a framebuffer and a set that
    /// samples that level alone; an image of four samples drawn into and
    /// sampled, its pass with `four_depth` and its set; and a pass of four
    /// that resolves into the first format's level 0 (since 1.74).
    drawn: [formats.len]?*facet.Image = @splat(null),
    drawn_passes: [formats.len]?*facet.RenderPass = @splat(null),
    drawn_views: [formats.len][2]?*facet.ImageView = @splat(@splat(null)),
    drawn_frames: [formats.len][2]?*facet.Framebuffer = @splat(@splat(null)),
    drawn_sets: [formats.len][2]?*facet.DescriptorSet = @splat(@splat(null)),
    four_drawn: ?*facet.Image = null,
    four_drawn_view: ?*facet.ImageView = null,
    four_drawn_pass: ?*facet.RenderPass = null,
    four_drawn_frame: ?*facet.Framebuffer = null,
    four_drawn_set: ?*facet.DescriptorSet = null,
    /// An image a first subpass draws into and a second reads as an input
    /// attachment, its view, the pass of the two over it and the first
    /// picture, its framebuffer, and the set and layouts the second
    /// subpass's pipeline reads it through (since 1.75).
    input: ?*facet.Image = null,
    input_view: ?*facet.ImageView = null,
    input_pass: ?*facet.RenderPass = null,
    input_frame: ?*facet.Framebuffer = null,
    input_set_layout: ?*facet.DescriptorSetLayout = null,
    input_layout: ?*facet.PipelineLayout = null,
    input_set: ?*facet.DescriptorSet = null,
    /// The pass whose first subpass reads `input` where it draws into it,
    /// its framebuffer, and a set of it in the general layout that loop
    /// asks for (since 1.85).
    own_pass: ?*facet.RenderPass = null,
    own_frame: ?*facet.Framebuffer = null,
    own_set: ?*facet.DescriptorSet = null,
    /// An input attachment of four samples, the passes that read it, a
    /// later subpass and the one that draws into it, their framebuffers
    /// and a set of it for each (since 1.86).
    four_input: ?*facet.Image = null,
    four_input_view: ?*facet.ImageView = null,
    four_input_pass: ?*facet.RenderPass = null,
    four_input_frame: ?*facet.Framebuffer = null,
    four_input_set: ?*facet.DescriptorSet = null,
    four_own_pass: ?*facet.RenderPass = null,
    four_own_frame: ?*facet.Framebuffer = null,
    four_own_set: ?*facet.DescriptorSet = null,
    /// A D24_UNORM_S8_UINT whose stencil a first subpass marks and a
    /// second reads as an input attachment, a view of both its planes for
    /// the framebuffer and one of its stencil for the set, the pass over
    /// it and the first picture, its framebuffer and the set (since
    /// 1.88).
    marks: ?*facet.Image = null,
    marks_view: ?*facet.ImageView = null,
    marks_stencil: ?*facet.ImageView = null,
    marks_pass: ?*facet.RenderPass = null,
    marks_frame: ?*facet.Framebuffer = null,
    marks_set: ?*facet.DescriptorSet = null,
    /// The texture a compute function writes, its view, the set layout,
    /// layout, pipeline and set it writes it through, and the set a draw
    /// samples it through (since 1.76).
    stored: ?*facet.Image = null,
    stored_view: ?*facet.ImageView = null,
    stored_set_layout: ?*facet.DescriptorSetLayout = null,
    stored_layout: ?*facet.PipelineLayout = null,
    stored_pipeline: ?*facet.Pipeline = null,
    stored_set: ?*facet.DescriptorSet = null,
    stored_sampled: ?*facet.DescriptorSet = null,
    /// "shipped stored"'s R8G8B8A8 image and all that writes and samples
    /// it (since 1.77).
    rgba_stored: ?*facet.Image = null,
    rgba_stored_view: ?*facet.ImageView = null,
    rgba_stored_pipeline: ?*facet.Pipeline = null,
    /// "shipped float stored"'s images, of halves, of one float and of
    /// four, and their views, the layout of a set of `stored_set_layout`
    /// for each, the two programs, each image's set and the last's sampled
    /// one (since 1.89).
    float_stored: [3]?*facet.Image = @splat(null),
    float_stored_views: [3]?*facet.ImageView = @splat(null),
    float_layout: ?*facet.PipelineLayout = null,
    float_pipelines: [2]?*facet.Pipeline = @splat(null),
    float_sets: [3]?*facet.DescriptorSet = @splat(null),
    float_sampled: ?*facet.DescriptorSet = null,
    /// "shipped whole numbers"' three textures, their views, the set
    /// layout of three combined samplers, its pipeline layout, the set,
    /// and the buffer their numbers come from (since 1.90).
    wholes: [3]?*facet.Image = @splat(null),
    whole_views: [3]?*facet.ImageView = @splat(null),
    whole_set_layout: ?*facet.DescriptorSetLayout = null,
    whole_layout: ?*facet.PipelineLayout = null,
    whole_set: ?*facet.DescriptorSet = null,
    whole_staging: ?*facet.Buffer = null,
    /// "shipped whole own"'s R32_UINT, its view, the pass of two subpasses
    /// that reads it, its framebuffer and its set (since 1.91).
    whole_own: ?*facet.Image = null,
    whole_own_view: ?*facet.ImageView = null,
    whole_own_pass: ?*facet.RenderPass = null,
    whole_own_frame: ?*facet.Framebuffer = null,
    whole_own_set: ?*facet.DescriptorSet = null,
    /// "shipped placed"'s set layout of one storage buffer the vertex
    /// and the fragment stage reach, its pipeline layout and its set, of
    /// `placed_bytes` of `uniforms` (since 1.92).
    placed_set_layout: ?*facet.DescriptorSetLayout = null,
    placed_layout: ?*facet.PipelineLayout = null,
    placed_set: ?*facet.DescriptorSet = null,
    /// "shipped vertex texture"'s set layout of one combined image
    /// sampler the vertex stage reaches, its pipeline layout and its set,
    /// of `sampler` and the first texture; "shipped vertex image"'s of one
    /// storage image the vertex stage reaches, and its set, of
    /// `rgba_stored` (since 1.95).
    vertex_sampler_set_layout: ?*facet.DescriptorSetLayout = null,
    vertex_sampler_layout: ?*facet.PipelineLayout = null,
    vertex_sampler_set: ?*facet.DescriptorSet = null,
    vertex_image_set_layout: ?*facet.DescriptorSetLayout = null,
    vertex_image_layout: ?*facet.PipelineLayout = null,
    vertex_image_set: ?*facet.DescriptorSet = null,
    /// "shipped whole stored"'s three images, of the formats of
    /// `wholes` and filled as they are, their views, the set layout of
    /// three storage images, its pipeline layout, the program, the set it
    /// writes through, and the set of `whole_set_layout` they are drawn
    /// through (since 1.96).
    whole_stored: [3]?*facet.Image = @splat(null),
    whole_stored_views: [3]?*facet.ImageView = @splat(null),
    whole_stored_set_layout: ?*facet.DescriptorSetLayout = null,
    whole_stored_layout: ?*facet.PipelineLayout = null,
    whole_stored_pipeline: ?*facet.Pipeline = null,
    whole_stored_set: ?*facet.DescriptorSet = null,
    whole_stored_sampled: ?*facet.DescriptorSet = null,
    /// "shipped extended stored"'s five images, of `extended_formats`,
    /// their views, their staging buffer, the set layout of five storage
    /// images and its pipeline layout, the program and the set it writes
    /// through; and the set layout of five textures of the fragment
    /// stage, its pipeline layout and the set they are drawn through
    /// (since 1.97).
    extended: [5]?*facet.Image = @splat(null),
    extended_views: [5]?*facet.ImageView = @splat(null),
    extended_staging: ?*facet.Buffer = null,
    extended_set_layout: ?*facet.DescriptorSetLayout = null,
    extended_layout: ?*facet.PipelineLayout = null,
    extended_pipeline: ?*facet.Pipeline = null,
    extended_set: ?*facet.DescriptorSet = null,
    extended_sampled_set_layout: ?*facet.DescriptorSetLayout = null,
    extended_sampled_layout: ?*facet.PipelineLayout = null,
    extended_sampled: ?*facet.DescriptorSet = null,
    rgba_stored_set: ?*facet.DescriptorSet = null,
    rgba_stored_sampled: ?*facet.DescriptorSet = null,
    drawn_resolving: ?*facet.RenderPass = null,
    drawn_resolving_frame: ?*facet.Framebuffer = null,
    /// What a shipped shader that reads the push constants is made with:
    /// no set, and the fragment stage's 20 bytes of them.
    push_layout: ?*facet.PipelineLayout = null,
    command_pool: ?*facet.CommandPool = null,
    commands: ?*facet.CommandBuffer = null,
    fence: ?*facet.Fence = null,
    secondary: ?*facet.CommandBuffer = null,
    /// What the indirect and compute cases write, and what they bind it with.
    computed: ?*facet.Buffer = null,
    numbers: ?*facet.Buffer = null,
    number_bytes: [*]u8 = undefined,
    compute_set_layout: ?*facet.DescriptorSetLayout = null,
    compute_set: ?*facet.DescriptorSet = null,
    /// What `Shipped.Uniformed` reads: a uniform buffer at binding 0 and
    /// a dynamic one at binding 1 of set 0, both in `uniforms`
    /// (`upUniforms`; since 1.28).
    uniforms: ?*facet.Buffer = null,
    uniform_set_layout: ?*facet.DescriptorSetLayout = null,
    uniform_layout: ?*facet.PipelineLayout = null,
    uniform_set: ?*facet.DescriptorSet = null,
    /// The same layout's set the uniform arrays and matrices read
    /// (since 1.29).
    blocks_set: ?*facet.DescriptorSet = null,
    /// A storage buffer at binding 0 of set 0, the 128 bytes of
    /// `uniforms` at 896, which the shipped storage buffer reads (since
    /// 1.32).
    storage_set_layout: ?*facet.DescriptorSetLayout = null,
    storage_layout: ?*facet.PipelineLayout = null,
    storage_set: ?*facet.DescriptorSet = null,
    /// A uniform buffer at binding 0 of set 0, the 128 bytes at 768 the
    /// uniform arrays read, and a storage buffer at binding 1, the 128 at
    /// 896, with 8 bytes of push constants: what the shipped block reads
    /// at offsets computed read (since 1.34).
    indexed_set_layout: ?*facet.DescriptorSetLayout = null,
    indexed_layout: ?*facet.PipelineLayout = null,
    indexed_set: ?*facet.DescriptorSet = null,
    /// The storage buffer the shipped stores write and read back, 128
    /// bytes of their own, and `indexed_layout`'s set of the uniform
    /// arrays' block and it (since 1.36).
    written: ?*facet.Buffer = null,
    written_bytes: [*]u8 = undefined,
    written_set: ?*facet.DescriptorSet = null,
    /// The storage buffer the shipped atomics change and read back, ten
    /// words in 64 bytes of their own, and `indexed_layout`'s set of the
    /// uniform arrays' block and it (since 1.37).
    counters: ?*facet.Buffer = null,
    counters_bytes: [*]u8 = undefined,
    counters_set: ?*facet.DescriptorSet = null,
    compute_layout: ?*facet.PipelineLayout = null,
    /// The cores' functions, then the shipped ones' (since 1.59).
    compute_pipelines: [7]?*facet.Pipeline = @splat(null),
    /// The pipelines of the case being drawn.
    made: [8]?*facet.Pipeline = @splat(null),
    made_count: u32 = 0,

    fn expect(result: facet.Result, failure: Failure) Failure!void {
        if (result == .error_device_lost) return error.DeviceLost;
        if (result != .success) return failure;
    }

    fn up(side: *Side) Failure!void {
        const fb = side.fb;
        fb.GetPhysicalDeviceMemoryProperties(side.physical, &side.memory);
        const queue_info = facet.DeviceQueueCreateInfo{};
        try expect(fb.CreateDevice(side.physical, &.{ .queue_create_info_count = 1, .queue_create_infos = @ptrCast(&queue_info) }, &side.device), error.NoDevice);
        var queue: ?*facet.Queue = null;
        fb.GetDeviceQueue(side.device.?, 0, 0, &queue);
        side.queue = queue.?;
        const device = side.device.?;

        var bytes = try side.buffer(@sizeOf(@TypeOf(geometry)), facet.BUFFER_USAGE_VERTEX_BUFFER, &side.vertices);
        @memcpy(bytes[0..@sizeOf(@TypeOf(geometry))], std.mem.asBytes(&geometry));
        bytes = try side.buffer(@sizeOf(@TypeOf(instance_places)), facet.BUFFER_USAGE_VERTEX_BUFFER, &side.places);
        @memcpy(bytes[0..@sizeOf(@TypeOf(instance_places))], std.mem.asBytes(&instance_places));
        const index_bytes = @sizeOf(@TypeOf(restart_indices)) + @sizeOf(@TypeOf(indices_16)) + @sizeOf(@TypeOf(indices_32)) + 8;
        bytes = try side.buffer(index_bytes, facet.BUFFER_USAGE_INDEX_BUFFER, &side.indices);
        @memcpy(bytes[0..@sizeOf(@TypeOf(restart_indices))], std.mem.asBytes(&restart_indices));
        @memcpy(bytes[offset_16..][0..@sizeOf(@TypeOf(indices_16))], std.mem.asBytes(&indices_16));
        @memcpy(bytes[offset_32..][0..@sizeOf(@TypeOf(indices_32))], std.mem.asBytes(&indices_32));

        // The depth, in the tiles alone.
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = .d16_unorm, .extent = extent, .usage = facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT }, facet.MEMORY_PROPERTY_LAZILY_ALLOCATED, &side.depth);
        side.depth_view = try side.view(side.depth.?, .d16_unorm, facet.IMAGE_ASPECT_DEPTH, 1);

        for (formats, 0..) |format, f| {
            for (0..2) |with_depth| for (0..2) |load| {
                const attachments = [2]facet.AttachmentDescription{
                    .{ .format = format, .load_op = if (load != 0) .load else .clear, .store_op = .store, .final_layout = .general },
                    .{ .format = .d16_unorm, .load_op = .clear, .final_layout = .depth_stencil_attachment_optimal },
                };
                const color = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
                const depth = facet.AttachmentReference{ .attachment = 1, .layout = .depth_stencil_attachment_optimal };
                const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color), .depth_stencil_attachment = if (with_depth != 0) &depth else null };
                try expect(fb.CreateRenderPass(device, &.{ .attachment_count = @intCast(1 + with_depth), .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.passes[f][with_depth][load]), error.Refused);
            };
            const block = try side.imageGiving(.{ .format = format, .extent = extent, .tiling = .linear, .usage = picture_usage }, facet.MEMORY_PROPERTY_HOST_VISIBLE, &side.pictures[f]);
            side.picture_views[f] = try side.view(side.pictures[f].?, format, facet.IMAGE_ASPECT_COLOR, 1);
            var data: ?*anyopaque = null;
            try expect(fb.MapMemory(device, block, 0, facet.WHOLE_SIZE, 0, &data), error.Refused);
            var layout: facet.SubresourceLayout = undefined;
            fb.GetImageSubresourceLayout(device, side.pictures[f].?, &.{}, &layout);
            side.picture_bytes[f] = @as([*]const u8, @ptrCast(data.?)) + @as(usize, @intCast(layout.offset));
            side.picture_pitch[f] = @intCast(layout.row_pitch);
            for (0..2) |with_depth| {
                const views = [2]*facet.ImageView{ side.picture_views[f].?, side.depth_view.? };
                try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.passes[f][with_depth][0].?, .attachment_count = @intCast(1 + with_depth), .attachments = &views, .width = side.width, .height = side.height }, &side.framebuffers[f][with_depth]), error.Refused);
            }
            try side.image(.{ .format = format, .extent = .{ .width = texture_side, .height = texture_side }, .mip_levels = texture_levels, .usage = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_TRANSFER_DST }, 0, &side.textures[f]);
            side.texture_views[f] = try side.view(side.textures[f].?, format, facet.IMAGE_ASPECT_COLOR, texture_levels);
        }

        for (stencil_formats, 0..) |format, k| {
            try side.image(.{ .format = format, .extent = extent, .usage = facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT }, facet.MEMORY_PROPERTY_LAZILY_ALLOCATED, &side.stencil_images[k]);
            side.stencil_views[k] = try side.view(side.stencil_images[k].?, format, facet.IMAGE_ASPECT_STENCIL, 1);
            const attachments = [2]facet.AttachmentDescription{
                .{ .format = formats[0], .load_op = .clear, .store_op = .store, .final_layout = .general },
                .{ .format = format, .load_op = .clear, .stencil_load_op = .clear, .final_layout = .depth_stencil_attachment_optimal },
            };
            const color = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
            const depth = facet.AttachmentReference{ .attachment = 1, .layout = .depth_stencil_attachment_optimal };
            const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color), .depth_stencil_attachment = &depth };
            try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.stencil_passes[k]), error.Refused);
            const views = [2]*facet.ImageView{ side.picture_views[0].?, side.stencil_views[k].? };
            try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.stencil_passes[k].?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.stencil_framebuffers[k]), error.Refused);
        }

        const binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .sampled_image, .stage_flags = facet.SHADER_STAGE_FRAGMENT };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&binding) }, &side.set_layout), error.Refused);
        // The last two are "shipped stored"'s (since 1.77), and the two
        // after them "shipped whole own"'s (since 1.91) and "shipped
        // placed"'s (since 1.92); then the two of the vertex stage (since
        // 1.95), "shipped whole stored"'s two (since 1.96), and "shipped
        // extended stored"'s two (since 1.97).
        try expect(fb.CreateDescriptorPool(device, &.{ .max_sets = formats.len + 10 + layered_count + throughs.len + shadow_ops.len + formats.len * 2 + 4 + 2 + 1 + 2 + 1 + 4 + 1 + 1 + 1 + 2 + 2 + 2 }, &side.descriptor_pool), error.Refused);
        const layouts: [formats.len]?*facet.DescriptorSetLayout = @splat(side.set_layout);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = formats.len, .set_layouts = @ptrCast(&layouts) }, &side.sets), error.Refused);
        for (side.sets, side.texture_views) |set, texture_view| {
            const image_info = facet.DescriptorImageInfo{ .image_view = texture_view };
            const write = facet.WriteDescriptorSet{ .dst_set = set.?, .dst_binding = 0, .descriptor_type = .sampled_image, .image_info = @ptrCast(&image_info) };
            fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
        }
        const combined = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .combined_image_sampler, .stage_flags = facet.SHADER_STAGE_FRAGMENT };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&combined) }, &side.sampler_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.sampler_set_layout) }, &side.sampler_layout), error.Refused);
        // 32 bytes: the shipped integers' two vectors of four (since 1.33).
        const fragment_push = facet.PushConstantRange{ .stage_flags = facet.SHADER_STAGE_FRAGMENT, .size = 32 };
        try expect(fb.CreatePipelineLayout(device, &.{ .push_constant_range_count = 1, .push_constant_ranges = @ptrCast(&fragment_push) }, &side.push_layout), error.Refused);
        // The texture's own levels: the V3D samples through no sampler
        // that holds them to fewer (`texture.samplingOf`), and draws the
        // missing colour instead.
        try expect(fb.CreateSampler(device, &.{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = facet.texture.lod_unclamped }, &side.sampler), error.Refused);
        var sampled_sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.sampler_set_layout) }, &sampled_sets), error.Refused);
        side.sampler_set = sampled_sets[0];
        const sampled_info = facet.DescriptorImageInfo{ .sampler = side.sampler, .image_view = side.texture_views[0] };
        const sampled_write = facet.WriteDescriptorSet{ .dst_set = side.sampler_set.?, .dst_binding = 0, .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&sampled_info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&sampled_write), 0, null);
        // The second texture, mirrored where the first repeats, at set 1
        // beside it (since 1.41).
        try expect(fb.CreateSampler(device, &.{ .mag_filter = .nearest, .min_filter = .nearest, .address_mode_u = .mirrored_repeat, .address_mode_v = .mirrored_repeat, .max_lod = facet.texture.lod_unclamped }, &side.second_sampler), error.Refused);
        var second_sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.sampler_set_layout) }, &second_sets), error.Refused);
        side.second_set = second_sets[0];
        const second_info = facet.DescriptorImageInfo{ .sampler = side.second_sampler, .image_view = side.texture_views[2] };
        const second_write = facet.WriteDescriptorSet{ .dst_set = side.second_set.?, .dst_binding = 0, .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&second_info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&second_write), 0, null);
        const two_sets = [2]?*facet.DescriptorSetLayout{ side.sampler_set_layout, side.sampler_set_layout };
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 2, .set_layouts = @ptrCast(&two_sets) }, &side.two_layout), error.Refused);
        side.first_level = try side.view(side.textures[0].?, formats[0], facet.IMAGE_ASPECT_COLOR, 1);
        // The module ships the SPIR-V of the shaders above beside the
        // functions: the flag says so, and `code_size` that the program's
        // memory is a `shader.Module` wide.
        try expect(fb.CreateShaderModule(device, &.{ .flags = facet.SHADER_MODULE_CREATE_SPIRV, .code_size = @sizeOf(shader.Module), .code = &code }, &side.module), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.set_layout) }, &side.layout), error.Refused);
        try expect(fb.CreateCommandPool(device, &.{ .flags = facet.COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER }, &side.command_pool), error.Refused);
        var commands: [1]?*facet.CommandBuffer = undefined;
        try expect(fb.AllocateCommandBuffers(device, &.{ .command_pool = side.command_pool.?, .command_buffer_count = 1 }, &commands), error.Refused);
        side.commands = commands[0];
        try expect(fb.AllocateCommandBuffers(device, &.{ .command_pool = side.command_pool.?, .level = .secondary }, &commands), error.Refused);
        side.secondary = commands[0];
        _ = try side.buffer(@sizeOf(@TypeOf(geometry)), facet.BUFFER_USAGE_STORAGE_BUFFER | facet.BUFFER_USAGE_VERTEX_BUFFER, &side.computed);
        side.number_bytes = try side.buffer(256, facet.BUFFER_USAGE_STORAGE_BUFFER | facet.BUFFER_USAGE_INDIRECT_BUFFER, &side.numbers);
        const compute_bindings = [2]facet.DescriptorSetLayoutBinding{
            .{ .binding = 0, .descriptor_type = .storage_buffer, .stage_flags = facet.SHADER_STAGE_COMPUTE },
            .{ .binding = 1, .descriptor_type = .storage_buffer, .stage_flags = facet.SHADER_STAGE_COMPUTE },
        };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 2, .bindings = &compute_bindings }, &side.compute_set_layout), error.Refused);
        var made_sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.compute_set_layout) }, &made_sets), error.Refused);
        side.compute_set = made_sets[0];
        const buffer_infos = [2]facet.DescriptorBufferInfo{ .{ .buffer = side.computed }, .{ .buffer = side.numbers } };
        const buffer_writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.compute_set.?, .dst_binding = 0, .descriptor_type = .storage_buffer, .buffer_info = @ptrCast(&buffer_infos[0]) },
            .{ .dst_set = side.compute_set.?, .dst_binding = 1, .descriptor_type = .storage_buffer, .buffer_info = @ptrCast(&buffer_infos[1]) },
        };
        fb.UpdateDescriptorSets(device, 2, &buffer_writes, 0, null);
        const compute_push = facet.PushConstantRange{ .stage_flags = facet.SHADER_STAGE_COMPUTE, .size = 8 };
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.compute_set_layout), .push_constant_range_count = 1, .push_constant_ranges = @ptrCast(&compute_push) }, &side.compute_layout), error.Refused);
        const compute_infos = [7]facet.ComputePipelineCreateInfo{
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "vertices" }, .layout = side.compute_layout.? },
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "numbers" }, .layout = side.compute_layout.? },
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped vertices" }, .layout = side.compute_layout.? },
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped numbers" }, .layout = side.compute_layout.? },
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped shared" }, .layout = side.compute_layout.? },
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped readonly" }, .layout = side.compute_layout.? },
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped branches" }, .layout = side.compute_layout.? },
        };
        try expect(fb.CreateComputePipelines(device, null, compute_infos.len, &compute_infos, &side.compute_pipelines), error.Refused);
        try expect(fb.CreateFence(device, &.{}, &side.fence), error.Refused);
        try side.upUniforms();
        try side.stageTextures();
        try side.upLayered();
        try side.upThroughs();
        try side.upPasses();
        try side.upShadow();
        try side.upFour();
        try side.upDrawn();
        try side.upInput();
        try side.upFourInput();
        try side.upMarks();
        try side.upStored();
        try side.upWholes();
        try side.upWholeOwn();
        try side.upPlaced();
        try side.upVertexReached();
    }

    /// The vertex stage's combined image sampler and storage image, each
    /// a set layout of one binding of the vertex stage alone (since
    /// 1.95).
    fn upVertexReached(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const sampler_binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .combined_image_sampler, .stage_flags = facet.SHADER_STAGE_VERTEX };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&sampler_binding) }, &side.vertex_sampler_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.vertex_sampler_set_layout) }, &side.vertex_sampler_layout), error.Refused);
        const image_binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .storage_image, .stage_flags = facet.SHADER_STAGE_VERTEX };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&image_binding) }, &side.vertex_image_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.vertex_image_set_layout) }, &side.vertex_image_layout), error.Refused);
        const layouts = [2]?*facet.DescriptorSetLayout{ side.vertex_sampler_set_layout, side.vertex_image_set_layout };
        var sets: [2]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 2, .set_layouts = @ptrCast(&layouts) }, &sets), error.Refused);
        side.vertex_sampler_set = sets[0].?;
        side.vertex_image_set = sets[1].?;
        const infos = [2]facet.DescriptorImageInfo{ .{ .sampler = side.sampler, .image_view = side.texture_views[0] }, .{ .image_view = side.rgba_stored_view, .image_layout = .general } };
        const writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.vertex_sampler_set.?, .dst_binding = 0, .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&infos[0]) },
            .{ .dst_set = side.vertex_image_set.?, .dst_binding = 0, .descriptor_type = .storage_image, .image_info = @ptrCast(&infos[1]) },
        };
        fb.UpdateDescriptorSets(device, 2, &writes, 0, null);
    }

    /// "shipped placed"'s set: `placed_bytes` of `uniforms`, zero until a
    /// vertex program stores there, a storage buffer to the vertex and
    /// the fragment stage (since 1.92).
    fn upPlaced(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .storage_buffer, .stage_flags = facet.SHADER_STAGE_VERTEX | facet.SHADER_STAGE_FRAGMENT };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&binding) }, &side.placed_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.placed_set_layout) }, &side.placed_layout), error.Refused);
        var sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.placed_set_layout) }, &sets), error.Refused);
        side.placed_set = sets[0].?;
        const info = facet.DescriptorBufferInfo{ .buffer = side.uniforms, .offset = placed_offset, .range = placed_bytes };
        const write = facet.WriteDescriptorSet{ .dst_set = side.placed_set.?, .dst_binding = 0, .descriptor_type = .storage_buffer, .buffer_info = @ptrCast(&info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
    }

    /// "shipped whole own"'s R32_UINT, read by the subpass that draws into
    /// it, in the general layout a loop is in, and by the next one into the
    /// picture, as `own_pass` reads its colour (since 1.91). It is made
    /// both drawn and read as an input attachment: on the V3D since facet
    /// 1.243, which refused it before.
    fn upWholeOwn(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = .r32_uint, .extent = extent, .usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT }, 0, &side.whole_own);
        side.whole_own_view = try side.view(side.whole_own.?, .r32_uint, facet.IMAGE_ASPECT_COLOR, 1);
        const attachments = [2]facet.AttachmentDescription{
            .{ .format = .r32_uint, .load_op = .clear, .store_op = .dont_care, .final_layout = .general },
            .{ .format = formats[0], .load_op = .clear, .store_op = .store, .final_layout = .general },
        };
        const own = facet.AttachmentReference{ .attachment = 0, .layout = .general };
        const picture = facet.AttachmentReference{ .attachment = 1, .layout = .general };
        const subpasses = [2]facet.SubpassDescription{
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&own), .color_attachment_count = 1, .color_attachments = @ptrCast(&own) },
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&own), .color_attachment_count = 1, .color_attachments = @ptrCast(&picture) },
        };
        // The barriers inside the first are by region, as a subpass's
        // dependency on itself is to say; the second waits for the first.
        const written = facet.SubpassDependency{
            .src_subpass = 0,
            .dst_subpass = 1,
            .src_stage_mask = facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT,
            .dst_stage_mask = facet.PIPELINE_STAGE_FRAGMENT_SHADER,
            .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_INPUT_ATTACHMENT_READ,
            .dependency_flags = facet.DEPENDENCY_BY_REGION,
        };
        const dependencies = [2]facet.SubpassDependency{
            .{ .src_subpass = 0, .dst_subpass = 0, .src_stage_mask = written.src_stage_mask, .dst_stage_mask = written.dst_stage_mask, .src_access_mask = written.src_access_mask, .dst_access_mask = written.dst_access_mask, .dependency_flags = facet.DEPENDENCY_BY_REGION },
            written,
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 2, .subpasses = &subpasses, .dependency_count = 2, .dependencies = &dependencies }, &side.whole_own_pass), error.Refused);
        const views = [2]*facet.ImageView{ side.whole_own_view.?, side.picture_views[0].? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.whole_own_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.whole_own_frame), error.Refused);
        var sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.input_set_layout) }, &sets), error.Refused);
        side.whole_own_set = sets[0].?;
        const info = facet.DescriptorImageInfo{ .image_view = side.whole_own_view.?, .image_layout = .general };
        const write = facet.WriteDescriptorSet{ .dst_set = side.whole_own_set.?, .dst_binding = 0, .descriptor_type = .input_attachment, .image_info = @ptrCast(&info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
    }

    /// "shipped whole numbers"' three textures, filled from a buffer
    /// (`wholeTexel`), and their set of three combined samplers, each the
    /// nearest sampler of the draws (since 1.90).
    fn upWholes(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const kinds = [3]facet.Format{ .r8g8b8a8_uint, .r16g16b16a16_sint, .r32_uint };
        const square = facet.Extent3D{ .width = whole_side, .height = whole_side };
        for (kinds, 0..) |format, k| {
            try side.image(.{ .format = format, .extent = square, .usage = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_TRANSFER_DST }, 0, &side.wholes[k]);
            side.whole_views[k] = try side.view(side.wholes[k].?, format, facet.IMAGE_ASPECT_COLOR, 1);
            // "shipped whole stored"'s, a storage image as well (since
            // 1.96).
            try side.image(.{ .format = format, .extent = square, .usage = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_STORAGE | facet.IMAGE_USAGE_TRANSFER_DST }, 0, &side.whole_stored[k]);
            side.whole_stored_views[k] = try side.view(side.whole_stored[k].?, format, facet.IMAGE_ASPECT_COLOR, 1);
        }
        var bindings: [3]facet.DescriptorSetLayoutBinding = undefined;
        for (&bindings, 0..) |*binding, k| binding.* = .{ .binding = @intCast(k), .descriptor_type = .combined_image_sampler, .stage_flags = facet.SHADER_STAGE_FRAGMENT };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 3, .bindings = &bindings }, &side.whole_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.whole_set_layout) }, &side.whole_layout), error.Refused);
        var sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.whole_set_layout) }, &sets), error.Refused);
        side.whole_set = sets[0];
        var infos: [3]facet.DescriptorImageInfo = undefined;
        var writes: [3]facet.WriteDescriptorSet = undefined;
        for (0..3) |k| {
            infos[k] = .{ .sampler = side.sampler, .image_view = side.whole_views[k] };
            writes[k] = .{ .dst_set = side.whole_set.?, .dst_binding = @intCast(k), .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&infos[k]) };
        }
        fb.UpdateDescriptorSets(device, 3, &writes, 0, null);

        const staged = try side.buffer(whole_side * whole_side * 16, facet.BUFFER_USAGE_TRANSFER_SRC, &side.whole_staging);
        const commands = side.commands.?;
        try expect(fb.BeginCommandBuffer(commands, &.{ .flags = facet.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT }), error.Refused);
        var used: usize = 0;
        for (0..3) |k| {
            const region = facet.BufferImageCopy{ .buffer_offset = used, .image_extent = square };
            for (0..whole_side) |y| for (0..whole_side) |x| {
                used += wholeTexel(k, @intCast(x), @intCast(y), staged[used .. whole_side * whole_side * 16]);
            };
            fb.CmdCopyBufferToImage(commands, side.whole_staging.?, side.wholes[k].?, .transfer_dst_optimal, 1, @ptrCast(&region));
            fb.CmdCopyBufferToImage(commands, side.whole_staging.?, side.whole_stored[k].?, .transfer_dst_optimal, 1, @ptrCast(&region));
        }
        try side.submit();
        try side.upWholeStored();
        try side.upExtended();
    }

    /// "shipped extended stored"'s images, filled, its program and its
    /// two sets (since 1.97).
    fn upExtended(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const square = facet.Extent3D{ .width = whole_side, .height = whole_side };
        for (extended_formats, 0..) |format, k| {
            try side.image(.{ .format = format, .extent = square, .usage = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_STORAGE | facet.IMAGE_USAGE_TRANSFER_DST }, 0, &side.extended[k]);
            side.extended_views[k] = try side.view(side.extended[k].?, format, facet.IMAGE_ASPECT_COLOR, 1);
        }
        var storage_bindings: [5]facet.DescriptorSetLayoutBinding = undefined;
        var sampled_bindings: [5]facet.DescriptorSetLayoutBinding = undefined;
        for (&storage_bindings, &sampled_bindings, 0..) |*storage, *texture_binding, k| {
            storage.* = .{ .binding = @intCast(k), .descriptor_type = .storage_image, .stage_flags = facet.SHADER_STAGE_COMPUTE };
            texture_binding.* = .{ .binding = @intCast(k), .descriptor_type = .combined_image_sampler, .stage_flags = facet.SHADER_STAGE_FRAGMENT };
        }
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 5, .bindings = &storage_bindings }, &side.extended_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.extended_set_layout) }, &side.extended_layout), error.Refused);
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 5, .bindings = &sampled_bindings }, &side.extended_sampled_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.extended_sampled_set_layout) }, &side.extended_sampled_layout), error.Refused);
        const info = facet.ComputePipelineCreateInfo{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped extended stored" }, .layout = side.extended_layout.? };
        var made: [1]?*facet.Pipeline = undefined;
        try expect(fb.CreateComputePipelines(device, null, 1, @ptrCast(&info), &made), error.Refused);
        side.extended_pipeline = made[0];
        const layouts = [2]?*facet.DescriptorSetLayout{ side.extended_set_layout, side.extended_sampled_set_layout };
        var sets: [2]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 2, .set_layouts = @ptrCast(&layouts) }, &sets), error.Refused);
        side.extended_set = sets[0];
        side.extended_sampled = sets[1];
        var infos: [10]facet.DescriptorImageInfo = undefined;
        var writes: [10]facet.WriteDescriptorSet = undefined;
        for (0..5) |k| {
            infos[k] = .{ .image_view = side.extended_views[k], .image_layout = .general };
            writes[k] = .{ .dst_set = side.extended_set.?, .dst_binding = @intCast(k), .descriptor_type = .storage_image, .image_info = @ptrCast(&infos[k]) };
            infos[5 + k] = .{ .sampler = side.sampler, .image_view = side.extended_views[k], .image_layout = .general };
            writes[5 + k] = .{ .dst_set = side.extended_sampled.?, .dst_binding = @intCast(k), .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&infos[5 + k]) };
        }
        fb.UpdateDescriptorSets(device, 10, &writes, 0, null);

        const room = whole_side * whole_side * 17;
        const staged = try side.buffer(room, facet.BUFFER_USAGE_TRANSFER_SRC, &side.extended_staging);
        const commands = side.commands.?;
        try expect(fb.BeginCommandBuffer(commands, &.{ .flags = facet.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT }), error.Refused);
        var used: usize = 0;
        for (0..5) |k| {
            const region = facet.BufferImageCopy{ .buffer_offset = used, .image_extent = square };
            for (0..whole_side) |y| for (0..whole_side) |x| {
                used += extendedTexel(k, @intCast(x), @intCast(y), staged[used..room]);
            };
            fb.CmdCopyBufferToImage(commands, side.extended_staging.?, side.extended[k].?, .transfer_dst_optimal, 1, @ptrCast(&region));
        }
        try side.submit();
    }

    /// "shipped whole stored"'s program and its two sets (since 1.96).
    fn upWholeStored(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        var bindings: [3]facet.DescriptorSetLayoutBinding = undefined;
        for (&bindings, 0..) |*binding, k| binding.* = .{ .binding = @intCast(k), .descriptor_type = .storage_image, .stage_flags = facet.SHADER_STAGE_COMPUTE };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 3, .bindings = &bindings }, &side.whole_stored_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.whole_stored_set_layout) }, &side.whole_stored_layout), error.Refused);
        const info = facet.ComputePipelineCreateInfo{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped whole stored" }, .layout = side.whole_stored_layout.? };
        var made: [1]?*facet.Pipeline = undefined;
        try expect(fb.CreateComputePipelines(device, null, 1, @ptrCast(&info), &made), error.Refused);
        side.whole_stored_pipeline = made[0];
        const layouts = [2]?*facet.DescriptorSetLayout{ side.whole_stored_set_layout, side.whole_set_layout };
        var sets: [2]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 2, .set_layouts = @ptrCast(&layouts) }, &sets), error.Refused);
        side.whole_stored_set = sets[0];
        side.whole_stored_sampled = sets[1];
        var infos: [6]facet.DescriptorImageInfo = undefined;
        var writes: [6]facet.WriteDescriptorSet = undefined;
        for (0..3) |k| {
            infos[k] = .{ .image_view = side.whole_stored_views[k], .image_layout = .general };
            writes[k] = .{ .dst_set = side.whole_stored_set.?, .dst_binding = @intCast(k), .descriptor_type = .storage_image, .image_info = @ptrCast(&infos[k]) };
            infos[3 + k] = .{ .sampler = side.sampler, .image_view = side.whole_stored_views[k], .image_layout = .general };
            writes[3 + k] = .{ .dst_set = side.whole_stored_sampled.?, .dst_binding = @intCast(k), .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&infos[3 + k]) };
        }
        fb.UpdateDescriptorSets(device, 6, &writes, 0, null);
    }

    /// The image of four samples, its depth, and the two passes over them:
    /// `resolving`, whose subpass resolves the colour into the first
    /// picture, and `four_alone`, which keeps it for a transfer.
    fn upFour(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = formats[0], .extent = extent, .samples = 4, .usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_TRANSFER_SRC }, 0, &side.four);
        side.four_view = try side.view(side.four.?, formats[0], facet.IMAGE_ASPECT_COLOR, 1);
        try side.image(.{ .format = .d16_unorm, .extent = extent, .samples = 4, .usage = facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT }, facet.MEMORY_PROPERTY_LAZILY_ALLOCATED, &side.four_depth);
        side.four_depth_view = try side.view(side.four_depth.?, .d16_unorm, facet.IMAGE_ASPECT_DEPTH, 1);
        const color = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
        {
            const attachments = [3]facet.AttachmentDescription{
                .{ .format = formats[0], .samples = 4, .load_op = .clear, .store_op = .store, .final_layout = .color_attachment_optimal },
                .{ .format = formats[0], .load_op = .dont_care, .store_op = .store, .final_layout = .general },
                .{ .format = .d16_unorm, .samples = 4, .load_op = .clear, .final_layout = .depth_stencil_attachment_optimal },
            };
            const resolve = facet.AttachmentReference{ .attachment = 1, .layout = .color_attachment_optimal };
            const depth = facet.AttachmentReference{ .attachment = 2, .layout = .depth_stencil_attachment_optimal };
            const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color), .resolve_attachments = @ptrCast(&resolve), .depth_stencil_attachment = &depth };
            try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 3, .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.resolving), error.Refused);
            const views = [3]*facet.ImageView{ side.four_view.?, side.picture_views[0].?, side.four_depth_view.? };
            try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.resolving.?, .attachment_count = 3, .attachments = &views, .width = side.width, .height = side.height }, &side.resolving_frame), error.Refused);
        }
        const attachments = [2]facet.AttachmentDescription{
            .{ .format = formats[0], .samples = 4, .load_op = .clear, .store_op = .store, .final_layout = .transfer_src_optimal },
            .{ .format = .d16_unorm, .samples = 4, .load_op = .clear, .final_layout = .depth_stencil_attachment_optimal },
        };
        const depth = facet.AttachmentReference{ .attachment = 1, .layout = .depth_stencil_attachment_optimal };
        const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color), .depth_stencil_attachment = &depth };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.four_alone), error.Refused);
        const views = [2]*facet.ImageView{ side.four_view.?, side.four_depth_view.? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.four_alone.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.four_alone_frame), error.Refused);
        // Sampled, and given its texels by a copy (since 1.73).
        try side.image(.{ .format = formats[0], .extent = extent, .samples = 4, .usage = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_TRANSFER_DST }, 0, &side.four_sampled);
        side.four_sampled_view = try side.view(side.four_sampled.?, formats[0], facet.IMAGE_ASPECT_COLOR, 1);
        var sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.sampler_set_layout) }, &sets), error.Refused);
        side.four_sampled_set = sets[0];
        const info = facet.DescriptorImageInfo{ .sampler = side.sampler, .image_view = side.four_sampled_view, .image_layout = .shader_read_only_optimal };
        const write = facet.WriteDescriptorSet{ .dst_set = side.four_sampled_set.?, .dst_binding = 0, .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
    }

    /// The images drawn into and sampled at once, their passes,
    /// framebuffers and sets (`drawn`; since 1.74), after `upFour`, whose
    /// colour and depth two of the passes draw into.
    fn upDrawn(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_TRANSFER_DST;
        const color = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
        for (formats, 0..) |format, f| {
            try side.image(.{ .format = format, .extent = .{ .width = side.width, .height = side.height }, .mip_levels = 2, .usage = usage }, 0, &side.drawn[f]);
            const attachment = facet.AttachmentDescription{ .format = format, .load_op = .clear, .store_op = .store, .final_layout = .shader_read_only_optimal };
            const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color) };
            try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 1, .attachments = @ptrCast(&attachment), .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.drawn_passes[f]), error.Refused);
            for (0..2) |level| {
                const range = facet.ImageSubresourceRange{ .aspect_mask = facet.IMAGE_ASPECT_COLOR, .base_mip_level = @intCast(level), .level_count = 1 };
                try expect(fb.CreateImageView(device, &.{ .image = side.drawn[f].?, .format = format, .subresource_range = range }, &side.drawn_views[f][level]), error.Refused);
                const views = [1]*facet.ImageView{side.drawn_views[f][level].?};
                const size = side.levelSize(@intCast(level));
                try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.drawn_passes[f].?, .attachment_count = 1, .attachments = &views, .width = size[0], .height = size[1] }, &side.drawn_frames[f][level]), error.Refused);
                side.drawn_sets[f][level] = try side.samplerSet(side.drawn_views[f][level].?);
            }
        }
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = formats[0], .extent = extent, .samples = 4, .usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_SAMPLED }, 0, &side.four_drawn);
        side.four_drawn_view = try side.view(side.four_drawn.?, formats[0], facet.IMAGE_ASPECT_COLOR, 1);
        const depth = facet.AttachmentReference{ .attachment = 1, .layout = .depth_stencil_attachment_optimal };
        {
            const attachments = [2]facet.AttachmentDescription{
                .{ .format = formats[0], .samples = 4, .load_op = .clear, .store_op = .store, .final_layout = .shader_read_only_optimal },
                .{ .format = .d16_unorm, .samples = 4, .load_op = .clear, .final_layout = .depth_stencil_attachment_optimal },
            };
            const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color), .depth_stencil_attachment = &depth };
            try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.four_drawn_pass), error.Refused);
            const views = [2]*facet.ImageView{ side.four_drawn_view.?, side.four_depth_view.? };
            try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.four_drawn_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.four_drawn_frame), error.Refused);
        }
        side.four_drawn_set = try side.samplerSet(side.four_drawn_view.?);
        // Resolving into the first format's level 0, which a clear may
        // have filled first: what lies outside the render area is kept.
        const attachments = [3]facet.AttachmentDescription{
            .{ .format = formats[0], .samples = 4, .load_op = .clear, .store_op = .store, .final_layout = .color_attachment_optimal },
            .{ .format = formats[0], .load_op = .dont_care, .store_op = .store, .initial_layout = .general, .final_layout = .shader_read_only_optimal },
            .{ .format = .d16_unorm, .samples = 4, .load_op = .clear, .final_layout = .depth_stencil_attachment_optimal },
        };
        const resolve = facet.AttachmentReference{ .attachment = 1, .layout = .color_attachment_optimal };
        const depth_third = facet.AttachmentReference{ .attachment = 2, .layout = .depth_stencil_attachment_optimal };
        const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color), .resolve_attachments = @ptrCast(&resolve), .depth_stencil_attachment = &depth_third };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 3, .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.drawn_resolving), error.Refused);
        const views = [3]*facet.ImageView{ side.four_view.?, side.drawn_views[0][0].?, side.four_depth_view.? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.drawn_resolving.?, .attachment_count = 3, .attachments = &views, .width = side.width, .height = side.height }, &side.drawn_resolving_frame), error.Refused);
    }

    /// The texture a compute function writes through as a storage image,
    /// and what it writes it and a draw samples it through (`stored`;
    /// since 1.76).
    fn upStored(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        try side.image(.{ .format = formats[0], .extent = .{ .width = stored_side, .height = stored_side }, .usage = facet.IMAGE_USAGE_STORAGE | facet.IMAGE_USAGE_SAMPLED }, 0, &side.stored);
        side.stored_view = try side.view(side.stored.?, formats[0], facet.IMAGE_ASPECT_COLOR, 1);
        // A fragment program's too, "shipped drawn stored"'s (since 1.78).
        const binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .storage_image, .stage_flags = facet.SHADER_STAGE_COMPUTE | facet.SHADER_STAGE_FRAGMENT };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&binding) }, &side.stored_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.stored_set_layout) }, &side.stored_layout), error.Refused);
        const info = facet.ComputePipelineCreateInfo{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "stored" }, .layout = side.stored_layout.? };
        var made: [1]?*facet.Pipeline = undefined;
        try expect(fb.CreateComputePipelines(device, null, 1, @ptrCast(&info), &made), error.Refused);
        side.stored_pipeline = made[0];
        const layouts = [2]?*facet.DescriptorSetLayout{ side.stored_set_layout, side.set_layout };
        var sets: [2]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 2, .set_layouts = @ptrCast(&layouts) }, &sets), error.Refused);
        side.stored_set = sets[0];
        side.stored_sampled = sets[1];
        const infos = [2]facet.DescriptorImageInfo{ .{ .image_view = side.stored_view, .image_layout = .general }, .{ .image_view = side.stored_view, .image_layout = .general } };
        const writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.stored_set.?, .dst_binding = 0, .descriptor_type = .storage_image, .image_info = @ptrCast(&infos[0]) },
            .{ .dst_set = side.stored_sampled.?, .dst_binding = 0, .descriptor_type = .sampled_image, .image_info = @ptrCast(&infos[1]) },
        };
        fb.UpdateDescriptorSets(device, 2, &writes, 0, null);
        try side.upRgbaStored();
        try side.upFloatStored();
    }

    /// "shipped float stored"'s three images, R16G16B16A16_SFLOAT,
    /// R32_SFLOAT and R32G32B32A32_SFLOAT, the formats the words' Rgba16f,
    /// R32f and Rgba32f name, each written through a set of
    /// `stored_set_layout` of its own, set 0, 1 and 2 of one layout, and
    /// the last sampled through the draws' (since 1.89).
    fn upFloatStored(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const kinds = [3]facet.Format{ .r16g16b16a16_sfloat, .r32_sfloat, .r32g32b32a32_sfloat };
        for (kinds, 0..) |format, k| {
            const read_back: u32 = if (k == 2) facet.IMAGE_USAGE_SAMPLED else 0;
            try side.image(.{ .format = format, .extent = .{ .width = stored_side, .height = stored_side }, .usage = facet.IMAGE_USAGE_STORAGE | read_back }, 0, &side.float_stored[k]);
            side.float_stored_views[k] = try side.view(side.float_stored[k].?, format, facet.IMAGE_ASPECT_COLOR, 1);
        }
        const set_layouts = [3]?*facet.DescriptorSetLayout{ side.stored_set_layout, side.stored_set_layout, side.stored_set_layout };
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 3, .set_layouts = @ptrCast(&set_layouts) }, &side.float_layout), error.Refused);
        const infos = [2]facet.ComputePipelineCreateInfo{
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped half stored" }, .layout = side.float_layout.? },
            .{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped float halved" }, .layout = side.float_layout.? },
        };
        try expect(fb.CreateComputePipelines(device, null, 2, &infos, &side.float_pipelines), error.Refused);
        const layouts = [4]?*facet.DescriptorSetLayout{ side.stored_set_layout, side.stored_set_layout, side.stored_set_layout, side.set_layout };
        var sets: [4]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 4, .set_layouts = @ptrCast(&layouts) }, &sets), error.Refused);
        side.float_sets = sets[0..3].*;
        side.float_sampled = sets[3];
        var images: [4]facet.DescriptorImageInfo = undefined;
        var writes: [4]facet.WriteDescriptorSet = undefined;
        for (0..4) |k| {
            images[k] = .{ .image_view = side.float_stored_views[@min(k, 2)], .image_layout = .general };
            writes[k] = .{ .dst_set = sets[k].?, .dst_binding = 0, .descriptor_type = if (k < 3) .storage_image else .sampled_image, .image_info = @ptrCast(&images[k]) };
        }
        fb.UpdateDescriptorSets(device, 4, &writes, 0, null);
    }

    /// "shipped stored"'s R8G8B8A8 image, the one format the words' Rgba8
    /// names (since 1.77), written through `stored_layout`'s set and
    /// sampled through the draws'.
    fn upRgbaStored(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        try side.image(.{ .format = .r8g8b8a8_unorm, .extent = .{ .width = stored_side, .height = stored_side }, .usage = facet.IMAGE_USAGE_STORAGE | facet.IMAGE_USAGE_SAMPLED }, 0, &side.rgba_stored);
        side.rgba_stored_view = try side.view(side.rgba_stored.?, .r8g8b8a8_unorm, facet.IMAGE_ASPECT_COLOR, 1);
        const info = facet.ComputePipelineCreateInfo{ .stage = .{ .stage = facet.SHADER_STAGE_COMPUTE, .module = side.module.?, .name = "shipped stored" }, .layout = side.stored_layout.? };
        var made: [1]?*facet.Pipeline = undefined;
        try expect(fb.CreateComputePipelines(device, null, 1, @ptrCast(&info), &made), error.Refused);
        side.rgba_stored_pipeline = made[0];
        const layouts = [2]?*facet.DescriptorSetLayout{ side.stored_set_layout, side.set_layout };
        var sets: [2]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 2, .set_layouts = @ptrCast(&layouts) }, &sets), error.Refused);
        side.rgba_stored_set = sets[0];
        side.rgba_stored_sampled = sets[1];
        const infos = [2]facet.DescriptorImageInfo{ .{ .image_view = side.rgba_stored_view, .image_layout = .general }, .{ .image_view = side.rgba_stored_view, .image_layout = .general } };
        const writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.rgba_stored_set.?, .dst_binding = 0, .descriptor_type = .storage_image, .image_info = @ptrCast(&infos[0]) },
            .{ .dst_set = side.rgba_stored_sampled.?, .dst_binding = 0, .descriptor_type = .sampled_image, .image_info = @ptrCast(&infos[1]) },
        };
        fb.UpdateDescriptorSets(device, 2, &writes, 0, null);
    }

    /// The image a later subpass reads as an input attachment and all
    /// that reads it (`input`; since 1.75). The first subpass draws into
    /// it and the pass does not keep it: the second reads it at each
    /// pixel's own place and draws into the first picture.
    fn upInput(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = formats[0], .extent = extent, .usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT }, 0, &side.input);
        side.input_view = try side.view(side.input.?, formats[0], facet.IMAGE_ASPECT_COLOR, 1);
        const attachments = [2]facet.AttachmentDescription{
            .{ .format = formats[0], .load_op = .clear, .store_op = .dont_care, .final_layout = .shader_read_only_optimal },
            .{ .format = formats[0], .load_op = .clear, .store_op = .store, .final_layout = .general },
        };
        const drawn = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
        const read = facet.AttachmentReference{ .attachment = 0, .layout = .shader_read_only_optimal };
        const picture = facet.AttachmentReference{ .attachment = 1, .layout = .color_attachment_optimal };
        const subpasses = [2]facet.SubpassDescription{
            .{ .color_attachment_count = 1, .color_attachments = @ptrCast(&drawn) },
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&read), .color_attachment_count = 1, .color_attachments = @ptrCast(&picture) },
        };
        // The read waits for the colour the first subpass wrote at the
        // same pixel, as Vulkan asks.
        const written = facet.SubpassDependency{
            .src_subpass = 0,
            .dst_subpass = 1,
            .src_stage_mask = facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT,
            .dst_stage_mask = facet.PIPELINE_STAGE_FRAGMENT_SHADER,
            .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_INPUT_ATTACHMENT_READ,
            .dependency_flags = facet.DEPENDENCY_BY_REGION,
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 2, .subpasses = &subpasses, .dependency_count = 1, .dependencies = @ptrCast(&written) }, &side.input_pass), error.Refused);
        const views = [2]*facet.ImageView{ side.input_view.?, side.picture_views[0].? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.input_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.input_frame), error.Refused);
        const binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .input_attachment, .stage_flags = facet.SHADER_STAGE_FRAGMENT };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&binding) }, &side.input_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.input_set_layout) }, &side.input_layout), error.Refused);
        var sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.input_set_layout) }, &sets), error.Refused);
        side.input_set = sets[0].?;
        const info = facet.DescriptorImageInfo{ .image_view = side.input_view.?, .image_layout = .shader_read_only_optimal };
        const write = facet.WriteDescriptorSet{ .dst_set = side.input_set.?, .dst_binding = 0, .descriptor_type = .input_attachment, .image_info = @ptrCast(&info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);

        // The same image read by the subpass that draws into it, in the
        // general layout a loop is in, and by the next one (since 1.85).
        const own = facet.AttachmentReference{ .attachment = 0, .layout = .general };
        const own_picture = facet.AttachmentReference{ .attachment = 1, .layout = .general };
        const own_subpasses = [2]facet.SubpassDescription{
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&own), .color_attachment_count = 1, .color_attachments = @ptrCast(&own) },
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&own), .color_attachment_count = 1, .color_attachments = @ptrCast(&own_picture) },
        };
        // The barrier inside the first is by region, as a subpass's
        // dependency on itself is to say.
        const own_written = [2]facet.SubpassDependency{
            .{ .src_subpass = 0, .dst_subpass = 0, .src_stage_mask = written.src_stage_mask, .dst_stage_mask = written.dst_stage_mask, .src_access_mask = written.src_access_mask, .dst_access_mask = written.dst_access_mask, .dependency_flags = facet.DEPENDENCY_BY_REGION },
            written,
        };
        const own_attachments = [2]facet.AttachmentDescription{
            .{ .format = formats[0], .load_op = .clear, .store_op = .dont_care, .final_layout = .general },
            attachments[1],
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &own_attachments, .subpass_count = 2, .subpasses = &own_subpasses, .dependency_count = 2, .dependencies = &own_written }, &side.own_pass), error.Refused);
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.own_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.own_frame), error.Refused);
        var own_sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.input_set_layout) }, &own_sets), error.Refused);
        side.own_set = own_sets[0].?;
        const own_info = facet.DescriptorImageInfo{ .image_view = side.input_view.?, .image_layout = .general };
        const own_write = facet.WriteDescriptorSet{ .dst_set = side.own_set.?, .dst_binding = 0, .descriptor_type = .input_attachment, .image_info = @ptrCast(&own_info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&own_write), 0, null);
    }

    /// The image of four samples a later subpass reads as an input
    /// attachment, and the one that draws into it (`four_input`; since
    /// 1.86): `four_input_pass` is `input_pass` of four samples, the
    /// first subpass drawing four and the second one, and `four_own_pass`
    /// is `own_pass` of four, its first subpass reading where it draws.
    fn upFourInput(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = formats[0], .extent = extent, .samples = 4, .usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT }, 0, &side.four_input);
        side.four_input_view = try side.view(side.four_input.?, formats[0], facet.IMAGE_ASPECT_COLOR, 1);
        const views = [2]*facet.ImageView{ side.four_input_view.?, side.picture_views[0].? };
        const picture = facet.AttachmentDescription{ .format = formats[0], .load_op = .clear, .store_op = .store, .final_layout = .general };
        const written = facet.SubpassDependency{
            .src_subpass = 0,
            .dst_subpass = 1,
            .src_stage_mask = facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT,
            .dst_stage_mask = facet.PIPELINE_STAGE_FRAGMENT_SHADER,
            .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_INPUT_ATTACHMENT_READ,
            .dependency_flags = facet.DEPENDENCY_BY_REGION,
        };
        {
            const attachments = [2]facet.AttachmentDescription{
                .{ .format = formats[0], .samples = 4, .load_op = .clear, .store_op = .dont_care, .final_layout = .shader_read_only_optimal },
                picture,
            };
            const drawn = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
            const read = facet.AttachmentReference{ .attachment = 0, .layout = .shader_read_only_optimal };
            const into = facet.AttachmentReference{ .attachment = 1, .layout = .color_attachment_optimal };
            const subpasses = [2]facet.SubpassDescription{
                .{ .color_attachment_count = 1, .color_attachments = @ptrCast(&drawn) },
                .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&read), .color_attachment_count = 1, .color_attachments = @ptrCast(&into) },
            };
            try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 2, .subpasses = &subpasses, .dependency_count = 1, .dependencies = @ptrCast(&written) }, &side.four_input_pass), error.Refused);
            try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.four_input_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.four_input_frame), error.Refused);
            side.four_input_set = try side.inputSet(side.four_input_view.?, .shader_read_only_optimal);
        }
        const own = facet.AttachmentReference{ .attachment = 0, .layout = .general };
        const own_picture = facet.AttachmentReference{ .attachment = 1, .layout = .general };
        const subpasses = [2]facet.SubpassDescription{
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&own), .color_attachment_count = 1, .color_attachments = @ptrCast(&own) },
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&own), .color_attachment_count = 1, .color_attachments = @ptrCast(&own_picture) },
        };
        const own_written = [2]facet.SubpassDependency{
            .{ .src_subpass = 0, .dst_subpass = 0, .src_stage_mask = written.src_stage_mask, .dst_stage_mask = written.dst_stage_mask, .src_access_mask = written.src_access_mask, .dst_access_mask = written.dst_access_mask, .dependency_flags = facet.DEPENDENCY_BY_REGION },
            written,
        };
        const attachments = [2]facet.AttachmentDescription{
            .{ .format = formats[0], .samples = 4, .load_op = .clear, .store_op = .dont_care, .final_layout = .general },
            picture,
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 2, .subpasses = &subpasses, .dependency_count = 2, .dependencies = &own_written }, &side.four_own_pass), error.Refused);
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.four_own_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.four_own_frame), error.Refused);
        side.four_own_set = try side.inputSet(side.four_input_view.?, .general);
    }

    /// A set of `input_set_layout` of `input_view` in `layout` (since
    /// 1.86).
    /// `marks` and all that reads it (since 1.88): the first subpass
    /// marks its stencil and draws no colour, and the second reads the
    /// stencil at each pixel's own place through a view of that aspect
    /// and draws into the first picture. The pass keeps neither plane:
    /// the V3D's first subpass is a frame of its own, which stores the
    /// word where its TMU fetches it all the same.
    fn upMarks(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = .d24_unorm_s8_uint, .extent = extent, .usage = facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT }, 0, &side.marks);
        side.marks_view = try side.view(side.marks.?, .d24_unorm_s8_uint, facet.IMAGE_ASPECT_DEPTH | facet.IMAGE_ASPECT_STENCIL, 1);
        side.marks_stencil = try side.view(side.marks.?, .d24_unorm_s8_uint, facet.IMAGE_ASPECT_STENCIL, 1);
        const attachments = [2]facet.AttachmentDescription{
            .{ .format = .d24_unorm_s8_uint, .load_op = .clear, .store_op = .dont_care, .stencil_load_op = .clear, .stencil_store_op = .dont_care, .final_layout = .shader_read_only_optimal },
            .{ .format = formats[0], .load_op = .clear, .store_op = .store, .final_layout = .general },
        };
        const marked = facet.AttachmentReference{ .attachment = 0, .layout = .depth_stencil_attachment_optimal };
        const read = facet.AttachmentReference{ .attachment = 0, .layout = .shader_read_only_optimal };
        const picture = facet.AttachmentReference{ .attachment = 1, .layout = .color_attachment_optimal };
        const subpasses = [2]facet.SubpassDescription{
            .{ .color_attachment_count = 1, .color_attachments = @ptrCast(&picture), .depth_stencil_attachment = &marked },
            .{ .input_attachment_count = 1, .input_attachments = @ptrCast(&read), .color_attachment_count = 1, .color_attachments = @ptrCast(&picture) },
        };
        // The read waits for the stencil the first subpass wrote at the
        // same pixel.
        const written = facet.SubpassDependency{
            .src_subpass = 0,
            .dst_subpass = 1,
            .src_stage_mask = facet.PIPELINE_STAGE_EARLY_FRAGMENT_TESTS | facet.PIPELINE_STAGE_LATE_FRAGMENT_TESTS,
            .dst_stage_mask = facet.PIPELINE_STAGE_FRAGMENT_SHADER,
            .src_access_mask = facet.ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_INPUT_ATTACHMENT_READ,
            .dependency_flags = facet.DEPENDENCY_BY_REGION,
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 2, .subpasses = &subpasses, .dependency_count = 1, .dependencies = @ptrCast(&written) }, &side.marks_pass), error.Refused);
        const views = [2]*facet.ImageView{ side.marks_view.?, side.picture_views[0].? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.marks_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.marks_frame), error.Refused);
        side.marks_set = try side.inputSet(side.marks_stencil.?, .shader_read_only_optimal);
    }

    fn inputSet(side: *Side, input_view: *facet.ImageView, layout: facet.ImageLayout) Failure!*facet.DescriptorSet {
        const fb = side.fb;
        const device = side.device.?;
        var sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.input_set_layout) }, &sets), error.Refused);
        const info = facet.DescriptorImageInfo{ .image_view = input_view, .image_layout = layout };
        const write = facet.WriteDescriptorSet{ .dst_set = sets[0].?, .dst_binding = 0, .descriptor_type = .input_attachment, .image_info = @ptrCast(&info) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
        return sets[0].?;
    }

    /// A set of `sampler_set_layout` that samples `view` through
    /// `sampler`, its nearest texel.
    fn samplerSet(side: *Side, sampled_view: *facet.ImageView) Failure!*facet.DescriptorSet {
        const fb = side.fb;
        var sets: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(side.device.?, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.sampler_set_layout) }, &sets), error.Refused);
        const info = facet.DescriptorImageInfo{ .sampler = side.sampler, .image_view = sampled_view, .image_layout = .shader_read_only_optimal };
        const write = facet.WriteDescriptorSet{ .dst_set = sets[0].?, .dst_binding = 0, .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&info) };
        fb.UpdateDescriptorSets(side.device.?, 1, @ptrCast(&write), 0, null);
        return sets[0].?;
    }

    /// The picture's size halved `level` times, as a level's is.
    fn levelSize(side: *const Side, level: u5) [2]u32 {
        return .{ @max(side.width >> level, 1), @max(side.height >> level, 1) };
    }

    /// The shadow map, its pass over the first picture and it, and a set
    /// for each of `shadow_ops`: a sampler that reads the nearest texel,
    /// held to the edges, and compares.
    fn upShadow(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = .d16_unorm, .extent = extent, .usage = facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_SAMPLED }, 0, &side.shadow);
        side.shadow_view = try side.view(side.shadow.?, .d16_unorm, facet.IMAGE_ASPECT_DEPTH, 1);
        const attachments = [2]facet.AttachmentDescription{
            .{ .format = formats[0], .load_op = .clear, .store_op = .store, .final_layout = .general },
            .{ .format = .d16_unorm, .load_op = .clear, .store_op = .store, .final_layout = .shader_read_only_optimal },
        };
        const color = facet.AttachmentReference{ .attachment = 0, .layout = .color_attachment_optimal };
        const depth = facet.AttachmentReference{ .attachment = 1, .layout = .depth_stencil_attachment_optimal };
        const subpass = facet.SubpassDescription{ .color_attachment_count = 1, .color_attachments = @ptrCast(&color), .depth_stencil_attachment = &depth };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&subpass) }, &side.shadow_pass), error.Refused);
        const views = [2]*facet.ImageView{ side.picture_views[0].?, side.shadow_view.? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.shadow_pass.?, .attachment_count = 2, .attachments = &views, .width = side.width, .height = side.height }, &side.shadow_frame), error.Refused);
        // The depth alone, as a shadow map's pass is (since 1.18).
        const alone = [1]facet.AttachmentDescription{attachments[1]};
        const alone_depth = facet.AttachmentReference{ .attachment = 0, .layout = .depth_stencil_attachment_optimal };
        const alone_subpass = facet.SubpassDescription{ .depth_stencil_attachment = &alone_depth };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 1, .attachments = &alone, .subpass_count = 1, .subpasses = @ptrCast(&alone_subpass) }, &side.shadow_alone), error.Refused);
        var again = alone;
        again[0].initial_layout = .shader_read_only_optimal;
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 1, .attachments = &again, .subpass_count = 1, .subpasses = @ptrCast(&alone_subpass) }, &side.shadow_again), error.Refused);
        const alone_views = [1]*facet.ImageView{side.shadow_view.?};
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.shadow_alone.?, .attachment_count = 1, .attachments = &alone_views, .width = side.width, .height = side.height }, &side.shadow_alone_frame), error.Refused);
        const layouts: [shadow_ops.len]?*facet.DescriptorSetLayout = @splat(side.sampler_set_layout);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = shadow_ops.len, .set_layouts = @ptrCast(&layouts) }, &side.shadow_sets), error.Refused);
        for (shadow_ops, &side.shadow_samplers, side.shadow_sets) |op, *made, set| {
            try expect(fb.CreateSampler(device, &.{
                .mag_filter = .nearest,
                .min_filter = .nearest,
                .address_mode_u = .clamp_to_edge,
                .address_mode_v = .clamp_to_edge,
                .compare_enable = true,
                .compare_op = op,
            }, made), error.Refused);
            const info = facet.DescriptorImageInfo{ .sampler = made.*, .image_view = side.shadow_view, .image_layout = .shader_read_only_optimal };
            const write = facet.WriteDescriptorSet{ .dst_set = set.?, .dst_binding = 0, .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&info) };
            fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
        }
    }

    /// `throughs`' samplers, each in a set of its own with its texture:
    /// after the layered ones, which some of them read.
    fn upThroughs(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const through_layouts: [throughs.len]?*facet.DescriptorSetLayout = @splat(side.sampler_set_layout);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = throughs.len, .set_layouts = @ptrCast(&through_layouts) }, &side.through_sets), error.Refused);
        for (throughs, &side.through, side.through_sets) |each, *made, set| {
            try expect(fb.CreateSampler(device, &each.info, made), error.Refused);
            const read = switch (each.view) {
                .texture => side.texture_views[0],
                .first_level => side.first_level,
                .array => side.layered_views[@intFromEnum(Layered.array)],
                .cube => side.layered_views[@intFromEnum(Layered.cube)],
                .cubes => side.layered_views[@intFromEnum(Layered.cubes)],
                .volume => side.layered_views[@intFromEnum(Layered.volume)],
            };
            const info = facet.DescriptorImageInfo{ .sampler = made.*, .image_view = read };
            const write = facet.WriteDescriptorSet{ .dst_set = set.?, .dst_binding = 0, .descriptor_type = .combined_image_sampler, .image_info = @ptrCast(&info) };
            fb.UpdateDescriptorSets(device, 1, @ptrCast(&write), 0, null);
        }
    }

    fn upPasses(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        const attachments = [3]facet.AttachmentDescription{
            .{ .format = formats[0], .load_op = .clear, .store_op = .store, .final_layout = .general },
            .{ .format = formats[1], .load_op = .clear, .store_op = .store, .final_layout = .general },
            .{ .format = .d16_unorm, .load_op = .clear, .final_layout = .depth_stencil_attachment_optimal },
        };
        const first = [1]facet.AttachmentReference{.{ .attachment = 0, .layout = .color_attachment_optimal }};
        const second = [1]facet.AttachmentReference{.{ .attachment = 1, .layout = .color_attachment_optimal }};
        const both = [2]facet.AttachmentReference{ .{ .attachment = 0, .layout = .color_attachment_optimal }, .{ .attachment = 1, .layout = .color_attachment_optimal } };
        const depth = facet.AttachmentReference{ .attachment = 2, .layout = .depth_stencil_attachment_optimal };
        const subpasses = [4]facet.SubpassDescription{
            .{ .color_attachment_count = 1, .color_attachments = &first, .depth_stencil_attachment = &depth },
            .{ .color_attachment_count = 1, .color_attachments = &first, .depth_stencil_attachment = &depth },
            .{ .color_attachment_count = 1, .color_attachments = &second },
            .{ .color_attachment_count = 2, .color_attachments = &both },
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 3, .attachments = &attachments, .subpass_count = 4, .subpasses = &subpasses }, &side.subpassed), error.Refused);
        const one = facet.SubpassDescription{ .color_attachment_count = 2, .color_attachments = &both, .depth_stencil_attachment = &depth };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 3, .attachments = &attachments, .subpass_count = 1, .subpasses = @ptrCast(&one) }, &side.two_colors), error.Refused);
        const views = [3]*facet.ImageView{ side.picture_views[0].?, side.picture_views[1].?, side.depth_view.? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.subpassed.?, .attachment_count = 3, .attachments = &views, .width = side.width, .height = side.height }, &side.subpassed_frame), error.Refused);
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.two_colors.?, .attachment_count = 3, .attachments = &views, .width = side.width, .height = side.height }, &side.two_colors_frame), error.Refused);

        // The depth drawn first in a subpass of its own, and then the
        // picture tested against it, the depth kept between the two: in a
        // subpass of no colour attachment, or of one ATTACHMENT_UNUSED.
        // The two passes are compatible, so the one framebuffer serves
        // both (since 1.18).
        const unused = [1]facet.AttachmentReference{.{ .attachment = facet.ATTACHMENT_UNUSED, .layout = .color_attachment_optimal }};
        const pre = [2]facet.AttachmentDescription{ attachments[0], attachments[2] };
        const pre_depth = facet.AttachmentReference{ .attachment = 1, .layout = .depth_stencil_attachment_optimal };
        const prepasses = [2]facet.SubpassDescription{
            .{ .depth_stencil_attachment = &pre_depth },
            .{ .color_attachment_count = 1, .color_attachments = &first, .depth_stencil_attachment = &pre_depth },
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &pre, .subpass_count = 2, .subpasses = &prepasses }, &side.prepassed), error.Refused);
        const unused_first = [2]facet.SubpassDescription{
            .{ .color_attachment_count = 1, .color_attachments = &unused, .depth_stencil_attachment = &pre_depth },
            prepasses[1],
        };
        try expect(fb.CreateRenderPass(device, &.{ .attachment_count = 2, .attachments = &pre, .subpass_count = 2, .subpasses = &unused_first }, &side.unused_first), error.Refused);
        const extent = facet.Extent3D{ .width = side.width, .height = side.height };
        try side.image(.{ .format = .d16_unorm, .extent = extent, .usage = facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT }, 0, &side.pre_depth);
        side.pre_depth_view = try side.view(side.pre_depth.?, .d16_unorm, facet.IMAGE_ASPECT_DEPTH, 1);
        const pre_views = [2]*facet.ImageView{ side.picture_views[0].?, side.pre_depth_view.? };
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.prepassed.?, .attachment_count = 2, .attachments = &pre_views, .width = side.width, .height = side.height }, &side.prepassed_frame), error.Refused);

        // No attachment at all: a framebuffer that is a size alone, and a
        // query that counts the samples drawn in it.
        const nothing = facet.SubpassDescription{};
        try expect(fb.CreateRenderPass(device, &.{ .subpass_count = 1, .subpasses = @ptrCast(&nothing) }, &side.empty), error.Refused);
        try expect(fb.CreateFramebuffer(device, &.{ .render_pass = side.empty.?, .attachment_count = 0, .width = side.width, .height = side.height }, &side.empty_frame), error.Refused);
        try expect(fb.CreateQueryPool(device, &.{ .query_type = .occlusion, .query_count = 1 }, &side.queries), error.Refused);
    }

    /// A pass of its own begun, the first picture and the second cleared in
    /// colours of their own.
    fn beginOwn(side: *Side, pass: *facet.RenderPass, frame: *facet.Framebuffer) void {
        const clears = [3]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0.06, 0.09, 0.2, 1 } } }, .{ .color = .{ .float32 = .{ 0.25, 0.1, 0.05, 1 } } }, .{ .depth_stencil = .{ .depth = 1 } } };
        side.fb.CmdBeginRenderPass(side.commands.?, &.{ .render_pass = pass, .framebuffer = frame, .render_area = .{ .extent = .{ .width = side.width, .height = side.height } }, .clear_value_count = 3, .clear_values = &clears }, .@"inline");
        side.state();
    }

    /// The textures of layers, each a descriptor set of its own, their texels
    /// copied in.
    fn upLayered(side: *Side) Failure!void {
        const fb = side.fb;
        const usage = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_TRANSFER_DST;
        const square = facet.Extent3D{ .width = layer_side, .height = layer_side };
        const kept = facet.Format.r8g8b8a8_unorm;
        try side.image(.{ .format = kept, .extent = square, .mip_levels = array_levels, .array_layers = array_layers, .usage = usage | facet.IMAGE_USAGE_TRANSFER_SRC }, 0, side.layeredImage(.array));
        try side.image(.{ .format = kept, .flags = facet.IMAGE_CREATE_CUBE_COMPATIBLE, .extent = square, .array_layers = 6, .usage = usage }, 0, side.layeredImage(.cube));
        try side.image(.{ .format = kept, .flags = facet.IMAGE_CREATE_CUBE_COMPATIBLE, .extent = square, .array_layers = 12, .usage = usage }, 0, side.layeredImage(.cubes));
        try side.image(.{ .format = kept, .image_type = .@"3d", .extent = .{ .width = volume_side, .height = volume_side, .depth = volume_depth }, .usage = usage }, 0, side.layeredImage(.volume));
        try side.image(.{ .format = kept, .extent = square, .array_layers = 2, .usage = usage }, 0, side.layeredImage(.copied));
        const small = facet.Extent3D{ .width = unpacked_side, .height = unpacked_side };
        for (compressed_and_float) |each| try side.image(.{ .format = each.format, .extent = small, .usage = usage }, 0, side.layeredImage(each.which));

        const array = side.layeredImage(.array).*.?;
        try side.layeredView(.array, .{ .image = array, .format = kept, .view_type = .@"2d_array" });
        try side.layeredView(.cube, .{ .image = side.layeredImage(.cube).*.?, .format = kept, .view_type = .cube });
        try side.layeredView(.cubes, .{ .image = side.layeredImage(.cubes).*.?, .format = kept, .view_type = .cube_array });
        try side.layeredView(.volume, .{ .image = side.layeredImage(.volume).*.?, .format = kept, .view_type = .@"3d" });
        try side.layeredView(.array_layer, .{ .image = array, .format = kept, .subresource_range = .{ .level_count = 1, .base_array_layer = 2, .layer_count = 1 } });
        try side.layeredView(.copied, .{ .image = side.layeredImage(.copied).*.?, .format = kept, .subresource_range = .{ .base_array_layer = 1, .layer_count = 1 } });
        for (compressed_and_float) |each| try side.layeredView(each.which, .{ .image = side.layeredImage(each.which).*.?, .format = each.format });

        const layouts: [layered_count]?*facet.DescriptorSetLayout = @splat(side.set_layout);
        try expect(fb.AllocateDescriptorSets(side.device.?, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = layered_count, .set_layouts = @ptrCast(&layouts) }, &side.layered_sets), error.Refused);
        for (side.layered_sets, side.layered_views) |set, texture_view| {
            const image_info = facet.DescriptorImageInfo{ .image_view = texture_view };
            const write = facet.WriteDescriptorSet{ .dst_set = set.?, .dst_binding = 0, .descriptor_type = .sampled_image, .image_info = @ptrCast(&image_info) };
            fb.UpdateDescriptorSets(side.device.?, 1, @ptrCast(&write), 0, null);
        }

        // A level at a time, all an array's layers in one region; all a
        // volume's slices in one; a cube's faces each in one.
        const staged = try side.buffer(1 << 20, facet.BUFFER_USAGE_TRANSFER_SRC, &side.layered_staging);
        const commands = side.commands.?;
        try expect(fb.BeginCommandBuffer(commands, &.{ .flags = facet.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT }), error.Refused);
        var used: usize = 0;
        for (0..array_levels) |l| {
            const level: u32 = @intCast(l);
            const across: u32 = layer_side >> @intCast(level);
            const region = facet.BufferImageCopy{ .buffer_offset = used, .image_subresource = .{ .mip_level = level, .layer_count = array_layers }, .image_extent = .{ .width = across, .height = across } };
            for (0..array_layers) |layer| for (0..across) |y| for (0..across) |x| {
                staged[used..][0..4].* = layerTexel(layer, level, x, y);
                used += 4;
            };
            fb.CmdCopyBufferToImage(commands, side.layered_staging.?, array, .transfer_dst_optimal, 1, @ptrCast(&region));
        }
        for (0..6) |face| {
            const region = facet.BufferImageCopy{ .buffer_offset = used, .image_subresource = .{ .base_array_layer = @intCast(face) }, .image_extent = square };
            for (0..layer_side) |y| for (0..layer_side) |x| {
                staged[used..][0..4].* = layerTexel(face, 0, x, y);
                used += 4;
            };
            fb.CmdCopyBufferToImage(commands, side.layered_staging.?, side.layeredImage(.cube).*.?, .transfer_dst_optimal, 1, @ptrCast(&region));
        }
        // The second cube's faces the first's backwards, so that a face
        // read from the wrong cube shows.
        for (0..12) |layer| {
            const region = facet.BufferImageCopy{ .buffer_offset = used, .image_subresource = .{ .base_array_layer = @intCast(layer) }, .image_extent = square };
            const face = if (layer < 6) layer else 11 - layer;
            for (0..layer_side) |y| for (0..layer_side) |x| {
                staged[used..][0..4].* = layerTexel(face, 0, x, y);
                used += 4;
            };
            fb.CmdCopyBufferToImage(commands, side.layered_staging.?, side.layeredImage(.cubes).*.?, .transfer_dst_optimal, 1, @ptrCast(&region));
        }
        const slices = facet.BufferImageCopy{ .buffer_offset = used, .image_extent = .{ .width = volume_side, .height = volume_side, .depth = volume_depth } };
        for (0..volume_depth) |slice| for (0..volume_side) |y| for (0..volume_side) |x| {
            staged[used..][0..4].* = layerTexel(slice, 0, x, y);
            used += 4;
        };
        fb.CmdCopyBufferToImage(commands, side.layered_staging.?, side.layeredImage(.volume).*.?, .transfer_dst_optimal, 1, @ptrCast(&slices));
        for (compressed_and_float) |each| {
            const region = facet.BufferImageCopy{ .buffer_offset = used, .image_extent = small };
            switch (each.format) {
                .bc1_rgb_unorm_block, .bc1_rgba_unorm_block, .bc2_unorm_block, .bc3_unorm_block => used += stageBlocks(each.format, staged[used..(1 << 20)]),
                else => for (0..unpacked_side) |y| for (0..unpacked_side) |x| {
                    used += stageFloat(each.format, x, y, staged[used..(1 << 20)]);
                },
            }
            fb.CmdCopyBufferToImage(commands, side.layered_staging.?, side.layeredImage(each.which).*.?, .transfer_dst_optimal, 1, @ptrCast(&region));
        }
        try side.submit();
    }

    fn layeredImage(side: *Side, which: Layered) *?*facet.Image {
        return &side.layered_images[@intFromEnum(which)];
    }

    fn layeredView(side: *Side, which: Layered, info: facet.ImageViewCreateInfo) Failure!void {
        try expect(side.fb.CreateImageView(side.device.?, &info, &side.layered_views[@intFromEnum(which)]), error.Refused);
    }

    fn layeredTexture(side: *Side, which: Layered) void {
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.layout.?, 0, 1, @ptrCast(&side.layered_sets[@intFromEnum(which)]), 0, null);
    }

    /// Each texture's levels, a level's checks of a colour of its own, so
    /// that a level read for another shows.
    fn stageTextures(side: *Side) Failure!void {
        const fb = side.fb;
        var total: u64 = 0;
        for (formats) |format| {
            const texel_bytes: u64 = if (format == .r5g6b5_unorm_pack16) 2 else 4;
            for (0..texture_levels) |level| total += @as(u64, texture_side >> @intCast(level)) * (texture_side >> @intCast(level)) * texel_bytes;
        }
        const staged = try side.buffer(total, facet.BUFFER_USAGE_TRANSFER_SRC, &side.staging);
        try expect(fb.BeginCommandBuffer(side.commands.?, &.{ .flags = facet.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT }), error.Refused);
        var used: usize = 0;
        for (formats, side.textures) |format, target_image| {
            var regions: [texture_levels]facet.BufferImageCopy = undefined;
            for (&regions, 0..) |*region, l| {
                const level: u32 = @intCast(l);
                const across: u32 = texture_side >> @intCast(level);
                region.* = .{ .buffer_offset = used, .image_subresource = .{ .mip_level = level }, .image_extent = .{ .width = across, .height = across } };
                for (0..across) |y| for (0..across) |x| {
                    const texel = texelAt(level, @intCast(x), @intCast(y));
                    switch (format) {
                        .b8g8r8a8_unorm => std.mem.writeInt(u32, staged[used..][0..4], texel, .little),
                        .r8g8b8a8_unorm => std.mem.writeInt(u32, staged[used..][0..4], texel & 0xFF00_FF00 | (texel >> 16 & 0xFF) | (texel & 0xFF) << 16, .little),
                        else => {
                            const packed565: u16 = @intCast((texel >> 8 & 0xF800) | (texel >> 5 & 0x07E0) | (texel >> 3 & 0x1F));
                            std.mem.writeInt(u16, staged[used..][0..2], packed565, .little);
                        },
                    }
                    used += if (format == .r5g6b5_unorm_pack16) 2 else 4;
                };
            }
            fb.CmdCopyBufferToImage(side.commands.?, side.staging.?, target_image.?, .transfer_dst_optimal, texture_levels, &regions);
        }
        try side.submit();
    }

    fn texelAt(level: u32, x: u32, y: u32) u32 {
        const check = ((x >> 2) ^ (y >> 2)) & 1;
        const tint = 0x20 + level * 0x20;
        const r = if (check != 0) 0xF0 else tint;
        const g = if (check != 0) tint else 0x40 + x;
        const b = 0x20 + y;
        return 0xFF00_0000 | r << 16 | (g & 0xFF) << 8 | (b & 0xFF);
    }

    fn buffer(side: *Side, bytes: u64, usage: u32, into: *?*facet.Buffer) Failure![*]u8 {
        const fb = side.fb;
        try expect(fb.CreateBuffer(side.device.?, &.{ .size = bytes, .usage = usage }, into), error.Refused);
        var needs: facet.MemoryRequirements = undefined;
        fb.GetBufferMemoryRequirements(side.device.?, into.*.?, &needs);
        const block = try side.allocate(needs, facet.MEMORY_PROPERTY_HOST_VISIBLE);
        try expect(fb.BindBufferMemory(side.device.?, into.*.?, block, 0), error.Refused);
        var data: ?*anyopaque = null;
        try expect(fb.MapMemory(side.device.?, block, 0, facet.WHOLE_SIZE, 0, &data), error.Refused);
        return @ptrCast(data.?);
    }

    fn image(side: *Side, info: facet.ImageCreateInfo, wanted: u32, into: *?*facet.Image) Failure!void {
        _ = try side.imageGiving(info, wanted, into);
    }

    fn imageGiving(side: *Side, info: facet.ImageCreateInfo, wanted: u32, into: *?*facet.Image) Failure!*facet.DeviceMemory {
        const fb = side.fb;
        try expect(fb.CreateImage(side.device.?, &info, into), error.Refused);
        var needs: facet.MemoryRequirements = undefined;
        fb.GetImageMemoryRequirements(side.device.?, into.*.?, &needs);
        const block = try side.allocate(needs, wanted);
        try expect(fb.BindImageMemory(side.device.?, into.*.?, block, 0), error.Refused);
        return block;
    }

    fn view(side: *Side, of: *facet.Image, format: facet.Format, aspect: u32, levels: u32) Failure!*facet.ImageView {
        var made: ?*facet.ImageView = null;
        try expect(side.fb.CreateImageView(side.device.?, &.{ .image = of, .format = format, .subresource_range = .{ .aspect_mask = aspect, .level_count = levels } }, &made), error.Refused);
        return made.?;
    }

    fn allocate(side: *Side, needs: facet.MemoryRequirements, wanted: u32) Failure!*facet.DeviceMemory {
        if (side.block_count == side.blocks.len) return error.Blocks;
        for (side.memory.memory_types[0..side.memory.memory_type_count], 0..) |kind, k| {
            if (needs.memory_type_bits & @as(u32, 1) << @intCast(k) != 0 and kind.property_flags & wanted == wanted) {
                const slot = &side.blocks[side.block_count];
                try expect(side.fb.AllocateMemory(side.device.?, &.{ .allocation_size = needs.size, .memory_type_index = @intCast(k) }, slot), error.NoMemory);
                side.block_count += 1;
                return slot.*.?;
            }
        }
        return error.NoMemory;
    }

    /// The uniform buffers `Shipped.Uniformed` reads: binding 0's block at
    /// 0, its tint at 16; binding 1's, a dynamic one, at 256, with a
    /// second at 512 that a dynamic offset of 256 reaches. `blocks_set`
    /// is the same with binding 0 the 128 bytes at 768, which the uniform
    /// arrays and matrices read (since 1.29). `storage_set` has the 128
    /// bytes at 896 as a storage buffer (since 1.32).
    fn upUniforms(side: *Side) Failure!void {
        const fb = side.fb;
        const device = side.device.?;
        // Filled where "shipped placed unseen" zeroes its vec4s, so a
        // transfer's destination too (since 1.93).
        const bytes = try side.buffer(1024, facet.BUFFER_USAGE_UNIFORM_BUFFER | facet.BUFFER_USAGE_STORAGE_BUFFER | facet.BUFFER_USAGE_TRANSFER_DST, &side.uniforms);
        @memset(bytes[0..1024], 0);
        const floats: [*]align(1) f32 = @ptrCast(bytes);
        @memcpy(floats[4..8], &[4]f32{ 0.5, 1, 0.75, 1 });
        @memcpy(floats[64..68], &[4]f32{ 0, 0.25, 0.5, 0 });
        floats[69] = 0.5;
        @memcpy(floats[128..132], &[4]f32{ 0.5, 0, 0, 0 });
        floats[133] = 0.25;
        // The uniform arrays' and matrices' block, at 768: values that
        // keep every channel of the three between 0.03 and 0.97 over the
        // triangle's colours, so that none is clamped where it could
        // differ (since 1.29).
        @memcpy(floats[192..224], &[32]f32{
            -0.125, -0.0625, 0.75,    0.625,
            -0.125, -0.25,   -0.25,   -0.375,
            0,      0.1875,  0.625,   -0.125,
            0.25,   0.3125,  0.0625,  0.625,
            0.4375, 0.375,   0.4375,  0.5625,
            -0.25,  0.125,   0.25,    -0.1875,
            0.125,  -0.125,  -0.3125, 0,
            0.6875, 0.25,    -0.3125, -0.625,
        });
        // The storage buffer's, at 896: its tint, its scale, and the
        // third of its values at 64, which keep every channel between 0
        // and 0.875 (since 1.32).
        @memcpy(floats[224..229], &[5]f32{ 1, 0.75, 0.5, 1, 0.75 });
        @memcpy(floats[240..244], &[4]f32{ 0.125, 0.0625, 0.25, 0 });
        // And the rest of its 128 bytes, which the block reads at offsets
        // computed read (since 1.34): the scale's other two and the
        // padding after them, the first triple's a and b, and the second
        // triple, at 80. Each differs from its neighbours, so that a read
        // at the wrong offset reads another colour.
        @memcpy(floats[229..240], &[11]f32{ 0.5, 0.375, 0.875, 0.625, 0.375, 0.75, 0.125, 0.375, 0.125, 0.625, 0.75 });
        @memcpy(floats[244..256], &[12]f32{ 0.5, 0.75, 0.375, 0.625, 0.25, 0.5, 0.125, 0.25, 0.125, 0.0625, 0.25, 0.25 });
        const bindings = [2]facet.DescriptorSetLayoutBinding{
            .{ .binding = 0, .descriptor_type = .uniform_buffer, .stage_flags = facet.SHADER_STAGE_FRAGMENT },
            .{ .binding = 1, .descriptor_type = .uniform_buffer_dynamic, .stage_flags = facet.SHADER_STAGE_FRAGMENT },
        };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 2, .bindings = &bindings }, &side.uniform_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.uniform_set_layout) }, &side.uniform_layout), error.Refused);
        var made: [1]?*facet.DescriptorSet = undefined;
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.uniform_set_layout) }, &made), error.Refused);
        side.uniform_set = made[0];
        const infos = [2]facet.DescriptorBufferInfo{
            .{ .buffer = side.uniforms, .offset = 0, .range = 32 },
            .{ .buffer = side.uniforms, .offset = 256, .range = 32 },
        };
        const writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.uniform_set.?, .dst_binding = 0, .descriptor_type = .uniform_buffer, .buffer_info = @ptrCast(&infos[0]) },
            .{ .dst_set = side.uniform_set.?, .dst_binding = 1, .descriptor_type = .uniform_buffer_dynamic, .buffer_info = @ptrCast(&infos[1]) },
        };
        fb.UpdateDescriptorSets(device, 2, &writes, 0, null);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.uniform_set_layout) }, &made), error.Refused);
        side.blocks_set = made[0];
        const blocks = facet.DescriptorBufferInfo{ .buffer = side.uniforms, .offset = 768, .range = 128 };
        const block_writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.blocks_set.?, .dst_binding = 0, .descriptor_type = .uniform_buffer, .buffer_info = @ptrCast(&blocks) },
            .{ .dst_set = side.blocks_set.?, .dst_binding = 1, .descriptor_type = .uniform_buffer_dynamic, .buffer_info = @ptrCast(&infos[1]) },
        };
        fb.UpdateDescriptorSets(device, 2, &block_writes, 0, null);
        const storage_binding = facet.DescriptorSetLayoutBinding{ .binding = 0, .descriptor_type = .storage_buffer, .stage_flags = facet.SHADER_STAGE_FRAGMENT };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 1, .bindings = @ptrCast(&storage_binding) }, &side.storage_set_layout), error.Refused);
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.storage_set_layout) }, &side.storage_layout), error.Refused);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.storage_set_layout) }, &made), error.Refused);
        side.storage_set = made[0];
        const stored = facet.DescriptorBufferInfo{ .buffer = side.uniforms, .offset = 896, .range = 128 };
        const storage_write = facet.WriteDescriptorSet{ .dst_set = side.storage_set.?, .dst_binding = 0, .descriptor_type = .storage_buffer, .buffer_info = @ptrCast(&stored) };
        fb.UpdateDescriptorSets(device, 1, @ptrCast(&storage_write), 0, null);
        const indexed_bindings = [2]facet.DescriptorSetLayoutBinding{
            .{ .binding = 0, .descriptor_type = .uniform_buffer, .stage_flags = facet.SHADER_STAGE_FRAGMENT },
            .{ .binding = 1, .descriptor_type = .storage_buffer, .stage_flags = facet.SHADER_STAGE_FRAGMENT },
        };
        try expect(fb.CreateDescriptorSetLayout(device, &.{ .binding_count = 2, .bindings = &indexed_bindings }, &side.indexed_set_layout), error.Refused);
        const indexed_push = facet.PushConstantRange{ .stage_flags = facet.SHADER_STAGE_FRAGMENT, .size = 8 };
        try expect(fb.CreatePipelineLayout(device, &.{ .set_layout_count = 1, .set_layouts = @ptrCast(&side.indexed_set_layout), .push_constant_range_count = 1, .push_constant_ranges = @ptrCast(&indexed_push) }, &side.indexed_layout), error.Refused);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.indexed_set_layout) }, &made), error.Refused);
        side.indexed_set = made[0];
        const indexed_writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.indexed_set.?, .dst_binding = 0, .descriptor_type = .uniform_buffer, .buffer_info = @ptrCast(&blocks) },
            .{ .dst_set = side.indexed_set.?, .dst_binding = 1, .descriptor_type = .storage_buffer, .buffer_info = @ptrCast(&stored) },
        };
        fb.UpdateDescriptorSets(device, 2, &indexed_writes, 0, null);
        side.written_bytes = try side.buffer(128, facet.BUFFER_USAGE_STORAGE_BUFFER, &side.written);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.indexed_set_layout) }, &made), error.Refused);
        side.written_set = made[0];
        const written = facet.DescriptorBufferInfo{ .buffer = side.written };
        const written_writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.written_set.?, .dst_binding = 0, .descriptor_type = .uniform_buffer, .buffer_info = @ptrCast(&blocks) },
            .{ .dst_set = side.written_set.?, .dst_binding = 1, .descriptor_type = .storage_buffer, .buffer_info = @ptrCast(&written) },
        };
        fb.UpdateDescriptorSets(device, 2, &written_writes, 0, null);
        side.counters_bytes = try side.buffer(64, facet.BUFFER_USAGE_STORAGE_BUFFER, &side.counters);
        try expect(fb.AllocateDescriptorSets(device, &.{ .descriptor_pool = side.descriptor_pool.?, .descriptor_set_count = 1, .set_layouts = @ptrCast(&side.indexed_set_layout) }, &made), error.Refused);
        side.counters_set = made[0];
        const counted = facet.DescriptorBufferInfo{ .buffer = side.counters };
        const counters_writes = [2]facet.WriteDescriptorSet{
            .{ .dst_set = side.counters_set.?, .dst_binding = 0, .descriptor_type = .uniform_buffer, .buffer_info = @ptrCast(&blocks) },
            .{ .dst_set = side.counters_set.?, .dst_binding = 1, .descriptor_type = .storage_buffer, .buffer_info = @ptrCast(&counted) },
        };
        fb.UpdateDescriptorSets(device, 2, &counters_writes, 0, null);
    }

    fn down(side: *Side) void {
        const fb = side.fb;
        const device = side.device orelse return;
        _ = fb.DeviceWaitIdle(device);
        fb.DestroyPipelineLayout(device, side.indexed_layout);
        fb.DestroyDescriptorSetLayout(device, side.indexed_set_layout);
        fb.DestroyPipelineLayout(device, side.storage_layout);
        fb.DestroyDescriptorSetLayout(device, side.storage_set_layout);
        fb.DestroyPipelineLayout(device, side.uniform_layout);
        fb.DestroyDescriptorSetLayout(device, side.uniform_set_layout);
        fb.DestroyBuffer(device, side.uniforms);
        fb.DestroyBuffer(device, side.written);
        fb.DestroyBuffer(device, side.counters);
        for (side.compute_pipelines) |each| fb.DestroyPipeline(device, each);
        fb.DestroyPipelineLayout(device, side.compute_layout);
        fb.DestroyDescriptorSetLayout(device, side.compute_set_layout);
        fb.DestroyBuffer(device, side.computed);
        fb.DestroyBuffer(device, side.numbers);
        fb.DestroyFence(device, side.fence);
        fb.DestroyFramebuffer(device, side.marks_frame);
        fb.DestroyRenderPass(device, side.marks_pass);
        fb.DestroyImageView(device, side.marks_stencil);
        fb.DestroyImageView(device, side.marks_view);
        fb.DestroyImage(device, side.marks);
        fb.DestroyFramebuffer(device, side.four_own_frame);
        fb.DestroyRenderPass(device, side.four_own_pass);
        fb.DestroyFramebuffer(device, side.four_input_frame);
        fb.DestroyRenderPass(device, side.four_input_pass);
        fb.DestroyImageView(device, side.four_input_view);
        fb.DestroyImage(device, side.four_input);
        fb.DestroyFramebuffer(device, side.own_frame);
        fb.DestroyRenderPass(device, side.own_pass);
        fb.DestroyFramebuffer(device, side.input_frame);
        fb.DestroyRenderPass(device, side.input_pass);
        fb.DestroyPipelineLayout(device, side.input_layout);
        fb.DestroyDescriptorSetLayout(device, side.input_set_layout);
        fb.DestroyImageView(device, side.input_view);
        fb.DestroyImage(device, side.input);
        fb.DestroyPipelineLayout(device, side.placed_layout);
        fb.DestroyDescriptorSetLayout(device, side.placed_set_layout);
        fb.DestroyPipelineLayout(device, side.vertex_sampler_layout);
        fb.DestroyDescriptorSetLayout(device, side.vertex_sampler_set_layout);
        fb.DestroyPipelineLayout(device, side.vertex_image_layout);
        fb.DestroyDescriptorSetLayout(device, side.vertex_image_set_layout);
        fb.DestroyFramebuffer(device, side.whole_own_frame);
        fb.DestroyRenderPass(device, side.whole_own_pass);
        fb.DestroyImageView(device, side.whole_own_view);
        fb.DestroyImage(device, side.whole_own);
        fb.DestroyBuffer(device, side.whole_staging);
        fb.DestroyPipelineLayout(device, side.whole_layout);
        fb.DestroyDescriptorSetLayout(device, side.whole_set_layout);
        for (side.whole_views, side.wholes) |whole_view, whole_image| {
            fb.DestroyImageView(device, whole_view);
            fb.DestroyImage(device, whole_image);
        }
        fb.DestroyPipeline(device, side.extended_pipeline);
        fb.DestroyPipelineLayout(device, side.extended_layout);
        fb.DestroyDescriptorSetLayout(device, side.extended_set_layout);
        fb.DestroyPipelineLayout(device, side.extended_sampled_layout);
        fb.DestroyDescriptorSetLayout(device, side.extended_sampled_set_layout);
        fb.DestroyBuffer(device, side.extended_staging);
        for (side.extended_views, side.extended) |extended_view, extended_image| {
            fb.DestroyImageView(device, extended_view);
            fb.DestroyImage(device, extended_image);
        }
        fb.DestroyPipeline(device, side.whole_stored_pipeline);
        fb.DestroyPipelineLayout(device, side.whole_stored_layout);
        fb.DestroyDescriptorSetLayout(device, side.whole_stored_set_layout);
        for (side.whole_stored_views, side.whole_stored) |stored_view, stored_image| {
            fb.DestroyImageView(device, stored_view);
            fb.DestroyImage(device, stored_image);
        }
        for (side.float_pipelines) |pipeline| fb.DestroyPipeline(device, pipeline);
        fb.DestroyPipelineLayout(device, side.float_layout);
        for (side.float_stored_views, side.float_stored) |float_view, float_image| {
            fb.DestroyImageView(device, float_view);
            fb.DestroyImage(device, float_image);
        }
        fb.DestroyPipeline(device, side.rgba_stored_pipeline);
        fb.DestroyImageView(device, side.rgba_stored_view);
        fb.DestroyImage(device, side.rgba_stored);
        fb.DestroyPipeline(device, side.stored_pipeline);
        fb.DestroyPipelineLayout(device, side.stored_layout);
        fb.DestroyDescriptorSetLayout(device, side.stored_set_layout);
        fb.DestroyImageView(device, side.stored_view);
        fb.DestroyImage(device, side.stored);
        fb.DestroyFramebuffer(device, side.drawn_resolving_frame);
        fb.DestroyRenderPass(device, side.drawn_resolving);
        fb.DestroyFramebuffer(device, side.four_drawn_frame);
        fb.DestroyRenderPass(device, side.four_drawn_pass);
        fb.DestroyImageView(device, side.four_drawn_view);
        fb.DestroyImage(device, side.four_drawn);
        for (&side.drawn, &side.drawn_passes, &side.drawn_views, &side.drawn_frames) |drawn_image, pass, views, frames| {
            for (frames) |frame| fb.DestroyFramebuffer(device, frame);
            for (views) |each| fb.DestroyImageView(device, each);
            fb.DestroyRenderPass(device, pass);
            fb.DestroyImage(device, drawn_image);
        }
        fb.DestroyFramebuffer(device, side.resolving_frame);
        fb.DestroyFramebuffer(device, side.four_alone_frame);
        fb.DestroyRenderPass(device, side.resolving);
        fb.DestroyRenderPass(device, side.four_alone);
        fb.DestroyImageView(device, side.four_view);
        fb.DestroyImageView(device, side.four_sampled_view);
        fb.DestroyImage(device, side.four_sampled);
        fb.DestroyImageView(device, side.four_depth_view);
        fb.DestroyImage(device, side.four);
        fb.DestroyImage(device, side.four_depth);
        fb.DestroyQueryPool(device, side.queries);
        fb.DestroyFramebuffer(device, side.empty_frame);
        fb.DestroyRenderPass(device, side.empty);
        fb.DestroyFramebuffer(device, side.prepassed_frame);
        fb.DestroyRenderPass(device, side.prepassed);
        fb.DestroyRenderPass(device, side.unused_first);
        fb.DestroyImageView(device, side.pre_depth_view);
        fb.DestroyImage(device, side.pre_depth);
        fb.DestroyFramebuffer(device, side.subpassed_frame);
        fb.DestroyFramebuffer(device, side.two_colors_frame);
        fb.DestroyRenderPass(device, side.subpassed);
        fb.DestroyRenderPass(device, side.two_colors);
        fb.DestroyCommandPool(device, side.command_pool);
        fb.DestroyPipelineLayout(device, side.layout);
        fb.DestroyPipelineLayout(device, side.sampler_layout);
        fb.DestroyPipelineLayout(device, side.two_layout);
        fb.DestroyPipelineLayout(device, side.push_layout);
        fb.DestroyShaderModule(device, side.module);
        fb.DestroyDescriptorPool(device, side.descriptor_pool);
        fb.DestroyDescriptorSetLayout(device, side.set_layout);
        fb.DestroyDescriptorSetLayout(device, side.sampler_set_layout);
        fb.DestroySampler(device, side.sampler);
        fb.DestroySampler(device, side.second_sampler);
        for (side.through) |each| fb.DestroySampler(device, each);
        fb.DestroyImageView(device, side.first_level);
        for (side.shadow_samplers) |each| fb.DestroySampler(device, each);
        fb.DestroyFramebuffer(device, side.shadow_alone_frame);
        fb.DestroyRenderPass(device, side.shadow_alone);
        fb.DestroyRenderPass(device, side.shadow_again);
        fb.DestroyFramebuffer(device, side.shadow_frame);
        fb.DestroyRenderPass(device, side.shadow_pass);
        fb.DestroyImageView(device, side.shadow_view);
        fb.DestroyImage(device, side.shadow);
        for (&side.framebuffers) |*pair| for (pair) |each| fb.DestroyFramebuffer(device, each);
        for (side.stencil_framebuffers) |each| fb.DestroyFramebuffer(device, each);
        for (side.stencil_passes) |each| fb.DestroyRenderPass(device, each);
        for (side.stencil_views) |each| fb.DestroyImageView(device, each);
        for (side.stencil_images) |each| fb.DestroyImage(device, each);
        for (side.picture_views) |each| fb.DestroyImageView(device, each);
        for (side.pictures) |each| fb.DestroyImage(device, each);
        for (side.texture_views) |each| fb.DestroyImageView(device, each);
        for (side.textures) |each| fb.DestroyImage(device, each);
        for (side.layered_views) |each| fb.DestroyImageView(device, each);
        for (side.layered_images) |each| fb.DestroyImage(device, each);
        fb.DestroyBuffer(device, side.layered_staging);
        fb.DestroyImageView(device, side.depth_view);
        fb.DestroyImage(device, side.depth);
        for (&side.passes) |*by_depth| for (by_depth) |*by_load| for (by_load) |each| fb.DestroyRenderPass(device, each);
        fb.DestroyBuffer(device, side.vertices);
        fb.DestroyBuffer(device, side.places);
        fb.DestroyBuffer(device, side.indices);
        fb.DestroyBuffer(device, side.staging);
        for (side.blocks[0..side.block_count]) |block| fb.FreeMemory(device, block);
        fb.DestroyDevice(device);
        side.device = null;
    }

    fn submit(side: *Side) Failure!void {
        const fb = side.fb;
        try expect(fb.EndCommandBuffer(side.commands.?), error.Refused);
        const info = facet.SubmitInfo{ .command_buffer_count = 1, .command_buffers = @ptrCast(&side.commands) };
        try expect(fb.QueueSubmit(side.queue, 1, @ptrCast(&info), side.fence), error.Refused);
        try expect(fb.WaitForFences(side.device.?, 1, @ptrCast(&side.fence), true, facet.WAIT_FOREVER_NS), error.Refused);
        try expect(fb.ResetFences(side.device.?, 1, @ptrCast(&side.fence)), error.Refused);
    }

    /// A pass begun over the picture, the whole viewport and scissor set and
    /// the vertex buffers bound.
    fn begin(side: *Side, pass: Pass) void {
        const fb = side.fb;
        const commands = side.commands.?;
        const t = @intFromEnum(pass.target);
        const d = @intFromBool(pass.depth);
        const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = pass.clear } }, .{ .depth_stencil = .{ .depth = 1, .stencil = pass.clear_stencil } } };
        const area = side.areaOf(pass.area);
        const s = @intFromEnum(pass.stencil) -| 1;
        const stenciled = pass.stencil != .none;
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = if (stenciled) side.stencil_passes[s].? else side.passes[t][d][@intFromBool(pass.load)].?, .framebuffer = if (stenciled) side.stencil_framebuffers[s].? else side.framebuffers[t][d].?, .render_area = area, .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
    }

    /// Parts of 1 of the picture as a render area; all of it if null.
    fn areaOf(side: *const Side, part: ?[4]f32) facet.Rect2D {
        const given = part orelse return .{ .extent = .{ .width = side.width, .height = side.height } };
        return .{
            .offset = .{ .x = side.partOf(side.width, given[0]), .y = side.partOf(side.height, given[1]) },
            .extent = .{
                .width = @intCast(side.partOf(side.width, given[2]) - side.partOf(side.width, given[0])),
                .height = @intCast(side.partOf(side.height, given[3]) - side.partOf(side.height, given[1])),
            },
        };
    }

    /// A pass of four samples begun over `area`: `resolving`, or
    /// `four_alone`, each clearing the colour to a red of its own and the
    /// depth to 1 (since 1.16).
    fn beginFour(side: *Side, resolves: bool, area: ?[4]f32) void {
        const color = facet.ClearValue{ .color = .{ .float32 = .{ 0.3, 0.12, 0.05, 1 } } };
        const depth = facet.ClearValue{ .depth_stencil = .{ .depth = 1 } };
        const clears = if (resolves) [3]facet.ClearValue{ color, color, depth } else [3]facet.ClearValue{ color, depth, depth };
        side.fb.CmdBeginRenderPass(side.commands.?, &.{
            .render_pass = if (resolves) side.resolving.? else side.four_alone.?,
            .framebuffer = if (resolves) side.resolving_frame.? else side.four_alone_frame.?,
            .render_area = side.areaOf(area),
            .clear_value_count = if (resolves) 3 else 2,
            .clear_values = &clears,
        }, .@"inline");
        side.state();
    }

    /// The whole viewport and scissor set and the vertex buffers bound.
    fn state(side: *Side) void {
        const fb = side.fb;
        const commands = side.commands.?;
        side.setViewport(0, 0, @floatFromInt(side.width), @floatFromInt(side.height), 0, 1);
        const whole = facet.Rect2D{ .extent = .{ .width = side.width, .height = side.height } };
        fb.CmdSetScissor(commands, 0, 1, @ptrCast(&whole));
        const buffers = [2]*facet.Buffer{ side.vertices.?, side.places.? };
        const offsets = [2]u64{ 0, 0 };
        fb.CmdBindVertexBuffers(commands, 0, 2, &buffers, &offsets);
    }

    /// The computed buffer in place of the vertices.
    fn drawComputed(side: *Side) void {
        const buffers = [2]*facet.Buffer{ side.computed.?, side.places.? };
        const offsets = [2]u64{ 0, 0 };
        side.fb.CmdBindVertexBuffers(side.commands.?, 0, 2, &buffers, &offsets);
    }

    /// A compute pipeline bound, with the set they write through.
    fn compute(side: *Side, which: usize, push: [2]f32) void {
        const fb = side.fb;
        const commands = side.commands.?;
        fb.CmdBindPipeline(commands, .compute, side.compute_pipelines[which].?);
        fb.CmdBindDescriptorSets(commands, .compute, side.compute_layout.?, 0, 1, @ptrCast(&side.compute_set), 0, null);
        fb.CmdPushConstants(commands, side.compute_layout.?, facet.SHADER_STAGE_COMPUTE, 0, 8, &push);
    }

    fn partOf(_: *const Side, whole: u32, part: f32) i32 {
        return @intFromFloat(@as(f32, @floatFromInt(whole)) * part);
    }

    fn setViewport(side: *Side, x: f32, y: f32, width: f32, height: f32, min_depth: f32, max_depth: f32) void {
        const viewport = facet.Viewport{ .x = x, .y = y, .width = width, .height = height, .min_depth = min_depth, .max_depth = max_depth };
        side.fb.CmdSetViewport(side.commands.?, 0, 1, @ptrCast(&viewport));
    }

    fn end(side: *Side) void {
        side.fb.CmdEndRenderPass(side.commands.?);
    }

    /// A pipeline as `options` say, made for this case and bound.
    fn use(side: *Side, options: Options) Failure!void {
        const slot = &side.made[side.made_count];
        var made: ?*facet.Pipeline = null;
        const result = side.make(options, &made);
        if (result != .success) {
            side.refused = options.fragment;
            side.refused_with = result;
        }
        try expect(result, error.Refused);
        slot.* = made;
        side.made_count += 1;
        side.fb.CmdBindPipeline(side.commands.?, .graphics, made.?);
    }

    /// What CreateGraphicsPipelines answers for the pipeline `options`
    /// describe, made into `into` where it is (since 1.38).
    fn make(side: *Side, options: Options, into: *?*facet.Pipeline) facet.Result {
        const fb = side.fb;
        const stages = [4]facet.PipelineShaderStageCreateInfo{
            .{ .stage = facet.SHADER_STAGE_VERTEX, .module = side.module.?, .name = options.vertex },
            .{ .stage = facet.SHADER_STAGE_FRAGMENT, .module = side.module.?, .name = options.fragment },
            .{ .stage = facet.SHADER_STAGE_TESSELLATION_CONTROL, .module = side.module.?, .name = options.control },
            .{ .stage = facet.SHADER_STAGE_TESSELLATION_EVALUATION, .module = side.module.?, .name = options.evaluation },
        };
        const tessellation = facet.PipelineTessellationStateCreateInfo{ .patch_control_points = options.patch_points };
        const bindings = [2]facet.VertexInputBindingDescription{
            .{ .binding = 0, .stride = @sizeOf(Vertex) },
            .{ .binding = 1, .stride = @sizeOf([2]f32), .input_rate = .instance },
        };
        const attributes = [4]facet.VertexInputAttributeDescription{
            .{ .location = 0, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(Vertex, "p") },
            .{ .location = 1, .binding = 0, .format = .r32g32b32a32_sfloat, .offset = @offsetOf(Vertex, "c") },
            .{ .location = 2, .binding = 0, .format = .r32g32_sfloat, .offset = @offsetOf(Vertex, "uv") },
            .{ .location = 3, .binding = 1, .format = .r32g32_sfloat },
        };
        const input = facet.PipelineVertexInputStateCreateInfo{ .vertex_binding_description_count = 2, .vertex_binding_descriptions = &bindings, .vertex_attribute_description_count = 4, .vertex_attribute_descriptions = &attributes };
        const assembly = facet.PipelineInputAssemblyStateCreateInfo{ .topology = if (options.patch_points != 0) .patch_list else options.topology, .primitive_restart_enable = options.restart };
        const viewports = facet.PipelineViewportStateCreateInfo{};
        const dynamic_states = [3]facet.DynamicState{ .viewport, .scissor, if (options.dynamic_reference) .stencil_reference else .blend_constants };
        const dynamic = facet.PipelineDynamicStateCreateInfo{ .dynamic_state_count = if (options.dynamic_constants or options.dynamic_reference) 3 else 2, .dynamic_states = &dynamic_states };
        const rasterization = facet.PipelineRasterizationStateCreateInfo{ .rasterizer_discard_enable = options.discard, .cull_mode = options.cull, .front_face = options.winding, .polygon_mode = options.polygon_mode, .line_width = options.line_width };
        const depth = facet.PipelineDepthStencilStateCreateInfo{ .depth_test_enable = options.test_depth, .depth_write_enable = options.write_depth, .depth_compare_op = options.compare, .stencil_test_enable = options.stencil_test, .front = options.front, .back = options.back };
        const blend_attachment = options.mixing orelse facet.PipelineColorBlendAttachmentState{
            .blend_enable = options.blend,
            .src_color_blend_factor = if (options.blend) .src_alpha else .one,
            .dst_color_blend_factor = if (options.add) .one else if (options.blend) .one_minus_src_alpha else .zero,
            .src_alpha_blend_factor = if (options.blend) .src_alpha else .one,
            .dst_alpha_blend_factor = if (options.blend) .one_minus_src_alpha else .zero,
        };
        const blend_attachments: [4]facet.PipelineColorBlendAttachmentState = @splat(blend_attachment);
        const blend = facet.PipelineColorBlendStateCreateInfo{ .attachment_count = options.colors, .attachments = &blend_attachments, .blend_constants = options.constants };
        const mask = [1]u32{options.sample_mask orelse 0xFFFF_FFFF};
        const multisample = facet.PipelineMultisampleStateCreateInfo{ .rasterization_samples = options.samples, .sample_mask = if (options.sample_mask != null) &mask else null, .alpha_to_coverage_enable = options.alpha_to_coverage };
        const info = facet.GraphicsPipelineCreateInfo{
            .stage_count = if (options.patch_points != 0) 4 else if (options.no_fragment) 1 else 2,
            .stages = &stages,
            .vertex_input_state = &input,
            .input_assembly_state = &assembly,
            .tessellation_state = if (options.patch_points != 0) &tessellation else null,
            .viewport_state = &viewports,
            .rasterization_state = &rasterization,
            .depth_stencil_state = &depth,
            .multisample_state = if (options.samples != 1) &multisample else null,
            .color_blend_state = &blend,
            .dynamic_state = &dynamic,
            .layout = options.layout orelse side.layout.?,
            .render_pass = options.pass orelse if (options.stencil != .none) side.stencil_passes[@intFromEnum(options.stencil) - 1].? else side.passes[@intFromEnum(options.target)][@intFromBool(options.depth)][@intFromBool(options.load)].?,
            .subpass = options.subpass,
        };
        var made: [1]?*facet.Pipeline = .{null};
        const result = fb.CreateGraphicsPipelines(side.device.?, null, 1, @ptrCast(&info), &made);
        into.* = if (result == .success) made[0] else null;
        return result;
    }

    fn forgetPipelines(side: *Side) void {
        for (side.made[0..side.made_count]) |each| side.fb.DestroyPipeline(side.device.?, each);
        side.made_count = 0;
    }

    fn draw(side: *Side, first: u32, count: u32) void {
        side.fb.CmdDraw(side.commands.?, count, 1, first, 0);
    }

    /// The quad drawn as vertices 0 to 5, its vertex buffer bound where
    /// the quad starts, then bound as before: gl_VertexIndex, and
    /// `first_vertex` on the cores, number it from 0, so that a shader
    /// that stores at its vertex index stores into the six vec4s or
    /// texels it is given (since 1.94). Drawn from `quad_at` until then,
    /// its stores fell past them, robust buffer access dropped each, and
    /// both devices painted the same zeros.
    fn drawQuadFromZero(side: *Side) void {
        const fb = side.fb;
        const commands = side.commands.?;
        const buffers = [2]*facet.Buffer{ side.vertices.?, side.places.? };
        const moved = [2]u64{ quad_at * @sizeOf(Vertex), 0 };
        fb.CmdBindVertexBuffers(commands, 0, 2, &buffers, &moved);
        fb.CmdDraw(commands, 6, 1, 0, 0);
        const back = [2]u64{ 0, 0 };
        fb.CmdBindVertexBuffers(commands, 0, 2, &buffers, &back);
    }

    fn texture(side: *Side, format: usize) void {
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.layout.?, 0, 1, @ptrCast(&side.sets[format]), 0, null);
    }

    /// The combined image sampler a shipped shader samples through.
    fn sampled(side: *Side) void {
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.sampler_layout.?, 0, 1, @ptrCast(&side.sampler_set), 0, null);
    }

    /// After a pass drew into `image`, which it left to be sampled: the
    /// barrier that says the sample comes after the colour was written,
    /// as Vulkan asks, then the picture's pass begun and `set` bound,
    /// which samples it (since 1.74).
    fn lookAtDrawn(side: *Side, drawn_into: *facet.Image, set: *facet.DescriptorSet) void {
        const fb = side.fb;
        const written = facet.ImageMemoryBarrier{
            .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_SHADER_READ,
            .old_layout = .shader_read_only_optimal,
            .new_layout = .shader_read_only_optimal,
            .image = drawn_into,
            .subresource_range = .{ .aspect_mask = facet.IMAGE_ASPECT_COLOR },
        };
        fb.CmdPipelineBarrier(side.commands.?, facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 0, null, 0, null, 1, @ptrCast(&written));
        side.begin(.{});
        const sets = [1]*facet.DescriptorSet{set};
        fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.sampler_layout.?, 0, 1, @ptrCast(&sets), 0, null);
    }
};

const offset_16 = @sizeOf(@TypeOf(restart_indices)) + 2;
const offset_32 = (offset_16 + @sizeOf(@TypeOf(indices_16)) + 3) / 4 * 4;

const Case = struct {
    name: [*:0]const u8,
    target: Target = .bgra,
    run: *const fn (side: *Side) Failure!void,
    /// How many steps of a channel two pixels may be apart and count as
    /// the same, where it is not `compare`'s own: only where Vulkan
    /// leaves the answer to the implementation (since 1.140).
    slack: ?u32 = null,
    /// The case counts what it draws with `Side.queries`, and the two
    /// counts are compared as well as the pictures (since 1.18).
    counted: bool = false,
};

const Cases = struct {
    fn clear(side: *Side) Failure!void {
        side.begin(.{});
        side.end();
    }
    fn triangles(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(clockwise_at, 6);
        side.end();
    }
    fn strip(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .topology = .triangle_strip });
        side.draw(strip_at, 5);
        side.end();
    }
    fn fan(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .topology = .triangle_fan });
        side.draw(fan_at, 5);
        side.end();
    }
    fn restart(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .topology = .triangle_strip, .restart = true });
        side.fb.CmdBindIndexBuffer(side.commands.?, side.indices.?, 0, .uint16);
        side.fb.CmdDrawIndexed(side.commands.?, restart_indices.len, 1, 0, strip_at, 0);
        side.end();
    }
    fn indexed16(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.fb.CmdBindIndexBuffer(side.commands.?, side.indices.?, offset_16, .uint16);
        side.fb.CmdDrawIndexed(side.commands.?, indices_16.len, 1, 0, counter_at, 0);
        side.end();
    }
    fn indexed32(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.fb.CmdBindIndexBuffer(side.commands.?, side.indices.?, offset_32, .uint32);
        side.fb.CmdDrawIndexed(side.commands.?, indices_32.len, 1, 0, 0, 0);
        side.end();
    }
    fn instances(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.fb.CmdDraw(side.commands.?, 3, instance_places.len, glass_at, 0);
        side.end();
    }
    fn cullBack(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .cull = facet.CULL_MODE_BACK, .winding = .clockwise });
        side.draw(clockwise_at, 6);
        side.end();
    }
    fn cullFront(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .cull = facet.CULL_MODE_FRONT, .winding = .clockwise });
        side.draw(clockwise_at, 6);
        side.end();
    }
    fn cullBackCounter(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .cull = facet.CULL_MODE_BACK, .winding = .counter_clockwise });
        side.draw(clockwise_at, 6);
        side.end();
    }
    fn depthLess(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .test_depth = true, .write_depth = true });
        side.draw(far_at, 3);
        side.draw(near_at, 3);
        side.end();
    }
    fn depthNearFirst(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .test_depth = true, .write_depth = true });
        side.draw(near_at, 3);
        side.draw(far_at, 3);
        side.end();
    }
    fn depthGreater(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .test_depth = true, .write_depth = true, .compare = .always });
        side.draw(near_at, 3);
        try side.use(.{ .test_depth = true, .write_depth = true, .compare = .greater });
        side.draw(far_at, 3);
        side.end();
    }
    fn depthNoWrite(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .test_depth = true, .write_depth = false });
        side.draw(near_at, 3);
        side.draw(far_at, 3);
        side.end();
    }
    fn noDepthAttachment(side: *Side) Failure!void {
        side.begin(.{ .depth = false });
        try side.use(.{ .depth = false });
        side.draw(near_at, 3);
        side.draw(far_at, 3);
        side.end();
    }
    fn blend(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        try side.use(.{ .blend = true });
        side.draw(glass_at, 3);
        side.end();
    }
    fn blendAdded(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        try side.use(.{ .blend = true, .add = true });
        side.draw(glass_at, 3);
        side.draw(glass_at, 3);
        side.end();
    }
    /// Over the far triangle in opaque colour, glass drawn as `mixing` says.
    fn mixed(comptime mixing: facet.PipelineColorBlendAttachmentState, comptime constants: [4]f32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                try side.use(.{});
                side.draw(far_at, 3);
                try side.use(.{ .mixing = mixing, .constants = constants });
                side.draw(glass_at, 3);
                side.draw(near_at, 3);
                side.end();
            }
        }.run;
    }
    /// A step of a stencil case: `count` vertices from `first`, as its test
    /// says; nothing written of the colour unless `shows`.
    const StencilStep = struct {
        first: u32,
        count: u32,
        topology: facet.PrimitiveTopology = .triangle_list,
        front: facet.StencilOpState = .{},
        /// The front's if null.
        back: ?facet.StencilOpState = null,
        test_depth: bool = false,
        write_depth: bool = false,
        shows: bool = false,
    };
    /// Steps drawn on a picture cleared with a stencil of `cleared`, and
    /// then the rectangle wherever the stencil and `last` agree.
    fn stencilSteps(comptime kind: Stencil, comptime cleared: u32, comptime steps: []const StencilStep, comptime last: facet.StencilOpState) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{ .stencil = kind, .clear_stencil = cleared });
                for (steps) |step| {
                    try side.use(.{
                        .stencil = kind,
                        .stencil_test = true,
                        .topology = step.topology,
                        .front = step.front,
                        .back = step.back orelse step.front,
                        .test_depth = step.test_depth,
                        .write_depth = step.write_depth,
                        .mixing = .{ .color_write_mask = if (step.shows) facet.COLOR_COMPONENT_ALL else 0 },
                    });
                    side.draw(step.first, step.count);
                }
                try side.use(.{ .stencil = kind, .stencil_test = true, .front = last, .back = last });
                side.draw(quad_at, 6);
                side.end();
            }
        }.run;
    }
    fn stencilByCommands(side: *Side) Failure!void {
        side.begin(.{ .stencil = .with_depth });
        const mark = facet.StencilOpState{ .pass_op = .replace, .compare_op = .always, .write_mask = 0xFF };
        try side.use(.{ .stencil = .with_depth, .stencil_test = true, .dynamic_reference = true, .front = mark, .back = mark, .mixing = .{ .color_write_mask = 0 } });
        side.fb.CmdSetStencilReference(side.commands.?, facet.STENCIL_FACE_FRONT_AND_BACK, 7);
        side.draw(far_at, 3);
        side.fb.CmdSetStencilReference(side.commands.?, facet.STENCIL_FACE_FRONT_AND_BACK, 9);
        side.draw(near_at, 3);
        const equal = facet.StencilOpState{ .compare_op = .equal, .compare_mask = 0xFF };
        try side.use(.{ .stencil = .with_depth, .stencil_test = true, .dynamic_reference = true, .front = equal, .back = equal });
        side.fb.CmdSetStencilReference(side.commands.?, facet.STENCIL_FACE_FRONT_AND_BACK, 7);
        side.draw(quad_at, 6);
        side.end();
    }
    /// A picture to read from: a strip of triangles over the clear colour.
    fn drawnPicture(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(clockwise_at, 6);
        side.end();
    }
    fn copied(side: *Side) Failure!void {
        try Cases.drawnPicture(side);
        side.begin(.{ .target = .rgba });
        side.end();
        const moved = facet.ImageCopy{ .src_offset = .{ .x = 20, .y = 10 }, .dst_offset = .{ .x = 40, .y = 30 }, .extent = .{ .width = side.width - 100, .height = side.height - 50 } };
        side.fb.CmdCopyImage(side.commands.?, side.pictures[0].?, .general, side.pictures[1].?, .general, 1, @ptrCast(&moved));
    }
    fn copiedTexture(side: *Side) Failure!void {
        side.begin(.{});
        side.end();
        const levels = [3]facet.ImageCopy{
            .{ .dst_offset = .{ .x = 10, .y = 10 }, .extent = .{ .width = 64, .height = 64 } },
            .{ .src_subresource = .{ .mip_level = 1 }, .dst_offset = .{ .x = 90, .y = 10 }, .extent = .{ .width = 32, .height = 32 } },
            .{ .src_subresource = .{ .mip_level = 3 }, .src_offset = .{ .x = 2, .y = 3 }, .dst_offset = .{ .x = 140, .y = 10 }, .extent = .{ .width = 4, .height = 4 } },
        };
        side.fb.CmdCopyImage(side.commands.?, side.textures[0].?, .general, side.pictures[0].?, .general, levels.len, &levels);
    }
    fn blitted(comptime filter: facet.Filter, comptime turned: bool, comptime target: Target) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                try Cases.drawnPicture(side);
                if (target != .bgra) {
                    side.begin(.{ .target = target });
                    side.end();
                }
                const w: i32 = @intCast(side.width);
                const h: i32 = @intCast(side.height);
                const blit = facet.ImageBlit{
                    .src_offsets = .{ .{ .x = 0, .y = 0 }, .{ .x = w, .y = h, .z = 1 } },
                    .dst_offsets = if (turned) .{ .{ .x = w - 20, .y = h - 40 }, .{ .x = 30, .y = 20, .z = 1 } } else .{ .{ .x = 30, .y = 20 }, .{ .x = w - 20, .y = h - 40, .z = 1 } },
                };
                if (target == .bgra) {
                    // Into itself would read what it wrote: a copy first.
                    const whole = facet.ImageCopy{ .extent = .{ .width = side.width, .height = side.height } };
                    side.fb.CmdCopyImage(side.commands.?, side.pictures[0].?, .general, side.pictures[1].?, .general, 1, @ptrCast(&whole));
                    side.fb.CmdBlitImage(side.commands.?, side.pictures[1].?, .general, side.pictures[0].?, .general, 1, @ptrCast(&blit), filter);
                } else {
                    side.fb.CmdBlitImage(side.commands.?, side.pictures[0].?, .general, side.pictures[@intFromEnum(target)].?, .general, 1, @ptrCast(&blit), filter);
                }
            }
        }.run;
    }
    fn blittedTexture(side: *Side) Failure!void {
        side.begin(.{});
        side.end();
        const blit = facet.ImageBlit{
            .src_subresource = .{ .mip_level = 1 },
            .src_offsets = .{ .{}, .{ .x = 32, .y = 32, .z = 1 } },
            .dst_offsets = .{ .{ .x = 10, .y = 10 }, .{ .x = 300, .y = 200, .z = 1 } },
        };
        side.fb.CmdBlitImage(side.commands.?, side.textures[1].?, .general, side.pictures[0].?, .general, 1, @ptrCast(&blit), .nearest);
    }
    /// A texture written from a picture, then drawn: last of the cases, as it
    /// changes the texture.
    fn intoTexture(side: *Side) Failure!void {
        try Cases.drawnPicture(side);
        const blit = facet.ImageBlit{
            .src_offsets = .{ .{}, .{ .x = @intCast(side.width), .y = @intCast(side.height), .z = 1 } },
            .dst_offsets = .{ .{}, .{ .x = 64, .y = 64, .z = 1 } },
        };
        side.fb.CmdBlitImage(side.commands.?, side.pictures[0].?, .general, side.textures[0].?, .general, 1, @ptrCast(&blit), .linear);
        side.begin(.{});
        side.texture(0);
        try side.use(.{ .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    fn readBack(side: *Side) Failure!void {
        try Cases.drawnPicture(side);
        side.begin(.{ .target = .rgba, .clear = .{ 0, 0, 0, 1 } });
        side.end();
        const there = facet.BufferImageCopy{ .image_offset = .{ .x = 150, .y = 100 }, .image_extent = .{ .width = 64, .height = 64 } };
        side.fb.CmdCopyImageToBuffer(side.commands.?, side.pictures[0].?, .general, side.staging.?, 1, @ptrCast(&there));
        const back = facet.BufferImageCopy{ .image_offset = .{ .x = 10, .y = 10 }, .image_extent = .{ .width = 64, .height = 64 } };
        side.fb.CmdCopyBufferToImage(side.commands.?, side.staging.?, side.pictures[1].?, .general, 1, @ptrCast(&back));
    }
    fn clearOf(comptime aspect: u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                const stenciled = aspect & facet.IMAGE_ASPECT_STENCIL != 0;
                side.begin(.{ .stencil = if (stenciled) .with_depth else .none });
                const kind: Stencil = if (stenciled) .with_depth else .none;
                try side.use(.{ .stencil = kind, .test_depth = true, .write_depth = true });
                side.draw(near_at, 3);
                const attachment = facet.ClearAttachment{ .aspect_mask = aspect, .clear_value = if (aspect & facet.IMAGE_ASPECT_COLOR != 0) .{ .color = .{ .float32 = .{ 0.8, 0.5, 0.2, 1 } } } else .{ .depth_stencil = .{ .depth = 1, .stencil = 4 } } };
                const rects = [2]facet.ClearRect{
                    .{ .rect = .{ .offset = .{ .x = 100, .y = 80 }, .extent = .{ .width = 200, .height = 100 } } },
                    .{ .rect = .{ .offset = .{ .x = 340, .y = 200 }, .extent = .{ .width = 90, .height = 60 } } },
                };
                side.fb.CmdClearAttachments(side.commands.?, 1, @ptrCast(&attachment), rects.len, &rects);
                const four = facet.StencilOpState{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 4 };
                try side.use(.{ .stencil = kind, .test_depth = true, .stencil_test = stenciled, .front = four, .back = four });
                side.draw(quad_at, 6);
                side.end();
            }
        }.run;
    }
    fn indirect(side: *Side) Failure!void {
        const draws = [2]facet.DrawIndirectCommand{
            .{ .vertex_count = 3, .instance_count = 1, .first_vertex = far_at, .first_instance = 0 },
            .{ .vertex_count = 3, .instance_count = 1, .first_vertex = near_at, .first_instance = 0 },
        };
        side.number_bytes[0..@sizeOf(@TypeOf(draws))].* = std.mem.toBytes(draws);
        side.begin(.{});
        try side.use(.{});
        side.fb.CmdDrawIndirect(side.commands.?, side.numbers.?, 0, 2, @sizeOf(facet.DrawIndirectCommand));
        side.end();
    }
    fn indirectIndexed(side: *Side) Failure!void {
        const draw = facet.DrawIndexedIndirectCommand{ .index_count = 6, .instance_count = 2, .first_index = 0, .vertex_offset = 0, .first_instance = 0 };
        side.number_bytes[8..][0..@sizeOf(@TypeOf(draw))].* = std.mem.toBytes(draw);
        side.begin(.{});
        try side.use(.{ .vertex = "color" });
        side.fb.CmdBindIndexBuffer(side.commands.?, side.indices.?, offset_32, .uint32);
        side.fb.CmdDrawIndexedIndirect(side.commands.?, side.numbers.?, 8, 1, 0);
        side.end();
    }
    /// A draw, a secondary's draw and another, all in the primary's pass.
    fn inSecondary(side: *Side) Failure!void {
        const fb = side.fb;
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        const primary = side.commands;
        side.commands = side.secondary;
        try expectOk(fb.BeginCommandBuffer(side.commands.?, &.{ .flags = facet.COMMAND_BUFFER_USAGE_RENDER_PASS_CONTINUE }));
        side.state();
        try side.use(.{ .blend = true });
        side.draw(glass_at, 3);
        try expectOk(fb.EndCommandBuffer(side.commands.?));
        side.commands = primary;
        fb.CmdExecuteCommands(side.commands.?, 1, @ptrCast(&side.secondary));
        side.state();
        try side.use(.{});
        side.draw(near_at, 3);
        side.end();
    }
    fn expectOk(result: facet.Result) Failure!void {
        return Side.expect(result, error.Refused);
    }
    /// Two passes in a secondary, the primary only playing it.
    fn wholeSecondary(side: *Side) Failure!void {
        const fb = side.fb;
        const primary = side.commands;
        side.commands = side.secondary;
        try expectOk(fb.BeginCommandBuffer(side.commands.?, &.{}));
        side.begin(.{});
        try side.use(.{});
        side.draw(0, 3);
        side.end();
        side.begin(.{ .load = true, .depth = false });
        try side.use(.{ .depth = false, .load = true });
        side.draw(3, 3);
        side.end();
        try expectOk(fb.EndCommandBuffer(side.commands.?));
        side.commands = primary;
        fb.CmdExecuteCommands(side.commands.?, 1, @ptrCast(&side.secondary));
    }
    /// The triangles written by groups of a compute function, then drawn.
    fn computedVertices(side: *Side) Failure!void {
        side.compute(0, .{ 0.05, -0.07 });
        side.fb.CmdDispatch(side.commands.?, 3, 1, 1);
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.drawComputed();
        side.draw(0, 9);
        side.end();
    }
    /// A draw's numbers written by a compute function, how many groups read
    /// from a buffer too: what is bound to draw stays apart from it.
    fn computedNumbers(side: *Side) Failure!void {
        const dispatch = facet.DispatchIndirectCommand{ .x = 3, .y = 1, .z = 1 };
        side.number_bytes[200..][0..@sizeOf(@TypeOf(dispatch))].* = std.mem.toBytes(dispatch);
        side.compute(1, .{ 0, 0 });
        side.fb.CmdDispatchIndirect(side.commands.?, side.numbers.?, 200);
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.fb.CmdDrawIndirect(side.commands.?, side.numbers.?, 0, 3, @sizeOf(facet.DrawIndirectCommand));
        side.end();
    }
    /// The triangles written by groups of a compute shader whose SPIR-V
    /// the module ships: on the V3D its own program, through the compute
    /// shader dispatcher, three invocations a group, moved along by
    /// multiples of 1/32 (since 1.59).
    fn shippedVertices(side: *Side) Failure!void {
        side.compute(2, .{ 0.0625, -0.09375 });
        side.fb.CmdDispatch(side.commands.?, 3, 1, 1);
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.drawComputed();
        side.draw(0, 9);
        side.end();
    }
    /// `shippedVertices`' triangles again, moved along another way, each
    /// corner's place handed through shared memory to the invocation before
    /// it and the corners counted into it by an atomic: on the V3D its own
    /// program, of a workgroup's shared memory and TSY barriers (since 1.67).
    fn shippedShared(side: *Side) Failure!void {
        side.compute(4, .{ -0.03125, 0.0625 });
        side.fb.CmdDispatch(side.commands.?, 3, 1, 1);
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.drawComputed();
        side.draw(0, 9);
        side.end();
    }
    /// Triangles whose corners a compute shader reads from a readonly
    /// buffer at each invocation's global id, written here first: on the
    /// V3D through the TMU, because the id differs from lane to lane; until
    /// 1.204 through unifa, as if it did not (since 1.68).
    fn shippedReadonly(side: *Side) Failure!void {
        const places = readonlyPlaces();
        @memcpy(side.number_bytes[0..@sizeOf(@TypeOf(places))], std.mem.asBytes(&places));
        side.compute(5, .{ 0.03125, -0.0625 });
        side.fb.CmdDispatch(side.commands.?, 3, 1, 1);
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.drawComputed();
        side.draw(0, 9);
        side.end();
    }
    /// Triangles whose corners a compute shader writes through three
    /// selections kept branches: the red where the corner's own place
    /// says so, under the execute mask; the green and the alpha where the
    /// push constants say so, the first taken and the second not. Its
    /// places are `readonlyPlaces`, and the reds the next nine (since
    /// 1.69).
    fn shippedBranches(side: *Side) Failure!void {
        var places: [18][2]f32 = undefined;
        places[0..9].* = readonlyPlaces();
        for (places[9..], 0..) |*each, k| each.* = .{ 0.25 + 0.0625 * @as(f32, @floatFromInt(k)), 0 };
        @memcpy(side.number_bytes[0..@sizeOf(@TypeOf(places))], std.mem.asBytes(&places));
        side.compute(6, .{ 0.03125, -0.0625 });
        side.fb.CmdDispatch(side.commands.?, 3, 1, 1);
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.drawComputed();
        side.draw(0, 9);
        side.end();
    }
    /// A draw's numbers written so, how many groups read from a buffer:
    /// what the case before left there cleared first, so a dispatch that
    /// wrote nothing draws nothing (since 1.59).
    fn shippedNumbers(side: *Side) Failure!void {
        @memset(side.number_bytes[0 .. 3 * @sizeOf(facet.DrawIndirectCommand)], 0);
        const dispatch = facet.DispatchIndirectCommand{ .x = 3, .y = 1, .z = 1 };
        side.number_bytes[200..][0..@sizeOf(@TypeOf(dispatch))].* = std.mem.toBytes(dispatch);
        side.compute(3, .{ 0, 0 });
        side.fb.CmdDispatchIndirect(side.commands.?, side.numbers.?, 200);
        side.begin(.{});
        try side.use(.{ .blend = true });
        side.fb.CmdDrawIndirect(side.commands.?, side.numbers.?, 0, 3, @sizeOf(facet.DrawIndirectCommand));
        side.end();
    }
    fn tessellated(comptime options: Options, comptime first: u32, comptime count: u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                try side.use(options);
                side.draw(first, count);
                side.end();
            }
        }.run;
    }
    fn drawnAs(comptime options: Options, comptime first: u32, comptime count: u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                try side.use(options);
                side.draw(first, count);
                side.end();
            }
        }.run;
    }
    fn mixedDynamic(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        try side.use(.{ .dynamic_constants = true, .mixing = .{ .blend_enable = true, .src_color_blend_factor = .constant_color, .dst_color_blend_factor = .one_minus_constant_alpha } });
        side.fb.CmdSetBlendConstants(side.commands.?, &.{ 0.25, 0.75, 0.5, 0.5 });
        side.draw(glass_at, 3);
        side.fb.CmdSetBlendConstants(side.commands.?, &.{ 0.75, 0.25, 0.125, 0.25 });
        side.draw(near_at, 3);
        side.end();
    }
    /// What is there given an alpha of its own, then mixed by it.
    fn mixedByTheirAlpha(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .mixing = .{ .blend_enable = true, .src_color_blend_factor = .one, .dst_color_blend_factor = .zero, .src_alpha_blend_factor = .src_alpha, .dst_alpha_blend_factor = .zero } });
        side.draw(glass_at, 3);
        try side.use(.{ .mixing = .{ .blend_enable = true, .src_color_blend_factor = .dst_alpha, .dst_color_blend_factor = .one_minus_dst_alpha, .src_alpha_blend_factor = .one, .dst_alpha_blend_factor = .one } });
        side.draw(far_at, 3);
        side.end();
    }
    fn onTargetMixed(comptime target: Target) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{ .target = target });
                try side.use(.{ .target = target });
                side.draw(far_at, 3);
                try side.use(.{ .target = target, .mixing = .{ .blend_enable = true, .src_color_blend_factor = .one_minus_dst_alpha, .dst_color_blend_factor = .dst_alpha } });
                side.draw(glass_at, 3);
                side.end();
            }
        }.run;
    }
    fn scissor(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        const part = facet.Rect2D{
            .offset = .{ .x = @intCast(side.width / 5), .y = @intCast(side.height / 4) },
            .extent = .{ .width = side.width / 2, .height = side.height / 3 },
        };
        side.fb.CmdSetScissor(side.commands.?, 0, 1, @ptrCast(&part));
        side.draw(clockwise_at, 6);
        side.end();
    }
    fn viewport(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        const w: f32 = @floatFromInt(side.width);
        const h: f32 = @floatFromInt(side.height);
        side.setViewport(w * 0.3, h * 0.2, w * 0.6, h * 0.7, 0, 1);
        side.draw(clockwise_at, 6);
        side.setViewport(-w * 0.2, -h * 0.25, w * 0.6, h * 0.7, 0, 1);
        side.draw(strip_at, 3);
        side.end();
    }
    fn depthRange(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .test_depth = true, .write_depth = true });
        const w: f32 = @floatFromInt(side.width);
        const h: f32 = @floatFromInt(side.height);
        side.setViewport(0, 0, w, h, 0.5, 1);
        side.draw(near_at, 3);
        side.setViewport(0, 0, w, h, 0, 0.5);
        side.draw(far_at, 3);
        side.end();
    }
    fn behind(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(behind_at, 3);
        side.end();
    }
    fn areaClear(side: *Side) Failure!void {
        side.begin(.{ .clear = .{ 0.5, 0.2, 0.1, 1 } });
        side.end();
        side.begin(.{ .area = .{ 0.125, 0.125, 0.875, 0.875 } });
        side.end();
    }
    fn areaClearDraw(side: *Side) Failure!void {
        side.begin(.{ .clear = .{ 0.5, 0.2, 0.1, 1 } });
        side.end();
        side.begin(.{ .area = .{ 0.125, 0.125, 0.875, 0.875 } });
        try side.use(.{ .test_depth = true, .write_depth = true });
        side.draw(far_at, 3);
        side.draw(near_at, 3);
        side.end();
    }
    fn areaKeep(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        side.end();
        side.begin(.{ .load = true, .area = .{ 0.25, 0.25, 0.75, 0.75 } });
        try side.use(.{ .load = true, .test_depth = true, .write_depth = true });
        side.draw(near_at, 3);
        side.end();
    }
    fn wholeKeep(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        side.end();
        side.begin(.{ .load = true });
        try side.use(.{ .load = true, .test_depth = true, .write_depth = true });
        side.draw(near_at, 3);
        side.end();
    }
    fn areaTexture(side: *Side) Failure!void {
        side.begin(.{ .clear = .{ 0.5, 0.2, 0.1, 1 } });
        side.end();
        side.begin(.{ .area = .{ 0.125, 0.125, 0.875, 0.875 } });
        side.texture(0);
        try side.use(.{ .vertex = "texture", .fragment = "nearest", .test_depth = true, .write_depth = true });
        side.draw(quad_at, 6);
        try side.use(.{ .test_depth = true, .write_depth = true });
        side.draw(far_at, 3);
        side.end();
    }
    fn areaTextureOnly(side: *Side) Failure!void {
        side.begin(.{ .clear = .{ 0.5, 0.2, 0.1, 1 } });
        side.end();
        side.begin(.{ .area = .{ 0.125, 0.125, 0.875, 0.875 } });
        side.texture(0);
        try side.use(.{ .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    fn keptTexture(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        side.end();
        side.begin(.{ .load = true });
        side.texture(0);
        try side.use(.{ .load = true, .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    fn partKeptTexture(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{});
        side.draw(far_at, 3);
        side.end();
        side.begin(.{ .load = true, .area = .{ 0.25, 0.25, 0.75, 0.75 } });
        side.texture(0);
        try side.use(.{ .load = true, .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    fn areaColorOnly(side: *Side) Failure!void {
        side.begin(.{ .clear = .{ 0.5, 0.2, 0.1, 1 } });
        side.end();
        side.begin(.{ .area = .{ 0.125, 0.125, 0.875, 0.875 } });
        try side.use(.{});
        side.draw(far_at, 3);
        side.end();
    }
    fn areaColorDepth(side: *Side) Failure!void {
        side.begin(.{ .clear = .{ 0.5, 0.2, 0.1, 1 } });
        side.end();
        side.begin(.{ .area = .{ 0.125, 0.125, 0.875, 0.875 } });
        try side.use(.{ .test_depth = true, .write_depth = true });
        side.draw(far_at, 3);
        side.end();
    }
    fn underTexture(comptime load: bool, comptime part: bool, comptime tested: bool) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                side.end();
                side.begin(.{ .load = load, .area = if (part) .{ 0.125, 0.125, 0.875, 0.875 } else null });
                side.texture(0);
                try side.use(.{ .load = load, .test_depth = tested, .write_depth = tested });
                side.draw(far_at, 3);
                try side.use(.{ .load = load, .vertex = "texture", .fragment = "nearest", .test_depth = tested, .write_depth = tested });
                side.draw(quad_at, 6);
                side.end();
            }
        }.run;
    }
    fn textured(comptime fragment: [*:0]const u8, comptime format: usize, comptime first: u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                side.texture(format);
                try side.use(.{ .vertex = "texture", .fragment = fragment });
                side.draw(first, 6);
                side.end();
            }
        }.run;
    }
    fn layer(comptime which: Layered, comptime vertex: [*:0]const u8, comptime fragment: [*:0]const u8, comptime instance: u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                side.layeredTexture(which);
                try side.use(.{ .vertex = vertex, .fragment = fragment });
                side.fb.CmdDraw(side.commands.?, 6, 1, quad_at, instance);
                side.end();
            }
        }.run;
    }
    fn layerAs2d(comptime which: Layered, comptime blended: bool) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                side.layeredTexture(which);
                try side.use(.{ .vertex = "texture", .fragment = "nearest", .blend = blended });
                side.draw(quad_at, 6);
                side.end();
            }
        }.run;
    }
    /// A layer and level of the array over the second of another's, by a copy.
    fn copiedLayer(side: *Side) Failure!void {
        const copy = facet.ImageCopy{ .src_subresource = .{ .base_array_layer = 3 }, .dst_subresource = .{ .base_array_layer = 1 }, .extent = .{ .width = layer_side, .height = layer_side } };
        side.fb.CmdCopyImage(side.commands.?, side.layeredImage(.array).*.?, .general, side.layeredImage(.copied).*.?, .general, 1, @ptrCast(&copy));
        try layerAs2d(.copied, false)(side);
    }
    /// The picture blitted into a layer of an array, then read from it.
    fn blittedLayer(side: *Side) Failure!void {
        try Cases.drawnPicture(side);
        const blit = facet.ImageBlit{
            .src_offsets = .{ .{}, .{ .x = @intCast(side.width), .y = @intCast(side.height), .z = 1 } },
            .dst_subresource = .{ .base_array_layer = 1 },
            .dst_offsets = .{ .{}, .{ .x = layer_side, .y = layer_side, .z = 1 } },
        };
        side.fb.CmdBlitImage(side.commands.?, side.pictures[0].?, .general, side.layeredImage(.copied).*.?, .general, 1, @ptrCast(&blit), .linear);
        try layerAs2d(.copied, false)(side);
    }
    /// Far and near, tested over two subpasses that keep the depth; then the
    /// second picture alone; then the two of them.
    fn subpasses(side: *Side) Failure!void {
        const pass = side.subpassed.?;
        side.beginOwn(pass, side.subpassed_frame.?);
        try side.use(.{ .pass = pass, .test_depth = true, .write_depth = true, .depth = true });
        side.draw(near_at, 3);
        side.fb.CmdNextSubpass(side.commands.?, .@"inline");
        try side.use(.{ .pass = pass, .subpass = 1, .test_depth = true, .write_depth = true, .depth = true });
        side.draw(far_at, 3);
        side.fb.CmdNextSubpass(side.commands.?, .@"inline");
        try side.use(.{ .pass = pass, .subpass = 2, .depth = false, .target = .rgba });
        side.draw(clockwise_at, 3);
        side.fb.CmdNextSubpass(side.commands.?, .@"inline");
        try side.use(.{ .pass = pass, .subpass = 3, .colors = 2, .depth = false, .blend = true });
        side.draw(glass_at, 3);
        side.end();
    }
    /// One subpass of both pictures: the second of each drawn over again, what
    /// was bound put back. The pipeline bound before the pass stays the one
    /// the second time begins with.
    fn twoColors(side: *Side) Failure!void {
        const pass = side.two_colors.?;
        try side.use(.{ .pass = pass, .colors = 2, .test_depth = true, .write_depth = true });
        side.beginOwn(pass, side.two_colors_frame.?);
        side.draw(near_at, 3);
        side.draw(far_at, 3);
        try side.use(.{ .pass = pass, .colors = 2, .blend = true });
        side.draw(glass_at, 3);
        side.end();
    }
    /// The shipped two colours in the subpass of two attachments, each
    /// written into its own: laid over the clear by the clockwise quad,
    /// then added over themselves by the glass triangle, each attachment
    /// blended by its own state - on the V3D two render targets of the
    /// one frame (facet 1.233; since 1.81).
    fn twoShipped(side: *Side) Failure!void {
        const pass = side.two_colors.?;
        try side.use(.{ .pass = pass, .colors = 2, .vertex = "place", .fragment = "shipped two colours" });
        side.beginOwn(pass, side.two_colors_frame.?);
        side.draw(clockwise_at, 6);
        try side.use(.{ .pass = pass, .colors = 2, .vertex = "place", .fragment = "shipped two colours", .blend = true, .add = true });
        side.draw(glass_at, 3);
        side.end();
    }
    fn modulate(side: *Side) Failure!void {
        side.begin(.{});
        side.texture(0);
        try side.use(.{ .vertex = "modulate", .fragment = "modulate" });
        side.draw(quad_at, 6);
        side.end();
    }
    /// A fragment shader the module ships the words of, drawn with the
    /// vertex function `vertex` over the geometry at `first`; through the
    /// combined image sampler where it samples.
    /// A shipped vertex shader that reads gl_VertexIndex and
    /// gl_InstanceIndex, through "shipped smooth": the first triangle as
    /// instances 1 and 2, the second, from vertex 3, as instance 2, and
    /// `indices_32` from vertex 6, as instance 0 (since 1.57).
    fn numbered(comptime vertex: [*:0]const u8) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                try side.use(.{ .vertex = vertex, .fragment = "shipped smooth" });
                side.fb.CmdDraw(side.commands.?, 3, 2, clockwise_at, 1);
                side.fb.CmdDraw(side.commands.?, 3, 1, clockwise_at + 3, 2);
                side.fb.CmdBindIndexBuffer(side.commands.?, side.indices.?, offset_32, .uint32);
                side.fb.CmdDrawIndexed(side.commands.?, indices_32.len, 1, 0, 6, 0);
                side.end();
            }
        }.run;
    }
    fn shipped(comptime vertex: [*:0]const u8, comptime fragment: [*:0]const u8, comptime samples: bool, comptime first: u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                if (samples) side.sampled();
                try side.use(.{ .vertex = vertex, .fragment = fragment, .layout = if (samples) side.sampler_layout.? else null });
                side.draw(first, 6);
                side.end();
            }
        }.run;
    }
    /// A shadow map drawn and then compared with, over the whole picture,
    /// through `fragment` - the fixed form `texture_shadow`, or a
    /// generated shader that compares (since 1.15) - and the sampler of
    /// `shadow_ops[which]`:
    /// red where the comparison passed and black where it did not, since a
    /// view of a depth reads (D, 0, 0, 1). The map is the far and the near
    /// triangle at 0.75 and 0.25 in the clear's 1, or, `tilted`, a fan
    /// whose depth slopes past the reference; `vertex` sets the reference.
    /// The pass leaves the map for the shader to read, and the barrier
    /// says the sample comes after the depth was written, as Vulkan asks.
    fn shadowed(comptime tilted: bool, comptime which: usize, comptime vertex: [*:0]const u8, comptime fragment: [*:0]const u8) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                try shadowMap(side, tilted, .with_color);
                try lookAtShadow(side, which, vertex, fragment);
            }
        }.run;
    }
    /// How a shadow map is drawn: in its pass with the first picture, as
    /// it was until 1.18; or in a pass of it alone, by the fixed form of
    /// colour, by a shipped shader that the V3D compiles for a subpass of
    /// no colour, or by no fragment stage at all (since 1.18); or by the
    /// fixed cut-out over the quad, whose dropped pixels leave the map's
    /// clear (since 1.84).
    const Drawn = enum { with_color, fixed, shipped, stageless, cutout };
    /// The fixed cut-out's shadow map, in a pass of the depth alone:
    /// compared less than 0.6, red where a pixel was dropped and the map
    /// kept its clear of 1, black where the quad's 0.5 was kept (since
    /// 1.84). On the V3D its program of no colour drops the pixels too
    /// (facet 1.236).
    fn shadowedCutout(side: *Side) Failure!void {
        try shadowMap(side, false, .cutout);
        try lookAtShadow(side, 0, "whole at 0.6", "shadow");
    }
    /// The shadow map less than a half, drawn as `drawn` says.
    fn shadowedAlone(comptime tilted: bool, comptime drawn: Drawn) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                try shadowMap(side, tilted, drawn);
                try lookAtShadow(side, 0, "whole at a half", "shadow");
            }
        }.run;
    }
    fn shadowMap(side: *Side, tilted: bool, drawn: Drawn) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0, 0, 0, 1 } } }, .{ .depth_stencil = .{ .depth = 1 } } };
        const alone = drawn != .with_color;
        fb.CmdBeginRenderPass(commands, &.{
            .render_pass = if (alone) side.shadow_alone.? else side.shadow_pass.?,
            .framebuffer = if (alone) side.shadow_alone_frame.? else side.shadow_frame.?,
            .render_area = .{ .extent = .{ .width = side.width, .height = side.height } },
            .clear_value_count = if (alone) 1 else 2,
            .clear_values = if (alone) clears[1..] else &clears,
        }, .@"inline");
        side.state();
        var options = Options{ .test_depth = true, .write_depth = true, .pass = if (alone) side.shadow_alone.? else side.shadow_pass.?, .colors = if (alone) 0 else 1 };
        switch (drawn) {
            .with_color, .fixed => {},
            .cutout => {
                options.vertex = "texture";
                options.fragment = "cutout";
            },
            .shipped => {
                options.vertex = "as it is";
                options.fragment = "shipped smooth";
            },
            .stageless => options.no_fragment = true,
        }
        if (tilted) {
            options.vertex = "tilted";
            options.topology = .triangle_fan;
            try side.use(options);
            side.draw(fan_at, 5);
        } else if (drawn == .cutout) {
            side.texture(0);
            try side.use(options);
            side.draw(quad_at, 6);
        } else {
            try side.use(options);
            side.draw(far_at, 3);
            side.draw(near_at, 3);
        }
        side.end();
        const written = facet.ImageMemoryBarrier{
            .src_access_mask = facet.ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_SHADER_READ,
            .old_layout = .shader_read_only_optimal,
            .new_layout = .shader_read_only_optimal,
            .image = side.shadow.?,
            .subresource_range = .{ .aspect_mask = facet.IMAGE_ASPECT_DEPTH },
        };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_LATE_FRAGMENT_TESTS, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 0, null, 0, null, 1, @ptrCast(&written));
    }
    /// The shadow map drawn whole in a pass of it alone, then cleared and
    /// the far triangle drawn over a part of it in another, which stores
    /// it: the map outside the part is what the first pass left, where a
    /// tile the second renders across the part's edge has to write it back
    /// as it was. The near triangle's 0.25 below the part is in such tiles
    /// on the V3D, and every depth is clear of the half it is compared
    /// with (since 1.19).
    fn shadowedOverPart(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        try shadowMap(side, false, .fixed);
        const far_away = facet.ClearValue{ .depth_stencil = .{ .depth = 1 } };
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.shadow_again.?, .framebuffer = side.shadow_alone_frame.?, .render_area = side.areaOf(.{ 0.1, 0.15, 0.6, 0.6 }), .clear_value_count = 1, .clear_values = @ptrCast(&far_away) }, .@"inline");
        side.state();
        try side.use(.{ .test_depth = true, .write_depth = true, .pass = side.shadow_again.?, .colors = 0 });
        side.draw(far_at, 3);
        side.end();
        const written = facet.ImageMemoryBarrier{
            .src_access_mask = facet.ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_SHADER_READ,
            .old_layout = .shader_read_only_optimal,
            .new_layout = .shader_read_only_optimal,
            .image = side.shadow.?,
            .subresource_range = .{ .aspect_mask = facet.IMAGE_ASPECT_DEPTH },
        };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_LATE_FRAGMENT_TESTS, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 0, null, 0, null, 1, @ptrCast(&written));
        try lookAtShadow(side, 0, "whole at a half", "shadow");
    }
    /// The quad over the first picture, the shadow map compared with as
    /// `shadow_ops[which]` says.
    fn lookAtShadow(side: *Side, which: usize, vertex: [*:0]const u8, fragment: [*:0]const u8) Failure!void {
        side.begin(.{});
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.sampler_layout.?, 0, 1, @ptrCast(&side.shadow_sets[which]), 0, null);
        try side.use(.{ .vertex = vertex, .fragment = fragment, .layout = side.sampler_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The far and the near triangle's depths drawn in a subpass of no
    /// colour - none, or one ATTACHMENT_UNUSED - by the fixed form of
    /// colour or by no fragment stage, cleared back to 1 over two
    /// rectangles where `cleared`; then the near and the far drawn in
    /// colour in the next subpass, tested less or equal against what the
    /// first left and writing none. Where the first kept its depth the far
    /// is hidden behind the near, and where the clear reached it is not
    /// (since 1.18).
    fn prepassed(comptime unused: bool, comptime stageless: bool, comptime cleared: bool) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                const pass = if (unused) side.unused_first.? else side.prepassed.?;
                const commands = side.commands.?;
                const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0.06, 0.09, 0.2, 1 } } }, .{ .depth_stencil = .{ .depth = 1 } } };
                side.fb.CmdBeginRenderPass(commands, &.{ .render_pass = pass, .framebuffer = side.prepassed_frame.?, .render_area = .{ .extent = .{ .width = side.width, .height = side.height } }, .clear_value_count = 2, .clear_values = &clears }, .@"inline");
                side.state();
                try side.use(.{ .pass = pass, .test_depth = true, .write_depth = true, .no_fragment = stageless, .colors = if (unused) 1 else 0 });
                side.draw(far_at, 3);
                side.draw(near_at, 3);
                if (cleared) {
                    const attachment = facet.ClearAttachment{ .aspect_mask = facet.IMAGE_ASPECT_DEPTH, .clear_value = .{ .depth_stencil = .{ .depth = 1 } } };
                    const rects = [2]facet.ClearRect{
                        .{ .rect = .{ .offset = .{ .x = side.partOf(side.width, 0.3), .y = side.partOf(side.height, 0.3) }, .extent = .{ .width = @intCast(side.partOf(side.width, 0.25)), .height = @intCast(side.partOf(side.height, 0.25)) } } },
                        .{ .rect = .{ .offset = .{ .x = side.partOf(side.width, 0.05), .y = side.partOf(side.height, 0.05) }, .extent = .{ .width = @intCast(side.partOf(side.width, 0.2)), .height = @intCast(side.partOf(side.height, 0.3)) } } },
                    };
                    side.fb.CmdClearAttachments(commands, 1, @ptrCast(&attachment), rects.len, &rects);
                }
                side.fb.CmdNextSubpass(commands, .@"inline");
                try side.use(.{ .pass = pass, .subpass = 1, .test_depth = true, .compare = .less_or_equal });
                side.draw(near_at, 3);
                side.draw(far_at, 3);
                side.end();
            }
        }.run;
    }
    /// The near triangle, then the far one's depth alone by a pipeline of
    /// no fragment stage in a pass of colour, then the glass over both
    /// tested against them: the far leaves its colour as it was, which
    /// the cores keep by writing none and the V3D by a program that writes
    /// none (since 1.18).
    fn stagelessInColor(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .test_depth = true, .write_depth = true });
        side.draw(near_at, 3);
        try side.use(.{ .test_depth = true, .write_depth = true, .no_fragment = true });
        side.draw(far_at, 3);
        try side.use(.{ .test_depth = true, .blend = true });
        side.draw(glass_at, 3);
        side.end();
    }
    /// The picture cleared, then the far, the near and the glass drawn in
    /// a pass of no attachment at `samples` a pixel, counted by an
    /// occlusion query: every sample of them, there being no depth to
    /// fail. The pass draws at its pipeline's count, the V3D's frame
    /// started again at four where it has four (since 1.18).
    fn counted(comptime samples: u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                const fb = side.fb;
                const commands = side.commands.?;
                side.begin(.{ .depth = false });
                side.end();
                fb.CmdResetQueryPool(commands, side.queries.?, 0, 1);
                fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.empty.?, .framebuffer = side.empty_frame.?, .render_area = .{ .extent = .{ .width = side.width, .height = side.height } } }, .@"inline");
                side.state();
                fb.CmdBeginQuery(commands, side.queries.?, 0, facet.QUERY_CONTROL_PRECISE);
                try side.use(.{ .pass = side.empty.?, .samples = samples, .colors = 0 });
                side.draw(far_at, 3);
                side.draw(near_at, 3);
                side.draw(glass_at, 3);
                fb.CmdEndQuery(commands, side.queries.?, 0);
                side.end();
            }
        }.run;
    }
    /// A texture through `throughs[k]`.
    fn through(comptime k: usize) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                const each = throughs[k];
                side.begin(.{});
                side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.sampler_layout.?, 0, 1, @ptrCast(&side.through_sets[k]), 0, null);
                try side.use(.{ .vertex = each.vertex, .fragment = each.fragment, .layout = side.sampler_layout.? });
                side.fb.CmdDraw(side.commands.?, 6, 1, each.first, each.instance);
                side.end();
            }
        }.run;
    }
    /// A colour pushed, drawn; then its green alone pushed again, by
    /// four bytes at offset 4, and drawn over another part of the
    /// picture. Each draw reads what was pushed before it, and the bytes
    /// not pushed again keep what they were.
    fn pushed(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "place", .fragment = "shipped pushed", .layout = side.push_layout.? });
        const first = [4]f32{ 0.25, 0.5, 0.75, 1 };
        side.fb.CmdPushConstants(side.commands.?, side.push_layout.?, facet.SHADER_STAGE_FRAGMENT, 0, 16, &first);
        side.draw(clockwise_at, 6);
        const green_only: f32 = 0.125;
        side.fb.CmdPushConstants(side.commands.?, side.push_layout.?, facet.SHADER_STAGE_FRAGMENT, 4, 4, &green_only);
        side.draw(glass_at, 3);
        side.end();
    }
    /// The vertices' colour times a tint in a uniform buffer, plus a
    /// colour in a dynamic one times a float beside it; then the same
    /// over another part of the picture with the dynamic offset moved on
    /// to the second block (since 1.28).
    fn uniformed(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped uniformed", .layout = side.uniform_layout.? });
        const first = [1]u32{0};
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.uniform_layout.?, 0, 1, @ptrCast(&side.uniform_set), 1, &first);
        side.draw(clockwise_at, 6);
        const second = [1]u32{256};
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.uniform_layout.?, 0, 1, @ptrCast(&side.uniform_set), 1, &second);
        side.draw(glass_at, 3);
        side.end();
    }
    /// A shipped fragment shader that reads binding 0 of `blocks_set`,
    /// over the geometry the shipped cases draw (since 1.29).
    fn uniformedBy(comptime fragment: [*:0]const u8) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                try side.use(.{ .vertex = "as it is", .fragment = fragment, .layout = side.uniform_layout.? });
                const first = [1]u32{0};
                side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.uniform_layout.?, 0, 1, @ptrCast(&side.blocks_set), 1, &first);
                side.draw(clockwise_at, 6);
                side.end();
            }
        }.run;
    }
    /// The shipped integers over the geometry the shipped cases draw, the
    /// push constants' signed vector -128, -3, 9 and -800 and unsigned one
    /// 0xB4000000, 0x41, 6 and 0xFFFFFF00: signed and unsigned tell apart
    /// in every comparison, shift, least and most (since 1.33).
    fn integered(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped integers", .layout = side.push_layout.? });
        const values = [8]u32{ @bitCast(@as(i32, -128)), @bitCast(@as(i32, -3)), 9, @bitCast(@as(i32, -800)), 0xB4000000, 0x41, 6, 0xFFFFFF00 };
        side.fb.CmdPushConstants(side.commands.?, side.push_layout.?, facet.SHADER_STAGE_FRAGMENT, 0, 32, &values);
        side.draw(clockwise_at, 6);
        side.end();
    }
    /// The shipped storage buffer, `storage_set`'s, over the geometry the
    /// shipped cases draw (since 1.32).
    fn stored(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped storage", .layout = side.storage_layout.? });
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.storage_layout.?, 0, 1, @ptrCast(&side.storage_set), 0, null);
        side.draw(clockwise_at, 6);
        side.end();
    }
    /// The shipped block reads at offsets computed, `indexed_set`'s, over
    /// the geometry the shipped cases draw, the push constants' indexes 1
    /// and 0 (since 1.34).
    fn indexed(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped indexed", .layout = side.indexed_layout.? });
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.indexed_layout.?, 0, 1, @ptrCast(&side.indexed_set), 0, null);
        const values = [2]i32{ 1, 0 };
        side.fb.CmdPushConstants(side.commands.?, side.indexed_layout.?, facet.SHADER_STAGE_FRAGMENT, 0, 8, &values);
        side.draw(clockwise_at, 6);
        side.end();
    }
    /// The shipped block reads at offsets that differ from pixel to pixel,
    /// over `indexed_set` and the geometry the shipped cases draw (since
    /// 1.35).
    fn lanes(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped lanes", .layout = side.indexed_layout.? });
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.indexed_layout.?, 0, 1, @ptrCast(&side.indexed_set), 0, null);
        side.draw(clockwise_at, 6);
        side.end();
    }
    /// The shipped stores: a pass whose program writes `written_set`'s
    /// storage buffer, its count and the rows the colour's red picks, and
    /// colours by its last, over the geometry the shipped cases draw; a
    /// barrier from the fragment shader's writes to its reads; and a pass
    /// over the first triangle whose program reads the rows and the count
    /// back into the colour. The buffer starts with a count of 0.25 and
    /// rows of 0.875, which a write that does not reach memory leaves to
    /// show (since 1.36).
    fn stores(side: *Side) Failure!void {
        const floats: [*]align(1) f32 = @ptrCast(side.written_bytes);
        @memset(floats[0..32], 0.875);
        @memcpy(floats[0..8], &[8]f32{ 0.25, 0, 0, 0, 0.75, 0.5, 1, 1 });
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped writes", .layout = side.indexed_layout.? });
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.indexed_layout.?, 0, 1, @ptrCast(&side.written_set), 0, null);
        side.draw(clockwise_at, 6);
        side.end();
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        side.fb.CmdPipelineBarrier(side.commands.?, facet.PIPELINE_STAGE_FRAGMENT_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&written), 0, null, 0, null);
        side.begin(.{ .load = true });
        try side.use(.{ .vertex = "as it is", .fragment = "shipped reads", .layout = side.indexed_layout.?, .load = true });
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.indexed_layout.?, 0, 1, @ptrCast(&side.written_set), 0, null);
        side.draw(clockwise_at, 3);
        side.end();
    }
    /// The shipped atomics: a pass whose program changes `counters_set`'s
    /// ten words through every atomic GLSL has, by each pixel over the
    /// geometry the shipped cases draw; a barrier from the fragment
    /// shader's writes to its reads; and a pass over the first triangle
    /// whose program packs the words into the colour. The words start
    /// where a signed minimum or maximum done unsigned, or the other way
    /// round, ends elsewhere, and the count is fine enough that a helper
    /// pixel's atomics would show (since 1.37).
    fn atomics(side: *Side) Failure!void {
        const initial: [*]align(1) u32 = @ptrCast(side.counters_bytes);
        @memcpy(initial[0..10], &[10]u32{ 0, 0, 0, @bitCast(@as(i32, -5)), 9, 0xff, 0, 0, 0xffffffff, 0 });
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped atomics", .layout = side.indexed_layout.? });
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.indexed_layout.?, 0, 1, @ptrCast(&side.counters_set), 0, null);
        side.draw(clockwise_at, 6);
        side.end();
        const changed = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        side.fb.CmdPipelineBarrier(side.commands.?, facet.PIPELINE_STAGE_FRAGMENT_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&changed), 0, null, 0, null);
        side.begin(.{ .load = true });
        try side.use(.{ .vertex = "as it is", .fragment = "shipped counted", .layout = side.indexed_layout.?, .load = true });
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.indexed_layout.?, 0, 1, @ptrCast(&side.counters_set), 0, null);
        side.draw(clockwise_at, 3);
        side.end();
    }
    /// Two textures in two sets, over the wide quad, so the second's
    /// mirroring shows where the first repeats (since 1.41).
    fn twoTextures(side: *Side) Failure!void {
        side.begin(.{});
        const sets = [2]?*facet.DescriptorSet{ side.sampler_set, side.second_set };
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.two_layout.?, 0, 2, @ptrCast(&sets), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "shipped two textures", .layout = side.two_layout.? });
        side.draw(wide_at, 6);
        side.end();
    }
    /// The shipped selection on a pushed float: the first triangle drawn
    /// with it under a half, which takes the true arm in every pixel, and
    /// the second with it over, which takes none (since 1.39).
    fn keptPushed(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped kept pushed", .layout = side.push_layout.? });
        const taken = [1]f32{0.25};
        side.fb.CmdPushConstants(side.commands.?, side.push_layout.?, facet.SHADER_STAGE_FRAGMENT, 16, 4, &taken);
        side.draw(clockwise_at, 3);
        const passed = [1]f32{0.75};
        side.fb.CmdPushConstants(side.commands.?, side.push_layout.?, facet.SHADER_STAGE_FRAGMENT, 16, 4, &passed);
        side.draw(counter_at, 3);
        side.end();
    }
    /// The vertices' colour times a pushed float, plus a pushed colour.
    fn tinted(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "as it is", .fragment = "shipped tinted", .layout = side.push_layout.? });
        const values = [5]f32{ 0.125, 0, 0.25, 0, 0.5 };
        side.fb.CmdPushConstants(side.commands.?, side.push_layout.?, facet.SHADER_STAGE_FRAGMENT, 0, 20, &values);
        side.draw(clockwise_at, 6);
        side.end();
    }
    /// The texture with half its checks dropped, in front of the far
    /// triangle and drawn first: the triangle shows where a pixel was
    /// dropped, and only there. A dropped pixel that wrote its depth
    /// all the same would hide it. By the shipped cut-out, through the
    /// combined image sampler, or by the fixed form (since 1.84).
    fn cutoutInFront(comptime fixed: bool) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{});
                if (fixed) {
                    side.texture(0);
                    try side.use(.{ .vertex = "texture", .fragment = "cutout", .test_depth = true, .write_depth = true });
                } else {
                    side.sampled();
                    try side.use(.{ .vertex = "texture", .fragment = "shipped cutout", .layout = side.sampler_layout.?, .test_depth = true, .write_depth = true });
                }
                side.draw(quad_at, 6);
                try side.use(.{ .test_depth = true, .write_depth = true });
                side.draw(far_at, 3);
                side.end();
            }
        }.run;
    }
    fn missing(side: *Side) Failure!void {
        side.begin(.{});
        try side.use(.{ .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The far and the near triangle, the depth tested, and glass blended
    /// over them, at four samples a pixel and with the pipelines' sample
    /// `mask` - all four where null - over `area` of the picture, all of it
    /// where null: resolved into the first picture as the pass ends, which
    /// keeps outside the area the clear of a pass before it (since 1.16).
    fn resolved(comptime area: ?[4]f32, comptime mask: ?u32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{ .depth = false });
                side.end();
                side.beginFour(true, area);
                try side.use(.{ .pass = side.resolving.?, .samples = 4, .sample_mask = mask, .test_depth = true, .write_depth = true });
                side.draw(far_at, 3);
                side.draw(near_at, 3);
                try side.use(.{ .pass = side.resolving.?, .samples = 4, .sample_mask = mask, .blend = true });
                side.draw(glass_at, 3);
                side.end();
            }
        }.run;
    }
    /// The far triangle, opaque, and the glass in front of it, its alpha
    /// 0.4, at four samples with alpha to coverage and no blending, through
    /// the shipped shader that hands the colour on, which the V3D compiles
    /// with its FTOC (since 1.17): resolved, a pixel of the glass is the
    /// average of the samples its alpha covered. Vulkan leaves which those
    /// are to the implementation - the cores dither them - so two pixels
    /// one sample apart are the same here, a sample being at most 51 steps
    /// of a channel of the glass over the blue.
    fn covered(side: *Side) Failure!void {
        side.begin(.{ .depth = false });
        side.end();
        side.beginFour(true, null);
        try side.use(.{ .vertex = "as it is", .fragment = "shipped smooth", .pass = side.resolving.?, .samples = 4, .test_depth = true, .write_depth = true, .alpha_to_coverage = true });
        side.draw(far_at, 3);
        side.draw(glass_at, 3);
        side.end();
    }
    /// The same over all of the picture in a pass that keeps its four
    /// samples, resolved into the first picture by CmdResolveImage after a
    /// barrier that says the colour was written (since 1.16).
    fn resolvedAfter(side: *Side) Failure!void {
        const fb = side.fb;
        side.beginFour(false, null);
        try side.use(.{ .pass = side.four_alone.?, .samples = 4, .test_depth = true, .write_depth = true });
        side.draw(far_at, 3);
        side.draw(near_at, 3);
        try side.use(.{ .pass = side.four_alone.?, .samples = 4, .blend = true });
        side.draw(glass_at, 3);
        side.end();
        const written = facet.ImageMemoryBarrier{
            .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE,
            .dst_access_mask = facet.ACCESS_TRANSFER_READ,
            .old_layout = .transfer_src_optimal,
            .new_layout = .transfer_src_optimal,
            .image = side.four.?,
            .subresource_range = .{ .aspect_mask = facet.IMAGE_ASPECT_COLOR },
        };
        fb.CmdPipelineBarrier(side.commands.?, facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT, facet.PIPELINE_STAGE_TRANSFER, 0, 0, null, 0, null, 1, @ptrCast(&written));
        const region = facet.ImageResolve{ .extent = .{ .width = side.width, .height = side.height, .depth = 1 } };
        fb.CmdResolveImage(side.commands.?, side.four.?, .transfer_src_optimal, side.pictures[0].?, .general, 1, @ptrCast(&region));
    }
    /// The far and the near triangle at four samples, samples 0 and 2 of
    /// them written, and the glass over them in samples 1 and 2, kept by
    /// `four_alone`, copied into the image of four that is sampled, and
    /// each of its samples fetched by glslc's `shipped_fetch_four` over
    /// the quad, a band at a time: the four apart wherever the triangles
    /// are, which the V3D fetches each of at its place in the pixel's
    /// quad (`compile.Lookup.fetch_sample`; since 1.73).
    fn fetchedFour(side: *Side) Failure!void {
        const fb = side.fb;
        side.beginFour(false, null);
        try side.use(.{ .pass = side.four_alone.?, .samples = 4, .sample_mask = 0x5, .test_depth = true, .write_depth = true });
        side.draw(far_at, 3);
        side.draw(near_at, 3);
        try side.use(.{ .pass = side.four_alone.?, .samples = 4, .sample_mask = 0x6, .blend = true });
        side.draw(glass_at, 3);
        side.end();
        const color = facet.ImageSubresourceRange{ .aspect_mask = facet.IMAGE_ASPECT_COLOR };
        const before = [2]facet.ImageMemoryBarrier{
            .{ .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE, .dst_access_mask = facet.ACCESS_TRANSFER_READ, .old_layout = .transfer_src_optimal, .new_layout = .transfer_src_optimal, .image = side.four.?, .subresource_range = color },
            .{ .dst_access_mask = facet.ACCESS_TRANSFER_WRITE, .old_layout = .undefined, .new_layout = .transfer_dst_optimal, .image = side.four_sampled.?, .subresource_range = color },
        };
        fb.CmdPipelineBarrier(side.commands.?, facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT, facet.PIPELINE_STAGE_TRANSFER, 0, 0, null, 0, null, before.len, &before);
        const whole = facet.ImageCopy{ .extent = .{ .width = side.width, .height = side.height } };
        fb.CmdCopyImage(side.commands.?, side.four.?, .transfer_src_optimal, side.four_sampled.?, .transfer_dst_optimal, 1, @ptrCast(&whole));
        const filled = facet.ImageMemoryBarrier{ .src_access_mask = facet.ACCESS_TRANSFER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ, .old_layout = .transfer_dst_optimal, .new_layout = .shader_read_only_optimal, .image = side.four_sampled.?, .subresource_range = color };
        fb.CmdPipelineBarrier(side.commands.?, facet.PIPELINE_STAGE_TRANSFER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 0, null, 0, null, 1, @ptrCast(&filled));
        side.begin(.{});
        fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.sampler_layout.?, 0, 1, @ptrCast(&side.four_sampled_set), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "shipped fetch four", .layout = side.sampler_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The clockwise quad and the glass over it drawn into level `level`
    /// of the image of `formats[f]` that is drawn into and sampled, in a
    /// pass that leaves it to be sampled, then that level sampled over the
    /// whole picture, its nearest texel: the V3D's frame stores the level
    /// where its TMU reads it, in the level's own tiling, with nothing
    /// copied between (docs/facet-vulkan10.md item 48's V3D half; since
    /// 1.74).
    fn drawnThenSampled(comptime f: usize, comptime level: u5) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                const fb = side.fb;
                const commands = side.commands.?;
                const size = side.levelSize(level);
                const begun_with = facet.ClearValue{ .color = .{ .float32 = .{ 0.3, 0.12, 0.05, 1 } } };
                fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.drawn_passes[f].?, .framebuffer = side.drawn_frames[f][level].?, .render_area = .{ .extent = .{ .width = size[0], .height = size[1] } }, .clear_value_count = 1, .clear_values = @ptrCast(&begun_with) }, .@"inline");
                side.state();
                side.setViewport(0, 0, @floatFromInt(size[0]), @floatFromInt(size[1]), 0, 1);
                const level_whole = facet.Rect2D{ .extent = .{ .width = size[0], .height = size[1] } };
                fb.CmdSetScissor(commands, 0, 1, @ptrCast(&level_whole));
                try side.use(.{ .pass = side.drawn_passes[f].? });
                side.draw(clockwise_at, 6);
                try side.use(.{ .pass = side.drawn_passes[f].?, .blend = true });
                side.draw(glass_at, 3);
                side.end();
                side.lookAtDrawn(side.drawn[f].?, side.drawn_sets[f][level].?);
                try side.use(.{ .vertex = "texture", .fragment = "shipped texture", .layout = side.sampler_layout.? });
                side.draw(quad_at, 6);
                side.end();
            }
        }.run;
    }
    /// The far and the near triangle at four samples, samples 0 and 2 of
    /// them written, and the glass over them in samples 1 and 2, drawn into
    /// the image of four that is sampled as well, then each of its samples
    /// fetched as `fetchedFour` fetches them from the copy it makes: here
    /// with no copy, the V3D's frame storing the four where its TMU fetches
    /// them (since 1.74).
    fn drawnFourFetched(side: *Side) Failure!void {
        const fb = side.fb;
        const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0.3, 0.12, 0.05, 1 } } }, .{ .depth_stencil = .{ .depth = 1 } } };
        fb.CmdBeginRenderPass(side.commands.?, &.{ .render_pass = side.four_drawn_pass.?, .framebuffer = side.four_drawn_frame.?, .render_area = side.areaOf(null), .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
        try side.use(.{ .pass = side.four_drawn_pass.?, .samples = 4, .sample_mask = 0x5, .test_depth = true, .write_depth = true });
        side.draw(far_at, 3);
        side.draw(near_at, 3);
        try side.use(.{ .pass = side.four_drawn_pass.?, .samples = 4, .sample_mask = 0x6, .blend = true });
        side.draw(glass_at, 3);
        side.end();
        side.lookAtDrawn(side.four_drawn.?, side.four_drawn_set.?);
        try side.use(.{ .vertex = "texture", .fragment = "shipped fetch four", .layout = side.sampler_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The first format's image that is drawn into and sampled, its level
    /// 0 cleared to a green, then the far and the near triangle and the
    /// glass at four samples resolved into it over `area` - in the V3D's
    /// tiles over the whole picture, and on its CPU after the pass over a
    /// part that is not of whole supertiles - and the level sampled over
    /// the whole picture: the resolve where the area is, the green
    /// elsewhere (since 1.74).
    fn resolvedThenSampled(comptime area: ?[4]f32) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                const fb = side.fb;
                const commands = side.commands.?;
                const level_0 = facet.ImageSubresourceRange{ .aspect_mask = facet.IMAGE_ASPECT_COLOR, .level_count = 1 };
                const unfilled = facet.ImageMemoryBarrier{ .dst_access_mask = facet.ACCESS_TRANSFER_WRITE, .old_layout = .undefined, .new_layout = .general, .image = side.drawn[0].?, .subresource_range = level_0 };
                fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_TOP_OF_PIPE, facet.PIPELINE_STAGE_TRANSFER, 0, 0, null, 0, null, 1, @ptrCast(&unfilled));
                const level_green = facet.ClearColorValue{ .float32 = .{ 0.1, 0.55, 0.2, 1 } };
                fb.CmdClearColorImage(commands, side.drawn[0].?, .general, &level_green, 1, @ptrCast(&level_0));
                const cleared = facet.ImageMemoryBarrier{ .src_access_mask = facet.ACCESS_TRANSFER_WRITE, .dst_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE, .old_layout = .general, .new_layout = .general, .image = side.drawn[0].?, .subresource_range = level_0 };
                fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_TRANSFER, facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT, 0, 0, null, 0, null, 1, @ptrCast(&cleared));
                const color = facet.ClearValue{ .color = .{ .float32 = .{ 0.3, 0.12, 0.05, 1 } } };
                const clears = [3]facet.ClearValue{ color, color, .{ .depth_stencil = .{ .depth = 1 } } };
                fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.drawn_resolving.?, .framebuffer = side.drawn_resolving_frame.?, .render_area = side.areaOf(area), .clear_value_count = 3, .clear_values = &clears }, .@"inline");
                side.state();
                try side.use(.{ .pass = side.drawn_resolving.?, .samples = 4, .test_depth = true, .write_depth = true });
                side.draw(far_at, 3);
                side.draw(near_at, 3);
                try side.use(.{ .pass = side.drawn_resolving.?, .samples = 4, .blend = true });
                side.draw(glass_at, 3);
                side.end();
                side.lookAtDrawn(side.drawn[0].?, side.drawn_sets[0][0].?);
                try side.use(.{ .vertex = "texture", .fragment = "shipped texture", .layout = side.sampler_layout.? });
                side.draw(quad_at, 6);
                side.end();
            }
        }.run;
    }
    /// The clockwise quad and the glass over it drawn into `input` in the
    /// first subpass, and the rectangle in the second, through glslc's
    /// subpassLoad of it at each pixel's own place, into the first
    /// picture: the V3D's first subpass is a frame of its own, which
    /// stores the image where its TMU fetches it though the pass does not
    /// keep it, and the second fetches it at FragCoord and the layer
    /// (docs/facet-vulkan10.md item 56; since 1.75).
    fn inputRead(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0.3, 0.12, 0.05, 1 } } }, .{ .color = .{ .float32 = .{ 0.05, 0.1, 0.3, 1 } } } };
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.input_pass.?, .framebuffer = side.input_frame.?, .render_area = side.areaOf(null), .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
        try side.use(.{ .pass = side.input_pass.? });
        side.draw(clockwise_at, 6);
        try side.use(.{ .pass = side.input_pass.?, .blend = true });
        side.draw(glass_at, 3);
        fb.CmdNextSubpass(commands, .@"inline");
        fb.CmdBindDescriptorSets(commands, .graphics, side.input_layout.?, 0, 1, @ptrCast(&side.input_set), 0, null);
        try side.use(.{ .pass = side.input_pass.?, .subpass = 1, .vertex = "shipped as it is", .fragment = "shipped subpass", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The same, but the first subpass reads `input` where it draws into
    /// it: the rectangle drawn over the clockwise quad and the glass
    /// through glslc's subpassLoad of the pixel under it, after a barrier
    /// by region; then the second reads it into the first picture, as in
    /// `inputRead`, over a clear of its own. The V3D reads the first out
    /// of the tile buffer, its render target 0 (docs/facet-vulkan10.md
    /// item 56, since facet 1.237), and fetches the second through the
    /// TMU; the cores give the function the tile's pixels (since 1.85).
    fn inputOwn(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        // A clear of its own: `inputRead` leaves its picture stored in
        // `input`, the quad and the glass over its clear, which a fetch
        // through the TMU would read instead of this pass's tile and
        // match all the same.
        const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0.08, 0.32, 0.16, 1 } } }, .{ .color = .{ .float32 = .{ 0.05, 0.1, 0.3, 1 } } } };
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.own_pass.?, .framebuffer = side.own_frame.?, .render_area = side.areaOf(null), .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
        try side.use(.{ .pass = side.own_pass.? });
        side.draw(clockwise_at, 6);
        try side.use(.{ .pass = side.own_pass.?, .blend = true });
        side.draw(glass_at, 3);
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE, .dst_access_mask = facet.ACCESS_INPUT_ATTACHMENT_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT, facet.PIPELINE_STAGE_FRAGMENT_SHADER, facet.DEPENDENCY_BY_REGION, 1, @ptrCast(&written), 0, null, 0, null);
        fb.CmdBindDescriptorSets(commands, .graphics, side.input_layout.?, 0, 1, @ptrCast(&side.own_set), 0, null);
        try side.use(.{ .pass = side.own_pass.?, .vertex = "shipped as it is", .fragment = "shipped subpass", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        fb.CmdNextSubpass(commands, .@"inline");
        try side.use(.{ .pass = side.own_pass.?, .subpass = 1, .vertex = "shipped as it is", .fragment = "shipped subpass", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// `inputRead` of four samples (since 1.86): the quad and the glass
    /// drawn at four samples into `four_input`, then read by the second
    /// subpass, of one, through glslc's subpassLoad of a subpassInputMS
    /// at the sample the two lowest bits of the pixel's x pick, so that
    /// each of the four is read across a row. The V3D fetches the
    /// sample's texel of the pixel's quad through the TMU, its level of 0
    /// written first (docs/facet-vulkan10.md item 56, facet 1.238); the
    /// cores read the sample's plane.
    fn inputFour(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0.28, 0.1, 0.22, 1 } } }, .{ .color = .{ .float32 = .{ 0.05, 0.1, 0.3, 1 } } } };
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.four_input_pass.?, .framebuffer = side.four_input_frame.?, .render_area = side.areaOf(null), .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
        try side.use(.{ .pass = side.four_input_pass.?, .samples = 4 });
        side.draw(clockwise_at, 6);
        try side.use(.{ .pass = side.four_input_pass.?, .samples = 4, .blend = true });
        side.draw(glass_at, 3);
        fb.CmdNextSubpass(commands, .@"inline");
        fb.CmdBindDescriptorSets(commands, .graphics, side.input_layout.?, 0, 1, @ptrCast(&side.four_input_set), 0, null);
        try side.use(.{ .pass = side.four_input_pass.?, .subpass = 1, .vertex = "shipped as it is", .fragment = "shipped subpass of four", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// `inputOwn` of four samples (since 1.86): the first subpass, of
    /// four, reads `four_input` where it draws into it, after a barrier
    /// by region, at the sample the pixel's x picks, and the second, of
    /// one, reads it the same way into the picture. The V3D reads the
    /// first out of the tile buffer a sample at a time, all four, and
    /// keeps the one picked; it fetches the second through the TMU. Over
    /// a clear of its own, so that a read of what `inputFour` left stored
    /// shows.
    fn inputFourOwn(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const clears = [2]facet.ClearValue{ .{ .color = .{ .float32 = .{ 0.12, 0.3, 0.26, 1 } } }, .{ .color = .{ .float32 = .{ 0.05, 0.1, 0.3, 1 } } } };
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.four_own_pass.?, .framebuffer = side.four_own_frame.?, .render_area = side.areaOf(null), .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
        try side.use(.{ .pass = side.four_own_pass.?, .samples = 4 });
        side.draw(clockwise_at, 6);
        try side.use(.{ .pass = side.four_own_pass.?, .samples = 4, .blend = true });
        side.draw(glass_at, 3);
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE, .dst_access_mask = facet.ACCESS_INPUT_ATTACHMENT_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT, facet.PIPELINE_STAGE_FRAGMENT_SHADER, facet.DEPENDENCY_BY_REGION, 1, @ptrCast(&written), 0, null, 0, null);
        fb.CmdBindDescriptorSets(commands, .graphics, side.input_layout.?, 0, 1, @ptrCast(&side.four_own_set), 0, null);
        try side.use(.{ .pass = side.four_own_pass.?, .samples = 4, .vertex = "shipped as it is", .fragment = "shipped subpass of four", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        fb.CmdNextSubpass(commands, .@"inline");
        try side.use(.{ .pass = side.four_own_pass.?, .subpass = 1, .vertex = "shipped as it is", .fragment = "shipped subpass of four", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// A D24_UNORM_S8_UINT's stencil marked in the first subpass and read
    /// in the second through glslc's subpassLoad of a usubpassInput at
    /// each pixel's own place, its bits the colour mixed three to one
    /// with the rectangle's (since 1.88): cleared
    /// to 2, the clockwise quad replaced by 5, the far triangle
    /// incremented and the near one's low four bits inverted, so that
    /// every region has a value of its own. The V3D's first subpass is a
    /// frame of its own, which stores the word, and the second fetches it
    /// through the TMU as R8G8B8A8_UINT, its red the stencil
    /// (docs/facet-vulkan10.md item 56; facet 1.240); the cores read the
    /// stencil plane.
    fn stencilInput(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const clears = [2]facet.ClearValue{ .{ .depth_stencil = .{ .depth = 1, .stencil = 2 } }, .{ .color = .{ .float32 = .{ 0.05, 0.1, 0.3, 1 } } } };
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.marks_pass.?, .framebuffer = side.marks_frame.?, .render_area = side.areaOf(null), .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
        const steps = [3]struct { first: u32, count: u32, op: facet.StencilOp, reference: u32, write_mask: u32 }{
            .{ .first = clockwise_at, .count = 6, .op = .replace, .reference = 5, .write_mask = 0xFF },
            .{ .first = far_at, .count = 3, .op = .increment_and_clamp, .reference = 0, .write_mask = 0xFF },
            .{ .first = near_at, .count = 3, .op = .invert, .reference = 0, .write_mask = 0x0F },
        };
        for (steps) |step| {
            const mark = facet.StencilOpState{ .pass_op = step.op, .compare_op = .always, .write_mask = step.write_mask, .reference = step.reference };
            try side.use(.{ .pass = side.marks_pass.?, .stencil_test = true, .front = mark, .back = mark, .mixing = .{ .color_write_mask = 0 } });
            side.draw(step.first, step.count);
        }
        fb.CmdNextSubpass(commands, .@"inline");
        fb.CmdBindDescriptorSets(commands, .graphics, side.input_layout.?, 0, 1, @ptrCast(&side.marks_set), 0, null);
        try side.use(.{ .pass = side.marks_pass.?, .subpass = 1, .vertex = "shipped as it is", .fragment = "shipped stencil input", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// A texture written by the compute function "stored", a group a
    /// texel, then drawn over the quad, nearest. On the V3D the function
    /// runs on the cores, which write each texel where its TMU reads it,
    /// and the dispatch sends what they wrote out of the CPU's caches
    /// before the frame samples it (docs/facet-vulkan10.md item 57;
    /// since 1.76).
    fn storedByFunction(side: *Side) Failure!void {
        try storedThenDrawn(side, side.stored_pipeline.?, side.stored_set.?, side.stored_sampled.?, .{ stored_side, stored_side });
    }
    /// The texels of "stored by a function" written by glslc's imageStore
    /// into an R8G8B8A8 storage image, an 8x8 workgroup at a time: on the
    /// V3D a program of its own, whose TMU writes each texel where it is
    /// sampled (docs/facet-vulkan10.md item 57 step 2; facet 1.218).
    fn shippedStored(side: *Side) Failure!void {
        const groups = stored_side / stored_group;
        try storedThenDrawn(side, side.rgba_stored_pipeline.?, side.rgba_stored_set.?, side.rgba_stored_sampled.?, .{ groups, groups });
    }
    /// The same colours written by glslc's imageStore as floats, into an
    /// image of halves and one of one float, read back by a second
    /// program's imageLoad and written again into one of four floats,
    /// which the draw samples: on the V3D, programs of its own whose TMU
    /// reads and writes each in the format's own bytes, and samples the
    /// last as RGBA32F, unfiltered as v3dv has it (docs/facet-vulkan10.md
    /// item 57; facet 1.241).
    /// Three textures of whole numbers drawn over the quad by glslc's
    /// program, two sampled through the nearest sampler and one fetched
    /// (since 1.90).
    /// An R32_UINT cleared to `whole_own_clear`, read where it is drawn
    /// into by glslc's subpassLoad, twice, each after a barrier by region,
    /// so that the second reads what the first drew; then the next subpass
    /// reads it into the picture. The V3D reads the first two out of the
    /// tile buffer, render target 0, a word a channel (docs/facet-vulkan10.md
    /// item 56, facet 1.243), and fetches the last through the TMU where
    /// the tiles stored it; the cores give the function the tile's numbers
    /// (since 1.91).
    fn shippedWholeOwn(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const clears = [2]facet.ClearValue{ .{ .color = .{ .uint32 = .{ whole_own_clear, 0, 0, 0 } } }, .{ .color = .{ .float32 = .{ 0.05, 0.1, 0.3, 1 } } } };
        fb.CmdBeginRenderPass(commands, &.{ .render_pass = side.whole_own_pass.?, .framebuffer = side.whole_own_frame.?, .render_area = side.areaOf(null), .clear_value_count = 2, .clear_values = &clears }, .@"inline");
        side.state();
        fb.CmdBindDescriptorSets(commands, .graphics, side.input_layout.?, 0, 1, @ptrCast(&side.whole_own_set), 0, null);
        try side.use(.{ .pass = side.whole_own_pass.?, .vertex = "shipped place", .fragment = "shipped whole own", .layout = side.input_layout.? });
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_COLOR_ATTACHMENT_WRITE, .dst_access_mask = facet.ACCESS_INPUT_ATTACHMENT_READ };
        for (0..2) |_| {
            fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT, facet.PIPELINE_STAGE_FRAGMENT_SHADER, facet.DEPENDENCY_BY_REGION, 1, @ptrCast(&written), 0, null, 0, null);
            side.draw(quad_at, 6);
        }
        fb.CmdNextSubpass(commands, .@"inline");
        try side.use(.{ .pass = side.whole_own_pass.?, .subpass = 1, .vertex = "shipped place", .fragment = "shipped whole shown", .layout = side.input_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The quad drawn by a vertex program that stores each vertex's
    /// floats at its vertex index, under a plain fragment program; then,
    /// after a barrier from the vertex stage's writes to the fragment
    /// stage's reads, a pass that paints from them. On the V3D the vertex
    /// program stores through the TMU in the binner's coordinate program
    /// and the renderer's vertex program (docs/facet-vulkan10.md item 57,
    /// facet 1.244); the cores' vertex function stores the same floats
    /// (since 1.92).
    fn shippedPlaced(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.placed_layout.?, 0, 1, @ptrCast(&side.placed_set), 0, null);
        try side.use(.{ .vertex = "shipped placed vertex", .fragment = "shipped plain", .layout = side.placed_layout.? });
        side.drawQuadFromZero();
        side.end();
        const placed = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_VERTEX_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&placed), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.placed_layout.?, 0, 1, @ptrCast(&side.placed_set), 0, null);
        try side.use(.{ .vertex = "shipped place", .fragment = "shipped placed shown", .layout = side.placed_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The quad drawn by the vertex program that stores, with a pipeline
    /// that rasterises nothing (`options`), into the six vec4s zeroed
    /// first; then the pass that paints from them, as "shipped placed"
    /// paints. On the V3D the draw is binned with neither face, so that
    /// the binner's coordinate program runs and stores (facet 1.245, as
    /// v3dv bins it, v3dvx_cmd_buffer.c:2127-2141); the cores run the
    /// vertex function and set nothing up, as llvmpipe's setup drops each
    /// primitive of a vertex it shaded (since 1.93). Where the stores
    /// are missing the picture is black.
    fn placedUnseen(side: *Side, options: Options) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        fb.CmdFillBuffer(commands, side.uniforms.?, placed_offset, placed_bytes, 0);
        const zeroed = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_TRANSFER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_WRITE };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_TRANSFER, facet.PIPELINE_STAGE_VERTEX_SHADER, 0, 1, @ptrCast(&zeroed), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.placed_layout.?, 0, 1, @ptrCast(&side.placed_set), 0, null);
        var unseen = options;
        unseen.vertex = "shipped placed vertex";
        unseen.fragment = "shipped plain";
        unseen.layout = side.placed_layout.?;
        try side.use(unseen);
        side.drawQuadFromZero();
        side.end();
        const placed = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_VERTEX_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&placed), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.placed_layout.?, 0, 1, @ptrCast(&side.placed_set), 0, null);
        try side.use(.{ .vertex = "shipped place", .fragment = "shipped placed shown", .layout = side.placed_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// Its rasterizer discarding, and no fragment stage, the one Vulkan
    /// allows beside that (since 1.93).
    fn shippedPlacedDiscarded(side: *Side) Failure!void {
        try placedUnseen(side, .{ .discard = true, .no_fragment = true });
    }
    /// Every face culled (since 1.93).
    fn shippedPlacedCulled(side: *Side) Failure!void {
        try placedUnseen(side, .{ .cull = facet.CULL_MODE_FRONT_AND_BACK });
    }
    /// A sample mask of none, which Vulkan applies after rasterisation:
    /// the pipeline draws, and its mask covers nothing (since 1.93).
    fn shippedPlacedMasked(side: *Side) Failure!void {
        try placedUnseen(side, .{ .sample_mask = 0 });
    }
    /// The quad drawn by glslc's vertex program that samples the first
    /// texture at each vertex, at its first level through the nearest
    /// sampler, and hands the texel on as the colour "shipped smooth"
    /// mixes: on the V3D the vertex program reads it through the TMU, in
    /// the renderer's vertex program (docs/facet-vulkan10.md item 57,
    /// facet 1.244); the cores sample it in the vertex function (since
    /// 1.95).
    fn shippedVertexTexture(side: *Side) Failure!void {
        side.begin(.{});
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.vertex_sampler_layout.?, 0, 1, @ptrCast(&side.vertex_sampler_set), 0, null);
        try side.use(.{ .vertex = "shipped vertex texture", .fragment = "shipped smooth", .layout = side.vertex_sampler_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// "shipped stored"'s texels written by its compute program, then the
    /// quad drawn as vertices 0 to 5 by glslc's vertex program that loads
    /// a texel of them at each vertex, the colour "shipped smooth" mixes,
    /// and stores one at its vertex index in the first row; then, after a
    /// barrier from the vertex stage's writes to the fragment stage's
    /// reads, the image drawn over the quad in the top left quarter,
    /// nearest, where the first row's six stored texels are a line at its
    /// top. On the V3D the vertex program loads and stores through the TMU
    /// (docs/facet-vulkan10.md item 57, facet 1.244); the cores do both in
    /// the vertex function (since 1.95).
    fn shippedVertexImage(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const groups = stored_side / stored_group;
        fb.CmdBindPipeline(commands, .compute, side.rgba_stored_pipeline.?);
        fb.CmdBindDescriptorSets(commands, .compute, side.stored_layout.?, 0, 1, @ptrCast(&side.rgba_stored_set), 0, null);
        fb.CmdDispatch(commands, groups, groups, 1);
        const computed = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ | facet.ACCESS_SHADER_WRITE };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COMPUTE_SHADER, facet.PIPELINE_STAGE_VERTEX_SHADER, 0, 1, @ptrCast(&computed), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.vertex_image_layout.?, 0, 1, @ptrCast(&side.vertex_image_set), 0, null);
        try side.use(.{ .vertex = "shipped vertex image", .fragment = "shipped smooth", .layout = side.vertex_image_layout.? });
        side.drawQuadFromZero();
        side.end();
        const vertex_written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_VERTEX_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&vertex_written), 0, null, 0, null);
        side.begin(.{ .load = true });
        const w: f32 = @floatFromInt(side.width);
        const h: f32 = @floatFromInt(side.height);
        side.setViewport(0, 0, w * 0.5, h * 0.5, 0, 1);
        fb.CmdBindDescriptorSets(commands, .graphics, side.layout.?, 0, 1, @ptrCast(&side.rgba_stored_sampled), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The three textures of "shipped whole numbers", each texel read
    /// and written back by glslc's compute program as a storage image of
    /// whole numbers, then drawn as "shipped whole numbers" draws them. On
    /// the V3D the program reads two words of halves of the first two,
    /// taken out by shifts, and four words of the third, and writes each
    /// packed as v3d71_nir_lower_image_store packs it (docs/facet-vulkan10.md
    /// item 57, facet 1.247); the cores read and write their numbers
    /// (since 1.96).
    fn shippedWholeStored(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const groups = whole_side / stored_group;
        fb.CmdBindPipeline(commands, .compute, side.whole_stored_pipeline.?);
        fb.CmdBindDescriptorSets(commands, .compute, side.whole_stored_layout.?, 0, 1, @ptrCast(&side.whole_stored_set), 0, null);
        fb.CmdDispatch(commands, groups, groups, 1);
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COMPUTE_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&written), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.whole_layout.?, 0, 1, @ptrCast(&side.whole_stored_sampled), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "shipped whole numbers", .layout = side.whole_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    /// Five images of StorageImageExtendedFormats, each texel read and
    /// written back by glslc's compute program as a storage image, then
    /// fetched by a fragment program of glslc's and mixed into a colour.
    /// On the V3D the program packs each as v3d71_nir_lower_image_store
    /// packs it, the R11fG11fB10f by V11FPACK (docs/facet-vulkan10.md
    /// item 57, facet 1.248); the cores read and write their numbers and
    /// floats (since 1.97).
    fn shippedExtendedStored(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const groups = whole_side / stored_group;
        fb.CmdBindPipeline(commands, .compute, side.extended_pipeline.?);
        fb.CmdBindDescriptorSets(commands, .compute, side.extended_layout.?, 0, 1, @ptrCast(&side.extended_set), 0, null);
        fb.CmdDispatch(commands, groups, groups, 1);
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COMPUTE_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&written), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.extended_sampled_layout.?, 0, 1, @ptrCast(&side.extended_sampled), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "shipped extended numbers", .layout = side.extended_sampled_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    fn shippedWholes(side: *Side) Failure!void {
        side.begin(.{});
        side.fb.CmdBindDescriptorSets(side.commands.?, .graphics, side.whole_layout.?, 0, 1, @ptrCast(&side.whole_set), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "shipped whole numbers", .layout = side.whole_layout.? });
        side.draw(quad_at, 6);
        side.end();
    }
    fn shippedFloatStored(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        const groups = stored_side / stored_group;
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdBindDescriptorSets(commands, .compute, side.float_layout.?, 0, 3, @ptrCast(&side.float_sets), 0, null);
        fb.CmdBindPipeline(commands, .compute, side.float_pipelines[0].?);
        fb.CmdDispatch(commands, groups, groups, 1);
        // The second program's loads after the first's writes.
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COMPUTE_SHADER, facet.PIPELINE_STAGE_COMPUTE_SHADER, 0, 1, @ptrCast(&written), 0, null, 0, null);
        fb.CmdBindPipeline(commands, .compute, side.float_pipelines[1].?);
        fb.CmdDispatch(commands, groups, groups, 1);
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COMPUTE_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&written), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.layout.?, 0, 1, @ptrCast(&side.float_sampled), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    /// The same texels written by a draw over the quad, glslc's
    /// imageStore in a fragment program at each pixel's place modulo 64,
    /// then drawn as "shipped stored" draws them: on the V3D the fragment
    /// program writes each texel through its TMU under the per-pixel mask,
    /// and the frame sends what it wrote out of the CPU's caches before
    /// the next samples it (docs/facet-vulkan10.md item 57 step 3; facet
    /// 1.219).
    fn shippedDrawnStored(side: *Side) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.stored_layout.?, 0, 1, @ptrCast(&side.rgba_stored_set), 0, null);
        try side.use(.{ .vertex = "shipped as it is", .fragment = "shipped drawn stored", .layout = side.stored_layout.? });
        side.draw(quad_at, 6);
        side.end();
        // The sample after the draw's writes, as Vulkan asks.
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_FRAGMENT_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&written), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.layout.?, 0, 1, @ptrCast(&side.rgba_stored_sampled), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    /// `pipeline` dispatched over `groups` with `set` bound, writing the
    /// storage image, and the quad drawn with the image sampled through
    /// `sampled`, nearest.
    fn storedThenDrawn(side: *Side, pipeline: *facet.Pipeline, set: *facet.DescriptorSet, sampled: *facet.DescriptorSet, groups: [2]u32) Failure!void {
        const fb = side.fb;
        const commands = side.commands.?;
        fb.CmdBindPipeline(commands, .compute, pipeline);
        fb.CmdBindDescriptorSets(commands, .compute, side.stored_layout.?, 0, 1, @ptrCast(&set), 0, null);
        fb.CmdDispatch(commands, groups[0], groups[1], 1);
        // The sample after the function's writes, as Vulkan asks.
        const written = facet.MemoryBarrier{ .src_access_mask = facet.ACCESS_SHADER_WRITE, .dst_access_mask = facet.ACCESS_SHADER_READ };
        fb.CmdPipelineBarrier(commands, facet.PIPELINE_STAGE_COMPUTE_SHADER, facet.PIPELINE_STAGE_FRAGMENT_SHADER, 0, 1, @ptrCast(&written), 0, null, 0, null);
        side.begin(.{});
        fb.CmdBindDescriptorSets(commands, .graphics, side.layout.?, 0, 1, @ptrCast(&sampled), 0, null);
        try side.use(.{ .vertex = "texture", .fragment = "nearest" });
        side.draw(quad_at, 6);
        side.end();
    }
    fn onTarget(comptime target: Target) *const fn (side: *Side) Failure!void {
        return &struct {
            fn run(side: *Side) Failure!void {
                side.begin(.{ .target = target });
                try side.use(.{ .target = target });
                side.draw(clockwise_at, 6);
                try side.use(.{ .target = target, .blend = true });
                side.draw(glass_at, 3);
                side.end();
            }
        }.run;
    }
};

const marks = facet.StencilOpState{ .pass_op = .replace, .compare_op = .always, .write_mask = 0xFF, .reference = 1 };
const counts = facet.StencilOpState{ .pass_op = .increment_and_clamp, .compare_op = .always, .write_mask = 0xFF };
const equal_1 = facet.StencilOpState{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 1 };

const cases = [_]Case{
    .{ .name = "clear", .run = &Cases.clear },
    .{ .name = "triangles", .run = &Cases.triangles },
    .{ .name = "strip", .run = &Cases.strip },
    .{ .name = "fan", .run = &Cases.fan },
    .{ .name = "restart", .run = &Cases.restart },
    .{ .name = "indices of 16 bits", .run = &Cases.indexed16 },
    .{ .name = "indices of 32 bits", .run = &Cases.indexed32 },
    .{ .name = "instances", .run = &Cases.instances },
    .{ .name = "cull back", .run = &Cases.cullBack },
    .{ .name = "cull front", .run = &Cases.cullFront },
    .{ .name = "cull back, front the other way", .run = &Cases.cullBackCounter },
    .{ .name = "depth, far first", .run = &Cases.depthLess },
    .{ .name = "depth, near first", .run = &Cases.depthNearFirst },
    .{ .name = "depth, greater", .run = &Cases.depthGreater },
    .{ .name = "depth, not written", .run = &Cases.depthNoWrite },
    .{ .name = "no depth attachment", .run = &Cases.noDepthAttachment },
    .{ .name = "blend", .run = &Cases.blend },
    .{ .name = "blend, added", .run = &Cases.blendAdded },
    .{ .name = "blend, multiplied", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .dst_color, .dst_color_blend_factor = .zero }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, one and one", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .one, .dst_color_blend_factor = .one, .src_alpha_blend_factor = .one, .dst_alpha_blend_factor = .one }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, the alpha kept", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .src_alpha, .dst_color_blend_factor = .one_minus_src_alpha, .src_alpha_blend_factor = .zero, .dst_alpha_blend_factor = .one }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, the alpha replaced", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .src_alpha, .dst_color_blend_factor = .one_minus_src_alpha, .src_alpha_blend_factor = .one, .dst_alpha_blend_factor = .zero }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, added, the alpha kept", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .src_alpha, .dst_color_blend_factor = .one, .src_alpha_blend_factor = .zero, .dst_alpha_blend_factor = .one }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, subtracted", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .one, .dst_color_blend_factor = .one, .color_blend_op = .subtract, .src_alpha_blend_factor = .zero, .dst_alpha_blend_factor = .one }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, subtracted the other way", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .one, .dst_color_blend_factor = .one, .color_blend_op = .reverse_subtract, .src_alpha_blend_factor = .zero, .dst_alpha_blend_factor = .one }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, the least", .run = Cases.mixed(.{ .blend_enable = true, .color_blend_op = .min, .alpha_blend_op = .min }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, the most", .run = Cases.mixed(.{ .blend_enable = true, .color_blend_op = .max, .alpha_blend_op = .max }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, by their colour", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .one_minus_dst_color, .dst_color_blend_factor = .src_color }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, by a constant", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .constant_color, .dst_color_blend_factor = .one_minus_constant_color, .src_alpha_blend_factor = .constant_alpha, .dst_alpha_blend_factor = .one_minus_constant_alpha }, .{ 0.25, 0.5, 0.75, 0.5 }) },
    .{ .name = "blend, saturated", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .src_alpha_saturate, .dst_color_blend_factor = .one }, .{ 0, 0, 0, 0 }) },
    .{ .name = "blend, constants set by a command", .run = &Cases.mixedDynamic },
    .{ .name = "blend, by their alpha", .run = &Cases.mixedByTheirAlpha },
    .{ .name = "written: red alone", .run = Cases.mixed(.{ .color_write_mask = facet.COLOR_COMPONENT_R }, .{ 0, 0, 0, 0 }) },
    .{ .name = "written: green and alpha", .run = Cases.mixed(.{ .color_write_mask = facet.COLOR_COMPONENT_G | facet.COLOR_COMPONENT_A }, .{ 0, 0, 0, 0 }) },
    .{ .name = "written: nothing", .run = Cases.mixed(.{ .color_write_mask = 0 }, .{ 0, 0, 0, 0 }) },
    .{ .name = "written: blue, blended", .run = Cases.mixed(.{ .blend_enable = true, .src_color_blend_factor = .src_alpha, .dst_color_blend_factor = .one_minus_src_alpha, .color_write_mask = facet.COLOR_COMPONENT_B }, .{ 0, 0, 0, 0 }) },
    .{ .name = "lines", .run = Cases.drawnAs(.{ .topology = .line_list }, clockwise_at, 6) },
    .{ .name = "line strip", .run = Cases.drawnAs(.{ .topology = .line_strip }, strip_at, 5) },
    .{ .name = "lines, wide", .run = Cases.drawnAs(.{ .topology = .line_list, .line_width = 5 }, clockwise_at, 6) },
    .{ .name = "points", .run = Cases.drawnAs(.{ .topology = .point_list }, clockwise_at, 22) },
    .{ .name = "triangles as edges", .run = Cases.drawnAs(.{ .polygon_mode = .line }, clockwise_at, 6) },
    .{ .name = "triangles as corners", .run = Cases.drawnAs(.{ .polygon_mode = .point }, clockwise_at, 6) },
    .{ .name = "triangles as edges, culled", .run = Cases.drawnAs(.{ .polygon_mode = .line, .cull = facet.CULL_MODE_BACK, .winding = .clockwise }, clockwise_at, 6) },
    .{ .name = "a line behind the eye", .run = Cases.drawnAs(.{ .topology = .line_strip }, behind_at, 3) },
    .{ .name = "stencil: where marked", .run = Cases.stencilSteps(.with_depth, 0, &.{.{ .first = far_at, .count = 3, .front = marks }}, equal_1) },
    .{ .name = "stencil: where not marked", .run = Cases.stencilSteps(.with_depth, 0, &.{.{ .first = far_at, .count = 3, .front = marks }}, .{ .compare_op = .not_equal, .compare_mask = 0xFF, .reference = 1 }) },
    .{ .name = "stencil: its attachment alone", .run = Cases.stencilSteps(.alone, 0, &.{.{ .first = far_at, .count = 3, .front = marks }}, equal_1) },
    .{ .name = "stencil: cleared to something", .run = Cases.stencilSteps(.with_depth, 3, &.{.{ .first = far_at, .count = 3, .front = .{ .pass_op = .decrement_and_clamp, .compare_op = .always, .write_mask = 0xFF } }}, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 3 }) },
    .{ .name = "stencil: counted", .run = Cases.stencilSteps(.with_depth, 0, &.{ .{ .first = far_at, .count = 3, .front = counts }, .{ .first = near_at, .count = 3, .front = counts }, .{ .first = glass_at, .count = 3, .front = counts } }, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 2 }) },
    .{ .name = "stencil: wrapped", .run = Cases.stencilSteps(.with_depth, 255, &.{.{ .first = far_at, .count = 3, .front = .{ .pass_op = .increment_and_wrap, .compare_op = .always, .write_mask = 0xFF } }}, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 0 }) },
    .{ .name = "stencil: stopped at the top", .run = Cases.stencilSteps(.with_depth, 255, &.{.{ .first = far_at, .count = 3, .front = .{ .pass_op = .increment_and_clamp, .compare_op = .always, .write_mask = 0xFF } }}, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 255 }) },
    .{ .name = "stencil: wrapped downwards", .run = Cases.stencilSteps(.with_depth, 0, &.{.{ .first = far_at, .count = 3, .front = .{ .pass_op = .decrement_and_wrap, .compare_op = .always, .write_mask = 0xFF } }}, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 255 }) },
    .{ .name = "stencil: inverted", .run = Cases.stencilSteps(.with_depth, 0x0F, &.{.{ .first = far_at, .count = 3, .front = .{ .pass_op = .invert, .compare_op = .always, .write_mask = 0xFF } }}, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 0xF0 }) },
    .{ .name = "stencil: zeroed", .run = Cases.stencilSteps(.with_depth, 5, &.{.{ .first = far_at, .count = 3, .front = .{ .pass_op = .zero, .compare_op = .always, .write_mask = 0xFF } }}, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 0 }) },
    .{ .name = "stencil: masks", .run = Cases.stencilSteps(.with_depth, 0xA0, &.{.{ .first = far_at, .count = 3, .front = .{ .pass_op = .replace, .compare_op = .always, .write_mask = 0x0F, .reference = 0xFB } }}, .{ .compare_op = .equal, .compare_mask = 0x0F, .reference = 0x0B }) },
    .{ .name = "stencil: a test that fails", .run = Cases.stencilSteps(.with_depth, 2, &.{.{ .first = far_at, .count = 3, .front = .{ .fail_op = .replace, .compare_op = .never, .write_mask = 0xFF, .reference = 1 } }}, equal_1) },
    .{ .name = "stencil: less than kept", .run = Cases.stencilSteps(.with_depth, 2, &.{.{ .first = far_at, .count = 3, .front = marks }}, .{ .compare_op = .less, .compare_mask = 0xFF, .reference = 1 }) },
    .{ .name = "stencil: front and back apart", .run = Cases.stencilSteps(.with_depth, 0, &.{.{ .first = clockwise_at, .count = 6, .front = marks, .back = .{ .pass_op = .replace, .compare_op = .always, .write_mask = 0xFF, .reference = 2 } }}, .{ .compare_op = .equal, .compare_mask = 0xFF, .reference = 2 }) },
    .{ .name = "stencil: where the depth fails", .run = Cases.stencilSteps(.with_depth, 0, &.{ .{ .first = near_at, .count = 3, .front = .{ .compare_op = .always }, .test_depth = true, .write_depth = true }, .{ .first = far_at, .count = 3, .front = .{ .depth_fail_op = .replace, .compare_op = .always, .write_mask = 0xFF, .reference = 1 }, .test_depth = true } }, equal_1) },
    .{ .name = "stencil: drawn in colour as it marks", .run = Cases.stencilSteps(.with_depth, 0, &.{.{ .first = far_at, .count = 3, .front = marks, .shows = true }}, .{ .compare_op = .not_equal, .compare_mask = 0xFF, .reference = 1 }) },
    .{ .name = "stencil: lines mark", .run = Cases.stencilSteps(.with_depth, 0, &.{.{ .first = clockwise_at, .count = 6, .topology = .line_list, .front = marks, .back = .{ .compare_op = .never } }}, equal_1) },
    .{ .name = "stencil: set by commands", .run = &Cases.stencilByCommands },
    .{ .name = "copied: picture to picture", .target = .rgba, .run = &Cases.copied },
    .{ .name = "copied: levels of a texture", .run = &Cases.copiedTexture },
    .{ .name = "copied: to a buffer and back", .target = .rgba, .run = &Cases.readBack },
    .{ .name = "blit: nearest", .run = Cases.blitted(.nearest, false, .bgra) },
    .{ .name = "blit: linear", .run = Cases.blitted(.linear, false, .bgra) },
    .{ .name = "blit: turned round", .run = Cases.blitted(.nearest, true, .bgra) },
    .{ .name = "blit: into rgba", .target = .rgba, .run = Cases.blitted(.linear, false, .rgba) },
    .{ .name = "blit: into 565", .target = .rgb565, .run = Cases.blitted(.nearest, true, .rgb565) },
    .{ .name = "blit: from a texture", .run = &Cases.blittedTexture },
    .{ .name = "cleared in the pass: colour", .run = Cases.clearOf(facet.IMAGE_ASPECT_COLOR) },
    .{ .name = "cleared in the pass: depth", .run = Cases.clearOf(facet.IMAGE_ASPECT_DEPTH) },
    .{ .name = "cleared in the pass: stencil", .run = Cases.clearOf(facet.IMAGE_ASPECT_STENCIL) },
    .{ .name = "scissor", .run = &Cases.scissor },
    .{ .name = "viewport", .run = &Cases.viewport },
    .{ .name = "depth range", .run = &Cases.depthRange },
    .{ .name = "a corner behind the eye", .run = &Cases.behind },
    .{ .name = "part cleared", .run = &Cases.areaClear },
    .{ .name = "part cleared, drawn with depth", .run = &Cases.areaClearDraw },
    .{ .name = "part kept, drawn with depth", .run = &Cases.areaKeep },
    .{ .name = "all kept, drawn with depth", .run = &Cases.wholeKeep },
    .{ .name = "part cleared, texture and colour with depth", .run = &Cases.areaTexture },
    .{ .name = "part cleared, one colour", .run = &Cases.areaColorOnly },
    .{ .name = "part cleared, one with depth", .run = &Cases.areaColorDepth },
    .{ .name = "part cleared, texture alone", .run = &Cases.areaTextureOnly },
    .{ .name = "all kept, texture", .run = &Cases.keptTexture },
    .{ .name = "part kept, texture", .run = &Cases.partKeptTexture },
    .{ .name = "under: cleared, all", .run = Cases.underTexture(false, false, false) },
    .{ .name = "under: cleared, all, depth", .run = Cases.underTexture(false, false, true) },
    .{ .name = "under: kept, all", .run = Cases.underTexture(true, false, false) },
    .{ .name = "under: kept, all, depth", .run = Cases.underTexture(true, false, true) },
    .{ .name = "under: kept, part", .run = Cases.underTexture(true, true, false) },
    .{ .name = "under: kept, part, depth", .run = Cases.underTexture(true, true, true) },
    .{ .name = "texture bilinear", .run = Cases.textured("texture", 0, quad_at) },
    .{ .name = "texture nearest", .run = Cases.textured("nearest", 0, quad_at) },
    .{ .name = "texture repeated", .run = Cases.textured("nearest", 0, wide_at) },
    .{ .name = "texture clamped", .run = Cases.textured("clamp", 0, wide_at) },
    .{ .name = "texture in rgba", .run = Cases.textured("nearest", 1, quad_at) },
    .{ .name = "texture in 565", .run = Cases.textured("nearest 565", 2, quad_at) },
    .{ .name = "texture times colour", .run = &Cases.modulate },
    .{ .name = "shipped colour", .run = Cases.shipped("as it is", "shipped smooth", false, clockwise_at) },
    .{ .name = "shipped flat", .run = Cases.shipped("place", "shipped flat", false, clockwise_at) },
    .{ .name = "shipped dimmed", .run = Cases.shipped("dimmed", "shipped dimmed", false, clockwise_at) },
    .{ .name = "shipped texture", .run = Cases.shipped("texture", "shipped texture", true, quad_at) },
    .{ .name = "shipped texture times colour", .run = Cases.shipped("modulate as it is", "shipped modulated", true, quad_at) },
    .{ .name = "shipped push, pushed again", .run = Cases.pushed },
    .{ .name = "shipped push times colour", .run = Cases.tinted },
    .{ .name = "shipped cutout", .run = Cases.shipped("texture", "shipped cutout", true, quad_at) },
    .{ .name = "shipped cutout the other way", .run = Cases.shipped("texture", "shipped cutout other", true, quad_at) },
    .{ .name = "shipped cutout in front", .run = Cases.cutoutInFront(false) },
    // The fixed cut-out, which the V3D draws since facet 1.236 (since
    // 1.84).
    .{ .name = "cutout", .run = Cases.textured("cutout", 0, quad_at) },
    .{ .name = "cutout in front", .run = Cases.cutoutInFront(true) },
    .{ .name = "shipped float arithmetic", .run = Cases.shipped("as it is", "shipped arithmetic", false, clockwise_at) },
    .{ .name = "shipped GLSL.std.450 calls", .run = Cases.shipped("as it is", "shipped called", false, clockwise_at) },
    .{ .name = "shipped chosen floats", .run = Cases.shipped("as it is", "shipped chosen", false, clockwise_at) },
    .{ .name = "shipped selections", .run = Cases.shipped("as it is", "shipped branched", false, clockwise_at) },
    .{ .name = "shipped variables", .run = Cases.shipped("as it is", "shipped unoptimized", false, clockwise_at) },
    .{ .name = "shipped nested selections", .run = Cases.shipped("as it is", "shipped nested", false, clockwise_at) },
    .{ .name = "shipped && and ||", .run = Cases.shipped("as it is", "shipped bools", false, clockwise_at) },
    .{ .name = "shipped selects of selects", .run = Cases.shipped("as it is", "shipped nests", false, clockwise_at) },
    .{ .name = "shipped selects joined", .run = Cases.shipped("as it is", "shipped joined", false, clockwise_at) },
    .{ .name = "shipped collapsed selections", .run = Cases.shipped("as it is", "shipped collapsed", false, clockwise_at) },
    .{ .name = "shipped nested discard", .run = Cases.shipped("as it is", "shipped nested discard", false, clockwise_at) },
    .{ .name = "shipped uniform buffers", .run = Cases.uniformed },
    .{ .name = "shipped uniform arrays", .run = Cases.uniformedBy("shipped uniform nested") },
    .{ .name = "shipped uniform matrix", .run = Cases.uniformedBy("shipped uniform matrix") },
    .{ .name = "shipped uniform matrices", .run = Cases.uniformedBy("shipped uniform matrices") },
    .{ .name = "shipped constant matrix", .run = Cases.shipped("as it is", "shipped constant matrix", false, clockwise_at) },
    .{ .name = "shipped vertex shader", .run = Cases.shipped("shipped as it is", "shipped smooth", false, clockwise_at) },
    .{ .name = "shipped storage buffer", .run = Cases.stored },
    .{ .name = "shipped integers", .run = Cases.integered },
    .{ .name = "shipped indexed", .run = Cases.indexed },
    .{ .name = "shipped lanes", .run = Cases.lanes },
    .{ .name = "shipped stores", .run = Cases.stores },
    .{ .name = "shipped atomics", .run = Cases.atomics },
    .{ .name = "shipped kept branches", .run = Cases.shipped("as it is", "shipped kept", false, clockwise_at) },
    .{ .name = "shipped kept uniform branches", .run = Cases.keptPushed },
    .{ .name = "shipped loop", .run = Cases.shipped("as it is", "shipped looped", false, clockwise_at) },
    .{ .name = "shipped do-while loop", .run = Cases.shipped("as it is", "shipped until", false, clockwise_at) },
    .{ .name = "shipped float loop", .run = Cases.shipped("as it is", "shipped stepped", false, clockwise_at) },
    .{ .name = "shipped two textures", .run = Cases.twoTextures },
    .{ .name = "shipped four samples", .run = Cases.shipped("texture", "shipped four samples", true, quad_at) },
    .{ .name = "shipped twice", .run = Cases.shipped("texture", "shipped twice", true, quad_at) },
    .{ .name = "shipped scratch", .run = Cases.shipped("as it is", "shipped scratch", false, clockwise_at) },
    .{ .name = "shipped trees", .run = Cases.shipped("as it is", "shipped trees", false, clockwise_at) },
    .{ .name = "shipped division", .run = Cases.shipped("as it is", "shipped division", false, clockwise_at) },
    .{ .name = "shipped modulus", .run = Cases.shipped("as it is", "shipped modulus", false, clockwise_at) },
    .{ .name = "shipped constant division", .run = Cases.shipped("as it is", "shipped constant division", false, clockwise_at) },
    .{ .name = "shipped constant remainder", .run = Cases.shipped("as it is", "shipped constant remainder", false, clockwise_at) },
    .{ .name = "shipped constant signed", .run = Cases.shipped("as it is", "shipped constant signed", false, clockwise_at) },
    .{ .name = "shipped constant modulus", .run = Cases.shipped("as it is", "shipped constant modulus", false, clockwise_at) },
    .{ .name = "shipped many divisions", .run = Cases.shipped("as it is", "shipped many divisions", false, clockwise_at) },
    .{ .name = "shipped many moduli", .run = Cases.shipped("as it is", "shipped many moduli", false, clockwise_at) },
    .{ .name = "shipped inverse trigonometry", .run = Cases.shipped("as it is", "shipped inverse trig", false, clockwise_at) },
    .{ .name = "shipped hyperbolic functions", .run = Cases.shipped("as it is", "shipped hyperbolic", false, clockwise_at) },
    .{ .name = "shipped cross, reflect and refract", .run = Cases.shipped("as it is", "shipped geometry", false, clockwise_at) },
    .{ .name = "shipped bit finds", .run = Cases.shipped("as it is", "shipped bit finds", false, clockwise_at) },
    .{ .name = "shipped modf, frexp and ldexp", .run = Cases.shipped("as it is", "shipped modf and frexp", false, clockwise_at) },
    .{ .name = "shipped packing in bytes", .run = Cases.shipped("as it is", "shipped packing in bytes", false, clockwise_at) },
    .{ .name = "shipped packing in halves", .run = Cases.shipped("as it is", "shipped packing in halves", false, clockwise_at) },
    .{ .name = "shipped packing of halves", .run = Cases.shipped("as it is", "shipped half packing", false, clockwise_at) },
    .{ .name = "shipped matrix inverse", .run = Cases.shipped("as it is", "shipped matrix inverse", false, clockwise_at) },
    .{ .name = "shipped determinant of a mat4", .run = Cases.shipped("as it is", "shipped determinant of a mat4", false, clockwise_at) },
    .{ .name = "shipped bit operations", .run = Cases.shipped("as it is", "shipped bits", false, clockwise_at) },
    .{ .name = "shipped flat varying", .run = Cases.shipped("shipped flat vertex", "shipped flat colour", false, clockwise_at) },
    .{ .name = "shipped flat integer", .run = Cases.shipped("shipped flat integer vertex", "shipped flat integer", false, clockwise_at) },
    .{ .name = "shipped noperspective", .run = Cases.shipped("shipped noperspective vertex", "shipped noperspective", false, clockwise_at) },
    .{ .name = "shipped many ids", .run = Cases.shipped("as it is", "shipped many ids", false, clockwise_at) },
    .{ .name = "shipped vertex and instance index", .run = Cases.numbered("shipped vertex index") },
    .{ .name = "shipped index place", .run = Cases.numbered("shipped index place") },
    .{ .name = "shipped point size", .run = Cases.shipped("shipped point size", "shipped smooth", false, clockwise_at) },
    .{ .name = "shipped point one", .run = Cases.shipped("shipped point one", "shipped smooth", false, clockwise_at) },
} ++ throughCases() ++ [_]Case{
    .{ .name = "no texture", .run = &Cases.missing },
    .{ .name = "drawn in rgba", .target = .rgba, .run = Cases.onTarget(.rgba) },
    .{ .name = "drawn in 565", .target = .rgb565, .run = Cases.onTarget(.rgb565) },
    .{ .name = "mixed by their alpha in rgba", .target = .rgba, .run = Cases.onTargetMixed(.rgba) },
    .{ .name = "mixed by their alpha in 565", .target = .rgb565, .run = Cases.onTargetMixed(.rgb565) },
    // 1.87: a texel's fractions, which tell a texel read as 32-bit floats
    // from one read as half-floats: the V3D reads it as v3dv does, of 32
    // bits where the sampler is not mediump, since facet 1.239. Before
    // the texture is blitted into, whose texels the two devices' linear
    // filters may make a level apart, and the fractions 61 levels.
    .{ .name = "shipped fine texel", .run = Cases.shipped("texture", "shipped fine texel", true, quad_at) },
    .{ .name = "shipped fine texel mediump", .run = Cases.shipped("texture", "shipped fine texel mediump", true, quad_at) },
    .{ .name = "blit: into a texture, then drawn", .run = &Cases.intoTexture },
    .{ .name = "indirect: two draws", .run = &Cases.indirect },
    .{ .name = "indirect: indexed, instanced", .run = &Cases.indirectIndexed },
    .{ .name = "secondary: in a pass", .run = &Cases.inSecondary },
    .{ .name = "secondary: with its own passes", .run = &Cases.wholeSecondary },
    .{ .name = "compute: writes vertices", .run = &Cases.computedVertices },
    .{ .name = "compute: writes a draw's numbers", .run = &Cases.computedNumbers },
    .{ .name = "shipped compute: writes vertices", .run = &Cases.shippedVertices },
    .{ .name = "shipped compute: writes a draw's numbers", .run = &Cases.shippedNumbers },
    .{ .name = "shipped compute: shared memory and barriers", .run = &Cases.shippedShared },
    .{ .name = "shipped compute: reads a buffer at each invocation's id", .run = &Cases.shippedReadonly },
    .{ .name = "shipped compute: kept branches, under the mask and uniform", .run = &Cases.shippedBranches },
    .{ .name = "shipped vertex branches", .run = Cases.numbered("shipped vertex branch") },
    .{ .name = "shipped outputs in arms", .run = Cases.shipped("as it is", "shipped outputs", false, clockwise_at) },
    .{ .name = "shipped vertex outputs in arms", .run = Cases.numbered("shipped vertex outputs") },
    .{ .name = "shipped nested kept branches", .run = Cases.shipped("as it is", "shipped nested kept", false, clockwise_at) },
    .{ .name = "shipped bcsels in a kept arm", .run = Cases.shipped("as it is", "shipped selects kept", false, clockwise_at) },
    .{ .name = "shipped collapsed kept branch", .run = Cases.shipped("as it is", "shipped collapsed kept", false, clockwise_at) },
    .{ .name = "patches: triangles, even", .run = Cases.tessellated(.{ .patch_points = 3 }, 0, 3) },
    .{ .name = "patches: triangles, uneven", .run = Cases.tessellated(.{ .patch_points = 3, .control = "uneven" }, 0, 6) },
    .{ .name = "patches: triangles, edges", .run = Cases.tessellated(.{ .patch_points = 3, .control = "uneven", .polygon_mode = .line }, 0, 3) },
    .{ .name = "patches: triangles, culled", .run = Cases.tessellated(.{ .patch_points = 3, .cull = facet.CULL_MODE_BACK }, 0, 6) },
    .{ .name = "patches: triangles, culled the other way", .run = Cases.tessellated(.{ .patch_points = 3, .evaluation = "triangles other way", .cull = facet.CULL_MODE_BACK }, 0, 6) },
    .{ .name = "patches: quads, even", .run = Cases.tessellated(.{ .patch_points = 4, .evaluation = "quads" }, quad_at, 4) },
    .{ .name = "patches: quads, uneven", .run = Cases.tessellated(.{ .patch_points = 4, .evaluation = "quads", .control = "uneven", .polygon_mode = .line }, quad_at, 4) },
    .{ .name = "patches: isolines", .run = Cases.tessellated(.{ .patch_points = 4, .evaluation = "isolines", .control = "lines", .line_width = 3 }, quad_at, 4) },
    .{ .name = "array, layer 0", .run = Cases.layer(.array, "array", "array", 0) },
    .{ .name = "array, layer 1", .run = Cases.layer(.array, "array", "array", 1) },
    .{ .name = "array, layer 3", .run = Cases.layer(.array, "array", "array", 3) },
    .{ .name = "array, past the last", .run = Cases.layer(.array, "array", "array", 7) },
    .{ .name = "array, filtered", .run = Cases.layer(.array, "array", "array bilinear", 2) },
    .{ .name = "array, small", .run = Cases.layer(.array, "small array", "array", 2) },
    .{ .name = "array, a layer as a texture", .run = Cases.layerAs2d(.array_layer, false) },
    .{ .name = "array, a layer copied", .run = &Cases.copiedLayer },
    .{ .name = "array, a layer blitted", .run = &Cases.blittedLayer },
    .{ .name = "cube, +x", .run = Cases.layer(.cube, "cube", "cube", 0) },
    .{ .name = "cube, -x", .run = Cases.layer(.cube, "cube", "cube", 1) },
    .{ .name = "cube, +y", .run = Cases.layer(.cube, "cube", "cube", 2) },
    .{ .name = "cube, -y", .run = Cases.layer(.cube, "cube", "cube", 3) },
    .{ .name = "cube, +z", .run = Cases.layer(.cube, "cube", "cube", 4) },
    .{ .name = "cube, -z", .run = Cases.layer(.cube, "cube", "cube", 5) },
    .{ .name = "cube, across an edge", .run = Cases.layer(.cube, "cube", "cube", 6) },
    .{ .name = "cube, filtered", .run = Cases.layer(.cube, "cube", "cube bilinear", 4) },
    .{ .name = "cubes, the first's +z", .run = Cases.layer(.cubes, "cubes", "cubes", 4) },
    .{ .name = "cubes, the second's -x", .run = Cases.layer(.cubes, "cubes", "cubes", 7 + 1) },
    .{ .name = "cubes, the second's +z", .run = Cases.layer(.cubes, "cubes", "cubes", 7 + 4) },
    .{ .name = "cubes, the second's across an edge", .run = Cases.layer(.cubes, "cubes", "cubes", 7 + 6) },
    .{ .name = "cubes, past the last", .run = Cases.layer(.cubes, "cubes", "cubes", 14 + 4) },
    .{ .name = "cubes, filtered", .run = Cases.layer(.cubes, "cubes", "cubes bilinear", 7 + 4) },
    .{ .name = "3D, slice 0", .run = Cases.layer(.volume, "volume", "volume", 0) },
    .{ .name = "3D, slice 3", .run = Cases.layer(.volume, "volume", "volume", 3) },
    .{ .name = "3D, slice 7", .run = Cases.layer(.volume, "volume", "volume", 7) },
    .{ .name = "3D, across", .run = Cases.layer(.volume, "volume", "volume", volume_depth) },
    .{ .name = "3D, filtered", .run = Cases.layer(.volume, "volume", "volume bilinear", volume_depth) },
    .{ .name = "BC1", .run = Cases.layerAs2d(.bc1, false) },
    .{ .name = "BC1, with clear texels", .run = Cases.layerAs2d(.bc1_clear, true) },
    .{ .name = "BC2", .run = Cases.layerAs2d(.bc2, true) },
    .{ .name = "BC3", .run = Cases.layerAs2d(.bc3, true) },
    .{ .name = "half-floats", .run = Cases.layerAs2d(.half, false) },
    .{ .name = "floats", .run = Cases.layerAs2d(.float, false) },
    .{ .name = "packed floats", .run = Cases.layerAs2d(.packed_float, false) },
    .{ .name = "shared exponent", .run = Cases.layerAs2d(.shared_exponent, false) },
    .{ .name = "subpasses, first picture", .run = &Cases.subpasses },
    .{ .name = "subpasses, second picture", .target = .rgba, .run = &Cases.subpasses },
    .{ .name = "two attachments, first", .run = &Cases.twoColors },
    .{ .name = "two attachments, second", .target = .rgba, .run = &Cases.twoColors },
    .{ .name = "shipped two colours, first", .run = &Cases.twoShipped },
    .{ .name = "shipped two colours, second", .target = .rgba, .run = &Cases.twoShipped },
    .{ .name = "shadow map, less than a half", .run = Cases.shadowed(false, 0, "whole at a half", "shadow") },
    .{ .name = "shadow map, greater than 0.6", .run = Cases.shadowed(false, 1, "whole at 0.6", "shadow") },
    .{ .name = "shadow map, a slope less than a half", .run = Cases.shadowed(true, 0, "whole at a half", "shadow") },
    // The same through a generated shader, which the V3D compiles
    // (since 1.15).
    .{ .name = "shadow map, generated, less than a half", .run = Cases.shadowed(false, 0, "whole at a half", "shipped shadow") },
    .{ .name = "shadow map, generated, greater than 0.6", .run = Cases.shadowed(false, 1, "whole at 0.6", "shipped shadow") },
    .{ .name = "shadow map, generated, a slope less than a half", .run = Cases.shadowed(true, 0, "whole at a half", "shipped shadow") },
    // Four samples a pixel (since 1.16), which the V3D draws since facet
    // 1.148: resolved in its tiles over all of the picture or over a part
    // of whole supertiles - at 640 wide, a quarter is five tiles of 32 -
    // and on the CPU after the pass over any other.
    .{ .name = "four samples, resolved in the pass", .run = Cases.resolved(null, null) },
    .{ .name = "four samples, resolved over a part to the edges", .run = Cases.resolved(.{ 0.25, 0, 1, 1 }, null) },
    .{ .name = "four samples, resolved over a part", .run = Cases.resolved(.{ 0.1, 0.15, 0.7, 0.8 }, null) },
    .{ .name = "four samples, two of them written", .run = Cases.resolved(null, 0x5) },
    .{ .name = "four samples, resolved by CmdResolveImage", .run = &Cases.resolvedAfter },
    // 1.73: each sample of an image of four fetched in a shader.
    .{ .name = "shipped fetch of four samples", .run = &Cases.fetchedFour },
    // 1.74: an image drawn into, or resolved into, and sampled in the
    // pass after, with no copy between, which the V3D does since facet
    // 1.210 (item 48's V3D half).
    .{ .name = "drawn into and sampled", .run = Cases.drawnThenSampled(0, 0) },
    .{ .name = "drawn into and sampled, r8g8b8a8", .run = Cases.drawnThenSampled(1, 0) },
    // The cores dither what they write in 565 and the V3D does not, so
    // the texture sampled is a step of 565 apart where the cores dithered,
    // as `compare` lets a picture in 565 be; read into 8888, a step of red
    // or blue is 8 or 9 of 8 bits. Vulkan has a conversion to UNORM give
    // either of the two values closest ("Conversion from Floating-Point to
    // Normalized Fixed-Point").
    .{ .name = "drawn into and sampled, r5g6b5", .run = Cases.drawnThenSampled(2, 0), .slack = 9 },
    .{ .name = "drawn into level 1 and sampled", .run = Cases.drawnThenSampled(0, 1) },
    .{ .name = "four samples drawn into and fetched", .run = &Cases.drawnFourFetched },
    .{ .name = "four samples resolved into an image sampled", .run = Cases.resolvedThenSampled(null) },
    .{ .name = "four samples resolved over a part into an image sampled", .run = Cases.resolvedThenSampled(.{ 0.1, 0.15, 0.7, 0.8 }) },
    .{ .name = "four samples, covered by alpha", .run = &Cases.covered, .slack = 52 },
    // 1.75: an image a subpass drew into, read by a later one as an input
    // attachment, which the V3D does since facet 1.216 (item 56).
    .{ .name = "shipped input attachment", .run = &Cases.inputRead },
    .{ .name = "shipped input attachment of its own", .run = &Cases.inputOwn },
    .{ .name = "shipped input attachment of four samples", .run = &Cases.inputFour },
    .{ .name = "shipped input attachment of four samples of its own", .run = &Cases.inputFourOwn },
    .{ .name = "shipped stencil input attachment", .run = &Cases.stencilInput },
    .{ .name = "stored by a function", .run = &Cases.storedByFunction },
    // 1.77: the same texels by glslc's imageStore, which the V3D compiles
    // since facet 1.218 (item 57 step 2).
    .{ .name = "shipped stored", .run = &Cases.shippedStored },
    .{ .name = "shipped float stored", .run = &Cases.shippedFloatStored },
    .{ .name = "shipped whole numbers", .run = &Cases.shippedWholes },
    .{ .name = "shipped whole own", .run = &Cases.shippedWholeOwn },
    .{ .name = "shipped placed", .run = &Cases.shippedPlaced },
    .{ .name = "shipped placed discarded", .run = &Cases.shippedPlacedDiscarded },
    .{ .name = "shipped placed culled", .run = &Cases.shippedPlacedCulled },
    .{ .name = "shipped placed masked", .run = &Cases.shippedPlacedMasked },
    // 1.95: a texture and a storage image the vertex stage reaches.
    // 1.96: storage images of whole numbers, which the V3D compiles since
    // facet 1.247.
    .{ .name = "shipped whole stored", .run = &Cases.shippedWholeStored },
    // 1.97: storage images of StorageImageExtendedFormats, which the V3D
    // compiles since facet 1.248.
    .{ .name = "shipped extended stored", .run = &Cases.shippedExtendedStored },
    .{ .name = "shipped vertex texture", .run = &Cases.shippedVertexTexture },
    .{ .name = "shipped vertex image", .run = &Cases.shippedVertexImage },
    // 1.78: the same texels by a draw's imageStore, which the V3D compiles
    // since facet 1.219 (item 57 step 3).
    .{ .name = "shipped drawn stored", .run = &Cases.shippedDrawnStored },
    // No colour (since 1.18), which the V3D draws since facet 1.150: a
    // shadow map drawn in a pass of it alone, and a depth drawn in a
    // subpass of its own before the colour is, as a pre-pass is.
    .{ .name = "shadow map alone, less than a half", .run = Cases.shadowedAlone(false, .fixed) },
    .{ .name = "shadow map alone, a slope less than a half", .run = Cases.shadowedAlone(true, .fixed) },
    .{ .name = "shadow map alone, generated", .run = Cases.shadowedAlone(false, .shipped) },
    .{ .name = "shadow map alone, no fragment stage", .run = Cases.shadowedAlone(false, .stageless) },
    .{ .name = "shadow map alone, of the cutout", .run = Cases.shadowedCutout },
    // Drawn again over a part, which keeps the rest (since 1.19).
    .{ .name = "shadow map alone, drawn again over a part", .run = &Cases.shadowedOverPart },
    .{ .name = "pre-pass of no colour", .run = Cases.prepassed(false, false, false) },
    .{ .name = "pre-pass of no colour, no fragment stage", .run = Cases.prepassed(false, true, false) },
    .{ .name = "pre-pass of no colour, cleared in it", .run = Cases.prepassed(false, false, true) },
    .{ .name = "pre-pass of an unused colour", .run = Cases.prepassed(true, false, false) },
    .{ .name = "no fragment stage, in a pass of colour", .run = &Cases.stagelessInColor },
    // No attachment at all: what is drawn, counted.
    .{ .name = "no attachment, counted", .run = Cases.counted(1), .counted = true },
    .{ .name = "no attachment, four samples, counted", .run = Cases.counted(4), .counted = true },
};

/// A case for each of `throughs`, after the shipped ones.
fn throughCases() [throughs.len]Case {
    var made: [throughs.len]Case = undefined;
    inline for (&made, throughs, 0..) |*into, each, k| into.* = .{ .name = each.label ++ ", " ++ each.what, .run = Cases.through(k), .slack = each.slack };
    return made;
}

/// How far apart two pixels are, in the channel furthest apart: in steps of
/// a channel of 8 bits, or of 565.
fn apart(target: Target, one: [*]const u8, other: [*]const u8) u32 {
    var most: u32 = 0;
    if (target == .rgb565) {
        const a: u32 = std.mem.readInt(u16, one[0..2], .little);
        const b: u32 = std.mem.readInt(u16, other[0..2], .little);
        for ([_]u5{ 0, 5, 11 }, [_]u32{ 0x1F, 0x3F, 0x1F }) |shift, mask| {
            const x: i32 = @intCast(a >> shift & mask);
            const y: i32 = @intCast(b >> shift & mask);
            most = @max(most, @abs(x - y));
        }
        return most;
    }
    for (0..4) |k| {
        const x: i32 = one[k];
        const y: i32 = other[k];
        most = @max(most, @abs(x - y));
    }
    return most;
}

fn compare(dl: *DosBase, case: *const Case, cores: *const Side, gpu: *const Side) bool {
    const t = @intFromEnum(case.target);
    const bytes: usize = if (case.target == .rgb565) 2 else 4;
    // 565 is dithered on the cores: a step either way is no difference.
    const slack: u32 = case.slack orelse if (case.target == .rgb565) 1 else 2;
    var wrong: u64 = 0;
    var worst: u32 = 0;
    var first_x: usize = 0;
    var first_y: usize = 0;
    var first_cores: u32 = 0;
    var first_gpu: u32 = 0;
    for (0..cores.height) |y| {
        const on_cores = cores.picture_bytes[t] + y * cores.picture_pitch[t];
        const on_gpu = gpu.picture_bytes[t] + y * gpu.picture_pitch[t];
        for (0..cores.width) |x| {
            const distance = apart(case.target, on_cores + x * bytes, on_gpu + x * bytes);
            worst = @max(worst, distance);
            if (distance <= slack) continue;
            if (wrong == 0) {
                first_x = x;
                first_y = y;
                first_cores = pixelAt(on_cores + x * bytes, bytes);
                first_gpu = pixelAt(on_gpu + x * bytes, bytes);
            }
            wrong += 1;
        }
    }
    const pixels = @as(u64, cores.width) * cores.height;
    _ = Printf(dl, "%s: %lu of %lu apart, %lu at worst\n", .{ case.name, wrong, pixels, @as(u64, worst) });
    if (wrong != 0) _ = Printf(dl, "  the first at %lu,%lu: %08lx on the cores, %08lx on the other\n", .{ @as(u64, first_x), @as(u64, first_y), @as(u64, first_cores), @as(u64, first_gpu) });
    const like = wrong <= pixels / 1000;
    if (!like) printMap(dl, case.target, cores, gpu, slack);
    return like;
}

/// Where the pixels apart are, a letter for each part of the picture: `.`
/// none, then more of them.
fn printMap(dl: *DosBase, target: Target, cores: *const Side, gpu: *const Side, slack: u32) void {
    const across = 64;
    const down = 24;
    const t = @intFromEnum(target);
    const bytes: usize = if (target == .rgb565) 2 else 4;
    for (0..down) |row| {
        var line: [across + 1:0]u8 = undefined;
        for (0..across) |column| {
            const left = column * cores.width / across;
            const right = (column + 1) * cores.width / across;
            const top = row * cores.height / down;
            const bottom = (row + 1) * cores.height / down;
            var seen: usize = 0;
            for (top..bottom) |y| for (left..right) |x| {
                const on_cores = cores.picture_bytes[t] + y * cores.picture_pitch[t] + x * bytes;
                const on_gpu = gpu.picture_bytes[t] + y * gpu.picture_pitch[t] + x * bytes;
                if (apart(target, on_cores, on_gpu) > slack) seen += 1;
            };
            line[column] = if (seen == 0) '.' else if (seen * 4 < (right - left) * (bottom - top)) '-' else '#';
        }
        line[across] = '\n';
        line[across + 1] = 0;
        _ = Printf(dl, "%s", .{@as([*:0]const u8, &line)});
    }
}

fn pixelAt(at_pixel: [*]const u8, bytes: usize) u32 {
    return if (bytes == 2) std.mem.readInt(u16, at_pixel[0..2], .little) else std.mem.readInt(u32, at_pixel[0..4], .little);
}

fn parseSize(text: [*:0]const u8) ?[2]u32 {
    var sides = [2]u32{ 0, 0 };
    var side: usize = 0;
    var k: usize = 0;
    while (text[k] != 0) : (k += 1) {
        if (text[k] == 'x' and side == 0) {
            side = 1;
        } else if (text[k] >= '0' and text[k] <= '9') {
            sides[side] = sides[side] * 10 + (text[k] - '0');
        } else return null;
    }
    if (side != 1 or sides[0] == 0 or sides[1] == 0) return null;
    return sides;
}

fn named(case: *const Case, only: ?[*:0]const u8) bool {
    const wanted = std.mem.span(only orelse return true);
    return std.mem.indexOf(u8, std.mem.span(case.name), wanted) != null;
}

fn runAll(dl: *DosBase, cores: *Side, gpu: *Side, only: ?[*:0]const u8) Failure!i32 {
    try cores.up();
    try gpu.up();
    var result: i32 = dos.RETURN_OK;
    if (only == null) for ([2]*Side{ cores, gpu }, [2][*:0]const u8{ "the cores", "the other" }) |side, name| {
        if (!replayed(dl, side, name)) result = dos.RETURN_WARN;
    };
    for (&cases) |*case| {
        if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) break;
        if (!named(case, only)) continue;
        for ([2]*Side{ cores, gpu }) |side| {
            try Side.expect(side.fb.BeginCommandBuffer(side.commands.?, &.{ .flags = facet.COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT }), error.Refused);
            try case.run(side);
            try side.submit();
            side.forgetPipelines();
        }
        if (!compare(dl, case, cores, gpu)) result = dos.RETURN_WARN;
        if (case.counted and !compareCounts(dl, case, cores, gpu)) result = dos.RETURN_WARN;
    }
    return result;
}

/// A program that writes a storage buffer, in a subpass of two colours,
/// which a device that drew it a part for each colour would write once
/// for each (docs/facet-vulkan10.md item 87): until facet 1.233 refused by
/// a device whose compiled fragment programs store
/// (`fragment_stores_and_atomics`), the V3D, and made by one that draws
/// the program's own function, the cores. Since facet 1.233 the V3D draws
/// the subpass together, as the cores have since 1.230, and makes it too
/// (since 1.81). One that only reads is made by both (since 1.38).
fn replayed(dl: *DosBase, side: *Side, name: [*:0]const u8) bool {
    const shape = Options{ .pass = side.two_colors.?, .colors = 2, .vertex = "as it is", .layout = side.indexed_layout.? };
    var writes = shape;
    writes.fragment = "shipped writes";
    var reads = shape;
    reads.fragment = "shipped reads";
    var pipeline: ?*facet.Pipeline = null;
    const wrote = side.make(writes, &pipeline);
    side.fb.DestroyPipeline(side.device.?, pipeline);
    pipeline = null;
    const read = side.make(reads, &pipeline);
    side.fb.DestroyPipeline(side.device.?, pipeline);
    const fine = read == .success and wrote == .success;
    const answer: [*:0]const u8 = if (wrote == .success) "made" else if (wrote == .error_feature_not_present) "refused" else "failed";
    const reading: [*:0]const u8 = if (read == .success) "made" else "refused";
    _ = Printf(dl, "a subpass of two colours on %s: a program that writes %s, one that reads %s%s\n", .{ name, answer, reading, @as([*:0]const u8, if (fine) "" else ", which is wrong") });
    return fine;
}

/// What a case's occlusion query counted on each side: the same within a
/// sample in 200, or 64, the two rasterizers' edges being their own
/// (since 1.18).
fn compareCounts(dl: *DosBase, case: *const Case, cores: *const Side, gpu: *const Side) bool {
    var tallies: [2]u64 = undefined;
    for ([2]*const Side{ cores, gpu }, &tallies) |side, *count| {
        count.* = 0;
        if (side.fb.GetQueryPoolResults(side.device.?, side.queries.?, 0, 1, @sizeOf(u64), count, @sizeOf(u64), facet.QUERY_RESULT_64 | facet.QUERY_RESULT_WAIT) != .success) {
            _ = Printf(dl, "%s: no count from a query\n", .{case.name});
            return false;
        }
    }
    const apart_by = if (tallies[0] > tallies[1]) tallies[0] - tallies[1] else tallies[1] - tallies[0];
    const like = apart_by <= @max(64, tallies[0] / 200);
    _ = Printf(dl, "%s: counted %lu on the cores, %lu on the other%s\n", .{ case.name, tallies[0], tallies[1], @as([*:0]const u8, if (like) "" else ", too far apart") });
    return like;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [2]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    const size: [2]u32 = if (argv[0] != 0) parseSize(@ptrFromInt(argv[0])) orelse {
        _ = Printf(dl, "SIZE is WIDTHxHEIGHT\n", .{});
        return dos.RETURN_FAIL;
    } else .{ 640, 360 };

    const facet_lib = sys.OpenLibrary(facet.FACETNAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{facet.FACETNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(facet_lib);
    const fb: *FacetBase = @ptrCast(facet_lib);
    var instance: ?*facet.Instance = null;
    if (fb.CreateInstance(&.{ .application_name = COMMAND_NAME }, &instance) != .success) return dos.RETURN_FAIL;
    defer fb.DestroyInstance(instance.?);
    var count: u32 = 2;
    var physical: [2]*facet.PhysicalDevice = undefined;
    if (fb.EnumeratePhysicalDevices(instance.?, &count, &physical) != .success or count < 2) {
        _ = Printf(dl, "There is no device after the cores to compare\n", .{});
        return dos.RETURN_WARN;
    }
    var cores = Side{ .fb = fb, .width = size[0], .height = size[1], .physical = physical[0] };
    var gpu = Side{ .fb = fb, .width = size[0], .height = size[1], .physical = physical[1] };
    defer cores.down();
    defer gpu.down();
    const only: ?[*:0]const u8 = if (argv[1] != 0) @ptrFromInt(argv[1]) else null;
    return runAll(dl, &cores, &gpu, only) catch |err| {
        _ = Printf(dl, "It stopped: %s\n", .{@as([*:0]const u8, switch (err) {
            error.NoMemory => "not enough memory",
            error.Blocks => "its table of memory blocks is full",
            error.NoDevice => "no device",
            error.Refused => "facet.library refused something",
            error.DeviceLost => "the device is lost",
        })});
        for ([2]*const Side{ &cores, &gpu }, [2][*:0]const u8{ "the cores", "the other" }) |side, name| {
            if (side.refused) |fragment| _ = Printf(dl, "  %s refused a pipeline of \"%s\": %ld\n", .{ name, fragment, @as(i64, @intFromEnum(side.refused_with)) });
        }
        return dos.RETURN_FAIL;
    };
}
