// SPDX-License-Identifier: MPL-2.0
//! An AMD graphics device's video encoder, video block 4.0.2's: what its
//! firmware is handed on the unified queue - the indirect buffers that
//! begin a session, encode a picture and end the session - and the
//! template it writes a slice's header from. Each builder writes words
//! into the caller's array and touches nothing else; `encoder/_vcn.zig`
//! puts them into the device's memory and on the ring (`codec/_vcn.zig`).
//!
//! **An indirect buffer** for the encoder begins as the decoder's does,
//! with the engine's four words - their count, the engine's tag, the
//! engine (encoding), the buffer's size in bytes - and holds packages
//! after them: each its own size in bytes, its kind, and its fields, an
//! address with its high word first. The first package names the
//! interface the driver speaks and the session's own buffer; the second,
//! the task, counts the bytes of every package from itself on, numbers
//! the task, and says whether the firmware writes a feedback; the last
//! is the operation - INITIALIZE, ENCODE, CLOSE_SESSION - which works
//! with what the packages before it set.
//!
//! **A session begins** with its codec, its size and the padding inside
//! it, one layer of rate control - the way of spending bits and the
//! buffer's level, the layer's rates, the quantisers for each kind of
//! picture - and the encoding's latency. **A picture** names the slice
//! layout (one slice for the picture), the quality settings, H.264's
//! own (the profile and level, CABAC, half and quarter sample motion),
//! the deblocking, the slice header's template, the picture's planes and
//! its reference, the context buffer - where the reconstructed pictures
//! are kept - the bitstream and feedback buffers, and the input's and
//! the output's colour; a quantiser changed travels with it. The preset
//! is set before each ENCODE.
//!
//! **The slice header** is not handed over whole: the firmware fills in
//! first_mb_in_slice and slice_qp_delta itself. The template holds the
//! header's other bits as runs to copy - each run starting on a word of
//! its own, its first bit the word's top bit - and a list of
//! instructions: copy so many bits, the first macroblock, the QP delta,
//! the end. No emulation prevention is in it; the firmware adds it, and
//! the start code in front of the unit.
//!
//! **The context buffer** holds two reconstructed pictures - the one a
//! P picture refers to and the one being made - each its brightness,
//! then its colour, the rows a multiple of 256 bytes apart and at least
//! 256 of them, in the firmware's 256-byte tiles.
//!
//! **A picture's planes** are linear. The pitches the firmware is told
//! count the plane's elements: a byte of brightness, a pair of colour
//! bytes, a 32-bit RGB pixel.

const sdk = @import("sdk");
const vp = sdk.videoparse;

// --- what the firmware is told ------------------------------------------

/// The engine's words at an indirect buffer's start.
const ENGINE_INFO_SIZE: u32 = 0x10;
const ENGINE_INFO: u32 = 0x30000001;
const ENGINE_ENCODE: u32 = 0x2;

/// The packages' kinds.
const PACKAGE_SESSION_INFO: u32 = 0x01;
const PACKAGE_TASK_INFO: u32 = 0x02;
const PACKAGE_SESSION_INIT: u32 = 0x03;
const PACKAGE_LAYER_CONTROL: u32 = 0x04;
const PACKAGE_LAYER_SELECT: u32 = 0x05;
const PACKAGE_RC_SESSION_INIT: u32 = 0x06;
const PACKAGE_RC_LAYER_INIT: u32 = 0x07;
const PACKAGE_QUALITY_PARAMS: u32 = 0x09;
const PACKAGE_SLICE_HEADER: u32 = 0x0b;
const PACKAGE_INPUT_FORMAT: u32 = 0x0c;
const PACKAGE_OUTPUT_FORMAT: u32 = 0x0d;
const PACKAGE_ENCODE_PARAMS: u32 = 0x0f;
const PACKAGE_INTRA_REFRESH: u32 = 0x10;
const PACKAGE_CONTEXT: u32 = 0x11;
const PACKAGE_BITSTREAM: u32 = 0x12;
const PACKAGE_QP_MAP: u32 = 0x14;
const PACKAGE_FEEDBACK: u32 = 0x15;
const PACKAGE_LATENCY: u32 = 0x18;
const PACKAGE_RC_PER_PICTURE: u32 = 0x1d;
const PACKAGE_H264_SLICE_CONTROL: u32 = 0x00200001;
const PACKAGE_H264_SPEC_MISC: u32 = 0x00200002;
const PACKAGE_H264_ENCODE_PARAMS: u32 = 0x00200003;
const PACKAGE_H264_DEBLOCKING: u32 = 0x00200004;

/// The operations.
const OP_INITIALIZE: u32 = 0x01000001;
const OP_CLOSE_SESSION: u32 = 0x01000002;
const OP_ENCODE: u32 = 0x01000003;
const OP_INIT_RC: u32 = 0x01000004;
const OP_INIT_RC_VBV_BUFFER_LEVEL: u32 = 0x01000005;
/// The presets' operations, speed first: VEPRESET_* added to it.
const OP_SET_SPEED_ENCODING_MODE: u32 = 0x01000006;

const ENCODE_STANDARD_H264: u32 = 1;

/// The ways of spending bits.
pub const RATE_CONTROL_NONE: u32 = 0;
pub const RATE_CONTROL_PEAK_CONSTRAINED_VBR: u32 = 2;
pub const RATE_CONTROL_CBR: u32 = 3;

/// A picture's kinds.
pub const PICTURE_P: u32 = 1;
pub const PICTURE_I: u32 = 2;

/// No reference picture.
pub const NO_PICTURE: u32 = 0xFFFFFFFF;

/// A swizzle mode: linear input, 256-byte tiles of the reconstructed
/// pictures.
const SWIZZLE_LINEAR: u32 = 0;
const SWIZZLE_256B_D: u32 = 2;

/// The colour of the input and output.
const COLOR_VOLUME_G22_BT709: u32 = 0;
pub const COLOR_RANGE_FULL: u32 = 0;
pub const COLOR_RANGE_STUDIO: u32 = 1;
const CHROMA_LOCATION_INTERSTITIAL: u32 = 0;
const COLOR_BIT_DEPTH_8_BIT: u32 = 0;
pub const CHROMA_SUBSAMPLING_4_2_0: u32 = 0;
pub const CHROMA_SUBSAMPLING_4_4_4: u32 = 1;
pub const COLOR_PACKING_NV12: u32 = 0;
pub const COLOR_PACKING_A8R8G8B8: u32 = 4;
pub const COLOR_PACKING_A8B8G8R8: u32 = 7;
pub const COLOR_SPACE_YUV: u32 = 0;
pub const COLOR_SPACE_RGB: u32 = 1;

/// The most reconstructed pictures the context package names.
const most_pictures = 34;

/// The slice header template's words and instructions, and the
/// instructions.
pub const template_words = 16;
pub const template_instructions = 16;
const INSTRUCTION_END: u32 = 0;
const INSTRUCTION_COPY: u32 = 1;
const INSTRUCTION_H264_FIRST_MB: u32 = 0x00020000;
const INSTRUCTION_H264_SLICE_QP_DELTA: u32 = 0x00020001;

/// The session's own buffer, which the firmware keeps the session in.
pub const session_bytes: u32 = 128 * 1024;
/// A feedback's room, and the bytes the firmware is told of it.
pub const feedback_bytes: u32 = 4096;
const feedback_buffer_size: u32 = 16;
const feedback_data_size: u32 = 40;
/// The full level of the rate control's buffer, which it starts at.
const vbv_full: u32 = 64;
/// The largest quantiser.
pub const most_qp: u32 = 51;
/// The words an encoding buffer takes at the most, with room to spare.
pub const most_words: u32 = 768;

