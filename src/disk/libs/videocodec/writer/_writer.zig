// SPDX-License-Identifier: MIT
//! A film being written: what OpenVideoWriter makes - the encoder of its
//! pictures, a codec module's, and the container file media.library
//! writes - and what the writing calls share.
//!
//! **The encoder** is found as a film's decoder is (codec/_codec.zig):
//! the modules whose tag says they encode the codec, a chip's before
//! software, the first whose `OpenVEncoder` takes the size, the rate and
//! the settings. It is opened before the file, so a film nothing here
//! encodes leaves no file behind; its record for the container (an avcC)
//! and what its stream says of its colours describe the track the file
//! gets.
//!
//! **A frame** is given its time - counted from the rate, or its own
//! counted from the first frame's (`VCA_FrameTimes`) - and sent to the
//! encoder (`send`); then every packet the encoder has ready is taken
//! (`drain`) and put in line for the file (`put`). A frame the encoder
//! has no room for waits until its packets are taken. The encoder's own
//! packets come in the order they are decoded, each with its times, which
//! is how the file takes them. A picture of red, green and blue goes the
//! same way as it is (`sendPicture`) to an encoder that converts it
//! itself, where the film was opened with its format
//! (`VCA_PictureFormat`) and the encoder said it takes it so.
//!
//! **The sound** is a second track of the same file, opened with
//! `VCA_SoundRate`: audiocodec.library's encoder takes the samples
//! (`WriteVideoSound`), and its packets are put in line beside the
//! pictures'. Its first sample is heard when the first picture is shown,
//! so its packets' times - the priming before the first, below 0 - and
//! the pictures' count from the same moment.
//!
//! **In line**: each track's packets wait in a queue of their own, copied
//! - an encoder lends a packet only until its next call - and the file is
//! given the packet decoded first of the two queues' heads (`interleave`).
//! While one queue is empty its track may still bring a packet that
//! belongs before the other's, so the other waits - until its track has
//! ended, or it holds more than `hold_most_us` of its own (`runsAhead`):
//! then its head is written all the same. A second is more than any
//! encoder here keeps back - AAC's look-ahead is two packets, 43 ms at
//! 48 kHz - and more than a program feeding both by the clock hands of
//! one ahead of the other, yet it bounds what is held to a second of a
//! track: a megabyte of pictures at 8 Mbit/s. A program that hands in one
//! track far ahead of the other gets a file that is still right, whose
//! tracks are side by side to that second only. A film of pictures alone
//! holds nothing: with the other track ended and nothing waiting, a
//! packet goes to the file as it comes.
//!
//! **Errors**: a frame refused - another size, another layout, a time
//! that does not rise - is answered at its call and leaves the film as it
//! was. What breaks the film - the file that cannot be written, an
//! encoder that fails, no memory to hold a packet - is kept, answered by
//! every call after it and by CloseVideoWriter.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const rtg = sdk.rtg;
const ac = sdk.audiocodec;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const ExecBase = sdk.interface.exec.ExecBase;
const MediaBase = sdk.interface.media.MediaBase;
const AudioCodecBase = sdk.interface.audiocodec.AudioCodecBase;
const VCodecBase = sdk.interface.vcodec.VCodecBase;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _codec = @import("../codec/_codec.zig");
const _stream = @import("../stream/_stream.zig");

/// The most of its own decode time a track holds while it waits for the
/// other's packets: a second (the file header says why).
pub const hold_most_us: i64 = 1_000_000;

/// The lines: the pictures', the sound's.
pub const pictures_line = 0;
pub const sound_line = 1;

/// A packet waiting for its turn in the file: what WriteMediaPacket is
/// given, its bytes - a copy - right behind this.
const Held = struct {
    next: ?*Held = null,
    packet: media.MediaPacket,
};

/// A track's packets waiting, in the order they are decoded; and whether
/// the track has ended - no packet comes after these - which a film's
/// sound has from the start when there is none.
pub const Line = struct {
    first: ?*Held = null,
    last: ?*Held = null,
    ended: bool = false,
};

