// SPDX-License-Identifier: MIT
//! How the TMU reads a texture: each level in the layout its size says, the
//! smallest first and the largest last, and the state that tells it where
//! they are (Mesa's v3dv_image.c, v3d_tiling.c and v3dvx_image.c).
//!
//! The TMU works out the layout of a level from its size, and where the
//! smaller levels lie from where level 0 does: none of this can be chosen.
//! A 3D texture's level is its slices one after another, so a level's
//! place counts every slice of each smaller level (since 1.141).
//!   - A level no more than a microtile (64 bytes) in one direction is
//!     `lineartile`: one line of microtiles.
//!   - One no wider than 1 or 2 UIF blocks (2 x 2 microtiles) is `ublinear`:
//!     blocks in rows of that many.
//!   - Anything wider is `uif`: columns of 4 blocks, side by side, padded in
//!     height so that a column does not share the banks of the next.

const std = @import("std");
const facet = @import("sdk").facet;
const texture = facet.texture;

/// The most levels a texture here has: 8192 across, down to 1.
pub const most_levels = 14;

const microtile_bytes: u32 = 64;
const block_bytes: u32 = 4 * microtile_bytes;
const block_row_bytes: u32 = 4 * block_bytes;
const page_bytes: u32 = 4096;
const banks: u32 = 8;
const page_cache_bytes: u32 = page_bytes * banks;
const page_rows: u32 = page_bytes / block_row_bytes;
const page_cache_rows: u32 = page_cache_bytes / block_row_bytes;
const page_rows_and_a_half: u32 = page_rows * 3 / 2;
const page_cache_rows_less: u32 = page_cache_rows - page_rows_and_a_half;

pub const Kind = enum { lineartile, ublinear_1, ublinear_2, uif, uif_xor };

pub const Level = struct {
    kind: Kind,
    /// From the start of the texture's memory.
    offset: u32,
    width: u32,
    height: u32,
    /// Its height in pixels, padded as the layout has it.
    padded_height: u32,
    /// The rows of blocks it was padded by, if it is `uif`.
    block_pad: u32,
    /// Its slices, one after another: 1 but for a 3D texture's level.
    slices: u32,
    /// The bytes of one slice, from its start to the next one's.
    slice_bytes: u32,
};

pub const Layout = struct {
    /// Bytes a pixel: 1, 2 or 4.
    pixel: u32,
    /// Level 0's slices: a 3D texture's depth, and 1 for any other.
    depth: u32,
    count: u32,
    levels: [most_levels]Level,
    /// All the texture takes: to be bound on `alignment`.
    bytes: u32,
    /// Of an image of four samples a pixel (`layoutOf`'s `four`), which
    /// the TMU reads as a texture of twice its width and height (since
    /// 1.209).
    four: bool = false,
};

/// What a texture's memory has to be aligned to.
pub const alignment = page_bytes;

/// A microtile is 64 bytes whatever the texel: 8 x 8 of one byte, 8 x 4
/// of two, 4 x 4 of four, 4 x 2 of eight and 2 x 2 of sixteen (Mesa's
/// `v3d_utile_width`, `v3d_utile_height`, v3d_tiling.c:37-70). Eight and
/// sixteen since 1.241, a float texture's (`Texels.rgba16f`, `rgba32f`):
/// until then they were taken for 4 x 4, which no texture was of.
fn microtileWidth(pixel: u32) u32 {
    return switch (pixel) {
        1, 2 => 8,
        4, 8 => 4,
        else => 2,
    };
}

fn microtileHeight(pixel: u32) u32 {
    return switch (pixel) {
        1 => 8,
        2, 4 => 4,
        else => 2,
    };
}

fn minify(size: u32, level: u32) u32 {
    return @max(size >> @intCast(level), 1);
}

fn alignUp(value: u32, to: u32) u32 {
    return (value + to - 1) / to * to;
}

/// The rows of blocks a `uif` level is padded by.
fn blockPad(pixel: u32, height: u32) u32 {
    const rows = height / (2 * microtileHeight(pixel));
    const into_cache = rows % page_cache_rows;
    if (into_cache == 0) return 0;
    if (into_cache < page_rows_and_a_half) return if (rows < page_cache_rows) 0 else page_rows_and_a_half - into_cache;
    if (into_cache > page_cache_rows_less) return page_cache_rows - into_cache;
    return 0;
}

/// The layout of a texture of `count` levels, whose level 0 is `width` by
/// `height`, of `pixel` bytes each, and `depth` slices: a 3D texture's,
/// or 1 for any other, whose layers are each a texture of their own.
///
/// It is Mesa's v3d_setup_slices (src/broadcom/vulkan/v3dv_image.c:
/// 112-282). A 3D texture's level is all its slices (:174-178, :264-265),
/// as the TMU finds it from level 0's place. Until 1.141 each slice was
/// a texture of its own, as a layer is, and the TMU read a level past
/// level 0 a slice or more from where it lay.
///
/// `four` is an image of four samples a pixel, which v3dv lays out as one
/// of twice the width and twice the height, each pixel's samples a 2 x 2
/// quad of it (`sampleTexel`), and its level 0 in UIF however small, the
/// tile buffer storing all four samples only there (v3dv_image.c:136-140,
/// 180-183, `uif_top`; since 1.146). Vulkan gives such an image the one
/// level.
pub fn layoutOf(pixel: u32, width: u32, height: u32, depth: u32, count: u32, four: bool) Layout {
    var layout = Layout{ .pixel = pixel, .depth = depth, .count = count, .levels = undefined, .bytes = 0, .four = four };
    const micro_w = microtileWidth(pixel);
    const micro_h = microtileHeight(pixel);
    const block_w = 2 * micro_w;
    const block_h = 2 * micro_h;
    // From level 2 on, sizes count from a power of two.
    const pot_width = 2 * std.math.ceilPowerOfTwoAssert(u32, minify(width, 1));
    const pot_height = 2 * std.math.ceilPowerOfTwoAssert(u32, minify(height, 1));
    // And the slices from level 1 on (v3dv_image.c:132-134, 174-178).
    const pot_depth = 2 * std.math.ceilPowerOfTwoAssert(u32, minify(depth, 1));
    var offset: u32 = 0;
    var level = count;
    while (level > 0) {
        level -= 1;
        const made = &layout.levels[level];
        made.width = minify(width, level);
        made.height = minify(height, level);
        var across = if (level < 2) made.width else minify(pot_width, level);
        var down = if (level < 2) made.height else minify(pot_height, level);
        if (four) {
            across *= 2;
            down *= 2;
        }
        const uif_top = four and level == 0;
        made.block_pad = 0;
        if (!uif_top and (across <= micro_w or down <= micro_h)) {
            made.kind = .lineartile;
            across = alignUp(across, micro_w);
            down = alignUp(down, micro_h);
        } else if (!uif_top and across <= block_w) {
            made.kind = .ublinear_1;
            across = alignUp(across, block_w);
            down = alignUp(down, block_h);
        } else if (!uif_top and across <= 2 * block_w) {
            made.kind = .ublinear_2;
            across = alignUp(across, 2 * block_w);
            down = alignUp(down, block_h);
        } else {
            across = alignUp(across, 4 * block_w);
            down = alignUp(down, block_h);
            made.block_pad = blockPad(pixel, down);
            down += made.block_pad * block_h;
            made.kind = if (down / block_h % (page_cache_bytes / block_row_bytes) == 0) .uif_xor else .uif;
        }
        made.offset = offset;
        made.padded_height = down;
        made.slices = if (level < 1) depth else minify(pot_depth, level);
        made.slice_bytes = across * pixel * down;
        var taken = made.slice_bytes * made.slices;
        // The hardware puts level 1 on a page if it or a smaller one could
        // be uif_xor; the smaller ones, being powers of two, then stay so.
        if (level == 1 and across > 4 * block_w and down > page_cache_rows_less * block_h) {
            taken = alignUp(taken, page_bytes);
        }
        offset += taken;
    }
    // Level 0 on a page: what comes first is what is short of it.
    const start = alignUp(layout.levels[0].offset, page_bytes) - layout.levels[0].offset;
    for (layout.levels[0..count]) |*made| made.offset += start;
    layout.bytes = offset + start;
    return layout;
}

/// Where sample `sample` of pixel (x, y) of an image of four samples lies,
/// as a texel of the layout `layoutOf` gives it with `four`: the samples
/// across its quad and then down, as v3d's compiler fetches one
/// (`v3d_nir_lower_txf_ms_instr`, v3d_nir_lower_txf_ms.c:46-51; since
/// 1.146).
pub fn sampleTexel(x: u32, y: u32, sample: u32) [2]u32 {
    return .{ 2 * x + (sample & 1), 2 * y + (sample >> 1 & 1) };
}

/// A level's height in UIF blocks: what a store or a load into it is told
/// where it is `uif` (v3dv's padded_height_of_output_image_in_uif_blocks,
/// v3dv_image.c:247-248), and 0 for the other tilings, which need none.
pub fn blocksDown(layout: *const Layout, level: u32) u32 {
    const made = &layout.levels[level];
    return switch (made.kind) {
        .uif, .uif_xor => made.padded_height / (2 * microtileHeight(layout.pixel)),
        .lineartile, .ublinear_1, .ublinear_2 => 0,
    };
}

/// Where slice `slice` of level `level` of a 3D texture begins, from where
/// the level does: the slices one after another (v3dv_image.c:384-385,
/// v3dv_layer_offset). 0 for any other texture's level, which has one.
pub fn sliceAt(layout: *const Layout, level: u32, slice: u32) u32 {
    return slice * layout.levels[level].slice_bytes;
}

/// Where texel (x, y) of level `level` lies, from the texture's start: of
/// a 3D texture's level, in its first slice (`sliceAt`).
pub fn texelOffset(layout: *const Layout, level: u32, x: u32, y: u32) u32 {
    const made = &layout.levels[level];
    const pixel = layout.pixel;
    const micro_w = microtileWidth(pixel);
    const micro_h = microtileHeight(pixel);
    const inside = (x & (micro_w - 1)) * pixel + (y & (micro_h - 1)) * micro_w * pixel;
    const offset = switch (made.kind) {
        .lineartile => microtile_bytes * (x / micro_w + y / micro_h) + inside,
        .ublinear_1 => blocks(x, y, micro_w, micro_h, 1) + inside,
        .ublinear_2 => blocks(x, y, micro_w, micro_h, 2) + inside,
        .uif, .uif_xor => uif: {
            const block_x = x / (2 * micro_w);
            var block_y = y / (2 * micro_h);
            if (made.kind == .uif_xor and block_x / 4 & 1 != 0) block_y ^= 0x10;
            const rows = made.padded_height / (2 * micro_h);
            const number = block_x / 4 * ((rows - 1) * 4) + block_x + block_y * 4;
            break :uif number * block_bytes + inBlock(x, y, micro_w, micro_h) + inside;
        },
    };
    return made.offset + offset;
}

/// The offset of a microtile inside its block.
fn inBlock(x: u32, y: u32, micro_w: u32, micro_h: u32) u32 {
    return (if (y & micro_h != 0) @as(u32, 2 * microtile_bytes) else 0) + (if (x & micro_w != 0) microtile_bytes else 0);
}

fn blocks(x: u32, y: u32, micro_w: u32, micro_h: u32, columns: u32) u32 {
    const block_x = x / (2 * micro_w);
    const block_y = y / (2 * micro_h);
    return block_bytes * (block_y * columns + block_x) + inBlock(x, y, micro_w, micro_h);
}

// --- what the TMU is told ----------------------------------------------------

pub const texture_state_bytes = 24;
pub const sampler_state_bytes = 24;
/// Both go in memory on these: the low bits of their addresses in a
/// configuration parameter are other fields.
pub const texture_state_alignment = 16;
pub const sampler_state_alignment = 32;

