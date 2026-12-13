// SPDX-License-Identifier: MIT
//! A sound module's structures (SINCE audiocodec 1.10): what one kind of
//! sound is decoded by, as a library of its own in `LIBS:codecs/`, which
//! audiocodec.library opens for a stream. The calls every module has are
//! in `sdk.interface.acodec` (sdk/fd/acodec_lib.fd).
//!
//! **Finding one.** Each module says in its own ROM tag which kinds it
//! decodes (`ResidentACodec`), and the library reads those tags out of
//! the files of `ACODEC_DIR` without loading anything: there is no list
//! in the library of the kinds there are, so a module left off a board's
//! disk is simply not there and one dropped in is found. What some sound
//! is, is found out by the library from its first bytes (IdentifyAudio),
//! which loads nothing either: the library recognises the kinds it
//! shipped with, and a module for a kind it does not is reached by a
//! container naming its codec. A file put in place of a module is taken
//! once the old one has gone from memory: at `Avail FLUSH`, or when
//! memory runs low.
//!
//! **What a module does** is all its kind's: finding the frames in a file,
//! its tags, its seek, and the decoding. The library keeps the source and
//! the bytes read ahead, the tags and the info, and for a container its
//! file and track - all in the `ACodecStream`, which both sides read and
//! write, so its layout is theirs together: a module answers
//! ACERR_UNSUPPORTED to a stream whose `layout` is not its
//! `ACODEC_LAYOUT`.
//!
//! **A stream's state**: `state` is the module's, null until it makes it,
//! given back at CloseACodec with what it holds. The stream is one
//! allocation, cleared; so is what a module makes of its state.
//!
//! **Encoding** (SINCE audiocodec 1.18): a module whose tag names kinds
//! in `encodes` codes sound as well, through an `ACodecEncoder` the
//! library makes and the module fills in (OpenACodecEncoder): what it
//! makes of the rate, channels and bit rate asked for - the frames a
//! packet, the priming, the largest packet, the setup a decoder wants.
//! The library keeps the samples handed in and hands the module a
//! packet's frames at a time (EncodeACodec); the module answers with a
//! packet, or none yet while it looks ahead, and is called with no
//! samples after the last until it has no more. A packet's time is its
//! place in the run: the library counts them.

const exec = @import("../exec/exec.zig");
const dos = @import("../dos/dos.zig");
const ac = @import("audiocodec.zig");
const media = @import("../media/media.zig");
const interface_exec = @import("../../interface/exec.zig");
const interface_dos = @import("../../interface/dos.zig");
const interface_utility = @import("../../interface/utility.zig");
const interface_media = @import("../../interface/media.zig");
const interface_compression = @import("../../interface/compression.zig");

/// Where the modules are, as OpenLibrary is given it.
pub const ACODEC_PREFIX = "codecs/";

/// `ResidentACodec.magic`, after a module's library tag: "ACOD".
pub const ACODEC_MAGIC: u32 = 0x4143_4F44;

/// `ResidentACodec.kind`: a chip's decoder, tried before software.
pub const ACMOD_CHIP: u32 = 1;
/// `ResidentACodec.kind`: decoded by the processor.
pub const ACMOD_SOFTWARE: u32 = 2;

/// A sound module's ROM tag: a library's, with what it decodes after it,
/// as a picture module's is (`vcodec.ResidentVCodec`) - the two layouts
/// are the same up to `priority`, so whoever reads one reads the other -
/// and what it encodes (SINCE audiocodec 1.18).
///
/// audiocodec.library reads this out of the module's file without loading
/// it, to know what the disk decodes and encodes, and which module to open
/// for a kind. A module whose file holds no such tag is not a sound module
/// to it.
pub const ResidentACodec = extern struct {
    resident: exec.Resident,
    magic: u32 = ACODEC_MAGIC,
    /// The kinds it decodes, a bit each: `codecBit(ACODEC_DTS)`.
    /// ac3.acodec has AC-3's and E-AC-3's both.
    codecs: u32,
    /// ACMOD_CHIP or ACMOD_SOFTWARE. Nothing is a chip's yet: no board
    /// here has a decoder for a kind of sound in hardware.
    kind: u32 = ACMOD_SOFTWARE,
    /// Among the modules of a kind for one sound kind, the higher is
    /// tried first.
    priority: i32 = 0,
    /// The kinds it encodes, a bit each as `codecs`: 0 for a module that
    /// only decodes (SINCE audiocodec 1.18).
    encodes: u32 = 0,
};

