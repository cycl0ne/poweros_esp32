//! videocodec.library's structures and constants: the stream a program
//! plays a film from, the tags it is opened with, what it is, the frames
//! it hands out, and the error codes. The calls are in
//! `sdk.interface.videocodec`.
//!
//! A program opens a stream on a film - a file by its name, a file it has
//! open, bytes it holds in memory (SINCE 1.18), or bytes a function of its
//! own hands over - and the library
//! opens it with media.library, takes its first track of pictures and
//! its first of sound, and finds a decoder for each: a codec module in
//! LIBS:codecs/ for the pictures (SINCE 1.4; `sdk.vcodec`) - chip.vcodec
//! H.264 and H.265 on the chip (video.resource, where the board has
//! one), h264.vcodec H.264, vp8.vcodec VP8, vp9.vcodec VP9 and
//! mjpeg.vcodec Motion JPEG in software - and audiocodec.library for the
//! sound. `GetVideoStreamInfo`
//! says what the film is: the pictures' codec, size and rate, how long it
//! lasts, and the sound's rate and channels.
//!
//! **The pictures**: `DecodeVideoFrame` hands out the next frame in the
//! order frames are shown, with the time it is due. A frame is the
//! decoder's own memory - no copy is made - and is lent until
//! `ReleaseVideoFrame` gives it back; up to `VIDEO_HELD_FRAMES` are lent
//! at once. Its `picture` is an `rtg.RtgYuv`, which graphics'
//! `WriteYUVPixelArray` and `ScaleYUVPixelArray` put into a window as it
//! is. With `VCA_DecodeAhead` (SINCE 1.14) a process of the library's
//! decodes the next frames while the program shows this one, and
//! DecodeVideoFrame takes them from a queue: a frame that takes longer
//! to decode than it is shown - a key frame of a large film - is made up
//! for by the frames around it.
//!
//! **The sound**: `DecodeVideoSound` hands out the sound track as
//! `DecodeAudio` does - 16-bit samples, the channels interleaved - for
//! audio.device as they are. The pictures and the sound may each be
//! decoded by a task of its own at the same time, as a player does it:
//! the sound on a process that keeps audio.device fed, the pictures where
//! they are shown. Each half is used by one task at a time.
//!
//! **Times** are in microseconds from the start of what the film
//! presents. `SeekVideo` moves both halves to the key frame at or before
//! a time - where a decoder can start - and says where that is; the sound
//! goes to the same time, so they stay together.
//!
//! **Tracks** (SINCE 1.3): a film may hold several sound tracks - other
//! languages, a commentary - and subtitles. `GetVideoTrack` lists them,
//! with what decodes each and which are chosen; `VCA_SoundTrack` and
//! `VCA_Subtitles` choose at the start - by default the ones the film
//! marks - and `SelectVideoTrack` while it plays. `GetVideoSubtitle`
//! says what is shown at a time: SubRip's and SubStation Alpha's text -
//! its dialogue; signs placed on the picture and drawings are left out -
//! or a Blu-ray's pictures (PGS). The subtitles are read ahead by a
//! process of the library's, so asking never waits on the file.
//!
//! The tags a film carries - its title, a cover, the chapters - are
//! media.library's, and `GetVideoStreamAttrs` answers its `MDA_*` tags.
//!
//! **Writing** (SINCE 1.15) is the other way round: `OpenVideoWriter`
//! makes a film of a container kind - an MP4 by default, Matroska, or a
//! WebM - with pictures of a codec - H.264 by default - at a size, a rate and a
//! quality or a bit rate, and finds an encoder for them among the codec
//! modules as a player finds a decoder: a chip's first, then software.
//! `WriteVideoFrame` takes frames as `DecodeVideoFrame` hands them out -
//! NV12 or I420 - so a film decoded is written again without a
//! conversion; `WriteVideoPicture` takes a picture of red, green and
//! blue - a screen's, a drawing's - and converts it. `CloseVideoWriter`
//! codes what the encoder held back and finishes the file. Each frame's
//! time is counted from the rate, or taken from the frame
//! (`VCA_FrameTimes`). A film written with sound (SINCE 1.16) is opened
//! with its rate (`VCA_SoundRate`) and channels, and `WriteVideoSound`
//! takes the samples as `DecodeVideoSound` hands them out: they are coded
//! by audiocodec.library - AAC or Opus - into a second track, and the two
//! tracks' packets go into the file by when each is decoded, so a player
//! reading it front to back finds the sound beside the pictures of the
//! same moment.
//!
//! **A live source** (SINCE 1.21) - a screen recorded only when
//! something changed - is written with `VCA_FrameTimes`: the encoder is
//! told the pictures come at times of their own, at most the rate a
//! second, spends a bit rate by the time between them and puts a key
//! picture once a key interval's time has passed, however few pictures
//! came. Its pictures, their format named at the open
//! (`VCA_PictureFormat`), go as they are to an encoder that converts them
//! itself - a chip's -, sparing the processor the conversion. A picture
//! smaller than the film - a window of an odd size - fills its top left,
//! its last column and row repeated to the film's edges.