/// The interface the driver speaks to the firmware whose `ucode_version`
/// (the firmware file's) says its encoder's: major 1, the minor the
/// firmware's, up to 15. Null where the firmware's encoder speaks
/// another major, or a minor before 1 - which has no per-picture
/// quantisers of its own.
pub fn interfaceVersion(ucode_version: u32) ?u32 {
    const major = (ucode_version >> 20) & 0xF;
    const minor = (ucode_version >> 12) & 0xFF;
    if (major != 1 or minor < 1) return null;
    const spoken: u32 = @min(minor, 15);
    return (1 << 16) | spoken;
}

/// Where the context buffer keeps its reconstructed pictures: the rows
/// `pitch` bytes apart, each picture's brightness `luma_bytes`, then its
/// colour `chroma_bytes`, `pictures` of them one after another, `bytes`
/// in all.
pub const Context = struct {
    address: u64 = 0,
    pitch: u32 = 0,
    luma_bytes: u32 = 0,
    chroma_bytes: u32 = 0,
    pictures: u32 = 0,
    bytes: u32 = 0,

    pub fn lumaAt(c: Context, picture: u32) u32 {
        return picture * (c.luma_bytes + c.chroma_bytes);
    }

    pub fn chromaAt(c: Context, picture: u32) u32 {
        return c.lumaAt(picture) + c.luma_bytes;
    }
};

/// The context buffer for pictures coded at `coded_width` x
/// `coded_height`, with two reconstructed pictures.
pub fn contextFor(coded_width: u32, coded_height: u32) Context {
    const pitch = alignUp(coded_width, 256);
    const rows = @max(256, coded_height);
    const luma = alignUp(pitch * rows, 256);
    const chroma = alignUp(luma / 2, 256);
    return .{ .pitch = pitch, .luma_bytes = luma, .chroma_bytes = chroma, .pictures = 2, .bytes = 2 * (luma + chroma) };
}

fn alignUp(value: u32, to: u32) u32 {
    return (value + to - 1) / to * to;
}

/// An H.264 level's limits (the standard's table A-1): the macroblocks
/// of a picture and of a second, the bit rate and the buffer in
/// thousands of bits (main profile's; high profile's are 1.25 times).
const Level = struct { idc: u8, frame_mbs: u32, mbs_per_second: u32, kbits: u32, buffer_kbits: u32 };

const levels = [_]Level{
    .{ .idc = 10, .frame_mbs = 99, .mbs_per_second = 1485, .kbits = 64, .buffer_kbits = 175 },
    .{ .idc = 11, .frame_mbs = 396, .mbs_per_second = 3000, .kbits = 192, .buffer_kbits = 500 },
    .{ .idc = 12, .frame_mbs = 396, .mbs_per_second = 6000, .kbits = 384, .buffer_kbits = 1000 },
    .{ .idc = 13, .frame_mbs = 396, .mbs_per_second = 11880, .kbits = 768, .buffer_kbits = 2000 },
    .{ .idc = 20, .frame_mbs = 396, .mbs_per_second = 11880, .kbits = 2000, .buffer_kbits = 2000 },
    .{ .idc = 21, .frame_mbs = 792, .mbs_per_second = 19800, .kbits = 4000, .buffer_kbits = 4000 },
    .{ .idc = 22, .frame_mbs = 1620, .mbs_per_second = 20250, .kbits = 4000, .buffer_kbits = 4000 },
    .{ .idc = 30, .frame_mbs = 1620, .mbs_per_second = 40500, .kbits = 10000, .buffer_kbits = 10000 },
    .{ .idc = 31, .frame_mbs = 3600, .mbs_per_second = 108000, .kbits = 14000, .buffer_kbits = 14000 },
    .{ .idc = 32, .frame_mbs = 5120, .mbs_per_second = 216000, .kbits = 20000, .buffer_kbits = 20000 },
    .{ .idc = 40, .frame_mbs = 8192, .mbs_per_second = 245760, .kbits = 20000, .buffer_kbits = 25000 },
    .{ .idc = 41, .frame_mbs = 8192, .mbs_per_second = 245760, .kbits = 50000, .buffer_kbits = 62500 },
    .{ .idc = 42, .frame_mbs = 8704, .mbs_per_second = 522240, .kbits = 50000, .buffer_kbits = 62500 },
    .{ .idc = 50, .frame_mbs = 22080, .mbs_per_second = 589824, .kbits = 135000, .buffer_kbits = 135000 },
    .{ .idc = 51, .frame_mbs = 36864, .mbs_per_second = 983040, .kbits = 240000, .buffer_kbits = 240000 },
    .{ .idc = 52, .frame_mbs = 36864, .mbs_per_second = 2073600, .kbits = 240000, .buffer_kbits = 240000 },
};

/// The highest level the encoder codes to.
pub const most_level: u32 = 52;

/// Whether `idc` is one of the levels' level_idc.
pub fn isLevel(idc: u32) bool {
    for (levels) |level| {
        if (level.idc == idc) return true;
    }
    return false;
}

/// The lowest H.264 level that holds pictures `width_mbs` x
/// `height_mbs` macroblocks at `rate_num` / `rate_den` a second, a bit
/// rate of `bit_rate` and a buffer of `buffer_bits` (0 each where the
/// encoder keeps to none) in profile `profile`; null where none does.
/// Without a bit rate 1.1 to 1.3 are passed by, whose rates are less
/// than I pictures of their sizes take. A side may be no longer than
/// the square root of eight times a level's picture.
pub fn h264Level(width_mbs: u32, height_mbs: u32, rate_num: u32, rate_den: u32, bit_rate: u32, buffer_bits: u32, profile: u32) ?u32 {
    const mbs = width_mbs * height_mbs;
    const per_second = (@as(u64, mbs) * rate_num + rate_den - 1) / @max(1, rate_den);
    const factor: u64 = if (profile == 100) 1250 else 1000;
    const longest = @max(width_mbs, height_mbs);
    for (levels) |level| {
        if (bit_rate == 0 and level.idc >= 11 and level.idc <= 13) continue;
        if (mbs > level.frame_mbs or per_second > level.mbs_per_second) continue;
        if (@as(u64, longest) * longest > 8 * @as(u64, level.frame_mbs)) continue;
        if (bit_rate > level.kbits * factor or buffer_bits > level.buffer_kbits * factor) continue;
        return level.idc;
    }
    return null;
}

/// What a session is: told the firmware as it begins, and with each
/// picture.
pub const Setup = struct {
    /// `interfaceVersion`'s answer, and the session's buffer.
    interface: u32 = 0,
    session: u64 = 0,
    /// The pictures' size, and the size coded - a multiple of 16 each
    /// way.
    width: u32 = 0,
    height: u32 = 0,
    coded_width: u32 = 0,
    coded_height: u32 = 0,
    /// H.264's profile_idc and level_idc, and whether CABAC codes.
    profile: u32 = 77,
    level: u32 = 40,
    cabac: bool = true,
    /// RATE_CONTROL_*, and its rates in bits a second, its buffer in
    /// bits, the frame rate.
    rate_control: u32 = RATE_CONTROL_NONE,
    target_rate: u32 = 0,
    peak_rate: u32 = 0,
    buffer_bits: u32 = 0,
    rate_num: u32 = 30,
    rate_den: u32 = 1,
    /// The quantisers of I and P pictures, those the rate control keeps
    /// inside, whether it keeps to the buffer strictly and whether it
    /// fills a picture up to its share of a constant rate.
    qp_i: u32 = 22,
    qp_p: u32 = 24,
    min_qp: u32 = 0,
    max_qp: u32 = most_qp,
    enforce_hrd: bool = false,
    filler: bool = false,
    /// VEPRESET_*.
    preset: u32 = 0,
    /// The input's colour: COLOR_PACKING_*, COLOR_SPACE_*,
    /// CHROMA_SUBSAMPLING_*, COLOR_RANGE_*; and the output's range.
    packing: u32 = COLOR_PACKING_NV12,
    space: u32 = COLOR_SPACE_YUV,
    subsampling: u32 = CHROMA_SUBSAMPLING_4_2_0,
    input_range: u32 = COLOR_RANGE_FULL,
    output_range: u32 = COLOR_RANGE_FULL,
    /// The context buffer.
    context: Context = .{},
};

