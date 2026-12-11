//! audiocodec.library's structures and constants: the stream a program
//! decodes, the tags it is opened with, what it is, and the error codes.
//! The calls are in `sdk.interface.audiocodec`.
//!
//! A program opens a stream on sound - a file by its name, a file it has
//! open, bytes it holds in memory (SINCE 1.19), or bytes a function of its
//! own hands over (a download, a network stream) - and the library finds
//! out what it is by its first bytes:
//! WAV, MP3, FLAC, Vorbis in Ogg, AAC in ADTS frames, AC-3 and E-AC-3
//! syncframes (SINCE 1.8), Opus in Ogg (SINCE 1.9) - or a container, an
//! MP4 or a Matroska file (SINCE 1.7), which media.library reads for it:
//! its sound in AAC, MP3, FLAC or Vorbis, AC-3 or E-AC-3 (SINCE 1.8), and
//! Opus (SINCE 1.9). A program that has a film
//! open with media.library decodes its sound with `ACA_Media`. Then
//! `DecodeAudio` hands out the sound
//! as 16-bit samples, one frame after the other (a sample a channel, the
//! channels interleaved, left first), until the end - as much at a time
//! as the program asks for, so a song is never decoded whole.
//! `GetAudioStreamInfo` says what the sound is: its rate and channels, its
//! length where it is known, and the title, artist and album its tags
//! name. `GetAudioStreamAttrs` gives the rest of the tags - the names at
//! full length, the year, the track, the genre, a comment, the chapters a
//! mix or a book is marked in - and the picture they hold, a cover, when
//! the stream was opened with `ACA_KeepPicture`. `SeekAudio` moves to a
//! frame where the stream can be read from anywhere.
//!
//! A chained Ogg stream - songs one after another, each with its own
//! headers, as a station sends them - goes on from link to link: a
//! `DecodeAudio` call ends with a link's last frame, the next hands out
//! the following link's, and from then on the info and the tags are that
//! link's. `ACA_Link` counts the links, so a program that looks after
//! each call knows when to read them again - and to set its output to
//! another rate or channel count.
//!
//! A stream is used by one task at a time, which need not be the one that
//! opened it: a program can open the next song while another task decodes
//! this one, and hand it over.
//!
//! The samples go to audio.device as they are: a stream of `AUDIO_S16`
//! at the rate and channels the info gives.
//!
//! **Encoding** (SINCE 1.18) is the other way round. `OpenAudioEncoder`
//! makes an encoder of a kind (`ACA_Codec`; AAC-LC so far) for samples of
//! a rate and channels (`ACA_Rate`, `ACA_Channels`) at a bit rate
//! (`ACA_BitRate`); `EncodeAudio` takes 16-bit samples as `DecodeAudio`
//! hands them out, the end with them; `ReceiveAudioPacket` hands out the
//! packets coded, each as media.library's `WriteMediaPacket` takes it;
//! `GetAudioEncoderInfo` says what a container's track of them is - the
//! setup its decoder wants and the frames of priming it begins with. A
//! kind's encoder is in its module, beside its decoder.

const utility = @import("../utility/utility.zig");

pub const AUDIOCODECNAME = "audiocodec.library";

/// A stream being decoded: the library's own, opened by OpenAudioStream
/// and given back with CloseAudioStream.
pub const AudioStream = opaque {};

/// Sound being encoded (SINCE 1.18): the library's own, opened by
/// OpenAudioEncoder and given back with CloseAudioEncoder.
pub const AudioEncoder = opaque {};

// --- what a stream is -------------------------------------------------------------