const TEXTURE_R8: u64 = 0;
const TEXTURE_RGBA8: u64 = 4;
const TEXTURE_RGB565: u64 = 6;
/// D16_UNORM's, as v3dv samples it (v3dvx_formats.c:204;
/// v3d_packet.xml:354).
const TEXTURE_DEPTH_COMP16: u64 = 21;
/// X8_D24_UNORM_PACK32's, the depth in the word's top 24 bits ("X low, D
/// high"), as v3dv samples it and D24_UNORM_S8_UINT's depth
/// (v3dvx_formats.c:206, :209; v3d_packet.xml:357). (Since 1.222.)
const TEXTURE_DEPTH24_X8: u64 = 24;
/// R8G8B8A8_UINT's, which v3dv reads a view of D24_UNORM_S8_UINT's
/// stencil as, the word's low byte its red (v3dv_image.c:781-800;
/// v3d_packet.xml:407). (Since 1.240.)
const TEXTURE_RGBA8UI: u64 = 101;
/// The float formats', as v3dv samples them (v3dvx_formats.c:136, :142,
/// :181, :200-201; v3d_packet.xml:343-347, :365, :368): four halves,
/// four floats, one float, two floats of 11 bits and one of 10, and
/// three of 9 bits with an exponent they share. (Since 1.241.)
const TEXTURE_RGBA16F: u64 = 18;
/// The channels of a texture's own, as v3dv samples them: two bytes of 0
/// to 1, and 16 normalized bits a channel, one, two or four
/// (v3dvx_formats.c:137, :152, :158, :175; v3d_packet.xml:335, :343,
/// :345, :347). (Since 1.251.)
const TEXTURE_RG8: u64 = 2;
const TEXTURE_R16: u64 = 10;
const TEXTURE_RG16: u64 = 12;
const TEXTURE_RGBA16: u64 = 14;
/// And the signed ones, of 8 bits and 16, -1 to 1 a channel, as v3dv
/// samples them (v3dvx_formats.c:171, :154, :132, :176, :159, :138;
/// v3d_packet.xml:334, :336, :338, :344, :346, :348). (Since 1.253.)
const TEXTURE_R8_SNORM: u64 = 1;
const TEXTURE_RG8_SNORM: u64 = 3;
const TEXTURE_RGBA8_SNORM: u64 = 5;
const TEXTURE_R16_SNORM: u64 = 11;
const TEXTURE_RG16_SNORM: u64 = 13;
const TEXTURE_RGBA16_SNORM: u64 = 15;
/// The 2-10-10-10 word, red low and the alpha high, of 0 to 1 and of
/// whole numbers, as v3dv samples A2B10G10R10_UNORM_PACK32 and _UINT
/// (v3dvx_formats.c:196-197; v3d_packet.xml:342, :422). (Since 1.254.)
const TEXTURE_RGB10_A2: u64 = 9;
const TEXTURE_RGB10_A2UI: u64 = 114;
const TEXTURE_R11F_G11F_B10F: u64 = 19;
const TEXTURE_RGB9_E5: u64 = 20;
const TEXTURE_R32F: u64 = 29;
const TEXTURE_RGBA32F: u64 = 31;
/// And the halves of one channel and two, and two floats, as v3dv samples
/// them (v3dvx_formats.c:177, :160, :164; v3d_packet.xml:349-350, :367).
/// (Since 1.252.)
const TEXTURE_R16F: u64 = 16;
const TEXTURE_RG16F: u64 = 17;
const TEXTURE_RG32F: u64 = 30;
/// The whole numbers', as v3dv samples them, each of its own type
/// (v3dvx_formats.c:127-183, :193-194; v3d_packet.xml:402-421): R8I is 96
/// and RGBA32UI 113, signed before unsigned at each width and count.
/// (Since 1.242.)
const TEXTURE_R8I: u64 = 96;
const TEXTURE_R8UI: u64 = 97;
const TEXTURE_RG8I: u64 = 98;
const TEXTURE_RG8UI: u64 = 99;
const TEXTURE_RGBA8I: u64 = 100;
const TEXTURE_R16I: u64 = 102;
const TEXTURE_R16UI: u64 = 103;
const TEXTURE_RG16I: u64 = 104;
const TEXTURE_RG16UI: u64 = 105;
const TEXTURE_RGBA16I: u64 = 106;
const TEXTURE_RGBA16UI: u64 = 107;
const TEXTURE_R32I: u64 = 108;
const TEXTURE_R32UI: u64 = 109;
const TEXTURE_RG32I: u64 = 110;
const TEXTURE_RG32UI: u64 = 111;
const TEXTURE_RGBA32I: u64 = 112;
const TEXTURE_RGBA32UI: u64 = 113;

const SWIZZLE_ZERO: u64 = 0;
const SWIZZLE_ONE: u64 = 1;
const SWIZZLE_RED: u64 = 2;
const SWIZZLE_GREEN: u64 = 3;
const SWIZZLE_BLUE: u64 = 4;
const SWIZZLE_ALPHA: u64 = 5;

/// What a texel holds in memory.
pub const Texels = enum {
    /// Bytes red, green, blue, alpha.
    rgba,
    /// Bytes blue, green, red, alpha.
    bgra,
    /// 16 bits, red at the top, blue at the bottom.
    rgb565,
    /// One byte of red, read as (red, 0, 0, 1) - the swizzles say the
    /// rest (since 1.48).
    r8,
    /// 16 bits of depth, read as (depth, 0, 0, 1): v3dv's DEPTH_COMP16 and
    /// SWIZ_X001 for D16_UNORM (v3dvx_formats.c:204; since 1.142). Where
    /// the program writes a reference, what passed stands in the depth's
    /// place, as the cores give it (since 1.121).
    d16,
    /// 24 bits of depth above a byte the TMU passes over, read the same
    /// way: v3dv's DEPTH24_X8 and SWIZ_X001 for X8_D24_UNORM_PACK32
    /// (v3dvx_formats.c:206; since 1.222).
    d24,
    /// The stencil below those 24 bits, the word read as four whole
    /// numbers of a byte each and their first alone kept, (stencil, 0, 0,
    /// 1): v3dv's view of D24_UNORM_S8_UINT's stencil aspect, R8G8B8A8_UINT
    /// with SWIZ_X001 under the view's swizzle (v3dv_image.c:781-800;
    /// since 1.240).
    stencil,
    /// The floats a texture keeps as they lie, where the device keeps
    /// them (`Capabilities.kept_floats`; since 1.241): four halves, four
    /// floats, and one float read as (red, 0, 0, 1), as v3dv's RGBA16F,
    /// RGBA32F and R32F with SWIZ_XYZW and SWIZ_X001 (v3dvx_formats.c:
    /// 136, :142, :181). The TMU filters the halves, and neither of the
    /// two of 32-bit floats (`Capabilities.filtered_float32`).
    rgba16f,
    rgba32f,
    r32f,
    /// One half and two, and two floats, read as (red, 0, 0, 1) and
    /// (red, green, 0, 1): v3dv's R16F, RG16F and RG32F with SWIZ_X001 and
    /// SWIZ_XY01 (v3dvx_formats.c:177, :160, :164; since 1.252). The TMU
    /// filters the halves, and not the two floats.
    r16f,
    rg16f,
    rg32f,
    /// B10G11R11_UFLOAT_PACK32's word and E5B9G9R9_UFLOAT_PACK32's, read
    /// as (red, green, blue, 1): v3dv's R11F_G11F_B10F and RGB9_E5 with
    /// SWIZ_XYZ1 (v3dvx_formats.c:200-201; since 1.241).
    rg11b10f,
    rgb9e5,
    /// The channels of a texture's own, which the device keeps as they lie
    /// (`Capabilities.wide_channels`; since 1.251): two bytes of red and
    /// green, and 16 bits of one channel, two or four, each of 0 to 1,
    /// read as v3dv reads them, SWIZ_XY01, SWIZ_X001 and SWIZ_XYZW
    /// (v3dvx_formats.c:137, :152, :158, :175). The TMU filters them.
    rg8,
    r16,
    rg16,
    rgba16,
    /// And the signed ones, of 8 bits and 16, -1 to 1 a channel, read as
    /// v3dv reads them, SWIZ_X001, SWIZ_XY01 and SWIZ_XYZW
    /// (v3dvx_formats.c:171, :154, :132, :176, :159, :138; since 1.253).
    /// The TMU filters them.
    r8sn,
    rg8sn,
    rgba8sn,
    r16sn,
    rg16sn,
    rgba16sn,
    /// The 2-10-10-10 word, three channels of 10 bits and an alpha of 2,
    /// red lowest, of 0 to 1 (RGB10_A2) and of whole numbers
    /// (RGB10_A2UI), read as (r, g, b, a) (SWIZ_XYZW; v3dvx_formats.c:
    /// 196-197). (Since 1.254.)
    rgb10a2,
    rgb10a2ui,
    /// The whole numbers a texture keeps as they lie, where the device
    /// keeps them (`Capabilities.whole_textures`; since 1.242): one, two
    /// or four channels of 8, 16 or 32 bits, unsigned or signed, read as
    /// v3dv reads them, (r, 0, 0, 1), (r, g, 0, 1) or (r, g, b, a), its
    /// 1 a whole one (SWIZ_X001, SWIZ_XY01, SWIZ_XYZW; v3dvx_formats.c:
    /// 127-183). The TMU filters none of them.
    r8ui,
    r8i,
    rg8ui,
    rg8i,
    rgba8ui,
    rgba8i,
    r16ui,
    r16i,
    rg16ui,
    rg16i,
    rgba16ui,
    rgba16i,
    r32ui,
    r32i,
    rg32ui,
    rg32i,
    rgba32ui,
    rgba32i,

    pub fn bytes(texels: Texels) u32 {
        return switch (texels) {
            .rgba, .bgra, .d24, .stencil, .r32f, .rg11b10f, .rgb9e5, .rg16f => 4,
            .rgb565, .d16, .r16f => 2,
            .r8 => 1,
            .rgba16f, .rg32f => 8,
            .rgba32f => 16,
            .r8ui, .r8i => 1,
            .rg8ui, .rg8i, .r16ui, .r16i => 2,
            .rgba8ui, .rgba8i, .rg16ui, .rg16i, .r32ui, .r32i => 4,
            .rgba16ui, .rgba16i, .rg32ui, .rg32i => 8,
            .rgba32ui, .rgba32i => 16,
            .rg8, .r16 => 2,
            .rg16 => 4,
            .rgba16 => 8,
            .r8sn => 1,
            .rg8sn, .r16sn => 2,
            .rgba8sn, .rg16sn => 4,
            .rgba16sn => 8,
            .rgb10a2, .rgb10a2ui => 4,
        };
    }

    /// Whether the TMU hands back whole numbers of it, and if so whether
    /// they are signed: null for a colour, a depth or a stencil. A fixed
    /// form's texture of them is drawn by a program of its own
    /// (`qpu.whole_texture_fragment`, `_play.zig`'s `wholeProgram`; since
    /// 1.242).
    pub fn signedWholes(texels: Texels) ?bool {
        return switch (texels) {
            .r8ui, .rg8ui, .rgba8ui, .r16ui, .rg16ui, .rgba16ui, .r32ui, .rg32ui, .rgba32ui, .rgb10a2ui => false,
            .r8i, .rg8i, .rgba8i, .r16i, .rg16i, .rgba16i, .r32i, .rg32i, .rgba32i => true,
            else => null,
        };
    }

    /// How many of red, green, blue and alpha a texel holds: the rest
    /// read 0, and the alpha 1.
    fn channels(texels: Texels) u32 {
        return switch (texels) {
            .r8, .d16, .d24, .stencil, .r32f, .r16, .r16f, .r8sn, .r16sn => 1,
            .r8ui, .r8i, .r16ui, .r16i, .r32ui, .r32i => 1,
            .rg8ui, .rg8i, .rg16ui, .rg16i, .rg32ui, .rg32i, .rg8, .rg16, .rg16f, .rg32f, .rg8sn, .rg16sn => 2,
            .rgb565, .rg11b10f, .rgb9e5 => 3,
            else => 4,
        };
    }
};

