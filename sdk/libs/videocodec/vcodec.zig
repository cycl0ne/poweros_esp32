// SPDX-License-Identifier: MIT
//! A codec module's structures (SINCE videocodec 1.4): a decoder of
//! pictures as a library of its own in `LIBS:codecs/`, which
//! videocodec.library finds and chooses for a film's picture track. The
//! calls every module has are in `sdk.interface.vcodec`
//! (sdk/fd/vcodec_lib.fd).
//!
//! **Finding them.** When a film is opened, every file in `LIBS:codecs/`
//! is read for its ROM tag, as usb.library reads `DEVS:usb/`
//! (sdk/libs/dos/loadfile.zig): a library's tag followed by
//! `VCODEC_MAGIC` is a module's, a `ResidentVCodec`, and says which codecs
//! it decodes, whether it is a chip's decoder or software, and its
//! priority. Nothing is loaded for that; a file is read again only when it
//! changed.
//!
//! **Choosing one.** The modules that decode a track's codec are tried
//! in turn - a chip's first, then software, the higher priority first
//! among each - and the first whose `OpenVCodec` takes the track decodes
//! it. One that answers `VCERR_NOCODEC` (the board has not its chip) or
//! another error is closed again and the next is tried. A decoder that
//! finds out only from the stream that it cannot decode it - the WAVE511
//! and 10-bit H.264 - answers `VCERR_UNSUPPORTED` before its first frame,
//! and the next module is given the track again from its key packet.
//!
//! **Decoding.** videocodec reads the track's packets and sends them
//! (`SendVCodecPacket`) whenever the decoder asks for more
//! (`ReceiveVCodecFrame` answering `VCERR_NEED_DATA`); the decoder hands
//! out its frames in the order they are shown, each its own memory lent
//! until `ReleaseVCodecFrame`. A packet's bytes are videocodec's, for the
//! call alone: a decoder copies what it keeps. `FlushVCodec` forgets what
//! was sent, for a seek.
//!
//! **Frames** are as `DecodeVideoFrame` hands them to a program: an
//! `rtg.RtgYuv` in 8 bits, 4:2:0 (NV12 or I420), each plane and each of
//! its rows starting on 16 bytes, where a display's video layer reads them
//! - below 4 GiB on the 64-bit machines where there is room there - and
//! written out of the caches. A frame's `private` is the module's;
//! `number` is videocodec's.
//!
//! **Encoding** (SINCE videocodec 1.15). A module's tag says in
//! `encodes` which codecs it encodes as well; videocodec.library's writer
//! tries those modules as the player tries decoders - a chip's first,
//! then software - and the first whose `OpenVEncoder` takes the film's
//! codec, size, rate and settings (`VEncParams`) encodes it. Frames go in
//! with `SendVEncoderFrame` - NV12 or I420 in 8 bits, each frame saying
//! which, its `time` when it is shown - and coded packets come out of
//! `ReceiveVEncoderPacket` in the order they are decoded, as
//! media.library's `MediaPacket`s, ready for `WriteMediaPacket`: an
//! H.264 or H.265 packet holds its units each after its length in four
//! bytes, as an MP4's or a Matroska track's packets do. `GetVEncoderInfo`
//! gives the record a container keeps for the track (an avcC), and what
//! the stream says of itself. A frame sent while a packet waits to be
//! taken is refused (`VCERR_FULL`), and a packet asked for before its
//! frame is in answers `VCERR_NEED_DATA`, as the decoder's pair does, so
//! an encoder that holds frames back - B pictures, a chip's queue - is
//! driven the same way. A module that encodes nothing answers
//! `OpenVEncoder` with `VCERR_NOCODEC`.
//!
//! **A live source** (SINCE videocodec 1.21) - a screen recorded only
//! when something changed - hands frames at times of their own, at most
//! the rate a second (`VENCF_FRAME_TIMES`): a module then spends a bit
//! rate by the time between them, keeps its key pictures apart by time,
//! and the stream says no fixed rate. Its pictures may come as surfaces
//! of RGB (`VENCF_PICTURES`, `SendVEncoderPicture`), which a module that
//! converts them itself - a chip's encoder - takes as they are; one that
//! does not answers `VCERR_UNSUPPORTED`, and they are converted to frames
//! before they are sent.

const exec = @import("../exec/exec.zig");
const videocodec = @import("videocodec.zig");

/// Where the modules are.
pub const VCODEC_DIR = "LIBS:codecs";

