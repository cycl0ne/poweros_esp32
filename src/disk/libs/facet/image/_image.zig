// SPDX-License-Identifier: MIT
//! An image, a view of one, the formats they come in, and a copy from a
//! buffer into one.
//!
//! **What an image is for decides how it lies in its memory.** Its kind
//! is settled as it is made:
//! - an attachment drawn into, and any linear image, is `rows` - row
//!   after row, each starting on a cache line, as the rasterizer writes
//!   its tiles back and the display reads them;
//! - an optimal image to be sampled is a `texture` - by the rasterizer's
//!   texture layout (sdk.facet.texture): blocks of 4 x 4 texels, an 8888
//!   texel spread to 64 bits, the levels after one another; on a device that
//!   samples in its own way, by that device's (Ops.texture_memory);
//! - a depth attachment is `depth`: its pixels live in the tiles alone,
//!   cleared as each tile starts and never stored, so its memory is never
//!   touched and, where it is made transient, may be of the lazily
//!   allocated type.
//!
//! **An image both drawn into and sampled is `rows`** (since 1.119), and
//! sampled where its rows lie, as a sampled depth attachment is: nothing
//! copied and nothing kept twice (`sampledRows`). That is llvmpipe's way,
//! which lays every texture out the one way whatever it is bound as
//! (`llvmpipe_texture_layout`, src/gallium/drivers/llvmpipe/
//! lp_texture.c:154-223). On a device whose images lie in a layout of its
//! own (`Ops.texture_memory`, the V3D) such an image lies in that layout
//! instead (since 1.210), each layer a texture of its own as the device
//! keeps one, and the pass stores into the level its view names where
//! the TMU reads it, as v3dv keeps every optimal image in UIF whatever
//! its usage (src/broadcom/vulkan/v3dv_image.c:481-483); so does one of
//! more than one level there (`deviceLaid`).
//!
//! **An image kept in rows may have levels** (since 1.119), as a depth
//! attachment may since 1.63: each level's rows after the level before,
//! each row on a cache line, and the whole pyramid again for each layer
//! (`rowsAt`). A pass draws into the level its framebuffer's view names.
//!
//! **A texture may have layers**: an array's, a cube's six faces, or a 3D
//! image's slices. Each lies as a whole texture does, `layer_bytes` from the
//! one before, so a 3D image's level is that level of each slice, and has
//! half the slices of the level before it (`texture.Texture.slicesAt`).
//!
//! **An image may have four samples a pixel** (since 1.98), on a device that
//! draws them: each sample's plane is the whole image at one sample, every
//! layer of it, the next sample's plane after it (`Image.samples`). One of a
//! colour format that is sampled is `rows` (since 1.110): Vulkan fetches it
//! a texel at a time and never filters it, so its rows are the texture as
//! they lie, each sample's plane a texture's worth after the one before
//! (`sampledRows`).
//!
//! **Some formats are not kept** (`_decode`): compressed and float textures
//! are unpacked as they are copied in. `format` is what is kept, and
//! `given_format` what was asked for.
//!
//! A swapchain's images are `rows` over the display's buffers, made by the
//! swapchain and never bound: what is drawn into one is handed on to the
//! display tile by tile (`Display`), as the display does not see what the
//! processor's caches hold.

const std = @import("std");
const sdk = @import("sdk");
const facet = sdk.facet;
const texture = facet.texture;
const shader = facet.shader;
const Device = @import("../device/_device.zig").Device;
const _memory = @import("../memory/_memory.zig");
const _driver = @import("../driver/_driver.zig");
const DeviceMemory = _memory.DeviceMemory;
const max_image_dimension = @import("../instance/_instance.zig").max_image_dimension;
const drawable = @import("../surface/_surface.zig").drawable;
const _decode = @import("_decode.zig");
const _instance = @import("../instance/_instance.zig");
const rtg = sdk.rtg;
const RtgBase = sdk.interface.rtg.RtgBase;

pub const Kind = enum { rows, texture, depth };

pub const Image = struct {
    device: *Device,
    format: facet.Format,
    /// What the program made it as, and copies texels in as.
    given_format: facet.Format,
    width: u32,
    height: u32,
    levels: u32,
    /// An array's layers, a cube's faces, or a 3D image's slices.
    layers: u32 = 1,
    /// From a layer to the next. Of a 3D image on a device of a layout of
    /// its own, from one slice of level 0 to the next, the device placing
    /// the slices of each level (`Ops.texture_memory`, since 1.141).
    layer_bytes: u64 = 0,
    /// The samples each pixel holds: 1, or 4 on a device that draws them
    /// (`Capabilities.multisampling`, since 1.98). Sample s of a pixel lies
    /// `s * sample_bytes` past sample 0, `sample_bytes` being the whole of
    /// the image at one sample, every layer of it. That is llvmpipe's
    /// layout, its `sample_stride` the size of the single-sampled texture
    /// and its size that times the samples (`llvmpipe_texture_layout`,
    /// src/gallium/drivers/llvmpipe/lp_texture.c).
    samples: u32 = 1,
    /// Given wherever an image is made, a swapchain's as well, since every
    /// copy and clear steps through the planes by it (since 1.99). 0 for
    /// an image whose samples lie together (`quads`).
    sample_bytes: u64,
    /// An image of four samples whose device lays them out its own way,
    /// each pixel's four together: the V3D's, as v3dv lays one out, an
    /// image of twice the width and twice the height, each pixel a 2 x 2
    /// quad of it, in UIF (v3dv_image.c:136-140, 180-183). Its memory is
    /// what `Ops.texture_memory` says for four samples, and its texels are
    /// where `Ops.texture_offset` says, the rows its kind has elsewhere
    /// being none of it (since 1.146). Its kind is still `rows` or
    /// `depth`, what it is drawn into as.
    quads: bool = false,
    /// Of a plane `sampleOf` made of an image with `quads`: which of its
    /// samples the plane is, the device finding it in each pixel's quad.
    sample: u32 = 0,
    /// A 3D image: its slices are reached by z, not by layer.
    volume: bool = false,
    /// A 1D image, which this library keeps as a texture of one row: its
    /// height and depth are 1 and its levels halve its width alone. The
    /// flag is what tells it from a 2D image a row high, which is a
    /// different thing to Vulkan and takes different view types.
    /// (Since 1.86.)
    line: bool = false,
    /// IMAGE_CREATE_CUBE_COMPATIBLE.
    cube: bool = false,
    /// IMAGE_CREATE_PACKED_TEXELS: an 8888 texel kept in the 32 bits of
    /// its word rather than spread over 64 (`texture.Format.argb8888`,
    /// `Capabilities.small_texels`, since 1.48).
    packed_texels: bool = false,
    /// IMAGE_CREATE_MUTABLE_FORMAT: its texels kept as they lie, the bytes
    /// a copy gives them, so that a view of another format Vulkan has
    /// compatible with its own reads them that format's way (`takesView`,
    /// since 1.131).
    mutable: bool = false,
    usage: u32,
    kind: Kind,
    /// `rows`: the bytes from one row to the next.
    pitch: u32 = 0,
    /// What it needs of its memory, and what the memory's offset has to be
    /// a multiple of.
    bytes: u64,
    alignment: u64 = _memory.alignment,
    /// Where it is bound, and its first byte there; null in lazily
    /// allocated memory.
    memory: ?*DeviceMemory = null,
    offset: u64 = 0,
    data: ?[*]u8 = null,
    /// `texture`: its levels as a sample reads them, over its memory once
    /// bound. On a device that samples in its own way these say nothing of
    /// where the texels are.
    texels: texture.Texture = undefined,
    /// Where a device with a processor of its own reaches it; 0 until it has
    /// been asked for.
    driver_address: u32 = 0,
    /// A swapchain's: its memory is a buffer of the display's, never
    /// bound or destroyed by the program.
    presentable: bool = false,
    /// Where what is drawn into it is handed on to; null for memory the
    /// processor alone reads.
    display: ?Display = null,
};

/// A buffer of the display's an image is: each rectangle drawn into it
/// handed on with rtg's RefreshRect.
pub const Display = struct {
    rb: *RtgBase,
    bitmap: *rtg.RtgBitMap,

    pub fn handOn(display: Display, x: u32, y: u32, width: u32, height: u32) void {
        const rect = rtg.RtgRect{ .x = @intCast(x), .y = @intCast(y), .width = @intCast(width), .height = @intCast(height) };
        _ = display.rb.RefreshRect(display.bitmap, &rect);
    }
};

pub const ImageView = struct {
    image: *Image,
    /// What its texels are read as and what a pass draws into it in: the
    /// image's own format, or since 1.131 another Vulkan has compatible
    /// with it, of an image made IMAGE_CREATE_MUTABLE_FORMAT.
    format: facet.Format,
    base_level: u32,
    level_count: u32,
    base_layer: u32 = 0,
    layer_count: u32 = 1,
    /// Whether it is of type `cube_array`: its layers cubes of six one
    /// after another, which the V3D's TMU is told as many cubes deep where
    /// it samples them and as many layers where it reads them as a storage
    /// image, as v3dv packs a view of VK_IMAGE_VIEW_TYPE_CUBE_ARRAY
    /// (v3dvx_image.c:89-93, :171-174; since 1.234).
    cubes: bool = false,
    /// Whether it is of a depth image's stencil alone, IMAGE_ASPECT_STENCIL
    /// of a format holding one: what the V3D's TMU reads as R8G8B8A8_UINT
    /// where the image is D24_UNORM_S8_UINT, as v3dv reads it
    /// (v3dv_image.c:781-800; since 1.240).
    stencil: bool = false,
    /// `texture`: the levels it takes, as a sample reads them.
    texels: texture.Texture = undefined,
    /// Its component swizzle, which its texels apply (since 1.120): kept
    /// here as well for a view without texels, which a framebuffer takes
    /// only where it swizzles nothing.
    swizzle: texture.Swizzle = .{},
    /// `rows`: its pixels, for a fragment function of a later subpass to
    /// read (`IMAGE_USAGE_INPUT_ATTACHMENT`, `shader.Resources.input`).
    /// Nothing to read where the image is of another kind.
    rows: shader.Attachment = .{},
};

/// How a row of an image starts: on a cache line.
const row_alignment = 64;

/// Whether a format of an attachment has a depth.
pub fn hasDepth(format: facet.Format) bool {
    return depthBits(format) != 0;
}

/// Whether a format of an attachment has a stencil.
pub fn hasStencil(format: facet.Format) bool {
    return format == .s8_uint or format == .d16_unorm_s8_uint or format == .d24_unorm_s8_uint;
}

/// The bits of a format's depth: 16, 24 (since 1.222), or 0 for one that
/// has none.
pub fn depthBits(format: facet.Format) u32 {
    return switch (format) {
        .d16_unorm, .d16_unorm_s8_uint => 16,
        .x8_d24_unorm_pack32, .d24_unorm_s8_uint => 24,
        else => 0,
    };
}

/// Where a pixel's depth lies in its bytes, and where its stencil does,
/// for a plane read through `texture.Format.d16`, `d24` or `r8`:
/// `d16_unorm_s8_uint` holds the depth first and the stencil after it, a
/// format of 24 bits the depth in the top three bytes of its word, which
/// `d24` reads, and the stencil or nothing in the first, and a format of
/// one alone holds it at the pixel's first byte.
pub fn depthOffset(format: facet.Format) u32 {
    _ = format;
    return 0;
}

pub fn stencilOffset(format: facet.Format) u32 {
    return if (format == .d16_unorm_s8_uint) 2 else 0;
}

/// Where one aspect of a pixel of a depth or stencil format lies in its
/// bytes, `bytes` of them from `at`, and how many a buffer copy gives it,
/// as Vulkan has a copy of one aspect lie in a buffer: a D16_UNORM depth
/// in 2, a stencil in 1, and a D24 one's in 4 with the depth in the low
/// 24 bits, which this library keeps in the top three of its word
/// ("Copying Data Between Buffers and Images"). lavapipe moves an aspect
/// between the two the same way (`handle_copy_image_to_buffer2`,
/// src/gallium/frontends/lavapipe/lvp_execute.c:2442-2449, and
/// `copy_depth_rect`, lvp_image.c:1246-1292), and v3dv turns a D24 word
/// round on the copy, its hardware having the depth on top as this
/// library does (v3dvx_meta_common.c:436-445). Null for a colour format,
/// or an aspect the format has not. (Since 1.222: before, a copy moved a
/// D16_UNORM_S8_UINT pixel's four bytes whichever aspect it named.)
pub const Lane = struct { at: u32, bytes: u32, buffer: u32 };

pub fn laneOf(format: facet.Format, aspect: u32) ?Lane {
    const depth = aspect == facet.IMAGE_ASPECT_DEPTH;
    const stencil = aspect == facet.IMAGE_ASPECT_STENCIL;
    const depth_16 = Lane{ .at = 0, .bytes = 2, .buffer = 2 };
    const depth_24 = Lane{ .at = 1, .bytes = 3, .buffer = 4 };
    return switch (format) {
        .d16_unorm => if (depth) depth_16 else null,
        .s8_uint => if (stencil) .{ .at = 0, .bytes = 1, .buffer = 1 } else null,
        .d16_unorm_s8_uint => if (depth) depth_16 else if (stencil) .{ .at = 2, .bytes = 1, .buffer = 1 } else null,
        .x8_d24_unorm_pack32 => if (depth) depth_24 else null,
        .d24_unorm_s8_uint => if (depth) depth_24 else if (stencil) .{ .at = 0, .bytes = 1, .buffer = 1 } else null,
        else => null,
    };
}

/// A pixel's aspect `lane` as a buffer holds it, into `into`: its bytes,
/// and nothing in the rest.
pub fn laneOut(lane: Lane, pixel: []const u8, into: []u8) void {
    @memcpy(into[0..lane.bytes], pixel[lane.at..][0..lane.bytes]);
    @memset(into[lane.bytes..lane.buffer], 0);
}