/// How the TMU reads a texture of `format`, a view of the stencil alone
/// where `stencil` is, or null for a format it reads no texture of: a
/// sample's, an input attachment's and a storage image's alike
/// (`_play.tmuConfiguration`; until 1.241 that function's own switch).
pub fn texelsOf(format: facet.Format, stencil: bool) ?Texels {
    return switch (format) {
        .b8g8r8a8_unorm => .bgra,
        .r8g8b8a8_unorm => .rgba,
        .r5g6b5_unorm_pack16 => .rgb565,
        // One byte of red a texel, the TMU's own R8 (since 1.48).
        .r8_unorm => .r8,
        // As v3dv samples D16_UNORM (v3dvx_formats.c:204; since 1.142).
        .d16_unorm => .d16,
        // And X8_D24_UNORM_PACK32 as DEPTH24_X8 (v3dvx_formats.c:206;
        // since 1.222).
        .x8_d24_unorm_pack32 => .d24,
        // D24_UNORM_S8_UINT's depth the same way, and its stencil as the
        // word's R8G8B8A8_UINT, the byte below the depth its red
        // (v3dvx_formats.c:209; v3dv_image.c:781-800; since 1.240).
        .d24_unorm_s8_uint => if (stencil) .stencil else .d24,
        // The floats it keeps as they lie (`Capabilities.kept_floats`),
        // each the TMU's type of them, as v3dv samples them and reads and
        // writes a storage image of the first three (v3dvx_formats.c:136,
        // :142, :181, :200-201; since 1.241).
        .r16g16b16a16_sfloat => .rgba16f,
        .r32g32b32a32_sfloat => .rgba32f,
        .r32_sfloat => .r32f,
        // One half and two, and two floats (v3dvx_formats.c:177, :160,
        // :164; since 1.252).
        .r16_sfloat => .r16f,
        .r16g16_sfloat => .rg16f,
        .r32g32_sfloat => .rg32f,
        .b10g11r11_ufloat_pack32 => .rg11b10f,
        .e5b9g9r9_ufloat_pack32 => .rgb9e5,
        // The channels of its own it keeps as they lie
        // (`Capabilities.wide_channels`; v3dvx_formats.c:137, :152, :158,
        // :175; since 1.251).
        .r8g8_unorm => .rg8,
        .r16_unorm => .r16,
        .r16g16_unorm => .rg16,
        .r16g16b16a16_unorm => .rgba16,
        // And the signed ones, an A8B8G8R8 word R8G8B8A8's bytes
        // (v3dvx_formats.c:132, :138, :154, :159, :171, :176, :192; since
        // 1.253).
        .r8_snorm => .r8sn,
        .r8g8_snorm => .rg8sn,
        .r8g8b8a8_snorm, .a8b8g8r8_snorm_pack32 => .rgba8sn,
        .r16_snorm => .r16sn,
        .r16g16_snorm => .rg16sn,
        .r16g16b16a16_snorm => .rgba16sn,
        // And the 2-10-10-10 word (v3dvx_formats.c:196; since 1.254).
        .a2b10g10r10_unorm_pack32 => .rgb10a2,
        // The whole numbers it keeps as they lie
        // (`Capabilities.whole_textures`), each v3dv's type of them; an
        // A8B8G8R8 word is R8G8B8A8's bytes (v3dvx_formats.c:127-183,
        // :193-194; since 1.242).
        .r8_uint => .r8ui,
        .r8_sint => .r8i,
        .r8g8_uint => .rg8ui,
        .r8g8_sint => .rg8i,
        .r8g8b8a8_uint, .a8b8g8r8_uint_pack32 => .rgba8ui,
        .r8g8b8a8_sint, .a8b8g8r8_sint_pack32 => .rgba8i,
        .r16_uint => .r16ui,
        .r16_sint => .r16i,
        .r16g16_uint => .rg16ui,
        .r16g16_sint => .rg16i,
        .r16g16b16a16_uint => .rgba16ui,
        .r16g16b16a16_sint => .rgba16i,
        .r32_uint => .r32ui,
        .r32_sint => .r32i,
        .r32g32_uint => .rg32ui,
        .r32g32_sint => .rg32i,
        .r32g32b32a32_uint => .rgba32ui,
        .r32g32b32a32_sint => .rgba32i,
        // And the 2-10-10-10 word of them (v3dvx_formats.c:197; since
        // 1.254).
        .a2b10g10r10_uint_pack32 => .rgb10a2ui,
        else => null,
    };
}

/// Where each of the four channels a sample gives back comes from, as an
/// image view's swizzle names it: a channel of the colour the format reads
/// as, or a constant (since 1.120).
pub const Pick = enum { red, green, blue, alpha, zero, one };

/// Each channel from itself: a view that swizzles nothing.
pub const own_picks = [4]Pick{ .red, .green, .blue, .alpha };

/// Where a texel buffer's texels start on the V3D, its view's offset and
/// its memory's, a multiple of: the low 6 bits of the state's base
/// pointer are flags (`Transfer func`, the flips and `Reverse`, Mesa's
/// v3d_packet.xml), V3D_TMU_TEXEL_ALIGN (v3d_limits.h:60), which v3dv
/// says is minTexelBufferOffsetAlignment (v3dv_device.c:1166; since
/// 1.271).
pub const texel_buffer_alignment: u32 = 64;

/// How the TMU reads a texel buffer of a format: its texture type, the
/// view's swizzle over it, and sRGB's transfer function (since 1.271).
pub const BufferTexels = struct {
    texels: Texels,
    picks: [4]Pick = own_picks,
    srgb: bool = false,
};

/// How the TMU reads a texel buffer of `format`, the type a texture of it
/// is read with (`texelsOf`), or null for one it reads none of: three
/// channels of 32 bits, which no texture type holds (v3dv's R32G32B32
/// are NO, v3dvx_formats.c:147-149). A2R10G10B10's red and blue are
/// A2B10G10R10's the other way round, read as RGB10_A2 with v3dv's
/// SWIZ_ZYXW (v3dvx_formats.c:198-199); an sRGB format through the
/// transfer function, as v3dv's state of a buffer view has it
/// (v3dvx_image.c:207-213).
///
/// v3dv makes texel buffers of the formats of one array of channels and
/// of four words of packed ones alone (buffer_format_features,
/// v3dv_formats.c:291-335): no sRGB, 565 or E5B9G9R9 one. Those are of
/// texture types the TMU reads all the same, of the bytes as they lie,
/// as a texture of them is read, and facet reads them so (since 1.271).
pub fn bufferTexelsOf(format: facet.shader.TexelFormat) ?BufferTexels {
    const swapped = [4]Pick{ .blue, .green, .red, .alpha };
    return switch (format) {
        .none, .rgb32f, .rgb32u, .rgb32i, .d24, .a1rgb5 => null,
        .rgba8888 => .{ .texels = .rgba },
        .bgra8888 => .{ .texels = .bgra },
        .rgb565 => .{ .texels = .rgb565 },
        .r32f => .{ .texels = .r32f },
        .rg32f => .{ .texels = .rg32f },
        .rgba32f => .{ .texels = .rgba32f },
        .r8 => .{ .texels = .r8 },
        .rg8 => .{ .texels = .rg8 },
        .r8u => .{ .texels = .r8ui },
        .rg8u => .{ .texels = .rg8ui },
        .rgba8u => .{ .texels = .rgba8ui },
        .r8i => .{ .texels = .r8i },
        .rg8i => .{ .texels = .rg8i },
        .rgba8i => .{ .texels = .rgba8i },
        .r16 => .{ .texels = .r16 },
        .rg16 => .{ .texels = .rg16 },
        .rgba16 => .{ .texels = .rgba16 },
        .r16u => .{ .texels = .r16ui },
        .rg16u => .{ .texels = .rg16ui },
        .rgba16u => .{ .texels = .rgba16ui },
        .r16i => .{ .texels = .r16i },
        .rg16i => .{ .texels = .rg16i },
        .rgba16i => .{ .texels = .rgba16i },
        .r16f => .{ .texels = .r16f },
        .rg16f => .{ .texels = .rg16f },
        .rgba16f => .{ .texels = .rgba16f },
        .r32u => .{ .texels = .r32ui },
        .rg32u => .{ .texels = .rg32ui },
        .rgba32u => .{ .texels = .rgba32ui },
        .r32i => .{ .texels = .r32i },
        .rg32i => .{ .texels = .rg32i },
        .rgba32i => .{ .texels = .rgba32i },
        .r8n => .{ .texels = .r8sn },
        .rg8n => .{ .texels = .rg8sn },
        .rgba8n => .{ .texels = .rgba8sn },
        .r16n => .{ .texels = .r16sn },
        .rg16n => .{ .texels = .rg16sn },
        .rgba16n => .{ .texels = .rgba16sn },
        .r8srgb => .{ .texels = .r8, .srgb = true },
        .rg8srgb => .{ .texels = .rg8, .srgb = true },
        .rgba8srgb => .{ .texels = .rgba, .srgb = true },
        .bgra8srgb => .{ .texels = .bgra, .srgb = true },
        .rgb10a2 => .{ .texels = .rgb10a2 },
        .bgr10a2 => .{ .texels = .rgb10a2, .picks = swapped },
        .rgb10a2u => .{ .texels = .rgb10a2ui },
        .bgr10a2u => .{ .texels = .rgb10a2ui, .picks = swapped },
        .rg11b10f => .{ .texels = .rg11b10f },
        .rgb9e5 => .{ .texels = .rgb9e5 },
    };
}

/// A texel buffer's state, into `into`: `count` texels of `read` from
/// `address` on, as v3dv packs a buffer view's
/// (pack_texture_shader_state_from_buffer_view, v3dvx_image.c:178-233):
/// one level of one slice, raster, its width the count's low 14 bits and
/// its height the 14 above them, which the TMU's 1D lookup reads as one
/// width of 28 bits ("only usable with txf", :195-204), and its sRGB
/// through the transfer function (:207-213). The rest is a texture's
/// (`writeTextureState`): no UIF, chroma offsets of 1, the Cb and Cr
/// pointers the base's (since 1.271).
pub fn writeBufferState(into: []u8, read: BufferTexels, address: u32, count: u32) void {
    var layout: Layout = .{ .pixel = 0, .depth = 1, .count = 1, .levels = undefined, .bytes = 0 };
    // A level of no UIF, which is all the state reads of its kind.
    layout.levels[0] = .{ .kind = .lineartile, .offset = 0, .width = count & 0x3FFF, .height = (count >> 14) & 0x3FFF, .padded_height = 0, .block_pad = 0, .slices = 1, .slice_bytes = 0 };
    writeTextureState(into, &layout, read.texels, read.picks, address, 0, 0, 1, 0);
    if (read.srgb) {
        // `Transfer func` sRGB, bits 2 to 4 (Mesa's v3d_packet.xml).
        const first = std.mem.readInt(u64, into[0..8], .little) | 1 << 2;
        std.mem.writeInt(u64, into[0..8], first, .little);
    }
}

