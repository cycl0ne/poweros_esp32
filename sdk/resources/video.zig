// SPDX-License-Identifier: MIT
//! video.resource: the chip's video block, decoding and encoding - the
//! JH7110's WAVE511 on the VisionFive 2, an AMD graphics device's on
//! x86-64 (video block 4.0.2, the Radeon 780M's), and the BCM2711's H.265
//! block and its VideoCore firmware's H.264 decoder and encoder on the
//! Raspberry Pi 4B and the Compute Module 4. A machine without one has no
//! video.resource.
//!
//! A decoder is opened for a codec (OpenVideoDecoder), fed the stream a
//! picture at a time (FeedVideoDecoder) and asked for its frames in the
//! order they are shown (DecodeVideoFrame); each frame is the decoder's
//! own buffer, lent until ReleaseVideoFrame gives it back. FlushVideoDecoder
//! drops what was fed and not yet decoded, for a seek; CloseVideoDecoder
//! ends it. A decoder is used by one task at a time; several may be open
//! at once, and the chip takes their pictures in turn.
//!
//! **What is fed**: a codec's elementary stream in Annex B form - each
//! unit after a start code (00 00 01 or 00 00 00 01) - one picture per
//! call, with its parameter sets (H.264's SPS and PPS, H.265's VPS, SPS
//! and PPS) in front of the first picture and wherever the stream repeats
//! them. A container's packets (MP4's length-prefixed units) are turned
//! into that before they are fed; videocodec.library does it. VP9 is fed
//! a packet a call as the container holds it: a frame, or a superframe
//! of several. AV1 is fed a temporal unit a call - its OBUs, each with
//! its size - with the sequence header in front of the first.
//!
//! **What comes out**: 8-bit 4:2:0 frames as two planes, NV12 - a plane
//! of brightness, then one of the two colour differences side by side,
//! Cb first, at half the size each way. The WAVE511 decodes H.264
//! (baseline, main, high) and H.265 (main, and main 10 written in 8
//! bits), 4K at its best speed, into memory below 4 GiB. The AMD
//! device's decoder takes H.264 (baseline without slice groups, main,
//! high; 8-bit 4:2:0) up to 4096 x 4096, H.265 (main, main 10 rounded
//! to 8 bits, main still picture), VP9 (profile 0, and profile 2's
//! 10 bits rounded to 8; 4:2:0) and AV1 (main: 4:2:0 in 8 bits, and 10
//! rounded to 8, film grain applied) up to 8192 x 4352, its frames copied
//! into the system's memory. The BCM2711's block takes H.265 alone (main,
//! main 10 rounded to 8 bits, main still picture) up to 4096 x 4096, its
//! frames copied into the system's memory too; from video.resource
//! 1.8 on. H.264 there is the VideoCore firmware's ("ril.video_decode",
//! through vchiq.resource, where the board lists it; from 1.9 on): up to
//! high profile, 8-bit 4:2:0, up to 1920 x 1080. The firmware writes a
//! sample of 1 to 15 one lower (0 stays 0) - below video range's 16,
//! never seen - and nothing else differs from the stream.
//!
//! **Encoding** (SINCE 1.14) goes the other way: an encoder is opened
//! for a codec, a size, a frame rate and a way of spending bits
//! (OpenVideoEncoder), fed a picture at a time (FeedVideoEncoder), and
//! asked for its packets in the order the pictures were fed
//! (ReceiveVideoPacket); each packet is the encoder's own buffer, lent
//! until ReleaseVideoPacket. GetVideoEncoderInfo says what the stream's
//! headers must say - its profile and level, the size coded, how many
//! pictures a picture refers to - and whether the chip writes them
//! itself. FlushVideoEncoder has every picture fed come out, for the
//! stream's end; CloseVideoEncoder ends it. VideoEncCodecs says which
//! codecs the chip encodes, and within which sizes.
//!
//! **What is fed**: a picture's planes in the format the encoder was
//! opened for, and - where the chip does not write the headers itself
//! (no VEINFO_OWN_HEADERS) - its slice header as bits, as
//! videoparse.library's WriteH264Slice or WriteHevcSlice writes it after
//! the NAL unit's header, with the places of the fields the chip fills
//! in, and the parameter sets to put in front of it, as NAL units in
//! Annex B form.
//! **What comes out**: the picture's units in Annex B form - the
//! parameter sets it was given, then its slice - with its time and
//! whether it is a key picture.
//!
//! **The AMD device's encoder** (from 1.15 on) codes H.264 - baseline
//! (CAVLC), main and high (CABAC, without 8x8 transforms), levels up to
//! 5.2 - from 128 x 128 to 4096 x 2304, in whole macroblocks, from NV12,
//! I420 or 32-bit RGB, which its converter turns into BT.709 4:2:0. It
//! codes one slice a picture, I and P pictures, a P picture referring to
//! the last picture that is a reference; no B pictures. Its firmware's
//! encoder must speak interface 1.1 or later (VDERR_NO_ENGINE before).
//! It writes no headers: the caller writes the SPS and PPS as
//! GetVideoEncoderInfo says - pic_init_qp 26, one reference picture
//! active - and a slice header for each picture, whose first_mb_in_slice
//! and slice_qp_delta it fills in. From 1.17 on it codes H.265 too -
//! Main from NV12, I420 or RGB, Main 10 from P010, levels up to 6.1 -
//! from 130 x 128 to 4096 x 2304, 64 columns at a time across and 16
//! rows down: one slice segment a picture, I and P pictures, coding
//! blocks of 8 x 8 to 64 x 64, transforms of 4 x 4 to 32 x 32, SAO but at
//! VEPRESET_SPEED, a QP for each coding unit where a rate is kept to.
//! The caller writes the VPS, SPS and PPS as GetVideoEncoderInfo says,
//! and each picture's slice segment header with its byte_alignment( ),
//! whose first slice flag, segment address, SAO flags, slice_qp_delta
//! and filter across slices the chip fills in.
//!
//! **The VideoCore firmware's encoder** (from 1.16 on) codes H.264 on the
//! BCM2711 - the Raspberry Pi 4B and the Compute Module 4, where the
//! board lists the firmware's queue - through vchiq.resource: main
//! and high (high unless asked), always CABAC - baseline is refused
//! (VDERR_UNSUPPORTED) -, levels up to 5.1, from 32 x 32 to
//! 1920 x 1920 in whole macroblocks, from NV12 or I420; a fixed QP, or a
//! bit rate from 25 kbit/s to 25 Mbit/s held on average or picture by
//! picture. It writes its own headers (VEINFO_OWN_HEADERS): a picture is
//! fed without them, and the sequence and picture parameter sets the
//! firmware writes before each key picture come in front of that
//! picture's units in its packet. FlushVideoEncoder hands it the end of
//! the stream; a picture fed after that starts it again with a key
//! picture. The BCM2712 (the Pi 5, the Compute Module 5) has no encoder.
//!
//! Get its base with OpenResource(VIDEONAME); its functions are in
//! sdk/interface/video.zig.

