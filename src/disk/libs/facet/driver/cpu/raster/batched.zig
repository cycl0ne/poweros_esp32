// SPDX-License-Identifier: MPL-2.0
//! Batched draws: triangles whose pixels are coloured by a fragment
//! function given at run time (sdk.facet.shader) - facet.library's
//! pipelines - where a Pipeline(cfg)'s are coloured by code made for it
//! at compile time.
//!
//! A draw is given its vertices in clip space as the vertex function
//! wrote them, the position and then the varyings, and does what
//! Pipeline's does: drops, cuts, projects, culls and sets up each
//! triangle - with a plane for 1 / w and one for each varying over w -
//! and puts it on the lists of the tiles it touches. In a tile, the walk
//! goes over a triangle's rows a pair at a time, tests each quad against
//! the depth and writes the depth of the pixels kept, and gathers the
//! quads with any pixel kept into a batch. A full batch, and the last
//! one at the triangle's end, goes to the fragment function, and the
//! colours it writes for the pixels kept go into the tile, blended.
//!
//! The depth test is made at compile time for none, less and less or
//! equal - the tests depth buffers are drawn with - and for any other
//! through a mask; the blend is chosen once a batch. Neither is asked
//! about for each pixel. A batch costs the fragment function's call and
//! its quads a few loads and stores each more than Pipeline's quads,
//! which are coloured where they are found.
//!
//! A draw may ask for the depth pre-pass (prepass.zig), and has it when
//! its depth is tested less or less or equal and written, and it is not
//! blended: then a pixel is shaded once, by the nearest, whatever order
//! the triangles come in.
//!
//! A draw with a stencil test goes by way of its own, a pixel at a time and
//! asking about everything: the rest pay nothing for it.
//!
//! A form that drops pixels has the depth of those it left written after
//! its fragment function, and drawn a pixel at a time too since 1.107.
//! Where its stencil test writes the stencil, the tests themselves wait
//! for the function, as llvmpipe tests late where a shader may kill and
//! the stencil is written (lp_state_fs.c:772-799).
//!
//! Alpha to coverage (since 1.108) cuts each pixel's samples to those its
//! colour 0's alpha keeps, after the fragment function and before the
//! depth and stencil are written, dithered as lavapipe dithers it
//! (`Batch.coverByAlpha`), and such a draw holds its depths back as a
//! form that drops pixels does, as llvmpipe tests alpha to coverage's
//! depth as it tests a shader's that may kill (lp_state_fs.c:772-776).
//!
//! A draw a query is counting (`State.samples`, `State.fragments`) has its
//! pixels counted once a batch, after the fragment function has run: what
//! it was called for, and what passed the tests and it did not drop. A draw
//! nothing is counting pays one branch a batch for it.
//!
//! A frame of four samples a pixel (since 1.103) walks each sample's
//! coverage (walk.zig) and tests each sample's depth and stencil in
//! planes of their own, the depth taken at the sample's own place in
//! the pixel (since 1.105), as llvmpipe tests them a sample at a time
//! (lp_state_fs.c:907-1050). It shades a pixel once, where any of its
//! samples is left, as llvmpipe does without sample shading: its
//! fragment shader runs under the samples' masks ORed together
//! (lp_state_fs.c:860-870, :1047-1050). The colour goes into the plane
//! of each sample left, blended with that sample's own, as llvmpipe
//! blends a sample at a time under its own mask (lp_state_fs.c:3651-3672);
//! a depth held for after the fragment function is written for each of
//! those it did not drop (lp_state_fs.c:1321-1334, :1426-1440), and a
//! query counts them (lp_state_fs.c:1017-1021). Such a draw has no depth
//! pre-pass.

const std = @import("std");
const shader = @import("sdk").facet.shader;
const bins = @import("bins.zig");
const setup = @import("setup.zig");
const target_zig = @import("target.zig");
const pipeline = @import("pipeline.zig");
const walk = @import("walk.zig");
const prepass = @import("prepass.zig");
const Target = target_zig.Target;
const Tile = target_zig.Tile;
const Rect = target_zig.Rect;
const Header = bins.Header;
const Span = walk.Span;
const tile_size = target_zig.tile_size;

/// The most floats a vertex carries past its position.
/// The floats a vertex hands on past its position, from the SDK so that
/// this and `PhysicalDeviceLimits.max_vertex_output_components` are one
/// number (`shader.MAX_VARYINGS`). Only the clip path is sized by it at
/// comptime, and that is bucketed - see `Clip` and `cutUp`.
pub const most_varyings = shader.MAX_VARYINGS;

/// The quads a batch holds.
pub const batch_quads = 64;

comptime {
    // The tiles hand out room for the colour attachments past the first
    // (`Tile.extra_colors`): it has to be a batch's worth exactly.
    if (target_zig.batch_color_words != batch_quads * 4) @compileError("a tile's batch colours are not a batch's");
    // And for a batch's depths at four samples a pixel
    // (`Tile.batch_depths`, since 1.105): sixteen 32-bit ones a quad
    // (16-bit until 1.223).
    if (target_zig.batch_depth_words != batch_quads * 16) @compileError("a tile's batch depths are not a batch's");
    // And for a batch's four words a pixel of each colour attachment
    // (`Tile.batch_values`, since 1.226): sixteen a quad.
    if (target_zig.batch_value_words != batch_quads * 16) @compileError("a tile's batch values are not a batch's");
}

/// How a depth is compared with the one kept: the pixel passes where it
/// is so to it. The numbers are a mask - 1 less, 2 equal, 4 greater - and
/// Vulkan's.
/// What a triangle adds to its depth (`State.depth_bias`).
pub const Bias = setup.Bias;

pub const Compare = enum(u3) {
    never = 0,
    less = 1,
    equal = 2,
    less_or_equal = 3,
    greater = 4,
    not_equal = 5,
    greater_or_equal = 6,
    always = 7,
};

/// What a stencil test does to the value kept. Numbered as Vulkan's are.
pub const StencilOp = enum(u3) { keep, zero, replace, increment, decrement, invert, increment_wrap, decrement_wrap };

/// A face's stencil test.
pub const StencilFace = struct {
    fail: StencilOp = .keep,
    pass: StencilOp = .keep,
    depth_fail: StencilOp = .keep,
    compare: Compare = .never,
    compare_mask: u8 = 0,
    write_mask: u8 = 0,
    reference: u8 = 0,

    /// Whether the value kept passes.
    inline fn passes(face: *const StencilFace, kept: u8) bool {
        return byOrder(face.compare, face.reference & face.compare_mask, kept & face.compare_mask);
    }

    /// The value to keep after `op`.
    inline fn after(face: *const StencilFace, op: StencilOp, kept: u8) u8 {
        const made: u8 = switch (op) {
            .keep => kept,
            .zero => 0,
            .replace => face.reference,
            .increment => kept +| 1,
            .decrement => kept -| 1,
            .invert => ~kept,
            .increment_wrap => kept +% 1,
            .decrement_wrap => kept -% 1,
        };
        return (kept & ~face.write_mask) | (made & face.write_mask);
    }
};

/// A stencil test that passes and writes nothing: what a draw that goes
/// by the pixel for another reason - the depth clamp, the depth bounds -
/// is given in place of a test of its own.
const keeping = StencilFace{ .compare = .always, .compare_mask = 0, .write_mask = 0 };

/// Two depths, 0 to 1, in `whole`, the units the depth attachment holds
/// (`setup.Depth.units`; 65535 alone until 1.223): what the walk compares
/// a pixel's with. Held inside the range, and the wrong way round where
/// the two are, which then keeps nothing.
fn boundsOf(asked: [2]f32, whole: f64) [2]u64 {
    const low = @round(std.math.clamp(@as(f64, asked[0]), 0, 1) * whole);
    const high = @round(std.math.clamp(@as(f64, asked[1]), 0, 1) * whole);
    return .{ @intFromFloat(low), @intFromFloat(high) };
}

/// Whether a stored depth lies between the bounds; nothing lies between
/// them where they are the wrong way round, as in Vulkan.
inline fn within(there: u32, bounds: [2]u64) bool {
    return there >= bounds[0] and there <= bounds[1];
}

/// Whether `near` is as `compare` asks to `kept`.
inline fn byOrder(compare: Compare, near: anytype, kept: anytype) bool {
    // 0 less, 1 equal, 2 greater.
    const order: u3 = @as(u3, @intFromBool(near >= kept)) + @intFromBool(near > kept);
    return @as(u8, @intFromEnum(compare)) >> order & 1 != 0;
}