/// The film's sound: audiocodec.library, its encoder and what it says of
/// its packets, the track, and what was written.
pub const Sound = struct {
    lib: ?*exec.Library = null,
    acb: ?*AudioCodecBase = null,
    encoder: ?*ac.AudioEncoder = null,
    info: ac.AudioEncoderInfo = .{},
    /// The frames a second handed in (`VCA_SoundRate`); the encoder's
    /// `info.rate` is the one it codes at, the samples converted to it.
    rate: u32 = 0,
    track: u32 = 0,
    /// Frames handed in; packets written and their bytes.
    frames: u64 = 0,
    packets: u32 = 0,
    bytes: u64 = 0,
};

pub const Writer = struct {
    base: *VideoCodecBase,
    sys: *ExecBase,
    /// media.library, and the file it writes.
    media_lib: *exec.Library,
    mb: *MediaBase,
    file: *media.MediaWriter,
    track: u32 = 0,
    /// The module that encodes, its base and its encoder.
    module: _codec.Module,
    lib: *exec.Library,
    vb: *VCodecBase,
    encoder: *vcodec.VCodecEncoder,
    /// The film: its codec, size and rate; whether the frames' own times
    /// are taken.
    codec: u32,
    width: u32,
    height: u32,
    rate_num: u32,
    rate_den: u32,
    frame_times: bool,
    /// The encoder takes the pictures as surfaces of `picture_format`
    /// (`VEncInfo.pictures`), and is sent no frames of them.
    pictures: bool = false,
    picture_format: rtg.PixelFormat = .bgra32,
    /// What the numbers mean, as `rtg.RtgYuv` says it: what a picture of
    /// red, green and blue is converted by.
    matrix: u8,
    range: u8,
    /// The stream's profile and level, as its encoder says them.
    profile: u32 = 0,
    level: u32 = 0,
    /// The first frame's own time, and the last time a frame was given.
    first_time: i64 = 0,
    last_time: i64 = 0,
    /// Frames sent, packets written, key pictures among them, their bytes.
    frames: u32 = 0,
    packets: u32 = 0,
    keys: u32 = 0,
    bytes: u64 = 0,
    /// The pictures handed to the encoder as they were.
    unconverted: u32 = 0,
    /// What broke the film, answered from then on.
    broken: i32 = vc.VCERR_OK,
    /// The planes a picture of red, green and blue is converted into -
    /// NV12 -, or where the encoder takes the pictures as they are, the
    /// picture of the film's size one smaller is made into: made at the
    /// first that needs them.
    planes: ?[*]u8 = null,
    planes_size: usize = 0,
    /// The modules that encode the codec, in the order they are tried:
    /// OpenVideoWriter's while it finds the encoder.
    candidates: [_codec.max_modules]_codec.Module = @splat(.{}),
    /// The sound, where the film has it.
    sound: Sound = .{},
    /// The packets waiting for the file: the pictures', the sound's - a
    /// film of pictures alone has its sound ended from the start.
    lines: [2]Line = .{ .{}, .{ .ended = true } },
};

pub fn of(writer: *vc.VideoWriter) *Writer {
    return @ptrCast(@alignCast(writer));
}

/// `code` kept as what broke the film, unless something did before.
pub fn broke(film: *Writer, code: i32) i32 {
    if (film.broken == vc.VCERR_OK) film.broken = code;
    return code;
}

/// A frame given its time, sent to the encoder, and the packets it made
/// written: VCERR_OK, or why not.
pub fn send(film: *Writer, frame: *const vc.VideoFrame) i32 {
    if (film.broken != vc.VCERR_OK) return film.broken;
    if (frame.width != film.width or frame.height != film.height) return vc.VCERR_UNSUPPORTED;
    var given = frame.*;
    given.time = shownAt(film, frame.time) orelse return vc.VCERR_CORRUPT;
    while (true) {
        const sent = film.vb.SendVEncoderFrame(film.encoder, &given);
        if (sent == vc.VCERR_OK) break;
        const again = sendAgain(film, sent);
        if (again != vc.VCERR_OK) return again;
    }
    return taken(film, frame.time, given.time);
}

/// A picture of the film's size and `picture_format` handed to an
/// encoder that takes it as it is, given its time as `send` gives a
/// frame, and the packets it made written: VCERR_OK, or why not.
pub fn sendPicture(film: *Writer, picture: *const rtg.Surface, time: i64) i32 {
    if (film.broken != vc.VCERR_OK) return film.broken;
    const shown = shownAt(film, time) orelse return vc.VCERR_CORRUPT;
    while (true) {
        const sent = film.vb.SendVEncoderPicture(film.encoder, picture, shown);
        if (sent == vc.VCERR_OK) break;
        const again = sendAgain(film, sent);
        if (again != vc.VCERR_OK) return again;
    }
    film.unconverted += 1;
    return taken(film, time, shown);
}

