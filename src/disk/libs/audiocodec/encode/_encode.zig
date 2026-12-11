// SPDX-License-Identifier: MIT
//! An encoder: the module that codes its kind, the samples gathered for
//! its next packet, and the packet last coded.
//!
//! **The module** codes a packet's frames at a time - `frame_size` of
//! them, AAC's 1024, Opus's 960 - and may hold some back to look ahead, so a packet
//! comes out some packets after its samples went in. It is handed whole
//! packets' worth only (`EncodeACodec`): the last, short one filled up
//! with silence, then null until it has nothing left.
//!
//! **The samples** a program hands in are gathered in `chunk` until it
//! holds a packet's frames; `EncodeAudio` takes no more until
//! `ReceiveAudioPacket` has coded them. So the encoder holds one packet's
//! samples and one packet at most, and a program's loop is a decoder's
//! turned round: samples in, packets out, until the end.
//!
//! **A rate of its own**: a module that codes at a rate other than the
//! one asked for - Opus at 48 kHz - says it in `info.rate`, and the
//! samples are converted to it on their way into `chunk` by the
//! library's resampler (`OpenResampler`, ACRS_GOOD), which shifts nothing
//! in time. The end lets the resampler's last frames out before the last
//! packet is filled up. From there on everything - a packet's frames, the
//! priming, the times, `taken` - is at the module's rate.
//!
//! **The times** of each packet are counted from the frames coded:
//! packet k begins `k * frame_size - delay` frames into the sound - the
//! first, the priming, before it - and the last carries in `padding_ns`
//! the frames past the end it was filled up with.

const sdk = @import("sdk");
const exec = sdk.exec;
const ac = sdk.audiocodec;
const acodec = sdk.acodec;
const media = sdk.media;
const ACodecBase = sdk.interface.acodec.ACodecBase;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const interface = @import("../audiocodec_base.zig").interface;

pub const Encoder = struct {
    /// What the module is handed: the kind, the rate and channels, and
    /// what it fills in.
    coder: acodec.ACodecEncoder,
    /// The library, whose resampler converts the samples to the module's
    /// rate where it has one of its own; null where it codes at theirs.
    library: *AudioCodecBase,
    resampler: ?*ac.Resampler = null,
    /// A packet's frames, the channels interleaved, and how many are in.
    chunk: [*]i16 = undefined,
    filled: u32 = 0,
    /// The packet last coded: the module's bytes, good until the next.
    packet: [*]u8 = undefined,
    /// The memory of both.
    buffers: ?*anyopaque = null,
    /// The frames gathered at the module's rate, and the packets handed
    /// out.
    taken: u64 = 0,
    packets: u32 = 0,
    /// The end was handed in; the resampler has let out its last frames;
    /// the module has handed out its last packet.
    ending: bool = false,
    drained: bool = false,
    done: bool = false,
};

pub fn encoderOf(public: *ac.AudioEncoder) *Encoder {
    return @ptrCast(@alignCast(public));
}

pub fn publicOf(encoder: *Encoder) *ac.AudioEncoder {
    return @ptrCast(encoder);
}

/// The encoder's module, as its calls are made.
pub fn moduleOf(encoder: *Encoder) ?*ACodecBase {
    return @ptrCast(encoder.coder.module);
}

/// The encoder given back: what its module made, the module, the
/// resampler, its buffers and itself.
pub fn destroy(encoder: *Encoder) void {
    const sys = encoder.coder.base.sys_base;
    if (moduleOf(encoder)) |module| {
        module.CloseACodecEncoder(&encoder.coder);
        sys.CloseLibrary(module.lib());
    }
    interface(encoder.library).CloseResampler(encoder.resampler);
    if (encoder.buffers) |memory| sys.FreeVec(memory);
    sys.FreeVec(encoder);
}

/// The next packet coded into `packet`: ACERR_OK; ACERR_NEED_DATA while
/// the samples of one are not all in; ACERR_END after the last; the
/// module's error.
pub fn receive(encoder: *Encoder, packet: *media.MediaPacket) i32 {
    const module = moduleOf(encoder) orelse return ac.ACERR_UNSUPPORTED;
    const info = &encoder.coder.info;
    const frame_size = info.frame_size;
    while (!encoder.done) {
        if (encoder.ending and !encoder.drained) drain(encoder);
        var given: ?[*]const i16 = null;
        if (encoder.filled == frame_size) {
            given = encoder.chunk;
        } else if (encoder.ending) {
            if (encoder.filled != 0) {
                const whole = frame_size * info.channels;
                @memset(encoder.chunk[encoder.filled * info.channels .. whole], 0);
                given = encoder.chunk;
            }
        } else {
            return ac.ACERR_NEED_DATA;
        }
        encoder.coder.taken = encoder.taken;
        const bytes = module.EncodeACodec(&encoder.coder, given, encoder.packet, info.max_packet);
        if (given != null) encoder.filled = 0;
        if (bytes < 0) return bytes;
        if (bytes == 0) {
            // Samples held to look ahead; or, after the end, nothing left.
            if (given == null) encoder.done = true;
            continue;
        }
        describe(encoder, packet, @intCast(bytes));
        encoder.packets += 1;
        return ac.ACERR_OK;
    }
    return ac.ACERR_END;
}

/// The resampler's last frames after the end, into `chunk` as far as it
/// has room: `drained` once none are left.
fn drain(encoder: *Encoder) void {
    const resampler = encoder.resampler orelse {
        encoder.drained = true;
        return;
    };
    const info = &encoder.coder.info;
    while (encoder.filled < info.frame_size) {
        var none: u32 = 0;
        const into = encoder.chunk + @as(usize, encoder.filled) * info.channels;
        const made = interface(encoder.library).Resample(resampler, null, &none, @ptrCast(into), info.frame_size - encoder.filled);
        if (made == 0) {
            encoder.drained = true;
            return;
        }
        encoder.filled += made;
        encoder.taken += made;
    }
}

/// A packet of `size` bytes, the encoder's `packets`-th, described as
/// WriteMediaPacket takes it.
fn describe(encoder: *Encoder, packet: *media.MediaPacket, size: u32) void {
    const info = &encoder.coder.info;
    const rate: i64 = info.rate;
    const ticks: u64 = @as(u64, encoder.packets) * info.frame_size;
    const begins: i64 = @as(i64, @intCast(ticks)) - info.delay;
    const at = @divFloor(begins * 1_000_000, rate);
    var padding: i64 = 0;
    if (encoder.ending) {
        // The packets cover the priming and the frames taken, the last
        // filled up to a whole one.
        const covered = @as(u64, info.delay) + encoder.taken;
        const count = (covered + info.frame_size - 1) / info.frame_size;
        if (encoder.packets + 1 == count) {
            const past: i64 = @intCast(count * info.frame_size - covered);
            padding = @divFloor(past * 1_000_000_000, rate);
        }
    }
    packet.* = .{
        .data = encoder.packet,
        .size = size,
        .flags = media.MPKT_KEY,
        .pts = at,
        .dts = at,
        .duration = @intCast(@divFloor(@as(i64, info.frame_size) * 1_000_000, rate)),
        .index = encoder.packets,
        .ticks = ticks,
        .padding_ns = padding,
    };
}