/// The same back into the pixel, its other aspect left as it lies.
pub fn laneIn(lane: Lane, from: []const u8, pixel: []u8) void {
    @memcpy(pixel[lane.at..][0..lane.bytes], from[0..lane.bytes]);
}

/// How a fragment function reads the pixels of an image kept in rows;
/// `.none` for a format rows are not kept in, a depth among them
/// (`shader.Attachment`).
pub fn rowFormat(format: facet.Format) shader.TexelFormat {
    return switch (format) {
        .b8g8r8a8_unorm => .bgra8888,
        .r8g8b8a8_unorm => .rgba8888,
        .r5g6b5_unorm_pack16 => .rgb565,
        // And a colour attachment the tiles keep in its own bytes, read
        // as they lie (since 1.226).
        else => targetTexels(format),
    };
}

/// The texel format a colour attachment of `format` is kept in by the
/// tiles of a device with `Capabilities.texel_targets`, its own bytes, a
/// fragment's colour blended against what they hold in floats and
/// written back at the format's width, as llvmpipe draws into a surface
/// of its format (`generate_unswizzled_blend`, src/gallium/drivers/
/// llvmpipe/lp_state_fs.c); `.none` for the three of 8 bits a channel a
/// display has, which the tiles keep as 0xAARRGGBB, and for any format
/// that is no colour attachment. A8B8G8R8_UNORM_PACK32 is R8G8B8A8_UNORM's
/// bytes, and A8B8G8R8_SRGB_PACK32 R8G8B8A8_SRGB's. (Since 1.226,
/// docs/facet-vulkan10.md item 36.)
///
/// And the twenty-one of whole numbers since 1.227, which are written as
/// the numbers a fragment function gives and never blended, as llvmpipe
/// takes a pure integer format's outputs as the integers they are and
/// turns its blend off (lp_state_fs.c:2738-2753, :4688-4690).
pub fn targetTexels(format: facet.Format) shader.TexelFormat {
    return switch (format) {
        .r8_unorm => .r8,
        .r8g8_unorm => .rg8,
        .a8b8g8r8_unorm_pack32 => .rgba8888,
        .r8g8b8a8_srgb, .a8b8g8r8_srgb_pack32 => .rgba8srgb,
        .b8g8r8a8_srgb => .bgra8srgb,
        .a2b10g10r10_unorm_pack32 => .rgb10a2,
        .a1r5g5b5_unorm_pack16 => .a1rgb5,
        .r16_sfloat => .r16f,
        .r16g16_sfloat => .rg16f,
        .r16g16b16a16_sfloat => .rgba16f,
        .r32_sfloat => .r32f,
        .r32g32_sfloat => .rg32f,
        .r32g32b32a32_sfloat => .rgba32f,
        // Since 1.227. The A8B8G8R8 words are the R8G8B8A8 bytes, as in a
        // texture (`keptFormat`).
        .r8_uint => .r8u,
        .r8_sint => .r8i,
        .r8g8_uint => .rg8u,
        .r8g8_sint => .rg8i,
        .r8g8b8a8_uint, .a8b8g8r8_uint_pack32 => .rgba8u,
        .r8g8b8a8_sint, .a8b8g8r8_sint_pack32 => .rgba8i,
        .a2b10g10r10_uint_pack32 => .rgb10a2u,
        .r16_uint => .r16u,
        .r16_sint => .r16i,
        .r16g16_uint => .rg16u,
        .r16g16_sint => .rg16i,
        .r16g16b16a16_uint => .rgba16u,
        .r16g16b16a16_sint => .rgba16i,
        .r32_uint => .r32u,
        .r32_sint => .r32i,
        .r32g32_uint => .rg32u,
        .r32g32_sint => .rg32i,
        .r32g32b32a32_uint => .rgba32u,
        .r32g32b32a32_sint => .rgba32i,
        else => .none,
    };
}

/// Whether the tiles keep `format` as whole numbers: one of the
/// twenty-one of `targetTexels` that a fragment function writes as
/// numbers, its clears read as `uint32` or `int32`, never blended, and
/// resolved by keeping one sample. (Since 1.227.)
pub fn wholeTarget(format: facet.Format) bool {
    return wholeNumbers(format);
}

/// How a shader function writes the pixels of an image kept in rows, as
/// the texture over them (`texture.Texture.linear`): null for a format
/// whose rows no function writes through. `r8g8b8a8_unorm` is one of
/// those: a texture of 8888 is 0xAARRGGBB, as `b8g8r8a8_unorm`'s rows
/// are, and the one that reads a word with red in its low byte,
/// `texture.Format.rgba8`, is read only where an image kept in rows is
/// sampled (`sampledRowFormat`, since 1.110), which nothing writes
/// through. (Since 1.56.)
pub fn rowTexture(format: facet.Format) ?texture.Format {
    return switch (format) {
        .b8g8r8a8_unorm => .argb8888,
        .r5g6b5_unorm_pack16 => .rgb565,
        else => null,
    };
}

/// Whether a texture of `format` keeps channels of its own rather than
/// the 8888 colour a sample makes of them
/// (`Capabilities.wide_channels`, since 1.69): and the signed ones of 8
/// bits and 16 since 1.253, an A8B8G8R8 word R8G8B8A8's bytes, and the
/// 2-10-10-10 word since 1.254.
pub fn wideChannels(format: facet.Format) bool {
    return switch (format) {
        .r8g8_unorm, .r16_unorm, .r16g16_unorm, .r16g16b16a16_unorm => true,
        .r8_snorm, .r8g8_snorm, .r8g8b8a8_snorm, .a8b8g8r8_snorm_pack32, .r16_snorm, .r16g16_snorm, .r16g16b16a16_snorm => true,
        .a2b10g10r10_unorm_pack32 => true,
        else => false,
    };
}

/// Whether a texture of `format` keeps whole numbers rather than a colour
/// or a part of one: Vulkan's `_uint` and `_sint` formats, one channel,
/// two or four, of 8, 16 or 32 bits
/// (`Capabilities.whole_textures`, since 1.70), and since 1.127 the
/// A8B8G8R8 words of the 8-bit four, which are the same bytes, and since
/// 1.254 the 2-10-10-10 word of whole numbers.
pub fn wholeNumbers(format: facet.Format) bool {
    return switch (format) {
        .a2b10g10r10_uint_pack32 => true,
        .r8_uint, .r8g8_uint, .r8g8b8a8_uint, .r8_sint, .r8g8_sint, .r8g8b8a8_sint => true,
        .a8b8g8r8_uint_pack32, .a8b8g8r8_sint_pack32 => true,
        .r16_uint, .r16g16_uint, .r16g16b16a16_uint, .r16_sint, .r16g16_sint, .r16g16b16a16_sint => true,
        .r32_uint, .r32g32_uint, .r32g32b32a32_uint, .r32_sint, .r32g32_sint, .r32g32b32a32_sint => true,
        else => false,
    };
}

/// Whether an image kept in rows is written through as a storage image:
/// drawn into and written through at once, its rows being the texture a
/// function writes (`rowTexture`, since 1.56).
pub fn writtenRows(image: *const Image) bool {
    return image.kind == .rows and image.usage & facet.IMAGE_USAGE_STORAGE != 0;
}

/// Whether an image kept in rows is sampled (`shapeFor`): one of four
/// samples a pixel, kept in rows as it is copied and resolved, those rows
/// the texture a fragment function fetches each sample of
/// (`texture.Texture.sampleOf`, since 1.110); or since 1.119 one drawn
/// into, or read as an input attachment, as well, those rows the texture
/// a sample filters, at every level they have. A depth attachment's is
/// `sampledDepth`.
pub fn sampledRows(image: *const Image) bool {
    return image.kind == .rows and image.usage & facet.IMAGE_USAGE_SAMPLED != 0;
}

/// How such an image's rows are read as a texture: a format of 8888 as the
/// word it is - `b8g8r8a8_unorm`'s 0xAARRGGBB as `argb8888`, and
/// `r8g8b8a8_unorm`'s, red in the low byte, as `rgba8` - and R5G6B5 as
/// `rgb565`. Null for any other. (Since 1.110.)
pub fn sampledRowFormat(format: facet.Format) ?texture.Format {
    return switch (format) {
        .r8g8b8a8_unorm => .rgba8,
        // A colour attachment the tiles keep in its own bytes, as a
        // texture of the format reads them where they lie, where there
        // is one (since 1.226): R8_UNORM, R8G8_UNORM and the floats of
        // four channels and of one, and the whole numbers (since 1.227);
        // the floats of one channel and two since 1.252, and the
        // 2-10-10-10 words since 1.254, A2B10G10R10_UINT_PACK32 among the
        // whole numbers. A sampler reads none of the others yet, which
        // their formats do not say SAMPLED_IMAGE of (item 34).
        else => if (targetTexels(format) != .none) lyingFormat(format) else rowTexture(format),
    };
}

/// Whether an image has texels a descriptor hands a function, which
/// BindImageMemory lays over its memory: a texture, a depth attachment
/// sampled where it lies, an attachment written through as a storage
/// image, and an image kept in rows sampled where they lie - one of four
/// samples since 1.110, and one drawn into as well since 1.119.
pub fn hasTexels(image: *const Image) bool {
    return image.kind == .texture or sampledDepth(image) or writtenRows(image) or sampledRows(image);
}

/// The bytes a texel, a pixel or a vertex's value of `format` takes; 0
/// for one facet.library does not know.
pub fn bytesOf(format: facet.Format) u32 {
    return switch (format) {
        // One byte of red a texel (since 1.48).
        .s8_uint, .r8_unorm => 1,
        .r5g6b5_unorm_pack16, .d16_unorm => 2,
        // The channels a texture keeps as they lie (since 1.69).
        .r8g8_unorm, .r16_unorm => 2,
        .r16g16_unorm => 4,
        .r16g16b16a16_unorm => 8,
        // And the signed ones (since 1.253).
        .r8_snorm => 1,
        .r8g8_snorm, .r16_snorm => 2,
        .r8g8b8a8_snorm, .a8b8g8r8_snorm_pack32, .r16g16_snorm => 4,
        .r16g16b16a16_snorm => 8,
        // The whole numbers of 1.70: one channel, two or four, of 8, 16
        // or 32 bits.
        .r8_uint, .r8_sint => 1,
        .r8g8_uint, .r8g8_sint, .r16_uint, .r16_sint => 2,
        .r8g8b8a8_uint, .r8g8b8a8_sint, .a8b8g8r8_uint_pack32, .a8b8g8r8_sint_pack32, .r16g16_uint, .r16g16_sint, .r32_uint, .r32_sint => 4,
        .r16g16b16a16_uint, .r16g16b16a16_sint, .r32g32_uint, .r32g32_sint => 8,
        .r32g32b32a32_uint, .r32g32b32a32_sint => 16,
        .d16_unorm_s8_uint => 4,
        // 24 bits of depth and a byte below them (since 1.222).
        .x8_d24_unorm_pack32, .d24_unorm_s8_uint => 4,
        .r8g8b8a8_unorm, .b8g8r8a8_unorm, .r32_sfloat => 4,
        // The float formats a texture keeps as they lie (since 1.45), and
        // the vertex ones, which are the same sizes.
        .b10g11r11_ufloat_pack32, .e5b9g9r9_ufloat_pack32 => 4,
        // The colour attachments the tiles keep in their own bytes
        // (`targetTexels`, since 1.226) that were not here already.
        .a1r5g5b5_unorm_pack16, .r16_sfloat => 2,
        .r8g8b8a8_srgb, .b8g8r8a8_srgb, .a8b8g8r8_unorm_pack32, .a8b8g8r8_srgb_pack32 => 4,
        .a2b10g10r10_unorm_pack32, .r16g16_sfloat => 4,
        // And of whole numbers (since 1.227).
        .a2b10g10r10_uint_pack32 => 4,
        .r16g16b16a16_sfloat, .r32g32_sfloat => 8,
        .r32g32b32_sfloat => 12,
        .r32g32b32a32_sfloat => 16,
        else => 0,
    };
}

/// How a sampled image of `format` keeps its texels, or null for a format
/// that cannot be sampled.
pub fn textureFormat(format: facet.Format) ?texture.Format {
    return keptFormat(format, false);
}