/// How a draw draws.
pub const State = struct {
    viewport: setup.Viewport,
    /// Where z = 0 and z = 1 land in the depth, 0 to 1.
    min_depth: f32 = 0,
    max_depth: f32 = 1,
    /// The pixels drawn, inside the target's area: those outside are not.
    scissor: Rect,
    cull: setup.Cull = .none,
    /// Which samples of a pixel a triangle may cover, from the pipeline's
    /// `PipelineMultisampleStateCreateInfo.sample_mask`; all ones where
    /// the draw gave none. Bit s is sample s: bit 0 is the whole of a
    /// frame of one sample a pixel, and bits 0 to 3 are a frame of four
    /// (since 1.103). With none of the frame's set the triangle is
    /// clipped, set up and counted as such, and then nothing is shaded;
    /// at four, a sample whose bit is clear is never covered
    /// (`Shading.sample_bits`). (Since 1.89.)
    sample_mask: u32 = ~@as(u32, 0),
    /// The triangles are rectangles, two each, that lines or points were
    /// widened into (`_vertices.widen`): a rectangle is one primitive to
    /// `stats.clipped`, as llvmpipe counts a line or a point once and not
    /// as the triangles facet draws it with. (Since 1.92.)
    rectangles: bool = false,
    /// And those rectangles are points, whose fragments are given their
    /// coordinate across the point (`shader.Fragments.point`, since
    /// 1.280).
    points: bool = false,
    front: setup.Winding = .counter_clockwise,
    /// The depth test, on a target with depth; null, and the depth is
    /// neither tested nor written.
    depth_test: ?Compare = null,
    depth_write: bool = false,
    /// What its triangles add to their depth before it is tested and
    /// written, or null where they add nothing. Points and lines take
    /// none, as Vulkan has it, so a draw of them leaves this null.
    depth_bias: ?Bias = null,
    /// Whether what lies past the near plane is drawn all the same, each
    /// pixel's depth held inside `min_depth` and `max_depth`, rather than
    /// cut away (`depth_clamp_enable`).
    depth_clamp: bool = false,
    /// The depths a pixel's **stored** depth has to lie between for it to
    /// be drawn, 0 to 1; null for a draw that tests no bounds
    /// (`depth_bounds_test_enable`).
    depth_bounds: ?[2]f32 = null,
    blend: pipeline.Blend = .off,
    /// How it mixes, with `.general`.
    mixing: pipeline.Mixing = .{},
    /// The blend and the mixing of the frame's planes past the first,
    /// where it has several (`color_count`, since 1.51): `blend` and
    /// `mixing` are the first's. Each plane's are those of its location.
    more_blends: [target_zig.most_colors - 1]pipeline.Blend = @splat(.off),
    more_mixings: [target_zig.most_colors - 1]pipeline.Mixing = @splat(.{}),
    /// The frame's planes the draw is drawn into: 1, and `blend` and
    /// `mixing` alone are used. (Since 1.51; what the fragment function
    /// wrote too, until 1.230.)
    color_count: u32 = 1,
    /// The colours the fragment function writes in the one call, at
    /// locations 0 upwards (`shader.Fragments.output_count`, since 1.230).
    output_count: u32 = 1,
    /// Each plane's location: the colour of the function's it takes. A
    /// plane whose location is `output_count` or past it is left as it
    /// is, as llvmpipe blends only a colour buffer the shader has an
    /// output for (lp_state_fs.c:3618-3623). (Since 1.230.)
    locations: [target_zig.most_colors]u8 = .{ 0, 1, 2, 3 },
    /// The stencil test on a target with stencil: the front's, the back's.
    stencil: ?[2]StencilFace = null,
    /// The depth pre-pass, where the depth test is less or less or equal,
    /// the depth written and nothing blended; else no pre-pass.
    prepass: bool = false,
    /// Floats past the position a vertex carries.
    varyings: u32 = 0,
    /// The fragment function may drop a pixel by clearing its bit in
    /// `shader.Quad.kept`, so the depth is written after it has run and not
    /// in the walk that gathers the quads. With a stencil test that writes
    /// the stencil, the tests too are made after it (`Shading.late`, since
    /// 1.107).
    discards: bool = false,
    /// Colour 0's alpha cuts the samples of each pixel the fragment
    /// function was called for to as many as it is a share of, dithered
    /// (`alpha_to_coverage_enable`, `Batch.coverByAlpha`). It drops what
    /// it cuts as `discards` drops a pixel. (Since 1.108.)
    alpha_to_coverage: bool = false,
    /// The fragment function writes each pixel's depth
    /// (`shader.Fragments.depths`), FragDepth: the tests wait for it and
    /// are made at what it wrote (`Shading.writes_depth`, since 1.281).
    writes_depth: bool = false,
    /// The tests are made before the fragment function, and the depth
    /// written there, whatever it drops or writes: SPIR-V's
    /// EarlyFragmentTests, llvmpipe's EARLY_DEPTH_TEST | EARLY_DEPTH_WRITE
    /// (lp_state_fs.c:767-768; since 1.281).
    early_tests: bool = false,
    /// The fragment function writes each pixel's sample mask
    /// (`shader.Fragments.sample_masks`), SampleMask: the samples it
    /// clears are dropped after it, and it drops them as `discards` drops
    /// a pixel (`Batch.coverBySampleMask`, since 1.282).
    writes_sample_mask: bool = false,
    /// Each colour the function wrote is given an alpha of one, after
    /// `alpha_to_coverage` has read its own (`alpha_to_one_enable`,
    /// `Batch.alphaToOne`; since 1.265).
    alpha_to_one: bool = false,
    fragment: shader.FragmentFn,
    resources: *const shader.Resources,
    /// Whether the fragment function is given the pixels already in the
    /// tile: a subpass that reads the attachment it draws into
    /// (`shader.Fragments.keptAt`, since 1.64).
    reads_target: bool = false,
    /// What the fragment function writes (`shader.Written`): 0xAARRGGBB
    /// into `Fragments.colors`, or four words a pixel into
    /// `Fragments.values`. (Since 1.226.)
    written: shader.Written = .colors,
    /// Where the pixels that passed the tests and were not dropped are
    /// counted - an occlusion query's samples - and where the pixels the
    /// fragment function was called for are. Null for a draw nothing is
    /// counting, which is every draw until a query is begun. Each is a
    /// lane of 64 bits for each part the tiles are drawn in, `most_parts`
    /// of them one after another, and a part adds to its own lane alone
    /// (`Tile.part`), as llvmpipe's rasterizer threads count each into
    /// their own (`lp_rast_end_query`,
    /// src/gallium/drivers/llvmpipe/lp_rast.c:665-688); the query adds
    /// them up when it is read (query/_query.zig, since 1.122).
    samples: ?[*]u64 = null,
    fragments: ?[*]u64 = null,
};

pub const Error = error{OutOfMemory};

/// The triangles drawn into `target`, three indices each into `vertices`
/// - `stride` floats each, the position and the varyings - as `state`
/// says. Indices past the vertices leave their triangle out.
/// error.OutOfMemory when the frame's memory ran out: what was set up by
/// then is drawn, the rest not.
pub fn draw(target: *Target, state: *const State, vertices: []const f32, stride: u32, indices: []const u32) Error!void {
    const started = target.now();
    const first_pending = target.pending_count;
    const done = setUpAll(target, state, vertices, stride, indices);
    const set_up = target.now();
    try target.bin(first_pending);
    target.stats.setup_us += set_up - started;
    target.stats.binning_us += target.now() - set_up;
    return done;
}

/// What the tiles need of a draw, once for all its triangles.
const Shading = struct {
    fragment: shader.FragmentFn,
    resources: *const shader.Resources,
    plane_count: u32,
    compare: Compare,
    depth_write: bool,
    blend: pipeline.Blend,
    mixing: pipeline.Mixing,
    /// Those of the planes past the first, where the frame has several
    /// (`color_count`, since 1.51).
    more_blends: [target_zig.most_colors - 1]pipeline.Blend,
    more_mixings: [target_zig.most_colors - 1]pipeline.Mixing,
    /// The planes drawn into: the frame's, none for a subpass of none.
    color_count: u32,
    /// `State.output_count` and `State.locations`. (Since 1.230.)
    output_count: u32,
    locations: [target_zig.most_colors]u8,
    /// The depth is tested, with a stencil test.
    has_depth: bool,
    stencil: [2]StencilFace,
    /// Where each pixel's depth is held, in the depth's own units: the
    /// viewport's range for a draw that clamps, and the whole of it
    /// otherwise.
    clamp: ?[2]u64,
    /// The stored depth a pixel has to lie between, in those units; null
    /// for a draw that tests no bounds.
    bounds: ?[2]u64,
    /// The fragment function may drop a pixel, or alpha to coverage a
    /// sample (since 1.108): its depth waits for it.
    discards: bool,
    /// The stencil and depth tests wait for it too: a form that drops
    /// pixels, with a stencil test that writes the stencil, which a pixel
    /// it drops must leave as it was. llvmpipe's depth modes for a shader
    /// that may kill: tested and written late where the stencil is
    /// written, and otherwise tested early and the depth alone written
    /// late (lp_state_fs.c:772-799). (Since 1.107.)
    late: bool,
    /// `State.alpha_to_coverage`. (Since 1.108.)
    alpha_to_coverage: bool,
    /// `State.alpha_to_one`. (Since 1.265.)
    alpha_to_one: bool,
    /// The tests are made at the depths the fragment function wrote
    /// (`Batch.takeDepths`), and `late` (since 1.281).
    writes_depth: bool,
    /// The buffer's whole units, which a depth the function wrote is
    /// taken into (`setup.Depth.unitsOf`; since 1.281).
    units: f64,
    /// `State.writes_sample_mask`. (Since 1.282.)
    writes_sample_mask: bool,
    /// What a quad's samples are cut to at four samples a pixel, bit
    /// 4s + i sample s of its pixel i (`walk.sampleMask`): each of
    /// `State.sample_mask`'s four bits spread over its sample's four, as
    /// llvmpipe ANDs each sample's coverage with that sample's bit
    /// (lp_state_fs.c:3505-3513). (Since 1.103.)
    sample_bits: u16,
    /// `State.sample_mask`'s four bits, which a pixel with no sample left
    /// is placed by for a varying decorated Centroid
    /// (`shader.Fragments.pipeline_sample_mask`; since 1.285).
    sample_mask: u32,
    /// What a query counts of the pixels (`State.samples`).
    samples: ?[*]u64,
    fragments: ?[*]u64,
    /// The fragment function reads the attachment it writes, out of the
    /// tile (since 1.64): the attachment's own first pixel, which is what
    /// a descriptor of it points at and so how `shader.Fragments.input`
    /// knows that descriptor (since 1.65). Null where the part does not
    /// read what it draws.
    drawn: ?[*]const u8,
    /// `State.written`. (Since 1.226.)
    written: shader.Written,
    /// `State.points`: a triangle's planes are followed by the point's
    /// two (since 1.280).
    points: bool = false,
};

/// A triangle set up for the tiles: its planes follow it.
const Triangle = struct {
    header: Header,
    shading: *const Shading,
    depth: setup.Depth,
    /// The least 1 / w of its vertices: the least anywhere inside.
    least_inverse_w: f32,
    /// Which face of it is seen, 0 the front, for a stencil test.
    face: u8,

    fn planes(triangle: *const Triangle) [*]const shader.Plane {
        return @ptrFromInt(@intFromPtr(triangle) + @sizeOf(Triangle));
    }
};

/// The widths a clipped triangle's vertex is cut at. The clip path is the
/// one place a vertex's varyings are a *comptime* array, so cutting costs
/// what the array is wide whatever the draw actually carries: `setup.cut`
/// interpolates every slot of each vertex it makes, copies a whole vertex
/// per kept corner, and copies the polygon once per clip plane, five of
/// them. At `most_varyings` of 64 that is about 11 KB of copying a cut
/// triangle against about 1.9 KB at 8 - and it would have been paid by a
/// two-varying draw as readily as a sixty-four-varying one.
///
/// So the width is bucketed and a draw pays for the bucket it fits. The
/// first bucket is 8, which is what every draw written before 1.90 fits
/// and is exactly the cost it had then; the rest are there so that the
/// step up is gradual rather than straight to the widest. Nothing else in
/// the rasterizer is bucketed, because nothing else is comptime-sized by
/// this number: the per-triangle planes and the per-vertex outputs are
/// both sized at run time from the pipeline's own count.
/// Narrowest first, and the last one is the cap: a draw carrying more
/// than the widest bucket cannot be clipped at all, which `of` and the
/// test below hold it to. Lowering `shader.MAX_VARYINGS` below 32 makes
/// two of these equal, which is a duplicate enum value and so a compile
/// error naming this type - the right failure, since the buckets would
/// then need rewriting rather than silently collapsing.
const Clip = enum(u32) {
    eight = 8,
    sixteen = 16,
    thirty_two = 32,
    all = most_varyings,

    /// The narrowest bucket that holds `varyings`.
    fn of(varyings: u32) Clip {
        inline for (@typeInfo(Clip).@"enum".fields) |field| {
            if (varyings <= field.value) return @enumFromInt(field.value);
        }
        return .all;
    }

    fn width(bucket: Clip) u32 {
        return @intFromEnum(bucket);
    }
};

test "a clip bucket holds what it is asked for, and the narrowest is what 1.89 cost" {
    const testing = std.testing;
    try testing.expectEqual(Clip.eight, Clip.of(0));
    try testing.expectEqual(Clip.eight, Clip.of(8));
    try testing.expectEqual(Clip.sixteen, Clip.of(9));
    try testing.expectEqual(Clip.sixteen, Clip.of(16));
    try testing.expectEqual(Clip.thirty_two, Clip.of(17));
    try testing.expectEqual(Clip.all, Clip.of(33));
    try testing.expectEqual(Clip.all, Clip.of(most_varyings));
    // Every count up to the cap is held by the bucket chosen for it. A
    // bucket too narrow would make `cutUp`'s @memcpy of the varyings run
    // off the end of a clip vertex, which is a panic in a safe build and
    // worse in any other, so this is the check that matters.
    for (0..most_varyings + 1) |varyings| {
        try testing.expect(varyings <= Clip.of(@intCast(varyings)).width());
    }
    // And the widest bucket is the cap, so there is no count above it.
    const fields = @typeInfo(Clip).@"enum".fields;
    try testing.expectEqual(@as(u32, most_varyings), fields[fields.len - 1].value);
    // Narrowest first, which is what makes `of` pick the narrowest that
    // fits rather than whichever comes first.
    inline for (fields[1..], fields[0 .. fields.len - 1]) |after, before| {
        try testing.expect(before.value < after.value);
    }
}