/// A kind's bit in `ResidentACodec.codecs`.
pub fn codecBit(codec: u32) u32 {
    return if (codec < 32) @as(u32, 1) << @intCast(codec) else 0;
}

/// `ACodecStream.layout` and `ACodecEncoder.layout`: which layout the
/// structures have. Raised whenever the structures here change: 3 since
/// audiocodec 1.18, which added encoding (`ACodecEncoder`,
/// `ResidentACodec.encodes`); 4 since audiocodec 1.19, which added the
/// bytes in memory (`ACodecStream.memory` and `memory_size`, after the
/// fields layout 3 has); 5 since audiocodec 1.21, which added the choices
/// of how a kind is coded (`ACodecEncoder.rate_control` to
/// `application`), the frames taken (`ACodecEncoder.taken`) and a rate of
/// the module's own (`ACodecEncoder.info.rate`); 6 since audiocodec 1.22,
/// which added compression.library to the libraries
/// (`ACodecLibs.compression_base`); 7 since audiocodec 1.23, which added
/// the highest frequency coded (`ACodecEncoder.bandwidth`, after
/// `application`).
pub const ACODEC_LAYOUT: u32 = 7;

/// The longest a name is kept, and a comment; a frame's text read whole,
/// at most.
pub const ACODEC_NAME_BYTES = 128;
pub const ACODEC_COMMENT_BYTES = 256;
pub const ACODEC_FRAME_TEXT_BYTES = 1024;

/// Samples a stream holds decoded, the channels interleaved: an MP3
/// frame's in stereo.
pub const ACODEC_MOST_SAMPLES = 1152 * 2;

/// The libraries a stream is read and decoded through.
pub const ACodecLibs = extern struct {
    sys_base: *interface_exec.ExecBase,
    dos_base: *interface_dos.DosBase,
    utility_base: *interface_utility.UtilityBase,
    /// compression.library 1.3 or later, whose Crc32Ogg checks an Ogg
    /// page; null where the disk has none, and an Ogg file is then not
    /// read (SINCE audiocodec 1.22).
    compression_base: ?*interface_compression.CompressionBase,
};

/// What the tags say, at full length, NUL-terminated.
pub const ACodecTags = extern struct {
    title: [ACODEC_NAME_BYTES]u8,
    artist: [ACODEC_NAME_BYTES]u8,
    album: [ACODEC_NAME_BYTES]u8,
    album_artist: [ACODEC_NAME_BYTES]u8,
    composer: [ACODEC_NAME_BYTES]u8,
    genre: [64]u8,
    comment: [ACODEC_COMMENT_BYTES]u8,
    /// The comment kept has no description of its own - the one a person
    /// wrote, not one a program keeps for itself.
    plain_comment: bool,
    year: u32,
    track: u32,
    tracks: u32,
    /// Whether the program wants the picture; the block the kept one is
    /// in, null when none is; and what it is.
    keep_picture: bool,
    picture_block: ?[*]u8,
    picture: ac.AudioPicture,
    /// The block of the link before's picture, given back at the next
    /// link or with the stream.
    spent_picture: ?[*]u8,
    /// The chapters the tags mark, in a block of their own made at the
    /// first, and how many.
    chapters: ?[*]ac.AudioChapter,
    chapter_count: u32,
    /// A text frame's body, read whole to be looked at.
    frame_text: [ACODEC_FRAME_TEXT_BYTES]u8,
};

/// A container's track the stream decodes (audiocodec's stream/_media.zig
/// says how its times are kept).
pub const ACodecSource = extern struct {
    /// media.library and the file - the stream's own to close, or the
    /// program's - while the stream reads a container; null otherwise.
    base: ?*interface_media.MediaBase,
    file: ?*media.MediaFile,
    owns: bool,
    track: u32,
    /// The track's ticks a second, and the sound's frames a second.
    timescale: u32,
    rate: u32,
    /// The frames of priming before the sound.
    delay: i64 align(4),
    /// The frames the sound has, when the length is `exact`; and whether
    /// a packet past them has come.
    exact: bool,
    total: i64 align(4),
    done: bool,
    /// After a seek, the frames before this one are passed over.
    skip_until: i64 align(4),
    /// Where the next packet's sound begins, in frames from the sound's
    /// first, once a packet has placed it.
    position: i64 align(4),
    placed: bool,
    /// Where the sound begins: 0, or later in a Matroska file - its
    /// priming before it. And the frames of silence to hand out before
    /// the next decoded ones, up to where it begins.
    start: i64 align(4),
    gap: i64 align(4),
    /// The packet read to see where the sound begins, or held back after
    /// a hole, handed out first.
    held: media.MediaPacket,
    holding: bool,
    /// A hole stopped the codec: its silence is handed out, then the
    /// codec goes on.
    paused: bool,
    /// The last packet's ticks: one at the same time is laced to it.
    last_ticks: u64 align(4),
    /// What the packet being decoded says is not presented of its end,
    /// in frames of sound: Matroska's DiscardPadding, the tail of a last
    /// frame an encoder filled up. 0 for a packet presented whole, which
    /// is every packet of a file that says nothing of it.
    pad: i64 align(4),
};