/// The same, with IMAGE_CREATE_PACKED_TEXELS: an 8888 texel is then kept
/// in the 32 bits of its word rather than spread over 64, which is the
/// same colour in half the memory (`Capabilities.small_texels`,
/// since 1.48). The flag means nothing to any other format.
pub fn keptFormat(format: facet.Format, packed_texels: bool) ?texture.Format {
    return switch (format) {
        .b8g8r8a8_unorm, .r8g8b8a8_unorm => if (packed_texels) .argb8888 else .rgba8888,
        .r5g6b5_unorm_pack16 => .rgb565,
        // One byte of red a texel, read as (red, 0, 0, 1) (since 1.48).
        .r8_unorm => .r8,
        // Kept in their blocks and decoded as they are sampled, on a
        // device that says so (`Capabilities.kept_compressed`).
        .bc1_rgba_unorm_block => .bc1,
        .bc1_rgb_unorm_block => .bc1_rgb,
        .bc2_unorm_block => .bc2,
        .bc3_unorm_block => .bc3,
        // One channel and two, each the block BC3 keeps its alpha in
        // (since 1.72).
        .bc4_unorm_block => .bc4,
        .bc5_unorm_block => .bc5,
        // Subsets, modes and indices, in the same 16 bytes (since 1.73).
        .bc7_unorm_block => .bc7,
        // And BC6H's three channels of half float (since 1.74).
        .bc6h_ufloat_block => .bc6hu,
        .bc6h_sfloat_block => .bc6hs,
        // Kept as the floats they were copied in as, and rounded to 8 bits
        // a channel as they are sampled, on a device that says so
        // (`Capabilities.kept_floats`).
        .r16g16b16a16_sfloat => .rgba16f,
        .r32g32b32a32_sfloat => .rgba32f,
        .b10g11r11_ufloat_pack32 => .rg11b10f,
        .e5b9g9r9_ufloat_pack32 => .rgb9e5,
        // One float a texel, read as (red, 0, 0, 1) (since 1.57): a
        // height field, a mask or an accumulation buffer a function
        // writes through.
        .r32_sfloat => .r32f,
        // One half-float a texel and two, and two floats, read as
        // (red, 0, 0, 1) and (red, green, 0, 1) (since 1.252).
        .r16_sfloat => .r16f,
        .r16g16_sfloat => .rg16f,
        .r32g32_sfloat => .rg32f,
        // Channels of the texture's own, kept as they lie, on a device
        // that says so (`Capabilities.wide_channels`, since
        // 1.69): two bytes of red and green, and 16 bits a channel.
        .r8g8_unorm => .rg8,
        .r16_unorm => .r16,
        .r16g16_unorm => .rg16,
        .r16g16b16a16_unorm => .rgba16,
        // And the signed ones of 8 bits and 16, -1 to 1 a channel (since
        // 1.253); an A8B8G8R8 word is R8G8B8A8's bytes.
        .r8_snorm => .r8sn,
        .r8g8_snorm => .rg8sn,
        .r8g8b8a8_snorm, .a8b8g8r8_snorm_pack32 => .rgba8sn,
        .r16_snorm => .r16sn,
        .r16g16_snorm => .rg16sn,
        .r16g16b16a16_snorm => .rgba16sn,
        // And the 2-10-10-10 word, three of 10 bits and an alpha of 2
        // (since 1.254).
        .a2b10g10r10_unorm_pack32 => .rgb10a2,
        // Whole numbers, likewise kept as they lie, on a device that says
        // so (`Capabilities.whole_textures`, since 1.70).
        .r8_uint => .r8u,
        .r8g8_uint => .rg8u,
        .r8g8b8a8_uint, .a8b8g8r8_uint_pack32 => .rgba8u,
        .r8_sint => .r8i,
        .r8g8_sint => .rg8i,
        .r8g8b8a8_sint, .a8b8g8r8_sint_pack32 => .rgba8i,
        .r16_uint => .r16u,
        .r16g16_uint => .rg16u,
        .r16g16b16a16_uint => .rgba16u,
        .r16_sint => .r16i,
        .r16g16_sint => .rg16i,
        .r16g16b16a16_sint => .rgba16i,
        .r32_uint => .r32u,
        .r32g32_uint => .rg32u,
        .r32g32b32a32_uint => .rgba32u,
        .r32_sint => .r32i,
        .r32g32_sint => .rg32i,
        .r32g32b32a32_sint => .rgba32i,
        // And the 2-10-10-10 word of them (since 1.254).
        .a2b10g10r10_uint_pack32 => .rgb10a2u,
        // A depth sampled where it lies, in rows
        // (`Capabilities.sampled_depth`).
        .d16_unorm => .d16,
        .x8_d24_unorm_pack32 => .d24,
        else => null,
    };
}

/// How a texture keeps texels of `format` as they lie - the bytes a copy
/// gives it, nothing spread or reordered - which is how an image made
/// IMAGE_CREATE_MUTABLE_FORMAT keeps its own, and how a view of it reads
/// them in another format: B8G8R8A8's word as `argb8888`, R8G8B8A8's four
/// bytes as `rgba8`, and every other format as a texture keeps it
/// already. Null for a format no texture keeps as it lies: one unpacked
/// as it is copied in on every device - ETC2, EAC, and the two of four
/// channels in 16 bits - or one no image is made of. (Since 1.131.)
///
/// That is how llvmpipe keeps every texture, in its format's own bytes
/// (`llvmpipe_texture_layout`, src/gallium/drivers/llvmpipe/
/// lp_texture.c:154-223), which is why lavapipe can hand a view's format
/// to a sampler view of the same resource and nothing else
/// (`lvp_CreateImageView`, src/gallium/frontends/lavapipe/
/// lvp_image.c:483, `lvp_create_samplerview` :350-365).
pub fn lyingFormat(format: facet.Format) ?texture.Format {
    return switch (format) {
        .b8g8r8a8_unorm => .argb8888,
        .r8g8b8a8_unorm => .rgba8,
        else => keptFormat(format, false),
    };
}

/// Whether the device `can` says of keeps texels of `format` as they lie
/// (`lyingFormat`) rather than unpacking them as they are copied in: a
/// compressed format's blocks and a float format's floats where it keeps
/// those (`Capabilities.kept_compressed`, `kept_floats`), a texture's own
/// channels and its whole numbers likewise (`wide_channels`,
/// `whole_textures`), and an 8888 word's 32 bits and R8_UNORM's byte
/// where it keeps a texel smaller than its colour (`small_texels`).
/// R5G6B5's 16 bits are kept as they lie everywhere. (Since 1.131.)
fn keepsAsTheyLie(can: *const _instance.Capabilities, format: facet.Format) bool {
    if (lyingFormat(format) == null) return false;
    if (_decode.blockBytes(format) != 0) return can.kept_compressed;
    if (_decode.texelBytes(format) != 0) return can.kept_floats;
    if (wideChannels(format)) return can.wide_channels;
    if (wholeNumbers(format)) return can.whole_textures;
    return switch (format) {
        .b8g8r8a8_unorm, .r8g8b8a8_unorm, .r8_unorm => can.small_texels,
        else => true,
    };
}

/// How a texture image keeps its texels: as they lie where it was made
/// IMAGE_CREATE_MUTABLE_FORMAT (`lyingFormat`, since 1.131), and as
/// `keptFormat` has it otherwise.
fn keptBy(image: *const Image) ?texture.Format {
    return if (image.mutable) lyingFormat(image.format) else keptFormat(image.format, image.packed_texels);
}

/// Whether a view of `view` may be made of an image of `image`, by
/// Vulkan's format compatibility classes (58.1.8, "Format Compatibility
/// Classes"): the one format; two colour formats that are not compressed
/// and take the same bytes a texel; and two compressed formats whose
/// blocks differ in nothing but how their texels' numbers are read, which
/// Vulkan numbers in pairs, from BC1_RGB_UNORM_BLOCK and
/// BC1_RGB_SRGB_BLOCK (131 and 132) to ASTC_12x12_UNORM_BLOCK and
/// ASTC_12x12_SRGB_BLOCK (183 and 184). A depth or a stencil format is
/// compatible with itself alone. (Since 1.131.)
pub fn compatible(image: facet.Format, view: facet.Format) bool {
    if (image == view) return true;
    if (hasDepth(image) or hasStencil(image) or hasDepth(view) or hasStencil(view)) return false;
    const first = compressedClass(image);
    const second = compressedClass(view);
    if (first != null or second != null) return first != null and second != null and first.? == second.?;
    const size = texelSize(image);
    return size != 0 and size == texelSize(view);
}

/// A compressed format's class, the pair of formats Vulkan numbers it in;
/// null for a format that is not compressed.
fn compressedClass(format: facet.Format) ?u32 {
    const value = @intFromEnum(format);
    if (value < 131 or value > 184) return null;
    return (value - 131) / 2;
}

/// The bytes a texel of a format that is not compressed takes, whether a
/// texture keeps it as it lies or unpacks it; 0 for one no image is made
/// of.
fn texelSize(format: facet.Format) u32 {
    const kept = bytesOf(format);
    return if (kept != 0) kept else _decode.unpackedBytes(format);
}

/// Whether a view in a format of `features` may be made of an image made
/// for `usage`: Vulkan has a view made only of an image a view is for
/// (VUID-VkImageViewCreateInfo-image-04441), its format having a feature
/// at all (-None-02273), and that format do whatever the image is for -
/// be sampled, written through, drawn into or read as an input attachment
/// (VUID-VkImageViewCreateInfo-usage-02274, -02275, -08931, -02277,
/// -08932). (Since 1.131.) TRANSIENT_ATTACHMENT is no view's usage of its
/// own since 1.135: an image made with it is made with an attachment's
/// usage too (-usage-00966), whose feature decides.
fn viewable(features: u32, usage: u32) bool {
    const for_views = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_STORAGE | facet.IMAGE_USAGE_COLOR_ATTACHMENT |
        facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT;
    if (usage & for_views == 0 or features == 0) return false;
    const drawn = facet.FORMAT_FEATURE_COLOR_ATTACHMENT | facet.FORMAT_FEATURE_DEPTH_STENCIL_ATTACHMENT;
    if (usage & facet.IMAGE_USAGE_SAMPLED != 0 and features & facet.FORMAT_FEATURE_SAMPLED_IMAGE == 0) return false;
    if (usage & facet.IMAGE_USAGE_STORAGE != 0 and features & facet.FORMAT_FEATURE_STORAGE_IMAGE == 0) return false;
    if (usage & facet.IMAGE_USAGE_COLOR_ATTACHMENT != 0 and features & facet.FORMAT_FEATURE_COLOR_ATTACHMENT == 0) return false;
    if (usage & facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT != 0 and features & facet.FORMAT_FEATURE_DEPTH_STENCIL_ATTACHMENT == 0) return false;
    if (usage & facet.IMAGE_USAGE_INPUT_ATTACHMENT != 0 and features & drawn == 0) return false;
    return true;
}

/// Whether a view of `format` reads `image`'s texels: its own format,
/// always; and since 1.131, of an image made IMAGE_CREATE_MUTABLE_FORMAT,
/// a format Vulkan has compatible with it (`compatible`) that reads them
/// where they lie, in the way the image's kind keeps them - a texture's
/// in its layout, as `lyingFormat` reads them, on a device that keeps
/// that format as it lies; an image's rows written through as
/// `rowTexture` reads them, sampled as `sampledRowFormat` does, and drawn
/// into or read as an input attachment as `rowFormat` does. A depth image
/// takes its own format alone. `can` is the device's.
pub fn takesView(can: *const _instance.Capabilities, image: *const Image, format: facet.Format) bool {
    if (format == image.given_format) return true;
    if (!image.mutable or !compatible(image.given_format, format)) return false;
    return switch (image.kind) {
        .texture => keepsAsTheyLie(can, format),
        .rows => if (writtenRows(image))
            rowTexture(format) != null
        else if (sampledRows(image))
            sampledRowFormat(format) != null
        else
            rowFormat(format) != .none,
        .depth => false,
    };
}

/// A view's texels in `format`, which `takesView` took, rather than the
/// image's own: the same texels at the same places, their bytes read the
/// view's way. That is what Vulkan has a view of a compatible format be:
/// "the same mapping between texel coordinates and memory locations
/// irrespective of the format, with only the interpretation of the bit
/// pattern changing". Compatible formats take the same bytes a texel, or
/// a block, so the levels lie where the image's own lie. (Since 1.131.)
pub fn readAs(texels: texture.Texture, image: *const Image, format: facet.Format) texture.Texture {
    var made = texels;
    made.format = switch (image.kind) {
        .texture => lyingFormat(format).?,
        .rows => if (writtenRows(image)) rowTexture(format).? else sampledRowFormat(format).?,
        .depth => unreachable,
    };
    return made;
}

/// Whether an image is a depth attachment's that may also be sampled: its
/// rows are the texture, so nothing is copied and nothing kept twice.
/// Whether a device samples the stencil of `format`: every format's where
/// it samples a stencil at all (`sampled_stencil`), and the one in a word
/// beside a depth of 24 bits where it samples that one's
/// (`sampled_word_stencil`; since 1.240).
pub fn stencilSampled(can: _instance.Capabilities, format: facet.Format) bool {
    return can.sampled_stencil or format == .d24_unorm_s8_uint and can.sampled_word_stencil;
}

pub fn sampledDepth(image: *const Image) bool {
    return image.kind == .depth and image.usage & facet.IMAGE_USAGE_SAMPLED != 0;
}

/// Whether a depth attachment's rows are read by anything after the pass
/// that drew them - sampled, or read pixel by pixel as an input attachment
/// (since 1.62) - and so want memory behind them rather than the tiles.
pub fn keptDepth(image: *const Image) bool {
    return image.kind == .depth and image.usage & (facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_INPUT_ATTACHMENT) != 0;
}

/// An image as `info` asks for it, not yet bound, made in `image`; false
/// for one facet.library does not make. CreateImage makes it in the
/// object it allocated: an `Image` holds its texture, and returned by
/// value through `shapeFor` and the functions under it the copies took
/// 15.6 KiB of the caller's stack, where a command has 32 (since 1.259).
pub fn shapeOf(image: *Image, device: *Device, info: *const facet.ImageCreateInfo) bool {
    if (!shapeFor(image, device.physical, info)) return false;
    image.device = device;
    return true;
}

/// The same, for a physical device that no Device was made from yet: what
/// GetPhysicalDeviceImageFormatProperties asks of a shape, in an image of
/// its own. The image's `device` is not filled in, and on false the
/// image is undefined.
///
/// **An image made IMAGE_CREATE_MUTABLE_FORMAT** (since 1.131) is made
/// only where every view Vulkan lets a program make of it is one this
/// library makes: each format compatible with the image's own whose
/// features do what the image is for (`viewable`) has to read its texels
/// where they lie (`takesView`). Vulkan gives a program nothing to ask
/// which of those views would be refused, so the image is refused
/// instead, which GetPhysicalDeviceImageFormatProperties then says. An
/// R5G6B5 image to be sampled is one: B4G4R4A4 is sampled, of the same
/// two bytes, and is unpacked as it is copied in, so no texture reads it
/// where it lies.
///
/// **Each usage is held to its format's feature** in its tiling (since
/// 1.221, docs/facet-vulkan10.md item 94), as both Mesa drivers hold it
/// (`lvp_get_image_format_properties`, lvp_formats.c:394-435;
/// `get_image_format_properties`, v3dv_formats.c:512-551): SAMPLED wants
/// SAMPLED_IMAGE, STORAGE wants STORAGE_IMAGE, COLOR_ATTACHMENT its
/// feature, INPUT_ATTACHMENT that or DEPTH_STENCIL_ATTACHMENT
/// (`viewable`). So a storage image of a compressed format, or of a float
/// one on a device that unpacks floats, is refused where it was made
/// unpacked into 8888, and an input attachment of one on the cores where
/// it was kept in rows. DEPTH_STENCIL_ATTACHMENT wants its feature too
/// since 1.222, which refuses an attachment of a format of 24 bits of
/// depth where the device draws none (item 35), and since 1.225 of
/// D16_UNORM_S8_UINT as well: the V3D's says no such feature, keeping
/// neither plane past its pass (`Capabilities.stored_both`), and was drawn
/// in its tiles alone until it drew v3dv's D24_UNORM_S8_UINT (item 35,
/// step 4). The transfers are not held, Vulkan 1.0 having no feature for
/// them, where both drivers hold TRANSFER_SRC and TRANSFER_DST.
pub fn shapeFor(image: *Image, physical: *_instance.PhysicalDevice, info: *const facet.ImageCreateInfo) bool {
    const own = physical.ops.format_properties(physical, info.format);
    const own_features = if (info.tiling == .optimal) own.optimal_tiling_features else own.linear_tiling_features;
    const held = info.usage & (facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_STORAGE | facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT | facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT);
    if (held != 0 and !viewable(own_features, held)) return false;
    if (!laidOut(image, physical, info)) return false;
    if (image.mutable) for (std.enums.values(facet.Format)) |other| {
        if (other == info.format or !compatible(info.format, other)) continue;
        const described = physical.ops.format_properties(physical, other);
        const features = if (info.tiling == .optimal) described.optimal_tiling_features else described.linear_tiling_features;
        if (viewable(features, info.usage) and !takesView(&physical.can, image, other)) return false;
    };
    return true;
}