const utility = @import("../utility/utility.zig");
const rtg = @import("../rtg/rtg.zig");

pub const VIDEOCODECNAME = "videocodec.library";

/// A film being played: the library's own, opened by OpenVideoStream and
/// given back with CloseVideoStream.
pub const VideoStream = opaque {};

// --- the codecs -------------------------------------------------------------------

/// Not a codec the library knows, or no pictures.
pub const VCODEC_UNKNOWN: u32 = 0;
/// H.264 (AVC) and H.265 (HEVC): chip.vcodec, the chip's decoder through
/// video.resource; h264.vcodec and hevc.vcodec in software, for what
/// the chip refuses and where there is none.
pub const VCODEC_H264: u32 = 1;
pub const VCODEC_H265: u32 = 2;
/// Motion JPEG - each frame a JPEG picture whole - decoded in software
/// by mjpeg.vcodec: baseline pictures, grey or with their colour at full
/// size or halved.
pub const VCODEC_MJPEG: u32 = 3;
/// MPEG-4 Part 2 video: known, and nothing decodes it.
pub const VCODEC_MPEG4V: u32 = 4;
/// VP8 (SINCE 1.5): vp8.vcodec, in software.
pub const VCODEC_VP8: u32 = 5;
/// VP9 (SINCE 1.5): vp9.vcodec, in software.
pub const VCODEC_VP9: u32 = 6;
/// AV1 (SINCE 1.5): av1.vcodec, in software.
pub const VCODEC_AV1: u32 = 7;

/// How many bytes `IdentifyVideo` is best given: an MP4 says what its
/// pictures are in its index, which is often within them, at the front;
/// a Matroska file in its tracks, which are.
pub const VIDEO_IDENTIFY_BYTES: u32 = 64 * 1024;

/// How many frames a program may hold at once, handed out and not yet
/// released: one on the screen, one waiting its turn, one more.
pub const VIDEO_HELD_FRAMES: u32 = 3;

// --- OpenVideoStream's tags -------------------------------------------------------