/// A texture's state, into `into`: levels `base` to `last` of it, at
/// `address` on the V3D, and `depth` layers or slices `stride` bytes apart,
/// each channel from where the view's `picks` say.
pub fn writeTextureState(into: []u8, layout: *const Layout, texels: Texels, picks: [4]Pick, address: u32, base: u32, last: u32, depth: u32, stride: u32) void {
    const level_0 = &layout.levels[0];
    const base_address = address + level_0.offset;
    const strict_uif = level_0.kind == .uif or level_0.kind == .uif_xor;
    const texture_type = switch (texels) {
        .rgba, .bgra => TEXTURE_RGBA8,
        .rgb565 => TEXTURE_RGB565,
        .r8 => TEXTURE_R8,
        .d16 => TEXTURE_DEPTH_COMP16,
        .d24 => TEXTURE_DEPTH24_X8,
        .stencil => TEXTURE_RGBA8UI,
        .rgba16f => TEXTURE_RGBA16F,
        .rgba32f => TEXTURE_RGBA32F,
        .r32f => TEXTURE_R32F,
        .r16f => TEXTURE_R16F,
        .rg16f => TEXTURE_RG16F,
        .rg32f => TEXTURE_RG32F,
        .rg11b10f => TEXTURE_R11F_G11F_B10F,
        .rgb9e5 => TEXTURE_RGB9_E5,
        .rg8 => TEXTURE_RG8,
        .r16 => TEXTURE_R16,
        .rg16 => TEXTURE_RG16,
        .rgba16 => TEXTURE_RGBA16,
        .r8sn => TEXTURE_R8_SNORM,
        .rg8sn => TEXTURE_RG8_SNORM,
        .rgba8sn => TEXTURE_RGBA8_SNORM,
        .r16sn => TEXTURE_R16_SNORM,
        .rg16sn => TEXTURE_RG16_SNORM,
        .rgba16sn => TEXTURE_RGBA16_SNORM,
        .rgb10a2 => TEXTURE_RGB10_A2,
        .rgb10a2ui => TEXTURE_RGB10_A2UI,
        .r8ui => TEXTURE_R8UI,
        .r8i => TEXTURE_R8I,
        .rg8ui => TEXTURE_RG8UI,
        .rg8i => TEXTURE_RG8I,
        .rgba8ui => TEXTURE_RGBA8UI,
        .rgba8i => TEXTURE_RGBA8I,
        .r16ui => TEXTURE_R16UI,
        .r16i => TEXTURE_R16I,
        .rg16ui => TEXTURE_RG16UI,
        .rg16i => TEXTURE_RG16I,
        .rgba16ui => TEXTURE_RGBA16UI,
        .rgba16i => TEXTURE_RGBA16I,
        .r32ui => TEXTURE_R32UI,
        .r32i => TEXTURE_R32I,
        .rg32ui => TEXTURE_RG32UI,
        .rg32i => TEXTURE_RG32I,
        .rgba32ui => TEXTURE_RGBA32UI,
        .rgba32i => TEXTURE_RGBA32I,
    };
    // Which channel of the texel each of the four comes out of: a 565
    // texel has no alpha and an R8 one has red alone, so those read 1 and
    // 0, as Vulkan reads a format that is short of a channel. A depth is
    // red alone too, and so is a stencil (since 1.240), and one float
    // (since 1.241). Whole numbers are of one channel, two or four (since
    // 1.242), v3dv's SWIZ_X001, SWIZ_XY01 and SWIZ_XYZW.
    const channels = texels.channels();
    const red: u64 = if (texels == .bgra) SWIZZLE_BLUE else SWIZZLE_RED;
    const green: u64 = if (channels < 2) SWIZZLE_ZERO else SWIZZLE_GREEN;
    const blue: u64 = if (texels == .bgra) SWIZZLE_RED else if (channels < 3) SWIZZLE_ZERO else SWIZZLE_BLUE;
    const alpha: u64 = if (channels == 4) SWIZZLE_ALPHA else SWIZZLE_ONE;
    // And the view's swizzle over those, as v3dv composes the format's
    // with the view's (`util_format_compose_swizzles`,
    // src/broadcom/vulkan/v3dv_image.c:828-831): a channel the view takes
    // is read from where the format keeps it, and a constant is itself.
    const own = [4]u64{ red, green, blue, alpha };
    var picked: [4]u64 = undefined;
    for (&picked, picks) |*one, pick| one.* = switch (pick) {
        .red => own[0],
        .green => own[1],
        .blue => own[2],
        .alpha => own[3],
        .zero => SWIZZLE_ZERO,
        .one => SWIZZLE_ONE,
    };
    // An image of four is twice as wide and as high to the TMU, a
    // sample's texel found in the pixel's quad (msaa_scale,
    // v3dvx_image.c:48, :95-96; since 1.209).
    const scale: u32 = if (layout.four) 2 else 1;
    const width = level_0.width * scale;
    const height = level_0.height * scale;
    // Bits 0 to 63: the address, the distance between arrays' worth, and
    // the width's first 6. That distance starts at bit 33 on this chip, a
    // V3D 7.1.10; on 7.1.2 it starts at 32 (Mesa's v3d_packet.xml).
    const first: u64 = @as(u64, base_address) | @as(u64, stride / 64) << 33 | @as(u64, width) << 58;
    // Bits 64 to 127.
    const second: u64 = @as(u64, width) >> 6 |
        @as(u64, height) << (72 - 64) |
        @as(u64, depth) << (86 - 64) |
        texture_type << (100 - 64) |
        @as(u64, @intFromBool(strict_uif)) << (107 - 64) |
        picked[0] << (108 - 64) |
        picked[1] << (111 - 64) |
        picked[2] << (114 - 64) |
        picked[3] << (117 - 64) |
        @as(u64, last) << (120 - 64) |
        @as(u64, base) << (124 - 64);
    // Bits 128 to 191: the planes of a video format take the same address.
    const plane: u64 = base_address >> 6;
    const third: u64 = @as(u64, if (strict_uif) level_0.block_pad else 0) |
        @as(u64, @intFromBool(level_0.kind == .uif_xor)) << (132 - 128) |
        @as(u64, @intFromBool(strict_uif)) << (134 - 128) |
        @as(u64, 1) << (136 - 128) |
        @as(u64, 1) << (137 - 128) |
        plane << (138 - 128) |
        plane << (164 - 128);
    std.mem.writeInt(u64, into[0..8], first, .little);
    std.mem.writeInt(u64, into[8..16], second, .little);
    std.mem.writeInt(u64, into[16..24], third, .little);
}

pub const Filter = enum { nearest, bilinear };

/// What the TMU reads past a texture's edge: `Wrap Mode` in Mesa's
/// v3d_packet.xml:79-85, numbered as the state holds it, and the five
/// Vulkan has (v3dvx_device.c:36-42).
pub const Wrap = enum(u64) {
    repeat = 0,
    clamp = 1,
    mirror = 2,
    border = 3,
    /// Turned round once below 0 and then held at the edge: Vulkan's
    /// MIRROR_CLAMP_TO_EDGE.
    mirror_once = 4,
};

/// What a border reads: `Border Color Mode`, v3d_packet.xml:72-77. Its
/// fourth, `Follows` (7), takes a colour from the state's last four words,
/// which only VK_EXT_custom_border_color asks for (v3dvx_device.c:225-228);
/// facet has Vulkan 1.0's three borders and no other
/// (`_sampler.borderOf`), so the words stay 0.
pub const Border = enum(u64) {
    transparent_black = 0,
    opaque_black = 1,
    opaque_white = 2,
};

/// How a shadow sample compares: `Compare Function`, v3d_packet.xml:3-12,
/// in Vulkan's order (v3dvx_device.c:44-54).
pub const Compare = enum(u64) {
    never = 0,
    less = 1,
    equal = 2,
    less_or_equal = 3,
    greater = 4,
    not_equal = 5,
    greater_or_equal = 6,
    always = 7,
};

/// A sampler as the TMU's state holds it: each field v3dv's
/// `pack_sampler_state` fills (src/broadcom/vulkan/v3dvx_device.c:203-271),
/// at the place v3d_packet.xml:1712-1737 gives it. The defaults are the
/// state a fixed form samples through: its filter both ways, its wrap on
/// every axis, the nearest level, and every level the texture has.
pub const SamplerState = struct {
    /// Where a texel covers more than a pixel, and where it covers less.
    mag: Filter = .bilinear,
    min: Filter = .bilinear,
    /// The nearer level alone, rather than the two a point falls between
    /// mixed.
    mip_nearest: bool = true,
    /// Across, down and through a 3D texture: `Wrap S`, `T` and `R`.
    wrap: [3]Wrap = @splat(.repeat),
    border: Border = .transparent_black,
    /// Added to the level, in levels: `Fixed Bias`, s8.8.
    bias: f32 = 0,
    /// The levels a sample is held to, 0 to 15: `Min` and `Max
    /// Level-of-Detail`, u4.8. 15 is past any texture's last level.
    min_lod: f32 = 0,
    max_lod: f32 = 15,
    /// `Maximum Anisotropy` - 0 for 2 samples, 1 for 4, 2 for 8, 3 for
    /// 16 - with `Anisotropy Enable`; null for one sample.
    anisotropy: ?u2 = null,
    /// What a shadow sample does with the reference. The TMU compares only
    /// where the program writes one to TMUDREF (Mesa's v3d_tex.c:155-157),
    /// so for any other sample this says nothing; v3dv writes `never`
    /// where the sampler has no comparison (v3dvx_device.c:262-264).
    compare: Compare = .never,
};

/// A sampler's state, into `into`: v3dv's `pack_sampler_state`
/// (v3dvx_device.c:230-270), field for field. The two that v3dv sets to 0
/// whatever it is given are 0 here too: `Wrap I Border` ("Also hardcoded on
/// v3d", :254) and `sRGB Disable` ("Not even set by v3d", :261).
pub fn writeSamplerState(into: []u8, state: SamplerState) void {
    const words: u64 = @as(u64, @intFromBool(state.mag == .nearest)) |
        @as(u64, @intFromBool(state.min == .nearest)) << 1 |
        @as(u64, @intFromBool(state.mip_nearest)) << 2 |
        @as(u64, @intFromBool(state.anisotropy != null)) << 3 |
        @intFromEnum(state.compare) << 4 |
        lodBits(state.min_lod) << 8 |
        lodBits(state.max_lod) << 20 |
        biasBits(state.bias) << 32 |
        @intFromEnum(state.wrap[0]) << 48 |
        @intFromEnum(state.wrap[1]) << 51 |
        @intFromEnum(state.wrap[2]) << 54 |
        @intFromEnum(state.border) << 58 |
        @as(u64, state.anisotropy orelse 0) << 61;
    @memset(into[0..sampler_state_bytes], 0);
    std.mem.writeInt(u64, into[0..8], words, .little);
}

/// A level as the state holds it, u4.8: held to 0 to 15 as v3dv holds it
/// (`MIN2(MAX2(0, lod), 15)`, v3dvx_device.c:259-260), to the nearest
/// 256th. Mesa's packing goes through `util_bitpack_ufixed`
/// (gen_pack_header.py:323), whose source is outside the parts of Mesa
/// read for this port; the nearest is what is taken here. A NaN is 0.
fn lodBits(lod: f32) u64 {
    const held = if (std.math.isNan(lod)) 0 else std.math.clamp(lod, 0, 15);
    return @intFromFloat(@round(held * 256));
}

/// The bias as the state holds it, s8.8. v3dv packs Vulkan's `mipLodBias`
/// as it is (v3dvx_device.c:258), which Vulkan holds to
/// `max_sampler_lod_bias`; facet's CreateSampler does not, so this holds
/// it to what the field can say rather than let a wild bias run into the
/// wrap fields. A NaN is 0.
fn biasBits(bias: f32) u64 {
    const held = if (std.math.isNan(bias)) 0 else std.math.clamp(bias, -128, 32767.0 / 256.0);
    const fixed: i16 = @intFromFloat(@round(held * 256));
    return @as(u16, @bitCast(fixed));
}

/// What a sampler comes to on the TMU: its state, and whether the
/// coordinates are in texels, which goes in configuration parameter 1
/// rather than in the state (`parameter1`).
pub const Sampled = struct {
    state: SamplerState,
    unnormalized: bool = false,
};

/// `sampler` as the TMU samples through it: v3dv's `pack_sampler_state`
/// (v3dvx_device.c:203-271) from facet's own sampler rather than from a
/// VkSamplerCreateInfo, and v3dv's unnormalized bit
/// (v3dv_uniforms.c:213-218). Null where it asks for what no program here
/// can carry.
///
/// That is a comparison where the program writes no reference. The TMU
/// compares only where the program writes it to TMUDREF (Mesa's
/// v3d_tex.c:155-157), which the shadow form's does since 1.142 (`dref`)
/// and compile.zig's do not yet. A comparing sampler would be read for its
/// colour there, while the cores compare it with 0 (`ir.zig`). Vulkan has
/// a comparing sampler read only by a Dref sample, so neither answer is
/// wrong, but the two would differ quietly; the draw paints
/// `shader.missing` instead. Item 58 of docs/facet-vulkan10.md is the
/// Dref sample of a generated program.
///
/// The compare function is Vulkan's, NEVER where the sampler compares
/// nothing, as v3dv packs it (v3dvx_device.c:262-264).
///
/// Two places differ from v3dv by what facet keeps rather than by what
/// the TMU is told:
/// - Anisotropy. A facet sampler keeps the samples it takes
///   (`texture.Sampler.anisotropy`, 1 for one) and not Vulkan's
///   `anisotropyEnable` beside them. v3dv turns anisotropy on wherever it
///   is enabled, so an enabled sampler of `maxAnisotropy` 1 takes 2
///   samples there and 1 here, which is what Vulkan says 1 is.
/// - The border, a colour here (`texture.Sampler.border`) rather than
///   Vulkan's enum: it is one of the three CreateSampler makes from
///   Vulkan's six (`_sampler.borderOf`), and those are the TMU's three.
pub fn samplerOf(sampler: *const texture.Sampler, dref: bool) ?Sampled {
    if (sampler.compare != .none and !dref) return null;
    var wrap: [3]Wrap = undefined;
    for (&wrap, sampler.wrap) |*into, each| into.* = switch (each) {
        .repeat => .repeat,
        .mirrored_repeat => .mirror,
        .clamp_to_edge => .clamp,
        .clamp_to_border => .border,
        .mirror_clamp_to_edge => .mirror_once,
    };
    return .{
        .state = .{
            .mag = filterOf(sampler.mag_filter),
            .min = filterOf(sampler.min_filter),
            .mip_nearest = sampler.mipmap == .nearest,
            .wrap = wrap,
            .border = switch (sampler.border) {
                0x0000_0000 => .transparent_black,
                0xFF00_0000 => .opaque_black,
                0xFFFF_FFFF => .opaque_white,
                else => return null,
            },
            .bias = sampler.lod_bias,
            .min_lod = sampler.min_lod,
            .max_lod = sampler.max_lod,
            .anisotropy = anisotropyOf(sampler.anisotropy),
            .compare = switch (sampler.compare) {
                .none, .never => .never,
                .less => .less,
                .equal => .equal,
                .less_or_equal => .less_or_equal,
                .greater => .greater,
                .not_equal => .not_equal,
                .greater_or_equal => .greater_or_equal,
                .always => .always,
            },
        },
        .unnormalized = sampler.unnormalized,
    };
}