/// How the depth is tested in a tile: by the draw's test, or - `second`
/// and `second_or_equal` - as the pre-pass's second pass does after a
/// test of less or of less or equal (`prepass.keep`).
const Test = enum { off, less, less_or_equal, masked, second, second_or_equal, stencil };

/// A triangle in the pre-pass: its depth alone, then its quads tested as
/// `second` says, in a tile that keeps its depth as `Kept`. Only at one
/// sample a pixel: the pre-pass's walk is of pixels (`walk.runs`).
fn TwoPasses(comptime second: Test, comptime Kept: type) type {
    return struct {
        const passes = bins.Prepass{ .depth = &prepass.DepthOnly(Triangle, Kept).raster, .shade = &Rasterize(second, 1, Kept).raster };
    };
}

/// How a tile keeps a depth of `bits`: 16 bits in a `u16`, and 24 in a
/// `u32` (since 1.223).
fn KeptOf(comptime bits: u32) type {
    return if (bits == 24) u32 else u16;
}

/// `State.sample_mask`'s four samples, each bit spread over the four
/// pixels of a quad (`Shading.sample_bits`).
fn sampleBits(mask: u32) u16 {
    var bits: u16 = 0;
    inline for (0..4) |sample| {
        if (mask >> sample & 1 != 0) bits |= @as(u16, 0xF) << (4 * sample);
    }
    return bits;
}

/// Every triangle of the draw set up and put on the pending list.
fn setUpAll(target: *Target, state: *const State, vertices: []const f32, stride: u32, indices: []const u32) error{OutOfMemory}!void {
    const count = vertices.len / stride;
    const depth = target.attachments.depth.used and state.depth_test != null;
    const compare = if (depth) state.depth_test.? else .always;
    if (compare == .never and !(target.attachments.stencil.used and state.stencil != null)) return;
    const area = scissored(target.areaBounds(), state.scissor) orelse return;
    // A render pass has one sample a pixel or four (createrenderpass.zig):
    // a frame of any other count is drawn into by nothing.
    const samples = target.attachments.samples;
    if (samples != 1 and samples != 4) return;
    const stencil = if (target.attachments.stencil.used) state.stencil else null;
    // The depth bounds test is of the depth already there, so it wants a
    // depth to look at; a draw that clamps holds each pixel's depth inside
    // the viewport's range. Either goes by the pixel at a time way, as a
    // stencil test does, and a draw with none of the three keeps its fast
    // path untouched.
    const whole = setup.Depth.unitsOf(target.attachments.depth.bits);
    const bounds: ?[2]u64 = if (state.depth_bounds) |asked| boundsOf(asked, whole) else null;
    const clamp: ?[2]u64 = if (state.depth_clamp) boundsOf(.{ state.min_depth, state.max_depth }, whole) else null;
    // The bounds test is of the depth already there, which a pass with a
    // depth attachment has whether this draw tests it or not, as in
    // Vulkan.
    const has_plane = target.attachments.depth.used;
    // A depth the function writes is tested once it has run, which the
    // pixel at a time way does (`Shading.late`): llvmpipe's LATE_DEPTH_TEST
    // | LATE_DEPTH_WRITE for a shader that writes FRAG_RESULT_DEPTH, unless
    // it declares its tests early (lp_state_fs.c:767-791). With no depth
    // test there is nothing to test it in (since 1.281).
    const writes_depth = depth and state.writes_depth and !state.early_tests;
    const by_pixel = stencil != null or clamp != null or (bounds != null and has_plane) or writes_depth;
    // The stencil is written where either face's write mask is not 0
    // (lp_state_fs.c:780-785), the masks as the pipeline gives them
    // (lvp_execute.c:1028-1029).
    const writes_stencil = if (stencil) |faces| faces[0].write_mask != 0 or faces[1].write_mask != 0 else false;
    // Alpha to coverage drops samples after the function as a form that
    // drops pixels does (lp_state_fs.c:772-776). Under early tests
    // neither holds the depth back: it is tested and written before the
    // function, a pixel it drops leaving it behind (:767-768; since
    // 1.281). A function that writes SampleMask drops what it clears as
    // well (:774-775; since 1.282).
    const drops = (state.discards or state.alpha_to_coverage or state.writes_sample_mask) and !state.early_tests;
    const shading = target.arena.create(Shading) orelse return error.OutOfMemory;
    shading.* = .{
        .fragment = state.fragment,
        .resources = state.resources,
        .plane_count = 1 + state.varyings,
        .compare = compare,
        .depth_write = depth and state.depth_write,
        .blend = state.blend,
        .mixing = state.mixing,
        .more_blends = state.more_blends,
        .more_mixings = state.more_mixings,
        // Never more than the frame has planes and surfaces for: none in a
        // subpass of no colour attachment (since 1.113).
        .color_count = @min(@max(state.color_count, 1), target.colorCount()),
        .output_count = @min(@max(state.output_count, 1), target_zig.most_colors),
        .locations = state.locations,
        .has_depth = depth,
        // A draw that goes by pixel without a stencil test of its own has
        // a test that passes and writes nothing.
        .stencil = stencil orelse [2]StencilFace{ keeping, keeping },
        .clamp = clamp,
        .bounds = if (has_plane) bounds else null,
        .discards = drops,
        .late = drops and writes_stencil or writes_depth,
        .alpha_to_coverage = state.alpha_to_coverage,
        .alpha_to_one = state.alpha_to_one,
        .writes_depth = writes_depth,
        .units = whole,
        .writes_sample_mask = state.writes_sample_mask,
        .sample_bits = sampleBits(state.sample_mask),
        .sample_mask = state.sample_mask & 0xF,
        .samples = state.samples,
        .fragments = state.fragments,
        // What the part draws into, as the image holds it: a descriptor
        // of that attachment points there, and the fragment function is
        // given the tile for it instead (since 1.65).
        .drawn = if (state.reads_target and target.surface_count > 0) target.surfaceAt(0).pixels else null,
        .written = state.written,
        .points = state.points,
    };
    const test_kind: Test = if (by_pixel) .stencil else if (!depth) .off else switch (compare) {
        .less => .less,
        .less_or_equal => .less_or_equal,
        else => .masked,
    };
    // A tile keeps a depth of 24 bits in 32 (since 1.223), and a draw
    // that tests none walks it the one way whatever the frame keeps.
    const wide = target.attachments.depth.bits == 24;
    const raster = switch (samples) {
        inline 1, 4 => |n| switch (test_kind) {
            .off => &Rasterize(.off, n, u16).raster,
            inline .less, .less_or_equal, .masked, .stencil => |kind| switch (wide) {
                inline else => |is_wide| &Rasterize(kind, n, KeptOf(if (is_wide) 24 else 16)).raster,
            },
            .second, .second_or_equal => unreachable,
        },
        else => unreachable,
    };
    const two = samples == 1 and state.prepass and shading.depth_write and state.blend == .off;
    const passes: ?*const bins.Prepass = if (!two) null else switch (wide) {
        inline else => |is_wide| switch (test_kind) {
            .less => &TwoPasses(.second, KeptOf(if (is_wide) 24 else 16)).passes,
            .less_or_equal => &TwoPasses(.second_or_equal, KeptOf(if (is_wide) 24 else 16)).passes,
            else => null,
        },
    };
    const codes = target.arena.alloc(u8, count) orelse return error.OutOfMemory;
    const guard = setup.Guard.of(state.viewport);
    const outside: u8 = if (state.depth_clamp) setup.outside_clamped else setup.outside_all;
    const cut_bits: u8 = if (state.depth_clamp) setup.must_cut_clamped else setup.must_cut;
    for (codes, 0..) |*code, k| code.* = setup.outcode(position(vertices, stride, k).*, guard);

    const set: SetUp = .{ .target = target, .state = state, .shading = shading, .raster = raster, .prepass = passes, .area = area, .depth = depth, .samples = samples };
    // Chosen once a draw, not once a triangle: the clip vertex's width is
    // comptime, so this is the switch that picks which `cutUp` is called.
    const width = Clip.of(state.varyings);
    var at: usize = 0;
    // `CLIPPING_PRIMITIVES` as llvmpipe counts it: once for each triangle
    // the clipper lets through to setup, before setup culls a face or finds
    // no area (`c_primitives` at the top of lp_setup_tri.c's
    // triangle_cw/ccw/both), so a piece of a cut triangle is one more; and
    // once for a line or a point (try_setup_line, and the point's setup in
    // lp_setup_point.c), which here is once for its rectangle, if either
    // of its two triangles got through.
    var rectangle_through = false;
    while (at + 3 <= indices.len) : (at += 3) {
        target.stats.triangles += 1;
        const pieces_before = target.stats.pieces;
        const second_half = state.rectangles and (at / 3) % 2 == 1;
        defer {
            const through = target.stats.pieces - pieces_before;
            if (!state.rectangles) {
                target.stats.clipped += through;
            } else if (!second_half) {
                rectangle_through = through != 0;
            } else if (rectangle_through or through != 0) {
                target.stats.clipped += 1;
            }
        }
        const which = [3]usize{ indices[at], indices[at + 1], indices[at + 2] };
        if (which[0] >= count or which[1] >= count or which[2] >= count) continue;
        // A point's square on the surface, of its corners as they were
        // made, before any cut: either of its two triangles has three of
        // the four, and so the whole square between them (since 1.280).
        const square: ?[4]f32 = if (state.points) squareOf(vertices, stride, which, state.viewport) else null;
        const code = [3]u8{ codes[which[0]], codes[which[1]], codes[which[2]] };
        // Wholly outside one side of the view: for a draw that clamps,
        // the depth planes do not count among the sides.
        if (code[0] & code[1] & code[2] & outside != 0) {
            target.stats.dropped += 1;
            continue;
        }
        if ((code[0] | code[1] | code[2]) & cut_bits == 0) {
            var positions: [3]*const [4]f32 = undefined;
            var carried: [3][*]const f32 = undefined;
            for (which, &positions, &carried) |k, *p, *c| {
                p.* = position(vertices, stride, k);
                c.* = vertices[k * stride + 4 ..].ptr;
            }
            try set.one(positions, carried, square);
            continue;
        }
        target.stats.cut += 1;
        switch (width) {
            inline else => |bucket| try cutUp(bucket.width(), &set, vertices, stride, which, guard, square),
        }
    }
}

/// One triangle cut by the near plane and the guard band, and each piece
/// of what is left set up. `width` is the clip vertex's bucket
/// (`clipWidth`), so a draw carrying few varyings copies little.
fn cutUp(comptime width: u32, set: *const SetUp, vertices: []const f32, stride: u32, which: [3]usize, guard: setup.Guard, square: ?[4]f32) error{OutOfMemory}!void {
    const Vertex = setup.ClipVertex(width);
    const varyings = set.state.varyings;
    var corners: [3]Vertex = undefined;
    for (&corners, which) |*corner, k| {
        corner.position = position(vertices, stride, k).*;
        corner.values = @splat(0);
        @memcpy(corner.values[0..varyings], vertices[k * stride + 4 ..][0..varyings]);
    }
    var polygon: [setup.most_cut]Vertex = undefined;
    const made = setup.cut(Vertex, corners, guard, set.state.depth_clamp, &polygon);
    if (made < 3) return;
    for (1..made - 1) |k| {
        const three = [3]*const Vertex{ &polygon[0], &polygon[k], &polygon[k + 1] };
        try set.one(.{ &three[0].position, &three[1].position, &three[2].position }, .{ &three[0].values, &three[1].values, &three[2].values }, square);
    }
}