pub const VCA_Dummy = utility.TAG_USER + 0x60D00;
/// `[*:0]const u8`: a file to open and read; closed with the stream.
pub const VCA_Name = VCA_Dummy + 0x01;
/// `*FileHandle`: a file the program has open, read from where it is. Not
/// closed with the stream.
pub const VCA_FileHandle = VCA_Dummy + 0x02;
/// `ReadFn`: a function of the program's that hands the bytes over, for
/// a film that is not a file. Such a film is read once, front to back:
/// it cannot seek, its index must come before its packets, and only its
/// pictures are decoded - its sound lies among them and is passed by.
pub const VCA_ReadFunc = VCA_Dummy + 0x03;
/// What `VCA_ReadFunc` is given each time.
pub const VCA_ReadData = VCA_Dummy + 0x04;
/// Bool: the sound track is opened too, for `DecodeVideoSound`. TRUE by
/// default; FALSE for the pictures alone.
pub const VCA_Sound = VCA_Dummy + 0x05;
/// `u32`: the sound track to play, numbered as media.library's
/// `GetMediaTrack` numbers the film's tracks - by default the one the
/// film marks to be played. One that is not sound, or that nothing here
/// decodes, leaves the film without sound (SINCE 1.3).
pub const VCA_SoundTrack = VCA_Dummy + 0x06;
/// `u32`: the subtitles `GetVideoSubtitle` hands out - a text track,
/// numbered so - or `VIDEO_NO_TRACK` for none. By default the track the
/// film marks to be shown (media.library's `MDA_Subtitles`), else none
/// (SINCE 1.3).
pub const VCA_Subtitles = VCA_Dummy + 0x07;
/// `u32`: how many frames are decoded ahead, up to `VIDEO_MOST_AHEAD`
/// (SINCE 1.14). A process of the library's decodes the pictures into a
/// queue that long, and DecodeVideoFrame takes the next frame from it,
/// waiting only while it is empty. The decoder lends a frame for each
/// place in the queue on top of the program's `VIDEO_HELD_FRAMES`. 0 by
/// default: the pictures are decoded on the task that asks. Not for a
/// film read through `VCA_ReadFunc`, whose function is called on the
/// program's task.
pub const VCA_DecodeAhead = VCA_Dummy + 0x08;

/// `[*]const u8`: the film's bytes in memory, `VCA_MemorySize` of them -
/// a film a page fetched (SINCE 1.18). They are read where they lie, as a
/// file is (media.library 1.14's `MDA_Memory`): the film can seek, its
/// sound is decoded, its subtitles are read and its pictures may be
/// decoded ahead - none of which a film through `VCA_ReadFunc` has. The
/// bytes stay the program's and are not copied: they must stay where
/// they are, unchanged, until the stream is closed. With a media.library
/// older than 1.14 the film does not open (VCERR_OPEN).
pub const VCA_Memory = VCA_Dummy + 0x09;
/// `usize`: how many bytes `VCA_Memory` has (SINCE 1.18).
pub const VCA_MemorySize = VCA_Dummy + 0x0A;

/// The most frames `VCA_DecodeAhead` decodes ahead.
pub const VIDEO_MOST_AHEAD: u32 = 4;

// --- OpenVideoWriter's tags (SINCE 1.15) ------------------------------------------
// Where the film goes is `VCA_Name` - a file made, closed with the
// writer - or `VCA_FileHandle` - a file the program has open, written from
// where it is and left open - or media.library's `MDA_WriteFunc` with
// `MDA_WriteData`. media.library's `MDA_Kind` (MEDIA_MP4 by default;
// MEDIA_MKV, or MEDIA_WEBM for a WebM of AV1 and Opus) and its tags of
// the file - `MDA_Title` to `MDA_Tracks`, the texts and numbers
// themselves - are handed on to `OpenMediaWriter` as they are.