/// The quantisers a picture brings along: I's and P's.
pub const Quantisers = struct { i: u32, p: u32 };

/// A picture as the firmware is told it.
pub const Picture = struct {
    /// The task's number.
    task: u32 = 0,
    /// PICTURE_*, whether later pictures refer to it, its picture order
    /// count.
    kind: u32 = PICTURE_I,
    reference: bool = true,
    poc: u32 = 0,
    /// The picture it refers to, by its place in the context buffer -
    /// NO_PICTURE for none - its kind and its order count.
    ref_index: u32 = NO_PICTURE,
    ref_kind: u32 = 0,
    ref_poc: u32 = 0,
    /// Where it is reconstructed, by its place in the context buffer.
    recon_index: u32 = 0,
    /// Its planes: their addresses and pitches (in elements).
    luma: u64 = 0,
    chroma: u64 = 0,
    luma_pitch: u32 = 0,
    chroma_pitch: u32 = 0,
    /// Where its bytes go and how many fit; where its feedback goes.
    bitstream: u64 = 0,
    bitstream_bytes: u32 = 0,
    feedback: u64 = 0,
    /// Quantisers changed with it, or null.
    quantisers: ?Quantisers = null,
    /// Its slice header.
    template: *const Template,
};

/// An indirect buffer being written.
const Packages = struct {
    into: []u32,
    at: u32 = 0,
    /// Where the task's size goes, and whether the packages written are
    /// counted into it - from the task's own on - and their bytes.
    task_size_at: u32 = 0,
    counting: bool = false,
    task_bytes: u32 = 0,

    fn put(ib: *Packages, value: u32) void {
        ib.into[ib.at] = value;
        ib.at += 1;
    }

    fn address(ib: *Packages, value: u64) void {
        ib.put(@truncate(value >> 32));
        ib.put(@truncate(value));
    }

    /// A package of `kind` begun: its size's place returned.
    fn begin(ib: *Packages, kind: u32) u32 {
        const start = ib.at;
        ib.put(0);
        ib.put(kind);
        return start;
    }

    /// The package begun at `start` ended: its size in bytes written.
    fn end(ib: *Packages, start: u32) void {
        const bytes = (ib.at - start) * 4;
        ib.into[start] = bytes;
        if (ib.counting) ib.task_bytes += bytes;
    }

    /// The engine's words, the session, the task.
    fn head(ib: *Packages, setup: *const Setup, task: u32, feedback: bool) void {
        ib.put(ENGINE_INFO_SIZE);
        ib.put(ENGINE_INFO);
        ib.put(ENGINE_ENCODE);
        ib.put(0);
        var start = ib.begin(PACKAGE_SESSION_INFO);
        ib.put(setup.interface);
        ib.address(setup.session);
        ib.put(0);
        ib.end(start);
        ib.counting = true;
        start = ib.begin(PACKAGE_TASK_INFO);
        ib.task_size_at = ib.at;
        ib.put(0);
        ib.put(task);
        ib.put(if (feedback) 1 else 0);
        ib.end(start);
    }

    /// An operation alone.
    fn operation(ib: *Packages, op: u32) void {
        const start = ib.begin(op);
        ib.end(start);
    }

    /// The task's size and the buffer's written: its words returned.
    fn finish(ib: *Packages) u32 {
        ib.into[ib.task_size_at] = ib.task_bytes;
        ib.into[3] = ib.at * 4;
        return ib.at;
    }

    fn single(ib: *Packages, kind: u32, value: u32) void {
        const start = ib.begin(kind);
        ib.put(value);
        ib.end(start);
    }

    fn layerControl(ib: *Packages) void {
        const start = ib.begin(PACKAGE_LAYER_CONTROL);
        ib.put(1);
        ib.put(1);
        ib.end(start);
    }

    fn rateLayer(ib: *Packages, setup: *const Setup) void {
        const start = ib.begin(PACKAGE_RC_LAYER_INIT);
        ib.put(setup.target_rate);
        ib.put(setup.peak_rate);
        ib.put(setup.rate_num);
        ib.put(setup.rate_den);
        ib.put(setup.buffer_bits);
        ib.put(perFrame(setup.target_rate, setup.rate_den, setup.rate_num));
        ib.put(perFrame(setup.peak_rate, setup.rate_den, setup.rate_num));
        ib.put(perFrameFraction(setup.peak_rate, setup.rate_den, setup.rate_num));
        ib.end(start);
    }

    fn perPicture(ib: *Packages, setup: *const Setup, quantisers: Quantisers) void {
        const start = ib.begin(PACKAGE_RC_PER_PICTURE);
        ib.put(quantisers.i);
        ib.put(quantisers.p);
        ib.put(quantisers.p);
        for (0..3) |_| {
            ib.put(setup.min_qp);
            ib.put(setup.max_qp);
        }
        // No largest size for any kind of picture; no pictures skipped;
        // no quality level (a quality-led rate control's alone).
        for (0..3) |_| ib.put(0);
        ib.put(if (setup.filler) 1 else 0);
        ib.put(0);
        ib.put(if (setup.enforce_hrd) 1 else 0);
        ib.put(0);
        ib.end(start);
    }
};

/// A rate's bits a frame, whole, at `num` / `den` frames a second.
fn perFrame(rate: u32, den: u32, num: u32) u32 {
    return @intCast(@as(u64, rate) * den / num);
}

/// What is left of a rate's bits a frame, as a fraction of 2^32.
fn perFrameFraction(rate: u32, den: u32, num: u32) u32 {
    const left = @as(u64, rate) * den % num;
    return @intCast((left << 32) / num);
}

/// The buffer that begins a session for `setup`, as task `task`: its
/// words written to `into`, how many returned.
pub fn beginBuffer(into: []u32, setup: *const Setup, task: u32) u32 {
    var ib: Packages = .{ .into = into };
    ib.head(setup, task, false);
    ib.operation(OP_INITIALIZE);

    var start = ib.begin(PACKAGE_SESSION_INIT);
    ib.put(ENCODE_STANDARD_H264);
    ib.put(setup.coded_width);
    ib.put(setup.coded_height);
    ib.put(setup.coded_width - setup.width);
    ib.put(setup.coded_height - setup.height);
    // No pre-encoding, so no pre-encoded colour; slices are not handed
    // out one by one, nor is the display remote; no workarounds.
    for (0..6) |_| ib.put(0);
    ib.end(start);

    ib.layerControl();
    start = ib.begin(PACKAGE_RC_SESSION_INIT);
    ib.put(setup.rate_control);
    ib.put(vbv_full);
    ib.end(start);
    ib.single(PACKAGE_LATENCY, 0);

    ib.single(PACKAGE_LAYER_SELECT, 0);
    ib.rateLayer(setup);
    ib.single(PACKAGE_LAYER_SELECT, 0);
    ib.perPicture(setup, .{ .i = setup.qp_i, .p = setup.qp_p });

    ib.operation(OP_INIT_RC);
    ib.operation(OP_INIT_RC_VBV_BUFFER_LEVEL);
    return ib.finish();
}

/// The buffer that ends a session, as task `task`.
pub fn endBuffer(into: []u32, setup: *const Setup, task: u32) u32 {
    var ib: Packages = .{ .into = into };
    ib.head(setup, task, false);
    ib.operation(OP_CLOSE_SESSION);
    return ib.finish();
}