/// What follows a module's Resident in its ROM tag: "VCOD".
pub const VCODEC_MAGIC: u32 = 0x5643_4F44;

/// `ResidentVCodec.kind`: a chip's decoder, tried before software.
pub const VCMOD_CHIP: u32 = 1;
/// `ResidentVCodec.kind`: decoded by the processor.
pub const VCMOD_SOFTWARE: u32 = 2;

/// The most frames a decoder is asked to lend at once.
pub const VCODEC_MOST_HELD: u32 = 8;

/// A codec module's ROM tag: a library's, with what it decodes and
/// encodes after it.
pub const ResidentVCodec = extern struct {
    resident: exec.Resident,
    magic: u32 = VCODEC_MAGIC,
    /// The codecs it decodes, a bit each: `codecBit(VCODEC_H264)`.
    codecs: u32,
    /// VCMOD_CHIP or VCMOD_SOFTWARE.
    kind: u32,
    /// Among the modules of a kind for a codec, the higher is tried first.
    priority: i32 = 0,
    /// The codecs it encodes, a bit each (SINCE videocodec 1.15): none
    /// for a module that only decodes.
    encodes: u32 = 0,
};

/// A codec's bit in `ResidentVCodec.codecs`.
pub fn codecBit(codec: u32) u32 {
    return if (codec < 32) @as(u32, 1) << @intCast(codec) else 0;
}

/// A decoder a module opened: the module's own.
pub const VCodecDecoder = opaque {};

/// What `OpenVCodec` is given: the track to decode.
pub const VCodecParams = extern struct {
    /// VCODEC_*.
    codec: u32,
    /// The container's setup for the codec - an MP4's `avcC` or `hvcC`, a
    /// Matroska track's CodecPrivate - or null when it has none; the
    /// caller's for the call alone.
    config: ?[*]const u8 = null,
    config_size: u32 = 0,
    /// The pictures' size as the container says it; 0 when it does not.
    width: u32 = 0,
    height: u32 = 0,
    /// The largest packet, as the container says it; 0 when it does not.
    max_packet: u32 = 0,
    /// How many frames are lent out at once at most, up to
    /// VCODEC_MOST_HELD.
    held: u32 = videocodec.VIDEO_HELD_FRAMES,
};

/// A packet `SendVCodecPacket` is given.
pub const VCodecPacket = extern struct {
    /// Its bytes as the container holds them - for H.264 and H.265 its
    /// units each after its length, as `config` says how long - or null
    /// with VCPKT_END.
    data: ?[*]const u8 = null,
    size: u32 = 0,
    /// When its picture is shown, in microseconds.
    time: i64 align(4) = 0,
    /// VCPKT_*.
    flags: u32 = 0,
};

/// A key packet: a decoder can start at it.
pub const VCPKT_KEY: u32 = 1 << 0;
/// No packet: the track ended, and the frames held back are handed out.
pub const VCPKT_END: u32 = 1 << 1;
/// Its picture is due before the frames that are shown - after a seek -
/// so its frame may be left out; a decoder whose pictures stand alone
/// need not decode it.
pub const VCPKT_DROP: u32 = 1 << 2;

/// What `GetVCodecInfo` says of what a decoder read from the stream.
pub const VCodecInfo = extern struct {
    /// The pictures' size as they are shown - cropped - in pixels.
    width: u32 = 0,
    height: u32 = 0,
    /// Frames a second as `rate_num` / `rate_den`; both 0 when the
    /// stream does not say.
    rate_num: u32 = 0,
    rate_den: u32 = 0,
    /// The bits of a sample in the stream (the frames have 8).
    depth: u32 = 0,
};

// --- encoding (SINCE videocodec 1.15) -------------------------------------------

/// An encoder a module opened: the module's own.
pub const VCodecEncoder = opaque {};

/// `VEncParams.rate_control`: every picture coded at `qp`.
pub const VENC_RATE_QP: u32 = 0;
/// `VEncParams.rate_control`: `bit_rate` bits a second on average, the
/// decoder's buffer `buffer_bits` - a film of a size known beforehand.
pub const VENC_RATE_AVERAGE: u32 = 1;
/// `VEncParams.rate_control`: a quality from 1 to 100, 100 the best -
/// what the module makes of it is its own, a size not known beforehand.
pub const VENC_RATE_QUALITY: u32 = 2;