/// `u32`: the pictures' codec, VCODEC_*; VCODEC_H264 by default.
pub const VCA_Codec = VCA_Dummy + 0x20;
/// `u32`: the pictures' size in pixels, each even. Both must be given.
pub const VCA_Width = VCA_Dummy + 0x21;
pub const VCA_Height = VCA_Dummy + 0x22;
/// `u32`: pictures a second, as `VCA_RateNum` / `VCA_RateDen`: 25 / 1 by
/// default; 30000 / 1001 for NTSC's.
pub const VCA_RateNum = VCA_Dummy + 0x23;
pub const VCA_RateDen = VCA_Dummy + 0x24;
/// `u32`: how fine the pictures are coded - `VCA_BitRate` where it is
/// given, else `VCA_Quality`, else `VCA_QP`. `VCA_BitRate`: bits a second
/// on average, the decoder's buffer
/// `VCA_BufferBits` (a second's worth by default), for a film of a size
/// known beforehand. `VCA_Quality`: 1 to 100, 100 the best. `VCA_QP`: the
/// codec's quantiser itself, for H.264 0 to 51, lower the finer. None of
/// them: QP 23.
pub const VCA_BitRate = VCA_Dummy + 0x25;
pub const VCA_BufferBits = VCA_Dummy + 0x26;
pub const VCA_Quality = VCA_Dummy + 0x27;
pub const VCA_QP = VCA_Dummy + 0x28;
/// `u32`: a key picture - one a player can start at, or seek to - every
/// so many pictures at most; 0, the default, for the encoder's choice.
pub const VCA_KeyInterval = VCA_Dummy + 0x29;
/// `u32`: `vcodec.VENC_PRESET_*`, from the fastest to the slowest, which
/// makes the smallest film for its quality; VENC_PRESET_MEDIUM by
/// default.
pub const VCA_Preset = VCA_Dummy + 0x2A;
/// `u32`: the profile and the level the stream keeps to, as the codec
/// numbers them (H.264: 66, 77, 100; 31, 40); 0, the default, for the
/// encoder's choice.
pub const VCA_Profile = VCA_Dummy + 0x2B;
pub const VCA_Level = VCA_Dummy + 0x2C;
/// `u32`: the cores the encoder may use; 0, the default, for all.
pub const VCA_Cores = VCA_Dummy + 0x2D;
/// Bool: each frame's `time` is when it is shown - a film converted, a
/// recording at the pace things happened - counted from the first
/// frame's. FALSE by default: frame n is shown at n pictures of the rate,
/// and the frames' `time` is not read. With it the encoder is told the
/// frames come at times of their own, at most the rate a second (SINCE
/// 1.21): under a bit rate a picture spends what the time since the one
/// before brought, a still stretch's bits held by the decoder's buffer
/// and not owed after it, and a key picture comes once
/// `VCA_KeyInterval` pictures' time at the rate has passed.
pub const VCA_FrameTimes = VCA_Dummy + 0x2E;
/// `u32`: what the frames' numbers mean, as `rtg.RtgYuv` says it - its
/// matrix (`RTGYUV_BT601`, `RTGYUV_BT709`, `RTGYUV_BT2020`), range
/// (`RTGYUV_LIMITED`, `RTGYUV_FULL`), primaries and curve. Written into
/// the stream, so a player shows the colours right; by default BT.709 at
/// 720 rows and more, BT.601 below, video's range, the curve of a
/// television. A picture `WriteVideoPicture` is given is converted by
/// them.
pub const VCA_Matrix = VCA_Dummy + 0x2F;
pub const VCA_Range = VCA_Dummy + 0x30;
pub const VCA_Primaries = VCA_Dummy + 0x31;
pub const VCA_Transfer = VCA_Dummy + 0x32;
/// `u32`: the sound's frames a second (SINCE 1.16). Given, the film has
/// sound: a second track, whose samples `WriteVideoSound` takes at this
/// rate; without it the film is pictures alone.
pub const VCA_SoundRate = VCA_Dummy + 0x33;
/// `u32`: the sound's channels, 1 or 2; 2 by default (SINCE 1.16).
pub const VCA_SoundChannels = VCA_Dummy + 0x34;
/// `u32`: the codec the sound is coded in, audiocodec.library's
/// `ACODEC_*`: `ACODEC_AAC`, the default, or `ACODEC_OPUS` (from
/// audiocodec.library 1.21) - the default in a WebM (`MDA_Kind`
/// MEDIA_WEBM, SINCE 1.20) (SINCE 1.16).
pub const VCA_SoundCodec = VCA_Dummy + 0x35;
/// `u32`: the bits a second the sound is coded in, on average; 0, the
/// default, for the encoder's choice - AAC's 64000 a channel (SINCE
/// 1.16).
pub const VCA_SoundBitRate = VCA_Dummy + 0x36;
/// `u32`: the `rtg.PixelFormat` of every picture `WriteVideoPicture` will
/// be given - `bgra32`, a screen's, or `rgba32` - (SINCE 1.21). An
/// encoder that converts such pictures to the stream's colours itself -
/// the AMD chip's, for a film of BT.709 - is then handed them as they
/// are, and the processor converts nothing; where the encoder takes them
/// so (`VideoWriterInfo.unconverted` counts them), a picture of another
/// format is refused. Without it, or where the encoder does not, every
/// picture is converted.
pub const VCA_PictureFormat = VCA_Dummy + 0x37;