/// The buffer that encodes `picture` in `setup`'s session.
pub fn encodeBuffer(into: []u32, setup: *const Setup, picture: *const Picture) u32 {
    var ib: Packages = .{ .into = into };
    ib.head(setup, picture.task, true);

    const macroblocks = (setup.coded_width / 16) * (setup.coded_height / 16);
    var start = ib.begin(PACKAGE_H264_SLICE_CONTROL);
    ib.put(0);
    ib.put(@max(4, macroblocks));
    ib.end(start);

    if (picture.quantisers) |quantisers| {
        ib.layerControl();
        ib.single(PACKAGE_LAYER_SELECT, 0);
        ib.perPicture(setup, quantisers);
    }
    ib.single(PACKAGE_LAYER_SELECT, 0);

    start = ib.begin(PACKAGE_QUALITY_PARAMS);
    // No variance-based adaptive quantisation, no scene-change detection,
    // no two-pass search map, no strength.
    for (0..5) |_| ib.put(0);
    ib.end(start);

    start = ib.begin(PACKAGE_H264_SLICE_CONTROL);
    ib.put(0);
    ib.put(@max(4, macroblocks));
    ib.end(start);

    start = ib.begin(PACKAGE_H264_SPEC_MISC);
    ib.put(0);
    ib.put(if (setup.cabac) 1 else 0);
    ib.put(0);
    ib.put(1);
    ib.put(1);
    ib.put(setup.profile);
    ib.put(setup.level);
    ib.put(0);
    ib.put(0);
    ib.end(start);

    start = ib.begin(PACKAGE_H264_DEBLOCKING);
    for (0..5) |_| ib.put(0);
    ib.end(start);

    start = ib.begin(PACKAGE_SLICE_HEADER);
    for (picture.template.words) |value| ib.put(value);
    for (picture.template.instructions) |one| {
        ib.put(one[0]);
        ib.put(one[1]);
    }
    ib.end(start);

    start = ib.begin(PACKAGE_ENCODE_PARAMS);
    ib.put(picture.kind);
    ib.put(picture.bitstream_bytes);
    ib.address(picture.luma);
    ib.address(picture.chroma);
    ib.put(picture.luma_pitch);
    ib.put(picture.chroma_pitch);
    ib.put(SWIZZLE_LINEAR);
    ib.put(picture.ref_index);
    ib.put(picture.recon_index);
    ib.end(start);

    start = ib.begin(PACKAGE_H264_ENCODE_PARAMS);
    ib.put(0);
    ib.put(picture.poc);
    ib.put(0);
    const referred = picture.ref_index != NO_PICTURE;
    ib.put(if (referred) picture.ref_kind else 0);
    ib.put(0);
    ib.put(0);
    ib.put(if (referred) picture.ref_poc else 0);
    for (0..2) |_| {
        ib.put(NO_PICTURE);
        for (0..4) |_| ib.put(0);
    }
    ib.put(if (picture.reference) 1 else 0);
    ib.end(start);

    const context = setup.context;
    start = ib.begin(PACKAGE_CONTEXT);
    ib.address(context.address);
    ib.put(SWIZZLE_256B_D);
    ib.put(context.pitch);
    ib.put(context.pitch);
    ib.put(context.pictures);
    for (0..most_pictures) |n| {
        const index: u32 = @intCast(n);
        const used = index < context.pictures;
        ib.put(if (used) context.lumaAt(index) else 0);
        ib.put(if (used) context.chromaAt(index) else 0);
        ib.put(0);
        ib.put(0);
    }
    // No pre-encoding: its pitches and pictures, the colour planes of
    // its input; no two-pass map, no co-located buffer (no B pictures).
    for (0..2 + most_pictures * 4 + 3 + 2) |_| ib.put(0);
    ib.end(start);

    start = ib.begin(PACKAGE_BITSTREAM);
    ib.put(0);
    ib.address(picture.bitstream);
    ib.put(picture.bitstream_bytes);
    ib.put(0);
    ib.end(start);

    start = ib.begin(PACKAGE_FEEDBACK);
    ib.put(0);
    ib.address(picture.feedback);
    ib.put(feedback_buffer_size);
    ib.put(feedback_data_size);
    ib.end(start);

    start = ib.begin(PACKAGE_INTRA_REFRESH);
    for (0..3) |_| ib.put(0);
    ib.end(start);

    start = ib.begin(PACKAGE_QP_MAP);
    for (0..4) |_| ib.put(0);
    ib.end(start);

    start = ib.begin(PACKAGE_INPUT_FORMAT);
    ib.put(COLOR_VOLUME_G22_BT709);
    ib.put(setup.space);
    ib.put(setup.input_range);
    ib.put(setup.subsampling);
    ib.put(CHROMA_LOCATION_INTERSTITIAL);
    ib.put(COLOR_BIT_DEPTH_8_BIT);
    ib.put(setup.packing);
    ib.end(start);

    start = ib.begin(PACKAGE_OUTPUT_FORMAT);
    ib.put(COLOR_VOLUME_G22_BT709);
    ib.put(setup.output_range);
    ib.put(CHROMA_LOCATION_INTERSTITIAL);
    ib.put(COLOR_BIT_DEPTH_8_BIT);
    ib.end(start);

    ib.operation(OP_SET_SPEED_ENCODING_MODE + @min(setup.preset, 3));
    ib.operation(OP_ENCODE);
    return ib.finish();
}

/// The bytes the firmware wrote for a picture, as its feedback's words
/// say them; 0 where it says it wrote none.
pub fn codedBytes(feedback: *const [9]u32) u32 {
    if (feedback[1] == 0) return 0;
    return feedback[6] -% feedback[8];
}

// --- the slice header -----------------------------------------------------

/// A slice header's template: the bits to copy, a run to a word, and the
/// instructions, each its kind and the bits it copies.
pub const Template = struct {
    words: [template_words]u32 = @splat(0),
    instructions: [template_instructions][2]u32 = @splat(.{ 0, 0 }),
};

pub const TemplateError = error{
    /// The marks are not inside the header, in order, each some bits.
    Marks,
    /// The runs take more words than the template has.
    TooLong,
};

/// The template of an H.264 slice NAL unit's first `bit_count` bits in
/// `bits` - its header, then the slice header up to its data - with the
/// fields `marks` says the firmware fills in: first_mb_in_slice, then
/// slice_qp_delta.
pub fn h264Template(bits: []const u8, bit_count: u32, marks: vp.h264.H264SliceMarks) TemplateError!Template {
    const first = marks.first_mb_in_slice;
    const qp = marks.slice_qp_delta;
    if (bit_count > bits.len * 8) return error.Marks;
    if (first.bits == 0 or qp.bits == 0) return error.Marks;
    if (first.bit + first.bits > qp.bit or qp.bit + qp.bits > bit_count) return error.Marks;
    var template: Template = .{};
    var word: u32 = 0;
    const steps = [_][3]u32{
        .{ INSTRUCTION_COPY, 0, first.bit },
        .{ INSTRUCTION_H264_FIRST_MB, 0, 0 },
        .{ INSTRUCTION_COPY, first.bit + first.bits, qp.bit },
        .{ INSTRUCTION_H264_SLICE_QP_DELTA, 0, 0 },
        .{ INSTRUCTION_COPY, qp.bit + qp.bits, bit_count },
        .{ INSTRUCTION_END, 0, 0 },
    };
    for (steps, 0..) |step, n| {
        var copied: u32 = 0;
        if (step[0] == INSTRUCTION_COPY) {
            copied = step[2] - step[1];
            const words = (copied + 31) / 32;
            if (word + words > template_words) return error.TooLong;
            for (0..copied) |k| {
                const from = step[1] + @as(u32, @intCast(k));
                const bit = (bits[from / 8] >> @intCast(7 - from % 8)) & 1;
                const to = word * 32 + @as(u32, @intCast(k));
                template.words[to / 32] |= @as(u32, bit) << @intCast(31 - to % 32);
            }
            word += words;
        }
        template.instructions[n] = .{ step[0], copied };
    }
    return template;
}

/// What an H.264 slice's NAL unit says it is: an IDR picture's, one
/// later pictures refer to (nal_ref_idc not 0), an intra one.
pub const SliceKind = struct { idr: bool, reference: bool, intra: bool };