/// The square of the point a rectangle's triangle `which` is half of,
/// on the surface: its left, top, right and bottom, in pixels, whichever
/// way up the viewport has it (since 1.280).
fn squareOf(vertices: []const f32, stride: u32, which: [3]usize, viewport: setup.Viewport) [4]f32 {
    var square = [4]f32{ std.math.inf(f32), std.math.inf(f32), -std.math.inf(f32), -std.math.inf(f32) };
    for (which) |k| {
        const p = position(vertices, stride, k);
        const inverse_w = 1 / @max(p[3], setup.least_w);
        const x = viewport.x + (p[0] * inverse_w + 1) * viewport.width / 2;
        const y = viewport.y + (p[1] * inverse_w + 1) * viewport.height / 2;
        square = .{ @min(square[0], x), @min(square[1], y), @max(square[2], x), @max(square[3], y) };
    }
    return square;
}

/// PointCoord's s and t over a triangle of the point `square`, from the
/// centre of the pixel at its box's top left as the other planes are: 1
/// over the point's size a pixel, and half a pixel in at the square's
/// corner, llvmpipe's texcoord_coef with the origin at the upper left
/// (lp_setup_point.c:107-160; since 1.280).
fn pointPlanes(made: *const setup.Triangle, square: [4]f32) [2]shader.Plane {
    const across = 1 / @max(square[2] - square[0], std.math.floatMin(f32));
    const down = 1 / @max(square[3] - square[1], std.math.floatMin(f32));
    return .{
        .{ .origin = (@as(f32, @floatFromInt(made.left)) + 0.5 - square[0]) * across, .dx = across, .dy = 0 },
        .{ .origin = (@as(f32, @floatFromInt(made.top)) + 0.5 - square[1]) * down, .dx = 0, .dy = down },
    };
}

/// Vertex `k`'s position.
fn position(vertices: []const f32, stride: u32, k: usize) *const [4]f32 {
    return vertices[k * stride ..][0..4];
}

/// The area's bounds cut to the scissor, or null where nothing is left.
fn scissored(area: [4]i32, scissor: Rect) ?[4]i32 {
    const left = @max(area[0], @as(i64, scissor.x));
    const top = @max(area[1], @as(i64, scissor.y));
    const right = @min(area[2], @as(i64, scissor.x) + scissor.width);
    const bottom = @min(area[3], @as(i64, scissor.y) + scissor.height);
    if (left >= right or top >= bottom) return null;
    return .{ @intCast(left), @intCast(top), @intCast(right), @intCast(bottom) };
}

/// What setting up a draw's triangles goes by.
const SetUp = struct {
    target: *Target,
    state: *const State,
    shading: *const Shading,
    raster: *const fn (tile: *const Tile, header: *const Header) void,
    prepass: ?*const bins.Prepass,
    area: [4]i32,
    depth: bool,
    /// The frame's samples a pixel, 1 or 4 (since 1.103).
    samples: u32,

    /// One triangle in clip space projected, culled and set up: its
    /// vertices' positions, and what each carries.
    fn one(set: SetUp, positions: [3]*const [4]f32, carried: [3][*]const f32, square: ?[4]f32) error{OutOfMemory}!void {
        const target = set.target;
        const state = set.state;
        // Out of clipping, and counted so before anything below drops it.
        target.stats.pieces += 1;
        var projected: [3]setup.Projected = undefined;
        // One branch a triangle, not one a vertex: a draw that clamps
        // leaves its vertices' depth as it comes.
        if (state.depth_clamp) {
            for (&projected, positions) |*into, p| into.* = setup.projectFree(p.*, state.viewport);
        } else {
            for (&projected, positions) |*into, p| into.* = setup.project(p.*, state.viewport);
        }
        const made = switch (set.samples) {
            inline 1, 4 => |samples| switch (state.cull) {
                inline else => |cull| switch (state.front) {
                    inline else => |front| setup.onSurface(projected, cull, front, set.area, samples),
                },
            },
            else => unreachable,
        } orelse {
            target.stats.dropped += 1;
            return;
        };
        // Covering no sample: this is where the triangle stops, and it
        // stops *here* and not at the draw. Vulkan applies the sample mask
        // after rasterisation, so the primitive reached clipping and came
        // out of it, and `CLIPPING_INVOCATIONS` (counted by the draw from
        // its primitives) and `CLIPPING_PRIMITIVES` (`stats.pieces`, above)
        // are both owed - as llvmpipe counts `c_primitives` before its
        // `lp_setup_zero_sample_mask` test. Nothing is allocated and no
        // quad is walked, so `FRAGMENT_SHADER_INVOCATIONS` stays where it
        // was. At one sample a pixel that is the whole of what the mask
        // does. At four, llvmpipe stops a triangle whose whole mask is 0
        // (lp_setup_context.h:311-316); here the four bits of the
        // frame's samples are tested, the bits above them having no
        // sample to cover.
        const frame_samples: u32 = if (set.samples == 1) 1 else 0xF;
        if (state.sample_mask & frame_samples == 0) return;
        const plane_count = set.shading.plane_count;
        // A point's two after them (since 1.280).
        const bytes = @sizeOf(Triangle) + (plane_count + @as(u32, if (square != null) 2 else 0)) * @sizeOf(shader.Plane);
        const memory = target.arena.allocate(bytes, @alignOf(Triangle)) orelse return error.OutOfMemory;
        const triangle: *Triangle = @ptrCast(@alignCast(memory));
        triangle.* = .{
            .header = .{
                .raster = set.raster,
                .left = made.left,
                .top = made.top,
                .right = made.right,
                .bottom = made.bottom,
                .edges = made.edges,
                .prepass = set.prepass,
            },
            .shading = set.shading,
            .depth = if (set.depth) depthOf(&made, projected, state, setup.Depth.unitsOf(target.attachments.depth.bits)) else undefined,
            .least_inverse_w = @min(projected[0].inverse_w, projected[1].inverse_w, projected[2].inverse_w),
            // A rectangle's winding is not a face: a point or a line is
            // front facing, to its stencil test and to FrontFacing, as
            // llvmpipe's are (lp_setup_point.c:486-491, lp_setup_line.c:
            // 648-653; since 1.280).
            .face = if (state.rectangles) 0 else faceOf(&projected, state.front),
        };
        const planes: [*]shader.Plane = @ptrFromInt(@intFromPtr(triangle) + @sizeOf(Triangle));
        planesOf(&made, &projected, carried, planes[0..plane_count]);
        if (square) |of| planes[plane_count..][0..2].* = pointPlanes(&made, of);
        bins.sortForWalk(&triangle.header.edges);
        try target.addPending(&triangle.header);
    }
};

/// Which face of a triangle on the surface is seen, 0 the front.
fn faceOf(p: *const [3]setup.Projected, front: setup.Winding) u8 {
    // Positive is clockwise on the surface, whose y runs down.
    const clockwise = (p[1].x - p[0].x) * (p[2].y - p[0].y) - (p[1].y - p[0].y) * (p[2].x - p[0].x) > 0;
    return @intFromBool(clockwise != (front == .clockwise));
}

/// The depth of a triangle, its vertices' z moved into the depth range, in
/// the units of the frame's depth, `whole` of them (since 1.223).
fn depthOf(made: *const setup.Triangle, projected: [3]setup.Projected, state: *const State, whole: f64) setup.Depth {
    var ranged = projected;
    if (state.min_depth != 0 or state.max_depth != 1) {
        // A draw that clamps keeps the triangle's own plane: what lies
        // outside the range is held pixel by pixel as it is read, not
        // bent at the vertices.
        for (&ranged) |*vertex| {
            const moved = state.min_depth + vertex.z * (state.max_depth - state.min_depth);
            vertex.z = if (state.depth_clamp) moved else std.math.clamp(moved, 0, 1);
        }
    }
    const depth: setup.Depth = .of(made, &ranged, whole);
    return if (state.depth_bias) |bias| depth.biased(bias) else depth;
}

/// The planes of a triangle: 1 / w, then each varying over w.
fn planesOf(made: *const setup.Triangle, projected: *const [3]setup.Projected, carried: [3][*]const f32, planes: []shader.Plane) void {
    const vertices = made.inOrder(projected);
    const values = made.inOrder(&carried);
    var inverse_w: [3]f64 = undefined;
    for (&inverse_w, vertices) |*into, vertex| into.* = vertex.inverse_w;
    planes[0] = planeOf(made, inverse_w);
    for (planes[1..], 0..) |*plane, k| {
        var over_w: [3]f64 = undefined;
        for (&over_w, values, inverse_w) |*into, corner, over| into.* = corner[k] * over;
        plane.* = planeOf(made, over_w);
    }
}

fn planeOf(made: *const setup.Triangle, values: [3]f64) shader.Plane {
    const plane = setup.Plane.of(setup.Linear.of(made, values), made);
    return .{ .origin = plane.origin, .dx = plane.dx, .dy = plane.dy };
}