/// No track: `VCA_Subtitles` and `SelectVideoTrack` for subtitles off.
pub const VIDEO_NO_TRACK: u32 = 0xFFFF_FFFF;

/// Up to `length` bytes into `buffer`: how many it put there, 0 at the
/// end, below 0 when it cannot read. Fewer than asked are fine. As
/// media.library's.
pub const ReadFn = *const fn (data: ?*anyopaque, buffer: [*]u8, length: u32) callconv(.c) i32;

// --- what a film is ---------------------------------------------------------------

/// What GetVideoStreamInfo fills in.
pub const VideoStreamInfo = extern struct {
    /// The pictures: VCODEC_*, their size in pixels as shown - cropped
    /// as the stream says and, since 1.22, as the container says -, how
    /// many a second as `rate_num` / `rate_den` (both 0 when the film
    /// does not say).
    codec: u32 = VCODEC_UNKNOWN,
    width: u32 = 0,
    height: u32 = 0,
    rate_num: u32 = 0,
    rate_den: u32 = 0,
    /// How long it lasts, in microseconds; 0 when not known.
    duration: u64 align(4) = 0,
    /// How many pictures it has; 0 when not known.
    frames: u32 = 0,
    /// Whether SeekVideo can move it: a file, or bytes in memory (SINCE
    /// 1.18), read where they lie.
    seekable: u32 = 0,
    /// The sound: audiocodec's ACODEC_* - ACODEC_UNKNOWN (0) when the
    /// film has none, it was not asked for, or nothing decodes it - its
    /// frames a second and its channels, as DecodeVideoSound hands it out.
    sound_codec: u32 = 0,
    sound_rate: u32 = 0,
    sound_channels: u32 = 0,
    /// What its tags name it, NUL-terminated, cut at 63 characters; empty
    /// when it has none.
    title: [64]u8 = @splat(0),
};

/// A frame DecodeVideoFrame handed out.
pub const VideoFrame = extern struct {
    /// Its planes, their pitches, their layout and how their numbers
    /// stand for colours: for graphics' WriteYUVPixelArray and
    /// ScaleYUVPixelArray as it is, and for rtg's ShowVideoFrame - since
    /// 1.1 every frame is where a display's video layer reads it, with
    /// nothing of it left in the caches. The decoder's memory, lent until
    /// ReleaseVideoFrame.
    picture: rtg.RtgYuv = .{ .y = undefined, .cb = undefined, .y_pitch = 0, .c_pitch = 0 },
    /// The picture as it is shown, in pixels: since 1.22 the container's
    /// crop taken off too, the planes starting where the part shown does.
    width: u32 = 0,
    height: u32 = 0,
    /// When it is due, in microseconds from the start of what the film
    /// presents.
    time: i64 align(4) = 0,
    /// Its place among the frames handed out since the stream was opened
    /// or last moved, from 0.
    number: u32 = 0,
    /// The library's, for ReleaseVideoFrame.
    private: [3]u32 = @splat(0),
};

