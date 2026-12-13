// SPDX-License-Identifier: MIT
//! A stream opened: the film media.library has open, its picture track
//! and the decoder for it, the frames lent out, and the sound - an
//! audiocodec.library stream on the same file.
//!
//! **The pictures** are decoded by a codec module from LIBS:codecs/
//! (`codec/`: the chip's, chip.vcodec, or software), which is sent the
//! track's packets read through `nextPacket` - which hands out first the
//! packet a seek read to find where it landed. A frame lent out has a slot
//! of the decoder's - the `VIDEO_HELD_FRAMES`, and one for each frame
//! decoded ahead; its number is in the frame's `private`, which
//! ReleaseVideoFrame reads back.
//!
//! **The container's crop** (SINCE 1.22: media.library's
//! `MediaTrack.crop_left` ..., a Matroska file's PixelCrop, an MP4's
//! clean aperture) is taken off each frame handed out (`cropFrame`) and
//! off the size the stream says it has: a film whose stream is coded
//! larger than its pictures - AV1 from an AMD graphics device's encoder,
//! 64 columns at a time - is shown at its own size.
//!
//! **Decoded ahead** (SINCE 1.14, `VCA_DecodeAhead`), the pictures are
//! decoded by a process of the library's into a queue (`ahead/`), and
//! DecodeVideoFrame takes them from it; the caller still holds no more
//! than VIDEO_HELD_FRAMES of them.
//!
//! **The sound** is decoded by whichever task calls DecodeVideoSound
//! while the pictures are decoded by another; `sound_lock` keeps a seek
//! from moving the sound while a piece of it is being decoded.
//!
//! **The subtitles** (SINCE 1.3) are read by a reader of their own
//! (`subtitle/`), on a process, once a text track is chosen.
//!
//! The stream is one allocation, cleared; the decoder's memory is its
//! module's, given back with it.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const ac = sdk.audiocodec;
const vc = sdk.videocodec;
const rtg = sdk.rtg;
const ExecBase = sdk.interface.exec.ExecBase;
const MediaBase = sdk.interface.media.MediaBase;
const AudioCodecBase = sdk.interface.audiocodec.AudioCodecBase;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _codec = @import("../codec/_codec.zig");
const subtitle = @import("../subtitle/_subtitle.zig");
const _ahead = @import("../ahead/_ahead.zig");
const vcodec = sdk.vcodec;

pub const held_frames = vc.VIDEO_HELD_FRAMES;
/// The most slots a stream has: the caller's frames and those decoded
/// ahead, each lent by the decoder at once.
pub const most_slots = held_frames + vc.VIDEO_MOST_AHEAD;

comptime {
    if (most_slots > vcodec.VCODEC_MOST_HELD) @compileError("a decoder lends no more than VCODEC_MOST_HELD frames");
}

/// What a frame's `private[1]` holds, so a frame that is not one of the
/// stream's is passed by.
pub const frame_mark: u32 = 0x5644_4652; // "VDFR"