fn filterOf(filter: texture.Filter) Filter {
    return switch (filter) {
        .nearest => .nearest,
        .bilinear => .bilinear,
    };
}

/// v3dv's `Maximum Anisotropy` for the samples a sampler takes
/// (v3dvx_device.c:231-239): 16 past 8, 8 past 4, 4 past 2, and 2 for
/// anything else above one.
fn anisotropyOf(taps: f32) ?u2 {
    if (!(taps > 1)) return null;
    if (taps > 8) return 3;
    if (taps > 4) return 2;
    if (taps > 2) return 1;
    return 0;
}

/// Configuration parameter 0: the state's address, and the two words of two
/// half-floats each that come back, as a fixed form reads them. A
/// compiled program's stream says its own words (`compile.Word.texture`;
/// since 1.239), which the draw puts in place of these.
pub fn parameter0(state: u32) u32 {
    return state | 0b11;
}

/// TMU Config Parameter 0's return words, its bits 0 to 3
/// (cle/v3d_packet.xml:1537), below the state's address, which is aligned
/// to 16 (`texture_state_alignment`).
pub const return_words_mask: u32 = 0xF;

comptime {
    std.debug.assert(texture_state_alignment > return_words_mask);
}

/// Configuration parameter 0 as a compiled program's stream has it: the
/// address `parameter0` wrote, with the words the TMU hands back the
/// program's own (`compile.Word.texture`'s and `.image`'s bits) - two of
/// half-floats, four of 32-bit floats (since 1.239), one of a
/// comparison - as v3d packs them beside the state's address
/// (v3d_tex.c:253-279).
pub fn parameter0Of(configured: u32, words: u32) u32 {
    return configured & ~return_words_mask | words;
}

test "a program's P0 keeps the texture state's address and takes its own words: two of half-floats, four of 32-bit floats, one of a comparison (since 1.239)" {
    const configured = parameter0(0x0012_3440);
    try std.testing.expectEqual(@as(u32, 0x0012_3443), parameter0Of(configured, 0b11));
    try std.testing.expectEqual(@as(u32, 0x0012_344F), parameter0Of(configured, 0b1111));
    try std.testing.expectEqual(@as(u32, 0x0012_3441), parameter0Of(configured, 0b1));
}

/// Configuration parameter 1: the sampler's address, and whether the
/// coordinates are in texels (`Unnormalized coordinates`, bit 1 of TMU
/// Config Parameter 1, v3d_packet.xml:1542-1547), which v3dv sets from the
/// sampler as it writes the uniform (v3dv_uniforms.c:213-218). The
/// per-pixel mask is the program's, ORed in where its sample skips the
/// helper pixels (`compile.per_pixel_mask`; since 1.167).
pub fn parameter1(sampler: u32, unnormalized: bool) u32 {
    return sampler | @as(u32, @intFromBool(unnormalized)) << 1;
}

test "the levels are in Mesa's layouts, smallest first" {
    const layout = layoutOf(4, 64, 64, 1, 7, false);
    try std.testing.expectEqual(Kind.lineartile, layout.levels[6].kind);
    try std.testing.expectEqual(Kind.lineartile, layout.levels[4].kind);
    try std.testing.expectEqual(Kind.ublinear_1, layout.levels[3].kind);
    try std.testing.expectEqual(Kind.ublinear_2, layout.levels[2].kind);
    try std.testing.expectEqual(Kind.uif, layout.levels[1].kind);
    try std.testing.expectEqual(Kind.uif, layout.levels[0].kind);
    try std.testing.expectEqual(@as(u32, 0), layout.levels[0].offset % alignment);
    for (1..7) |level| try std.testing.expect(layout.levels[level].offset < layout.levels[level - 1].offset);
    try std.testing.expect(layout.bytes >= 64 * 64 * 4 + layout.levels[0].offset);
}

test "a 3D texture's level is its slices, as v3d_setup_slices lays them out" {
    // Four slices of 16 x 16 and two levels: level 1 is two slices of
    // 8 x 8, one after the other just before level 0, and level 0 four.
    const layout = layoutOf(4, 16, 16, 4, 2, false);
    try std.testing.expectEqual(@as(u32, 4), layout.levels[0].slices);
    try std.testing.expectEqual(@as(u32, 2), layout.levels[1].slices);
    try std.testing.expectEqual(@as(u32, 8 * 8 * 4), layout.levels[1].slice_bytes);
    try std.testing.expectEqual(@as(u32, 16 * 16 * 4), layout.levels[0].slice_bytes);
    try std.testing.expectEqual(layout.levels[0].offset, layout.levels[1].offset + 2 * layout.levels[1].slice_bytes);
    try std.testing.expectEqual(@as(u32, 0), layout.levels[0].offset % alignment);
    try std.testing.expectEqual(layout.levels[0].offset + 4 * layout.levels[0].slice_bytes, layout.bytes);
    try std.testing.expectEqual(@as(u32, 256), sliceAt(&layout, 1, 1));
    // From level 1 on the slices count from a power of two, as the
    // sizes do: six slices are three at level 1 to Vulkan, and four here
    // (v3dv_image.c:132-134).
    const six = layoutOf(4, 16, 16, 6, 3, false);
    try std.testing.expectEqual(@as(u32, 6), six.levels[0].slices);
    try std.testing.expectEqual(@as(u32, 4), six.levels[1].slices);
    try std.testing.expectEqual(@as(u32, 2), six.levels[2].slices);
    // A texture that is not 3D has one slice a level, and lies as before.
    const flat = layoutOf(4, 16, 16, 1, 2, false);
    try std.testing.expectEqual(@as(u32, 1), flat.levels[1].slices);
    try std.testing.expectEqual(flat.levels[0].offset, flat.levels[1].offset + flat.levels[1].slice_bytes);
}

test "a level's texels each have a place of their own" {
    // Sizes in every layout, for each size of texel - one byte as well
    // since 1.48, whose microtile is 8 x 8 rather than 8 x 4 or 4 x 4.
    const sizes = [_][2]u32{ .{ 4, 4 }, .{ 8, 8 }, .{ 16, 16 }, .{ 32, 32 }, .{ 64, 64 }, .{ 256, 64 }, .{ 64, 256 }, .{ 128, 128 } };
    var seen: [256 * 256 * 4]bool = undefined;
    for ([_]u32{ 1, 2, 4 }) |pixel| for (sizes) |size| {
        const layout = layoutOf(pixel, size[0], size[1], 1, 1, false);
        @memset(&seen, false);
        for (0..size[1]) |y| for (0..size[0]) |x| {
            const at = texelOffset(&layout, 0, @intCast(x), @intCast(y));
            try std.testing.expect(at + pixel <= layout.bytes);
            try std.testing.expectEqual(@as(u32, 0), at % pixel);
            try std.testing.expect(!seen[at]);
            seen[at] = true;
        };
    };
}

test "the UIF layout is v3d_tiling.c's" {
    const layout = layoutOf(4, 64, 64, 1, 1, false);
    // A block is 8 x 8 at 4 bytes a texel; the next microtile right is 64
    // bytes on, the next down 128.
    try std.testing.expectEqual(@as(u32, 4), texelOffset(&layout, 0, 1, 0));
    try std.testing.expectEqual(@as(u32, 16), texelOffset(&layout, 0, 0, 1));
    try std.testing.expectEqual(@as(u32, 64), texelOffset(&layout, 0, 4, 0));
    try std.testing.expectEqual(@as(u32, 128), texelOffset(&layout, 0, 0, 4));
    try std.testing.expectEqual(@as(u32, 256), texelOffset(&layout, 0, 8, 0));
}