/// `VEncParams.preset`: from the fastest (0) to the slowest, which
/// makes the smallest film for its quality (3).
pub const VENC_PRESET_FASTEST: u32 = 0;
pub const VENC_PRESET_FAST: u32 = 1;
pub const VENC_PRESET_MEDIUM: u32 = 2;
pub const VENC_PRESET_SLOWEST: u32 = 3;

/// `VEncParams.flags`: the frames come at times of their own - a screen
/// recorded only when something changed - at most `rate_num / rate_den`
/// a second (SINCE videocodec 1.21). Under a bit rate a picture's budget
/// is the time since the one before, the bits a still stretch brought
/// held by the decoder's buffer and not owed after it; a key picture
/// comes once `key_interval` pictures' time at the rate has passed,
/// however few came; the stream says no fixed rate.
pub const VENCF_FRAME_TIMES: u32 = 1 << 0;
/// `VEncParams.flags`: the pictures come as surfaces of `picture_format`
/// at the encoder's size (SINCE videocodec 1.21): a module that converts
/// them to the stream's colours itself takes them so
/// (`SendVEncoderPicture`), one that does not answers that call with
/// VCERR_UNSUPPORTED and is sent frames.
pub const VENCF_PICTURES: u32 = 1 << 1;

/// What `OpenVEncoder` is given: the film to encode.
pub const VEncParams = extern struct {
    /// VCODEC_*.
    codec: u32,
    /// The pictures' size in pixels; for 4:2:0 each even.
    width: u32,
    height: u32,
    /// Pictures a second, as `rate_num` / `rate_den`: what a bit rate is
    /// spread over, and what the stream says its rate is.
    rate_num: u32 = 25,
    rate_den: u32 = 1,
    /// VENC_RATE_*, and what it takes: `qp` - for H.264 0 to 51, lower
    /// the finer -, `quality`, or `bit_rate` and `buffer_bits` (0 for a
    /// second's worth of the rate).
    rate_control: u32 = VENC_RATE_QP,
    qp: u32 = 23,
    quality: u32 = 0,
    bit_rate: u32 = 0,
    buffer_bits: u32 = 0,
    /// A key picture - one a decoder can start at - every `key_interval`
    /// pictures at most; 0 for the module's own choice.
    key_interval: u32 = 0,
    /// VENC_PRESET_*.
    preset: u32 = VENC_PRESET_MEDIUM,
    /// The profile and the level the stream is to keep to, as the codec
    /// numbers them (H.264's profile_idc and level_idc: 100 and 41); 0
    /// for the module's own choice. A module codes in that profile or in
    /// one it contains; the level written is the stream's own where it
    /// needs a higher one.
    profile: u32 = 0,
    level: u32 = 0,
    /// The cores it may encode on: 0 for all of them.
    cores: u32 = 0,
    /// What the frames' numbers mean, in the numbering the streams use
    /// (ITU-T H.273) as `media.MediaTrack` has it - 2, unspecified, for
    /// the module's choice by the size: BT.709 at 720 rows and more,
    /// BT.601 below. `range` 0 or 1 for video's range, 2 for the whole
    /// byte.
    matrix: u8 = 2,
    transfer: u8 = 2,
    primaries: u8 = 2,
    range: u8 = 0,
    /// VENCF_* (SINCE videocodec 1.21).
    flags: u32 = 0,
    /// Under VENCF_PICTURES the surfaces' pixel format, an
    /// `rtg.PixelFormat`: bgra32 or rgba32.
    picture_format: u32 = 0,
};

/// What `GetVEncoderInfo` says of the stream an encoder makes.
pub const VEncInfo = extern struct {
    /// The record a container keeps for the track - an avcC, hvcC or
    /// av1C, `MediaTrack.config` - the encoder's own, good until it is
    /// closed.
    config: ?[*]const u8 = null,
    config_size: u32 = 0,
    /// The profile and level the stream says, as the codec numbers them.
    profile: u32 = 0,
    level: u32 = 0,
    /// The largest packet it hands out, in bytes.
    max_packet: u32 = 0,
    /// How many frames go in before the first packet comes out: 0 for an
    /// encoder that holds none back.
    delay: u32 = 0,
    /// What the stream says its numbers mean (H.273), as `VEncParams`.
    matrix: u8 = 2,
    transfer: u8 = 2,
    primaries: u8 = 2,
    range: u8 = 0,
    /// 1 where the encoder takes its pictures as surfaces of
    /// `VEncParams.picture_format` (`SendVEncoderPicture`), 0 where it is
    /// sent frames (SINCE videocodec 1.21).
    pictures: u8 = 0,
};