/// A stream, as the library and its module share it.
pub const ACodecStream = extern struct {
    /// ACODEC_LAYOUT.
    layout: u32,
    base: ACodecLibs,
    /// The source: a file - the stream's own to close, or the program's -
    /// the program's bytes in memory, or the program's read function.
    file: ?*dos.FileHandle,
    owns_file: bool,
    read_fn: ?ac.ReadFn,
    read_data: ?*anyopaque,
    /// Where in a file the sound ends - its tags after it - and whether
    /// that is known.
    end: u64 align(4),
    has_end: bool,
    /// Where `in[0]` lies in the source.
    position: u64 align(4),
    in: [ac.AUDIO_READ_AHEAD]u8,
    start: usize,
    stop: usize,
    /// The source has no more; or it failed.
    eof: bool,
    failed: bool,
    info: ac.AudioStreamInfo,
    tags: ACodecTags,
    /// The links of a chain begun after the first (`ACA_Link`).
    links: u32,
    /// The track of a container to decode (`ACA_MediaTrack`), ~0 for the
    /// first sound track; the container while one is read.
    media_track: u32,
    media: ACodecSource,
    /// The module that decodes it, the library's to open and close; and
    /// what the module made of the stream.
    module: ?*exec.Library,
    state: ?*anyopaque,
    /// Samples decoded and not handed out yet, the channels interleaved,
    /// `pcm_start` to `pcm_stop`.
    pcm: [ACODEC_MOST_SAMPLES]i16,
    pcm_start: usize,
    pcm_stop: usize,
    /// The program's bytes in memory (`ACA_Memory`, SINCE audiocodec
    /// 1.19; layout 4), `memory_size` of them, read where they lie:
    /// `position` and `stop` say where; null for another source.
    memory: ?[*]const u8,
    memory_size: u64 align(4),
};

/// The most bytes a module's setup for a decoder holds
/// (`ACodecEncoder.config`).
pub const ACODEC_CONFIG_BYTES = 64;

/// An encoder, as the library and its module share it (SINCE audiocodec
/// 1.18). The library fills in what is asked and opens the module; the
/// module fills in `info` and `config`, and keeps what it codes with in
/// `state`.
pub const ACodecEncoder = extern struct {
    /// ACODEC_LAYOUT.
    layout: u32,
    base: ACodecLibs,
    /// What is asked: the kind (ACODEC_*), the frames a second and the
    /// channels of the samples handed in, and the bits a second - 0 for
    /// the module's own choice.
    codec: u32,
    rate: u32,
    channels: u32,
    bitrate: u32,
    /// What is asked of a kind that has the choice (SINCE layout 5): how
    /// the bits follow the sound (ac.ACRATE_*), the microseconds a packet
    /// codes - 0 for the module's own - how much the encoder tries, 0 to
    /// 10 or -1 for the module's own, and what the sound is (ac.ACAPP_*).
    rate_control: u32,
    frame_duration: u32,
    complexity: i32,
    application: u32,
    /// The highest frequency the coded sound may reach, in hertz, where
    /// the kind has a choice - 0 for as high as the module chooses
    /// (SINCE layout 7).
    bandwidth: u32,
    /// What the module makes, filled in by OpenACodecEncoder: `info.config`
    /// points at `config`. A module that codes at a rate of its own sets
    /// `info.rate` to it, whatever `rate` asks (SINCE layout 5): the
    /// library converts the samples to it before it hands them over, and
    /// the frames it hands over and `taken` are at it.
    info: ac.AudioEncoderInfo,
    config: [ACODEC_CONFIG_BYTES]u8,
    /// The module that encodes, the library's to open and close; and what
    /// the module made of the encoder.
    module: ?*exec.Library,
    state: ?*anyopaque,
    /// The frames of sound handed in so far, set before each
    /// EncodeACodec: those of the last packet's samples that are the
    /// sound's and not the silence it was filled up with. A module that
    /// looks ahead counts from it the packets the end still needs.
    taken: u64 align(4),
};