const utility = @import("../libs/utility/utility.zig");
const videoparse = @import("../libs/videoparse/videoparse.zig");

/// The resource's name, for OpenResource.
pub const VIDEONAME = "video.resource";

/// The codecs, as VideoDecCodecs answers them and OpenVideoDecoder takes
/// one: a bit each.
pub const VDCODEC_H264: u32 = 1 << 0;
pub const VDCODEC_H265: u32 = 1 << 1;
/// Since 1.5, on the AMD graphics devices' decoder.
pub const VDCODEC_VP9: u32 = 1 << 2;
/// Since 1.6, on the AMD graphics devices' decoder.
pub const VDCODEC_AV1: u32 = 1 << 3;

/// What the calls answer.
pub const VDERR_OK: u32 = 0;
/// DecodeVideoFrame: the decoder has nothing to show until it is fed more.
pub const VDERR_NEED_DATA: u32 = 1;
/// DecodeVideoFrame: every frame of a stream fed to its end
/// (VDFEED_END) has been handed out.
pub const VDERR_END: u32 = 2;
/// FeedVideoDecoder: the stream's buffer has no room for the picture;
/// take frames first, which makes room.
pub const VDERR_FULL: u32 = 3;
/// The stream says something its codec does not allow, or the chip
/// stopped on it, or did not finish in time.
pub const VDERR_CORRUPT: u32 = 4;
/// OpenVideoDecoder: the chip has no such decoder, or cannot be used -
/// no firmware, or it would not wake.
pub const VDERR_NO_ENGINE: u32 = 5;
/// A codec, a stream or a frame the decoder does not take: another
/// codec, 10-bit H.264, a size too large, a size that changes within
/// the stream (VP9: at a frame predicted from others that is larger
/// than both 1920 x 1088 and every frame before it).
pub const VDERR_UNSUPPORTED: u32 = 6;
/// No memory for the decoder or its frames.
pub const VDERR_NO_MEMORY: u32 = 7;
/// OpenVideoDecoder: as many decoders are open as the chip runs.
pub const VDERR_BUSY: u32 = 8;