pub const Stream = struct {
    base: *VideoCodecBase,
    sys: *ExecBase,
    media_lib: *exec.Library,
    mb: *MediaBase,
    file: *media.MediaFile,
    file_info: media.MediaInfo,
    /// The picture track: its number, what it is, its codec (VCODEC_*).
    track: u32,
    picture: media.MediaTrack,
    codec: u32,
    decoder: _codec.Decoder,
    /// A packet read and not yet decoded: the key packet a seek read.
    peeked: bool,
    packet: media.MediaPacket,
    /// Frames due before it are passed over: 0 from the start - a film's
    /// pictures before what it presents - and the key frame's time after
    /// a seek.
    shown_from: i64,
    /// Frames handed out since the stream was opened or moved.
    number: u32,
    /// How many slots the decoder lends: VIDEO_HELD_FRAMES, and as many
    /// more as are decoded ahead.
    slots: u32,
    /// Which slots hold a frame the caller holds.
    held: [most_slots]bool,
    /// The pictures decoded ahead by a process; null when they are
    /// decoded on the caller's task.
    ahead: ?*_ahead.Ahead,
    /// The sound, when there is one: audiocodec.library opened for it,
    /// the stream on the file's sound track, and what it is.
    sound_lib: ?*exec.Library,
    acb: ?*AudioCodecBase,
    sound: ?*ac.AudioStream,
    sound_info: ac.AudioStreamInfo,
    sound_lock: exec.SignalSemaphore,
    /// Which kinds of sound the library said this machine decodes, a bit
    /// per ACODEC_* (audiocodec.library's ACA_Codecs), and whether it
    /// said: asked once as the film was opened, since the answer is the
    /// disk's and does not change under a film. A library older than 1.12
    /// cannot say, and then `soundDecodes` goes by its version instead.
    sound_kinds: u32,
    sound_kinds_known: bool,
    /// The tracks chosen: the sound's, the subtitles' - VIDEO_NO_TRACK for
    /// none - and the reader of the subtitles, once there have been any.
    sound_track: u32,
    sub_track: u32,
    subtitles: ?*subtitle.Reader,
};

/// What the container said the pictures' numbers mean, put over what
/// the decoder read from the stream itself. Where the container says
/// nothing - which is most files - what the decoder said stands; where
/// both speak it is the container that is taken, since it is the later
/// word: a remux has been seen to clear a stream's primaries while the
/// file's own element kept them. VP8 and VP9 say nothing in the stream
/// at all, so for a WebM of high dynamic range this is the whole of it.
///
/// INPUTS:
/// - `base` - the library, whose rtg.library turns the container's
///   numbers into a picture's; without one they are left unsaid.
/// - `track` - the track, as the container described it.
/// - `picture` - the picture a decoder filled in.
pub fn tellColours(base: *VideoCodecBase, track: *const media.MediaTrack, picture: *rtg.RtgYuv) void {
    if (base.rtg_base) |rtg_lib| {
        const matrix = rtg_lib.RtgCicp(rtg.RTGCICP_MATRIX, track.matrix);
        if (matrix >= 0) picture.matrix = @intCast(matrix);
        const transfer = rtg_lib.RtgCicp(rtg.RTGCICP_TRANSFER, track.transfer);
        if (transfer >= 0) picture.transfer = @intCast(transfer);
        const primaries = rtg_lib.RtgCicp(rtg.RTGCICP_PRIMARIES, track.primaries);
        if (primaries >= 0) picture.primaries = @intCast(primaries);
    }
    if (track.range != 0) picture.range = if (track.range == 2) rtg.RTGYUV_FULL else rtg.RTGYUV_LIMITED;
    if (track.peak != 0) picture.peak = track.peak;
}

/// The size of the track's pictures as the stream codes them: the
/// container's crop put back on the size it shows.
pub fn storedSize(track: *const media.MediaTrack) [2]u32 {
    return .{ track.width + track.crop_left + track.crop_right, track.height + track.crop_top + track.crop_bottom };
}

/// The size `width` x `height` - a frame's as the decoder made it - with
/// the container's crop taken off, where it leaves a picture to show; a
/// crop at the left or the top whole pairs of pixels, as far as 4:2:0's
/// colour lets a picture start, the pixel left over shown.
pub fn shownSize(track: *const media.MediaTrack, width: u32, height: u32) [2]u32 {
    const left = track.crop_left & ~@as(u32, 1);
    const top = track.crop_top & ~@as(u32, 1);
    const across = left + track.crop_right;
    const down = top + track.crop_bottom;
    if (across >= width or down >= height) return .{ width, height };
    return .{ width - across, height - down };
}

