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
//! encoder (`send`); then every packet the encoder has ready is taken and
//! written into the file (`drain`). A frame the encoder has no room for
//! waits until its packets are written. The encoder's own packets come in
//! the order they are decoded, each with its times, which is how the file
//! takes them.
//!
//! **Errors**: a frame refused - another size, another layout, a time
//! that does not rise - is answered at its call and leaves the film as it
//! was. What breaks the film - the file that cannot be written, an
//! encoder that fails - is kept, answered by every call after it and by
//! CloseVideoWriter.
//!
//! **The sound**, once it is written too, is a second track of the same
//! file: audiocodec.library's encoder takes the samples, and its packets
//! and the pictures' go into the file by when each is decoded - the
//! track whose next packet is decoded first is written first.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const rtg = sdk.rtg;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const ExecBase = sdk.interface.exec.ExecBase;
const MediaBase = sdk.interface.media.MediaBase;
const VCodecBase = sdk.interface.vcodec.VCodecBase;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _codec = @import("../codec/_codec.zig");
const _stream = @import("../stream/_stream.zig");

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
    /// What broke the film, answered from then on.
    broken: i32 = vc.VCERR_OK,
    /// The planes a picture of red, green and blue is converted into:
    /// NV12, made at the first.
    planes: ?[*]u8 = null,
    planes_size: usize = 0,
    /// The modules that encode the codec, in the order they are tried:
    /// OpenVideoWriter's while it finds the encoder.
    candidates: [_codec.max_modules]_codec.Module = @splat(.{}),
};

pub fn of(writer: *vc.VideoWriter) *Writer {
    return @ptrCast(@alignCast(writer));
}

/// `code` kept as what broke the film, unless something did before.
fn broke(film: *Writer, code: i32) i32 {
    if (film.broken == vc.VCERR_OK) film.broken = code;
    return code;
}

/// A frame given its time, sent to the encoder, and the packets it made
/// written: VCERR_OK, or why not.
pub fn send(film: *Writer, frame: *const vc.VideoFrame) i32 {
    if (film.broken != vc.VCERR_OK) return film.broken;
    if (frame.width != film.width or frame.height != film.height) return vc.VCERR_UNSUPPORTED;
    var given = frame.*;
    if (film.frame_times) {
        const first = if (film.frames == 0) frame.time else film.first_time;
        const time = frame.time - first;
        if (film.frames != 0 and time <= film.last_time) return vc.VCERR_CORRUPT;
        given.time = time;
    } else {
        given.time = frameTime(film.frames, film.rate_num, film.rate_den);
    }
    while (true) {
        const sent = film.vb.SendVEncoderFrame(film.encoder, &given);
        switch (sent) {
            vc.VCERR_OK => break,
            vc.VCERR_FULL => {
                const drained = drain(film);
                if (drained != vc.VCERR_OK) return drained;
            },
            // A frame the encoder does not take: the film stays as it was.
            vc.VCERR_UNSUPPORTED => return sent,
            else => return broke(film, sent),
        }
    }
    if (film.frames == 0) film.first_time = frame.time;
    film.last_time = given.time;
    film.frames += 1;
    return drain(film);
}

/// The packets the encoder has ready written into the file: VCERR_OK, or
/// what broke the film.
pub fn drain(film: *Writer) i32 {
    var packet: media.MediaPacket = .{};
    while (true) {
        const got = film.vb.ReceiveVEncoderPacket(film.encoder, &packet);
        switch (got) {
            vc.VCERR_OK => {
                const wrote = film.mb.WriteMediaPacket(film.file, film.track, &packet);
                if (wrote != media.MERR_OK) return broke(film, fromMedia(wrote));
                film.packets += 1;
                film.bytes += packet.size;
                if (packet.flags & media.MPKT_KEY != 0) film.keys += 1;
            },
            vc.VCERR_NEED_DATA, vc.VCERR_END => return vc.VCERR_OK,
            else => return broke(film, got),
        }
    }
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