/// FeedVideoDecoder's flags.
/// The stream ends with this call - `length` may be 0 - so the frames the
/// decoder still holds back come out.
pub const VDFEED_END: u32 = 1 << 0;

/// The form of a frame's pixels: NV12, as above.
pub const VDFMT_NV12: u32 = 1;

/// OpenVideoDecoder's tags.
pub const VDA_Dummy = utility.TAG_USER + 0x60B00;
/// How many bytes of the stream the decoder keeps fed and not yet
/// decoded: at least one picture's worth. 2 MiB by default.
pub const VDA_StreamSize = VDA_Dummy + 0x01;
/// How many frames the caller holds at once, handed out and not yet
/// released: the decoder keeps as many buffers more than it needs. 2 by
/// default, at most 16.
pub const VDA_HeldFrames = VDA_Dummy + 0x02;

/// A decoder, as OpenVideoDecoder gives it: the resource's.
pub const VideoDecoder = opaque {};

/// A frame DecodeVideoFrame handed out: `width` x `height` pixels - the
/// picture as it is shown, its cropping taken off - in `format`, `y` and
/// `cbcr` its planes, `pitch` bytes from one row to the next in both.
/// `time` is the time it was fed with, `number` its place in the order
/// frames are shown, from 0. The rest is the resource's, for
/// ReleaseVideoFrame.
pub const VideoDecFrame = extern struct {
    y: ?[*]const u8 = null,
    cbcr: ?[*]const u8 = null,
    pitch: u32 = 0,
    width: u32 = 0,
    height: u32 = 0,
    format: u32 = 0,
    time: u64 align(4) = 0,
    number: u32 = 0,
    private: [3]u32 = @splat(0),
};

/// What GetVideoDecoderInfo says of a stream: the picture as shown, the
/// size it is coded at and where the shown part starts in it, its bit
/// depth (8, or 10 for H.265 Main10 and VP9's profile 2 - whose frames
/// come out in 8 bits all the same; SINCE 1.1), its codec's profile
/// number (H.264's profile_idc, H.265's general_profile_idc, VP9's
/// profile), its frames a second as `rate_num` / `rate_den` (both 0 when
/// the stream does not say, as VP9 never does), and how many frame
/// buffers the decoder made.
pub const VideoDecInfo = extern struct {
    width: u32 = 0,
    height: u32 = 0,
    coded_width: u32 = 0,
    coded_height: u32 = 0,
    left: u32 = 0,
    top: u32 = 0,
    bit_depth: u32 = 0,
    profile: u32 = 0,
    rate_num: u32 = 0,
    rate_den: u32 = 0,
    frames: u32 = 0,
};

// --- encoding (SINCE 1.14) ------------------------------------------------

/// The pictures an encoder takes (VideoEncParams.format); in
/// VideoEncLimits.formats a bit each, `1 << VEFMT_*`.
/// Two planes: brightness, then Cb and Cr side by side at half the size
/// each way - VDFMT_NV12's form.
pub const VEFMT_NV12: u32 = 1;
/// Three planes: brightness, Cb, Cr, the last two at half the size each
/// way.
pub const VEFMT_I420: u32 = 2;
/// NV12's two planes with 16 bits a sample, the value in the top 10.
pub const VEFMT_P010: u32 = 3;
/// One plane of four bytes a pixel: blue, green, red, then a byte that
/// is not read - rtg's `bgra32`, the screens' form on the 64-bit
/// machines.
pub const VEFMT_BGRA32: u32 = 4;
/// One plane of four bytes a pixel: red, green, blue, then a byte that
/// is not read - rtg's `rgba32`.
pub const VEFMT_RGBA32: u32 = 5;