test "one byte a texel: Mesa's 8 x 8 microtile, and the TMU's R8 with the swizzles of a channel it has not" {
    // A microtile is 64 bytes whatever the texel, so one of bytes is
    // 8 x 8: the next byte right is 1 on, the next row 8, the next
    // microtile right 64 and the one below 128 (two microtiles of a
    // block, 64 each).
    const layout = layoutOf(1, 64, 64, 1, 1, false);
    try std.testing.expectEqual(@as(u32, 1), texelOffset(&layout, 0, 1, 0));
    try std.testing.expectEqual(@as(u32, 8), texelOffset(&layout, 0, 0, 1));
    try std.testing.expectEqual(@as(u32, 64), texelOffset(&layout, 0, 8, 0));
    try std.testing.expectEqual(@as(u32, 128), texelOffset(&layout, 0, 0, 8));
    // A level of 64 x 64 bytes takes a quarter of what one of words takes.
    const words = layoutOf(4, 64, 64, 1, 1, false);
    try std.testing.expectEqual(words.bytes - words.levels[0].offset, 4 * (layout.bytes - layout.levels[0].offset));

    var state: [texture_state_bytes]u8 = undefined;
    writeTextureState(&state, &layout, .r8, own_picks, 0x20_0000, 0, 0, 1, 0);
    const second = std.mem.readInt(u64, state[8..16], .little);
    try std.testing.expectEqual(TEXTURE_R8, second >> (100 - 64) & 0x7F);
    // Red from the texel, a green and a blue of 0 and a whole alpha: what
    // Vulkan reads of a one-channel format.
    try std.testing.expectEqual(SWIZZLE_RED, second >> (108 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (111 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (114 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ONE, second >> (117 - 64) & 7);
}

test "a view's swizzle over the format's own: a channel the view takes read from where the format keeps it, a constant as itself" {
    // B8G8R8A8 viewed as its alpha, 0, 1 and its red: the alpha where it
    // is, and the red from the TMU's blue, which is where the format
    // keeps it (since 1.120).
    var state: [texture_state_bytes]u8 = undefined;
    writeTextureState(&state, &layoutOf(4, 64, 64, 1, 1, false), .bgra, .{ .alpha, .zero, .one, .red }, 0x10_0000, 0, 0, 1, 0);
    var second = std.mem.readInt(u64, state[8..16], .little);
    try std.testing.expectEqual(SWIZZLE_ALPHA, second >> (108 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (111 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ONE, second >> (114 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_BLUE, second >> (117 - 64) & 7);
    // R8 viewed as its alpha, its green and its red twice: the alpha and
    // the green it has not got read 1 and 0, as Vulkan reads them.
    writeTextureState(&state, &layoutOf(1, 64, 64, 1, 1, false), .r8, .{ .alpha, .green, .red, .red }, 0x20_0000, 0, 0, 1, 0);
    second = std.mem.readInt(u64, state[8..16], .little);
    try std.testing.expectEqual(SWIZZLE_ONE, second >> (108 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (111 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_RED, second >> (114 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_RED, second >> (117 - 64) & 7);
}

test "a D24S8's stencil is its word read as R8G8B8A8_UINT, the stencil's byte red alone, (S, 0, 0, 1) under the view's swizzle, as v3dv reads it (since 1.240)" {
    // v3dv_image.c:781-800: RGBA8UI, and SWIZ_X001 composed with the
    // view's. Its depth is the same word as DEPTH24_X8, red alone too.
    var state: [texture_state_bytes]u8 = undefined;
    const layout = layoutOf(4, 64, 64, 1, 1, false);
    writeTextureState(&state, &layout, .stencil, own_picks, 0x10_0000, 0, 0, 1, 0);
    var second = std.mem.readInt(u64, state[8..16], .little);
    try std.testing.expectEqual(TEXTURE_RGBA8UI, second >> (100 - 64) & 0x7F);
    try std.testing.expectEqual(SWIZZLE_RED, second >> (108 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (111 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (114 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ONE, second >> (117 - 64) & 7);
    // A view of it as its alpha, its red, its green and 0: the 1 of
    // X001's alpha, the stencil, X001's 0 and the constant.
    writeTextureState(&state, &layout, .stencil, .{ .alpha, .red, .green, .zero }, 0x10_0000, 0, 0, 1, 0);
    second = std.mem.readInt(u64, state[8..16], .little);
    try std.testing.expectEqual(SWIZZLE_ONE, second >> (108 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_RED, second >> (111 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (114 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ZERO, second >> (117 - 64) & 7);
    try std.testing.expectEqual(@as(u32, 4), Texels.stencil.bytes());
}

test "a texel of 8 bytes and one of 16 lie where Mesa's tiling puts them, a microtile 4 x 2 and 2 x 2 of them (since 1.241)" {
    // v3d_utile_width and v3d_utile_height (v3d_tiling.c:37-70), and the
    // offsets of v3d_get_lt_pixel_offset and v3d_get_uif_pixel_offset.
    try std.testing.expectEqual(@as(u32, 4), microtileWidth(8));
    try std.testing.expectEqual(@as(u32, 2), microtileHeight(8));
    try std.testing.expectEqual(@as(u32, 2), microtileWidth(16));
    try std.testing.expectEqual(@as(u32, 2), microtileHeight(16));
    // 2 x 8 of 16 bytes is lineartile, one microtile across: (1, 5) is in
    // the third down, 128 bytes in, at (1, 1) of it, 16 + 2 * 16 more.
    // Taken for 4 x 4 it was in the second, at (1, 1): 144.
    const narrow = layoutOf(16, 2, 8, 1, 1, false);
    try std.testing.expectEqual(Kind.lineartile, narrow.levels[0].kind);
    try std.testing.expectEqual(@as(u32, 176), texelOffset(&narrow, 0, 1, 5) - narrow.levels[0].offset);
    // 64 x 16 of 8 bytes is UIF, its blocks 8 x 4 and four of them down:
    // (9, 5) is in block 1 across and 1 down, block 1 + 1 * 4 = 5, 1280
    // bytes in, at (1, 1) of its first microtile, 8 + 4 * 8 more. Taken
    // for 4 x 4 it was in block 1, its lower microtile: 424.
    const wide = layoutOf(8, 64, 16, 1, 1, false);
    try std.testing.expectEqual(Kind.uif, wide.levels[0].kind);
    try std.testing.expectEqual(@as(u32, 1320), texelOffset(&wide, 0, 9, 5) - wide.levels[0].offset);
    try std.testing.expectEqual(@as(u32, 4), blocksDown(&wide, 0));
    // Each level's bytes are its padded texels', whatever the size.
    try std.testing.expectEqual(@as(u32, 64 * 16 * 8), wide.levels[0].slice_bytes);
}

test "each format the TMU reads is its Texels, of the bytes a texel of it takes, and a D24S8's stencil the word's R8G8B8A8_UINT (since 1.241)" {
    // The draw's states (`_play.tmuConfiguration`) and the layout
    // (`layoutOf`, by `_image.bytesOf`) have to agree on a texel's size.
    const each = [_]struct { format: facet.Format, texels: Texels, bytes: u32 }{
        .{ .format = .b8g8r8a8_unorm, .texels = .bgra, .bytes = 4 },
        .{ .format = .r8g8b8a8_unorm, .texels = .rgba, .bytes = 4 },
        .{ .format = .r5g6b5_unorm_pack16, .texels = .rgb565, .bytes = 2 },
        .{ .format = .r8_unorm, .texels = .r8, .bytes = 1 },
        .{ .format = .d16_unorm, .texels = .d16, .bytes = 2 },
        .{ .format = .x8_d24_unorm_pack32, .texels = .d24, .bytes = 4 },
        .{ .format = .d24_unorm_s8_uint, .texels = .d24, .bytes = 4 },
        .{ .format = .r16g16b16a16_sfloat, .texels = .rgba16f, .bytes = 8 },
        .{ .format = .r32g32b32a32_sfloat, .texels = .rgba32f, .bytes = 16 },
        .{ .format = .r32_sfloat, .texels = .r32f, .bytes = 4 },
        .{ .format = .r16_sfloat, .texels = .r16f, .bytes = 2 },
        .{ .format = .r16g16_sfloat, .texels = .rg16f, .bytes = 4 },
        .{ .format = .r32g32_sfloat, .texels = .rg32f, .bytes = 8 },
        .{ .format = .b10g11r11_ufloat_pack32, .texels = .rg11b10f, .bytes = 4 },
        .{ .format = .e5b9g9r9_ufloat_pack32, .texels = .rgb9e5, .bytes = 4 },
        // The whole numbers (since 1.242): 1.70's twenty formats, the two
        // A8B8G8R8 words R8G8B8A8's bytes.
        .{ .format = .r8_uint, .texels = .r8ui, .bytes = 1 },
        .{ .format = .r8_sint, .texels = .r8i, .bytes = 1 },
        .{ .format = .r8g8_uint, .texels = .rg8ui, .bytes = 2 },
        .{ .format = .r8g8_sint, .texels = .rg8i, .bytes = 2 },
        .{ .format = .r8g8b8a8_uint, .texels = .rgba8ui, .bytes = 4 },
        .{ .format = .r8g8b8a8_sint, .texels = .rgba8i, .bytes = 4 },
        .{ .format = .a8b8g8r8_uint_pack32, .texels = .rgba8ui, .bytes = 4 },
        .{ .format = .a8b8g8r8_sint_pack32, .texels = .rgba8i, .bytes = 4 },
        .{ .format = .r16_uint, .texels = .r16ui, .bytes = 2 },
        .{ .format = .r16_sint, .texels = .r16i, .bytes = 2 },
        .{ .format = .r16g16_uint, .texels = .rg16ui, .bytes = 4 },
        .{ .format = .r16g16_sint, .texels = .rg16i, .bytes = 4 },
        .{ .format = .r16g16b16a16_uint, .texels = .rgba16ui, .bytes = 8 },
        .{ .format = .r16g16b16a16_sint, .texels = .rgba16i, .bytes = 8 },
        .{ .format = .r32_uint, .texels = .r32ui, .bytes = 4 },
        .{ .format = .r32_sint, .texels = .r32i, .bytes = 4 },
        .{ .format = .r32g32_uint, .texels = .rg32ui, .bytes = 8 },
        .{ .format = .r32g32_sint, .texels = .rg32i, .bytes = 8 },
        .{ .format = .r32g32b32a32_uint, .texels = .rgba32ui, .bytes = 16 },
        .{ .format = .r32g32b32a32_sint, .texels = .rgba32i, .bytes = 16 },
        // The channels of a texture's own (since 1.251).
        .{ .format = .r8g8_unorm, .texels = .rg8, .bytes = 2 },
        .{ .format = .r16_unorm, .texels = .r16, .bytes = 2 },
        .{ .format = .r16g16_unorm, .texels = .rg16, .bytes = 4 },
        .{ .format = .r16g16b16a16_unorm, .texels = .rgba16, .bytes = 8 },
        // And the signed ones (since 1.253).
        .{ .format = .r8_snorm, .texels = .r8sn, .bytes = 1 },
        .{ .format = .r8g8_snorm, .texels = .rg8sn, .bytes = 2 },
        .{ .format = .r8g8b8a8_snorm, .texels = .rgba8sn, .bytes = 4 },
        .{ .format = .a8b8g8r8_snorm_pack32, .texels = .rgba8sn, .bytes = 4 },
        .{ .format = .r16_snorm, .texels = .r16sn, .bytes = 2 },
        .{ .format = .r16g16_snorm, .texels = .rg16sn, .bytes = 4 },
        .{ .format = .r16g16b16a16_snorm, .texels = .rgba16sn, .bytes = 8 },
        // And the 2-10-10-10 words (since 1.254).
        .{ .format = .a2b10g10r10_unorm_pack32, .texels = .rgb10a2, .bytes = 4 },
        .{ .format = .a2b10g10r10_uint_pack32, .texels = .rgb10a2ui, .bytes = 4 },
    };
    for (each) |one| {
        try std.testing.expectEqual(one.texels, texelsOf(one.format, false).?);
        try std.testing.expectEqual(one.bytes, one.texels.bytes());
    }
    try std.testing.expectEqual(Texels.stencil, texelsOf(.d24_unorm_s8_uint, true).?);
    // A view of the stencil of nothing else is the format's own.
    try std.testing.expectEqual(Texels.r8, texelsOf(.r8_unorm, true).?);
    // A format it reads no texture of: until 1.252 R16G16_SFLOAT, which
    // it reads as RG16F since, until 1.253 R16G16_SNORM, which it reads
    // as RG16_SNORM since, and until 1.254 A2B10G10R10_UNORM_PACK32,
    // which it reads as RGB10_A2 since. A1R5G5B5 is drawn into and never
    // sampled (`_format`).
    try std.testing.expectEqual(@as(?Texels, null), texelsOf(.a1r5g5b5_unorm_pack16, false));
}

test "the floats a texture keeps are v3dv's types of them, read as v3dv's swizzles have them (since 1.241)" {
    // v3dvx_formats.c:136, :142, :181, :200-201, and v3d_packet.xml.
    const each = [_]struct { texels: Texels, kind: u64, bytes: u32, own: [4]u64 }{
        .{ .texels = .rgba16f, .kind = 18, .bytes = 8, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ALPHA } },
        .{ .texels = .rgba32f, .kind = 31, .bytes = 16, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ALPHA } },
        .{ .texels = .r32f, .kind = 29, .bytes = 4, .own = .{ SWIZZLE_RED, SWIZZLE_ZERO, SWIZZLE_ZERO, SWIZZLE_ONE } },
        .{ .texels = .r16f, .kind = 16, .bytes = 2, .own = .{ SWIZZLE_RED, SWIZZLE_ZERO, SWIZZLE_ZERO, SWIZZLE_ONE } },
        .{ .texels = .rg16f, .kind = 17, .bytes = 4, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_ZERO, SWIZZLE_ONE } },
        .{ .texels = .rg32f, .kind = 30, .bytes = 8, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_ZERO, SWIZZLE_ONE } },
        .{ .texels = .rg11b10f, .kind = 19, .bytes = 4, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ONE } },
        .{ .texels = .rgb9e5, .kind = 20, .bytes = 4, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ONE } },
    };
    var state: [texture_state_bytes]u8 = undefined;
    for (each) |one| {
        try std.testing.expectEqual(one.bytes, one.texels.bytes());
        const layout = layoutOf(one.texels.bytes(), 64, 64, 1, 1, false);
        writeTextureState(&state, &layout, one.texels, own_picks, 0x10_0000, 0, 0, 1, 0);
        const second = std.mem.readInt(u64, state[8..16], .little);
        try std.testing.expectEqual(one.kind, second >> (100 - 64) & 0x7F);
        for (one.own, 0..) |swizzle, k| try std.testing.expectEqual(swizzle, second >> @intCast(108 - 64 + 3 * k) & 7);
    }
}

test "the signed channels a texture keeps are v3dv's types of them, R8_SNORM 1 to RGBA16_SNORM 15, read as (r, 0, 0, 1), (r, g, 0, 1) or (r, g, b, a) (since 1.253)" {
    // v3dvx_formats.c:132, :138, :154, :159, :171, :176, and
    // v3d_packet.xml:334-348.
    const x001 = [4]u64{ SWIZZLE_RED, SWIZZLE_ZERO, SWIZZLE_ZERO, SWIZZLE_ONE };
    const xy01 = [4]u64{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_ZERO, SWIZZLE_ONE };
    const xyzw = [4]u64{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ALPHA };
    const each = [_]struct { texels: Texels, kind: u64, bytes: u32, own: [4]u64 }{
        .{ .texels = .r8sn, .kind = 1, .bytes = 1, .own = x001 },
        .{ .texels = .rg8sn, .kind = 3, .bytes = 2, .own = xy01 },
        .{ .texels = .rgba8sn, .kind = 5, .bytes = 4, .own = xyzw },
        .{ .texels = .r16sn, .kind = 11, .bytes = 2, .own = x001 },
        .{ .texels = .rg16sn, .kind = 13, .bytes = 4, .own = xy01 },
        .{ .texels = .rgba16sn, .kind = 15, .bytes = 8, .own = xyzw },
    };
    var state: [texture_state_bytes]u8 = undefined;
    for (each) |one| {
        try std.testing.expectEqual(one.bytes, one.texels.bytes());
        try std.testing.expectEqual(@as(?bool, null), one.texels.signedWholes());
        const layout = layoutOf(one.texels.bytes(), 64, 64, 1, 1, false);
        writeTextureState(&state, &layout, one.texels, own_picks, 0x10_0000, 0, 0, 1, 0);
        const second = std.mem.readInt(u64, state[8..16], .little);
        try std.testing.expectEqual(one.kind, second >> (100 - 64) & 0x7F);
        for (one.own, 0..) |swizzle, k| try std.testing.expectEqual(swizzle, second >> @intCast(108 - 64 + 3 * k) & 7);
    }
}

test "the 2-10-10-10 words a texture keeps are v3dv's types of them, RGB10_A2 9 and RGB10_A2UI 114, 4 bytes a texel read as (r, g, b, a), the second unsigned whole numbers (since 1.254)" {
    // v3dvx_formats.c:196-197, and v3d_packet.xml:342, :422.
    const xyzw = [4]u64{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ALPHA };
    const each = [_]struct { texels: Texels, kind: u64, wholes: ?bool }{
        .{ .texels = .rgb10a2, .kind = 9, .wholes = null },
        .{ .texels = .rgb10a2ui, .kind = 114, .wholes = false },
    };
    var state: [texture_state_bytes]u8 = undefined;
    for (each) |one| {
        try std.testing.expectEqual(@as(u32, 4), one.texels.bytes());
        try std.testing.expectEqual(one.wholes, one.texels.signedWholes());
        const layout = layoutOf(one.texels.bytes(), 64, 64, 1, 1, false);
        writeTextureState(&state, &layout, one.texels, own_picks, 0x10_0000, 0, 0, 1, 0);
        const second = std.mem.readInt(u64, state[8..16], .little);
        try std.testing.expectEqual(one.kind, second >> (100 - 64) & 0x7F);
        for (xyzw, 0..) |swizzle, k| try std.testing.expectEqual(swizzle, second >> @intCast(108 - 64 + 3 * k) & 7);
    }
}

test "the whole numbers a texture keeps are v3dv's types of them, R8I 96 to RGBA32UI 113, read as (r, 0, 0, 1), (r, g, 0, 1) or (r, g, b, a) (since 1.242)" {
    // v3dvx_formats.c:127-183, and v3d_packet.xml:402-421.
    const x001 = [4]u64{ SWIZZLE_RED, SWIZZLE_ZERO, SWIZZLE_ZERO, SWIZZLE_ONE };
    const xy01 = [4]u64{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_ZERO, SWIZZLE_ONE };
    const xyzw = [4]u64{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ALPHA };
    const each = [_]struct { texels: Texels, kind: u64, own: [4]u64 }{
        .{ .texels = .r8i, .kind = 96, .own = x001 },
        .{ .texels = .r8ui, .kind = 97, .own = x001 },
        .{ .texels = .rg8i, .kind = 98, .own = xy01 },
        .{ .texels = .rg8ui, .kind = 99, .own = xy01 },
        .{ .texels = .rgba8i, .kind = 100, .own = xyzw },
        .{ .texels = .rgba8ui, .kind = 101, .own = xyzw },
        .{ .texels = .r16i, .kind = 102, .own = x001 },
        .{ .texels = .r16ui, .kind = 103, .own = x001 },
        .{ .texels = .rg16i, .kind = 104, .own = xy01 },
        .{ .texels = .rg16ui, .kind = 105, .own = xy01 },
        .{ .texels = .rgba16i, .kind = 106, .own = xyzw },
        .{ .texels = .rgba16ui, .kind = 107, .own = xyzw },
        .{ .texels = .r32i, .kind = 108, .own = x001 },
        .{ .texels = .r32ui, .kind = 109, .own = x001 },
        .{ .texels = .rg32i, .kind = 110, .own = xy01 },
        .{ .texels = .rg32ui, .kind = 111, .own = xy01 },
        .{ .texels = .rgba32i, .kind = 112, .own = xyzw },
        .{ .texels = .rgba32ui, .kind = 113, .own = xyzw },
    };
    var state: [texture_state_bytes]u8 = undefined;
    for (each) |one| {
        const layout = layoutOf(one.texels.bytes(), 64, 64, 1, 1, false);
        writeTextureState(&state, &layout, one.texels, own_picks, 0x10_0000, 0, 0, 1, 0);
        const second = std.mem.readInt(u64, state[8..16], .little);
        try std.testing.expectEqual(one.kind, second >> (100 - 64) & 0x7F);
        for (one.own, 0..) |swizzle, k| try std.testing.expectEqual(swizzle, second >> @intCast(108 - 64 + 3 * k) & 7);
    }
    // A view's swizzle over them as over a colour: green from a texel of
    // red alone is 0, and alpha from red is red.
    const layout = layoutOf(4, 64, 64, 1, 1, false);
    writeTextureState(&state, &layout, .r32ui, .{ .green, .alpha, .one, .red }, 0x10_0000, 0, 0, 1, 0);
    const second = std.mem.readInt(u64, state[8..16], .little);
    for ([4]u64{ SWIZZLE_ZERO, SWIZZLE_ONE, SWIZZLE_ONE, SWIZZLE_RED }, 0..) |swizzle, k| try std.testing.expectEqual(swizzle, second >> @intCast(108 - 64 + 3 * k) & 7);
    // Each of them whole to a fixed form's program, signed where its type
    // is even, and no other texels.
    for (each) |one| try std.testing.expectEqual(one.kind % 2 == 0, one.texels.signedWholes().?);
    for ([_]Texels{ .rgba, .bgra, .rgb565, .r8, .d16, .d24, .stencil, .rgba16f, .rgba32f, .r32f, .r16f, .rg16f, .rg32f, .rg11b10f, .rgb9e5 }) |other| try std.testing.expectEqual(@as(?bool, null), other.signedWholes());
}

test "the channels a texture keeps of its own are v3dv's types of them, RG8 2, R16 10, RG16 12 and RGBA16 14, read as (r, g, 0, 1), (r, 0, 0, 1) and (r, g, b, a), and no whole numbers (since 1.251)" {
    // v3dvx_formats.c:137, :152, :158, :175, and v3d_packet.xml:335-347.
    const each = [_]struct { texels: Texels, kind: u64, bytes: u32, own: [4]u64 }{
        .{ .texels = .rg8, .kind = 2, .bytes = 2, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_ZERO, SWIZZLE_ONE } },
        .{ .texels = .r16, .kind = 10, .bytes = 2, .own = .{ SWIZZLE_RED, SWIZZLE_ZERO, SWIZZLE_ZERO, SWIZZLE_ONE } },
        .{ .texels = .rg16, .kind = 12, .bytes = 4, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_ZERO, SWIZZLE_ONE } },
        .{ .texels = .rgba16, .kind = 14, .bytes = 8, .own = .{ SWIZZLE_RED, SWIZZLE_GREEN, SWIZZLE_BLUE, SWIZZLE_ALPHA } },
    };
    var state: [texture_state_bytes]u8 = undefined;
    for (each) |one| {
        try std.testing.expectEqual(one.bytes, one.texels.bytes());
        const layout = layoutOf(one.texels.bytes(), 64, 64, 1, 1, false);
        writeTextureState(&state, &layout, one.texels, own_picks, 0x10_0000, 0, 0, 1, 0);
        const second = std.mem.readInt(u64, state[8..16], .little);
        try std.testing.expectEqual(one.kind, second >> (100 - 64) & 0x7F);
        for (one.own, 0..) |swizzle, k| try std.testing.expectEqual(swizzle, second >> @intCast(108 - 64 + 3 * k) & 7);
        try std.testing.expectEqual(@as(?bool, null), one.texels.signedWholes());
    }
}

test "an image of four is a texture of twice the width and the height to the TMU, its level 0 in UIF" {
    // msaa_scale (v3dvx_image.c:48, :95-96), over the layout of the
    // quads (v3dv_image.c:136-140, 180-183; since 1.209): a 20 x 9 image
    // of four is a 40 x 18 texture, strictly UIF however small, which
    // the TMU fetches a sample of at (2x + s % 2, 2y + s / 2).
    const layout = layoutOf(4, 20, 9, 1, 1, true);
    try std.testing.expect(layout.four);
    try std.testing.expect(layout.levels[0].kind == .uif or layout.levels[0].kind == .uif_xor);
    var state: [texture_state_bytes]u8 = undefined;
    writeTextureState(&state, &layout, .bgra, own_picks, 0x10_0000, 0, 0, 1, 0);
    const first = std.mem.readInt(u64, state[0..8], .little);
    const second = std.mem.readInt(u64, state[8..16], .little);
    try std.testing.expectEqual(@as(u64, 40), (first >> 58 | second << 6) & 0x3FFF);
    try std.testing.expectEqual(@as(u64, 18), second >> (72 - 64) & 0x3FFF);
    try std.testing.expectEqual(@as(u64, 1), second >> (107 - 64) & 1);
    // Of one sample it is the image's own size.
    writeTextureState(&state, &layoutOf(4, 20, 9, 1, 1, false), .bgra, own_picks, 0x10_0000, 0, 0, 1, 0);
    try std.testing.expectEqual(@as(u64, 20), (std.mem.readInt(u64, state[0..8], .little) >> 58 | std.mem.readInt(u64, state[8..16], .little) << 6) & 0x3FFF);
    try std.testing.expectEqual(@as(u64, 9), std.mem.readInt(u64, state[8..16], .little) >> (72 - 64) & 0x3FFF);
}

test "a texel buffer's state is v3dv's of a buffer view: its count a width of 14 bits and a height of the 14 above, one slice, one level, no UIF, its type and swizzle a texture's, sRGB through the transfer function (since 1.271)" {
    // pack_texture_shader_state_from_buffer_view (v3dvx_image.c:178-233).
    var state: [texture_state_bytes]u8 = undefined;
    const count: u32 = 5 << 14 | 1234;
    writeBufferState(&state, .{ .texels = .rgb10a2, .picks = .{ .blue, .green, .red, .alpha } }, 0x20_0040, count);
    const first = std.mem.readInt(u64, state[0..8], .little);
    const second = std.mem.readInt(u64, state[8..16], .little);
    const third = std.mem.readInt(u64, state[16..24], .little);
    try std.testing.expectEqual(@as(u64, 0x20_0040), first & 0xFFFF_FFFF);
    // No array stride, no flag in the address's low bits.
    try std.testing.expectEqual(@as(u64, 0), first >> 32 & 0x1FF_FFFF);
    try std.testing.expectEqual(@as(u64, 1234), (first >> 58 | second << 6) & 0x3FFF);
    try std.testing.expectEqual(@as(u64, 5), second >> (72 - 64) & 0x3FFF);
    try std.testing.expectEqual(@as(u64, 1), second >> (86 - 64) & 0x3FFF);
    try std.testing.expectEqual(TEXTURE_RGB10_A2, second >> (100 - 64) & 0x7F);
    try std.testing.expectEqual(@as(u64, 0), second >> (107 - 64) & 1);
    // A2R10G10B10's SWIZ_ZYXW (v3dvx_formats.c:198).
    try std.testing.expectEqual(SWIZZLE_BLUE, second >> (108 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_GREEN, second >> (111 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_RED, second >> (114 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ALPHA, second >> (117 - 64) & 7);
    // Levels 0 to 0.
    try std.testing.expectEqual(@as(u64, 0), second >> (120 - 64));
    // No UIF, chroma offsets of 1, Cb and Cr the base's.
    try std.testing.expectEqual(@as(u64, 0), third & 0xFF);
    try std.testing.expectEqual(@as(u64, 3), third >> (136 - 128) & 3);
    try std.testing.expectEqual(@as(u64, 0x20_0040 >> 6), third >> (138 - 128) & 0x3FF_FFFF);
    try std.testing.expectEqual(@as(u64, 0x20_0040 >> 6), third >> (164 - 128) & 0x3FF_FFFF);
    // An sRGB one's transfer function, bits 2 to 4, and nothing else
    // different.
    var plain: [texture_state_bytes]u8 = undefined;
    var srgb: [texture_state_bytes]u8 = undefined;
    writeBufferState(&plain, .{ .texels = .rgba }, 0x20_0040, 7);
    writeBufferState(&srgb, bufferTexelsOf(.rgba8srgb).?, 0x20_0040, 7);
    try std.testing.expectEqual(std.mem.readInt(u64, plain[0..8], .little) | 1 << 2, std.mem.readInt(u64, srgb[0..8], .little));
    try std.testing.expectEqualSlices(u8, plain[8..], srgb[8..]);
}

test "the TMU reads a texel buffer of every format a buffer view is made of but the three of three channels of 32 bits, each of a texture's type, A2R10G10B10's red and blue swapped (since 1.271)" {
    for (std.enums.values(facet.shader.TexelFormat)) |format| {
        const read = bufferTexelsOf(format);
        switch (format) {
            .none, .d24, .a1rgb5 => {},
            // v3dvx_formats.c:147-149.
            .rgb32f, .rgb32u, .rgb32i => try std.testing.expect(read == null),
            else => {
                const made = read orelse return error.TestUnexpectedResult;
                // As many channels as the format has, but a packed word's,
                // which the type has as its own.
                if (format.parts() != 3 and format.parts() != made.texels.channels()) return error.TestUnexpectedResult;
            },
        }
    }
    try std.testing.expectEqual([4]Pick{ .blue, .green, .red, .alpha }, bufferTexelsOf(.bgr10a2u).?.picks);
    try std.testing.expectEqual(own_picks, bufferTexelsOf(.rgb10a2u).?.picks);
    try std.testing.expect(bufferTexelsOf(.bgra8srgb).?.srgb and bufferTexelsOf(.bgra8srgb).?.texels == .bgra);
    try std.testing.expect(!bufferTexelsOf(.bgra8888).?.srgb);
}

test "the states have their fields where the packet file has them" {
    const layout = layoutOf(4, 64, 32, 1, 1, false);
    var state: [texture_state_bytes]u8 = undefined;
    writeTextureState(&state, &layout, .bgra, own_picks, 0x10_0000, 0, 0, 1, 0);
    const first = std.mem.readInt(u64, state[0..8], .little);
    const second = std.mem.readInt(u64, state[8..16], .little);
    try std.testing.expectEqual(@as(u64, 0x10_0000), first & 0xFFFF_FFFF);
    const width = (first >> 58 | second << 6) & 0x3FFF;
    try std.testing.expectEqual(@as(u64, 64), width);
    try std.testing.expectEqual(@as(u64, 32), second >> (72 - 64) & 0x3FFF);
    try std.testing.expectEqual(@as(u64, 1), second >> (86 - 64) & 0x3FFF);
    try std.testing.expectEqual(TEXTURE_RGBA8, second >> (100 - 64) & 0x7F);
    try std.testing.expectEqual(SWIZZLE_BLUE, second >> (108 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_GREEN, second >> (111 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_RED, second >> (114 - 64) & 7);
    try std.testing.expectEqual(SWIZZLE_ALPHA, second >> (117 - 64) & 7);
    var sampler: [sampler_state_bytes]u8 = undefined;
    writeSamplerState(&sampler, .{ .mag = .nearest, .min = .nearest, .wrap = @splat(.clamp) });
    const bits = std.mem.readInt(u64, sampler[0..8], .little);
    try std.testing.expectEqual(@as(u64, 7), bits & 7);
    try std.testing.expectEqual(@as(u64, 1), bits >> 48 & 7);
    try std.testing.expectEqual(@as(u64, 15 << 8), bits >> 20 & 0xFFF);
}

/// The first word of the state `state` packs to.
fn samplerWord(state: SamplerState) u64 {
    var into: [sampler_state_bytes]u8 = undefined;
    writeSamplerState(&into, state);
    for (into[8..]) |byte| std.debug.assert(byte == 0);
    return std.mem.readInt(u64, into[0..8], .little);
}

test "a fixed form's sampler state is the words it always had" {
    // What `writeSamplerState` wrote for every sampler until 1.140: the
    // filter both ways, the nearest level, every level, one wrap.
    for ([_]Filter{ .nearest, .bilinear }) |filter| for ([_]Wrap{ .repeat, .clamp }) |wrap| {
        const nearest: u64 = @intFromBool(filter == .nearest);
        const before: u64 = nearest | nearest << 1 | 1 << 2 | (15 << 8) << 20 |
            @intFromEnum(wrap) << 48 | @intFromEnum(wrap) << 51 | @intFromEnum(wrap) << 54;
        try std.testing.expectEqual(before, samplerWord(.{ .mag = filter, .min = filter, .wrap = @splat(wrap) }));
    };
}

test "every field of v3dv's pack_sampler_state lands where v3d_packet.xml has it" {
    const sampler = texture.Sampler{
        .mag_filter = .bilinear,
        .min_filter = .nearest,
        .mipmap = .linear,
        .wrap = .{ .mirrored_repeat, .clamp_to_border, .mirror_clamp_to_edge },
        .border = 0xFFFF_FFFF,
        .lod_bias = -1.5,
        .min_lod = 2.25,
        .max_lod = texture.lod_unclamped,
        .anisotropy = 6,
    };
    const made = samplerOf(&sampler, false).?;
    try std.testing.expect(!made.unnormalized);
    const word = samplerWord(made.state);
    try std.testing.expectEqual(@as(u64, 0), word & 1); // Mag filter Nearest
    try std.testing.expectEqual(@as(u64, 1), word >> 1 & 1); // Min filter Nearest
    try std.testing.expectEqual(@as(u64, 0), word >> 2 & 1); // Mip filter Nearest
    try std.testing.expectEqual(@as(u64, 1), word >> 3 & 1); // Anisotropy Enable
    try std.testing.expectEqual(@as(u64, 0), word >> 4 & 7); // Depth Compare Function, NEVER
    try std.testing.expectEqual(@as(u64, 0), word >> 7 & 1); // sRGB Disable
    try std.testing.expectEqual(@as(u64, 576), word >> 8 & 0xFFF); // Min Level-of-Detail, 2.25 in u4.8
    try std.testing.expectEqual(@as(u64, 15 << 8), word >> 20 & 0xFFF); // Max Level-of-Detail, held to 15
    try std.testing.expectEqual(@as(u64, 0xFE80), word >> 32 & 0xFFFF); // Fixed Bias, -1.5 in s8.8
    try std.testing.expectEqual(@as(u64, 2), word >> 48 & 7); // Wrap S, MIRROR
    try std.testing.expectEqual(@as(u64, 3), word >> 51 & 7); // Wrap T, BORDER
    try std.testing.expectEqual(@as(u64, 4), word >> 54 & 7); // Wrap R, MIRROR_ONCE
    try std.testing.expectEqual(@as(u64, 0), word >> 57 & 1); // Wrap I Border
    try std.testing.expectEqual(@as(u64, 2), word >> 58 & 7); // Border Color Mode, 1111
    try std.testing.expectEqual(@as(u64, 2), word >> 61 & 3); // Maximum Anisotropy, 8 for 6
}

test "anisotropy, the borders and the unnormalized bit as v3dv has them" {
    // v3dvx_device.c:231-239: 16 past 8, 8 past 4, 4 past 2, 2 below.
    const asked = [_]f32{ 1, 1.5, 2, 2.5, 4, 4.5, 8, 9, 16 };
    const codes = [_]?u2{ null, 0, 0, 1, 1, 2, 2, 3, 3 };
    for (asked, codes) |taps, code| {
        const made = samplerOf(&.{ .anisotropy = taps }, false).?;
        try std.testing.expectEqual(code, made.state.anisotropy);
        const word = samplerWord(made.state);
        try std.testing.expectEqual(@as(u64, @intFromBool(code != null)), word >> 3 & 1);
        try std.testing.expectEqual(@as(u64, code orelse 0), word >> 61 & 3);
    }
    // The three borders CreateSampler makes, the TMU's 0000, 0001, 1111.
    for ([_]u32{ 0, 0xFF00_0000, 0xFFFF_FFFF }, [_]u64{ 0, 1, 2 }) |border, mode| {
        const made = samplerOf(&.{ .wrap = @splat(.clamp_to_border), .border = border }, false).?;
        try std.testing.expectEqual(mode, samplerWord(made.state) >> 58 & 7);
    }
    try std.testing.expectEqual(@as(?Sampled, null), samplerOf(&.{ .wrap = @splat(.clamp_to_border), .border = 0x8040_2010 }, false));
    // In texels: bit 1 of parameter 1, beside the address (v3dv_uniforms.c:213-218).
    const table = samplerOf(&.{ .mag_filter = .nearest, .min_filter = .nearest, .max_lod = 0, .wrap = @splat(.clamp_to_edge), .unnormalized = true }, false).?;
    try std.testing.expect(table.unnormalized);
    try std.testing.expectEqual(@as(u64, 0), samplerWord(table.state) >> 20 & 0xFFF);
    try std.testing.expectEqual(@as(u32, 0x1000_0042), parameter1(0x1000_0040, true));
    try std.testing.expectEqual(@as(u32, 0x1000_0040), parameter1(0x1000_0040, false));
}

test "a comparing sampler is taken only where the program writes the reference, and a wild bias or a NaN stays in its field" {
    try std.testing.expectEqual(@as(?Sampled, null), samplerOf(&.{ .compare = .less }, false));
    try std.testing.expectEqual(@as(?Sampled, null), samplerOf(&.{ .compare = .never }, false));
    // Bits 4-6, Vulkan's function as v3dv packs it (v3dvx_device.c:262-264).
    try std.testing.expectEqual(@as(u64, 1), samplerWord(samplerOf(&.{ .compare = .less }, true).?.state) >> 4 & 7);
    try std.testing.expectEqual(@as(u64, 6), samplerWord(samplerOf(&.{ .compare = .greater_or_equal }, true).?.state) >> 4 & 7);
    try std.testing.expectEqual(@as(u64, 0), samplerWord(samplerOf(&.{}, true).?.state) >> 4 & 7);
    const wild = samplerWord(.{ .bias = 1e9, .min_lod = std.math.nan(f32), .max_lod = -3 });
    try std.testing.expectEqual(@as(u64, 0x7FFF), wild >> 32 & 0xFFFF);
    try std.testing.expectEqual(@as(u64, 0), wild >> 8 & 0xFFF);
    try std.testing.expectEqual(@as(u64, 0), wild >> 20 & 0xFFF);
    try std.testing.expectEqual(@as(u64, 0), wild >> 48 & 0x3FF_FFFF); // the wraps, the border and anisotropy untouched
    try std.testing.expectEqual(@as(u64, 0x8000), samplerWord(.{ .bias = -1e9 }) >> 32 & 0xFFFF);
    try std.testing.expectEqual(@as(u64, 0), samplerWord(.{ .bias = std.math.nan(f32) }) >> 32 & 0xFFFF);
}

test "an image of four samples is twice as wide and twice as high, level 0 in UIF however small, and a sample's texel is its place in the quad" {
    // Two by two RGBA8: four by four at four samples, which at one sample
    // would be lineartile (no more than a microtile across); here UIF,
    // aligned to a column of four blocks across and a block down
    // (v3dv_image.c:136-140, 180-183, 206-211).
    try std.testing.expectEqual(Kind.lineartile, layoutOf(4, 4, 4, 1, 1, false).levels[0].kind);
    const small = layoutOf(4, 2, 2, 1, 1, true);
    try std.testing.expectEqual(Kind.uif, small.levels[0].kind);
    try std.testing.expectEqual(@as(u32, 2), small.levels[0].width);
    try std.testing.expectEqual(@as(u32, 2), small.levels[0].height);
    try std.testing.expectEqual(@as(u32, 8), small.levels[0].padded_height);
    try std.testing.expectEqual(@as(u32, 32 * 4 * 8), small.bytes);
    try std.testing.expectEqual(@as(u32, 1), blocksDown(&small, 0));

    // 64 x 64 RGBA8 is the UIF level 128 x 128 is at one sample.
    const big = layoutOf(4, 64, 64, 1, 1, true);
    const twice = layoutOf(4, 128, 128, 1, 1, false);
    try std.testing.expectEqual(twice.levels[0].kind, big.levels[0].kind);
    try std.testing.expectEqual(twice.levels[0].padded_height, big.levels[0].padded_height);
    try std.testing.expectEqual(twice.bytes, big.bytes);
    try std.testing.expectEqual(@as(u32, 128 * 4 * 128), big.bytes);

    // R5G6B5, 30 x 20: 60 x 40, a microtile 8 x 4 at two bytes, so 64
    // across and 40 down, five rows of blocks and no padding.
    const narrow = layoutOf(2, 30, 20, 1, 1, true);
    try std.testing.expectEqual(Kind.uif, narrow.levels[0].kind);
    try std.testing.expectEqual(@as(u32, 40), narrow.levels[0].padded_height);
    try std.testing.expectEqual(@as(u32, 64 * 2 * 40), narrow.bytes);

    // The samples across the quad and then down, as v3d's compiler
    // fetches sample s (v3d_nir_lower_txf_ms.c:46-51).
    const quads = [_][2]u32{ .{ 6, 10 }, .{ 7, 10 }, .{ 6, 11 }, .{ 7, 11 } };
    for (quads, 0..) |want, sample| try std.testing.expectEqual(want, sampleTexel(3, 5, @intCast(sample)));
    // Every sample of every pixel its own four bytes, inside the level.
    var seen = std.AutoHashMap(u32, void).init(std.testing.allocator);
    defer seen.deinit();
    for (0..20) |y| for (0..30) |x| for (0..4) |sample| {
        const at = sampleTexel(@intCast(x), @intCast(y), @intCast(sample));
        const offset = texelOffset(&narrow, 0, at[0], at[1]);
        try std.testing.expect(offset + 2 <= narrow.bytes);
        try std.testing.expect(!(try seen.getOrPut(offset)).found_existing);
    };
}