/// The image `info` asks for, laid out in `image`, or false for one this
/// library does not make, `image` then undefined: `shapeFor` before it
/// looks at the views of another format. Built where the caller keeps it
/// rather than returned, as `shapeFor` is (since 1.259).
fn laidOut(image: *Image, physical: *_instance.PhysicalDevice, info: *const facet.ImageCreateInfo) bool {
    const extent = info.extent;
    const volume = info.image_type == .@"3d";
    // A 1D image is a texture of one row (since 1.86). Vulkan asks that
    // its height and depth be 1, and the layout this library keeps halves
    // the longer side alone, so such a texture's levels come to
    // floor(log2(width)) + 1 of themselves (`texture.Sizes.of`) - which
    // is Vulkan's own rule for a 1D image. Nothing else about it is
    // special: it is sampled, copied and laid out as any texture of its
    // width is.
    const line = info.image_type == .@"1d";
    if (info.image_type != .@"2d" and !volume and !line) return false;
    // TRANSIENT_ATTACHMENT beside the attachments' usage alone
    // (VUID-VkImageCreateInfo-usage-00963; since 1.135): until then a
    // depth attachment was made transient beside the transfers, and a
    // colour image beside them, SAMPLED or STORAGE. That it comes with one
    // of them (-usage-00966) CreateImage asks itself, so that the format
    // query is no stricter for TRANSIENT alone than for TRANSIENT beside
    // a colour attachment, as Vulkan has it be for a usage within another
    // ("Additional Image Capabilities").
    const attachment_usage = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT;
    if (info.usage & facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT != 0 and
        info.usage & ~(attachment_usage | facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT) != 0) return false;
    if (info.samples != 1 and !multisampled(physical, info)) return false;
    if (line and (extent.height != 1 or extent.depth != 1)) return false;
    // A compressed format is no 1D image's, as neither Mesa driver makes
    // one (`lvp_get_image_format_properties`,
    // src/gallium/frontends/lavapipe/lvp_formats.c;
    // `get_image_format_properties`, src/broadcom/vulkan/v3dv_formats.c),
    // its blocks being four rows high. Until 1.97 one was made, and the
    // layout of a level a block across overflowed (`texture.Level`).
    if (line and _decode.blockBytes(info.format) != 0) return false;
    const layers = if (volume) extent.depth else info.array_layers;
    if (layers == 0 or (!volume and extent.depth != 1)) return false;
    // A 3D image's depth is its layers, and may be any number since 1.46;
    // its levels are each slice's own (`texture.Texture.slicesAt`).
    if (volume and (info.array_layers != 1 or layers > _instance.max_image_dimension_3d)) return false;
    if (layers > _instance.max_image_array_layers) return false;
    const cube = info.flags & facet.IMAGE_CREATE_CUBE_COMPATIBLE != 0;
    if (cube and (volume or line or layers < 6 or extent.width != extent.height)) return false;
    // A texel kept smaller than the colour it reads as, on a device that
    // keeps one (`Capabilities.small_texels`, since 1.48): an
    // 8888 texel in the 32 bits of its word rather than spread over 64,
    // and a texel of one byte of red. Both are for an image a function
    // reads or writes; nothing else is kept in a texture's layout.
    const in_texels = info.usage & (facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_STORAGE) != 0;
    // An image of a format the tiles keep in its own bytes, on a device
    // whose tiles do (`targetTexels`, `Capabilities.texel_targets`, since
    // 1.226): rows of those bytes where it is drawn into or read as an
    // input attachment, whatever a texture of the format would do, and
    // where it is only copied, which the format's TRANSFER_SRC and
    // TRANSFER_DST say it is. One sampled and not drawn is the texture
    // it always was.
    // The twenty-one of whole numbers where the device draws them
    // (`Capabilities.whole_targets`, since 1.228).
    const drawn_texels = (if (wholeTarget(info.format)) physical.can.whole_targets else physical.can.texel_targets) and targetTexels(info.format) != .none and
        (info.usage & (facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT) != 0 or !in_texels);
    const packed_texels = info.flags & facet.IMAGE_CREATE_PACKED_TEXELS != 0;
    const packs = switch (info.format) {
        .r8g8b8a8_unorm, .b8g8r8a8_unorm => true,
        else => false,
    };
    if (packed_texels and !(physical.can.small_texels and in_texels and packs)) return false;
    // A view of another format may be made of it (since 1.131), so its
    // texels are kept as they lie and each such format reads the same
    // bytes its own way.
    const mutable = info.flags & facet.IMAGE_CREATE_MUTABLE_FORMAT != 0;
    if (info.format == .r8_unorm and !(physical.can.small_texels and in_texels) and !drawn_texels) return false;
    // A texture whose channels are its own, kept as they lie
    // (`Capabilities.wide_channels`, since 1.69): two bytes of
    // red and green, or 16 bits a channel. Such an image is for a
    // function to read or to write, as a small texel is, and a device
    // that keeps 8 bits a channel refuses it.
    if (wideChannels(info.format) and !(physical.can.wide_channels and in_texels) and !drawn_texels) return false;
    // And a texture of whole numbers, which a function reads with
    // `texture.Texture.wholesAt` and writes with `setWholes`
    // (`Capabilities.whole_textures`, since 1.70): no colour
    // carries one, so an image of such a format is for a function and
    // nothing else.
    // One drawn into is rows of its numbers (since 1.227).
    if (wholeNumbers(info.format) and !(physical.can.whole_textures and in_texels) and !drawn_texels) return false;
    // Layers want `optimal` tiling, as a format unpacked on the way in
    // does: a linear image is one layer, which is all Vulkan promises of
    // one. Until 1.91 an image of layers was also one a function reads or
    // writes - sampled, or written through and never sampled since 1.55 -
    // and an attachment had the one. Since 1.91 an attachment may have
    // them too, a colour attachment's rows or a depth attachment's a
    // layer after the layer before, for a framebuffer of layers
    // (CreateFramebuffer); so may an image a transfer alone touches. A 3D
    // image's slices are not such layers and stay a function's: a pass
    // draws into a slice through a 2D view of it, which is Vulkan 1.1's
    // (VK_KHR_maintenance1's IMAGE_CREATE_2D_ARRAY_COMPATIBLE), not 1.0's.
    if ((layers > 1 or _decode.unpacks(info.format)) and info.tiling != .optimal) return false;
    if (layers > 1 and volume and !in_texels) return false;
    // A compressed image is kept in its blocks, and a float one in its
    // floats, where this device samples them
    // (`Capabilities.kept_compressed`, `kept_floats`); where it
    // does not they are unpacked into 8 bits a channel. A storage image is
    // written texel by texel, which neither kind takes.
    const writes_texels = info.usage & facet.IMAGE_USAGE_STORAGE != 0;
    // An ETC2 or EAC block is never kept: no sampler of this library reads
    // one, so such an image is unpacked whatever the device says.
    const keeps_blocks = physical.can.kept_compressed and _decode.blockBytes(info.format) != 0 and !_decode.etc(info.format) and !writes_texels;
    // A float image keeps its floats even where a function writes it
    // through, since 1.57: `texture.Texture.setParts` writes one texel of
    // floats, where nothing writes one texel of a compressed block.
    const keeps_floats = physical.can.kept_floats and _decode.texelBytes(info.format) != 0;
    const kept_format: facet.Format = if (_decode.unpacks(info.format) and !(keeps_blocks or keeps_floats) and !drawn_texels) .r8g8b8a8_unorm else info.format;
    // What is unpacked on the way in is unpacked to be sampled: a format
    // kept as it lies - a compressed image's blocks, a float one's floats
    // - is not (since 1.57, where a float image written through keeps its
    // floats and so needs no sampling).
    if (kept_format != info.format and info.usage & facet.IMAGE_USAGE_SAMPLED == 0) return false;
    // Nor where a view of another format may be made of it: what is
    // unpacked is no longer the bytes such a view would read, and a device
    // whose images lie in a layout of its own reads none of this library's
    // views of another format yet (`Ops.texture_memory`), the V3D's half
    // of docs/facet-vulkan10.md item 42 being to come.
    if (mutable and (kept_format != info.format or physical.ops.texture_memory != null)) return false;
    if (extent.width == 0 or extent.height == 0 or extent.width > max_image_dimension or extent.height > max_image_dimension) return false;
    if (info.mip_levels == 0) return false;
    // A block's bytes stand in for a texel's where the blocks are kept:
    // what rows would take is never asked of such an image, which is
    // sampled and nothing else.
    const pixel = if (keeps_blocks) _decode.blockBytes(info.format) else bytesOf(kept_format);
    if (pixel == 0) return false;
    image.* = .{
        .device = undefined,
        .format = kept_format,
        .given_format = info.format,
        .layers = layers,
        .volume = volume,
        .line = line,
        .cube = cube,
        .packed_texels = packed_texels,
        .mutable = mutable,
        .width = extent.width,
        .height = extent.height,
        .levels = info.mip_levels,
        .usage = info.usage,
        .kind = .rows,
        .bytes = 0,
        .sample_bytes = 0,
    };
    const depth_usage = facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT | facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT |
        facet.IMAGE_USAGE_TRANSFER_SRC | facet.IMAGE_USAGE_TRANSFER_DST;
    if (hasDepth(info.format) or hasStencil(info.format)) {
        // Sampled as well, since 1.39: its rows are the texture, and it
        // wants memory behind it, which `requirements` holds to. Any of
        // the three formats since 1.58, each plane read through a view of
        // that aspect (`depthPlane`): the depth as 16 bits, or as the 24
        // at the top of a word since 1.222, and the stencil as one byte
        // of every four where the format holds both.
        // Read as an input attachment as well, since 1.62: a later
        // subpass reads the plane pixel by pixel where it lies, which
        // wants the same memory behind it that a sampled one does.
        const sampled = info.usage & facet.IMAGE_USAGE_SAMPLED != 0;
        const read_back = info.usage & facet.IMAGE_USAGE_INPUT_ATTACHMENT != 0;
        if (sampled or read_back) {
            if (!physical.can.sampled_depth) return false;
            if (info.usage & facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT != 0) return false;
        }
        // A stencil sampled where the device samples one (since 1.142):
        // the V3D samples a depth of its own alone, and reads an input
        // attachment through the same texture unit (since 1.216).
        // D24_UNORM_S8_UINT's stencil where it samples that one's alone
        // (since 1.240).
        if ((sampled or read_back and physical.ops.texture_memory != null) and hasStencil(info.format) and !stencilSampled(physical.can, info.format)) return false;
        var allowed = depth_usage;
        if (sampled) allowed |= facet.IMAGE_USAGE_SAMPLED;
        if (read_back) allowed |= facet.IMAGE_USAGE_INPUT_ATTACHMENT;
        // Not an attachment at all, since 1.222: a depth only sampled and
        // copied into, which Vulkan's SAMPLED_IMAGE on D16_UNORM lets a
        // program make, and the one image of a format of 24 bits of depth
        // there is while nothing draws one (item 35).
        if (info.usage & ~allowed != 0) return false;
        // Levels since 1.63, and never a volume: a pass draws into the
        // rows of the level its framebuffer's view names, and a slice of
        // a 3D image is nothing it draws into.
        if (info.tiling != .optimal or volume) return false;
        if (info.mip_levels > mostLevels(extent.width, extent.height)) return false;
        image.kind = .depth;
        // Rows, like a colour attachment's: what a render pass that stores
        // its depth writes, and what a transfer reads (`readTexel`). A
        // transient one is never written and takes the same shape.
        image.pitch = std.mem.alignForward(u32, extent.width * pixel, row_alignment);
        // Layers since 1.58, levels since 1.63: a level's rows one after
        // another, each on a cache line, then the level after it, and
        // the whole pyramid again for each layer. A framebuffer's view
        // names the level and the layer a pass draws into, and a sample
        // reads any of them.
        image.layer_bytes = 0;
        for (0..info.mip_levels) |lod| image.layer_bytes += levelBytes(image, @intCast(lod));
        image.bytes = image.layer_bytes * layers;
        // A sampled one on a device of a layout of its own lies as that
        // device's textures do, each layer a texture of its own, so the
        // pass stores it where the TMU reads it, as v3dv keeps every image
        // (since 1.142, `deviceLaid`). And one read as an input
        // attachment, which that device reads through its TMU as well
        // (since 1.216).
        if (sampled or read_back) if (physical.ops.texture_memory) |own| {
            const memory = own(info.format, extent.width, extent.height, 1, info.mip_levels, 1);
            image.layer_bytes = std.mem.alignForward(u64, memory.bytes, memory.alignment);
            image.bytes = image.layer_bytes * layers;
            image.alignment = memory.alignment;
        };
        // Of four samples there, laid out as its device keeps them (since
        // 1.146), and sampled so (since 1.209): the pass stores every
        // sample into its quad, where the TMU fetches it.
        if (info.samples > 1) if (physical.ops.texture_memory) |own| return inQuads(image, own(info.format, extent.width, extent.height, 1, 1, info.samples), info.samples);
        return withPlanes(image, info.samples);
    }
    if (info.usage & facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT != 0) return false;
    // Drawn into, or read as an input attachment, and written through as a
    // storage image at once (since 1.56): the image stays in rows, as an
    // attachment is, and a function writes those rows. Not sampled as
    // well, which `sampled_rows` is, and of a format whose rows a texture
    // reads.
    const rows_written = info.usage & facet.IMAGE_USAGE_STORAGE != 0 and
        info.usage & facet.IMAGE_USAGE_SAMPLED == 0 and
        info.usage & (facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT) != 0 and
        info.usage & facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT == 0 and
        rowTexture(info.format) != null and info.mip_levels == 1 and layers == 1;
    // Sampled where its rows lie. At four samples a pixel (since 1.110):
    // kept in rows, as such an image is drawn, copied and resolved, those
    // rows being the texture a fragment function fetches each sample of
    // (`texture.Texture.sampleOf`). Vulkan fetches a multisampled image a
    // texel at a time and never filters it, so nothing re-tiles them, and
    // lavapipe's sampler view of one is the same resource of several
    // samples (`lvp_image_create`, src/gallium/frontends/lavapipe/
    // lvp_image.c:87-89, :104).
    //
    // And at one, drawn into or read as an input attachment as well
    // (since 1.119, docs/facet-vulkan10.md item 48): kept in rows, as an
    // attachment is drawn and copied, and those rows the texture a sample
    // filters, at every level they have. llvmpipe lays a texture out the
    // one way whatever it is bound as (`llvmpipe_texture_layout`,
    // src/gallium/drivers/llvmpipe/lp_texture.c:154-223): the rasteriser
    // writes the level a surface names (`init_scene_texture`,
    // lp_scene.c:159-185) and the sampler reads the same bytes. Until
    // 1.119 such an image was refused, and the one of four samples with
    // it, Vulkan having a query's sample counts hold the 1 wherever they
    // hold the 4.
    //
    // Either is of a format whose rows a texture reads
    // (`sampledRowFormat`), which the three a pass draws into are, in
    // optimal tiling. On a device whose images lie in a layout of their
    // own (`Ops.texture_memory`, the V3D) it lies in that layout instead
    // (since 1.210, item 48's V3D half): at one sample each layer a
    // texture of the device's, every level of it, which the pass stores
    // into and the TMU reads where the pass stored it, as v3dv keeps
    // every optimal image (v3dv_image.c:481-483) and stores a colour
    // into its slice's own tiling (`cmd_buffer_render_pass_emit_store`,
    // v3dvx_cmd_buffer.c:364-406); at four, in quads (`inQuads`), which
    // a copy or a clear reaches every sample of, the pass stores all of
    // (since 1.147) and the TMU fetches a sample of (since 1.209). Not
    // written through as a storage image as
    // well, which `rows_written` is for one level and one layer alone; not
    // transient, as it has memory behind it; and not a 3D image, whose
    // slices no pass of Vulkan 1.0 draws into.
    const attachment = info.usage & (facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT) != 0;
    const sampled_rows = info.usage & facet.IMAGE_USAGE_SAMPLED != 0 and (info.samples != 1 or attachment);
    // What the tiles drew of the fourteen or the twenty-one, read back by
    // a device that reads none of it where it lies
    // (`Capabilities.target_reads`): the V3D's TMU, whose texture state
    // knew none of these formats in its tiles' output (since 1.228). But
    // whole numbers, where the device keeps a texture of them
    // (`whole_textures`): the TMU reads each where the tiles stored it,
    // its texture in the slice's own tiling as the store is
    // (v3dvx_cmd_buffer.c:364-406), and a subpass that draws into one
    // reads it out of the tile buffer a word a channel (f32_color_rb,
    // v3dv_pipeline.c:1253-1256; since 1.243). A2B10G10R10_UINT is
    // refused as before: a texture keeps its word since 1.254
    // (`wholeNumbers`), but the V3D's tiles keep it at 16 bits a channel
    // and pack it as they store it, and its TMU has not read back what
    // that store wrote (docs/facet-vulkan10.md item 36).
    const whole_read = wholeNumbers(info.format) and info.format != .a2b10g10r10_uint_pack32 and physical.can.whole_textures;
    if (drawn_texels and !physical.can.target_reads and !whole_read and (sampled_rows or info.usage & facet.IMAGE_USAGE_INPUT_ATTACHMENT != 0)) return false;
    if (sampled_rows) {
        if (sampledRowFormat(info.format) == null) return false;
        const not_sampled = facet.IMAGE_USAGE_STORAGE | facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT;
        if (info.tiling != .optimal or volume or info.usage & not_sampled != 0) return false;
    }
    // Read as an input attachment: its pixels are read out of its rows,
    // so not in a texture's layout - sampled as well, it is
    // `sampled_rows` - and not a transient attachment, which has no
    // memory at all.
    if (info.usage & facet.IMAGE_USAGE_INPUT_ATTACHMENT != 0) {
        if (info.usage & facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT != 0) return false;
        if (info.usage & facet.IMAGE_USAGE_STORAGE != 0 and !rows_written) return false;
        // On a device whose images lie in a layout of its own (the V3D)
        // it is read through the texture unit, where the pass stored it,
        // as v3dv reads one (try_lower_input_load's txf, nir_lower_input_
        // attachments.c:57-156; v3dv_pipeline.c:601-606): laid out as a
        // texture, below, and so of a format the TMU reads, in optimal
        // tiling, which v3dv asks for by the format's SAMPLED_IMAGE
        // (v3dv_formats.c:163-172, :512-516; since 1.216, docs/facet-
        // vulkan10.md item 56).
        if (physical.ops.texture_memory != null) {
            if (sampledRowFormat(info.format) == null or info.tiling != .optimal or volume) return false;
        }
    }
    // Sampled, written through as a storage image, or both: all one kind,
    // kept in the layout a sample reads. And one kept in its blocks,
    // whatever it is for (since 1.126): a copy moves the blocks and a blit
    // decodes them where a texture keeps them, and rows of them had no
    // texture laid over them, so a copy into one made for the transfers
    // alone wrote through a texture that was never there.
    if ((info.usage & (facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_STORAGE) != 0 or keeps_blocks) and !rows_written and !sampled_rows) {
        if (info.tiling != .optimal or info.usage & facet.IMAGE_USAGE_COLOR_ATTACHMENT != 0) return false;
        // As they lie, where a view of another format may be made of it,
        // on a device that keeps its format so (since 1.131).
        if (mutable and !keepsAsTheyLie(&physical.can, kept_format)) return false;
        const kept = keptBy(image) orelse return false;
        image.kind = .texture;
        var one_layer: u64 = texture.Texture.bytes(kept, extent.width, extent.height, info.mip_levels) catch return false;
        one_layer = std.mem.alignForward(u64, one_layer, row_alignment);
        var all = one_layer * layers;
        if (physical.ops.texture_memory) |own| {
            const memory = own(kept_format, extent.width, extent.height, if (volume) layers else 1, info.mip_levels, 1);
            one_layer = std.mem.alignForward(u64, memory.bytes, memory.alignment);
            all = one_layer * layers;
            image.alignment = memory.alignment;
            // A 3D image's slices are the device's to place, each level
            // holding its own (since 1.141): its memory is all of them,
            // and the step from a slice to the next level 0's.
            if (volume) {
                all = one_layer;
                one_layer = memory.layer_bytes;
            }
        }
        image.layer_bytes = one_layer;
        image.bytes = all;
        // Its levels' layout, over no memory yet: BindImageMemory moves it.
        texelsIn(&image.texels, image, @ptrFromInt(_memory.alignment)) catch return false;
        return withPlanes(image, info.samples);
    }
    if (info.usage & facet.IMAGE_USAGE_COLOR_ATTACHMENT != 0 and !drawable(info.format) and !drawn_texels) return false;
    // Rows of a colour format, a layer's rows after the layer before
    // (since 1.91): `rowsAt` finds a layer's first row, and a
    // framebuffer's view the layer a pass begins at. Of a format the
    // tiles keep in its own bytes as well, which no texture may read
    // (since 1.226).
    if (textureFormat(info.format) == null and !drawn_texels) return false;
    // And levels since 1.119, as a depth attachment's: each in rows of its
    // own after the level before (`levelAt`), a pass drawing into the one
    // its framebuffer's view names. Vulkan has an optimal image's
    // `maxMipLevels` be "the number of levels in the complete mipmap
    // chain" whatever its usage, and until 1.119 the format query answered
    // 1 for every image kept in rows. A linear image may keep the one, as
    // Vulkan lets it, and so does a 3D image. On a device whose images lie
    // in a layout of its own (`Ops.texture_memory`) such an image lies in
    // that layout, as a sampled one does there (since 1.210; until then it
    // kept the one level). One of compressed blocks is never in rows since
    // 1.126.
    if (info.mip_levels != 1) {
        if (info.tiling != .optimal or volume) return false;
        if (info.mip_levels > mostLevels(extent.width, extent.height)) return false;
    }
    // Of four samples on a device of a layout of its own: in its own, as
    // a depth image is (since 1.146).
    if (info.samples > 1) if (physical.ops.texture_memory) |own| return inQuads(image, own(info.format, extent.width, extent.height, 1, 1, info.samples), info.samples);
    image.pitch = std.mem.alignForward(u32, extent.width * pixel, row_alignment);
    image.layer_bytes = 0;
    for (0..info.mip_levels) |lod| image.layer_bytes += levelBytes(image, @intCast(lod));
    image.bytes = image.layer_bytes * layers;
    // Sampled, or of more than one level, on a device of a layout of its
    // own: as that device keeps a texture, each layer one of its own, so
    // that the pass stores the level its view names in the level's own
    // tiling and the TMU reads it where it lies (since 1.210,
    // `deviceLaid`), as a sampled depth attachment is (since 1.142). And
    // read as an input attachment, which the TMU reads there too (since
    // 1.216).
    const read_input = info.usage & facet.IMAGE_USAGE_INPUT_ATTACHMENT != 0;
    if (sampled_rows or read_input or info.mip_levels > 1) if (physical.ops.texture_memory) |own| {
        const memory = own(info.format, extent.width, extent.height, 1, info.mip_levels, 1);
        image.layer_bytes = std.mem.alignForward(u64, memory.bytes, memory.alignment);
        image.bytes = image.layer_bytes * layers;
        image.alignment = memory.alignment;
    };
    // Written through as a storage image as well: the rows are the
    // texture a function writes, over no memory yet (since 1.56).
    if (rows_written) texelsIn(&image.texels, image, @ptrFromInt(_memory.alignment)) catch return false;
    return withPlanes(image, info.samples);
}