/// The kind of the slice whose first `bit_count` bits are `bits` - the
/// NAL unit's header, then the slice header, `marks` where they are -
/// or null where it is not a slice of an I or a P picture: its unit
/// not a slice's (1) or an IDR slice's (5), its slice_type not I or P,
/// an IDR slice not I, or first_mb_in_slice not after the header.
pub fn h264SliceKind(bits: []const u8, bit_count: u32, marks: vp.h264.H264SliceMarks) ?SliceKind {
    const first = marks.first_mb_in_slice;
    if (first.bit < 8 or bits.len == 0 or bit_count > bits.len * 8) return null;
    const unit = bits[0] & 0x1F;
    if (unit != 1 and unit != 5) return null;
    var at = first.bit + first.bits;
    const slice_type = readUe(bits, bit_count, &at) orelse return null;
    const intra = switch (slice_type % 5) {
        2 => true,
        0 => false,
        else => return null,
    };
    if (unit == 5 and !intra) return null;
    return .{ .idr = unit == 5, .reference = (bits[0] >> 5) & 3 != 0, .intra = intra };
}

/// An Exp-Golomb number read at bit `at`, which moves past it; null
/// where it runs past `bit_count`.
fn readUe(bits: []const u8, bit_count: u32, at: *u32) ?u32 {
    var zeros: u32 = 0;
    while (true) {
        if (at.* >= bit_count or zeros > 31) return null;
        const bit = (bits[at.* / 8] >> @intCast(7 - at.* % 8)) & 1;
        at.* += 1;
        if (bit == 1) break;
        zeros += 1;
    }
    if (at.* + zeros > bit_count) return null;
    var value: u64 = 1;
    for (0..zeros) |_| {
        const bit = (bits[at.* / 8] >> @intCast(7 - at.* % 8)) & 1;
        value = value << 1 | bit;
        at.* += 1;
    }
    return @intCast(value - 1);
}

// --- tests (host: ./zig build test) -----------------------------------------
//
// The layouts are Mesa's (main, MIT): radeonsi's encoder for video block
// 4 - src/gallium/drivers/radeonsi/mm/radeon_vcn_enc_4_0.c, which takes
// the rest from radeon_vcn_enc_3_0.c, _2_0.c and _1_2.c - the package
// kinds in src/amd/common/ac_vcn_enc.c and .h, and RADV's encoder,
// src/amd/vulkan/radv_video_enc.c, for the slice header's template.

const testing = @import("std").testing;

/// A buffer's packages after the engine's four words: each one's kind
/// and words, into `into`; how many.
fn packagesOf(words: []const u32, into: [][2]u32) usize {
    var at: usize = 4;
    var count: usize = 0;
    while (at < words.len) : (count += 1) {
        const size = words[at] / 4;
        into[count] = .{ words[at + 1], size };
        at += size;
    }
    return count;
}

fn expectPackages(words: []const u32, want: []const [2]u32) !void {
    var got: [40][2]u32 = undefined;
    const count = packagesOf(words, &got);
    try testing.expectEqual(want.len, count);
    for (want, got[0..count]) |one, seen| {
        try testing.expectEqual(one[0], seen[0]);
        try testing.expectEqual(one[1], seen[1]);
    }
}

/// The fields of the first package of `kind` after the engine's words.
fn fieldsOf(words: []const u32, kind: u32) []const u32 {
    var at: usize = 4;
    while (at < words.len) {
        const size = words[at] / 4;
        if (words[at + 1] == kind) return words[at + 2 .. at + size];
        at += size;
    }
    return &.{};
}

fn testSetup() Setup {
    return .{
        .interface = 0x00010005,
        .session = 0x1_2345_6000,
        .width = 1920,
        .height = 1080,
        .coded_width = 1920,
        .coded_height = 1088,
        .profile = 77,
        .level = 40,
        .rate_control = RATE_CONTROL_PEAK_CONSTRAINED_VBR,
        .target_rate = 8_000_000,
        .peak_rate = 16_000_000,
        .buffer_bits = 8_000_000,
        .rate_num = 30,
        .rate_den = 1,
        .qp_i = 26,
        .qp_p = 28,
        .enforce_hrd = true,
        .context = contextFor(1920, 1088),
    };
}

test "a session begun: the packages in radeonsi's order and sizes" {
    // begin(): radeon_vcn_enc_1_2.c:909-930, one temporal layer; the
    // single queue's engine words around it: radeon_vcn_enc_4_0.c:20-25,
    // radeon_vcn.c:11-37.
    const setup = testSetup();
    var words: [most_words]u32 = undefined;
    const count = beginBuffer(&words, &setup, 7);
    const ib = words[0..count];
    try testing.expectEqualSlices(u32, &.{ 0x10, 0x30000001, 2, count * 4 }, ib[0..4]);
    try expectPackages(ib, &.{
        .{ PACKAGE_SESSION_INFO, 6 }, // radeon_vcn_enc_3_0.c:19-26
        .{ PACKAGE_TASK_INFO, 5 }, // radeon_vcn_enc_1_2.c:26-40
        .{ OP_INITIALIZE, 2 }, // radeon_vcn_enc_1_2.c:862-866
        .{ PACKAGE_SESSION_INIT, 13 }, // radeon_vcn_enc_4_0.c:41-61
        .{ PACKAGE_LAYER_CONTROL, 4 }, // radeon_vcn_enc_1_2.c:60-69
        .{ PACKAGE_RC_SESSION_INIT, 4 }, // radeon_vcn_enc_1_2.c:139-145
        .{ PACKAGE_LATENCY, 3 }, // radeon_vcn_enc_1_2.c:855-860
        .{ PACKAGE_LAYER_SELECT, 3 }, // radeon_vcn_enc_1_2.c:71-76
        .{ PACKAGE_RC_LAYER_INIT, 10 }, // radeon_vcn_enc_1_2.c:147-160
        .{ PACKAGE_LAYER_SELECT, 3 },
        .{ PACKAGE_RC_PER_PICTURE, 18 }, // radeon_vcn_enc_3_0.c:93-113
        .{ OP_INIT_RC, 2 }, // radeon_vcn_enc_1_2.c:880-890
        .{ OP_INIT_RC_VBV_BUFFER_LEVEL, 2 },
    });
    // The session: the interface, its buffer's address high word first,
    // 0 from video block 3 on (radeon_vcn_enc_3_0.c:19-26).
    try testing.expectEqualSlices(u32, &.{ 0x00010005, 0x1, 0x23456000, 0 }, ib[6..10]);
    // The task: the bytes from itself on, its number, no feedback.
    try testing.expectEqualSlices(u32, &.{ (count - 10) * 4, 7, 0 }, ib[12..15]);
    try testing.expectEqualSlices(u32, &.{ 1, 1920, 1088, 0, 8, 0, 0, 0, 0, 0, 0 }, fieldsOf(ib, PACKAGE_SESSION_INIT));
    try testing.expectEqualSlices(u32, &.{ 1, 1 }, fieldsOf(ib, PACKAGE_LAYER_CONTROL));
    // The buffer full at the start: 64 of 64 (radv_video_enc.c:3152).
    try testing.expectEqualSlices(u32, &.{ RATE_CONTROL_PEAK_CONSTRAINED_VBR, 64 }, fieldsOf(ib, PACKAGE_RC_SESSION_INIT));
    // Bits a picture, whole and as a fraction of 2^32:
    // radeon_vcn_enc.c:91-104.
    try testing.expectEqualSlices(u32, &.{
        8_000_000, 16_000_000, 30, 1, 8_000_000, 266666, 533333, 0x55555555,
    }, fieldsOf(ib, PACKAGE_RC_LAYER_INIT));
    // qp_i, qp_p, qp_b, the bounds of each, no largest sizes, no filler
    // outside CBR, no skipping, HRD kept, no quality level.
    try testing.expectEqualSlices(u32, &.{
        26, 28, 28, 0, 51, 0, 51, 0, 51, 0, 0, 0, 0, 0, 1, 0,
    }, fieldsOf(ib, PACKAGE_RC_PER_PICTURE));
}