/// A frame as the decoder made it cropped as the container says: its
/// size the part shown (`shownSize`), its planes starting at that part's
/// top left. A frame the crop leaves nothing of is left whole.
///
/// INPUTS:
/// - `track` - the track, as the container described it.
/// - `frame` - the frame, its planes the decoder's.
pub fn cropFrame(track: *const media.MediaTrack, frame: *vc.VideoFrame) void {
    const shown = shownSize(track, frame.width, frame.height);
    if (shown[0] == frame.width and shown[1] == frame.height) return;
    frame.width = shown[0];
    frame.height = shown[1];
    const left: usize = track.crop_left & ~@as(u32, 1);
    const top: usize = track.crop_top & ~@as(u32, 1);
    if (left == 0 and top == 0) return;
    const picture = &frame.picture;
    const sample: usize = if (picture.depth > 8) 2 else 1;
    picture.y += top * picture.y_pitch + left * sample;
    // The colour at half the size each way: a pair of samples for each
    // two pixels across in NV12, a sample in each of I420's two planes.
    const colour_at = top / 2 * picture.c_pitch + left / 2 * sample;
    if (picture.layout == rtg.RTGYUV_NV12) {
        picture.cb += colour_at + left / 2 * sample;
    } else {
        picture.cb += colour_at;
        if (picture.cr) |cr| picture.cr = cr + colour_at;
    }
}

pub fn of(stream: *vc.VideoStream) *Stream {
    return @ptrCast(@alignCast(stream));
}

pub fn publicOf(s: *Stream) *vc.VideoStream {
    return @ptrCast(s);
}

/// The track's next packet: the one a seek read first, if there is one.
/// 0, or an MERR_*.
pub fn nextPacket(s: *Stream, packet: *media.MediaPacket) i32 {
    if (s.peeked) {
        s.peeked = false;
        packet.* = s.packet;
        return media.MERR_OK;
    }
    return s.mb.ReadMediaPacket(s.file, s.track, packet);
}

/// A slot no frame lent out holds, for a frame decoded on the caller's
/// task.
pub fn freeSlot(s: *const Stream) ?u32 {
    for (s.held[0..s.slots], 0..) |taken, slot| {
        if (!taken) return @intCast(slot);
    }
    return null;
}

/// How many frames the caller holds.
pub fn heldCount(s: *const Stream) u32 {
    var count: u32 = 0;
    for (s.held[0..s.slots]) |taken| count += @intFromBool(taken);
    return count;
}

/// The slot a frame was handed out in; null for one that is not the
/// stream's, or was given back.
pub fn slotOf(s: *const Stream, frame: *const vc.VideoFrame) ?u32 {
    if (frame.private[1] != frame_mark) return null;
    const slot = frame.private[0];
    if (slot == 0 or slot > s.slots or !s.held[slot - 1]) return null;
    return slot - 1;
}

/// A media.library error as the library's.
pub fn fromMedia(code: i32) i32 {
    return switch (code) {
        media.MERR_OK => vc.VCERR_OK,
        media.MERR_NOMEMORY => vc.VCERR_NOMEMORY,
        media.MERR_OPEN => vc.VCERR_OPEN,
        media.MERR_UNKNOWN, media.MERR_NOTRACK => vc.VCERR_UNKNOWN,
        media.MERR_UNSUPPORTED => vc.VCERR_UNSUPPORTED,
        media.MERR_READ => vc.VCERR_READ,
        media.MERR_NOSEEK => vc.VCERR_NOSEEK,
        media.MERR_END => vc.VCERR_END,
        else => vc.VCERR_CORRUPT,
    };
}

/// The pictures' codec, by the container's.
pub fn codecOf(codec: u32) u32 {
    return switch (codec) {
        media.MCODEC_H264 => vc.VCODEC_H264,
        media.MCODEC_H265 => vc.VCODEC_H265,
        media.MCODEC_MJPEG => vc.VCODEC_MJPEG,
        media.MCODEC_MPEG4V => vc.VCODEC_MPEG4V,
        media.MCODEC_VP8 => vc.VCODEC_VP8,
        media.MCODEC_VP9 => vc.VCODEC_VP9,
        media.MCODEC_AV1 => vc.VCODEC_AV1,
        else => vc.VCODEC_UNKNOWN,
    };
}