// --- the tracks and the subtitles (SINCE 1.3) ------------------------------------

/// What `GetVideoTrack` says of a track: something here decodes it - the
/// chip or the library its pictures, audiocodec.library its sound, the
/// library its subtitles - and it is the one being played or shown.
pub const VTRK_DECODED: u32 = 1 << 0;
pub const VTRK_CHOSEN: u32 = 1 << 1;

/// What a `VideoSubtitle` holds: lines of text, or a picture - and the
/// text is in italics.
pub const VSUB_TEXT: u32 = 1 << 0;
pub const VSUB_BITMAP: u32 = 1 << 1;
pub const VSUB_ITALIC: u32 = 1 << 2;

/// What GetVideoSubtitle fills in: the subtitle shown at a time.
pub const VideoSubtitle = extern struct {
    /// VSUB_TEXT or VSUB_BITMAP, and VSUB_ITALIC.
    flags: u32 = 0,
    /// When it is shown from, and up to, in microseconds as frames' times
    /// are: while both are the same, so is what it shows. `end` is
    /// `maxInt(i64)` while the track has not said - a picture shows until
    /// the next.
    start: i64 align(4) = 0,
    end: i64 align(4) = 0,
    /// The text: UTF-8, NUL-terminated, its lines apart by `\n`; the
    /// codes of SubStation Alpha and SubRip's tags taken out.
    text: ?[*:0]const u8 = null,
    /// The picture: `width` by `height` pixels, each a `u32` 0xAARRGGBB,
    /// row after row - its alpha 0 where nothing is drawn - to be laid at
    /// (`x`, `y`) of the frame, in the picture's pixels.
    pixels: ?[*]const u32 = null,
    x: u32 = 0,
    y: u32 = 0,
    width: u32 = 0,
    height: u32 = 0,
    /// The library's.
    private: [2]u32 = @splat(0),
};

// --- the decoder (SINCE 1.13) -----------------------------------------------------

/// What GetVideoDecoder fills in: the codec module that decodes a film's
/// pictures.
pub const VideoDecoderInfo = extern struct {
    /// Its kind, as its tag says (`sdk.vcodec`): VCMOD_CHIP - the
    /// machine's video decoder - or VCMOD_SOFTWARE - the processor; 0
    /// while no module decodes the pictures.
    kind: u32 = 0,
    /// Its version and revision.
    version: u32 = 0,
    revision: u32 = 0,
    /// Its file in LIBS:codecs/, NUL-terminated: "chip.vcodec".
    name: [32]u8 = @splat(0),
};

// --- the writer (SINCE 1.15) -----------------------------------------------------

/// A film being written: the library's own, made by OpenVideoWriter and
/// finished with CloseVideoWriter.
pub const VideoWriter = opaque {};

/// What GetVideoWriterInfo fills in: what encodes, and what was written.
pub const VideoWriterInfo = extern struct {
    /// The codec module that encodes, as `VideoDecoderInfo` names one:
    /// its kind (`vcodec.VCMOD_CHIP` or `VCMOD_SOFTWARE`), version,
    /// revision and its file in LIBS:codecs/.
    kind: u32 = 0,
    version: u32 = 0,
    revision: u32 = 0,
    name: [32]u8 = @splat(0),
    /// The stream: its codec (VCODEC_*), and its profile and level as the
    /// codec numbers them.
    codec: u32 = VCODEC_UNKNOWN,
    profile: u32 = 0,
    level: u32 = 0,
    /// Frames handed in, packets written, the key pictures among them,
    /// and the packets' bytes - the pictures' share of the file.
    frames: u32 = 0,
    packets: u32 = 0,
    keys: u32 = 0,
    bytes: u64 align(4) = 0,
    /// The sound (SINCE 1.16): its codec, audiocodec.library's
    /// `ACODEC_*` - 0 for a film of pictures alone - its frames a second
    /// as they are handed in (`VCA_SoundRate`, which the encoder may
    /// convert to a rate it codes at; SINCE 1.19), its channels and the
    /// bits a second it is coded in.
    sound_codec: u32 = 0,
    sound_rate: u32 = 0,
    sound_channels: u32 = 0,
    sound_bitrate: u32 = 0,
    /// The sound's frames handed in, its packets written and their bytes.
    sound_frames: u64 align(4) = 0,
    sound_packets: u32 = 0,
    sound_bytes: u64 align(4) = 0,
    /// The pictures of red, green and blue the encoder was handed as they
    /// were (`VCA_PictureFormat`, SINCE 1.21) - of `frames`; the others
    /// were converted here.
    unconverted: u32 = 0,
};