/// When a frame handed in at `time` is shown, counted from the first
/// frame's - or n pictures of the rate without `VCA_FrameTimes` -, or
/// null for one that does not come after the last.
fn shownAt(film: *const Writer, time: i64) ?i64 {
    if (!film.frame_times) return frameTime(film.frames, film.rate_num, film.rate_den);
    const first = if (film.frames == 0) time else film.first_time;
    const shown = time - first;
    if (film.frames != 0 and shown <= film.last_time) return null;
    return shown;
}

/// What a frame the encoder did not take comes to: VCERR_OK to send it
/// again, the encoder's packets taken where it was full; VCERR_UNSUPPORTED
/// for one it does not take - the film as it was -; or what broke the
/// film.
fn sendAgain(film: *Writer, sent: i32) i32 {
    return switch (sent) {
        vc.VCERR_FULL => drain(film),
        vc.VCERR_UNSUPPORTED => sent,
        else => broke(film, sent),
    };
}

/// A frame handed in at `time` and shown at `shown` counted as taken,
/// and the packets it made written.
fn taken(film: *Writer, time: i64, shown: i64) i32 {
    if (film.frames == 0) film.first_time = time;
    film.last_time = shown;
    film.frames += 1;
    return drain(film);
}

/// The packets the encoder has ready put in line for the file: VCERR_OK,
/// or what broke the film.
pub fn drain(film: *Writer) i32 {
    var packet: media.MediaPacket = .{};
    while (true) {
        const got = film.vb.ReceiveVEncoderPacket(film.encoder, &packet);
        switch (got) {
            vc.VCERR_OK => {
                const put_in = put(film, pictures_line, &packet);
                if (put_in != vc.VCERR_OK) return put_in;
            },
            vc.VCERR_NEED_DATA, vc.VCERR_END => return vc.VCERR_OK,
            else => return broke(film, got),
        }
    }
}

/// The packets the sound's encoder has ready put in line for the file:
/// VCERR_OK, or what broke the film. After the end, every packet it had
/// left, and the sound's line ended.
pub fn drainSound(film: *Writer) i32 {
    const acb = film.sound.acb.?;
    const encoder = film.sound.encoder.?;
    var packet: media.MediaPacket = .{};
    while (true) {
        const got = acb.ReceiveAudioPacket(encoder, &packet);
        switch (got) {
            ac.ACERR_OK => {
                const put_in = put(film, sound_line, &packet);
                if (put_in != vc.VCERR_OK) return put_in;
            },
            ac.ACERR_NEED_DATA => return vc.VCERR_OK,
            ac.ACERR_END => {
                film.lines[sound_line].ended = true;
                return interleave(film);
            },
            else => return broke(film, fromAudio(got)),
        }
    }
}

/// The sound ended: the encoder told, and what it held back put in line.
/// VCERR_OK, or what broke the film.
pub fn endSound(film: *Writer) i32 {
    if (film.lines[sound_line].ended) return vc.VCERR_OK;
    _ = film.sound.acb.?.EncodeAudio(film.sound.encoder.?, null, 0);
    return drainSound(film);
}

/// A packet of `line`'s track put in line - written at once when nothing
/// can come before it - and what may go then written: VCERR_OK, or what
/// broke the film.
pub fn put(film: *Writer, line: usize, packet: *const media.MediaPacket) i32 {
    const other = &film.lines[1 - line];
    if (film.lines[line].first == null and other.first == null and other.ended) {
        return writeOne(film, line, packet);
    }
    const memory = film.sys.AllocVec(@sizeOf(Held) + packet.size, exec.MEMF_ANY) orelse return broke(film, vc.VCERR_NOMEMORY);
    const held: *Held = @ptrCast(@alignCast(memory));
    const bytes: [*]u8 = @as([*]u8, @ptrCast(memory)) + @sizeOf(Held);
    if (packet.size != 0) @memcpy(bytes[0..packet.size], packet.data.?[0..packet.size]);
    held.* = .{ .packet = packet.* };
    held.packet.data = bytes;
    const queue = &film.lines[line];
    if (queue.last) |last| last.next = held else queue.first = held;
    queue.last = held;
    return interleave(film);
}