test "a session ended: the session, the task, CLOSE_SESSION" {
    // destroy(): radeon_vcn_enc_1_2.c:1002-1009.
    const setup = testSetup();
    var words: [64]u32 = undefined;
    const count = endBuffer(&words, &setup, 9);
    try testing.expectEqual(@as(u32, 4 + 6 + 5 + 2), count);
    try expectPackages(words[0..count], &.{ .{ PACKAGE_SESSION_INFO, 6 }, .{ PACKAGE_TASK_INFO, 5 }, .{ OP_CLOSE_SESSION, 2 } });
    try testing.expectEqual(count * 4, words[3]);
    try testing.expectEqual(@as(u32, (5 + 2) * 4), words[12]);
}

/// An IDR slice's unit for the tests of whole buffers: its header byte,
/// first_mb_in_slice ue(0), slice_type 7, the PPS, frame_num,
/// idr_pic_id, the marking, slice_qp_delta se(0).
const test_idr = [_]u8{ 0x65, 0x88, 0x84, 0x00 };
const test_idr_marks: vp.h264.H264SliceMarks = .{
    .first_mb_in_slice = .{ .bit = 8, .bits = 1 },
    .slice_qp_delta = .{ .bit = 20, .bits = 1 },
};

test "a picture encoded: the packages in radeonsi's order and sizes, and their fields" {
    // encode(): radeon_vcn_enc_1_2.c:952-1000, without temporal layers,
    // statistics or metadata (radeon_vcn_enc_1_2.c:1042-1048).
    const setup = testSetup();
    const template = try h264Template(&test_idr, 24, test_idr_marks);
    var picture: Picture = .{
        .task = 3,
        .kind = PICTURE_P,
        .reference = true,
        .poc = 4,
        .ref_index = 0,
        .ref_kind = PICTURE_I,
        .ref_poc = 2,
        .recon_index = 1,
        .luma = 0x2_0000_0000,
        .chroma = 0x2_0020_0000,
        .luma_pitch = 2048,
        .chroma_pitch = 1024,
        .bitstream = 0x3_0000_0000,
        .bitstream_bytes = 0x40_0000,
        .feedback = 0x3_8000_1000,
        .template = &template,
    };
    var words: [most_words]u32 = undefined;
    var count = encodeBuffer(&words, &setup, &picture);
    var ib = words[0..count];
    const encode_order = [_][2]u32{
        .{ PACKAGE_SESSION_INFO, 6 },
        .{ PACKAGE_TASK_INFO, 5 },
        .{ PACKAGE_H264_SLICE_CONTROL, 4 }, // radeon_vcn_enc_1_2.c:78-92
        .{ PACKAGE_LAYER_SELECT, 3 },
        .{ PACKAGE_QUALITY_PARAMS, 7 }, // radeon_vcn_enc_3_0.c:82-91
        .{ PACKAGE_H264_SLICE_CONTROL, 4 },
        .{ PACKAGE_H264_SPEC_MISC, 11 }, // radeon_vcn_enc_3_0.c:28-41
        .{ PACKAGE_H264_DEBLOCKING, 7 }, // radeon_vcn_enc_1_2.c:162-171
        .{ PACKAGE_SLICE_HEADER, 2 + template_words + 2 * template_instructions }, // radv_video_enc.c:1294-1299
        .{ PACKAGE_ENCODE_PARAMS, 13 }, // radeon_vcn_enc_1_2.c:785-812
        .{ PACKAGE_H264_ENCODE_PARAMS, 20 }, // radeon_vcn_enc_3_0.c:58-80
        .{ PACKAGE_CONTEXT, 2 + 285 }, // radeon_vcn_enc_4_0.c:434-490
        .{ PACKAGE_BITSTREAM, 7 }, // radeon_vcn_enc_1_2.c:712-724
        .{ PACKAGE_FEEDBACK, 7 }, // radeon_vcn_enc_1_2.c:726-738
        .{ PACKAGE_INTRA_REFRESH, 5 }, // radeon_vcn_enc_1_2.c:740-747
        .{ PACKAGE_QP_MAP, 6 }, // radeon_vcn_enc_1_2.c:841-853
        .{ PACKAGE_INPUT_FORMAT, 9 }, // radeon_vcn_enc_2_0.c:41-52
        .{ PACKAGE_OUTPUT_FORMAT, 6 }, // radeon_vcn_enc_2_0.c:54-63
        .{ OP_SET_SPEED_ENCODING_MODE, 2 }, // radeon_vcn_enc_1_2.c:892-907
        .{ OP_ENCODE, 2 },
    };
    try expectPackages(ib, &encode_order);
    try testing.expectEqual(count * 4, ib[3]);
    try testing.expectEqualSlices(u32, &.{ (count - 10) * 4, 3, 1 }, ib[12..15]);
    // One slice of the picture's macroblocks, 4 at the least
    // (radeon_vcn_enc.c:438).
    try testing.expectEqualSlices(u32, &.{ 0, 120 * 68 }, fieldsOf(ib, PACKAGE_H264_SLICE_CONTROL));
    // Constrained intra off, CABAC on, cabac_init_idc 0, half and
    // quarter sample motion, the profile and level, no B pictures, no
    // weighted bi-prediction.
    try testing.expectEqualSlices(u32, &.{ 0, 1, 0, 1, 1, 77, 40, 0, 0 }, fieldsOf(ib, PACKAGE_H264_SPEC_MISC));
    try testing.expectEqualSlices(u32, &.{ 0, 0, 0, 0, 0 }, fieldsOf(ib, PACKAGE_H264_DEBLOCKING));
    try testing.expectEqualSlices(u32, &.{
        PICTURE_P, 0x40_0000, 0x2, 0x0, 0x2, 0x0020_0000, 2048, 1024, SWIZZLE_LINEAR, 0, 1,
    }, fieldsOf(ib, PACKAGE_ENCODE_PARAMS));
    // A frame, its order count, progressive; list 0's first picture
    // (its kind, short-term, a frame, its count); no second picture in
    // list 0 nor any in list 1; a reference.
    try testing.expectEqualSlices(u32, &.{
        0, 4, 0, PICTURE_I, 0, 0, 2, NO_PICTURE, 0, 0, 0, 0, NO_PICTURE, 0, 0, 0, 0, 1,
    }, fieldsOf(ib, PACKAGE_H264_ENCODE_PARAMS));
    try testing.expectEqualSlices(u32, &.{ 0, 0x3, 0x0, 0x40_0000, 0 }, fieldsOf(ib, PACKAGE_BITSTREAM));
    try testing.expectEqualSlices(u32, &.{ 0, 0x3, 0x8000_1000, 16, 40 }, fieldsOf(ib, PACKAGE_FEEDBACK));
    try testing.expectEqualSlices(u32, &.{ 0, 0, 0 }, fieldsOf(ib, PACKAGE_INTRA_REFRESH));
    try testing.expectEqualSlices(u32, &.{ 0, 0, 0, 0 }, fieldsOf(ib, PACKAGE_QP_MAP));
    try testing.expectEqualSlices(u32, &.{ 0, COLOR_SPACE_YUV, COLOR_RANGE_FULL, CHROMA_SUBSAMPLING_4_2_0, 0, 0, COLOR_PACKING_NV12 }, fieldsOf(ib, PACKAGE_INPUT_FORMAT));
    try testing.expectEqualSlices(u32, &.{ 0, COLOR_RANGE_FULL, 0, 0 }, fieldsOf(ib, PACKAGE_OUTPUT_FORMAT));

    // The context: its address, the reconstructed pictures' swizzle
    // (256B_D for 8 bits from video block 4 on,
    // radeon_vcn_enc_4_0.c:425-432), the pitches, two pictures, each its
    // brightness and colour and two words unused; the rest none.
    const context = fieldsOf(ib, PACKAGE_CONTEXT);
    try testing.expectEqual(@as(usize, 285), context.len);
    try testing.expectEqualSlices(u32, &.{ 0, 0, SWIZZLE_256B_D, 2048, 2048, 2 }, context[0..6]);
    const luma: u32 = 2048 * 1088;
    try testing.expectEqualSlices(u32, &.{ 0, luma, 0, 0, luma + luma / 2, 2 * luma + luma / 2, 0, 0 }, context[6..14]);
    for (context[14..]) |value| try testing.expectEqual(@as(u32, 0), value);

    // A quantiser changed travels with the picture: the layers, the
    // layer chosen, the quantisers - as encode() does under
    // need_rc_per_pic.
    picture.quantisers = .{ .i = 30, .p = 30 };
    count = encodeBuffer(&words, &setup, &picture);
    ib = words[0..count];
    var with: [encode_order.len + 3][2]u32 = undefined;
    @memcpy(with[0..3], encode_order[0..3]);
    with[3] = .{ PACKAGE_LAYER_CONTROL, 4 };
    with[4] = .{ PACKAGE_LAYER_SELECT, 3 };
    with[5] = .{ PACKAGE_RC_PER_PICTURE, 18 };
    @memcpy(with[6..], encode_order[3..]);
    try expectPackages(ib, &with);
    try testing.expectEqualSlices(u32, &.{ 30, 30, 30 }, fieldsOf(ib, PACKAGE_RC_PER_PICTURE)[0..3]);
    try testing.expect(count <= most_words);
}