/// Whether an image of more than one sample a pixel is one this library
/// makes, since 1.98: four samples, on a device that draws them
/// (`Capabilities.multisampling`) and keeps its images in this library's
/// layout, the V3D's tiling being its own (`Ops.texture_memory`).
///
/// Vulkan has a multisampled image be 2D, optimal and of one level, and
/// not cube compatible (VUID-VkImageCreateInfo-samples-02257), and asks a
/// sample count beyond one only of a format that is a colour or a depth
/// attachment, whatever the image's own usage ("Supported Sample Counts").
/// That format test is v3dv's on this same GPU and lavapipe's on the
/// cores (`get_image_format_properties`,
/// src/broadcom/vulkan/v3dv_formats.c; src/gallium/frontends/lavapipe/
/// lvp_formats.c), and it reads the device's own format table, so this
/// and GetPhysicalDeviceFormatProperties cannot disagree.
///
/// The image may be drawn into, read as an input attachment, copied, and
/// since 1.110 sampled - a fragment function fetching each sample where
/// it lies (`texture.Texture.sampleOf`, `sampledRows`, `sampledDepth`) -
/// and may have layers. A storage one waits for
/// `shader_storage_image_multisample`, which is false, Vulkan's
/// `storageImageSampleCounts` being 1 without it.
fn multisampled(physical: *const _instance.PhysicalDevice, info: *const facet.ImageCreateInfo) bool {
    if (info.samples != 4 or !physical.can.multisampling) return false;
    // A device of a layout of its own keeps the four samples together
    // (`Image.quads`, since 1.146), and since 1.209 fetches one through
    // its quad as v3dv's compiler does (v3d_nir_lower_txf_ms.c:46-51;
    // docs/facet-vulkan10.md item 61, step V7). One read as an input
    // attachment too since 1.216, as v3dv makes one: the format query of
    // a colour attachment has to hold framebufferColorSampleCounts, and
    // Vulkan 1.0 has no feature to refuse an input attachment of four
    // under. Its compiler reads one through SubpassDataMS since 1.238
    // (item 56).
    if (info.image_type != .@"2d" or info.tiling != .optimal or info.mip_levels != 1) return false;
    if (info.flags & facet.IMAGE_CREATE_CUBE_COMPATIBLE != 0) return false;
    const taken = facet.IMAGE_USAGE_COLOR_ATTACHMENT | facet.IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT |
        facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT | facet.IMAGE_USAGE_INPUT_ATTACHMENT |
        facet.IMAGE_USAGE_TRANSFER_SRC | facet.IMAGE_USAGE_TRANSFER_DST | facet.IMAGE_USAGE_SAMPLED;
    if (info.usage & ~taken != 0) return false;
    const features = physical.ops.format_properties(physical, info.format).optimal_tiling_features;
    return features & (facet.FORMAT_FEATURE_COLOR_ATTACHMENT | facet.FORMAT_FEATURE_DEPTH_STENCIL_ATTACHMENT) != 0;
}