/// Not a kind the library knows.
pub const ACODEC_UNKNOWN: u32 = 0;
/// RIFF WAVE: PCM of 8 to 32 bits, or 32-bit float.
pub const ACODEC_WAV: u32 = 1;
/// MPEG audio Layer III - MP3: MPEG-1, 2 and 2.5; in a container too
/// (SINCE 1.7).
pub const ACODEC_MP3: u32 = 2;
/// FLAC: lossless, 4 to 24 bits a sample (SINCE 1.2); in a container too
/// (SINCE 1.7).
pub const ACODEC_FLAC: u32 = 3;
/// Vorbis in Ogg pages - an .ogg or .oga file (SINCE 1.2) - or in a
/// container, a Matroska file's or a WebM's (SINCE 1.7).
pub const ACODEC_VORBIS: u32 = 4;
/// AAC-LC, mono or stereo: ADTS frames - an .aac file, a station's
/// stream - or a track of a container - an .m4a file, a film's sound -
/// which media.library reads (SINCE 1.6; Matroska SINCE 1.7). An HE-AAC
/// stream plays its LC core.
pub const ACODEC_AAC: u32 = 5;
/// AC-3 (Dolby Digital): syncframes - an .ac3 file - or a track of a
/// container, a film's sound; mixed into stereo, mono kept (SINCE 1.8).
pub const ACODEC_AC3: u32 = 6;
/// E-AC-3 (Dolby Digital Plus): as AC-3, its first program's 5.1 - the
/// channels past it passed over (SINCE 1.8).
pub const ACODEC_EAC3: u32 = 7;
/// Opus: in Ogg pages - an .opus file, a station's stream - or a track of
/// a container, a WebM's, a Matroska file's or an MP4's; at 48 kHz, more
/// than two channels mixed into stereo (SINCE 1.9).
pub const ACODEC_OPUS: u32 = 8;
/// DTS's core: bare frames - a `.dts` file - or a track of a container, a
/// Matroska file's or an MP4's, DTS-HD's too; more than two channels mixed
/// into stereo (SINCE 1.11).
pub const ACODEC_DTS: u32 = 9;

/// How many bytes `IdentifyAudio` wants to be sure: enough for a WAV's
/// header and for several MP3 frames after a short tag.
pub const AUDIO_IDENTIFY_BYTES: u32 = 4096;

/// The most a stream reads of its source past the bytes it has used
/// (SINCE 1.4): OpenAudioStream reads the kind's header and this much
/// more, DecodeAudio the bytes of the frames it hands out and this much
/// more. A read function that has this many ready, and the bytes of the
/// frames asked for, is never asked for more than it has - so a program
/// that fills its own buffer from a network knows how much to hold
/// before it lets the stream read.
pub const AUDIO_READ_AHEAD: u32 = 16 * 1024;

// --- OpenAudioStream's tags -------------------------------------------------------

pub const ACA_Dummy = utility.TAG_USER + 0x60600;
/// `[*:0]const u8`: a file to open and read; closed with the stream.
pub const ACA_Name = ACA_Dummy + 0x01;
/// `*FileHandle`: a file the program has open, read from where it is. Not
/// closed with the stream.
pub const ACA_FileHandle = ACA_Dummy + 0x02;
/// `ReadFn`: a function of the program's that hands the bytes over, for
/// sound that is not a file. With it the stream cannot seek.
pub const ACA_ReadFunc = ACA_Dummy + 0x03;
/// What `ACA_ReadFunc` is given each time.
pub const ACA_ReadData = ACA_Dummy + 0x04;
/// `u32`: the kind (ACODEC_*) the bytes are, rather than finding out.
pub const ACA_Codec = ACA_Dummy + 0x05;
/// Bool: the picture the tags hold - a cover - is kept, for
/// `ACA_Picture`. Without it a picture is passed over, which costs
/// nothing however large it is.
pub const ACA_KeepPicture = ACA_Dummy + 0x06;
/// `*media.MediaFile`: a file media.library has open, whose sound track
/// is decoded - a film's, while another task reads its pictures (SINCE
/// 1.6). The file stays the program's: CloseAudioStream leaves it open,
/// and it must stay open until then. SeekAudio moves the track.
pub const ACA_Media = ACA_Dummy + 0x07;
/// `u32`: which track of the file `ACA_Media` gives, or of a container
/// opened by name, as GetMediaTrack numbers them; by default the first
/// sound track - in a Matroska file the one it marks to be played (SINCE
/// 1.6).
pub const ACA_MediaTrack = ACA_Dummy + 0x08;
// +0x09 to +0x0B are OpenAudioEncoder's, below.
/// `[*]const u8`: the sound's bytes in memory, `ACA_MemorySize` of them -
/// a song or a film a page fetched (SINCE 1.19). They are read where they
/// lie, as a file is: the stream can seek, its length is known from its
/// end, and a container in them - a film's sound - is read through
/// media.library's `MDA_Memory` (1.14; with an older media.library, front
/// to back as through a read function). The bytes stay the program's and
/// are not copied: they must stay where they are, unchanged, until the
/// stream is closed.
pub const ACA_Memory = ACA_Dummy + 0x0C;
/// `usize`: how many bytes `ACA_Memory` has (SINCE 1.19).
pub const ACA_MemorySize = ACA_Dummy + 0x0D;

// --- OpenAudioEncoder's tags (SINCE 1.18) -----------------------------------------

// `ACA_Codec` names the kind to encode into: ACODEC_AAC, the one kind a
// module encodes so far.