/// How an encoder spends its bits (VideoEncParams.rate_control).
/// Each picture at a quantiser of its own: `qp_i` for intra pictures,
/// `qp_p` for the others, or the picture's `qp`.
pub const VERC_CQP: u32 = 0;
/// `bit_rate` bits a second on average, never more than `peak_rate`,
/// within a buffer of `buffer_bits`.
pub const VERC_ABR: u32 = 1;
/// `bit_rate` bits a second, constant, within a buffer of `buffer_bits`.
pub const VERC_CBR: u32 = 2;

/// How much time an encoder spends on each picture
/// (VideoEncParams.preset), from the fastest to the best.
pub const VEPRESET_SPEED: u32 = 0;
pub const VEPRESET_BALANCE: u32 = 1;
pub const VEPRESET_QUALITY: u32 = 2;
pub const VEPRESET_HIGH_QUALITY: u32 = 3;

/// VideoEncParams.flags.
/// An RGB picture is turned into samples of the full range, 0 to 255,
/// rather than video's 16 to 235.
pub const VEF_FULL_RANGE: u32 = 1 << 0;

/// What a picture is to be (VideoEncPicture.kind).
/// The encoder decides: by the slice header given with the picture, or
/// - where none is given - a key picture every `gop` pictures.
pub const VEPIC_AUTO: u32 = 0;
/// A key picture: decoded on its own, the stream decodable from it.
pub const VEPIC_KEY: u32 = 1;
/// A picture that is not a key picture.
pub const VEPIC_NOT_KEY: u32 = 2;

/// VideoEncPacket.flags: its picture is a key picture.
pub const VEPKT_KEY: u32 = 1 << 0;

/// VideoEncInfo.flags.
/// The chip writes the stream's parameter sets and slice headers itself:
/// a picture is fed without them.
pub const VEINFO_OWN_HEADERS: u32 = 1 << 0;
/// The pictures are coded with CABAC: H.264's PPS says
/// entropy_coding_mode_flag 1; without it, CAVLC.
pub const VEINFO_CABAC: u32 = 1 << 1;
/// The pictures may use 8x8 transforms: H.264's PPS says
/// transform_8x8_mode_flag 1; without it, 0. SINCE 1.15.
pub const VEINFO_TRANSFORM_8X8: u32 = 1 << 2;
/// H.265 (SINCE 1.17), what its parameter sets say: the SPS
/// sample_adaptive_offset_enabled_flag 1 - each slice's
/// slice_sao_luma_flag and slice_sao_chroma_flag are the chip's.
pub const VEINFO_SAO: u32 = 1 << 3;
/// H.265: the SPS amp_enabled_flag 1.
pub const VEINFO_AMP: u32 = 1 << 4;
/// H.265: the SPS strong_intra_smoothing_enabled_flag 1.
pub const VEINFO_STRONG_SMOOTHING: u32 = 1 << 5;
/// H.265: the PPS transform_skip_enabled_flag 1.
pub const VEINFO_TRANSFORM_SKIP: u32 = 1 << 6;
/// H.265: the PPS cu_qp_delta_enabled_flag 1, diff_cu_qp_delta_depth 0.
pub const VEINFO_CU_QP_DELTA: u32 = 1 << 7;
/// H.265: the PPS dependent_slice_segments_enabled_flag 1.
pub const VEINFO_DEPENDENT_SLICES: u32 = 1 << 8;

/// An encoder, as OpenVideoEncoder gives it: the resource's.
pub const VideoEncoder = opaque {};

/// What a codec's encoder takes, as VideoEncCodecs says it: pictures
/// from `least_width` x `least_height` up to `most_width` x
/// `most_height`, coded at a size rounded up to `align_width` x
/// `align_height` (the parameter set crops it back), in the formats
/// `formats` has a bit for (`1 << VEFMT_*`). Given to VideoEncCodecs,
/// `formats` names the formats the most size is wanted for - 0 for all
/// of them -, as the size a session takes of the chip's memory depends
/// on the format.
pub const VideoEncLimits = extern struct {
    least_width: u32 = 0,
    least_height: u32 = 0,
    most_width: u32 = 0,
    most_height: u32 = 0,
    align_width: u32 = 0,
    align_height: u32 = 0,
    formats: u32 = 0,
};