// --- errors -----------------------------------------------------------------------

pub const VCERR_OK: i32 = 0;
/// No memory for the stream, its decoder or its frames.
pub const VCERR_NOMEMORY: i32 = -1;
/// The file could not be opened, or no source was given; media.library
/// could not be opened.
pub const VCERR_OPEN: i32 = -2;
/// Not a container media.library knows, or one with no pictures.
pub const VCERR_UNKNOWN: i32 = -3;
/// A container it knows, in a form it does not read - an MP4 in
/// fragments, one whose index lies behind its packets read through a
/// function - or pictures the decoder does not take: 10-bit H.264, too large,
/// a JPEG that is progressive or sampled another way. SelectVideoTrack of
/// a track of pictures (SINCE 1.3).
pub const VCERR_UNSUPPORTED: i32 = -4;
/// The source would not give its bytes.
pub const VCERR_READ: i32 = -5;
/// The bytes are not what their kind says they should be, or the decoder
/// stopped on a picture. DecodeVideoFrame can be called again: it goes
/// on with the next.
pub const VCERR_CORRUPT: i32 = -6;
/// SeekVideo - or SelectVideoTrack (SINCE 1.3) - on a film read through
/// VCA_ReadFunc.
pub const VCERR_NOSEEK: i32 = -7;
/// DecodeVideoFrame: every frame has been handed out. GetVideoTrack and
/// SelectVideoTrack: past the last track; GetVideoSubtitle: nothing shows
/// (SINCE 1.3). WriteVideoSound: samples after the sound's end (SINCE
/// 1.16).
pub const VCERR_END: i32 = -8;
/// Nothing here decodes the pictures' codec - no module in LIBS:codecs/
/// opens a decoder for it: MPEG-4 Part 2, a codec unknown, one whose
/// module is not on the disk - or the
/// codec of the track SelectVideoTrack is given (SINCE 1.3).
pub const VCERR_NOCODEC: i32 = -9;
/// The decoder is busy: as many are open as the chip runs
/// (OpenVideoStream), or VIDEO_HELD_FRAMES frames are held and none was
/// given back (DecodeVideoFrame).
pub const VCERR_BUSY: i32 = -10;
/// DecodeVideoSound on a stream without sound; SelectVideoTrack of sound
/// on one opened without it (SINCE 1.3); WriteVideoSound on a writer
/// opened without `VCA_SoundRate` (SINCE 1.16).
pub const VCERR_NOSOUND: i32 = -11;
/// A codec module's decoder wants a packet before it hands out another
/// frame (ReceiveVCodecFrame). Never a program's (SINCE 1.4).
pub const VCERR_NEED_DATA: i32 = -12;
/// A codec module's decoder has no room for the packet yet: a frame is
/// to be taken first, and the packet sent again (SendVCodecPacket); an
/// encoder has a packet waiting to be taken before the next frame
/// (SendVEncoderFrame, SINCE 1.15). Never a program's (SINCE 1.4).
pub const VCERR_FULL: i32 = -13;
/// The film being written could not be written: the disk is full, or
/// the file went away (SINCE 1.15).
pub const VCERR_WRITE: i32 = -14;