test "the presets, an RGB picture, an I picture" {
    var setup = testSetup();
    setup.preset = 3;
    setup.packing = COLOR_PACKING_A8R8G8B8;
    setup.space = COLOR_SPACE_RGB;
    setup.subsampling = CHROMA_SUBSAMPLING_4_4_4;
    setup.output_range = COLOR_RANGE_STUDIO;
    setup.cabac = false;
    const template = try h264Template(&test_idr, 24, test_idr_marks);
    const picture: Picture = .{ .template = &template, .luma = 0x1000, .chroma = 0x1000, .luma_pitch = 1920, .chroma_pitch = 1920 };
    var words: [most_words]u32 = undefined;
    const count = encodeBuffer(&words, &setup, &picture);
    const ib = words[0..count];
    // The preset's operation before ENCODE: HIGH_QUALITY
    // (ac_vcn_enc.h:39-42).
    try testing.expectEqual(@as(u32, 0x01000009), ib[count - 3]);
    try testing.expectEqual(OP_ENCODE, ib[count - 1]);
    // RGB through the converter: 4:4:4, its packing, studio range out
    // (radeon_vcn_enc.c:478-525).
    try testing.expectEqualSlices(u32, &.{ 0, COLOR_SPACE_RGB, COLOR_RANGE_FULL, CHROMA_SUBSAMPLING_4_4_4, 0, 0, COLOR_PACKING_A8R8G8B8 }, fieldsOf(ib, PACKAGE_INPUT_FORMAT));
    try testing.expectEqualSlices(u32, &.{ 0, COLOR_RANGE_STUDIO, 0, 0 }, fieldsOf(ib, PACKAGE_OUTPUT_FORMAT));
    try testing.expectEqual(@as(u32, 0), fieldsOf(ib, PACKAGE_H264_SPEC_MISC)[1]);
    // An I picture refers to nothing (radeon_vcn_enc.c:546-558).
    const params = fieldsOf(ib, PACKAGE_ENCODE_PARAMS);
    try testing.expectEqual(PICTURE_I, params[0]);
    try testing.expectEqual(NO_PICTURE, params[9]);
    try testing.expectEqual(@as(u32, 0), fieldsOf(ib, PACKAGE_H264_ENCODE_PARAMS)[3]);
}

test "the context buffer's pictures, the interface, the feedback" {
    // setup_dpb(): radeon_vcn_enc.c:1336-1435 - H.264 aligned to 16,
    // the pitch to 256, at least 256 rows, no co-located buffer without
    // B pictures.
    const small = contextFor(128, 128);
    try testing.expectEqual(@as(u32, 256), small.pitch);
    try testing.expectEqual(@as(u32, 256 * 256), small.luma_bytes);
    try testing.expectEqual(@as(u32, 256 * 128), small.chroma_bytes);
    try testing.expectEqual(@as(u32, 2 * (256 * 256 + 256 * 128)), small.bytes);
    const big = contextFor(4096, 2304);
    try testing.expectEqual(@as(u32, 4096), big.pitch);
    try testing.expectEqual(@as(u32, 4096 * 2304), big.luma_bytes);
    try testing.expectEqual(@as(u32, 4096 * 2304 * 3 / 2), big.lumaAt(1));
    // The interface: major 1, the firmware's minor up to 15
    // (radeon_vcn_enc_4_0.c:17-18, 529-534); per-picture quantisers from
    // minor 1 on (radeon_vcn_enc.c:2301-2303).
    try testing.expectEqual(@as(?u32, 0x00010005), interfaceVersion((1 << 20) | (5 << 12) | 3));
    try testing.expectEqual(@as(?u32, 0x0001000F), interfaceVersion((1 << 28) | (1 << 20) | (22 << 12)));
    try testing.expectEqual(@as(?u32, null), interfaceVersion(1 << 20));
    try testing.expectEqual(@as(?u32, null), interfaceVersion((2 << 20) | (5 << 12)));
    try testing.expectEqual(@as(?u32, null), interfaceVersion(0));
    // The bytes written: radeon_vcn_enc.c:2068-2071.
    try testing.expectEqual(@as(u32, 0x1234), codedBytes(&.{ 0, 1, 0, 0, 0, 0, 0x1334, 0, 0x100 }));
    try testing.expectEqual(@as(u32, 0), codedBytes(&.{ 0, 0, 0, 0, 0, 0, 0x1334, 0, 0x100 }));
}

test "the level: the lowest that holds the size, the rate and the bits" {
    // 1080p at 30: 8160 macroblocks, 244800 a second - 4.0.
    try testing.expectEqual(@as(?u32, 40), h264Level(120, 68, 30, 1, 0, 0, 77));
    try testing.expectEqual(@as(?u32, 41), h264Level(120, 68, 30, 1, 30_000_000, 0, 77));
    try testing.expectEqual(@as(?u32, 42), h264Level(120, 68, 60, 1, 0, 0, 77));
    // 720p at 30: 3600 macroblocks - 3.1.
    try testing.expectEqual(@as(?u32, 31), h264Level(80, 45, 30, 1, 0, 0, 77));
    // 4096 x 2304 - 36864 macroblocks, 5.2's most - at 50: 1843200 a
    // second, 5.2; at 60 (2211840) past its 2073600, nothing holds it.
    try testing.expectEqual(@as(?u32, 52), h264Level(256, 144, 50, 1, 0, 0, 77));
    try testing.expectEqual(@as(?u32, null), h264Level(256, 144, 60, 1, 0, 0, 77));
    // High profile's bit rates are a quarter more: 25 Mbit/s fits 4.0.
    try testing.expectEqual(@as(?u32, 41), h264Level(120, 68, 30, 1, 25_000_000, 0, 77));
    try testing.expectEqual(@as(?u32, 40), h264Level(120, 68, 30, 1, 25_000_000, 0, 100));
    // 128 x 128 at 30: without a bit rate 1.1 to 1.3 are passed by.
    try testing.expectEqual(@as(?u32, 20), h264Level(8, 8, 30, 1, 0, 0, 77));
    try testing.expectEqual(@as(?u32, 12), h264Level(8, 8, 30, 1, 300_000, 0, 77));
}