/// Whether something here decodes track `number`: the pictures being
/// decoded; sound audiocodec.library's version takes, when the stream has
/// it; subtitles of a kind the reader knows, from a file.
pub fn decodes(s: *const Stream, number: u32, track: *const media.MediaTrack) bool {
    return switch (track.kind) {
        media.MTRACK_VIDEO => number == s.track,
        media.MTRACK_AUDIO => soundDecodes(s, track.codec),
        media.MTRACK_TEXT => s.file_info.seekable != 0 and switch (track.codec) {
            media.MCODEC_SRT, media.MCODEC_ASS, media.MCODEC_TEXT, media.MCODEC_PGS => true,
            else => false,
        },
        else => false,
    };
}

/// Whether the stream's audiocodec.library decodes `codec`.
///
/// Since audiocodec.library 1.12 the library itself says which kinds its
/// disk holds a module for (`ACA_Codecs`, asked as the film was opened),
/// which is the true answer: the large decoders are on the 64-bit disks
/// alone, so the same library decodes DTS on a VisionFive 2 and not on an
/// ESP32-P4.
///
/// An older library cannot be asked, and its version is taken instead:
/// AAC since 1.6, MP3, FLAC and Vorbis since 1.7, AC-3 and E-AC-3 since
/// 1.8, Opus since 1.9, DTS since 1.11. That is a guess about a disk from
/// a version number, and a codec the library gains has to be added here
/// or a track of it is listed as decoded by nothing (GetVideoTrack's
/// VTRK_DECODED) and SelectVideoTrack refuses it, although opening it
/// would have played - openSound asks the library and does not come
/// through here.
fn soundDecodes(s: *const Stream, codec: u32) bool {
    const lib = s.sound_lib orelse return false;
    if (s.sound_kinds_known) {
        const kind = soundKindOf(codec) orelse return false;
        return s.sound_kinds & (@as(u32, 1) << @intCast(kind)) != 0;
    }
    const since: u16 = switch (codec) {
        media.MCODEC_AAC => 6,
        media.MCODEC_MP3, media.MCODEC_FLAC, media.MCODEC_VORBIS => 7,
        media.MCODEC_AC3, media.MCODEC_EAC3 => 8,
        media.MCODEC_OPUS => 9,
        media.MCODEC_DTS => 11,
        else => return false,
    };
    return lib.version > 1 or lib.revision >= since;
}

/// A container's sound codec as audiocodec.library's kind (ACODEC_*);
/// null for one it has no kind for.
pub fn soundKindOf(codec: u32) ?u32 {
    return switch (codec) {
        media.MCODEC_AAC => ac.ACODEC_AAC,
        media.MCODEC_MP3 => ac.ACODEC_MP3,
        media.MCODEC_FLAC => ac.ACODEC_FLAC,
        media.MCODEC_VORBIS => ac.ACODEC_VORBIS,
        media.MCODEC_AC3 => ac.ACODEC_AC3,
        media.MCODEC_EAC3 => ac.ACODEC_EAC3,
        media.MCODEC_OPUS => ac.ACODEC_OPUS,
        media.MCODEC_DTS => ac.ACODEC_DTS,
        else => null,
    };
}

/// A reader of the subtitles on `track`, from `time`.
pub fn startSubtitles(s: *Stream, track: u32, time: i64, seek: bool) ?*subtitle.Reader {
    return subtitle.create(s.sys, s.base.dos_base, s.mb, s.file, &s.picture, track, time, seek);
}

/// Everything the stream holds given back: the process decoding ahead,
/// the subtitles' reader, the sound, the decoder with the frames still
/// lent, the film, the libraries, the stream.
pub fn destroy(s: *Stream) void {
    const sys = s.sys;
    if (s.ahead) |ahead| _ahead.destroy(ahead);
    if (s.subtitles) |reader| subtitle.destroy(reader);
    if (s.sound) |sound| s.acb.?.CloseAudioStream(sound);
    if (s.sound_lib) |lib| sys.CloseLibrary(lib);
    _codec.close(s);
    s.mb.CloseMedia(s.file);
    sys.CloseLibrary(s.media_lib);
    sys.FreeVec(s);
}