/// How the tiles draw a draw's triangles, testing the depth as `kind`
/// says, at `samples` samples a pixel: 1, or 4 (since 1.103), each
/// tested at its own depth in its own planes (since 1.105), against a
/// tile that keeps its depth as `Kept`, at the attachment's own width as
/// llvmpipe tests one (lp_bld_depth.c:1067-1095): `u16` for 16 bits,
/// `u32` for 24 (since 1.223).
fn Rasterize(comptime kind: Test, comptime samples: u32, comptime Kept: type) type {
    return struct {
        // On a cache line, as a segment is loaded on one: placed wherever
        // the code before it ended, the quads' loops took the cube up to
        // 0.3 ms a frame more on the U74s, from one build to the next.
        fn raster(tile: *const Tile, header: *const Header) align(64) void {
            // The quads' loops, inlined for each way the edges run, unroll
            // more than the default allows.
            @setEvalBranchQuota(10_000);
            const triangle: *const Triangle = @alignCast(@fieldParentPtr("header", header));
            var batch: Batch = undefined;
            batch.start(tile, triangle);
            // A dropped pixel must leave no depth behind, so a form that can
            // drop one has its depths held back until it has run.
            const tested_here = if (kind == .stencil) triangle.shading.has_depth else kind != .off;
            const second_here = kind == .second or kind == .second_or_equal;
            // The pixel at a time way too, since 1.107: it wrote each as it
            // tested it before, a dropped pixel's with the rest. Where its
            // tests wait for the function as well, they write the depth
            // themselves (`Shading.late`, `flush`).
            batch.deferred_depth = triangle.shading.discards and tested_here and !second_here and triangle.shading.depth_write;
            walk.quads(samples, tile, header, Walker{ .tile = tile, .batch = &batch, .depth = triangle.depth, .shading = triangle.shading, .face = triangle.face }, Walker.run);
            batch.flush(samples, Kept);
        }

        /// A row's runs as the walk hands them on: its one, or one for
        /// each sample.
        const Runs = if (samples == 1) Span else [samples]Span;

        /// A row's depth at the column its quads start at: a pixel's
        /// centre's at one sample a pixel, each sample's at four
        /// (`sampleDepths`, since 1.105).
        const Depths = if (samples == 1) i64 else @Vector(samples, i64);
        const no_depths: Depths = if (samples == 1) 0 else @splat(0);

        /// What the walk goes by over a triangle's rows in a tile.
        const Walker = struct {
            tile: *const Tile,
            batch: *Batch,
            depth: setup.Depth,
            shading: *const Shading,
            face: u8,

            /// Rows `y` and `y + 1`, the quads from the even column at or
            /// left of the first pixel of either run to past the last of
            /// either. At four samples a pixel, of any sample's run: a
            /// quad's samples are cut to the draw's sample mask and
            /// tested each in its own planes (`samplesTested`, since
            /// 1.105), its pixels with any left are shaded, and their
            /// colours go into those samples' planes alone
            /// (`Batch.masks`).
            inline fn run(walker: Walker, y: u32, upper_runs: Runs, lower_runs: Runs) void {
                // This runs for every quad: its numbers are held inside
                // their ranges, and the checks would cost more than the
                // work.
                @setRuntimeSafety(false);
                // The pixels the rows hold any sample of: what the quads
                // are looked for in, and the depth is read from.
                const upper = if (samples == 1) upper_runs else walk.hullOf(upper_runs);
                const lower = if (samples == 1) lower_runs else walk.hullOf(lower_runs);
                const first = if (upper.empty()) lower.left else if (lower.empty()) upper.left else @min(upper.left, lower.left);
                const end = @max(upper.right, lower.right);
                var x = first & ~@as(u32, 1);
                const tested = if (kind == .stencil) walker.shading.has_depth else kind != .off;
                const step = if (tested) walker.depth.step else 0;
                const free = kind == .stencil and walker.shading.clamp != null;
                // Each row's depth at the quads' first column: at four
                // samples a pixel each sample's, at its own place in the
                // pixel and from where its own run starts (since 1.105).
                var z_upper: Depths = if (tested) (if (samples == 1) walker.rowDepth(upper, x, y, free) else walker.sampleDepths(upper_runs, x, y, free)) else no_depths;
                var z_lower: Depths = if (tested) (if (samples == 1) walker.rowDepth(lower, x, y + 1, free) else walker.sampleDepths(lower_runs, x, y + 1, free)) else no_depths;
                const depths = walker.tile.depthRow(Kept, y);
                const second = kind == .second or kind == .second_or_equal;
                const write = tested and !second and walker.shading.depth_write;
                // The batch's count held here while the row is walked:
                // in memory it would be read again after every quad
                // stored.
                const batch = walker.batch;
                var count = batch.count;
                defer batch.count = count;
                const sample_bits = walker.shading.sample_bits;
                const two_steps: Depths = if (samples == 1) 2 *% step else @splat(2 *% step);
                while (x < end) : ({
                    x += 2;
                    z_upper +%= two_steps;
                    z_lower +%= two_steps;
                }) {
                    var mask: u16 = if (samples == 1) 0 else walk.sampleMask(upper_runs, lower_runs, x) & sample_bits;
                    const sampled = mask;
                    const covered = if (samples > 1) walk.pixelsOf(mask) else @as(u4, @intFromBool(upper.holds(x))) | @as(u4, @intFromBool(upper.holds(x + 1))) << 1 |
                        @as(u4, @intFromBool(lower.holds(x))) << 2 | @as(u4, @intFromBool(lower.holds(x + 1))) << 3;
                    var kept = covered;
                    if (samples > 1) {
                        // The pixels shaded are those with a sample left
                        // once each is tested (since 1.105).
                        if (kind == .stencil or tested) {
                            mask = walker.samplesTested(x, y, mask, z_upper, z_lower, step, write, count);
                            kept = walk.pixelsOf(mask);
                        }
                    } else if (kind == .stencil) {
                        // A draw that clamps walks the triangle's own
                        // plane and holds each pixel's depth inside the
                        // viewport's range as it reads it; one that cuts
                        // at the near plane never had a depth outside the
                        // range to hold.
                        const near = if (!tested) [4]u64{ 0, 0, 0, 0 } else if (walker.shading.clamp) |range| [4]u64{
                            held(z_upper, range),
                            held(z_upper +% step, range),
                            held(z_lower, range),
                            held(z_lower +% step, range),
                        } else [4]u64{ units(z_upper), units(z_upper +% step), units(z_lower), units(z_lower +% step) };
                        if (walker.shading.late) {
                            // Tested once the function has run, at these.
                            inline for (0..4) |i| batch.depths[count][i] = @truncate(near[i]);
                        } else {
                            kept = stenciled(walker.shading, walker.face, x, covered, near, walker.tile.stencilRow(y), depths, !batch.deferred_depth);
                            if (batch.deferred_depth) {
                                inline for (0..4) |i| batch.depths[count][i] = @truncate(near[i]);
                            }
                        }
                    } else if (tested) {
                        const near = [4]u64{ units(z_upper), units(z_upper +% step), units(z_lower), units(z_lower +% step) };
                        if (second) {
                            kept = prepass.keep(walker.tile, kind == .second_or_equal, x, y, covered, near, depths);
                        } else inline for (0..4) |i| {
                            if (kept >> i & 1 != 0 and !walker.passes(near[i], depths[offset(i) + x])) kept &= ~(@as(u4, 1) << i);
                        }
                        if (write) {
                            if (batch.deferred_depth) {
                                inline for (0..4) |i| batch.depths[count][i] = @truncate(near[i]);
                            } else inline for (0..4) |i| {
                                if (kept >> i & 1 != 0) depths[offset(i) + x] = @truncate(near[i]);
                            }
                        }
                    }
                    if (kept == 0) continue;
                    batch.quads[count] = .{ .x = @intCast(x), .y = @intCast(y), .covered = covered, .kept = kept };
                    if (samples > 1) {
                        batch.masks[count] = mask;
                        batch.coverage[count] = sampled;
                    }
                    count += 1;
                    if (count == batch_quads) {
                        batch.count = count;
                        batch.flush(samples, Kept);
                        count = 0;
                    }
                }
            }

            /// A row's depth at column `x`: from where its run starts,
            /// stepped back. 0 for a row with nothing in it. `free` leaves
            /// it outside the depth's range, for a draw that holds each
            /// pixel's own inside the viewport's.
            inline fn rowDepth(walker: Walker, span: Span, x: u32, y: u32, free: bool) i64 {
                if (span.empty()) return 0;
                const tile = walker.tile;
                const column = tile.x + span.left;
                const row = tile.y + y;
                const start = if (free) walker.depth.atFree(column, row) else walker.depth.at(column, row);
                return start -% @as(i64, span.left - x) *% walker.depth.step;
            }

            inline fn passes(walker: Walker, near: u64, kept: Kept) bool {
                return switch (kind) {
                    .off => true,
                    .less => near < kept,
                    .less_or_equal => near <= kept,
                    .second, .second_or_equal, .stencil => unreachable,
                    .masked => byOrder(walker.shading.compare, near, kept),
                };
            }

            /// Each sample's depth along a row at column `x`, at its own
            /// place in the pixel: from where its own run starts, stepped
            /// back, as `rowDepth` steps a centre's. llvmpipe interpolates
            /// the depth at each sample to test it (lp_state_fs.c:946-956).
            /// 0 for a sample with nothing in the row. (Since 1.105.)
            inline fn sampleDepths(walker: Walker, runs: Runs, x: u32, y: u32, free: bool) Depths {
                var made = no_depths;
                inline for (0..samples, comptime setup.sampleOffsets(samples)) |sample, offset_of| {
                    const span = runs[sample];
                    if (!span.empty()) {
                        const column = walker.tile.x + span.left;
                        const row = walker.tile.y + y;
                        const start = if (free) walker.depth.atSampleFree(column, row, offset_of) else walker.depth.atSample(column, row, offset_of);
                        made[sample] = start -% @as(i64, span.left - x) *% walker.depth.step;
                    }
                }
                return made;
            }

            /// The samples `mask` of the quad at column `x` tested, each in
            /// its own planes of the depth and the stencil and at its own
            /// depth, as llvmpipe tests them a sample at a time
            /// (lp_state_fs.c:907-1050): those that pass. A depth that
            /// passes is written as `run` writes a pixel's, or held in the
            /// tile's `batch_depths` for after the fragment function
            /// (`Batch.putDepths`). (Since 1.105.)
            inline fn samplesTested(walker: Walker, x: u32, y: u32, mask: u16, z_upper: Depths, z_lower: Depths, step: i64, write: bool, count: u32) u16 {
                const tested = if (kind == .stencil) walker.shading.has_depth else kind != .off;
                var passed: u16 = 0;
                inline for (0..samples) |sample| {
                    const bits: u4 = @truncate(mask >> (4 * sample));
                    if (bits != 0) {
                        const near = walker.nearOf(z_upper[sample], z_lower[sample], step, tested);
                        const depths = walker.tile.depthRowOf(Kept, sample, y);
                        var kept = bits;
                        if (kind == .stencil) {
                            const holding = &walker.tile.batch_depths.?[count];
                            if (walker.shading.late) {
                                // Tested once the function has run, at these.
                                inline for (0..4) |i| holding[4 * sample + i] = @truncate(near[i]);
                            } else {
                                kept = stenciled(walker.shading, walker.face, x, bits, near, walker.tile.stencilRowOf(sample, y), depths, !walker.batch.deferred_depth);
                                if (walker.batch.deferred_depth) {
                                    inline for (0..4) |i| holding[4 * sample + i] = @truncate(near[i]);
                                }
                            }
                        } else {
                            inline for (0..4) |i| {
                                if (kept >> i & 1 != 0 and !walker.passes(near[i], depths[offset(i) + x])) kept &= ~(@as(u4, 1) << i);
                            }
                            if (write) {
                                if (walker.batch.deferred_depth) {
                                    inline for (0..4) |i| walker.tile.batch_depths.?[count][4 * sample + i] = @truncate(near[i]);
                                } else inline for (0..4) |i| {
                                    if (kept >> i & 1 != 0) depths[offset(i) + x] = @truncate(near[i]);
                                }
                            }
                        }
                        passed |= @as(u16, kept) << (4 * sample);
                    }
                }
                return passed;
            }

            /// A quad's four depths in whole units, from its rows' at its
            /// left column: held inside the viewport's range for a draw
            /// that clamps, and 0 for one that tests no depth, as `run`
            /// takes a pixel's. (Since 1.105.)
            inline fn nearOf(walker: Walker, z_upper: i64, z_lower: i64, step: i64, tested: bool) [4]u64 {
                if (!tested) return .{ 0, 0, 0, 0 };
                if (kind == .stencil) {
                    if (walker.shading.clamp) |range| return .{ held(z_upper, range), held(z_upper +% step, range), held(z_lower, range), held(z_lower +% step, range) };
                }
                return .{ units(z_upper), units(z_upper +% step), units(z_lower), units(z_lower +% step) };
            }
        };
    };
}