/// Sample `sample`'s plane of `image` as an image of one sample a pixel:
/// the same rows, `sample * sample_bytes` further into its memory. A copy
/// or a clear goes through each plane this way, so that what reads and
/// writes texels need not know of samples (since 1.99).
pub fn sampleOf(image: *const Image, sample: u32) Image {
    var plane = image.*;
    plane.samples = 1;
    // All of the memory, the device finding the sample in each pixel's
    // quad (since 1.146).
    if (image.quads) {
        plane.sample = sample;
        return plane;
    }
    if (image.data) |data| plane.data = data + @as(usize, sample) * @as(usize, @intCast(image.sample_bytes));
    plane.bytes = image.sample_bytes;
    return plane;
}

/// The planes a clear steps through: each sample's, or the one memory of
/// an image whose samples lie together.
pub fn planesOf(image: *const Image) u32 {
    return if (image.quads) 1 else image.samples;
}

/// `image`, of `samples` samples a pixel kept together in `memory`, as a
/// device of a layout of its own lays them out (`Image.quads`): each
/// layer the device's image of four, on the device's alignment.
fn inQuads(image: *Image, memory: _driver.TextureMemory, samples: u32) bool {
    image.quads = true;
    image.samples = samples;
    image.sample_bytes = 0;
    image.pitch = 0;
    image.layer_bytes = std.mem.alignForward(u64, memory.bytes, memory.alignment);
    image.bytes = image.layer_bytes * image.layers;
    image.alignment = memory.alignment;
    return true;
}

/// `image`, whose `bytes` are what it takes at one sample a pixel, with
/// `samples` planes of them, one after another (`Image.samples`).
fn withPlanes(image: *Image, samples: u32) bool {
    image.samples = samples;
    image.sample_bytes = image.bytes;
    image.bytes *= samples;
    return true;
}

/// A texture image's levels and layers as a sample reads them, over `memory`,
/// made in `into`, where the image keeps it (since 1.259: until then
/// returned, and copied on the caller's stack). A depth image's rows are
/// the texture themselves: one level, of whatever size the image is
/// (`texture.Texture.linear`).
pub fn texelsIn(into: *texture.Texture, image: *const Image, memory: [*]u8) texture.Texture.Error!void {
    // Its own plane, all its layers: the depth where the format has one
    // and the stencil where it has not. The aspect a view asks for picks
    // the plane again (`depthPlane`, since 1.58).
    if (image.kind == .depth) {
        if (!planeIn(into, image, 0, 0, image.levels, 0, image.layers, memory)) unreachable;
        return;
    }
    // A colour attachment written through as a storage image: its rows
    // are the texture, as a sampled depth's are (since 1.56).
    if (writtenRows(image)) return into.linearByIn(rowTexture(image.format).?, image.width, image.height, image.pitch, 0, memory);
    // An image kept in rows sampled where they lie: every level of every
    // layer of sample 0's plane, each sample's plane after it - one of
    // four samples since 1.110, and one drawn into as well since 1.119.
    if (sampledRows(image)) return levelsIn(into, image, sampledRowFormat(image.format).?, 0, 0, 0, image.levels, 0, image.layers, memory);
    try into.initIn(keptBy(image).?, image.width, image.height, image.levels, memory);
    into.layer_count = image.layers;
    into.layer_bytes = @intCast(image.layer_bytes);
}

/// What an image needs of its memory: a transient depth attachment any
/// type, the lazily allocated one too; the rest a type with something
/// behind it - a depth one that is sampled among them, its rows being read.
/// Vulkan has the lazily allocated type offered to an image made
/// IMAGE_USAGE_TRANSIENT_ATTACHMENT, and to no other (since 1.134: every
/// depth attachment that is not read was offered it before).
pub fn requirements(image: *const Image) facet.MemoryRequirements {
    const properties = &image.device.physical.memory;
    const anywhere = image.kind == .depth and !keptDepth(image) and image.usage & facet.IMAGE_USAGE_TRANSIENT_ATTACHMENT != 0;
    return .{
        .size = image.bytes,
        .alignment = image.alignment,
        .memory_type_bits = if (anywhere) _memory.allTypes(properties) else _memory.backedTypes(properties),
    };
}

/// One plane of a depth attachment's rows as a texture, over `memory`:
/// `aspect` says which, and `first_layer` and `layers` which of them. The
/// depth is 16 bits at the pixel's first byte and the stencil one byte
/// where the pixel keeps it (`depthOffset`, `stencilOffset`), each read
/// `bytesOf` bytes apart - so a format that holds both is two planes
/// inside the same rows. An `aspect` naming neither plane, which is what
/// a view asking for the colour takes - the default, and what every view
/// of such an image took before 1.58 - is the format's own plane: its
/// depth where it has one, and its stencil where it has not. Both planes
/// at once, of a format holding both, is its depth since 1.94: such a view
/// is a framebuffer's, which draws into both whatever the view names, and
/// no descriptor may hold one, so this is only what a sample of it would
/// read regardless - lavapipe's answer, which takes the stencil for the
/// stencil alone (`lvp_create_samplerview`). Null for an aspect the format
/// has not got. (Since 1.58.)
fn planeOver(image: *const Image, aspect: u32, first_level: u32, levels: u32, first_layer: u32, layers: u32, memory: [*]u8) ?texture.Texture {
    var made: texture.Texture = undefined;
    return if (planeIn(&made, image, aspect, first_level, levels, first_layer, layers, memory)) made else null;
}

/// The same made in `into` (since 1.259); false, and `into` untouched,
/// for an aspect the format has not got.
fn planeIn(into: *texture.Texture, image: *const Image, aspect: u32, first_level: u32, levels: u32, first_layer: u32, layers: u32, memory: [*]u8) bool {
    const plane = planeAt(image, aspect) orelse return false;
    // The depth is read as 16 bits of depth or 24 (since 1.222) and the
    // stencil as one byte, which `texture.Format.r8` reads as (red, 0, 0,
    // 1).
    const kept: texture.Format = if (!plane.depth) .r8 else if (depthBits(image.format) == 24) .d24 else .d16;
    levelsIn(into, image, kept, plane.at, plane.stride, first_level, levels, first_layer, layers, memory);
    return true;
}

/// The levels from `first_level` on, `levels` of them, of the layers from
/// `first_layer` on, `layers` of them, of an image kept in rows, as a
/// texture over `memory` that reads each texel as `kept`: `at` bytes into
/// a pixel, and `stride` bytes from one pixel to the next, 0 for the
/// format's own size. Each level is the rows a pass drew into, where it
/// lies inside the layer, and each sample's plane is a sample's worth
/// after the one before. A depth attachment's plane is read this way
/// (since 1.58, levels since 1.63, samples since 1.110), and since 1.119
/// so is a colour image kept in rows and sampled.
fn levelsOver(image: *const Image, kept: texture.Format, at: u32, stride: u32, first_level: u32, levels: u32, first_layer: u32, layers: u32, memory: [*]u8) texture.Texture {
    var made: texture.Texture = undefined;
    levelsIn(&made, image, kept, at, stride, first_level, levels, first_layer, layers, memory);
    return made;
}

/// The same made in `made`, where the caller keeps it (since 1.259).
fn levelsIn(made: *texture.Texture, image: *const Image, kept: texture.Format, at: u32, stride: u32, first_level: u32, levels: u32, first_layer: u32, layers: u32, memory: [*]u8) void {
    const first = levelSize(image, first_level);
    const begins = rowsAt(image, first_level, first_layer);
    made.linearByIn(kept, first[0], first[1], begins.pitch, stride, memory + at + begins.at);
    for (first_level + 1..first_level + levels) |lod| {
        const size = levelSize(image, @intCast(lod));
        const rows = rowsAt(image, @intCast(lod), first_layer);
        made.linearLevel(size[0], size[1], @intCast(rows.at - begins.at), rows.pitch);
    }
    made.layer_count = layers;
    made.layer_bytes = @intCast(image.layer_bytes);
    made.samples = image.samples;
    made.sample_bytes = @intCast(image.sample_bytes);
}

/// Where one plane of a depth attachment's pixels lies: `at` the bytes
/// into a pixel it begins at, `stride` the bytes from one pixel to the
/// next, and `depth` whether it is the depth or the stencil. (Since 1.62,
/// from `planeOver`, which picked the plane by itself before.)
const Plane = struct { at: u32, stride: u32, depth: bool };

/// Whether `aspect` names a plane `image`'s depth format has got, as a view's
/// has to (VUID-VkImageViewCreateInfo-subresourceRange-09594): an aspect
/// naming neither plane is the format's own (`planeAt`). (Since 1.135.)
pub fn hasPlane(image: *const Image, aspect: u32) bool {
    return planeAt(image, aspect) != null;
}

/// The plane `aspect` names, by the rule `planeOver` describes: null for
/// an aspect the format has not got.
/// (Since 1.62.)
fn planeAt(image: *const Image, aspect: u32) ?Plane {
    const both = facet.IMAGE_ASPECT_DEPTH | facet.IMAGE_ASPECT_STENCIL;
    const asked = aspect & both;
    const stride = bytesOf(image.format);
    if (stride == 0) return null;
    // Both at once, of a format that holds both, is the depth (since
    // 1.94). Of a format holding one plane alone it names the other as
    // well, which that format has not got.
    const holds_both = hasDepth(image.format) and hasStencil(image.format);
    const planes = if (asked == both and holds_both)
        facet.IMAGE_ASPECT_DEPTH
    else if (asked != 0)
        asked
    else if (hasDepth(image.format))
        facet.IMAGE_ASPECT_DEPTH
    else
        facet.IMAGE_ASPECT_STENCIL;
    const wants_depth = planes == facet.IMAGE_ASPECT_DEPTH;
    const wants_stencil = planes == facet.IMAGE_ASPECT_STENCIL;
    if (wants_depth and !hasDepth(image.format)) return null;
    if (wants_stencil and !hasStencil(image.format)) return null;
    if (!wants_depth and !wants_stencil) return null;
    const at = if (wants_depth) depthOffset(image.format) else stencilOffset(image.format);
    if (at >= stride) return null;
    return .{ .at = at, .stride = stride, .depth = wants_depth };
}

/// How many levels a depth attachment of that size may have: the longer
/// side halved until it is one, and no more than a texture's layout holds.
/// (Since 1.63.)
fn mostLevels(width: u32, height: u32) u32 {
    const longer = @max(width, height);
    return @min(32 - @clz(longer), texture.most_levels);
}

/// Whether `info` is a 3D image refused for its levels alone: more than
/// its width and height halve to, and no more than its depth does. Vulkan
/// counts the depth in an image's chain of levels
/// (VUID-VkImageCreateInfo-mipLevels-00958), and the layout this library
/// keeps halves the width and the height alone (`texture.Texture.bytes`),
/// so it makes a 3D image of as many levels as those give and no more
/// (docs/facet-vulkan10.md item 93). CreateImage asks it of an image it
/// has refused, in `scratch`, which it leaves undefined: the object it
/// had allocated for the image (since 1.259). (Since 1.135.)
pub fn levelsPastSides(scratch: *Image, physical: *_instance.PhysicalDevice, info: *const facet.ImageCreateInfo) bool {
    if (info.image_type != .@"3d") return false;
    const extent = info.extent;
    const sides = mostLevels(extent.width, extent.height);
    const chain = 32 - @clz(@max(@max(extent.width, extent.height), extent.depth));
    if (info.mip_levels <= sides or info.mip_levels > chain) return false;
    var fewer = info.*;
    fewer.mip_levels = sides;
    return shapeFor(scratch, physical, &fewer);
}

/// The bytes from one row of a level of an image kept in rows to the
/// next: the level's own width in pixels, on a cache line, and level 0's
/// the image's own `pitch`, which is a swapchain image's display's. (Since
/// 1.63 for a depth attachment, as `depthPitch`; since 1.119 for every
/// image kept in rows.)
pub fn levelPitch(image: *const Image, level: u32) u32 {
    if (level == 0) return image.pitch;
    return std.mem.alignForward(u32, @max(image.width >> @intCast(level), 1) * bytesOf(image.format), row_alignment);
}

/// What one level of one layer of an image kept in rows takes: its rows,
/// the last of them on a cache line so that the level after it begins on
/// one. (Since 1.63, as `depthLevelBytes`.)
fn levelBytes(image: *const Image, level: u32) u64 {
    const height = @max(image.height >> @intCast(level), 1);
    return std.mem.alignForward(u64, @as(u64, levelPitch(image, level)) * height, row_alignment);
}

/// Where a level of an image kept in rows begins inside a layer, in bytes:
/// the levels before it, each its own rows. (Since 1.63, as
/// `depthLevelAt`.)
pub fn levelAt(image: *const Image, level: u32) u64 {
    var at: u64 = 0;
    for (0..level) |lod| at += levelBytes(image, @intCast(lod));
    return at;
}

/// Where a level of a layer of an image kept in rows begins, in bytes from
/// the image's memory, and the bytes from one of its rows to the next. A
/// depth attachment may have levels since 1.63, and every other image
/// kept in rows since 1.119, each level in rows of its own inside the
/// layer (`levelAt`); level 0 is at the layer's start.
pub fn rowsAt(image: *const Image, level: u32, layer: u32) struct { at: usize, pitch: u32 } {
    const layer_at = layer * @as(usize, @intCast(image.layer_bytes));
    return .{ .at = layer_at + @as(usize, @intCast(levelAt(image, level))), .pitch = levelPitch(image, level) };
}

/// One plane of a depth attachment's rows as an input attachment reads
/// them, pixel by pixel: the layer the view names, the depth as `r16` -
/// 0 to 1, nearest first - and the stencil as `r8u`, the whole number
/// it is, each read `stride` bytes apart so that a format holding both is
/// two planes inside the same rows. Of four samples, each sample's rows a
/// plane after the one before (since 1.111). Null for an image with no
/// memory behind it, or for an aspect the format has not got. (Since
/// 1.62.)
pub fn depthRows(image: *const Image, aspect: u32, level: u32, first_layer: u32) ?shader.Attachment {
    const data = image.data orelse return null;
    const plane = planeAt(image, aspect) orelse return null;
    const rows = rowsAt(image, level, first_layer);
    const size = levelSize(image, level);
    const first = data + rows.at + plane.at;
    return .{
        .bytes = first,
        .pitch = rows.pitch,
        .width = size[0],
        .height = size[1],
        // A depth of 24 bits as the top of its word (since 1.223).
        .format = if (!plane.depth) .r8u else if (depthBits(image.format) == 24) .d24 else .r16,
        .stride = plane.stride,
        .samples = image.samples,
        .sample_bytes = @intCast(image.sample_bytes),
        .others = first + @as(usize, @intCast(image.sample_bytes)),
    };
}