/// `u32`: the frames a second of the samples handed in, which the sound
/// is coded at: 44100 by default.
pub const ACA_Rate = ACA_Dummy + 0x09;
/// `u32`: the channels of the samples handed in, 1 or 2: 2 by default.
pub const ACA_Channels = ACA_Dummy + 0x0A;
/// `u32`: the bits a second the sound is coded in, on average; 0, the
/// default, lets the module choose by the channels and the rate - AAC's
/// 64000 a channel.
pub const ACA_BitRate = ACA_Dummy + 0x0B;

// --- GetAudioStreamAttrs's tags ---------------------------------------------------

// Each tag's data is where the answer goes. A text is the stream's own,
// NUL-terminated, UTF-8 - cut where a character starts - and empty when
// the tags do not say; it is good until the stream is closed, and in a
// chain says the link being decoded.

/// `*[*:0]const u8`: the title, the artist, the album - at full length,
/// where the info's are cut at 63 characters - the album's own artist,
/// the composer.
pub const ACA_Title = ACA_Dummy + 0x20;
pub const ACA_Artist = ACA_Dummy + 0x21;
pub const ACA_Album = ACA_Dummy + 0x22;
pub const ACA_AlbumArtist = ACA_Dummy + 0x23;
pub const ACA_Composer = ACA_Dummy + 0x24;
/// `*[*:0]const u8`: the genre by its name - one given as an ID3v1 number
/// is named as ID3 names it.
pub const ACA_Genre = ACA_Dummy + 0x25;
/// `*[*:0]const u8`: a comment: one with no description of its own,
/// rather than one a program wrote for itself.
pub const ACA_Comment = ACA_Dummy + 0x26;
/// `*u32`: the year; the track's number and how many the album has. 0
/// when the tags do not say.
pub const ACA_Year = ACA_Dummy + 0x27;
pub const ACA_Track = ACA_Dummy + 0x28;
pub const ACA_Tracks = ACA_Dummy + 0x29;
/// `*?*const AudioPicture`: the picture kept with `ACA_KeepPicture`, or
/// null when there is none or it was not kept.
pub const ACA_Picture = ACA_Dummy + 0x2A;
/// `*u32`: how many chapters the tags mark - the tracks of a mix, the
/// chapters of a book - and `*?[*]const AudioChapter`: them, in the order
/// the tags give them, or null when there are none.
pub const ACA_Chapters = ACA_Dummy + 0x2B;
pub const ACA_ChapterList = ACA_Dummy + 0x2C;
/// `*u32`: the link of a chained Ogg stream being decoded, 0 for the
/// first - and for every stream of one: a count that rises as each link
/// begins (SINCE 1.5).
pub const ACA_Link = ACA_Dummy + 0x2D;

/// `*u32`: which kinds of sound can be decoded on this machine, a bit per
/// kind - `1 << ACODEC_DTS` and so on, `ACODEC_UNKNOWN`'s bit never set.
/// A kind whose module cannot be opened here is not in it: the software
/// decoders of the large kinds are on the 64-bit disks alone, so the
/// answer differs from board to board although the library is the same.
/// It is the library's own, not a stream's, and is answered with no
/// stream (`GetAudioStreamAttrs(null, ...)`) as well as with one
/// (SINCE 1.12).
pub const ACA_Codecs = ACA_Dummy + 0x2E;

/// `*u32`: which kinds of sound can be encoded on this machine, a bit per
/// kind as `ACA_Codecs` has them: the kinds a module on the disk says it
/// encodes. The library's own, answered with no stream as well (SINCE
/// 1.18).
pub const ACA_Encoders = ACA_Dummy + 0x2F;

/// Where the sound modules are, as dos is given it; `acodec.ACODEC_PREFIX`
/// is the same place as OpenLibrary is given it.
pub const ACODEC_DIR = "LIBS:codecs";

/// A chapter the tags mark: where it starts and ends in the sound, and
/// its title.
pub const AudioChapter = extern struct {
    /// Milliseconds from the start of the sound.
    start: u32,
    end: u32,
    /// NUL-terminated, UTF-8; empty when it has none.
    title: [96]u8,
};

/// A picture the tags hold: the bytes of an image file as it is stored -
/// a JPEG or a PNG, which datatypes.library reads - and what it shows.
pub const AudioPicture = extern struct {
    data: [*]const u8,
    size: u32,
    /// ACPIC_*: what it is a picture of, as ID3 numbers them.
    kind: u32,
    /// Its MIME type, "image/jpeg" or "image/png"; empty when not said.
    mime: [32]u8,
};

/// `AudioPicture.kind`: what the picture shows. The front cover is the
/// one kept where there are several.
pub const ACPIC_OTHER: u32 = 0;
pub const ACPIC_FRONTCOVER: u32 = 3;
pub const ACPIC_BACKCOVER: u32 = 4;