/// The stencil test and then the depth test for a quad's pixels at column
/// `x`, each keeping what it should: the pixels kept. `values` and
/// `depths` are the row's stencil and depth, the sample's under test at
/// four samples a pixel (since 1.105), and `seen` the triangle's face. A
/// depth that passes is written with `write_depth`; without, it is held
/// for after the fragment function (`Batch.putDepths`, since 1.107).
/// `depths` are the tile's as it keeps them, of 16 bits or of 32 (since
/// 1.223).
inline fn stenciled(shading: *const Shading, seen: u8, x: u32, covered: u4, near: [4]u64, values: [*]u8, depths: anytype, write_depth: bool) u4 {
    const face = &shading.stencil[seen];
    var kept: u4 = 0;
    inline for (0..4) |i| {
        if (covered >> i & 1 != 0) {
            const value = &values[offset(i) + x];
            // The depth bounds test is of the depth already there and
            // comes before the stencil's, so a pixel it drops leaves the
            // stencil as it is.
            const in_bounds = if (shading.bounds) |bounds| within(depths[offset(i) + x], bounds) else true;
            if (!in_bounds) {
                // Dropped, and nothing written.
            } else if (!face.passes(value.*)) {
                value.* = face.after(face.fail, value.*);
            } else if (shading.has_depth and !byOrder(shading.compare, near[i], depths[offset(i) + x])) {
                value.* = face.after(face.depth_fail, value.*);
            } else {
                if (shading.depth_write and write_depth) depths[offset(i) + x] = @truncate(near[i]);
                value.* = face.after(face.pass, value.*);
                kept |= @as(u4, 1) << i;
            }
        }
    }
    return kept;
}

inline fn units(z: i64) u64 {
    return @as(u64, @bitCast(z)) >> setup.Depth.fraction;
}

/// A depth walked outside the range held inside `range`, in whole units:
/// what a draw that clamps reads at a pixel. The shift is signed, so a
/// depth in front of the viewport's nearest is below it and comes out as
/// the nearest rather than wrapping round.
inline fn held(z: i64, range: [2]u64) u64 {
    const whole = z >> setup.Depth.fraction;
    const low: i64 = @intCast(range[0]);
    const high: i64 = @intCast(range[1]);
    return @intCast(@min(@max(whole, low), high));
}

/// Alpha to coverage's thresholds, in eighths of one sample's share of a
/// pixel, by its place: (x & 1) | (y & 1) << 1. lavapipe's standard 2 x 2
/// ordered dither (lp_state_fs.c:416-422). (Since 1.108.)
const dither = [4]u32{ 1, 5, 7, 3 };

/// Pixel `i` of a quad - left, right, then the same a row down - from its
/// top left, in a tile's rows.
inline fn offset(comptime i: u32) u32 {
    return (i >> 1) * tile_size + (i & 1);
}