/// The same over the image's own memory, for a view of it: the levels and
/// the layers it names (levels since 1.63). (Since 1.58.)
pub fn depthPlane(image: *const Image, aspect: u32, first_level: u32, levels: u32, first_layer: u32, layers: u32) ?texture.Texture {
    return planeOver(image, aspect, first_level, levels, first_layer, layers, image.data orelse return null);
}

/// A texture image's levels from `base` on, `count` of them, of the layers
/// from `first_layer` on, `layers` of them, over its memory as a sample reads
/// them.
pub fn levelsFrom(image: *const Image, base: u32, count: u32, first_layer: u32, layers: u32) texture.Texture {
    const whole = &image.texels;
    // The levels of the whole from `base` on, laid out as the whole laid
    // them out: a width that is not a power of two is laid out by the next
    // one up, which a texture of that level's own size would not be
    // (`texture.Texture.from`).
    var made = texture.Texture.from(whole, base, count, whole.memory + first_layer * @as(usize, @intCast(image.layer_bytes)) + whole.layout[base].start);
    made.layer_count = layers;
    made.layer_bytes = @intCast(image.layer_bytes);
    return made;
}

/// Of an image kept in rows sampled where they lie, the levels from
/// `first_level` on, `levels` of them, of the layers from `first_layer` on,
/// `layers` of them, as the texture a view of them reads: the image's own
/// rows, begun at that level of that layer (`sampledRows`; layers since
/// 1.110, levels since 1.119).
pub fn rowLevels(image: *const Image, first_level: u32, levels: u32, first_layer: u32, layers: u32) texture.Texture {
    return levelsOver(image, sampledRowFormat(image.format).?, 0, 0, first_level, levels, first_layer, layers, image.data.?);
}

/// The layers a copy's subresource and depth reach.
pub const LayerRange = struct { first: u32, count: u32 };

/// Of `image`, the layers a region names and has: by z and depth in a 3D
/// image, as it has them along z, else by the subresource. Null for none.
pub fn layersOf(image: *const Image, subresource: facet.ImageSubresourceLayers, z: i32, depth: u32) ?LayerRange {
    if (image.volume) {
        // A level of a 3D image is as deep as halving its depth that often
        // gives, and no less than one slice (`texture.Texture.slicesAt`).
        const slices = image.texels.slicesAt(subresource.mip_level);
        if (z < 0 or z >= slices or depth == 0) return null;
        const first: u32 = @intCast(z);
        return .{ .first = first, .count = @min(depth, slices - first) };
    }
    if (subresource.base_array_layer >= image.layers or subresource.layer_count == 0) return null;
    return .{ .first = subresource.base_array_layer, .count = @min(subresource.layer_count, image.layers - subresource.base_array_layer) };
}

/// Whether what is copied into an image has to be unpacked.
pub fn unpacks(image: *const Image) bool {
    return image.given_format != image.format;
}

/// Whether an image's texels lie compressed where they were copied in, in
/// blocks of 4 x 4 texels (`Capabilities.kept_compressed`): a
/// sample decodes the block it reads, and a copy moves whole blocks.
pub fn blocked(image: *const Image) bool {
    return _decode.blockBytes(image.format) != 0;
}

/// The bytes of one of a blocked image's blocks; 0 for another image.
pub fn blockBytes(image: *const Image) u32 {
    return _decode.blockBytes(image.format);
}

/// Whether an image's texels are the floats they were copied in as
/// (`Capabilities.kept_floats`): a sample rounds one to 8 bits a
/// channel as it reads it, and a copy moves its bytes as they lie.
pub fn floatTexels(image: *const Image) bool {
    return _decode.texelBytes(image.format) != 0;
}

/// Whether an image's texels are moved as they lie rather than through a
/// colour word of 8 bits a channel: a float one's, and a texture whose
/// channels are its own (`wideChannels`, since 1.69). Both keep what they
/// were copied in as, so a copy out reads it back unchanged.
/// Whether an image is rows of a colour attachment the tiles keep in its
/// own bytes (`targetTexels`): what a blit writes into texel by texel,
/// whatever else its format keeps. (Since 1.226.)
pub fn drawnRows(image: *const Image) bool {
    return image.kind == .rows and targetTexels(image.format) != .none;
}

pub fn keptTexels(image: *const Image) bool {
    return floatTexels(image) or wideChannels(image.format) or wholeNumbers(image.format);
}

/// Whether a copy puts a texture's texels where they go as the bytes it
/// was given, and reads them back the same: an image that keeps what it
/// was given (`keptTexels`), and since 1.131 one made
/// IMAGE_CREATE_MUTABLE_FORMAT, whose 8888 texels are their word's bytes
/// rather than spread (`lyingFormat`).
fn movedAsTheyLie(image: *const Image) bool {
    return image.mutable or keptTexels(image);
}

/// The block holding texel (x, y) of a level of a layer, into `into`;
/// nothing where the image is not blocked.
pub fn readBlock(image: *const Image, level: u32, layer: u32, x: u32, y: u32, into: []u8) void {
    image.texels.blockBytesAt(layer, level, x, y, into);
}

/// The same written, as a copy into a compressed image moves it.
pub fn writeBlock(image: *Image, level: u32, layer: u32, x: u32, y: u32, from: []const u8) void {
    image.texels.putBlock(layer, level, x, y, from);
}

/// The colour of texel (x, y), 0xAARRGGBB, decoded out of the block it
/// lies in: what a blit reads of a compressed image, there being no texel
/// of its own in memory.
pub fn blockColor(image: *const Image, level: u32, layer: u32, x: u32, y: u32) u32 {
    return image.texels.peekLayer(layer, level, x, y);
}

/// Blocks of a compressed format from a buffer's bytes into a level of an
/// image that keeps them, as they lie: the part of the rectangle outside
/// the image, or past the end of `from`, left out. Blocks start on a
/// multiple of 4, as Vulkan asks.
pub fn copyBlocks(image: *Image, from: []const u8, region: *const facet.BufferImageCopy) void {
    if (image.data == null) return;
    const level = region.image_subresource.mip_level;
    if (level >= image.levels or region.image_offset.x < 0 or region.image_offset.y < 0) return;
    const size = levelSize(image, level);
    const left: u32 = @intCast(region.image_offset.x);
    const top: u32 = @intCast(region.image_offset.y);
    if (left >= size[0] or top >= size[1]) return;
    if (left % 4 != 0 or top % 4 != 0) return;
    const width = @min(region.image_extent.width, size[0] - left);
    const height = @min(region.image_extent.height, size[1] - top);
    const range = layersOf(image, region.image_subresource, region.image_offset.z, region.image_extent.depth) orelse return;
    // A buffer holds a compressed image in blocks: a row of them is
    // `buffer_row_length` texels across, which is what Vulkan counts here.
    const row_length = if (region.buffer_row_length != 0) region.buffer_row_length else region.image_extent.width;
    const slice_height = if (region.buffer_image_height != 0) region.buffer_image_height else region.image_extent.height;
    const start = std.math.cast(usize, region.buffer_offset) orelse return;
    const wide = blockBytes(image);
    const pitch = @as(usize, (row_length + 3) / 4) * wide;
    for (0..range.count) |slice| {
        const layer = range.first + @as(u32, @intCast(slice));
        const slice_at = start + slice * @as(usize, (slice_height + 3) / 4) * pitch;
        for (0..(height + 3) / 4) |row| for (0..(width + 3) / 4) |column| {
            const at = slice_at + row * pitch + column * wide;
            if (at + wide > from.len) return;
            writeBlock(image, level, layer, left + @as(u32, @intCast(column * 4)), top + @as(u32, @intCast(row * 4)), from[at..][0..wide]);
        };
    }
}

/// A rectangle of a compressed or a float format, or since 1.127 of four
/// channels in 16 bits, from a buffer's bytes into a level of an image,
/// unpacked; the part of it outside the image, or past the end of `from`,
/// left out. Blocks start on a multiple of 4.
pub fn copyUnpacking(image: *Image, from: []const u8, region: *const facet.BufferImageCopy) void {
    if (image.data == null) return;
    const level = region.image_subresource.mip_level;
    if (level >= image.levels or region.image_offset.x < 0 or region.image_offset.y < 0) return;
    const size = levelSize(image, level);
    const left: u32 = @intCast(region.image_offset.x);
    const top: u32 = @intCast(region.image_offset.y);
    if (left >= size[0] or top >= size[1]) return;
    const width = @min(region.image_extent.width, size[0] - left);
    const height = @min(region.image_extent.height, size[1] - top);
    const range = layersOf(image, region.image_subresource, region.image_offset.z, region.image_extent.depth) orelse return;
    const row_length = if (region.buffer_row_length != 0) region.buffer_row_length else region.image_extent.width;
    const slice_height = if (region.buffer_image_height != 0) region.buffer_image_height else region.image_extent.height;
    const start = std.math.cast(usize, region.buffer_offset) orelse return;
    const block = _decode.blockBytes(image.given_format);
    for (0..range.count) |slice| {
        const layer = range.first + @as(u32, @intCast(slice));
        if (block != 0) {
            if (left % 4 != 0 or top % 4 != 0) return;
            const pitch = @as(usize, (row_length + 3) / 4) * block;
            const slice_at = start + slice * @as(usize, (slice_height + 3) / 4) * pitch;
            for (0..(height + 3) / 4) |row| for (0..(width + 3) / 4) |column| {
                const at = slice_at + row * pitch + column * block;
                if (at + block > from.len) return;
                const texels = _decode.block16(image.given_format, from[at..][0..block]);
                for (texels, 0..) |rgba, k| {
                    const x = left + @as(u32, @intCast(column * 4 + k % 4));
                    const y = top + @as(u32, @intCast(row * 4 + k / 4));
                    if (x < left + width and y < top + height) writeTexel(image, level, layer, x, y, &rgba);
                }
            };
        } else {
            const texel = _decode.unpackedBytes(image.given_format);
            const pitch = @as(usize, row_length) * texel;
            const slice_at = start + slice * @as(usize, slice_height) * pitch;
            for (0..height) |row| for (0..width) |column| {
                const at = slice_at + row * pitch + column * texel;
                if (at + texel > from.len) return;
                const rgba = _decode.texel(image.given_format, from[at..][0..texel]);
                writeTexel(image, level, layer, left + @as(u32, @intCast(column)), top + @as(u32, @intCast(row)), &rgba);
            };
        }
    }
}

/// A rectangle of texels copied from a buffer's bytes into a level of an
/// image, as `region` says, in the image's format: converted to the
/// texture layout for a texture, row by row for rows. The part of the
/// rectangle outside the image, or past the end of `from`, is left out.
pub fn copyFromBuffer(image: *Image, from: []const u8, region: *const facet.BufferImageCopy) void {
    // A multisampled image is no buffer copy's (VUID-vkCmdCopyBufferToImage-dstImage-07973).
    if (image.data == null or image.samples != 1) return;
    if (unpacks(image)) return copyUnpacking(image, from, region);
    if (blocked(image)) return copyBlocks(image, from, region);
    const level = region.image_subresource.mip_level;
    if (level >= image.levels or region.image_offset.x < 0 or region.image_offset.y < 0) return;
    const range = layersOf(image, region.image_subresource, region.image_offset.z, region.image_extent.depth) orelse return;
    const level_width = @max(image.width >> @intCast(level), 1);
    const level_height = @max(image.height >> @intCast(level), 1);
    const left: u32 = @intCast(region.image_offset.x);
    const top: u32 = @intCast(region.image_offset.y);
    if (left >= level_width or top >= level_height) return;
    const width = @min(region.image_extent.width, level_width - left);
    const height = @min(region.image_extent.height, level_height - top);
    // A depth or a stencil as Vulkan has the aspect lie in a buffer (since
    // 1.222, `laneOf`): put into its own bytes of each pixel, the other
    // aspect's left as they lie, where that is not the whole pixel as it
    // lies - a format of both, or of 24 bits of depth.
    const lane = laneOf(image.format, region.image_subresource.aspect_mask);
    const by_lane = if (lane) |one| one.at != 0 or one.bytes != bytesOf(image.format) or one.buffer != one.bytes else false;
    const pixel = if (lane) |one| one.buffer else bytesOf(image.format);
    // An image that keeps what it is given - a float one's floats, or a
    // texture's own channels since 1.69 - takes the texel's bytes as they
    // lie rather than through a colour of 8 bits a channel, and so since
    // 1.131 does one a view of another format may be made of.
    const keeps = movedAsTheyLie(image);
    const row_length = if (region.buffer_row_length != 0) region.buffer_row_length else region.image_extent.width;
    const source_pitch = @as(usize, row_length) * pixel;
    const slice_height = if (region.buffer_image_height != 0) region.buffer_image_height else region.image_extent.height;
    const start = std.math.cast(usize, region.buffer_offset) orelse return;
    for (0..range.count) |slice| {
        const layer = range.first + @as(u32, @intCast(slice));
        for (0..height) |row| {
            const at = start + slice * slice_height * source_pitch + row * source_pitch;
            if (at + width * pixel > from.len) return;
            const source = from[at..][0 .. width * pixel];
            const y = top + @as(u32, @intCast(row));
            if (by_lane) {
                for (0..width) |column| {
                    const x = left + @as(u32, @intCast(column));
                    var texel: [4]u8 = undefined;
                    readTexel(image, level, layer, x, y, &texel);
                    laneIn(lane.?, source[column * pixel ..], &texel);
                    writeTexel(image, level, layer, x, y, &texel);
                }
                continue;
            }
            if (deviceLaid(image)) {
                // Where the device keeps each texel (since 1.142: a
                // sampled depth image there).
                for (0..width) |column| writeTexel(image, level, layer, left + @as(u32, @intCast(column)), y, source[column * pixel ..]);
                continue;
            }
            switch (image.kind) {
                .rows, .depth => {
                    // A depth image may have layers since 1.58 and levels
                    // since 1.63; a rows one has the one level, and
                    // layers since 1.91.
                    const rows = rowsAt(image, level, layer);
                    const into = image.data.? + rows.at + @as(usize, y) * rows.pitch + @as(usize, left) * pixel;
                    @memcpy(into[0..source.len], source);
                },
                .texture => for (0..width) |column| {
                    const x = left + @as(u32, @intCast(column));
                    if (keeps) {
                        image.texels.putTexels(layer, level, x, y, source[column * pixel ..]);
                    } else {
                        image.texels.putLayer(layer, level, x, y, texelOf(image.format, source[column * pixel ..]));
                    }
                },
            }
        }
    }
}