/// The packets that may go written, the one decoded first first: until a
/// line is empty whose track may still bring one that belongs before the
/// other's - unless the other runs ahead. VCERR_OK, or what broke the
/// film.
pub fn interleave(film: *Writer) i32 {
    while (true) {
        const pictures = film.lines[pictures_line].first;
        const sound = film.lines[sound_line].first;
        var line: usize = undefined;
        if (pictures != null and sound != null) {
            // At the same time the pictures go first.
            line = if (sound.?.packet.dts < pictures.?.packet.dts) sound_line else pictures_line;
        } else if (pictures != null) {
            if (!film.lines[sound_line].ended and !runsAhead(&film.lines[pictures_line])) return vc.VCERR_OK;
            line = pictures_line;
        } else if (sound != null) {
            if (!film.lines[pictures_line].ended and !runsAhead(&film.lines[sound_line])) return vc.VCERR_OK;
            line = sound_line;
        } else {
            return vc.VCERR_OK;
        }
        const queue = &film.lines[line];
        const held = queue.first.?;
        queue.first = held.next;
        if (queue.first == null) queue.last = null;
        const wrote = writeOne(film, line, &held.packet);
        film.sys.FreeVec(held);
        if (wrote != vc.VCERR_OK) return wrote;
    }
}

/// Whether a line holds more than `hold_most_us` of its track.
fn runsAhead(queue: *const Line) bool {
    const first = queue.first orelse return false;
    return queue.last.?.packet.dts - first.packet.dts > hold_most_us;
}

/// A packet of `line`'s track written into the file, and counted:
/// VCERR_OK, or what broke the film.
fn writeOne(film: *Writer, line: usize, packet: *const media.MediaPacket) i32 {
    if (film.broken != vc.VCERR_OK) return film.broken;
    const track = if (line == pictures_line) film.track else film.sound.track;
    const wrote = film.mb.WriteMediaPacket(film.file, track, packet);
    if (wrote != media.MERR_OK) return broke(film, fromMedia(wrote));
    if (line == pictures_line) {
        film.packets += 1;
        film.bytes += packet.size;
        if (packet.flags & media.MPKT_KEY != 0) film.keys += 1;
    } else {
        film.sound.packets += 1;
        film.sound.bytes += packet.size;
    }
    return vc.VCERR_OK;
}

/// Both tracks ended and every packet waiting written, as long as the
/// file takes them: VCERR_OK, or what broke the film.
pub fn finish(film: *Writer) i32 {
    film.lines[pictures_line].ended = true;
    film.lines[sound_line].ended = true;
    return interleave(film);
}

/// What still waits given back, unwritten: a film that broke.
pub fn dropHeld(film: *Writer) void {
    for (&film.lines) |*queue| {
        while (queue.first) |held| {
            queue.first = held.next;
            film.sys.FreeVec(held);
        }
        queue.last = null;
    }
}

/// The sound's encoder and audiocodec.library given back.
pub fn closeSound(sys: *ExecBase, sound: *Sound) void {
    if (sound.encoder) |encoder| sound.acb.?.CloseAudioEncoder(encoder);
    if (sound.lib) |lib| sys.CloseLibrary(lib);
    sound.encoder = null;
    sound.lib = null;
    sound.acb = null;
}

/// When frame `number` is shown at `rate_num / rate_den` frames a second,
/// in microseconds: whole seconds and the rest apart, so nothing
/// overflows.
pub fn frameTime(number: u32, rate_num: u32, rate_den: u32) i64 {
    const ticks = @as(u64, number) * rate_den;
    const seconds = ticks / rate_num;
    const rest = ticks % rate_num;
    return @intCast(seconds * 1_000_000 + (rest * 1_000_000 + rate_num / 2) / rate_num);
}

/// What audiocodec.library answered, as the writer's codes say it: the
/// same numbers for the same failures.
pub fn fromAudio(code: i32) i32 {
    return switch (code) {
        ac.ACERR_NOMEMORY => vc.VCERR_NOMEMORY,
        ac.ACERR_OPEN => vc.VCERR_OPEN,
        ac.ACERR_UNSUPPORTED => vc.VCERR_UNSUPPORTED,
        else => vc.VCERR_CORRUPT,
    };
}