/// A triangle's quads in a tile on their way to the fragment function,
/// and what it is given with them.
const Batch = struct {
    count: u32,
    tile: *const Tile,
    shading: *const Shading,
    fragments: shader.Fragments,
    quads: [batch_quads]shader.Quad,
    /// Each quad's samples at four samples a pixel, bit 4s + i sample s
    /// of its pixel i (`walk.sampleMask`, cut to `Shading.sample_bits`),
    /// and since 1.105 to those that passed the depth and stencil tests:
    /// the planes its colours go into. Not written at one. (Since
    /// 1.103.)
    masks: [batch_quads]u16,
    colors: [batch_quads][4]u32 align(8),
    /// Each quad's four depths, held while the fragment function runs where
    /// it may drop pixels: written after it, for those it left. At one
    /// sample a pixel; at four the tile's `batch_depths` hold sixteen a
    /// quad (since 1.105). In the depth's units, 32 bits each (since
    /// 1.223).
    depths: [batch_quads][4]u32,
    /// What a function that writes SampleMask writes,
    /// `shader.Fragments.sample_masks` (since 1.282).
    sample_masks: [batch_quads][4]u32,
    /// Each quad's samples covered at four samples a pixel, as `masks`
    /// starts before the tests cut it: `shader.Fragments.coverage`, which
    /// SampleMaskIn reads. Not written at one. (Since 1.282.)
    coverage: [batch_quads]u16,
    /// Whether that is what happens, worked out once a triangle.
    deferred_depth: bool,
    /// The face of the triangle seen, for the tests made after the
    /// fragment function (`testLate`, since 1.107).
    face: u8,
    /// The triangle's planes moved to the tile's top left, where their
    /// numbers are smallest.
    planes: [1 + most_varyings]shader.Plane,
    /// The colour attachment being drawn into as this tile holds it, for
    /// a subpass that reads what it draws: what `shader.Fragments.target`
    /// points at, written only for such a part so that every other
    /// batch starts no differently than it did (since 1.65).
    target: shader.Attachment,

    fn start(batch: *Batch, tile: *const Tile, triangle: *const Triangle) void {
        const shading = triangle.shading;
        const across: f32 = @floatFromInt(@as(i64, tile.x) - triangle.header.left);
        const down: f32 = @floatFromInt(@as(i64, tile.y) - triangle.header.top);
        const given = triangle.planes();
        for (batch.planes[0..shading.plane_count], given[0..shading.plane_count]) |*plane, from| {
            plane.* = from;
            plane.origin += from.dx * across + from.dy * down;
        }
        // How much 1 / w changes a pixel aslant, against the least it is
        // at a quad's centre in the tile: no less than at the tile's
        // corners, nor than inside the triangle, and a centre is less than
        // a pixel aslant from a pixel inside. A NaN divides.
        const inverse_w = batch.planes[0];
        const change = @abs(inverse_w.dx) + @abs(inverse_w.dy);
        const last: f32 = tile_size - 1;
        const corners = inverse_w.origin + @min(0, inverse_w.dx * last) + @min(0, inverse_w.dy * last);
        const least = @max(corners, triangle.least_inverse_w) - change;
        batch.count = 0;
        batch.tile = tile;
        batch.shading = shading;
        batch.face = triangle.face;
        batch.fragments = .{
            .quads = &batch.quads,
            .count = 0,
            .colors = &batch.colors,
            .planes = &batch.planes,
            .plane_count = shading.plane_count,
            .x = tile.x,
            .y = tile.y,
            .exact = !(least > 0 and change <= least * newton_change),
            .resources = shading.resources,
            // What the function writes, whatever the planes: what it
            // writes as its one colour has its batch's room still where a
            // frame has no colour attachment, and goes no further (since
            // 1.113); and so does one past the frame's planes (since
            // 1.230).
            .output_count = shading.output_count,
            .front_facing = triangle.face == 0,
            // The batch's own depths, which hold the walk's until the
            // function writes its own over them (`takeDepths`): at four
            // samples a pixel the walk holds its in the tile's
            // `batch_depths` and these are free (since 1.281).
            .depths = @ptrCast(&batch.depths),
            .sample_masks = &batch.sample_masks,
            // The samples each covers, at four samples a pixel (since
            // 1.282).
            .coverage = if (tile.samples > 1) &batch.coverage else null,
            // The samples left when the function is called, and the
            // pipeline's mask: where a varying decorated Centroid is
            // taken (since 1.285).
            .tested = if (tile.samples > 1) &batch.masks else null,
            .pipeline_sample_mask = shading.sample_mask,
        };
        // A point's coordinate, moved to the tile's corner as the planes
        // are (since 1.280).
        if (shading.points) for (&batch.fragments.point, given[shading.plane_count..][0..2]) |*plane, from| {
            plane.* = from;
            plane.origin += from.dx * across + from.dy * down;
        };
        // A function that writes several colours at once writes them one
        // after another, so they go in the one run the tile keeps for its
        // part; the one colour a draw usually writes stays on the stack,
        // where it always was. (Since 1.51.)
        if (shading.output_count > 1) batch.fragments.colors = tile.extra_colors.?;
        // Where a function that writes floats or whole numbers writes
        // them: the part's room for them, every attachment's after the one
        // before (since 1.226).
        if (tile.batch_values) |values| batch.fragments.values = values;
        // A subpass that reads the attachment it draws into is given the
        // tile's own pixels for it, where they already are: the first
        // plane, which is what the function writes as `colors`. Its rows
        // begin at the tile's corner, so a pixel is read at its own place
        // on the attachment, as it is for one an earlier subpass drew.
        // (Since 1.64, through `shader.Fragments.input` since 1.65.)
        if (shading.drawn) |pixels| {
            // One the tiles keep in its own bytes is read as those, from
            // its own plane (since 1.226).
            if (tile.texels[0] != .none) {
                const bytes = tile.texels[0].bytes();
                batch.target = .{
                    .bytes = tile.texelPlane(0, 0),
                    .pitch = tile_size * bytes,
                    .width = tile_size,
                    .height = tile_size,
                    .format = tile.texels[0],
                    .left = tile.x,
                    .top = tile.y,
                    .samples = tile.samples,
                    .sample_bytes = target_zig.texel_plane_words * @sizeOf(u32),
                    .others = if (tile.samples > 1) tile.texelPlane(0, 1) else null,
                };
                batch.fragments.drawn = pixels;
                batch.fragments.target = &batch.target;
                return;
            }
            batch.target = .{
                .bytes = @ptrCast(tile.plane(0)),
                .pitch = tile_size * @sizeOf(u32),
                .width = tile_size,
                .height = tile_size,
                .format = .bgra8888,
                .left = tile.x,
                .top = tile.y,
                // Of four samples, the others in the tile's own planes of
                // them (`Tile.samplePlane`, since 1.111).
                .samples = tile.samples,
                .sample_bytes = tile_size * tile_size * @sizeOf(u32),
                .others = if (tile.sample_planes) |planes| @ptrCast(planes) else null,
            };
            batch.fragments.drawn = pixels;
            batch.fragments.target = &batch.target;
        }
    }

    /// The quads gathered coloured by the fragment function, and the
    /// pixels kept put into the tile: into each of its `samples`
    /// samples' planes, at more than one, under that sample's bits.
    fn flush(batch: *Batch, comptime samples: u32, comptime Kept: type) void {
        if (batch.count == 0) return;
        batch.fragments.count = batch.count;
        batch.shading.fragment(&batch.fragments);
        if (batch.shading.alpha_to_coverage) batch.coverByAlpha(samples);
        // After the coverage, which reads the alpha the function wrote
        // (lp_state_fs.c:1216-1230, after :1180-1214).
        if (batch.shading.alpha_to_one) batch.alphaToOne();
        // The samples it kept of its SampleMask (lp_state_fs.c:1232-1256,
        // after the alpha; since 1.282).
        if (batch.shading.writes_sample_mask) batch.coverBySampleMask(samples);
        // The depths it wrote, which the tests are made at (since 1.281).
        if (batch.shading.writes_depth) batch.takeDepths(samples);
        // After it, not before: the quads' `kept` is what the function left.
        if (batch.shading.late) {
            batch.testLate(samples, Kept);
        } else if (batch.deferred_depth) batch.putDepths(samples, Kept);
        if (batch.shading.fragments != null or batch.shading.samples != null) batch.countPixels(samples);
        // The colours the function wrote: each location's `count` of them
        // after the one before (`shader.Fragments.colorsOf`), and each
        // plane given its location's, blended its own way (since 1.51).
        // None where the frame has no colour attachment: llvmpipe's
        // blending is a loop over its colour buffers, of which there are
        // none (lp_state_fs.c:3618-3622, since 1.113). And none into a
        // plane whose location the function writes nothing at: llvmpipe
        // blends colour buffer i only where it blends, has a logic op, or
        // the shader has an output there (lp_state_fs.c:3618-3623), facet
        // having it blend no colour it was not given (since 1.230; every
        // plane past the function's took its last until then).
        var plane: u32 = 0;
        while (plane < batch.shading.color_count) : (plane += 1) {
            const location = batch.shading.locations[plane];
            if (location >= batch.shading.output_count) continue;
            const blend = if (plane == 0) batch.shading.blend else batch.shading.more_blends[plane - 1];
            const mixing = if (plane == 0) &batch.shading.mixing else &batch.shading.more_mixings[plane - 1];
            batch.putOutput(samples, plane, location, blend, mixing);
        }
        batch.count = 0;
    }

    /// The colours the function wrote at `location`, 0xAARRGGBB or four
    /// words a pixel, put into plane `output` of the tile (the location
    /// being the plane's own until 1.230): one the tile
    /// keeps in its own bytes blended in floats (`putTexels`), and one it
    /// keeps as 0xAARRGGBB given the function's floats as that where it
    /// wrote floats. (Since 1.226; `putAt` alone until then.)
    inline fn putOutput(batch: *Batch, comptime samples: u32, output: u32, location: u32, blend: pipeline.Blend, mixing: *const pipeline.Mixing) void {
        // Floats, or whole numbers (since 1.227): four words a pixel
        // either way, which the attachment's format says how to read.
        // What the function wrote at the plane's location (since 1.230).
        const floats = batch.shading.written != .colors;
        const colors = batch.fragments.colors + location * batch.count;
        const values = batch.fragments.values + location * batch.count;
        if (batch.tile.texels[output] != .none) return batch.putTexels(samples, output, blend, mixing, colors, values, floats);
        if (floats) colorsOfValues(values, colors, batch.count);
        batch.putAt(samples, output, blend, mixing, colors);
    }

    /// `count` quads' four floats a pixel as 0xAARRGGBB, each held to 0 to
    /// 1 and rounded to the nearest of 255, as Vulkan converts a float to
    /// an 8-bit UNORM channel ("Conversion from Floating-Point to
    /// Normalized Fixed-Point"). (Since 1.226.)
    fn colorsOfValues(values: [*]const [4][4]u32, colors: [*][4]u32, count: u32) void {
        for (values[0..count], colors[0..count]) |*quad, *into| {
            for (quad, into) |words, *color| {
                var made: u32 = 0;
                for (words, [4]u5{ 16, 8, 0, 24 }) |word, shift| made |= byteOf(@bitCast(word)) << shift;
                color.* = made;
            }
        }
    }

    /// A float as a byte of 0 to 255, held to 0 to 1 and a NaN as 0.
    /// (Since 1.226.)
    inline fn byteOf(value: f32) u32 {
        const inside = if (value >= 0) @min(value, 1) else 0;
        return @intFromFloat(@round(inside * 255));
    }

    /// Colour attachment `output`'s pixels into its plane the tile keeps
    /// in its own bytes (`Tile.texels`), at each of its samples: what is
    /// there read as floats, the function's colour - its floats, or its
    /// 0xAARRGGBB as 0 to 1 - blended against it as the mixing says, and
    /// the result written back in the format. That is llvmpipe's blend
    /// into a surface of its own format: the destination fetched and
    /// converted, the blend in floats, and the result converted back and
    /// stored under the colour mask (`generate_unswizzled_blend`,
    /// src/gallium/drivers/llvmpipe/lp_state_fs.c), the source and the
    /// constant held to 0 to 1 first for a format of those, and an sRGB
    /// one blended in linear terms. (Since 1.226.)
    fn putTexels(batch: *Batch, comptime samples: u32, output: u32, blend: pipeline.Blend, mixing: *const pipeline.Mixing, colors: [*][4]u32, values: [*][4][4]u32, floats: bool) void {
        const tile = batch.tile;
        const format = tile.texels[output];
        if (target_zig.wholeTexels(format)) return batch.putWholes(samples, output, blend, mixing, colors, values, floats);
        const of_one = format.kind() != .sfloat;
        inline for (0..samples) |sample| {
            for (batch.quads[0..batch.count], 0..) |quad, k| {
                const bits = batch.bitsOf(samples, sample, k);
                if (bits == 0) continue;
                inline for (0..4) |i| {
                    if (bits >> i & 1 != 0) {
                        const down: u32 = i >> 1;
                        const across: u32 = i & 1;
                        var row = shader.Texels{ .bytes = tile.texelRow(output, sample, @as(u32, quad.y) + down), .count = tile_size, .format = format, .writable = true };
                        const x = @as(u32, quad.x) + across;
                        const given = if (floats) floatsOfWords(values[k][i]) else partsOfColor(colors[k][i]);
                        row.set(x, if (blend == .off) given else mixing.mixedFloats(given, row.at(x), of_one));
                    }
                }
            }
        }
    }

    /// The same for an attachment of whole numbers: the function's four
    /// words taken as the numbers they are, signed where the format is,
    /// as llvmpipe takes a pure integer format's outputs, which were
    /// "ints or uints disguised as floats" (lp_state_fs.c:2738-2753), and
    /// put into the format held to what each channel holds. A function
    /// that writes 0xAARRGGBB gives its bytes as the numbers 0 to 255.
    /// Never blended (CreateGraphicsPipelines refuses that, as lavapipe
    /// turns it off), and the colour mask kept: a channel it leaves out
    /// keeps the number it had. (Since 1.227.)
    fn putWholes(batch: *Batch, comptime samples: u32, output: u32, blend: pipeline.Blend, mixing: *const pipeline.Mixing, colors: [*][4]u32, values: [*][4][4]u32, words: bool) void {
        const tile = batch.tile;
        const format = tile.texels[output];
        const signed = format.kind() == .sint;
        inline for (0..samples) |sample| {
            for (batch.quads[0..batch.count], 0..) |quad, k| {
                const bits = batch.bitsOf(samples, sample, k);
                if (bits == 0) continue;
                inline for (0..4) |i| {
                    if (bits >> i & 1 != 0) {
                        const down: u32 = i >> 1;
                        const across: u32 = i & 1;
                        var row = shader.Texels{ .bytes = tile.texelRow(output, sample, @as(u32, quad.y) + down), .count = tile_size, .format = format, .writable = true };
                        const x = @as(u32, quad.x) + across;
                        var given: [4]i64 = undefined;
                        if (words) {
                            for (&given, values[k][i]) |*whole, word| whole.* = if (signed) @as(i32, @bitCast(word)) else word;
                        } else {
                            for (&given, [4]u5{ 16, 8, 0, 24 }) |*whole, shift| whole.* = colors[k][i] >> shift & 0xFF;
                        }
                        if (blend != .off) {
                            const under = row.intAt(x);
                            inline for (0..4, [4]u32{ 0x00FF_0000, 0x0000_FF00, 0x0000_00FF, 0xFF00_0000 }) |c, mask_bits| {
                                if (mixing.mask & mask_bits == 0) given[c] = under[c];
                            }
                        }
                        row.setInt(x, given);
                    }
                }
            }
        }
    }

    /// Four words as the floats they hold. (Since 1.226.)
    inline fn floatsOfWords(words: [4]u32) [4]f32 {
        return .{ @bitCast(words[0]), @bitCast(words[1]), @bitCast(words[2]), @bitCast(words[3]) };
    }

    /// 0xAARRGGBB as red, green, blue and alpha, 0 to 1. (Since 1.226.)
    inline fn partsOfColor(color: u32) [4]f32 {
        var parts: [4]f32 = undefined;
        for (&parts, [4]u5{ 16, 8, 0, 24 }) |*part, shift| part.* = @as(f32, @floatFromInt(color >> shift & 0xFF)) / 255;
        return parts;
    }

    /// What a query counts of a batch: the pixels the fragment function was
    /// called for, all four of every quad as a GPU shades them, and those
    /// that passed the tests and it did not drop - at four samples a
    /// pixel, their samples covered, as llvmpipe counts each sample's mask
    /// (lp_state_fs.c:1017-1021, :1443-1448; since 1.103). Only for a draw
    /// a query is counting, and once a batch rather than once a pixel.
    fn countPixels(batch: *Batch, comptime samples: u32) void {
        const shading = batch.shading;
        const part = batch.tile.part;
        countUp(shading.fragments, part, @as(u32, batch.count) * 4);
        if (shading.samples) |at| {
            var passed: u32 = 0;
            if (samples == 1) {
                for (batch.quads[0..batch.count]) |quad| passed += @popCount(quad.kept);
            } else for (batch.quads[0..batch.count], batch.masks[0..batch.count]) |quad, mask| {
                // The pixels kept, once for each sample's four bits.
                passed += @popCount(mask & @as(u16, quad.kept & 0xF) * 0x1111);
            }
            countUp(at, part, passed);
        }
    }

    /// `by` added to one of a query's counters, in the lane of the part
    /// drawing the tile: no other part adds to it, so it needs no atomic
    /// add, which a 32-bit machine has not got for 64 bits. A 64-bit one
    /// writes it whole, for a program reading a partial count while it is
    /// added to (query/_query.zig, since 1.122).
    inline fn countUp(counter: ?[*]u64, part: u32, by: u32) void {
        const at = counter orelse return;
        if (by == 0) return;
        const lane = &at[part];
        if (comptime @bitSizeOf(usize) >= 64) {
            @atomicStore(u64, lane, @atomicLoad(u64, lane, .monotonic) + by, .monotonic);
        } else lane.* += by;
    }

    /// The depths of the pixels the fragment function left, for a form that
    /// may drop them. At more than one sample a pixel, those of each
    /// sample that passed of the pixels left, from the tile's
    /// `batch_depths`, as llvmpipe writes each sample's depth after its
    /// shader under that sample's mask ANDed with the shader's
    /// (lp_state_fs.c:1321-1334, :1426-1440; since 1.105).
    inline fn putDepths(batch: *Batch, comptime samples: u32, comptime Kept: type) void {
        @setRuntimeSafety(false);
        if (samples == 1) {
            const depths = batch.tile.depthPlane(Kept, 0);
            for (batch.quads[0..batch.count], batch.depths[0..batch.count]) |quad, near| {
                const at = depths + @as(u32, quad.y) * tile_size + quad.x;
                inline for (0..4) |i| {
                    if (quad.kept >> i & 1 != 0) at[offset(i)] = @truncate(near[i]);
                }
            }
            return;
        }
        const kept_depths = batch.tile.batch_depths.?;
        for (batch.quads[0..batch.count], 0..) |quad, k| {
            inline for (0..samples) |sample| {
                const at = batch.tile.depthPlane(Kept, sample) + @as(u32, quad.y) * tile_size + quad.x;
                const bits = batch.bitsOf(samples, sample, k);
                inline for (0..4) |i| {
                    if (bits >> i & 1 != 0) at[offset(i)] = @truncate(kept_depths[k][4 * sample + i]);
                }
            }
        }
    }

    /// Each quad's pixels cut to those colour 0's alpha keeps at one
    /// sample a pixel, and its samples at four (`masks`): lavapipe's alpha
    /// to coverage, which always dithers (lvp_execute.c:1139-1142). The
    /// alpha, less a threshold of a 2 x 2 ordered dither by the pixel's
    /// place on the surface (`dither`, lp_state_fs.c:408-444; in eighths
    /// of one sample's share), keeps sample s of n where it is above s / n
    /// (:447-474, :1207-1211), and at one sample the pixel where it is
    /// above 0 (lp_bld_blend.c:342-365, lp_state_fs.c:1193-1197). The
    /// function writes an 8-bit alpha `a`, so this is the same test in
    /// integers: sample s kept where 8na > 255k + 2040s. (Since 1.108.)
    fn coverByAlpha(batch: *Batch, comptime samples: u32) void {
        @setRuntimeSafety(false);
        const colors = batch.fragments.colors;
        // Or of the floats a function wrote, as the byte they come to
        // (since 1.226).
        const floats = batch.shading.written == .floats;
        for (batch.quads[0..batch.count], 0..) |*quad, k| {
            // A quad's column on the surface is even - the grid's left is
            // on a cache line (target.zig, `Grid.over`) - and its row is
            // the area's, which may be odd.
            const row = batch.fragments.y + quad.y;
            var keep: u16 = 0;
            inline for (0..4) |i| {
                const alpha = if (floats) byteOf(@bitCast(batch.fragments.values[k][i][3])) else colors[k][i] >> 24;
                const parity = (i & 1) | ((row + (i >> 1)) & 1) << 1;
                inline for (0..samples) |sample| {
                    if (8 * samples * alpha > 255 * dither[parity] + 2040 * sample) keep |= @as(u16, 1) << (4 * sample + i);
                }
            }
            if (samples == 1) {
                quad.kept &= @truncate(keep);
            } else batch.masks[k] &= keep;
        }
    }

    /// Each quad's pixels cut to those the sample mask the function wrote
    /// keeps (`shader.Fragments.sample_masks`), SampleMask. At one sample
    /// a pixel a pixel is kept where bit 0 is set, as lavapipe's
    /// no_ms_sample_mask_out has llvmpipe kill it where it is not
    /// (lvp_execute.c:6365, lp_state_fs.c:1242-1246); at four sample s of
    /// pixel i is kept where bit s is, as llvmpipe ANDs each sample's mask
    /// with that bit (:1339-1350). Under early tests the depth was written
    /// in the walk, and only the colours are cut, as llvmpipe ANDs it in
    /// after the depth there (:1452-1466). (Since 1.282.)
    fn coverBySampleMask(batch: *Batch, comptime samples: u32) void {
        @setRuntimeSafety(false);
        for (batch.quads[0..batch.count], batch.sample_masks[0..batch.count], 0..) |*quad, written, k| {
            var keep: u16 = 0;
            inline for (0..4) |i| {
                inline for (0..samples) |sample| {
                    if (written[i] >> sample & 1 != 0) keep |= @as(u16, 1) << (4 * sample + i);
                }
            }
            if (samples == 1) {
                quad.kept &= @truncate(keep);
            } else batch.masks[k] &= keep;
        }
    }

    /// Each colour the function wrote given an alpha of one
    /// (`alpha_to_one_enable`, since 1.265): at each location it writes,
    /// 0xFF as the byte of 0xAARRGGBB, and 1.0's word as the fourth of
    /// four words a pixel, whatever the words are, as llvmpipe stores
    /// 1.0 into each colour output's alpha (lp_state_fs.c:1216-1230) and
    /// v3dv's program writes it into the TLB (nir_to_vir.c:2004-2005).
    fn alphaToOne(batch: *Batch) void {
        @setRuntimeSafety(false);
        const quads = batch.shading.output_count * batch.count;
        if (batch.shading.written == .colors) {
            for (batch.fragments.colors[0..quads]) |*quad| {
                for (quad) |*color| color.* |= 0xFF00_0000;
            }
            return;
        }
        const one: u32 = @bitCast(@as(f32, 1));
        for (batch.fragments.values[0..quads]) |*quad| {
            for (quad) |*words| words[3] = one;
        }
    }

    /// The depths the fragment function wrote, its FragDepth
    /// (`shader.Fragments.depths`), made what `testLate` tests: held to 0
    /// to 1, and to the viewport's range where the draw clamps, as
    /// llvmpipe's late test takes the shader's z (lp_state_fs.c:1361-1380,
    /// `lp_build_depth_clamp` :350-404, which clamps to 0 to 1 where the
    /// format is not of floats or the device has no
    /// VK_EXT_depth_range_unrestricted, :4573-4575), in the buffer's units
    /// as the walk rounds its own (`setup.Depth.of`). At four samples a
    /// pixel each of its samples is given the pixel's, llvmpipe's z_out
    /// being the pixel's where it is not shaded a sample at a time
    /// (:1259-1268). A NaN is held to 0. (Since 1.281.)
    fn takeDepths(batch: *Batch, comptime samples: u32) void {
        @setRuntimeSafety(false);
        const written: *const [batch_quads][4]f32 = @ptrCast(&batch.depths);
        const whole = batch.shading.units;
        for (0..batch.count) |k| {
            var made: [4]u32 = undefined;
            inline for (&made, written[k]) |*into, given| {
                // @max takes 0 over a NaN.
                const held_in = @min(@max(given, 0), 1);
                var unit: u64 = @intFromFloat(@as(f64, held_in) * whole + 0.5);
                if (batch.shading.clamp) |range| unit = @min(@max(unit, range[0]), range[1]);
                into.* = @intCast(unit);
            }
            if (samples == 1) {
                batch.depths[k] = made;
            } else inline for (0..samples) |sample| {
                batch.tile.batch_depths.?[k][4 * sample ..][0..4].* = made;
            }
        }
    }

    /// The stencil and depth tests of the pixels the fragment function
    /// left, for a draw whose tests wait for it (`Shading.late`): at more
    /// than one sample a pixel, of each of their samples covered, the
    /// quad's mask cut to those that pass. As llvmpipe's late test, under
    /// the mask the shader left and at the depths taken in the walk
    /// (lp_state_fs.c:1331-1334, :1366-1424). (Since 1.107.)
    fn testLate(batch: *Batch, comptime samples: u32, comptime Kept: type) void {
        @setRuntimeSafety(false);
        const tile = batch.tile;
        if (samples == 1) {
            for (batch.quads[0..batch.count], batch.depths[0..batch.count]) |*quad, near| {
                const depths = [4]u64{ near[0], near[1], near[2], near[3] };
                quad.kept = stenciled(batch.shading, batch.face, quad.x, @truncate(quad.kept), depths, tile.stencilRow(quad.y), tile.depthRow(Kept, quad.y), true);
            }
            return;
        }
        const kept_depths = tile.batch_depths.?;
        for (batch.quads[0..batch.count], 0..) |quad, k| {
            var passed: u16 = 0;
            inline for (0..samples) |sample| {
                const bits = batch.bitsOf(samples, sample, k);
                if (bits != 0) {
                    const near = kept_depths[k][4 * sample ..][0..4];
                    const depths = [4]u64{ near[0], near[1], near[2], near[3] };
                    passed |= @as(u16, stenciled(batch.shading, batch.face, quad.x, @truncate(bits), depths, tile.stencilRowOf(sample, quad.y), tile.depthRowOf(Kept, sample, quad.y), true)) << (4 * sample);
                }
            }
            batch.masks[k] = passed;
        }
    }

    /// Colour attachment `output`'s colours put into its plane of the
    /// tile, as its own blend says, and at more than one sample a pixel
    /// into each of its samples' planes in turn, the same colour blended
    /// into each (since 1.103). (Since 1.51: before that there was the
    /// one attachment, and `put` and `putMixed` took the tile's one
    /// colour plane.)
    inline fn putAt(batch: *Batch, comptime samples: u32, output: u32, blend: pipeline.Blend, mixing: *const pipeline.Mixing, colors: [*][4]u32) void {
        inline for (0..samples) |sample| {
            const plane = batch.tile.samplePlane(output, sample);
            switch (blend) {
                .general => batch.putMixed(samples, sample, plane, mixing, colors),
                inline else => |one| batch.put(samples, sample, plane, one, colors),
            }
        }
    }

    /// The pixels of quad `k` that go into sample `sample`'s plane: those
    /// kept, and at more than one sample a pixel only those of them whose
    /// sample `sample` is covered.
    inline fn bitsOf(batch: *const Batch, comptime samples: u32, comptime sample: u32, k: usize) u8 {
        const kept = batch.quads[k].kept;
        if (samples == 1) return kept;
        return kept & @as(u8, @truncate(batch.masks[k] >> (4 * sample))) & 0xF;
    }

    inline fn put(batch: *Batch, comptime samples: u32, comptime sample: u32, pixels: [*]u32, comptime blend: pipeline.Blend, from: [*][4]u32) void {
        @setRuntimeSafety(false);
        for (batch.quads[0..batch.count], from[0..batch.count], 0..) |quad, *colors, k| {
            const at = pixels + @as(u32, quad.y) * tile_size + quad.x;
            const bits = batch.bitsOf(samples, sample, k);
            if (bits == 0xF and blend == .off) {
                // A row of a quad a store: its column is even, and its two
                // pixels are 8 bytes aligned, in the tile and here.
                const pairs: *const [2]u64 = @ptrCast(@alignCast(colors));
                inline for (0..2) |row| @as(*u64, @ptrCast(@alignCast(at + row * tile_size))).* = pairs[row];
            } else inline for (0..4) |i| {
                if (bits >> i & 1 != 0) at[offset(i)] = pipeline.blendedBy(blend, colors[i], at[offset(i)]);
            }
        }
    }

    /// As `put`, by what the attachment's Mixing says.
    fn putMixed(batch: *Batch, comptime samples: u32, comptime sample: u32, pixels: [*]u32, mixing: *const pipeline.Mixing, from: [*][4]u32) void {
        @setRuntimeSafety(false);
        for (batch.quads[0..batch.count], from[0..batch.count], 0..) |quad, *colors, k| {
            const at = pixels + @as(u32, quad.y) * tile_size + quad.x;
            const bits = batch.bitsOf(samples, sample, k);
            inline for (0..4) |i| {
                if (bits >> i & 1 != 0) at[offset(i)] = mixing.mixed(colors[i], at[offset(i)]);
            }
        }
    }
};