/// A texel as a buffer holds it in `format`, as a texture keeps it:
/// 0xAARRGGBB for 8888, the 16 bits as they are for 565.
fn texelOf(format: facet.Format, bytes: []const u8) u32 {
    return switch (format) {
        .b8g8r8a8_unorm => std.mem.readInt(u32, bytes[0..4], .little),
        .r8g8b8a8_unorm => texel: {
            const color = std.mem.readInt(u32, bytes[0..4], .little);
            break :texel color & 0xFF00_FF00 | (color >> 16 & 0xFF) | (color & 0xFF) << 16;
        },
        .r5g6b5_unorm_pack16 => std.mem.readInt(u16, bytes[0..2], .little),
        // One byte of red, kept as it lies (since 1.48).
        .r8_unorm => bytes[0],
        else => 0,
    };
}

/// Whether an image lies as its device's own textures do
/// (`Ops.texture_offset`): every texture on such a device, and since 1.142
/// a depth image sampled there, which v3dv keeps as it keeps the rest.
pub fn deviceLaid(image: *const Image) bool {
    if (image.device.physical.ops.texture_offset == null) return false;
    // And an image of four samples there (since 1.146).
    if (image.quads) return true;
    // Read as an input attachment too, through the TMU (since 1.216).
    const read = facet.IMAGE_USAGE_SAMPLED | facet.IMAGE_USAGE_INPUT_ATTACHMENT;
    return switch (image.kind) {
        .texture => true,
        .depth => image.usage & read != 0,
        // A colour attachment sampled as well, or one of more than one
        // level (since 1.210, `shapeFor`): v3dv keeps every optimal image
        // in its own tiling (v3dv_image.c:481-483), and so it is drawn
        // into and sampled where it lies.
        .rows => image.usage & read != 0 or image.levels > 1,
    };
}

/// Of a view of an image that lies as its device's textures do
/// (`deviceLaid`), the texture a function of the program's reads and
/// writes it through on the cores: each texel where the device keeps it
/// (`texture.Texture.place`), in its format's bytes as they lie
/// (`lyingFormat`), which are what a copy moves there (`writeTexel`). So a
/// compute function or a vertex function run on the cores beside the V3D
/// reads a texture where its TMU reads it, and writes a storage image
/// where the TMU will (since 1.217, docs/facet-vulkan10.md item 57); until
/// then the view's texture read the library's own blocks out of the
/// device's tiles. An image of four samples too, each pixel's in a quad
/// (`quads`), each sample's texel where the device keeps it in the quad
/// (`texture.Texture.sample`; since 1.257, until then the library's
/// rows, every sample read at the first's place). Not one kept in
/// compressed blocks: that keeps the texture it had.
pub fn deviceTexels(view: *ImageView) void {
    const image = view.image;
    if (!deviceLaid(image)) return;
    const format = lyingFormat(image.format) orelse return;
    if (format.compressed()) return;
    view.texels.format = format;
    view.texels.place = &texelPlace;
    view.texels.owner = view;
}

/// `texture.Texture.place` for `deviceTexels`: the device's own place of
/// a texel of the view's levels and layers, counted from the texture's
/// memory, which starts where the view's first level does. Of an image
/// of four samples, the texel of the texture's sample (`sample`), where a
/// copy reaches that sample's (`sampleOf`; since 1.257).
fn texelPlace(texels: *const texture.Texture, layer: u32, lod: u32, x: u32, y: u32) callconv(.c) usize {
    const view: *const ImageView = @ptrCast(@alignCast(texels.owner.?));
    const image = view.image;
    const at = image.device.physical.ops.texture_offset.?(image, view.base_level + lod, view.base_layer + layer, x, y, texels.sample);
    return @intFromPtr(image.data.?) +% at -% @intFromPtr(texels.memory);
}

/// Where a level's texels are on a device with a layout of its own, in bytes
/// from the image's memory: the layer, or a 3D image's slice, placed by
/// the device too (since 1.141).
fn deviceOffset(image: *const Image, level: u32, layer: u32, x: u32, y: u32) ?usize {
    if (!deviceLaid(image)) return null;
    return image.device.physical.ops.texture_offset.?(image, level, layer, x, y, image.sample);
}

/// Whether an image's texels can be read and written: it has memory, and they
/// are not only in the tiles.
pub fn readable(image: *const Image) bool {
    return image.data != null;
}

/// A level's width and height.
pub fn levelSize(image: *const Image, level: u32) [2]u32 {
    return .{ @max(image.width >> @intCast(level), 1), @max(image.height >> @intCast(level), 1) };
}

/// Texel (x, y) of a level of a layer as a buffer would hold it, in `into`.
pub fn readTexel(image: *const Image, level: u32, layer: u32, x: u32, y: u32, into: []u8) void {
    // Where its device lays it out: a texture there, a depth image since
    // 1.142, and one of four samples since 1.146, a sample's plane of it.
    if (deviceOffset(image, level, layer, x, y)) |offset| {
        const pixel = bytesOf(image.format);
        return @memcpy(into[0..pixel], (image.data.? + offset)[0..pixel]);
    }
    switch (image.kind) {
        // A depth image is rows as well, of the level and the layer
        // asked for: what a pass that stores its depth wrote.
        .rows, .depth => {
            const pixel = bytesOf(image.format);
            const rows = rowsAt(image, level, layer);
            const from = image.data.? + rows.at + @as(usize, y) * rows.pitch + @as(usize, x) * pixel;
            @memcpy(into[0..pixel], from[0..pixel]);
        },
        .texture => if (movedAsTheyLie(image)) {
            // The floats, or the channels, as they lie: what went in
            // comes out again.
            image.texels.texelsAt(layer, level, x, y, into);
        } else {
            bytesOfTexel(image.format, image.texels.peekLayer(layer, level, x, y), into);
        },
    }
}

/// Texel (x, y) of a level of a layer set from what a buffer would hold.
pub fn writeTexel(image: *Image, level: u32, layer: u32, x: u32, y: u32, from: []const u8) void {
    if (deviceOffset(image, level, layer, x, y)) |offset| {
        const pixel = bytesOf(image.format);
        return @memcpy((image.data.? + offset)[0..pixel], from[0..pixel]);
    }
    switch (image.kind) {
        .rows, .depth => {
            const pixel = bytesOf(image.format);
            const rows = rowsAt(image, level, layer);
            const into = image.data.? + rows.at + @as(usize, y) * rows.pitch + @as(usize, x) * pixel;
            @memcpy(into[0..pixel], from[0..pixel]);
        },
        .texture => if (movedAsTheyLie(image)) {
            image.texels.putTexels(layer, level, x, y, from);
        } else {
            image.texels.putLayer(layer, level, x, y, texelOf(image.format, from));
        },
    }
}

/// A texture's texel as a buffer holds it in `format`: `texelOf` undone.
fn bytesOfTexel(format: facet.Format, texel: u32, into: []u8) void {
    switch (format) {
        .b8g8r8a8_unorm => std.mem.writeInt(u32, into[0..4], texel, .little),
        .r8g8b8a8_unorm => std.mem.writeInt(u32, into[0..4], texel & 0xFF00_FF00 | (texel >> 16 & 0xFF) | (texel & 0xFF) << 16, .little),
        .r5g6b5_unorm_pack16 => std.mem.writeInt(u16, into[0..2], @truncate(texel), .little),
        .r8_unorm => into[0] = @truncate(texel),
        else => {},
    }
}

/// What a buffer holds in `format` as 0xAARRGGBB.
pub fn colorOfBytes(format: facet.Format, bytes: []const u8) u32 {
    return switch (format) {
        .b8g8r8a8_unorm => std.mem.readInt(u32, bytes[0..4], .little),
        .r8g8b8a8_unorm => color: {
            const color = std.mem.readInt(u32, bytes[0..4], .little);
            break :color color & 0xFF00_FF00 | (color >> 16 & 0xFF) | (color & 0xFF) << 16;
        },
        .r5g6b5_unorm_pack16 => color: {
            const packed_color: u32 = std.mem.readInt(u16, bytes[0..2], .little);
            const r = packed_color >> 11 & 0x1F;
            const g = packed_color >> 5 & 0x3F;
            const b = packed_color & 0x1F;
            break :color 0xFF00_0000 | (r << 3 | r >> 2) << 16 | (g << 2 | g >> 4) << 8 | (b << 3 | b >> 2);
        },
        // Red alone, as Vulkan reads a one-channel format.
        .r8_unorm => texture.redOf8(bytes[0]),
        // A1R5G5B5 in rows of its 16 bits, a colour attachment of the
        // cores' (since 1.226): as a texture of it is unpacked, each
        // channel widened by repeating its bits (`_decode.texel`).
        .a1r5g5b5_unorm_pack16 => color: {
            const rgba = _decode.texel(format, bytes);
            break :color @as(u32, rgba[3]) << 24 | @as(u32, rgba[0]) << 16 | @as(u32, rgba[1]) << 8 | rgba[2];
        },
        // The channels a texture keeps as they lie, as the colour of
        // their top 8 bits (since 1.69), and the signed ones as the colour
        // of what is above 0 (since 1.253).
        .r8g8_unorm, .r16_unorm, .r16g16_unorm, .r16g16b16a16_unorm => texture.channelColor(keptFormat(format, false).?, bytes.ptr),
        .r8_snorm, .r8g8_snorm, .r8g8b8a8_snorm, .a8b8g8r8_snorm_pack32, .r16_snorm, .r16g16_snorm, .r16g16b16a16_snorm => texture.channelColor(keptFormat(format, false).?, bytes.ptr),
        // The 2-10-10-10 word as the nearest of 255 times each channel
        // over 1023 and the alpha over 3 (since 1.254).
        .a2b10g10r10_unorm_pack32 => texture.channelColor(.rgb10a2, bytes.ptr),
        // A float texel as a sample reads it, each channel held to 0 to 1
        // and rounded to 8 bits (since 1.126): what a blit reads of an
        // image that keeps its floats, in rows or a texture.
        .r16g16b16a16_sfloat => texture.floatTexel(.rgba16f, bytes.ptr),
        .r32g32b32a32_sfloat => texture.floatTexel(.rgba32f, bytes.ptr),
        .b10g11r11_ufloat_pack32 => texture.floatTexel(.rg11b10f, bytes.ptr),
        .e5b9g9r9_ufloat_pack32 => texture.floatTexel(.rgb9e5, bytes.ptr),
        .r32_sfloat => texture.floatTexel(.r32f, bytes.ptr),
        .r16_sfloat => texture.floatTexel(.r16f, bytes.ptr),
        .r16g16_sfloat => texture.floatTexel(.rg16f, bytes.ptr),
        .r32g32_sfloat => texture.floatTexel(.rg32f, bytes.ptr),
        else => if (wholeNumbers(format))
            // The whole numbers held to the colour they stand for (since
            // 1.70): nothing, or the channel at the full.
            texture.wholeColor(keptFormat(format, false).?, bytes.ptr)
        else
            0,
    };
}

/// 0xAARRGGBB as a buffer holds it in `format`, rounded where it has less.
pub fn bytesOfColor(format: facet.Format, color: u32, into: []u8) void {
    switch (format) {
        .b8g8r8a8_unorm, .r8g8b8a8_unorm => bytesOfTexel(format, color, into),
        // Each channel of the colour at the width that channel has
        // (since 1.69).
        .r8g8_unorm, .r16_unorm, .r16g16_unorm, .r16g16b16a16_unorm => texture.putChannelParts(keptFormat(format, false).?, into.ptr, texture.partsOfColor(color)),
        // And the colour's four channels as the whole numbers 0 to 255
        // they are (since 1.70).
        .r8_uint, .r8g8_uint, .r8g8b8a8_uint, .r8_sint, .r8g8_sint, .r8g8b8a8_sint, .r16_uint, .r16g16_uint, .r16g16b16a16_uint, .r16_sint, .r16g16_sint, .r16g16b16a16_sint, .r32_uint, .r32g32_uint, .r32g32b32a32_uint, .r32_sint, .r32g32_sint, .r32g32b32a32_sint => texture.putWholeParts(keptFormat(format, false).?, into.ptr, texture.wholesOfColor(color)),
        .r5g6b5_unorm_pack16 => {
            const r = ((color >> 16 & 0xFF) * 31 + 127) / 255;
            const g = ((color >> 8 & 0xFF) * 63 + 127) / 255;
            const b = ((color & 0xFF) * 31 + 127) / 255;
            std.mem.writeInt(u16, into[0..2], @intCast(r << 11 | g << 5 | b), .little);
        },
        .r8_unorm => into[0] = @truncate(color >> 16),
        // A colour attachment the tiles keep in its own bytes, the colour
        // written in them: its 0 to 255 a channel as 0 to 1 (since 1.226).
        else => {
            const texels = targetTexels(format);
            if (texels == .none) return;
            var one = shader.Texels{ .bytes = into.ptr, .count = 1, .format = texels, .writable = true };
            one.setColor(0, color);
        },
    }
}