/// Up to `length` bytes into `buffer`: how many it put there, 0 at the
/// end, below 0 when it cannot read. Fewer than asked are fine: the
/// stream asks again until it has `AUDIO_READ_AHEAD` read ahead, or 0
/// says there are no more.
pub const ReadFn = *const fn (data: ?*anyopaque, buffer: [*]u8, length: u32) callconv(.c) i32;

// --- errors -----------------------------------------------------------------------

pub const ACERR_OK: i32 = 0;
/// No memory for the stream.
pub const ACERR_NOMEMORY: i32 = -1;
/// The file could not be opened, or no source was given.
pub const ACERR_OPEN: i32 = -2;
/// Not a kind of sound the library knows.
pub const ACERR_UNKNOWN: i32 = -3;
/// A kind it knows, in a form it does not decode: an MP3 of layer I or II,
/// a WAV that is not PCM or float, a FLAC of more than 24 bits or carried
/// in Ogg, a Vorbis floor of type 0, AAC other than LC (Main, SSR, LTP,
/// frames of 960), a container's track in another codec - DTS; Opus
/// before 1.9, AC-3 before 1.8, any but AAC before 1.7 - more than two
/// channels, Opus of ambisonics or of channels with no meaning given
/// (mapping families 2, 3 and 255). An MP4 read
/// through a function whose index lies behind its sound, and any
/// container without media.library. In encoding (SINCE 1.18): a kind no
/// module on the disk encodes, or a rate, channels or bit rate its module
/// does not code.
pub const ACERR_UNSUPPORTED: i32 = -4;
/// The source would not give its bytes.
pub const ACERR_READ: i32 = -5;
/// The bytes are not what their kind says they should be.
pub const ACERR_CORRUPT: i32 = -6;
/// SeekAudio on a stream that cannot seek: one read through ACA_ReadFunc.
pub const ACERR_NOSEEK: i32 = -7;
/// ReceiveAudioPacket: no packet until more samples are handed in
/// (SINCE 1.18).
pub const ACERR_NEED_DATA: i32 = -8;
/// ReceiveAudioPacket: the end was handed in and every packet received
/// (SINCE 1.18).
pub const ACERR_END: i32 = -9;

// --- what a stream is, in full ----------------------------------------------------

/// What GetAudioStreamInfo fills in.
pub const AudioStreamInfo = extern struct {
    /// ACODEC_*.
    codec: u32 = ACODEC_UNKNOWN,
    /// Frames a second, and channels a frame (1 or 2): the samples
    /// DecodeAudio hands out.
    rate: u32 = 0,
    channels: u32 = 0,
    /// How long it is, in frames; 0 when that is not known before the end.
    frames: u32 = 0,
    /// Bits a second it is coded at - an average for a variable rate; 0
    /// when not known.
    bitrate: u32 = 0,
    /// The bits a sample has in the file, before it is handed out as 16.
    bits: u32 = 0,
    /// Whether SeekAudio can move it: a file, or bytes in memory (SINCE
    /// 1.19), read where they lie.
    seekable: u32 = 0,
    /// What its tags name it - ID3 for an MP3, the INFO list for a WAV,
    /// Vorbis comments for a FLAC or an Ogg Vorbis stream -
    /// NUL-terminated, empty when it has none.
    title: [64]u8 = @splat(0),
    artist: [64]u8 = @splat(0),
    album: [64]u8 = @splat(0),
};

// --- what an encoder makes (SINCE 1.18) -------------------------------------------

/// What GetAudioEncoderInfo fills in: what a container's track of the
/// sound is described with (`media.MediaTrack`).
pub const AudioEncoderInfo = extern struct {
    /// ACODEC_*.
    codec: u32 = ACODEC_UNKNOWN,
    /// Frames a second and channels a frame: the samples taken in, and
    /// the sound coded.
    rate: u32 = 0,
    channels: u32 = 0,
    /// Bits a second it is coded in, on average.
    bitrate: u32 = 0,
    /// The frames each packet codes: 1024 for AAC.
    frame_size: u32 = 0,
    /// The frames of priming the packets begin with - which a decoder
    /// makes and does not play, the track's `delay`: 1024 for AAC.
    delay: u32 = 0,
    /// The largest packet, in bytes.
    max_packet: u32 = 0,
    /// The setup a decoder wants before the first packet - AAC's
    /// AudioSpecificConfig - and its size: the encoder's own, good until
    /// it is closed.
    config: ?[*]const u8 = null,
    config_size: u32 = 0,
};