/// Pipeline's: how much 1 / w may change from a pixel to the next aslant
/// for a quad's centre to stand for its pixels.
const newton_change = pipeline.newton_change;

test "a batch's pixels counted for a query in the lane of the part drawing its tile alone, at one sample a pixel and at four (since 1.122)" {
    const testing = std.testing;
    var samples = [_]u64{0} ** target_zig.most_parts;
    var fragments = [_]u64{0} ** target_zig.most_parts;
    var shading: Shading = undefined;
    shading.samples = &samples;
    shading.fragments = &fragments;
    var tile: Tile = undefined;
    tile.part = 2;
    var batch: Batch = undefined;
    batch.tile = &tile;
    batch.shading = &shading;
    batch.count = 2;
    batch.quads[0].kept = 0b1011;
    batch.quads[1].kept = 0b0001;
    // Four pixels a quad called for, three and one of them kept.
    batch.countPixels(1);
    try testing.expectEqual([_]u64{ 0, 0, 8, 0 }, fragments);
    try testing.expectEqual([_]u64{ 0, 0, 4, 0 }, samples);
    // At four samples a pixel, part 1: each sample's bits of the pixels
    // kept, all sixteen of the first quad's and one of the second's.
    tile.part = 1;
    batch.masks[0] = 0xFFFF;
    batch.masks[1] = 0x0001;
    batch.countPixels(4);
    try testing.expectEqual([_]u64{ 0, 8, 8, 0 }, fragments);
    try testing.expectEqual([_]u64{ 0, 13, 4, 0 }, samples);
}