/// What OpenVideoEncoder makes an encoder for.
///
/// `codec` is a VDCODEC_* bit; `width` x `height` the pictures' size,
/// both even; `rate_num` / `rate_den` their frames a second; `format` a
/// VEFMT_*. `rate_control` is a VERC_*: VERC_CQP codes intra pictures
/// at `qp_i` and the others at `qp_p` (0: 22 and 24; AV1's are
/// qindexes, 0 to 255, 0: 56 and 73), VERC_ABR and
/// VERC_CBR aim at `bit_rate` bits a second, VERC_ABR never above
/// `peak_rate` (0: twice `bit_rate`), both within a buffer of
/// `buffer_bits` (0: a second's bits). `gop` is how many pictures go
/// from one key picture to the next where the encoder decides (0: two
/// seconds' worth; 1: every one). `profile` and `level` are the codec's
/// numbers wished for - H.264's profile_idc and level_idc, H.265's
/// general_profile_idc and general_level_idc, AV1's seq_profile and
/// seq_level_idx - 0 for the encoder's choice. `preset` is a
/// VEPRESET_*, `flags` VEF_*.
pub const VideoEncParams = extern struct {
    codec: u32 = VDCODEC_H264,
    width: u32 = 0,
    height: u32 = 0,
    rate_num: u32 = 30,
    rate_den: u32 = 1,
    format: u32 = VEFMT_NV12,
    rate_control: u32 = VERC_CQP,
    qp_i: u32 = 0,
    qp_p: u32 = 0,
    bit_rate: u32 = 0,
    peak_rate: u32 = 0,
    buffer_bits: u32 = 0,
    gop: u32 = 0,
    profile: u32 = 0,
    level: u32 = 0,
    preset: u32 = VEPRESET_SPEED,
    flags: u32 = 0,
};

/// What GetVideoEncoderInfo says of an encoder's stream: what its
/// headers must say where the caller writes them.
///
/// `profile` and `level` are the codec's numbers the chip codes to
/// (H.264's profile_idc and level_idc, H.265's general_profile_idc and
/// general_level_idc, AV1's seq_profile and seq_level_idx);
/// `coded_width` x `coded_height` the size it codes at, which the
/// sequence parameter set crops back to the pictures' size - AV1's
/// frame size, the pictures' its render size; `references` how many pictures a picture may
/// refer to (H.264: max_num_ref_frames, and num_ref_idx_l0 active);
/// `gop` the pictures from one key picture to the next where the
/// encoder decides; `largest_packet` the most bytes the chip writes for
/// a picture, the units given with it not counted; `flags` VEINFO_*.
/// The rest is what the parameter sets and slice headers say of the
/// coding the chip does. H.264's: pic_init_qp (`init_qp`, which the chip
/// codes slice_qp_delta against), chroma_qp_index_offset,
/// disable_deblocking_filter_idc (`deblocking`), the deblocking offsets
/// (twice the _div2 values, as H264SliceHeader holds them) and
/// cabac_init_idc. H.265's (SINCE 1.17): 26 + init_qp_minus26
/// (`init_qp`, which the chip codes slice_qp_delta against),
/// pps_cb_qp_offset and pps_cr_qp_offset (`chroma_qp_offset`),
/// pps_deblocking_filter_disabled_flag (`deblocking`),
/// pps_beta_offset_div2 and pps_tc_offset_div2 times 2 (`beta_offset`,
/// `tc_offset`), cabac_init_flag (`cabac_init_idc`); the sequence's
/// MinCbLog2SizeY (`log2_min_cb`), CtbLog2SizeY (`log2_ctb`),
/// MinTbLog2SizeY and MaxTbLog2SizeY (`log2_min_tb`, `log2_max_tb`),
/// max_transform_hierarchy_depth_inter and _intra (`depth_inter`,
/// `depth_intra`); and the flags VEINFO_SAO to VEINFO_DEPENDENT_SLICES -
/// each 0 for another codec. `bit_depth` is the samples' bits for every
/// codec, BitDepthY and BitDepthC: 8, or 10 (H.265's Main 10, AV1's
/// from P010).
pub const VideoEncInfo = extern struct {
    profile: u32 = 0,
    level: u32 = 0,
    coded_width: u32 = 0,
    coded_height: u32 = 0,
    references: u32 = 0,
    gop: u32 = 0,
    largest_packet: u32 = 0,
    flags: u32 = 0,
    init_qp: i32 = 0,
    chroma_qp_offset: i32 = 0,
    deblocking: u32 = 0,
    alpha_offset: i32 = 0,
    beta_offset: i32 = 0,
    cabac_init_idc: u32 = 0,
    tc_offset: i32 = 0,
    log2_min_cb: u8 = 0,
    log2_ctb: u8 = 0,
    log2_min_tb: u8 = 0,
    log2_max_tb: u8 = 0,
    depth_inter: u8 = 0,
    depth_intra: u8 = 0,
    bit_depth: u8 = 8,
};