/// A slice header's bits written for a test: MSB first.
const TestBits = struct {
    bytes: [64]u8 = @splat(0),
    count: u32 = 0,

    fn bit(b: *TestBits, value: u1) void {
        if (value == 1) b.bytes[b.count / 8] |= @as(u8, 0x80) >> @intCast(b.count % 8);
        b.count += 1;
    }

    fn fixed(b: *TestBits, value: u32, width: u6) void {
        var n: u6 = width;
        while (n > 0) {
            n -= 1;
            b.bit(@intCast((value >> @intCast(n)) & 1));
        }
    }

    fn ue(b: *TestBits, value: u32) void {
        const plus = value + 1;
        const width: u6 = @intCast(32 - @clz(plus));
        b.fixed(0, width - 1);
        b.fixed(plus, width);
    }

    fn se(b: *TestBits, value: i32) void {
        b.ue(if (value > 0) @intCast(2 * value - 1) else @intCast(-2 * value));
    }

    fn get(b: *const TestBits, at: u32) u1 {
        return @intCast((b.bytes[at / 8] >> @intCast(7 - at % 8)) & 1);
    }
};

/// A P slice's NAL unit up to its data, as WriteH264Slice writes the
/// header after the unit's: first_mb_in_slice, its type, the PPS,
/// frame_num, the order count, the list's override and modification
/// flags, the marking, cabac_init_idc, slice_qp_delta, the deblocking.
fn testSlice(b: *TestBits, first_mb: u32, qp_delta: i32, marks: *vp.h264.H264SliceMarks) void {
    b.fixed(0x41, 8);
    marks.first_mb_in_slice.bit = b.count;
    b.ue(first_mb);
    marks.first_mb_in_slice.bits = b.count - marks.first_mb_in_slice.bit;
    b.ue(5);
    b.ue(0);
    b.fixed(9, 4);
    b.fixed(18, 6);
    b.fixed(0, 1);
    b.fixed(0, 1);
    b.fixed(0, 1);
    b.ue(0);
    marks.slice_qp_delta.bit = b.count;
    b.se(qp_delta);
    marks.slice_qp_delta.bits = b.count - marks.slice_qp_delta.bit;
    b.ue(0);
    b.se(-2);
    b.se(1);
}

test "the slice header's template: every bit but the firmware's two fields, a run to a word" {
    // radv_enc_slice_header(): radv_video_enc.c:1107-1300, its bits
    // packed as radv_enc_code_fixed_bits() and radv_enc_flush_headers()
    // do (radv_video_enc.c:237-307) - each run starts a word of its own,
    // its first bit the word's top bit.
    var b: TestBits = .{};
    var marks: vp.h264.H264SliceMarks = .{};
    testSlice(&b, 300, -5, &marks);
    const template = try h264Template(&b.bytes, b.count, marks);
    // COPY, FIRST_MB, COPY, SLICE_QP_DELTA, COPY, END
    // (ac_vcn_enc.h:93-106).
    const first = marks.first_mb_in_slice;
    const qp = marks.slice_qp_delta;
    try testing.expectEqualSlices(u32, &.{ 1, first.bit }, &template.instructions[0]);
    try testing.expectEqualSlices(u32, &.{ 0x00020000, 0 }, &template.instructions[1]);
    try testing.expectEqualSlices(u32, &.{ 1, qp.bit - first.bit - first.bits }, &template.instructions[2]);
    try testing.expectEqualSlices(u32, &.{ 0x00020001, 0 }, &template.instructions[3]);
    try testing.expectEqualSlices(u32, &.{ 1, b.count - qp.bit - qp.bits }, &template.instructions[4]);
    for (template.instructions[5..]) |one| try testing.expectEqualSlices(u32, &.{ 0, 0 }, &one);

    // The runs read back: together every bit of the header but the two
    // fields, in order; nothing set past a run's end.
    var word: u32 = 0;
    var from: u32 = 0;
    var covered: u32 = 0;
    for (template.instructions) |one| {
        switch (one[0]) {
            1 => {
                for (0..one[1]) |k| {
                    const at: u32 = word * 32 + @as(u32, @intCast(k));
                    const got: u1 = @intCast((template.words[at / 32] >> @intCast(31 - at % 32)) & 1);
                    try testing.expectEqual(b.get(from), got);
                    from += 1;
                    covered += 1;
                }
                const words = (one[1] + 31) / 32;
                const tail = one[1] % 32;
                if (tail != 0) try testing.expectEqual(@as(u32, 0), template.words[word + words - 1] & (@as(u32, 0xFFFFFFFF) >> @intCast(tail)));
                word += words;
            },
            0x00020000 => from += first.bits,
            0x00020001 => from += qp.bits,
            else => break,
        }
    }
    try testing.expectEqual(b.count, from);
    try testing.expectEqual(b.count - first.bits - qp.bits, covered);
    for (template.words[word..]) |value| try testing.expectEqual(@as(u32, 0), value);
    // The unit's header is the first run's first byte.
    try testing.expectEqual(@as(u32, 0x41), template.words[0] >> 24);
}

test "the slice header's template: marks out of order or past the end, a header too long" {
    var b: TestBits = .{};
    var marks: vp.h264.H264SliceMarks = .{};
    testSlice(&b, 0, 0, &marks);
    var swapped = marks;
    swapped.first_mb_in_slice = marks.slice_qp_delta;
    swapped.slice_qp_delta = marks.first_mb_in_slice;
    try testing.expectError(error.Marks, h264Template(&b.bytes, b.count, swapped));
    try testing.expectError(error.Marks, h264Template(&b.bytes, marks.slice_qp_delta.bit, marks));
    var empty = marks;
    empty.slice_qp_delta.bits = 0;
    try testing.expectError(error.Marks, h264Template(&b.bytes, b.count, empty));
    try testing.expectError(error.Marks, h264Template(b.bytes[0..2], b.count, marks));
    // 16 words of runs at the most.
    var long: [80]u8 = @splat(0xA5);
    long[0] = 0x41;
    try testing.expectError(error.TooLong, h264Template(&long, 17 * 32 + 21, test_idr_marks));
    _ = try h264Template(&long, 14 * 32, test_idr_marks);
}

test "a slice's kind, from its unit's header and its slice_type" {
    var b: TestBits = .{};
    var marks: vp.h264.H264SliceMarks = .{};
    testSlice(&b, 0, 0, &marks);
    try testing.expectEqual(SliceKind{ .idr = false, .reference = true, .intra = false }, h264SliceKind(&b.bytes, b.count, marks).?);
    // nal_ref_idc 0: a P picture nothing refers to.
    b.bytes[0] = 0x01;
    try testing.expectEqual(SliceKind{ .idr = false, .reference = false, .intra = false }, h264SliceKind(&b.bytes, b.count, marks).?);
    try testing.expectEqual(SliceKind{ .idr = true, .reference = true, .intra = true }, h264SliceKind(&test_idr, 24, test_idr_marks).?);

    // A B slice, an IDR unit holding a P slice, a unit that is no slice.
    var other: TestBits = .{};
    other.fixed(0x41, 8);
    other.ue(0);
    other.ue(6);
    try testing.expectEqual(@as(?SliceKind, null), h264SliceKind(&other.bytes, 32, test_idr_marks));
    other = .{};
    other.fixed(0x65, 8);
    other.ue(0);
    other.ue(5);
    try testing.expectEqual(@as(?SliceKind, null), h264SliceKind(&other.bytes, 32, test_idr_marks));
    other = .{};
    other.fixed(0x67, 8);
    other.ue(0);
    other.ue(7);
    try testing.expectEqual(@as(?SliceKind, null), h264SliceKind(&other.bytes, 32, test_idr_marks));
    // first_mb_in_slice inside the unit's header.
    const inside: vp.h264.H264SliceMarks = .{ .first_mb_in_slice = .{ .bit = 4, .bits = 1 } };
    try testing.expectEqual(@as(?SliceKind, null), h264SliceKind(&test_idr, 24, inside));
}