/// The container's codec for audiocodec.library's kind of sound;
/// MCODEC_UNKNOWN for a kind none carries.
pub fn soundCodec(codec: u32) u32 {
    return switch (codec) {
        ac.ACODEC_AAC => media.MCODEC_AAC,
        ac.ACODEC_MP3 => media.MCODEC_MP3,
        ac.ACODEC_FLAC => media.MCODEC_FLAC,
        ac.ACODEC_VORBIS => media.MCODEC_VORBIS,
        ac.ACODEC_OPUS => media.MCODEC_OPUS,
        ac.ACODEC_AC3 => media.MCODEC_AC3,
        ac.ACODEC_EAC3 => media.MCODEC_EAC3,
        ac.ACODEC_DTS => media.MCODEC_DTS,
        else => media.MCODEC_UNKNOWN,
    };
}

/// What media.library answered, as the writer's codes say it.
pub fn fromMedia(code: i32) i32 {
    return switch (code) {
        media.MERR_WRITE => vc.VCERR_WRITE,
        else => _stream.fromMedia(code),
    };
}

/// The container's codec for the pictures'.
pub fn containerCodec(codec: u32) u32 {
    return switch (codec) {
        vc.VCODEC_H264 => media.MCODEC_H264,
        vc.VCODEC_H265 => media.MCODEC_H265,
        vc.VCODEC_MJPEG => media.MCODEC_MJPEG,
        vc.VCODEC_MPEG4V => media.MCODEC_MPEG4V,
        vc.VCODEC_VP8 => media.MCODEC_VP8,
        vc.VCODEC_VP9 => media.MCODEC_VP9,
        vc.VCODEC_AV1 => media.MCODEC_AV1,
        else => media.MCODEC_UNKNOWN,
    };
}

/// The ticks a second the track counts in: the rate's numerator, made at
/// least 10000 by a whole factor, so a frame at the rate is a whole
/// number of ticks and a time of the frames' own is near one.
pub fn timescaleOf(rate_num: u32) u32 {
    if (rate_num >= 10000) return rate_num;
    const factor = (10000 + rate_num - 1) / rate_num;
    return rate_num * factor;
}

/// `rtg.RtgYuv`'s matrix in the streams' numbering (H.273).
pub fn matrixCode(matrix: u8) u8 {
    return switch (matrix) {
        rtg.RTGYUV_BT709 => 1,
        rtg.RTGYUV_BT2020 => 9,
        else => 6,
    };
}

/// `rtg.RtgYuv`'s primaries in the streams' numbering; 2, unspecified -
/// the encoder's choice by the matrix - for BT.709's at a matrix of
/// BT.601, which the two share within a step.
pub fn primariesCode(primaries: u8, matrix: u8) u8 {
    return switch (primaries) {
        rtg.RTGYUV_BT2020 => 9,
        rtg.RTGYUV_P3 => 12,
        else => if (matrix == rtg.RTGYUV_BT601) 2 else 1,
    };
}

/// `rtg.RtgYuv`'s curve in the streams' numbering; 2 - the encoder's
/// choice by the matrix - for a television's.
pub fn transferCode(transfer: u8) u8 {
    return switch (transfer) {
        rtg.RTGYUV_PQ => 16,
        rtg.RTGYUV_HLG => 18,
        else => 2,
    };
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;

test "frame times at the rate: whole microseconds, NTSC's rounded, no overflow far on" {
    try testing.expectEqual(@as(i64, 0), frameTime(0, 25, 1));
    try testing.expectEqual(@as(i64, 40_000), frameTime(1, 25, 1));
    try testing.expectEqual(@as(i64, 33_367), frameTime(1, 30000, 1001));
    try testing.expectEqual(@as(i64, 1_001_000), frameTime(30, 30000, 1001));
    try testing.expectEqual(@as(i64, 171_798_691_800_000), frameTime(0xFFFF_FFFF, 25, 1));
}

test "a track's timescale holds a frame in whole ticks" {
    try testing.expectEqual(@as(u32, 10000), timescaleOf(25));
    try testing.expectEqual(@as(u32, 10008), timescaleOf(24));
    try testing.expectEqual(@as(u32, 30000), timescaleOf(30000));
    try testing.expectEqual(@as(u32, 60000), timescaleOf(60000));
    try testing.expectEqual(@as(u32, 10000), timescaleOf(1));
}