/// Where the fields of a slice header went that the chip fills in
/// itself, as videoparse.library's writer says them: H.264's
/// first_mb_in_slice and slice_qp_delta; H.265's first slice flag, the
/// segment's address, the SAO flags, slice_qp_delta and the loop filter
/// across slices; and the parts of an AV1 frame header it writes
/// (SINCE 1.18).
pub const VideoEncMarks = extern union {
    h264: videoparse.h264.H264SliceMarks,
    hevc: videoparse.hevc.HevcSliceMarks,
    av1: videoparse.av1.Av1FrameMarks,
};

/// A picture FeedVideoEncoder takes.
///
/// `planes` and `pitches` are its planes in the encoder's format and the
/// bytes from one row to the next in each: NV12 and P010 two, I420
/// three, RGB one. `time` comes back with its packet. `kind` is a
/// VEPIC_*; `qp`, under VERC_CQP, the quantiser for this picture alone
/// (0: the one for its kind).
///
/// Where the chip does not write the headers (no VEINFO_OWN_HEADERS),
/// `slice` holds the picture's slice NAL unit up to where its data
/// starts, `slice_bits` bits of it, without emulation prevention: the
/// unit's header (H.264: one byte; H.265: two), then the slice header as
/// WriteH264Slice or WriteHevcSlice writes it after it - H.265's with
/// the byte_alignment( ) it ends in - with `marks` as that call gave
/// them, counted from the first bit of `slice`. `units` holds
/// `unit_bytes` of whole NAL units, each after a start code, that go in
/// front of the picture's slice in its packet: the parameter sets, an
/// access unit delimiter. For AV1 (SINCE 1.18) `slice` holds the frame
/// OBU's header byte - OBU_FRAME, with its size, no extension - then
/// the uncompressed header as WriteAv1Frame writes it, without the byte
/// alignment, and `units` whole OBUs with their sizes: a temporal
/// delimiter, the sequence header; `qp` is a qindex.
pub const VideoEncPicture = extern struct {
    planes: [3]?[*]const u8 = .{ null, null, null },
    pitches: [3]u32 = .{ 0, 0, 0 },
    time: u64 align(4) = 0,
    kind: u32 = VEPIC_AUTO,
    qp: u32 = 0,
    units: ?[*]const u8 = null,
    unit_bytes: u32 = 0,
    slice: ?[*]const u8 = null,
    slice_bits: u32 = 0,
    marks: VideoEncMarks = .{ .h264 = .{} },
};

/// A packet ReceiveVideoPacket handed out: `length` bytes at `data` -
/// the picture's units in Annex B form, the units it was fed with
/// first - `coded` of them the chip's; `flags` VEPKT_*, `time` the
/// picture's as it was fed, `number` its place in the order pictures
/// were fed, from 0. `private` is the resource's, for
/// ReleaseVideoPacket.
pub const VideoEncPacket = extern struct {
    data: ?[*]const u8 = null,
    length: u32 = 0,
    coded: u32 = 0,
    flags: u32 = 0,
    time: u64 align(4) = 0,
    number: u32 = 0,
    private: u32 = 0,
};

/// The resource's base, with its functions.
pub const VideoBase = @import("../interface/video.zig").VideoBase;
